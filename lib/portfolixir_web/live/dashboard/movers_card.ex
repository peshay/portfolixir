defmodule PortfolixirWeb.Dashboard.MoversCard do
  @moduledoc """
  The Overview's card „Tops und Flops“ (FR-59, idea I32; ADR-0061 §9; board
  `ux-design-2026-11-15-sprint30/04-tops-flops`, A, stacked under 560 px as
  A1; Sprint 30, T3).

  Every figure it shows is `Portfolixir.Portfolios.Performance.Movers.read/3`
  for the widget's scope (the default view, else everything) and the
  window its period reads (the dashboard's period, or the widget's pin,
  translated by the registry's rule, ADR-0062 §5), the read `GET /api/v1/views/:view_id/movers` and
  `GET /api/v1/movers` answer, so the screen and the agent read one ranking.
  The page loads it in the background (`PortfolixirWeb.DashboardLive`) and
  hands it here; this module only draws.

  The anatomy (DESIGN.md → Amendment 2026-11-19 → the card „Tops und
  Flops“):

    * a head — the heading with its ⓘ, which holds the method, and
      „View in Wealth →“, Wealth with the contribution's window as a
      custom range and no `view=` (#1081's rule: a link does not change
      the view Wealth remembers);
    * no control of its own: the period above the dashboard drives it,
      and the frame says which window it reads („folgt · 3M → Quartal“;
      board 05 A supersedes the window chips boards 01 and 03 drew inside
      the widget; Sprint 31 D5);
    * one basis line: the view, the window and its dates, the currency;
      where the view Wealth remembers is not the card's, one sentence under
      it names both, so the link's reader knows Wealth shows another scope
      (as the wealth card's note does; Sprint 30 closing act, correctness
      lens, finding 2);
    * two columns, „Price return“ first and „Contribution“ beside it, each
      with „Highest“ over „Lowest“ as `.attention-item` rows (name left,
      figure right) and the count of what has no answer under them, on the
      contribution's side also the positions whose contribution is exactly
      0, which stand in neither half (board 04 ②: „19 Positionen ohne
      Beitrag im Zeitraum“); a „Day“
      row names its two closes, another row its last close where it is
      before the window's end; a position sold in the window carries
      „sold“, one that counted zero on some days the contribution table's
      marker, and each contribution the table's bar, scaled so the largest
      listed fills 45 %;
    * states: the block skeleton, marked busy, while the read runs; a
      problem note when it failed; „No holdings in this view.“ when the
      scope holds nothing and no position moved in the window.

  **At L** (Sprint 38 C3; board 03 of `ux-design-2026-12-08-sprint38/`;
  ADR-0062's amendment of 2026-12-08, point 2): the head's switch shows
  one ranking, its highest beside its lowest, as many rows a half as the
  tile holds whole — seven where no row carries a second line (the read's
  limit, `limit/0`), fewer where a row keeps its dates, „sold“ or its days
  at zero under its name —, each row's name, figure and signed bar
  (`Widget.row/1` with `widget-row--signed`, board 02's rule 6), and one
  line under them for what is left out and what has no figure („6 more
  with a price return · 2 without a price return: …“). A contribution
  reads without its currency there, which the basis names. The compact
  form keeps five a half.

  In the privacy mode every contribution is the app's mask
  (`PortfolixirWeb.Format.signed_decimal/3`); the percentages, the order,
  the sign colours, the bars and the counts stay (board 04 ④).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.StoredText

  # The rows a half draws at L where no row carries a second line (Sprint
  # 38 C3; board 03: seven in Inter on a 462 × 448 tile; the walk
  # test/browser/dashboard_lists.js measures seven whole in Inter and in
  # DejaVu Sans), and so the limit per half of the widget's read; the
  # compact form keeps the read's default, five.
  @l_rows 7
  @compact_rows 5

  @doc "The limit per half of the widget's read: the rows a half draws at L."
  @spec limit() :: pos_integer()
  def limit, do: @l_rows

  @price_reasons [:no_close_at_start, :no_close_at_end, :no_fx_rate, :one_close_only]

  attr(:item, :map,
    required: true,
    doc: "the layout item (`PortfolixirWeb.Dashboard.Widget.items/3`)"
  )

  attr(:window, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or the loaded card")
  attr(:privacy_mode, :boolean, default: false)

  attr(:active_view, :any,
    default: nil,
    doc: "the view Wealth remembers (`LiveViewScope`), nil for Everything"
  )

  attr(:scope_label, :string, default: nil, doc: "the footer's scope")

  @doc """
  The widget „Tops und Flops“ (ADR-0062 §12): the Overview's card in the
  widget's frame, its window the item's period (`window`, which the frame
  names on `data-window`), its link to Wealth in the footer,
  and its compact form — the two halves as a two-way switch, one name and
  one figure per row (board 06).
  """
  def card(assigns) do
    assigns =
      assigns
      |> assign(:f, figures(assigns.card, assigns.active_view))
      |> assign(:uid, assigns.item.uid)

    ~H"""
    <Widget.frame
      id={"dashboard-movers" <> @uid}
      item={@item}
      title={gettext("Tops and flops")}
      title_id={"movers-title" <> @uid}
      class="movers"
      scope_label={@scope_label}
      full_href={@f && @f.wealth_href}
      full_label={gettext("In Wealth →")}
      full_role="movers-wealth-link"
      data-window={@window}
    >
      <%!-- Sprint 32 L2 (board ux-design-2026-11-25-sprint32/07 ① 2; I1's
           rule): the basis line — the view, the window and its dates, the
           currency — and, where Wealth remembers another view, the
           sentence naming both stand behind ⓘ; the body holds the
           rankings. --%>
      <:info :if={@f && not @f.empty?}>
        <span data-role="movers-basis"><%= @f.basis %></span>
      </:info>
      <:info :if={@f && @f.wealth_view}>
        <span data-role="movers-wealth-view"><%= @f.wealth_view %></span>
      </:info>
      <:info>
        <%= gettext(
          "Price return: the last stored close in the period ÷ the close before the period − 1, both in EUR at the stored exchange rate of their day; income and costs do not count."
        ) %>
      </:info>
      <:info>
        <%= gettext(
          "Contribution: end value − start value − flows + income − costs per position, as “Contribution by position” in Wealth; a position sold in the period counts."
        ) %>
      </:info>
      <:info>
        <%= gettext(
          "Up to seven highest and seven lowest each, at L as many as the tile holds whole; under fourteen the list splits, and no name stands in both halves."
        ) %>
      </:info>
      <:info>
        <%= gettext(
          "No close before the period, none in it, or no exchange rate: no price return. A day without a price counts zero in the contribution, as in Wealth; a position valued on no day, or whose contribution is exactly zero, is counted, not ranked."
        ) %>
      </:info>
      <:info>
        <%= gettext(
          "Day: since each security's previous close, the two dates at the row; the contribution of the latest day with a close."
        ) %>
      </:info>
      <:shared>
        <%= cond do %>
          <% is_nil(@card) -> %>
            <p class="section-skeleton" aria-busy="true" data-role="movers-skeleton"></p>
          <% @card == :error -> %>
            <AppShell.data_note
              severity={:problem}
              id={"movers-error" <> @uid}
              data-role="movers-error"
              clamp
            >
              <%= gettext("Couldn't load the tops and flops.") %>
            </AppShell.data_note>
          <% @f.empty? -> %>
            <p class="empty-state" data-role="movers-empty">
              <%= gettext("No holdings in this view.") %>
            </p>
          <% true -> %>
        <% end %>
        <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1; the
             content table's S): at every width the highest price return, its
             name under it, and the lowest as one row; the rankings are M's
             and L's. --%>
        <.short
          :if={@f && not @f.empty? && @item.size == "S"}
          highest={List.first(half_rows(@f.price_halves, :highest))}
          lowest={List.first(half_rows(@f.price_halves, :lowest))}
          f={@f}
          privacy_mode={@privacy_mode}
        />
        <.medium :if={@f && not @f.empty? && @item.size == "M"} f={@f} />
      </:shared>
      <%!-- Sprint 31 closing act, DS1 (board
           ux-design-2026-11-21-sprint31/02 ②): one ranking at a time, a
           two-way switch the browser holds, as the compact form holds its
           halves; both rankings stay whole in the markup, and the drawing
           shows four rows a half, the rest behind „In Vermögen →“. Since
           Sprint 32 L2 (board 07 ① 9; ③) the switch is the head's, as
           every widget's own switch is. S draws no switch. --%>
      <:switch :if={@f && not @f.empty? && @item.size == "L"}>
        <div
          class="movers-switch segmented-control"
          role="radiogroup"
          aria-label={gettext("Ranking")}
          data-role="movers-switch"
        >
          <label :for={side <- ~w(return contribution)} class="segmented-control__option">
            <input type="radio" name={"movers-side" <> @uid} value={side} checked={side == "return"} />
            <%= side_label(side) %>
          </label>
        </div>
      </:switch>
      <%!-- Sprint 38 C3 (board 03 „Tops und Flops“ L; ADR-0062's
           amendment of 2026-12-08, point 2): the ranking the switch
           shows, its highest and its lowest side by side, as many rows a
           half as the tile holds whole, each with its signed bar, and
           one line under them for what is left out and what has no
           figure. Both rankings stay in the markup; the browser shows
           one. --%>
      <div :if={@f && not @f.empty? && @item.size == "L"} class="movers-l" data-role="movers-l">
        <.side side={:price} f={@f} uid={@uid} privacy_mode={@privacy_mode} />
        <.side side={:contribution} f={@f} uid={@uid} privacy_mode={@privacy_mode} />
      </div>
      <:compact :if={@item.size == "L"}>
        <.compact :if={@f && not @f.empty?} f={@f} uid={@uid} privacy_mode={@privacy_mode} />
      </:compact>
    </Widget.frame>
    """
  end

  attr(:f, :map, required: true)
  attr(:uid, :string, required: true)
  attr(:privacy_mode, :boolean, required: true)

  # The compact form (board 06): „Höchste“ and „Niedrigste“ as a two-way
  # switch, the price return's rows and under them the contribution's,
  # one name and one figure per row. The switch is two radio buttons the
  # browser holds; no event reaches the server.
  defp compact(assigns) do
    assigns = assign(assigns, :compact_rows, @compact_rows)

    ~H"""
    <div class="movers-compact">
      <div class="movers-compact__switch segmented-control" role="radiogroup" aria-label={gettext("Half")}>
        <label :for={half <- [:highest, :lowest]} class="segmented-control__option">
          <input
            type="radio"
            name={"movers-half" <> @uid}
            value={half}
            checked={half == :highest}
          />
          <%= half_label(half) %>
        </label>
      </div>
      <div :for={half <- [:highest, :lowest]} class="movers-compact__half" data-half={half}>
        <h3><%= pgettext("movers", "Price return") %></h3>
        <Widget.row
          :for={entry <- half_rows(@f.price_halves, half) |> Enum.take(@compact_rows)}
          href={"/securities/#{entry.security.id}"}
          data-compact-role="movers-row"
        >
          <:name><%= security_name(entry.security) %></:name>
          <:sub :if={price_dates(entry, @f)}><%= price_dates(entry, @f) %></:sub>
          <:figure>
            <span class={percent_sign_class(entry.return)}><%= Format.signed_percent(entry.return) %>%</span>
          </:figure>
        </Widget.row>
        <h3><%= gettext("Contribution") %></h3>
        <Widget.row
          :for={entry <- half_rows(@f.contribution_halves, half) |> Enum.take(@compact_rows)}
          href={"/securities/#{entry.security.id}"}
          data-compact-role="movers-row"
        >
          <:name><%= security_name(entry.security) %></:name>
          <:sub :if={entry.held_at_end == false}><%= pgettext("movers", "sold") %></:sub>
          <:figure>
            <span class={money_sign_class(entry.contribution)}><%= Format.signed_decimal(entry.contribution, 2) %></span>
          </:figure>
          <:figure_sub :if={not @privacy_mode}>EUR</:figure_sub>
        </Widget.row>
      </div>
    </div>
    """
  end

  # The S list (Sprint 32 L3): the two highest and the two lowest price
  # returns, as the ranking orders them.
  attr(:highest, :map, default: nil)
  attr(:lowest, :map, default: nil)
  attr(:f, :map, required: true)
  attr(:privacy_mode, :boolean, required: true)

  # The S (the content table's): the highest price return as the figure,
  # its name as the line, the lowest as one row of name and figure. With
  # no price return in the window, the line says so.
  defp short(assigns) do
    ~H"""
    <Widget.short :if={@highest} role="movers-return">
      <:figure>
        <Widget.figure size={:s}>
          <.figure entry={@highest} side={:price} largest={@f.price_largest} privacy_mode={@privacy_mode} />
        </Widget.figure>
      </:figure>
      <:line>
        <a href={"/securities/#{@highest.security.id}"} class="widget-short__name" data-role="movers-row" data-name-slot><%= security_name(@highest.security) %></a>
      </:line>
      <:companion :if={@lowest}>
        <a href={"/securities/#{@lowest.security.id}"} class="movers__low" data-role="movers-row">
          <span class="widget-short__name" data-name-slot><%= security_name(@lowest.security) %></span>
          <.figure entry={@lowest} side={:price} largest={@f.price_largest} privacy_mode={@privacy_mode} />
        </a>
      </:companion>
    </Widget.short>
    <p :if={is_nil(@highest)} class="hint" data-role="movers-none">
      <%= gettext("No figure in this period.") %>
    </p>
    """
  end

  attr(:f, :map, required: true)

  # The M (Sprint 34 C3; the content table's: no figure, from the figure's
  # line the three highest and the three lowest price returns with their
  # bars): two columns, „Höchste“ and „Niedrigste“, each row its name, its
  # return and its bar, at every width; the contribution and the switch are
  # L's. A row with no room is left out whole. Every figure is the price
  # return's ranking of the movers read.
  defp medium(assigns) do
    ~H"""
    <div class="movers-m" data-role="movers-m">
      <%= if @f.price_answered == 0 do %>
        <p class="hint" data-role="movers-none"><%= gettext("No figure in this period.") %></p>
      <% else %>
        <div :for={{half, rows} <- @f.price_halves} class="movers-m__half" data-half={half}>
          <h4 class="movers-m__head"><%= half_label(half) %></h4>
          <ul class="widget-mlist">
            <li :for={entry <- Enum.take(rows, 3)}>
              <a href={"/securities/#{entry.security.id}"} class="widget-mlist__row movers-m__row" data-role="movers-row">
                <bdi class="widget-mlist__name" data-name-slot><%= security_name(entry.security) %></bdi>
                <.figure entry={entry} side={:price} largest={@f.price_largest} privacy_mode={false} />
                <Widget.bar value={entry.return} largest={@f.price_largest} places={3} class="movers-m__bar" />
              </a>
            </li>
          </ul>
        </div>
      <% end %>
    </div>
    """
  end

  defp half_rows(halves, half) do
    case List.keyfind(halves, half, 0) do
      {^half, rows} -> rows
      nil -> []
    end
  end

  attr(:side, :atom, required: true, values: [:price, :contribution])
  attr(:f, :map, required: true)
  attr(:uid, :string, required: true)
  attr(:privacy_mode, :boolean, required: true)

  # One ranking at L (Sprint 38 C3): its two halves side by side, each the
  # rows the tile holds whole (`drawn/3`), and one line for the rest.
  defp side(assigns) do
    {halves, answered} =
      case assigns.side do
        :price -> {assigns.f.price_halves, assigns.f.price_answered}
        :contribution -> {assigns.f.contribution_halves, assigns.f.contribution_answered}
      end

    halves = for {half, rows} <- halves, do: {half, drawn(rows, assigns.side, assigns.f)}
    more = answered - Enum.sum(for {_half, rows} <- halves, do: length(rows))
    more_part = if more > 0, do: [{"movers-more", nil, more_line(assigns.side, more)}], else: []

    assigns =
      assign(assigns,
        halves: halves,
        answered: answered,
        parts: more_part ++ rest_counts(assigns.side, assigns.f),
        role: if(assigns.side == :price, do: "movers-return", else: "movers-contribution")
      )

    ~H"""
    <section class="movers-l__side" data-role={@role} aria-labelledby={@role <> @uid}>
      <h3 id={@role <> @uid} class="visually-hidden"><%= side_label(if @side == :price, do: "return", else: "contribution") %></h3>
      <div :if={@answered > 0} class="movers-l__halves">
        <div :for={{half, rows} <- @halves} class="movers-l__half" data-half={half}>
          <h4 class="movers-l__head"><%= if @side == :price, do: half_label(half), else: amount_label(half) %></h4>
          <ul class="widget-signed-list">
            <li :for={entry <- rows}>
              <.l_row entry={entry} side={@side} f={@f} privacy_mode={@privacy_mode} />
            </li>
          </ul>
        </div>
      </div>
      <p :if={@answered == 0} class="hint" data-role="movers-none">
        <%= gettext("No figure in this period.") %>
      </p>
      <p :if={@parts != []} class="movers-l__rest" data-role="movers-rest"><%= for {{role, reason, line}, i} <- Enum.with_index(@parts) do %><span :if={i > 0}> · </span><span data-role={role} data-reason={reason}><%= line %></span><% end %></p>
    </section>
    """
  end

  # The rows a half draws at L: as many as the tile holds whole. A row is
  # its name line and its bar, two half rows; each line under it (a price
  # row's dates; a contribution's „sold“, and its days at zero on a line
  # of their own) takes one half row more (app.css's „S38 C3“ block sets
  # the heights), so a half holds `@l_rows` rows without one and fewer
  # with. The rest is said on the line under the halves.
  @doc false
  def drawn(rows, side, f) do
    budget = 2 * @l_rows

    rows
    |> Enum.reduce_while({[], 0}, fn entry, {kept, used} ->
      cost = 2 + lines(entry, side, f)

      if used + cost <= budget,
        do: {:cont, {[entry | kept], used + cost}},
        else: {:halt, {kept, used}}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  defp lines(entry, :price, f), do: if(l_dates(entry, f), do: 1, else: 0)

  defp lines(entry, :contribution, _f),
    do: Enum.count([entry.held_at_end == false, entry.unvalued_days > 0], & &1)

  defp mark?(entry, :contribution, _f),
    do: entry.held_at_end == false or entry.unvalued_days > 0

  attr(:entry, :map, required: true)
  attr(:side, :atom, required: true)
  attr(:f, :map, required: true)
  attr(:privacy_mode, :boolean, required: true)

  # A row at L (board 03; the board's rule 6): the name on one line, cut
  # only there and whole in its tooltip; the figure at the right; under
  # them the signed bar, from zero, the largest listed at 45 %. A second
  # line under the name where the row has one: a price row's dates, a
  # contribution's „sold“ and its days at zero.
  defp l_row(%{side: :price} = assigns) do
    assigns = assign(assigns, :dates, l_dates(assigns.entry, assigns.f))

    ~H"""
    <Widget.row
      href={"/securities/#{@entry.security.id}"}
      role="movers-row"
      class="widget-row--signed"
      title={security_name(@entry.security)}
      bar_value={@entry.return}
      bar_largest={@f.price_largest}
      bar_places={3}
    >
      <:name><bdi data-name-slot><%= security_name(@entry.security) %></bdi></:name>
      <:sub :if={@dates}><span data-role="movers-dates"><%= @dates %></span></:sub>
      <:figure><.figure entry={@entry} side={:price} largest={@f.price_largest} privacy_mode={@privacy_mode} /></:figure>
    </Widget.row>
    """
  end

  defp l_row(assigns) do
    ~H"""
    <Widget.row
      href={"/securities/#{@entry.security.id}"}
      role="movers-row"
      class="widget-row--signed"
      title={security_name(@entry.security)}
      bar_value={@entry.contribution}
      bar_largest={@f.largest}
    >
      <:name><bdi data-name-slot><%= security_name(@entry.security) %></bdi></:name>
      <:sub :if={mark?(@entry, :contribution, @f)}><span
          :if={@entry.held_at_end == false}
          class="badge badge--neutral"
          data-role="movers-sold"
        ><%= pgettext("movers", "sold") %></span><span
          :if={@entry.unvalued_days > 0}
          class="contribution-unvalued-mark"
          data-role="movers-unvalued-mark"
          title={ngettext("%{count} day at zero", "%{count} days at zero", @entry.unvalued_days)}
        ><%= pngettext("movers row", "%{count} day at zero", "%{count} days at zero", @entry.unvalued_days) %></span></:sub>
      <:figure><.figure entry={@entry} side={:contribution} largest={@f.largest} privacy_mode={@privacy_mode} /></:figure>
    </Widget.row>
    """
  end

  defp more_line(:price, n),
    do: ngettext("%{count} more with a price return", "%{count} more with a price return", n)

  defp more_line(:contribution, n),
    do: ngettext("%{count} more with a contribution", "%{count} more with a contribution", n)

  # What has no figure, each with its role: the price return's one count
  # with its reasons; the contribution's one line per reason.
  defp rest_counts(:price, %{price_count: nil}), do: []
  defp rest_counts(:price, f), do: [{"movers-return-count", nil, f.price_count}]

  defp rest_counts(:contribution, f),
    do:
      for(
        {reason, line} <- f.contribution_counts,
        do: {"movers-contribution-count", reason, line}
      )

  attr(:entry, :map, required: true)
  attr(:side, :atom, required: true)
  attr(:largest, :any, required: true)
  attr(:privacy_mode, :boolean, required: true)

  defp figure(%{side: :price} = assigns) do
    ~H"""
    <span
      class={["num", percent_sign_class(@entry.return)]}
      data-role="movers-figure"
    ><%= Format.signed_percent(@entry.return) %>%</span>
    """
  end

  # The contribution's figure: the signed amount in its sign colour,
  # without its currency, which its half's head names („· in EUR“), as board 03
  # draws a list's amounts (Sprint 38 C3); the bar under the row. In the
  # privacy mode the amount is the mask alone, its colour and its bar kept
  # (board 04 ④).
  defp figure(assigns) do
    ~H"""
    <span class="num movers__figure">
      <span
        class={money_sign_class(@entry.contribution)}
        data-role="movers-figure"
      ><%= Format.signed_decimal(@entry.contribution, 2) %></span>
    </span>
    """
  end

  # -- figures ----------------------------------------------------------------------

  defp figures(nil, _active_view), do: nil
  defp figures(:error, _active_view), do: nil

  defp figures(%{result: result, view_name: view_name}, active_view) do
    price = result.price_return
    contribution = result.contribution
    listed = contribution.highest ++ contribution.lowest
    empty? = empty?(price) and empty?(contribution)
    # An empty card links nowhere: Wealth would show nothing either.
    wealth_href = if(empty?, do: nil, else: wealth_href(contribution.from, contribution.to))

    %{
      empty?: empty?,
      window: result.window,
      end_on: result.end_on,
      basis: basis(result, view_name),
      price_halves: halves(price),
      contribution_halves: halves(contribution),
      price_answered: price.answered,
      contribution_answered: contribution.answered,
      price_count: price_count(price.unanswered),
      contribution_counts: contribution_counts(contribution.unanswered, result.window),
      largest: listed |> Enum.map(&Decimal.abs(&1.contribution)) |> max_decimal(),
      price_largest:
        (price.highest ++ price.lowest) |> Enum.map(&Decimal.abs(&1.return)) |> max_decimal(),
      wealth_href: wealth_href,
      wealth_view: wealth_view(wealth_href, active_view, result.view_id, view_name)
    }
  end

  # Nothing held and nothing moved: no ranked entry and none without an
  # answer on either side.
  defp empty?(ranking),
    do: ranking.answered == 0 and Enum.all?(ranking.unanswered, fn {_reason, n} -> n == 0 end)

  defp halves(ranking) do
    [{:highest, ranking.highest}, {:lowest, ranking.lowest}]
    |> Enum.reject(fn {_half, rows} -> rows == [] end)
  end

  defp max_decimal(decimals), do: Enum.max(decimals, Decimal, fn -> Decimal.new(0) end)

  # Wealth with the contribution's window as a custom range (`from=` and
  # `to=`, the address values Wealth's popover reads), so its table shows
  # the same contribution; none when the window has no day. No `view=`: a
  # link from the Overview does not change the view Wealth remembers
  # (#1081's rule, D-3); `wealth_view/4` says when that view is another.
  defp wealth_href(%Date{} = from, %Date{} = to),
    do:
      "/portfolio?" <>
        URI.encode_query([{"from", Date.to_iso8601(from)}, {"to", Date.to_iso8601(to)}])

  defp wealth_href(_from, _to), do: nil

  # Where the view Wealth remembers is not the card's, one sentence names
  # both, as the wealth card's note does (Sprint 30 closing act, correctness
  # lens, finding 2): the link opens Wealth on that view, so its table
  # shows that scope's contributions. None without a link.
  defp wealth_view(nil, _active_view, _view_id, _view_name), do: nil

  defp wealth_view(_href, active_view, view_id, view_name) do
    if (active_view && active_view.id) == view_id,
      do: nil,
      else: wealth_view_sentence(active_view, view_name)
  end

  # Both names are stored text, each in its own `<bdi>` (H8.8).
  defp wealth_view_sentence(active_view, view_name) do
    StoredText.isolate(
      gettext("Wealth is currently scoped to the view “%{active}”; this card shows “%{card}”.",
        active: StoredText.slot(:active),
        card: StoredText.slot(:card)
      ),
      active: (active_view && active_view.name) || gettext("Everything"),
      card: view_label(view_name)
    )
  end

  # -- words ------------------------------------------------------------------------

  @doc false
  def windows do
    [
      {"day", pgettext("movers", "Day")},
      {"week", pgettext("movers", "Week")},
      {"month", pgettext("movers", "Month")},
      {"quarter", pgettext("movers", "Quarter")},
      {"ytd", gettext("YTD")},
      {"1y", gettext("1Y")}
    ]
  end

  @doc "The name of one of the read's windows („Quartal“), `nil` for another value."
  @spec window_label(term()) :: String.t() | nil
  def window_label(window) do
    case List.keyfind(windows(), window, 0) do
      {^window, label} -> label
      nil -> nil
    end
  end

  defp side_label("return"), do: pgettext("movers", "Price return")
  defp side_label("contribution"), do: gettext("Contribution")

  defp half_label(:highest), do: gettext("Highest")
  defp half_label(:lowest), do: gettext("Lowest")

  # A half of the contribution's ranking at L names the currency its
  # amounts read without, since the basis stands behind ⓘ (the closing
  # act's UAT persona found no currency on the tile).
  defp amount_label(:highest), do: gettext("Highest · in EUR")
  defp amount_label(:lowest), do: gettext("Lowest · in EUR")

  defp view_label(nil), do: gettext("Everything")
  defp view_label(name), do: name

  # The one basis line (UX-DR11): the view, the window and its dates, the
  # currency; the method stands behind the ⓘ.
  defp basis(%{window: "day"} = result, view_name) do
    case result.contribution.from do
      %Date{} = day ->
        gettext(
          "View %{view} · %{window}: since each security's previous close, the dates at the row; contribution on %{date} · in EUR",
          view: view_label(view_name),
          window: window_label("day"),
          date: Format.date(day)
        )

      nil ->
        gettext(
          "View %{view} · %{window}: since each security's previous close, the dates at the row · in EUR",
          view: view_label(view_name),
          window: window_label("day")
        )
    end
  end

  defp basis(result, view_name) do
    gettext(
      "View %{view} · %{window}: close %{start} to %{end} · in EUR, from stored closes and bookings",
      view: view_label(view_name),
      window: window_label(result.window),
      start: Format.date(result.start_on),
      end: Format.date(result.end_on)
    )
  end

  # A „Day“ row's two closes with their weekdays; another window's row its
  # last close, where that is before the window's end (ADR-0061 §3, §4).
  defp price_dates(entry, %{window: "day"}),
    do: "#{dated(entry.start.date)} → #{dated(entry.end.date)}"

  defp price_dates(entry, %{end_on: end_on}) do
    if Date.compare(entry.end.date, end_on) == :lt,
      do: gettext("last close %{date}", date: Format.date(entry.end.date)),
      else: nil
  end

  defp dated(%Date{} = date), do: "#{weekday(date)} #{Format.date(date)}"

  # A row's dates at L (Sprint 38 C3), on the one line under its name: on
  # „Day“ its two closes without their weekdays, the first without its
  # year where both are in one year and the locale writes the day first
  # („04.12. → 05.12.2026“, as „Crashes im Vergleich“ writes a window's
  # dates); elsewhere its last close where that is before the window's
  # end. The compact form keeps the weekdays.
  defp l_dates(entry, %{window: "day"}),
    do: "#{short_date(entry.start.date, entry.end.date)} → #{Format.date(entry.end.date)}"

  defp l_dates(entry, f), do: price_dates(entry, f)

  defp short_date(%Date{year: year} = date, %Date{year: year}) do
    case Format.date(date) do
      <<day::binary-size(2), ".", month::binary-size(2), ".", _year::binary>> ->
        day <> "." <> month <> "."

      full ->
        full
    end
  end

  defp short_date(date, _other), do: Format.date(date)

  defp weekday(%Date{} = date) do
    case Date.day_of_week(date) do
      1 -> pgettext("weekday", "Mon")
      2 -> pgettext("weekday", "Tue")
      3 -> pgettext("weekday", "Wed")
      4 -> pgettext("weekday", "Thu")
      5 -> pgettext("weekday", "Fri")
      6 -> pgettext("weekday", "Sat")
      7 -> pgettext("weekday", "Sun")
    end
  end

  # „n without a price return: a by reason, b by reason“, each reason with a
  # count above zero; none when every held security has a figure.
  defp price_count(unanswered) do
    parts =
      for reason <- @price_reasons,
          n = Map.get(unanswered, reason, 0),
          n > 0,
          do: reason_count(reason, n)

    case Enum.sum(Map.values(unanswered)) do
      0 ->
        nil

      total ->
        ngettext("%{count} without a price return", "%{count} without a price return", total) <>
          ": " <> Enum.join(parts, ", ")
    end
  end

  defp reason_count(:no_close_at_start, n),
    do:
      ngettext(
        "%{count} without a close at the start",
        "%{count} without a close at the start",
        n
      )

  defp reason_count(:no_close_at_end, n),
    do: ngettext("%{count} without a recent close", "%{count} without a recent close", n)

  defp reason_count(:no_fx_rate, n),
    do: ngettext("%{count} without an exchange rate", "%{count} without an exchange rate", n)

  defp reason_count(:one_close_only, n),
    do: ngettext("%{count} with one close only", "%{count} with one close only", n)

  # One line per reason with a count above zero: the positions valued on no
  # day, then those whose contribution is exactly 0 and so stand in neither
  # half (board 04 ②). The line names no amount, so the privacy mode leaves
  # it as it is.
  defp contribution_counts(unanswered, window) do
    for reason <- [:no_valuation, :zero_contribution],
        n = Map.get(unanswered, reason, 0),
        n > 0,
        do: {reason, contribution_count(reason, n, window)}
  end

  defp contribution_count(:no_valuation, n, _window),
    do:
      ngettext(
        "%{count} position not valued on any day of the period",
        "%{count} positions not valued on any day of the period",
        n
      )

  defp contribution_count(:zero_contribution, n, "day"),
    do:
      ngettext(
        "%{count} position without a contribution on its day",
        "%{count} positions without a contribution on their day",
        n
      )

  defp contribution_count(:zero_contribution, n, _window),
    do:
      ngettext(
        "%{count} position without a contribution in the period",
        "%{count} positions without a contribution in the period",
        n
      )

  defp security_name(%{name: name}) when is_binary(name), do: name
  defp security_name(%{isin: isin}) when is_binary(isin), do: isin
  defp security_name(_security), do: "—"

  # -- numbers ----------------------------------------------------------------------

  defp percent_sign_class(value) do
    case Format.displayed_percent_sign(value) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end

  defp money_sign_class(value) do
    case Format.displayed_sign(value, 2) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end
end
