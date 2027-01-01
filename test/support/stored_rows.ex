defmodule Portfolixir.StoredRows do
  @moduledoc """
  Rows a database may hold although today's writers refuse them: written
  before the rule, or below the application. They go past the changeset; the
  tables' triggers (ADR-0017) still want an actor, which each write here
  names in its own transaction. Only the two accounts leave a journal entry.
  """

  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.Repo

  @doc "Runs `write` in a transaction whose journal actor is the owner; answers its result."
  @spec under_actor!((-> result)) :: result when result: term()
  def under_actor!(write) when is_function(write, 0) do
    {:ok, result} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])
        write.()
      end)

    result
  end

  @doc """
  What the database answers to the raw statement `sql`, its journal actor set,
  so that the journal's guard is not what refuses it: `:written`, or the code
  and the message of the refusal.
  """
  @spec raw_write(String.t(), [term()]) :: :written | {atom(), String.t()}
  def raw_write(sql, params \\ []) when is_binary(sql) do
    under_actor!(fn -> Repo.query!(sql, params) end)
    :written
  rescue
    error in Postgrex.Error -> {error.postgres.code, error.postgres.message}
  end

  @doc "Stores the struct `row` as it stands, past its changeset."
  @spec store_past_changeset!(row) :: row when row: struct()
  def store_past_changeset!(row) when is_struct(row),
    do: under_actor!(fn -> Repo.insert!(row) end)

  @doc "Writes `fields` over the stored `row`, past its changeset; answers the row read back."
  @spec overwrite!(row, keyword()) :: row when row: struct()
  def overwrite!(%schema{id: id}, fields) do
    {1, _rows} =
      under_actor!(fn -> Repo.update_all(from(r in schema, where: r.id == ^id), set: fields) end)

    Repo.get!(schema, id)
  end

  @doc """
  Stores a booking of `security` in `world`'s portfolio, depot and cash
  account past the ledger's rules. `attrs` are the row's own fields and must
  hold the ones the test is about; no tax is stated unless they name one.
  """
  @spec store_booking!(map(), struct(), map()) :: Transaction.t()
  def store_booking!(%{portfolio: portfolio, depot: depot, cash: cash}, security, attrs) do
    world_fields = %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      taxes: Decimal.new("0")
    }

    store_past_changeset!(struct!(Transaction, Map.merge(world_fields, attrs)))
  end

  @doc """
  Stores `count` deposits into `world`'s cash account, one a day and the last
  on `day`, in one statement: a ledger too long to book one by one. The n-th
  newest is worth n. Answers them, the newest first.
  """
  @spec store_deposits!(map(), pos_integer(), Date.t()) :: [Transaction.t()]
  def store_deposits!(%{portfolio: portfolio, cash: cash}, count, day) do
    now = NaiveDateTime.truncate(NaiveDateTime.utc_now(), :second)

    rows =
      for n <- count..1//-1 do
        %{
          portfolio_id: portfolio.id,
          cash_account_id: cash.id,
          type: "deposit",
          date: Date.add(day, 1 - n),
          gross_amount: Decimal.new(n),
          currency_code: cash.currency_code,
          inserted_at: now,
          updated_at: now
        }
      end

    # PostgreSQL takes at most 65,535 parameters in one statement.
    under_actor!(fn ->
      rows
      |> Enum.chunk_every(5_000)
      |> Enum.flat_map(&(Transaction |> Repo.insert_all(&1, returning: true) |> elem(1)))
      |> Enum.reverse()
    end)
  end

  @doc "Stores a close for `security` that the quote's rules may refuse (zero, negative)."
  @spec store_close!(struct(), Date.t(), String.t(), String.t()) :: Quote.t()
  def store_close!(security, date, close, source \\ "manual") do
    store_past_changeset!(%Quote{
      security_id: security.id,
      date: date,
      close: Decimal.new(close),
      source: source
    })
  end

  @doc """
  Stores a EUR cash account of `portfolio` with its journal entry, also under
  a name another account holds.
  """
  @spec store_cash!(struct(), String.t()) :: struct()
  def store_cash!(portfolio, name) do
    store_account!(
      %CashAccount{portfolio_id: portfolio.id, name: name, currency_code: "EUR"},
      "cash_account"
    )
  end

  @doc """
  Stores a depot of `portfolio`, linked to `cash`, with its journal entry,
  also under a name another depot holds.
  """
  @spec store_depot!(struct(), struct(), String.t()) :: struct()
  def store_depot!(portfolio, cash, name) do
    store_account!(
      %SecuritiesAccount{portfolio_id: portfolio.id, cash_account_id: cash.id, name: name},
      "securities_account"
    )
  end

  defp store_account!(row, resource_type) do
    {:ok, %{account: account}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:account, row)
      |> Journal.record(Actor.owner_ui(),
        resource_type: resource_type,
        operation: :create,
        source: :account
      )
      |> Repo.transaction()

    account
  end
end
