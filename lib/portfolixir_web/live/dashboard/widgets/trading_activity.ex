defmodule PortfolixirWeb.Dashboard.Widgets.TradingActivity do
  @moduledoc """
  The widget „Handelsaktivität“ `trading_activity` (ADR-0063 §2; board
  `ux-design-2027-01-01-sprint46/01` ⑧): what was bought and sold in each
  calendar month of the period. Its one read is `Portfolixir.Portfolios.
  TradingActivity.for_view/2`, which `GET /api/v1/trading_activity` and
  `GET /api/v1/views/:view_id/trading_activity` answer for the same parameters,
  in the first portfolio's base currency, as the widgets beside it.

  The buys stand over the zero line and the sells under it, on one scale
  (`ChartPlot.month_bars/1`), and their sums, which carry the bars' colors, are
  its legend. Its switch „Volumen · Anzahl“ turns both between what was booked
  and how many bookings there were; it is the page's, never stored. Always
  months, never weeks: a week's trades of one operator are mostly none.

  An M has its sums on one line; from an L on they are key figures with the
  fees and the taxes, and with the deliveries where there were any, and the line
  over the plot names what its axis is in beside the switch. „Zeile“ and the full
  size list the months with a trade too, to the cent. The newest
  bookings are not listed: a widget is one read, and the list where one is
  corrected is the page the foot leads to.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.TradingActivity
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @choices ~w(volume count)

  @doc "What its switch offers, the first the one it opens on."
  @spec choices() :: [String.t()]
  def choices, do: @choices

  @doc """
  The trades of the scope `view_id` (nil: Everything) over the dashboard period
  `period`, or `:error`. A view that vanished meanwhile reads Everything.
  """
  @spec read(integer() | nil, String.t()) :: map() | :error
  def read(view_id, period) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    view = view_id && Buckets.get_view(view_id)

    with {:ok, params} <- Widgets.source_params("trading_activity", period, Clock.today()),
         {:ok, term} <- PeriodParam.resolve(params),
         {:ok, activity} <-
           TradingActivity.for_view(view && view.id, period: term, base_currency: base_currency) do
      activity
    else
      _refused -> :error
    end
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")
  attr(:shown, :string, required: true, doc: "one of `choices/0`")
  attr(:scope_label, :string, default: nil)

  def widget(assigns) do
    full? = assigns.item.size == "row" or Map.get(assigns.item, :full, false)
    large? = full? or assigns.item.size == "L"
    traded? = traded?(assigns.card)

    assigns =
      assign(assigns,
        id: "dashboard-trading-activity" <> assigns.item.uid,
        key: Widget.full_key(assigns.item),
        traded?: traded?,
        large?: large?,
        full?: full?,
        per: if(large? and traded? and assigns.shown == "volume", do: per(assigns.card), else: 1)
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("trading_activity")}
      scope_label={@scope_label}
      action_href="/transactions"
      action_label={gettext("Edit transactions →")}
      action_role="trading-transactions"
    >
      <:info><%= gettext("A buy and a sell count at quantity times price, converted at the rate stored for the booking's own day. GET /api/v1/trading_activity with the period's parameters.") %></:info>
      <:info><%= gettext("Fees and taxes stand beside the sums and are in neither. Deliveries are counted apart; a split and a transfer between two depots do not appear.") %></:info>
      <:info><%= gettext("A trade without a rate for its day is counted and is in no sum.") %></:info>
      <:switch :if={not (@large? and @traded?)}>
        <Widget.tile_switch item={@key} label={gettext("Show")} options={options()} chosen={@shown} />
      </:switch>
      <div class="trading">
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="trading-skeleton"></p>
        <p :if={@card && not @traded?} class="hint" data-role="trading-empty"><%= empty(@card) %></p>
        <%= if @traded? do %>
          <p :if={not @large?} class="trading__sums">
            <span :for={side <- [:up, :down]} class="trading__sum" data-role="trading-sum"><span class={["chart-key", side_mark(side)]} aria-hidden="true"></span><%= side_word(side) %> <b class="num"><.sum card={@card} side={side} shown={@shown} /></b><%= if @shown == "volume", do: " " <> @card.base_currency %></span>
          </p>
          <.figures :if={@large?} card={@card} shown={@shown} />
          <div :if={@large?} class="chart-view">
            <p class="chart-view__shows"><%= shows(@card, @shown, @per) %></p>
            <Widget.tile_switch item={@key} label={gettext("Show")} options={options()} chosen={@shown} />
          </div>
          <div class="trading__plot" data-plot-slot>
            <ChartPlot.month_bars
              id={@id <> "-plot"}
              label={plot_label(@card)}
              unit={if @shown == "count", do: :count, else: :money}
              steps={if @large?, do: 4, else: 2}
              per={@per}
              months={Enum.map(@card.months, &plot_month(&1, @card, @shown))}
            />
          </div>
        <% end %>
        <p :if={@traded? and @large?} class="hint" data-role="trading-ways"><%= gettext("Buys upward, sells downward.") %></p>
        <.months_table :if={@traded? and @full?} id={@id <> "-months"} card={@card} />
      </div>
      <:warning :if={@traded? and @card.excluded.count > 0} role="trading-excluded"><%= excluded(@card.excluded) %></:warning>
    </Widget.frame>
    """
  end

  defp traded?(%{totals: totals}), do: trades?(totals)
  defp traded?(_no_answer), do: false

  defp trades?(figures), do: figures.buy_count + figures.sell_count > 0

  defp empty(:error), do: gettext("Couldn't load the trading activity.")
  defp empty(_no_trade), do: gettext("Nothing bought or sold in this period.")

  defp options,
    do: [
      {"volume", pgettext("trading activity", "Volume")},
      {"count", pgettext("trading activity", "Count")}
    ]

  defp side_word(:up), do: pgettext("trading activity", "Buys")
  defp side_word(:down), do: pgettext("trading activity", "Sells")

  defp side_mark(:up), do: "is-buy"
  defp side_mark(:down), do: "is-sell"

  defp figure(figures, :up, "volume"), do: figures.buys
  defp figure(figures, :down, "volume"), do: figures.sells
  defp figure(figures, :up, "count"), do: figures.buy_count
  defp figure(figures, :down, "count"), do: figures.sell_count

  attr(:card, :map, required: true)
  attr(:side, :atom, required: true)
  attr(:shown, :string, required: true)

  defp sum(assigns) do
    assigns = assign(assigns, :figure, figure(assigns.card.totals, assigns.side, assigns.shown))

    ~H"""
    <%= if @shown == "count" do %><%= @figure %><% else %><Figures.whole_amount value={@figure} /><% end %>
    """
  end

  attr(:card, :map, required: true)
  attr(:shown, :string, required: true)

  # Four, or six where anything was delivered: no line holds one alone.
  defp figures(assigns) do
    totals = assigns.card.totals

    assigns =
      assign(assigns,
        totals: totals,
        delivered?: totals.deliveries_in + totals.deliveries_out > 0
      )

    ~H"""
    <Figures.key_figures label={gettext("Buys, sells and costs")}>
      <:figure :for={side <- [:up, :down]} label={sum_label(side, @card, @shown)} mark={side_mark(side)} role="trading-sum"><.sum card={@card} side={side} shown={@shown} /></:figure>
      <:figure label={Format.head(gettext("Fees"), @card.base_currency)}><Figures.whole_amount value={@totals.fees} /></:figure>
      <:figure label={Format.head(gettext("Taxes"), @card.base_currency)}><Figures.whole_amount value={@totals.taxes} /></:figure>
      <:figure :if={@delivered?} label={gettext("Delivered in")}><%= @totals.deliveries_in %></:figure>
      <:figure :if={@delivered?} label={gettext("Delivered out")}><%= @totals.deliveries_out %></:figure>
    </Figures.key_figures>
    """
  end

  defp sum_label(side, _card, "count"), do: side_word(side)
  defp sum_label(side, card, "volume"), do: Format.head(side_word(side), card.base_currency)

  # What the axis's values are divided by, so that on a phone they leave the bars
  # the width.
  defp per(card) do
    largest =
      card.months |> Enum.flat_map(&[&1.buys, &1.sells]) |> Enum.reduce(&Decimal.max/2)

    Enum.find_value([{1_000_000, 1_000_000}, {10_000, 1_000}], 1, fn {from, per} ->
      if Decimal.compare(largest, from) != :lt, do: per
    end)
  end

  # What the bars are in, over the plot. Where the amounts are hidden it does not
  # say how large they are.
  defp shows(_card, "count", _per), do: gettext("Number per month")

  defp shows(%{base_currency: currency}, "volume", per) do
    unit =
      cond do
        PrivacyMode.on?() -> currency
        per == 1_000 -> gettext("thousand %{currency}", currency: currency)
        per == 1_000_000 -> gettext("million %{currency}", currency: currency)
        true -> currency
      end

    gettext("Per month, %{unit}", unit: unit)
  end

  defp excluded(%{count: count, currencies: currencies}) do
    ngettext(
      "%{count} transaction without an exchange rate (%{currencies})",
      "%{count} transactions without an exchange rate (%{currencies})",
      count,
      currencies: Enum.join(currencies, ", ")
    )
  end

  defp plot_label(card) do
    gettext("Buys and sells per month, %{from} to %{to}",
      from: Format.month(hd(card.months).month),
      to: Format.month(List.last(card.months).month)
    )
  end

  defp plot_month(month, card, shown) do
    %{
      month: month.month,
      up: Decimal.new(figure(month, :up, shown)),
      down: Decimal.new(figure(month, :down, shown)),
      title: month_title(month, card)
    }
  end

  # Both figures of both sides, whichever is drawn. A tooltip is text alone,
  # which the privacy mode's bar is not: it keeps the number of trades there
  # and names no volume, as the years' bars do.
  defp month_title(month, card) do
    sides =
      for side <- [:up, :down] do
        volume =
          if PrivacyMode.on?(),
            do: "",
            else: "#{Format.money(figure(month, side, "volume"))} #{card.base_currency} "

        "#{side_word(side)} #{volume}(#{figure(month, side, "count")})"
      end

    days =
      if month.partial,
        do: [
          gettext("%{days} of %{days_in_month} days",
            days: month.partial.days,
            days_in_month: month.partial.days_in_month
          )
        ],
        else: []

    Format.month(month.month) <> ": " <> Enum.join(sides ++ days, ", ")
  end

  attr(:id, :string, required: true)
  attr(:card, :map, required: true)

  # The plot draws every month; a row of dashes would only make the table long.
  defp months_table(assigns) do
    {listed, left_out} = Enum.split_with(assigns.card.months, &trades?/1)

    assigns =
      assign(assigns,
        listed: Enum.reverse(listed),
        left_out: length(left_out),
        columns: columns(assigns.card)
      )

    ~H"""
    <details id={@id} class="perf-table-disclosure" phx-hook="DisclosureState">
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= gettext("Data as table") %>
      </summary>
      <div data-role="trading-table">
        <Figures.entries
          id={@id <> "-months"}
          label={gettext("Buys and sells per month")}
          name_label={gettext("Month")}
          entries={@listed}
          entry_id={&"#{&1.month.year}-#{&1.month.month}"}
          name={&Format.month(&1.month)}
          table_from={table_from(@listed, @columns)}
        >
          <:column :let={month} :for={{label, key} <- @columns} label={label} lead={key == :buys}><.cell value={Map.fetch!(month, key)} /></:column>
        </Figures.entries>
      </div>
      <p :if={@left_out > 0} class="hint" data-role="trading-left-out"><%= ngettext("%{count} month without a trade is not listed", "%{count} months without a trade are not listed", @left_out) %></p>
    </details>
    """
  end

  defp columns(card) do
    [
      {in_currency(side_word(:up), card), :buys},
      {in_currency(side_word(:down), card), :sells},
      {gettext("Number of buys"), :buy_count},
      {gettext("Number of sells"), :sell_count},
      {in_currency(gettext("Fees"), card), :fees},
      {in_currency(gettext("Taxes"), card), :taxes}
    ]
  end

  # Each column is as wide as its widest figure or its head's longest word.
  defp table_from(months, columns) do
    for {label, key} <- columns do
      months
      |> Enum.map(&figure_width(Map.fetch!(&1, key)))
      |> Enum.max(fn -> 0 end)
      |> max(Figures.words_width(label))
    end
    |> Figures.table_from()
  end

  defp figure_width(count) when is_integer(count),
    do: Figures.figure_width(Decimal.new(count), 0, plain: true)

  defp figure_width(amount), do: Figures.figure_width(amount, 2)

  attr(:value, :any, required: true)

  # A zero is a dash, as in the sections of „Cashflow“.
  defp cell(assigns) do
    ~H"""
    <%= if zero?(@value) do %><span class="matrix-zero">–</span><% else %><%= cell_text(@value) %><% end %>
    """
  end

  defp zero?(count) when is_integer(count), do: count == 0
  defp zero?(amount), do: Format.displayed_sign(amount, 2) == :zero

  defp cell_text(count) when is_integer(count), do: count
  defp cell_text(amount), do: Format.money(amount)

  defp in_currency(word, card), do: Format.head(word, card.base_currency)
end
