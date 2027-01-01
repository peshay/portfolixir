defmodule PortfolixirWeb.Dashboard.Widgets.TradingActivityTest do
  # The module of the widget „Handelsaktivität“, drawn without a page: its sums,
  # bars, tooltips and table against GET /api/v1/trading_activity. Its switch and
  # its period on a page are test/portfolixir_web/live/
  # dashboard_trading_activity_test.exs; its widths
  # test/browser/dashboard_months_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, text: 2, texts: 2]

  alias Portfolixir.Clock
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.TradingActivity
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @label "Käufe und Verkäufe je Monat"

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  defp tile("full"), do: Map.put(tile("row"), :full, true)

  defp tile(size),
    do: [item("trading_activity", size, 1, 1)] |> Widget.items(nil, []) |> hd()

  defp draw(card, size, shown) do
    document(
      render_component(&TradingActivity.widget/1, item: tile(size), card: card, shown: shown)
    )
  end

  # Invented bookings of last year: buys in two months, one of them in a currency
  # without a rate, a sale with its costs, a delivery.
  defp traded! do
    world = base_world()
    other = base_world(name: "Abroad", currency: "SEK")
    fund = create_security!(ticker: nil)
    abroad = create_security!(ticker: nil, currency_code: "SEK")
    on = &Date.new!(Clock.today().year - 1, &1, &2)

    deposit!(world, "20000", on.(1, 5))
    buy!(world, fund, quantity: "10", price: "100", fees: "5", date: on.(2, 3))
    buy!(world, fund, quantity: "20", price: "104.5", fees: "4.9", date: on.(2, 17))
    sell!(world, fund, quantity: "15", price: "120", fees: "3", taxes: "41.25", date: on.(6, 9))
    buy!(other, abroad, quantity: "3", price: "50", currency: "SEK", date: on.(8, 20))
    delivery!(world, "inbound_delivery", fund, "2", on.(11, 4))
    world
  end

  defp bars(drawn) do
    for month <- Floki.find(drawn, "[data-role='plot-month']"),
        bar <- Floki.find(month, "[data-role='plot-bar']"),
        said = &(&1 |> Floki.attribute(&2) |> hd()),
        do:
          {said.(month, "data-month"), said.(bar, "data-side"),
           String.to_float(said.(bar, "height"))}
  end

  # User story (ADR-0063 §2; board ux-design-2027-01-01-sprint45/01 ②):
  # As the operator asking when and how much I traded,
  # I want each month's buys over a line and its sells under it, on one scale,
  # so that the busy months stand out, with the figures my agent reads.
  #
  # Acceptance criteria:
  # - The sums in words, the bars and the tooltips are GET /api/v1/
  #   trading_activity's: buys upwards, sells downwards, by volume or by count.
  #   A month without either has no bar. An M's sums are in whole units.
  # - An L says what the trades cost and what was delivered; an M does not.
  # - A trade without a rate is counted, in no sum, and every size says so.
  test "the sums, the bars and the companions are the read's" do
    traded!()
    read = api_data("/api/v1/trading_activity", year: Clock.today().year - 1)
    card = TradingActivity.read(nil, "prev_year")
    totals = read["totals"]
    money = &(&1 |> Decimal.new() |> Format.money())

    for size <- ~w(M L row full) do
      volume = draw(card, size, "volume")

      sum = if size == "M", do: &(&1 |> money.() |> String.replace_suffix(",00", "")), else: money

      assert texts(volume, "[data-role='trading-sum']") == [
               "Käufe #{sum.(totals["buys"])} EUR",
               "Verkäufe #{sum.(totals["sells"])} EUR"
             ]

      count = draw(card, size, "count")
      assert texts(count, "[data-role='trading-sum']") == ["Käufe 3", "Verkäufe 1"]

      for {drawn, up, down} <- [{volume, "buys", "sells"}, {count, "buy_count", "sell_count"}] do
        amount = &(&1 |> to_string() |> Decimal.new() |> Decimal.to_float())

        wanted =
          for month <- read["months"],
              {side, key} <- [{"up", up}, {"down", down}],
              amount.(month[key]) > 0 do
            {month["month"], side, amount.(month[key])}
          end

        drew = bars(drawn)

        assert Enum.map(drew, &Tuple.delete_at(&1, 2)) ==
                 Enum.map(wanted, &Tuple.delete_at(&1, 2))

        # One scale: every bar is as high as its figure, upwards and downwards.
        [per | rest] =
          for {{_, _, height}, {_, _, figure}} <- Enum.zip(drew, wanted), do: height / figure

        for other <- rest, do: assert_in_delta(other, per, per / 100)
      end

      assert text(volume, "[data-role='trading-excluded']") =~
               "1 Buchung ohne Wechselkurs (SEK)"

      companions = texts(volume, "[data-anatomy='companions'] > div")

      if size == "M",
        do: assert(companions == []),
        else:
          assert(
            companions == [
              "Gebühren #{money.(totals["fees"])} EUR",
              "Steuern #{money.(totals["taxes"])} EUR",
              "Einlieferungen 1",
              "Auslieferungen 0"
            ]
          )
    end

    june = card |> draw("M", "volume") |> text("[data-month$='-06'] title")
    assert june == "06.#{Clock.today().year - 1}: Käufe 0,00 EUR (0), Verkäufe 1.800,00 EUR (1)"
  end

  # User story:
  # As the operator who wants a month's figure and not its height,
  # I want the months as a table where there is room for one,
  # so that I read each to the cent.
  #
  # Acceptance criteria:
  # - „Zeile“ and the full size hold a table of the months with a buy or a sell,
  #   one without a rate among them, the newest first, each figure the read's
  #   and a zero a dash; a tile has none. A month with only a delivery is left
  #   out: the deliveries stand in the figures above it.
  # - A line under it says how many months are left out, and none where none is.
  # - Without a trade in the period the widget says so, and a failed read that.
  test "the row lists the months with a trade, the newest first" do
    traded!()
    read = api_data("/api/v1/trading_activity", year: Clock.today().year - 1)
    card = TradingActivity.read(nil, "prev_year")

    money = &(&1 |> Decimal.new() |> Format.money())
    said = &if Decimal.equal?(Decimal.new(&1), 0), do: "–", else: &2.(&1)

    {traded, left_out} =
      read["months"]
      |> Enum.reverse()
      |> Enum.split_with(&(&1["buy_count"] + &1["sell_count"] > 0))

    wanted =
      for month <- traded do
        [year, number] = String.split(month["month"], "-")
        amounts = fn keys -> for key <- keys, do: said.(month[key], money) end
        counts = for key <- ~w(buy_count sell_count), do: said.(month[key], &to_string/1)
        ["#{number}.#{year}"] ++ amounts.(~w(buys sells)) ++ counts ++ amounts.(~w(fees taxes))
      end

    assert {length(traded), length(left_out)} == {3, 8}
    assert [1] = for(%{"deliveries_in" => count} when count > 0 <- left_out, do: count)

    for size <- ~w(row full) do
      drawn = draw(card, size, "volume")

      assert wanted ==
               for(
                 row <- Floki.find(drawn, "[data-role='trading-table'] tbody tr"),
                 do: texts(row, "th, td")
               )

      assert text(drawn, "summary.disclosure-summary") == "Daten als Tabelle"

      assert text(drawn, "details > [data-role='trading-left-out']") ==
               "8 Monate ohne Handel sind nicht aufgeführt"
    end

    # One left out, and none.
    {listed, [blank | _]} = Enum.split_with(card.months, &(&1.month.month in [2, 6, 8]))

    left_out =
      for months <- [[blank | listed], listed] do
        drawn = draw(%{card | months: months}, "row", "volume")
        texts(drawn, "[data-role='trading-left-out']")
      end

    assert left_out == [["1 Monat ohne Handel ist nicht aufgeführt"], []]

    for size <- ~w(M L), do: assert(Floki.find(draw(card, size, "volume"), "table") == [])

    for {answer, words} <- [
          {TradingActivity.read(nil, "1d"), "In diesem Zeitraum nichts gekauft oder verkauft."},
          {:error, "Die Handelsaktivität konnte nicht geladen werden."}
        ] do
      drawn = draw(answer, "L", "volume")
      assert text(drawn, "[data-role='trading-empty']") == words
      assert Floki.find(drawn, "figure") == []
    end
  end

  # User story (Sprint 26 I22):
  # As the operator showing my screen to someone,
  # I want the amounts hidden and the counts kept,
  # so that I can show how often I traded without showing how much.
  test "the privacy mode hides every amount, in the axis and the tooltips too" do
    on_exit(fn -> PrivacyMode.put(false) end)
    traded!()
    card = TradingActivity.read(nil, "prev_year")
    PrivacyMode.put(true)

    for size <- ~w(L row), shown <- TradingActivity.choices() do
      drawn = draw(card, size, shown)
      refute Floki.raw_html(drawn) =~ ~r/3\.090|3090|1\.800|1800|41,25/
      titles = texts(drawn, "[data-role='plot-month'] title")
      assert titles != []
      refute Enum.any?(titles, &(&1 =~ PrivacyMode.text()))
      axis = drawn |> texts("[data-role='plot-value']") |> Enum.reject(&(&1 == ""))
      assert {shown, axis == []} == {shown, shown == "volume"}
      assert attribute(drawn, "figure", "aria-label") =~ @label
    end

    assert card |> draw("L", "count") |> texts("[data-role='trading-sum']") == [
             "Käufe 3",
             "Verkäufe 1"
           ]
  end
end
