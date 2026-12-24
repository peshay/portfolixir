defmodule PortfolixirWeb.DashboardCycleWidgetTest do
  # „Bitcoin-Zyklus“ draws its own picture, L and XL (Sprint 38 K5;
  # ADR-0062's amendment of 2026-12-08, points 1 and 2; boards 02 ③ and 03
  # of `design-language/mockups/ux-design-2026-12-08-sprint38/`; ADR-0060
  # §5, §8, §11). The coin is the synthetic one of
  # `Portfolixir.CycleFixtures`, its dates moved so that its last close
  # lies 30 days before today: its next low's band then runs past today
  # and its next top's lies after it. Every figure the tile shows is
  # compared with the API's answer for the same security: the cycles read
  # (`GET /api/v1/securities/:id/cycles`) and its closes (the quotes
  # route's `adjusted_close`). The widget is drawn from its reads as the
  # page draws it (`render_component/2`); what the browser makes of the
  # picture is measured by test/browser/chart_language_test.exs. Every
  # name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.CycleFixtures, only: [recent_shift: 1, synthetic_cycle_coin!: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1, deposit!: 3]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.SecurityCycles
  alias Portfolixir.Clock
  alias Portfolixir.Repo
  alias PortfolixirWeb.Components.CycleChart
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Cycle
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  import Ecto.Query

  setup do
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/u, " ") |> String.trim()

  defp de(fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fun)

  defp item(size) do
    [item] =
      Widget.items(
        [%{"kind" => "bitcoin_cycle", "size" => size, "col" => 1, "row" => 1}],
        nil,
        []
      )

    item
  end

  defp href(nil), do: nil
  defp href(payload), do: "/securities/#{payload.security_id}?tab=chart&cycles=1"

  # The widget as the page draws it, over every security with the view.
  defp draw(size) do
    views = SecurityCycles.views()

    de(fn ->
      render_component(&Cycle.widget/1,
        item: item(size),
        views: views,
        closes: Cycle.closes(views),
        href: &href/1
      )
    end)
    |> Floki.parse_document!()
  end

  defp recent_coin!(opts),
    do: synthetic_cycle_coin!(Keyword.put(opts, :shift_days, recent_shift(Clock.today())))

  defp date(iso), do: de(fn -> Format.date(Date.from_iso8601!(iso)) end)
  defp places(value), do: de(fn -> Format.decimal(Decimal.new(value), 2) end)

  # User story (board 03 „Bitcoin-Zyklus“ L and XL; ADR-0060 §8):
  # As the operator who keeps „Bitcoin-Zyklus“ on a dashboard,
  # I want the day in the cycle as its figure, the two analog bands each
  # with both ends of its price range, its window and its n, and under
  # them the cycle's own picture — the closes since the halving on a log
  # axis, the halvings as rules, the bands as windows by price ranges —
  # filling the tile at L and XL,
  # so that the large tile shows where the cycle stands, and never a
  # single date or price.
  #
  # Acceptance criteria:
  # - The figure is „Tag N“, N the days from the last confirmed halving
  #   (the API's open window's start) to today; the line names the
  #   security and that halving, at XL also the last close and its date,
  #   which are the quotes route's last `adjusted_close` and its date.
  # - At L in the companions, at XL in the body at the picture's left:
  #   each band's state, both ends of its price range, its window and the
  #   n of each part it is the hull of, as the API answers them; a part
  #   („Tief → Tief n = 3“) breaks only between parts, never inside.
  # - The picture is K1's plot on a log axis: the closes since the
  #   halving as its course, ending on the last close; both bands as
  #   boxes, the next low's running; the halving, the next halving
  #   (estimated, dashed) and today as marks. At XL each band's name
  #   waits for its free room on the plot; at L none.
  # - The page's cycle chart is no longer embedded at XL.
  test "L and XL: the day, both bands with both ends, window and n, and the picture" do
    coin = recent_coin!(name: "Synthetic Cycle Coin")
    api = api("/api/v1/securities/#{coin.id}/cycles")
    open = api["cycles"] |> Enum.filter(&(&1["kind"] == "open")) |> hd()
    halving = Date.from_iso8601!(open["start"])
    quotes = api("/api/v1/securities/#{coin.id}/quotes?from=#{open["start"]}&to=#{Clock.today()}")
    last = List.last(quotes)

    for size <- ~w(L XL) do
      doc = draw(size)
      tile = Floki.find(doc, "section[data-widget-kind='bitcoin_cycle']")

      assert text(Floki.find(tile, "[data-slot='figure']")) ==
               "Tag #{Date.diff(Clock.today(), halving)}"

      line = text(Floki.find(tile, "[data-slot='line']"))
      assert line =~ "Synthetic Cycle Coin"
      assert line =~ "seit dem Halving vom #{date(open["start"])}"

      if size == "XL" do
        assert line =~
                 "Schlusskurs #{de(fn -> Format.money(Decimal.new(last["adjusted_close"])) end)} USD am #{date(last["date"])}"
      else
        refute line =~ "Schlusskurs"
      end

      bands =
        if size == "L",
          do: Floki.find(tile, "[data-slot='companions'] [data-role='cycle-band']"),
          else: Floki.find(tile, "[data-slot='body'] [data-role='cycle-band']")

      assert length(bands) == 2

      for event <- ~w(next_low next_top) do
        answer = api["projection"][event]
        band = answer["band"]
        [cell] = Enum.filter(bands, &(Floki.attribute(&1, "data-event") == [event]))

        assert text(Floki.find(cell, "[data-role='cycle-band-price']")) ==
                 "#{places(band["price"]["from"])} – #{places(band["price"]["to"])} USD"

        assert text(Floki.find(cell, "[data-role='cycle-band-window']")) ==
                 "#{date(band["window"]["from"])} – #{date(band["window"]["to"])}"

        parts = text(Floki.find(cell, "[data-role='cycle-band-parts']"))

        for part <- answer["parts"], part["reason"] == nil do
          assert parts =~ "n = #{part["n_time"]}"
        end

        # A part breaks only between parts, never inside („n = 3“ whole).
        raw = cell |> Floki.find("[data-role='cycle-band-parts']") |> Floki.text()

        for part <- raw |> String.trim() |> String.split(" · ") do
          refute part =~ " ", "a part that can break inside: #{inspect(part)}"
        end
      end

      assert text(Floki.find(tile, "[data-event='next_low'] dt")) == "Nächstes Tief · läuft"
      assert text(Floki.find(tile, "[data-event='next_top'] dt")) == "Nächstes Top · offen"

      assert [plot] =
               Floki.find(
                 tile,
                 "[data-slot='body'] figure.chart-plot.is-log[data-role='cycle-plot']"
               )

      assert Floki.attribute(plot, "data-points") == ["#{length(quotes)}"]

      [drawn] = Floki.attribute(plot, "[data-role='plot-last']", "data-value")
      assert Decimal.equal?(Decimal.new(drawn), Decimal.new(last["adjusted_close"]))

      assert Floki.attribute(plot, "[data-role='plot-box']", "data-key") == ~w(next_low next_top)

      assert Floki.attribute(plot, "[data-role='plot-box'].is-running", "data-key") == [
               "next_low"
             ]

      assert Floki.attribute(plot, "[data-role='plot-mark']", "data-key") ==
               ~w(halving next-halving today)

      assert Floki.attribute(plot, "[data-role='plot-mark'].is-estimated", "data-key") == [
               "next-halving"
             ]

      labels = Floki.find(plot, "[data-role='plot-box-label']")

      if size == "XL" do
        assert Enum.map(labels, &text/1) == [
                 "Tief-Band " <>
                   de(fn ->
                     CycleChart.price_range(
                       %{
                         from:
                           Decimal.new(api["projection"]["next_low"]["band"]["price"]["from"]),
                         to: Decimal.new(api["projection"]["next_low"]["band"]["price"]["to"])
                       },
                       "USD"
                     )
                   end),
                 "Top-Band " <>
                   de(fn ->
                     CycleChart.price_range(
                       %{
                         from:
                           Decimal.new(api["projection"]["next_top"]["band"]["price"]["from"]),
                         to: Decimal.new(api["projection"]["next_top"]["band"]["price"]["to"])
                       },
                       "USD"
                     )
                   end)
               ]
      else
        assert labels == []
      end

      assert Floki.find(tile, "[data-role='cycle-widget-chart'], svg.price-chart") == []

      assert text(Floki.find(tile, "[data-role='cycle-legend']")) =~
               "Halving, gestrichelt: geschätzt"
    end
  end

  # User story (the plan's D-4: a state a board did not draw):
  # As the operator whose coin has no cycle view yet, or one band only,
  # I want the tile to say so in words,
  # so that a missing view or band is never drawn as one.
  #
  # Acceptance criteria:
  # - A security with no confirmed halving, and one with no close at all,
  #   have no view: the tile says „Noch kein Wertpapier mit
  #   Zyklus-Ansicht.“ and draws no figure and no plot.
  # - With one band only, the picture draws that band, and the other
  #   event's companion says why it has none, with its parts' n.
  test "no confirmed halving, no close, and one band only draw their empty states" do
    _none = synthetic_cycle_coin!(name: "No Halving Coin", halvings: 0)
    _bare = synthetic_cycle_coin!(name: "No Close Coin", closes_from: ~D[2100-01-01])

    for size <- ~w(L XL) do
      tile = draw(size)

      assert text(Floki.find(tile, "[data-role='cycles-empty']")) ==
               "Noch kein Wertpapier mit Zyklus-Ansicht."

      assert Floki.find(tile, "[data-slot='figure'], figure.chart-plot") == []
    end

    one = recent_coin!(name: "One Band Coin", halvings: 3)
    api = api("/api/v1/securities/#{one.id}/cycles")
    assert api["projection"]["next_low"]["band"] != nil
    assert api["projection"]["next_top"]["band"] == nil

    for size <- ~w(L XL) do
      tile = draw(size)
      assert Floki.attribute(tile, "[data-role='plot-box']", "data-key") == ["next_low"]
      top = Floki.find(tile, "[data-event='next_top']")
      assert text(Floki.find(top, "dt")) == "Nächstes Top"

      assert text(Floki.find(top, "[data-role='cycle-band-reason']")) ==
               "kein Teil hat genug Daten"

      parts = text(Floki.find(top, "[data-role='cycle-band-parts']"))

      for part <- api["projection"]["next_top"]["parts"] do
        assert parts =~ "n = #{part["n_time"]}"
      end

      assert Floki.find(top, "[data-role='cycle-band-price']") == []
    end
  end

  # User story (the plan's D-4: a state a board did not draw):
  # As the operator whose coin has no close since its last halving,
  # I want the day and the bands, and a quiet line where the picture
  # would be,
  # so that an empty plot never stands for a cycle.
  #
  # Acceptance criteria:
  # - The figure and both bands stay; the body says „Weniger als zwei
  #   Schlusskurse seit dem Halving: kein Bild.“ and draws no plot.
  test "no close since the halving draws the day and the bands, and no picture" do
    coin = recent_coin!(name: "Quiet Cycle Coin")
    api = api("/api/v1/securities/#{coin.id}/cycles")
    open = api["cycles"] |> Enum.filter(&(&1["kind"] == "open")) |> hd()
    since = Date.from_iso8601!(open["start"])
    Repo.delete_all(from(q in Quote, where: q.security_id == ^coin.id and q.date >= ^since))

    for size <- ~w(L XL) do
      tile = draw(size)

      assert text(Floki.find(tile, "[data-slot='figure']")) ==
               "Tag #{Date.diff(Clock.today(), since)}"

      assert length(Floki.find(tile, "[data-role='cycle-band']")) == 2

      assert text(Floki.find(tile, "[data-role='cycle-no-picture']")) ==
               "Weniger als zwei Schlusskurse seit dem Halving: kein Bild."

      assert Floki.find(tile, "figure.chart-plot") == []
      refute text(Floki.find(tile, "[data-slot='line']")) =~ "Schlusskurs"
    end
  end

  # User story (ADR-0060 §8; identity I6; the plan's D-6: no tile says
  # what to do):
  # As the operator reading the bands,
  # I want them as figures with both ends and their n, and no word that
  # tells me to act,
  # so that the tile prepares a decision and never makes one.
  #
  # Acceptance criteria:
  # - At L and XL, in German and in English, the tile's text holds no
  #   verdict word: no „kaufen“, „verkaufen“, „halten“, „Top erreicht“,
  #   „Einstieg“, „Ausstieg“, no „buy“, „sell“, „hold“, „signal“.
  # - In the privacy mode no price stands in the tile: the bands' ends,
  #   the last close and the axis' values are hidden; the windows and the
  #   n stay.
  test "no verdict word, and no price in the privacy mode" do
    _coin = recent_coin!(name: "Synthetic Cycle Coin")

    for size <- ~w(L XL), locale <- ~w(de en) do
      words =
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
          views = SecurityCycles.views()

          render_component(&Cycle.widget/1,
            item: item(size),
            views: views,
            closes: Cycle.closes(views),
            href: &href/1
          )
        end)
        |> Floki.parse_document!()
        |> text()
        |> String.downcase()

      for verdict <- [
            "kaufen",
            "verkaufen",
            "halten",
            "top erreicht",
            "einstieg",
            "ausstieg",
            "buy",
            "sell",
            "hold",
            "signal"
          ] do
        refute words =~ ~r/\b#{verdict}\b/u, "#{size} #{locale}: #{verdict}"
      end
    end

    PrivacyMode.put(true)

    for size <- ~w(L XL) do
      tile = draw(size)
      shown = text(tile)
      refute shown =~ "382,93"
      refute shown =~ "5.599,50"
      refute shown =~ "1.000,00"
      assert Floki.find(tile, "[data-role='cycle-band-price'] .pf-mask") != []
      assert Enum.all?(Floki.find(tile, ".chart-plot__value"), &(text(&1) == ""))
      assert text(Floki.find(tile, "[data-role='cycle-band-parts']")) =~ "n = "
    end
  end

  # User story (ADR-0060 §11):
  # As the operator landing on the dashboard,
  # I want each security with the cycle view named there, and its name to
  # open its chart with cycles on,
  # so that the next low's and the next top's windows are one look away, and
  # the chart one click.
  #
  # Acceptance criteria:
  # - Before the first transaction a card per security with the view, ordered
  #   by name; none for a bound security with fewer than two confirmed
  #   halvings, none for an unbound one. Its windows and price ranges are the
  #   API's (what the card says stands in components/cycle_chart_test.exs).
  # - On the grid the widget's title is its only heading, an h2; the
  #   security's name is its one link to it, and no card is drawn.
  test "the page's cards and its widget open the security's chart", %{conn: conn} do
    beta = recent_coin!(name: "Beta Cycle Coin")
    alpha = recent_coin!(name: "Alpha Cycle Coin")
    _one = synthetic_cycle_coin!(name: "One Halving Coin", halvings: 1)
    _plain = create_security!(name: "Plain Synthetic Fund")
    href = &"/securities/#{&1.id}?tab=chart&cycles=1"

    page = conn |> open("/") |> document()

    assert texts(page, "[data-role='cycle-card'] h2") ==
             ["Alpha Cycle Coin cycle", "Beta Cycle Coin cycle"]

    assert Floki.attribute(page, "[data-role='cycle-card'] a", "href") ==
             [href.(alpha), href.(beta)]

    projection = api("/api/v1/securities/#{alpha.id}/cycles")["projection"]
    card = "[data-role='cycle-card'][data-security-id='#{alpha.id}']"

    for event <- ~w(next_low next_top) do
      %{"window" => window, "price" => price} = projection[event]["band"]
      row = "#{card} [data-event='#{event}']"

      assert texts(page, row <> " [data-role='window']") == [
               "#{window["from"]} – #{window["to"]}"
             ]

      assert texts(page, row <> " [data-role='price']") ==
               ["#{amount(price["from"])} – #{amount(price["to"])} USD"]
    end

    deposit!(base_world(), "1000", Date.add(Clock.today(), -30))
    page = conn |> german() |> open("/") |> document()

    assert texts(page, "#dashboard-cycles h2") == ["Bitcoin-Zyklus"]
    assert Floki.find(page, "#dashboard-cycles h3, [data-role='cycle-card']") == []
    [link] = Floki.find(page, "#dashboard-cycles a[href^='/securities']")
    assert {text([link]), Floki.attribute(link, "href")} == {"Alpha Cycle Coin", [href.(alpha)]}
  end

  defp amount(value), do: value |> Decimal.new() |> Format.decimal(2)
end
