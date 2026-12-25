defmodule PortfolixirWeb.ClassificationPage do
  @moduledoc """
  The tree and the plan editor of a classification's page
  (`/classifications/:id`), read and used.
  """
  import ExUnit.Assertions, only: [flunk: 1]

  import Phoenix.LiveViewTest,
    only: [element: 2, form: 2, render_change: 2, render_click: 1, render_submit: 2]

  import Portfolixir.Assertions, only: [digits: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, text: 1, text: 2, text: 3, texts: 2, texts: 3]

  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  @doc "Opens the page of `tree`, once its reads have landed; `query` is `\"?view=7\"`."
  @spec open_tree(Plug.Conn.t(), map(), String.t()) :: Phoenix.LiveViewTest.View.t()
  def open_tree(conn, tree, query \\ ""), do: open(conn, "/classifications/#{tree.id}" <> query)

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

  @doc """
  The sentence under the tree's head that says what its figures stand on, its
  no-break spaces kept, without the tooltip.
  """
  @spec basis(PortfolixirWeb.PageHelpers.source()) :: String.t()
  def basis(page), do: text(page, "[data-role='category-result-basis'] > span", sep: "")

  @doc "Presses the page's one button that sends `event`."
  @spec press(Phoenix.LiveViewTest.View.t(), String.t()) :: String.t()
  def press(page, event), do: page |> element("button[phx-click='#{event}']") |> render_click()

  @doc """
  What the page's result says, as a note (`"status"`) or as a problem
  (`"alert"`), without the × that dismisses it; `""` where it says nothing.
  """
  @spec answer(Phoenix.LiveViewTest.View.t(), String.t()) :: String.t()
  def answer(page, region) do
    page
    |> texts("#classifications-result-#{region} .data-note__body", sep: "")
    |> Enum.map_join("\n", &String.trim_trailing(&1, " ×"))
  end

  @doc """
  Types into the plan editor without saving. A row is `{category, percent}` or
  `{category, security, percent}`, as `put_targets!/2` takes them; the other
  fields keep what they hold.
  """
  @spec type_plan(Phoenix.LiveViewTest.View.t(), [tuple()]) :: String.t()
  def type_plan(page, rows),
    do: page |> form("#soll-plan-form") |> render_change(plan_fields(rows))

  @doc "Presses „Save plan“ with `rows` typed, as `type_plan/2` takes them."
  @spec save_plan(Phoenix.LiveViewTest.View.t(), [tuple()]) :: String.t()
  def save_plan(page, rows \\ []),
    do: page |> form("#soll-plan-form") |> render_submit(plan_fields(rows))

  @doc "Presses „Save cash target“ with `percent` typed; a blank one clears it."
  @spec save_cash(Phoenix.LiveViewTest.View.t(), String.t()) :: String.t()
  def save_cash(page, percent),
    do: page |> form("#soll-view-cash-form") |> render_submit(%{"cash_target" => percent})

  @doc "The plan's sum as its last rows show it, with the mark it may have: `\"100% ✓\"`."
  @spec plan_sum(PortfolixirWeb.PageHelpers.source()) :: String.t()
  def plan_sum(page), do: text(page, "[data-role='soll-sum']")

  @doc "The ids of the plan section's fields that are marked as refused."
  @spec marked(PortfolixirWeb.PageHelpers.source()) :: [String.t()]
  def marked(page) do
    page
    |> document()
    |> Floki.find("#soll-editor [aria-invalid='true']")
    |> Floki.attribute("id")
  end

  defp plan_fields(rows) do
    Enum.reduce(rows, %{}, fn
      {category, percent}, fields ->
        put_field(fields, ["weights", "#{category.id}"], percent)

      {category, security, percent}, fields ->
        put_field(fields, ["positions", "#{category.id}", "#{security.id}"], percent)
    end)
  end

  defp put_field(fields, path, percent),
    do: put_in(fields, Enum.map(path, &Access.key(&1, %{})), percent)

  @doc """
  The stored plan of `world`'s portfolio in `tree`: the weight, a fraction, by
  the category's name, a position's by `{category, security}`. `opts` name the
  view or the plan version, as `Targets.list_targets/2` takes them.
  """
  @spec stored_plan(map(), map(), keyword()) :: %{(String.t() | tuple()) => String.t()}
  def stored_plan(%{portfolio: portfolio}, tree, opts \\ []) do
    opts = Keyword.put(opts, :classification_id, tree.id)
    categories = Targets.list_targets(portfolio.id, opts)
    positions = Targets.list_position_targets(portfolio.id, opts)

    for row <- Repo.preload(categories ++ positions, [:category, :security]), into: %{} do
      name = if row.security, do: {row.category.name, row.security.name}, else: row.category.name
      {name, digits(row.target_weight)}
    end
  end
end
