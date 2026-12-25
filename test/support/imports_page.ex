defmodule PortfolixirWeb.ImportsPage do
  @moduledoc """
  The import page as the operator works it: choose a file, read its preview,
  confirm it. The files come from `Portfolixir.PPExport`.
  """

  import ExUnit.Assertions, only: [assert_receive: 2]
  import ExUnit.Callbacks, only: [on_exit: 1]
  import Phoenix.LiveViewTest
  import Plug.Test, only: [init_test_session: 2]

  alias Phoenix.LiveViewTest.View
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PreviewStore
  alias PortfolixirWeb.PageHelpers

  @endpoint PortfolixirWeb.Endpoint

  @types %{".json" => "application/json", ".csv" => "text/csv"}

  @doc """
  Gives `conn` a browser session of its own, whose later visits find the
  preview it parked. Answers it with the key the preview is parked under; the
  preview goes with the test.
  """
  @spec session(Plug.Conn.t()) :: {Plug.Conn.t(), String.t()}
  def session(conn) do
    # 24 characters of base64url, or the CSRF protection puts a token of its
    # own in its place.
    token = Base.url_encode64(:crypto.strong_rand_bytes(18))
    key = PreviewStore.key_for(token)
    on_exit(fn -> PreviewStore.delete(key) end)
    {init_test_session(conn, %{"_csrf_token" => token}), key}
  end

  @doc "Chooses the file `name` (`.json` or `.csv`) with `content`; does not wait for its preview."
  @spec choose_file(View.t(), String.t(), String.t()) :: String.t()
  def choose_file(view, name, content) do
    view
    |> file_input("#pp-import-form", :pp_file, [
      %{
        name: name,
        content: content,
        type: Map.fetch!(@types, Path.extname(name)),
        last_modified: 1_700_000_000_000
      }
    ])
    |> render_upload(name)
  end

  @doc "Chooses a file as `choose_file/3` does and waits for its whole preview; answers the page."
  @spec upload(View.t(), String.t(), String.t()) :: String.t()
  def upload(view, name, content) do
    choose_file(view, name, content)
    view |> PageHelpers.settle() |> render()
  end

  @doc "Confirms the import with `params` over the form's own values; answers the page after it."
  @spec confirm(View.t(), map()) :: String.t()
  def confirm(view, params \\ %{}) do
    view |> element("form#pp-import-apply") |> render_submit(params)
    view |> PageHelpers.settle() |> render()
  end

  @doc "The selector of the mapping row of the file's name `name`, a cash account's or a depot's."
  @spec mapping_row(String.t(), String.t()) :: String.t()
  def mapping_row(kind, name) when kind in ["cash", "depot"],
    do: "#mapping-#{kind}-#{Mapping.row_key(kind, name)}"

  @doc """
  The mapping form's params, written with the file's own names under `"cash"`,
  `"depot"` and `"remember"`: each name becomes the key of its row. Any other
  param stays as it is.
  """
  @spec mapping_params(map()) :: map()
  def mapping_params(params) do
    Map.new(params, fn
      {kind, rows} when kind in ["cash", "depot"] ->
        {kind, Map.new(rows, fn {name, choice} -> {Mapping.row_key(kind, name), choice} end)}

      {"remember", kinds} ->
        {"remember", mapping_params(kinds)}

      other ->
        other
    end)
  end

  @doc "Changes the mapping, `mapping` written as for `mapping_params/1`, and waits for the recount."
  @spec choose(View.t(), map()) :: View.t()
  def choose(view, mapping) do
    view |> element("form#pp-import-apply") |> render_change(mapping_params(mapping))
    PageHelpers.settle(view)
  end

  @doc """
  What the row of `name` sends for its account: its select's option, or its
  hidden input on a row with no new booking, which shows no select.
  """
  @spec chosen(View.t(), String.t(), String.t()) :: String.t() | nil
  def chosen(view, kind, name) do
    field = if kind == "depot", do: "[name$='[target]']", else: "[name^='cash[']"
    row = mapping_row(kind, name)

    if has_element?(view, row <> " select" <> field),
      do: PageHelpers.attribute(view, row <> " select#{field} option[selected]", "value"),
      else: PageHelpers.attribute(view, row <> " input[type='hidden']" <> field, "value")
  end

  @doc "What the row of `name` says of its bookings: how many are imported already, how many new."
  @spec counted(View.t(), String.t(), String.t()) :: String.t()
  def counted(view, kind, name),
    do: PageHelpers.text(view, mapping_row(kind, name) <> " [data-role='mapping-count']")

  @doc "The selector of the line that says by how much the balance of the cash account `name` moves."
  @spec moves(String.t()) :: String.t()
  def moves(name), do: mapping_row("cash", name) <> " [data-role='mapping-cash']"

  @doc "Whether the confirm waits, described by the hint that says for what."
  @spec waits?(View.t()) :: boolean()
  def waits?(view),
    do: has_element?(view, "#pp-import-confirm[disabled][aria-describedby='import-missing-hint']")

  @doc """
  Holds the dry run behind the next preview, so a test reads the page before
  it answers. Sets the application's environment: for an `async: false` module.
  """
  @spec hold_refine!() :: :ok
  def hold_refine! do
    Application.put_env(:portfolixir, :imports_refine_gate, self())
    on_exit(fn -> Application.delete_env(:portfolixir, :imports_refine_gate) end)
  end

  @doc "Lets the `count` dry runs that `hold_refine!/0` holds go on, and every later one."
  @spec release_refine!(pos_integer()) :: :ok
  def release_refine!(count \\ 1) do
    held =
      for _run <- 1..count do
        assert_receive {:imports_refine_gate, task}, 5_000
        task
      end

    Application.delete_env(:portfolixir, :imports_refine_gate)
    Enum.each(held, &send(&1, {:imports_refine_gate, :release}))
  end
end
