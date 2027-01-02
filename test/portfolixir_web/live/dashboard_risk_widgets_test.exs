defmodule PortfolixirWeb.DashboardRiskWidgetsTest do
  # Sprint 32 W4 (I57; ADR-0062's amendment of 2026-11-25, points 3, 5 and
  # 7; plan D-7; planning board ux-design-2026-11-25-sprint32/02 ②): the
  # sections of the page „Risiko“ as section widgets. Each widget's
  # module draws its section on the page and on a dashboard, so one code path
  # draws both, and every figure it draws is compared with its route's for
  # the same scope. The rule dialog, the crash benchmark and the crash
  # windows are set on the page, linked. The kinds and the starter „Risiko“
  # are rows of test/portfolixir/dashboards/widgets_test.exs and
  # starters_test.exs; what a lens widget says of a figure that is missing,
  # a band or a threshold is
  # test/portfolixir_web/dashboard/widgets/risk_lens_test.exs. No verdict
  # (ADR-0047 §7; metrics_carry_no_verdict_test.exs walks the kinds).
  # Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, dashboard!: 3, item: 4, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, open: 2, pairs: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Repo
  alias PortfolixirWeb.Dashboard.Widgets.OwnRules, as: OwnRulesWidget
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens, as: RiskLensWidget
  alias PortfolixirWeb.Format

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

    Map.merge(world, %{nordic: nordic, helios: helios, rule: rule, window: "m:#{window.id}"})
  end

  describe "the lens' sections" do
    defp coefficient(nil), do: "not computable"
    defp coefficient(value), do: value |> Decimal.new() |> Format.plain_decimal(2)

    # User story:
    # As the operator who keeps „Risiko“ as a dashboard,
    # I want the largest single names, the HHI, the caps and the portfolio
    # metrics as widgets,
    # so that they stand on my dashboard as the tab shows them, each figure
    # the API's.
    #
    # Acceptance criteria:
    # - „Größte Einzelpositionen“ lists GET /api/v1/portfolios/:id/risk's
    #   top_holdings in order, each its weight beside the lens' threshold, its
    #   asset class, whether it is above the threshold, and its value; the
    #   weight and the value are the read's; the tab lists the same rows with
    #   the same module.
    # - „Klumpenrisiko“ shows the read's HHI and band; at S without the
    #   scale line.
    # - „Risiko-Kennzahlen“ shows the volatility, the drawdown, the
    #   risk-adjusted return and the correlations' card as the tab does; at
    #   M the first three as headline figures, each the read's, no
    #   correlations and no basis line.
    # - „Anlageklassen-Obergrenzen“ says no cap is configured and holds the
    #   correlations as the tab does: the read's pairs in its order, by name.
    #   Of two names closed daily for ten weeks, the one up when the other is
    #   down, the coefficient is below zero; a pair with four closes has none.
    test "draw the lens' figures as the API and the tab do", %{conn: conn} do
      w = world()

      for {security, even, odd} <- [{w.nordic, "120", "80"}, {w.helios, "55", "60"}] do
        put_quotes!(
          security,
          for(back <- 0..69, do: {day(-back), if(rem(back, 2) == 0, do: even, else: odd)})
        )
      end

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

      rows = Floki.find(page, "#dashboard-top-holdings tbody tr")

      assert Enum.map(rows, &hd(Floki.attribute(&1, "data-security-id"))) ==
               Enum.map(risk["top_holdings"], &to_string(&1["security_id"]))

      drawn =
        for row <- rows do
          [weight, threshold, _value] = texts(row, "td.num")

          {{text(row, "[data-name-slot]"), text(row, ".measured__note"), threshold}, weight,
           row |> Floki.find(".whole-amount") |> Floki.attribute("title")}
        end

      assert Enum.map(drawn, &elem(&1, 0)) == [
               {"Nordic Grid AB", "Equity above the upper threshold", "10"},
               {"Welt Index ETF", "ETF above the threshold", "25"},
               {"Helios Solar SE", "Equity above the upper threshold", "10"},
               {"Fjord Freight ASA", "Equity below the threshold", "7"}
             ]

      for {{{name, _note, _threshold}, weight, value}, holding} <-
            Enum.zip(drawn, risk["top_holdings"]) do
        assert name == holding["security_name"]
        assert weight == Format.plain_decimal(Decimal.new(holding["weight"]), 1)
        assert value == [Format.money(Decimal.new(holding["market_value"]))]
      end

      assert text(Floki.find(tab, "#risk-top-holdings tbody")) ==
               text(Floki.find(page, "#dashboard-top-holdings tbody"))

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

      m = Floki.find(page, "#dashboard-key-figures-2")
      figure = &Decimal.new(risk["metrics"][&1]["365d"]["value"])

      assert text(m, "[data-slot='figure']") == Format.percentage(figure.("volatility"))

      assert text(m, "[data-role='risk-m-max-drawdown'] dd") ==
               Format.signed_percentage(figure.("max_drawdown"))

      assert text(m, "[data-role='risk-m-risk-adjusted-return'] dd") ==
               Format.plain_decimal(figure.("risk_adjusted_return"), 2)

      caps = Floki.find(page, "#dashboard-asset-class-limits")
      assert text(caps) =~ "No cap configured"

      correlations = risk["metrics"]["correlations"]["pairs"]
      names = Map.new(risk["top_holdings"], &{&1["security_id"], &1["security_name"]})

      assert for(
               row <- Floki.find(caps, "tbody tr"),
               do:
                 {hd(texts(row, "[data-name-slot]")), hd(texts(row, ".entries__note")),
                  pairs(row)}
             ) ==
               for(
                 pair <- correlations,
                 do:
                   {names[pair["security_id_a"]], "with " <> names[pair["security_id_b"]],
                    [
                      {"Correlation", coefficient(pair["value"])},
                      {"Observations", "#{pair["observations"]}"},
                      {"Minimum", "#{pair["required"]}"}
                    ]}
               )

      assert {["-" <> _], [_ | _]} =
               correlations |> Enum.map(& &1["value"]) |> Enum.split_with(& &1)

      assert text(Floki.find(tab, "#risk-correlations")) ==
               text(Floki.find(caps, "details.perf-table-disclosure"))
    end
  end

  describe "the lens on a view and on a vanished view (Sprint 32 closing act, coverage)" do
    # User story:
    # As the operator whose dashboard reads one view,
    # I want the risk widgets' figures and their way to the tab to keep that
    # view, and a view deleted meanwhile to read Everything,
    # so that the tab opens on what the widget showed and a deleted view
    # never leaves a widget without figures.
    #
    # Acceptance criteria:
    # - On a dashboard scoped to a view the lens is GET
    #   /api/v1/portfolios/:id/risk?view=<id>'s: a view that holds nothing
    #   has an HHI of 0 beside the concentrated one of Everything.
    # - On a dashboard scoped to a view, „Regeln bearbeiten →“ of „Eigene
    #   Regeln“ opens /risk?view=<id>; a lens widget's foot leads nowhere
    #   since Sprint 41 F4 (its „Ganze Ansicht“ opened the same).
    # - On one at Everything it opens /risk?view=total, so the page shows
    #   Everything whatever view this browser remembers; Risk's way back
    #   keeps the view it shows (#1620: no other control changes it there).
    # - The lens' and the rules' read for a view that no longer exists
    #   answer what they answer for Everything.
    test "the figures and the way to the tab keep the view, and a deleted view reads Everything",
         %{conn: conn} do
      w = world()

      scope = view!("Leer", [])

      layout = [item("concentration", "row", 1, 1), item("own_rules", "row", 1, 5)]
      dashboard!("Ansicht", layout, scope.id)

      page = conn |> open("/") |> document()

      lens = "/api/v1/portfolios/#{w.portfolio.id}/risk"
      assert api_data(lens)["hhi"]["band"] == "concentrated"
      assert %{"band" => "low", "value" => value} = api_data(lens <> "?view=#{scope.id}")["hhi"]
      assert Decimal.equal?(value, 0)
      # An index of 0 is no low concentration: there is no name to weigh.
      assert Floki.find(page, "#dashboard-concentration [data-role='risk-hhi']") == []

      assert text(page, "#dashboard-concentration [data-role='widget-missing'] span") ==
               "No valued position in this view."

      href = "/risk?view=#{scope.id}"
      assert Floki.find(page, "#dashboard-concentration .widget__foot a") == []
      assert [_] = Floki.find(page, "#dashboard-own-rules a[href='#{href}']")

      everything = dashboard!("Alles", layout, nil)
      page = conn |> open("/dashboards/#{everything.id}") |> document()
      assert [_] = Floki.find(page, "#dashboard-own-rules a[href='/risk?view=total']")

      gone = view!("Weg", :all)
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
    # - A finding is its name, the measured figure, the line and its state, as
    #   the read answers them, the unit in the head where every rule has it.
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
      assert [row] = Floki.find(widget, "tbody tr")
      assert [%{"state" => "breached"} = finding] = findings["findings"]
      assert Floki.attribute(row, "data-state") == ["breached"]
      assert texts(widget, "thead th") == ["Rule", "Measured %", "Line %", "State"]
      assert [measured, line, state] = texts(row, "td.num")
      assert measured == Format.plain_decimal(Decimal.new(finding["value"]), 1)
      assert line == Format.plain_decimal(Decimal.new(finding["threshold"]), 1)
      assert state =~ "breached"

      assert text(Floki.find(widget, "[data-role='policy-rule-name']")) == "Nordic cap"

      counts = findings["summary"]

      assert Enum.zip(
               texts(widget, "[data-role='policy-rules-counts'] dt"),
               texts(widget, "[data-role='policy-rules-counts'] dd")
             ) ==
               for(
                 {label, key} <- [
                   {"Breached", "breached"},
                   {"Undetermined", "undetermined"},
                   {"Met", "ok"}
                 ],
                 do: {label, "#{counts[key]}"}
               )

      assert Floki.find(widget, "[phx-click='edit_rule'], [phx-click='new_rule']") == []
      assert [_] = Floki.find(widget, "a[href='/risk?view=total'][data-role='own-rules-edit']")

      tab = conn |> open("/risk") |> document()

      assert texts(tab, "#policy-findings tbody td") == texts(row, "td")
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
    # - The section's inner part stands on the widget's surface, without the
    #   tab's `section.workspace-section`. The fall is its one choice in sight;
    #   „Liste“ and „Wertpapiere“ stand in the ⋯ menu, where a press sends the
    #   focus back to the menu's button, and the list's head names both as
    #   chosen (ADR-0062, third amendment of 2027-01-01).
    test "answers the window, the list and the universe as the API does", %{conn: conn} do
      w = world()
      dashboard = dashboard!("Risiko", stacked([{"crash_section", "row"}]))
      view = open(conn, "/")

      rows = fn view ->
        view
        |> document()
        |> Floki.find("#dashboard-crash-section [data-role='measured'] tbody tr")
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

      section = "#dashboard-crash-section"
      menu = section <> " .widget__menu"

      named = fn ->
        view |> document() |> texts("#{section} [data-role='measured'] thead th") |> hd()
      end

      assert has_element?(view, menu <> " [data-list='losers'].is-active")
      assert has_element?(view, menu <> " [data-universe='depot'].is-active")
      assert named.() =~ "Losers in depot"
      refute has_element?(view, section <> " [data-anatomy='switch']")
      refute has_element?(view, section <> " .workspace-section")

      assert view |> document() |> Floki.find("#{section} select") |> length() == 1
      assert has_element?(view, section <> " select[name='crash'][aria-label='Window']")

      view |> element(menu <> " [data-list='winners']") |> render_click()
      assert_push_event(view, "dashboard-edit-focus", %{ids: ["widget-menu-crash_section"]})
      assert has_element?(view, "#widget-menu-crash_section")

      assert normalize.(rows.(view)) == expected.(ranking.("winners"))
      assert has_element?(view, menu <> " [data-list='winners'].is-active")
      assert named.() =~ "Winners in depot"

      view |> element(menu <> " [data-universe='catalogue']") |> render_click()

      catalogue =
        api_data(
          "/api/v1/crashes/#{URI.encode_www_form(w.window)}/rankings?universe=catalogue&list=winners"
        )

      assert normalize.(rows.(view)) == expected.(catalogue)
      assert has_element?(view, menu <> " [data-universe='catalogue'].is-active")
      assert has_element?(view, menu <> " [data-list='winners'].is-active")
      assert named.() =~ "Winners in the whole catalogue"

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
        |> Floki.find("#{section} [data-role='measured'] tbody tr")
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
end
