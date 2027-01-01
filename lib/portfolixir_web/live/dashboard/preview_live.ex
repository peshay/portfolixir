defmodule PortfolixirWeb.Dashboard.PreviewLive do
  @moduledoc """
  A widget with the instance's own figures before it stands on any dashboard
  (ADR-0062's third amendment of 2027-01-01, point 5; Sprint 46 V3, plan D-3;
  board `ux-design-2027-01-01-sprint46/02`).

  It is the dashboard's own view with one item that is stored nowhere: the
  state, the reads, the presses and the drawing are
  `PortfolixirWeb.DashboardLive`'s (`assign_preview/2`, `handle_event/3`,
  `handle_async/3`, `preview/1`), so a preview cannot show another figure or
  another picture than the widget it stands for. Only the process is its own:
  a LiveView inside the page, which runs apart from the dashboard under it and
  ends with its element. The element's id names the kind and the size
  (`dom_id/2`), so choosing another ends this process, and with it every read
  it has running or waiting.

  **It never writes.** It has no edit mode, no pin, no starter and no
  „Ansicht merken“; what a press may ask for is a list (`@events`) that holds
  switches of the picture alone. It changes no address either, which LiveView
  refuses a child.
  """
  use PortfolixirWeb, :live_view

  alias PortfolixirWeb.Dashboard.Widgets.Positions
  alias PortfolixirWeb.DashboardLive
  alias PortfolixirWeb.PrivacyMode

  # A LiveView inside a page does not run the hooks of the page's live session
  # (`PortfolixirWeb.Router`). Left out: the id range of an address, which a
  # child has none of, and the benchmarks, which the page hands over.
  on_mount(PortfolixirWeb.HeapCap)
  on_mount(PortfolixirWeb.LiveUiAuth)
  on_mount(PortfolixirWeb.LiveEventGuard)
  on_mount(PortfolixirWeb.LiveLocale)
  on_mount({PrivacyMode, :nested})
  on_mount(PortfolixirWeb.LiveViewScope)
  on_mount(PortfolixirWeb.LiveMenu)

  # What a press on the widget may ask for: another look at it, held by this
  # process and gone with it. Everything that writes, pins, edits, opens an
  # address or has the browser keep something is not in the list, and a new
  # event of the dashboard is not either until someone puts it here.
  @events ~w(crash_depth crash_fall dips_pick dips_sort crash_section_pick
    set_allocation_mode select_classification toggle_category_positions
    toggle_all_categories select_segment clear_segment set_drift_threshold
    sort_flat_positions open_drift_category leave_drift_category select_snapshot
    toggle_contribution_all tile_switch set_chart_mode performance_level stack_view widget_view
    tax_scope toggle_column_picker close_column_picker prediction_filter
    prediction_more years_toggle cashflow_all hindsight_choose)

  @doc "The element's id for `kind` at `size`: another choice is another process."
  @spec dom_id(String.t(), String.t()) :: String.t()
  def dom_id(kind, size), do: "widget-preview-#{kind}-#{size}"

  @doc """
  What the page hands the preview: the widget, the view and the period of the
  dashboard it would stand on, and what the page knows of its browser, the
  language, the privacy mode and the benchmarks.
  """
  @spec session(map(), map()) :: map()
  def session(%{kind: kind, size: size, scope: scope, period: period}, assigns) do
    Map.merge(PrivacyMode.nested_session(), %{
      "locale" => assigns.locale,
      "benchmarks" => assigns[:active_benchmark_selectors] || [],
      "preview" => %{"kind" => kind, "size" => size, "scope" => scope, "period" => period}
    })
  end

  @impl true
  def mount(_params, %{"preview" => preview} = session, socket) do
    {:ok,
     socket
     |> assign(:active_benchmark_selectors, session["benchmarks"] || [])
     |> DashboardLive.assign_preview(%{
       kind: preview["kind"],
       size: preview["size"],
       scope: preview["scope"],
       period: preview["period"]
     })}
  end

  @impl true
  def handle_event(event, params, socket) when event in @events,
    do: DashboardLive.handle_event(event, params, socket)

  # „Positionen“ in the columns the browser remembers, or those just picked;
  # the browser is not told to remember them.
  def handle_event("set_holdings_columns", %{"columns" => columns}, socket)
      when is_list(columns),
      do: {:noreply, assign(socket, :holdings_columns, Positions.choose(columns))}

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(name, result, socket), do: DashboardLive.handle_async(name, result, socket)

  @impl true
  def render(assigns), do: DashboardLive.preview(assigns)
end
