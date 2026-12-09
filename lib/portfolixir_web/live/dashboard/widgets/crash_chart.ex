defmodule PortfolixirWeb.Dashboard.Widgets.CrashChart do
  @moduledoc """
  The widget „Crash-Chart“ `crash_chart` (I61; Sprint 32 S5; planning
  board `ux-design-2026-11-25-sprint32/11` ①, ②; the owner's description
  of 2026-11-25): the crash benchmark's stored closes over the widget's
  period, every crash window that falls into it shaded and named, the
  running one stronger. It follows the dashboard's period, so a copy
  pinned to „1M“ is the zoom.

  It reads what exists and computes no figure of its own (ADR-0058): the
  windows of `Portfolixir.Crashes.list_windows/0` (`GET /api/v1/crashes`;
  a detected window from its start to its recovery, or to today while it
  runs, a manual one from its start to its trough) and the benchmark's
  closes in their display basis, `Portfolixir.Catalog.Quotes.adjusted_range/3`
  (`GET /api/v1/securities/:security_id/quotes`, its `adjusted_close`),
  from the period's first day to today (`Portfolixir.Dashboards.Widgets.source_params/3`).
  The tile (Sprint 38 K4; ADR-0062's amendment of 2026-12-08, points 1
  and 2; boards 02 ③ and 03 of `ux-design-2026-12-08-sprint38/`): the
  period's last close as the figure, the benchmark and that close's date
  as its line, the first, the lowest and the highest close as companions
  (XL: and the number of windows in the period). Under them the closes as
  the one course every tile draws (`PortfolixirWeb.Components.ChartPlot`),
  each window a wash with an edge at its start and its end, the running
  one stronger, and a legend under the plot that names the newest four
  windows whole with their dates and their fall, each with its wash as a
  swatch, so none is named by colour alone, and counts the older ones on
  one line that sends to the Risk page, where all are listed. A window whose start the plot draws also has its
  name above the plot, where the name fits whole inside its window; one
  that began before the period has none pinned to the plot's left edge.

  No verdict (ADR-0058 §8): the chart shows prices and names no action.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  @max_points 300

  # The legend's rows: the newest windows, named whole; the rest counted on
  # one line, so that a long period's many windows never squeeze the plot
  # out of its tile (the S38 closing act). Four fit L's body in both fonts
  # beside a plot of the slot's height.
  @legend_rows 4

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the dashboard period `period`: the crash
  benchmark, the period's `from` and `to`, its closes in date order
  (`%{date, close}`, the display basis) and the windows that overlap it,
  each `%{key, kind, name, start, end, decline, running}`, oldest first.
  `%{state: :no_benchmark}` when none is chosen; `:error` for a period
  that does not resolve today (a quarter not yet begun, a deleted own
  period).
  """
  @spec read(String.t()) :: map() | :error
  def read(period) do
    today = Clock.today()
    listing = Crashes.list_windows()

    case listing.benchmark do
      nil ->
        %{state: :no_benchmark}

      benchmark ->
        case Widgets.source_params("crash_chart", period, today) do
          {:ok, %{"from" => from, "to" => to}} ->
            drawn(
              listing,
              benchmark,
              period,
              Date.from_iso8601!(from),
              Date.from_iso8601!(to),
              today
            )

          {:error, _refusal} ->
            :error
        end
    end
  end

  defp drawn(listing, benchmark, period, from, to, today) do
    points =
      benchmark.id
      |> Quotes.adjusted_range(from, to)
      |> Enum.map(&%{date: &1.date, close: &1.close})

    %{
      state: :ok,
      period: period,
      benchmark: %{id: benchmark.id, name: benchmark.name, currency: benchmark.currency_code},
      from: from,
      to: to,
      drawn_from: drawn_from(benchmark.id, from, points),
      points: points,
      windows:
        (listing.detected ++ listing.manual)
        |> Enum.map(&window(&1, today))
        |> Enum.filter(&overlaps?(&1, from, to))
        |> Enum.sort_by(& &1.start, Date)
    }
  end

  # Where the plot starts: the period's first day, or the benchmark's first
  # close when the period begins before any („Max“ reads from 1900), so the
  # closes fill the plot (the closing act's design critic).
  defp drawn_from(security_id, from, [first | _]) do
    if Quotes.at_or_before(security_id, Date.add(from, -1)), do: from, else: first.date
  end

  defp drawn_from(_security_id, from, []), do: from

  defp window(%{kind: "detected"} = window, today) do
    %{
      key: window.key,
      kind: "detected",
      name: window.name,
      start: window.start,
      end: window.recovered_on || today,
      decline: window.decline,
      running: Map.get(window, :provisional, false)
    }
  end

  defp window(window, _today) do
    %{
      key: window.key,
      kind: "manual",
      name: window.name,
      start: window.start,
      end: window.trough,
      decline: nil,
      running: false
    }
  end

  defp overlaps?(window, from, to),
    do: Date.compare(window.start, to) != :gt and Date.compare(window.end, from) != :lt

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")

  @doc "The widget „Crash-Chart“ with its compact form."
  def widget(assigns) do
    ready = match?(%{state: :ok, points: [_, _ | _]}, assigns.card)

    assigns =
      assigns
      |> assign(:ready, ready)
      |> assign(:legend_rows, @legend_rows)
      |> assign(:summary, if(ready, do: summary(assigns.card.points), else: nil))

    ~H"""
    <Widget.frame
      id={"dashboard-crash-chart" <> @item.uid}
      item={@item}
      title={Widgets.title("crash_chart")}
      scope_label={gettext("Prices, no verdict")}
      full_href="/risk"
      full_label={gettext("All windows →")}
      full_role="crash-chart-all-windows"
      wide_slot="body"
    >
      <:info>
        <%= gettext("The crash benchmark's stored closes over the period, split-adjusted, in its own currency. Red: a crash window as the rule detects it on every read — it opens when the close falls 10% or more below its last high and closes when it is back at that high; the running one stronger. A manual window is shaded from its start to its low.") %>
      </:info>
      <:shared>
        <%!-- Sprint 38 K4 (board 03 „Crash-Chart L · XL“): the period's
             last close as the figure, the benchmark and that close's date
             as its line, the first, the lowest and the highest close as
             companions; XL adds the number of windows in the period. The
             benchmark is a name slot: a long fund name gives way on the
             line, whole in its tooltip (Sprint 32 L2: the head holds the
             kind's title alone). --%>
        <Widget.short :if={@ready} role="crash-chart-last">
          <:figure>
            <Widget.figure size={:m}>
              <%= Format.money(@summary.last.close) %>
              <:unit><%= @card.benchmark.currency %></:unit>
            </Widget.figure>
          </:figure>
          <:line>
            <span data-role="crash-chart-benchmark" data-name-slot title={@card.benchmark.name}><%= @card.benchmark.name %></span>
            <span>· <%= pgettext("crash chart", "Close %{date}", date: Format.date(@summary.last.date)) %></span>
          </:line>
          <:companion>
            <Widget.companions>
              <:cell label={gettext("First · %{date}", date: Format.date(@summary.first.date))} role="crash-chart-first">
                <%= Format.money(@summary.first.close) %>
              </:cell>
              <:cell label={pgettext("crash", "Low")} role="crash-chart-low"><%= Format.money(@summary.low.close) %></:cell>
              <:cell label={pgettext("crash", "High")} role="crash-chart-high"><%= Format.money(@summary.high.close) %></:cell>
              <:cell :if={@item.size == "XL"} label={gettext("Windows in the period")} role="crash-chart-count">
                <%= length(@card.windows) %>
              </:cell>
            </Widget.companions>
          </:companion>
        </Widget.short>
        <p
          :if={match?(%{state: :ok}, @card) and not @ready}
          class="widget-subline"
          data-role="crash-chart-benchmark"
          data-slot="line"
          data-name-slot
        >
          <%= @card.benchmark.name %>
        </p>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="crash-chart-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="crash-chart-failed">
          <%= gettext("Couldn't load the crash windows.") %>
        </p>
        <p :if={match?(%{state: :no_benchmark}, @card)} class="hint" data-role="crash-chart-empty">
          <%= gettext("No crash benchmark chosen: the windows are detected on its closes.") %>
        </p>
        <p :if={match?(%{state: :ok}, @card) and not @ready} class="hint" data-role="crash-chart-empty">
          <%= gettext("Too few closes of the crash benchmark in this period to draw a line.") %>
        </p>
      </:shared>
      <%!-- Sprint 38 K4 (board 02 ③; ADR-0062's amendment of 2026-12-08,
           point 1): the closes as the one course every tile draws, on
           K1's plot, filling the body above the legend; each window a
           wash with an edge at its start and its end, the running one
           stronger, never a block. The legend under the plot names the
           newest four windows whole, each with its wash as a swatch, so
           none is named by colour alone, and counts the rest. --%>
      <div :if={@ready} class="crash-chart" data-role="crash-chart">
        <div class="crash-chart__plot" data-plot-slot>
          <ChartPlot.course
            id={"dashboard-crash-chart-plot" <> @item.uid}
            label={gettext("%{benchmark} from %{from} to %{to}", benchmark: @card.benchmark.name, from: Format.date(@card.from), to: Format.date(@card.to))}
            points={plot_points(@card.points)}
            unit={{:money, @card.benchmark.currency}}
            domain={{plot_from(@card), @card.to}}
            spans={Enum.map(@card.windows, &span(&1, plot_from(@card)))}
          />
        </div>
        <ul :if={@card.windows != []} class="crash-chart__legend" data-role="crash-chart-legend">
          <li
            :for={window <- Enum.take(@card.windows, -@legend_rows)}
            class="crash-chart__legend-row"
            data-role="crash-chart-legend-row"
            data-key={window.key}
          >
            <span
              class={["crash-chart__swatch", window.running && "is-running"]}
              data-role="crash-chart-swatch"
              aria-hidden="true"
            ></span><span class="crash-chart__legend-words"><%= legend(window) %></span>
          </li>
          <li
            :if={length(@card.windows) > @legend_rows}
            class="crash-chart__legend-rest"
            data-role="crash-chart-legend-rest"
          >
            <%= ngettext(
              "%{count} earlier window, all on the Risk page",
              "%{count} earlier windows, all on the Risk page",
              length(@card.windows) - @legend_rows
            ) %>
          </li>
        </ul>
      </div>
      <:compact>
        <Widget.row
          :for={window <- if(@ready, do: Enum.reverse(@card.windows), else: [])}
          href="/risk"
          data-compact-role="crash-chart-window"
          data-key={window.key}
        >
          <:name><%= window.name || gettext("unnamed") %></:name>
          <:sub><%= dates(window) %></:sub>
          <:figure><span class="is-negative"><%= percent(window.decline) %></span></:figure>
        </Widget.row>
      </:compact>
    </Widget.frame>
    """
  end

  @doc false
  # The period's first, last, lowest and highest close (the earliest of
  # equal lows and highs).
  def summary(points) do
    %{
      first: List.first(points),
      last: List.last(points),
      low: Enum.min_by(points, & &1.close, fn a, b -> Decimal.compare(a, b) != :gt end),
      high: Enum.max_by(points, & &1.close, fn a, b -> Decimal.compare(a, b) != :lt end)
    }
  end

  # Where the plot starts (`drawn_from/3`).
  defp plot_from(card), do: Map.get(card, :drawn_from, card.from)

  # The course the plot draws: the closes thinned to about `@max_points`,
  # their first, last, lowest and highest kept, as the plot's points.
  defp plot_points(points), do: points |> thin() |> Enum.map(&%{date: &1.date, value: &1.close})

  # A window as the plot's span: a detected one from its start to its
  # recovery (to today while it runs), a manual one to its trough; the plot
  # clips it to the period. One whose start the plot draws has its name
  # above it, where the name fits (board 02 ③); one that began before the
  # period has none pinned to the plot's left edge, the legend names it.
  defp span(window, from) do
    %{
      from: window.start,
      to: window.end,
      running: window.running,
      key: window.key,
      label: if(Date.compare(window.start, from) != :lt, do: label(window))
    }
  end

  # The name on the plot: the running window „läuft <Fall>“ as board 02 ③
  # draws it, any other by its name, an unnamed one by its fall.
  defp label(%{running: true} = window),
    do: gettext("running %{decline}", decline: percent(window.decline))

  defp label(%{name: name}) when is_binary(name), do: name
  defp label(%{decline: %Decimal{} = decline}), do: percent(decline)
  defp label(_window), do: gettext("unnamed")

  defp thin(points) when length(points) <= @max_points, do: points

  defp thin(points) do
    step = ceil(length(points) / @max_points)
    summary = summary(points)

    keep =
      MapSet.new([summary.first.date, summary.last.date, summary.low.date, summary.high.date])

    points
    |> Enum.with_index()
    |> Enum.filter(fn {point, index} -> rem(index, step) == 0 or point.date in keep end)
    |> Enum.map(&elem(&1, 0))
  end

  # A window's legend row (board 02 ③, board 03): its name, its dates and
  # its fall — the running one „seit <Start>, läuft“ —, its own dates even
  # where it began before the period. A manual window has no fall.
  defp legend(window) do
    dates =
      if window.running,
        do: gettext("since %{date}, running", date: Format.date(window.start)),
        else: dates(window, " – ")

    [window.name || gettext("unnamed"), dates, window.decline && percent(window.decline)]
    |> Enum.reject(&is_nil/1)
    |> Enum.join(" · ")
  end

  defp dates(window),
    do:
      gettext("%{start} → %{end}",
        start: Format.date(window.start),
        end: Format.date(window.end)
      )

  defp dates(window, dash), do: Format.date(window.start) <> dash <> Format.date(window.end)

  defp percent(%Decimal{} = value), do: Format.signed_percent(value) <> "%"
  defp percent(_none), do: "—"
end
