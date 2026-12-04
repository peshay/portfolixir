defmodule PortfolixirWeb.Api.V1.SecurityController do
  use PortfolixirWeb, :controller

  plug(PortfolixirWeb.Api.V1.BodyObject, "security" when action in [:create, :update])

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Knowledge
  alias Portfolixir.Portfolios.Bonds
  alias PortfolixirWeb.Api.V1.ClosedBody
  alias PortfolixirWeb.Api.V1.FieldSelection
  alias PortfolixirWeb.Api.V1.IntegerParam
  alias PortfolixirWeb.Api.V1.JSON
  alias PortfolixirWeb.Api.V1.ListLimit
  alias PortfolixirWeb.Api.V1.MergedAway
  alias PortfolixirWeb.Api.V1.NewsIdentityParam
  alias PortfolixirWeb.Api.V1.PolicyConflict
  alias PortfolixirWeb.Api.V1.ReferencedConflict
  alias PortfolixirWeb.Api.V1.SinceParam
  alias PortfolixirWeb.Api.V1.TextParam

  @sortable_fields Map.new(SecurityFields.sortable(), fn field ->
                     {Atom.to_string(field.key), field.key}
                   end)

  # #732 (extending FR-37): the sparse fieldset resolves against the FULL
  # projection's field list and, when present, supersedes `projection=` — a
  # sparse fieldset IS a projection, chosen field by field.
  # #771: sized above a realistic catalog, a bound rather than a page.
  @default_limit 5_000
  @max_limit 20_000

  @fields_whitelist FieldSelection.whitelist(JSON.security_fields())

  def index(conn, params) do
    with {:ok, opts} <- list_opts(params),
         {:ok, data_quality} <- data_quality_param(params),
         {:ok, serializer} <- listing_serializer(params),
         {:ok, fields} <- FieldSelection.parse(params, @fields_whitelist),
         {:ok, since} <- SinceParam.parse_page(params),
         :ok <- SinceParam.refuse_offset(params, since) do
      serializer = fields_serializer(fields, serializer)
      limit = Keyword.fetch!(opts, :limit)

      # K17: one row past the limit tells a full page from the whole answer.
      {securities, truncated} =
        opts
        |> Keyword.put(:limit, ListLimit.fetch(limit))
        |> put_updated_since(since)
        |> list_by(data_quality)
        |> ListLimit.page(limit)

      envelope =
        %{data: Enum.map(securities, serializer), limit: limit, truncated: truncated}
        |> put_findings(data_quality, securities)

      page = %{has_more: truncated, last: last_stamp(securities)}
      json(conn, SinceParam.put_page_envelope(envelope, since, page))
    else
      {:refused, errors} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: errors})

      {:error, field} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: %{field => ["is invalid"]}})
    end
  end

  # A delta read is a page (K17): oldest change first, after the cursor.
  defp put_updated_since(opts, nil), do: opts
  defp put_updated_since(opts, since), do: Keyword.put(opts, :delta, SinceParam.cursor(since))

  defp last_stamp([]), do: nil
  defp last_stamp(rows), do: rows |> List.last() |> then(&{&1.updated_at, &1.id})

  defp fields_serializer(nil, serializer), do: serializer

  defp fields_serializer(fields, _serializer),
    do: &(&1 |> JSON.security() |> FieldSelection.take(fields))

  # The data-quality predicates (#705). Routed through `Catalog.DataQuality` so
  # the agent's set is the SAME set the dashboard counts and the securities page
  # links to — the point of the story was that there were three copies of the
  # rule and only two of them had a caller.
  #
  # #1186: a metric sort (latest_price and the other quote figures) sorts the
  # enriched rows and pages after it, as the data-quality sets do; the plain
  # query would fall back to name order. A delta read keeps its change order.
  defp list_by(opts, nil) do
    if Catalog.metric_sort?(opts[:sort]) and is_nil(opts[:delta]) do
      opts |> Catalog.list_securities_with_metrics() |> Enum.map(& &1.security)
    else
      Catalog.list_securities(opts)
    end
  end

  defp list_by(opts, id) do
    id
    |> DataQuality.list(opts)
    |> Enum.map(& &1.security)
  end

  # #1101 (plan D-7; the AGENTS.md metric rule): implausible_quote names a
  # ratio, so its rule travels in the envelope, with each listed security's
  # finding — the booking it contradicts, and since #1414 whether the
  # security is held — for the agent to check, as Wealth's note names it
  # for the operator.
  defp put_findings(envelope, "implausible_quote", securities) do
    Map.merge(envelope, %{
      findings:
        securities
        |> DataQuality.implausible_quote_findings()
        |> Enum.map(&JSON.implausible_quote_finding/1),
      computation_basis: DataQuality.computation_basis("implausible_quote")
    })
  end

  # #1415 (Sprint 28 Q3): currency_mismatch names a stored statement of the
  # provider, so each listed security's — what was stated and when — and the
  # set's rule travel in the envelope, for the agent to check.
  defp put_findings(envelope, "currency_mismatch", securities) do
    Map.merge(envelope, %{
      findings:
        securities
        |> DataQuality.currency_mismatch_findings()
        |> Enum.map(&JSON.currency_mismatch_finding/1),
      computation_basis: DataQuality.computation_basis("currency_mismatch")
    })
  end

  # --- S35 L2 begin ---
  # #1494 (N-06): the rows carry their stored asset_class already; the
  # envelope says what the set lists and what the operator does, as a
  # ledger check's read does. Nothing is rewritten.
  defp put_findings(envelope, "asset_class_outside_set" = id, _securities) do
    Map.merge(envelope, %{note: DataQuality.note(id), remedy: DataQuality.remedy(id)})
  end

  # --- S35 L2 end ---

  defp put_findings(envelope, _data_quality, _securities), do: envelope

  # String-keyed and whitelisted: a query param never mints an atom.
  defp data_quality_param(%{"data_quality" => ""}), do: {:ok, nil}

  defp data_quality_param(%{"data_quality" => id}) do
    if DataQuality.valid?(id), do: {:ok, id}, else: {:error, "data_quality"}
  end

  defp data_quality_param(_params), do: {:ok, nil}

  # FR-33: listings default to the slim whitelist projection;
  # `projection=full` opts back into the complete serializer. Named
  # `projection` (not `view`) because `view` means "bucket-view id" on the
  # analytics endpoints. An empty value counts as absent — the same leniency
  # every other param on this route applies. Anything else is a 422 rather
  # than a silent fallback.
  defp listing_serializer(params) do
    case Map.get(params, "projection", "slim") do
      value when value in ["slim", ""] -> {:ok, &JSON.security_listing/1}
      "full" -> {:ok, &JSON.security/1}
      _other -> {:error, "projection"}
    end
  end

  def show(conn, %{"id" => id}) do
    case Catalog.get_security(id) do
      # ADR-0050 §12: a merged-away security names the one it lives on.
      nil ->
        MergedAway.not_found(conn, :security, id)

      security ->
        # The detail carries the recorded former-ISIN aliases (ADR-0029 §3),
        # the thesis state derived from the research log (ADR-0044 §1) and,
        # for a bond, its reading with each metric's basis (#330, ADR-0052).
        detail =
          security
          |> Catalog.with_identifier_aliases()
          |> Knowledge.with_thesis_state()
          |> Bonds.with_reading()

        json(conn, %{data: JSON.security(detail)})
    end
  end

  # Closing act, SEC4: the create reads the news identity as the update does,
  # through the same closed block.
  def create(conn, params) do
    with {:ok, attrs} <- NewsIdentityParam.parse(Map.get(params, "security", %{})),
         {:ok, security} <- Catalog.create_security(conn.assigns.actor, attrs) do
      conn
      |> put_status(:created)
      |> json(%{data: JSON.security(security)})
    else
      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: changeset |> JSON.errors() |> NewsIdentityParam.errors()})

      {:error, errors} when is_map(errors) ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: errors})
    end
  end

  # ADR-0056 §2, §9 (Sprint 27, N8): the update also takes the news identity
  # as one block, `news_identity` {cik, aliases}, and `news_watch`; the block
  # is closed and its refusals name what the request sent
  # (`PortfolixirWeb.Api.V1.NewsIdentityParam`).
  #
  # ADR-0059 §4 (Sprint 29 H1): a PATCH that sends halving_chain answers
  # halving_events_deleted beside data, the halving events an unbinding or
  # rebinding deleted in the same write (0 when the chain stays).
  def update(conn, %{"id" => id} = params) do
    # #1356: a field beside the wrapper (`{"feed": "MANUAL"}`) is refused
    # with 422 naming it, as the news writes refuse one, where it was dropped
    # and the write answered 200 having changed nothing.
    with :ok <- ClosedBody.beside(conn, "security"),
         {:ok, attrs} <- NewsIdentityParam.parse(Map.get(params, "security", %{})),
         security when not is_nil(security) <- Catalog.get_security(id),
         {:ok, updated, report} <-
           Catalog.update_security(conn.assigns.actor, security, attrs, report: true) do
      body = %{data: JSON.security(updated)}

      json(
        conn,
        if(Map.has_key?(attrs, "halving_chain"), do: Map.merge(body, report), else: body)
      )
    else
      # ADR-0050 §12, and ADR-0059 §4 for a binding: a merged-away security
      # names the one it lives on.
      nil ->
        MergedAway.not_found(conn, :security, id)

      {:error, :not_found} ->
        not_found(conn)

      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: changeset |> JSON.errors() |> NewsIdentityParam.errors()})

      {:error, errors} when is_map(errors) ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{errors: errors})
    end
  end

  def delete(conn, %{"id" => id}) do
    case Catalog.get_security(id) do
      nil ->
        not_found(conn)

      security ->
        case Catalog.delete_security(conn.assigns.actor, security) do
          {:ok, _} ->
            send_resp(conn, :no_content, "")

          {:error, {:policy_rules, rules}} ->
            PolicyConflict.render(conn, rules, "security")

          {:error, {:referenced, referenced_by}} ->
            ReferencedConflict.render(conn, security, referenced_by)

          {:error, :raced} ->
            ReferencedConflict.render_raced(conn, security)

          {:error, :not_found} ->
            not_found(conn)

          {:error, %Ecto.Changeset{} = changeset} ->
            validation_error(conn, changeset)
        end
    end
  end

  defp list_opts(params) do
    with {:ok, query} <- text_param(params, "query"),
         {:ok, sort} <- sort_param(params),
         {:ok, holding_status} <- holding_status_param(params),
         {:ok, is_benchmark} <- benchmark_flag_param(params),
         {:ok, is_retired} <- retired_flag_param(params),
         {:ok, logo_status} <- logo_status_param(params),
         {:ok, limit} <- ListLimit.parse(params, @default_limit, @max_limit),
         {:ok, offset} <- offset_param(params) do
      opts =
        []
        |> put_if_present(:query, query)
        |> put_if_present(:sort, sort)
        |> put_if_present(:holding_status, holding_status)
        |> put_if_present(:is_benchmark, is_benchmark)
        |> put_if_present(:is_retired, is_retired)
        |> put_if_present(:logo_status, logo_status)
        |> put_if_present(:limit, limit)
        |> put_if_present(:offset, offset)

      {:ok, opts}
    end
  end

  # The text rule every writer meets (TextParam, G24 review round).
  defp text_param(params, key) do
    case TextParam.parse(params, key) do
      {:ok, text} -> {:ok, text}
      :error -> {:error, String.to_existing_atom(key)}
    end
  end

  defp logo_status_param(%{"logo_status" => status}) when status in ["missing", "present"] do
    {:ok, status}
  end

  defp logo_status_param(%{"logo_status" => ""}), do: {:ok, nil}
  defp logo_status_param(%{"logo_status" => _}), do: {:error, :logo_status}
  defp logo_status_param(_params), do: {:ok, nil}

  # #856: a stated upper bound, so a 20-digit offset is a 422 naming the
  # parameter rather than a DBConnection.EncodeError.
  defp offset_param(params) do
    case IntegerParam.parse(params, "offset", nil, IntegerParam.max_offset()) do
      {:ok, offset} -> {:ok, offset}
      {:error, _key} -> {:error, :offset}
    end
  end

  # ADR-0046 §4: the benchmark flag as a filter — "true" narrows to the
  # flagged securities, "false" leaves them out.
  defp benchmark_flag_param(%{"is_benchmark" => "true"}), do: {:ok, true}
  defp benchmark_flag_param(%{"is_benchmark" => "false"}), do: {:ok, false}
  defp benchmark_flag_param(%{"is_benchmark" => ""}), do: {:ok, nil}
  defp benchmark_flag_param(%{"is_benchmark" => _}), do: {:error, :is_benchmark}
  defp benchmark_flag_param(_params), do: {:ok, nil}

  # #1103: the retired flag as a filter, mirroring the benchmark flag, so an
  # agent finds what it retired in order to restore it. Beside a data_quality
  # set that leaves retired securities out, true matches nothing
  # (`DataQuality.list/2`).
  defp retired_flag_param(%{"is_retired" => "true"}), do: {:ok, true}
  defp retired_flag_param(%{"is_retired" => "false"}), do: {:ok, false}
  defp retired_flag_param(%{"is_retired" => ""}), do: {:ok, nil}
  defp retired_flag_param(%{"is_retired" => _}), do: {:error, :is_retired}
  defp retired_flag_param(_params), do: {:ok, nil}

  defp holding_status_param(%{"holding_status" => status})
       when status in ["all", "held", "not_held"] do
    {:ok, status}
  end

  defp holding_status_param(%{"holding_status" => ""}), do: {:ok, nil}
  defp holding_status_param(%{"holding_status" => _}), do: {:error, :holding_status}
  defp holding_status_param(_params), do: {:ok, nil}

  defp sort_param(%{"sort" => sort} = params) when is_binary(sort) do
    direction = Map.get(params, "direction", "asc")

    with {:ok, key} <- Map.fetch(@sortable_fields, sort),
         {:ok, dir} <- direction(direction) do
      {:ok, {key, dir}}
    else
      :error -> {:error, :sort}
    end
  end

  defp sort_param(_params), do: {:ok, nil}

  defp direction("asc"), do: {:ok, :asc}
  defp direction("desc"), do: {:ok, :desc}
  defp direction(_), do: :error

  defp put_if_present(opts, _key, nil), do: opts
  defp put_if_present(opts, _key, ""), do: opts
  defp put_if_present(opts, key, value), do: Keyword.put(opts, key, value)

  defp not_found(conn) do
    conn
    |> put_status(:not_found)
    |> json(%{errors: %{detail: "not found"}})
  end

  defp validation_error(conn, changeset) do
    conn
    |> put_status(:unprocessable_entity)
    |> json(%{errors: JSON.errors(changeset)})
  end
end
