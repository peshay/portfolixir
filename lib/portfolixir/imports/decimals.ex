defmodule Portfolixir.Imports.Decimals do
  @moduledoc """
  Decimal-parsing helpers for the import pipeline.

  AGENTS.md forbids `Decimal.from_float/1` on persisted financial
  values: floats round on entry and the rounded value is what you
  store. Both helpers below therefore go through `Decimal.new/1` with
  a string, which preserves the literal digits from the export.
  """

  # #1491 (N-03, D-3 of the security triage of 2026-11-11): German notation
  # only. Digits, grouped by a dot every three or not grouped at all, then
  # optionally a comma and the decimals; a leading minus. Anything else is
  # refused rather than guessed: "1,234.56" was read as 1.23456, "1.5" as 15
  # and "12.34" as 1234. A grouped number's first group starts with 1-9:
  # German never writes a zero group before a thousands dot, so "0.125" is
  # English notation and refused, where it was read as 125 (S33 closing act).
  # A cell valid in both notations ("1.500") is read as German, as D-3 names
  # it.
  @german_notation ~r/\A-?([1-9]\d{0,2}(\.\d{3})+|\d+)(,\d+)?\z/

  @doc ~S"""
  Parse a German-formatted decimal string (e.g. `"23.685,40"` →
  `#Decimal<23685.40>`).

  Returns `{:ok, %Decimal{}}` or `{:error, reason}`. Empty strings and
  `nil` return `{:ok, nil}` so cash-only PP rows with blank price/qty
  cells stay normalised.

  Only German notation is read (#1491): the trimmed cell matches
  `-?([1-9]\d{0,2}(\.\d{3})+|\d+)(,\d+)?`, a dot only between groups of
  three digits, the first group not starting with 0 (`"0.125"` is refused,
  never read as 125), and a comma before the decimals. Any other cell is
  `{:error, {:invalid_decimal, value}}`, the cell as written, never a guess.
  """
  def parse_de(nil), do: {:ok, nil}
  def parse_de(""), do: {:ok, nil}

  def parse_de(value) when is_binary(value) do
    trimmed = String.trim(value)

    cond do
      trimmed == "" ->
        {:ok, nil}

      Regex.match?(@german_notation, trimmed) ->
        trimmed
        |> String.replace(".", "")
        |> String.replace(",", ".")
        |> finite(value)

      true ->
        {:error, {:invalid_decimal, value}}
    end
  end

  @doc """
  Write a decimal as a German-locale export writes its figures, to the cent:
  `#Decimal<1505>` → `"1.505,00"`, `#Decimal<-1.5>` → `"-1,50"`. For a
  figure a message quotes beside the file's own cells, so it reads as they
  do; `parse_de/1` reads it back to the same cent.
  """
  def format_de(%Decimal{} = value), do: format_cents(value, ".", ",")

  @doc """
  Write a decimal to the cent in the notation of `locale`, the gettext
  locale a message is translated in: German as `format_de/1` writes it
  (`"1.505,00"`), any other locale with a comma every three integer digits
  and a decimal point (`"1,505.00"`), as the pages write money. For a figure
  a message quotes from a file without a notation of its own, a JSON
  export's numbers (#1118), so it reads as the sentence around it.
  """
  def format_locale(%Decimal{} = value, "de"), do: format_de(value)
  def format_locale(%Decimal{} = value, _locale), do: format_cents(value, ",", ".")

  @doc """
  Write a price in the notation of `locale` as `format_locale/2` writes
  money, but with every digit up to six places and at least two:
  `#Decimal<100.3>` → `"100.30"`, `#Decimal<0.201>` → `"0,201"` in German.
  """
  def format_price_locale(%Decimal{} = value, locale) do
    rounded = value |> Decimal.round(6) |> Decimal.normalize()
    places = max(2, -min(rounded.exp, 0))
    point = if locale == "de", do: ",", else: "."

    case value |> Decimal.round(places) |> Decimal.to_string(:normal) |> String.split(".") do
      [int, frac] -> group(int, locale) <> point <> frac
      [int] -> group(int, locale)
    end
  end

  @doc """
  Write a quantity in the notation of `locale`, its digits as stored and no
  trailing zeros: `#Decimal<10.0>` → `"10"`, `#Decimal<2.5>` → `"2,5"` in
  German.
  """
  def format_quantity_locale(%Decimal{} = value, locale) do
    point = if locale == "de", do: ",", else: "."

    case value |> Decimal.normalize() |> Decimal.to_string(:normal) |> String.split(".") do
      [int, frac] -> group(int, locale) <> point <> frac
      [int] -> group(int, locale)
    end
  end

  defp group("-" <> int, locale), do: "-" <> group(int, locale)

  defp group(int, locale) do
    separator = if locale == "de", do: ".", else: ","

    int
    |> String.reverse()
    |> String.graphemes()
    |> Enum.chunk_every(3)
    |> Enum.map_join(separator, &Enum.join/1)
    |> String.reverse()
  end

  defp format_cents(value, group, point) do
    rounded = Decimal.round(value, 2)
    sign = if Decimal.negative?(rounded), do: "-", else: ""

    [int, frac] =
      rounded |> Decimal.abs() |> Decimal.to_string(:normal) |> String.split(".")

    grouped =
      int
      |> String.reverse()
      |> String.graphemes()
      |> Enum.chunk_every(3)
      |> Enum.map_join(group, &Enum.join/1)
      |> String.reverse()

    sign <> grouped <> point <> frac
  end

  @doc """
  Parse a plain decimal value (string or already-`Decimal`) into a
  `Decimal`. Used for JSON-source values where the upstream parser
  has already produced a `Decimal` thanks to `Jason.decode/2` with
  `floats: :decimals`.
  """
  def parse(nil), do: {:ok, nil}
  def parse(%Decimal{} = d), do: bounded(d, d)
  def parse(value) when is_integer(value), do: bounded(Decimal.new(value), value)

  def parse(value) when is_binary(value), do: finite(String.trim(value), value)

  def parse(other), do: {:error, {:invalid_decimal, other}}

  # E25 S5 (F39): the most digits before the decimal point a parsed value may
  # carry. Wider than every ledger column (whose own bound the parsers name
  # per row), so that no arithmetic in the parser starts from a value past
  # what a column could ever hold.
  @max_integer_digits 30

  @doc "The most integer digits a parsed value may carry (E25 S5, F39)."
  @spec max_integer_digits() :: pos_integer()
  def max_integer_digits, do: @max_integer_digits

  # `Decimal.new/1` accepts "NaN" and "Infinity", and the first arithmetic on
  # them raises inside the parser (#768). A money value is finite or invalid.
  defp finite(text, original) do
    bounded(Decimal.new(text), original)
  rescue
    Decimal.Error -> {:error, {:invalid_decimal, original}}
  end

  defp bounded(%Decimal{} = decimal, original) do
    if Decimal.nan?(decimal) or Decimal.inf?(decimal) or
         integer_digits(decimal) > @max_integer_digits do
      {:error, {:invalid_decimal, original}}
    else
      {:ok, decimal}
    end
  end

  defp integer_digits(%Decimal{coef: 0}), do: 0

  defp integer_digits(%Decimal{coef: coef, exp: exp}),
    do: max(byte_size(Integer.to_string(coef)) + exp, 0)
end
