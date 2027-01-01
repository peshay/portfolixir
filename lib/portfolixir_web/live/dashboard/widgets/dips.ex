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
  count's head says over how many falls it runs. Each draws the same falls
  and securities at every width; a phone sets a security's falls under its
  name and its count, three on a line. The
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

  The Risk tab draws the full size's table too, without a tile (`section/1`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.DipsTable
  alias PortfolixirWeb.Dashboard.KeptView
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget

  # The falls a tile reads, which its count runs over, those the full size
  # reads, the most one answer holds, and those an L draws.
  @windows 6
  @windows_full 20
  @falls_l 3
  # The securities the Risk tab draws before „Alle … zeigen“.
  @rows_section 10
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
          falls: pos_integer(),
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
    {windows, falls, limit} =
      cond do
        item[:full] -> {@windows_full, @windows_full, :all}
        item.size == "L" -> {@windows, @falls_l, Map.fetch!(@rows, view.mode)}
        true -> {@windows, @windows, Map.fetch!(@rows, view.mode)}
      end

    %{
      universe: universe(pick.universe, item.scope),
      depth: view.depth,
      order: DipsTable.order(pick.sort, view.mode),
      windows: windows,
      falls: falls,
      limit: limit
    }
  end

  @doc """
  The read `section/1` draws for the view `view_id`, nil for every depot: every
  fall, as the full size, and the first rows of the order or, with `all`, every
  security.
  """
  @spec ask_section(pos_integer() | nil, map(), pick(), boolean()) :: ask()
  def ask_section(view_id, view, pick, all) do
    ask = ask(%{scope: view_id, full: true}, view, pick)
    if all, do: ask, else: %{ask | limit: @rows_section}
  end

  defp universe("catalogue", _view_id), do: "catalogue"
  defp universe(_held, view_id) when is_integer(view_id), do: "view:#{view_id}"
  defp universe(_held, _every_depot), do: "held"

  @doc """
  The comparison `ask` names with its `state`: `:ok`, `:no_benchmark`,
  `:no_fall` where the benchmark's closes hold none of the depth, or `:no_view`.
  An order by a fall the widget does not draw, one that left the newest, that
  the other depth hides or that only the full size shows, falls back to the
  view's own count; the answer's `order` says which it has.
  """
  @spec read(ask()) :: map()
  def read(ask) do
    with {:ok, read} <- compare(ask, ask.order),
         true <- drawn?(ask.order, Enum.take(read.windows, ask.falls)) do
      {:ok, read}
    else
      {:error, :view_not_found} -> {:error, :view_not_found}
      _a_fall_not_drawn -> compare(ask, count_of(ask.order))
    end
    |> case do
      {:ok, %{benchmark: nil}} -> %{state: :no_benchmark}
      {:ok, %{windows: []} = read} -> %{state: :no_fall, benchmark: read.benchmark}
      {:ok, read} -> read |> Map.delete(:basis) |> Map.put(:state, :ok)
      {:error, :view_not_found} -> %{state: :no_view}
    end
  end

  defp compare(ask, order) do
    Crashes.comparison(ask.universe,
      order: order,
      min_depth: Map.fetch!(@depths, ask.depth),
      windows: ask.windows,
      limit: ask.limit
    )
  end

  # Whether the fall an order goes by is one of `windows`; a count and the name
  # go by none.
  defp drawn?(order, windows) do
    case String.split(order, ":", parts: 2) do
      [_figure, key] -> Enum.any?(windows, &(&1.key == key))
      [_order] -> true
    end
  end

  defp count_of("rise:" <> _key), do: "back_first"
  defp count_of("days_back:" <> _key), do: "back_first"
  defp count_of(_order), do: "fell_less"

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
    ready = ready?(assigns.card)
    shown = if ready, do: length(assigns.card.rows), else: 0
    full = Map.get(assigns.item, :full, false)

    falls =
      cond do
        full -> :all
        assigns.item.size == "L" -> @falls_l
        true -> @windows
      end

    hidden = if ready, do: assigns.card.securities - shown, else: 0

    chosen =
      if assigns.item.size == "L" and not full, do: chosen(assigns.view, assigns.pick), else: []

    basis = basis(assigns.view.mode, assigns.pick.universe)

    assigns =
      assign(assigns,
        foot: chosen ++ if(hidden > 0, do: [left_out(hidden)], else: []) ++ (basis -- chosen),
        uid: assigns.item.uid,
        key: Widget.full_key(assigns.item),
        universe: assigns.pick.universe,
        ready: ready,
        head: assigns.item.size != "L",
        falls: falls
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
      <:info :for={line <- info_lines()}><%= line %></:info>
      <:switch>
        <div class="dips-switch">
          <.segment item={@key} field="mode" uid={@uid} label={gettext("View")} options={modes()} chosen={@view.mode} class="widget-switch" />
          <.segment :if={@head} item={@key} field="depth" label={gettext("Falls")} options={depths()} chosen={@view.depth} class="widget-switch" />
          <.segment :if={@head} item={@key} field="universe" label={gettext("Securities")} options={universes()} chosen={@universe} class="widget-switch" />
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
        <.sorted card={@card} pick={@pick} busy={@busy} />
        <KeptView.status><%= if @said, do: kept_words(@view) %></KeptView.status>
      </:shared>
      <.comparison id={"dashboard-dips-table" <> @uid} card={@card} view={@view} universe={@universe} falls={@falls} item={@key} />
      <:foot :if={@ready}>
        <span class="dips-foot" data-role="dips-foot">
          <span :for={part <- @foot} class="dips-foot__part"><%= part %></span>
        </span>
      </:foot>
    </Widget.frame>
    """
  end

  attr(:id, :string, required: true)
  attr(:card, :any, required: true, doc: "as `widget/1`'s")
  attr(:view, :map, required: true)
  attr(:pick, :map, required: true)
  attr(:busy, :boolean, default: false)
  attr(:all, :boolean, default: false, doc: "every security, not the first ten")
  attr(:catalogue_only, :boolean, default: false, doc: "no depot to choose: no switch for it")
  attr(:target, :any, required: true, doc: "handles `dips_pick`, `dips_sort` and `dips_all`")

  @doc """
  The full size's table on a page that is no dashboard: the page „Risiko“, over
  the lists of one fall, which stay near because it draws ten securities until
  „Alle … zeigen“ is pressed. Its read is `ask_section/4`'s.
  """
  def section(assigns) do
    assigns = assign(assigns, :ready, ready?(assigns.card))

    ~H"""
    <section class="dips-section" data-role="dips-section" aria-labelledby={@id <> "-title"} aria-busy={@busy && "true"}>
      <header class="section-head">
        <div class="section-title">
          <h3 id={@id <> "-title"}><%= Widgets.title("dips") %></h3>
          <AppShell.section_info label={gettext("About “%{widget}”", widget: Widgets.title("dips"))}>
            <:line :for={line <- info_lines()}><%= line %></:line>
          </AppShell.section_info>
        </div>
        <div class="dips-switch">
          <.segment field="mode" label={gettext("View")} options={modes()} chosen={@view.mode} target={@target} />
          <.segment field="depth" label={gettext("Falls")} options={depths()} chosen={@view.depth} target={@target} />
          <.segment :if={not @catalogue_only} field="universe" label={gettext("Securities")} options={universes()} chosen={@pick.universe} target={@target} />
        </div>
      </header>
      <.sorted card={@card} pick={@pick} busy={@busy} />
      <.comparison id={@id <> "-table"} card={@card} view={@view} universe={@pick.universe} falls={:all} target={@target} />
      <button
        :if={@ready and @card.securities > rows_section()}
        type="button"
        class="link-button"
        phx-click="dips_all"
        phx-target={@target}
        aria-expanded={to_string(@all)}
        aria-controls={@id <> "-table"}
        data-role="dips-all"
      ><%= if @all,
        do: gettext("Show fewer securities"),
        else: ngettext("Show all %{count} securities", "Show all %{count} securities", @card.securities) %></button>
      <p :if={@ready} class="hint dips-foot" data-role="dips-foot">
        <span :for={part <- basis(@view.mode, @pick.universe)}><%= part %></span>
      </p>
    </section>
    """
  end

  defp rows_section, do: @rows_section

  defp ready?(card), do: match?(%{state: :ok, rows: [_ | _]}, card)

  attr(:id, :string, required: true)
  attr(:card, :any, required: true)
  attr(:view, :map, required: true)
  attr(:universe, :string, required: true)
  attr(:falls, :any, required: true)
  attr(:item, :string, default: nil)
  attr(:target, :any, default: nil)

  # The table, or what stands in its place: the placeholder while the first
  # read runs, or the line that says why there is none.
  defp comparison(assigns) do
    assigns = assign(assigns, :ready, ready?(assigns.card))

    ~H"""
    <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="dips-skeleton"></p>
    <Missing.note
      :if={match?(%{state: :no_benchmark}, @card)}
      role="dips-empty"
      ways={[Missing.crash_benchmark()]}
    ><%= empty(@card, @view.depth, @universe) %></Missing.note>
    <p
      :if={not @ready and @card && not match?(%{state: :no_benchmark}, @card)}
      class="hint"
      data-role="dips-empty"
    ><%= empty(@card, @view.depth, @universe) %></p>
    <DipsTable.table :if={@ready} id={@id} read={@card} mode={@view.mode} falls={@falls} item={@item} target={@target} />
    """
  end

  attr(:card, :any, required: true)
  attr(:pick, :map, required: true)
  attr(:busy, :boolean, required: true)

  # Says the rows' order after a press on a head. It stands before the press,
  # so a screen reader hears it.
  defp sorted(assigns) do
    ~H"""
    <span class="visually-hidden" role="status" data-role="dips-status"><%= if ready?(@card) and @pick.said and not @busy, do: DipsTable.announcement(@card) %></span>
    """
  end

  defp info_lines do
    [
      gettext(
        "Each column is a fall of the crash benchmark, from its high to its low, the newest first. “Fell” is the price return in EUR between those two days, “Recovered” the rise from the security's own low to three months after the benchmark's, over the days from that low until its old price was back. A minus there says that it ends below that low, also where the old price was back in between. GET /api/v1/crashes/comparison."
      ),
      gettext(
        "The count is over the finished falls in which both prices are known: a running fall can still go lower and is not counted. An equal figure is not better."
      ),
      gettext(
        "Only what is held or in the catalogue today is in the table: a security that failed and was removed is missing, so the rows read better than the past was. A count of past falls says nothing about the next one."
      )
    ]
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

  attr(:item, :string, default: nil)
  attr(:field, :string, required: true)
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:chosen, :string, required: true)
  attr(:uid, :string, default: nil, doc: "the item's id suffix, where the buttons take an id")
  attr(:class, :string, default: nil)
  attr(:target, :any, default: nil)

  defp segment(assigns) do
    ~H"""
    <div class={["segmented-control", @class]} role="group" aria-label={@label} data-role={"dips-" <> @field}>
      <button
        :for={{value, label} <- @options}
        type="button"
        id={@uid && mode_id(@uid, value)}
        class={["segmented-control__option", value == @chosen && "is-active"]}
        phx-click="dips_pick"
        phx-target={@target}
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

  defp empty(_no_row, _depth, _held), do: gettext("No other security is held today.")

  # What an L shows that it does not open with. Its switches are in the ⋯ menu,
  # so its foot names the choice first, where no width cuts it off.
  defp chosen(view, pick) do
    depth = if view.depth == "crash", do: [pgettext("crash depth", "From 10%")], else: []
    if pick.universe == "catalogue", do: depth ++ [securities("catalogue")], else: depth
  end

  defp left_out(count),
    do: ngettext("%{count} more · at full size", "%{count} more · at full size", count)

  defp basis("recovery", _universe),
    do: [gettext("Rise over 3 months"), gettext("days until back under it")]

  defp basis(_fall, universe),
    do: [gettext("Price return in EUR"), securities(universe), gettext("no verdict")]

  defp securities("catalogue"), do: gettext("today's catalogue")
  defp securities(_held), do: gettext("securities held today")
end
