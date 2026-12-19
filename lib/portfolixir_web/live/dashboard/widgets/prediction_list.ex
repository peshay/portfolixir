defmodule PortfolixirWeb.Dashboard.Widgets.PredictionList do
  @moduledoc """
  The section widget „Alle Prognosen“ `prediction_list` (Sprint 42 P1;
  ADR-0055 §5; ADR-0062's amendment of 2026-12-13, point 2, and of
  2026-12-17, point 4; board `ux-design-2026-12-17-sprint42/01` ①,
  variant A): the list of Wealth's tab „Prognosen“, moved here from
  `PortfolixirWeb.PredictionsLive` so that one code path draws it on the
  page (`status_chips/1` and `table/1` under the section's head) and on a
  dashboard (`widget/1`).

  Its rows are `Portfolixir.Predictions.list_with_resolution/2` for the
  author and the model, the read `GET /api/v1/predictions` answers,
  newest first: the day made and the author, the security (a link to its
  Predictions tab) and the claim, the probability, the status (an
  unresolved call with its reason) and the excess once resolved. The
  status chips count All, Open, Due, Resolved and Not resolved over the
  same rows, and a status narrows them as the read's `status` does; Due
  is the read's `due_before` today, open calls whose day has come
  (`select/3`). One read per author and model: a status switch redraws
  without reading again.

  **The filters are the widget's own** (the amendment of 2026-12-17,
  point 4): the status, the author and the model, kept by the dashboard
  for the page's life by the item, never stored. On the page the author
  and the model are its one bar above both sections, and all three are in
  its address.

  It draws one form in every width class (ADR-0062's amendment of
  2026-12-13, point 1): under a tile of 440 px each call is a row
  (`data-rows`): the security, its claim under it, and the probability on
  the first line; the day made and the author, the status and the excess
  as pairs, in the page's column order. Its chips wrap. The page keeps its
  phone rows under 560 px (`phone_rows`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Predictions
  alias Portfolixir.Predictions.Prediction
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PredictionLabel

  @statuses ~w(open due resolved unresolved)

  # -- the filters ------------------------------------------------------------------

  @doc "The filters a widget or the page starts with: every status, author and model."
  @spec no_filters() :: %{status: nil, author: nil, model: nil}
  def no_filters, do: %{status: nil, author: nil, model: nil}

  @doc """
  A status as the filter takes it, matched as text: `open`, `due`,
  `resolved` or `unresolved`; anything else is no status filter.
  """
  @spec status(term()) :: String.t() | nil
  def status(value) when is_binary(value), do: if(value in @statuses, do: value)
  def status(_value), do: nil

  # -- the read -------------------------------------------------------------------

  @doc """
  The widget's read, in the dashboard's background task, and the page's:
  every prediction for the author and the model with its resolution,
  newest first, the counts the status chips show, the models the chips
  offer and today. `%{state: :empty}` while no prediction is recorded.
  """
  @spec read(map()) :: map()
  def read(filters) do
    if Predictions.list_predictions(limit: 1) == [] do
      %{state: :empty}
    else
      today = Clock.today()
      entries = Predictions.list_with_resolution(PredictionCalibration.context_filters(filters))

      %{
        state: :ok,
        entries: entries,
        counts: counts(entries, today),
        models: Predictions.list_models(),
        today: today
      }
    end
  end

  # The chips' counts over the read's rows: the calibration report's
  # (`Portfolixir.Predictions.Calibration`) total, open, resolved and not
  # resolved, and the due query's.
  defp counts(entries, today) do
    %{
      total: length(entries),
      open: Enum.count(entries, &(&1.resolution.status == :open)),
      due: Enum.count(entries, &due?(&1, today)),
      resolved: Enum.count(entries, &(&1.resolution.status == :resolved)),
      unresolved: Enum.count(entries, &(&1.resolution.status == :unresolved))
    }
  end

  @doc """
  The rows a status keeps, as the read's `status` keeps them
  (`list_with_resolution/2`): `nil` every row; `open`, `resolved`,
  `unresolved` by the resolution's status; `due` the due query
  (`due_before` today), an open call whose `resolves_on` is on or before
  today.
  """
  @spec select([map()], String.t() | nil, Date.t()) :: [map()]
  def select(entries, nil, _today), do: entries
  def select(entries, "due", today), do: Enum.filter(entries, &due?(&1, today))
  def select(entries, "open", _today), do: Enum.filter(entries, &(&1.resolution.status == :open))

  def select(entries, "resolved", _today),
    do: Enum.filter(entries, &(&1.resolution.status == :resolved))

  def select(entries, "unresolved", _today),
    do: Enum.filter(entries, &(&1.resolution.status == :unresolved))

  defp due?(%{prediction: prediction, resolution: resolution}, today),
    do: resolution.status == :open and Date.compare(prediction.resolves_on, today) != :gt

  # -- the list -------------------------------------------------------------------

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  attr(:counts, :map, required: true)
  attr(:status, :string, default: nil)

  attr(:target, :map,
    default: nil,
    doc: "nil on the page (its event and its address), `%{kind:, item:}` on a dashboard"
  )

  @doc """
  The status chips (board 02 ⑦ of Sprint 26; board 01 ① A of Sprint 42):
  All, Open, Due, Resolved and Not resolved, each with its count; a
  toggle, so each carries aria-pressed.
  """
  def status_chips(assigns) do
    assigns =
      assign(assigns, :chips, [
        {nil, gettext("All"), assigns.counts.total},
        {"open", pgettext("prediction status", "Open"), assigns.counts.open},
        {"due", gettext("Due"), assigns.counts.due},
        {"resolved", pgettext("prediction status", "Resolved"), assigns.counts.resolved},
        {"unresolved", gettext("Not resolved"), assigns.counts.unresolved}
      ])

    ~H"""
    <div
      id={@prefix <> "prediction-status-chips"}
      class="filter-chips"
      role="group"
      aria-label={gettext("Filter by status")}
      data-role="prediction-status-chips"
    >
      <button
        :for={{value, label, count} <- @chips}
        type="button"
        id={@prefix <> "prediction-chip-status-#{value || "all"}"}
        class={["filter-chip", @status == value && "is-active"]}
        aria-pressed={to_string(@status == value)}
        {PredictionCalibration.click(@target, "status", value || "")}
      >
        <%= label %><span class="filter-chip__count"><%= count %></span>
      </button>
    </div>
    """
  end

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  attr(:entries, :list, required: true)
  attr(:today, Date, required: true)

  attr(:phone_rows, :boolean,
    default: true,
    doc: "the page's two-line rows under 560 px; a widget draws none"
  )

  @doc """
  The rows: every call newest first, or „No prediction matches this
  filter.“ without one.
  """
  def table(assigns) do
    ~H"""
    <%= if @entries == [] do %>
      <p class="empty-state" data-role="prediction-list-none"><%= gettext("No prediction matches this filter.") %></p>
    <% else %>
      <div class="data-table-wrapper" id={@prefix <> "prediction-list-table-wrap"}>
        <%!-- `data-rows="wide"`: in a dashboard section under 820 px each
             call is a row (ADR-0062's amendment of 2026-12-13, point 1;
             board 01 ① A of Sprint 42): the security (`data-name`) with
             its claim and the probability (`data-lead`) on the first
             line, the day made and the author, the status and the excess
             as pairs, in the table's column order. Under 820 px, not
             440: with its status pill whole the five columns need up to
             625 px (Inter, „offen · wartet auf den Schlusskurs“), more
             than a 700 px window's tile (the S42 closing act, lens 4
             F2). --%>
        <table class="data-table prediction-list-table" id={@prefix <> "prediction-list-table"} data-rows="wide">
          <thead>
            <tr>
              <th><%= gettext("Made · author") %></th>
              <th class="cell-name"><%= gettext("Security · claim") %></th>
              <th class="num"><%= gettext("Prob.") %></th>
              <th><%= gettext("State") %></th>
              <th class="num"><%= gettext("Excess") %></th>
            </tr>
          </thead>
          <tbody>
            <.row
              :for={entry <- @entries}
              prediction={entry.prediction}
              resolution={entry.resolution}
              state={PredictionLabel.state(entry.prediction, entry.resolution, @today)}
              today={@today}
            />
          </tbody>
        </table>
      </div>
      <ul :if={@phone_rows} class="phone-rows" id={@prefix <> "prediction-list-phone-rows"}>
        <.phone_row
          :for={entry <- @entries}
          prediction={entry.prediction}
          resolution={entry.resolution}
          state={PredictionLabel.state(entry.prediction, entry.resolution, @today)}
          today={@today}
        />
      </ul>
    <% end %>
    """
  end

  attr(:prediction, :map, required: true)
  attr(:resolution, :map, required: true)
  attr(:state, :atom, required: true)
  attr(:today, Date, required: true)

  defp row(assigns) do
    ~H"""
    <tr data-role="prediction-row" data-prediction-id={@prediction.id} data-state={@state}>
      <td data-label={gettext("Made")}>
        <%= Format.date(Prediction.made_on(@prediction)) %>
        <span class="policy-rule__words"><%= PredictionLabel.author(@prediction) %></span>
      </td>
      <td class="cell-name" data-name>
        <a href={security_href(@prediction)}><bdi><%= @prediction.security.name %></bdi></a>
        <span class="policy-rule__words"><%= PredictionLabel.claim(@prediction) %></span>
      </td>
      <td class="num" data-lead><%= PredictionLabel.probability(@prediction) %></td>
      <td data-label="">
        <span class={PredictionLabel.badge_class(@state)} data-role="prediction-status">
          <%= PredictionLabel.status(@state, @prediction, @today) %>
        </span>
        <span :if={@state == :unresolved} class="policy-rule__reason">
          <%= PredictionLabel.reason(@resolution.reason) %>
        </span>
      </td>
      <%= if @state in [:hit, :miss] do %>
        <td class="num" data-label={gettext("Excess")}>
          <%!-- No sign colour, as on the security's tab: the badge beside
               it says the outcome (Sprint 26 closing act, board 02 call 5
               flipped). --%>
          <span data-role="prediction-excess"><%= PredictionLabel.excess(@resolution.excess) %></span>
        </td>
      <% else %>
        <td class="num" data-label={gettext("Excess")} data-none>—</td>
      <% end %>
    </tr>
    """
  end

  # Under 560 px on the page (UX-DR27): the security over the claim and the
  # made line; the figure is the excess once resolved, else the days left;
  # its second line names the status.
  defp phone_row(assigns) do
    ~H"""
    <li class="phone-row" data-prediction-id={@prediction.id} data-state={@state}>
      <span class="phone-row__body">
        <a class="phone-row__name phone-row__target" href={security_href(@prediction)}>
          <bdi><%= @prediction.security.name %></bdi>
        </a>
        <span class="phone-row__ids">
          <span><%= PredictionLabel.claim(@prediction) %> · <%= PredictionLabel.probability(@prediction) %></span>
        </span>
        <span class="phone-row__ids">
          <%= Format.date(Prediction.made_on(@prediction)) %> · <%= PredictionLabel.author(@prediction) %>
        </span>
      </span>
      <span class="phone-row__figures">
        <span class="phone-row__figure">
          <%= cond do %>
            <% @state in [:hit, :miss] -> %>
              <span data-role="prediction-excess"><%= PredictionLabel.excess(@resolution.excess) %></span>
            <% @state == :open -> %>
              <%= ngettext("%{count} day left", "%{count} days left", Date.diff(@prediction.resolves_on, @today)) %>
            <% true -> %>
              —
          <% end %>
        </span>
        <span class="phone-row__figure2"><%= phone_status(@state, @resolution) %></span>
      </span>
    </li>
    """
  end

  defp phone_status(:hit, _resolution), do: gettext("hit")
  defp phone_status(:miss, _resolution), do: gettext("missed")
  defp phone_status(:unresolved, resolution), do: PredictionLabel.reason(resolution.reason)
  defp phone_status(:waiting, _resolution), do: gettext("waiting for the close")
  defp phone_status(:open, _resolution), do: pgettext("prediction status", "open")

  # A row keeps its link to its security (ADR-0062's addition of
  # 2026-12-15, point 7): its Predictions tab.
  defp security_href(prediction), do: "/securities/#{prediction.security_id}?tab=predictions"

  # -- the widget ---------------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:filters, :map, required: true, doc: "the widget's own status, author and model")

  attr(:reading, :boolean,
    default: false,
    doc:
      "the card is the answer for the author and model drawn before, kept while the pressed filters' read runs (`PredictionCalibration.reading/1`)"
  )

  @doc """
  The widget „Alle Prognosen“: the status chips and the author and model
  chips over the rows; its foot says it reads every security and no view,
  and leads nowhere.
  """
  def widget(assigns) do
    assigns = assign(assigns, :id, "dashboard-prediction-list" <> assigns.item.uid)

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("prediction_list")}
      class="widget--single-form"
      scope_label={PredictionCalibration.no_view_label()}
      aria-busy={@reading && "true"}
    >
      <:info>
        <%= gettext(
          "The predictions of GET /api/v1/predictions, newest first, each resolved at read from stored closes: open, resolved as a hit or a miss with its excess over the benchmark, or not resolved with its reason. Due: open, its day on or before today."
        ) %>
      </:info>
      <:controls>
        <div :if={match?(%{state: :ok}, @card)} class="prediction-widget-filters">
          <.status_chips
            prefix={@id <> "-"}
            counts={@card.counts}
            status={@filters.status}
            target={%{kind: "prediction_list", item: @item.uid}}
          />
          <PredictionCalibration.filters
            id={@id <> "-prediction-filters"}
            prefix={@id <> "-"}
            filters={@filters}
            models={@card.models}
            target={%{kind: "prediction_list", item: @item.uid}}
          />
        </div>
      </:controls>
      <:shared>
        <PredictionCalibration.reading :if={@reading} />
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="prediction-list-skeleton"></div>
        <p :if={@card == :error} class="hint" data-role="prediction-list-failed">
          <%= gettext("Couldn't load the predictions.") %>
        </p>
        <PredictionCalibration.empty :if={@card == %{state: :empty}} />
        <.table
          :if={match?(%{state: :ok}, @card)}
          prefix={@id <> "-"}
          entries={select(@card.entries, @filters.status, @card.today)}
          today={@card.today}
          phone_rows={false}
        />
      </:shared>
    </Widget.frame>
    """
  end
end
