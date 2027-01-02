defmodule PortfolixirWeb.RiskLiveTest do
  # What a metric's card says for each state stands with its module, in
  # test/portfolixir_web/dashboard/widgets/risk_lens_test.exs; the operator's
  # own rules on this page in risk_policy_rules_live_test.exs, the crashes in
  # risk_crashes_live_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [has_element?: 2, has_element?: 3, render: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, lines: 2, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, day: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Portfolios.Risk
  alias PortfolixirWeb.Format

  # Two stocks and an ETF with 71 daily closes: every metric needs 20 days
  # of returns, a pair of names 60.
  defp risk_world! do
    world = base_world()
    deposit!(world, "10000", day(-70))

    [big, _small, etf] =
      for {name, ticker, class, quantity, close} <- [
            {"Nordic Timber Holdings AB", "NTH", "equity", "20", &(100 + rem(&1, 7))},
            {"Helios Solar Systems SE", "HSS", "equity", "5", &(100 - rem(&1, 5))},
            {"Meridian Global Equity ETF", "MGE", "etf", "70", &(100 + rem(&1, 3))}
          ] do
        security = create_security!(name: name, ticker: ticker, asset_class: class)
        buy!(world, security, quantity: quantity, price: "100", date: day(-70))
        put_quotes!(security, for(offset <- -70..0, do: {day(offset), close.(offset)}))
        security
      end

    Map.merge(world, %{big: big, etf: etf})
  end

  # User story (FR-8/FR-9/FR-10 and FR-40, ADR-0047 §9, Sprint 14 D-2 / E1-A):
  # As the operator,
  # I want a Risk page that shows how concentrated my portfolio is
  # and how much it moves,
  # so that the concentration lens and the portfolio metrics the agent reads
  # are visible to me on a screen as well.
  #
  # Acceptance criteria:
  # - The four portfolio metrics render over the one-year window with the
  #   read's figures.
  # - The Top-N table shows each name's weight and the threshold it is above
  #   or below, in words — the lens's own vocabulary, not a verdict — and its
  #   asset class as the catalogue labels it.
  # - The HHI renders with its band; the correlation matrix sits behind a
  #   closed disclosure.
  test "renders the concentration lens and the portfolio metrics on its page", %{
    conn: conn
  } do
    world = risk_world!()
    risk = Risk.for_portfolio(world.portfolio.id)
    view = open(conn, "/risk")

    metric = &text(view, "#risk-metrics [data-role='risk-metric-#{&1}'] strong")
    year = &risk.metrics[&1]["365d"].value

    # The unit is a part of its own beside the large figure.
    assert metric.("volatility") == Format.percent(year.(:volatility)) <> " %"

    assert metric.("max-drawdown") ==
             Format.plain_signed_decimal(Decimal.mult(year.(:max_drawdown), 100), 1) <> " %"

    assert metric.("risk-adjusted-return") ==
             Format.plain_decimal(year.(:risk_adjusted_return), 2)

    highest = risk.metrics.correlations.pairs |> Enum.map(& &1.value) |> Enum.max(Decimal)
    assert metric.("correlations") == Format.plain_decimal(highest, 2)

    # 20 × ~100 of ~10000: above 10 % → the stock's hard threshold, in words.
    row = &"#risk-top-holdings tr[data-security-id='#{&1.id}']"

    for {security, severity, threshold} <- [{world.big, "hard", "10"}, {world.etf, "warn", "25"}] do
      mark = row.(security) <> " [data-severity='#{severity}']"
      assert text(view, mark) == "above the threshold"
      assert text(view, row.(security) <> " .measured__quiet") == threshold
    end

    assert text(view, row.(world.etf) <> " .measured__note") =~ "ETF"
    refute has_element?(view, "#risk-top-holdings .measured__note", "equity")

    assert attribute(view, "[data-role='risk-hhi'] [data-band]", "data-band") == risk.hhi.band

    assert has_element?(view, "details#risk-correlations:not([open])")
    assert has_element?(view, "#risk-correlations tbody tr:nth-child(3)")

    refute render(view) =~ ~r/recommend|signal|rating/i
  end

  # User story (Sprint 23, Lane I, Risk; board ux-design-2026-11-03-sprint23-i1):
  # As the operator reading the page Risk,
  # I want each section to say what it reads from on the page and leave how
  # it is read behind the ⓘ at its heading,
  # so that the page reads at a glance and the method is one click away.
  #
  # Acceptance criteria:
  # - The heading and the ⓘ of each section sit in its `.section-title`; the
  #   ⓘ holds the method sentences, and the basis line, or the empty state,
  #   stays on the page.
  # - The correlations' rule and the line above the pairs name how many of
  #   the largest names they run over, as the answer says (E25 S4, F72).
  # - The German reads the same sentences.
  test "each section says what it reads from, and how behind its ⓘ", %{conn: conn} do
    risk_world!()

    tip = &"#{&1} .section-head .section-title details.metric-tooltip--section p[role='tooltip']"
    caps = "section[data-role='risk-caps']"
    pairs = "#risk-correlations [data-role='risk-correlations-basis']"

    english = open(conn, "/risk")
    german = conn |> german() |> open("/risk")

    for {language, view, selector, sentences} <- [
          {"English", english, "#risk-metrics .section-title > h2", ["Portfolio metrics"]},
          {"English", english, "#{caps} .section-title > h2", ["Asset-class caps"]},
          {"English", english, tip.("#policy-rules"),
           [
             "Each rule names the figure it reads; a figure that cannot be read is undetermined, never met.",
             "A finding does not say what to do."
           ]},
          {"English", english, tip.("#risk-metrics"),
           [
             "A day without a return base yields no observation, never a zero.",
             "Correlations convert to EUR first and run over the 3 largest positions."
           ]},
          {"English", english, "[data-role='risk-basis']",
           [
             "Basis: the flow-adjusted daily return factors of the TTWROR chain, in EUR, " <>
               "annualized by √365 — a deposit is not a return."
           ]},
          {"English", english, tip.(caps), ["Caps are set per request over the API."]},
          {"English", english, "#{caps} > p.empty-state",
           [
             "No cap configured — there is nothing to exceed. A cap counts for one request " <>
               "to the API. A line that stays is an own rule. Edit rules →"
           ]},
          {"English", english, pairs,
           [
             "Pearson correlation of daily returns over one year between the 3 largest positions, " <>
               "only on days both closed; at least 60 shared observations per pair."
           ]},
          {"German", german, tip.("#policy-rules"),
           [
             "Jede Regel nennt die Kennzahl, aus der sie liest; eine Zahl, die sich nicht lesen lässt, ist nicht bestimmbar, nie eingehalten.",
             "Ein Befund sagt nicht, was zu tun ist."
           ]},
          {"German", german, tip.("#risk-metrics"),
           [
             "Ein Tag ohne Renditebasis liefert keine Beobachtung, nie eine Null.",
             "Korrelationen rechnen zuerst in EUR um und laufen über die 3 größten Einzelpositionen."
           ]},
          {"German", german, "[data-role='risk-basis']",
           [
             "Grundlage: die um Zahlungen bereinigten täglichen Renditefaktoren der TTWROR-Kette, " <>
               "in EUR, annualisiert mit √365 — eine Einzahlung ist keine Rendite."
           ]},
          {"German", german, tip.(caps),
           ["Obergrenzen werden pro Abfrage über die API gesetzt."]},
          {"German", german, "#{caps} > p.empty-state",
           [
             "Keine Obergrenze konfiguriert — es gibt nichts zu überschreiten. Eine Obergrenze " <>
               "gilt nur für eine Anfrage an die API. Eine Grenze, die bleibt, ist eine eigene " <>
               "Regel. Regeln bearbeiten →"
           ]},
          {"German", german, pairs,
           [
             "Pearson-Korrelation der Tagesrenditen über ein Jahr zwischen den 3 größten " <>
               "Einzelpositionen, nur an Tagen mit Kurs für beide; mindestens 60 gemeinsame " <>
               "Beobachtungen je Paar."
           ]}
        ] do
      assert {language, selector, lines(view, selector)} == {language, selector, sentences}
    end

    assert text(english, "#policy-rules .section-head .section-title > h2") =~ ~r/^Own rules/

    assert text(english, "[data-role='policy-rules-basis']") =~
             ~r/^Evaluated on read, as of \S+, on the steerable basis of the view “Everything”\.$/

    assert text(german, "[data-role='policy-rules-basis']") =~
             ~r/^Ausgewertet beim Lesen, Stand \S+, auf der steuerbaren Basis der Ansicht „Alles“\.$/
  end

  # User story:
  # As the operator of a fresh instance,
  # I want the Risk tab to say that there is nothing to read yet,
  # so that an empty page does not look like a portfolio without risk.
  test "renders an empty state when there is no portfolio", %{conn: conn} do
    assert conn |> open("/risk") |> has_element?("[data-role='risk-empty']")
  end
end
