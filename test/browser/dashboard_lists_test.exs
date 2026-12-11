defmodule PortfolixirWeb.Browser.DashboardListsTest do
  # „Tops und Flops“ L and „Beitrag je Position“ L (Sprint 38 C3; board 03
  # of `ux-design-2026-12-08-sprint38/`; board 01, findings 3 and 9: a
  # half-empty tile, a list without its sum), and „Abstand zum Hoch“ L
  # (Sprint 39 R1; board 02 of `ux-design-2026-12-10-sprint39/`), their
  # rows in a real browser. LiveViewTest renders the server's markup and
  # lays nothing out, so whether the rows stand whole is measured here:
  # the test boots the endpoint on a free loopback port, seeds a synthetic
  # world of twenty ranked funds, a bond without a close and a dollar fund
  # without a rate, a dashboard with the first two tiles at L side by side
  # and „Abstand zum Hoch“ L under them, and drives Chromium through
  # `dashboard_lists.js`. The figures against the API:
  # test/portfolixir_web/live/dashboard_lists_l_test.exs and
  # test/portfolixir_web/live/dashboard_distance_widget_test.exs.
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
  # dashboards (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards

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
    # figures.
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
        {day.(-100), "150"},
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
          }
        ]
      })

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", path: "/dashboards/#{dashboard.id}"}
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
  #   footer's line whole; under a 440 px tile each row has its second
  #   line, on the grid the table its four columns.
  test "„Tops und Flops“ L and „Beitrag je Position“ L: their rows whole in both fonts", %{
    base_url: base_url,
    path: path
  } do
    result = run!(%{base_url: base_url, path: path, mode: "walk"})

    assert result["ok"] == true,
           (result["error"] || "") <> "\nmeasured: " <> inspect(result["measured"])
  end

  # The walk's own check (the story workflow's fifth rule): rows made
  # 12 px taller, so the last of a half no longer fit, are named; names of
  # „Abstand zum Hoch“ let wrap are named too.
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

    assert Enum.all?(caught, &(&1 =~ ~r/is not whole inside the body|taller than one line/)),
           inspect(result)
  end
end
