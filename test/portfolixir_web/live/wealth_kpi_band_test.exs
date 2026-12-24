defmodule PortfolixirWeb.WealthKpiBandTest do
  # Wealth's key figures: the band over the tab „Holdings“, and the one line
  # the other tab has in its place. How the figures are computed is
  # test/portfolixir/portfolios/valuation_test.exs and performance_test.exs,
  # the widget with the same figures dashboard_holdings_widgets_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book_cash!: 4,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      view!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, node!: 2, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock

  # 1,000 EUR paid in `days` ago, `quantity` units of a fund bought for 100
  # each on that day, the rest left as cash; today the fund closes at `close`.
  defp world!(days, quantity, close) do
    world = base_world(name: "Home", cash_name: "Giro", depot_name: "Depot")
    fund = create_security!(name: "World ETF")
    start = days_ago(days)

    deposit!(world, "1000", start)
    buy!(world, fund, quantity: quantity, price: "100", date: start)
    put_quotes!(fund, [{start, "100"}, {Clock.today(), close}])
    Map.put(world, :fund, fund)
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # A card's figure and the class that colours it, if one does.
  defp toned(page, selector) do
    tone = Enum.filter(classes(page, selector), &String.starts_with?(&1, "is-"))
    {text(page, selector), tone}
  end

  # User story (#797, review C1; #568, ADR-0034; #1086; WCAG 1.4.13):
  # As the operator reading what my wealth is and how it has developed,
  # I want three lead figures over four supporting ones, each with its name,
  # its currency as a small suffix, a second figure under it, and a tip that
  # says what it measures,
  # so that no value wraps, none merges two figures, and a return is never
  # read as a multiple of what I put in.
  #
  # Acceptance criteria:
  # - The band carries the id its rule for the phone names (measured in
  #   test/browser/page_layout_test.exs), and its cards stand in the two
  #   tiers.
  # - The opening value and the net flows are two figures with a name each; a
  #   no-break space keeps the "·" of their label on the first word's line.
  # - A period under a year shows the money-weighted return as MWR, not
  #   annualized, on the card and on its tip's button.
  # - Each tip describes its card; the money-weighted return's says whose
  #   return it is, the base currency's, exchange rates included (ADR-0034
  #   §3), in the page's language.
  # - The two headline amounts count up to the exact figure.
  test "the band is three lead figures over four supporting ones, each explained", %{conn: conn} do
    # 8 × 110 = 880 beside 200 in cash; 1,080 made of 1,000 is 8 %.
    world!(10, "8", "110")
    page = open(conn, "/portfolio")

    tiers = [
      {".kpi-band__lead", "stat--lead", ~w(kpi-total kpi-ttwror kpi-irr)},
      {".kpi-band__support", "stat--compact",
       ~w(kpi-securities kpi-cash kpi-invested kpi-multiple)}
    ]

    for {tier, look, cards} <- tiers do
      drawn = page |> document() |> Floki.find("section#portfolio-kpis.kpi-band > #{tier} > *")
      assert Enum.map(drawn, &attribute(&1, "article.stat.#{look}", "id")) == cards
    end

    for {card, label, value, below} <- [
          {"kpi-total", "Total incl. cash", "1,080.00 EUR", "Securities 880.00 · Cash 200.00"},
          {"kpi-ttwror", "TTWROR (1Y)", "+8.0%", "+80.00 EUR in the period"},
          {"kpi-securities", "Securities", "880.00 EUR", nil},
          {"kpi-cash", "Cash quote", "18.5%", "200.00 EUR cash"},
          {"kpi-invested", "Opening value\u00A0· net flows (1Y)", "0.00 EUR",
           "net flows +1,000.00 EUR"},
          {"kpi-multiple", "Wealth multiple (1Y)", "×1.08", nil}
        ] do
      drawn = node!(page, "##{card}")

      assert {card, text(drawn, "article > span, .stat__head > span"), text(drawn, "strong"),
              List.first(texts(drawn, ".stat__sub"))} == {card, label, value, below}
    end

    assert text(page, "#kpi-irr .stat__head > span") == "MWR (1Y)"
    assert text(page, "#kpi-irr strong") == "+8.0%"
    assert text(page, "#kpi-irr .stat__sub") =~ ~r/^not annualized · as of \d/
    refute text(page, "#tip-irr") =~ "held no money"

    assert texts(page, "#portfolio-kpis strong .value-suffix") == ["EUR", "EUR", "EUR"]

    for {card, exact} <- [{"kpi-total", "1080"}, {"kpi-securities", "880"}] do
      count = "#count-#{card}[phx-hook='CountUp'][data-decimals='2']"
      assert Decimal.equal?(attribute(page, count, "data-count-to"), exact), card
    end

    for {card, name, says} <- [
          {"kpi-ttwror", "TTWROR info",
           "time-weighted return for the selected period (not annualized)"},
          {"kpi-irr", "MWR info", "money-weighted return, annualized"},
          {"kpi-irr", "MWR info",
           "Both are the return in the base currency, exchange-rate changes included."},
          {"kpi-cash", "Cash quote info",
           "deployable cash ÷ (securities value + deployable cash)"},
          {"kpi-invested", "Invested capital info",
           "value at the period start plus net external flows"},
          {"kpi-multiple", "Wealth multiple info", "end value ÷ invested capital"}
        ] do
      tip = "##{card} details > [role='tooltip']"
      assert attribute(page, "##{card} details > summary", "aria-label") == name
      assert text(page, tip) =~ says

      assert attribute(page, "##{card}[role='group']", "aria-describedby") ==
               attribute(page, tip, "id")
    end

    assert conn |> german() |> open("/portfolio") |> text("#tip-irr") =~
             "Beide sind die Rendite in der Basiswährung, Wechselkursänderungen eingeschlossen."
  end

  # User story (#1670, ADR-0034, amendment of 2026-12-24):
  # As the operator whose money was in the period for three days,
  # I want the band to say why it states no money-weighted return,
  # so that I neither read three days as a year nor take the dash for a fault.
  #
  # Acceptance criteria:
  # - The card reads „—“ and, in words, that the period has days without
  #   money; its ⓘ says the rule. The result and the TTWROR beside it stay.
  # - A benchmark's row says the same in place of its MWR pair, and so does
  #   the comparison's ⓘ.
  test "the band says why a period with days without money states no MWR", %{conn: conn} do
    world = base_world(name: "Late", cash_name: "Giro", depot_name: "Depot")
    fund = create_security!(name: "World ETF")

    deposit!(world, "1000", day(-200))
    book_cash!(world, "removal", "1000", day(-190))
    deposit!(world, "1000", day(-3))
    buy!(world, fund, quantity: "10", price: "100", date: day(-3))
    put_quotes!(fund, [{day(-3), "100"}, {day(0), "101"}])

    page = open(conn, "/portfolio?benchmark_rate=2")
    words = "no figure, days without money"
    rule = "held no money on more than one in twenty of its days"

    assert text(page, "#kpi-irr .stat__head > span") == "MWR (1Y)"
    assert text(page, "#kpi-irr strong") == "—"
    assert texts(page, "#kpi-irr .stat__sub") == [words]
    assert text(page, "#tip-irr") =~ rule

    assert text(page, "#kpi-ttwror strong") == "+1.0%"
    assert text(page, "#kpi-ttwror .stat__sub") == "+10.00 EUR in the period"

    assert text(page, "[data-role='benchmark-irr']") == "MWR: " <> words
    assert text(page, "#tip-benchmark") =~ rule
  end

  # User story (ADR-0034, amendment of 2026-12-24; ADR-0046):
  # As the operator beside a savings account at 2 %,
  # I want the row to state the MWR of the side that has one,
  # so that my loss is not told as days on which the account held no money.
  #
  # Acceptance criteria (1000 paid in, 200 days):
  # - All of it lost on the tenth day: the account's +1.1 % beside a dash, and
  #   the ⓘ says nothing of days without money.
  # - Doubled half-way and 1500 paid out: +217.1 % beside the dash of an
  #   account that would owe 495 from then on; the ⓘ says the rule.
  test "one side without money leaves the other its MWR", %{conn: conn} do
    for {name, booked, pair, rule?} <- [
          {"a loss of everything", [{"fee", "1000", -190}], "MWR: — vs +1.1%", false},
          {"a payout beyond the account", [{"interest", "1000", -100}, {"removal", "1500", -100}],
           "MWR: +217.1% vs —", true}
        ] do
      world = base_world(name: name, cash_name: name)
      deposit!(world, "1000", day(-200))
      for {type, sum, on} <- booked, do: book_cash!(world, type, sum, day(on))

      view = view_over!([], [world.cash])
      page = open(conn, "/portfolio?benchmark_rate=2&view=#{view.id}")

      assert {name, text(page, "[data-role='benchmark-irr']")} == {name, pair}
      assert {name, text(page, "#tip-benchmark") =~ "held no money on more than"} == {name, rule?}
    end
  end

  # User story (#797):
  # As the operator on Wealth's tab „Allocation & targets“,
  # I want the total, the cash quote and the return on one line that leads to
  # the rest,
  # so that the tab begins with the allocation and repeats no band.
  #
  # Acceptance criteria:
  # - The line stands in the band's place, in the page's language; its link
  #   opens Holdings on the view I picked.
  test "the Allocation tab carries one line in the band's place", %{conn: conn} do
    world!(10, "8", "110")
    mine = view!("Mine", :all)
    picked = conn |> german() |> put_req_header("sec-fetch-site", "same-origin")

    for {conn, query, line, href} <- [
          {conn, "",
           "Total incl. cash 1,080.00 EUR Cash quote 18.5% TTWROR 1Y +8.0% " <>
             "All key figures → Holdings", "/portfolio"},
          {picked, "&view=#{mine.id}",
           "Gesamt inkl. Cash 1.080,00 EUR Cashquote 18,5% TTWROR 1J +8,0% " <>
             "Alle Kennzahlen → Bestände", "/portfolio?view=#{mine.id}"}
        ] do
      page = open(conn, "/portfolio?tab=allocation" <> query)
      assert text(page, "[data-role='kpi-summary']") == line
      assert attribute(page, "[data-role='kpi-summary'] a", "href") == href
      assert texts(page, ".kpi-band, #kpi-total") == []
    end
  end

  # User story (UX-DR7, issue 637):
  # As the operator scanning the band,
  # I want what can fall to carry its sign and the colour of a gain or a loss,
  # so that a loss never stands in the accent, and reads as one without colour
  # too.
  #
  # Acceptance criteria:
  # - The two returns, the gain and the net flows carry both; an amount that
  #   is merely large carries neither.
  test "a gain and a loss carry their sign and their colour", %{conn: conn} do
    world = world!(30, "10", "90")

    for {close, total, rate, gain, tone} <- [
          {"90", "900.00 EUR", "-10.0%", "-100.00", "is-negative"},
          {"120", "1,200.00 EUR", "+20.0%", "+200.00", "is-positive"}
        ] do
      put_quotes!(world.fund, [{Clock.today(), close}])
      page = open(conn, "/portfolio")

      assert {close, toned(page, "#kpi-ttwror strong")} == {close, {rate, [tone]}}
      assert {close, toned(page, "#kpi-irr strong")} == {close, {rate, [tone]}}
      assert {close, toned(page, "#kpi-ttwror .stat__sub b")} == {close, {gain, [tone]}}
      assert toned(page, "#kpi-invested .stat__sub b") == {"+1,000.00", ["is-positive"]}
      assert toned(page, "#kpi-total strong") == {total, []}
      assert toned(page, "#kpi-securities strong") == {total, []}
    end
  end

  # User story (#568, ADR-0034 §3):
  # As the operator who has taken out what I had put in,
  # I want the wealth multiple to say that there is none,
  # so that a division by nothing is no figure.
  test "a wealth multiple of nothing invested reads n/a", %{conn: conn} do
    world = world!(10, "8", "110")
    book_cash!(world, "removal", "1000", days_ago(5))

    page = open(conn, "/portfolio")
    assert text(page, "#kpi-multiple strong") == "n/a"
    assert text(page, "#kpi-invested .stat__sub") == "net flows 0.00 EUR"
  end

  # User story (#568, ADR-0034 §2; #797):
  # As the operator reading a period of a year or more,
  # I want the money-weighted return per year, under the name IRR,
  # so that it is not mistaken for the return of the whole period.
  test "from a year on the money-weighted return is the IRR, annualized", %{conn: conn} do
    world!(400, "10", "110")
    page = open(conn, "/portfolio")

    assert text(page, "#kpi-irr .stat__head > span") == "IRR (1Y)"
    assert attribute(page, "#kpi-irr details > summary", "aria-label") == "IRR info"
    assert text(page, "#kpi-irr strong") == "+10.0%"
    assert text(page, "#kpi-irr .stat__sub") =~ ~r/^annualized · as of \d/
    assert text(page, "#kpi-invested strong") == "1,000.00 EUR"
  end

  # User story (G12, #889; ADR-0034 §2):
  # As the operator whose wealth grew ten-thousandfold in a year, past the
  # rate the money-weighted return is computed to,
  # I want Wealth to open without that one figure,
  # so that one oddity does not take the page and every other figure with it.
  test "a money-weighted return that cannot be computed is a dash", %{conn: conn} do
    world!(400, "10", "1000000")
    page = open(conn, "/portfolio")

    assert text(page, "#kpi-irr strong.stat-empty") == "—"
    assert texts(page, "#kpi-irr .stat__sub") == []
    assert text(page, "#kpi-total strong") == "10,000,000.00 EUR"
    assert text(page, "#kpi-ttwror strong") == "+999,900.0%"
  end
end
