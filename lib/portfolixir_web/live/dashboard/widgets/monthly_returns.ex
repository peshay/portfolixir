defmodule PortfolixirWeb.Dashboard.Widgets.MonthlyReturns do
  @moduledoc """
  The widget „Rendite je Monat“ `monthly_returns` (ADR-0063 §1; board
  `ux-design-2027-01-01-sprint45/01` ①): the return of each calendar month and
  year in one table. Its one read is `Portfolixir.Portfolios.Performance.
  for_view/2` with `calendar: true`, which `GET /api/v1/performance` and
  `GET /api/v1/views/:view_id/performance` answer, in the first portfolio's base
  currency, as the widgets beside it.

  **Its years are whole**, whatever period stands above, so it takes none
  (`period: :none`), and its foot says so. An L draws the newest four, „Zeile“
  and the full size every one.

  **Its switch** „in % · in €“ turns the figures of the months between their
  return and their result. It is the page's, never stored. The table keeps its
  form, and a shade its strength: a fixed step in money would mean another thing
  in every depot, so both units are shaded by the month's return. The colour
  follows the sign of the figure shown, since money paid in or out can set the
  two apart.

  **One table, two forms** (`app.css`, the block `S45 H4`): a row a year where
  twelve columns fit, else a year as two rows of six months under or beside its
  own figure. A cell holds six characters, so the amounts are whole ones, and
  from five figures on all of them stand in thousands or millions, as the switch
  names them; a cell's tooltip has them to the cent.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @choices ~w(percent money)
  # The years an L's height holds (test/browser/dashboard_months.js).
  @years_l 4
  # The steps of a shade: a month's return in per cent, as displayed, up to each
  # of these, and above the last.
  @steps Enum.map([1, 2, 4, 6, 10], &Decimal.new/1)

  @doc "What its switch offers, the first the one it opens on."
  @spec choices() :: [String.t()]
  def choices, do: @choices

  @doc """
  The months of the scope `view_id` (nil: Everything) with the currency their
  results are in and whether value without an exchange rate is in them
  (`KeyFigures.unrated_value?/1`), or `:error`. A view that vanished meanwhile
  reads Everything.
  """
  @spec read(integer() | nil) :: map() | :error
  def read(view_id) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    view = view_id && Buckets.get_view(view_id)

    case Performance.for_view(view && view.id, calendar: true, base_currency: base_currency) do
      {:ok, %{calendar: calendar} = performance} ->
        calendar
        |> Map.take([:start_date, :end_date, :years])
        |> Map.put(:base_currency, base_currency)
        |> Map.put(:unrated?, KeyFigures.unrated_value?(performance))

      {:error, _refused} ->
        :error
    end
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:unit, :string, required: true, doc: "one of `choices/0`")
  attr(:scope_label, :string, default: nil)

  def widget(assigns) do
    years = if is_map(assigns.card), do: assigns.card.years, else: []

    drawn =
      if assigns.item.size == "L" and not Map.get(assigns.item, :full, false),
        do: Enum.take(years, @years_l),
        else: years

    assigns =
      assign(assigns,
        id: "dashboard-monthly-returns" <> assigns.item.uid,
        key: Widget.full_key(assigns.item),
        years: drawn,
        earlier: length(years) - length(drawn),
        scale: scale(drawn),
        partial?: Enum.any?(drawn, fn year -> Enum.any?(year.months, &partial?/1) end)
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("monthly_returns")}
      scope_label={@scope_label}
    >
      <:info><%= gettext("Each cell is the time-weighted return of a calendar month, from the close before its first day to the close of its last, out of the walk “Performance” draws. Money paid in or out moves it neither way. GET /api/v1/performance with calendar=true.") %></:info>
      <:info><%= gettext("The year's return is the product of its months, never their sum. In money a month is its end value less its start value less what was paid in and out, and the year their sum.") %></:info>
      <:info><%= gettext("The shade follows the month's return in both units: up to 1, 2, 4, 6 and 10%, and above. A month in which nothing was held is a gap, not 0.") %></:info>
      <:info :if={is_map(@card) && @card[:unrated?]}><%= KeyFigures.unrated_value_rule() %></:info>
      <:warning :if={is_map(@card) && @card[:unrated?]} role="months-unrated">
        <span title={KeyFigures.unrated_value_rule()}><%= gettext("Not all in the total") %></span>
      </:warning>
      <:switch>
        <Widget.tile_switch item={@key} label={gettext("Unit")} options={units(@card, @scale)} chosen={@unit} />
      </:switch>
      <div class="months">
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="months-skeleton"></p>
        <p :if={@card && @years == []} class="hint" data-role="months-empty"><%= empty(@card) %></p>
        <.table :if={@years != []} id={@id <> "-table"} years={@years} card={@card} scale={if @unit == "money", do: @scale} />
      </div>
      <:foot :if={@years != []}>
        <span class="widget-foot-parts" data-role="months-foot">
          <span class="widget-foot-parts__part"><%= gettext("whole years") %></span>
          <span :if={@earlier > 0} class="widget-foot-parts__part"><%= ngettext("%{count} earlier at full size", "%{count} earlier at full size", @earlier) %></span>
          <span :if={@partial?} class="widget-foot-parts__part"><%= gettext("* month in part") %></span>
        </span>
      </:foot>
    </Widget.frame>
    """
  end

  defp empty(:error), do: gettext("Couldn't load the returns.")

  # Also true of an account whose currency has no stored rate at all.
  defp empty(%{base_currency: currency}),
    do: gettext("Nothing held yet that has a value in %{currency}.", currency: currency)

  defp partial?({_month, %{partial: partial}}), do: partial != nil

  # Until the read has landed the money is the base currency most depots have.
  defp units(%{base_currency: currency}, scale),
    do: [
      {"percent", pgettext("monthly returns", "in %")},
      {"money", amounts(scale, sign(currency))}
    ]

  defp units(_no_answer, scale), do: units(%{base_currency: "EUR"}, scale)

  defp amounts({1, _places}, sign), do: gettext("in %{currency}", currency: sign)
  defp amounts({1_000, _places}, sign), do: gettext("in thousand %{currency}", currency: sign)
  defp amounts({1_000_000, _places}, sign), do: gettext("in million %{currency}", currency: sign)

  defp sign("EUR"), do: "€"
  defp sign(code), do: code

  attr(:id, :string, required: true)
  attr(:years, :list, required: true)
  attr(:card, :map, required: true)
  attr(:scale, :any, required: true, doc: "nil in per cent, else `scale/1`'s")

  # The roles are written out, because the narrow form lays the rows out as
  # grids, and a browser then drops the table's own.
  defp table(assigns) do
    ~H"""
    <table id={@id} class="months-table" role="table" aria-label={Widgets.title("monthly_returns")} data-role="months-table">
      <thead role="rowgroup">
        <tr role="row">
          <th scope="col" role="columnheader" class="months-table__year"><span class="visually-hidden"><%= gettext("Calendar year") %></span></th>
          <th :for={month <- 1..12} scope="col" role="columnheader"><%= ChartPlot.month_label(month) %></th>
          <th scope="col" role="columnheader" class="months-table__total"><%= gettext("Year") %></th>
        </tr>
      </thead>
      <tbody role="rowgroup">
        <tr :for={year <- @years} role="row" data-halves={halves(year, @card)}>
          <th scope="row" role="rowheader" class="months-table__year" data-role="months-year"><%= year.year %></th>
          <.cell :for={month <- 1..12} year={year.year} month={month} figures={year.months[month]} card={@card} scale={@scale} />
          <td role="cell" class={["months-table__total", sign_class(year, @scale)]} data-role="months-total"><%= total(year, @scale) %><%= if known?(year, @scale), do: currency(@scale, @card) %></td>
        </tr>
      </tbody>
    </table>
    """
  end

  attr(:year, :integer, required: true)
  attr(:month, :integer, required: true)
  attr(:figures, :map, required: true)
  attr(:card, :map, required: true)
  attr(:scale, :any, required: true)

  defp cell(assigns) do
    month = {assigns.year, assigns.month}

    assigns =
      assign(assigns,
        state: state(assigns.figures, month, assigns.card, assigns.scale),
        title: title(assigns.figures, month, assigns.card)
      )

    ~H"""
    <td
      role="cell"
      class={["months-cell", @state != :known && "is-missing"]}
      title={if @state != :outside, do: @title}
      data-role="months-cell"
      data-month={@month}
      data-half={if @month > 6, do: 2, else: 1}
      data-step={if @state == :known, do: step(@figures, @scale)}
    ><span class="months-cell__name" aria-hidden="true"><%= ChartPlot.month_label(@month) %><span :if={@figures.partial}>*</span></span>
      <span class="months-cell__figure" data-role="months-figure" data-figure={is_nil(@scale) && "ratio"}><%= shown(@state, @figures, @scale) %></span><span :if={@figures.partial} class="months-cell__mark" aria-hidden="true">*</span>
      <span :if={spoken(@state, @figures)} class="visually-hidden"><%= spoken(@state, @figures) %></span></td>
    """
  end

  # What a cell holds: a figure, `:outside` the days the table covers, `:gap`
  # where nothing was held, or `:no_return`.
  defp state(figures, month, card, scale) do
    cond do
      month > month_of(card.end_date) or month < month_of(card.start_date) -> :outside
      is_nil(figures.result) -> :gap
      is_nil(scale) and is_nil(figures.return) -> :no_return
      true -> :known
    end
  end

  defp month_of(date), do: {date.year, date.month}

  defp shown(:known, figures, scale), do: figure(figures, scale)
  defp shown(:outside, _figures, _scale), do: nil
  defp shown(_no_figure, _figures, _scale), do: "–"

  defp spoken(:gap, _figures), do: nothing_held()
  defp spoken(:no_return, _figures), do: no_return()
  defp spoken(:outside, _figures), do: nil

  defp spoken(:known, %{partial: %{} = partial}),
    do: gettext("month in part, %{days}", days: days(partial))

  defp spoken(:known, _whole), do: nil

  # Both figures of the month, the money to the cent.
  defp title(figures, {year, month}, card) do
    parts =
      if figures.result,
        do: [
          if(figures.return,
            do: Format.signed_percentage(figures.return),
            else: no_return()
          ),
          "#{Format.signed_decimal(figures.result, 2)} #{card.base_currency}",
          figures.partial && days(figures.partial)
        ],
        else: [nothing_held()]

    Format.month(Date.new!(year, month, 1)) <>
      ": " <> (parts |> Enum.filter(& &1) |> Enum.join(", "))
  end

  defp days(partial),
    do:
      gettext("%{days} of %{days_in_month} days",
        days: partial.days,
        days_in_month: partial.days_in_month
      )

  defp nothing_held, do: gettext("nothing held")
  defp no_return, do: gettext("no return: nothing was invested to measure it against")

  # The form of every amount of the table: what it is divided by and its places,
  # the first in which the largest month keeps within six characters. With the
  # amounts hidden it tells nothing of their size.
  @scales [{1, 0, 10_000}, {1_000, 1, 1_000}, {1_000, 0, 10_000}]

  defp scale(years) do
    largest =
      for(
        %{months: months} <- years,
        {_month, %{result: %Decimal{} = result}} <- months,
        do: Decimal.abs(result)
      )
      |> Enum.max(Decimal, fn -> Decimal.new(0) end)

    fits? = fn {by, places, below} ->
      largest |> Decimal.div(by) |> Decimal.round(places) |> Decimal.lt?(below)
    end

    if PrivacyMode.on?(),
      do: {1, 0},
      else: @scales |> Enum.find({1_000_000, 1, nil}, fits?) |> Tuple.delete_at(2)
  end

  defp known?(figures, nil), do: figures.return != nil
  defp known?(figures, _scale), do: figures.result != nil

  defp figure(%{return: %Decimal{} = return}, nil), do: Format.signed_percent(return)

  defp figure(%{result: %Decimal{} = result}, {by, places}),
    do: Format.signed_decimal(Decimal.div(result, by), places)

  defp figure(_none, _scale), do: "–"

  # A year's figure is the table's only one with its unit. An amount in thousands
  # carries no currency of its own; the switch names both.
  defp total(%{return: %Decimal{} = return}, nil), do: Format.signed_percentage(return)
  defp total(year, scale), do: figure(year, scale)

  defp currency({1, _places}, card), do: " " <> sign(card.base_currency)
  defp currency(_percent_or_thousands, _card), do: nil

  defp displayed_sign(figures, nil), do: Format.displayed_percent_sign(figures.return)

  defp displayed_sign(%{result: nil}, _scale), do: nil

  defp displayed_sign(figures, {by, places}),
    do: Format.displayed_sign(Decimal.div(figures.result, by), places)

  defp sign_class(year, scale) do
    case displayed_sign(year, scale) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end

  defp step(%{return: nil}, _scale), do: nil

  defp step(%{return: return} = figures, scale) do
    percent = return |> Decimal.mult(100) |> Decimal.round(1) |> Decimal.abs()
    strength = Enum.count(@steps, &Decimal.gt?(percent, &1)) + 1

    case displayed_sign(figures, scale) do
      _sign when percent.coef == 0 -> nil
      :positive -> "rise-#{strength}"
      :negative -> "fall-#{strength}"
      _zero -> nil
    end
  end

  # The halves of the year that hold a month of the table: where a year is two
  # rows, one that holds none is not drawn.
  defp halves(%{year: year}, card) do
    cond do
      {year, 6} < month_of(card.start_date) -> "2"
      {year, 7} > month_of(card.end_date) -> "1"
      true -> nil
    end
  end
end
