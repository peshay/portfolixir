defmodule PortfolixirWeb.Portfolio.ContributionTable do
  @moduledoc """
  The contribution table on Wealth → Holdings → Performance (FR-41,
  ADR-0051 §12; board `mockups/fr41-2026-09-25/01-contribution-surface`,
  pick A): which position made how much of the period's money result.

  It sits directly under the performance chart, inside the section, and
  reads the section's period and the page's view, so its sum row is the
  money figure of the section's badge ("+x EUR in the period"). The figures
  are `Portfolixir.Portfolios.Performance.Contribution`'s, the same the
  contribution read answers, so both users read one table.

  The anatomy (DESIGN.md → Amendment 2026-10-03 → the contribution table):

    * a head — the `h3` and a muted scope line: period · view · order, the
      order left out where the empty state lists nothing;
    * one row per position, largest contribution first: start value, flows
      (signed, uncoloured: a direction, not a gain), income, costs, end value
      and the contribution, signed in its sign colour with the drift bar's
      anatomy under it — decorative and `aria-hidden`, scaled so the largest
      absolute contribution fills 45 % of the track (UX-DR7). A row not held
      at both ends says so under its name; a row that counted zero on some
      days carries a marker in words (UX-DR25); a name another position
      also carries is followed by what tells it apart, the ISIN else the
      number (`SecurityNames`, issue 1057, pick J6.2 A);
    * more than ten positions: the ten largest by absolute amount, in the
      table's order, and a "Show all N" control; the sum always covers every
      position;
    * the remainder under its own head — interest, standalone fees and
      taxes, the currency effect on cash — each from its own bookings, never
      a plug (ADR-0051 §3), and, where value entered or left the total for
      want of an exchange rate, that value (#1690);
    * the sum row: every column summed over all positions; in the
      contribution column the period's result itself, which the positions
      and the remainder lines add up to (I1);
    * the basis line (UX-DR11) and, where a position or a cash account
      counted zero, the attention note naming each one (UX-DR25); an account
      also marks the line „Value without an exchange rate“, which holds what
      its first rate brings in (#1055, board J2 A; #1690);
    * under 560 px two-line rows beside the table (UX-DR27).

  An empty window is the empty-state sentence, never a table of zeros
  (ADR-0051 §4).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  # The board's limit: above it the table shows the largest by absolute
  # amount and a control for the rest.
  @shown 10

  # The drift bar's scale (DESIGN.md → Drift bars): the largest listed fills
  # 45 % of the track, so the rows read against each other.
  @bar_reach 45

  @lines [:interest, :standalone_fees_and_taxes, :cash_currency_effect]

  # The fourth line of ADR-0051 §3 is drawn where it says something: most
  # instances hold a rate for every currency from the first booking on, and
  # there it is always zero.
  @unrated_line :unrated_value

  @doc """
  The rows the table shows: every position, or — above ten and not opened —
  the ten largest by absolute contribution, kept in the table's own order
  (largest contribution first).
  """
  def shown_positions(positions, show_all?)

  def shown_positions(positions, true), do: positions

  def shown_positions(positions, _show_all?) when length(positions) <= @shown, do: positions

  def shown_positions(positions, _show_all?) do
    kept =
      positions
      |> Enum.with_index()
      |> Enum.sort(&larger?/2)
      |> Enum.take(@shown)
      |> MapSet.new(fn {_position, index} -> index end)

    positions
    |> Enum.with_index()
    |> Enum.filter(fn {_position, index} -> MapSet.member?(kept, index) end)
    |> Enum.map(fn {position, _index} -> position end)
  end

  # By absolute amount, larger first; equal amounts keep the table's order.
  defp larger?({a, index_a}, {b, index_b}) do
    case Decimal.compare(Decimal.abs(a.contribution), Decimal.abs(b.contribution)) do
      :gt -> true
      :lt -> false
      :eq -> index_a <= index_b
    end
  end

  attr(:contribution, :map, default: nil, doc: "the engine's result; nil while it computes")
  attr(:failed?, :boolean, default: false)
  attr(:show_all?, :boolean, default: false)
  attr(:period_label, :string, required: true)
  attr(:view_name, :string, required: true)

  # Sprint 32 W1: the widget „Beitrag je Position“ draws this block on a
  # dashboard, where a second one needs its own ids and its „Alle anzeigen“
  # names the widget it opens.
  attr(:id, :string, default: "performance-contribution")
  attr(:toggle_value, :string, default: nil, doc: "phx-value-item of „Alle anzeigen“")
  attr(:titled, :boolean, default: true, doc: "false in a widget, whose head names the table")
  attr(:labelled_by, :string, default: nil, doc: "the id naming the table where it has no title")

  attr(:phone_rows, :boolean,
    default: true,
    doc: "false in a dashboard section, whose table is rows itself under 440 px (Sprint 41 N2)"
  )

  @doc "The block, placed by the page directly under the performance chart."
  def table(assigns) do
    f = figures(assigns.contribution, assigns.show_all?)

    assigns =
      assigns
      |> assign(:f, f)
      # Wealth's ids as before; a widget's under its own id (Sprint 32 W1).
      |> assign(:prefix, id_prefix(assigns.id))
      |> assign(:scope, scope_line(assigns.period_label, assigns.view_name, f))

    ~H"""
    <div id={@id} class="contribution" data-role="contribution">
      <div class="contribution__head">
        <%!-- I1 (#1351, board ux-design-2026-11-01-sprint22/01-i1 ①):
             the method sentences of the basis line sit in the heading's ⓘ;
             the basis clause stays under the table (②). --%>
        <div :if={@titled} class="section-title">
          <h3 id={@prefix <> "-title"}><%= gettext("Contribution by position") %></h3>
          <AppShell.section_info>
            <:line><%= gettext("Contribution = end value − start value − flows + income − costs") %></:line>
            <:line><%= gettext("start value: the close of the day before the period") %></:line>
            <:line>
              <%= gettext(
                "positions and remainder lines add up to exactly the result in the period; deposits and removals are no result"
              ) %>
            </:line>
          </AppShell.section_info>
        </div>
        <span class="contribution__scope" data-role="contribution-scope"><%= @scope %></span>
      </div>
      <%= cond do %>
        <% @failed? -> %>
          <AppShell.data_note severity={:problem} data-role="contribution-failed">
            <%= gettext("Computation failed. Reload retries.") %>
          </AppShell.data_note>
        <% is_nil(@f) -> %>
          <div
            class="section-skeleton"
            data-role="contribution-skeleton"
            role="status"
            aria-busy="true"
          >
            <span class="recomputing-cue">
              <span class="spinner"></span> <%= gettext("computing") %>
            </span>
          </div>
        <% @f.empty? -> %>
          <p class="empty-state" data-role="contribution-empty">
            <%= gettext(
              "Nothing to break down in this period: no position was held, and no interest, fee or currency effect fell in it."
            ) %>
          </p>
          <.unvalued_note
            :if={@f.unvalued_accounts != []}
            prefix={@prefix}
            unvalued={[]}
            accounts={@f.unvalued_accounts}
          />
        <% true -> %>
          <.desktop_table
            f={@f}
            show_all?={@show_all?}
            prefix={@prefix}
            toggle_value={@toggle_value}
            labelled_by={@labelled_by}
          />
          <.phone_rows :if={@phone_rows} f={@f} show_all?={@show_all?} prefix={@prefix} toggle_value={@toggle_value} />
          <p class="summary-basis" data-role="contribution-basis">
            <%= gettext("per position in %{currency}, currency move included", currency: @f.currency) %>
          </p>
          <.unvalued_note
            :if={@f.unvalued != [] or @f.unvalued_accounts != []}
            prefix={@prefix}
            unvalued={@f.unvalued}
            accounts={@f.unvalued_accounts}
          />
      <% end %>
    </div>
    """
  end

  defp id_prefix("performance-contribution"), do: "contribution"
  defp id_prefix(id), do: id

  attr(:f, :map, required: true)
  attr(:show_all?, :boolean, required: true)
  attr(:prefix, :string, required: true)
  attr(:toggle_value, :string, required: true)
  attr(:labelled_by, :string, default: nil)

  defp desktop_table(assigns) do
    ~H"""
    <div id={@prefix <> "-table-wrap"} class="data-table-wrapper">
      <%!-- `data-rows="wide"`: in a dashboard section under 820 px, the
           width its columns take, the table is rows (Sprint 41 N2; board
           ux-design-2026-12-13-sprint41/02 A):
           the name and the contribution on one line, the other columns as
           pairs under it, each named by `data-label`. Wealth's page keeps
           its own phone rows. --%>
      <table
        id={@prefix <> "-table"}
        class="data-table contribution-table"
        aria-labelledby={@labelled_by || @prefix <> "-title"}
        data-rows="wide"
      >
        <thead>
          <tr>
            <th scope="col"><%= gettext("Security") %></th>
            <th scope="col" class="num"><%= gettext("Start value") %></th>
            <th scope="col" class="num"><%= gettext("Flows in/out") %></th>
            <th scope="col" class="num"><%= gettext("Income") %></th>
            <th scope="col" class="num"><%= gettext("Costs") %></th>
            <th scope="col" class="num"><%= gettext("End value") %></th>
            <th scope="col" class="num"><%= gettext("Contribution") %></th>
          </tr>
        </thead>
        <tbody>
          <tr
            :for={position <- @f.shown}
            data-role="contribution-row"
            data-security-id={position.security_id}
          >
            <td class="contribution-table__name">
              <%= position_name(position) %><SecurityNames.twin_id tag={position.twin_id} />
              <span
                :if={position.unvalued_days > 0}
                class="contribution-unvalued-mark"
                data-role="contribution-unvalued-mark"
              ><%= days_at_zero(position.unvalued_days) %></span>
              <small :if={held_note(position)} class="contribution-table__note">
                <%= held_note(position) %>
              </small>
            </td>
            <td class="num" data-label={pair_label(:start)}><%= Format.money(position.start_value) %></td>
            <td class="num" data-label={pair_label(:flows)}><%= Format.signed_decimal(position.net_flows, 2) %></td>
            <td class="num" data-label={pair_label(:income)}><%= Format.signed_decimal(position.income, 2) %></td>
            <td class="num" data-label={pair_label(:costs)}><%= Format.money(position.costs) %></td>
            <td class="num" data-label={pair_label(:end)}><%= Format.money(position.end_value) %></td>
            <td class="num contribution-table__figure" data-lead>
              <span class={sign_class(position.contribution)}><%= signed_money(
                position.contribution
              ) %></span>
              <span class="drift-bar" aria-hidden="true">
                <span
                  :if={Format.displayed_sign(position.contribution, 2) != :zero}
                  class={["drift-bar__fill", bar_side(position.contribution)]}
                  style={"width: #{bar_width(position.contribution, @f.largest)}%"}
                >
                </span>
              </span>
            </td>
          </tr>
          <tr :if={@f.total > shown_limit()} class="contribution-table__more">
            <td colspan="7" data-role="contribution-more">
              <span :if={@f.hidden > 0}><%= hidden_sentence(@f.hidden) %></span>
              <.show_all_button show_all?={@show_all?} total={@f.total} toggle_value={@toggle_value} />
            </td>
          </tr>
          <tr class="contribution-table__rest-head">
            <td colspan="7" data-role="contribution-rest-head">
              <%= gettext("Not attributed to a position") %>
            </td>
          </tr>
          <tr
            :for={line <- @f.lines}
            class="contribution-table__rest"
            data-role="contribution-remainder"
            data-line={line}
          >
            <td class="contribution-table__name">
              <%= line_label(line) %>
              <span
                :for={account <- line_accounts(line, @f.unvalued_accounts)}
                class="contribution-unvalued-mark"
                data-role="contribution-unvalued-mark"
                data-cash-account-id={account.cash_account_id}
              ><%= account_mark(account) %></span>
              <small class="contribution-table__note"><%= line_note(line) %></small>
            </td>
            <td class="num contribution-table__none" data-none>—</td>
            <td class="num contribution-table__none" data-none>—</td>
            <td class="num contribution-table__none" data-none>—</td>
            <td class="num contribution-table__none" data-none>—</td>
            <td class="num contribution-table__none" data-none>—</td>
            <td class="num" data-lead>
              <span class={sign_class(@f.remainder[line])}><%= signed_money(@f.remainder[line]) %></span>
            </td>
          </tr>
          <tr class="contribution-table__sum" data-role="contribution-sum">
            <td><%= gettext("Sum = result in the period") %></td>
            <td class="num" data-label={pair_label(:start)}><%= Format.money(@f.column_sums.start_value) %></td>
            <td class="num" data-label={pair_label(:flows)}><%= Format.signed_decimal(@f.column_sums.net_flows, 2) %></td>
            <td class="num" data-label={pair_label(:income)}><%= Format.signed_decimal(@f.column_sums.income, 2) %></td>
            <td class="num" data-label={pair_label(:costs)}><%= Format.money(@f.column_sums.costs) %></td>
            <td class="num" data-label={pair_label(:end)}><%= Format.money(@f.column_sums.end_value) %></td>
            <td class="num" data-role="contribution-sum-figure" data-lead>
              <span class={sign_class(@f.sum)}><%= signed_money(@f.sum) %></span>
              <small class="value-suffix"><%= @f.currency %></small>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  # A column's name as a row's pair names it (board
  # ux-design-2026-12-13-sprint41/02 A: „Anfang 7.539,50“).
  defp pair_label(:start), do: pgettext("row pair", "Start")
  defp pair_label(:flows), do: pgettext("row pair", "Flows")
  defp pair_label(:income), do: pgettext("row pair", "Income")
  defp pair_label(:costs), do: pgettext("row pair", "Costs")
  defp pair_label(:end), do: pgettext("row pair", "End")

  attr(:f, :map, required: true)
  attr(:show_all?, :boolean, required: true)

  # UX-DR27: the same rows as two-line rows, shown under 560 px by the phone
  # lists' block, out of the layout above it. The name over the next most
  # important figures, the contribution on the right. No bar: the drift bar
  # is hidden on the phone, and the row is its text.
  attr(:prefix, :string, required: true)
  attr(:toggle_value, :string, required: true)

  defp phone_rows(assigns) do
    ~H"""
    <ul
      id={@prefix <> "-phone-rows"}
      class="phone-rows contribution-phone-rows"
      aria-label={gettext("Contribution by position")}
    >
      <li
        :for={position <- @f.shown}
        class="phone-row"
        data-role="contribution-row"
        data-security-id={position.security_id}
      >
        <span class="phone-row__body">
          <span class="phone-row__name"><%= position_name(position) %><SecurityNames.twin_id tag={position.twin_id} /></span>
          <span class="phone-row__ids"><%= PrivacyMode.html(phone_line(position)) %></span>
        </span>
        <span class="phone-row__figures">
          <span class={["phone-row__figure", sign_class(position.contribution)]}>
            <%= signed_money(position.contribution) %>
          </span>
        </span>
      </li>
      <li :if={@f.total > shown_limit()} class="phone-row contribution-phone-rows__more">
        <span class="phone-row__body">
          <span :if={@f.hidden > 0} class="phone-row__ids"><%= hidden_sentence(@f.hidden) %></span>
          <span><.show_all_button show_all?={@show_all?} total={@f.total} toggle_value={@toggle_value} /></span>
        </span>
      </li>
      <li class="phone-row contribution-phone-rows__rest" data-role="contribution-phone-rest">
        <span class="phone-row__body">
          <span class="phone-row__name"><%= gettext("Not attributed to a position") %></span>
          <span class="phone-row__ids">
            <%= PrivacyMode.html(
              Enum.join(
                Enum.map(@f.lines, &phone_rest(&1, @f.remainder[&1])) ++
                  Enum.map(@f.unvalued_accounts, &account_mark/1),
                " · "
              )
            ) %>
          </span>
        </span>
        <span class="phone-row__figures">
          <span class={["phone-row__figure", sign_class(@f.remainder_total)]}>
            <%= signed_money(@f.remainder_total) %>
          </span>
        </span>
      </li>
      <li class="phone-row contribution-phone-rows__sum" data-role="contribution-phone-sum">
        <span class="phone-row__body">
          <span class="phone-row__name"><%= gettext("Sum = result in the period") %></span>
          <span class="phone-row__ids"><%= gettext("positions and remainder lines") %></span>
        </span>
        <span class="phone-row__figures">
          <span class={["phone-row__figure", sign_class(@f.sum)]}>
            <%= signed_money(@f.sum) %> <small class="value-suffix"><%= @f.currency %></small>
          </span>
        </span>
      </li>
    </ul>
    """
  end

  attr(:show_all?, :boolean, required: true)
  attr(:total, :integer, required: true)
  attr(:toggle_value, :string, required: true)

  # A standalone link-button, as a rule's name on Risk is: its own class
  # carries the 44 px coarse-pointer floor and the accent focus ring (board
  # ux-review-2026-10-03/01-contribution-repairs, R3).
  defp show_all_button(assigns) do
    ~H"""
    <button
      type="button"
      class="link-button contribution-show-all"
      data-role="contribution-show-all"
      phx-click="toggle_contribution_all"
      phx-value-item={@toggle_value}
      aria-expanded={to_string(@show_all?)}
    >
      <%= if @show_all? do %>
        <%= gettext("Show the ten largest") %>
      <% else %>
        <%= ngettext("Show all %{count}", "Show all %{count}", @total) %>
      <% end %>
    </button>
    """
  end

  attr(:unvalued, :list, required: true)
  attr(:accounts, :list, required: true)

  # UX-DR25: the count and every name, beside the total they are in. No
  # remedy control: nothing on this page can supply a past price or rate.
  # The positions first, then the cash accounts that counted zero for want
  # of a rate (#1055, board J2 A): one finding — something counted zero on
  # some days — so one note, in the positions' shape, with the native
  # balance, never a converted one (UX-DR25 clause 2). An account still at
  # zero on the period's last day reads "until the end of the period" (pin
  # a2), after the ones whose rate came or that were emptied.
  attr(:prefix, :string, required: true)

  defp unvalued_note(assigns) do
    {through_end, earlier} = Enum.split_with(assigns.accounts, & &1.unvalued_through_end)
    assigns = assigns |> assign(:earlier, earlier) |> assign(:through_end, through_end)

    ~H"""
    <AppShell.data_note
      severity={:attention}
      id={@prefix <> "-unvalued-note"}
      data-role="contribution-unvalued"
      clamp
    >
      <%= if @unvalued != [] do %>
        <%= ngettext(
          "One position counted zero on some days of the period:",
          "%{count} positions counted zero on some days of the period:",
          length(@unvalued)
        ) %>
        <span :for={{position, index} <- Enum.with_index(@unvalued)}><%= if index > 0, do: ", " %><b><%= position_name(position) %></b> (<%= PrivacyMode.html(unvalued_detail(position)) %>)</span>.
        <%= ngettext(
          "It stays in the sum, as in the result above.",
          "They stay in the sum, as in the result above.",
          length(@unvalued)
        ) %>
      <% end %>
      <%= if @earlier != [] do %>
        <%= ngettext(
          "One cash account counted zero on some days of the period:",
          "%{count} cash accounts counted zero on some days of the period:",
          length(@earlier)
        ) %>
        <.account_list accounts={@earlier} />.
        <%= first_rate_sentence(@earlier) %>
      <% end %>
      <%= if @through_end != [] do %>
        <%= ngettext(
          "One cash account counts zero until the end of the period:",
          "%{count} cash accounts count zero until the end of the period:",
          length(@through_end)
        ) %>
        <.account_list accounts={@through_end} />.
      <% end %>
    </AppShell.data_note>
    """
  end

  attr(:accounts, :list, required: true)

  defp account_list(assigns) do
    ~H"""
    <span :for={{account, index} <- Enum.with_index(@accounts)}><%= if index > 0, do: ", " %><b><%= account_name(account) %></b> (<%= PrivacyMode.html(account_detail(account)) %>)</span>
    """
  end

  # -- figures --------------------------------------------------------------------

  defp shown_limit, do: @shown

  defp figures(nil, _show_all?), do: nil

  defp figures(contribution, show_all?) do
    # #1057 (pick J6.2 A): one row per security, so the name alone is the
    # collision key — decided over every position, the hidden ones included.
    positions = SecurityNames.put_twin_ids(contribution.positions, &position_name/1)
    shown = shown_positions(positions, show_all?)

    %{
      empty?: empty?(contribution),
      shown: shown,
      total: length(positions),
      hidden: length(positions) - length(shown),
      largest: positions |> Enum.map(&Decimal.abs(&1.contribution)) |> max_decimal(),
      lines: lines(contribution),
      remainder: contribution.remainder,
      remainder_total: contribution.totals.remainder,
      # The walk's own result, which the badge's walk reads too (I9): the
      # positions and the remainder lines add up to it (I1), but a rate whose
      # reciprocal does not terminate leaves a residue near the 34th digit
      # that could tip a cent the badge does not round the same way.
      sum: contribution.totals.result,
      column_sums: column_sums(positions),
      currency: contribution.base_currency,
      unvalued: Enum.filter(positions, &(&1.unvalued_days > 0)),
      unvalued_accounts: contribution.unvalued_cash_accounts
    }
  end

  # The lines as drawn: the three, and the value without an exchange rate
  # where some entered or left, or where an account that has none is named.
  defp lines(contribution) do
    if moved?(contribution.remainder, @unrated_line) or contribution.unvalued_cash_accounts != [],
      do: @lines ++ [@unrated_line],
      else: @lines
  end

  defp moved?(remainder, line), do: Decimal.compare(remainder[line], 0) != :eq

  # The walk's honest emptiness (no walked day in the window), or a window
  # in which nothing was held and no remainder line moved: either way the
  # table would be all zeros.
  defp empty?(%{start_date: nil}), do: true

  defp empty?(%{positions: [], remainder: remainder}),
    do: not Enum.any?([@unrated_line | @lines], &moved?(remainder, &1))

  defp empty?(_contribution), do: false

  defp column_sums(positions) do
    for key <- [:start_value, :net_flows, :income, :costs, :end_value], into: %{} do
      {key, positions |> Enum.map(&Map.fetch!(&1, key)) |> sum()}
    end
  end

  defp sum(decimals), do: Enum.reduce(decimals, Decimal.new(0), &Decimal.add(&2, &1))

  defp max_decimal(decimals), do: Enum.max(decimals, Decimal, fn -> Decimal.new(0) end)

  # -- words ------------------------------------------------------------------------

  # The head's scope line: period · view · order. The order phrase only where
  # rows can be listed: an empty window sorts nothing (board
  # ux-review-2026-10-03/01-contribution-repairs, R7a).
  defp scope_line(period_label, view_name, figures) do
    order = if figures && figures.empty?, do: [], else: [gettext("sorted by contribution")]
    Enum.join([period_label, gettext("View %{name}", name: view_name) | order], " · ")
  end

  defp position_name(%{name: name}) when is_binary(name), do: name
  defp position_name(%{isin: isin}) when is_binary(isin), do: isin
  defp position_name(_position), do: "—"

  # The payload's two flags in words; a position held at both ends needs
  # none.
  defp held_note(%{held_at_start: true, held_at_end: true}), do: nil
  defp held_note(%{held_at_start: false, held_at_end: true}), do: gettext("not held at the start")

  defp held_note(%{held_at_start: true, held_at_end: false}),
    do: gettext("no longer held at the end")

  defp held_note(_position), do: gettext("held at neither end")

  defp hidden_sentence(count) do
    ngettext(
      "%{count} smaller position is not shown; the sum includes it.",
      "%{count} smaller positions are not shown; the sum includes them.",
      count
    )
  end

  defp days_at_zero(count), do: ngettext("%{count} day at zero", "%{count} days at zero", count)

  defp unvalued_detail(position) do
    gettext("%{days}, %{reason}",
      days: ngettext("%{count} day", "%{count} days", position.unvalued_days),
      reason: reason(position.unvalued_reason)
    )
  end

  defp reason(:no_rate), do: gettext("no exchange rate stored")
  defp reason(_no_price), do: gettext("no price stored")

  # A cash account that counted zero (#1055): its balance in its own
  # currency, as `dq-missing-fx` prints a native price, its days and the
  # reason — a balance needs no price, so the reason is always the rate.
  defp account_name(%{name: name}) when is_binary(name), do: name
  defp account_name(_account), do: "—"

  defp account_detail(account) do
    gettext("%{balance}, %{days}, %{reason}",
      balance: "#{Format.native_amount(account.balance)} #{account.currency_code}",
      days: ngettext("%{count} day", "%{count} days", account.unvalued_days),
      reason: reason(account.unvalued_reason)
    )
  end

  # Where the balance went when its first exchange rate came inside the
  # period: the board's sentence for one account; for several, each account
  # whose rate came is named with its date. No rate inside the period: no
  # sentence. It says the balance is in the result (closing act, UAT: "kam in
  # den Währungseffekt" alone read as outside it), and that it is no
  # currency gain.
  defp first_rate_sentence([%{first_rate_date: %Date{} = date} = account]) do
    gettext(
      "With the first exchange rate on %{date}, its whole balance entered the line “Value without an exchange rate”, and so the result — %{clause}.",
      date: Format.date(date),
      clause: no_currency_result([account])
    )
  end

  defp first_rate_sentence([_one]), do: nil

  defp first_rate_sentence(accounts) do
    case Enum.filter(accounts, &match?(%{first_rate_date: %Date{}}, &1)) do
      [] ->
        nil

      dated ->
        ngettext(
          "With its first exchange rate, the whole balance of %{names} entered the line “Value without an exchange rate”, and so the result — %{clause}.",
          "With their first exchange rates, the whole balances of %{names} entered the line “Value without an exchange rate”, and so the result — %{clause}.",
          length(dated),
          names:
            Enum.map_join(
              dated,
              ", ",
              &"#{account_name(&1)} (#{Format.date(&1.first_rate_date)})"
            ),
          clause: no_currency_result(dated)
        )
    end
  end

  # What entered is the balance itself, so its sign is the balance's: a deposit
  # reads as no gain, an overdraft as no loss.
  defp no_currency_result(accounts) do
    case accounts |> Enum.map(&Decimal.negative?(&1.balance)) |> Enum.uniq() do
      [true] -> gettext("that is no currency loss")
      [false] -> gettext("that is no currency gain")
      _both -> gettext("that is neither a currency gain nor a currency loss")
    end
  end

  # The line that holds what a first rate brings in carries each account's
  # marker, as a position row carries its own; the marker names the account,
  # because the line itself is not the account.
  defp line_accounts(@unrated_line, accounts), do: accounts
  defp line_accounts(_line, _accounts), do: []

  defp account_mark(account) do
    gettext("%{account}: %{days}",
      account: account_name(account),
      days: days_at_zero(account.unvalued_days)
    )
  end

  defp line_label(:interest), do: gettext("Interest")
  defp line_label(:standalone_fees_and_taxes), do: gettext("Standalone fees and taxes")
  defp line_label(:cash_currency_effect), do: gettext("Currency effect on cash")
  defp line_label(@unrated_line), do: gettext("Value without an exchange rate")

  defp line_note(:interest),
    do:
      gettext(
        "Interest bookings that name no security: account interest, and coupons stored without their bond"
      )

  defp line_note(:standalone_fees_and_taxes),
    do: gettext("Not part of a trade, even when one names a security")

  defp line_note(:cash_currency_effect),
    do: gettext("Foreign-currency balances and the settlement differences of buys and sells")

  defp line_note(@unrated_line),
    do:
      gettext(
        "Came into the total with a currency's first exchange rate, or left it for a currency without one; in no return"
      )

  defp phone_rest(:interest, amount),
    do: gettext("Interest %{amount}", amount: signed_money(amount))

  defp phone_rest(:standalone_fees_and_taxes, amount),
    do: gettext("Fees/taxes %{amount}", amount: signed_money(amount))

  defp phone_rest(:cash_currency_effect, amount),
    do: gettext("Currency %{amount}", amount: signed_money(amount))

  defp phone_rest(@unrated_line, amount),
    do: gettext("Without a rate %{amount}", amount: signed_money(amount))

  # The phone row's second line: the two ends (or, held at one end or
  # neither, the words for it), the flows, the income and the costs where
  # they are not zero — the basis line's order — and the marker of a
  # position that counted zero. #1123 (board 04 ②): the costs are the
  # desktop column's figure, unsigned, so a phone row reconciles too.
  defp phone_line(position) do
    ends =
      held_note(position) ||
        "#{Format.money(position.start_value)} → #{Format.money(position.end_value)}"

    [
      ends,
      phone_flow(position.net_flows),
      phone_income(position.income),
      phone_costs(position.costs),
      phone_zero(position)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end

  # The flow is the position's own (the formula's "Zu-/Abflüsse"), so the
  # words name the side: said bare, "Abfluss" beside a gain read as money
  # leaving the portfolio (#1090, board 08 ⑤).
  # Each clause is there when its figure reads not zero: the displayed sign
  # at two places (#1149), so 0,004 names no "0,00" (the γ closing act, G4).
  defp phone_flow(flows) do
    case Format.displayed_sign(flows, 2) do
      :positive ->
        gettext("inflow into the position %{amount}", amount: Format.money(flows))

      :negative ->
        gettext("outflow from the position %{amount}",
          amount: Format.money(Decimal.abs(flows))
        )

      _zero ->
        nil
    end
  end

  defp phone_income(income) do
    if Format.displayed_sign(income, 2) == :zero,
      do: nil,
      else: gettext("income %{amount}", amount: Format.money(income))
  end

  defp phone_costs(costs) do
    if Format.displayed_sign(costs, 2) == :zero,
      do: nil,
      else: gettext("costs %{amount}", amount: Format.money(costs))
  end

  defp phone_zero(%{unvalued_days: 0}), do: nil
  defp phone_zero(%{unvalued_days: days}), do: days_at_zero(days)

  # -- numbers ----------------------------------------------------------------------

  # The badge's own rule (`PortfolixirWeb.PortfolioLive`): a plus before a
  # positive amount, the minus from the number itself, two decimals — so the
  # sum row and the badge print the same characters. The sign and its colour
  # are the figure's as displayed (#1149, board 04 found while drawing 2): a
  # contribution of 0,004 reads "0,00", uncoloured, never "+0,00" in the gain
  # colour.
  defp signed_money(value), do: Format.signed_decimal(value, 2)

  defp sign_class(value) do
    case Format.displayed_sign(value, 2) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end

  # The bar's side is the figure's as displayed (#1149, review SF-1); a
  # figure that reads zero draws no bar at all (the `:if` above).
  defp bar_side(value) do
    if Format.displayed_sign(value, 2) == :negative, do: "is-under", else: "is-over"
  end

  defp bar_width(value, largest) do
    value
    |> Decimal.abs()
    |> Decimal.div(largest)
    |> Decimal.mult(@bar_reach)
    |> Decimal.round(1)
    |> Decimal.to_string(:normal)
  end
end
