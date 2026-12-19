defmodule PortfolixirWeb.Dashboard.Widgets.PredictionCalibration do
  @moduledoc """
  The section widget „Kalibrierung“ `prediction_calibration` (Sprint 42
  P1; ADR-0055 §4; ADR-0062's amendment of 2026-12-13, point 2; board
  `ux-design-2026-12-13-sprint41/03`, „Kalibrierung“): the calibration
  report of Wealth's tab „Prognosen“, moved here from
  `PortfolixirWeb.PredictionsLive` so that one code path draws the
  section on the page (`summary/1` in its heading, `body/1` under it) and
  on a dashboard (`widget/1`).

  Its report is `Portfolixir.Predictions.calibration_report/2` for the
  author and the model, the read `GET /api/v1/predictions/calibration`
  answers: the Brier score ± its standard error beside the 0.25
  reference, the sharpness, the hit rate ± its standard error beside the
  mean stated probability, the resolved count with what is counted in no
  score; the bands by stated probability; the same block per author and
  per model. Its computation basis is the page's: the ⓘ's lines and the
  basis line under the cards.

  **The filters are the widget's own** (ADR-0062's amendment of
  2026-12-13, point 2): the author and model chips (`filters/1`, the bar
  the page shows above both its sections) stand in the widget, kept by
  the dashboard for the page's life by the item, never stored and not in
  the dashboard's address. A prediction belongs to no view and the report
  reads no period (ADR-0055 §4): the foot says so.

  It draws one form in every width class (ADR-0062's amendment of
  2026-12-13, point 1): its bands and its author and model table as rows
  under a tile of 440 px (`data-rows`), no phone rows of its own. The
  page keeps its phone rows under 560 px (`phone_rows`). **No verdict**: a
  score says how calls scored, not which to follow.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Input.Text
  alias Portfolixir.Predictions
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.StoredText

  # Every figure here is a ratio (a Brier score, its error and reference,
  # a sharpness, a band's bounds), a percentage or a count, so each stays
  # in the privacy mode (P1): `Format.plain_decimal/2`, never the masked
  # `Format.decimal/2`.
  @authors ~w(operator agent)
  # A model is stored at up to 100 characters (Prediction.model_max/0).
  @model_max 100

  # -- the filters ------------------------------------------------------------------

  @doc "The filters a widget or the page starts with: every author, every model."
  @spec no_filters() :: %{author: nil, model: nil}
  def no_filters, do: %{author: nil, model: nil}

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

  # -- the read -------------------------------------------------------------------

  @doc """
  The widget's read, in the dashboard's background task, and the page's:
  the report for the author and the model, and the models the chips
  offer. `%{state: :empty}` while no prediction is recorded.
  """
  @spec read(map()) :: map()
  def read(filters) do
    if Predictions.list_predictions(limit: 1) == [] do
      %{state: :empty}
    else
      %{
        state: :ok,
        report: Predictions.calibration_report(context_filters(filters)),
        models: Predictions.list_models()
      }
    end
  end

  @doc """
  What the section's ⓘ says: how each score is computed and what counts
  in none, the report's `computation_basis` in the page's words.
  """
  @spec info(map()) :: [String.t()]
  def info(report) do
    [
      gettext(
        "Brier score: the mean of (p − o)² over the resolved predictions, p the stated probability, o 1 for a hit and 0 otherwise. The reference %{reference} is the score of “always 50 %”.",
        reference: Format.plain_decimal(report.brier.reference, 2)
      ),
      gettext(
        "Standard error: the sample standard deviation of the squared errors, divided by √n; for the hit rate, that of the hits."
      ),
      gettext(
        "Sharpness: the mean of p − 0.50. Whoever always says 50 % is perfectly calibrated and says nothing."
      ),
      gettext(
        "Hit rate: hits divided by n, beside the mean stated probability, which a calibrated hit rate matches."
      ),
      gettext("Open and unresolved predictions count in no score; they are counted."),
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
    <span class="section-head__meta" data-role="prediction-calibration-summary"><%= if @lead do %>· <% end %><%= gettext("%{resolved} resolved · %{open} open · %{unresolved} not resolved",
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

  attr(:phone_rows, :boolean,
    default: true,
    doc: "the page's two-line rows under 560 px; a widget draws none"
  )

  @doc "The cards, the basis line, the bands and the groups."
  def body(assigns) do
    assigns = assign(assigns, :unresolved, unresolved(assigns.report.counts))

    ~H"""
    <div class="kpi-band__support prediction-kpis">
      <article class="stat stat--compact" data-role="prediction-brier">
        <span><%= gettext("Brier score") %></span>
        <strong>
          <%= Format.plain_decimal(@report.brier.score, 3) %><small class="value-suffix"> ± <%= Format.plain_decimal(@report.brier.standard_error, 3) %></small>
        </strong>
        <small class="stat__sub">
          <%= gettext("± standard error · reference %{reference} = always 50 % · lower is better",
            reference: Format.plain_decimal(@report.brier.reference, 2)
          ) %>
        </small>
      </article>
      <article class="stat stat--compact" data-role="prediction-sharpness">
        <span><%= gettext("Sharpness") %></span>
        <strong><%= Format.plain_decimal(@report.sharpness, 2) %></strong>
        <small class="stat__sub">
          <%= gettext("mean distance of the probability from 0.50 · 0 = always 50 %") %>
        </small>
      </article>
      <article class="stat stat--compact" data-role="prediction-hit-rate">
        <span><%= gettext("Hit rate") %></span>
        <strong>
          <%= Format.percent(@report.hit_rate.rate) %><small :if={@report.hit_rate.rate} class="value-suffix">%</small>
        </strong>
        <small class="stat__sub">
          <%= gettext("± %{se} pp standard error · mean stated %{mean}",
            se: Format.percent(@report.hit_rate.standard_error),
            mean: percent(@report.hit_rate.mean_probability)
          ) %>
        </small>
      </article>
      <article class="stat stat--compact" data-role="prediction-counts">
        <span><%= pgettext("prediction status", "Resolved") %></span>
        <strong><%= @report.counts.resolved %></strong>
        <small class="stat__sub">
          <%= gettext("%{open} open and %{unresolved} not resolved count in no score",
            open: @report.counts.open,
            unresolved: @unresolved
          ) %>
        </small>
      </article>
    </div>
    <p class="summary-basis" data-role="prediction-basis">
      <%= gettext(
        "Basis: every resolved prediction once, its probability and outcome as on the security's Predictions tab."
      ) %>
    </p>

    <.bands bands={@report.bands} minimum={@report.computation_basis.minimum_band_count} />
    <.groups prefix={@prefix} groups={@report.groups} phone_rows={@phone_rows} />
    """
  end

  attr(:bands, :list, required: true)
  attr(:minimum, :integer, required: true)

  # Board 02 ⑤ and judgment call 7 (Sprint 26): one sentence and a count
  # line while no band has the minimum; the table from the first band at
  # it, a band its row under a tile of 440 px.
  defp bands(assigns) do
    assigns = assign(assigns, :table?, Enum.any?(assigns.bands, &(&1.count >= assigns.minimum)))

    ~H"""
    <div class="prediction-bands" data-role="prediction-bands" data-state={if @table?, do: "table", else: "too_few"}>
      <div class="section-title"><h3><%= gettext("By probability") %></h3></div>
      <%= if @table? do %>
        <div class="data-table-wrapper">
          <%!-- `data-rows`: in a dashboard section under 440 px each band
               is a row (ADR-0062's amendment of 2026-12-13, point 1): the
               band and its hit rate on one line, its count and mean as
               pairs. --%>
          <table class="data-table prediction-bands-table" data-rows>
            <thead>
              <tr>
                <th><%= gettext("Band") %></th>
                <th class="num"><%= pgettext("prediction status", "Resolved") %></th>
                <th class="num"><%= gettext("Mean stated") %></th>
                <th class="num"><%= gettext("Hit rate") %></th>
              </tr>
            </thead>
            <tbody>
              <tr :for={band <- @bands}>
                <td><%= band_label(band) %></td>
                <td class="num" data-label={pgettext("prediction status", "Resolved")}><%= band.count %></td>
                <td class="num" data-label={gettext("Mean stated")}><%= percent(band.mean_probability) %></td>
                <td class="num" data-lead data-lead-label={gettext("Hit rate")}>
                  <%= if band.hit_rate == :too_few do %>
                    <span class="prediction-too-few">
                      <%= ngettext(
                        "too few · %{count} of %{minimum}",
                        "too few · %{count} of %{minimum}",
                        band.count,
                        minimum: @minimum
                      ) %>
                    </span>
                  <% else %>
                    <%= percent(band.hit_rate) %>
                  <% end %>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      <% else %>
        <p class="prediction-bands__why">
          <%= gettext(
            "A hit rate per band shows from %{minimum} resolved predictions in the band; none has reached %{minimum} yet. Until then the Brier score with its standard error carries the finding.",
            minimum: @minimum
          ) %>
        </p>
        <p class="summary-basis prediction-bands__counts">
          <%= gettext("Resolved per band:") %>
          <%= Enum.map_join(@bands, " · ", &"#{band_label(&1)}: #{&1.count}") %>
        </p>
      <% end %>
    </div>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:groups, :map, required: true)
  attr(:phone_rows, :boolean, required: true)

  # Board 02 ⑥ (Sprint 26): the operator, the agent over all its models,
  # then each model, indented; on the page's phone as two-line rows, in a
  # dashboard section under 440 px as the section's rows.
  defp groups(assigns) do
    assigns = assign(assigns, :rows, group_rows(assigns.groups))

    ~H"""
    <div class="prediction-groups" data-role="prediction-groups">
      <div class="section-title"><h3><%= gettext("By author and model") %></h3></div>
      <div class="data-table-wrapper" id={@prefix <> "prediction-groups-table-wrap"}>
        <%!-- `data-rows="wide"`: in a section under 820 px the author
             and the model on one line with the Brier score, the other
             columns as pairs; the seven columns need up to 655 px (the
             width walk, DejaVu Sans), more than a tile of two units. --%>
        <table class="data-table prediction-groups-table" id={@prefix <> "prediction-groups-table"} data-rows="wide">
          <thead>
            <tr>
              <th><%= gettext("Author") %></th>
              <th><%= gettext("Model") %></th>
              <th class="num"><%= pgettext("prediction status", "Resolved") %></th>
              <th class="num"><%= gettext("Brier score") %></th>
              <th class="num"><%= gettext("Sharpness") %></th>
              <th class="num"><%= gettext("Hit rate") %></th>
              <th class="num"><%= gettext("Mean stated") %></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={row <- @rows} class={row.model? && "prediction-groups__model"}>
              <td><%= row.author %></td>
              <%!-- `data-none`: the Operator has no model, a lone dash
                   the section's rows do not draw (DESIGN.md, 2026-12-16,
                   „A section in the narrow classes“, item 3). --%>
              <td data-label="" data-none={is_nil(row.model)}><%= row.model || "—" %></td>
              <td class="num" data-label={pgettext("prediction status", "Resolved")}><%= row.block.counts.resolved %></td>
              <td class="num" data-lead data-lead-label={gettext("Brier score")}><.with_error figure={Format.plain_decimal(row.block.brier.score, 3)} error={Format.plain_decimal(row.block.brier.standard_error, 3)} /></td>
              <td class="num" data-label={gettext("Sharpness")}><%= Format.plain_decimal(row.block.sharpness, 2) %></td>
              <td class="num" data-label={gettext("Hit rate")}><.with_error figure={percent(row.block.hit_rate.rate)} error={points(row.block.hit_rate.standard_error)} /></td>
              <td class="num" data-label={gettext("Mean stated")}><%= percent(row.block.hit_rate.mean_probability) %></td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul :if={@phone_rows} class="phone-rows" id={@prefix <> "prediction-groups-phone-rows"}>
        <li :for={row <- @rows} class="phone-row">
          <span class="phone-row__body">
            <span class="phone-row__name"><%= row.author %><%= if row.model? do %> · <%= row.model %><% end %></span>
            <span class="phone-row__ids">
              <%= ngettext(
                "%{count} resolved · sharpness %{sharpness} · mean stated %{mean}",
                "%{count} resolved · sharpness %{sharpness} · mean stated %{mean}",
                row.block.counts.resolved,
                sharpness: Format.plain_decimal(row.block.sharpness, 2),
                mean: percent(row.block.hit_rate.mean_probability)
              ) %>
            </span>
          </span>
          <span class="phone-row__figures">
            <span class="phone-row__figure"><%= brier(row.block) %></span>
            <span class="phone-row__figure2"><%= gettext("Hit rate") %> <%= hit_rate(row.block) %></span>
          </span>
        </li>
      </ul>
    </div>
    """
  end

  attr(:figure, :string, required: true)
  attr(:error, :string, required: true)

  # A figure and its standard error, each whole: where its column is
  # narrow (a section's tile of two units), „± error“ goes under it.
  defp with_error(assigns) do
    ~H"""
    <span class="prediction-figure"><%= @figure %></span> ±&nbsp;<span class="prediction-figure"><%= @error %></span>
    """
  end

  defp group_rows(groups) do
    operator =
      for group <- groups.author,
          group.author == :operator,
          do: %{author: gettext("Operator"), model: nil, model?: false, block: group}

    agent =
      for group <- groups.author,
          group.author == :agent,
          do: %{
            author: gettext("Agent"),
            model: gettext("all models"),
            model?: false,
            block: group
          }

    models =
      for group <- groups.model,
          is_binary(group.model),
          do: %{
            author: gettext("Agent"),
            model: StoredText.bdi(group.model),
            model?: true,
            block: group
          }

    operator ++ agent ++ models
  end

  # -- the widget ---------------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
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
          <.body prefix={@id <> "-"} report={@card.report} phone_rows={false} />
        <% end %>
      </:shared>
    </Widget.frame>
    """
  end

  @doc """
  The cue of both predictions widgets while the pressed filters' read runs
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

  defp brier(block),
    do:
      "#{Format.plain_decimal(block.brier.score, 3)} ± #{Format.plain_decimal(block.brier.standard_error, 3)}"

  # The standard error in percentage points, as the card's sub-line says it
  # (Sprint 26 closing act, the UAT persona: „50,0 % ± 50,0“ had no unit).
  defp hit_rate(block),
    do: "#{percent(block.hit_rate.rate)} ± #{points(block.hit_rate.standard_error)}"

  defp points(nil), do: "—"
  defp points(%Decimal{} = value), do: gettext("%{value} pp", value: Format.percent(value))

  @doc "A share as a percentage with its sign, „—“ for none."
  @spec percent(Decimal.t() | nil) :: String.t()
  def percent(nil), do: "—"
  def percent(%Decimal{} = value), do: Format.percent(value) <> " %"
end
