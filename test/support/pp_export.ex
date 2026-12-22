defmodule Portfolixir.PPExport do
  @moduledoc """
  Portfolio Performance exports with synthetic rows: the JSON rows a test
  names, the file around them, and its preview.
  """

  import ExUnit.Assertions, only: [flunk: 1]

  alias Portfolixir.Catalog.Isin
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.Preview

  @csv_header "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle"

  @doc "A JSON number with exactly the digits of `text`: `num(\"12.40\")` is written `12.40`."
  @spec num(String.t()) :: Jason.Fragment.t()
  def num(text) when is_binary(text), do: Jason.Fragment.new(text)

  @doc "A deposit in EUR on `account`; `fields` replace or add the row's keys, as the file spells them."
  @spec deposit(String.t(), String.t(), String.t(), map()) :: map()
  def deposit(account, amount, date, fields \\ %{}),
    do: cash_row("DEPOSIT", account, amount, date, fields)

  @doc "An interest row in EUR on `account`; `fields` as for `deposit/4`."
  @spec interest(String.t(), String.t(), String.t(), map()) :: map()
  def interest(account, amount, date, fields \\ %{}),
    do: cash_row("INTEREST", account, amount, date, fields)

  @doc """
  A purchase in EUR of `shares` of `security` (the file's own map: `"name"`,
  `"isin"`, `"currency"`) for `amount`, held in `depot` and settled on
  `account`; `fields` as for `deposit/4`.
  """
  @spec purchase({String.t(), String.t()}, map(), {String.t(), String.t()}, String.t(), map()) ::
          map()
  def purchase({depot, account}, security, {shares, amount}, date, fields \\ %{}) do
    cash_row(
      "PURCHASE",
      account,
      amount,
      date,
      Map.merge(%{"portfolio" => depot, "shares" => num(shares), "security" => security}, fields)
    )
  end

  defp cash_row(type, account, amount, date, fields) do
    Map.merge(
      %{
        "type" => type,
        "account" => account,
        "date" => date,
        "currency" => "EUR",
        "amount" => num(amount)
      },
      fields
    )
  end

  @doc "The JSON export that holds `rows`."
  @spec json([map()]) :: String.t()
  def json(rows) when is_list(rows),
    do: Jason.encode!(%{"version" => 1, "transactions" => rows})

  @doc "The CSV export that holds `lines`, under its header."
  @spec csv([String.t()]) :: String.t()
  def csv(lines) when is_list(lines), do: Enum.join([@csv_header | lines], "\n") <> "\n"

  @doc "The preview of an export that must hold no row in error; its name tells JSON from CSV."
  @spec parse!(String.t(), String.t()) :: Preview.t()
  def parse!(body, filename \\ "synthetic.json") do
    case Imports.parse_portfolio_performance(body, filename: filename) do
      {:ok, %Preview{errors: []} = preview} -> preview
      other -> flunk("#{filename} is not read whole: #{inspect(other)}")
    end
  end

  @doc """
  `preview` as the importer booked it before ADR-0053 and its amendment:
  every row's cash cell whole, a JSON trade priced the old way.
  """
  @spec old_reading(Preview.t()) :: Preview.t()
  def old_reading(%Preview{entries: entries} = preview) do
    old =
      for %Entry{} = entry <- entries,
          do: %{entry | gross_amount: entry.hash_amount, price: entry.hash_price || entry.price}

    %{preview | entries: old}
  end

  @doc "The valid ISIN of `prefix` (two letters, such as `\"XF\"`) and the number `n`."
  @spec isin(String.t(), non_neg_integer()) :: String.t()
  def isin(<<_country::binary-size(2)>> = prefix, n) do
    base = prefix <> String.pad_leading(Integer.to_string(n), 9, "0")
    Enum.find(Enum.map(0..9, &"#{base}#{&1}"), &Isin.valid?/1)
  end
end
