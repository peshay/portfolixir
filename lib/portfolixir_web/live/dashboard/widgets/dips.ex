defmodule PortfolixirWeb.Dashboard.Widgets.Dips do
  @moduledoc """
  The widget „Dips im Vergleich“ `dips` (Sprint 44 W1; ADR-0062's amendment of
  2027-01-01; board `ux-design-2027-01-01-sprint44/01` ①, variant A): which
  securities a falling market takes along and which are back first, over the
  newest falls of the crash benchmark. Its table is
  `PortfolixirWeb.Dashboard.DipsTable`, its one read
  `Portfolixir.Crashes.comparison/2`, which
  `GET /api/v1/crashes/comparison` answers.

  **Its sizes.** XL draws the six newest falls, L the three newest. Both count
  over the same six, so a security has one „4 von 5“ at either size, and the
  count's head says over how many falls it runs. Under a tile of 440 px the
  rows are two lines: the name and the count over the three newest falls. The
  full size draws every security and up to twenty falls and counts over those;
  the falls scroll sideways under the names.

  **Its switches.** „Gefallen · Erholt“ stands in the head at every size. At
  XL „Ab 5 % · Ab 10 %“ and „Im Depot · Katalog“ stand beside it; an L's head
  has no room for three, so they stand in its ⋯ menu, on a phone as at the
  desk. Each widget has its own (`DashboardLive`, by the item), so one tile can
  show the falls and another the recoveries. „Ansicht merken“ stores the first
  two, the view, in the item (`PortfolixirWeb.Dashboard.KeptView`); it stands
  beside the switches, and in the ⋯ menu at L and at an XL too narrow for a
  fourth control. The securities and the order are the page's alone.

  **Its securities.** „Im Depot“ is the widget's view, else every depot; either
  way what is held or in the catalogue *today*: a security that failed and was
  removed is in no row. The ⓘ says so, and that a count of past falls says
  nothing about the next one. No average, no grade and no rank is drawn
  (ADR-0058 §8).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.DipsTable
  alias PortfolixirWeb.Dashboard.KeptView
  alias PortfolixirWeb.Dashboard.Widget

  # The falls a tile reads, which its count runs over, those the full size
  # reads, the most one answer holds, and those an L draws.
  @windows 6
  @windows_full 20
  @falls_l 3
  # The securities a tile's height holds under the benchmark's row, by the
  # view, in both fonts and beside a neighbour whose footer has two lines
  # (dashboard_dips.js): a row of „Erholt“ has two lines.
  @rows %{"fall" => 8, "recovery" => 6}

  @depths %{"dip" => :dip, "crash" => :crash}
  @universes ~w(held catalogue)

  @typedoc "What its table shows: `fall` or `recovery`, and the falls from `dip` or `crash`."
  @type view :: %{mode: String.t(), depth: String.t()}

  @typedoc "Its securities, its order, and whether a head was pressed (`said`)."
  @type pick :: %{universe: String.t(), sort: DipsTable.sort(), said: boolean()}

  @typedoc "One read: what `Portfolixir.Crashes.comparison/2` is asked."
  @type ask :: %{
          universe: String.t(),
          depth: String.t(),
          order: String.t(),
          windows: pos_integer(),
          limit: pos_integer() | :all
        }

  # -- the controls ---------------------------------------------------------------

  @doc "Where its securities and its order start."
  @spec pick() :: pick()
  def pick, do: %{universe: "held", sort: :count, said: false}

  @doc "Whether the switch `field` offers `value`, both as the page sent them."
  @spec choice?(term(), term()) :: boolean()
  def choice?("universe", value), do: value in @universes
  def choice?(field, value), do: value in Map.get(Widgets.settings("dips", "XL"), field, [])

  @doc "The id of the button that shows `mode` in the head of the widget with the id suffix `uid`."
  @spec mode_id(String.t(), String.t()) :: String.t()
  def mode_id(uid, mode), do: "dashboard-dips-mode-#{mode}#{uid}"

  # -- the read -----------------------------------------------------------------

  @doc "The read `item` draws in `view` with what its controls hold."
  @spec ask(map(), map(), pick()) :: ask()
  def ask(item, view, pick) do
    {windows, limit} =
      if item[:full], do: {@windows_full, :all}, else: {@windows, Map.fetch!(@rows, view.mode)}

    %{
      universe: universe(pick.universe, item.scope),
      depth: view.depth,
      order: DipsTable.order(pick.sort, view.mode),
      windows: windows,
      limit: limit
    }
  end

  defp universe("catalogue", _view_id), do: "catalogue"
  defp universe(_held, view_id) when is_integer(view_id), do: "view:#{view_id}"
  defp universe(_held, _every_depot), do: "held"

  @doc """
  The comparison `ask` names with its `state`: `:ok`, `:no_benchmark`,
  `:no_fall` where the benchmark's closes hold none of the depth, or `:no_view`.
  An order by a fall the answer does not show, one that left the newest or that
  the other depth hides, falls back to the view's own count; the answer's
  `order` says which it has.
  """
  @spec read(ask()) :: map()
  def read(ask) do
    opts = [min_depth: Map.fetch!(@depths, ask.depth), windows: ask.windows, limit: ask.limit]

    with {:error, :invalid_order} <- Crashes.comparison(ask.universe, [order: ask.order] ++ opts) do
      order = if ask.order =~ ~r/\A(rise|days_back):/, do: "back_first", else: "fell_less"
      Crashes.comparison(ask.universe, [order: order] ++ opts)
    end
    |> case do
      {:ok, %{benchmark: nil}} -> %{state: :no_benchmark}
      {:ok, %{windows: []} = read} -> %{state: :no_fall, benchmark: read.benchmark}
      {:ok, read} -> read |> Map.delete(:basis) |> Map.put(:state, :ok)
      {:error, :view_not_found} -> %{state: :no_view}
    end
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:view, :map, required: true, doc: "%{mode, depth}, what the widget shows")
  attr(:pick, :map, required: true, doc: "its securities and its order, `pick/0`")
  attr(:busy, :boolean, default: false, doc: "whether `card` is the answer before a press")
  attr(:keep, :boolean, default: false, doc: "whether „Ansicht merken“ can store the view")
  attr(:said, :boolean, default: false, doc: "whether the view was stored just now")
  attr(:scope_label, :string, default: nil)

  def widget(assigns) do
    ready = match?(%{state: :ok, rows: [_ | _]}, assigns.card)
    shown = if ready, do: length(assigns.card.rows), else: 0
    full = Map.get(assigns.item, :full, false)

    falls =
      cond do
        full -> :all
        assigns.item.size == "L" -> @falls_l
        true -> @windows
      end

    assigns =
      assign(assigns,
        uid: assigns.item.uid,
        key: Widget.full_key(assigns.item),
        universe: assigns.pick.universe,
        ready: ready,
        head: assigns.item.size != "L",
        falls: falls,
        hidden: if(ready, do: assigns.card.securities - shown, else: 0),
        hidden_narrow:
          if(ready and not full,
            do: assigns.card.securities - min(shown, DipsTable.narrow_rows()),
            else: 0
          )
      )

    ~H"""
    <Widget.frame
      id={"dashboard-dips" <> @uid}
      item={@item}
      title={Widgets.title("dips")}
      scope_label={if @universe == "held", do: @scope_label}
      wide_slot="body"
      aria-busy={@busy && "true"}
    >
      <:info>
        <%= gettext("Each column is a fall of the crash benchmark, from its high to its low, the newest first. “Fell” is the price return in EUR between those two days, “Recovered” the rise from the security's own low to three months after the benchmark's, over the days until its old price was back. GET /api/v1/crashes/comparison.") %>
      </:info>
      <:info>
        <%= gettext("The count is over the finished falls in which both prices are known: a running fall can still go lower and is not counted. An equal figure is not better.") %>
      </:info>
      <:info>
        <%= gettext("Only what is held or in the catalogue today is in the table: a security that failed and was removed is missing, so the rows read better than the past was. A count of past falls says nothing about the next one.") %>
      </:info>
      <:switch>
        <div class="dips-switch">
          <.segment item={@key} field="mode" uid={@uid} label={gettext("View")} options={modes()} chosen={@view.mode} />
          <.segment :if={@head} item={@key} field="depth" label={gettext("Falls")} options={depths()} chosen={@view.depth} />
          <.segment :if={@head} item={@key} field="universe" label={gettext("Securities")} options={universes()} chosen={@universe} />
          <KeptView.button :if={@head and @keep} item={@key} />
        </div>
      </:switch>
      <:menu :if={not @head}>
        <.choice item={@key} field="depth" label={gettext("Falls")} options={depths()} chosen={@view.depth} />
        <.choice item={@key} field="universe" label={gettext("Securities")} options={universes()} chosen={@universe} />
      </:menu>
      <:menu :if={@keep}>
        <KeptView.button item={@key} menu />
      </:menu>
      <:shared>
        <span class="visually-hidden" role="status" data-role="dips-status"><%= if @ready and @pick.said and not @busy, do: DipsTable.announcement(@card) %></span>
        <KeptView.status><%= if @said, do: kept_words(@view) %></KeptView.status>
      </:shared>
      <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="dips-skeleton"></p>
      <p :if={not @ready and @card} class="hint" data-role="dips-empty"><%= empty(@card, @view.depth, @universe) %></p>
      <DipsTable.table
        :if={@ready}
        id={"dashboard-dips-table" <> @uid}
        read={@card}
        mode={@view.mode}
        falls={@falls}
        item={@key}
      />
      <:foot :if={@ready}>
        <span class="dips-foot" data-role="dips-foot">
          <span :if={@hidden > 0} class="dips-foot__wide"><%= left_out(@hidden) %></span>
          <span :if={@hidden_narrow > 0} class="dips-foot__narrow"><%= left_out(@hidden_narrow) %></span>
          <span :for={part <- basis(@view.mode, @universe)} class="dips-foot__part"><%= part %></span>
        </span>
      </:foot>
    </Widget.frame>
    """
  end

  defp modes,
    do: [{"fall", pgettext("dips", "Fell")}, {"recovery", pgettext("dips", "Recovered")}]

  defp depths,
    do: [
      {"dip", pgettext("crash depth", "From 5%")},
      {"crash", pgettext("crash depth", "From 10%")}
    ]

  defp universes,
    do: [
      {"held", pgettext("crash universe", "In depot")},
      {"catalogue", pgettext("crash universe", "Catalogue")}
    ]

  defp kept_words(view) do
    gettext("View kept: the widget opens with “%{mode}”, “%{depth}”.",
      mode: modes() |> List.keyfind!(view.mode, 0) |> elem(1),
      depth: depths() |> List.keyfind!(view.depth, 0) |> elem(1)
    )
  end

  attr(:item, :string, required: true)
  attr(:field, :string, required: true)
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:chosen, :string, required: true)
  attr(:uid, :string, default: nil, doc: "the item's id suffix, where the buttons take an id")

  defp segment(assigns) do
    ~H"""
    <div class="segmented-control widget-switch" role="group" aria-label={@label} data-role={"dips-" <> @field}>
      <button
        :for={{value, label} <- @options}
        type="button"
        id={@uid && mode_id(@uid, value)}
        class={["segmented-control__option", value == @chosen && "is-active"]}
        phx-click="dips_pick"
        phx-value-item={@item}
        phx-value-field={@field}
        phx-value-to={value}
        aria-pressed={to_string(value == @chosen)}
      ><%= label %></button>
    </div>
    """
  end

  attr(:item, :string, required: true)
  attr(:field, :string, required: true)
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:chosen, :string, required: true)

  # A switch as entries of the ⋯ menu, where the head has no room for it.
  defp choice(assigns) do
    ~H"""
    <div class="widget__menu-group" role="group" aria-label={@label} data-role={"dips-" <> @field}>
      <button
        :for={{value, label} <- @options}
        type="button"
        class={["widget__menu-option", value == @chosen && "is-active"]}
        phx-click="dips_pick"
        phx-value-item={@item}
        phx-value-field={@field}
        phx-value-to={value}
        phx-value-from="menu"
        aria-pressed={to_string(value == @chosen)}
      ><%= label %></button>
    </div>
    """
  end

  # The one line in the table's place.
  defp empty(:error, _depth, _universe), do: gettext("Couldn't load the comparison.")

  defp empty(%{state: :no_benchmark}, _depth, _universe),
    do: gettext("No crash benchmark chosen: the windows are detected on its closes.")

  defp empty(%{state: :no_view}, _depth, _universe), do: gettext("This view no longer exists.")

  defp empty(%{state: :no_fall, benchmark: benchmark}, "crash", _universe),
    do: gettext("No fall from 10% in the closes of %{benchmark}.", benchmark: benchmark.name)

  defp empty(%{state: :no_fall, benchmark: benchmark}, _dip, _universe),
    do: gettext("No fall from 5% in the closes of %{benchmark}.", benchmark: benchmark.name)

  defp empty(_no_row, _depth, "catalogue"), do: gettext("No other security in the catalogue.")

  defp empty(_no_row, _depth, _held),
    do: gettext("No security is held today.")

  defp left_out(count),
    do: ngettext("%{count} more · at full size", "%{count} more · at full size", count)

  defp basis("recovery", _universe),
    do: [gettext("Rise over 3 months"), gettext("days until back under it")]

  defp basis(_fall, universe),
    do: [gettext("Price return in EUR"), securities(universe), gettext("no verdict")]

  defp securities("catalogue"), do: gettext("today's catalogue")
  defp securities(_held), do: gettext("securities held today")
end
