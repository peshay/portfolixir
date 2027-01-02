defmodule PortfolixirWeb.Dashboard.Widgets.Allocation do
  @moduledoc """
  The section widget „Allokation“ `allocation` (I57; Sprint 32 W2;
  ADR-0062's amendment of 2026-11-25, points 3 and 7; planning board
  `ux-design-2026-11-25-sprint32/02` ②): the allocation against the
  plan.

  Every figure is `Portfolixir.Portfolios.Allocation.for_portfolio/3` for
  the first portfolio, the tree picked (the default steering tree,
  `Portfolixir.Classifications.default_classification/1`, until one is
  picked) and the scope, the read `GET
  /api/v1/portfolios/:portfolio_id/allocation?classification_id=&view=`
  answers (`allocation_for/3`):

    * **tree or positions** — the tree's sunburst with its legend and the
      drift table (the sunburst as rows: value, actual, target, drift, a
      category opening its securities), or the flat worklist of every
      position by its drift;
    * the **display-only rebalancing hints** of ADR-0023 („Verkauf ≈ …
      Stück“): arithmetic beside a drift, never an order, nothing stored;
    * the **drift chips**, the human half of the API's `min_drift=`, and
      the **classification choice**.

  The section's controls keep their state per widget, for the page's life
  (`PortfolixirWeb.DashboardLive`), nothing stored. The state's changes
  are this module's (`toggle_category/2`, `toggle_all/2`,
  `select_segment/2`, `sort/2`). The
  targets are edited on the Classifications page, linked from the plan
  line and the notes (ADR-0022's amendment of 2026-11-21, point 3).

  The ids of a section drawn on a dashboard carry the widget's prefix
  (`prefix`), so two widgets never share one. It draws one form in every width
  class (ADR-0062's amendment of 2026-12-13, point 1; Sprint 41 N3): the
  same markup, drawn once (`widget--single-form`), its drift table rows
  under a tile of 440 px.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.ClassificationName
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  @unassigned_color CategoryColors.unassigned()
  @fallback_color "#6b7280"
  @cash_color CategoryColors.cash()
  @drift_steps ["1", "2", "5"]

  # -- the read -------------------------------------------------------------------

  @doc """
  The allocation of `portfolio_id` in the tree `classification_id`, with
  the read's options (`view:`, `pricing_context:`): `{:ok, nil}` without a
  tree (#1366: no classification, no allocation), else what
  `Allocation.for_portfolio/3` answers.
  """
  @spec allocation_for(integer(), integer() | nil, keyword()) ::
          {:ok, map() | nil} | {:error, term()}
  def allocation_for(_portfolio_id, nil, _opts), do: {:ok, nil}

  def allocation_for(portfolio_id, classification_id, opts),
    do: Allocation.for_portfolio(portfolio_id, classification_id, opts)

  @doc """
  A loaded allocation made ready to draw, the one landing spot: each
  category's display colour resolved, a twin's identifier on each
  position, and the two lookups the collapsible tree needs (each
  category's parent, and the categories with child categories). `nil`
  for no allocation.
  """
  @spec prepare(map() | nil) :: %{
          allocation: map() | nil,
          parent_map: map(),
          parents_with_children: MapSet.t()
        }
  def prepare(nil), do: %{allocation: nil, parent_map: %{}, parents_with_children: MapSet.new()}

  def prepare(allocation) do
    allocation = allocation |> with_display_colors() |> with_twin_ids()

    parents_with_children =
      allocation.categories
      |> Enum.map(& &1.parent_id)
      |> Enum.reject(&is_nil/1)
      |> MapSet.new()

    %{
      allocation: allocation,
      parent_map: Map.new(allocation.categories, &{&1.category_id, &1.parent_id}),
      parents_with_children: parents_with_children
    }
  end

  @doc """
  The widget's read, in the dashboard's background task: the allocation
  of the first portfolio in the tree `classification_id` (the default
  steering tree when it is nil or no longer stored) for the scope
  `scope_id` (nil for Everything; a vanished view reads Everything),
  prepared to draw (`prepare/1`), with the trees to choose from, the tree
  read and the scope. `%{state: :no_portfolio}` without a portfolio.
  """
  @spec read(integer() | nil, integer() | nil) :: map()
  def read(scope_id, classification_id) do
    classifications = Classifications.list_classifications()
    tree_id = tree_id(classification_id, classifications)

    case Portfolios.first_portfolio() do
      nil ->
        %{state: :no_portfolio}

      portfolio ->
        view = scope_id && Buckets.get_view(scope_id)
        view_id = view && view.id

        case allocation_for(portfolio.id, tree_id, view: view_id) do
          {:ok, allocation} ->
            allocation
            |> prepare()
            |> Map.merge(%{
              state: :ok,
              classifications: classifications,
              classification_id: tree_id,
              view_id: view_id,
              view_name: view && view.name,
              portfolio_name: if(Portfolios.count_portfolios() > 1, do: portfolio.name)
            })

          {:error, :view_not_found} ->
            read(nil, classification_id)

          # The tree was deleted between the list and the read: the default.
          {:error, :not_found} when not is_nil(classification_id) ->
            read(scope_id, nil)

          {:error, _reason} ->
            %{state: :no_portfolio}
        end
    end
  end

  defp tree_id(id, classifications) when is_integer(id) do
    if Enum.any?(classifications, &(&1.id == id)),
      do: id,
      else: tree_id(nil, classifications)
  end

  defp tree_id(_id, classifications) do
    case Classifications.default_classification(classifications) do
      nil -> nil
      classification -> classification.id
    end
  end

  # -- the state of the section's controls -----------------------------------------

  @doc "The drift chips' steps, in percentage points."
  @spec drift_steps() :: [String.t()]
  def drift_steps, do: @drift_steps

  @doc """
  The mode a button's value names, matched against a whitelist (never an
  atom made from input, AGENTS.md): `{:ok, :tree | :flat}` or `:error`.
  """
  @spec mode(term()) :: {:ok, :tree | :flat} | :error
  def mode("tree"), do: {:ok, :tree}
  def mode("flat"), do: {:ok, :flat}
  def mode(_value), do: :error

  @doc """
  The expanded categories after a category's toggle (ADR-0023's
  drill-down): the category named by `raw_id` (a sent id, or
  `"unassigned"` for the unassigned bucket) opened or closed; `:error`
  for a value that names none. Pure display state; nothing is stored.
  """
  @spec toggle_category(MapSet.t(), term()) :: {:ok, MapSet.t()} | :error
  def toggle_category(expanded, "unassigned"), do: {:ok, flip(expanded, :unassigned)}

  def toggle_category(expanded, raw_id) do
    case LiveParam.fetch_id(raw_id) do
      {:ok, category_id} -> {:ok, flip(expanded, category_id)}
      :error -> :error
    end
  end

  defp flip(set, member) do
    if MapSet.member?(set, member), do: MapSet.delete(set, member), else: MapSet.put(set, member)
  end

  @doc """
  One toggle (UAT fix round): expand-all reveals every level down to the
  positions (unassigned included); once everything is open the same
  button collapses back to the top-level bird's view.
  """
  @spec toggle_all(map() | nil, MapSet.t()) :: MapSet.t()
  def toggle_all(allocation, expanded) do
    if all_categories_expanded?(allocation, expanded),
      do: MapSet.new(),
      else: all_expandable_ids(allocation)
  end

  @doc """
  The mobile substitute for hover: a tapped slice, echoed in the centre.
  Values are display strings straight from the section's own render; HEEx
  escapes them. #1366 line 1: a tap on the selected slice again brings
  the total back (`nil`).
  """
  @spec select_segment(map() | nil, map()) :: map() | nil
  def select_segment(selected, params) do
    segment = %{
      name: LiveParam.string(params["name"]) || "",
      percent: LiveParam.string(params["percent"]) || "",
      value: LiveParam.string(params["amount"]) || "",
      target: LiveParam.string(params["target"]) || "",
      color: safe_color(params["color"])
    }

    if segment == selected, do: nil, else: segment
  end

  @doc """
  The flat worklist's sort after a click on a column head: the active key
  flips its direction; a new numeric key starts desc (worklist semantics:
  biggest lever first), the category label starts asc (alphabetical
  reading order). `:error` for a key the list does not sort by.
  """
  @spec sort({atom(), :asc | :desc}, term()) :: {:ok, {atom(), :asc | :desc}} | :error
  def sort(current, key) when key in ["value", "drift", "weight", "category"] do
    key = String.to_existing_atom(key)

    case current do
      {^key, dir} -> {:ok, {key, flip_dir(dir)}}
      _other -> {:ok, {key, initial_dir(key)}}
    end
  end

  def sort(_current, _key), do: :error

  @doc """
  The section's state on a dashboard, per widget, before any click: the
  tree, the default tree, no category open, no slice picked, no drift
  chip, the flat worklist by the signed drift, overweight first.
  """
  @spec initial_state() :: map()
  def initial_state,
    do: %{
      mode: :tree,
      classification_id: nil,
      expanded: MapSet.new(),
      selected_segment: nil,
      min_drift_pp: nil,
      flat_sort: {:drift, :desc}
    }

  # -- the section ------------------------------------------------------------------

  attr(:prefix, :string,
    default: "",
    doc: "the prefix of the section's ids"
  )

  attr(:item, :string, default: nil, doc: "on a dashboard, the widget each event names")
  attr(:mode, :atom, required: true)
  attr(:classifications, :list, required: true)
  attr(:classification_id, :any, required: true)

  @doc "The section's controls, in its head: tree or positions, and the tree."
  def controls(assigns) do
    ~H"""
    <%!-- Tree answers "is my structure on plan?"; Positions is the
         flat rebalancing worklist - sorting belongs to a flat list,
         not to a hierarchy (owner request). --%>
    <%!-- #875: the segmented group ({components.selected-segment}),
         so the two states look different, not only sound different. --%>
    <div class="segmented-control" role="group" aria-label={gettext("Allocation view")}>
      <button
        type="button"
        data-role="allocation-mode-tree"
        class={["segmented-control__option", @mode == :tree && "is-active"]}
        phx-click="set_allocation_mode"
        phx-value-item={@item}
        phx-value-mode="tree"
        aria-pressed={to_string(@mode == :tree)}
      >
        <%= gettext("Tree") %>
      </button>
      <button
        type="button"
        data-role="allocation-mode-flat"
        class={["segmented-control__option", @mode == :flat && "is-active"]}
        phx-click="set_allocation_mode"
        phx-value-item={@item}
        phx-value-mode="flat"
        aria-pressed={to_string(@mode == :flat)}
      >
        <%= gettext("Positions") %>
      </button>
    </div>
    <form id={@prefix <> "allocation-classification-form"} phx-change="select_classification">
      <%!-- On a dashboard the widget it belongs to (Sprint 32 W2). --%>
      <input :if={@item} type="hidden" name="item" value={@item} />
      <label class="visually-hidden" for={@prefix <> "allocation-classification"}>
        <%= gettext("Classification") %>
      </label>
      <select id={@prefix <> "allocation-classification"} name="classification_id">
        <%= for classification <- @classifications do %>
          <option value={classification.id} selected={classification.id == @classification_id}>
            <%= ClassificationName.display(classification) %>
          </option>
        <% end %>
      </select>
    </form>
    """
  end

  attr(:prefix, :string,
    default: "",
    doc: "the prefix of the section's ids"
  )

  attr(:item, :string, default: nil, doc: "on a dashboard, the widget each event names")
  attr(:allocation, :any, required: true, doc: "nil while the read runs or without a tree")
  attr(:mode, :atom, required: true)
  attr(:classification_id, :any, required: true)
  attr(:selected_segment, :any, required: true)
  attr(:expanded, :any, required: true)
  attr(:parent_map, :map, required: true)
  attr(:parents_with_children, :any, required: true)
  attr(:min_drift_pp, :any, required: true)
  attr(:flat_sort, :any, required: true)
  attr(:currency, :string, default: nil, doc: "the drift's currency, nil while it is not known")
  attr(:view_id, :any, required: true)
  attr(:view_name, :string, default: nil, doc: "the view's name, nil for Everything")

  attr(:portfolio_name, :string,
    default: nil,
    doc: "of several portfolios the one read, else nil"
  )

  @doc """
  The section's body: the plan line, the sunburst and the drift table or
  the flat worklist; without a tree a line saying so, and while the read
  runs the skeleton.
  """
  def body(assigns) do
    # A threshold selects by drift, and a read without a plan has none
    # (ADR-0023, amendment of 2026-12-05): a threshold kept from another
    # tree filters nothing there, where the chips to lift it are not drawn.
    assigns =
      update(assigns, :min_drift_pp, fn pp ->
        if assigns.allocation && assigns.allocation.has_plan, do: pp
      end)

    ~H"""
    <%= if @allocation do %>
      <%!-- The SOLL side follows the active view's plan (ADR-0020). With a
           plan the Σ-vs-100% header shows; without one the allocation is
           IST-only and a hint deep-links into the per-view plan editor. --%>
      <%!-- The chart's basis line (issue 793, Part 4 rule 9): the plan
           with its top-level Σ — the sentence that floated above the
           chart, folded in — the view and the as-of date. A 0% top
           level over a plan steered deeper in the tree is explained,
           not left as a contradiction (fix round). --%>
      <p class="summary-basis allocation-basis" data-role="allocation-basis">
        <%!-- The total beside it may be of every portfolio (MO4). --%>
        <%= if @portfolio_name do %><%= gettext("Portfolio %{name}", name: @portfolio_name) %> ·<% end %>
        <%= if @allocation.has_plan do %>
          <%= gettext("Plan on %{classification}",
            classification: allocation_tree_name(@allocation)
          ) %>
          <%!-- #875: the warning colour only above 100 % (ADR-0040 §3,
               DESIGN.md D3); a plan that allocates less says what its
               drift measures against (§2) — the Σ before it is that
               allocated portion. --%>
          · <span
            class={["target-sum", plan_overshoot(@allocation) && "is-target-mismatch"]}
            data-role="target-sum-top-level"
          >
            <%= gettext("Σ target top level:") %>
            <%= Format.percentage(@allocation.top_level_target_sum) %>
            <span
              :if={Map.get(@allocation, :drift_basis) == "allocated_portion"}
              data-role="drift-basis"
            >
              — <%= gettext("drift against the allocated portion") %>
            </span>
          </span>
        <% else %>
          <%= gettext("Actual allocation on %{classification}",
            classification: allocation_tree_name(@allocation)
          ) %>
        <% end %>
        · <%= gettext("View %{name}", name: view_name(@view_name)) %>
        · <%= gettext("as of %{date}", date: Format.date(Portfolixir.Clock.today())) %>
      </p>
      <%= if not @allocation.has_plan do %>
        <%!-- Scope-aware copy (fix round): only a named view may talk
             about "this view"; the Gesamt scope speaks plainly. --%>
        <p class="hint no-plan-hint" data-role="no-plan-hint" role="status">
          <%= if @view_id do %>
            <%= gettext("No target plan for this view — showing actual allocation only.") %>
          <% else %>
            <%= gettext("No target plan yet — showing actual allocation only.") %>
          <% end %>
          <%!-- #1532 (R-028): a built-in tree's page has no plan editor
               (pick J10 A), so the hint names the door that writes such a
               plan instead of linking to a page without one. --%>
          <%= if Map.get(@allocation, :classification_built_in, false) do %>
            <span data-role="no-plan-builtin"><%= ClassificationName.builtin_plan_note() %></span>
          <% else %>
            <.link navigate={plan_editor_path(@classification_id, @view_id)}>
              <%= if @view_id do %>
                <%= gettext("Create a plan for this view") %>
              <% else %>
                <%= gettext("Create a plan") %>
              <% end %>
            </.link>
          <% end %>
        </p>
      <% end %>
      <%= if @mode == :tree do %>
      <div class="donut-wrap">
        <div class="sunburst-pane">
          <%!-- #1366 line 1: with a slice selected, a tap on the
               figure (the centre lets it through to the chart), a tap
               outside it and Escape bring the total back; a slice's
               own phx-click is nearer, so a tap on a slice selects
               it. Nothing listens while nothing is selected. --%>
          <div
            class="sunburst-figure"
            data-role="sunburst-figure"
            phx-click={@selected_segment && "clear_segment"}
            phx-value-item={@item}
            phx-click-away={@selected_segment && "clear_segment"}
            phx-window-keydown={@selected_segment && "clear_segment"}
            phx-key={@selected_segment && "Escape"}
          >
            <.allocation_sunburst segments={sunburst_segments(@allocation)} prefix={@prefix} item={@item} />
            <.sunburst_centre centre={sunburst_centre(@selected_segment, @allocation)} />
          </div>
        </div>
        <.legend
          id={@prefix <> "allocation-legend"}
          entries={legend_entries(@allocation)}
          total={@allocation.total_value}
          currency={@allocation.base_currency}
        />
      </div>

      <%!-- #719 (D3): findings are {components.data-note} rows above
           the table, never pills inside data cells — over-100 % sums at
           attention, position-vs-category conflicts at problem, stale
           position targets at attention. One status region wraps the
           list (data-note aria rule). --%>
      <div
        :if={
          @allocation.has_plan and
            (conflicted_categories(@allocation) != [] or
               stale_categories(@allocation) != [] or plan_overshoot(@allocation))
        }
        role="status"
        class="allocation-findings"
      >
        <%!-- I1 (board ux-design-2026-11-03-sprint23-i1, Allokation ③
             ⑤; found while drawing 6): the problem leads, every
             finding clamps, and each remedy link leaves its sentence
             for the note's actions as a command of its own, visible
             under the clamp. --%>
        <AppShell.data_note
          :if={conflicted_categories(@allocation) != []}
          severity={:problem}
          id={@prefix <> "target-conflict-note"}
          data-role="target-conflict-note"
          clamp
        >
          <%= gettext(
            "The position targets steer in %{categories}: their sum overrides the stored category weight.",
            categories: Enum.join(conflicted_categories(@allocation), ", ")
          ) %>
          <:actions>
            <a href="/classifications">
              <%= gettext("Align the position targets and the category weight on the Classifications page") %>
            </a>
          </:actions>
        </AppShell.data_note>
        <AppShell.data_note
          :if={plan_overshoot(@allocation)}
          severity={:attention}
          id={@prefix <> "plan-overshoot-note"}
          data-role="plan-overshoot-note"
          clamp
        >
          <%= gettext(
            "The plan's top-level targets sum to %{sum} — more than 100%. Drift keeps steering against the stored weights.",
            sum: Format.percentage(plan_overshoot(@allocation))
          ) %>
          <:actions>
            <%!-- #1358: the editor of this very plan, where its tree has one. --%>
            <span :if={Map.get(@allocation, :classification_built_in, false)}>
              <%= ClassificationName.builtin_plan_note() %>
            </span>
            <a
              :if={not Map.get(@allocation, :classification_built_in, false)}
              href={plan_editor_path(@classification_id, @view_id) <> "&form=plan"}
            ><%= gettext("Trim the plan on the Classifications page") %></a>
          </:actions>
        </AppShell.data_note>
        <AppShell.data_note
          :if={stale_categories(@allocation) != []}
          severity={:attention}
          id={@prefix <> "stale-target-note"}
          data-role="stale-target-note"
          clamp
        >
          <%= gettext(
            "A position target filed in %{categories} is stale: its security was moved or unassigned. It keeps counting there until it is re-filed.",
            categories: Enum.join(stale_categories(@allocation), ", ")
          ) %>
          <:actions>
            <a href="/classifications"><%= gettext("Re-file it on the Classifications page") %></a>
          </:actions>
        </AppShell.data_note>
      </div>

      <%!-- One expand/collapse toggle directly above the table (UAT fix
           round): the label states the action it will perform next.
           Beside it the drift threshold — the human half of the API's
           `min_drift=`, same predicate, same rows. --%>
      <%!-- The one uniform chart-as-table disclosure (UX-DR10, issue
           793): the drift table beneath IS the sunburst's table and
           gains the disclosure head. --%>
      <%!-- #1339 (board ux-design-2026-11-03-sprint23-i1 ⑦): a patch
           strips the `open` the browser set, so a category toggled
           inside folded the table shut; the shell's
           `DisclosureState` hook puts it back. --%>
      <details
        id={@prefix <> "allocation-disclosure"}
        class="perf-table-disclosure"
        data-role="allocation-disclosure"
        phx-hook="DisclosureState"
      >
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= gettext("Data as table") %>
      </summary>
      <p class="hint" data-role="allocation-table-purpose">
        <%= gettext("Category, value, actual, target and drift — the sunburst as rows.") %>
      </p>
      <div class="drift-table-actions">
        <button
          type="button"
          data-role="toggle-all-categories"
          class="button-mini"
          phx-click="toggle_all_categories"
          phx-value-item={@item}
        >
          <%= if all_categories_expanded?(@allocation, @expanded) do %>
            <%= gettext("Collapse all") %>
          <% else %>
            <%= gettext("Expand all") %>
          <% end %>
        </button>
        <%!-- The same chip component the transaction history filters
             with: one interaction, one visual. Pressed state is border
             plus aria-pressed, not hue alone (UX-DR7). Issue 1435
             (Sprint 29 L2): one family in a bar of labelled controls,
             its chips wrapping beside „Abweichung ab“, never under
             it. --%>
        <ControlBar.bar
          :if={@allocation.has_plan}
          class="drift-filter"
          fold={:always}
          data-role="drift-filter"
        >
          <:group label={gettext("Deviating by")} label_id={@prefix <> "drift-filter-label"}>
            <span
              class="filter-chips"
              role="group"
              aria-labelledby={@prefix <> "drift-filter-label"}
            >
              <button
                :for={pp <- drift_steps()}
                type="button"
                data-role="drift-chip"
                phx-click="set_drift_threshold"
                phx-value-item={@item}
                phx-value-pp={pp}
                class={["filter-chip", @min_drift_pp == pp && "is-active"]}
                aria-pressed={to_string(@min_drift_pp == pp)}
              >
                <%= "≥ " <> Format.in_points(pp) %>
              </button>
            </span>
          </:group>
        </ControlBar.bar>
      </div>
      <%!-- A filtered table says what it is showing (UX-DR21), so a
           short list is never mistaken for a short plan. --%>
      <p class="drift-filter-summary" data-role="drift-filter-summary">
        <%= if @min_drift_pp do %>
          <%= gettext(
            "Showing %{shown} of %{total} categories, those deviating by at least %{pp}. Cash and unassigned always show.",
            shown: length(threshold_rows(@allocation.categories, @min_drift_pp)),
            total: length(@allocation.categories),
            pp: Format.in_points(@min_drift_pp)
          ) %>
        <% else %>
          <%= gettext("Showing all %{total} categories.",
            total: length(@allocation.categories)
          ) %>
        <% end %>
      </p>

      <div class="data-table-wrapper">
        <%!-- `data-rows`: in a dashboard section under 440 px each
             category is a row (Sprint 41 N3; board
             ux-design-2026-12-13-sprint41/02 A, rule 1): the name and its
             drift on one line (its actual weight without a plan), its
             value, actual and target weights as pairs. --%>
        <table class="drift-table allocation-rows" aria-describedby={@prefix <> "tip-soll-ist"} data-rows>
          <%!-- `data-controls`: a head that holds a control (the drift's
               ⓘ) stays in the row form as a strip of its controls (the
               S41 closing act, group N, finding 1). --%>
          <thead data-controls={@allocation.has_plan}>
            <tr>
              <th><%= gettext("Category") %></th>
              <th class="num"><%= gettext("Value") %></th>
              <th class="num"><%= gettext("Actual") %></th>
              <%= if @allocation.has_plan do %>
                <th class="num"><%= gettext("Target") %></th>
                <th class="num col-subject">
                  <%= gettext("Drift") %>
                  <details class="metric-tooltip">
                    <summary aria-label={gettext("Target/actual drift info")}>ⓘ</summary>
                    <p id={@prefix <> "tip-soll-ist"} role="tooltip">
                      <%= gettext("Target vs. actual: drift is actual weight minus target weight. Positive = overweight (reduce to reach the target), negative = underweight (add to reach it).") %>
                      <%!-- #911 (c), ADR-0040 §2: a plan allocating
                           less than 100 % measures each target
                           against the allocated portion, while the
                           Target column shows the raw target; the ⓘ
                           says so, with one worked figure. --%>
                      <span
                        :if={Map.get(@allocation, :drift_basis) == "allocated_portion"}
                        data-role="drift-basis-tip"
                      >
                        <%= drift_basis_tip(@allocation) %>
                      </span>
                    </p>
                  </details>
                </th>
              <% end %>
            </tr>
          </thead>
          <tbody>
            <%= for row <- visible_category_rows(
                  @allocation.categories,
                  min_drift_decimal(@min_drift_pp),
                  @expanded,
                  @parent_map
                ) do %>
              <tr class={row.depth > 0 && "is-child"} data-role="allocation-category" data-name={row.name}>
                <%!-- The whole name cell toggles the subtree (UAT fix
                     round): the chevron alone is too small a target. --%>
                <td
                  style={"padding-left:#{0.75 + row.depth * 1.25}rem"}
                  class={has_subtree?(row, @parents_with_children) && "is-clickable"}
                  phx-value-item={@item}
                  phx-click={
                    has_subtree?(row, @parents_with_children) &&
                      "toggle_category_positions"
                  }
                  phx-value-category-id={row.category_id}
                >
                  <button
                    :if={has_subtree?(row, @parents_with_children)}
                    type="button"
                    class="positions-toggle"
                    data-role="toggle-positions"
                    phx-click="toggle_category_positions"
                    phx-value-item={@item}
                    phx-value-category-id={row.category_id}
                    aria-expanded={to_string(expanded?(@expanded, row))}
                    aria-label={gettext("Toggle the category's securities")}
                  >
                    <%= if expanded?(@expanded, row), do: "▾", else: "▸" %>
                  </button>
                  <span
                    :if={row.color}
                    class="cat-swatch"
                    style={"background:#{row.color}"}
                    aria-hidden="true"
                  >
                  </span>
                  <%= row.name %>
                  <%!-- A parent without an own weight gets an honest hint
                       (fix round): its children's Σ is stated without
                       the nonsensical "of 0.0%" comparison. --%>
                  <span
                    :if={@allocation.has_plan and row.child_target_sum}
                    class={["hint", "target-consistency", subcategory_mismatch?(row) && "is-target-mismatch"]}
                    data-role="target-consistency-hint"
                  >
                    <%= if no_own_weight?(row) do %>
                      <%= gettext("subcategories Σ") %>
                      <%= Format.percentage(row.child_target_sum) %>
                      <%= gettext("(no own weight)") %>
                    <% else %>
                      <%= gettext("subcategories:") %>
                      <%= Format.percentage(row.child_target_sum) %> <%= gettext("of") %>
                      <%= Format.percentage(row.target_weight) %>
                    <% end %>
                  </span>
                  <%!-- #719 (D3): the category-cell pill is retired —
                       conflict and stale findings render as data notes
                       above the table (UX-DR17). --%>
                </td>
                <td class="num" data-label={gettext("Value")}><%= Format.money(row.market_value) %></td>
                <.actual_cell has_plan={@allocation.has_plan}><%= Format.percentage(row.actual_weight) %></.actual_cell>
                <%= if @allocation.has_plan do %>
                  <%!-- The row says whether it has a target and a
                       drift (ADR-0023, amendment of 2026-12-05): a
                       stored 0 % prints as a target with its drift, a
                       row the plan does not name a dash for each. --%>
                  <td class="num" data-label={gettext("Target")}>
                    <%= if row.has_target do %>
                      <%= Format.percentage(row.target_weight) %>
                    <% else %>
                      <.no_target />
                    <% end %>
                  </td>
                  <td
                    class={[
                      "num",
                      "col-subject",
                      drift_negative_class(row.drift_value)
                    ]}
                    data-lead
                  >
                    <%= if row.drift_value do %>
                      <%= Format.money(row.drift_value) %>
                      <%= @currency %>
                    <% else %>
                      <.no_drift />
                    <% end %>
                  </td>
                <% end %>
              </tr>
              <%!-- Drill-down (ADR-0023): the expanded category's member
                   securities, each with its share of the drift and a
                   display-only rebalancing hint. No order is created,
                   stored, or transmitted. --%>
              <%= if expanded?(@expanded, row) do %>
                <%= for position <- row.positions do %>
                  <tr class="is-position is-muted" data-role="allocation-position">
                    <td style={"padding-left:#{2.0 + row.depth * 1.25}rem"}>
                      <span data-role="position-name"><%= position.security_name %><SecurityNames.twin_id tag={Map.get(position, :twin_id)} /></span>
                      <%!-- ADR-0030 slice 2a: a SOLL-only row (IST 0) is
                           marked with text, never hue alone (UX-DR7);
                           scope-aware inside a view (fix round). --%>
                      <span :if={not position.held} class="not-held-chip" data-role="not-held">
                        <%= not_held_label(@view_id) %>
                      </span>
                      <.position_soll_chips position={position} />
                    </td>
                    <td class="num" data-label={gettext("Value")}><%= Format.money(position.market_value) %></td>
                    <.actual_cell has_plan={@allocation.has_plan}><%= Format.percentage(position.weight) %></.actual_cell>
                    <%= if @allocation.has_plan do %>
                      <%!-- `data-none`: a pair that says nothing, an
                           empty target or a lone dash, is not drawn in
                           the row form (the S41 closing act, group N,
                           finding 5). --%>
                      <td class="num" data-label={gettext("Target")} data-none={is_nil(position.target_weight)}>
                        <%!-- The position's own SOLL (ADR-0030 slice 2a);
                             blank without one, as before. --%>
                        <%= if position.target_weight do %>
                          <%= Format.percentage(position.target_weight) %>
                        <% end %>
                      </td>
                      <td
                        class={[
                          "num",
                          "col-subject",
                          drift_negative_class(position.drift_value)
                        ]}
                        data-lead
                        data-none={is_nil(position.drift_value)}
                      >
                        <%= if position.drift_value do %>
                          <%= Format.money(position.drift_value) %>
                          <%= @currency %>
                          <.rebalance_hint
                            quantity={position.rebalance_quantity}
                            quote_date={position.quote_date}
                          />
                        <% else %>
                          —
                        <% end %>
                      </td>
                    <% end %>
                  </tr>
                <% end %>
              <% end %>
            <% end %>
            <%!-- In the currency classification cash is distributed into
                 currency buckets (issue #407), so the separate Cash row
                 is suppressed. All other classifications keep it. --%>
            <%= unless @allocation.cash.distributed do %>
              <tr id={@prefix <> "allocation-cash"} data-role="allocation-cash">
                <td>
                  <span
                    class="cat-swatch"
                    style={"background:#{cash_color()}"}
                    aria-hidden="true"
                  >
                  </span>
                  <%= gettext("Cash") %>
                </td>
                <td class="num" data-label={gettext("Value")}><%= Format.money(@allocation.cash.market_value) %></td>
                <.actual_cell has_plan={@allocation.has_plan}><%= Format.percentage(@allocation.cash.actual_weight) %></.actual_cell>
                <%= if @allocation.has_plan do %>
                  <td class="num" data-label={gettext("Target")}>
                    <%= if @allocation.cash.has_target do %>
                      <%= Format.percentage(@allocation.cash.target_weight) %>
                    <% else %>
                      <.no_target />
                    <% end %>
                  </td>
                  <td
                    class={[
                      "num",
                      "col-subject",
                      drift_negative_class(@allocation.cash.drift_value)
                    ]}
                    data-lead
                  >
                    <%= if @allocation.cash.drift_value do %>
                      <%= Format.money(@allocation.cash.drift_value) %>
                      <%= @currency %>
                    <% else %>
                      <.no_drift />
                    <% end %>
                  </td>
                <% end %>
              </tr>
            <% end %>
            <%= if @allocation.unassigned do %>
              <%!-- The unassigned bucket expands like a category row (UAT
                   fix round), keyed by the "unassigned" sentinel id. An
                   unassigned position can still carry a (stale) position
                   SOLL (fix round) — that SOLL steers its filed
                   category's Σ, so the row shows it instead of a dash. --%>
              <tr class="is-muted">
                <td
                  class="is-clickable"
                  phx-click="toggle_category_positions"
                  phx-value-item={@item}
                  phx-value-category-id="unassigned"
                >
                  <button
                    type="button"
                    class="positions-toggle"
                    data-role="toggle-positions"
                    phx-click="toggle_category_positions"
                    phx-value-item={@item}
                    phx-value-category-id="unassigned"
                    aria-expanded={to_string(MapSet.member?(@expanded, :unassigned))}
                    aria-label={gettext("Toggle the category's securities")}
                  >
                    <%= if MapSet.member?(@expanded, :unassigned), do: "▾", else: "▸" %>
                  </button>
                  <%= gettext("Unassigned") %>
                </td>
                <td class="num" data-label={gettext("Value")}><%= Format.money(@allocation.unassigned.market_value) %></td>
                <.actual_cell has_plan={@allocation.has_plan}>
                  <%= Format.percentage(@allocation.unassigned.actual_weight) %>
                </.actual_cell>
                <%= if @allocation.has_plan do %>
                  <td class="num" data-label={gettext("Target")} data-none>—</td>
                  <td class="num" data-lead data-none>—</td>
                <% end %>
              </tr>
              <%= if MapSet.member?(@expanded, :unassigned) do %>
                <%= for position <- @allocation.unassigned.positions do %>
                  <tr class="is-position is-muted" data-role="allocation-position">
                    <td style="padding-left:2.0rem">
                      <span data-role="position-name"><%= position.security_name %><SecurityNames.twin_id tag={Map.get(position, :twin_id)} /></span>
                      <.position_soll_chips position={position} />
                    </td>
                    <td class="num" data-label={gettext("Value")}><%= Format.money(position.market_value) %></td>
                    <.actual_cell has_plan={@allocation.has_plan}><%= Format.percentage(position.weight) %></.actual_cell>
                    <%= if @allocation.has_plan do %>
                      <td class="num" data-label={gettext("Target")} data-none={is_nil(position.target_weight)}>
                        <%= if position.target_weight do %>
                          <%= Format.percentage(position.target_weight) %>
                        <% else %>
                          —
                        <% end %>
                      </td>
                      <td
                        class={[
                          "num",
                          "col-subject",
                          drift_negative_class(position.drift_value)
                        ]}
                        data-lead
                        data-none={is_nil(position.drift_value)}
                      >
                        <%= if position.drift_value do %>
                          <%= Format.money(position.drift_value) %>
                          <%= @currency %>
                          <.rebalance_hint
                            quantity={position.rebalance_quantity}
                            quote_date={position.quote_date}
                          />
                        <% else %>
                          —
                        <% end %>
                      </td>
                    <% end %>
                  </tr>
                <% end %>
              <% end %>
            <% end %>
          </tbody>
        </table>
      </div>

      <%= if @allocation.unassigned && Decimal.compare(@allocation.unassigned.actual_weight, 0) == :gt do %>
        <p class="hint" data-role="unassigned-hint">
          <%= gettext("%{pct} of holdings aren't assigned to a category.",
            pct: Format.percentage(@allocation.unassigned.actual_weight)
          ) %>
          <.link navigate={"/classifications/#{@classification_id}"}>
            <%= gettext("Assign them on the Classifications page") %>
          </.link>
        </p>
      <% end %>
      </details>
      <% end %>

      <%!-- The flat rebalancing worklist: one row per position, ranked
           by signed drift by default (overweight first, underweight
           last), re-sortable via the column heads. Cash joins as a row;
           unassigned positions carry no drift (nudging toward
           assignment). --%>
      <%= if @mode == :flat do %>
        <div class="data-table-wrapper">
          <table class="drift-table allocation-rows" data-role="flat-positions" data-rows>
            <%!-- `data-controls`: its sort controls stay in the row form
                 (the S41 closing act, group N, finding 1). --%>
            <thead data-controls>
              <tr>
                <th><%= gettext("Security") %></th>
                <th>
                  <button
                    type="button"
                    class="table-sort"
                    data-role="flat-sort-category"
                    phx-click="sort_flat_positions"
                    phx-value-item={@item}
                    phx-value-key="category"
                  >
                    <%= gettext("Category") %><%= flat_sort_marker(@flat_sort, :category) %>
                  </button>
                </th>
                <th class="num">
                  <button
                    type="button"
                    class="table-sort"
                    data-role="flat-sort-value"
                    phx-click="sort_flat_positions"
                    phx-value-item={@item}
                    phx-value-key="value"
                  >
                    <%= gettext("Value") %><%= flat_sort_marker(@flat_sort, :value) %>
                  </button>
                </th>
                <th class="num"><%= gettext("Actual") %></th>
                <%!-- #911 (pick H4, variant A): the subject is the
                     drift with its hint beneath it — one pinned
                     column, the tree's position-row anatomy. --%>
                <%= if @allocation.has_plan do %>
                  <th class="num col-subject">
                    <button
                      type="button"
                      class="table-sort"
                      data-role="flat-sort-drift"
                      phx-click="sort_flat_positions"
                      phx-value-item={@item}
                      phx-value-key="drift"
                    >
                      <%= gettext("Drift") %><%= flat_sort_marker(@flat_sort, :drift) %>
                    </button>
                  </th>
                <% end %>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={entry <- flat_positions(@allocation, @flat_sort)}
                class={entry.cash? && "is-muted"}
                data-role={if entry.cash?, do: "flat-cash", else: "flat-position"}
              >
                <td>
                  <span data-role="position-name"><%= entry.security_name %><SecurityNames.twin_id tag={Map.get(entry, :twin_id)} /></span>
                  <%!-- ADR-0030 slice 2a: SOLL-only rows are marked with
                       text, never hue alone (UX-DR7); scope-aware inside
                       a view (fix round). --%>
                  <span :if={not entry.held} class="not-held-chip" data-role="not-held">
                    <%= not_held_label(@view_id) %>
                  </span>
                  <.position_soll_chips position={entry} />
                </td>
                <td class="flat-category" data-label="" data-none={entry.cash?}>
                  <%!-- #875: cash is never "unassigned" — it has its own
                       target and its own drift; its cell is empty like any
                       cell without a value. --%>
                  <%= cond do %>
                    <% entry.cash? -> %>
                      —
                    <% entry.category_name -> %>
                      <span class="cat-label">
                        <span
                          :if={entry.category_color}
                          class="cat-swatch"
                          style={"background:#{entry.category_color}"}
                          aria-hidden="true"
                        ></span><span><%= entry.category_name %></span>
                      </span>
                    <% true -> %>
                      <span class="hint"><%= gettext("Unassigned") %></span>
                  <% end %>
                </td>
                <td class="num" data-label={gettext("Value")}>
                  <%= Format.money(entry.market_value) %>
                  <AppShell.quote_stale :if={stale_flat_entry?(entry)} date={entry.price_date} />
                </td>
                <.actual_cell has_plan={@allocation.has_plan}><%= Format.percentage(entry.weight) %></.actual_cell>
                <%= if @allocation.has_plan do %>
                  <td
                    class={[
                      "num",
                      "col-subject",
                      drift_negative_class(entry.drift_value)
                    ]}
                    data-lead
                    data-none={is_nil(entry.drift_value) and is_nil(rebalance_hint_parts(entry.rebalance_quantity))}
                  >
                    <%= if entry.drift_value do %>
                      <%= Format.money(entry.drift_value) %>
                      <%= @currency %>
                    <% else %>
                      —
                    <% end %>
                    <.rebalance_hint
                      quantity={entry.rebalance_quantity}
                      quote_date={Map.get(entry, :quote_date)}
                    />
                  </td>
                <% end %>
              </tr>
            </tbody>
          </table>
        </div>
      <% end %>
    <% else %>
      <%!-- #1366: a database without any classification has no
           allocation to wait for: it says so instead of a skeleton
           that never fills. --%>
      <p :if={is_nil(@classification_id)} class="empty-state" data-role="allocation-no-tree">
        <%= gettext("No classification yet.") %>
        <.link navigate="/classifications"><%= gettext("Create one on the Classifications page") %></.link>
      </p>
      <%!-- #723: allocation is a sub-second figure — the block
           skeleton (UX-DR20) carries the wait without the cue. --%>
      <div
        :if={@classification_id}
        class="section-skeleton section-skeleton--allocation"
        data-role="allocation-skeleton"
        aria-busy="true"
      >
      </div>
    <% end %>
    """
  end

  # -- the widget ---------------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")
  attr(:state, :map, required: true, doc: "the widget's controls (`initial_state/0`)")
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Allokation“: the section in its frame."
  def widget(assigns) do
    assigns =
      assign(assigns,
        id: "dashboard-allocation" <> assigns.item.uid,
        prefix: "dashboard-allocation" <> assigns.item.uid <> "-"
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("allocation")}
      class="widget--single-form"
      scope_label={@scope_label}
    >
      <:info>
        <%= gettext(
          "The allocation read of the first portfolio in the tree picked, GET /api/v1/portfolios/:id/allocation with classification_id and view: each category's value and actual weight, its target and the drift against it (actual − target; for a plan below 100% the category targets fill what the cash target leaves, and drift_target_weight names the target compared). The hints beside a drift are arithmetic at the valuation's price, never an order."
        ) %>
      </:info>
      <:switch :if={match?(%{state: :ok, classification_id: id} when not is_nil(id), @card)}>
        <div class="widget-allocation-switch">
          <.controls
            prefix={@prefix}
            item={@item.uid}
            mode={@state.mode}
            classifications={@card.classifications}
            classification_id={@card.classification_id}
          />
        </div>
      </:switch>
      <:shared>
        <div :if={is_nil(@card)} class="section-skeleton section-skeleton--allocation" aria-busy="true" data-role="allocation-skeleton"></div>
        <p :if={@card in [:error, %{state: :no_portfolio}]} class="hint" data-role="allocation-failed">
          <%= gettext("Couldn't load the allocation.") %>
        </p>
        <.body
          :if={match?(%{state: :ok}, @card)}
          prefix={@prefix}
          item={@item.uid}
          allocation={@card.allocation}
          mode={@state.mode}
          classification_id={@card.classification_id}
          selected_segment={@state.selected_segment}
          expanded={@state.expanded}
          parent_map={@card.parent_map}
          parents_with_children={@card.parents_with_children}
          min_drift_pp={@state.min_drift_pp}
          flat_sort={@state.flat_sort}
          currency={@card.allocation && @card.allocation.base_currency}
          view_id={@card.view_id}
          view_name={@card.view_name}
          portfolio_name={@card.portfolio_name}
        />
      </:shared>
    </Widget.frame>
    """
  end

  # -- helpers ------------------------------------------------------------------------

  # The rows a threshold keeps, for the summary line's count. Same predicate
  # as the table itself, so the number can never disagree with the rows.
  defp threshold_rows(categories, pp),
    do: Enum.filter(categories, &Allocation.drift_at_least?(&1, min_drift_decimal(pp)))

  # The chips speak percentage points because that is how a plan is read
  # ("5 pp off target"); the predicate — and the API's `min_drift=` — speak the
  # weight fraction the drift itself is in. One conversion, here.
  #
  # Which drift: `drift_weight`, the one the Drift column and the dashboard's
  # attention list use. Under ADR-0040 that is measured against the plan
  # renormalised to the allocated portion (the part beside the cash target,
  # amendment of 2026-12-05), so on a plan summing to 83 % the pp
  # a chip filters by is NOT what subtracting the table's raw Target column
  # from its Actual column gives. Deliberate: one number across chips, column,
  # dashboard and API beats a chip that agrees with the columns and with
  # nothing else.
  defp min_drift_decimal(nil), do: nil

  defp min_drift_decimal(pp) when is_binary(pp),
    do: Decimal.div(Decimal.new(pp), 100)

  # The category rows the drift table renders. Without a threshold that is the
  # tree as expanded; with one it is the flat set of rows meeting it, using the
  # SAME predicate as the API's `min_drift=` filter so the two surfaces cannot
  # select different categories. A filtered row is shown regardless of its
  # ancestors' expansion — its parent may well be under the threshold and gone.
  defp visible_category_rows(categories, nil, expanded, parent_map),
    do: Enum.filter(categories, &branch_expanded?(&1.parent_id, expanded, parent_map))

  defp visible_category_rows(categories, %Decimal{} = min_drift, _expanded, _parent_map),
    do: Enum.filter(categories, &Allocation.drift_at_least?(&1, min_drift))

  # #1155 (board 08, N14 = A): a twin's identifier on each position of the
  # tree, the unassigned bucket and so the flat positions, decided over every
  # position of the allocation (the collision key over the whole payload).
  defp with_twin_ids(allocation) do
    unassigned =
      case Map.get(allocation, :unassigned) do
        %{positions: positions} -> positions
        _none -> []
      end

    ids =
      allocation.categories
      |> Enum.flat_map(& &1.positions)
      |> Kernel.++(unassigned)
      |> SecurityNames.put_catalog_twin_ids(& &1.security_name)
      |> Map.new(&{&1.security_id, &1.twin_id})

    put = fn positions ->
      Enum.map(positions, &Map.put(&1, :twin_id, Map.get(ids, &1.security_id)))
    end

    allocation =
      Map.update!(
        allocation,
        :categories,
        &Enum.map(&1, fn row -> Map.update!(row, :positions, put) end)
      )

    case Map.get(allocation, :unassigned) do
      %{positions: _} = bucket -> %{allocation | unassigned: Map.update!(bucket, :positions, put)}
      _none -> allocation
    end
  end

  # A row is visible when every ancestor on its parent chain is expanded -
  # collapsing a category folds away its whole subtree (owner request).
  defp branch_expanded?(nil, _expanded, _parents), do: true

  defp branch_expanded?(category_id, expanded, parents) do
    MapSet.member?(expanded, category_id) and
      branch_expanded?(Map.get(parents, category_id), expanded, parents)
  end

  # A chevron makes sense when the row has direct children to reveal:
  # subcategory rows and/or its own positions.
  defp has_subtree?(row, parents_with_children) do
    MapSet.member?(parents_with_children, row.category_id) or row.positions != []
  end

  # Resolves every category's display colour once: an explicitly chosen colour
  # wins, everything else cycles through the palette in tree order. Downstream
  # consumers (sunburst, legend, drift table) can then rely on `color` being
  # set.
  defp with_display_colors(allocation),
    do: %{allocation | categories: CategoryColors.resolve(allocation.categories)}

  # A drift prints through `Format.money`, so its loss tone is decided at two
  # places (#1149): a drift that reads "0,00" is not an underweight.
  defp drift_negative_class(value),
    do: if(Format.displayed_sign(value, 2) == :negative, do: "is-negative")

  # Concentric rings of annular-sector paths: the innermost ring is the
  # top-level categories, each further ring breaks one level down, the
  # outermost ring shows the individual positions (Portfolio Performance's
  # sunburst). Like PP the slices carry no in-chart text. Each slice exposes
  # data-label/data-value/data-percent that the SunburstTooltip JS hook reads
  # to show an instant custom tooltip on hover (the native <title> stays as a
  # no-JS fallback). Slices are also tappable — `select_segment` echoes the
  # slice below the chart, which is the mobile substitute for hover.
  defp allocation_sunburst(assigns) do
    ~H"""
    <svg
      id={@prefix <> "allocation-sunburst"}
      class="donut sunburst"
      viewBox="0 0 140 140"
      role="img"
      aria-label={gettext("Allocation")}
      phx-hook="SunburstTooltip"
    >
      <%!-- The click payload says `amount`, not `value`: LiveView's client
           overwrites a `phx-value-value` with the element's own DOM value, so
           the name is unusable on anything that has one. Kept uniform here
           even though an SVG path has no `value`, so the rule stays absolute
           and its meta-test needs no exception. --%>
      <%= for {segment, seg_index} <- Enum.with_index(@segments) do %>
        <path
          d={segment.path}
          fill={segment.color}
          class="sunburst-seg"
          style={"--seg-delay: #{seg_reveal_delay(seg_index, length(@segments))}ms"}
          data-label={segment.name}
          data-percent={segment.percent}
          data-value={text(segment.value)}
          data-short={text(segment.short)}
          data-target={segment.target}
          phx-click="select_segment"
          phx-value-item={@item}
          phx-value-name={segment.name}
          phx-value-percent={segment.percent}
          phx-value-amount={text(segment.short)}
          phx-value-target={segment.target}
          phx-value-color={segment.color}
        >
          <title><%= segment.name %> · <%= segment.percent %></title>
        </path>
      <% end %>
      <%!-- Sprint 38 K3 (board 02 ②, „Der Ring · 45 % mit Kante“; the
           chart language's rule 2): each piece a wash of its colour, its
           outer edge in the full colour, drawn over every wash so no
           neighbour covers it; a click passes through to the piece. --%>
      <path
        :for={segment <- @segments}
        d={segment.edge}
        fill="none"
        stroke={segment.color}
        class="sunburst-seg__edge"
      />
    </svg>
    """
  end

  # A figure written into an attribute for a hook: its text, which in the
  # privacy mode is the constant placeholder text, never the bar's markup
  # (Sprint 26 P1).
  defp text(nil), do: nil
  defp text(value), do: to_string(value)

  # The centre of the sunburst (issue 793, DESIGN.md → Sunburst centre): the
  # touched segment — name, value, actual against target — or, untouched,
  # the reference value the shares are of. A polite live region of real
  # text, so a tap reads out on a touch device where there is no hover; the
  # SunburstTooltip hook paints the hovered slice into it and restores the
  # server's text from the data attributes on leave.
  attr(:centre, :map, required: true)

  defp sunburst_centre(assigns) do
    ~H"""
    <div
      class="sunburst-centre"
      data-role="sunburst-centre"
      aria-live="polite"
      data-label={@centre.label}
      data-value={text(@centre.value)}
      data-sub={@centre.sub}
      data-currency={@centre.currency}
      data-target-word={gettext("target")}
    >
      <span class="sunburst-centre__label"><%= @centre.label %></span>
      <strong class="sunburst-centre__value"><%= PrivacyMode.html(@centre.value) %></strong>
      <span class="sunburst-centre__sub"><%= @centre.sub %></span>
    </div>
    """
  end

  defp sunburst_centre(nil, allocation) do
    %{
      label: gettext("Allocated"),
      value: "#{Format.short_money(allocation.total_value)} #{allocation.base_currency}",
      sub: Format.percentage(Decimal.new(1)),
      currency: allocation.base_currency
    }
  end

  defp sunburst_centre(segment, allocation) do
    target =
      case segment.target do
        "" -> ""
        target -> " · #{gettext("target")} #{target}"
      end

    %{
      label: segment.name,
      value: "#{segment.value} #{allocation.base_currency}",
      sub: "#{segment.percent}#{target}",
      currency: allocation.base_currency
    }
  end

  # The view the section reads, named on its basis line: its name, or
  # „Alles“ for Everything.
  defp view_name(nil), do: gettext("Everything")
  defp view_name(name) when is_binary(name), do: name

  # Progressive fill (owner pick F1, DESIGN.md → Motion): reveals spread
  # across 1.2s, so with each 0.3s fade the whole build lands at ~1.5s.
  # Opacity only — geometry is final from the first frame.
  defp seg_reveal_delay(_index, count) when count <= 1, do: 0
  defp seg_reveal_delay(index, count), do: div(index * 1200, count)

  defp flip_dir(:desc), do: :asc
  defp flip_dir(:asc), do: :desc

  defp initial_dir(:category), do: :asc
  defp initial_dir(_key), do: :desc

  defp expanded?(expanded_categories, row) do
    MapSet.member?(expanded_categories, row.category_id)
  end

  # Every id the toggle-all button can open: all categories plus the
  # unassigned bucket's sentinel when it exists.
  defp all_expandable_ids(nil), do: MapSet.new()

  defp all_expandable_ids(allocation) do
    ids = MapSet.new(allocation.categories, & &1.category_id)
    if allocation.unassigned, do: MapSet.put(ids, :unassigned), else: ids
  end

  # "Everything expanded" drives the toggle label: only true when there is
  # something to expand and none of it is still collapsed.
  defp all_categories_expanded?(allocation, expanded) do
    all = all_expandable_ids(allocation)
    MapSet.size(all) > 0 and MapSet.subset?(all, expanded)
  end

  # Display-only rebalancing hint (ADR-0023): positive drift = sell, negative
  # = buy, at the valuation's implied unit price. Indicative only — rounded at
  # display (ADR-0016), no fee/tax modelling, never turned into an order.
  # The flat worklist rows: every category's positions (each security is
  # directly assigned to exactly one category per tree, so each appears once),
  # unassigned positions without drift, and the cash row unless cash is
  # distributed into currency buckets. A position in a category without a
  # target carries no drift and no hint off the read itself (ADR-0023,
  # amendment of 2026-12-05), and one with a target of its own keeps both
  # (ADR-0030 slice 2a): the list blanks nothing.
  defp flat_positions(allocation, sort) do
    from_categories =
      Enum.flat_map(allocation.categories, fn row ->
        Enum.map(
          row.positions,
          &Map.merge(&1, %{category_name: row.name, category_color: row.color, cash?: false})
        )
      end)

    unassigned =
      case allocation.unassigned do
        nil ->
          []

        %{positions: entries} ->
          Enum.map(
            entries,
            &Map.merge(&1, %{category_name: nil, category_color: nil, cash?: false})
          )
      end

    sort_flat(from_categories ++ unassigned ++ flat_cash_entry(allocation), sort)
  end

  # A held entry valued at a stale close is marked beside its value (issue
  # 789) under the one threshold the data-quality finding uses; a retired
  # holding's stopped feed is expected. Trade-priced entries are the
  # finding's own note, not this marker.
  defp stale_flat_entry?(entry) do
    Map.get(entry, :price_source) == :quote and not Map.get(entry, :retired, false) and
      DataQuality.stale_quote?(Map.get(entry, :price_date), Portfolixir.Clock.today())
  end

  defp flat_cash_entry(%{cash: %{distributed: true}}), do: []

  # The cash row's drift is the read's: nil without a stored cash target,
  # the actual weight minus it otherwise, a stored 0 included.
  defp flat_cash_entry(%{cash: cash}) do
    [
      %{
        security_id: :cash,
        security_name: gettext("Cash"),
        quantity: nil,
        market_value: cash.market_value,
        weight: cash.actual_weight,
        drift_value: cash.drift_value,
        rebalance_quantity: nil,
        category_name: nil,
        category_color: nil,
        cash?: true,
        held: true,
        stale: false,
        quote_date: nil
      }
    ]
  end

  # Rows without a sortable value (nil drift, no category) sink to the end
  # regardless of direction — the worklist ranks what is actionable.
  defp sort_flat(rows, {key, dir}) do
    {sortable, unsortable} = Enum.split_with(rows, &flat_sort_value(&1, key))
    Enum.sort_by(sortable, &flat_sort_value(&1, key), flat_sorter(key, dir)) ++ unsortable
  end

  # Signed drift (UAT fix round): most-overweight first, most-underweight
  # last — absolute ranking interleaved buys and sells.
  defp flat_sort_value(row, :drift), do: row.drift_value
  defp flat_sort_value(row, :value), do: row.market_value
  defp flat_sort_value(row, :weight), do: row.weight

  defp flat_sort_value(row, :category),
    do: row.category_name && String.downcase(row.category_name)

  # Numeric keys sort as Decimals; the category label is a plain string.
  defp flat_sorter(:category, dir), do: dir
  defp flat_sorter(_key, dir), do: {dir, Decimal}

  defp flat_sort_marker({key, :desc}, key), do: " ↓"
  defp flat_sort_marker({key, :asc}, key), do: " ↑"
  defp flat_sort_marker(_sort, _key), do: ""

  # #911 (c): the ⓘ sentence for a plan that allocates less than 100 %
  # (ADR-0040 §2). The worked figure is the first top-level category the plan
  # steers and the target its drift was measured against, the read's own
  # `drift_target_weight` (ADR-0040, amendment of 2026-12-05, point 6): the
  # screen takes no division of its own. Where the plan carries a cash
  # target the sentence says that the categories fill what it leaves and
  # that the cash target is compared as entered (points 4 and 5); without a
  # steered category it names the portion alone.
  defp drift_basis_tip(allocation) do
    sum = allocation.top_level_target_sum

    example =
      Enum.find(allocation.categories, fn row ->
        row.depth == 0 and scaled_target?(row)
      end)

    case {example, scaled_beside_cash(allocation)} do
      {%{} = example, %Decimal{} = cash} ->
        gettext(
          "The plan allocates %{sum}, %{cash} of it as the cash target: each category and position target is scaled up to fill what the cash target leaves before the comparison, so %{target} counts as %{scaled}. The cash target is compared as entered. The unallocated rest does not show as drift.",
          sum: Format.percentage(sum),
          cash: Format.percentage(cash),
          target: Format.percentage(example.target_weight),
          scaled: Format.percentage(example.drift_target_weight)
        )

      {%{} = example, nil} ->
        gettext(
          "The plan allocates %{sum}: each target is scaled up to that portion before the comparison, so %{target} counts as %{scaled}. The unallocated rest does not show as drift.",
          sum: Format.percentage(sum),
          target: Format.percentage(example.target_weight),
          scaled: Format.percentage(example.drift_target_weight)
        )

      {nil, _cash} ->
        gettext(
          "The plan allocates %{sum}: each target is scaled up to that portion before the comparison. The unallocated rest does not show as drift.",
          sum: Format.percentage(sum)
        )
    end
  end

  # A row whose target was scaled for the comparison, as the read says it:
  # it names a `drift_target_weight` other than its `target_weight`. A row
  # without a target names none, and a stored 0 % scales to itself.
  defp scaled_target?(%{drift_target_weight: %Decimal{} = scaled, target_weight: target}),
    do: not Decimal.equal?(scaled, target)

  defp scaled_target?(_row), do: false

  # The cash target the category targets are scaled beside: stored, above
  # 0, and a row of its own (on the currency tree cash sits inside the
  # categories and its target is no part of the sum, #407).
  defp scaled_beside_cash(%{cash: %{drift_target_weight: %Decimal{} = cash} = row}) do
    if not Map.get(row, :distributed, false) and Decimal.gt?(cash, 0), do: cash
  end

  defp scaled_beside_cash(_allocation), do: nil

  # Display-only rebalancing hint (ADR-0023), rendered in aligned parts —
  # verb | ≈ | right-aligned quantity | unit — so the columns line up
  # vertically across rows (UAT fix round). An unheld row's hint is priced at
  # a stored quote, so it states that quote's date as its basis (fix round
  # F7/UX-DR11); held rows price at the live valuation and carry no date.
  defp rebalance_hint(assigns) do
    assigns =
      assigns
      |> assign(:parts, rebalance_hint_parts(assigns.quantity))
      |> assign_new(:quote_date, fn -> nil end)

    ~H"""
    <span
      :if={@parts}
      class="rebalance-hint"
      data-role="rebalance-hint"
      title={@quote_date && gettext("at quote from %{date}", date: Format.date(@quote_date))}
    >
      <span class="rebalance-verb"><%= @parts.verb %></span>
      <span class="rebalance-approx">≈</span>
      <span class="rebalance-qty"><%= @parts.quantity %></span>
      <span class="rebalance-unit"><%= gettext("units") %></span>
    </span>
    """
  end

  # Row-level position-SOLL markers (fix round): the stale chip names the row
  # whose SOLL row went stale (UAT — the category badge alone made the reader
  # hunt), the no-quote chip explains a missing unit hint on a SOLL-only row.
  # Text chips, never hue alone (UX-DR7).
  defp position_soll_chips(assigns) do
    ~H"""
    <span
      :if={Map.get(@position, :stale, false)}
      class="stale-chip"
      data-role="stale-target"
      title={
        gettext(
          "This position target is stale: the security was moved or unassigned. It keeps counting under the category it was filed under until re-filed on the Classifications page."
        )
      }
    >
      <%= gettext("stale target") %>
    </span>
    <span
      :if={no_quote?(@position)}
      class="no-quote-chip"
      data-role="no-quote"
      title={gettext("no quote — add a price to get a unit hint")}
    >
      <%= gettext("no quote") %>
    </span>
    <span
      :if={negative_quantity?(@position)}
      class="negative-holding-chip"
      data-role="negative-holding"
      title={
        gettext(
          "The derived holding quantity is negative — likely an unmodeled corporate action from an imported history. Repair the security's transaction history."
        )
      }
    >
      <%= gettext("negative quantity") %>
    </span>
    """
  end

  # Import debris marker (#570): a derived quantity below zero is impossible
  # for a real holding and must not blend into the allocation.
  defp negative_quantity?(%{quantity: %Decimal{} = quantity}),
    do: Decimal.compare(quantity, 0) == :lt

  defp negative_quantity?(_position), do: false

  # Scope-aware not-held chip (fix round): inside a named view "not held"
  # only means "not held in this view"; the plain label is reserved for the
  # Gesamt scope, where it really means not held at all.
  defp not_held_label(nil), do: gettext("not held")
  defp not_held_label(_view_id), do: gettext("not held in this view")

  # A SOLL-only row whose hint cell would stay blank because no quote exists
  # at all (fix round, UAT): quote_date nil distinguishes "no stored quote"
  # from "quote present but unconvertible" (no FX path — no chip, the missing
  # rate is a data-quality concern the FX surfaces own).
  defp no_quote?(position) do
    not position.held and is_nil(position.rebalance_quantity) and
      is_nil(Map.get(position, :quote_date))
  end

  # A parent whose target is its children's sum (`target_source: :children`,
  # ADR-0040's amendment of 2026-12-05) has no weight of its own to compare
  # that sum with, and neither has a parent without a target: the hint states
  # the children's Σ alone. A parent with a stored 0 % has a weight of its
  # own, and the hint compares with it.
  defp no_own_weight?(row),
    do: Map.get(row, :target_source) == :children or not row.has_target

  # The subcategory-Σ hint only flags a mismatch when the parent actually
  # carries an own weight to compare against (fix round): with no own
  # weight the hint states the children's Σ, and there is nothing to miss.
  defp subcategory_mismatch?(row) do
    row.has_target and target_mismatch?(row.child_target_sum, row.target_weight)
  end

  # A missing figure prints as a dash a screen reader does not read, with
  # the reason beside it for the reader who cannot see the column
  # (ADR-0023, amendment of 2026-12-05, "Consequences": a dash where the row
  # has no drift).
  defp no_target(assigns) do
    ~H"""
    <span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No target") %></span>
    """
  end

  defp no_drift(assigns) do
    ~H"""
    <span aria-hidden="true">—</span><span class="visually-hidden"><%= gettext("No drift: the plan sets no target") %></span>
    """
  end

  attr(:has_plan, :boolean, required: true)
  slot(:inner_block, required: true)

  # A row's actual weight: a pair beside the drift that leads it, or the
  # row's leading figure where no plan sets a drift (Sprint 41 N3).
  defp actual_cell(assigns) do
    ~H"""
    <td :if={@has_plan} class="num" data-label={gettext("Actual")}><%= render_slot(@inner_block) %></td>
    <td :if={not @has_plan} class="num" data-lead><%= render_slot(@inner_block) %></td>
    """
  end

  # The compact text label of the category's position-target badge (UX-DR7:
  # words, never hue alone). Both conditions can hold at once.
  # #719 (D3): the note helpers that replaced the category-cell pill. The
  # "Σ-Konflikt" label died with it — the notes state the consequence in a
  # sentence and name the categories.
  defp conflicted_categories(allocation),
    do: for(row <- allocation.categories, row.conflict, do: row.name)

  defp stale_categories(allocation),
    do: for(row <- allocation.categories, row.has_stale, do: row.name)

  @doc "What a plan's top-level targets sum to where it is more than the whole, else nil."
  @spec plan_overshoot(map()) :: Decimal.t() | nil
  def plan_overshoot(%{has_plan: true, top_level_target_sum: %Decimal{} = sum}) do
    if Decimal.gt?(sum, 1), do: sum
  end

  def plan_overshoot(_allocation), do: nil

  defp rebalance_hint_parts(nil), do: nil

  # A hint that rounds to nothing is no hint (#875): "Sell ≈ 0.00 units" asks
  # for an action that is nothing. The drift stays, and the API keeps the
  # unrounded quantity — the suppression is display only.
  defp rebalance_hint_parts(%Decimal{} = quantity) do
    shown = quantity |> Decimal.abs() |> Decimal.round(2)

    cond do
      Decimal.eq?(shown, 0) -> nil
      Decimal.gt?(quantity, 0) -> %{verb: gettext("Sell"), quantity: Format.decimal(shown, 2)}
      true -> %{verb: gettext("Buy"), quantity: Format.decimal(shown, 2)}
    end
  end

  # -- sunburst geometry -------------------------------------------------------

  # The hole is the centre's reading room (issue 793): wide enough for a
  # value at 16 px, so the rings start at 42 % of the outer radius.
  @sunburst_inner 28
  @sunburst_outer 66

  # One annular-sector path per node, ring radii derived from the actual tree
  # depth (categories per level, individual positions outermost) so any tree
  # fits the viewBox. Zero-size slices (a category kept only for its target)
  # render nothing.
  defp sunburst_segments(allocation) do
    nodes = sunburst_nodes(allocation)
    max_depth = nodes |> Enum.map(& &1.depth) |> Enum.max(fn -> 0 end)
    ring_width = (@sunburst_outer - @sunburst_inner) / (max_depth + 1)

    nodes
    |> Enum.reject(&(&1.fraction_end - &1.fraction_start < 0.0005))
    |> Enum.map(&sector_segment(&1, ring_width))
  end

  # Lays out each category's arc within its parent's start offset, recursing the
  # kept tree so children sit under their parent; the unassigned remainder is a
  # top-level grey node. A category's directly-held securities sit in the
  # trailing part of its span (children occupy the leading part), all on one
  # outermost ring. Offsets are kept as a fraction of the full turn so each
  # ring scales them to its own circumference.
  defp sunburst_nodes(allocation) do
    by_parent = Enum.group_by(allocation.categories, & &1.parent_id)
    roots = layout_level(Map.get(by_parent, nil, []), 0.0, 0, true)
    category_nodes = roots ++ layout_children(roots, by_parent)
    unassigned_node = unassigned_node(allocation.unassigned, roots)
    cash_node = cash_node(allocation.cash, roots ++ unassigned_node)

    max_depth = category_nodes |> Enum.map(& &1.depth) |> Enum.max(fn -> 0 end)
    security_depth = max_depth + 1

    securities =
      security_nodes(category_nodes, security_depth) ++
        unassigned_security_nodes(allocation.unassigned, unassigned_node, security_depth)

    category_nodes ++ unassigned_node ++ cash_node ++ securities
  end

  # The cash segment: a top-level slice in its own neutral colour for the cash
  # that counts toward the basis (issue #335), placed after the categories and
  # the unassigned remainder. Rendered only when there is counting cash and the
  # cash has not already been distributed into currency buckets (issue #407).
  defp cash_node(%{market_value: value, actual_weight: weight, distributed: false}, preceding) do
    fraction = Decimal.to_float(weight)
    last_end = preceding |> Enum.map(& &1.fraction_end) |> Enum.max(fn -> 0.0 end)

    if fraction > 0.0 do
      [
        %{
          name: gettext("Cash"),
          color: @cash_color,
          percent: Format.percentage(weight),
          value: Format.money(value),
          short: Format.short_money(value),
          depth: 0,
          positions: [],
          fraction_start: last_end,
          fraction_end: last_end + fraction
        }
      ]
    else
      []
    end
  end

  # Cash distributed into currency buckets — no separate sunburst node (issue #407).
  defp cash_node(%{distributed: true}, _preceding), do: []

  defp cash_node(_cash, _preceding), do: []

  defp unassigned_node(nil, _roots), do: []

  # A pot whose value is not positive (import debris, #570 review fix) has no
  # drawable angular span: skip the slice — and with it the outer ring and
  # legend entry — instead of laying its healthy members' arcs over the span
  # the Cash slice occupies.
  defp unassigned_node(%{market_value: value}, _roots)
       when not is_struct(value, Decimal),
       do: []

  defp unassigned_node(%{market_value: value} = unassigned, roots) do
    if Decimal.compare(value, 0) == :gt do
      positive_unassigned_node(unassigned, roots)
    else
      []
    end
  end

  defp positive_unassigned_node(%{actual_weight: weight, market_value: value}, roots) do
    fraction = Decimal.to_float(weight)
    last_root_end = roots |> Enum.map(& &1.fraction_end) |> Enum.max(fn -> 0.0 end)

    [
      %{
        name: gettext("Unassigned"),
        color: @unassigned_color,
        percent: Format.percentage(weight),
        value: Format.money(value),
        short: Format.short_money(value),
        depth: 0,
        positions: [],
        fraction_start: last_root_end,
        fraction_end: last_root_end + fraction
      }
    ]
  end

  # A category whose value is not positive takes no span of the turn (the
  # unassigned pot's rule, #570 review fix), and neither does anything it
  # holds: a negative span would set the next category's arc back over the
  # one before, and the healthy members' arcs would cover it.
  defp layout_level(rows, start_fraction, depth, parent_drawn?) do
    {nodes, _} =
      Enum.map_reduce(rows, start_fraction, fn row, offset ->
        drawn? = parent_drawn? and drawable?(row)
        fraction = if drawn?, do: Decimal.to_float(row.actual_weight), else: 0.0

        node = %{
          name: row.name,
          color: row.color || @fallback_color,
          percent: Format.percentage(row.actual_weight),
          value: Format.money(row.market_value),
          short: Format.short_money(row.market_value),
          # No target, no figure: a row's target weight is 0 and never
          # nil without one, so the row's own answer decides (ADR-0023,
          # amendment of 2026-12-05, point 4). A nil renders no attribute.
          target: if(row.has_target, do: Format.percentage(row.target_weight)),
          depth: depth,
          category_id: row.category_id,
          positions: if(drawn?, do: row.positions, else: []),
          drawn?: drawn?,
          fraction_start: offset,
          fraction_end: offset + fraction
        }

        {node, offset + fraction}
      end)

    nodes
  end

  # Both have to be positive: under a total below zero a negative value has a
  # positive weight.
  defp drawable?(row),
    do: Decimal.gt?(row.market_value, 0) and Decimal.gt?(row.actual_weight, 0)

  defp layout_children(parent_nodes, by_parent) do
    Enum.flat_map(parent_nodes, fn parent ->
      children_rows = Map.get(by_parent, parent.category_id, [])

      child_nodes =
        layout_level(children_rows, parent.fraction_start, parent.depth + 1, parent.drawn?)

      child_nodes ++ layout_children(child_nodes, by_parent)
    end)
  end

  # The PP-style outermost ring: each category's direct positions, placed in
  # the trailing remainder of the category's span (its children occupy the
  # leading part), in the category's colour; the gap between two pieces and
  # each piece's own edge keep them apart (Sprint 38 K3: one wash, where a
  # cycling opacity shaded them before).
  defp security_nodes(category_nodes, depth) do
    Enum.flat_map(category_nodes, fn node ->
      own_fraction = node.positions |> Enum.map(&Decimal.to_float(&1.weight)) |> Enum.sum()
      layout_positions(node.positions, node.fraction_end - own_fraction, node.color, depth)
    end)
  end

  defp unassigned_security_nodes(nil, _nodes, _depth), do: []

  # No slice was drawn for the pot (non-positive value, #570 review fix):
  # no outer ring either.
  defp unassigned_security_nodes(_unassigned, [], _depth), do: []

  defp unassigned_security_nodes(%{positions: positions}, [node], depth) do
    layout_positions(positions, node.fraction_start, @unassigned_color, depth)
  end

  defp layout_positions(positions, start_fraction, color, depth) do
    {nodes, _} =
      Enum.map_reduce(positions, start_fraction, fn position, offset ->
        fraction = Decimal.to_float(position.weight)

        node = %{
          name: position.security_name || "?",
          color: color,
          percent: Format.percentage(position.weight),
          value: Format.money(position.market_value),
          short: Format.short_money(position.market_value),
          depth: depth,
          fraction_start: offset,
          fraction_end: offset + fraction
        }

        {node, offset + fraction}
      end)

    nodes
  end

  # Radial padding between rings, so the slices read as separated bands.
  @ring_gap 0.6

  defp sector_segment(node, ring_width) do
    r_in = @sunburst_inner + node.depth * ring_width + @ring_gap
    r_out = @sunburst_inner + (node.depth + 1) * ring_width - @ring_gap

    %{
      name: node.name,
      color: node.color,
      percent: node.percent,
      value: node.value,
      short: node.short,
      target: Map.get(node, :target),
      path: sector_path(r_in, r_out, node.fraction_start, node.fraction_end),
      edge: edge_path(r_out, node.fraction_start, node.fraction_end)
    }
  end

  # A piece's outer edge (Sprint 38 K3, rule 2): its outer arc, just inside
  # the piece and clear of the gap's stroke at either end, so the edges of
  # two neighbours never touch.
  @edge_inset 0.4
  @edge_gap 0.25

  defp edge_path(r_out, f0, f1) do
    radius = r_out - @edge_inset
    trim = @edge_gap / (2 * :math.pi() * radius)
    {f0, f1} = if f1 - f0 > 3 * trim, do: {f0 + trim, f1 - trim}, else: {f0, f1}
    f1 = min(f1, f0 + 0.9985)
    large = if f1 - f0 > 0.5, do: 1, else: 0
    {x0, y0} = polar(radius, f0)
    {x1, y1} = polar(radius, f1)

    "M #{x0} #{y0} A #{r2(radius)} #{r2(radius)} 0 #{large} 1 #{x1} #{y1}"
  end

  # Annular sector: outer arc forward, line inward, inner arc back. A slice of
  # (almost) the full turn keeps a visible notch so the arc endpoints stay
  # distinct after rounding — equal endpoints make SVG drop the arc entirely.
  defp sector_path(r_in, r_out, f0, f1) do
    f1 = min(f1, f0 + 0.9985)
    large = if f1 - f0 > 0.5, do: 1, else: 0
    {x0o, y0o} = polar(r_out, f0)
    {x1o, y1o} = polar(r_out, f1)
    {x0i, y0i} = polar(r_in, f0)
    {x1i, y1i} = polar(r_in, f1)

    "M #{x0o} #{y0o} " <>
      "A #{r2(r_out)} #{r2(r_out)} 0 #{large} 1 #{x1o} #{y1o} " <>
      "L #{x1i} #{y1i} " <>
      "A #{r2(r_in)} #{r2(r_in)} 0 #{large} 0 #{x0i} #{y0i} Z"
  end

  # Fraction of the full turn (0 = twelve o'clock, clockwise) to a point.
  defp polar(radius, fraction) do
    theta = fraction * 2 * :math.pi() - :math.pi() / 2
    {r2(70 + radius * :math.cos(theta)), r2(70 + radius * :math.sin(theta))}
  end

  defp r2(value), do: Float.round(value * 1.0, 2)

  attr(:id, :string, required: true)
  attr(:entries, :list, required: true)
  attr(:total, :any, required: true)
  attr(:currency, :string, required: true)

  # What the ring is made of, the largest first, and the whole at its foot
  # (Sprint 46 W4; the redesign of 2027-01-01, board 01 ③). Nothing where the
  # ring draws nothing: a share of a total that is not above zero says nothing.
  defp legend(assigns) do
    ~H"""
    <div :if={Enum.any?(@entries, & &1.drawn?)} class="allocation-legend" data-role="allocation-legend">
    <Figures.entries
      id={@id}
      label={gettext("Allocation by category")}
      name_label={gettext("Category")}
      table_from={0}
      entries={@entries}
      entry_id={& &1.id}
      name={& &1.name}
      sum={%{id: "total", name: gettext("Total"), weight: Decimal.new(1), value: @total, color: nil}}
    >
      <:mark :let={entry}>
        <span
          :if={entry.color}
          class={["entries__swatch", not entry.drawn? && "is-undrawn"]}
          style={"background:#{entry.color}"}
          aria-hidden="true"
        >
        </span>
      </:mark>
      <:column :let={entry} label="%" role="allocation-share">
        <%= Format.percent(entry.weight) %>
      </:column>
      <:column :let={entry} label={@currency} lead role="allocation-amount">
        <Figures.whole_amount value={entry.value} />
      </:column>
    </Figures.entries>
    </div>
    """
  end

  # The top level, which the ring's inner circle draws: the categories, what no
  # category names and the cash that is in no category's row (issue #407), by
  # value. One below zero, an oversold holding's, has no piece but stands here,
  # so the column adds up to the total.
  defp legend_entries(allocation) do
    categories =
      for row <- allocation.categories, row.depth == 0 do
        legend_entry(row.category_id, row.name, row.color || @fallback_color, row)
      end

    Enum.sort_by(
      Enum.reject(categories ++ rest_entries(allocation), &Decimal.equal?(&1.value, 0)),
      & &1.value,
      {:desc, Decimal}
    )
  end

  defp rest_entries(allocation) do
    unassigned =
      case allocation.unassigned do
        %{market_value: %Decimal{}} = pot ->
          [legend_entry("unassigned", gettext("Unassigned"), @unassigned_color, pot)]

        _none ->
          []
      end

    case allocation.cash do
      %{distributed: false} = cash ->
        unassigned ++ [legend_entry("cash", gettext("Cash"), @cash_color, cash)]

      _in_the_rows ->
        unassigned
    end
  end

  defp legend_entry(id, name, color, %{market_value: value, actual_weight: weight} = row) do
    %{id: id, name: name, color: color, value: value, weight: weight, drawn?: drawable?(row)}
  end

  # Advisory target-consistency check: the children sum vs. the parent target,
  # or the top-level sum vs. 100% (`1`). Exact `Decimal.equal?/2` comparison —
  # a free-form weight is only flagged when it does not match to the stored
  # precision. Display-only; it never blocks saving targets.
  defp target_mismatch?(sum, %Decimal{} = expected) do
    not Decimal.equal?(sum, expected)
  end

  defp target_mismatch?(sum, expected) when is_integer(expected) do
    not Decimal.equal?(sum, Decimal.new(expected))
  end

  # The neutral cash colour, exposed for the template's cash row swatch.
  defp cash_color, do: @cash_color

  # Deep-link into the classifications SOLL editor with the view + classification
  # pre-selected (ADR-0020): the no-plan hint sends the maintainer straight to
  # the right `(view, classification)` plan rather than editing blind. `nil` =
  # the portfolio-wide Gesamt plan ("total"). The view rides along as the view
  # switcher's own `?view=`: since #1091 (pick J10 A) the classification
  # screen's one scope is the active view, and its editor edits that view's
  # plan.
  defp plan_editor_path(classification_id, view_id) do
    "/classifications/#{classification_id}?view=#{view_param(view_id)}"
  end

  defp view_param(nil), do: "total"
  defp view_param(id) when is_integer(id), do: Integer.to_string(id)

  # The basis line names the tree the way the picker above it does: a
  # built-in tree's stored name is English by design (#729), so it localizes
  # at render time rather than reaching the screen as data.
  defp allocation_tree_name(allocation) do
    ClassificationName.display(%{
      key: Map.get(allocation, :classification_key),
      name: allocation.classification_name
    })
  end

  # The colour lands in a style attribute, so only a literal hex colour from
  # our own render is accepted — anything else falls back to neutral grey.
  defp safe_color(value) when is_binary(value) do
    if value =~ ~r/^#[0-9a-fA-F]{6}$/, do: value, else: @fallback_color
  end

  defp safe_color(_value), do: @fallback_color
end
