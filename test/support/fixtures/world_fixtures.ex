defmodule Portfolixir.WorldFixtures do
  @moduledoc """
  Shared "world" fixtures for context, controller and LiveView tests.

  Most ledger/valuation/allocation/performance tests start from the same small
  world (a portfolio with a cash account and a securities depot) and book the
  same handful of transactions and quotes against it. Each module used to
  inline its own `setup_world`/`buy!`/`deposit!`/`quote!` copies, which is
  legitimate-but-repetitive test setup that SonarCloud's copy-paste detector
  flags on feature PRs (issue #368).

  These helpers consolidate that arrange step into one place while keeping the
  call sites intention-revealing: tests still create exactly the world they
  need and still assert everything they asserted before. Every helper takes
  keyword options so a module can tune names, currencies or dates without
  forking the builder.
  """

  import Ecto.Query
  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Buckets.Bucket
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Fx
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  @doc """
  Builds a portfolio with one cash account and one securities depot.

  Returns a context map with `:portfolio`, `:cash` and `:depot`.

  Options:

    * `:name` - portfolio name (default `"Local Portfolio"`)
    * `:currency` - base currency code (default `"EUR"`)
    * `:cash_currency` - cash account currency (default: `:currency`), for the
      few tests that book a portfolio whose cash account trades in another
      currency than the portfolio base
    * `:cash_name` - cash account name (default `"Local Cash"`)
    * `:depot_name` - securities account name (default `"Main Depot"`)
  """
  def base_world(opts \\ []) do
    name = Keyword.get(opts, :name, "Local Portfolio")
    currency = Keyword.get(opts, :currency, "EUR")

    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: currency})

    %{cash: cash, depot: depot} = add_depot(portfolio, opts)

    %{portfolio: portfolio, cash: cash, depot: depot}
  end

  @doc "Creates a portfolio in EUR without an account."
  def portfolio!(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end

  @doc """
  `base_world/0` with a `:security`: ten „ACME“, bought for 1000 and quoted at
  1200 today, the cash account 1000 under.
  """
  def holding_world! do
    world = base_world()
    security = create_security!(name: "ACME", ticker: nil)
    buy!(world, security, quantity: "10", price: "100", date: ~D[2026-01-10])
    put_quote!(security, Clock.today(), "120")
    Map.put(world, :security, security)
  end

  @doc "Today and `offset` days."
  def day(offset), do: Date.add(Clock.today(), offset)

  @doc """
  Creates a cash account plus a securities depot for `portfolio`.

  Returns `%{cash: cash, depot: depot}`. Useful for tests that need a second
  depot (e.g. security transfers between own depots).

  Options: `:currency` (default `"EUR"`), `:cash_currency` (default:
  `:currency`), `:cash_name` (default `"Local Cash"`), `:depot_name`
  (default `"Main Depot"`), `:liquidity_role` (default `"free_cash"`).
  """
  def add_depot(portfolio, opts \\ []) do
    currency = Keyword.get(opts, :currency, "EUR")
    cash_currency = Keyword.get(opts, :cash_currency, currency)
    cash_name = Keyword.get(opts, :cash_name, "Local Cash")
    depot_name = Keyword.get(opts, :depot_name, "Main Depot")
    liquidity_role = Keyword.get(opts, :liquidity_role, "free_cash")

    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: cash_name,
        currency_code: cash_currency,
        liquidity_role: liquidity_role
      })

    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: depot_name
      })

    %{cash: cash, depot: depot}
  end

  @doc """
  `world` with a further depot of its portfolio, "`name` Depot", and that
  depot's cash account, "`name` Cash", in `currency`: the bookings of what it
  answers go there.
  """
  def further_depot(world, name, currency \\ "EUR") do
    names = [cash_name: "#{name} Cash", depot_name: "#{name} Depot"]
    Map.merge(world, add_depot(world.portfolio, [currency: currency] ++ names))
  end

  @doc "Creates a cash account of `portfolio`."
  def cash!(portfolio, name, currency \\ "EUR") do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: currency
      })

    cash
  end

  @doc "Creates a depot of `portfolio` whose trades settle on `cash`."
  def depot!(portfolio, cash, name) do
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: name
      })

    depot
  end

  @doc """
  Creates a security and returns the struct.

  Options:

    * `:name` (default `"World ETF"`)
    * `:ticker` (default `"WLD"`; pass `nil` to omit the ticker entirely)
    * `:currency` (default `"EUR"`)
    * `:asset_class` (default `"etf"`)
    * `:isin` and `:wkn` (optional)
  """
  def create_security!(opts \\ []) do
    attrs =
      %{
        name: Keyword.get(opts, :name, "World ETF"),
        currency_code: Keyword.get(opts, :currency, "EUR"),
        asset_class: Keyword.get(opts, :asset_class, "etf")
      }
      |> maybe_put(:ticker_symbol, Keyword.get(opts, :ticker, "WLD"))
      |> maybe_put(:isin, Keyword.get(opts, :isin))
      |> maybe_put(:wkn, Keyword.get(opts, :wkn))

    {:ok, security} = Catalog.create_security(Actor.owner_ui(), attrs)
    security
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  @doc """
  Records a buy of `security` into `world`'s depot, paid from its cash account.

  `security` may be a struct, a struct id or the string id returned over the
  API. Options:

    * `:quantity` (default `"1"`)
    * `:price` (default `"100"`)
    * `:date` (default `~D[2026-01-02]`)
    * `:fees` (default `"0"`)
    * `:taxes` (default `"0"`)
    * `:currency` (default `"EUR"`)
  """
  def buy!(%{portfolio: portfolio, depot: depot, cash: cash}, security, opts \\ []) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security_id(security),
        type: "buy",
        date: Keyword.get(opts, :date, ~D[2026-01-02]),
        quantity: Keyword.get(opts, :quantity, "1"),
        price: Keyword.get(opts, :price, "100"),
        fees: Keyword.get(opts, :fees, "0"),
        taxes: Keyword.get(opts, :taxes, "0"),
        currency_code: Keyword.get(opts, :currency, "EUR")
      })

    tx
  end

  @doc """
  Records a sell of `security` from `world`'s depot, crediting its cash account.

  Mirrors `buy!/3`: `security` may be a struct, a struct id or the string id
  returned over the API. Options match `buy!/3` (`:quantity` default `"1"`,
  `:price` default `"100"`, `:date` default `~D[2026-01-02]`, `:fees`/`:taxes`
  default `"0"`, `:currency` default `"EUR"`).
  """
  def sell!(%{portfolio: portfolio, depot: depot, cash: cash}, security, opts \\ []) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security_id(security),
        type: "sell",
        date: Keyword.get(opts, :date, ~D[2026-01-02]),
        quantity: Keyword.get(opts, :quantity, "1"),
        price: Keyword.get(opts, :price, "100"),
        fees: Keyword.get(opts, :fees, "0"),
        taxes: Keyword.get(opts, :taxes, "0"),
        currency_code: Keyword.get(opts, :currency, "EUR")
      })

    tx
  end

  @doc """
  Records a cross-currency trade (ADR-0015): `security`, priced in its own
  currency, bought into `world`'s depot or sold from it, settled through
  `world`'s cash account in another currency. The cash agrees with the
  settlement (#395), so `:gross` is `settled + fees + taxes` on a buy and
  `settled − fees − taxes` on a sell, all in the account's currency.

  Options (Decimal strings): `:type` (default `"buy"`), `:quantity`,
  `:price` (in the security's currency), `:settled` (the trade amount in the
  account's currency, before fees and taxes), `:gross` (the cash the account
  moved), `:date`, and `:fees` and `:taxes` (default `"0"`, in the account's
  currency, the cash leg they are part of).
  """
  def cross_trade!(%{portfolio: portfolio, depot: depot, cash: cash}, security, opts) do
    quantity = Decimal.new(Keyword.fetch!(opts, :quantity))
    price = Decimal.new(Keyword.fetch!(opts, :price))
    settled = Decimal.new(Keyword.fetch!(opts, :settled))
    amount = Decimal.mult(quantity, price)

    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: Keyword.get(opts, :type, "buy"),
        date: Keyword.fetch!(opts, :date),
        quantity: quantity,
        price: price,
        fees: Keyword.get(opts, :fees, "0"),
        taxes: Keyword.get(opts, :taxes, "0"),
        currency_code: security.currency_code,
        security_amount: amount,
        settlement_amount: settled,
        settlement_fx_rate: Decimal.div(settled, amount),
        gross_amount: Keyword.fetch!(opts, :gross)
      })

    tx
  end

  @doc """
  Records an inbound delivery of `quantity` units of `security` into
  `world`'s depot: shares that arrive without a trade, so no own trade price
  exists for them. Without a quote such a holding is one no rule can value
  (ADR-0010; #1368). Options: `:date` (default `~D[2026-01-02]`).
  """
  def deliver_untraded!(%{portfolio: portfolio, depot: depot}, security, quantity, opts \\ []) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        security_id: security_id(security),
        type: "inbound_delivery",
        date: Keyword.get(opts, :date, ~D[2026-01-02]),
        quantity: quantity,
        currency_code: "EUR"
      })

    tx
  end

  @doc """
  Records a deposit of `amount` into `world`'s cash account on `date`.
  """
  def deposit!(%{portfolio: portfolio, cash: cash}, amount, date, opts \\ []) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        type: "deposit",
        date: date,
        gross_amount: amount,
        currency_code: Keyword.get(opts, :currency, "EUR")
      })

    tx
  end

  @doc """
  Books any other `type` in `world`'s portfolio: `attrs` are the booking's
  own fields, accounts included; the currency is EUR unless they name one.
  """
  def book!(%{portfolio: portfolio}, type, attrs) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(%{portfolio_id: portfolio.id, type: type, currency_code: "EUR"}, Map.new(attrs))
      )

    tx
  end

  @doc """
  Books a trade of `security` in the currency of `world`'s cash account,
  whatever the security's own, as an import books it (ADR-0033). `attrs` name
  its figures and, where the import had a rate, the legs that state its worth
  in the security's currency.
  """
  def account_trade!(%{cash: cash, depot: depot} = world, type, security, date, attrs) do
    accounts = %{
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      date: date,
      currency_code: cash.currency_code
    }

    book!(world, type, Map.merge(accounts, Map.new(attrs)))
  end

  @doc """
  Books `amount` on `world`'s cash account as a cash `type` (`"interest"`,
  `"dividend"`, `"fee"`, `"removal"` and the rest). `attrs` add the booking's
  other fields, such as `:security_id`, `:taxes` or `:currency_code`.
  """
  def book_cash!(%{cash: cash} = world, type, amount, date, attrs \\ []) do
    book!(
      world,
      type,
      Map.merge(%{cash_account_id: cash.id, gross_amount: amount, date: date}, Map.new(attrs))
    )
  end

  @doc """
  Books a delivery (`type` `"inbound_delivery"` or `"outbound_delivery"`) of
  `quantity` units of `security` at `world`'s depot. `attrs` add the
  booking's other fields: a `:price` makes it a priced one.
  """
  def delivery!(%{depot: depot} = world, type, security, quantity, date, attrs \\ [])
      when type in ["inbound_delivery", "outbound_delivery"] do
    book!(
      world,
      type,
      Map.merge(
        %{
          securities_account_id: depot.id,
          security_id: security_id(security),
          quantity: quantity,
          date: date
        },
        Map.new(attrs)
      )
    )
  end

  @doc "Moves `quantity` units of `security` from depot `from` to depot `to` of `world`'s portfolio."
  def security_transfer!(world, from, to, security, quantity, date) do
    book!(world, "security_transfer", %{
      securities_account_id: from.id,
      counter_securities_account_id: to.id,
      security_id: security_id(security),
      quantity: quantity,
      date: date
    })
  end

  @doc "Moves `amount` from cash account `from` to cash account `to`, in `from`'s currency."
  def cash_transfer!(world, from, to, amount, date) do
    book!(world, "cash_transfer", %{
      cash_account_id: from.id,
      counter_cash_account_id: to.id,
      gross_amount: amount,
      currency_code: from.currency_code,
      date: date
    })
  end

  @doc """
  Books a split of `security`, `new` units for `old`, in every portfolio that
  holds it; answers the booked rows, one per portfolio.
  """
  def split!(security, date, {new, old}) do
    {:ok, rows} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security_id(security),
        date: date,
        ratio_numerator: new,
        ratio_denominator: old
      })

    rows
  end

  @doc """
  Books the split row of `portfolio` alone, `new` units for `old`, as an
  import may leave it; `split!/3` books one in every portfolio that holds
  `security`.
  """
  def split_row!(portfolio, security, date, {new, old}) do
    {:ok, row} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        %{
          portfolio_id: portfolio.id,
          security_id: security.id,
          type: "split",
          date: date,
          currency_code: security.currency_code,
          split_ratio_numerator: new,
          split_ratio_denominator: old
        },
        split_flow: true
      )

    row
  end

  @doc """
  Books the days of a table's row for `security` in `world`, in the order given:

      [
        {~D[2026-01-01], deposit: "1000", buy: {"10", "100"}},
        {~D[2026-01-10], sell: {"4", "120"}, close: "125"}
      ]

  `:buy`, `:sell`, `:deliver_in` and `:deliver_out` take `{quantity, price}`, a
  delivery's price being `nil` where it carries none; `:split` takes `{new, old}`
  units, `:close` the day's quote. A deposit is in the cash account's currency, a
  price in the security's.
  """
  def book_days!(world, security, days) do
    for {date, bookings} <- days, {kind, value} <- bookings do
      book_on!(kind, value, date, world, security)
    end

    :ok
  end

  defp book_on!(:deposit, amount, date, world, _security),
    do: deposit!(world, amount, date, currency: world.cash.currency_code)

  defp book_on!(:close, close, date, _world, security), do: put_quote!(security, date, close)
  defp book_on!(:split, ratio, date, _world, security), do: split!(security, date, ratio)

  defp book_on!(kind, {quantity, price}, date, world, security) when kind in [:buy, :sell] do
    opts = [quantity: quantity, price: price, date: date, currency: security.currency_code]
    if kind == :buy, do: buy!(world, security, opts), else: sell!(world, security, opts)
  end

  defp book_on!(kind, {quantity, price}, date, world, security) do
    type = %{deliver_in: "inbound_delivery", deliver_out: "outbound_delivery"}[kind]
    attrs = [price: price, currency_code: security.currency_code]
    delivery!(world, type, security, quantity, date, attrs)
  end

  @doc """
  The one cash account or depot named `name`; `kind` is `"cash"` or `"depot"`.
  """
  def account!(kind, name) do
    accounts =
      case kind do
        "cash" -> Portfolios.list_cash_accounts()
        "depot" -> Portfolios.list_securities_accounts()
      end

    [account] = Enum.filter(accounts, &(&1.name == name))
    account
  end

  @doc "Renames a cash account or a depot; answers it under its new name."
  def rename_account!(%CashAccount{} = cash, name) do
    {:ok, renamed} = Portfolios.update_cash_account(Actor.owner_ui(), cash, %{name: name})
    renamed
  end

  def rename_account!(%SecuritiesAccount{} = depot, name) do
    {:ok, renamed} = Portfolios.update_securities_account(Actor.owner_ui(), depot, %{name: name})
    renamed
  end

  @doc "Merges the cash account `source` into `target` as previewed; answers the merge record."
  def merge_cash!(source, target) do
    {:ok, %{plan_digest: digest}} = Lifecycle.preview_cash_merge(source.id, target.id)

    {:ok, record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{plan_digest: digest})

    record
  end

  @doc "Merges the security `source` into `target` as previewed; answers the merge record."
  def merge_security!(source, target, actor \\ Actor.owner_ui()) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, record, :applied} =
      Lifecycle.merge_security(actor, source.id, target.id, %{plan_digest: preview.plan_digest})

    record
  end

  @doc """
  Stores `close` quotes for `security` on the given `date`, or for a list of
  `{date, close}` pairs. The quote is a manual one; `source` names a
  provider's, whose closes the provider adjusts for splits.
  """
  def put_quote!(security, date, close, source \\ "manual") do
    {:ok, quotes} =
      Quotes.upsert_many(security_id(security), [%{date: date, close: close, source: source}])

    quotes
  end

  def put_quotes!(security, points) when is_list(points) do
    rows = Enum.map(points, fn {date, close} -> %{date: date, close: close, source: "manual"} end)
    {:ok, quotes} = Quotes.upsert_many(security_id(security), rows)
    quotes
  end

  @doc """
  Stores the EUR-hub rate of `date`: one euro is `rate` units of `currency`.
  A currency has one rate a day, so an async module takes days of its own
  (`rate_day/0`): two open sandboxes that store the same day wait for each
  other.
  """
  def put_rate!(currency, date, rate) do
    {:ok, 1} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: currency,
          date: date,
          rate: rate,
          source: "manual"
        }
      ])

    :ok
  end

  @doc """
  A day for `put_rate!/3` that no other test stores a rate on, each call's
  later than the one before: from 1971 to 1989, years no test writes out. A
  rate counts until a later one, so it converts a booking of any later day.
  """
  def rate_day,
    do: Date.add(~D[1971-01-01], rem(System.unique_integer([:positive, :monotonic]), 6_900))

  @doc """
  Resolves a security struct, struct id or string id to its id, for tests that
  book non-trade kinds (e.g. dividends) against a security directly.
  """
  def security_id_for(security), do: security_id(security)

  defp security_id(%{id: id}), do: id
  defp security_id(id), do: id

  @doc "`name` with a number no other call of the run gets, for a name the database keeps unique."
  def unique(name), do: "#{name} #{System.unique_integer([:positive])}"

  @doc "Creates a bucket; its name is `name` made unique."
  def bucket!(name, dimension \\ "tag") do
    {:ok, bucket} =
      Buckets.create_bucket(Actor.owner_ui(), %{name: unique(name), dimension: dimension})

    bucket
  end

  @doc """
  Creates a view, its name `name` made unique: over the accounts filed in
  `buckets`, or over all of them with `:all`.
  """
  def view!(name, :all) do
    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: unique(name), include_all: true})

    view
  end

  def view!(name, buckets) when is_list(buckets) do
    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: unique(name), include_all: false})

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, Enum.map(buckets, & &1.id), [])
    view
  end

  @doc """
  Creates a view over exactly `depots` and `cash_accounts`: files them in a
  bucket of its own, which replaces the buckets they had, and shows that one.
  """
  def view_over!(depots, cash_accounts) when is_list(depots) and is_list(cash_accounts) do
    bucket = bucket!("Scope")

    for depot <- depots,
        do: :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [bucket.id])

    for cash <- cash_accounts,
        do: :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [bucket.id])

    view!("Scope", [bucket])
  end

  @doc "Creates a classification tree without categories."
  def tree!(name) do
    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: name})
    tree
  end

  @doc "Creates a category of `tree`; `attrs` add its `:parent_id` or `:color`."
  def category!(tree, name, attrs \\ []) do
    {:ok, category} =
      Classifications.create_category(
        Actor.owner_ui(),
        Map.merge(%{classification_id: tree.id, name: name}, Map.new(attrs))
      )

    category
  end

  @doc "Files `security` under `category` in the category's tree."
  def assign!(security, category) do
    {:ok, assignment} =
      Classifications.assign_security(
        Actor.owner_ui(),
        security_id(security),
        category.classification_id,
        category.id
      )

    assignment
  end

  @doc """
  Buys ten units of a new fund worth `value` in all, files it under `category`
  and answers it. Its name is `"<category> fund"` unless given, and it has no
  ticker. Without a quote the valuation takes the price of this buy.
  """
  def hold!(world, category, name \\ nil, value) do
    fund = create_security!(name: name || "#{category.name} fund", ticker: nil)
    assign!(fund, category)
    price = value |> Decimal.new() |> Decimal.div(10)
    buy!(world, fund, quantity: "10", price: price)
    fund
  end

  @doc """
  Stores the target weights of `world`'s portfolio in one tree and answers the
  target rows. A row is `{category, weight}`, or `{category, security,
  weight}` for a position's target; `"0.4"` is 40 %. `opts` go to
  `Portfolixir.Portfolios.Targets.set_targets/5`, for example `view: view`.
  """
  def put_targets!(%{portfolio: portfolio}, [first | _] = rows, opts \\ []) do
    tree_id = elem(first, 0).classification_id

    entries =
      Enum.map(rows, fn
        {category, weight} ->
          %{category_id: category.id, target_weight: weight}

        {category, security, weight} ->
          %{category_id: category.id, security_id: security.id, target_weight: weight}
      end)

    {:ok, targets} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, tree_id, entries, opts)

    targets
  end

  @doc """
  The targets stored for `portfolio`, the categories' own before the
  positions', each as `{category id, security id or nil, weight}`. `opts` name
  the plan as they do in `put_targets!/3`; `classification_id:` narrows them to
  one tree.
  """
  def stored_targets(portfolio, opts \\ []) do
    rows =
      Targets.list_targets(portfolio.id, opts) ++
        Targets.list_position_targets(portfolio.id, opts)

    for row <- rows, do: {row.category_id, row.security_id, digits(row.target_weight)}
  end

  @doc """
  Records a policy rule of `world`'s portfolio with `version` as its first
  version. Options: `:view_id` (the rule reads that view instead of the
  portfolio) and `:today` (the day it is written on).
  """
  def policy_rule!(%{portfolio: portfolio}, name, version, opts \\ []) do
    {view_id, opts} = Keyword.pop(opts, :view_id)
    attrs = %{portfolio_id: portfolio.id, view_id: view_id, name: name, version: version}
    {:ok, rule} = PolicyRules.create_rule(Actor.owner_ui(), attrs, opts)
    rule
  end

  @doc """
  Appends an entry to `security`'s research log: a finding of the agent's from
  a primary source, dated 2026-08-01. `attrs` replace or add its fields, such
  as `:kind`, `:body`, `:as_of` or `:valid_until`.
  """
  def research_note!(security, attrs \\ []) do
    {:ok, note} =
      Knowledge.append_note(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security_id(security),
            author: "agent",
            kind: "evidence",
            body: "a synthetic finding",
            source_quality: "primary",
            as_of: ~D[2026-08-01]
          },
          Map.new(attrs)
        )
      )

    note
  end

  @doc """
  Creates a bucket under an id in the printable ASCII range: the lowest of
  `?A..?Z` no bucket the test can see holds yet.

  `inspect/1` prints a list of such ids as a charlist (`[65, 66]` reads
  `~c"AB"`), so a sentence that names buckets is pinned with them (#978). The
  row is written as `Portfolixir.Buckets.create_bucket/2` writes one, with its
  journal entry under the owner. Create these after every bucket the test
  makes through the id sequence, which could otherwise hand the same id out
  later in the same test.

  Async tests run in separate sandbox transactions and cannot see each
  other's uncommitted buckets, so two of them could pick the same free id and
  the second insert would wait on the first test's row until that test ends
  (#947's hazard). Each candidate id is therefore claimed with a transaction
  advisory lock that does not wait: an id another running test claimed is
  skipped, and the claim ends with the test's sandbox transaction.
  """
  def printable_bucket!(attrs) when is_map(attrs) do
    printable = Enum.to_list(?A..?Z)
    taken = Repo.all(from(b in Bucket, where: b.id in ^printable, select: b.id))

    id =
      Enum.find(printable, &(&1 not in taken and claim_printable_id?(&1))) ||
        raise "no printable bucket id is free"

    {:ok, %{bucket: bucket}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(
        :bucket,
        %Bucket{} |> Bucket.changeset(attrs) |> Ecto.Changeset.put_change(:id, id)
      )
      |> Journal.record(Actor.owner_ui(),
        resource_type: "bucket",
        operation: :create,
        source: :bucket
      )
      |> Repo.transaction()

    bucket
  end

  # The advisory key pairs a namespace (the issue that introduced printable
  # ids) with the candidate id; the two-key form never collides with the
  # one-key locks the application takes.
  @printable_bucket_lock 978

  defp claim_printable_id?(id) do
    %{rows: [[claimed?]]} =
      Repo.query!("SELECT pg_try_advisory_xact_lock($1, $2)", [@printable_bucket_lock, id])

    claimed?
  end
end
