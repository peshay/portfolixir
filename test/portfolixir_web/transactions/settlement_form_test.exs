defmodule PortfolixirWeb.Transactions.SettlementFormTest do
  # The form's own arithmetic and its hint (ADR-0015; ADR-0036, risk tier).
  # The rate it suggests from the stored ones, and what the page does with
  # all of it, is transaction_settlement_form_test. Every figure is
  # synthetic: a USD security settled in EUR.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [text: 2]

  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.Transactions.SettlementForm

  @pair %{security: "USD", account: "EUR"}

  # 10 at 200 USD.
  @trade %{
    "type" => "buy",
    "date" => "2024-06-11",
    "quantity" => "10",
    "price" => "200",
    "fees" => "0",
    "taxes" => "0"
  }

  # User story:
  # As the operator typing a trade settled in another currency,
  # I want the settlement amount and the rate to follow each other, and the
  # figure I typed last never to move by itself,
  # so that the broker's figure is saved as I read it off the statement.
  #
  # Acceptance criteria:
  # - A typed amount gives the rate, a typed rate the amount; the form then
  #   says which of the two was typed, and nothing but typing the other
  #   changes that.
  # - A changed quantity or price moves the figure that was not typed; a
  #   note, a fee or a date moves neither.
  # - While neither was typed, a note moves nothing; what a changed figure
  #   does to a suggestion is transaction_settlement_form_test, where the
  #   stored rate is.
  # - An amount typed before the quantity and the price stands alone.
  test "the figure typed last stands, the other one follows it" do
    amount = %{"settlement_source" => "amount", "settlement_amount" => "1800.00"}
    rate = %{"settlement_source" => "rate", "settlement_fx_rate" => "0.92"}
    suggested = %{"settlement_source" => "stored", "settlement_fx_rate" => "0.9"}

    # What happened, the form then, the field changed: the amount, the rate and
    # the one the operator typed.
    rows = [
      {"an amount is typed", %{"settlement_amount" => "1800.00"}, "settlement_amount",
       {"1800.00", "0.9", "amount"}},
      {"a rate is typed", %{"settlement_fx_rate" => "0.92"}, "settlement_fx_rate",
       {"1840.00", "0.92", "rate"}},
      {"an amount after the rate", Map.merge(rate, %{"settlement_amount" => "1800.00"}),
       "settlement_amount", {"1800.00", "0.9", "amount"}},
      {"a rate after the amount", Map.merge(amount, %{"settlement_fx_rate" => "0.92"}),
       "settlement_fx_rate", {"1840.00", "0.92", "rate"}},
      {"the quantity after the amount",
       Map.merge(amount, %{"settlement_fx_rate" => "0.9", "quantity" => "20"}), "quantity",
       {"1800.00", "0.45", "amount"}},
      {"the price after the amount",
       Map.merge(amount, %{"settlement_fx_rate" => "0.9", "price" => "180"}), "price",
       {"1800.00", "1", "amount"}},
      {"the quantity after the rate",
       Map.merge(rate, %{"settlement_amount" => "1840.00", "quantity" => "20"}), "quantity",
       {"3680.00", "0.92", "rate"}},
      {"a note after the amount",
       Map.merge(amount, %{"settlement_fx_rate" => "0.8999", "notes" => "Broker 42"}), "notes",
       {"1800.00", "0.8999", "amount"}},
      {"a fee after the amount",
       Map.merge(amount, %{"settlement_fx_rate" => "0.8999", "fees" => "4.90"}), "fees",
       {"1800.00", "0.8999", "amount"}},
      {"the date after the rate",
       Map.merge(rate, %{"settlement_amount" => "1840.01", "date" => "2024-06-12"}), "date",
       {"1840.01", "0.92", "rate"}},
      {"a note after a suggestion",
       Map.merge(suggested, %{"settlement_amount" => "1800.01", "notes" => "n"}), "notes",
       {"1800.01", "0.9", "stored"}},
      {"the amount before the quantity and the price",
       %{"quantity" => "", "price" => "", "settlement_amount" => "1800.00"}, "settlement_amount",
       {"1800.00", nil, "amount"}},
      {"the amount of a trade worth nothing", %{"price" => "0", "settlement_amount" => "5"},
       "settlement_amount", {"5", nil, "amount"}}
    ]

    derived =
      for {name, form, target, _figures} <- rows do
        form = @trade |> Map.merge(form) |> SettlementForm.derive(target, @pair)
        {name, {form["settlement_amount"], form["settlement_fx_rate"], form["settlement_source"]}}
      end

    assert derived == for({name, _form, _target, figures} <- rows, do: {name, figures})
  end

  # User story:
  # As the operator saving a trade settled in another currency,
  # I want the cash worked out from the settlement, the fees and the taxes,
  # so that the form never sends a booking the ledger refuses.
  #
  # Acceptance criteria:
  # - A buy's cash is the settlement plus fees and taxes, a sale's the
  #   settlement less them; the rate is left to the ledger.
  # - A buy at price 0 (a spin-off, a free allotment) moves no cash and
  #   states the rate, which no amounts give.
  # - A sale whose costs exceed its settlement, and a trade without one, are
  #   refused on the settlement amount, the field the form shows.
  # - A booking in the account's currency sends the cash and the settlement
  #   its fields state (ADR-0053, second amendment of 2026-12-24).
  # - A booking that left the pair sends its settlement and its cash empty.
  test "a save sends the cash the settlement gives" do
    fields = ~w(currency_code security_amount settlement_amount settlement_fx_rate gross_amount)
    dollars = %{"currency_code" => "USD", "security_amount" => "2000"}
    settled = Map.merge(dollars, %{"settlement_amount" => "1818.18", "settlement_fx_rate" => nil})

    # The form and the pair; the settlement and the cash sent, a field left out
    # where it is not sent, or the reason on the settlement amount.
    rows = [
      {"a buy", %{"fees" => "4.90", "taxes" => "0.10", "settlement_amount" => "1818.18"}, @pair,
       Map.put(settled, "gross_amount", "1823.18")},
      {"a sale",
       %{"type" => "sell", "fees" => "2", "taxes" => "3.50", "settlement_amount" => "1818.18"},
       @pair, Map.put(settled, "gross_amount", "1812.68")},
      {"a free allotment",
       %{"price" => "0", "settlement_amount" => "0", "settlement_fx_rate" => "0.909091"}, @pair,
       %{
         "currency_code" => "USD",
         "security_amount" => "0",
         "settlement_amount" => "0",
         "settlement_fx_rate" => "0.909091",
         "gross_amount" => nil
       }},
      {"a sale whose costs exceed its settlement",
       %{"type" => "sell", "price" => "1", "fees" => "9.90", "settlement_amount" => "9.09"},
       @pair, "is less than the fees and taxes of this sale"},
      {"a trade without a settlement", %{"settlement_amount" => ""}, @pair,
       "is required when the security and the cash account differ in currency"},
      {"a booking in the account's currency",
       %{
         "settlement_mode" => "account",
         "fees" => "2",
         "gross_amount" => "1820.18",
         "settlement_amount" => "1818.18",
         "security_amount" => "2000"
       }, nil,
       %{
         "gross_amount" => "1820.18",
         "settlement_amount" => "1818.18",
         "security_amount" => "2000"
       }},
      {"a booking that left the pair",
       %{"settlement_mode" => "security", "settlement_amount" => "1818.18"}, nil,
       %{
         "security_amount" => nil,
         "settlement_amount" => nil,
         "settlement_fx_rate" => nil,
         "gross_amount" => nil
       }}
    ]

    prepared =
      for {name, form, pair, _sent} <- rows do
        case SettlementForm.prepare(Map.merge(@trade, form), pair) do
          {:ok, params} ->
            refute Enum.any?(~w(settlement_mode settlement_source), &Map.has_key?(params, &1)),
                   name

            {name, Map.take(params, fields)}

          {:error, %{"settlement_amount" => message} = errors} when map_size(errors) == 1 ->
            {name, message}
        end
      end

    assert prepared == for({name, _form, _pair, sent} <- rows, do: {name, sent})
  end

  # The trade above as it is stored: 2,000.00 USD = 1,818.18 EUR.
  @opened %{
    pair: @pair,
    type: "buy",
    quantity: Decimal.new("10"),
    price: Decimal.new("200"),
    fees: Decimal.new("0"),
    taxes: Decimal.new("0"),
    settlement_amount: Decimal.new("1818.18"),
    security_amount: Decimal.new("2000"),
    settlement_fx_rate: Decimal.new("0.909091"),
    at: %{settlement_amount: Decimal.new("1818.18"), security_amount: Decimal.new("2000")},
    stored: %{
      settlement_amount: {Decimal.new("1818.18"), "EUR"},
      security_amount: {Decimal.new("2000"), "USD"},
      gross_amount: {Decimal.new("1818.18"), "EUR"},
      settlement_fx_rate: Decimal.new("0.909091")
    },
    cash_misses?: false
  }

  # User story (ADR-0053, third amendment of 2026-12-24; ADR-0015, #1698):
  # As the operator correcting a stored trade priced in its security's
  # currency,
  # I want both sides of its settlement to follow its figures at the
  # booking's own rate until I type one,
  # so that the form fills in the settlement of the trade as I corrected it.
  #
  # Acceptance criteria:
  # - A changed quantity or price fills in both amounts and the rate they
  #   give; the stored figures put the stored three back, whatever the rate
  #   the two amounts give to the last digit.
  # - Typed euros or a typed rate stand, and the dollars follow the figures.
  # - Typed dollars move the rate, or the euros where a rate is typed. They
  #   are the trade's, not a settlement I typed: the next quantity or price
  #   works both amounts out anew, at the rate that stood before them.
  # - An emptied rate is the booking's own again, but for euros I typed.
  # - A note, a fee, a side and a date move nothing.
  test "a stored trade's settlement follows its figures at its own rate" do
    own = SettlementForm.opened_form(@opened)
    typed = &Map.merge(own, Map.put(&1, "settlement_source", &2))
    five = {"909.09", "1000.00", "0.90909", "own"}

    rows = [
      {"it opens", own, nil, {"1818.18", "2000.00", "0.909091", "own"}},
      {"the quantity", Map.put(own, "quantity", "5"), "quantity", five},
      {"the price", Map.put(own, "price", "100"), "price", five},
      {"the quantity back", Map.put(own, "settlement_amount", "909.09"), "quantity",
       {"1818.18", "2000.00", "0.909091", "own"}},
      {"a price that does not read", Map.put(own, "price", "abc"), "price",
       {"1818.18", nil, "0.909091", "own"}},
      {"a note", Map.put(own, "notes", "Broker 42"), "notes",
       {"1818.18", "2000.00", "0.909091", "own"}},
      {"a side", Map.put(own, "type", "sell"), "type", {"1818.18", "2000.00", "0.909091", "own"}},
      {"a day", Map.put(own, "date", "2024-06-12"), "date",
       {"1818.18", "2000.00", "0.909091", "own"}},
      {"the euros typed", Map.put(own, "settlement_amount", "1900"), "settlement_amount",
       {"1900", "2000.00", "0.95", "amount"}},
      {"the dollars typed", Map.put(own, "security_amount", "2000.04"), "security_amount",
       {"1818.18", "2000.04", "0.909072", "own"}},
      {"the quantity after the dollars",
       Map.merge(own, %{
         "security_amount" => "2000.04",
         "settlement_fx_rate" => "0.909072",
         "quantity" => "5"
       }), "quantity", five},
      {"the dollars after the rate",
       typed.(%{"settlement_fx_rate" => "0.95", "security_amount" => "2000.04"}, "rate"),
       "security_amount", {"1900.04", "2000.04", "0.95", "rate"}},
      {"the dollars after the euros",
       typed.(%{"settlement_amount" => "1900", "security_amount" => "2000.04"}, "amount"),
       "security_amount", {"1900", "2000.04", "0.949981", "amount"}},
      {"no dollars", Map.put(own, "security_amount", ""), "security_amount",
       {"1818.18", nil, "0.909091", "own"}},
      {"the rate emptied", Map.put(own, "settlement_fx_rate", ""), "settlement_fx_rate",
       {"1818.18", "2000.00", "0.909091", "own"}},
      {"a typed rate emptied",
       typed.(%{"settlement_fx_rate" => "", "settlement_amount" => "1900.00"}, "rate"),
       "settlement_fx_rate", {"1818.18", "2000.00", "0.909091", "own"}},
      {"the rate emptied beside typed dollars",
       Map.merge(own, %{"settlement_fx_rate" => "", "security_amount" => "1000"}),
       "settlement_fx_rate", {"909.09", "1000", "0.90909", "own"}},
      {"the rate emptied after the euros",
       typed.(%{"settlement_fx_rate" => "", "settlement_amount" => "1900"}, "amount"),
       "settlement_fx_rate", {"1900", "2000.00", "", "amount"}},
      {"the rate typed", Map.put(own, "settlement_fx_rate", "0.92"), "settlement_fx_rate",
       {"1840.00", "2000.00", "0.92", "rate"}},
      {"the quantity after the euros",
       typed.(%{"settlement_amount" => "950", "quantity" => "5"}, "amount"), "quantity",
       {"950", "1000.00", "0.95", "amount"}},
      {"the quantity after the rate",
       typed.(%{"settlement_fx_rate" => "0.92", "quantity" => "5"}, "rate"), "quantity",
       {"920.00", "1000.00", "0.92", "rate"}}
    ]

    derived =
      for {name, form, target, _figures} <- rows do
        form = @trade |> Map.merge(form) |> SettlementForm.derive(target, @pair, @opened)

        {name,
         {form["settlement_amount"], present(form["security_amount"]), form["settlement_fx_rate"],
          form["settlement_source"]}}
      end

    assert derived == for({name, _form, _target, figures} <- rows, do: {name, figures})
  end

  defp present(""), do: nil
  defp present(value), do: value

  # User story (the same amendment, point 3; #1700):
  # As the operator correcting a trade the cash-mismatch check lists, five
  # shares beside the euros of ten,
  # I want its settlement to follow the rate it stores,
  # so that a quantity put right does not double the euros.
  #
  # Acceptance criteria:
  # - A trade that stores its cash and its rate alone opens with the cash
  #   before its fees and taxes, quantity × price in dollars and that rate.
  # - Quantity 10 gives 1818.18 EUR at 0.90909, not the 3636.36 that the
  #   wrong cash over 1000.00 USD would give, also where the trade stores a
  #   settlement amount and no security amount.
  # - A trade booked at price 0 stores two amounts of nothing and its rate:
  #   the price put right fills in the euros at that rate.
  # - Without a cash, or in one currency, it opens with nothing of the kind.
  test "a stored cash beside a rate opens as a settlement that follows the rate" do
    securities = [%{id: 7, currency_code: "USD"}, %{id: 8, currency_code: "EUR"}]
    accounts = [%{id: 3, currency_code: "EUR"}]

    trade = %Transaction{
      type: "buy",
      security_id: 7,
      cash_account_id: 3,
      currency_code: "USD",
      quantity: Decimal.new("5"),
      price: Decimal.new("200"),
      fees: Decimal.new("5"),
      taxes: Decimal.new("0"),
      gross_amount: Decimal.new("1823.18"),
      settlement_fx_rate: Decimal.new("0.90909")
    }

    opened = SettlementForm.opened(trade, securities, accounts)
    form = Map.merge(@trade, SettlementForm.opened_form(opened))
    shown = &{&1["settlement_amount"], &1["security_amount"], &1["settlement_fx_rate"]}
    assert shown.(form) == {"1818.18", "1000.00", "0.90909"}

    ten = SettlementForm.derive(Map.put(form, "quantity", "10"), "quantity", @pair, opened)
    assert shown.(ten) == {"1818.18", "2000.00", "0.90909"}

    zero = Decimal.new("0")

    for {stored, form} <- [
          {%{settlement_amount: Decimal.new("1818.18")}, %{"quantity" => "10"}},
          {%{gross_amount: nil, price: zero, settlement_amount: zero, security_amount: zero},
           %{"quantity" => "10", "price" => "200"}}
        ] do
      opened = trade |> Map.merge(stored) |> SettlementForm.opened(securities, accounts)
      form = @trade |> Map.merge(SettlementForm.opened_form(opened)) |> Map.merge(form)

      assert shown.(SettlementForm.derive(form, "quantity", @pair, opened)) ==
               {"1818.18", "2000.00", "0.90909"}
    end

    for other <- [%{gross_amount: nil}, %{currency_code: "EUR", security_id: 8}] do
      assert trade |> Map.merge(other) |> SettlementForm.opened(securities, accounts) == nil
    end
  end

  # Acceptance criteria:
  # - The figures and amounts it stores send no amount, a fee sends the cash
  #   alone: a note writes no amount and no rate anew.
  # - Another quantity, amount or currency sends all of them.
  # - An emptied field is named on itself, a sale's costs beyond its
  #   settlement on the settlement.
  # - On a German page too, whose reading takes 974.075 for a figure with
  #   either separator: amounts of three decimals are compared as figures.
  test "a stored trade saved as it is sends no amount" do
    own = SettlementForm.opened_form(@opened)
    fields = ~w(security_amount settlement_amount settlement_fx_rate gross_amount)
    pounds = %{security: "GBP", account: "EUR"}
    required = "is required when the security and the cash account differ in currency"
    all = &%{"settlement_amount" => &1, "security_amount" => &2, "gross_amount" => &3}
    sent = &Map.put(all.(&1, &2, &3), "settlement_fx_rate", nil)

    rows = [
      {"a note", %{"notes" => "checked"}, @pair, %{}},
      {"a fee", %{"fees" => "5"}, @pair, %{"gross_amount" => "1823.18"}},
      {"a side", %{"type" => "sell"}, @pair, %{"gross_amount" => "1818.18"}},
      {"a quantity", Map.merge(%{"quantity" => "5"}, all.("909.09", "1000.00", nil)), @pair,
       sent.("909.09", "1000.00", "909.09")},
      {"the same dollars at another price", %{"quantity" => "5", "price" => "400"}, @pair,
       sent.("1818.18", "2000.00", "1818.18")},
      {"other dollars", %{"security_amount" => "2000.04"}, @pair,
       sent.("1818.18", "2000.04", "1818.18")},
      {"pounds", %{}, pounds, sent.("1818.18", "2000.00", "1818.18")},
      {"no dollars", %{"security_amount" => ""}, @pair, %{"security_amount" => required}},
      {"no amount", %{"security_amount" => "", "settlement_amount" => ""}, @pair,
       %{"security_amount" => required, "settlement_amount" => required}},
      {"a sale below its costs", %{"type" => "sell", "fees" => "1900"}, @pair,
       %{"settlement_amount" => "is less than the fees and taxes of this sale"}}
    ]

    prepared =
      for {name, form, pair, _sent} <- rows do
        form = @trade |> Map.merge(own) |> Map.merge(form)

        case SettlementForm.prepare(form, pair, @opened) do
          {:ok, params} -> {name, Map.take(params, fields)}
          {:error, errors} -> {name, errors}
        end
      end

    assert prepared == for({name, _form, _pair, sent} <- rows, do: {name, sent})

    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    three = %{settlement_amount: Decimal.new("885.522"), security_amount: Decimal.new("974.075")}
    opened = Map.merge(@opened, three)
    form = Map.merge(@trade, SettlementForm.opened_form(opened))
    assert {form["settlement_amount"], form["security_amount"]} == {"885,522", "974,075"}
    assert {:ok, params} = SettlementForm.prepare(form, @pair, opened)
    assert Map.take(params, fields) == %{}
  end

  # User story:
  # As the operator reading where the suggested rate comes from,
  # I want its day as the history writes days in my language, and a date I
  # have not finished as I typed it,
  # so that I can tell which rate it is.
  #
  # Acceptance criteria:
  # - German reads DD.MM.YYYY, English ISO with hyphens that do not break.
  # - Without a stored rate the hint asks for the statement's figure.
  # - Once I typed a figure it names no rate; a stored trade names its own.
  #   How the cash is worked out is said in every case.
  # - Where a save derives the rate, the hint says that it follows from the
  #   two amounts (#1608); a stored trade saved as it is keeps its own, and
  #   a trade worth nothing sends the form's.
  test "the hint names the booking day in the page's language" do
    english =
      "The cash amount is the settlement amount plus fees and taxes on a buy, less them on a sale; fees and taxes are in EUR."

    german =
      "Der Geldbetrag ist beim Kauf der Abrechnungsbetrag plus Gebühren und Steuern, beim Verkauf abzüglich dieser; Gebühren und Steuern sind in EUR."

    rows = [
      {"en", "stored", "2024-06-11",
       "Rate suggested from the stored exchange rates on or before 2024\u201106\u201111. " <>
         "The saved rate follows from the amounts in USD and EUR. " <> english},
      {"de", "stored", "2024-06-11",
       "Kurs aus den gespeicherten Wechselkursen am oder vor dem 11.06.2024 vorgeschlagen. " <>
         "Der gespeicherte Kurs ergibt sich aus den Beträgen in USD und EUR. " <> german},
      {"de", "none", "2024-06",
       "Kein gespeicherter Wechselkurs am oder vor dem 2024\u201106 — Abrechnungsbetrag aus der Abrechnung des Brokers eintragen. " <>
         "Der gespeicherte Kurs ergibt sich aus den Beträgen in USD und EUR. " <> german},
      {"en", "amount", "2024-06-11",
       "The saved rate follows from the amounts in USD and EUR. " <> english},
      {"en", "own", "2024-06-11",
       "The settlement amounts follow this booking's own rate, 0.90909 EUR per USD. " <> english}
    ]

    shown =
      for {locale, source, date, _hint} <- rows do
        Gettext.put_locale(PortfolixirWeb.Gettext, locale)
        form = %{"settlement_source" => source, "date" => date}

        html =
          render_component(&SettlementForm.fieldset/1,
            pair: @pair,
            form: form,
            errors: %{},
            opened: if(source == "own", do: @opened)
          )

        {locale, source, date, text(html, "#settlement-help")}
      end

    assert shown == rows

    Gettext.put_locale(PortfolixirWeb.Gettext, "en")
    nothing = Map.merge(@trade, %{"settlement_source" => "rate", "price" => "0"})
    html = render_component(&SettlementForm.fieldset/1, pair: @pair, form: nothing, errors: %{})
    assert text(html, "#settlement-help") == english
  end
end
