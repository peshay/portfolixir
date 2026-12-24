defmodule PortfolixirWeb.Transactions.SettlementFormTest do
  # The form's own arithmetic and its hint (ADR-0015; ADR-0036, risk tier).
  # The rate it suggests from the stored ones, and what the page does with
  # all of it, is transaction_settlement_form_test. Every figure is
  # synthetic: a USD security settled in EUR.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [text: 2]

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
  # - While neither was typed, the amount follows the suggested rate.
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
      {"the quantity after a suggestion",
       Map.merge(suggested, %{"settlement_amount" => "1800.00", "quantity" => "20"}), "quantity",
       {"3600.00", "0.9", "stored"}},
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

  # User story:
  # As the operator reading where the suggested rate comes from,
  # I want its day as the history writes days in my language, and a date I
  # have not finished as I typed it,
  # so that I can tell which rate it is.
  #
  # Acceptance criteria:
  # - German reads DD.MM.YYYY, English ISO with hyphens that do not break.
  # - Without a stored rate the hint asks for the statement's figure.
  # - Once I typed a figure it names no rate; how the cash is worked out is
  #   said in every case.
  test "the hint names the booking day in the page's language" do
    english =
      "The cash amount is the settlement amount plus fees and taxes on a buy, less them on a sale; fees and taxes are in EUR."

    german =
      "Der Geldbetrag ist beim Kauf der Abrechnungsbetrag plus Gebühren und Steuern, beim Verkauf abzüglich dieser; Gebühren und Steuern sind in EUR."

    rows = [
      {"en", "stored", "2024-06-11",
       "Rate suggested from the stored exchange rates on or before 2024\u201106\u201111. " <>
         english},
      {"de", "stored", "2024-06-11",
       "Kurs aus den gespeicherten Wechselkursen am oder vor dem 11.06.2024 vorgeschlagen. " <>
         german},
      {"de", "none", "2024-06",
       "Kein gespeicherter Wechselkurs am oder vor dem 2024\u201106 — Abrechnungsbetrag aus der Abrechnung des Brokers eintragen. " <>
         german},
      {"en", "amount", "2024-06-11", english}
    ]

    shown =
      for {locale, source, date, _hint} <- rows do
        Gettext.put_locale(PortfolixirWeb.Gettext, locale)
        form = %{"settlement_source" => source, "date" => date}

        html =
          render_component(&SettlementForm.fieldset/1, pair: @pair, form: form, errors: %{})

        {locale, source, date, text(html, "#settlement-help")}
      end

    assert shown == rows
  end
end
