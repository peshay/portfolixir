defmodule PortfolixirWeb.ConnCase do
  @moduledoc """
  Case template for controller and LiveView tests (SQL sandbox), and the JSON
  API as its client asks it.

  The API functions are imported where a test asks the API, also from a
  domain test: `import PortfolixirWeb.ConnCase, only: [api_data: 1]`.
  """
  use ExUnit.CaseTemplate

  import Phoenix.ConnTest
  import Plug.Conn, only: [put_req_header: 3]

  @endpoint PortfolixirWeb.Endpoint

  # `config :portfolixir, :api_token` of `config/test.exs`.
  @api_token "test-api-token"

  using do
    quote do
      import Plug.Conn
      import Phoenix.ConnTest

      @endpoint PortfolixirWeb.Endpoint
    end
  end

  # The sandbox owner outlives the test process (#927): see
  # `Portfolixir.DataCase.setup_sandbox/1`.
  setup tags do
    owner = Portfolixir.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn(), sandbox_owner: owner}
  end

  @doc """
  `conn` (a new one by default) as an API client sends it: JSON both ways and
  a bearer token, the test configuration's unless `token` names another.
  """
  @spec api_conn(Plug.Conn.t(), String.t()) :: Plug.Conn.t()
  def api_conn(conn \\ build_conn(), token \\ @api_token) do
    conn
    |> ensure_recycled()
    |> put_req_header("accept", "application/json")
    |> put_req_header("content-type", "application/json")
    |> put_req_header("authorization", "Bearer " <> token)
  end

  @doc """
  Sends `body` as JSON text to the API with the test's token; answers the
  conn, for `json_response/2`.
  """
  @spec api_request(:post | :put | :patch | :delete, String.t(), term()) :: Plug.Conn.t()
  def api_request(method, path, body \\ %{}) when method in [:post, :put, :patch, :delete],
    do: dispatch(api_conn(), @endpoint, method, path, Jason.encode!(body))

  @doc """
  Sends `body` like `api_request/3` to a write that must refuse it: the
  `errors` of a 422. A call that answers another status is named.
  """
  @spec api_refused!(:post | :put | :patch | :delete, String.t(), term()) :: map()
  def api_refused!(method, path, body) do
    conn = api_request(method, path, body)

    assert conn.status == 422,
           "#{method} #{path} #{inspect(body)}: #{conn.status} #{conn.resp_body}"

    conn |> json_response(422) |> Map.fetch!("errors")
  end

  @doc "Reads `path` with the test's token: the `data` of an answer that must be 200."
  @spec api_data(String.t(), map() | keyword()) :: term()
  def api_data(path, params \\ %{}),
    do: api_conn() |> get(path, params) |> json_response(200) |> Map.fetch!("data")

  @doc "Reads `path` with the test's token: the `errors` of an answer that must be 422."
  @spec api_errors(String.t(), map() | keyword()) :: map()
  def api_errors(path, params \\ %{}),
    do: api_conn() |> get(path, params) |> json_response(422) |> Map.fetch!("errors")
end
