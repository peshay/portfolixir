defmodule Portfolixir.Imports.PortfolioPerformance.CsvParserTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Input.Text

  @fixtures Path.expand("../../../support/fixtures/portfolio_performance", __DIR__)

  defp read!(name), do: File.read!(Path.join(@fixtures, name))

  # User story:
  # As a local portfolio maintainer importing the CSV variant of my
  # Portfolio Performance export,
  # I want the German-formatted CSV (semicolon-separated, "23.685,40"
  # numbers, German type names) to parse into the same normalised
  # `Entry` shape the JSON parser produces,
  # so that the importer can present a single preview regardless of
  # which source file I dragged in.

  describe "parse/2 happy path on the synthetic sample" do
    setup do
      {:ok, preview} = CsvParser.parse(read!("sample.csv"), filename: "sample.csv")
      {:ok, preview: preview}
    end

    test "produces a Preview tagged as :csv with no row errors", %{preview: preview} do
      assert %Preview{format: :csv, errors: []} = preview
      assert length(preview.entries) == 13
    end

    test "maps German PP type labels to Portfolixir kinds", %{preview: preview} do
      kinds = preview.entries |> Enum.map(& &1.kind) |> Enum.sort()

      assert kinds == [
               "buy",
               "cash_transfer",
               "deposit",
               "dividend",
               "fee",
               "inbound_delivery",
               "interest",
               "outbound_delivery",
               "removal",
               "security_transfer",
               "sell",
               "tax",
               "tax_refund"
             ]
    end

    test "parses German-formatted decimals exactly", %{preview: preview} do
      buy = Enum.find(preview.entries, &(&1.kind == "buy"))
      assert Decimal.equal?(buy.gross_amount, Decimal.new("1502.50"))
      assert Decimal.equal?(buy.hash_amount, Decimal.new("1500.00"))
      assert Decimal.equal?(buy.quantity, Decimal.new("10"))
      assert Decimal.equal?(buy.price, Decimal.new("150.00"))
      assert Decimal.equal?(buy.fees, Decimal.new("2.50"))
    end

    test "respects thousands separator in the deposit row", %{preview: preview} do
      deposit = Enum.find(preview.entries, &(&1.kind == "deposit"))
      assert Decimal.equal?(deposit.gross_amount, Decimal.new("5000.00"))
    end

    test "emits a csv-without-isin warning whenever a security is referenced", %{preview: preview} do
      with_security = Enum.filter(preview.entries, & &1.security)
      assert Enum.all?(with_security, &(&1.warnings == ["csv-without-isin"]))
      assert Enum.all?(with_security, &is_nil(&1.security.isin))
    end

    test "maps Konto/Gegenkonto according to the kind", %{preview: preview} do
      buy = Enum.find(preview.entries, &(&1.kind == "buy"))
      assert buy.pp_portfolio_name == "Test-Depot"
      assert buy.pp_account_name == "Test-Cash"

      transfer = Enum.find(preview.entries, &(&1.kind == "cash_transfer"))
      assert transfer.pp_account_name == "Test-Cash"
      assert transfer.pp_counter_account_name == "Test-Cash-2"

      sec_transfer = Enum.find(preview.entries, &(&1.kind == "security_transfer"))
      assert sec_transfer.pp_portfolio_name == "Test-Depot"
      assert sec_transfer.pp_counter_portfolio_name == "Test-Depot-2"

      dividend = Enum.find(preview.entries, &(&1.kind == "dividend"))
      assert dividend.pp_account_name == "Test-Cash"
      assert is_nil(dividend.pp_portfolio_name)
    end

    test "treats 00:00:00 time as nil and keeps real intraday times", %{preview: preview} do
      buy = Enum.find(preview.entries, &(&1.kind == "buy"))
      assert buy.time == ~T[10:01:00]

      deposit = Enum.find(preview.entries, &(&1.kind == "deposit"))
      assert is_nil(deposit.time)
    end
  end

  # User story (ADR-0053 §1, §5; risk-tier: money):
  # As the operator dropping the CSV Portfolio Performance exports,
  # I want each row to book the cash PP writes in its Gesamtpreis, where
  # Betrag is only the gross value before fees and taxes,
  # so that my cash balances match Portfolio Performance's to the cent.
  #
  # Acceptance criteria:
  # - A Kauf books its Gesamtpreis (Betrag plus Gebühren and Steuern); a
  #   Verkauf, a Dividende and Zinsen book theirs (Betrag minus them).
  # - A row with an empty Gesamtpreis (a converter-written file) books its
  #   Betrag, as before; so does every row of a file without the column.
  # - A row with a Gesamtpreis and no Betrag books the Gesamtpreis.
  # - A kind without cash (a delivery, a security transfer) books none,
  #   whatever its money cells say.
  # - A negative Steuern split off as a refund leaves the row's bookings
  #   summing to its Gesamtpreis: on a credit row the parent books the
  #   Gesamtpreis minus the refund, on a debit row the parent's debit is the
  #   Gesamtpreis plus the refund, and the refund is booked beside it.
  # - A converter row without a Gesamtpreis does the same with its Betrag,
  #   its cash cell (the amendment of 2026-10-07, A1 and K13).
  describe "parse/2 the cash a row books" do
    @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    defp booked(rows, header \\ @header) do
      assert {:ok, %Preview{errors: [], entries: entries}} = CsvParser.parse(header <> rows)
      entries
    end

    defp cash(%{gross_amount: nil}), do: nil
    defp cash(%{gross_amount: amount}), do: Decimal.to_string(amount, :normal)

    test "a Portfolio Performance row books its Gesamtpreis" do
      entries =
        booked("""
        2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;1,00;1.503,50;Depot;Cash;;
        2024-04-22 12:25:00;Verkauf;Synthetic AG;10;181,45;1.814,50;2,50;12,00;1.800,00;Depot;Cash;;
        2024-02-15 00:00:00;Dividende;Synthetic AG;50;;11,54;;2,41;9,13;Cash;;;
        2024-12-30 00:00:00;Zinsen;;;;5,75;;1,20;4,55;Cash;;;
        2024-01-02 00:00:00;Einlage;;;;5.000,00;;;5.000,00;Cash;;;
        """)

      assert Enum.map(entries, &cash/1) == ["1503.50", "1800.00", "9.13", "4.55", "5000.00"]

      assert Enum.map(entries, &Decimal.to_string(&1.hash_amount, :normal)) ==
               ["1500.00", "1814.50", "11.54", "5.75", "5000.00"]

      [buy, sell | _] = entries
      assert Decimal.equal?(buy.price, Decimal.new("150.00"))
      assert Decimal.equal?(buy.fees, Decimal.new("2.50"))
      assert Decimal.equal?(buy.taxes, Decimal.new("1.00"))
      assert Decimal.equal?(sell.taxes, Decimal.new("12.00"))
    end

    test "a row with an empty Gesamtpreis books its Betrag, as a converter writes it" do
      entries =
        booked("""
        2025-01-06 10:15:00;Kauf;Synthetic AG;40;80,50;3.221,00;1,00;;;Depot;Cash;;
        2025-06-16 00:00:00;Dividende;Synthetic AG;10;;7,36;;2,64;;Cash;;;
        2025-09-01 14:00:00;Verkauf;Synthetic AG;10;62,00;612,50;1,50;6,00;;Depot;Cash;;
        """)

      assert Enum.map(entries, &cash/1) == ["3221.00", "7.36", "612.50"]
    end

    test "a file without a Gesamtpreis column books every row's Betrag" do
      header = "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Konto;Gegenkonto\n"

      entries =
        booked(
          """
          2025-01-06 10:15:00;Kauf;Synthetic AG;40;80,50;3.221,00;1,00;;Depot;Cash
          2025-06-16 00:00:00;Dividende;Synthetic AG;10;;7,36;;2,64;Cash;
          """,
          header
        )

      assert Enum.map(entries, &cash/1) == ["3221.00", "7.36"]
    end

    test "a row with a Gesamtpreis and no Betrag books the Gesamtpreis" do
      assert [deposit] = booked("2024-01-02 00:00:00;Einlage;;;;;;;250,00;Cash;;;\n")
      assert cash(deposit) == "250.00"
      assert deposit.hash_amount == nil
    end

    test "a kind without cash books none, whatever its money cells say" do
      entries =
        booked("""
        2024-09-04 00:00:00;Einlieferung;Synthetic Fund;5;20,00;100,00;1,00;;101,00;Depot;;;
        2024-10-01 00:00:00;Auslieferung;Synthetic Fund;2;40,00;80,00;;;999,00;Depot;;;
        2024-11-15 21:00:00;Umbuchung (Ausgang);Synthetic Fund;3;66,67;200,00;;;200,00;Depot;Depot-2;;
        2024-11-20 00:00:00;Einlieferung;Synthetic Fund;1;20,00;20,00;;;abc;Depot;;;
        """)

      assert Enum.map(entries, &cash/1) == [nil, nil, nil, nil]
    end

    test "a refund split off a credit row leaves the row summing to its Gesamtpreis" do
      # Betrag 10,00; Gebühren 0,50 and Steuern -1,00 make U = -0,50, so the
      # credit's Gesamtpreis is 10,00 - (-0,50) = 10,50.
      assert [dividend] =
               booked(
                 "2024-03-15 00:00:00;Dividende;Synthetic AG;10;;10,00;0,50;-1,00;10,50;Cash;;;\n"
               )

      assert [refund] = dividend.companion_entries
      assert cash(dividend) == "9.50"
      assert cash(refund) == "1.00"

      assert Decimal.equal?(
               Decimal.add(dividend.gross_amount, refund.gross_amount),
               Decimal.new("10.50")
             )

      assert Decimal.equal?(dividend.taxes, Decimal.new("0"))
    end

    test "a refund split off a debit row leaves the row's net cash at its Gesamtpreis" do
      # Betrag 1.000,00; Gebühren 2,50 and Steuern -1,00 make U = 1,50, so the
      # debit's Gesamtpreis is 1.000,00 + 1,50 = 1.001,50.
      assert [buy] =
               booked(
                 "2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;2,50;-1,00;1.001,50;Depot;Cash;;\n"
               )

      assert [refund] = buy.companion_entries
      assert cash(buy) == "1002.50"
      assert cash(refund) == "1.00"

      assert Decimal.equal?(
               Decimal.sub(buy.gross_amount, refund.gross_amount),
               Decimal.new("1001.50")
             )
    end

    # ADR-0053 A1 and K13: a converter row's cash cell is its Betrag, which
    # already holds the refund, so the parent books the Betrag less the
    # refund on a credit and plus it on a debit.
    test "a refund split off a converter row leaves the row summing to its Betrag" do
      assert [dividend, buy] =
               booked("""
               2024-03-15 00:00:00;Dividende;Synthetic AG;10;;9,00;;-1,00;;Cash;;;
               2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.001,50;2,50;-1,00;;Depot;Cash;;
               """)

      assert [refund] = dividend.companion_entries
      assert cash(dividend) == "8.00"
      assert cash(refund) == "1.00"
      assert cash(%{gross_amount: dividend.hash_amount}) == "9.00"

      assert [buy_refund] = buy.companion_entries
      assert cash(buy) == "1002.50"
      assert cash(buy_refund) == "1.00"
      assert cash(%{gross_amount: buy.hash_amount}) == "1001.50"
    end
  end

  # User story (ADR-0053 §2, K5; risk-tier: money):
  # As the operator dropping a CSV whose Gesamtpreis contradicts its Betrag,
  # Gebühren and Steuern,
  # I want that row named with the cells as the file wrote them and left out,
  # while the rest of the file previews,
  # so that the import never guesses which cell is wrong.
  #
  # Acceptance criteria:
  # - With U = Gebühren as booked (its magnitude) + Steuern as written (a
  #   negative Steuern with its sign), a debit kind (Kauf, Entnahme, Gebühren, Steuern, Umbuchung
  #   (Ausgang)) needs Gesamtpreis = Betrag + U and a credit kind (Verkauf,
  #   Dividende, Zinsen, Einlage, Steuerrückerstattung, Umbuchung (Eingang))
  #   Gesamtpreis = Betrag − U, exactly.
  # - A row that fails is a row error naming the Gesamtpreis, the Betrag and
  #   the units the row carries, as written, in one of four forms; in German
  #   it reads "… passt nicht zu … — Zeile nicht übernommen".
  # - The error also names the Gesamtpreis the other cells give, Betrag ∓ U,
  #   to the cent and in the file's own notation like the cells beside it:
  #   "(expected 1.500,00)", "(erwartet 1.500,00)" (closing act, UAT: the
  #   operator could not see what the cell should have held).
  # - A row without a Gesamtpreis, or without a Betrag, is not checked; nor
  #   is a kind without cash.
  describe "parse/2 a Gesamtpreis that contradicts its Betrag" do
    @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    defp checked(rows), do: CsvParser.parse(@header <> rows)

    test "names the row with the cells as written, and the other rows preview" do
      assert {:ok, %Preview{entries: [entry], errors: [%{row: 2, message: message}]}} =
               checked("""
               2024-04-22 12:25:00;Verkauf;Synthetic AG;10;150,25;1.502,50;2,50;;1.505,00;Depot;Cash;;
               2024-01-02 00:00:00;Einlage;;;;5.000,00;;;5.000,00;Cash;;;
               """)

      assert entry.source_row == 3

      assert message ==
               "Gesamtpreis 1.505,00 does not match Betrag 1.502,50 and Gebühren 2,50 " <>
                 "(expected 1.500,00) — row not imported"
    end

    test "names the units the row carries in each of four forms" do
      assert {:ok, %Preview{entries: [], errors: errors}} =
               checked("""
               2024-01-02 00:00:00;Einlage;;;;250,00;;;251,00;Cash;;;
               2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,25;1.502,50;2,50;;1.502,50;Depot;Cash;;
               2024-02-15 00:00:00;Dividende;Synthetic AG;10;;11,54;;2,41;9,31;Cash;;;
               2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;1,00;1.502,50;Depot;Cash;;
               """)

      assert Enum.map(errors, & &1.message) == [
               "Gesamtpreis 251,00 does not match Betrag 250,00 (expected 250,00) — row not imported",
               "Gesamtpreis 1.502,50 does not match Betrag 1.502,50 and Gebühren 2,50 " <>
                 "(expected 1.505,00) — row not imported",
               "Gesamtpreis 9,31 does not match Betrag 11,54 and Steuern 2,41 " <>
                 "(expected 9,13) — row not imported",
               "Gesamtpreis 1.502,50 does not match Betrag 1.500,00, Gebühren 2,50 and Steuern 1,00 " <>
                 "(expected 1.503,50) — row not imported"
             ]
    end

    test "says it in German" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert {:ok, %Preview{entries: [], errors: errors}} =
               checked("""
               2024-01-02 00:00:00;Einlage;;;;250,00;;;251,00;Cash;;;
               2024-04-22 12:25:00;Verkauf;Synthetic AG;10;150,25;1.502,50;2,50;;1.505,00;Depot;Cash;;
               2024-02-15 00:00:00;Dividende;Synthetic AG;10;;11,54;;2,41;9,31;Cash;;;
               2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;1,00;1.502,50;Depot;Cash;;
               """)

      assert Enum.map(errors, & &1.message) == [
               "Gesamtpreis 251,00 passt nicht zu Betrag 250,00 (erwartet 250,00) — Zeile nicht übernommen",
               "Gesamtpreis 1.505,00 passt nicht zu Betrag 1.502,50 und Gebühren 2,50 " <>
                 "(erwartet 1.500,00) — Zeile nicht übernommen",
               "Gesamtpreis 9,31 passt nicht zu Betrag 11,54 und Steuern 2,41 " <>
                 "(erwartet 9,13) — Zeile nicht übernommen",
               "Gesamtpreis 1.502,50 passt nicht zu Betrag 1.500,00, Gebühren 2,50 und Steuern 1,00 " <>
                 "(erwartet 1.503,50) — Zeile nicht übernommen"
             ]
    end

    test "reads every cash kind in its direction, a negative Steuern with its sign" do
      # Betrag 100,00 with Gebühren 2,00 and Steuern -0,50: U = 1,50, so a
      # debit's Gesamtpreis is 101,50 and a credit's 98,50.
      for {label, debit?} <- [
            {"Kauf", true},
            {"Entnahme", true},
            {"Gebühren", true},
            {"Steuern", true},
            {"Umbuchung (Ausgang)", true},
            {"Verkauf", false},
            {"Dividende", false},
            {"Zinsen", false},
            {"Einlage", false},
            {"Steuerrückerstattung", false},
            {"Umbuchung (Eingang)", false}
          ] do
        {right, wrong} = if debit?, do: {"101,50", "98,50"}, else: {"98,50", "101,50"}
        security = if label in ["Kauf", "Verkauf", "Dividende"], do: "Synthetic AG", else: ""

        row =
          &"2024-03-01 00:00:00;#{label};#{security};1;100,00;100,00;2,00;-0,50;#{&1};Cash;Cash-2;;\n"

        # A transfer's refund cannot be carried (ADR-0053 A8, #1188): the
        # row that agrees passes §2 and is named for its refund instead,
        # while the row that disagrees is still named by §2, which comes
        # first.
        if label in ["Umbuchung (Ausgang)", "Umbuchung (Eingang)"] do
          assert {:ok, %Preview{entries: [], errors: [%{message: refund}]}} =
                   checked(row.(right)),
                 label

          assert refund =~ ~r/^transfer with a tax refund of 0,50: /, label
        else
          assert {:ok, %Preview{errors: [], entries: [_]}} = checked(row.(right)), label
        end

        assert {:ok, %Preview{entries: [], errors: [%{message: message}]}} = checked(row.(wrong)),
               label

        assert message ==
                 "Gesamtpreis #{wrong} does not match Betrag 100,00, Gebühren 2,00 and Steuern -0,50 " <>
                   "(expected #{right}) — row not imported",
               label
      end
    end

    # ADR-0053 §2: "to the cent". Both sides are compared rounded to two
    # places, so a cell written with more places than PP prints is not
    # refused for a fraction of a cent.
    test "compares the two readings to the cent" do
      assert {:ok, %Preview{errors: [], entries: [buy]}} =
               checked(
                 "2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,004;2,50;;1.502,50;Depot;Cash;;\n"
               )

      assert Decimal.equal?(buy.gross_amount, Decimal.new("1502.50"))
    end

    # The booking stores Gebühren as a magnitude, so U counts it as booked;
    # only Steuern keeps its sign (a negative one is a split-off refund).
    test "counts a negative Gebühren as the fee it books" do
      assert {:ok, %Preview{entries: [], errors: [%{message: message}]}} =
               checked(
                 "2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;-2,50;;997,50;Depot;Cash;;\n"
               )

      assert message ==
               "Gesamtpreis 997,50 does not match Betrag 1.000,00 and Gebühren -2,50 " <>
                 "(expected 1.002,50) — row not imported"

      assert {:ok, %Preview{errors: [], entries: [buy]}} =
               checked(
                 "2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;-2,50;;1.002,50;Depot;Cash;;\n"
               )

      assert Decimal.equal?(buy.fees, Decimal.new("2.50"))
      assert Decimal.equal?(buy.gross_amount, Decimal.new("1002.50"))
    end

    test "checks nothing on a row missing a reading or on a kind without cash" do
      assert {:ok, %Preview{errors: [], entries: [_, _, _, _]}} =
               checked("""
               2025-01-06 10:15:00;Kauf;Synthetic AG;40;80,50;3.221,00;1,00;;;Depot;Cash;;
               2024-01-02 00:00:00;Einlage;;;;;1,00;;250,00;Cash;;;
               2024-09-04 00:00:00;Einlieferung;Synthetic Fund;5;20,00;100,00;1,00;;999,00;Depot;;;
               2024-11-15 21:00:00;Umbuchung (Ausgang);Synthetic Fund;3;66,67;200,00;;;1,00;Depot;Depot-2;;
               """)
    end
  end

  # User story (ADR-0053 §3, K2; risk-tier: idempotency):
  # As the operator who imported a Portfolio Performance CSV before,
  # I want each row to carry the file's Betrag as the content hash's amount,
  # apart from the cash the row books,
  # so that every hash stored for the file stays valid and a re-drop books
  # nothing twice.
  #
  # Acceptance criteria:
  # - A cash row's hash amount is its Betrag as parsed, with or without a
  #   Gesamtpreis beside it; a split-off refund's is the refund it books.
  # - A kind that settles no cash (a delivery, a security transfer) carries
  #   none, as its hash read none before.
  # User story (ADR-0053 A5, K14, #1118; risk-tier: money):
  # As the operator dropping a CSV whose sale's own booking would credit
  # nothing or less, because the tax refund split off it is larger than the
  # cash it moved, or because the cash itself is nothing,
  # I want that row named in the preview with what to do instead, while the
  # rest of the file previews,
  # so that the sale is never silently skipped at apply and its position
  # never stays held without a word.
  #
  # Acceptance criteria (the wording as board ux-design-2026-10-07/
  # 01-import-preview ③ draws it; the α closing act, UAT persona):
  # - A sale whose own booking, its cash cell less its split-off refund, is
  #   0 or less is a row error in the board's sentence: "sell with
  #   Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for the
  #   sale — row not imported. Book the sale by hand, and the refund as a tax
  #   refund of its own." A PP row's cash cell is its Gesamtpreis, a
  #   converter row's its Betrag; the cells as the file wrote them, the
  #   other figures in its notation.
  # - Without a refund, a sale whose cash cell is 0 or less: "… nothing would
  #   remain for the sale — row not imported. Book the sale by hand."
  # - Every other credit kind takes the same sentence for "the booking", so
  #   no dividend or deposit is called a sale.
  # - A cash the ledger's six decimals round to 0 is nothing, and a negative
  #   Steuern they round to 0 is no refund to split off.
  # - The file's other rows preview, each with the content hash it has
  #   without the refused row beside it; a debit row is not refused.
  # - In German as the board writes it: "Verkauf mit Gesamtpreis … und
  #   Steuererstattung …: Dem Verkauf blieben … — Zeile nicht übernommen.
  #   Den Verkauf von Hand buchen, die Erstattung als eigene
  #   Steuererstattung." ("Steuererstattung", the kind's name in the app).
  describe "parse/2 a credit row that nets to nothing (#1118)" do
    @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    # #1118's reproduction: a worthless position sold at a nominal price,
    # the loss refunding tax. Betrag 1,00 - (5,90 + (-25,00)) = 20,10.
    @rows """
    2024-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Cash;;;
    2024-01-15 10:01:00;Kauf;Synthetic AG;100;2,00;200,00;5,90;;205,90;Depot;Cash;;
    2024-06-14 15:30:00;Verkauf;Synthetic AG;100;0,01;1,00;5,90;-25,00;20,10;Depot;Cash;;
    """

    # A sale with no refund whose Gesamtpreis is below zero, a converter
    # dividend whose refund takes its whole Betrag, a deposit of nothing,
    # and a debit with a refund, which is never refused.
    @others """
    2024-06-14 15:30:00;Verkauf;Synthetic AG;100;0,01;1,00;5,90;;-4,90;Depot;Cash;;
    2024-03-15 00:00:00;Dividende;Synthetic AG;10;;1,00;;-1,00;;Cash;;;
    2024-01-02 00:00:00;Einlage;;;;0,00;;;0,00;Cash;;;
    2024-03-16 00:00:00;Steuern;;;;1,00;;-1,00;;Cash;;;
    """

    test "a sale whose refund exceeds its Gesamtpreis is named, and the rest previews" do
      assert {:ok, %Preview{entries: [deposit, buy], errors: [%{row: 4, message: message}]}} =
               CsvParser.parse(@header <> @rows)

      assert message ==
               "sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain " <>
                 "for the sale — row not imported. Book the sale by hand, and the refund as " <>
                 "a tax refund of its own."

      {:ok, %Preview{entries: alone}} =
        CsvParser.parse(
          @header <> (@rows |> String.split("\n") |> Enum.take(2) |> Enum.join("\n"))
        )

      assert Enum.map([deposit, buy], &ImportHash.compute(&1, 42)) ==
               Enum.map(alone, &ImportHash.compute(&1, 42))
    end

    test "a credit whose cash cell is nothing or less is named, a refund split off or not" do
      assert {:ok, %Preview{entries: [debit], errors: errors}} =
               CsvParser.parse(@header <> @others)

      assert debit.kind == "tax"

      assert errors == [
               %{
                 row: 2,
                 message:
                   "sell with Gesamtpreis -4,90: nothing would remain for the sale — " <>
                     "row not imported. Book the sale by hand."
               },
               %{
                 row: 3,
                 message:
                   "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would remain " <>
                     "for the booking — row not imported. Enter the booking by hand, and the " <>
                     "refund as a tax refund of its own."
               },
               %{
                 row: 4,
                 message:
                   "booking with Gesamtpreis 0,00: nothing would remain for the booking — " <>
                     "row not imported. Enter the booking by hand."
               }
             ]
    end

    test "a credit the ledger's six decimals round to 0 is named as nothing" do
      rows = """
      2024-01-02 00:00:00;Einlage;;;;0,0000004;;;;Cash;;;
      2024-03-15 00:00:00;Dividende;Synthetic AG;10;;1,00;;-0,9999996;;Cash;;;
      2024-01-02 00:00:00;Einlage;;;;0,0000005;;;;Cash;;;
      """

      assert {:ok, %Preview{entries: [kept], errors: errors}} = CsvParser.parse(@header <> rows)
      assert kept.source_row == 4

      assert Enum.map(errors, & &1.message) == [
               "booking with Betrag 0,0000004: nothing would remain for the booking — " <>
                 "row not imported. Enter the booking by hand.",
               "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would remain " <>
                 "for the booking — row not imported. Enter the booking by hand, and the " <>
                 "refund as a tax refund of its own."
             ]
    end

    test "a negative Steuern the ledger's six decimals round to 0 is no refund to split off" do
      rows = fn steuern ->
        """
        2024-01-15 10:01:00;Kauf;Synthetic AG;100;2,00;200,00;;#{steuern};200,00;Depot;Cash;;
        2024-06-14 15:30:00;Einlieferung;Synthetic AG;100;0,01;;;#{steuern};;Depot;;;
        """
      end

      assert {:ok, %Preview{entries: entries, errors: []}} =
               CsvParser.parse(@header <> rows.("-0,0000004"))

      assert Enum.map(entries, & &1.companion_entries) == [[], []]
      assert Decimal.equal?(hd(entries).gross_amount, Decimal.new("200.00"))

      # The rows hash as they do with a Steuern of 0.
      {:ok, %Preview{entries: untaxed}} = CsvParser.parse(@header <> rows.("0"))

      assert Enum.map(entries, &ImportHash.compute(&1, 42)) ==
               Enum.map(untaxed, &ImportHash.compute(&1, 42))

      # A half of the last decimal rounds up, so it is one.
      assert {:ok, %Preview{entries: [%{companion_entries: [_refund]}], errors: [_delivery]}} =
               CsvParser.parse(@header <> rows.("-0,0000005"))
    end

    test "says it in German, as the board writes it" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert {:ok, %Preview{errors: errors}} = CsvParser.parse(@header <> @rows <> @others)

      assert Enum.map(errors, & &1.message) == [
               "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf " <>
                 "blieben -4,90 — Zeile nicht übernommen. Den Verkauf von Hand buchen, die " <>
                 "Erstattung als eigene Steuererstattung.",
               "Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts — Zeile nicht " <>
                 "übernommen. Den Verkauf von Hand buchen.",
               "Buchung mit Betrag 1,00 und Steuererstattung 1,00: Der Buchung blieben " <>
                 "0,00 — Zeile nicht übernommen. Die Buchung von Hand erfassen, die " <>
                 "Erstattung als eigene Steuererstattung.",
               "Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile nicht " <>
                 "übernommen. Die Buchung von Hand erfassen."
             ]
    end
  end

  # User story (#1188; Sprint 21 α5; ADR-0053 A8, K16 and K17):
  # As the operator dropping a Portfolio Performance CSV whose delivery or
  # transfer carries a negative Steuern,
  # I want that row named in the preview with its remedy, and the rest of
  # the file to preview,
  # so that one row the ledger cannot carry never rolls back the whole file
  # or books a refund on one side of a transfer only.
  #
  # Acceptance criteria (board ux-design-2026-10-09/07-imports ③):
  # - K16: an Einlieferung with Steuern -0,40 is the one row error,
  #   "inbound delivery with a tax refund of 0,40: …", its figure in the
  #   file's notation; the Einlage and the Kauf preview.
  # - An Auslieferung and a depot's Umbuchung read the same in their own
  #   words.
  # - K17: an Umbuchung (Ausgang) with Betrag 105,00, Steuern -5,00 and
  #   Gesamtpreis 100,00 is the row error "transfer with a tax refund of
  #   5,00: …"; a receiving row is named the same, never a credit that nets
  #   to nothing (A5 comes after).
  # - A Gesamtpreis that contradicts its Betrag is named first (§2).
  # - The preview keeps each refused row's would-be entry, its split-off
  #   refund included (K25).
  # - In German as the board writes it.
  # - A negative Gebühren is not refused: a PP CSV's Gebühren is read
  #   signed by §2, a converter's as its fee (the note of 2026-10-06; "counts
  #   a negative Gebühren as the fee it books" above, unchanged).
  describe "parse/2 a refund the row cannot carry (#1188)" do
    @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    @no_cash_rows """
    2026-02-05 00:00:00;Auslieferung;Arbolia Inc.;10;100,00;1.000,00;;-0,40;1.000,40;Test-Depot;;;
    2026-02-06 00:00:00;Umbuchung (Ausgang);Arbolia Inc.;10;100,00;1.000,00;;-0,40;999,60;Test-Depot;Test-Depot-2;;
    """

    @receiving_row "2026-02-10 00:00:00;Umbuchung (Eingang);;;;0,00;;-5,00;5,00;Test-Savings;Test-Cash;;\n"

    test "K16: an Einlieferung with a negative Steuern is a row error, and the rest previews" do
      assert {:ok, %Preview{entries: [deposit, buy], errors: errors, refused_credits: refused}} =
               CsvParser.parse(read!("k16_delivery_negative_tax.csv"))

      assert {deposit.source_row, deposit.kind, buy.source_row, buy.kind} ==
               {2, "deposit", 4, "buy"}

      assert errors == [
               %{
                 row: 3,
                 message:
                   "inbound delivery with a tax refund of 0,40: an inbound delivery moves no " <>
                     "cash, so the refund would have no account — row not imported. Book the " <>
                     "inbound delivery by hand without it; if money did move, book that as a " <>
                     "tax refund of its own."
               }
             ]

      assert [%{row: 3, entry: %Entry{kind: "inbound_delivery"} = delivery}] = refused
      assert [%Entry{kind: "tax_refund", gross_amount: refund}] = delivery.companion_entries
      assert Decimal.equal?(refund, Decimal.new("0.40"))
    end

    test "an Auslieferung and a depot's Umbuchung are named in their own words" do
      assert {:ok, %Preview{entries: [], errors: errors, refused_credits: [_, _]}} =
               CsvParser.parse(@header <> @no_cash_rows)

      assert Enum.map(errors, & &1.message) == [
               "outbound delivery with a tax refund of 0,40: an outbound delivery moves no " <>
                 "cash, so the refund would have no account — row not imported. Book the " <>
                 "outbound delivery by hand without it; if money did move, book that as a " <>
                 "tax refund of its own.",
               "security transfer with a tax refund of 0,40: a security transfer moves no " <>
                 "cash, so the refund would have no account — row not imported. Book the " <>
                 "security transfer by hand without it; if money did move, book that as a " <>
                 "tax refund of its own."
             ]
    end

    test "K17: a cash transfer with a negative Steuern is a row error, either side" do
      assert {:ok, %Preview{entries: [deposit], errors: errors, refused_credits: refused}} =
               CsvParser.parse(read!("k17_transfer_negative_tax.csv") <> @receiving_row)

      assert deposit.kind == "deposit"

      message =
        "transfer with a tax refund of 5,00: a transfer moves cash between two accounts, " <>
          "and a refund split off it would land on one side only — row not imported. Book " <>
          "the transfer by hand without it; if money did move, book that as a tax refund " <>
          "of its own."

      assert errors == [%{row: 3, message: message}, %{row: 4, message: message}]

      # The sending row's would-be entry as Sprint 20 booked it: the
      # transfer at 105,00 with the refund 5,00 beside it.
      assert [%{row: 3, entry: transfer}, %{row: 4}] = refused
      assert Decimal.equal?(transfer.gross_amount, Decimal.new("105.00"))
      assert [%Entry{gross_amount: refund}] = transfer.companion_entries
      assert Decimal.equal?(refund, Decimal.new("5.00"))
    end

    test "a Gesamtpreis that contradicts its Betrag is named first" do
      assert {:ok, %Preview{entries: [], errors: [%{row: 2, message: message}]}} =
               CsvParser.parse(
                 @header <>
                   "2026-02-10 00:00:00;Umbuchung (Ausgang);;;;105,00;;-5,00;99,00;Test-Cash;Test-Savings;;\n"
               )

      assert message ==
               "Gesamtpreis 99,00 does not match Betrag 105,00 and Steuern -5,00 " <>
                 "(expected 100,00) — row not imported"
    end

    test "says it in German, as the board writes it" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert {:ok, %Preview{errors: errors}} =
               CsvParser.parse(read!("k16_delivery_negative_tax.csv") <> @receiving_row)

      assert Enum.map(errors, & &1.message) == [
               "Einlieferung mit Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, " <>
                 "die Erstattung hätte kein Konto — Zeile nicht übernommen. Die Einlieferung " <>
                 "ohne sie von Hand buchen; ist Geld geflossen, das als eigene " <>
                 "Steuererstattung.",
               "Umbuchung mit Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen " <>
                 "zwei Konten, eine abgespaltene Erstattung landete nur auf einer Seite — " <>
                 "Zeile nicht übernommen. Die Umbuchung ohne sie von Hand buchen; ist Geld " <>
                 "geflossen, das als eigene Steuererstattung."
             ]
    end
  end

  describe "parse/2 the content hash's amount input" do
    test "carries each cash row's Betrag, and nothing for a kind without cash" do
      body = """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,50;Depot;Cash;;
      2024-02-15 00:00:00;Dividende;Synthetic AG;10;;10,00;0,50;-1,00;10,50;Cash;;;
      2024-03-01 10:15:00;Kauf;Synthetic AG;2;80,50;162,00;1,00;;;Depot;Cash;;
      2024-09-04 00:00:00;Einlieferung;Synthetic AG;5;100,00;500,00;;;500,00;Depot;;;
      2024-11-15 21:00:00;Umbuchung (Ausgang);Synthetic AG;2;100,00;200,00;;;200,00;Depot;Depot-2;;
      """

      assert {:ok, %Preview{errors: [], entries: [buy, dividend, converted, delivery, transfer]}} =
               CsvParser.parse(body)

      assert Decimal.equal?(buy.hash_amount, Decimal.new("1500.00"))
      assert Decimal.equal?(dividend.hash_amount, Decimal.new("10.00"))
      assert Decimal.equal?(converted.hash_amount, Decimal.new("162.00"))
      assert delivery.hash_amount == nil
      assert transfer.hash_amount == nil

      assert [refund] = dividend.companion_entries
      assert Decimal.equal?(refund.hash_amount, Decimal.new("1.00"))
    end
  end

  describe "parse/2 error paths" do
    test "errors on missing required columns" do
      body = "Datum;Typ\n2024-01-01;Kauf\n"
      assert {:error, {:missing_columns, missing}} = CsvParser.parse(body)
      assert "Stück" in missing
    end

    test "returns an :empty_csv error instead of crashing on an empty body" do
      assert {:error, :empty_csv} = CsvParser.parse("")
    end

    test "returns a structured error for whitespace-only input rather than crashing" do
      # whitespace-only parses to a single one-cell row, which fails
      # column validation instead of pattern-matching to an empty list.
      assert {:error, {:missing_columns, _}} = CsvParser.parse("   \n  \n")
    end

    test "captures unknown German type labels as row-level errors" do
      body = """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      2024-01-01 00:00:00;Mystery;;;;1,00;;;1,00;Test-Cash;;;
      """

      assert {:ok, %Preview{entries: [], errors: errors}} = CsvParser.parse(body)
      assert [%{row: 2, message: message}] = errors
      assert message =~ "Mystery"
    end

    # Mirrors the JSON parser: a date typo like 0219-03-07 must surface as a
    # per-row error instead of poisoning every derived metric after import.
    test "rejects bookings with implausible dates (before 1900) per row" do
      body = """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      0219-03-07 00:00:00;Entnahme;;;;250,00;;;250,00;Girokonto;;;
      """

      assert {:ok, %Preview{entries: [], errors: errors}} = CsvParser.parse(body)
      assert [%{row: 2, message: message}] = errors
      assert message =~ "implausible date 0219-03-07"
      assert message =~ "re-import"
    end

    # E25 S4, F70: the ledger refuses a date past its bounded range, so the
    # parser names the row instead of letting the apply fail on it.
    test "rejects bookings dated past the ledger's range per row" do
      body = """
      Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
      3019-03-07 00:00:00;Entnahme;;;;250,00;;;250,00;Girokonto;;;
      """

      assert {:ok, %Preview{entries: [], errors: errors}} = CsvParser.parse(body)
      assert [%{row: 2, message: message}] = errors
      assert message =~ "implausible date 3019-03-07"
      assert message =~ "re-import"
    end

    # User story:
    # As an operator importing a file whose names the ledger cannot store,
    # I want the preview to name the row and the field,
    # so that I fix the source instead of meeting a failed apply.
    #
    # Acceptance criteria (E25 S4, G24):
    # - A security or account name carrying a control character, or longer
    #   than 255 characters, and a note carrying a NUL are row errors naming
    #   the field; the other rows still preview.
    test "names the row whose text the ledger cannot store" do
      long = String.duplicate("a", 256)

      body =
        "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n" <>
          "2026-03-07 00:00:00;Einlage;;;;250,00;;;250,00;Giro\u0007konto;;;\n" <>
          "2026-03-08 00:00:00;Einlage;;;;250,00;;;250,00;#{long};;;\n" <>
          "2026-03-09 00:00:00;Einlage;;;;250,00;;;250,00;Girokonto;;broken\u0000note;\n" <>
          "2026-03-10 00:00:00;Einlage;;;;250,00;;;250,00;Girokonto;;;\n"

      assert {:ok, %Preview{entries: [entry], errors: errors}} = CsvParser.parse(body)
      assert entry.source_row == 5

      assert [%{row: 2, message: first}, %{row: 3, message: second}, %{row: 4, message: third}] =
               errors

      assert first =~ "account"
      assert second =~ "account"
      assert third =~ "note"
    end

    # User story (E25 S7, G20):
    # As an operator importing a file whose text carries characters I cannot
    # see,
    # I want the preview to name the row, the field and the characters,
    # so that nothing hidden reaches the ledger an agent reads, and I know what
    # to fix in the source.
    #
    # Acceptance criteria:
    # - A note or an account name carrying an invisible character (a
    #   zero-width space, a bidirectional control) is a row error naming the
    #   field and the character by code point; the other rows still preview.
    # - A security name's default-ignorable characters are dropped as the
    #   catalog drops them (E25 S5, G23; H12), so neither a zero-width space
    #   nor a run of variation selectors there is an error.
    test "names the row whose text carries invisible characters" do
      zwsp = <<0x200B::utf8>>
      rlo = <<0x202E::utf8>>
      selectors = <<0xFE00::utf8, 0xFE01::utf8>>

      header =
        "Datum;Typ;Wertpapier;ISIN;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

      body =
        header <>
          "2026-03-07 00:00:00;Einlage;;;;;250,00;;;250,00;Girokonto;;hidden#{zwsp}note;\n" <>
          "2026-03-08 00:00:00;Einlage;;;;;250,00;;;250,00;Giro#{rlo}konto;;;\n" <>
          "2026-03-09 00:00:00;Kauf;Nordic#{zwsp} Timber;;1;10,00;10,00;;;10,00;Depot;Girokonto;;\n" <>
          "2026-03-10 00:00:00;Kauf;Helios#{selectors} Solar;;1;10,00;10,00;;;10,00;Depot;Girokonto;;\n" <>
          "2026-03-11 00:00:00;Einlage;;;;;250,00;;;250,00;Girokonto;;;\n"

      assert {:ok, %Preview{entries: entries, errors: errors}} = CsvParser.parse(body)

      # A security's name is stored without its default-ignorable characters
      # (E25 S5, G23; H12 extends the strip to the variation selectors), so
      # its row previews.
      assert Enum.map(entries, & &1.source_row) == [4, 5, 6]

      assert [%{row: 2, message: note}, %{row: 3, message: account}] = errors

      assert note =~ "note" and note =~ "invisible" and note =~ "U+200B"
      assert account =~ "account" and account =~ "U+202E"
    end

    # Acceptance criteria (E25 S6, G02):
    # - A note longer than the ledger's free-text cap is a row error naming
    #   the note and the cap; a note at the cap previews.
    test "names the row whose note is longer than the free-text cap" do
      max = Text.free_text_max()

      body =
        "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n" <>
          "2026-03-09 00:00:00;Einlage;;;;250,00;;;250,00;Girokonto;;#{String.duplicate("n", max + 1)};\n" <>
          "2026-03-10 00:00:00;Einlage;;;;250,00;;;250,00;Girokonto;;#{String.duplicate("n", max)};\n"

      assert {:ok, %Preview{entries: [entry], errors: [%{row: 2, message: message}]}} =
               CsvParser.parse(body)

      assert entry.source_row == 3
      assert message =~ "note"
      assert message =~ Integer.to_string(max)
    end
  end

  # User story:
  # As a maintainer importing a Portfolio Performance CSV that moves money or
  # shares between two of my accounts or depots,
  # I want every transfer booked exactly once, in the direction it moved,
  # whichever of PP's export shapes the file has,
  # so that both cash balances and both depot positions come out right.
  #
  # Acceptance criteria (#1023, Sprint 18 C1; established from Portfolio
  # Performance's source at commit bcae360b, 2026-10-02):
  # - PP's "All transactions" export writes ONE row per transfer, the sending
  #   side: "Umbuchung (Ausgang)", `Konto` the sender, `Gegenkonto` the
  #   receiver (`Client.getAllTransactions/0` leaves out every TRANSFER_IN).
  #   It is booked as it reads.
  # - A depot-to-depot transfer in that export is also "Umbuchung (Ausgang)",
  #   carrying the security (PP labels a portfolio TRANSFER_OUT the same way):
  #   a row naming a security is a security transfer, never a cash transfer.
  # - An account's or a security's own transaction list in PP exports the
  #   receiving side too: "Umbuchung (Eingang)", `Konto` the receiver,
  #   `Gegenkonto` the sender. It is booked from `Gegenkonto` to `Konto`.
  # - A file carrying both sides of one transfer books it once, from the
  #   sending row; the receiving row is named in the parser warnings with the
  #   row it was booked from. Sides pair only on equal date, time, security,
  #   shares, amount and accounts, so two different transfers never merge.
  describe "parse/2 transfers in every Portfolio Performance export shape" do
    @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    defp transfers(rows) do
      {:ok, preview} = CsvParser.parse(@header <> rows)
      preview
    end

    defp direction(entry) do
      {entry.kind, entry.pp_portfolio_name, entry.pp_account_name,
       entry.pp_counter_portfolio_name, entry.pp_counter_account_name}
    end

    test "books the sending side of a cash transfer from Konto to Gegenkonto" do
      preview =
        transfers(
          "2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;\n"
        )

      assert %Preview{errors: [], entries: [entry]} = preview
      assert direction(entry) == {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}
      assert Decimal.equal?(entry.gross_amount, Decimal.new("1000.00"))
    end

    test "books the receiving side of a cash transfer from Gegenkonto to Konto" do
      preview =
        transfers(
          "2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;\n"
        )

      assert %Preview{errors: [], entries: [entry]} = preview
      assert direction(entry) == {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}
      assert Decimal.equal?(entry.gross_amount, Decimal.new("1000.00"))
    end

    test "books PP's sending-side depot transfer as a security transfer" do
      preview =
        transfers(
          "2024-11-15 21:00:00;Umbuchung (Ausgang);Example Fund;3;20,00;60,00;;;60,00;Depot-A;Depot-B;;\n"
        )

      assert %Preview{errors: [], entries: [entry]} = preview
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
      assert Decimal.equal?(entry.quantity, Decimal.new("3"))
      assert entry.gross_amount == nil
      assert entry.security.name == "Example Fund"
    end

    test "books the receiving side of a depot transfer from Gegenkonto to Konto" do
      preview =
        transfers(
          "2024-11-15 21:00:00;Umbuchung (Eingang);Example Fund;3;20,00;60,00;;;60,00;Depot-B;Depot-A;;\n"
        )

      assert %Preview{errors: [], entries: [entry]} = preview
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
    end

    test "keeps the security-transfer label Portfolixir's converter writes" do
      preview =
        transfers(
          "2024-11-15 21:00:00;Umbuchung (Wertpapier);Example Fund;3;;60,00;;;60,00;Depot-A;Depot-B;;\n"
        )

      assert %Preview{errors: [], entries: [entry]} = preview
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
    end

    test "books both sides of one cash transfer once, from the sending row" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        """)

      assert %Preview{entries: [entry], errors: [%{row: 2, message: message}]} = preview
      assert entry.source_row == 3
      assert direction(entry) == {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}
      assert message =~ "receiving side of the transfer in row 3"
    end

    test "books both sides of one depot transfer once, from the sending row" do
      preview =
        transfers("""
        2024-11-15 21:00:00;Umbuchung (Ausgang);Example Fund;3;20,00;60,00;;;60,00;Depot-A;Depot-B;;
        2024-11-15 21:00:00;Umbuchung (Eingang);Example Fund;3;20,00;60,00;;;60,00;Depot-B;Depot-A;;
        """)

      assert %Preview{entries: [entry], errors: [%{row: 3, message: message}]} = preview
      assert entry.source_row == 2
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
      assert message =~ "row 2"
    end

    test "never pairs two different transfers between the same accounts" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;250,00;;;250,00;Cash-B;Cash-A;;
        2024-08-13 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        """)

      assert %Preview{errors: [], entries: entries} = preview
      assert Enum.map(entries, & &1.source_row) == [2, 3, 4, 5]

      assert Enum.map(entries, &direction/1) == [
               {"cash_transfer", nil, "Cash-A", nil, "Cash-B"},
               {"cash_transfer", nil, "Cash-A", nil, "Cash-B"},
               {"cash_transfer", nil, "Cash-A", nil, "Cash-B"},
               {"cash_transfer", nil, "Cash-B", nil, "Cash-A"}
             ]
    end

    test "pairs each receiving row with one sending row, never two" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;Cash-B;Cash-A;;
        """)

      assert Enum.map(preview.entries, & &1.source_row) == [2, 3, 6]
      assert [%{row: 4, message: first}, %{row: 5, message: second}] = preview.errors
      assert first =~ "row 2"
      assert second =~ "row 3"
    end

    # The closing act's review round (Sprint 18 C1): a file assembled from
    # two lists may write the same amount in two ways, and the converter's
    # security-transfer label is a sending row like PP's own.
    test "pairs the two sides whatever way each row writes the amount" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;Cash-A;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1000;;;1000;Cash-B;Cash-A;;
        """)

      assert %Preview{entries: [entry], errors: [%{row: 3, message: message}]} = preview
      assert entry.source_row == 2
      assert message =~ "row 2"
    end

    # ADR-0053: each side books its own Gesamtpreis, Betrag + U on the
    # sending row and Betrag − U on the receiving row, so the two sides of
    # one transfer carrying units pair on the file's Betrag, as before.
    test "pairs both sides of one cash transfer that carry fees and taxes" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;2,00;0,50;1.002,50;Cash-A;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;2,00;0,50;997,50;Cash-B;Cash-A;;
        """)

      assert %Preview{entries: [entry], errors: [%{row: 3, message: message}]} = preview
      assert entry.source_row == 2
      assert direction(entry) == {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}
      assert Decimal.equal?(entry.gross_amount, Decimal.new("1002.50"))
      assert message =~ "row 2"
    end

    test "pairs a receiving row with the converter's security-transfer row" do
      preview =
        transfers("""
        2024-11-15 21:00:00;Umbuchung (Wertpapier);Example Fund;3;20,00;60,00;;;60,00;Depot-A;Depot-B;;
        2024-11-15 21:00:00;Umbuchung (Eingang);Example Fund;3;20,00;60,00;;;60,00;Depot-B;Depot-A;;
        """)

      assert %Preview{entries: [entry], errors: [%{row: 3, message: message}]} = preview
      assert entry.source_row == 2
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
      assert message =~ "row 2"
    end
  end

  # User story (#1044):
  # As an operator importing a Portfolio Performance CSV that holds a transfer
  # row whose Gegenkonto is blank,
  # I want that row named in the preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria (board ux-design-2026-10-04/09-import-correction):
  # - A transfer row with a blank Gegenkonto, a cash or a security transfer,
  #   the sending or the receiving side, is the row error "transfer without a
  #   counter account — row not imported". A receiving row's message names no
  #   ledger field, the swapped `cash_account_id` included.
  # - The rest of the file previews, and a transfer naming both sides books as
  #   before.
  # - The German message reads "Umbuchung ohne Gegenkonto — Zeile nicht
  #   übernommen".
  describe "parse/2 a transfer row without a Gegenkonto (#1044)" do
    @no_counter "transfer without a counter account — row not imported"

    test "a sending cash transfer with a blank Gegenkonto is a row error; the rest previews" do
      preview =
        transfers("""
        2024-08-01 00:00:00;Einlage;;;;500,00;;;500,00;Cash-A;;;
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;Cash-A;;;
        2024-08-13 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;Cash-B;;
        """)

      assert [%{row: 3, message: @no_counter}] = preview.errors
      assert Enum.map(preview.entries, & &1.source_row) == [2, 4]

      assert direction(List.last(preview.entries)) ==
               {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}
    end

    test "a receiving cash transfer with a blank Gegenkonto is the same row error" do
      preview =
        transfers("2024-08-12 10:00:00;Umbuchung (Eingang);;;;100,00;;;100,00;Cash-B;;;\n")

      assert %Preview{entries: [], errors: [%{row: 2, message: message}]} = preview
      assert message == @no_counter
      refute message =~ "cash_account_id"
    end

    test "a security transfer with a blank Gegenkonto is the same row error, either side" do
      preview =
        transfers("""
        2024-11-15 21:00:00;Umbuchung (Ausgang);Example Fund;3;20,00;60,00;;;60,00;Depot-A;;;
        2024-11-15 21:00:00;Umbuchung (Eingang);Example Fund;3;20,00;60,00;;;60,00;Depot-B;  ;;
        2024-11-15 21:00:00;Umbuchung (Wertpapier);Example Fund;3;;60,00;;;60,00;Depot-A;;;
        2024-11-16 21:00:00;Umbuchung (Ausgang);Example Fund;1;20,00;20,00;;;20,00;Depot-A;Depot-B;;
        """)

      assert Enum.map(preview.errors, &{&1.row, &1.message}) == [
               {2, @no_counter},
               {3, @no_counter},
               {4, @no_counter}
             ]

      assert [entry] = preview.entries
      assert direction(entry) == {"security_transfer", "Depot-A", nil, "Depot-B", nil}
    end

    test "names the row in German" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      preview =
        transfers("2024-08-12 10:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;Cash-A;;;\n")

      assert [%{row: 2, message: "Umbuchung ohne Gegenkonto — Zeile nicht übernommen"}] =
               preview.errors
    end
  end

  # User story (#1044, the review round):
  # As an operator importing a Portfolio Performance CSV,
  # I want every row that names no account the ledger could book it on named
  # in the preview and left out,
  # so that no single row fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - A transfer row with a blank Konto, either side, cash or security, is the
  #   row error "transfer without an account — row not imported" ("Umbuchung
  #   ohne Konto — Zeile nicht übernommen").
  # - A transfer row whose Konto and Gegenkonto name the same account or depot
  #   is no row error: it previews, and the apply skips it and lists it under
  #   the internal transfers (ADR-0050 §5, invariant 7), as it does a JSON
  #   transfer naming one account twice.
  # - A Kauf or Verkauf with a blank Gegenkonto, its cash account, is the row
  #   error "buy without a counter account — row not imported" / "sell
  #   without a counter account — row not imported" ("Kauf ohne Gegenkonto —
  #   Zeile nicht übernommen" / "Verkauf ohne Gegenkonto — …").
  # - A row of any other kind with a blank Konto, and a Kauf or a Verkauf with
  #   its Gegenkonto but a blank Konto, its depot, is the row error "deposit
  #   without an account — row not imported" ("Einlage ohne Konto — Zeile
  #   nicht übernommen"), each kind in its own words.
  # - The other rows preview.
  describe "parse/2 a row that names no account to book on (#1044)" do
    test "a transfer with a blank Konto is a row error, either side, cash or security" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;;Cash-B;;
        2024-08-12 10:00:00;Umbuchung (Eingang);;;;100,00;;;100,00;  ;Cash-A;;
        2024-11-15 21:00:00;Umbuchung (Ausgang);Example Fund;3;20,00;60,00;;;60,00;;Depot-B;;
        2024-11-15 21:00:00;Umbuchung (Wertpapier);Example Fund;3;;60,00;;;60,00;;Depot-B;;
        2024-08-13 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;Cash-B;;
        """)

      no_account = "transfer without an account — row not imported"

      assert Enum.map(preview.errors, &{&1.row, &1.message}) == [
               {2, no_account},
               {3, no_account},
               {4, no_account},
               {5, no_account}
             ]

      assert Enum.map(preview.entries, & &1.source_row) == [6]
    end

    # ADR-0050 §5 and its invariant 7: a transfer whose two legs are one
    # account or depot is void, and the apply skips it unconditionally and
    # reports it in `internal_transfers`, never as an error. So the parser
    # passes it on as it reads, as the JSON parser does; the apply's half is
    # pinned in test/portfolixir/imports/reimport_contract_test.exs.
    test "a transfer whose Konto and Gegenkonto are the same previews, for the apply to skip (ADR-0050 §5)" do
      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;Cash-A;Cash-A;;
        2024-08-14 10:00:00;Umbuchung (Eingang);;;;100,00;;;100,00;Cash-A; Cash-A ;;
        2024-11-15 21:00:00;Umbuchung (Ausgang);Example Fund;3;20,00;60,00;;;60,00;Depot-A;Depot-A;;
        2024-08-13 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;Cash-B;;
        """)

      assert preview.errors == []

      assert Enum.map(preview.entries, &{&1.source_row, direction(&1)}) == [
               {2, {"cash_transfer", nil, "Cash-A", nil, "Cash-A"}},
               {3, {"cash_transfer", nil, "Cash-A", nil, "Cash-A"}},
               {4, {"security_transfer", "Depot-A", nil, "Depot-A", nil}},
               {5, {"cash_transfer", nil, "Cash-A", nil, "Cash-B"}}
             ]
    end

    test "a buy or a sell with a blank Gegenkonto is a row error" do
      preview =
        transfers("""
        2024-01-15 10:01:00;Kauf;Example Fund;10;150,00;1.500,00;;;1.500,00;Depot-A;;;
        2024-02-15 10:01:00;Verkauf;Example Fund;5;160,00;800,00;;;800,00;Depot-A; ;;
        2024-03-15 10:01:00;Kauf;Example Fund;1;150,00;150,00;;;150,00;Depot-A;Cash-A;;
        """)

      assert Enum.map(preview.errors, &{&1.row, &1.message}) == [
               {2, "buy without a counter account — row not imported"},
               {3, "sell without a counter account — row not imported"}
             ]

      assert Enum.map(preview.entries, & &1.source_row) == [4]
    end

    # Each row is complete but for its Konto, so nothing else refuses it.
    @without_konto [
      {"Kauf;Example Fund;10;150,00;1.500,00;;;1.500,00;;Cash-A;;", "buy", "Kauf"},
      {"Verkauf;Example Fund;5;160,00;800,00;;;800,00;  ;Cash-A;;", "sell", "Verkauf"},
      {"Dividende;Example Fund;10;;12,50;;;12,50;;;;", "dividend", "Dividende"},
      {"Zinsen;;;;2,00;;;2,00;;;;", "interest", "Zinsen"},
      {"Einlage;;;;250,00;;;250,00;;;;", "deposit", "Einlage"},
      {"Entnahme;;;;25,00;;;25,00;  ;;;", "removal", "Entnahme"},
      {"Gebühren;;;;5,00;;;5,00;;;;", "fee", "Gebühren"},
      {"Steuern;;;;3,00;;;3,00;;;;", "tax", "Steuern"},
      {"Steuerrückerstattung;;;;1,50;;;1,50;;;;", "tax refund", "Steuererstattung"},
      {"Einlieferung;Example Fund;2;20,00;40,00;;;40,00;;;;", "inbound delivery", "Einlieferung"},
      {"Auslieferung;Example Fund;2;20,00;40,00;;;40,00;;;;", "outbound delivery", "Auslieferung"}
    ]

    for {row, kind, german} <- @without_konto do
      test "#{kind} with a blank Konto: a row error, and the deposit beside it previews" do
        file = """
        2024-08-01 00:00:00;Einlage;;;;500,00;;;500,00;Cash-A;;;
        2024-08-02 00:00:00;#{unquote(row)}
        """

        assert %Preview{entries: [deposit], errors: errors} = transfers(file)
        assert {deposit.kind, deposit.source_row} == {"deposit", 2}

        assert errors == [
                 %{row: 3, message: "#{unquote(kind)} without an account — row not imported"}
               ]

        Gettext.put_locale(PortfolixirWeb.Gettext, "de")

        assert [%{message: message}] = transfers(file).errors
        assert message == "#{unquote(german)} ohne Konto — Zeile nicht übernommen"
      end
    end

    test "names each row in German" do
      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      preview =
        transfers("""
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;;Cash-B;;
        2024-01-15 10:01:00;Kauf;Example Fund;10;150,00;1.500,00;;;1.500,00;Depot-A;;;
        2024-02-15 10:01:00;Verkauf;Example Fund;5;160,00;800,00;;;800,00;Depot-A;;;
        """)

      assert Enum.map(preview.errors, & &1.message) == [
               "Umbuchung ohne Konto — Zeile nicht übernommen",
               "Kauf ohne Gegenkonto — Zeile nicht übernommen",
               "Verkauf ohne Gegenkonto — Zeile nicht übernommen"
             ]
    end
  end

  # User story (a row's Wertpapier):
  # As an operator importing a CSV a converter wrote, or I edited by hand,
  # I want a row of a kind that books on a security, but names none, named in
  # the preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - A Dividende, a Kauf, a Verkauf, an Einlieferung, an Auslieferung and an
  #   "Umbuchung (Wertpapier)" with a blank Wertpapier is the row error
  #   "dividend without a security — row not imported" ("Dividende ohne
  #   Wertpapier — Zeile nicht übernommen"), each kind in the words a JSON v1
  #   row reads, and the deposit beside it previews.
  # - It is named after a blank Konto and before a blank Stück.
  # - Zinsen, Gebühren, Steuern and a Steuerrückerstattung without a
  #   Wertpapier preview, and so does an "Umbuchung (Ausgang)": without one it
  #   is a cash account's.
  describe "parse/2 a row of a kind that books on a security, but names none" do
    for {row, kind, german} <- [
          {"Dividende;;10;;12,50;;;12,50;Cash-A;;;", "dividend", "Dividende"},
          {"Kauf;  ;5;12,00;60,00;;;60,00;Depot-A;Cash-A;;", "purchase", "Kauf"},
          {"Verkauf;;5;12,00;60,00;;;60,00;Depot-A;Cash-A;;", "sale", "Verkauf"},
          {"Einlieferung;;5;12,00;;;;;Depot-A;;;", "inbound delivery", "Einlieferung"},
          {"Auslieferung;;5;12,00;;;;;Depot-A;;;", "outbound delivery", "Auslieferung"},
          {"Umbuchung (Wertpapier);;5;;;;;;Depot-A;Depot-B;;", "security transfer",
           "Wertpapierumbuchung"}
        ] do
      test "#{kind}: a row error, and the deposit beside it previews" do
        file = """
        2024-08-01 00:00:00;Einlage;;;;500,00;;;500,00;Cash-A;;;
        2024-08-02 00:00:00;#{unquote(row)}
        """

        assert %Preview{entries: [deposit], errors: errors} = transfers(file)
        assert {deposit.kind, deposit.source_row} == {"deposit", 2}

        assert errors == [
                 %{row: 3, message: "#{unquote(kind)} without a security — row not imported"}
               ]

        Gettext.put_locale(PortfolixirWeb.Gettext, "de")

        assert [%{message: message}] = transfers(file).errors
        assert message == "#{unquote(german)} ohne Wertpapier — Zeile nicht übernommen"
      end
    end

    test "is named after a blank Konto and before a blank Stück" do
      file = """
      2024-08-02 00:00:00;Kauf;;;12,00;60,00;;;60,00;;Cash-A;;
      2024-08-02 00:00:00;Kauf;;;;60,00;;;60,00;Depot-A;Cash-A;;
      """

      assert Enum.map(transfers(file).errors, & &1.message) == [
               "buy without an account — row not imported",
               "purchase without a security — row not imported"
             ]
    end

    test "a cash row without a Wertpapier previews" do
      file = """
      2024-08-02 00:00:00;Zinsen;;;;2,00;;;2,00;Cash-A;;;
      2024-08-02 00:00:00;Gebühren;;;;5,00;;;5,00;Cash-A;;;
      2024-08-02 00:00:00;Steuern;;;;3,00;;;3,00;Cash-A;;;
      2024-08-02 00:00:00;Steuerrückerstattung;;;;1,50;;;1,50;Cash-A;;;
      2024-08-02 00:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;Cash-B;;
      """

      assert %Preview{entries: entries, errors: []} = transfers(file)
      assert Enum.map(entries, & &1.kind) == ~w(interest fee tax tax_refund cash_transfer)
    end
  end

  # User story (a row's Stück and Kurs):
  # As an operator importing a CSV a converter wrote, or I edited by hand,
  # I want a row that moves shares without a positive Stück, and a trade
  # without a Kurs the ledger could book, named in the preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - A Kauf, a Verkauf, an Einlieferung, an Auslieferung and a transfer of a
  #   security, either side, whose Stück is blank, 0, below 0, or 0 once
  #   rounded to the twelve decimals the ledger keeps, is the row error "buy
  #   without a quantity above 0 — row not imported" ("Kauf ohne Stückzahl
  #   über 0 — Zeile nicht übernommen"), each kind in its own words.
  # - A Kauf or a Verkauf whose Kurs is blank or below 0 is "buy without a
  #   Kurs of at least 0 — row not imported" ("Kauf ohne Kurs von mindestens
  #   0 — …"); a delivery whose Kurs is below 0 is "inbound delivery with a
  #   Kurs below 0 — …" ("Einlieferung mit einem Kurs unter 0 — …").
  # - A trade at a Kurs of 0 (a free allotment, a worthless write-off) and a
  #   delivery or a transfer without a Kurs preview, and so does a Dividende
  #   without Stück.
  describe "parse/2 a row that moves shares without a quantity or a price to book" do
    for {type, kind, german} <- [
          {"Kauf", "buy", "Kauf"},
          {"Verkauf", "sell", "Verkauf"},
          {"Einlieferung", "inbound delivery", "Einlieferung"},
          {"Auslieferung", "outbound delivery", "Auslieferung"},
          {"Umbuchung (Ausgang)", "transfer", "Umbuchung"},
          {"Umbuchung (Eingang)", "transfer", "Umbuchung"},
          {"Umbuchung (Wertpapier)", "transfer", "Umbuchung"}
        ] do
      test "#{type} without a Stück above 0: a row error, and the deposit beside it previews" do
        rows =
          for stueck <- ["", "0", "-5", "0,0000000000004"],
              do:
                "2024-08-02 00:00:00;#{unquote(type)};Example Fund;#{stueck};12,00;60,00;;;60,00;Depot-A;Gegen-B;;\n"

        file = "2024-08-01 00:00:00;Einlage;;;;500,00;;;500,00;Cash-A;;;\n" <> Enum.join(rows)

        assert %Preview{entries: [deposit], errors: errors} = transfers(file)
        assert {deposit.kind, deposit.source_row} == {"deposit", 2}

        message = "#{unquote(kind)} without a quantity above 0 — row not imported"
        assert errors == for(row <- 3..6, do: %{row: row, message: message})

        Gettext.put_locale(PortfolixirWeb.Gettext, "de")

        assert transfers(file).errors |> Enum.map(& &1.message) |> Enum.uniq() ==
                 ["#{unquote(german)} ohne Stückzahl über 0 — Zeile nicht übernommen"]
      end
    end

    test "a trade without a Kurs of at least 0, and a delivery below 0, are row errors" do
      file = """
      2024-08-02 00:00:00;Kauf;Example Fund;5;;60,00;;;60,00;Depot-A;Cash-A;;
      2024-08-02 00:00:00;Kauf;Example Fund;5;-12,00;60,00;;;60,00;Depot-A;Cash-A;;
      2024-08-02 00:00:00;Verkauf;Example Fund;5;;60,00;;;60,00;Depot-A;Cash-A;;
      2024-08-02 00:00:00;Verkauf;Example Fund;5;-12,00;60,00;;;60,00;Depot-A;Cash-A;;
      2024-08-02 00:00:00;Einlieferung;Example Fund;5;-12,00;;;;;Depot-A;;;
      2024-08-02 00:00:00;Auslieferung;Example Fund;5;-12,00;;;;;Depot-A;;;
      """

      assert %Preview{entries: [], errors: errors} = transfers(file)

      assert Enum.map(errors, &{&1.row, &1.message}) == [
               {2, "buy without a Kurs of at least 0 — row not imported"},
               {3, "buy without a Kurs of at least 0 — row not imported"},
               {4, "sell without a Kurs of at least 0 — row not imported"},
               {5, "sell without a Kurs of at least 0 — row not imported"},
               {6, "inbound delivery with a Kurs below 0 — row not imported"},
               {7, "outbound delivery with a Kurs below 0 — row not imported"}
             ]

      Gettext.put_locale(PortfolixirWeb.Gettext, "de")

      assert transfers(file).errors |> Enum.map(& &1.message) |> Enum.uniq() == [
               "Kauf ohne Kurs von mindestens 0 — Zeile nicht übernommen",
               "Verkauf ohne Kurs von mindestens 0 — Zeile nicht übernommen",
               "Einlieferung mit einem Kurs unter 0 — Zeile nicht übernommen",
               "Auslieferung mit einem Kurs unter 0 — Zeile nicht übernommen"
             ]
    end

    test "a Kurs of 0, a share movement without a Kurs, and a Dividende without Stück preview" do
      file = """
      2024-08-02 00:00:00;Kauf;Example Fund;5;0,00;3,00;;;3,00;Depot-A;Cash-A;;
      2024-08-03 00:00:00;Verkauf;Example Fund;5;0,00;3,00;;;3,00;Depot-A;Cash-A;;
      2024-08-04 00:00:00;Einlieferung;Example Fund;5;;;;;;Depot-A;;;
      2024-08-05 00:00:00;Auslieferung;Example Fund;5;;;;;;Depot-A;;;
      2024-08-06 00:00:00;Umbuchung (Wertpapier);Example Fund;5;;;;;;Depot-A;Depot-B;;
      2024-08-07 00:00:00;Dividende;Example Fund;;;12,50;;;12,50;Cash-A;;;
      """

      assert %Preview{entries: entries, errors: []} = transfers(file)
      assert Enum.map(entries, & &1.source_row) == [2, 3, 4, 5, 6, 7]
    end
  end

  # User story (#1128; board ux-design-2026-10-07/01-import-preview ⑤):
  # As the operator who opens the file to find the row the preview names,
  # I want "Row N" to be the row a spreadsheet shows for that line, the header
  # being row 1,
  # so that I land on the row meant and not on the one above it.
  #
  # Acceptance criteria:
  # - The first booking row under the header is row 2: the row a spreadsheet
  #   shows as 7 is "Row 7" in a row error and in the receiving side's
  #   warning, and it is the source row of the entry it books.
  # - A refund split off the row a spreadsheet shows as 4 is "4.tax_refund.1",
  #   and its note names row 4.
  # - No content hash reads the number: the K2 digests pinned in
  #   `CsvHashPinTest` are the digests the file hashed to before.
  describe "parse/2 numbers a row as a spreadsheet shows the file (#1128)" do
    test "the header is row 1, so the row a spreadsheet shows as 7 is row 7" do
      preview =
        CsvParser.parse("""
        Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle
        2024-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Cash-A;;;
        2024-03-15 00:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;Cash-A;Cash-B;;
        2024-03-16 00:00:00;Dividende;Synthetic AG;10;;20,00;;-1,00;;Cash-A;;;
        2024-03-15 00:00:00;Umbuchung (Eingang);;;;100,00;;;100,00;Cash-B;Cash-A;;
        2024-04-01 00:00:00;Zinsen;;;;2,00;;;2,00;Cash-A;;;
        2024-08-12 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;;;
        """)

      assert {:ok, %Preview{entries: entries, errors: errors}} = preview

      assert errors == [
               %{
                 row: 5,
                 message: "receiving side of the transfer in row 3 — booked once, from that row"
               },
               %{row: 7, message: "transfer without a counter account — row not imported"}
             ]

      assert Enum.map(entries, & &1.source_row) == [2, 3, 4, 6]

      dividend = Enum.find(entries, &(&1.kind == "dividend"))
      assert [refund] = dividend.companion_entries
      assert refund.source_row == "4.tax_refund.1"
      assert refund.note == "Auto-split tax refund from row 4"
    end
  end

  # User story (#948):
  # As an operator importing a Portfolio Performance CSV,
  # I want the currency check the JSON path runs never to refuse a CSV row,
  # so that a file every row of which books in EUR previews as before.
  #
  # Acceptance criteria:
  # - Every CSV entry books in EUR and carries no security currency, so the
  #   shared row check (`PortfolioPerformance.row_error/1`) passes each one.
  test "a CSV row books in EUR, and the shared currency check never refuses it" do
    {:ok, preview} = CsvParser.parse(read!("sample.csv"))
    entries = Entry.flatten(preview.entries)

    assert preview.errors == []
    assert entries != []
    assert Enum.all?(entries, &(&1.currency_code == "EUR"))
    assert Enum.all?(entries, &(is_nil(&1.security) or is_nil(&1.security.currency)))
    assert Enum.all?(entries, &is_nil(PortfolioPerformance.row_error(&1)))
  end

  # User story (#1355's parse_date line; stacked PR closing act, S3):
  # As an operator importing a Portfolio Performance CSV,
  # I want a `Datum` of only spaces named as a row without a date,
  # so that the message does not call an empty value unreadable.
  #
  # Acceptance criteria:
  # - A `Datum` of spaces reads "no date — row not imported", as an empty
  #   one does, never "unreadable date “”".
  test "a Datum of only spaces is a row without a date" do
    header =
      "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

    for datum <- ["", "   "] do
      assert {:ok, %Preview{entries: [], errors: [%{row: 2, message: message}]}} =
               CsvParser.parse(header <> "#{datum};Einlage;;;;25,00;;;25,00;Test-Cash;;;\n")

      assert {datum, message} == {datum, PortfolioPerformance.missing_date_message()}
    end

    # A row too short to reach a last `Datum` column has no date either.
    last =
      "Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle;Datum\n"

    assert {:ok, %Preview{entries: [], errors: [%{row: 2, message: message}]}} =
             CsvParser.parse(last <> "Einlage;;;;25,00;;;25,00;Test-Cash\n")

    assert message == PortfolioPerformance.missing_date_message()
  end
end
