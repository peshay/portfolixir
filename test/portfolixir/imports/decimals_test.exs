defmodule Portfolixir.Imports.DecimalsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.Decimals

  # User story:
  # As an import author parsing Portfolio Performance CSV/JSON,
  # I want number strings to decode into exact `Decimal` values without
  # passing through floats,
  # so that imported values remain auditable down to the last cent.

  describe "parse_de/1" do
    test "parses positive German amounts with thousands separator" do
      assert {:ok, value} = Decimals.parse_de("23.685,40")
      assert Decimal.equal?(value, Decimal.new("23685.40"))
    end

    test "parses values without thousands separator" do
      assert {:ok, value} = Decimals.parse_de("9,13")
      assert Decimal.equal?(value, Decimal.new("9.13"))
    end

    test "parses integers without a decimal comma" do
      assert {:ok, value} = Decimals.parse_de("100")
      assert Decimal.equal?(value, Decimal.new("100"))
    end

    test "returns nil for empty string and nil" do
      assert {:ok, nil} = Decimals.parse_de("")
      assert {:ok, nil} = Decimals.parse_de(nil)
    end

    test "errors on non-numeric input" do
      assert {:error, {:invalid_decimal, "abc"}} = Decimals.parse_de("abc")
    end
  end

  # User story (Sprint 33 L2, #1491, finding N-03; D-3 of the security
  # triage of 2026-11-11):
  # As an operator importing a CSV,
  # I want a number that is not written in German notation refused,
  # so that "1,234.56" is never booked as 1.23456 and "12.34" never as 1234.
  #
  # Acceptance criteria:
  # - A cell is read only when, trimmed, it matches
  #   `-?([1-9]\d{0,2}(\.\d{3})+|\d+)(,\d+)?`: digits, optionally grouped by a
  #   dot every three, then optionally a comma and decimals.
  # - Anything else is {:error, {:invalid_decimal, cell}}, the cell as the file
  #   wrote it: "1,234.56", "1.5" and "12.34" (the verification run), a dot
  #   decimal, a group of two or four digits, a leading `+`, a bare comma.
  # - A cell valid in both notations ("1.500") stays as D-3 names it, 1500.
  # - An empty or blank cell is still no value; a padded cell is trimmed.
  describe "parse_de/1 refuses a number that is not German notation" do
    test "the three cells of the verification run are refused, not guessed" do
      for cell <- ["1,234.56", "1.5", "12.34"] do
        assert {:error, {:invalid_decimal, ^cell}} = Decimals.parse_de(cell)
      end
    end

    test "other notations are refused with the cell as written" do
      for cell <- [
            "1234.5",
            "1.23",
            "12.3456",
            "1.2345,00",
            "12.34,5",
            "1,234,567",
            ",5",
            "5,",
            "+5,00",
            "1 234,56",
            "1'234,56",
            "--1",
            "1e3",
            "Infinity"
          ] do
        assert {:error, {:invalid_decimal, ^cell}} = Decimals.parse_de(cell), cell
      end
    end

    test "German notation still reads, grouped or not, signed, padded" do
      for {cell, expected} <- [
            {"1.234,56", "1234.56"},
            {"1.234.567,891", "1234567.891"},
            {"1234,56", "1234.56"},
            {"-0,40", "-0.40"},
            {"-1.000,00", "-1000.00"},
            {"0,000000000001", "0.000000000001"},
            {"20", "20"},
            {"  9,13 ", "9.13"}
          ] do
        assert {:ok, value} = Decimals.parse_de(cell)
        assert Decimal.equal?(value, Decimal.new(expected)), cell
      end
    end

    test "the cell valid in both notations reads as German, as D-3 names it" do
      assert {:ok, value} = Decimals.parse_de("1.500")
      assert Decimal.equal?(value, Decimal.new("1500"))
    end

    test "an empty or blank cell is still no value" do
      assert {:ok, nil} = Decimals.parse_de("")
      assert {:ok, nil} = Decimals.parse_de("   ")
      assert {:ok, nil} = Decimals.parse_de(nil)
    end

    # User story (S33 closing act, #1491): As an operator whose CSV writes a
    # small number the English way, I want "0.125" refused, so that it is
    # never booked as 125.
    # Acceptance criteria:
    # - A grouped number whose first group starts with 0 ("0.125", "0.500",
    #   "-0.250", "00.125", "000.001", "0.125,5", "00.123,45") is English
    #   notation, which German never writes, and is
    #   {:error, {:invalid_decimal, cell}}, the cell as written.
    # - An ungrouped number with leading zeros, a zero before the decimal
    #   comma and a grouped number starting 1-9 still read: "0", "007",
    #   "0,5", "0,125", "1.500", "999.999", "1.000,00", "100.000,50".
    test "a leading zero group before a thousands dot is refused, not read as thousands" do
      for cell <- ["0.125", "0.500", "-0.250", "00.125", "000.001", "0.125,5", "00.123,45"] do
        assert {:error, {:invalid_decimal, ^cell}} = Decimals.parse_de(cell), cell
      end

      for {cell, expected} <- [
            {"0", "0"},
            {"007", "7"},
            {"0,5", "0.5"},
            {"0,125", "0.125"},
            {"1.500", "1500"},
            {"999.999", "999999"},
            {"1.000,00", "1000.00"},
            {"100.000,50", "100000.50"}
          ] do
        assert {:ok, value} = Decimals.parse_de(cell)
        assert Decimal.equal?(value, Decimal.new(expected)), cell
      end
    end
  end

  # User story (closing act of Sprint 19 PR α, UAT):
  # As an operator reading a CSV row error that names the Gesamtpreis the
  # other cells give,
  # I want that figure written as the file writes its own,
  # so that it reads beside the quoted cells and can be typed into the file.
  #
  # Acceptance criteria:
  # - A value is written to the cent with a decimal comma and a dot every
  #   three integer digits: 1505 → "1.505,00", 9.125 → "9,13".
  # - A negative value keeps its minus sign; a sub-cent one is zero.
  # - It reads back through parse_de/1 to the same cent.
  describe "format_de/1" do
    test "writes a value to the cent in the export's notation" do
      assert Decimals.format_de(Decimal.new("1505")) == "1.505,00"
      assert Decimals.format_de(Decimal.new("9.125")) == "9,13"
      assert Decimals.format_de(Decimal.new("1234567.8")) == "1.234.567,80"
      assert Decimals.format_de(Decimal.new("-1.5")) == "-1,50"
      assert Decimals.format_de(Decimal.new("-0.001")) == "0,00"
      assert Decimals.format_de(Decimal.new("100")) == "100,00"

      assert {:ok, back} = Decimals.parse_de(Decimals.format_de(Decimal.new("23685.4")))
      assert Decimal.equal?(back, Decimal.new("23685.40"))
    end
  end

  # User story (#1118; found by the α closing act, UAT persona):
  # As an operator reading a JSON row error that quotes the row's figures,
  # I want them written to the cent in my page's notation,
  # so that "amount 20.10 … 25.0 … -4.90" no longer mixes dot decimals and
  # uneven precision into a German sentence.
  #
  # Acceptance criteria:
  # - German writes as format_de/1 does: 1505 → "1.505,00".
  # - Every other locale writes a decimal point and a comma every three
  #   integer digits, as the pages do: 1505 → "1,505.00", 25.0 → "25.00".
  # - A negative value keeps its minus sign; a sub-cent one is zero.
  describe "format_locale/2" do
    test "writes a value to the cent in the reader's notation" do
      assert Decimals.format_locale(Decimal.new("1505"), "de") == "1.505,00"
      assert Decimals.format_locale(Decimal.new("-4.9"), "de") == "-4,90"
      assert Decimals.format_locale(Decimal.new("1505"), "en") == "1,505.00"
      assert Decimals.format_locale(Decimal.new("1234567.8"), "en") == "1,234,567.80"
      assert Decimals.format_locale(Decimal.new("25.0"), "en") == "25.00"
      assert Decimals.format_locale(Decimal.new("-4.9"), "en") == "-4.90"
      assert Decimals.format_locale(Decimal.new("-0.001"), "en") == "0.00"
    end
  end

  describe "parse/1" do
    test "passes through an existing Decimal" do
      d = Decimal.new("1.23")
      assert {:ok, ^d} = Decimals.parse(d)
    end

    test "parses an integer" do
      assert {:ok, value} = Decimals.parse(42)
      assert Decimal.equal?(value, Decimal.new("42"))
    end

    test "parses a plain numeric string" do
      assert {:ok, value} = Decimals.parse("123.45")
      assert Decimal.equal?(value, Decimal.new("123.45"))
    end

    test "returns nil for nil input" do
      assert {:ok, nil} = Decimals.parse(nil)
    end

    test "rejects bare floats so callers cannot accidentally lose precision" do
      assert {:error, {:invalid_decimal, _}} = Decimals.parse(1.5)
    end
  end

  # User story (E25 S5, F39):
  # As an operator importing an export I did not write,
  # I want a number too large for any ledger column refused where it is read,
  # so that no later arithmetic on it runs past what a Decimal can hold.
  #
  # Acceptance criteria:
  # - A value with more integer digits than the importer bounds is
  #   {:error, {:invalid_decimal, original}} on every input path: a German
  #   string, a plain string, an integer and an already-decoded Decimal.
  # - A value at the bound still parses.
  describe "integer-digit bound" do
    test "refuses a value past the bound on every path and keeps one at it" do
      max = Decimals.max_integer_digits()
      at = String.duplicate("9", max)
      past = String.duplicate("9", max + 1)

      assert {:ok, _} = Decimals.parse(at)
      assert {:ok, _} = Decimals.parse_de(at)

      assert {:error, {:invalid_decimal, ^past}} = Decimals.parse(past)
      assert {:error, {:invalid_decimal, ^past}} = Decimals.parse_de(past)
      assert {:error, {:invalid_decimal, _}} = Decimals.parse(String.to_integer(past))
      assert {:error, {:invalid_decimal, _}} = Decimals.parse(Decimal.new("9e999"))
      assert {:error, {:invalid_decimal, "1e40"}} = Decimals.parse("1e40")
      assert {:error, {:invalid_decimal, "1e40"}} = Decimals.parse_de("1e40")
    end
  end
end
