defmodule Portfolixir.Imports.ParserRobustnessTest do
  # Hostile, broken and oversized import files (#768). The parsers run inside
  # the operator's LiveView process, so a crafted export must come back as an
  # error, never as an exception. Every file below is synthetic.
  use ExUnit.Case, async: true

  import Portfolixir.PPExport

  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview

  @csv_ok "2024-01-15 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;"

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

  # User story (E25 S5, F34):
  # As an operator dropping a file that is no export, is broken, or was saved
  # in another encoding,
  # I want the file refused for its reason before anything is parked,
  # so that the import page stays usable and says how to fix the file.
  #
  # Acceptance criteria:
  # - A body with bytes that are not UTF-8, in any cell of a CSV or anywhere
  #   in a JSON export, is refused as such.
  # - A UTF-8 body parses with a byte-order mark as without one: the mark is
  #   no part of the first column's name.
  test "a broken file is refused for its reason, and a byte-order mark is no part of a file" do
    latin1 = fn start, rest -> csv([@csv_ok, start <> <<0xFC>> <> rest]) end

    wrong =
      for {name, file, body, expected} <- [
            {"a JSON list", "a.json", "[1, 2, 3]", :malformed_payload},
            {"a JSON string", "a.json", ~s("hello"), :malformed_payload},
            {"a map of transactions", "a.json", ~s({"version": 1, "transactions": {"a": 1}}),
             :malformed_payload},
            {"transactions as a text", "a.json", ~s({"version": 1, "transactions": "x"}),
             :malformed_payload},
            {"5,000 nested lists", "a.json",
             String.duplicate("[", 5000) <> String.duplicate("]", 5000), :malformed_payload},
            {"bytes that are no text", "a.json", <<0, 255, 254, 1, 2, 3>>, :invalid_encoding},
            {"a JSON note in Latin-1", "a.json",
             ~s({"version":1,"transactions":[{"type":"DEPOSIT","note":"M) <> <<0xFC>> <> ~s("}]}),
             :invalid_encoding},
            {"a CSV Typ in Latin-1", "a.csv",
             latin1.("2024-01-16;Geb", "hren;;;;8,50;;;8,50;Test-Cash;;;"), :invalid_encoding},
            {"a CSV Wertpapier in Latin-1", "a.csv",
             latin1.("2024-01-16;Kauf;M", "nchen AG;1;1,00;1,00;;;1,00;Test-Depot;Test-Cash;;"),
             :invalid_encoding},
            {"a CSV Quelle in Latin-1", "a.csv",
             latin1.("2024-01-16;Einlage;;;;8,50;;;8,50;Test-Cash;;;M", "nchen"),
             :invalid_encoding},
            {"transactions that are no maps", "a.json",
             ~s({"version":1,"transactions":[1,"x",null]}),
             {0, List.duplicate("missing transaction type", 3)}},
            {"a CSV with a byte-order mark", "a.csv", "\uFEFF" <> csv([@csv_ok]), {1, []}}
          ],
          answer =
            (case PortfolioPerformance.parse(body, filename: file) do
               {:ok, preview} -> {length(preview.entries), Enum.map(preview.errors, & &1.message)}
               {:error, reason} -> reason
             end),
          answer != expected do
        "#{name}: #{inspect(answer)} instead of #{inspect(expected)}"
      end

    assert wrong == [], Enum.join(wrong, "\n")
  end

  # User story (#768):
  # As an operator importing an export I did not write myself,
  # I want a field of the wrong type reported as its row's error,
  # so that nothing I upload can take the import screen down.
  #
  # Acceptance criteria:
  # - A number for a date, a text for a security, a bare value for a unit and
  #   a number that is none (NaN, Infinity) are each the row's error; the
  #   sound row beside it previews. A CSV's cells are in csv_parser_test.exs.
  # - A `units` that is no list, a unit without an amount and a `note` that
  #   is no text are left out of the row, which previews without them.
  test "a JSON field of the wrong type is its row's error, never an exception" do
    unit = &%{"units" => [%{"type" => "TAX", "amount" => &1}]}

    empty =
      for {type, amount} <- [{"FEE", nil}, {"TAX", nil}, {"FEE", "2.50"}],
          do: %{"type" => type, "amount" => amount}

    unread = &"number #{&1} cannot be read or is out of range"

    refused!([
      {%{"date" => 123}, "invalid date 123"},
      {%{"time" => 123}, "unreadable time “123”: use HH:MM or HH:MM:SS — row not imported"},
      {%{"security" => "abc"}, "purchase without a security — row not imported"},
      {%{"portfolio" => 42}, "buy without a depot — row not imported"},
      {%{"units" => [1]}, "invalid unit 1"},
      {unit.("abc"), unread.("abc")},
      {unit.([1]), unread.("[1]")},
      {unit.("NaN"), unread.("NaN")},
      {%{"amount" => "NaN"}, unread.("NaN")},
      {%{"amount" => "Infinity"}, unread.("Infinity")},
      {%{"shares" => "-NaN"}, unread.("-NaN")}
    ])

    books!([
      {%{"units" => %{"type" => "TAX", "amount" => "1.00"}}, kind: "buy", taxes: "0"},
      {%{"units" => empty}, kind: "buy", fees: "2.50", taxes: "0", refund: nil},
      {%{"note" => %{"a" => 1}}, kind: "buy", note: nil}
    ])
  end

  # User story (E25 S5, F33 and G23, board 11):
  # As an operator importing an export with a security entry that names
  # nothing, or an ISIN that is none (a wrong check digit, a letter from
  # another script),
  # I want that row named and left out,
  # so that the rest of the file imports and a lookalike never becomes a new
  # security next to the real one.
  #
  # Acceptance criteria:
  # - A security with only a WKN or a ticker is a partial reference and stays.
  test "a security that names nothing, or a false ISIN, is its row's error; a partial one stays" do
    security = &%{"security" => Map.put(&1, "currency", "EUR")}
    no_isin = &"ISIN #{&1} is not a valid ISIN (shape or check digit) — row not imported"

    refused!([
      {security.(%{"name" => "  "}),
       "security without a name and without an ISIN — row not imported"},
      {security.(%{"isin" => "DE000ACME009"}), no_isin.(~s("DE000ACME009"))},
      {security.(%{"isin" => "D\u0415000ACME008"}), no_isin.(~s("D\u0415000ACME008"))},
      {security.(%{"isin" => "DE000ACME008\u200B"}), no_isin.(~S("DE000ACME008\u200B"))}
    ])

    books!([
      {security.(%{"isin" => "DE000ACME008"}), security: %{isin: "DE000ACME008", name: nil}},
      {security.(%{"wkn" => "WORLD1"}), security: %{wkn: "WORLD1", name: nil}},
      {security.(%{"ticker" => "SYN"}), security: %{ticker: "SYN", name: nil}}
    ])
  end

  # User story (E25 S5, F39):
  # As an operator importing an export with a value no ledger column holds,
  # I want that row named in the preview by the field it is in,
  # so that the apply never fails on it after I confirmed.
  #
  # Acceptance criteria:
  # - A quantity, price, amount, fee, tax or split-off refund past its
  #   column's integer digits (after rounding to the column's scale) counts, a
  #   derived price too.
  # - A number past the parser's own bound is named as the file wrote it.
  test "a value past its ledger column is its row's error" do
    past = &"#{&1} has more than #{&2} digits before the decimal point"
    unit = &%{"units" => [%{"type" => &1, "amount" => &2}]}

    refused!([
      {%{"amount" => "123456789012345678"}, past.("gross amount", 14)},
      {%{"amount" => "99999999999999.9999999"}, past.("gross amount", 14)},
      {%{"shares" => "1234567890123456789"}, past.("quantity", 18)},
      {%{"amount" => "99999999999999", "shares" => "0.0000001"}, past.("price", 14)},
      {unit.("FEE", "1e15"), past.("fees", 14)},
      # ADR-0053 A1: a purchase is debited its amount plus the refund split
      # off it, so its own booking passes the column first; a sale is credited
      # its amount less the refund, so the refund is what passes it.
      {unit.("TAX", "-1e15"), past.("gross amount", 14)},
      {Map.merge(%{"type" => "SALE", "amount" => "99999999999999"}, unit.("TAX", "-1e14")),
       past.("tax refund", 14)},
      {%{"amount" => "1e40"}, "number 1e40 cannot be read or is out of range"}
    ])

    # A CSV row books its Gesamtpreis, so the value sits there. It contradicts
    # the Betrag beside it too, and the bound is named first (ADR-0053 §2).
    row =
      "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;123.456.789.012.345.678,00;;;" <>
        "123.456.789.012.345.679,00;Test-Depot;Test-Cash;;"

    assert {:ok, %Preview{entries: [_sound], errors: errors}} =
             PortfolioPerformance.parse(csv([@csv_ok, row]))

    assert errors == [%{row: 3, message: past.("gross amount", 14)}]
  end

  # User story:
  # As an operator,
  # I want an export with more rows than the importer is sized for refused
  # before any entry is built, the tax refunds its rows split off counted,
  # so that one file cannot hold a multiple of its size in memory for hours.
  #
  # Acceptance criteria:
  # - A file at the cap previews; one past it is refused as
  #   {:error, {:too_many_rows, n}}, `n` the rows it has, in both formats.
  # - A file within the cap whose rows and split-off tax refunds together
  #   pass it is refused as {:error, {:too_many_entries, n}}, each refund of
  #   a row counted, up to the most units one booking carries.
  # - With the tax column named twice, the count reads the cell the row is
  #   built from, the last one, so a header cannot hide a refund (F38).
  # - Without the option the configured cap holds.
  test "a file past the row cap is refused, the refunds its rows split off counted" do
    csv_refund =
      "2024-01-16 10:01:00;Kauf;Synthetic AG;10;150,00;1.500,00;;-1,00;1.499,00;Test-Depot;Test-Cash;;"

    json_refunds = fn count ->
      Map.put(base_tx(), "units", List.duplicate(%{"type" => "TAX", "amount" => "-1.00"}, count))
    end

    most = 64

    two_tax_columns = fn rows ->
      Enum.join(
        [
          "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Konto;Steuern"
          | List.duplicate("2024-01-02 00:00:00;Zinsen;;;;10,00;0,00;0,00;Cash;-1,00", rows)
        ],
        "\n"
      )
    end

    wrong =
      for {name, body, expected} <- [
            {"CSV, four rows", csv(List.duplicate(@csv_ok, 4)), {:entries, 4}},
            {"CSV, five rows", csv(List.duplicate(@csv_ok, 5)), {:too_many_rows, 5}},
            {"CSV, nine rows", csv(List.duplicate(@csv_ok, 9)), {:too_many_rows, 9}},
            {"CSV, nine rows, no final line break", unbroken(csv(List.duplicate(@csv_ok, 9))),
             {:too_many_rows, 9}},
            {"JSON, four rows", json(List.duplicate(base_tx(), 4)), {:entries, 4}},
            {"JSON, five rows", json(List.duplicate(base_tx(), 5)), {:too_many_rows, 5}},
            {"CSV, two refunds", csv(List.duplicate(csv_refund, 2)), {:entries, 4}},
            {"CSV, three refunds", csv(List.duplicate(csv_refund, 3)), {:too_many_entries, 6}},
            {"JSON, two refunds", json(List.duplicate(json_refunds.(1), 2)), {:entries, 4}},
            {"JSON, three refunds", json(List.duplicate(json_refunds.(1), 3)),
             {:too_many_entries, 6}},
            {"JSON, a row of three refunds", json([json_refunds.(3)]), {:entries, 4}},
            {"JSON, a row of the most refunds", json([json_refunds.(most)]),
             {:too_many_entries, most + 1}},
            {"CSV, two tax columns, two refunds", two_tax_columns.(2), {:entries, 4}},
            {"CSV, two tax columns, three refunds", two_tax_columns.(3), {:too_many_entries, 6}}
          ],
          answer = capped_at_four(body),
          answer != expected do
        "#{name}: #{inspect(answer)} instead of #{inspect(expected)}"
      end

    assert wrong == [], Enum.join(wrong, "\n")

    # Rows no parser gets to: the cap refuses the file before it reads one.
    past = PortfolioPerformance.max_rows() + 1

    for body <- [csv(List.duplicate("", past)), json(List.duplicate(1, past))],
        do: assert(PortfolioPerformance.parse(body) == {:error, {:too_many_rows, past}})
  end

  # The entries a body becomes under a cap of four rows, or its refusal.
  defp capped_at_four(body) do
    case PortfolioPerformance.parse(body, max_rows: 4) do
      {:ok, %Preview{entries: entries, errors: []}} -> {:entries, length(Entry.flatten(entries))}
      {:error, reason} -> reason
    end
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

  # User story (security review 2026-10-12, H58):
  # As an operator importing an export whose bookings carry long texts,
  # I want the preview to hold the texts it keeps, never the whole file once
  # per text,
  # so that a background task, or a later visit of the page, can take it over
  # without a file of mine ending it.
  #
  # Acceptance criteria:
  # - What a copy of the preview refers to outside its process's heap is the
  #   length of the texts longer than 64 bytes, in both formats and wherever
  #   in the row they stand; a shorter one lies on the heap.
  test "a preview handed to another process brings its own texts, never the file" do
    rows = 20
    long = &String.duplicate(&1, 100)

    noted = fn bytes ->
      note = String.duplicate("n", bytes)
      csv(List.duplicate("2024-01-15;Einlage;;;;10,00;;;10,00;Test-Cash;;#{note};", rows))
    end

    buy =
      Enum.join(
        ["2024-01-15;Kauf", long.("S"), "1;10,00;10,00;;;10,00"] ++
          [long.("D"), long.("C"), long.("n"), ""],
        ";"
      )

    purchase =
      Map.merge(base_tx(), %{
        "security" => %{"name" => long.("S"), "currency" => "EUR"},
        "portfolio" => long.("D"),
        "account" => long.("C"),
        "note" => long.("n")
      })

    table = [
      {"CSV, notes of 64 bytes", noted.(64), 0},
      {"CSV, notes of 65 bytes", noted.(65), 65},
      {"CSV, four texts of 100 bytes", csv(List.duplicate(buy, rows)), 400},
      {"JSON, four texts of 100 bytes", json(List.duplicate(purchase, rows)), 400}
    ]

    held =
      for {name, body, _expected} <- table do
        assert {:ok, %Preview{errors: []} = preview} = PortfolioPerformance.parse(body)
        {name, length(preview.entries), off_heap_bytes(preview)}
      end

    assert held == for({name, _body, expected} <- table, do: {name, rows, rows * expected})
  end

  # The bytes a process that is handed `preview` refers to outside its heap.
  defp off_heap_bytes(preview) do
    parent = self()

    spawn_link(fn ->
      {:binary, held} = Process.info(self(), :binary)
      bytes = Enum.sum(for {_id, bytes, _refs} <- held, do: bytes)
      # Names the preview after the count, so that the process holds it until then.
      send(parent, {:off_heap, bytes, preview})
    end)

    assert_receive {:off_heap, bytes, ^preview}, 5_000
    bytes
  end

  # A file whose last line ends without a line break.
  defp unbroken(csv), do: String.trim_trailing(csv, "\n")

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
             PortfolioPerformance.parse(csv([over, @csv_ok]), filename: "edge.csv")

    assert {:error, :malformed_payload} =
             PortfolioPerformance.parse(unbroken(csv([@csv_ok, over])), filename: "edge.csv")

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(csv([at, @csv_ok]), filename: "edge.csv")

    assert {:ok, %Preview{}} =
             PortfolioPerformance.parse(unbroken(csv([@csv_ok, at])), filename: "edge.csv")

    quoted =
      "2024-01-15 10:01:00;Einlage;;;;100,00;;;;Test-Cash;;\"first line\nsecond \"\"quoted\"\" line\";"

    assert {:ok, %Preview{entries: [_, deposit], errors: []}} =
             PortfolioPerformance.parse(unbroken(csv([@csv_ok, quoted])), filename: "q.csv")

    assert deposit.note == "first line\nsecond \"quoted\" line"

    crlf = String.replace(csv([@csv_ok]), "\n", "\r\n") <> quoted <> "\r\n"

    assert {:ok, %Preview{entries: [_, _], errors: []}} =
             PortfolioPerformance.parse(crlf, filename: "crlf.csv")
  end

  # User story (security review 2026-10-12, H59):
  # As an operator dropping a CSV no export could be,
  # I want it refused before its rows are built,
  # so that one oversized file is a named error, never a stopped page.
  #
  # Acceptance criteria:
  # - Parsed on a heap of 4 MiB, a file with a line of a million characters is
  #   refused, whichever cell is that long, and so is a file of a million
  #   lines, by the row cap, naming how many it has.
  test "an oversized CSV is refused on a small heap" do
    deposit = fn amount, note ->
      csv(["2024-01-15;Einlage;;;;#{amount};;;;Test-Cash;;#{note};"])
    end

    refused_on_a_small_heap!([
      {"a note", deposit.("100,00", times("a", 1_000_000)), :malformed_payload},
      {"an amount", deposit.("1," <> times("1", 1_000_000), ""), :malformed_payload},
      {"empty lines", csv([]) <> times("\n", 1_000_000), {:too_many_rows, 1_000_000}}
    ])
  end

  # User story (security review 2026-10-12, H59):
  # As an operator dropping a JSON file no export could be,
  # I want it refused before it is decoded,
  # so that one oversized file is a named error, never a stopped page.
  #
  # Acceptance criteria:
  # - Parsed on a heap of 4 MiB, a transaction with 40,000 units and a body
  #   nested half a million levels deep are refused, and so is a file of
  #   300,000 empty transactions, by the row cap, naming how many it has.
  test "an oversized JSON is refused on a small heap" do
    body = &(~s({"version":1,"transactions":) <> &1 <> "}")
    unit = ~s({"type":"FEE","amount":1},)
    levels = 500_000

    refused_on_a_small_heap!([
      {"units", body.(~s([{"type":"DEPOSIT","units":[) <> times(unit, 39_999) <> "{}]}]"),
       :malformed_payload},
      {"levels", body.(times("[", levels) <> times("]", levels)), :malformed_payload},
      {"empty transactions", body.("[" <> times("{},", 299_999) <> "{}]"),
       {:too_many_rows, 300_000}}
    ])
  end

  defp times(text, count), do: String.duplicate(text, count)

  # Parses each row's body, under a cap of 1,000 rows, in a process that is
  # killed past 4 MiB, the texts it refers to outside its heap counted. A row
  # is `{name, body, reason}`.
  defp refused_on_a_small_heap!(rows) do
    cap = %{
      size: div(4 * 1_048_576, :erlang.system_info(:wordsize)),
      kill: true,
      error_logger: false,
      include_shared_binaries: true
    }

    answers =
      for {name, body, _reason} <- rows do
        {pid, ref} =
          spawn_monitor(fn ->
            Process.flag(:max_heap_size, cap)
            exit(PortfolioPerformance.parse(body, max_rows: 1_000))
          end)

        assert_receive {:DOWN, ^ref, :process, ^pid, answer}, 10_000
        {name, answer}
      end

    assert answers == for({name, _body, reason} <- rows, do: {name, {:error, reason}})
  end

  # User story (E25 S5, F38; security review 2026-10-12, H59):
  # As an operator,
  # I want a transaction held to the units one booking carries, and a list
  # far longer than that refused before the file is decoded,
  # so that one transaction cannot make the preview, or the decoder, build
  # what no export holds.
  #
  # Acceptance criteria:
  # - A row with exactly the 64 units one booking carries is read, each
  #   negative tax among them as a refund of its own. One with more is a row
  #   error, and the sound row next to it survives.
  # - A units list of 1,000 elements is still decoded, and is its row's
  #   error; one of 1,001 is a named file error.
  test "a transaction's units are bounded by the row, and before decoding by the file" do
    max = 64
    too_many = "more units (fees and taxes) than one booking carries"

    for {count, expected} <- [
          {max, {%{"buy" => 2, "tax_refund" => max}, []}},
          {max + 1, {%{"buy" => 1}, [%{row: 2, message: too_many}]}},
          {1_000, {%{"buy" => 1}, [%{row: 2, message: too_many}]}},
          {1_001, :malformed_payload}
        ] do
      units = List.duplicate(%{"type" => "TAX", "amount" => "-1.00"}, count)

      answer =
        case PortfolioPerformance.parse(json([base_tx(), Map.put(base_tx(), "units", units)])) do
          {:ok, preview} -> {booked_kinds(preview.entries), preview.errors}
          {:error, reason} -> reason
        end

      assert answer == expected, "#{count} units: #{inspect(answer)}"
    end
  end

  # How many bookings of each kind the entries become.
  defp booked_kinds(entries), do: entries |> Entry.flatten() |> Enum.frequencies_by(& &1.kind)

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

  # JSON rows, each named by what it changes in a sound purchase: errors read
  # beside that purchase, and entries.
  defp refused!(rows), do: refused!(in_a_purchase(rows), base_tx(), &json/1)
  defp books!(rows), do: books!(in_a_purchase(rows), &json/1)

  defp in_a_purchase(rows) do
    Enum.map(rows, fn {fields, expected} -> {Map.merge(base_tx(), fields), expected} end)
  end
end
