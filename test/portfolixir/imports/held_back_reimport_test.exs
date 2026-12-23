defmodule Portfolixir.Imports.HeldBackReimportTest do
  # ADR-0050, the amendment of 2026-11-01 (#1313; risk-tier: import
  # idempotency, ADR-0036). The content hash covers the portfolio, so a file
  # first imported into another portfolio used to preview as new on the
  # Imports page, which books into the default portfolio (ADR-0024), and one
  # confirm booked the history twice. The preview reads the hashes of every
  # portfolio, names a row already imported elsewhere and holds it back by
  # default; the operator includes a portfolio's group deliberately, and the
  # apply judges again under its locks.
  #
  # The identities X1, X2 and X3 of the amendment have one test each. Every
  # name, ISIN and amount is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [store_cash!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  setup do
    # The default portfolio the Imports page books into is the first one.
    %{main: portfolio!("Hauptportfolio"), bonds: portfolio!("Anleihen")}
  end

  defp portfolio!(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end

  # --- the exports ----------------------------------------------------------------

  defp bond do
    %{
      "name" => "Larkspur Rail AG 4,00 % Anleihe 2031",
      "isin" => isin("XH", 1),
      "currency" => "EUR"
    }
  end

  # Four rows: a deposit, a bond buy and two coupons.
  defp history, do: first_half() ++ [coupon("2026-06-30"), coupon("2026-09-30")]

  defp first_half do
    [deposit("Coupon-Cash", "10000.00", "2026-03-12"), buy({"100", "9950.00"}, %{})]
  end

  defp buy(amounts, fields) do
    fields = Map.put(fields, "time", "10:00")
    purchase({"Coupon-Depot", "Coupon-Cash"}, bond(), amounts, "2026-03-13", fields)
  end

  defp coupon(date),
    do: interest("Coupon-Cash", "200.00", date, %{"time" => "09:30", "security" => bond()})

  defp export(rows), do: parse!(json(rows))

  # The Imports page's confirm, and what it wrote: the mapped apply, bound to
  # the default portfolio, every file name resolved as the prefill resolves it.
  defp confirm(preview, include \\ []) do
    {{:ok, %Result{} = result}, written} =
      attempt(preview, %{cash_accounts: %{}, depots: %{}, include_portfolios: include})

    {result, written}
  end

  # The ledger stores amounts at six places.
  defp booked(portfolio) do
    portfolio.id
    |> Ledger.list_transactions_for_portfolio()
    |> Enum.map(&{&1.type, Decimal.to_string(&1.gross_amount)})
    |> Enum.sort()
  end

  # User story (#1313; ADR-0050 as amended on 2026-11-01, X1 and point 3):
  # As the operator whose bond history an agent imported into "Anleihen",
  # I want the Imports page to name that history when I drop the file again,
  # so that one confirm does not book it a second time in my main portfolio.
  #
  # Acceptance criteria:
  # - Previewed before the agent's import, every row counts new. After it,
  #   every row reads "already imported into Anleihen", none of them new, in
  #   one group for that portfolio; the hash layers alone say the same.
  # - The confirm of that same preview judges again: it writes nothing, and
  #   its result counts the rows as held back and names their portfolio.
  test "X1: a file imported into another portfolio, before or after the preview, is held back", %{
    bonds: bonds
  } do
    preview = export(history())
    assert Imports.reimport_counts(preview).total.new == 4

    assert apply!(preview, bonds).created_transactions == 4
    counts = Imports.reimport_counts(preview)

    assert %{held_back: 4, new: 0} = counts.total
    assert counts.cash_accounts["Coupon-Cash"].held_back == 4
    assert counts.depots["Coupon-Depot"].held_back == 1

    assert [%{portfolio_name: "Anleihen", count: 4, included: false} = group] = counts.held_back
    assert group.portfolio_id == bonds.id

    assert Enum.map(group.entries, &Decimal.to_string(&1.gross_amount)) ==
             ["10000.00", "9950.00", "200.00", "200.00"]

    assert Imports.reimport_counts(preview, dry_run: false).total.held_back == 4

    {result, written} = confirm(preview)
    assert written == %{}

    assert Enum.map(result.held_back_entries, &{&1.portfolio_id, &1.portfolio_name}) ==
             List.duplicate({bonds.id, "Anleihen"}, 4)
  end

  # User story (#1313; ADR-0050 as amended on 2026-11-01, X2):
  # As the operator who keeps the history in two portfolios on purpose,
  # I want to take the held-back group over deliberately,
  # so that the second copy is my choice and is still booked only once.
  #
  # Acceptance criteria:
  # - With "Anleihen" included the four rows book into the main portfolio,
  #   each once, with the file's exact amounts.
  # - A third drop of the file books nothing: the main portfolio's own hash
  #   holds every row now.
  test "X2: an included group books once, and a third drop books nothing", %{
    main: main,
    bonds: bonds
  } do
    preview = export(history())
    apply!(preview, bonds)

    included = Imports.reimport_counts(preview, include_portfolios: [bonds.id])
    assert %{held_back: 0, new: 4} = included.total
    assert [%{included: true, count: 4}] = included.held_back

    {result, written} = confirm(preview, [bonds.id])
    assert %{bookings: 4, cash_accounts: 1, depots: 1} = written
    assert result.held_back_entries == []

    assert booked(main) == [
             {"buy", "9950.000000"},
             {"deposit", "10000.000000"},
             {"interest", "200.000000"},
             {"interest", "200.000000"}
           ]

    assert booked(bonds) == booked(main)

    assert %{total: %{hash: 4}, held_back: []} = Imports.reimport_counts(preview)

    {again, written} = confirm(preview)
    assert written == %{}
    assert again.already_imported.hash == 4
    assert again.held_back_entries == []
  end

  # User story (#1313; ADR-0050 as amended on 2026-11-01, X3):
  # As the operator whose file is half in "Anleihen" and half new,
  # I want the new half booked and the other half held back,
  # so that nothing books twice and nothing new is lost.
  #
  # Acceptance criteria:
  # - The two coupons book into the main portfolio; the deposit and the buy
  #   are held back.
  # - Taken over once "Anleihen" holds the coupons too, its group lists and
  #   counts the two rows the confirm books, not those the main portfolio
  #   holds.
  test "X3: a half-imported file books its new half and holds back the rest", %{
    main: main,
    bonds: bonds
  } do
    apply!(export(first_half()), bonds)
    preview = export(history())

    counts = Imports.reimport_counts(preview)
    assert %{held_back: 2, new: 2} = counts.total
    assert [%{portfolio_name: "Anleihen", count: 2}] = counts.held_back

    {result, _written} = confirm(preview)
    assert result.created_transactions == 2
    assert length(result.held_back_entries) == 2
    assert booked(main) == [{"interest", "200.000000"}, {"interest", "200.000000"}]

    apply_beside!(preview, bonds)
    counts = Imports.reimport_counts(preview, include_portfolios: [bonds.id])
    assert %{hash: 2, new: 2, held_back: 0} = counts.total
    assert [%{included: true, count: 2, entries: entries}] = counts.held_back
    assert Enum.map(entries, & &1.kind) == ["deposit", "buy"]
    assert {%{created_transactions: 2}, _written} = confirm(preview, [bonds.id])
  end

  # User story (#1313):
  # As the operator whose purchase with a tax refund is already in "Anleihen",
  # I want the held-back group to count the file's one row and list it once,
  # with the cash the file states,
  # so that the group reads as the file I dropped, not as the split it books.
  #
  # Acceptance criteria:
  # - A purchase whose cash, 1000.00, carries a tax refund of 10.00 is booked
  #   as a purchase of 1010.00 and a refund (ADR-0053 A1). The group counts 1
  #   entry and lists the purchase alone, its refund folded into it: the cash
  #   cell reads 1000.00, the file's `amount`.
  # - The apply still holds the refund back with its row, and the done page's
  #   count of file rows reads 1.
  test "a held-back row with a split-off refund counts and lists as the file's one row", %{
    bonds: bonds
  } do
    refund = %{"type" => "TAX", "amount" => num("-10.00")}
    preview = export([buy({"10", "1000.00"}, %{"units" => [refund]})])
    assert apply!(preview, bonds).created_transactions == 2

    assert [%{count: 1, entries: [entry]}] = Imports.reimport_counts(preview).held_back
    assert %{kind: "buy", companion_entries: [refund]} = entry
    assert Decimal.equal?(entry.gross_amount, Decimal.new("1010.00"))
    assert Decimal.equal?(refund.gross_amount, Decimal.new("10.00"))
    assert Decimal.equal?(Imports.RefusedMatch.cash_cell(entry), Decimal.new("1000.00"))

    {result, written} = confirm(preview)
    assert written == %{}
    assert [false, true] = Enum.sort(Enum.map(result.held_back_entries, & &1.companion))
  end

  # User story (#1313):
  # As the operator whose file is already in "Anleihen" while the catalog no
  # longer knows its security as the file names it,
  # I want those rows counted as held back, not as unresolved, and to create
  # nothing,
  # so that the done page tells me they are imported elsewhere, and a row the
  # confirm does not book leaves no security behind.
  #
  # Acceptance criteria:
  # - With the stored security's ISIN changed since, the file's rows on it
  #   would need a decision (a stronger-identifier veto); with its name
  #   changed too, the file's security would be created. Either way the
  #   confirm holds all four rows back and writes nothing.
  test "a held-back row neither waits for a decision nor creates a security", %{bonds: bonds} do
    preview = export(history())
    apply!(preview, bonds)
    [security] = Catalog.list_securities()

    for {changes, status} <- [
          {%{isin: isin("XH", 2)}, :needs_decision},
          {%{name: "Quillfield Holdings SE"}, :create}
        ] do
      {:ok, _changed} = Catalog.update_security(Actor.owner_ui(), security, changes)
      assert [%{status: ^status}] = Imports.resolve_securities(preview).resolutions

      {result, written} = confirm(preview)
      assert {status, written} == {status, %{}}
      assert {status, result.unresolved_entries} == {status, []}
      assert {status, length(result.held_back_entries)} == {status, 4}
    end
  end

  # User story (#1313; ADR-0050 §4):
  # As the operator whose main portfolio holds two cash accounts of one name
  # from before the name guard,
  # I want a file already in "Anleihen" held back, not refused for that name,
  # so that I am not asked to choose an account no row needs.
  test "a held-back row needs no choice between two accounts of its name", %{
    main: main,
    bonds: bonds
  } do
    preview = export([deposit("Coupon-Cash", "10000.00", "2026-03-12")])
    apply!(preview, bonds)
    for _twin <- 1..2, do: store_cash!(main, "Coupon-Cash")

    assert {%{held_back_entries: [%{row: 1, portfolio_name: "Anleihen"}]}, written} =
             confirm(preview)

    assert written == %{}
  end
end
