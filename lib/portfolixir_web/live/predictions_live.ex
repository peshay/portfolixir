defmodule PortfolixirWeb.PredictionsLive do
  @moduledoc """
  The Wealth area's **Predictions** tab (`/predictions`; Sprint 26 V2, idea
  F1; ADR-0055 §§4-5; board `ux-design-2026-11-06-sprint26-f1`, part 2,
  pick A): how well the recorded predictions have scored, across every
  security and independent of the active view, which the subtitle says.

  Top to bottom:

    * **the author and model chips** (`author`, `model` in the URL, the
      calibration read's own filters); they narrow the report and the list;
    * **Calibration** with its counts: the Brier score ± its standard error
      beside the 0.25 reference, the sharpness, the hit rate ± its standard
      error beside the mean stated probability, and the resolved count with
      what is counted in no score;
    * **By probability**: while no band has the read's minimum count, one
      sentence why and the count per band; from it, the band table, a band
      below the minimum reading "too few · n of 20";
    * **By author and model**: the same block per author and per model;
    * **All predictions** across securities, newest first, with the status
      chips (`status` in the URL) and the due query (`due_before` today).

  The report is `Portfolixir.Predictions.calibration_report/2` and the list
  `Portfolixir.Predictions.list_with_resolution/2`, the reads
  `GET /api/v1/predictions/calibration` and `GET /api/v1/predictions`
  answer from, so the page and the agent read the same figures. The page
  writes nothing (ADR-0055 §2) and proposes nothing (§6): it scores calls
  and makes none.

  Since Sprint 42 P1 the two sections are the widgets „Kalibrierung“
  (`PortfolixirWeb.Dashboard.Widgets.PredictionCalibration`) and „Alle
  Prognosen“ (`PortfolixirWeb.Dashboard.Widgets.PredictionList`): the page
  draws them with their components and their reads, and keeps its one bar
  above both and its address (`author`, `model`, `status`), a link the
  handbook documents (ADR-0062's amendment of 2026-12-17, point 2).
  """

  use PortfolixirWeb, :live_view

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :current_path, "/predictions")}
  end

  # The address's filters are the widgets' own words for them (Sprint 42
  # P1): a known author, a text a stored model can be, a known status;
  # anything else filters nothing. Values are matched as text and handed
  # on as text, so no atom is made here.
  @impl true
  def handle_params(params, _uri, socket) do
    filters = %{
      author: PredictionCalibration.author(params["author"]),
      model: PredictionCalibration.model(params["model"]),
      status: PredictionList.status(params["status"])
    }

    {:noreply, socket |> assign(:filters, filters) |> load()}
  end

  # The widgets' two reads for the bar's author and model: the report and
  # the list, which the status narrows as the API's `status` does.
  defp load(socket) do
    case PredictionCalibration.read(socket.assigns.filters) do
      %{state: :empty} ->
        assign(socket, empty?: true)

      calibration ->
        assign(socket,
          empty?: false,
          models: calibration.models,
          report: calibration.report,
          list: PredictionList.read(socket.assigns.filters)
        )
    end
  end

  @impl true
  def handle_event("filter_author", params, socket),
    do: patch(socket, author: PredictionCalibration.author(params["author"]))

  # A click on the pressed model chip clears it.
  def handle_event("filter_model", params, socket) do
    model = PredictionCalibration.model(params["model"])
    patch(socket, model: if(model == socket.assigns.filters.model, do: nil, else: model))
  end

  def handle_event("filter_status", params, socket),
    do: patch(socket, status: PredictionList.status(params["status"]))

  # An event this page does not know, or a payload it cannot read, changes
  # nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp patch(socket, changes) do
    filters = Map.merge(socket.assigns.filters, Map.new(changes))

    query =
      [author: filters.author, model: filters.model, status: filters.status]
      |> Enum.reject(fn {_key, value} -> is_nil(value) end)

    path = if query == [], do: "/predictions", else: "/predictions?" <> URI.encode_query(query)
    {:noreply, push_patch(socket, to: path)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path={@current_path}
      page_title={gettext("Predictions")}
      page_subtitle={
        gettext(
          "How well the recorded predictions have scored · across all securities, independent of the view"
        )
      }
    >
      <div class="workspace-page">
        <AppShell.area_tabs tabs={AppShell.wealth_tabs(:predictions)} />

        <%= if @empty? do %>
          <section class="workspace-section">
            <PredictionCalibration.empty />
          </section>
        <% else %>
          <%!-- Board 02 ② (Sprint 26): the author and model chips sit in
               Wealth's control band, as the other Wealth tabs' view
               switcher does, which gives them the section's inline gutter
               (closing act, design critic V2); they filter both sections.
               Issue 1435 (Sprint 29 L2): a bar of labelled controls. --%>
          <div class="workspace-section workspace-section--controls">
            <PredictionCalibration.filters id="prediction-filters" filters={@filters} models={@models} />
          </div>
          <.calibration report={@report} />
          <.list list={@list} filters={@filters} />
        <% end %>
      </div>
    </AppShell.shell>
    """
  end

  # The page's sections are the widgets' (Sprint 42 P1): the bar above
  # both, the calibration under its head, the list under its own.

  attr(:report, :map, required: true)

  defp calibration(assigns) do
    ~H"""
    <section
      class="workspace-section kpi-band prediction-calibration"
      id="prediction-calibration"
      aria-labelledby="prediction-calibration-title"
    >
      <header class="section-head">
        <div class="section-title">
          <h2 id="prediction-calibration-title">
            <%= gettext("Calibration") %>
            <PredictionCalibration.summary report={@report} />
          </h2>
          <AppShell.section_info>
            <:line :for={line <- PredictionCalibration.info(@report)}><%= line %></:line>
          </AppShell.section_info>
        </div>
      </header>

      <PredictionCalibration.body report={@report} />
    </section>
    """
  end

  attr(:list, :map, required: true)
  attr(:filters, :map, required: true)

  # Board 02 ⑦ (Sprint 26): every prediction across securities, newest
  # first, with the status chips; "Due" is the API's due query.
  defp list(assigns) do
    ~H"""
    <section class="workspace-section prediction-list" id="prediction-list" aria-labelledby="prediction-list-title">
      <header class="section-head">
        <div class="section-title">
          <h2 id="prediction-list-title"><%= gettext("All predictions") %></h2>
        </div>
      </header>
      <PredictionList.status_chips counts={@list.counts} status={@filters.status} />
      <PredictionList.table
        entries={PredictionList.select(@list.entries, @filters.status, @list.today)}
        today={@list.today}
      />
    </section>
    """
  end
end
