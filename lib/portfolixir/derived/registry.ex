defmodule Portfolixir.Derived.Registry do
  @moduledoc """
  The registry of derived analytics (ADR-0039 §2).

  Every analytic that registers here is **eligible for any lifetime** — a
  curated list of "cacheable values" is explicitly rejected by the ADR. Which
  analytics actually run `:durable` is a configuration decision informed by
  measurement (`config :portfolixir, Portfolixir.Derived, lifetimes: [...]`),
  never an architectural one.

  Each entry carries its **computation version**: the data-version counter
  covers data changes, not code changes, so a formula change must bump this
  number or the durable layer would silently keep serving the old formula's
  results (ADR-0039 §5, "computation version in the key").
  """

  @lifetimes [:none, :request, :durable]

  # analytic_id => %{computation_version, default_lifetime}
  #
  # `:request` as the default is ADR-0032's memo carried forward: everything
  # registered gets the volatile memo for free; `:durable` is opted into per
  # analytic via configuration (the C3 activation).
  # Computation versions. Bumped whenever the SHAPE or the arithmetic of a
  # stored payload changes, because the data-version counter covers data
  # changes and not code changes -- without the bump the durable tier keeps
  # serving rows computed by the old formula.
  #
  # v2 (2026-08-18, #708): every walk point gained `trade_costs`. A row stored
  # at v1 has points without it, and the snapshot comparison's pre-cost chain
  # would read those as a silent zero -- a cost figure of zero is exactly the
  # wrong answer, because it claims the changes were free.
  #
  # v3 (2026-09-15, #779 and #610, Sprint 11 Lane X): a delivery carrying a
  # booked price enters the day's flow and the lot queue at that price, and a
  # retired security's stale quote no longer counts as a measurement. Both
  # move `flow` and `basis` on stored points, so rows computed at v2 must not
  # be served.
  #
  # v4 (2026-10-05, #1055, Sprint 19 PR α M3): a point on which a cash
  # balance counted zero for want of a rate path carries `unvalued_cash`,
  # and such a walk carries the accounts' names and their currencies' first
  # rate dates. No figure moves, but a row stored at v3 lacks the keys, and
  # its reads would name no account where one counted zero.
  # M4 (#1051) rides v4 inside the same PR: a cross-currency trade's fees and
  # taxes are read in its cash account's currency, not its price currency,
  # so `trade_costs` moves on such a trade's day (`value` and `flow` do not),
  # and a row stored at v3 would serve the old conversion. The snapshot
  # comparison reads `trade_costs` from the stored walk, so this version
  # covers it; no other registered analytic reads the figure.
  # v5 (Sprint 31 Z1, #1473, ADR-0051's amendment of 2026-11-21): the walk
  # reads a stored close of 0 or below as no price, as it reads a day
  # without a close: the last positive close carries over it, and a
  # position with none counts zero. `value`, `flow` and `basis` move on
  # every day such a close was valued, so a row stored at v4 must not be
  # served.
  # v6 (Sprint 33 D3, #1510, ADR-0027's amendment of 2026-12-03): in a walk
  # scoped to a view, a trade's fees and taxes are `trade_costs` when its
  # shares are in the view, no longer when its cash account is. The figure
  # moves on the day of every trade that straddles the view's boundary; the
  # view-bound snapshot comparison reads it, from `performance_analysis`
  # under the view's key for a portfolio narrowed by a view and from
  # `performance_view_analysis` across portfolios. An unscoped walk does not
  # move, but its rows share the analytic's version.
  # v7 (#1690, ADR-0010's amendment of 2026-12-24): a point on which value
  # entered or left the total for want of an exchange rate carries `unrated`,
  # which the return chain reads, and its `basis` no longer holds a step of
  # what enters that day. A v6 point reads the first rate as a gain. Every point
  # carries `round_trip` (#1706, the amendment of 2026-12-25), what went out for
  # units that came in the same day, and one of a single portfolio's walk
  # `round_trip_costs`, the trade costs in it. A v6 point has neither.
  @analytics %{
    performance_analysis: %{computation_version: 7, default_lifetime: :request},
    performance_view_analysis: %{computation_version: 7, default_lifetime: :request},
    # The contribution analysis (FR-41, ADR-0051 §12, Sprint 18 PR β): the
    # walk keeping each position apart inside a period's window. Its own
    # analytic per scope and period, keyed like the two walk analytics plus
    # the period -- the portfolio basis for a portfolio (optionally narrowed
    # by a view), the global basis for a view across all portfolios -- so the
    # walk analytics above keep their payload and their computation version
    # (ADR-0051 I9). `:request` by default; the ADR-0039 C3 measurement
    # decides any move to `:durable`. Only the fixed periods are memoised: a
    # custom range is computed on every read (E25 S4, G03).
    # v2 (2026-10-05, #1055): the table carries `unvalued_cash_accounts`; a
    # v1 payload lacks it. M4 (#1051) rides v2: a cross-currency trade's
    # position `costs`, and the settlement difference on
    # `cash_currency_effect` that balances them, read its fees and taxes in
    # its cash account's currency.
    # v3 (2026-10-08, #1154, Sprint 20 γ): every row carries the security's
    # `wkn`, which tells twins without an ISIN apart on the screen's table; a
    # v2 payload lacks it, and its rows would fall through to the number.
    # v4 (Sprint 21 α4, #928, ADR-0051's amendment of 2026-10-09): an
    # interest booking that names a security is that position's income, and
    # the interest line holds only the interest naming none; a v3 table puts
    # every coupon in the interest line.
    # v5 (Sprint 30 T1, ADR-0061 §4): every row carries `valued_days`, the
    # window days the walk valued the position, which the tops and flops
    # read to count a position valued on no day apart; a v4 row lacks it.
    # v6 (Sprint 30, #1472, ADR-0051's amendment of 2026-11-19): a row's
    # `unvalued_days` counts the baseline day, whose close is the start
    # value, when the position counted zero there; a v5 row of a position
    # whose first price or rate came on the window's first day reads 0 and
    # no reason, its whole value an unmarked contribution. The money lens's
    # finding 1 rides v6 inside the same PR: a price of 0 or below (a legacy
    # close) counts as no price for that count, its figure unchanged.
    # v7 (Sprint 31 Z1, #1473, ADR-0051's amendment of 2026-11-21): the walk
    # itself reads a close of 0 or below as no price, so a v6 row of a
    # position with such a close valued the units at it (its whole value a
    # contribution, marked); the count's own case for it is gone.
    # v8 (Sprint 33 D3, #1510, ADR-0051 §1's sentence of 2026-12-03): in a
    # view, a trade whose shares are in the view and whose cash account is
    # not carries its fees and taxes as its position's `costs`, and its
    # `net_flows` are the boundary flow less them; a v7 row kept the whole
    # boundary flow and no cost. A position's contribution does not move.
    # v9 (#1690, ADR-0051's amendment of 2026-12-24): the table carries the
    # line `unrated_value`, and a position starts with its currency's first
    # rate; a v8 table held that value in the currency effect on cash, in a
    # position's contribution and in its net flows.
    performance_contribution: %{computation_version: 9, default_lifetime: :request},
    performance_view_contribution: %{computation_version: 9, default_lifetime: :request},
    # The stacked value chart's bands (FR-53, I34 step 1, Sprint 29 P1): the
    # contribution walk keeping each window day's terms apart, grouped into
    # bands. Its own analytic per scope, period and request, keyed as the
    # contribution table is plus the request's level, sort, scale, category
    # filter and classification -- the portfolio basis for a portfolio, the
    # global basis for a view across portfolios. Every write that moves a
    # band moves its basis: the walk's own writes (bookings, quotes, rates),
    # and the classification, category, assignment and target writes, which
    # `BlastRadius` widens to every portfolio. `:request` by default, no C3
    # activation; only the fixed periods are memoised, as the contribution
    # table's are.
    # v2 (Sprint 31 Z1, #1473): the walk reads a close of 0 or below as no
    # price; a v1 band valued the units at it.
    # v3 (N-10, ADR-0054 §4): the basis names a category and a classification
    # by kind and id; a v2 payload's sentences carry their stored names. No
    # figure moves.
    # v4 (Sprint 33 D3, #1510): in a view, a trade whose shares are in the
    # view and whose cash account is not flows into its security's band at
    # its boundary flow less its fees and taxes, which the cash band now
    # carries, as for a trade wholly inside the view; a v3 band kept the
    # fee in the security's change.
    # v5 (ADR-0010's amendment of 2026-09-15): on scale=ttwror a band written
    # off whole at price 0 has its point of -100 % on that day; a v4 line
    # stopped the day before, without the loss.
    # v6 (#1690): what enters with a currency's first rate, or leaves for want
    # of one, is among a band's net flows; a v5 band read it as its change.
    # And `parent` counts a sale at the day's end (#1706).
    performance_bands: %{computation_version: 6, default_lifetime: :request},
    performance_view_bands: %{computation_version: 6, default_lifetime: :request},
    # The benchmark comparison (ADR-0046 §5, Sprint 11 Lane B): a read model
    # over a walk and a benchmark's price series, keyed under the global
    # basis because a benchmark the portfolio never held is outside the
    # portfolio's own blast radius.
    # v2 (E25 S4, G03): the stored value carries the walk it was built from
    # (`%{walk:, comparison:}`), checked on every hit instead of keyed.
    # v3 (2026-10-05, #1055): the comparison carries `unvalued_cash_accounts`;
    # a v2 payload lacks it.
    # v4 (Sprint 24 B1, ADR-0046 amended 2026-11-04): the comparison carries
    # `costs_paid`, the fees and taxes booked in its window and scope; a v3
    # payload lacks it.
    # v5 (Sprint 31 Z1, #1473): built from the walk, which reads a close of 0
    # or below as no price; a v4 comparison read the walk that valued it.
    # --- S33 D5 begin ---
    # v6 (Sprint 33 closing act, lane D, finding 2; ADR-0004's amendment of
    # 2026-12-03): a split counts from its date in the display basis too,
    # so the walk no longer multiplies a provider-adjusted close back up by
    # a split dated after today; a v5 comparison read the walk that did.
    # --- S33 D5 end ---
    # v7 (ADR-0034 §2): the MWR pair of a window of a few days is solved for
    # its own days; a v6 comparison lacks it where the year's rate lies above
    # 1000 or at -1, or read it off that rate already rounded.
    # v8 (ADR-0034, amendment of 2026-12-24): a window under a year that had
    # days without money states no MWR, each side judged by the money it held,
    # and the comparison carries why; a v7 payload stretched the pair and lacks
    # the two reasons.
    # v9 (#1690, ADR-0046's amendment of 2026-12-24): the plan invests what
    # entered the total with a currency's first rate and takes out what left
    # it; a v8 gap held it, and its TTWROR and MWR read it as a gain. And the
    # TTWROR counts what goes out at the day's end (#1706).
    benchmark_comparison: %{computation_version: 9, default_lifetime: :request},
    # The per-security derived metrics (ADR-0047 §8, Sprint 13 Lane A1).
    # `:none` is the DEFAULT WITH A REASON, not a placeholder. The portfolio
    # radius of a quote write is empty for a security no portfolio has ever
    # held -- precisely the security whose research metrics are most wanted --
    # so the portfolio bases cannot invalidate this analytic. The seam that
    # can now exists (#825): `DataVersion.security_basis/1`, bumped by
    # `after_quote_write/1` and by the security's own writes and splits. The
    # ADR-0039 C3 measurement that would justify moving to `:request` or
    # `:durable` is therefore AVAILABLE, NOT TAKEN; `SecurityMetrics` already
    # keys under the security basis, so the move is that measurement.
    security_metrics: %{computation_version: 1, default_lifetime: :none},
    # The halving cycles read (ADR-0060 §10, Sprint 29 H5): the windows, the
    # intervals and the analog band over one security's own closes and its
    # halving events, computed at every read and never stored. `:none` like
    # `security_metrics`, keyed under the security basis. Moving it off
    # `:none` needs more than the measurement: the halving events are written
    # as `security_event`, which `BlastRadius` lists as feeding no security
    # data, so the security basis does not move on a halving write today.
    security_cycles: %{computation_version: 1, default_lifetime: :none},
    # The per-portfolio and per-view derived metrics (ADR-0047 §8, Sprint 14
    # Lane A1): the walk-derived figures and the Top-N correlation matrix on
    # the risk read. `:request` like its neighbours, keyed under the portfolio
    # basis exactly as `performance_analysis` is -- every write that moves the
    # walk, a held security's quote or an exchange rate bumps that basis.
    # v2 (E25 S4, F72): the correlation matrix covers a bounded number of
    # leading names and says how many (`leading_names`); a v1 payload lacks it.
    # v3 (Sprint 31 Z1, #1473): the walk-derived figures read the walk's
    # daily series, which no longer values a close of 0 or below; a v2
    # volatility or drawdown read the old one.
    # --- S33 D5 begin ---
    # v4 (Sprint 33 closing act, lane D, finding 2): the walk's daily series
    # takes no split dated after today in a provider-adjusted close's
    # as-traded basis; a v3 volatility or drawdown read the series that did.
    # --- S33 D5 end ---
    # v5 (#1690): the daily returns read the walk's `unrated`; a v4 volatility
    # or drawdown holds the day of a currency's first rate as a move, and
    # judges a day on which money went out by what was left (#1706).
    portfolio_metrics: %{computation_version: 5, default_lifetime: :request},
    # The policy findings (ADR-0049 §5, Sprint 15 Lane A2): the operator's
    # rules evaluated over the reads above. `:request`, keyed under the
    # global basis AND the portfolio's rules counter (carried in the entry
    # key with the portfolio): a write that moves a measure bumps the first,
    # a rule write the second, and a finding that outlived an edited cap
    # would be a stale answer to the only question the read exists for.
    # The global basis, not the portfolio's (ADR-0049, amendment of
    # 2026-12-03; R-007, #1513): the valuation prices a security without a
    # close at the newest trade on the whole instance, so a trade in another
    # portfolio or a rate write in its currency moves a measure outside the
    # portfolio's own radius. No version move: the rule and the findings'
    # states are unchanged, and a fresh rebuild computes the same figure.
    # v2 (E25 S7, G30): a finding carries the author of its version; a v1
    # payload lacks it.
    # v3 (Sprint 31 Z1, #1473): the volatility and drawdown measures are read
    # off the portfolio metrics, which read the walk; a v2 finding evaluated
    # them over a walk that valued a close of 0 or below.
    # --- S33 D4 begin ---
    # v4 (Sprint 33 D4, #1509, ADR-0004's amendment of 2026-12-03): a
    # booking counts from its date, so the valuation, the holdings and the
    # cash balances the measures read leave out a booking dated after
    # today; a v3 finding evaluated a concentration, a cash share or a
    # drift that counted it.
    # --- S33 D4 end ---
    # --- S33 D5 begin ---
    # v5 (Sprint 33 D5, #1508, ADR-0010's amendment of 2026-12-03): the
    # valuation prices a held security at its price on today, the newest
    # close or priced booking, so a position traded after its last close
    # and a priced delivery with no close move the concentration, the cash
    # share and the drift the measures read; a v4 finding evaluated the
    # older close, or left the delivered position unvalued. The walk's
    # analytics do not move: it already read this rule (point 2).
    # --- S33 D5 end ---
    # --- S37 A2 begin ---
    # v6 (Sprint 37 A1 and A2, #1484, ADR-0040's amendment of 2026-12-05):
    # the drift a rule reads is the allocation's, and that moved for three
    # shapes of plan. A blank parent over targeted children counts with
    # them (A1), so the plan's sum and every drift under it moved, and a
    # drift on such a parent is evaluated where it was undetermined. The
    # cash target is a share of the whole and is not scaled (A2), so under
    # a plan short of 100 % with a cash target a category's or a position's
    # target counts × (1 − cash target) / (sum − cash target), where a v5
    # finding divided it by the sum.
    # --- S37 A2 end ---
    # v7 (ADR-0049 §2): the weight of a category without a target is the
    # allocation row's when an oversold holding takes it below zero; a v6
    # finding read 0 %, as for a category that holds nothing.
    # v8 (#1690): the volatility and drawdown measures read the portfolio
    # metrics of v5 (#1706 too); a v7 finding evaluated the first rate as a move.
    policy_findings: %{computation_version: 8, default_lifetime: :request}
  }

  @doc "All registered analytic ids."
  @spec analytics() :: [atom()]
  def analytics, do: Map.keys(@analytics)

  @doc "Whether `analytic_id` is registered."
  @spec registered?(atom()) :: boolean()
  def registered?(analytic_id), do: Map.has_key?(@analytics, analytic_id)

  @doc "The computation version of a registered analytic. Raises for unknown ids."
  @spec computation_version!(atom()) :: pos_integer()
  def computation_version!(analytic_id) do
    entry(analytic_id).computation_version
  end

  @doc """
  The configured lifetime of an analytic: the `:lifetimes` configuration entry
  where one is set, the registry default otherwise. With the derived layer
  disabled everything is `:none` — one "off" state, exactly like ADR-0032's
  cache switch. Raises for unknown ids and for invalid configured lifetimes.
  """
  @spec lifetime(atom()) :: :none | :request | :durable
  def lifetime(analytic_id) do
    default = entry(analytic_id).default_lifetime

    if Portfolixir.Derived.enabled?() do
      :portfolixir
      |> Application.get_env(Portfolixir.Derived, [])
      |> Keyword.get(:lifetimes, [])
      |> Keyword.get(analytic_id, default)
      |> validate_lifetime(analytic_id)
    else
      :none
    end
  end

  defp entry(analytic_id) do
    case Map.fetch(@analytics, analytic_id) do
      {:ok, entry} ->
        entry

      :error ->
        raise ArgumentError,
              "unregistered derived analytic #{inspect(analytic_id)} — register it in " <>
                "#{inspect(__MODULE__)} with a computation version (ADR-0039 §2)"
    end
  end

  defp validate_lifetime(lifetime, _analytic_id) when lifetime in @lifetimes, do: lifetime

  defp validate_lifetime(other, analytic_id) do
    raise ArgumentError,
          "invalid derived lifetime #{inspect(other)} configured for " <>
            "#{inspect(analytic_id)} — expected one of #{inspect(@lifetimes)}"
  end
end
