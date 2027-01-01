defmodule PortfolixirWeb.Browser.CrashSectionLayoutTest do
  # The Crashes section on Wealth › Risk at 1200 and 390 px, in a real
  # browser (Sprint 29 C6; board ux-design-2026-11-12-sprint29/01 ① and ⑨,
  # plan D-5 P2 and P5). LiveViewTest lays nothing out, so this test boots
  # the endpoint on a free loopback port and measures the section in
  # Chromium through `crash_section_layout.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.CrashFixtures, only: [bear_market_world!: 0, manual_window!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Crashes
  alias Portfolixir.Settings
  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("crash_section_layout.js", __DIR__)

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
    %{base_url: "http://localhost:#{port}"}
  end

  # User story (Sprint 29 C6; board 01 ① and ⑨, P2 and P5):
  # As the operator reading the Crashes section on a wide screen and on my
  # phone,
  # I want the bar of labelled controls on one line where it fits and its
  # controls on one edge where it wraps, and each entry's bar beside or
  # under its name,
  # so that the section reads as the board draws it at 1200 and 390 px.
  #
  # Acceptance criteria (the 2022 window's losers over the catalogue):
  # - 1200 px: the window's select, the list and the universe on one line,
  #   the select first; each row one line, its bar in its track.
  # - 390 px: the three controls stacked from one edge; each row's figure
  #   beside its name and its bar under it, inside the section.
  # - At both widths the benchmark's dashed line stays inside each track,
  #   and the page never scrolls sideways.
  # - The closing act (board 01 ①, ⑥, ⑨; P2): with a manual window of a
  #   long name in the select and a security of 55 characters, the bar
  #   stays one line at 1200 px; the rebounders' six columns fit the
  #   section; the windows table's actions are inside it; and at 390 px
  #   the dashed lines never cross the name line of a two-line row.
  # - PR 2's closing act (board 06 ⑫): a manual window of a short name, as
  #   the review seed's „Synthetic dip · … · manuell“, reads whole in the
  #   select at 1200 px.
  # - Sprint 30 W2 (#1366, board 02 ⑤ and ⑦): at 390 px the windows are
  #   phone rows, no windows table scrolls sideways and every row lies
  #   inside the section; at 1200 px each table of names
  #   without a window fits its wrapper, its actions inside it.
  # - PR 2's closing act after CI (board 06 ⑮; test/browser/fonts.js):
  #   every check above holds in Inter and in DejaVu Sans, the fallback a
  #   device without Inter draws in, except that in DejaVu Sans the short
  #   window may be cut at 1200 px while the line is full, the window's
  #   select taking the room the line leaves.
  # - Sprint 30 closing act, design critic, finding 2 (board 06 ②): with
  #   the crash benchmark's long name, the losers' „ggü. ‹benchmark›“ head
  #   wraps at 1200 px and the name column keeps at least 10rem, in Inter
  #   and in DejaVu Sans.
  # - Sprint 32 W5 (#1366, lines 3 to 6): at 1200 px the rebounders'
  #   days head wraps (line 3); at 390 px the list's axis spans each row's
  #   track to the pixel (line 4), each table of names without a window
  #   fits its wrapper (line 5), and an ongoing window's tinted row keeps
  #   its text 6 px or more off the tint's edges (line 6).
  test "the Crashes section at 1200 and 390 px", %{base_url: base_url} do
    world = base_world()
    # The crash benchmark's name is long, as the review seed's is, so the
    # list's „ggü. ‹benchmark›“ head must wrap (finding 2 below).
    index =
      create_security!(name: "Synthetic All-World Crash Index UCITS ETF USD Acc", ticker: "SCI")

    put_quotes!(index, [
      {~D[2022-01-03], "120"},
      {~D[2022-10-12], "90"},
      {~D[2023-06-01], "125"}
    ])

    securities =
      for {name, from, to} <- [
            {"Synthetic Faller With A Rather Long Company Name Hold A", "50", "30"},
            {"Synthetic Riser", "20", "22"},
            {"Synthetic Outsider", "10", "8"}
          ] do
        security = create_security!(name: name, ticker: nil)

        # Each back above its start by the end of the recovery span, so
        # every rebounder draws a bar.
        put_quotes!(security, [
          {~D[2022-01-03], from},
          {~D[2022-10-12], to},
          {~D[2023-01-12], Decimal.mult(Decimal.new(from), Decimal.new("1.2"))}
        ])

        security
      end

    {:ok, _manual} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic war leg drawn by hand over a long stretch of the bear market",
        "start" => "2022-02-23",
        "trough" => "2022-03-07"
      })

    {:ok, _short} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => "Synthetic dip",
        "start" => "2022-08-15",
        "trough" => "2022-08-29"
      })

    deposit!(world, "10000", ~D[2021-05-04])
    buy!(world, hd(securities), quantity: "10", price: "45", date: ~D[2021-05-04])

    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Synthetic Crash Bucket"})
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [bucket.id])

    {:ok, view} =
      Buckets.create_view(Actor.owner_ui(), %{name: "Synthetic Crash View", include_all: false})

    :ok = Buckets.set_view_buckets(Actor.owner_ui(), view, [bucket.id], [])
    # Sprint 30 W2 (#1366, board 02 ⑦): three names without a window, one
    # for the crash benchmark whose window the closes no longer start, two
    # given for another benchmark of a long name.
    other =
      create_security!(
        name: "Synthetic All-World Equity Index Fund USD Accumulating",
        ticker: nil
      )

    put_quotes!(other, [
      {~D[2023-07-31], "100"},
      {~D[2023-10-27], "85"},
      {~D[2024-03-01], "110"},
      {~D[2024-05-02], "95"}
    ])

    {:ok, _other} = Settings.set_crash_benchmark(Actor.owner_ui(), other.id)

    for {start, name} <- [
          {"2023-07-31", "Synthetic Oil Dip"},
          {"2024-03-01", "Synthetic Summer Lull"}
        ] do
      {:ok, _name} =
        Crashes.name_window(Actor.owner_ui(), "d:#{other.id}:#{start}", %{"name" => name})
    end

    {:ok, _index} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    {:ok, _name} =
      Crashes.name_window(Actor.owner_ui(), "d:#{index.id}:2022-01-03", %{
        "name" => "Synthetic Rate Shock"
      })

    put_quotes!(index, [{~D[2022-01-04], "121"}])

    # Sprint 32 W5 (#1366, line 6): a fall still running, its window row
    # tinted on the phone.
    today = Portfolixir.Clock.today()
    put_quotes!(index, [{Date.add(today, -40), "130"}, {Date.add(today, -5), "110"}])

    query = fn list ->
      URI.encode_query(
        view: view.id,
        crash: "d:#{index.id}:2022-01-04",
        crash_list: list,
        crash_universe: "catalogue"
      )
    end

    args =
      Jason.encode!(%{
        url: base_url <> "/risk?" <> query.("losers"),
        rebounders: base_url <> "/risk?" <> query.("rebounders")
      })

    {output, status} = System.cmd("node", [@script, args], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result["ok"] == true, inspect(result)
  end

  # User story (#1729):
  # As the operator with nine crash windows,
  # I want „Benennen“ and „Bearbeiten“ to take me to the form they open, and
  # back to their button when I am done,
  # so that I see which window I name and go on where I was.
  #
  # Acceptance criteria, at 1200 x 852 and 393 x 852, the button's row under
  # the top bar when it is pressed:
  # - The form lies under the top bar and over the tab bar, the focus in its
  #   field, and it names its window by its dates.
  # - „Speichern“ and „Abbrechen“ stand on one line, on a phone under the
  #   fields.
  # - „Abbrechen“ and saving give the focus back to the button, in sight.
  # - Another window's button pressed meanwhile opens that window's form.
  test "a window's form takes the focus into sight and gives it back", %{base_url: base_url} do
    world = bear_market_world!()

    keys =
      for n <- 1..5,
          do: manual_window!("Synthetic Leg #{n}", Date.new!(2021, n, 4), Date.new!(2021, n, 20))

    walked =
      BrowserWalk.run!(Path.expand("crash_window_form.js", __DIR__), %{
        url: base_url <> "/risk",
        windows: [
          %{
            key: world.spring,
            role: "crash-name-open",
            title: "Name für den Rückgang ab 19.02.2020"
          },
          %{
            key: hd(keys),
            role: "crash-manual-edit",
            title: "Fenster vom 04.01.2021 bis 20.01.2021"
          }
        ]
      })

    assert walked == %{"errors" => [], "opened" => 6}
  end
end
