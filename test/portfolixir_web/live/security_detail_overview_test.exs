defmodule PortfolixirWeb.SecurityDetailOverviewTest do
  # Review C7 / A8 of 2026-09-12, variant A (owner's pick 2026-09-14): the
  # detail pane's first tab is a reading surface, not the master-data form.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  import PortfolixirWeb.PageHelpers,
    only: [classes: 2, document: 1, node!: 2, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Knowledge

  @panel "#detail-tab-panel-overview"
  @basis "#{@panel} [data-role='overview-basis']"
  @note "#{@panel} [data-role='overview-note']"
  @thesis "#{@panel} [data-role='overview-thesis']"

  defp day(offset), do: Date.add(Portfolixir.Clock.today(), offset)

  # Ten units bought at 100, priced at 110 today.
  defp held_security! do
    world = base_world()

    security =
      create_security!(
        name: "Helios Solar Systems SE",
        ticker: "HLSO",
        isin: "DE000HLSO0001",
        asset_class: "equity"
      )

    buy!(world, security, quantity: "10", price: "100", date: day(-30))
    put_quotes!(security, [{day(-30), "100.00"}, {day(-1), "108.00"}, {day(0), "110.00"}])
    security
  end

  defp open_overview(conn, security), do: open(conn, "/securities/#{security.id}")

  defp tile(view, name), do: text(view, "#{@panel} [data-role='overview-#{name}'] dd")

  # User story:
  # As a local portfolio maintainer opening a security,
  # I want its first tab to answer "what is this, how does it stand, what do I
  # think about it" instead of presenting an edit form,
  # so that reading a position does not start with eight input fields.
  #
  # Acceptance criteria:
  # - The overview renders no input, select or textarea until an edit
  #   affordance is used (the spine's progressive-disclosure rule).
  # - It carries the six figures — latest price, day change, 1Y, holding,
  #   value, unrealised, the last with what it is measured against — the
  #   price chart, the thesis state and the note.
  # - The two feeds are named in words, never by the stored constant (#785).
  test "a held security's Overview reads its figures, chart, thesis, note and feeds",
       %{conn: conn} do
    {:ok, security} =
      Catalog.update_security(Actor.owner_ui(), held_security!(), %{
        feed: "PORTFOLIO_PERFORMANCE",
        latest_feed: "COINGECKO"
      })

    view = open_overview(conn, security)
    panel = document(element(view, @panel))

    assert Floki.find(panel, "input, select, textarea") == []

    figures =
      for metric <- Floki.find(panel, ".overview-metric"),
          do: {text(metric, "dt"), text(metric, "dd")}

    assert figures == [
             {"Latest price", "110.00 EUR (#{day(0)})"},
             {"Day change", "+1.9%"},
             {"1Y", "— price only"},
             {"Holding", "10.0000 units Main Depot"},
             {"Value", "1,100.00 EUR"},
             {"Unrealised", "+100.00 +10.0% · against average cost"}
           ]

    assert has_element?(view, "#{@panel} .overview-chart svg")
    assert text(view, @thesis) =~ "No thesis recorded yet."
    assert text(view, @note) =~ "No personal note yet."

    assert text(view, @basis) ==
             "Quotes: Portfolio Performance · Last quote from CoinGecko · Asset class Equity"

    refute text(view) =~ ~r/PORTFOLIO_PERFORMANCE|COINGECKO/
  end

  # The money identity the figures rest on: value is the sum of the priced
  # rows and unrealised is that value less the cost the ledger recorded. A
  # row the app cannot price is left out of the total and named beside it
  # (S40 S3; security_total_from_ledger_test.exs); with no priced row the
  # total is a dash, never 0.00.
  #
  # Acceptance criteria:
  # - A position no rule can price (#1316, ADR-0010: delivered in, with no
  #   quote and no own trade) keeps its quantity.
  # - A position in two depots sums them and says how many hold it.
  # - A security nobody holds has dashes, not zeros.
  test "the position's tiles read what is held and what of it is priced", %{conn: conn} do
    unpriced = create_security!(name: "Placeholder Anleihe 2031")
    deliver_untraded!(base_world(), unpriced, "5")

    split = create_security!(name: "Two Depot AG")
    world = base_world(name: "Two Depots")
    depot = add_depot(world.portfolio, cash_name: "Second Cash", depot_name: "Second Depot")
    second = Map.merge(world, depot)
    buy!(world, split, quantity: "4", price: "100", date: day(-30))
    buy!(second, split, quantity: "6", price: "100", date: day(-30))
    put_quote!(split, day(0), "110")

    for {security, holding, value, unrealised} <- [
          {unpriced, "5.0000 units Main Depot", "—", "— against average cost"},
          {split, "10.0000 units 2 depots", "1,100.00 EUR",
           "+100.00 +10.0% · against average cost"},
          {create_security!(name: "Unheld AG"), "—", "—", "— against average cost"}
        ] do
      view = open_overview(conn, security)

      assert {tile(view, "holding"), tile(view, "value"), tile(view, "unrealised")} ==
               {holding, value, unrealised},
             security.name
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a security's identifiers, exchange, currency and class where I
  # read it, and a retired one marked,
  # so that I can confirm what it is without opening the edit dialog.
  test "the head and the basis line say what the security is, and that it is retired",
       %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Arbolia Inc.",
        ticker_symbol: "ARBL",
        isin: "USEXMPL10014",
        wkn: "ARBOL1",
        currency_code: "USD",
        exchange_code: "XNAS",
        asset_class: "equity"
      })

    view = open_overview(conn, security)
    assert text(view, ".detail-pane-sub") == "USEXMPL10014 · ARBL · USD"
    assert text(view, @basis) == "Asset class Equity · WKN ARBOL1 · Exchange XNAS"

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{is_retired: true})

    assert text(open_overview(conn, security), @basis) ==
             "Asset class Equity · WKN ARBOL1 · Exchange XNAS Retired"
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the personal note readable on the overview and editable on request,
  # so that the note is visible without a form standing open under it.
  #
  # Acceptance criteria:
  # - With no note the card says so and offers to add one; no field renders.
  # - The edit affordance reveals the form; saving stores the note, closes the
  #   form again and shows the text.
  # - The editor belongs to the security it was opened on: selecting another
  #   one does not hand the operator a form they never opened, pre-filled
  #   with the other security's note.
  test "the note's form opens on request, saves the note and closes", %{conn: conn} do
    security = create_security!(name: "Noted AG")
    view = open_overview(conn, security)

    refute has_element?(view, "#overview-notes-form")
    view |> element("#overview-note-edit", "Add") |> render_click()

    view
    |> form("#overview-notes-form", %{"security" => %{"note" => "Core position, hold."}})
    |> render_submit()

    assert Catalog.get_security(security.id).note == "Core position, hold."
    refute has_element?(view, "#overview-notes-form")
    assert text(view, @note) == "Note Edit Core position, hold."
  end

  test "an open note editor does not follow a change of security", %{conn: conn} do
    first = create_security!(name: "First AG")
    second = create_security!(name: "Second AG", ticker: "SEC2")
    view = open_overview(conn, first)

    view |> element("#overview-note-edit") |> render_click()
    assert has_element?(view, "#overview-notes-form")

    render_patch(view, "/securities/#{second.id}")
    refute has_element?(view, "#overview-notes-form")
    assert has_element?(view, "#overview-note-edit")
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the thesis state from the research log on the overview,
  # so that the position and what I believe about it are read together
  # (ADR-0044 §7).
  #
  # Acceptance criteria:
  # - The card shows the thesis's status and text, and links to the
  #   Research tab.
  test "the thesis card shows the recorded thesis and leads to the research log",
       %{conn: conn} do
    security = create_security!(name: "Believed AG")

    {:ok, _note} =
      Knowledge.append_note(Actor.owner_ui(), %{
        security_id: security.id,
        author: "agent",
        kind: "thesis",
        body: "Margin holds through the cycle.",
        source_quality: "primary",
        conviction: "high",
        as_of: ~D[2026-06-01]
      })

    view = open_overview(conn, security)
    assert text(view, @thesis) =~ "Thesis Intact Margin holds through the cycle. As of 2026-06-01"

    view |> element("#{@thesis} button", "Research log") |> render_click()
    assert has_element?(view, "#detail-tab-panel-research")
  end

  # A security whose day change is a fraction of a basis point: 1,000.00
  # yesterday, 1,000.04 today (+0.004 %), and 800.00 a year and more ago,
  # when ten units were bought (+25.005 % over the year and on cost).
  defp flat_day_security! do
    world = base_world()
    security = create_security!(name: "Larkspur Rail AG", ticker: "LKRL", asset_class: "equity")
    buy!(world, security, quantity: "10", price: "800", date: day(-400))
    put_quotes!(security, [{day(-400), "800.00"}, {day(-1), "1000.00"}, {day(0), "1000.04"}])
    security
  end

  # User story (#1201, Sprint 21 γ2; board 02, ⑦):
  # As the operator reading a security's Overview tab in German,
  # I want its labels in German and its percentages in the app's one percent
  # form, coloured by the figure as shown,
  # so that a day change of +0,0041 % does not print "0,00 %" in the gain
  # colour and the tab reads as the Holdings and Trades tabs do.
  #
  # Acceptance criteria:
  # - The day change and "1J" print one decimal with the sign glued on and
  #   no space; a percent that rounds to 0,0 is unsigned and in body ink
  #   (`is-flat`), never in the gain colour.
  # - The unrealised result keeps its amount at two places, coloured by the
  #   amount as shown; its percent is a coloured span in the muted line.
  test "the Overview reads in German, each percent in one form and its shown colour",
       %{conn: conn} do
    view = conn |> german() |> open_overview(flat_day_security!())

    figures =
      for metric <- view |> document() |> Floki.find("#{@panel} .overview-metric"),
          do: {text(metric, "dt"), text(metric, "dd")}

    assert figures == [
             {"Letzter Kurs", "1.000,04 EUR (#{Calendar.strftime(day(0), "%d.%m.%Y")})"},
             {"Tagesänderung", "0,0%"},
             {"1J", "+25,0% nur Kurs"},
             {"Bestand", "10,0000 Stück Main Depot"},
             {"Wert", "10.000,40 EUR"},
             {"Unrealisiert", "+2.000,40 +25,0% · gegen den Durchschnittseinstand"}
           ]

    assert classes(view, "[data-role='overview-day-change'] dd") == ["is-flat"]
    assert classes(view, "[data-role='overview-1y'] dd") == ["is-positive"]
    assert classes(view, "[data-role='overview-unrealised'] dd") == ["is-positive"]

    percent = node!(view, "[data-role='overview-unrealised'] .overview-metric__sub span")
    assert {text(percent), Floki.attribute(percent, "class")} == {"+25,0%", ["decimal-positive"]}
  end

  # User story (#1149, Sprint 21 γ4; board 04 ③): As the operator reading a
  # security's Overview tab, I want an unrealised result of -0.004 EUR to
  # read "0.00" in body ink, so that a figure that reads zero is not
  # coloured as a loss.
  test "an unrealised result that reads zero is in body ink", %{conn: conn} do
    security = create_security!(name: "Level Freight SE", ticker: "LVLF")
    buy!(base_world(), security, quantity: "1", price: "100.008", date: day(-10))
    put_quote!(security, day(0), "100.004")

    view = open_overview(conn, security)

    assert tile(view, "unrealised") == "0.00 0.0% · against average cost"
    assert classes(view, "[data-role='overview-unrealised'] dd") == ["is-flat"]
  end

  # User story (#1525, R-021; the rule: quotes_metrics_test.exs):
  # As the operator reading a security whose quotes ended long ago,
  # I want the dash every missing figure prints for its trailing return,
  # so that it never reads as 0 %.
  #
  # Acceptance criteria:
  # - The Overview's 1Y tile and the list's 1M and 1Y cells print the dash
  #   where the newest close does not lie after the window's start; a fresh
  #   row keeps its figures.
  test "a trailing return without a close in its window is a dash", %{conn: conn} do
    worlds = [
      {"Fresh Alpha AG", [{-400, "30.00"}, {-45, "90.00"}, {-1, "100.00"}],
       ["+11.1%", "+233.3%"]},
      {"Stale Month AG", [{-60, "90.00"}, {-40, "100.00"}], ["—", "—"]},
      {"Stale Year AG", [{-500, "80.00"}, {-400, "100.00"}], ["—", "—"]}
    ]

    rows =
      for {name, closes, cells} <- worlds do
        security = create_security!(name: name)
        put_quotes!(security, for({offset, close} <- closes, do: {day(offset), close}))
        {security, cells}
      end

    list = open(conn, "/securities")
    render_hook(list, "set_columns", %{"columns" => ["name", "performance_1m", "performance_1y"]})

    for {security, cells} <- rows do
      [_select, _name, one_month, one_year | _actions] =
        texts(list, "#security-row-#{security.id} > td")

      assert [one_month, one_year] == cells, "#{security.name}: #{one_month} #{one_year}"
    end

    {stale_year, _cells} = List.last(rows)
    assert tile(open_overview(conn, stale_year), "1y") == "— price only"
  end

  # User story (#1201, Sprint 21 γ2; board 02, ⑦ and found while drawing 4):
  # As the operator scanning the securities list, I want its Tagesänderung %,
  # Performance 1M and Performance 1J columns and the phone row's day change
  # in the same percent form and colour rule as the Overview tab, so that no
  # list cell keeps the retired "+0,42 %" form.
  #
  # Acceptance criteria:
  # - The three percent columns print one decimal with the sign glued on;
  #   a percent that rounds to 0,0 is unsigned and `is-flat`.
  # - The phone row's day change takes the same form and colour.
  test "the list's percent columns and the phone row's day change take the same form",
       %{conn: conn} do
    security = flat_day_security!()

    view = conn |> german() |> open("/securities")

    view
    |> element("#securities-table")
    |> render_hook("set_columns", %{
      "columns" => ["name", "day_change_pct", "performance_1m", "performance_1y"]
    })

    row = view |> element("#security-row-#{security.id}") |> render() |> Floki.parse_fragment!()

    cells =
      row
      |> Floki.find("td.num span")
      |> Enum.map(&{String.trim(Floki.text(&1)), &1 |> Floki.attribute("class") |> List.first()})

    assert {"0,0%", "is-flat"} in cells
    assert {"+25,0%", "decimal-positive"} in cells
    refute Floki.raw_html(row) =~ " %"

    change = node!(view, "[data-role='phone-row'] .phone-row__figure2 span")
    assert {text(change), Floki.attribute(change, "class")} == {"0,0%", ["is-flat"]}
  end
end
