defmodule PortfolixirWeb.Dashboard.Widgets.Performance do
  @moduledoc """
  The widget „Wertentwicklung“ `performance` (ADR-0062 §12; planning board
  `ux-design-2026-11-21-sprint31/01` ①; idea boards
  `ux-design-2026-11-21-idea-i56` 01 (the sizes), 03 and 06 (the compact
  form); Sprint 31 D4).

  Every figure is the performance family's for the widget's scope and the
  dashboard's period (`Portfolixir.Dashboards.Widgets.source_params/3`,
  then `PortfolixirWeb.Api.V1.PeriodParam.resolve/1`, as the routes read
  it): `Portfolixir.Portfolios.Performance.for_view/2`, the read
  `GET /api/v1/performance` and `GET /api/v1/views/:view_id/performance`
  answer, and at XL its bands, `Portfolixir.Portfolios.Performance.Bands`'
  `for_view/2` at the level „Kategorien“, the read
  `GET /api/v1/performance/bands?level=category` answers. Both are computed
  in the first portfolio's base currency, as the value card and Wealth do.

    * **S** — the period's TTWROR at figure size, its period, and a
      sparkline of the period's daily value;
    * **L** — since Sprint 38 K2 (board 03 „Verlauf und Wert“) the
      TTWROR as the figure, its period on the line, the IRR, the net
      inflows and the end value as companions, and the cumulative TTWROR's
      course in percent from zero on the shared plot
      (`PortfolixirWeb.Components.ChartPlot.course/1`); until then the
      value line „Gesamtwert“ L also draws;
    * **XL** — „Wertentwicklung nach Kategorien“: Wealth's stacked chart
      (`PortfolixirWeb.Portfolio.StackedChart.figure/1`), served from the
      memo when the warmup (Lane P) holds it, else read in the background;
    * **compact** (board 06) — the S form at phone type.

  „Ganze Ansicht →“ opens Wealth's chart on the same period (at XL on the
  level „Kategorien“). The page loads; this module only draws, and turns
  the dashboard's period into the source's.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Bands
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures, as: KeyFiguresWidget
  alias PortfolixirWeb.Dashboard.Widgets.Line
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.Portfolio.StackedChart

  # -- the reads ----------------------------------------------------------------

  @doc """
  The source's period for the dashboard period `period` on `today`: the
  term the routes resolve from the same query parameters, or `:error` for
  a period the kind does not answer.
  """
  @spec period_term(String.t(), Date.t()) :: {:ok, term()} | :error
  def period_term(period, today \\ Clock.today()) do
    with {:ok, params} <- Widgets.source_params("performance", period, today),
         {:ok, term} <- PeriodParam.resolve(params) do
      {:ok, term}
    else
      _refused -> :error
    end
  end

  @doc """
  The widget's read, in the page's background task: the performance of
  the scope `scope_id` (nil for Everything) over `period` in
  `base_currency`, with its daily series; a view that vanished reads
  Everything, as the value card does. `:error` when the read refuses.
  """
  @spec read(integer() | nil, String.t(), String.t()) :: map() | :error
  def read(scope_id, period, base_currency) do
    view = scope_id && Buckets.get_view(scope_id)

    with {:ok, term} <- period_term(period),
         {:ok, result} <-
           Performance.for_view(view && view.id, period: term, base_currency: base_currency) do
      %{result: result, view_name: view && view.name}
    else
      {:error, :view_not_found} -> read(nil, period, base_currency)
      _refused -> :error
    end
  end

  @doc """
  The XL size's bands from the memo, in the page's own process (I34 step
  2): `{:ok, result}` when the warmup or an earlier read holds them, else
  `:miss`, and the page reads them in the background (`read_bands/3`).
  """
  @spec cached_bands(integer() | nil, String.t(), String.t()) :: {:ok, map()} | :miss
  def cached_bands(scope_id, period, base_currency) do
    case period_term(period) do
      {:ok, term} -> Bands.cached_for_view(scope_id, bands_opts(term, base_currency))
      :error -> :miss
    end
  end

  @doc "The XL size's bands, read: `{:ok, result}` or `:error`."
  @spec read_bands(integer() | nil, String.t(), String.t()) :: {:ok, map()} | :error
  def read_bands(scope_id, period, base_currency) do
    with {:ok, term} <- period_term(period),
         {:ok, result} <- Bands.for_view(scope_id, bands_opts(term, base_currency)) do
      {:ok, result}
    else
      {:error, :view_not_found} -> read_bands(nil, period, base_currency)
      _refused -> :error
    end
  end

  # What Wealth sends for „Kategorien €“ and the warmup warms: the level
  # alone, no sort, scale, tree or filter.
  defp bands_opts(term, base_currency),
    do: [period: term, base_currency: base_currency, level: :category]

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:period, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/3`'s answer")
  attr(:bands, :any, default: nil, doc: "at L: nil while read, :error, or the bands")
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Wertentwicklung“ at its size, with its compact form."
  def widget(assigns) do
    assigns =
      assigns
      |> assign(:uid, assigns.item.uid)
      |> assign(:result, if(is_map(assigns.card), do: assigns.card.result))
      |> assign(:label, Widget.period_label(assigns.period))

    ~H"""
    <Widget.frame
      id={"dashboard-performance" <> @uid}
      item={@item}
      title={title(@item.size)}
      scope_label={@scope_label}
      full_href={wealth_href(@period, @item.size)}
      full_label={gettext("Full view →")}
      full_role="performance-full-view"
    >
      <:info>
        <%= gettext("TTWROR — time-weighted return for the selected period (not annualized). Deposits and withdrawals are neutralised so only investment performance counts.") %>
      </:info>
      <:info :if={@result && @item.size == "L"}>
        <%= gettext("The course is the cumulative TTWROR from %{from} to %{to}, day by day from zero, as Wealth's chart reads it in %; the end value and the net inflows in %{currency}.",
          from: Format.date(@result.start_date),
          to: Format.date(@result.end_date),
          currency: @result.base_currency
        ) %>
      </:info>
      <:info :if={@result && @item.size != "L"}>
        <%= gettext("The daily value of the scope's accounts from %{from} to %{to}, in %{currency}, as Wealth's chart reads it.",
          from: Format.date(@result.start_date),
          to: Format.date(@result.end_date),
          currency: @result.base_currency
        ) %>
      </:info>
      <:info :if={@item.size == "XL"}>
        <%= gettext("The bands are the categories of the steering tree on each day; the method is behind the chart's own ⓘ.") %>
      </:info>
      <:shared>
        <p :if={is_nil(@card) and @item.size != "XL"} class="section-skeleton" aria-busy="true" data-role="performance-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="performance-failed">
          <%= gettext("Computation failed. Reload retries.") %>
        </p>
        <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1; the
             content table's S): at every width the period's TTWROR, its
             basis (the TTWROR's period and the view) and the course in
             miniature: the return's, which ends on the figure (the closing
             act of Sprint 38, its UAT persona: the value's course climbed
             under a negative TTWROR after a deposit). --%>
        <Widget.short :if={@item.size == "S" && @result} role="performance-figure">
          <:figure>
            <Widget.figure size={:s}>
              <span class={sign_class(@result.ttwror)} data-role="performance-ttwror"><%= percent(@result.ttwror) %></span>
            </Widget.figure>
          </:figure>
          <:line><%= gettext("TTWROR · %{period}", period: @label) %><%= if @scope_label, do: " · " <> @scope_label %></:line>
          <:companion>
            <Line.sparkline id={"performance-spark" <> @uid} values={returns(@result)} role="performance-spark" />
          </:companion>
        </Widget.short>
      </:shared>
      <%= if @item.size == "XL" do %>
        <%!-- Sprint 38 K3 (board 03 „Wertentwicklung nach Kategorien“ XL):
             the level and the TTWROR as the tile's line; the bands at the
             body's full height beside the legend, the basis under it. --%>
        <p :if={@result} class="hint" data-role="performance-stack-line" data-slot="line">
          <%= gettext("Value · level Categories") %> ·
          <span class={sign_class(@result.ttwror)} data-role="performance-ttwror"><%= percent(@result.ttwror) %></span>
          <%= gettext("TTWROR in %{period}", period: @label) %>
        </p>
        <div class="performance-xl" data-slot="body">
          <.one_day :if={one_day?(@bands)} />
          <.stack :if={not one_day?(@bands)} bands={@bands} uid={@uid} />
        </div>
      <% else %>
        <%!-- Sprint 38 K2 (board 03 „Verlauf und Wert“; ADR-0062's
             amendment of 2026-12-08, point 2): the TTWROR as the figure,
             its period on the line, the IRR, the net inflows and the end
             value as companions, and the return's course in percent from
             zero filling the body; „Gesamtwert“ L draws the value's. --%>
        <Widget.short :if={@result && @item.size == "L"} role="performance-figure">
          <:figure>
            <Widget.figure size={:m}>
              <span class={sign_class(@result.ttwror)} data-role="performance-ttwror"><%= percent(@result.ttwror) %></span>
            </Widget.figure>
          </:figure>
          <%!-- A period with no day has no start date: its label, as S and
               the compact form say it (the closing act's K lens). --%>
          <:line :if={@result.start_date}><%= gettext("TTWROR · %{from} – %{to}", from: Format.date(@result.start_date), to: Format.date(@result.end_date)) %></:line>
          <:line :if={is_nil(@result.start_date)}><%= gettext("TTWROR · %{period}", period: @label) %></:line>
          <:companion><.companions result={@result} label={@label} /></:companion>
        </Widget.short>
        <.course :if={@result && @item.size == "L"} result={@result} uid={@uid} />
      <% end %>
      <:compact :if={@item.size != "S"}>
        <div :if={@result} class="widget-figure" data-compact-role="performance">
          <strong class={["widget-figure__value num", sign_class(@result.ttwror)]}><%= percent(@result.ttwror) %></strong>
          <small class="widget-figure__sub"><%= gettext("TTWROR · %{period}", period: @label) %></small>
          <Line.sparkline id={"performance-compact-spark" <> @uid} values={returns(@result)} />
        </div>
      </:compact>
    </Widget.frame>
    """
  end

  # The return's course for the miniature (S, and the compact form of L
  # and XL): the cumulative TTWROR per day, which ends on the figure.
  defp returns(result), do: Enum.map(result.series, & &1.cumulative_ttwror)

  # The title by family: XL names its breakdown; S names the one figure it
  # draws, so the title stays whole on an S tile's head (Sprint 32 L2,
  # board 07 ② 1).
  defp title("XL"), do: gettext("Performance by category")
  defp title("S"), do: pgettext("widget kind at S", "Return")
  defp title(_size), do: Widgets.title("performance")

  attr(:result, :map, required: true)
  attr(:label, :string, required: true)

  # L's companions (Sprint 38 K2; board 03): the money-weighted return
  # (the IRR, under a year the period's MWR, by the function „Kennzahlen“
  # and „Gesamtwert“ use), the period's net external flows and its end
  # value, each as `GET /api/v1/performance` answers it.
  defp companions(assigns) do
    ~H"""
    <Widget.companions>
      <:cell label={KeyFiguresWidget.money_weighted_label(@result) <> " · " <> @label} role="performance-irr">
        <span class={sign_class(KeyFiguresWidget.money_weighted_value(@result))}><%= percent(KeyFiguresWidget.money_weighted_value(@result)) %></span>
      </:cell>
      <:cell label={gettext("Net inflows")} role="performance-net-flows">
        <%= Format.signed_decimal(@result.net_external_flows, 2) %> <small class="value-suffix"><%= @result.base_currency %></small>
      </:cell>
      <:cell label={gettext("End value")} role="performance-end-value">
        <%= Format.money(@result.end_value) %> <small class="value-suffix"><%= @result.base_currency %></small>
      </:cell>
    </Widget.companions>
    """
  end

  attr(:result, :map, required: true)
  attr(:uid, :string, required: true)

  # L's body (Sprint 38 K2): the cumulative TTWROR the read carries per day
  # (`series[].cumulative_ttwror`), on a percent axis that reaches 0, so
  # its last point is the figure, the read's `ttwror`. Fewer than two days
  # draw one quiet line, never a plot of one (Sprint 31 UAT, finding 5).
  defp course(assigns) do
    points =
      assigns.result.series
      |> Enum.map(&%{date: &1.date, value: &1.cumulative_ttwror})
      |> Line.thin()

    assigns = assign(assigns, :points, points)

    ~H"""
    <div class="widget-course" data-slot="body" data-role="performance-course">
      <%= if length(@result.series) < 2 do %>
        <Line.too_few_days count={length(@result.series)} role="performance-one-day" />
      <% else %>
        <ChartPlot.course
          id={"performance-course" <> @uid}
          label={course_label(@result)}
          points={@points}
          unit={:percent}
          from_zero={true}
          role="performance-course-plot"
        />
      <% end %>
    </div>
    """
  end

  defp course_label(result) do
    gettext("Cumulative TTWROR from %{from} to %{to}, %{end} at its end",
      from: Format.date(result.start_date),
      to: Format.date(result.end_date),
      end: percent(result.ttwror)
    )
  end

  # Fewer than two days give no line: a plot of one would draw its axes
  # around nothing (an axis from 0, one date at both ends). The widget says
  # so quietly and keeps its figure (Sprint 31 UAT, finding 5).
  defp one_day?(%{dates: dates}) when is_list(dates), do: length(dates) < 2
  defp one_day?(_none), do: false

  defp one_day(assigns) do
    ~H"""
    <p class="hint" data-role="performance-one-day"><%= gettext("One day: no line") %></p>
    """
  end

  attr(:bands, :any, required: true)
  attr(:uid, :string, required: true)

  defp stack(%{bands: nil} = assigns) do
    ~H"""
    <div class="section-skeleton" data-role="stack-skeleton" role="status" aria-busy="true">
      <span class="recomputing-cue">
        <span class="spinner"></span> <%= gettext("computing") %>
      </span>
    </div>
    """
  end

  defp stack(%{bands: :error} = assigns) do
    ~H"""
    <p class="hint" data-role="stack-failed"><%= gettext("Computation failed. Reload retries.") %></p>
    """
  end

  defp stack(assigns) do
    assigns = assign(assigns, :colors, band_colors(assigns.bands))

    ~H"""
    <StackedChart.figure result={@bands} colors={@colors} drill_paths={%{}} id_suffix={"-widget" <> @uid} />
    """
  end

  # Wealth's colours for the level „Kategorien“ without a filter: a
  # category's own colour, else the palette at its place in the tree; cash
  # and the unassigned rest their own (`PortfolixirWeb.Portfolio.CategoryColors`).
  defp band_colors(result) do
    Map.new(result.bands, fn band -> {band.key, band_color(band)} end)
  end

  defp band_color(%{kind: :cash}), do: CategoryColors.cash()
  defp band_color(%{kind: :unclassified}), do: CategoryColors.unassigned()
  defp band_color(%{kind: :other}), do: :other

  defp band_color(%{kind: :category} = band),
    do: Map.get(band, :color) || CategoryColors.at(Map.get(band, :tree_index) || 0)

  defp band_color(_band), do: nil

  @doc """
  Wealth's chart on the dashboard's period, its address as Wealth writes
  it: the level first, then the period's pairs, one year (Wealth's
  default) naming none.
  """
  @spec wealth_href(String.t(), String.t()) :: String.t()
  def wealth_href(period, size) do
    level = if size == "XL", do: [{"level", "category"}], else: []

    period_pairs =
      case Widgets.source_params("performance", period, Clock.today()) do
        {:ok, %{"period" => "1y"}} -> []
        {:ok, %{"period" => token}} -> [{"period", token}]
        {:ok, %{"from" => from, "to" => to}} -> [{"from", from}, {"to", to}]
        _none -> []
      end

    case level ++ period_pairs do
      [] -> "/portfolio"
      pairs -> "/portfolio?" <> URI.encode_query(pairs)
    end
  end

  defp percent(%Decimal{} = value), do: Format.signed_percent(value) <> "%"
  defp percent(_none), do: "—"

  defp sign_class(value) do
    case Format.displayed_percent_sign(value) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      :zero -> "is-flat"
      nil -> nil
    end
  end
end
