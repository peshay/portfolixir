defmodule PortfolixirWeb.CategoryExcludedNoteTest do
  # The note over the classification tree that names the members left out of
  # "Cost" and "Result" (ADR-0041 §4), drawn from plain members. Which member
  # is left out, why and in what order is
  # test/portfolixir/portfolios/category_result_test; the figures a page hands
  # over and the note's place on it are live/classification_tree_rows_test.
  # Every name and figure is synthetic.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, node!: 2, text: 2, text: 3, texts: 2, texts: 3]

  alias PortfolixirWeb.CategoryExcludedNote

  @platforms 1
  @core 2
  @note "[data-role='category-result-excluded']"
  @lead @note <> " .data-note__text"
  @list @note <> " .data-note__actions details[data-role='category-result-excluded-list']"

  # User story (#1048; pick J10.2 A of board 10, ADR-0041 §1 and §4; #1368):
  # As a local portfolio maintainer with a portfolio outside EUR,
  # I want the note to count the members it leaves out, to say why where one
  # reason holds for all, and to say which of them "Value" counts,
  # so that I know what "Cost" and "Result" add up and what they do not.
  #
  # Acceptance criteria:
  # - Past one member the note states the count, with the currency's reason
  #   only when it is every member's.
  # - It says how many are in "Value": all, some or, saying nothing, none. A
  #   member is in it exactly when the holdings give it a value.
  # - The members sit in a disclosure in the note's actions; the note has no
  #   button of its own.
  # - With nothing left out there is no note, but the status region it
  #   arrives in.
  test "past one member the lead counts them, says why and what Value counts" do
    ashgrove = member("Ashgrove Mining Ltd", costs: [{"250", "USD"}])
    harborline = member("Harborline Freight Inc", costs: [{"1500", "USD"}])
    dormant = member("Brackwater Dormant AG", reason: :no_usable_price)

    for {row, excluded, valued, english, german} <- [
          {"all paid elsewhere, all in Value", [ashgrove, harborline], [ashgrove, harborline],
           "2 positions are not included in “Cost” and “Result” because their cost was not paid in EUR. They are included in “Value”.",
           "2 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr Einstand nicht in EUR bezahlt wurde. Im „Wert“ sind sie enthalten."},
          {"all paid elsewhere, one in Value", [ashgrove, harborline], [ashgrove],
           "2 positions are not included in “Cost” and “Result” because their cost was not paid in EUR. 1 of them is included in “Value”.",
           "2 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr Einstand nicht in EUR bezahlt wurde. 1 davon ist im „Wert“ enthalten."},
          {"two reasons, two in Value", [ashgrove, dormant, harborline], [ashgrove, harborline],
           "3 positions are not included in “Cost” and “Result”. 2 of them are included in “Value”.",
           "3 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten. 2 davon sind im „Wert“ enthalten."},
          {"two reasons, none in Value", [ashgrove, dormant, harborline], [],
           "3 positions are not included in “Cost” and “Result”.",
           "3 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten."}
        ],
        {locale, lead, positions} <- [{"en", english, "positions"}, {"de", german, "Positionen"}] do
      note = note(excluded, locale, valued)

      assert text(note, @lead) == lead, "#{row}, #{locale}"

      assert text(note, @list <> ".perf-table-disclosure > summary") =~
               ~r/^(The|Die) #{length(excluded)} #{positions}$/,
             "#{row}, #{locale}"

      assert texts(note, @list <> " li bdi") == Enum.map(excluded, & &1.security_name), row
      assert texts(note, @note <> " .data-note__body button") == [], row
    end

    assert {"div", _attrs, []} = node!(note([], "en"), "[role='status']")
  end

  # Acceptance criteria (#1048, #1368):
  # - One member is named in the sentence itself, isolated from it, with its
  #   category and its native cost in two decimals, never converted, or its
  #   reason in words; a cost paid in EUR too is said to be not in EUR alone.
  # - A member whose category the tree on screen does not name is named
  #   without one.
  # - It needs no disclosure.
  test "a single member is named with its category and its cost or its reason" do
    harborline = member("Harborline Freight Inc", costs: [{"1500", "USD"}])
    thirds = member("Harborline Freight Inc", costs: [{"1201.333333333", "USD"}])
    both = member("Harborline Freight Inc", costs: [{"1000", "EUR"}, {"1500", "USD"}])
    unnamed = member("Harborline Freight Inc", costs: [{"1500", "USD"}], category_id: 0)
    dormant = member("Brackwater Dormant AG", reason: :no_usable_price, category_id: @core)

    not_eur = "1 position is not included in “Cost” and “Result” because its cost was not paid in"
    nicht = "1 Position ist in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr Einstand nicht"

    for {row, member, valued?, english, german} <- [
          {"in Value", harborline, true,
           "#{not_eur} EUR: Harborline Freight Inc (Plattformen), cost 1,500.00 USD. It is included in “Value”.",
           "#{nicht} in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), Einstand 1.500,00 USD. Im „Wert“ ist sie enthalten."},
          {"without a value", harborline, false,
           "#{not_eur} EUR: Harborline Freight Inc (Plattformen), cost 1,500.00 USD.",
           "#{nicht} in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), Einstand 1.500,00 USD."},
          {"a cost with a remainder", thirds, false,
           "#{not_eur} EUR: Harborline Freight Inc (Plattformen), cost 1,201.33 USD.",
           "#{nicht} in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), Einstand 1.201,33 USD."},
          {"paid in EUR and USD", both, true,
           "#{not_eur} EUR alone: Harborline Freight Inc (Plattformen), cost 1,000.00 EUR + 1,500.00 USD. It is included in “Value”.",
           "#{nicht} nur in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), Einstand 1.000,00 EUR + 1.500,00 USD. Im „Wert“ ist sie enthalten."},
          {"in no category of the tree", unnamed, false,
           "#{not_eur} EUR: Harborline Freight Inc, cost 1,500.00 USD.",
           "#{nicht} in EUR bezahlt wurde: Harborline Freight Inc, Einstand 1.500,00 USD."},
          {"without a price", dormant, false,
           "1 position is not included in “Cost” and “Result”: Brackwater Dormant AG (Kern global), no usable price.",
           "1 Position ist in „Einstand“ und „Ergebnis“ nicht enthalten: Brackwater Dormant AG (Kern global), kein brauchbarer Kurs."}
        ],
        {locale, sentence} <- [{"en", english}, {"de", german}] do
      note = note([member], locale, if(valued?, do: [member], else: []))

      assert text(note, @lead, sep: "") == sentence, "#{row}, #{locale}"
      assert text(note, @lead <> " bdi") == member.security_name, row
      assert texts(note, @note <> " details") == [], row
    end

    # Until the holdings have landed no member is said to be in "Value".
    before = render([harborline], "en", nil)
    assert text(before, @lead, sep: "") =~ ~r/cost 1,500\.00 USD\.$/
  end

  # User story (closing act of Sprint 19 PR α, UAT):
  # As a local portfolio maintainer reading the disclosure under a lead that
  # names no reason, because the members are out for different ones,
  # I want a member out for its cost's currency to say so on its line,
  # so that "cost 1,500.00 USD" beside another member's reason in words does
  # not read as a line with no reason.
  #
  # Acceptance criteria:
  # - A line reads name, category, then the reason in words or the cost with
  #   "not paid in EUR", and "not paid in EUR alone" where EUR is among it.
  # - Under the lead that names the currency for every member it is the cost
  #   alone.
  test "a disclosure line gives the member's category and its cost or its reason" do
    for {row, lead, member, english, german} <- [
          {"no price of any kind", :two_reasons, [reason: :no_usable_price], "no usable price",
           "kein brauchbarer Kurs"},
          {"no price", :two_reasons, [reason: :no_price], "no usable price",
           "kein brauchbarer Kurs"},
          {"no native cost", :two_reasons, [reason: :missing_native_cost],
           "no cost derivable from its bookings", "kein Einstand aus den Buchungen ableitbar"},
          {"no base cost", :two_reasons, [reason: :missing_base_cost],
           "no cost derivable in its portfolio's base currency",
           "kein Einstand in der Basiswährung ihres Portfolios ableitbar"},
          {"no rate", :two_reasons, [reason: :missing_fx], "no stored exchange rate",
           "kein Wechselkurs gespeichert"},
          {"paid in USD", :two_reasons, [costs: [{"1500", "USD"}]],
           "cost 1,500.00 USD, not paid in EUR", "Einstand 1.500,00 USD, nicht in EUR bezahlt"},
          {"paid in EUR and USD", :two_reasons, [costs: [{"1000", "EUR"}, {"1500", "USD"}]],
           "cost 1,000.00 EUR + 1,500.00 USD, not paid in EUR alone",
           "Einstand 1.000,00 EUR + 1.500,00 USD, nicht nur in EUR bezahlt"},
          {"paid in USD, as the lead says", :currency, [costs: [{"1500", "USD"}]],
           "cost 1,500.00 USD", "Einstand 1.500,00 USD"},
          {"paid in EUR and USD, as the lead says", :currency,
           [costs: [{"1000", "EUR"}, {"1500", "USD"}]], "cost 1,000.00 EUR + 1,500.00 USD",
           "Einstand 1.000,00 EUR + 1.500,00 USD"}
        ],
        {locale, cost_or_reason} <- [{"en", english}, {"de", german}] do
      assert cells(line(lead, member, locale)) == ["Umbra Works", "Kern global", cost_or_reason],
             "#{row}, #{locale}"
    end

    unnamed = line(:currency, [costs: [{"1500", "USD"}], category_id: 0], "en")
    assert cells(unnamed) == ["Umbra Works", "", "cost 1,500.00 USD"]
  end

  # User story (closing act of Sprint 19 PR α, screenshots at 390 px):
  # As a local portfolio maintainer reading the disclosure on a phone,
  # I want a cost line to wrap inside the note between its amounts,
  # so that its reason is read whole instead of being cut off at the edge.
  #
  # Acceptance criteria:
  # - What must stay unbroken is a `num` cell: each amount of its own where
  #   the line carries a reason or two amounts, the whole line where it is
  #   one cost alone. A reason in words has none.
  test "a disclosure line wraps between its amounts, never inside one" do
    for {row, lead, member, unbroken} <- [
          {"a cost with its reason", :two_reasons, [costs: [{"1500", "USD"}]], ["1,500.00 USD"]},
          {"two costs with their reason", :two_reasons,
           [costs: [{"1000", "EUR"}, {"1500", "USD"}]], ["1,000.00 EUR", "1,500.00 USD"]},
          {"a reason in words", :two_reasons, [reason: :no_usable_price], []},
          {"a cost alone", :currency, [costs: [{"1500", "USD"}]], ["cost 1,500.00 USD"]},
          {"two costs alone", :currency, [costs: [{"1000", "EUR"}, {"1500", "USD"}]],
           ["1,000.00 EUR", "1,500.00 USD"]}
        ] do
      assert texts(line(lead, member, "en"), ".num") == unbroken, row
    end
  end

  # A member as `CategoryResult` hands it over: out for its `costs`, `{amount,
  # currency}`, or for its `reason`.
  defp member(name, attrs) do
    costs = for {amount, currency} <- attrs[:costs] || [], do: native_cost(amount, currency)

    %{
      security_id: :erlang.phash2(name),
      security_name: name,
      category_id: attrs[:category_id] || @platforms,
      reason: attrs[:reason] || :missing_base_cost,
      native_costs: costs
    }
  end

  defp native_cost(amount, currency), do: %{amount: Decimal.new(amount), currency: currency}

  # The note of `excluded` where the holdings give the members of `valued` a
  # value, and the others none.
  defp note(excluded, locale, valued \\ []) do
    holdings =
      Map.new(excluded, fn member ->
        {member.security_id, %{market_value: if(member in valued, do: Decimal.new("1636.36"))}}
      end)

    render(excluded, locale, holdings)
  end

  defp render(excluded, locale, holdings) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(&CategoryExcludedNote.excluded_note/1,
        excluded: excluded,
        currency: "EUR",
        categories: [
          {%{id: @platforms, name: "Plattformen"}, 1},
          {%{id: @core, name: "Kern global"}, 1}
        ],
        holdings: holdings
      )
    end)
  end

  # The disclosure line of a member with `attrs`, beside a member that makes
  # the lead name the currency for both (`:currency`) or no reason
  # (`:two_reasons`).
  defp line(lead, attrs, locale) do
    member = member("Umbra Works", Keyword.put_new(attrs, :category_id, @core))
    reason_in_words? = member.native_costs == []

    beside =
      if lead == :currency or reason_in_words?,
        do: member("Ashgrove Mining Ltd", costs: [{"250", "USD"}]),
        else: member("Ashgrove Mining Ltd", reason: :no_usable_price)

    [_beside, line] =
      [beside, member] |> note(locale) |> document() |> Floki.find(@list <> " li")

    line
  end

  # A line's cells: the member, its category, its cost or its reason.
  defp cells(line), do: texts(line, "li > *", sep: "")
end
