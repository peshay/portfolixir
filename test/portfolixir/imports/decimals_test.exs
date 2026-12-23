defmodule Portfolixir.Imports.DecimalsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Imports.Decimals

  # A read number as its digits, a refused one as `:refused`; the refusal
  # quotes the value as the file wrote it.
  defp read(parse, value) do
    case parse.(value) do
      {:ok, nil} -> nil
      {:ok, %Decimal{} = number} -> Decimal.to_string(number, :normal)
      {:error, {:invalid_decimal, ^value}} -> :refused
    end
  end

  defp wrong(rows, parse) do
    for {value, expected} <- rows, answer = read(parse, value), answer != expected do
      {value, answer, instead_of: expected}
    end
  end

  # User story (Sprint 33 L2, #1491, finding N-03; D-3 of the security
  # triage of 2026-11-11):
  # As an operator importing a CSV,
  # I want every number read to the last digit in German notation, and one
  # written otherwise refused as I wrote it,
  # so that "1,234.56" is never booked as 1.23456, "12.34" never as 1234 and
  # "0.125" never as 125.
  #
  # Acceptance criteria:
  # - A cell is read only when, trimmed, it matches
  #   `-?([1-9]\d{0,2}(\.\d{3})+|\d+)(,\d+)?`: digits, optionally grouped by a
  #   dot every three with a first group that does not start with 0, then
  #   optionally a comma and decimals.
  # - A cell valid in both notations ("1.500") reads as German, 1500, as D-3
  #   names it. An empty, blank or missing cell is no value.
  test "parse_de/1 reads German notation and refuses every other cell as written" do
    german = [
      {"1.234,56", "1234.56"},
      {"1.234.567,891", "1234567.891"},
      {"1.000,00", "1000.00"},
      {"100.000,50", "100000.50"},
      {"999.999", "999999"},
      {"1.500", "1500"},
      {"1234,56", "1234.56"},
      {"-0,40", "-0.40"},
      {"-1.000,00", "-1000.00"},
      {"0,5", "0.5"},
      {"0,125", "0.125"},
      {"0,000000000001", "0.000000000001"},
      {"20", "20"},
      {"0", "0"},
      {"007", "7"},
      {"  9,13 ", "9.13"},
      {"", nil},
      {"   ", nil},
      {nil, nil}
    ]

    english = ["1,234.56", "1.5", "12.34", "1234.5", "1.23", "1,234,567"]
    zero_group = ["0.125", "0.500", "-0.250", "00.125", "000.001", "0.125,5", "00.123,45"]
    misgrouped = ["12.3456", "1.2345,00", "12.34,5", "1 234,56", "1'234,56"]
    no_number = [",5", "5,", "+5,00", "--1", "1e3", "Infinity", "abc"]

    refused = for cell <- english ++ zero_group ++ misgrouped ++ no_number, do: {cell, :refused}

    assert wrong(german ++ refused, &Decimals.parse_de/1) == []
  end

  # User story:
  # As an import author reading Portfolio Performance JSON,
  # I want a value read as the exact number the file wrote, and a float
  # refused,
  # so that no amount passes through a binary float on its way to the ledger.
  test "parse/1 reads an exact value and refuses a float" do
    rows = [
      {Decimal.new("1.23"), "1.23"},
      {42, "42"},
      {"123.45", "123.45"},
      {" 123.45 ", "123.45"},
      {nil, nil},
      {1.5, :refused},
      {"1,5", :refused},
      {"NaN", :refused},
      {"Infinity", :refused}
    ]

    assert wrong(rows, &Decimals.parse/1) == []
  end

  # User story (E25 S5, F39):
  # As an operator importing an export I did not write,
  # I want a number too large for any ledger column refused where it is read,
  # so that no later arithmetic on it runs past what a Decimal can hold.
  test "a number with more integer digits than the bound is refused on every path" do
    at = String.duplicate("9", Decimals.max_integer_digits())
    past = at <> "9"

    plain = [
      {at, at},
      {past, :refused},
      {String.to_integer(past), :refused},
      {Decimal.new("9e999"), :refused},
      {"1e40", :refused}
    ]

    assert wrong(plain, &Decimals.parse/1) == []
    assert wrong([{at, at}, {past, :refused}], &Decimals.parse_de/1) == []
  end

  # User story (closing act of Sprint 19 PR α, UAT; #1118):
  # As an operator reading a row error that quotes the row's figures,
  # I want them written to the cent as the file or my page writes money,
  # so that they read beside the quoted cells and can be typed into the file.
  #
  # Acceptance criteria:
  # - German writes a decimal comma and a dot every three integer digits,
  #   every other locale a decimal point and a comma.
  # - A negative value keeps its minus sign; one that rounds to 0 has none.
  # - The German form reads back through parse_de/1 to the same cent.
  test "a figure is written to the cent in German and in the reader's notation" do
    rows = [
      {"1505", "1.505,00", "1,505.00"},
      {"9.125", "9,13", "9.13"},
      {"1234567.8", "1.234.567,80", "1,234,567.80"},
      {"23685.4", "23.685,40", "23,685.40"},
      {"100", "100,00", "100.00"},
      {"25.0", "25,00", "25.00"},
      {"-1.5", "-1,50", "-1.50"},
      {"-4.9", "-4,90", "-4.90"},
      {"-0.001", "0,00", "0.00"}
    ]

    for {figure, german, english} <- rows, value = Decimal.new(figure) do
      assert Decimals.format_de(value) == german
      assert Decimals.format_locale(value, "de") == german
      assert Decimals.format_locale(value, "en") == english

      assert {:ok, back} = Decimals.parse_de(german)
      assert Decimal.equal?(back, Decimal.round(value, 2)), figure
    end
  end

  # User story:
  # As an operator told which price and quantity to enter by hand for a row
  # the import refuses,
  # I want both written in my notation with every digit the row needs,
  # so that a price of 0.201 is not entered as 0.20.
  test "a price keeps two to six decimals and a quantity its own, in the reader's notation" do
    price = &Decimals.format_price_locale/2
    quantity = &Decimals.format_quantity_locale/2

    rows = [
      {price, "1234.5", "1.234,50", "1,234.50"},
      {price, "0.201", "0,201", "0.201"},
      {price, "-1234567.1234567", "-1.234.567,123457", "-1,234,567.123457"},
      {quantity, "1234.50", "1.234,5", "1,234.5"},
      {quantity, "10.0", "10", "10"},
      {quantity, "-1000", "-1.000", "-1,000"}
    ]

    for {write, figure, german, english} <- rows, value = Decimal.new(figure) do
      assert write.(value, "de") == german
      assert write.(value, "en") == english
    end
  end
end
