defmodule PortfolixirWeb.SaleHindsightLiveTest do
  # "After the sale" (`PortfolixirWeb.SaleHindsightSection`) on a security's
  # Trades tab: one row per sale booking, the comparison in the address, the
  # four spans, the basis behind the ⓘ, no verdict word. A figure on the screen
  # is compared with the answer of `GET /api/v1/sales/hindsight` to the same
  # request. The section widget, which draws every security's sales with the
  # same parts, is dashboard_cashflow_widgets_test.exs. Every name and figure is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2, sell!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.SaleHindsightSection

  # The address of the tab that holds the section of `security`.
  defp tab(security), do: "/securities/#{security.id}?tab=trades"

  # The section's nodes, read once for several looks at one state.
  defp section(view), do: view |> element("#detail-sale-hindsight") |> document()

  # A sale's entry, one of its columns by the head's words, and what a span is
  # made of in the opened entry.
  defp entry(sale), do: "#detail-sale-hindsight-sales-#{sale.id}"
  defp column(sale, label), do: "#{entry(sale)} > td[data-label='#{label}']"
  defp detail(sale), do: "#{entry(sale)} > .entries__detail"

  defp span(sale, label),
    do: "#{detail(sale)} [data-role='hindsight-spans'] [data-span='#{label}']"

  # A column's figure, as the screen reads it.
  defp lead(view, sale, label), do: view |> section() |> text(column(sale, label))

  defp api_row(params, sale) do
    "/api/v1/sales/hindsight"
    |> api_data(params)
    |> Map.fetch!("rows")
    |> Enum.find(&(&1["sale_id"] == sale.id))
  end

  # What the API answers for one span of `sale` against `benchmark`.
  defp api_span(benchmark, sale, label) do
    params = if benchmark, do: %{"benchmark" => benchmark}, else: %{}
    Enum.find(api_row(params, sale)["spans"], &(&1["span"] == label))
  end

  # The API's block of the follow-on purchase of one sale (ADR-0057).
  defp api_block(sale), do: api_row(%{"include" => "reinvestment"}, sale)["reinvestment"]

  defp percent(string), do: string |> Decimal.new() |> Format.signed_percent()
  defp money(string), do: string |> Decimal.new() |> Format.decimal(2)
  defp signed_money(string), do: string |> Decimal.new() |> Format.signed_decimal(2)

  # The fund both worlds sell on 2025-01-15.
  defp sold_fund! do
    sold = create_security!(name: "Synthetic Sold Fund", ticker: "SSF")

    put_quotes!(sold, [
      {~D[2025-01-15], "100"},
      {~D[2025-02-14], "110"},
      {~D[2025-04-15], "120"},
      {~D[2026-01-15], "90"}
    ])

    sold
  end

  # A sale on 2025-01-15 whose 1m, 3m and 12m spans have passed, a flagged
  # benchmark with closes on the same days, a recent sale whose spans have
  # not ended, and a sale with no close at all. What has a quote was bought
  # before it is sold out, so nothing is held today (#1416, B2).
  defp world do
    world = base_world(name: "Hindsight Screen")

    sold = sold_fund!()
    buy!(world, sold, quantity: "10", price: "90", date: ~D[2024-12-02])
    sale = sell!(world, sold, quantity: "10", price: "101.50", date: ~D[2025-01-15])

    bench = create_security!(name: "Synthetic Bench Index", ticker: "SBI")
    {:ok, bench} = Catalog.update_security(Actor.owner_ui(), bench, %{is_benchmark: true})

    put_quotes!(bench, [
      {~D[2025-01-15], "200"},
      {~D[2025-02-14], "204"},
      {~D[2025-04-15], "210"},
      {~D[2026-01-15], "220"}
    ])

    recent_day = Date.add(Clock.today(), -3)
    recent_security = create_security!(name: "Synthetic Recent Fund", ticker: "SRF")
    put_quotes!(recent_security, [{recent_day, "40"}])
    buy!(world, recent_security, quantity: "1", price: "38", date: Date.add(recent_day, -5))
    recent = sell!(world, recent_security, quantity: "1", price: "40", date: recent_day)

    bare = create_security!(name: "Synthetic Unpriced Fund", ticker: "SUF")
    unpriced = sell!(world, bare, quantity: "2", price: "12", date: ~D[2025-06-02])

    %{
      world: world,
      sold: sold,
      sale: sale,
      bench: bench,
      recent_fund: recent_security,
      recent: recent,
      recent_day: recent_day,
      bare: bare,
      unpriced: unpriced
    }
  end

  # A fund held today, with closes on the sale's days.
  defp held_fund!(world) do
    held = create_security!(name: "Synthetic Held Fund", ticker: "SHLD")
    buy!(world, held, quantity: "4", price: "50", date: ~D[2024-12-02])

    put_quotes!(held, [
      {~D[2024-12-02], "50"},
      {~D[2025-01-15], "50"},
      {~D[2025-02-14], "55"},
      {~D[2025-04-15], "60"},
      {~D[2026-01-15], "40"}
    ])

    held
  end

  # A sale and the buys its proceeds went into (ADR-0057 §1), all from the
  # one cash account: the 2025-01-15 sale (10 x 101.50, fees 1.50, taxes
  # 10.00, so 1,003.50 of proceeds) pays a buy 5 days later in full (8 x
  # 100 + 2.00 fees = 802.00) and 201.50 of a 300.00 buy 21 days later. The
  # first bought fund has a close on every span's end; the second none after
  # April 2025, so the 12m and latest spans miss a close on the switched
  # side. A recent sale's proceeds pay a buy on its own day, so its spans
  # run. A third sale has no buy within 30 days.
  defp switch_world do
    world = base_world(name: "Switch Screen")

    sold = sold_fund!()

    sale =
      sell!(world, sold,
        quantity: "10",
        price: "101.50",
        fees: "1.50",
        taxes: "10.00",
        date: ~D[2025-01-15]
      )

    next = create_security!(name: "Synthetic Next Fund", ticker: "SNF")

    put_quotes!(next, [
      {~D[2025-01-20], "100"},
      {~D[2025-02-14], "105"},
      {~D[2025-04-15], "110"},
      {~D[2026-01-15], "120"}
    ])

    second = create_security!(name: "Synthetic Second Fund", ticker: "SSE")

    put_quotes!(second, [
      {~D[2025-02-05], "100"},
      {~D[2025-02-14], "102"},
      {~D[2025-04-15], "104"}
    ])

    buy!(world, next, quantity: "8", price: "100", fees: "2.00", date: ~D[2025-01-20])
    buy!(world, second, quantity: "3", price: "100", date: ~D[2025-02-05])

    recent_day = Date.add(Clock.today(), -3)
    recent_security = create_security!(name: "Synthetic Recent Fund", ticker: "SRF")
    put_quotes!(recent_security, [{recent_day, "40"}])
    recent = sell!(world, recent_security, quantity: "1", price: "40", date: recent_day)
    buy!(world, next, quantity: "1", price: "30", date: recent_day)

    alone = create_security!(name: "Synthetic Alone Fund", ticker: "SAF")
    put_quotes!(alone, [{~D[2025-06-02], "12"}])
    lone = sell!(world, alone, quantity: "2", price: "12", date: ~D[2025-06-02])

    %{
      sold: sold,
      sale: sale,
      recent_fund: recent_security,
      recent: recent,
      recent_day: recent_day,
      alone: alone,
      lone: lone
    }
  end

  # User story (V3, I18 modes 1 and 2, FR-50; the form is ADR-0062's third
  # amendment of 2027-01-01, points 2 and 3):
  # As the operator on one security's page,
  # I want a section "After the sale" under its closed trades with an entry per
  # sale booking, its four spans in columns and what each is made of when I open
  # the sale,
  # so that I see what each sale missed at any width without asking the agent.
  #
  # Acceptance criteria:
  # - /securities/:id?tab=trades carries the section under the closed trades
  #   with an h3 heading, only that security's sales (a sale with no matched buy
  #   too), each by its day, and no column for the security.
  # - With the flagged benchmark chosen, a span reads the difference, which is
  #   the API's for the same request (benchmark=security:<id>), to the displayed
  #   digit, in percentage points, as a difference of two returns is no
  #   percentage; the unit stands in the head. The opened sale has the two
  #   returns, the quantity, the booked price and the start close.
  # - A span that has not ended is a dash that says until when it runs; one the
  #   read cannot measure is a dash with the long reason. The opened sale has
  #   both in words.
  # - The ⓘ carries the computation basis; the section names what the spans are
  #   and that distributions are not included.
  test "the Trades tab shows an entry per sale with its four spans, as the API answers",
       %{conn: conn} do
    %{sold: sold, sale: sale, bench: bench} = world = world()
    compared = "&hindsight=security&hindsight_benchmark=#{bench.id}"

    {:ok, view, _html} = live(conn, tab(sold) <> compared)

    assert has_element?(view, "#detail-tab-panel-trades #detail-sale-hindsight")
    section = section(view)
    assert text(section, "h3") == "After the sale"
    assert sales(section) == ["detail-sale-hindsight-sales-#{sale.id}"]
    assert text(section, entry(sale) <> " .entries__plain") == Format.date(sale.date)

    assert texts(section, "thead th") ==
             ["Sale", "1M pp", "3M pp", "12M pp", "To date pp"]

    assert text(section, "[data-role='hindsight-measure']") == "Difference to the benchmark"

    api = api_span("security:#{bench.id}", sale, "1m")
    assert text(section, column(sale, "1M pp")) == percent(api["difference"])
    assert text(section, column(sale, "1M pp")) == "+8.0"

    assert span_figures(section, sale, "1m") == %{
             "Security %" => percent(api["security"]["return"]),
             "Benchmark %" => percent(api["benchmark"]["return"])
           }

    assert facts(section, sale) == [
             {"Quantity", "10"},
             {"Price EUR", "101.50"},
             {"Start close EUR", "100.00"}
           ]

    assert text(section, "[data-role='hindsight-info'] p") =~
             "One row per sale booking, not per FIFO lot"

    assert text(section, ".hs-legend") =~
             "Price return: distributions after the sale not included"

    {:ok, view, _html} = live(conn, tab(world.recent_fund) <> compared)
    section = section(view)
    until = Format.date(Date.shift(world.recent_day, month: 1))

    assert attribute(section, column(world.recent, "1M pp") <> " [title]", "title") ==
             "running until #{until}"

    assert text(section, span(world.recent, "1m")) == "1M running until #{until}"

    {:ok, view, _html} = live(conn, tab(world.bare) <> compared)
    section = section(view)
    assert sales(section) == ["detail-sale-hindsight-sales-#{world.unpriced.id}"]
    assert text(section, span(world.unpriced, "1m")) == "1M no start close"

    assert attribute(section, column(world.unpriced, "1M pp") <> " [title]", "title") ==
             "No close on the sale day and none in the 7 days before"

    assert {"Start close EUR", "no start close"} in facts(section, world.unpriced)
  end

  # What a span is made of in the opened sale: `%{its name => its figure}`.
  defp span_figures(section, sale, label) do
    for cell <- Floki.find(section, span(sale, label) <> " [data-label]"),
        into: %{},
        do: {cell |> Floki.attribute("data-label") |> hd(), text(cell)}
  end

  # The opened sale's own figures by name, in order.
  defp facts(section, sale) do
    for fact <- Floki.find(section, "#{detail(sale)} [data-role='hindsight-facts'] > div"),
        do: {text(fact, "dt"), text(fact, "dd")}
  end

  # The sales the section lists, in its order.
  defp sales(section),
    do: Floki.attribute(section, "tr[data-role='entry']", "id")

  # User story (V3; board 03 ①, the chooser as query state):
  # As the operator comparing a sale with something else,
  # I want to choose none, a fixed rate or a flagged security, and type a
  # rate and press Enter,
  # so that each span reads the difference to what I chose, and a rate I
  # mistyped is named, not computed and not a crash.
  #
  # Acceptance criteria:
  # - "None" reads each span's own price return in percent, as the API does
  #   without a benchmark, and the opened sale does not repeat it.
  # - "Fixed rate" opens the rate field; submitting "2.5 %" patches the
  #   address, which keeps its tab, with the rate as typed and each span reads
  #   the difference the API answers for benchmark=rate:0.025, made of the
  #   security's return and the rate's.
  # - A misspelled rate is named in an alert beside the field; the spans
  #   keep the security's own return.
  test "the chooser compares with none, a fixed rate and a flagged security", %{conn: conn} do
    %{sold: sold, sale: sale, bench: bench} = world()
    here = tab(sold)

    {:ok, view, _html} = live(conn, here)

    # The default with a flagged benchmark: that benchmark.
    assert has_element?(view, "[data-role='hindsight-compare'] a.is-active", "Security")
    assert has_element?(view, "select[name='benchmark'] option[selected]", bench.name)

    choose(view, "None")
    assert_patch(view, "#{here}&hindsight=none")
    own = api_span(nil, sale, "3m")
    assert lead(view, sale, "3M %") == percent(own["security"]["return"])
    assert lead(view, sale, "3M %") == "+20.0"
    assert view |> section() |> Floki.find(span(sale, "3m")) == []

    choose(view, "Fixed rate")
    assert_patch(view, "#{here}&hindsight=rate")

    type_rate(view, "2.5 %")
    assert_patch(view, "#{here}&hindsight=rate&hindsight_rate=2.5+%25")
    rated = api_span("rate:0.025", sale, "3m")
    assert lead(view, sale, "3M pp") == percent(rated["difference"])

    assert view |> section() |> span_figures(sale, "3m") == %{
             "Security %" => percent(rated["security"]["return"]),
             "Fixed rate %" => percent(rated["benchmark"]["return"])
           }

    refute has_element?(view, "[data-role='hindsight-rate-error']")

    type_rate(view, "2,5x")
    assert has_element?(view, "[data-role='hindsight-rate-error'][role='alert']")
    assert lead(view, sale, "3M %") == percent(own["security"]["return"])

    choose(view, "Security")

    view
    |> form("form[data-role='hindsight-benchmark-form']", %{"benchmark" => "#{bench.id}"})
    |> render_change()

    assert_patch(view, "#{here}&hindsight=security&hindsight_benchmark=#{bench.id}")
    by_bench = api_span("security:#{bench.id}", sale, "3m")
    assert lead(view, sale, "3M pp") == percent(by_bench["difference"])
  end

  # User story (closing act, UAT persona on V3):
  # As the operator typing the rate as I would write it,
  # I want „2,5 %“ in the fixed-rate field to be read as 2.5,
  # so that the percent sign the label already names does not turn the
  # rate into an error.
  #
  # Acceptance criteria:
  # - A rate reads with either separator, and with one trailing percent
  #   sign, with or without spaces around it, the page's no-break space among them,
  #   as the number before it.
  # - Anything else is refused: a sign alone, text after the sign, a rate
  #   beyond the engine's bound, an exponent, a word.
  test "a fixed rate is read with or without its percent sign" do
    for {typed, rate} <- [
          {"3", "0.03"},
          {"3,5", "0.035"},
          {"2,5 %", "0.025"},
          {"2,5\u00A0%", "0.025"},
          {"2.5%", "0.025"},
          {" 2.5 % ", "0.025"},
          {"3 %", "0.03"},
          {"−2,5\u00A0%", "-0.025"},
          {"%", :error},
          {"2,5x", :error},
          {"2,5 %x", :error},
          {"% 2,5x", :error},
          {"5000", :error},
          {"5000 %", :error},
          {"1e999", :error},
          {"abc", :error}
        ] do
      read =
        with {:ok, fraction} <- SaleHindsightSection.parse_rate(typed),
             do: fraction |> Decimal.normalize() |> Decimal.to_string(:normal)

      assert read == rate, "#{inspect(typed)} is read as #{inspect(read)}"
    end
  end

  # User story (V3; a link handed over):
  # As the operator sending myself or the agent a link to a comparison,
  # I want the address to carry the chooser,
  # so that the link opens the same comparison, and a link with a rate
  # nobody can compute says so rather than crashing.
  #
  # Acceptance criteria:
  # - ?tab=trades&hindsight=rate&hindsight_rate=3 opens with "Fixed rate"
  #   chosen, the field reading 3 and the difference the API answers for
  #   rate:0.03.
  # - An invalid rate in the address is named in the alert, the page renders.
  # - Without a flagged benchmark "Security" shows the shipped hint.
  test "a link carries the chooser, and an invalid rate in it is named", %{conn: conn} do
    %{sold: sold, sale: sale, bench: bench} = world()
    here = tab(sold)

    {:ok, view, _html} = live(conn, "#{here}&hindsight=rate&hindsight_rate=3")
    assert has_element?(view, "[data-role='hindsight-compare'] a.is-active", "Fixed rate")
    assert has_element?(view, "input[name='rate'][value='3']")
    rated = api_span("rate:0.03", sale, "1m")
    assert lead(view, sale, "1M pp") == percent(rated["difference"])

    render_patch(view, "#{here}&hindsight=rate&hindsight_rate=1e999")
    assert has_element?(view, "[data-role='hindsight-rate-error'][role='alert']")

    {:ok, _bench} = Catalog.update_security(Actor.owner_ui(), bench, %{is_benchmark: false})
    render_patch(view, "#{here}&hindsight=security")

    assert view |> section() |> text("[data-role='benchmark-none']") =~
             "No benchmark securities yet"
  end

  # User story (V3; board 03, "what it does not build"; AGENTS.md: no
  # advice):
  # As the owner holding the line between a figure and a verdict,
  # I want the section in German with the board's words and no verdict,
  # so that it reports what the price did and never says a sale was wrong.
  #
  # Acceptance criteria:
  # - In German the section reads "Nach dem Verkauf", the chooser
  #   "Vergleich: Ohne · Fester Zins · Wertpapier", the heads "1M Pp · 3M Pp ·
  #   12M Pp · Bis heute Pp", a running span "läuft", a missing start "kein
  #   Startkurs".
  # - No verdict word appears in the section: too early, too late, right,
  #   wrong, mistake, missed out, better, worse (nor their German).
  # - Mode 3 (R3, ADR-0057 §5), in English and in German, carries none
  #   either, and speaks German: „Anschlusskauf“, „Angelegt“, „Keine
  #   Anschlusskäufe gefunden“.
  test "the section speaks German and carries no verdict", %{conn: conn} do
    world = world()
    switch = switch_world()
    shown = fn address -> conn |> live(address) |> elem(1) |> section() end

    german = shown.(tab(world.recent_fund) <> "&locale=de")
    assert text(german, "h3") == "Nach dem Verkauf"

    assert text(german, "[data-role='hindsight-compare']") =~
             "Vergleich Ohne Fester Zins Wertpapier Anschlusskauf"

    assert text(german, "thead") == "Verkauf 1M Pp 3M Pp 12M Pp Bis heute Pp"
    assert text(german, span(world.recent, "3m")) =~ "läuft"
    refute_verdict(german)

    german = shown.(tab(world.bare) <> "&locale=de")
    assert text(german, span(world.unpriced, "1m")) =~ "kein Startkurs"
    refute_verdict(german)

    german = shown.(tab(switch.sold) <> "&hindsight=reinvestment&locale=de")
    assert text(german, "thead") == "Verkauf 1M EUR 3M EUR 12M EUR Bis heute EUR"
    assert text(german, detail(switch.sale) <> " [data-role='hindsight-facts']") =~ "Angelegt EUR"
    assert text(german, detail(switch.sale) <> " [data-role='hindsight-buys']") =~ "20.01.2025"

    assert text(german, "[data-role='hindsight-info'] p") =~
             "der letzte zählt anteilig; Verkäufe und Käufe desselben Tages teilen anteilig."

    refute_verdict(german)

    german = shown.(tab(switch.alone) <> "&hindsight=reinvestment&locale=de")

    assert text(german, entry(switch.lone) <> " .entries__note") =~
             "Keine Anschlusskäufe gefunden"

    refute_verdict(german)

    english = shown.(tab(switch.sold) <> "&hindsight=reinvestment")
    assert text(english, detail(switch.sale)) =~ "Invested"
    refute_verdict(english)
  end

  @verdicts [
    "too early",
    "too late",
    "wrong",
    "mistake",
    "missed out",
    "better",
    "worse",
    "zu früh",
    "zu spät",
    "richtig",
    "falsch",
    "fehler",
    "besser",
    "schlechter",
    "verpasst"
  ]

  defp refute_verdict(section) do
    shown = section |> text() |> String.downcase()
    for word <- @verdicts, do: refute(shown =~ word, word)
  end

  # User story (R3, I18 mode 3; ADR-0057 §6; board 03 frame m3):
  # As the operator who sold one thing and bought another with the money,
  # I want the chooser's fourth comparison „Anschlusskauf“ to set each sale
  # against the buys its proceeds went into, per span,
  # so that I see what the switch did, with its fees, its taxes and the
  # days to the first buy, without asking the agent.
  #
  # Acceptance criteria:
  # - With hindsight=reinvestment a span reads the difference switched − kept in
  #   EUR, the API's for include=reinvestment; the exact amount is its tooltip,
  #   and the unit stands in the head.
  # - The opened sale has what was invested and its share of the proceeds; per
  #   span what was kept and what it was switched to, and its costs, each in a
  #   column of its own, whose head says what the difference did with it: the fees
  #   inside it, the sale's taxes added back, the buys' income not added.
  # - It has the buys too: name, date, the days after the sale, the amount
  #   taken, and of a buy funded in part the whole amount.
  # - A span not ended says until when it runs; one the read cannot measure its
  #   reason and the side it is missing on; a sale with no follow-on purchase
  #   says why in words under its name, without being opened.
  # - The ⓘ and the legend add mode 3's basis.
  test "Follow-on purchase sets each sale against the buys its money went into, as the API answers",
       %{conn: conn} do
    %{sale: sale, recent: recent, recent_day: recent_day, lone: lone} = world = switch_world()

    {:ok, view, _html} = live(conn, "#{tab(world.sold)}&hindsight=reinvestment")
    assert has_element?(view, "[data-role='hindsight-compare'] a.is-active", "Follow-on purchase")
    section = section(view)

    block = api_block(sale)
    assert block["status"] == "matched"
    one = Enum.find(block["spans"], &(&1["span"] == "1m"))
    three = Enum.find(block["spans"], &(&1["span"] == "3m"))

    assert text(section, column(sale, "1M EUR") <> " .whole-amount__exact") ==
             signed_money(one["difference"])

    assert signed_money(one["difference"]) =~ "44.47"

    assert span_figures(section, sale, "1m") == %{
             "Kept EUR" => money(one["kept"]),
             "Switched EUR" => money(one["switched"])
           }

    assert cost_figures(section, sale, "3m") == %{
             "Fees, included EUR" => money(three["fees_inside"]),
             "Taxes, added back EUR" => money(three["taxes_apart"]),
             "Income, not added EUR" => money(three["income_apart"])
           }

    # What the three heads say adds up to the difference.
    [kept, switched, taxes, difference] =
      for key <- ~w(kept switched taxes_apart difference), do: Decimal.new(three[key])

    assert Decimal.positive?(taxes)
    assert switched |> Decimal.add(taxes) |> Decimal.sub(kept) |> Decimal.equal?(difference)

    assert money(three["fees_inside"]) == "3.50"

    assert facts(section, sale) == [
             {"Quantity", "10"},
             {"Price EUR", "101.50"},
             {"Invested EUR", "1,003.50"},
             {"Share of the proceeds %", "100.0"}
           ]

    assert text(section, span(sale, "12m")) == "12M no end close, switched side"

    assert attribute(section, column(sale, "12M EUR") <> " [title]", "title") ==
             "No close at the span's end and none in the 7 days before"

    assert block["days_to_first_buy"] == 5

    assert for(
             buy <- Floki.find(section, "#{detail(sale)} [data-role='hindsight-buys'] > div"),
             do: {text(buy, "dt"), text(buy, "dd")}
           ) == [
             {"Synthetic Next Fund bought #{Format.date(~D[2025-01-20])} (5 days after the sale)",
              "802.00"},
             {"Synthetic Second Fund bought #{Format.date(~D[2025-02-05])} (21 days after the " <>
                "sale), pro rata of 300.00 EUR", "201.50"}
           ]

    # ADR-0057 as amended: sales and buys on one day share pro rata, never
    # in booking order.
    info = text(section, "[data-role='hindsight-info'] p")
    assert info =~ "Follow-on purchase: the buys from the sale's cash account"

    assert info =~
             "the last one counts pro rata; sales and buys on the same day share pro rata."

    assert text(section, "[data-role='hindsight-measure']") ==
             "Difference switched − kept, in EUR"

    assert text(section, ".hs-legend") =~ "both before tax"

    {:ok, view, _html} = live(conn, "#{tab(world.recent_fund)}&hindsight=reinvestment")
    section = section(view)
    assert {"Share of the proceeds %", "75.0"} in facts(section, recent)

    assert text(section, span(recent, "1m")) ==
             "1M running until #{Format.date(Date.shift(recent_day, month: 1))}"

    assert Floki.find(section, detail(recent) <> " [data-role='hindsight-costs']") == []

    {:ok, view, _html} = live(conn, "#{tab(world.alone)}&hindsight=reinvestment")
    section = section(view)

    assert api_block(lone)["reason"] == "no_buy_within_30_days"

    assert text(section, entry(lone) <> " .entries__note") ==
             "No follow-on purchases found: no buy from the sale's cash account within 30 days of the sale day"

    assert Floki.find(section, detail(lone) <> " [data-role='hindsight-spans']") == []
  end

  # A measured span's costs in the opened sale: `%{its name => its figure}`.
  defp cost_figures(section, sale, label) do
    costs = "#{detail(sale)} [data-role='hindsight-costs'] [data-span='#{label}'] [data-label]"

    for cell <- Floki.find(section, costs),
        into: %{},
        do: {cell |> Floki.attribute("data-label") |> hd(), text(cell)}
  end

  # User story (R3; the chooser's state is the address):
  # As the operator handing a link to the switch comparison to myself or
  # the agent,
  # I want the fourth choice to live in the address,
  # so that the link opens it again, and an address nobody wrote does not
  # crash the page.
  #
  # Acceptance criteria:
  # - Choosing „Follow-on purchase“ patches hindsight=reinvestment; „None“
  #   from there drops the buys.
  # - An unknown hindsight value (misspelled, upper case, empty) opens the
  #   default comparison.
  # - A link opens it, with the sale's buys.
  test "the fourth choice is part of the address, and an unknown one falls back",
       %{conn: conn} do
    %{sold: sold, sale: sale} = switch_world()

    here = tab(sold)

    {:ok, view, _html} = live(conn, here)
    assert has_element?(view, "[data-role='hindsight-compare'] a.is-active", "None")

    choose(view, "Follow-on purchase")
    assert_patch(view, "#{here}&hindsight=reinvestment")
    assert has_element?(view, detail(sale) <> " [data-role='hindsight-buys']")

    choose(view, "None")
    assert_patch(view, "#{here}&hindsight=none")
    refute has_element?(view, "[data-role='hindsight-buys']")

    for value <- ["Reinvestment", "reinvest", "", "%00"] do
      render_patch(view, "#{here}&hindsight=#{value}")
      assert has_element?(view, "[data-role='hindsight-compare'] a.is-active", "None"), value
      refute has_element?(view, "[data-role='hindsight-buys']"), value
    end

    {:ok, view, _html} = live(conn, "#{here}&hindsight=reinvestment")

    assert has_element?(
             view,
             "[data-role='hindsight-compare'] a.is-active",
             "Follow-on purchase"
           )

    assert view |> section() |> text(detail(sale)) =~ "Synthetic Next Fund"
  end

  # User story (P1 x V3/R3, the closing act's finding 1):
  # As the operator who switched the privacy mode on before sharing my
  # screen,
  # I want "After the sale" to render in each of its four comparisons, its
  # amounts and quantities as bars,
  # so that the mode neither crashes the page nor shows what a sale was.
  #
  # Acceptance criteria:
  # - The tab renders with the mode on in the comparisons none, a fixed rate, a
  #   flagged security and the follow-on purchase.
  # - No sale price, quantity, start close, invested amount, buy amount,
  #   difference, fee or tax shows, in the text or a cell's title; each is
  #   the bar, and none is drawn as the text „••••“.
  # - Names and percentages stay: a span's return, a fixed rate's percent,
  #   the invested share.
  test "with the privacy mode on, every comparison renders and shows no amount", %{conn: conn} do
    %{sold: sold, sale: sale, bench: bench} = world()
    switch = switch_world()
    here = tab(sold)
    conn = put_preference_cookie(conn, "portfolixir_privacy", "on")

    {:ok, view, _html} = live(conn, "#{here}&hindsight=none")
    assert_masked(view)

    render_patch(view, "#{here}&hindsight=security&hindsight_benchmark=#{bench.id}")
    assert_masked(view)

    render_patch(view, "#{here}&hindsight=rate&hindsight_rate=3")
    section = assert_masked(view)
    assert text(section, "[data-role='hindsight-measure']") =~ "Difference to 3.00% p.a."
    assert text(section, column(sale, "3M pp")) =~ ~r/\d/

    {:ok, view, _html} = live(conn, "#{tab(switch.sold)}&hindsight=reinvestment")
    section = assert_masked(view)
    assert text(section, detail(switch.sale)) =~ "Synthetic Next Fund"

    assert {"Share of the proceeds %", "100.0"} in facts(section, switch.sale)
  end

  # What the two sales of 2025-01-15 show with the mode off: quantity and
  # price, start close; the proceeds, the two buys, 1,100.00 kept and 1,144.47
  # switched after a month, the fees and the taxes.
  @amounts ["10 ×", "101.50", "100.00", "1,003.50", "802.00", "201.50"] ++
             ["300.00", "1,100.00", "1,144.47", "44.47", "3.50", "10.00"]

  # The section's figures are bars: no amount stands in its markup, as text
  # or in an attribute, and none is drawn as its stand-in text. Answers the
  # section's nodes.
  defp assert_masked(view) do
    section = section(view)
    html = Floki.raw_html(section)

    assert Enum.filter(@amounts, &(html =~ &1)) == []
    assert html =~ "pf-mask", "no figure is drawn as the bar"
    refute text(section) =~ "••••", "a hidden figure is drawn as text"
    section
  end

  # User story (#1416, B2; ADR-0046's amendment of 2026-11-07, point 3;
  # ADR-0058 F5; board 02 ③, Q1 A):
  # As the operator asking what a sale missed against a fund I hold,
  # I want „Nach dem Verkauf“'s select to offer the flagged benchmarks and
  # then the securities I hold today, as two labelled groups,
  # so that I pick my own fund and each span reads the difference to it,
  # the same the API answers.
  #
  # Acceptance criteria:
  # - The select carries the optgroups „Benchmarks“ (flagged, with a
  #   quote) then „In holdings“ (held today, with a quote, unflagged), by
  #   name; its default stays the first flagged security.
  # - Two held funds of one name carry what tells them apart, as every other
  #   picker does (PortfolixirWeb.SecurityNames).
  # - Choosing the held fund patches the address with
  #   hindsight_benchmark=<id>, the select shows it chosen, never dropped to
  #   the first flagged benchmark, and the 3m span reads the difference
  #   GET /api/v1/sales/hindsight answers for benchmark=security:<id>.
  test "the select offers the held funds after the benchmarks and compares with the one picked",
       %{conn: conn} do
    %{world: world, sold: sold, sale: sale, bench: bench} = world()
    here = tab(sold)
    held = held_fund!(world)

    for isin <- ["XSH1TWIN0015", "XSH1TWIN0023"] do
      twin = create_security!(name: "Synthetic Twin Fund", ticker: nil, isin: isin)
      buy!(world, twin, quantity: "1", price: "10", date: ~D[2024-12-02])
      put_quotes!(twin, [{~D[2025-01-15], "10"}])
    end

    {:ok, view, _html} = live(conn, here)

    assert select_groups(view) == [
             {"Benchmarks", ["Synthetic Bench Index"]},
             {"In holdings",
              [
                "Synthetic Held Fund",
                "Synthetic Twin Fund · XSH1TWIN0015",
                "Synthetic Twin Fund · XSH1TWIN0023"
              ]}
           ]

    assert has_element?(view, "select[name='benchmark'] option[selected]", bench.name)

    view
    |> form("form[data-role='hindsight-benchmark-form']", %{"benchmark" => "#{held.id}"})
    |> render_change()

    assert_patch(view, "#{here}&hindsight=security&hindsight_benchmark=#{held.id}")
    assert has_element?(view, "select[name='benchmark'] option[selected]", held.name)
    by_held = api_span("security:#{held.id}", sale, "3m")
    assert lead(view, sale, "3M pp") == percent(by_held["difference"])
  end

  # Acceptance criteria (#1416, B2; ADR-0058 F5):
  # - A link naming an unheld security with a quote, which the API takes,
  #   opens with it chosen and compared, in a third group, so the select
  #   shows what is compared.
  # - A flagged fund that is also held is offered once, under „Benchmarks“.
  # - In German the groups read „Benchmarks“, „Im Bestand“, „Weitere“.
  test "a quoted security in the link stays chosen; a held benchmark is listed once",
       %{conn: conn} do
    %{world: world, sold: sold, sale: sale, bench: bench} = world()
    held_fund!(world)
    buy!(world, bench, quantity: "1", price: "200", date: ~D[2024-12-02])
    watched = create_security!(name: "Synthetic Watched Fund", ticker: "SWTF")
    put_quotes!(watched, [{~D[2025-01-15], "10"}, {~D[2025-04-15], "12"}])
    link = "#{tab(sold)}&hindsight=security&hindsight_benchmark=#{watched.id}"

    {:ok, view, _html} = live(conn, link)
    assert has_element?(view, "select[name='benchmark'] option[selected]", watched.name)
    by_watched = api_span("security:#{watched.id}", sale, "3m")
    assert lead(view, sale, "3M pp") == percent(by_watched["difference"])

    {:ok, view, _html} = live(conn, link <> "&locale=de")

    assert select_groups(view) == [
             {"Benchmarks", ["Synthetic Bench Index"]},
             {"Im Bestand", ["Synthetic Held Fund"]},
             {"Weitere", ["Synthetic Watched Fund"]}
           ]
  end

  defp choose(view, label),
    do: view |> element("[data-role='hindsight-compare'] a", label) |> render_click()

  defp type_rate(view, text),
    do:
      view
      |> form("form[data-role='hindsight-rate-form']", %{"rate" => text})
      |> render_submit()

  # The select's groups in order, each with its options' names.
  defp select_groups(view) do
    for group <- view |> section() |> Floki.find("select[name='benchmark'] optgroup"),
        do: {attribute(group, "optgroup", "label"), texts(group, "option")}
  end
end
