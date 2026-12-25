defmodule Portfolixir.Catalog.QuoteSync do
  @moduledoc """
  Background scheduler + on-demand entry point for quote history sync.

  The GenServer ticks every `interval_ms` (default 6 h) and calls
  `sync_all/1`, which fans out to one adapter per security based on
  `Security.provider`. Adapters implement
  `Portfolixir.Catalog.QuoteSync.Provider`.

  Hard rule: no real HTTP in tests. The test environment registers
  `Portfolixir.Catalog.QuoteSync.Fake` instead of CoinGecko/PortfolioPerformance.

  The scheduler is opt-in (`enabled?: true` in prod, `false` everywhere else).
  Use `sync_now/0` from the REPL to trigger an immediate sync; the UI and the
  API call `sync_all/1` and `sync_security/2`.
  """

  use GenServer
  require Logger

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.MarketDataBounds
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.SingleFlight

  @default_interval :timer.hours(6)

  @default_adapter_for %{
    "coingecko" => Portfolixir.Catalog.QuoteSync.Yahoo,
    "portfolio_performance" => Portfolixir.Catalog.QuoteSync.Yahoo
  }

  @skip_reasons [:missing_ticker, :missing_currency]

  # #1410 (Sprint 28 Q1): a feed the operator set to "Manual" or "None" is a
  # stop on every path, and the full run (the scheduled tick and "sync all")
  # also leaves a retired security alone; an explicit sync of one security
  # still fetches a retired one.
  @stopped_feeds ~w(MANUAL NONE)

  # -- public API ------------------------------------------------------------

  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  def child_spec(opts) do
    %{
      id: Keyword.get(opts, :name, __MODULE__),
      start: {__MODULE__, :start_link, [opts]},
      type: :worker,
      restart: :permanent
    }
  end

  @doc "Trigger an immediate background sync (returns :ok)."
  def sync_now(name \\ __MODULE__) do
    send(name, :tick)
    :ok
  end

  @doc """
  Synchronously sync all securities. Returns aggregate counts plus the
  per-security result list:
  `{:ok, %{ok: integer, skipped: integer, error: integer, results: list}}`.

  The full run, which the scheduled tick is too, asks no provider for a
  security whose `feed` is `MANUAL` or `NONE` (skipped, `:manual_feed`) or
  that is retired (skipped, `:retired`), as it asks none for one without a
  ticker (#1410).

  One catalog sync runs at a time across the node, whoever starts it — a
  page, a second window, the scheduled tick (security review 2026-10-12,
  H39): while one runs, another answers `{:error, :sync_in_progress}` at
  once and calls no provider.

  Options:
    * `:adapter_for` – `%{"provider_string" => module}` map, overrides config.
  """
  @spec sync_all(keyword()) :: {:ok, map()} | {:error, :sync_in_progress}
  def sync_all(opts \\ []) do
    case SingleFlight.run(:quote_sync_all, fn -> sync_all_unlocked(opts) end) do
      {:ok, result} -> result
      {:error, :in_progress} -> {:error, :sync_in_progress}
    end
  end

  defp sync_all_unlocked(opts) do
    adapter_for = Keyword.get(opts, :adapter_for, runtime_adapter_for())
    securities = Catalog.list_securities()

    results = Enum.map(securities, &sync_one(&1, adapter_for, opts, :full))
    counts = Enum.reduce(results, %{ok: 0, skipped: 0, error: 0}, &update_counts/2)

    {:ok, Map.put(counts, :results, results)}
  end

  @doc """
  Whether the quote sync can fetch `security`'s quotes: it has an adapter for
  the security's provider — the check `sync_security/2` and `sync_all/1` make
  before they fetch anything — and that adapter can ask its feed for this
  security (`c:Portfolixir.Catalog.QuoteSync.Provider.fetchable?/1`; Yahoo
  needs a ticker). Public for the release of manual quotes (Sprint 17 V2,
  T-9): where it is false the sync skips the security (`:no_provider_adapter`,
  `:missing_ticker`), so a date whose manual quote is released keeps no quote
  (closing act, γ D7). A security without a provider has none, and neither
  has one whose `feed` is `MANUAL` or `NONE`, which every sync skips
  (`:manual_feed`, #1410). `:adapter_for` overrides the configured map, as for
  the syncs.

  It answers before any fetch: a fetch can still fail.
  """
  @spec adapter?(Security.t(), keyword()) :: boolean()
  def adapter?(%Security{provider: provider} = security, opts \\ []) do
    adapter_for = Keyword.get(opts, :adapter_for, runtime_adapter_for())

    with false <- feed_stopped?(security),
         true <- is_binary(provider),
         adapter when is_atom(adapter) and not is_nil(adapter) <- Map.get(adapter_for, provider) do
      fetchable?(adapter, security)
    else
      _none -> false
    end
  end

  defp fetchable?(adapter, security) do
    if Code.ensure_loaded?(adapter) and function_exported?(adapter, :fetchable?, 1),
      do: adapter.fetchable?(security),
      else: true
  end

  @doc """
  Synchronously sync one security with the configured or provided adapter map.

  An explicit sync of one security: it fetches a retired security, which the
  full run skips, and stops, as every path does, at a `feed` of `MANUAL` or
  `NONE` (skipped, `:manual_feed`, #1410).
  """
  def sync_security(%Security{} = security, opts \\ []) do
    adapter_for = Keyword.get(opts, :adapter_for, runtime_adapter_for())
    sync_one(security, adapter_for, opts, :single)
  end

  # -- GenServer callbacks --------------------------------------------------

  @impl true
  def init(opts) do
    state = %{
      interval_ms: Keyword.get(opts, :interval_ms, @default_interval),
      enabled?: Keyword.get(opts, :enabled?, false),
      adapter_for: Keyword.get(opts, :adapter_for, @default_adapter_for)
    }

    if state.enabled?, do: schedule_tick(state.interval_ms)
    {:ok, state}
  end

  @impl true
  def handle_info(:tick, state) do
    Task.start(fn ->
      try do
        sync_all(adapter_for: state.adapter_for)
      rescue
        exception ->
          Logger.error("quote sync tick crashed: #{Exception.message(exception)}")
      end
    end)

    if state.enabled?, do: schedule_tick(state.interval_ms)
    {:noreply, state}
  end

  @impl true
  def handle_info(_msg, state), do: {:noreply, state}

  defp schedule_tick(interval_ms) do
    Process.send_after(self(), :tick, interval_ms)
  end

  # -- per-security sync ----------------------------------------------------

  # One sync of a security at a time, whichever path asks (E25, G04): while
  # one runs, another is skipped as sync_in_progress and calls no provider.
  # A stopped security (#1410) is skipped before any of it: no lock, no call.
  defp sync_one(%Security{} = security, adapter_for, opts, run) do
    case stop_reason(security, run) do
      nil -> sync_locked(security, adapter_for, opts)
      reason -> result(security, :skipped, reason)
    end
  end

  defp sync_locked(security, adapter_for, opts) do
    case SingleFlight.run({:quote_sync, security.id}, fn ->
           sync_unlocked(security, adapter_for, opts)
         end) do
      {:ok, result} -> result
      {:error, :in_progress} -> result(security, :skipped, :sync_in_progress)
    end
  end

  # The feed first: it stops every path, the retirement only the full run.
  defp stop_reason(security, run) do
    cond do
      feed_stopped?(security) -> :manual_feed
      run == :full and security.is_retired == true -> :retired
      true -> nil
    end
  end

  # Compared as the closed set spells it; a value an import carried in another
  # case or with spaces around it (`Feeds.label/1`'s case) is read the same.
  defp feed_stopped?(%Security{feed: feed}) when is_binary(feed),
    do: feed |> String.trim() |> String.upcase() |> then(&(&1 in @stopped_feeds))

  defp feed_stopped?(%Security{}), do: false

  defp sync_unlocked(%Security{provider: provider} = security, adapter_for, opts) do
    case Map.get(adapter_for, provider) do
      nil ->
        result(security, :skipped, :no_provider_adapter)

      adapter ->
        case safe_fetch(adapter, security, opts) do
          {:ok, rows} when is_list(rows) ->
            persist(security, rows, provider)

          # #1415 (Q3): the currency the provider stated is kept before the
          # rows are stored, and before a refusal (#1411) is reported.
          {:ok, rows, %{currency: currency}} when is_list(rows) ->
            keep_provider_currency(security, currency)
            persist(security, rows, provider)

          {:error, {:currency_mismatch, currency} = reason} ->
            keep_provider_currency(security, currency)

            Logger.warning(
              "quote fetch refused for security ##{security.id} via #{inspect(adapter)}: #{inspect(reason)}"
            )

            result(security, :error, reason)

          {:error, reason} when reason in @skip_reasons ->
            result(security, :skipped, reason)

          {:error, reason} ->
            Logger.warning(
              "quote fetch failed for security ##{security.id} via #{inspect(adapter)}: #{inspect(reason)}"
            )

            result(security, :error, reason)

          other ->
            Logger.warning(
              "quote fetch returned unexpected value for security ##{security.id} via #{inspect(adapter)}: #{inspect(other)}"
            )

            result(security, :error, {:unexpected_response, other})
        end
    end
  end

  # The stated currency is a record about the security, not a quote: a write
  # that fails (the row gone, a value that is not three letters) is logged and
  # leaves the sync's own answer as it is.
  defp keep_provider_currency(security, currency) when is_binary(currency) do
    case Catalog.put_provider_currency(
           Actor.system_job("quote_sync"),
           security,
           currency,
           DateTime.utc_now()
         ) do
      {:ok, _security} ->
        :ok

      {:error, reason} ->
        Logger.warning(
          "quote sync kept no provider currency for security ##{security.id}: #{inspect(reason)}"
        )
    end
  end

  defp keep_provider_currency(_security, _currency), do: :ok

  defp safe_fetch(adapter, security, opts) do
    adapter.fetch(security, opts)
  rescue
    exception ->
      {:error, {:adapter_exception, Exception.message(exception)}}
  catch
    kind, reason ->
      {:error, {:adapter_exit, {kind, reason}}}
  end

  defp persist(security, [], _provider), do: result(security, :ok, nil, 0)

  defp persist(security, rows, provider) do
    case drop_implausible(security, rows) do
      [] -> result(security, :ok, nil, 0)
      plausible -> upsert(security, plausible, provider)
    end
  end

  # Whatever an adapter returns, an implausible point (F26) is dropped here,
  # so one bad point never fails the security's batch.
  defp drop_implausible(security, rows) do
    {plausible, dropped} =
      Enum.split_with(rows, fn row ->
        is_map(row) and
          MarketDataBounds.plausible?(
            field(row, :date),
            field(row, :close),
            MarketDataBounds.close_column()
          )
      end)

    if dropped != [] do
      Logger.warning(
        "quote sync dropped #{length(dropped)} implausible provider point(s) for security ##{security.id}"
      )
    end

    plausible
  end

  defp field(row, key), do: Map.get(row, key, Map.get(row, Atom.to_string(key)))

  defp upsert(security, rows, provider) do
    case safe_upsert(security, rows, provider) do
      {:ok, count, skipped_manual} ->
        if skipped_manual > 0 do
          Logger.warning(
            "quote sync skipped #{skipped_manual} manual quote row(s) for security ##{security.id}: manual entries win over provider data"
          )
        end

        result(security, :ok, nil, count, skipped_manual)

      {:error, :persist_failed} ->
        result(security, :error, :persist_failed)

      {:error, reason} ->
        Logger.warning("quote upsert failed for security ##{security.id}: #{inspect(reason)}")
        result(security, :error, {:upsert_failed, reason})
    end
  end

  # A security whose quotes cannot be stored is that security's error, never
  # the end of the run (F28): the next security is still synced.
  defp safe_upsert(security, rows, provider) do
    Quotes.upsert_many(
      security.id,
      Enum.map(rows, &Map.put(&1, :source, provider)),
      protect_manual: true
    )
  rescue
    exception ->
      Logger.warning(
        "quote persistence failed for security ##{security.id}: #{Exception.message(exception)}"
      )

      {:error, :persist_failed}
  end

  defp result(security, status, reason, upserted \\ nil, skipped_manual \\ 0) do
    %{
      security_id: security.id,
      provider: security.provider,
      status: status,
      reason: reason,
      upserted: upserted,
      skipped_manual: skipped_manual
    }
  end

  defp update_counts(%{status: :ok}, acc), do: Map.update!(acc, :ok, &(&1 + 1))
  defp update_counts(%{status: :skipped}, acc), do: Map.update!(acc, :skipped, &(&1 + 1))
  defp update_counts(%{status: :error}, acc), do: Map.update!(acc, :error, &(&1 + 1))

  defp runtime_adapter_for do
    Application.get_env(:portfolixir, __MODULE__, [])
    |> Keyword.get(:adapter_for, @default_adapter_for)
  end
end
