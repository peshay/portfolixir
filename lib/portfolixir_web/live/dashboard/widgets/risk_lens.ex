defmodule PortfolixirWeb.Dashboard.Widgets.RiskLens do
  @moduledoc """
  The section widgets of the page „Risiko“ that read the concentration
  lens and its risk figures (I57; Sprint 32 W4; ADR-0062's amendment
  of 2026-11-25, points 3 and 7; planning board
  `ux-design-2026-11-25-sprint32/02` ②), moved here from
  `PortfolixirWeb.RiskLive` so that one code path draws each section on the
  tab (`metrics/1`, `top_holdings/1`, `hhi/1`, `caps/1` under the
  sections' heads, which the tab keeps) and on a dashboard:

    * **Risiko-Kennzahlen** `key_figures` (`key_figures_widget/1`;
      Zeile, M): volatility, maximum drawdown, the risk-adjusted return and
      the correlations' card over one year (ADR-0047 §3), each refusing
      below its minimum with what it had and needed; M the volatility as
      its figure with its basis on the line, the drawdown and the
      risk-adjusted return as its companions (Sprint 39 R3);
    * **Größte Einzelpositionen** `top_holdings` (`top_holdings_widget/1`;
      Zeile): the Top-N single names with their weight and the generic
      threshold each is above or below;
    * **Klumpenrisiko** `concentration` (`concentration_widget/1`; Zeile,
      S): the HHI with its band on its track;
    * **Anlageklassen-Obergrenzen** `asset_class_limits`
      (`asset_class_limits_widget/1`; Zeile): the caps (none configured on
      the tab, so none to exceed) and the correlations behind a
      disclosure.

  Every figure is `Portfolixir.Portfolios.Risk.for_portfolio/2` for the
  first portfolio and the scope, the read `GET
  /api/v1/portfolios/:portfolio_id/risk?view=` answers (`load/2`, which
  the tab calls too), on the steerable basis. **No verdict** (ADR-0047 §7):
  a threshold or a band is the lens's own arithmetic, said as the
  threshold; nothing recommends or rates.

  Each section draws one form in every width class (Sprint 41 Lane N):
  the same markup, drawn once (`widget--single-form`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Risk
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  # The window the tab reads: the one-year figure is the one a reader
  # compares across portfolios; the API carries all three.
  @window "365d"
  @etf "etf"

  # -- the read -------------------------------------------------------------------

  @doc """
  The lens of `portfolio_id` for the view `view_id` (nil: Everything); a
  view gone meanwhile reads Everything. The tab's read, and the widgets'.
  """
  @spec load(integer(), integer() | nil) :: map()
  def load(portfolio_id, view_id) do
    case Risk.for_portfolio(portfolio_id, view: view_id) do
      {:error, :view_not_found} -> Risk.for_portfolio(portfolio_id)
      risk -> risk
    end
  end

  @doc """
  The widgets' read, in the dashboard's background task: the lens of the
  first portfolio for the scope `scope_id`, with the lens's shipped
  defaults. `%{state: :none}` without a portfolio.
  """
  @spec read(integer() | nil) :: map()
  def read(scope_id) do
    case Portfolios.first_portfolio() do
      nil ->
        %{state: :none}

      portfolio ->
        view = scope_id && Buckets.get_view(scope_id)
        %{state: :ok, risk: load(portfolio.id, view && view.id), defaults: Risk.defaults()}
    end
  end

  @doc """
  What the metrics' ⓘ says (Sprint 23, Lane I): the gap rule and the
  correlations' rule, method sentences.
  """
  @spec metrics_info(map()) :: [String.t()]
  def metrics_info(risk) do
    [
      gettext("A day without a return base yields no observation, never a zero."),
      if risk.metrics.correlations.leading_names >= 2 do
        ngettext(
          "Correlations convert to %{currency} first and run over the %{count} largest position.",
          "Correlations convert to %{currency} first and run over the %{count} largest positions.",
          risk.metrics.correlations.leading_names,
          currency: risk.base_currency
        )
      else
        gettext("Correlations convert to %{currency} first.", currency: risk.base_currency)
      end
    ]
  end

  @doc "What the caps' ⓘ says."
  @spec caps_info() :: String.t()
  def caps_info, do: gettext("Caps are set per request over the API.")

  # -- the sections -----------------------------------------------------------------

  attr(:risk, :map, required: true)

  @doc """
  The risk figures: volatility, maximum drawdown, the risk-adjusted return and
  the correlations, each with its line, in an even grid, then the basis line.
  """
  def metrics(assigns) do
    metrics = assigns.risk.metrics

    assigns =
      assign(assigns,
        volatility: metrics.volatility[@window],
        drawdown: metrics.max_drawdown[@window],
        ratio: metrics.risk_adjusted_return[@window],
        correlations: correlations(metrics.correlations)
      )

    ~H"""
    <Figures.key_figures label={Widgets.title("key_figures")} data-role="risk-figures">
      <:figure
        label={gettext("Volatility, annualized")}
        line={metric_line(@volatility, &volatility_line/1)}
        role="risk-metric-volatility"
      >
        <.metric metric={@volatility} value={&Format.percentage(&1.value)} />
      </:figure>
      <:figure
        label={gettext("Max. drawdown")}
        line={metric_line(@drawdown, &drawdown_line/1)}
        tone={Format.displayed_percent_sign(@drawdown.value)}
        role="risk-metric-max-drawdown"
      >
        <.metric metric={@drawdown} value={&Format.signed_percentage(&1.value)} />
      </:figure>
      <:figure
        label={gettext("Risk-adjusted return")}
        line={metric_line(@ratio, &ratio_line/1)}
        role="risk-metric-risk-adjusted-return"
      >
        <.metric metric={@ratio} value={&Format.plain_decimal(&1.value, 2)} />
      </:figure>
      <:figure
        label={gettext("Correlations")}
        line={@correlations.line}
        role="risk-metric-correlations"
      >
        <.metric metric={@correlations} value={&Format.plain_decimal(&1.value, 2)} />
      </:figure>
    </Figures.key_figures>
    <%!-- E25 S4, F72 (board 11, part 3): the number of leading names
         comes from the answer; it reads in the heading's ⓘ since Sprint
         23's Lane I. --%>
    <p class="summary-basis" data-role="risk-basis">
      <%= gettext(
        "Basis: the flow-adjusted daily return factors of the TTWROR chain, in %{currency}, annualized by √365 — a deposit is not a return.",
        currency: @risk.base_currency
      ) %>
    </p>
    """
  end

  defp no_position(assigns) do
    ~H"""
    <Missing.note ways={[Missing.booking()]}><%= gettext("No valued position in this view.") %></Missing.note>
    """
  end

  attr(:risk, :map, required: true)
  attr(:defaults, :map, required: true)
  attr(:table_id, :string, default: "risk-top-holdings")

  @doc """
  The Top-N single names, each weight against its generic threshold
  (`Figures.measured/1`).
  """
  def top_holdings(assigns) do
    figures =
      Enum.flat_map(assigns.risk.top_holdings, &[&1.weight, threshold(&1, assigns.defaults)])

    assigns = assign(assigns, :scale, Figures.target_scale(figures))

    ~H"""
    <%= if @risk.top_holdings == [] do %>
      <.no_position />
    <% else %>
      <Figures.measured
        id={@table_id}
        label={Widgets.title("top_holdings")}
        name_label={gettext("Security")}
        rows={@risk.top_holdings}
        row_id={& &1.security_id}
        row_attrs={&%{"data-security-id" => &1.security_id}}
      >
        <:name :let={holding}><bdi class="measured__name" title={holding.security_name}><%= holding.security_name %></bdi></:name>
        <:note :let={holding}>
          <%= asset_class_label(holding.asset_class) %>
          <span class={["badge", severity_class(holding.severity)]} data-severity={holding.severity}>
            <%= severity_word(holding.severity) %>
          </span>
        </:note>
        <:figure :let={holding} label={Format.head(gettext("Share"), :percent)}><%= Format.plain_decimal(holding.weight, 1) %></:figure>
        <:figure :let={holding} label={Format.head(gettext("Threshold"), :percent)} quiet>
          <%= Format.plain_decimal(threshold(holding, @defaults), 0) %>
        </:figure>
        <:figure :let={holding} label={Format.head(gettext("Value"), @risk.base_currency)} quiet under>
          <Figures.whole_amount value={holding.market_value} />
        </:figure>
        <:bar :let={holding}>
          <Figures.target_bar value={holding.weight} target={threshold(holding, @defaults)} scale={@scale} />
        </:bar>
      </Figures.measured>
    <% end %>
    """
  end

  attr(:risk, :map, required: true)
  attr(:defaults, :map, required: true)
  attr(:scale, :boolean, default: true, doc: "the scale line under the track")

  @doc "The HHI with its band on its track."
  def hhi(assigns) do
    ~H"""
    <article class="stat stat--compact risk-hhi" data-role="risk-hhi">
      <strong data-band={@risk.hhi.band}>
        <%= Format.plain_decimal(@risk.hhi.value, 0) %>
        <small class="value-suffix"><%= band_label(@risk.hhi.band) %></small>
      </strong>
      <div class="risk-hhi__track" aria-hidden="true">
        <span class="risk-hhi__marker" style={"left: #{hhi_position(@risk.hhi.value)}%"}></span>
      </div>
      <small :if={@scale} class="stat__sub" data-figures="words">
        <%= gettext("0 · low below %{low} · %{high} and above concentrated · 10,000",
          low: Format.plain_decimal(@defaults.hhi.low, 0),
          high: Format.plain_decimal(@defaults.hhi.high, 0)
        ) %>
      </small>
    </article>
    """
  end

  attr(:risk, :map, required: true)

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the tab, the widget's on a dashboard"
  )

  attr(:rules, :any,
    default: :here,
    doc: "whose own rules the note leads to, as `Missing.own_rules/1` takes it"
  )

  @doc """
  The asset-class caps — none configured on the tab, so none to exceed —
  and the correlations of the largest positions behind a disclosure.
  """
  def caps(assigns) do
    ~H"""
    <%!-- The tab reads the lens with its shipped defaults, and caps are
         opt-in per request (FR9): no cap is ever configured here, so the
         section says so rather than rendering a list that can only be
         empty. The line that stays is an own rule (Sprint 46 V7). --%>
    <Missing.note ways={[Missing.own_rules(@rules)]}>
      <%= gettext("No cap configured — there is nothing to exceed.") %>
      <:more><%= gettext("A cap counts for one request to the API. A line that stays is an own rule.") %></:more>
    </Missing.note>

    <details class="perf-table-disclosure" id={@prefix <> "risk-correlations"}>
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= gettext("Show the correlations of the largest positions") %>
      </summary>
      <%!-- The closing act (board 11 part 3, F72): the line read beside
           the pairs says how many leading names they cover, from the
           answer, as the summary's basis line does. --%>
      <p class="hint" data-role="risk-correlations-basis">
        <%= if @risk.metrics.correlations.leading_names >= 2 do %>
          <%= ngettext(
            "Pearson correlation of daily returns over one year between the %{count} largest position, only on days both closed; at least %{required} shared observations per pair.",
            "Pearson correlation of daily returns over one year between the %{count} largest positions, only on days both closed; at least %{required} shared observations per pair.",
            @risk.metrics.correlations.leading_names,
            required: 60
          ) %>
        <% else %>
          <%= gettext("Pearson correlation of daily returns over one year, only on days both closed; at least %{required} shared observations per pair.",
            required: 60
          ) %>
        <% end %>
      </p>
      <Figures.entries
        id={@prefix <> "risk-correlation-pairs"}
        label={gettext("Correlations")}
        name_label={gettext("Pair")}
        entries={@risk.metrics.correlations.pairs}
        entry_id={&"#{&1.security_id_a}-#{&1.security_id_b}"}
        name={&name_of(@risk, &1.security_id_a)}
      >
        <:column :let={pair} label={gettext("Correlation")} lead>
          <%= if pair.value, do: Format.plain_decimal(pair.value, 2), else: gettext("not computable") %>
        </:column>
        <:column :let={pair} label={gettext("Observations")}><%= pair.observations %></:column>
        <:column :let={pair} label={gettext("Minimum")}><%= pair.required %></:column>
        <:note :let={pair}><%= gettext("with %{name}", name: name_of(@risk, pair.security_id_b)) %></:note>
      </Figures.entries>
      <p :if={@risk.metrics.correlations.excluded != []} class="hint">
        <%= gettext("Left out, no stored exchange-rate path: %{names}",
          names: Enum.map_join(@risk.metrics.correlations.excluded, ", ", &name_of(@risk, &1.security_id))
        ) %>
      </p>
    </details>
    """
  end

  # -- the widgets --------------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:scope_label, :string, default: nil)

  @doc """
  The widget „Risiko-Kennzahlen“: the metrics; at M the volatility
  with its basis, and the drawdown and the risk-adjusted return beside it.
  """
  def key_figures_widget(assigns) do
    assigns = assign(assigns, :window, @window)

    ~H"""
    <.frame
      kind="key_figures"
      item={@item}
      card={@card}
      scope_label={@scope_label}
      info={if match?(%{state: :ok}, @card), do: metrics_info(@card.risk), else: []}
    >
      <:body :let={%{risk: risk}}>
        <.metrics :if={@item.size != "M"} risk={risk} />
        <%!-- Sprint 39 R3 (ADR-0062's amendment of 2026-12-08, point 2,
             the content table's row „Risiko-Kennzahlen“ M; board
             ux-design-2026-12-10-sprint39/02, rule 3, „eine Zahl
             führt“): the volatility as the figure, its basis on the line,
             the maximum drawdown and the risk-adjusted return as
             companions, each in its slot, so the M stands on the lines its
             row neighbours share; three equal figures stood side by side
             before. Each refuses as the tab's card does: „not computable“,
             and on the line what the read had and needed. The dates, the
             correlations and the basis sentence are the Zeile's. --%>
        <Widget.short :if={@item.size == "M"} role="risk-m-volatility">
          <:figure>
            <Widget.figure size={:m}>
              <.metric
                metric={risk.metrics.volatility[@window]}
                value={&Format.percentage(&1.value)}
              />
            </Widget.figure>
          </:figure>
          <:line>
            <%= gettext("Volatility p. a. · daily returns · %{window}", window: gettext("1Y")) %><%= refusal(risk.metrics.volatility[@window]) %><%= refusal(risk.metrics.max_drawdown[@window], gettext("Max. drawdown")) %><%= undefined(risk.metrics.risk_adjusted_return[@window]) %>
          </:line>
          <:companion>
            <Figures.key_figures label={Widgets.title("key_figures")}>
              <:figure
                label={gettext("Max. drawdown")}
                tone={Format.displayed_percent_sign(risk.metrics.max_drawdown[@window].value)}
                role="risk-m-max-drawdown"
              >
                <.metric
                  metric={risk.metrics.max_drawdown[@window]}
                  value={&Format.signed_percentage(&1.value)}
                />
              </:figure>
              <:figure label={gettext("Risk-adjusted return")} role="risk-m-risk-adjusted-return">
                <%!-- A ratio without a unit, which no privacy mode hides. --%>
                <span data-figure="ratio"><.metric
                    metric={risk.metrics.risk_adjusted_return[@window]}
                    value={&Format.plain_decimal(&1.value, 2)}
                  /></span>
              </:figure>
            </Figures.key_figures>
          </:companion>
        </Widget.short>
      </:body>
    </.frame>
    """
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Größte Einzelpositionen“."
  def top_holdings_widget(assigns) do
    ~H"""
    <.frame
      kind="top_holdings"
      item={@item}
      card={@card}
      scope_label={@scope_label}
      info={[
        gettext(
          "Generic thresholds, not policy rules: the lens's shipped lines over each single name's weight on the steerable basis."
        )
      ]}
    >
      <:body :let={%{risk: risk, defaults: defaults}}>
        <.top_holdings
          risk={risk}
          defaults={defaults}
          table_id={"dashboard-top-holdings" <> @item.uid <> "-table"}
        />
      </:body>
    </.frame>
    """
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:scope_label, :string, default: nil)

  @doc """
  The widget „Klumpenrisiko“: the HHI. At S, at every width (Sprint 34 C2;
  the content table's S), the index as the figure, its band as the line and
  the band's track as the companion, without the scale's words.
  """
  def concentration_widget(assigns) do
    ~H"""
    <.frame
      kind="concentration"
      item={@item}
      card={@card}
      scope_label={@scope_label}
      info={[
        gettext(
          "The Herfindahl index of the single names' weights on the steerable basis, from 0 to 10,000, with the lens's bands."
        )
      ]}
    >
      <:body :let={%{risk: risk, defaults: defaults}}>
        <%!-- Without a name there is no concentration: an index of 0 would
             read „niedrig“ (Sprint 46 V7). --%>
        <.no_position :if={no_name?(risk)} />
        <Widget.short :if={@item.size == "S" and not no_name?(risk)} role="risk-hhi">
          <:figure>
            <Widget.figure size={:s}><span data-band={risk.hhi.band}><%= Format.plain_decimal(risk.hhi.value, 0) %></span></Widget.figure>
          </:figure>
          <:line><%= band_label(risk.hhi.band) %></:line>
          <:companion>
            <div class="risk-hhi__track" aria-hidden="true">
              <span class="risk-hhi__marker" style={"left: #{hhi_position(risk.hhi.value)}%"}></span>
            </div>
          </:companion>
        </Widget.short>
        <.hhi :if={@item.size != "S" and not no_name?(risk)} risk={risk} defaults={defaults} scale={true} />
      </:body>
    </.frame>
    """
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Anlageklassen-Obergrenzen“, with the correlations."
  def asset_class_limits_widget(assigns) do
    ~H"""
    <.frame
      kind="asset_class_limits"
      item={@item}
      card={@card}
      scope_label={@scope_label}
      info={[caps_info()]}
    >
      <:body :let={%{risk: risk}}>
        <.caps
          risk={risk}
          prefix={"dashboard-asset-class-limits" <> @item.uid <> "-"}
          rules={@item.scope}
        />
      </:body>
    </.frame>
    """
  end

  # The index is 0 only where no name has a value.
  defp no_name?(%{hhi: %{value: value}}), do: Decimal.equal?(value, 0)

  attr(:kind, :string, required: true)
  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:scope_label, :string, default: nil)
  attr(:info, :list, default: [], doc: "the ⓘ's lines")
  slot(:body, required: true)

  # The four widgets' one frame: the title, the ⓘ, the scope (no foot
  # link since Sprint 41 F4); the read's states, then the section.
  defp frame(assigns) do
    assigns =
      assign(
        assigns,
        :id,
        "dashboard-" <> String.replace(assigns.kind, "_", "-") <> assigns.item.uid
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title(@kind)}
      class="widget--single-form"
      scope_label={@scope_label}
    >
      <:info :for={line <- @info}><%= line %></:info>
      <:shared>
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role={"#{@kind}-skeleton"}></div>
        <p :if={@card == :error} class="hint" data-role={"#{@kind}-failed"}>
          <%= gettext("Couldn't load the risk figures.") %>
        </p>
        <p :if={@card == %{state: :none}} class="empty-state" data-role={"#{@kind}-none"}>
          <%= gettext("No portfolio yet — risk is measured over holdings, and there are none.") %>
        </p>
        <%= if match?(%{state: :ok}, @card), do: render_slot(@body, @card) %>
      </:shared>
    </Widget.frame>
    """
  end

  attr(:metric, :map, required: true)
  attr(:value, :any, required: true, doc: "the metric to its figure's text")

  # One figure: the metric's value; below its minimum „nicht berechenbar“, and
  # a dash where the read leaves it undefined, each with its reason on the
  # line (`metric_line/2`, at M `refusal/2` and `undefined/1`).
  defp metric(assigns) do
    ~H"""
    <%= cond do %>
      <% @metric.insufficient_data -> %><span class="stat-empty"><%= gettext("not computable") %></span>
      <% is_nil(@metric.value) -> %>—
      <% true -> %><%= @value.(@metric) %>
    <% end %>
    """
  end

  # The line under a figure of the section: what it is over, or why there is
  # none.
  defp metric_line(%{line: line}, _line_of), do: line

  defp metric_line(%{insufficient_data: true} = metric, _line_of),
    do: observations_of(metric.observations, metric.required)

  defp metric_line(%{value: nil}, _line_of), do: gettext("undefined — volatility is 0")
  defp metric_line(metric, line_of), do: line_of.(metric)

  defp volatility_line(metric) do
    ngettext(
      "1 year · %{count} observation · min. %{required}",
      "1 year · %{count} observations · min. %{required}",
      metric.observations,
      required: metric.required
    )
  end

  # #1343 (board 02 ④): a drawdown of exactly 0 is no episode; the payload
  # serves no dates for it.
  defp drawdown_line(%{peak_date: nil}), do: gettext("no decline in the period")

  defp drawdown_line(metric) do
    recovery =
      if metric.recovery_date,
        do: gettext("recovered %{date}", date: Format.date(metric.recovery_date)),
        else: gettext("not recovered")

    "#{Format.date(metric.peak_date)} → #{Format.date(metric.trough_date)} · #{recovery}"
  end

  defp ratio_line(metric) do
    rate = metric.risk_free_rate |> Decimal.mult(100) |> Format.plain_decimal(2)

    gettext("risk-free rate %{rate} · return per unit of risk", rate: Format.in_percent(rate))
  end

  # The matrix in one figure: the highest computed pair, or, when no pair
  # reached 60 shared observations, what the best-covered pair had.
  defp correlations(%{pairs: pairs}) do
    computed = Enum.filter(pairs, &(&1.value != nil))
    highest = Enum.max_by(computed, & &1.value, Decimal, fn -> nil end)
    best = Enum.max_by(pairs, & &1.observations, fn -> nil end)

    line =
      cond do
        highest ->
          ngettext(
            "highest of %{count} pair · 1 year",
            "highest of %{count} pairs · 1 year",
            length(computed)
          )

        best ->
          observations_of(best.observations, best.required)

        true ->
          gettext("fewer than two names")
      end

    %{value: highest && highest.value, insufficient_data: is_nil(highest), line: line}
  end

  # At M, what a refused volatility had and needed, after its basis on the
  # line; a refused drawdown's after it, named (Sprint 39 closing act: the
  # companion's cell holds its figure only, so its reason stands on the line).
  defp refusal(metric, name \\ nil)

  defp refusal(%{insufficient_data: true} = metric, name),
    do:
      " · " <>
        if(name, do: name <> " ", else: "") <>
        observations_of(metric.observations, metric.required)

  defp refusal(_metric, _name), do: ""

  # Why a risk-adjusted return over no volatility is a dash, there too.
  defp undefined(%{insufficient_data: false, value: nil}),
    do: " · " <> gettext("Risk-adjusted return") <> " " <> gettext("undefined — volatility is 0")

  defp undefined(_metric), do: ""

  @doc """
  "n of required observations": the noun follows the requirement, which is
  never one, so both English forms read the same; the catalogue still owns
  the plural (issue 636).
  """
  @spec observations_of(integer(), integer()) :: String.t()
  def observations_of(count, required) do
    ngettext(
      "%{count} of %{required} observations",
      "%{count} of %{required} observations",
      count,
      required: required
    )
  end

  defp asset_class_label(nil), do: "—"
  defp asset_class_label(code), do: AssetClasses.label(code)

  defp severity_class("hard"), do: "badge--danger"
  defp severity_class("warn"), do: "badge-warning"
  defp severity_class(_ok), do: "badge--neutral"

  # A word of its own for each colour: a single security has a second, upper
  # threshold, an ETF one (`Portfolixir.Portfolios.Risk`).
  defp severity_word("hard"), do: gettext("above the upper threshold")
  defp severity_word("warn"), do: gettext("above the threshold")
  defp severity_word(_ok), do: gettext("below the threshold")

  # The lens's own vocabulary, not a verdict: the threshold a weight is above,
  # or the one it is still below, in percent.
  defp threshold(%{asset_class: @etf}, defaults), do: defaults.etf.warn
  defp threshold(%{severity: "hard"}, defaults), do: defaults.stock.hard
  defp threshold(_warned_or_below, defaults), do: defaults.stock.warn

  defp band_label("low"), do: gettext("low")
  defp band_label("moderate"), do: gettext("moderate")
  defp band_label("concentrated"), do: gettext("concentrated")

  # 0–10000 onto the track's 0–100 %.
  defp hhi_position(value) do
    value
    |> Decimal.div(100)
    |> Decimal.min(Decimal.new(100))
    |> Decimal.round(1)
    |> Decimal.to_string()
  end

  defp name_of(risk, security_id) do
    case Enum.find(risk.top_holdings, &(&1.security_id == security_id)) do
      nil -> "##{security_id}"
      holding -> holding.security_name
    end
  end
end
