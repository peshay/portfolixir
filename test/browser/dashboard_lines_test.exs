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
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, keep_derived!: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Knowledge.Events
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("dashboard_lines.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 600_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    long_named_events!()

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
    # each beside another M; since Sprint 39 R3 „Kennzahlen des
    # Portfolios“, its volatility leading, beside „Snapshots“.
    {:ok, companions} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Begleiter",
        "layout" =>
          ~w(total_value wealth_key_figures snapshots key_figures off_target)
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

    # The period of one day, whose money-weighted return is a dash with its
    # reason: the words must fit every size that draws it (on a line of their
    # own they raised the M's to 236 px).
    {:ok, one_day} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Ein Tag",
        "layout" =>
          ([{"total_value", "M"}, {"wealth_key_figures", "M"}] ++
             [{"total_value", "L"}, {"performance", "L"}])
          |> Enum.with_index()
          |> Enum.map(fn {{kind, size}, i} ->
            %{
              "kind" => kind,
              "size" => size,
              "col" => 1 + rem(i, 2) * 6,
              "row" => 1 + div(i, 2) * 2,
              "settings" => %{"period" => "1d"}
            }
          end)
      })

    keep_derived!()

    dashboards = %{
      overview: overview.id,
      pullbacks: pullbacks.id,
      total: total.id,
      medium: medium.id,
      companions: companions.id,
      one_day: one_day.id
    }

    %{found: run!(@script, %{base_url: base_url, dashboards: dashboards})}
  end

  # User story (ADR-0062's amendment of 2026-12-03, point 2; board 03 A):
  # As the operator who reads a row of widgets as the old Overview's strip,
  # I want the tiles of a row to set their title, figure and line on shared
  # lines and their footers on one line,
  # so that the dashboard reads aligned, not „zusammen gebröselt“.
  #
  # Acceptance criteria:
  # - On a fresh „Überblick“ and a fresh „Rücksetzer“, at 1200 x 900,
  #   834 x 1112, 760 x 580, 951 x 537 (a dashboard of 683 px beside the
  #   sidebar) and 694 x 900 (660 px, where the grid begins), in Inter and in DejaVu Sans: the tiles that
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
  #   „Kennzahlen“ and „Snapshots“, C4, and „Kennzahlen des Portfolios“,
  #   Sprint 39 R3), at those windows and at
  #   393 x 852, in Inter and in DejaVu Sans: no drawn element inside a
  #   tile, „Zeile“ included, is wider than its box where its overflow is
  #   not visible, held to fewer lines by a line clamp, or ends in „…“ —
  #   unless it stands in a name slot (`[data-name-slot]`).
  # - Every link a tile draws in the window takes its own clicks: the
  #   element at its centre is the link (Sprint 34 C3: the empty wide form
  #   of an S and an M lay over their links on the grid).
  #
  # User story (the S34 closing act: correctness lens, finding 2; design
  # critic, finding 7):
  # As the operator whose catalogue holds a security with a long name, due
  # soon,
  # I want its name on one line, „Fällig“ M to name every date its list
  # holds, and a footer's texts on one baseline,
  # so that one name does not raise a row, „+n weitere“ counts what is not
  # shown, and a footer reads as one line.
  #
  # Acceptance criteria:
  # - The walk's seed adds a security with a 61-character name, due five
  #   times in the next days, first of all.
  # - On the grid, a name in an S's or an M's line or companions' slot
  #   stands on one line (until the closing act it wrapped at 834 and
  #   760 px, and at 1200 px „Fällig“ M left out one of its three dates).
  # - „Fällig“ M leaves none of its list's dates out.
  # - The texts on one line of a footer share their bottom within 1 px, at
  #   every width (until the closing act the scope stood 4.2 px above the
  #   link in Inter, 5.2 px in DejaVu Sans).
  test "the tiles of a row share their title, figure, line and footer lines, and nothing is cut",
       %{found: found} do
    assert found["errors"] == []

    for key <- ~w(overview pullbacks total medium companions one_day) do
      measured = found["measured"][key]
      assert length(measured) == 12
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
  # - The S34 closing act: „Fällig“ M's name let wrap, named as wrapping;
  #   its rows made too tall for its list, named as leaving dates out; the
  #   scope's first part emptied again, its footers named as apart.
  test "the walk fails a footer and a title off their row's line, a list in an S and a cut text",
       %{found: found} do
    for {key, words} <- [
          {"footer", "the footers of the tiles"},
          {"title", "the titles of the tiles"},
          {"list", "draws a list"},
          {"tall", "not its two units' 224"},
          {"covered", "is covered by div"},
          {"bottom", "cut at its box's edge"},
          {"cut", "cut at its box's edge"},
          {"ellipsis", "cut with an ellipsis"},
          {"wrap", "wraps over"},
          {"leftout", "leaves out"},
          {"baseline", "apart on one line"}
        ] do
      caught = found["caught"][key]
      assert caught["errors"] != [], "#{key}: #{inspect(caught)}"
      assert Enum.any?(caught["errors"], &(&1 =~ words)), inspect(caught)
    end

    name = found["caught"]["name"]
    assert name["shifted"], "the name slot was not cut: #{inspect(name)}"
    assert name["errors"] == [], inspect(name)
  end

  # The S34 closing act (correctness lens, finding 2): a security whose
  # name is 61 characters, due five times in the next days, first of all,
  # so „Fällig“ names it in its S's and its M's line and its M's list.
  defp long_named_events! do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Synthetic Global Developed Markets Sustainable Equity ETF Acc",
        currency_code: "EUR"
      })

    today = Clock.today()

    for day <- [1, 2, 3, 4, 6] do
      {:ok, _event} =
        Events.create_event(Actor.owner_ui(), %{
          security_id: security.id,
          kind: "earnings",
          timing: "exact",
          source_quality: "primary",
          date: Date.add(today, day)
        })
    end
  end
end
