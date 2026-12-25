defmodule PortfolixirWeb.SecuritiesPage do
  @moduledoc "The securities list as the operator works it: its rows and columns, a row's menu, its actions and their result."

  import Phoenix.LiveViewTest

  alias Phoenix.LiveViewTest.View
  alias PortfolixirWeb.PageHelpers

  @doc "The names of the securities the list shows, in its order, while the name is its first column."
  @spec listed(View.t()) :: [String.t()]
  def listed(view), do: PageHelpers.texts(view, "#securities-table .row-target__label")

  @doc "Shows the columns of `keys` in the list, as the browser restores the ones it kept."
  @spec show_columns(View.t(), [String.t()]) :: String.t()
  def show_columns(view, keys) do
    view |> element("#securities-table") |> render_hook("set_columns", %{"columns" => keys})
  end

  @doc "The texts of `security`'s cells in the list, behind its menu and its name."
  @spec row_cells(View.t(), %{id: integer()}) :: [String.t()]
  def row_cells(view, %{id: id}) do
    [_menu, _name | cells] = PageHelpers.texts(view, "#security-row-#{id} > td")
    cells
  end

  @doc "Opens the menu of `security`'s row in the table; answers the page."
  @spec open_row_menu(View.t(), %{id: integer()}) :: String.t()
  def open_row_menu(view, %{id: id}) do
    view
    |> element(~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{id}"]))
    |> render_click()
  end

  @doc ~S|Picks `action` (`"edit"`, `"retire"` and the rest) in `security`'s open menu; answers the page.|
  @spec pick_row_action(View.t(), %{id: integer()}, String.t()) :: String.t()
  def pick_row_action(view, %{id: id}, action) do
    view
    |> element(~s(#row-menu-#{id} button[phx-value-action="#{action}"]))
    |> render_click()
  end

  @doc "Opens the menu of `security`'s row and picks `action` in it; answers the page."
  @spec row_action(View.t(), %{id: integer()}, String.t()) :: String.t()
  def row_action(view, security, action) do
    open_row_menu(view, security)
    pick_row_action(view, security, action)
  end

  @doc "The note the last action left above the list, without its label and its button."
  @spec result_note(View.t()) :: String.t()
  def result_note(view) do
    view
    |> PageHelpers.node!("#securities-action-result-status .data-note__body")
    |> Floki.filter_out("button")
    |> PageHelpers.text(sep: "")
  end
end
