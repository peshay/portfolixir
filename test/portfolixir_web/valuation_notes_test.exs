defmodule PortfolixirWeb.ValuationNotesTest do
  # The names a valuation leaves out of its totals, built from literal
  # valuations without a page. Where the note stands under the Overview's
  # total, in which words it opens and at which size, is
  # test/portfolixir_web/live/dashboard_total_excluded_test.exs; which row a
  # valuation leaves out test/portfolixir/portfolios/valuation_test.exs.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.ValuationNotes

  # A cash account and a held position as a valuation carries them: the
  # account with no rate to EUR, the position with no price.
  defp account(name, balance, changes \\ %{}) do
    Map.merge(
      %{
        name: name,
        balance: Decimal.new(balance),
        currency: "USD",
        valued: false,
        liquidity_role: "free_cash"
      },
      changes
    )
  end

  defp position(id, name, changes \\ %{}) do
    Map.merge(
      %{
        security_id: id,
        security_name: name,
        valued: false,
        unvalued_reason: :no_price,
        latest_price: nil,
        price_currency: nil,
        retired: false
      },
      changes
    )
  end

  defp priced(price),
    do: %{unvalued_reason: :missing_fx, latest_price: Decimal.new(price), price_currency: "USD"}

  defp valuation(accounts, positions \\ []),
    do: %{base_currency: "EUR", cash_balances: accounts, positions: positions}

  # The note's counts and its groups, in `locale`.
  defp note(valuation, locale, twin_ids \\ %{}) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      {ValuationNotes.excluded_counts(valuation),
       ValuationNotes.excluded_groups(valuation, twin_ids)}
    end)
  end

  # User story (#1081, D-3; UX-DR25; #406):
  # As a reader of the Overview's total,
  # I want each cash account and held position it leaves out named under it,
  # grouped by why it is out, with the amount or the price I know it by,
  # so that a figure that is right by its own rules is not wrong by mine.
  #
  # Acceptance criteria:
  # - The groups follow in order: cash accounts with no rate, positions with
  #   no price, positions with a price but no rate; each opens with its count
  #   and an empty one is absent. The counts alone read in the same order.
  # - An account shows its native balance, a priced position its price, called
  #   one ("Kurs", "price"): under "not in the total" a bare bracket reads as
  #   the amount left out.
  # - An empty account leaves nothing out. A reserve, a credit line and a
  #   retired security are named like any other.
  test "each group names what is left out, in both languages" do
    settlement = account("USD Settlement", "1850")
    bond = position(1, "Placeholder Anleihe 2031 3,25\u00A0%")
    harbor = position(2, "Harborline Freight", priced("12.40"))

    valued = [
      account("Girokonto", "1000", %{currency: "EUR", valued: true}),
      account("Leer USD", "0")
    ]

    held = position(9, "Lumen Index Fonds", %{valued: true, unvalued_reason: nil})

    rows = [
      {"all three", valuation([settlement | valued], [harbor, held, bond]),
       [
         de:
           {["1 Verrechnungskonto", "1 Position ohne Preis", "1 Position ohne Wechselkurs"],
            [
              "1 Verrechnungskonto ohne Wechselkurs zu EUR — USD Settlement (1.850,00 USD)",
              "1 gehaltene Position ohne Preis — Placeholder Anleihe 2031 3,25\u00A0%",
              "1 gehaltene Position ohne Wechselkurs zu EUR — Harborline Freight (Kurs 12,40 USD)"
            ]},
         en:
           {["1 cash account", "1 position with no price", "1 position with no exchange rate"],
            [
              "1 cash account with no exchange rate to EUR — USD Settlement (1,850.00 USD)",
              "1 held position with no price — Placeholder Anleihe 2031 3,25\u00A0%",
              "1 held position with no exchange rate to EUR — Harborline Freight (price 12.40 USD)"
            ]}
       ]},
      {"a reserve and a credit line",
       valuation([
         account("USD Reserve", "500", %{liquidity_role: "reserve"}),
         account("USD Kreditlinie", "-250", %{liquidity_role: "credit_line"})
       ]),
       [
         de:
           {["2 Verrechnungskonten"],
            [
              "2 Verrechnungskonten ohne Wechselkurs zu EUR — " <>
                "USD Reserve (500,00 USD), USD Kreditlinie (−250,00 USD)"
            ]},
         en:
           {["2 cash accounts"],
            [
              "2 cash accounts with no exchange rate to EUR — " <>
                "USD Reserve (500.00 USD), USD Kreditlinie (−250.00 USD)"
            ]}
       ]},
      {"a retired security beside a held one",
       valuation(valued, [bond, position(3, "Closed Two", %{retired: true})]),
       [
         de:
           {["2 Positionen ohne Preis"],
            [
              "2 gehaltene Positionen ohne Preis — Placeholder Anleihe 2031 3,25\u00A0%, Closed Two"
            ]},
         en:
           {["2 positions with no price"],
            ["2 held positions with no price — Placeholder Anleihe 2031 3,25\u00A0%, Closed Two"]}
       ]},
      {"two with a price and no rate",
       valuation([], [harbor, position(4, "Larkspur Rail", priced("7"))]),
       [
         de:
           {["2 Positionen ohne Wechselkurs"],
            [
              "2 gehaltene Positionen ohne Wechselkurs zu EUR — " <>
                "Harborline Freight (Kurs 12,40 USD), Larkspur Rail (Kurs 7,00 USD)"
            ]},
         en:
           {["2 positions with no exchange rate"],
            [
              "2 held positions with no exchange rate to EUR — " <>
                "Harborline Freight (price 12.40 USD), Larkspur Rail (price 7.00 USD)"
            ]}
       ]},
      {"nothing", valuation(valued, [held]), [de: {[], []}, en: {[], []}]}
    ]

    for {name, valuation, expected} <- rows, {locale, note} <- expected do
      assert {name, locale, note(valuation, "#{locale}")} == {name, locale, note}
    end
  end

  # User story (#1081, board 01 ⑤):
  # As a reader of a total that leaves much out,
  # I want the first six names of a group and how many more there are,
  # so that the note stays short and its count true.
  test "a group names six and then +N, its count staying true" do
    for {left_out, rest} <- [{6, []}, {7, ["+1"]}, {9, ["+3"]}] do
      accounts = for n <- 1..left_out, do: account("Konto #{n}", "#{n}00")
      names = for n <- 1..6, do: "Konto #{n} (#{n}00.00 USD)"

      assert note(valuation(accounts), "en") ==
               {["#{left_out} cash accounts"],
                [
                  "#{left_out} cash accounts with no exchange rate to EUR — " <>
                    Enum.join(names ++ rest, ", ")
                ]}
    end
  end

  # User story (#1081, review round; #1320):
  # As a reader of the note,
  # I want each security left out counted once, however many depots hold it,
  # and two securities that share a name counted as two and told apart,
  # so that the count is the number of securities missing.
  test "a group counts securities, not depots and not names" do
    bond = position(1, "Placeholder Anleihe 2031 3,25\u00A0%")
    twin = position(2, "Placeholder Anleihe 2031 3,25\u00A0%")

    assert note(valuation([], [bond, bond]), "de") ==
             {["1 Position ohne Preis"],
              ["1 gehaltene Position ohne Preis — Placeholder Anleihe 2031 3,25\u00A0%"]}

    assert note(valuation([], [bond, twin, bond]), "de", %{
             1 => {:number, 1},
             2 => {:isin, "DE0000000202"}
           }) ==
             {["2 Positionen ohne Preis"],
              [
                "2 gehaltene Positionen ohne Preis — " <>
                  "Placeholder Anleihe 2031 3,25\u00A0% · Nr. 1, " <>
                  "Placeholder Anleihe 2031 3,25\u00A0% · ISIN DE0000000202"
              ]}
  end

  # User story (#406, owner decision 2026-07-31; #1081 closing act):
  # As a reader of the data note, whose sentence says the position has a
  # price,
  # I want the price in a bare bracket after the name,
  # so that the word does not stand twice.
  test "the data note names a price without calling it one" do
    label = fn position ->
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        ValuationNotes.unvalued_entry_label(position, position.unvalued_reason)
      end)
    end

    assert label.(position(2, "Harborline Freight", priced("12.40"))) ==
             "Harborline Freight (12,40 USD)"

    assert label.(position(1, "Placeholder Anleihe 2031")) == "Placeholder Anleihe 2031"
  end
end
