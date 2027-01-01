defmodule PortfolixirWeb.TransactionSettlementFormTest do
  # A trade in a security of another currency than its cash account, booked
  # and corrected in the drawer (ADR-0015; ADR-0036, risk tier). How the
  # form's figures follow each other and what a save sends is
  # settlement_form_test. Every figure is synthetic: 1 EUR = 1.10 USD on the
  # booking day, so one USD is 0.909090… EUR.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, digits: 1]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, create_security!: 1, cross_trade!: 3, put_rate!: 3]

  import PortfolixirWeb.BookingDrawer,
    only: [
      change: 3,
      edit: 2,
      fields: 1,
      input: 2,
      record: 1,
      said: 1,
      save: 1,
      save: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger.SettlementBackfill
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.MergeWorlds
  alias Portfolixir.Repo

  # A day of this file's own: a rate is one row per currency and day.
  @day ~D[2024-06-11]

  @currency "[data-role='derived-currency']"
  @fieldset "#settlement-fieldset"
  @settlement_error "#tx-error-settlement_amount"

  setup do
    put_rate!("USD", @day, "1.10")

    %{
      world: base_world(cash_name: "SF EUR Cash", depot_name: "SF Depot"),
      usd: create_security!(name: "Kestrel Test Co", ticker: "KTC", currency: "USD"),
      eur: create_security!(name: "Heron Test AG", ticker: "HTA", currency: "EUR")
    }
  end

  # The drawer with 10 at 200 of `security`, or the `figures` given; the
  # security is chosen last.
  defp fill(view, world, security, figures \\ []) do
    [date: @day, securities_account_id: world.depot.id, quantity: "10", price: "200"]
    |> Keyword.merge(figures)
    |> Enum.each(fn {field, value} -> change(view, field, value) end)

    change(view, :security_id, security.id)
  end

  defp settlement(view), do: {input(view, :settlement_amount), input(view, :settlement_fx_rate)}

  # The one booking `act` adds.
  defp added(act) do
    before = Repo.all(Transaction)
    act.()
    assert [new] = Repo.all(Transaction) -- before
    new
  end

  defp stored(%{id: id}), do: Repo.get!(Transaction, id)

  # A buy of 10 at 181.818 EUR of the USD `security`, as the importer books
  # it: in the account's currency, its settlement beside it.
  defp import_in_euros!(world, security, attrs \\ []) do
    %{
      portfolio_id: world.portfolio.id,
      securities_account_id: world.depot.id,
      cash_account_id: world.cash.id,
      security_id: security.id,
      type: "buy",
      date: @day,
      quantity: "10",
      price: "181.818",
      fees: "1",
      currency_code: "EUR",
      security_amount: "2000",
      settlement_amount: "1818.18",
      gross_amount: "1819.18"
    }
    |> Map.merge(Map.new(attrs))
    |> MergeWorlds.import_row!(String.duplicate("f", 64))
  end

  # User story (docs/handbook/transactions.md, "Recording a booking"):
  # As the operator buying a USD security through a EUR depot,
  # I want the booking form to ask for the settlement in EUR,
  # so that the trade is booked in the security's currency with its cash in
  # the account's, instead of the USD price booked as euros.
  #
  # Acceptance criteria:
  # - A security in the account's currency shows no settlement and books
  #   none; one in USD shows "Settlement in EUR", prefilled from the stored
  #   rate, which it names, and says how the cash is worked out.
  # - An amount typed stands when the quantity is changed next, and the rate
  #   follows it; a rate typed after it stands, and the amount follows.
  # - Saved, the buy is in USD with its security amount, the settlement
  #   amount, the rate the two give and the cash with the fees; a sale's
  #   cash is less them.
  # - The history prints the cash in euros, never as dollars, and adds it to
  #   the other buy's: 2,000.00 + 1,823.08 = 3,823.08 EUR.
  test "a cross-currency trade asks for its settlement and books both legs",
       %{conn: conn, world: world, usd: usd, eur: eur} do
    view = conn |> open("/transactions") |> record() |> fill(world, eur)
    refute has_element?(view, @fieldset)
    assert text(view, @currency) == "Currency: EUR"

    native = added(fn -> save(view) end)
    assert {native.currency_code, native.settlement_amount} == {"EUR", nil}

    view |> record() |> fill(world, usd)

    assert text(view, "#{@fieldset} legend") ==
             "Settlement in EUR · security in USD, account in EUR"

    assert text(view, @currency) == "Price in USD · cash in EUR"
    assert text(view, "#settlement-help") =~ "Rate suggested from the stored exchange rates"
    assert settlement(view) == {"1818.18", "0.909091"}

    view |> change(:settlement_amount, "1800") |> change(:quantity, "20")
    assert settlement(view) == {"1800", "0.45"}

    view |> change(:settlement_fx_rate, "0,92") |> change(:quantity, "30")
    assert settlement(view) == {"5520.00", "0,92"}

    buy =
      added(fn -> save(view, quantity: "10", fees: "4,90", settlement_amount: "1818.18") end)

    assert buy.currency_code == "USD"
    assert_decimal(buy.price, "200")
    assert_decimal(buy.security_amount, "2000")
    assert_decimal(buy.settlement_amount, "1818.18")
    assert_decimal(buy.settlement_fx_rate, "0.90909")
    assert_decimal(buy.gross_amount, "1823.08")

    amount = text(view, "#transaction-list tr:has(#tx-kebab-#{buy.id}) [data-role=amount]")
    assert amount == "-1,823.08 EUR"
    assert text(view, ".summary-type[data-type=buy]") =~ "3,823.08 EUR"

    view |> record() |> fill(world, usd, type: "sell", quantity: "4", price: "210")
    sale = added(fn -> save(view, fees: "2", taxes: "3.50", settlement_amount: "763.64") end)

    assert_decimal(sale.security_amount, "840")
    assert_decimal(sale.gross_amount, "758.14")
  end

  # User story:
  # As the owner who does not read code,
  # I want the rate the form derives from a typed amount, and the amount it
  # derives from a typed rate, held against the booking the agent reads
  # after the save,
  # so that the figure the form shows before the save and the stored
  # booking cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry rows `settlement_form.ex ratio/2` and
  # `product/2` in page_figures_have_a_twin_test.exs):
  # - 10 × 210.50 USD with 1,913.64 EUR typed: the form's rate, 0.909093,
  #   equals the saved booking's settlement_fx_rate (GET
  #   /api/v1/transactions/:id), which the ledger derives from the two
  #   amounts at its six places.
  # - The same trade with 0.9137 typed: the form's amount, 1,923.34, equals
  #   the saved booking's settlement_amount.
  test "the typed amount's rate and the typed rate's amount are the saved booking's",
       %{conn: conn, world: world, usd: usd} do
    view = open(conn, "/transactions")

    saved = fn ->
      booking = added(fn -> save(view) end)
      api_data("/api/v1/transactions/#{booking.id}")
    end

    view |> record() |> fill(world, usd, price: "210.50") |> change(:settlement_amount, "1913.64")
    assert settlement(view) == {"1913.64", "0.909093"}
    assert_decimal(Decimal.new(saved.()["settlement_fx_rate"]), "0.909093")

    view |> record() |> fill(world, usd, price: "210.50") |> change(:settlement_fx_rate, "0.9137")
    assert settlement(view) == {"1923.34", "0.9137"}
    assert_decimal(Decimal.new(saved.()["settlement_amount"]), "1923.34")
  end

  # User story:
  # As the owner who does not read code,
  # I want the rate and the amount the form prefills held against the
  # stored exchange rate the agent reads,
  # so that the suggestion the form makes and the rate it names as its
  # source cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry row `settlement_form.ex product/2` in
  # page_figures_have_a_twin_test.exs; #1608):
  # - The stored rate of the booking day (GET /api/v1/exchange_rates) is
  #   1 EUR = 1.10 USD. The prefilled rate is 1 / 1.10 at the form's six
  #   places, 0.909091.
  # - The amount is the security amount × the unrounded 1 / 1.10, rounded
  #   once, to the cent: 2,000 USD reads 1,818.18 EUR, 100,000 USD reads
  #   90,909.09, not the 90,909.10 the rounded rate gives.
  # - While the suggestion stands, a changed quantity, a changed price and a
  #   typed security amount give that same figure; a rate through two stored
  #   ones, USD to GBP, is not rounded between them either.
  # - Saved as prefilled, the booking stores the rate its two amounts give,
  #   1,818.18 / 2,000 = 0.909090, and the help says that it does.
  test "the prefilled rate and amount are the stored exchange rate's",
       %{conn: conn, world: world, usd: usd} do
    [%{"rate" => stored}] =
      Enum.filter(api_data("/api/v1/exchange_rates"), &(&1["date"] == to_string(@day)))

    eur_per_usd = Decimal.div(Decimal.new(1), Decimal.new(stored))
    assert_decimal(Decimal.round(eur_per_usd, 6), "0.909091")

    converted = Decimal.mult(Decimal.new("100000"), eur_per_usd)
    assert_decimal(Decimal.round(converted, 2), "90909.09")

    drawer = fn figures ->
      conn |> open("/transactions") |> record() |> fill(world, usd, figures)
    end

    shown = [
      {"2,000 USD", drawer.([])},
      {"100,000 USD", drawer.(quantity: "1000", price: "100")},
      {"the quantity changed", drawer.([]) |> change(:quantity, "500")},
      {"the price changed", drawer.([]) |> change(:price, "10000")}
    ]

    assert for({name, view} <- shown, do: {name, settlement(view)}) == [
             {"2,000 USD", {"1818.18", "0.909091"}},
             {"100,000 USD", {"90909.09", "0.909091"}},
             {"the quantity changed", {"90909.09", "0.909091"}},
             {"the price changed", {"90909.09", "0.909091"}}
           ]

    [{_name, view} | _large] = shown

    assert text(view, "#settlement-help") =~
             "The saved rate follows from the amounts in USD and EUR."

    booking = added(fn -> save(view) end)
    read = api_data("/api/v1/transactions/#{booking.id}")
    assert_decimal(Decimal.new(read["settlement_amount"]), "1818.18")
    assert_decimal(Decimal.new(read["settlement_fx_rate"]), "0.909090")

    put_rate!("GBP", @day, "0.85")
    gbp = add_depot(world.portfolio, cash_name: "GBP", depot_name: "SF 2", cash_currency: "GBP")

    edited =
      conn
      |> open("/transactions")
      |> edit(booking)
      |> change(:securities_account_id, gbp.depot.id)
      |> change(:security_amount, "100000")

    assert settlement(edited) == {"77272.73", "0.772727"}
  end

  # User story:
  # As the operator booking on a day without a stored rate,
  # I want the form to say so and ask for the statement's figure,
  # so that no booking is saved on a rate nobody gave.
  test "without a stored rate the fieldset asks for the statement's figure",
       %{conn: conn, world: world, usd: usd} do
    view = conn |> open("/transactions") |> record() |> fill(world, usd, date: "2024-06-10")

    assert text(view, "#settlement-help") =~ "No stored exchange rate on or before"
    assert settlement(view) == {nil, nil}

    save(view)
    assert Repo.all(Transaction) == []

    assert text(view, @settlement_error) ==
             "is required when the security and the cash account differ in currency"

    assert said(view) == "The settlement amount is missing."
  end

  # User story:
  # As the operator who booked a cross-currency buy in the wrong security,
  # I want it to open with its settlement and to lose it with the pair,
  # so that a booking in one currency keeps no amount its new figures do
  # not give.
  #
  # Acceptance criteria:
  # - The drawer opens with the stored settlement amount and rate.
  # - Moved to a security in the account's currency, the booking has no
  #   settlement, and its cash is the one the new figures give:
  #   5 × 10 + 1 = 51.00 EUR.
  test "a stored booking opens with its settlement and loses it with the pair",
       %{conn: conn, world: world, usd: usd, eur: eur} do
    buy =
      cross_trade!(world, usd,
        quantity: "10",
        price: "200",
        fees: "1",
        settled: "1818.18",
        gross: "1819.18",
        date: @day
      )

    view = conn |> open("/transactions") |> edit(buy)
    assert settlement(view) == {"1818.18", "0.90909"}

    change(view, :security_id, eur.id)
    refute has_element?(view, @fieldset)
    view |> change(:quantity, "5") |> change(:price, "10") |> save()

    saved = stored(buy)
    assert {saved.security_id, saved.currency_code} == {eur.id, "EUR"}
    assert_decimal(saved.gross_amount, "51")

    assert {saved.settlement_amount, saved.security_amount, saved.settlement_fx_rate} ==
             {nil, nil, nil}
  end

  # User story (docs/handbook/transactions.md, "Correcting a booking"; ADR-0015:
  # the settlement amount is in the cash account's currency):
  # As the operator moving a USD buy from my EUR depot to my GBP depot,
  # I want the drawer to ask for the settlement in GBP,
  # so that the 1,818.18 euros it was settled in are never saved as pounds.
  #
  # Acceptance criteria:
  # - The GBP depot chosen, the amount and the rate stored in EUR leave the
  #   fields: without a stored GBP rate they are empty and a save is refused
  #   on the amount, with one they are its suggestion, 1,545.45.
  # - A save sent before the page has answered the change of the depot is
  #   refused the same way. Nothing is stored either time.
  # - The amount typed in GBP is saved and the GBP account pays it.
  # - A second EUR depot keeps the amount as stored.
  test "a depot in another currency asks for the settlement in it",
       %{conn: conn, world: world, usd: usd} do
    gbp = add_depot(world.portfolio, cash_name: "GBP", depot_name: "SF 2", cash_currency: "GBP")
    euro = add_depot(world.portfolio, cash_name: "EUR 2", depot_name: "SF 3")

    buy =
      cross_trade!(world, usd,
        quantity: "10",
        price: "200",
        settled: "1818.18",
        gross: "1818.18",
        date: @day
      )

    before = stored(buy)
    open_edit = fn -> conn |> open("/transactions") |> edit(buy) end

    view = change(open_edit.(), :securities_account_id, gbp.depot.id)
    assert text(view, "#{@fieldset} legend") =~ "Settlement in GBP"
    assert settlement(view) == {nil, nil}

    for unanswered <- [view, open_edit.()] do
      save(unanswered, securities_account_id: gbp.depot.id)
      assert has_element?(unanswered, @settlement_error)
      assert stored(buy) == before
    end

    put_rate!("GBP", @day, "0.85")

    view = change(open_edit.(), :securities_account_id, gbp.depot.id)
    assert input(view, :settlement_amount) == "1545.45"
    assert text(view, "#settlement-help") =~ "Rate suggested from the stored exchange rates"

    view = change(open_edit.(), :securities_account_id, euro.depot.id)
    assert input(view, :settlement_amount) == "1818.18"

    view |> change(:securities_account_id, gbp.depot.id) |> save(settlement_amount: "1540.00")

    refute has_element?(view, "#booking-drawer")
    saved = stored(buy)
    assert saved.cash_account_id == gbp.cash.id
    assert_decimal(saved.settlement_amount, "1540")
    assert_decimal(saved.gross_amount, "1540")
    assert_decimal(saved.settlement_fx_rate, "0.77")
  end

  # User story:
  # As the operator correcting an imported USD trade,
  # I want the edit to leave its settlement alone,
  # so that a row the importer booked in the account's currency is not read
  # as a USD booking.
  #
  # Acceptance criteria:
  # - It opens without the settlement of a USD booking, its currency line
  #   naming the account's.
  # - A note changes nothing else; a corrected fee moves the cash with it
  #   and leaves the settlement, so the two still agree. The rate, which the
  #   row did not store, is the one its two amounts give (ADR-0015).
  test "an imported row in the account's currency is corrected as it was booked",
       %{conn: conn, world: world, usd: usd} do
    imported = import_in_euros!(world, usd)
    before = figures(imported)
    view = open(conn, "/transactions")

    edit(view, imported)
    refute has_element?(view, @fieldset)
    assert text(view, @currency) == "Currency: EUR"
    assert input(view, :settlement_mode) == "account"

    save(view, notes: "checked")
    assert figures(imported) == %{before | notes: "checked"}

    view |> edit(imported) |> change(:fees, "2") |> save()

    assert figures(imported) ==
             %{before | notes: "checked", fees: "2", gross_amount: "1820.18"}
             |> Map.put(:settlement_fx_rate, "0.90909")
  end

  # User story (docs/handbook/transactions.md, "Correcting a booking"):
  # As the operator moving an imported buy of a USD security, booked in EUR,
  # to another depot,
  # I want a depot in another currency refused,
  # so that the price of 181.818 euros and the cash are never saved as pounds
  # or dollars.
  #
  # Acceptance criteria:
  # - A GBP or a USD depot chosen, the drawer keeps saying EUR; the save is
  #   refused, naming the currencies the trade could be booked in, and
  #   nothing is stored, as the API's PATCH answers.
  # - Another EUR depot takes the trade with every figure as stored.
  test "an imported row in the account's currency moves only to a depot in it",
       %{conn: conn, world: world, usd: usd} do
    imported = import_in_euros!(world, usd)
    before = figures(imported)

    move = fn currency ->
      names = [cash_name: "Cash #{currency} 2", depot_name: "Depot #{currency} 2"]
      target = add_depot(world.portfolio, [cash_currency: currency] ++ names)
      view = conn |> open("/transactions") |> edit(imported)

      change(view, :securities_account_id, target.depot.id)
      assert text(view, @currency) == "Currency: EUR"
      {save(view), target}
    end

    for {currency, refusal} <- [
          {"GBP", "must be USD (the security's currency) or GBP (the cash account's)"},
          {"USD", "must be USD (the currency of the security and of its cash account)"}
        ] do
      {view, _target} = move.(currency)
      assert has_element?(view, "#booking-drawer")
      assert said(view) =~ refusal
      assert figures(imported) == before
    end

    {view, euro} = move.("EUR")
    refute has_element?(view, "#booking-drawer")

    assert figures(imported) ==
             %{before | securities_account_id: euro.depot.id, cash_account_id: euro.cash.id}
  end

  # User story (ADR-0015, amendment of 2026-11-01):
  # As the operator correcting an imported buy of a USD security paid from
  # my EUR account, stored in EUR because the import had no USD rate,
  # I want the drawer to open it in EUR and save it in EUR,
  # so that a note or a corrected typo never books 80.00 EUR again as
  # 80.00 USD.
  #
  # Acceptance criteria:
  # - The drawer shows "Preis (EUR)" with the stored 80, "Währung: EUR", no
  #   settlement, and a note that says where a rate for its day is fetched.
  # - A save without a change moves nothing, one with a note the note alone,
  #   on the row and in the API's read of it.
  # - A price of 81 stores 81.00 EUR and the cash the drawer prefills,
  #   816.00 EUR, and nothing else (ADR-0053, amendment of 2026-11-02).
  # - After the rate backfill the row opens with its settlement, read off
  #   the stated cash: 816.00 − 6.00 = 810.00 EUR, at 1.25 USD per EUR
  #   1,012.50 USD.
  test "a row without its settlement is corrected in the currency it is stored in",
       %{conn: conn, world: world, usd: usd} do
    legless = import_legless!(world, usd)
    before = figures(legless)
    path = "/api/v1/transactions/#{legless.id}"
    read = fn -> path |> api_data() |> Map.drop(["notes", "updated_at"]) end
    api_before = read.()

    view = conn |> german() |> open("/transactions") |> edit(legless)
    labels = texts(view, "#transaction-form label > span")

    refute has_element?(view, @fieldset)
    assert "Preis (EUR)" in labels
    assert "Betrag (EUR)" in labels
    assert {input(view, :price), input(view, :gross_amount)} == {"80", "806"}
    assert text(view, @currency) == "Währung: EUR"

    note = text(view, "[data-role='legless-booking']")
    assert note =~ "In EUR gebucht — das Wertpapier notiert in USD"
    assert note =~ "Konten & Depots → „Wechselkurse“"

    save(view)
    assert figures(legless) == before

    view |> edit(legless) |> save(notes: "checked against the statement")
    assert figures(legless) == %{before | notes: "checked against the statement"}
    assert read.() == api_before

    view |> edit(legless) |> change(:price, "81")
    assert input(view, :gross_amount) == "816,00"
    save(view)

    assert figures(legless) ==
             %{before | notes: "checked against the statement", price: "81", gross_amount: "816"}

    put_rate!("USD", Date.add(@day, 1), "1.25")
    {:ok, %{updated: 1}} = SettlementBackfill.run(Actor.system_job("settlement_backfill"))

    backfilled = figures(legless)
    assert backfilled.currency_code == "EUR"
    assert {backfilled.settlement_amount, backfilled.security_amount} == {"810", "1012.5"}

    view = conn |> open("/transactions") |> edit(legless)
    refute has_element?(view, "[data-role='legless-booking']")
    assert input(view, :settlement_mode) == "account"
  end

  # User story (ADR-0015, amendment of 2026-11-01, point 2):
  # As the operator of a row stored without its settlement,
  # I want the server to hold its currency, not a field of the form,
  # so that no save turns 80.00 EUR into 80.00 USD.
  test "a row without its settlement keeps its currency whatever a save carries",
       %{conn: conn, world: world, usd: usd} do
    legless = import_legless!(world, usd)
    before = figures(legless)
    view = conn |> open("/transactions") |> edit(legless)

    fields = %{
      "type" => "buy",
      "date" => "2024-06-12",
      "securities_account_id" => to_string(world.depot.id),
      "security_id" => to_string(usd.id),
      "quantity" => "10",
      "price" => "80",
      "fees" => "5",
      "taxes" => "1",
      "settlement_amount" => "640",
      "settlement_fx_rate" => "0.8"
    }

    render_change(view, "form_changed", %{"transaction" => fields})
    refute has_element?(view, @fieldset)
    refute "settlement_amount" in fields(view)

    render_submit(view, "save_transaction", %{"transaction" => fields})
    assert figures(legless) == before
  end

  # 10 at 80.00 EUR of the USD `security`, fees 5.00, taxes 1.00, cash
  # 806.00, imported while its day had no stored rate.
  defp import_legless!(world, security) do
    import_in_euros!(world, security,
      date: Date.add(@day, 1),
      price: "80",
      fees: "5",
      taxes: "1",
      gross_amount: "806.00",
      security_amount: nil,
      settlement_amount: nil
    )
  end

  # Every field a correction could move, the figures as plain text.
  defp figures(row) do
    row
    |> stored()
    |> Map.take(Transaction.__schema__(:fields) -- [:updated_at])
    |> Map.new(fn
      {field, %Decimal{} = value} -> {field, digits(value)}
      field_and_value -> field_and_value
    end)
  end
end
