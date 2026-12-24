defmodule Portfolixir.Imports.PortfolioPerformance.CsvParserTest do
  # What one row of a Portfolio Performance CSV becomes on the preview: an
  # entry, or the row's error in the reader's language. A table holds one
  # column or one rule, and names every row of it that does not hold. What a
  # whole file is refused for is in parser_robustness_test.exs, what a refused
  # row leaves in the ledger in negative_tax_booking_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.PPExport

  alias Portfolixir.Imports.Decimals
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Input.Text

  @fixtures Path.expand("../../../support/fixtures/portfolio_performance", __DIR__)

  # The sound row that stands beside each refused one, as row 2 of the file.
  @deposit "2024-08-01 00:00:00;Einlage;;;;500,00;;;500,00;Cash-A;;;"

  # User story:
  # As a local portfolio maintainer importing the CSV variant of my
  # Portfolio Performance export,
  # I want every kind it writes, in its German words and numbers, read into
  # the entry the JSON export gives,
  # so that one preview serves whichever file I dragged in.
  #
  # Acceptance criteria:
  # - Each of the thirteen kinds has its account and its depot, the
  #   Gegenkonto as the kind reads it; a dividend, an interest, a fee, a tax,
  #   a refund and a cash transfer need no Wertpapier.
  # - Every entry books in EUR (#948) and passes the check both parsers share;
  #   one that names a security has no ISIN and says so.
  test "each kind of the sample export becomes an entry on its accounts" do
    assert {:ok, %Preview{format: :csv, errors: [], entries: entries}} =
             "sample.csv" |> fixture!() |> CsvParser.parse(filename: "sample.csv")

    fund = "iShares Core Examplia World UCITS ETF"

    # {kind, depot, account, counter depot, counter account, security}
    assert for(entry <- entries, do: Tuple.insert_at(places(entry), 5, security(entry))) == [
             {"buy", "Test-Depot", "Test-Cash", nil, nil, "Arbolia Inc."},
             {"sell", "Test-Depot", "Test-Cash", nil, nil, "Arbolia Inc."},
             {"dividend", nil, "Test-Cash", nil, nil, "Arbolia Inc."},
             {"interest", nil, "Test-Cash", nil, nil, nil},
             {"deposit", nil, "Test-Cash", nil, nil, nil},
             {"removal", nil, "Test-Cash", nil, nil, nil},
             {"fee", nil, "Test-Cash", nil, nil, nil},
             {"tax", nil, "Test-Cash", nil, nil, nil},
             {"tax_refund", nil, "Test-Cash", nil, nil, nil},
             {"cash_transfer", nil, "Test-Cash", nil, "Test-Cash-2", nil},
             {"inbound_delivery", "Test-Depot", nil, nil, nil, fund},
             {"outbound_delivery", "Test-Depot", nil, nil, nil, fund},
             {"security_transfer", "Test-Depot", nil, "Test-Depot-2", nil, fund}
           ]

    for entry <- entries do
      assert entry.currency_code == "EUR"
      assert PortfolioPerformance.row_error(entry) == nil

      if entry.security do
        assert %{isin: nil, currency: nil} = entry.security
        assert entry.warnings == ["csv-without-isin"]
      end
    end
  end

  # User story (ADR-0053 §1, §3, §5; risk-tier: money, idempotency):
  # As the operator dropping the CSV Portfolio Performance exports,
  # I want each row to book the cash PP writes in its Gesamtpreis, and to be
  # recognised by its Betrag, the gross value before fees and taxes,
  # so that my cash balances match Portfolio Performance's to the cent and a
  # file I dropped before books nothing twice.
  #
  # Acceptance criteria:
  # - A row books its Gesamtpreis; one without it (a converter's) its Betrag,
  #   and one without a Betrag its Gesamtpreis.
  # - The amount its content hash reads is the Betrag, whatever it books.
  # - A kind without cash (a delivery, a security transfer) books and hashes
  #   none, whatever its money cells say.
  # - A negative Steuern is a refund booked beside the row: the row's own cash
  #   less the refund on a credit, plus it on a debit, so the two together
  #   move the cash cell (A1, K13).
  # - Gesamtpreis and Betrag are compared to the cent, and a Gebühren written
  #   with a minus is the fee it books.
  test "a row books its Gesamtpreis, else its Betrag, and its hash reads the Betrag" do
    books!([
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;1,00;1.503,50;Depot;Cash;;",
       gross_amount: "1503.50",
       hash_amount: "1500.00",
       quantity: "10",
       price: "150.00",
       fees: "2.50",
       taxes: "1.00"},
      {"2024-04-22 12:25:00;Verkauf;Synthetic AG;10;181,45;1.814,50;2,50;12,00;1.800,00;Depot;Cash;;",
       gross_amount: "1800.00", hash_amount: "1814.50", taxes: "12.00"},
      {"2024-02-15 00:00:00;Dividende;Synthetic AG;50;;11,54;;2,41;9,13;Cash;;;",
       gross_amount: "9.13", hash_amount: "11.54"},
      {"2024-12-30 00:00:00;Zinsen;;;;5,75;;1,20;4,55;Cash;;;",
       gross_amount: "4.55", hash_amount: "5.75"},
      {"2024-01-02 00:00:00;Einlage;;;;5.000,00;;;5.000,00;Cash;;;",
       gross_amount: "5000.00", hash_amount: "5000.00"},
      # Each side of a transfer books its own Gesamtpreis.
      {"2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;2,00;0,50;1.002,50;Cash;Cash-2;;",
       gross_amount: "1002.50", hash_amount: "1000.00"},
      {"2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;2,00;0,50;997,50;Cash-2;Cash;;",
       gross_amount: "997.50", hash_amount: "1000.00"},
      # A converter's rows, without a Gesamtpreis.
      {"2025-01-06 10:15:00;Kauf;Synthetic AG;40;80,50;3.221,00;1,00;;;Depot;Cash;;",
       gross_amount: "3221.00", hash_amount: "3221.00"},
      {"2025-06-16 00:00:00;Dividende;Synthetic AG;10;;7,36;;2,64;;Cash;;;",
       gross_amount: "7.36", hash_amount: "7.36"},
      {"2025-09-01 14:00:00;Verkauf;Synthetic AG;10;62,00;612,50;1,50;6,00;;Depot;Cash;;",
       gross_amount: "612.50", hash_amount: "612.50"},
      # No Betrag, so nothing to hash and nothing the Gesamtpreis contradicts.
      {"2024-01-02 00:00:00;Einlage;;;;;;;250,00;Cash;;;",
       gross_amount: "250.00", hash_amount: nil},
      {"2024-01-02 00:00:00;Einlage;;;;;1,00;;250,00;Cash;;;",
       gross_amount: "250.00", hash_amount: nil},
      # The kinds without cash.
      {"2024-09-04 00:00:00;Einlieferung;Synthetic Fund;5;20,00;100,00;1,00;;999,00;Depot;;;",
       gross_amount: nil, hash_amount: nil},
      {"2024-10-01 00:00:00;Auslieferung;Synthetic Fund;2;40,00;80,00;;;999,00;Depot;;;",
       gross_amount: nil, hash_amount: nil},
      {"2024-11-15 21:00:00;Umbuchung (Ausgang);Synthetic Fund;3;66,67;200,00;;;1,00;Depot;Depot-2;;",
       gross_amount: nil, hash_amount: nil},
      {"2024-11-20 00:00:00;Einlieferung;Synthetic Fund;1;20,00;20,00;;;abc;Depot;;;",
       gross_amount: nil, hash_amount: nil},
      # Refunds: a credit and a debit of PP's, then the same of a converter's.
      {"2024-03-15 00:00:00;Dividende;Synthetic AG;10;;10,00;0,50;-1,00;10,50;Cash;;;",
       gross_amount: "9.50", hash_amount: "10.00", taxes: "0", refund: "1.00"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;2,50;-1,00;1.001,50;Depot;Cash;;",
       gross_amount: "1002.50", hash_amount: "1000.00", refund: "1.00"},
      {"2024-03-15 00:00:00;Dividende;Synthetic AG;10;;9,00;;-1,00;;Cash;;;",
       gross_amount: "8.00", hash_amount: "9.00", refund: "1.00"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.001,50;2,50;-1,00;;Depot;Cash;;",
       gross_amount: "1002.50", hash_amount: "1001.50", refund: "1.00"},
      {"2024-06-14 15:30:00;Verkauf;Synthetic AG;10;10,00;120,00;5,00;-25,00;;Depot;Cash;;",
       gross_amount: "95.00", hash_amount: "120.00", refund: "25.00"},
      # Four tenths of a cent contradict nothing, in either cell.
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,004;2,50;;1.502,50;Depot;Cash;;",
       gross_amount: "1502.50"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,504;Depot;Cash;;",
       gross_amount: "1502.504"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;-2,50;;1.002,50;Depot;Cash;;",
       gross_amount: "1002.50", fees: "2.50"},
      {"2026-03-03 00:00:00;Kauf;Synthetic AG;10;100,00;1.002,50;-2,50;;;Depot;Cash;;",
       gross_amount: "1002.50", fees: "2.50"}
    ])

    # A file without the column books every row's Betrag.
    columns = "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Konto;Gegenkonto"

    books!(
      [
        {"2025-01-06 10:15:00;Kauf;Synthetic AG;40;80,50;3.221,00;1,00;;Depot;Cash",
         gross_amount: "3221.00"},
        {"2025-06-16 00:00:00;Dividende;Synthetic AG;10;;7,36;;2,64;Cash;", gross_amount: "7.36"}
      ],
      &Enum.join([columns | &1], "\n")
    )
  end

  # User story (ADR-0053 §2, K5; risk-tier: money):
  # As the operator dropping a CSV whose Gesamtpreis contradicts its Betrag,
  # Gebühren and Steuern,
  # I want that row named with the cells as the file wrote them and the
  # Gesamtpreis they give, and left out,
  # so that the import never guesses which cell is wrong.
  #
  # Acceptance criteria:
  # - A debit's Gesamtpreis is its Betrag plus Gebühren and Steuern, a
  #   credit's its Betrag less them, Gebühren as a magnitude and Steuern with
  #   its sign.
  # - The error names the units the row carries, in one of four forms.
  test "a Gesamtpreis that contradicts the row's other cells is its error" do
    rows = [
      {"2024-01-02 00:00:00;Einlage;;;;250,00;;;251,00;Cash;;;",
       "Gesamtpreis 251,00 does not match Betrag 250,00 (expected 250,00) — row not imported",
       "Gesamtpreis 251,00 passt nicht zu Betrag 250,00 (erwartet 250,00) — Zeile nicht übernommen"},
      {"2024-04-22 12:25:00;Verkauf;Synthetic AG;10;150,25;1.502,50;2,50;;1.505,00;Depot;Cash;;",
       "Gesamtpreis 1.505,00 does not match Betrag 1.502,50 and Gebühren 2,50 " <>
         "(expected 1.500,00) — row not imported",
       "Gesamtpreis 1.505,00 passt nicht zu Betrag 1.502,50 und Gebühren 2,50 " <>
         "(erwartet 1.500,00) — Zeile nicht übernommen"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,25;1.502,50;2,50;;1.502,50;Depot;Cash;;",
       "Gesamtpreis 1.502,50 does not match Betrag 1.502,50 and Gebühren 2,50 " <>
         "(expected 1.505,00) — row not imported",
       "Gesamtpreis 1.502,50 passt nicht zu Betrag 1.502,50 und Gebühren 2,50 " <>
         "(erwartet 1.505,00) — Zeile nicht übernommen"},
      {"2024-02-15 00:00:00;Dividende;Synthetic AG;10;;11,54;;2,41;9,31;Cash;;;",
       "Gesamtpreis 9,31 does not match Betrag 11,54 and Steuern 2,41 " <>
         "(expected 9,13) — row not imported",
       "Gesamtpreis 9,31 passt nicht zu Betrag 11,54 und Steuern 2,41 " <>
         "(erwartet 9,13) — Zeile nicht übernommen"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;1,00;1.502,50;Depot;Cash;;",
       "Gesamtpreis 1.502,50 does not match Betrag 1.500,00, Gebühren 2,50 and Steuern 1,00 " <>
         "(expected 1.503,50) — row not imported",
       "Gesamtpreis 1.502,50 passt nicht zu Betrag 1.500,00, Gebühren 2,50 und Steuern 1,00 " <>
         "(erwartet 1.503,50) — Zeile nicht übernommen"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;10;100,00;1.000,00;-2,50;;997,50;Depot;Cash;;",
       "Gesamtpreis 997,50 does not match Betrag 1.000,00 and Gebühren -2,50 " <>
         "(expected 1.002,50) — row not imported",
       "Gesamtpreis 997,50 passt nicht zu Betrag 1.000,00 und Gebühren -2,50 " <>
         "(erwartet 1.002,50) — Zeile nicht übernommen"}
    ]

    refused!(rows)

    # A view that hides amounts hides every one the error quotes.
    %Preview{errors: errors, figures: figures} = preview!(csv(Enum.map(rows, &elem(&1, 0))))

    for %{row: row, message: message} <- errors do
      quoted = ~r/-?[\d.]*\d,\d\d/ |> Regex.scan(message) |> List.flatten() |> Enum.uniq()
      assert Enum.sort(figures[row]) == Enum.sort(quoted)
    end
  end

  # The same rule, by kind: Betrag 100,00 with Gebühren 2,00 and Steuern
  # -0,50 makes a debit's Gesamtpreis 101,50 and a credit's 98,50. The row
  # that agrees books the refund of 0,50 beside its own 102,00 or 98,00; a
  # transfer that agrees is refused all the same, for the refund it cannot
  # carry (ADR-0053 A8), which is judged after it.
  test "each cash kind reads its Gesamtpreis in the direction it moves money" do
    # {Typ, Wertpapier, the Gesamtpreis that agrees, the other direction's,
    # what the row that agrees books}
    kinds = [
      {"Kauf", "Synthetic AG", "101,50", "98,50", "102.00"},
      {"Entnahme", "", "101,50", "98,50", "102.00"},
      {"Gebühren", "", "101,50", "98,50", "102.00"},
      {"Steuern", "", "101,50", "98,50", "102.00"},
      {"Verkauf", "Synthetic AG", "98,50", "101,50", "98.00"},
      {"Dividende", "Synthetic AG", "98,50", "101,50", "98.00"},
      {"Zinsen", "", "98,50", "101,50", "98.00"},
      {"Einlage", "", "98,50", "101,50", "98.00"},
      {"Steuerrückerstattung", "", "98,50", "101,50", "98.00"}
    ]

    transfers = [
      {"Umbuchung (Ausgang)", "", "101,50", "98,50", :refused},
      {"Umbuchung (Eingang)", "", "98,50", "101,50", :refused}
    ]

    row = fn type, security, total ->
      "2024-03-01 00:00:00;#{type};#{security};1;100,00;100,00;2,00;-0,50;#{total};A;B;;"
    end

    books!(
      for {type, security, agrees, _other, booked} <- kinds,
          do: {row.(type, security, agrees), gross_amount: booked, refund: "0.50"}
    )

    for {type, security, agrees, _other, :refused} <- transfers do
      assert {^type, "transfer with a tax refund of 0,50: " <> _} =
               {type, outcome(csv([row.(type, security, agrees)]))}
    end

    refused!(
      for {type, security, agrees, other, _booked} <- kinds ++ transfers do
        {row.(type, security, other),
         "Gesamtpreis #{other} does not match Betrag 100,00, Gebühren 2,00 and Steuern -0,50 " <>
           "(expected #{agrees}) — row not imported"}
      end
    )
  end

  # User story (ADR-0053 A5, K14, #1118; risk-tier: money):
  # As the operator dropping a CSV whose sale's own booking would credit
  # nothing or less, because the tax refund split off it is larger than the
  # cash it moved, or because the cash itself is nothing,
  # I want that row named in the preview with what to do instead,
  # so that the sale is never silently skipped at apply and its position
  # never stays held without a word.
  #
  # Acceptance criteria (the wording as board ux-design-2026-10-07/
  # 01-import-preview ③ draws it):
  # - A sale is called a sale, every other credit a booking; the cash cell is
  #   the Gesamtpreis, or a converter row's Betrag, as the file wrote it.
  # - A cash the ledger's six decimals round to 0 is nothing, and a negative
  #   Steuern they round to 0 is no refund to split off.
  # - A debit is not refused.
  test "a credit that would book nothing or less is the row's error" do
    refused!([
      # A worthless position sold at a nominal price, the loss refunding tax.
      {"2024-06-14 15:30:00;Verkauf;Synthetic AG;100;0,01;1,00;5,90;-25,00;20,10;Depot;Cash;;",
       "sell with Gesamtpreis 20,10 and a tax refund of 25,00: -4,90 would remain for the sale — " <>
         "row not imported. Book the sale by hand, and the refund as a tax refund of its own.",
       "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 — " <>
         "Zeile nicht übernommen. Den Verkauf von Hand buchen, die Erstattung als eigene " <>
         "Steuererstattung."},
      {"2024-06-14 15:30:00;Verkauf;Synthetic AG;100;0,01;1,00;5,90;;-4,90;Depot;Cash;;",
       "sell with Gesamtpreis -4,90: nothing would remain for the sale — row not imported. " <>
         "Book the sale by hand.",
       "Verkauf mit Gesamtpreis -4,90: Dem Verkauf bliebe nichts — Zeile nicht übernommen. " <>
         "Den Verkauf von Hand buchen."},
      {"2024-03-15 00:00:00;Dividende;Synthetic AG;10;;1,00;;-1,00;;Cash;;;",
       "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would remain for the booking — " <>
         "row not imported. Enter the booking by hand, and the refund as a tax refund of its own.",
       "Buchung mit Betrag 1,00 und Steuererstattung 1,00: Der Buchung blieben 0,00 — " <>
         "Zeile nicht übernommen. Die Buchung von Hand erfassen, die Erstattung als eigene " <>
         "Steuererstattung."},
      {"2024-01-02 00:00:00;Einlage;;;;0,00;;;0,00;Cash;;;",
       "booking with Gesamtpreis 0,00: nothing would remain for the booking — row not imported. " <>
         "Enter the booking by hand.",
       "Buchung mit Gesamtpreis 0,00: Der Buchung bliebe nichts — Zeile nicht übernommen. " <>
         "Die Buchung von Hand erfassen."},
      {"2024-01-02 00:00:00;Einlage;;;;0,0000004;;;;Cash;;;",
       "booking with Betrag 0,0000004: nothing would remain for the booking — " <>
         "row not imported. Enter the booking by hand.",
       "Buchung mit Betrag 0,0000004: Der Buchung bliebe nichts — Zeile nicht übernommen. " <>
         "Die Buchung von Hand erfassen."},
      {"2024-03-15 00:00:00;Dividende;Synthetic AG;10;;1,00;;-0,9999996;;Cash;;;",
       "booking with Betrag 1,00 and a tax refund of 1,00: 0,00 would remain for the booking — " <>
         "row not imported. Enter the booking by hand, and the refund as a tax refund of its own.",
       "Buchung mit Betrag 1,00 und Steuererstattung 1,00: Der Buchung blieben 0,00 — " <>
         "Zeile nicht übernommen. Die Buchung von Hand erfassen, die Erstattung als eigene " <>
         "Steuererstattung."}
    ])

    books!([
      {"2024-03-16 00:00:00;Steuern;;;;1,00;;-1,00;;Cash;;;",
       gross_amount: "2.00", refund: "1.00"},
      {"2024-01-02 00:00:00;Einlage;;;;0,0000005;;;;Cash;;;", gross_amount: "0.0000005"},
      {"2024-01-15 10:01:00;Kauf;Synthetic AG;100;2,00;200,00;;-0,0000005;200,00;Depot;Cash;;",
       refund: "0.0000005"}
    ])

    # Steuern below the ledger's last decimal: the entry is the untaxed row's.
    for row <- [
          &"2024-01-15 10:01:00;Kauf;Synthetic AG;100;2,00;200,00;;#{&1};200,00;Depot;Cash;;",
          &"2024-06-14 15:30:00;Einlieferung;Synthetic AG;100;0,01;;;#{&1};;Depot;;;"
        ] do
      assert %Entry{companion_entries: []} = entry = outcome(csv([row.("-0,0000004")]))
      assert entry == outcome(csv([row.("0")]))
    end
  end

  # User story (#1188; ADR-0053 A8, K16 and K17):
  # As the operator dropping a Portfolio Performance CSV whose delivery or
  # transfer carries a negative Steuern,
  # I want that row named in the preview with its remedy,
  # so that one row the ledger cannot carry never rolls back the whole file
  # or books a refund on one side of a transfer only.
  #
  # Acceptance criteria (board ux-design-2026-10-09/07-imports ③):
  # - Each kind says it in its own words, the refund in the file's notation;
  #   a receiving row is a transfer too, never a credit that nets to nothing.
  # - A Gesamtpreis that contradicts its Betrag is named first (§2).
  # - The preview keeps the row's would-be entry, its split-off refund
  #   included (K25).
  test "a refund the row's own booking cannot carry is its error" do
    delivery =
      "2026-02-03 00:00:00;Einlieferung;Arbolia Inc.;10;100,00;1.000,00;;-0,40;999,60;Test-Depot;;;"

    transfer =
      "2026-02-10 00:00:00;Umbuchung (Ausgang);;;;105,00;;-5,00;100,00;Test-Cash;Test-Savings;;"

    transfer_en =
      "transfer with a tax refund of 5,00: a transfer moves cash between two accounts, and a " <>
        "refund split off it would land on one side only — row not imported. Book the transfer " <>
        "by hand without it; if money did move, book that as a tax refund of its own."

    transfer_de =
      "Umbuchung mit Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei Konten, " <>
        "eine abgespaltene Erstattung landete nur auf einer Seite — Zeile nicht übernommen. Die " <>
        "Umbuchung ohne sie von Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."

    refused!([
      {delivery,
       "inbound delivery with a tax refund of 0,40: an inbound delivery moves no cash, so the " <>
         "refund would have no account — row not imported. Book the inbound delivery by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Einlieferung mit Steuererstattung 0,40: Eine Einlieferung bewegt kein Geld, die " <>
         "Erstattung hätte kein Konto — Zeile nicht übernommen. Die Einlieferung ohne sie von " <>
         "Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."},
      {"2026-02-05 00:00:00;Auslieferung;Arbolia Inc.;10;100,00;1.000,00;;-0,40;1.000,40;Test-Depot;;;",
       "outbound delivery with a tax refund of 0,40: an outbound delivery moves no cash, so the " <>
         "refund would have no account — row not imported. Book the outbound delivery by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Auslieferung mit Steuererstattung 0,40: Eine Auslieferung bewegt kein Geld, die " <>
         "Erstattung hätte kein Konto — Zeile nicht übernommen. Die Auslieferung ohne sie von " <>
         "Hand buchen; ist Geld geflossen, das als eigene Steuererstattung."},
      {"2026-02-06 00:00:00;Umbuchung (Ausgang);Arbolia Inc.;10;100,00;1.000,00;;-0,40;999,60;A;B;;",
       "security transfer with a tax refund of 0,40: a security transfer moves no cash, so the " <>
         "refund would have no account — row not imported. Book the security transfer by hand " <>
         "without it; if money did move, book that as a tax refund of its own.",
       "Wertpapierumbuchung mit Steuererstattung 0,40: Eine Wertpapierumbuchung bewegt kein " <>
         "Geld, die Erstattung hätte kein Konto — Zeile nicht übernommen. Die " <>
         "Wertpapierumbuchung ohne sie von Hand buchen; ist Geld geflossen, das als eigene " <>
         "Steuererstattung."},
      {transfer, transfer_en, transfer_de},
      {"2026-02-10 00:00:00;Umbuchung (Eingang);;;;0,00;;-5,00;5,00;Test-Savings;Test-Cash;;",
       transfer_en, transfer_de},
      {"2026-02-10 00:00:00;Umbuchung (Ausgang);;;;105,00;;-5,00;99,00;Test-Cash;Test-Savings;;",
       "Gesamtpreis 99,00 does not match Betrag 105,00 and Steuern -5,00 (expected 100,00) — " <>
         "row not imported",
       "Gesamtpreis 99,00 passt nicht zu Betrag 105,00 und Steuern -5,00 (erwartet 100,00) — " <>
         "Zeile nicht übernommen"}
    ])

    %Preview{refused_credits: [first, second]} = preview!(csv([delivery, transfer]))

    for {refused, row, fields} <- [
          {first, 2, kind: "inbound_delivery", gross_amount: nil, refund: "0.40"},
          {second, 3, kind: "cash_transfer", gross_amount: "105.00", refund: "5.00"}
        ] do
      assert {refused.row, facts(refused.entry, fields)} == {row, fields}
    end
  end

  # User story (#1023):
  # As a maintainer importing a Portfolio Performance CSV that moves money or
  # shares between two of my accounts or depots,
  # I want every transfer booked in the direction it moved, whichever of PP's
  # export shapes the file has,
  # so that both cash balances and both depot positions come out right.
  #
  # Acceptance criteria (from Portfolio Performance's source at commit
  # bcae360b, 2026-10-02):
  # - PP labels a cash account's and a depot's transfer alike; a row naming a
  #   security is a security transfer, never a cash transfer.
  # - A sending row reads from Konto to Gegenkonto, a receiving one, which an
  #   account's own list exports, from Gegenkonto to Konto. The converter
  #   writes a security transfer with a label of its own, as a sending row.
  # - One name on both sides is no error here: the apply skips such a row and
  #   lists it under the internal transfers (ADR-0050 §5, invariant 7).
  test "a transfer books from its sender to its receiver, whichever side the row is" do
    cash = "2024-08-12 10:00:00;Umbuchung"
    shares = "2024-11-15 21:00:00;Umbuchung"

    wrong =
      for {line, expected} <- [
            {"#{cash} (Ausgang);;;;1.000,00;;;1.000,00;A;B;;",
             {"cash_transfer", nil, "A", nil, "B"}},
            {"#{cash} (Eingang);;;;1.000,00;;;1.000,00;B;A;;",
             {"cash_transfer", nil, "A", nil, "B"}},
            {"#{shares} (Ausgang);Fund;3;20,00;60,00;;;60,00;A;B;;",
             {"security_transfer", "A", nil, "B", nil}},
            {"#{shares} (Eingang);Fund;3;20,00;60,00;;;60,00;B;A;;",
             {"security_transfer", "A", nil, "B", nil}},
            {"#{shares} (Wertpapier);Fund;3;;60,00;;;60,00;A;B;;",
             {"security_transfer", "A", nil, "B", nil}},
            {"#{cash} (Ausgang);;;;100,00;;;100,00;A;A;;", {"cash_transfer", nil, "A", nil, "A"}},
            {"#{cash} (Eingang);;;;100,00;;;100,00;A; A ;;",
             {"cash_transfer", nil, "A", nil, "A"}},
            {"#{shares} (Ausgang);Fund;3;20,00;60,00;;;60,00;A;A;;",
             {"security_transfer", "A", nil, "A", nil}}
          ],
          answer = outcome(csv([line])),
          not is_struct(answer) or places(answer) != expected do
        "#{line}: #{inspect(answer)}"
      end

    assert wrong == [], Enum.join(wrong, "\n")
  end

  # User story (#1023):
  # As a maintainer whose file carries both sides of one transfer,
  # I want it booked once, from the sending row, and the receiving row named,
  # so that no transfer counts twice and no two transfers become one.
  #
  # Acceptance criteria:
  # - Two sides pair when date, time, security, shares, amount and accounts
  #   agree, however each writes the amount (ADR-0053: the amount is the
  #   Betrag, since each side books its own Gesamtpreis).
  # - Each receiving row pairs with one sending row; what is left over books.
  test "both sides of one transfer book once, from the sending row" do
    out = "2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;;;1.000,00;A;B;;"
    in_ = "2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;B;A;;"
    shares_out = "2024-11-15 21:00:00;Umbuchung (Ausgang);Fund;3;20,00;60,00;;;60,00;A;B;;"
    shares_in = "2024-11-15 21:00:00;Umbuchung (Eingang);Fund;3;20,00;60,00;;;60,00;B;A;;"
    converted = "2024-11-15 21:00:00;Umbuchung (Wertpapier);Fund;3;20,00;60,00;;;60,00;A;B;;"

    # {the file, the rows it books, each receiving row left out with its sender}
    wrong =
      for {name, lines, booked, paired} <- [
            {"the receiving side first", [in_, out], [3], [{2, 3}]},
            {"a depot's transfer", [shares_out, shares_in], [2], [{3, 2}]},
            {"the converter's label", [converted, shares_in], [2], [{3, 2}]},
            {"another amount, day or direction",
             [
               out,
               "2024-08-12 10:00:00;Umbuchung (Eingang);;;;250,00;;;250,00;B;A;;",
               "2024-08-13 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;B;A;;",
               "2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;;;1.000,00;A;B;;"
             ], [2, 3, 4, 5], []},
            {"two sent, three received", [out, out, in_, in_, in_], [2, 3, 6], [{4, 2}, {5, 3}]},
            {"the amount in two notations",
             [out, "2024-08-12 10:00:00;Umbuchung (Eingang);;;;1000;;;1000;B;A;;"], [2],
             [{3, 2}]},
            {"fees and taxes",
             [
               "2024-08-12 10:00:00;Umbuchung (Ausgang);;;;1.000,00;2,00;0,50;1.002,50;A;B;;",
               "2024-08-12 10:00:00;Umbuchung (Eingang);;;;1.000,00;2,00;0,50;997,50;B;A;;"
             ], [2], [{3, 2}]}
          ],
          %Preview{entries: entries, errors: errors} = preview!(csv(lines)),
          named =
            for(
              {row, from} <- paired,
              do: %{
                row: row,
                message:
                  "receiving side of the transfer in row #{from} — booked once, from that row"
              }
            ),
          {Enum.map(entries, & &1.source_row), errors} != {booked, named} do
        "#{name}: #{inspect({Enum.map(entries, & &1.source_row), errors})}"
      end

    assert wrong == [], Enum.join(wrong, "\n")
  end

  # User story (#1044):
  # As an operator importing a Portfolio Performance CSV,
  # I want every row that names no account the ledger could book it on named
  # in the preview by the file's own column and left out,
  # so that no single row fails the whole file after I confirm.
  #
  # Acceptance criteria (board ux-design-2026-10-04/09-import-correction):
  # - A transfer needs both, whichever side it is and whether it moves cash or
  #   shares; a Kauf and a Verkauf need the Gegenkonto, their cash account.
  # - Every kind needs its Konto. A cell of spaces is blank.
  test "a row without the account it books on is its error" do
    refused!(
      for {rest, english, german} <- [
            {"Umbuchung (Ausgang);;;;100,00;;;100,00;A;;;", "transfer without a counter account",
             "Umbuchung ohne Gegenkonto"},
            {"Umbuchung (Eingang);;;;100,00;;;100,00;B;;;", "transfer without a counter account",
             "Umbuchung ohne Gegenkonto"},
            {"Umbuchung (Ausgang);Fund;3;20,00;60,00;;;60,00;A;;;",
             "transfer without a counter account", "Umbuchung ohne Gegenkonto"},
            {"Umbuchung (Eingang);Fund;3;20,00;60,00;;;60,00;B;  ;;",
             "transfer without a counter account", "Umbuchung ohne Gegenkonto"},
            {"Umbuchung (Wertpapier);Fund;3;;60,00;;;60,00;A;;;",
             "transfer without a counter account", "Umbuchung ohne Gegenkonto"},
            {"Umbuchung (Ausgang);;;;100,00;;;100,00;;B;;", "transfer without an account",
             "Umbuchung ohne Konto"},
            {"Umbuchung (Eingang);;;;100,00;;;100,00;  ;A;;", "transfer without an account",
             "Umbuchung ohne Konto"},
            {"Umbuchung (Ausgang);Fund;3;20,00;60,00;;;60,00;;B;;", "transfer without an account",
             "Umbuchung ohne Konto"},
            {"Umbuchung (Wertpapier);Fund;3;;60,00;;;60,00;;B;;", "transfer without an account",
             "Umbuchung ohne Konto"},
            {"Kauf;Fund;10;150,00;1.500,00;;;1.500,00;A;;;", "buy without a counter account",
             "Kauf ohne Gegenkonto"},
            {"Verkauf;Fund;5;160,00;800,00;;;800,00;A; ;;", "sell without a counter account",
             "Verkauf ohne Gegenkonto"},
            {"Kauf;Fund;10;150,00;1.500,00;;;1.500,00;;A;;", "buy without an account",
             "Kauf ohne Konto"},
            {"Verkauf;Fund;5;160,00;800,00;;;800,00;  ;A;;", "sell without an account",
             "Verkauf ohne Konto"},
            {"Dividende;Fund;10;;12,50;;;12,50;;;;", "dividend without an account",
             "Dividende ohne Konto"},
            {"Zinsen;;;;2,00;;;2,00;;;;", "interest without an account", "Zinsen ohne Konto"},
            {"Einlage;;;;250,00;;;250,00;;;;", "deposit without an account",
             "Einlage ohne Konto"},
            {"Entnahme;;;;25,00;;;25,00;  ;;;", "removal without an account",
             "Entnahme ohne Konto"},
            {"Gebühren;;;;5,00;;;5,00;;;;", "fee without an account", "Gebühren ohne Konto"},
            {"Steuern;;;;3,00;;;3,00;;;;", "tax without an account", "Steuern ohne Konto"},
            {"Steuerrückerstattung;;;;1,50;;;1,50;;;;", "tax refund without an account",
             "Steuererstattung ohne Konto"},
            {"Einlieferung;Fund;2;20,00;40,00;;;40,00;;;;", "inbound delivery without an account",
             "Einlieferung ohne Konto"},
            {"Auslieferung;Fund;2;20,00;40,00;;;40,00;;;;",
             "outbound delivery without an account", "Auslieferung ohne Konto"}
          ] do
        {"2024-08-02 00:00:00;#{rest}", "#{english} — row not imported",
         "#{german} — Zeile nicht übernommen"}
      end
    )
  end

  # User story (a row's Wertpapier):
  # As an operator importing a CSV a converter wrote, or I edited by hand,
  # I want a row of a kind that books on a security, but names none, named in
  # the preview in the words a JSON v1 row reads, and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - It is named after a blank Konto and before a blank Stück.
  # - A PP label for a transfer without a security is a cash transfer, so only
  #   the converter's own label asks for one.
  test "a row of a kind that books on a security, but names none, is its error" do
    refused!(
      for {rest, english, german} <- [
            {"Dividende;;10;;12,50;;;12,50;A;;;", "dividend without a security",
             "Dividende ohne Wertpapier"},
            {"Kauf;  ;5;12,00;60,00;;;60,00;A;B;;", "purchase without a security",
             "Kauf ohne Wertpapier"},
            {"Verkauf;;5;12,00;60,00;;;60,00;A;B;;", "sale without a security",
             "Verkauf ohne Wertpapier"},
            {"Einlieferung;;5;12,00;;;;;A;;;", "inbound delivery without a security",
             "Einlieferung ohne Wertpapier"},
            {"Auslieferung;;5;12,00;;;;;A;;;", "outbound delivery without a security",
             "Auslieferung ohne Wertpapier"},
            {"Umbuchung (Wertpapier);;5;;;;;;A;B;;", "security transfer without a security",
             "Wertpapierumbuchung ohne Wertpapier"},
            {"Kauf;;;12,00;60,00;;;60,00;;B;;", "buy without an account", "Kauf ohne Konto"},
            {"Kauf;;;;60,00;;;60,00;A;B;;", "purchase without a security", "Kauf ohne Wertpapier"}
          ] do
        {"2024-08-02 00:00:00;#{rest}", "#{english} — row not imported",
         "#{german} — Zeile nicht übernommen"}
      end
    )
  end

  # User story (a row's Stück):
  # As an operator importing a CSV a converter wrote, or I edited by hand,
  # I want a row that moves shares without a positive Stück named in the
  # preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - Blank, 0, below 0, and what the twelve decimals the ledger keeps round
  #   to 0, are each no Stück.
  test "a row that moves shares without a Stück above 0 is its error" do
    refused!(
      for {type, english, german} <- [
            {"Kauf", "buy", "Kauf"},
            {"Verkauf", "sell", "Verkauf"},
            {"Einlieferung", "inbound delivery", "Einlieferung"},
            {"Auslieferung", "outbound delivery", "Auslieferung"},
            {"Umbuchung (Ausgang)", "transfer", "Umbuchung"},
            {"Umbuchung (Eingang)", "transfer", "Umbuchung"},
            {"Umbuchung (Wertpapier)", "transfer", "Umbuchung"}
          ],
          stueck <- ["", "0", "-5", "0,0000000000004"] do
        {"2024-08-02 00:00:00;#{type};Fund;#{stueck};12,00;60,00;;;60,00;A;B;;",
         "#{english} without a quantity above 0 — row not imported",
         "#{german} ohne Stückzahl über 0 — Zeile nicht übernommen"}
      end
    )
  end

  # User story (a row's Kurs):
  # As an operator importing a CSV a converter wrote, or I edited by hand,
  # I want a trade without a Kurs the ledger could book, and a delivery with
  # one below 0, named in the preview and left out,
  # so that one incomplete row never fails the whole file after I confirm.
  #
  # Acceptance criteria:
  # - It is named before a Gesamtpreis that contradicts its Betrag (ADR-0053,
  #   the note of 2026-12-22).
  # - A Kurs of 0 (a free allotment, a worthless write-off), a share movement
  #   without one, and a Dividende without Stück book.
  test "a trade without a Kurs, or a Kurs below 0, is the row's error" do
    refused!(
      for {rest, english, german} <- [
            {"Kauf;Fund;5;;60,00;;;60,00;A;B;;", "buy without a Kurs of at least 0",
             "Kauf ohne Kurs von mindestens 0"},
            {"Kauf;Fund;5;-12,00;60,00;;;60,00;A;B;;", "buy without a Kurs of at least 0",
             "Kauf ohne Kurs von mindestens 0"},
            {"Kauf;Fund;5;;60,00;;;61,00;A;B;;", "buy without a Kurs of at least 0",
             "Kauf ohne Kurs von mindestens 0"},
            {"Verkauf;Fund;5;;60,00;;;60,00;A;B;;", "sell without a Kurs of at least 0",
             "Verkauf ohne Kurs von mindestens 0"},
            {"Verkauf;Fund;5;-12,00;60,00;;;60,00;A;B;;", "sell without a Kurs of at least 0",
             "Verkauf ohne Kurs von mindestens 0"},
            {"Einlieferung;Fund;5;-12,00;;;;;A;;;", "inbound delivery with a Kurs below 0",
             "Einlieferung mit einem Kurs unter 0"},
            {"Auslieferung;Fund;5;-12,00;;;;;A;;;", "outbound delivery with a Kurs below 0",
             "Auslieferung mit einem Kurs unter 0"}
          ] do
        {"2024-08-02 00:00:00;#{rest}", "#{english} — row not imported",
         "#{german} — Zeile nicht übernommen"}
      end
    )

    books!([
      {"2024-08-02 00:00:00;Kauf;Fund;5;0,00;3,00;;;3,00;A;B;;", price: "0.00"},
      {"2024-08-03 00:00:00;Verkauf;Fund;5;0,00;3,00;;;3,00;A;B;;", price: "0.00"},
      {"2024-08-04 00:00:00;Einlieferung;Fund;5;;;;;;A;;;", price: nil},
      {"2024-08-05 00:00:00;Auslieferung;Fund;5;;;;;;A;;;", price: nil},
      {"2024-08-06 00:00:00;Umbuchung (Wertpapier);Fund;5;;;;;;A;B;;", price: nil, quantity: "5"},
      {"2024-08-07 00:00:00;Dividende;Fund;;;12,50;;;12,50;A;;;", quantity: nil}
    ])
  end

  # User story (#1370; risk-tier: idempotency):
  # As the operator dropping a Portfolio Performance CSV export,
  # I want a Datum the parser cannot read, or that no ledger date can be,
  # named with the form it reads,
  # so that two same-day rows whose times were both dropped never fold into
  # one booking, and a typo in a year never reaches a chart.
  #
  # Acceptance criteria:
  # - A Datum of nothing or of spaces, and a row too short to reach it, has no
  #   date.
  # - A date before 1900 or past the ledger's last is implausible.
  # - A time the parser cannot read is refused; a blank one and midnight are
  #   no time. The date is judged first.
  test "a Datum that cannot be read, or cannot be, is the row's error" do
    latest = Date.to_iso8601(BoundedDate.latest())
    row = &"#{&1};Entnahme;;;;25,00;;;25,00;Test-Cash;;;"

    no_date = {"no date — row not imported", "kein Datum — Zeile nicht übernommen"}

    refused!(
      for {datum, {english, german}} <- [
            {"", no_date},
            {"   ", no_date},
            {"31.12.2024",
             {"unreadable date “31.12.2024”: use YYYY-MM-DD — row not imported",
              "Datum „31.12.2024“ nicht lesbar: JJJJ-MM-TT angeben — Zeile nicht übernommen"}},
            {"0219-03-07 00:00:00",
             {"implausible date 0219-03-07 (before 1900) — fix the booking in the source and re-import",
              "Unplausibles Datum 0219-03-07 (vor 1900) — die Buchung in der Quelle korrigieren " <>
                "und erneut importieren"}},
            {"3019-03-07 00:00:00",
             {"implausible date 3019-03-07 (after #{latest}) — fix the booking in the source and " <>
                "re-import",
              "Unplausibles Datum 3019-03-07 (nach #{latest}) — die Buchung in der Quelle " <>
                "korrigieren und erneut importieren"}},
            {"2025-03-03 9:15 AM",
             {"unreadable time “9:15 AM”: use HH:MM:SS — row not imported",
              "Uhrzeit „9:15 AM“ nicht lesbar: HH:MM:SS angeben — Zeile nicht übernommen"}},
            {"2025-03-03 09:45",
             {"unreadable time “09:45”: use HH:MM:SS — row not imported",
              "Uhrzeit „09:45“ nicht lesbar: HH:MM:SS angeben — Zeile nicht übernommen"}},
            {"1899-12-31 9:15 AM",
             {"implausible date 1899-12-31 (before 1900) — fix the booking in the source and re-import",
              "Unplausibles Datum 1899-12-31 (vor 1900) — die Buchung in der Quelle korrigieren " <>
                "und erneut importieren"}}
          ],
          do: {row.(datum), english, german}
    )

    books!([
      {row.("2025-03-03 10:30:00"), date: ~D[2025-03-03], time: ~T[10:30:00]},
      {row.("2025-03-03 00:00:00"), time: nil},
      {row.("2025-03-04"), date: ~D[2025-03-04], time: nil},
      {row.("2025-03-05 "), date: ~D[2025-03-05], time: nil},
      {row.("2025-03-06   "), date: ~D[2025-03-06], time: nil}
    ])

    short = """
    Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle;Datum
    Einlage;;;;25,00;;;25,00;Test-Cash
    """

    assert {:ok, %Preview{entries: [], errors: errors}} = CsvParser.parse(short)
    assert errors == [%{row: 2, message: elem(no_date, 0)}]
  end

  # User story (E25 S4, S6 and S7; G02, G20, G24):
  # As an operator importing a file whose text the ledger cannot store, or
  # carries characters I cannot see,
  # I want the preview to name the row, the field and the characters,
  # so that I fix the source instead of meeting a failed apply, and nothing
  # hidden reaches the ledger an agent reads.
  #
  # Acceptance criteria:
  # - A name is one line of at most 255 characters, a note at most the
  #   free-text cap.
  # - A security's name loses its default-ignorable characters as the catalog
  #   drops them, so neither a zero-width space nor variation selectors there
  #   are an error.
  test "a text the ledger cannot store, or no one can see, is the row's error" do
    max = Text.free_text_max()
    deposit = fn account, note -> "2026-03-07;Einlage;;;;250,00;;;250,00;#{account};;#{note};" end

    refused!([
      {deposit.("Giro\u0007konto", ""), "account contains a control character",
       "Konto enthält ein Steuerzeichen"},
      {deposit.(String.duplicate("a", 256), ""), "account is longer than 255 characters",
       "Konto ist länger als 255 Zeichen"},
      {deposit.("Girokonto", "broken\u0000note"), "note contains a control character",
       "Notiz enthält ein Steuerzeichen"},
      {deposit.("Girokonto", "hidden\u200Bnote"), "note contains invisible characters (U+200B)",
       "Notiz enthält unsichtbare Zeichen (U+200B)"},
      {deposit.("Giro\u202Ekonto", ""), "account contains invisible characters (U+202E)",
       "Konto enthält unsichtbare Zeichen (U+202E)"},
      {deposit.("Girokonto", String.duplicate("n", max + 1)),
       "note is longer than #{max} characters", "Notiz ist länger als #{max} Zeichen"}
    ])

    books!([
      {deposit.("Girokonto", String.duplicate("n", max)), note: String.duplicate("n", max)},
      {"2026-03-09;Kauf;Nordic\u200B Timber;1;10,00;10,00;;;10,00;Depot;Girokonto;;",
       kind: "buy"},
      {"2026-03-10;Kauf;Helios\uFE00\uFE01 Solar;1;10,00;10,00;;;10,00;Depot;Girokonto;;",
       kind: "buy"}
    ])
  end

  # User story (#1491; #768, issue D-3 of the security triage of 2026-11-11):
  # As an operator dropping a CSV whose numbers are not in German notation,
  # or are none,
  # I want each such row refused with the cell it could not read,
  # so that "1,234.56" is never booked as 1.23456, "1.5" never as 15 and
  # "0.125" never as 125.
  #
  # Acceptance criteria:
  # - Every column a number is booked from is held to it, the Gesamtpreis too,
  #   never its Betrag instead; the cell is one of the row's figures, which a
  #   view that hides amounts hides.
  # - A cell valid in both notations reads as German; a padded one is trimmed.
  test "a number cell that is not German notation is the row's error, in every column" do
    rows =
      for {cell, line} <- [
            {"1,234.56", "Einlage;;;;1,234.56;;;;Cash;;;"},
            {"1.5", "Kauf;Synthetic AG;1.5;80,00;120,00;;;;Depot;Cash;;"},
            {"0.125", "Kauf;Synthetic AG;0.125;80,00;10,00;;;;Depot;Cash;;"},
            {"12.34", "Kauf;Synthetic AG;100;12.34;1.234,00;;;;Depot;Cash;;"},
            {"2.50", "Kauf;Synthetic AG;10;150,00;1.502,50;2.50;;;Depot;Cash;;"},
            {"2.41", "Dividende;Synthetic AG;10;;11,54;;2.41;;Cash;;;"},
            {"8.50", "Gebühren;;;;8,50;;;8.50;Cash;;;"},
            {"NaN", "Kauf;Synthetic AG;NaN;150,00;1.500,00;2,50;;1.502,50;Depot;Cash;;"},
            {"-Infinity", "Kauf;Synthetic AG;10;-Infinity;1.500,00;2,50;;1.502,50;Depot;Cash;;"},
            {"Infinity", "Kauf;Synthetic AG;10;150,00;1.500,00;Infinity;;1.502,50;Depot;Cash;;"},
            {"NaN", "Kauf;Synthetic AG;10;150,00;1.500,00;2,50;NaN;1.502,50;Depot;Cash;;"},
            {"NaN", "Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;NaN;Depot;Cash;;"}
          ],
          do: {cell, "2024-01-15 10:00:00;#{line}"}

    refused!(
      for {cell, line} <- rows do
        {line, "number #{cell} cannot be read or is out of range",
         "Zahl #{cell} ist nicht lesbar oder außerhalb des Bereichs"}
      end
    )

    assert preview!(csv(Enum.map(rows, &elem(&1, 1)))).figures ==
             for({{cell, _line}, row} <- Enum.with_index(rows, 2), into: %{}, do: {row, [cell]})

    books!([
      {"2024-03-01 00:00:00;Einlage;;;; 2.500,00 ;;;;Cash;;;", gross_amount: "2500.00"},
      {"2024-03-02 00:00:00;Einlage;;;;1.500;;;;Cash;;;", gross_amount: "1500"}
    ])
  end

  # User story (#1491):
  # As an operator whose Portfolio Performance export imported before,
  # I want every number Portfolio Performance writes read exactly as before,
  # so that the refusal takes away only the guesses.
  #
  # Acceptance criteria:
  # - Every number cell of every PP CSV the repository ships, the fixtures and
  #   the demo file, reads as it did before the notation was checked: every
  #   dot deleted, every comma the decimal sign.
  test "every number cell of the exports the repository ships reads as before" do
    files =
      Path.wildcard(Path.join(@fixtures, "*.csv")) ++
        [Path.expand("../../../../priv/demo/pp_csv_gesamtpreis_demo.csv", __DIR__)]

    cells =
      for file <- files,
          [header | lines] = file |> File.read!() |> String.split("\n"),
          {line, index} <- Enum.with_index(lines, 2),
          row = Map.new(Enum.zip(String.split(header, ";"), String.split(line, ";"))),
          column <- ~w(Stück Kurs Betrag Gebühren Steuern Gesamtpreis),
          cell = Map.get(row, column, ""),
          String.trim(cell) != "",
          do: {"#{Path.basename(file)} row #{index} #{column}", cell}

    assert length(cells) == 159

    for {place, cell} <- cells do
      before =
        cell
        |> String.trim()
        |> String.replace(".", "")
        |> String.replace(",", ".")
        |> Decimal.new()

      assert {place, cell, Decimals.parse_de(cell)} == {place, cell, {:ok, before}}
    end
  end

  # User story (#1128; board ux-design-2026-10-07/01-import-preview ⑤):
  # As the operator who opens the file to find the row the preview names,
  # I want "Row N" to be the row a spreadsheet shows for that line, the header
  # being row 1,
  # so that I land on the row meant and not on the one above it.
  #
  # Acceptance criteria:
  # - A row error, the receiving side's warning and the entry a row books carry
  #   that number; a refund split off row 4 is "4.tax_refund.1", and its note
  #   names row 4.
  test "a row carries the number a spreadsheet shows for it" do
    rows = [
      "2024-01-02 00:00:00;Einlage;;;;1.000,00;;;1.000,00;Cash-A;;;",
      "2024-03-15 00:00:00;Umbuchung (Ausgang);;;;100,00;;;100,00;Cash-A;Cash-B;;",
      "2024-03-16 00:00:00;Dividende;Synthetic AG;10;;20,00;;-1,00;;Cash-A;;;",
      "2024-03-15 00:00:00;Umbuchung (Eingang);;;;100,00;;;100,00;Cash-B;Cash-A;;",
      "2024-04-01 00:00:00;Zinsen;;;;2,00;;;2,00;Cash-A;;;",
      "2024-08-12 10:00:00;Umbuchung (Ausgang);;;;50,00;;;50,00;Cash-A;;;"
    ]

    preview = preview!(csv(rows))

    assert preview.errors == [
             %{
               row: 5,
               message: "receiving side of the transfer in row 3 — booked once, from that row"
             },
             %{row: 7, message: "transfer without a counter account — row not imported"}
           ]

    assert Enum.map(preview.entries, & &1.source_row) == [2, 3, 4, 6]

    assert [refund] = Enum.at(preview.entries, 2).companion_entries
    assert refund.source_row == "4.tax_refund.1"
    assert refund.note == "Auto-split tax refund from row 4"
  end

  # User story:
  # As an operator who dropped a file that is no Portfolio Performance export,
  # or one with a booking type this version does not know,
  # I want the columns it lacks, or the type, named,
  # so that I know what to export instead.
  test "a file without the export's columns is refused, and a Typ it does not know is a row's error" do
    required = ~w(Datum Typ Wertpapier Stück Kurs Betrag Gebühren Steuern Konto)

    assert CsvParser.parse("") == {:error, :empty_csv}
    assert CsvParser.parse("   \n  \n") == {:error, {:missing_columns, required}}

    assert CsvParser.parse("Datum;Typ\n2024-01-01;Kauf\n") ==
             {:error, {:missing_columns, required -- ~w(Datum Typ)}}

    refused!([
      {"2024-01-01 00:00:00;Mystery;;;;1,00;;;1,00;Test-Cash;;;",
       ~s(unknown PP CSV type "Mystery"), ~s(Unbekannter PP-CSV-Typ "Mystery")}
    ])
  end

  # --- helpers ---------------------------------------------------------------

  defp refused!(lines), do: refused!(lines, @deposit, &csv/1)
  defp books!(lines), do: books!(lines, &csv/1)

  # Where an entry books: {kind, depot, account, counter depot, counter account}.
  defp places(entry) do
    {entry.kind, entry.pp_portfolio_name, entry.pp_account_name, entry.pp_counter_portfolio_name,
     entry.pp_counter_account_name}
  end

  defp security(%Entry{security: nil}), do: nil
  defp security(%Entry{security: security}), do: security.name
end
