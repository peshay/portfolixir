defmodule PortfolixirWeb.Dashboard.Widgets.RealizedGains do
  @moduledoc """
  The section widget „Trades“ `realized_gains` (ADR-0062's second amendment of
  2027-01-01, point 1; board `ux-design-2027-01-01-sprint45/02` ④; #1611):
  what the closed trades of every depot made. Three figures over all of them,
  the realized result by year with a year's months
  (`PortfolixirWeb.Components.YearsTable`), and a row per trade, the newest
  first. Its figures are `Portfolixir.Portfolios.RealizedGains.report/1`'s,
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
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection
  alias PortfolixirWeb.ExcludedSales
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  @doc """
  The section's read, in the dashboard's background task (no text is translated
  here): the report, a twin's identifier on each of its trades, and its years
  as the table of years takes them.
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
    |> Map.update!(:trades, &SecurityNames.put_catalog_twin_ids(&1, fn t -> t.security_name end))
    |> Map.put(:rows, rows)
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
        class="kpi-band__support cashflow-figures"
        card_class="stat--compact"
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
        <.trade_table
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

  attr(:id, :string, default: nil)
  attr(:class, :string, required: true, doc: "the band the three stand in")
  attr(:card_class, :string, required: true)
  attr(:summary, :map, required: true)
  attr(:currency, :string, required: true)

  @doc """
  The three figures over the closed trades: the realized total, signed and in
  its sign's colour; the hit rate with the number of trades it is over; the
  average holding period. Without a trade the last two have a dash, not a zero.
  """
  def figures(assigns) do
    ~H"""
    <div id={@id} class={@class} data-role="realized-figures">
      <article class={["stat", @card_class]}>
        <span><%= gettext("Realized total") %></span>
        <strong
          data-role="realized-total"
          class={sign_class(Format.displayed_sign(@summary.realized_total, 2))}
        >
          <%= Format.signed_decimal(@summary.realized_total, 2) %> <small class="value-suffix"><%= @currency %></small>
        </strong>
      </article>
      <article class={["stat", @card_class]}>
        <span><%= gettext("Hit rate") %></span>
        <strong data-role="realized-hit-rate">
          <%= if @summary.hit_rate do %>
            <%= Format.percent(@summary.hit_rate) %>%
          <% else %>
            —
          <% end %>
        </strong>
        <small :if={@summary.trade_count > 0} class="stat__sub">
          <%= ngettext("over %{count} closed trade", "over %{count} closed trades",
            @summary.trade_count,
            count: @summary.trade_count
          ) %>
        </small>
      </article>
      <article class={["stat", @card_class]}>
        <span><%= gettext("Average holding period") %></span>
        <strong data-role="realized-holding-period">
          <%= if @summary.average_holding_period_days do %>
            <%= ngettext(
              "%{days} day",
              "%{days} days",
              @summary.average_holding_period_days,
              days: Format.count(@summary.average_holding_period_days)
            ) %>
          <% else %>
            —
          <% end %>
        </strong>
      </article>
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:unmatched, :map, required: true, doc: "the report's `unmatched_sells`")

  @doc """
  The page's note on the quantities sold without a matched buy (#984): no
  trade, so in no figure. It offers no remedy, because there is none. The
  widget says the same in its foot's warning line.
  """
  def unmatched_note(assigns) do
    ~H"""
    <AppShell.data_note severity={:attention} id={@id} data-role="realized-unmatched" clamp>
      <%= unmatched_sentence(@unmatched) %>
      <:actions><.unmatched_list unmatched={@unmatched} /></:actions>
    </AppShell.data_note>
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

  attr(:rows, :list, required: true)
  attr(:currency, :string, required: true)

  # Cost and proceeds stand in the trade's own currency, named where it is not
  # the section's; the result in the base currency, its percent under it.
  defp trade_table(assigns) do
    ~H"""
    <div class="data-table-wrapper">
      <%!-- `data-rows="wide"`: in a section under 820 px, where eight columns
           have no room, a trade is a row, its result beside its name and the
           rest under it, each named. --%>
      <table class="data-table trade-list" data-rows="wide">
        <thead>
          <tr>
            <th scope="col"><%= gettext("Security") %></th>
            <th scope="col"><%= gettext("Bought → sold") %></th>
            <th scope="col" class="num"><%= gettext("Days") %></th>
            <th scope="col" class="num"><%= gettext("Quantity") %></th>
            <th scope="col" class="num"><%= gettext("Cost") %></th>
            <th scope="col" class="num"><%= gettext("Proceeds") %></th>
            <th scope="col" class="num"><%= gettext("p. a.") %></th>
            <th scope="col" class="num"><%= gettext("Result") %></th>
          </tr>
        </thead>
        <tbody>
          <tr :for={trade <- @rows} data-role="realized-trade">
            <th scope="row">
              <.link navigate={"/securities/#{trade.security_id}?tab=trades"}><%= trade.security_name %></.link><SecurityNames.twin_id tag={trade.twin_id} />
            </th>
            <td class="trade-list__days" data-label=""><%= Format.date(trade.open_date) %> → <%= Format.date(trade.close_date) %></td>
            <td class="num" data-label={gettext("Days")}><%= Format.count(trade.holding_period_days) %></td>
            <td class="num" data-label={gettext("Quantity")}><%= Format.exact(trade.quantity) %></td>
            <td class="num" data-label={gettext("Cost")}><.own value={trade.basis} trade={trade} currency={@currency} /></td>
            <td class="num" data-label={gettext("Proceeds")}><.own value={trade.proceeds} trade={trade} currency={@currency} /></td>
            <td
              class={["num", sign_class(Format.displayed_percent_sign(trade.annualized_return))]}
              data-label={gettext("p. a.")}
              data-none={is_nil(trade.annualized_return)}
            ><%= if trade.annualized_return do %><%= Format.signed_percent(trade.annualized_return) %>%<% else %><.absent title={pa_absent_title(trade.annualized_return_reason)} says={pa_absent_sentence(trade.annualized_return_reason)} /><% end %></td>
            <td class={["num", sign_class(Format.displayed_sign(trade.realized_base, 2))]} data-lead><%= Format.signed_decimal(trade.realized_base, 2) %><small class="cell-note"><%= if trade.realized_pnl_pct do %><%= Format.signed_percent(trade.realized_pnl_pct) %>%<% else %><.absent title={no_return_title()} says={no_return_sentence()} /><% end %></small></td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  attr(:value, :any, required: true)
  attr(:trade, :map, required: true)
  attr(:currency, :string, required: true)

  defp own(assigns) do
    ~H"""
    <%= Format.money(@value) %><small :if={@trade.currency_code != @currency} class="value-suffix"> <%= @trade.currency_code %></small>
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

  @doc """
  Why a trade's return a year is a dash (#984). Under 365 days of holding it is
  withheld by rule (ADR-0034 §2); a trade on no cost (#1142) has nothing to
  annualize; else no rate solves the trade's flows, a total loss among them.
  """
  @spec pa_absent_title(atom()) :: String.t()
  def pa_absent_title(:no_cost_basis), do: gettext("No annualized return: no cost basis")

  def pa_absent_title(:holding_period_under_365_days),
    do: gettext("Not annualized under one year of holding")

  def pa_absent_title(_reason),
    do: gettext("No annualized return: no rate solves this trade's flows")

  @doc "`pa_absent_title/1` as the clause a screen reader hears after the dash."
  @spec pa_absent_sentence(atom()) :: String.t()
  def pa_absent_sentence(:no_cost_basis), do: gettext("no annualized return, no cost basis")

  def pa_absent_sentence(:holding_period_under_365_days),
    do: gettext("not annualized, under one year of holding")

  def pa_absent_sentence(_reason),
    do: gettext("no annualized return, no rate solves this trade's flows")

  @doc "Why a trade on no cost has no percentage return (#1142)."
  @spec no_return_title() :: String.t()
  def no_return_title, do: gettext("No return: no cost basis")

  @doc "`no_return_title/0` as the clause a screen reader hears after the dash."
  @spec no_return_sentence() :: String.t()
  def no_return_sentence, do: gettext("no return, no cost basis")

  @doc """
  The colour of a realised figure, decided on the sign it is displayed with
  (`Format.displayed_sign/2`, `Format.displayed_percent_sign/1`): one that
  rounds to zero has no direction.
  """
  @spec sign_class(:positive | :negative | :zero | nil) :: String.t() | nil
  def sign_class(:positive), do: "is-positive"
  def sign_class(:negative), do: "is-negative"
  def sign_class(:zero), do: "is-flat"
  def sign_class(nil), do: nil

  defp reasons(%{excluded: %{by_reason: by_reason}}), do: by_reason
  defp reasons(_card), do: %{}

  defp unmatched?(%{unmatched_sells: %{count: count}}), do: count > 0
  defp unmatched?(_card), do: false

  defp empty(%{rows: [], excluded: %{count: 0}}), do: gettext("No closed sales booked yet.")
  defp empty(%{rows: []}), do: gettext("No closed trade has a result in the base currency.")
  defp empty(_card), do: nil
end
