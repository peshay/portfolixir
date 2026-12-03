defmodule Portfolixir.Imports.CsvNumberNotationTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.Decimals
  alias Portfolixir.Imports.PortfolioPerformance.CsvParser
  alias Portfolixir.Imports.Preview

  @header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n"

  # The columns the CSV reader books a number from.
  @number_columns ~w(Stück Kurs Betrag Gebühren Steuern Gesamtpreis)

  # Every Portfolio Performance CSV the repository ships: the test fixtures
  # and the demo file. The launch test's bank export is not one (its own
  # format, which a converter turns into one).
  @pp_csv_files Path.wildcard(
                  Path.expand("../../support/fixtures/portfolio_performance/*.csv", __DIR__)
                ) ++ [Path.expand("../../../priv/demo/pp_csv_gesamtpreis_demo.csv", __DIR__)]

  # User story (Sprint 33 L2, #1491, finding N-03; D-3 of the security
  # triage of 2026-11-11):
  # As an operator dropping a CSV whose numbers are not in German notation,
  # I want each such row refused with the cell it could not read,
  # so that "1,234.56" is never booked as 1.23456, "1.5" never as 15 and
  # "12.34" never as 1234, without a word on the preview.
  #
  # Acceptance criteria:
  # - A row whose amount, quantity, price, fee, tax or Gesamtpreis cell is not
  #   German notation is the existing row error, "number <cell> cannot be read
  #   or is out of range", naming the cell as the file wrote it, and the cell
  #   is one of the row's figures; the other rows preview.
  # - The cell valid in both notations ("1.500") reads as German, 1500, as
  #   D-3 names it; the preview's amounts that answer it are Sprint 35's.
  # - A padded German cell is trimmed and read; an empty optional cell is
  #   still no value.
  describe "a CSV number cell that is not German notation" do
    test "the three cells of the verification run are row errors, and the rest previews" do
      body =
        @header <>
          "2024-01-02 00:00:00;Einlage;;;;1,234.56;;;;Cash;;;\n" <>
          "2024-01-15 10:00:00;Kauf;Synthetic AG;1.5;80,00;120,00;;;;Depot;Cash;;\n" <>
          "2024-02-15 10:00:00;Kauf;Synthetic AG;100;12.34;1.234,00;;;;Depot;Cash;;\n" <>
          "2024-03-01 00:00:00;Einlage;;;; 2.500,00 ;;;;Cash;;;\n" <>
          "2024-03-02 00:00:00;Einlage;;;;1.500;;;;Cash;;;\n"

      assert {:ok, %Preview{entries: [padded, both], errors: errors, figures: figures}} =
               CsvParser.parse(body)

      assert [
               %{row: 2, message: "number 1,234.56 cannot be read or is out of range"},
               %{row: 3, message: "number 1.5 cannot be read or is out of range"},
               %{row: 4, message: "number 12.34 cannot be read or is out of range"}
             ] = Enum.sort_by(errors, & &1.row)

      assert figures[2] == ["1,234.56"]
      assert figures[3] == ["1.5"]
      assert figures[4] == ["12.34"]

      assert padded.source_row == 5
      assert Decimal.equal?(padded.gross_amount, Decimal.new("2500.00"))
      assert both.source_row == 6
      assert Decimal.equal?(both.gross_amount, Decimal.new("1500"))
    end

    test "a fee, a tax and a Gesamtpreis in another notation are row errors too" do
      body =
        @header <>
          "2024-01-15 10:00:00;Kauf;Synthetic AG;10;150,00;1.502,50;2.50;;;Depot;Cash;;\n" <>
          "2024-02-15 00:00:00;Dividende;Synthetic AG;10;;11,54;;2.41;;Cash;;;\n" <>
          "2024-03-10 00:00:00;Gebühren;;;;8,50;;;8.50;Cash;;;\n"

      assert {:ok, %Preview{entries: [], errors: errors}} = CsvParser.parse(body)

      assert [
               %{row: 2, message: "number 2.50 cannot be read or is out of range"},
               %{row: 3, message: "number 2.41 cannot be read or is out of range"},
               %{row: 4, message: "number 8.50 cannot be read or is out of range"}
             ] = Enum.sort_by(errors, & &1.row)
    end
  end

  # User story (S33 closing act, #1491): As an operator whose CSV writes a
  # quantity of 0.125 the English way, I want that row refused, so that it is
  # never booked as 125 shares.
  # Acceptance criteria:
  # - A Stück cell "0.125" is the row error "number 0.125 cannot be read or
  #   is out of range", and nothing previews.
  describe "a CSV number cell with a leading zero group" do
    test "0.125 is a row error, not 125" do
      body =
        @header <>
          "2024-01-15 10:00:00;Kauf;Synthetic AG;0.125;80,00;10,00;;;;Depot;Cash;;\n"

      assert {:ok,
              %Preview{
                entries: [],
                errors: [%{row: 2, message: "number 0.125 cannot be read or is out of range"}]
              }} = CsvParser.parse(body)
    end
  end

  # User story (Sprint 33 L2, #1491; D-3: "Every CSV fixture in the
  # repository already fits the strict pattern"):
  # As an operator whose Portfolio Performance export imported before,
  # I want every number Portfolio Performance writes read exactly as before,
  # so that the refusal takes away only the guesses.
  #
  # Acceptance criteria:
  # - Every number cell of every PP CSV the repository ships (the plan
  #   counted 159) parses to the Decimal the reader before Sprint 33 gave it,
  #   digit for digit; none is refused.
  describe "every PP CSV fixture" do
    test "reads each of its number cells as before" do
      cells =
        for file <- @pp_csv_files,
            [header | lines] = file |> File.read!() |> String.split("\n"),
            {line, index} <- Enum.with_index(lines, 2),
            String.trim(line) != "",
            row = Map.new(Enum.zip(String.split(header, ";"), String.split(line, ";"))),
            column <- @number_columns,
            cell = Map.get(row, column, ""),
            String.trim(cell) != "" do
          {Path.basename(file), index, column, cell}
        end

      assert length(cells) == 159

      for {file, row, column, cell} <- cells do
        label = "#{file} row #{row} #{column} #{inspect(cell)}"
        assert {:ok, %Decimal{} = read} = Decimals.parse_de(cell), label
        assert read == reader_before_sprint_33(cell), label
      end
    end
  end

  # `Decimals.parse_de/1` as it read a non-empty cell before Sprint 33 (#1491):
  # every dot deleted, every comma read as the decimal sign.
  defp reader_before_sprint_33(cell) do
    cell |> String.trim() |> String.replace(".", "") |> String.replace(",", ".") |> Decimal.new()
  end
end
