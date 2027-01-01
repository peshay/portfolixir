defmodule PortfolixirWeb.Dashboard.Widgets.PerformanceSection do
  @moduledoc """
  The section widget „Performance“: the kind `performance` at the size
  „Zeile“ (I57; Sprint 32 W1; ADR-0062's amendment of 2026-11-25, point 3;
  planning board `ux-design-2026-11-25-sprint32/02` ①). Wealth's section
  „Performance“ of the tab „Bestände“ — the % or value series, the level,
  the benchmark picker, the period's badge, the chart and „Daten als
  Tabelle“ — drawn by the code Wealth draws it with: `series_toggle/1`,
  `benchmark_picker/1`, `badge/1` and `chart/1` moved here from
  `PortfolixirWeb.PortfolioLive`, which renders them, as it does
  `benchmark_card/1`, the comparison beside its key figures. The contribution
  table under Wealth's chart is its own widget, „Beitrag je Position“.

  **Its state.** On Wealth the series, the level and the filter ride the
  address, as before. On a dashboard the section opens with the series and
  the level its item keeps (`PortfolixirWeb.Dashboard.KeptView`; ADR-0062's
  amendment of 2026-12-31, point 3). What its switches then show is the page's state for
  each widget (`DashboardLive`'s assigns, by the item's id suffix), and a
  switch alone stores nothing: a look at the return for a moment does not
  change what the dashboard opens with. Where the two differ, „Ansicht
  merken“ beside the switches stores both. The benchmark
  selection is the operator's one selection, remembered by
  `PortfolixirWeb.BenchmarkScope` in the session and a cookie: the picker
  is the same GET form, sent to the dashboard's own address, so Wealth and
  every dashboard compare against the same benchmarks. Its period is the
  top bar's (or the widget's pin), Wealth's custom range an own period
  (`saved:<id>`).

  **One form in every width class** (ADR-0062's amendment of 2026-12-13,
  point 1; Sprint 41 N3): on a phone the section draws what it draws at
  the desk, its benchmark picker and its benchmarks' lines included, and
  „Daten als Tabelle“ is rows under a tile of 440 px.

  **Its figures** are the performance family's for the widget's scope and
  period, as `GET /api/v1/performance` answers them
  (`Portfolixir.Portfolios.Performance`, summarised from the view's walk),
  the comparisons `GET /api/v1/performance/benchmark` answers
  (`Portfolixir.Portfolios.Performance.Benchmark.compare/3`), and at a
  level the bands `GET /api/v1/performance/bands` answers
  (`Portfolixir.Portfolios.Performance.Bands.for_view/2`), in the first
  portfolio's base currency, as Wealth reads them.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.BenchmarkSecurity
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias Portfolixir.Portfolios.Performance.Benchmark
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.BenchmarkChoices
  alias PortfolixirWeb.BenchmarkScope
  alias PortfolixirWeb.Components.SecurityChart
  alias PortfolixirWeb.Dashboard.KeptView
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Allocation
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures
  alias PortfolixirWeb.Dashboard.Widgets.Line
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.Portfolio.StackedChart
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.StoredText

  @chart_max_points 400

  # No filter, the read's own classification, by size, the window's axis.
  @no_choice %{tree: nil, category: nil, sort: "size", axis: "window"}

  @doc "The levels a dashboard's „Performance“ Zeile offers: Gesamt, Kategorien, Wertpapiere."
  @spec levels() :: [String.t()]
  def levels, do: offered("level")

  @doc "The series it offers: „% (TTWROR)“ and the value."
  @spec modes() :: [String.t()]
  def modes, do: offered("mode")

  # The registry's closed lists, which the layout checks a stored view by.
  defp offered(setting), do: Map.fetch!(Widgets.settings("performance", "row"), setting)

  @doc "The id of a section's button for `level`, `uid` its item's id suffix."
  @spec level_id(String.t(), String.t()) :: String.t()
  def level_id(uid, level), do: "dashboard-performance-level-#{level}#{uid}"

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read, in the page's background task, for the scope
  `view_id` (`nil`: Everything) over the dashboard period `period`, at
  `level` in the series `mode`, against the benchmark selectors
  `selectors`, with the switches `stack` (`request/2`):
  `%{performance, benchmarks, comparisons, merged, bands, colors, zero_axis,
  trees, tree}` (`bands` nil at „Gesamt“ without a filter, `:error` where its
  read refuses; `merged` what `surviving/1` says of a choice a merge took
  away; `zero_axis` the stack's axis, which „ab 0“ takes), `{:gone, stack}`
  with the switches left where the filter's category or the classification was
  deleted, or `:error`.
  """
  @spec read({integer() | nil, String.t(), String.t(), String.t()}, [String.t()], stack()) ::
          map() | {:gone, stack()} | :error
  def read({view_id, period, level, mode}, selectors, stack \\ @no_choice) do
    base_currency = base_currency()
    view_id = existing(view_id)

    with {:ok, term} <- term(period),
         %{} = analysis <- Performance.view_analysis(view_id, base_currency: base_currency),
         {:ok, performance} <- Performance.summarise(analysis, term),
         {:ok, bands} <- bands(view_id, term, base_currency, level, mode, stack) do
      {selectors, merged} = surviving(selectors)
      benchmarks = resolve_benchmarks(selectors)
      trees = Classifications.list_classifications()

      %{
        performance: performance,
        benchmarks: benchmarks,
        merged: merged,
        comparisons:
          for(
            benchmark <- benchmarks,
            {:ok, comparison} <- [Benchmark.compare(analysis, term, benchmark)],
            do: comparison
          ),
        bands: bands,
        colors: if(is_map(bands), do: band_colors(bands, view_id), else: %{}),
        zero_axis: zero_axis(view_id, term, base_currency, stack),
        trees: trees,
        tree: shown_tree(bands, stack, trees)
      }
    else
      {:gone, _stack} = gone -> gone
      _refused -> :error
    end
  end

  # The classification the stack is drawn by: the filter's or the chosen one,
  # else the one the read takes by itself.
  defp shown_tree(%{classification: %{id: id}}, _stack, _trees), do: id
  defp shown_tree(_bands, %{tree: id}, _trees) when is_integer(id), do: id

  defp shown_tree(_bands, _stack, trees), do: default_tree(trees)

  defp default_tree(trees) do
    case Classifications.default_classification(trees) do
      %{id: id} -> id
      nil -> nil
    end
  end

  # „ab 0“ (I43) draws the line on the axis of the stack at „Kategorien“ for
  # the same window, its floor below 0 included, so the two charts of one
  # window read the same. Without an answer the line spans its own values.
  defp zero_axis(view_id, term, base_currency, %{axis: "zero"}) do
    case Bands.for_view(view_id, period: term, base_currency: base_currency, level: :category) do
      {:ok, result} -> StackedChart.value_axis(result)
      _refused -> nil
    end
  end

  defp zero_axis(_view_id, _term, _base_currency, _stack), do: nil

  @doc """
  The last known series of the scope `view_id` over the dashboard period
  `period` where a booking has superseded it (ADR-0032 §6), answered from the
  memo, without a walk: `%{performance, basis}`, `basis` the words that say
  what it holds, without which it is never drawn. Nil where nothing was
  computed before, or nothing since.
  """
  @spec superseded({integer() | nil, String.t()}) :: map() | nil
  def superseded({view_id, period}) do
    with {:ok, term} <- term(period),
         %{daily: [_ | _]} = analysis <-
           Performance.previous_view_analysis(existing(view_id), base_currency: base_currency()),
         {:ok, performance} <- Performance.summarise(analysis, term) do
      %{performance: performance, basis: series_basis(analysis)}
    else
      _none -> nil
    end
  end

  # "Bookings" is the honest unit: the memo's version says whether the data
  # changed, this what was included.
  defp series_basis(%{basis: basis, today: today}) do
    ngettext(
      "One booking through %{last}, computed %{at}, as of %{date}",
      "%{count} bookings through %{last}, computed %{at}, as of %{date}",
      basis.booking_count,
      last: Format.date(basis.last_booking_date),
      at: Format.utc_instant(basis.computed_at),
      date: Format.date(today)
    )
  end

  defp base_currency do
    case Portfolios.first_portfolio() do
      %{base_currency_code: code} -> code
      nil -> "EUR"
    end
  end

  defp existing(view_id), do: view_id && Buckets.get_view(view_id) && view_id

  defp term(period) do
    with {:ok, params} <- Widgets.source_params("performance", period, Clock.today()),
         do: PeriodParam.resolve(params)
  end

  defp bands(_view_id, _term, _base, "total", _mode, %{category: nil}), do: {:ok, nil}

  defp bands(view_id, term, base_currency, level, mode, stack) do
    opts =
      [
        period: term,
        base_currency: base_currency,
        level: band_level(level),
        scale: if(mode == "ttwror", do: :ttwror, else: :value),
        sort: if(stack.sort == "change", do: :change, else: :size)
      ] ++ filter_opts(stack)

    case Bands.for_view(view_id, opts) do
      {:ok, result} ->
        {:ok, result}

      {:error, reason} when reason in [:category_not_found, :category_outside_classification] ->
        {:gone, %{stack | category: nil}}

      {:error, :classification_not_found} ->
        {:gone, %{stack | category: nil, tree: nil}}

      _refused ->
        {:ok, :error}
    end
  end

  defp band_level("total"), do: :total
  defp band_level("security"), do: :security
  defp band_level(_level), do: :category

  # A category names its own classification; the unassigned rest is the rest of
  # the one chosen.
  defp filter_opts(%{category: category}) when is_integer(category), do: [category_id: category]

  defp filter_opts(%{category: category, tree: tree}) do
    if(category, do: [category_id: category], else: []) ++
      if(tree, do: [classification_id: tree], else: [])
  end

  # -- the switches of the chart -------------------------------------------------

  @typedoc """
  What a section's switches ask of its chart beside the series and the level:
  the filter's `category` (an id, `:unclassified` or nil), the `tree` chosen
  (nil: the read's own), the order `sort` and the value line's `axis`.
  """
  @type stack :: %{
          tree: integer() | nil,
          category: integer() | :unclassified | nil,
          sort: String.t(),
          axis: String.t()
        }

  @typedoc """
  The same as a page holds it, unstored: the filter as its `trail`, the path
  through the classification, each `{filter, name}`, the last the one shown.
  """
  @type choice :: %{
          tree: integer() | nil,
          trail: [{integer() | :unclassified, String.t()}],
          sort: String.t(),
          axis: String.t()
        }

  @doc "The choice a section opens with: no filter, by size, the axis on its window."
  @spec first_choice() :: choice()
  def first_choice, do: %{tree: nil, trail: [], sort: "size", axis: "window"}

  @doc """
  What the switches `choice` ask of a read at the view `state`, without what
  that view has no use for, so a switch that changes nothing reads nothing.
  """
  @spec request(choice(), map()) :: stack()
  def request(choice, %{level: level, mode: mode}) do
    category = shown_filter(choice)
    total? = level == "total"

    %{
      tree: if(total? and is_nil(category), do: nil, else: choice.tree),
      category: category,
      sort: if(total?, do: "size", else: choice.sort),
      axis: if(total? and mode == "value" and is_nil(category), do: choice.axis, else: "window")
    }
  end

  @doc """
  `choice` after the press `params` of a section whose answer is `card`: an
  order, an axis, a classification of the list (which drops the filter, a
  category of the last one), a step of the path, or a band of the stack shown.
  Anything else, and a press that changes nothing, leaves it.
  """
  @spec choose(choice(), map(), map() | nil) :: choice()
  def choose(choice, %{"sort" => sort}, _card) when sort in ~w(size change),
    do: %{choice | sort: sort}

  def choose(choice, %{"axis" => axis}, _card) when axis in ~w(window zero),
    do: %{choice | axis: axis}

  def choose(choice, %{"tree" => raw}, %{trees: trees}) do
    with {:ok, id} <- LiveParam.fetch_id(raw),
         true <- Enum.any?(trees, &(&1.id == id)),
         do: %{choice | tree: id, trail: []},
         else: (_none -> choice)
  end

  def choose(choice, %{"filter" => ""}, _card), do: %{choice | trail: []}

  def choose(%{trail: trail} = choice, %{"filter" => raw}, card) when is_binary(raw) do
    {before, rest} = Enum.split_while(trail, fn {filter, _name} -> to_string(filter) != raw end)

    case {rest, pressed(card, raw)} do
      {[step | _below], _band} -> %{choice | trail: before ++ [step]}
      {[], nil} -> choice
      {[], step} -> %{choice | trail: trail ++ [step]}
    end
  end

  def choose(choice, _params, _card), do: choice

  # The filter a band of the stack shown is, with the name it is drawn under.
  defp pressed(%{bands: %{bands: bands} = result}, raw) do
    filters = StackedChart.filters(result)

    Enum.find_value(bands, fn band ->
      filter = filters[band.key]
      if filter && to_string(filter) == raw, do: {filter, StackedChart.band_name(band)}
    end)
  end

  defp pressed(_card, _raw), do: nil

  @doc "`choice` without what a read found gone, which answered with the switches `left`."
  @spec without_gone(choice(), stack()) :: choice()
  def without_gone(choice, left), do: %{choice | trail: [], tree: left.tree}

  @doc "The filter `choice` shows, or nil."
  @spec shown_filter(choice()) :: integer() | :unclassified | nil
  def shown_filter(%{trail: []}), do: nil
  def shown_filter(%{trail: trail}), do: trail |> List.last() |> elem(0)

  @doc "The id of the path's last step in a section, which takes the focus after a filter."
  @spec place_id(String.t()) :: String.t()
  def place_id(uid), do: "stack-crumbs-current-section" <> uid

  # The path: the whole stack, then the filter's steps; none at „Gesamt“
  # without a filter.
  defp crumbs(%{trail: []}, "total"), do: []

  defp crumbs(%{trail: trail}, _level),
    do: [
      {gettext("All categories"), ""} | Enum.map(trail, fn {filter, name} -> {name, filter} end)
    ]

  # -- Wealth's section, moved ---------------------------------------------------

  attr(:mode, :string, required: true)
  attr(:value_label, :string, required: true)
  attr(:item, :string, default: nil, doc: "a dashboard widget's id suffix; nil on Wealth")

  @doc """
  The series toggle (issue 669; the app's one segmented control): % (TTWROR)
  or the value. Wealth answers `set_chart_mode` by its address, a
  dashboard by the widget named in `phx-value-item`.
  """
  def series_toggle(assigns) do
    ~H"""
    <div
      class="segmented-control"
      data-role="chart-series"
      role="group"
      aria-label={gettext("Chart series")}
    >
      <button
        type="button"
        class={["segmented-control__option", @mode == "ttwror" && "is-active"]}
        phx-click="set_chart_mode"
        phx-value-item={@item}
        phx-value-mode="ttwror"
        aria-pressed={to_string(@mode == "ttwror")}
      >
        <%= gettext("% (TTWROR)") %>
      </button>
      <button
        type="button"
        class={["segmented-control__option", @mode == "value" && "is-active"]}
        phx-click="set_chart_mode"
        phx-value-item={@item}
        phx-value-mode="value"
        aria-pressed={to_string(@mode == "value")}
      >
        <%= @value_label %>
      </button>
    </div>
    """
  end

  attr(:benchmarks, :list, required: true)
  attr(:groups, :list, required: true)
  attr(:action, :string, required: true, doc: "the page the GET form is sent to")
  attr(:id, :string, default: "benchmark-picker")

  attr(:kept, :list,
    default: [],
    doc: "the page address's other pairs, `{name, value}`, sent again as hidden inputs"
  )

  @doc """
  The benchmark picker (ADR-0046 §4): a plain GET form the BenchmarkScope
  plug remembers in the session and a cookie, sent to the page it stands
  on.
  """
  def benchmark_picker(assigns) do
    # Wealth's ids as before; a dashboard picker's under its own id.
    wealth? = assigns.id == "benchmark-picker"

    assigns =
      assign(assigns,
        group_id: if(wealth?, do: "benchmark-group-", else: assigns.id <> "-group-"),
        rate_id: if(wealth?, do: "benchmark-rate", else: assigns.id <> "-rate")
      )

    ~H"""
    <details
      id={@id}
      class="period-disclosure"
      data-role="benchmark-picker"
      phx-hook="DisclosureState"
    >
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= gettext("Benchmark…") %>
        <span
          :if={@benchmarks != []}
          class="benchmark-picker__active"
          data-role="benchmark-active"
        >
          <span
            :for={{benchmark, index} <- Enum.with_index(@benchmarks, 1)}
            class="benchmark-chip"
            data-role="benchmark-chip"
          >
            <span
              class={["chart-legend__swatch", "chart-benchmark-#{index}"]}
              aria-hidden="true"
            >
            </span>
            <%= benchmark_name(benchmark) %>
          </span>
        </span>
      </summary>
      <form
        method="get"
        action={@action}
        class="period-disclosure__body benchmark-form"
        data-role="benchmark-form"
      >
        <%!-- The empty entry marks an explicit choice, so a form
             submitted with nothing ticked clears the selection. --%>
        <input type="hidden" name="benchmark[]" value="" />
        <%!-- The closing act of Sprint 41 (group F, finding 1): the
             address's other pairs (the full size, the period, the
             scope), so „Anwenden“ reloads the page the operator is on. --%>
        <input
          :for={{name, value} <- @kept}
          type="hidden"
          name={name}
          value={value}
          data-role="benchmark-kept"
        />
        <%!-- The closing act (#1416): the chosen securities in the
             address's order, so „Anwenden“ keeps it for the boxes
             still ticked (`PortfolixirWeb.BenchmarkScope`). --%>
        <input
          type="hidden"
          name="benchmark_order"
          value={benchmark_order(@benchmarks)}
        />
        <%!-- #1416 (B2; board 02, Q1 A): two labelled groups,
             „Benchmarks“ then „Im Bestand“, each label in one
             column and its options from one edge; „Weitere“
             only while the address chose a security neither
             offers (`PortfolixirWeb.BenchmarkChoices`). --%>
        <div :if={@groups != []} class="bm-groups" data-role="benchmark-groups">
          <%= for group <- @groups do %>
            <span class="bm-groups__label" id={"#{@group_id}#{group.key}"}>
              <%= group.label %>
            </span>
            <span
              class="bm-groups__options"
              role="group"
              aria-labelledby={"#{@group_id}#{group.key}"}
              data-group={group.key}
            >
              <label :for={option <- group.securities} class="benchmark-form__option">
                <input
                  type="checkbox"
                  name="benchmark[]"
                  value={"security:#{option.id}"}
                  checked={benchmark_selected?(@benchmarks, option)}
                />
                <%= BenchmarkChoices.label(group, option) %>
              </label>
            </span>
          <% end %>
        </div>
        <span :if={@groups == []} class="hint" data-role="benchmark-none">
          <%= gettext("No benchmark securities yet — mark one on the Securities page.") %>
        </span>
        <label class="benchmark-form__rate" for={@rate_id}>
          <%= gettext("Fixed rate % p.a.") %>
        </label>
        <input
          type="number"
          id={@rate_id}
          name="benchmark_rate"
          step="0.01"
          min="-99.99"
          max="1000"
          value={active_rate_percent(@benchmarks)}
        />
        <button type="submit"><%= gettext("Apply") %></button>
        <span class="hint">
          <%= gettext("Up to two benchmarks — the first two ticked apply.") %>
        </span>
      </form>
    </details>
    """
  end

  attr(:performance, :map, required: true)
  attr(:period_label, :string, required: true)

  attr(:of, :string,
    default: nil,
    doc: "the view its figures are of, named where the chart under it draws a part"
  )

  @doc "The period's badge: the TTWROR beside the result in money."
  def badge(assigns) do
    ~H"""
    <p
      class={["perf-badge", perf_sign_class(@performance.ttwror)]}
      data-role="period-badge"
    >
      <span :if={@of} class="perf-badge-of"><%= of_view(@of) %>:</span>
      <strong><%= signed_percent(@performance.ttwror) %>%</strong>
      <span class="perf-badge-sep">·</span>
      <%!-- The money figure's sign is its own: a deposit before a
           fall gives a positive TTWROR and a money loss, and the
           loss must read red, as the contribution table's sum of
           the same figure does (DESIGN.md → Colors). --%>
      <span
        class={money_sign_class(result(@performance))}
        data-role="period-badge-money"
      ><%= signed_money(result(@performance)) %> <%= @performance.base_currency %></span>
      <span class="perf-badge-period">(<%= @period_label %>)</span>
    </p>
    """
  end

  attr(:comparisons, :list, required: true, doc: "`Benchmark.compare/3`'s, one per benchmark")

  attr(:computing, :boolean,
    required: true,
    doc: "whether the walk they are read from still runs"
  )

  attr(:period_label, :string, required: true)
  attr(:view_id, :integer, default: nil, doc: "the page's view; nil: across all portfolios")

  attr(:unrated, :boolean,
    default: false,
    doc: "whether the period has value without an exchange rate, `KeyFigures.unrated_value?/1`"
  )

  attr(:id_suffix, :string, default: "", doc: "appended to the card's ids, a dashboard item's")

  attr(:of, :string,
    default: nil,
    doc: "the view it compares, named where the chart over it draws a part"
  )

  @doc """
  The benchmark card under a dashboard's chart and beside Wealth's key
  figures (ADR-0046 §4): one row for
  each comparison, the savings plan's delta as the figure with the
  bought-once and the money-weighted pair beside it, and the costs line
  under them. The definition lives in the ⓘ (UX-DR11); the covered window is
  a basis line.
  """
  def benchmark_card(assigns) do
    ~H"""
    <article
      id={"kpi-benchmark" <> @id_suffix}
      class="stat stat--wide"
      role="group"
      aria-describedby={"tip-benchmark" <> @id_suffix}
    >
      <span><%= gettext("Benchmark comparison") %> (<%= @period_label %>)<%= if @of do %> · <%= of_view(@of) %><% end %></span>
      <ul :if={@comparisons != []} class="benchmark-rows" data-role="benchmark-rows">
        <li
          :for={{comparison, index} <- Enum.with_index(@comparisons, 1)}
          class="benchmark-row"
          data-role="benchmark-row"
        >
          <span class="benchmark-row__name">
            <span
              class={["chart-legend__swatch", "chart-benchmark-#{index}"]}
              aria-hidden="true"
            >
            </span>
            <%= comparison_name(comparison.benchmark) %>
          </span>
          <strong
            :if={comparison.savings_plan.end_value_delta}
            class={money_sign_class(comparison.savings_plan.end_value_delta)}
            data-role="benchmark-delta"
          >
            <span class="benchmark-row__figure-label"><%= gettext("savings plan") %>:</span>
            <%= signed_money(comparison.savings_plan.end_value_delta) %> <%= comparison.base_currency %>
          </strong>
          <strong :if={is_nil(comparison.savings_plan.end_value_delta)} data-role="benchmark-delta">
            <span class="benchmark-row__figure-label"><%= gettext("savings plan") %>:</span> —
          </strong>
          <span class="benchmark-row__detail">
            <span data-role="benchmark-bought-once">
              <%= gettext("bought once") %>: <%= return_pair(
                comparison.bought_once.portfolio_ttwror,
                comparison.bought_once.benchmark_return
              ) %>
            </span>
            <span class="perf-badge-sep">·</span>
            <span data-role="benchmark-irr"><%= money_weighted_pair(comparison) %></span>
          </span>
          <span
            :if={comparison.excluded_flows != []}
            class="benchmark-row__coverage hint"
            data-role="benchmark-coverage"
          >
            <%= coverage_note(comparison) %>
          </span>
        </li>
      </ul>
      <%!-- ADR-0046, amended 2026-11-04 (I17; board 02, A): the fees and
           taxes the real portfolio booked in the comparison's window
           and scope, once under the rows (the payload's costs_paid is
           the same for every benchmark of one request). Beside the
           gap, never subtracted from it, and no residual named. --%>
      <p :if={@comparisons != []} class="benchmark-costs" data-role="benchmark-costs">
        <%= costs_paid_line(hd(@comparisons)) %><%= costs_excluded_clause(
          hd(@comparisons).costs_paid.excluded
        ) %>
      </p>
      <strong
        :if={@comparisons == [] and @computing}
        class="value-slot-pending"
        aria-busy="true"
        data-waits="performance"
      >
        <span class="value-skeleton" aria-hidden="true"></span>
        <span class="recomputing-cue"><span class="spinner"></span> <%= gettext("computing") %></span>
      </strong>
      <strong :if={@comparisons == [] and not @computing}>—</strong>
      <details class="metric-tooltip">
        <summary aria-label={gettext("Benchmark comparison info")}>ⓘ</summary>
        <p id={"tip-benchmark" <> @id_suffix} role="tooltip">
          <%= gettext(
            "Savings plan: the period's opening value and every deposit or withdrawal invested into the benchmark on the same days at that day's price, without fees or taxes; the figure is the actual end value minus that. Bought once: the period's TTWROR against the benchmark held from the period's start, or from its first close where that is later. Pairs read portfolio vs benchmark; flows before the benchmark's first priced day enter through the opening value."
          ) %>
          <span class="benchmark-costs__info"><%= costs_paid_info(@view_id) %></span>
          <span
            :if={Enum.any?(@comparisons, &mwr_without_money?(&1, :benchmark_mwr_reason))}
            class="benchmark-costs__info"
          ><%= KeyFigures.days_without_money_rule() %></span>
          <span :if={@unrated} class="benchmark-costs__info"><%= KeyFigures.unrated_value_rule() %></span>
          <%!-- S40 V2 (ADR-0046's amendment of 2026-12-12, point 5):
               a late benchmark is bought once on its first close. --%>
          <span
            :for={line <- late_benchmark_lines(@comparisons)}
            class="benchmark-costs__info"
            data-role="benchmark-late-basis"
          ><%= line %></span>
        </p>
      </details>
    </article>
    """
  end

  # "portfolio vs benchmark", each a signed percent or a dash.
  defp return_pair(portfolio, benchmark) do
    gettext("%{portfolio} vs %{benchmark}",
      portfolio: percent_or_dash(portfolio),
      benchmark: percent_or_dash(benchmark)
    )
  end

  defp percent_or_dash(%Decimal{} = value), do: signed_percent(value) <> "%"
  defp percent_or_dash(_nil), do: "—"

  # The costs line (ADR-0046, amended 2026-11-04; board 02, A): the payload's
  # two sums as the money formatter writes them, each figure in its own span.
  # The space before each figure is a no-break space, in every language, so
  # a narrow line never ends on „Steuern“ with its figure below (closing
  # act, B2).
  defp costs_paid_line(%{costs_paid: costs, base_currency: currency}) do
    gettext("Paid in the period: fees %{fees} · taxes %{taxes}; the benchmark pays none.",
      fees: StoredText.slot(:fees),
      taxes: StoredText.slot(:taxes)
    )
    |> String.replace(~r/ (?=\x{0})/u, "\u00a0")
    |> StoredText.isolate(
      fees: costs_figure(costs.fees, currency),
      taxes: costs_figure(costs.taxes, currency)
    )
  end

  # A cost with no stored rate on its booking day is in neither sum and
  # named on the line by count and currency (the amendment's point 2), as
  # the payload's costs_paid.excluded names it.
  defp costs_excluded_clause(%{count: 0}), do: ""

  defp costs_excluded_clause(%{count: count, currencies: currencies}) do
    {:safe,
     [
       " ",
       ~s(<span class="benchmark-costs__excluded" data-role="benchmark-costs-excluded">),
       Phoenix.HTML.safe_to_string(
         Phoenix.HTML.html_escape(
           ngettext(
             "%{count} cost in %{currencies} has no stored rate on its booking day and is not included.",
             "%{count} costs in %{currencies} have no stored rate on their booking days and are not included.",
             count,
             currencies: Enum.join(currencies, ", ")
           )
         )
       ),
       "</span>"
     ]}
  end

  # The ⓘ's sentence names what was summed for the page's scope: the total
  # spans every portfolio; a view counts a cost where its cash account
  # counts (the amendment's point 3), so only a view speaks of "this view".
  defp costs_paid_info(nil) do
    gettext(
      "Paid in the period: the fees and taxes booked in the same period across all portfolios, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."
    )
  end

  defp costs_paid_info(_view_id) do
    gettext(
      "Paid in the period: the fees and taxes paid in the same period from the cash accounts in this view, converted at their booking day's rate; refunds reduce the taxes. Not included is the return the money paid would otherwise have earned."
    )
  end

  defp costs_figure(amount, currency) do
    {:safe,
     [
       ~s(<span class="benchmark-costs__fig">),
       Phoenix.HTML.safe_to_string(PrivacyMode.html("#{Format.money(amount)} #{currency}")),
       "</span>"
     ]}
  end

  # The covered window as a basis line (UX-DR13) when it is narrower than the
  # period: the benchmark's first close, which the comparison starts from, and
  # how many flows until then enter through its opening value instead of on
  # their own day — or, when the benchmark has no priced day at all, that
  # nothing is covered. The window begins on the day after that close; the line
  # names the close alone, as the table and the ⓘ do (#1609).
  defp coverage_note(%{window: %{start_date: nil}, excluded_flows: excluded}) do
    ngettext(
      "no covered window — %{count} flow before the benchmark's first priced day",
      "no covered window — %{count} flows before the benchmark's first priced day",
      length(excluded)
    )
  end

  defp coverage_note(%{window: %{rebase_day: first_close}, excluded_flows: excluded}) do
    ngettext(
      "from its first close on %{date}: %{count} flow until then enters through the opening value",
      "from its first close on %{date}: %{count} flows until then enter through the opening value",
      length(excluded),
      date: Format.date(first_close)
    )
  end

  # The money-weighted pair, labelled and chosen like the sibling card's
  # figure (ADR-0034 §2): the non-annualized period MWR for a window shorter
  # than a year, the annualized IRR otherwise — over the comparison's own
  # window, which can be narrower than the period. A portfolio with days
  # without money has no MWR, nor has the plan beside it, and the row says so
  # in place of two dashes (#1670).
  defp money_weighted_pair(%{savings_plan: plan} = comparison) do
    cond do
      mwr_without_money?(comparison, :portfolio_mwr_reason) ->
        gettext("MWR") <> ": " <> KeyFigures.days_without_money()

      KeyFigures.short_window?(comparison.window) ->
        gettext("MWR") <> ": " <> return_pair(plan.portfolio_mwr, plan.benchmark_mwr)

      true ->
        gettext("IRR") <> ": " <> return_pair(plan.portfolio_irr, plan.benchmark_irr)
    end
  end

  # Whether the side whose reason `field` names has none for days without
  # money. The plan's side always has it where the portfolio's does, and can
  # have it alone, so the ⓘ asks the plan's.
  defp mwr_without_money?(%{window: window, savings_plan: plan}, field) do
    window
    |> Map.put(:mwr_reason, Map.fetch!(plan, field))
    |> KeyFigures.days_without_money?()
  end

  # The privacy mode's 100 % of the value series, as the shared chart takes
  # it: the window's first value, or, when that is not above zero (a buy
  # booked before its money), the first value that is. `{date, value,
  # first?}`, or `:none` when no day's value is above zero and the axis
  # carries no label (the S6 lens of the Sprint 28 closing act; the stacked
  # chart's index, #1433).
  defp value_base(series) do
    series
    |> Enum.with_index()
    |> Enum.find_value(:none, fn {point, i} ->
      if Decimal.gt?(point.value, 0), do: {point.date, point.value, i == 0}
    end)
  end

  # Board 02 (Sprint 26 P2): the line under the value series says what its
  # percent axis is a percent of, and that it is no return.
  defp privacy_value_basis({_date, _value, true}),
    do:
      gettext(
        "In privacy mode the axis shows the value in percent of the value at the window’s start, deposits and withdrawals included; the return is TTWROR."
      )

  defp privacy_value_basis({date, _value, false}),
    do:
      gettext(
        "In privacy mode the axis shows the value in percent of the value on %{date}, the first day it is above zero, deposits and withdrawals included; the return is TTWROR.",
        date: Format.date(date)
      )

  defp privacy_value_basis(:none),
    do:
      gettext(
        "In privacy mode the axis has no labels: the value is above zero on no day of the window; the return is TTWROR."
      )

  # Board 02 (Sprint 26 P2): in the privacy mode the value series is drawn
  # in percent of the window's first value, and its name says so.
  @doc "The value series' name: its currency, or percent in the privacy mode."
  @spec value_series_label(String.t()) :: String.t()
  def value_series_label(currency) do
    if PrivacyMode.on?(),
      do: gettext("Value (%)"),
      else: gettext("Value (%{currency})", currency: currency)
  end

  # The portfolio chart renders through the shared SecurityChart component
  # (ADR-0022: one chart path, the security detail chart set the quality bar).
  # The TTWROR series passes its cumulative percentages as ready-made percent
  # values (value_mode: :percent_values) with the zero gain/loss line; the
  # value series is a plain absolute money series. Every point carries a
  # `label`, so the shared crosshair tooltip shows both series (date · % · €)
  # regardless of the displayed line (Steve UAT #336/#411); the data table
  # below stays the accessible fallback (UX-DR10).
  @doc "Wealth's performance chart and its „Daten als Tabelle“."
  def chart(assigns) do
    assigns =
      assigns
      |> assign_new(:id, fn -> "performance-figure" end)
      |> assign_new(:mode, fn -> "ttwror" end)
      |> assign_new(:overlays, fn -> [] end)
      |> assign_new(:axis_start, fn -> :window end)
      |> assign_new(:zero_axis, fn -> nil end)
      # Sprint 39 A1: the dashboard's section sets its axis in the gutter,
      # the chart language's type; Wealth's page keeps J5 A's.
      |> assign_new(:axis, fn -> :svg end)

    {quotes, value_mode, zero_line?, aria_label, currency_code} =
      case assigns.mode do
        "value" ->
          {chart_series(assigns.series, assigns.currency, :value, []), :absolute, false,
           gettext("Value over time"), assigns.currency}

        _ ->
          {chart_series(assigns.series, assigns.currency, :ttwror, assigns.overlays),
           :percent_values, true, overlay_aria_label(assigns.overlays), ""}
      end

    assigns =
      assign(assigns,
        # Fewer than two days draw no plot (DESIGN.md, the chart language).
        plot?: length(assigns.series) >= 2,
        quotes: quotes,
        value_mode: value_mode,
        zero_line?: zero_line?,
        aria_label: aria_label,
        currency_code: currency_code,
        # The table's benchmark columns (UX-DR10): each row's benchmark
        # return, as the context chains it out of the comparison (S40 V1).
        overlay_labels: Enum.map(assigns.overlays, & &1.label),
        table_rows: table_rows(assigns.summary.rows, assigns.overlays)
      )

    ~H"""
    <figure id={@id} class="perf-figure" data-chart-mode={@mode}>
      <Line.too_few_days :if={not @plot?} count={length(@series)} />
      <SecurityChart.chart
        :if={@plot?}
        quotes={@quotes}
        show_transactions?={false}
        value_mode={@value_mode}
        zero_line?={@zero_line?}
        aria_label={@aria_label}
        currency_code={@currency_code}
        overlays={Enum.map(@overlays, &%{&1 | points: downsample(&1.points)})}
        overlays_extend_range?={true}
        axis_start={if @mode == "value", do: @axis_start, else: :window}
        zero_axis={@zero_axis}
        axis={@axis}
      />
      <%!-- Board 02 (Sprint 26 P2): the value in percent is no return,
           since a deposit raises it; the line says so. --%>
      <p :if={@mode == "value" and PrivacyMode.on?()} class="hint" data-role="perf-privacy-basis">
        <%= privacy_value_basis(value_base(@series)) %>
      </p>
      <%!-- ADR-0046 §2: the bought-once overlays, named — a dashed line
           without a legend is a guess. --%>
      <ul :if={@plot? and @overlays != []} class="chart-legend" data-role="benchmark-legend">
        <li class="chart-legend__item">
          <span class="chart-legend__swatch chart-legend__swatch--portfolio" aria-hidden="true">
          </span>
          <%= gettext("Portfolio (TTWROR)") %>
        </li>
        <li :for={overlay <- @overlays} class="chart-legend__item">
          <span class={["chart-legend__swatch", overlay.class]} aria-hidden="true"></span>
          <%= overlay.label %> · <%= gettext("bought once") %>
        </li>
      </ul>
      <%!-- Insight-level summaries instead of a downsampled daily dump
           (#564): one row per year — per month for short periods — with
           start/end value, the slice's TTWROR and net external flows. The
           one uniform disclosure (UX-DR10), wording of record. --%>
      <details class="perf-table-disclosure">
        <summary class="disclosure-summary">
          <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
          <%= gettext("Data as table") %>
        </summary>
        <p class="muted" data-role="perf-table-purpose">
          <%= gettext("Start/end value, return and flows per period — the chart, summarised.") %>
        </p>
        <div class="data-table-wrapper">
          <%!-- `data-rows`: in a dashboard section under 440 px each
               period is a row (Sprint 41 N3; board
               ux-design-2026-12-13-sprint41/02 A, rule 3): the period and
               its return on one line, the values, the flows and each
               benchmark's return as pairs. --%>
          <table class="perf-data-table" data-role="perf-summary-table" data-rows>
            <caption class="sr-only"><%= gettext("Performance by period") %></caption>
            <thead>
              <tr>
                <th scope="col">
                  <%= if @summary.unit == :year, do: gettext("Year"), else: gettext("Month") %>
                </th>
                <th scope="col" class="num">
                  <%= gettext("Start value (%{currency})", currency: @currency) %>
                </th>
                <th scope="col" class="num">
                  <%= gettext("End value (%{currency})", currency: @currency) %>
                </th>
                <th scope="col" class="num"><%= gettext("TTWROR") %></th>
                <th scope="col" class="num">
                  <%= gettext("Net flows (%{currency})", currency: @currency) %>
                </th>
                <%!-- One column per drawn overlay: the benchmark's return
                     over the row, by the rule of the row's TTWROR (UX-DR10;
                     ADR-0046's amendment of 2026-12-12, point 3). --%>
                <th :for={label <- @overlay_labels} scope="col" class="num">
                  <%= label %>
                </th>
              </tr>
            </thead>
            <tbody>
              <tr :for={{row, cells} <- @table_rows}>
                <td><%= row.label %></td>
                <%!-- The pairs carry the unit the hidden head carries,
                     and the leading return its head's name (the S41
                     closing act, group N, finding 4). --%>
                <td class="num" data-label={pgettext("row pair", "Start (%{currency})", currency: @currency)}><%= Format.money(row.start_value) %></td>
                <td class="num" data-label={pgettext("row pair", "End (%{currency})", currency: @currency)}><%= Format.money(row.end_value) %></td>
                <%!-- `data-none`: a lead or a pair that says nothing, a
                     dash alone (a period without its return, a row before
                     a late benchmark's first close), which the row form
                     does not draw, as the drift table marks its own (the
                     S41 closing act). --%>
                <td class="num" data-lead data-lead-label={gettext("TTWROR")} data-none={is_nil(row.ttwror)}>
                  <%= if row.ttwror, do: "#{signed_percent(row.ttwror)}%", else: "—" %>
                </td>
                <td class="num" data-label={pgettext("row pair", "Flows (%{currency})", currency: @currency)}><%= Format.money(row.net_flows) %></td>
                <td :for={{cell, label} <- Enum.zip(cells, @overlay_labels)} class="num" data-label={label} data-none={not overlay_return?(cell)}><.overlay_cell cell={cell} /></td>
              </tr>
            </tbody>
          </table>
        </div>
      </details>
    </figure>
    """
  end

  # Maps the performance series onto the shared chart's quote shape. The
  # tooltip label always carries both series (% and €), so the hover answers
  # "how much am I up" in both units whichever line is displayed.
  defp chart_series(series, currency, mode, overlays) do
    lookups =
      Enum.map(overlays, fn overlay ->
        {overlay.label, Map.new(overlay.points, &{&1.date, &1.cumulative_return}),
         Performance.benchmark_since(overlay.comparison)}
      end)

    base =
      case value_base(series) do
        {_date, value, _first?} -> value
        :none -> nil
      end

    Enum.map(series, fn point ->
      close =
        case mode do
          :value -> point.value
          :ttwror -> Decimal.mult(point.cumulative_ttwror, 100)
        end

      %{
        date: point.date,
        close: close,
        label:
          "#{signed_percent(point.cumulative_ttwror)}% · #{value_label(mode, point.value, base, currency)}" <>
            overlay_labels(lookups, point.date)
      }
    end)
  end

  # The tooltip's second figure: the value in its currency, or, for the
  # value series in the privacy mode, the value in percent of its base, as
  # the axis shows it ("Value +12.3%", board 02). In the TTWROR series, and
  # where no day is above zero, the value stays an amount, hidden by the
  # formatter.
  defp value_label(:value, value, %Decimal{} = base, currency) do
    if PrivacyMode.on?() do
      change = value |> Decimal.sub(base) |> Decimal.div(base)
      gettext("Value %{percent}", percent: "#{signed_percent(change)}%")
    else
      "#{Format.money(value)} #{currency}"
    end
  end

  defp value_label(_mode, value, _first, currency), do: "#{Format.money(value)} #{currency}"

  # The crosshair tooltip names each benchmark's bought-once return on the
  # hovered day, after the portfolio's own pair (ADR-0046 §4): the
  # comparison's `cumulative_return`, the figure the card and the API end
  # on, never the drawn level; a late benchmark names the close it counts
  # from (ADR-0046's amendment of 2026-12-12, point 2; board 01 ② A).
  defp overlay_labels(lookups, date) do
    Enum.map_join(lookups, "", fn {name, by_date, since} ->
      case Map.get(by_date, date) do
        %Decimal{} = value -> " · #{name} #{signed_percent(value)}%" <> since_label(since)
        nil -> ""
      end
    end)
  end

  defp since_label(nil), do: ""
  defp since_label(%Date{} = since), do: " " <> gettext("since %{date}", date: Format.date(since))

  # The help text's line for each late benchmark: bought once on its own
  # first close, which is later than the period's start (ADR-0046's amendment
  # of 2026-12-12, point 5). None for a benchmark that covers the period.
  # The card's ⓘ prints them.
  defp late_benchmark_lines(comparisons) do
    for comparison <- comparisons,
        %Date{} = since <- [Performance.benchmark_since(comparison)] do
      gettext(
        "%{name} is bought once on its first close, %{date}, later than the period's start.",
        name: comparison_name(comparison.benchmark),
        date: Format.date(since)
      )
    end
  end

  # The selectors the BenchmarkScope plug remembered, resolved against the
  # catalog: a security the API would take (any with a stored quote, #1416)
  # or a fixed rate. Anything else — an unquoted or vanished security, a
  # malformed selector — is dropped silently, so the picker shows what is
  # actually active.
  @doc false
  def resolve_benchmarks(selectors) when is_list(selectors) do
    selectors
    |> Enum.flat_map(fn
      "security:" <> id -> resolve_benchmark_security(id)
      "rate:" <> rate -> resolve_benchmark_rate(rate)
      _other -> []
    end)
    |> Enum.take(2)
  end

  def resolve_benchmarks(_selectors), do: []

  # ADR-0050 §12: a choice outlives the security it names, in a link and in
  # the session, so one a merge took away becomes the live end of its chain,
  # once where both are chosen, and what was replaced is answered beside it:
  # a comparison neither vanishes silently nor swaps unsaid. The next
  # „Anwenden“ sends the survivor, and the note is gone.
  defp surviving(selectors) do
    {selectors, notes} =
      selectors
      |> Enum.map(fn selector ->
        with "security:" <> raw <- selector,
             {:ok, id} <- LiveParam.fetch_id(raw),
             {:error, {:merged_into, survivor}} <- BenchmarkSecurity.resolve(id) do
          {"security:#{survivor}", merge_note(id, survivor)}
        else
          _stands -> {selector, nil}
        end
      end)
      |> Enum.unzip()

    {Enum.uniq(selectors), notes |> Enum.reject(&is_nil/1) |> Enum.uniq()}
  end

  # The day the merge that took `id` itself away was booked.
  defp merge_note(id, survivor) do
    with %{inserted_at: merged_at} <- Lifecycle.merge_of(:security, id),
         %{name: name} <- Catalog.get_security(survivor),
         do: %{name: name, merged_on: Clock.local_date(merged_at)}
  end

  # ADR-0058 F5 (#1416, B2): the API's one rule — any security with a
  # stored quote, flagged or not — so a held fund picked is never dropped.
  defp resolve_benchmark_security(id) do
    with {:ok, id} <- LiveParam.fetch_id(id),
         {:ok, security} <- BenchmarkSecurity.resolve(id) do
      [{:security, security}]
    else
      _unquoted_or_missing -> []
    end
  end

  @doc false
  def benchmark_groups(benchmarks),
    do: BenchmarkChoices.groups(for {:security, security} <- benchmarks, do: security)

  # The plug's one bound (E25 S4, F06), so the page resolves exactly the
  # selectors the plug would store.
  defp resolve_benchmark_rate(rate) do
    case BenchmarkScope.parse_rate(rate) do
      {:ok, rate} -> [{:rate, rate}]
      :error -> []
    end
  end

  @doc false
  def benchmark_name({:security, security}), do: security.name

  def benchmark_name({:rate, rate}),
    do: gettext("%{rate} % p.a.", rate: Format.plain_decimal(Decimal.mult(rate, 100), 2))

  defp comparison_name(%{kind: :security, name: name}), do: name
  defp comparison_name(%{kind: :rate, annual_rate: rate}), do: benchmark_name({:rate, rate})

  defp benchmark_order(benchmarks) do
    Enum.map_join(for({:security, %{id: id}} <- benchmarks, do: id), ",", &"security:#{&1}")
  end

  defp benchmark_selected?(benchmarks, option) do
    Enum.any?(benchmarks, fn
      {:security, %{id: id}} -> id == option.id
      _rate -> false
    end)
  end

  defp active_rate_percent(benchmarks) do
    Enum.find_value(benchmarks, fn
      {:rate, rate} ->
        rate |> Decimal.mult(100) |> Decimal.normalize() |> Decimal.to_string(:normal)

      _security ->
        nil
    end)
  end

  # Each row beside its benchmark cells, one per overlay, in the overlays'
  # order: `Performance.benchmark_slices/2`'s answer for the overlay's
  # comparison (S40 V1, #1527).
  defp table_rows(rows, []), do: Enum.map(rows, &{&1, []})

  defp table_rows(rows, overlays) do
    columns = Enum.map(overlays, &Performance.benchmark_slices(rows, &1.comparison))

    columns
    |> Enum.zip_with(& &1)
    |> then(&Enum.zip(rows, &1))
  end

  attr(:cell, :any, required: true)

  # The benchmark's figure for a row, or „—“ where the row ends before its
  # first close; the first row a late benchmark reaches names that close
  # under the figure, small, so a narrow cell keeps the figure on its own
  # line (board 01 ① A; the plan's D-4 leaves the place to the session).
  defp overlay_cell(%{cell: %{return: %Decimal{} = value, since: since}} = assigns) do
    assigns = assign(assigns, value: value, since: since)

    ~H"""
    <span data-role="bench-return"><%= signed_percent(@value) %>%</span><span
      :if={@since}
      class="perf-cell-since"
      data-role="bench-since"
    ><%= gettext("from %{date}", date: Format.date(@since)) %></span>
    """
  end

  defp overlay_cell(assigns), do: ~H"—"

  defp overlay_return?(%{return: %Decimal{}}), do: true
  defp overlay_return?(_cell), do: false

  # The chart's accessible name carries the drawn benchmarks: the overlay
  # `<title>`s are unreachable inside `role="img"`.
  defp overlay_aria_label([]), do: gettext("Cumulative TTWROR over time")

  defp overlay_aria_label(overlays) do
    gettext("Cumulative TTWROR over time") <>
      " · " <> gettext("benchmarks: %{names}", names: Enum.map_join(overlays, ", ", & &1.label))
  end

  # The bought-once overlays for the TTWROR chart (ADR-0046 §2): each
  # benchmark's cumulative return, anchored to the portfolio's own chain at
  # the day before the comparison's covered window — when the benchmark's
  # history starts inside the period, the overlay starts where the portfolio
  # then stood instead of pretending both began at zero. The value chart
  # carries no overlay: a rebased return has no € axis.
  @doc false
  def benchmark_overlays("ttwror", comparisons, series) do
    comparisons
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {comparison, index} ->
      case anchored_returns(comparison, series) do
        [] ->
          []

        points ->
          [
            %{
              class: "chart-benchmark-#{index}",
              label: comparison_name(comparison.benchmark),
              points: points,
              comparison: comparison
            }
          ]
      end
    end)
  end

  def benchmark_overlays(_mode, _comparisons, _series), do: []

  defp anchored_returns(%{bought_once: %{series: []}}, _series), do: []

  defp anchored_returns(%{bought_once: %{series: points}, window: %{start_date: start}}, series) do
    anchor_day = Date.add(start, -1)

    anchor =
      case Enum.find(series, &(Date.compare(&1.date, anchor_day) == :eq)) do
        %{cumulative_ttwror: cumulative} -> Decimal.add(1, cumulative)
        nil -> Decimal.new(1)
      end

    Enum.map(points, fn point ->
      fraction = anchor |> Decimal.mult(Decimal.add(1, point.cumulative_return)) |> Decimal.sub(1)

      # The line reads the drawn level (`fraction`, `value`: geometry, point
      # 1 of ADR-0046's amendment of 2026-12-12); the tooltip the
      # comparison's own `cumulative_return` (point 2).
      %{
        date: point.date,
        fraction: fraction,
        value: Decimal.to_float(Decimal.mult(fraction, 100)),
        cumulative_return: point.cumulative_return
      }
    end)
  end

  # Long histories produce thousands of daily points; the polyline never needs
  # more than the chart can show, so sample evenly and always keep the last.
  # Insight-level table rows for the chart's data-as-table disclosure (#564):
  # the slices of the FULL daily series (never the downsampled one), as
  # `Performance.table_slices/2` cuts them — the rule is the context's (S35
  # F2, #1516, R-010): the first slice opens at the period's `start_value`,
  # the "Opening value" card's figure, every later one at the previous
  # slice's last close. The page adds the slice's label only.
  @doc false
  def table_summary(series, start_value) do
    %{unit: unit, slices: slices} = Performance.table_slices(series, start_value)
    %{unit: unit, rows: Enum.map(slices, &Map.put(&1, :label, slice_label(&1.first_date, unit)))}
  end

  defp slice_label(date, :year), do: Integer.to_string(date.year)

  defp slice_label(date, :month), do: Format.month(date)

  @doc false
  def downsample(series) when length(series) <= @chart_max_points, do: series

  def downsample(series) do
    step = series |> length() |> Kernel./(@chart_max_points) |> Float.ceil() |> trunc()
    sampled = Enum.take_every(series, step)
    last = List.last(series)

    if List.last(sampled) == last, do: sampled, else: sampled ++ [last]
  end

  # -- the dashboard's Zeile ---------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:period, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")
  attr(:superseded, :any, default: nil, doc: "`superseded/1`'s answer, drawn until `card` stands")
  attr(:state, :map, required: true, doc: "%{mode, level} of this widget")
  attr(:choice, :map, default: nil, doc: "`t:choice/0`, what its other switches show")
  attr(:trees, :list, default: [], doc: "the classifications, held while a read runs")
  attr(:action, :string, required: true, doc: "the dashboard's address, for the picker")
  attr(:kept, :list, default: [], doc: "the address's other pairs, kept by the picker")
  attr(:scope_label, :string, default: nil)
  attr(:view_name, :string, default: nil, doc: "the name of the view the section reads")
  attr(:keep, :boolean, default: false, doc: "whether „Ansicht merken“ can store `state`")
  attr(:said, :boolean, default: false, doc: "whether `state` has just been kept")

  @doc "The section „Performance“ as a dashboard widget at „Zeile“."
  def widget(assigns) do
    # ADR-0032 §6: the last known series holds the place of a read that runs
    # or has failed, never without its name.
    last = if not is_map(assigns.card), do: assigns.superseded
    choice = assigns.choice || first_choice()
    total? = total?(assigns.state.level, choice)
    reading = reading(assigns.card, last)

    assigns =
      assigns
      |> assign(reading)
      |> assign(
        uid: assigns.item.uid,
        last: last,
        choice: choice,
        tree: reading.tree || choice.tree || default_tree(assigns.trees),
        total?: total?,
        # The view its figures are of, named over a part of it alone.
        of: if(choice.trail != [], do: assigns.view_name),
        waits?: is_nil(assigns.card) and not (total? and is_map(last)),
        currency: reading.performance && reading.performance.base_currency
      )

    ~H"""
    <Widget.frame
      id={"dashboard-performance-section" <> @uid}
      item={@item}
      title={Widgets.title("performance")}
      scope_label={@scope_label}
    >
      <:info>
        <%= gettext("TTWROR — time-weighted return for the selected period (not annualized). Deposits and withdrawals are neutralised so only investment performance counts.") %>
      </:info>
      <:info>
        <%= gettext("The view's daily walk over the widget's period, as Wealth's chart reads it: GET /api/v1/performance, at a level GET /api/v1/performance/bands, the benchmarks GET /api/v1/performance/benchmark (bought once, from the period's start or from its first close where that is later).") %>
      </:info>
      <:switch>
        <.view_switch
          item={@item}
          state={@state}
          currency={@currency || "EUR"}
          keep={@keep}
          said={@said}
        />
      </:switch>
      <:controls>
        <.benchmark_picker
          id={"dashboard-benchmark-picker" <> @uid}
          benchmarks={@benchmarks}
          groups={benchmark_groups(@benchmarks)}
          action={@action}
          kept={@kept}
        />
        <StackedChart.controls
          item={@uid}
          crumbs={crumbs(@choice, @state.level)}
          sort={if @state.level != "total", do: @choice.sort}
          axis={offered_axis(@total?, @state.mode, @choice)}
          trees={offered_trees(@state.level, @choice, @trees)}
          tree={@tree}
          id_suffix={"-section" <> @uid}
        />
      </:controls>
      <:shared>
        <.standing card={@card} last={@last} merged={@merged} />
      </:shared>
      <%= if @performance do %>
        <.badge
          performance={@performance}
          period_label={Widget.period_label(@period)}
          of={@of}
        />
        <.drawing
          uid={@uid}
          mode={@state.mode}
          choice={@choice}
          total={@total?}
          performance={@performance}
          comparisons={@comparisons}
          benchmarks={@benchmarks}
          bands={@bands}
          colors={@colors}
          zero_axis={@zero_axis}
        />
      <% end %>
      <p :if={@waits?} class="section-skeleton" aria-busy="true" data-role="performance-section-skeleton">
        <span class="recomputing-cue"><span class="spinner"></span> <%= gettext("computing") %></span>
      </p>
      <.basis
        :if={@performance}
        performance={@performance}
        dated={@performance.start_date != nil and not is_map(@bands)}
        scope={@item.scope}
      />
      <.benchmark_card
        :if={@benchmarks != []}
        comparisons={@comparisons}
        computing={false}
        period_label={Widget.period_label(@period)}
        view_id={@item.scope}
        unrated={KeyFigures.unrated_value?(@performance)}
        id_suffix={@uid}
        of={@of}
      />
    </Widget.frame>
    """
  end

  defp of_view(name),
    do: gettext("View %{view}", view: StoredText.slot(:view)) |> StoredText.isolate(view: name)

  @unread %{
    performance: nil,
    comparisons: [],
    benchmarks: [],
    merged: [],
    bands: nil,
    colors: %{},
    zero_axis: nil,
    tree: nil
  }

  # What there is to draw: the card's answer, or, until it stands, the last
  # known series alone.
  defp reading(card, _last) when is_map(card), do: Map.take(card, Map.keys(@unread))
  defp reading(_pending, %{performance: performance}), do: %{@unread | performance: performance}
  defp reading(_pending, nil), do: @unread

  # The whole scope as one line: a filter's category is drawn by its parts.
  defp total?(level, choice), do: level == "total" and choice.trail == []

  # I43: the amount axis alone has the choice; in the privacy mode it reads in
  # percent.
  defp offered_axis(true, "value", choice), do: if(not PrivacyMode.on?(), do: choice.axis)
  defp offered_axis(_total?, _mode, _choice), do: nil

  # The classification is a choice where a category is a row or the filter.
  defp offered_trees("category", _choice, trees), do: trees
  defp offered_trees("security", %{trail: [_ | _]}, trees), do: trees
  defp offered_trees(_level, _choice, _trees), do: []

  attr(:item, :map, required: true)
  attr(:state, :map, required: true)
  attr(:currency, :string, required: true)
  attr(:keep, :boolean, required: true)
  attr(:said, :boolean, required: true)

  # The head's switches: the series, the level, and „Ansicht merken“ for both
  # (Sprint 43 V2; board 01 ②).
  defp view_switch(assigns) do
    ~H"""
    <div class="performance-switch">
      <.series_toggle
        mode={@state.mode}
        value_label={value_series_label(@currency)}
        item={@item.uid}
      />
      <div class="segmented-control" data-role="performance-level" role="group" aria-label={gettext("Level")}>
        <button
          :for={level <- levels()}
          type="button"
          id={level_id(@item.uid, level)}
          class={["segmented-control__option", level == @state.level && "is-active"]}
          phx-click="performance_level"
          phx-value-level={level}
          phx-value-item={@item.uid}
          aria-pressed={to_string(level == @state.level)}
        ><%= level_label(level) %></button>
      </div>
      <KeptView.button :if={@keep} item={Widget.full_key(@item)} />
      <KeptView.status><%= if @said do %><%= gettext(
        "View kept: the section opens with %{series}, %{level}.",
        series: series_label(@state.mode, @currency),
        level: level_label(@state.level)
      ) %><% end %></KeptView.status>
    </div>
    """
  end

  attr(:card, :any, required: true)
  attr(:last, :any, required: true)
  attr(:merged, :list, required: true)

  # What the section says of its own read: that it failed, that an older
  # series holds its place, that a benchmark was merged away.
  defp standing(assigns) do
    ~H"""
    <p :if={@card == :error and is_nil(@last)} class="hint" role="alert" data-role="performance-section-failed">
      <%= gettext("Computation failed. Reload retries.") %>
    </p>
    <p :if={@card == :error and @last} class="alert-error" role="alert" data-role="performance-section-failed">
      <%= gettext(
        "Recomputation failed. The shown series is superseded: %{basis}. Reload retries.",
        basis: @last.basis
      ) %>
    </p>
    <p :if={is_nil(@card) and @last} class="perf-stale-banner" role="status" data-role="performance-stale">
      <%= gettext("Superseded series — %{basis}. Recomputing.", basis: @last.basis) %>
    </p>
    <AppShell.data_note :if={@merged != []} severity={:note} data-role="benchmark-merged">
      <%= for note <- @merged do %>
        <%= gettext(
          "The benchmark named a security that was merged into “%{name}” on %{date}; the comparison now uses it.",
          name: StoredText.slot(:name),
          date: Format.date(note.merged_on)
        )
        |> StoredText.isolate(name: note.name) %>
      <% end %>
    </AppShell.data_note>
    """
  end

  attr(:uid, :string, required: true)
  attr(:mode, :string, required: true)
  attr(:choice, :map, required: true)
  attr(:total, :boolean, required: true)
  attr(:performance, :map, required: true)
  attr(:comparisons, :list, required: true)
  attr(:benchmarks, :list, required: true)
  attr(:bands, :any, required: true)
  attr(:colors, :map, required: true)
  attr(:zero_axis, :any, required: true)

  # The scope as one line, or its parts as lines or as bands.
  defp drawing(%{total: true} = assigns) do
    ~H"""
    <.chart
      id={"dashboard-performance-figure" <> @uid}
      series={downsample(@performance.series)}
      summary={table_summary(@performance.series, @performance.start_value)}
      mode={@mode}
      currency={@performance.base_currency}
      overlays={benchmark_overlays(@mode, @comparisons, @performance.series)}
      axis_start={if @choice.axis == "zero", do: :zero, else: :window}
      zero_axis={@zero_axis}
      axis={:gutter}
    />
    <%!-- UX-DR26: the limit is stated where the line is missing; a
         rebased return has no value axis. --%>
    <p :if={@mode == "value" and @benchmarks != []} class="hint" data-role="benchmark-value-hint">
      <%= benchmark_value_note(@performance.base_currency) %>
    </p>
    """
  end

  defp drawing(%{bands: nil} = assigns), do: ~H""

  defp drawing(%{bands: :error} = assigns) do
    ~H"""
    <p class="hint" data-role="stack-failed"><%= gettext("Computation failed. Reload retries.") %></p>
    """
  end

  defp drawing(%{mode: "ttwror"} = assigns) do
    ~H"""
    <StackedChart.lines
      result={@bands}
      colors={@colors}
      item={@uid}
      filters={StackedChart.filters(@bands)}
      benchmark_note={if @benchmarks != [], do: benchmark_lines_note()}
      id_suffix={"-section" <> @uid}
    />
    """
  end

  defp drawing(assigns) do
    ~H"""
    <StackedChart.figure
      result={@bands}
      colors={@colors}
      item={@uid}
      filters={StackedChart.filters(@bands)}
      benchmark_note={if @benchmarks != [], do: benchmark_value_note(@performance.base_currency)}
      id_suffix={"-section" <> @uid}
    />
    """
  end

  attr(:performance, :map, required: true)
  attr(:dated, :boolean, required: true, doc: "whether the window and the instant are said here")
  attr(:scope, :any, required: true)

  # What the bands draw says its own window and instant.
  defp basis(assigns) do
    ~H"""
    <%!-- ADR-0039 C4: a drawn series says when it was computed, which can
         be before the page was opened. --%>
    <p :if={@dated} class="hint" data-role="performance-basis">
      <%= Format.date(@performance.start_date) %> – <%= Format.date(@performance.end_date) %>
      <span :if={@performance.as_of} data-role="performance-as-of">
        · <%= gettext("computed %{at}", at: Format.utc_instant(@performance.as_of)) %>
      </span>
    </p>
    <%!-- ADR-0024, modification 4: a bucket's accounts count over the whole
         history, so the series of a view says whose membership it is. --%>
    <p :if={@scope} class="hint" data-role="composition-label">
      <%= gettext("Composition as of today") %> —
      <%= gettext("the view's current bucket membership is applied to the whole history.") %>
    </p>
    """
  end

  defp benchmark_value_note(currency),
    do:
      gettext(
        "Benchmarks are drawn in the % (TTWROR) view only — they have no value in %{currency}.",
        currency: currency
      )

  # FR-57: they stand over the scope's own line alone.
  defp benchmark_lines_note,
    do:
      gettext(
        "Benchmarks are drawn over the view's own line, at the level Total without a filter."
      )

  defp series_label("ttwror", _currency), do: gettext("% (TTWROR)")
  defp series_label("value", currency), do: value_series_label(currency)

  defp level_label("total"), do: gettext("Total")
  defp level_label("category"), do: gettext("Categories")
  defp level_label("security"), do: gettext("Securities")

  # Each band's colour (the owner, 2026-11-07): a category the one „Allokation“
  # draws it in for the same classification and view, so it looks the same in
  # both widgets; one that is not in it (nothing held today, no target) its
  # own colour, else the palette at its place. Securities take the palette in
  # order of size, whatever the sort; under a filter the sub-categories do
  # too, and „‹name› (direct)“ the colour after them (FR-56, plan D-6, board
  # 02). Cash, the unassigned rest and „Other“ have their own.
  defp band_colors(result, view_id) do
    allocation = allocation_colors(result, view_id)
    ranks = ranks(result)
    Map.new(result.bands, &{&1.key, band_color(&1, allocation, ranks)})
  end

  defp allocation_colors(
         %{level: :category, category_id: nil, classification: %{id: id}},
         view_id
       ) do
    with %{id: portfolio_id} <- Portfolios.first_portfolio(),
         {:ok, allocation} <- Allocation.allocation_for(portfolio_id, id, view: view_id) do
      CategoryColors.by_category(allocation.categories)
    else
      _none -> %{}
    end
  end

  defp allocation_colors(_result, _view_id), do: %{}

  defp ranks(%{bands: bands, category_id: filter}) do
    ranked = if filter, do: [:security, :category], else: [:security]

    bands
    |> Enum.filter(&(&1.kind in ranked))
    |> Enum.sort_by(& &1.name)
    |> Enum.sort_by(& &1.end_value, {:desc, Decimal})
    |> Enum.with_index()
    |> Map.new(fn {band, index} -> {band.key, index} end)
  end

  defp band_color(%{key: key}, _allocation, ranks) when is_map_key(ranks, key),
    do: CategoryColors.at(Map.fetch!(ranks, key))

  defp band_color(%{kind: :direct}, _allocation, ranks), do: CategoryColors.at(map_size(ranks))
  defp band_color(%{kind: :cash}, _allocation, _ranks), do: CategoryColors.cash()
  defp band_color(%{kind: :unclassified}, _allocation, _ranks), do: CategoryColors.unassigned()
  defp band_color(%{kind: :other}, _allocation, _ranks), do: :other

  defp band_color(%{kind: :category} = band, allocation, _ranks),
    do: Map.get(allocation, band.id) || band.color || CategoryColors.at(band.tree_index || 0)

  defp band_color(_band, _allocation, _ranks), do: nil

  defp signed_percent(value), do: Format.signed_percent(value)
  defp signed_money(value), do: Format.signed_decimal(value, 2)

  defp perf_sign_class(value), do: value |> Format.displayed_percent_sign() |> flat_sign_class()
  defp money_sign_class(value), do: value |> Format.displayed_sign(2) |> flat_sign_class()

  defp flat_sign_class(:positive), do: "is-positive"
  defp flat_sign_class(:negative), do: "is-negative"
  defp flat_sign_class(:zero), do: "is-flat"
  defp flat_sign_class(nil), do: nil

  # The period's result as the performance read answers it (S40 P2, #1604):
  # `Performance.summarise/2` owns the subtraction.
  defp result(performance), do: performance.result
end
