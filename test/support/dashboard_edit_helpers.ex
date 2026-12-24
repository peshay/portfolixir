defmodule PortfolixirWeb.DashboardEditHelpers do
  @moduledoc """
  A stored dashboard edited on its page, and what the edit leaves stored.
  """
  import Phoenix.LiveViewTest, only: [element: 2, render_click: 1]

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Journal
  alias PortfolixirWeb.PageHelpers
  alias PortfolixirWeb.PreferenceCookieHelpers

  @doc "Opens the page of `dashboard` in German and its edit mode."
  @spec open_editing(Plug.Conn.t(), Dashboard.t()) :: Phoenix.LiveViewTest.View.t()
  def open_editing(conn, dashboard) do
    view =
      conn |> PreferenceCookieHelpers.german() |> PageHelpers.open("/dashboards/#{dashboard.id}")

    press(view, "edit-start")
    view
  end

  @doc "Clicks the page's one element with this `data-role`."
  @spec press(Phoenix.LiveViewTest.View.t(), String.t()) :: term()
  def press(view, role), do: view |> element("[data-role='#{role}']") |> render_click()

  @doc "`dashboard` as it is stored now."
  @spec stored(Dashboard.t()) :: Dashboard.t() | nil
  def stored(dashboard), do: Dashboards.get_dashboard(dashboard.id)

  @doc "How many journal entries the dashboards have."
  @spec journal_count() :: non_neg_integer()
  def journal_count, do: length(Journal.list_entries(resource_type: "dashboard"))
end
