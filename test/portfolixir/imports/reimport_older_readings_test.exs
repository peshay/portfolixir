defmodule Portfolixir.Imports.ReimportOlderReadingsTest do
  # Risk-tier: import idempotency (ADR-0036; ADR-0050 §2, "a file already
  # applied is a no-op"). What an instance holds from an import made under an
  # older reading of the file keeps being recognised: by the content hash it
  # was stored under or, where a re-export moved a field of that hash, by its
  # figures.
  #
  # The older rows are rebuilt from today's: `old_reading/1` gives the entries
  # as the importer booked them before ADR-0053, `overwrite!/2` a stored row
  # its older field. Every name and amount is synthetic.
  #
  # async: false: other import tests read the same stored exports, and two
  # inserts of one ISIN wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.WorldFixtures

  setup do
    %{portfolio: WorldFixtures.base_world().portfolio}
  end

  # A sale as the converter prompt writes it, its refund a negative Steuern
  # and the whole cash its Betrag; the deposit has no time of day.
  defp converter_csv do
    csv([
      "2023-03-01;Einlage;;;;1.100,00;;;;Converter-Cash;;;",
      "2023-03-04 10:01:00;Kauf;Bryonia plc;10;10,00;100,00;;;;Converter-Depot;Converter-Cash;;",
      "2023-06-14 15:30:00;Verkauf;Bryonia plc;10;10,00;130,00;5,00;-25,00;;" <>
        "Converter-Depot;Converter-Cash;;"
    ])
  end

  # A re-export whose every time of day moved, a JSON row without one given
  # one: no booked field changes.
  defp moved(body, name) do
    case Path.extname(name) do
      ".csv" ->
        Regex.replace(~r/^(\S+ \d\d:\d\d):00;/m, body, "\\1:01;")

      ".json" ->
        rows = Jason.decode!(body)["transactions"]

        json(
          for row <- rows, do: Map.update(row, "time", "00:59", &(binary_slice(&1, 0, 3) <> "59"))
        )
    end
  end

  # The stored bookings of one type as `{cash, price}`.
  defp stored(portfolio, type) do
    for %{type: ^type} = row <- Ledger.list_transactions_for_portfolio(portfolio.id) do
      {digits(row.gross_amount), digits(row.price)}
    end
    |> Enum.sort()
  end

  defp digits(nil), do: nil
  defp digits(number), do: number |> Decimal.normalize() |> Decimal.to_string(:normal)

  # User story (ADR-0053 §3, §4 and K3; its amendment's A3, A4, K11 and K13):
  # As the operator whose instance imported a Portfolio Performance export
  # before the importer booked its Gesamtpreis, and a negative tax once,
  # I want dropping that export again to book nothing, as I kept it or
  # exported afresh with a time of day moved,
  # so that the reading's change never books a row of mine twice.
  #
  # Acceptance criteria:
  # - Every row of the kept file, a split-off refund included, is a hash hit.
  # - A row whose time of day moved has another content hash and is found by
  #   its figures as they were stored: the older cash, the older price.
  # - The preview counts each row so, and no account, depot, security,
  #   booking or balance changes.
  test "a file stored under the older cash reading books nothing, dropped as it is or moved", %{
    portfolio: portfolio
  } do
    # The rows named have no time of day to move.
    files = [
      {"hash_pin.csv", fixture!("hash_pin.csv"), []},
      {"sale_with_negative_tax.json", fixture!("sale_with_negative_tax.json"), []},
      {"sample_with_negative_tax.json", fixture!("sample_with_negative_tax.json"), []},
      {"converter.csv", converter_csv(), [2]}
    ]

    for {name, body, _timeless} <- files,
        do: apply!(old_reading(parse!(body, name)), portfolio)

    # Stored as then: today's reading books 11, 95 at 10 and 105 of these.
    assert stored(portfolio, "dividend") == [{"10", nil}, {"11.54", nil}, {"181.49", nil}]
    assert stored(portfolio, "sell") == [{"120", "12.5"}, {"130", "10"}, {"725.8", "181.45"}]

    for {name, body, timeless} <- files do
      kept = redrop!(parse!(body, name), portfolio)
      assert {name, Enum.uniq(Map.values(kept))} == {name, [:hash]}

      by_figures = kept |> Map.drop(timeless) |> Map.new(fn {row, :hash} -> {row, :economics} end)
      drifted = redrop!(parse!(moved(body, name), name), portfolio)
      assert {name, drifted} == {name, Map.merge(kept, by_figures)}
    end
  end

  # User story (ADR-0053 §4 and its amendment's A4):
  # As the operator who imported an export under today's reading,
  # I want a re-export whose times of day moved to book nothing either,
  # so that a row's older cash and price are read beside the ones it booked,
  # never instead of them.
  test "a file stored under today's reading and dropped with its times moved books nothing", %{
    portfolio: portfolio
  } do
    for name <- ["hash_pin.csv", "sale_with_negative_tax.json"] do
      apply!(parse!(fixture!(name), name), portfolio)

      layers = redrop!(parse!(moved(fixture!(name), name), name), portfolio)
      assert {name, Enum.uniq(Map.values(layers))} == {name, [:economics]}
    end
  end

  # User story (#928, Sprint 21 α4; ADR-0051 I11, the amendment of
  # 2026-10-09, with ADR-0053 §4 and A4):
  # As the operator whose instance imported a bond's coupon before the
  # importer kept the bond with it,
  # I want a re-export whose coupon moved its time of day to book nothing,
  # so that a coupon stored without its bond is still recognised once the
  # importer stores the bond with every new one.
  #
  # Acceptance criteria:
  # - The coupon misses its content hash and is found by its figures, read
  #   with no security; every other row is a hash hit.
  # - The same holds for a coupon of a PP CSV stored under both older
  #   readings: without its bond, and with its Betrag, 400.00, as its cash.
  test "a coupon stored without its bond is found by its figures once its time moved", %{
    portfolio: portfolio
  } do
    taxed =
      csv([
        "2024-03-02 00:00:00;Einlage;;;;10.000,00;;;10.000,00;Taxed-Cash;;;",
        "2024-04-15 09:30:00;Zinsen;Larkspur Rail AG 4,00 % Anleihe 2031;;;400,00;;105,50;" <>
          "294,50;Taxed-Cash;;;"
      ])

    rows = [
      {"bond_coupon.json", fixture!("bond_coupon.json"), [security_id: nil],
       %{1 => :hash, 2 => :hash, 3 => :hash, 4 => :economics}},
      {"taxed_coupon.csv", taxed, [security_id: nil, gross_amount: Decimal.new("400.00")],
       %{2 => :hash, 3 => :economics}}
    ]

    for {name, body, as_then, layers} <- rows do
      apply!(parse!(body, name), portfolio)

      assert [coupon] =
               for(
                 %{type: "interest", security_id: bond} = row when bond != nil <-
                   Ledger.list_transactions_for_portfolio(portfolio.id),
                 do: row
               )

      overwrite!(coupon, as_then)

      late = String.replace(body, "09:30", "09:31")
      assert {name, redrop!(parse!(late, name), portfolio)} == {name, layers}
    end
  end

  # User story (#928, Sprint 21 α4; ADR-0051 I11 and point 4, ADR-0050 §6):
  # As the operator whose instance imported two bonds' equal coupons from one
  # file while the importer collapsed them into one booking,
  # I want dropping that file again to book nothing,
  # so that the importer no longer collapsing such a pair does not book the
  # second coupon now.
  #
  # Acceptance criteria:
  # - The file stored as it was then: the first coupon booked without its
  #   bond, the second collapsed onto it, its bond created. The first is a
  #   hash hit, the second is found by its figures, read with no security.
  test "a pair of equal coupons an earlier import collapsed books nothing when dropped again", %{
    portfolio: portfolio
  } do
    opening = deposit("Twin-Cash", "1000.00", "2025-01-02")

    [first, second] =
      for {name, isin} <- [
            {"Wrenfield Gardens AG 5,00 % Anleihe 2030", "XSWRENFLD206"},
            {"Larkspur Rail AG 4,00 % Anleihe 2031", "XSLARKSPUR33"}
          ] do
        bond = %{"name" => name, "isin" => isin, "currency" => "EUR"}
        interest("Twin-Cash", "50.00", "2026-05-15", %{"time" => "08:00", "security" => bond})
      end

    apply!(parse!(json([opening, first])), portfolio)
    overwrite!(Repo.get_by!(Transaction, type: "interest"), security_id: nil)
    WorldFixtures.create_security!(name: second["security"]["name"], isin: "XSLARKSPUR33")

    assert redrop!(parse!(json([opening, first, second])), portfolio) ==
             %{1 => :hash, 2 => :hash, 3 => :economics}
  end

  # User story (E25 S5, F36):
  # As the operator re-importing an export I imported before the content hash
  # escaped its separator,
  # I want every row the database holds recognised by the hash it was stored
  # under, a name carrying the separator included,
  # so that nothing books twice.
  #
  # Acceptance criteria:
  # - A row whose account name carries the separator is a hash hit under the
  #   Sprint 15 formula's hash; a row without it is stored under the same
  #   hash as before.
  test "a row stored under the Sprint 15 hash is a hash hit", %{portfolio: portfolio} do
    preview =
      parse!(
        json([deposit("Cash | EUR", "5000", "2024-01-10"), deposit("Cash", "7", "2024-01-10")])
      )

    apply!(preview, portfolio)
    [%Entry{} = piped, plain] = preview.entries
    older = ImportHash.legacy(piped, portfolio.id)
    assert is_binary(older)
    assert ImportHash.legacy(plain, portfolio.id) == nil

    Transaction
    |> Repo.get_by!(import_hash: ImportHash.compute(piped, portfolio.id))
    |> overwrite!(import_hash: older)

    assert redrop!(preview, portfolio) == %{1 => :hash, 2 => :hash}
  end

  # User story (E25 S5, F36):
  # As an operator whose export carries the separator in account names,
  # I want two different rows to book as two rows,
  # so that one is never skipped as already imported because of the other.
  test "two rows that joined to one string under the Sprint 15 hash both book", %{
    portfolio: portfolio
  } do
    security = %{"name" => "Synthetic AG", "isin" => "DE000ACME008", "currency" => "EUR"}

    preview =
      parse!(
        json(
          for accounts <- [{"Depot|A", "Cash"}, {"Depot", "A|Cash"}],
              do: purchase(accounts, security, {"1", "150"}, "2024-04-01")
        )
      )

    assert [_one] =
             preview.entries |> Enum.map(&ImportHash.legacy(&1, portfolio.id)) |> Enum.uniq()

    assert %{created_transactions: 2, duplicate_entries: []} = apply!(preview, portfolio)
    assert redrop!(preview, portfolio) == %{1 => :hash, 2 => :hash}
  end
end
