defmodule PortfolixirWeb.Dashboard.Widgets.Cycle do
  @moduledoc """
  The widget „Bitcoin-Zyklus“ `bitcoin_cycle` (ADR-0060 §11; ADR-0062
  §12; Sprint 31 closing act, DS5; Sprint 32 L2 and L3; Sprint 38 K5,
  ADR-0062's amendment of 2026-12-08, points 1 and 2, and boards 02 ③ and
  03 of `ux-design-2026-12-08-sprint38/`).

  The first security with the cycle view (by name, as
  `SecurityCycles.views/0` orders them), in every size the same parts
  (Sprint 46 C3 and C4; ADR-0062's third amendment of 2027-01-01; board 01 ⑨
  of `ux-design-2027-01-01-sprint46/`):

    * the day in the cycle, the days from the last confirmed halving to
      today, and on its line the security and that halving;
    * the key figures: the last close, the open window's low so far, its fall
      from the window's top (not final until the next halving; ADR-0060 §2)
      and the next halving; L has the two of the low;
    * the picture on the one plot every tile draws
      (`PortfolixirWeb.Components.ChartPlot`), as wide as the tile but at L on
      the grid, where it stands beside the figures: the closes since that
      halving on a logarithmic axis, in thousands where no value of it is under
      a thousand, the last one named „heute“ or by its day; the next halving as
      a dashed rule and each band a window in time by a range in price, both
      named where they stand (Sprint 46 C5), so no legend is beside it;
    * the next low's and the next top's analog bands, each with both ends of
      its price range and of its window, the n it rests on and its state
      (ADR-0060 §5, §8: never a single date or price), or that no part has
      enough data: „Zeile“ has them as a table, L and XL as short lines. The
      prices are rounded to three digits, the exact one in the tooltip. Each
      way into a band with its own n stands behind „Die Wege der Bänder“, at L
      and XL in the ⓘ;
    * for a low after its band's window a sentence with the days between, but
      at L, which has no room for it.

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
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Missing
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
    size = assigns.item.size

    assigns =
      assign(assigns,
        payload: payload,
        top: get_in(payload, [Access.key(:projection), Access.key(:next_top)]) || %{},
        size: size,
        cycle: payload && cycle(payload, assigns.closes)
      )

    ~H"""
    <Widget.frame
      id={"dashboard-cycles" <> @item.uid}
      item={@item}
      title={Widgets.title("bitcoin_cycle")}
      class="widget--single-form"
      scope_label={@cycle && gettext("Analog band, no price target")}
    >
      <:info>
        <%= gettext(
          "The range the stored cycles give from the current anchors, with its n and both ends: not a forecast."
        ) %>
      </:info>
      <:info :if={@top[:provisional_anchor]}>
        <%= gettext("“provisional”: the next top also counts from the low so far, which a lower close moves. It is final once the window closes with the next halving.") %>
      </:info>
      <:info :if={@top[:agree_reason] == :parts_disjoint}>
        <%= gettext("The ways to the next top disagree: the band covers them all, and no way leads to a part in its middle. The security's chart draws each way.") %>
      </:info>
      <:info :for={event <- if(@cycle && @size != "row", do: @cycle.events, else: [])}>
        <%= ways_text(event) %>
      </:info>
      <:shared>
        <%= if @cycle do %>
          <%!-- L stands beside other tiles, whose figures and lines share two
               tracks; the wide sizes set the line beside the figure. --%>
          <.day :if={@size == "L"} payload={@payload} cycle={@cycle} href={@href.(@payload)} />
          <div :if={@size != "L"} class="cycle-day">
            <.day payload={@payload} cycle={@cycle} href={@href.(@payload)} />
          </div>
          <div class="widget-cycle__body" data-slot="body" data-role="cycle-body">
            <div class={["cycle-parts", part_class(@size)]}>
              <.key_figures cycle={@cycle} currency={@payload.currency_code} few={@size == "L"} />
              <.picture uid={@item.uid} payload={@payload} cycle={@cycle} />
              <%= if @cycle.events != [] do %>
                <.band_table :if={@size == "row"} events={@cycle.events} currency={@payload.currency_code} />
                <.bands :if={@size != "row"} events={@cycle.events} currency={@payload.currency_code} />
              <% end %>
              <p :if={@size != "L" and @cycle.low != nil and @cycle.low.after_band != nil} class="cycle-parts__note" data-role="cycle-after-band"><%= ngettext("The low so far came %{count} day after the end of the band “Next low”.", "The low so far came %{count} days after the end of the band “Next low”.", @cycle.low.after_band) %></p>
              <.ways :if={@size == "row" and @cycle.events != []} id={"dashboard-cycle-ways" <> @item.uid} events={@cycle.events} />
            </div>
          </div>
        <% else %>
          <Missing.note role="cycles-empty" ways={[Missing.securities()]}>
            <%= gettext("No security shows the cycle view yet.") %>
            <:more><%= gettext("It comes with the halving chain, set in a security's form.") %></:more>
          </Missing.note>
        <% end %>
      </:shared>
    </Widget.frame>
    """
  end

  defp part_class("L"), do: "cycle-parts--l"
  defp part_class("XL"), do: "cycle-parts--xl"
  defp part_class(_row), do: nil

  attr(:payload, :map, required: true)
  attr(:cycle, :map, required: true)
  attr(:href, :string, required: true)

  defp day(assigns) do
    ~H"""
    <Widget.short role="cycle-day">
      <:figure>
        <Widget.figure size={:m}><%= gettext("Day %{day}", day: @cycle.day) %></Widget.figure>
      </:figure>
      <:line>
        <a href={@href} data-role="cycle-security" data-name-slot title={@payload.security_name}><%= @payload.security_name %></a>
        <span data-role="cycle-halving"><%= gettext("since the halving of %{date}", date: Format.date(@cycle.halving)) %></span>
      </:line>
    </Widget.short>
    """
  end

  attr(:uid, :string, required: true)
  attr(:payload, :map, required: true)
  attr(:cycle, :map, required: true)

  defp picture(assigns) do
    ~H"""
    <div class="widget-cycle__picture">
      <%= if @cycle.drawn? do %>
        <p class="widget-cycle__unit" data-role="cycle-unit"><%= if @cycle.thousands?, do: gettext("Thousand %{currency}, logarithmic", currency: @payload.currency_code), else: gettext("%{currency}, logarithmic", currency: @payload.currency_code) %></p>
        <div class="widget-cycle__plot" data-plot-slot>
          <ChartPlot.course
            id={"dashboard-cycle-plot" <> @uid}
            label={gettext("%{name}: the closes since the halving of %{date} on a log axis, with the next low's and the next top's analog bands", name: @payload.security_name, date: Format.date(@cycle.halving))}
            points={@cycle.points}
            unit={{if(@cycle.thousands?, do: :thousands, else: :money), @payload.currency_code}}
            scale={:log}
            domain={@cycle.domain}
            marks={@cycle.marks}
            boxes={@cycle.boxes}
            last_name={@cycle.last_name}
            dates={:years}
            role="cycle-plot"
          />
        </div>
      <% else %>
        <p class="hint" data-role="cycle-no-picture">
          <%= gettext("Fewer than two closes since the halving: no picture.") %>
        </p>
      <% end %>
    </div>
    """
  end

  attr(:cycle, :map, required: true)
  attr(:currency, :string, required: true)
  attr(:few, :boolean, required: true, doc: "the two of the low alone")

  defp key_figures(assigns) do
    %{cycle: cycle, few: few} = assigns

    assigns =
      assign(assigns,
        last: if(few, do: nil, else: cycle.last),
        low: cycle.low,
        next: if(few, do: nil, else: cycle.next)
      )

    ~H"""
    <Figures.key_figures
      :if={@last || @low || @next}
      label={Widgets.title("bitcoin_cycle")}
      data-role="cycle-figures"
    >
      <:figure :if={@last} label={gettext("Last close")} line={dated(@currency, @last.date)}><.price value={@last.close} /></:figure>
      <:figure :if={@low} label={gettext("Low so far")} line={dated(@currency, @low.date)}><.price value={@low.close} /></:figure>
      <:figure :if={@low && @low.fall} label={gettext("Low to top")} line={ngettext("after %{count} day", "after %{count} days", @low.after_top)}><%= Format.signed_percentage(@low.fall) %></:figure>
      <:figure :if={@next} label={gettext("Next halving")} line={gettext("estimated")}><%= Format.month(@next.date) %></:figure>
    </Figures.key_figures>
    """
  end

  defp dated(currency, date), do: currency <> ", " <> Format.date(date)

  attr(:events, :list, required: true)
  attr(:currency, :string, required: true)

  # A band a row, its figures under one head with the unit (the amendment's
  # point 2); under 564 px of room the stylesheet turns it, a band a column.
  # The roles are written out, because a table drawn as a grid loses its own.
  defp band_table(assigns) do
    ~H"""
    <table class="band-table" role="table" aria-label={gettext("The next low's and the next top's analog bands")} data-role="cycle-band-table">
      <thead role="rowgroup">
        <tr role="row">
          <th role="columnheader" scope="col"><%= gettext("Band") %><span class="band-table__unit is-turned">, <%= @currency %></span></th>
          <th role="columnheader" scope="col"><%= gettext("Price from") %><span class="band-table__unit">, <%= @currency %></span></th>
          <th role="columnheader" scope="col"><%= gettext("Price to") %><span class="band-table__unit">, <%= @currency %></span></th>
          <th role="columnheader" scope="col"><%= gettext("Time from") %></th>
          <th role="columnheader" scope="col"><%= gettext("Time to") %></th>
          <th role="columnheader" scope="col"><%= gettext("Cycles (n)") %></th>
          <th role="columnheader" scope="col"><%= gettext("State") %></th>
        </tr>
      </thead>
      <tbody role="rowgroup">
        <tr :for={event <- @events} role="row" data-role="cycle-band" data-event={event.event}>
          <th role="rowheader" scope="row"><%= event_label(event.event) %></th>
          <td role="cell" data-role="cycle-band-price"><.rounded value={event.band && event.band.price.from} /></td>
          <td role="cell" data-role="cycle-band-price"><.rounded value={event.band && event.band.price.to} /></td>
          <td role="cell" data-role="cycle-band-dates"><%= Format.date(event.band && event.band.window.from) %></td>
          <td role="cell" data-role="cycle-band-dates"><%= Format.date(event.band && event.band.window.to) %></td>
          <td role="cell" data-role="cycle-band-n"><%= counted(event) %></td>
          <td role="cell" data-role="cycle-band-state"><%= state(event) %></td>
        </tr>
      </tbody>
    </table>
    """
  end

  attr(:id, :string, required: true)
  attr(:events, :list, required: true)

  # What „Zyklen (n)“ of the table is the least and the most of (ADR-0060 §4):
  # each way into a band with its own n.
  defp ways(assigns) do
    ~H"""
    <details id={@id} class="perf-table-disclosure cycle-parts__ways" data-role="cycle-ways" phx-hook="DisclosureState">
      <summary><%= gettext("The ways of the bands") %></summary>
      <table class="band-ways">
        <thead>
          <tr>
            <th scope="col"><%= gettext("Way") %></th>
            <th scope="col"><%= gettext("Band") %></th>
            <th scope="col"><%= gettext("Cycles (n)") %></th>
          </tr>
        </thead>
        <tbody>
          <%= for event <- @events, part <- counted_parts(event) do %>
            <tr data-event={event.event}>
              <th scope="row"><%= CycleChart.relation_label(part.relation) %></th>
              <td><%= event_label(event.event) %></td>
              <td><%= part.n_time %></td>
            </tr>
          <% end %>
        </tbody>
      </table>
    </details>
    """
  end

  # The ways a band is the hull of; without a band every way, each with the n
  # that was not enough.
  defp counted_parts(%{band: nil, parts: parts}), do: parts
  defp counted_parts(%{parts: parts}), do: Enum.filter(parts, &is_nil(&1.reason))

  defp counted(event) do
    case event |> counted_parts() |> Enum.map(& &1.n_time) |> Enum.min_max(fn -> nil end) do
      nil -> "—"
      {n, n} -> to_string(n)
      {least, most} -> gettext("%{least} to %{most}", least: least, most: most)
    end
  end

  attr(:value, :any, required: true)

  # A price as a key figure: whole, and under 100 to its cents.
  defp price(%{value: value} = assigns) do
    if Decimal.lt?(Decimal.abs(value), 100),
      do: ~H"<%= exact(@value) %>",
      else: ~H"<Figures.whole_amount value={@value} />"
  end

  attr(:value, :any, required: true)

  # A band's price to three digits: its ends are a range the stored cycles
  # give, and a cent of them says nothing. The exact one is its tooltip.
  defp rounded(assigns) do
    hidden? = is_nil(Format.amount_attribute(assigns.value))
    assigns = assign(assigns, exact: if(hidden?, do: nil, else: exact(assigns.value)))

    ~H"""
    <span class="whole-amount" title={@exact}><%= if @exact do %><span aria-hidden="true"><%= three_digits(@value) %></span><span class="visually-hidden"><%= @exact %></span><% else %><%= exact(@value) %><% end %></span>
    """
  end

  defp exact(%Decimal{} = value),
    do: Format.decimal(value, if(Decimal.lt?(Decimal.abs(value), 1), do: 4, else: 2))

  defp exact(_none), do: "—"

  defp three_digits(value) do
    places = 3 - (length(Integer.digits(value.coef)) + value.exp)
    value |> Decimal.round(places) |> Format.decimal(max(places, 0))
  end

  attr(:events, :list, required: true)
  attr(:currency, :string, required: true)

  # A band in short, for a tile of a fixed height (the amendment's points 2 and
  # 7): its name, both ends of its price and of its window, the cycles behind
  # it and its state, each in a place of its own.
  defp bands(assigns) do
    ~H"""
    <dl class="cycle-bands" data-role="cycle-bands">
      <div :for={event <- @events} data-role="cycle-band" data-event={event.event}>
        <dt><%= event_label(event.event) %></dt>
        <%= if event.band do %>
          <dd data-role="cycle-band-price"><.rounded value={event.band.price.from} /> <%= pgettext("range", "to") %> <.rounded value={event.band.price.to} /> <%= @currency %></dd>
          <dd data-role="cycle-band-dates"><%= Format.date(event.band.window.from) %> <%= pgettext("range", "to") %> <%= Format.date(event.band.window.to) %></dd>
        <% end %>
        <dd :if={counted_parts(event) != []} data-role="cycle-band-n"><%= cycles_text(event) %></dd>
        <dd data-role="cycle-band-state"><%= state(event) %></dd>
      </div>
    </dl>
    """
  end

  defp cycles_text(event) do
    most = event |> counted_parts() |> Enum.map(& &1.n_time) |> Enum.max()
    ngettext("%{n} cycle", "%{n} cycles", most, n: counted(event))
  end

  defp state(%{band: nil} = event), do: absent_text(event.reason)
  defp state(event), do: String.replace(CycleChart.band_state(event), " · ", ", ")

  # Each way into a band with its own n (ADR-0060 §4), for the ⓘ of the sizes
  # that have no room for the list of them.
  defp ways_text(event) do
    ways =
      Enum.map_join(counted_parts(event), ", ", fn part ->
        CycleChart.relation_label(part.relation) <> " (n = #{part.n_time})"
      end)

    name = event_label(event.event)

    if event.band,
      do: gettext("“%{band}” rests on %{ways}.", band: name, ways: ways),
      else: gettext("“%{band}” has no band; its ways: %{ways}.", band: name, ways: ways)
  end

  # -- what the tile draws -------------------------------------------------------

  # The day, the bands and the picture of one security's cycles read; the
  # closes are `closes/1`'s where they are this security's.
  defp cycle(payload, closes) do
    halving = halving(payload)
    today = Clock.today()
    events = events(payload)

    points =
      case closes do
        %{security_id: id, points: points} when id == payload.security_id -> points
        _other -> []
      end

    next = next_halving(payload)
    last = List.last(points)
    thousands? = thousands?(events, points)

    %{
      day: Date.diff(today, halving),
      halving: halving,
      last: last,
      last_name: last_name(last, today),
      events: events,
      low: CycleChart.low_so_far(payload),
      drawn?: match?([_, _ | _], points),
      points: points |> thin() |> Enum.map(&%{date: &1.date, value: &1.close}),
      domain: {halving, domain_end(halving, today, events, points, next)},
      next: next,
      marks: marks(next),
      thousands?: thousands?,
      boxes: for(event <- events, event.band, do: box(event, thousands?))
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

  # The next halving, an estimate, so dashed. The last one is the plot's left
  # edge and needs no rule.
  defp marks(nil), do: []

  defp marks(next),
    do: [%{date: next.date, key: "next-halving", estimated: true, names: [gettext("Halving")]}]

  # Whether the picture's values are written in thousands: where none of them is
  # under one.
  defp thousands?(events, points) do
    prices =
      Enum.map(points, & &1.close) ++
        for(
          %{band: %{price: price}} <- events,
          value <- [price.from, price.to],
          do: value
        )

    prices != [] and Enum.all?(prices, &(Decimal.compare(&1, 1000) != :lt))
  end

  # The last close's name is its day.
  defp last_name(nil, _today), do: []
  defp last_name(%{date: today}, today), do: [gettext("today")]
  defp last_name(%{date: date}, _today), do: [Format.date(date), Format.day_and_month(date)]

  # A band as the plot's box: its window by its price range, and the forms of
  # its name: with both ends of the price, then its word alone; „vorläufig“
  # where there is room for it, since the band's state says it in any case.
  defp box(event, thousands?) do
    band = event.band

    %{
      from: band.window.from,
      to: band.window.to,
      low: band.price.from,
      high: band.price.to,
      key: Atom.to_string(event.event),
      names: box_names(event, thousands?)
    }
  end

  defp box_names(event, thousands?) do
    word =
      case event.event do
        :next_low -> pgettext("halving cycles", "Low")
        :next_top -> pgettext("halving cycles", "Top")
      end

    provisional = &gettext("%{band}, provisional", band: &1)

    case {range(event.band.price, thousands?), is_map(event[:provisional_anchor])} do
      {nil, false} -> [word]
      {nil, true} -> [provisional.(word), word]
      {range, false} -> [word <> " " <> range, word]
      {range, true} -> [provisional.(word <> " " <> range), word <> " " <> range, word]
    end
  end

  # Both ends of a band's price in the plot's unit, none in the privacy mode.
  defp range(%{from: from, to: to}, thousands?) do
    if not PrivacyMode.on?() do
      [low, high] = Enum.sort([from, to], Decimal)

      in_unit(low, thousands?) <>
        " " <> pgettext("range", "to") <> " " <> in_unit(high, thousands?)
    end
  end

  # Rounded as beside the plot; in thousands whole, and under ten to one place.
  defp in_unit(price, false), do: three_digits(price)

  defp in_unit(price, true) do
    thousands = Decimal.div(price, 1000)
    Format.decimal(thousands, if(Decimal.lt?(thousands, 10), do: 1, else: 0))
  end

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

  defp event_label(:next_low), do: gettext("Next low")
  defp event_label(:next_top), do: gettext("Next top")

  # An event without a band has no present part (ADR-0060 §5).
  defp absent_text(:no_parts), do: gettext("no part has enough data")
  defp absent_text(reason), do: to_string(reason)
end
