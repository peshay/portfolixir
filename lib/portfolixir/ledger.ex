defmodule Portfolixir.Ledger do
  @moduledoc """
  Transaction ledger.

  Tracks the full set of Portfolio-Performance transaction kinds (see
  `Portfolixir.Ledger.Transaction.kinds/0`): manual `buy`/`sell` trades
  plus the cash-, dividend-, fee-, tax- and transfer-flavoured events
  required to ingest external exports.

  Held quantities — `positions_for_portfolio/1` and the holdings views —
  move with trades, deliveries and security transfers (the projection's
  quantity legs, ADR-0011), and scale with `split` events (ADR-0028). The
  moving-average cost basis follows the shares through the same kinds
  (`cost_lots/1`): only priced acquisitions add cost, removals take it out
  at the running average, a transfer carries it into the counter depot, and
  a split scales quantity while leaving total cost invariant. The FIFO trade
  matcher still considers only the priced `buy`/`sell` kinds for matching;
  a split scales its open lots.
  """

  import Ecto.Query

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.DeltaCursor
  alias Portfolixir.Fx
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.PnlDecomposition
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.StatedCash
  alias Portfolixir.Ledger.TradeMatcher
  alias Portfolixir.Ledger.TradeReturn
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Repo

  @zero Decimal.new("0")
  @one Decimal.new("1")
  @no_price_point %{price: nil, price_source: nil, price_date: nil}
  @hub "EUR"

  # A trade booked to a depot takes that depot's portfolio and cash account,
  # recorded or moved there: the two refusals `create_transaction/3` and
  # `update_transaction/3` share.
  @other_portfolio_depot "must belong to the selected portfolio"
  @other_depot_account "must match the selected depot"
  # The foreign key's own message, as an update to such a depot answers it.
  @unknown_depot "does not exist"

  def list_transactions(opts \\ []) when is_list(opts) do
    opts[:delta]
    |> delta_or_ordered_transactions()
    |> filter_transactions(opts)
    |> preload([:security, :cash_account, :securities_account])
    |> Repo.all()
  end

  defp filter_transactions(query, opts) do
    query
    |> filter_transaction_eq(:portfolio_id, opts[:portfolio_id])
    |> filter_transaction_eq(:security_id, opts[:security_id])
    |> filter_transaction_eq(:securities_account_id, opts[:securities_account_id])
    |> filter_transaction_kinds(opts[:kinds])
    |> filter_transaction_from(opts[:from])
    |> filter_transaction_to(opts[:to])
    |> filter_transaction_updated_since(opts[:updated_since])
    |> filter_transaction_limit(opts[:limit])
  end

  # Delta reads (FR-38, #666): rows created or updated strictly after the
  # naive-UTC cut. updated_at >= inserted_at always, so this covers creates.
  defp filter_transaction_updated_since(query, nil), do: query

  defp filter_transaction_updated_since(query, %NaiveDateTime{} = cut),
    do: where(query, [t], t.updated_at > ^cut)

  # A paged delta read (K17): oldest change first, after the cursor, so a
  # capped page continues where the last one ended.
  defp delta_or_ordered_transactions(nil), do: ordered_transactions()

  defp delta_or_ordered_transactions(cursor),
    do: DeltaCursor.page(Transaction, dynamic([t], t.updated_at), cursor)

  defp filter_transaction_limit(query, nil), do: query

  defp filter_transaction_limit(query, n) when is_integer(n) and n > 0,
    do: limit(query, ^n)

  defp filter_transaction_eq(query, _field, nil), do: query

  defp filter_transaction_eq(query, :portfolio_id, id),
    do: where(query, [t], t.portfolio_id == ^id)

  defp filter_transaction_eq(query, :security_id, id),
    do: where(query, [t], t.security_id == ^id)

  defp filter_transaction_eq(query, :securities_account_id, id),
    do: where(query, [t], t.securities_account_id == ^id)

  defp filter_transaction_kinds(query, nil), do: query

  defp filter_transaction_kinds(query, kinds) when is_list(kinds),
    do: where(query, [t], t.type in ^kinds)

  defp filter_transaction_from(query, nil), do: query
  defp filter_transaction_from(query, %Date{} = from), do: where(query, [t], t.date >= ^from)

  defp filter_transaction_to(query, nil), do: query
  defp filter_transaction_to(query, %Date{} = to), do: where(query, [t], t.date <= ^to)

  def list_transactions_for_portfolio(portfolio_id) when is_integer(portfolio_id) do
    Repo.all(
      from(transaction in ordered_transactions(),
        where: transaction.portfolio_id == ^portfolio_id,
        preload: [:security, :cash_account, :securities_account]
      )
    )
  end

  def list_transactions_for_security(security_id) when is_integer(security_id) do
    Repo.all(
      from(transaction in Transaction,
        where: transaction.security_id == ^security_id,
        order_by: [asc: transaction.date, asc: transaction.id],
        preload: [
          :portfolio,
          :securities_account,
          :cash_account,
          :counter_securities_account,
          :security
        ]
      )
    )
  end

  @doc """
  Returns the current cash balance of each cash account, keyed by
  `cash_account_id`, derived on read from the stored transactions (balances are
  not persisted; see ADR-0004).

  Amounts are stored as positive magnitudes and the transaction `type` implies
  the direction of the cash flow; the per-kind semantics live in
  `Portfolixir.Ledger.Projection` (ADR-0011). Each balance is in its own
  account's currency; no FX conversion is applied here. Pass `:portfolio_id` to
  scope the calculation to one portfolio. Accounts with no cash-affecting
  transaction are omitted and should be treated as a zero balance by callers.

  A `balance_adjustment` (see ADR-0009) is an absolute-balance snapshot, not a
  delta: it anchors the account to a stated balance as of its date, and only
  bookings dated strictly after it adjust the result. This lets an external
  account be kept current by stating its balance now and then, without mirroring
  every booking. An anchored account always appears in the result (even with no
  later bookings).

  A booking counts from its date (ADR-0004, amendment of 2026-12-03): the
  balance folds the bookings dated up to today, or up to `:as_of` (a
  `%Date{}`) when passed (`counts_as_of/2`).
  """
  def cash_balances(opts \\ []) when is_list(opts) do
    Transaction
    |> scope_portfolio(opts[:portfolio_id])
    |> counts_as_of(opts[:as_of])
    |> Repo.all()
    |> Projection.cash_balances()
  end

  defp scope_portfolio(query, nil), do: query

  defp scope_portfolio(query, portfolio_id) when is_integer(portfolio_id),
    do: where(query, [t], t.portfolio_id == ^portfolio_id)

  @doc """
  The as-of date per cash account: the date of the newest booking whose cash
  legs touch the account (#670). Reuses the same projection effects as
  `cash_balances/1`, so the date always describes the booking set the balance
  was derived from: the bookings dated up to today, or `:as_of`
  (`counts_as_of/2`). Accounts with no cash-affecting booking are absent.
  """
  def cash_activity_dates(opts \\ []) when is_list(opts) do
    Transaction
    |> scope_portfolio(opts[:portfolio_id])
    |> counts_as_of(opts[:as_of])
    |> Repo.all()
    |> Enum.reduce(%{}, fn transaction, dates ->
      Enum.reduce(Projection.effects(transaction).cash, dates, fn
        {nil, _leg}, acc ->
          acc

        {account_id, _leg}, acc ->
          Map.update(acc, account_id, transaction.date, &later_date(&1, transaction.date))
      end)
    end)
  end

  defp later_date(a, b), do: if(Date.compare(a, b) == :lt, do: b, else: a)

  @doc """
  How `cash_balances/1`'s balance of one cash account moves when `rows`
  (bookings not stored, e.g. an import's dry run) join the account's stored
  bookings: the balance folded over both less the balance folded over the
  stored ones alone, both cut at today, or at `:as_of` (`counts_as_of/2`).
  It is `Projection.cash_balances/1` twice, never a second arithmetic, so a
  set balance (ADR-0009) absorbs a row dated on or before it, and a row
  dated after the cut moves nothing yet. An account id that is no stored
  account (a dry run's placeholder) has no stored bookings.

  Returns `%{moves: Decimal.t(), anchored_on: Date.t() | nil}`: `anchored_on`
  is the date of the account's latest set balance counted, nil without one
  (Sprint 35's closing act, the import preview's account line).
  """
  @spec cash_balance_move(term(), [map()], keyword()) :: %{
          moves: Decimal.t(),
          anchored_on: Date.t() | nil
        }
  def cash_balance_move(cash_account_id, rows, opts \\ []) when is_list(rows) do
    stored = stored_cash_rows(cash_account_id, opts[:as_of])
    counted = counts_as_of(rows, opts[:as_of])
    before = Map.get(Projection.cash_balances(stored), cash_account_id, Decimal.new(0))
    after_rows = Map.get(Projection.cash_balances(stored ++ counted), cash_account_id, before)

    anchored_on =
      stored
      |> Enum.filter(fn transaction ->
        Enum.any?(
          Projection.effects(transaction).cash,
          &match?({^cash_account_id, {:set, _}}, &1)
        )
      end)
      |> Enum.map(& &1.date)
      |> Enum.max(Date, fn -> nil end)

    %{moves: Decimal.sub(after_rows, before), anchored_on: anchored_on}
  end

  defp stored_cash_rows(cash_account_id, as_of)
       when is_integer(cash_account_id) and cash_account_id > 0 do
    Transaction
    |> where(
      [t],
      t.cash_account_id == ^cash_account_id or t.counter_cash_account_id == ^cash_account_id
    )
    |> counts_as_of(as_of)
    |> Repo.all()
  end

  defp stored_cash_rows(_placeholder, _as_of), do: []

  @doc """
  Lists FIFO-matched trades for a security: closed round-trips, open
  remaining lots (with unrealised P&L vs. the price the holdings read),
  and any orphan sells.

  Each closed round-trip carries its consumed `lots` and its
  `annualized_return` with `annualized_return_reason`
  (`Ledger.TradeReturn`, #984): nil with no cost basis, under 365 days of
  holding or when no rate solves the trade's flows. A closed trade whose
  basis is zero, and an open lot whose cost is zero, carry a `nil`
  percentage (#1142, `realized_pnl_pct_basis/0`,
  `unrealized_pnl_pct_basis/0`).

  Fees and taxes enter every lot and closed trade in the trade's price
  currency: a cross-currency trade booked in the security's currency has
  them converted from its cash account's currency at its own stored
  `settlement_fx_rate` (`trade_fees_basis/0`; the ADR-0015 amendment of
  2026-10-07, #1108).

  Open lots carry their basis in the security's own currency
  (`buy_price_native`, derived from the ADR-0015 settlement legs for
  cross-currency bookings) and the ADR-0033 price/currency decomposition
  against the EUR hub; a lot whose native leg is not derivable is reported
  honestly unavailable (`decomposed: false`, `undecomposed_reason`), never
  compared blindly across currencies.

  Open lots are priced by the rule the holdings and the valuation's total
  use (`Valuation.price_points/2`, ADR-0010's amendments of 2026-06-10 and
  2026-12-03; #1369): the price on today (`Portfolixir.Ledger.PriceOnDay`)
  in the split-adjusted display basis (ADR-0028 §2), in the security's own
  currency, else none. Each lot names it in
  `price_source` (`:quote | :trade | nil`) and `price_date`, so a lot and
  the holding it is part of are priced by one function.

  Pass `:latest_price` (Decimal) to inject the comparison price for
  tests (read as a quote). Pass `:fx_rates`
  (`%{currency => Decimal}`, EUR per 1 unit) to inject the current hub rate
  for tests; otherwise it resolves from the stored rates.

  The matcher reads the bookings dated up to today, or `:as_of`
  (`counts_as_of/2`; ADR-0004, amendment of 2026-12-03): a buy dated ahead
  opens its lot on its day.
  """
  def list_trades_for_security(security_id, opts \\ []) when is_integer(security_id) do
    point = security_price_point(security_id, opts)
    fx_rates = Keyword.get(opts, :fx_rates, %{})
    security = Repo.get(Security, security_id)
    security_currency = security && security.currency_code

    transactions =
      security_id
      |> list_transactions_for_security()
      |> counts_as_of(Keyword.get(opts, :as_of))
      |> Enum.map(&transaction_for_matcher(&1, security_currency))

    result = TradeMatcher.match(transactions)

    %{
      result
      | open_lots:
          Enum.map(
            result.open_lots,
            &(&1
              |> decorate_open_lot(point.price, security_currency, fx_rates)
              |> put_price_source(point))
          ),
        # #984 (Sprint 17 T1): every closed round-trip carries its annualized
        # return, or nil with the reason, so both reads that serve closed
        # trades (this one and `RealizedGains.report/1`) serve one figure.
        closed_trades: Enum.map(result.closed_trades, &Map.merge(&1, TradeReturn.annualized(&1)))
    }
  end

  @doc """
  The FIFO matcher over `transactions` — `%Transaction{}` rows of one
  security with their `cash_account` preloaded — fed exactly as
  `list_trades_for_security/2` feeds it, with nothing decorated: for a
  reader that holds the rows a write would leave behind rather than the
  stored ones (the security merge preview, which states the realized gains
  before and after it pools two queues; security review 2026-10-12, K11).
  `security_currency` is the currency of the security the rows are read as.
  """
  @spec match_trades([%Transaction{}], String.t() | nil) :: %{
          open_lots: list(map()),
          closed_trades: list(map()),
          orphan_sells: list(map())
        }
  def match_trades(transactions, security_currency) when is_list(transactions) do
    transactions
    |> Enum.map(&transaction_for_matcher(&1, security_currency))
    |> TradeMatcher.match()
  end

  @doc """
  The FIFO matcher's closed round-trips of every security with a sell
  booked, as `[{%Security{}, closed_trades}]`: the securities in the order
  `RealizedGains.report/1` reads them (by their newest sell, newest first),
  each security's trades in the matcher's order.

  For a reader that shows a few closed trades and needs the others only to
  know which are the newest and which a missing rate excludes (the Overview
  card, #1030). It feeds the matcher the same input as
  `list_trades_for_security/2`, read in three queries whatever the number
  of securities, and leaves out everything that read adds: no latest close,
  no open-lot decoration, no orphan sells and no `annualized_return` — the
  caller annualizes the trades it shows through the same
  `TradeReturn.annualized/2`. Both read the bookings dated up to today
  (`counts_as_of/2`).
  """
  @spec closed_trades_of_sold_securities() :: [{Security.t(), [map()]}]
  def closed_trades_of_sold_securities do
    sold_ids =
      from(transaction in ordered_transactions(),
        where: transaction.type == "sell" and not is_nil(transaction.security_id),
        select: transaction.security_id
      )
      |> counts_as_of()
      |> Repo.all()
      |> Enum.uniq()

    securities =
      from(security in Security, where: security.id in ^sold_ids)
      |> Repo.all()
      |> Map.new(&{&1.id, &1})

    # The one association `transaction_for_matcher/2` reads (the settlement
    # leg's currency), as `list_transactions_for_security/1` preloads it.
    transactions =
      from(transaction in Transaction,
        where: transaction.security_id in ^sold_ids,
        order_by: [asc: transaction.date, asc: transaction.id],
        preload: [:cash_account]
      )
      |> counts_as_of()
      |> Repo.all()
      |> Enum.group_by(& &1.security_id)

    for id <- sold_ids, %Security{} = security <- [Map.get(securities, id)] do
      matched =
        transactions
        |> Map.get(id, [])
        |> Enum.map(&transaction_for_matcher(&1, security.currency_code))
        |> TradeMatcher.match()

      {security, matched.closed_trades}
    end
  end

  @doc """
  Returns the current holdings of a whole portfolio, one row per
  (depot, security), enriched with a moving-average cost basis and the
  unrealised P&L against each security's latest known quote close.

  Quantities are the canonical position quantities (`Ledger.Positions`,
  ADR-0011): they move with trades, deliveries and security transfers, so a
  position that left the depot without a sell (e.g. a takeover booked as an
  outbound delivery) does not linger as a phantom holding. The cost basis
  follows the shares through the same kinds (see `cost_lots/1`): buys and
  priced inbound deliveries add cost, sells and outbound deliveries remove
  it at the running average, a security transfer carries it into the counter
  depot, and unpriced deliveries move quantity at zero cost. Fees and taxes
  are not folded into the basis. A holding whose security has no quote is
  returned with `nil` price, market value and P&L, so a missing price never
  distorts the rest of the list. A holding whose cost basis is zero (shares
  delivered in at no cost) keeps its P&L and has a `nil` percentage (#1142,
  `unrealized_pnl_pct_basis/0`).

  Currency basis (ADR-0033): `cost_basis`, `avg_cost`, `latest_price`,
  `market_value` and the unrealized P&L are in the security's **own**
  currency — enforced by the cost pair the fold carries, no longer assumed.
  Each row additionally carries the base-currency decomposition: `base_cost`
  (the settlement-leg amount actually paid, with its `base_currency`),
  `price_return_abs/pct`, `currency_return_abs/pct` and
  `total_return_base_abs/pct`, which satisfy `total = price + currency`
  Decimal-exactly (`Portfolixir.Ledger.PnlDecomposition`). A row whose
  decomposition is not derivable (no native leg, settlement leg outside the
  portfolio base currency, or no current rate) is reported honestly
  unavailable via `decomposed: false` and `undecomposed_reason` — never a
  guessed number; when the native leg itself is missing,
  `cost_basis`/`avg_cost`/unrealized P&L are nil too.

  Each row is priced by the rule the valuation's total uses
  (`Valuation.price_points/2`, ADR-0010's amendments of 2026-06-10 and
  2026-12-03): the price on today (`Portfolixir.Ledger.PriceOnDay`), the
  newest close or priced booking of any portfolio in the split-adjusted
  display basis (ADR-0028 §2), else none. The row names
  it in `price_source` (`:quote | :trade | nil`) and `price_date` (#1316,
  #1332); the per-category result (`Portfolixir.Portfolios.CategoryResult`)
  rolls these rows up as they are (#1368). Pass `:prices`
  (`%{security_id => Decimal}`) to inject comparison prices for tests (read
  as quotes). Pass `:fx_rates`
  (`%{currency => Decimal}`, base units per 1 security-currency unit) to
  inject the current hub rate for tests; otherwise rates resolve from the
  stored EUR-hub rates exactly like the valuation.

  The holdings, their cost lots and their prices fold the bookings dated up
  to today, or `:as_of` (`counts_as_of/2`; ADR-0004, amendment of
  2026-12-03): a buy dated ahead is held, and costs, from its day.
  """
  def holdings_for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    prices = Keyword.get(opts, :prices, %{})
    fx_rates = Keyword.get(opts, :fx_rates, %{})
    base_currency = portfolio_base_currency(portfolio_id)

    transactions =
      portfolio_id
      |> portfolio_transactions_with_security()
      |> counts_as_of(Keyword.get(opts, :as_of))

    lots = cost_lots(transactions)
    securities = securities_by_id(transactions)
    positions = Positions.calculate(transactions)

    # #1316, #1332 (ADR-0010; plan D-6): every row is priced by the rule the
    # valuation's total uses — the price on today — so a row and the total
    # it adds into cannot disagree.
    points =
      positions
      |> Enum.map(fn {{_account_id, security_id}, _quantity} -> security_id end)
      |> Valuation.price_points(prices: prices)

    positions
    |> Enum.map(fn {{account_id, security_id} = key, quantity} ->
      build_holding_row(
        account_id,
        security_id,
        Map.get(securities, security_id),
        quantity,
        lot_for(lots, key),
        Map.get(points, security_id, @no_price_point),
        base_currency,
        fx_rates
      )
    end)
    |> Enum.sort_by(&{&1.security_id, &1.securities_account_id})
  end

  defp portfolio_base_currency(portfolio_id) do
    case Repo.get(Portfolio, portfolio_id) do
      %Portfolio{base_currency_code: code} -> code
      _missing -> nil
    end
  end

  # All transactions of one portfolio in chronological order, with the
  # security preloaded so each holding can carry its name and currency, and
  # the cash account so the fold can name the settlement-leg currency of an
  # ADR-0015 booking. Ordering ascending is required for the moving-average
  # fold to be correct.
  defp portfolio_transactions_with_security(portfolio_id) do
    Repo.all(
      from(transaction in Transaction,
        where: transaction.portfolio_id == ^portfolio_id,
        order_by: [asc: transaction.date, asc: transaction.id],
        preload: [:security, :cash_account]
      )
    )
  end

  defp securities_by_id(transactions) do
    for %{security: %Security{} = security} <- transactions,
        into: %{},
        do: {security.id, security}
  end

  defp build_holding_row(
         account_id,
         security_id,
         security,
         quantity,
         lot,
         point,
         base_currency,
         fx_rates
       ) do
    security_currency = security && security.currency_code
    cost_basis = if lot.cost_known, do: lot.cost, else: nil

    base =
      %{
        securities_account_id: account_id,
        security_id: security_id,
        security_name: security && security.name,
        # Stable external identifiers so API/MCP consumers can reconcile against
        # broker data without joining the securities list (FR-30).
        isin: security && security.isin,
        wkn: security && security.wkn,
        currency_code: security_currency,
        quantity: quantity,
        avg_cost: cost_basis && average_unit_cost(quantity, cost_basis),
        cost_basis: cost_basis
      }
      |> Map.merge(base_cost_fields(lot, base_currency))

    base
    |> put_holding_valuation(point.price)
    |> put_price_source(point)
    |> put_decomposition(:market_value, lot, security_currency, base_currency, fx_rates)
  end

  # The settlement-leg cost and the single currency it is denominated in. A
  # zero-cost lot constrains no currency, so it reports the row's base
  # currency; a mixed or unknown settlement leg reports nil (honesty over
  # availability, ADR-0033 requirement 4).
  defp base_cost_fields(%{base: %{known: false}}, _base_currency),
    do: %{base_cost: nil, base_currency: nil}

  defp base_cost_fields(%{base: base}, base_currency),
    do: %{base_cost: base.amount, base_currency: base.currency || base_currency}

  # The ADR-0033 decomposition of one holding row, over the lot's cost pair
  # and the current hub rate (the same rate source the valuation uses; rates
  # are looked up at decoration time only — the fold stays pure).
  defp put_decomposition(row, value_key, lot, security_currency, base_currency, fx_rates) do
    market_value = Map.get(row, value_key)

    decomposition =
      cond do
        not lot.cost_known ->
          PnlDecomposition.unavailable(:missing_native_cost)

        is_nil(market_value) ->
          PnlDecomposition.unavailable(:no_price)

        not base_leg_in_base_currency?(lot, base_currency) ->
          PnlDecomposition.unavailable(:missing_base_cost)

        true ->
          case base_rate(security_currency, base_currency, fx_rates) do
            {:ok, rate} ->
              PnlDecomposition.decompose(market_value, lot.cost, lot.base.amount, rate)

            {:error, :no_rate} ->
              PnlDecomposition.unavailable(:missing_fx)
          end
      end

    Map.merge(row, decomposition)
  end

  defp base_leg_in_base_currency?(%{base: base}, base_currency) do
    base.known and not is_nil(base_currency) and
      (base.currency == nil or base.currency == base_currency)
  end

  # The rate converting one security-currency unit into the base currency:
  # identity for same-currency rows (exactly 1, no lookup), a rate handed in
  # (a sale's own, or a test's), or the stored EUR-hub triangulation
  # (ADR-0007), the latest one or, for a figure of `date`, the one on or
  # before it.
  defp base_rate(security_currency, base_currency, fx_rates, date \\ nil)
  defp base_rate(nil, _base_currency, _fx_rates, _date), do: {:error, :no_rate}
  defp base_rate(currency, currency, _fx_rates, _date), do: {:ok, @one}

  defp base_rate(security_currency, base_currency, fx_rates, date) do
    case Map.get(fx_rates, security_currency) do
      %Decimal{} = rate -> {:ok, rate}
      _none -> Fx.rate(security_currency, base_currency, date)
    end
  end

  # The displayed per-unit cost is derived from the folded total, never the
  # other way round; a non-positive quantity carries a zero basis by the
  # `cost_lots/1` invariant, so its average is zero too.
  defp average_unit_cost(quantity, cost_basis) do
    if Decimal.compare(quantity, @zero) == :gt do
      Decimal.div(cost_basis, quantity)
    else
      @zero
    end
  end

  defp put_holding_valuation(row, nil) do
    Map.merge(row, %{
      latest_price: nil,
      market_value: nil,
      unrealized_pnl_abs: nil,
      unrealized_pnl_pct: nil
    })
  end

  # A row without a derivable security-currency cost basis (ADR-0033
  # requirement 4) keeps its price-derived market value but reports no P&L —
  # a blind cross-currency comparison is never resurrected.
  defp put_holding_valuation(%{cost_basis: nil} = row, %Decimal{} = latest_price) do
    Map.merge(row, %{
      latest_price: latest_price,
      market_value: Decimal.mult(row.quantity, latest_price),
      unrealized_pnl_abs: nil,
      unrealized_pnl_pct: nil
    })
  end

  defp put_holding_valuation(row, %Decimal{} = latest_price) do
    market_value = Decimal.mult(row.quantity, latest_price)
    abs_pnl = Decimal.sub(market_value, row.cost_basis)

    Map.merge(row, %{
      latest_price: latest_price,
      market_value: market_value,
      unrealized_pnl_abs: abs_pnl,
      unrealized_pnl_pct: return_on(abs_pnl, row.cost_basis)
    })
  end

  # Where a row's price comes from (`Valuation.price_points/2`): named only
  # when the row carries a price, so a source never stands beside a dash.
  defp put_price_source(row, %{price: %Decimal{}} = point),
    do: Map.merge(row, %{price_source: point.price_source, price_date: point.price_date})

  defp put_price_source(row, _no_price),
    do: Map.merge(row, %{price_source: nil, price_date: nil})

  # The `:latest_price` test injection of `holdings_for_security/2`: an
  # injected price stands for a quote, as `Valuation`'s `:prices` does.
  defp injected_price_point(%Decimal{} = price),
    do: %{price: price, price_source: :quote, price_date: nil}

  defp injected_price_point(_none), do: @no_price_point

  # The one price a security's holdings, open lots and sell preview read
  # (#1369): `Valuation.price_points/2`'s point, or the `:latest_price`
  # test injection, read as a quote.
  defp security_price_point(security_id, opts) do
    case Keyword.fetch(opts, :latest_price) do
      {:ok, price} -> injected_price_point(price)
      :error -> Map.fetch!(Valuation.price_points([security_id]), security_id)
    end
  end

  @doc """
  Returns the current holdings of a single security, split by
  (portfolio, depot).

  Quantities are the canonical position quantities (`Ledger.Positions`,
  ADR-0011), so trades, deliveries and security transfers all move them.
  The moving-average cost basis follows the shares through the same kinds
  (see `cost_lots/1`), per depot.

  Rows carry the same security-currency basis and ADR-0033 base-currency
  decomposition as `holdings_for_portfolio/2` (each row against its own
  portfolio's base currency), so the two surfaces cannot disagree.

  Rows are priced as `holdings_for_portfolio/2`'s are, by
  `Valuation.price_points/2` (the latest quote, else the last own trade
  price, ADR-0010), each naming its `price_source` and `price_date`. Pass
  `:latest_price` to inject the comparison price for tests (read as a
  quote). Pass `:fx_rates` to inject current hub rates for tests (see
  `holdings_for_portfolio/2`). Like it, the rows fold the bookings dated up
  to today, or `:as_of` (`counts_as_of/2`).
  """
  def holdings_for_security(security_id, opts \\ []) when is_integer(security_id) do
    point = security_price_point(security_id, opts)
    fx_rates = Keyword.get(opts, :fx_rates, %{})
    security = Repo.get(Security, security_id)
    security_currency = security && security.currency_code

    transactions =
      security_id
      |> list_transactions_for_security()
      |> counts_as_of(Keyword.get(opts, :as_of))

    lots = cost_lots(transactions)
    depots = depots_by_id(transactions)

    transactions
    |> Positions.calculate()
    |> Enum.map(fn {{account_id, _security_id} = key, quantity} ->
      %{portfolio: portfolio, depot: depot} = Map.fetch!(depots, account_id)
      lot = lot_for(lots, key)
      cost_basis = if lot.cost_known, do: lot.cost, else: nil
      base_currency = portfolio.base_currency_code

      %{
        portfolio: portfolio,
        depot: depot,
        quantity: quantity,
        avg_cost: cost_basis && average_unit_cost(quantity, cost_basis),
        cost_basis: cost_basis
      }
      |> Map.merge(base_cost_fields(lot, base_currency))
      |> decorate_holding(point.price)
      |> put_price_source(point)
      |> put_decomposition(:current_value, lot, security_currency, base_currency, fx_rates)
    end)
    |> Enum.sort_by(& &1.portfolio.name)
  end

  @doc """
  A security's holdings and their total, the one answer every surface that
  prints the security's total reads (S40 S3, #1528, R-024; board 02 A): the
  security page's Overview and „Bestände“ tabs and the merge dialog.

  Returns `%{rows: rows, total: total}`. `rows` are `holdings_for_security/2`'s
  rows for the same `opts`. `total` sums them, each figure over the rows that
  carry it, and names the rows it leaves out:

    * `quantity` — every row's quantity; `nil` when there is no row;
    * `value` — the rows with a price (`current_value`); `nil` when none
      has one;
    * `cost` — the rows with a security-currency cost basis; `nil` when
      none has one;
    * `unrealized_pnl_abs` — the rows that carry a result, a price and a
      cost; `nil` when none does;
    * `unrealized_pnl_pct` — that result over the cost of the same rows;
      `nil` without a result or when that cost is zero (shares delivered in
      at no cost have no return);
    * `positions` — the number of rows;
    * `left_out` — for `:value`, `:cost` and `:unrealized_pnl`, the rows
      that figure does not count, each the row as `rows` carries it, in the
      order of their portfolio's and their depot's names.

  A partial total is a figure with its gap named, never a silently smaller
  number: a surface that prints it names the `left_out` rows beside it.
  """
  def security_holdings(security_id, opts \\ []) when is_integer(security_id) do
    rows = holdings_for_security(security_id, opts)
    %{rows: rows, total: holdings_total(rows)}
  end

  defp holdings_total(rows) do
    with_result = Enum.reject(rows, &is_nil(&1.unrealized_pnl_abs))
    result = sum_present(with_result, :unrealized_pnl_abs)

    %{
      quantity: if(rows != [], do: sum_present(rows, :quantity)),
      value: sum_present(rows, :current_value),
      cost: sum_present(rows, :cost_basis),
      unrealized_pnl_abs: result,
      unrealized_pnl_pct: result && return_on(result, sum_present(with_result, :cost_basis)),
      positions: length(rows),
      left_out: %{
        value: left_out(rows, :current_value),
        cost: left_out(rows, :cost_basis),
        unrealized_pnl: left_out(rows, :unrealized_pnl_abs)
      }
    }
  end

  # The sum of the rows' `key` over those that carry it; nil when none does.
  defp sum_present(rows, key) do
    case rows |> Enum.map(&Map.get(&1, key)) |> Enum.reject(&is_nil/1) do
      [] -> nil
      figures -> Enum.reduce(figures, &Decimal.add(&2, &1))
    end
  end

  defp left_out(rows, key) do
    rows
    |> Enum.filter(&is_nil(Map.get(&1, key)))
    |> Enum.sort_by(&{&1.portfolio.name, &1.depot && &1.depot.name})
  end

  @doc """
  The moving-average figures of every `{securities_account, security}`
  position over `transactions`: the cost fold of `holdings_for_portfolio/2`
  (`cost_lots/1`), read per position, with the result its sales realized.

    * `quantity` — the canonical position quantity (`Ledger.Positions`);
    * `cost_basis` — the lot's cost in the security's own currency, `nil`
      when a contributing acquisition had no derivable security-currency leg;
    * `avg_cost` — `cost_basis / quantity`, as the holdings read states it
      (zero for a non-positive quantity), `nil` with the cost basis;
    * `realized_result` — the sum, over the position's sales, of the sale's
      quantity times its price in the security's currency less the cost the
      sale removed at the running average. Fees and taxes are not in it, as
      they are not in the cost basis. `nil` when a sale's security-currency
      price or the cost it removed is not derivable, and so for a sale of
      more shares than the lot held: the shares beyond it have no cost, so
      their proceeds are no result. Nor has a sale out of a lot a transfer
      brought such shares to, until that lot is closed: the sending depot
      did not hold them, so the transfer carried no cost for them.

  A position's figures depend on its own bookings, its portfolio's split
  rows of the security and, for every `security_transfer` into it, the
  sending depot's bookings of the security before the transfer: a transfer
  carries the cost the shares had in the sending depot, so a fold that
  lacks the sender's buys moves them at zero cost (R-005, #1511). A caller
  therefore passes every booking of the security in the portfolio, every
  depot, and the splits, each with its `:security` and `:cash_account`
  preloaded, as the holdings' own read loads them; it does not cut at a
  day, so a caller that compares with the holdings read cuts first
  (`counts_as_of/2`). `position_figures/3` reads that row set itself, and
  the depot merge states its before- and after-figures through it
  (ADR-0050 §7, §16 invariant 12).
  """
  @spec position_costs([%Transaction{}]) :: %{{term(), term()} => map()}
  def position_costs(transactions) when is_list(transactions) do
    ordered = Projection.replay_sort(transactions)
    accounts = Projection.account_portfolios(ordered)
    positions = Positions.calculate(ordered)

    {lots, realized} =
      Enum.reduce(ordered, {%{}, %{}}, fn tx, {lots, realized} ->
        {apply_cost_effect(tx, lots, accounts), realize(tx, lots, realized)}
      end)

    (Map.keys(lots) ++ Map.keys(realized))
    |> Enum.uniq()
    |> Map.new(fn key ->
      lot = lot_for(lots, key)
      quantity = Map.get(positions, key, @zero)
      cost_basis = if lot.cost_known, do: lot.cost, else: nil

      {key,
       %{
         quantity: quantity,
         cost_basis: cost_basis,
         avg_cost: cost_basis && average_unit_cost(quantity, cost_basis),
         realized_result:
           case Map.get(realized, key, @zero) do
             :unknown -> nil
             result -> result
           end
       }}
    end)
  end

  @doc """
  The dated series of a security's average cost: after each day with a
  booking of the security, the average cost of what is held of it across
  every depot of every portfolio (R-009, #1515).

  The figures are those of the moving-average fold the holdings read
  states (`cost_lots/1`, ADR-0028 §3): buys and priced inbound deliveries
  add their cost, sales and outbound deliveries remove it at the running
  average, a `security_transfer` carries it to the receiving depot and a
  split scales its own portfolio's lots. The fold reads the rows
  `holdings_for_security/2` reads, every booking of the security cut at
  today (`counts_as_of/2`), so the last point is the average of the
  holdings read's rows: their summed cost over their summed quantity. One
  depot's point is its row's `avg_cost`.

  Each point is `%{date:, quantity:, cost_basis:, avg_cost:}`, in the
  security's own currency and on the day's own (as-traded) split basis:

    * `quantity` — the summed quantity of the lots held above zero (an
      over-sold lot carries no cost, so it holds nothing here);
    * `cost_basis` — their summed cost, `nil` when a held lot's cost has no
      derivable security-currency leg (ADR-0033), never a guess;
    * `avg_cost` — `cost_basis / quantity`, `nil` when nothing is held or
      the cost is not derivable.

  Pass `:as_of` to cut at another day.
  """
  @spec average_cost_series(integer(), keyword()) :: [
          %{
            date: Date.t(),
            quantity: Decimal.t(),
            cost_basis: Decimal.t() | nil,
            avg_cost: Decimal.t() | nil
          }
        ]
  def average_cost_series(security_id, opts \\ []) when is_integer(security_id) do
    ordered =
      security_id
      |> list_transactions_for_security()
      |> counts_as_of(Keyword.get(opts, :as_of))
      |> Projection.replay_sort()

    accounts = Projection.account_portfolios(ordered)

    ordered
    |> Enum.reduce({%{}, []}, fn tx, {lots, points} ->
      lots = apply_cost_effect(tx, lots, accounts)
      {lots, put_day_point(points, held_average(tx.date, lots))}
    end)
    |> elem(1)
    |> Enum.reverse()
  end

  # One point per day: a later booking of the same day replaces the day's
  # point, so the point is the day's close of the fold.
  defp put_day_point([%{date: date} | rest], %{date: date} = point), do: [point | rest]
  defp put_day_point(points, point), do: [point | points]

  defp held_average(date, lots) do
    held = lots |> Map.values() |> Enum.filter(&(Decimal.compare(&1.quantity, @zero) == :gt))
    quantity = Enum.reduce(held, @zero, &Decimal.add(&1.quantity, &2))

    cost_basis =
      if Enum.all?(held, & &1.cost_known),
        do: Enum.reduce(held, @zero, &Decimal.add(&1.cost, &2))

    avg_cost =
      if cost_basis && Decimal.compare(quantity, @zero) == :gt,
        do: Decimal.div(cost_basis, quantity)

    %{date: date, quantity: quantity, cost_basis: cost_basis, avg_cost: avg_cost}
  end

  # A sale's realized result under the moving average: its quantity times its
  # security-currency price, less the cost `remove_cost/3` takes out of the
  # lot as it stands before the sale — the same removal the cost fold makes.
  # A sale the lot does not cover has no result: the shares beyond it have no
  # cost to take off (`covered`, which a transfer carries on).
  defp realize(%{type: "sell"} = tx, lots, realized) do
    key = lot_key(tx)
    {_lots, removed} = remove_cost(lots, key, tx.quantity)
    price = native_unit_price(tx, transaction_security_currency(tx))

    result =
      if removed.covered and removed.cost_known and match?(%Decimal{}, price),
        do: tx.quantity |> Decimal.mult(price) |> Decimal.sub(removed.cost),
        else: :unknown

    Map.update(realized, key, result, &add_realized(&1, result))
  end

  defp realize(_tx, _lots, realized), do: realized

  # One unit of the volume scale is no shortage: a split rounds the position
  # once, so the broker's own figure, or two depots' figures over the merged
  # position, can ask for one unit more than the lot holds (ADR-0028 §3;
  # ADR-0050 §7, "expected, not a check failure").
  defp covers?(lot, quantity) do
    quantity
    |> Decimal.sub(lot.quantity)
    |> Decimal.compare(Projection.volume_unit()) != :gt
  end

  defp add_realized(:unknown, _result), do: :unknown
  defp add_realized(_sum, :unknown), do: :unknown
  defp add_realized(sum, result), do: Decimal.add(sum, result)

  @doc """
  The figures of `position_costs/1` for every `{securities_account,
  security}` position of `security_ids` in the portfolio `portfolio_id`,
  over the row set the holdings read folds for them (ADR-0050 §16
  invariant 12, its note of 2026-12-04; R-005, #1511): every booking of
  those securities in the portfolio, in every depot, and the portfolio's
  split rows of them, cut at today (`counts_as_of/2`). A transfer from a
  third depot therefore carries the cost the shares had there, and a
  booking dated ahead is not in the figure. The caller names the
  positions, never the rows.

  A merge preview states a position after a merge that has not happened
  yet. Two options describe that merge, and the fold applies them to the
  rows it read, never to rows a caller chose:

    * `:without` — the ids of the bookings the merge deletes (the collapsed
      key-equal rows);
    * `:repoint` — `{from_depot_id, to_depot_id}`: every depot leg naming
      `from` names `to`. A `security_transfer` whose two legs then name one
      depot is void and left out, as the merge deletes it (ADR-0050 §5).

  `:as_of` sets the day of the cut (default today). The read takes no
  lock: a caller that applies under a digest of these rows locks them
  first, in its own fixed order (the lock-order table,
  `test/support/lock_table.ex`).

  Answers `%{figures: %{{depot_id, security_id} => figures}, rows: rows}`,
  `rows` being the bookings read, before `:without` and `:repoint`, so a
  caller's plan digest covers every row behind the figures (ADR-0050 §10).
  """
  @spec position_figures(integer(), [integer()], keyword()) :: %{
          figures: %{{integer(), integer()} => map()},
          rows: [%Transaction{}]
        }
  def position_figures(portfolio_id, security_ids, opts \\ [])
      when is_integer(portfolio_id) and is_list(security_ids) and is_list(opts) do
    rows = position_figure_rows(portfolio_id, Enum.uniq(security_ids), opts)
    without = MapSet.new(Keyword.get(opts, :without, []))

    figures =
      rows
      |> Enum.reject(&MapSet.member?(without, &1.id))
      |> repoint_depot(Keyword.get(opts, :repoint))
      |> position_costs()

    %{figures: figures, rows: rows}
  end

  defp position_figure_rows(_portfolio_id, [], _opts), do: []

  defp position_figure_rows(portfolio_id, security_ids, opts) do
    from(t in Transaction,
      where: t.portfolio_id == ^portfolio_id and t.security_id in ^security_ids,
      order_by: t.id
    )
    |> counts_as_of(Keyword.get(opts, :as_of))
    |> Repo.all()
    |> Repo.preload([:security, :cash_account])
  end

  defp repoint_depot(rows, nil), do: rows

  defp repoint_depot(rows, {from_id, to_id}) do
    rows
    |> Enum.map(fn row ->
      %{
        row
        | securities_account_id: repoint_leg(row.securities_account_id, from_id, to_id),
          counter_securities_account_id:
            repoint_leg(row.counter_securities_account_id, from_id, to_id)
      }
    end)
    |> Enum.reject(
      &(&1.type == "security_transfer" and
          &1.securities_account_id == &1.counter_securities_account_id)
    )
  end

  defp repoint_leg(from_id, from_id, to_id), do: to_id
  defp repoint_leg(other, _from_id, _to_id), do: other

  # Depot (and owning portfolio) structs per securities-account id, taken from
  # the preloaded transactions. The counter account of a `security_transfer`
  # belongs to the same portfolio (enforced by FK), so the transaction's
  # portfolio serves both legs.
  defp depots_by_id(transactions) do
    Enum.reduce(transactions, %{}, fn tx, acc ->
      acc
      |> put_depot(tx.securities_account, tx.portfolio)
      |> put_depot(tx.counter_securities_account, tx.portfolio)
    end)
  end

  defp put_depot(acc, %SecuritiesAccount{} = depot, portfolio),
    do: Map.put_new(acc, depot.id, %{depot: depot, portfolio: portfolio})

  defp put_depot(acc, _not_loaded_or_nil, _portfolio), do: acc

  # The cash-only kinds that are explicitly cost-neutral: they move no
  # shares, so the moving-average cost fold ignores them by name. Every kind
  # in `Transaction.kinds/0` must be either handled by an `apply_cost_effect`
  # clause or listed here — there is deliberately no catch-all (ADR-0028 §3),
  # enforced by `test/invariants/cost_fold_kind_coverage_test.exs`, so a new
  # kind with cost semantics fails loudly instead of silently folding to
  # a no-op.
  @cost_neutral_kinds [
    "dividend",
    "interest",
    "deposit",
    "removal",
    "fee",
    "tax",
    "tax_refund",
    "cash_transfer",
    "balance_adjustment"
  ]

  # Moving-average cost lots per `{securities_account, security}`, folded in
  # the shared `{date, intra_day_order, id}` replay order (the cost companion
  # of `Positions.calculate/1`; a same-day split applies before the day's
  # trades, ADR-0028 §3). The cost follows the shares: buys and priced inbound
  # deliveries add their cost, sells and outbound deliveries remove at the
  # lot's running average, a `security_transfer` carries the removed cost
  # into the counter depot, and an unpriced delivery moves quantity at zero
  # cost. A `split` scales the lot quantity of its own portfolio and leaves
  # the lot's total cost unchanged, so the per-share average divides. A lot's
  # cost never goes below zero: a removal beyond the held quantity takes out
  # the full remaining cost, so an over-sold or over-delivered (negative) lot
  # always carries a zero basis.
  #
  # ADR-0033: every lot carries a cost PAIR — `cost` in the security's own
  # currency (`cost_known` false when a contributing acquisition had no
  # derivable security-currency leg) and `base` (the settlement-leg cost,
  # its single currency, and whether it is well-defined). Removals slice both
  # proportionally; splits scale quantity and leave both invariant. The fold
  # is pure: the legs come from transaction data (price, ADR-0015
  # `security_amount`/`settlement_amount`, the preloaded cash-account
  # currency) — rates are never looked up inside the reducer.
  #
  # `covered` is false where a transfer brought shares its sending lot did not
  # hold: their cost is missing, not zero, so no sale out of the lot has a
  # realized result (`realize/3`) until it is closed. The cost basis states
  # what the bookings carry either way.
  defp cost_lots(transactions) do
    ordered = Projection.replay_sort(transactions)
    accounts = Projection.account_portfolios(ordered)
    Enum.reduce(ordered, %{}, &apply_cost_effect(&1, &2, accounts))
  end

  defp apply_cost_effect(%{type: "buy"} = tx, lots, _accounts),
    do: add_cost(lots, lot_key(tx), tx.quantity, acquisition_legs(tx, tx.price))

  defp apply_cost_effect(%{type: "inbound_delivery"} = tx, lots, _accounts),
    do: add_cost(lots, lot_key(tx), tx.quantity, acquisition_legs(tx, tx.price || @zero))

  defp apply_cost_effect(%{type: type} = tx, lots, _accounts)
       when type in ["sell", "outbound_delivery"],
       do: lots |> remove_cost(lot_key(tx), tx.quantity) |> elem(0)

  defp apply_cost_effect(%{type: "security_transfer"} = tx, lots, _accounts) do
    {lots, moved_cost} = remove_cost(lots, lot_key(tx), tx.quantity)
    add_cost(lots, {tx.counter_securities_account_id, tx.security_id}, tx.quantity, moved_cost)
  end

  # ADR-0028 §3: the lot's quantity scales by the ratio (quantized once at
  # volume scale 6), its total cost basis is invariant, so the per-share
  # average cost divides. Scoped to the split row's own portfolio.
  defp apply_cost_effect(%{type: "split"} = tx, lots, accounts) do
    ratio = {tx.split_ratio_numerator, tx.split_ratio_denominator}

    Map.new(lots, fn {key, lot} ->
      {key, maybe_scale_lot(key, lot, tx, ratio, accounts)}
    end)
  end

  defp apply_cost_effect(%{type: type}, lots, _accounts) when type in @cost_neutral_kinds,
    do: lots

  # The two legs of an acquisition (ADR-0033), from transaction data only.
  #
  # Security-currency leg: `quantity * price` when the booking is in the
  # security's own currency (manual ADR-0015 bookings and the same-currency
  # majority), else the stored ADR-0015 `security_amount`; a cross-currency
  # booking without one has no derivable native leg — flagged, never guessed.
  # A booking at no cost needs none: 0 is 0 in every currency (`zero_cost?/2`).
  #
  # Settlement leg: the stored `settlement_amount` in the cash account's
  # currency, else `quantity * price` in the transaction currency (the
  # degenerate same-currency pair). A zero-cost contribution constrains no
  # currency.
  defp acquisition_legs(tx, price) do
    gross = Decimal.mult(tx.quantity, price)
    security_currency = transaction_security_currency(tx)

    {native_cost, native_known} =
      cond do
        is_nil(security_currency) or tx.currency_code == security_currency -> {gross, true}
        match?(%Decimal{}, tx.security_amount) -> {tx.security_amount, true}
        true -> {@zero, zero_cost?(tx, gross)}
      end

    base =
      case tx.settlement_amount do
        %Decimal{} = amount ->
          case settlement_leg_currency(tx, security_currency) do
            :unknown -> %{amount: amount, currency: nil, known: false}
            currency -> normalize_base(%{amount: amount, currency: currency, known: true})
          end

        _none ->
          normalize_base(%{amount: gross, currency: tx.currency_code, known: true})
      end

    %{cost: native_cost, cost_known: native_known, covered: true, base: base}
  end

  # Shares that came at no cost: a delivery without a price, a spin-off, a
  # free allotment bought at 0. A price of 0 beside money the row states is
  # not one: a settlement amount, or a buy's cash net of its fees and taxes
  # (1,000 shares at 0.004, their price stored as 0.00). A worthless holding
  # sold at 0 reads the same: a price of 0 and no cash but its costs.
  defp zero_cost?(tx, gross) do
    stated =
      tx.settlement_amount ||
        SettlementGuard.trade_amount(tx.type, tx.gross_amount, tx.fees, tx.taxes) || @zero

    Decimal.equal?(gross, @zero) and Decimal.equal?(stated, @zero)
  end

  defp transaction_security_currency(%{security: %Security{currency_code: currency}}),
    do: currency

  defp transaction_security_currency(_transaction), do: nil

  # The currency the settlement leg is denominated in: the linked cash
  # account's (preloaded by every fold caller); for a booking already in the
  # account currency (the backfilled import form) the transaction currency is
  # that same currency. Unresolvable is flagged, not guessed.
  defp settlement_leg_currency(%{cash_account: %CashAccount{currency_code: currency}}, _native),
    do: currency

  defp settlement_leg_currency(%{currency_code: currency}, security_currency)
       when currency != security_currency,
       do: currency

  defp settlement_leg_currency(_transaction, _security_currency), do: :unknown

  # A zero settlement leg constrains no currency, so e.g. an unpriced
  # delivery can never poison a lot's settlement currency.
  defp normalize_base(%{amount: amount} = base) do
    if Decimal.equal?(amount, @zero), do: %{base | currency: nil}, else: base
  end

  defp maybe_scale_lot({account_id, security_id}, lot, tx, ratio, accounts) do
    if security_id == tx.security_id and Map.get(accounts, account_id) == tx.portfolio_id do
      %{lot | quantity: Projection.scale_quantity(lot.quantity, ratio)}
    else
      lot
    end
  end

  defp lot_key(tx), do: {tx.securities_account_id, tx.security_id}

  defp lot_for(lots, key), do: Map.get(lots, key, empty_lot())

  # Shares that merely cover a short (negative) lot carry no cost forward;
  # only the portion that ends up above zero enters at the addition's unit
  # cost. A negative lot always has zero cost (see `remove_cost/3`), so the
  # positive branch never mixes in stale cost. Both legs of the cost pair
  # follow the same rule; the availability flags travel with the cost they
  # describe.
  defp add_cost(lots, key, quantity, legs) do
    lot = Map.get(lots, key, empty_lot())
    new_quantity = Decimal.add(lot.quantity, quantity)

    new_lot =
      cond do
        Decimal.compare(lot.quantity, @zero) != :lt ->
          %{
            quantity: new_quantity,
            cost: Decimal.add(lot.cost, legs.cost),
            cost_known: lot.cost_known and legs.cost_known,
            covered: lot.covered and legs.covered,
            base: merge_base(lot.base, legs.base)
          }

        Decimal.compare(new_quantity, @zero) != :gt ->
          %{empty_lot() | quantity: new_quantity}

        true ->
          %{
            quantity: new_quantity,
            cost: legs.cost |> Decimal.mult(new_quantity) |> Decimal.div(quantity),
            cost_known: legs.cost_known,
            covered: legs.covered,
            base:
              normalize_base(%{
                legs.base
                | amount: legs.base.amount |> Decimal.mult(new_quantity) |> Decimal.div(quantity)
              })
          }
      end

    Map.put(lots, key, new_lot)
  end

  # Two settlement legs merge only when they are denominated in one single
  # currency (a zero leg constrains none); anything else is a mixed —
  # ill-defined — base cost and is flagged, never summed into a number
  # denominated in no currency at all (ADR-0033 requirement 5).
  defp merge_base(a, b) do
    case merged_base_currency(a, b) do
      :mixed ->
        %{amount: Decimal.add(a.amount, b.amount), currency: nil, known: false}

      currency ->
        %{amount: Decimal.add(a.amount, b.amount), currency: currency, known: a.known and b.known}
    end
  end

  defp merged_base_currency(%{currency: nil}, %{currency: currency}), do: currency
  defp merged_base_currency(%{currency: currency}, %{currency: nil}), do: currency
  defp merged_base_currency(%{currency: currency}, %{currency: currency}), do: currency
  defp merged_base_currency(_a, _b), do: :mixed

  # Removes shares at the lot's running average and returns the removed cost
  # pair (a `security_transfer` hands it to the receiving depot). Removing
  # the whole lot — or more — takes the exact remaining cost, so closing a
  # position never leaves a rounding residue behind; a closed or negative
  # lot's zero basis is a defined, exact value, so its flags reset clean.
  defp remove_cost(lots, key, quantity) do
    lot = Map.get(lots, key, empty_lot())

    {removed_cost, removed_base} =
      if Decimal.compare(lot.quantity, quantity) == :gt do
        {quantity |> Decimal.mult(lot.cost) |> Decimal.div(lot.quantity),
         quantity |> Decimal.mult(lot.base.amount) |> Decimal.div(lot.quantity)}
      else
        {lot.cost, lot.base.amount}
      end

    new_quantity = Decimal.sub(lot.quantity, quantity)

    updated =
      if Decimal.compare(new_quantity, @zero) != :gt do
        %{empty_lot() | quantity: new_quantity}
      else
        %{
          quantity: new_quantity,
          cost: Decimal.sub(lot.cost, removed_cost),
          cost_known: lot.cost_known,
          covered: lot.covered,
          base: normalize_base(%{lot.base | amount: Decimal.sub(lot.base.amount, removed_base)})
        }
      end

    moved = %{
      cost: removed_cost,
      cost_known: lot.cost_known,
      covered: lot.covered and covers?(lot, quantity),
      base:
        normalize_base(%{
          amount: removed_base,
          currency: lot.base.currency,
          known: lot.base.known
        })
    }

    {Map.put(lots, key, updated), moved}
  end

  defp empty_lot do
    %{
      quantity: @zero,
      cost: @zero,
      cost_known: true,
      covered: true,
      base: %{amount: @zero, currency: nil, known: true}
    }
  end

  defp decorate_holding(row, nil) do
    Map.merge(row, %{
      latest_price: nil,
      current_value: nil,
      unrealized_pnl_abs: nil,
      unrealized_pnl_pct: nil
    })
  end

  # See `put_holding_valuation/2` — a missing native leg reports no P&L.
  defp decorate_holding(%{cost_basis: nil} = row, %Decimal{} = latest_price) do
    Map.merge(row, %{
      latest_price: latest_price,
      current_value: Decimal.mult(row.quantity, latest_price),
      unrealized_pnl_abs: nil,
      unrealized_pnl_pct: nil
    })
  end

  defp decorate_holding(row, %Decimal{} = latest_price) do
    current_value = Decimal.mult(row.quantity, latest_price)
    abs_pnl = Decimal.sub(current_value, row.cost_basis)

    Map.merge(row, %{
      latest_price: latest_price,
      current_value: current_value,
      unrealized_pnl_abs: abs_pnl,
      unrealized_pnl_pct: return_on(abs_pnl, row.cost_basis)
    })
  end

  # #1142 (plan D-6): a position, or an open lot, whose cost is zero — shares
  # delivered in at no cost (a spin-off), or bought at a price of 0 — has no
  # percentage return. Its gain is undefined against no cost, not 0 %, which
  # would read as flat; `unrealized_pnl_abs` still states it.
  defp return_on(_pnl, %Decimal{coef: 0}), do: nil
  defp return_on(pnl, cost), do: Decimal.div(pnl, cost)

  defp transaction_for_matcher(%Transaction{} = tx, security_currency) do
    %{
      id: tx.id,
      portfolio_id: tx.portfolio_id,
      type: tx.type,
      date: tx.date,
      quantity: tx.quantity,
      price: tx.price,
      # The ADR-0015 amendment of 2026-10-07 (#1108): in the price's currency,
      # so a lot's basis and a closed trade's proceeds add one currency.
      fees: in_price_currency(tx.fees, tx, security_currency),
      taxes: in_price_currency(tx.taxes, tx, security_currency),
      currency_code: tx.currency_code,
      split_ratio_numerator: tx.split_ratio_numerator,
      split_ratio_denominator: tx.split_ratio_denominator,
      # ADR-0033 lot legs: the per-unit security-currency price (nil when no
      # native leg is derivable) and the per-unit settlement leg with its
      # currency, so open lots carry the same cost pair as the holdings fold.
      native_unit_price: native_unit_price(tx, security_currency),
      settlement_unit_price: settlement_unit_price(tx),
      settlement_currency: matcher_settlement_currency(tx, security_currency),
      # #1198 (the ADR-0015 amendment of 2026-10-09, point 2): the row in the
      # other currency its own stored legs reach, for a sell in that currency.
      legs: matcher_legs(tx, security_currency),
      # Point 3: a buy or sell priced in neither its security's currency nor
      # its account's, a row stored before #1199's refusal. Its fees are in
      # its account's currency and no leg converts them into its price's, so
      # a closed trade it is part of is unavailable.
      third_currency: third_currency?(tx, security_currency),
      # #1310: the security's currency, so a lot that lacks the leg a sale
      # needs can be told apart: a leg in the sale's currency could be stored
      # (the security's or the lot's account's), or none ever can.
      security_currency: security_currency,
      # The ADR-0015 amendment's note of 2026-10-31 (#1198): the currency of
      # the cash the row moved, so a closed trade whose lots are booked in
      # another currency than its sell can also be read in it, the cash its
      # bookings moved.
      cash_currency: cash_currency(tx)
    }
  end

  defp cash_currency(%Transaction{cash_account: %CashAccount{currency_code: currency}})
       when is_binary(currency),
       do: currency

  defp cash_currency(_tx), do: nil

  defp third_currency?(%Transaction{type: type} = tx, security_currency)
       when type in ["buy", "sell"] and is_binary(security_currency) do
    case tx.cash_account do
      %CashAccount{currency_code: account} when is_binary(account) ->
        tx.currency_code not in [security_currency, account]

      _no_account ->
        false
    end
  end

  defp third_currency?(_tx, _security_currency), do: false

  # The one other currency a buy or sell's own stored legs reach, per share
  # with its fees and taxes in that currency, as `%{currency => leg}`, or
  # `%{}` (the ADR-0015 amendment of 2026-10-09, point 2; ADR-0033's fold
  # rule: the legs are transaction data, never a rate looked up):
  #
  #   * a row booked in its cash account's currency, not its security's (the
  #     Portfolio Performance import's form), reaches the security's
  #     currency through its native leg: `security_amount` ÷ quantity a
  #     share, and its fees and taxes, which are in the account's currency,
  #     ÷ its own `settlement_fx_rate`;
  #   * a row booked in its security's currency through an account in
  #     another (the booking form's) reaches the account's currency through
  #     its settlement leg: `settlement_amount` ÷ quantity a share, and its
  #     fees and taxes as recorded, which are in that currency already.
  #
  # A row without the leg, or priced in a third currency, reaches nothing
  # but its own currency: a sell in another makes the trade unavailable
  # (point 3). Full precision, nothing rounded (ADR-0016).
  defp matcher_legs(%Transaction{type: type} = tx, security_currency)
       when type in ["buy", "sell"] and is_binary(security_currency) do
    case tx.cash_account do
      %CashAccount{currency_code: account}
      when is_binary(account) and account != security_currency ->
        cond do
          tx.currency_code == account -> native_leg(tx, security_currency)
          tx.currency_code == security_currency -> settlement_leg(tx, account)
          true -> %{}
        end

      _same_or_none ->
        %{}
    end
  end

  defp matcher_legs(_tx, _security_currency), do: %{}

  defp native_leg(tx, security_currency) do
    with true <- positive_decimal?(tx.quantity),
         %Decimal{} = amount <- tx.security_amount,
         {:ok, fees} <- at_own_rate(tx.fees, tx.settlement_fx_rate),
         {:ok, taxes} <- at_own_rate(tx.taxes, tx.settlement_fx_rate) do
      %{
        security_currency => %{
          unit_price: Decimal.div(amount, tx.quantity),
          fees: fees,
          taxes: taxes
        }
      }
    else
      _no_native_leg -> %{}
    end
  end

  defp settlement_leg(tx, account_currency) do
    with true <- positive_decimal?(tx.quantity),
         %Decimal{} = amount <- tx.settlement_amount do
      %{
        account_currency => %{
          unit_price: Decimal.div(amount, tx.quantity),
          fees: tx.fees || @zero,
          taxes: tx.taxes || @zero
        }
      }
    else
      _no_settlement_leg -> %{}
    end
  end

  # An amount in the account's currency into the security's at the row's own
  # rate (account units per one security unit, so amount ÷ rate). Zero needs
  # no rate; any other amount without a positive rate has no leg.
  defp at_own_rate(nil, _rate), do: {:ok, @zero}

  defp at_own_rate(%Decimal{} = amount, rate) do
    cond do
      Decimal.equal?(amount, @zero) -> {:ok, amount}
      positive_decimal?(rate) -> {:ok, Decimal.div(amount, rate)}
      true -> :error
    end
  end

  # A booking's fees and taxes are in its cash account's currency, the
  # currency of the cash leg they are part of (`Ledger.SettlementGuard`; the
  # ADR-0015 amendment of 2026-10-07, point 1). The matcher adds them to
  # quantity × price, so where the price is in another currency — a cross-
  # currency trade booked in the security's currency — they are converted
  # into it at the trade's OWN stored `settlement_fx_rate` (point 2): account
  # units per one security unit, so fee ÷ rate. That rate is the broker's for
  # this cash leg, and it is transaction data, so the matcher stays pure
  # (ADR-0033). Not converted: a row without a stored positive rate, a row
  # whose price is in its account's currency (the Portfolio Performance
  # import's form, whose fees are in that currency already), a row priced in
  # a third currency, which the rate between the account's and the
  # security's currency does not reach, and a row without a cash account,
  # whose fees are read in the booking's currency as the walk reads them
  # (`Performance.trade_cost/2`). Full precision, nothing rounded (ADR-0016).
  defp in_price_currency(%Decimal{} = amount, %Transaction{} = tx, security_currency)
       when is_binary(security_currency) do
    with true <- tx.currency_code == security_currency,
         %Decimal{} = rate <- tx.settlement_fx_rate,
         true <- positive_decimal?(rate),
         %CashAccount{currency_code: cash_currency} when is_binary(cash_currency) <-
           tx.cash_account,
         true <- cash_currency != security_currency do
      Decimal.div(amount, rate)
    else
      _same_currency -> amount
    end
  end

  defp in_price_currency(amount, _tx, _security_currency), do: amount

  @doc """
  The rule by which a closed trade's lots, fees and taxes enter its basis
  and proceeds, as the sentence the trades and realized-gains payloads carry
  (the AGENTS.md metric rule): the ADR-0015 amendment of 2026-10-07 (#1108)
  for the fees' currency, and the amendment of 2026-10-09, points 2 to 5
  (#1198), for a closed trade in one currency whatever booked its lots.
  """
  @spec trade_fees_basis() :: String.t()
  def trade_fees_basis do
    "A trade's fees and taxes are read in its cash account's currency, the currency of the " <>
      "cash leg they are part of. A trade booked in the security's currency through an " <>
      "account in another (ADR-0015) converts them into the security's currency at its own " <>
      "stored settlement_fx_rate (account units per one security unit, so fee / rate), the " <>
      "broker's rate for that cash leg, never a hub rate. A closed trade is in its sell's " <>
      "currency_code, and every lot it closes enters in that currency through the lot's own " <>
      "stored settlement legs, never through a rate looked up: a lot booked in the sell's " <>
      "currency enters as booked; a lot booked in its cash account's currency, closed by a " <>
      "sell in the security's currency, enters at security_amount / quantity a share, its " <>
      "fees and taxes / its own settlement_fx_rate; a lot booked in the security's currency, " <>
      "closed by a sell in its cash account's currency, enters at settlement_amount / " <>
      "quantity a share, its fees and taxes as recorded. Full precision, nothing rounded. A " <>
      "lot without the leg it needs, or one no leg of which reaches the sell's currency (a " <>
      "lot or a sell priced in a third currency, a lot booked in another account's currency " <>
      "than the sell's), makes the closed trade unavailable: lots_missing_leg names each " <>
      "such lot by its open_date, currency_code and reason (a sell priced in a third " <>
      "currency names every lot it closes), the sell's own figures stay (quantity, dates, " <>
      "avg_sell_price, sell_fees, sell_taxes, proceeds), every figure derived from the lots " <>
      "is null, and the trade is in no total. unavailable_reason is the first of these " <>
      "its lots name: third_currency where the sell or a lot is priced in neither the " <>
      "security's currency nor its cash account's, a row stored before that was refused " <>
      "(correct the stored booking's currency or amounts); other_account_currency where a " <>
      "lot was paid through an account in neither the security's currency nor the sell's, " <>
      "so no leg of it can be in the sell's currency (correct the stored bookings' " <>
      "currency or amounts); zero_amount where a lot of zero amount, a free allotment, " <>
      "lacks its leg, which the rate backfill does not complete (enter the figures by " <>
      "hand); else missing_settlement_leg (a rate for the lot's date, or the figure in " <>
      "the sell's currency on the booking). None of the first three is fixed by a rate. " <>
      "Where the " <>
      "sell itself is priced in a third currency, proceeds, sell_fees and sell_taxes are " <>
      "null too, its fees being in its account's currency. " <>
      "A trade whose sell and lots are booked in one currency, not a third, reads them as " <>
      "booked, so buy_fees, buy_taxes, sell_fees, sell_taxes, basis, proceeds and " <>
      "realized_pnl_abs are all in currency_code for every available trade. An imported " <>
      "lot's legs come from the EUR hub rate stored for its booking date (ADR-0033), not " <>
      "from a broker's: where the broker settled at another rate that day, the lot enters " <>
      "at the hub's conversion of the cash it moved."
  end

  @doc """
  The rule of a closed trade's `realized_pnl_pct`, as the sentence the trades
  and realized-gains payloads carry (#1142, plan D-6; the AGENTS.md metric
  rule): `nil` where the trade's basis is zero.
  """
  @spec realized_pnl_pct_basis() :: String.t()
  def realized_pnl_pct_basis do
    "realized_pnl_pct is realized_pnl_abs / basis, a fraction (0.1 = 10 %) in the trade's " <>
      "currency_code, for every trade: each lot it closes enters in that currency " <>
      "(fees_and_taxes), and it is null where the trade is unavailable " <>
      "(unavailable_reason). It is null, never 0, where basis is 0, a buy " <>
      "booked at a price of 0 " <>
      "with no fees or taxes (a bonus or free share): a return on no cost is undefined, and " <>
      "0 would read as a flat trade. realized_pnl_abs still states the result, and " <>
      "annualized_return is then null with annualized_return_reason no_cost_basis."
  end

  @doc """
  The holdings read's price rule, stated in its `computation_basis`
  (#1316, #1332; ADR-0010's amendments of 2026-06-10 and 2026-12-03): the
  rule the valuation's total uses, so the rows add up to it.
  """
  @spec holding_price_basis() :: String.t()
  def holding_price_basis do
    PriceOnDay.basis(:instance) <>
      ", a close first on one day; price_source quote | trade, price_date its " <>
      "date; null: no price, in no total"
  end

  @doc """
  The rule of `unrealized_pnl_pct` on a holding and on an open lot, as the
  sentence the holdings and trades payloads carry (#1142, plan D-6): `nil`
  where the cost it is measured against is zero.
  """
  @spec unrealized_pnl_pct_basis() :: String.t()
  def unrealized_pnl_pct_basis do
    "unrealized_pnl_pct is unrealized_pnl_abs / the cost it is measured against, a fraction " <>
      "(0.1 = 10 %) in the security's own currency: a holding's cost_basis, an open lot's " <>
      "quantity x buy_price_native. It is null where unrealized_pnl_abs is (no price, or no " <>
      "derivable native cost), and null, never 0, where that cost is 0, shares delivered in " <>
      "at no cost (a spin-off) or bought at a price of 0: a return on no cost is undefined, " <>
      "and 0 would read as flat. unrealized_pnl_abs still states the gain."
  end

  @doc """
  Whether a buy's fees and taxes are in a holding's money figures (#1212,
  Sprint 21 α11), as the sentence the holdings payload carries (the AGENTS.md
  metric rule). The cost fold (`cost_lots/1`) adds quantity × price and the
  settlement leg, never the fees and taxes beside them, while a closed
  trade's basis (`trade_figures_fees_basis/0`) counts them: one definition
  per figure, stated, so the two are not read as the same.
  """
  @spec holding_fees_basis() :: String.t()
  def holding_fees_basis do
    "cost_basis (quantity x price), avg_cost (cost_basis per share) and base_cost are " <>
      "without the buys' fees and taxes, as are unrealized_pnl_* and the decomposition, " <>
      "measured against them. Fees and taxes: GET /api/v1/costs; a closed trade's basis " <>
      "counts them (GET /api/v1/securities/:security_id/trades)."
  end

  @doc """
  Which of the trades read's money figures carry a buy's or a sell's fees and
  taxes (#1212, Sprint 21 α11), as the sentence the trades payload carries
  beside `trade_fees_basis/0`, which says the currency they are read in.
  """
  @spec trade_figures_fees_basis() :: String.t()
  def trade_figures_fees_basis do
    "An open lot's buy_price, buy_price_native, base_cost and unrealized_pnl_* are " <>
      "without the buy's fees and taxes. Its buy_fees and buy_taxes are the whole buy's, for " <>
      "original_quantity, the quantity the lot opened with (split-adjusted); the share " <>
      "already in a closed trade's basis is in that trade's buy_fees and buy_taxes. A " <>
      "closed trade's basis includes the buy fees and taxes of the lots it closes, prorated " <>
      "by the quantity it closes (buy_fees, buy_taxes); its proceeds are net of the sell's " <>
      "fees and taxes (sell_fees, sell_taxes), prorated by the quantity it closes where the " <>
      "sell is larger than the shares bought (the rest goes with the quantity orphan_sells " <>
      "names, in none of these figures); realized_pnl_abs, proceeds - basis, is after all four. " <>
      "avg_buy_price and avg_sell_price are prices, without them."
  end

  defp native_unit_price(tx, security_currency) do
    cond do
      is_nil(security_currency) or tx.currency_code == security_currency ->
        tx.price

      match?(%Decimal{}, tx.security_amount) and positive_decimal?(tx.quantity) ->
        Decimal.div(tx.security_amount, tx.quantity)

      # A price of nothing is 0 in every currency, as the shares' cost is.
      match?(%Decimal{}, tx.price) and zero_cost?(tx, tx.price) ->
        @zero

      true ->
        nil
    end
  end

  defp settlement_unit_price(tx) do
    case tx.settlement_amount do
      %Decimal{} = amount ->
        if positive_decimal?(tx.quantity), do: Decimal.div(amount, tx.quantity), else: nil

      _none ->
        tx.price
    end
  end

  defp matcher_settlement_currency(tx, security_currency) do
    case tx.settlement_amount do
      %Decimal{} ->
        case settlement_leg_currency(tx, security_currency) do
          :unknown -> nil
          currency -> currency
        end

      _none ->
        tx.currency_code
    end
  end

  defp positive_decimal?(%Decimal{} = value), do: Decimal.compare(value, @zero) == :gt
  defp positive_decimal?(_other), do: false

  # Open-lot decoration (ADR-0033): the unrealised P&L compares the
  # security's price (`security_price_point/2`, #1369) against the lot's
  # SECURITY-currency basis (`buy_price_native`), and
  # each lot carries the same price/currency decomposition as the holdings —
  # against the EUR hub, since FIFO lots are matched per security across
  # portfolios. A lot without a derivable native leg, a hub-currency
  # settlement leg or a rate is honestly unavailable. The rate is the latest,
  # or, for the lots of a sale on `date`, that day's (`base_rate/4`).
  defp decorate_open_lot(lot, latest_price, security_currency, fx_rates, date \\ nil) do
    base_cost = lot.settlement_unit_price && Decimal.mult(lot.quantity, lot.settlement_unit_price)

    lot =
      Map.merge(lot, %{
        latest_price: latest_price,
        base_cost: base_cost,
        base_currency: lot.settlement_currency
      })

    cond do
      is_nil(lot.buy_price_native) ->
        lot
        |> Map.merge(%{unrealized_pnl_abs: nil, unrealized_pnl_pct: nil})
        |> Map.merge(PnlDecomposition.unavailable(:missing_native_cost))

      is_nil(latest_price) ->
        lot
        |> Map.merge(%{unrealized_pnl_abs: nil, unrealized_pnl_pct: nil})
        |> Map.merge(PnlDecomposition.unavailable(:no_price))

      true ->
        current_value = Decimal.mult(lot.quantity, latest_price)
        cost = Decimal.mult(lot.quantity, lot.buy_price_native)
        abs_pnl = Decimal.sub(current_value, cost)

        lot
        |> Map.merge(%{unrealized_pnl_abs: abs_pnl, unrealized_pnl_pct: return_on(abs_pnl, cost)})
        |> Map.merge(
          open_lot_decomposition(lot, current_value, cost, security_currency, fx_rates, date)
        )
    end
  end

  defp open_lot_decomposition(lot, current_value, cost, security_currency, fx_rates, date) do
    if is_nil(lot.base_cost) or lot.settlement_currency != @hub do
      PnlDecomposition.unavailable(:missing_base_cost)
    else
      case base_rate(security_currency, @hub, fx_rates, date) do
        {:ok, rate} -> PnlDecomposition.decompose(current_value, cost, lot.base_cost, rate)
        {:error, :no_rate} -> PnlDecomposition.unavailable(:missing_fx)
      end
    end
  end

  @doc """
  Previews which FIFO purchase tranches a sale of `quantity` would consume,
  with the resulting **gross** gain per tranche (issue #620).

  Presentational and read-only: the walk mirrors `TradeMatcher`'s FIFO
  order (splits scale the lots, ADR-0028) over the same decorated open lots
  the trades surface exposes, so the two surfaces cannot disagree — and
  nothing about how cost basis is stored or projected changes. The figure is
  a gross gain — sale proceeds minus the FIFO purchase cost of the consumed
  tranches, before fees — and deliberately **not** a tax figure (ADR-0031
  correction 1: a gross gain is not a tax pot).

  The sale is in one currency, `currency_code`, as its closed trade will be
  (the ADR-0015 amendment of 2026-10-09): the one its entered price is in,
  else the security's. Each lot's `entry_price` and `gross_gain` are in it.
  In the security's currency they are ADR-0033's basis (`buy_price_native`);
  a sale priced in its cash account's currency, as the Portfolio Performance
  import books one, takes each lot through the matcher's own
  `TradeMatcher.enter/2`, and a lot that does not enter has neither figure
  and names the matcher's reason in `undecomposed_reason`.

  Each cross-currency tranche carries the same price/currency decomposition
  as the holdings and lot surfaces (against the EUR hub), or is honestly
  unavailable. Its rate is the sale's: the one it settles at where its cash
  account is in euros (ADR-0015), else the stored rate on or before its date,
  never a later one.

  Options: `:price` (Decimal, the intended sale price; falls back to the
  price the open lots read, in the security's currency,
  `Valuation.price_points/2`: the latest quote close, else the last own trade
  price, #1369, in the shares of the sale's day: a split effective after it
  is taken back out), `:currency_code` (the currency `:price` is in, the
  security's by default), `:date` (the sale's date, today by default),
  `:transaction_id` (the stored booking the sale corrects),
  `:account_currency` (the currency of the sale's cash account; a price in
  neither it nor the security's currency enters no lot),
  `:settlement_fx_rate` (Decimal, the rate the sale settles at: account units
  per one unit of the security's currency; by default the corrected booking's
  own, where that stays priced in its account's currency), `:latest_price`
  and `:fx_rates` (test injection, as in `list_trades_for_security/2`).

  The sale is matched at its own place in the replay order
  (`Projection.replay_key/1`), as the matcher will meet it once it is
  stored: only the bookings before it open and consume lots, and a booking
  under correction is no part of its own match.

  Returns `%{security_id, requested_quantity, sell_price, price_source
  (:entered | :quote | :trade | nil), price_date (the quote's or the
  trade's date; nil when entered), price_restated (a stored price in the
  shares of the sale's day, a split since taken back out), currency_code,
  security_currency, lots, total_gross_gain, shortfall}`; `total_gross_gain`
  is nil when any tranche's gain is unavailable, and `shortfall` names the
  quantity not covered by open lots.
  """
  def sell_consumption_preview(security_id, %Decimal{} = quantity, opts \\ [])
      when is_integer(security_id) do
    sale_date = opts |> Keyword.get(:date) |> counting_day()

    # #1369: without an entered price, the price the holdings and the open
    # lots read, its source and date named.
    # A last trade price no stored rate converts is no price: it has a source,
    # and none is named.
    point =
      case Keyword.get(opts, :price) do
        %Decimal{} = entered ->
          %{price: entered, price_source: :entered, price_date: nil}

        _none ->
          with %{price: nil} <- security_price_point(security_id, opts), do: @no_price_point
      end

    %{price_source: price_source, price_date: price_date} = point
    sell_price = in_shares_of(point, security_id, sale_date)

    security = Repo.get(Security, security_id)
    security_currency = security && security.currency_code
    bookings = list_transactions_for_security(security_id)
    corrected_id = Keyword.get(opts, :transaction_id)

    sale =
      sale_pricing(
        %{
          price: sell_price,
          date: sale_date,
          currency: price_currency(price_source, opts, security_currency),
          security_currency: security_currency,
          account_currency: Keyword.get(opts, :account_currency)
        },
        Enum.find(bookings, &(&1.id == corrected_id)),
        opts
      )

    open_lots =
      bookings
      |> counts_as_of(sale_date)
      |> before_sale(sale_date, corrected_id)
      |> Enum.map(&transaction_for_matcher(&1, security_currency))
      |> TradeMatcher.match()
      |> Map.fetch!(:open_lots)

    {consumed, shortfall} = consume_preview_lots(open_lots, quantity, sale)

    %{
      security_id: security_id,
      requested_quantity: quantity,
      sell_price: sell_price,
      price_source: price_source,
      price_date: price_date,
      price_restated: sell_price != nil and not Decimal.equal?(sell_price, point.price),
      currency_code: sale.currency,
      security_currency: security_currency,
      lots: consumed,
      total_gross_gain: preview_total(consumed, sell_price),
      shortfall: shortfall
    }
  end

  # Only a typed price can be in another currency than the security's: a
  # stored one is served in it (`Valuation.price_points/2`).
  defp price_currency(:entered, opts, security_currency),
    do: Keyword.get(opts, :currency_code) || security_currency

  defp price_currency(_stored_or_none, _opts, security_currency), do: security_currency

  # The rates a sale's lots are read at: `fx_rates` leads into the hub, and
  # `native_price` is the sale's price in the security's currency, nil where
  # no rate leads there. The rate the sale itself settles at comes first; one
  # into another account's currency says nothing about euros.
  defp sale_pricing(sale, corrected, opts) do
    own_rate = Keyword.get(opts, :settlement_fx_rate) || booked_rate(sale, corrected)
    own? = positive_decimal?(own_rate)
    fx_rates = Keyword.get(opts, :fx_rates, %{})

    fx_rates =
      if own? and sale.account_currency == @hub,
        do: Map.put(fx_rates, sale.security_currency, own_rate),
        else: fx_rates

    price_rates =
      if own? and sale.currency == sale.account_currency,
        do: %{sale.security_currency => own_rate},
        else: %{}

    native_price =
      with %Decimal{} = price <- sale.price,
           {:ok, rate} <-
             base_rate(sale.security_currency, sale.currency, price_rates, sale.date) do
        Decimal.div(price, rate)
      else
        _no_price_or_rate -> nil
      end

    Map.merge(sale, %{fx_rates: fx_rates, native_price: native_price})
  end

  # The rate of a stored booking under correction that stays priced in its
  # account's currency: an edit keeps its settlement legs.
  defp booked_rate(
         %{currency: currency, account_currency: currency, security_currency: security_currency},
         %Transaction{
           currency_code: currency,
           cash_account: %CashAccount{currency_code: currency},
           security_amount: %Decimal{} = security_amount,
           settlement_amount: %Decimal{} = settlement_amount
         }
       )
       when currency != security_currency do
    if positive_decimal?(security_amount), do: Decimal.div(settlement_amount, security_amount)
  end

  defp booked_rate(_sale, _corrected), do: nil

  # The bookings a sale of `date` finds: those before it in the replay order,
  # never the stored booking it corrects. A corrected booking keeps its id's
  # place in its day; a sale not stored yet has none (nil) and comes after
  # the whole day, as nil sorts after every number.
  defp before_sale(rows, date, corrected_id) do
    sale_key = Projection.replay_key(%{type: "sell", date: date, id: corrected_id})
    Enum.filter(rows, &(&1.id != corrected_id and Projection.replay_key(&1) < sale_key))
  end

  # A served price is in today's shares (ADR-0028 §2), a sale's lots, quantity
  # and entered price are in those of its day: the splits effective since are
  # taken back out of the served one, as for a provider's back-adjusted close
  # of that day.
  defp in_shares_of(%{price: %Decimal{} = price, price_source: source}, security_id, date)
       when source != :entered,
       do:
         QuoteAdjustment.raw_close(
           price,
           date,
           :provider_mirror,
           Quotes.split_events(security_id)
         )

  defp in_shares_of(%{price: entered_or_none}, _security_id, _date), do: entered_or_none

  # A slice of a lot as `sale` takes it: decorated exactly like an open lot
  # at the sale's price. Where the sale is not in the security's currency,
  # its entry price and gain are the closed trade's: the lot as the matcher
  # enters it in the sale's currency, against the price as entered.
  defp decorate_sold_lot(lot, %{currency: currency, security_currency: currency} = sale) do
    lot = decorate_open_lot(lot, sale.price, currency, sale.fx_rates, sale.date)
    Map.put(lot, :entry_price, lot.buy_price_native)
  end

  defp decorate_sold_lot(lot, sale) do
    decorated =
      decorate_open_lot(lot, sale.native_price, sale.security_currency, sale.fx_rates, sale.date)

    # The sale has a price; what leads nowhere is the rate.
    decorated =
      if sale.native_price,
        do: decorated,
        else: Map.merge(decorated, PnlDecomposition.unavailable(:missing_fx))

    case enter_sale(lot, sale) do
      {:ok, %{buy_price: entry_price}} ->
        gain =
          Decimal.sub(
            Decimal.mult(lot.quantity, sale.price),
            Decimal.mult(lot.quantity, entry_price)
          )

        Map.merge(decorated, %{entry_price: entry_price, unrealized_pnl_abs: gain})

      {:missing, reason, _lot} ->
        decorated
        |> Map.merge(%{entry_price: nil, unrealized_pnl_abs: nil})
        |> Map.merge(PnlDecomposition.unavailable(reason))
    end
  end

  # A sale priced in neither the security's currency nor its account's closes
  # no lot (point 3), as `TradeMatcher` reads one that is stored.
  defp enter_sale(lot, %{currency: currency, account_currency: currency}),
    do: TradeMatcher.enter(lot, currency)

  defp enter_sale(lot, _third_currency_sale), do: {:missing, :third_currency, lot}

  # FIFO walk over the open lots: each tranche is a slice of a lot, priced
  # by decorating the slice exactly like an open lot — same math, same
  # honesty rules, no second implementation to drift.
  defp consume_preview_lots(open_lots, quantity, sale) do
    {reversed, remaining} =
      Enum.reduce_while(open_lots, {[], quantity}, fn lot, {acc, remaining} ->
        if Decimal.compare(remaining, @zero) != :gt do
          {:halt, {acc, remaining}}
        else
          consumed_quantity = Decimal.min(lot.quantity, remaining)
          slice = decorate_sold_lot(%{lot | quantity: consumed_quantity}, sale)

          tranche = %{
            open_date: slice.open_date,
            quantity: consumed_quantity,
            buy_price: slice.buy_price,
            buy_price_native: slice.buy_price_native,
            entry_price: slice.entry_price,
            gross_gain: slice.unrealized_pnl_abs,
            base_cost: slice.base_cost,
            base_currency: slice.base_currency,
            price_return_abs: slice.price_return_abs,
            currency_return_abs: slice.currency_return_abs,
            total_return_base_abs: slice.total_return_base_abs,
            decomposed: slice.decomposed,
            undecomposed_reason: slice.undecomposed_reason
          }

          {:cont, {[tranche | acc], Decimal.sub(remaining, consumed_quantity)}}
        end
      end)

    {Enum.reverse(reversed), Decimal.max(remaining, @zero)}
  end

  defp preview_total(_lots, nil), do: nil

  defp preview_total(lots, _sell_price) do
    if Enum.any?(lots, &is_nil(&1.gross_gain)) do
      nil
    else
      Enum.reduce(lots, @zero, fn lot, acc -> Decimal.add(acc, lot.gross_gain) end)
    end
  end

  def count_transactions do
    Repo.aggregate(Transaction, :count, :id)
  end

  @doc """
  Whether the ledger holds any booking: the one fact Wealth's tab bar needs
  to know whether a starter dashboard would draw its widgets or only the
  first-run wizard (Sprint 42 closing act, lens 2 F2).
  """
  @spec any_transaction?() :: boolean()
  def any_transaction? do
    Repo.exists?(Transaction)
  end

  @doc """
  Whether any sell is booked: the one cheap fact the Overview needs to know
  whether its closed-trades card can appear at all (#984), before the
  matcher runs. Without a sell there is no closed trade, so the card is
  absent from the first paint instead of pending and then vanishing.
  """
  @spec any_sell?() :: boolean()
  def any_sell? do
    Repo.exists?(from(t in Transaction, where: t.type == "sell"))
  end

  @doc """
  The number of bookings of each of `security_ids`, split rows included, as
  `%{security_id => count}` — a security without one is absent. One query,
  for a list that names each candidate's bookings (the security merge's
  target search, ADR-0050 §9).
  """
  @spec count_transactions_by_security([integer()]) :: %{integer() => pos_integer()}
  def count_transactions_by_security([]), do: %{}

  def count_transactions_by_security(security_ids) when is_list(security_ids) do
    from(t in Transaction,
      where: t.security_id in ^security_ids,
      group_by: t.security_id,
      select: {t.security_id, count(t.id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  Counts transactions of the given kinds dated strictly after `date` and
  up to `as_of` (default today, `counts_as_of/2`) — the activity half of
  the tax-statement staleness assessment (issue #667; R-093, #1509).
  """
  def count_transactions_since(%Date{} = date, kinds, as_of \\ nil) when is_list(kinds) do
    Repo.aggregate(
      from(t in Transaction, where: t.date > ^date and t.type in ^kinds) |> counts_as_of(as_of),
      :count,
      :id
    )
  end

  @doc """
  The set of security ids referenced by at least one booking. The import
  preview's pre-apply inverse check (ADR-0029 §2) uses it to scope leftover
  surfacing to securities affected by imports — a watch-only security without
  bookings legitimately matches no export row and must not drown the signal.
  """
  def security_ids_with_transactions do
    from(t in Transaction,
      where: not is_nil(t.security_id),
      distinct: true,
      select: t.security_id
    )
    |> Repo.all()
    |> MapSet.new()
  end

  @doc """
  Records a transaction on behalf of `actor` (FR-28). The `transactions` row and
  its audit-journal entry commit in one transaction (ADR-0017); the table is
  guard-armed, so every ledger write is attributable.

  A **buy or a sell** books to its depot's cash account: `cash_account_id` is
  taken from the depot when `attrs` name none (absent, `nil` or `""`). Another
  account, or a value that is no id, is a changeset error on that field. A
  depot that is missing, no id, unknown or another portfolio's is an error on
  `securities_account_id`, and the account left out is none beside it.

  A **split** is refused here, an error on `:type`, unless the split flow
  (`Splits.book_split/2`) calls with `split_flow: true` (security review
  2026-10-12, K10): the flow's checks — the effective date, the positions, a
  conflicting same-day ratio, the cumulative factor — and its fan-out are
  what make a split row safe, as `update_transaction/3` already holds.
  """
  def create_transaction(%Actor{} = actor, attrs, opts \\ []) when is_map(attrs) do
    with {:ok, attrs} <- maybe_derive_linked_cash_account(attrs) do
      changeset =
        %Transaction{}
        |> transaction_changeset(derive_settlement_fx_rate(attrs), opts)
        |> leave_account_to_depot()
        |> refuse_split_outside_flow(opts)

      # #922: the currency check runs inside the write's transaction, against
      # the account rows it locks (`validate_cash_account_currency/1`).
      Multi.new()
      |> Multi.insert(:transaction, fn _changes ->
        changeset |> validate_cash_account_currency() |> StatedCash.validate_new()
      end)
      |> Journal.record(actor,
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()
      |> transaction_write_result()
    end
  end

  defp refuse_split_outside_flow(changeset, opts) do
    if Ecto.Changeset.get_field(changeset, :type) == "split" and
         Keyword.get(opts, :split_flow) != true do
      Ecto.Changeset.add_error(
        changeset,
        :type,
        "is booked through the split flow (POST /api/v1/splits), never as a " <>
          "single booking",
        validation: :split_fact
      )
    else
      changeset
    end
  end

  # The public changeset unless the caller is an importer passing the content
  # hash explicitly (`import_hash:` in `opts`, #766). The API never passes opts.
  defp transaction_changeset(transaction, attrs, opts) do
    case Keyword.get(opts, :import_hash) do
      nil -> Transaction.changeset(transaction, attrs)
      hash -> Transaction.import_changeset(transaction, Map.put(attrs, :import_hash, hash))
    end
  end

  @doc """
  Records an absolute cash-balance snapshot for one cash account (see ADR-0009).

  Stores a `balance_adjustment` transaction anchoring the account to `amount`
  (the absolute balance, which may be negative) as of `date`. The portfolio and
  currency are taken from the cash account. Returns `{:ok, transaction}` or
  `{:error, changeset}`.
  """
  def set_cash_balance(%Actor{} = actor, %CashAccount{} = cash_account, attrs)
      when is_map(attrs) do
    create_transaction(actor, %{
      type: "balance_adjustment",
      portfolio_id: cash_account.portfolio_id,
      cash_account_id: cash_account.id,
      currency_code: cash_account.currency_code,
      date: get_attr(attrs, :date),
      gross_amount: get_attr(attrs, :amount),
      notes: get_attr(attrs, :notes)
    })
  end

  def get_transaction(id) when is_integer(id), do: Repo.get(Transaction, id)

  @doc """
  Updates a transaction on behalf of `actor` (FR-28). The update and its audit
  journal entry (with the pre-image as `before`) commit in one transaction.

  A stored **split** row changes only its note (E25 S6, G07): a split is
  booked through `Splits.book_split/2`, whose checks (effective date,
  positions, a conflicting same-day ratio, the cumulative factor) and
  fan-out a generic update would bypass, so a change of any other field — the
  date, security, portfolio, type or ratio among them — is a changeset error
  on that field, and a wrong split is deleted and booked again. For the same
  reason no other booking becomes a split here.

  A **buy or a sell** moved to another depot, or made of another kind,
  books to its depot's cash account, as `create_transaction/3` books a new
  one: its `cash_account_id`
  is taken from the depot when `attrs` name none. Another account named
  beside it, or a depot of another portfolio than the booking's, is a
  changeset error. While a stored trade's depot stays, so does its account,
  whichever it is: an import may pair the two differently.

  A booking moved onto a cash account in another currency states anew each
  amount it stores in the old one's (`StatedCash.validate_new_currency/2`):
  nothing is converted, and nothing is kept as an amount of the new currency.

  An edit of a stored-cash trade's figures states its cash, and of one booked
  in its account's currency with a settlement that settlement too
  (`StatedCash.validate/3`, which takes `opts`). One side of a settlement
  changed alone moves its rate with it, unless `attrs` state one.

  An edit that moves the booking onto another cash account locks that
  account before the booking's row, in the cash merge's order (#1214). An
  update PostgreSQL aborts in a lock cycle all the same (40P01), or whose
  lock wait times out, writes nothing and answers `{:error, :raced}`: read
  the booking again and retry.
  """
  def update_transaction(%Actor{} = actor, %Transaction{} = transaction, attrs, opts \\ [])
      when is_map(attrs) and is_list(opts),
      do: write_update(actor, transaction, attrs, opts, Multi.new())

  @doc """
  Stores the three ADR-0015 settlement legs derived for an imported
  cross-currency trade (`Portfolixir.Ledger.SettlementBackfill`, #1196) as
  an `update_transaction/3` would, but only onto a row that still carries
  none of them when the write holds its lock. A row that gained a leg since
  the caller read it (the operator entered the broker's figures meanwhile)
  is left as it is and answered `{:error, :legs_stored}`, nothing written
  or journaled: a leg once stored is never rewritten with the hub's.

  The legs are derived from `transaction` as the caller read it, so a row
  whose derivation inputs changed since (its cash, fees, taxes, quantity,
  price, type, date, currency or security; an edit or the import
  correction committed meanwhile) is left as it is too and answered
  `{:error, :inputs_changed}`: legs derived from a cash the row no longer
  carries are never stored, nor offered to the settlement guard.
  """
  @spec derive_settlement_legs(Actor.t(), Transaction.t(), map()) ::
          {:ok, Transaction.t()}
          | {:error, Ecto.Changeset.t() | :legs_stored | :inputs_changed | :not_found | :raced}
  def derive_settlement_legs(%Actor{} = actor, %Transaction{} = transaction, legs)
      when is_map(legs) do
    still_without_legs =
      Multi.run(Multi.new(), :legs_still_missing, fn _repo, changes ->
        locked = Journal.locked_row(changes)

        cond do
          not (is_nil(locked.security_amount) and is_nil(locked.settlement_amount) and
                   is_nil(locked.settlement_fx_rate)) ->
            {:error, :legs_stored}

          not same_leg_inputs?(locked, transaction) ->
            {:error, :inputs_changed}

          true ->
            {:ok, :missing}
        end
      end)

    write_update(actor, transaction, legs, [], still_without_legs)
  end

  # #1196: the fields the settlement backfill derives a row's legs from.
  @leg_inputs ~w(type date currency_code security_id gross_amount fees taxes quantity price)a

  defp same_leg_inputs?(%Transaction{} = locked, %Transaction{} = read) do
    Enum.all?(@leg_inputs, fn field ->
      case {Map.fetch!(locked, field), Map.fetch!(read, field)} do
        {%Decimal{} = now, %Decimal{} = then} -> Decimal.equal?(now, then)
        {now, then} -> now == then
      end
    end)
  end

  defp write_update(actor, transaction, attrs, opts, %Multi{} = precondition) do
    attrs = derive_settlement_fx_rate(attrs)

    # The changeset starts from the row as stored, re-read under its lock by
    # the journal step, never from the caller's earlier read (E25 S6, F49).
    # #1214: the accounts the edit moves the booking onto are locked first,
    # ahead of that row lock (`lock_moved_onto/2`). A precondition runs on
    # that locked row before the write (#1196).
    precondition
    |> Multi.update(:transaction, fn changes ->
      stored = Journal.locked_row(changes)
      depot = trade_booked_on_depot(stored, attrs)

      stored
      |> Transaction.changeset(put_depot_cash_account(attrs, depot))
      |> validate_booked_on_depot(depot)
      # ADR-0053, amendment of 2026-11-02 (#1371) and second one of
      # 2026-12-24 (#1669): an edit of a stored-cash trade's quantity, price,
      # fees or taxes states its cash, to the cent, and its settlement.
      |> StatedCash.validate(attrs, opts)
      |> follow_changed_leg(attrs)
      |> keep_split_facts()
      |> validate_cash_account_currency()
      # ADR-0015: a stored amount never changes its currency unsaid.
      |> StatedCash.validate_new_currency(attrs)
    end)
    |> Journal.record(actor,
      resource_type: "transaction",
      operation: :update,
      source: :transaction,
      before: transaction
    )
    |> Multi.prepend(lock_moved_onto(transaction, attrs))
    |> transact_update()
    |> transaction_write_result()
  end

  # The depot whose cash account an update books a buy or a sell to: the one
  # it moves the trade to, or the depot of a row of another kind it turns
  # into a trade. The trade then follows the rule a new one does
  # (`derive_linked_cash_account/1`). `nil` for another kind, for a depot
  # that does not exist, which the foreign key refuses, and for a stored
  # trade whose depot is left as it is: its account is left too, since the
  # importer stores the pair its file names.
  defp trade_booked_on_depot(%Transaction{} = row, attrs) do
    changeset = Ecto.Changeset.cast(row, attrs, [:type, :securities_account_id])
    depot_id = Ecto.Changeset.get_field(changeset, :securities_account_id)

    enters? =
      row.type not in ["buy", "sell"] or
        Ecto.Changeset.changed?(changeset, :securities_account_id)

    if enters? and is_integer(depot_id) and
         Ecto.Changeset.get_field(changeset, :type) in ["buy", "sell"],
       do: Repo.get(SecuritiesAccount, depot_id)
  end

  defp put_depot_cash_account(attrs, nil), do: attrs

  defp put_depot_cash_account(attrs, %SecuritiesAccount{cash_account_id: cash_account_id}) do
    if get_attr(attrs, :cash_account_id) in [nil, ""],
      do: put_attr(attrs, :cash_account_id, cash_account_id),
      else: attrs
  end

  defp validate_booked_on_depot(changeset, nil), do: changeset

  defp validate_booked_on_depot(changeset, %SecuritiesAccount{} = depot) do
    cond do
      Ecto.Changeset.get_field(changeset, :portfolio_id) != depot.portfolio_id ->
        Ecto.Changeset.add_error(changeset, :securities_account_id, @other_portfolio_depot)

      # An account that is no id or blank text names none to compare.
      changeset.errors[:cash_account_id] ->
        changeset

      Ecto.Changeset.get_field(changeset, :cash_account_id) != depot.cash_account_id ->
        Ecto.Changeset.add_error(changeset, :cash_account_id, @other_depot_account)

      true ->
        changeset
    end
  end

  # #1214: the cash accounts an edit moves its booking onto, read off the
  # caller's copy of the row, are key-share-locked in id order before the
  # booking's row lock: the order of the cash merge, which locks both
  # accounts and then their bookings (`Lifecycle.CashMerge`, ADR-0050 §10).
  # Taken after the row lock, as the foreign-key check takes it, the lock
  # closed a cycle with a merge of the booking's account into the new one.
  # A stale copy (the row moved since) misses an account the stored row does
  # not reference; the check after the row lock still locks it there
  # (`validate_cash_account_currency/1`), and the lock cycle that can close
  # then is answered by `transact_update/1`. A trade moved to another depot,
  # and another kind turned into a trade, moves onto its depot's account,
  # named or not.
  defp lock_moved_onto(%Transaction{} = read, attrs) do
    attrs = put_depot_cash_account(attrs, trade_booked_on_depot(read, attrs))
    referenced = [read.cash_account_id, read.counter_cash_account_id]

    moved_onto =
      read
      |> Ecto.Changeset.cast(attrs, [:cash_account_id, :counter_cash_account_id])
      |> then(fn changeset ->
        Enum.map(
          [:cash_account_id, :counter_cash_account_id],
          &Ecto.Changeset.get_field(changeset, &1)
        )
      end)
      |> Enum.filter(&(is_integer(&1) and &1 not in referenced))

    Multi.run(Multi.new(), :moved_onto_lock, fn _repo, _changes ->
      {:ok, locked_cash_account_currencies(moved_onto)}
    end)
  end

  # #1214: an update PostgreSQL aborted to break a lock cycle (40P01), or
  # whose lock wait reached the session's `lock_timeout`, wrote nothing and
  # answers `{:error, :raced}`: read the booking again and retry. Inside a
  # caller's own transaction the error is raised on, so the caller's whole
  # write rolls back (the import correction's confirm); that transaction is
  # aborted and can answer nothing else.
  defp transact_update(multi) do
    Repo.transaction(multi)
  rescue
    error in Postgrex.Error ->
      if lost_lock?(error) and not Repo.in_transaction?(),
        do: {:error, :raced},
        else: reraise(error, __STACKTRACE__)
  end

  defp lost_lock?(%Postgrex.Error{postgres: %{code: code}})
       when code in [:deadlock_detected, :lock_not_available],
       do: true

  defp lost_lock?(_error), do: false

  @doc """
  Deletes a transaction on behalf of `actor` (FR-28). The deletion is journaled
  with the full `before` snapshot so a removed booking stays traceable.
  """
  def delete_transaction(%Actor{} = actor, %Transaction{} = transaction) do
    Multi.new()
    |> Multi.delete(:transaction, transaction)
    |> Journal.record(actor,
      resource_type: "transaction",
      operation: :delete,
      source: :transaction,
      before: transaction
    )
    |> Repo.transaction()
    |> transaction_write_result()
  end

  # E25 S6 (#891), G07: the fields a split row may change outside the split
  # flow. Everything else on a stored split — its date, security, portfolio,
  # type, ratio — is a fact the split flow checked and fanned out.
  @split_editable_fields [:notes]

  defp keep_split_facts(%Ecto.Changeset{data: %Transaction{type: "split"}} = changeset) do
    changeset.changes
    |> Map.keys()
    |> Enum.reject(&(&1 in @split_editable_fields))
    |> Enum.reduce(changeset, fn field, acc ->
      Ecto.Changeset.add_error(
        acc,
        field,
        "is fixed on a booked split; only its note changes here. A wrong split is " <>
          "deleted whole (DELETE /api/v1/splits/:transaction_id, from any of its rows) " <>
          "and booked again (POST /api/v1/splits)",
        validation: :split_fact
      )
    end)
  end

  defp keep_split_facts(%Ecto.Changeset{} = changeset) do
    if Ecto.Changeset.get_change(changeset, :type) == "split" do
      Ecto.Changeset.add_error(
        changeset,
        :type,
        "cannot become split: a split is booked through the split flow " <>
          "(POST /api/v1/splits), never made from another booking",
        validation: :split_fact
      )
    else
      changeset
    end
  end

  defp transaction_write_result({:ok, %{transaction: transaction}}), do: {:ok, transaction}

  defp transaction_write_result({:error, :transaction, %Ecto.Changeset{} = changeset, _changes}),
    do: {:error, changeset}

  # The row was deleted before the write took its lock (E25 S6, F49).
  defp transaction_write_result({:error, {:journal_lock, _}, :not_found, _changes}),
    do: {:error, :not_found}

  # #1196: the row gained a leg, or its legs' inputs changed, after the
  # backfill read it.
  defp transaction_write_result({:error, :legs_still_missing, reason, _changes})
       when reason in [:legs_stored, :inputs_changed],
       do: {:error, reason}

  defp transaction_write_result({:error, :raced}), do: {:error, :raced}

  # Cross-record currency check (issue #343): a transaction is booked in
  # its cash account's currency, so its `currency_code` must equal the
  # linked cash account's currency and, for a `cash_transfer`, the counter
  # cash account's currency too. The cash account currencies are not on the
  # changeset, so they are loaded here (mirroring
  # `derive_linked_cash_account/1`) and handed to the pure validator on the
  # schema. This is validation only: no stored amount is FX-converted
  # (ADR-0007 FX derivation stays out of scope). A changeset that is
  # already invalid is left untouched so the currency error never masks a
  # more fundamental one.
  #
  # #922: it runs inside the write's transaction, and the currencies are
  # read under a key-share lock on the account rows, taken in id order, so
  # the check holds at commit. The identity-field freeze (ADR-0050 §11)
  # changes an account's currency under `FOR UPDATE` and counts committed
  # references only; the two locks conflict, so a currency change either
  # waits for this booking and is frozen by it, or this booking waits for
  # the change and checks the currency it committed. An unlocked read let a
  # booking pass on the old currency and commit after the change.
  #
  # Only the accounts the booking newly points to are locked (#922 closing
  # act). The ones an update's stored row already references are frozen by
  # that row, a committed reference the update holds under the journal
  # step's lock (ADR-0050 §11, §16 invariant 15), so their currency is read
  # without one. A key-share lock asked on them after that row lock closed a
  # cycle with the cash merge, which locks the accounts first and then their
  # bookings: a note edit deadlocked with a merge of its account (40P01).
  # The newly pointed-to accounts are locked before the row, from the
  # caller's copy of it (`lock_moved_onto/2`, #1214); here they are locked
  # again, which a transaction that holds the lock passes at once, and an
  # account a stale copy missed is locked after the row.
  defp validate_cash_account_currency(%Ecto.Changeset{valid?: false} = changeset),
    do: changeset

  defp validate_cash_account_currency(%Ecto.Changeset{data: %Transaction{} = stored} = changeset) do
    referenced = Enum.reject([stored.cash_account_id, stored.counter_cash_account_id], &is_nil/1)

    {held, new} =
      [:cash_account_id, :counter_cash_account_id]
      |> Enum.map(&Ecto.Changeset.get_field(changeset, &1))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()
      |> Enum.split_with(&(&1 in referenced))

    currencies = Map.merge(cash_account_currencies(held), locked_cash_account_currencies(new))

    Transaction.validate_cash_account_currency(
      changeset,
      currencies,
      security_currency(Ecto.Changeset.get_field(changeset, :security_id))
    )
  end

  # #1199: the currency the third-currency refusal reads beside the
  # account's. A security that does not exist is left to `assoc_constraint`.
  defp security_currency(nil), do: nil

  defp security_currency(security_id),
    do: Repo.one(from(s in Security, where: s.id == ^security_id, select: s.currency_code))

  defp cash_account_currencies([]), do: %{}

  defp cash_account_currencies(ids) do
    from(c in CashAccount, where: c.id in ^ids, select: {c.id, c.currency_code})
    |> Repo.all()
    |> Map.new()
  end

  @doc """
  The currencies of the cash accounts `ids` (`nil`s skipped), as
  `%{id => currency_code}`, read under a key-share lock taken in id order
  (#922): what a booking's same-currency check reads for the accounts it
  newly points to, inside its write's transaction, so the account's
  currency cannot change before the booking commits. The lock conflicts
  only with `FOR UPDATE` -- the identity-field freeze's and the hardened
  delete's -- never with a write of the account's other fields, and the
  order is the one the cash merge locks its two accounts in. Outside a
  transaction the lock ends with the statement. The importer's copy of the
  check reads through it too.
  """
  @spec locked_cash_account_currencies([integer() | nil]) :: %{integer() => String.t()}
  def locked_cash_account_currencies(ids) when is_list(ids) do
    ids
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> case do
      [] ->
        %{}

      present ->
        from(c in CashAccount,
          where: c.id in ^present,
          order_by: [asc: c.id],
          lock: "FOR KEY SHARE",
          select: {c.id, c.currency_code}
        )
        |> Repo.all()
        |> Map.new()
    end
  end

  # Cross-currency settlement (issue #388, ADR-0015): when the broker confirms
  # both legs (security-currency trade amount and settlement-currency cash
  # amount) but no explicit rate, derive the settlement FX rate as
  # settlement_amount / security_amount, the broker's actual rate. This is the
  # most accurate source; it is never a direct cross rate (it relates the two
  # amounts the broker already provided). An explicitly supplied rate wins.
  # Derivation runs at full Decimal precision; the 20,6 column stores it at the
  # column scale. Pure arithmetic — the reducer never looks a rate up.
  defp derive_settlement_fx_rate(attrs) do
    with nil <- decimal_attr(attrs, :settlement_fx_rate),
         %Decimal{} = security_amount <- decimal_attr(attrs, :security_amount),
         %Decimal{} = settlement_amount <- decimal_attr(attrs, :settlement_amount),
         false <- Decimal.equal?(security_amount, 0) do
      rate = settlement_amount |> Decimal.div(security_amount) |> Decimal.round(6)
      put_attr(attrs, :settlement_fx_rate, rate)
    else
      _no_derivation -> attrs
    end
  end

  # The same rate where an update changes one of the two amounts and names
  # neither the other nor a rate: the stored rate is the old pair's.
  defp follow_changed_leg(changeset, attrs) do
    legs = [:settlement_amount, :security_amount]

    with true <- Enum.any?(legs, &Ecto.Changeset.changed?(changeset, &1)),
         false <- stated_attr?(attrs, :settlement_fx_rate),
         [%Decimal{} = settlement, %Decimal{} = security] <-
           Enum.map(legs, &Ecto.Changeset.get_field(changeset, &1)),
         false <- Decimal.equal?(security, 0) do
      rate = settlement |> Decimal.div(security) |> Decimal.round(6)
      Ecto.Changeset.put_change(changeset, :settlement_fx_rate, rate)
    else
      _no_other_rate -> changeset
    end
  end

  defp stated_attr?(attrs, field),
    do: Map.has_key?(attrs, field) or Map.has_key?(attrs, Atom.to_string(field))

  defp decimal_attr(attrs, field) do
    case get_attr(attrs, field) do
      %Decimal{} = value -> value
      value when is_binary(value) -> parse_decimal(value)
      _other -> nil
    end
  end

  defp parse_decimal(value) do
    case Decimal.parse(value) do
      {decimal, ""} -> decimal
      _invalid -> nil
    end
  end

  defp maybe_derive_linked_cash_account(attrs) do
    case get_attr(attrs, :type) do
      type when type in ["buy", "sell"] -> derive_linked_cash_account(attrs)
      _other -> {:ok, attrs}
    end
  end

  @doc """
  Held quantities per `{securities_account, security}` of one portfolio,
  derived from the ledger (ADR-0004). Pass `as_of:` (a `%Date{}`) to project
  only transactions up to that date — the historical position set a depot
  snapshot marks (ADR-0027); omit it for the current holdings, the bookings
  dated up to today (`counts_as_of/2`).
  """
  def positions_for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    portfolio_id
    |> list_transactions_for_portfolio()
    |> counts_as_of(Keyword.get(opts, :as_of))
    |> Positions.calculate()
  end

  @doc """
  The "counts as of" cut (ADR-0004, amendments of 2026-12-03 and 2026-12-24;
  R-002, #1509, #1689):
  a booking counts from its date. Keeps the bookings dated on or before
  `as_of`, by default today (`Portfolixir.Clock.today/0`, the server's day
  in its configured time zone, UTC with `TZ` empty).

  Every current read of the ledger calls it — the cash balances, the
  positions, the holdings, the held set, the FIFO match, the cost lots, the
  booked prices of the price on a day (`Portfolixir.Ledger.PriceOnDay`),
  the tax staleness count, the income, costs and external-flows reports and
  the balances a merge preview states — and so does every read
  built on them (the valuation, the allocation, the risk lens, the policy
  findings). The performance walk applies a booking on its day and walks to
  today, so the total and the walk's end value agree by construction. A
  read that needs another day passes it.

  Takes a list of rows with a `date`, or a query over `Transaction` (its
  first binding), and returns the same kind: a filtered list, or the query
  with the bound in its `WHERE`, so a SQL read (the held set) takes the cut
  in the database.
  """
  @spec counts_as_of([%{date: Date.t()}] | Ecto.Queryable.t(), Date.t() | nil) ::
          [map()] | Ecto.Query.t()
  def counts_as_of(rows_or_query, as_of \\ nil)

  def counts_as_of(rows, as_of) when is_list(rows) do
    day = counting_day(as_of)
    Enum.filter(rows, &(Date.compare(&1.date, day) != :gt))
  end

  def counts_as_of(query, as_of) do
    day = counting_day(as_of)
    where(query, [t], t.date <= ^day)
  end

  @doc """
  The day `counts_as_of/2` cuts at: `as_of` when given, else today.
  """
  @spec counting_day(Date.t() | nil) :: Date.t()
  def counting_day(nil), do: Clock.today()
  def counting_day(%Date{} = as_of), do: as_of

  @doc """
  Currently held quantity per security, summed across every securities account
  of every portfolio.

  Derived on read from the transactions dated up to today (ADR-0004 and its
  amendment of 2026-12-03, `counts_as_of/2`) in one pass, so callers that
  need a global per-security view (e.g. the classification tree) avoid an
  N+1 query per node. Returns `%{security_id => Decimal}`; securities that net
  to zero are omitted by `Positions.calculate/1`.
  """
  def positions_by_security do
    list_transactions()
    |> counts_as_of()
    |> Positions.calculate()
    |> Enum.reduce(%{}, fn {{_account_id, security_id}, quantity}, acc ->
      Map.update(acc, security_id, quantity, &Decimal.add(&1, quantity))
    end)
  end

  @doc """
  Data-quality report of impossible negative holdings (#570).

  An imported history can leave a derived holding quantity below zero — an
  unmodeled corporate action or rename chain booked more units out of a
  depot than ever went in. Such positions are import debris to repair, not
  data to classify, so this report surfaces them instead of letting them
  flow silently into holdings, allocation and valuation.

  Returns `%{as_of, note, rows, totals}`: `rows` is every (depot, security)
  position with a negative derived quantity (depot and security names
  included, sorted by security name then depot name), and `totals` carries
  each listed security's total quantity across **all** depots — so
  transfer debris (negative in one depot, positive in another) is
  distinguishable from a truly negative total. Quantities are Decimals.
  There is no repair wizard beyond splits (ADR-0028); the UI links to the
  security's transactions instead.
  """
  def negative_holdings_report do
    rows =
      list_transactions()
      |> counts_as_of()
      |> Positions.calculate()
      |> Enum.group_by(
        fn {{_account_id, security_id}, _quantity} -> security_id end,
        fn {{account_id, _security_id}, quantity} -> {account_id, quantity} end
      )
      |> Enum.flat_map(&negative_rows_for_security/1)

    security_ids = rows |> Enum.map(& &1.security_id) |> Enum.uniq()
    securities = load_securities_by_id(security_ids)
    depots = securities_accounts_by_id(Enum.map(rows, & &1.securities_account_id))

    rows =
      rows
      |> Enum.map(fn row ->
        security = Map.get(securities, row.security_id)
        depot = Map.get(depots, row.securities_account_id)

        row
        |> Map.put(:security_name, security && security.name)
        |> Map.put(:isin, security && security.isin)
        |> Map.put(:depot_name, depot && depot.name)
        |> Map.put(:portfolio_id, depot && depot.portfolio_id)
      end)
      |> Enum.sort_by(&{&1.security_name, &1.depot_name})

    totals =
      rows
      |> Enum.map(&{&1.security_id, &1.security_name})
      |> Enum.uniq()
      |> Enum.map(fn {security_id, security_name} ->
        %{
          security_id: security_id,
          security_name: security_name,
          total_quantity: total_quantity_for(rows, security_id)
        }
      end)
      |> Enum.sort_by(& &1.security_name)

    %{
      as_of: Clock.today(),
      note:
        "Positions whose derived holding quantity is negative — import " <>
          "debris from unmodeled corporate actions, listed per depot with " <>
          "each security's total across all depots. Repair the security's " <>
          "transaction history; nothing is changed automatically.",
      rows: rows,
      totals: totals
    }
  end

  # Per-security fold: keeps the negative depot rows and remembers the total
  # across all depots so the report can show both.
  defp negative_rows_for_security({security_id, account_quantities}) do
    total =
      Enum.reduce(account_quantities, @zero, fn {_account_id, quantity}, acc ->
        Decimal.add(acc, quantity)
      end)

    account_quantities
    |> Enum.filter(fn {_account_id, quantity} -> Decimal.compare(quantity, @zero) == :lt end)
    |> Enum.map(fn {account_id, quantity} ->
      %{
        securities_account_id: account_id,
        security_id: security_id,
        quantity: quantity,
        total_quantity: total
      }
    end)
  end

  defp total_quantity_for(rows, security_id) do
    rows
    |> Enum.find(&(&1.security_id == security_id))
    |> Map.fetch!(:total_quantity)
  end

  defp load_securities_by_id([]), do: %{}

  defp load_securities_by_id(ids) do
    Repo.all(from(s in Portfolixir.Catalog.Security, where: s.id in ^ids))
    |> Map.new(&{&1.id, &1})
  end

  defp securities_accounts_by_id([]), do: %{}

  defp securities_accounts_by_id(ids) do
    Repo.all(from(a in SecuritiesAccount, where: a.id in ^Enum.uniq(ids)))
    |> Map.new(&{&1.id, &1})
  end

  defp ordered_transactions do
    from(transaction in Transaction,
      order_by: [desc: transaction.date, desc: transaction.id]
    )
  end

  defp derive_linked_cash_account(attrs) do
    with {:ok, securities_account_id} <- fetch_integer(attrs, :securities_account_id),
         %SecuritiesAccount{} = securities_account <-
           Repo.get(SecuritiesAccount, securities_account_id) do
      validate_selected_portfolio(attrs, securities_account)
    else
      # The changeset refuses a depot that is missing or no id.
      :missing -> {:ok, attrs}
      :invalid -> {:ok, attrs}
      nil -> {:error, invalid_transaction(attrs, :securities_account_id, @unknown_depot)}
    end
  end

  defp validate_selected_portfolio(attrs, securities_account) do
    case fetch_integer(attrs, :portfolio_id) do
      {:ok, portfolio_id} when portfolio_id != securities_account.portfolio_id ->
        {:error, invalid_transaction(attrs, :securities_account_id, @other_portfolio_depot)}

      _portfolio_ok ->
        validate_selected_cash_account(attrs, securities_account)
    end
  end

  defp validate_selected_cash_account(attrs, securities_account) do
    case fetch_integer(attrs, :cash_account_id) do
      {:ok, cash_account_id} when cash_account_id != securities_account.cash_account_id ->
        {:error, invalid_transaction(attrs, :cash_account_id, @other_depot_account)}

      # The depot's account, or the value left as sent: one that is no id is
      # the changeset's to refuse, never a reason to book on the depot's.
      _none_matching_or_no_id ->
        {:ok, put_depot_cash_account(attrs, securities_account)}
    end
  end

  defp invalid_transaction(attrs, field, message) do
    %Transaction{}
    |> Transaction.changeset(attrs)
    |> Ecto.Changeset.add_error(field, message)
    |> leave_account_to_depot()
    |> Map.put(:action, :insert)
  end

  # A trade takes its cash account from its depot, so while the depot is the
  # one refused, an account the caller left out is no error of its own:
  # "can't be blank" would ask for the field a trade leaves out.
  defp leave_account_to_depot(%Ecto.Changeset{errors: errors} = changeset) do
    if Ecto.Changeset.get_field(changeset, :type) in ["buy", "sell"] and
         Keyword.has_key?(errors, :securities_account_id) do
      %{changeset | errors: Enum.reject(errors, &blank_account?/1)}
    else
      changeset
    end
  end

  defp blank_account?({:cash_account_id, {_message, opts}}), do: opts[:validation] == :required
  defp blank_account?(_error), do: false

  defp fetch_integer(attrs, field) do
    value = get_attr(attrs, field)

    cond do
      is_integer(value) ->
        {:ok, value}

      is_binary(value) ->
        case Integer.parse(value) do
          {integer, ""} -> {:ok, integer}
          _invalid -> :invalid
        end

      is_nil(value) ->
        :missing

      true ->
        :invalid
    end
  end

  defp get_attr(attrs, field) do
    Map.get(attrs, field) || Map.get(attrs, Atom.to_string(field))
  end

  defp put_attr(attrs, field, value) do
    if Enum.any?(Map.keys(attrs), &is_binary/1) do
      Map.put(attrs, Atom.to_string(field), value)
    else
      Map.put(attrs, field, value)
    end
  end
end
