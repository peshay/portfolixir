defmodule PortfolixirWeb.DashboardAnatomyKindsTest do
  # What every widget kind draws at its sizes, on the review seed
  # (priv/demo/finding_surfaces_seed.exs), which fills every kind (DESIGN.md
  # → "The widget anatomy and the one surface"; ADR-0062). `setup_all` loads
  # the seed once and draws one board per size in German; the cases only read
  # the three boards and ask the API, so they share the module's one sandbox
  # connection. A new kind or size is a row here. What the browser makes of
  # the markup (the headline's size, one line, no box, nothing cut) is measured
  # by test/browser/widget_anatomy_test.exs and dashboard_lines_test.exs. That
  # no kind draws a second, compact form is
  # test/invariants/widget_one_form_own_ids_test.exs's.
  #
  # async: false -- the cases read through the one connection `setup_all`
  # opened, which only a shared sandbox gives them.
  use ExUnit.Case, async: false

  import Phoenix.ConnTest, only: [build_conn: 0, get: 2]
  import Phoenix.LiveViewTest, only: [live: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, node!: 2, signed_percent: 1, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.DataCase
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.ReviewSeedBoard
  alias PortfolixirWeb.SecurityEventLabel

  @endpoint PortfolixirWeb.Endpoint

  setup_all tags do
    DataCase.setup_sandbox(tags)
    ReviewSeedBoard.load_seed!()
    month_event_due_on_every_day!()
    no_booking_of_a_fixed_day!()

    %{
      s: board("Klein", every_kind("S")),
      m: board("Mittel", every_kind("M")),
      l: board("Groß", every_kind("L") ++ [{"sale_review", "row"}])
    }
  end

  # The figures a case expects are formatted as the German boards show them.
  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  # Every kind the registry gives `size`.
  defp every_kind(size),
    do: for(kind <- Widgets.kinds(), size in kind.sizes, do: {kind.key, size})

  # A stored dashboard of `items` ({kind, size}), as the page draws it in
  # German once every read has landed.
  defp board(name, items) do
    dashboard = dashboard!(name, stacked(items))
    {:ok, view, _html} = live(german(build_conn()), "/dashboards/#{dashboard.id}")
    view |> ReviewSeedBoard.render_board() |> document()
  end

  # The seed dates one event to a month, 45 days ahead, and the calendar read
  # counts a month's event as due while its month reaches into the next 30
  # days (`Events.upcoming/1`): on about every second day of a year. Moved to
  # the last of the 30 days it is due on every day, and stays the last of the
  # four dates „Fällig“ then has.
  defp month_event_due_on_every_day! do
    watch = Enum.find(Catalog.list_securities(), &(&1.name == "Helios Solar Systems SE"))
    [event] = Enum.filter(Events.list_for_security(watch.id), &(&1.timing == :month))

    {:ok, _event} =
      Events.update_event(Actor.owner_ui(), event, %{date: Date.add(Clock.today(), 30)})
  end

  # The seed's bond „Larkspur Rail“ comes from a file of fixed days: each of
  # its coupons and closes leaves 1J a year later and moved its figures
  # (+6.548,65 until 31 December 2026, +6.598,65 from the next day). Without
  # its bookings every figure below rests on days counted back from today.
  defp no_booking_of_a_fixed_day! do
    bonds = Enum.find(Portfolios.list_portfolios(), &(&1.name == "Anleihen"))
    [_, _ | _] = bookings = Ledger.list_transactions(portfolio_id: bonds.id)

    for booking <- bookings,
        do: {:ok, _deleted} = Ledger.delete_transaction(Actor.owner_ui(), booking)
  end

  defp kinds(board),
    do: Floki.attribute(board, "section[data-widget-kind]", "data-widget-kind")

  defp tile(board, kind, size),
    do: node!(board, "section[data-widget-kind='#{kind}'][data-size='#{size}']")

  # The tile without its head, its ⓘ and its footer.
  defp body(tile),
    do: tile |> Floki.filter_out(".widget__head") |> Floki.filter_out(".widget__foot")

  # What the eye reads in a part of the tile; "" where the tile draws none.
  defp shown(tile, selector),
    do: tile |> Floki.find(selector) |> Floki.filter_out(".visually-hidden") |> text()

  defp slot(tile, name), do: shown(tile, "[data-slot='#{name}']")

  # The companions of an M, each by its role: {label, figure}.
  defp companions(tile) do
    for cell <-
          Floki.find(
            tile,
            "[data-slot='companions'] .widget-companions__cell, [data-slot='companions'] .figure-grid__cell"
          ),
        into: %{} do
      {hd(Floki.attribute(cell, "data-role")), {shown(cell, "dt"), shown(cell, "dd")}}
    end
  end

  # GET /api/v1/performance with the parameters the board's period, 1J, reads
  # for `kind`.
  defp performance(kind) do
    {:ok, params} = Widgets.source_params(kind, "1y", Clock.today())
    api_data("/api/v1/performance", params)
  end

  defp gain(perf, places) do
    perf["end_value"]
    |> Decimal.new()
    |> Decimal.sub(Decimal.new(perf["start_value"]))
    |> Decimal.sub(Decimal.new(perf["net_external_flows"]))
    |> Format.signed_decimal(places)
    |> Kernel.<>(" EUR")
  end

  defp percentage(fraction), do: Format.signed_percentage(Decimal.new(fraction))

  # User story (ADR-0062's amendment of 2026-12-03, point 1, column S):
  # As the operator who reads a widget at S,
  # I want one figure, the line that says what it is, and at most one
  # companion,
  # so that the small tile answers its question at every width.
  #
  # Acceptance criteria:
  # - Each row: a kind, its title, its figure, its line, and what its
  #   companion draws.
  # - „Kennzahlen“ draws the parts of the wealth in place of a figure and its
  #   line, the cash last (ADR-0062, amendment of 2026-12-31, point 1).
  test "S: each kind's title, figure, line and companion", %{s: s} do
    rows = [
      {"total_value", "Gesamtwert", ~r/\A[\d.]+ EUR\z/, ~r/TTWROR/, "svg"},
      {"data_quality", "Datenqualität", ~r/\A\d+ offene Punkte\z/, ~r/./, nil},
      {"due", "Fällig", ~r/\A\d\d\.\d\d\.\d{4} bis \d\d\.\d\d\.\d{4}\z/, ~r/./, nil},
      {"off_target", "Abseits des Ziels", ~r/\A\d+ Kategorien\z/, ~r/außerhalb ±5\x{A0}Pp/u, nil},
      {"performance", "Rendite", ~r/%\z/, ~r/TTWROR/, "svg"},
      {"movers", "Tops und Flops", ~r/%\z/, ~r/./, "[data-role='movers-row']"},
      {"snapshots", "Snapshots", ~r/%\z/, ~r/\d\d\.\d\d\.\d{4}/, "svg"},
      {"concentration", "Klumpenrisiko", ~r/\A[\d.]+\z/, ~r/./, ".risk-hhi__track"},
      {"wealth_key_figures", "Kennzahlen", ~r/\A\z/, ~r/\A\z/, nil},
      {"cash_accounts", "Verrechnungs\u00ADkonten", ~r/\A[\d.]+ EUR\z/, ~r/\A\z/,
       "[data-role='cash-quote']"}
    ]

    wrong =
      for {kind, title, figure, line, companion} <- rows,
          tile = tile(s, kind, "S"),
          {part, right?} <- [
            title: shown(tile, ".widget__head h2") == title,
            figure: slot(tile, "figure") =~ figure,
            line: slot(tile, "line") =~ line,
            companion:
              is_nil(companion) or
                Floki.find(tile, "[data-slot='companions'] " <> companion) != []
          ],
          not right?,
          do: "#{kind}: the #{part} of #{text(tile)}"

    assert wrong == []

    assert Enum.sort(for row <- rows, do: elem(row, 0)) == Enum.sort(kinds(s)),
           "a kind on the S board without a row"

    parts = texts(tile(s, "wealth_key_figures", "S"), "[data-slot='parts'] [data-role='kf-part']")

    assert length(parts) == 5 and List.last(parts) =~ ~r/\ACash \D?[\d.]+,\d\x{A0}%\z/u,
           inspect(parts)

    # „Datenqualität“'s line opens its most severe finding's list; „Tops und
    # Flops“ names the highest on its line and the lowest beside its return.
    assert Floki.find(tile(s, "data_quality", "S"), "[data-slot='line'] a[href]") != []
    movers = tile(s, "movers", "S")
    assert Floki.find(movers, "[data-slot='line'] [data-role='movers-row']") != []
    assert shown(movers, "[data-slot='companions'] [data-role='movers-row']") =~ ~r/%\z/
  end

  # User story (ADR-0062's amendment of 2026-12-03, point 1, column S; Sprint
  # 41 F2):
  # As the operator reading the small tiles beside each other,
  # I want none of them to hold a list, a switch or an unfolding part, and
  # each to offer its full size,
  # so that what does not fit is one step away and never cut.
  #
  # Acceptance criteria:
  # - In no S: a list, a bar, a disclosure in the body, a switch.
  # - Every S offers „Vergrößern“ in its ⋯.
  # - „Datenqualität“ and „Abseits des Ziels“ set their unit right after the
  #   count, so the two counts beside each other read alike.
  test "S: no list, no switch, nothing unfolds, and the full size is offered", %{s: s} do
    for kind <- kinds(s), tile = tile(s, kind, "S") do
      listed = Floki.find(body(tile), "ul, ol, .widget-row, .attention-list, details")
      assert listed == [], "#{kind}: #{Floki.raw_html(listed)}"
      assert Floki.find(tile, "[data-anatomy='bar'], [data-anatomy='switch']") == [], kind
      assert Floki.find(tile, "[data-role='menu-full']") != [], "#{kind}: no full size"
    end

    for kind <- ~w(data_quality off_target) do
      value = node!(tile(s, kind, "S"), "[data-slot='figure'] .widget-figure__value")
      assert [count, {"small", _attributes, _unit}] = Floki.children(value), kind
      assert count =~ ~r/\A\d+\z/, "#{kind}: #{inspect(count)} before its unit"
    end
  end

  # User story (ADR-0062's amendments of 2026-12-03 and 2026-12-08, column M):
  # As the operator who reads a figure's widget at M,
  # I want its figure, its line and beside them what its S has no room for,
  # so that one figure leads and each companion is the one the API answers.
  #
  # Acceptance criteria:
  # - Every part equals the route that answers it for the board's scope
  #   (Everything) and period (1J): the valuation, the performance, the latest
  #   snapshot's comparison, the risk metrics over 365 days.
  test "M: a figure with its companions, each as its route answers", %{m: m} do
    valuation = api_data("/api/v1/valuation")
    total = performance("total_value")
    key_figures = performance("wealth_key_figures")
    portfolio = Portfolios.first_portfolio()
    [latest | _older] = api_data("/api/v1/snapshots")["snapshots"]

    since =
      api_data("/api/v1/portfolios/#{portfolio.id}/snapshots/#{latest["id"]}/comparison")

    risk = api_data("/api/v1/portfolios/#{portfolio.id}/risk")["metrics"]

    [volatility, drawdown, risk_adjusted] =
      for metric <- ~w(volatility max_drawdown risk_adjusted_return),
          do: Decimal.new(risk[metric]["365d"]["value"])

    expected = %{
      "total_value" => %{
        figure: Format.whole_money(Decimal.new(valuation["total_with_cash"])) <> " EUR",
        line: signed_percent(total["ttwror"]) <> " TTWROR · 1J",
        companions: %{
          "total-result" =>
            {"Ergebnis · 1J", Format.signed_whole_money(Decimal.new(total["result"]))},
          "total-irr" => {"IRR · 1J", Format.signed_percentage(Decimal.new(total["irr"]))},
          "total-cash-quote" =>
            {"Cashquote", Format.percentage(Decimal.new(valuation["cash_quote"]))}
        }
      },
      "snapshots" => %{
        figure: signed_percent(since["real_ttwror"]),
        line: "seitdem · #{Format.date(Date.from_iso8601!(latest["as_of"]))} · #{latest["name"]}",
        companions: %{
          "snapshots-frozen" =>
            {"Eingefroren", Format.signed_percentage(Decimal.new(since["snapshot_return"]))},
          "snapshots-costs" =>
            {"Kosten seitdem",
             Format.whole_money(Decimal.new(since["transaction_costs"])) <> " EUR"},
          "snapshots-left-out" =>
            {"Ausgelassen", "#{length(since["gaps"]["unvalued_securities"])} Wertpapiere"}
        }
      },
      # The parts of the wealth stand in place of the total and its line.
      "wealth_key_figures" => %{
        figure: "",
        line: "",
        companions: %{
          "kf-result" => {"Ergebnis", gain(key_figures, 0)},
          "kf-ttwror" => {"TTWROR", percentage(key_figures["ttwror"])},
          "kf-irr" => {"IRR", percentage(key_figures["irr"])}
        }
      },
      "key_figures" => %{
        figure: Format.percentage(volatility),
        line: "Volatilität p. a. · tägliche Renditen · 1J",
        companions: %{
          "risk-m-max-drawdown" => {"Max. Rückgang", Format.signed_percentage(drawdown)},
          "risk-m-risk-adjusted-return" =>
            {"Risikoadjustierte Rendite", Format.plain_decimal(risk_adjusted, 2)}
        }
      }
    }

    drawn =
      Map.new(Map.keys(expected), fn kind ->
        tile = tile(m, kind, "M")

        {kind,
         %{figure: slot(tile, "figure"), line: slot(tile, "line"), companions: companions(tile)}}
      end)

    assert drawn == expected

    # The seed's own figures, so that the tile and the route cannot be wrong
    # together: Depot Süd's euro deposit counts as a flow, while the dollar
    # shares it bought have no rate and are left out of the value. What a
    # rate brought into the result or its want took out of it is no return
    # (#1690): 5,504.89 EUR of the 6,072.55 were earned.
    assert drawn["total_value"].companions["total-result"] == {"Ergebnis · 1J", "+6.073"}
    assert drawn["total_value"].companions["total-irr"] == {"IRR · 1J", "+8,0\u00A0%"}

    assert shown(tile(m, "snapshots", "M"), "[data-slot='line'] [data-name-slot]") ==
             latest["name"]
  end

  # User story (ADR-0062's amendment of 2026-12-03, points 1 and 6, column M):
  # As the operator who reads a list's widget at M,
  # I want what matters first in it, three rows a list, each opening where it
  # is worked on,
  # so that the tile names the worst without a list screen.
  #
  # Acceptance criteria:
  # - „Datenqualität“: the count, the three most severe findings, each its
  #   severity in a word, not by its dot's colour alone, and its list, and how many more the
  #   full size has: no finding is said twice.
  # - „Fällig“: the calendar read's next date with its security and kind of
  #   event, and the three dates after it.
  # - „Abseits des Ziels“: the count, the threshold and the plan, the three
  #   largest drifts.
  # - „Tops und Flops“: no figure and no contribution; the three highest and
  #   the three lowest price returns, each with its bar.
  test "M: a list's three first rows", %{m: m} do
    quality = tile(m, "data_quality", "M")
    assert shown(quality, ".widget__head h2") == "Datenqualität"
    assert slot(quality, "figure") == "5 offene Punkte"
    assert slot(quality, "line") == "2 weitere in voller Größe"
    assert node!(quality, "[data-slot='line'] a[href*='full=data_quality']")

    findings =
      for link <- Floki.find(quality, "[data-slot='body'][data-role='data-quality-top'] a") do
        {hd(Floki.attribute(link, "data-role")), text(link), hd(Floki.attribute(link, "href"))}
      end

    assert findings == [
             {"dq-two-scales", "Problem: 3 Anleihen auf zwei Preisskalen",
              "/securities?dq=two_scales&holding=held"},
             {"dq-implausible-quote", "Problem: 1 Kursreihe gegen ihre Buchungen",
              "/securities?dq=implausible_quote&holding=held"},
             {"dq-quotes", "Achtung: 18 Kurse älter als 7 Tage",
              "/securities?dq=stale_quote&holding=held"}
           ]

    assert Floki.find(quality, "[data-role='data-quality-top'] .visually-hidden") == []

    due = tile(m, "due", "M")
    assert shown(due, ".widget__head h2") == "Fällig"
    names = Map.new(Catalog.list_securities(), &{&1.id, &1.name})
    [next | later] = Events.upcoming(days: 30, limit: 8)
    # A period: its first day, and under it its last.
    assert slot(due, "figure") ==
             "#{Format.date(next.date)} bis #{Format.date(next.date_end)}"

    assert slot(due, "line") =~ names[next.security_id]
    assert slot(due, "line") =~ "Ende der Haltefrist"
    assert slot(due, "line") =~ "ohne Bestand"

    dates =
      for row <- Floki.find(due, "[data-slot='body'] [data-role='upcoming-event']") do
        {shown(row, ".num"), shown(row, "[data-name-slot]"), hd(Floki.attribute(row, "href"))}
      end

    # Two: the third has given its place to the period's last day.
    assert length(later) == 3

    assert dates ==
             for(
               event <- Enum.take(later, 2),
               do:
                 {SecurityEventLabel.date(event), names[event.security_id],
                  "/securities/#{event.security_id}?tab=events"}
             )

    drifts = tile(m, "off_target", "M")
    assert shown(drifts, ".widget__head h2") == "Abseits des Ziels"
    assert slot(drifts, "figure") == "5 Kategorien"
    assert slot(drifts, "line") == "außerhalb ±5\u00A0Pp · Plan „Plan“"

    assert for(
             row <- Floki.find(drifts, "[data-slot='body'] [data-role='drift-alert']"),
             do: {shown(row, "[data-name-slot]"), shown(row, ".num")}
           ) == [
             {"Growth", "−29,9\u00A0Pp"},
             {"Global Core", "−18,8\u00A0Pp"},
             {"Platforms", "−11,1\u00A0Pp"}
           ]

    movers = tile(m, "movers", "M")
    assert shown(movers, ".widget__head h2") == "Tops und Flops"
    assert slot(movers, "figure") == ""

    assert Floki.find(movers, "[data-role='movers-switch'], [data-role='movers-contribution']") ==
             []

    for {half, rows} <- [
          {"highest",
           [
             {"Allianz SE vinkulierte Namens-Aktien o.N.", "+31,4"},
             {"Apple Inc. Registered Shares o.N.", "+25,3"},
             {"NVIDIA Corporation Registered Shares DL-,001", "+19,9"}
           ]},
          {"lowest",
           [
             {"iShares Core MSCI World UCITS ETF USD (Acc)", "−0,6"},
             {"Vanguard FTSE All-World UCITS ETF USD Acc", "+0,3"},
             {"Bitcoin", "+12,3"}
           ]}
        ] do
      drawn =
        Floki.find(
          movers,
          "[data-role='movers-m'] [data-half='#{half}'] [data-role='movers-row']"
        )

      assert for(
               row <- drawn,
               do: {shown(row, "[data-name-slot]"), shown(row, "[data-role='movers-figure']")}
             ) == rows

      assert Enum.all?(drawn, &(Floki.find(&1, "[data-anatomy='bar']") != [])), half
    end
  end

  # User story (board ux-design-2026-11-25-sprint32/07 ①, 1, 2 and 9):
  # As the operator reading a large widget,
  # I want its switch in sight and the way its figures are made behind ⓘ,
  # so that the body holds the figures alone.
  #
  # Acceptance criteria:
  # - The method's word stands in the ⓘ and nowhere in the body.
  # - The switch between „Dips“ and „Erholt“ stands in the head. The one of
  #   „Tops und Flops“ stands over the ranking it turns, at every width where a
  #   phone draws it (Sprint 46 W6): in the head it broke the title's line at
  #   760, 834 and 1024 px.
  # - „Wertentwicklung“ keeps its title at L, „Crash-Chart“ names its
  #   benchmark under its title, never in it.
  test "L: the head holds the title and the method, the switch is in sight", %{l: l} do
    for {kind, method} <- [
          {"movers", "Schlusskurs"},
          {"off_target", "oder mehr"},
          {"sale_review", "FIFO"},
          {"bitcoin_cycle", "keine Prognose"}
        ] do
      tile = tile(l, kind, "L")
      assert text(tile, ".widget__head [data-role='section-info']") =~ method, kind
      refute text(body(tile)) =~ method, "#{kind} says its method in the body"
    end

    for {kind, switch, place} <- [
          {"movers", "movers-switch", "[data-role='movers-l'] > "},
          {"dips", "dips-mode", ".widget__head [data-anatomy='switch'] "}
        ] do
      tile = tile(l, kind, "L")
      assert Floki.find(tile, "[data-role='#{switch}']") |> length() == 1, kind
      assert Floki.find(tile, place <> "[data-role='#{switch}']") != [], kind
    end

    assert shown(tile(l, "performance", "L"), ".widget__head h2") == "Wertentwicklung"
    chart = tile(l, "crash_chart", "L")
    assert shown(chart, ".widget__head h2") == "Dips und Crashes"
    assert shown(chart, "[data-role='crash-chart-benchmark']") =~ "Vanguard"
  end

  # User story (board ux-design-2026-11-25-sprint32/07 ①, 3, 8 and 10; Sprint
  # 38 K5):
  # As the operator reading a large widget,
  # I want its findings as rows, each amount in the row it belongs to, a bar
  # under every ranked row and the cycle as a picture,
  # so that I compare rows and never read a paragraph of figures.
  #
  # Acceptance criteria:
  # - „Datenqualität“: a list, each finding a row with its one link, and no
  #   red note.
  # - „Allokation und Drift“: a row per category and cash, its figures in
  #   columns whose units stand in the head, and its bar under them.
  # - „Tops und Flops“: a bar in every row of both rankings.
  # - „Bitcoin-Zyklus“: its plot with both analog bands, from the closes the
  #   page hands it.
  test "L: the body's rows and pictures", %{l: l} do
    quality = tile(l, "data_quality", "L")
    findings = Floki.find(quality, "ul#dashboard-dq-line > li.widget-findings__row")
    assert length(findings) >= 3
    assert Enum.all?(findings, &(length(Floki.find(&1, "a[data-role^='dq-']")) == 1))
    assert Floki.find(quality, ".data-note") == []

    drift = tile(l, "allocation_drift", "L")
    heads = texts(drift, "[data-role='allocation-drift-table'] thead th")
    assert heads == ["Kategorie", "Ist %", "Soll %", "Drift Pp", "≈ zum Soll EUR"]
    rows = Floki.find(drift, "[data-role='allocation-drift-row']")
    assert rows != []
    assert length(Floki.find(rows, "[data-role='drift-to-target'] [title]")) == length(rows)
    assert length(Floki.find(rows, "[data-role='target-bar']")) == length(rows)

    movers = tile(l, "movers", "L")

    for ranking <- ~w(movers-return movers-contribution) do
      rows = Floki.find(movers, "[data-role='#{ranking}'] [data-role='movers-row']")
      assert rows != [], ranking
      assert Enum.all?(rows, &(Floki.find(&1, "[data-anatomy='bar']") != [])), ranking
    end

    plot = node!(tile(l, "bitcoin_cycle", "L"), "[data-slot='body'] [data-role='cycle-plot']")
    assert length(Floki.find(plot, "[data-role='plot-box']")) == 2
  end

  # User story (board ux-design-2026-11-25-sprint32/07 ① 7; Sprint 41 F4,
  # board 04 A):
  # As the operator following a widget's footer link,
  # I want a link only where it leads to a form or a worklist, named for what
  # is done there and the same at every size,
  # so that one target never reads three ways and no foot sends me to the
  # content I have.
  #
  # Acceptance criteria:
  # - Of every tile on the three boards only these have a link, one each. The
  #   sections („Zeile“) that lead to a form are in their own files.
  test "footers: a link only to a form or a worklist, named alike at every size", boards do
    linked =
      for {board, size} <- [{boards.s, "S"}, {boards.m, "M"}, {boards.l, "L"}],
          kind <- kinds(board),
          link <- Floki.find(board, footer_links(kind, size)),
          do: {kind, size, text(link)}

    assert linked == [
             {"data_quality", "S", "Wertpapiere prüfen →"},
             {"snapshots", "S", "Vergleichen →"},
             {"data_quality", "M", "Wertpapiere prüfen →"},
             {"trading_activity", "M", "Buchungen bearbeiten →"},
             {"snapshots", "M", "Vergleichen →"},
             {"data_quality", "L", "Wertpapiere prüfen →"},
             {"trading_activity", "L", "Buchungen bearbeiten →"},
             {"allocation_drift", "L", "Ziele bearbeiten →"}
           ]

    assert Floki.attribute(boards.m, footer_links("data_quality", "M"), "href") ==
             ["/securities?holding=held"]
  end

  defp footer_links(kind, size),
    do: "section[data-widget-kind='#{kind}'][data-size='#{size}'] .widget__foot a"

  # User story (board ux-design-2026-11-25-sprint32/07 ① 3, 4; Sprint 34 G2):
  # As the operator reading a total or a list that leaves something out,
  # I want that said on the footer's line, in brief where the row is shared
  # and whole for a screen reader,
  # so that the warning does not push the figures down and loses nothing.
  #
  # Acceptance criteria:
  # - „Gesamtwert“ at S, M and L: one footer, which holds the note and its
  #   status region, and none in the body; at M in brief.
  # - „Verkaufsrückblick“ at L: the brief words with each reason's count in
  #   the tooltip, the full note visually hidden; at „Zeile“ the full note
  #   drawn. None in the body.
  # - „Allokation und Drift“ names its plan there; „Fällig“ says how many more
  #   are due, or the span it reads; „Abseits des Ziels“ names the view.
  test "footers: what a figure leaves out, and its scope", %{s: s, m: m, l: l} do
    for {board, size} <- [{s, "S"}, {m, "M"}, {l, "L"}] do
      tile = tile(board, "total_value", size)
      foot = node!(tile, ".widget__foot")
      assert Floki.find(foot, "[id^='dashboard-wealth-card-status']") != [], size
      assert Floki.find(foot, "[data-role^='wealth-card-excluded']") != [], size
      assert Floki.find(body(tile), "[data-role^='wealth-card-excluded']") == [], size
    end

    assert shown(tile(m, "total_value", "M"), "[data-role='wealth-card-excluded-brief']") ==
             "Nicht alles enthalten"

    for size <- ~w(L row) do
      body = body(tile(l, "sale_review", size))
      assert Floki.find(body, "[data-role^='trades-card-excluded']") == [], size
    end

    foot = node!(tile(l, "sale_review", "L"), ".widget__foot")
    brief = node!(foot, "[data-role='trades-card-excluded-brief']")
    assert shown(brief, "[aria-hidden='true']") == "2 Verkäufe fehlen bei den Trades"

    assert Floki.attribute(brief, "title") == [
             "Fehlt bei den Trades: 1 Verkauf ohne gespeicherten Wechselkurs; " <>
               "1 Verkauf, dessen Kauf keinen Gegenwert in seiner Währung hat."
           ]

    note = text(foot, ".visually-hidden [data-role='trades-card-excluded']")
    assert note =~ "Harborline Freight Inc."
    assert note =~ "Arbolia Inc."

    row = node!(tile(l, "sale_review", "row"), ".widget__foot")
    assert shown(row, "[data-role='trades-card-excluded']") =~ "Arbolia Inc."
    assert Floki.find(row, "[data-role='trades-card-excluded-brief']") == []

    drift = tile(l, "allocation_drift", "L")
    assert shown(drift, ".widget__foot [data-role='allocation-drift-basis']") =~ "Plan"
    assert Floki.find(body(drift), "[data-role='allocation-drift-basis']") == []

    assert shown(tile(s, "due", "S"), ".widget__foot") =~ "+3 weitere"
    assert shown(tile(m, "due", "M"), ".widget__foot") =~ "+1 weiterer"
    assert shown(tile(m, "off_target", "M"), ".widget__foot") =~ "Ansicht Alles"
  end
end
