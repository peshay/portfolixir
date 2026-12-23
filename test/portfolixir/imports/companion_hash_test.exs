defmodule Portfolixir.Imports.CompanionHashTest do
  # Risk-tier: idempotency (ADR-0036; ADR-0029 as amended for F37): a tax
  # refund the parser splits off a row is hashed with that row and checked by
  # its own hashes.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.WorldFixtures

  @security %{"name" => "Synthetic AG", "isin" => isin("XO", 1), "currency" => "EUR"}

  setup do
    %{portfolio: WorldFixtures.base_world().portfolio}
  end

  # A purchase of 20 for 1,000.00, row 1 of most files here.
  defp bought(account \\ "Cash"),
    do: purchase({"Depot", account}, @security, {"20", "1000.00"}, "2024-05-01")

  # A sale that books 50.00 a share and, split off it, a tax refund of 12.00.
  defp sold(shares, amount, fields \\ %{}) do
    refund = %{"type" => "TAX", "amount" => num("-12.00")}
    fields = Map.merge(%{"type" => "SALE", "units" => [refund]}, fields)
    purchase({"Depot", "Cash"}, @security, {shares, amount}, "2024-05-02", fields)
  end

  # `preview` with `change` made to the entry of `row`.
  defp changed(preview, row, change) do
    entries = for e <- preview.entries, do: if(e.source_row == row, do: change.(e), else: e)
    %{preview | entries: entries}
  end

  defp without_refund(entry), do: %{entry | companion_entries: []}

  defp bookings(portfolio, type) do
    portfolio.id
    |> Ledger.list_transactions_for_portfolio()
    |> Enum.filter(&(&1.type == type))
  end

  # Every booking of the portfolio as {type, cash}.
  defp booked(portfolio) do
    for %{type: type, gross_amount: cash} <- Ledger.list_transactions_for_portfolio(portfolio.id),
        do: {type, digits(cash)}
  end

  defp counted(preview, portfolio) do
    %{total: total} = Imports.reimport_counts(preview, portfolio_id: portfolio.id)
    Map.reject(total, fn {_layer, rows} -> rows == 0 end)
  end

  defp layers(result), do: Map.new(result.duplicate_entries, &{&1.row, &1.layer})

  # User story (E25 S5, F37):
  # As the operator whose export splits a tax refund off two different sales,
  # I want both refunds booked,
  # so that a refund is never skipped as "already imported" because another
  # sale carried an equal one.
  test "two different parents with equal refunds book both", %{portfolio: portfolio} do
    preview = parse!(json([bought(), sold("5", "262.00"), sold("10", "512.00")]))

    assert %{created_transactions: 5, duplicate_entries: []} = apply!(preview, portfolio)
    assert [one, other] = bookings(portfolio, "tax_refund")
    refute one.import_hash == other.import_hash

    assert redrop!(preview, portfolio) |> Map.values() |> Enum.uniq() == [:hash]
  end

  # User story (E25 S5 and its review round, F37):
  # As the operator re-importing an export, its refund stored under today's
  # hash or, by an import before this change, as a row of its own,
  # I want the refund recognised, with its sale still stored and with the sale
  # deleted by hand,
  # so that the import books the sale again alone and nothing twice.
  test "a stored refund is recognised under either hash, its sale stored or deleted", %{
    portfolio: portfolio
  } do
    preview = parse!(json([bought(), sold("5", "262.00")]))
    apply!(preview, portfolio)

    [%{companion_entries: [companion]}] = Enum.filter(preview.entries, &(&1.kind == "sell"))
    [refund] = bookings(portfolio, "tax_refund")
    own_row = ImportHash.compute(companion, portfolio.id)
    refute refund.import_hash == own_row

    for {name, hash} <- [{"today's hash", refund.import_hash}, {"Sprint 15's hash", own_row}] do
      overwrite!(refund, import_hash: hash)

      assert {name, redrop!(preview, portfolio)} ==
               {name, %{1 => :hash, 2 => :hash, "2.tax_refund.1" => :hash}}

      [sale] = bookings(portfolio, "sell")
      {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), sale)
      assert {name, counted(preview, portfolio)} == {name, %{hash: 2, new: 1}}

      again = apply!(preview, portfolio)
      assert {name, again.created_transactions} == {name, 1}
      assert {name, layers(again)} == {name, %{1 => :hash, "2.tax_refund.1" => :hash}}

      assert {name, Enum.sort(booked(portfolio))} ==
               {name, [{"buy", "1000"}, {"sell", "250"}, {"tax_refund", "12"}]}
    end
  end

  # User story (E25 S5, F37; ADR-0050 §3):
  # As the operator,
  # I want a refund split off a row that cannot be imported to go with it, in
  # the preview's counts and in the import,
  # so that no refund books without its row, and the preview never promises
  # one the import will skip.
  #
  # Acceptance criteria:
  # - Both rows count as unimportable, in the total and under the row's cash
  #   account and depot, though the refund alone would be new.
  # - The import skips both; the refund's reason names its row.
  test "a refund split off a row that cannot be imported is not imported either", %{
    portfolio: portfolio
  } do
    %{entries: [sale]} = preview = parse!(json([sold("5", "262.00")]))
    unimportable = %{preview | entries: [%{sale | kind: "fee", gross_amount: nil}]}

    counts = Imports.reimport_counts(unimportable, portfolio_id: portfolio.id)
    assert %{unimportable: 2, new: 0, hash: 0} = counts.total
    assert %{unimportable: 2, new: 0} = counts.cash_accounts["Cash"]
    assert %{unimportable: 2, new: 0} = counts.depots["Depot"]
    assert counted(%{preview | entries: sale.companion_entries}, portfolio) == %{new: 1}

    result = apply!(unimportable, portfolio)
    assert result.created_transactions == 0
    assert [%{row: 1}, %{row: "1.tax_refund.1", reason: reason}] = result.skipped_entries
    assert reason =~ "row 1"
    assert booked(portfolio) == []
  end

  # User story (E25 S5 review round, F37):
  # As the operator who added a tax refund to a sale I had already imported,
  # I want the next import to book that refund,
  # so that a refund is never reported as already booked when nothing holds
  # it.
  #
  # Acceptance criteria:
  # - Its security no longer the one the preview showed, the import is refused
  #   as changed since then, and books nothing.
  test "a refund added to a sale already imported books on the next import", %{
    portfolio: portfolio
  } do
    preview = parse!(json([bought(), sold("5", "262.00")]))
    apply!(changed(preview, 2, &without_refund/1), portfolio)

    assert counted(preview, portfolio) == %{hash: 2, new: 1}

    assert %{resolutions: [%{key: key}]} = Imports.resolve_securities(preview)

    assert attempt(preview, %{portfolio_id: portfolio.id, approved_resolutions: %{}}) ==
             {{:error, {:resolution_diverged, key}}, %{}}

    result = apply!(preview, portfolio)
    assert result.created_transactions == 1
    assert layers(result) == %{1 => :hash, 2 => :hash}
    assert [_refund] = bookings(portfolio, "tax_refund")

    assert redrop!(preview, portfolio) |> Map.values() |> Enum.uniq() == [:hash]
  end

  # User story (E25 S5 review round, F37):
  # As the operator whose next export writes a sale's numbers with more
  # places,
  # I want its refund recognised by what it books,
  # so that a drifted export books no refund twice.
  test "a re-export whose sale drifted books no refund twice", %{portfolio: portfolio} do
    preview = parse!(json([bought(), sold("5", "262.00")]))
    apply!(preview, portfolio)
    more_places = &%{&1 | price: Decimal.new("50.0000001"), hash_price: nil}

    assert redrop!(changed(preview, 2, more_places), portfolio) ==
             %{1 => :hash, 2 => :economics, "2.tax_refund.1" => :economics}
  end

  # User story (E25 S5 review round, F37; ADR-0050 §3):
  # As the operator whose export lists one paper under its old and its new
  # ISIN, each row with a refund,
  # I want the refund collapsed with its row when its twin carries the same
  # one, and booked when its twin carries none,
  # so that the collapse neither doubles nor loses a refund.
  #
  # Acceptance criteria:
  # - The preview counts what collapses as already booked, never as new.
  # - One sale and one refund stand either way, both on the one security.
  test "a collapsed row's refund collapses with its twin's, and books when its twin has none" do
    [old_isin, new_isin] = [isin("XO", 2), isin("XO", 3)]
    security = WorldFixtures.create_security!(name: "Example AG", isin: old_isin, ticker: nil)
    {:ok, _} = Catalog.record_isin_change(Actor.owner_ui(), security, new_isin)

    # A year each: equal rows of another portfolio would be held back.
    rows = [
      {"the twin has the same refund", "2023-05-02", & &1, %{new: 2, economics: 2}},
      {"the twin has none", "2024-05-02", &without_refund/1, %{new: 2, economics: 1}}
    ]

    for {name, date, twin, counts} <- rows do
      portfolio = WorldFixtures.base_world(name: name).portfolio

      sales =
        for isin <- [old_isin, new_isin] do
          paper = %{"name" => "Example AG", "isin" => isin, "currency" => "EUR"}
          sold("5", "262.00", %{"date" => date, "security" => paper})
        end

      preview = changed(parse!(json(sales)), 1, twin)
      assert {name, counted(preview, portfolio)} == {name, counts}

      result = apply!(preview, portfolio)
      assert {name, [%{row: 2} | _]} = {name, result.collapsed_duplicates}

      assert {name, Enum.sort(booked(portfolio))} ==
               {name, [{"sell", "250"}, {"tax_refund", "12"}]}

      ids = Enum.map(Ledger.list_transactions_for_portfolio(portfolio.id), & &1.security_id)
      assert {name, Enum.uniq(ids)} == {name, [security.id]}
    end
  end

  # User story (ADR-0050 §3, §16 invariants 2 and 4; #884, #890):
  # As the operator who merged an obsolete cash account into its successor,
  # where the merge collapsed a split-off refund onto an equal refund the
  # successor already held,
  # I want the re-import of the export that still carries that refund to
  # recognise it by its retired hash,
  # so that the refund the merge removed never books again.
  #
  # Acceptance criteria:
  # - With the successor's refund deleted by hand afterwards, the re-import
  #   books that refund once more and still skips the retired one.
  test "a refund whose hash a merge retired is a reported skip with layer retired", %{
    portfolio: portfolio
  } do
    old = "Cash (old)"
    kept = %{"type" => "TAX_REFUND", "portfolio" => "Depot", "security" => @security}

    preview =
      parse!(
        json([
          bought(old),
          sold("5", "262.00", %{"account" => old}),
          deposit("Cash", "12.00", "2024-05-02", kept)
        ])
      )

    assert apply!(preview, portfolio).created_transactions == 4

    accounts =
      Map.new(Portfolios.list_cash_accounts_for_portfolio(portfolio.id), &{&1.name, &1.id})

    {:ok, merge} = Lifecycle.preview_cash_merge(accounts[old], accounts["Cash"])
    assert [_refund_pair] = merge.key_equal_pairs

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), accounts[old], accounts["Cash"], %{
        plan_digest: merge.plan_digest,
        collapse_key_equal: true
      })

    assert [refund] = bookings(portfolio, "tax_refund")

    assert redrop!(preview, portfolio) ==
             %{1 => :hash, 2 => :hash, "2.tax_refund.1" => :retired, 3 => :hash}

    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), refund)
    again = apply!(preview, portfolio)
    assert again.created_transactions == 1
    assert layers(again) == %{1 => :hash, 2 => :hash, "2.tax_refund.1" => :retired}

    assert Enum.sort(booked(portfolio)) ==
             [{"buy", "1000"}, {"sell", "250"}, {"tax_refund", "12"}]
  end
end
