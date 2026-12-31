defmodule PortfolixirWeb.Dashboard.Widgets.Cycle do
  @moduledoc """
  The widget „Bitcoin-Zyklus“ `bitcoin_cycle` (ADR-0060 §11; ADR-0062
  §12; Sprint 31 closing act, DS5; Sprint 32 L2 and L3; Sprint 38 K5,
  ADR-0062's amendment of 2026-12-08, points 1 and 2, and boards 02 ③ and
  03 of `ux-design-2026-12-08-sprint38/`).

  The first security with the cycle view (by name, as
  `SecurityCycles.views/0` orders them) draws its own picture on the one
  plot every tile draws (`PortfolixirWeb.Components.ChartPlot`):

    * the figure is the day in the cycle, the days from the last
      confirmed halving to today; its line names the security and that
      halving, at XL also the last close and its date;
    * the next low's and the next top's analog bands, each with its state,
      both ends of its price range, its window and the n of each part it
      is the hull of (ADR-0060 §5, §8: never a single date or price), or
      that no part has enough data, with the parts' n: at L the
      companions, at XL a column at the picture's left;
    * the open window's low so far, not final until the next halving
      (ADR-0060 §2): its price, its date and its fall from the window's
      top; at L under the bands across the tile, at XL in the next low's
      cell, there also the days after that top and, for a low after the
      band's window, the days after the band's end;
    * the picture: the closes since that halving on a logarithmic axis,
      the halvings as rules (the next one, an estimate, dashed), the day
      as a hairline, and each band a window in time by a range in price, a
      wash with an edge at its start and its end, the running one
      stronger; at XL each band's name in the free room beside it where it
      fits whole; a line under the plot names what it draws.

  Every figure is the cycles read `GET /api/v1/securities/:id/cycles`
  answers and the security's stored closes in their display basis
  (`GET /api/v1/securities/:id/quotes`, its `adjusted_close`); nothing is
  computed anew and nothing is fitted. No word says what to do: the
  footer says that a band is no price target, the ⓘ that it is no
  forecast. The security page's cycle chart (`CycleChart`) is its own
  drawing and is not embedded.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Components.CycleChart
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # About this many closes on the plot; the first, the last, the lowest
  # and the highest are always kept.
  @max_points 300

  @doc """
  The closes the picture draws, read once on the page's mount: the first
  security's split-adjusted closes since its last confirmed halving up to
  today, positive ones only (a log axis has no place for others), as
  `%{security_id, points: [%{date, close}]}`; `nil` without a security
  with the view.
  """
  @spec closes([map()]) :: %{security_id: integer(), points: [map()]} | nil
  def closes([payload | _rest]) do
    case halving(payload) do
      %Date{} = from ->
        points =
          payload.security_id
          |> Quotes.adjusted_range(from, Clock.today())
          |> Enum.filter(&match?(%Decimal{}, &1.close))
          |> Enum.filter(&Decimal.gt?(&1.close, 0))
          |> Enum.map(&%{date: &1.date, close: &1.close})

        %{security_id: payload.security_id, points: points}

      nil ->
        nil
    end
  end

  def closes(_none), do: nil

  attr(:item, :map, required: true)
  attr(:views, :list, required: true, doc: "the cycles reads of the securities with the view")
  attr(:closes, :any, default: nil, doc: "`closes/1`, for the picture")

  attr(:href, :any,
    required: true,
    doc: "a payload's chart link, a function: the security's name links it (Sprint 41 F4)"
  )

  @doc "The widget at its size."
  def widget(assigns) do
    payload = List.first(assigns.views)
    xl = assigns.item.size == "XL"

    assigns =
      assign(assigns,
        payload: payload,
        xl: xl,
        cycle: payload && cycle(payload, assigns.closes, xl)
      )

    ~H"""
    <Widget.frame
      id={"dashboard-cycles" <> @item.uid}
      item={@item}
      title={Widgets.title("bitcoin_cycle")}
      class="widget--single-form"
      scope_label={@cycle && scope(@xl)}
    >
      <:info>
        <%= gettext(
          "The range the stored cycles give from the current anchors, with its n and both ends: not a forecast."
        ) %>
      </:info>
      <:shared>
        <%= if @cycle do %>
          <%!-- Sprint 38 K5 (board 03 „Bitcoin-Zyklus“ L · XL): the day
               in the cycle as the figure; the security and its last
               confirmed halving on the line, at XL also the last close; at
               L the two bands as companions, each with both ends, its
               window and its n (ADR-0060 §8). --%>
          <Widget.short role="cycle-day">
            <:figure>
              <Widget.figure size={:m}><%= gettext("Day %{day}", day: @cycle.day) %></Widget.figure>
            </:figure>
            <:line>
              <%!-- Sprint 41 F4: the foot's „Ganze Ansicht →“ was the
                   widget's one way to its security; its name is that way
                   now, to the chart with the cycles on. --%>
              <a href={@href.(@payload)} data-role="cycle-security" data-name-slot title={@payload.security_name}><%= @payload.security_name %></a>
              <span data-role="cycle-halving">· <%= gettext("since the halving of %{date}", date: Format.date(@cycle.halving)) %></span>
              <span :if={@xl and @cycle.last != nil} data-role="cycle-last-close">· <%= pgettext("cycle line", "close") %> <span class="num"><%= Format.money(@cycle.last.close) %></span> <%= @payload.currency_code %> <%= pgettext("cycle line", "on %{date}", date: Format.date(@cycle.last.date)) %></span>
            </:line>
            <:companion :if={not @xl}>
              <.bands events={@cycle.events} currency={@payload.currency_code} />
            </:companion>
          </Widget.short>
          <%!-- The picture (board 02 ③; ADR-0062's amendment of
               2026-12-08, point 1): the closes since the halving on a log
               axis on K1's plot, the halvings as rules, the bands as
               windows by price ranges; at XL the bands at its left. At L
               the low so far is the body's first line: in a band's cell
               it wrapped and made the tile taller than its four units,
               which a body never does (Sprint 34 G1). --%>
          <div class="widget-cycle__body" data-slot="body" data-role="cycle-body">
            <div class={["widget-cycle", @xl && "widget-cycle--xl"]}>
              <.bands :if={@xl} events={@cycle.events} low={@cycle.low} currency={@payload.currency_code} />
              <p :if={not @xl and @cycle.low != nil} class="widget-cycle__low num" data-role="cycle-low-so-far"><.low low={@cycle.low} currency={@payload.currency_code} /></p>
              <div class="widget-cycle__picture">
                <%= if @cycle.drawn? do %>
                  <div class="widget-cycle__plot" data-plot-slot>
                    <ChartPlot.course
                      id={"dashboard-cycle-plot" <> @item.uid}
                      label={gettext("%{name}: the closes since the halving of %{date} on a log axis, with the next low's and the next top's analog bands", name: @payload.security_name, date: Format.date(@cycle.halving))}
                      points={@cycle.points}
                      unit={{:money, @payload.currency_code}}
                      scale={:log}
                      domain={@cycle.domain}
                      marks={@cycle.marks}
                      boxes={@cycle.boxes}
                      dates={@cycle.dates}
                      role="cycle-plot"
                    />
                  </div>
                  <ul class="cycle-plot__legend" data-role="cycle-legend">
                    <li><span class="cycle-plot__swatch cycle-plot__swatch--course" aria-hidden="true"></span><%= gettext("Close, log axis") %></li>
                    <li><span class="cycle-plot__swatch cycle-plot__swatch--halving" aria-hidden="true"></span><%= if @cycle.estimated?, do: gettext("Halving, dashed: estimated"), else: gettext("Halving") %></li>
                    <li :if={@cycle.boxes != []}><span class="cycle-plot__swatch cycle-plot__swatch--band" aria-hidden="true"></span><%= if @xl, do: gettext("Analog band: a window by a price range"), else: gettext("Analog band") %></li>
                    <li><span class="cycle-plot__swatch cycle-plot__swatch--today" aria-hidden="true"></span><%= gettext("today") %></li>
                  </ul>
                <% else %>
                  <p class="hint" data-role="cycle-no-picture">
                    <%= gettext("Fewer than two closes since the halving: no picture.") %>
                  </p>
                <% end %>
              </div>
            </div>
          </div>
        <% else %>
          <p class="hint" data-role="cycles-empty">
            <%= gettext("No security shows the cycle view yet.") %>
          </p>
        <% end %>
      </:shared>
    </Widget.frame>
    """
  end

  attr(:events, :list, required: true)
  attr(:low, :any, default: nil, doc: "`low_so_far/2`, for the next low's cell")
  attr(:currency, :string, required: true)

  # The two bands as companions (board 03): each its event and state over
  # both ends of its price range, its window and the n of each part it is
  # the hull of; an event without a band says so, with each part's n. At XL
  # the next low's cell ends with the open window's low so far.
  defp bands(assigns) do
    ~H"""
    <dl class="widget-companions widget-cycle__bands" data-anatomy="companions" data-role="cycle-bands">
      <div
        :for={event <- @events}
        class="widget-companions__cell widget-cycle__band"
        data-role="cycle-band"
        data-event={event.event}
      >
        <dt><%= event_head(event) %></dt>
        <%= if event.band do %>
          <dd class="num" data-role="cycle-band-price"><%= price_text(event.band.price) %><small class="value-suffix"> <%= @currency %></small></dd>
          <dd class="widget-cycle__band-sub num" data-role="cycle-band-window"><%= Format.date(event.band.window.from) %> – <%= Format.date(event.band.window.to) %></dd>
          <dd class="widget-cycle__band-sub" data-role="cycle-band-parts"><%= parts_text(event.parts, &is_nil(&1.reason)) %></dd>
        <% else %>
          <dd class="widget-cycle__band-sub" data-role="cycle-band-reason"><%= absent_text(event.reason) %></dd>
          <dd class="widget-cycle__band-sub" data-role="cycle-band-parts"><%= parts_text(event.parts, fn _part -> true end) %></dd>
        <% end %>
        <dd
          :if={event.event == :next_low and @low != nil}
          class="widget-cycle__band-sub num"
          data-role="cycle-low-so-far"
        ><.low low={@low} currency={@currency} /></dd>
      </div>
    </dl>
    """
  end

  attr(:low, :map, required: true, doc: "`low_so_far/2`")
  attr(:currency, :string, required: true)

  # The low so far's line; it breaks only between its parts.
  defp low(assigns) do
    ~H"""
    <%= gettext("Low so far") %> <span><%= Format.decimal(@low.close, 2) %> <%= @currency %></span> <span><%= pgettext("cycle line", "on %{date}", date: Format.date(@low.date)) %></span><%= for part <- @low.parts do %> · <span><%= part %></span><% end %>
    """
  end

  # -- what the tile draws -------------------------------------------------------

  # The day, the bands and the picture of one security's cycles read; the
  # closes are `closes/1`'s where they are this security's.
  defp cycle(payload, closes, xl) do
    halving = halving(payload)
    today = Clock.today()
    events = events(payload)

    points =
      case closes do
        %{security_id: id, points: points} when id == payload.security_id -> points
        _other -> []
      end

    next = next_halving(payload)
    last = domain_end(halving, today, events, points, next)

    %{
      day: Date.diff(today, halving),
      halving: halving,
      last: List.last(points),
      events: events,
      low: low_so_far(payload, xl),
      drawn?: match?([_, _ | _], points),
      points: points |> thin() |> Enum.map(&%{date: &1.date, value: &1.close}),
      domain: {halving, last},
      estimated?: next != nil,
      marks: marks(halving, next, today),
      boxes: for(event <- events, event.band, do: box(event, payload.currency_code, xl)),
      dates: dates(halving, next, last)
    }
  end

  # The last confirmed halving: the open window's start.
  defp halving(payload) do
    case payload.halvings |> Enum.filter(& &1.confirmed) |> List.last() do
      %{date: %Date{} = date} -> date
      _none -> nil
    end
  end

  defp next_halving(%{next_halving: %{date: %Date{}} = next}), do: next
  defp next_halving(_payload), do: nil

  # The time axis runs from the halving to the latest of today, the last
  # close, the next halving and the bands' ends, and a twentieth of that
  # span beyond, so no band ends on the plot's edge.
  defp domain_end(halving, today, events, points, next) do
    ends =
      [today] ++
        Enum.map(points, & &1.date) ++
        for(event <- events, event.band, do: event.band.window.to) ++
        if(next, do: [next.date], else: [])

    latest = Enum.max(ends, Date)
    Date.add(latest, max(div(Date.diff(latest, halving), 20), 1))
  end

  # The halving at the plot's left edge, the next one dashed (an
  # estimate), and the day.
  defp marks(halving, next, today) do
    [%{date: halving, key: "halving"}] ++
      if(next, do: [%{date: next.date, key: "next-halving", estimated: true}], else: []) ++
      [%{date: today, key: "today", today: true}]
  end

  # Under the plot the halvings' months, the estimated one „≈“, and the
  # axis' last month where no halving's stands near it.
  defp dates(halving, next, last) do
    halvings =
      [%{date: halving, text: Format.month(halving)}] ++
        if(next, do: [%{date: next.date, text: "≈ " <> Format.month(next.date)}], else: [])

    span = max(Date.diff(last, halving), 1)

    if Enum.any?(halvings, &(Date.diff(&1.date, halving) / span > 0.7)),
      do: halvings,
      else: halvings ++ [%{date: last, text: Format.month(last)}]
  end

  # A band as the plot's box: its window by its price range, running while
  # its window has begun without a close inside it; at XL its name and its
  # range, rounded as the security page's chart labels it (its name alone
  # in the privacy mode).
  defp box(event, currency, xl) do
    band = event.band

    %{
      from: band.window.from,
      to: band.window.to,
      low: band.price.from,
      high: band.price.to,
      running: event.state == :running,
      key: Atom.to_string(event.event),
      label: if(xl, do: box_label(event, currency))
    }
  end

  defp box_label(event, currency) do
    name =
      case event.event do
        :next_low -> gettext("Low band")
        :next_top -> gettext("Top band")
      end

    if PrivacyMode.on?(),
      do: name,
      else: name <> " " <> CycleChart.price_range(event.band.price, currency)
  end

  defp scope(false), do: gettext("Analog band, no price target")

  defp scope(true),
    do: gettext("Analog band from the stored cycles, no price target · log axis")

  # The closes the plot draws: about `@max_points`, their first, last,
  # lowest and highest kept.
  defp thin(points) when length(points) <= @max_points, do: points

  defp thin(points) do
    step = ceil(length(points) / @max_points)
    {low, high} = Enum.min_max_by(points, & &1.close, Decimal)
    keep = MapSet.new([hd(points).date, List.last(points).date, low.date, high.date])

    points
    |> Enum.with_index()
    |> Enum.filter(fn {point, index} -> rem(index, step) == 0 or point.date in keep end)
    |> Enum.map(&elem(&1, 0))
  end

  # -- the bands' words ----------------------------------------------------------

  defp events(%{projection: %{} = projection}),
    do: Enum.filter([projection[:next_low], projection[:next_top]], & &1)

  defp events(_payload), do: []

  defp event_head(%{band: nil} = event), do: event_label(event.event)

  defp event_head(event),
    do: event_label(event.event) <> " · " <> CycleChart.state_text(event)

  defp event_label(:next_low), do: gettext("Next low")
  defp event_label(:next_top), do: gettext("Next top")

  # Both ends of the range, two places, the house's amount form; one mask
  # in the privacy mode.
  defp price_text(%{from: from, to: to}) do
    if PrivacyMode.on?(),
      do: PrivacyMode.hidden(),
      else: "#{Format.decimal(from, 2)} – #{Format.decimal(to, 2)}"
  end

  # The open window's low so far as the read answers it, `nil` without one,
  # with the parts of its line that have their source: the fall from the
  # window's top (`max_drawdown`) and the days after it once that top is an
  # anchor (ADR-0060 §2), and the days after the band's end where the
  # window has ended before the low. The days stand at XL alone: at L they
  # would take a second line from the picture.
  defp low_so_far(%{projection: %{next_low: %{low_so_far: %{} = low} = event}} = payload, xl) do
    open = Enum.find(payload.cycles, &(&1.kind == :open))

    top_parts =
      case open do
        %{top: %{anchor: true} = top, max_drawdown: %Decimal{} = fall} ->
          [gettext("%{change} from the top", change: Format.signed_percent(fall) <> "%")] ++
            if(xl, do: [after_top(Date.diff(low.date, top.date))], else: [])

        _no_anchor ->
          []
      end

    %{
      close: low.close,
      date: low.date,
      parts: top_parts ++ if(xl, do: after_band(event), else: [])
    }
  end

  defp low_so_far(_payload, _xl), do: nil

  defp after_top(days),
    do: ngettext("%{count} day after the top", "%{count} days after the top", days)

  defp after_band(%{window_ended: true, band: %{window: %{to: to}}, low_so_far: low}) do
    case Date.diff(low.date, to) do
      days when days > 0 ->
        [
          ngettext(
            "%{count} day after the band's end",
            "%{count} days after the band's end",
            days
          )
        ]

      _inside ->
        []
    end
  end

  defp after_band(_event), do: []

  # The parts, each with its time n (ADR-0060 §4). A part's own spaces do
  # not break, so a narrow column wraps between parts, never inside one
  # („n“ on one line and „= 3“ on the next).
  defp parts_text(parts, keep?) do
    parts
    |> Enum.filter(keep?)
    |> Enum.map_join(" · ", fn part ->
      String.replace(
        CycleChart.relation_label(part.relation) <> " n = " <> to_string(part.n_time),
        " ",
        "\u00A0"
      )
    end)
  end

  # An event without a band has no present part (ADR-0060 §5).
  defp absent_text(:no_parts), do: gettext("no part has enough data")
  defp absent_text(reason), do: to_string(reason)
end
