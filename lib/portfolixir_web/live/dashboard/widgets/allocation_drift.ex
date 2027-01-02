defmodule PortfolixirWeb.Dashboard.Widgets.AllocationDrift do
  @moduledoc """
  The widget „Allokation und Drift“ `allocation_drift` (ADR-0062 §12;
  planning board `ux-design-2026-11-21-sprint31/01` ①; idea boards
  `ux-design-2026-11-21-idea-i56` 01, 03 and 06; Sprint 31 D4).

  Every figure is `Portfolixir.Portfolios.Allocation.for_portfolio/3` for
  the first portfolio, the default steering tree (the one
  „Allokation & Ziele“ opens on) and the widget's view, the read
  `GET /api/v1/portfolios/:portfolio_id/allocation?classification_id=&view=`
  answers:

    * a row per top-level category of the tree and cash, its actual weight
      („Ist“), the target its drift is measured against („Soll“) and its
      drift (ADR-0023: actual − target, positive overweight). That target
      is the read's `drift_target_weight` (ADR-0040, amendment of
      2026-12-05, point 6): for a plan whose top level allocates less than
      100 % a category's entered target scaled to fill what the cash target
      leaves, the entered one divided by the top-level sum where there is
      no cash target (§2, the read's `drift_basis` `allocated_portion`),
      and the cash row's is its entered target in every plan. The basis
      line says so, so a row's Ist − Soll is its drift (Sprint 31 closing
      act, money lens MO2);
    * „≈ zum Soll“ — the display-only arithmetic of ADR-0023, for every
      row of the table that has a drift: the amount that would close the
      gap, the row's `drift_value` with its sign turned, in the base
      currency, stated as arithmetic, never as an order. A row off target
      (`off_target/1`, the one rule „Abseits des Ziels“ applies too: every
      level of the tree and cash, a drift of ±5 pp or more by
      `Allocation.off_target?/1`, inclusive as the API's `min_drift=`;
      Sprint 31 closing act, money lens MO4) is the one the footer counts,
      and its drift is drawn bold. Until 2026-12-31 a row inside it had no
      amount, so a portfolio near its plan read a whole column of blanks.

  **Under its figures a row has its bar** (Sprint 46 W5; board
  `ux-design-2027-01-01-sprint46/01` ④): the actual weight, a stroke at the
  target and the part between them, which is the drift, lighter, on the one
  scale of the level (`scale/1`), which the note names. The rows stand by the
  size of their drift, whatever its side. It takes the place of two share bars
  over the table, which drew the same weights a second time and left the
  reader to find each row's part in both.

  **A category opens in place** (Sprint 43 A2; ADR-0062's amendment of
  2026-12-31, point 4): its name is a button where something is below it,
  and the level below replaces the rows — its subcategories, then its own
  securities (`rows/2`) — under a line that leads back and names the
  category with its actual weight and its target. A security's row has its
  amount in the column every row has it in and, on a line under it, the
  quantity its hint names, the unit price and that price's date, „anteilig“
  where the hint is its share of the category's drift (`hint_basis`): the
  read's figures, the sign turned, never an order. Which level is open is the page's state
  (`open`, a path from `path/2`), per widget and never stored; one that is
  gone gives way to the nearest level there is (`level/2`). Until Sprint
  43 the largest drifts one level down stood under the table as rows.

  A level draws the rows a tile holds whole (`drawn/3`) and counts the
  rest beside the way to its full size, which draws them all. The held
  securities without a value are in no row: the level's warning line counts
  them (`unvalued_position_count`, the read's at the top level).

  The footer counts the rows off target, before the plan they are measured
  against, whose name can be as long as the line, and leads to where the targets
  are edited (`edit_href/1`): the plan editor „Soll-Plan“ on the
  classification's page, for the tree and the view the widget measures
  (Sprint 42 L2; ADR-0062's amendment of 2026-12-17, point 3), where the
  first plan is made too. A plan whose top level asks for more than 100 %
  has a warning line of its own. With several portfolios the
  basis line names the one it reads, the first.
  Without a tree, a portfolio or an active plan the widget says so in
  one quiet line.

  Whether a row has a target, and a drift, is the read's answer
  (`has_target`, a nil `drift_weight`; ADR-0023, amendment of 2026-12-05):
  a stored 0 % is listed and counted with its drift, a row the plan does
  not name prints a dash for each. The threshold is
  `Allocation.off_target_threshold/0`; the widget keeps neither rule.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.ClassificationName
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Allocation, as: AllocationWidget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.SecurityNames

  # What a category's row takes off a row of the read.
  @row_figures [
    :actual_weight,
    :target_weight,
    :has_target,
    :drift_target_weight,
    :drift_weight,
    :drift_value
  ]
  # What an L tile of the grid, 448 px high, leaves a level's rows, in pixels,
  # under the head of the columns and over a note of two lines: with the line
  # that counts the rows left out, and without it. A row is its figures and its
  # bar, a security its figures and the line under them, a twin's with its
  # identifier one line more. The line over an open level and each line beside
  # the note take their own height; the one on a level without targets stands
  # beside a note of one line (app.css, `.drift-list`; measured in both fonts by
  # dashboard_drift.js).
  @rows_height 282
  @counted_rows_height 250
  @row_height 42
  @security_height 52
  @plain_height 30
  @twin_height 18
  @level_height 32
  @line_height 25
  @untargeted_height 8
  # A quantity's decimals on the screen (ADR-0016).
  @quantity_places 6

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read, in the page's background task: the allocation of the
  first portfolio in the default tree for the scope `scope_id` (nil for
  Everything; a vanished view reads Everything), with the active plan's
  name. `%{state: :no_tree}` or `%{state: :no_portfolio}` when there is
  nothing to read.
  """
  @spec read(integer() | nil) :: map()
  def read(scope_id) do
    with {:tree, %{} = tree} <- {:tree, Classifications.default_classification()},
         {:portfolio, %{} = portfolio} <- {:portfolio, Portfolios.first_portfolio()} do
      view = scope_id && Buckets.get_view(scope_id)
      view_id = view && view.id

      case Allocation.for_portfolio(portfolio.id, tree.id, view: view_id) do
        {:ok, allocation} ->
          %{
            state: :ok,
            # Two securities of one name are told apart.
            allocation: AllocationWidget.prepare(allocation).allocation,
            portfolio_id: portfolio.id,
            # Named on the widget only where another portfolio exists (MO4).
            portfolio_name: if(length(Portfolios.list_portfolios()) > 1, do: portfolio.name),
            view_id: view_id,
            tree: %{id: tree.id, key: tree.key, name: tree.name},
            plan_names: plan_names(portfolio.id, tree.id, view_id)
          }

        {:error, :view_not_found} ->
          read(nil)

        {:error, _reason} ->
          %{state: :no_tree}
      end
    else
      {:tree, nil} -> %{state: :no_tree}
      {:portfolio, nil} -> %{state: :no_portfolio}
    end
  end

  @doc """
  Where „Ziele bearbeiten →“ leads (Sprint 42 L2; ADR-0062's amendment of
  2026-12-17, point 3): the classification's page for the tree the widget
  read, in the view it read (`total` for Everything, the view switcher's
  own `?view=`, as the portfolio page's no-plan hint deep-links), with
  `form=plan`, which opens it with the plan editor's heading in the window
  and focused. A built-in tree, which the widget reads while the operator
  has made none, has no editor: there `form=plan` brings the page's note
  that a plan on a built-in tree is written over the API or by the agent
  into the window and focuses it (Sprint 42 closing act, lens 2 F5).
  Before the read lands, and without a tree or a portfolio, the
  classifications' list, where a tree is made.
  """
  @spec edit_href(map() | atom() | nil) :: String.t()
  def edit_href(%{state: :ok, tree: %{id: tree_id}, view_id: view_id}),
    do: "/classifications/#{tree_id}?view=#{view_param(view_id)}&form=plan"

  def edit_href(_no_read), do: "/classifications"

  defp view_param(nil), do: "total"
  defp view_param(id) when is_integer(id), do: Integer.to_string(id)

  defp plan_names(portfolio_id, tree_id, view_id) do
    portfolio_id
    |> Targets.list_plans(classification_id: tree_id, view: view_id)
    |> Enum.filter(&(&1.status == "active"))
    |> Enum.map(& &1.name)
  end

  @doc """
  The path that opens the category `id`: the ids from the top level down to
  it. `:error` where the read has no such category or it has nothing below
  it, so an event can open no other level than a button offers.
  """
  @spec path(map(), term()) :: {:ok, [integer()]} | :error
  def path(%{categories: categories}, id) do
    case Enum.find(categories, &(&1.category_id == id)) do
      %{} = category ->
        if opens?(category, categories), do: {:ok, up(category, categories)}, else: :error

      nil ->
        :error
    end
  end

  @doc """
  The path one level up from the open one: `[]` for the top level.
  """
  @spec path_up(map(), [integer()]) :: [integer()]
  def path_up(%{categories: categories} = allocation, open) do
    case level(allocation, open) do
      %{} = level -> level |> up(categories) |> List.delete_at(-1)
      nil -> []
    end
  end

  # The ids from the top level down to `category`.
  defp up(category, categories, below \\ []) do
    path = [category.category_id | below]

    case Enum.find(categories, &(&1.category_id == category.parent_id)) do
      %{} = parent -> up(parent, categories, path)
      nil -> path
    end
  end

  @doc """
  The category whose level is open: the deepest one of `open`, the path it
  was opened by, that the read still has and that still has something below
  it; nil for the top level.
  """
  @spec level(map(), [integer()]) :: map() | nil
  def level(%{categories: categories}, open) do
    open
    |> Enum.reverse()
    |> Enum.find_value(fn id ->
      Enum.find(categories, &(&1.category_id == id and opens?(&1, categories)))
    end)
  end

  # Whether a category has a level of its own: a subcategory, or a security
  # that is held in it or that the plan names in it.
  defp opens?(category, categories),
    do: category.positions != [] or Enum.any?(categories, &(&1.parent_id == category.category_id))

  @doc """
  The rows of a level, the widest drift first, whichever side it is on, and
  after them those without one, the heavier first. The top level (nil): the
  tree's top-level categories and cash, unless the tree distributes it. A
  category's level: its subcategories, then its own securities. A row's
  `opens` is the id of the category it opens, or nil.
  """
  @spec rows(map(), map() | nil) :: [map()]
  def rows(allocation, level \\ nil)

  def rows(%{categories: categories, cash: cash}, nil) do
    top = for %{depth: 0} = category <- categories, do: category_row(category, categories)

    by_drift(if Map.get(cash, :distributed, false), do: top, else: top ++ [cash_row(cash)])
  end

  def rows(%{categories: categories}, %{category_id: id, positions: positions}) do
    below =
      for %{parent_id: ^id} = category <- categories, do: category_row(category, categories)

    by_drift(below) ++ by_drift(Enum.map(positions, &security_row/1))
  end

  # A share of a category's drift is by value, so the heavier of two securities
  # without a target of their own has the larger one too.
  defp by_drift(rows) do
    {drifting, others} = Enum.split_with(rows, & &1.drift_weight)

    Enum.sort_by(drifting, &Decimal.abs(&1.drift_weight), {:desc, Decimal}) ++
      Enum.sort_by(others, &(&1.actual_weight || Decimal.new(0)), {:desc, Decimal})
  end

  defp cash_row(cash) do
    cash
    |> Map.take(@row_figures)
    |> Map.merge(%{kind: :cash, id: nil, name: :cash, opens: nil})
  end

  defp category_row(category, categories) do
    category
    |> Map.take([:name | @row_figures])
    |> Map.merge(%{
      kind: :category,
      id: category.category_id,
      opens: if(opens?(category, categories), do: category.category_id)
    })
  end

  # A position of the read as a row. Its price's day is `price_date`, one not
  # held names its quote's in `quote_date`.
  defp security_row(position) do
    %{
      kind: :security,
      id: position.security_id,
      name: position.security_name,
      twin_id: Map.get(position, :twin_id),
      opens: nil,
      actual_weight: position.weight,
      target_weight: position.target_weight,
      has_target: position.target_weight != nil,
      drift_target_weight: position.drift_target_weight,
      drift_weight: position.drift_weight,
      drift_value: position.drift_value,
      quantity: position.rebalance_quantity,
      unit_price: position.unit_price,
      price_date: Map.get(position, :price_date) || position.quote_date,
      share?: position.hint_basis == :category_share
    }
  end

  @doc """
  The rows of a level the widget draws, and how many it leaves out: at its
  full size all of them, on the tile as many as stand whole in an L beside
  what the level's other lines take of it, `taken` in pixels. Cash keeps its
  row wherever it stands: it is
  what a category's amount to target is taken from or put into.
  """
  @spec drawn([map()], boolean(), non_neg_integer()) :: {[map()], non_neg_integer()}
  def drawn(rows, true, _taken), do: {rows, 0}

  def drawn(rows, false, taken) do
    {cash, others} = Enum.split_with(rows, &(&1.kind == :cash))
    taken = taken + Enum.sum(Enum.map(cash, &height/1))
    heights = Enum.scan(others, taken, &(&2 + height(&1)))

    if List.last(heights, taken) <= @rows_height do
      {rows, 0}
    else
      {_drawn, left_out} = Enum.split(others, Enum.count(heights, &(&1 <= @counted_rows_height)))
      {rows -- left_out, length(left_out)}
    end
  end

  defp height(%{kind: :security} = row) do
    line = if hinted?(row), do: @security_height, else: @plain_height
    if row.drift_value && row.twin_id, do: line + @twin_height, else: line
  end

  defp height(_row), do: @row_height

  @doc """
  The length of a level's tracks as a weight: the next round one over its
  largest actual weight or target, in steps of 10 %, of 1 % where that is
  under 10 %, and of 0.1 % under 1 %. So the note can name it, and a stroke at
  the largest weight still stands beside the track's end.
  """
  @spec scale([map()]) :: Decimal.t()
  def scale(rows) do
    top =
      rows
      |> Enum.flat_map(&[&1.actual_weight, aimed(&1)])
      |> Figures.target_scale()

    step =
      Enum.find(
        [Decimal.new("0.1"), Decimal.new("0.01")],
        Decimal.new("0.001"),
        &Decimal.gt?(top, &1)
      )

    top |> Decimal.div(step) |> Decimal.round(0, :ceiling) |> Decimal.mult(step)
  end

  # Where a row's stroke stands; a row without a target has none.
  defp aimed(%{has_target: true} = row), do: drift_target(row)
  defp aimed(_row), do: nil

  @doc """
  The target a row's drift is measured against, as the read names it in
  `drift_target_weight` (ADR-0040, amendment of 2026-12-05, point 6): the
  entered target for a full plan, a category's target scaled to fill what
  the cash target leaves for a plan that allocates less (§2), the cash
  row's entered target in every plan. The widget takes no arithmetic of
  its own; a row the read gives no such target falls back to the entered
  one.
  """
  @spec drift_target(map()) :: Decimal.t() | nil
  def drift_target(%{drift_target_weight: %Decimal{} = target}), do: target
  def drift_target(row), do: Map.get(row, :target_weight)

  @doc """
  The rows of an allocation read that count as off target — the one rule
  both of the dashboard's drift widgets apply, „Abseits des Ziels“ per
  portfolio and „Allokation und Drift“ for its own (Sprint 31 closing act,
  money lens MO4): every category at every level of the tree, in the
  read's order, then cash unless the tree distributes it; each asked
  `Portfolixir.Portfolios.Allocation.off_target?/1`, which a row without a
  target never passes and a row with a stored 0 % passes by its actual
  weight (ADR-0023, amendment of 2026-12-05), inclusive, as the API's
  `min_drift=` selects. Cash carries the name `:cash`.
  """
  @spec off_target(map()) :: [map()]
  def off_target(%{categories: categories, cash: cash}) do
    cash_rows = if Map.get(cash, :distributed, false), do: [], else: [Map.put(cash, :name, :cash)]

    Enum.filter(categories ++ cash_rows, &Allocation.off_target?/1)
  end

  # The categories off target under the open level that no drawn row shows,
  # the widest drift first: a level can read calm while one below it is far
  # off, and the tile may have left a row out.
  defp unlisted(allocation, level, rows) do
    listed = for %{kind: :category, id: id} <- rows, into: MapSet.new(), do: id

    allocation
    |> off_target()
    |> Enum.filter(fn
      %{category_id: id} = category ->
        not MapSet.member?(listed, id) and under?(category, level, allocation.categories)

      _cash ->
        false
    end)
    |> Enum.sort_by(&Decimal.abs(&1.drift_weight), {:desc, Decimal})
  end

  defp under?(_category, nil, _categories), do: true

  defp under?(%{category_id: id} = category, %{category_id: open}, categories),
    do: id != open and open in up(category, categories)

  @doc "The threshold in percentage points, as the screens say it: `5 pp`."
  @spec threshold() :: String.t()
  def threshold,
    do:
      Allocation.off_target_threshold()
      |> Decimal.mult(100)
      |> Format.plain_exact()
      |> Format.in_points()

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:open, :list, default: [], doc: "the path of the level the page has open (`path/2`)")
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Allokation und Drift“ at L, one form in every width class."
  def widget(assigns) do
    assigns =
      assigns
      |> assign(:uid, assigns.item.uid)
      |> assign(:ready, match?(%{state: :ok}, assigns.card))
      |> then(fn assigns ->
        if assigns.ready do
          allocation = assigns.card.allocation
          level = level(allocation, assigns.open)
          all = rows(allocation, level)
          unvalued = (level || allocation).unvalued_position_count
          split = split(level)
          over = AllocationWidget.plan_overshoot(allocation)
          plan? = allocation.has_plan

          untargeted =
            plan? and level != nil and
              not Enum.any?(all, &(&1.has_target or &1.drift_value != nil))

          lines = Enum.count([unvalued > 0, split, over, long_note?(all)], & &1)

          taken =
            @line_height * lines + if(level, do: @level_height, else: 0) +
              if(untargeted, do: @untargeted_height, else: 0)

          {rows, hidden, unlisted} =
            fitted(allocation, level, all, Map.get(assigns.item, :full, false), taken)

          assign(assigns,
            level: level,
            back: level && back(allocation, assigns.open),
            rows: rows,
            count: length(all),
            hidden: hidden,
            unvalued: unvalued,
            unlisted: unlisted,
            split: split,
            over: over,
            beyond: off_target(allocation),
            scale: scale(all),
            untargeted: untargeted,
            plan?: plan?
          )
        else
          assign(assigns,
            level: nil,
            back: nil,
            rows: [],
            count: 0,
            hidden: 0,
            unvalued: 0,
            unlisted: [],
            split: nil,
            over: nil,
            beyond: [],
            scale: nil,
            untargeted: false,
            plan?: false
          )
        end
      end)

    ~H"""
    <Widget.frame
      id={"dashboard-allocation-drift" <> @uid}
      item={@item}
      title={Widgets.title("allocation_drift")}
      scope_label={@ready && foot(@card, @plan?, @beyond, @scope_label) |> Enum.map_join(" · ", &elem(&1, 1)) || @scope_label}
      action_href={edit_href(@card)}
      action_label={gettext("Edit targets →")}
      action_role="allocation-edit-targets"
    >
      <%!-- Sprint 32 L2 (board 07 ③): the plan the drift is measured
           against is the footer's scope, before the count and the view; where
           there are several portfolios the one it reads stands first. Each is
           a part of its own, so a line too short for all leaves the last ones
           out. --%>
      <:scope :if={@ready}><span :for={{{role, part}, index} <- Enum.with_index(foot(@card, @plan?, @beyond, @scope_label))} data-role={"allocation-drift-#{role}"}><%= if index > 0, do: " · " %><%= part %></span></:scope>
      <:info>
        <%= gettext("Drift is the actual weight minus the target weight of the active plan, per category of the steering tree; a category without a target has no drift, and a target of 0% is a target.") %>
      </:info>
      <:info>
        <%= gettext("Where the plan's top-level targets sum to less than 100%, the drift is measured against the allocated portion: each category target is scaled to fill what the cash target leaves (without a cash target it is divided by that sum), and the target column shows the scaled target. The cash target is compared as entered.") %>
      </:info>
      <:info>
        <%= gettext("Actual: the category's value ÷ the value of the portfolio's holdings and cash in the view, each priced by its latest quote, as the widget “Allocation” reads it.") %>
      </:info>
      <:info>
        <%= gettext("“≈ to target” is the drift in money with its sign turned: the amount that would close the gap at today's values. Display only: no order, no fees or taxes.") %>
      </:info>
      <:info>
        <%= gettext("The bar is the actual weight, the stroke the target its drift is measured against, and the lighter part between them the drift, all on the scale the note names. The widest drift stands first, whichever side it is on; the full size lists every row.") %>
      </:info>
      <:info>
        <%= gettext("A category's name opens it: its subcategories, then its securities. A security's units are the amount ÷ the unit price, in the base currency, of the date named: the price it is valued at, or its latest quote where it is not held. Without a target of its own it says “pro rata”: its share, by value, of the drift of the category it stands in, where the plan sets that one a target.") %>
      </:info>
      <:warning :if={@unvalued > 0} role="drift-unvalued">
        <%= ngettext("%{count} position without a value", "%{count} positions without a value", @unvalued) %>
      </:warning>
      <:warning :if={@over} role="drift-over"><%= gettext("Σ target top level %{sum} – over 100%", sum: Format.percentage(@over)) %></:warning>
      <:shared>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="allocation-drift-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="allocation-drift-failed">
          <%= gettext("Couldn't load the allocation.") %>
        </p>
        <p :if={match?(%{state: :no_tree}, @card)} class="hint" data-role="allocation-drift-empty">
          <%= gettext("No classification to steer by yet.") %>
        </p>
        <p :if={match?(%{state: :no_portfolio}, @card)} class="hint" data-role="allocation-drift-empty">
          <%= gettext("No portfolio yet.") %>
        </p>
      </:shared>
      <%!-- Sprint 43 A2 (board 01 ③): the open level's line, the way back
           before the category it names. The button is described by that
           name and its weights, so a screen reader hears where it stands
           when the level opens and the focus goes to it. --%>
      <div :if={@level} class="widget-drift-level" data-role="allocation-drift-level">
        <button
          type="button"
          id={back_id(@uid)}
          class="widget-drift-level__back"
          phx-click="leave_drift_category"
          phx-value-item={@uid}
          aria-label={back_label(@back)}
          aria-describedby={"dashboard-allocation-drift-here" <> @uid}
          data-role="allocation-drift-back"
        ><span aria-hidden="true">‹</span> <span class="widget-drift-level__to" title={@back && @back.name}><%= if @back, do: @back.name, else: gettext("All") %></span></button>
        <p id={"dashboard-allocation-drift-here" <> @uid} class="widget-drift-level__here" data-role="allocation-drift-here"><strong data-name-slot title={@level.name}><%= @level.name %></strong><span class="visually-hidden"> · </span><span><%= gettext("Actual") %> <%= Format.percentage(@level.actual_weight) %> · <%= gettext("Target") %> <%= if @level.has_target do %><%= Format.percentage(drift_target(@level)) %><% else %><.target row={@level} /><% end %></span></p>
      </div>
      <div :if={@ready and @rows != []} class="drift-list" data-role="allocation-drift-table">
        <Figures.entries
          id={"allocation-drift-rows" <> @uid}
          label={if @level, do: @level.name, else: Widgets.title("allocation_drift")}
          name_label={subject(@rows)}
          entries={@rows}
          entry_id={&row_id/1}
          name={&row_name/1}
          table_from={0}
          press={&opener(&1, @uid)}
          entry_attrs={&row_attrs/1}
        >
          <:column :let={row} label={Format.head(gettext("Actual"), :percent)} role="drift-actual"><%= Format.percent(row.actual_weight) %></:column>
          <:column :let={row} label={Format.head(gettext("Target"), :percent)} role="drift-target"><.target row={row} /></:column>
          <:column :let={row} label={Format.head(gettext("Drift"), :points)} lead role="drift-points"><.drift row={row} /></:column>
          <:column :let={row} label={Format.head(gettext("≈ to target"), @card.allocation.base_currency)} role="drift-to-target"><Figures.whole_amount :if={row.drift_value} value={Decimal.negate(row.drift_value)} signed /></:column>
          <:note :let={row} given={&(&1.kind != :security)}><Figures.target_bar value={row.actual_weight} target={aimed(row)} scale={@scale} difference /></:note>
          <:note :let={row} given={&hinted?/1}><.hint_line row={row} currency={@card.allocation.base_currency} /></:note>
        </Figures.entries>
      </div>
      <%!-- What the tile has no room for is counted, never cut; the full
           size draws every row. --%>
      <p :if={@hidden > 0} class="hint widget-drift-rest" data-role="allocation-drift-rest">
        <span><%= ngettext("%{shown} of %{count} row", "%{shown} of %{count} rows", @count, shown: @count - @hidden) %></span>
        <.link :if={Map.get(@item, :full_href)} patch={@item.full_href}><%= gettext("Show all rows") %></.link>
      </p>
      <p :if={@unlisted != []} class="hint widget-drift-hint widget-drift-unlisted" data-role="allocation-drift-unlisted" title={Enum.map_join(@unlisted, ", ", &(&1.name <> " " <> Format.signed_points(&1.drift_weight)))}><span><%= gettext("Not listed here, at ±%{pp} or more:", pp: threshold()) %></span> <span data-name-slot><%= hd(@unlisted).name %></span> <span class="num"><%= Format.signed_points(hd(@unlisted).drift_weight) %></span><span :if={length(@unlisted) > 1}> · <%= ngettext("%{count} more", "%{count} more", length(@unlisted) - 1) %></span></p>
      <%!-- Why the amounts below a category can point the other way than its
           own: the plan's targets do not add up (the editor says so too). --%>
      <p :if={@split} class="hint widget-drift-hint" data-role="allocation-drift-split"><%= gettext("In the plan the subcategories' targets add up to %{sum}, not to %{target}.", @split) %></p>
      <%!-- A level the plan does not reach: why its columns hold dashes. --%>
      <p :if={@untargeted} class="hint widget-drift-hint" data-role="allocation-drift-untargeted"><%= gettext("The plan sets no target on this level, so there is no drift here.") %></p>
      <%!-- What the bars show and from where on a drift is bold; and, on every
           level with an amount, ADR-0023's sentence, said once. --%>
      <p :if={@ready and note(@rows, @scale) != []} class="hint widget-drift-hint" data-role="allocation-drift-note" data-figures="words"><%= Enum.join(note(@rows, @scale), " · ") %></p>
    </Widget.frame>
    """
  end

  defp row_id(%{kind: kind, id: id}), do: "#{kind}#{id && "-#{id}"}"

  # What a category's name is where something is below it: the button that
  # opens its level.
  defp opener(%{opens: nil}, _uid), do: nil

  defp opener(row, uid) do
    %{
      "id" => opener_id(uid, row.opens),
      "phx-click" => "open_drift_category",
      "phx-value-item" => uid,
      "phx-value-category-id" => row.opens,
      "title" => row_name(row),
      "data-role" => "allocation-drift-open",
      "data-keep-scroll" => true
    }
  end

  defp row_attrs(row) do
    %{
      "data-role" => "allocation-drift-row",
      "data-kind" => row.kind,
      "data-name" => row_name(row),
      "data-off-target" => row.kind != :security and Allocation.off_target?(row)
    }
  end

  # A security's line under its figures: what its amount was computed with, or
  # the identifier that tells it from one of the same name.
  defp hinted?(%{kind: :security} = row), do: row.drift_value != nil or row.twin_id != nil
  defp hinted?(_row), do: false

  # One sentence, as every free paragraph is; the ⓘ explains its words.
  defp note(rows, scale) do
    weighed = Enum.reject(rows, &(&1.kind == :security))

    [
      weighed != [] && scale_note(scale, Enum.any?(weighed, & &1.has_target)),
      Enum.any?(weighed, & &1.drift_weight) &&
        gettext("bold from %{pp}", pp: threshold()),
      Enum.any?(rows, & &1.drift_value) && gettext("display only, no order"),
      Enum.any?(rows, &Map.get(&1, :share?)) &&
        gettext("“pro rata”: a share of the category's drift")
    ]
    |> Enum.filter(& &1)
  end

  # What the bars are and what „pro rata“ is together are a third line of the
  # note.
  defp long_note?(rows),
    do: Enum.any?(rows, &(&1.kind != :security)) and Enum.any?(rows, &Map.get(&1, :share?))

  defp scale_note(scale, aimed?) do
    top = scale |> Decimal.mult(100) |> Format.plain_exact() |> Format.in_percent()

    if aimed?,
      do: gettext("Bar actual, stroke target, scale 0 to %{top}", top: top),
      else: gettext("Bar actual, scale 0 to %{top}", top: top)
  end

  attr(:row, :map, required: true)

  # A row's target, a dash a screen reader hears as „Kein Ziel“ without one.
  defp target(assigns) do
    ~H"""
    <%= if @row.has_target do %><%= Format.percent(drift_target(@row)) %><% else %><span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No target") %></span><% end %>
    """
  end

  attr(:row, :map, required: true)

  defp drift(assigns) do
    ~H"""
    <%= if @row.drift_weight do %><%= Format.signed_percent(@row.drift_weight) %><% else %><span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No drift: the plan sets no target") %></span><% end %>
    """
  end

  attr(:row, :map, required: true)
  attr(:currency, :string, required: true)

  # A security's quantity to its target, the read's `rebalance_quantity` with
  # its sign turned, as its amount is, and what it was computed with.
  defp hint_line(assigns) do
    ~H"""
    <span class="drift-hint" data-role="allocation-drift-hint" data-name={@row.name}><SecurityNames.twin_id tag={@row.twin_id} /><%= if @row.drift_value do %><span :if={@row.share?} data-role="drift-share-mark"><%= gettext("pro rata") %> · </span><%= if @row.quantity do %><span data-role="drift-quantity">≈ <%= units(@row.quantity) %> <%= gettext("units") %></span> <span>· <%= gettext("price") %> <%= Format.stored_figure(@row.unit_price) %> <%= @currency %></span> <span><%= gettext("of %{date}", date: Format.date(@row.price_date)) %></span><% else %><span><%= if @row.price_date, do: gettext("no exchange rate"), else: gettext("no price") %></span><% end %><% end %></span>
    """
  end

  @doc "The id of the button that opens a category, in the widget `uid` names."
  @spec opener_id(String.t(), integer()) :: String.t()
  def opener_id(uid, category_id), do: "dashboard-allocation-drift-open#{uid}-#{category_id}"

  @doc "The id of the button that leaves the open level."
  @spec back_id(String.t()) :: String.t()
  def back_id(uid), do: "dashboard-allocation-drift-back" <> uid

  # The category the open level's way back leads to; nil for the top level.
  defp back(allocation, open), do: level(allocation, path_up(allocation, open))

  defp back_label(nil), do: gettext("Back to all categories")
  defp back_label(%{name: name}), do: gettext("Back to %{category}", category: name)

  # The first column's head: what the level lists.
  defp subject(rows) do
    case rows |> Enum.map(&(&1.kind == :security)) |> Enum.uniq() do
      [true] -> gettext("Security")
      [false] -> gettext("Category")
      _both -> gettext("Name")
    end
  end

  # The footer's parts, of which a short line leaves out the last: the
  # portfolio where there are several (MO4; its weights are not the ones of a
  # tile beside it that reads them all), the rows off target (#1358: behind the
  # plan's name they were out of sight on a narrow tile), the plan, the view and
  # what the targets are measured against.
  defp foot(card, plan?, beyond, scope_label) do
    for {_role, part} = named <- [
          portfolio:
            card.portfolio_name && gettext("Portfolio %{name}", name: card.portfolio_name),
          count: plan? && count_line(beyond),
          basis: basis_line(card, plan?),
          view: scope_label,
          portion: plan? && portion(card.allocation)
        ],
        part,
        do: named
  end

  defp count_line(beyond),
    do:
      ngettext(
        "%{count} at ±%{pp} or more",
        "%{count} at ±%{pp} or more",
        length(beyond),
        pp: threshold()
      )

  # The rows of the level that are drawn, how many are not, and the
  # categories off target nobody would see: naming those takes a line, which
  # may take a row.
  defp fitted(allocation, level, all, full?, taken) do
    {rows, hidden} = drawn(all, full?, taken)

    if unlisted(allocation, level, rows) == [] do
      {rows, hidden, []}
    else
      {rows, hidden} = drawn(all, full?, taken + @line_height)
      {rows, hidden, unlisted(allocation, level, rows)}
    end
  end

  # What the plan's targets of an open category's subcategories add up to
  # (the read's `child_target_sum`) and its own, where the two differ as the
  # table prints them; else nil.
  defp split(%{has_target: true, child_target_sum: %Decimal{} = sum} = level) do
    [sum, target] = Enum.map([sum, level.target_weight], &Format.percentage/1)
    if sum != target, do: %{sum: sum, target: target}
  end

  defp split(_level), do: nil

  defp basis_line(card, true) do
    tree = ClassificationName.display(card.tree)

    case card.plan_names do
      [name] -> gettext("Plan “%{plan}” on %{tree}", plan: name, tree: tree)
      [] -> gettext("Targets on %{tree}", tree: tree)
      _several -> gettext("Several active plans on %{tree}", tree: tree)
    end
  end

  defp basis_line(card, false),
    do:
      gettext("No active plan on %{tree}: the actual weights alone.",
        tree: ClassificationName.display(card.tree)
      )

  # ADR-0040 §2, as the section's basis line says it: a plan whose top level
  # allocates less than 100 % measures target and drift against that
  # portion (MO2).
  # Beside a cash target (amendment of 2026-12-05, points 4 and 5) only the
  # category targets are scaled: the cash row's is the entered one.
  defp portion(
         %{drift_basis: "allocated_portion", top_level_target_sum: %Decimal{} = sum} = allocation
       ) do
    if cash_beside?(allocation) do
      gettext(
        "Σ target top level %{sum}: category targets and their drift against the allocated portion, the cash target as entered",
        sum: Format.percentage(sum)
      )
    else
      gettext(
        "Σ target top level %{sum}: target and drift against the allocated portion",
        sum: Format.percentage(sum)
      )
    end
  end

  defp portion(_allocation), do: nil

  # A stored cash target above 0 with a row of its own (on the currency
  # tree cash sits inside the categories, #407).
  defp cash_beside?(%{cash: %{drift_target_weight: %Decimal{} = cash} = row}),
    do: not Map.get(row, :distributed, false) and Decimal.gt?(cash, 0)

  defp cash_beside?(_allocation), do: false

  defp row_name(%{name: :cash}), do: gettext("Cash")
  defp row_name(%{name: name}), do: name

  # A quantity to target (ADR-0023): its sign turned, six decimals at most and
  # no zeros after the last (ADR-0016), masked with the amounts.
  defp units(quantity) do
    shown = quantity |> Decimal.negate() |> Decimal.round(@quantity_places) |> Decimal.normalize()
    Format.signed_decimal(shown, max(0, -shown.exp))
  end
end
