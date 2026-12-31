defmodule Portfolixir.Portfolios.Valuation do
  @moduledoc """
  Read-time market valuation of a portfolio.

  Prices each currently held position at its price on today, converts it
  into the portfolio's `base_currency_code` (see `Portfolixir.Fx`), sums the
  valued positions into a total, and reports each valued position's share
  (weight) of that total.

  Nothing is stored: like holdings and FIFO trades, the valuation is derived
  from transactions, quote history, and exchange rates on read (see ADR-0004,
  ADR-0007).

  The price on today is ADR-0010's one rule (the amendment of 2026-12-03,
  `Portfolixir.Ledger.PriceOnDay`), the rule the performance walk reads for
  each walked day: the newest observation dated up to today wins — a stored
  close above 0, a priced buy or sell, or a priced delivery where nothing
  priced the security before it (or a retired one's close has no later
  close) — and on one day a close wins over a booking's price. A buy, a
  sell or a delivery is a price observation (Portfolio Performance seeds
  prices from bookings the same way); a position priced by one carries
  `price_source: :trade` and is counted in `trade_priced_count` so the UI
  can flag the value. The bookings are deliberately the whole instance's
  (#406): the portfolio totals and the security detail resolve prices with
  the same semantics, so the two surfaces can never disagree about whether
  a price exists. The walk reads the walked portfolio's own (the
  amendment's point 3).

  A held position is reported as unvalued only when nothing prices it
  **or** no exchange-rate path to the base currency exists, so a
  missing price or rate never silently distorts the total or the weights.
  Each position says which of the two it is (#406, owner decision
  2026-07-31): `unvalued_reason` is `:no_price` when no price resolves at
  all, and `:missing_fx` when a native price exists (kept in `latest_price`
  with its `price_currency`) but no stored FX path reaches the base
  currency — such positions count as NOT valued in base-currency totals.

  ## One pricing pass per read (ADR-0035)

  Every read here takes an optional `:pricing_context`
  (`Portfolixir.Portfolios.PricingContext`): the securities, newest adjusted
  closes, prices on today, EUR-hub rates, positions and cash balances the read
  needs, loaded once in a handful of batched queries. A caller that computes a
  total and its allocation — the dashboard's async block, the Wealth page —
  supplies one context for both instead of paying for the same lookups twice.

  Passing nothing builds a context for that call alone, which is the previous
  behaviour: the results are Decimal-identical either way, and a security or
  currency a supplied context does not cover falls back to the per-row lookup
  rather than being read as "no price" or "no rate".
  """

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Composition
  alias Portfolixir.Portfolios.PricingContext

  @zero Decimal.new("0")
  @hub "EUR"

  @doc """
  Holdings and EUR-hub market value per security across **all** portfolios.

  Computes the global per-security quantity and its current market value once
  (a single ledger read plus the shared quote/trade-price/FX path), so a view
  that joins valuation onto a security tree never queries per node. Each
  security id maps to `%{quantity: Decimal, market_value: Decimal | nil,
  valued: boolean, latest_price: Decimal | nil, price_currency: String.t()
  | nil, price_source: :quote | :trade | nil, unvalued_reason: :no_price |
  :missing_fx | nil}`; `market_value` is `nil` (and `valued` false) when the
  security has neither a quote nor a trade price (`unvalued_reason:
  :no_price`), or no exchange-rate path to the EUR hub (`:missing_fx`, with
  the native price kept so callers can show it). Securities not currently
  held are absent from the map.

  Options:
    * `:prices` – (for tests) `%{security_id => Decimal}` native price
      overrides; missing securities fall back to
      `Catalog.Quotes.adjusted_latest/1` (split-adjusted display basis,
      ADR-0028 §2).
    * `:pricing_context` – a `Portfolixir.Portfolios.PricingContext` shared
      with the rest of this read (ADR-0035); built internally when omitted.
  """
  def holdings_by_security(opts \\ []) do
    prices = Keyword.get(opts, :prices, %{})
    positions = Ledger.positions_by_security()

    context =
      PricingContext.fetch(opts, fn -> PricingContext.for_securities(Map.keys(positions)) end)

    Map.new(positions, fn {security_id, quantity} ->
      {security_id, value_security(security_id, quantity, prices, context)}
    end)
  end

  @doc """
  Holdings and EUR-hub market value per security **within a bucket view**
  (#1091's screen half, Sprint 19 pick J10 A): the classification tree's
  "Positions" and "Value" under a view.

  It is `for_view/2`'s valuation, grouped by security, in
  `holdings_by_security/1`'s shape, so a tree that joins it onto its rows
  reads the positions the view valuation narrows to (ADR-0018), valued
  exactly as the view's total values them. A security held in several of the
  view's accounts is one entry: its quantities and its EUR values summed,
  the value `nil` (and `valued` false) when any of its positions is unvalued
  -- never a smaller sum presented as the whole. The price fields are the
  first position's, which every position of one security shares. A security
  the view holds none of is absent, as an unheld one is from
  `holdings_by_security/1`.

  Returns `{:ok, %{holdings: map, matches_no_accounts: boolean}}` --
  `matches_no_accounts` is the view valuation's own flag, so a view whose
  buckets match no account can say so where its figures are read -- or
  `{:error, :view_not_found}` for a view that is gone. Options as
  `for_view/2`.
  """
  def holdings_by_security_for_view(view_id, opts \\ []) when is_integer(view_id) do
    with %{positions: positions, matches_no_accounts: matches_none?} <- for_view(view_id, opts) do
      holdings =
        positions
        |> Enum.group_by(& &1.security_id)
        |> Map.new(fn {security_id, [first | _] = rows} ->
          {security_id, security_holding(first, rows)}
        end)

      {:ok, %{holdings: holdings, matches_no_accounts: matches_none?}}
    end
  end

  defp security_holding(first, rows) do
    valued? = Enum.all?(rows, & &1.valued)

    %{
      quantity: Enum.reduce(rows, @zero, &Decimal.add(&2, &1.quantity)),
      market_value: if(valued?, do: Enum.reduce(rows, @zero, &Decimal.add(&2, &1.market_value))),
      valued: valued?,
      latest_price: first.latest_price,
      price_currency: first.price_currency,
      price_source: first.price_source,
      price_date: first.price_date,
      unvalued_reason: Enum.find_value(rows, & &1.unvalued_reason)
    }
  end

  @doc """
  Self-describing wrapper over `holdings_by_security/1` for the JSON API and MCP.

  Returns the global per-security valuation as a flat list sorted by
  `security_id` (each row keeps `security_id`, `quantity`, `market_value` and
  the `valued` flag), wrapped with the fixed hub `currency` (`"EUR"`), an
  `as_of` read date and a `note`. The map-keyed `holdings_by_security/1` stays
  the LiveView contract; this shape is what crosses the API boundary.

  `as_of` is the read date (`Portfolixir.Clock.today/0`): the valuation is derived on
  read from the latest quote/trade price and FX rate, so there is no single
  stored snapshot date to report.

  Options are forwarded to `holdings_by_security/1` (e.g. `:prices` for tests).
  """
  def holdings_by_security_report(opts \\ []) do
    holdings =
      opts
      |> holdings_by_security()
      |> Enum.map(fn {security_id, valuation} ->
        Map.put(valuation, :security_id, security_id)
      end)
      |> Enum.sort_by(& &1.security_id)

    %{currency: @hub, as_of: Clock.today(), note: report_note(), holdings: holdings}
  end

  @doc """
  The price every held position of `security_ids` is valued at, by the rule
  the totals use (#1316, #1332; ADR-0010's amendments of 2026-06-10 and
  2026-12-03): the price on today (`Portfolixir.Ledger.PriceOnDay`), from
  the whole instance's bookings, else none.

  Returns `%{security_id => %{price: Decimal | nil, price_source: :quote |
  :trade | nil, price_date: Date.t() | nil}}`, with `price` in the
  **security's own currency** — the currency the holdings reads state their
  figures in. A trade booked in another currency is converted at the latest
  stored rate; with no rate path the price is `nil`, as no value can be
  stated in the security's currency, while `price_source` still names the
  trade. The holdings reads (`Portfolixir.Ledger.holdings_for_portfolio/2`
  and `holdings_for_security/2`) price their rows through this, so a row and
  the total it adds into are priced by one function (`price_for/4`).

  Options: `:prices` (for tests, `%{security_id => Decimal}` native quote
  overrides, as `for_portfolio/2` takes them) and `:pricing_context`. There
  is no switch to price by quotes alone: the per-category result
  (`Portfolixir.Portfolios.CategoryResult`), the last read that did, reads
  this rule too since #1368, so no surface prices a position two ways.
  """
  def price_points(security_ids, opts \\ []) when is_list(security_ids) do
    prices = Keyword.get(opts, :prices, %{})
    security_ids = Enum.uniq(security_ids)

    context =
      PricingContext.fetch(opts, fn -> PricingContext.for_securities(security_ids) end)

    Map.new(security_ids, fn security_id ->
      security = security(context, security_id)
      security_currency = security && security.currency_code

      {price, price_currency, price_source} =
        price_for(security_id, prices, context, security_currency)

      {security_id,
       %{
         price: in_security_currency(price, price_currency, security_currency, context),
         price_source: price_source,
         price_date: price_date(security_id, price_source, context)
       }}
    end)
  end

  defp in_security_currency(nil, _from, _to, _context), do: nil
  defp in_security_currency(price, same, same, _context), do: price
  defp in_security_currency(price, _from, nil, _context), do: price

  defp in_security_currency(price, from, to, context) when is_binary(from) do
    case PricingContext.convert(context, price, from, to) do
      {:ok, converted} -> converted
      {:error, _reason} -> nil
    end
  end

  defp in_security_currency(_price, _from, _to, _context), do: nil

  @doc """
  The global valuation status of one security (#406).

  Resolves the price with exactly the semantics the portfolio totals use
  (the price on today, from the whole instance's bookings) and reports whether
  a stored FX path reaches every given base currency — pass the base
  currencies of the portfolios actually holding the security (review fix: a
  USD-base portfolio counts a USD position without any stored rate, so
  checking only the EUR hub could contradict that portfolio's totals). The
  default is the EUR hub. Powers the security detail's "counted in totals?"
  status line, so the detail and the portfolio totals can never disagree.

  Returns `%{latest_price: Decimal | nil, price_currency: String.t() | nil,
  price_source: :quote | :trade | nil, price_date: Date.t() | nil,
  valued: boolean, unvalued_reason: :no_price | :missing_fx | nil,
  missing_rate_currencies: [String.t()]}` — `missing_rate_currencies` lists
  the bases the known price cannot be converted into.

  Takes the same optional `:pricing_context` as the other reads (ADR-0035).
  """
  def security_status(security_id, bases \\ [@hub], opts \\ []) when is_integer(security_id) do
    bases = if bases == [], do: [@hub], else: bases

    context =
      PricingContext.fetch(opts, fn -> PricingContext.for_securities([security_id], bases) end)

    security = security(context, security_id)
    security_currency = security && security.currency_code

    {price, price_currency, price_source} =
      price_for(security_id, %{}, context, security_currency)

    # Quantity 1: only the convertibility of the price matters here.
    conversions =
      Enum.map(bases, fn base ->
        {base, market_value(Decimal.new("1"), price, price_currency, base, context)}
      end)

    missing_rate_currencies =
      for {base, {_value, false, :missing_fx}} <- conversions, do: base

    valued? = Enum.all?(conversions, fn {_base, {_value, valued?, _reason}} -> valued? end)

    unvalued_reason =
      cond do
        valued? -> nil
        is_nil(price) -> :no_price
        true -> :missing_fx
      end

    %{
      latest_price: price,
      price_currency: price_currency,
      price_source: price_source,
      price_date: price_date(security_id, price_source, context),
      valued: valued?,
      unvalued_reason: unvalued_reason,
      missing_rate_currencies: missing_rate_currencies
    }
  end

  # The date of the observation the price came from. A `:prices` override
  # (tests) stands for a quote and carries the newest close's date.
  defp price_date(_security_id, nil, _context), do: nil

  defp price_date(security_id, source, context) do
    case price_on_today(context, security_id) do
      %{price_source: ^source, date: %Date{} = date} -> date
      _other -> quote_date(security_id, source, context)
    end
  end

  defp quote_date(security_id, :quote, context) do
    case quote_row(context, security_id) do
      %{date: %Date{} = date} -> date
      _ -> nil
    end
  end

  defp quote_date(_security_id, _source, _context), do: nil

  defp report_note do
    "Each held security's global quantity and market value converted to the " <>
      "EUR hub at the latest stored rate; valued is false when a quote, trade " <>
      "price or rate path to EUR is missing — unvalued_reason says which " <>
      "(no_price: nothing resolves; missing_fx: latest_price/price_currency " <>
      "are known but no stored rate path reaches EUR)."
  end

  defp value_security(security_id, quantity, prices, context) do
    security = security(context, security_id)
    security_currency = security && security.currency_code

    {price, price_currency, price_source} =
      price_for(security_id, prices, context, security_currency)

    {market_value, valued?, unvalued_reason} =
      market_value(quantity, price, price_currency, @hub, context)

    %{
      quantity: quantity,
      market_value: market_value,
      valued: valued?,
      latest_price: price,
      price_currency: price_currency,
      price_source: price_source,
      price_date: price_date(security_id, price_source, context),
      unvalued_reason: unvalued_reason
    }
  end

  @doc """
  Returns the live valuation for one portfolio, in the portfolio base currency.

  Options:
    * `:prices` – (for tests) `%{security_id => Decimal}` native prices;
      missing securities fall back to `Catalog.Quotes.adjusted_latest/1`
      (split-adjusted display basis, ADR-0028 §2).
    * `:base_currency` – overrides the portfolio's base currency.
    * `:pricing_context` – a `Portfolixir.Portfolios.PricingContext` shared
      with the rest of this read (ADR-0035); built internally when omitted.
  """
  def for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    # `:view` (a view id) scopes the result to the holdings matching that view.
    # No view -> `:unscoped` -> every check passes -> byte-identical output (#444).
    # A vanished view degrades to `{:error, :view_not_found}` (fix round)
    # instead of raising into an async render or API request.
    case Buckets.load_scope(portfolio_id, Keyword.get(opts, :view)) do
      {:error, :view_not_found} = error -> error
      scope -> for_portfolio_scoped(portfolio_id, scope, opts)
    end
  end

  defp for_portfolio_scoped(portfolio_id, scope, opts) do
    prices = Keyword.get(opts, :prices, %{})

    base_currency =
      Keyword.get_lazy(opts, :base_currency, fn -> base_currency_for(portfolio_id) end)

    # One pricing pass (ADR-0035): the securities, closes, prices on today
    # from the whole instance's bookings (#406 — a holding whose only priced
    # trade lives in another portfolio is valued here too) and hub rates this
    # read needs, loaded once. A caller
    # that also computes this portfolio's allocation supplies the same context.
    context =
      PricingContext.fetch(opts, fn ->
        PricingContext.for_portfolio(portfolio_id, base_currency)
      end)

    positions =
      portfolio_id
      |> positions_for_portfolio(context)
      |> Enum.filter(fn {{securities_account_id, security_id}, _quantity} ->
        Buckets.position_in_scope?(scope, securities_account_id, security_id)
      end)
      |> Enum.map(fn {{securities_account_id, security_id}, quantity} ->
        build_position(
          securities_account_id,
          security_id,
          quantity,
          prices,
          context,
          base_currency
        )
      end)

    total = total_value(positions)

    positions =
      positions
      |> Enum.map(&put_weight(&1, total))
      |> Enum.sort_by(& &1.security_id)

    cash = cash_for(portfolio_id, base_currency, scope, context)
    total_with_cash = Decimal.add(total, cash.total)

    %{
      portfolio_id: portfolio_id,
      base_currency: base_currency,
      total_value: total,
      total_cash: cash.total,
      counting_cash: cash.counting_total,
      total_with_cash: total_with_cash,
      cash_quote: cash_quote(cash.counting_total, Decimal.add(total, cash.counting_total)),
      cash_balances: cash.balances,
      positions: positions,
      unvalued_count: Enum.count(positions, &(not &1.valued)),
      unvalued_cash_count: unvalued_cash_count(cash.balances),
      trade_priced_count: Enum.count(positions, &(&1.price_source == :trade)),
      stale_priced_count: stale_priced_count(positions),
      newest_quote_date: newest_quote_date(positions)
    }
  end

  @doc """
  Returns the live valuation of a bucket **view across all portfolios**
  (ADR-0024), in `:base_currency` (default the EUR hub).

  A view is a global filter over buckets, so its account universe spans every
  portfolio. Portfolios partition the accounts, so iterating each portfolio's
  single-count position universe under one instance-wide scope
  (`Portfolixir.Buckets.load_global_scope/1`) values the deduplicated union of
  the view's accounts — an account tagged into several included buckets counts
  once, by construction. The price on today (from the **whole instance's**
  bookings, #406) and the EUR-hub FX path are exactly `for_portfolio/2`'s, so
  a quote-less security is valued — or reported unvalued — exactly as in the
  portfolio's own valuation.

  With `view_id == nil` the result is the "everything" scope: the unscoped
  union over all portfolios, Decimal-equal to summing the unscoped
  `for_portfolio/2` totals. A vanished `view_id` returns
  `{:error, :view_not_found}` (fix round) instead of raising.

  The result mirrors `for_portfolio/2` with `view_id` in place of
  `portfolio_id`, plus `overlap` (`Portfolixir.Buckets.scope_overlap/1`): which
  depots/cash accounts carry more than one of the view's included buckets —
  data for UI badges, not a correction (the totals are already deduplicated) —
  and `by_asset_class`, what the total with cash consists of
  (`Portfolixir.Portfolios.Composition`; ADR-0062, amendment of 2026-12-31).

  Options:
    * `:prices` – (for tests) `%{security_id => Decimal}` native prices;
      missing securities fall back to `Catalog.Quotes.adjusted_latest/1`
      (split-adjusted display basis, ADR-0028 §2).
    * `:base_currency` – overrides the EUR-hub default.
    * `:pricing_context` – a `Portfolixir.Portfolios.PricingContext` shared
      with the rest of this read (ADR-0035); built internally when omitted.
  """
  def for_view(view_id, opts \\ []) when is_integer(view_id) or is_nil(view_id) do
    case Buckets.load_global_scope(view_id) do
      {:error, :view_not_found} = error -> error
      scope -> for_view_scoped(view_id, scope, opts)
    end
  end

  defp for_view_scoped(view_id, scope, opts) do
    prices = Keyword.get(opts, :prices, %{})
    base_currency = Keyword.get(opts, :base_currency, @hub)

    # One pricing pass across the whole portfolio loop (ADR-0035). The
    # instance-wide bookings (#406) its prices read keep `for_view(nil)` Decimal-equal
    # to the sum of the unscoped `for_portfolio/2` totals even for quote-less
    # securities held in one portfolio but traded only in another.
    context =
      PricingContext.fetch(opts, fn -> PricingContext.for_all_portfolios(base_currency) end)

    positions =
      Portfolios.list_portfolios()
      |> Enum.flat_map(fn portfolio ->
        portfolio.id
        |> positions_for_portfolio(context)
        |> Enum.filter(fn {{securities_account_id, security_id}, _quantity} ->
          Buckets.position_in_scope?(scope, securities_account_id, security_id)
        end)
        |> Enum.map(fn {{securities_account_id, security_id}, quantity} ->
          build_position(
            securities_account_id,
            security_id,
            quantity,
            prices,
            context,
            base_currency
          )
        end)
      end)

    total = total_value(positions)

    positions =
      positions
      |> Enum.map(&put_weight(&1, total))
      |> Enum.sort_by(&{&1.security_id, &1.securities_account_id})

    cash =
      cash_summary(
        cash_accounts(context, :all),
        cash_balances(context, :all),
        base_currency,
        scope,
        context
      )

    total_with_cash = Decimal.add(total, cash.total)

    %{
      view_id: view_id,
      base_currency: base_currency,
      total_value: total,
      total_cash: cash.total,
      counting_cash: cash.counting_total,
      total_with_cash: total_with_cash,
      cash_quote: cash_quote(cash.counting_total, Decimal.add(total, cash.counting_total)),
      cash_balances: cash.balances,
      positions: positions,
      unvalued_count: Enum.count(positions, &(not &1.valued)),
      unvalued_cash_count: unvalued_cash_count(cash.balances),
      trade_priced_count: Enum.count(positions, &(&1.price_source == :trade)),
      stale_priced_count: stale_priced_count(positions),
      newest_quote_date: newest_quote_date(positions),
      by_asset_class: Composition.by_asset_class(positions, cash.total, total_with_cash),
      overlap: Buckets.scope_overlap(scope),
      # "Matches no accounts" hint data (fix round): a view whose resolution
      # matches nothing should say so instead of showing a silent 0 total.
      matches_no_accounts: not Buckets.scope_matches_any_account?(scope)
    }
  end

  # Cash as a share of the whole portfolio, the "Cashquote". Only deployable
  # cash enters the quote (free_cash accounts with a non-negative balance, FR6) —
  # numerator and denominator are computed as if the other accounts did not
  # exist, so a reserve account or a drawn credit line never inflates the
  # private quote (see ADR-0009). Reported alongside the totals so callers do
  # not have to divide themselves; `0` when there is nothing to value yet.
  defp cash_quote(%Decimal{} = counting_cash, %Decimal{} = counting_total) do
    if Decimal.equal?(counting_total, @zero) do
      @zero
    else
      Decimal.div(counting_cash, counting_total)
    end
  end

  # Per-account cash balances (in account currency) plus their sum converted to
  # the portfolio base currency. An account whose currency has no rate path to
  # the base is reported unvalued and left out of `total_cash`, mirroring how
  # unpriceable positions are handled. `total` spans all valued accounts (so a
  # drawn credit line's negative balance still reduces net worth, FR7);
  # `counting_total` is the deployable cash only (FR6).
  defp cash_for(portfolio_id, base_currency, scope, context) do
    balances = cash_balances(context, portfolio_id)
    accounts = cash_accounts(context, portfolio_id)
    cash_summary(accounts, balances, base_currency, scope, context)
  end

  defp cash_summary(accounts, balances, base_currency, scope, context) do
    entries =
      accounts
      |> Enum.filter(&Buckets.cash_in_scope?(scope, &1.id))
      |> Enum.map(fn account ->
        balance = Map.get(balances, account.id, @zero)

        {base_value, valued?} =
          convert_cash(balance, account.currency_code, base_currency, context)

        %{
          cash_account_id: account.id,
          name: account.name,
          currency: account.currency_code,
          balance: balance,
          base_value: base_value,
          valued: valued?,
          liquidity_role: account.liquidity_role,
          deployable: deployable?(account.liquidity_role, balance)
        }
      end)
      |> Enum.sort_by(& &1.cash_account_id)

    valued = Enum.filter(entries, & &1.valued)
    total = sum_base_values(valued)
    counting_total = valued |> Enum.filter(& &1.deployable) |> sum_base_values()

    %{balances: entries, total: total, counting_total: counting_total}
  end

  # #1081 (D-3): the cash accounts in scope the totals leave out — no rate
  # path to the base currency and a non-zero balance, an overdrawn one
  # included. An empty account leaves nothing out of the total, as the
  # performance walk counts it (#1055), so it is not counted, though
  # `cash_balances` still lists it with `valued: false`. The screens that
  # name these accounts select them by this same rule, and a test holds the
  # two to the same count. A count, not a valuation: nothing here changes
  # what is valued or summed.
  defp unvalued_cash_count(balances) do
    Enum.count(balances, &(not &1.valued and not Decimal.equal?(&1.balance, @zero)))
  end

  # FR6/FR7: deployable cash is genuine spendable cash only. A `free_cash`
  # account counts when its balance is non-negative; an overdrawn `free_cash`
  # account contributes nothing to deployable cash. `credit_line` never counts
  # (type beats sign — even a positive balance is not free cash, and a drawn
  # negative balance is a liability, not headroom). `reserve` is excluded.
  defp deployable?("free_cash", %Decimal{} = balance),
    do: Decimal.compare(balance, @zero) != :lt

  defp deployable?(_role, _balance), do: false

  defp sum_base_values(entries) do
    Enum.reduce(entries, @zero, fn entry, acc -> Decimal.add(acc, entry.base_value) end)
  end

  defp convert_cash(%Decimal{} = balance, from, base, context)
       when is_binary(from) and is_binary(base) do
    case PricingContext.convert(context, balance, from, base) do
      {:ok, converted} -> {converted, true}
      {:error, _reason} -> {nil, false}
    end
  end

  defp convert_cash(_balance, _from, _base, _context), do: {nil, false}

  defp build_position(
         securities_account_id,
         security_id,
         quantity,
         prices,
         context,
         base_currency
       ) do
    security = security(context, security_id)
    security_currency = security && security.currency_code

    {price, price_currency, price_source} =
      price_for(security_id, prices, context, security_currency)

    {market_value, valued?, unvalued_reason} =
      market_value(quantity, price, price_currency, base_currency, context)

    %{
      securities_account_id: securities_account_id,
      security_id: security_id,
      security_name: security && security.name,
      # The catalog's retired flag rides along so the stale-quote count can
      # leave a retired holding out: its listing ended, the stale close is
      # expected, and the walk already stops measuring it (#610).
      retired: security != nil and security.is_retired == true,
      asset_class: security && Security.effective_asset_class(security),
      security_currency: security_currency,
      quantity: quantity,
      latest_price: price,
      price_currency: price_currency,
      price_source: price_source,
      price_date: price_date(security_id, price_source, context),
      market_value: market_value,
      weight: nil,
      valued: valued?,
      unvalued_reason: unvalued_reason
    }
  end

  # #779 / #610 (Sprint 11 Lane X): the held positions whose quote is older
  # than the data-quality staleness threshold — the one day count the
  # securities page's "No quote in N days" filter states (DataQuality), not a
  # second horizon. Trade-priced positions are `trade_priced_count`'s and are
  # not counted twice; the operator's remedy is the `is_retired` flag the
  # walk keys on, or a quote sync — and a retired holding is therefore not
  # counted (closing-act finding: the remedy must clear the finding).
  defp stale_priced_count(positions) do
    today = Portfolixir.Clock.today()
    Enum.count(positions, &stale_quote?(&1, today))
  end

  # The freshness read (#798; EXPERIENCE.md → State Patterns → stale data):
  # the newest stored quote date across the quoted positions — the date the
  # Overview's freshness cell shows — or nil when no held position is
  # quote-priced. A retired holding is left out for the reason it leaves the
  # stale count: its stopped feed is expected, not a freshness fact.
  defp newest_quote_date(positions) do
    positions
    |> Enum.reject(&Map.get(&1, :retired, false))
    |> Enum.filter(&match?(%{price_source: :quote, price_date: %Date{}}, &1))
    |> Enum.map(& &1.price_date)
    |> Enum.max(Date, fn -> nil end)
  end

  defp stale_quote?(%{retired: true}, _today), do: false

  defp stale_quote?(%{price_source: :quote, price_date: %Date{} = date}, today),
    do: Date.diff(today, date) > DataQuality.stale_days()

  defp stale_quote?(_position, _today), do: false

  defp market_value(quantity, %Decimal{} = price, from, base, context)
       when is_binary(from) and is_binary(base) do
    native = Decimal.mult(quantity, price)

    case PricingContext.convert(context, native, from, base) do
      {:ok, converted} -> {converted, true, nil}
      {:error, _reason} -> {nil, false, :missing_fx}
    end
  end

  # No resolvable price at all — distinct from a priced position that only
  # lacks a rate path (#406). A resolved price with a nil currency cannot be
  # converted either; it is reported as :missing_fx because a price exists.
  defp market_value(_quantity, nil, _from, _base, _context), do: {nil, false, :no_price}
  defp market_value(_quantity, _price, _from, _base, _context), do: {nil, false, :missing_fx}

  # Price resolution: an explicit test override, else the price on today
  # (ADR-0010's amendment of 2026-12-03, `Portfolixir.Ledger.PriceOnDay`),
  # each with the currency the price is denominated in.
  defp price_for(security_id, prices, context, security_currency) do
    override_price(security_id, prices, security_currency) ||
      observed_price(security_id, context) ||
      {nil, security_currency, nil}
  end

  defp override_price(security_id, prices, security_currency) do
    case Map.get(prices, security_id) do
      %Decimal{} = price -> {price, security_currency, :quote}
      _ -> nil
    end
  end

  # The newest observation dated up to today, from the whole instance's
  # bookings (#406), in the current display basis (ADR-0028 §2): a raw
  # close or booked price from before a split's effective date is divided
  # by the cumulative later ratio, so it never prices the post-split
  # quantity at the unsplit value.
  defp observed_price(security_id, context) do
    case price_on_today(context, security_id) do
      %{close: %Decimal{} = close, currency: currency, price_source: source} ->
        {close, currency, source}

      nil ->
        nil
    end
  end

  # Preloaded like the quotes (ADR-0035): outside the context's coverage the
  # price on today is read for that security alone.
  defp price_on_today(context, security_id) do
    case PricingContext.price(context, security_id) do
      {:ok, price} -> price
      :miss -> Map.get(PriceOnDay.on_day([security_id], Clock.today(), :instance), security_id)
    end
  end

  # Preloaded market data is authoritative only for what the context actually
  # asked for (ADR-0035 hard requirement 4): outside its coverage the original
  # per-row lookup answers, so an absent key can never be read as "no quote"
  # or "no such security" when one exists.
  defp security(context, security_id) do
    case PricingContext.security(context, security_id) do
      {:ok, security} -> security
      :miss -> Catalog.get_security(security_id)
    end
  end

  defp quote_row(context, security_id) do
    case PricingContext.quote_row(context, security_id) do
      {:ok, row} -> row
      :miss -> Quotes.adjusted_latest(security_id)
    end
  end

  defp positions_for_portfolio(portfolio_id, context) do
    case PricingContext.positions(context, portfolio_id) do
      {:ok, positions} -> positions
      :miss -> Ledger.positions_for_portfolio(portfolio_id)
    end
  end

  defp cash_accounts(context, :all) do
    case PricingContext.cash_accounts(context, :all) do
      {:ok, accounts} -> accounts
      :miss -> Portfolios.list_cash_accounts()
    end
  end

  defp cash_accounts(context, portfolio_id) do
    case PricingContext.cash_accounts(context, portfolio_id) do
      {:ok, accounts} -> accounts
      :miss -> Portfolios.list_cash_accounts_for_portfolio(portfolio_id)
    end
  end

  defp cash_balances(context, :all) do
    case PricingContext.cash_balances(context, :all) do
      {:ok, balances} -> balances
      :miss -> Ledger.cash_balances()
    end
  end

  defp cash_balances(context, portfolio_id) do
    case PricingContext.cash_balances(context, portfolio_id) do
      {:ok, balances} -> balances
      :miss -> Ledger.cash_balances(portfolio_id: portfolio_id)
    end
  end

  defp base_currency_for(portfolio_id) do
    case Portfolios.get_portfolio(portfolio_id) do
      %{base_currency_code: code} -> code
      _ -> nil
    end
  end

  defp total_value(positions) do
    positions
    |> Enum.filter(& &1.valued)
    |> Enum.reduce(@zero, fn position, acc -> Decimal.add(acc, position.market_value) end)
  end

  defp put_weight(%{valued: false} = position, _total), do: position

  defp put_weight(%{valued: true} = position, total) do
    weight =
      if Decimal.equal?(total, @zero) do
        @zero
      else
        Decimal.div(position.market_value, total)
      end

    %{position | weight: weight}
  end
end
