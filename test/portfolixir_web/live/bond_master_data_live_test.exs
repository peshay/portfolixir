defmodule PortfolixirWeb.BondMasterDataLiveTest do
  # #330 (ADR-0052; Sprint 18 pick H3 = A, board
  # ux-design-2026-10-02/03-bond-master-data): the bond strip on a bond's
  # Overview, its states, the dialog's bond section, the two-scales note on
  # the Overview and in Wealth → Holdings → data quality. German pages, as
  # the board draws them. Every bond, ISIN, figure and date is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, put_quote!: 3]
  import PortfolixirWeb.PageHelpers, only: [text: 1, text: 2, text: 3, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Engines.BondMetrics
  alias Portfolixir.Portfolios.Bonds
  alias Portfolixir.Repo
  alias PortfolixirWeb.Securities.BondStrip

  @maturity ~D[2031-06-15]

  # A bond of which nothing was entered.
  @no_terms %{
    coupon_rate: nil,
    coupon_frequency: nil,
    maturity_date: nil,
    issue_date: nil,
    face_value: nil
  }

  defp bond!(attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(
          %{
            name: "Musterland Anleihe 2031",
            isin: "XSLIVEBD0318",
            currency_code: "EUR",
            asset_class: "government_bond",
            coupon_rate: "2.5",
            coupon_frequency: "annual",
            maturity_date: @maturity,
            issue_date: ~D[2021-06-15],
            face_value: "1000"
          },
          attrs
        )
      )

    security
  end

  # User story (#330, pick H3-A, A1):
  # As the operator reading a bond I hold at a hundredth of its face amount,
  # I want its Overview to show the maturity, the coupon and the nominal I
  # hold, and beneath them the remaining term and both yields with their
  # basis,
  # so that I can check the bond against its statement on the page where
  # its price and value already stand.
  #
  # Acceptance criteria:
  # - Under the six figures a block headed "Anleihe" shows Fälligkeit with
  #   the issue date, Kupon 4,125 % p. a. jährlich, Nominal im Bestand
  #   10.000,00 EUR from 100 Stück × 100 EUR with the Stückelung 1.000 EUR.
  # - The second row shows the remaining term in years and months, the
  #   current yield 4,25 % from 4,125 ÷ 97,125 with the quote's date, and
  #   the yield to maturity with "≈" and "linear angenähert". The coupon and
  #   the price read as stored, trailing zeros trimmed; only the computed
  #   yields keep two places (closing act on U7, finding 2).
  # - One basis line states the hundredth convention, both formulas, the
  #   365-day year and what is excluded.
  # - Nothing is named as priced on two scales.
  test "a bond's Overview shows its master data, the nominal held and the metrics", %{
    conn: conn
  } do
    bond = bond!(%{coupon_rate: "4.125"})
    buy!(base_world(), bond, quantity: "100", price: "98.50", date: ~D[2026-03-12])
    put_quote!(bond, ~D[2026-09-30], "97.125")

    {:ok, view, _html} = live(german(conn), "/securities/#{bond.id}")

    strip = text(view, ~s([data-role="bond-strip"]), sep: "")
    assert strip =~ "Anleihe"
    # Sprint 19 U3 (board 05, found while drawing 3): the strip's dates read
    # the page's language; their <time datetime> keeps ISO.
    assert strip =~ "Fälligkeit 15.06.2031 Emission 15.06.2021"
    assert strip =~ "Kupon 4,125 % p. a. jährlich"
    assert strip =~ "Nominal im Bestand 10.000,00 EUR 100 Stück × 100 EUR · Stückelung 1.000 EUR"

    term = BondMetrics.remaining_term(@maturity, Clock.today())
    assert strip =~ "Restlaufzeit #{term.whole_years} J. #{term.whole_months} M."
    assert strip =~ "Jahre ab #{PortfolixirWeb.Format.date(Clock.today(), "de")}"
    assert strip =~ "Laufende Rendite 4,25 % 4,125 ÷ 97,125 (30.09.2026)"
    refute strip =~ ~r/\d{4}-\d{2}-\d{2}/

    assert view |> element(~s([data-role="bond-maturity"])) |> render() =~
             ~s(<time datetime="2021-06-15">)

    assert strip =~ "Rendite bis Fälligkeit ≈"
    assert strip =~ "linear angenähert"

    # #1435 (4), L5 (board ux-design-2026-11-12-sprint29/06 ⑩): the basis on
    # the line, each formula a line of its ⓘ.
    basis = text(view, ~s([data-role="bond-basis"]))
    assert basis =~ "ohne Stückzinsen, Gebühren und Steuern"

    tip = text(view, ~s([data-role="bond-basis"] details.metric-tooltip [role="tooltip"]))
    assert tip =~ "Ein Stück im Bestand ist ein Hundertstel des Nominals"
    assert tip =~ "(Kupon + (100 − Kurs) ÷ Restlaufzeit in Jahren) ÷ Kurs"
    assert tip =~ "das Jahr zu 365 Tagen"
    assert tip =~ "Berichtet, nicht bewertet."

    refute has_element?(view, ~s([data-role="two-scales-note"]))
  end

  # User story (#330, board A2, A3 and A4; closing act on U7, finding 3):
  # As the operator reading a bond whose master data is missing, unpriced by
  # any quote, matured, or booked with its nominal as its quantity,
  # I want the block to say what it cannot compute and why,
  # so that a missing figure is never shown as a number, and "254,07 %"
  # never stands beside a bond priced 0,984 per unit.
  #
  # Acceptance criteria:
  # - With no master data one sentence says what is missing, and the nominal
  #   held still stands with the convention.
  # - Trade-priced, the yields use the last own trade price and say so.
  # - Matured, the term reads "fällig seit …" and both yields "nicht
  #   berechenbar".
  # - A trade price on the unit scale gives no yield: both cells say why and
  #   show no percent figure, the nominal held stays as booked.
  # - A share has no bond block.
  test "the block names what it cannot compute" do
    world = base_world()
    past = %{maturity_date: ~D[2025-06-15], issue_date: ~D[2015-06-15]}
    reason = "Handelspreis 0,984 je Stück, keine Prozentnotiz"

    for {row, attrs, {quantity, price}, readings} <- [
          {"no master data", @no_terms, {"100", "99.10"},
           [
             {"bond-empty", "Kupon, Fälligkeit und Stückelung sind nicht erfasst"},
             {"bond-nominal-hint",
              "Nominal im Bestand: 10.000,00 EUR, 100 Stück × 100 EUR (ein Stück ist ein " <>
                "Hundertstel des Nominals)."}
           ]},
          {"no quote", %{}, {"100", "98.50"},
           [{"bond-current-yield", "2,54 % 2,5 ÷ 98,5, letzter eigener Handelspreis"}]},
          {"matured", past, {"10", "99"},
           [
             {"bond-remaining-term", "fällig seit 15.06.2025"},
             {"bond-current-yield", "nicht berechenbar"},
             {"bond-yield-to-maturity", "nicht berechenbar"}
           ]},
          {"booked by its nominal", %{}, {"10000", "0.984"},
           [
             {"bond-current-yield", "nicht berechenbar"},
             {"bond-current-yield", reason},
             {"bond-yield-to-maturity", "nicht berechenbar"},
             {"bond-yield-to-maturity", reason},
             {"bond-nominal", "1.000.000,00 EUR"}
           ]}
        ] do
      bond = bond!(Map.merge(attrs, %{name: "Musterland #{row}", isin: nil}))
      buy!(world, bond, quantity: quantity, price: price, date: ~D[2024-03-12])
      strip = german_strip(bond)

      for {part, reading} <- readings do
        shown = text(strip, "[data-role='#{part}']", sep: "")
        assert shown =~ reading, "#{row}, #{part}: #{shown}"
        if reading =~ "nicht berechenbar", do: refute(shown =~ "%", "#{row}, #{part}: #{shown}")
      end
    end

    assert german_strip(bond!(%{asset_class: "equity", isin: nil})) == ""
  end

  # The block as the Overview draws it from the bond's reading.
  defp german_strip(security) do
    assigns = %{security: security, bond: Bonds.reading(security)}

    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      rendered_to_string(~H"<BondStrip.strip security={@security} bond={@bond} />")
    end)
  end

  # User story (#330, board A2):
  # As the operator reading that a bond's data is not entered,
  # I want "Anleihedaten erfassen…" to open the dialog where it is entered,
  # so that the sentence comes with its remedy.
  test "the remedy of a bond without data opens the dialog's bond section", %{conn: conn} do
    bare = bond!(@no_terms)
    {:ok, view, _html} = live(german(conn), "/securities/#{bare.id}")

    view |> element("[data-role='bond-empty'] button", "Anleihedaten erfassen…") |> render_click()
    assert has_element?(view, "#security-dialog-form [data-role='bond-fields']")
  end

  # An amount in German form outside a percentage, percentage points, a
  # ratio or a term in years, and a quantity its unit names, as the privacy
  # walk reads them (test/browser/privacy_leak.js).
  @amount ~r/(?<![\d.,])(?<!×)(?<!× )[+\-−]?\d{1,3}(?:\.\d{3})*,\d+(?![\d,])(?!\s*(?:%|pp\b|Jahre|years))/u
  @quantity ~r/(?<![\d.,])\d[\d.,]*\s*(Stück|shares?|units?)(?![\p{L}])/u

  # User story (Sprint 27 closing act, browser job; I22, FR-51):
  # As the operator sharing my screen with the privacy mode on,
  # I want a bond's Overview to hide every price, quantity and amount —
  # in both two-scales notes, the nominal's sub-line, the current yield's
  # ratio and the reason a yield cannot be computed — each drawn as the bar,
  # so that a bond priced on two scales or on the unit scale shows no figure
  # and no stand-in text „••••“ where the bar belongs.
  #
  # Acceptance criteria:
  # - The forward note (quotes near 100, a booking near 1) and the reverse
  #   note (quotes near 1, a booking near 100) draw the quote and the
  #   booked price as the bar; their dates stay.
  # - The nominal's sub-line "[bar] Stück × 100 EUR" draws the quantity as
  #   the bar; the ratio line "2,5 ÷ [bar]" keeps the coupon, a rate, marked
  #   as one (`data-figure="ratio"`), and draws the price as the bar.
  # - A trade price on the unit scale is named "Handelspreis [bar] je Stück".
  # - No Overview names an amount or a quantity, or holds the stand-in text.
  test "with the privacy mode on, a bond's Overview draws every figure as the bar", %{
    conn: conn
  } do
    world = base_world()

    forward = bond!()
    buy!(world, forward, quantity: "10000", price: "0.985", date: ~D[2026-03-12])
    put_quote!(forward, ~D[2026-09-30], "97.25")

    reverse = bond!(%{name: "Musterland Anleihe 2029", isin: "XSLIVEBD0292"})
    buy!(world, reverse, quantity: "100", price: "98.4", date: ~D[2026-03-12])
    put_quote!(reverse, ~D[2026-03-12], "0.98")
    put_quote!(reverse, ~D[2026-09-30], "0.981")

    unit_scale = bond!(%{name: "Musterland Anleihe 2033", isin: "XSLIVEBD0334"})
    buy!(world, unit_scale, quantity: "10000", price: "0.984", date: ~D[2026-03-12])

    masked = conn |> german() |> put_preference_cookie("portfolixir_privacy", "on")

    readings =
      for {bond, note} <- [
            {forward, "two-scales-note"},
            {reverse, "two-scales-reverse-note"},
            {unit_scale, nil}
          ] do
        {:ok, view, _html} = live(masked, "/securities/#{bond.id}")
        panel = view |> element("#detail-tab-panel-overview") |> render()

        if note do
          assert text(view, ~s([data-role="#{note}"])) =~ "Auf zwei Skalen bepreist"
          assert has_element?(view, ~s([data-role="#{note}"] .pf-mask))
        end

        # The coupon in the ratio stays, marked as the rate it is.
        shown =
          panel
          |> Floki.parse_fragment!()
          |> Floki.filter_out("[data-figure='ratio']")
          |> text()

        refute shown =~ PortfolixirWeb.PrivacyMode.text(),
               "#{bond.name} draws a hidden figure as its text, not as the bar: #{shown}"

        assert Regex.scan(@amount, shown) == [], "#{bond.name} names an amount: #{shown}"
        assert Regex.scan(@quantity, shown) == [], "#{bond.name} names a quantity: #{shown}"
        {view, shown}
      end

    [{forward_view, forward_text}, _reverse, {_unit_view, unit_text}] = readings

    assert forward_text =~ "× 100 EUR"

    assert forward_view
           |> element(~s([data-role="bond-current-yield"] [data-figure="ratio"]))
           |> render() =~ "2,5"

    assert has_element?(forward_view, ~s([data-role="bond-current-yield"] .pf-mask))

    assert has_element?(
             forward_view,
             ~s([data-role="bond-nominal"] .overview-metric__sub .pf-mask)
           )

    assert unit_text =~ "Handelspreis"
    assert unit_text =~ "je Stück, keine Prozentnotiz"
  end

  # User story (#330, the two-scales guard W1 and W2; bond discovery,
  # point 5):
  # As the operator whose export booked a bond's nominal as its quantity,
  # I want a problem note on the bond's Overview and in Wealth → Holdings →
  # data quality naming the two scales, with the way to the bookings,
  # so that the hundredfold value the return hides cannot pass unnoticed.
  #
  # Acceptance criteria:
  # - Bought 10.000 at 0,985 and quoted 97,25: the Overview's problem note
  #   names both scales, the buy and its date, the consequence, and links to
  #   the security's Transactions tab; the figures stay as they are.
  # - Wealth → Holdings lists the bond in a problem note linking to the same
  #   tab, with its quote and price per unit.
  # - A bond in the hundredth reading, held beside it, raises neither note.
  test "a bond priced on two scales is named on its Overview and in Wealth data quality", %{
    conn: conn
  } do
    world = base_world()
    # The Wealth page reads its allocation against a classification.
    {:ok, _tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Strategie"})
    face = bond!()
    buy!(world, face, quantity: "10000", price: "0.985", date: ~D[2026-03-12])
    put_quote!(face, ~D[2026-09-30], "97.25")

    hundredth = bond!(%{name: "Musterland Anleihe 2029", isin: "XSLIVEBD0292"})
    buy!(world, hundredth, quantity: "100", price: "99.10", date: ~D[2026-03-12])
    put_quote!(hundredth, ~D[2026-09-30], "98.40")

    {:ok, view, _html} = live(german(conn), "/securities/#{face.id}")

    note = text(view, ~s([data-role="two-scales-note"]))
    assert note =~ "Problem"
    assert note =~ "Auf zwei Skalen bepreist: Kurse um 100 (zuletzt 97,25 am 30.09.2026)"
    assert note =~ "gebuchter Preis je Stück um 1 (1 Buchung: 0,985 am 12.03.2026)"
    assert note =~ "Wert, Gewinn und Gewicht sind hundertfach zu hoch"
    assert note =~ "die Rendite (TTWROR) zeigt es nicht"

    assert has_element?(
             view,
             ~s([data-role="two-scales-note"] a[href="/securities/#{face.id}?tab=transactions"])
           )

    assert text(view, ~s([data-role="bond-strip"])) =~ "Nominal im Bestand 1.000.000,00 EUR"

    {:ok, wealth, _html} = live(german(conn), "/portfolio")
    render_async(wealth)

    dq = text(wealth, ~s([data-role="dq-two-scales"]))
    assert dq =~ "Eine Anleihe ist auf zwei Skalen bepreist"
    assert dq =~ "Stückzahl ihrer Buchungen gegen das Nominal der Abrechnung prüfen"
    assert dq =~ "Musterland Anleihe 2031 (Kurs 97,25 · Preis je Stück 0,985)"

    # Pick Q1, correction 2 (closing act): the entries, the note's remedy
    # links, sit in its actions, never under the clamp.
    assert has_element?(
             wealth,
             ~s([data-role="dq-two-scales"] .data-note__actions a[href="/securities/#{face.id}?tab=transactions"])
           )

    refute has_element?(wealth, ~s([data-role="dq-two-scales"] .data-note__text a))

    refute dq =~ "Musterland Anleihe 2029"

    {:ok, view, _html} = live(german(conn), "/securities/#{hundredth.id}")
    refute has_element?(view, ~s([data-role="two-scales-note"]))
  end

  # User story (#1068, D-15; board 02, pins 3 and 4):
  # As the operator whose bonds may be priced on two scales either way, or
  # carry master data but no asset class,
  # I want Wealth's data quality to name a bond whose quotes sit near 1
  # beside bookings near 100 in a problem note of its own, with the way to
  # its quotes, and to mark a named bond that has no asset class,
  # so that a bond counting a hundredfold too low is named, and I see why a
  # security the catalog does not call a bond is named.
  #
  # Acceptance criteria:
  # - A bond bought at 98,40 and quoted 0,981 is named in
  #   dq-two-scales-reverse, a problem note reading as board 02 draws it,
  #   its name linking to its Quotes tab with "Kurs 0,981 · Preis je Stück
  #   98,4" (both figures as Format.exact writes them, as the forward note's).
  # - The forward note keeps its sentence, now in the plural for two bonds,
  #   and names the unclassed bond with its maturity date beside the classed
  #   one; only the unclassed one carries the neutral "ohne Anlageklasse"
  #   badge. Each link's text is the name alone, and one space separates
  #   the entries (closing act, UAT).
  # - An unclassed security with no master data, quoted 25 times its buy
  #   price, is named in neither note, and its Overview has no bond block.
  # - The unclassed bond's own Overview shows the bond block and the forward
  #   note; the reverse bond's shows the block and no two-scales note, since
  #   that note's sentence states the forward direction only.
  test "Wealth names the reverse case in a note of its own, and marks a bond without a class",
       %{conn: conn} do
    world = base_world()
    {:ok, _tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Strategie"})

    # Quoted today: a fixed date ages past the stale-quote threshold
    # (`DataQuality.stale_days/0`), and the stale-priced note then names the
    # share this test keeps out of the two-scales notes.
    quoted_on = Clock.today()

    forward = bond!(%{name: "Kestrel Anleihe 2030 2,75%", isin: "XSLIVEBD0301"})
    buy!(world, forward, quantity: "10000", price: "0.985", date: ~D[2026-03-12])
    put_quote!(forward, quoted_on, "97.25")

    {:ok, unclassed} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Ostsee Logistik 4,10% 2028/2033",
        currency_code: "EUR",
        maturity_date: ~D[2033-06-30]
      })

    assert unclassed.asset_class == nil
    buy!(world, unclassed, quantity: "10000", price: "0.991", date: ~D[2026-03-12])
    put_quote!(unclassed, quoted_on, "99.10")

    reverse = bond!(%{name: "Birkenhain Wasser Anleihe 2029 1,50%", isin: "XSLIVEBD0293"})
    buy!(world, reverse, quantity: "100", price: "98.40", date: ~D[2026-03-12])
    put_quote!(reverse, quoted_on, "0.981")

    {:ok, share} =
      Catalog.create_security(Actor.owner_ui(), %{name: "Ostsee Holz", currency_code: "EUR"})

    buy!(world, share, quantity: "10", price: "4", date: ~D[2026-03-12])
    put_quote!(share, quoted_on, "100")

    {:ok, wealth, _html} = live(german(conn), "/portfolio")
    render_async(wealth)

    reverse_note = text(wealth, ~s([data-role="dq-two-scales-reverse"]))

    assert reverse_note =~
             "Eine Anleihe ist auf zwei Skalen bepreist (Kurse um 1, gebuchter Preis je Stück um 100) " <>
               "und zählt hundertfach zu niedrig in den Summen. Ihre gespeicherten Kurse prüfen — " <>
               "ein Kurs um 1 ist kein Prozent vom Nennwert:"

    assert reverse_note =~
             "Birkenhain Wasser Anleihe 2029 1,50% (Kurs 0,981 · Preis je Stück 98,4)"

    assert reverse_note =~ "Problem"
    refute reverse_note =~ "Kestrel"

    assert has_element?(
             wealth,
             ~s([data-role="dq-two-scales-reverse"].data-note--problem .data-note__actions a[href="/securities/#{reverse.id}?tab=quotes"])
           )

    refute has_element?(wealth, ~s([data-role="dq-two-scales-reverse"] .data-note__text a))

    forward_note = text(wealth, ~s([data-role="dq-two-scales"]))

    assert forward_note =~
             "2 Anleihen sind auf zwei Skalen bepreist (Kurse um 100, gebuchter Preis je Stück um 1) " <>
               "und zählen hundertfach zu hoch in den Summen; die Rendite zeigt es nicht. " <>
               "Stückzahl ihrer Buchungen gegen das Nominal der Abrechnung prüfen:"

    assert forward_note =~ "Kestrel Anleihe 2030 2,75% (Kurs 97,25 · Preis je Stück 0,985)"

    assert forward_note =~
             "Ostsee Logistik 4,10% 2028/2033 ohne Anlageklasse (Kurs 99,1 · Preis je Stück 0,991)"

    refute forward_note =~ "Birkenhain"

    # Closing act (UAT): each link's text is the name alone, so its
    # underline ends at the name (the space between entries, which this
    # page's DOM does not keep, is data_notes_test.exs).
    assert texts(wealth, ~s([data-role="dq-two-scales"] a)) == [
             "Kestrel Anleihe 2030 2,75%",
             "Ostsee Logistik 4,10% 2028/2033"
           ]

    assert has_element?(
             wealth,
             ~s([data-role="dq-two-scales"] a[href="/securities/#{unclassed.id}?tab=transactions"])
           )

    assert texts(wealth, ~s([data-role="dq-two-scales"] .badge.badge--neutral)) ==
             ["ohne Anlageklasse"]

    refute render(wealth) =~ "Ostsee Holz ("

    # The unclassed bond is read as a bond on its own Overview too; the
    # reverse case never carries the forward sentence (since #1112 it has a
    # note of its own, pinned in securities_dq_notes_test.exs).
    {:ok, detail, _html} = live(german(conn), "/securities/#{unclassed.id}")
    assert has_element?(detail, ~s([data-role="bond-strip"]))
    assert text(detail, ~s([data-role="two-scales-note"])) =~ "Kurse um 100"

    {:ok, detail, _html} = live(german(conn), "/securities/#{reverse.id}")
    assert has_element?(detail, ~s([data-role="bond-strip"]))
    refute has_element?(detail, ~s([data-role="two-scales-note"]))
    assert has_element?(detail, ~s([data-role="two-scales-reverse-note"]))

    {:ok, detail, _html} = live(german(conn), "/securities/#{share.id}")
    refute has_element?(detail, ~s([data-role="bond-strip"]))
  end

  # User story (#1068, D-15; review of the master-data signal):
  # As the operator whose security shows no asset class but carries a
  # maturity date and a coupon, and is therefore read as a bond,
  # I want the dialog's bond section to show that data while the class reads
  # blank,
  # so that the data that brings it under the guard can be seen and cleared
  # where it was entered.
  #
  # Acceptance criteria:
  # - Editing it, the class select is blank and the bond section shows the
  #   stored maturity and coupon.
  # - Emptying both and saving clears them; the security is then no bond.
  test "the dialog's bond section shows for a blank class carrying a maturity or coupon", %{
    conn: conn
  } do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Ostsee Logistik 4,10% 2028/2033",
        currency_code: "EUR",
        coupon_rate: "4.1",
        maturity_date: ~D[2033-06-30]
      })

    assert security.asset_class == nil

    {:ok, view, _html} = live(german(conn), "/securities/#{security.id}")
    view |> element("#detail-edit") |> render_click()

    refute has_element?(
             view,
             ~s(#security-dialog-form select[name="security[asset_class]"] option[selected])
           )

    assert has_element?(view, ~s([data-role="bond-fields"]))

    assert has_element?(
             view,
             ~s([data-role="bond-fields"] input[name="security[maturity_date]"][value="2033-06-30"])
           )

    assert has_element?(
             view,
             ~s([data-role="bond-fields"] input[name="security[coupon_rate]"][value="4,1"])
           )

    view
    |> form("#security-dialog-form", security: %{coupon_rate: "", maturity_date: ""})
    |> render_submit()

    cleared = Repo.reload!(security)
    assert cleared.coupon_rate == nil
    assert cleared.maturity_date == nil
    refute Bonds.bond?(cleared)
  end

  # User story (#330, the dialog's bond section F1 and F2):
  # As the operator entering a bond's master data on a German page,
  # I want a bond section in the security dialog while the asset class reads
  # Anleihe or Staatsanleihe, with figures typed the way the page writes
  # them and errors on their fields,
  # so that I enter the data where all master data is entered, and a typo
  # is refused where I made it.
  #
  # Acceptance criteria:
  # - Editing a share shows no bond section; switching the asset class to
  #   Staatsanleihe shows it, its denomination currency preset to the
  #   security's, with the convention stated once.
  # - Saving "2,5" %, jährlich, a maturity and a denomination of 1000 stores
  #   them, and the Overview's bond block shows them at once.
  # - Emptying a field clears it.
  test "the dialog's bond section appears for the two bond classes, saves and clears", %{
    conn: conn
  } do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Musterland Anleihe 2031",
        isin: "XSLIVEBD0318",
        currency_code: "EUR",
        asset_class: "equity"
      })

    {:ok, view, _html} = live(german(conn), "/securities/#{security.id}")
    view |> element("#detail-edit") |> render_click()
    refute has_element?(view, ~s([data-role="bond-fields"]))

    view
    |> form("#security-dialog-form", security: %{asset_class: "government_bond"})
    |> render_change()

    assert has_element?(view, ~s([data-role="bond-fields"]))
    assert text(view, ~s([data-role="bond-fields"] legend)) == "Anleihedaten"

    assert has_element?(
             view,
             ~s([data-role="bond-fields"] select[name="security[face_value_currency_code]"] option[value="EUR"][selected])
           )

    assert text(view, ~s([data-role="bond-fields"] .form-help)) =~
             "Im Bestand ist ein Stück ein Hundertstel des Nominals"

    view
    |> form("#security-dialog-form",
      security: %{
        asset_class: "government_bond",
        coupon_rate: "2,5",
        coupon_frequency: "annual",
        maturity_date: "2031-06-15",
        issue_date: "2021-06-15",
        face_value: "1000",
        face_value_currency_code: "EUR"
      }
    )
    |> render_submit()

    stored = Repo.reload!(security)
    assert Decimal.equal?(stored.coupon_rate, Decimal.new("2.5"))
    assert stored.coupon_frequency == "annual"
    assert stored.maturity_date == ~D[2031-06-15]
    assert Decimal.equal?(stored.face_value, Decimal.new("1000"))

    assert text(view, ~s([data-role="bond-strip"])) =~ "Kupon 2,5 % p. a. jährlich"

    view |> element("#detail-edit") |> render_click()

    assert has_element?(
             view,
             ~s(#security-dialog-form input[name="security[coupon_rate]"][value="2,5"])
           )

    view
    |> form("#security-dialog-form", security: %{coupon_rate: "", issue_date: ""})
    |> render_submit()

    cleared = Repo.reload!(security)
    assert cleared.coupon_rate == nil
    assert cleared.issue_date == nil
    assert cleared.maturity_date == ~D[2031-06-15]
  end

  # User story (#330, closing act on U7, finding 7; board
  # ux-review-2026-10-03/04-bond-repairs, B5):
  # As the operator correcting a bond's master data on a German page,
  # I want every refusal of one save shown at once, a figure the page
  # cannot read and a date the security cannot carry alike,
  # so that I fix the form in one round instead of meeting the next error
  # after the first is fixed.
  #
  # Acceptance criteria:
  # - "1.000" or "2.500,0" as the coupon with a maturity on or before the
  #   issue date: the coupon's ambiguity and "muss nach dem Emissionstag
  #   liegen" under the maturity stand together after one save.
  # - A refused coupon keeps a maturity the security can carry from being
  #   stored too: nothing of a refused save is written.
  test "the dialog names every refusal of one save, and stores nothing", %{conn: conn} do
    bond = bond!()
    {:ok, view, _html} = live(german(conn), "/securities/#{bond.id}")
    view |> element("#detail-edit") |> render_click()

    for {coupon, maturity, date_refused?} <- [
          {"1.000", "2020-06-15", true},
          {"2.500,0", "2021-06-15", true},
          {"1.000", "2032-06-15", false}
        ] do
      row = "#{coupon} until #{maturity}"

      refused =
        view
        |> form("#security-dialog-form",
          security: %{coupon_rate: coupon, maturity_date: maturity, issue_date: "2021-06-15"}
        )
        |> render_submit()

      assert refused =~ "ist mehrdeutig: ohne Tausendertrennzeichen eingeben", row
      assert refused =~ "muss nach dem Emissionstag liegen" == date_refused?, row

      assert has_element?(
               view,
               ~s(#security-dialog-form input[name="security[maturity_date]"][aria-invalid="true"])
             ) == date_refused?,
             row

      stored = Repo.reload!(bond)
      assert Decimal.equal?(stored.coupon_rate, Decimal.new("2.5")), row
      assert stored.maturity_date == @maturity, row
    end
  end

  # User story (#330, closing act on U7, finding 8):
  # As the operator editing a bond that has no denomination,
  # I want a save that touches no denomination to write no denomination
  # currency,
  # so that the currency select starting on the security's currency is a
  # convenience, not a value stored behind my back.
  #
  # Acceptance criteria:
  # - Editing a bond without a denomination and saving a new coupon leaves
  #   face_value_currency_code empty, though the select showed EUR.
  # - Entering a denomination writes the currency the select shows with it.
  test "the denomination's currency is written only with a denomination", %{conn: conn} do
    bond = bond!(%{face_value: nil})

    {:ok, view, _html} = live(german(conn), "/securities/#{bond.id}")
    view |> element("#detail-edit") |> render_click()

    assert has_element?(
             view,
             ~s(#security-dialog-form select[name="security[face_value_currency_code]"] option[value="EUR"][selected])
           )

    view |> form("#security-dialog-form", security: %{coupon_rate: "3"}) |> render_submit()

    plain = Repo.reload!(bond)
    assert Decimal.equal?(plain.coupon_rate, Decimal.new("3"))
    assert plain.face_value_currency_code == nil

    view |> element("#detail-edit") |> render_click()

    view
    |> form("#security-dialog-form",
      security: %{face_value: "1000", face_value_currency_code: "USD"}
    )
    |> render_submit()

    denominated = Repo.reload!(bond)
    assert Decimal.equal?(denominated.face_value, Decimal.new("1000"))
    assert denominated.face_value_currency_code == "USD"
  end

  # The fake search provider's `brackenford` listing (NASDAQ in USD) matches
  # this bond by provider and online id, so picking it shows the conflict.
  # The bond's terms are invented. Not the `arbolia` listing: Arbolia's ISIN
  # is the one the Portfolio Performance sample carries, which every test
  # that imports the sample stores, and the ISIN and the provider's online id
  # are unique (securities_isin_unique_index,
  # securities_provider_online_id_unique_index). Beside such a test, one
  # insert waits on the other's uncommitted row until that test ends (#1047).
  defp listed_bond! do
    {:ok, bond} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Brackenford Corp. Anleihe 2031",
        ticker_symbol: "BRKF",
        isin: "USEXMPL40078",
        currency_code: "USD",
        asset_class: "bond",
        provider: "portfolio_performance",
        online_id: "usexmpl40078",
        coupon_rate: "3.75",
        coupon_frequency: "annual",
        maturity_date: ~D[2031-06-15],
        issue_date: ~D[2021-06-15],
        face_value: "1000"
      })

    bond
  end

  # Search, pick the listing and its market: the dialog shows the conflict.
  # The listing reads as a share, so the asset class is set back to bond,
  # and the bond section stands with blank fields, its currency select on
  # the listing's currency.
  defp conflict_dialog(conn) do
    {:ok, view, _html} = live(conn, "/securities")
    view |> element("#open-new-dialog") |> render_click()
    view |> element("button[phx-value-mode='security']") |> render_click()

    view
    |> element("#security-form-dialog form")
    |> render_change(%{"dialog_query" => "brackenford"})

    view |> element("#security-form-dialog .search-result") |> render_click()

    view
    |> element("#security-form-dialog .market-list button[phx-value-idx='0']")
    |> render_click()

    assert has_element?(view, "#security-form-dialog", "This security already exists")

    view
    |> element("#security-dialog-form")
    |> render_change(%{"security" => %{"asset_class" => "bond"}})

    assert has_element?(
             view,
             ~s(#security-dialog-form input[name="security[coupon_rate]"][value=""])
           )

    view
  end

  defp assert_terms_kept(bond) do
    kept = Repo.reload!(bond)

    assert Decimal.equal?(kept.coupon_rate, Decimal.new("3.75"))
    assert kept.maturity_date == ~D[2031-06-15]
    assert kept.issue_date == ~D[2021-06-15]
    assert Decimal.equal?(kept.face_value, Decimal.new("1000"))
    assert kept.face_value_currency_code == nil, "a denomination currency nobody chose"
    kept
  end

  # User story (#330, closing act on U7, finding 1):
  # As the operator adding a listing of a bond the catalog already holds,
  # I want "Update existing" to leave the bond's master data alone unless I
  # type a value into its section,
  # so that resolving a duplicate never wipes the coupon, maturity and
  # denomination entered before.
  #
  # Acceptance criteria:
  # - With the conflict shown and the bond section blank, "Update existing"
  #   keeps the coupon, maturity, issue date and denomination, and writes no
  #   denomination currency: the select only starts on the listing's.
  # - A bond field chosen in that form is written: the payment becomes
  #   semi-annual.
  test "Update existing keeps a bond's master data the form left blank", %{conn: conn} do
    bond = listed_bond!()
    view = conflict_dialog(conn)

    view
    |> form("#security-dialog-form", security: %{coupon_frequency: "semi_annual"})
    |> render_submit()

    refute has_element?(view, "#security-dialog-form")
    assert assert_terms_kept(bond).coupon_frequency == "semi_annual"
  end

  # User story (#330, closing act on U7, finding 1):
  # As the operator merging a listing's online fields into a bond the
  # catalog already holds,
  # I want the merge to leave the bond's master data alone,
  # so that "Merge online fields" brings the listing's fields and nothing
  # else changes.
  #
  # Acceptance criteria:
  # - With the conflict shown and the bond section blank, "Merge online
  #   fields" keeps the coupon, its payment, the maturity, the issue date and
  #   the denomination, and writes no denomination currency.
  test "Merge online fields keeps a bond's master data the form left blank", %{conn: conn} do
    bond = listed_bond!()
    view = conflict_dialog(conn)

    # Every field of the form as the page holds it, the blank bond fields
    # and the preset currency select included.
    view |> form("#security-dialog-form") |> render_change()

    view
    |> element("#security-form-dialog button", "Merge online fields")
    |> render_click()

    refute has_element?(view, "#security-dialog-form")
    assert assert_terms_kept(bond).coupon_frequency == "annual"
  end
end
