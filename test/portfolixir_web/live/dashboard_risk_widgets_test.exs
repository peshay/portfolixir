defmodule PortfolixirWeb.DashboardRiskWidgetsTest do
  # Sprint 32 W4 (I57; ADR-0062's amendment of 2026-11-25, points 3, 5 and
  # 7; plan D-7; planning board ux-design-2026-11-25-sprint32/02 ②): the
  # sections of Wealth's tab „Risiko“ as section widgets, and the starter
  # „Risiko“. Each widget's module draws its section on the tab and on a
  # dashboard, so one code path draws both, and every figure it draws is
  # compared with its route's for the same scope. The rule dialog, the
  # crash benchmark and the crash windows are set on the tab, linked. No
  # verdict (ADR-0047 §7; metrics_carry_no_verdict_test.exs walks the
  # kinds). Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.WorldFixtures
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1, text: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Repo
  alias PortfolixirWeb.Dashboard.Widgets.OwnRules, as: OwnRulesWidget
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens, as: RiskLensWidget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.WidgetsLive

  @kinds ~w(own_rules key_figures crash_section top_holdings concentration asset_class_limits)

  # The pairs of a table's row on a narrow tile: each named cell's name and
  # its text.
  defp pairs(row),
    do:
      Enum.map(
        Floki.find(row, "td[data-label]"),
        &{hd(Floki.attribute(&1, "data-label")), text(&1)}
      )

  # Three equities and an ETF bought, quoted over a stretch with a fall in
  # it, and a hard cap of 10 % on the largest single name.
  defp world do
    today = Clock.today()
    world = base_world(name: "Risiko")
    deposit!(world, "20000", Date.add(today, -120))

    nordic = create_security!(name: "Nordic Grid AB", ticker: "NGA", asset_class: "equity")
    helios = create_security!(name: "Helios Solar SE", ticker: "HSS", asset_class: "equity")
    fjord = create_security!(name: "Fjord Freight ASA", ticker: "FFA", asset_class: "equity")
    world_etf = create_security!(name: "Welt Index ETF", ticker: "WIE", asset_class: "etf")

    for {security, quantity, price} <- [
          {nordic, "40", "100"},
          {helios, "20", "50"},
          {fjord, "30", "20"},
          {world_etf, "50", "80"}
        ] do
      buy!(world, security, quantity: quantity, price: price, date: Date.add(today, -110))
    end

    put_quotes!(nordic, [
      {Date.add(today, -110), "100"},
      {Date.add(today, -80), "80"},
      {Date.add(today, -60), "95"},
      {today, "120"}
    ])

    put_quotes!(helios, [
      {Date.add(today, -110), "50"},
      {Date.add(today, -80), "46"},
      {Date.add(today, -60), "52"},
      {today, "55"}
    ])

    put_quotes!(fjord, [
      {Date.add(today, -110), "20"},
      {Date.add(today, -80), "12"},
      {Date.add(today, -60), "15"},
      {today, "18"}
    ])

    put_quotes!(world_etf, [
      {Date.add(today, -110), "80"},
      {Date.add(today, -80), "76"},
      {Date.add(today, -60), "79"},
      {today, "84"}
    ])

    {:ok, rule} =
      PolicyRules.create_rule(
        Actor.owner_ui(),
        %{
          portfolio_id: world.portfolio.id,
          view_id: nil,
          name: "Nordic cap",
          version: %{
            subject_type: "security",
            security_id: nordic.id,
            measure: "weight",
            kind: "cap",
            threshold: "10",
            severity: "hard"
          }
        },
        today: today
      )

    {:ok, window} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic Spring Fall",
        "start" => Date.to_iso8601(Date.add(today, -110)),
        "trough" => Date.to_iso8601(Date.add(today, -80))
      })

    Map.merge(world, %{nordic: nordic, rule: rule, window: "m:#{window.id}"})
  end

  describe "the registry" do
    # User story:
    # As the operator, or the agent I run, composing a dashboard,
    # I want the six sections of „Risiko“ registered as kinds,
    # so that a layout can name them and the catalogue lists their reads.
    #
    # Acceptance criteria:
    # - own_rules, key_figures (Zeile, M), crash_section, top_holdings,
    #   concentration (Zeile, S) and asset_class_limits are registered,
    #   group risk, with the German titles board 02 ② draws; none takes a
    #   period; all but crash_section take a view (the crash section reads
    #   the view's holdings too: it takes one).
    # - key_figures, concentration and asset_class_limits, which the
    #   catalogue listed as coming, are no later kinds any more; GET
    #   /api/v1/widgets names all six.
    test "names the six sections with their sizes, titles and routes" do
      sizes = %{
        "own_rules" => ~w(row),
        "key_figures" => ~w(M row),
        "crash_section" => ~w(row),
        "top_holdings" => ~w(row),
        "concentration" => ~w(S row),
        "asset_class_limits" => ~w(row)
      }

      german = %{
        "own_rules" => "Eigene Regeln",
        "key_figures" => "Kennzahlen des Portfolios",
        "crash_section" => "Crashes",
        "top_holdings" => "Größte Einzelpositionen",
        "concentration" => "Klumpenrisiko",
        "asset_class_limits" => "Anlageklassen-Obergrenzen"
      }

      for key <- @kinds do
        assert {:ok, kind} = Widgets.fetch(key), key
        assert kind.sizes == sizes[key], key
        assert kind.group == "risk", key
        assert kind.period == :none, key
        assert kind.scope == :view, key

        Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
          assert Widgets.title(key) == german[key]
        end)
      end

      {:ok, lens} = Widgets.fetch("top_holdings")
      assert lens.source.routes == ["GET /api/v1/portfolios/:portfolio_id/risk"]
      {:ok, rules} = Widgets.fetch("own_rules")
      assert "GET /api/v1/portfolios/:portfolio_id/policy_findings" in rules.source.routes
      {:ok, crashes} = Widgets.fetch("crash_section")
      assert "GET /api/v1/crashes/:key/rankings" in crashes.source.routes

      later = Enum.map(WidgetsLive.later_kinds(), & &1.key)
      for key <- ~w(key_figures concentration asset_class_limits), do: refute(key in later)

      catalogue = Enum.map(api_data("/api/v1/widgets")["widgets"], & &1["key"])
      for key <- @kinds, do: assert(key in catalogue, key)
    end
  end

  describe "the lens' sections" do
    # User story:
    # As the operator who keeps „Risiko“ as a dashboard,
    # I want the largest single names, the HHI, the caps and the portfolio
    # metrics as widgets,
    # so that they stand on my dashboard as the tab shows them, each figure
    # the API's.
    #
    # Acceptance criteria:
    # - „Größte Einzelpositionen“ lists GET /api/v1/portfolios/:id/risk's
    #   top_holdings in order; under a tile of 440 px each is a row
    #   (`data-rows`) led by its weight, its asset class, its value and its
    #   threshold mark on the second line, the weight and value the read's;
    #   the tab lists the same rows with the same module.
    # - „Klumpenrisiko“ shows the read's HHI and band; at S without the
    #   scale line.
    # - „Kennzahlen des Portfolios“ shows the volatility, the drawdown, the
    #   risk-adjusted return and the correlations' card as the tab does; at
    #   M the first three as headline figures (the volatility the read's),
    #   no correlations and no basis line.
    # - „Anlageklassen-Obergrenzen“ says no cap is configured and holds the
    #   correlations as the tab does.
    test "draw the lens' figures as the API and the tab do", %{conn: conn} do
      w = world()

      dashboard!(
        "Risiko",
        stacked([
          {"top_holdings", "row"},
          {"concentration", "row"},
          {"concentration", "S"},
          {"key_figures", "row"},
          {"key_figures", "M"},
          {"asset_class_limits", "row"}
        ])
      )

      risk = api_data("/api/v1/portfolios/#{w.portfolio.id}/risk")
      page = conn |> open("/") |> document()
      tab = conn |> open("/risk") |> document()

      rows = Floki.find(page, "#dashboard-top-holdings table[data-rows] tbody tr")

      assert Enum.map(rows, &hd(Floki.attribute(&1, "data-security-id"))) ==
               Enum.map(risk["top_holdings"], &to_string(&1["security_id"]))

      drawn =
        for row <- rows do
          assert [{"", class}, {"", value}, {"", mark}] = pairs(row)
          {text(row, "td:first-child"), text(row, "[data-lead]"), class, value, mark}
        end

      assert Enum.map(drawn, &{elem(&1, 0), elem(&1, 2), elem(&1, 4)}) == [
               {"Nordic Grid AB", "Equity", "above 10 %"},
               {"Welt Index ETF", "ETF", "above 25 %"},
               {"Helios Solar SE", "Equity", "above 10 %"},
               {"Fjord Freight ASA", "Equity", "below 7 %"}
             ]

      for {{name, weight, _class, value, _mark}, holding} <- Enum.zip(drawn, risk["top_holdings"]) do
        assert name == holding["security_name"]
        assert weight == Format.plain_decimal(Decimal.new(holding["weight"]), 1) <> " %"

        assert value ==
                 Format.money(Decimal.new(holding["market_value"])) <>
                   " " <> risk["base_currency"]
      end

      assert text(Floki.find(tab, "#risk-top-holdings tbody")) ==
               text(Floki.find(page, "#dashboard-top-holdings table tbody"))

      hhi = Floki.find(page, "#dashboard-concentration [data-role='risk-hhi'] strong")
      assert [band] = Floki.attribute(hhi, "data-band")
      assert band == risk["hhi"]["band"]
      assert text(hhi) =~ Format.plain_decimal(Decimal.new(risk["hhi"]["value"]), 0)

      assert text(Floki.find(tab, "[data-role='risk-hhi']")) ==
               text(Floki.find(page, "#dashboard-concentration [data-role='risk-hhi']"))

      assert Floki.find(page, "#dashboard-concentration-2 [data-role='risk-hhi'] .stat__sub") ==
               []

      for role <- ~w(volatility max-drawdown risk-adjusted-return correlations) do
        selector = "[data-role='risk-metric-#{role}']"

        assert text(Floki.find(tab, selector)) ==
                 text(Floki.find(page, "#dashboard-key-figures " <> selector)),
               role
      end

      assert Floki.find(page, "#dashboard-key-figures-2 [data-role='risk-metric-correlations']") ==
               []

      assert Floki.find(page, "#dashboard-key-figures-2 [data-role='risk-basis']") == []

      volatility = risk["metrics"]["volatility"]["365d"]

      m_volatility =
        if volatility["insufficient_data"],
          do: "not computable",
          else: Format.percent(Decimal.new(volatility["value"])) <> " %"

      assert text(Floki.find(page, "#dashboard-key-figures-2 [data-role='risk-m-volatility']")) =~
               m_volatility

      for role <- ~w(max-drawdown risk-adjusted-return),
          do:
            assert(
              [_] = Floki.find(page, "#dashboard-key-figures-2 [data-role='risk-m-#{role}']")
            )

      caps = Floki.find(page, "#dashboard-asset-class-limits")
      assert text(caps) =~ "No cap configured"

      assert text(Floki.find(tab, "#risk-correlations")) ==
               text(Floki.find(caps, "details.perf-table-disclosure"))
    end
  end

  describe "the lens' sections on a spread, young book (Sprint 32 closing act, coverage)" do
    # Seven names bought five days ago at 100, quoted flat: two ETFs at 35
    # and 25 units, five equities at 9, 9, 8, 8 and 6. The HHI lands
    # between the bands' lines and the history is too short for any
    # metric.
    defp spread_world do
      today = Clock.today()
      world = base_world(name: "Streuung")
      deposit!(world, "20000", Date.add(today, -6))

      names = [
        {"Alder Index ETF", "35", "etf"},
        {"Birch Index ETF", "25", "etf"},
        {"Cedar Mills AG", "9", "equity"},
        {"Dogwood Rail SA", "9", "equity"},
        {"Elm Shipping NV", "8", "equity"},
        {"Fir Optics AB", "8", "equity"},
        {"Ginkgo Labs Ltd", "6", "equity"}
      ]

      for {{name, quantity, asset_class}, index} <- Enum.with_index(names) do
        security =
          create_security!(name: name, ticker: "SP#{index}", asset_class: asset_class)

        buy!(world, security, quantity: quantity, price: "100", date: Date.add(today, -5))
        put_quotes!(security, [{Date.add(today, -5), "100"}, {today, "100"}])
      end

      world
    end

    # User story:
    # As the operator whose book is spread and young,
    # I want the lens' widgets to name the band, the threshold each name
    # is above or below, and every metric the history cannot carry yet,
    # so that a figure is never shown where the read refuses one.
    #
    # Acceptance criteria:
    # - „Klumpenrisiko“ names GET /api/v1/portfolios/:id/risk's band
    #   „moderate“ and its HHI.
    # - „Größte Einzelpositionen“ marks each name with the read's severity:
    #   an equity at 9 % is „above 7 %“ (the warn line).
    # - „Kennzahlen des Portfolios“ at M says „not computable“ for the
    #   volatility and the risk-adjusted return, with the observations the
    #   read had and needed, and shows the drawdown the read computes
    #   (Sprint 39 R3: the volatility in the figure's slot, its basis and
    #   the observations on the line, the two others as companions).
    test "name the moderate band, the warn line and the refused metrics",
         %{conn: conn} do
      w = spread_world()

      dashboard!(
        "Risiko",
        stacked([
          {"concentration", "row"},
          {"top_holdings", "row"},
          {"key_figures", "M"}
        ])
      )

      risk = api_data("/api/v1/portfolios/#{w.portfolio.id}/risk")
      assert risk["hhi"]["band"] == "moderate"
      page = conn |> open("/") |> document()

      hhi = Floki.find(page, "#dashboard-concentration [data-role='risk-hhi'] strong")
      assert Floki.attribute(hhi, "data-band") == ["moderate"]
      assert text(hhi) =~ Format.plain_decimal(Decimal.new(risk["hhi"]["value"]), 0)
      assert text(hhi) =~ "moderate"

      rows = Floki.find(page, "#dashboard-top-holdings table tbody tr")

      for {row, holding} <- Enum.zip(rows, risk["top_holdings"]) do
        badge = Floki.find(row, "[data-severity]")
        assert Floki.attribute(badge, "data-severity") == [holding["severity"]]
      end

      cedar = Enum.find(rows, &(text(&1) =~ "Cedar Mills AG"))
      cedar_holding = Enum.find(risk["top_holdings"], &(&1["security_name"] == "Cedar Mills AG"))
      assert cedar_holding["severity"] == "warn"
      assert text(Floki.find(cedar, "[data-severity]")) == "above 7 %"

      metrics = risk["metrics"]

      tile = Floki.find(page, "#dashboard-key-figures")
      slot = fn name -> text(Floki.find(tile, "[data-slot='#{name}']")) end

      companion = fn role ->
        text(Floki.find(tile, "[data-slot='companions'] [data-role='risk-m-#{role}'] dd"))
      end

      volatility = metrics["volatility"]["365d"]
      risk_adjusted = metrics["risk_adjusted_return"]["365d"]

      for metric <- [volatility, risk_adjusted], do: assert(metric["insufficient_data"])

      # The existing empty state: „not computable“ in the figure's place,
      # what the read had and needed on the line beside its basis.
      assert slot.("figure") == "not computable"

      assert slot.("line") ==
               "Volatility p. a. · daily returns · 1Y · " <>
                 "#{volatility["observations"]} of #{volatility["required"]} observations"

      assert companion.("risk-adjusted-return") == "not computable"

      # The drawdown needs two observations, which five flat days give: no
      # fall, read as the read's 0, unsigned.
      drawdown = metrics["max_drawdown"]["365d"]
      refute drawdown["insufficient_data"]

      assert companion.("max-drawdown") ==
               Format.plain_signed_decimal(Decimal.mult(Decimal.new(drawdown["value"]), 100), 1) <>
                 " %"
    end
  end

  describe "the lens' M on a book that never moved (Sprint 39 closing act, coverage)" do
    # One name bought thirty days ago at 100 and quoted flat every day:
    # enough return observations for the volatility, which is exactly 0,
    # so the risk-adjusted return over it is undefined, not short of data.
    defp flat_world do
      today = Clock.today()
      world = base_world(name: "Flach")
      deposit!(world, "5000", Date.add(today, -31))
      security = create_security!(name: "Juniper Flat AG", ticker: "FLAT1", asset_class: "equity")
      buy!(world, security, quantity: "10", price: "100", date: Date.add(today, -30))
      put_quotes!(security, for(days <- 30..0//-1, do: {Date.add(today, -days), "100"}))
      world
    end

    # User story:
    # As the operator whose book has not moved,
    # I want „Kennzahlen des Portfolios“ M to say why its risk-adjusted
    # return has no figure,
    # so that an undefined ratio never reads as a missing history.
    #
    # Acceptance criteria:
    # - GET /api/v1/portfolios/:id/risk answers a volatility of 0 and a
    #   risk-adjusted return of null without insufficient_data.
    # - The M's figure is that 0 %, and its companion says „undefined —
    #   volatility is 0“, as the tab does, not „not computable“.
    test "names the undefined ratio beside a volatility of 0", %{conn: conn} do
      w = flat_world()
      dashboard!("Risiko", stacked([{"key_figures", "M"}]))

      metrics = api_data("/api/v1/portfolios/#{w.portfolio.id}/risk")["metrics"]
      volatility = metrics["volatility"]["365d"]
      risk_adjusted = metrics["risk_adjusted_return"]["365d"]
      refute volatility["insufficient_data"]
      assert Decimal.equal?(Decimal.new(volatility["value"]), 0)
      refute risk_adjusted["insufficient_data"]
      assert risk_adjusted["value"] == nil

      tile = conn |> open("/") |> document() |> Floki.find("#dashboard-key-figures")

      assert text(Floki.find(tile, "[data-slot='figure']")) ==
               Format.percent(Decimal.new(volatility["value"])) <> " %"

      assert text(
               Floki.find(
                 tile,
                 "[data-slot='companions'] [data-role='risk-m-risk-adjusted-return'] dd"
               )
             ) == "undefined — volatility is 0"
    end
  end

  describe "the lens' M on a view that holds nothing (Sprint 39 closing act)" do
    # User story:
    # As the operator whose dashboard reads a view that holds nothing yet,
    # I want „Kennzahlen des Portfolios“ M to say what each refused figure
    # had and needed, the drawdown's as well as the volatility's,
    # so that „not computable“ never stands without its reason.
    #
    # Acceptance criteria:
    # - GET /api/v1/portfolios/:id/risk?view=<id> refuses the volatility
    #   and the drawdown, each with its observations and required.
    # - The M's line names the volatility's, then the drawdown's, as the
    #   tab names each under its card; the drawdown's companion says
    #   „not computable“.
    test "names what a refused drawdown had and needed", %{conn: conn} do
      w = world()
      {:ok, scope} = Buckets.create_view(Actor.owner_ui(), %{name: "Leer", include_all: false})

      {:ok, _} =
        Dashboards.create_dashboard(Actor.owner_ui(), %{
          "name" => "Leer",
          "view_id" => scope.id,
          "layout" => [%{"kind" => "key_figures", "size" => "M", "col" => 1, "row" => 1}]
        })

      metrics = api_data("/api/v1/portfolios/#{w.portfolio.id}/risk?view=#{scope.id}")["metrics"]
      volatility = metrics["volatility"]["365d"]
      drawdown = metrics["max_drawdown"]["365d"]
      assert volatility["insufficient_data"]
      assert drawdown["insufficient_data"]

      tile = conn |> open("/") |> document() |> Floki.find("#dashboard-key-figures")

      assert text(Floki.find(tile, "[data-slot='line']")) ==
               "Volatility p. a. · daily returns · 1Y · " <>
                 "#{volatility["observations"]} of #{volatility["required"]} observations · " <>
                 "Max. drawdown #{drawdown["observations"]} of #{drawdown["required"]} observations"

      assert text(
               Floki.find(tile, "[data-slot='companions'] [data-role='risk-m-max-drawdown'] dd")
             ) == "not computable"
    end
  end

  describe "the lens on a view and on a vanished view (Sprint 32 closing act, coverage)" do
    # User story:
    # As the operator whose dashboard reads one view,
    # I want the risk widgets' way to the tab to keep that view, and a
    # view deleted meanwhile to read Everything,
    # so that the tab opens on what the widget showed and a deleted view
    # never leaves a widget without figures.
    #
    # Acceptance criteria:
    # - On a dashboard scoped to a view, „Regeln bearbeiten →“ of „Eigene
    #   Regeln“ opens /risk?view=<id>; a lens widget's foot leads nowhere
    #   since Sprint 41 F4 (its „Ganze Ansicht“ opened the same).
    # - The lens' and the rules' read for a view that no longer exists
    #   answer what they answer for Everything.
    test "the way to the tab keeps the view, and a deleted view reads Everything",
         %{conn: conn} do
      w = world()

      {:ok, scope} =
        Buckets.create_view(Actor.owner_ui(), %{name: "Alles drin", include_all: true})

      {:ok, _} =
        Dashboards.create_dashboard(Actor.owner_ui(), %{
          "name" => "Ansicht",
          "view_id" => scope.id,
          "layout" => [
            %{"kind" => "concentration", "size" => "row", "col" => 1, "row" => 1},
            %{"kind" => "own_rules", "size" => "row", "col" => 1, "row" => 5}
          ]
        })

      page = conn |> open("/") |> document()
      href = "/risk?view=#{scope.id}"
      assert Floki.find(page, "#dashboard-concentration .widget__foot a") == []
      assert [_] = Floki.find(page, "#dashboard-own-rules a[href='#{href}']")

      {:ok, gone} = Buckets.create_view(Actor.owner_ui(), %{name: "Weg", include_all: true})
      {:ok, _} = Buckets.delete_view(Actor.owner_ui(), gone)

      lens = RiskLensWidget.load(w.portfolio.id, gone.id)
      everything = RiskLensWidget.load(w.portfolio.id, nil)
      assert lens.hhi == everything.hhi
      assert lens.top_holdings == everything.top_holdings

      rules = OwnRulesWidget.load(w.portfolio.id, gone.id)
      assert rules.findings == OwnRulesWidget.load(w.portfolio.id, nil).findings
      assert [%{name: "Nordic cap"}] = Enum.map(rules.rules, &%{name: &1.name})
    end
  end

  describe "Eigene Regeln (own_rules)" do
    # User story:
    # As the operator who checks my own rules on a dashboard,
    # I want the findings as the tab shows them,
    # so that a breached rule stands where I look, its figure the API's,
    # while a rule is made and changed on the tab.
    #
    # Acceptance criteria:
    # - The findings are GET /api/v1/portfolios/:id/policy_findings', each
    #   rule's name and state; the counts head the widget; the tab draws
    #   the same rows with the same module.
    # - Under a tile of 440 px a finding is a row (`data-rows`) led by its
    #   state, the measured figure and the line its two named pairs, as the
    #   read answers them.
    # - On the tab a breached finding says its line under its measured figure
    #   too, which a phone draws instead of the column „Line“
    #   (test/browser/allocation_snapshots_starters_test.exs measures it).
    # - On the dashboard a rule's name opens no dialog (no edit event);
    #   „Regeln bearbeiten →“ leads to the tab.
    # - The S32 closing act (PR 2's design critic): the counts' line starts
    #   with its first count, not with the „·“ that follows the title on
    #   the tab's head, since the widget's title stands in its frame.
    test "draws the findings as the API and the tab do, the dialog left on the tab",
         %{conn: conn} do
      w = world()
      dashboard!("Risiko", stacked([{"own_rules", "row"}]))
      findings = api_data("/api/v1/portfolios/#{w.portfolio.id}/policy_findings")

      widget = conn |> open("/") |> document() |> Floki.find("#dashboard-own-rules")
      assert [row] = rows = Floki.find(widget, "table[data-rows] tbody tr")
      assert [%{"state" => "breached"} = finding] = findings["findings"]
      assert Floki.attribute(row, "data-state") == ["breached"]
      assert text(row, "[data-lead]") =~ "breached"
      assert [{"Measured", measured}, {"Line", line}] = pairs(row)
      assert measured =~ Format.plain_decimal(Decimal.new(finding["value"]), 1)
      assert line =~ "10"

      assert text(Floki.find(widget, "[data-role='policy-rule-name']")) == "Nordic cap"
      assert text(Floki.find(widget, "[data-role='policy-rules-summary']")) =~ "1 breached"
      assert text(Floki.find(widget, "[data-role='policy-rules-summary']")) =~ ~r/^1 breached · /
      assert Floki.find(widget, "[phx-click='edit_rule'], [phx-click='new_rule']") == []
      assert [_] = Floki.find(widget, "a[href='/risk'][data-role='own-rules-edit']")

      tab = conn |> open("/risk") |> document()

      assert text(tab, "#policy-findings tbody tr .policy-rule__line-sub") ==
               "Line " <> Format.plain_decimal(Decimal.new(finding["threshold"]), 1) <> "\u00A0%"

      assert Enum.map(
               Floki.find(tab, "#policy-findings tbody tr"),
               &(&1 |> Floki.find("td") |> Enum.drop(1) |> text())
             ) ==
               Enum.map(rows, &(&1 |> Floki.find("td") |> Enum.drop(1) |> text()))
    end
  end

  describe "Crashes (crash_section)" do
    # User story:
    # As the operator who watches falls from a dashboard,
    # I want the tab's whole section „Crashes“ as a widget,
    # so that the window, the list and the universe answer there as on the
    # tab, each list the API's, while the windows are set on the tab.
    #
    # Acceptance criteria:
    # - It opens on the newest window, „Im Depot“ and the losers: its rows
    #   are GET /api/v1/crashes/:key/rankings?universe=held&list=losers',
    #   rank, security and return.
    # - „Gewinner“ answers the winners' list in the widget; nothing is
    #   stored and the address does not change.
    # - The windows' forms stay on the tab: the widget draws the windows'
    #   disclosure read-only (the S32 closing act's UAT, finding 5), each
    #   window of GET /api/v1/crashes a row, no form, no button, and
    #   „Fenster bearbeiten →“ to the tab; a write pushed by hand changes
    #   nothing.
    # - The S32 closing act (PR 2's design critic): the section's inner
    #   part stands on the widget's surface, without the tab's
    #   `section.workspace-section`; „Liste“ and „Wertpapiere“ stand in the
    #   frame's head as its switch, the window's select alone in the body.
    test "answers the window, the list and the universe as the API does", %{conn: conn} do
      w = world()
      dashboard = dashboard!("Risiko", stacked([{"crash_section", "row"}]))
      view = open(conn, "/")

      rows = fn view ->
        view
        |> document()
        |> Floki.find("#dashboard-crash-section table.crash-table tbody tr")
        |> Enum.map(fn row ->
          {hd(Floki.attribute(row, "data-rank")), hd(Floki.attribute(row, "data-security-id")),
           hd(Floki.attribute(row, "data-return"))}
        end)
      end

      ranking = fn list ->
        api_data(
          "/api/v1/crashes/#{URI.encode_www_form(w.window)}/rankings?universe=held&list=#{list}"
        )
      end

      expected = fn data ->
        Enum.map(data["entries"], fn entry ->
          {to_string(entry["rank"]), to_string(entry["security"]["id"]),
           Decimal.to_string(Decimal.new(entry["return"]))}
        end)
      end

      normalize = fn rows ->
        Enum.map(rows, fn {rank, id, ret} -> {rank, id, Decimal.to_string(Decimal.new(ret))} end)
      end

      losers = ranking.("losers")
      assert losers["entries"] != []
      assert normalize.(rows.(view)) == expected.(losers)

      head = "#dashboard-crash-section > .widget__head [data-anatomy='switch']"
      assert has_element?(view, head <> " [data-list='losers'].is-active")
      assert has_element?(view, head <> " [data-universe='depot'].is-active")
      refute has_element?(view, "#dashboard-crash-section .workspace-section")

      assert has_element?(
               view,
               "#dashboard-crash-section [data-role='crash-bar'] select[name='crash']"
             )

      refute has_element?(view, "#dashboard-crash-section [data-role='crash-bar'] [data-list]")

      refute has_element?(
               view,
               "#dashboard-crash-section [data-role='crash-bar'] [data-universe]"
             )

      view
      |> element("#dashboard-crash-section [data-list='winners']")
      |> render_click()

      assert normalize.(rows.(view)) == expected.(ranking.("winners"))
      assert has_element?(view, "#dashboard-crash-section [data-list='winners'].is-active")

      view
      |> element(head <> " [data-universe='catalogue']")
      |> render_click()

      catalogue =
        api_data(
          "/api/v1/crashes/#{URI.encode_www_form(w.window)}/rankings?universe=catalogue&list=winners"
        )

      assert normalize.(rows.(view)) == expected.(catalogue)
      assert has_element?(view, head <> " [data-universe='catalogue'].is-active")
      assert has_element?(view, head <> " [data-list='winners'].is-active")

      # The S32 closing act's UAT, finding 5: the tab's windows list
      # („Crash-Fenster · … manuell“) is the widget's too, read-only — a row
      # per window of GET /api/v1/crashes, no form and no button that
      # writes — and „Fenster bearbeiten →“ leads to the tab. Its ids are
      # the widget's own, never the tab's.
      refute has_element?(view, "#dashboard-crash-section #crash-windows")
      assert has_element?(view, "#dashboard-crash-section details.crash-windows")

      listing = api_data("/api/v1/crashes")

      keys =
        Enum.map(listing["detected"] ++ listing["manual"], & &1["key"]) |> Enum.sort()

      shown =
        view
        |> document()
        |> Floki.find(
          "#dashboard-crash-section details.crash-windows table.crash-windows-table tbody tr"
        )
        |> Enum.map(&hd(Floki.attribute(&1, "data-key")))
        |> Enum.sort()

      assert shown == keys

      refute has_element?(view, "#dashboard-crash-section details.crash-windows form")
      refute has_element?(view, "#dashboard-crash-section details.crash-windows button")

      assert has_element?(
               view,
               "#dashboard-crash-section details.crash-windows a[href='/risk'][data-role='crash-windows-edit']"
             )

      assert has_element?(view, "#dashboard-crash-section a[href='/risk']")

      assert Repo.get!(Dashboard, dashboard.id).lock_version == dashboard.lock_version
    end
  end

  describe "Crashes (crash_section), its window and a write pushed by hand" do
    # User story (Sprint 32 closing act, PR 2, coverage):
    # As the operator who reads two falls from a dashboard,
    # I want the widget's window choice to answer in the widget, and a
    # write sent to it by hand to change nothing,
    # so that the dashboard reads every window while the windows are kept
    # on the tab alone.
    #
    # Acceptance criteria:
    # - With a second, later manual window the widget opens on it; choosing
    #   the earlier one lists GET
    #   /api/v1/crashes/:key/rankings?universe=held&list=losers' securities
    #   for that window.
    # - „crash_manual_delete“ pushed to the widget leaves the window
    #   stored; „crash_pick“ pushed to the tab's section, which takes its
    #   choices by address, changes nothing.
    test "a window chosen answers in the widget, and a write pushed by hand changes nothing",
         %{conn: conn} do
      w = world()
      today = Clock.today()

      {:ok, _later} =
        Crashes.create_manual_window(Actor.owner_ui(), %{
          "name" => "Synthetic Late Dip",
          "start" => Date.to_iso8601(Date.add(today, -60)),
          "trough" => Date.to_iso8601(Date.add(today, -30))
        })

      dashboard!("Risiko", stacked([{"crash_section", "row"}]))
      view = open(conn, "/")
      section = "#dashboard-crash-section"

      [form_id] =
        view
        |> document()
        |> Floki.find("#{section} form[id$='crash-window-form']")
        |> Floki.attribute("id")

      # The later window opens; the earlier is chosen.
      assert text(Floki.find(document(view), section)) =~ "No security with an answer."
      view |> form("#" <> form_id, %{"crash" => w.window}) |> render_change()

      ids =
        view
        |> document()
        |> Floki.find("#{section} table.crash-table tbody tr")
        |> Enum.map(&hd(Floki.attribute(&1, "data-security-id")))

      ranking =
        api_data(
          "/api/v1/crashes/#{URI.encode_www_form(w.window)}/rankings?universe=held&list=losers"
        )

      assert ids == Enum.map(ranking["entries"], &to_string(&1["security"]["id"]))
      assert ids != []

      [component] =
        view |> document() |> Floki.find("#{section} [data-phx-component]") |> Enum.take(1)

      target = "[data-phx-component='#{hd(Floki.attribute(component, "data-phx-component"))}']"

      view
      |> with_target(target)
      |> render_click("crash_manual_delete", %{"key" => w.window})

      # Still stored: its rankings still answer.
      assert api_data(
               "/api/v1/crashes/#{URI.encode_www_form(w.window)}/rankings?universe=held&list=losers"
             ) ==
               ranking

      {:ok, tab, _html} = live(conn, "/risk")
      render_async(tab)
      before = render(tab)

      tab
      |> with_target("#risk-crashes")
      |> render_click("crash_pick", %{"key" => "crash_list", "choice" => "winners"})

      assert render(tab) == before
    end
  end

  describe "the starter „Risiko“" do
    # User story:
    # As the operator after the update,
    # I want „Risiko“ among my dashboards, stored once,
    # so that the tab is there as a dashboard I can change.
    #
    # Acceptance criteria:
    # - The template `risk` is a starter and lists exactly board 02 ②'s
    #   widgets in the tab's order, each in the size „Zeile“: Eigene
    #   Regeln, Kennzahlen des Portfolios, Crashes, Größte
    #   Einzelpositionen, Klumpenrisiko, Anlageklassen-Obergrenzen.
    # - The boot stores it once with its template key; its title is
    #   „Risiko“ in German.
    test "lists exactly the board's widgets in order and is stored once" do
      assert {:ok, template} = Templates.fetch("risk")
      assert template.starter
      refute template.asks_scope

      assert Enum.map(template.layout, &{&1["kind"], &1["size"], &1["col"], &1["row"]}) ==
               @kinds
               |> Enum.with_index(1)
               |> Enum.map(fn {kind, row} -> {kind, "row", 1, row} end)

      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        assert Templates.title("risk") == "Risiko"
      end)

      assert {:ok, %{stored: stored}} = Starters.seed()
      assert "risk" in stored
      assert {:ok, %{stored: []}} = Starters.seed()

      assert [risk] = Enum.filter(Dashboards.list_dashboards(), &(&1.template_key == "risk"))
      assert Enum.map(risk.layout, & &1["kind"]) == @kinds
    end
  end
end
