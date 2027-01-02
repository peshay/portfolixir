defmodule PortfolixirWeb.Dashboard.Widgets.CrashChart do
  @moduledoc """
  The widget „Dips und Crashes“ `crash_chart` (ADR-0062's third amendment of
  2027-01-01, point 6; Sprint 46 C2, board `ux-design-2027-01-01-sprint46/01`
  ⑥; before it Sprint 32 S5, Sprint 38 K4 and Sprint 44 C1): the falls of the
  crash benchmark from 5 % by name, each with how deep it went, how long it
  took down and back up, and the days of its high, its low and its recovery.

  Top to bottom:

    * the benchmark and the day of the period's last close;
    * four key figures: today's distance to the high, how many falls the list
      holds, the deepest and the longest of them;
    * the benchmark's closes over the period (`ChartPlot.course/1`), each fall
      a wash, a dip's paler, the chosen one strong and named over the plot;
    * the falls, newest first. „Zeile“ holds them all, five drawn and the
      others behind „N ältere zeigen“; L and XL have a fixed height, so they
      draw as many as fit whole and count the rest in a link to the full size.
      The stylesheet decides how many, by the height the tile has left;
    * in „Zeile“ the period's first, lowest, highest and last close behind a
      disclosure.

  „Ab 5 % · Ab 10 %“ leaves the dips out; the page keeps the choice, for every
  such tile, and nothing is read again. Pressing a fall chooses it on its own
  tile; until then the newest is chosen. A fall without a name is called by its
  kind and its month, and „Namen geben“ leads to the form on the page Risk that
  names exactly this window (`/risk?form=name&crash=<key>`); opening it writes
  nothing.

  It reads what exists (ADR-0058): the windows of
  `Portfolixir.Crashes.list_windows/1` (`GET /api/v1/crashes?min_depth=dip`)
  and the benchmark's closes in their display basis,
  `Portfolixir.Catalog.Quotes.adjusted_range/3` (`GET
  /api/v1/securities/:security_id/quotes`, its `adjusted_close`). A duration is
  the calendar days between two stored dates, from 60 days on in months of
  30.44 days. A detected window runs from its high to its recovery, or to today
  while it runs; a manual one has a start and a low, so neither a depth nor a
  recovery. Today's distance to the high
  (`Portfolixir.Crashes.PeakTrough.below_high/1`) is the last close against the
  highest, whatever the period: a running window's `last_decline`.

  No verdict (ADR-0058 §8): the widget shows prices and names no action.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Phoenix.LiveView.JS
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Crashes.PeakTrough
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  @max_points 300

  # The falls „Zeile“ draws before „N ältere zeigen“.
  @newest 5

  # The most a tile of a fixed height has room for (`app.css`, „as many falls
  # as stand whole“): an XL in the widest class, made taller by its neighbour.
  @tile_most 4

  # From this many days a duration is read in months.
  @months_from 60
  @days_a_month 30.44

  # Before the first close of any benchmark.
  @ever ~D[1900-01-01]

  @depths ~w(dip crash)

  @doc "The depth the switch draws from: „Ab 5 %“ for any value but `crash`."
  @spec depth(term()) :: String.t()
  def depth(value) when value in @depths, do: value
  def depth(_value), do: "dip"

  @doc "Whether `key` is a fall of the answer `card`, which a press may choose."
  @spec fall?(term(), term()) :: boolean()
  def fall?(%{windows: windows}, key), do: Enum.any?(windows, &(&1.key == key))
  def fall?(_card, _key), do: false

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the dashboard period `period`: the crash
  benchmark, the period's `from` and `to`, its closes in date order
  (`%{date, close}`, the display basis), the windows that overlap it, oldest
  first — the crashes, the dips and the manual ones, whatever the switch draws
  —, each `%{key, kind, name, depth, start, trough, recovered_on, end, decline,
  running}`, and `standing`, `%{distance, running}`: how far the last close is
  below the high today and the kind of the fall that runs, `nil` for none.
  `%{state: :no_benchmark}` when none is chosen; `:error` for a period
  that does not resolve today (a quarter not yet begun, a deleted own
  period).
  """
  @spec read(String.t()) :: map() | :error
  def read(period) do
    today = Clock.today()
    listing = Crashes.list_windows(min_depth: :dip)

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
    # Every close once: the period draws a part of them, and today's distance
    # to the high needs the highest.
    closes = Quotes.adjusted_range(benchmark.id, @ever, today)
    {before, since} = Enum.split_while(closes, &(Date.compare(&1.date, from) == :lt))

    points =
      since
      |> Enum.take_while(&(Date.compare(&1.date, to) != :gt))
      |> Enum.map(&%{date: &1.date, close: &1.close})

    running = Enum.find(listing.detected, & &1.provisional)

    %{
      state: :ok,
      period: period,
      benchmark: %{id: benchmark.id, name: benchmark.name, currency: benchmark.currency_code},
      from: from,
      to: to,
      today: today,
      drawn_from: drawn_from(before, points, from),
      points: points,
      standing: %{distance: PeakTrough.below_high(closes), running: running && running.depth},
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
  defp drawn_from([], [first | _], _from), do: first.date
  defp drawn_from(_before, _points, from), do: from

  defp window(%{kind: "detected"} = window, today) do
    %{
      key: window.key,
      kind: "detected",
      name: window.name,
      depth: window.depth,
      start: window.start,
      trough: window.trough,
      recovered_on: window.recovered_on,
      end: window.recovered_on || today,
      decline: window.decline,
      running: window.provisional
    }
  end

  defp window(window, _today) do
    %{
      key: window.key,
      kind: "manual",
      name: window.name,
      depth: nil,
      start: window.start,
      trough: window.trough,
      recovered_on: nil,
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
  attr(:depth, :string, required: true, doc: "the switch: dip or crash, the least depth drawn")
  attr(:fall, :string, default: nil, doc: "the key of the fall pressed; nil, the newest")

  @doc "The widget „Dips und Crashes“ at L, XL and „Zeile“."
  def widget(assigns) do
    assigns = update(assigns, :card, &from_depth(&1, assigns.depth))
    ready = match?(%{state: :ok, points: [_, _ | _]}, assigns.card)
    falls = if ready, do: Enum.reverse(assigns.card.windows), else: []
    whole = assigns.item.size == "row"

    assigns =
      assign(assigns,
        key: Widget.full_key(assigns.item),
        ready: ready,
        whole: whole,
        falls: falls,
        chosen: Enum.find(falls, List.first(falls), &(&1.key == assigns.fall)),
        summary: if(ready, do: summary(assigns.card.points))
      )

    ~H"""
    <Widget.frame
      id={"dashboard-crash-chart" <> @item.uid}
      item={@item}
      title={Widgets.title("crash_chart")}
      scope_label={gettext("Prices, no verdict")}
      wide_slot="body"
    >
      <:info>
        <%= gettext("The crash benchmark's stored closes over the period, split-adjusted, in its own currency. Red: a fall as the rule detects it on every read — it opens when the close falls 5% or more below its last high and closes when it is back at that high. From 10% it is a crash, below that a dip, drawn paler; the chosen one is stronger. A manual window is shaded from its start to its low.") %>
      </:info>
      <:info>
        <%= gettext("A bar is a fall's duration on one scale for the list: first the days from the high to the low, then those back to the old high. Calendar days between the stored dates, from 60 days on rounded to months.") %>
      </:info>
      <:info>
        <%= gettext("A dip inside a crash that has not recovered is not a window of its own: the high is the same one.") %>
      </:info>
      <:switch>
        <div class="segmented-control widget-switch" role="group" aria-label={gettext("Falls drawn")} data-role="crash-depth">
          <button
            :for={depth <- ~w(dip crash)}
            type="button"
            class={["segmented-control__option", depth == @depth && "is-active"]}
            phx-click="crash_depth"
            phx-value-depth={depth}
            aria-pressed={to_string(depth == @depth)}
            data-depth={depth}
          ><%= depth_label(depth) %></button>
        </div>
      </:switch>
      <:shared>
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
        <Missing.note
          :if={match?(%{state: :no_benchmark}, @card)}
          role="crash-chart-empty"
          ways={[Missing.crash_benchmark()]}
        >
          <%= gettext("No crash benchmark chosen: the windows are detected on its closes.") %>
        </Missing.note>
        <%!-- The body's slot, so on the grid it stands under the
             benchmark's line, not over it (the S39 closing act). --%>
        <p
          :if={match?(%{state: :ok}, @card) and not @ready}
          class="hint"
          data-role="crash-chart-empty"
          data-slot="body"
        >
          <%= gettext("Too few closes of the crash benchmark in this period to draw a line.") %>
        </p>
      </:shared>
      <div :if={@ready} class={["crash-falls", not @whole && "crash-falls--fit"]} data-role="crash-chart">
        <p class="crash-falls__basis" data-role="crash-chart-benchmark">
          <span data-name-slot title={@card.benchmark.name}><%= @card.benchmark.name %></span>
          <span><%= gettext("as of %{date}", date: Format.date(@summary.last.date)) %></span>
        </p>
        <.key_figures card={@card} falls={@falls} depth={@depth} whole={@whole} />
        <div class="crash-falls__plot" data-plot-slot>
          <ChartPlot.course
            id={"dashboard-crash-chart-plot" <> @item.uid}
            label={gettext("%{benchmark} from %{from} to %{to}", benchmark: @card.benchmark.name, from: Format.date(@card.from), to: Format.date(@card.to))}
            points={plot_points(@card.points)}
            unit={{:money, @card.benchmark.currency}}
            steps={if @whole, do: 4, else: 2}
            domain={{@card.drawn_from, @card.to}}
            spans={Enum.map(@card.windows, &span(&1, @chosen))}
          />
        </div>
        <p :if={@falls == []} class="hint" data-role="falls-none"><%= none(@depth) %></p>
        <.falls
          :if={@falls != []}
          id={"dashboard-crash-chart-falls" <> @item.uid}
          item={@key}
          falls={@falls}
          chosen={@chosen}
          whole={@whole}
          href={Map.get(@item, :full_href)}
        />
        <.closes :if={@whole} id={"dashboard-crash-chart-closes" <> @item.uid} summary={@summary} currency={@card.benchmark.currency} />
      </div>
    </Widget.frame>
    """
  end

  attr(:card, :map, required: true)
  attr(:falls, :list, required: true)
  attr(:depth, :string, required: true)
  attr(:whole, :boolean, required: true)

  defp key_figures(assigns) do
    detected = Enum.filter(assigns.falls, &(&1.kind == "detected"))

    assigns =
      assign(assigns,
        detected: detected,
        manual: length(assigns.falls) - length(detected),
        deepest: Enum.min_by(detected, & &1.decline, Decimal, fn -> nil end),
        longest: Enum.max_by(detected, &days/1, fn -> nil end)
      )

    ~H"""
    <Figures.key_figures label={Widgets.title("crash_chart")} data-role="crash-chart-figures">
      <:figure label={gettext("Below the high today")} line={running(@card.standing.running, @depth)} tone={Format.displayed_percent_sign(@card.standing.distance)}>
        <%= depth_figure(@card.standing.distance) %>
      </:figure>
      <:figure label={gettext("Count")} line={counted(assigns)}><%= length(@detected) %></:figure>
      <:figure label={pgettext("crash", "Deepest")} line={@deepest && name(@deepest)} tone={Format.displayed_percent_sign(@deepest && @deepest.decline)}>
        <%= depth_figure(@deepest && @deepest.decline) %>
      </:figure>
      <:figure label={pgettext("crash", "Longest")} line={@longest && name(@longest)}>
        <%= if @longest, do: lasted(days(@longest)), else: "—" %>
      </:figure>
    </Figures.key_figures>
    """
  end

  attr(:id, :string, required: true)
  attr(:item, :string, required: true, doc: "the tile a press chooses on (`Widget.full_key/1`)")
  attr(:falls, :list, required: true, doc: "newest first")
  attr(:chosen, :map, required: true)
  attr(:whole, :boolean, required: true, doc: "every fall, or the newest as many as fit")
  attr(:href, :any, required: true, doc: "the full size's address, nil where there is none")

  defp falls(assigns) do
    shown = if assigns.whole, do: assigns.falls, else: Enum.take(assigns.falls, @tile_most)

    assigns =
      assign(assigns,
        shown: shown,
        longest: shown |> Enum.map(&days/1) |> Enum.max(),
        count: length(assigns.falls),
        older: length(assigns.falls) - @newest,
        running: Enum.any?(shown, & &1.running)
      )

    ~H"""
    <div class="falls">
      <ol class="falls__list" id={@id} role="list">
        <.fall :for={fall <- @shown} fall={fall} item={@item} chosen={fall.key == @chosen.key} longest={@longest} />
      </ol>
      <button
        :if={@whole and @older > 0}
        type="button"
        id={@id <> "-older"}
        class="link-button falls__older"
        data-role="falls-older"
        aria-controls={@id}
        aria-expanded="false"
        phx-click={JS.toggle_attribute({"aria-expanded", "true", "false"})}
      >
        <span class="falls__show"><%= ngettext("Show %{count} older", "Show %{count} older", @older) %></span>
        <span class="falls__hide"><%= ngettext("Hide %{count} older", "Hide %{count} older", @older) %></span>
      </button>
      <.more :if={not @whole} href={@href} count={@count} />
      <ul class="falls__legend" data-role="falls-legend" role="list">
        <li><i data-part="down" aria-hidden="true"></i><%= gettext("high to low") %></li>
        <li><i data-part="back" aria-hidden="true"></i><%= gettext("back to the old high") %></li>
        <li :if={@running}><i data-part="open" aria-hidden="true"></i><%= gettext("still below the old high") %></li>
        <li><%= gettext("a bar's length is the duration") %></li>
      </ul>
    </div>
    """
  end

  attr(:href, :any, required: true)
  attr(:count, :integer, required: true)

  # How many falls a tile of a fixed height leaves out, said for each number it
  # may have room for; the stylesheet draws the one that holds.
  defp more(assigns) do
    assigns =
      assign(
        assigns,
        :left_out,
        for(n <- 1..@tile_most, n < assigns.count, do: {n, assigns.count - n})
      )

    ~H"""
    <%= for {shown, rest} <- @left_out do %>
      <.link :if={@href} patch={@href} class="link-button falls__more" data-role="falls-more" data-shown={shown}><%= ngettext("%{count} older", "%{count} older", rest) %></.link>
      <span :if={!@href} class="falls__more" data-role="falls-more" data-shown={shown}><%= ngettext("%{count} older", "%{count} older", rest) %></span>
    <% end %>
    """
  end

  attr(:fall, :map, required: true)
  attr(:item, :string, required: true)
  attr(:chosen, :boolean, required: true)
  attr(:longest, :integer, required: true)

  defp fall(assigns) do
    assigns = assign(assigns, name: name(assigns.fall), detected: assigns.fall.kind == "detected")

    ~H"""
    <li class="fall" data-role="fall" data-key={@fall.key} data-chosen={@chosen}>
      <div class="fall__name">
        <button
          type="button"
          phx-click="crash_fall"
          phx-value-item={@item}
          phx-value-fall={@fall.key}
          aria-pressed={to_string(@chosen)}
        ><span data-role="fall-name" data-name-slot title={@name}><%= @name %></span></button>
        <.link :if={@detected and is_nil(@fall.name)} navigate={naming(@fall)} class="link-button"><%= gettext("Give a name") %></.link>
      </div>
      <span class={["fall__depth", not @detected && "fall__kind"]} data-role="fall-depth"><%= if @detected, do: depth_figure(@fall.decline), else: pgettext("crash kind", "manual") %></span>
      <span class="fall__bar" data-role="fall-bar" aria-hidden="true"><i :for={{part, days} <- parts(@fall)} data-part={part} style={"width: #{width(days, @longest)}%"}></i></span>
      <span class="fall__total" data-role="fall-total"><%= lasted(days(@fall)) %></span>
      <dl class="fall__dates" data-role="fall-dates">
        <div>
          <dt><%= if @detected, do: pgettext("crash", "High"), else: pgettext("crash", "Start") %></dt>
          <dd><%= Format.date(@fall.start) %></dd>
        </div>
        <div>
          <dt><%= pgettext("crash", "Low") %></dt>
          <dd><%= Format.date(@fall.trough) %></dd>
          <dd class="fall__after"><%= after_days(Date.diff(@fall.trough, @fall.start)) %></dd>
        </div>
        <div :if={@detected}>
          <dt><%= pgettext("crash", "Recovered") %></dt>
          <dd><%= if @fall.recovered_on, do: Format.date(@fall.recovered_on), else: gettext("still running") %></dd>
          <dd :if={@fall.recovered_on} class="fall__after"><%= after_days(Date.diff(@fall.recovered_on, @fall.trough)) %></dd>
        </div>
      </dl>
    </li>
    """
  end

  attr(:id, :string, required: true)
  attr(:summary, :map, required: true)
  attr(:currency, :string, required: true)

  defp closes(assigns) do
    ~H"""
    <details id={@id} class="perf-table-disclosure crash-falls__closes" data-role="crash-chart-closes" phx-hook="DisclosureState">
      <summary><%= gettext("Closes in the period, %{currency}", currency: @currency) %></summary>
      <Figures.key_figures label={gettext("Closes in the period, %{currency}", currency: @currency)}>
        <:figure
          :for={{label, close} <- [
            {pgettext("crash chart", "First"), @summary.first},
            {pgettext("crash", "Low"), @summary.low},
            {pgettext("crash", "High"), @summary.high},
            {pgettext("crash chart", "Last"), @summary.last}
          ]}
          label={label}
          line={Format.date(close.date)}
        ><%= Format.money(close.close) %></:figure>
      </Figures.key_figures>
    </details>
    """
  end

  # The windows the switch draws: „Ab 10 %“ leaves the dips out. A window by
  # hand has no depth and stays.
  defp from_depth(%{windows: windows} = card, "crash"),
    do: %{card | windows: Enum.reject(windows, &(&1.depth == :dip))}

  defp from_depth(card, _depth), do: card

  defp depth_label("dip"), do: pgettext("crash depth", "From 5%")
  defp depth_label("crash"), do: pgettext("crash depth", "From 10%")

  # Whether a fall the switch draws runs today.
  defp running(:crash, _depth), do: gettext("a crash is running")
  defp running(:dip, "dip"), do: gettext("a dip is running")
  defp running(_none, "dip"), do: gettext("no fall is running")
  defp running(_none, "crash"), do: gettext("no crash is running")

  defp none("dip"), do: gettext("No fall of 5% or more in this period.")
  defp none("crash"), do: gettext("No fall of 10% or more in this period.")

  # How far below its high a close is, as every depth of this widget reads: one
  # decimal, and where that would reach a threshold the value does not (ADR-0058
  # §2 compares it exactly), two, cut and not rounded: 9.96 % reads „−9,96 %“,
  # so a dip never says 10 % beside „Ab 10 %“.
  defp depth_figure(%Decimal{} = share) do
    percent = Decimal.mult(share, 100)

    reached? = fn figure, threshold ->
      figure |> Decimal.abs() |> Decimal.compare(Decimal.mult(threshold, 100)) != :lt
    end

    if Enum.any?(
         [PeakTrough.threshold(:dip), PeakTrough.threshold(:crash)],
         &(reached?.(Decimal.round(percent, 1), &1) and not reached?.(percent, &1))
       ),
       do:
         percent
         |> Decimal.round(2, :down)
         |> Format.plain_signed_decimal(2)
         |> Format.in_percent(),
       else: Format.signed_percentage(share)
  end

  defp depth_figure(none), do: Format.signed_percentage(none)

  # The line under the count. The windows drawn by hand stand in the list beside
  # the falls counted, each marked there, so the line names how many those are, as
  # the page Risk does; a tile has no room for it and keeps it for a screen reader.
  defp counted(assigns) do
    ~H"""
    <%= counted_over(@card, @detected) %><span :if={@manual > 0} class={not @whole && "visually-hidden"}> · <%= ngettext("%{count} manual", "%{count} manual", @manual) %></span>
    """
  end

  # The months the falls are counted over: an ended period by its own, a running
  # one since the plot starts, or since the oldest fall counted where that began
  # before (a fall under way as the period begins).
  defp counted_over(%{drawn_from: from, to: to, today: today}, falls) do
    if Date.compare(to, today) == :lt do
      gettext("%{from} to %{to}", from: Format.month(from), to: Format.month(to))
    else
      since = Enum.min([from | Enum.map(falls, & &1.start)], Date)
      gettext("since %{month}", month: Format.month(since))
    end
  end

  # A fall's name, or its kind and the month of its high.
  defp name(%{name: name}) when is_binary(name), do: name

  defp name(%{depth: :dip, start: start}),
    do: gettext("Dip from %{month}", month: Format.month(start))

  defp name(%{start: start}), do: gettext("Crash from %{month}", month: Format.month(start))

  # The form on the page Risk that names this window (the closed list of forms
  # an address may open, `PortfolixirWeb.Risk.CrashSection`). The fragment is
  # what scrolls there: LiveView puts a page it navigates to without one back
  # to its top, a frame after the form has taken the focus.
  defp naming(fall) do
    "/risk?" <>
      URI.encode_query(form: "name", crash: fall.key) <> "#crash-window-edit-form"
  end

  # -- durations ------------------------------------------------------------------

  # Calendar days from the high to the recovery, to today while it runs, and to
  # the low of a window drawn by hand.
  defp days(fall), do: Date.diff(fall.end, fall.start)

  # A fall's bar: the way down, then the way back, or what of it a running fall
  # has behind it.
  defp parts(%{kind: "manual"} = fall), do: [{"down", days(fall)}]

  defp parts(fall) do
    down = Date.diff(fall.trough, fall.start)
    [{"down", down}, {if(fall.running, do: "open", else: "back"), days(fall) - down}]
  end

  defp width(_days, 0), do: "0.0"
  defp width(days, longest), do: :erlang.float_to_binary(days / longest * 100, decimals: 1)

  defp lasted(days) do
    case span_of(days) do
      {:months, count} -> ngettext("%{count} month", "%{count} months", count)
      {:days, count} -> ngettext("%{count} day", "%{count} days", count)
    end
  end

  defp after_days(days) do
    case span_of(days) do
      {:months, count} -> ngettext("after %{count} mo.", "after %{count} mo.", count)
      {:days, count} -> ngettext("after %{count} day", "after %{count} days", count)
    end
  end

  defp span_of(days) when days >= @months_from, do: {:months, round(days / @days_a_month)}
  defp span_of(days), do: {:days, days}

  # -- the plot -------------------------------------------------------------------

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

  # The course the plot draws: the closes thinned to about `@max_points`,
  # their first, last, lowest and highest kept, as the plot's points.
  defp plot_points(points), do: points |> thin() |> Enum.map(&%{date: &1.date, value: &1.close})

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

  # A fall as the plot's span, which the plot clips to the period; the chosen
  # one with the words over it.
  defp span(fall, chosen) do
    %{
      from: fall.start,
      to: fall.end,
      pale: fall.depth == :dip,
      key: fall.key,
      chosen: fall.key == chosen.key,
      label: name(fall),
      figure: fall.decline && depth_figure(fall.decline)
    }
  end
end
