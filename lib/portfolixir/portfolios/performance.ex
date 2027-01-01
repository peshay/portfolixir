defmodule Portfolixir.Portfolios.Performance do
  @moduledoc """
  Read-time portfolio performance: a daily valuation series and the true
  time-weighted rate of return (TTWROR), the Portfolio Performance way.

  The portfolio is valued **every day** from the first plausible transaction
  onward (positions priced at their price on the day, converted to the base
  currency, plus cash). Each day's return
  neutralises **external cash flows** — deposits, removals, security
  deliveries in/out, and the residual jump of a balance snapshot — so the
  result measures the investments themselves, independent of when money was
  added or taken out. Daily returns chain geometrically:

      TTWROR = ∏(1 + r_d) − 1   with   r_d = (V_d + out_d) / (V_{d−1} + in_d) − 1

  Money that comes in counts at the start of the day, money that goes out at
  its end (ADR-0010, amendment of 2026-12-25, #1706). The day's external flows
  are netted first, because what a sale brings and a purchase spends on the
  same day was at work once; but units that came in and go out on one day paid
  for no purchase of it, so what they brought stays on both sides:
  `in_d = max(0, F_d + R_d)` and `out_d = in_d − F_d`, with the net flow `F_d`
  and `R_d`, a point's `round_trip`, what went out for such units (its
  `round_trip_costs` are the trade fees and taxes that lowered it).
  Dividends, interest, fees and taxes are internal (they are return); buys,
  sells and transfers between own accounts only move money around inside the
  portfolio. What each booking kind does — and whether it is external — comes
  from the single per-kind reducer `Portfolixir.Ledger.Projection`
  (ADR-0011). Nothing is stored — like holdings and the valuation, the series
  is derived on read (ADR-0004, ADR-0010).

  **What has no exchange rate stands outside the return** (ADR-0010, amendment
  of 2026-12-24, #1690). Money in a currency without a rate path to the base
  counts zero in the day's value until the first rate comes. What crosses the
  edge between the two is neither a gain nor a loss:

      r_d = (V_d + out_d + L_d) / (V_{d−1} + in_d + B_d + E_d) − 1

  `E_d` is what entered on the day, at its start: a balance and a position
  carried into the day in a currency that has its first rate path today, at
  the day's price and rate, and what a booking brought from the side without
  a rate. `L_d` is what left, at the day's end. A point carries both under
  `:unrated`, only on a day on which something crossed, and a summary their
  difference over the window as `unrated_value`. The money facts stay as
  booked, so the period's `result` contains it.

  The price on a day is ADR-0010's one rule (the amendment of 2026-12-03,
  `Portfolixir.Ledger.PriceOnDay`), the rule the valuation reads for today:
  the newest observation dated on or before the day wins — a stored close
  above 0, a priced buy or sell of the walked portfolio, or a priced
  delivery where nothing priced the security before it (a buy or sell is a
  price observation, exactly how Portfolio Performance seeds prices from
  bookings), so freshly imported portfolios are not valued at zero. A close
  wins over a booking on the same day. The walk reads the walked
  portfolio's own bookings, the valuation the whole instance's (point 3).

  Real-world guards (ADR-0010 amendments):

    * Bookings dated before #{inspect(~D[1970-01-01])} are treated as data
      errors (e.g. a `0219-03-07` typo in an import); their effects are
      applied on the first plausible day instead of walking centuries of
      empty days, and the dates are reported as `suspect_dates`.
    * A day whose return base (`V_{d−1} + in_d`) is zero or negative
      contributes no return, nor does a day that opens below zero, whatever
      comes in on it (#1710).
    * A **trade-price basis step** is neutralised like a flow (issue #545).
      A position held at its own last trade price sits flat between trades;
      the day a new price lands, the whole previously-held quantity re-prices
      at once. That step is a change of valuation *basis*, not a market move
      — nothing was observed except the price of the portfolio's own trade —
      so the day carries a `basis` component that enters the return base next
      to the flow:

          r_d = (V_d + out_d) / (V_{d−1} + in_d + B_d) − 1

      `B_d` applies to a security that is **unmeasured** coming into the day
      (no quote has ever landed on an earlier day) and covers every unit that
      ends the day marked at the day's price without having become cash: the
      sleeve carried in from yesterday, whatever was acquired today at its own
      price, and whatever left as an external delivery (valued at the day's
      price in `F_d`). A sale is the exception — it turns the position into
      real cash, so its gain against the basis it consumed stays return.
      `B_d` is converted at **yesterday's** exchange rates, because it
      restates yesterday's closing value; the retained sleeve's own currency
      move therefore stays in the return. `B_d` never touches `value`,
      `start_value`, `end_value` or `net_external_flows`: the money facts (and
      the €-gain badge derived from them) stay exactly as booked.

  The expensive daily walk is computed once per portfolio via `analysis/2`;
  every period (`ytd`/`1y`/…) is then a cheap pure `summarise/2` over that
  series, so callers can switch periods without re-walking.

  The contribution analysis (FR-41, ADR-0051,
  `Portfolixir.Portfolios.Performance.Contribution`) runs this same walk with
  a window: inside it, the walk also keeps each position's values at the two
  ends, its flows, income and costs, and the remainder lines, apart instead
  of summing them away. They ride in one extra key of the walk's state that
  no output reads, so every existing output is byte-identical with or without
  a window (ADR-0051 I9), and the stored walk analytics never carry them.
  With `bands: true` the same key also keeps every window day's terms apart,
  each held security's value and the cash, for the stacked value chart
  (I23, FR-53, `Portfolixir.Portfolios.Performance.Bands`); they sum to the
  day's `value`, which they leave untouched.

  All quote, FX-rate and transaction data is preloaded up front; the walk
  itself issues no queries.
  """

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock
  alias Portfolixir.Derived
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance.CalendarReturns
  alias Portfolixir.Portfolios.Performance.IRR
  alias Portfolixir.Portfolios.Performance.Unrated

  @zero Decimal.new("0")
  @one Decimal.new("1")
  @periods ~w(ytd 1y 3y 5y max)
  @earliest_plausible ~D[1970-01-01]
  @hub "EUR"
  @gbx_per_gbp Decimal.new(100)

  def periods, do: @periods

  @doc """
  Computes the performance of one portfolio.

  Options:
    * `:period` — one of #{inspect(@periods)} (default `"max"`).
    * `:today` — end date override (for tests); defaults to `Clock.today()`.
    * `:calendar` — `true` adds `calendar`, the return and the result of each
      calendar month and year of the whole history, whatever the period
      (ADR-0063 §1, `Portfolixir.Portfolios.Performance.CalendarReturns`), cut
      out of the same walk.

  Returns `{:ok, result}` or `{:error, :invalid_period}`. The result carries
  `ttwror`, the money-weighted `irr` (`Decimal.t() | nil`) and its
  non-annualized period companion `mwr` with `mwr_reason` (why there is none,
  `nil` beside one: `Portfolixir.Portfolios.Performance.IRR`), `start_value`/`end_value`,
  `net_external_flows`, `result` (`end_value − start_value −
  net_external_flows`, the period's money result), `unrated_value` (the part
  of it that entered the total less what left it for want of an exchange rate,
  in no return: ADR-0010, amendment of 2026-12-24), `invested_capital`
  (opening value + net period flows + `unrated_value`) with the
  `wealth_multiple` (`Decimal.t() | nil`, #568/ADR-0034),
  the daily `series` of `%{date, value, flow, cumulative_ttwror}` for the
  period, and `unvalued_cash_accounts`, the cash accounts that counted zero
  on some day of it for want of a rate path (`unvalued_cash_accounts/3`,
  #1055).
  """
  def for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    period = Keyword.get(opts, :period, "max")

    with :ok <- validate_period(period),
         %{} = analysis <- analysis(portfolio_id, opts),
         {:ok, result} <- summarise(analysis, period) do
      {:ok, put_calendar(result, analysis, opts)}
    end
  end

  defp put_calendar(result, analysis, opts) do
    if Keyword.get(opts, :calendar, false),
      do: Map.put(result, :calendar, CalendarReturns.of(analysis)),
      else: result
  end

  @doc """
  The expensive, period-independent part: one full daily walk.

  Returns a map with the raw `daily` series (`%{date, value, flow, round_trip,
  round_trip_costs, basis, trade_costs}`, and `unrated` on a day on which value
  entered or left for want of a rate),
  `first_date`/`today`, the base currency, and `suspect_dates` (dates of
  bookings older than #{inspect(@earliest_plausible)}, applied on the first
  plausible day). Feed it to `summarise/2` once per period.

  A day on which a cash account held a non-zero balance and counted zero for
  want of a rate path carries `unvalued_cash` (`account id => native
  balance`), and only then does the map carry `cash_labels` (`account id =>
  %{name, currency_code}`) and `first_rate_dates` (`currency => the first day
  of its rate path`) for `unvalued_cash_accounts/3` (#1055).
  """
  def analysis(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    # `:view` (a view id) scopes the series to the holdings matching that view;
    # `nil` -> `:unscoped` -> the walk takes the unchanged code path (#444).
    # A vanished view returns `{:error, :view_not_found}` (fix round).
    case Buckets.load_scope(portfolio_id, Keyword.get(opts, :view)) do
      {:error, :view_not_found} = error ->
        error

      scope ->
        # Served through the derived-value axis (ADR-0039) as the
        # `:performance_analysis` analytic: keyed per portfolio basis, scope,
        # walk end date, that basis's data version and the computation
        # version. With the layer off (or the lifetime `:none`) this is a
        # plain call to `scoped_analysis/3` and the numbers are identical,
        # which is what the layer-off suite run proves.
        {:fresh, analysis} =
          Derived.fetch(
            :performance_analysis,
            Derived.portfolio_basis(portfolio_id),
            entry_key(opts),
            fn -> scoped_analysis(portfolio_id, scope, opts) end
          )

        # Freshness is annotated OUTSIDE the computed (and stored) value, so a
        # stored payload never carries a frozen claim about its own currency
        # (ADR-0039 C4): served fresh here, served stale by the peek path.
        Map.put(analysis, :stale, false)
    end
  end

  @doc """
  The most recent superseded analysis for a scope, or `nil` (ADR-0032 §6,
  carried forward as ADR-0039's stale read).

  A surface renders this immediately -- labelled with its as-of and marked as
  recomputing -- rather than a skeleton, while the fresh series computes. For
  the durable lifetime it survives restarts.
  """
  def previous_analysis(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    case Derived.peek(
           :performance_analysis,
           Derived.portfolio_basis(portfolio_id),
           entry_key(opts)
         ) do
      {:stale, analysis, _as_of} -> Map.put(analysis, :stale, true)
      _fresh_or_none -> nil
    end
  end

  # One walk's identity within its basis: the view scope and the walk end
  # date. The data and computation versions are composed in by the derived
  # layer itself (ADR-0039's full key).
  defp entry_key(opts) do
    view = Keyword.get(opts, :view) || "unscoped"
    "view=#{view}|today=#{Keyword.get(opts, :today, Clock.today())}"
  end

  defp view_entry_key(view_id, base, opts) do
    "view=#{view_id || "unscoped"}|base=#{base}|today=#{Keyword.get(opts, :today, Clock.today())}"
  end

  defp scoped_analysis(portfolio_id, scope, opts) do
    today = Keyword.get(opts, :today, Clock.today())

    walk_portfolio(
      portfolio_id,
      sorted_transactions(portfolio_id),
      scope,
      base_currency(portfolio_id),
      today,
      nil
    )
  end

  # One portfolio's daily walk under `scope`, valued in an explicit `base`
  # currency. The per-portfolio entry point (`analysis/2`) passes the
  # portfolio's own base; the cross-portfolio view walk (#577) passes one
  # common base so the slices are summable.
  #
  # `window` is `nil` for every walk except the contribution's (ADR-0051 §5):
  # given one, the walk also keeps each position's figures apart inside it
  # and returns them under `:contribution`. Nothing else in the result moves.
  defp walk_portfolio(portfolio_id, transactions, scope, base, today, window) do
    suspects = suspect_dates(transactions)

    case walk_start(transactions, today) do
      nil ->
        empty_analysis(portfolio_id, today, base, suspects)

      start ->
        {daily, kept, fx} =
          daily_series(portfolio_id, transactions, start, today, base, scope, window)

        %{
          portfolio_id: portfolio_id,
          base_currency: base,
          today: today,
          first_date: start,
          suspect_dates: suspects,
          basis: basis(transactions),
          daily: daily
        }
        |> put_kept(kept)
        |> put_unvalued_cash_labels(portfolio_id, fx, start)
    end
  end

  defp put_kept(analysis, nil), do: analysis
  defp put_kept(analysis, kept), do: Map.put(analysis, :contribution, kept)

  # Only a walk in which some cash balance counted zero (#1055) names its
  # accounts and their currencies' first rate dates, so every other stored
  # payload keeps its shape. The names are read here, once per walk, which
  # keeps `summarise/2` pure: a name changes only when the walk recomputes.
  defp put_unvalued_cash_labels(analysis, portfolio_id, fx, walk_start) do
    ids =
      for %{unvalued_cash: accounts} <- analysis.daily,
          account_id <- Map.keys(accounts),
          into: MapSet.new(),
          do: account_id

    if MapSet.size(ids) == 0 do
      analysis
    else
      labels =
        for account <- Portfolios.list_cash_accounts_for_portfolio(portfolio_id),
            MapSet.member?(ids, account.id),
            into: %{},
            do: {account.id, %{name: account.name, currency_code: account.currency_code}}

      first_rate_dates =
        for currency <- labels |> Map.values() |> Enum.map(& &1.currency_code) |> Enum.uniq(),
            %Date{} = date <- [first_path_date(currency, analysis.base_currency, fx, walk_start)],
            into: %{},
            do: {currency, date}

      analysis
      |> Map.put(:cash_labels, labels)
      |> Map.put(:first_rate_dates, first_rate_dates)
    end
  end

  # The first day `currency` has a rate path to `base`, from the series the
  # walk preloaded (`init_fx/4`): a rate carried in from before the walk is a
  # path from its first day on, else the first stored point; both ends of the
  # path must have one. `nil` when no path ever arrives. Only an account the
  # walk found unvalued is asked about, so its currency is never the base.
  defp first_path_date(currency, base, fx, walk_start) do
    with %Date{} = from <- first_hub_date(currency, fx, walk_start),
         %Date{} = to <- first_hub_date(base, fx, walk_start) do
      Enum.max([from, to], Date)
    end
  end

  defp first_hub_date(@hub, _fx, walk_start), do: walk_start
  defp first_hub_date("GBX", fx, walk_start), do: first_hub_date("GBP", fx, walk_start)

  defp first_hub_date(currency, fx, walk_start) do
    case Map.get(fx, currency) do
      %{rate: %Decimal{}} -> walk_start
      %{upcoming: [%{date: date} | _rest]} -> date
      _none -> nil
    end
  end

  # -- cross-portfolio view walk (#577) ---------------------------------------

  @doc """
  Computes the performance of a bucket view **across all portfolios**
  (ADR-0024): the same deduplicated account scope
  (`Portfolixir.Buckets.load_global_scope/1`) the view valuation covers, so
  the header total and the TTWROR/IRR always speak about the same accounts.

  `view_id == nil` is the "Everything" scope. Options are `analysis/2`'s plus
  `:base_currency` (default the EUR hub) — all portfolios' slices are valued
  in that one currency.

  Returns `{:ok, result}` (the `summarise/2` shape with `view_id` set and
  `portfolio_id: nil`) or `{:error, :invalid_period | :view_not_found}`.
  """
  def for_view(view_id, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    period = Keyword.get(opts, :period, "max")

    with :ok <- validate_period(period),
         %{} = analysis <- view_analysis(view_id, opts),
         {:ok, result} <- summarise(analysis, period) do
      {:ok, put_calendar(result, analysis, opts)}
    end
  end

  @doc """
  The expensive, period-independent part of `for_view/2`: one daily walk per
  portfolio under the view's instance-wide scope, merged into one combined
  daily series (values, flows and return-base steps sum per day — no
  transaction can span two portfolios, so the sum of the per-portfolio scoped
  walks is exactly the walk over the deduplicated account union). Money
  crossing the view boundary stays an external flow per ADR-0019; money moving
  between two in-scope accounts — of the same or of different portfolios —
  nets out.

  Memoised under the `:global` scope dimension (ADR-0032, #577): any
  portfolio's write invalidates it, because the combined series depends on
  every portfolio.
  """
  def view_analysis(view_id, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    case Buckets.load_global_scope(view_id) do
      {:error, :view_not_found} = error ->
        error

      scope ->
        base = Keyword.get(opts, :base_currency, @hub)
        today = Keyword.get(opts, :today, Clock.today())

        {:fresh, analysis} =
          Derived.fetch(
            :performance_view_analysis,
            Derived.global_basis(),
            view_entry_key(view_id, base, opts),
            fn -> view_scoped_analysis(view_id, scope, base, today) end
          )

        Map.put(analysis, :stale, false)
    end
  end

  @doc """
  The data a view read answers from (FR-41 review round): the day and the
  global data version (ADR-0039 §5). Two reads that each saw the same state
  before and after they ran answered from the same data, so a surface that
  shows two of them side by side can tell when one must be read again. A
  version, never a value: nothing is served from it.
  """
  @spec data_state() :: {Date.t(), non_neg_integer()}
  def data_state, do: {Clock.today(), Derived.current_version(Derived.global_basis())}

  @doc "The most recent superseded view analysis for a scope, or `nil` (ADR-0032 §6)."
  def previous_view_analysis(view_id, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    case Derived.peek(
           :performance_view_analysis,
           Derived.global_basis(),
           view_entry_key(view_id, Keyword.get(opts, :base_currency, @hub), opts)
         ) do
      {:stale, analysis, _as_of} -> Map.put(analysis, :stale, true)
      _fresh_or_none -> nil
    end
  end

  # -- the walk that keeps each position apart (ADR-0051 §5) -------------------

  @doc false
  # The contribution's walk (FR-41): `analysis/2`'s walk over an already
  # loaded `scope`, keeping each position's figures apart inside `period`'s
  # window. Returns the analysis map `analysis/2` computes -- its daily series
  # byte-identical (ADR-0051 I9) -- plus `:contribution`, the kept figures, or
  # `nil` when the window holds no walked day. Never memoised as a walk:
  # `Portfolixir.Portfolios.Performance.Contribution` registers its own
  # analytic. The period is validated by the caller.
  #
  # `from_baseline: true` (K08, the contribution reads) walks from the
  # window's baseline day, seeded with the state the full walk carries into
  # it: the daily series then holds that day and the ones after it, each
  # identical to the full walk's but for the baseline day's basis step,
  # which no window reads, and every summary of the window is identical.
  @spec contribution_analysis(integer(), :unscoped | map(), term(), keyword()) :: map()
  def contribution_analysis(portfolio_id, scope, period, opts \\ [])
      when is_integer(portfolio_id) do
    today = Keyword.get(opts, :today, Clock.today())
    transactions = sorted_transactions(portfolio_id)

    window =
      period
      |> period_window(today, walk_start(transactions, today))
      |> from_baseline(opts)
      |> with_bands(opts)

    portfolio_id
    |> walk_portfolio(transactions, scope, base_currency(portfolio_id), today, window)
    |> Map.put_new(:contribution, nil)
  end

  @doc false
  # The cross-portfolio twin of `contribution_analysis/4` over
  # `view_analysis/2`'s walk: the window is clamped to the merged history,
  # exactly as `summarise/2` clamps the merged series, and each portfolio's
  # kept figures are summed per position. Options: `:base_currency`, `:today`,
  # `:from_baseline` (as in `contribution_analysis/4`).
  @spec view_contribution_analysis(integer() | nil, :unscoped | map(), term(), keyword()) :: map()
  def view_contribution_analysis(view_id, scope, period, opts \\ [])
      when is_integer(view_id) or is_nil(view_id) do
    base = Keyword.get(opts, :base_currency, @hub)
    today = Keyword.get(opts, :today, Clock.today())
    ledgers = view_scope_ledgers(scope)

    first =
      ledgers
      |> Enum.map(fn {_portfolio_id, txs} -> walk_start(txs, today) end)
      |> Enum.reject(&is_nil/1)
      |> Enum.min(Date, fn -> nil end)

    window =
      period
      |> period_window(today, first)
      |> from_baseline(opts)
      |> with_bands(opts)

    analyses =
      Enum.map(ledgers, fn {portfolio_id, txs} ->
        walk_portfolio(portfolio_id, txs, scope, base, today, window)
      end)

    analyses
    |> merge_analyses(view_id, base, today)
    |> Map.put(:contribution, merge_kept(analyses, window))
  end

  defp view_scoped_analysis(view_id, scope, base, today) do
    scope
    |> view_scope_ledgers()
    |> Enum.map(fn {portfolio_id, txs} ->
      walk_portfolio(portfolio_id, txs, scope, base, today, nil)
    end)
    |> merge_analyses(view_id, base, today)
  end

  # Only portfolios with at least one transaction touching an in-scope
  # account are walked (#577 fix round): a fully out-of-scope portfolio
  # contributes an all-zero walk whose sums would not change the merged
  # series — but its span would, inheriting an older history as leading
  # zero-value days, a wrong start_date and dataless year-picker entries.
  # Membership is decided on legs, not values: an in-scope portfolio whose
  # net value happens to be zero every day still walks. Each ledger is read
  # once and walked as read.
  defp view_scope_ledgers(scope) do
    Portfolios.list_portfolios()
    |> Enum.map(&{&1.id, sorted_transactions(&1.id)})
    |> Enum.filter(fn {_portfolio_id, txs} ->
      Enum.any?(txs, &transaction_in_scope?(scope, &1))
    end)
  end

  defp transaction_in_scope?(scope, tx) do
    tx_cash_in_scope?(scope, tx.cash_account_id) or
      tx_cash_in_scope?(scope, tx.counter_cash_account_id) or
      tx_position_in_scope?(scope, tx.securities_account_id, tx.security_id) or
      tx_position_in_scope?(scope, tx.counter_securities_account_id, tx.security_id)
  end

  defp tx_cash_in_scope?(_scope, nil), do: false

  defp tx_cash_in_scope?(scope, cash_account_id),
    do: Buckets.cash_in_scope?(scope, cash_account_id)

  defp tx_position_in_scope?(_scope, nil, _security_id), do: false
  defp tx_position_in_scope?(_scope, _account_id, nil), do: false

  defp tx_position_in_scope?(scope, account_id, security_id),
    do: Buckets.position_in_scope?(scope, account_id, security_id)

  defp merge_analyses(analyses, view_id, base, today) do
    suspects = analyses |> Enum.flat_map(& &1.suspect_dates) |> Enum.uniq()
    walked = Enum.reject(analyses, &(&1.daily == []))

    merged = %{
      portfolio_id: nil,
      view_id: view_id,
      base_currency: base,
      today: today,
      first_date: nil,
      suspect_dates: suspects,
      basis: merged_basis(analyses),
      daily: []
    }

    case walked do
      [] ->
        merged

      _some ->
        first = walked |> Enum.map(& &1.first_date) |> Enum.min(Date)

        %{merged | first_date: first, daily: merged_daily(walked, first, today)}
        |> merge_unvalued_cash_labels(walked)
    end
  end

  # The names of the accounts that counted zero (#1055), as each portfolio's
  # walk read them. An account belongs to one portfolio, so the names never
  # collide. A currency's first rate date is the earliest any walk saw: a
  # walk that starts after the first rate only knows that a rate was there.
  defp merge_unvalued_cash_labels(merged, walked) do
    labels = walked |> Enum.map(&Map.get(&1, :cash_labels, %{})) |> Enum.reduce(%{}, &Map.merge/2)

    if labels == %{} do
      merged
    else
      first_rate_dates =
        walked
        |> Enum.map(&Map.get(&1, :first_rate_dates, %{}))
        |> Enum.reduce(%{}, fn dates, acc ->
          Map.merge(acc, dates, fn _currency, a, b -> Enum.min([a, b], Date) end)
        end)

      merged
      |> Map.put(:cash_labels, labels)
      |> Map.put(:first_rate_dates, first_rate_dates)
    end
  end

  # Sums the per-portfolio points per day. A portfolio whose walk starts later
  # has no point yet on earlier days — its value there is genuinely zero, so
  # the day is the sum of the portfolios already walking. The accounts that
  # counted zero on a day are the union of each portfolio's (#1055), carried
  # only on such a day, as in a portfolio's own walk.
  defp merged_daily(walked, first, today) do
    sums =
      Enum.reduce(walked, %{}, fn analysis, acc ->
        Enum.reduce(analysis.daily, acc, fn point, acc ->
          Map.update(acc, point.date, point_slice(point), &add_slices(&1, point))
        end)
      end)

    zero = %{
      value: @zero,
      flow: @zero,
      round_trip: @zero,
      basis: @zero,
      trade_costs: @zero,
      unvalued_cash: %{},
      unrated: Unrated.none()
    }

    Enum.map(Date.range(first, today), fn date ->
      slice = Map.get(sums, date, zero)

      point = %{
        date: date,
        value: slice.value,
        flow: slice.flow,
        round_trip: slice.round_trip,
        basis: slice.basis,
        trade_costs: slice.trade_costs
      }

      point = Unrated.put(point, slice.unrated)

      if slice.unvalued_cash == %{},
        do: point,
        else: Map.put(point, :unvalued_cash, slice.unvalued_cash)
    end)
  end

  defp point_slice(point) do
    %{
      value: point.value,
      flow: point.flow,
      round_trip: point.round_trip,
      basis: basis_of(point),
      trade_costs: trade_costs_of(point),
      unvalued_cash: unvalued_cash_of(point),
      unrated: Unrated.of(point)
    }
  end

  defp add_slices(slice, point) do
    %{
      value: Decimal.add(slice.value, point.value),
      flow: Decimal.add(slice.flow, point.flow),
      round_trip: Decimal.add(slice.round_trip, point.round_trip),
      basis: Decimal.add(slice.basis, basis_of(point)),
      trade_costs: Decimal.add(slice.trade_costs, trade_costs_of(point)),
      unvalued_cash: Map.merge(slice.unvalued_cash, unvalued_cash_of(point)),
      unrated: Unrated.add(slice.unrated, Unrated.of(point))
    }
  end

  defp unvalued_cash_of(point), do: Map.get(point, :unvalued_cash, %{})

  # What the combined series contains (ADR-0032 §6 banner): bookings across
  # all walked portfolios.
  defp merged_basis(analyses) do
    %{
      booking_count: analyses |> Enum.map(& &1.basis.booking_count) |> Enum.sum(),
      last_booking_date:
        analyses
        |> Enum.map(& &1.basis.last_booking_date)
        |> Enum.reject(&is_nil/1)
        |> Enum.max(Date, fn -> nil end),
      computed_at: DateTime.truncate(DateTime.utc_now(), :second)
    }
  end

  # What a served series CONTAINS, so a superseded one is never a bare number
  # (ADR-0032 §6, owner requirement): the booking count and the newest booking
  # date at compute time, plus the compute instant. A stale banner renders
  # these, which makes "what is missing" readable instead of implied.
  defp basis(transactions) do
    %{
      booking_count: length(transactions),
      last_booking_date: transactions |> Enum.map(& &1.date) |> Enum.max(Date, fn -> nil end),
      computed_at: DateTime.truncate(DateTime.utc_now(), :second)
    }
  end

  @doc """
  Chains one period out of an `analysis/2` result.

  `period` is one of #{inspect(@periods)}, `{:year, year}` for one calendar
  year (#563 — clamped to today for the current year), or
  `{:range, from, to}` for a custom date range (`from <= to`, clamped to the
  available history). Pure and cheap — switching periods needs no new queries
  or daily walk. Returns `{:ok, result}` or `{:error, :invalid_period}`.

  The result's `result` is the period's money result, `end_value −
  start_value − net_external_flows`, computed here and nowhere else: the
  contribution read's `totals.result` and every screen that prints the
  period's result read it (S40 P2, #1604).
  """
  def summarise(analysis, period) do
    with :ok <- validate_period(period) do
      {:ok, do_summarise(analysis, period)}
    end
  end

  # Public for the benchmark comparison (ADR-0046), which validates the
  # period before it walks; the accepted terms are `summarise/2`'s.
  @doc false
  def validate_period(period) when period in @periods, do: :ok

  def validate_period({:year, year}) when is_integer(year) and year >= 1970, do: :ok

  def validate_period({:range, %Date{} = from, %Date{} = to}) do
    if Date.compare(from, to) == :gt, do: {:error, :invalid_period}, else: :ok
  end

  def validate_period(_period), do: {:error, :invalid_period}

  @doc false
  # The first day a booking is no data error, for the reads beside the walk.
  def earliest_plausible, do: @earliest_plausible

  defp do_summarise(%{daily: []} = analysis, period) do
    empty_result(analysis, period)
  end

  defp do_summarise(%{daily: daily} = analysis, period) do
    start_date = clamp_start(period_start(period, analysis.today), analysis.first_date)
    # Bounded periods (#563: a previous year, a custom range) end before
    # today; the walk's tail after `end_date` simply stays unchained.
    end_date = period_end(period, analysis.today)
    {before, rest} = Enum.split_with(daily, &(Date.compare(&1.date, start_date) == :lt))
    in_period = Enum.take_while(rest, &(Date.compare(&1.date, end_date) != :gt))

    # A bounded window containing no walked day (a future year, a range fully
    # before the history) is the same honest emptiness as "nothing to walk
    # yet" — never an inverted window carrying the current value as both ends.
    if in_period == [] do
      empty_result(analysis, period)
    else
      chain_period(analysis, period, in_period, before, start_date, end_date)
    end
  end

  defp chain_period(analysis, period, in_period, before, start_date, end_date) do
    start_value = baseline(before)

    {points, growth, flows, _prev} =
      Enum.reduce(in_period, {[], @one, @zero, start_value}, &chain_day/2)

    series = Enum.reverse(points)
    end_value = end_value(series, start_value)

    summary = %{
      portfolio_id: analysis.portfolio_id,
      view_id: Map.get(analysis, :view_id),
      period: period,
      base_currency: analysis.base_currency,
      unrated_value: series |> Enum.map(&Unrated.value(Unrated.of(&1))) |> sum(),
      start_date: start_date,
      end_date: end_date,
      start_value: start_value,
      end_value: end_value,
      net_external_flows: flows,
      result: period_result(end_value, start_value, flows),
      ttwror: Decimal.sub(growth, @one),
      suspect_dates: analysis.suspect_dates,
      as_of: analysis.basis.computed_at,
      stale: Map.get(analysis, :stale, false),
      computation_basis: computation_basis(start_date, end_date),
      series: series,
      unvalued_cash_accounts: unvalued_cash_accounts(analysis, start_date, end_date)
    }

    # The annualized rate and its non-annualized period companion, both from
    # one solve (ADR-0034 §2): a window under a year displays the latter.
    summary
    |> Map.merge(IRR.for_summary(summary))
    |> Map.merge(wealth_metrics(summary))
  end

  @doc """
  The cash accounts a walk counted zero on some day of a window although they
  held money, because their currency had no rate path to the base currency
  (#1055, ADR-0051 §10 and its 2026-10-03 amendment).

  The days read are the window's and the day before it, whose close is the
  window's start value: a balance that counted zero there and is valued
  inside the window brings its whole value into the window's result, so it
  is named although no window day counted it zero.

  Pure: it reads the `analysis/2` result (the days, and the names the walk
  stored beside them), so a period switch needs no query. Each entry carries
  `cash_account_id`, `name`, `currency_code`, `balance` (the native balance
  on the last such day), `unvalued_days` (the days it held a non-zero
  balance and counted zero, the day before the window included),
  `unvalued_reason` (always `:no_rate`: a balance needs no price),
  `unvalued_through_end` (it still counted zero on the window's last day) and
  `first_rate_date` — the day the currency's first rate path arrived, when
  that day lies inside the window and the account counted zero with money on
  the day before it, else `nil`: the day its whole balance entered the money
  result and the contribution's currency effect on cash.

  Sorted by name, then id; `[]` when every balance was valued, and for an
  empty window (`start_date` `nil`). Nothing is converted: the figures stay
  the walk's own, the balance counted zero on each listed day.
  """
  @spec unvalued_cash_accounts(map(), Date.t() | nil, Date.t()) :: [map()]
  def unvalued_cash_accounts(_analysis, nil, _end_date), do: []

  def unvalued_cash_accounts(analysis, %Date{} = start_date, %Date{} = end_date) do
    read = %{start: Date.add(start_date, -1), end: end_date}
    window = %{start: start_date, end: end_date}
    labels = Map.get(analysis, :cash_labels, %{})
    first_rate_dates = Map.get(analysis, :first_rate_dates, %{})

    analysis.daily
    |> Enum.reduce(%{}, fn
      %{unvalued_cash: accounts, date: date}, seen ->
        if in_window?(read, date), do: see_unvalued(seen, accounts, date), else: seen

      _valued, seen ->
        seen
    end)
    |> Enum.map(fn {account_id, seen} ->
      label = Map.get(labels, account_id, %{name: nil, currency_code: nil})
      first_rate = Map.get(first_rate_dates, label.currency_code)

      %{
        cash_account_id: account_id,
        name: label.name,
        currency_code: label.currency_code,
        balance: seen.balance,
        unvalued_days: seen.days,
        unvalued_reason: :no_rate,
        unvalued_through_end: seen.last == end_date,
        first_rate_date: first_rate_inside(first_rate, seen.last, window)
      }
    end)
    |> Enum.sort_by(&{&1.name || "", &1.cash_account_id})
  end

  # The points are in date order, so the last balance seen is the last day's.
  defp see_unvalued(seen, accounts, date) do
    Enum.reduce(accounts, seen, fn {account_id, balance}, acc ->
      Map.update(
        acc,
        account_id,
        %{last: date, days: 1, balance: balance},
        &%{&1 | last: date, days: &1.days + 1, balance: balance}
      )
    end)
  end

  # The first rate moved this window's result only when it lies inside the
  # window and the account still held money at zero on the day before it:
  # an account emptied before the rate brought nothing into the result.
  defp first_rate_inside(%Date{} = date, last_zero_day, window) do
    if in_window?(window, date) and Date.compare(Date.add(date, -1), last_zero_day) == :eq,
      do: date
  end

  defp first_rate_inside(_none, _last_zero_day, _window), do: nil

  # ADR-0039 C4 / AGENTS.md analytics rule: every metric states its
  # computation basis IN the payload — input series, window, reference where
  # one exists, and the treatment of gaps. The payload is where the reviewer
  # and the agent both read it; a doc page does not satisfy the rule.
  defp computation_basis(start_date, end_date) do
    %{
      input_series:
        "daily portfolio valuation derived from recorded transactions, " <>
          "stored quotes and stored EUR-hub exchange rates (ADR-0010)",
      window: %{start_date: start_date, end_date: end_date},
      reference: nil,
      gaps:
        "prices and exchange rates carry the most recent stored point on or " <>
          "before each day forward (a stored close of 0 or below is not a price); " <>
          PriceOnDay.basis(:portfolio) <>
          "; a missing conversion path contributes zero " <>
          "(ADR-0010). A cash account whose non-zero balance counted zero for want " <>
          "of a rate path on a window day or on the day before the window (the " <>
          "start value) is listed in unvalued_cash_accounts with its native balance, " <>
          "its days (the day before the window included), unvalued_through_end when " <>
          "it still counted zero on the window's last day and, when it arrived " <>
          "inside the window while the account held money at zero, the date of its " <>
          "currency's first rate, the day the whole balance entered the result " <>
          "(ADR-0051 §10). Money without a rate path stands outside the return: what " <>
          "is held in a currency enters on the day of its first rate, at that day's " <>
          "price and rate, and what a trade, a transfer or a delivery moves into one " <>
          "without a rate leaves at its booked value; neither is a gain or a loss of " <>
          "ttwror, irr and mwr read them as money put in and taken out, and " <>
          "unrated_value is what entered less what left in the window (ADR-0010, " <>
          "amendment of 2026-12-24). irr (per year) and mwr (the same rate over the window's own " <>
          "days) are both null when the solver settles on no rate for the window's " <>
          "cashflows: fewer than two, one shared date, no sign change (a total loss among " <>
          "them), no root in the solver's range and budget (several rates can solve flows " <>
          "that change sign more than once, and it may then settle on none), " <>
          "or an amount outside the range its one float step " <>
          "carries (a non-zero magnitude below 1e-300 or above 1e300, which only " <>
          "implausible stored data reaches). irr alone is null when the year's rate lies " <>
          "above 1000 (100,000 % a year), as it does for a gain of 2 % in one day. mwr alone " <>
          "is null, with mwr_reason days_without_money, in a window under a year (fewer than " <>
          "365 days, the first and the last one counted) that held no value above zero at the " <>
          "end of more than one in twenty of the days before its last (a view whose first " <>
          "position was bought inside the window, a portfolio paid out before its end): the " <>
          "rate of the days with money would be compounded over the days without, and 1 % in " <>
          "three days would read 224.6 % for a year to date (ADR-0034, amendment of " <>
          "2026-12-24). In a window of a year or more the same holds only where the year's " <>
          "rate lies above 1000 or below -0.999999. A start_value below zero is money " <>
          "received on the first day, as one above zero is money put in; a window that " <>
          "opens so, of any length, has neither figure where more than one in twenty of " <>
          "those days ended without money, for days_without_money: their rate is the " <>
          "debt's (ADR-0034, amendment of 2026-12-25). Where both are null, mwr_reason names " <>
          "the solver's case (too_few_cashflows, single_date, no_sign_change, no_root or " <>
          "amount_out_of_range), or days_without_money where the year's rate lies above " <>
          "1000 and the window had such days; it is null beside an mwr. " <>
          "irr and mwr never read at or below -1: " <>
          "a rate that rounds there reads -0.999999, the solver's floor",
      assumptions:
        "ttwror chains the window's days, 1 + r = (V + out + L) / (V_prev + in + B + E): " <>
          "the day's external flows are netted first; in, what comes in less what goes " <>
          "out and never below zero, counts at the start of the day, and out, the rest of " <>
          "what goes out, at its end, so a sale whose money leaves a view is measured " <>
          "against what the shares were worth before it; units that came in and went out " <>
          "on one day, per depot those beyond what it held at the open, paid for no " <>
          "purchase of it, so what they brought is not taken off in (depots between " <>
          "which the security was transferred that day count as one); B is " <>
          "the day's trade-price basis step, E and L what entered and what left for want " <>
          "of an exchange rate; a day whose base is zero or below adds no return, nor " <>
          "does one that opens below zero, V_prev + B + E, whatever comes in " <>
          "(ADR-0010, amendment of 2026-12-25). " <>
          "result = end_value − start_value − net_external_flows over the window, in the " <>
          "base currency: the money result beside the TTWROR, in which a deposit or a " <>
          "removal never reads as performance; it contains unrated_value, and " <>
          "invested_capital = start_value + net_external_flows + unrated_value; " <>
          "start_value is the close of the last " <>
          "walked day before the window (0 when the walk starts inside it). It is the " <>
          "contribution read's totals.result for the same scope and window, exactly " <>
          "(ADR-0051 §3), and 0 for a window holding no walked day. A held position " <>
          "with no price on a day counts zero on that day, so its first price enters " <>
          "result; the contribution read names such a position (unvalued_reason no_price)"
    }
  end

  # The period's money result (S40 P2, #1604; ADR-0051 §3): the end value
  # less the start value less the net external flows, so a deposit never
  # reads as performance. This is its one owner: the contribution read's
  # totals.result and every surface that prints the period's result read
  # it from here.
  defp period_result(end_value, start_value, flows) do
    end_value
    |> Decimal.sub(start_value)
    |> Decimal.sub(flows)
  end

  # Money companions to TTWROR/IRR (#568, ADR-0034): the invested capital the
  # period actually saw and the honest wealth multiple. Opening value, net
  # period flows and what entered less what left for want of a rate (its
  # amendment of 2026-12-24, #1690) stay separate numbers in the summary —
  # this only adds their sum.
  defp wealth_metrics(summary) do
    invested =
      summary.start_value
      |> Decimal.add(summary.net_external_flows)
      |> Decimal.add(summary.unrated_value)

    %{
      invested_capital: invested,
      wealth_multiple: wealth_multiple(summary.end_value, invested)
    }
  end

  # Net invested capital at or below zero — or an overdrawn (negative) end
  # value — renders "n/a": never a negative or infinite multiple
  # (ADR-0034 §3). A zero end value stays ×0: a total loss is a result.
  defp wealth_multiple(end_value, invested) do
    if Decimal.compare(invested, @zero) == :gt and
         Decimal.compare(end_value, @zero) != :lt do
      end_value |> Decimal.div(invested) |> Decimal.round(4)
    end
  end

  defp empty_analysis(portfolio_id, today, base, suspects) do
    %{
      portfolio_id: portfolio_id,
      base_currency: base,
      today: today,
      first_date: nil,
      suspect_dates: suspects,
      basis: basis([]),
      daily: []
    }
  end

  defp empty_result(analysis, period) do
    %{
      portfolio_id: analysis.portfolio_id,
      view_id: Map.get(analysis, :view_id),
      period: period,
      base_currency: analysis.base_currency,
      start_date: nil,
      end_date: analysis.today,
      start_value: @zero,
      end_value: @zero,
      net_external_flows: @zero,
      result: @zero,
      unrated_value: @zero,
      invested_capital: @zero,
      wealth_multiple: nil,
      ttwror: @zero,
      irr: nil,
      mwr: nil,
      mwr_reason: :too_few_cashflows,
      suspect_dates: analysis.suspect_dates,
      as_of: analysis.basis.computed_at,
      stale: Map.get(analysis, :stale, false),
      computation_basis: computation_basis(nil, analysis.today),
      series: [],
      unvalued_cash_accounts: []
    }
  end

  # The walk starts at the first plausibly-dated transaction; anything older
  # is a data error whose effects land on that first day. No transactions (or
  # only future-dated ones) mean there is nothing to walk yet.
  defp walk_start([], _today), do: nil

  defp walk_start(transactions, today) do
    start =
      case Enum.find(transactions, &(Date.compare(&1.date, @earliest_plausible) != :lt)) do
        nil -> today
        tx -> tx.date
      end

    if Date.compare(start, today) == :gt, do: nil, else: start
  end

  defp suspect_dates(transactions) do
    transactions
    |> Enum.filter(&(Date.compare(&1.date, @earliest_plausible) == :lt))
    |> Enum.map(& &1.date)
    |> Enum.uniq()
  end

  # -- daily walk -------------------------------------------------------------

  # Walks every day from the first plausible transaction to `today`,
  # maintaining held quantities and per-account cash, and records each day's
  # portfolio value (base currency) and net external flow. All pricing data
  # (quotes, own booked prices, FX rates) is preloaded; the walk is pure.
  #
  # Its memory follows held security-days (K08): each security's closes are
  # loaded only from its own first booking through the day its position
  # ends for good (`init_pricing/4`), and a contribution `window`'s walk
  # starts on the window's baseline day, its quantities and cash seeded from
  # the bookings before it (`seed_state/3`), instead of at the first booking.
  # Neither moves a figure: a day's value reads only the held quantities, the
  # cash, and each held security's latest price and rate, and those are the
  # same on every walked day.
  #
  # Returns `{series, kept, fx}`: `kept` is `nil` unless a contribution
  # `window` was given, in which case it holds the per-position figures the
  # walk kept apart inside it (ADR-0051 §5). They ride in the state under
  # `:kept`, a key no walk output reads. `fx` is the rate series as preloaded,
  # before the walk consumed any of it: where each currency's path begins.
  defp daily_series(portfolio_id, transactions, walk_start, today, base, scope, window) do
    by_day = Enum.group_by(transactions, &effective_date(&1, walk_start))
    currencies = account_currencies(portfolio_id)
    from = first_walked_day(window, walk_start)

    context = %{
      base: base,
      currencies: currencies,
      scope: scope,
      round_trips: round_trips(by_day, scope),
      pricing: init_pricing(transactions, walk_start, from, held_until(by_day, scope)),
      fx: init_fx(transactions, currencies, base, from)
    }

    state = open_kept(seed_state(by_day, from, scope), window, transactions)

    {series, state, _context} =
      Enum.reduce(Date.range(from, today), {[], state, context}, &walk_day(by_day, &1, &2))

    {Enum.reverse(series), Map.get(state, :kept), context.fx}
  end

  defp effective_date(tx, walk_start) do
    if Date.compare(tx.date, walk_start) == :lt, do: walk_start, else: tx.date
  end

  # A contribution read's walk starts on its window's baseline day, the day
  # before the window, whose close is the start value (ADR-0051 §4); a walk
  # that would start there or later, and every other walk, starts at the
  # first booking.
  defp first_walked_day(%{start: window_start, from_baseline: true}, walk_start) do
    baseline = Date.add(window_start, -1)
    if Date.compare(baseline, walk_start) == :gt, do: baseline, else: walk_start
  end

  defp first_walked_day(_window, walk_start), do: walk_start

  # The quantities and cash at the close of the day before `from`: every
  # earlier day's bookings applied in the walk's own order through the same
  # leg reducers, so they are exactly the state the walk carries into
  # `from`. The state never reads a price or a rate.
  defp seed_state(by_day, from, scope) do
    by_day
    |> Enum.filter(fn {day, _txs} -> Date.compare(day, from) == :lt end)
    |> Enum.sort_by(fn {day, _txs} -> Date.to_erl(day) end)
    |> Enum.reduce(%{qty: %{}, cash: %{}}, fn {_day, txs}, state ->
      txs |> sort_within_day() |> Enum.reduce(state, &apply_legs(&1, &2, scope))
    end)
  end

  # The last day each security's held quantity moved, or `:open` when the
  # walk still holds it after its last booking. After that day the walk
  # never values it again, so no later close is needed.
  defp held_until(by_day, scope) do
    {state, last} =
      by_day
      |> Enum.sort_by(fn {day, _txs} -> Date.to_erl(day) end)
      |> Enum.reduce({%{qty: %{}, cash: %{}}, %{}}, fn {day, txs}, acc ->
        txs
        |> sort_within_day()
        |> Enum.reduce(acc, fn tx, {state, last} ->
          moved =
            for {_leg, security_id} <- quantity_legs(tx, scope), into: %{}, do: {security_id, day}

          {apply_legs(tx, state, scope), Map.merge(last, moved)}
        end)
      end)

    Map.new(last, fn {security_id, day} ->
      {security_id, if(Map.has_key?(state.qty, security_id), do: :open, else: day)}
    end)
  end

  # Of the units that go out of a depot on a day, the share that came in the same
  # day: those beyond what the depot held at the day's open, at most as many as
  # came in (ADR-0010, amendment of 2026-12-25). The ledger keeps no time of day,
  # so the day's sales share them alike. A split is no such move, and neither is
  # a transfer with both depots in the scope: these two count as one that day.
  defp round_trips(by_day, scope) do
    for {day, txs} <- by_day,
        legs = Enum.map(txs, &quantity_legs(&1, scope)),
        joined = joined_depots(legs),
        moves = for([{{depot, id, delta}, _}] <- legs, do: {{depot, id}, delta}),
        {keys, deltas} <- Enum.group_by(moves, &as_one(joined, elem(&1, 0)), &elem(&1, 1)),
        {[_ | _] = out, [_ | _] = came} <- [Enum.split_with(deltas, &Decimal.negative?/1)],
        gone = Decimal.negate(sum(out)),
        beyond = Decimal.sub(gone, Decimal.min(gone, held_at_open(by_day, day, keys))),
        key <- keys,
        into: %{},
        do: {{day, key}, beyond |> Decimal.min(sum(came)) |> Decimal.div(gone)}
  end

  # `{depot, security}` of the day's transfers inside the scope, each with all
  # those the transfers join it to.
  defp joined_depots(legs) do
    for [{{from, id, _}, _}, {{to, id, _}, _}] <- legs, reduce: %{} do
      joined ->
        keys = Enum.uniq(as_one(joined, {from, id}) ++ as_one(joined, {to, id}))
        for key <- keys, into: joined, do: {key, keys}
    end
  end

  defp as_one(joined, key), do: Map.get(joined, key, [key])

  defp held_at_open(by_day, day, [{_depot, security_id} | _] = keys) do
    held =
      for {on, txs} <- by_day,
          tx <- txs,
          tx.security_id == security_id,
          Date.before?(on, day) or (on == day and tx.type == "split"),
          do: tx

    held |> Positions.calculate() |> Map.take(keys) |> Map.values() |> sum() |> Decimal.max(@zero)
  end

  # What a booking's outflow brought for units that came in the same day, and the
  # fees and taxes of a trade that lowered it.
  defp round_trip(tx, flow, context) do
    key = {context.day, {tx.securities_account_id, tx.security_id}}
    share = if Decimal.negative?(flow), do: Map.get(context.round_trips, key)

    if share,
      do:
        {flow |> Decimal.negate() |> Decimal.mult(share),
         Decimal.mult(trade_cost(tx, context) || @zero, share)},
      else: {@zero, @zero}
  end

  # One booking's effect on the walk's quantities and cash, exactly as
  # `apply_transaction/3` applies it in its scope, without the flow.
  defp apply_legs(tx, state, scope) do
    state =
      tx
      |> Projection.effects()
      |> Map.fetch!(:cash)
      |> Enum.filter(&(scope == :unscoped or cash_leg_in_scope?(&1, scope)))
      |> Enum.reduce(state, fn leg, st -> leg |> apply_cash_leg(st) |> elem(0) end)

    tx
    |> quantity_legs(scope)
    |> Enum.reduce(state, fn
      {{:scale, %{ratio: ratio}}, security_id}, st -> scale_qty(st, security_id, ratio)
      {{_account_id, _security_id, delta}, security_id}, st -> add_qty(st, security_id, delta)
    end)
  end

  defp quantity_legs(tx, scope) do
    for leg <- Projection.effects(tx).quantities,
        scope == :unscoped or qty_leg_in_scope?(leg, scope),
        do: {leg, leg_security_id(leg)}
  end

  defp leg_security_id({:scale, %{security_id: security_id}}), do: security_id
  defp leg_security_id({_account_id, security_id, _delta}), do: security_id

  defp walk_day(by_day, day, {acc, state, yesterday}) do
    {pricing, steps} = advance_pricing(yesterday.pricing, day)
    carried_fx = yesterday.fx

    context = %{yesterday | pricing: pricing, fx: advance_map(carried_fx, day, &advance_rate/2)}

    context = Map.put(context, :day, day)
    day_txs = by_day |> Map.get(day, []) |> sort_within_day()
    # The quantities held *before* the day's bookings: the sleeve a basis step
    # restates. Captured here because `apply_transactions/3` mutates them.
    opening = state.qty

    {closing, {flow, {trip, trip_costs}}, booked, legs} =
      apply_transactions(day_txs, state, context)

    value = portfolio_value(closing, context)
    carried = carried_crossings(state, legs, context, yesterday)
    steps = rated_steps(steps, carried, context)
    basis = basis_adjustment(steps, opening, legs, context, carried_fx)

    point =
      %{
        date: day,
        value: value,
        flow: flow,
        round_trip: trip,
        round_trip_costs: trip_costs,
        basis: basis,
        trade_costs: trade_costs(day_txs, context)
      }
      |> Unrated.put(Unrated.add(carried.crossed, booked))
      |> put_unvalued_cash(closing.cash, context)

    {[point | acc], keep_day(closing, state, context, carried_fx, {steps, legs, carried}),
     context}
  end

  # -- what has no exchange rate (ADR-0010, amendment of 2026-12-24, #1690) ----
  #
  # The currencies with a rate path to the base and those without one have an
  # edge between them, and what crosses it is neither a gain nor a loss. Two
  # things cross: what the walk carried into the day in a currency that has
  # its first path today (`carried_crossings/4`), and what a booking moved
  # from one side to the other (`crossing/4`).

  # A held position enters where the total did not count it yesterday for want
  # of a rate and counts it today: at today's price and rate, a split of the
  # day applied. It leaves, at yesterday's value, where its price is stated in
  # a currency without a path from today on. A balance enters with its
  # currency's first path; none ever leaves, as a rate is carried on. Answers
  # the sum of both with the terms it is made of, which the contribution keeps
  # against each position (ADR-0051 §5).
  defp carried_crossings(opening, legs, context, yesterday) do
    positions =
      for {security_id, quantity} <- opening.qty,
          value = position_crossing(security_id, quantity, legs, context, yesterday),
          into: %{},
          do: {security_id, value}

    cash =
      for {account_id, balance} <- opening.cash,
          currency = Map.get(context.currencies, account_id),
          rate_path?(currency, context.base, context.fx),
          not rate_path?(currency, context.base, yesterday.fx),
          reduce: @zero,
          do: (sum -> Decimal.add(sum, to_base(balance, currency, context)))

    crossed =
      Enum.reduce(positions, %{Unrated.none() | entered: cash}, fn
        {_security_id, {side, value}}, crossed ->
          Map.update!(crossed, side, &Decimal.add(&1, value))
      end)

    %{positions: positions, cash: cash, crossed: crossed}
  end

  # `{:entered, value}`, `{:left, value}` or `nil`. A position without a price
  # yesterday was not counted for want of a rate where today's price is in a
  # currency that had none; with a path there, it is its first price, a basis
  # step (issue #545).
  defp position_crossing(security_id, quantity, legs, context, yesterday) do
    today = price_currency(security_id, context)
    before = price_currency(security_id, yesterday) || today
    rated? = today != nil and rate_path?(today, context.base, context.fx)
    was_rated? = before != nil and rate_path?(before, context.base, yesterday.fx)

    cond do
      rated? == was_rated? or is_nil(today) ->
        nil

      rated? ->
        held = scaled_by_day(quantity, Map.get(legs, security_id, []))
        {:entered, security_value(security_id, held, context)}

      true ->
        {:left, security_value(security_id, quantity, yesterday)}
    end
  end

  defp price_currency(security_id, context) do
    case Map.get(context.pricing, security_id) do
      %{price: %{currency: currency}} -> currency
      _unpriced -> nil
    end
  end

  # A split replays first within the day (ADR-0028 §3), so it scales what was
  # carried in.
  defp scaled_by_day(quantity, legs) do
    for {:scale, ratio} <- legs, reduce: quantity do
      held -> Projection.scale_quantity(held, ratio)
    end
  end

  # The day's basis steps (issue #545) of what the total counted on both ends
  # of the step. A price in a currency without a path is in no value, so it
  # restates none; and a position that enters today does so at today's price,
  # so its carried sleeve makes no step.
  defp rated_steps(steps, _carried, _context) when map_size(steps) == 0, do: steps

  defp rated_steps(steps, carried, context) do
    for {security_id, {from, to}} <- steps,
        rate_path?(to.currency, context.base, context.fx),
        into: %{} do
      from = if is_map_key(carried.positions, security_id), do: to, else: from
      {security_id, {from, to}}
    end
  end

  # Only these bookings have two sides that can lie across the edge. A
  # dividend, interest, a fee or a tax moves cash alone; a deposit or a
  # removal is a flow of 0 where its currency has no rate; and the two legs of
  # a depot transfer are units of one security.
  @two_sided ~w(buy sell cash_transfer inbound_delivery outbound_delivery)

  # What a booking moved across the edge, or `nil` where every side of it has a
  # rate path: `units`, the kept units the total counts at the value they were
  # booked at, `cost`, the trade's fees and taxes, and `amount`, what the
  # booking brought into the total (negative: took out of it) beyond its flow
  # and that cost. Read from the kept legs with the day's `flow` of this
  # booking, so a view's edge and this one are never counted twice: a trade
  # whose cash is outside the view is a flow at its cash, and what its units
  # do not count of it left.
  defp crossing(%{type: type} = tx, legs, flow, context) when type in @two_sided do
    if one_side_unrated?(tx, legs.effect, context) do
      units =
        for {_account_id, security_id, delta} <- legs.quantities,
            do: {security_id, counted_units(tx, security_id, delta, context)}

      cost = trade_cost(tx, context)

      amount =
        legs.cash
        |> total_add_cash_base(tx, context)
        |> Decimal.add(sum_leg_values(units))
        |> Decimal.sub(flow)
        |> Decimal.add(cost || @zero)

      %{units: units, cost: cost, amount: amount}
    end
  end

  defp crossing(_tx, _legs, _flow, _context), do: nil

  # Every leg of the booking is asked, also one outside the view: a flow over
  # the view's edge is worth what the cash outside it was, and 0 where that
  # cash has no rate.
  defp one_side_unrated?(tx, effect, context) do
    Enum.any?(effect.cash, fn {account_id, _op} ->
      account_id != nil and
        not rate_path?(
          Map.get(context.currencies, account_id, tx.currency_code),
          context.base,
          context.fx
        )
    end) or
      Enum.any?(effect.quantities, fn {_account_id, security_id, _delta} ->
        unrated_units?(security_id, context)
      end) or
      (effect.external and tx.price != nil and
         not rate_path?(tx.currency_code, context.base, context.fx))
  end

  defp unrated_units?(security_id, context) do
    currency = price_currency(security_id, context)
    currency != nil and not rate_path?(currency, context.base, context.fx)
  end

  # Moved units as the total counts them: nothing without a rate path for
  # their price today, else at the price they were booked at, or the day's
  # where the booking states none that converts.
  defp counted_units(tx, security_id, delta, context) do
    cond do
      unrated_units?(security_id, context) ->
        @zero

      tx.price != nil and rate_path?(tx.currency_code, context.base, context.fx) ->
        to_base(Decimal.mult(delta, tx.price), tx.currency_code, context)

      true ->
        security_value(security_id, delta, context)
    end
  end

  # The accounts `portfolio_value/2` just counted zero although they held
  # money: a non-zero native balance whose currency has no rate path to the
  # base today (#1055, ADR-0051 §10). The point carries them, with their
  # native balances, only on such a day, so every other point keeps its shape.
  # Nothing here changes `value`: the balance still counts zero, as before.
  defp put_unvalued_cash(point, cash, context) do
    unvalued =
      for {account_id, balance} <- cash,
          not Decimal.equal?(balance, @zero),
          not rate_path?(Map.get(context.currencies, account_id), context.base, context.fx),
          into: %{},
          do: {account_id, balance}

    if unvalued == %{}, do: point, else: Map.put(point, :unvalued_cash, unvalued)
  end

  # Whether `to_base/3` converts from `from` to `to` today: `conversion_rate/3`
  # without its division, as it is asked for every holding on every day.
  defp rate_path?(same, same, _fx), do: true
  defp rate_path?(from, to, fx), do: hub_rate?(from, fx) and hub_rate?(to, fx)

  defp hub_rate?(@hub, _fx), do: true
  defp hub_rate?("GBX", fx), do: hub_rate?("GBP", fx)
  defp hub_rate?(currency, fx), do: match?(%{^currency => %{rate: %Decimal{}}}, fx)

  # The fees and taxes carried BY A TRADE, per day, in the base currency
  # (ADR-0027's 2026-08-15 amendment §1, issue #708). Nothing here changes the
  # walk: `value` and `flow` are untouched, so the TTWROR this series produces
  # is exactly what it was. The figure rides along so a consumer that wants the
  # return BEFORE transaction costs can reclassify them without a second
  # engine.
  #
  # Two exclusions are the definition, not an oversight:
  #
  #   - standalone `fee` and `tax` bookings are out. A custody fee or an
  #     account charge is not caused by a trade, and the counterfactual's
  #     frozen holder would have paid it too — removing it would flatter the
  #     real side against a holder who pays it as well;
  #   - dividend and interest withholding is out. It belongs to the dividend
  #     asymmetry ADR-0027 §2 already records as its own follow-up, and taking
  #     it out here would half-fix the wrong gap.
  #
  # Scope-aware by the trade's SHARES (ADR-0027's amendment of 2026-12-03,
  # #1510): in a scoped walk a trade's fees and taxes are a cost of the view
  # when its quantity leg is in the view, which is exactly when they lowered
  # the view's return. Units kept in view arrive (or leave) at the cash they
  # cost, fees included, so the fee is in the day's factor; units outside the
  # view take the fee with them inside the boundary outflow of the kept cash
  # leg, and the factor is untouched. Where the trade's cash account sits
  # decides nothing here (it does for the benchmark's `costs_paid`, ADR-0046).
  defp trade_costs(day_txs, context) do
    Enum.reduce(day_txs, @zero, fn tx, acc ->
      case trade_cost(tx, context) do
        nil -> acc
        cost -> Decimal.add(acc, cost)
      end
    end)
  end

  # One booking's trade cost in the base currency, or `nil` when the walk does
  # not count it. Shared with the contribution's per-position costs (ADR-0051
  # §1: #708's trade costs, kept per security).
  #
  # Read in the currency of the trade's CASH ACCOUNT, not in its price
  # currency (#1051). Fees and taxes are part of the cash leg, so a
  # cross-currency trade (ADR-0015) records them in the account's currency:
  # its cash is the settlement plus or minus them (`Ledger.SettlementGuard`).
  # For a same-currency trade the two are one currency, so nothing moves. The
  # lookup is the one the cash legs use, and the price currency is its
  # fallback only where the walk does not know the account.
  defp trade_cost(tx, context) do
    if trade_cost_in_scope?(tx, context) do
      cost = Decimal.add(tx.fees || @zero, tx.taxes || @zero)
      to_base(cost, Map.get(context.currencies, tx.cash_account_id, tx.currency_code), context)
    end
  end

  defp trade_cost_in_scope?(%{type: type} = tx, context) when type in ["buy", "sell"] do
    case context.scope do
      :unscoped ->
        true

      scope ->
        tx
        |> Projection.effects()
        |> Map.fetch!(:quantities)
        |> Enum.any?(&qty_leg_in_scope?(&1, scope))
    end
  end

  defp trade_cost_in_scope?(_tx, _context), do: false

  defp account_currencies(portfolio_id) do
    portfolio_id
    |> Portfolios.list_cash_accounts_for_portfolio()
    |> Map.new(&{&1.id, &1.currency_code})
  end

  # The shared intra-day replay order (ADR-0028 §3): a split applies first
  # (start-of-day, so same-day trades book in post-split units), and a
  # balance snapshot states the balance *including* the rest of its day, so
  # it is applied after the day's other bookings (mirrors
  # Ledger.cash_balances).
  defp sort_within_day(transactions) do
    Enum.sort_by(transactions, &{Projection.intra_day_order(&1), &1.id})
  end

  # Returns the day's state, its net external flow with the part of what went
  # out that is for units that came in the same day (`round_trip/3`), what its
  # bookings moved to or from a currency without a rate (`crossing/4`) and the
  # day's quantity legs per security, **in replay order**. The trade-price basis
  # step (issue #545) needs the individual legs, not their net: a day can carry
  # several trades at different prices, and what a leg did with the quantity it
  # moved — paid cash for it, delivered it out, netted it against the same day's
  # own purchase — decides whether its re-pricing is return or basis.
  defp apply_transactions(transactions, state, context) do
    {state, flows, crossed, legs} =
      Enum.reduce(transactions, {state, {@zero, {@zero, @zero}}, Unrated.none(), %{}}, fn
        tx, {state, {flow, {trip, trip_costs}}, crossed, legs} ->
          {state, tx_flow, crossing, tx_legs} = apply_transaction(tx, state, context)
          {brought, costs} = round_trip(tx, tx_flow, context)
          trips = {Decimal.add(trip, brought), Decimal.add(trip_costs, costs)}

          {state, {Decimal.add(flow, tx_flow), trips}, cross(crossed, crossing),
           merge_legs(legs, tx_legs)}
      end)

    {state, flows, crossed,
     Map.new(legs, fn {security_id, booked} -> {security_id, Enum.reverse(booked)} end)}
  end

  defp cross(crossed, nil), do: crossed
  defp cross(crossed, %{amount: amount}), do: Unrated.book(crossed, amount)

  defp merge_legs(legs, booked) do
    Enum.reduce(booked, legs, fn {security_id, leg}, acc ->
      Map.update(acc, security_id, [leg], &[leg | &1])
    end)
  end

  # One quantity leg as the basis walk sees it. A buy or a sell moved cash at
  # its own booked price, and since #779 a delivery carrying a booked price
  # moved its units at that price too (ADR-0010 amendment 2026-09-15: F_d
  # values it there, so the lot queue must agree); every other kind — a
  # price-less delivery, a depot transfer — moved quantity only and is valued
  # at the day's price wherever it shows up, in the day's external flow or in
  # the counter depot.
  defp quantity_leg(%{type: type, price: %Decimal{} = price} = tx, delta)
       when type in ["buy", "sell", "inbound_delivery", "outbound_delivery"],
       do: {:trade, delta, %{close: price, currency: tx.currency_code}}

  defp quantity_leg(_tx, delta), do: {:mark, delta}

  # -- canonical effects (ADR-0011): {new_state, external_flow_in_base, …} ----

  # Applies the transaction's effect from the single per-kind reducer. When
  # the projection marks the booking external, the applied cash deltas (for a
  # balance snapshot: the residual jump — money that appeared or left outside
  # the recorded bookings) and the market value of the moved quantities count
  # as the day's external flow, converted to the base currency.
  defp apply_transaction(tx, state, %{scope: :unscoped} = context) do
    effect = Projection.effects(tx)
    {state, cash_flow} = apply_cash_legs(effect.cash, tx, state, context, effect.external)

    {state, qty_flow, legs} =
      apply_quantity_legs(effect.quantities, tx, state, context, effect.external)

    kept_legs = %{
      effect: effect,
      cash: effect.cash,
      quantities: effect.quantities,
      straddle?: false
    }

    keep_applied(state, tx, kept_legs, Decimal.add(cash_flow, qty_flow), legs, context)
  end

  # Scoped walk (#444, ADR-0019): only in-view legs touch the state, so the daily
  # value covers exactly the view's single-count holdings. The flow is the value
  # crossing the view boundary: kept external legs (deposits/dividends/deliveries
  # restricted to in-view accounts/positions) plus, for value-conserving internal
  # transactions that straddle the boundary (a trade or transfer with some legs in
  # and some out), the net booked value of the kept legs. A fully-in or fully-out
  # transaction never straddles, so an include-everything view reproduces the
  # unscoped result exactly.
  defp apply_transaction(tx, state, context) do
    effect = Projection.effects(tx)
    scope = context.scope

    kept_cash = Enum.filter(effect.cash, &cash_leg_in_scope?(&1, scope))
    kept_qty = Enum.filter(effect.quantities, &qty_leg_in_scope?(&1, scope))

    # Apply the kept legs to the (in-view) state and capture the kept cash's booked
    # base value — ungated, because a straddle's cash side is a boundary flow even
    # for an internal trade.
    {state, kept_cash_base} = apply_kept_cash(kept_cash, tx, state, context)

    {state, legs} =
      Enum.reduce(kept_qty, {state, []}, fn
        {:scale, %{security_id: sec, ratio: ratio}}, {st, legs} ->
          {scale_qty(st, sec, ratio), [{sec, {:scale, ratio}} | legs]}

        {_acct, sec, delta}, {st, legs} ->
          {add_qty(st, sec, delta), [{sec, quantity_leg(tx, delta)} | legs]}
      end)

    flow =
      cond do
        effect.external ->
          Decimal.add(kept_cash_base, kept_qty_market_value(kept_qty, tx, context))

        straddles?(effect, kept_cash, kept_qty) ->
          Decimal.add(kept_cash_base, kept_qty_booked_value(effect, kept_qty, tx, context))

        true ->
          @zero
      end

    kept_legs = %{
      effect: effect,
      cash: kept_cash,
      quantities: kept_qty,
      straddle?: not effect.external and straddles?(effect, kept_cash, kept_qty)
    }

    keep_applied(state, tx, kept_legs, flow, Enum.reverse(legs), context)
  end

  # One applied booking as the day adds it up: its state, its flow, what it
  # moved to or from a currency without a rate, and its quantity legs.
  defp keep_applied(state, tx, kept_legs, flow, legs, context) do
    crossing = crossing(tx, kept_legs, flow, context)
    state = keep_booking(state, tx, Map.put(kept_legs, :crossing, crossing), context)
    {state, flow, crossing, legs}
  end

  defp apply_kept_cash(legs, tx, state, context) do
    Enum.reduce(legs, {state, @zero}, fn {account_id, _op} = leg, {st, acc} ->
      {st, applied} = apply_cash_leg(leg, st)
      currency = Map.get(context.currencies, account_id, tx.currency_code)
      {st, Decimal.add(acc, to_base(applied, currency, context))}
    end)
  end

  defp cash_leg_in_scope?({account_id, _op}, scope),
    do: not is_nil(account_id) and Buckets.cash_in_scope?(scope, account_id)

  # A scale leg (ADR-0028) is handled explicitly — the tagged shape must
  # never be silently dropped by the same-arity tuple filter below. It is
  # always kept: the scoped state only ever holds in-view quantities, and
  # multiplication distributes over whatever subset is held, so scaling the
  # in-view quantity is exactly the in-view effect of the split.
  defp qty_leg_in_scope?({:scale, _scale}, _scope), do: true

  defp qty_leg_in_scope?({account_id, security_id, _delta}, scope),
    do: Buckets.position_in_scope?(scope, account_id, security_id)

  # A value-conserving internal transaction straddles the view when it has at
  # least one in-view leg and at least one out-of-view leg.
  defp straddles?(effect, kept_cash, kept_qty) do
    total = length(effect.cash) + length(effect.quantities)
    kept = length(kept_cash) + length(kept_qty)
    kept > 0 and kept < total
  end

  # External quantity legs (deliveries) are valued like the unscoped path: at
  # the booked price when the delivery carries one, else at market (#779).
  defp kept_qty_market_value(kept_qty, tx, context),
    do: kept_qty |> market_leg_values(tx, context) |> sum_leg_values()

  # Booked value of the kept quantity legs for an internal straddle. For a trade
  # (the transaction also moves cash) the quantity side is worth the negated total
  # cash delta, apportioned by quantity, so a fully-in-view trade nets to zero. For
  # a cashless transfer the moved quantity is valued at market.
  defp kept_qty_booked_value(effect, kept_qty, tx, context),
    do: effect |> booked_leg_values(kept_qty, tx, context) |> sum_leg_values()

  # The two valuations above, leg by leg as `{security_id, value}`: the walk
  # sums them into the day's flow, and the contribution keeps each against
  # its position (ADR-0051 §5, §6). One definition, so the two cannot drift.
  defp market_leg_values(kept_qty, tx, context) do
    Enum.map(kept_qty, fn {_acct, security_id, delta} ->
      {security_id, leg_value(tx, security_id, delta, context)}
    end)
  end

  defp booked_leg_values(%{cash: []} = _effect, kept_qty, tx, context),
    do: market_leg_values(kept_qty, tx, context)

  defp booked_leg_values(effect, kept_qty, tx, context) do
    total_cash_base = total_add_cash_base(effect.cash, tx, context)
    # A trade's security legs always carry positive quantity (changeset-validated),
    # so the apportionment denominator is never zero.
    total_abs_qty = effect.quantities |> Enum.map(&Decimal.abs(elem(&1, 2))) |> sum()

    Enum.map(kept_qty, fn {_acct, security_id, delta} ->
      share = Decimal.div(Decimal.abs(delta), total_abs_qty)
      {security_id, Decimal.mult(Decimal.negate(total_cash_base), share)}
    end)
  end

  # Summed in leg order from zero, exactly as the walk always summed them.
  defp sum_leg_values(leg_values),
    do:
      Enum.reduce(leg_values, @zero, fn {_security_id, value}, acc -> Decimal.add(acc, value) end)

  # The transaction's total `{:add, delta}` cash movement in base. Trades use
  # additive legs; balance snapshots ({:set}) are external and never reach here,
  # and a nil-account leg carries no value — the comprehension skips both.
  defp total_add_cash_base(cash_legs, tx, context) do
    for {account_id, {:add, delta}} <- cash_legs, not is_nil(account_id), reduce: @zero do
      acc ->
        currency = Map.get(context.currencies, account_id, tx.currency_code)
        Decimal.add(acc, to_base(delta, currency, context))
    end
  end

  defp sum(decimals), do: Enum.reduce(decimals, @zero, &Decimal.add/2)

  defp apply_cash_legs(legs, tx, state, context, external?) do
    Enum.reduce(legs, {state, @zero}, fn {account_id, _op} = leg, {state, flow} ->
      {state, applied} = apply_cash_leg(leg, state)

      flow =
        if external? do
          currency = Map.get(context.currencies, account_id, tx.currency_code)
          Decimal.add(flow, to_base(applied, currency, context))
        else
          flow
        end

      {state, flow}
    end)
  end

  defp apply_cash_leg({nil, _amount}, state), do: {state, @zero}

  defp apply_cash_leg({account_id, {:add, delta}}, state),
    do: {add_cash(state, account_id, delta), delta}

  # The stated balance replaces the derived one.
  defp apply_cash_leg({account_id, {:set, absolute}}, state) do
    jump = Decimal.sub(absolute, Map.get(state.cash, account_id, @zero))
    {add_cash(state, account_id, jump), jump}
  end

  # Quantities are tracked per security, so the two legs of a security
  # transfer net out at portfolio level.
  defp apply_quantity_legs(legs, tx, state, context, external?) do
    {state, flow, booked} =
      Enum.reduce(legs, {state, @zero, []}, fn
        # A split's scale leg (ADR-0028) multiplies the held quantity; it is
        # never an external flow, so it contributes nothing to the day's flow.
        # The walk is per portfolio, so the row's per-portfolio scope holds by
        # construction. The walk aggregates quantities per security across the
        # portfolio's accounts; scaling the aggregate equals the sum of the
        # per-account scaled quantities up to the volume-scale-6 quantization.
        {:scale, %{security_id: security_id, ratio: ratio}}, {state, flow, booked} ->
          {scale_qty(state, security_id, ratio), flow, [{security_id, {:scale, ratio}} | booked]}

        {_account_id, security_id, delta}, {state, flow, booked} ->
          flow =
            if external? do
              Decimal.add(flow, leg_value(tx, security_id, delta, context))
            else
              flow
            end

          {add_qty(state, security_id, delta), flow,
           [{security_id, quantity_leg(tx, delta)} | booked]}
      end)

    {state, flow, Enum.reverse(booked)}
  end

  # Sold-out positions are dropped so the daily valuation only touches what
  # is actually held — with long histories most securities are closed.
  defp add_qty(state, security_id, delta) do
    qty = state.qty |> Map.get(security_id, @zero) |> Decimal.add(delta)
    put_qty(state, security_id, qty)
  end

  defp scale_qty(state, security_id, ratio) do
    case Map.get(state.qty, security_id) do
      nil -> state
      qty -> put_qty(state, security_id, Projection.scale_quantity(qty, ratio))
    end
  end

  defp put_qty(state, security_id, qty) do
    qty_map =
      if Decimal.equal?(qty, @zero) do
        Map.delete(state.qty, security_id)
      else
        Map.put(state.qty, security_id, qty)
      end

    %{state | qty: qty_map}
  end

  defp add_cash(state, account_id, delta) do
    %{state | cash: Map.update(state.cash, account_id, delta, &Decimal.add(&1, delta))}
  end

  # -- pricing ----------------------------------------------------------------

  # Per security: the price carried in from before the walk and the remaining
  # price points to consume as days advance (one DB read per security). Price
  # points merge the quote series with the walked portfolio's own priced
  # bookings, and the price on a day is ADR-0010's one rule
  # (`Portfolixir.Ledger.PriceOnDay`, the amendment of 2026-12-03), read one
  # walked day after the other: the points sort by its `order_key/1` (a
  # quote is consumed after a booking of its day, and the last consumed
  # point sticks) and each replaces the carried price where its `takes?/3`
  # says so. Whose bookings: the walked portfolio's own (point 3).
  #
  # Split basis (ADR-0028 §2): every point is converted to its own date's
  # **as-traded (raw) basis** — provider-mirror closes multiply back up by
  # the cumulative ratio of strictly-later splits, manual closes and trade
  # prices are already as-traded — so each day's price matches the basis the
  # day's booked quantities are in. §2 states this as "(quantity x cumulative
  # later split ratio) x adjusted quote"; applying the same factor on the
  # price side is the identical product and fits the walk's price pointers.
  # When the walk crosses an effective date, a rank -1 rescale point moves
  # the carried price into the post-split era, exactly when the quantity
  # fold scales — the events are security-level (deduplicated across the
  # per-portfolio fan-out), so a portfolio without its own split row still
  # prices every era correctly.
  defp init_pricing(transactions, walk_start, from, held_until) do
    events_by_security =
      transactions
      |> Enum.map(& &1.security_id)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Quotes.split_events_by_security()

    transactions
    |> Enum.filter(& &1.security_id)
    |> Enum.group_by(& &1.security_id)
    |> Map.new(fn {security_id, txs} ->
      events = Map.get(events_by_security, security_id, [])
      held = {quotes_from(txs, walk_start, from), Map.get(held_until, security_id, :never)}
      {security_id, init_security_pricing(security_id, txs, walk_start, events, held)}
    end)
  end

  # A security's closes matter from its own first booking, or from the
  # first walked day when that is later.
  defp quotes_from(txs, walk_start, from) do
    txs
    |> Enum.map(&effective_date(&1, walk_start))
    |> Enum.min(Date)
    |> then(&Enum.max([&1, from], Date))
  end

  defp init_security_pricing(security_id, txs, walk_start, events, {from, until} = held) do
    currency = security_currency(hd(txs))
    security = security_struct(hd(txs))
    retired? = security_retired?(security)

    quote_points =
      security_id
      |> held_quotes(walk_start, held)
      |> Enum.map(
        &%{
          date: &1.date,
          close: raw_basis_close(&1, security, events),
          currency: currency,
          price_source: :quote
        }
      )

    rescale_points =
      for %{date: eff, ratio: ratio} <- events,
          Date.compare(eff, walk_start) != :lt,
          do: %{date: eff, rescale: ratio}

    points =
      (trade_points(txs, walk_start) ++ quote_points ++ rescale_points)
      |> Enum.sort_by(&point_key/1)

    carried = carried_seed(security_id, walk_start, currency, security, events)
    # `measured?` records whether a **quote** has ever landed on an earlier
    # day: `carried_seed/5` only ever returns a quote, so seeding it from the
    # carried price is exact. It gates the basis step (issue #545). `retired?`
    # is the catalog's flag, read by `stale_retired?/1` (issue #610).
    %{
      price: carried,
      upcoming: points,
      measured?: not is_nil(carried),
      retired?: retired?,
      quoted_beyond?: retired? and quoted_beyond?(security_id, from, until)
    }
  end

  # The closes the walk can read (K08): the last one before `from` when it
  # lies inside the walk (the price the security carries into `from`; an
  # older one is the carried seed), then every close from `from` through
  # the last day the position is held. Before `from` only the latest close
  # sets the carried price, and after the position ends for good no day
  # values it again. Only a close above 0 is a price: a stored close of 0
  # or below (a feed's placeholder from before the plausibility bounds) is
  # skipped as a day without a close is, so the last positive close
  # carries over it, and a position with none counts zero by ADR-0051 §10
  # (#1473, ADR-0051's amendment of 2026-11-21).
  defp held_quotes(security_id, walk_start, {from, until}) do
    lead =
      with :gt <- Date.compare(from, walk_start),
           %{date: date} = row <-
             Quotes.at_or_before(security_id, Date.add(from, -1), positive: true),
           true <- Date.compare(date, walk_start) != :lt do
        [row]
      else
        _none -> []
      end

    lead ++ held_range(security_id, from, until)
  end

  defp held_range(security_id, from, :open),
    do: Quotes.range(security_id, from, ~D[9999-12-31], positive: true)

  defp held_range(security_id, from, %Date{} = until) do
    if Date.compare(until, from) == :lt,
      do: [],
      else: Quotes.range(security_id, from, until, positive: true)
  end

  defp held_range(_security_id, _from, :never), do: []

  # Whether a close exists after the last one loaded: the retired-security
  # rule (#610) asks whether any close lies ahead, wherever the load ends.
  # A close of 0 or below is none, as for the load itself (#1473).
  defp quoted_beyond?(_security_id, _from, :open), do: false

  defp quoted_beyond?(security_id, from, until) do
    through =
      case until do
        %Date{} -> Enum.max([until, Date.add(from, -1)], Date)
        :never -> Date.add(from, -1)
      end

    Quotes.range(security_id, Date.add(through, 1), ~D[9999-12-31], limit: 1, positive: true) !=
      []
  end

  defp security_retired?(%Portfolixir.Catalog.Security{is_retired: retired?}),
    do: retired? == true

  defp security_retired?(_security), do: false

  # The seed close (last positive close before the walk, #1473) converted
  # into the basis era of the day before the walk starts: as-traded at its
  # own date, then rebased across any effective date between the quote and
  # the walk.
  defp carried_seed(security_id, walk_start, currency, security, events) do
    seed_day = Date.add(walk_start, -1)

    case Quotes.at_or_before(security_id, seed_day, positive: true) do
      %{close: %Decimal{}} = quote_row ->
        close =
          quote_row
          |> raw_basis_close(security, events)
          |> QuoteAdjustment.rebase_close(quote_row.date, seed_day, events)

        %{close: close, currency: currency, price_source: :quote}

      _ ->
        nil
    end
  end

  defp raw_basis_close(quote_row, security, events) do
    basis = QuoteAdjustment.basis(quote_row.source, security)
    QuoteAdjustment.raw_close(quote_row.close, quote_row.date, basis, events)
  end

  defp security_struct(%{security: %Portfolixir.Catalog.Security{} = security}), do: security
  defp security_struct(_tx), do: nil

  # A priced buy or sell is a price observation (`PriceOnDay.source/1`,
  # consumed like a quote but never a measurement; a buy or an inbound
  # delivery at 0 or below is none, its flow at 0 stays). A priced delivery (#779)
  # is a weaker one: its point seeds a security that has no price yet — or a
  # retired one whose carried quote is no measurement (#610) — and is dropped
  # otherwise (`PriceOnDay.takes?/3`), so an already priced position keeps
  # the day's price (closing-act finding: F_d carried the delivered units at
  # the booked price while V_d valued them at 0, a loss that never
  # recovered). `seq` is the booking's place in the replay order, which
  # orders the bookings of one day.
  defp trade_points(transactions, walk_start) do
    transactions
    |> Enum.with_index()
    |> Enum.flat_map(fn {tx, seq} ->
      case PriceOnDay.source(tx) do
        nil ->
          []

        source ->
          [
            %{
              date: effective_date(tx, walk_start),
              close: tx.price,
              currency: tx.currency_code,
              price_source: source,
              seq: seq
            }
          ]
      end
    end)
  end

  # A rescale point sorts first on its day (ADR-0028 §2, below); every price
  # point by the one rule's order.
  defp point_key(%{rescale: _ratio, date: date}), do: {Date.to_erl(date), -1, 0}
  defp point_key(point), do: PriceOnDay.order_key(point)

  defp security_currency(%{security: %{currency_code: ccy}}) when is_binary(ccy), do: ccy
  defp security_currency(tx), do: tx.currency_code

  # Advances every pointer map entry to `day`, only re-inserting entries that
  # actually consumed a point — most days change nothing for most keys.
  defp advance_map(map, day, advance_fun) do
    Enum.reduce(map, map, fn {key, entry}, acc ->
      case advance_fun.(entry, day) do
        ^entry -> acc
        advanced -> Map.put(acc, key, advanced)
      end
    end)
  end

  # Advances every security's price pointer to `day` and collects the day's
  # trade-price basis steps (issue #545) as `security_id => {from, to}`. Like
  # `advance_map/3` it only re-inserts entries that actually consumed a point.
  defp advance_pricing(pricing, day) do
    Enum.reduce(pricing, {pricing, %{}}, fn {security_id, entry}, {prices, steps} = unchanged ->
      case advance_entry(entry, day) do
        {^entry, _step} ->
          unchanged

        {advanced, nil} ->
          {Map.put(prices, security_id, advanced), steps}

        {advanced, step} ->
          {Map.put(prices, security_id, advanced), Map.put(steps, security_id, step)}
      end
    end)
  end

  # Returns `{advanced_entry, basis_step | nil}` — the pair of prices
  # bracketing the day's re-pricing, reported only for a security that is
  # **unmeasured** coming into the day. Measurement is evaluated before the
  # day's own points are consumed, so the transition from a fabricated trade
  # price to the security's first quote ever is itself a basis step.
  defp advance_entry(entry, day) do
    measured? = entry.measured? and not stale_retired?(entry)
    {entry, opening} = consume_points(entry, day, :none)
    {entry, basis_step(measured?, opening, entry.price)}
  end

  # Issue #610 (ADR-0010 amendment 2026-09-15, D-3 (b) of the Sprint 11
  # plan): a retired security's carried quote is not a measurement while no
  # newer quote row exists — the feed has stopped, and the price the walk
  # carries is the last close, however old — so the trade point that replaces
  # it emits the basis step like a never-quoted position's would. A quote row
  # anywhere ahead (in `upcoming`, or past the last loaded close,
  # `quoted_beyond?`) keeps the security measured, and the next row
  # re-latches it. The catalog flag,
  # never a day count, is the signal: an actively quoted portfolio is never
  # reclassified, which keeps the #545 byte-identical guarantee by
  # construction.
  defp stale_retired?(%{retired?: true, upcoming: upcoming} = entry),
    do:
      not entry.quoted_beyond? and
        not Enum.any?(upcoming, &match?(%{price_source: :quote}, &1))

  defp stale_retired?(_entry), do: false

  # A rescale point (ADR-0028 §2) moves the *carried* price across a split's
  # effective date (divide by the ratio) instead of setting an absolute close.
  # It sorts first on its day, so a same-day trade or quote point — already in the
  # post-split basis — consumes afterwards and wins as usual. That ordering is
  # what makes `opening` (captured at the day's first price point) share the
  # day's post-split basis with the price replacing it.
  defp consume_points(%{upcoming: [%{rescale: ratio, date: date} | rest]} = entry, day, open) do
    if Date.compare(date, day) in [:lt, :eq] do
      entry = %{entry | price: rescale_carried(entry.price, ratio), upcoming: rest}
      consume_points(entry, day, open)
    else
      {entry, open}
    end
  end

  # A price point dated up to `day` replaces the carried price where the one
  # rule takes it (`PriceOnDay.takes?/3`): a quote and a trade always, a
  # delivery only an unpriced security or a retired one whose stale quote is
  # no measurement; a point it does not take is consumed without effect.
  defp consume_points(
         %{upcoming: [%{date: date, price_source: source} = point | rest]} = entry,
         day,
         open
       ) do
    cond do
      Date.compare(date, day) == :gt ->
        {entry, open}

      PriceOnDay.takes?(entry.price, source, fn -> stale_retired?(entry) end) ->
        # Captured before the point overwrites it: `open` is the price the day's
        # *first* price point replaced, in the day's post-split basis.
        open = opening(open, entry.price)

        price = %{
          close: point.close,
          currency: point.currency,
          price_source: PriceOnDay.served_source(source)
        }

        entry = %{entry | price: price, upcoming: rest, measured?: measured?(entry, point)}
        consume_points(entry, day, open)

      true ->
        consume_points(%{entry | upcoming: rest}, day, open)
    end
  end

  defp consume_points(entry, _day, open), do: {entry, open}

  defp measured?(_entry, %{price_source: :quote}), do: true
  defp measured?(entry, _point), do: entry.measured?

  # The price the day's first price point replaced — `:none` until one is
  # consumed.
  defp opening(:none, replaced), do: {:price, replaced}
  defp opening(open, _replaced), do: open

  # A security that has never carried a quote from an earlier day is priced by
  # its own bookings alone; every re-pricing of it restates a fabricated basis
  # rather than observing a market — including its very first quote, which
  # would otherwise discharge the whole accumulated drift as one day of return.
  # Once a quote has landed the security is measured: later gaps in the feed
  # are just gaps, and the trade prices filling them stay return (issue #545
  # AC 2, quoted portfolios byte-identical).
  defp basis_step(false, {:price, from}, to), do: {from, to}
  defp basis_step(_measured, _opening, _to), do: nil

  defp rescale_carried(nil, _ratio), do: nil

  # The currency and the `price_source` ride along: a rescaled trade price is
  # still a trade price, just restated in the post-split basis.
  defp rescale_carried(%{close: close} = price, {p, q}),
    do: %{price | close: close |> Decimal.mult(q) |> Decimal.div(p)}

  # -- trade-price basis steps (issue #545) -----------------------------------

  # The day's valuation-basis step in base currency: the part of the value
  # change that only re-states a fabricated price. `day_factor/2` neutralises
  # it exactly the way it neutralises an external flow — no market was
  # observed, so it is not return.
  #
  # Per security with a step, the day is replayed as a queue of lots: the
  # sleeve carried in from yesterday at `from`, plus whatever today's legs
  # added at their own price. Every unit that ends the day marked at `to`
  # without having become cash contributes `quantity x (to - basis)`; a sale
  # contributes nothing, because it turned its slice into real cash and its
  # gain against the basis it consumed is genuine return.
  defp basis_adjustment(steps, opening, legs, context, carried_fx) when map_size(steps) > 0 do
    context = carried_rates_context(context, carried_fx)

    Enum.reduce(steps, @zero, fn {security_id, {from, to}}, acc ->
      held = Map.get(opening, security_id, @zero)
      booked = Map.get(legs, security_id, [])
      Decimal.add(acc, security_basis(held, from, to, booked, context))
    end)
  end

  defp basis_adjustment(_steps, _opening, _legs, _context, _carried_fx), do: @zero

  # A basis step restates *yesterday's* closing value into the new price basis,
  # so it converts at yesterday's rates — converting it at today's would cancel
  # the retained sleeve's own currency move out of the return. A currency whose
  # series starts today has no carried rate and falls back to today's, so the
  # step of what is bought today is still converted instead of collapsing to
  # zero. What was held in it before enters today and makes no step
  # (`rated_steps/3`).
  defp carried_rates_context(context, carried_fx) do
    fx =
      Map.new(context.fx, fn {currency, entry} ->
        case Map.get(carried_fx, currency) do
          %{rate: %Decimal{}} = carried -> {currency, carried}
          _absent -> {currency, entry}
        end
      end)

    %{context | fx: fx}
  end

  defp security_basis(held, from, to, legs, context) do
    mark = %{price: to, context: context}

    {lots, delivered} =
      Enum.reduce(legs, {open_lots(held, from), @zero}, &place_leg(&1, &2, mark))

    Enum.reduce(lots, delivered, fn {quantity, basis}, acc ->
      Decimal.add(acc, step_value(quantity, basis, mark))
    end)
  end

  defp open_lots(quantity, price) do
    if Decimal.equal?(quantity, @zero), do: [], else: [{quantity, price}]
  end

  defp step_value(quantity, basis, %{price: to, context: context}),
    do: Decimal.sub(priced(quantity, to, context), priced(quantity, basis, context))

  # A split's scale leg (ADR-0028) multiplies the held quantity. Prices are
  # left alone: the carried price was already rescaled at rank -1 before the
  # day's points, and a split replays first within the day (`intra_day_order`),
  # so the only lot in the queue is the opening sleeve at that already-rescaled
  # `from`.
  defp place_leg({:scale, ratio}, {lots, delivered}, _mark) do
    {Enum.map(lots, fn {qty, basis} -> {Projection.scale_quantity(qty, ratio), basis} end),
     delivered}
  end

  # A trade at a price in a currency without a rate states no basis that
  # converts: its units join at the day's price, as a price-less delivery's do.
  defp place_leg({:trade, delta, price}, acc, %{context: context} = mark) do
    basis = if rate_path?(price.currency, context.base, context.fx), do: price, else: mark.price
    settle_leg(acc, delta, basis, false, mark)
  end

  defp place_leg({:mark, delta}, acc, mark), do: settle_leg(acc, delta, mark.price, true, mark)

  # Places one quantity leg on the security's lot queue. A disposal consumes
  # the **most recently acquired** lot first: what a day buys is netted against
  # what the same day sells, and only the residual reaches the sleeve carried
  # in from yesterday. `carried?` marks a disposal that produced no cash (an
  # outbound delivery, a depot transfer) — those units are still marked at the
  # day's price, in the day's external flow or in the counter depot, so their
  # re-pricing stays a basis step.
  defp settle_leg({[], delivered}, delta, price, _carried?, _mark),
    do: {new_lot(delta, price), delivered}

  defp settle_leg({[{quantity, basis} | rest] = lots, delivered}, delta, price, carried?, mark) do
    if closing?(quantity, delta) do
      taken = closed_quantity(quantity, delta)

      delivered =
        if carried?,
          do: Decimal.add(delivered, step_value(Decimal.negate(taken), basis, mark)),
          else: delivered

      remaining = keep_lot(Decimal.add(quantity, taken), basis, rest)
      settle_leg({remaining, delivered}, Decimal.sub(delta, taken), price, carried?, mark)
    else
      {new_lot(delta, price) ++ lots, delivered}
    end
  end

  # The queue only ever holds lots of one sign — an opposite leg consumes
  # rather than joins — so testing the head decides the whole queue.
  defp closing?(quantity, delta) do
    (Decimal.positive?(quantity) and Decimal.negative?(delta)) or
      (Decimal.negative?(quantity) and Decimal.positive?(delta))
  end

  # The signed slice of `delta` this lot absorbs: `delta`'s sign, magnitude
  # capped by the lot.
  defp closed_quantity(quantity, delta) do
    magnitude = Decimal.min(Decimal.abs(quantity), Decimal.abs(delta))
    if Decimal.negative?(delta), do: Decimal.negate(magnitude), else: magnitude
  end

  defp keep_lot(quantity, basis, rest) do
    if Decimal.equal?(quantity, @zero), do: rest, else: [{quantity, basis} | rest]
  end

  defp new_lot(delta, price) do
    if Decimal.equal?(delta, @zero), do: [], else: [{delta, price}]
  end

  defp priced(_quantity, nil, _context), do: @zero

  defp priced(quantity, %{close: close, currency: currency}, context),
    do: to_base(Decimal.mult(quantity, close), currency, context)

  defp portfolio_value(state, context) do
    securities =
      Enum.reduce(state.qty, @zero, fn {security_id, qty}, acc ->
        Decimal.add(acc, security_value(security_id, qty, context))
      end)

    Enum.reduce(state.cash, securities, fn {account_id, balance}, acc ->
      Decimal.add(acc, cash_term(account_id, balance, context))
    end)
  end

  # The cash `portfolio_value/2` adds, summed alone (the stacked chart's cash
  # band, I23).
  defp cash_value(cash, context) do
    Enum.reduce(cash, @zero, fn {account_id, balance}, acc ->
      Decimal.add(acc, cash_term(account_id, balance, context))
    end)
  end

  defp cash_term(account_id, balance, context),
    do: to_base(balance, Map.get(context.currencies, account_id), context)

  defp security_value(security_id, qty, context) do
    case Map.get(context.pricing, security_id) do
      %{price: %{close: %Decimal{} = close, currency: currency}} ->
        to_base(Decimal.mult(qty, close), currency, context)

      _ ->
        @zero
    end
  end

  # A quantity leg's value in the day's external flow (#779, ADR-0010
  # amendment 2026-09-15, aligned with ADR-0034 §1): a delivery carrying a
  # booked price is valued at that price — a total loss booked out at 0 is
  # an outflow of 0, so the loss stays in the return — and every other
  # external quantity leg, a price-less delivery included, keeps the day's
  # carried price. Holdings themselves are always valued at the day's price
  # (`security_value/3`), whatever price they arrived at.
  defp leg_value(
         %{type: type, price: %Decimal{} = price, currency_code: currency},
         _security_id,
         delta,
         context
       )
       when type in ["inbound_delivery", "outbound_delivery"] and is_binary(currency),
       do: to_base(Decimal.mult(delta, price), currency, context)

  defp leg_value(_tx, security_id, delta, context),
    do: security_value(security_id, delta, context)

  # -- in-memory FX ------------------------------------------------------------

  # Preloads the EUR-hub rate series for every currency the walk can touch
  # (account, security/trade and transaction currencies plus the base), so the
  # daily conversion never queries. GBX is priced through GBP × 100, mirroring
  # `Portfolixir.Fx`.
  defp init_fx(transactions, account_currencies, base, walk_start) do
    transactions
    |> Enum.flat_map(&[&1.currency_code, security_currency(&1)])
    |> Enum.concat(Map.values(account_currencies))
    |> Enum.concat([base])
    |> Enum.flat_map(fn
      "GBX" -> ["GBP"]
      ccy -> [ccy]
    end)
    |> Enum.uniq()
    |> Enum.reject(&(&1 in [nil, @hub]))
    |> Map.new(fn ccy ->
      carried =
        case Fx.hub_rate_before(ccy, Date.add(walk_start, -1)) do
          %{rate: %Decimal{} = rate} -> rate
          _ -> nil
        end

      points =
        ccy
        |> Fx.series(walk_start)
        |> Enum.map(&%{date: &1.date, rate: &1.rate})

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

  # A missing rate path contributes zero rather than failing the whole series;
  # ADR-0010 records this trade-off.
  defp to_base(amount, currency, context) do
    case conversion_rate(currency, context.base, context.fx) do
      {:ok, rate} -> Decimal.mult(amount, rate)
      {:error, _reason} -> @zero
    end
  end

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
      _ -> {:error, :no_rate}
    end
  end

  defp eur_rate(_ccy, _fx), do: {:error, :no_rate}

  # -- chaining ---------------------------------------------------------------

  defp chain_day(point, {acc, growth, flows, prev}) do
    growth = Decimal.mult(growth, day_factor(point, prev))
    entry = Map.put(point, :cumulative_ttwror, Decimal.sub(growth, @one))
    {[entry | acc], growth, Decimal.add(flows, point.flow), point.value}
  end

  defp baseline([]), do: @zero
  defp baseline(before), do: List.last(before).value

  defp end_value([], start_value), do: start_value
  defp end_value(series, _start_value), do: List.last(series).value

  @doc """
  The calendar slices of a period's series, the rows of the chart's data
  table (#564; S35 F2, #1516, R-010): years when the series spans more than
  a year, months otherwise.

  `series` is a `summarise/2` result's `series` (every walked day of the
  window, never a downsampled one) and `start_value` that result's
  `start_value`, the close of the day before the window (ADR-0051's
  baseline). Each slice opens at the close before it: the first at
  `start_value`, every later one at the previous slice's last close. So the
  first slice measures from where the period starts, as its TTWROR and its
  flows already do, and a flow on the window's first day is in its net
  flows only.

  Answers `%{unit: :year | :month, slices: [slice]}`, each slice
  `%{first_date:, end_date:, start_value:, end_value:, ttwror:, net_flows:}`:
  `ttwror` is the slice's own return chained out of the cumulative series,
  `(1 + cum_end) / (1 + cum_start) − 1`, `nil` when the growth base is zero;
  `net_flows` sums the slice's external flows. All `Decimal`; nothing is
  stored and no payload carries the slices.
  """
  @spec table_slices([map()], Decimal.t()) :: %{unit: :year | :month, slices: [map()]}
  def table_slices([], _start_value), do: %{unit: :month, slices: []}

  def table_slices(series, %Decimal{} = start_value) do
    first = List.first(series)
    last = List.last(series)
    unit = if Date.diff(last.date, first.date) > 366, do: :year, else: :month
    opening = %{value: start_value, cumulative_ttwror: @zero}

    {slices, _prev} =
      series
      |> Enum.chunk_by(&slice_key(&1.date, unit))
      |> Enum.map_reduce(opening, fn chunk, prev ->
        chunk_last = List.last(chunk)

        slice = %{
          first_date: List.first(chunk).date,
          end_date: chunk_last.date,
          start_value: prev.value,
          end_value: chunk_last.value,
          ttwror: slice_return(prev.cumulative_ttwror, chunk_last.cumulative_ttwror),
          net_flows: Enum.reduce(chunk, @zero, &Decimal.add(&1.flow, &2))
        }

        {slice, chunk_last}
      end)

    %{unit: unit, slices: slices}
  end

  defp slice_key(date, :year), do: date.year
  defp slice_key(date, :month), do: {date.year, date.month}

  @doc """
  A slice's own return chained out of two cumulative returns,
  `(1 + c_end) / (1 + c_start) − 1`, or `nil` when the growth base
  `1 + c_start` is zero. The one rule both columns of the chart's data
  table use: the row's TTWROR out of the cumulative TTWROR
  (`table_slices/2`), and the benchmark's return out of the comparison's
  `cumulative_return` (`benchmark_slices/2`; ADR-0046's amendment of
  2026-12-12, point 3).
  """
  @spec slice_return(Decimal.t(), Decimal.t()) :: Decimal.t() | nil
  def slice_return(%Decimal{} = start_cum, %Decimal{} = end_cum) do
    base = Decimal.add(@one, start_cum)

    if Decimal.compare(base, @zero) == :eq,
      do: nil,
      else: @one |> Decimal.add(end_cum) |> Decimal.div(base) |> Decimal.sub(@one)
  end

  @doc """
  The benchmark's column of the chart's data table (S40 V1, #1527, R-023;
  ADR-0046's amendment of 2026-12-12, point 3): for each slice of
  `table_slices/2`, the benchmark's return over that slice, chained out of
  the comparison's bought-once `cumulative_return` by `slice_return/2`,
  the rule the row's TTWROR uses.

  `comparison` is a `Benchmark.compare/3` answer: its
  `bought_once.series` (`cumulative_return` against the close of
  `window.rebase_day`), `window` and `requested_window`. A slice opens at
  the close before it (the previous slice's last day; the first slice the
  day before its first day), as `table_slices/2` opens it.

  Answers one entry per slice, in order: `nil` where the slice ends before
  the benchmark's first close (or the comparison covers no window), else
  `%{return:, since:}`: `return` the slice's return (`nil` where a day it
  needs is missing from the series), `since` the benchmark's first close
  when the benchmark is late (its covered window starts after the
  requested one) and the slice opens before that close, so the figure is
  counted from it, else `nil`. All `Decimal`; nothing is stored and no
  payload carries it (point 4).
  """
  @spec benchmark_slices([map()], map()) :: [
          nil | %{return: Decimal.t() | nil, since: Date.t() | nil}
        ]
  def benchmark_slices([], _comparison), do: []

  def benchmark_slices(slices, %{window: %{rebase_day: nil}}),
    do: Enum.map(slices, fn _ -> nil end)

  def benchmark_slices(
        [first | _] = slices,
        %{window: window, bought_once: %{series: series}} = comparison
      ) do
    rebase = window.rebase_day
    late? = benchmark_since(comparison) != nil
    by_date = Map.new(series, &{&1.date, &1.cumulative_return})

    {cells, _last_end} =
      Enum.map_reduce(slices, Date.add(first.first_date, -1), fn slice, opening ->
        {benchmark_slice(slice, opening, rebase, late?, by_date), slice.end_date}
      end)

    cells
  end

  defp benchmark_slice(slice, opening, rebase, late?, by_date) do
    if Date.compare(slice.end_date, rebase) == :lt do
      nil
    else
      {start_cum, since} =
        case Date.compare(opening, rebase) do
          :gt -> {level_on(by_date, rebase, opening), nil}
          :eq -> {@zero, nil}
          :lt -> {@zero, if(late?, do: rebase)}
        end

      end_cum = level_on(by_date, rebase, slice.end_date)
      %{return: start_cum && end_cum && slice_return(start_cum, end_cum), since: since}
    end
  end

  @doc """
  The day a late benchmark's return is counted from: its first close
  (`window.rebase_day`) when its covered window starts after the requested
  one, else `nil` — a benchmark that covers the period counts from the
  period's start (ADR-0046's amendment of 2026-12-12, points 2, 3 and 5).
  One answer for the table's „from“, the tooltip's „since“ and the
  section's help text.
  """
  @spec benchmark_since(map()) :: Date.t() | nil
  def benchmark_since(%{
        window: %{start_date: %Date{} = covered, rebase_day: %Date{} = rebase},
        requested_window: %{start_date: %Date{} = requested}
      }) do
    if Date.compare(covered, requested) == :gt, do: rebase
  end

  def benchmark_since(_comparison), do: nil

  # The benchmark's cumulative return on a day: 0 on the rebase day, whose
  # close it is counted against, else the series' figure (nil if missing).
  defp level_on(by_date, rebase, day) do
    if Date.compare(day, rebase) == :eq, do: @zero, else: Map.get(by_date, day)
  end

  @doc """
  One day's return factor `1 + r_d` against the previous day's value.

  `r_d = (V_d + out_d + L_d) / (V_{d−1} + in_d + B_d + E_d) − 1`. At the
  start of the day stand what came in after the day's flows are netted (`in_d`),
  the trade-price basis step `B_d` (issue #545) and what entered with an
  exchange rate `E_d`; at its end what went out after they are (`out_d`, #1706)
  and what left for want of a rate `L_d` (#1690). A day whose
  base is zero or negative (nothing meaningfully invested) contributes no
  return — a near-zero base would otherwise explode the chain. Nor does a day
  that opens below zero, `V_{d−1} + B_d + E_d < 0`: what comes in on it pays a
  debt first, and what is left is no base (#1710).

  Public so every chaining caller shares one definition: `SnapshotComparison`
  chains the same daily points from the as-of date, `Performance.Bands` the
  points of each band.
  """
  def day_factor(point, prev) do
    case return_factor(point, prev) do
      {:ok, factor} -> factor
      :no_return -> @one
    end
  end

  @doc """
  One day's return factor, or `:no_return` when the day has no return base.

  `day_factor/2` chains a baseless day as `1`, which is right for a cumulative
  return — the chain must not break — and wrong for a return *distribution*:
  a day with nothing invested is not a day of zero return, it is no
  observation at all (ADR-0047 §5). The derived metrics read this one so the
  two meanings never share a value.
  """
  @spec return_factor(map(), Decimal.t()) :: {:ok, Decimal.t()} | :no_return
  def return_factor(point, prev) do
    {came_in, went_out} = netted(point)
    {entered, left} = unrated_of(point)
    opening = prev |> Decimal.add(basis_of(point)) |> Decimal.add(entered)
    base = Decimal.add(opening, came_in)
    worth = point.value |> Decimal.add(went_out) |> Decimal.add(left)

    if Decimal.gt?(base, @zero) and not Decimal.negative?(opening) do
      {:ok, Decimal.div(worth, base)}
    else
      :no_return
    end
  end

  # What came in and what went out, netted: units that came in and went out on
  # the day paid for no purchase, so what they brought stays on both sides.
  defp netted(%{flow: flow} = point) do
    came_in = flow |> Decimal.add(round_trip_of(point)) |> Decimal.max(@zero)
    {came_in, Decimal.sub(came_in, flow)}
  end

  defp round_trip_of(point), do: Map.get(point, :round_trip, @zero)

  defp unrated_of(%{unrated: %{entered: entered, left: left}}), do: {entered, left}
  defp unrated_of(_point), do: {@zero, @zero}

  defp basis_of(point), do: Map.get(point, :basis, @zero)

  @doc """
  The trade costs a walk point carries (#708), defaulting to zero so a point
  from an older stored payload never reads as `nil` in arithmetic.
  """
  def trade_costs_of(point), do: Map.get(point, :trade_costs) || @zero

  # -- kept figures: each position apart inside a window (ADR-0051 §5) --------
  #
  # The contribution walk is this walk with one more key in its state,
  # `:kept`. Everything below only READS what the walk already holds -- the
  # day's quantities, cash, prices and rates -- and writes into `:kept`, which
  # no walk output reads. That is ADR-0051 I9 by construction: the daily
  # points, and everything chained from them, are computed by the same
  # expressions from the same inputs whether or not a window is kept.

  @no_position %{
    start_value: Decimal.new("0"),
    end_value: Decimal.new("0"),
    net_flows: Decimal.new("0"),
    income: Decimal.new("0"),
    costs: Decimal.new("0"),
    held_at_start: false,
    held_at_end: false,
    # day => :no_price | :no_rate, for the baseline day and each window day
    # the position was held and counted zero (ADR-0051 §10, as amended
    # 2026-11-19)
    unvalued: %{},
    # window day => true, for each day the position was held and valued: a
    # position valued on no day of the window is told apart by it (ADR-0061
    # §4); a map, not a count, so a day held in two portfolios counts once
    valued: %{}
  }

  # The remainder lines (ADR-0051 §3), each summed from its own bookings.
  @no_lines %{
    interest: Decimal.new("0"),
    standalone_fees_and_taxes: Decimal.new("0"),
    cash_currency_effect: Decimal.new("0"),
    unrated_value: Decimal.new("0")
  }

  # The window a contribution is kept over, and the one the trading activity
  # sums over (ADR-0063 §2): exactly the window `do_summarise/2` chains -- the
  # start clamped to the first walked day, the end clamped to today -- or `nil`
  # when it holds no walked day (an empty result, never a table of zeros,
  # ADR-0051 §4).
  @doc false
  def period_window(_period, _today, nil), do: nil

  def period_window(period, today, first_date) do
    start_date = clamp_start(period_start(period, today), first_date)
    end_date = period_end(period, today)

    if Date.compare(start_date, end_date) == :gt,
      do: nil,
      else: %{start: start_date, end: end_date}
  end

  defp from_baseline(%{} = window, opts),
    do:
      if(Keyword.get(opts, :from_baseline, false),
        do: Map.put(window, :from_baseline, true),
        else: window
      )

  defp from_baseline(nil, _opts), do: nil

  # `bands: true` (I23, FR-53, the stacked chart) also keeps every window
  # day's values apart: each held security's value and the cash, the terms
  # `portfolio_value/2` adds up (`observe_bands/3`).
  defp with_bands(%{} = window, opts),
    do:
      if(Keyword.get(opts, :bands, false),
        do: Map.put(window, :bands, true),
        else: window
      )

  defp with_bands(nil, _opts), do: nil

  defp open_kept(state, nil, _transactions), do: state

  defp open_kept(state, window, transactions) do
    kept =
      %{
        window: window,
        # The walk's baseline rule (ADR-0051 §4): the start value is the close
        # of the last walked day before the window. A walk that starts inside
        # the window never sees this day, so its positions start at 0.
        baseline: Date.add(window.start, -1),
        positions: %{},
        lines: @no_lines,
        securities: security_labels(transactions)
      }
      |> open_bands(window)

    Map.put(state, :kept, kept)
  end

  # The stacked chart's days (I23): `date => %{securities: %{id => value},
  # cash: value, flows: %{id => flow}, round_trips: %{id => value}, basis: %{id
  # => step}}` for each window day, `round_trips` what went out for units that
  # came in the same day, and the cash at the baseline day's close, the cash
  # band's start value (0 when the walk starts inside the window, as a
  # position's is).
  # `day_flows` gathers the day's flows per position while its bookings are
  # applied (FR-57, the per-band return); `observe_bands/3` moves them into
  # the day.
  defp open_bands(kept, %{bands: true}),
    do: Map.merge(kept, %{days: %{}, cash_start: @zero, day_flows: %{}, day_trips: %{}})

  defp open_bands(kept, _window), do: kept

  # Name, ISIN and WKN of every security the ledger names, from the
  # preloaded rows. The WKN tells twins without an ISIN apart on the
  # contribution table (#1154); the API payload does not carry it.
  defp security_labels(transactions) do
    for %{security_id: id, security: %Portfolixir.Catalog.Security{} = security} <- transactions,
        into: %{},
        do: {id, %{name: security.name, isin: security.isin, wkn: security.wkn}}
  end

  # The day's observations, made after its bookings: the close of the
  # baseline day gives the start values, the window's last day the end values.
  defp keep_day(%{kept: kept} = closing, opening, context, carried_fx, {steps, legs, carried}) do
    kept =
      kept
      |> observe_day(closing.qty, context)
      |> keep_carried(carried, context)
      |> observe_bands(closing, context, {{steps, legs}, opening.qty, carried_fx})
      |> revalue_cash(opening.cash, context, carried_fx)

    %{closing | kept: kept}
  end

  defp keep_day(closing, _opening, _context, _carried_fx, _day_terms), do: closing

  # What the walk carried into the day and counts from today on, or no longer
  # (`carried_crossings/4`): a position's is a flow into it or out of it, so
  # its contribution starts with its currency's first rate (ADR-0051 §5), and
  # all of it is the line "value without an exchange rate" (§3).
  defp keep_carried(kept, carried, context) do
    if in_window?(kept.window, context.day) do
      flows =
        for {security_id, {side, value}} <- carried.positions,
            do: {security_id, if(side == :entered, do: value, else: Decimal.negate(value))}

      kept
      |> add_flows(flows)
      |> add_line(:unrated_value, Unrated.value(carried.crossed))
    else
      kept
    end
  end

  # The currency effect on cash (ADR-0051 §3): each in-scope account's balance
  # carried in from yesterday, valued at today's rate minus at yesterday's --
  # the rates `portfolio_value/2` valued it at on each day. The day's bookings
  # are converted at today's rate where they are kept, so the two together
  # are the account's whole change in base value. A balance in the base
  # currency revalues by exactly zero. One whose currency had no rate path
  # yesterday has no value to revalue: it enters today (`keep_carried/3`).
  defp revalue_cash(kept, opening_cash, context, carried_fx) do
    if in_window?(kept.window, context.day) do
      yesterday = %{context | fx: carried_fx}

      revaluation =
        for {account_id, balance} <- opening_cash,
            currency = Map.get(context.currencies, account_id),
            rate_path?(currency, context.base, carried_fx),
            reduce: @zero do
          acc ->
            acc
            |> Decimal.add(to_base(balance, currency, context))
            |> Decimal.sub(to_base(balance, currency, yesterday))
        end

      add_line(kept, :cash_currency_effect, revaluation)
    else
      kept
    end
  end

  # The stacked chart's terms (I23): on each window day every held
  # security's value and the cash, each exactly the term `portfolio_value/2`
  # adds for the day, so the day's terms sum to its `value`; on the baseline
  # day the cash alone, the cash band's start value. A walk without bands
  # keeps nothing here.
  #
  # The per-band return (FR-57, Sprint 28 S3) reads two more terms per day:
  # each position's flows of the day (ADR-0051's, gathered by `add_flows/2`)
  # and its trade-price basis step (#545), the day's `basis` split by
  # security. Both are read from what the walk already holds; neither is
  # read by any walk output.
  defp observe_bands(%{days: days, baseline: baseline} = kept, closing, context, basis_terms) do
    cond do
      context.day == baseline ->
        %{kept | cash_start: cash_value(closing.cash, context)}

      in_window?(kept.window, context.day) ->
        securities =
          Map.new(closing.qty, fn {security_id, qty} ->
            {security_id, security_value(security_id, qty, context)}
          end)

        day = %{
          securities: securities,
          cash: cash_value(closing.cash, context),
          flows: kept.day_flows,
          round_trips: kept.day_trips,
          basis: basis_by_security(basis_terms, context)
        }

        %{kept | days: Map.put(days, context.day, day), day_flows: %{}, day_trips: %{}}

      true ->
        kept
    end
  end

  defp observe_bands(kept, _closing, _context, _basis_terms), do: kept

  # The day's basis step per security: each term `basis_adjustment/5` adds,
  # from the same inputs, so they sum to the day's `basis`.
  defp basis_by_security({{steps, _legs}, _opening, _carried_fx}, _context)
       when map_size(steps) == 0,
       do: %{}

  defp basis_by_security({{steps, legs}, opening, carried_fx}, context) do
    context = carried_rates_context(context, carried_fx)

    Map.new(steps, fn {security_id, {from, to}} ->
      held = Map.get(opening, security_id, @zero)
      booked = Map.get(legs, security_id, [])
      {security_id, security_basis(held, from, to, booked, context)}
    end)
  end

  # The baseline day's close is the start value, so a held position the
  # walk counted zero there is named with the day, as on a window day
  # (ADR-0051 §10 as amended 2026-11-19, #1472): its whole value would
  # otherwise read as the window's contribution, unmarked. It is no window
  # day, so it never counts as valued (ADR-0061 §4).
  defp observe_day(%{baseline: day} = kept, held, %{day: day} = context) do
    kept
    |> record_unvalued(held, context, :baseline)
    |> record_values(held, context, :start_value, :held_at_start)
  end

  defp observe_day(kept, held, context) do
    if in_window?(kept.window, context.day) do
      kept
      |> record_unvalued(held, context, :window)
      |> record_end(held, context)
    else
      kept
    end
  end

  defp record_end(%{window: %{end: day}} = kept, held, %{day: day} = context),
    do: record_values(kept, held, context, :end_value, :held_at_end)

  defp record_end(kept, _held, _context), do: kept

  # A held position the walk valued at zero today is named with the day and
  # the reason (ADR-0051 §10). It keeps contributing zero, exactly as the
  # walk counts it, so the identity holds. A held position it valued on a
  # window day is marked valued for the day (ADR-0061 §4); the baseline
  # day counts only when it was unvalued.
  defp record_unvalued(kept, held, context, day_kind) do
    Enum.reduce(held, kept, fn {security_id, _quantity}, acc ->
      case {unvalued_reason(security_id, context), day_kind} do
        {nil, :baseline} ->
          acc

        {nil, :window} ->
          update_position(acc, security_id, &put_in(&1, [:valued, context.day], true))

        {reason, _day_kind} ->
          update_position(acc, security_id, &put_in(&1, [:unvalued, context.day], reason))
      end
    end)
  end

  # The two ways `security_value/3` counts a held position zero: no price at
  # all, or no rate path from the price's currency to the base. The walk
  # reads no close of 0 or below as a price (`held_quotes/3`, #1473), so no
  # close reaches the case below; a price of 0 or below now comes only from
  # a sale or an outbound delivery booked at 0 (a write-off, ADR-0010; an
  # acquisition at 0 is no price, `PriceOnDay.source/1`), which the walk
  # values at it, and which stays no price for the count, as before:
  # the units counted zero there, so their whole value would otherwise read
  # as an unmarked contribution when the first close arrives (#1472's
  # failure). ADR-0051's amendment of 2026-11-21 concerns closes only.
  defp unvalued_reason(security_id, context) do
    case Map.get(context.pricing, security_id) do
      %{price: %{close: %Decimal{} = close, currency: currency}} ->
        cond do
          Decimal.compare(close, @zero) != :gt -> :no_price
          match?({:ok, _rate}, conversion_rate(currency, context.base, context.fx)) -> nil
          true -> :no_rate
        end

      _unpriced ->
        :no_price
    end
  end

  # Each held position's value, exactly the term `portfolio_value/2` adds up.
  defp record_values(kept, held, context, value_key, held_key) do
    Enum.reduce(held, kept, fn {security_id, quantity}, acc ->
      value = security_value(security_id, quantity, context)
      update_position(acc, security_id, &Map.merge(&1, %{value_key => value, held_key => true}))
    end)
  end

  defp update_position(kept, security_id, fun) do
    position = Map.get(kept.positions, security_id, @no_position)
    %{kept | positions: Map.put(kept.positions, security_id, fun.(position))}
  end

  defp add_to_position(kept, security_id, key, amount),
    do:
      update_position(
        kept,
        security_id,
        &Map.update!(&1, key, fn sum -> Decimal.add(sum, amount) end)
      )

  defp add_flows(kept, leg_values) do
    Enum.reduce(leg_values, kept, fn {security_id, value}, acc ->
      acc
      |> add_to_position(security_id, :net_flows, value)
      |> add_day_flow(security_id, value)
    end)
  end

  # With bands (FR-57) the day's flows are gathered per position as well.
  defp add_day_flow(%{day_flows: flows} = kept, security_id, value),
    do: %{kept | day_flows: Map.update(flows, security_id, value, &Decimal.add(&1, value))}

  defp add_day_flow(kept, _security_id, _value), do: kept

  # One booking inside the window, read from the legs the walk just applied:
  # in a scoped walk only the kept (in-view) legs, exactly as the walk keeps
  # them (ADR-0019). Outside the window, and in every walk that keeps no
  # window, nothing happens.
  defp keep_booking(%{kept: kept} = state, tx, legs, context) do
    if in_window?(kept.window, context.day),
      do: %{state | kept: kept |> keep_legs(tx, legs, context) |> keep_trip(kept, tx, context)},
      else: state
  end

  defp keep_booking(state, _tx, _legs, _context), do: state

  # With bands, the part of the booking's flow for units that came in the same day.
  defp keep_trip(%{day_flows: flows, day_trips: trips} = kept, before, tx, context) do
    id = tx.security_id
    flow = Decimal.sub(Map.get(flows, id, @zero), Map.get(before.day_flows, id, @zero))
    {trip, _costs} = round_trip(tx, flow, context)

    if Decimal.equal?(trip, @zero),
      do: kept,
      else: %{kept | day_trips: Map.update(trips, id, trip, &Decimal.add(&1, trip))}
  end

  defp keep_trip(kept, _before, _tx, _context), do: kept

  defp in_window?(%{start: start_date, end: end_date}, day),
    do: Date.compare(day, start_date) != :lt and Date.compare(day, end_date) != :gt

  # Nothing of the booking is inside the scope.
  defp keep_legs(kept, _tx, %{cash: [], quantities: []}, _context), do: kept

  # A booking with one side in a currency without a rate (`crossing/4`): the
  # units the total counts are the position's flow, the trade's fees and taxes
  # its costs, and what crossed is the line of its own. Units that count
  # nothing yet are no flow: their position starts with the first rate
  # (ADR-0051 §5, as amended 2026-12-24).
  defp keep_legs(kept, tx, %{crossing: %{units: units, cost: cost, amount: amount}}, _context) do
    kept = kept |> add_flows(units) |> add_line(:unrated_value, amount)
    if cost, do: add_to_position(kept, tx.security_id, :costs, cost), else: kept
  end

  # An external booking moved money or units across the portfolio's edge, and
  # its value is in the day's flow. A delivery's units are a flow into (or
  # out of) the position at exactly the value the walk's flow gives them: the
  # booked price, else the day's price (#779). Deposits, removals and a
  # snapshot's jump move cash only; they never reach the result, so they are
  # kept nowhere (ADR-0051 §3, I4).
  defp keep_legs(kept, tx, %{effect: %{external: true}} = legs, context),
    do: add_flows(kept, market_leg_values(legs.quantities, tx, context))

  # A booking straddling a view's boundary (ADR-0019): the walk books the
  # kept quantity legs' value as the day's boundary flow, so each is a flow
  # into (or out of) its position. A depot transfer to an out-of-view depot
  # is a flow out at the moved value, so the position is not charged with the
  # move (ADR-0051 §6). A straddle's kept cash leg is flow and balance at
  # once: it nets out of the result, and nothing is kept for it.
  #
  # A trade whose units are kept while its cash is not carries its fees and
  # taxes as the position's costs, as the walk counts them (ADR-0051 §1's
  # sentence of 2026-12-03, #1510): the boundary flow is the cash leg, so
  # the position's flow is that less the costs, and flow plus costs is still
  # exactly what the walk books, which keeps I1. A trade whose units are
  # outside the view keeps nothing, its fee included.
  defp keep_legs(kept, tx, %{straddle?: true} = legs, context) do
    flows = booked_leg_values(legs.effect, legs.quantities, tx, context)

    case trade_cost(tx, context) do
      nil ->
        add_flows(kept, flows)

      cost ->
        kept
        |> add_flows(
          Enum.map(flows, fn {security_id, value} -> {security_id, Decimal.sub(value, cost)} end)
        )
        |> add_to_position(tx.security_id, :costs, cost)
    end
  end

  defp keep_legs(kept, tx, legs, context), do: keep_internal(kept, tx.type, tx, legs, context)

  # A trade moved its units at its own price (ADR-0051 §5): `+ price ×
  # quantity` into the position for a buy, `−` for a sell, at the booking
  # day's rate, and its fees and taxes are the position's costs, read in its
  # cash account's currency (#1051). A trade with no rate for its price
  # currency flows in at its cash leg less those costs (`trade_flows/4`).
  # What its cash leg moved beyond that is the trade's settlement
  # difference: for a cross-currency trade the broker's rate against the hub
  # rate (ADR-0015, ADR-0033), which the currency effect on cash holds (§3).
  # A same-currency trade whose cash agrees with price × quantity and its
  # costs leaves exactly zero.
  defp keep_internal(kept, type, tx, legs, context) when type in ["buy", "sell"] do
    cash = total_add_cash_base(legs.cash, tx, context)
    {flows, cost} = trade_flows(legs.quantities, tx, cash, context)

    settlement =
      cash
      |> Decimal.add(sum_leg_values(flows))
      |> Decimal.add(cost)

    kept
    |> add_flows(flows)
    |> add_to_position(tx.security_id, :costs, cost)
    |> add_line(:cash_currency_effect, settlement)
  end

  # A dividend as credited: the booking's amount, net of the withholding
  # recorded on it, at the booking day's rate (§1, the Income facet's "net").
  defp keep_internal(kept, "dividend", tx, legs, context),
    do:
      add_to_position(kept, tx.security_id, :income, total_add_cash_base(legs.cash, tx, context))

  # An interest booking that names a security is that position's income as
  # credited, at the booking day's rate, as a dividend is: a bond's coupon
  # (ADR-0051's amendment of 2026-10-09, #928). One that names none, account
  # interest or a coupon stored without its bond, is the interest line (§3).
  defp keep_internal(kept, "interest", %{security_id: nil} = tx, legs, context),
    do: add_line(kept, :interest, total_add_cash_base(legs.cash, tx, context))

  defp keep_internal(kept, "interest", tx, legs, context),
    do:
      add_to_position(kept, tx.security_id, :income, total_add_cash_base(legs.cash, tx, context))

  # Fees and taxes no trade carries, even when one names a security: #708's
  # definition of a standalone cost (§3).
  defp keep_internal(kept, type, tx, legs, context) when type in ["fee", "tax", "tax_refund"],
    do: add_line(kept, :standalone_fees_and_taxes, total_add_cash_base(legs.cash, tx, context))

  # A transfer between two accounts inside the scope nets out, except for
  # what its two legs leave in the base currency.
  defp keep_internal(kept, "cash_transfer", tx, legs, context),
    do: add_line(kept, :cash_currency_effect, total_add_cash_base(legs.cash, tx, context))

  # A split is a scale leg (ADR-0028): nothing enters or leaves the position,
  # so it is no flow. The end value counts the post-split units at the
  # post-split price, and what is left is the market's move alone (I5).
  defp keep_internal(kept, "split", _tx, _legs, _context), do: kept

  # A transfer between two depots inside the scope moves units of one
  # security from one depot to the other: its two legs cancel, and the
  # position is held throughout (I6). Across a view's boundary it straddles.
  defp keep_internal(kept, "security_transfer", _tx, _legs, _context), do: kept

  defp add_line(kept, line, amount),
    do: %{kept | lines: Map.update!(kept.lines, line, &Decimal.add(&1, amount))}

  # A trade priced in a currency with no rate path to the base on its booking
  # day, of units the day's price does value (else it is a `crossing/4`),
  # would bring them in at zero, and the currency line would book the purchase
  # as a loss (review round). Its one unit leg takes the cash leg instead: its
  # flow is the cash leg less its fees and taxes, which are its costs as on
  # any trade (§1, #708's trade costs kept per security), so no settlement
  # difference is left.
  #
  # Returns the trade's flows into its positions and the costs they carry.
  defp trade_flows([{_account_id, security_id, _delta}] = quantities, tx, cash, context) do
    case conversion_rate(tx.currency_code, context.base, context.fx) do
      {:ok, _rate} ->
        priced_trade(quantities, tx, context)

      {:error, _reason} ->
        cost = trade_cost(tx, context) || @zero
        {[{security_id, cash |> Decimal.negate() |> Decimal.sub(cost)}], cost}
    end
  end

  defp trade_flows(quantities, tx, _cash, context), do: priced_trade(quantities, tx, context)

  defp priced_trade(quantities, tx, context),
    do: {trade_leg_values(quantities, tx, context), trade_cost(tx, context) || @zero}

  defp trade_leg_values(quantities, tx, context) do
    for {_account_id, security_id, delta} <- quantities,
        do: {security_id, to_base(Decimal.mult(delta, tx.price), tx.currency_code, context)}
  end

  # One view's kept figures: each walked portfolio's, summed per position.
  defp merge_kept(_analyses, nil), do: nil

  defp merge_kept(analyses, window) do
    merged = %{
      window: window,
      baseline: Date.add(window.start, -1),
      positions: %{},
      lines: @no_lines,
      securities: %{}
    }

    analyses
    |> Enum.map(&Map.get(&1, :contribution))
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce(open_bands(merged, window), fn kept, acc ->
      %{
        acc
        | positions:
            Map.merge(acc.positions, kept.positions, fn _id, a, b -> merge_position(a, b) end),
          lines: Map.merge(acc.lines, kept.lines, fn _line, a, b -> Decimal.add(a, b) end),
          securities: Map.merge(acc.securities, kept.securities)
      }
      |> merge_bands(kept)
    end)
  end

  # The stacked chart's days across portfolios (I23): per day, a security's
  # values, flows and basis steps and the cash add up, exactly as
  # `merged_daily/3` adds the values; a portfolio whose walk has no point on
  # a day adds nothing to it.
  defp merge_bands(%{days: days} = acc, %{days: more} = kept) do
    merged_days =
      Map.merge(days, more, fn _day, a, b ->
        %{
          securities: add_terms(a.securities, b.securities),
          cash: Decimal.add(a.cash, b.cash),
          flows: add_terms(a.flows, b.flows),
          round_trips: add_terms(a.round_trips, b.round_trips),
          basis: add_terms(a.basis, b.basis)
        }
      end)

    %{acc | days: merged_days, cash_start: Decimal.add(acc.cash_start, kept.cash_start)}
  end

  defp merge_bands(acc, _kept), do: acc

  defp add_terms(a, b), do: Map.merge(a, b, fn _id, x, y -> Decimal.add(x, y) end)

  # Amounts add up; a position is held at an end when any portfolio holds it;
  # a day is unvalued when any portfolio counted it zero, and a missing price
  # names the day before a missing rate does (without a price, no rate helps);
  # a day is valued when any portfolio valued it.
  defp merge_position(a, b) do
    Map.merge(a, b, fn
      held, x, y when held in [:held_at_start, :held_at_end] ->
        x or y

      :unvalued, x, y ->
        Map.merge(x, y, fn _day, r, s -> if :no_price in [r, s], do: :no_price, else: r end)

      :valued, x, y ->
        Map.merge(x, y)

      _amount, x, y ->
        Decimal.add(x, y)
    end)
  end

  # -- periods ----------------------------------------------------------------

  defp period_start("max", _today), do: ~D[0001-01-01]
  defp period_start("ytd", today), do: Date.new!(today.year, 1, 1)
  defp period_start("1y", today), do: years_ago(today, 1)
  defp period_start("3y", today), do: years_ago(today, 3)
  defp period_start("5y", today), do: years_ago(today, 5)
  defp period_start({:year, year}, _today), do: Date.new!(year, 1, 1)
  defp period_start({:range, from, _to}, _today), do: from

  # Where the chained period ends: today, except for the bounded periods
  # (#563), which clamp to today so a current year or an open-ended range
  # never claims days that have not happened yet.
  defp period_end({:year, year}, today), do: clamp_end(Date.new!(year, 12, 31), today)
  defp period_end({:range, _from, to}, today), do: clamp_end(to, today)
  defp period_end(_period, today), do: today

  defp clamp_end(date, today) do
    if Date.compare(date, today) == :gt, do: today, else: date
  end

  defp years_ago(%Date{} = date, years) do
    case Date.new(date.year - years, date.month, date.day) do
      {:ok, shifted} -> shifted
      # Feb 29 in a non-leap target year.
      {:error, _} -> Date.new!(date.year - years, date.month, date.day - 1)
    end
  end

  defp clamp_start(start, first_date) do
    if Date.compare(start, first_date) == :lt, do: first_date, else: start
  end

  defp sorted_transactions(portfolio_id) do
    portfolio_id
    |> Ledger.list_transactions_for_portfolio()
    |> Projection.replay_sort()
  end

  defp base_currency(portfolio_id) do
    case Portfolios.get_portfolio(portfolio_id) do
      %{base_currency_code: code} -> code
      _ -> nil
    end
  end
end
