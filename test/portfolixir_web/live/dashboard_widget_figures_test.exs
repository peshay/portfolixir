defmodule PortfolixirWeb.DashboardWidgetFiguresTest do
  # Sprint 31 D3 (FR-60; ADR-0062 §1, §12; plan D-1 exit criterion 1): a
  # widget carries no figure of its own. Per kind of the Overview, every
  # figure the widget shows — in its wide form and in its compact form — is
  # compared with its source route's answer for the same scope (the
  # template's: Everything here) and period, called through the conn with
  # the API's bearer token.
  #
  # Covered elsewhere for the wide form, with the same rule: „Tops und
  # Flops“ in dashboard_movers_test.exs (every row, figure and count
  # against GET /api/v1/movers), the cycle card in
  # security_cycle_range_test.exs (the bands against
  # GET /api/v1/securities/:id/cycles). Synthetic data only.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30):
  # the compact forms of the larger sizes are read on a stored dashboard.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.Format

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

  defp loaded(conn, path \\ "/") do
    {:ok, view, _html} = live(conn, path)
    render_async(view)
    view |> render() |> Floki.parse_document!()
  end

  # A stored dashboard of `items` ({kind, size}), one under the other,
  # opened at its address (a stored „Überblick“ may come first in the menu,
  # Sprint 34 C5): the compact forms of the larger sizes, whose rows the
  # S's figure and line do not draw (the S32 closing act).
  defp loaded_at(conn, items) do
    {layout, _row} =
      Enum.map_reduce(items, 1, fn {kind, size}, row ->
        {:ok, {_w, h}} = Widgets.dimensions(size)
        {%{"kind" => kind, "size" => size, "col" => 1, "row" => row}, row + h}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Größer",
        "layout" => layout
      })

    loaded(conn, "/dashboards/#{dashboard.id}")
  end

  defp compact(doc, widget), do: Floki.find(doc, "##{widget} [data-form='compact']")
  # An S's slot (Sprint 34 C2): what it draws at every width.
  defp slot(doc, widget, name), do: Floki.find(doc, "##{widget} [data-slot='#{name}']")
  defp wide(doc, widget), do: Floki.find(doc, "##{widget} [data-form='wide']")

  defp money(value), do: Format.money(Decimal.new(value))
  defp percent(value), do: Format.signed_percent(Decimal.new(value)) <> "%"

  # A held position priced today, one with a stale quote (16 days), a
  # closed trade, and cash.
  defp seed do
    world = base_world()
    today = Clock.today()
    fresh = create_security!(name: "Fresh Co", ticker: "FRS")
    stale = create_security!(name: "Stale Co", ticker: "STL")
    deposit!(world, "5000", Date.add(today, -400))
    buy!(world, fresh, quantity: "10", price: "100", date: Date.add(today, -380))
    buy!(world, stale, quantity: "4", price: "50", date: Date.add(today, -380))
    sell!(world, fresh, quantity: "2", price: "130", date: Date.add(today, -20))
    put_quotes!(fresh, [{Date.add(today, -1), "120"}, {today, "125"}])
    put_quote!(stale, Date.add(today, -16), "55")
    Map.merge(world, %{fresh: fresh, stale: stale, today: today})
  end

  # User story:
  # As the operator reading „Gesamtwert“,
  # I want its total, its cash quote, its returns and its quote date to be
  # the figures the agent reads for the same scope and period,
  # so that the widget and the API never disagree.
  #
  # Acceptance criteria:
  # - At S (the template's until Sprint 33, read from a copy stored then;
  #   Sprint 34 C5 made the template's M), at every width since Sprint 34
  #   C2 (ADR-0062's
  #   amendment of 2026-12-03, point 1): the figure is the total and its
  #   currency of GET /api/v1/valuation, its line the dashboard period's
  #   (1J) TTWROR of GET /api/v1/performance?period=1y, its companion the
  #   course in miniature; one markup, no compact form beside it (until
  #   Sprint 34 the compact form drew the total and its change again).
  # - The strip at M: dashboard_d4_widgets_test.exs.
  test "„Gesamtwert“ draws GET /api/v1/valuation and the performance read", %{conn: conn} do
    seed()
    Portfolixir.DashboardFixtures.overview_until_sprint33!()
    doc = loaded(conn)
    valuation = api("/api/v1/valuation?include_positions=false")
    one_year = api("/api/v1/performance?period=1y")

    total = money(valuation["total_with_cash"])
    figure = slot(doc, "dashboard-wealth", "figure")
    assert text(Floki.find(figure, "[data-count-digits]")) == total
    assert text(Floki.find(figure, ".value-suffix")) == valuation["base_currency"]

    assert text(slot(doc, "dashboard-wealth", "line")) ==
             percent(one_year["ttwror"]) <> " TTWROR · 1Y"

    assert Floki.find(slot(doc, "dashboard-wealth", "companions"), "svg[data-role='total-spark']") !=
             []

    assert Floki.find(doc, "#dashboard-kpi-strip") == []
    assert compact(doc, "dashboard-wealth") == []
  end

  # User story (the S32 closing act, PR 2's design critic; board 06, board
  # 07 ② 2 and 7; crop u393; since Sprint 34 C2 at every width, ADR-0062's
  # amendment of 2026-12-03, point 1):
  # As the operator reading „Überblick“, on a phone as at the desk,
  # I want each S as the anatomy draws it — its figure and one line under
  # it —, the same at every width,
  # so that the tiles are not 700 px tall, nothing in them is cut, and an
  # S says the same wherever I read it.
  #
  # Acceptance criteria:
  # - „Gesamtwert“: the total of GET /api/v1/valuation and one line, the
  #   item's period's TTWROR (1J) of GET /api/v1/performance?period=1y;
  #   Sprint 31's strip of four rows (TTWROR, Cashquote, Letzte Buchung,
  #   Kurse) is gone, as Sprint 32 E4 removed it from the wide form.
  # - „Datenqualität“ at S: how many findings there are as the figure (as
  #   many as L lists), the most severe one's short line under it (its
  #   link the list's; until Sprint 34 the S listed three findings and
  #   „+n more“).
  # - „Fällig“ at S: the next date of GET /api/v1/events/upcoming as the
  #   figure, its security as the line, how many more in the footer (until
  #   Sprint 34 the rest unfolded behind „+n more“ in the compact form).
  # - No compact form and no list row (`.widget-row`, `ul`) in any of the
  #   three.
  test "an S is a figure and one line at every width", %{conn: conn} do
    world = seed()
    # „Gesamtwert“ and „Fällig“ at S, as a copy stored up to Sprint 33 holds
    # them (Sprint 34 C5 made the template's M).
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    for {security, days} <- [{world.fresh, 3}, {world.stale, 12}, {world.fresh, 20}] do
      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: security.id,
          kind: "earnings",
          timing: "exact",
          source_quality: "primary",
          date: Date.add(world.today, days)
        })
    end

    doc = loaded(conn)
    valuation = api("/api/v1/valuation?include_positions=false")
    one_year = api("/api/v1/performance?period=1y")
    [next | rest] = api("/api/v1/events/upcoming?days=30")["events"]

    assert text(slot(doc, "dashboard-wealth", "figure")) =~ money(valuation["total_with_cash"])

    assert text(slot(doc, "dashboard-wealth", "line")) ==
             percent(one_year["ttwror"]) <> " TTWROR · 1Y"

    for role <- ~w(kpi-ttwror kpi-cash-quote kpi-last-booking kpi-freshness) do
      assert Floki.find(doc, "#dashboard-wealth [data-compact-role='#{role}']") == []
    end

    count =
      conn
      |> loaded_at([{"data_quality", "L"}])
      |> wide("dashboard-data-quality")
      |> Floki.find("[data-role^='dq-']")
      |> length()

    assert text(slot(doc, "dashboard-data-quality", "figure")) == ngettext_open_points(count)
    # The world's one stale quote is its most severe finding (an
    # attention; the rest are notes).
    [first] = Floki.find(slot(doc, "dashboard-data-quality", "line"), "a")
    assert hd(Floki.attribute(first, "class")) =~ "is-attention"
    assert Floki.attribute(first, "data-role") == ["dq-quotes"]

    assert text(slot(doc, "dashboard-upcoming", "figure")) ==
             Format.date(Date.from_iso8601!(next["date"]))

    assert text(slot(doc, "dashboard-upcoming", "line")) =~ "Fresh Co"

    assert text(Floki.find(doc, "#dashboard-upcoming [data-role='upcoming-more']")) ==
             "+#{length(rest)} more"

    for widget <- ~w(dashboard-wealth dashboard-data-quality dashboard-upcoming) do
      assert compact(doc, widget) == [], widget
      assert Floki.find(doc, "##{widget} .widget-row, ##{widget} ul") == [], widget
    end
  end

  defp ngettext_open_points(1), do: "1 open point"
  defp ngettext_open_points(count), do: "#{count} open points"

  # User story:
  # As the operator reading „Datenqualität“,
  # I want each count to be the length of the list its link opens, as the
  # agent reads it,
  # so that a count never promises a list of another size.
  #
  # Acceptance criteria:
  # - At S (the template's): the line is the most severe finding's short
  #   counted line, here the stale quotes (until Sprint 34 C2 the S's wide
  #   form drew one short line per finding, the missing logos' included).
  # - At L (a line per finding, in the one form every width draws since
  #   Sprint 39 W1; until then a compact form drew a row per finding under
  #   720 px): the stale-quote and the missing-logo counts equal the
  #   lengths of GET /api/v1/securities?data_quality=<set> over the held
  #   securities.
  test "„Datenqualität“ counts what GET /api/v1/securities lists", %{conn: conn} do
    seed()
    doc = loaded(conn)

    stale = length(api("/api/v1/securities?data_quality=stale_quote&holding_status=held"))
    logo = length(api("/api/v1/securities?data_quality=missing_logo&holding_status=held"))
    assert stale == 1
    assert logo == 2

    line = slot(doc, "dashboard-data-quality", "line")
    assert text(Floki.find(line, "[data-role='dq-quotes']")) == "#{stale} quote older than 7 days"

    large = loaded_at(conn, [{"data_quality", "L"}])
    wide = wide(large, "dashboard-data-quality")

    assert text(Floki.find(wide, "[data-role='dq-quotes']")) ==
             "one held security without a quote in 7 days"

    assert text(Floki.find(wide, "[data-role='dq-logo']")) =~ "#{logo} without a logo"
    assert compact(large, "dashboard-data-quality") == []
  end

  # User story:
  # As the operator reading „Fällig“,
  # I want its rows to be GET /api/v1/events/upcoming's events for the
  # same 30 days,
  # so that the widget and the agent list the same dates.
  #
  # Acceptance criteria:
  # - At M (Sprint 34 C3; until then C1's wide form listed every event):
  #   the figure is the route's first event, the body's rows the events
  #   after it, in its order, each with its date and its security.
  # - At S (the template's until Sprint 33, read from a copy stored then):
  #   the figure is the route's first event's date,
  #   linked to its security's events; the footer says how many more
  #   (until Sprint 34 C2 the S's wide form drew two dated lines and its
  #   compact form the rest behind „+n more“).
  test "„Fällig“ lists GET /api/v1/events/upcoming", %{conn: conn} do
    world = seed()
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    for {security, days} <- [{world.fresh, 3}, {world.stale, 12}] do
      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: security.id,
          kind: "earnings",
          timing: "exact",
          source_quality: "primary",
          date: Date.add(world.today, days)
        })
    end

    doc = loaded(conn)
    events = api("/api/v1/events/upcoming?days=30")["events"]
    assert length(events) == 2

    expected =
      Enum.map(events, fn event ->
        {"/securities/#{event["security_id"]}?tab=events",
         Format.date(Date.from_iso8601!(event["date"]))}
      end)

    [next_link] = Floki.find(slot(doc, "dashboard-upcoming", "figure"), "a")
    assert {hd(Floki.attribute(next_link, "href")), text(next_link)} == hd(expected)

    assert text(Floki.find(doc, "#dashboard-upcoming [data-role='upcoming-more']")) ==
             "+1 more"

    medium = loaded_at(conn, [{"due", "M"}])
    [m_next] = Floki.find(slot(medium, "dashboard-upcoming", "figure"), "a")
    assert {hd(Floki.attribute(m_next, "href")), text(m_next)} == hd(expected)

    rows =
      medium
      |> slot("dashboard-upcoming", "body")
      |> Floki.find("[data-role='upcoming-event']")
      |> Enum.map(&{hd(Floki.attribute(&1, "href")), text(Floki.find(&1, ".num"))})

    assert rows == tl(expected)
  end

  # User story (Sprint 34 closing act, correctness lens, finding 1):
  # As the operator reading „Fällig“'s footer,
  # I want „+n more“ to count every date due in the 30 days after the
  # ones the tile names, as GET /api/v1/events/upcoming lists them,
  # so that a busy month is not told as a quiet one.
  #
  # Acceptance criteria:
  # - With 20 dates due, S says „+19 more“ and M „+16 more“ (until the
  #   closing act the read stopped at eight dates: „+7“ and „+4“).
  test "„Fällig“'s „+n more“ counts the whole 30 days", %{conn: conn} do
    world = seed()
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    for day <- 1..20 do
      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: Enum.at([world.fresh, world.stale], rem(day, 2)).id,
          kind: "earnings",
          timing: "exact",
          source_quality: "primary",
          date: Date.add(world.today, day)
        })
    end

    total = length(api("/api/v1/events/upcoming?days=30")["events"])
    assert total == 20

    assert text(Floki.find(loaded(conn), "#dashboard-upcoming [data-role='upcoming-more']")) ==
             "+#{total - 1} more"

    medium = loaded_at(conn, [{"due", "M"}])

    assert text(Floki.find(medium, "#dashboard-upcoming [data-role='upcoming-more']")) ==
             "+#{total - 4} more"
  end

  # User story (Sprint 34 C2; ADR-0062's amendment of 2026-12-03, point
  # 1; until then Sprint 31's closing act drew two dates on a line each and
  # the rest behind „+n more“, a disclosure in the widget):
  # As the operator reading „Fällig“ at S,
  # I want the next date and its security, and the basis where nothing
  # more is due,
  # so that the small widget says the same at every width and nothing due
  # is hidden in a list it cannot hold.
  #
  # Acceptance criteria:
  # - One upcoming date: the figure is its date, the line its security; the
  #   footer the short basis, no „+n more“; no list, no disclosure.
  test "„Fällig“ at S shows the next date, and the basis when no more is due", %{conn: conn} do
    world = seed()
    Portfolixir.DashboardFixtures.overview_until_sprint33!()

    {:ok, _event} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: world.fresh.id,
        kind: "earnings",
        timing: "exact",
        source_quality: "primary",
        date: Date.add(world.today, 3)
      })

    doc = loaded(conn)

    assert text(slot(doc, "dashboard-upcoming", "figure")) ==
             Format.date(Date.add(world.today, 3))

    assert text(slot(doc, "dashboard-upcoming", "line")) =~ "Fresh Co"
    assert Floki.find(doc, "#dashboard-upcoming [data-role='upcoming-more']") == []

    assert text(Floki.find(doc, "#dashboard-upcoming [data-role='upcoming-basis-short']")) ==
             "Whole catalogue · next 30 days"

    assert Floki.find(doc, "#dashboard-upcoming ul, #dashboard-upcoming .widget__wide details") ==
             []
  end

  # User story:
  # As the operator reading „Abseits des Ziels“,
  # I want each category's drift to be the allocation read's drift,
  # so that the widget shows the figure the agent reads.
  #
  # Acceptance criteria:
  # - Wide and compact at L: each listed category is one the allocation
  #   route answers beyond ±5 pp, its drift in points and in money equal
  #   to the route's drift_weight and drift_value (until Sprint 34 C2 the
  #   S's wide form listed them too).
  # - At S the figure is how many categories that is, the line the rule;
  #   one markup (until Sprint 34 C2 a compact form drew the count again).
  test "„Abseits des Ziels“ draws the allocation read's drift", %{conn: conn} do
    world = seed()

    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Steering"})

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Core"
      })

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), world.fresh.id, tree.id, core.id)

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => core.id, "target_weight" => "0.3"}
      ])

    {:ok, _} = Portfolios.set_cash_target(Actor.owner_ui(), world.portfolio, Decimal.new("0.7"))

    doc = loaded(conn)
    large = loaded_at(conn, [{"off_target", "L"}])

    answer =
      api("/api/v1/portfolios/#{world.portfolio.id}/allocation?classification_id=#{tree.id}")

    category = Enum.find(answer["categories"], &(&1["name"] == "Core"))
    drift = Decimal.new(category["drift_weight"])
    assert Decimal.compare(Decimal.abs(drift), Decimal.new("0.05")) == :gt

    [row] =
      large
      |> wide("dashboard-attention")
      |> Floki.find("[data-role='drift-alert']")
      |> Enum.filter(&(text(Floki.find(&1, ".attention-name")) == "Core"))

    assert text(Floki.find(row, ".num")) =~ Format.percent(Decimal.abs(drift)) <> " pp"
    assert text(Floki.find(row, ".num")) =~ money(category["drift_value"])

    # Sprint 39 W1: the L's rows above are a phone's too; its compact
    # form, which drew them again under 720 px, is no longer drawn.
    assert compact(large, "dashboard-attention") == []

    # At S (the template's) the figure is the count of the categories the
    # route answers beyond the rule (Sprint 31 closing act, DS1; board
    # ux-design-2026-11-21-sprint31/02 ①; since Sprint 34 C2 its slot).
    # The categories and the cash row, as the rule counts them.
    beyond =
      Enum.count(
        answer["categories"] ++ List.wrap(answer["cash"]),
        &(&1["drift_weight"] &&
            Decimal.compare(Decimal.abs(Decimal.new(&1["drift_weight"])), Decimal.new("0.05")) !=
              :lt)
      )

    count = slot(doc, "dashboard-attention", "figure")
    assert Floki.attribute(count, "data-role") == ["off-target-count"]
    assert count |> Floki.find(".widget-figure__value") |> text() =~ ~r/^#{beyond} categor/
    assert compact(doc, "dashboard-attention") == []

    assert text(slot(doc, "dashboard-attention", "line")) =~ "beyond ±5 pp"
  end

  # User story:
  # As the operator reading „Tops und Flops“ on a phone,
  # I want its rows to be the movers read's rows,
  # so that each half shows the agent's ranking.
  #
  # Acceptance criteria:
  # - Since Sprint 39 W1 a phone draws the L's one form (until then a
  #   compact form of its own): under each half of each ranking the rows
  #   are GET /api/v1/movers's first rows for the same window, in order,
  #   each with its return or contribution: the dashboard's default
  #   period, 1J, which the widget reads as its window 1y (ADR-0062 §5;
  #   Sprint 31 D5). No compact form is drawn.
  test "„Tops und Flops“ draws GET /api/v1/movers at every width", %{conn: conn} do
    seed()
    doc = loaded(conn)
    answer = api("/api/v1/movers?window=1y")
    wide = wide(doc, "dashboard-movers")
    assert compact(doc, "dashboard-movers") == []

    drawn =
      for half <- ~w(highest lowest),
          {role, key, figure} <- [
            {"movers-return", "price_return", &percent(&1["return"])},
            {"movers-contribution", "contribution",
             &Format.signed_decimal(Decimal.new(&1["contribution"]), 2)}
          ] do
        rows =
          wide
          |> Floki.find("[data-role='#{role}'] [data-half='#{half}'] [data-role='movers-row']")
          |> Enum.map(
            &{hd(Floki.attribute(&1, "href")), text(Floki.find(&1, ".widget-row__figure"))}
          )

        expected =
          answer[key][half]
          |> Enum.take(length(rows))
          |> Enum.map(&{"/securities/#{&1["security"]["id"]}", figure.(&1)})

        # A half the read answers draws its first rows, one it leaves
        # empty draws none.
        assert rows == [] == (answer[key][half] == []), role <> " " <> half

        assert Enum.map(rows, &elem(&1, 0)) == Enum.map(expected, &elem(&1, 0)),
               role <> " " <> half

        for {{_href, drawn}, {_href2, figure}} <- Enum.zip(rows, expected) do
          assert drawn =~ figure, role <> " " <> half
        end

        length(rows)
      end

    assert Enum.sum(drawn) > 0
  end

  # User story:
  # As the operator reading „Verkaufsrückblick“,
  # I want its trades to be the realized-gains read's newest trades,
  # so that the widget and the agent show the same results.
  #
  # Acceptance criteria:
  # - The rows are the first trades of GET /api/v1/realized_gains, newest
  #   close first, each with its realized_base, in the one form every width
  #   draws (Sprint 39 W1; until then a compact form repeated them under
  #   720 px), each in the report's currency.
  test "„Verkaufsrückblick“ draws GET /api/v1/realized_gains", %{conn: conn} do
    seed()
    doc = loaded(conn)
    report = api("/api/v1/realized_gains")
    assert [_ | _] = report["trades"]

    expected =
      report["trades"]
      |> Enum.take(5)
      |> Enum.map(fn trade ->
        {"/securities/#{trade["security_id"]}?tab=trades",
         Format.signed_decimal(Decimal.new(trade["realized_base"]), 2)}
      end)

    wide =
      doc
      |> wide("dashboard-trades")
      |> Floki.find("[data-role='closed-trade']")
      |> Enum.map(
        &{hd(Floki.attribute(&1, "href")), &1 |> Floki.find(".num > span:first-child") |> text()}
      )

    assert wide == expected
    assert compact(doc, "dashboard-trades") == []

    assert text(
             Floki.find(wide(doc, "dashboard-trades"), "[data-role='closed-trade'] .value-suffix")
           ) =~
             report["base_currency"]
  end
end
