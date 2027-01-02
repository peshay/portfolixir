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

  import Portfolixir.CycleFixtures,
    only: [recent_shift: 1, recent_shift: 2, synthetic_cycle_coin!: 1]

  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1, deposit!: 3]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, in_german: 1, open: 2, text: 1, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.SecurityCycles
  alias Portfolixir.Clock
  alias Portfolixir.Repo
  alias PortfolixirWeb.Components.SecurityChart
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Cycle
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  import Ecto.Query

  setup do
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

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
  defp draw(size), do: draw(size, SecurityCycles.views())

  defp draw(size, views, locale \\ "de") do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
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

  defp date(iso), do: in_german(fn -> Format.date(Date.from_iso8601!(iso)) end)
  defp places(value), do: in_german(fn -> Format.decimal(Decimal.new(value), 2) end)

  # User story (Sprint 46 C4; ADR-0062's third amendment of 2027-01-01, points
  # 2, 3 and 7; board ux-design-2027-01-01-sprint46/01 ⑨; ADR-0060 §8):
  # As the operator who keeps „Bitcoin-Zyklus“ at L or XL,
  # I want the day of the cycle, its key figures, the chart, at XL as wide as
  # the tile, and the two analog bands in a line each,
  # so that the chart has the room, and no band is ever a single date or price.
  #
  # Acceptance criteria:
  # - The figure is „Tag N“, N the days from the last confirmed halving (the
  #   API's open window's start) to today; the line names the security, the
  #   link to its chart, and that halving.
  # - XL has the four key figures of „Zeile“, L the two of the low so far; each
  #   is the API's.
  # - Each band has both ends of its price range, rounded to three digits with
  #   the exact amount in the tooltip, both ends of its window, the cycles it
  #   rests on and its state; no table, and no two figures in one text.
  # - The ⓘ names each way into a band with its own n.
  # - The picture is the plot on a log axis: the closes since the halving as
  #   its course, ending on the last close, both bands as boxes and the next
  #   halving as the one rule across it. Each has its name for the plot, a
  #   band's with both ends of its price and as its word alone where that has
  #   no room, the last close's its day. The line over the plot says the
  #   currency and the axis, and no legend stands beside it. The page's cycle
  #   chart is not embedded.
  test "L and XL: the day, the key figures, the picture, and each band with both ends and its n" do
    coin = recent_coin!(name: "Synthetic Cycle Coin")
    api = api_data("/api/v1/securities/#{coin.id}/cycles")
    open = Enum.find(api["cycles"], &(&1["kind"] == "open"))
    low = api["projection"]["next_low"]["low_so_far"]

    quotes =
      api_data("/api/v1/securities/#{coin.id}/quotes?from=#{open["start"]}&to=#{Clock.today()}")

    last = List.last(quotes)
    fall = in_german(fn -> Format.signed_percentage(Decimal.new(open["max_drawdown"])) end)

    for size <- ~w(L XL) do
      doc = draw(size)
      tile = Floki.find(doc, "section[data-widget-kind='bitcoin_cycle']")

      assert text(Floki.find(tile, "[data-slot='figure']")) ==
               "Tag #{Date.diff(Clock.today(), Date.from_iso8601!(open["start"]))}"

      line = Floki.find(tile, "[data-slot='line']")
      assert text(line) == "Synthetic Cycle Coin seit dem Halving vom #{date(open["start"])}"
      assert Floki.attribute(line, "a", "href") == ["/securities/#{coin.id}?tab=chart&cycles=1"]

      figures =
        for cell <- Floki.find(tile, "[data-slot='body'] [data-role='cycle-figures'] dl > div"),
            do: {text(Floki.find(cell, "dt")), brief(Floki.find(cell, "[data-figure]"))}

      of_the_low = [{"Tief bisher", whole(low["close"])}, {"Tief zum Top", fall}]

      assert figures ==
               if(size == "L",
                 do: of_the_low,
                 else:
                   [{"Letzter Kurs", whole(last["adjusted_close"])}] ++
                     of_the_low ++
                     [
                       {"Nächstes Halving",
                        in_german(fn ->
                          Format.month(Date.from_iso8601!(api["next_halving"]["date"]))
                        end)}
                     ]
               )

      assert Floki.find(tile, "table") == []
      bands = Floki.find(tile, "[data-slot='body'] [data-role='cycle-band']")
      assert Floki.attribute(bands, "data-event") == ~w(next_low next_top)
      info = text(Floki.find(tile, "[data-role='section-info']"))

      for {cell, name, state} <-
            Enum.zip([bands, ["Nächstes Tief", "Nächstes Top"], ~w(läuft offen)]) do
        [event] = Floki.attribute([cell], "data-event")
        %{"band" => band, "parts" => parts} = api["projection"][event]
        present = for part <- parts, part["reason"] == nil, do: part["n_time"]
        [from, to] = Floki.find(cell, "[data-role='cycle-band-price'] .whole-amount")

        assert texts(cell, "dt") == [name]

        assert figure_and_exact(from) ==
                 {three_digits(band["price"]["from"]), places(band["price"]["from"])}

        assert figure_and_exact(to) ==
                 {three_digits(band["price"]["to"]), places(band["price"]["to"])}

        assert text(Floki.find(cell, "[data-role='cycle-band-price']")) =~ ~r/ bis .* USD$/

        assert texts(cell, "[data-role='cycle-band-dates']") ==
                 ["#{date(band["window"]["from"])} bis #{date(band["window"]["to"])}"]

        assert texts(cell, "[data-role='cycle-band-n']") ==
                 [counted(Enum.min_max(present)) <> " Zyklen"]

        assert texts(cell, "[data-role='cycle-band-state']") == [state]

        [said] = Regex.run(~r/„#{name}“ ruht auf ([^.]*)\./u, info, capture: :all_but_first)

        assert ~r/n = (\d+)/ |> Regex.scan(said, capture: :all_but_first) |> List.flatten() ==
                 Enum.map(present, &to_string/1)
      end

      assert [plot] =
               Floki.find(
                 tile,
                 "[data-slot='body'] figure.chart-plot.is-log[data-role='cycle-plot']"
               )

      assert Floki.attribute(plot, "data-points") == ["#{length(quotes)}"]

      [drawn] = Floki.attribute(plot, "[data-role='plot-last']", "data-value")
      assert Decimal.equal?(Decimal.new(drawn), Decimal.new(last["adjusted_close"]))

      assert Floki.attribute(plot, "[data-role='plot-box']", "data-key") == ~w(next_low next_top)

      assert Floki.attribute(plot, "[data-role='plot-mark']", "data-key") == ["next-halving"]
      assert Floki.attribute(plot, "[data-role='plot-mark']", "class") |> hd() =~ "is-estimated"

      last_day = Date.from_iso8601!(last["date"])

      assert names(plot) == %{
               "next-halving" => ["Halving"],
               "next_low" => ["Tief " <> range(api, "next_low"), "Tief"],
               "next_top" => ["Top " <> range(api, "next_top"), "Top"],
               "last" => [date(last["date"]), Calendar.strftime(last_day, "%d.%m.")]
             }

      assert texts(tile, "[data-role='cycle-unit']") == ["USD, logarithmisch"]
      assert Floki.find(tile, "[data-role='cycle-legend']") == []

      assert Floki.find(tile, "[data-role='cycle-widget-chart'], svg.price-chart") == []
    end
  end

  # The plot's names with what each names, the longest form first.
  defp names(plot) do
    for name <- Floki.find(plot, "[data-role='plot-name']"), into: %{} do
      {hd(Floki.attribute(name, "data-of")), texts(name, "[data-form]")}
    end
  end

  # A band's price range as its name in the plot says it, rounded as beside it.
  defp range(api, event) do
    %{"from" => from, "to" => to} = api["projection"][event]["band"]["price"]
    Enum.map_join([from, to], " bis ", &three_digits/1)
  end

  # User story (Sprint 46 C5; board ux-design-2027-01-01-sprint46/01 ⑨):
  # As the operator whose coin stands at tens of thousands,
  # I want the axis and the bands in the plot in thousands, and the last
  # close called „heute“ where it is today's,
  # so that the picture's figures are as short as I say them.
  #
  # Acceptance criteria:
  # - Where no value of the plot is under 1,000 the line over it says „Tsd.
  #   USD, logarithmisch“, the axis' values and the bands' names are in
  #   thousands, and a name's price under ten has one decimal place.
  # - The last close's name is „heute“ where its day is today.
  # - A provisional top says so in its name, where the name has the room.
  # - Under the plot stand the years.
  # - In the privacy mode a band's name is its name alone.
  test "a coin in the thousands: short figures in the plot, and today by its name" do
    coin =
      synthetic_cycle_coin!(
        name: "Synthetic Cycle Coin",
        shift_days: recent_shift(Clock.today(), 300),
        closes_after: [{~D[2020-10-01], "350"}, {~D[2021-01-15], "250"}]
      )

    Repo.insert!(%Quote{security_id: coin.id, date: Clock.today(), close: Decimal.new("320")})

    Repo.update_all(
      from(q in Quote, where: q.security_id == ^coin.id, update: [set: [close: q.close * 20]]),
      []
    )

    api = api_data("/api/v1/securities/#{coin.id}/cycles")

    thousands = fn event ->
      %{"from" => from, "to" => to} = api["projection"][event]["band"]["price"]

      in_german(fn ->
        Enum.map_join([from, to], " bis ", fn price ->
          value = Decimal.div(Decimal.new(price), 1000)
          Format.decimal(value, if(Decimal.lt?(value, 10), do: 1, else: 0))
        end)
      end)
    end

    for size <- ~w(L XL row) do
      tile = draw(size)
      plot = Floki.find(tile, "[data-role='cycle-plot']")
      assert texts(tile, "[data-role='cycle-unit']") == ["Tsd. USD, logarithmisch"]

      assert %{"next_low" => low, "next_top" => top, "last" => ["heute"]} = names(plot)
      assert low == ["Tief " <> thousands.("next_low"), "Tief"]
      range = "Top " <> thousands.("next_top")
      assert top == [range <> ", vorläufig", range, "Top"]

      values = plot |> texts(".chart-plot__value") |> Enum.map(&String.to_integer/1)
      assert length(values) >= 2 and Enum.max(values) < 1000

      years = texts(plot, ".chart-plot__date")
      assert length(years) >= 3 and Enum.all?(years, &(&1 =~ ~r/^20\d\d$/))
    end

    PrivacyMode.put(true)
    plot = Floki.find(draw("row"), "[data-role='cycle-plot']")
    assert %{"next_low" => ["Tief"], "next_top" => ["Top, vorläufig", "Top"]} = names(plot)
  end

  # The API's amount rounded to three digits, and whole from 100 on, as the
  # table and the key figures write a price.
  defp three_digits(value) do
    rounded =
      Decimal.Context.with(%Decimal.Context{precision: 3, rounding: :half_up}, fn ->
        value |> Decimal.new() |> Decimal.add(0)
      end)

    in_german(fn -> Format.decimal(rounded, max(-rounded.exp, 0)) end)
  end

  # A figure as it is drawn: an amount's exact form stands beside it unseen.
  defp brief(node), do: node |> Floki.filter_out(".visually-hidden") |> text()

  # A figure as it is drawn, and the exact amount in its tooltip.
  defp figure_and_exact(node) do
    brief = node |> Floki.find("[aria-hidden='true']") |> text()
    [exact] = Floki.attribute(node, ".whole-amount", "title")
    {brief, exact}
  end

  # User story (Sprint 46 C3; board ux-design-2027-01-01-sprint46/01 ⑨;
  # ADR-0062's third amendment of 2027-01-01, points 6 and 7; ADR-0060 §8):
  # As the operator who wants the cycle's chart large enough to read,
  # I want „Bitcoin-Zyklus“ over the whole width: the day of the cycle, four
  # key figures in one line, the chart, and the two bands under it as a table,
  # so that the chart has the room, and each band still says both its ends
  # and how few cycles it rests on.
  #
  # Acceptance criteria:
  # - The figure is „Tag N“; the line names the security, the link to its
  #   chart, and the halving the days count from.
  # - Four key figures, each the API's: the last close with its currency and
  #   date, the low so far with its own, that low's fall from the window's top
  #   with the days between, and the next halving's month, „geschätzt“.
  # - A table with a row per band: the price from and to, rounded to three
  #   digits with the exact amount in the tooltip, the window from and to, the
  #   least and the most cycles its ways rest on, and its state. The currency
  #   stands in the head, never beside a figure.
  # - Each way into a band with its own n is one press away, under its name.
  # - The chart is the one of L and XL, with both bands, over the whole width.
  test "Zeile: the day, four key figures, the chart, and the bands as a table" do
    coin = recent_coin!(name: "Synthetic Cycle Coin")
    api = api_data("/api/v1/securities/#{coin.id}/cycles")
    open = Enum.find(api["cycles"], &(&1["kind"] == "open"))
    low = api["projection"]["next_low"]["low_so_far"]

    last =
      "/api/v1/securities/#{coin.id}/quotes?from=#{open["start"]}&to=#{Clock.today()}"
      |> api_data()
      |> List.last()

    tile = draw("row")

    assert text(Floki.find(tile, "[data-slot='figure']")) ==
             "Tag #{Date.diff(Clock.today(), Date.from_iso8601!(open["start"]))}"

    line = Floki.find(tile, "[data-slot='line']")
    assert text(line) == "Synthetic Cycle Coin seit dem Halving vom #{date(open["start"])}"

    assert Floki.attribute(line, "a", "href") == ["/securities/#{coin.id}?tab=chart&cycles=1"]

    cells = Floki.find(tile, "[data-role='cycle-figures'] .figure-grid__cell")

    assert for(cell <- cells, do: {texts(cell, "dt"), texts(cell, ".figure-grid__line")}) == [
             {["Letzter Kurs"], ["USD, #{date(last["date"])}"]},
             {["Tief bisher"], ["USD, #{date(low["date"])}"]},
             {["Tief zum Top"],
              [
                "nach #{Date.diff(Date.from_iso8601!(low["date"]), Date.from_iso8601!(open["top"]["date"]))} Tagen"
              ]},
             {["Nächstes Halving"], ["geschätzt"]}
           ]

    [close, lowest, fall, halving] = Enum.map(cells, &Floki.find(&1, "[data-figure]"))

    assert figure_and_exact(close) ==
             {whole(last["adjusted_close"]), places(last["adjusted_close"])}

    assert figure_and_exact(lowest) == {whole(low["close"]), places(low["close"])}

    assert text(fall) ==
             in_german(fn -> Format.signed_percentage(Decimal.new(open["max_drawdown"])) end)

    assert text(halving) ==
             in_german(fn ->
               Format.month(Date.from_iso8601!(api["next_halving"]["date"]))
             end)

    heads = Floki.find(tile, "[data-role='cycle-band-table'] thead th")

    assert Enum.map(heads, &String.trim(Floki.text(&1))) == [
             "Band, USD",
             "Kurs von, USD",
             "Kurs bis, USD",
             "Zeit von",
             "Zeit bis",
             "Zyklen (n)",
             "Stand"
           ]

    for {event, name, state} <- [
          {"next_low", "Nächstes Tief", "läuft"},
          {"next_top", "Nächstes Top", "offen"}
        ] do
      %{"band" => %{"price" => price, "window" => window}, "parts" => parts} =
        api["projection"][event]

      row = Floki.find(tile, "[data-role='cycle-band-table'] tr[data-event='#{event}']")
      [from, to | rest] = Floki.find(row, "td")
      present = for part <- parts, part["reason"] == nil, do: part["n_time"]

      assert texts(row, "th") == [name]
      assert figure_and_exact(from) == {three_digits(price["from"]), places(price["from"])}
      assert figure_and_exact(to) == {three_digits(price["to"]), places(price["to"])}

      assert Enum.map(rest, &text/1) == [
               date(window["from"]),
               date(window["to"]),
               counted(Enum.min_max(present)),
               state
             ]

      ways =
        for way <- Floki.find(tile, "[data-role='cycle-ways'] tr[data-event='#{event}']"),
            do: way |> Floki.find("td") |> List.last() |> text()

      assert ways == Enum.map(present, &to_string/1)
    end

    assert texts(tile, "[data-role='cycle-ways'] summary") == ["Die Wege der Bänder"]
    assert [plot] = Floki.find(tile, "figure.chart-plot.is-log[data-role='cycle-plot']")
    assert Floki.attribute(plot, "[data-role='plot-box']", "data-key") == ~w(next_low next_top)
    assert texts(tile, "[data-role='widget-scope']") == ["Analog-Band, kein Kursziel"]
  end

  defp counted({n, n}), do: "#{n}"
  defp counted({least, most}), do: "#{least} bis #{most}"

  defp whole(value), do: in_german(fn -> Format.whole_money(Decimal.new(value)) end)

  # User story (Sprint 46 C3):
  # As the operator whose coin closed lower after the next low's band had
  # ended, or has one band only, or no close since its halving,
  # I want the table and the key figures to say so,
  # so that „erreicht“ never hides a newer low, and a missing figure reads as
  # missing.
  #
  # Acceptance criteria:
  # - A low after its band's end says under the table how many days after; one
  #   inside the band adds no sentence.
  # - A provisional next top says so in its state, the next low never.
  # - Without a top that is an anchor there is no fall, and without a low so
  #   far neither of the two: the key figure is left out.
  # - An event without a band has dashes for its prices and its window, the n
  #   of its ways and „kein Teil hat genug Daten“.
  # - Without two closes since the halving the line that says so stands in the
  #   chart's place, and no last close is named.
  # - In the privacy mode no price stands in the tile; the dates, the n and the
  #   fall stay.
  test "Zeile: a later low, one band only, no close, and the privacy mode" do
    figures = &texts(&1, "[data-role='cycle-figures'] dt")

    for {name, closes, sentence, states, heads} <- [
          {"Later low",
           [{~D[2020-10-01], "350"}, {~D[2021-01-15], "250"}, {~D[2021-01-25], "320"}],
           ["Das Tief bisher kam 15 Tage nach dem Ende des Bandes „Nächstes Tief“."],
           ["erreicht, Fenster vorbei", "offen, vorläufig"],
           ["Letzter Kurs", "Tief bisher", "Tief zum Top", "Nächstes Halving"]},
          {"Low inside", [{~D[2020-10-01], "350"}, {~D[2021-01-25], "400"}], [],
           ["erreicht, Fenster vorbei", "offen, vorläufig"],
           ["Letzter Kurs", "Tief bisher", "Tief zum Top", "Nächstes Halving"]},
          {"No top yet", [{~D[2020-05-01], "1300"}, {~D[2020-06-01], "1250"}],
           ["Das Tief bisher kam 31 Tage nach dem Ende des Bandes „Nächstes Tief“."], nil,
           ["Letzter Kurs", "Tief bisher", "Nächstes Halving"]},
          {"No low yet", [{~D[2020-05-01], "1600"}], [], nil,
           ["Letzter Kurs", "Nächstes Halving"]}
        ] do
      coin = coin_after!(name, closes)
      tile = draw("row", Enum.filter(SecurityCycles.views(), &(&1.security_id == coin.id)))
      assert {name, texts(tile, "[data-role='cycle-after-band']")} == {name, sentence}
      assert {name, figures.(tile)} == {name, heads}

      if states,
        do: assert({name, texts(tile, "[data-role='cycle-band-state']")} == {name, states})
    end

    one = recent_coin!(name: "One Band Coin", halvings: 3)
    low = Date.add(~D[2018-05-01], recent_shift(Clock.today()))
    Repo.delete_all(from(q in Quote, where: q.security_id == ^one.id and q.date > ^low))
    parts = api_data("/api/v1/securities/#{one.id}/cycles")["projection"]["next_top"]["parts"]
    tile = draw("row", Enum.filter(SecurityCycles.views(), &(&1.security_id == one.id)))

    assert texts(tile, "[data-role='cycle-band-table'] tr[data-event='next_top'] td") == [
             "—",
             "—",
             "—",
             "—",
             counted(Enum.min_max(Enum.map(parts, & &1["n_time"]))),
             "kein Teil hat genug Daten"
           ]

    quiet = recent_coin!(name: "Quiet Cycle Coin")
    api = api_data("/api/v1/securities/#{quiet.id}/cycles")
    since = Enum.find(api["cycles"], &(&1["kind"] == "open"))["start"] |> Date.from_iso8601!()
    Repo.delete_all(from(q in Quote, where: q.security_id == ^quiet.id and q.date >= ^since))
    tile = draw("row", Enum.filter(SecurityCycles.views(), &(&1.security_id == quiet.id)))
    assert figures.(tile) == ["Nächstes Halving"]
    assert Floki.find(tile, "figure.chart-plot") == []

    assert texts(tile, "[data-role='cycle-no-picture']") ==
             ["Weniger als zwei Schlusskurse seit dem Halving: kein Bild."]

    coin = recent_coin!(name: "Hidden Cycle Coin")
    views = Enum.filter(SecurityCycles.views(), &(&1.security_id == coin.id))
    cycles = api_data("/api/v1/securities/#{coin.id}/cycles")["cycles"]
    fall = Enum.find(cycles, &(&1["kind"] == "open"))["max_drawdown"]
    open = draw("row", views)
    PrivacyMode.put(true)
    tile = draw("row", views)
    assert length(Floki.find(tile, "[data-role='cycle-band-table'] .pf-mask")) == 4
    assert length(Floki.find(tile, "[data-role='cycle-figures'] .pf-mask")) == 2
    assert Floki.attribute(tile, ".whole-amount", "title") == []
    assert Enum.all?(Floki.find(tile, ".chart-plot__value"), &(text(&1) == ""))
    kept = "[data-role='cycle-band-dates'], [data-role='cycle-band-n'], [data-role='cycle-ways']"
    assert texts(tile, kept) == texts(open, kept)

    assert in_german(fn -> Format.signed_percentage(Decimal.new(fall)) end) in texts(
             tile,
             "[data-role='cycle-figures'] [data-figure]"
           )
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
  #   event's line says why it has none, with the n of its ways: a coin of
  #   three halvings, its closes read no further than the next low's band,
  #   so its low so far starts nothing yet.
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
    low = Date.add(~D[2018-05-01], recent_shift(Clock.today()))
    Repo.delete_all(from(q in Quote, where: q.security_id == ^one.id and q.date > ^low))
    api = api_data("/api/v1/securities/#{one.id}/cycles")
    assert api["projection"]["next_low"]["band"] != nil
    assert api["projection"]["next_top"]["band"] == nil

    for size <- ~w(L XL) do
      tile = draw(size)
      assert Floki.attribute(tile, "[data-role='plot-box']", "data-key") == ["next_low"]
      top = Floki.find(tile, "[data-event='next_top']")
      counts = Enum.map(api["projection"]["next_top"]["parts"], & &1["n_time"])

      assert texts(top, "dt, dd") == [
               "Nächstes Top",
               counted(Enum.min_max(counts)) <> " Zyklen",
               "kein Teil hat genug Daten"
             ]

      assert text(Floki.find(tile, "[data-role='section-info']")) =~
               "„Nächstes Top“ hat kein Band; seine Wege: "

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
    api = api_data("/api/v1/securities/#{coin.id}/cycles")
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
      refute text(Floki.find(tile, "[data-role='cycle-figures']")) =~ "Letzter Kurs"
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
  # - In every size, in German and in English, the tile's text holds no
  #   verdict word: no „kaufen“, „verkaufen“, „halten“, „Top erreicht“,
  #   „Einstieg“, „Ausstieg“, no „buy“, „sell“, „hold“, „signal“.
  # - In the privacy mode no price stands in the tile: the bands' ends,
  #   the low so far, the last close and the axis' values are hidden; the
  #   windows, the n and the low's fall stay.
  test "no verdict word, and no price in the privacy mode" do
    _coin = recent_coin!(name: "Synthetic Cycle Coin")

    for size <- ~w(L XL row), locale <- ~w(de en) do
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
      assert length(Floki.find(tile, "[data-role='cycle-band-price'] .pf-mask")) == 4
      figures = Floki.find(tile, "[data-role='cycle-figures']")
      assert length(Floki.find(figures, ".pf-mask")) == if(size == "L", do: 1, else: 2)
      assert text(figures) =~ in_german(fn -> Format.signed_percentage(Decimal.new("-0.333")) end)
      assert Floki.attribute(tile, ".whole-amount", "title") == []
      assert Enum.all?(Floki.find(tile, ".chart-plot__value"), &(text(&1) == ""))
      assert text(Floki.find(tile, "[data-role='cycle-band-n']")) =~ "Zyklen"
    end
  end

  # The coin with `closes` written over the fixture's, given on the fixture's
  # own calendar, whose next low's band runs from 2019-12-29 to 2020-12-31
  # by 300 to 382.93 USD and whose open window's top is 1500 on 2019-10-01.
  # Moved so that every close lies before today.
  defp coin_after!(name, closes) do
    synthetic_cycle_coin!(
      name: name,
      shift_days: recent_shift(Clock.today(), 300),
      closes_after: closes
    )
  end

  # User story (ADR-0060, amendment of 2026-12-31, points 2 and 3):
  # As the operator whose coin closed lower after the next low's band had
  # ended,
  # I want the tile, the security's chart and the API to read the next top
  # from the same low, each marking the band as provisional,
  # so that the band I see on one surface is the one another names.
  #
  # Acceptance criteria:
  # - The route's `provisional_anchor`, the tile's low so far and the apex of
  #   the chart's cone are one low, by date and close.
  # - L and XL: „vorläufig“ stands by the next top's state, the ⓘ names its way
  #   „Tief → Top“ with its n, its prices are the route's; the band's name on
  #   the plot carries the mark too. The next low's state has none.
  # - The tile's ⓘ says what „vorläufig“ means while the mark stands, and
  #   that the ways to the next top disagree where the route says so.
  # - The dossier's line for the next top ends with the mark.
  # - On the band's last day no surface marks it.
  test "the tile, the chart and the route read the next top from one provisional low" do
    fallen = [{~D[2020-08-15], "250"}]

    for {name, closes, low_state, marked?} <- [
          {"Coin past the band", fallen ++ [{~D[2021-01-01], "320"}], "verfehlt", true},
          {"Coin on the band's last day", fallen ++ [{~D[2020-12-31], "320"}], "erreicht", false}
        ] do
      coin = coin_after!(name, closes)
      api = api_data("/api/v1/securities/#{coin.id}/cycles")
      %{"next_low" => next_low, "next_top" => next_top} = api["projection"]
      low = next_low["low_so_far"]
      views = Enum.filter(SecurityCycles.views(), &(&1.security_id == coin.id))

      assert (next_top["provisional_anchor"] || %{}) |> Map.take(~w(date close)) ==
               if(marked?, do: Map.take(low, ~w(date close)), else: %{}),
             name

      for size <- ~w(L XL) do
        tile = draw(size, views)
        states = if marked?, do: "offen, vorläufig", else: "offen"

        assert texts(tile, "[data-role='cycle-band-state']") ==
                 ["#{low_state}, Fenster vorbei", states]

        assert [lowest | _] =
                 Floki.find(tile, "[data-role='cycle-figures'] .whole-amount")
                 |> Enum.take(if(size == "L", do: 1, else: 2))
                 |> Enum.reverse()

        assert figure_and_exact(lowest) == {whole(low["close"]), places(low["close"])}

        info = text(Floki.find(tile, "[data-role='section-info']"))
        assert {name, info =~ "„vorläufig“: Das nächste Top zählt auch vom"} == {name, marked?}

        assert {name, info =~ "Die Wege zum nächsten Top sind uneinig"} ==
                 {name, next_top["agree_reason"] == "parts_disjoint"}

        [from, to] =
          Floki.find(tile, "[data-event='next_top'] [data-role='cycle-band-price'] .whole-amount")

        assert info =~ ~r/„Nächstes Top“ ruht auf [^.]*Tief → Top \(n = 3\)/u == marked?
        prices = next_top["band"]["price"]
        assert figure_and_exact(from) == {three_digits(prices["from"]), places(prices["from"])}
        assert figure_and_exact(to) == {three_digits(prices["to"]), places(prices["to"])}

        %{"next_low" => low_names, "next_top" => top_names} = names(tile)
        assert String.ends_with?(hd(top_names), ", vorläufig") == marked?
        refute Enum.any?(low_names, &(&1 =~ "vorläufig"))
      end

      [view] = views

      chart =
        in_german(fn ->
          render_component(&SecurityChart.chart/1,
            quotes: Cycle.closes(views).points,
            cycles: %{payload: view, lines: %{"top_low" => true}},
            currency_code: "USD",
            axis_to: Date.add(Clock.today(), 900)
          )
        end)
        |> Floki.parse_document!()

      assert Floki.attribute(chart, "g.cycle-cone[data-relation='low_to_top']", "data-apex") ==
               if(marked?, do: [low["date"]], else: [])

      assert text(Floki.find(chart, "text.cycle-label--band[data-event='next_top']")) =~
               "vorläufig" == marked?

      assert api_data("/api/v1/securities/#{coin.id}/dossier")["cycles"]["top"] |> List.last() ==
               if(marked?, do: "provisional", else: 3)
    end
  end

  # User story (ADR-0060 §2 and §11: every surface shows the same read):
  # As the operator whose coin closed lower after the next low's band had
  # ended,
  # I want the open window's low so far among the key figures, with its price
  # and date, its fall from the window's top and how long after the top and
  # after the band's end it came,
  # so that „erreicht, Fenster vorbei“ never hides a newer, deeper low.
  #
  # Acceptance criteria, at L and at XL:
  # - The figures are the read's `low_so_far` and the open cycle's
  #   `max_drawdown`; „bisher“ marks the low as not final. The band and its
  #   state stay as they are.
  # - Once the window has ended and the low lies after it, a line says how many
  #   days after the band's end; L has no room for it and leaves it out.
  # - A figure without its source is left out: no fall before the top is an
  #   anchor (§2), no sentence for a low inside the band, and neither figure
  #   without a low so far.
  test "the open window's low so far is a key figure, each part with its source" do
    rows = [
      {"a lower close after the band's end",
       [{~D[2020-10-01], "350"}, {~D[2021-01-15], "250"}, {~D[2021-01-25], "320"}],
       "erreicht, Fenster vorbei", "250", 472, 15},
      {"a low inside the band, its window over",
       [{~D[2020-10-01], "350"}, {~D[2021-01-25], "400"}], "erreicht, Fenster vorbei", "350", 366,
       nil},
      {"no anchored top yet, the band's window over",
       [{~D[2020-05-01], "1300"}, {~D[2020-06-01], "1250"}], "verfehlt, Fenster vorbei", "1.250",
       nil, 31},
      {"no low so far", [{~D[2020-05-01], "1600"}], "verfehlt, Fenster vorbei", nil, nil, nil}
    ]

    for {name, closes, state, price, after_top, after_band} <- rows do
      coin = coin_after!(name, closes)
      api = api_data("/api/v1/securities/#{coin.id}/cycles")
      low = api["projection"]["next_low"]["low_so_far"]
      views = Enum.filter(SecurityCycles.views(), &(&1.security_id == coin.id))
      assert is_nil(low) == is_nil(price), name
      fall = Enum.find(api["cycles"], &(&1["kind"] == "open"))["max_drawdown"]

      expected =
        if(price, do: [{"Tief bisher", price, "USD, #{date(low["date"])}"}], else: []) ++
          if(after_top,
            do: [
              {"Tief zum Top", in_german(fn -> Format.signed_percentage(Decimal.new(fall)) end),
               "nach #{after_top} Tagen"}
            ],
            else: []
          )

      for size <- ~w(L XL) do
        tile = draw(size, views)
        [next_low | _] = texts(tile, "[data-role='cycle-band-state']")
        assert next_low == state, name

        shown =
          for cell <- Floki.find(tile, "[data-role='cycle-figures'] dl > div"),
              label = text(Floki.find(cell, "dt")),
              label =~ "Tief",
              do:
                {label, brief(Floki.find(cell, "[data-figure]")),
                 text(Floki.find(cell, ".figure-grid__line"))}

        assert {name, size, shown} == {name, size, expected}

        assert {name, size, texts(tile, "[data-role='cycle-after-band']")} ==
                 {name, size,
                  if(after_band && size == "XL",
                    do: [
                      "Das Tief bisher kam #{after_band} Tage nach dem Ende des Bandes „Nächstes Tief“."
                    ],
                    else: []
                  )}
      end
    end
  end

  # The same in English, the source's wording, and its singular; the story
  # stands above.
  test "the low so far reads in English, one day in the singular" do
    _coin = coin_after!("English Coin", [{~D[2020-10-01], "350"}, {~D[2021-01-01], "250"}])
    tile = draw("XL", SecurityCycles.views(), "en")

    assert texts(tile, "[data-role='cycle-figures'] dt") ==
             ["Last close", "Low so far", "Low to top", "Next halving"]

    assert "after 458 days" in texts(tile, "[data-role='cycle-figures'] .figure-grid__line")

    assert texts(tile, "[data-role='cycle-after-band']") ==
             ["The low so far came 1 day after the end of the band “Next low”."]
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

    projection = api_data("/api/v1/securities/#{alpha.id}/cycles")["projection"]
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
