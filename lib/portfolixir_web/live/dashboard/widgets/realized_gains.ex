defmodule PortfolixirWeb.Dashboard.Widgets.RealizedGains do
  @moduledoc """
  The section widget „Trades“ `realized_gains` (ADR-0062's second amendment of
  2027-01-01, point 1; board `ux-design-2027-01-01-sprint45/02` ④; #1611):
  what the closed trades of every depot made. Three figures over all of them,
  the realized result by year with a year's months
  (`PortfolixirWeb.Components.YearsTable`), and an entry per trade, the newest
  first: its gain, on a phone that alone, and what was paid and received once
  it is open (`PortfolixirWeb.Dashboard.Figures.entries/1`). Its figures are `Portfolixir.Portfolios.RealizedGains.report/1`'s,
  the read `GET /api/v1/realized_gains` answers; the web layer computes none.

  The figures, the years and the rows hold the same trades: one that no rate
  converts is in none of them and named in the foot by its reason
  (`PortfolixirWeb.ExcludedSales.left_out/1`), and so is a quantity sold
  without a matched buy. The link to the exchange rates stands only where one
  of them brings a sale in.

  The five newest trades alone are „Verkaufsrückblick“ (`sale_review`), the
  tile for a dashboard that looks back; this section is where every trade is.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.RealizedGains
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection
  alias PortfolixirWeb.ExcludedSales
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  @doc """
  The section's read, in the dashboard's background task (no text is translated
  here): the report, a twin's identifier on each of its trades and the key its
  entry keeps, and its years as the table of years takes them.
  """
  @spec read() :: map()
  def read do
    report = RealizedGains.report()

    rows =
      for year <- report.annual do
        %{
          year: year.year,
          cells: [year.total],
          months: Map.new(year.months, fn {month, realized} -> {month, [realized]} end)
        }
      end

    report
    |> Map.update!(:trades, &keyed/1)
    |> Map.put(:rows, rows)
  end

  # A trade has no id: its security and the day of the sale name it, and the
  # place among the trades that share both.
  defp keyed(trades) do
    {keyed, _seen} =
      trades
      |> SecurityNames.put_catalog_twin_ids(& &1.security_name)
      |> Enum.map_reduce(%{}, fn trade, seen ->
        sale = "#{trade.security_id}-#{trade.close_date}"
        nth = Map.get(seen, sale, 0) + 1
        {Map.put(trade, :key, "#{sale}-#{nth}"), Map.put(seen, sale, nth)}
      end)

    keyed
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:open, :integer, default: nil, doc: "the year that is open")
  attr(:all?, :boolean, default: false, doc: "whether every trade is shown")

  @doc "The widget „Trades“."
  def widget(assigns) do
    assigns =
      assign(assigns,
        by_reason: reasons(assigns.card),
        list: CashflowSection.dom_id(assigns.item) <> "-trades"
      )

    ~H"""
    <CashflowSection.frame
      item={@item}
      title={Widgets.title("realized_gains")}
      card={@card}
      excluded={ExcludedSales.left_out(@by_reason)}
      rates?={ExcludedSales.backfill_fixes?(@by_reason)}
      empty={empty(@card)}
    >
      <:info>
        <%= gettext(
          "The result of every closed trade over every portfolio by its sale date, as GET /api/v1/realized_gains answers it: first in, first out per security across all depots, fees and taxes in cost and proceeds, income received while a trade was open not included. Each result is converted via the EUR hub at the rate stored on the day of the sale, or read as the cash its bookings moved in the base currency; one that neither gives is in no figure and named here."
        ) %>
      </:info>
      <:info><%= gettext("Deliveries open no lot") %></:info>
      <:info>
        <%= gettext("p. a. only from 365 days of holding and only where a rate solves the flows") %>
      </:info>
      <:info :for={definition <- ExcludedSales.definitions()}><%= definition %></:info>
      <:foot :if={unmatched?(@card)}>
        <Widget.warning role="realized-unmatched"><%= unmatched_sentence(@card.unmatched_sells) %></Widget.warning>
        <.unmatched_list unmatched={@card.unmatched_sells} />
      </:foot>
      <.figures
        summary={@card.summary}
        currency={@card.base_currency}
      />
      <YearsTable.years
        id={CashflowSection.dom_id(@item) <> "-years"}
        item={Widget.full_key(@item)}
        label={pgettext("realized result", "Realized")}
        rows={@card.rows}
        series={[%{key: "realized", label: pgettext("realized result", "Realized"), draw: :signed}]}
        open={@open}
        currency={@card.base_currency}
      />
      <section class="cashflow-lists" aria-labelledby={@list}>
        <h3 id={@list}><%= gettext("Closed trades") %></h3>
        <.trades
          id={@list <> "-list"}
          rows={CashflowSection.cut(@card.trades, @all?)}
          currency={@card.base_currency}
        />
        <CashflowSection.show_all
          item={Widget.full_key(@item)}
          total={length(@card.trades)}
          all?={@all?}
        />
      </section>
    </CashflowSection.frame>
    """
  end

  attr(:summary, :map, required: true)
  attr(:currency, :string, required: true)

  # The three figures over the closed trades: the realized total, signed and in
  # its sign's colour; the hit rate with the number of trades it is over; the
  # average holding period. Without a trade the section has none of them.
  defp figures(assigns) do
    ~H"""
    <Figures.key_figures label={gettext("Closed trades")} data-role="realized-figures">
      <:figure label={gettext("Realized total") <> " " <> @currency}>
        <Figures.whole_amount value={@summary.realized_total} signed tone />
      </:figure>
      <:figure
        label={gettext("Hit rate")}
        line={
          ngettext("over %{count} closed trade", "over %{count} closed trades",
            @summary.trade_count,
            count: @summary.trade_count
          )
        }
      ><%= Format.percentage(@summary.hit_rate) %></:figure>
      <:figure label={gettext("Average holding period")}>
        <%= ngettext(
          "%{days} day",
          "%{days} days",
          @summary.average_holding_period_days,
          days: Format.count(@summary.average_holding_period_days)
        ) %>
      </:figure>
    </Figures.key_figures>
    """
  end

  # The unmatched quantity, not the sale: a sale larger than the shares bought
  # keeps its matched part as a trade.
  defp unmatched_sentence(unmatched) do
    ngettext(
      "%{count} sale has no matched buy for all or part of its quantity (shares from an inbound delivery, for example): that quantity is in none of these figures.",
      "%{count} sales have no matched buy for all or part of their quantity (shares from inbound deliveries, for example): that quantity is in none of these figures.",
      unmatched.count
    )
  end

  attr(:unmatched, :map, required: true)

  # Each of those quantities with its security and its day.
  defp unmatched_list(assigns) do
    ~H"""
    <details class="perf-table-disclosure" data-role="realized-unmatched-list">
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= ngettext("The sale", "The %{count} sales", @unmatched.count) %>
      </summary>
      <ul class="excluded-list">
        <li :for={sell <- @unmatched.sells}>
          <span><%= sell.security_name %></span>
          <span class="num"><%= Format.date(sell.date) %></span>
          <span class="num"><%= PrivacyMode.html(units(sell.quantity)) %></span>
        </li>
      </ul>
    </details>
    """
  end

  # #1074: a quantity at the four places it is shown at, its plural decided on
  # that displayed figure: 0.99996 reads „1,0000 Stück“ as one.
  defp units(%Decimal{} = quantity) do
    shown = Decimal.round(quantity, 4)

    ngettext(
      "%{quantity} unit",
      "%{quantity} units",
      Format.plural_count(shown),
      quantity: Format.decimal(shown, 4)
    )
  end

  attr(:id, :string, required: true)
  attr(:rows, :list, required: true)
  attr(:currency, :string, required: true)

  # The gain is in the base currency. Cost and proceeds are in the trade's own,
  # which their names say, so they share no column and stand in the detail.
  defp trades(assigns) do
    ~H"""
    <Figures.entries
      id={@id}
      label={gettext("Closed trades")}
      name_label={gettext("Security")}
      entries={@rows}
      entry_id={& &1.key}
      name={& &1.security_name}
      href={&"/securities/#{&1.security_id}?tab=trades"}
    >
      <:tag :let={trade}><SecurityNames.twin_id tag={trade.twin_id} /></:tag>
      <:column :let={trade} label={gettext("Sold on")}><%= Format.date(trade.close_date) %></:column>
      <:column
        :let={trade}
        label={pgettext("realized result", "Gain") <> " " <> @currency}
        lead
        tone={&Format.displayed_sign(&1.realized_base, 0)}
      ><Figures.whole_amount value={trade.realized_base} signed /></:column>
      <:column
        :let={trade}
        label={Format.head(pgettext("realized result", "Gain"), :percent)}
        tone={&Format.displayed_percent_sign(&1.realized_pnl_pct)}
      ><.gain_percent trade={trade} /></:column>
      <:column
        :let={trade}
        label={Format.head(gettext("p. a."), :percent)}
        tone={&Format.displayed_percent_sign(&1.annualized_return)}
      ><.annual_return trade={trade} /></:column>
      <:column :let={trade} label={gettext("Days")}><%= Format.count(trade.holding_period_days) %></:column>
      <:detail :let={trade}>
        <Figures.facts>
          <:fact label={gettext("Bought on")}><%= Format.date(trade.open_date) %></:fact>
          <:fact label={gettext("Quantity")}><%= Format.exact(trade.quantity) %></:fact>
          <:fact label={gettext("Cost") <> " " <> trade.currency_code}><%= Format.money(trade.basis) %></:fact>
          <:fact label={gettext("Proceeds") <> " " <> trade.currency_code}><%= Format.money(trade.proceeds) %></:fact>
        </Figures.facts>
      </:detail>
    </Figures.entries>
    """
  end

  attr(:trade, :map, required: true)

  @doc """
  A trade's gain in percent, for a column whose head has the unit; a dash that
  says why where the trade had no cost (#1142).
  """
  def gain_percent(assigns) do
    ~H"""
    <%= if @trade.realized_pnl_pct do %><%= Format.signed_percent(@trade.realized_pnl_pct) %><% else %><.absent title={no_return_title()} says={no_return_sentence()} /><% end %>
    """
  end

  attr(:trade, :map, required: true)

  @doc "A trade's return a year, for a column whose head has the unit, or a dash that says why."
  def annual_return(assigns) do
    ~H"""
    <%= if @trade.annualized_return do %><%= Format.signed_percent(@trade.annualized_return) %><% else %><.absent title={pa_absent_title(@trade.annualized_return_reason)} says={pa_absent_sentence(@trade.annualized_return_reason)} /><% end %>
    """
  end

  attr(:title, :string, required: true)
  attr(:says, :string, required: true)

  # A figure that cannot be had: a dash, its reason in the tooltip and for a
  # screen reader.
  defp absent(assigns) do
    ~H"""
    <span class="matrix-zero" title={@title}>–<span class="visually-hidden"> <%= @says %></span></span>
    """
  end

  # Why a trade's return a year is a dash (#984). Under 365 days of holding it
  # is withheld by rule (ADR-0034 §2); a trade on no cost (#1142) has nothing to
  # annualize; else no rate solves the trade's flows, a total loss among them.
  defp pa_absent_title(:no_cost_basis), do: gettext("No annualized return: no cost basis")

  defp pa_absent_title(:holding_period_under_365_days),
    do: gettext("Not annualized under one year of holding")

  defp pa_absent_title(_reason),
    do: gettext("No annualized return: no rate solves this trade's flows")

  # The same as the clause a screen reader hears after the dash.
  defp pa_absent_sentence(:no_cost_basis), do: gettext("no annualized return, no cost basis")

  defp pa_absent_sentence(:holding_period_under_365_days),
    do: gettext("not annualized, under one year of holding")

  defp pa_absent_sentence(_reason),
    do: gettext("no annualized return, no rate solves this trade's flows")

  # Why a trade on no cost has no percentage return (#1142).
  defp no_return_title, do: gettext("No return: no cost basis")
  defp no_return_sentence, do: gettext("no return, no cost basis")

  defp reasons(%{excluded: %{by_reason: by_reason}}), do: by_reason
  defp reasons(_card), do: %{}

  defp unmatched?(%{unmatched_sells: %{count: count}}), do: count > 0
  defp unmatched?(_card), do: false

  defp empty(%{rows: [], excluded: %{count: 0}}), do: gettext("No closed sales booked yet.")
  defp empty(%{rows: []}), do: gettext("No closed trade has a result in the base currency.")
  defp empty(_card), do: nil
end
