defmodule PortfolixirWeb.TransactionSettlementFormTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, create_security!: 1, cross_trade!: 3]

  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  # Synthetic figures only: EUR hub, 1 EUR = 1.10 USD on the booking date, so
  # one USD is 0.909090… EUR.

  setup do
    world = base_world(name: "Settle Form", cash_name: "SF EUR Cash", depot_name: "SF Depot")
    usd = create_security!(name: "Kestrel Test Co", ticker: "KTC", currency: "USD")
    eur = create_security!(name: "Heron Test AG", ticker: "HTA", currency: "EUR")

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "USD",
          date: ~D[2026-04-01],
          rate: "1.10",
          source: "manual"
        }
      ])

    %{world: world, usd: usd, eur: eur}
  end

  defp open(conn) do
    {:ok, view, _html} = live(conn, "/transactions")
    view |> element("#open-booking") |> render_click()
    view
  end

  defp form_params(w, security, overrides) do
    Map.merge(
      %{
        "type" => "buy",
        "date" => "2026-04-01",
        "securities_account_id" => to_string(w.depot.id),
        "security_id" => to_string(security.id),
        "quantity" => "10",
        "price" => "200",
        "fees" => "0",
        "taxes" => "0",
        "notes" => ""
      },
      overrides
    )
  end

  defp change(view, params, target) do
    view
    |> element("#transaction-form")
    |> render_change(%{"_target" => ["transaction", target], "transaction" => params})
  end

  defp input_value(view, name) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(~s(#transaction-form input[name="transaction[#{name}]"]))
    |> Floki.attribute("value")
    |> List.first()
  end

  # User story (#395 rescoped, pick F3-A of board 03-settlement-inputs):
  # As the operator buying a USD security through a EUR depot,
  # I want the booking form to ask for the settlement in EUR,
  # so that the trade is booked in the security's currency with its cash leg
  # in the account's — instead of the form booking the USD price as euros.
  #
  # Acceptance criteria:
  # - The fieldset "Settlement in EUR" appears when the security's currency
  #   differs from the depot's cash account, and only then.
  # - It is prefilled from the stored exchange rates on or before the booking
  #   date and says so; amount and rate derive each other as either is typed,
  #   and a changed quantity or price re-derives the amount from the rate.
  # - Saved, the booking is in the security's currency with its security
  #   amount, the settlement amount, the rate the two amounts imply, and a
  #   cash amount that meets the settlement guard: plus fees and taxes on a
  #   buy, less them on a sell.
  # - The fieldset states the guard in one sentence, so a 422 never surprises.
  test "a cross-currency buy asks for its settlement and books both legs",
       %{conn: conn, world: w, usd: usd} do
    view = open(conn)
    change(view, form_params(w, usd, %{}), "security_id")

    assert has_element?(view, "#settlement-fieldset legend", "Settlement in EUR")
    assert has_element?(view, "#settlement-fieldset", "USD")
    assert has_element?(view, "#settlement-fieldset", "stored exchange rates")
    assert has_element?(view, "#settlement-fieldset", "fees and taxes")
    assert input_value(view, "settlement_fx_rate") == "0.909091"
    assert input_value(view, "settlement_amount") == "1818.18"

    # Either figure derives the other.
    change(view, form_params(w, usd, %{"settlement_amount" => "1800"}), "settlement_amount")
    assert input_value(view, "settlement_fx_rate") == "0.9"

    change(
      view,
      form_params(w, usd, %{"settlement_amount" => "1800", "settlement_fx_rate" => "0,92"}),
      "settlement_fx_rate"
    )

    assert input_value(view, "settlement_amount") == "1840.00"

    change(
      view,
      form_params(w, usd, %{
        "quantity" => "20",
        "settlement_amount" => "1840.00",
        "settlement_fx_rate" => "0.92"
      }),
      "quantity"
    )

    assert input_value(view, "settlement_amount") == "3680.00"

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "fees" => "4,90",
          "settlement_amount" => "1818.18",
          "settlement_fx_rate" => "0.909091"
        })
    })

    [tx] = Repo.all(Transaction)

    # The history shows the cash amount in the currency it moved in — the
    # account's — never labelled with the security's (closing act, UAT).
    amount = view |> element("#transaction-list [data-role=amount]") |> render()
    assert amount =~ "EUR"
    refute amount =~ "USD"
    assert view |> element(".summary-type[data-type=buy]") |> render() =~ "EUR"

    assert tx.currency_code == "USD"
    assert Decimal.equal?(tx.price, Decimal.new("200"))
    assert Decimal.equal?(tx.security_amount, Decimal.new("2000"))
    assert Decimal.equal?(tx.settlement_amount, Decimal.new("1818.18"))
    assert Decimal.equal?(tx.gross_amount, Decimal.new("1823.08"))
    assert Decimal.equal?(tx.settlement_fx_rate, Decimal.new("0.90909"))

    # A sell's cash is the settlement less fees and taxes.
    view |> element("#open-booking") |> render_click()

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "type" => "sell",
          "quantity" => "4",
          "price" => "210",
          "fees" => "2",
          "taxes" => "3.50",
          "settlement_amount" => "763.64"
        })
    })

    sell = Repo.get_by!(Transaction, type: "sell")
    assert Decimal.equal?(sell.security_amount, Decimal.new("840"))
    assert Decimal.equal?(sell.gross_amount, Decimal.new("758.14"))
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want the rate the form derives from a typed amount, and the amount it
  # derives from a typed rate, held against the booking the agent reads
  # after the save,
  # so that the figure the form shows before the save and the stored
  # booking cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry rows `settlement_form.ex ratio/2` and
  # `product/2` in page_figures_have_a_twin_test.exs):
  # - Period: none; the booking of 2026-04-01 as saved.
  # - 10 × 210.50 USD with 1,913.64 EUR typed: the form's rate, 0.909093,
  #   equals the saved booking's settlement_fx_rate (GET
  #   /api/v1/transactions/:id), which the ledger derives from the two
  #   amounts at its six places.
  # - The same trade with 0.9137 typed: the form's amount, 1,923.34, equals
  #   the saved booking's settlement_amount.
  test "the typed amount's rate and the typed rate's amount are the saved booking's",
       %{conn: conn, world: w, usd: usd} do
    trade = %{"quantity" => "10", "price" => "210.50"}

    saved = fn view, params ->
      before = Repo.all(Transaction) |> Enum.map(& &1.id)

      view
      |> element("#transaction-form")
      |> render_submit(%{"transaction" => form_params(w, usd, Map.merge(trade, params))})

      [tx] = Repo.all(Transaction) |> Enum.reject(&(&1.id in before))

      conn
      |> recycle()
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/transactions/#{tx.id}")
      |> json_response(200)
      |> Map.fetch!("data")
    end

    view = open(conn)
    change(view, form_params(w, usd, trade), "security_id")
    typed_amount = %{"settlement_amount" => "1913.64"}
    change(view, form_params(w, usd, Map.merge(trade, typed_amount)), "settlement_amount")
    rate = input_value(view, "settlement_fx_rate")

    booking = saved.(view, Map.put(typed_amount, "settlement_fx_rate", rate))

    assert rate == "0.909093"
    assert Decimal.equal?(Decimal.new(rate), Decimal.new(booking["settlement_fx_rate"]))

    view |> element("#open-booking") |> render_click()
    change(view, form_params(w, usd, trade), "security_id")
    typed_rate = %{"settlement_fx_rate" => "0.9137"}
    change(view, form_params(w, usd, Map.merge(trade, typed_rate)), "settlement_fx_rate")
    amount = input_value(view, "settlement_amount")

    booking = saved.(view, Map.put(typed_rate, "settlement_amount", amount))

    assert amount == "1923.34"
    assert Decimal.equal?(Decimal.new(amount), Decimal.new(booking["settlement_amount"]))
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want the rate and the amount the form prefills held against the
  # stored exchange rate the agent reads,
  # so that the suggestion the form makes and the rate it names as its
  # source cannot drift apart unnoticed.
  #
  # Acceptance criteria (the registry row `settlement_form.ex prefill/3` in
  # page_figures_have_a_twin_test.exs):
  # - Period: the stored rate on or before the booking day, 2026-04-01
  #   (GET /api/v1/exchange_rates: 1 EUR = 1.10 USD, so one USD is
  #   1 / 1.10 EUR).
  # - The prefilled rate equals 1 / 1.10 at the form's six places,
  #   0.909091; the prefilled amount equals the security amount × that
  #   rate, at the cent: 2,000 USD reads 1,818.18 EUR.
  #
  # Findings (recorded with P3's report; the row says so):
  # - S2: the amount multiplies the rate already rounded to six places, so
  #   it parts from the stored rate's own conversion once the trade is
  #   large: 100,000 USD prefills 90,909.10 EUR, where 100,000 / 1.10 is
  #   90,909.09. The assertions state both as they stand.
  # - S3: saved as prefilled, the booking stores the rate its two amounts
  #   imply, 1,818.18 / 2,000 = 0.909090, not the 0.909091 the field
  #   showed; the drawer reopens with 0.90909 (ADR-0015: the rate is not
  #   sent, the ledger derives it). The help says "suggested", not that the
  #   saved rate follows from the amounts.
  test "the prefilled rate and amount are the stored exchange rate's",
       %{conn: conn, world: w, usd: usd} do
    [stored] =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/exchange_rates")
      |> json_response(200)
      |> Map.fetch!("data")
      |> Enum.filter(&(&1["quote_currency"] == "USD" and &1["date"] <= "2026-04-01"))

    eur_per_usd = Decimal.div(Decimal.new(1), Decimal.new(stored["rate"]))
    twin_rate = Decimal.round(eur_per_usd, 6)

    view = open(conn)
    change(view, form_params(w, usd, %{}), "security_id")

    assert Decimal.equal?(Decimal.new(input_value(view, "settlement_fx_rate")), twin_rate)

    assert Decimal.equal?(
             Decimal.new(input_value(view, "settlement_amount")),
             Decimal.round(Decimal.mult(Decimal.new("2000"), twin_rate), 2)
           )

    assert input_value(view, "settlement_amount") == "1818.18"

    # S2, as it stands: the rounded rate times a large trade.
    # The pair re-chosen prefills afresh (prefill/3, not the quantity's
    # re-derivation through product/2, which multiplies the same field).
    large = %{"quantity" => "1000", "price" => "100"}
    change(view, form_params(w, usd, large), "security_id")

    assert input_value(view, "settlement_amount") == "90909.10"

    assert Decimal.equal?(
             Decimal.round(Decimal.mult(Decimal.new("100000"), twin_rate), 2),
             Decimal.new("90909.10")
           )

    assert Decimal.equal?(
             Decimal.round(Decimal.mult(Decimal.new("100000"), eur_per_usd), 2),
             Decimal.new("90909.09")
           )

    # S3, as it stands: saved as prefilled, the booking keeps the rate its
    # amounts imply.
    change(view, form_params(w, usd, %{}), "security_id")

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "settlement_amount" => input_value(view, "settlement_amount"),
          "settlement_fx_rate" => input_value(view, "settlement_fx_rate")
        })
    })

    [tx] = Repo.all(Transaction)

    booking =
      conn
      |> recycle()
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")
      |> get("/api/v1/transactions/#{tx.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert Decimal.equal?(Decimal.new(booking["settlement_amount"]), Decimal.new("1818.18"))
    assert Decimal.equal?(Decimal.new(booking["settlement_fx_rate"]), Decimal.new("0.909090"))
    refute Decimal.equal?(Decimal.new(booking["settlement_fx_rate"]), twin_rate)
  end

  # User story (Sprint 19 PR γ U3, the sweep):
  # As a German-speaking operator booking a cross-currency buy,
  # I want the sentence that says where the rate came from to name the day
  # as DD.MM.YYYY,
  # so that the hint reads its date as the history does, while the date
  # field above it keeps the ISO I type.
  #
  # Acceptance criteria:
  # - The hint reads "… am oder vor dem 01.04.2026 …" for a date field of
  #   "2026-04-01".
  # - The date field keeps "2026-04-01".
  # - English keeps ISO, with non-breaking hyphens, so it never breaks.
  test "the settlement hint names the booking day in the page's language",
       %{conn: conn, world: w, usd: usd} do
    {:ok, view, _html} = live(conn, "/transactions?locale=de")
    view |> element("#open-booking") |> render_click()
    change(view, form_params(w, usd, %{}), "security_id")

    hint =
      view
      |> element("#settlement-fieldset")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()

    assert hint =~ "01.04.2026"
    refute hint =~ ~r/2026.04.01/u
    assert input_value(view, "date") == "2026-04-01"

    # A date field that does not read as a date yet (U3 review, finding 6)
    # is said as typed, its hyphens kept whole.
    change(view, form_params(w, usd, %{"date" => "2026-04"}), "date")

    assert has_element?(
             view,
             "#settlement-fieldset",
             "Kein gespeicherter Wechselkurs am oder vor dem 2026‑04 —"
           )

    view = open(conn)
    change(view, form_params(w, usd, %{}), "security_id")
    assert has_element?(view, "#settlement-fieldset", "2026‑04‑01")
  end

  test "a same-currency booking shows no settlement fieldset", %{conn: conn, world: w, eur: eur} do
    view = open(conn)
    change(view, form_params(w, eur, %{}), "security_id")

    refute has_element?(view, "#settlement-fieldset")

    view
    |> element("#transaction-form")
    |> render_submit(%{"transaction" => form_params(w, eur, %{})})

    [tx] = Repo.all(Transaction)
    assert tx.currency_code == "EUR"
    assert is_nil(tx.settlement_amount)
  end

  test "without a stored rate the fieldset asks for the statement's figure",
       %{conn: conn, world: w, usd: usd} do
    view = open(conn)
    params = form_params(w, usd, %{"date" => "2026-03-01"})
    change(view, params, "date")

    assert has_element?(view, "#settlement-fieldset", "No stored exchange rate")
    assert input_value(view, "settlement_amount") in [nil, ""]

    html = view |> element("#transaction-form") |> render_submit(%{"transaction" => params})

    assert Repo.all(Transaction) == []
    assert html =~ ~s(id="tx-error-settlement_amount")
  end

  test "editing a cross-currency booking opens with its settlement",
       %{conn: conn, world: w, usd: usd} do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-01],
        quantity: "10",
        price: "200",
        currency_code: "USD",
        security_amount: "2000",
        settlement_amount: "1818.18",
        gross_amount: "1818.18"
      })

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})

    assert has_element?(view, "#settlement-fieldset")
    assert input_value(view, "settlement_amount") == "1818.18"
    assert input_value(view, "settlement_fx_rate") == "0.90909"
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
       %{conn: conn, world: w, usd: usd} do
    gbp = add_depot(w.portfolio, cash_name: "SF GBP", depot_name: "SF 2", cash_currency: "GBP")
    euro = add_depot(w.portfolio, cash_name: "SF EUR 2", depot_name: "SF 3")

    tx =
      cross_trade!(w, usd,
        quantity: "10",
        price: "200",
        settled: "1818.18",
        gross: "1818.18",
        date: ~D[2026-04-01]
      )

    stored = Repo.get!(Transaction, tx.id)

    to_depot = fn view, depot, fields ->
      depot = %{"securities_account_id" => to_string(depot.id)}
      form(view, "#transaction-form", %{"transaction" => Map.merge(depot, fields)})
    end

    choose = fn view, depot ->
      view
      |> to_depot.(depot, %{})
      |> render_change(%{"_target" => ["transaction", "securities_account_id"]})
    end

    edit = fn ->
      {:ok, view, _html} = live(conn, "/transactions")
      render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})
      view
    end

    view = edit.()
    choose.(view, gbp.depot)

    assert has_element?(view, "#settlement-fieldset legend", "Settlement in GBP")
    assert input_value(view, "settlement_amount") in [nil, ""]
    assert input_value(view, "settlement_fx_rate") in [nil, ""]

    for unanswered <- [view, edit.()] do
      unanswered |> to_depot.(gbp.depot, %{}) |> render_submit()
      assert has_element?(unanswered, "#tx-error-settlement_amount")
      assert Repo.get!(Transaction, tx.id) == stored
    end

    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "GBP",
          date: ~D[2026-04-01],
          rate: "0.85",
          source: "manual"
        }
      ])

    view = edit.()
    choose.(view, gbp.depot)
    assert input_value(view, "settlement_amount") == "1545.45"
    assert has_element?(view, "#settlement-help", "Rate suggested from the stored exchange rates")

    view = edit.()
    choose.(view, euro.depot)
    assert input_value(view, "settlement_amount") == "1818.18"

    choose.(view, gbp.depot)

    view
    |> to_depot.(gbp.depot, %{"settlement_amount" => "1540.00"})
    |> render_submit()

    refute has_element?(view, "#booking-drawer")
    saved = Repo.get!(Transaction, tx.id)
    assert saved.cash_account_id == gbp.cash.id
    assert Decimal.equal?(saved.settlement_amount, Decimal.new("1540.00"))
    assert Decimal.equal?(saved.gross_amount, Decimal.new("1540.00"))
    assert Decimal.equal?(saved.settlement_fx_rate, Decimal.new("0.77"))
  end

  # User story (#395, the importer's account-currency form):
  # As the operator correcting the note of an imported USD trade,
  # I want the edit to leave its figures alone,
  # so that a row the importer booked in the account's currency (price in
  # EUR, its settlement legs stored) is not re-read as a USD booking.
  #
  # Acceptance criteria:
  # - Such a row opens without the settlement fieldset, its currency line
  #   naming the account's currency.
  # - Saving a note keeps its currency, price and settlement legs.
  test "an imported account-currency row edits as it was booked",
       %{conn: conn, world: w, usd: usd} do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-01],
        quantity: "10",
        price: "181.818",
        currency_code: "EUR",
        security_amount: "2000",
        settlement_amount: "1818.18",
        gross_amount: "1818.18"
      })

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})

    refute has_element?(view, "#settlement-fieldset")
    assert has_element?(view, ~s([data-role="derived-currency"]), "EUR")

    form =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("#transaction-form input, #transaction-form select option[selected]")

    assert Floki.attribute(form, ~s(input[name="transaction[settlement_mode]"]), "value") ==
             ["account"]

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "price" => "181.818",
          "notes" => "re-read",
          "settlement_mode" => "account"
        })
    })

    saved = Repo.get!(Transaction, tx.id)
    assert saved.notes == "re-read"
    assert saved.currency_code == "EUR"
    assert Decimal.equal?(saved.price, Decimal.new("181.818"))
    assert Decimal.equal?(saved.settlement_amount, Decimal.new("1818.18"))
    assert Decimal.equal?(saved.security_amount, Decimal.new("2000"))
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
  test "an imported account-currency row moves only to a depot in its currency",
       %{conn: conn, world: w, usd: usd} do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-01],
        quantity: "10",
        price: "181.818",
        currency_code: "EUR",
        security_amount: "2000",
        settlement_amount: "1818.18",
        gross_amount: "1818.18"
      })

    stored = Repo.get!(Transaction, tx.id)

    save_on = fn currency ->
      depot =
        add_depot(w.portfolio,
          cash_name: "SF Move #{currency}",
          depot_name: "SF Move Depot #{currency}",
          cash_currency: currency
        )

      {:ok, view, _html} = live(conn, "/transactions")
      render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})
      chosen = %{"transaction" => %{"securities_account_id" => to_string(depot.depot.id)}}

      view
      |> form("#transaction-form", chosen)
      |> render_change(%{"_target" => ["transaction", "securities_account_id"]})

      assert has_element?(view, ~s([data-role="derived-currency"]), "Currency: EUR")
      view |> form("#transaction-form", chosen) |> render_submit()
      {view, depot}
    end

    for {currency, refusal} <- [
          {"GBP", "must be USD (the security's currency) or GBP (the cash account's)"},
          {"USD", "must be USD (the currency of the security and of its cash account)"}
        ] do
      {view, _depot} = save_on.(currency)
      assert has_element?(view, "#booking-drawer")
      assert view |> render() |> String.replace("&#39;", "'") =~ refusal
      assert Repo.get!(Transaction, tx.id) == stored
    end

    {view, euro} = save_on.("EUR")
    refute has_element?(view, "#booking-drawer")

    moved = Repo.get!(Transaction, tx.id)
    assert moved.securities_account_id == euro.depot.id
    assert moved.cash_account_id == euro.cash.id

    for field <- [
          :currency_code,
          :quantity,
          :price,
          :gross_amount,
          :settlement_amount,
          :security_amount,
          :settlement_fx_rate
        ],
        do: assert(Map.fetch!(moved, field) == Map.fetch!(stored, field))
  end

  # Acceptance criteria (closing act, correctness and edge-case hunters —
  # risk-tier: each of these moved money without a word):
  # - Typing the settlement amount before quantity and price does not crash
  #   the page.
  # - The figure the operator typed last is kept: after the amount, a changed
  #   quantity or price re-derives the rate, never the amount; a note, fees
  #   or a date re-derive nothing (the amount used to move by a cent on every
  #   keystroke).
  test "the typed settlement amount is kept, and typing it first does not crash",
       %{conn: conn, world: w, usd: usd} do
    view = open(conn)

    blank =
      form_params(w, usd, %{"quantity" => "", "price" => "", "settlement_amount" => "1818.18"})

    change(view, blank, "settlement_amount")
    assert input_value(view, "settlement_amount") == "1818.18"

    typed = form_params(w, usd, %{"settlement_amount" => "1818.18"})
    change(view, typed, "price")
    assert input_value(view, "settlement_amount") == "1818.18"
    assert input_value(view, "settlement_fx_rate") == "0.90909"

    for target <- ["notes", "fees", "date"] do
      change(
        view,
        Map.merge(typed, %{
          "settlement_fx_rate" => "0.90909",
          "notes" => "Broker 42",
          "fees" => "4,90"
        }),
        target
      )

      assert input_value(view, "settlement_amount") == "1818.18", "#{target} moved the amount"
    end
  end

  # Acceptance criteria (closing act, edge-case hunter — risk-tier): an edit
  # that turns a cross-currency booking into a same-currency one leaves no
  # settlement legs and no stale cash amount behind; the cash follows the new
  # quantity, price and fees.
  test "leaving the cross-currency pair clears the settlement legs",
       %{conn: conn, world: w, usd: usd, eur: eur} do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-01],
        quantity: "10",
        price: "200",
        fees: "1",
        currency_code: "USD",
        security_amount: "2000",
        settlement_amount: "1818.18",
        gross_amount: "1819.18"
      })

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, eur, %{
          "quantity" => "5",
          "price" => "10",
          "fees" => "1",
          "settlement_mode" => "security"
        })
    })

    saved = Repo.get!(Transaction, tx.id)
    assert saved.currency_code == "EUR"
    assert is_nil(saved.settlement_amount)
    assert is_nil(saved.security_amount)
    assert is_nil(saved.settlement_fx_rate)
    assert is_nil(saved.gross_amount)
  end

  # Acceptance criteria (closing act, edge-case hunter): an imported row in
  # the account-currency form can have its fees corrected in the form — its
  # cash amount follows its stored settlement, so the guard holds.
  test "an imported account-currency row's fees can be corrected",
       %{conn: conn, world: w, usd: usd} do
    {:ok, tx} =
      Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
        portfolio_id: w.portfolio.id,
        securities_account_id: w.depot.id,
        cash_account_id: w.cash.id,
        security_id: usd.id,
        type: "buy",
        date: ~D[2026-04-01],
        quantity: "10",
        price: "181.818",
        fees: "1",
        currency_code: "EUR",
        security_amount: "2000",
        settlement_amount: "1818.18",
        gross_amount: "1819.18"
      })

    {:ok, view, _html} = live(conn, "/transactions")
    render_click(view, "edit_transaction", %{"id" => to_string(tx.id)})

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "price" => "181.818",
          "fees" => "2",
          "settlement_mode" => "account",
          "settlement_amount" => "1818.18"
        })
    })

    saved = Repo.get!(Transaction, tx.id)
    assert Decimal.equal?(saved.fees, Decimal.new("2"))
    assert Decimal.equal?(saved.gross_amount, Decimal.new("1820.18"))
    assert Decimal.equal?(saved.settlement_amount, Decimal.new("1818.18"))
  end

  # Acceptance criteria (closing act, edge-case hunter):
  # - A cross-currency buy at price 0 (a spin-off, a free allotment) books:
  #   no cash moves, so there is no cash amount to record.
  # - A sale whose fees and taxes exceed its settlement is refused on the
  #   settlement field the form shows, not on a field it does not have.
  test "a zero-price buy books, and a sale netting below zero is named",
       %{conn: conn, world: w, usd: usd} do
    view = open(conn)

    view
    |> element("#transaction-form")
    |> render_submit(%{
      "transaction" =>
        form_params(w, usd, %{
          "price" => "0",
          "settlement_amount" => "0",
          "settlement_fx_rate" => "0.909091"
        })
    })

    assert [free] = Repo.all(Transaction)
    assert Decimal.equal?(free.price, Decimal.new("0"))
    assert is_nil(free.gross_amount)

    view |> element("#open-booking") |> render_click()

    html =
      view
      |> element("#transaction-form")
      |> render_submit(%{
        "transaction" =>
          form_params(w, usd, %{
            "type" => "sell",
            "quantity" => "1",
            "price" => "5",
            "fees" => "9,90",
            "settlement_amount" => "4,55"
          })
      })

    assert html =~ ~s(id="tx-error-settlement_amount")
    assert length(Repo.all(Transaction)) == 1
  end
end
