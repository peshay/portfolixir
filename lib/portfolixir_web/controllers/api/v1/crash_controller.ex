defmodule PortfolixirWeb.Api.V1.CrashController do
  @moduledoc """
  The crash windows over the API (FR-54, ADR-0058 §9; Sprint 29, C5), each
  answer rendered by `PortfolixirWeb.Api.V1.CrashJSON` from
  `Portfolixir.Crashes`:

    * `GET /api/v1/crashes` — the windows the rule detects over the crash
      benchmark's closes, each with its name; the manual windows; the names
      whose key matches no window detected now (`unmatched_names`); the
      crash benchmark, or `reason` when none is chosen; the rule's
      computation basis. `min_depth` (`crash`, the default, or `dip` for the
      falls from 5 % too; the amendment of 2027-01-01, J2).
    * `GET /api/v1/crashes/comparison` — the newest windows side by side, a
      row per security and a cell per window, with the crash benchmark's own
      row and two counts over the finished windows, each with its n (the
      amendment of 2027-01-01, J3 to J5). `universe` as below, `min_depth` as
      above, `windows` (default 8, at most 20), `include_manual` (`true` shows
      the manual windows too), `order` (`fell_less`, the default, `back_first`,
      `name`, or `return:<key>`, `rise:<key>` or `days_back:<key>`) and `limit`
      (default 8, capped at 50 and echoed, `truncated` beside it).
    * `GET /api/v1/crashes/:key/rankings` — one list of the window `key`:
      `list` (`losers`, the default, `winners` or `rebounders`), `universe`
      (`catalogue`, the default; `held`, the securities held today in any
      depot; or `view:<id>`, the securities the view holds today), `limit` (default 8, capped at 50 and echoed) and
      `include_unanswered` (`true` lists the securities without an answer)
      and `projection` (`slim`, the default: each entry without its closes
      and without the benchmark's return, which `reference` carries once;
      `full`: the whole audit trail, the answer as it read before I45).
    * `PUT /api/v1/crashes/:key` — `{"window": {"name"}}` names a detected
      window (`d:<benchmark_security_id>:<start>`), or renames it;
      `{"window": {name, start, trough}}`, any of them, edits a manual one
      (`m:<id>`).
    * `POST /api/v1/crashes` — `{"window": {name, start, trough}}` draws a
      manual window (201); `{"window": {from_name, trough, name?}}` makes
      the name stored under the detected key `from_name`, which no window
      detected now carries, into a manual window from its stored start and
      the trough given (the amendment's F1), and deletes the name.
    * `DELETE /api/v1/crashes/:key` — a detected key's name, or a manual
      window.

  Every read and write is closed: a parameter or field it does not take
  answers 422 naming it. A key that names no window (or, for a delete, no
  name or manual window) answers 404, as does a view that does not exist.
  Every write is journaled under the request's token.
  """
  use PortfolixirWeb, :controller

  alias Portfolixir.Crashes
  alias Portfolixir.Crashes.Comparison
  alias Portfolixir.Crashes.Rankings
  alias PortfolixirWeb.Api.V1.ClosedBody
  alias PortfolixirWeb.Api.V1.CrashJSON
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit

  plug(PortfolixirWeb.Api.V1.BodyObject, "window" when action in [:create, :update])

  @index_params ~w(min_depth)
  @comparison_params ~w(universe min_depth windows include_manual order limit)
  @rankings_params ~w(list universe limit include_unanswered projection)
  @default_limit 8
  @name_fields ~w(name)
  @manual_fields ~w(name start trough)
  @from_name_fields ~w(from_name name trough)
  # A detected window's key as the read spells it (the MCP schema's
  # pattern): any other string is no key, and is answered with the form.
  @detected_key ~r/\Ad:[1-9][0-9]*:[0-9]{4}-[0-9]{2}-[0-9]{2}\z/

  def index(conn, _params) do
    with :ok <- closed_read(conn, @index_params),
         {:ok, min_depth} <- min_depth(conn.query_params) do
      json(conn, %{data: CrashJSON.windows(Crashes.list_windows(min_depth: min_depth))})
    else
      {:error, errors} -> ClosedBody.refuse(conn, errors)
    end
  end

  def comparison(conn, _params) do
    params = conn.query_params

    with :ok <- closed_read(conn, @comparison_params),
         {:ok, opts} <- comparison_opts(params),
         {:ok, payload} <- Crashes.comparison(defaulted(params, "universe", "catalogue"), opts) do
      json(conn, %{data: CrashJSON.comparison(payload, opts[:limit])})
    else
      {:error, refusal} -> refuse(conn, refusal)
    end
  end

  def rankings(conn, %{"key" => key}) do
    params = conn.query_params

    with :ok <- closed_read(conn, @rankings_params),
         {:ok, opts} <- rankings_opts(params),
         {:ok, projection} <- projection(params),
         {:ok, payload} <- Crashes.rankings(key, defaulted(params, "universe", "catalogue"), opts) do
      json(conn, %{data: CrashJSON.rankings(payload, projection)})
    else
      {:error, refusal} -> refuse(conn, refusal)
    end
  end

  def update(conn, %{"key" => key} = params) do
    with {:ok, fields} <- put_fields(key),
         :ok <- ClosedBody.check(conn, "window", fields),
         {:ok, written} <- Crashes.put_window(conn.assigns.actor, key, window(params)) do
      json(conn, %{data: CrashJSON.written(written)})
    else
      {:error, refusal} -> refuse(conn, refusal)
    end
  end

  def create(conn, params) do
    attrs = window(params)
    from_name? = Map.has_key?(attrs, "from_name")

    with :ok <- ClosedBody.check(conn, "window", create_fields(from_name?)),
         {:ok, written} <- create_window(conn.assigns.actor, attrs, from_name?) do
      conn
      |> put_status(:created)
      |> json(%{data: CrashJSON.written(written)})
    else
      {:error, refusal} -> refuse(conn, refusal)
    end
  end

  def delete(conn, %{"key" => key}) do
    with :ok <- ClosedBody.check(conn, nil, []),
         {:ok, deleted} <- Crashes.delete_window(conn.assigns.actor, key) do
      json(conn, %{data: CrashJSON.deleted(deleted)})
    else
      {:error, refusal} -> refuse(conn, refusal)
    end
  end

  # --- the read's parameters ---

  defp closed_read(conn, params) do
    body = if is_map(conn.body_params), do: conn.body_params, else: %{}

    case ClosedBody.unknown(Map.merge(conn.query_params, body), params, "this read") do
      empty when empty == %{} -> :ok
      errors -> {:error, errors}
    end
  end

  # The least depth a read answers (the amendment of 2027-01-01, J2): the
  # crashes unless the caller asks from the dips.
  defp min_depth(params) do
    case Map.get(params, "min_depth") do
      value when value in [nil, "", "crash"] -> {:ok, :crash}
      "dip" -> {:ok, :dip}
      _other -> {:error, %{min_depth: ["is invalid: crash or dip"]}}
    end
  end

  defp comparison_opts(params) do
    with {:ok, min_depth} <- min_depth(params),
         {:ok, windows} <- windows(params),
         {:ok, include_manual} <- flag(params, "include_manual"),
         {:ok, limit} <- limit(params) do
      {:ok,
       [
         min_depth: min_depth,
         windows: windows,
         include_manual: include_manual,
         order: defaulted(params, "order", Comparison.default_order()),
         limit: limit
       ]}
    end
  end

  # How many windows stand side by side: refused above the most, not capped,
  # because a cut would drop the falls the caller named.
  defp windows(params) do
    with value when value not in [nil, ""] <- Map.get(params, "windows"),
         true <- is_binary(value),
         {count, ""} <- Integer.parse(value),
         true <- count in 1..Comparison.max_windows() do
      {:ok, count}
    else
      absent when absent in [nil, ""] -> {:ok, Comparison.default_windows()}
      _other -> {:error, :invalid_windows}
    end
  end

  defp rankings_opts(params) do
    with {:ok, limit} <- limit(params),
         {:ok, include_unanswered} <- flag(params, "include_unanswered") do
      {:ok,
       [
         list: defaulted(params, "list", "losers"),
         limit: limit,
         include_unanswered: include_unanswered
       ]}
    end
  end

  # The limit family's contract (#771): absent or blank the default, above
  # the maximum capped (and echoed in the answer), zero or text refused.
  defp limit(params) do
    case ListLimit.parse(params, @default_limit, Rankings.max_limit()) do
      {:ok, limit} -> {:ok, limit}
      {:error, :limit} -> {:error, %{limit: ["is invalid: a positive integer, at most 50"]}}
    end
  end

  defp flag(params, name) do
    case Map.get(params, name) do
      value when value in [nil, "", "false"] -> {:ok, false}
      "true" -> {:ok, true}
      _other -> {:error, %{name => ["is invalid: true or false"]}}
    end
  end

  # I45, as securities.list reads it (FR-33): slim by default, an empty
  # value counted as absent, full the whole answer, anything else refused.
  defp projection(params) do
    case Map.get(params, "projection") do
      value when value in [nil, "", "slim"] -> {:ok, :slim}
      "full" -> {:ok, :full}
      _other -> {:error, %{projection: ["is invalid: slim or full"]}}
    end
  end

  defp defaulted(params, key, default) do
    case Map.get(params, key) do
      value when value in [nil, ""] -> default
      value -> value
    end
  end

  # --- the writes ---

  defp window(params) do
    case Map.get(params, "window") do
      %{} = attrs when not is_struct(attrs) -> attrs
      _absent -> %{}
    end
  end

  # A detected window takes only a name; a manual one its fields; any other
  # key names nothing.
  defp put_fields("d:" <> _rest), do: {:ok, @name_fields}
  defp put_fields("m:" <> _rest), do: {:ok, @manual_fields}
  defp put_fields(_key), do: {:error, :not_found}

  defp create_fields(true), do: @from_name_fields
  defp create_fields(false), do: @manual_fields

  defp create_window(actor, attrs, false), do: Crashes.create_manual_window(actor, attrs)

  defp create_window(actor, %{"from_name" => key} = attrs, true) when is_binary(key) do
    if Regex.match?(@detected_key, key),
      do: from_name(actor, key, Map.delete(attrs, "from_name")),
      else: {:error, key_form()}
  end

  defp create_window(_actor, _attrs, true), do: {:error, key_form()}

  defp key_form,
    do: %{from_name: ["is invalid: a detected window's key, d:<benchmark_security_id>:<start>"]}

  defp from_name(actor, key, attrs) do
    case Crashes.manual_window_from_name(actor, key, attrs) do
      {:error, :not_found} ->
        {:error,
         %{from_name: ["names no stored name: a detected window's key under unmatched_names"]}}

      {:error, :name_has_window} ->
        {:error,
         %{
           from_name: [
             "names a window the rule still detects: it keeps its name (PUT /api/v1/crashes/:key)"
           ]
         }}

      answer ->
        answer
    end
  end

  # --- the refusals ---

  defp refuse(conn, :not_found), do: not_found(conn)
  defp refuse(conn, :view_not_found), do: not_found(conn)

  defp refuse(conn, :invalid_list),
    do: ClosedBody.refuse(conn, %{list: ["is invalid: losers, winners or rebounders"]})

  defp refuse(conn, :invalid_universe),
    do: ClosedBody.refuse(conn, %{universe: ["is invalid: catalogue, held or view:<id>"]})

  defp refuse(conn, :invalid_windows),
    do:
      ClosedBody.refuse(conn, %{
        windows: ["is invalid: a whole number from 1 to #{Comparison.max_windows()}"]
      })

  defp refuse(conn, :invalid_order),
    do:
      ClosedBody.refuse(conn, %{
        order: [
          "is invalid: fell_less, back_first, name, or return, rise or days_back with a " <>
            "window of this answer, as return:<key>"
        ]
      })

  defp refuse(conn, :invalid_limit),
    do: ClosedBody.refuse(conn, %{limit: ["is invalid: a positive integer, at most 50"]})

  defp refuse(conn, %Ecto.Changeset{} = changeset),
    do: ClosedBody.refuse(conn, JSON.errors(changeset))

  defp refuse(conn, {:unknown_fields, errors}), do: ClosedBody.refuse(conn, errors)
  defp refuse(conn, {:missing_fields, errors}), do: ClosedBody.refuse(conn, errors)
  defp refuse(conn, errors) when is_map(errors), do: ClosedBody.refuse(conn, errors)

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: "not found"}})
  end
end
