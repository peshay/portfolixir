defmodule PortfolixirWeb.SecurityDialog do
  @moduledoc "The dialog that creates and edits a security, used as the operator uses it."

  import Phoenix.LiveViewTest, only: [form: 3, render_change: 1, render_submit: 1]

  alias Phoenix.LiveViewTest.View
  alias PortfolixirWeb.PageHelpers

  @dialog "#security-form-dialog"
  @form "#security-dialog-form"

  @doc "The dialog for a new security, opened above the securities list."
  @spec open_new(Plug.Conn.t()) :: View.t()
  def open_new(conn), do: opened(conn, "/securities", "#open-new-dialog")

  @doc "The dialog for the stored `security`, opened on its page."
  @spec open_edit(Plug.Conn.t(), %{id: integer()}) :: View.t()
  def open_edit(conn, security), do: opened(conn, "/securities/#{security.id}", "#detail-edit")

  defp opened(conn, path, control) do
    view = PageHelpers.open(conn, path)
    PageHelpers.click(view, control)
    view
  end

  @doc ~S|Picks `mode` in the first step: `"security"`, `"crypto"` or `"manual"`; answers the page.|
  @spec choose(View.t(), String.t()) :: String.t()
  def choose(view, mode),
    do: PageHelpers.click(view, "#{@dialog} button[phx-value-mode='#{mode}']")

  @doc "Searches for the one listing `query` finds and opens it at its market step; answers the page."
  @spec find_listing(View.t(), String.t()) :: String.t()
  def find_listing(view, query) do
    choose(view, "security")
    view |> form("#security-dialog-search-form", %{"dialog_query" => query}) |> render_change()
    PageHelpers.click(view, "#{@dialog} .search-result")
  end

  @doc "Picks the market of `name` for the listing found; answers the page."
  @spec pick_market(View.t(), String.t()) :: String.t()
  def pick_market(view, name),
    do: PageHelpers.click(view, "#{@dialog} button[phx-click='pick_market']", name)

  @doc "Saves the form with `fields` over what it holds; answers the page."
  @spec save(View.t(), map()) :: String.t()
  def save(view, fields \\ %{}),
    do: view |> form(@form, %{"security" => fields}) |> render_submit()

  @doc "The words under the form's field `name`; none when it is accepted."
  @spec field_errors(View.t(), String.t()) :: [String.t()]
  def field_errors(view, name),
    do: PageHelpers.texts(view, "#{@form} [name$='[#{name}]'] ~ .field-error")
end
