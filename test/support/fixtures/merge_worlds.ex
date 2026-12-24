defmodule Portfolixir.MergeWorlds do
  @moduledoc """
  Bookings for the account and security merges: rows as the Portfolio
  Performance importer writes them, and the worked example of each account
  merge, which its context, its controller and its page read alike; the
  records that keep a security from being merged away; and what a merge test
  reads back of the ledger and of a refusal.
  """

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Predictions
  alias Portfolixir.Repo
  alias Portfolixir.StoredRows

  @doc """
  Books `attrs` as the importer books a row of a file: any cash account may
  settle a trade, not only the depot's own, and `import_hash` marks the row
  as one of a file.
  """
  @spec import_row!(map(), String.t() | nil) :: Transaction.t()
  def import_row!(attrs, import_hash \\ nil) do
    changeset =
      Transaction.import_changeset(%Transaction{}, Map.put(attrs, :import_hash, import_hash))

    {:ok, %{transaction: transaction}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, changeset)
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()

    transaction
  end

  @doc "Imports a buy or a sell of `security`, settled on `cash`."
  @spec import_trade!(
          String.t(),
          {struct(), struct()},
          struct(),
          {String.t(), String.t()},
          Date.t(),
          String.t() | nil
        ) :: Transaction.t()
  def import_trade!(
        type,
        {depot, cash},
        security,
        {quantity, price},
        date,
        import_hash \\ nil
      )
      when type in ["buy", "sell"] do
    import_row!(
      %{
        portfolio_id: depot.portfolio_id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: type,
        date: date,
        quantity: quantity,
        price: price,
        currency_code: security.currency_code
      },
      import_hash
    )
  end

  @doc "Imports a EUR dividend of `security`, held in `depot`, paid on `cash`."
  @spec import_dividend!(
          {struct(), struct()},
          struct(),
          String.t(),
          Date.t(),
          String.t() | nil
        ) :: Transaction.t()
  def import_dividend!({depot, cash}, security, amount, date, import_hash \\ nil) do
    import_row!(
      %{
        portfolio_id: depot.portfolio_id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "dividend",
        date: date,
        gross_amount: amount,
        currency_code: "EUR"
      },
      import_hash
    )
  end

  @doc """
  The worked example of a cash account merge: a transfer between the two, two
  pairs of equal interest, a stated balance on each and a fee on the source.

      source: 1000.00, -200.00, +12.40, stated 900.00, -5.00, +7.50 => 902.50
      target:  500.00, +200.00, +12.40, stated 800.00, +7.50        => 807.50

  Answers the rows by name. With `hashes: true` each booked row carries an
  import hash of its own.
  """
  @spec cash_example!(struct(), struct(), keyword()) :: %{atom() => Transaction.t()}
  def cash_example!(source, target, opts \\ []) do
    hash = hashes(opts, "cash-#{source.id}")

    %{
      s_deposit: cash_row!(source, "deposit", "1000.00", ~D[2025-01-02], hash.("s-deposit")),
      t_deposit: cash_row!(target, "deposit", "500.00", ~D[2025-01-03], hash.("t-deposit")),
      transfer:
        book!(
          source,
          %{
            type: "cash_transfer",
            counter_cash_account_id: target.id,
            gross_amount: "200.00",
            date: ~D[2025-02-01]
          },
          hash.("transfer")
        ),
      s_interest: cash_row!(source, "interest", "12.40", ~D[2025-03-31], hash.("s-interest")),
      t_interest: cash_row!(target, "interest", "12.40", ~D[2025-03-31], hash.("t-interest")),
      s_anchor: stated_balance!(source, "900.00", ~D[2025-04-30]),
      t_anchor: stated_balance!(target, "800.00", ~D[2025-05-31]),
      s_fee: cash_row!(source, "fee", "5.00", ~D[2025-06-15], hash.("s-fee")),
      s_interest_late: cash_row!(source, "interest", "7.50", ~D[2025-07-31], hash.("s-late")),
      t_interest_late: cash_row!(target, "interest", "7.50", ~D[2025-07-31], hash.("t-late"))
    }
  end

  @doc """
  The worked example of a depot merge, on two depots each `{depot, cash}` and
  two securities `{held, moved}`:

      held   target: buy 60 @ 80, sell 30 @ 100, buy 10 @ 95
             source: buy 40 @ 90, then 10 transferred to the target
      moved  source: buy 25 @ 41.20
      pairs  a dividend of 50.00 on `held` and a buy of 5 @ 88, each booked
             on the target's cash account once from each depot

  Answers the rows by name. With `hashes: true` each trade carries an import
  hash of its own.
  """
  @spec depot_example!(
          {struct(), struct()},
          {struct(), struct()},
          {struct(), struct()},
          keyword()
        ) :: %{atom() => Transaction.t()}
  def depot_example!({source, cash_s}, {target, cash_t}, {held, moved}, opts \\ []) do
    hash = hashes(opts, "depot-#{source.id}")
    s = {source, cash_s}
    t = {target, cash_t}
    s_on_t = {source, cash_t}

    cash_row!(cash_t, "deposit", "10000.00", ~D[2025-01-02], nil)
    cash_row!(cash_s, "deposit", "5000.00", ~D[2025-01-02], nil)

    trade = fn type, accounts, security, amounts, date, label ->
      import_trade!(type, accounts, security, amounts, date, hash.(label))
    end

    %{
      t_buy_a: trade.("buy", t, held, {"60", "80.00"}, ~D[2025-01-10], "t-buy-a"),
      s_buy_a: trade.("buy", s, held, {"40", "90.00"}, ~D[2025-02-10], "s-buy-a"),
      s_buy_b: trade.("buy", s, moved, {"25", "41.20"}, ~D[2025-02-15], "s-buy-b"),
      t_sell_a: trade.("sell", t, held, {"30", "100.00"}, ~D[2025-03-10], "t-sell"),
      t_buy_a2: trade.("buy", t, held, {"10", "95.00"}, ~D[2025-04-10], "t-buy-a2"),
      transfer:
        import_row!(
          %{
            portfolio_id: source.portfolio_id,
            securities_account_id: source.id,
            counter_securities_account_id: target.id,
            security_id: held.id,
            type: "security_transfer",
            date: ~D[2025-05-10],
            quantity: "10",
            currency_code: "EUR"
          },
          hash.("transfer")
        ),
      s_div: import_dividend!(s_on_t, held, "50.00", ~D[2025-06-30], hash.("s-div")),
      t_div: import_dividend!(t, held, "50.00", ~D[2025-06-30], hash.("t-div")),
      s_buy_pair: trade.("buy", s_on_t, held, {"5", "88.00"}, ~D[2025-07-01], "s-pair"),
      t_buy_pair: trade.("buy", t, held, {"5", "88.00"}, ~D[2025-07-01], "t-pair")
    }
  end

  @doc "States the balance of `account` at the end of `date`, as the operator does."
  @spec stated_balance!(struct(), String.t(), Date.t()) :: Transaction.t()
  def stated_balance!(account, amount, date) do
    {:ok, transaction} =
      Ledger.set_cash_balance(Actor.owner_ui(), account, %{date: date, amount: amount})

    transaction
  end

  @doc """
  Moves the booking's `updated_at` an hour on and changes nothing else, as an
  edit after the preview would: the plan's digest no longer holds.
  """
  @spec touch!(Transaction.t()) :: Transaction.t()
  def touch!(%Transaction{} = row),
    do: StoredRows.overwrite!(row, updated_at: NaiveDateTime.add(row.updated_at, 3600))

  @doc "A research entry on `security`, dated `as_of`: an entry is never moved, so it stays put."
  @spec note!(Security.t(), Date.t()) :: struct()
  def note!(security, as_of \\ ~D[2026-01-15]) do
    {:ok, note} =
      Knowledge.append_note(Actor.owner_ui(), %{
        security_id: security.id,
        author: "operator",
        kind: "evidence",
        body: "a synthetic finding that must never vanish",
        source_quality: "primary",
        as_of: as_of
      })

    note
  end

  @doc "A prediction that `security` does better than `benchmark`, open for another 30 days."
  @spec prediction!(Security.t(), String.t()) :: struct()
  def prediction!(security, benchmark \\ "rate:0") do
    {:ok, prediction} =
      Predictions.create_prediction(Actor.api_token_rw("synthetic-agent"), %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.60",
        "benchmark" => benchmark,
        "resolves_on" => Date.to_iso8601(Date.add(Clock.today(), 30)),
        "model" => "example-model-1"
      })

    prediction
  end

  @doc """
  The version of a policy rule that caps the weight of `security` at 12 %, for
  `Portfolixir.WorldFixtures.policy_rule!/4`.
  """
  @spec weight_cap(Security.t()) :: map()
  def weight_cap(security) do
    %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "12",
      severity: "hard"
    }
  end

  @doc """
  A figure as the reads below answer it, a `Decimal` without trailing zeros:
  of the text a test expects, or of one the code under test answers.
  """
  @spec dec(String.t() | Decimal.t()) :: Decimal.t()
  def dec(value), do: value |> Decimal.new() |> Decimal.normalize()

  @doc "The balance the ledger reads for `account`, without trailing zeros; 0 where it has no row."
  @spec balance(struct()) :: Decimal.t()
  def balance(account) do
    Ledger.cash_balances() |> Map.get(account.id, Decimal.new("0")) |> Decimal.normalize()
  end

  @doc "The quantity of `security` the ledger reads in `depot`, without trailing zeros; 0 for none."
  @spec held(struct(), struct()) :: Decimal.t()
  def held(depot, security) do
    depot.portfolio_id
    |> Ledger.positions_for_portfolio()
    |> Map.get({depot.id, security.id}, Decimal.new("0"))
    |> Decimal.normalize()
  end

  @doc """
  What the holdings read states of `security` in `depot`: its quantity, cost
  basis and average cost, without trailing zeros.
  """
  @spec stored_figures(struct(), %{id: integer()}) ::
          {Decimal.t(), Decimal.t(), Decimal.t()}
  def stored_figures(depot, security) do
    row =
      depot.portfolio_id
      |> Ledger.holdings_for_portfolio(prices: %{})
      |> Enum.find(&(&1.securities_account_id == depot.id and &1.security_id == security.id))

    {Decimal.normalize(row.quantity), Decimal.normalize(row.cost_basis),
     Decimal.normalize(row.avg_cost)}
  end

  @doc "What the performance walk reads of `portfolio`: each day's `{external flow, total value}`."
  @spec daily(struct()) :: %{Date.t() => {Decimal.t(), Decimal.t()}}
  def daily(portfolio) do
    for day <- Performance.analysis(portfolio.id).daily,
        into: %{},
        do: {day.date, {Decimal.normalize(day.flow), Decimal.normalize(day.value)}}
  end

  @doc "The external flow alone of each day `daily/1` answered."
  @spec flows(%{Date.t() => {Decimal.t(), Decimal.t()}}) :: %{Date.t() => Decimal.t()}
  def flows(days), do: Map.new(days, fn {date, {flow, _value}} -> {date, flow} end)

  @doc "The flow across the boundary of `view` that the performance walk reads on `date`."
  @spec view_flow(struct(), Date.t()) :: Decimal.t()
  def view_flow(view, date) do
    Performance.view_analysis(view.id).daily
    |> Enum.find(&(&1.date == date))
    |> Map.fetch!(:flow)
    |> Decimal.normalize()
  end

  @doc """
  Every import hash a re-import is measured against: those the bookings hold
  and those a merge retired. A merge may add to it and never takes one out.
  """
  @spec held_or_retired() :: MapSet.t(String.t())
  def held_or_retired do
    live =
      Repo.all(from(t in Transaction, where: not is_nil(t.import_hash), select: t.import_hash))

    MapSet.new(live ++ Repo.all(from(r in RetiredImportHash, select: r.import_hash)))
  end

  @doc """
  Merges `source` into `target` under a preview of its own, every booking
  kept: one writer of a race that is about the locks, not about the plan.
  """
  @spec merge_securities(Security.t(), Security.t()) :: {:ok, term(), atom()} | {:error, term()}
  def merge_securities(source, target) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    Lifecycle.merge_security(Actor.api_token_rw("synthetic-agent"), source.id, target.id, %{
      plan_digest: preview.plan_digest,
      collapse_key_equal: false
    })
  end

  @doc "The codes of the guards that failed, out of a refusal's guards."
  @spec failed([map()]) :: [atom()]
  def failed(guards), do: for(%{passed: false, code: code} <- guards, do: code)

  @doc """
  The guard that refuses a merge over `row`, a set balance or a split that
  still carries an import hash, without the words of the API. Only a
  database upgraded over such a row can hold one, so a page's sentence is
  read over this map; the context's tests, which build that database, hold
  it against the guard the merge answers.
  """
  @spec legacy_guard(Transaction.t()) :: map()
  def legacy_guard(%Transaction{type: "split"} = row),
    do: %{code: :legacy_hashed_split, passed: false, splits: [%{id: row.id, date: row.date}]}

  def legacy_guard(%Transaction{type: "balance_adjustment"} = row) do
    %{
      code: :legacy_hashed_anchor,
      passed: false,
      anchors: [%{id: row.id, date: row.date, cash_account_id: row.cash_account_id}]
    }
  end

  defp cash_row!(account, type, amount, date, import_hash),
    do: book!(account, %{type: type, gross_amount: amount, date: date}, import_hash)

  defp book!(account, attrs, import_hash) do
    attrs =
      Map.merge(attrs, %{
        portfolio_id: account.portfolio_id,
        cash_account_id: account.id,
        currency_code: account.currency_code
      })

    opts = if import_hash, do: [import_hash: import_hash], else: []
    {:ok, transaction} = Ledger.create_transaction(Actor.owner_ui(), attrs, opts)
    transaction
  end

  defp hashes(opts, prefix) do
    [hashes: hashes?] = Keyword.validate!(opts, hashes: false)
    fn label -> if hashes?, do: "synthetic-#{prefix}-#{label}" end
  end
end
