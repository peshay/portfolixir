defmodule Portfolixir.Portfolios.Performance.Benchmark do
  @moduledoc """
  The benchmark comparison (ADR-0046, issue #572, FR-9): a benchmark is a
  price series the portfolio's own flows are replayed into.

  Two benchmark kinds behind one interface — anything that yields a daily
  price in the base currency for every day of the walk:

    * `{:rate, annual_rate}` — a constant effective annual rate compounding
      daily from a base of 1 (Act/365; the savings-account alternative, and
      in v1 also how inflation is expressed);
    * `{:security, security}` — any catalog security with a stored quote,
      flagged `is_benchmark` or not (ADR-0046's amendment of 2026-11-07;
      `Portfolixir.Catalog.BenchmarkSecurity`), priced from its stored quotes in the current display basis
      (ADR-0028), each day converted to the base currency at the most recent
      stored EUR-hub rate on or before the day, exactly as the walk prices
      positions.

  Two comparisons, both Portfolio Performance's, over the same period the
  figures they sit next to use:

    * **bought once** — the benchmark rebased to the close before the window
      (or to the window's first day when the window opens with no value),
      drawn next to the portfolio's cumulative TTWROR; flow-neutral, so it
      answers "did my selection beat the index";
    * **savings plan** — the window's opening value and every external flow
      of the walk (ADR-0034 §1 at the same scope) invested into the
      benchmark at that day's price (a fixed rate: at par), and so is what
      entered or left the total for want of an exchange rate (ADR-0046,
      amendment of 2026-12-24). The synthetic
      end value against the real one is the figure that answers "was the
      effort worth it", beside the two IRRs `Portfolixir.Portfolios.Performance.IRR`
      solves on identical flows.

  Rules the replay inherits rather than invents: a day without a close
  carries the most recent close forward; a flow dated before the benchmark's
  first close is **excluded and named**, and the comparison states the window
  it covers (the portfolio figures are re-chained over that window, so both
  sides always speak about the same days). The synthetic portfolio is
  frictionless — no fees, no taxes — and the computation basis says so; the
  bias runs against the real portfolio, the conservative direction.

  Beside the gap, never inside it, every comparison carries `costs_paid`
  (ADR-0046, amended 2026-11-04): the fees and taxes the real portfolio
  booked in the requested window and the walk's scope, a cost counting
  where the cash account that paid it counts, summed by the cost facet's own
  series rule (`Portfolixir.Portfolios.Costs.paid/4`). It is the same for
  every benchmark of one request, is not subtracted from `end_value_delta`,
  and names no residual.

  Nothing is persisted (ADR-0046 §5): the comparison is memoised under
  ADR-0039's one mechanism as the `:benchmark_comparison` analytic — under
  the **global** basis, because a benchmark the portfolio never held lies
  outside the portfolio's own blast radius and every quote, rate or ledger
  write bumps the global basis.

  The one float in this module is the daily compounding factor of a fixed
  rate, `(1 + rate)^(1/365)`, derived once at the arithmetic boundary the
  way the IRR solver does and then compounded in `Decimal`; a rate of
  exactly 0 uses the exact factor 1, so the ADR's first identity — a 0 %
  savings plan ends at exactly the net invested capital — holds by
  construction.
  """

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.BenchmarkSecurity
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Derived
  alias Portfolixir.Fx
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Portfolios.Costs
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.IRR
  alias Portfolixir.Portfolios.Performance.Unrated

  @zero Decimal.new("0")
  @one Decimal.new("1")
  # The accepted rate lives inside the IRR solver's own domain (ADR-0034 §2:
  # the bisection bracket (-0.999999, 10]); beyond it the daily factor either
  # collapses to 0 (a rate a hair above -100 %) or leaves the float range.
  @min_rate Decimal.new("-0.999999")
  @max_rate Decimal.new("10")
  @hub "EUR"
  @gbx_per_gbp Decimal.new(100)
  @days_per_year 365
  # A whole basis point of a rate fraction (E25 S4, G03).
  @memo_rate_places 4
  # The engine's scale for a rate: `daily_rate_factor/1` rounds to it before
  # the float boundary, so a rate with more places is not what is computed.
  @engine_rate_places 15

  @type benchmark :: {:rate, Decimal.t()} | {:security, Security.t()}

  @doc """
  The comparison for one portfolio's walk.

  Options: `:period` (as `Performance.summarise/2`; default `"max"`),
  `:view` (a view id scoping the walk) and `:today`. Returns
  `{:ok, comparison}` or `{:error, :invalid_benchmark | :invalid_period |
  :view_not_found}`.
  """
  @spec for_portfolio(integer(), benchmark(), keyword()) :: {:ok, map()} | {:error, atom()}
  def for_portfolio(portfolio_id, benchmark, opts \\ []) when is_integer(portfolio_id) do
    period = Keyword.get(opts, :period, "max")

    with {:ok, benchmark} <- validate_benchmark(benchmark),
         :ok <- Performance.validate_period(period),
         %{} = analysis <- Performance.analysis(portfolio_id, Keyword.take(opts, [:view, :today])) do
      compare(analysis, period, benchmark, Keyword.take(opts, [:view]))
    end
  end

  @doc """
  The comparison for a bucket view's cross-portfolio walk
  (`Performance.view_analysis/2`); `view_id == nil` is the "Everything"
  scope. Options: `:period`, `:base_currency`, `:today`.
  """
  @spec for_view(integer() | nil, benchmark(), keyword()) :: {:ok, map()} | {:error, atom()}
  def for_view(view_id, benchmark, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    period = Keyword.get(opts, :period, "max")

    with {:ok, benchmark} <- validate_benchmark(benchmark),
         :ok <- Performance.validate_period(period),
         %{} = analysis <-
           Performance.view_analysis(view_id, Keyword.take(opts, [:base_currency, :today])) do
      compare(analysis, period, benchmark, [])
    end
  end

  @doc """
  Compares one `analysis` (a `Performance.analysis/2` or
  `Performance.view_analysis/2` result) over `period` with `benchmark`.

  `opts` may carry the `:view` a scoped portfolio walk was computed under —
  it is part of the memo identity, because the walk itself does not record
  it. Freshness (`as_of`, `stale`) is the analysis's own, annotated outside
  the memoised value (ADR-0039 C4). A comparison built from a **superseded**
  walk (the one a surface renders while the fresh walk computes) is never
  memoised: stored under the current data version it would be served as
  fresh after the write it does not contain (closing-act finding). The
  walk's own compute instant is checked on the memoised value for the same
  reason; it is not part of the key, where every recomputed walk would add an
  entry (E25 S4, G03). Only the fixed periods and whole-basis-point rates
  are memoised: a custom range or a finer rate is computed on every read, so
  a sweep of distinct values adds nothing to the memo.
  """
  @spec compare(map(), term(), benchmark(), keyword()) :: {:ok, map()} | {:error, atom()}
  def compare(analysis, period, benchmark, opts \\ []) do
    with {:ok, benchmark} <- validate_benchmark(benchmark),
         :ok <- Performance.validate_period(period),
         {:ok, cost_scope} <- cost_scope(analysis, opts) do
      comparison =
        if Map.get(analysis, :stale, false) or not memoisable?(analysis, period, benchmark) do
          build(analysis, period, benchmark, cost_scope)
        else
          walk = analysis.basis.computed_at

          {:fresh, %{comparison: comparison}} =
            Derived.fetch(
              :benchmark_comparison,
              Derived.global_basis(),
              entry_key(analysis, period, benchmark, opts),
              fn -> %{walk: walk, comparison: build(analysis, period, benchmark, cost_scope)} end,
              current?: &(&1.walk == walk)
            )

          comparison
        end

      {:ok,
       comparison
       |> Map.merge(%{
         as_of: analysis.basis.computed_at,
         stale: Map.get(analysis, :stale, false)
       })
       |> put_in([:computation_basis, :benchmark_security], standing(benchmark))}
    end
  end

  # ADR-0046's amendment of 2026-11-07, point 4: the basis says which kind of
  # security it read, flagged or a held or unheld catalog security. Read at
  # every request, outside the memo: a flag or a holding changes it without
  # touching the series the memo keeps.
  defp standing({:rate, _rate}), do: nil
  defp standing({:security, %Security{} = security}), do: BenchmarkSecurity.standing(security)

  # -- validation --------------------------------------------------------------

  @doc """
  Whether `rate` is a fixed annual rate the engine accepts: finite and
  between #{@min_rate} and #{@max_rate} (-99.9999 % to 1000 % p.a.), the IRR
  solver's own domain. The API parser and the page's selection plug share
  this one bound, so no stored selector can reach the arithmetic outside it.
  """
  @spec valid_rate?(term()) :: boolean()
  def valid_rate?(%Decimal{} = rate) do
    not Decimal.nan?(rate) and not Decimal.inf?(rate) and
      Decimal.compare(rate, @min_rate) != :lt and Decimal.compare(rate, @max_rate) != :gt
  end

  def valid_rate?(_other), do: false

  @doc """
  A rate as the engine computes it: inside `valid_rate?/1` and exact at the
  engine's scale (at most #{@engine_rate_places} decimal places, trailing
  zeros not counted), normalised to one spelling. Anything else is `:error`.
  A remembered selector passes through this on every read (E25 S4, F06).
  """
  @spec exact_rate(term()) :: {:ok, Decimal.t()} | :error
  def exact_rate(%Decimal{} = rate) do
    if valid_rate?(rate) and BoundedDecimal.decimal_places(rate) <= @engine_rate_places do
      normalized = Decimal.normalize(rate)
      {:ok, if(Decimal.equal?(normalized, @zero), do: @zero, else: normalized)}
    else
      :error
    end
  end

  def exact_rate(_other), do: :error

  @doc """
  Whether a read at `rate` may be memoised: a whole number of basis points
  (at most #{@memo_rate_places} decimal places of the fraction), the grain the
  page's rate field and an ordinary request use. A finer rate is computed on
  every read and never remembered, so distinct custom rates cannot fill the
  memo (E25 S4, G03).
  """
  @spec memoisable_rate?(Decimal.t()) :: boolean()
  def memoisable_rate?(%Decimal{} = rate),
    do: BoundedDecimal.finite?(rate) and BoundedDecimal.decimal_places(rate) <= @memo_rate_places

  defp validate_benchmark({:rate, %Decimal{} = rate}) do
    if valid_rate?(rate), do: {:ok, {:rate, rate}}, else: {:error, :invalid_benchmark}
  end

  defp validate_benchmark({:security, %Security{} = security}), do: {:ok, {:security, security}}
  defp validate_benchmark(_other), do: {:error, :invalid_benchmark}

  # -- memo identity ------------------------------------------------------------

  # A fixed period (a named one, or a calendar year the walk has reached) and
  # a security or a whole-basis-point rate: a finite set per scope.
  defp memoisable?(analysis, period, benchmark),
    do: fixed_period?(analysis, period) and memoisable_benchmark?(benchmark)

  defp fixed_period?(analysis, {:year, year}), do: year <= analysis.today.year
  defp fixed_period?(_analysis, period) when is_binary(period), do: true
  defp fixed_period?(_analysis, _range), do: false

  defp memoisable_benchmark?({:rate, rate}), do: memoisable_rate?(rate)
  defp memoisable_benchmark?({:security, _security}), do: true

  defp entry_key(analysis, period, benchmark, opts) do
    scope =
      if Map.has_key?(analysis, :view_id),
        do: "view:#{analysis.view_id || "unscoped"}",
        else: "portfolio:#{analysis.portfolio_id}|view=#{Keyword.get(opts, :view) || "unscoped"}"

    "scope=#{scope}|base=#{analysis.base_currency}|today=#{analysis.today}" <>
      "|period=#{period_key(period)}|benchmark=#{benchmark_key(benchmark)}"
  end

  defp period_key({:year, year}), do: "year:#{year}"
  defp period_key({:range, from, to}), do: "range:#{from}..#{to}"
  defp period_key(period) when is_binary(period), do: period

  defp benchmark_key({:rate, rate}),
    do: "rate:#{rate |> Decimal.normalize() |> Decimal.to_string(:normal)}"

  defp benchmark_key({:security, %Security{id: id}}), do: "security:#{id}"

  # -- the costs the real portfolio paid (ADR-0046, amended 2026-11-04) ----------

  # Whose costs the comparison sums, read off the same scope its walk read:
  # a view walk's instance-wide scope (nil: the total), or a portfolio walk
  # under the view it was computed with. A view that vanished since the walk
  # is the walk's own 404.
  defp cost_scope(%{view_id: view_id}, _opts) do
    case Buckets.load_global_scope(view_id) do
      {:error, :view_not_found} = error -> error
      scope -> {:ok, {:global, scope}}
    end
  end

  defp cost_scope(%{portfolio_id: portfolio_id}, opts) do
    case Buckets.load_scope(portfolio_id, Keyword.get(opts, :view)) do
      {:error, :view_not_found} = error -> error
      scope -> {:ok, {:portfolio, portfolio_id, scope}}
    end
  end

  # Over the REQUESTED window, its bounds read as the comparison reads them
  # (`Performance.summarise/2`), so every benchmark of one request carries
  # the same figure (point 1) even where its covered window is shorter.
  defp costs_paid(cost_scope, requested, base),
    do: Costs.paid(cost_scope, requested.start_date, requested.end_date, base)

  # -- the comparison -----------------------------------------------------------

  defp build(analysis, period, benchmark, cost_scope) do
    {:ok, requested} = Performance.summarise(analysis, period)
    costs = costs_paid(cost_scope, requested, analysis.base_currency)

    comparison =
      if is_nil(requested.start_date) do
        # Nothing to walk yet: the same honest emptiness as the performance
        # read, never an inverted window.
        empty(analysis, period, requested, benchmark, [])
      else
        prices =
          price_series(benchmark, requested, analysis.base_currency, rebase_wanted(requested))

        case coverage(requested, prices) do
          :none ->
            empty(analysis, period, requested, benchmark, flows_of(requested.series))

          {:ok, rebase_day, covered_start} ->
            covered(analysis, period, requested, benchmark, prices, rebase_day, covered_start)
        end
      end

    Map.put(comparison, :costs_paid, costs)
  end

  # The day the benchmark is rebased to: the close before the window, which
  # is what the window's opening value was struck at — or the window's first
  # day when it opens with no value, because then there is nothing earlier to
  # compare against. When that day has no price (the benchmark's history
  # starts later), the window shifts to the day after the first close and
  # the flows before it are the excluded ones.
  defp coverage(%{start_date: start_date, end_date: end_date} = requested, prices) do
    wanted = rebase_wanted(requested)

    if priced?(prices, wanted) do
      {:ok, wanted, start_date}
    else
      case Enum.find(Date.range(wanted, end_date), &priced?(prices, &1)) do
        nil ->
          :none

        first ->
          if Date.compare(first, end_date) == :eq,
            do: :none,
            else: {:ok, first, Date.add(first, 1)}
      end
    end
  end

  defp rebase_wanted(%{start_date: start_date, start_value: start_value}) do
    if Decimal.equal?(start_value, @zero), do: start_date, else: Date.add(start_date, -1)
  end

  defp priced?(prices, day), do: match?(%Decimal{}, Map.get(prices, day))

  defp covered(analysis, period, requested, benchmark, prices, rebase_day, covered_start) do
    summary =
      if Date.compare(covered_start, requested.start_date) == :eq do
        requested
      else
        {:ok, shifted} =
          Performance.summarise(analysis, {:range, covered_start, requested.end_date})

        shifted
      end

    # A flow dated on the rebase day is invested at that day's close — it is
    # inside the opening value the plan buys at that price — so only the
    # flows before the rebase day lose their own day and are named.
    excluded =
      requested.series
      |> Enum.filter(&(Date.compare(&1.date, rebase_day) == :lt))
      |> flows_of()

    # Every day from the rebase day on is priced: the close carries forward
    # and so does the rate, so a fetch cannot miss inside the window.
    rebase_price = Map.fetch!(prices, rebase_day)

    series =
      Enum.map(summary.series, fn point ->
        %{
          date: point.date,
          cumulative_return:
            Decimal.sub(Decimal.div(Map.fetch!(prices, point.date), rebase_price), @one)
        }
      end)

    opening_units = Decimal.div(summary.start_value, rebase_price)

    # The plan's series: the walk's days and the money of each, the value the
    # units bought so far at that day's price.
    {plan_series, units} =
      Enum.map_reduce(summary.series, opening_units, fn point, held ->
        price = Map.fetch!(prices, point.date)

        money = Unrated.money_in(point)

        units =
          if Decimal.equal?(money, @zero),
            do: held,
            else: Decimal.add(held, Decimal.div(money, price))

        {%{point | value: Decimal.mult(units, price)}, units}
      end)

    benchmark_end_value = Decimal.mult(units, Map.fetch!(prices, summary.end_date))
    window = Map.put(window(summary), :rebase_day, rebase_day)
    benchmark_rates = plan_rates(summary, plan_series, benchmark_end_value)

    %{
      portfolio_id: analysis.portfolio_id,
      view_id: Map.get(analysis, :view_id),
      period: period,
      base_currency: analysis.base_currency,
      benchmark: describe(benchmark),
      requested_window: window(requested),
      window: window,
      excluded_flows: excluded,
      bought_once: %{
        benchmark_return: List.last(series).cumulative_return,
        portfolio_ttwror: summary.ttwror,
        series: series
      },
      savings_plan: %{
        invested_capital: summary.invested_capital,
        portfolio_end_value: summary.end_value,
        benchmark_end_value: benchmark_end_value,
        end_value_delta: Decimal.sub(summary.end_value, benchmark_end_value),
        portfolio_irr: summary.irr,
        benchmark_irr: benchmark_rates.irr,
        # The non-annualized period pair (ADR-0034 §2), what a window shorter
        # than a year displays instead of the annualized rate.
        portfolio_mwr: summary.mwr,
        benchmark_mwr: benchmark_rates.mwr,
        # Why a side has none (ADR-0034, amendment of 2026-12-24).
        portfolio_mwr_reason: summary.mwr_reason,
        benchmark_mwr_reason: benchmark_rates.mwr_reason,
        benchmark_units: units
      },
      # #1055: the accounts that counted zero, named for the covered window
      # as the performance read names them.
      unvalued_cash_accounts: summary.unvalued_cash_accounts,
      computation_basis: computation_basis(benchmark, window, excluded)
    }
  end

  # The same dated flows and opening value, the plan's own values in place of
  # the real ones: identical vectors, so an identical benchmark solves to an
  # identical rate, and the plan's MWR is judged by the money the plan held
  # (ADR-0034, amendment of 2026-12-24). Where the portfolio has none for days
  # without money, the flows took the plan's out on the same days, and what it
  # still holds is its lead over the portfolio: it has none either.
  defp plan_rates(summary, plan_series, end_value) do
    rates = IRR.for_summary(%{summary | series: plan_series, end_value: end_value})

    if summary.mwr_reason == :days_without_money,
      do: %{rates | mwr: nil, mwr_reason: :days_without_money},
      else: rates
  end

  # Nothing to replay on any day: no cash flow on either side, the first of
  # the solver's reasons (`IRR.solve/2`).
  defp empty(analysis, period, requested, benchmark, excluded) do
    window = %{start_date: nil, end_date: requested.end_date, rebase_day: nil}

    %{
      portfolio_id: analysis.portfolio_id,
      view_id: Map.get(analysis, :view_id),
      period: period,
      base_currency: analysis.base_currency,
      benchmark: describe(benchmark),
      requested_window: window(requested),
      window: window,
      excluded_flows: excluded,
      bought_once: %{benchmark_return: nil, portfolio_ttwror: nil, series: []},
      savings_plan: %{
        invested_capital: nil,
        portfolio_end_value: nil,
        benchmark_end_value: nil,
        end_value_delta: nil,
        portfolio_irr: nil,
        benchmark_irr: nil,
        portfolio_mwr: nil,
        benchmark_mwr: nil,
        portfolio_mwr_reason: :too_few_cashflows,
        benchmark_mwr_reason: :too_few_cashflows,
        benchmark_units: nil
      },
      unvalued_cash_accounts: [],
      computation_basis: computation_basis(benchmark, window, excluded)
    }
  end

  defp window(%{start_date: start_date, end_date: end_date}),
    do: %{start_date: start_date, end_date: end_date}

  defp flows_of(points) do
    for %{date: date, flow: flow} <- points,
        not Decimal.equal?(flow, @zero),
        do: %{date: date, flow: flow}
  end

  defp describe({:rate, rate}), do: %{kind: :rate, annual_rate: rate}

  defp describe({:security, %Security{} = security}) do
    %{
      kind: :security,
      security_id: security.id,
      name: security.name,
      currency_code: security.currency_code
    }
  end

  # AGENTS.md analytics rule / ADR-0039 C4: the basis IN the payload — input
  # series, window, reference, the treatment of gaps — plus the frictionless
  # assumption ADR-0046 §2 requires the explanation line to state.
  defp computation_basis(benchmark, window, excluded) do
    %{
      input_series:
        "daily portfolio valuation derived from recorded transactions, stored quotes and " <>
          "stored EUR-hub exchange rates (ADR-0010) — the same walk the TTWROR and IRR of " <>
          "this scope read — and " <> series_text(benchmark),
      window: window,
      reference: reference_text(benchmark),
      gaps:
        "the benchmark carries the most recent positive close on or before each day forward " <>
          "(a stored close of 0 or below is not a price), converted at the most recent stored EUR-hub " <>
          "rate on or before the day; a day without a close or without a rate path to the base " <>
          "currency is unpriced. The benchmark is rebased at window.rebase_day — the close " <>
          "before the window, or the window's first day when it opens with no value — and a " <>
          "flow dated before the benchmark's first priced day is not replayed on its own day: " <>
          "it enters through the window's opening value and is listed in excluded_flows " <>
          "(#{length(excluded)} listed); window states the days the comparison covers and the " <>
          "portfolio figures are chained over the same window. A cash account whose non-zero " <>
          "balance counted zero for want of a rate path on a covered day or on the day before " <>
          "them is listed in unvalued_cash_accounts as on the performance read (#1055, " <>
          "ADR-0051 §10). What enters the portfolio's total with a currency's first rate, " <>
          "or leaves it for a currency without one (unrated_value on the performance read), " <>
          "is no gain and no loss of portfolio_ttwror; the plan invests it or takes it out " <>
          "on its day, and invested_capital contains it (ADR-0046, amendment of " <>
          "2026-12-24). The irr and mwr pairs are " <>
          "null as on the performance read, whose computation_basis.gaps names the cases, an " <>
          "irr above 1000 (100,000 % a year) among them, and never " <>
          "read at or below -1: a rate that rounds there reads -0.999999, the solver's floor; " <>
          "portfolio_mwr_reason and benchmark_mwr_reason name why an mwr is null, " <>
          "days_without_money where the window is under a year and held no money on more than " <>
          "one in twenty of the days before its last, each side by the money it held at the " <>
          "end of a day, and benchmark_mwr also where portfolio_mwr is null for " <>
          "days_without_money: the same payments took the plan's money out. A window that " <>
          "opens below zero reads so at any length, and has no irr then either. A comparison " <>
          "that covers no day (window.start_date null) names too_few_cashflows for both",
      assumptions:
        "the synthetic portfolio is frictionless — no fees, no taxes, every flow invested " <>
          "at that day's close (a fixed rate: at par) — which biases the comparison against " <>
          "the real portfolio; a fixed rate compounds by a daily factor derived once as a " <>
          "float, (1 + rate)^(1/365), then compounded in decimal arithmetic",
      frictionless: true
    }
  end

  defp series_text({:rate, rate}),
    do:
      "a fixed annual rate of #{Decimal.to_string(rate, :normal)} compounding daily from a " <>
        "base of 1 (effective annual rate, Act/365)"

  # E25 S7, F75: the basis names the benchmark security by its id and
  # currency only. Its stored name is free text an agent reads as the method
  # of a figure here; the name travels as data in the `benchmark` object.
  defp series_text({:security, %Security{} = security}),
    do:
      "the stored quotes of #{security_reference(security)} in the current display basis " <>
        "(ADR-0028)"

  defp reference_text({:rate, rate}), do: "fixed rate #{Decimal.to_string(rate, :normal)} p.a."

  defp reference_text({:security, %Security{} = security}), do: security_reference(security)

  defp security_reference(%Security{id: id, currency_code: currency}),
    do: "security #{id} (#{currency})"

  # -- the benchmark price series ------------------------------------------------

  # One base-currency price (or nil) for every day from the day before the
  # requested window to its end. The fixed rate is a base of exactly 1 on the
  # day the comparison rebases to (`anchor`), so its units are money in that
  # day's terms; the security series is what the quotes say.
  defp price_series({:rate, rate}, %{start_date: start_date, end_date: end_date}, _base, anchor) do
    factor = daily_rate_factor(rate)
    from = Date.add(start_date, -1)
    # `from` is the anchor itself or the day before it: the base of 1, or one
    # day of compounding below it.
    opening = if Date.compare(from, anchor) == :eq, do: @one, else: Decimal.div(@one, factor)

    {prices, _next} =
      Enum.reduce(Date.range(from, end_date), {%{}, opening}, fn day, {acc, price} ->
        {Map.put(acc, day, price), Decimal.mult(price, factor)}
      end)

    prices
  end

  defp price_series(
         {:security, security},
         %{start_date: start_date, end_date: end_date},
         base,
         _anchor
       ) do
    from = Date.add(start_date, -1)

    # The last positive close: a stored 0 is no price, and the close before
    # it is the seed (#1473, "one rule for every price read").
    seed =
      case Quotes.at_or_before(security.id, from, positive: true) do
        nil -> []
        row -> [row]
      end

    rows =
      Quotes.adjust_rows(seed ++ Quotes.range(security.id, Date.add(from, 1), end_date), security)

    fx = init_fx(security.currency_code, base, from)

    {prices, _close, _rows, _fx} =
      Enum.reduce(Date.range(from, end_date), {%{}, nil, rows, fx}, fn day,
                                                                       {acc, close, rows, fx} ->
        {close, rows} = advance_close(close, rows, day)
        fx = Map.new(fx, fn {ccy, entry} -> {ccy, advance_rate(entry, day)} end)
        {Map.put(acc, day, priced(close, security.currency_code, base, fx)), close, rows, fx}
      end)

    prices
  end

  @doc """
  `(1 + rate)^(1/365)`: the daily compounding factor of a fixed annual rate.

  The one float, taken once at the arithmetic boundary (as the IRR solver
  does) and compounded in Decimal from there. A rate of exactly 0 keeps the
  exact factor 1. Public so the risk-adjusted return's risk-free leg
  (ADR-0047 §3) shares this convention rather than restating it.
  """
  @spec daily_rate_factor(Decimal.t()) :: Decimal.t()
  def daily_rate_factor(rate) do
    # Rounded to 15 places BEFORE the float boundary: a subnormal rate such as
    # 1e-400 is inside the bound but below DBL_MIN, and `Decimal.to_float/1`
    # raises on it (closing-act finding). At 15 places it is exactly 0, which
    # is also what a float would make of it.
    rate = Decimal.round(rate, @engine_rate_places)

    if Decimal.equal?(rate, @zero) do
      @one
    else
      (1.0 + Decimal.to_float(rate))
      |> :math.pow(1 / @days_per_year)
      |> Decimal.from_float()
    end
  end

  # A stored close of 0 (or below) is not a price: the previous positive
  # close carries forward past it, and a benchmark whose history opens with
  # one is unpriced there (closing-act finding: 0 / 0 on the rebase day).
  defp advance_close(close, [%{date: date, close: next} | rest] = rows, day) do
    cond do
      Date.compare(date, day) == :gt -> {close, rows}
      positive?(next) -> advance_close(next, rest, day)
      true -> advance_close(close, rest, day)
    end
  end

  defp advance_close(close, [], _day), do: {close, []}

  defp positive?(%Decimal{} = close), do: Decimal.compare(close, @zero) == :gt
  defp positive?(_close), do: false

  defp priced(nil, _currency, _base, _fx), do: nil

  defp priced(%Decimal{} = close, currency, base, fx) do
    case conversion_rate(currency, base, fx) do
      {:ok, rate} -> Decimal.mult(close, rate)
      :error -> nil
    end
  end

  # -- in-memory FX, the walk's own shape ----------------------------------------

  defp init_fx(currency, base, from) do
    [currency, base]
    |> Enum.flat_map(fn
      "GBX" -> ["GBP"]
      ccy -> [ccy]
    end)
    |> Enum.uniq()
    |> Enum.reject(&(&1 in [nil, @hub]))
    |> Map.new(fn ccy ->
      carried =
        case Fx.hub_rate_before(ccy, Date.add(from, -1)) do
          %{rate: %Decimal{} = rate} -> rate
          _ -> nil
        end

      points = ccy |> Fx.series(from) |> Enum.map(&%{date: &1.date, rate: &1.rate})
      {ccy, %{rate: carried, upcoming: points}}
    end)
  end

  defp advance_rate(%{upcoming: [%{date: date, rate: rate} | rest]} = entry, day) do
    if Date.compare(date, day) in [:lt, :eq] do
      advance_rate(%{entry | rate: rate, upcoming: rest}, day)
    else
      entry
    end
  end

  defp advance_rate(entry, _day), do: entry

  defp conversion_rate(same, same, _fx), do: {:ok, @one}

  defp conversion_rate(from, to, fx) do
    with {:ok, from_rate} <- eur_rate(from, fx),
         {:ok, to_rate} <- eur_rate(to, fx) do
      {:ok, Decimal.div(to_rate, from_rate)}
    end
  end

  defp eur_rate(@hub, _fx), do: {:ok, @one}

  defp eur_rate("GBX", fx) do
    with {:ok, gbp} <- eur_rate("GBP", fx) do
      {:ok, Decimal.mult(gbp, @gbx_per_gbp)}
    end
  end

  defp eur_rate(ccy, fx) when is_binary(ccy) do
    case fx do
      %{^ccy => %{rate: %Decimal{} = rate}} -> {:ok, rate}
      _ -> :error
    end
  end

  defp eur_rate(_ccy, _fx), do: :error
end
