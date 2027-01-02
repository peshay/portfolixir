defmodule PortfolixirWeb.Dashboard.Widgets.PredictionCalibration do
  @moduledoc """
  The section widget „Kalibrierung“ `prediction_calibration` (Sprint 42
  P1; ADR-0055 §4; ADR-0062's amendment of 2026-12-13, point 2; board
  `ux-design-2026-12-13-sprint41/03`, „Kalibrierung“): the calibration
  report of the page „Prognosen“, moved here from
  `PortfolixirWeb.PredictionsLive` so that one code path draws the
  section on the page (`summary/1` in its heading, `body/1` under it) and
  on a dashboard (`widget/1`).

  Its report is `Portfolixir.Predictions.calibration_report/2`'s for the
  author and the model, the read `GET /api/v1/predictions/calibration`
  answers, computed from the calls the list shows
  (`PortfolixirWeb.Dashboard.Widgets.PredictionRead`): the Brier score ± its
  standard error, the sharpness, the hit rate ± its standard error and the
  mean stated probability under it, the resolved count; the bands by stated
  probability; the same block per author and per model. Its computation basis
  is the page's: the ⓘ's lines, which say what each figure is and what it is
  held against, and the basis line under the figures.

  **The filters are the widget's own** (ADR-0062's amendment of
  2026-12-13, point 2): the author and model chips (`filters/1`, the bar
  the page shows above both its sections) stand in the widget, kept by
  the dashboard for the page's life by the item, never stored and not in
  the dashboard's address. A prediction belongs to no view and the report
  reads no period (ADR-0055 §4): the foot says so.

  The figures stand two by two (`Figures.key_figures/1`), a band and a model
  each an entry of a list (`Figures.entries/1`; ADR-0062's third amendment of
  2027-01-01), a table from 600 px, on a page as on a dashboard. A model's
  standard errors stand in its opened entry. **No verdict**: a score says how
  calls scored, not which to follow.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Input.Text
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  # Every figure here is a ratio (a Brier score, its error and reference,
  # a sharpness, a band's bounds), a percentage or a count, so each stays
  # in the privacy mode (P1): `Format.plain_decimal/2`, never the masked
  # `Format.decimal/2`.
  @authors ~w(operator agent)
  # A model is stored at up to 100 characters (`Prediction.changeset/3`).
  @model_max 100

  # -- the filters ------------------------------------------------------------------

  @doc """
  An author as the filter takes it: `"operator"` or `"agent"`, matched as
  text and handed on as text (the context turns it into its atom, so no
  atom is made here); anything else is no author filter.
  """
  @spec author(term()) :: String.t() | nil
  def author(value) when is_binary(value), do: if(value in @authors, do: value)
  def author(_value), do: nil

  @doc """
  A model as the filter takes it: a text a stored model can be
  (`Input.Text`'s rule, which the model was stored under): valid UTF-8, no
  control or invisible character, at most the stored length. Anything
  else, such as `%00`, which the database refuses in a query, filters
  nothing.
  """
  @spec model(term()) :: String.t() | nil
  def model(value) when is_binary(value) and value != "" do
    if Text.check(value, max: @model_max) == :ok, do: value
  end

  def model(_value), do: nil

  @doc "The filters as the context's keyword list, the unset ones left out."
  @spec context_filters(map()) :: keyword()
  def context_filters(filters) do
    Enum.reject([author: filters.author, model: filters.model], fn {_key, value} ->
      is_nil(value)
    end)
  end

  # -- the section's words -------------------------------------------------------

  @doc """
  What the section's ⓘ says: how each score is computed and what counts
  in none, the report's `computation_basis` in the page's words.
  """
  @spec info(map()) :: [String.t()]
  def info(report) do
    [
      gettext(
        "Brier score: the mean of (p − o)² over the resolved predictions, p the stated probability, o 1 for a hit and 0 otherwise. The reference %{reference} is the score of “always 50%”.",
        reference: Format.plain_decimal(report.brier.reference, 2)
      ) <> " " <> gettext("Lower is better."),
      gettext(
        "Standard error: the sample standard deviation of the squared errors, divided by √n; for the hit rate, that of the hits."
      ),
      gettext(
        "Sharpness: the mean of p − 0.50. Whoever always says 50% is perfectly calibrated and says nothing."
      ),
      gettext(
        "Hit rate: hits divided by n, beside the mean stated probability, which a calibrated hit rate matches."
      ),
      gettext("Open and unresolved predictions count in no score; they are counted."),
      gettext(
        "A band shows a hit rate from %{minimum} resolved predictions in it, and “too few” under that.",
        minimum: report.computation_basis.minimum_band_count
      ),
      gettext(
        "Resolved as on a security's Predictions tab; price return only, closes at most %{days} days old.",
        days: report.computation_basis.staleness_days
      )
    ]
  end

  attr(:id, :string, required: true, doc: "the bar's id")

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  attr(:filters, :map, required: true)
  attr(:models, :list, required: true)

  attr(:target, :map,
    default: nil,
    doc: "nil on the page (its events and its address), `%{kind:, item:}` on a dashboard"
  )

  attr(:class, :any, default: nil)

  @doc """
  The author and model chips (board 02 ② of Sprint 26; issue 1435's bar of
  labelled controls): toggles, so each carries aria-pressed (UX-DR7). On
  the page they filter both sections and live in its address; on a
  dashboard they are a widget's own. A click on the pressed model clears
  it.
  """
  def filters(assigns) do
    ~H"""
    <ControlBar.bar
      id={@id}
      class={["prediction-filters", @class]}
      fold={:always}
      role="group"
      aria-label={gettext("Filter the predictions")}
    >
      <:group label={gettext("Author")} label_id={@prefix <> "prediction-family-author"}>
        <span class="filter-chips" role="group" aria-labelledby={@prefix <> "prediction-family-author"}>
          <button
            :for={{value, label} <- [{nil, gettext("All")}, {"operator", gettext("Operator")}, {"agent", gettext("Agent")}]}
            type="button"
            id={@prefix <> "prediction-chip-author-#{value || "all"}"}
            class={["filter-chip", @filters.author == value && "is-active"]}
            aria-pressed={to_string(@filters.author == value)}
            {click(@target, "author", value || "")}
          >
            <%= label %>
          </button>
        </span>
      </:group>
      <:group :if={@models != []} label={gettext("Model")} label_id={@prefix <> "prediction-family-model"}>
        <span class="filter-chips" role="group" aria-labelledby={@prefix <> "prediction-family-model"}>
          <button
            :for={{model, index} <- Enum.with_index(@models)}
            type="button"
            id={@prefix <> "prediction-chip-model-#{chip_id(model, index)}"}
            class={["filter-chip", @filters.model == model && "is-active"]}
            aria-pressed={to_string(@filters.model == model)}
            {click(@target, "model", model)}
          >
            <bdi><%= model %></bdi>
          </button>
        </span>
      </:group>
    </ControlBar.bar>
    """
  end

  @doc """
  A chip's click: on the page its own event (`filter_author`,
  `filter_model`, `filter_status`) with the value under the field's name;
  on a dashboard `prediction_filter`, naming the widget by its kind and id
  suffix, the field and the value, the value as `phx-value-choice`: a
  button's `phx-value-value` is overwritten by its own DOM value, the
  empty string, before LiveView's client sends the event
  (test/invariants/phx_value_value_test.exs; Sprint 42 closing act,
  lens 2 F1). The page's key is named per field, never built from it, so
  no field can make it `phx-value-value`, and a field outside the three
  matches no clause (Sprint 42 closing act, lens 3 F5).
  """
  @spec click(map() | nil, String.t(), String.t()) :: [{String.t(), String.t()}]
  def click(nil, "author", value), do: page_click("filter_author", "phx-value-author", value)
  def click(nil, "model", value), do: page_click("filter_model", "phx-value-model", value)
  def click(nil, "status", value), do: page_click("filter_status", "phx-value-status", value)

  def click(%{kind: kind, item: item}, field, value),
    do: [
      {"phx-click", "prediction_filter"},
      {"phx-value-kind", kind},
      {"phx-value-item", item},
      {"phx-value-field", field},
      {"phx-value-choice", value}
    ]

  defp page_click(event, key, value), do: [{"phx-click", event}, {key, value}]

  # A model is the agent's free text; an id carries it only when it is
  # plain, otherwise its position.
  defp chip_id(model, index) do
    if Regex.match?(~r/\A[A-Za-z0-9._-]{1,64}\z/, model), do: model, else: "n#{index}"
  end

  # -- the section ------------------------------------------------------------------

  attr(:report, :map, required: true)

  attr(:lead, :boolean,
    default: true,
    doc:
      "the leading „·“ that follows the title on the page's head; a widget, whose title stands in its frame's head, draws the line without it"
  )

  @doc "The counts: resolved, open, not resolved."
  def summary(assigns) do
    ~H"""
    <span class="section-head__meta" data-role="prediction-calibration-summary" data-figures="words"><%= if @lead do %>· <% end %><%= gettext("%{resolved} resolved · %{open} open · %{unresolved} not resolved",
        resolved: @report.counts.resolved,
        open: @report.counts.open,
        unresolved: unresolved(@report.counts)
      ) %></span>
    """
  end

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  attr(:report, :map, required: true)

  @doc "The four figures, the basis line, the bands and the groups."
  def body(assigns) do
    ~H"""
    <Figures.key_figures label={gettext("Calibration")} data-role="prediction-figures">
      <:figure label={gettext("Brier score")}>
        <.with_error figure={Format.plain_decimal(@report.brier.score, 3)} error={Format.plain_decimal(@report.brier.standard_error, 3)} />
      </:figure>
      <:figure label={gettext("Sharpness")}><%= Format.plain_decimal(@report.sharpness, 2) %></:figure>
      <:figure
        label={gettext("Hit rate")}
        line={gettext("mean stated %{mean}", mean: Format.percentage(@report.hit_rate.mean_probability))}
      >
        <.with_error figure={Format.percentage(@report.hit_rate.rate)} error={Format.points(@report.hit_rate.standard_error)} />
      </:figure>
      <:figure label={pgettext("prediction status", "Resolved")}><%= Format.count(@report.counts.resolved) %></:figure>
    </Figures.key_figures>
    <p class="summary-basis" data-role="prediction-basis">
      <%= gettext(
        "Basis: every resolved prediction once, its probability and outcome as on the security's Predictions tab."
      ) %>
    </p>

    <.bands prefix={@prefix} bands={@report.bands} minimum={@report.computation_basis.minimum_band_count} />
    <.groups prefix={@prefix} groups={@report.groups} />
    """
  end

  attr(:figure, :string, required: true)
  attr(:error, :string, required: true)

  # A figure with its standard error, smaller beside it.
  defp with_error(assigns) do
    ~H"""
    <%= @figure %> <small class="value-suffix">± <%= @error %></small>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:bands, :list, required: true)
  attr(:minimum, :integer, required: true)

  # Board 02 ⑤ and judgment call 7 (Sprint 26): while no band has the minimum
  # one sentence says why none has a hit rate, over the counts; from the first
  # band at it the hit rates, a band under it „too few“.
  defp bands(assigns) do
    assigns = assign(assigns, :rated?, Enum.any?(assigns.bands, &(&1.count >= assigns.minimum)))

    ~H"""
    <div class="prediction-bands" data-role="prediction-bands" data-state={if @rated?, do: "table", else: "too_few"}>
      <div class="section-title"><h3><%= gettext("By probability") %></h3></div>
      <p :if={!@rated?} class="prediction-bands__why" data-figures="words">
        <%= gettext(
          "A hit rate per band shows from %{minimum} resolved predictions in the band; none has reached %{minimum} yet. Until then the Brier score with its standard error carries the finding.",
          minimum: @minimum
        ) %>
      </p>
      <Figures.entries
        id={@prefix <> "prediction-bands"}
        label={gettext("By probability")}
        name_label={gettext("Band")}
        entries={@bands}
        entry_id={&String.replace(Decimal.to_string(&1.from), ".", "-")}
        name={&band_label/1}
      >
        <:column :let={band} :if={@rated?} label={Format.head(gettext("Hit rate"), :percent)} lead>
          <span :if={band.hit_rate == :too_few} class="prediction-too-few"><%= gettext("too few") %></span><%= if band.hit_rate != :too_few, do: Format.percent(band.hit_rate) %>
        </:column>
        <:column :let={band} label={pgettext("prediction status", "Resolved")}><%= Format.count(band.count) %></:column>
        <:column :let={band} label={Format.head(gettext("Mean stated"), :percent)}><%= Format.percent(band.mean_probability) %></:column>
      </Figures.entries>
    </div>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:groups, :map, required: true)

  # Board 02 ⑥ (Sprint 26): the operator, the agent over all its models,
  # then each model.
  defp groups(assigns) do
    assigns = assign(assigns, :rows, group_rows(assigns.groups))

    ~H"""
    <div class="prediction-groups" data-role="prediction-groups">
      <div class="section-title"><h3><%= gettext("By author and model") %></h3></div>
      <Figures.entries
        id={@prefix <> "prediction-groups"}
        label={gettext("By author and model")}
        name_label={gettext("Author") <> " · " <> gettext("Model")}
        entries={@rows}
        entry_id={& &1.id}
        name={& &1.name}
      >
        <:column :let={row} label={gettext("Brier score")} lead><%= Format.plain_decimal(row.block.brier.score, 3) %></:column>
        <:column :let={row} label={gettext("Sharpness")}><%= Format.plain_decimal(row.block.sharpness, 2) %></:column>
        <:column :let={row} label={Format.head(gettext("Hit rate"), :percent)}><%= Format.percent(row.block.hit_rate.rate) %></:column>
        <:column :let={row} label={Format.head(gettext("Mean stated"), :percent)}><%= Format.percent(row.block.hit_rate.mean_probability) %></:column>
        <:column :let={row} label={pgettext("prediction status", "Resolved")}><%= Format.count(row.block.counts.resolved) %></:column>
        <:detail :let={row}>
          <Figures.facts>
            <:fact label={gettext("Standard error of the Brier score")}><%= Format.plain_decimal(row.block.brier.standard_error, 3) %></:fact>
            <:fact label={Format.head(gettext("Standard error of the hit rate"), :points)}><%= Format.percent(row.block.hit_rate.standard_error) %></:fact>
          </Figures.facts>
        </:detail>
      </Figures.entries>
    </div>
    """
  end

  defp group_rows(groups) do
    operator =
      for group <- groups.author,
          group.author == :operator,
          do: %{id: "operator", name: gettext("Operator"), block: group}

    agent =
      for group <- groups.author,
          group.author == :agent,
          do: %{
            id: "agent",
            name: gettext("Agent") <> " · " <> gettext("all models"),
            block: group
          }

    models =
      for {group, index} <- Enum.with_index(groups.model),
          is_binary(group.model),
          do: %{id: "model-" <> chip_id(group.model, index), name: group.model, block: group}

    operator ++ agent ++ models
  end

  # -- the widget ---------------------------------------------------------------------

  attr(:item, :map, required: true)

  attr(:card, :any,
    required: true,
    doc: "nil while the read runs, :error, or `PredictionRead.read/1`'s answer"
  )

  attr(:filters, :map, required: true, doc: "the widget's own author and model")

  attr(:reading, :boolean,
    default: false,
    doc:
      "the card is the answer for the filters drawn before, kept while the pressed filters' read runs (`reading/1`)"
  )

  @doc """
  The widget „Kalibrierung“: the page's report under the widget's own
  author and model chips; its foot says it reads every security and no
  view, and leads nowhere. While a pressed chip's read runs it keeps the
  report it drew, busy and dimmed, and says it is loading.
  """
  def widget(assigns) do
    assigns = assign(assigns, :id, "dashboard-prediction-calibration" <> assigns.item.uid)

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("prediction_calibration")}
      class="widget--single-form"
      scope_label={no_view_label()}
      aria-busy={@reading && "true"}
    >
      <:info :for={line <- if(match?(%{state: :ok}, @card), do: info(@card.report), else: [])}><%= line %></:info>
      <:controls>
        <div :if={match?(%{state: :ok}, @card)} class="prediction-widget-filters">
          <.filters
            id={@id <> "-prediction-filters"}
            prefix={@id <> "-"}
            filters={@filters}
            models={@card.models}
            target={%{kind: "prediction_calibration", item: @item.uid}}
          />
        </div>
      </:controls>
      <:shared>
        <.reading :if={@reading} />
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="prediction-calibration-skeleton"></div>
        <p :if={@card == :error} class="hint" data-role="prediction-calibration-failed">
          <%= gettext("Couldn't load the predictions.") %>
        </p>
        <.empty :if={@card == %{state: :empty}} />
        <%= if match?(%{state: :ok}, @card) do %>
          <p class="widget-prediction-calibration__summary"><.summary report={@card.report} lead={false} /></p>
          <.body prefix={@id <> "-"} report={@card.report} />
        <% end %>
      </:shared>
    </Widget.frame>
    """
  end

  @doc """
  The cue of both predictions widgets, and of the page, while the pressed filters' read runs
  (Sprint 42 closing act, lens 1 F1): the figures under it are the
  previous filters' (the pending treatment, `.stale-value`, dims them),
  so the chips, pressed as the operator pressed them, never label them
  unsaid. Real text, as the shipped `.recomputing-cue` asks.
  """
  def reading(assigns) do
    ~H"""
    <p class="recomputing-cue prediction-reading" role="status" data-role="prediction-reading">
      <span class="spinner"></span><%= gettext("figures of the previous filter · loading") %>
    </p>
    """
  end

  @doc "The foot of both predictions widgets: every security, no view (ADR-0055 §4)."
  @spec no_view_label() :: String.t()
  def no_view_label, do: gettext("all securities · independent of the view")

  @doc "While no prediction is recorded: the page's words."
  def empty(assigns) do
    ~H"""
    <p class="empty-state" data-role="predictions-empty">
      <%= gettext("No prediction is recorded yet.") %>
      <%= gettext("Predictions are recorded over the API or MCP.") %>
    </p>
    """
  end

  # -- helpers moved from the page (Sprint 42 P1) -------------------------------------

  @doc "The predictions counted in no score: unresolved, by every reason."
  @spec unresolved(map()) :: non_neg_integer()
  def unresolved(counts), do: counts.unresolved |> Map.values() |> Enum.sum()

  defp band_label(band),
    do: "#{Format.plain_decimal(band.from, 2)}–#{Format.plain_decimal(band.to, 2)}"

  @doc "A share as a percentage with its sign, „—“ for none."
  @spec percent(Decimal.t() | nil) :: String.t()
  def percent(nil), do: "—"
  def percent(%Decimal{} = value), do: Format.percentage(value)
end
