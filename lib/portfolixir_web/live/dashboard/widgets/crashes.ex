defmodule PortfolixirWeb.Dashboard.Widgets.Crashes do
  @moduledoc """
  The widget „Crashes im Vergleich“ `crashes` (ADR-0062 §12; ADR-0058;
  planning board `ux-design-2026-11-21-sprint31/01` ① and idea board
  `ux-design-2026-11-21-idea-i56/03`; Wealth › Risk › Crashes; Sprint 31
  D4).

  Its figures are the crash reads the Risk tab and the agent make:
  `Portfolixir.Crashes.list_windows/0` (`GET /api/v1/crashes`) for the
  windows, newest first as the Risk tab orders them, and for each window
  the losers' list `Portfolixir.Crashes.Rankings` derives
  (`GET /api/v1/crashes/:key/rankings?list=losers&universe=…`) over the
  universe the switch „Im Depot · Katalog“ picks: `held`, the securities
  held today in any depot, or `catalogue`. Per window the table draws
  the window's name and dates, the crash benchmark's return over it (the
  list's `reference.return`) and the list's first entry, the lowest
  return in the universe, with its name.

  **At L** (Sprint 38 C2; board 03 of `ux-design-2026-12-08-sprint38/`;
  ADR-0062's amendment of 2026-12-08, point 2): the benchmark's fall in
  the newest window — the first row's — as the figure, the benchmark and
  that window with its dates as its line, and three companions: the
  number of windows, the newest window's lowest in the universe and how
  many of the detected windows recovered („2 von 4“; a manual window
  carries no recovery). Under them the table's four newest
  rows, each two lines: the window's name and the lowest security's name
  on one line each, a name slot that gives way whole in its tooltip, the
  dates and the lowest's figure on the second (board 01 found the names
  broken into three and four lines). The compact form lists up to eight.

  **A departure from the board:** board ① draws „Depot heute“ and „Tage“
  per window; no read answers either (a depot's return over a window is no
  route's figure, and a window carries its dates, not a day count), so the
  widget shows the lowest return in the chosen universe and the dates,
  which the rankings route answers, rather than a figure of its own.

  **The running fall first, and „erholt nach“** (Sprint 32 S5; board
  `ux-design-2026-11-25-sprint32/11` ③): a window still running heads the
  list, the others follow newest first, and each recovered window says
  after how many calendar days from its low the benchmark was back at its
  high — its `recovered_on` less its `trough`, both dates the same read
  answers (`GET /api/v1/crashes`); a running window and a manual one,
  which carries no recovery, read „—“. Since Sprint 38 C2 it reads „41
  Tage“ under the column „Erholt“, as board 03 writes it, and the ⓘ says
  from when the days count.

  No verdict (ADR-0058 §8): the table compares prices and names no action.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Crashes
  alias Portfolixir.Crashes.Rankings
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  @universes ~w(held catalogue)
  @max_windows 8
  # The rows the table draws at L (board 03): four, each two lines, fit the
  # body under the figure, its line and its companions in both fonts.
  @rows 4

  @doc "The universes the switch offers, „Im Depot“ first."
  @spec universes() :: [String.t()]
  def universes, do: @universes

  @doc "The universe a value names: one of `universes/0`, else `held`."
  @spec universe(term()) :: String.t()
  def universe(value) when value in @universes, do: value
  def universe(_value), do: "held"

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read, in the page's background task, for `universe`: the
  crash benchmark, and the newest windows (at most eight), each with the
  benchmark's return over it and the lowest entry of its losers' list;
  `count`, the number of every window `GET /api/v1/crashes` answers,
  `detected`, how many of them the walk found, and `recovered`, how many of
  those carry a `recovered_on` — a manual window has none, so it counts in
  `count` only.
  `%{state: :no_benchmark}` when no crash benchmark is chosen.
  """
  @spec read(String.t()) :: map()
  def read(universe) do
    listing = Crashes.list_windows()

    case listing.benchmark do
      nil ->
        %{state: :no_benchmark, universe: universe}

      benchmark ->
        {:ok, request} = Rankings.request(universe, list: "losers", limit: 1)

        all = ordered(listing)

        windows =
          all
          |> Enum.take(@max_windows)
          |> Enum.map(&row(&1, benchmark, listing.reason, request))

        %{
          state: :ok,
          universe: universe,
          benchmark: %{id: benchmark.id, name: benchmark.name},
          windows: windows,
          count: length(all),
          detected: Enum.count(all, &(&1.kind == "detected")),
          recovered: Enum.count(all, &match?(%Date{}, Map.get(&1, :recovered_on)))
        }
    end
  end

  defp row(window, benchmark, reason, request) do
    {reference, lowest} =
      case Rankings.rank(window, benchmark, reason, request) do
        {:ok, payload} -> {payload.reference, List.first(payload.entries)}
        {:error, _refusal} -> {nil, nil}
      end

    %{
      key: window.key,
      name: window.name,
      kind: window.kind,
      start: window.start,
      trough: window.trough,
      recovered_on: Map.get(window, :recovered_on),
      provisional: Map.get(window, :provisional, false),
      benchmark_return: reference && reference.return,
      lowest:
        lowest &&
          %{
            security_id: lowest.security.id,
            name: lowest.security.name,
            return: lowest.return
          }
    }
  end

  # Every window, the running one first (Sprint 32 S5), then newest first,
  # as the Risk tab orders them: by start, a detected one before a manual
  # one of the same day, then by key.
  defp ordered(listing) do
    Enum.sort(listing.detected ++ listing.manual, fn a, b ->
      running_a = Map.get(a, :provisional, false)
      running_b = Map.get(b, :provisional, false)

      if running_a != running_b, do: running_a, else: newer?(a, b)
    end)
  end

  defp newer?(a, b) do
    case Date.compare(a.start, b.start) do
      :gt -> true
      :lt -> false
      :eq -> {a.kind, a.key} <= {b.kind, b.key}
    end
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:universe, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")

  @doc "The widget „Crashes im Vergleich“ with its switch and its compact form."
  def widget(assigns) do
    ready = match?(%{state: :ok}, assigns.card)
    windows = if ready, do: assigns.card.windows, else: []

    assigns =
      assigns
      |> assign(:uid, assigns.item.uid)
      |> assign(:ready, ready)
      |> assign(:windows, windows)
      |> assign(:rows, Enum.take(windows, @rows))
      |> assign(:newest, List.first(windows))

    ~H"""
    <Widget.frame
      id={"dashboard-crashes" <> @uid}
      item={@item}
      title={Widgets.title("crashes")}
      scope_label={if @ready, do: gettext("Benchmark %{name} · prices, no verdict", name: @card.benchmark.name)}
      full_href="/risk"
      full_label={gettext("All windows →")}
      full_role="crashes-all-windows"
      wide_slot="body"
    >
      <:info>
        <%= gettext("A window opens when the crash benchmark's close falls 10% or more below its last high and closes when it is back at that high; detected from the stored closes at every read, never stored.") %>
      </:info>
      <:info>
        <%= gettext("Benchmark: its return from the window's high to its low. Lowest: the lowest return over the same days among the securities held today in any depot, or in the whole catalogue; each in its own currency, in the closes' current display basis.") %>
      </:info>
      <:info>
        <%= gettext("The figure is the benchmark's return in the newest window, the running one first. Recovered: the calendar days from a window's low until the benchmark was back at its high.") %>
      </:info>
      <%!-- Sprint 32 L2 (board ux-design-2026-11-25-sprint32/07 ① 9): the
           widget's own switch stands in its head. --%>
      <:switch>
        <div class="segmented-control widget-switch" role="group" aria-label={gettext("Securities")} data-role="crashes-universe">
          <button
            :for={universe <- universes()}
            type="button"
            class={["segmented-control__option", universe == @universe && "is-active"]}
            phx-click="crash_universe"
            phx-value-universe={universe}
            aria-pressed={to_string(universe == @universe)}
            data-universe={universe}
          ><%= universe_label(universe) %></button>
        </div>
      </:switch>
      <:shared>
        <%!-- Sprint 38 C2 (board 03 „Crashes im Vergleich“ L; ADR-0062's
             amendment of 2026-12-08, point 2): the benchmark's fall in the
             newest window — the table's first row — as the figure, the
             benchmark and that window on its line, each a name slot that
             gives way on the line, whole in its tooltip; the number of
             windows, the newest window's lowest and how many recovered as
             companions. Every figure is the read's. --%>
        <Widget.short :if={@newest} role="crashes-newest">
          <:figure>
            <Widget.figure size={:m} sign={Format.displayed_percent_sign(@newest.benchmark_return)}>
              <%= percent(@newest.benchmark_return) %>
            </Widget.figure>
          </:figure>
          <:line>
            <span data-role="crashes-benchmark" data-name-slot title={@card.benchmark.name}><%= @card.benchmark.name %></span>
            <span aria-hidden="true">·</span>
            <span data-role="crashes-newest-window" data-name-slot title={@newest.name || gettext("unnamed")}><%= @newest.name || gettext("unnamed") %></span>
            <span>· <%= line_dates(@newest) %></span>
          </:line>
          <:companion>
            <Widget.companions>
              <:cell label={pgettext("crashes", "Windows")} role="crashes-count"><%= @card.count %></:cell>
              <:cell label={lowest_label(@universe)} role="crashes-lowest">
                <span class={sign_class(@newest.lowest && @newest.lowest.return)}><%= percent(@newest.lowest && @newest.lowest.return) %></span>
              </:cell>
              <:cell label={gettext("Recovered")} role="crashes-recovered">
                <%= gettext("%{recovered} of %{total}", recovered: @card.recovered, total: @card.detected) %>
              </:cell>
            </Widget.companions>
          </:companion>
        </Widget.short>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="crashes-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="crashes-failed">
          <%= gettext("Couldn't load the crash windows.") %>
        </p>
        <p :if={match?(%{state: :no_benchmark}, @card)} class="hint" data-role="crashes-empty">
          <%= gettext("No crash benchmark chosen: the windows are detected on its closes.") %>
        </p>
        <p :if={@ready and @windows == []} class="hint" data-role="crashes-empty">
          <%= gettext("No crash window in the benchmark's closes.") %>
        </p>
      </:shared>
      <%!-- Sprint 38 C2 (board 03): a row's window and its lowest
           security each on one line, a name slot that gives way, whole in
           its tooltip; the dates and the lowest's figure on a second line,
           so a row is two lines (board 01 found names broken into three
           and four). The columns follow the body's width (`@container
           tile`): on the grid a narrow body leaves „Recovered“ out whole,
           then the lowest, which the companions name for the newest
           window; off the grid (Sprint 39 W4) no column is left out, and
           under a tile of 440 px a row is two lines of two cells. --%>
      <table :if={@rows != []} class="data-table widget-crash-table" data-role="crashes-table">
        <thead>
          <tr>
            <th scope="col"><%= gettext("Window") %></th>
            <th scope="col" class="num"><%= gettext("Benchmark") %></th>
            <th scope="col"><%= lowest_label(@universe) %></th>
            <th scope="col" class="num"><%= gettext("Recovered") %></th>
          </tr>
        </thead>
        <tbody>
          <tr :for={window <- @rows} data-role="crash-window" data-key={window.key}>
            <th scope="row">
              <span
                class={["widget-crash-table__name", is_nil(window.name) && "crash-unnamed"]}
                data-name-slot
                title={window.name || gettext("unnamed")}
              ><%= window.name || gettext("unnamed") %></span>
              <small class="widget-crash-table__dates"><%= dates(window) %></small>
            </th>
            <td class={["num", sign_class(window.benchmark_return)]} data-role="crash-benchmark"><%= percent(window.benchmark_return) %></td>
            <td data-role="crash-lowest">
              <%= if window.lowest do %>
                <bdi class="widget-crash-table__name" data-name-slot title={window.lowest.name}><%= window.lowest.name %></bdi>
                <span class={["num", sign_class(window.lowest.return)]} data-role="crash-lowest-return"><%= percent(window.lowest.return) %></span>
              <% else %>
                <span class="muted">—</span>
              <% end %>
            </td>
            <td class="num" data-role="crash-recovered"><%= recovered(window) %></td>
          </tr>
        </tbody>
      </table>
      <:compact>
        <Widget.row
          :for={window <- @windows}
          href="/risk"
          data-compact-role="crash-window"
          data-key={window.key}
        >
          <:name><%= window.name || gettext("unnamed") %></:name>
          <:sub>
            <%= dates(window) %>
            <span :if={window.lowest} class="widget-row__line" data-role="crash-lowest-line">
              <%= lowest_line(@universe, window.lowest.name) %>
              <span class="widget-row__nowrap"><%= percent(window.lowest.return) %></span>
            </span>
          </:sub>
          <:figure><span class={sign_class(window.benchmark_return)}><%= percent(window.benchmark_return) %></span></:figure>
        </Widget.row>
      </:compact>
    </Widget.frame>
    """
  end

  # „Erholt“: the calendar days from the window's low to its recovery,
  # „—“ while it runs or for a window without one (a manual one).
  defp recovered(%{recovered_on: %Date{} = recovered, trough: %Date{} = trough}) do
    days = Date.diff(recovered, trough)
    ngettext("%{count} day", "%{count} days", days)
  end

  defp recovered(_window), do: "—"

  defp universe_label("held"), do: pgettext("crash universe", "In depot")
  defp universe_label("catalogue"), do: pgettext("crash universe", "Catalogue")

  defp lowest_label("held"), do: gettext("Lowest in the depot")
  defp lowest_label("catalogue"), do: gettext("Lowest in the catalogue")

  # The compact form names its second figure as the wide column does: the
  # lowest single security, not the depot's own return (Sprint 31 UAT,
  # finding 3). It stands on a line of its own under the window's dates,
  # where a long name wraps; the percentage never breaks.
  defp lowest_line("held", name), do: gettext("Lowest in the depot: %{name}", name: name)
  defp lowest_line("catalogue", name), do: gettext("Lowest in the catalogue: %{name}", name: name)

  # A window's dates in the table (board 03): from its start to its low,
  # the start without its year where the low is in the same year and the
  # locale writes the day first („25.10. → 14.11.2026“), so the dates stand
  # on one line under the window's name; the running window „seit
  # <Start>, läuft“, as the line and the crash chart say it, its low still
  # moving.
  defp dates(%{provisional: true} = window), do: line_dates(window)

  defp dates(window),
    do:
      gettext("%{start} → %{low}",
        start: short_date(window.start, window.trough),
        low: Format.date(window.trough)
      )

  # The newest window's dates on the figure's line.
  defp line_dates(%{provisional: true} = window),
    do: gettext("since %{date}, running", date: Format.date(window.start))

  defp line_dates(window), do: dates(window)

  defp short_date(%Date{year: year} = date, %Date{year: year}) do
    case Format.date(date) do
      <<day::binary-size(2), ".", month::binary-size(2), ".", _year::binary>> ->
        day <> "." <> month <> "."

      full ->
        full
    end
  end

  defp short_date(date, _other), do: Format.date(date)

  # One percent format across the dashboard, as the other widgets write it
  # (Sprint 31 closing act, DS5).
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
