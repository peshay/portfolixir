defmodule PortfolixirWeb.Components.ChartPlot do
  @moduledoc """
  The one plot a widget draws a course on (ADR-0062's amendment of
  2026-12-08, point 1; board 02 A of
  `design-language/mockups/ux-design-2026-12-08-sprint38/`; Sprint 38 K1).

  The chart language's eight rules, as this component keeps them:

    1. **A course** is one line in the accent colour (`--chart-series`)
       over an area that fades from `--chart-area-top` at the line to
       nothing at the plot's foot, with a dot on its last value.
    3. **A marked span** (`spans`) is a wash (`--chart-span-wash`, a
       running one `--chart-span-running-wash`, a pale one the two pale
       strengths) with an edge at its start
       and its end; an estimated one is dashed. Every span is named in the
       caller's legend; a span the caller gives a `label` also has its
       name in a row above the plot, from its start to the next named
       span's start or its own end, and the browser draws it only where it
       fits that room whole (`phx-hook="PlotSpanLabels"`, Sprint 38 K4):
       a name never stands cut, across an edge or over another.
    4. **Horizontal hairlines at round values** (`ChartAxis.plot_ticks/3`),
       their values outside the plot, in a gutter at its left.
    5. **Type** is the interface's at 12 px with tabular figures in a
       text colour: every value and date is HTML text beside and under the
       plot, never SVG text, so it never scales.
    7. **One role, one token**: every colour and opacity the plot draws
       with is a `--chart-*` token in `app.css`, between the chart
       language's markers; `chart_language_css_test.exs` pins it.
    8. **A plot fills its slot**: the geometry is drawn in a 1000 × 1000
       box stretched to the plot's area (`preserveAspectRatio="none"`)
       with non-scaling strokes, and the area is as tall as the slot the
       caller gives it (`height: 100%` of a body slot).

  Rules 2 and 6 (a part's wash, a signed bar) are the stacked chart's, the
  ring's and the bars' own; they name the same tokens.

  **The cycle's picture** (Sprint 38 K5, „Bitcoin-Zyklus“; board 03) adds
  three things any caller may use:

    * `scale: :log`, a logarithmic value axis whose hairlines stand at
      round values (`ChartAxis.plot_log_ticks/3`);
    * `marks`, rules across the plot's height at a date (a halving, the
      day): an estimated one dashed, as rule 3 says („what is estimated is
      dashed, and nothing else is“), the day's in the hairlines' colour;
    * `boxes`, a window in time by a range in price (an analog band of
      ADR-0060): a wash with an edge at its start and its end, as a span,
      and its prices widen the value axis. A box the caller gives a
      `label` has its name in a layer over the plot, in the free room
      beside the box: the browser tries its places (right, left, above,
      under it) and draws the name at the first where it stands whole,
      inside the plot, across no rule and over no wash, other name or the
      course (`phx-hook="PlotBoxLabels"`); where none is, the name is
      absent and the caller's companions carry it.

  `dates` names the dates under the plot in place of the month starts: the
  caller's own (a halving's month), one at an edge of the plot anchored
  there so it never leaves it.

  In the privacy mode an axis of amounts draws its hairlines and no value
  (`unit: {:money, _}`); a percent axis keeps its values, as every ratio
  does. The accessible name is the caller's (`label`): the figure is
  `role="img"`, its parts are hidden from a screen reader.

  Floats exist only as coordinates and are never stored; every value is
  handed over as a `Decimal`.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.Components.ChartAxis
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # The box the geometry is drawn in; stretched to the plot's area.
  @box 1000
  # About this many hairlines over the value axis.
  @y_ticks 4
  # About this many dates under the plot, the most a 288 px tile holds.
  @x_ticks 5
  # A date closer than this to an end of the plot (in per cent of its
  # width) is left out, so its label never leaves the plot.
  @x_margin 6

  attr(:id, :string, required: true)
  attr(:label, :string, required: true, doc: "the accessible name, the course in words")

  attr(:points, :list,
    required: true,
    doc: "`%{date: Date.t(), value: Decimal.t()}` in date order"
  )

  attr(:unit, :any,
    required: true,
    doc: "`{:money, currency}` for an amount, `:percent` for a fraction (0.05 = 5 %)"
  )

  attr(:from_zero, :boolean, default: false, doc: "the value axis reaches 0")

  attr(:domain, :any,
    default: nil,
    doc:
      "`{from, to}`, the dates the time axis spans where the caller's period is wider " <>
        "than its points (a span between the period's first day and its first point is " <>
        "drawn there); nil, the points' first and last date"
  )

  attr(:spans, :list,
    default: [],
    doc:
      "marked spans, `%{from: Date.t(), to: Date.t()}` with `running: true` for a " <>
        "running one, `pale: true` for one of the lesser kind, `estimated: true` for an " <>
        "estimated one, `key`, the caller's " <>
        "name for it (`data-key`), and `label`, its name above the plot where it fits"
  )

  attr(:scale, :atom,
    default: :linear,
    values: [:linear, :log],
    doc: "`:log`, a logarithmic value axis (positive values only)"
  )

  attr(:marks, :list,
    default: [],
    doc:
      "rules across the plot at a date, `%{date: Date.t(), key: String.t()}` with " <>
        "`estimated: true` for an estimated one (dashed) and `today: true` for the day's"
  )

  attr(:boxes, :list,
    default: [],
    doc:
      "windows in time by ranges in price, `%{from: Date.t(), to: Date.t(), low: " <>
        "Decimal.t(), high: Decimal.t()}` with `running: true`, `key` and `label`, its " <>
        "name in the free room beside it where it fits"
  )

  attr(:dates, :list,
    default: nil,
    doc:
      "the dates under the plot, `%{date: Date.t(), text: String.t()}`, one with `spare: true` " <>
        "left out in a tile under 380 px; nil, the month starts"
  )

  attr(:role, :string, default: nil)
  attr(:rest, :global)

  @doc """
  A course with its axis, filling the slot it stands in (rules 1, 3, 4, 5
  and 8). Draws nothing with fewer than two points that are numbers: the
  caller says so in words (the empty state).
  """
  def course(assigns) do
    assigns = assign(assigns, g: geometry(assigns), box: @box)

    ~H"""
    <figure
      :if={@g}
      id={@id}
      class={["chart-plot", @g.labels != [] && "has-labels", @scale == :log && "is-log"]}
      role="img"
      aria-label={@label}
      data-chart="course"
      data-role={@role}
      data-points={@g.count}
      {@rest}
    >
      <div
        :if={@g.labels != []}
        id={@id <> "-labels"}
        class="chart-plot__labels"
        phx-hook="PlotSpanLabels"
        aria-hidden="true"
      >
        <span
          :for={label <- @g.labels}
          class={["chart-plot__label", label.running && "is-running"]}
          style={"left: #{label.left}%; width: #{label.room}%"}
          data-role="plot-span-label"
          data-key={label.key}
        ><span class="chart-plot__label-text"><%= label.text %></span></span>
      </div>
      <div class="chart-plot__y" aria-hidden="true">
        <span class="chart-plot__sizer"><span :for={tick <- @g.y_ticks}><%= tick.text %></span></span>
        <span
          :for={tick <- @g.y_ticks}
          class="chart-plot__value"
          style={"top: #{tick.at}%"}
          data-role="plot-value"
        ><%= tick.text %></span>
      </div>
      <div class="chart-plot__area">
        <svg
          class="chart-plot__svg"
          viewBox={"0 0 #{@box} #{@box}"}
          preserveAspectRatio="none"
          aria-hidden="true"
          focusable="false"
        >
          <defs>
            <linearGradient id={@id <> "-fade"} x1="0" y1="0" x2="0" y2="1">
              <stop offset="0" class="chart-plot__fade-top" />
              <stop offset="1" class="chart-plot__fade-foot" />
            </linearGradient>
          </defs>
          <g :for={span <- @g.spans} class={["chart-plot__span", span.running && "is-running", span.pale && "is-pale", span.estimated && "is-estimated"]} data-role="plot-span" data-key={span.key}>
            <rect class="chart-plot__span-wash" x={span.x0} y="0" width={span.width} height={@box} />
            <line class="chart-plot__span-edge" x1={span.x0} y1="0" x2={span.x0} y2={@box} />
            <line class="chart-plot__span-edge" x1={span.x1} y1="0" x2={span.x1} y2={@box} />
          </g>
          <g
            :for={box <- @g.boxes}
            class={["chart-plot__box", box.running && "is-running"]}
            data-role="plot-box"
            data-key={box.key}
          >
            <rect class="chart-plot__box-wash" x={box.x0} y={box.y0} width={box.width} height={box.height} />
            <line class="chart-plot__box-edge" x1={box.x0} y1={box.y0} x2={box.x0} y2={box.y1} />
            <line class="chart-plot__box-edge" x1={box.x1} y1={box.y0} x2={box.x1} y2={box.y1} />
          </g>
          <line
            :for={tick <- @g.y_ticks}
            class="chart-plot__rule"
            x1="0"
            y1={tick.y}
            x2={@box}
            y2={tick.y}
          />
          <line
            :for={mark <- @g.marks}
            class={["chart-plot__mark", mark.estimated && "is-estimated", mark.today && "is-today"]}
            x1={mark.x}
            y1="0"
            x2={mark.x}
            y2={@box}
            data-role="plot-mark"
            data-key={mark.key}
          />
          <path class="chart-plot__area-fill" d={@g.area} fill={"url(##{@id}-fade)"} />
          <path class="chart-plot__course" d={@g.line} data-role="plot-course" />
        </svg>
        <div
          :if={@g.notes != []}
          id={@id <> "-notes"}
          class="chart-plot__notes"
          phx-hook="PlotBoxLabels"
          aria-hidden="true"
        >
          <span
            :for={note <- @g.notes}
            class="chart-plot__note"
            data-role="plot-box-label"
            data-key={note.key}
            data-places={note.places}
          ><%= note.text %></span>
        </div>
        <span
          class="chart-plot__dot"
          style={"left: #{@g.last.left}%; top: #{@g.last.top}%"}
          data-role="plot-last"
          data-value={@g.last.value}
          aria-hidden="true"
        ></span>
      </div>
      <div class="chart-plot__x" aria-hidden="true">
        <span
          :for={tick <- @g.x_ticks}
          class={["chart-plot__date", tick.anchor && "is-" <> tick.anchor, tick[:spare] && "is-spare"]}
          style={"left: #{tick.at}%"}
          data-role="plot-date"
        ><%= tick.text %></span>
      </div>
    </figure>
    """
  end

  # --- S38 K3 begin ---
  attr(:id, :string, required: true)
  attr(:label, :string, required: true, doc: "the accessible name, what the plot shows")
  attr(:chart, :string, default: "parts", doc: "what the plot draws (`data-chart`)")

  attr(:ticks, :list,
    required: true,
    doc:
      "the hairlines at round values: `%{y: float, text: String.t()}`, `y` in the box's " <>
        "units, with `zero: true` for the zero line"
  )

  attr(:from, Date, default: nil, doc: "the first day the time axis spans")
  attr(:to, Date, default: nil, doc: "the last day the time axis spans")

  attr(:names, :list,
    default: nil,
    doc:
      "the slots' names under a plot of bars, in place of a time axis: `%{at: float, text: " <>
        "String.t(), rest: String.t()}`, `at` in per cent of the width, `rest` the part of " <>
        "the name a narrow plot leaves out"
  )

  attr(:box, :any,
    default: {0, 0, @box, @box},
    doc: "`{x, y, width, height}`: the plot's area in the caller's units (the SVG's view box)"
  )

  attr(:points, :integer, default: nil, doc: "the drawn days (`data-points` on the SVG)")
  attr(:role, :string, default: nil)
  attr(:rest, :global)
  slot(:inner_block, required: true, doc: "the geometry, SVG in the box's units")

  @doc """
  A plot whose geometry its caller draws (the stacked chart's parts,
  Sprint 38 K3; rule 2): the frame `course/1` draws in — the values in a
  gutter at its left, the dates under it, the hairlines, the geometry
  stretched to the area between them, its type never scaled (rules 4, 5
  and 8) — around the caller's SVG, drawn in the units of `box`. The zero
  line (a tick with `zero: true`) lies over the geometry, the other
  hairlines under it. The caller's strokes are non-scaling.
  """
  def frame(assigns) do
    {bx, by, bw, bh} = assigns.box

    # A hairline without a value (an amount in the privacy mode, where no
    # index reads it) draws no text beside it.
    ticks =
      for tick <- assigns.ticks do
        %{
          text: tick.text,
          at: :erlang.float_to_binary((tick.y - by) / bh * 100, decimals: 2),
          y: coord_2(tick.y),
          zero: Map.get(tick, :zero, false)
        }
      end

    assigns =
      assign(assigns,
        view_box: Enum.map_join([bx, by, bw, bh], " ", &to_string/1),
        x0: bx,
        x1: bx + bw,
        ticks: ticks,
        x_ticks: if(assigns.names, do: [], else: frame_dates(assigns.from, assigns.to))
      )

    ~H"""
    <figure
      id={@id}
      class="chart-plot"
      role="img"
      aria-label={@label}
      data-chart={@chart}
      data-role={@role}
      {@rest}
    >
      <div class="chart-plot__y" aria-hidden="true">
        <span class="chart-plot__sizer"><span :for={tick <- @ticks} :if={tick.text != ""}><%= tick.text %></span></span>
        <span
          :for={tick <- @ticks}
          :if={tick.text != ""}
          class="chart-plot__value"
          style={"top: #{tick.at}%"}
          data-role="plot-value"
          data-y={tick.y}
        ><%= tick.text %></span>
      </div>
      <div class="chart-plot__area">
        <svg
          class="chart-plot__svg"
          viewBox={@view_box}
          preserveAspectRatio="none"
          aria-hidden="true"
          focusable="false"
          data-points={@points}
        >
          <line
            :for={tick <- Enum.reject(@ticks, & &1.zero)}
            class="chart-plot__rule"
            x1={@x0}
            y1={tick.y}
            x2={@x1}
            y2={tick.y}
          />
          <%= render_slot(@inner_block) %>
          <line
            :for={tick <- Enum.filter(@ticks, & &1.zero)}
            class="chart-plot__rule is-zero"
            x1={@x0}
            y1={tick.y}
            x2={@x1}
            y2={tick.y}
          />
        </svg>
      </div>
      <div class="chart-plot__x" aria-hidden="true">
        <span
          :for={tick <- @x_ticks}
          class="chart-plot__date"
          style={"left: #{tick.at}%"}
          data-role="plot-date"
        ><%= tick.text %></span>
        <span
          :for={name <- @names || []}
          class="chart-plot__date chart-plot__slot"
          style={"left: #{coord_2(name.at)}%"}
        ><%= name.text %><span :if={name.rest != ""} class="chart-plot__slot-rest"><%= name.rest %></span></span>
      </div>
    </figure>
    """
  end

  defp frame_dates(first, last) do
    days = max(Date.diff(last, first), 1)
    x_ticks(first, last, &(Date.diff(&1, first) / days * @box))
  end

  defp coord_2(value), do: :erlang.float_to_binary(value * 1.0, decimals: 2)
  # --- S38 K3 end ---

  # --- S45 H5 begin ---
  # A month's bar takes this share of its slot, and a few months no more than
  # this much of the plot.
  @month_bar 0.64
  @widest_bar 60.0
  # A bar under a hundredth of the plot takes an outline (`is-least`): a small
  # amount beside a large one would read as none.
  @least_bar 10.0

  attr(:id, :string, required: true)
  attr(:label, :string, required: true, doc: "the accessible name, what the plot shows")

  attr(:months, :list,
    required: true,
    doc:
      "`%{month: Date.t(), up: Decimal.t(), down: Decimal.t(), title: String.t()}` in date " <>
        "order, without a hole: `month` its first day, the two figures never negative"
  )

  attr(:unit, :atom, required: true, doc: "`:money` or `:count`")
  attr(:steps, :integer, default: @y_ticks, doc: "about how many steps the values take")

  @doc """
  The months of a period, each with a bar over the zero line and one under it,
  on one scale (ADR-0063 §2), in the frame of `frame/1`. Its values carry no
  sign: the side says which figure a bar is. Each month's slot carries its
  `title`, so a month without a bar names itself too.
  """
  def month_bars(assigns) do
    %{months: months, unit: unit} = assigns
    highest = fn side -> months |> Enum.map(&Decimal.to_float(&1[side])) |> Enum.max() end
    {lo, hi, {values, step}} = both_ways(highest.(:up), highest.(:down), unit, assigns.steps)
    y = &((hi - &1) / (hi - lo) * @box)
    slot = @box / length(months)
    width = min(slot * @month_bar, @widest_bar)

    bars =
      for {month, index} <- Enum.with_index(months) do
        left = index * slot

        %{
          month: month.month,
          title: month.title,
          slot: coord_2(left),
          x: coord_2(left + (slot - width) / 2),
          up: height(month.up, hi - lo),
          down: height(month.down, hi - lo)
        }
      end

    ticks =
      for value <- values,
          do: %{y: y.(value), text: bare_text(value, step, unit), zero: value == 0.0}

    assigns =
      assign(assigns,
        bars: bars,
        ticks: ticks,
        names: month_names(months),
        slot: coord_2(slot),
        width: coord_2(width),
        zero: y.(0.0),
        least: @least_bar,
        box: @box
      )

    ~H"""
    <.frame id={@id} label={@label} chart="months" ticks={@ticks} names={@names}>
      <g :for={bar <- @bars} data-role="plot-month" data-month={bar.month |> Date.to_iso8601() |> String.slice(0, 7)}>
        <title><%= bar.title %></title>
        <rect class="chart-plot__month" x={bar.slot} y="0" width={@slot} height={@box} />
        <rect
          :if={bar.up}
          class={["chart-plot__bar is-up", bar.up < @least && "is-least"]}
          x={bar.x}
          y={coord_2(@zero - bar.up)}
          width={@width}
          height={coord_2(bar.up)}
          data-role="plot-bar"
          data-side="up"
        />
        <rect
          :if={bar.down}
          class={["chart-plot__bar is-down", bar.down < @least && "is-least"]}
          x={bar.x}
          y={coord_2(@zero)}
          width={@width}
          height={coord_2(bar.down)}
          data-role="plot-bar"
          data-side="down"
        />
      </g>
    </.frame>
    """
  end

  defp both_ways(up, down, :money, steps),
    do: ChartAxis.plot_ticks(-down, up, from_zero: true, count: steps)

  # A count's hairlines are whole: where the usual steps would cut one, fewer.
  defp both_ways(up, down, :count, steps) do
    Enum.find_value(steps..1//-1, fn count ->
      {_lo, _hi, {_values, step}} =
        axis = ChartAxis.plot_ticks(-down, up, from_zero: true, count: count, min_step: 1.0)

      if step == Float.round(step), do: axis
    end)
  end

  defp bare_text(value, step, unit) do
    if unit == :money and PrivacyMode.on?(),
      do: "",
      else: value |> abs() |> Decimal.from_float() |> Format.plain_decimal(ChartAxis.places(step))
  end

  defp height(%Decimal{} = value, span) do
    if Decimal.gt?(value, 0), do: Decimal.to_float(value) / span * @box
  end

  # As many names as a plot holds, each under the middle of its month; none so
  # near the end that it would stand over the tile's edge.
  defp month_names(months) do
    count = length(months)
    step = month_step(count)

    for {%{month: month}, index} <- Enum.with_index(months),
        rem(month.year * 12 + month.month - 1, step) == 0,
        text = month_text(month, step, count > 18),
        text != "",
        at = (index + 0.5) / count * 100,
        at < 97,
        do: %{at: at, text: text, rest: ""}
  end

  # --- S45 H5 end ---

  # -- the geometry ---------------------------------------------------------------

  # nil with fewer than two points that are numbers (the caller's empty
  # state); else the coordinates in the 1000 box, the ticks in per cent of
  # the plot's height or width.
  defp geometry(assigns) do
    points =
      Enum.filter(assigns.points, fn point ->
        match?(%{date: %Date{}, value: %Decimal{}}, point) and
          (assigns.scale != :log or Decimal.gt?(point.value, 0))
      end)

    case points do
      [_, _ | _] -> draw(points, assigns)
      _short -> nil
    end
  end

  defp draw(points, assigns) do
    values = Enum.map(points, &Decimal.to_float(&1.value))
    {first, last} = domain(assigns.domain, hd(points).date, List.last(points).date)
    days = max(Date.diff(last, first), 1)
    boxes = boxes_within(assigns.boxes, first, last, assigns.scale)
    range = values ++ Enum.flat_map(boxes, &[Decimal.to_float(&1.low), Decimal.to_float(&1.high)])

    {lo, hi, ticks} =
      value_axis(assigns.scale, Enum.min(range), Enum.max(range), assigns.from_zero, assigns.unit)

    x = fn date -> Date.diff(date, first) / days * @box end
    y = y_scale(assigns.scale, lo, hi)

    coords =
      Enum.map(Enum.zip(points, values), fn {point, value} -> {x.(point.date), y.(value)} end)

    line = path(coords)
    {last_x, last_y} = List.last(coords)
    spans = spans(assigns.spans, first, last, x)

    %{
      count: length(points),
      line: line,
      area: line <> " L#{coord(last_x)} #{@box} L#{coord(elem(hd(coords), 0))} #{@box} Z",
      last: %{
        left: percent(last_x),
        top: percent(last_y),
        value:
          if(PrivacyMode.on?() and money?(assigns.unit),
            do: nil,
            else: Decimal.to_string(List.last(points).value, :normal)
          )
      },
      y_ticks: y_ticks(ticks, y, assigns.unit),
      x_ticks: dates(assigns.dates, first, last, x),
      spans: spans,
      labels: labels(spans),
      marks: marks(assigns.marks, first, last, x),
      boxes: Enum.map(boxes, &box(&1, first, last, x, y)),
      notes: notes(boxes, first, last, x, y)
    }
  end

  defp value_axis(:log, lowest, highest, _from_zero, _unit),
    do: ChartAxis.plot_log_ticks(lowest, highest, count: @y_ticks)

  # The finest step an axis prints (`tick_text/3`): a cent, or 0.01 % of a
  # fraction shown in percent.
  defp value_axis(_linear, lowest, highest, from_zero, unit) do
    min_step = if unit == :percent, do: 0.0001, else: 0.01

    ChartAxis.plot_ticks(lowest, highest,
      from_zero: from_zero,
      count: @y_ticks,
      min_step: min_step
    )
  end

  defp y_scale(:log, lo, hi) do
    {log_lo, span} = {:math.log(lo), :math.log(hi) - :math.log(lo)}
    fn value -> @box - (:math.log(value) - log_lo) / span * @box end
  end

  defp y_scale(_linear, lo, hi), do: fn value -> @box - (value - lo) / (hi - lo) * @box end

  # The time axis: the caller's period where it is wider than the points,
  # never narrower, so no point leaves the plot.
  defp domain({%Date{} = from, %Date{} = to}, first, last),
    do: {Enum.min([from, first], Date), Enum.max([to, last], Date)}

  defp domain(_none, first, last), do: {first, last}

  defp path(coords) do
    coords
    |> Enum.with_index()
    |> Enum.map_join(" ", fn {{x, y}, i} ->
      "#{if i == 0, do: "M", else: "L"}#{coord(x)} #{coord(y)}"
    end)
  end

  # The hairlines at round values, each with its text; in the privacy mode
  # an amount's text is left out and its hairline stays.
  defp y_ticks({values, step}, y, unit) do
    hidden? = PrivacyMode.on?() and money?(unit)

    for value <- values do
      %{
        y: coord(y.(value)),
        at: percent(y.(value)),
        text: if(hidden?, do: "", else: tick_text(value, step, unit))
      }
    end
  end

  defp money?({:money, _currency}), do: true
  defp money?(_unit), do: false

  defp tick_text(value, step, {:money, _currency}),
    do: value |> Decimal.from_float() |> Format.plain_decimal(ChartAxis.places(step))

  defp tick_text(value, step, :percent) do
    shown = value * 100
    places = max(ChartAxis.places(step * 100), 1)
    text = shown |> Decimal.from_float() |> Format.plain_decimal(places)

    cond do
      Float.round(shown, places) > 0 -> "+" <> text <> " %"
      Float.round(shown, places) < 0 -> String.replace_prefix(text, "-", "−") <> " %"
      true -> String.replace_prefix(text, "-", "") <> " %"
    end
  end

  # The dates under the plot: month starts (a year's first month by its
  # year) for a period of more than two months, else every n-th day; at
  # most `@x_ticks`, none within `@x_margin` of an end.
  defp x_ticks(first, last, x) do
    first
    |> date_ticks(last)
    |> Enum.map(fn {date, text} -> {x.(date) / @box * 100, text} end)
    |> Enum.filter(fn {at, text} -> text != "" and at >= @x_margin and at <= 100 - @x_margin end)
    |> Enum.map(fn {at, text} -> %{at: percent(at * @box / 100), text: text, anchor: nil} end)
  end

  # The caller's dates under the plot, those inside its period; one within
  # `@x_margin` of an edge anchored at it, so its text never leaves the
  # plot.
  defp dates(nil, first, last, x), do: x_ticks(first, last, x)

  defp dates(dates, first, last, x) do
    for %{date: %Date{} = date, text: text} = named <- dates, inside?(date, first, last) do
      at = x.(date) / @box * 100

      anchor =
        cond do
          at < @x_margin -> "start"
          at > 100 - @x_margin -> "end"
          true -> nil
        end

      %{at: percent(x.(date)), text: text, anchor: anchor, spare: named[:spare] == true}
    end
  end

  defp inside?(date, first, last),
    do: Date.compare(date, first) != :lt and Date.compare(date, last) != :gt

  # The marks inside the plot's period, each a rule at its date.
  defp marks(marks, first, last, x) do
    for %{date: %Date{} = date} = mark <- marks, inside?(date, first, last) do
      %{
        x: coord(x.(date)),
        key: Map.get(mark, :key),
        estimated: Map.get(mark, :estimated, false),
        today: Map.get(mark, :today, false)
      }
    end
  end

  # The boxes that overlap the plot's period and have a range of positive
  # prices where the axis is a log one.
  defp boxes_within(boxes, first, last, scale) do
    Enum.filter(boxes, fn box ->
      Date.compare(box.to, first) != :lt and Date.compare(box.from, last) != :gt and
        (scale != :log or Decimal.gt?(Decimal.min(box.low, box.high), 0))
    end)
  end

  # A box's corners in the 1000 box: its window clipped to the period, its
  # range from its lower to its higher price; at least a unit wide and
  # high, so a short window or a narrow range is still seen.
  defp box(box, first, last, x, y) do
    {x0, x1, top, bottom} = corners(box, first, last, x, y)

    %{
      x0: coord(x0),
      x1: coord(x1),
      y0: coord(top),
      y1: coord(bottom),
      width: coord(max(x1 - x0, 1.0)),
      height: coord(max(bottom - top, 1.0)),
      running: Map.get(box, :running, false),
      key: Map.get(box, :key)
    }
  end

  defp corners(box, first, last, x, y) do
    from = Enum.max([box.from, first], Date)
    to = Enum.min([box.to, last], Date)
    [low, high] = Enum.sort([Decimal.to_float(box.low), Decimal.to_float(box.high)])
    {x.(from), x.(to), y.(high), y.(low)}
  end

  # A named box's name and the places it may stand in, in per cent of the
  # plot's area with the shift that sets it beside its box: at its right,
  # at its left, above and under it, the browser's to try in that order.
  defp notes(boxes, first, last, x, y) do
    for box <- boxes, is_binary(Map.get(box, :label)) do
      {x0, x1, top, bottom} = corners(box, first, last, x, y)
      middle = (top + bottom) / 2

      places = [
        %{side: "right", left: percent(x1), top: percent(middle), shift: "translate(6px, -50%)"},
        %{
          side: "left",
          left: percent(x0),
          top: percent(middle),
          shift: "translate(calc(-100% - 6px), -50%)"
        },
        %{
          side: "above",
          left: percent(x0),
          top: percent(top),
          shift: "translate(0, calc(-100% - 4px))"
        },
        %{side: "below", left: percent(x0), top: percent(bottom), shift: "translate(0, 4px)"}
      ]

      %{key: Map.get(box, :key), text: box.label, places: Jason.encode!(places)}
    end
  end

  defp date_ticks(first, last) do
    days = Date.diff(last, first)

    if days > 62 do
      months = div(days, 30) + 1
      step = month_step(months)

      first
      |> month_starts(last)
      |> Enum.filter(&(rem(&1.year * 12 + &1.month - 1, step) == 0))
      |> Enum.map(&{&1, month_text(&1, step, months > 18)})
    else
      step = Enum.find([1, 2, 7, 14], 21, &(div(days, &1) <= @x_ticks))

      for offset <- step..days//step,
          date = Date.add(first, offset),
          do: {date, day_text(date)}
    end
  end

  # Up to a century a step, so the count stays at `@x_ticks` for any span
  # (the Sprint 38 closing act: „Max“ read 1910 … 2010, eleven dates).
  defp month_step(months) do
    Enum.find(
      [1, 2, 3, 4, 6, 12, 24, 36, 60, 120, 240, 300, 600],
      1200,
      &(div(months, &1) <= @x_ticks)
    )
  end

  defp month_starts(first, last) do
    start = first |> Date.beginning_of_month() |> Date.shift(month: 1)

    start
    |> Stream.iterate(&Date.shift(&1, month: 1))
    |> Enum.take_while(&(Date.compare(&1, last) != :gt))
  end

  # Over more than a year and a half, a year's first month by its year,
  # so a long period reads as years; within it, months by their names.
  defp month_text(%Date{month: 1} = date, _step, true), do: Integer.to_string(date.year)
  defp month_text(_date, step, _long) when step >= 12, do: ""
  defp month_text(date, _step, _long), do: month_label(date.month)

  defp day_text(date) do
    case Gettext.get_locale(PortfolixirWeb.Gettext) do
      "de" -> Calendar.strftime(date, "%d.%m.")
      _locale -> Calendar.strftime(date, "%m-%d")
    end
  end

  @doc "A month's short name, 1 to 12."
  @spec month_label(1..12) :: String.t()
  def month_label(1), do: gettext("Jan")
  def month_label(2), do: gettext("Feb")
  def month_label(3), do: gettext("Mar")
  def month_label(4), do: gettext("Apr")
  def month_label(5), do: gettext("May")
  def month_label(6), do: gettext("Jun")
  def month_label(7), do: gettext("Jul")
  def month_label(8), do: gettext("Aug")
  def month_label(9), do: gettext("Sep")
  def month_label(10), do: gettext("Oct")
  def month_label(11), do: gettext("Nov")
  def month_label(12), do: gettext("Dec")

  # The spans clipped to the plot's period; one wholly outside it is left
  # out.
  defp spans(spans, first, last, x) do
    for span <- spans,
        Date.compare(span.to, first) != :lt and Date.compare(span.from, last) != :gt do
      from = Enum.max([span.from, first], Date)
      to = Enum.min([span.to, last], Date)
      {x0, x1} = {x.(from), x.(to)}

      %{
        x0: coord(x0),
        x1: coord(x1),
        width: coord(max(x1 - x0, 1.0)),
        running: Map.get(span, :running, false),
        pale: Map.get(span, :pale, false),
        estimated: Map.get(span, :estimated, false),
        key: Map.get(span, :key),
        label: Map.get(span, :label),
        from: x0,
        to: x1
      }
    end
  end

  # The names above the plot, in per cent of its width: each from its
  # span's start to the next named span's start or its own end, whichever
  # comes first, so two names never share room. Whether a name fits its
  # room is the browser's to measure.
  defp labels(spans) do
    named = spans |> Enum.filter(&is_binary(&1.label)) |> Enum.sort_by(& &1.from)
    nexts = Enum.map(Enum.drop(named, 1), & &1.from) ++ [nil]

    for {span, next} <- Enum.zip(named, nexts) do
      right = if next, do: min(span.to, next), else: span.to

      %{
        key: span.key,
        text: span.label,
        running: span.running,
        left: percent(span.from),
        room: percent(max(right - span.from, 0.0))
      }
    end
  end

  defp coord(value), do: :erlang.float_to_binary(value / 1, decimals: 1)
  defp percent(value), do: :erlang.float_to_binary(value / @box * 100, decimals: 2)
end
