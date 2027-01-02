defmodule PortfolixirWeb.Portfolio.ContributionTable do
  @moduledoc """
  The table of the widget „Beitrag je Position“ at „Zeile“ (FR-41, ADR-0051
  §12; board `mockups/fr41-2026-09-25/01-contribution-surface`, pick A):
  which position made how much of the period's money result.

  Its sum row is the money figure of „Performance“'s badge over the same
  period and view. The figures are
  `Portfolixir.Portfolios.Performance.Contribution`'s, the same the
  contribution read answers, so both users read one table.

  The anatomy (DESIGN.md → Amendment 2026-10-03 → the contribution table):

    * a muted scope line: period · view · order, the order left out where the
      empty state lists nothing;
    * the list (`Figures.entries/1`; ADR-0062's third amendment of 2027-01-01,
      points 2 and 3; board `ux-design-2027-01-01-sprint46/03` ②), a table
      from the width its columns need and under it a position per line, its
      contribution beside the name and the other figures in the opened entry:
      one entry per position, largest contribution first, its contribution,
      start value, flows (signed, uncoloured: a direction, not a gain), income,
      costs and end value, amounts without cents. Under the name what tells it
      from its twin (`SecurityNames`, issue 1057, pick J6.2 A), the days it
      counted zero in words (UX-DR25) and that it was not held at both ends;
    * the remainder under its own head — interest, standalone fees and
      taxes, the currency effect on cash — each from its own bookings, never
      a plug (ADR-0051 §3), and, where value entered or left the total for
      want of an exchange rate, that value (#1690);
    * the sum: every column over all positions; the contribution's is the
      period's result itself, which the positions and the remainder lines add
      up to (I1);
    * more than ten positions: the ten largest by absolute amount, in the
      table's order, and under the list a "Show all N" control; the sum always
      covers every position;
    * the basis line (UX-DR11) and, where a position or a cash account
      counted zero, the attention note naming each one (UX-DR25); an account
      also marks the line „Value without an exchange rate“, which holds what
      its first rate brings in (#1055, board J2 A; #1690).

  An empty window is the empty-state sentence, never a table of zeros
  (ADR-0051 §4).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  # The board's limit: above it the table shows the largest by absolute
  # amount and a control for the rest.
  @shown 10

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

  # A second block on a dashboard needs its own ids, and its „Alle anzeigen“
  # names the widget it opens.
  attr(:id, :string, required: true)
  attr(:toggle_value, :string, required: true, doc: "phx-value-item of „Alle anzeigen“")

  @doc "The block: its scope line, the table, its basis and the note under them."
  def table(assigns) do
    f = figures(assigns.contribution, assigns.show_all?)

    assigns =
      assigns
      |> assign(:f, f)
      |> assign(:scope, scope_line(assigns.period_label, assigns.view_name, f))

    ~H"""
    <div id={@id} class="contribution" data-role="contribution">
      <div class="contribution__head">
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
            id={@id}
            unvalued={[]}
            accounts={@f.unvalued_accounts}
          />
        <% true -> %>
          <.positions
            f={@f}
            show_all?={@show_all?}
            id={@id}
            toggle_value={@toggle_value}
          />
          <p class="summary-basis" data-role="contribution-basis">
            <%= gettext("per position in %{currency}, currency move included; in whole units, the sum of the exact amounts", currency: @f.currency) %>
          </p>
          <.unvalued_note
            :if={@f.unvalued != [] or @f.unvalued_accounts != []}
            id={@id}
            unvalued={@f.unvalued}
            accounts={@f.unvalued_accounts}
          />
      <% end %>
    </div>
    """
  end

  attr(:f, :map, required: true)
  attr(:show_all?, :boolean, required: true)
  attr(:id, :string, required: true)
  attr(:toggle_value, :string, required: true)

  defp positions(assigns) do
    ~H"""
    <Figures.entries
      id={@id <> "-table"}
      label={Widgets.title("contribution")}
      name_label={gettext("Position")}
      entries={@f.shown}
      entry_id={&entry_id/1}
      name={&entry_name/1}
      lines={@f.lines}
      lines_label={gettext("Not attributed to a position")}
      sum={@f.sum}
      table_from={@f.table_from}
    >
      <:column
        :for={key <- columns()}
        :let={entry}
        label={Format.head(column_label(key), @f.currency)}
        lead={key == :contribution}
        tone={if(key == :contribution, do: &Format.displayed_sign(&1.contribution, 0))}
      >
        <Figures.whole_amount value={entry[key]} signed={key in signed_columns()} />
      </:column>
      <:tag :let={entry}><SecurityNames.twin_id tag={entry[:twin_id]} /></:tag>
      <:note :let={entry} given={&(statements(&1) != [])}>
        <div :for={words <- statements(entry)}><%= words %></div>
      </:note>
    </Figures.entries>
    <p :if={@f.total > shown_limit()} class="contribution__more" data-role="contribution-more">
      <span :if={@f.hidden > 0}><%= hidden_sentence(@f.hidden) %></span>
      <.show_all_button show_all?={@show_all?} total={@f.total} toggle_value={@toggle_value} />
    </p>
    """
  end

  # What a position's contribution is made of, after the contribution, which
  # the list is sorted by.
  defp columns, do: [:contribution, :start_value, :net_flows, :income, :costs, :end_value]

  defp signed_columns, do: [:contribution, :net_flows, :income]

  defp column_label(:contribution), do: gettext("Contribution")
  defp column_label(:start_value), do: pgettext("row pair", "Start")
  defp column_label(:net_flows), do: gettext("Flows in/out")
  defp column_label(:income), do: gettext("Income")
  defp column_label(:costs), do: gettext("Costs")
  defp column_label(:end_value), do: pgettext("row pair", "End")

  # An entry of the list is a position, a line of the remainder or the sum.
  defp entry_id(%{line: line}), do: line
  defp entry_id(%{security_id: id}), do: id

  defp entry_name(%{line: :sum}), do: gettext("Sum = result in the period")
  defp entry_name(%{line: line}), do: line_label(line)
  defp entry_name(position), do: position_name(position)

  # What is said of an entry under it, one statement a line.
  defp statements(%{line: :sum}), do: []

  defp statements(%{line: line, accounts: accounts}),
    do: Enum.map(accounts, &account_mark/1) ++ [line_note(line)]

  defp statements(position) do
    days = if position.unvalued_days > 0, do: days_at_zero(position.unvalued_days)
    Enum.reject([days, held_note(position)], &is_nil/1)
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
  attr(:id, :string, required: true)

  defp unvalued_note(assigns) do
    {through_end, earlier} = Enum.split_with(assigns.accounts, & &1.unvalued_through_end)
    assigns = assigns |> assign(:earlier, earlier) |> assign(:through_end, through_end)

    ~H"""
    <AppShell.data_note
      severity={:attention}
      id={@id <> "-unvalued-note"}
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

    # The walk's own result, which the badge's walk reads too (I9): the
    # positions and the remainder lines add up to it (I1), but a rate whose
    # reciprocal does not terminate leaves a residue near the 34th digit
    # that could tip a cent the badge does not round the same way.
    sum =
      positions
      |> column_sums()
      |> Map.merge(%{line: :sum, contribution: contribution.totals.result})

    %{
      empty?: empty?(contribution),
      shown: shown,
      total: length(positions),
      hidden: length(positions) - length(shown),
      lines: lines(contribution),
      sum: sum,
      # Over every position: a control that shows the smaller ones moves no
      # column.
      table_from: table_from(positions, sum),
      currency: contribution.base_currency,
      unvalued: Enum.filter(positions, &(&1.unvalued_days > 0)),
      unvalued_accounts: contribution.unvalued_cash_accounts
    }
  end

  # The lines as drawn: the three, and the value without an exchange rate
  # where some entered or left, or where an account that has none is named.
  defp lines(%{remainder: remainder, unvalued_cash_accounts: accounts}) do
    lines =
      if moved?(remainder, @unrated_line) or accounts != [],
        do: @lines ++ [@unrated_line],
        else: @lines

    for line <- lines,
        do: %{line: line, contribution: remainder[line], accounts: line_accounts(line, accounts)}
  end

  defp table_from(positions, sum) do
    for key <- columns() do
      signed = key in signed_columns()

      positions
      |> Enum.map(&Figures.figure_width(&1[key], 0, signed: signed))
      |> Enum.max(fn -> 0 end)
      |> max(Figures.figure_width(sum[key], 0, signed: signed, strong: true))
      |> max(Figures.words_width(column_label(key)))
    end
    |> Figures.table_from()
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
end
