defmodule PortfolixirWeb.Browser.DashboardEditTest do
  # The dashboard's edit mode (ADR-0062 §7; idea board
  # ux-design-2026-11-21-idea-i56 03; Sprint 31 D6), in a real browser.
  # LiveViewTest renders the server's markup and runs no client script, so
  # the DashboardEdit hook (the drag on the wide grid, the focus kept on a
  # handle, the arrow keys kept from scrolling) is read here: the test
  # boots the endpoint on a free loopback port, seeds a synthetic world and
  # one dashboard, drives Chromium through `dashboard_edit.js` with
  # Playwright, and then reads the layout the save stored. The server half
  # (every step, refusal, announcement and the one journal entry) is
  # test/portfolixir_web/live/dashboard_edit_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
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
  alias Portfolixir.Journal

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("dashboard_edit.js", __DIR__)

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

    # Invented names and figures: one deposit and one buy a year and a
    # half ago, a close then and today.
    today = Clock.today()
    start = Date.add(today, -540)
    world = base_world(name: "Edit World", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", start)
    security = create_security!(name: "Edit Synthetic ETF")
    buy!(world, security, quantity: "8", price: "100", date: start)
    put_quotes!(security, [{start, "100"}, {Date.add(today, -100), "110"}, {today, "121"}])

    layout = [
      %{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1},
      %{"kind" => "movers", "size" => "L", "col" => 7, "row" => 1},
      %{"kind" => "crashes", "size" => "L", "col" => 1, "row" => 5}
    ]

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Alpha", "layout" => layout})

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", dashboard: dashboard}
  end

  defp run(base_url, args) do
    {output, status} =
      System.cmd("node", [@script, Jason.encode!(Map.put(args, :base_url, base_url))],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result == %{"ok" => true}, output
  end

  # User story (S32 closing act; board ux-design-2026-11-25-sprint32/01 ③;
  # EXPERIENCE.md's edit mode: "the widgets keep their content"):
  # As the operator arranging „Überblick“,
  # I want the edit controls to lie over each tile, not to push its
  # content out,
  # so that I see what I move, also in the small tiles.
  #
  # Acceptance criteria:
  # - At 1200 px, and at 820 px by touch (the unfolded phone, 2026-12-02),
  #   in the edit mode, every widget's title stands no lower
  #   and its footer as deep in its tile as outside the mode; the size switch
  #   lies inside the tile, clear of the footer's words; the handle and ×
  #   lie clear of the title and its ⓘ.
  # - „Gesamtwert“ sized to M shows its figure inside its tile.
  # - The S32 closing act's UAT, finding 8: no footer's words cut beside
  #   the size switch („A..“); „Kennzahlen“ added from the open drawer at S
  #   shows its cash quote inside its tile, its note's „Rückgängig“ lies
  #   clear of the drawer, and Ctrl+Z on the add is said in the drawer's
  #   status, in view.
  test "the edit controls lie over the tiles, and „Gesamtwert“ at M keeps its figure", %{
    base_url: base_url
  } do
    {:ok, overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    run(base_url, %{path: "/dashboards/#{overview.id}", mode: "tiles"})
  end

  # User story (Sprint 34 E1, E2; #1567; board
  # ux-design-2026-12-03-sprint34/01 A ①, ②, ③):
  # As the operator renaming or deleting a dashboard on a phone or at the
  # desk,
  # I want the name field and „Dashboard löschen …“ where the board draws
  # them, and the focus back where I was after the dialog,
  # so that both are in reach of a thumb and of a keyboard.
  #
  # Acceptance criteria:
  # - At 393 px the name field takes the bar's line; every control of the
  #   bar is 44 px high or more and inside the window; „Dashboard löschen
  #   …“ is the bar's last button; the page does not scroll sideways.
  # - At 1200 px the field stands on the line of „Fertig“, and the delete
  #   ends the line.
  # - At both, the delete opens the dialog with the focus on „Abbrechen“;
  #   Esc closes it, the focus back on „Dashboard löschen …“; nothing is
  #   deleted.
  # - The S34 closing act (design critic, finding 8; the UAT persona's
  #   finding 1): at 1200, 834, 760 and 393 px a refused name (empty, and
  #   61 characters; Enter) is said under the field on one line; no
  #   control of the bar moves (±1 px), on any of its lines, the bar keeps
  #   its height, the form its width, and the status line still speaks.
  # - The walk's attack: a narrowed field and a flattened delete are both
  #   caught, and so is the first fix's rule (the error's line drawn only
  #   when it speaks), which moved „Dashboard löschen …“ down.
  test "the edit bar's name field and delete, and the dialog's focus", %{
    base_url: base_url,
    dashboard: dashboard
  } do
    path = "/dashboards/#{dashboard.id}"
    assert %{"ok" => true} = run_json(base_url, %{path: path, mode: "bar"})

    assert %{"ok" => false, "broken" => broken} =
             run_json(base_url, %{path: path, mode: "bar-attack"})

    assert Enum.any?(broken, &(&1 =~ "393 px: the name field is"))
    assert Enum.any?(broken, &(&1 =~ "393 px: dashboard-delete is"))

    assert Enum.any?(
             broken,
             &(&1 =~ "1200 px, an empty name: a refused name moved dashboard-delete")
           )

    assert Enum.any?(
             broken,
             &(&1 =~ "393 px, an empty name: a refused name moved dashboard-edit-done")
           )

    assert Dashboards.get_dashboard(dashboard.id)
  end

  # User story (the S34 closing act, accessibility lens, finding 6;
  # ADR-0062 §7: every edit action is announced):
  # As the operator who deletes a dashboard with the keyboard,
  # I want the page the delete opens to say so and to keep my focus at the
  # top bar's dashboard name,
  # so that I hear what happened and go on from the top of the page.
  #
  # Acceptance criteria:
  # - At 393 px (German), „Dashboard löschen …“ and the dialog's confirm
  #   by Enter: the status region says „Dashboard „Zweites“ gelöscht.“,
  #   the focus is on the top bar's switcher, the page shows another
  #   dashboard (until the closing act: an empty region, the focus on
  #   `<body>`).
  # - At 1200 px, where no switcher is drawn, the focus is on the top
  #   bar's title.
  # - The walk's attack, the title and its switcher hidden, is caught: the
  #   focus is on neither.
  test "the page a keyboard delete opens says so and holds the focus", %{base_url: base_url} do
    [second, third, fourth] =
      for name <- ~w(Zweites Drittes Viertes) do
        {:ok, dashboard} =
          Dashboards.create_dashboard(Actor.owner_ui(), %{
            "name" => name,
            "layout" => [%{"kind" => "performance", "size" => "L", "col" => 1, "row" => 1}]
          })

        dashboard
      end

    assert %{"ok" => true} =
             run_json(base_url, %{
               mode: "delete",
               deletes: [
                 ["/dashboards/#{second.id}", "Zweites", 393],
                 ["/dashboards/#{third.id}", "Drittes", 1200]
               ]
             })

    assert Dashboards.get_dashboard(second.id) == nil
    assert Dashboards.get_dashboard(third.id) == nil

    assert %{"ok" => false, "broken" => broken} =
             run_json(base_url, %{
               mode: "delete-attack",
               deletes: [["/dashboards/#{fourth.id}", "Viertes", 393]]
             })

    assert Enum.any?(broken, &(&1 =~ "393 px: the focus is on BODY"))
  end

  # User story (ADR-0062 §7 as amended on 2026-12-08, point 3; the Sprint
  # 39 plan, D-1, exit criterion 6; Sprint 39 W5):
  # As the operator who arranges a dashboard on a phone or an unfolded
  # phone held upright,
  # I want the size switch on every sized tile and ↑ and ↓ to move it,
  # since a size now changes what the tile shows in every class,
  # so that I can set a tile's size and its place where I read it, and
  # find it so on the desk.
  #
  # Acceptance criteria:
  # - At 700 px (two units) and 393 px (one column), by touch, in the
  #   edit mode: every sized tile whose kind takes more than one size
  #   shows its size switch inside its tile and the window, each size
  #   44 px each way; no tile shows the grid's handle; each shows ↑ and
  #   ↓. The walk names how many it measured: here six sized tiles, five
  #   with a switch („Crashes compared“ takes L only), thirteen sizes.
  # - „Total value“ set from S to M keeps the reading order of all six
  #   tiles, where the grid's making room would float „Data quality“
  #   above „Top and flop“ (the S39 closing act, finding 1 of Lane W);
  #   „Undo“ takes it back.
  # - „Total value“ set from S to L shows the L's figure, line, companions
  #   and course in place, without a reload; its note says so with
  #   „Undo“, in the window, and „Undo“ takes it back. Enter on the
  #   focused size L sets it again, the focus then on the size L.
  # - ↑ on „Crashes compared“ and ↓ on „Total value“ each move it by one
  #   in the reading order, said with its position.
  # - At 393 px „Done“ stores the edit; the stored layout read in its
  #   order is the phone's, and at 1200 px the grid draws it so, „Total
  #   value“ at L, with 18 empty cells above its lowest tile's foot, the
  #   fewest that order allows (the S39 closing act, UAT).
  # - The walk's attack, the switch hidden on every tile but one and that
  #   one's sizes held at 30 px, is caught: each tile without its switch,
  #   the target under 44 px and „Total value“ with no size L to press;
  #   so is the size's `order` stripped at the click: the size M that
  #   reordered the tiles, at both widths.
  test "the narrow classes offer the size switch and ↑ ↓, and the size changes the tile in place",
       %{base_url: base_url} do
    layout = [
      %{"kind" => "total_value", "size" => "S", "col" => 1, "row" => 1},
      %{"kind" => "due", "size" => "S", "col" => 4, "row" => 1},
      %{"kind" => "movers", "size" => "M", "col" => 7, "row" => 1},
      %{"kind" => "snapshots", "size" => "S", "col" => 1, "row" => 3},
      %{"kind" => "data_quality", "size" => "S", "col" => 4, "row" => 3},
      %{"kind" => "crashes", "size" => "L", "col" => 7, "row" => 3}
    ]

    [walked, attacked] =
      for name <- ~w(Klassen Angriff) do
        {:ok, dashboard} =
          Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => name, "layout" => layout})

        dashboard
      end

    result = run_json(base_url, %{path: "/dashboards/#{walked.id}", mode: "classes"})
    assert result["ok"] == true, inspect(result)

    for width <- ~w(700 393) do
      assert %{"tiles" => 6, "offered" => 5, "shown" => 5, "targets" => 13} =
               result["measured"][width],
             "#{width}: #{inspect(result["measured"])}"

      assert result["measured"]["#{width}-order"] == 6
    end

    # The phone's steps (sizes, ↑ crashes, ↓ „Gesamtwert“ L past „Fällig“,
    # which lays the grid out again) leave 18 empty cells on the grid, the
    # fewest the new order allows; the reflow before the S39 closing act
    # left 42.
    assert result["measured"]["1200"] == %{"tiles" => 6, "empty" => 18}

    assert result["measured"]["700"]["columns"] == 2
    assert result["measured"]["393"]["columns"] == 1
    assert result["order"] == ~w(due total_value movers snapshots crashes data_quality)

    stored = Dashboards.get_dashboard(walked.id)

    assert stored.layout
           |> Enum.sort_by(&{&1["row"], &1["col"]})
           |> Enum.map(& &1["kind"]) == result["order"]

    assert %{"size" => "L"} = Enum.find(stored.layout, &(&1["kind"] == "total_value"))

    attack = run_json(base_url, %{path: "/dashboards/#{attacked.id}", mode: "classes-attack"})
    assert attack["ok"] == false, inspect(attack)

    for width <- ~w(700 393) do
      assert Enum.any?(
               attack["broken"],
               &(&1 =~ "#{width} px: the size M on „Total value“ reordered the tiles")
             ),
             "#{width}: #{inspect(attack["broken"])}"
    end

    for width <- ~w(700 393), kind <- ~w(total_value due movers snapshots) do
      assert Enum.any?(
               attack["broken"],
               &(&1 =~ "#{width} px: #{kind} " and &1 =~ "shows no size switch")
             ),
             "#{width} #{kind}: #{inspect(attack["broken"])}"
    end

    assert Enum.any?(
             attack["broken"],
             &(&1 =~ "data_quality S: its size M is 30 × 30 px, under 44")
           )

    assert Enum.any?(attack["broken"], &(&1 =~ "„Total value“ has no size L to press"))
  end

  defp run_json(base_url, args) do
    {output, status} =
      System.cmd("node", [@script, Jason.encode!(Map.put(args, :base_url, base_url))],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output
    output |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()
  end

  # User story (ADR-0062 §7, board 03):
  # As the operator rearranging a dashboard by keyboard or by pointer,
  # I want each step said aloud and the save to store what I see,
  # so that the edit mode works without a mouse and without sight, and a
  # drag lands where I dropped it.
  #
  # Acceptance criteria:
  # - On the wide grid, an arrow key on a widget's handle moves it one
  #   column and the polite live region at the widget says so; a step onto
  #   other widgets moves them on (Sprint 32 E2); the focus stays on the
  #   handle and the page does not scroll.
  # - A drag of a handle below the grid places the widget in the row under
  #   the last, at the column under its corner, and says so.
  # - Board ux-design-2026-11-25-sprint32/01 ①: a size clicked on the last
  #   widget, scrolled to the page's foot, is answered under the widget,
  #   inside the window, with „Undo“; Ctrl+Z takes the step back.
  # - „Done“ stores the layout drawn, as one journal entry after the create.
  # - At 393 px the edit mode offers reorder, size and remove (44 px
  #   targets), no handle and no catalogue, and the page never scrolls
  #   sideways; a reorder is said with its position.
  # - At 640 px (two units, no 12-column grid) it offers reorder, size and
  #   remove, no handle, which would drag nothing there (the owner's report
  #   of 2026-12-02; the size switch since Sprint 39 W5, where a size
  #   changes the tile in every class).
  # - At 820 px (the unfolded phone): the 12-column grid with its handles;
  #   a size makes the tile narrower, and a drag places the widget.
  test "the edit mode moves by keyboard and by drag, says each step, and saves once", %{
    base_url: base_url,
    dashboard: dashboard
  } do
    {output, status} =
      System.cmd(
        "node",
        [@script, Jason.encode!(%{base_url: base_url, path: "/dashboards/#{dashboard.id}"})],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result == %{"ok" => true}, output

    stored = Dashboards.get_dashboard(dashboard.id)
    assert stored.lock_version == dashboard.lock_version + 1

    assert [
             %{"kind" => "performance", "col" => 1, "row" => 1},
             %{"kind" => "movers", "col" => 7, "row" => movers_row},
             %{"kind" => "crashes", "col" => 7, "row" => 1}
           ] = stored.layout

    assert movers_row > 5

    assert [%{operation: :create}, %{operation: :update}] =
             Journal.list_entries(resource_type: "dashboard") |> Enum.sort_by(& &1.id)
  end
end
