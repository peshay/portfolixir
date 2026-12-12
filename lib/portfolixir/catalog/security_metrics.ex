defmodule Portfolixir.Catalog.SecurityMetrics do
  @moduledoc """
  The per-security derived metrics read (FR-39, [ADR-0047](../../docs/decisions/0047-derived-metrics-per-security-and-per-view.md)).

  The **shell** half of the engine/shell split (AR-2): it loads the security's
  split-adjusted close series (ADR-0028 §2) and hands it to
  `Portfolixir.Engines.PriceMetrics`, then wraps the answer in the computation
  basis the `AGENTS.md` metric rule requires **in the payload** — input series,
  reference, the treatment of gaps, and the assumptions the figures rest on.

  ## The series, and why it is not converted

  One input series: the security's own stored closes, in the **security's own
  currency** (ADR-0047 §1, identity I7). Converting to the base currency would
  fold the FX path into a figure that claims to be the instrument's own
  volatility, so nothing here reads an exchange rate. The portfolio-scope
  figures of FR-40 read a different series entirely — the daily valuation walk
  — and the two are never mixed.

  The whole stored history up to `as_of` is read rather than a fixed lookback:
  an SMA-200 needs 200 *closes*, which is roughly ten months of a daily series
  and a decade of a monthly one, so a calendar bound would silently refuse the
  sparse case.

  ## Lifetime `:none`, and the seam that now exists

  `security_metrics` registers with ADR-0039 §2 at lifetime **`:none`**
  (ADR-0047 §8). The portfolio bases cannot invalidate it:
  `BlastRadius.for_quote/1` answers *the portfolios that have ever transacted
  the security*, and for a security **no portfolio has ever held** — a
  benchmark, a watch-only candidate, exactly the security whose research
  metrics are most wanted — that list is empty.

  The per-security basis closes that gap (#825):
  `Portfolixir.Derived.DataVersion.security_basis/1` is bumped by every quote
  write for the security, by its own journaled edits and by splits booked for
  it — every input this read consumes. The seam exists; the move off `:none`
  does not follow from it. Whether caching is worth anything is the ADR-0039
  C3 measurement, which is now **available, not taken**. The read below is
  already keyed under the security basis, so taking the measurement and
  changing the registry default is the whole move.
  """

  import Ecto.Query

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Derived
  alias Portfolixir.Engines.PriceMetrics
  alias Portfolixir.Repo

  # Older than any stored quote: the read takes the whole history up to as_of.
  @series_floor ~D[1900-01-01]

  @doc """
  `{:ok, payload}` for one security, or `{:error, :not_found}`.

  Options:

    * `:as_of` — the day the metrics are computed as of; closes dated after it
      are not read. Defaults to `Portfolixir.Clock.today/0`, because "how has
      this priced lately" is a local calendar question (#609).
  """
  @spec for_security(integer() | String.t(), keyword()) ::
          {:ok, map()} | {:error, :not_found}
  def for_security(security_id, opts \\ [])

  def for_security(security_id, opts) when is_binary(security_id) do
    case Integer.parse(security_id) do
      {id, ""} -> for_security(id, opts)
      _ -> {:error, :not_found}
    end
  end

  def for_security(security_id, opts) when is_integer(security_id) do
    case Repo.one(from(s in Security, where: s.id == ^security_id)) do
      nil -> {:error, :not_found}
      %Security{} = security -> {:ok, compute(security, Keyword.get(opts, :as_of, Clock.today()))}
    end
  end

  @doc """
  The moving averages of `windows` as series over the security's whole stored
  history up to `as_of` — `{:ok, %{n => %{points, observations, required}}}`,
  or `{:error, :not_found}` (ADR-0047, amendment of 2026-12-12, point 2).

  Each series is `Portfolixir.Engines.PriceMetrics.sma_series/3` over the
  series `for_security/2` reads, so its last point is that read's `sma_n`.
  `points` are `%{date, value}` in decimals, one per close from the `n`-th on
  (`[]` when the history holds fewer than `n` closes); `observations` is how
  many closes the history holds and `required` the `n` a point needs, the
  two counts the `sma_n` figure carries. The chart cuts the series to the
  range it shows; the API does not serve it (point 3).

  Options: `:as_of`, as `for_security/2`.
  """
  @spec sma_series(integer(), [pos_integer()], keyword()) ::
          {:ok, %{pos_integer() => map()}} | {:error, :not_found}
  def sma_series(security_id, windows, opts \\ []) when is_integer(security_id) do
    case Repo.one(from(s in Security, where: s.id == ^security_id)) do
      nil ->
        {:error, :not_found}

      %Security{} = security ->
        as_of = Keyword.get(opts, :as_of, Clock.today())
        points = series(security, as_of)
        observations = PriceMetrics.closes_read(points, as_of)

        {:ok,
         Map.new(windows, fn n ->
           {n,
            %{
              points: PriceMetrics.sma_series(points, n, as_of),
              observations: observations,
              required: n
            }}
         end)}
    end
  end

  defp compute(%Security{} = security, %Date{} = as_of) do
    # Served through the derived-value axis (ADR-0039) as the
    # `:security_metrics` analytic. At the registry's `:none` lifetime this is
    # a plain call and the numbers are identical. The entry is keyed under the
    # security's own basis (#825), which every input of this read bumps — so
    # moving the lifetime, once ADR-0039 C3 is measured, needs no re-keying.
    {:fresh, metrics} =
      Derived.fetch(
        :security_metrics,
        Derived.security_basis(security.id),
        "#{security.id}:#{Date.to_iso8601(as_of)}",
        fn -> PriceMetrics.compute(series(security, as_of), as_of) end
      )

    %{
      security_id: security.id,
      security_name: security.name,
      currency_code: security.currency_code,
      as_of: as_of,
      latest_close: metrics.latest,
      computation_basis: computation_basis(security),
      metrics: Map.delete(metrics, :latest)
    }
  end

  defp series(%Security{} = security, %Date{} = as_of) do
    security.id
    |> Quotes.adjusted_range(@series_floor, as_of)
    |> Enum.map(&%{date: &1.date, close: &1.close})
  end

  # ADR-0039 C4 / AGENTS.md metric rule / ADR-0047 §6: the SHARED parts of the
  # basis sit once on the payload; the part that varies — the window — sits on
  # each metric beside its observation count, and the `window` line here says
  # so rather than naming a span no single metric was measured over.
  defp computation_basis(%Security{} = security) do
    %{
      input_series:
        "the security's own stored closes in the ADR-0028 §2 display basis " <>
          "(split-adjusted at read time; the stored rows are never mutated), in the " <>
          "security's own currency #{security.currency_code} — deliberately NOT converted " <>
          "to the base currency, because a price metric is a statement about the " <>
          "instrument and a conversion would fold the FX path into it (ADR-0047 §1)",
      window:
        "per metric: every metric carries the span it was measured over, or the span it " <>
          "was asked for when it refused, together with its observation count (ADR-0047 §6)",
      reference: nil,
      gaps:
        "a day with no stored close produces no return observation: returns are taken " <>
          "between consecutive stored closes and nothing is carried forward, because " <>
          "carrying a price forward and then differencing manufactures a calm 0 % day " <>
          "(ADR-0047 §5). A stored close of zero or below is not a price and is dropped " <>
          "before any metric reads the series, so the observation counts are prices " <>
          "actually read. Below its stated minimum a metric is null " <>
          "with insufficient_data and its observation count, never a number; a " <>
          "volatility whose square root the one float step cannot carry, a magnitude " <>
          "outside the double range that only implausible stored closes reach, is null " <>
          "without insufficient_data: undefined, not short of data (E25, F73). A " <>
          "max_drawdown of exactly 0 carries null peak_date, trough_date and recovery_date, " <>
          "without insufficient_data: the close never fell below its running peak, so no " <>
          "decline is named; a null recovery_date beside a negative value means not yet " <>
          "recovered. The minimums: " <>
          "#{PriceMetrics.min_return_observations()} return observations for volatility, " <>
          "n closes for an n-day moving average, 2 closes for the drawdown, and a close " <>
          "on or before the window's start for the momentum and the 52-week extremes. " <>
          "Momentum also refuses when the series does not reach FORWARD into the period " <>
          "— a history that stopped before the period began would otherwise report 0 % " <>
          "over a zero-day window",
      assumptions:
        "volatility is the POPULATION standard deviation of the window's simple daily " <>
          "returns (divided by the observation count, not by one less), annualized by " <>
          "√#{PriceMetrics.trading_days_per_year()} — the observations per year of a " <>
          "stored-close series (ADR-0047 §4). Distances, momentum and volatility are " <>
          "ratios, not percentages (0.05 is +5 %). The 52-week window is " <>
          "#{PriceMetrics.extremes_window_days()} days. Every figure is rounded at " <>
          "scale 6 on the way out; the square root is the one float operation of AR-3's " <>
          "island and nothing float is persisted"
    }
  end
end
