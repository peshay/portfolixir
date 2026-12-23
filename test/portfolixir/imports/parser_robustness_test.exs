defmodule Portfolixir.Imports.ParserRobustnessTest do
  # Issue #768: the parsers run inside the operator's LiveView process, so a
  # crafted export must come back as an error, never as an exception. Each
  # fixture below is a synthetic two-row export with one hostile field.
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview

  @csv_header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle"
  @csv_ok "2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;"

  defp csv(rows), do: Enum.join([@csv_header | rows], "\n")

  defp json(transactions) do
    Jason.encode!(%{"version" => 1, "transactions" => transactions})
  end

  defp base_tx do
    %{
      "type" => "PURCHASE",
      "account" => "Test-Cash",
      "portfolio" => "Test-Depot",
      "date" => "2024-04-01",
      "currency" => "EUR",
      "amount" => "500.00",
      "shares" => "5",
      "security" => %{"name" => "Synthetic AG", "currency" => "EUR"}
    }
  end

  # User story:
  # As an operator importing an export I did not write myself,
  # I want a malformed row reported as a row error and a malformed file as a file error,
  # so that nothing I upload can take the import screen down.
  #
  # Acceptance criteria:
  # - Non-finite decimals (NaN, Infinity) are row errors, not exceptions.
  # - Type confusion in a JSON row (a number for a date, a string for the
  #   security, a bare value for a unit) is a row error, not an exception.
  # - Every case still parses the sound row next to it.
  test "hostile CSV cells become row errors and the sound row survives" do
    for hostile <- [
          "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;NaN;1.502,50;Test-Depot;Test-Cash;;",
          "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;Infinity;;1.502,50;Test-Depot;Test-Cash;;",
          "2024-01-16 10:01:00;Kauf;Synthetic AG;NaN;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;",
          "2024-01-16 10:01:00;Kauf;Synthetic AG;10;-Infinity;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;",
          # ADR-0053: the Gesamtpreis is the cash a PP row books, so a value
          # it cannot read there is the row's error, never its Betrag instead.
          "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;NaN;Test-Depot;Test-Cash;;"
        ] do
      assert {:ok, %Preview{entries: [_sound], errors: [%{row: 3, message: message}]}} =
               PortfolioPerformance.parse(csv([@csv_ok, hostile]), filename: "hostile.csv"),
             hostile

      assert is_binary(message)
    end
  end

  test "hostile JSON fields become row errors and the sound row survives" do
    for {label, hostile} <- [
          {"numeric date", Map.put(base_tx(), "date", 123)},
          {"numeric time", Map.put(base_tx(), "time", 123)},
          {"string security", Map.put(base_tx(), "security", "abc")},
          {"bare unit", Map.put(base_tx(), "units", [1])},
          {"unit amount text",
           Map.put(base_tx(), "units", [%{"type" => "TAX", "amount" => "abc"}])},
          {"unit amount list",
           Map.put(base_tx(), "units", [%{"type" => "TAX", "amount" => [1]}])},
          {"unit NaN", Map.put(base_tx(), "units", [%{"type" => "TAX", "amount" => "NaN"}])},
          {"amount NaN", Map.put(base_tx(), "amount", "NaN")},
          {"amount Infinity", Map.put(base_tx(), "amount", "Infinity")},
          {"shares NaN", Map.put(base_tx(), "shares", "-NaN")},
          {"units not a list", Map.put(base_tx(), "units", %{"type" => "TAX"})},
          {"note not a string", Map.put(base_tx(), "note", %{"a" => 1})},
          {"portfolio not a string", Map.put(base_tx(), "portfolio", 42)}
        ] do
      assert {:ok, %Preview{entries: entries, errors: errors}} =
               PortfolioPerformance.parse(json([base_tx(), hostile]), filename: "hostile.json"),
             label

      assert length(entries) + length(errors) == 2, label
      assert entries != [], label
    end
  end

  test "a payload that is not an export is a file error, never an exception" do
    for {label, body} <- [
          {"json list", "[1, 2, 3]"},
          {"json string", ~s("hello")},
          {"transactions not a list", ~s({"version": 1, "transactions": {"a": 1}})},
          {"transaction not a map", ~s({"version": 1, "transactions": [1, "x", null]})},
          {"deeply nested", String.duplicate("[", 5000) <> String.duplicate("]", 5000)},
          {"binary garbage", <<0, 255, 254, 1, 2, 3>>}
        ] do
      case PortfolioPerformance.parse(body, filename: "garbage.json") do
        {:error, _reason} -> :ok
        {:ok, %Preview{entries: [], errors: errors}} when is_list(errors) -> :ok
        other -> flunk("#{label}: #{inspect(other)}")
      end
    end
  end

  # User story:
  # As an operator,
  # I want an export with more rows than the importer is sized for refused up front,
  # so that one file cannot hold a multiple of its size in memory for hours.
  #
  # Acceptance criteria:
  # - Both parsers refuse a file over the row cap with {:error, {:too_many_rows, n}}.
  test "refuses a file over the row cap" do
    cap = PortfolioPerformance.max_rows()

    rows = List.duplicate(@csv_ok, cap + 1)

    assert {:error, {:too_many_rows, n}} =
             PortfolioPerformance.parse(csv(rows), filename: "big.csv")

    assert n == cap + 1

    txs = List.duplicate(base_tx(), cap + 1)

    assert {:error, {:too_many_rows, _}} =
             PortfolioPerformance.parse(json(txs), filename: "big.json")
  end

  # User story (E25 S5, F34):
  # As an operator dropping an export that was saved in another encoding,
  # I want the file refused with a named file error before anything is parked,
  # so that the import page stays usable and says how to fix the file.
  #
  # Acceptance criteria:
  # - A body with bytes that are not UTF-8, in any cell of a CSV or anywhere
  #   in a JSON export, is refused as {:error, :invalid_encoding}.
  # - A UTF-8 body, with or without a byte-order mark, still parses.
  test "a body that is not UTF-8 is refused with a named file error" do
    for cell <- ["Wertpapier", "Quelle", "Typ"] do
      row =
        case cell do
          "Wertpapier" ->
            <<"2024-01-16 10:01:00;Kauf;Synthetic M", 0xFC,
              "nchen AG;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;">>

          "Quelle" ->
            <<"2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;M",
              0xFC, "nchen">>

          "Typ" ->
            <<"2024-01-16 10:01:00;K", 0xE4,
              "uf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;">>
        end

      assert {:error, :invalid_encoding} =
               PortfolioPerformance.parse(csv([@csv_ok, row]), filename: "latin1.csv"),
             cell
    end

    body =
      <<(~s({"version":1,"transactions":[{"type":"DEPOSIT","note":"M)), 0xFC, ~s(nchen"}]})>>

    assert {:error, :invalid_encoding} = PortfolioPerformance.parse(body, filename: "x.json")

    assert {:ok, %Preview{entries: [_]}} =
             PortfolioPerformance.parse("\uFEFF" <> csv([@csv_ok]), filename: "bom.csv")
  end

  # User story (E25 S5, F33, board 11):
  # As an operator importing an export with a security entry that names nothing,
  # I want that row listed as a parser warning and left out,
  # so that the rest of the file previews and imports.
  #
  # Acceptance criteria:
  # - A row whose security carries no name, ISIN, WKN or ticker is a row
  #   warning naming the reason, and is not an entry.
  # - A security with only a WKN or a ticker is a partial reference and stays.
  # - The sound rows next to it are entries.
  test "a security reference that names nothing is a row warning, a partial one stays" do
    blank = Map.put(base_tx(), "security", %{"currency" => "EUR", "name" => "  "})
    wkn_only = Map.put(base_tx(), "security", %{"wkn" => "WORLD1", "currency" => "EUR"})
    ticker_only = Map.put(base_tx(), "security", %{"ticker" => "SYN", "currency" => "EUR"})

    assert {:ok, %Preview{entries: entries, errors: [%{row: 2, message: message}]}} =
             PortfolioPerformance.parse(json([base_tx(), blank, wkn_only, ticker_only]),
               filename: "blank.json"
             )

    assert message == "security without a name and without an ISIN — row not imported"
    assert Enum.map(entries, & &1.source_row) == [1, 3, 4]
  end

  # User story (E25 S5, F35, board 11):
  # As an operator dropping an export,
  # I want a file naming more accounts, depots or securities than one preview
  # can show refused with a named file error,
  # so that the preview never grows past what the page can render.
  #
  # Acceptance criteria:
  # - A file past the distinct account-and-depot name cap, or past the
  #   distinct security cap, is refused as {:error, :too_many_names}, in both
  #   formats.
  # - A file exactly at each cap still parses.
  test "a file past the distinct-name cap is refused with a named file error" do
    %{accounts: accounts, securities: securities} = PortfolioPerformance.max_names()

    deposit = fn i -> "2024-01-15;Einlage;;;;100,00;;;100,00;Cash-#{i};;;" end

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(csv(Enum.map(1..accounts, deposit)), filename: "a.csv")

    assert {:error, :too_many_names} =
             PortfolioPerformance.parse(csv(Enum.map(1..(accounts + 1), deposit)),
               filename: "a.csv"
             )

    buy = fn i ->
      "2024-01-15 10:01:00;Kauf;Synthetic #{i} AG;1;1,00;1,00;;;1,00;Test-Depot;Test-Cash;;"
    end

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(csv(Enum.map(1..securities, buy)), filename: "s.csv")

    assert {:error, :too_many_names} =
             PortfolioPerformance.parse(csv(Enum.map(1..(securities + 1), buy)),
               filename: "s.csv"
             )

    depots =
      Enum.map(1..(accounts + 1), fn i ->
        base_tx() |> Map.put("portfolio", "Depot-#{i}") |> Map.put("account", "Test-Cash")
      end)

    assert {:error, :too_many_names} =
             PortfolioPerformance.parse(json(depots), filename: "d.json")
  end

  # User story (E25 S5, F38):
  # As an operator,
  # I want the row cap to count the entries a file expands into,
  # so that one transaction splitting into tax refunds cannot multiply what
  # the preview holds.
  #
  # Acceptance criteria:
  # - A file within the row cap whose rows and split-off tax refunds together
  #   pass it is refused as {:error, {:too_many_entries, n}}, in both formats,
  #   before any entry is built.
  # - A row with more units than one booking carries is a row error, and the
  #   sound row next to it survives. A row with exactly as many is read, and
  #   each refund among them counts toward the cap.
  test "the row cap counts the entries a file expands into" do
    cap = PortfolioPerformance.max_rows()
    rows = div(cap, 2) + 1

    refund_tx =
      Map.put(base_tx(), "units", [%{"type" => "TAX", "amount" => "-1.00"}])

    assert {:error, {:too_many_entries, n}} =
             PortfolioPerformance.parse(json(List.duplicate(refund_tx, rows)), filename: "r.json")

    assert n == rows * 2

    refund_row =
      "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;;-1,00;1.499,00;Test-Depot;Test-Cash;;"

    assert {:error, {:too_many_entries, ^n}} =
             PortfolioPerformance.parse(csv(List.duplicate(refund_row, rows)), filename: "r.csv")

    many_units =
      Map.put(
        base_tx(),
        "units",
        List.duplicate(
          %{"type" => "TAX", "amount" => "-1.00"},
          PortfolioPerformance.max_units() + 1
        )
      )

    assert {:ok, %Preview{entries: [_sound], errors: [%{row: 2, message: message}]}} =
             PortfolioPerformance.parse(json([base_tx(), many_units]), filename: "u.json")

    assert message =~ "units"
  end

  test "a booking's largest units list is read, and its refunds count toward the cap" do
    units = PortfolioPerformance.max_units()
    refund = %{"type" => "TAX", "amount" => "-1.00"}
    full = Map.put(base_tx(), "units", List.duplicate(refund, units))

    assert {:ok, %Preview{entries: [%{kind: "buy"} = purchase], errors: []}} =
             PortfolioPerformance.parse(json([full]), filename: "u.json")

    assert length(purchase.companion_entries) == units
    assert Enum.all?(purchase.companion_entries, &(&1.kind == "tax_refund"))

    # Each row expands into itself and its refunds: this many are just past
    # the cap, far within it as rows.
    rows = div(PortfolioPerformance.max_rows(), units + 1) + 1
    entries = rows * (units + 1)

    assert {:error, {:too_many_entries, ^entries}} =
             PortfolioPerformance.parse(json(List.duplicate(full, rows)), filename: "u.json")
  end

  # User story (E25 S5 review round, F38):
  # As the operator of an instance with a row cap,
  # I want the cap to count the refund cell the row is built from,
  # so that a header naming a column twice cannot hide split-off refunds.
  #
  # Acceptance criteria:
  # - With a repeated tax column, the pre-count reads the same cell as the
  #   row builder, and a file expanding past the cap is refused.
  test "the entry cap reads the tax cell the row is built from" do
    cap = PortfolioPerformance.max_rows()
    rows = div(cap, 2) + 1

    header = "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Konto;Steuern"
    row = "2024-01-02 00:00:00;Zinsen;;;;10,00;0,00;0,00;Cash;-1,00"
    body = Enum.join([header | List.duplicate(row, rows)], "\n")

    assert {:error, {:too_many_entries, n}} = PortfolioPerformance.parse(body, filename: "t.csv")
    assert n == rows * 2
  end

  # User story (E25 S5, F39):
  # As an operator importing an export with a value no ledger column holds,
  # I want that row named as a row error in the preview,
  # so that the apply never fails on it after I confirmed.
  #
  # Acceptance criteria:
  # - A quantity, price, amount, fee, tax or split-off refund past its
  #   column's integer digits (after rounding to the column's scale) is a
  #   named row error naming the field; a derived price counts too.
  # - A number past the parser's bound is a named row error, not an
  #   inspected term.
  # - The sound row next to each survives.
  test "values past their ledger column are named row errors" do
    for {label, hostile, field} <- [
          {"amount", Map.put(base_tx(), "amount", "123456789012345678"), "gross amount"},
          {"shares", Map.put(base_tx(), "shares", "1234567890123456789"), "quantity"},
          {"derived price",
           base_tx() |> Map.put("amount", "99999999999999") |> Map.put("shares", "0.0000001"),
           "price"},
          {"fee", Map.put(base_tx(), "units", [%{"type" => "FEE", "amount" => "1e15"}]), "fees"},
          # ADR-0053 A1: a purchase's own booking is debited its amount plus
          # the refund split off it, so a refund past the column takes the
          # purchase's gross amount past it too, and that is named first.
          {"refund on a purchase",
           Map.put(base_tx(), "units", [%{"type" => "TAX", "amount" => "-1e15"}]),
           "gross amount"},
          # A sale is credited its amount less the refund, which here stays
          # inside the column, so the refund is the value named.
          {"refund",
           base_tx()
           |> Map.merge(%{"type" => "SALE", "amount" => "99999999999999"})
           |> Map.put("units", [%{"type" => "TAX", "amount" => "-1e14"}]), "tax refund"},
          {"rounds past", Map.put(base_tx(), "amount", "99999999999999.9999999"), "gross amount"},
          {"parser bound", Map.put(base_tx(), "amount", "1e40"), "number"}
        ] do
      assert {:ok, %Preview{entries: [_sound], errors: [%{row: 2, message: message}]}} =
               PortfolioPerformance.parse(json([base_tx(), hostile]), filename: "b.json"),
             label

      assert message =~ field, "#{label}: #{message}"
      refute message =~ "{", "#{label}: #{message}"
    end

    # ADR-0053: the Gesamtpreis is the cash a PP row books, so the value no
    # column holds sits there. It also contradicts the Betrag beside it, and
    # the bound is named first (ADR-0053 §2 runs after the row's bounds).
    csv_row =
      "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;123.456.789.012.345.678,00;;;123.456.789.012.345.679,00;Test-Depot;Test-Cash;;"

    assert {:ok, %Preview{entries: [_], errors: [%{row: 3, message: message}]}} =
             PortfolioPerformance.parse(csv([@csv_ok, csv_row]), filename: "b.csv")

    assert message =~ "gross amount"
  end

  # User story (E25 S5, G23):
  # As an operator importing an export whose security carries an ISIN that
  # is not one (a wrong check digit, a letter from another script),
  # I want that row named as a parser warning and left out,
  # so that a lookalike never becomes a new security next to the real one.
  #
  # Acceptance criteria:
  # - A row whose ISIN fails the catalog's ISIN predicate is a row warning
  #   naming the ISIN rule, and is not an entry.
  # - A row with a valid ISIN next to it is an entry.
  test "a malformed ISIN is a row warning" do
    with_isin = fn isin ->
      Map.put(base_tx(), "security", %{
        "name" => "Synthetic AG",
        "isin" => isin,
        "currency" => "EUR"
      })
    end

    for isin <- ["DE000ACME009", "D\u0415000ACME008", "DE000ACME008\u200B"] do
      assert {:ok, %Preview{entries: [entry], errors: [%{row: 2, message: message}]}} =
               PortfolioPerformance.parse(json([with_isin.("DE000ACME008"), with_isin.(isin)]),
                 filename: "isin.json"
               ),
             isin

      assert entry.security.isin == "DE000ACME008"
      assert message =~ "is not a valid ISIN", isin
      assert message =~ "row not imported", isin
    end
  end

  test "a version-1 payload whose transactions are not a list is malformed, and a BOM is not a column" do
    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(~s({"version":1,"transactions":"x"}), filename: "x.json")

    assert {:ok, %Preview{entries: [_ | _]}} =
             PortfolioPerformance.parse("\uFEFF" <> csv([@csv_ok]), filename: "bom.csv")
  end

  # The longest line a booking row can be (the CSV parser's line bound).
  @max_line_bytes 262_144

  # A deposit row exactly `bytes` long, its note filling it out.
  defp deposit_line(bytes) do
    head = "2024-01-15 10:01:00;Einlage;;;;100,00;;;;Test-Cash;;"
    note = String.duplicate("a", bytes - byte_size(head) - 1)
    line = head <> note <> ";"
    ^bytes = byte_size(line)
    line
  end

  # User story (security review 2026-10-12, H59):
  # As an operator,
  # I want the CSV line bound to hold to the byte, whether the long line ends
  # in a line break or ends the file,
  # so that no line longer than any booking row is ever split into cells.
  #
  # Acceptance criteria:
  # - A line one byte over the bound is a named file error, followed by a
  #   line break and as the file's last line without one.
  # - A line exactly at the bound is read as a row, in both places.
  # - Multi-line quoted notes, CRLF line ends, a file without a trailing line
  #   break and doubled quotes keep parsing.
  test "the CSV line bound holds at its edge and on a last line without a line break" do
    over = deposit_line(@max_line_bytes + 1)
    at = deposit_line(@max_line_bytes)

    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(csv([over, @csv_ok]) <> "\n", filename: "edge.csv")

    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(csv([@csv_ok, over]), filename: "edge.csv")

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(csv([at, @csv_ok]) <> "\n", filename: "edge.csv")

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(csv([@csv_ok, at]), filename: "edge.csv")

    quoted =
      "2024-01-15 10:01:00;Einlage;;;;100,00;;;;Test-Cash;;\"first line\nsecond \"\"quoted\"\" line\";"

    assert {:ok, %Preview{entries: [_, deposit], errors: []}} =
             PortfolioPerformance.parse(csv([@csv_ok, quoted]), filename: "q.csv")

    assert deposit.note == "first line\nsecond \"quoted\" line"

    crlf = Enum.join([@csv_header, @csv_ok, quoted], "\r\n") <> "\r\n"

    assert {:ok, %Preview{entries: [_, _], errors: []}} =
             PortfolioPerformance.parse(crlf, filename: "crlf.csv")
  end

  # User story (security review 2026-10-12, H59):
  # As an operator,
  # I want a JSON array or object below the document's own keys bounded at a
  # thousand elements before the file is decoded,
  # so that one transaction cannot make the decoder build what no export
  # holds.
  #
  # Acceptance criteria:
  # - A transaction's units list of 1,001 elements is a named file error.
  # - One of 1,000 elements is decoded (and is its row's error, being past
  #   the units one booking carries).
  test "a nested JSON array is bounded at a thousand elements before decoding" do
    units = fn count -> List.duplicate(%{"type" => "FEE", "amount" => "1.00"}, count) end

    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(json([Map.put(base_tx(), "units", units.(1_001))]),
               filename: "u.json"
             )

    assert {:ok, %Preview{entries: [], errors: [%{row: 1, message: message}]}} =
             PortfolioPerformance.parse(json([Map.put(base_tx(), "units", units.(1_000))]),
               filename: "u.json"
             )

    assert message =~ "units"
  end

  # User story:
  # As an operator,
  # I want a JSON body nested deeper than any export refused before the file is
  # decoded,
  # so that no file makes the decoder build a tree no export holds.
  #
  # Acceptance criteria:
  # - A body 32 levels deep is decoded and previews, its row judged like any
  #   other. One level more is a named file error.
  # - A bracket inside a text is no level.
  test "a JSON body is read to 32 levels and refused past them before decoding" do
    # The document, its transactions and the transaction are three levels.
    body = fn levels ->
      note = String.duplicate("[", levels - 3) <> String.duplicate("]", levels - 3)

      [base_tx(), Map.put(base_tx(), "note", "NOTE")]
      |> json()
      |> String.replace(~s("NOTE"), note)
    end

    assert {:ok, %Preview{entries: [_ | _] = entries, errors: errors}} =
             PortfolioPerformance.parse(body.(32), filename: "deep.json")

    assert length(entries) + length(errors) == 2

    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(body.(33), filename: "deep.json")

    brackets = Map.put(base_tx(), "note", String.duplicate("[{", 100))

    assert {:ok, %Preview{entries: [%{note: "[{" <> _}], errors: []}} =
             PortfolioPerformance.parse(json([brackets]), filename: "brackets.json")
  end
end
