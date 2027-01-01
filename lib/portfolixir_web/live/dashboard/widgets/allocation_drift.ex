defmodule PortfolixirWeb.Dashboard.Widgets.AllocationDrift do
  @moduledoc """
  The widget „Allokation und Drift“ `allocation_drift` (ADR-0062 §12;
  planning board `ux-design-2026-11-21-sprint31/01` ①; idea boards
  `ux-design-2026-11-21-idea-i56` 01, 03 and 06; Sprint 31 D4).

  Every figure is `Portfolixir.Portfolios.Allocation.for_portfolio/3` for
  the first portfolio, the default steering tree (the one Wealth's
  „Allokation & Ziele“ opens on) and the widget's view, the read
  `GET /api/v1/portfolios/:portfolio_id/allocation?classification_id=&view=`
  answers:

    * the drift table, M and T alike — each top-level category of the tree
      and cash, its actual weight („Ist“), the target its drift is
      measured against („Soll“) and its drift (ADR-0023: actual − target,
      positive overweight) with a bar around zero, scaled to the largest
      drift listed. That target is the read's `drift_target_weight`
      (ADR-0040, amendment of 2026-12-05, point 6): for a plan whose top
      level allocates less than 100 % a category's entered target scaled
      to fill what the cash target leaves, the entered one divided by the
      top-level sum where there is no cash target (§2, the read's
      `drift_basis` `allocated_portion`), and the cash row's is its
      entered target in every plan. The basis line says so, so a row's
      Ist − Soll is its drift (Sprint 31 closing act, money lens MO2);
    * „≈ zum Soll“ — the display-only arithmetic of ADR-0023, for every
      row of the table that has a drift: the amount that would close the
      gap, the row's `drift_value` with its sign turned, in the base
      currency, stated as arithmetic, never as an order. A row off target
      (`off_target/1`, the one rule „Abseits des Ziels“ applies too: every
      level of the tree and cash, a drift of ±5 pp or more by
      `Allocation.off_target?/1`, inclusive as the API's `min_drift=`;
      Sprint 31 closing act, money lens MO4) is the one the footer counts;
      its amount stands in the text's color, one inside the threshold in
      the muted one. Until 2026-12-31 a row inside it had no amount, so a
      portfolio near its plan read a whole column of blanks.

  At L (Sprint 38 C1; ADR-0062's amendment of 2026-12-08, point 2; board
  03 „Allokation und Drift“ L of `ux-design-2026-12-08-sprint38/`) the
  table stands under two share bars, „Ist“ and „Soll“ (`shares/1`): each
  row's actual weight and the target its drift is measured against, in
  the row's colour (Wealth's, `CategoryColors`), as wide as its weight;
  the table is their legend, a swatch in every row.

  **A category opens in place** (Sprint 43 A2; ADR-0062's amendment of
  2026-12-31, point 4): its name is a button where something is below it,
  and the level below replaces the bars and the table — its subcategories,
  then its own securities (`rows/2`) — under a line that leads back and
  names the category with its actual weight and its target. A security's
  row states the quantity its hint names and, on a line under it, the
  amount, the unit price and that price's date, „anteilig“ where the hint
  is its share of the category's drift (`hint_basis`): the read's figures,
  the sign turned, never an order. Which level is open is the page's state
  (`open`, a path from `path/2`), per widget and never stored; one that is
  gone gives way to the nearest level there is (`level/2`). Until Sprint
  43 the largest drifts one level down stood under the table as rows.

  A level draws the rows a tile holds whole (`drawn/3`) and counts the
  rest beside the way to its full size, which draws them all. The held
  securities without a value are in no row: the level's warning line counts
  them (`unvalued_position_count`, the read's at the top level).

  The footer counts the rows off target and leads to where the targets
  are edited (`edit_href/1`): the plan editor „Soll-Plan“ on the
  classification's page, for the tree and the view the widget measures
  (Sprint 42 L2; ADR-0062's amendment of 2026-12-17, point 3), where the
  first plan is made too. With several portfolios the
  basis line names the one it reads, the first, as Wealth opens on it.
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
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Allocation, as: AllocationWidget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.SecurityNames
  alias PortfolixirWeb.TransactionManagementLive

  # What a category's row takes off a row of the read.
  @row_figures [
    :actual_weight,
    :target_weight,
    :has_target,
    :drift_target_weight,
    :drift_weight,
    :drift_value
  ]
  @bar_reach 45
  # What an L tile of the grid, 448 px high, leaves a level's rows, in pixels,
  # beside the bars or the level's line, the head and the note: with the line
  # that counts the rows left out, and without it. A row is 28 px, a security
  # with the line under it 49 (measured in both fonts, dashboard_drift.js). The
  # footer's warning line takes a row's room from either.
  @rows_height 234
  @counted_rows_height 198
  @row_height 28
  @security_height 49
  # The identifier a twin's name carries, on a line of its own.
  @twin_height 18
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
            # Two securities of one name are told apart, as on Wealth.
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
  The rows of a level. The top level (nil): the tree's top-level categories
  in the read's order, then cash unless the tree distributes it, each in the
  colour Wealth draws it in (`CategoryColors`: the category's own, else the
  palette's in the tree's order; cash its own). A category's level: its
  subcategories, then its own securities, each in the read's order. A row's
  `opens` is the id of the category it opens, or nil.
  """
  @spec rows(map(), map() | nil) :: [map()]
  def rows(allocation, level \\ nil)

  def rows(%{categories: categories, cash: cash}, nil) do
    top =
      categories
      |> CategoryColors.resolve()
      |> Enum.filter(&(&1.depth == 0))
      |> Enum.map(&category_row(&1, categories))

    if Map.get(cash, :distributed, false) do
      top
    else
      cash_row =
        cash
        |> Map.take(@row_figures)
        |> Map.merge(%{kind: :cash, name: :cash, color: CategoryColors.cash(), opens: nil})

      top ++ [cash_row]
    end
  end

  def rows(%{categories: categories}, %{category_id: id, positions: positions}) do
    below =
      for %{parent_id: ^id} = category <- categories, do: category_row(category, categories)

    below ++ Enum.map(positions, &security_row/1)
  end

  defp category_row(category, categories) do
    category
    |> Map.take([:name, :color | @row_figures])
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
  full size all of them, on the tile as many as stand whole in an L, a row
  less for each line beside them (`lines`: the footer's warning, the rows off
  target that are not listed). Cash, the last row of
  the top level, keeps its place: it is what a category's amount to target
  is taken from or put into.
  """
  @spec drawn([map()], boolean(), non_neg_integer()) :: {[map()], non_neg_integer()}
  def drawn(rows, true, _lines), do: {rows, 0}

  def drawn(rows, false, lines) do
    {cash, others} = Enum.split_with(rows, &(&1.kind == :cash))
    taken = @row_height * (length(cash) + lines)
    heights = Enum.scan(others, taken, &(&2 + height(&1)))

    if List.last(heights, taken) <= @rows_height do
      {rows, 0}
    else
      shown = Enum.count(heights, &(&1 <= @counted_rows_height))
      {Enum.take(others, shown) ++ cash, length(others) - shown}
    end
  end

  defp height(%{kind: :security, twin_id: id} = row) when not is_nil(id),
    do: @twin_height + height(%{row | twin_id: nil})

  defp height(%{kind: :security, drift_value: %Decimal{}}), do: @security_height
  defp height(_row), do: @row_height

  @doc """
  The two share bars at L (Sprint 38 C1; board 03), „Ist“ and „Soll“, off
  the table's rows: `[{:actual, parts}, {:target, parts}]`. A part is a
  row whose weight is above zero — its actual weight, or the target its
  drift is measured against (`drift_target/1`) where the plan sets one —
  with that weight, its row's colour and its width in percent of the bar.
  Both bars take one scale: 100 %, or the larger of their sums where one
  passes it (a plan above 100 %), so neither leaves the tile and the two
  still compare part by part; what a bar's parts leave is its track.
  """
  @spec shares([map()]) :: [{:actual | :target, [map()]}]
  def shares(rows) do
    bars = [
      actual: Enum.map(rows, &{&1, &1.actual_weight}),
      target: Enum.map(rows, &{&1, &1.has_target && drift_target(&1)})
    ]

    bars =
      for {of, weights} <- bars do
        {of,
         for({row, %Decimal{} = weight} <- weights, Decimal.gt?(weight, 0), do: {row, weight})}
      end

    scale =
      bars
      |> Enum.map(fn {_of, parts} ->
        Enum.reduce(parts, Decimal.new(0), fn {_row, weight}, sum -> Decimal.add(sum, weight) end)
      end)
      |> Enum.max(Decimal, fn -> Decimal.new(1) end)
      |> Decimal.max(Decimal.new(1))

    for {of, parts} <- bars do
      {of,
       for {row, weight} <- parts do
         %{
           name: row_name(row),
           color: row.color,
           weight: weight,
           width:
             weight
             |> Decimal.mult(100)
             |> Decimal.div(scale)
             |> Decimal.round(2)
             |> Decimal.to_string(:normal)
         }
       end}
    end
  end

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

  @doc "The threshold in percentage points, as the screens say it: `\"5\"`."
  @spec threshold_pp() :: String.t()
  def threshold_pp,
    do:
      Allocation.off_target_threshold()
      |> Decimal.mult(100)
      |> Decimal.normalize()
      |> Decimal.to_string(:normal)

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
          lines = Enum.count([unvalued > 0, split != nil], & &1)

          {rows, hidden, unlisted} =
            fitted(allocation, level, all, Map.get(assigns.item, :full, false), lines)

          plan? = allocation.has_plan

          assign(assigns,
            level: level,
            back: level && back(allocation, assigns.open),
            rows: rows,
            count: length(all),
            hidden: hidden,
            unvalued: unvalued,
            unlisted: unlisted,
            split: split,
            beyond: off_target(allocation),
            # Without a plan there is no target and no deviation to draw. The
            # bars are of the top level, whose table is their legend, and they
            # are of all its rows: a part left out would read as an empty one.
            shares: if(plan? and is_nil(level), do: shares(all), else: []),
            untargeted:
              plan? and level != nil and
                not Enum.any?(all, &(&1.has_target or &1.drift_value != nil)),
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
            beyond: [],
            shares: [],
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
        <%= gettext("Actual: the category's value ÷ the value of the portfolio's holdings and cash in the view, each priced by its latest quote, as Wealth's allocation reads it.") %>
      </:info>
      <:info>
        <%= gettext("“Arithmetically to target” is the drift in money with its sign turned: the amount that would close the gap at today's values, muted for a drift under ±%{pp} pp. Display only: no order, no fees or taxes.", pp: threshold_pp()) %>
      </:info>
      <:info>
        <%= gettext("The two bars: each row's actual weight and the target its drift is measured against, in the row's colour and as wide as its weight; the table names every part, at the full size where the tile has no room for all rows.") %>
      </:info>
      <:info>
        <%= gettext("A category's name opens it: its subcategories, then its securities. A security's units are the amount ÷ the unit price, in the base currency, of the date named: the price it is valued at, or its latest quote where it is not held. Without a target of its own it says “pro rata”: its share, by value, of the drift of the category it stands in, where the plan sets that one a target.") %>
      </:info>
      <:warning :if={@unvalued > 0} role="drift-unvalued">
        <%= ngettext("%{count} position without a value", "%{count} positions without a value", @unvalued) %>
      </:warning>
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
      <%!-- Sprint 38 C1 (board 03 „Allokation und Drift“ L; board 02,
           rule 2): „Ist“ and „Soll“ as two share bars, each part in its
           row's full colour and as wide as its weight. A picture of the
           table under them, which names every part and says every figure,
           so the bars are hidden from a screen reader. --%>
      <div :if={@shares != []} class="drift-shares" data-role="allocation-drift-shares" aria-hidden="true">
        <%= for {of, parts} <- @shares do %>
          <span class="drift-shares__label"><%= share_label(of) %></span>
          <span class="drift-share" data-role="drift-share" data-of={of}>
            <span
              :for={part <- parts}
              class="drift-share__part"
              data-role="drift-share-part"
              data-name={part.name}
              data-weight={Decimal.to_string(part.weight, :normal)}
              style={"width: #{part.width}%; background: #{part.color}"}
              title={part.name <> " " <> weight(part.weight)}
            ></span>
          </span>
        <% end %>
      </div>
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
        <p id={"dashboard-allocation-drift-here" <> @uid} class="widget-drift-level__here" data-role="allocation-drift-here"><strong data-name-slot title={@level.name}><%= @level.name %></strong><span class="visually-hidden"> · </span><span><%= gettext("Actual") %> <%= weight(@level.actual_weight) %> · <%= gettext("Target") %> <.target row={@level} /></span></p>
      </div>
      <table
        :if={@ready and @rows != []}
        class={["data-table widget-drift-table", @level && "widget-drift-table--level"]}
        aria-label={@level && @level.name}
        data-role="allocation-drift-table"
      >
        <thead>
          <tr>
            <th scope="col"><%= subject(@rows) %></th>
            <th scope="col" class="num"><%= gettext("Actual") %></th>
            <th scope="col" class="num"><%= gettext("Target") %></th>
            <th scope="col" class="num"><%= gettext("Drift") %></th>
            <th scope="col" class="num"><%= gettext("≈ to target") %></th>
          </tr>
        </thead>
        <tbody>
          <%= for row <- @rows do %>
            <tr
              class={row.kind == :security && "is-security"}
              data-role="allocation-drift-row"
              data-name={row_name(row)}
              data-off-target={row.kind != :security and Allocation.off_target?(row)}
            >
              <th scope="row">
                <span :if={@shares != []} class="drift-swatch" data-role="drift-swatch" style={"background: #{row.color}"} aria-hidden="true"></span><button
                  :if={row.opens}
                  type="button"
                  id={opener_id(@uid, row.opens)}
                  class="widget-drift-open"
                  phx-click="open_drift_category"
                  phx-value-item={@uid}
                  phx-value-category-id={row.opens}
                  title={row_name(row)}
                  data-role="allocation-drift-open"
                  data-keep-scroll
                ><span class="widget-drift-open__name" data-name-slot><%= row_name(row) %></span><span class="widget-drift-open__mark" aria-hidden="true">›</span></button><%= if row.kind == :security do %><span class="widget-drift-security"><span class="widget-drift-security__name" data-name-slot title={row.name}><%= row.name %></span><SecurityNames.twin_id tag={row.twin_id} /></span><% else %><%= if is_nil(row.opens), do: row_name(row) %><% end %>
              </th>
              <td class="num" data-role="drift-actual"><%= weight(row.actual_weight) %></td>
              <td class="num" data-role="drift-target"><.target row={row} /></td>
              <td class="num">
                <span class="widget-drift-table__drift">
                  <span :if={row.drift_weight && row.kind != :security} class="drift-bar" aria-hidden="true">
                    <span
                      class={["drift-bar__fill", side(row.drift_weight)]}
                      style={"width: #{bar_width(row.drift_weight, @rows)}%"}
                    >
                    </span>
                  </span>
                  <span class={sign_class(row.drift_weight)} data-role="drift-points"><%= if row.drift_weight do %><%= points(row.drift_weight) %><% else %><span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No drift: the plan sets no target") %></span><% end %></span>
                </span>
              </td>
              <td class="num widget-drift-table__to-target" data-role="allocation-drift-arithmetic"><.quantity :if={row.kind == :security && row.quantity} row={row} /><.arithmetic :if={row.kind != :security && row.drift_value} row={row} currency={@card.allocation.base_currency} /></td>
            </tr>
            <tr :if={row.kind == :security && row.drift_value} class="widget-drift-table__under">
              <td colspan="5"><.hint_line row={row} currency={@card.allocation.base_currency} /></td>
            </tr>
          <% end %>
        </tbody>
      </table>
      <%!-- What the tile has no room for is counted, never cut; the full
           size draws every row. --%>
      <p :if={@hidden > 0} class="hint widget-drift-rest" data-role="allocation-drift-rest">
        <span><%= ngettext("%{shown} of %{count} row", "%{shown} of %{count} rows", @count, shown: @count - @hidden) %></span>
        <.link :if={Map.get(@item, :full_href)} patch={@item.full_href}><%= gettext("Show all rows") %></.link>
      </p>
      <p :if={@unlisted != []} class="hint widget-drift-hint widget-drift-unlisted" data-role="allocation-drift-unlisted" title={Enum.map_join(@unlisted, ", ", &(&1.name <> " " <> points(&1.drift_weight)))}><span><%= gettext("Not listed here, at ±%{pp} pp or more:", pp: threshold_pp()) %></span> <span data-name-slot><%= hd(@unlisted).name %></span> <span class={["num", sign_class(hd(@unlisted).drift_weight)]}><%= points(hd(@unlisted).drift_weight) %></span><span :if={length(@unlisted) > 1}> · <%= ngettext("%{count} more", "%{count} more", length(@unlisted) - 1) %></span></p>
      <%!-- Why the amounts below a category can point the other way than its
           own: the plan's targets do not add up (the editor says so too). --%>
      <p :if={@split} class="hint widget-drift-hint" data-role="allocation-drift-split"><%= gettext("In the plan the subcategories' targets add up to %{sum}%, not to %{target}%.", @split) %></p>
      <%!-- A level the plan does not reach: why its columns hold dashes. --%>
      <p :if={@untargeted} class="hint widget-drift-hint" data-role="allocation-drift-untargeted"><%= gettext("The plan sets no target on this level, so there is no drift here.") %></p>
      <%!-- ADR-0023: arithmetic, display only, said once, on every level. --%>
      <p :if={Enum.any?(@rows, & &1.drift_value)} class="hint widget-drift-hint" data-role="allocation-drift-note"><%= gettext("≈ to target: display only, no order") %><%= if Enum.any?(@rows, &Map.get(&1, :share?)) do %>. <%= gettext("“pro rata”: no target of its own, a share of the category's drift by value") %><% end %></p>
    </Widget.frame>
    """
  end

  attr(:row, :map, required: true)
  attr(:currency, :string, required: true)

  # A row's amount in the „≈ zum Soll“ column; its name for a screen
  # reader, so the cell reads as the line under the table does.
  defp arithmetic(assigns) do
    ~H"""
    <span data-role="drift-arithmetic" data-name={row_name(@row)}><span class="visually-hidden"><%= row_name(@row) %> ≈ </span><span class="num"><%= corrective(@row) %></span><small> <%= @currency %></small></span>
    """
  end

  attr(:row, :map, required: true)

  # A row's target, a dash a screen reader hears as „Kein Ziel“ without one.
  defp target(assigns) do
    ~H"""
    <%= if @row.has_target do %><%= weight(drift_target(@row)) %><% else %><span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No target") %></span><% end %>
    """
  end

  attr(:row, :map, required: true)

  # A security's quantity to its target: the read's `rebalance_quantity`
  # with its sign turned, as its amount is.
  defp quantity(assigns) do
    ~H"""
    <span data-role="drift-quantity" data-name={@row.name}><span class="visually-hidden"><%= @row.name %> </span><span class="num"><%= units(@row.quantity) %></span><small> <%= gettext("units") %></small></span>
    """
  end

  attr(:row, :map, required: true)
  attr(:currency, :string, required: true)

  # The line under a security's row: what its quantity was computed with.
  defp hint_line(assigns) do
    ~H"""
    <span data-role="allocation-drift-hint" data-name={@row.name}><span class="visually-hidden"><%= @row.name %> </span><span :if={@row.share?} data-role="drift-share-mark"><%= gettext("pro rata") %> · </span><span>≈ <span class="num"><%= corrective(@row) %></span> <%= @currency %></span> <%= if @row.quantity do %><span>· <%= gettext("price") %> <span class="num"><%= TransactionManagementLive.stored_figure(@row.unit_price) %></span> <%= @currency %></span> <span><%= gettext("of %{date}", date: Format.date(@row.price_date)) %></span><% else %><span>· <%= if @row.price_date, do: gettext("no exchange rate"), else: gettext("no price") %></span><% end %></span>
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
  # tile beside it that reads them all), the plan, the rows off target, the
  # view and what the targets are measured against.
  defp foot(card, plan?, beyond, scope_label) do
    for {_role, part} = named <- [
          portfolio:
            card.portfolio_name && gettext("Portfolio %{name}", name: card.portfolio_name),
          basis: basis_line(card, plan?),
          count: plan? && count_line(beyond),
          view: scope_label,
          portion: plan? && portion(card.allocation)
        ],
        part,
        do: named
  end

  defp count_line(beyond),
    do:
      ngettext(
        "%{count} at ±%{pp} pp or more",
        "%{count} at ±%{pp} pp or more",
        length(beyond),
        pp: threshold_pp()
      )

  # The rows of the level that are drawn, how many are not, and the
  # categories off target nobody would see: naming those takes a line, which
  # may take a row.
  defp fitted(allocation, level, all, full?, lines) do
    {rows, hidden} = drawn(all, full?, lines)

    if unlisted(allocation, level, rows) == [] do
      {rows, hidden, []}
    else
      {rows, hidden} = drawn(all, full?, lines + 1)
      {rows, hidden, unlisted(allocation, level, rows)}
    end
  end

  # What the plan's targets of an open category's subcategories add up to
  # (the read's `child_target_sum`) and its own, where the two differ as the
  # table prints them; else nil.
  defp split(%{has_target: true, child_target_sum: %Decimal{} = sum} = level) do
    [sum, target] = Enum.map([sum, level.target_weight], &Format.percent/1)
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

  # ADR-0040 §2, as Wealth's basis line says it: a plan whose top level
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
        sum: weight(sum)
      )
    else
      gettext(
        "Σ target top level %{sum}: target and drift against the allocated portion",
        sum: weight(sum)
      )
    end
  end

  defp portion(_allocation), do: nil

  # A stored cash target above 0 with a row of its own (on the currency
  # tree cash sits inside the categories, #407).
  defp cash_beside?(%{cash: %{drift_target_weight: %Decimal{} = cash} = row}),
    do: not Map.get(row, :distributed, false) and Decimal.gt?(cash, 0)

  defp cash_beside?(_allocation), do: false

  defp share_label(:actual), do: gettext("Actual")
  defp share_label(:target), do: gettext("Target")

  defp row_name(%{name: :cash}), do: gettext("Cash")
  defp row_name(%{name: name}), do: name

  defp weight(%Decimal{} = value), do: Format.percent(value) <> "%"
  defp weight(_none), do: "—"

  @doc "A drift in signed percentage points, in the sign every figure has (`Format`)."
  @spec points(Decimal.t()) :: String.t()
  def points(drift_weight) do
    sign =
      case Format.displayed_percent_sign(drift_weight) do
        :negative -> "-"
        :positive -> "+"
        _zero -> ""
      end

    gettext("%{pp} pp", pp: sign <> Format.percent(Decimal.abs(drift_weight)))
  end

  @doc """
  The amount that would close a row's gap (ADR-0023's arithmetic): its
  `drift_value` with the sign turned, signed, two places; the privacy
  mode's mask while it is on (`PortfolixirWeb.Format.signed_decimal/3`),
  so it is rendered, never concatenated.
  """
  @spec corrective(map()) :: String.t() | struct()
  def corrective(row), do: Format.signed_decimal(Decimal.negate(row.drift_value), 2)

  # `corrective/1` for a quantity: its sign turned, six decimals at most and
  # no zeros after the last (ADR-0016), masked with the amounts.
  defp units(quantity) do
    shown = quantity |> Decimal.negate() |> Decimal.round(@quantity_places) |> Decimal.normalize()
    Format.signed_decimal(shown, max(0, -shown.exp))
  end

  defp side(drift_weight),
    do: if(Decimal.compare(drift_weight, 0) == :lt, do: "is-under", else: "is-over")

  defp bar_width(drift_weight, rows) do
    worst =
      rows
      |> Enum.filter(& &1.drift_weight)
      |> Enum.map(&Decimal.abs(&1.drift_weight))
      |> Enum.max(Decimal, fn -> Decimal.new(0) end)

    if Decimal.compare(worst, 0) == :gt do
      drift_weight
      |> Decimal.abs()
      |> Decimal.div(worst)
      |> Decimal.mult(@bar_reach)
      |> Decimal.round(1)
      |> Decimal.to_string(:normal)
    else
      "0"
    end
  end

  # As „Abseits des Ziels“ colours it (#1149): an underweight drift as
  # displayed is negative; an overweight one keeps the text colour, its
  # sign and the bar's side say the direction.
  defp sign_class(value) do
    if Format.displayed_percent_sign(value) == :negative, do: "is-negative", else: nil
  end
end
