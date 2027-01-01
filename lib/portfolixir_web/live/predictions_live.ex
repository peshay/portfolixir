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
      chips (`status` in the URL) and the due query (`due_before` today): the
      newest hundred, and a button for the next.

  The report is `Portfolixir.Predictions.calibration_report/2`'s and the list
  `Portfolixir.Predictions.list_with_resolution/2`'s, the reads
  `GET /api/v1/predictions/calibration` and `GET /api/v1/predictions`
  answer from, so the page and the agent read the same figures. The page
  writes nothing (ADR-0055 §2) and proposes nothing (§6): it scores calls
  and makes none.

  Both are read in one background task, in which each call is resolved once
  (`PortfolixirWeb.Dashboard.Widgets.PredictionRead`; issue 1505): a page
  that waited for a record of years would answer late, and hold its process
  while it did. An author or a model is read anew and the figures of the one
  before stay, marked, until it lands; a status is not.

  Since Sprint 42 P1 the two sections are the widgets „Kalibrierung“
  (`PortfolixirWeb.Dashboard.Widgets.PredictionCalibration`) and „Alle
  Prognosen“ (`PortfolixirWeb.Dashboard.Widgets.PredictionList`): the page
  draws them with their components and their reads, and keeps its one bar
  above both and its address (`author`, `model`, `status`), a link the
  handbook documents (ADR-0062's amendment of 2026-12-17, point 2).
  """

  use PortfolixirWeb, :live_view

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList
  alias PortfolixirWeb.Dashboard.Widgets.PredictionRead
  alias PortfolixirWeb.LoadMore

  @impl true
  def mount(_params, _session, socket) do
    # `answer`: nil before the first read lands, `:error`, or
    # `PredictionRead.read/1`'s, which covers the author and the model in
    # `covers`; `asked` are those read last.
    {:ok, assign(socket, current_path: "/predictions", answer: nil, covers: nil, asked: nil)}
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

    {:noreply, socket |> assign(filters: filters, count: LoadMore.step()) |> load()}
  end

  # The one read for the bar's author and model; a status narrows its answer.
  defp load(%{assigns: %{filters: filters, asked: asked}} = socket) do
    case {filters.author, filters.model} do
      ^asked ->
        socket

      subject ->
        socket
        |> assign(:asked, subject)
        |> CappedAsync.start_latest(:predictions, fn -> PredictionRead.read(filters) end)
    end
  end

  # An author pressed while another's read ran is the one to land.
  @impl true
  def handle_async(:predictions, result, socket) do
    case {CappedAsync.landed(socket, :predictions), result} do
      {{:superseded, socket}, _result} ->
        {:noreply, socket}

      {{:current, socket}, {:ok, answer}} ->
        {:noreply, assign(socket, answer: answer, covers: socket.assigns.asked)}

      # Nothing counts as asked, so the address before this one reads again.
      {{:current, socket}, {:exit, _reason}} ->
        {:noreply, assign(socket, answer: :error, asked: nil)}
    end
  end

  # The next calls join the list, and the focus goes to the first of them.
  # Without them the list and its button stay as they are.
  def handle_async(:more, result, socket) do
    {_state, socket} = CappedAsync.landed(socket, :more)

    case {result, socket.assigns.answer} do
      {{:ok, {first, entries}}, %{state: :ok} = answer} ->
        {:noreply,
         socket
         |> assign(:answer, PredictionRead.add(answer, entries))
         |> LoadMore.focus(PredictionList.link(first))}

      _not_loaded ->
        {:noreply, socket}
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

  def handle_event(
        "load_more_predictions",
        _params,
        %{assigns: %{answer: %{state: :ok}}} = socket
      ) do
    %{answer: answer, filters: %{status: status}, count: count} = socket.assigns
    {count, more} = PredictionRead.more(answer, status, count)
    {:noreply, socket |> assign(:count, count) |> CappedAsync.start_latest(:more, more)}
  end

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

        <%= case @answer do %>
          <% nil -> %>
            <section class="workspace-section">
              <div class="section-skeleton" role="status" aria-busy="true" data-role="predictions-skeleton"></div>
            </section>
          <% :error -> %>
            <section class="workspace-section">
              <p class="hint" data-role="predictions-failed"><%= gettext("Couldn't load the predictions.") %></p>
            </section>
          <% %{state: :empty} -> %>
            <section class="workspace-section">
              <PredictionCalibration.empty />
            </section>
          <% answer -> %>
            <%!-- Board 02 ② (Sprint 26): the author and model chips sit in
                 Wealth's control band, as the other Wealth tabs' view
                 switcher does, which gives them the section's inline gutter
                 (closing act, design critic V2); they filter both sections.
                 Issue 1435 (Sprint 29 L2): a bar of labelled controls. --%>
            <div class="workspace-section workspace-section--controls">
              <PredictionCalibration.filters id="prediction-filters" filters={@filters} models={answer.models} />
              <PredictionCalibration.reading :if={@covers != @asked} />
            </div>
            <.calibration report={answer.report} reading={@covers != @asked} />
            <.list answer={answer} status={@filters.status} count={@count} reading={@covers != @asked} />
        <% end %>
      </div>
    </AppShell.shell>
    """
  end

  # The page's sections are the widgets' (Sprint 42 P1): the bar above
  # both, the calibration under its head, the list under its own.

  attr(:report, :map, required: true)
  attr(:reading, :boolean, required: true)

  defp calibration(assigns) do
    ~H"""
    <section
      class="workspace-section kpi-band prediction-calibration"
      id="prediction-calibration"
      aria-labelledby="prediction-calibration-title"
      aria-busy={@reading && "true"}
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

  attr(:answer, :map, required: true)
  attr(:status, :string, required: true)
  attr(:count, :integer, required: true)
  attr(:reading, :boolean, required: true)

  # Board 02 ⑦ (Sprint 26): every prediction across securities, newest
  # first, with the status chips; "Due" is the API's due query.
  defp list(assigns) do
    ~H"""
    <section
      class="workspace-section prediction-list"
      id="prediction-list"
      aria-labelledby="prediction-list-title"
      aria-busy={@reading && "true"}
    >
      <header class="section-head">
        <div class="section-title">
          <h2 id="prediction-list-title"><%= gettext("All predictions") %></h2>
        </div>
      </header>
      <PredictionList.status_chips answer={@answer} status={@status} />
      <PredictionList.table answer={@answer} status={@status} count={@count} />
    </section>
    """
  end
end
