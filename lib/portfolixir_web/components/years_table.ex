defmodule PortfolixirWeb.Components.YearsTable do
  @moduledoc """
  „Jahre, aufklappbar“ (ADR-0062's second amendment of 2027-01-01, point 2;
  board `ux-design-2027-01-01-sprint45/02`; #1611): a table of years by
  months as a table of years. A row is a year, the newest first, or a month
  under the year that is open, from January on; a column is a series of the
  read. Beside the table, or above it in a narrow tile, a plot draws the same
  rows: a slot per year, or the twelve months of the open year.

  The caller hands over the rows of its read (`%{year:, cells:, months:}`,
  one `Decimal` per series) and the series with the way the plot draws each:

    * `:up`, a bar on the zero line, each on the one before it (a negative
      amount, a refunded tax, goes under the line);
    * `:down`, a bar under the line, for what left (a withdrawal);
    * `:mark`, a stroke at its height (the net of the two);
    * `:signed`, a bar in the gain or the loss colour;
    * `nil`, a column of the table alone (a sum the bars already show).

  A bar is a wash with an edge in its full colour at its free end (the chart
  language's rule 2: a year's bar is a large area, no small mark).

  The last column is the row's sum. It is a table at every width, each head
  with the currency, its amounts whole (`Figures.whole_amount/1`): the exact
  one is the tooltip, and the open year and its months are drawn to the cent
  (DESIGN.md → Figures: one set of rules). `brief` leaves a phone a year's sum
  alone until a year is open. From a million on its cents do not fit a phone's
  column: `data-long` keeps the amounts whole there.

  **A month without a booking shows a dash**, and so does a part of a year
  that has none; the sum of two bookings that cancel out stays 0,00. A year
  none of whose bookings could be converted carries `:no_sum`, the words why:
  its sum is a dash that says them (#1293).

  Which year is open is the page's state, not the dashboard's: the button
  sends `years_toggle` with the item and the year, and the page keeps what
  `toggle/3` answers. Nothing is stored.

  In the privacy mode every amount is the bar, the axis has no values, the
  bars' tooltips name no amount, and the bars keep their heights.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Components.ChartAxis
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.PrivacyMode

  # The box the bars are drawn in, stretched to the plot's area.
  @box 1000
  # A bar's share of its slot; the net's stroke is wider, so it stands out
  # of the bar it lies on.
  @bar 0.6
  @mark 0.8
  # About this many hairlines, and the most years named under the plot: on a
  # phone it is 240 px wide beside values of seven digits.
  @y_ticks 4
  @x_names 6
  # From here on an amount with its cents takes more than a phone's column.
  @long Decimal.new(1_000_000)

  @type row :: %{
          required(:year) => integer(),
          optional(:no_sum) => String.t(),
          required(:cells) => [Decimal.t()],
          required(:months) => %{required(1..12) => [Decimal.t()]}
        }

  @doc """
  The year that is open after a click on `value`: the clicked one, none where
  it was the open one, and the one before where `value` is no year of `rows`.
  """
  @spec toggle(integer() | nil, term(), [row()]) :: integer() | nil
  def toggle(open, value, rows) do
    case LiveParam.year(value) do
      nil -> open
      ^open -> nil
      year -> if Enum.any?(rows, &(&1.year == year)), do: year, else: open
    end
  end

  attr(:id, :string, required: true)
  attr(:item, :string, required: true, doc: "whose table this is, sent with the toggle")
  attr(:label, :string, required: true, doc: "what the rows are, for the plot's name")
  attr(:rows, :list, required: true, doc: "`t:row/0`, the newest year first")

  attr(:series, :list,
    required: true,
    doc: "the columns, the sum last: `%{key:, label:, draw:}`"
  )

  attr(:open, :integer, default: nil)
  attr(:currency, :string, required: true)

  attr(:brief, :boolean,
    default: false,
    doc: "whether a phone shows a year's sum alone until a year is open"
  )

  def years(assigns) do
    open = Enum.find(assigns.rows, &(&1.year == assigns.open))

    assigns =
      assign(assigns,
        open: open && open.year,
        signed?: Enum.any?(assigns.series, &(&1.draw == :signed)),
        sum: List.last(assigns.series),
        long?: open != nil and long?(open),
        plot: plot(assigns.rows, open, assigns.series)
      )

    ~H"""
    <div id={@id} class="years-block" data-role="years" data-open={@open} data-brief={@brief}>
      <div class="years">
        <div class="years-plot">
          <div class="years-plot__head">
            <strong data-role="years-plot-title"><%= if @open, do: gettext("%{year} by month", year: @open), else: gettext("By year") %></strong>
            <ul class="years-plot__legend">
              <li :for={{paint, label} <- legend(@series)}>
                <span class={["years-plot__swatch", paint]} aria-hidden="true"></span><%= label %>
              </li>
            </ul>
          </div>
          <div class="years-plot__slot">
            <ChartPlot.frame
              id={@id <> "-plot"}
              label={plot_name(@label, @rows, @open)}
              chart="years"
              ticks={@plot.ticks}
              names={@plot.names}
            >
              <rect
                :for={bar <- @plot.bars}
                class={["years-plot__bar", bar.paint]}
                x={bar.x}
                y={bar.y}
                width={bar.width}
                height={bar.height}
                data-at={bar.at}
                data-series={bar.series}
              ><title><%= bar.title %></title></rect>
              <line
                :for={bar <- @plot.bars}
                class={["years-plot__edge", bar.paint]}
                x1={bar.x}
                x2={bar.x2}
                y1={bar.end}
                y2={bar.end}
              />
              <line
                :for={mark <- @plot.marks}
                class="years-plot__mark"
                x1={mark.x1}
                x2={mark.x2}
                y1={mark.y}
                y2={mark.y}
                data-at={mark.at}
                data-series={mark.series}
              ><title><%= mark.title %></title></line>
            </ChartPlot.frame>
          </div>
        </div>

        <div class="data-table-wrapper years__table">
          <table class="data-table years-table" data-role="years-table" data-long={@long?}>
            <thead>
              <tr>
                <th scope="col"><%= gettext("Year") %></th>
                <th
                  :for={series <- @series}
                  scope="col"
                  class={["num", series != @sum && "years-table__part"]}
                ><%= series.label <> " " <> @currency %></th>
              </tr>
            </thead>
            <%= for row <- @rows do %>
              <tbody>
                <tr class={row.year == @open && "is-open"} data-year={row.year}>
                  <th scope="row">
                    <button
                      type="button"
                      class="years-table__toggle"
                      phx-click="years_toggle"
                      phx-value-item={@item}
                      phx-value-year={row.year}
                      aria-expanded={to_string(row.year == @open)}
                      aria-controls={row.year == @open && months_id(@id, row.year)}
                    ><AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" /><%= row.year %></button>
                  </th>
                  <.cells cells={row.cells} signed?={@signed?} year? exact?={row.year == @open} no_sum={row[:no_sum]} />
                </tr>
              </tbody>
              <tbody :if={row.year == @open} id={months_id(@id, row.year)} class="years-table__months">
                <tr :for={month <- 1..12} data-month={month}>
                  <th scope="row"><%= ChartPlot.month_label(month) %></th>
                  <.cells cells={row.months[month]} signed?={@signed?} exact? />
                </tr>
              </tbody>
            <% end %>
          </table>
        </div>
      </div>
    </div>
    """
  end

  defp months_id(id, year), do: "#{id}-months-#{year}"

  defp long?(%{cells: cells, months: months}) do
    [cells | Map.values(months)]
    |> Enum.concat()
    |> Enum.any?(&(Decimal.compare(Decimal.abs(&1), @long) != :lt))
  end

  attr(:cells, :list, required: true)
  attr(:signed?, :boolean, required: true)
  attr(:year?, :boolean, default: false)
  attr(:exact?, :boolean, default: false, doc: "whether the row is drawn to the cent")
  attr(:no_sum, :string, default: nil)

  # A row's figures. A part that reads zero is a dash, and so is the sum of a
  # month none of whose parts has a figure; a year's sum is always a figure,
  # because a read lists no year without a booking.
  defp cells(assigns) do
    {parts, [sum]} = Enum.split(assigns.cells, -1)
    blank? = not assigns.year? and Enum.all?(assigns.cells, &zero?/1)
    tone = if assigns.signed?, do: sign_class(sum, if(assigns.exact?, do: 2, else: 0))
    assigns = assign(assigns, parts: parts, sum: sum, blank?: blank?, tone: tone)

    ~H"""
    <td :for={value <- @parts} class="num years-table__part"><.figure value={value} dash?={zero?(value)} /></td>
    <td class={["num", "years-table__sum", @tone]}><%= if @no_sum do %><span class="matrix-zero" title={@no_sum}>–<span class="visually-hidden"> <%= @no_sum %></span></span><% else %><.figure value={@sum} dash?={@blank?} signed?={@signed?} /><% end %></td>
    """
  end

  attr(:value, :any, required: true)
  attr(:dash?, :boolean, required: true)
  attr(:signed?, :boolean, default: false)

  defp figure(%{dash?: true} = assigns), do: ~H|<span class="matrix-zero">–</span>|
  defp figure(assigns), do: ~H|<Figures.whole_amount value={@value} signed={@signed?} />|

  # Zero as it is displayed (#1149): 0,004 is the dash too, never "0,00".
  defp zero?(value), do: Format.displayed_sign(value, 2) == :zero

  defp sign_class(value, places) do
    case Format.displayed_sign(value, places) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end

  # -- the plot -----------------------------------------------------------------

  defp plot_name(label, rows, nil) do
    {first, last} = rows |> Enum.map(& &1.year) |> Enum.min_max()
    gettext("%{name} by year, %{first} to %{last}", name: label, first: first, last: last)
  end

  defp plot_name(label, _rows, year),
    do: gettext("%{name} by month, %{year}", name: label, year: year)

  defp legend(series) do
    Enum.flat_map(painted(series), fn
      {%{draw: :signed}, _paint} ->
        [
          {"is-gain", pgettext("realized result", "Gain")},
          {"is-loss", pgettext("realized result", "Loss")}
        ]

      {series, paint} ->
        [{paint, series.label}]
    end)
  end

  # Each drawn series with its paint: the first bar in the language's series
  # colour, the second in its quiet one, the stroke in the text's.
  defp painted(series) do
    {marks, bars} = series |> Enum.filter(& &1.draw) |> Enum.split_with(&(&1.draw == :mark))

    Enum.zip(bars, ["is-one", "is-two"]) ++ Enum.map(marks, &{&1, "is-mark"})
  end

  defp plot(rows, open, series) do
    slots = slots(rows, open)
    at = Map.new(Enum.with_index(series), fn {series, index} -> {series.key, index} end)
    drawn = Enum.map(slots, &drawn(&1, painted(series), at))
    values = Enum.flat_map(drawn, fn parts -> Enum.flat_map(parts, &[&1.from, &1.to]) end)
    {lo, hi, {ticks, step}} = axis(values)
    y = fn value -> (hi - value) / (hi - lo) * @box end
    width = @box / max(length(slots), 1)

    parts = for {parts, index} <- Enum.with_index(drawn), part <- parts, do: {part, index * width}
    {marks, bars} = Enum.split_with(parts, fn {part, _x} -> part.draw == :mark end)

    %{
      ticks: Enum.map(ticks, &tick(&1, step, y)),
      names: names(slots),
      bars: Enum.map(bars, &bar(&1, width, y)),
      marks: Enum.map(marks, &mark(&1, width, y))
    }
  end

  # Every year from the first to the last has a slot, one without a booking an
  # empty one, so the axis never skips time; an open year has its months.
  defp slots(rows, nil) do
    by_year = Map.new(rows, &{&1.year, &1.cells})
    {first, last} = by_year |> Map.keys() |> Enum.min_max()
    step = ceil((last - first + 1) / @x_names)

    for year <- first..last do
      %{
        at: year,
        name: if(rem(last - year, step) == 0, do: {Integer.to_string(year), ""}),
        long: Integer.to_string(year),
        cells: Map.get(by_year, year)
      }
    end
  end

  # A month's name in two parts: where twelve of them do not fit, the browser
  # keeps the first letter (`app.css`).
  defp slots(_rows, %{year: year, months: months}) do
    for month <- 1..12 do
      label = ChartPlot.month_label(month)

      %{
        at: month,
        name: String.split_at(label, 1),
        long: "#{label} #{year}",
        cells: months[month]
      }
    end
  end

  # The parts of a slot, each from a value to a value: the bars of one
  # direction on each other.
  defp drawn(%{cells: nil}, _painted, _at), do: []

  defp drawn(slot, painted, at) do
    {parts, _ends} =
      Enum.map_reduce(painted, {0.0, 0.0}, fn {series, paint}, {up, down} ->
        value = Enum.at(slot.cells, at[series.key])
        height = Decimal.to_float(value) * if(series.draw == :down, do: -1, else: 1)
        part = %{slot: slot, series: series, draw: series.draw, paint: paint, value: value}

        cond do
          series.draw == :mark -> {Map.merge(part, %{from: height, to: height}), {up, down}}
          height >= 0 -> {Map.merge(part, %{from: up, to: up + height}), {up + height, down}}
          true -> {Map.merge(part, %{from: down, to: down + height}), {up, down + height}}
        end
      end)

    empty? = Enum.all?(slot.cells, &zero?/1)
    Enum.reject(parts, &(zero?(&1.value) and (&1.draw != :mark or empty?)))
  end

  # The axis reaches zero, and a plot without a single amount has one step
  # over it rather than one on each side.
  defp axis([]), do: ChartAxis.plot_ticks(0, 1, count: 1)

  defp axis(values),
    do: ChartAxis.plot_ticks(Enum.min(values), Enum.max(values), from_zero: true, count: @y_ticks)

  defp tick(value, step, y) do
    text =
      if PrivacyMode.on?(),
        do: "",
        else: value |> Decimal.from_float() |> Format.plain_decimal(ChartAxis.places(step))

    %{y: y.(value), text: text, zero: value == 0}
  end

  defp names(slots) do
    for {%{name: {text, rest}}, index} <- Enum.with_index(slots) do
      %{at: (index + 0.5) / length(slots) * 100, text: text, rest: rest}
    end
  end

  defp bar({part, x}, width, y) do
    {top, foot} = {y.(max(part.from, part.to)), y.(min(part.from, part.to))}

    Map.merge(named(part), %{
      paint: if(part.draw == :signed, do: gain_or_loss(part.value), else: part.paint),
      x: coord(x + width * (1 - @bar) / 2),
      x2: coord(x + width * (1 + @bar) / 2),
      width: coord(width * @bar),
      y: coord(top),
      height: coord(foot - top),
      # The end away from the zero line, where the edge stands.
      end: coord(y.(part.to))
    })
  end

  defp mark({part, x}, width, y) do
    Map.merge(named(part), %{
      x1: coord(x + width * (1 - @mark) / 2),
      x2: coord(x + width * (1 + @mark) / 2),
      y: coord(y.(part.to))
    })
  end

  defp gain_or_loss(value), do: if(Decimal.negative?(value), do: "is-loss", else: "is-gain")

  # A bar's tooltip is text alone, which the privacy mode's bar is not: it
  # keeps the slot and the series there and names no amount.
  defp named(%{slot: slot, series: series, value: value}) do
    amount = if PrivacyMode.on?(), do: "", else: ": #{Format.money(value)}"
    %{at: slot.at, series: series.key, title: "#{slot.long} · #{series.label}#{amount}"}
  end

  defp coord(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2)
end
