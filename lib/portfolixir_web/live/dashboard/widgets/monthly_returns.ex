defmodule PortfolixirWeb.Dashboard.Widgets.MonthlyReturns do
  @moduledoc """
  The widget „Rendite je Monat“ `monthly_returns` (ADR-0063 §1; board
  `ux-design-2027-01-01-sprint45/01` ①): the return of each calendar month and
  year in one table. Its one read is `Portfolixir.Portfolios.Performance.
  for_view/2` with `calendar: true`, which `GET /api/v1/performance` and
  `GET /api/v1/views/:view_id/performance` answer, in the first portfolio's base
  currency, as the widgets beside it.

  **Its years are whole**, whatever period stands above, so it takes none
  (`period: :none`), and its foot says so. An L draws the newest six, „Zeile“
  and the full size every one.

  **Its switch** „% · €“ over the table turns the figures of the months between
  their return and their result. It is the page's, never stored. The table keeps its
  form, and a shade its strength: a fixed step in money would mean another thing
  in every depot, so both units are shaded by the month's return. The colour
  follows the sign of the figure shown, since money paid in or out can set the
  two apart: in money that of the amount in whole units, so that a month which
  reads 0,0 beside one of a million keeps its colour, all a narrow tile shows
  of it.

  **A year is one row at every width** (Sprint 46 W7; board
  `ux-design-2027-01-01-sprint46/01` ⑦). In a tile under 600 px twelve figures do
  not stand side by side in type one can read: the cells keep their colour, and a
  screen reader every figure. From there on a cell holds five characters, so from
  four figures on the amounts stand in thousands or millions, as the switch names
  them. It is one table in the browser's own fixed layout, and its width is asked
  of the dashboard: as a size container in a tile whose rows are its content's it
  was laid out again for each of them, 3 to 5 s in a dashboard of 19 widgets.

  **One month is read under the table**, at every width, its amount to the cent:
  the newest whole one until another is pressed or has the focus (the hook
  `MonthPick`, which the page's figures reach as `data-name` and `data-read`).
  The months are one stop of the Tab key, and the arrows lead from one to the
  next.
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
  @years_l 6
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
        read: newest(drawn),
        partial:
          for(
            year <- Enum.reverse(drawn),
            {month, %{partial: %{}}} <- Enum.sort(year.months),
            do: {year.year, month}
          )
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
      <div id={@id <> "-months"} class="months" phx-hook="MonthPick">
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="months-skeleton"></p>
        <p :if={@card && @years == []} class="hint" data-role="months-empty"><%= empty(@card) %></p>
        <%= if @years != [] do %>
          <div class="chart-view">
            <p class="chart-view__shows"><%= gettext("Color: the month's return") %></p>
            <Widget.tile_switch item={@key} label={gettext("Unit")} options={units(@card, @scale)} chosen={@unit} />
          </div>
          <.table id={@id <> "-table"} years={@years} card={@card} read={@read} scale={if @unit == "money", do: @scale} />
          <.reading years={@years} card={@card} read={@read} money?={@unit == "money"} />
          <p :if={@partial != []} class="months-partial" data-role="months-partial"><%= in_part(@partial) %></p>
        <% end %>
      </div>
      <:foot :if={@years != []}>
        <span class="widget-foot-parts" data-role="months-foot">
          <span class="widget-foot-parts__part"><%= gettext("whole years") %></span>
          <span :if={@earlier > 0} class="widget-foot-parts__part"><%= ngettext("%{count} earlier at full size", "%{count} earlier at full size", @earlier) %></span>
        </span>
      </:foot>
    </Widget.frame>
    """
  end

  defp empty(:error), do: gettext("Couldn't load the returns.")

  # Also true of an account whose currency has no stored rate at all.
  defp empty(%{base_currency: currency}),
    do: gettext("Nothing held yet that has a value in %{currency}.", currency: currency)

  # The newest month the days cover whole, which is read before one is chosen;
  # without one the newest of all.
  defp newest(years) do
    months =
      for year <- years,
          {month, %{result: %Decimal{}} = figures} <- Enum.sort(year.months, :desc),
          do: {figures.partial == nil, {year.year, month}}

    Enum.find_value(months, fn {whole?, month} -> whole? && month end) ||
      Enum.find_value(months, &elem(&1, 1))
  end

  # The first month of the walk and the running one, by their names.
  defp in_part([month]), do: gettext("Month in part: %{month}.", month: month_name(month))

  defp in_part(months),
    do:
      gettext("Months in part: %{first} and %{last}.",
        first: month_name(hd(months)),
        last: month_name(List.last(months))
      )

  defp month_name({year, month}), do: "#{ChartPlot.month_label(month)} #{year}"

  defp units(%{base_currency: currency}, scale),
    do: [{"percent", "%"}, {"money", amounts(scale, sign(currency))}]

  defp amounts({1, _places}, sign), do: sign
  defp amounts({1_000, _places}, sign), do: gettext("thousand %{currency}", currency: sign)
  defp amounts({1_000_000, _places}, sign), do: gettext("million %{currency}", currency: sign)

  defp sign("EUR"), do: "€"
  defp sign(code), do: code

  attr(:id, :string, required: true)
  attr(:years, :list, required: true)
  attr(:card, :map, required: true)
  attr(:read, :any, required: true, doc: "the month read under the table, `{year, month}`")
  attr(:scale, :any, required: true, doc: "nil in per cent, else `scale/1`'s")

  # A grid to a screen reader: its months take the focus.
  defp table(assigns) do
    ~H"""
    <table id={@id} class="months-table" role="grid" aria-readonly="true" aria-label={Widgets.title("monthly_returns")} data-role="months-table">
      <thead>
        <tr>
          <th scope="col" class="months-table__year"><span class="visually-hidden"><%= gettext("Calendar year") %></span></th>
          <th :for={month <- 1..12} scope="col"><span class="months-table__letter" aria-hidden="true"><%= String.first(ChartPlot.month_label(month)) %></span><span class="months-table__month"><%= ChartPlot.month_label(month) %></span></th>
          <th scope="col" class="months-table__total" data-role="months-total-head"><%= gettext("Year") %> <br /><%= unit(@scale, @card) %></th>
        </tr>
      </thead>
      <tbody>
        <tr :for={year <- @years}>
          <th scope="row" class="months-table__year" data-role="months-year"><%= year.year %></th>
          <.cell :for={month <- 1..12} month={{year.year, month}} figures={year.months[month]} card={@card} read?={@read == {year.year, month}} scale={@scale} />
          <td class={["months-table__total", sign_class(year, @scale)]} data-role="months-total" data-figure={is_nil(@scale) && "ratio"}><%= figure(year, @scale) %></td>
        </tr>
      </tbody>
    </table>
    """
  end

  attr(:years, :list, required: true)
  attr(:card, :map, required: true)
  attr(:read, :any, required: true)
  attr(:money?, :boolean, required: true)

  # The month that is read: the page's own until the hook puts another here.
  defp reading(%{read: {year, month}} = assigns) do
    figures = Enum.find(assigns.years, &(&1.year == year)).months[month]
    assigns = assign(assigns, :figures, figures)

    ~H"""
    <p class="months-reading" data-role="months-reading">
      <b data-read="name"><%= reading_name(@read, @figures) %></b>
      <span data-read="figure"><%= PrivacyMode.html(reading_figure(@figures, @card, @money?)) %></span>
    </p>
    """
  end

  defp reading(assigns), do: ~H""

  defp reading_name(month, %{partial: %{} = partial}),
    do: "#{month_name(month)}, #{days(partial)}"

  defp reading_name(month, _whole), do: month_name(month)

  defp reading_figure(%{result: nil}, _card, _money?), do: nothing_held()
  defp reading_figure(figures, card, true), do: exact(figures, card)
  defp reading_figure(%{return: nil}, _card, _money?), do: no_return()
  defp reading_figure(figures, _card, _money?), do: Format.signed_percentage(figures.return)

  defp exact(figures, card),
    do: "#{Format.signed_decimal(figures.result, 2)} #{card.base_currency}"

  attr(:month, :any, required: true, doc: "`{year, month}`")
  attr(:figures, :map, required: true)
  attr(:card, :map, required: true)
  attr(:read?, :boolean, required: true)
  attr(:scale, :any, required: true)

  defp cell(assigns) do
    assigns =
      assign(assigns, :state, state(assigns.figures, assigns.month, assigns.card, assigns.scale))

    ~H"""
    <td :if={@state == :outside} class="months-cell is-outside" data-role="months-cell" data-month={elem(@month, 1)}><span class="months-cell__figure" data-role="months-figure"></span></td>
    <td
      :if={@state != :outside}
      class={["months-cell", @state != :known && "is-missing"]}
      title={title(@figures, @month, @card)}
      tabindex={if @read?, do: 0, else: -1}
      aria-selected={to_string(@read?)}
      data-role="months-cell"
      data-month={elem(@month, 1)}
      data-step={if @state == :known, do: step(@figures, @scale)}
      data-name={reading_name(@month, @figures)}
      data-read={reading_figure(@figures, @card, @scale != nil)}
    ><span class="months-cell__figure" data-role="months-figure" data-figure={is_nil(@scale) && "ratio"}><%= shown(@state, @figures, @scale) %></span>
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
  defp shown(_no_figure, _figures, _scale), do: "–"

  defp spoken(:gap, _figures), do: nothing_held()
  defp spoken(:no_return, _figures), do: no_return()

  defp spoken(:known, %{partial: %{} = partial}),
    do: gettext("month in part, %{days}", days: days(partial))

  defp spoken(:known, _whole), do: nil

  # Both figures of the month, the money to the cent.
  defp title(figures, {year, month}, card) do
    parts =
      if figures.result,
        do: [
          reading_figure(figures, card, false),
          exact(figures, card),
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
  # the first in which the largest month keeps within five characters. With the
  # amounts hidden it tells nothing of their size.
  @scales [{1, 0, 1_000}, {1_000, 1, 100}, {1_000, 0, 1_000}]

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

  defp figure(%{return: %Decimal{} = return}, nil), do: Format.signed_percent(return)

  defp figure(%{result: %Decimal{} = result}, {1, 0}), do: Format.signed_whole_money(result)

  defp figure(%{result: %Decimal{} = result}, {by, places}),
    do: Format.signed_decimal(Decimal.div(result, by), places)

  defp figure(_none, _scale), do: "–"

  defp unit(nil, _card), do: "%"
  defp unit(scale, card), do: amounts(scale, sign(card.base_currency))

  defp displayed_sign(figures, nil), do: Format.displayed_percent_sign(figures.return)

  defp displayed_sign(figures, _scale), do: Format.displayed_sign(figures.result, 0)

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
end
