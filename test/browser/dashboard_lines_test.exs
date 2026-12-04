defmodule PortfolixirWeb.Browser.DashboardLinesTest do
  # A row's tiles share their lines (ADR-0062's amendment of 2026-12-03,
  # point 2; board 03 A of
  # `design-language/mockups/ux-design-2026-12-03-sprint33-i63/`; Sprint 34
  # G1). LiveViewTest applies no CSS, so the lines are measured here: the
  # test boots the endpoint on a free loopback port, seeds the review seed
  # (priv/demo/finding_surfaces_seed.exs), stores a fresh copy of the
  # template „Überblick“ and of the theme „Rücksetzer“ as the gallery does
  # (`Portfolixir.Dashboards.copy_template/4`) and a third holding
  # „Gesamtwert“ at M and L (Sprint 34 G2), and drives Chromium through
  # `dashboard_lines.js` with Playwright.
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
  # group: :dashboards -- the dashboard tests share the advisory lock that
  # counts the dashboards (`Portfolixir.LockTable`).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Repo

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("dashboard_lines.js", __DIR__)
  @seed "priv/demo/finding_surfaces_seed.exs"

  setup %{sandbox_owner: owner} do
    # The seed and the walk hold the shared connection for longer than the
    # sandbox's two-minute ownership timeout: a fresh owner with room for
    # both replaces the case's.
    Portfolixir.DataCase.stop_sandbox(owner)
    long_owner = Sandbox.start_owner!(Repo, shared: true, ownership_timeout: 900_000)
    on_exit(fn -> Portfolixir.DataCase.stop_sandbox(long_owner) end)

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
    seed!()

    {:ok, overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    {:ok, pullbacks} = Dashboards.copy_template(Actor.owner_ui(), "pullbacks", %{})

    # Neither stored dashboard draws „Gesamtwert“ at M or L, whose footer
    # note #1358 found clamped at 393 px: a third, for the walk alone.
    {:ok, total} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Gesamtwert M und L",
        "layout" => [
          %{"kind" => "total_value", "size" => "M", "col" => 1, "row" => 1, "settings" => %{}},
          %{"kind" => "total_value", "size" => "L", "col" => 7, "row" => 1, "settings" => %{}}
        ]
      })

    # The M's (Sprint 34 C3): each in its 6 x 2 tile beside another, so
    # their lines are compared and nothing they draw is cut.
    {:ok, medium} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Mittel",
        "layout" =>
          ~w(data_quality due off_target movers)
          |> Enum.with_index()
          |> Enum.map(fn {kind, i} ->
            %{
              "kind" => kind,
              "size" => "M",
              "col" => 1 + rem(i, 2) * 6,
              "row" => 1 + div(i, 2) * 2,
              "settings" => %{}
            }
          end)
      })

    # The M's with companions (Sprint 34 C4): „Gesamtwert“, „Kennzahlen“
    # (#1358: its TTWROR and IRR cut at the tile's bottom) and „Snapshots“,
    # each beside another M.
    {:ok, companions} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Begleiter",
        "layout" =>
          ~w(total_value wealth_key_figures snapshots off_target)
          |> Enum.with_index()
          |> Enum.map(fn {kind, i} ->
            %{
              "kind" => kind,
              "size" => "M",
              "col" => 1 + rem(i, 2) * 6,
              "row" => 1 + div(i, 2) * 2,
              "settings" => %{}
            }
          end)
      })

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{
      base_url: "http://localhost:#{port}",
      dashboards: %{
        overview: overview.id,
        pullbacks: pullbacks.id,
        total: total.id,
        medium: medium.id,
        companions: companions.id
      }
    }
  end

  # User story (ADR-0062's amendment of 2026-12-03, point 2; board 03 A):
  # As the operator who reads a row of widgets as the old Overview's strip,
  # I want the tiles of a row to set their title, figure and line on shared
  # lines and their footers on one line,
  # so that the dashboard reads aligned, not „zusammen gebröselt“.
  #
  # Acceptance criteria:
  # - On a fresh „Überblick“ and a fresh „Rücksetzer“, at 1200 x 900,
  #   834 x 1112 and 760 x 580, in Inter and in DejaVu Sans: the tiles that
  #   start on a row share the tops of their title, figure and line within
  #   1 px (a slot compared only between tiles that both draw it); the
  #   tiles that end on a row share the top of their footer within 1 px, a
  #   warning line in a footer included. „Zeile“ is left out.
  # - At 1200 px every S and every M is 2 x 7rem (224 px) tall, within
  #   1 px (the M since Sprint 34 C3: what it draws fits its tile, a row
  #   with no room left out whole, so the row it stands on never grows).
  # - Every S, at every width, the desk's included, draws its short form:
  #   a figure and no list (Sprint 34 C2; the amendment's point 1).
  #
  # User story (ADR-0062's amendment of 2026-12-03, point 3; board 05 of
  # the I63 set; Sprint 34 G2):
  # As the operator who reads a widget at any width,
  # I want what does not fit left out whole, never cut,
  # so that no figure, title, line, link or footer stands half there.
  #
  # Acceptance criteria:
  # - On the five dashboards (a third holds „Gesamtwert“ at M and L, whose
  #   footer note #1358 found clamped at 393 px, a fourth the new M's of
  #   „Datenqualität“, „Fällig“, „Abseits des Ziels“ and „Tops und Flops“,
  #   Sprint 34 C3, a fifth the M's with companions, „Gesamtwert“,
  #   „Kennzahlen“ and „Snapshots“, C4), at the three widths and at
  #   393 x 852, in Inter and in DejaVu Sans: no drawn element inside a
  #   tile, „Zeile“ included, is wider than its box where its overflow is
  #   not visible, held to fewer lines by a line clamp, or ends in „…“ —
  #   unless it stands in a name slot (`[data-name-slot]`).
  # - Every link a tile draws in the window takes its own clicks: the
  #   element at its centre is the link (Sprint 34 C3: the empty wide form
  #   of an S and an M lay over their links on the grid).
  test "the tiles of a row share their title, figure, line and footer lines, and nothing is cut",
       %{
         base_url: base_url,
         dashboards: dashboards
       } do
    result = run!(base_url, dashboards, "walk")
    assert result["ok"] == true, result["error"] || inspect(result)

    for key <- ~w(overview pullbacks total medium companions) do
      measured = result["measured"][key]
      assert length(measured) == 8
      assert Enum.all?(measured, &(&1["tiles"] > 0 and &1["footers"] > 0))
    end
  end

  # User story (the walk's own check):
  # As the maintainer who trusts the walk to hold the shared lines,
  # I want a footer and a title moved off their line and seen caught,
  # so that a check that measures nothing cannot pass for one that does.
  #
  # Acceptance criteria:
  # - One tile's footer drawn 6 px lower: the footers of its row named.
  # - One tile's title drawn 6 px lower: the titles of its row named.
  # - A list put into an S: the S named as drawing a list.
  # - An M's figure drawn 200 px taller (Sprint 34 C3), more than its
  #   body can give: the M named as taller than its two units.
  # - An empty box laid over an M (Sprint 34 C3), as the empty wide form
  #   was: its links named as covered.
  # - „Kennzahlen“ M's last companion moved across the tile's bottom edge
  #   (Sprint 34 C4; #1358's cut IRR): named as cut at its box's edge.
  # - An S's line held to 3rem on one line (Sprint 34 G2): named as cut at
  #   its box's edge; with `text-overflow: ellipsis`, named as cut with an
  #   ellipsis.
  # - A name slot held to 3rem with an ellipsis: not named, its tile's
  #   other texts as whole as before.
  test "the walk fails a footer and a title off their row's line, a list in an S and a cut text",
       %{
         base_url: base_url,
         dashboards: dashboards
       } do
    result = run!(base_url, dashboards, "attack")
    assert result["ok"] == true, inspect(result)

    for {key, words} <- [
          {"footer", "the footers of the tiles"},
          {"title", "the titles of the tiles"},
          {"list", "draws a list"},
          {"tall", "not its two units' 224"},
          {"covered", "is covered by div"},
          {"bottom", "cut at its box's edge"},
          {"cut", "cut at its box's edge"},
          {"ellipsis", "cut with an ellipsis"}
        ] do
      caught = result["caught"][key]
      assert caught["errors"] != [], "#{key}: #{inspect(caught)}"
      assert Enum.any?(caught["errors"], &(&1 =~ words)), inspect(caught)
    end

    name = result["caught"]["name"]
    assert name["named"]["cut"] == true, "the name slot was not cut: #{inspect(name)}"
    assert name["errors"] == [], inspect(name)
  end

  defp run!(base_url, dashboards, mode) do
    {output, status} =
      System.cmd(
        "node",
        [@script, Jason.encode!(%{base_url: base_url, mode: mode, dashboards: dashboards})],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output

    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> Jason.decode!()
  end

  defp seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end
end
