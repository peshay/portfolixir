defmodule PortfolixirWeb.SecuritiesPage do
  @moduledoc "The securities list as the operator works it: a row's menu, its actions and their result."

  import Phoenix.LiveViewTest

  alias Phoenix.LiveViewTest.View
  alias PortfolixirWeb.PageHelpers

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
