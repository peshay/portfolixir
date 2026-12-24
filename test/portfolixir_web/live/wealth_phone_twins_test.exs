defmodule PortfolixirWeb.WealthPhoneTwinsTest do
  # Sprint 19 PR γ U4, board `mockups/ux-design-2026-10-04/06-phone-wealth`
  # (design Part 6) on Wealth: the identifier that tells two securities of one
  # name apart in the contribution table (#1057, pick J6.2 A), and the KPI
  # label that keeps its "·" with the word before it (#1086). The positions'
  # phone rows and twins are wealth_positions_live_test.exs. Every name and
  # identifier is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 1, buy!: 3, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance.Contribution
  alias PortfolixirWeb.Api.V1.JSON

  # ISINs are unique instance-wide and async modules write at the same time
  # (#1018): these are this module's own.
  @juniper_a "XSU4TWIN0011"
  @juniper_b "XSU4TWIN0029"
  @quarry_a "XSU4TWIN0037"
  @quarry_b "XSU4TWIN0045"
  @nordwind "XSU4TWIN0052"

  setup do
    Classifications.ensure_builtins()
    :ok
  end

  defp today, do: Clock.today()
  defp days_ago(days), do: Date.add(today(), -days)

  defp security!(name, attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{name: name, currency_code: "EUR", asset_class: "equity"}, attrs)
      )

    security
  end

  # Two depots of one portfolio, the board's twins in the first:
  #
  #   Demo Depot  Juniper Rail AG          ×2, two ISINs        → ISIN
  #   Demo Depot  Pinecrest Utilities SA   ×2, no ISIN, two WKNs → WKN
  #   Demo Depot  Orchid Bay …             ×2, no identifier     → Nr.
  #   Demo Depot  Quarry Lane Materials AG  (A)
  #   Depot 2     Quarry Lane Materials AG  (B) — same name, other depot,
  #                                              other security → ISIN
  #   both        Nordwind Industrie AG     one security in two depots
  #
  # Every booking sits inside the default 1Y window, with a quote at both
  # ends, so the contribution table lists every security.
  defp twin_world do
    world = base_world(name: "Twin World", cash_name: "Demo Cash", depot_name: "Demo Depot")

    second =
      Map.put(
        add_depot(world.portfolio, cash_name: "Cash 2", depot_name: "Depot 2"),
        :portfolio,
        world.portfolio
      )

    d0 = days_ago(40)

    deposit!(world, "100000", d0)
    deposit!(second, "100000", d0)

    juniper_a = security!("Juniper Rail AG", %{isin: @juniper_a, ticker_symbol: "JRA"})
    juniper_b = security!("Juniper Rail AG", %{isin: @juniper_b, ticker_symbol: "JRB"})
    pinecrest_a = security!("Pinecrest Utilities SA", %{wkn: "U4PCA1"})
    pinecrest_b = security!("Pinecrest Utilities SA", %{wkn: "U4PCB2"})
    orchid_a = security!("Orchid Bay Pharmaceuticals plc")
    orchid_b = security!("Orchid Bay Pharmaceuticals plc")
    quarry_a = security!("Quarry Lane Materials AG", %{isin: @quarry_a})
    quarry_b = security!("Quarry Lane Materials AG", %{isin: @quarry_b})
    nordwind = security!("Nordwind Industrie AG", %{isin: @nordwind})

    for {security, quantity} <- [
          {juniper_a, "18"},
          {juniper_b, "9"},
          {pinecrest_a, "8"},
          {pinecrest_b, "3"},
          {orchid_a, "12"},
          {orchid_b, "1"},
          {quarry_a, "2.5"},
          {nordwind, "25"}
        ],
        do: buy!(world, security, quantity: quantity, price: "10", date: d0)

    buy!(second, quarry_b, quantity: "4", price: "10", date: d0)
    buy!(second, nordwind, quantity: "10", price: "10", date: d0)

    for security <- [
          juniper_a,
          juniper_b,
          pinecrest_a,
          pinecrest_b,
          orchid_a,
          orchid_b,
          quarry_a,
          quarry_b,
          nordwind
        ],
        do: put_quotes!(security, [{d0, "10"}, {today(), "11"}])

    %{
      portfolio: world.portfolio,
      juniper_a: juniper_a,
      juniper_b: juniper_b,
      pinecrest_a: pinecrest_a,
      pinecrest_b: pinecrest_b,
      orchid_a: orchid_a,
      orchid_b: orchid_b,
      quarry_a: quarry_a,
      quarry_b: quarry_b,
      nordwind: nordwind
    }
  end

  # Every load the page starts, and every load a landing one starts in turn.
  # Each round waits explicitly (#1273): the suite-wide default is
  # assert_receive_timeout (2 s, test_helper.exs), and this page's loads
  # take close to that alone, so under a parallel run a round overran it
  # with no defect behind it. A timeout, not a delay: a round returns as
  # soon as its loads finish.
  @settle_timeout 10_000
  defp settle(view),
    do: Enum.each(1..4, fn _round -> render_async(view, @settle_timeout) end)

  defp texts(view, selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.map(&squish(Floki.text(&1, sep: " ")))
  end

  defp squish(text), do: text |> String.split() |> Enum.join(" ")

  # User story (#1057; board 06, pick J6.2 A; #1154):
  # As the operator reading which position made my period's result,
  # I want two positions of one name told apart in the contribution table,
  # so that two identical rows never hide which security earned what.
  #
  # Acceptance criteria:
  # - The collision key is the name, over the whole payload: one row per
  #   security, so one name in two depots collides here.
  # - The identifier is the ISIN where every twin has a distinct one, else
  #   the WKN on the same terms, else "no. <id>", as on the Positions table:
  #   since #1154 the engine's contribution row carries the WKN (design Part
  #   6, found while drawing 2), and the API payload is unchanged.
  # - Both the table and the phone rows carry it; a unique name is bare.
  test "twins in the contribution table carry their identifier at both widths",
       %{conn: conn} do
    w = twin_world()

    # The engine's rows carry the WKN; the API's contribution payload does
    # not (#1154: no API change).
    {:ok, result} = Contribution.for_portfolio(w.portfolio.id, period: "1y")
    assert Enum.find(result.positions, &(&1.security_id == w.pinecrest_a.id)).wkn == "U4PCA1"
    assert Enum.find(result.positions, &(&1.security_id == w.orchid_a.id)).wkn == nil

    for position <- JSON.contribution(result).positions,
        do: refute(Map.has_key?(position, :wkn))

    {:ok, view, _html} = live(conn, "/portfolio")
    settle(view)

    for {surface, row} <- [
          {"#contribution-table", "tr[data-role='contribution-row']"},
          {"#contribution-phone-rows", "li[data-role='contribution-row']"}
        ] do
      at = fn security -> "#{surface} #{row}[data-security-id='#{security.id}'] .twin-id" end

      assert texts(view, at.(w.juniper_a)) == ["ISIN #{@juniper_a}"]
      assert texts(view, at.(w.juniper_b)) == ["ISIN #{@juniper_b}"]
      assert texts(view, at.(w.quarry_a)) == ["ISIN #{@quarry_a}"]
      assert texts(view, at.(w.quarry_b)) == ["ISIN #{@quarry_b}"]

      # No ISIN, two WKNs: the WKN, as on the Positions table (#1154).
      assert texts(view, at.(w.pinecrest_a)) == ["WKN U4PCA1"]
      assert texts(view, at.(w.pinecrest_b)) == ["WKN U4PCB2"]
      # Neither: the chain falls through to the number.
      assert texts(view, at.(w.orchid_b)) == ["no. #{w.orchid_b.id}"]

      assert texts(view, at.(w.nordwind)) == []
    end
  end

  # User story (#1057; design Part 6: "checked over the whole payload"):
  # As the operator reading a contribution table that shows its ten largest,
  # I want a twin whose sibling is among the hidden rows to keep its
  # identifier,
  # so that the row does not read as the only security of that name.
  #
  # Acceptance criteria:
  # - With eleven positions the table shows its ten largest; a twin among
  #   them whose sibling is the hidden eleventh still carries its
  #   identifier, because the collision is decided before the cut.
  test "a shown twin keeps its identifier when its sibling is hidden", %{conn: conn} do
    world = base_world(name: "Eleven World", cash_name: "Giro", depot_name: "Depot")
    d0 = days_ago(30)
    deposit!(world, "5000", d0)

    for k <- 1..9 do
      security = security!("Filler #{k}")
      buy!(world, security, quantity: "1", price: "100", date: d0)
      put_quotes!(security, [{d0, "100"}, {today(), Integer.to_string(120 + k)}])
    end

    shown = security!("Juniper Rail AG")
    hidden = security!("Juniper Rail AG")

    buy!(world, shown, quantity: "1", price: "100", date: d0)
    put_quotes!(shown, [{d0, "100"}, {today(), "150"}])
    buy!(world, hidden, quantity: "1", price: "100", date: d0)
    put_quotes!(hidden, [{d0, "100"}, {today(), "101"}])

    {:ok, view, _html} = live(conn, "/portfolio")
    settle(view)

    refute has_element?(view, "#contribution-table tr[data-security-id='#{hidden.id}']")

    assert texts(
             view,
             "#contribution-table tr[data-security-id='#{shown.id}'] .twin-id"
           ) == ["no. #{shown.id}"]
  end

  # User story (#1086; board 06, "Nachher · Kennzahlen"):
  # As the operator reading the KPI band on a 390 px phone,
  # I want the "·" of "Opening value · net flows (1Y)" to end a line rather
  # than open one,
  # so that the separator never stands alone at the start of the label's
  # second line.
  #
  # Acceptance criteria:
  # - A no-break space binds "·" to the word before it; the space after it
  #   stays breakable.
  test "the opening-value label binds its separator to the word before it", %{conn: conn} do
    world = base_world(name: "Label World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", days_ago(10))

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    [label] =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("#kpi-invested .stat__head > span")
      |> Enum.map(&Floki.text/1)

    assert label =~ "Opening value\u{00A0}· net flows"
  end

  # User story (#1086, rule ④; the review of PR γ U4):
  # As the operator reading Wealth's KPI band on a phone,
  # I want the compact cards' smaller value to be a rule of this band,
  # so that Risk's metric cards, which share the card class, keep their
  # value apart from the 16 px "not computable" sentence.
  #
  # Acceptance criteria:
  # - Wealth's KPI band is `section#portfolio-kpis.kpi-band`, and its four
  #   compact cards sit inside it: the 560 px rule is scoped to that id
  #   (its size is measured in `test/browser/page_layout_test.exs`).
  test "the KPI band carries the id its phone rule is scoped to", %{conn: conn} do
    world = base_world(name: "Band World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", days_ago(10))

    {:ok, view, _html} = live(conn, "/portfolio")
    render_async(view)

    for card <- ~w(kpi-securities kpi-cash kpi-invested kpi-multiple) do
      assert has_element?(view, "section#portfolio-kpis.kpi-band article##{card}.stat--compact")
    end
  end
end
