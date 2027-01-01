defmodule PortfolixirWeb.Api.V1.BasisParam do
  @moduledoc """
  `basis=short` on the reads that state how their figures are computed
  (ADR-0054, amendment of 2027-01-01, point 2).

  A computation basis says two kinds of things: what holds for this answer (its
  window, its reference, what it had to leave out) and what holds for every
  answer of the read. An agent pays for the second again with each call. Asked
  for `short`, an answer leaves out the sentences it shares with every other
  one and names each by its key path in `omitted`, so a reader sees that the
  figure has a basis and which part of it was not read. `full`, the default,
  answers everything; any other value is a 422.

  Which sentences are the same in every answer is not guessed from a name or a
  length. `standing_sentences.txt` holds, for each route, the key path and the
  digest of each of them, and a text is left out only where both match. A
  sentence that changes with the answer, or in the code, differs from what is
  registered and is answered: the short form can be longer than it needs to be,
  never silently wrong.
  `test/portfolixir_web/controllers/api_v1_basis_param_test.exs` holds the file
  against the reads in worlds that differ, and writes it.

  One plug for every route, so that no controller knows of it: it takes the
  parameter off the request and shortens the finished answer. A route the file
  does not name does not take the parameter.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Jason.OrderedObject
  alias PortfolixirWeb.Api.V1.StandingSentences

  @registry Path.join(__DIR__, "standing_sentences.txt")
  @external_resource @registry

  # route => %{key path => digest}
  @sentences @registry
             |> File.read!()
             |> StandingSentences.parse()
             |> Enum.group_by(&elem(&1, 0), &{elem(&1, 1), elem(&1, 2)})
             |> Map.new(fn {route, sentences} -> {route, Map.new(sentences)} end)

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(%Plug.Conn{method: "GET", query_params: %{"basis" => basis}} = conn, _opts) do
    route = route(conn)

    cond do
      not is_map_key(@sentences, route) -> conn
      basis in ["full", ""] -> without_basis(conn)
      basis == "short" -> conn |> without_basis() |> register_before_send(&shorten(&1, route))
      true -> refuse(conn)
    end
  end

  def call(conn, _opts), do: conn

  @doc "The routes that take `basis`, without their /api/v1."
  @spec routes() :: [String.t()]
  def routes, do: Map.keys(@sentences)

  @doc """
  The JSON answer `body` of `route` (without its `/api/v1`) with its standing
  sentences left out and named in `omitted`.
  """
  @spec short(String.t(), iodata()) :: iodata()
  def short(route, body) do
    answer = body |> IO.iodata_to_binary() |> Jason.decode!(objects: :ordered_objects)
    {kept, omitted} = leave_out(answer.values, "", Map.get(@sentences, route, %{}))
    Jason.encode_to_iodata!(%OrderedObject{values: kept ++ [{"omitted", omitted}]})
  end

  # An answer that is no figure, a 404 or a refusal, has no basis.
  defp shorten(%Plug.Conn{status: 200} = conn, route),
    do: %{conn | resp_body: short(route, conn.resp_body)}

  defp shorten(conn, _route), do: conn

  # Objects are walked, lists are not: two rows of one list may say two things
  # under one key.
  defp leave_out(values, above, sentences) do
    {kept, omitted} =
      Enum.flat_map_reduce(values, [], fn {key, value}, omitted ->
        path = above <> key

        case value do
          %OrderedObject{values: inner} ->
            {inner, more} = leave_out(inner, path <> ".", sentences)
            {[{key, %OrderedObject{values: inner}}], [more | omitted]}

          text when is_binary(text) and is_map_key(sentences, path) ->
            if sentences[path] == StandingSentences.digest(text),
              do: {[], [path | omitted]},
              else: {[{key, text}], omitted}

          other ->
            {[{key, other}], omitted}
        end
      end)

    {kept, omitted |> Enum.reverse() |> List.flatten()}
  end

  # The reads that refuse a parameter they do not know never see this one.
  defp without_basis(conn) do
    %{
      conn
      | query_params: Map.delete(conn.query_params, "basis"),
        params: Map.delete(conn.params, "basis")
    }
  end

  defp refuse(conn) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: %{basis: ["must be short or full"]}})
    |> halt()
  end

  defp route(%Plug.Conn{private: %{phoenix_router: router}} = conn) do
    case Phoenix.Router.route_info(router, "GET", conn.path_info, conn.host) do
      %{route: "/api/v1" <> route} -> route
      _elsewhere -> nil
    end
  end
end
