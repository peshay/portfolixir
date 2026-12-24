defmodule Portfolixir.Imports.RefusedRowBookedTest do
  # Risk-tier: import idempotency (ADR-0036). A row the preview refuses with
  # a remedy ("book it by hand", ADR-0053 A5, A8, A9) must not send the
  # operator to book what the ledger already holds: under the row's content
  # hash, because an earlier importer booked it, or by its figures (Sprint 22
  # R3, #1219; board ux-design-2026-11-01-sprint22/03 ③; ADR-0053's note of
  # 2026-11-01), because it was entered by hand or its export drifted since.
  #
  # Every name and amount is synthetic.
  #
  # async: false: other import tests read the same stored exports, and two
  # inserts of one ISIN wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, cash!: 2, cash_transfer!: 5, delivery!: 5, sell!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios

  @see "see “A negative tax inside a row” in the product documentation."

  # `preview` with the row it refuses among its entries, as it was booked
  # before the refusal: the would-be entry kept beside the row error.
  defp with_refused(%Preview{refused_credits: [%{entry: refused}]} = preview),
    do: %{preview | entries: preview.entries ++ [refused]}

  # A worthless position sold at a nominal price, its loss refunding tax.
  defp nominal_sale_csv do
    csv([
      "2024-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Test-Cash;;;",
      "2024-01-15 10:01:00;Kauf;Arbolia Inc.;100;2,00;200,00;5,90;;205,90;Test-Depot;Test-Cash;;",
      "2024-06-14 15:30:00;Verkauf;Arbolia Inc.;100;0,01;1,00;5,90;-25,00;20,10;" <>
        "Test-Depot;Test-Cash;;"
    ])
  end

  # User story (#1118, #1193, #1188, #1177; ADR-0053 A8, A9, A10; boards
  # ux-design-2026-10-07/01-import-preview ③ and ux-design-2026-10-09/
  # 07-imports ①):
  # As the operator whose instance imported a row before the importer refused
  # it (a sale its tax refund leaves nothing of, a transfer with a refund, a
  # purchase with a negative fee),
  # I want a re-drop of the export to say that the row is already imported,
  # so that I do not follow the refusal's remedy and book it twice.
  #
  # Acceptance criteria:
  # - In the portfolio that holds the booking, the row error keeps the
  #   refusal's figures and points to the correction's list where that lists
  #   the row (its cash differs), else says that it cannot be corrected here,
  #   with the fees as stored. The apply books nothing twice.
  # - In a portfolio that never imported it, the row error keeps its remedy.
  test "a refused row says it is already imported where its booking is stored" do
    listed = "— already imported; listed under “Already imported, with a different amount”."

    transfer =
      "a transfer moves cash between two accounts, and a refund split off it would land on " <>
        "one side only #{listed}"

    # A year earlier than the JSON export: equal rows of another portfolio
    # would be held back.
    transfer_csv = String.replace(fixture!("k17_transfer_negative_tax.csv"), "2026-", "2025-")

    # The sales stood under the older cash reading, the rest as read today.
    rows = [
      {"k19_refused_sale.json", fixture!("k19_refused_sale.json"), &old_reading/1, 3,
       "sell with Gesamtpreis 20.10 and a tax refund of 25.00: -4.90 would remain for the " <>
         "sale #{listed}"},
      {"the same sale as a PP CSV", nominal_sale_csv(), &old_reading/1, 4,
       "sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for the " <>
         "sale #{listed}"},
      {"k17_transfer_negative_tax.json", fixture!("k17_transfer_negative_tax.json"), & &1, 2,
       "transfer with a tax refund of 5.00: #{transfer}"},
      {"the same transfer as a PP CSV", transfer_csv, & &1, 3,
       "transfer with a tax refund of 5,00: #{transfer}"},
      {"k18_negative_fee.json", fixture!("k18_negative_fee.json"), & &1, 2,
       "booking with a negative fee (-2.00): the import does not book a fee refund yet — " <>
         "already imported with fees of 7.00, and it cannot be corrected here. Do not enter " <>
         "the booking again; #{@see}"}
    ]

    elsewhere = base_world(name: "Never imported").portfolio

    for {name, body, reading, row, message} <- rows do
      preview = %{preview!(body) | source_filename: name}
      assert [%{row: ^row, message: remedy}] = preview.errors
      refute remedy == message

      holder = base_world(name: name).portfolio
      apply!(reading.(with_refused(preview)), holder)

      assert {name, Imports.row_errors(preview, portfolio_id: holder.id)} ==
               {name, [%{row: row, message: message}]}

      assert {name, Imports.row_errors(preview, portfolio_id: elsewhere.id)} ==
               {name, preview.errors}

      assert {name, Enum.uniq(Map.values(redrop!(preview, holder)))} == {name, [:hash]}
    end
  end

  # User story (#1118; ADR-0050 §3 and its amendment of 2026-10-07, point 1:
  # "held by a live transaction or a retired hash"):
  # As the operator whose nominal sale, imported before A5 refused such a
  # row, was then removed by a merge as a duplicate of an equal sale,
  # I want a re-drop of the export to say the row is already imported,
  # so that I do not enter by hand a sale the merge already kept once.
  test "a refused row whose booking a merge retired says it is already imported" do
    portfolio = base_world(name: "Merged since").portfolio
    preview = preview!(fixture!("k19_refused_sale.json"))

    %Preview{entries: [deposit, purchase, sale]} = old = old_reading(with_refused(preview))
    twin = %{sale | source_row: 4, pp_account_name: "Cash Neu", companion_entries: []}
    result = apply!(%{old | entries: [deposit, purchase, sale, twin]}, portfolio)
    assert result.created_transactions == 5

    accounts =
      Map.new(Portfolios.list_cash_accounts_for_portfolio(portfolio.id), &{&1.name, &1.id})

    %{"Test-Cash" => source, "Cash Neu" => target} = accounts
    {:ok, merge} = Lifecycle.preview_cash_merge(source, target)
    assert [_sales] = merge.key_equal_pairs

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), source, target, %{
        plan_digest: merge.plan_digest,
        collapse_key_equal: true
      })

    assert [%RetiredImportHash{reason: :collapsed_duplicate}] = Repo.all(RetiredImportHash)

    assert Imports.row_errors(preview, portfolio_id: portfolio.id) == [
             %{
               row: 3,
               message:
                 "sell with Gesamtpreis 20.10 and a tax refund of 25.00: -4.90 would remain " <>
                   "for the sale — already imported, and it cannot be corrected here. Do not " <>
                   "book the sale again; #{@see}"
             }
           ]
  end

  # User story (#1219):
  # As the operator dropping an export again after I booked a refused row
  # by hand, as its warning told me,
  # I want the warning to say that the row is already booked and name the
  # booking it found, instead of telling me again to book it by hand,
  # so that following the preview never books one purchase twice.
  #
  # Acceptance criteria:
  # - Before any hand booking, both refused rows keep their remedy (no
  #   `booked`).
  # - A hand purchase whose cash differs (10 at 100.10 with fees 3.00,
  #   Test-Cash -1004.00) is not the row's booking: row 3 keeps its remedy.
  # - The remedy's booking (10 Arbolia Inc. at 100.00 with fees 3.00 on
  #   2026-03-03, Test-Cash -1003.00, the cash Portfolio Performance shows)
  #   is found: row 3 names it, by hand, with its kind, its head and the
  #   sentence that ends it ("Do not enter the booking again."); row 4,
  #   with no match, keeps its remedy.
  # - A second equal hand booking makes two matches: row 3 names both and
  #   chooses neither.
  # - A booking another row of the file holds by its content hash is never
  #   the refused row's.
  # - The inbound delivery, which moves no cash, is found by its security,
  #   depot, date and quantity: a hand delivery of 4 shares names it, one of
  #   5 does not.
  test "a refused row whose booking exists names it instead of its remedy" do
    world = base_world(cash_name: "Test-Cash", depot_name: "Test-Depot")
    arbolia = %{"name" => "Arbolia Inc.", "isin" => "DE000ACME016", "currency" => "EUR"}
    accounts = {"Test-Depot", "Test-Cash"}
    fee = &%{"type" => "FEE", "amount" => num(&1)}

    history = [
      deposit("Test-Cash", "2000.00", "2026-02-02"),
      purchase(accounts, arbolia, {"5", "501.00"}, "2026-02-04", %{"units" => [fee.("1.00")]})
    ]

    # Row 3: K18's purchase, a FEE unit of -2.00 (A9); row 4: K16's inbound
    # delivery with a TAX unit of -0.40 (A8), for which nothing is booked.
    refused = [
      purchase(accounts, arbolia, {"10", "1003.00"}, "2026-03-03", %{
        "units" => [fee.("5.00"), fee.("-2.00")]
      }),
      accounts
      |> purchase(arbolia, {"4", "999.60"}, "2026-03-04", %{
        "type" => "INBOUND_DELIVERY",
        "units" => [%{"type" => "TAX", "amount" => num("-0.40")}]
      })
      |> Map.delete("account")
    ]

    apply!(parse!(json(history)), world.portfolio)
    [security] = Catalog.list_securities()

    preview = preview!(json(history ++ refused))
    errors = fn -> Imports.row_errors(preview, portfolio_id: world.portfolio.id) end

    by_hand = fn price ->
      buy!(world, security, date: ~D[2026-03-03], quantity: "10", price: price, fees: "3.00")
    end

    assert Enum.map(preview.errors, & &1.row) == [3, 4]
    assert booked(errors.(), 3) == nil
    assert booked(errors.(), 4) == nil

    by_hand.("100.10")
    assert booked(errors.(), 3) == nil

    hand = by_hand.("100.00")
    assert Decimal.equal?(Ledger.Projection.cash_amount(hand), Decimal.new("-1003.00"))

    [row3, row4] = errors.()
    assert row3.booked.bookings |> Enum.map(& &1.id) == [hand.id]

    assert row3.booked.head ==
             "booking with a negative fee (-2.00): the import does not book a fee refund yet"

    assert row3.booked.again == "Do not enter the booking again."
    assert row3.message == hd(preview.errors).message
    refute Map.has_key?(row4, :booked)

    twin = by_hand.("100.00")
    assert booked(errors.(), 3) == [hand.id, twin.id]

    # A row of the file whose content hash a stored booking holds claims
    # that booking: it is that row's, never the refused row's. The twin
    # stands in for such a booking, under the hash of the file's row 5.
    claimed = preview!(json(history ++ refused ++ [deposit("Test-Cash", "50.00", "2026-03-05")]))
    [late] = Enum.filter(claimed.entries, &(&1.source_row == 5))
    [[hash | _]] = Imports.Applier.row_hashes([late], world.portfolio.id)
    overwrite!(twin, import_hash: hash)

    assert claimed
           |> Imports.row_errors(portfolio_id: world.portfolio.id)
           |> booked(3) == [hand.id]

    delivery!(world, "inbound_delivery", security, "5", ~D[2026-03-04])
    assert booked(errors.(), 4) == nil

    delivery = delivery!(world, "inbound_delivery", security, "4", ~D[2026-03-04])
    assert booked(errors.(), 4) == [delivery.id]
  end

  # User story (#1219; ADR-0053, the note of 2026-11-01: the cash on each
  # account the booking moves):
  # As the operator who booked a refused transfer or a refused sale by hand,
  # as its warning told me,
  # I want the next drop to name that booking too, also after I renamed one of
  # its accounts,
  # so that I do not book the transfer or the sale a second time.
  #
  # Acceptance criteria:
  # - Row 2, a transfer of 100.00 with a tax refund of 5.00, is the transfer
  #   that takes 100.00 from Test-Cash and gives it to Test-Savings, never one
  #   of 105.00.
  # - Row 3, a sale of 10 for 997.00 with fees of 5.00 and -2.00, is the sale
  #   that credits 997.00 (10 at 100.00 less 3.00), never one of 998.00.
  # - Test-Savings renamed is still the row's account, by its former name.
  test "a refused transfer or sale names the booking that moves its cash" do
    world = base_world(cash_name: "Test-Cash", depot_name: "Test-Depot")
    savings = cash!(world.portfolio, "Test-Savings")
    arbolia = %{"name" => "Arbolia Inc.", "isin" => "DE000ACME016", "currency" => "EUR"}
    accounts = {"Test-Depot", "Test-Cash"}
    held = purchase(accounts, arbolia, {"30", "3000.00"}, "2026-02-04")
    apply!(parse!(json([held])), world.portfolio)
    [security] = Catalog.list_securities()

    transfer =
      deposit("Test-Cash", "100.00", "2026-02-10", %{
        "type" => "CASH_TRANSFER",
        "otherAccount" => "Test-Savings",
        "units" => [%{"type" => "TAX", "amount" => num("-5.00")}]
      })

    sale =
      purchase(accounts, arbolia, {"10", "997.00"}, "2026-03-03", %{
        "type" => "SALE",
        "units" => for(fee <- ~w(5.00 -2.00), do: %{"type" => "FEE", "amount" => num(fee)})
      })

    preview = preview!(json([held, transfer, sale]))
    errors = fn -> Imports.row_errors(preview, portfolio_id: world.portfolio.id) end
    assert Enum.map(preview.errors, & &1.row) == [2, 3]

    moved = &cash_transfer!(world, world.cash, savings, &1, ~D[2026-02-10])

    sold =
      &sell!(world, security, date: ~D[2026-03-03], quantity: "10", price: &1, fees: "3.00")

    moved.("105.00")
    sold.("100.10")
    assert {booked(errors.(), 2), booked(errors.(), 3)} == {nil, nil}

    {:ok, _} = Portfolios.update_cash_account(Actor.owner_ui(), savings, %{name: "Reserve"})
    [transferred, credited] = [moved.("100.00"), sold.("100.00")]
    assert {booked(errors.(), 2), booked(errors.(), 3)} == {[transferred.id], [credited.id]}
  end

  defp booked(errors, row) do
    case Enum.find(errors, &(&1.row == row)) do
      %{booked: %{bookings: bookings}} -> Enum.map(bookings, & &1.id)
      %{} -> nil
    end
  end
end
