defmodule Portfolixir.Ledger.SettlementBackfillTest do
  # The one-time backfill of the settlement legs an import could not derive
  # (ADR-0033, #569; ADR-0015's amendment of 2026-10-09, point 6; ADR-0036,
  # risk tier). Every figure is synthetic: a dollar share booked in euros
  # through a euro account, 1 EUR = 1.25 USD.
  use Portfolixir.DataCase, async: true

  import Ecto.Query
  import ExUnit.CaptureIO, only: [capture_io: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book!: 3, create_security!: 1, cross_trade!: 3, put_rate!: 3]

  alias Mix.Tasks.Portfolixir.BackfillSettlementLegs
  alias Portfolixir.Actor
  alias Portfolixir.Interleave
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.SettlementBackfill
  alias Portfolixir.Repo

  # A day of this file's own: a rate is one row per currency and day, and
  # another async module storing the same one would wait on this test (#1018).
  @day ~D[2026-01-16]

  # A day before any rate.
  @early ~D[2025-11-03]

  setup do
    world = base_world()
    dollar = create_security!(name: "Backfill US Equity", ticker: "BUS", currency: "USD")
    %{world: Map.put(world, :security, dollar)}
  end

  # A buy as an import without a rate stored it: 10 at 80 EUR, no leg.
  defp import_buy!(world, attrs \\ %{}) do
    book!(
      world,
      "buy",
      Map.merge(
        %{
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          security_id: world.security.id,
          date: @day,
          quantity: "10",
          price: "80"
        },
        attrs
      )
    )
  end

  # The same with its cash of 806 EUR, 5 of fees and 1 of taxes in it.
  @cash %{fees: "5", taxes: "1", gross_amount: "806"}

  defp run, do: SettlementBackfill.run(Actor.system_job("settlement_backfill"))

  defp run_task, do: capture_io(fn -> BackfillSettlementLegs.run([]) end)

  # The rows updated, skipped for want of a rate, and changed meanwhile.
  defp counts(summary), do: {summary.updated, summary.skipped_no_rate, summary.skipped_changed}

  # The row's settlement, security amount and rate, as stored.
  defp legs(%{id: id}) do
    row = Ledger.get_transaction(id)

    Enum.map(
      [row.settlement_amount, row.security_amount, row.settlement_fx_rate],
      &(&1 && Decimal.to_string(&1))
    )
  end

  defp journal(rows) do
    ids = Enum.map(rows, &to_string(&1.id))

    Repo.all(
      from(e in Journal.Entry,
        where: e.resource_type == "transaction" and e.resource_id in ^ids,
        order_by: e.id
      )
    )
  end

  defp updates(rows), do: rows |> journal() |> Enum.filter(&(&1.operation == :update))

  # The backfill's candidate read: the one query on transactions that joins
  # the cash accounts and takes no lock.
  defp candidate_read?(%{source: "transactions", query: query}),
    do: query =~ "cash_accounts" and not (query =~ "FOR")

  defp candidate_read?(_metadata), do: false

  # `backfill` with the owner's `change` committed right after its candidate
  # read.
  defp across(change, backfill) do
    {result, {:ok, _changed}} = Interleave.run(&candidate_read?/1, change, backfill)
    result
  end

  defp across_edit(row, attrs, backfill) do
    edit = fn ->
      Ledger.update_transaction(Actor.owner_ui(), Ledger.get_transaction(row.id), attrs)
    end

    across(edit, backfill)
  end

  # User story (ADR-0033, #569; #1311):
  # As a maintainer whose imports came in before their rates were stored,
  # I want a one-time backfill that derives each row's legs from the rate of
  # its booking day, journals every change, and names each row it leaves with
  # its cause,
  # so that my history gains an honest pair of costs, nothing is guessed, and
  # I am never asked for a rate that is stored or that cannot help.
  #
  # Acceptance criteria:
  # - A buy of 10 at 80 EUR at 1 EUR = 1.25 USD gains 800 EUR, 1,000 USD and
  #   0.8, journaled under the job.
  # - One dated before any rate is skipped, named under a missing rate, and
  #   keeps no leg.
  # - A free allotment is counted apart, for its zero amount, also one dated
  #   before any rate: no rate gives it a leg.
  # - The task prints both counts and names the rows; a second run changes
  #   nothing and counts the same.
  test "a row gains its legs at its day's rate, or is named with its cause", %{world: world} do
    put_rate!("USD", @day, "1.25")
    ordinary = import_buy!(world)
    rateless = import_buy!(world, %{date: @early})
    allotment = import_buy!(world, %{quantity: "5", price: "0"})
    early_allotment = import_buy!(world, %{quantity: "2", price: "0", date: @early})
    left = [rateless, allotment, early_allotment]

    named = %{
      skipped_changed: 0,
      skipped_no_rate: 1,
      skipped_no_rate_rows: [%{transaction_id: rateless.id, date: @early}],
      skipped_zero_amount: 2,
      skipped_zero_amount_rows: [
        %{transaction_id: early_allotment.id, date: @early},
        %{transaction_id: allotment.id, date: @day}
      ]
    }

    for updated <- [1, 0] do
      assert {:ok, summary} = run()
      assert Map.take(summary, [:updated | Map.keys(named)]) == Map.put(named, :updated, updated)
      assert legs(ordinary) == ~w(800.000000 1000.000000 0.800000)
      assert Enum.map(left, &legs/1) == List.duplicate([nil, nil, nil], 3)

      assert [%{actor_type: :system_job, actor_label: "settlement_backfill"}] =
               updates([ordinary | left])
    end

    output = run_task()
    assert output =~ "rows updated:          0\n"
    assert output =~ "skipped (no rate):     1\n"
    assert output =~ "skipped (zero amount): 2\n"

    assert output =~
             "skipped transaction ##{allotment.id} (#{@day}): a zero amount, " <>
               "which no rate converts into a leg"
  end

  # User story (#1196; ADR-0015's amendment of 2026-10-09, point 6 and
  # identity 6):
  # As the operator whose fresh import booked a dollar share from a euro
  # account before any rate was stored,
  # I want the backfill to derive only the legs such a row is missing, read
  # off the cash it moved,
  # so that they equal what the import stores when the rate is there, and no
  # other row is rewritten.
  #
  # Acceptance criteria:
  # - A buy whose price the import rounded, 7 at 114.29 EUR with a cash of 806
  #   (fees 5, taxes 1), gains 800 EUR and 1,000 USD, not the 800.03 its
  #   quantity x price gives.
  # - Untouched, and no candidate at all: a trade in its account's own
  #   currency; one booked by hand with its legs; one that carries a rate, a
  #   settlement or the security's amount alone; one stored in a third
  #   currency, with a rate or without any leg, although a rate of that
  #   currency is stored.
  # - The mix task narrows with the same set.
  test "only a row in its account's currency without any leg is derived", %{world: world} do
    put_rate!("USD", @day, "1.25")
    put_rate!("CHF", @day, "0.90")
    rounded = import_buy!(world, Map.merge(@cash, %{quantity: "7", price: "114.29"}))

    # As a database stored it before the ledger refused one (#1199).
    francs = %{
      type: "buy",
      date: @day,
      quantity: Decimal.new("10"),
      price: Decimal.new("90"),
      fees: Decimal.new("0"),
      gross_amount: Decimal.new("850"),
      currency_code: "CHF"
    }

    euro = create_security!(name: "Backfill EU Equity", ticker: "BEU")
    in_francs = Map.put(francs, :settlement_fx_rate, Decimal.new("0.944444"))
    sale = [type: "sell", quantity: "5", price: "120", settled: "480", gross: "480", date: @day]

    untouched = [
      import_buy!(world, %{security_id: euro.id}),
      cross_trade!(world, world.security, sale),
      import_buy!(world, Map.put(@cash, :settlement_fx_rate, "0.79")),
      import_buy!(world, Map.put(@cash, :settlement_amount, "800")),
      import_buy!(world, Map.put(@cash, :security_amount, "1000")),
      store_booking!(world, world.security, in_francs),
      store_booking!(world, world.security, francs)
    ]

    before = {Enum.map(untouched, &legs/1), journal(untouched)}

    # Not the re-check under the lock keeps them out (skipped_changed).
    assert {:ok, %{updated: 1, skipped_no_rate: 0, skipped_changed: 0}} = run()
    assert legs(rounded) == ~w(800.000000 1000.000000 0.800000)
    assert length(updates([rounded])) == 1
    assert {Enum.map(untouched, &legs/1), journal(untouched)} == before

    assert run_task() =~ "rows updated:          0\n"
    assert {Enum.map(untouched, &legs/1), journal(untouched)} == before
  end

  # User story (#1196; the same point, review round B1):
  # As the operator who enters the broker's legs on an imported booking while
  # a backfill runs,
  # I want the backfill to leave a booking alone once it carries a leg, even
  # when it read it without one a moment earlier,
  # so that the broker's rate I typed is never replaced by the hub's.
  #
  # Acceptance criteria: all three figures entered, or any one of them alone,
  # stay as entered; the row counts as changed, and only my edit is journaled.
  test "a leg stored after the candidate read is never overwritten", %{world: world} do
    put_rate!("USD", @day, "1.25")
    broker = %{settlement_amount: "800", security_amount: "1012.66", settlement_fx_rate: "0.79"}

    for {row, entered, kept} <- [
          {"all three", broker, ~w(800.000000 1012.660000 0.790000)},
          {"the security's amount", %{security_amount: "1012.66"}, [nil, "1012.660000", nil]},
          {"the settlement", %{settlement_amount: "799.99"}, ["799.990000", nil, nil]},
          {"the rate", %{settlement_fx_rate: "0.79"}, [nil, nil, "0.790000"]}
        ] do
      buy = import_buy!(world, @cash)
      {:ok, summary} = across_edit(buy, entered, &run/0)
      assert counts(summary) == {0, 0, 1}, row
      assert legs(buy) == kept, row
      assert [%{actor_label: nil}] = updates([buy]), row
    end
  end

  # User story (#1196; the same point, the lock table's row 17):
  # As the operator who corrects an imported booking's cash by a cent while a
  # backfill runs,
  # I want the backfill to leave that booking for a re-run,
  # so that no leg is stored a cent off the cash the booking carries, inside
  # the guard's tolerance where nothing would refuse it.
  #
  # Acceptance criteria:
  # - With the cash set from 806.00 to 806.01 right after the candidate read,
  #   or the price from 80 to 81 where no cash is stored, the run derives
  #   nothing and counts the row as changed.
  # - A re-run reads the legs off the row as stored then: 800.01 EUR and
  #   1,000.0125 USD, or 810 EUR and 1,012.50 USD.
  test "a booking edited after the candidate read gains no leg until a re-run",
       %{world: world} do
    put_rate!("USD", @day, "1.25")

    for {row, booked, edit, legs} <- [
          {"its cash", @cash, %{gross_amount: "806.01"}, ~w(800.010000 1000.012500 0.800000)},
          {"its price", %{}, %{price: "81"}, ~w(810.000000 1012.500000 0.800000)}
        ] do
      buy = import_buy!(world, booked)
      {:ok, summary} = across_edit(buy, edit, &run/0)
      assert counts(summary) == {0, 0, 1}, row
      assert legs(buy) == [nil, nil, nil], row
      assert [%{actor_label: nil}] = updates([buy]), row

      {:ok, summary} = run()
      assert counts(summary) == {1, 0, 0}, row
      assert legs(buy) == legs, row
    end
  end

  # User story (#1196; the same point):
  # As the operator who deletes an imported booking while a backfill runs,
  # I want the backfill to pass over the booking that is gone and derive the
  # rest,
  # so that the run answers its counts instead of failing on it.
  test "a booking deleted after the candidate read is passed over, the rest derived",
       %{world: world} do
    put_rate!("USD", @day, "1.25")
    deleted = import_buy!(world)
    kept = import_buy!(world)
    delete = fn -> Ledger.delete_transaction(Actor.owner_ui(), deleted) end

    {:ok, summary} = across(delete, &run/0)
    assert counts(summary) == {1, 0, 1}
    assert legs(kept) == ~w(800.000000 1000.000000 0.800000)
    assert Ledger.get_transaction(deleted.id) == nil
  end

  # User story (#1196, review round: the task's summary):
  # As the maintainer running `mix portfolixir.backfill_settlement_legs`,
  # I want its summary to count the rows it passed over because they changed
  # after it read them,
  # so that every row is accounted for.
  test "the task counts the rows it passed over because they changed", %{world: world} do
    put_rate!("USD", @day, "1.25")
    broker = %{settlement_amount: "800", security_amount: "1012.66", settlement_fx_rate: "0.79"}
    output = world |> import_buy!() |> across_edit(broker, &run_task/0)

    assert output =~ "rows updated:          0\n"
    assert output =~ "skipped (no rate):     0\n"
    assert output =~ "skipped (changed):     1\n"
  end
end
