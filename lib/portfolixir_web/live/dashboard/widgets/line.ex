defmodule PortfolixirWeb.Dashboard.Widgets.Line do
  @moduledoc """
  The course in miniature and the helpers the courses of the D4 widgets
  share (ADR-0062 §12; planning board `ux-design-2026-11-21-sprint31/01`
  ①; idea board `ux-design-2026-11-21-idea-i56/01`; Sprint 31 D4; Sprint
  38 K2):

    * `sparkline/1` — the S size's course under its figure, the chart
      language's course in miniature: decorative (`aria-hidden`), its
      figure is the text above it;
    * `thin/1` — the points a course draws, the source read's in its
      order, thinned to about `@max_points` with the first, the last, the
      lowest and the highest always kept (Sprint 31 closing act, money
      lens MO5), so a course still reaches its extremes and its last
      point;
    * `label/2` — a value course in words, its accessible name;
    * `too_few_days/1` — the quiet line a course of fewer than two days
      draws in its place.

  An L's course is the shared plot's (`PortfolixirWeb.Components.ChartPlot`;
  until Sprint 38 K2 this module drew its own 180 px value line). The
  geometry is computed from the `Decimal` values; floats exist only as
  coordinates and are never stored.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @max_points 160

  @spark_width 120
  @spark_height 32

  attr(:values, :list, required: true, doc: "the source's values in date order (Decimal)")
  attr(:id, :string, required: true, doc: "unique on the page: names the area's fade")
  attr(:role, :string, default: nil)

  @doc """
  A decorative course of `values` (an S's, under its figure): the chart
  language's course in miniature (board 02 A, rule 1; Sprint 38 K2), the
  line at `--chart-line-mini` over the area that fades from
  `--chart-area-top` at the line to `--chart-area-foot` at the foot, no
  axis and no dot. Its paint is the language's (`app.css`, rule 7).
  """
  def sparkline(assigns) do
    d = path(assigns.values, {0, @spark_width}, {2, @spark_height - 2})

    assigns =
      assign(assigns,
        d: d,
        area: d && d <> " L#{@spark_width} #{@spark_height} L0 #{@spark_height} Z",
        width: @spark_width,
        height: @spark_height
      )

    ~H"""
    <svg
      :if={@d}
      class="widget-spark"
      data-role={@role}
      viewBox={"0 0 #{@width} #{@height}"}
      preserveAspectRatio="none"
      aria-hidden="true"
      focusable="false"
    >
      <defs>
        <linearGradient id={@id <> "-fade"} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" class="widget-spark__fade-top" />
          <stop offset="1" class="widget-spark__fade-foot" />
        </linearGradient>
      </defs>
      <path class="widget-spark__area" d={@area} fill={"url(#" <> @id <> "-fade)"} />
      <path class="widget-spark__course" d={@d} />
    </svg>
    """
  end

  @doc """
  A value course in words, its accessible name: its first and last date
  and, out of the privacy mode, the value on each. `points` are
  `%{date:, value:}` in date order, at least one.
  """
  @spec label([map()], String.t()) :: String.t()
  def label(points, currency) do
    first = hd(points)
    last = List.last(points)

    if PrivacyMode.on?() do
      gettext("Value line from %{from} to %{to}",
        from: Format.date(first.date),
        to: Format.date(last.date)
      )
    else
      gettext("Value line from %{from} (%{start} %{currency}) to %{to} (%{end} %{currency})",
        from: Format.date(first.date),
        start: Format.money(first.value),
        to: Format.date(last.date),
        end: Format.money(last.value),
        currency: currency
      )
    end
  end

  attr(:count, :integer, required: true, doc: "the period's days: 0 or 1")
  attr(:role, :string, default: "course-one-day")

  @doc """
  The quiet line a course with fewer than two days draws in its place
  (Sprint 31 UAT, finding 5; Sprint 38 K2, the plan's D-4): a plot of one
  day would draw its axes around nothing, a plot of none a broken path.
  YTD holds one day on every 1 January, so the line names what draws one
  (the owner's report of 2027-01-01).
  """
  def too_few_days(assigns) do
    ~H"""
    <p class="hint" data-role={@role}><%= if @count == 1, do: gettext("One day: no line. A longer period, such as 1Y, draws one."), else: gettext("No day in this period: no line") %></p>
    """
  end

  @doc """
  `@max_points` of `items`, evenly spaced, the first and the last always
  kept, and beside them the lowest and the highest value (a `Decimal`, or
  a point's `value`), in their order: at most two more. Fewer are
  returned as they are.
  """
  @spec thin(list()) :: list()
  def thin(items) when length(items) <= @max_points, do: items

  def thin(items) do
    count = length(items)
    step = (count - 1) / (@max_points - 1)
    even = for i <- 0..(@max_points - 1), into: MapSet.new(), do: round(i * step)
    tuple = List.to_tuple(items)

    even
    |> MapSet.union(extremes(items))
    |> Enum.sort()
    |> Enum.map(&elem(tuple, &1))
  end

  # The indexes of the lowest and the highest value among `items`.
  defp extremes(items) do
    numbered =
      items
      |> Enum.with_index()
      |> Enum.filter(fn {item, _index} -> match?(%Decimal{}, value_of(item)) end)

    case numbered do
      [] ->
        MapSet.new()

      _some ->
        {_low, low} = Enum.min_by(numbered, &value_of(elem(&1, 0)), Decimal)
        {_high, high} = Enum.max_by(numbered, &value_of(elem(&1, 0)), Decimal)
        MapSet.new([low, high])
    end
  end

  defp value_of(%{value: value}), do: value
  defp value_of(value), do: value

  # The SVG path through `values` (Decimal) across `{x0, x1}` and, top to
  # bottom, `{y0, y1}`; nil with fewer than two values or none a number.
  defp path(values, {x0, x1}, {y0, y1}) do
    values = values |> thin() |> Enum.filter(&match?(%Decimal{}, &1))

    case values do
      [_, _ | _] ->
        low = Enum.min(values, Decimal)
        high = Enum.max(values, Decimal)
        span = Decimal.sub(high, low)
        steps = length(values) - 1

        values
        |> Enum.with_index()
        |> Enum.map_join(" ", fn {value, i} ->
          x = x0 + (x1 - x0) * i / steps
          y = y1 - (y1 - y0) * fraction(value, low, span)
          "#{if i == 0, do: "M", else: "L"}#{coord(x)} #{coord(y)}"
        end)

      _short ->
        nil
    end
  end

  # A flat line sits in the middle.
  defp fraction(value, low, span) do
    if Decimal.equal?(span, 0),
      do: 0.5,
      else: value |> Decimal.sub(low) |> Decimal.div(span) |> Decimal.to_float()
  end

  defp coord(value), do: :erlang.float_to_binary(value / 1, decimals: 1)
end
