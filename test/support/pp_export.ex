defmodule Portfolixir.PPExport do
  @moduledoc """
  Portfolio Performance exports with synthetic rows: the JSON rows a test
  names, the file around them, its preview, tables of rows read against what
  each becomes, and a file applied, once and again.
  """

  import ExUnit.Assertions, only: [assert: 1, flunk: 1]

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Isin
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  @fixtures Path.expand("fixtures/portfolio_performance", __DIR__)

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

  @doc "The export stored as `fixtures/portfolio_performance/<name>`."
  @spec fixture!(String.t()) :: String.t()
  def fixture!(name), do: File.read!(Path.join(@fixtures, name))

  @doc "The preview of an export that must hold no row in error; its name tells JSON from CSV."
  @spec parse!(String.t(), String.t()) :: Preview.t()
  def parse!(body, filename \\ "synthetic.json") do
    case Imports.parse_portfolio_performance(body, filename: filename) do
      {:ok, %Preview{errors: []} = preview} -> preview
      other -> flunk("#{filename} is not read whole: #{inspect(other)}")
    end
  end

  @doc "The preview of an export, its row errors in the language of `locale`."
  @spec preview!(String.t(), String.t()) :: Preview.t()
  def preview!(body, locale \\ "en") do
    parse = fn -> PortfolioPerformance.parse(body) end

    case Gettext.with_locale(PortfolixirWeb.Gettext, locale, parse) do
      {:ok, %Preview{} = preview} -> preview
      other -> flunk("the file is refused: #{inspect(other)}")
    end
  end

  @doc "What an export of one row previews: its entry, or its error's message."
  @spec outcome(String.t()) :: Entry.t() | String.t()
  def outcome(body) do
    case preview!(body) do
      %Preview{entries: [entry], errors: []} -> entry
      %Preview{entries: [], errors: [%{message: message}]} -> message
    end
  end

  @doc """
  Reads each row in a file of its own, after the row `sound`: its message must
  be that file's only error, and `sound` must preview as it does alone. A row
  is `{row, message}` or `{row, message, German message}`; `file` writes the
  export (`&csv/1`, `&json/1`). Every row that does not hold is named.
  """
  @spec refused!([tuple()], row, ([row] -> String.t())) :: :ok when row: map() | String.t()
  def refused!(rows, sound, file) do
    %Preview{entries: [alone], errors: []} = preview!(file.([sound]))

    all!(
      for expected <- rows,
          [row | messages] = Tuple.to_list(expected),
          {message, locale} <- Enum.zip(messages, ["en", "de"]),
          %Preview{entries: entries, errors: errors} = preview!(file.([sound, row]), locale),
          {entries, errors} != {[alone], [%{row: alone.source_row + 1, message: message}]},
          do: "#{shown(row)}\n  #{locale}: #{inspect(errors)}, #{length(entries)} entries"
    )
  end

  @doc """
  Reads each row in a file of its own: it must preview as one entry with these
  fields. A row is `{row, fields}`, the fields as `facts/2` writes them; `file`
  writes the export. Every row that does not hold is named.
  """
  @spec books!([{row, keyword()}], ([row] -> String.t())) :: :ok when row: map() | String.t()
  def books!(rows, file) do
    all!(
      for named <- rows,
          {row, expected} = named,
          answer = outcome(file.([row])),
          answer = if(is_struct(answer), do: facts(answer, expected), else: answer),
          answer != expected,
          do: "#{shown(row)}\n  #{inspect(answer)}\n  instead of #{inspect(expected)}"
    )
  end

  @doc """
  The fields of `entry` that `wanted` names, a number as its digits with a
  point. `:refund` is the amount of the tax refund split off the row (a list
  of several, `nil` without one); a map for `:security` names some of its keys.
  """
  @spec facts(Entry.t(), keyword()) :: keyword()
  def facts(%Entry{} = entry, wanted) do
    for {field, value} <- wanted, do: {field, fact(entry, field, value)}
  end

  defp fact(%Entry{companion_entries: companions}, :refund, _value) do
    case Enum.map(companions, &refund/1) do
      [] -> nil
      [refund] -> refund
      several -> several
    end
  end

  defp fact(%Entry{security: %{} = security}, :security, %{} = wanted),
    do: Map.take(security, Map.keys(wanted))

  defp fact(entry, field, _value), do: entry |> Map.fetch!(field) |> written()

  # A refund's content hash reads the amount it books.
  defp refund(%Entry{kind: "tax_refund", gross_amount: cash, hash_amount: cash}),
    do: written(cash)

  defp refund(%Entry{} = other), do: {other.kind, written(other.gross_amount), other.hash_amount}

  defp written(%Decimal{} = number), do: Decimal.to_string(number, :normal)
  defp written(value), do: value

  defp all!([]), do: :ok
  defp all!(wrong), do: flunk(Enum.join(wrong, "\n"))

  defp shown(row) when is_binary(row), do: String.slice(row, 0, 160)
  defp shown(row), do: row |> Jason.encode!() |> String.slice(0, 400)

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

  @doc """
  The mapping the import page prefills for `preview` in the default
  portfolio: a name the instance knows, by a former name too, on its account,
  any other on "+ Create new"; a depot settles on the cash account its rows
  name.
  """
  @spec prefilled(Preview.t()) :: %{cash_accounts: map(), depots: map()}
  def prefilled(%Preview{} = preview) do
    %{cash_accounts: cash, depots: depots} = Imports.resolve_accounts(preview)

    %{
      cash_accounts: Map.new(cash, fn {name, known} -> {name, choice(known, name)} end),
      depots:
        Map.new(depots, fn {name, known} ->
          settles = Mapping.default_cash_for_depot(preview, name)
          {name, %{target: choice(known, name), cash: settles}}
        end)
    }
  end

  defp choice({:ok, id, _tier}, _name), do: {:existing, id}
  defp choice(:none, name), do: {:create, name}

  @doc "Applies `preview` to `portfolio`, which must take the file; answers the apply's result."
  @spec apply!(Preview.t(), struct()) :: Result.t()
  def apply!(%Preview{} = preview, %{id: id}), do: applied!(preview, %{portfolio_id: id})

  @doc """
  `apply!/2` for a test that holds one history in several portfolios: a row
  another portfolio already holds, which an apply holds back, is booked too.
  """
  @spec apply_beside!(Preview.t(), struct()) :: Result.t()
  def apply_beside!(%Preview{} = preview, %{id: id}) do
    every = Enum.map(Portfolios.list_portfolios(), & &1.id)
    applied!(preview, %{portfolio_id: id, include_portfolios: every})
  end

  defp applied!(preview, params) do
    case Imports.apply(preview, params) do
      {:ok, %Result{} = result} -> result
      other -> flunk("the apply is refused: #{inspect(other)}")
    end
  end

  @doc """
  Applies `preview` under `params`, the portfolio or the mapping the apply
  takes, and answers what it said beside what it wrote: the portfolios, cash
  accounts, depots, securities and bookings that came with it, by number,
  without the kinds none came of. A refusal that wrote nothing answers
  `{{:error, reason}, %{}}`.
  """
  @spec attempt(Preview.t(), map()) ::
          {{:ok, Result.t()} | {:error, term()}, %{atom() => integer()}}
  def attempt(%Preview{} = preview, params) do
    before = stored()
    answer = Imports.apply(preview, params)
    came = Map.new(stored(), fn {kind, count} -> {kind, count - before[kind]} end)
    {answer, Map.reject(came, fn {_kind, count} -> count == 0 end)}
  end

  @doc """
  Applies `preview` to a `portfolio` that already holds every row of it:
  nothing may be created and no balance move, and the result must name each
  row it skipped, as the preview counted them. Answers the layer that
  recognised each row (`:hash`, `:retired`, `:economics`), a split-off refund
  under its own row name.
  """
  @spec redrop!(Preview.t(), struct()) :: %{(pos_integer() | String.t()) => atom()}
  def redrop!(%Preview{} = preview, portfolio) do
    before = held(portfolio)
    %{total: counted} = Imports.reimport_counts(preview, portfolio_id: portfolio.id)
    result = apply!(preview, portfolio)
    layers = Map.new(result.duplicate_entries, &{&1.row, &1.layer})

    # The file's name, for a test that drops several.
    file = preview.source_filename
    assert {file, held(portfolio)} == {file, before}
    assert {file, result.created_transactions} == {file, 0}
    assert {file, Enum.sort(Map.keys(layers))} == {file, Enum.sort(source_rows(preview))}

    assert {file, Map.reject(counted, fn {_layer, rows} -> rows == 0 end)} ==
             {file, Enum.frequencies(Map.values(layers))}

    layers
  end

  defp source_rows(%Preview{entries: entries}),
    do: entries |> Entry.flatten() |> Enum.map(& &1.source_row)

  defp held(portfolio), do: {stored(), Ledger.cash_balances(portfolio_id: portfolio.id)}

  defp stored do
    %{
      portfolios: Portfolios.count_portfolios(),
      cash_accounts: Portfolios.count_cash_accounts(),
      depots: Portfolios.count_securities_accounts(),
      securities: Catalog.count_securities(),
      bookings: Ledger.count_transactions()
    }
  end

  @doc "The valid ISIN of `prefix` (two letters, such as `\"XF\"`) and the number `n`."
  @spec isin(String.t(), non_neg_integer()) :: String.t()
  def isin(<<_country::binary-size(2)>> = prefix, n) do
    base = prefix <> String.pad_leading(Integer.to_string(n), 9, "0")
    Enum.find(Enum.map(0..9, &"#{base}#{&1}"), &Isin.valid?/1)
  end
end
