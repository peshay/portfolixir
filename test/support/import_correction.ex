defmodule PortfolixirWeb.ImportCorrection do
  @moduledoc """
  The import page's section "Already imported, with a different amount"
  (ADR-0053 §6): files whose rows an earlier version of the import booked with
  another amount, the bookings it stored for them, and what the section and its
  dialog say when the file is dropped again.
  """

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.PPExport,
    only: [
      apply!: 2,
      csv: 1,
      deposit: 3,
      isin: 2,
      json: 1,
      num: 1,
      old_reading: 1,
      preview!: 1,
      purchase: 5
    ]

  import Portfolixir.WorldFixtures, only: [account!: 2]
  import PortfolixirWeb.PageHelpers, only: [open: 2, settle: 1, text: 2, text: 3, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias PortfolixirWeb.ImportsPage

  @lines "#import-correction-table tbody tr"

  # --- the files ---------------------------------------------------------------

  @doc "A CSV with four rows whose Gesamtpreis differs from their Betrag, on two accounts."
  def gross_csv do
    csv([
      "2024-01-02;Einlage;;;;10.000,00;;;10.000,00;Girokonto;;;",
      "2024-01-15;Kauf;Nordwind Industrie AG;10;150,00;1.500,00;2,50;;1.502,50;Depot;Girokonto;;",
      "2024-03-16;Dividende;Nordwind Industrie AG;10;;11,54;;2,41;9,13;Girokonto;;;",
      "2024-04-28;Verkauf;Nordwind Industrie AG;10;181,45;1.814,50;2,50;12,00;1.800,00;Depot;Girokonto;;",
      "2024-06-30;Zinsen;;;;5,75;;1,20;4,55;Tagesgeld;;;"
    ])
  end

  @doc "A CSV with a sale whose refund of 25.00 rides it as a negative Steuern."
  def refund_csv do
    csv([
      "2024-03-01;Einlage;;;;1.100,00;;;;Test-Cash;;;",
      "2024-03-04;Kauf;Arbolia Inc.;10;10,00;100,00;;;;Test-Depot;Test-Cash;;",
      "2024-06-14;Verkauf;Arbolia Inc.;10;10,00;120,00;5,00;-25,00;;Test-Depot;Test-Cash;;"
    ])
  end

  @doc """
  A JSON history: a purchase of 30 shares, and a sale of 10 per `{date, time}`.
  The older reading books each sale at 120.00 with its refund of 25.00 beside
  it, today's at 95.00.
  """
  def sales(sales) do
    refunded = [{"FEE", "5.00"}, {"TAX", "-25.00"}]

    json([
      deposit("Test-Cash", "1100.00", "2026-03-02"),
      trade("PURCHASE", "2026-03-03", "10:00", {"30", "300.00"}, [])
      | for({date, time} <- sales, do: trade("SALE", date, time, {"10", "120.00"}, refunded))
    ])
  end

  @doc "The sale of `sales/1` at 15:30, written a minute later: its content hash is another."
  def drifted({date, "15:30"}), do: {date, "15:31"}

  @doc "A row of a JSON export: a `type` of trade in `arbolia/0`, with its `units/1`."
  def trade(type, date, time, {shares, amount}, units) do
    purchase({"Test-Depot", "Test-Cash"}, arbolia(), {shares, amount}, date, %{
      "type" => type,
      "time" => time,
      "units" => units(units)
    })
  end

  @doc "The security of the JSON files, as an export writes it."
  def arbolia, do: %{"name" => "Arbolia Inc.", "currency" => "EUR", "isin" => isin("XC", 1)}

  @doc "A row's fees and taxes from `{type, amount}` pairs, as an export writes them."
  def units(units),
    do: for({type, amount} <- units, do: %{"type" => type, "amount" => num(amount)})

  # --- the bookings ------------------------------------------------------------

  @doc "Books `body` as an importer before ADR-0053 and its amendment did."
  def import_earlier!(body, portfolio),
    do: body |> preview!() |> with_refused() |> old_reading() |> apply!(portfolio)

  @doc """
  `preview` with the rows it refuses among its entries, as an importer that did
  not refuse them yet read the file.
  """
  def with_refused(%Preview{entries: entries, refused_credits: refused} = preview) do
    all = Enum.sort_by(entries ++ Enum.map(refused, & &1.entry), & &1.source_row)
    %{preview | entries: all, refused_credits: [], errors: []}
  end

  @doc "The bookings of the kind `type` in `portfolio`."
  def booked(portfolio, type) do
    for %{type: ^type} = row <- Ledger.list_transactions_for_portfolio(portfolio.id), do: row
  end

  @doc "The same on the day `date`, in the order they were stored."
  def booked(portfolio, type, date),
    do: portfolio |> booked(type) |> Enum.filter(&(&1.date == date)) |> Enum.sort_by(& &1.id)

  @doc "Changes a booking's amount, by hand unless `actor` is another."
  def edit!(booking, amount, actor \\ Actor.owner_ui()) do
    {:ok, edited} = Ledger.update_transaction(actor, booking, %{gross_amount: amount})
    edited
  end

  @doc "The balance of the cash account `name` as its digits."
  def balance(name), do: digits(Ledger.cash_balances()[account!("cash", name).id])

  # --- the page ----------------------------------------------------------------

  @doc "Opens the import page and drops the file `name` with `body` on it; answers the page."
  def drop!(conn, name, body) do
    view = open(conn, "/imports")
    ImportsPage.upload(view, name, body)
    view
  end

  @doc "Opens the correction's dialog."
  def open_dialog(view), do: view |> element("#import-correction-open") |> render_click()

  @doc "Confirms the correction in its dialog and answers the page after it."
  def correct(view) do
    view |> element("#import-correction-confirm") |> render_click()
    settle(view)
  end

  @doc "A sentence of the page as it reads, its inline elements joined."
  def said(view, selector), do: text(view, selector, sep: "")

  @doc "What the dialog's box says it corrects."
  def subject(view),
    # A name stands in an element of its own before its comma.
    do: view |> text("#import-correction-subject") |> String.replace(" ,", ",")

  @doc "The figures of the section's `line`: its row, booked, corrected and the difference."
  def figures(view, line), do: texts(view, "#{@lines}:nth-child(#{line}) td.num")

  @doc "What the section's `line` says of a booking that stays, or how it was found."
  def state(view, line),
    do: said(view, "#{@lines}:nth-child(#{line}) .import-correction__state")
end
