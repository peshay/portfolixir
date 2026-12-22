defmodule PortfolixirWeb.PortfolioAccountsLive do
  @moduledoc """
  Accounts & depots administration (ADR-0022 area, reshaped by ADR-0024,
  #491/#559, UAT fix round v2 "disciplined table"): one entity per row, one
  depot/cash pair per `<tbody>` band. A pair whose depot and cash account
  carry the same buckets shows ONE merged chip group ("Both") spanning both
  rows; "Tag separately" or diverged sets split it into per-entity groups.
  Bucket membership is editable as chips with a popover picker, creation runs
  through a single dialog (`PortfolixirWeb.PortfolioAccounts.AccountFormDialog`),
  and the minimal read-only list of every portfolio record stays (ADR-0024
  modification 1: no invisible writable resource). No portfolio decision
  appears anywhere — the internal compatibility binding resolves to one
  deterministic default portfolio.
  """

  use PortfolixirWeb, :live_view

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.Delete
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias PortfolixirWeb.AccountNames
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.DecimalInput
  alias PortfolixirWeb.FieldLabel
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.PortfolioAccounts.AccountFormDialog
  alias PortfolixirWeb.PortfolioAccounts.MergeDialog
  alias PortfolixirWeb.PortfolioAccounts.MergeRecords
  alias PortfolixirWeb.PortfolioAccounts.RenameDialog
  alias PortfolixirWeb.StoredText

  @color_format ~r/^#[0-9a-fA-F]{3,8}$/

  # Chip overflow cap: the fifth and later chips collapse into a "+N" chip;
  # the full set stays reachable (and removable) inside the picker.
  @max_visible_chips 4

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:account_dialog?, false)
     # ADR-0050 (L5a, G1-A): the open row menu, and the one lifecycle dialog
     # it opened — rename, merge, or the refusal of a delete.
     |> assign(:account_menu, nil)
     |> assign(:rename, nil)
     |> assign(:merge, nil)
     |> assign(:delete_blocked, nil)
     |> assign(:result, nil)
     |> assign(:balance_dialog, nil)
     |> assign(:balance_error, nil)
     |> assign(:balance_invalid, [])
     |> assign(:picker, nil)
     # Session-only: bucket cells whose "+N" overflow is expanded in place
     # (issue 842, pick E2-A), keyed by {owner, owner_id}.
     |> assign(:overflow_open, MapSet.new())
     |> assign(:bucket_error, nil)
     # Session-only: pairs the user chose to tag separately. Never persisted —
     # a reload merges equal sets again.
     |> assign(:split_pairs, MapSet.new())
     # ADR-0050 §12 (Sprint 17 V1, G2-A): the merge record a link opened.
     |> assign(:merge_focus, nil)
     |> load_state()}
  end

  # `?merge=<id>` opens the merge records and that record's result
  # server-side (G2-A ⑤): a fragment alone does not reliably open a
  # `<details>`. An id no record carries opens nothing.
  @impl true
  def handle_params(params, _uri, socket) do
    {:noreply, assign(socket, :merge_focus, LiveParam.id(params["merge"]))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path="/portfolios"
      page_title={gettext("Accounts & depots")}
      page_subtitle={gettext("Depots, cash accounts, and their buckets")}
    >
      <div id="portfolios-workspace" class="workspace-page">
        <section id="accounts-panel" class="workspace-section">
          <div class="section-head">
            <h2 id="accounts-heading" class="result-focus-fallback" tabindex="-1">
              <%= gettext("Depots and cash accounts") %>
            </h2>
            <button
              id="add-account-button"
              type="button"
              class="button-primary"
              phx-click="open_account_dialog"
            >
              <AppShell.icon name={:plus} size={14} /> <%= gettext("Add depot & account") %>
            </button>
          </div>

          <AppShell.inline_result
            id="accounts-result"
            result={@result}
            focus_fallback="#accounts-heading"
          />

          <%= if @rows == [] do %>
            <p class="hint" data-role="accounts-empty">
              <%= gettext("No accounts yet — add a first depot and cash account.") %>
            </p>
          <% else %>
            <div class="data-table-wrapper">
              <table id="accounts-table" class="data-table accounts-table" data-role="accounts-table">
                <thead>
                  <tr>
                    <th><%= gettext("Name") %></th>
                    <th><%= gettext("Currency") %></th>
                    <%!-- #1090 (board 08 ④): the two domain words are
                         defined where they first appear, each by an ⓘ on its
                         head; in the card (the wrapper under 840 px, #1145)
                         the head is hidden and the same ⓘ rides in the rows. --%>
                    <th class="accounts-term-head">
                      <%= gettext("Liquidity role") %><.term_info term={:liquidity_role} />
                    </th>
                    <th><%= gettext("Balance") %></th>
                    <th class="accounts-term-head">
                      <%= gettext("Buckets") %><.term_info term={:buckets} class="metric-tooltip--end" />
                    </th>
                    <%!-- #806: row actions behind the kebab (Tables pattern);
                         "Tag separately" moved off the bucket cell, which held
                         four controls for one question. --%>
                    <th class="row-actions-head">
                      <span class="visually-hidden"><%= gettext("Actions") %></span>
                    </th>
                  </tr>
                </thead>
                <tbody
                  :for={row <- @rows}
                  class={["account-pair", is_nil(row.depot) && "account-pair--lone"]}
                  id={row_id(row)}
                  data-role="account-row"
                >
                  <%= if row.depot do %>
                    <tr class="account-row--depot">
                      <td class="cell-name cell-name--depot">
                        <span class="account-name"><%= row.depot.name %></span>
                        <AccountNames.portfolio_tag tags={@portfolio_tags} kind={:depot} id={row.depot.id} />
                        <.account_lines
                          account={row.depot}
                          merged={Map.get(@merged_from.depot, row.depot.id, [])}
                        />
                      </td>
                      <td class="cell-currency cell-currency--empty"></td>
                      <td class="cell-role cell-role--empty"></td>
                      <td class="cell-balance cell-balance--empty"></td>
                      <%= if merged?(row, @split_pairs) do %>
                        <td class="cell-buckets cell-buckets--pair" rowspan="2">
                          <.bucket_chips
                            owner="pair"
                            owner_id={row.depot.id}
                            assigned={row.depot_buckets}
                            all_buckets={@buckets}
                            picker_open={@picker == {"pair", row.depot.id}}
                            overflow_open={MapSet.member?(@overflow_open, {"pair", row.depot.id})}
                            error={chip_error(@bucket_error, "pair", row.depot.id)}
                            scope_line={scope_line(:pair)}
                            picker_caption={gettext("Tags apply to depot & cash")}
                          />
                        </td>
                      <% else %>
                        <td class="cell-buckets">
                          <.bucket_chips
                            owner="depot"
                            owner_id={row.depot.id}
                            assigned={row.depot_buckets}
                            all_buckets={@buckets}
                            picker_open={@picker == {"depot", row.depot.id}}
                            overflow_open={MapSet.member?(@overflow_open, {"depot", row.depot.id})}
                            error={chip_error(@bucket_error, "depot", row.depot.id)}
                            scope_line={scope_line(:depot)}
                          />
                        </td>
                      <% end %>
                      <td class="row-actions">
                        <AppShell.row_kebab
                          id={"account-kebab-#{row.depot.id}"}
                          row={row.depot.name}
                          open={menu_open?(@account_menu, "depot", row.depot.id)}
                          phx-click="open_account_menu"
                          phx-value-kind="depot"
                          phx-value-id={row.depot.id}
                        />
                      </td>
                    </tr>
                    <%= cond do %>
                      <% row.cash && row.cash_controls? -> %>
                        <tr class="account-row--cash">
                          <td class="cell-name cell-name--cash">
                            <span class="account-cash-name"><%= row.cash.name %></span>
                            <AccountNames.portfolio_tag tags={@portfolio_tags} kind={:cash} id={row.cash.id} />
                            <.account_lines
                              account={row.cash}
                              merged={Map.get(@merged_from.cash, row.cash.id, [])}
                            />
                          </td>
                          <td class="cell-currency"><%= row.cash.currency_code %></td>
                          <td class="cell-role"><.liquidity_role_field cash={row.cash} /></td>
                          <td class="cell-balance">
                            <.cash_balance_cell
                              cash={row.cash}
                              balances={@cash_balances_by_id}
                              dates={@cash_balance_dates}
                              with_action
                            />
                          </td>
                          <td :if={not merged?(row, @split_pairs)} class="cell-buckets">
                            <.bucket_chips
                              owner="cash"
                              owner_id={row.cash.id}
                              assigned={row.cash_buckets}
                              all_buckets={@buckets}
                              picker_open={@picker == {"cash", row.cash.id}}
                              overflow_open={MapSet.member?(@overflow_open, {"cash", row.cash.id})}
                              error={chip_error(@bucket_error, "cash", row.cash.id)}
                              scope_line={scope_line(:cash)}
                            />
                          </td>
                          <td class="row-actions">
                            <.cash_kebab cash={row.cash} menu={@account_menu} />
                          </td>
                        </tr>
                      <% row.cash -> %>
                        <tr class="account-row--cash account-row--shared">
                          <td class="cell-name cell-name--cash">
                            <span class="account-cash-name"><%= row.cash.name %></span>
                            <AccountNames.portfolio_tag tags={@portfolio_tags} kind={:cash} id={row.cash.id} />
                            <span class="account-sub"><%= gettext("shared — managed above") %></span>
                          </td>
                          <td class="cell-currency"><%= row.cash.currency_code %></td>
                          <td class="cell-role"></td>
                          <td class="cell-balance"></td>
                          <td class="cell-buckets"></td>
                          <td class="row-actions"></td>
                        </tr>
                      <% true -> %>
                        <tr class="account-row--cash account-row--placeholder">
                          <td class="cell-name cell-name--cash">
                            <span class="account-sub account-sub--placeholder">
                              <%= gettext("No cash account linked") %>
                            </span>
                          </td>
                          <td class="cell-currency"></td>
                          <td class="cell-role"></td>
                          <td class="cell-balance"></td>
                          <td class="cell-buckets"></td>
                          <td class="row-actions"></td>
                        </tr>
                    <% end %>
                  <% else %>
                    <tr class="account-row--cash account-row--lone-cash">
                      <td class="cell-name cell-name--lone">
                        <span class="account-name"><%= row.cash.name %></span>
                        <AccountNames.portfolio_tag tags={@portfolio_tags} kind={:cash} id={row.cash.id} />
                        <span class="account-microtag"><%= gettext("Cash account") %></span>
                        <.account_lines
                          account={row.cash}
                          merged={Map.get(@merged_from.cash, row.cash.id, [])}
                        />
                      </td>
                      <td class="cell-currency"><%= row.cash.currency_code %></td>
                      <td class="cell-role"><.liquidity_role_field cash={row.cash} /></td>
                      <td class="cell-balance">
                        <.cash_balance_cell
                          cash={row.cash}
                          balances={@cash_balances_by_id}
                          dates={@cash_balance_dates}
                          with_action
                        />
                      </td>
                      <td class="cell-buckets">
                        <.bucket_chips
                          owner="cash"
                          owner_id={row.cash.id}
                          assigned={row.cash_buckets}
                          all_buckets={@buckets}
                          picker_open={@picker == {"cash", row.cash.id}}
                          overflow_open={MapSet.member?(@overflow_open, {"cash", row.cash.id})}
                          error={chip_error(@bucket_error, "cash", row.cash.id)}
                          scope_line={scope_line(:cash)}
                        />
                      </td>
                      <td class="row-actions">
                        <.cash_kebab cash={row.cash} menu={@account_menu} />
                      </td>
                    </tr>
                  <% end %>
                </tbody>
              </table>
            </div>

            <.account_menu :if={@account_menu} menu={@account_menu} split_pairs={@split_pairs} rows={@rows} />
          <% end %>
        </section>

        <%!-- ADR-0050 §12 (Sprint 17 V1, pick G2-A): every merge, newest
             first, read-only — after the accounts it changed, before the
             compatibility records that stay the page's last block. --%>
        <MergeRecords.section
          records={@merge_records.records}
          more?={@merge_records.more?}
          focus={@merge_focus}
        />

        <%!-- ADR-0024 modification 1: every portfolio record — however it was
             created (UI, API/MCP, import, seed) — stays visible in this
             minimal read-only list, so no writable resource is invisible.
             Deliberately collapsed and without any create/edit control: the
             records are internal compatibility bindings, not a grouping. --%>
        <details :if={@portfolio_records != []} id="portfolio-admin" class="workspace-section">
          <%!-- #1011: the spec'd quiet summary with the defined chevron
               (UX-DR19), never the browser's triangle. --%>
          <summary class="disclosure-summary">
            <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
            <%= gettext("Portfolio records (compatibility)") %>
          </summary>
          <p class="hint">
            <%= gettext(
              "Internal compatibility records kept for the deprecated API surface. Grouping happens through buckets and views."
            ) %>
          </p>
          <div class="data-table-wrapper">
            <table class="data-table" data-role="portfolio-admin-table">
              <thead>
                <tr>
                  <th><%= gettext("Name") %></th>
                  <th><%= gettext("Base currency") %></th>
                  <th><%= gettext("Created") %></th>
                  <th><%= gettext("Source") %></th>
                  <th class="num"><%= gettext("Depots") %></th>
                  <th class="num"><%= gettext("Cash accounts") %></th>
                </tr>
              </thead>
              <tbody>
                <tr :for={record <- @portfolio_records}>
                  <td><%= record.name %></td>
                  <td><%= record.base_currency_code %></td>
                  <td><%= record.inserted_at |> NaiveDateTime.to_date() |> Format.date() %></td>
                  <td><%= source_label(record.source) %></td>
                  <td class="num"><%= record.depot_count %></td>
                  <td class="num"><%= record.cash_account_count %></td>
                </tr>
              </tbody>
            </table>
          </div>
        </details>

        <%= if @account_dialog? do %>
          <.live_component
            module={AccountFormDialog}
            id="account-form-dialog"
            buckets={@buckets}
            cash_accounts={@cash_accounts}
          />
        <% end %>

        <%!-- ADR-0050 (L5a, G1-A): one dialog per action of the row menu. --%>
        <.live_component
          :if={@rename}
          module={RenameDialog}
          id="rename-dialog"
          kind={elem(@rename, 0)}
          account_id={elem(@rename, 1)}
        />
        <.live_component
          :if={@merge}
          module={MergeDialog}
          id="merge-dialog"
          kind={elem(@merge, 0)}
          source_id={elem(@merge, 1)}
        />
        <.delete_blocked_dialog :if={@delete_blocked} blocked={@delete_blocked} />

        <%!-- Set-balance dialog (#670, UX-DR3/UX-DR11): the account is
             pre-chosen by the row that opened it — never re-picked in the
             form. Native dialog per UX-DR9 (issue 646). --%>
        <%= if @balance_dialog do %>
          <dialog
            id="balance-dialog"
            class="modal"
            phx-hook="ModalDialog"
            data-close-event="close_balance_dialog"
            aria-labelledby="balance-dialog-title"
          >
            <header class="modal-head">
              <h2 id="balance-dialog-title">
                <%= StoredText.isolate(
                  gettext("Set balance — %{name}", name: StoredText.slot(:name)),
                  name: @balance_dialog.name
                ) %>
              </h2>
              <button
                type="button"
                class="icon-button"
                aria-label={gettext("Close")}
                phx-click="close_balance_dialog"
              >
                <AppShell.icon name={:x} />
              </button>
            </header>
            <div class="modal-body">
              <form phx-submit="set_balance" class="balance-dialog-form">
                <p
                  :if={@balance_error}
                  id="balance-error"
                  class="field-error"
                  data-role="balance-error"
                  role="alert"
                >
                  <%= @balance_error %>
                </p>
                <label>
                  <span><%= gettext("Date") %></span>
                  <input
                    type="text"
                    placeholder="YYYY-MM-DD"
                    pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
                    maxlength="10"
                    name="balance[date]"
                    value={Date.to_iso8601(Clock.today())}
                    aria-invalid={"date" in @balance_invalid && "true"}
                    aria-describedby={"date" in @balance_invalid && "balance-error"}
                  />
                </label>
                <label>
                  <span>
                    <%= gettext("Balance") %> (<%= @balance_dialog.currency_code %>)
                  </span>
                  <input
                    name="balance[amount]"
                    inputmode="decimal"
                    class="num"
                    required
                    placeholder={balance_example(@privacy_mode)}
                    aria-invalid={"amount" in @balance_invalid && "true"}
                    aria-describedby={"amount" in @balance_invalid && "balance-error"}
                  />
                </label>
                <p class="hint">
                  <%= gettext("State the balance the bank shows; only later bookings adjust it.") %>
                </p>
                <div class="modal-actions">
                  <button type="submit" class="button-primary" phx-disable-with={gettext("Saving…")}>
                    <%= gettext("Set balance") %>
                  </button>
                </div>
              </form>
            </div>
          </dialog>
        <% end %>
      </div>
    </AppShell.shell>
    """
  end

  # -- components --------------------------------------------------------------

  # The balance read surface per cash-account row (#670): the derived balance
  # with its last booking's date (the newest cash-affecting one), an em dash before
  # any booking, plus the set-balance trigger on rows that carry controls.
  attr(:cash, CashAccount, required: true)
  attr(:balances, :map, required: true)
  attr(:dates, :map, required: true)
  attr(:with_action, :boolean, default: false)

  defp cash_balance_cell(assigns) do
    ~H"""
    <span id={"cash-balance-#{@cash.id}"} class="cash-balance">
      <%= case Map.get(@balances, @cash.id) do %>
        <% nil -> %>
          <span class="cash-balance__empty">—</span>
        <% balance -> %>
          <span class="cash-balance__amount num">
            <%= Format.money(balance) %> <%= @cash.currency_code %>
          </span>
          <%!-- #1085 (pick J7.2 = A, board 07): the date is the newest
               booking that moved the balance, and the words say so: "as of"
               read as a stale balance when it is today's. A msgid of its
               own; "as of %{date}" stays at its three real as-of sites. --%>
          <span :if={@dates[@cash.id]} class="cash-balance__asof">
            <%= gettext("last booking %{date}", date: Format.date(@dates[@cash.id])) %>
          </span>
      <% end %>
    </span>
    <button
      :if={@with_action}
      type="button"
      id={"set-balance-#{@cash.id}"}
      class="cash-balance__action"
      phx-click="open_balance_dialog"
      phx-value-id={@cash.id}
    >
      <%= gettext("Set balance") %>
    </button>
    """
  end

  # ADR-0050 §4, §12 (board 01, board 13 G13.1-A): under the name, readable
  # without a click, what the account was merged from and the names an
  # import still books here. A merged source's name is said once, on its own
  # line; the former-name line names the newest other former name and counts
  # the rest.
  attr(:account, :map, required: true)
  attr(:merged, :list, default: [])

  defp account_lines(assigns) do
    sources = Enum.map(assigns.merged, & &1.source_name)
    former = Enum.reject(assigns.account.former_names, &(&1 in sources))
    newest = List.last(assigns.merged)
    assigns = assign(assigns, former: former, newest: newest)

    ~H"""
    <span :if={@newest} class="account-sub account-sub--merged" data-role="account-merged-from">
      <.merged_line newest={@newest} more={length(@merged) - 1} />
    </span>
    <span :if={@former != []} class="account-sub account-sub--former" data-role="account-former">
      <%= gettext("former: %{name}", name: List.last(@former)) %><%= more(length(@former) - 1) %>
    </span>
    """
  end

  attr(:newest, :map, required: true)
  attr(:more, :integer, required: true)

  # One line of text with the date as its link; written on one template line
  # so no template whitespace lands between the words.
  defp merged_line(assigns) do
    assigns = assign(assigns, :segments, merged_segments())

    ~H"""
    <%= for segment <- @segments do %><%= if segment == :date do %><.link patch={"/portfolios?merge=#{@newest.merge_record_id}#merge-records"} data-role="account-merged-link" class="merge-date-link"><%= Format.date(@newest.merged_on) %></.link><% else %><%= if segment == :name, do: @newest.source_name, else: segment %><% end %><% end %><%= more(@more) %>
    """
  end

  # G2-A ⑤ (replacing G13.1's "the line links nothing"): the date of the
  # newest merge links its record in the list below. The translated line is
  # split around its placeholders before the stored name is put in, so the
  # name never takes part in the split (the policy-rule references' rule).
  @marker "\u0000"

  defp merged_segments do
    "merged from %{name} · %{date}"
    |> gettext(name: @marker <> "name" <> @marker, date: @marker <> "date" <> @marker)
    |> then(&Regex.split(~r/\x{0}(name|date)\x{0}/u, &1, include_captures: true, trim: true))
    |> Enum.map(fn
      @marker <> "name" <> @marker -> :name
      @marker <> "date" <> @marker -> :date
      text -> text
    end)
  end

  defp more(0), do: ""
  defp more(count), do: " +#{count}"

  attr(:cash, CashAccount, required: true)
  attr(:menu, :any, required: true)

  defp cash_kebab(assigns) do
    ~H"""
    <AppShell.row_kebab
      id={"cash-kebab-#{@cash.id}"}
      row={@cash.name}
      open={menu_open?(@menu, "cash", @cash.id)}
      phx-click="open_account_menu"
      phx-value-kind="cash"
      phx-value-id={@cash.id}
    />
    """
  end

  # The row menu (G1-A): ordered by consequence — Rename, Tag separately (the
  # depot row of a pair tagged together only), Merge into…, then Delete last
  # in the danger colour. A delete of an account something still references
  # opens its refusal directly; a free one asks once (board 01).
  attr(:menu, :map, required: true)
  attr(:split_pairs, :any, required: true)
  attr(:rows, :list, required: true)

  defp account_menu(assigns) do
    %{kind: kind, account: account} = assigns.menu
    row = Enum.find(assigns.rows, &(&1.depot && &1.depot.id == account.id))

    assigns =
      assign(assigns,
        kind: kind,
        account: account,
        split?: kind == "depot" and row != nil and merged?(row, assigns.split_pairs)
      )

    ~H"""
    <AppShell.row_menu
      id={menu_dom_id(@kind, @account.id)}
      trigger={kebab_dom_id(@kind, @account.id)}
      label={gettext("Actions for %{row}", row: @account.name)}
      caption_name={@account.name}
      caption_kind={kind_label(@kind)}
    >
      <button
        type="button"
        class="row-context-menu__item"
        role="menuitem"
        data-role="menu-rename"
        phx-click="row_rename"
        phx-value-kind={@kind}
        phx-value-id={@account.id}
      >
        <AppShell.icon name={:edit} />
        <span><%= gettext("Rename") %></span>
      </button>
      <button
        :if={@split?}
        type="button"
        id={"split-pair-#{@account.id}"}
        class="row-context-menu__item"
        role="menuitem"
        data-role="split-pair"
        phx-click="split_pair"
        phx-value-id={@account.id}
      >
        <AppShell.icon name={:layers} />
        <span><%= gettext("Tag separately") %></span>
      </button>
      <button
        type="button"
        class="row-context-menu__item"
        role="menuitem"
        data-role="menu-merge"
        phx-click="row_merge"
        phx-value-kind={@kind}
        phx-value-id={@account.id}
      >
        <AppShell.icon name={:merge} />
        <span><%= gettext("Merge into…") %></span>
      </button>
      <button
        type="button"
        class="row-context-menu__item row-context-menu__item--danger"
        role="menuitem"
        data-role="menu-delete"
        phx-click="row_delete"
        phx-value-kind={@kind}
        phx-value-id={@account.id}
        data-confirm={delete_confirmation(@kind, @account, @menu)}
      >
        <AppShell.icon name={:trash} />
        <span><%= gettext("Delete") %></span>
      </button>
    </AppShell.row_menu>
    """
  end

  # "Cannot delete" (board 01): the securities page's dialog with another way
  # out — the merge, whose first step opens for this account. It opens from
  # the row menu, which is gone when it closes, so the row's kebab takes the
  # focus back (#1340).
  attr(:blocked, :map, required: true)

  defp delete_blocked_dialog(assigns) do
    ~H"""
    <dialog
      id="delete-blocked-dialog"
      class="modal confirm-delete-blocked"
      phx-hook="ModalDialog"
      data-close-event="close_delete_blocked"
      data-focus-return={"#" <> kebab_dom_id(@blocked.kind, @blocked.account.id)}
      aria-labelledby="delete-blocked-title"
    >
      <header class="modal-head">
        <h2 id="delete-blocked-title"><%= gettext("Cannot delete") %></h2>
        <button
          type="button"
          class="icon-button"
          aria-label={gettext("Close")}
          phx-click="close_delete_blocked"
        >
          <AppShell.icon name={:x} />
        </button>
      </header>
      <div class="modal-body">
        <p><%= blocked_sentence(@blocked) %></p>
        <p class="muted"><%= blocked_remedy(@blocked.kind) %></p>
      </div>
      <div class="modal-footer">
        <button type="button" class="button-ghost" phx-click="close_delete_blocked">
          <%= gettext("Cancel") %>
        </button>
        <button type="button" class="button-primary" data-role="merge-instead" phx-click="merge_instead">
          <%= gettext("Merge into…") %>
        </button>
      </div>
    </dialog>
    """
  end

  attr(:term, :atom, required: true, values: [:liquidity_role, :buckets])
  attr(:phone, :boolean, default: false, doc: "the row copy, shown only in the card")
  attr(:class, :string, default: nil)
  attr(:rest, :global)

  # #1090 (board 08 ④): the ⓘ that defines a column's domain word — one
  # sentence, the method named (EXPERIENCE.md → Voice and Tone). On the head
  # where the table shows it; the `phone` copy rides in each row of the card,
  # where the head is hidden (#1145: wherever the table's wrapper is narrower
  # than 840 px), and is hidden beside the head.
  defp term_info(assigns) do
    ~H"""
    <details
      class={[
        "metric-tooltip metric-tooltip--inline",
        @phone && "accounts-term-info--phone",
        @class
      ]}
      {@rest}
    >
      <summary aria-label={term_label(@term)}>ⓘ</summary>
      <p role="tooltip"><%= term_definition(@term) %></p>
    </details>
    """
  end

  defp term_label(:liquidity_role), do: gettext("About the liquidity role")
  defp term_label(:buckets), do: gettext("About buckets")

  defp term_definition(:liquidity_role),
    do:
      gettext(
        "Liquidity role — how a cash account counts: free cash enters the cash quote; reserve and credit line do not."
      )

  defp term_definition(:buckets),
    do:
      gettext(
        "Buckets — tags on depots and cash accounts. A view picks buckets and narrows every figure to their accounts; an account can carry several."
      )

  attr(:cash, CashAccount, required: true)

  defp liquidity_role_field(assigns) do
    ~H"""
    <form
      id={"liquidity-role-form-#{@cash.id}"}
      class="liquidity-role-field"
      phx-change="set_liquidity_role"
    >
      <input type="hidden" name="account_id" value={@cash.id} />
      <%!-- #806 (variant A): the column is headed "Liquidity role", so beside
           the head the label is for assistive technology only. #1085 (rule ⑦):
           in the card (the table's wrapper under 840 px, #1145) the head is
           hidden too, so there the label shows beside the select, with the
           role's ⓘ beside it (`.liquidity-role-field__label`). --%>
      <label class="liquidity-role-field__label" for={"liquidity-role-#{@cash.id}"}>
        <%= gettext("Liquidity role") %>
      </label>
      <.term_info term={:liquidity_role} phone data-role="liquidity-role-info" />
      <select id={"liquidity-role-#{@cash.id}"} name="liquidity_role">
        <option value="free_cash" selected={@cash.liquidity_role == "free_cash"}>
          <%= gettext("Free cash") %>
        </option>
        <option value="credit_line" selected={@cash.liquidity_role == "credit_line"}>
          <%= gettext("Credit line") %>
        </option>
        <option value="reserve" selected={@cash.liquidity_role == "reserve"}>
          <%= gettext("Reserve") %>
        </option>
      </select>
    </form>
    """
  end

  attr(:owner, :string, required: true, doc: ~s(the assignment side: "depot", "cash", or "pair"))
  attr(:owner_id, :integer, required: true)
  attr(:assigned, :list, required: true, doc: "the bucket structs assigned to this owner")
  attr(:all_buckets, :list, required: true)
  attr(:picker_open, :boolean, required: true)
  attr(:overflow_open, :boolean, default: false, doc: "the +N overflow is expanded in place")
  attr(:error, :string, default: nil)
  attr(:scope_line, :string, required: true, doc: "what this set applies to, as a sub-line")
  attr(:picker_caption, :string, default: nil)

  defp bucket_chips(assigns) do
    available =
      Enum.reject(assigns.all_buckets, fn bucket ->
        Enum.any?(assigns.assigned, &(&1.id == bucket.id))
      end)

    {_visible, overflow} =
      if length(assigns.assigned) > @max_visible_chips do
        Enum.split(assigns.assigned, @max_visible_chips)
      else
        {assigns.assigned, []}
      end

    # Expanded in place (issue 842): every assigned chip is ALWAYS in the DOM
    # and the overflow ones carry `hidden` while collapsed. Inserting them on
    # expand moved the focused toggle, and a moved node loses focus — the
    # closing act found keyboard focus dropped to <body> on Enter.
    assigns =
      assign(assigns,
        available: available,
        overflow: overflow,
        hidden_ids:
          if(assigns.overflow_open, do: MapSet.new(), else: MapSet.new(overflow, & &1.id))
      )

    ~H"""
    <div class="bucket-chip-group" id={"#{@owner}-buckets-#{@owner_id}"} data-role="bucket-chips">
      <%!-- #1162 (pick N16 = A, board ux-design-2026-10-09/05-accounts):
           the card hides the head, so it names the cell itself — the head's
           word with the Buckets ⓘ beside it, as rule ⑦ names the role
           select. Shown only in the card (`.bucket-chip-group__label`). A
           <div>, not a <span>: it holds the ⓘ, a <details>, which phrasing
           content cannot hold. --%>
      <div class="bucket-chip-group__label" data-role="bucket-label">
        <%= gettext("Buckets") %><.term_info term={:buckets} phone data-role="buckets-info" />
      </div>
      <span :if={@assigned == []} class="bucket-chip-group__empty" data-role="bucket-empty">
        <%= gettext("No bucket") %>
      </span>
      <.chip
        :for={bucket <- @assigned}
        bucket={bucket}
        owner={@owner}
        owner_id={@owner_id}
        hidden={MapSet.member?(@hidden_ids, bucket.id)}
      />
      <%!-- #842 (pick E2-A): the overflow is a disclosure that expands the
           cell in place. Its label says what a press does, so no title
           carries the hidden names. --%>
      <button
        :if={@overflow != []}
        type="button"
        id={"bucket-overflow-#{@owner}-#{@owner_id}"}
        class="bucket-chip bucket-chip--overflow"
        data-role="bucket-overflow"
        phx-click="toggle_bucket_overflow"
        phx-value-owner={@owner}
        phx-value-id={@owner_id}
        aria-expanded={to_string(@overflow_open)}
      ><%= if @overflow_open do %><%= gettext("Show fewer") %><span
            class="bucket-chip--overflow__caret"
            aria-hidden="true"
          >▲</span><% else %><%= ngettext("+%{count} more", "+%{count} more", length(@overflow)) %><% end %></button>
      <button
        type="button"
        class="bucket-chip-add"
        data-role="bucket-add"
        phx-click={if @picker_open, do: "close_bucket_picker", else: "open_bucket_picker"}
        phx-value-owner={@owner}
        phx-value-id={@owner_id}
        aria-expanded={to_string(@picker_open)}
        aria-label={gettext("Add bucket")}
        title={gettext("Add bucket")}
      >+</button>
      <%!-- #806 (variant A): the scope is READABLE without interacting —
           which set this is and what it covers — instead of being a micro-
           label whose meaning lived in a title attribute. --%>
      <%!-- The scope line keeps its sentence only: the Buckets ⓘ it carried
           since #1090 opens the cell with its word (#1162). --%>
      <div class="bucket-chip-group__scope" data-role="bucket-scope"><%= @scope_line %></div>
      <p :if={@error} class="bucket-inline-error" data-role="bucket-error" role="alert">
        <%= @error %>
      </p>
      <div
        :if={@picker_open}
        id={"bucket-picker-#{@owner}-#{@owner_id}"}
        class="bucket-picker"
        data-role="bucket-picker"
      >
        <p :if={@picker_caption} class="bucket-picker__caption"><%= @picker_caption %></p>
        <%!-- The row truncates at four chips, so the picker carries the full
             assigned set — the overflowed chips stay removable here. --%>
        <div :if={@overflow != []} class="bucket-picker__assigned" data-role="bucket-picker-assigned">
          <.chip :for={bucket <- @assigned} bucket={bucket} owner={@owner} owner_id={@owner_id} />
        </div>
        <ul :if={@available != []} class="bucket-picker__options">
          <li :for={bucket <- @available}>
            <button
              type="button"
              class={["bucket-chip", bucket.dimension == "scope" && "bucket-chip--scope"]}
              style={chip_style(bucket)}
              title={bucket.name}
              phx-click="add_bucket"
              phx-value-owner={@owner}
              phx-value-id={@owner_id}
              phx-value-bucket={bucket.id}
            >
              <span class="bucket-chip__name"><%= bucket.name %></span>
            </button>
          </li>
        </ul>
        <form
          id={"bucket-create-form-#{@owner}-#{@owner_id}"}
          class="bucket-picker__create"
          phx-submit="create_and_add_bucket"
        >
          <input type="hidden" name="owner" value={@owner} />
          <input type="hidden" name="owner_id" value={@owner_id} />
          <input
            name="bucket_name"
            autocomplete="off"
            placeholder={gettext("New tag")}
            aria-label={gettext("New tag")}
          />
          <button type="submit" class="button"><%= gettext("Create tag") %></button>
        </form>
      </div>
    </div>
    """
  end

  attr(:bucket, :map, required: true)
  attr(:hidden, :boolean, default: false, doc: "an overflow chip while the cell is collapsed")
  attr(:owner, :string, required: true)
  attr(:owner_id, :integer, required: true)

  defp chip(assigns) do
    ~H"""
    <span
      hidden={@hidden}
      class={["bucket-chip", @bucket.dimension == "scope" && "bucket-chip--scope"]}
      style={chip_style(@bucket)}
      title={@bucket.name}
    >
      <span class="bucket-chip__name"><%= @bucket.name %></span>
      <button
        type="button"
        class="bucket-chip__remove"
        data-role="bucket-remove"
        phx-click="remove_bucket"
        phx-value-owner={@owner}
        phx-value-id={@owner_id}
        phx-value-bucket={@bucket.id}
        aria-label={gettext("Remove bucket %{name}", name: @bucket.name)}
        title={gettext("Remove bucket %{name}", name: @bucket.name)}
      >×</button>
    </span>
    """
  end

  # -- events -------------------------------------------------------------------

  @impl true
  def handle_event("open_balance_dialog", %{"id" => id}, socket) do
    with {:ok, parsed} <- LiveParam.fetch_id(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(parsed) do
      {:noreply, assign(socket, balance_dialog: account, balance_error: nil, balance_invalid: [])}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("close_balance_dialog", _params, socket) do
    {:noreply, assign(socket, balance_dialog: nil, balance_error: nil, balance_invalid: [])}
  end

  def handle_event("set_balance", %{"balance" => params}, socket) do
    case socket.assigns.balance_dialog do
      %CashAccount{} = account ->
        # #869: the balance is read by the one decimal-input rule, from a payload
        # read through the one reader of client input (E25 S4).
        with {:ok, read} <- DecimalInput.cast(LiveParam.map(params), ["amount"]),
             {:ok, _tx} <- Ledger.set_cash_balance(Actor.owner_ui(), account, read) do
          # Quiet feedback: the row's balance updating in place is the
          # confirmation — no toast, no success banner (#566 direction).
          {:noreply,
           socket
           |> assign(balance_dialog: nil, balance_error: nil, balance_invalid: [])
           |> load_state()}
        else
          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply,
             assign(socket,
               balance_error: balance_refusal(changeset),
               balance_invalid: balance_invalid(changeset)
             )}

          {:error, %{"amount" => message}} ->
            {:noreply,
             assign(socket,
               balance_error: "#{gettext("Balance")} #{message}",
               balance_invalid: ["amount"]
             )}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("open_account_dialog", _params, socket) do
    {:noreply, assign(socket, :account_dialog?, true)}
  end

  def handle_event(
        "set_liquidity_role",
        %{"account_id" => id, "liquidity_role" => role},
        socket
      ) do
    with {:ok, account_id} <- LiveParam.fetch_id(id),
         %CashAccount{} = account <- Portfolios.get_cash_account(account_id),
         {:ok, _updated} <-
           Portfolios.update_cash_account(Actor.owner_ui(), account, %{liquidity_role: role}) do
      {:noreply,
       socket
       |> success(gettext("Cash account updated"))
       |> load_state()}
    else
      _ -> {:noreply, failure(socket, gettext("Could not update cash account"))}
    end
  end

  def handle_event("open_bucket_picker", %{"owner" => owner, "id" => id}, socket)
      when owner in ["depot", "cash", "pair"] do
    case LiveParam.fetch_id(id) do
      {:ok, owner_id} ->
        {:noreply,
         socket
         |> assign(:picker, {owner, owner_id})
         |> assign(:bucket_error, nil)}

      :error ->
        {:noreply, socket}
    end
  end

  # Session-only split of a merged pair: from here on the depot and its cash
  # account carry their own chip groups (no write happens).
  # ADR-0050 (L5a, G1-A): every entity row's menu. What references the
  # account is read as the menu opens, so Delete's question follows what the
  # menu saw; it always asks (H17, Q6 A), and a referenced account's refusal
  # follows the question.
  def handle_event("open_account_menu", %{"kind" => kind, "id" => id}, socket) do
    case fetch_account(kind, id) do
      {:ok, account} ->
        refs = Delete.referenced_by(account)

        {:noreply,
         assign(socket, :account_menu, %{
           kind: kind,
           id: account.id,
           account: account,
           refs: refs,
           buckets?: owner_bucket_ids(owner_of(kind), account.id) != []
         })}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("close_row_menu", _params, socket) do
    {:noreply, assign(socket, :account_menu, nil)}
  end

  def handle_event("row_rename", %{"kind" => kind, "id" => id}, socket) do
    case fetch_account(kind, id) do
      {:ok, account} ->
        {:noreply, socket |> close_lifecycle() |> assign(:rename, {kind, account.id})}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("row_merge", %{"kind" => kind, "id" => id}, socket) do
    case fetch_account(kind, id) do
      {:ok, account} ->
        {:noreply, socket |> close_lifecycle() |> assign(:merge, {kind, account.id})}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("row_delete", %{"kind" => kind, "id" => id}, socket) do
    case fetch_account(kind, id) do
      {:ok, account} -> {:noreply, socket |> close_lifecycle() |> delete_account(kind, account)}
      :error -> {:noreply, socket}
    end
  end

  def handle_event("close_delete_blocked", _params, socket) do
    {:noreply, assign(socket, :delete_blocked, nil)}
  end

  def handle_event(
        "merge_instead",
        _params,
        %{assigns: %{delete_blocked: %{} = blocked}} = socket
      ) do
    {:noreply, socket |> close_lifecycle() |> assign(:merge, {blocked.kind, blocked.account.id})}
  end

  def handle_event("dismiss_result", _params, socket) do
    {:noreply, assign(socket, :result, nil)}
  end

  def handle_event("split_pair", %{"id" => id}, socket) do
    case LiveParam.fetch_id(id) do
      {:ok, depot_id} ->
        {:noreply,
         socket
         |> assign(:split_pairs, MapSet.put(socket.assigns.split_pairs, depot_id))
         |> assign(:account_menu, nil)
         |> assign(:picker, nil)
         |> assign(:bucket_error, nil)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_bucket_overflow", %{"owner" => owner, "id" => id}, socket)
      when owner in ["depot", "cash", "pair"] do
    case LiveParam.fetch_id(id) do
      {:ok, owner_id} ->
        key = {owner, owner_id}
        open = socket.assigns.overflow_open

        open =
          if MapSet.member?(open, key), do: MapSet.delete(open, key), else: MapSet.put(open, key)

        {:noreply, assign(socket, :overflow_open, open)}

      :error ->
        {:noreply, socket}
    end
  end

  # A forged toggle (unknown owner, missing keys) changes nothing.
  def handle_event("toggle_bucket_overflow", _params, socket), do: {:noreply, socket}

  def handle_event("close_bucket_picker", _params, socket) do
    {:noreply, socket |> assign(:picker, nil) |> assign(:bucket_error, nil)}
  end

  def handle_event("add_bucket", %{"owner" => owner, "id" => id, "bucket" => bucket}, socket) do
    change_buckets(socket, owner, id, fn current ->
      case LiveParam.fetch_id(bucket) do
        {:ok, bucket_id} -> current ++ [bucket_id]
        :error -> current
      end
    end)
  end

  def handle_event("remove_bucket", %{"owner" => owner, "id" => id, "bucket" => bucket}, socket) do
    change_buckets(socket, owner, id, fn current ->
      case LiveParam.fetch_id(bucket) do
        {:ok, bucket_id} -> current -- [bucket_id]
        :error -> current
      end
    end)
  end

  def handle_event(
        "create_and_add_bucket",
        %{"owner" => owner, "owner_id" => id, "bucket_name" => name},
        socket
      )
      when is_binary(name) do
    case Buckets.ensure_tag_bucket(Actor.owner_ui(), name) do
      {:ok, bucket} ->
        change_buckets(socket, owner, id, fn current -> current ++ [bucket.id] end)

      # A scope bucket's name is never reused as a free tag (fix round).
      {:error, :name_taken_by_scope_bucket} ->
        {:noreply,
         bucket_failure(
           socket,
           owner,
           id,
           gettext("That name belongs to a scope bucket — pick a different tag name.")
         )}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, bucket_failure(socket, owner, id, changeset_error(changeset))}
    end
  end

  # An event this page does not know, or a payload it cannot read, changes
  # nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:dialog, "account-form-dialog", :close}, socket) do
    {:noreply, assign(socket, :account_dialog?, false)}
  end

  def handle_info({:dialog, "rename-dialog", :close}, socket) do
    {:noreply, assign(socket, :rename, nil)}
  end

  # The row changing in place is the confirmation of a rename (board 01):
  # no banner.
  def handle_info({:dialog, "rename-dialog", :renamed}, socket) do
    {:noreply, socket |> assign(:rename, nil) |> load_state()}
  end

  # A former name removed: the dialog stays open, the row follows.
  def handle_info({:dialog, "rename-dialog", :changed}, socket) do
    {:noreply, load_state(socket)}
  end

  def handle_info({:dialog, "merge-dialog", :close}, socket) do
    {:noreply, assign(socket, :merge, nil)}
  end

  # Board 02: confirming closes the dialog and reports the result inline
  # above the table, until the next action or its dismiss.
  def handle_info({:dialog, "merge-dialog", {:merged, message}}, socket) do
    {:noreply,
     socket
     |> assign(merge: nil, result: {:note, message})
     |> load_state()}
  end

  def handle_info({:dialog, "account-form-dialog", {:created, message}}, socket) do
    {:noreply,
     socket
     |> assign(:account_dialog?, false)
     |> success(message)
     |> load_state()}
  end

  # -- lifecycle (ADR-0050, L5a) ---------------------------------------------------

  defp fetch_account(kind, id) when kind in ["cash", "depot"] do
    with {:ok, parsed} <- LiveParam.fetch_id(id) do
      fetch_owner(owner_of(kind), parsed)
    end
  end

  defp fetch_account(_kind, _id), do: :error

  defp owner_of("cash"), do: "cash"
  defp owner_of("depot"), do: "depot"

  # One lifecycle dialog at a time; the menu that opened it closes.
  defp close_lifecycle(socket),
    do: assign(socket, account_menu: nil, rename: nil, merge: nil, delete_blocked: nil)

  # ADR-0050 §11 through the hardened delete: an account something references
  # is never deleted — the refusal names what references it and offers the
  # merge instead; an unreferenced one goes, its bucket links first,
  # journaled, and the page says so (board 06).
  defp delete_account(socket, kind, account) do
    case Delete.referenced_by(account) do
      refs when map_size(refs) > 0 ->
        block_delete(socket, kind, account, refs)

      _free ->
        case delete(account) do
          {:ok, _deleted} -> socket |> assign(:result, deleted(account)) |> load_state()
          {:error, {:referenced, refs}} -> block_delete(socket, kind, account, refs)
          # A lost race (#954): the account changed under the delete and
          # nothing references it now; nothing was deleted, a retry decides.
          {:error, :raced} -> socket |> assign(:result, raced_delete(account)) |> load_state()
          {:error, _gone} -> load_state(socket)
        end
    end
  end

  # Board 06 (H17): a delete says so, as a rename or a merge does; the
  # stored name isolated in <bdi> (#968, pick H8.8).
  defp deleted(account) do
    {:note,
     StoredText.isolate(gettext("“%{name}” deleted.", name: StoredText.slot(:name)),
       name: account.name
     )}
  end

  # #968, pick H8.8: the stored name isolated in <bdi>.
  defp raced_delete(account) do
    {:problem,
     StoredText.isolate(
       gettext("%{name} changed while it was being deleted; nothing was deleted. Try again.",
         name: StoredText.slot(:name)
       ),
       name: account.name
     )}
  end

  defp delete(%CashAccount{} = account),
    do: Portfolios.delete_cash_account(Actor.owner_ui(), account)

  defp delete(%SecuritiesAccount{} = account),
    do: Portfolios.delete_securities_account(Actor.owner_ui(), account)

  defp block_delete(socket, kind, account, refs) do
    depots =
      case account do
        %CashAccount{id: id} ->
          for depot <- Portfolios.list_securities_accounts(),
              depot.cash_account_id == id,
              do: depot.name

        _depot ->
          []
      end

    assign(socket, :delete_blocked, %{kind: kind, account: account, refs: refs, depots: depots})
  end

  defp menu_open?(%{kind: kind, id: id}, kind, id), do: true
  defp menu_open?(_menu, _kind, _id), do: false

  defp menu_dom_id("depot", id), do: "account-row-menu-#{id}"
  defp menu_dom_id("cash", id), do: "cash-row-menu-#{id}"

  defp kebab_dom_id("depot", id), do: "account-kebab-#{id}"
  defp kebab_dom_id("cash", id), do: "cash-kebab-#{id}"

  defp kind_label("depot"), do: gettext("Depot")
  defp kind_label("cash"), do: gettext("Cash account")

  # H17 (Q6 A): Delete always asks. A menu that saw references cannot know
  # they are still there, so its question claims nothing about them and
  # says what happens if they are: the refusal follows, nothing changes.
  defp delete_confirmation("cash", account, %{refs: refs}) when map_size(refs) > 0 do
    gettext(
      "Delete “%{name}”? If the account still has bookings or a linked depot, the deletion is refused and nothing changes.",
      name: account.name
    )
  end

  defp delete_confirmation("depot", account, %{refs: refs}) when map_size(refs) > 0 do
    gettext(
      "Delete “%{name}”? If the depot still has bookings, the deletion is refused and nothing changes.",
      name: account.name
    )
  end

  defp delete_confirmation(kind, account, %{buckets?: buckets?}),
    do: delete_confirmation(kind, account, buckets?)

  defp delete_confirmation("cash", account, buckets?) do
    gettext("Delete “%{name}”? The account has no bookings and no linked depot.",
      name: account.name
    ) <>
      buckets_removed(buckets?)
  end

  defp delete_confirmation("depot", account, buckets?) do
    gettext("Delete “%{name}”? The depot has no bookings.", name: account.name) <>
      buckets_removed(buckets?)
  end

  defp buckets_removed(true), do: " " <> gettext("Its bucket assignments are removed with it.")
  defp buckets_removed(false), do: ""

  defp blocked_sentence(%{account: account, refs: refs, depots: depots}) do
    parts =
      [
        refs["transactions"] &&
          ngettext("%{count} booking", "%{count} bookings", refs["transactions"]),
        depots != [] &&
          ngettext(
            "%{count} linked depot (%{names})",
            "%{count} linked depots (%{names})",
            length(depots),
            names: Enum.join(depots, ", ")
          )
      ]
      |> Enum.filter(& &1)

    references =
      case parts do
        [one] -> one
        [first, second] -> gettext("%{first} and %{second}", first: first, second: second)
        [] -> gettext("references")
      end

    gettext("“%{name}” still has %{references} — merge it first.",
      name: account.name,
      references: references
    )
  end

  defp blocked_remedy("cash") do
    gettext(
      "A merge moves the bookings and the depot into an account of the same currency, liquidity role and buckets; the name stays there as a former name."
    )
  end

  defp blocked_remedy("depot") do
    gettext(
      "A merge moves the bookings into a depot with the same default buckets; the name stays there as a former name."
    )
  end

  # -- bucket writes -------------------------------------------------------------

  # Every chip edit is a full-set replacement through the journaled Buckets
  # context, derived from the currently persisted set (never from the DOM).
  #
  # A merged pair edit (owner "pair") resolves the depot's linked cash account
  # and applies the same target set to both, depot first. When the second
  # write fails the sets have diverged, so the reload auto-splits the band and
  # the error keys on the cash group that the split reveals.
  defp change_buckets(socket, "pair", id, fun) do
    with {:ok, depot_id} <- LiveParam.fetch_id(id),
         {:ok, %SecuritiesAccount{} = depot} <- fetch_owner("depot", depot_id),
         {:ok, %CashAccount{} = cash} <- paired_cash(depot) do
      current = Buckets.depot_default_bucket_ids(depot_id)
      target = Enum.uniq(fun.(current))

      case Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, target) do
        :ok ->
          write_pair_cash_side(socket, cash, target)

        {:error, reason} ->
          {:noreply, bucket_failure(socket, "pair", depot_id, bucket_write_error(reason))}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  defp change_buckets(socket, owner, id, fun) when owner in ["depot", "cash"] do
    with {:ok, owner_id} <- LiveParam.fetch_id(id),
         {:ok, record} <- fetch_owner(owner, owner_id) do
      current = owner_bucket_ids(owner, owner_id)

      case write_owner_buckets(record, Enum.uniq(fun.(current))) do
        :ok ->
          {:noreply, socket |> assign(:bucket_error, nil) |> load_state()}

        {:error, reason} ->
          {:noreply, bucket_failure(socket, owner, owner_id, bucket_write_error(reason))}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  defp change_buckets(socket, _owner, _id, _fun), do: {:noreply, socket}

  defp write_pair_cash_side(socket, cash, target) do
    case Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, target) do
      :ok ->
        {:noreply, socket |> assign(:bucket_error, nil) |> load_state()}

      {:error, reason} ->
        # Depot write landed, cash write did not: reload so the diverged sets
        # render split, with the error on the now-visible cash group.
        {:noreply,
         socket
         |> bucket_failure("cash", cash.id, bucket_write_error(reason))
         |> load_state()}
    end
  end

  defp bucket_write_error(:exclusive_bucket_conflict) do
    gettext("Only one scope bucket per account — remove its current scope bucket first.")
  end

  # The account was deleted before the write took its lock (E25 S6, G10).
  defp bucket_write_error(:not_found) do
    gettext("That account no longer exists. Refresh and try again.")
  end

  defp bucket_write_error(_reason) do
    gettext("That bucket no longer exists. Refresh and try again.")
  end

  defp paired_cash(%SecuritiesAccount{cash_account_id: nil}), do: :error
  defp paired_cash(%SecuritiesAccount{cash_account_id: cash_id}), do: fetch_owner("cash", cash_id)

  defp fetch_owner("depot", id) do
    case Portfolios.get_securities_account(id) do
      %SecuritiesAccount{} = depot -> {:ok, depot}
      nil -> :error
    end
  end

  defp fetch_owner("cash", id) do
    case Portfolios.get_cash_account(id) do
      %CashAccount{} = cash -> {:ok, cash}
      nil -> :error
    end
  end

  defp owner_bucket_ids("depot", id), do: Buckets.depot_default_bucket_ids(id)
  defp owner_bucket_ids("cash", id), do: Buckets.cash_account_bucket_ids(id)

  defp write_owner_buckets(%SecuritiesAccount{} = depot, ids),
    do: Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, ids)

  defp write_owner_buckets(%CashAccount{} = cash, ids),
    do: Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, ids)

  defp bucket_failure(socket, owner, id, message) do
    case LiveParam.fetch_id(id) do
      {:ok, owner_id} -> assign(socket, :bucket_error, {owner, owner_id, message})
      :error -> socket
    end
  end

  # -- data loading ---------------------------------------------------------------

  defp load_state(socket) do
    buckets = Buckets.list_buckets()
    buckets_by_id = Map.new(buckets, &{&1.id, &1})
    cash_accounts = Portfolios.list_cash_accounts()
    depots = Portfolios.list_securities_accounts()
    rows = build_rows(cash_accounts, depots, buckets_by_id)
    depot_ids = for %{depot: %SecuritiesAccount{id: id}} <- rows, do: id

    socket
    # ADR-0050 §12 (Sprint 17 V1, G2-A): the merge records, each target
    # linked to its band on this page.
    |> assign(:merge_records, MergeRecords.load(places(rows)))
    |> assign(
      buckets: buckets,
      cash_accounts: cash_accounts,
      rows: rows,
      # #1333 (board 03 ⑤): a twin account's portfolio, beside its name.
      portfolio_tags:
        AccountNames.portfolio_tags(cash_accounts, depots, Portfolios.list_portfolios()),
      # Balance read surface per row (#670): derived balances plus the date
      # of the newest cash-affecting booking, in the account's own currency.
      cash_balances_by_id: Ledger.cash_balances(),
      cash_balance_dates: Ledger.cash_activity_dates(),
      portfolio_records: Portfolios.portfolio_admin_list(),
      # ADR-0050 §12 (board 13, G13.1-A): what each survivor was merged from.
      merged_from: %{
        cash: Lifecycle.merged_from(:cash_account, Enum.map(cash_accounts, & &1.id)),
        depot: Lifecycle.merged_from(:securities_account, depot_ids)
      }
    )
  end

  # Every live account the merge records can link: a depot to its band, a
  # cash account to the first band that carries its controls.
  defp places(rows) do
    Enum.reduce(rows, %{}, fn row, acc ->
      href = "#" <> row_id(row)

      acc
      |> put_place(row.depot && {:securities_account, row.depot.id}, row.depot, href)
      |> put_place(row.cash && {:cash_account, row.cash.id}, row.cash, href)
    end)
  end

  defp put_place(acc, nil, _account, _href), do: acc

  defp put_place(acc, key, account, href),
    do: Map.put_new(acc, key, %{name: account.name, href: href})

  # One band per depot, paired with its linked cash account; cash accounts no
  # depot links to get their own single-row band appended. Depot bands sort by
  # case-insensitive name (id as tiebreak), lone cash accounts likewise. A
  # cash account shared by several depots renders its controls (liquidity
  # role, chips) only on its first band, so no DOM id appears twice.
  defp build_rows(cash_accounts, depots, buckets_by_id) do
    depots = Enum.sort_by(depots, &{String.downcase(&1.name), &1.id})

    {depot_rows, claimed} =
      Enum.map_reduce(depots, MapSet.new(), fn depot, seen ->
        cash = depot.cash_account
        first_claim? = cash != nil and not MapSet.member?(seen, cash.id)

        row = %{
          depot: depot,
          cash: cash,
          cash_controls?: first_claim?,
          depot_buckets:
            bucket_structs(Buckets.depot_default_bucket_ids(depot.id), buckets_by_id),
          cash_buckets:
            if(first_claim?,
              do: bucket_structs(Buckets.cash_account_bucket_ids(cash.id), buckets_by_id),
              else: []
            )
        }

        {row, if(cash, do: MapSet.put(seen, cash.id), else: seen)}
      end)

    lone_rows =
      cash_accounts
      |> Enum.reject(&MapSet.member?(claimed, &1.id))
      |> Enum.sort_by(&{String.downcase(&1.name), &1.id})
      |> Enum.map(fn cash ->
        %{
          depot: nil,
          cash: cash,
          cash_controls?: true,
          depot_buckets: [],
          cash_buckets: bucket_structs(Buckets.cash_account_bucket_ids(cash.id), buckets_by_id)
        }
      end)

    depot_rows ++ lone_rows
  end

  # Scope chip first, then tags, alphabetical within each dimension.
  defp bucket_structs(bucket_ids, buckets_by_id) do
    bucket_ids
    |> Enum.map(&Map.get(buckets_by_id, &1))
    |> Enum.reject(&is_nil/1)
    |> Enum.sort_by(&{&1.dimension != "scope", &1.name})
  end

  # -- helpers ----------------------------------------------------------------------

  defp row_id(%{depot: nil, cash: cash}), do: "account-row-cash-#{cash.id}"
  defp row_id(%{depot: depot}), do: "account-row-depot-#{depot.id}"

  # A pair renders ONE merged chip group ("Both") exactly when the depot and
  # its own (first-claimed) cash account carry the same bucket set and the
  # user has not chosen to tag them separately this session. Diverged sets —
  # however they diverged — always render split, so "Both" never lies.
  # #806 (variant A): the scope of a chip set, as a sub-line that can be read
  # without interacting. Deliberately NOT the issue's "inherits from the
  # depot" wording for a cash account: in this model a cash account carries
  # its OWN bucket set and does not inherit one (ADR-0018 inheritance is
  # position -> depot), so writing "inherits" on a cash row would state
  # something the data does not say.
  defp scope_line(:pair), do: gettext("Applies to depot and cash account")
  defp scope_line(:depot), do: gettext("Applies to the depot")
  defp scope_line(:cash), do: gettext("Applies to the cash account")

  defp merged?(
         %{depot: %SecuritiesAccount{} = depot, cash: %CashAccount{}, cash_controls?: true} = row,
         split_pairs
       ) do
    not MapSet.member?(split_pairs, depot.id) and
      MapSet.equal?(bucket_id_set(row.depot_buckets), bucket_id_set(row.cash_buckets))
  end

  defp merged?(_row, _split_pairs), do: false

  defp bucket_id_set(buckets), do: MapSet.new(buckets, & &1.id)

  # The bucket color rides in as a CSS custom property; anything that is not a
  # hex color is dropped so no attacker-shaped string reaches the style attr.
  defp chip_style(%{color: color}) when is_binary(color) do
    if Regex.match?(@color_format, color), do: "--chip-color: #{color}"
  end

  defp chip_style(_bucket), do: nil

  defp chip_error({owner, owner_id, message}, owner, owner_id), do: message
  defp chip_error(_error, _owner, _owner_id), do: nil

  defp source_label(:ui), do: gettext("UI")
  defp source_label(:api), do: gettext("API")
  defp source_label(:import), do: gettext("Import")
  defp source_label(_seeded), do: gettext("Seeded")

  # #1064 (pick J7 = A, board 07): the page's one result slot — a success is
  # a note, a refusal a problem, in `accounts-result` beside the merge's and
  # the delete's (the page used to answer these in a second, two-class slot).
  defp success(socket, message), do: assign(socket, :result, {:note, message})
  defp failure(socket, message), do: assign(socket, :result, {:problem, message})

  defp changeset_error(changeset) do
    changeset.errors
    |> Enum.map(fn {field, {message, _opts}} -> "#{field} #{message}" end)
    |> Enum.join(", ")
  end

  # A refused balance in the dialog's own words: the snapshot is stored as a
  # booking whose `gross_amount` is the field the dialog labels "Balance".
  defp balance_refusal(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(&FieldLabel.translate_error/1)
    |> Enum.map_join("; ", fn {field, messages} ->
      "#{balance_label(field)} #{Enum.join(messages, ", ")}"
    end)
  end

  defp balance_label(:gross_amount), do: gettext("Balance")
  defp balance_label(field), do: FieldLabel.label(field)

  # The balance dialog's fields a refused balance names (#869 review round,
  # UX-DR13): the one error paragraph is tied to each of them.
  defp balance_invalid(changeset) do
    for {field, _error} <- changeset.errors,
        name = balance_field(field),
        uniq: true,
        do: name
  end

  defp balance_field(:date), do: "date"
  defp balance_field(:gross_amount), do: "amount"
  defp balance_field(_field), do: nil

  # The balance field's example, "4250,00": in the privacy mode none, since
  # an example amount beside a hidden balance reads as that balance (the
  # privacy lens of the closing act).
  defp balance_example(true), do: nil
  defp balance_example(_off), do: DecimalInput.value(Decimal.new("4250.00"))
end
