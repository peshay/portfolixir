defmodule PortfolixirWeb.Dashboard.Widgets.DataNotesTest do
  # The section „Datenhinweise“ and Wealth's "Data quality", without a page:
  # what they find, and the notes drawn from it. How Wealth draws every finding
  # is test/portfolixir_web/live/portfolio_data_quality_test.exs; that it finds
  # a bond on two scales, and draws its notes in German,
  # test/portfolixir_web/live/bond_master_data_live_test.exs. Which bookings a
  # quote contradicts is test/portfolixir/portfolios/quote_plausibility_test.exs.
  use Portfolixir.DataCase, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, create_security!: 1, deliver_untraded!: 4, put_quote!: 3]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widgets.DataNotes

  defp finding(id, name, direction, close, price, class \\ "bond") do
    %{
      security_id: id,
      name: name,
      direction: direction,
      effective_asset_class: class,
      latest_quote: %{close: Decimal.new(close)},
      last_unit_scale_booking: %{price: Decimal.new(price)}
    }
  end

  # User story (closing act of Sprint 19 PR α, UAT):
  # As the operator reading a two-scales note that names several bonds,
  # I want one space between the entries and each link ending at the name,
  # so that the note reads "… 0,985) Ostsee …" rather than running the
  # entries together, and no underline runs over a trailing space.
  #
  # Acceptance criteria:
  # - The entries, rendered as the page sends them, are separated by one
  #   space outside them: an entry is an inline block, whose own edge
  #   whitespace does not render. (The test DOM drops whitespace-only text,
  #   so this reads the raw render.)
  # - Each link's text is the name alone; the first entry has no space
  #   before it.
  test "two-scales entries are set apart by one space, each link ending at the name" do
    assigns = %{
      findings: [
        finding(1, "Kestrel Anleihe 2030 2,75%", :forward, "97.25", "0.985"),
        finding(2, "Ostsee Logistik", :forward, "99.1", "0.991")
      ]
    }

    html =
      rendered_to_string(
        ~H|<DataNotes.two_scales_entries findings={@findings} tab="transactions" />|
      )

    assert html =~ ~r{\)\s*</span> <span class="dq-negative-entry">}
    assert [_first, _second] = Regex.scan(~r{<span class="dq-negative-entry">}, html)
    refute html =~ ~r{^\s}
    assert html =~ ~r{<a [^>]*>Kestrel Anleihe 2030 2,75%</a>}
    assert html =~ ~r{<a [^>]*>Ostsee Logistik</a>}
  end

  # User story (#1068, D-15, review):
  # As the operator whose bonds may be priced on two scales either way,
  # I want each direction to have its own note with its own consequence and
  # remedy, and a bond without an asset class marked in either,
  # so that a bond counting a hundredfold too low is not told to be too high.
  #
  # Acceptance criteria:
  # - The forward note counts too high and links to the bookings, the
  #   reverse note too low and to the stored quotes; one bond reads in the
  #   singular.
  # - Only a bond without a class carries the "no asset class" badge.
  test "each direction of two scales has its note, in English" do
    for {row, finding, note, sentence, entry, href, badges} <- [
          {"forward", finding(7, "Kestrel Anleihe 2030 2,75%", :forward, "97.25", "0.985"),
           "dq-two-scales",
           "One bond is priced on two scales (quotes around 100, booked price per unit around 1) " <>
             "and counts a hundred times too high in the totals; the return does not show it. " <>
             "Check the quantity of its bookings against the nominal on the statement:",
           "Kestrel Anleihe 2030 2,75% (quote 97.25 · price per unit 0.985)",
           "/securities/7?tab=transactions", 0},
          {"reverse, without a class",
           finding(8, "Ostsee Hafen 3% 2031", :reverse, "0.981", "98.40", nil),
           "dq-two-scales-reverse",
           "One bond is priced on two scales (quotes around 1, booked price per unit around 100) " <>
             "and counts a hundred times too low in the totals. Check its stored quotes — " <>
             "a quote around 1 is not a percent of face:",
           "Ostsee Hafen 3% 2031 no asset class (quote 0.981 · price per unit 98.4)",
           "/securities/8?tab=quotes", 1}
        ] do
      assigns = %{f: findings(two_scales: [finding])}
      html = rendered_to_string(~H"<DataNotes.notes f={@f} />")

      reading = text(html, "[data-role='#{note}']")
      assert reading =~ sentence, row
      assert reading =~ entry, row

      links = html |> document() |> Floki.find("[data-role='#{note}'] a[href='#{href}']")
      assert length(links) == 1, row

      unclassed = "[data-role^='dq-two-scales'] .badge.badge--neutral"
      assert html |> document() |> Floki.find(unclassed) |> length() == badges, row

      assert html |> document() |> Floki.find("[data-role='dq-notes'] .data-note") |> length() ==
               1
    end
  end

  # The notes' findings where the section read nothing but `given`.
  defp findings(given) do
    %{valuation: nil, analysis: nil, negative: nil}
    |> Map.merge(Map.new(given))
    |> DataNotes.findings()
  end

  @against_bookings "[data-role='dq-implausible-quote']"

  # The note over positions whose quotes contradict these bookings, each a
  # `{name, kind, day, price, quoted on, close, ratio}`, in EUR.
  defp drawn(positions, locale) do
    findings =
      for {name, kind, date, price, quote_date, close, ratio} <- positions do
        %{
          security_id: 1,
          name: name,
          kind: kind,
          date: date,
          price: Decimal.new(price),
          currency_code: "EUR",
          quote_date: quote_date,
          close: Decimal.new(close),
          ratio: Decimal.new(ratio)
        }
      end

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      assigns = %{f: findings(implausible_quotes: findings)}
      rendered_to_string(~H"<DataNotes.notes f={@f} />")
    end)
  end

  # User story (#1101; board 02, L2 A):
  # As the operator reading the totals,
  # I want the note on quotes that contradict their bookings to say what is
  # wrong and what to check, for one position and for several, and each
  # position with its booking and the quote of that day,
  # so that I can see the contradiction before I open anything.
  test "the note on quotes against their bookings, for one position and for several" do
    bought =
      {"Wrenfield Gardens", "buy", ~D[2026-05-12], "48.20", ~D[2026-05-12], "4.87", "0.10104"}

    sold =
      {"Arbolia Pumpen", "sell", ~D[2026-04-03], "61.40", ~D[2026-04-02], "618.90", "10.0798"}

    delivered =
      {"Linden Optik", "inbound_delivery", ~D[2026-02-02], "400", ~D[2026-02-02], "100", "0.25"}

    for {name, positions, locale, sentence, entries} <- [
          {"one", [bought], "en",
           "One held position is valued at quotes that do not match its own bookings (on a " <>
             "booking's day, below half or above twice the price per unit), so its value or " <>
             "its cost is wrong. Check its quote source (ticker, exchange), then the booking:",
           [
             "Wrenfield Gardens (buy 2026-05-12 at 48.2 EUR · quote 2026-05-12: 4.87 EUR, " <>
               "0.10 times that)"
           ]},
          {"several", [bought, sold, delivered], "en",
           "3 held positions are valued at quotes that do not match their own bookings (on a " <>
             "booking's day, below half or above twice the price per unit), so their value or " <>
             "their cost is wrong. Check their quote sources (ticker, exchange), then the " <>
             "bookings:",
           [
             "Wrenfield Gardens (buy 2026-05-12 at 48.2 EUR · quote 2026-05-12: 4.87 EUR, " <>
               "0.10 times that)",
             "Arbolia Pumpen (sell 2026-04-03 at 61.4 EUR · quote 2026-04-02: 618.9 EUR, " <>
               "10.08 times that)",
             "Linden Optik (inbound delivery 2026-02-02 at 400 EUR · quote 2026-02-02: 100 " <>
               "EUR, 0.25 times that)"
           ]},
          {"one, in German", [bought], "de",
           "Eine gehaltene Position wird mit Kursen bewertet, die nicht zu ihren eigenen " <>
             "Buchungen passen (am Buchungstag unter der Hälfte oder über dem Doppelten des " <>
             "Preises je Stück); ihr Wert oder ihr Einstand ist daher falsch. Ihre " <>
             "Kursquelle prüfen (Ticker, Börse), dann die Buchung:",
           [
             "Wrenfield Gardens (Kauf 12.05.2026 zu 48,2 EUR · Kurs 12.05.2026: 4,87 EUR, " <>
               "das 0,10-Fache)"
           ]},
          {"several, in German", [bought, sold, delivered], "de",
           "3 gehaltene Positionen werden mit Kursen bewertet, die nicht zu ihren eigenen " <>
             "Buchungen passen (am Buchungstag unter der Hälfte oder über dem Doppelten des " <>
             "Preises je Stück); ihr Wert oder ihr Einstand ist daher falsch. Ihre " <>
             "Kursquellen prüfen (Ticker, Börse), dann die Buchungen:",
           [
             "Wrenfield Gardens (Kauf 12.05.2026 zu 48,2 EUR · Kurs 12.05.2026: 4,87 EUR, " <>
               "das 0,10-Fache)",
             "Arbolia Pumpen (Verkauf 03.04.2026 zu 61,4 EUR · Kurs 02.04.2026: 618,9 EUR, " <>
               "das 10,08-Fache)",
             "Linden Optik (Einlieferung 02.02.2026 zu 400 EUR · Kurs 02.02.2026: 100 EUR, " <>
               "das 0,25-Fache)"
           ]}
        ] do
      html = drawn(positions, locale)

      assert {name, text(html, @against_bookings <> " .data-note__text a"),
              texts(html, @against_bookings <> " .data-note__actions .dq-negative-entry")} ==
               {name, sentence, entries}
    end
  end

  # User story (#779 and #610; PR #1102, review finding 4):
  # As a maintainer who marks a holding retired because its listing ended,
  # I want the findings about its price to stop naming it, as the lists they
  # link to do,
  # so that the remedy a finding names clears it.
  #
  # Acceptance criteria:
  # - A holding is named where its quote is older than the threshold, with the
  #   day of the quote, where it is valued at a trade, and where it has no
  #   price; one quoted today nowhere.
  # - Retired, it is named by none of the three. A missing exchange rate is
  #   named still: the totals leave the position out all the same.
  test "a retired holding leaves the findings about its price" do
    world = base_world()
    [today, yesterday, month_ago] = Enum.map([0, 1, 40], &Date.add(Clock.today(), -&1))
    security = &create_security!([name: &1, ticker: nil] ++ &2)

    fresh = security.("Fresh Co.", [])
    buy!(world, fresh)
    put_quote!(fresh, today, "110")

    old = security.("Old Quote Co.", [])
    buy!(world, old)
    put_quote!(old, month_ago, "21")

    traded = security.("Traded Co.", [])
    buy!(world, traded)

    dark = security.("Dark Co.", [])
    deliver_untraded!(world, dark, "3", date: month_ago)

    foreign = security.("Foreign Co.", currency: "USD")
    deliver_untraded!(world, foreign, "5", date: month_ago)
    put_quote!(foreign, yesterday, "120")

    missing_fx = {1, ["Foreign Co. (120.00 USD)"]}

    assert named() == %{
             stale_priced: {1, ["Old Quote Co. (#{month_ago})"]},
             trade_priced: {1, ["Traded Co."]},
             no_price: {1, ["Dark Co."]},
             missing_fx: missing_fx
           }

    for security <- [old, traded, dark, foreign],
        do: {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})

    assert named() ==
             %{
               stale_priced: {0, []},
               trade_priced: {0, []},
               no_price: {0, []},
               missing_fx: missing_fx
             }
  end

  # How many holdings each finding counts, and the names it prints.
  defp named do
    findings = nil |> DataNotes.read() |> DataNotes.findings()

    Map.new(
      ~w(stale_priced trade_priced no_price missing_fx)a,
      &{&1, {findings[&1].count, findings[&1].names}}
    )
  end
end
