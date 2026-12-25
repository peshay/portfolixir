defmodule PortfolixirWeb.ClassificationPage do
  @moduledoc """
  Reads the tree of a classification's page (`/classifications/:id`).
  """
  import ExUnit.Assertions, only: [flunk: 1]
  import Phoenix.LiveViewTest, only: [element: 2, render_change: 2]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 1, text: 2, texts: 2]

  @doc """
  The figures of the row `name`, a category's or „Unsorted“'s, by the names the
  tree's head gives its columns: head and rows are grids, so a cell stands under
  the column of its place. `:hidden` is what the row counts beside its name.
  """
  @spec tree_row(PortfolixirWeb.PageHelpers.source(), String.t()) :: %{atom() => String.t()}
  def tree_row(page, name) do
    row = tree_row_node(page, name)
    [_name, positions, value, cost, result | _actions] = Floki.children(row, include_text: false)

    %{
      positions: text(positions),
      value: text(value),
      cost: text(cost),
      result: text(result),
      hidden: row |> texts("[data-role='without-holdings']") |> Enum.join(" ")
    }
  end

  @doc "The node of the row `name`."
  @spec tree_row_node(PortfolixirWeb.PageHelpers.source(), String.t()) :: Floki.html_node()
  def tree_row_node(page, name) do
    page
    |> document()
    |> Floki.find("summary.cat-summary")
    |> Enum.find(&(text(&1, ".cat-name__text") == name)) || flunk("no row for #{name}")
  end

  @doc "Turns „Current positions only“ off and answers the page's HTML."
  @spec show_all(Phoenix.LiveViewTest.View.t()) :: String.t()
  def show_all(page) do
    page
    |> element("form[phx-change='toggle_current_only']")
    |> render_change(%{"current_only" => "false"})
  end
end
