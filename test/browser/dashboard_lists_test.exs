defmodule PortfolixirWeb.Browser.DashboardListsTest do
  # „Tops und Flops“ L and „Beitrag je Position“ L (Sprint 38 C3; board 03
  # of `ux-design-2026-12-08-sprint38/`; board 01, findings 3 and 9: a
  # half-empty tile, a list without its sum), and „Abstand zum Hoch“ L
  # (Sprint 39 R1; board 02 of `ux-design-2026-12-10-sprint39/`), and
  # „Erholer nach Crashes“ L and XL (Sprint 39 R2; board 03 of
  # `ux-design-2026-12-08-sprint38/`, board 02 rule 4), their rows and
  # columns in a real browser. LiveViewTest renders the server's markup and
  # lays nothing out, so whether the rows stand whole is measured here:
  # the test boots the endpoint on a free loopback port, seeds a synthetic
  # world of twenty ranked funds, a bond without a close and a dollar fund
  # without a rate, a dashboard with the first two tiles at L side by side
  # and „Abstand zum Hoch“ L under them, „Erholer nach Crashes“ L beside
  # it and XL under both (and, for the reading order of the closing act
  # of Sprint 39, „Abstand zum Hoch“ XL at the end), chooses a rising
  # crash benchmark and names the
  # crash windows by hand, and drives Chromium through
  # `dashboard_lists.js`. The figures against the API:
  # test/portfolixir_web/live/dashboard_lists_l_test.exs,
  # test/portfolixir_web/live/dashboard_distance_widget_test.exs and
  # test/portfolixir_web/live/dashboard_rebounders_and_crash_chart_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30); run alone (async: false),
  # the module also chooses the crash benchmark (row 27).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Dashboards
  alias Portfolixir.Settings

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("dashboard_lists.js", __DIR__)

  setup do
    server =
      PortfolixirWeb.TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)

    # Invented names and figures: twenty funds bought 390 days ago at 100,
    # each closing the year at its own price (72 to 129) and moving on the
    # last day, so each ranking holds seven a half and six more; a bond
    # with no close and a dollar fund with no exchange rate, so the line
    # under each ranking names what has no figure. The names are as long
    # as a fund's legal name. Each fund closed at 150 a hundred days ago,
    # its 52-week high, so „Abstand zum Hoch“ lists twenty distances
    # (−52 % to −14 %) and the bond without a 52-week high last; that close
    # lies inside the period's start and end, so the rankings keep their
    # figures. „Erholer nach Crashes“ (Sprint 39 R2): each fund has a close
    # standing for the start of three windows named by hand, its own low
    # inside each (60 + i on day −295, 70 + i on −195, 80 + i on −85) and a
    # close at the end of each one's three months (−202, −100, today), all
    # under the 52-week high and between the rankings' two closes, so the
    # other tiles keep their rows. A fourth window, the newest, no fund
    # answers: it has no close standing for its start.
    today = Clock.today()
    day = &Date.add(today, &1)
    world = base_world(name: "Listen", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "100000", day.(-400))

    for i <- 0..19 do
      security =
        create_security!(
          name: "Synthetic Global Equity Accumulating Fund #{i + 1} Class A",
          ticker: "SL#{i}"
        )

      close = Decimal.new(72 + 3 * i)
      before = Decimal.sub(close, Decimal.new("0.#{i + 1}"))

      put_quotes!(security, [
        {day.(-400), "100"},
        {day.(-366), "100"},
        {day.(-302), "110"},
        {day.(-295), Integer.to_string(60 + i)},
        {day.(-202), "115"},
        {day.(-195), Integer.to_string(70 + i)},
        {day.(-100), "150"},
        {day.(-92), "120"},
        {day.(-85), Integer.to_string(80 + i)},
        {day.(-2), Decimal.to_string(before)},
        {day.(-1), Decimal.to_string(before)},
        {today, Decimal.to_string(close)}
      ])

      buy!(world, security, quantity: "1000", price: "100", date: day.(-390))
    end

    bond = create_security!(name: "Synthetic Unpriced Bond", ticker: "SUB")
    dollar = create_security!(name: "Synthetic Dollar Fund", ticker: "SDO", currency: "USD")

    put_quotes!(dollar, [
      {day.(-400), "50"},
      {day.(-366), "50"},
      {day.(-1), "51"},
      {today, "52"}
    ])

    for security <- [bond, dollar],
        do: buy!(world, security, quantity: "10", price: "100", date: day.(-390))

    # A crash benchmark that only rises, so the rule detects no window of
    # its own, and the four windows named by hand.
    index = create_security!(name: "Synthetic Rising Index", ticker: "SRX")
    put_quotes!(index, for(d <- -400..0//5, do: {day.(d), Integer.to_string(500 + d)}))
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    windows =
      for {name, start, trough} <- [
            {"Synthetic Late Dip", -40, -30},
            {"Synthetic Summer Dip", -90, -80},
            {"Synthetic Spring Correction With A Long Name", -200, -190},
            {"Synthetic Winter Fall", -300, -290}
          ] do
        {:ok, window} =
          Crashes.create_manual_window(Actor.owner_ui(), %{
            "name" => name,
            "start" => day.(start),
            "trough" => day.(trough)
          })

        "m:#{window.id}"
      end

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Listen L",
        "layout" => [
          %{"kind" => "movers", "size" => "L", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "contribution", "size" => "L", "col" => 7, "row" => 1, "settings" => %{}},
          %{
            "kind" => "distance_to_high",
            "size" => "L",
            "col" => 1,
            "row" => 5,
            "settings" => %{}
          },
          %{"kind" => "rebounders", "size" => "L", "col" => 7, "row" => 5, "settings" => %{}},
          %{"kind" => "rebounders", "size" => "XL", "col" => 1, "row" => 9, "settings" => %{}},
          # Sprint 39 W3: „Beitrag je Position“ XL, its eight rows with
          # their value course, off the grid in one column.
          %{"kind" => "contribution", "size" => "XL", "col" => 1, "row" => 13, "settings" => %{}},
          # „Tops und Flops“ M, its three and three arranged by the same
          # rule.
          %{"kind" => "movers", "size" => "M", "col" => 1, "row" => 17, "settings" => %{}},
          # The closing act of Sprint 39: „Abstand zum Hoch“ XL, its rows'
          # reading order beside the L's.
          %{
            "kind" => "distance_to_high",
            "size" => "XL",
            "col" => 1,
            "row" => 21,
            "settings" => %{}
          }
        ]
      })

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", path: "/dashboards/#{dashboard.id}", windows: windows}
  end

  defp run!(args) do
    {output, status} = System.cmd("node", [@script, Jason.encode!(args)], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> Jason.decode!()
  end

  # User story (Sprint 38 C3; board 03 „Tops und Flops“ L and „Beitrag je
  # Position“ L):
  # As the operator reading the two lists at L,
  # I want as many rows as the tile holds whole, in whichever font my
  # device draws,
  # so that the tile is filled and no row is cut.
  #
  # Acceptance criteria:
  # - At 1200 x 900 „Tops und Flops“ L is 462 x 448 and draws seven rows a
  #   half in each ranking, „Beitrag je Position“ L its figure and six
  #   rows, every row whole inside its body, in Inter and in DejaVu Sans;
  #   the line under the rows whole.
  # - On „Day“ each price row keeps its dates on a second line, and four a
  #   half stand whole.
  # - At 834 x 1112, 760 x 580 and in a body 288 px wide the same rows
  #   stand whole.
  # - „Abstand zum Hoch“ L (Sprint 39 R1) draws nine rows at each of
  #   those, at 393 and at 700 px, each whole, each name on one line, the
  #   footer's line whole; under a 440 px tile off the grid each row has
  #   its second line, on the 12-column grid the table its four columns
  #   and the tile needing no more than the grid's L, also where an L is
  #   under 440 px
  #   (834, 760 and 1024 px beside the sidebar; the closing act of Sprint
  #   39). At L and XL, where a row is two lines, its cells are read in
  #   the order they are drawn; where the head is drawn, each cell stands
  #   under its own column's head (the closing act's accessibility pass).
  # - „Erholer nach Crashes“ (Sprint 39 R2): of the three newest windows
  #   the one no fund answers draws no column; L and XL draw the other two,
  #   seven rows each, side by side and sharing the body's whole width,
  #   at 1200 x 900 (462 and 924 px wide, 448 px high), 834 x 1112 and
  #   760 x 580; one under the other in a tile under 440 px (393 px, and a
  #   body of 288 px at 700 px), each row whole, each name on one line.
  #   With that window gone, the three newest all answer: three columns,
  #   three rows each at L and seven at XL, side by side on the grid and
  #   one under the other under 440 px. Every row's figure stands on its
  #   name's line, the name 2 em wide or more, „mehrfach“ clear of both
  #   (the closing act of Sprint 39).
  # - At every window one ranking is drawn, the one the switch chose.
  #
  # User story (Sprint 39 W3; ADR-0062's amendment of 2026-12-10, points
  # 1 and 4; board 02 of ux-design-2026-12-10-sprint39, rules 1 and 4):
  # As the operator reading the lists on a phone or an unfolded phone,
  # I want the rows my tile's size shows on the desk, arranged for the
  # tile's width,
  # so that a folding phone changes the arrangement and never the content.
  #
  # Acceptance criteria:
  # - At 393 x 852 and 700 x 900 the switch „Kursrendite · Beitrag“ is
  #   drawn, its options 44 px high with their text in their middle
  #   (± 2 px; the S39 closing act), the chosen one filled with the accent
  #   (the polish list's line on this switch), and each position draws one
  #   ranking with seven rows a half, each row inside its tile.
  # - Under a tile width of 440 px the halves stand one under the other,
  #   from it side by side, at L and at M (three and three); every name
  #   stands on one line in a cell of 120 px or more.
  # - „Beitrag je Position“ L draws its six rows, XL its eight, XL under a
  #   tile width of 440 px in one column with each row's value course on
  #   its second line.
  test "„Tops und Flops“ L and „Beitrag je Position“ L: their rows whole in both fonts", %{
    base_url: base_url,
    path: path,
    windows: [unanswered | _answered]
  } do
    result = run!(%{base_url: base_url, path: path, mode: "walk"})

    assert result["ok"] == true,
           (result["error"] || "") <> "\nmeasured: " <> inspect(result["measured"])

    {:ok, _} = Crashes.delete_window(Actor.owner_ui(), unanswered)
    result = run!(%{base_url: base_url, path: path, mode: "three"})

    assert result["ok"] == true,
           (result["error"] || "") <> "\nmeasured: " <> inspect(result["measured"])
  end

  # The walk's own check (the story workflow's fifth rule): rows made
  # 12 px taller, so the last of a half no longer fit, are named; names of
  # „Abstand zum Hoch“ let wrap are named too, and its L given the
  # phone's two-line rows on the 12-column grid at 834 px (the closing act
  # of Sprint 39); and „Erholer nach Crashes“
  # with the columns of before Sprint 39 R2 (three tracks at XL, so two
  # windows fill two thirds), with the row of before the closing act (a
  # marked name under its floor of 2 em, its figure off its line, in
  # columns of 131 px) and with its columns side by side in a 288 px
  # body, each named;
  # and at 393 x 852 each off-grid rule broken on purpose is named (Sprint
  # 39 W3): both rankings drawn, the halves side by side (L and M), a name
  # wrapped, a switch of 24 px, a chosen option without its fill, its
  # text at the option's top (the S39 closing act, finding 3 of Lane W),
  # „Beitrag je Position“ XL in two columns, and a row left out.
  test "the walk names a row the body does not hold whole", %{base_url: base_url, path: path} do
    result = run!(%{base_url: base_url, path: path, mode: "attack"})
    assert result["ok"] == true, inspect(result)
    caught = result["caught"]
    assert Enum.any?(caught, &(&1 =~ ~r/is not whole inside the body/)), inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Abstand zum Hoch“, the name .* is taller than one line/)
           ),
           inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Erholer nach Crashes“ XL's 2 columns fill .* of the body/)
           ),
           inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Erholer nach Crashes“ L's columns stand side by side in a body of 288 px/)
           ),
           inspect(result)

    # „Abstand zum Hoch“ L with the phone's rows on the 12-column grid
    # (the closing act of Sprint 39): needing more than the grid's L, no
    # head.
    assert Enum.any?(
             caught,
             &(&1 =~
                 ~r/„Abstand zum Hoch“ L needs \d+ px on the grid, more than the grid's L of \d+ px/)
           ),
           inspect(result)

    assert Enum.any?(caught, &(&1 =~ ~r/„Abstand zum Hoch“ draws 0 head columns/)),
           inspect(result)

    # „Abstand zum Hoch“ read in the markup's order of before (the
    # closing act's accessibility pass): at 393 px a row read in another
    # order than drawn, at 1200 px a cell under another column's head.
    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Abstand zum Hoch“ L, the row .* is read in another order than drawn/)
           ),
           inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Abstand zum Hoch“ XL, the row .* is read in another order than drawn/)
           ),
           inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~
                 ~r/„Abstand zum Hoch“ L, a cell of the row .* stands under another column's head/)
           ),
           inspect(result)

    # The row of before the closing act of Sprint 39: a marked name under
    # its floor, its figure off its line.
    assert Enum.any?(
             caught,
             &(&1 =~
                 ~r/„Erholer nach Crashes“ L, the name .* em wide in a column of 131 px, under 2/)
           ),
           inspect(result)

    assert Enum.any?(
             caught,
             &(&1 =~ ~r/„Erholer nach Crashes“ L, the figure of .* is not on its name's line/)
           ),
           inspect(result)

    assert Enum.all?(
             caught,
             &(&1 =~
                 ~r/is not whole inside the body|taller than one line|„Erholer nach Crashes“|„Abstand zum Hoch“ (L needs|draws 0 head|L, the row|XL, the row|L, a cell|XL, a cell)/)
           ),
           inspect(result)

    off = result["off"]
    assert Enum.any?(off["both"], &(&1 =~ "draws 2 ranking(s)")), inspect(off["both"])

    assert Enum.any?(off["beside"], &(&1 =~ "side by side, not one under the other")),
           inspect(off["beside"])

    assert Enum.any?(off["beside"], &(&1 =~ ~r/has a cell \d+ px wide, under 120/)),
           inspect(off["beside"])

    assert Enum.any?(off["wrap"], &(&1 =~ ~r/stands on [2-9] lines/)), inspect(off["wrap"])
    assert Enum.any?(off["switch"], &(&1 =~ "px high, under 44")), inspect(off["switch"])
    assert Enum.any?(off["fill"], &(&1 =~ "not the accent")), inspect(off["fill"])

    assert Enum.any?(off["centre"], &(&1 =~ ~r/stands its text -\d+(\.\d)? px from its middle/)),
           inspect(off["centre"])

    assert Enum.any?(off["xl"], &(&1 =~ "columns, not one")), inspect(off["xl"])

    assert Enum.any?(off["m"], &(&1 =~ ~r/M in a tile of \d+ px stands its halves side by side/)),
           inspect(off["m"])

    assert Enum.any?(off["fewer"], &(&1 =~ "draws 6 rows, not 7")), inspect(off["fewer"])
  end
end
