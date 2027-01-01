defmodule PortfolixirWeb.ImportsLive do
  use PortfolixirWeb, :live_view

  alias Phoenix.LiveView.JS
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Correction
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.PreviewStore
  alias Portfolixir.Imports.RefusedMatch
  alias Portfolixir.Input.Text
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.AccountNames
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.FieldLabel
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.ReferenceCounts
  alias PortfolixirWeb.StoredText
  alias PortfolixirWeb.TransactionKindLabel

  require CappedAsync

  @max_upload_bytes 20_000_000

  # Board 07, found while drawing 10: the recount's cue waits this long, so
  # a dry run that answers at once never flickers it (the seconds-class
  # rule, DESIGN.md 2026-08-22).
  @recount_cue_after_ms 500

  # H45, Q1 B: a picker's search reads at most this much of a query and
  # lists at most this many hits, as the merge dialog's does; where more
  # match, the picker says so (UX-DR26).
  @max_remap_query 100
  @max_remap_hits 25

  # The fields a mapping row carries, as its form sends them.
  @depot_fields ~w(target cash)
  @security_fields ~w(choice ack record_isin_change)

  @impl true
  def mount(_params, session, socket) do
    # Restore in-progress preview across locale-driven remounts.
    # Locale switches change the session's "locale" key and trigger a LiveView
    # remount via live_session :browser / LiveLocale on_mount.  Storing the
    # parsed preview in PreviewStore (keyed by the CSRF token, which is stable
    # across locale changes within the same browser session) lets us jump
    # straight back to the :preview step so the user does not have to re-upload.
    # The store key is a hash of the session token (#768), never the token.
    session_token = PreviewStore.key_for(Map.get(session, "_csrf_token"))

    {stage, preview, mapping, summary} = restore(socket, session_token)

    socket =
      socket
      |> assign(:session_token, session_token)
      |> assign(:stage, stage)
      |> assign(:preview, preview)
      |> assign(:applying, false)
      |> assign(:result, nil)
      |> assign(:error, nil)
      # The dry run under way (#1180): the mapping it counts under, whether
      # under the operator's choices, and its cue once it has run half a
      # second.
      |> assign(:recount_cue, nil)
      |> assign(:counts_basis, nil)
      |> assign(:counts_mapped, false)
      |> assign(:remap, blank_remap())
      |> assign_correction_idle()
      |> reload_lookups()
      |> assign(:mapping, mapping)
      |> assign_preview_state(preview, summary)
      |> assign_remember_outcomes()
      |> allow_upload(:pp_file,
        accept: ~w(.csv .json application/json text/csv text/plain),
        max_entries: 1,
        max_file_size: @max_upload_bytes,
        auto_upload: true,
        progress: &handle_upload_progress/3
      )

    {:ok, socket}
  end

  # Security review 2026-10-12, H07: the dead render of a session with a
  # parked preview neither copies it out of the store nor renews its lease;
  # it renders the stage empty, and the connected mount right after it
  # restores the preview. A plain load of the page costs the same whatever
  # its session has parked.
  defp restore(socket, session_token) do
    if not connected?(socket) and PreviewStore.parked?(session_token) do
      {:restoring, nil, blank_mapping(), nil}
    else
      case PreviewStore.restore(session_token) do
        {preview, mapping, summary} -> {:preview, preview, mapping, summary}
        nil -> {:idle, nil, blank_mapping(), nil}
      end
    end
  end

  # Security review 2026-10-12, H08: what the page shows of a preview,
  # computed once on upload from the preview and the database as they were,
  # and parked with it; a remount shows it instead of computing it over every
  # entry again. The catalog list and the parser warnings are read again
  # (neither walks the entries), and a connected mount refines the counts as
  # the upload did. Each recompute after the upload (a correction, a refreshed
  # resolution, the refined counts) parks the summary again (`repark/1`).
  #
  # Every assign the four helpers of the recomputing path set
  # (`maybe_assign_preview_pp_names/2`, `assign_security_resolutions/2`,
  # `assign_account_states/2`, `assign_corrections/2`) is either listed here
  # or re-read by `reread_assigns/2`: a remount from the summary runs none
  # of them. One that this list lacks fails every remount, or empties a part
  # of its page; `:row_names`, which only the events read, has an empty
  # default, and without it every choice made after a remount is dropped
  # without a word. The remount tests read the page, and book such a choice.
  @parked_assigns [
    :cash_pp_names,
    :depot_pp_names,
    :row_names,
    :security_resolutions,
    :unmatched_config,
    :unmatched_config_scope,
    :account_states,
    :corrections,
    :corrections_pending
  ]

  defp parked_summary(socket),
    do: socket.assigns |> Map.take([:park | @parked_assigns])

  defp assign_preview_state(socket, %Preview{} = preview, %{park: park} = summary)
       when is_reference(park) do
    if Enum.all?(@parked_assigns, &Map.has_key?(summary, &1)) do
      socket
      |> assign(Map.take(summary, [:park | @parked_assigns]))
      |> reread_assigns(preview)
    else
      assign_preview_state(socket, preview, nil)
    end
  end

  defp assign_preview_state(socket, preview, _no_summary) do
    socket
    |> maybe_assign_preview_pp_names(preview)
    |> assign_security_resolutions(preview)
    |> assign_account_states(preview)
    |> assign_corrections(preview)
  end

  # Set on a remount from the summary without walking the entries: the
  # catalog list, the parser warnings and the background-count token. The
  # dry run's answer is parked with the summary (security review
  # 2026-10-12, H53): a remount of a preview it already answered shows that
  # answer instead of running the dry run again, and only one parked before
  # the answer came runs it.
  defp reread_assigns(socket, preview) do
    socket
    |> assign_remap_lookups()
    |> assign(:row_errors, shown_row_errors(preview))
    |> refine_unless_answered(preview)
  end

  defp refine_unless_answered(socket, preview) do
    if Map.get(socket.assigns.account_states, :refined, false) and
         not socket.assigns.corrections_pending and not recount_due?(socket.assigns),
       do: assign(socket, counts_token: nil, counts_basis: count_basis(socket.assigns.mapping)),
       else: refine_counts(socket, preview)
  end

  # Only the summary of the preview this page parked: another tab of the
  # session may have parked another file under the same key since.
  defp repark(socket) do
    if parked_here?(socket),
      do: PreviewStore.put_summary(socket.assigns.session_token, parked_summary(socket))

    socket
  end

  # Whether the preview parked under the session's key is the one this page
  # parked.
  defp parked_here?(socket) do
    park = Map.get(socket.assigns, :park)

    socket.assigns.stage == :preview and is_reference(park) and
      match?(%{park: ^park}, PreviewStore.summary(socket.assigns.session_token))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path="/imports"
      page_title={gettext("Imports")}
      page_subtitle={gettext("Bulk-import Portfolio Performance CSV or JSON exports.")}
    >
      <div id="imports-workspace" class="workspace-page">
        <AppShell.area_tabs tabs={AppShell.transactions_tabs(:import)} />

        <%= if @error do %>
          <p class="alert-error" role="alert"><%= @error %></p>
        <% end %>

        <%= case @stage do %>
          <% :restoring -> %>
          <% :idle -> %>
            <%= render_idle(assigns) %>
          <% :preview -> %>
            <%= render_preview(assigns) %>
          <% :done -> %>
            <%= render_done(assigns) %>
        <% end %>
      </div>
    </AppShell.shell>
    """
  end

  defp render_idle(assigns) do
    ~H"""
    <div id="pp-import-drop" class="stack" phx-hook="PPImportDrop" phx-drop-target={@uploads.pp_file.ref}>
      <form
        id="pp-import-form"
        class="workspace-section import-drop-zone"
        phx-submit="parse"
        phx-change="validate"
      >
        <svg class="import-drop-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
          <path d="M12 3v12" />
          <path d="M7 8l5-5 5 5" />
          <path d="M5 19h14" />
        </svg>
        <h2><%= gettext("Drop a Portfolio Performance export here") %></h2>
        <p class="muted">
          <%= gettext("CSV or JSON v1 · max 20 MB · nothing is saved before confirmation") %>
        </p>

        <.live_file_input upload={@uploads.pp_file} class="visually-hidden" />
        <button type="button" class="button-primary" data-import-file-button>
          <%= gettext("Choose file") %>
        </button>

        <%= for entry <- @uploads.pp_file.entries do %>
          <p class="muted upload-progress">
            <%= entry.client_name %> · <%= Format.in_percent(to_string(entry.progress)) %>
          </p>
          <%= for err <- upload_errors(@uploads.pp_file, entry) do %>
            <p class="alert-error"><%= error_to_string(err) %></p>
          <% end %>
        <% end %>
      </form>
    </div>
    """
  end

  defp render_preview(assigns) do
    resolutions = assigns.security_resolutions

    assigns =
      assign(assigns,
        # The securities the mapping step lists (E25 S5, F33): one per
        # unique reference of the resolution plan, whatever it carries.
        unique_securities_count: length(resolutions),
        total_entries: total_entries(assigns.preview),
        # E25 S5 (F35): a depot row's cash choices, built once for every
        # depot row rather than once per depot.
        depot_cash_choices:
          depot_cash_choices(assigns.cash_pp_names, assigns.existing_cash, assigns.option_tags),
        matched_resolutions: Enum.filter(resolutions, &(&1.status == :matched)),
        plain_create_resolutions: Enum.filter(resolutions, &(&1.status == :create)),
        # #923: a key the apply resolves nothing for (every booking already
        # imported) creates nothing, so it is not counted as new.
        new_security_count:
          Enum.count(
            resolutions,
            &(&1.status == :create and security_choice(assigns.mapping, &1) == "create" and
                not Imports.security_resolves_nothing?(
                  security_counts(assigns.account_states, &1)
                ))
          ),
        decision_resolutions:
          Enum.filter(resolutions, &(&1.status in [:needs_decision, :config_at_risk])),
        correction_lines:
          Enum.map(
            assigns.corrections,
            &correction_line(&1, file_rows(assigns.preview), assigns.preview)
          ),
        # Board 07, pick N21 A: the total, the button and the dialog count
        # only the lines the confirm writes (ADR-0053 A10–A12).
        correction_fixable: Correction.confirmable(assigns.corrections),
        correction_totals: correction_totals(Correction.confirmable(assigns.corrections)),
        nothing_to_import: nothing_to_import?(assigns.account_states.counts.total),
        # Found while drawing 3 (board 01): a file that books nothing
        # creates no account, so a tag "for new accounts" changes nothing.
        # Hidden, the field sends nothing and the mapping keeps its value.
        creates_nothing: assigns.account_states.counts.total.new == 0
      )

    ~H"""
    <section class="workspace-section">
      <h2 id="import-preview-heading" class="result-focus-fallback" tabindex="-1">
        <%= gettext("Preview") %>
      </h2>
      <p class="muted">
        <%= gettext("Source format: %{format}",
          format: assigns.preview.format |> to_string() |> String.upcase()
        ) %>
      </p>
      <%!-- #1173 (board 01 ⑥): the page passes no portfolio, and on an
           instance with none the apply creates the internal default one
           (`Portfolios.default_portfolio/1`). Said only then: with a record
           there is nothing to say (UX-DR2). "Portfolio record" is the word
           of the admin list under Accounts & depots, where it shows again;
           the name and currency are stored data and not translated. --%>
      <p :if={@portfolio_missing} class="muted" data-role="import-portfolio">
        <%= gettext(
          "No portfolio record yet: the import creates “%{name}” (%{currency}) and books into it.",
          name: Portfolios.default_portfolio_attrs().name,
          currency: Portfolios.default_portfolio_attrs().base_currency_code
        ) %>
      </p>

      <%!-- ADR-0050 §2: a file already applied is a no-op; the preview says
           so once, for the whole file, and leads with it (#1168, board 01
           ②): under the format line and before the cards, not above the
           confirm after a mapping it does not need. The confirm stays: it
           writes nothing and reports every duplicate with its layer. --%>
      <%!-- #1207 (1) (board 07 ⑦): with the correction section below, the
           note says that work remains there, and links it. It clamps (Sprint
           23, Lane I; board ux-design-2026-11-03-sprint23-i1 ③); the pointer
           is part of its sentence and says where the work is, so it stays in
           the text. --%>
      <AppShell.data_note
        :if={@nothing_to_import}
        severity={:note}
        id="nothing-to-import-note"
        data-role="nothing-to-import"
        clamp
      ><%= nothing_to_import(@account_states.counts.total) %><%= if @corrections != [] do %> <%= correction_pointer(length(@corrections), @correction_fixable != []) %><% end %></AppShell.data_note>

      <%!-- ADR-0050 as amended on 2026-11-01 (#1313; board 03 ②, Q2 = A):
           the rows another portfolio already holds, one collapsed attention
           group per portfolio at the head of the preview, held back by
           default. The group says it once, lists its rows one tap away,
           and its one switch takes the whole group over or nothing; the
           switch belongs to the apply form, so a change recounts and the
           confirm sends it. --%>
      <.held_back_group
        :for={group <- held_back_groups(@account_states)}
        group={group}
        included={group.portfolio_id in included_portfolios(@mapping)}
        target={@target_portfolio_name}
      />

      <div class="import-stats">
        <div class="import-stat-card">
          <span class="label"><%= gettext("Entries") %></span>
          <span class="value"><%= @total_entries %></span>
        </div>
        <div class="import-stat-card">
          <span class="label"><%= gettext("Securities") %></span>
          <span class="value"><%= @unique_securities_count %></span>
        </div>
        <div class="import-stat-card">
          <%!-- #909 (H7.5 = A): a card-scoped msgid, so the German label's
               soft hyphen stays on the two summary cards. --%>
          <span class="label"><%= pgettext("import summary", "Cash accounts") %></span>
          <span class="value"><%= length(@cash_pp_names) %></span>
        </div>
        <div class="import-stat-card">
          <span class="label"><%= gettext("Depots") %></span>
          <span class="value"><%= length(@depot_pp_names) %></span>
        </div>
        <%= if @preview.errors != [] do %>
          <div class="import-stat-card warning">
            <span class="label"><%= gettext("Warnings") %></span>
            <span class="value"><%= length(@preview.errors) %></span>
          </div>
        <% end %>
      </div>

      <%!-- Sprint 35 P3 (the security triage of 2026-11-11, N-03's
           second half and its D-3; board ux-design-2026-12-04-sprint35/01,
           variant A): the chips „Anzahl nach Art“ counted every entry of
           the file, the already-imported ones included; the table says
           what the confirm books, from the dry run's own bookings. --%>
      <.import_books
        amounts={@account_states.counts["amounts"]}
        pending={@account_states.pending}
        cue={@recount_cue != nil and @recount_cue == @counts_token}
      />

      <%!-- The rows the file holds but the import leaves out, as ONE
           `attention` data note (UX-DR17; board
           ux-design-2026-10-04/09-import-correction retired the accent
           banner): the severity word and glyph come from the note, the
           copy button and the scrollable row list sit inside it. --%>
      <%!-- Sprint 23, Lane I (board ux-design-2026-11-03-sprint23-i1 ③): the
           note clamps, its heading and rows in the text; the copy button is
           its control and sits in the actions, in view under the clamp. --%>
      <AppShell.data_note
        :if={@preview.errors != []}
        severity={:attention}
        id="parser-warnings-box"
        data-role="parser-warnings"
        role="region"
        aria-labelledby="parser-warnings-title"
        clamp
      >
        <h3 id="parser-warnings-title" class="parser-warnings__title"><%= gettext("Parser warnings") %></h3>
        <%!-- A scroller a keyboard reaches: the list can outgrow its box. --%>
        <pre class="parser-warnings__rows" tabindex="0"><%= PrivacyMode.html(parser_warning_text(@row_errors, @preview)) %></pre>
        <:actions>
          <button
            type="button"
            id="copy-parser-warnings"
            class="icon-button"
            phx-click="copy_parser_warnings"
            aria-label={gettext("Copy parser warnings")}
            title={gettext("Copy parser warnings")}
          >
            <AppShell.icon name={:copy} />
          </button>
        </:actions>
      </AppShell.data_note>

      <%!-- ADR-0053 §6 and A6 (board 09, pick J9 = A; board 01 ⑧): the
           bookings already imported whose stored cash this file corrects,
           in a section of their own outside the apply form, after the
           counts and before the mapping: it needs no mapping, and its own
           confirm is a different act from "Confirm import", whose hash hits
           still change nothing (ADR-0050 §3, K8). Nothing differs, no
           section and no all-clear (UX-DR2). The result line stands where
           the section stood. --%>
      <AppShell.inline_result
        id="import-correction-result"
        class="inline-result--page"
        result={@correction_result}
        dismiss_event="dismiss_correction_result"
        focusable
        focus_fallback="#import-preview-heading"
      />

      <section
        :if={(@corrections != [] or @corrections_pending) and not @correction_running}
        class="panel inner"
        id="import-correction"
        aria-labelledby="import-correction-head"
      >
        <h3 id="import-correction-head"><%= gettext("Already imported, with a different amount") %></h3>
        <div role="status" aria-busy={@corrections_pending && "true"}>
          <%!-- ADR-0053 A12 and its consequences: while the page's dry run
               has not answered, a row may still be found by its date and
               figures. The section says so with the recomputing cue, lists
               what the hash lookup found, and offers no confirm until the
               answer. --%>
          <AppShell.data_note
            :if={@corrections == []}
            severity={:note}
            data-role="import-correction"
          >
            <p class="recomputing-cue" data-role="import-correction-pending">
              <span class="spinner"></span><%= gettext("comparing by date and figures") %>
            </p>
          </AppShell.data_note>
          <AppShell.data_note
            :if={@corrections != []}
            severity={:attention}
            data-role="import-correction"
          >
            <p
              :if={@corrections_pending}
              class="recomputing-cue"
              data-role="import-correction-pending"
            >
              <span class="spinner"></span><%= gettext("found by import hash · comparing by date and figures") %>
            </p>
            <p data-role="import-correction-finding">
              <%!-- Board ux-design-2026-10-07/03-correction-sentence ①:
                   true for both readings the correction meets, a CSV
                   row's gross value (ADR-0053 §1) and a cash amount that
                   also held the refund booked beside it (A1). --%>
              <%= correction_finding(length(@corrections), length(@correction_fixable)) %>
            </p>
            <div class="data-table-wrapper" id="import-correction-table-wrapper">
              <table class="data-table" id="import-correction-table">
                <thead>
                  <tr>
                    <th class="num" scope="col"><%= row_heading(@preview) %></th>
                    <th scope="col"><%= gettext("Date") %></th>
                    <th scope="col"><%= gettext("Booking") %></th>
                    <th class="num" scope="col"><%= gettext("Booked") %></th>
                    <%!-- Board ux-design-2026-10-07/03-correction-sentence ④:
                         the figure the correction writes, which for a
                         refund counted twice (A1) is not what the file
                         states, so the column says "Corrected". --%>
                    <th class="num" scope="col"><%= gettext("Corrected") %></th>
                    <th class="num" scope="col"><%= gettext("Difference") %></th>
                  </tr>
                </thead>
                <tbody>
                  <%= for line <- @correction_lines do %>
                  <tr
                    data-transaction-id={line.id}
                    data-state={line.kept? && "kept"}
                  >
                    <td class="num"><%= line.row %></td>
                    <td><%= line.date %></td>
                    <td>
                      <%= line.kind %><%= if line.security do %> · <bdi><%= line.security %></bdi><% end %><%= if line.account do %> · <bdi><%= line.account %></bdi><% end %><%= if line.counter do %> → <bdi><%= line.counter %></bdi><% end %>
                      <.correction_detail line={line} />
                      <.correction_state line={line} />
                    </td>
                    <td class={["num", sign_class(line.booked)]}><%= Format.signed_decimal(line.booked, 2) %></td>
                    <%= if line.kept? do %>
                      <td class="num import-correction__kept"><%= gettext("kept") %></td>
                    <% else %>
                      <td class={["num", sign_class(line.stated)]}><%= Format.signed_decimal(line.stated, 2) %></td>
                    <% end %>
                    <td class={["num", sign_class(line.difference)]}><%= Format.signed_decimal(line.difference, 2) %></td>
                  </tr>
                  <tr
                    :for={other <- line.others}
                    data-transaction-id={line.id}
                    data-state={line.kept? && "kept"}
                    data-role="import-correction-account"
                  >
                    <td class="num"></td>
                    <td></td>
                    <td><bdi><%= other.name %></bdi></td>
                    <td class={["num", sign_class(other.booked)]}><%= Format.signed_decimal(other.booked, 2) %></td>
                    <%= if line.kept? do %>
                      <td class="num import-correction__kept"><%= gettext("kept") %></td>
                    <% else %>
                      <td class={["num", sign_class(other.stated)]}><%= Format.signed_decimal(other.stated, 2) %></td>
                    <% end %>
                    <td class={["num", sign_class(other.difference)]}><%= Format.signed_decimal(other.difference, 2) %></td>
                  </tr>
                  <% end %>
                </tbody>
              </table>
            </div>
            <%!-- UX-DR27: under 560 px the list gives way to two-line rows,
                 the subject over "Row · Date · Kind · Account", the
                 difference over "booked → corrected". --%>
            <ul
              id="import-correction-phone-rows"
              class="phone-rows"
              aria-label={gettext("Bookings with a different amount")}
            >
              <%= for line <- @correction_lines do %>
              <li class="phone-row">
                <span class="phone-row__body">
                  <span class="phone-row__name"><bdi><%= line.security || line.account %></bdi></span>
                  <span class="phone-row__ids"><span><%= row_ref(@preview, line.row) %> · <%= line.date %> · <%= line.kind %><%= if line.security && line.account do %> · <bdi><%= line.account %></bdi><% end %></span></span>
                  <.correction_detail line={line} />
                </span>
                <span class="phone-row__figures">
                  <span class={["phone-row__figure", sign_class(line.difference)]}><%= Format.signed_decimal(line.difference, 2) %></span>
                  <span class="phone-row__figure2"><%= Format.signed_decimal(line.booked, 2) %> → <%= if line.kept? do %><span class="import-correction__kept"><%= gettext("kept") %></span><% else %><%= Format.signed_decimal(line.stated, 2) %><% end %></span>
                </span>
                <.correction_state line={line} />
              </li>
              <li :for={other <- line.others} class="phone-row" data-role="import-correction-account">
                <span class="phone-row__body">
                  <span class="phone-row__name"><bdi><%= other.name %></bdi></span>
                  <span class="phone-row__ids"><span><%= row_ref(@preview, line.row) %> · <%= line.date %> · <%= line.kind %></span></span>
                </span>
                <span class="phone-row__figures">
                  <span class={["phone-row__figure", sign_class(other.difference)]}><%= Format.signed_decimal(other.difference, 2) %></span>
                  <span class="phone-row__figure2"><%= Format.signed_decimal(other.booked, 2) %> → <%= if line.kept? do %><span class="import-correction__kept"><%= gettext("kept") %></span><% else %><%= Format.signed_decimal(other.stated, 2) %><% end %></span>
                </span>
              </li>
              <% end %>
            </ul>
            <p
              :if={@correction_fixable != [] and not @corrections_pending}
              class="import-correction__total"
            >
              <%= total_line(
                @correction_totals,
                length(@correction_fixable),
                length(@corrections) > length(@correction_fixable)
              ) %>
            </p>
            <div
              :if={@correction_fixable != [] and not @corrections_pending}
              class="import-correction__foot"
            >
              <button
                type="button"
                id="import-correction-open"
                class="button"
                data-role="import-correction-open"
                phx-click="open_correction"
              >
                <%= ngettext(
                  "Correct one booking…",
                  "Correct %{count} bookings…",
                  length(@correction_fixable)
                ) %>
              </button>
              <p class="summary-basis">
                <%= gettext("a step of its own, apart from “Confirm import”") %>
              </p>
            </div>
          </AppShell.data_note>
        </div>
      </section>

      <.correction_dialog
        :if={@correcting and @correction_fixable != [] and not @corrections_pending}
        corrections={@correction_fixable}
        kept={length(@corrections) - length(@correction_fixable)}
        totals={@correction_totals}
        file_rows={file_rows(@preview)}
        json={json?(@preview)}
      />

      <form id="pp-import-apply" phx-change="mapping_changed" phx-submit="apply">
        <section :if={not @creates_nothing} class="panel inner" id="import-bucket-tag">
          <h3><%= gettext("Bucket tag for new accounts") %></h3>
          <%!-- #1174 (board 01 ⑦, found while drawing 5): the field starts
               empty, so the sentence offers the tag rather than promising
               it, and the empty field is the "no tag" a checkbox once said. --%>
          <p class="muted">
            <%= gettext("Optional: a bucket tag for the accounts this import creates.") %>
          </p>
          <label>
            <span><%= gettext("Bucket tag") %></span>
            <input
              type="text"
              name="bucket_tag"
              value={@mapping.bucket_tag}
              maxlength="100"
              placeholder={gettext("e.g. PP Import")}
            />
          </label>
          <p class="muted">
            <%= gettext(
              "An existing bucket with this name is reused. Accounts mapped to existing records keep their current tags."
            ) %>
          </p>
        </section>

        <%= if @cash_pp_names != [] do %>
          <section class="panel inner">
            <h3><%= gettext("Cash accounts from the export") %></h3>
            <div class="mapping-grid">
              <%= for pp_name <- @cash_pp_names do %>
                <% key = Mapping.row_key("cash", pp_name) %>
                <% chosen = cash_value(@mapping, pp_name) %>
                <div class="mapping-row" id={"mapping-cash-#{key}"}>
                  <div class="source">
                    <small><%= gettext("PP account") %></small>
                    <%= pp_name %>
                    <.mapping_count
                      counts={row_counts(@account_states, "cash", pp_name)}
                      provisional={provisional?(@account_states, "cash", pp_name)}
                      recount={recount_state(assigns, "cash", pp_name)}
                      held_back_name={held_back_name(@account_states)}
                    />
                    <.mapping_cash
                      nets={account_nets(@account_states, pp_name)}
                      pending={@account_states.pending}
                    />
                  </div>
                  <div :if={nothing_to_map?(assigns, "cash", pp_name)} class="mapping-target">
                    <.nothing_to_map />
                    <input type="hidden" name={"cash[#{key}]"} value={chosen || ""} />
                  </div>
                  <div :if={not nothing_to_map?(assigns, "cash", pp_name)} class="mapping-target">
                    <select name={"cash[#{key}]"}>
                      <%!-- ADR-0050 §4: an ambiguous name is prefilled with
                           nothing, and the select says so rather than showing
                           its first option as if it were chosen. --%>
                      <option :if={chosen in [nil, ""]} value="" selected>
                        <%= gettext("Decide…") %>
                      </option>
                      <.create_option
                        name={pp_name}
                        chosen={chosen}
                        refusal={create_refusal(@account_states, "cash", pp_name, @account_names)}
                      />
                      <%= for c <- @existing_cash do %>
                        <option value={"existing:#{c.id}"} selected={chosen == "existing:#{c.id}"}>
                          <%= account_label(@option_tags, :cash, c) %>
                        </option>
                      <% end %>
                    </select>
                    <.mapping_notes group="cash" key={key} name={pp_name} chosen={chosen} {row_note_assigns(assigns, "cash", pp_name)} />
                  </div>
                </div>
              <% end %>
            </div>
          </section>
        <% end %>

        <%= if @depot_pp_names != [] do %>
          <section class="panel inner">
            <h3><%= gettext("Depots from the export") %></h3>
            <div class="mapping-grid">
              <%= for pp_name <- @depot_pp_names do %>
                <% key = Mapping.row_key("depot", pp_name) %>
                <% chosen = depot_target_value(@mapping, pp_name) %>
                <div class="mapping-row depot" id={"mapping-depot-#{key}"}>
                  <div class="source">
                    <small><%= gettext("PP depot") %></small>
                    <%= pp_name %>
                    <.mapping_count
                      counts={row_counts(@account_states, "depot", pp_name)}
                      provisional={provisional?(@account_states, "depot", pp_name)}
                      recount={recount_state(assigns, "depot", pp_name)}
                      held_back_name={held_back_name(@account_states)}
                    />
                  </div>
                  <%!-- #1168: with no select, the row's target is its last
                       child and it takes the cash rows' two columns. --%>
                  <div :if={nothing_to_map?(assigns, "depot", pp_name)} class="mapping-target">
                    <.nothing_to_map />
                    <input type="hidden" name={"depot[#{key}][target]"} value={chosen || ""} />
                    <input
                      type="hidden"
                      name={"depot[#{key}][cash]"}
                      value={depot_cash_value(@mapping, pp_name) || ""}
                    />
                  </div>
                  <div :if={not nothing_to_map?(assigns, "depot", pp_name)} class="mapping-target">
                    <select name={"depot[#{key}][target]"}>
                      <option :if={chosen in [nil, ""]} value="" selected>
                        <%= gettext("Decide…") %>
                      </option>
                      <.create_option
                        name={pp_name}
                        chosen={chosen}
                        refusal={create_refusal(@account_states, "depot", pp_name, @account_names)}
                      />
                      <%= for d <- @existing_depots do %>
                        <option value={"existing:#{d.id}"} selected={chosen == "existing:#{d.id}"}>
                          <%= account_label(@option_tags, :depot, d) %>
                        </option>
                      <% end %>
                    </select>
                    <.mapping_notes group="depot" key={key} name={pp_name} chosen={chosen} {row_note_assigns(assigns, "depot", pp_name)} />
                  </div>
                  <% chosen_cash = depot_cash_value(@mapping, pp_name) %>
                  <select
                    :if={not nothing_to_map?(assigns, "depot", pp_name)}
                    name={"depot[#{key}][cash]"}
                  >
                    <option value="" selected={chosen_cash in [nil, ""]}>
                      <%= gettext("Pick a cash account…") %>
                    </option>
                    <%= for {value, label} <- @depot_cash_choices do %>
                      <option value={value} selected={chosen_cash == value}><%= label %></option>
                    <% end %>
                  </select>
                </div>
              <% end %>
            </div>
          </section>
        <% end %>

        <section class="panel inner" id="import-security-mapping">
          <h3><%= gettext("Securities from the export") %></h3>

          <%= if @matched_resolutions == [] and @plain_create_resolutions == [] and @decision_resolutions == [] do %>
            <p class="muted"><%= gettext("This import references no securities.") %></p>
          <% end %>

          <%= if @matched_resolutions != [] do %>
            <%!-- #1339 (board ux-design-2026-11-03-sprint23-i1 ⑦): the
                 server renders no `open`, so a patch (a mapping change)
                 folded the list shut; the shell's `DisclosureState` hook
                 restores it after each patch, as on `plain-creates`. --%>
            <details id="import-matched-securities" data-role="matched-securities" phx-hook="DisclosureState">
              <summary>
                <%= ngettext(
                  "%{count} security matches existing records",
                  "%{count} securities match existing records",
                  length(@matched_resolutions)
                ) %>
              </summary>
              <ul>
                <%= for res <- @matched_resolutions do %>
                  <li>
                    <%= res.label %> → <%= res.security.name %>
                    <span class="muted">(<%= tier_label(res.matched.tier) %>)</span>
                    <%!-- Matching never renames stored master data (ADR-0029
                         §2), so a renamed export would otherwise match with no
                         trace of the new name (#609). --%>
                    <span :if={res.name_differs} class="muted">
                      — <%= gettext("file name: %{name}; stored name kept", name: res.name_differs) %>
                    </span>
                  </li>
                <% end %>
              </ul>
            </details>
          <% end %>

          <%= if @plain_create_resolutions != [] do %>
            <%!-- The γ7 review, R-B1 (design critic D, DD-B1): the server
                 renders no `open`, so a patch would remove the one the
                 browser set and fold the section shut around an open
                 picker; the shell's `DisclosureState` hook restores it
                 after each patch (#869). --%>
            <details id="import-plain-creates" data-role="plain-creates" phx-hook="DisclosureState">
              <summary>
                <%= ngettext(
                  "%{count} new security will be created",
                  "%{count} new securities will be created",
                  @new_security_count
                ) %>
              </summary>
              <div class="mapping-grid">
                <%!-- H45 (security review 2026-10-12; board
                     ux-design-2026-10-27/02-imports-mapping, Q1 B): "create"
                     is the row's line, and the remap opens on the operator's
                     ask as a search loaded on demand: no row carries the
                     catalog. --%>
                <%= for res <- @plain_create_resolutions do %>
                  <div class="mapping-row" data-security-row={res.key}>
                    <div class="source">
                      <small><%= gettext("PP security") %></small>
                      <%= res.label %>
                    </div>
                    <div class="mapping-target">
                      <.security_line res={res} remap={@remap} mapping={@mapping} />
                      <.security_remap :if={remap_open?(@remap, res)} res={res} remap={@remap} mapping={@mapping} create />
                      <.isin_change_offer mapping={@mapping} known={@remap.known} res={res} />
                    </div>
                  </div>
                <% end %>
              </div>
            </details>
          <% end %>

          <%= for res <- @decision_resolutions do %>
            <%= if security_decision_needed?(@account_states, res) do %>
              <%!-- H45, Q1 B: the candidates are the row's cards, "+ Create
                   new" beside them, nothing preselected; the search opens
                   only for the rare case that is neither. --%>
              <div class="mapping-row" data-role="security-decision" data-security-row={res.key}>
                <div class="source">
                  <small><%= gettext("PP security") %></small>
                  <%= res.label %>
                </div>
                <div>
                  <p class="muted"><%= decision_text(res) %></p>
                  <input type="hidden" name={"security[#{res.key}][choice]"} value={security_choice(@mapping, res)} />
                  <fieldset
                    id={"decision-cards-#{res.key}"}
                    class="merge-targets"
                    phx-hook="RemapCards"
                  >
                    <legend class="visually-hidden"><%= gettext("Map to") %></legend>
                    <.security_card
                      :for={security <- decision_cards(res, @mapping, @remap.known)}
                      res={res}
                      security={security}
                      bookings={Map.get(@remap.bookings, security.id, 0)}
                      choice={security_choice(@mapping, res)}
                    />
                    <.create_card res={res} choice={security_choice(@mapping, res)} />
                  </fieldset>
                  <button
                    :if={not remap_open?(@remap, res)}
                    type="button"
                    class="link-button"
                    phx-click="open_remap"
                    phx-value-key={res.key}
                    phx-mounted={@remap.picked == res.key && JS.focus()}
                  >
                    <%= gettext("Search for another security…") %>
                  </button>
                  <.security_remap
                    :if={remap_open?(@remap, res)}
                    res={res}
                    remap={@remap}
                    mapping={@mapping}
                    shown={Enum.map(decision_cards(res, @mapping, @remap.known), & &1.id)}
                  />
                  <.isin_change_offer mapping={@mapping} known={@remap.known} res={res} />
                  <%= if res.status == :config_at_risk and security_choice(@mapping, res) == "create" do %>
                    <label>
                      <input type="hidden" name={"security[#{res.key}][ack]"} value="false" />
                      <input
                        type="checkbox"
                        name={"security[#{res.key}][ack]"}
                        value="true"
                        checked={security_ack?(@mapping, res)}
                      />
                      <span>
                        <%= gettext(
                          "Create anyway (existing configuration stays unchanged)"
                        ) %>
                      </span>
                    </label>
                  <% end %>
                </div>
              </div>
            <% else %>
              <%!-- #923 (board 09 ③): every booking of this security is already
                   imported, so the apply, which checks the hash first (ADR-0050
                   §3), never reaches the choice. The row takes the account
                   rows' anatomy; the select stays, because an ISIN change
                   recorded on it still runs at apply start. A remap books
                   nothing and "+ Create new" creates nothing, so the line
                   promises only the ISIN change (DESIGN.md records the
                   deviation from the board). --%>
              <div class="mapping-row" data-role="security-decision" data-security-row={res.key}>
                <div class="source">
                  <small><%= gettext("PP security") %></small>
                  <%= res.label %>
                  <.mapping_count counts={security_counts(@account_states, res)} />
                </div>
                <div class="mapping-target">
                  <.security_line res={res} remap={@remap} mapping={@mapping} creates={false} />
                  <span class="mapping-basis" data-role="mapping-basis">
                    <%= gettext(
                      "No decision needed: the import books nothing for this security. An ISIN change recorded here still takes effect."
                    ) %>
                  </span>
                  <.security_remap :if={remap_open?(@remap, res)} res={res} remap={@remap} mapping={@mapping} create />
                  <.isin_change_offer mapping={@mapping} known={@remap.known} res={res} />
                </div>
              </div>
            <% end %>
          <% end %>
        </section>

        <%!-- Skipped on an incremental file (#607): the check lists every
             transacted, configured security the import does not touch, which on
             a small file is every other security in the portfolio. --%>
        <p
          :if={@unmatched_config == [] and @unmatched_config_scope == :incremental}
          id="import-unmatched-config-skipped"
          class="form-help"
          role="status"
        >
          <%= gettext(
            "Leftover-configuration check skipped: this file references only part of the transacted securities, so it reads as an incremental import rather than a full re-export. Re-run with a full export to check for renames."
          ) %>
        </p>

        <%!-- #1130 (board ux-design-2026-10-09/07-imports ⑤): a finding is a
             data note (UX-DR17), the parser warnings' move; each security
             links to its page, where the remedy is recorded. --%>
        <%!-- Sprint 23, Lane I (board ux-design-2026-11-03-sprint23-i1 ③):
             the note clamps; its title and its remedy sentence stay in the
             text, the security links, where the remedy is made, sit in the
             actions. --%>
        <AppShell.data_note
          :if={@unmatched_config != []}
          severity={:attention}
          id="import-unmatched-config"
          data-role="unmatched-config"
          clamp
        >
          <h3><%= gettext("Configured securities this import does not touch") %></h3>
          <p>
            <%= gettext(
              "These securities carry strategy configuration (category assignments or position targets) but match no entry in this file — likely a rename or ISIN change in Portfolio Performance. Remedy: record the ISIN change on the security (or, without an ISIN, rename it in-app to match, or remap it below), then re-run the import."
            ) %>
          </p>
          <:actions>
            <ul>
              <li :for={row <- @unmatched_config}>
                <.link href={"/securities/#{row.security.id}"}><bdi><%= row.security.name %></bdi></.link><%= if row.security.isin do %> · <%= row.security.isin %><% end %>
              </li>
            </ul>
          </:actions>
        </AppShell.data_note>

        <% missing = missing_mappings(assigns) %>
        <%= if not @applying and missing != [] do %>
          <p id="import-missing-hint" class="form-help" role="status">
            <%= gettext("Still to map before import:") %>
            <%= Enum.join(missing, ", ") %>
          </p>
        <% end %>

        <div class="actions">
          <button
            type="submit"
            id="pp-import-confirm"
            class="button-primary"
            phx-disable-with={gettext("Importing…")}
            disabled={not mapping_complete?(assigns) or @applying}
            aria-describedby={if missing != [], do: "import-missing-hint", else: nil}
          >
            <%= if @applying do %>
              <span class="import-spinner" aria-hidden="true"></span>
              <%= gettext("Importing…") %>
            <% else %>
              <%= gettext("Confirm import") %>
            <% end %>
          </button>
          <%!-- S35 L3 (#1495, N-22): a discard waits for a running import;
               the handler ignores one sent anyway. --%>
          <button type="button" id="pp-import-discard" phx-click="reset" disabled={@applying}>
            <%= gettext("Discard") %>
          </button>
        </div>
      </form>
      <%!-- H45, Q1 B: each open picker's search field belongs to a form of
           its own (its `form` attribute), so typing searches and Enter in it
           never submits the import. --%>
      <form
        :for={key <- @remap.open}
        id={"remap-search-#{key}"}
        phx-change="remap_search"
        phx-submit="remap_search"
      >
      </form>
    </section>
    """
  end

  defp render_done(assigns) do
    # Each file row the result names, by its number or, for a refund split
    # off a row, by that row's number and its kind (board 01, found while
    # drawing 1), read once for the page's lists.
    assigns =
      assign(assigns,
        file_rows: file_rows(assigns.preview),
        refused_rows: refused_rows(assigns.preview, assigns.row_errors)
      )

    ~H"""
    <section class="workspace-section import-done">
      <svg class="success-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor"
           stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
        <path d="M5 12l5 5L20 7" />
      </svg>
      <%!-- The closing act: where the focus lands once the import has
           landed; the confirm and „Verwerfen“, disabled while it applied,
           are gone with the form. --%>
      <h2 id="import-done-heading" class="result-focus-fallback" tabindex="-1">
        <%= gettext("Import complete") %>
      </h2>
      <p class="muted">
        <%= gettext("Created transactions: %{n}", n: @result.created_transactions) %>
        ·
        <%= gettext("Skipped duplicates: %{n}", n: @result.skipped_duplicates) %>
      </p>
      <%!-- #1313 (board 03 ②): the rows held back because another
           portfolio holds them, one line per portfolio, in the preview's
           words. --%>
      <p
        :for={group <- Map.get(assigns, :held_back_result, [])}
        class="muted"
        data-role="held-back-result"
      >
        <%= held_back_sentence(group) %>
      </p>
      <%!-- #1178 (board 07 ⑨): the record a first import created on a fresh
           instance, in #1173's preview words; the name and currency are
           stored data. --%>
      <p :if={@result.created_portfolio} class="muted" data-role="import-portfolio">
        <%= StoredText.isolate(
          gettext(
            "The import created the portfolio record “%{name}” (%{currency}) and booked into it.",
            name: StoredText.slot(:name),
            currency: StoredText.slot(:currency)
          ),
          name: @result.created_portfolio.name,
          currency: @result.created_portfolio.base_currency_code
        ) %>
      </p>

      <%!-- ADR-0053 §6 (board 09 A): the import confirmed before the
           correction leaves those bookings as they were (K8); the result
           says so, with the remedy, so nothing is dropped silently. --%>
      <div
        :if={Correction.confirmable(@corrections) != []}
        class="import-skipped"
        data-role="correction-not-applied"
      >
        <p class="muted">
          <%= ngettext(
            "One booking already imported with a different amount from the file is not corrected. Drop the same file again to correct it.",
            "%{count} bookings already imported with a different amount from the file are not corrected. Drop the same file again to correct them.",
            length(Correction.confirmable(@corrections))
          ) %>
        </p>
      </div>

      <%!-- #1207 (2) (board 07 ⑨): the rows the preview refused, first
           among the lists, each with its remedy, so a refused booking still
           to be booked by hand is not forgotten. A refused row the stored
           history already holds is not among them: it was imported before,
           and the correction section lists it. --%>
      <div
        :if={@refused_rows != []}
        class="import-skipped"
        data-role="refused-rows"
      >
        <p class="muted"><%= refused_rows_head(@preview, length(@refused_rows)) %></p>
        <ul>
          <li :for={err <- @refused_rows}><%= PrivacyMode.html(row_message(@preview, err.row || "?", shown_message(@preview, err))) %></li>
        </ul>
      </div>

      <%!-- Board 07, found while drawing 9: a real plural. --%>
      <p :if={@result.alias_matches != []} class="muted" data-role="alias-matches">
        <%= ngettext(
          "One record matched via a former ISIN.",
          "%{count} records matched via a former ISIN.",
          length(@result.alias_matches)
        ) %>
      </p>

      <%!-- #962 (board 07 ⑨): beside the former-ISIN line, the bookings that
           reached an account or a depot through a former name, per name. --%>
      <div
        :if={@result.former_name_matches != []}
        class="import-skipped"
        data-role="former-name-matches"
      >
        <p class="muted">
          <%= ngettext(
            "One booking booked through a former name:",
            "%{count} bookings booked through a former name:",
            @result.former_name_bookings
          ) %>
        </p>
        <ul>
          <li :for={match <- @result.former_name_matches}>
            <%= former_name_line(match, @existing_cash, @existing_depots) %>
          </li>
        </ul>
      </div>

      <%= if @result.security_overrides != [] do %>
        <p class="muted" data-role="security-overrides">
          <%!-- #1327: a real plural, as the former-ISIN and collapse lines. --%>
          <%= ngettext(
            "%{count} security was mapped manually.",
            "%{count} securities were mapped manually.",
            length(@result.security_overrides)
          ) %>
        </p>
      <% end %>

      <p :if={@result.collapsed_duplicates != []} class="muted" data-role="collapsed-duplicates">
        <%= collapsed_line(@preview, length(@result.collapsed_duplicates)) %>
      </p>

      <%= if @result.unresolved_entries != [] do %>
        <div class="import-skipped" data-role="unresolved-entries">
          <p class="muted">
            <%!-- Board 01, found while drawing 1: a real plural, as the
                 skipped records' heading has. --%>
            <%= ngettext(
              "One record could not be resolved to a security and was not imported:",
              "%{count} records could not be resolved to a security and were not imported:",
              length(@result.unresolved_entries)
            ) %>
          </p>
          <ul>
            <%= for unresolved <- @result.unresolved_entries do %>
              <li>
                <%= row_reason(@preview, row_label(@file_rows, unresolved.row), unresolved_reason(unresolved)) %>
              </li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%!-- ADR-0050 §4 (board 04, board 04b): what remembering each remapped
           file name did, so a remembered name never changes master data
           without a word. --%>
      <%= if @result.remembered_names != [] do %>
        <div class="import-skipped" data-role="remembered-names">
          <p class="muted"><%= gettext("Remembered for future imports:") %></p>
          <ul>
            <li :for={remembered <- @result.remembered_names}>
              <%= remembered_line(remembered, @existing_cash, @existing_depots) %>
            </li>
          </ul>
        </div>
      <% end %>

      <%!-- ADR-0050 §3 (board 04): the skipped duplicates grouped by the layer
           that caught them. The identical rows of a re-import are the
           expected mass and stay closed; a retired hash and the economic
           layer are worth a look and stand open. --%>
      <%= if @result.duplicate_entries != [] do %>
        <div class="import-skipped" data-role="duplicate-entries">
          <p class="muted">
            <%= ngettext(
              "Skipped one record already booked:",
              "Skipped %{count} records already booked:",
              length(@result.duplicate_entries)
            ) %>
          </p>
          <%= for {layer, entries} <- duplicate_groups(@result.duplicate_entries, @corrections) do %>
            <details
              class="dup-group"
              data-role="duplicate-group"
              data-layer={layer}
              open={layer != :hash}
            >
              <summary class="disclosure-summary">
                <AppShell.icon name={:chevron_right} size={14} class="disclosure-chevron" />
                <span><b><%= length(entries) %></b> · <%= duplicate_reason(%{layer: layer}) %></span>
              </summary>
              <ul>
                <li :for={dup <- entries}>
                  <%= PrivacyMode.html(row_described(@preview, row_label(@file_rows, dup.row), row_description(@file_rows, dup.row))) %><%= if dup[:stored] do %> — <%= PrivacyMode.html(gettext("%{amount} stored", amount: dup.stored)) %><% end %>
                </li>
              </ul>
            </details>
          <% end %>
        </div>
      <% end %>

      <%!-- ADR-0050 §2's third limit (board 04b): a row booked on or before a
           set balance a merge adjusted is inserted, and that balance absorbs
           its amount. Listed with the balance, never silent. --%>
      <%= if @result.behind_restated_anchor != [] do %>
        <div class="import-skipped" data-role="behind-restated-anchor">
          <p class="muted">
            <%= ngettext(
              "One booking lies on or before a set balance a merge adjusted; that balance absorbs its amount:",
              "%{count} bookings lie on or before a set balance a merge adjusted; that balance absorbs their amounts:",
              length(@result.behind_restated_anchor)
            ) %>
          </p>
          <ul>
            <li :for={behind <- @result.behind_restated_anchor}>
              <%= PrivacyMode.html(row_behind_anchor(@preview,
                row: row_label(@file_rows, behind.row),
                description: row_description(@file_rows, behind.row),
                account: account_name(@existing_cash, behind.cash_account_id),
                date: Format.date(behind.anchor_date)
              )) %>
            </li>
          </ul>
        </div>
      <% end %>

      <%!-- ADR-0050 §5: a transfer whose two sides lead to one account or
           depot is void, skipped and listed, never an abort. --%>
      <%= if @result.internal_transfers != [] do %>
        <div class="import-skipped" data-role="internal-transfers">
          <p class="muted">
            <%= ngettext(
              "Skipped one internal transfer: both sides lead to the same account or depot.",
              "Skipped %{count} internal transfers: both sides lead to the same account or depot.",
              length(@result.internal_transfers)
            ) %>
          </p>
          <ul>
            <%= for transfer <- @result.internal_transfers do %>
              <li>
                <%= row_internal_transfer(@preview,
                  row: transfer.row,
                  kind: kind_label(transfer.kind),
                  date: transfer.date && Format.date(transfer.date),
                  from: transfer.pp_name,
                  to: transfer.pp_counter_name
                ) %>
              </li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <%= if @result.skipped_entries != [] do %>
        <div class="import-skipped" data-role="skipped-entries">
          <p class="muted">
            <%= ngettext(
              "Skipped one unimportable record:",
              "Skipped %{count} unimportable records:",
              length(@result.skipped_entries)
            ) %>
          </p>
          <ul>
            <%= for skip <- @result.skipped_entries do %>
              <li>
                <%= row_reason(@preview, row_label(@file_rows, skip.row), skip_reason(@file_rows, skip)) %>
              </li>
            <% end %>
          </ul>
        </div>
      <% end %>

      <div class="summary">
        <div class="import-stat-card">
          <span class="label"><%= gettext("Securities") %></span>
          <span class="value"><%= @result.created_securities %></span>
        </div>
        <div class="import-stat-card">
          <span class="label"><%= pgettext("import summary", "Cash accounts") %></span>
          <span class="value"><%= @result.created_cash_accounts %></span>
        </div>
        <div class="import-stat-card">
          <span class="label"><%= gettext("Depots") %></span>
          <span class="value"><%= @result.created_securities_accounts %></span>
        </div>
      </div>

      <div class="actions">
        <button type="button" class="button-primary" phx-click="reset">
          <%= gettext("Import another file") %>
        </button>
        <.link href="/transactions" class="button-secondary"><%= gettext("View transactions") %></.link>
      </div>
    </section>
    """
  end

  defp depot_cash_choices(cash_pp_names, existing_cash, option_tags) do
    Enum.map(cash_pp_names, &{"pp:#{&1}", gettext("(import) %{name}", name: &1)}) ++
      Enum.map(existing_cash, &{"existing:#{&1.id}", account_label(option_tags, :cash, &1)})
  end

  # The one label per kind (PortfolixirWeb.TransactionKindLabel); a kind the
  # ledger does not know is shown as it is.
  @labelled_kinds Portfolixir.Ledger.Transaction.kinds()

  defp kind_label(kind) when kind in @labelled_kinds, do: TransactionKindLabel.label(kind)
  defp kind_label(other), do: other

  # --- upload + parse + mapping events ---

  @impl true
  def handle_event("validate", _params, socket), do: {:noreply, socket}

  def handle_event("parse", _params, socket), do: {:noreply, socket}

  # Board 07 ②, pick N20 A (#1180): a change of what the apply books under
  # (an account, a depot's cash account, a security) counts the file again
  # under the operator's mapping. One dry run runs at a time: a change made
  # while one runs is counted when it answers (`recount_if_due/1`).
  def handle_event("mapping_changed", params, socket) do
    current = socket.assigns.mapping
    mapping = mapping_from_params(params, socket.assigns)
    socket = socket |> close_picked(current, mapping) |> know_chosen(mapping)
    changed? = count_basis(mapping) != count_basis(current)
    mapping = Map.put(mapping, :recount, Map.get(current, :recount, false) or changed?)
    PreviewStore.put_mapping(socket.assigns.session_token, mapping)

    {:noreply,
     socket
     |> assign(:mapping, mapping)
     |> assign_remember_outcomes()
     |> recount_if_due()}
  end

  # H45, Q1 B: a row's picker opens on the operator's ask, for a key the
  # preview's resolution plan handed out, with nothing suggested.
  def handle_event("open_remap", %{"key" => key}, socket) when is_binary(key) do
    if Enum.any?(socket.assigns.security_resolutions, &(&1.key == key)) do
      {:noreply,
       update(socket, :remap, fn remap ->
         %{
           remap
           | open: Enum.uniq(remap.open ++ [key]),
             query: Map.put(remap.query, key, ""),
             hits: Map.put(remap.hits, key, [])
         }
       end)}
    else
      {:noreply, socket}
    end
  end

  # The search of an open picker: the catalog by name, ISIN, WKN and ticker,
  # on the server, capped; an empty query lists nothing.
  def handle_event("remap_search", %{"remap" => given}, socket) do
    remap = socket.assigns.remap

    searches =
      for {key, %{"q" => q}} <- LiveParam.map(given),
          key in remap.open,
          is_binary(q),
          do: {key, q |> String.slice(0, @max_remap_query) |> String.trim()}

    {:noreply, Enum.reduce(searches, socket, fn {key, q}, acc -> remap_search(acc, key, q) end)}
  end

  def handle_event("apply", _params, socket) when socket.assigns.applying do
    {:noreply, socket}
  end

  # A push from a stale tab before any file is parsed has nothing to apply:
  # the import task would crash on the missing preview (#1019).
  def handle_event("apply", _params, socket) when is_nil(socket.assigns.preview) do
    {:noreply, socket}
  end

  def handle_event("apply", params, socket) do
    mapping = mapping_from_params(params, socket.assigns)
    socket = assign(socket, :mapping, mapping)

    case build_apply_params(mapping, socket.assigns) do
      {:ok, applier_params} ->
        preview = socket.assigns.preview

        {:noreply,
         socket
         |> assign(:applying, true)
         |> assign(:error, nil)
         |> CappedAsync.start_async(:apply_import, fn ->
           await_apply_gate()
           Imports.apply(preview, applier_params)
         end)}

      {:error, message} ->
        {:noreply, assign(socket, :error, message)}
    end
  end

  # --- S35 L3 begin ---
  # #1495 (N-22): a discard while an import applies neither stops it nor
  # may lift the double-submit guard under it; it waits, and the button is
  # disabled meanwhile.
  def handle_event("reset", _params, socket) when socket.assigns.applying do
    {:noreply, socket}
  end

  # --- S35 L3 end ---

  def handle_event("reset", _params, socket) do
    PreviewStore.delete(socket.assigns.session_token)

    {:noreply,
     socket
     |> assign(:stage, :idle)
     |> assign(:preview, nil)
     |> assign(:applying, false)
     |> assign(:result, nil)
     |> assign(:error, nil)
     |> assign_correction_idle()
     |> assign(:mapping, blank_mapping())
     |> assign_security_resolutions(nil)
     |> assign_account_states(nil)
     |> assign_corrections(nil)
     |> assign_remember_outcomes()
     |> reload_lookups()}
  end

  def handle_event("copy_parser_warnings", _params, socket) do
    text =
      case socket.assigns.preview do
        %Preview{} = preview -> parser_warning_text(socket.assigns.row_errors, preview)
        _ -> ""
      end

    {:noreply, push_event(socket, "copy-to-clipboard", %{text: text})}
  end

  # ADR-0053 §6 (board 09, pick J9 = A): the correction section's own
  # confirm, apart from "Confirm import". It opens only on a listed booking,
  # and runs once at a time.
  def handle_event("open_correction", _params, socket) do
    {:noreply,
     assign(
       socket,
       :correcting,
       not socket.assigns.corrections_pending and
         Correction.confirmable(socket.assigns.corrections) != []
     )}
  end

  def handle_event("cancel_correction", _params, socket),
    do: {:noreply, assign(socket, :correcting, false)}

  def handle_event("confirm_correction", _params, socket) do
    if socket.assigns.correction_running or socket.assigns.corrections_pending or
         Correction.confirmable(socket.assigns.corrections) == [],
       do: {:noreply, assign(socket, :correcting, false)},
       else: confirm_correction(socket)
  end

  def handle_event("dismiss_correction_result", _params, socket),
    do: {:noreply, assign(socket, :correction_result, nil)}

  # An event this page does not know, or a payload it cannot read, changes
  # nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # Only the lines that carry a confirm are written (ADR-0053 A10–A12);
  # with none, the section has no confirm and a pushed one changes nothing.
  # The confirm sends the lines its dialog offered, and writes only those
  # that still carry a confirm under its lock; one found there that the
  # dialog did not offer is named, not written (ADR-0053's note of
  # 2026-10-31 under A12, #1205).
  defp confirm_correction(socket) do
    preview = socket.assigns.preview

    listed =
      socket.assigns.corrections
      |> Correction.confirmable()
      |> Enum.map(&{&1.row, &1.transaction.id})

    {:noreply,
     socket
     |> assign(:correcting, false)
     |> assign(:correction_running, true)
     |> assign(:correction_result, {:busy, gettext("Correcting…")})
     |> CappedAsync.start_async(:correct_cash, fn ->
       Imports.correct_listed_cash(Imports.correction_actor(), preview, listed)
     end)}
  end

  @impl true
  def handle_info({:park_preview, park}, socket) do
    # Only the preview this page still shows: a reset, an apply or another
    # upload in between has moved on, and parking it would bring it back.
    if socket.assigns.stage == :preview and Map.get(socket.assigns, :park) == park do
      PreviewStore.put(
        socket.assigns.session_token,
        socket.assigns.preview,
        socket.assigns.mapping,
        summary: parked_summary(socket)
      )
    end

    {:noreply, socket}
  end

  # Board 07, found while drawing 10 (DESIGN.md 2026-08-22, the
  # seconds-class rule): a recount still running after half a second shows
  # its cue; one that answers sooner never does.
  def handle_info({:recount_cue, token}, socket) do
    if token == socket.assigns.counts_token and socket.assigns.account_states.pending,
      do: {:noreply, assign(socket, :recount_cue, token)},
      else: {:noreply, socket}
  end

  def handle_info(_message, socket), do: {:noreply, socket}

  @impl true
  # The one dry run answers the counts and, from the same simulated run,
  # the correction's economic keys (ADR-0053 A12, #1205): a correction
  # waiting for them is listed again with them. After the import the page
  # shows no counts, so only the keys are taken.
  def handle_async(:refine_counts, {:ok, {token, counts}}, socket) do
    if token == socket.assigns.counts_token do
      socket =
        if socket.assigns.stage == :preview,
          do: take_refined_counts(socket, counts),
          else: update(socket, :account_states, &Map.put(&1, :pending, false))

      {:noreply,
       socket
       |> take_correction_keys(Map.get(counts, :economic_keys, :error))
       |> recount_if_due()
       |> repark()}
    else
      {:noreply, socket}
    end
  end

  # The hash-layer counts stand when the dry run fails, and every withheld
  # row stays withheld (#1195); the correction keeps what the hash lookup
  # found.
  def handle_async(:refine_counts, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> update(:account_states, &Map.put(&1, :pending, false))
     |> take_correction_keys(:error)
     |> repark()}
  end

  def handle_async(:apply_import, {:ok, {:ok, result}}, socket) do
    PreviewStore.delete(socket.assigns.session_token)

    {:noreply,
     socket
     |> assign(:applying, false)
     |> assign(:stage, :done)
     |> assign(:result, result)
     |> assign(:held_back_result, held_back_result(result))
     |> assign(:error, nil)
     |> reload_lookups()
     |> assign_corrections(socket.assigns.preview)
     |> refine_if_pending(socket.assigns.preview)
     |> focus_done_heading()}
  end

  # ADR-0050 §10: an account the mapping names has been merged away (or
  # deleted) since the preview opened. Nothing was written; the account
  # mapping is recomputed from the current accounts, keeping the bucket tag
  # and the security choices, and the user reviews it before confirming.
  def handle_async(
        :apply_import,
        {:ok, {:error, {:resolution_diverged, %{kind: kind}}}},
        socket
      )
      when kind in [:cash_account, :securities_account] do
    {:noreply,
     socket
     |> assign(:applying, false)
     |> refresh_accounts()
     |> assign(
       :error,
       gettext(
         "An account mapped in this preview was merged or deleted since it was opened. The account mapping was refreshed from the current accounts; review it before confirming again. Nothing was written."
       )
     )}
  end

  # Preview→apply revalidation abort (ADR-0029 §2): the data changed while
  # the preview was open. Re-run the ladder so the user reviews the CURRENT
  # resolutions before confirming again — and read the accounts and the
  # counts again as the account clause does, since a row that missed its
  # hash since the preview is what makes a security row need a decision
  # again (#923).
  def handle_async(:apply_import, {:ok, {:error, {:resolution_diverged, _key}}}, socket) do
    {:noreply,
     socket
     |> assign(:applying, false)
     |> assign_security_resolutions(socket.assigns.preview)
     |> refresh_accounts()
     |> assign(
       :error,
       gettext(
         "Security data changed while this preview was open — the re-checked matching differs from the approved set. The refreshed preview needs a fresh review before confirming."
       )
     )}
  end

  def handle_async(:apply_import, {:ok, {:error, reason}}, socket) do
    {:noreply,
     socket
     |> assign(:applying, false)
     |> assign(:error, apply_error_message(reason, socket.assigns.preview))}
  end

  def handle_async(:apply_import, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:applying, false)
     |> assign(:error, gettext("Import failed unexpectedly. Please try again."))}
  end

  # The result stands where the section stood (board 09 A); the bookings are
  # read again, so the section shows only what is still to correct.
  def handle_async(:correct_cash, {:ok, {:ok, corrected, found_since}}, socket) do
    {:noreply,
     socket
     |> assign(:correction_running, false)
     |> assign(:correction_result, correction_result(corrected, found_since))
     |> assign_corrections(socket.assigns.preview)
     |> refine_if_pending(socket.assigns.preview)
     |> repark()}
  end

  def handle_async(:correct_cash, {:ok, {:error, %{row: row, reason: reason}}}, socket) do
    {:noreply,
     socket
     |> assign(:correction_running, false)
     |> assign(
       :correction_result,
       {:problem,
        correction_refused(socket.assigns.preview,
          row: row_label(file_rows(socket.assigns.preview), row),
          reason: correction_refusal(reason)
        )}
     )
     |> assign_corrections(socket.assigns.preview)
     |> refine_if_pending(socket.assigns.preview)
     |> repark()}
  end

  def handle_async(:correct_cash, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:correction_running, false)
     |> assign(
       :correction_result,
       {:problem, gettext("The correction failed unexpectedly. Nothing was corrected.")}
     )
     |> assign_corrections(socket.assigns.preview)
     |> refine_if_pending(socket.assigns.preview)
     |> repark()}
  end

  # --- S35 closing act begin ---
  # The buttons that held the focus while the import applied, disabled then
  # (#1495), went with the form; the done page's heading takes it (Sprint
  # 34's process finding 2), never <body>.
  defp focus_done_heading(socket),
    do: push_event(socket, "focus-into-view", %{id: "import-done-heading"})

  # --- S35 closing act end ---

  # The accounts, their resolutions and the counts read again, and the
  # account mapping rebuilt from the current accounts, keeping the bucket tag
  # and the security choices (ADR-0050 §10): the database changed since the
  # preview opened, and a prefill read before it may name what is gone.
  defp refresh_accounts(socket) do
    socket =
      socket
      |> reload_lookups()
      |> assign_account_states(socket.assigns.preview)
      |> assign_corrections(socket.assigns.preview)

    fresh = initial_mapping_for(socket.assigns.preview, socket.assigns.account_states)

    mapping =
      Map.merge(socket.assigns.mapping, %{
        cash: fresh.cash,
        depot: fresh.depot,
        prefill: fresh.prefill
      })

    PreviewStore.put_mapping(socket.assigns.session_token, mapping)

    socket
    |> assign(:mapping, mapping)
    |> assign_remember_outcomes()
    |> count_under_mapping()
    |> repark()
  end

  # The path comes from LiveView's own managed upload temp file, not from
  # user input, so there is no traversal surface here.
  # sobelow_skip ["Traversal.FileModule"]
  defp handle_upload_progress(:pp_file, entry, socket) do
    if entry.done? do
      [{body, filename}] =
        consume_uploaded_entries(socket, :pp_file, fn %{path: path}, e ->
          {:ok, {File.read!(path), e.client_name}}
        end)

      case Imports.parse_portfolio_performance(body, filename: filename) do
        {:ok, %Preview{} = preview} ->
          socket =
            socket
            |> assign(:stage, :preview)
            |> assign(:preview, preview)
            |> assign(:error, nil)
            |> assign_correction_idle()
            |> reload_lookups()
            |> assign_preview_pp_names(preview)
            |> assign_security_resolutions(preview)
            |> assign_account_states(preview)
            |> assign_corrections(preview)

          socket =
            socket
            |> assign(:mapping, initial_mapping_for(preview, socket.assigns.account_states))
            |> assign_remember_outcomes()
            |> count_under_mapping()

          # E25 S5 (F33): parked only once it has rendered. The message is
          # handled after this callback's render, so a preview whose first
          # render fails is never parked to fail again on every remount.
          park = make_ref()
          send(self(), {:park_preview, park})

          {:noreply, assign(socket, :park, park)}

        {:error, reason} ->
          {:noreply, assign(socket, :error, parse_error_message(reason))}
      end
    else
      {:noreply, socket}
    end
  end

  # --- helpers ---

  defp reload_lookups(socket) do
    existing_cash = Portfolios.list_cash_accounts()
    existing_depots = Portfolios.list_securities_accounts()

    socket
    |> assign(:existing_cash, existing_cash)
    |> assign(:existing_depots, existing_depots)
    # #1173: on an instance with no portfolio record the apply creates the
    # internal default one (ADR-0024), and the preview says so.
    |> assign(:portfolio_missing, Portfolios.count_portfolios() == 0)
    # #1313: the portfolio the page books into, named by a held-back group's
    # switch ("books the entries a second time, in …").
    |> assign(:target_portfolio_name, target_portfolio_name())
    |> assign(:option_tags, option_tags(existing_cash, existing_depots))
    |> assign(:account_names, %{
      "cash" => Map.new(existing_cash, &{&1.id, &1.name}),
      "depot" => Map.new(existing_depots, &{&1.id, &1.name})
    })
    |> assign_new(:cash_pp_names, fn -> [] end)
    |> assign_new(:depot_pp_names, fn -> [] end)
    |> assign_new(:row_names, fn -> row_names([], []) end)
  end

  defp target_portfolio_name do
    case Portfolios.first_portfolio() do
      nil -> Portfolios.default_portfolio_attrs().name
      portfolio -> portfolio.name
    end
  end

  defp assign_preview_pp_names(socket, preview) do
    cash_pp_names = Mapping.unique_cash_pp_names(preview)
    depot_pp_names = Mapping.unique_depot_pp_names(preview)

    socket
    |> assign(:cash_pp_names, cash_pp_names)
    |> assign(:depot_pp_names, depot_pp_names)
    |> assign(:row_names, row_names(cash_pp_names, depot_pp_names))
  end

  # E25 S5 (F42): the server-side map from a row's opaque key, the only thing
  # a field name carries, back to the file's name. A key the preview did not
  # hand out addresses nothing.
  defp row_names(cash_pp_names, depot_pp_names) do
    %{
      "cash" => Map.new(cash_pp_names, &{Mapping.row_key("cash", &1), &1}),
      "depot" => Map.new(depot_pp_names, &{Mapping.row_key("depot", &1), &1})
    }
  end

  defp maybe_assign_preview_pp_names(socket, nil), do: socket

  defp maybe_assign_preview_pp_names(socket, preview),
    do: assign_preview_pp_names(socket, preview)

  # --- what each account row says (ADR-0050 §3, §4; boards 04 and 04b) ---

  @empty_counts %{
    hash: 0,
    retired: 0,
    unimportable: 0,
    economics: 0,
    internal_transfer: 0,
    held_back: 0,
    new: 0
  }

  # How each file name resolves (the prefill's own resolution) and how many
  # of the file's bookings each name carries per first-check layer, read
  # once per preview: both are reads of the database as it is now, and the
  # apply re-checks both.
  #
  # The counts come in two passes (the closing act, EH-1): the hash layers
  # are one read and render at once; the dry run that judges the rest the
  # way the apply does costs what the apply costs, so it runs in the
  # background and refines the counts when it answers. The page is never
  # frozen by a large file, and a stale answer (another file, a reset) is
  # dropped by its token.
  #
  # The names unknown to the stored history (ADR-0050 §2 as amended on
  # 2026-10-07, #904) are read from the first pass, on the stored content
  # hashes alone. The refined pass can only release one (the amendment of
  # 2026-10-09, #1195): a name whose rows the dry run finds all booked on its
  # resolution. Until it answers, `pending` holds, and a withheld row says
  # its count is provisional.
  defp assign_account_states(socket, nil) do
    socket
    |> assign(:counts_token, nil)
    |> assign(:account_states, %{
      resolutions: %{"cash" => %{}, "depot" => %{}},
      counts: %{
        "cash" => %{},
        "depot" => %{},
        "security" => %{},
        "held_back" => [],
        "amounts" => :error,
        total: @empty_counts
      },
      unseen: %{"cash" => MapSet.new(), "depot" => MapSet.new()},
      pending: false,
      refined: false
    })
  end

  defp assign_account_states(socket, %Preview{} = preview) do
    %{cash_accounts: cash, depots: depots} = Imports.resolve_accounts(preview)

    counts =
      Imports.reimport_counts(preview,
        dry_run: false,
        include_portfolios: included_portfolios(Map.get(socket.assigns, :mapping))
      )

    socket
    |> assign(:account_states, %{
      resolutions: %{"cash" => cash, "depot" => depots},
      counts: state_counts(counts),
      unseen: unseen_sets(counts.unseen_names),
      pending: false,
      refined: false
    })
    |> refine_counts(preview)
  end

  defp unseen_sets(%{cash_accounts: cash, depots: depots}),
    do: %{"cash" => MapSet.new(cash), "depot" => MapSet.new(depots)}

  # The security rows are counted on the hash layers alone (#923), so the
  # refined pass leaves them as the first pass had them.
  defp state_counts(counts) do
    %{
      "cash" => counts.cash_accounts,
      "depot" => counts.depots,
      "security" => counts.securities,
      "held_back" => Map.get(counts, :held_back, []),
      "amounts" => Map.get(counts, :amounts, :error),
      total: counts.total
    }
  end

  # Board 07 ②, pick N20 A (#1180): once the operator has changed what the
  # apply books under, the dry run counts under the operator's mapping
  # (`dry_run_mapping/1`), so a row's count is what the confirm skips and
  # books; before, under the prefill, as the apply resolves an unmapped
  # name. The correction's economic keys are always read under the prefill,
  # as its confirm reads them (ADR-0053 A12), so a correction still waiting
  # for them costs the mapped count a second run.
  defp refine_counts(socket, preview) do
    if connected?(socket) do
      token = make_ref()
      mapped = dry_run_mapping(socket.assigns)
      include = included_portfolios(Map.get(socket.assigns, :mapping))
      keys? = Map.get(socket.assigns, :corrections_pending, true)
      Process.send_after(self(), {:recount_cue, token}, @recount_cue_after_ms)

      socket
      |> assign(:counts_token, token)
      |> assign(:counts_basis, socket.assigns |> Map.get(:mapping) |> count_basis())
      |> assign(:counts_mapped, mapped != nil)
      |> assign(:recount_cue, nil)
      |> update(:account_states, &Map.put(&1, :pending, true))
      |> CappedAsync.start_async(:refine_counts, fn ->
        await_refine_gate()
        {token, refined_counts(preview, mapped, keys?, include)}
      end)
    else
      assign(socket, :counts_token, nil)
    end
  end

  defp refined_counts(preview, nil, _keys?, include),
    do: Imports.reimport_counts(preview, economic_keys: true, include_portfolios: include)

  defp refined_counts(preview, mapped, keys?, include) do
    counts = Imports.reimport_counts(preview, mapping: mapped, include_portfolios: include)

    keys =
      if keys?,
        do: preview |> Imports.reimport_counts(economic_keys: true) |> Map.fetch!(:economic_keys),
        else: :error

    Map.put(counts, :economic_keys, keys)
  end

  # What the apply books under, per row, as the counts compare it: the
  # account rows' choices and the security rows'.
  defp count_basis(nil), do: nil

  defp count_basis(mapping),
    do: %{
      "cash" => mapping.cash,
      "depot" => mapping.depot,
      "security" => Map.get(mapping, :security, %{}),
      "include" => included_portfolios(mapping)
    }

  # ADR-0050 as amended on 2026-11-01 (#1313, board 03 ②, Q2 = A): the
  # other portfolios whose held-back group the operator switched on ("Take
  # over anyway"); a mapping parked before the switch includes none.
  defp included_portfolios(%{include: include}) when is_list(include), do: include
  defp included_portfolios(_mapping), do: []

  # The counts on the page answer the mapping just built (an upload, the
  # accounts read again); the dry run under way counts under it too.
  defp count_under_mapping(socket) do
    basis = count_basis(socket.assigns.mapping)

    socket
    |> assign(:counts_basis, basis)
    |> update(:account_states, &Map.put(&1, :counted, basis))
  end

  # A change the shown counts do not answer, and no dry run under way.
  defp recount_if_due(socket) do
    if socket.assigns.stage == :preview and not socket.assigns.account_states.pending and
         recount_due?(socket.assigns),
       do: refine_counts(socket, socket.assigns.preview),
       else: socket
  end

  defp recount_due?(%{mapping: mapping, account_states: states}) do
    Map.get(mapping, :recount, false) and
      Map.get(states, :counted) not in [nil, count_basis(mapping)]
  end

  # The operator's choices as the mapped apply takes them, for the dry run
  # (`Imports.reimport_counts/2`'s `mapping:`): every decided account row,
  # every depot whose target and cash account are decided, every security
  # row's remap or explicit creation. A row left open resolves as the
  # prefill does. Nil until the operator has changed one.
  defp dry_run_mapping(%{mapping: mapping} = assigns) when is_map(mapping) do
    if Map.get(mapping, :recount, false) do
      cash =
        for {pp_name, choice} <- mapping.cash,
            {:ok, value} <- [parse_depot_target(choice)],
            into: %{},
            do: {pp_name, value}

      depots =
        for {pp_name, %{"target" => target_str, "cash" => cash_str}} <- mapping.depot,
            {:ok, target} <- [parse_depot_target(target_str)],
            {:ok, cash_ref} <- [parse_depot_cash(cash_str, target, cash, assigns)],
            not is_binary(cash_ref) or Map.has_key?(cash, cash_ref),
            into: %{},
            do: {pp_name, %{target: target, cash: cash_ref}}

      securities =
        for res <- assigns.security_resolutions,
            {:mapping, value} <- [dry_run_security(res, mapping)],
            into: %{},
            do: {res.key, value}

      %{cash_accounts: cash, depots: depots, security_mappings: securities}
    end
  end

  defp dry_run_mapping(_assigns), do: nil

  defp dry_run_security(%{status: :matched}, _mapping), do: :none

  defp dry_run_security(res, mapping) do
    case {res.status, security_choice(mapping, res)} do
      {_status, "existing:" <> id_str} ->
        case LiveParam.fetch_id(id_str) do
          {:ok, id} -> {:mapping, {:existing, id}}
          :error -> :none
        end

      {status, "create"} when status != :create ->
        {:mapping, :create}

      _open ->
        :none
    end
  end

  # --- S35 L3 begin ---
  # The test seam #1495 needs, the refine gate's twin (`await_refine_gate/0`):
  # a test that names itself under `:imports_apply_gate` holds an apply its
  # page started (the test is among the task's callers) until it releases
  # it; every other apply runs at once.
  defp await_apply_gate do
    gate = Application.get_env(:portfolixir, :imports_apply_gate)

    if is_pid(gate) and gate in Process.get(:"$callers", []) do
      send(gate, {:imports_apply_gate, self()})

      # No timeout: the task ends with the page that started it.
      receive do
        {:imports_apply_gate, :release} -> :ok
      end
    end

    :ok
  end

  # --- S35 L3 end ---

  # The test seam P10 needs (ADR-0050 as amended on 2026-10-09): a test that
  # names itself under `:imports_refine_gate` reads the page before the dry
  # run answers. A refinement started on that test's behalf (the test is
  # among the task's callers) tells it so and waits for its release; every
  # other one, and every one outside such a test, runs at once.
  defp await_refine_gate do
    gate = Application.get_env(:portfolixir, :imports_refine_gate)

    if is_pid(gate) and gate in Process.get(:"$callers", []) do
      send(gate, {:imports_refine_gate, self()})

      # No timeout: the task ends with the page that started it.
      receive do
        {:imports_refine_gate, :release} -> :ok
      end
    end

    :ok
  end

  # A withheld row whose count the dry run may still change (#1195).
  defp provisional?(states, group, pp_name),
    do: Map.get(states, :pending, false) and unseen?(states, group, pp_name)

  # The dry run's answer (ADR-0050 as amended on 2026-10-09, point 2): the
  # refined counts, and the names it releases. A released name loses the
  # note and takes its prefill, into the mapping and into the record of what
  # the preview prefilled (so a choice changed from it is a remap to
  # remember), unless the operator has already chosen for that row: a choice
  # stands. The answer only releases, so a name the first pass prefilled is
  # never withheld by it. A dry run that stopped answers the hash layers'
  # counts and names every name the first pass named, so it releases nothing.
  #
  # A count under the operator's mapping (#1180) releases nothing: a release
  # is judged on the name's own resolution, and the operator has already
  # chosen. The counts then answer the mapping the run started under, or,
  # where nothing changed since, the mapping with its released rows.
  defp take_refined_counts(socket, counts) do
    states = socket.assigns.account_states
    mapped? = Map.get(socket.assigns, :counts_mapped, false)
    refined = if mapped?, do: states.unseen, else: unseen_sets(counts.unseen_names)
    started_under = Map.get(socket.assigns, :counts_basis)
    unchanged? = started_under == count_basis(socket.assigns.mapping)

    unseen =
      Map.new(states.unseen, fn {group, set} ->
        {group, MapSet.intersection(set, refined[group])}
      end)

    released =
      for {group, set} <- states.unseen,
          pp_name <- MapSet.difference(set, unseen[group]),
          do: {group, pp_name}

    states =
      states
      |> Map.merge(%{counts: state_counts(counts), unseen: unseen, pending: false})
      |> Map.put(:refined, true)

    socket = socket |> assign(:account_states, states) |> prefill_released(released)
    counted = if unchanged?, do: count_basis(socket.assigns.mapping), else: started_under
    update(socket, :account_states, &Map.put(&1, :counted, counted))
  end

  defp prefill_released(socket, []), do: socket

  defp prefill_released(socket, released) do
    states = socket.assigns.account_states

    mapping =
      Enum.reduce(released, socket.assigns.mapping, fn {group, pp_name}, mapping ->
        value = prefill(false, resolution(states, group, pp_name), pp_name)

        if released_unchosen?(mapping, group, pp_name),
          do:
            mapping
            |> put_row_choice(group, pp_name, value)
            |> put_in([:prefill, group, pp_name], value),
          else: mapping
      end)

    # A late answer parks its release only onto this page's own preview:
    # another tab of the session may have parked another file since.
    if parked_here?(socket), do: PreviewStore.put_mapping(socket.assigns.session_token, mapping)

    socket
    |> assign(:mapping, mapping)
    |> assign_remember_outcomes()
  end

  # A withheld row the operator has not chosen for: it still shows the
  # preview's own (empty) prefill.
  defp released_unchosen?(mapping, group, pp_name) do
    prefilled = get_in(mapping, [:prefill, group, pp_name])

    is_map_key(Map.fetch!(mapping, mapping_group(group)), pp_name) and
      row_choice(mapping, group, pp_name) in [prefilled, nil, ""] and prefilled in [nil, ""]
  end

  defp mapping_group("cash"), do: :cash
  defp mapping_group("depot"), do: :depot

  defp row_choice(mapping, "cash", pp_name), do: Map.get(mapping.cash, pp_name)
  defp row_choice(mapping, "depot", pp_name), do: get_in(mapping.depot, [pp_name, "target"])

  defp put_row_choice(mapping, "cash", pp_name, value),
    do: %{mapping | cash: Map.put(mapping.cash, pp_name, value)}

  defp put_row_choice(mapping, "depot", pp_name, value),
    do: %{mapping | depot: Map.update!(mapping.depot, pp_name, &Map.put(&1, "target", value))}

  defp row_counts(states, group, pp_name),
    do: states.counts |> Map.fetch!(group) |> Map.get(pp_name, @empty_counts)

  defp resolution(states, group, pp_name),
    do: states.resolutions |> Map.fetch!(group) |> Map.get(pp_name, :none)

  # A file name no booking was imported under, while the file's other names
  # have bookings (ADR-0050 §2 as amended on 2026-10-07; board 01 ①, pick
  # L1 = A): it gets no prefill, whatever its resolution, and the row says
  # why, until the dry run's answer releases it (#1195).
  defp unseen?(states, group, pp_name),
    do: states.unseen |> Map.fetch!(group) |> MapSet.member?(pp_name)

  # ADR-0050 §4 (board 04b, G4b-A): "+ Create new: X" is impossible when the
  # name guard refuses X — another account's live or former name. That is
  # exactly what the prefill's resolution found, so the reason is read from
  # it: nil when X is free.
  defp create_refusal(states, group, pp_name, account_names) do
    case resolution(states, group, pp_name) do
      :none ->
        nil

      {:ok, _id, :live} ->
        gettext("an account already has this name")

      {:ok, id, :former} ->
        gettext("a former name of %{account}",
          account: Map.get(account_names[group], id, "##{id}")
        )

      {:ambiguous, :live, ids} ->
        ngettext("the name of %{count} account", "the name of %{count} accounts", length(ids))

      {:ambiguous, :former, ids} ->
        ngettext(
          "a former name of %{count} account",
          "a former name of %{count} accounts",
          length(ids)
        )
    end
  end

  # A row whose file name is ambiguous needs no decision when none of its
  # bookings is new: a hash hit resolves nothing (ADR-0050 §3; board 04,
  # note 4).
  defp decision_needed?(states, group, pp_name) do
    case resolution(states, group, pp_name) do
      {:ambiguous, _tier, _ids} -> row_counts(states, group, pp_name).new > 0
      _resolved -> true
    end
  end

  # --- the security picker (H45; board ux-design-2026-10-27/02-imports-mapping, Q1 B) ---

  # What the open pickers hold: the keys open, each one's query and hits, and
  # the securities the rows name (each decision's candidates, each chosen
  # target, each hit) with their booking counts. Never the catalog.
  # `picked` is the row whose picker a pick closed last: its control takes
  # the focus as it comes back (the γ7 review, R-S1).
  defp blank_remap,
    do: %{open: [], query: %{}, hits: %{}, known: %{}, bookings: %{}, picked: nil}

  defp remap_open?(remap, res), do: res.key in remap.open

  # The securities the rows name, read for the rows: every decision's
  # candidates and every remap the mapping holds.
  defp assign_remap_lookups(socket) do
    resolutions = socket.assigns.security_resolutions
    mapping = Map.get(socket.assigns, :mapping) || blank_mapping()
    candidates = Enum.flat_map(resolutions, &(Map.get(&1, :candidates) || []))
    known = Map.new(candidates, &{&1.id, &1})

    chosen =
      for res <- resolutions,
          "existing:" <> raw <- [security_choice(mapping, res)],
          {:ok, id} <- [LiveParam.fetch_id(raw)],
          not Map.has_key?(known, id),
          uniq: true,
          do: id

    known = Map.merge(known, Catalog.get_securities_by_ids(chosen))
    remap = Map.get(socket.assigns, :remap) || blank_remap()

    assign(socket, :remap, %{
      remap
      | known: known,
        bookings: Ledger.count_transactions_by_security(Map.keys(known))
    })
  end

  # One hit over the cap says that more match, and the row's own cards, which
  # the picker leaves out, take no place in it.
  defp remap_search(socket, key, query) do
    hits =
      if query == "",
        do: [],
        # A benchmark is not an import target (ADR-0046 §1).
        else:
          Catalog.list_securities(
            query: query,
            is_benchmark: false,
            limit: @max_remap_hits + 1 + row_card_count(socket.assigns, key)
          )

    counts = Ledger.count_transactions_by_security(Enum.map(hits, & &1.id))

    update(socket, :remap, fn remap ->
      %{
        remap
        | query: Map.put(remap.query, key, query),
          hits: Map.put(remap.hits, key, hits),
          known: Map.merge(remap.known, Map.new(hits, &{&1.id, &1})),
          bookings: Map.merge(remap.bookings, counts)
      }
    end)
  end

  defp row_card_count(assigns, key) do
    case Enum.find(assigns.security_resolutions, &(&1.key == key)) do
      nil -> 0
      res -> length(decision_cards(res, assigns.mapping, assigns.remap.known))
    end
  end

  # A target the mapping names that no row has shown yet (a pushed id, say)
  # is read, so the row's line can name it; an id without a security stays
  # unknown and the apply refuses it.
  defp know_chosen(socket, mapping) do
    remap = socket.assigns.remap

    missing =
      for res <- socket.assigns.security_resolutions,
          "existing:" <> raw <- [security_choice(mapping, res)],
          {:ok, id} <- [LiveParam.fetch_id(raw)],
          not Map.has_key?(remap.known, id),
          uniq: true,
          do: id

    if missing == [] do
      socket
    else
      found = Catalog.get_securities_by_ids(missing)
      counts = Ledger.count_transactions_by_security(Map.keys(found))

      assign(socket, :remap, %{
        remap
        | known: Map.merge(remap.known, found),
          bookings: Map.merge(remap.bookings, counts)
      })
    end
  end

  # A pick closes its row's picker into the row's line.
  defp close_picked(socket, current, mapping) do
    picked =
      for key <- socket.assigns.remap.open,
          get_in(current, [:security, key, "choice"]) !=
            get_in(mapping, [:security, key, "choice"]),
          get_in(mapping, [:security, key, "choice"]) != nil,
          do: key

    update(socket, :remap, fn remap ->
      %{remap | open: remap.open -- picked, picked: List.last(picked) || remap.picked}
    end)
  end

  # A decision row's cards: its candidates, then a target the operator found
  # by searching, so a pick stays on the row.
  defp decision_cards(res, mapping, known) do
    candidates = Map.get(res, :candidates) || []

    case chosen_existing_security(mapping, res, known) do
      nil ->
        candidates

      chosen ->
        if Enum.any?(candidates, &(&1.id == chosen.id)),
          do: candidates,
          else: candidates ++ [chosen]
    end
  end

  attr(:res, :map, required: true)
  attr(:remap, :map, required: true)
  attr(:mapping, :map, required: true)
  attr(:creates, :boolean, default: true)

  # The row's line: what the import does with the security, and the control
  # that opens the picker. The choice rides as a hidden input under the
  # row's name; an open picker's checked card overrides it.
  defp security_line(assigns) do
    choice = security_choice(assigns.mapping, assigns.res)

    assigns =
      assign(assigns,
        choice: choice,
        target: chosen_existing_security(assigns.mapping, assigns.res, assigns.remap.known),
        open: remap_open?(assigns.remap, assigns.res)
      )

    ~H"""
    <input type="hidden" name={"security[#{@res.key}][choice]"} value={@choice} />
    <span :if={@target || (@creates and @choice == "create") || not @open} class="mapping-target__current">
      <span :if={@target}><%= StoredText.isolate(gettext("Mapped to: %{name}", name: StoredText.slot(:name)), name: bold(@target.name)) %><%= target_meta(@target) %></span>
      <span :if={@creates and is_nil(@target) and @choice == "create"}><%= StoredText.isolate(gettext("Created as new: %{name}", name: StoredText.slot(:name)), name: bold(@res.label)) %></span>
      <button
        :if={not @open}
        type="button"
        class="link-button"
        phx-click="open_remap"
        phx-value-key={@res.key}
        phx-mounted={@remap.picked == @res.key && JS.focus()}
      ><%= if @target, do: gettext("Change…"), else: gettext("Map elsewhere…") %></button>
    </span>
    """
  end

  attr(:res, :map, required: true)
  attr(:remap, :map, required: true)
  attr(:mapping, :map, required: true)
  attr(:create, :boolean, default: false)
  attr(:shown, :list, default: nil)

  # The opened picker: the merge dialog's search field and radio cards,
  # inside the row; "+ Create new" first where the row's default is a
  # creation, then what the search found.
  defp security_remap(assigns) do
    key = assigns.res.key

    {hits, over} =
      assigns.remap.hits
      |> Map.get(key, [])
      |> Enum.reject(&(&1.id in (assigns.shown || [])))
      |> Enum.split(@max_remap_hits)

    assigns =
      assign(assigns,
        query: Map.get(assigns.remap.query, key, ""),
        hits: hits,
        cut: over != [],
        max_hits: @max_remap_hits,
        choice: security_choice(assigns.mapping, assigns.res)
      )

    ~H"""
    <div
      class="mapping-remap"
      role="group"
      aria-label={gettext("Map elsewhere: %{name}", name: @res.label)}
    >
      <label class="search-field">
        <AppShell.icon name={:search} />
        <input
          type="search"
          form={"remap-search-#{@res.key}"}
          name={"remap[#{@res.key}][q]"}
          value={@query}
          maxlength="100"
          autocomplete="off"
          phx-debounce="250"
          phx-mounted={JS.focus()}
          aria-label={gettext("Search securities: name, ISIN, WKN or ticker")}
          placeholder={gettext("Name, ISIN, WKN or ticker")}
        />
      </label>
      <%!-- Design critic D, DD-S2: a decision row's search lists only
           what its cards do not show, so no security stands twice in the
           row's one radio group. --%>
      <%!-- #1342 (board 01 ⑧): one status region, present before any
           search, announces the hit count (for assistive technology only;
           the cards show the hits), the visible empty state, or, where the
           cap cut the list, the visible line that says so (UX-DR26): the
           cap is no count of what matches. --%>
      <div role="status" class="mapping-remap__status" data-role="remap-status">
        <p :if={@query != "" and @hits == []} class="mapping-remap__empty">
          <%= if @shown,
            do: gettext("No other security matches."),
            else: gettext("No security matches.") %>
        </p>
        <p :if={@cut} class="mapping-remap__cut" data-role="remap-cut">
          <%= gettext(
            "More than %{max} securities match; the first %{max} by name are shown, and a narrower search finds the rest.",
            max: @max_hits
          ) %>
        </p>
        <span :if={@query != "" and @hits != [] and not @cut} class="visually-hidden">
          <%= ngettext("%{count} security matches.", "%{count} securities match.", length(@hits)) %>
        </span>
      </div>
      <fieldset
        :if={@create or @hits != []}
        id={"remap-cards-#{@res.key}"}
        class="merge-targets"
        phx-hook="RemapCards"
      >
        <legend><%= gettext("Map to") %></legend>
        <.create_card :if={@create} res={@res} choice={@choice} />
        <.security_card
          :for={security <- @hits}
          res={@res}
          security={security}
          bookings={Map.get(@remap.bookings, security.id, 0)}
          choice={@choice}
        />
      </fieldset>
      <p class="mapping-remap__basis">
        <%= gettext("The catalog is searched by name, ISIN, WKN and ticker; nothing is suggested.") %>
      </p>
    </div>
    """
  end

  attr(:res, :map, required: true)
  attr(:choice, :string, required: true)

  defp create_card(assigns) do
    ~H"""
    <label class={["merge-target", @choice == "create" && "is-on"]} data-role="merge-target">
      <input type="radio" name={"security[#{@res.key}][choice]"} value="create" checked={@choice == "create"} />
      <span class="merge-target__name">
        <b><%= gettext("+ Create new: %{name}", name: @res.label) %></b>
      </span>
      <span class="merge-target__balance num"></span>
    </label>
    """
  end

  attr(:res, :map, required: true)
  attr(:security, :map, required: true)
  attr(:bookings, :integer, required: true)
  attr(:choice, :string, required: true)

  defp security_card(assigns) do
    assigns = assign(assigns, :value, "existing:#{assigns.security.id}")

    ~H"""
    <label
      class={["merge-target", @choice == @value && "is-on"]}
      data-role="merge-target"
      data-id={@security.id}
    >
      <input type="radio" name={"security[#{@res.key}][choice]"} value={@value} checked={@choice == @value} />
      <span class="merge-target__name">
        <b><%= @security.name %></b>
        <small><%= card_meta(@security) %></small>
      </span>
      <span class="merge-target__balance num">
        <%= ngettext("%{count} booking", "%{count} bookings", @bookings) %>
      </span>
    </label>
    """
  end

  defp bold(text),
    do: {:safe, ["<b>", text |> StoredText.bdi() |> Phoenix.HTML.safe_to_string(), "</b>"]}

  # "· EUR · DE0001234565" after a mapped target's name.
  defp target_meta(security),
    do:
      Enum.map_join(
        Enum.reject([security.currency_code, security.isin], &is_nil/1),
        &(" · " <> &1)
      )

  # A card's line: the currency, the ISIN (or that it has none), the day the
  # security was created.
  defp card_meta(security) do
    Enum.join(
      [
        security.currency_code,
        security.isin || gettext("no ISIN"),
        gettext("created %{date}", date: Format.date(created_on(security.inserted_at)))
      ],
      " · "
    )
  end

  defp created_on(%DateTime{} = at), do: DateTime.to_date(at)
  defp created_on(%NaiveDateTime{} = at), do: NaiveDateTime.to_date(at)

  # The security rows' counterpart (#923; board 09 ③): a surfaced decision
  # whose rows are all hash, retired or in-file hits needs none, and a key
  # collision always does (`Imports.security_decision_needed?/2`).
  defp security_counts(states, res), do: row_counts(states, "security", res.key)

  defp security_decision_needed?(states, res),
    do: Imports.security_decision_needed?(res, security_counts(states, res))

  # What remembering each changed row would do, read when the mapping
  # changes (ADR-0050 §4): only a row whose prefill the operator changed onto
  # an existing, differently named account is a remap to remember.
  defp assign_remember_outcomes(socket) do
    %{mapping: mapping, account_names: names} = socket.assigns
    prefill = Map.get(mapping, :prefill, %{})

    choices = %{
      "cash" => mapping.cash,
      "depot" => Map.new(mapping.depot, fn {pp_name, row} -> {pp_name, row["target"]} end)
    }

    outcomes =
      for {group, rows} <- choices,
          {pp_name, "existing:" <> raw = choice} <- rows,
          choice != get_in(prefill, [group, pp_name]),
          {:ok, id} <- [LiveParam.fetch_id(raw)],
          Map.get(names[group], id) != pp_name,
          into: %{} do
        {{group, pp_name}, Imports.remember_outcome(remember_kind(group), pp_name, id)}
      end

    assign(socket, :remember_outcomes, outcomes)
  end

  defp remember_kind("cash"), do: :cash_account
  defp remember_kind("depot"), do: :securities_account

  defp row_note_assigns(assigns, group, pp_name) do
    %{
      counts: row_counts(assigns.account_states, group, pp_name),
      resolution: resolution(assigns.account_states, group, pp_name),
      prefill: get_in(assigns.mapping, [:prefill, group, pp_name]),
      unseen: unseen?(assigns.account_states, group, pp_name),
      remember_outcome: Map.get(assigns.remember_outcomes, {group, pp_name}),
      remember_on: get_in(assigns.mapping, [:remember, group, pp_name]) != "false",
      account_names: assigns.account_names[group],
      option_tags: assigns.option_tags
    }
  end

  # --- same-named accounts told apart (#884 F1, board 04b) ---

  # The tag rule is shared with the merge flow's first step
  # (PortfolixirWeb.AccountNames), so one account reads the same everywhere
  # the operator picks it.
  defp option_tags(existing_cash, existing_depots),
    do: AccountNames.tags(existing_cash, existing_depots)

  defp account_label(option_tags, kind, account),
    do: AccountNames.label(option_tags, kind, account)

  # --- the row's parts ---

  attr(:group, :map, required: true)
  # The switch reads the operator's choice, not the counts: a recount under
  # way must not turn it back off.
  attr(:included, :boolean, required: true)
  attr(:target, :string, required: true)

  defp held_back_group(assigns) do
    ~H"""
    <AppShell.data_note
      severity={:attention}
      data-role="held-back"
      data-portfolio={@group.portfolio_id}
    >
      <details class="perf-table-disclosure" data-role="held-back-group">
        <summary class="disclosure-summary">
          <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
          <span><%= held_back_sentence(@group) %></span>
        </summary>
        <div class="data-table-wrapper">
          <table class="data-table">
            <thead>
              <tr>
                <th><%= gettext("Date") %></th>
                <th><%= gettext("Kind") %></th>
                <th><%= gettext("Account · security") %></th>
                <th class="num"><%= gettext("Amount") %></th>
              </tr>
            </thead>
            <tbody>
              <tr :for={entry <- @group.entries}>
                <td><%= Format.date(entry.date) %></td>
                <td><%= kind_label(entry.kind) %></td>
                <td><bdi><%= held_back_where(entry) %></bdi></td>
                <td class="num"><%= PrivacyMode.html(held_back_amount(entry)) %></td>
              </tr>
            </tbody>
          </table>
        </div>
      </details>
      <div class="mapping-remember" data-role="held-back-include">
        <input type="hidden" name={"include_portfolio[#{@group.portfolio_id}]"} value="false" form="pp-import-apply" />
        <label>
          <input
            type="checkbox"
            name={"include_portfolio[#{@group.portfolio_id}]"}
            value="true"
            checked={@included}
            form="pp-import-apply"
          />
          <span><%= gettext("Take over anyway") %></span>
        </label>
        <small>
          <%= StoredText.isolate(
            ngettext(
              "books the entry a second time, in “%{target}”; “%{portfolio}” keeps its own.",
              "books the %{count} entries a second time, in “%{target}”; “%{portfolio}” keeps its own.",
              @group.count,
              target: StoredText.slot(:target),
              portfolio: StoredText.slot(:portfolio)
            ),
            target: @target,
            portfolio: @group.portfolio_name
          ) %>
        </small>
      </div>
    </AppShell.data_note>
    """
  end

  # The done page's held-back lines (#1313): per other portfolio, how many
  # rows the apply held back, under the portfolio's name as the apply saw it.
  defp held_back_result(%{held_back_entries: [_ | _] = entries}) do
    # The count is of the file's rows: a refund split off a held-back row is
    # held back with it, not counted apart.
    entries
    |> Enum.reject(& &1.companion)
    |> Enum.group_by(&{&1.portfolio_id, &1.portfolio_name})
    |> Enum.sort()
    |> Enum.map(fn {{id, name}, rows} ->
      %{portfolio_id: id, portfolio_name: name, count: length(rows)}
    end)
  end

  defp held_back_result(_result), do: []

  # The held-back groups the counts list (#1313); a summary parked before
  # them lists none.
  defp held_back_groups(states), do: Map.get(states.counts, "held_back", [])

  # The one sentence of a group, on the preview and on the done page. A
  # group the operator took over says so (the closing act): its rows count
  # as new.
  defp held_back_sentence(%{included: true, count: count, portfolio_name: name}) do
    StoredText.isolate(
      ngettext(
        "Already imported into portfolio “%{portfolio}”: %{count} entry — taken over",
        "Already imported into portfolio “%{portfolio}”: %{count} entries — taken over",
        count,
        portfolio: StoredText.slot(:portfolio)
      ),
      portfolio: name
    )
  end

  defp held_back_sentence(%{count: count, portfolio_name: name}) do
    StoredText.isolate(
      ngettext(
        "Already imported into portfolio “%{portfolio}”: %{count} entry — not taken over",
        "Already imported into portfolio “%{portfolio}”: %{count} entries — not taken over",
        count,
        portfolio: StoredText.slot(:portfolio)
      ),
      portfolio: name
    )
  end

  defp held_back_where(%{pp_account_name: account, security: security}) do
    names = [account || "", (security && security[:name]) || ""]
    names |> Enum.reject(&(&1 == "")) |> Enum.join(" · ")
  end

  # The row's cash as the file states it, a refund split off it folded back
  # in (`RefusedMatch.cash_cell/1`), signed by the side it moves.
  defp held_back_amount(%{gross_amount: nil}), do: "—"

  defp held_back_amount(%{kind: kind, currency_code: currency} = entry) do
    amount = RefusedMatch.cash_cell(entry)

    figure =
      case PortfolioPerformance.direction(kind, :sending) do
        :debit -> Format.signed_decimal(Decimal.negate(amount), 2)
        :credit -> Format.signed_decimal(amount, 2)
        nil -> Format.decimal(amount, 2)
      end

    Enum.join(Enum.reject([figure, currency], &is_nil/1), " ")
  end

  # The portfolio a row's held-back count names: the one group not taken
  # over, or none when several are.
  defp held_back_name(states) do
    case Enum.reject(held_back_groups(states), & &1.included) do
      [%{portfolio_name: name}] -> name
      _none_or_several -> nil
    end
  end

  attr(:counts, :map, required: true)
  attr(:provisional, :boolean, default: false)
  attr(:recount, :atom, default: nil)
  attr(:held_back_name, :string, default: nil)

  # Per row (board 04): how many of its bookings are already imported (by
  # content hash, a merge's retired hash, or an equal booking the apply finds
  # by its economics), how many internal transfers are dropped, and how many
  # are new — "nothing to create" when none is. A booking that names two
  # accounts counts in both rows.
  #
  # #1195 (board 07 ④, Nachher 1): a withheld row's count while the dry run
  # runs is the hash layers' first count, the one row state that can still
  # change, so it dims and carries the recomputing cue (DESIGN.md → the
  # recomputing cue) with its basis, "provisional".
  #
  # #1180 (board 07 ②, pick N20 A): a row whose choice the shown count does
  # not answer, while the recount under the operator's mapping runs, dims
  # at once (`aria-busy`) and carries the cue with its basis, "counted
  # before the choice", once the answer has not come within half a second
  # (`recount: :busy | :cue`).
  defp mapping_count(assigns) do
    ~H"""
    <span class="mapping-count" data-role="mapping-count" aria-busy={(@provisional or @recount != nil) && "true"}><%= cond do %><% @recount != nil -> %><span class="stale-value"><.count_words counts={@counts} held_back_name={@held_back_name} /></span><span :if={@recount == :cue} class="recomputing-cue"><span class="spinner"></span><%= gettext("counted before the choice · recomputing") %></span><% @provisional -> %><span class="stale-value"><.count_words counts={@counts} held_back_name={@held_back_name} /></span><span class="recomputing-cue"><span class="spinner"></span><%= gettext("provisional · recomputing") %></span><% true -> %><.count_words counts={@counts} held_back_name={@held_back_name} /><% end %></span>
    """
  end

  # Whether a row's count waits for the recount of its changed choice
  # (#1180): `:busy` at once, `:cue` once half a second has passed.
  defp recount_state(%{account_states: states, mapping: mapping} = assigns, group, pp_name) do
    counted = Map.get(states, :counted)

    cond do
      not states.pending or is_nil(counted) ->
        nil

      get_in(counted, [group, pp_name]) == mapping_row(mapping, group, pp_name) ->
        nil

      assigns.recount_cue != nil and assigns.recount_cue == assigns.counts_token ->
        :cue

      true ->
        :busy
    end
  end

  defp mapping_row(mapping, "cash", pp_name), do: Map.get(mapping.cash, pp_name)
  defp mapping_row(mapping, "depot", pp_name), do: Map.get(mapping.depot, pp_name)

  attr(:amounts, :any, required: true)
  attr(:pending, :boolean, default: false)
  attr(:cue, :boolean, default: false)

  # Sprint 35 P3 (N-03, D-3 of the security triage of 2026-11-11; board
  # ux-design-2026-12-04-sprint35/01, variant A; DESIGN.md → "The import
  # preview: what the confirm books"): what the confirm books, per kind and
  # currency, from the dry run's own bookings (`Imports.reimport_counts/2`'s
  # `amounts`). One row per kind and currency, never added across
  # currencies; a currency-repeat row leaves its kind cell empty on screen
  # and names the kind to a screen reader, the cell being the row's header.
  # While a recount runs the figures dim (`aria-busy`, `.stale-value`) and,
  # after half a second, the cue says they were counted before the choice;
  # before the first dry run has answered, the cue alone stands; a dry run
  # that stopped states no amount. Every amount goes through `Format`, so
  # the privacy mode hides it; the counts stay.
  defp import_books(assigns) do
    ~H"""
    <h3 id="import-books-title"><%= gettext("What the confirm books") %></h3>
    <%= case @amounts do %>
      <% {:ok, %{kinds: []}} -> %>
        <p class="import-books__basis" data-role="import-books-empty">
          <%= gettext("Nothing: the confirm books no new booking.") %>
        </p>
      <% {:ok, %{kinds: kinds}} -> %>
        <div
          class="data-table-wrapper import-books"
          data-role="import-books"
          role="region"
          aria-labelledby="import-books-title"
          aria-busy={@pending && "true"}
          tabindex="0"
        >
          <table id="import-books" class="data-table" aria-labelledby="import-books-title">
            <thead>
              <tr>
                <th scope="col"><%= gettext("Kind") %></th>
                <th class="num" scope="col"><%= gettext("Count") %></th>
                <th class="num" scope="col"><%= gettext("Sum") %></th>
                <th class="num" scope="col"><%= gettext("Largest amount") %></th>
              </tr>
            </thead>
            <tbody class={@pending && "stale-value"}>
              <tr
                :for={{row, repeat?, band?} <- book_rows(kinds)}
                class={[repeat? && "import-books__currency", band? && "import-books__band"]}
              >
                <th scope="row">
                  <span :if={repeat?} class="visually-hidden"><%= kind_label(row.kind) %></span>
                  <%= if not repeat?, do: kind_label(row.kind) %>
                </th>
                <td class="num"><%= row.count %></td>
                <td class="num"><%= book_amount(row.sum, row.currency) %></td>
                <td class="num"><%= book_amount(row.largest, row.currency) %></td>
              </tr>
            </tbody>
          </table>
        </div>
        <p :if={@pending and @cue} class="recomputing-cue import-books__cue">
          <span class="spinner"></span><%= gettext("counted before the choice · recomputing") %>
        </p>
        <p class="import-books__basis" data-role="import-books-basis">
          <%= gettext(
            "Only the new bookings, under the current mapping. Already imported, held-back and internal transfers are not in it. Amounts as they move the account."
          ) %>
        </p>
      <% :error when @pending -> %>
        <p class="import-books__basis" data-role="import-books-pending" aria-busy="true">
          <span class="recomputing-cue">
            <span class="spinner"></span><%= gettext("counting the amounts · recomputing") %>
          </span>
        </p>
      <% :error -> %>
        <p class="import-books__basis" data-role="import-books-stopped">
          <%= gettext(
            "No amounts: the dry run stopped before the end of the file (an account still to decide, or another change in progress), so the preview cannot say what the confirm books."
          ) %>
        </p>
    <% end %>
    """
  end

  # Each row with whether it repeats the kind of the row before it (a second
  # currency of one kind).
  # Each row with whether it repeats the kind above (another currency) and
  # whether its kind is banded: every second kind, all of its currency rows
  # together, so a kind's rows read as one (the closing act's design lens,
  # D2; a plain zebra split them).
  defp book_rows(kinds) do
    kinds
    |> Enum.map_reduce({nil, -1}, fn row, {previous, index} ->
      repeat? = row.kind == previous
      index = if repeat?, do: index, else: index + 1
      {{row, repeat?, rem(index, 2) == 1}, {row.kind, index}}
    end)
    |> elem(0)
  end

  # An amount as the booking moves its account, signed, with its currency;
  # a kind that moves no cash has none.
  defp book_amount(nil, _currency), do: "—"
  defp book_amount(amount, currency), do: PrivacyMode.html(signed_amount(amount, currency))

  attr(:nets, :list, required: true)
  attr(:pending, :boolean, default: false)

  # Board 01 A ①: under a cash account's count, by how much today's balance
  # read of the account moves with the bookings the confirm writes on it —
  # the figure the operator holds against the bank statement — one figure
  # per currency; nothing for an account the confirm books nothing on.
  # Where the bookings' own cash differs (a set balance absorbs some, or
  # some are dated after today), a sentence under it says why (the closing
  # act of Sprint 35). It dims with the table while a recount runs: another
  # row's choice (a transfer's other leg) moves it too.
  defp mapping_cash(assigns) do
    assigns = assign(assigns, :why, Enum.flat_map(assigns.nets, &why_sentences/1))

    ~H"""
    <span
      :if={@nets != []}
      class="mapping-count__cash"
      data-role="mapping-cash"
      aria-busy={@pending && "true"}
    ><span class={@pending && "stale-value"}><%= gettext("Balance moves by") %> <%= for {{currency, net, _cause}, index} <- Enum.with_index(@nets) do %><%= if index > 0, do: " · " %><b><%= PrivacyMode.html(signed_amount(net, currency)) %></b><% end %><span :if={@why != []} class="visually-hidden">. </span></span>
      <span
        :if={@why != []}
        class={["mapping-count__why", @pending && "stale-value"]}
        data-role="mapping-cash-why"
      ><%= for {sentence, index} <- Enum.with_index(@why) do %><%= if index > 0, do: " " %><%= PrivacyMode.html(sentence) %><% end %></span></span>
    """
  end

  # Why the account's figure differs from the cash its new bookings move:
  # one sentence for the bookings' cash, then one per cause. Nothing when
  # the two agree.
  defp why_sentences({_currency, _net, nil}), do: []

  defp why_sentences({currency, net, cause}) do
    if Decimal.equal?(cause.booked, net) do
      []
    else
      [
        gettext("The new bookings move %{amount}.",
          amount: why_amount(cause.booked, currency)
        )
      ] ++ absorbed_why(cause, currency) ++ ahead_why(cause, currency)
    end
  end

  defp absorbed_why(%{absorbed: absorbed, anchored_on: %Date{} = date}, currency) do
    if Decimal.equal?(absorbed, 0),
      do: [],
      else: [
        gettext("Of that, the set balance of %{date} absorbs %{amount}.",
          date: Format.date(date),
          amount: why_amount(absorbed, currency)
        )
      ]
  end

  defp absorbed_why(_cause, _currency), do: []

  # An amount inside a sentence keeps its figure and its currency on one
  # line: a no-break space joins them (the closing act's UAT, finding 4).
  defp why_amount(value, currency),
    do: "#{Format.signed_decimal(value, 2)}\u00A0#{currency}"

  defp ahead_why(%{ahead: ahead}, currency) do
    if Decimal.equal?(ahead, 0),
      do: [],
      else: [
        gettext("Of that, %{amount} is dated after today and counts only from its date.",
          amount: why_amount(ahead, currency)
        )
      ]
  end

  # The amounts a file cash-account name moves, per currency, from the
  # counts' `amounts`, each with why it differs from the bookings' cash;
  # none before the dry run answers, or when it stopped.
  defp account_nets(%{counts: counts}, pp_name) do
    case Map.get(counts, "amounts", :error) do
      {:ok, %{cash_accounts: accounts} = amounts} ->
        causes = amounts |> Map.get(:balance_causes, %{}) |> Map.get(pp_name, %{})

        accounts
        |> Map.get(pp_name, %{})
        |> Enum.sort()
        |> Enum.map(fn {currency, net} -> {currency, net, Map.get(causes, currency)} end)

      :error ->
        []
    end
  end

  attr(:counts, :map, required: true)
  attr(:held_back_name, :string, default: nil)

  defp count_words(assigns) do
    counts = assigns.counts

    assigns =
      assign(assigns,
        hits: already_imported(counts),
        transfers: counts.internal_transfer,
        held_back: Map.get(counts, :held_back, 0)
      )

    ~H"""
    <%= if @held_back > 0 do %><%= held_back_words(@held_back, @held_back_name) %> · <% end %><%= if @hits > 0 do %><%= ngettext(
      "%{count} booking already imported",
      "%{count} bookings already imported",
      @hits
    ) %> · <% end %><%= if @transfers > 0 do %><%= ngettext(
      "%{count} internal transfer dropped",
      "%{count} internal transfers dropped",
      @transfers
    ) %> · <% end %><b><%= cond do
      @counts.new == 0 -> gettext("nothing to create")
      @hits + @transfers + @held_back > 0 -> ngettext("%{count} new", "%{count} new", @counts.new)
      true -> ngettext("%{count} booking new", "%{count} bookings new", @counts.new)
    end %></b>
    """
  end

  # #1313 (board 03 ②): a row's bookings another portfolio already holds.
  defp held_back_words(count, nil),
    do:
      ngettext(
        "%{count} booking imported into another portfolio",
        "%{count} bookings imported into another portfolio",
        count
      )

  defp held_back_words(count, name) do
    StoredText.isolate(
      ngettext(
        "%{count} booking imported into “%{portfolio}”",
        "%{count} bookings imported into “%{portfolio}”",
        count,
        portfolio: StoredText.slot(:portfolio)
      ),
      portfolio: name
    )
  end

  # Rows the apply skips as already booked, on any of its layers.
  defp already_imported(counts), do: counts.hash + counts.retired + counts.economics

  # Nothing new, but something the import recognises: a file already applied.
  defp nothing_new?(counts), do: already_imported(counts) + counts.internal_transfer > 0

  # The whole file is a no-op (ADR-0050 §2), said once at the head (#1168).
  defp nothing_to_import?(total), do: total.new == 0 and nothing_new?(total)

  # #1168 (board 01 ②): a row none of whose bookings is new asks for no
  # mapping. Its select gives way to one line, and its choice rides along as
  # hidden inputs under the select's names, so Apply sends what it sent. Two
  # rows keep their selects whatever their count: a name unknown to the
  # stored history (board 01 ①, counted missing until chosen), and a cash
  # name that a depot row still asking names as its cash account
  # (`depot_cash_ok?/3` reads that row's choice).
  #
  # A row the operator changed from its prefill keeps its select too
  # (#1180): the recount under the choice may find nothing new on it, and
  # the choice stays the operator's to change.
  defp nothing_to_map?(assigns, "cash", pp_name) do
    nothing_new_row?(assigns.account_states, "cash", pp_name) and
      not operator_chose?(assigns.mapping, "cash", pp_name) and
      not Enum.any?(assigns.depot_pp_names, fn depot ->
        depot_cash_value(assigns.mapping, depot) == "pp:" <> pp_name and
          not nothing_to_map?(assigns, "depot", depot)
      end)
  end

  defp nothing_to_map?(assigns, "depot", pp_name),
    do:
      nothing_new_row?(assigns.account_states, "depot", pp_name) and
        not operator_chose?(assigns.mapping, "depot", pp_name)

  defp operator_chose?(mapping, group, pp_name),
    do: row_choice(mapping, group, pp_name) != get_in(mapping, [:prefill, group, pp_name])

  defp nothing_new_row?(states, group, pp_name),
    do: row_counts(states, group, pp_name).new == 0 and not unseen?(states, group, pp_name)

  # The line in a select's place on a row that asks for no mapping (#1168),
  # the #923 security row's anatomy (board 09 ③).
  defp nothing_to_map(assigns) do
    ~H"""
    <span class="mapping-basis" data-role="mapping-nothing-new">
      <%= gettext("No mapping needed: the import books nothing under this name.") %>
    </span>
    """
  end

  attr(:name, :string, required: true)
  attr(:chosen, :string, default: nil)
  attr(:refusal, :string, default: nil)

  # "+ Create new: X" — disabled, with its reason in its own label, when the
  # name guard would refuse X (board 04b, G4b-A).
  defp create_option(assigns) do
    ~H"""
    <%= if @refusal do %>
      <option value={"create:#{@name}"} disabled selected={@chosen == "create:#{@name}"}>
        <%= gettext("+ Create new: %{name} — not possible: %{reason}", name: @name, reason: @refusal) %>
      </option>
    <% else %>
      <option value={"create:#{@name}"} selected={@chosen == "create:#{@name}"}>
        <%= gettext("+ Create new: %{name}", name: @name) %>
      </option>
    <% end %>
    """
  end

  attr(:group, :string, required: true)
  attr(:key, :string, required: true)
  attr(:name, :string, required: true)
  attr(:chosen, :string, default: nil)
  attr(:counts, :map, required: true)
  attr(:resolution, :any, required: true)
  attr(:prefill, :string, default: nil)
  attr(:unseen, :boolean, default: false)
  attr(:remember_outcome, :any, default: nil)
  attr(:remember_on, :boolean, default: true)
  attr(:account_names, :map, required: true)
  attr(:option_tags, :map, required: true)

  # Under the select, only what is not obvious (board 04): why a name
  # unknown to the stored history is not prefilled (board 01 ①, pick L1 =
  # A; it stays after a choice, so the row does not reflow), why the row is
  # prefilled when a former name did it, that "+ Create new" creates nothing
  # without a new booking, the "remember" box of a changed prefill (G4-A),
  # why remembering is not offered, and an ambiguous name's note.
  defp mapping_notes(assigns) do
    assigns = assign(assigns, basis: basis(assigns), remember: remember_mode(assigns))

    ~H"""
    <AppShell.data_note :if={@unseen} severity={:attention} data-role="mapping-unseen-name">
      <%= unseen_sentence(@group) %>
    </AppShell.data_note>
    <%= case @basis do %>
      <% {:former, account} -> %>
        <span class="mapping-basis" data-role="mapping-basis">
          <%= gettext("matched by a former name — %{account}, formerly “%{name}”",
            account: account,
            name: @name
          ) %>
        </span>
      <% :create_nothing -> %>
        <span class="mapping-basis" data-role="mapping-basis">
          <%= gettext("no account under this name; it is created only with its first new booking") %>
        </span>
      <% {:ambiguous, sentence} -> %>
        <AppShell.data_note severity={:attention} data-role="mapping-ambiguous">
          <%= sentence %>
          <%= gettext(
            "The choice holds for this import's new bookings and cannot be remembered while more than one account carries the name. Once only one does, the import maps the name to it: renaming or merging under"
          ) %>
          <.link href="/portfolios"><%= gettext("Accounts & depots") %></.link>.
        </AppShell.data_note>
      <% nil -> %>
    <% end %>
    <%= case @remember do %>
      <% :box -> %>
        <div class="mapping-remember" data-role="mapping-remember">
          <label>
            <input type="hidden" name={"remember[#{@group}][#{@key}]"} value="false" />
            <input
              type="checkbox"
              name={"remember[#{@group}][#{@key}]"}
              value="true"
              checked={@remember_on}
              aria-describedby={"remember-#{@group}-#{@key}"}
            />
            <span><%= gettext("Remember this mapping") %></span>
          </label>
          <small id={"remember-#{@group}-#{@key}"}><%= remember_sentence(assigns) %></small>
        </div>
      <% :not_offered -> %>
        <span class="mapping-basis" data-role="mapping-not-remembered">
          <%= gettext(
            "“%{name}” is already the name of another account; the choice holds for this import only. Merging or renaming that account changes this:",
            name: @name
          ) %>
          <.link href="/portfolios"><%= gettext("Accounts & depots") %></.link>.
        </span>
      <% nil -> %>
    <% end %>
    """
  end

  # ADR-0050 §2 as amended on 2026-10-07 (board 01 ①): no booking under the
  # name is known, both remedies named.
  defp unseen_sentence("cash") do
    gettext(
      "No booking under this name has been imported yet, though the file's other names have. If the account was renamed in Portfolio Performance, choose the existing account here; otherwise “+ Create new”."
    )
  end

  defp unseen_sentence("depot") do
    gettext(
      "No booking under this name has been imported yet, though the file's other names have. If the depot was renamed in Portfolio Performance, choose the existing depot here; otherwise “+ Create new”."
    )
  end

  # Why the row is prefilled, said only where it is not obvious (board 04).
  # A name unknown to the stored history was prefilled with nothing, so a
  # choice of the account its former name names is the operator's, not a
  # match.
  defp basis(%{resolution: {:ok, id, :former}} = assigns) do
    if assigns.chosen == "existing:#{id}" and not assigns.unseen,
      do: {:former, Map.get(assigns.account_names, id, "##{id}")}
  end

  defp basis(%{resolution: :none, counts: counts} = assigns) do
    if assigns.chosen == "create:#{assigns.name}" and counts.new == 0 and nothing_new?(counts),
      do: :create_nothing
  end

  defp basis(%{resolution: {:ambiguous, tier, ids}, counts: %{new: new}} = assigns)
       when new > 0 do
    {:ambiguous,
     ambiguous_sentence(
       assigns.group,
       assigns.name,
       tier,
       ids,
       assigns.account_names,
       assigns.option_tags
     )}
  end

  defp basis(_assigns), do: nil

  # The "remember" box of a changed prefill (G4-A) where remembering appends
  # or moves the name; where the name is another account's live name, why it
  # is not offered — except on an ambiguous row, whose note already says so.
  defp remember_mode(%{remember_outcome: :append}), do: :box
  defp remember_mode(%{remember_outcome: {:move, _from}}), do: :box

  defp remember_mode(%{remember_outcome: {:not_offered, _live_on}, resolution: resolution}) do
    if match?({:ambiguous, _tier, _ids}, resolution), do: nil, else: :not_offered
  end

  defp remember_mode(_assigns), do: nil

  defp remember_sentence(%{remember_on: false} = assigns) do
    gettext("Holds for this import only. A future import suggests “%{prefill}” again.",
      prefill: prefill_label(assigns)
    )
  end

  defp remember_sentence(%{remember_outcome: {:move, from_id}} = assigns) do
    gettext(
      "“%{name}” becomes a former name of %{account} and is then no longer a former name of %{from}.",
      name: assigns.name,
      account: chosen_name(assigns),
      from: Map.get(assigns.account_names, from_id, "##{from_id}")
    )
  end

  defp remember_sentence(assigns) do
    gettext(
      "“%{name}” becomes a former name of %{account}; once a booking under the name has been imported, a future import maps the name by itself.",
      name: assigns.name,
      account: chosen_name(assigns)
    )
  end

  defp chosen_name(%{chosen: "existing:" <> raw, account_names: names}) do
    case LiveParam.fetch_id(raw) do
      {:ok, id} -> Map.get(names, id, "##{id}")
      :error -> "—"
    end
  end

  # The option the next import would prefill again, as the list names it.
  defp prefill_label(%{prefill: "create:" <> name}),
    do: gettext("+ Create new: %{name}", name: name)

  defp prefill_label(%{prefill: "existing:" <> _raw} = assigns),
    do: chosen_name(%{assigns | chosen: assigns.prefill})

  defp prefill_label(_assigns), do: gettext("Decide…")

  defp ambiguous_sentence(group, name, tier, ids, account_names, option_tags) do
    kind = if group == "cash", do: :cash, else: :depot

    labels =
      Enum.map_join(ids, "; ", fn id ->
        case tier do
          :live -> Map.get(option_tags[kind], id) || Map.get(account_names, id, "##{id}")
          :former -> Map.get(account_names, id, "##{id}")
        end
      end)

    case {group, tier} do
      {"cash", :live} ->
        ngettext(
          "%{count} cash account is named “%{name}” (%{labels}), so there is no prefill.",
          "%{count} cash accounts are named “%{name}” (%{labels}), so there is no prefill.",
          length(ids),
          name: name,
          labels: labels
        )

      {"cash", :former} ->
        ngettext(
          "%{count} cash account carries “%{name}” as a former name (%{labels}), so there is no prefill.",
          "%{count} cash accounts carry “%{name}” as a former name (%{labels}), so there is no prefill.",
          length(ids),
          name: name,
          labels: labels
        )

      {"depot", :live} ->
        ngettext(
          "%{count} depot is named “%{name}” (%{labels}), so there is no prefill.",
          "%{count} depots are named “%{name}” (%{labels}), so there is no prefill.",
          length(ids),
          name: name,
          labels: labels
        )

      {"depot", :former} ->
        ngettext(
          "%{count} depot carries “%{name}” as a former name (%{labels}), so there is no prefill.",
          "%{count} depots carry “%{name}” as a former name (%{labels}), so there is no prefill.",
          length(ids),
          name: name,
          labels: labels
        )
    end
  end

  # ADR-0050 §2: a file already applied is a no-op — said once, for the
  # whole file (board 04, "Randfall").
  defp nothing_to_import(total) do
    hits = already_imported(total)
    transfers = total.internal_transfer

    already =
      cond do
        hits == 0 ->
          []

        total.unimportable > 0 ->
          [
            ngettext(
              "%{count} entry is already imported; the others cannot be imported.",
              "%{count} entries are already imported; the others cannot be imported.",
              hits
            )
          ]

        transfers > 0 ->
          [
            ngettext(
              "%{count} entry is already imported.",
              "%{count} entries are already imported.",
              hits
            )
          ]

        true ->
          [
            ngettext(
              "The entry is already imported.",
              "All %{count} entries are already imported.",
              hits
            )
          ]
      end

    dropped =
      if transfers > 0,
        do: [
          ngettext(
            "%{count} internal transfer is dropped: both of its accounts are one account now.",
            "%{count} internal transfers are dropped: both accounts of each are one account now.",
            transfers
          )
        ],
        else: []

    Enum.join(
      already ++
        dropped ++
        [gettext("The import creates nothing: no booking, no account, no depot, no security.")],
      " "
    )
  end

  # #1207 (1) (board 07 ⑦): the lead note's pointer to the correction
  # section, its heading a link to it; with only lines the confirm leaves,
  # it says the lines say why.
  defp correction_pointer(count, fixable?) do
    section =
      StoredText.link(
        "#import-correction",
        gettext("“%{name}”", name: gettext("Already imported, with a different amount"))
      )

    sentence =
      if fixable?,
        do:
          ngettext(
            "One booking already imported differs from the file, though: correct it under %{section} below.",
            "%{count} bookings already imported differ from the file, though: correct them under %{section} below.",
            count,
            section: StoredText.slot(:section)
          ),
        else:
          ngettext(
            "One booking already imported differs from the file, though: see why under %{section} below.",
            "%{count} bookings already imported differ from the file, though: see why under %{section} below.",
            count,
            section: StoredText.slot(:section)
          )

    StoredText.isolate(sentence, section: section)
  end

  # --- bookings already imported with a different amount (ADR-0053 §6, A6;
  # board 09, pick J9 = A; board 01 ⑧) ---

  defp assign_correction_idle(socket) do
    socket
    |> assign(:correcting, false)
    |> assign(:correction_running, false)
    |> assign(:correction_result, nil)
  end

  # Read with the preview, after the import (the done page names what it
  # left uncorrected) and after each correction: the bookings the file's
  # hashes name, and the parser warnings as the portfolio reads them (a
  # credit A5 refuses whose booking is already stored says so, #1118).
  #
  # A row matched by its figures (ADR-0053 A12, #1205) needs the apply's
  # simulated run, which costs what an apply costs: it is never made in this
  # process. When a row needs it (`Imports.correction_needs_dry_run?/1`),
  # the section lists the hash hits at once and stays pending — no confirm,
  # the recomputing cue — until the page's one background dry run
  # (`refine_counts/2`) answers with the keys (`take_correction_keys/2`).
  defp assign_corrections(socket, nil),
    do: assign(socket, corrections: [], corrections_pending: false, row_errors: [])

  defp assign_corrections(socket, %Preview{} = preview) do
    pending? = Imports.correction_needs_dry_run?(preview)

    assign(socket,
      corrections: Imports.cash_corrections(preview, keys: :error),
      corrections_pending: pending?,
      row_errors: shown_row_errors(preview)
    )
  end

  # After the import or a correction no dry run is under way; one starts
  # when the correction waits for its keys.
  defp refine_if_pending(socket, preview) do
    if socket.assigns.corrections_pending,
      do: refine_counts(socket, preview),
      else: socket
  end

  defp take_correction_keys(%{assigns: %{corrections_pending: false}} = socket, _keys),
    do: socket

  defp take_correction_keys(socket, keys) do
    socket
    |> assign(:corrections, Imports.cash_corrections(socket.assigns.preview, keys: keys))
    |> assign(:corrections_pending, false)
  end

  # One listed booking as the section shows it: the row, the date, the kind,
  # the booking's names, its signed cash as booked and as corrected, and
  # what changes with it (a trade's settlement legs, a JSON trade's price).
  # A split-off refund (listed when its cash was changed by hand) is named
  # by its row and kind, as the rest of the page names it (the α closing
  # act, EC-F7).
  defp correction_line(
         %Correction.Item{transaction: tx, changes: changes} = item,
         file_rows,
         preview
       ) do
    %{
      id: tx.id,
      kept?: item.state != :confirm,
      state: correction_state_parts(item, file_rows, preview),
      row: row_label(file_rows, item.row),
      date: Format.date(tx.date),
      kind: kind_label(tx.type),
      security: tx.security && tx.security.name,
      account: tx.cash_account && tx.cash_account.name,
      counter: tx.counter_cash_account && tx.counter_cash_account.name,
      booked: item.booked,
      stated: item.stated,
      difference: item.difference,
      others: other_accounts(item),
      legs: legs_lines(tx, changes),
      price: price_lines(tx, changes)
    }
  end

  # Every other cash account the booking moves (a transfer's receiver), on a
  # line of its own under the booking: as booked, as the file states it, and
  # their difference (ADR-0053 A10).
  defp other_accounts(%Correction.Item{transaction: tx, accounts: accounts}) do
    for %{account: account, booked: booked, stated: stated, delta: delta} <- accounts,
        account.id != tx.cash_account_id,
        do: %{name: account.name, booked: booked, stated: stated, difference: delta}
  end

  defp legs_lines(tx, %{settlement_amount: settlement} = changes) do
    native = tx.security && tx.security.currency_code

    {gettext("Settlement booked: %{cash} = %{native}",
       cash: amount(tx.settlement_amount, tx.currency_code),
       native: amount(tx.security_amount, native)
     ),
     gettext("Settlement per the file: %{cash} = %{native}",
       cash: amount(settlement, tx.currency_code),
       native: amount(Map.get(changes, :security_amount), native)
     )}
  end

  defp legs_lines(_tx, _changes), do: nil

  defp price_lines(tx, %{price: price}) do
    {gettext("Price booked: %{price}", price: price_amount(tx.price, tx.currency_code)),
     gettext("Price per the file: %{price}", price: price_amount(price, tx.currency_code))}
  end

  defp price_lines(_tx, _changes), do: nil

  defp amount(%Decimal{} = value, currency) when is_binary(currency),
    do: "#{Format.money(value)} #{currency}"

  defp amount(_value, _currency), do: "—"

  defp price_amount(%Decimal{} = value, currency) when is_binary(currency),
    do: "#{Format.native_amount(value)} #{currency}"

  defp price_amount(_value, _currency), do: "—"

  defp signed_amount(%Decimal{} = value, currency),
    do: "#{Format.signed_decimal(value, 2)} #{currency}"

  defp sign_class(%Decimal{} = value) do
    case Format.displayed_sign(value, 2) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end

  # How the correction moves each cash account, in the order the bookings
  # name them.
  defp correction_totals(items) do
    {accounts, sums} =
      items
      |> Enum.flat_map(& &1.accounts)
      |> Enum.reduce({[], %{}}, fn %{account: account, delta: delta}, {accounts, sums} ->
        accounts = if Map.has_key?(sums, account.id), do: accounts, else: [account | accounts]
        {accounts, Map.update(sums, account.id, delta, &Decimal.add(&1, delta))}
      end)

    accounts |> Enum.reverse() |> Enum.map(&{&1, Map.fetch!(sums, &1.id)})
  end

  # The one total over every account, when they share a currency; `nil`
  # when they do not, or when nothing moves.
  defp correction_total([{%{currency_code: currency}, _delta} | _] = totals) do
    if Enum.all?(totals, fn {account, _delta} -> account.currency_code == currency end) do
      {totals |> Enum.map(&elem(&1, 1)) |> Enum.reduce(&Decimal.add/2), currency}
    end
  end

  defp correction_total(_totals), do: nil

  # "Pin-Cash -22.11 EUR, Tagesgeld -1.20 EUR": each name isolated.
  defp accounts_markup(totals) do
    totals
    |> Enum.map(fn {account, delta} ->
      [
        StoredText.bdi(account.name) |> Phoenix.HTML.safe_to_string(),
        " ",
        escape(signed_amount(delta, account.currency_code))
      ]
    end)
    |> Enum.intersperse(", ")
    |> then(&{:safe, &1})
  end

  # Screen markup: a figure the privacy mode hid is drawn as the bar.
  defp escape(text), do: text |> PrivacyMode.html() |> Phoenix.HTML.safe_to_string()

  # Board 07, N21 A: with lines the confirm leaves, the total names the
  # bookings it counts.
  defp total_line(totals, count, kept?) do
    case correction_total(totals) do
      {total, currency} ->
        StoredText.isolate(
          together_sentence(count, kept?),
          total:
            {:safe,
             [
               ~s(<b class="),
               sign_class(total) || "",
               ~s(">),
               escape(signed_amount(total, currency)),
               "</b>"
             ]},
          accounts: accounts_markup(totals)
        )

      nil ->
        StoredText.isolate(
          gettext("Per account: %{accounts}.", accounts: StoredText.slot(:accounts)),
          accounts: accounts_markup(totals)
        )
    end
  end

  defp together_sentence(_count, false),
    do:
      gettext("Together %{total}: %{accounts}.",
        total: StoredText.slot(:total),
        accounts: StoredText.slot(:accounts)
      )

  defp together_sentence(count, true),
    do:
      ngettext(
        "The one booking the step corrects, together %{total}: %{accounts}.",
        "The %{count} bookings the step corrects, together %{total}: %{accounts}.",
        count,
        total: StoredText.slot(:total),
        accounts: StoredText.slot(:accounts)
      )

  # The section's finding (board 07, N21 A, and its found while drawing 2):
  # board 03's cause sentence covers only the lines the confirm corrects; a
  # second sentence names the lines that stay, each line saying why.
  defp correction_finding(total, total),
    do:
      ngettext(
        "One booking already imported differs from this file: it was booked as an earlier version of the import read its row — a CSV row's gross value, or a cash amount that also held the tax refund booked beside it. The Portfolio Performance file states what the account moved; the difference is the row's fees and taxes, or that refund.",
        "%{count} bookings already imported differ from this file: they were booked as an earlier version of the import read their rows — a CSV row's gross value, or a cash amount that also held the tax refund booked beside it. The Portfolio Performance file states what the account moved; the difference is the row's fees and taxes, or that refund.",
        total
      )

  defp correction_finding(total, 0),
    do:
      ngettext(
        "One booking already imported differs from this file and stays as it is; its line says why.",
        "%{count} bookings already imported differ from this file and stay as they are; each line says why.",
        total
      )

  defp correction_finding(total, fixable) do
    Enum.join(
      [
        ngettext(
          "One booking already imported differs from this file.",
          "%{count} bookings already imported differ from this file.",
          total
        ),
        ngettext(
          "The step below corrects one of them:",
          "The step below corrects %{count} of them:",
          fixable
        ),
        ngettext(
          "It was booked as an earlier version of the import read its row — a CSV row's gross value, or a cash amount that also held the tax refund booked beside it. The Portfolio Performance file states what the account moved; the difference is the row's fees and taxes, or that refund.",
          "They were booked as an earlier version of the import read their rows — a CSV row's gross value, or a cash amount that also held the tax refund booked beside it. The Portfolio Performance file states what the account moved; the difference is the row's fees and taxes, or that refund.",
          fixable
        ),
        ngettext(
          "One stays as it is; its line says why.",
          "%{count} stay as they are; each line says why.",
          total - fixable
        )
      ],
      " "
    )
  end

  # A line's state under its booking (board 07, N21 A): `{lead, rest}` for a
  # line the confirm leaves — the reason in bold, then what to do, a
  # "%{history}" in it standing for the link to the history — `{nil, text}`
  # for a line found by its figures, and `nil` for a plain hash hit.
  defp correction_state_parts(%Correction.Item{state: :confirm, match: :figures}, _rows, preview),
    do:
      {nil,
       if(preview && preview.format == :csv,
         do:
           gettext(
             "Found by its date and figures: Portfolio Performance has written this row differently since the import."
           ),
         else:
           gettext(
             "Found by its date and figures: Portfolio Performance has written this entry differently since the import."
           )
       )}

  defp correction_state_parts(%Correction.Item{state: :confirm}, _rows, _preview), do: nil

  defp correction_state_parts(%Correction.Item{state: :edited} = item, _rows, _preview) do
    rest =
      if Decimal.equal?(item.booked, item.stated),
        do: gettext("stays as it is. The amount agrees with the file; the price does not."),
        else:
          gettext("stays as it is. Per the file: %{stated}.",
            stated: Format.signed_decimal(item.stated, 2)
          )

    {gettext("Changed by hand since its import"), "(#{Format.date(item.edited_on)}) — " <> rest}
  end

  defp correction_state_parts(%Correction.Item{state: :twin, matches: count}, _rows, _preview),
    do:
      {ngettext("One stored booking matches", "%{count} stored bookings match", count),
       gettext(
         "its date and figures — stays as it is. Correct the right one by hand in the %{history}.",
         history: "%{history}"
       )}

  defp correction_state_parts(%Correction.Item{state: :claimed} = item, rows, _preview),
    do:
      {gettext("%{row} claims the same booking", row: row_label(rows, item.claimed_by)),
       "— " <> gettext("stays as it is.")}

  defp correction_state_parts(%Correction.Item{state: :refused} = item, _rows, _preview),
    do: {gettext("Not corrected automatically"), "— " <> refused_remedy(item)}

  # The remedy of the rule that refused the row (ADR-0053 A10): A9's fee
  # refund keeps its fees as stored (#1177) and only its cash is set by hand;
  # A8's refund beside a transfer or a delivery; A5's credit that nets to
  # nothing.
  defp refused_remedy(%Correction.Item{refusal: %{rule: :a9, kind: "sell"} = refusal}),
    do:
      gettext(
        "stays as it is: the import does not book a fee refund yet, so the sale's fees stay as stored, %{fees}. Put it right by hand in the %{history}: change the sale to %{cash}; the tax refund is already booked.",
        fees: Format.money(refusal.fees),
        cash: Format.money(refusal.rest),
        history: "%{history}"
      )

  defp refused_remedy(%Correction.Item{refusal: %{rule: :a9} = refusal}),
    do:
      gettext(
        "stays as it is: the import does not book a fee refund yet, so the booking's fees stay as stored, %{fees}. Put it right by hand in the %{history}: change the booking to %{cash}; the tax refund is already booked.",
        fees: Format.money(refusal.fees),
        cash: Format.money(refusal.rest),
        history: "%{history}"
      )

  defp refused_remedy(%Correction.Item{refusal: %{rule: :a5, kind: "sell"} = refusal}),
    do:
      gettext(
        "stays as it is: once the tax refund of %{refund} is split off, %{rest} would remain for the sale per the file, and a sale books more than zero. Put it right by hand in the %{history}: change the sale to %{gross} without fees, enter the fees of %{fees} as a booking of their own; the tax refund is already booked.",
        refund: Format.money(refusal.refund),
        rest: Format.money(refusal.rest),
        gross: Format.money(refusal.gross),
        fees: Format.money(refusal.fees),
        history: "%{history}"
      )

  defp refused_remedy(%Correction.Item{refusal: %{rule: :a8, kind: "cash_transfer"} = refusal}),
    do:
      gettext(
        "stays as it is: a tax refund of %{refund} beside a transfer books on one of its accounts only. Put it right by hand in the %{history}: set the transfer to %{gross}, and delete the tax refund beside it unless money moved.",
        refund: Format.money(refusal.refund),
        gross: Format.money(refusal.gross),
        history: "%{history}"
      )

  defp refused_remedy(%Correction.Item{refusal: %{rule: :a8} = refusal}),
    do:
      gettext(
        "stays as it is: a delivery moves no cash to carry the tax refund of %{refund} beside it. Put it right by hand in the %{history}: delete the tax refund beside it unless money moved.",
        refund: Format.money(refusal.refund),
        history: "%{history}"
      )

  defp refused_remedy(%Correction.Item{refusal: refusal}),
    do:
      gettext(
        "stays as it is: once the tax refund of %{refund} is split off, %{rest} would remain for the booking per the file, and a booking books more than zero. Put it right by hand in the %{history}: delete the booking and the tax refund beside it, then book what Portfolio Performance shows.",
        refund: Format.money(refusal.refund),
        rest: Format.money(refusal.rest || Decimal.new(0)),
        history: "%{history}"
      )

  # The state under a booking: a line the confirm leaves leads with its
  # reason in bold; a line found by its figures says so, muted.
  attr(:line, :map, required: true)

  defp correction_state(%{line: %{state: nil}} = assigns), do: ~H""

  defp correction_state(%{line: %{state: {nil, text}}} = assigns) do
    assigns = assign(assigns, :text, text)

    ~H"""
    <span class="import-correction__state"><%= @text %></span>
    """
  end

  defp correction_state(%{line: %{state: {lead, rest}}} = assigns) do
    assigns = assign(assigns, lead: lead, rest: String.split(rest, "%{history}", parts: 2))

    ~H"""
    <span class="import-correction__state import-correction__state--kept" data-state="kept"><b><%= @lead %></b> <%= hd(@rest) %><%= if match?([_, _], @rest) do %><.link navigate="/transactions"><%= gettext("history") %></.link><%= List.last(@rest) %><% end %></span>
    """
  end

  # The dialog's subject box: the bookings, their rows and accounts, the
  # total they move.
  defp correction_subject(items, totals, file_rows, json?) do
    rows = Enum.map_join(items, ", ", &to_string(row_label(file_rows, &1.row)))

    %{
      name: ngettext("%{count} booking", "%{count} bookings", length(items)),
      rows:
        if(json?,
          do: ngettext("Entry %{rows}", "Entries %{rows}", length(items), rows: rows),
          else: ngettext("Row %{rows}", "Rows %{rows}", length(items), rows: rows)
        ),
      accounts:
        totals
        |> Enum.map(fn {account, _delta} -> StoredText.bdi(account.name) end)
        |> Enum.intersperse(", "),
      total: correction_total(totals)
    }
  end

  # What changes, said back before the confirm: each account, then each
  # trade whose settlement or price changes with its cash, then the
  # recalculation (board 09 A).
  # #1197 (board 07 ⑧, found while drawing 12): an account whose later set
  # balance absorbs the change is named with that balance, and the part it
  # absorbs where it absorbs only part; "Afterwards" says only what still
  # moves.
  defp correction_consequence(items, totals) do
    absorbing = Map.new(Correction.absorbing_balances(items), &{&1.account.id, &1})

    moving =
      Enum.flat_map(totals, fn {account, delta} ->
        case Map.get(absorbing, account.id) do
          nil -> [{account, delta}]
          %{change: change} -> if Decimal.equal?(change, 0), do: [], else: [{account, change}]
        end
      end)

    afterwards =
      if moving == [] do
        []
      else
        changes =
          moving
          |> Enum.map(fn {account, delta} ->
            account
            |> account_change(delta)
            |> Phoenix.HTML.safe_to_string()
          end)
          |> ReferenceCounts.and_list()

        [
          StoredText.isolate(
            gettext("Afterwards %{changes}.", changes: StoredText.slot(:changes)),
            changes: {:safe, changes}
          )
        ]
      end

    afterwards ++
      Enum.map(Map.values(absorbing), &absorbed_sentence/1) ++
      Enum.flat_map(items, &trade_changes/1) ++
      [gettext("Balances, valuation, return and income are recalculated.")]
  end

  defp absorbed_sentence(%{account: account} = absorbing) do
    currency = account.currency_code

    translated =
      if Decimal.equal?(absorbing.change, 0),
        do:
          gettext(
            "On %{account}, the set balance of %{date} absorbs the %{amount}: its balance stays as it is.",
            account: StoredText.slot(:account),
            date: Format.date(absorbing.date),
            amount: amount(Decimal.abs(absorbing.amount), currency)
          ),
        else:
          gettext(
            "On %{account}, the set balance of %{date} absorbs %{absorbed} of the %{amount}: its balance changes by %{change}.",
            account: StoredText.slot(:account),
            date: Format.date(absorbing.date),
            absorbed: amount(Decimal.abs(absorbing.absorbed), currency),
            amount: amount(Decimal.abs(absorbing.amount), currency),
            change: signed_amount(absorbing.change, currency)
          )

    StoredText.isolate(translated, account: account.name)
  end

  defp account_change(account, delta) do
    magnitude = amount(Decimal.abs(delta), account.currency_code)

    translated =
      if Decimal.compare(delta, 0) == :lt,
        do:
          gettext("%{account} has %{amount} less",
            account: StoredText.slot(:account),
            amount: magnitude
          ),
        else:
          gettext("%{account} has %{amount} more",
            account: StoredText.slot(:account),
            amount: magnitude
          )

    StoredText.isolate(translated, account: account.name)
  end

  defp trade_changes(%Correction.Item{transaction: tx, changes: changes}) do
    security = (tx.security && tx.security.name) || ""
    date = Format.date(tx.date)

    legs =
      if Map.has_key?(changes, :settlement_amount) do
        native = tx.security && tx.security.currency_code

        [
          settlement_sentence(tx.type,
            security: StoredText.slot(:security),
            date: date,
            cash: amount(changes.settlement_amount, tx.currency_code),
            native: amount(Map.get(changes, :security_amount), native)
          )
        ]
      else
        []
      end

    price =
      if Map.has_key?(changes, :price) do
        [
          price_sentence(tx.type,
            security: StoredText.slot(:security),
            date: date,
            price: price_amount(changes.price, tx.currency_code)
          )
        ]
      else
        []
      end

    Enum.map(legs ++ price, &StoredText.isolate(&1, security: security))
  end

  defp settlement_sentence("buy", bindings),
    do:
      gettext(
        "On the purchase of %{security} on %{date}, the settlement changes with it: %{cash} = %{native}.",
        bindings
      )

  defp settlement_sentence(_sell, bindings),
    do:
      gettext(
        "On the sale of %{security} on %{date}, the settlement changes with it: %{cash} = %{native}.",
        bindings
      )

  defp price_sentence("buy", bindings),
    do:
      gettext(
        "On the purchase of %{security} on %{date}, the price changes with it: %{price}.",
        bindings
      )

  defp price_sentence(_sell, bindings),
    do:
      gettext(
        "On the sale of %{security} on %{date}, the price changes with it: %{price}.",
        bindings
      )

  # The sentences of one paragraph, one space between them.
  defp correction_sentences(list) do
    {:safe,
     list
     |> Enum.map(fn sentence -> sentence |> PrivacyMode.html() |> elem(1) end)
     |> Enum.intersperse(" ")}
  end

  # The result line where the section stood (board 09 A): the bookings
  # corrected and what each account moved, then the bookings the confirm
  # found under its lock that its dialog did not offer, named with the
  # done page's remedy (#1205).
  defp correction_result([], []),
    do: {:note, gettext("No booking was corrected: each already agrees with this file.")}

  defp correction_result([], found_since),
    do: {:note, gettext("No booking was corrected.") <> " " <> found_since(found_since)}

  defp correction_result(corrected, []), do: correction_result(corrected)

  defp correction_result(corrected, found_since) do
    {:note, {:safe, corrected_markup}} = correction_result(corrected)

    {:note,
     {:safe,
      [
        corrected_markup,
        " ",
        found_since |> found_since() |> Phoenix.HTML.html_escape() |> elem(1)
      ]}}
  end

  defp found_since(found_since),
    do:
      ngettext(
        "One more booking with a different amount from the file was found since the list was shown and is not corrected. Drop the same file again to correct it.",
        "%{count} more bookings with a different amount from the file were found since the list was shown and are not corrected. Drop the same file again to correct them.",
        length(found_since)
      )

  defp correction_result(corrected) do
    case correction_totals(corrected) do
      [] -> price_only_result(corrected)
      totals -> cash_result(corrected, totals)
    end
  end

  # A JSON trade whose cash agrees with the file is corrected on its price
  # alone (ADR-0053 K22): no cash account moves, so the line names the price.
  defp price_only_result(corrected),
    do:
      {:note,
       Phoenix.HTML.html_escape(
         ngettext(
           "One booking corrected: the price, the cash kept. The journal keeps the previous price.",
           "%{count} bookings corrected: the prices, the cash kept. The journal keeps the previous prices.",
           length(corrected)
         )
       )}

  defp cash_result(corrected, totals) do
    message =
      ngettext(
        "One booking corrected: %{totals}. The journal keeps the previous amount.",
        "%{count} bookings corrected: %{totals}. The journal keeps the previous amounts.",
        length(corrected),
        totals: StoredText.slot(:totals)
      )

    held =
      corrected
      |> Correction.absorbing_balances()
      |> Enum.map(fn absorbing ->
        translated =
          if Decimal.equal?(absorbing.change, 0),
            do:
              gettext("— the set balance of %{date} holds %{account}'s balance",
                date: Format.date(absorbing.date),
                account: StoredText.slot(:account)
              ),
            else:
              gettext("— the set balance of %{date} holds %{absorbed} of %{account}'s change",
                date: Format.date(absorbing.date),
                absorbed:
                  amount(Decimal.abs(absorbing.absorbed), absorbing.account.currency_code),
                account: StoredText.slot(:account)
              )

        [" ", StoredText.isolate(translated, account: absorbing.account.name)]
      end)

    totals_markup =
      {:safe,
       [
         totals |> accounts_markup() |> Phoenix.HTML.safe_to_string()
         | Enum.map(held, fn parts ->
             Enum.map(parts, fn
               text when is_binary(text) -> text
               safe -> Phoenix.HTML.safe_to_string(safe)
             end)
           end)
       ]}

    {:note, StoredText.isolate(message, totals: totals_markup)}
  end

  defp correction_refusal(%Ecto.Changeset{} = changeset),
    do: FieldLabel.changeset_message(changeset)

  defp correction_refusal(:not_found),
    do: gettext("the booking no longer exists")

  defp correction_refusal(_reason), do: gettext("the ledger refused the change")

  # What changes with a booking's cash, under its subject: a trade's
  # settlement legs, booked and per the file (ADR-0015), and a JSON trade's
  # price (A2).
  attr(:line, :map, required: true)

  defp correction_detail(assigns) do
    ~H"""
    <span :if={@line.legs || @line.price} class="import-correction__legs">
      <%= if @line.legs do %>
        <span><%= PrivacyMode.html(elem(@line.legs, 0)) %></span>
        <span><%= PrivacyMode.html(elem(@line.legs, 1)) %></span>
      <% end %>
      <%= if @line.price do %>
        <span><%= PrivacyMode.html(elem(@line.price, 0)) %></span>
        <span><%= PrivacyMode.html(elem(@line.price, 1)) %></span>
      <% end %>
    </span>
    """
  end

  # The correction's own confirm (board 09 A): the narrow modal of the
  # booking delete — the act said back in a subject box, the consequence,
  # one sentence on the journal and the hashes, Cancel focused — whose
  # confirm is primary, not danger: nothing is lost, every replaced value
  # stays in the journal and in the file.
  attr(:corrections, :list, required: true)
  attr(:kept, :integer, default: 0)
  attr(:totals, :list, required: true)
  attr(:file_rows, :map, required: true)
  attr(:json, :boolean, default: false)

  defp correction_dialog(assigns) do
    assigns =
      assign(assigns,
        subject:
          correction_subject(assigns.corrections, assigns.totals, assigns.file_rows, assigns.json),
        consequence: correction_consequence(assigns.corrections, assigns.totals)
      )

    ~H"""
    <dialog
      id="import-correction-dialog"
      class="modal import-correction-dialog"
      phx-hook="ModalDialog"
      data-close-event="cancel_correction"
      data-focus-fallback="#import-correction-result"
      data-focus-result="#import-correction-result"
      aria-labelledby="import-correction-dialog-title"
      aria-describedby="import-correction-subject"
    >
      <header class="modal-head">
        <h2 id="import-correction-dialog-title"><%= gettext("Correct booked amounts") %></h2>
        <button
          type="button"
          class="icon-button"
          aria-label={gettext("Close")}
          phx-click="cancel_correction"
        >
          <AppShell.icon name={:x} />
        </button>
      </header>
      <div class="modal-body">
        <p id="import-correction-subject" class="booking-delete__subject">
          <span class="phone-row__body">
            <span class="phone-row__name"><%= @subject.name %></span>
            <span class="phone-row__ids"><span><%= @subject.rows %> · <%= @subject.accounts %></span></span>
          </span>
          <span class="phone-row__figures">
            <%!-- Board 03 ②: the table's own column word; ③ only beside
                 its figure (accounts of different currencies have no
                 common total). --%>
            <%= if @subject.total do %>
              <span class={["phone-row__figure", sign_class(elem(@subject.total, 0))]}>
                <%= PrivacyMode.html(signed_amount(elem(@subject.total, 0), elem(@subject.total, 1))) %>
              </span>
              <span class="phone-row__figure2"><%= gettext("Difference") %></span>
            <% end %>
          </span>
        </p>
        <p class="hint" data-role="import-correction-consequence">
          <%= correction_sentences(@consequence) %>
        </p>
        <p :if={@kept > 0} class="hint" data-role="import-correction-kept">
          <%= ngettext(
            "The other line of the list stays as it is.",
            "The other %{count} lines of the list stay as they are.",
            @kept
          ) %>
        </p>
        <p class="hint" data-role="import-correction-journal">
          <%= gettext(
            "Each change is kept in the journal with the previous amount; the import hashes stay as they are, so importing the same file again books nothing."
          ) %>
        </p>
      </div>
      <div class="modal-footer modal-footer--band">
        <button
          type="button"
          class="button-ghost"
          data-role="import-correction-cancel"
          phx-click="cancel_correction"
          autofocus
        >
          <%= gettext("Cancel") %>
        </button>
        <span class="modal-footer__spacer"></span>
        <button
          type="button"
          id="import-correction-confirm"
          class="button-primary"
          phx-click="confirm_correction"
          phx-disable-with={gettext("Correcting…")}
        >
          <%= ngettext(
            "Correct one booking",
            "Correct %{count} bookings",
            length(@corrections)
          ) %>
        </button>
      </div>
    </dialog>
    """
  end

  # --- the result's lists (boards 04 and 04b) ---

  defp remembered_line(%{kind: kind, name: name, account_id: id, outcome: outcome}, cash, depots) do
    accounts = if kind == :cash_account, do: cash, else: depots
    account = account_name(accounts, id)

    # #968, pick H8.8: every stored name of the line isolated in <bdi>.
    case outcome do
      :appended ->
        gettext("“%{name}” is now a former name of %{account}.",
          name: StoredText.slot(:name),
          account: StoredText.slot(:account)
        )
        |> StoredText.isolate(name: name, account: account)

      {:moved, from_id} ->
        gettext("“%{name}” is now a former name of %{account} and no longer of %{from}.",
          name: StoredText.slot(:name),
          account: StoredText.slot(:account),
          from: StoredText.slot(:from)
        )
        |> StoredText.isolate(name: name, account: account, from: account_name(accounts, from_id))

      {:not_offered, holder_id} ->
        gettext("“%{name}” was not remembered: it is the name of %{holder}.",
          name: StoredText.slot(:name),
          holder: StoredText.slot(:holder)
        )
        |> StoredText.isolate(name: name, holder: account_name(accounts, holder_id))
    end
  end

  defp account_name(accounts, id) do
    case Enum.find(accounts, &(&1.id == id)) do
      nil -> "##{id}"
      account -> account.name
    end
  end

  @duplicate_layers [:hash, :retired, :economics, :differs]

  # A row the economic layer skipped whose stored booking the correction
  # lists (found by its date and figures under an older reading, ADR-0053
  # A12) is not a booking with the same amount: it is grouped apart, with
  # the amount stored (#1205).
  defp duplicate_groups(duplicates, corrections) do
    listed = Map.new(corrections, &{&1.row, &1.transaction})

    grouped =
      duplicates
      |> Enum.map(fn dup ->
        case {dup.layer, Map.get(listed, dup.row)} do
          {:economics, %{gross_amount: %Decimal{} = gross} = tx} ->
            dup |> Map.put(:layer, :differs) |> Map.put(:stored, amount(gross, tx.currency_code))

          _other ->
            dup
        end
      end)
      |> Enum.group_by(& &1.layer)

    for layer <- @duplicate_layers,
        entries = Map.get(grouped, layer, []),
        entries != [],
        do: {layer, entries}
  end

  # Each entry of the file by its source row, a companion split off a row
  # with that row's number beside it: `%{source_row => {entry, parent_row}}`.
  defp file_rows(%Preview{entries: entries}) do
    Enum.reduce(entries, %{}, fn entry, rows ->
      Enum.reduce(
        entry.companion_entries || [],
        Map.put(rows, entry.source_row, {entry, nil}),
        &Map.put(&2, &1.source_row, {&1, entry.source_row})
      )
    end)
  end

  defp file_rows(_preview), do: %{}

  # Board 01, found while drawing 1: a row by its number as the file shows
  # it, and a companion split off a row (a tax refund) by that row's number
  # and its kind, never by its internal id ("7.tax_refund.1").
  defp row_label(file_rows, row) do
    case Map.get(file_rows, row) do
      {entry, parent_row} when not is_nil(parent_row) ->
        gettext("%{row} (%{kind})", row: parent_row, kind: kind_label(entry.kind))

      _row ->
        row
    end
  end

  # Why the apply skipped a row, in the page's words rather than the
  # applier's (board 01, found while drawing 1): the apply's own reasons,
  # read off the entry; a companion of a row that was not imported is skipped
  # with it. A row the page cannot find keeps the result's text.
  defp skip_reason(file_rows, %{row: row, reason: reason}) do
    case Map.get(file_rows, row) do
      {entry, parent_row} ->
        case Imports.unimportable_reason(entry) do
          {:never_imported, kind} ->
            gettext("%{kind} is never imported", kind: kind_label(kind))

          {:no_amount, kind} ->
            gettext("%{kind} without an amount — nothing to book", kind: kind_label(kind))

          nil when not is_nil(parent_row) ->
            gettext("the row itself was not imported")

          nil ->
            reason
        end

      nil ->
        reason
    end
  end

  # Why no security resolves for a row, in the page's words, not the applier's:
  # the securities by name, never by record number. Public for its table test.
  @doc false
  def unresolved_reason(%{cause: {:ambiguous, tier, count}}) do
    ngettext(
      "one existing security shares this identifier: %{identifier}",
      "%{count} existing securities share this identifier: %{identifier}",
      count,
      identifier: identifier_label(tier)
    )
  end

  def unresolved_reason(%{cause: {:identifier_veto, %{name: name}}}) do
    gettext(
      "a likely match, %{name}, differs on a stronger identifier — possibly an ISIN change not recorded yet",
      name: quoted(name)
    )
  end

  def unresolved_reason(%{cause: {:cross_tier, securities}}) do
    gettext("different identifiers point at different existing securities: %{names}",
      names: quoted_names(securities)
    )
  end

  def unresolved_reason(%{cause: {:config_at_risk, securities}}) do
    gettext(
      "creating it would leave strategy configuration (category assignments or position targets) stranded on: %{names}",
      names: quoted_names(securities)
    )
  end

  defp identifier_label(:wkn), do: gettext("WKN")
  defp identifier_label(:ticker), do: gettext("ticker and currency")
  defp identifier_label(:name), do: gettext("name and currency")

  defp quoted(name), do: gettext("“%{name}”", name: name)

  defp quoted_names(securities),
    do: securities |> Enum.map(&quoted(&1.name)) |> ReferenceCounts.and_list()

  # What a file row books, in the page's words: its kind and date, the
  # security, the amount (or the quantity), and the file's account names.
  defp row_description(file_rows, row) do
    case Map.get(file_rows, row) do
      {entry, _parent_row} -> entry_description(entry)
      nil -> gettext("a row of the file")
    end
  end

  defp entry_description(entry) do
    [
      "#{kind_label(entry.kind)} #{entry.date && Format.date(entry.date)}",
      entry.security && entry.security[:name],
      entry_amount(entry),
      entry_names(entry)
    ]
    |> Enum.reject(&(&1 in [nil, ""]))
    |> Enum.join(" · ")
  end

  defp entry_amount(%{gross_amount: %Decimal{} = amount, currency_code: currency}),
    do: String.trim("#{Format.money(amount)} #{currency}")

  defp entry_amount(%{quantity: %Decimal{} = quantity}),
    do: gettext("%{quantity} shares", quantity: Format.exact(quantity))

  defp entry_amount(_entry), do: nil

  defp entry_names(%{kind: "security_transfer"} = entry),
    do: arrow(entry.pp_portfolio_name, entry.pp_counter_portfolio_name)

  defp entry_names(entry) do
    case entry.pp_account_name do
      nil -> arrow(entry.pp_portfolio_name, entry.pp_counter_portfolio_name)
      account -> arrow(account, entry.pp_counter_account_name)
    end
  end

  defp arrow(nil, nil), do: nil
  defp arrow(from, nil), do: from
  defp arrow(nil, to), do: to
  defp arrow(from, to), do: "#{from} → #{to}"

  # The ADR-0029 §2 security-mapping step: one classified resolution row per
  # unique security reference plus the pre-apply inverse check, recomputed on
  # every parse/remount (the ladder runs against the CURRENT database).
  defp assign_security_resolutions(socket, nil) do
    socket
    |> assign(:security_resolutions, [])
    |> assign(:unmatched_config, [])
    |> assign(:unmatched_config_scope, :full_export)
    |> assign(:remap, blank_remap())
  end

  defp assign_security_resolutions(socket, %Preview{} = preview) do
    %{resolutions: resolutions, unmatched_config: unmatched, unmatched_config_scope: scope} =
      Imports.resolve_securities(preview)

    socket
    |> assign(:security_resolutions, resolutions)
    |> assign(:unmatched_config, unmatched)
    |> assign(:unmatched_config_scope, scope)
    |> assign_remap_lookups()
  end

  # #1174: the bucket tag starts empty, so an import tags nothing unless the
  # operator names a bucket; an empty field is "no tag" (`effective_bucket_tag/1`).
  # `bucket_skip` stays for a mapping parked before the field lost its
  # checkbox, and is false for every new one.
  defp blank_mapping do
    %{
      bucket_tag: "",
      bucket_skip: false,
      cash: %{},
      depot: %{},
      security: %{},
      # ADR-0050 §4: the per-name "remember" of a remap, on by default; only a
      # "false" is ever stored. Its control is the preview's board-04 work.
      remember: %{"cash" => %{}, "depot" => %{}},
      # The choice the preview prefilled per file name, as shown: only a
      # choice the operator changed from it is a remap to remember.
      prefill: %{"cash" => %{}, "depot" => %{}},
      # #1313: the other portfolios whose held-back rows the operator takes
      # over anyway; none by default.
      include: []
    }
  end

  # Auto-prefill (ADR-0050 §4) through the resolution the apply uses: an
  # exact live name, then a former name → that account; a name found by
  # neither → create-new; an ambiguous name → nothing ("Decide…"). A name
  # unknown to the stored history, in a file whose other names are known,
  # → nothing either, whatever it resolves to (§2 as amended on 2026-10-07):
  # every row under it is a hash miss, so a prefill would book the history
  # it names a second time. The dry run's answer may release it later
  # (`take_refined_counts/2`, the amendment of 2026-10-09, #1195).
  defp initial_mapping_for(%Preview{} = preview, %{resolutions: resolutions} = states) do
    %{"cash" => cash_resolutions, "depot" => depot_resolutions} = resolutions

    cash_pp_names = Mapping.unique_cash_pp_names(preview)
    depot_pp_names = Mapping.unique_depot_pp_names(preview)
    # E25 S5 (F35): every depot's default cash account in one pass.
    default_cash = Mapping.default_cash_by_depot(preview)

    cash =
      Map.new(cash_pp_names, fn pp_name ->
        {pp_name,
         prefill(
           unseen?(states, "cash", pp_name),
           Map.fetch!(cash_resolutions, pp_name),
           pp_name
         )}
      end)

    depot =
      Map.new(depot_pp_names, fn pp_name ->
        target =
          prefill(
            unseen?(states, "depot", pp_name),
            Map.fetch!(depot_resolutions, pp_name),
            pp_name
          )

        default_cash_pp = Map.get(default_cash, pp_name)

        cash_value =
          if default_cash_pp && default_cash_pp in cash_pp_names,
            do: "pp:#{default_cash_pp}",
            else: ""

        {pp_name, %{"target" => target, "cash" => cash_value}}
      end)

    prefill = %{
      "cash" => cash,
      "depot" => Map.new(depot, fn {pp_name, %{"target" => target}} -> {pp_name, target} end)
    }

    %{blank_mapping() | cash: cash, depot: depot, prefill: prefill}
  end

  defp prefill(true = _unseen, _resolution, _pp_name), do: ""
  defp prefill(false, {:ok, id, _tier}, _pp_name), do: "existing:#{id}"
  defp prefill(false, :none, pp_name), do: "create:#{pp_name}"
  defp prefill(false, {:ambiguous, _tier, _ids}, _pp_name), do: ""

  # The mapping takes only the shapes its form sends (E25 S4, F17): a string
  # per cash name, a map of strings per depot and per security row, a string
  # tag. Anything else changes nothing — the mapping is parked in the preview
  # store, so a shape the page cannot render would crash every remount.
  #
  # Cash and depot rows are addressed by their opaque key (E25 S5, F42): a
  # file name never becomes part of a field name, where brackets in it would
  # nest into another row's parameters. A key the preview did not hand out is
  # ignored.
  defp mapping_from_params(params, %{mapping: current, row_names: row_names} = assigns) do
    params = LiveParam.map(params)

    %{
      bucket_tag: LiveParam.string(Map.get(params, "bucket_tag")) || current.bucket_tag,
      bucket_skip: parse_bucket_skip(Map.get(params, "bucket_skip"), current.bucket_skip),
      cash:
        Map.merge(
          current.cash,
          params |> Map.get("cash") |> by_name(row_names["cash"]) |> LiveParam.form()
        ),
      depot:
        merge_rows(
          current.depot,
          params |> Map.get("depot") |> by_name(row_names["depot"]),
          @depot_fields
        ),
      security:
        merge_rows(
          Map.get(current, :security, %{}),
          params |> Map.get("security") |> handed_out(assigns.security_resolutions),
          @security_fields
        ),
      remember:
        merge_remember(Map.get(current, :remember, blank_mapping().remember), params, row_names),
      prefill: Map.get(current, :prefill, blank_mapping().prefill),
      include: merge_include(included_portfolios(current), params, assigns)
    }
  end

  # "include_portfolio[<id>]" = "true" switches a held-back group on, any
  # other value off (#1313). Only a group the preview handed out is
  # addressed; a field the form did not send keeps the switch as it was.
  defp merge_include(current, params, assigns) do
    case Map.get(params, "include_portfolio") do
      %{} = given ->
        offered = MapSet.new(held_back_groups(assigns.account_states), & &1.portfolio_id)

        switched =
          for {raw_id, value} <- LiveParam.map(given),
              {:ok, id} <- [LiveParam.fetch_id(raw_id)],
              MapSet.member?(offered, id),
              into: %{},
              do: {id, value == "true"}

        current
        |> Enum.reject(&Map.has_key?(switched, &1))
        |> Enum.concat(for {id, true} <- switched, do: id)
        |> Enum.sort()

      _absent ->
        current
    end
  end

  defp by_name(given, names) do
    for {key, value} <- LiveParam.map(given),
        is_binary(key),
        name = Map.get(names, key),
        name != nil,
        into: %{},
        do: {name, value}
  end

  # E25 S5 review round (F42): a security row is kept only under a key the
  # page's resolution plan handed out; any other key addresses nothing.
  defp handed_out(given, resolutions) do
    keys = MapSet.new(resolutions, & &1.key)
    for {key, row} <- LiveParam.map(given), MapSet.member?(keys, key), into: %{}, do: {key, row}
  end

  # "remember[cash][<key>]" / "remember[depot][<key>]" = "false" switches a
  # remap's remembering off; anything else leaves it on (the default).
  defp merge_remember(current, params, row_names) do
    case Map.get(params, "remember") do
      %{} = given ->
        Map.new(["cash", "depot"], fn group ->
          given_names = given |> Map.get(group) |> by_name(row_names[group]) |> LiveParam.form()
          {group, Map.merge(Map.get(current, group, %{}), given_names)}
        end)

      _absent ->
        current
    end
  end

  # Per-key deep merge so a change event carrying only some of a row's fields
  # (a depot's target / cash, a security's choice / ack / record_isin_change)
  # never drops the others; a row that is not a map, and a field that is not
  # a string or not the row's, is ignored.
  defp merge_rows(current, given, fields) do
    rows =
      for {key, row} <- LiveParam.map(given), is_binary(key) and is_map(row), into: %{} do
        {key, row |> LiveParam.form() |> Map.take(fields)}
      end

    Map.merge(current, rows, fn _key, old, new ->
      if is_map(old), do: Map.merge(old, new), else: new
    end)
  end

  defp parse_bucket_skip(nil, current), do: current
  defp parse_bucket_skip(value, _current), do: value == "true"

  # --- security mapping step helpers (ADR-0029 §2) ---

  defp security_choice(mapping, res) do
    case get_in(Map.get(mapping, :security, %{}), [res.key, "choice"]) do
      nil -> default_security_choice(res)
      value -> value
    end
  end

  # A surfaced decision starts undecided; creations (plain and config-at-risk)
  # default to "create" — the config-at-risk row additionally needs its
  # per-row acknowledgment before apply unblocks.
  defp default_security_choice(%{status: :needs_decision}), do: ""
  defp default_security_choice(_res), do: "create"

  defp security_ack?(mapping, res) do
    get_in(Map.get(mapping, :security, %{}), [res.key, "ack"]) == "true"
  end

  defp security_record_isin_change?(mapping, res) do
    get_in(Map.get(mapping, :security, %{}), [res.key, "record_isin_change"]) == "true"
  end

  defp chosen_existing_security(mapping, res, known) do
    case security_choice(mapping, res) do
      "existing:" <> id_str ->
        case LiveParam.id(id_str) do
          nil -> nil
          id -> Map.get(known, id)
        end

      _other ->
        nil
    end
  end

  # Override durability (§2): offer recording the remap as a §3 ISIN change
  # exactly when the entry carries an ISIN that differs from the chosen
  # security's current ISIN (an ISIN-less target has nothing to alias).
  defp isin_change_applicable?(res, target) do
    is_binary(res.ref.isin) and not is_nil(target) and is_binary(target.isin) and
      target.isin != res.ref.isin
  end

  attr(:mapping, :map, required: true)
  attr(:known, :map, required: true)
  attr(:res, :map, required: true)

  defp isin_change_offer(assigns) do
    target = chosen_existing_security(assigns.mapping, assigns.res, assigns.known)
    assigns = assign(assigns, :target, target)

    ~H"""
    <%= if isin_change_applicable?(@res, @target) do %>
      <label>
        <input type="hidden" name={"security[#{@res.key}][record_isin_change]"} value="false" />
        <input
          type="checkbox"
          name={"security[#{@res.key}][record_isin_change]"}
          value="true"
          checked={security_record_isin_change?(@mapping, @res)}
        />
        <span>
          <%= gettext("Record %{isin} as an ISIN change (the current ISIN %{current} becomes a former-ISIN alias)",
            isin: @res.ref.isin,
            current: @target.isin
          ) %>
        </span>
      </label>
    <% end %>
    """
  end

  defp tier_label(:isin), do: gettext("matched via ISIN")
  defp tier_label(:former_isin), do: gettext("matched via former ISIN")
  defp tier_label(:wkn), do: gettext("matched via WKN")
  defp tier_label(:ticker), do: gettext("matched via ticker")
  defp tier_label(:name), do: gettext("matched via name")

  defp decision_text(%{status: :config_at_risk} = res) do
    names = Enum.map_join(res.at_risk, ", ", & &1.security.name)

    gettext(
      "Creating this security would leave strategy configuration (category assignments or position targets) stranded on: %{names}. Map it to the existing security, or explicitly confirm the creation.",
      names: names
    )
  end

  defp decision_text(%{conflict: %{type: :ambiguous}}) do
    gettext(
      "Several existing securities share this identifier — pick the right one or create a new security."
    )
  end

  defp decision_text(%{conflict: %{type: :identifier_veto}}) do
    gettext(
      "A likely match differs on a stronger identifier — possibly an ISIN change that has not been recorded yet. Map it explicitly (optionally recording the ISIN change) or create a new security."
    )
  end

  # E25 S5 (F36): one key standing for two references fails closed.
  defp decision_text(%{conflict: %{type: :key_collision}}) do
    gettext(
      "Two securities of this file cannot be told apart, so the import is refused. Correct them in Portfolio Performance and export again."
    )
  end

  defp decision_text(%{conflict: %{type: :cross_tier}}) do
    gettext(
      "Different identifiers point at different existing securities. Decide which one this entry belongs to."
    )
  end

  defp cash_value(mapping, pp_name), do: Map.get(mapping.cash, pp_name)

  defp depot_target_value(mapping, pp_name) do
    case Map.get(mapping.depot, pp_name) do
      %{"target" => t} -> t
      _ -> nil
    end
  end

  defp depot_cash_value(mapping, pp_name) do
    case Map.get(mapping.depot, pp_name) do
      %{"cash" => c} -> c
      _ -> nil
    end
  end

  defp total_entries(%Preview{entries: entries}) do
    Enum.reduce(entries, 0, fn e, acc -> acc + 1 + length(e.companion_entries || []) end)
  end

  # True iff every row that needs a decision has one the apply can carry out:
  # a cash row a choice, a depot row a target and a cash account. A choice of
  # "+ Create new" for a name the guard refuses is no choice (board 04b); an
  # ambiguous row with no new booking needs none (board 04, note 4). The
  # bucket tag never blocks — blank behaves like skip.
  defp mapping_complete?(%{cash_pp_names: cashes, depot_pp_names: depots} = assigns) do
    Enum.all?(cashes, &(cash_row_state(assigns, &1) in [:ok, :skip])) and
      Enum.all?(depots, &(depot_row_state(assigns, &1) in [:ok, :skip])) and
      security_decisions_complete?(assigns)
  end

  # :ok, :skip (undecided, and no decision needed) or :missing.
  defp cash_row_state(assigns, pp_name) do
    choice = Map.get(assigns.mapping.cash, pp_name)

    state =
      cond do
        not chosen?(choice) ->
          if decision_needed?(assigns.account_states, "cash", pp_name),
            do: :missing,
            else: :skip

        refused_create?(assigns, "cash", pp_name, choice) ->
          :missing

        true ->
          :ok
      end

    unasked(state, assigns, "cash", pp_name)
  end

  # :ok, :skip, or {:missing, :both | :target | :cash}.
  defp depot_row_state(assigns, pp_name) do
    mapped = Map.get(assigns.mapping.depot, pp_name) || %{}
    target = mapped["target"]
    cash = mapped["cash"]

    if not chosen?(target) and not decision_needed?(assigns.account_states, "depot", pp_name) do
      :skip
    else
      target_ok? = chosen?(target) and not refused_create?(assigns, "depot", pp_name, target)
      cash_ok? = chosen?(cash) and depot_cash_ok?(assigns, target, cash)

      state =
        case {target_ok?, cash_ok?} do
          {true, true} -> :ok
          {false, false} -> {:missing, :both}
          {false, true} -> {:missing, :target}
          {true, false} -> {:missing, :cash}
        end

      unasked(state, assigns, "depot", pp_name)
    end
  end

  # #1168: a row that asks for no mapping (no new booking) never blocks the
  # confirm. A complete prefill is passed as before; an incomplete one — a
  # depot whose file names no cash account for it — is left to the apply's
  # own resolution, the path of an undecided row with nothing new, which
  # holds the name (ADR-0050 §3, §4).
  defp unasked(state, assigns, group, pp_name) do
    if state not in [:ok, :skip] and nothing_to_map?(assigns, group, pp_name),
      do: :skip,
      else: state
  end

  # A depot's cash account named by a file cash name the mapping leaves
  # undecided (an ambiguous name with nothing new) links nothing; that is
  # fine for an existing depot, whose own cash account stays, and not for a
  # depot the import would create.
  defp depot_cash_ok?(assigns, target, "pp:" <> cash_name) do
    chosen?(Map.get(assigns.mapping.cash, cash_name)) or match?("existing:" <> _, target)
  end

  defp depot_cash_ok?(_assigns, _target, _cash), do: true

  # Only where the row has a new booking: without one nothing is created,
  # and the choice cannot fail the import.
  defp refused_create?(assigns, group, pp_name, "create:" <> _name) do
    row_counts(assigns.account_states, group, pp_name).new > 0 and
      create_refusal(assigns.account_states, group, pp_name, assigns.account_names) != nil
  end

  defp refused_create?(_assigns, _group, _pp_name, _choice), do: false

  # ADR-0029 §2: a surfaced decision requires an explicit choice; a
  # config-at-risk creation requires a remap or the per-row acknowledgment.
  # A row whose bookings are all imported needs neither (#923).
  defp security_decisions_complete?(%{security_resolutions: resolutions} = assigns) do
    Enum.all?(resolutions, &security_row_ready?(assigns, &1))
  end

  defp security_row_ready?(%{account_states: states, mapping: m}, res) do
    not security_decision_needed?(states, res) or security_row_complete?(res, m)
  end

  defp security_row_complete?(%{status: :needs_decision} = res, m) do
    security_choice(m, res) != ""
  end

  defp security_row_complete?(%{status: :config_at_risk} = res, m) do
    case security_choice(m, res) do
      "existing:" <> _id -> true
      "create" -> security_ack?(m, res)
      _other -> false
    end
  end

  defp security_row_complete?(_res, _m), do: true

  # The human-readable list of still-missing mappings, derived from the SAME
  # data `mapping_complete?/1` inspects, so the Confirm hint can never disagree
  # with the button's disabled state (#475).
  defp missing_mappings(%{cash_pp_names: cashes, depot_pp_names: depots} = assigns) do
    cash_missing(assigns, cashes) ++ depot_missing(assigns, depots) ++ security_missing(assigns)
  end

  defp security_missing(%{security_resolutions: resolutions} = assigns) do
    for res <- resolutions, not security_row_ready?(assigns, res) do
      gettext("security: %{name}", name: res.label)
    end
  end

  defp cash_missing(assigns, cashes) do
    for pp <- cashes, cash_row_state(assigns, pp) == :missing do
      gettext("cash account: %{name}", name: pp)
    end
  end

  defp chosen?(value), do: is_binary(value) and value != ""

  defp depot_missing(assigns, depots) do
    Enum.flat_map(depots, fn pp ->
      case depot_row_state(assigns, pp) do
        {:missing, :both} -> [gettext("depot and its cash account: %{name}", name: pp)]
        {:missing, :target} -> [gettext("target depot: %{name}", name: pp)]
        {:missing, :cash} -> [gettext("cash account for depot: %{name}", name: pp)]
        _complete -> []
      end
    end)
  end

  # The portfolio binding is internal (ADR-0024): the applier resolves
  # `Portfolios.default_portfolio/1` itself — no portfolio param here.
  defp build_apply_params(mapping, assigns) do
    assigns = %{assigns | mapping: mapping}

    with {:ok, cash_params} <- cash_params(assigns),
         {:ok, depot_params} <- depot_params(assigns, cash_params),
         {:ok, security_mappings, approved} <- security_params(mapping, assigns),
         bucket_tag = effective_bucket_tag(mapping),
         :ok <- validate_bucket_tag(bucket_tag) do
      {:ok,
       %{
         cash_accounts: cash_params,
         depots: depot_params,
         remember: remember_params(mapping),
         include_portfolios: included_portfolios(mapping),
         bucket_tag: bucket_tag,
         security_mappings: security_mappings,
         approved_resolutions: approved
       }}
    end
  end

  # ADR-0050 §4 and board 04 (G4-A): a remembered remap is a choice the
  # operator changed from the prefill onto an existing account, remembered
  # unless switched off. Every name mapped onto an existing account is passed
  # explicitly, because the applier remembers an absent name by default:
  #
  #   * an unchanged prefill is not remembered — it is the preview's choice,
  #     and a former name removed since the preview opened must not be
  #     written back;
  #   * an append is remembered, and so is a move of another account's
  #     former name, which the row states before the import is applied; a
  #     live name of another account is never remembered (the row says why).
  defp remember_params(mapping) do
    remember = Map.get(mapping, :remember, %{})
    prefill = Map.get(mapping, :prefill, %{})
    depot_targets = Map.new(mapping.depot, fn {pp_name, m} -> {pp_name, m["target"]} end)

    %{
      cash_accounts: remembered(:cash_account, mapping.cash, prefill["cash"], remember["cash"]),
      depots: remembered(:securities_account, depot_targets, prefill["depot"], remember["depot"])
    }
  end

  defp remembered(kind, choices, prefill, switches) do
    for {pp_name, "existing:" <> raw_id = choice} <- choices, into: %{} do
      remember? =
        Map.get(switches || %{}, pp_name) != "false" and
          Map.get(prefill || %{}, pp_name) != choice and remembers?(kind, pp_name, raw_id)

      {pp_name, remember?}
    end
  end

  defp remembers?(kind, pp_name, raw_id) do
    case LiveParam.fetch_id(raw_id) do
      {:ok, id} ->
        case Imports.remember_outcome(kind, pp_name, id) do
          :append -> true
          {:move, _from_id} -> true
          _nothing_to_remember -> false
        end

      :error ->
        false
    end
  end

  # Splits the reviewed security resolutions into the applier's explicit
  # `security_mappings` (user decisions: remaps, acknowledged creations) and
  # the `approved_resolutions` baseline the apply revalidates in-transaction
  # (ADR-0029 §2). Every resolution lands in exactly one of the two maps,
  # except a decision row whose bookings are all imported and that the
  # operator left as it was (#923): the apply never reaches its key, and
  # should a row of it miss its hash after all, the key is in neither map, so
  # the apply aborts with `resolution_diverged` instead of guessing.
  defp security_params(mapping, %{security_resolutions: resolutions} = assigns) do
    Enum.reduce_while(resolutions, {:ok, %{}, %{}}, fn res, {:ok, mappings, approved} ->
      decision =
        if untouched_without_decision?(assigns.account_states, res, mapping),
          do: :untouched,
          else: security_apply_decision(res, mapping)

      case decision do
        {:mapping, value} ->
          {:cont, {:ok, Map.put(mappings, res.key, value), approved}}

        {:approved, digest} ->
          {:cont, {:ok, mappings, Map.put(approved, res.key, digest)}}

        :untouched ->
          {:cont, {:ok, mappings, approved}}

        {:error, _message} = error ->
          {:halt, error}
      end
    end)
  end

  # #923: a row needing no decision whose choice is still the preview's — an
  # undecided "Decide…", or a config-at-risk "+ Create new" without its
  # acknowledgment. An explicit choice (a remap, an ISIN change, "create")
  # goes into the parameters as on any other row.
  defp untouched_without_decision?(states, res, mapping) do
    not security_decision_needed?(states, res) and
      case {res.status, security_choice(mapping, res)} do
        {:needs_decision, ""} -> true
        {:config_at_risk, "create"} -> not security_ack?(mapping, res)
        _explicit -> false
      end
  end

  # The approval is the catalog's own resolution (#1203): a row matched onto
  # a security this file creates on an earlier row is approved as the
  # catalog resolves it, a creation, which is what the apply checks.
  defp security_apply_decision(%{status: :matched} = res, _mapping) do
    {:approved, res.approval}
  end

  defp security_apply_decision(res, mapping) do
    case {res.status, security_choice(mapping, res)} do
      {_status, "existing:" <> id_str} ->
        case LiveParam.fetch_id(id_str) do
          {:ok, id} -> {:mapping, existing_security_mapping(res, mapping, id)}
          :error -> {:error, gettext("Invalid security id.")}
        end

      {:create, "create"} ->
        {:approved, :create}

      {:needs_decision, "create"} ->
        {:mapping, :create}

      {:config_at_risk, "create"} ->
        if security_ack?(mapping, res) do
          {:mapping, :create}
        else
          {:error, gettext("Confirm the flagged creation of security %{name}.", name: res.label)}
        end

      _other ->
        {:error, gettext("Decide how to import security %{name}.", name: res.label)}
    end
  end

  defp existing_security_mapping(res, mapping, id) do
    if security_record_isin_change?(mapping, res) do
      {:existing, id, :record_isin_change}
    else
      {:existing, id}
    end
  end

  # Pre-validates the tag BEFORE the apply starts (fix round): a too-long or
  # scope-colliding tag fails here with a clear message instead of aborting
  # the whole import at the very end.
  defp validate_bucket_tag(nil), do: :ok

  defp validate_bucket_tag(tag) do
    case Buckets.validate_tag_bucket_name(tag) do
      :ok -> :ok
      {:error, reason} -> {:error, bucket_tag_error_message(reason)}
    end
  end

  defp bucket_tag_error_message(:name_too_long) do
    gettext("The bucket tag is too long — bucket names carry at most 100 characters.")
  end

  # A tag the text rule refuses, in the account dialog's words (K13).
  defp bucket_tag_error_message({:text, refusal}) do
    message = refusal |> Text.message(max: 100) |> FieldLabel.translate_error()
    gettext("New tag %{message}.", message: message)
  end

  defp bucket_tag_error_message(:name_taken_by_scope_bucket) do
    gettext(
      "The bucket tag names an existing scope bucket. Scope buckets are exclusive and cannot be used as import tags — pick a different tag name."
    )
  end

  # Skip checked or a blank field → no tag (nil); the applier treats nil as
  # "leave the new accounts untagged".
  defp effective_bucket_tag(%{bucket_skip: true}), do: nil

  defp effective_bucket_tag(%{bucket_tag: tag}) when is_binary(tag) do
    case String.trim(tag) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp effective_bucket_tag(_mapping), do: nil

  defp cash_params(%{mapping: mapping, cash_pp_names: pp_names} = assigns) do
    Enum.reduce_while(pp_names, {:ok, %{}}, fn pp_name, {:ok, acc} ->
      case {cash_row_state(assigns, pp_name), Map.get(mapping.cash, pp_name)} do
        # Undecided and nothing new to book: the applier resolves the name
        # itself and holds it (ADR-0050 §3, §4).
        {:skip, _choice} ->
          {:cont, {:ok, acc}}

        {:ok, "existing:" <> id_str} ->
          case LiveParam.fetch_id(id_str) do
            {:ok, id} -> {:cont, {:ok, Map.put(acc, pp_name, {:existing, id})}}
            :error -> {:halt, {:error, gettext("Invalid cash account id.")}}
          end

        {:ok, "create:" <> name} ->
          {:cont, {:ok, Map.put(acc, pp_name, {:create, name})}}

        _missing ->
          {:halt, {:error, gettext("Pick a target for cash account %{n}.", n: pp_name)}}
      end
    end)
  end

  defp depot_params(%{mapping: mapping, depot_pp_names: pp_names} = assigns, cash_params) do
    Enum.reduce_while(pp_names, {:ok, %{}}, fn pp_name, {:ok, acc} ->
      with :ok <- depot_row_state(assigns, pp_name),
           %{"target" => target_str, "cash" => cash_str} <- Map.get(mapping.depot, pp_name),
           {:ok, target} <- parse_depot_target(target_str),
           {:ok, cash} <- parse_depot_cash(cash_str, target, cash_params, assigns) do
        {:cont, {:ok, Map.put(acc, pp_name, %{target: target, cash: cash})}}
      else
        :skip ->
          {:cont, {:ok, acc}}

        _ ->
          {:halt, {:error, gettext("Pick a target and cash account for depot %{n}.", n: pp_name)}}
      end
    end)
  end

  defp parse_depot_target("existing:" <> id_str) do
    with {:ok, id} <- LiveParam.fetch_id(id_str), do: {:ok, {:existing, id}}
  end

  defp parse_depot_target("create:" <> name), do: {:ok, {:create, name}}
  defp parse_depot_target(_), do: :error

  defp parse_depot_cash("existing:" <> id_str, _target, _cash_params, _assigns) do
    with {:ok, id} <- LiveParam.fetch_id(id_str), do: {:ok, {:existing, id}}
  end

  # A file cash name the mapping leaves undecided links nothing: an existing
  # depot keeps its own cash account (`depot_cash_ok?/3`).
  defp parse_depot_cash("pp:" <> name, {:existing, depot_id}, cash_params, assigns) do
    if Map.has_key?(cash_params, name) do
      {:ok, name}
    else
      case Enum.find(assigns.existing_depots, &(&1.id == depot_id)) do
        %{cash_account_id: cash_id} -> {:ok, {:existing, cash_id}}
        nil -> :error
      end
    end
  end

  defp parse_depot_cash("pp:" <> name, _target, _cash_params, _assigns), do: {:ok, name}
  defp parse_depot_cash(_cash, _target, _cash_params, _assigns), do: :error

  # The applier names the layer that caught the duplicate; the words are the
  # page's (#769), so the German page is German here too.
  defp duplicate_reason(%{layer: :hash}),
    do: gettext("an identical row was imported before (stored content hash)")

  # ADR-0050 §3: the row's content hash was retired when a merge removed the
  # booking that held it.
  defp duplicate_reason(%{layer: :retired}),
    do: gettext("a row with this content was removed by a merge (retired content hash)")

  defp duplicate_reason(%{layer: :economics}),
    do: gettext("an existing booking has the same date, security, quantity and amount")

  defp duplicate_reason(%{layer: :differs}),
    do: gettext("already imported, with a different amount — not corrected by this import")

  defp error_to_string(:too_large), do: gettext("File too large.")
  defp error_to_string(:not_accepted), do: gettext("File type not accepted.")
  defp error_to_string(:too_many_files), do: gettext("Only one file at a time.")
  defp error_to_string(other), do: to_string(other)

  defp parse_error_message(:unknown_format),
    do: gettext("Unknown file format — expected Portfolio Performance JSON or CSV.")

  # Security review 2026-10-12, H56: the version is named only when it is
  # one; any other value the file holds there is a file no export writes.
  # #1267: a string is named as a row message names a value, cut at 40
  # characters and the cut marked.
  defp parse_error_message({:unsupported_version, v}) when is_binary(v) or is_integer(v),
    do: gettext("Unsupported PP JSON version: %{v}", v: PortfolioPerformance.shown(v))

  defp parse_error_message({:unsupported_version, _not_a_version}),
    do: parse_error_message(:malformed_payload)

  # The closing act, UAT-14: the finding and the remedy in the page's
  # language, never the JSON library's English message — only the position
  # it names is kept.
  defp parse_error_message({:invalid_json, message}) do
    case Regex.run(~r/position (\d+)/, to_string(message), capture: :all_but_first) do
      [position] ->
        gettext(
          "The file is not valid JSON (at character %{position}). Remedy: export it again from Portfolio Performance.",
          position: position
        )

      nil ->
        gettext("The file is not valid JSON. Remedy: export it again from Portfolio Performance.")
    end
  end

  defp parse_error_message({:invalid_csv, message}),
    do: gettext("Invalid CSV: %{message}", message: message)

  defp parse_error_message({:missing_columns, missing}),
    do: gettext("CSV missing columns: %{cols}", cols: Enum.join(missing, ", "))

  defp parse_error_message(:empty_csv), do: gettext("The CSV file is empty.")

  # E25 S5 (F34, board 11): the finding and the remedy, in the error band.
  defp parse_error_message(:invalid_encoding),
    do:
      gettext(
        "The file is not UTF-8 encoded. Remedy: export it again from Portfolio Performance and drop the file without saving it in a spreadsheet first."
      )

  defp parse_error_message(:malformed_payload),
    do: gettext("The file could not be read as a Portfolio Performance export.")

  # E25 S5 (F35, board 11): what is too much and what a file that fits looks
  # like; the cap itself is named nowhere on the page.
  defp parse_error_message(:too_many_names),
    do:
      gettext(
        "The file names too many different accounts, depots or securities for one preview. Remedy: create smaller exports in Portfolio Performance, for example one per account or depot, and import them one after another."
      )

  defp parse_error_message({:too_many_rows, n}),
    do:
      gettext("The file has %{n} rows; the import is sized for at most %{max}.",
        n: n,
        max: PortfolioPerformance.max_rows()
      )

  # E25 S5 (F38): the cap counts the entries a file expands into.
  defp parse_error_message({:too_many_entries, n}),
    do:
      gettext(
        "The file expands to %{n} entries (its rows and the tax refunds they split off); the import is sized for at most %{max}.",
        n: n,
        max: PortfolioPerformance.max_rows()
      )

  # A per-row insert rejection (e.g. a currency that does not match the
  # resolved cash account, issue #343) carries the rejecting changeset.
  # Surface its validation messages instead of an opaque struct dump so the
  # preview tells the user exactly which row and rule failed.
  # Board 07, found while drawing 7 (#1179): the row a failed insert names
  # is labelled as every list of the page labels it, a refund split off a
  # row by that row and its kind, never by its internal id.
  defp apply_error_message(
         %{row: row, reason: {:insert_failed, %Ecto.Changeset{} = changeset}},
         preview
       ) do
    label = if row, do: row_label(file_rows(preview), row), else: "?"
    errors = changeset_error_text(changeset)

    if json?(preview),
      do: gettext("Entry %{row}: %{errors}", row: label, errors: errors),
      else: gettext("Row %{row}: %{errors}", row: label, errors: errors)
  end

  defp apply_error_message(reason, _preview), do: apply_error_message(reason)

  # The tag write failed inside the apply (fix round belt-and-braces for the
  # race where the colliding scope bucket appears after the pre-validation):
  # surface the same clear message, never an `inspect` dump.
  defp apply_error_message({:bucket_tag_failed, :name_taken_by_scope_bucket}) do
    bucket_tag_error_message(:name_taken_by_scope_bucket)
  end

  defp apply_error_message({:bucket_tag_failed, %Ecto.Changeset{} = changeset}) do
    gettext("Bucket tag: %{errors}", errors: changeset_error_text(changeset))
  end

  # A selected override target vanished between preview and apply.
  defp apply_error_message({:invalid_security_mapping, _key}) do
    gettext(
      "A selected security no longer exists — review the security mapping and confirm again."
    )
  end

  defp apply_error_message({:record_isin_change_failed, _key, %Ecto.Changeset{} = changeset}) do
    gettext("Recording the ISIN change failed: %{errors}",
      errors: changeset_error_text(changeset)
    )
  end

  # A forced :create override collided with an existing security (e.g. a
  # live-ISIN unique constraint): surface the rejecting changeset's field
  # messages instead of an opaque tuple dump.
  defp apply_error_message({:security_create_failed, %Ecto.Changeset{} = changeset}) do
    gettext("Creating the security failed: %{errors}", errors: changeset_error_text(changeset))
  end

  defp apply_error_message({failed, name, %Ecto.Changeset{} = changeset})
       when failed in [:cash_create_failed, :depot_create_failed] do
    gettext("Creating the account %{name} failed: %{errors}",
      name: name,
      errors: changeset_error_text(changeset)
    )
  end

  defp apply_error_message({:portfolio_create_failed, %Ecto.Changeset{} = changeset}) do
    gettext("Creating the portfolio failed: %{errors}", errors: changeset_error_text(changeset))
  end

  # ADR-0050 §4: an account name two accounts carry is never guessed.
  defp apply_error_message({:ambiguous_account_name, _kind, name, _ids}) do
    gettext(
      "Several accounts are named %{name}. Pick the one this export's %{name} books to, then confirm again. Nothing was written.",
      name: name
    )
  end

  defp apply_error_message({:security_key_collision, _key}) do
    gettext(
      "Two securities of this file cannot be told apart, so the import is refused. Correct them in Portfolio Performance and export again."
    )
  end

  # Named messages only (#769): no reason is shown as an inspected term.
  defp apply_error_message(_reason), do: gettext("Import failed. Nothing was written.")

  # Each field by its label, never its key (board
  # ux-design-2026-10-04/09-import-correction, found while drawing), and each
  # message in the page's language, as the booking drawer states its
  # refusals (`FieldLabel.changeset_message/1`).
  defp changeset_error_text(%Ecto.Changeset{} = changeset),
    do: FieldLabel.changeset_message(changeset)

  # The parser warnings as the portfolio reads them (`Imports.row_errors/2`),
  # a refused row whose booking is already stored saying so in words (#1219,
  # board ux-design-2026-11-01-sprint22/03 ③): the refusal's reason, then
  # "already booked:" and the booking — date, kind, security, quantity,
  # amount and account, and whether it was entered by hand — and "do not
  # book it again" where the remedy stood. Plain text, because the warnings
  # box is a copyable <pre>. Two or more bookings are all named and none is
  # chosen, in the correction section's words.
  #
  #
  # The privacy mode (Sprint 26 I22): a booked row's own figures are hidden
  # in its head here, the booking's through `Format`, so the sentence it
  # becomes is shown as it is; every other row's figures are hidden when its
  # message is shown (`shown_message/2`).
  defp shown_row_errors(preview) do
    preview
    |> Imports.row_errors()
    |> Enum.map(fn
      %{booked: booked} = error ->
        booked = %{booked | head: Format.figures_in(booked.head, quoted(preview, error))}
        %{error | message: booked_message(booked)}

      error ->
        error
    end)
  end

  # A row's message as the page shows it: the figures it quotes
  # (`Preview`'s `figures`) hidden in the privacy mode, each as the stand-in
  # text a template draws as the bar; a booked row's sentence as it is.
  defp shown_message(_preview, %{booked: _booked} = error), do: error.message

  defp shown_message(preview, error),
    do: Format.figures_in(error.message, quoted(preview, error))

  defp quoted(%Preview{figures: figures}, %{row: row}), do: Map.get(figures, row, [])

  defp booked_message(%{head: head, again: again, bookings: [booking]}),
    do:
      gettext("%{head} — already booked: %{booking}. %{again}",
        head: head,
        booking: booking_words(booking),
        again: again
      )

  defp booked_message(%{head: head, again: again, bookings: bookings}),
    do:
      gettext("%{head} — %{matches}: %{bookings}. %{again}",
        head: head,
        matches:
          ngettext(
            "One stored booking matches",
            "%{count} stored bookings match",
            length(bookings)
          ),
        bookings: Enum.map_join(bookings, "; ", &booking_words/1),
        again: again
      )

  defp booking_words(%Ledger.Transaction{} = booking) do
    [
      gettext("%{kind} of %{date}",
        kind: kind_label(booking.type),
        date: Format.date(booking.date)
      ),
      booking.security && booking.security.name,
      booking.quantity && gettext("%{quantity} shares", quantity: Format.exact(booking.quantity)),
      booking_place(booking),
      if(is_nil(booking.import_hash), do: gettext("entered by hand"), else: gettext("imported"))
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(", ")
  end

  defp booking_place(%Ledger.Transaction{type: "cash_transfer"} = booking),
    do:
      gettext("%{amount} %{currency} from %{from} to %{to}",
        amount: Format.decimal(booking.gross_amount, 2),
        currency: booking.currency_code,
        from: booking.cash_account.name,
        to: booking.counter_cash_account.name
      )

  defp booking_place(%Ledger.Transaction{type: "security_transfer"} = booking),
    do:
      gettext("from %{from} to %{to}",
        from: booking.securities_account.name,
        to: booking.counter_securities_account.name
      )

  defp booking_place(%Ledger.Transaction{cash_account: %{name: account}} = booking),
    do:
      gettext("%{amount} %{currency} on %{account}",
        amount: Format.signed_decimal(Ledger.Projection.cash_amount(booking), 2),
        currency: booking.currency_code,
        account: account
      )

  defp booking_place(%Ledger.Transaction{securities_account: %{name: depot}}),
    do: gettext("in %{depot}", depot: depot)

  defp booking_place(_booking), do: nil

  defp parser_warning_text(errors, preview) do
    errors
    |> Enum.map(fn err -> row_message(preview, err.row || "?", shown_message(preview, err)) end)
    |> Enum.join("\n")
  end

  # #962: "“Tagesgeld Extra”, now Tagesgeld · 1 booking", the file's name
  # and the account's live name each isolated.
  defp former_name_line(%{kind: kind, name: name, account_id: id, count: count}, cash, depots) do
    accounts = if kind == :depot, do: depots, else: cash

    StoredText.isolate(
      ngettext(
        "“%{name}”, now %{account} · %{count} booking",
        "“%{name}”, now %{account} · %{count} bookings",
        count,
        name: StoredText.slot(:name),
        account: StoredText.slot(:account)
      ),
      name: name,
      account: account_name(accounts, id)
    )
  end

  # Board 07, found while drawing 9: a real plural, in the format's word.
  defp collapsed_line(preview, count),
    do:
      if(json?(preview),
        do:
          ngettext(
            "One entry collapsed onto the same resolved booking within this file.",
            "%{count} entries collapsed onto the same resolved booking within this file.",
            count
          ),
        else:
          ngettext(
            "One row collapsed onto the same resolved booking within this file.",
            "%{count} rows collapsed onto the same resolved booking within this file.",
            count
          )
      )

  # #1207 (2): the rows the preview refused that the stored history does
  # not hold — the row errors as the preview showed them, less those whose
  # message the stored history replaced (`Imports.row_errors/2`).
  # A row whose booking is already stored (#1219) was not imported either,
  # and is listed with the sentence the preview showed (board
  # ux-design-2026-11-01-sprint22/03 ③).
  defp refused_rows(%Preview{errors: errors}, shown) when length(errors) == length(shown) do
    for {error, row} <- Enum.zip(errors, shown),
        error.message == row.message or Map.has_key?(row, :booked),
        do: row
  end

  defp refused_rows(_preview, _shown), do: []

  defp refused_rows_head(preview, count),
    do:
      if(json?(preview),
        do:
          ngettext(
            "One entry the preview refused was not imported:",
            "%{count} entries the preview refused were not imported:",
            count
          ),
        else:
          ngettext(
            "One row the preview refused was not imported:",
            "%{count} rows the preview refused were not imported:",
            count
          )
      )

  # --- a row as its format numbers it (board 07 ⑥, #1179) ---

  # A JSON export numbers its rows by their place in its `transactions`
  # list, which no line of the file shows, so a JSON preview and its done
  # page say "Entry N"; a CSV's "Row N" is the row a spreadsheet shows
  # (#1128).
  defp json?(%Preview{format: :json}), do: true
  defp json?(_preview), do: false

  defp row_heading(preview),
    do: if(json?(preview), do: gettext("Entry"), else: gettext("Row"))

  defp row_ref(preview, row),
    do:
      if(json?(preview),
        do: gettext("Entry %{row}", row: row),
        else: gettext("Row %{row}", row: row)
      )

  # A parser warning, its own ending in the format's word: the parsers write
  # one message per refusal for both formats.
  defp row_message(preview, row, message) do
    if json?(preview) do
      message =
        String.replace(message, gettext("— row not imported"), gettext("— entry not imported"))

      gettext("Entry %{row}: %{message}", row: row, message: message)
    else
      gettext("Row %{row}: %{message}", row: row, message: message)
    end
  end

  defp row_reason(preview, row, reason),
    do:
      if(json?(preview),
        do: gettext("Entry %{row}: %{reason}", row: row, reason: reason),
        else: gettext("Row %{row}: %{reason}", row: row, reason: reason)
      )

  defp row_described(preview, row, description),
    do:
      if(json?(preview),
        do: gettext("Entry %{row}: %{description}", row: row, description: description),
        else: gettext("Row %{row}: %{description}", row: row, description: description)
      )

  defp row_behind_anchor(preview, bindings),
    do:
      if(json?(preview),
        do:
          gettext(
            "Entry %{row}: %{description} — set balance of %{account} on %{date}",
            bindings
          ),
        else:
          gettext("Row %{row}: %{description} — set balance of %{account} on %{date}", bindings)
      )

  defp row_internal_transfer(preview, bindings),
    do:
      if(json?(preview),
        do: gettext("Entry %{row}: %{kind} %{date} · %{from} → %{to}", bindings),
        else: gettext("Row %{row}: %{kind} %{date} · %{from} → %{to}", bindings)
      )

  defp correction_refused(preview, bindings),
    do:
      if(json?(preview),
        do:
          gettext(
            "Entry %{row}: the correction was refused: %{reason}. Nothing was corrected.",
            bindings
          ),
        else:
          gettext(
            "Row %{row}: the correction was refused: %{reason}. Nothing was corrected.",
            bindings
          )
      )
end
