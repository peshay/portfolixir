defmodule PortfolixirWeb.Browser.PlanCashRowTest do
  # The plan section's row „Cash-Ziel der Ansicht“ on Classifications, in a
  # real browser, at 1200, 901 and 390 px, in Inter and in DejaVu Sans, on
  # the German page, under a view with a long name (Sprint 37 L1, #1531;
  # board ux-design-2026-12-05-sprint37, 01 variant A; Sprint 34's process
  # finding 1: the walk seeds a long name). LiveViewTest lays nothing out,
  # so this test boots the endpoint on a free loopback port and measures
  # the section in Chromium through `plan_cash_row.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.WorldFixtures, only: [base_world: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets
  alias PortfolixirWeb.PreferenceCookieHelpers

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("plan_cash_row.js", __DIR__)

  # A long view name with one long compound word in it.
  @view_name "Langfristige Altersvorsorgerücklagen beider Depots und des Tagesgelds"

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

  # The board's example under a long-named view: tree „Strategie“ with Core
  # 60 %, Satellite blank over Sat eins 20 % and Sat zwei 15 %, „Plan 2025“
  # archived beside the active „Plan 2026“, and a cash target of 5 %. The
  # tree „Regionen“ has no plan in that view.
  defp seed do
    world = base_world()
    owner = Actor.owner_ui()
    {:ok, view} = Buckets.create_view(owner, %{name: @view_name})

    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategie"})

    category = fn tree, name, parent ->
      {:ok, category} =
        Classifications.create_category(owner, %{
          classification_id: tree.id,
          name: name,
          parent_id: parent
        })

      category
    end

    core = category.(tree, "Core", nil)
    satellite = category.(tree, "Satellite", nil)
    one = category.(tree, "Sat eins", satellite.id)
    two = category.(tree, "Sat zwei", satellite.id)

    {:ok, _} =
      Targets.set_targets(
        owner,
        world.portfolio.id,
        tree.id,
        [
          %{category_id: core.id, target_weight: "0.6"},
          %{category_id: one.id, target_weight: "0.2"},
          %{category_id: two.id, target_weight: "0.15"}
        ],
        view: view.id
      )

    [first] = Targets.list_plans(world.portfolio.id, classification_id: tree.id, view: view.id)
    {:ok, archived} = Targets.rename_plan(owner, first.id, "Plan 2025")
    {:ok, next} = Targets.duplicate_plan(owner, archived.id, %{name: "Plan 2026"})
    {:ok, _} = Targets.activate_plan(owner, next.id)
    :ok = Targets.set_cash_target(owner, world.portfolio.id, "0.05", view: view.id)

    {:ok, regions} = Classifications.create_classification(owner, %{name: "Regionen"})
    _europe = category.(regions, "Europa", nil)

    %{view: view, tree: tree, regions: regions, archived: archived}
  end

  # User story (#1531; board 01 A with a plan, without one, on an archived
  # version and at 390 px):
  # As the operator steering a view's cash share, at my desk and on my
  # phone, in the app's Inter or in a fallback font,
  # I want the row „Cash-Ziel der Ansicht“ to stand whole in the plan
  # section's head in every state of the section, and to save with Enter
  # without losing my place,
  # so that the figure that steers every tree of the view is readable and
  # changeable where I look for it, under a long view name too.
  #
  # Acceptance criteria, in Inter and in DejaVu Sans, on the German page:
  # - With a plan, on an archived version and without a plan, at 1200, 901
  #   and 390 px: the page never scrolls sideways; the row, the section's
  #   head with the long view name and the empty state's sentence stay
  #   inside the section; no part of the row leaves it or overlaps another.
  # - Above 720 px label, field and save share a line, the note under
  #   them; at 390 px the label stands above the field and its save, which
  #   share a line.
  # - The note stands at most 10 px under the control line; at 390 px,
  #   under the phone's coarse pointer, the field is at least 44 px high
  #   and centred on its save within 1 px (S37 closing act).
  # - The plan's table fits its frame at each width, the archived version
  #   included (#1329), and shows the cash target as a row without a field
  #   and the Σ row with both parts.
  # - On the archived version the plan's fields are disabled and the row's
  #   are not; the two saves differ by name.
  # - A click on the label reaches the field; a figure and Enter save it,
  #   the answer names it, the table's row and the Σ follow, and the focus
  #   stays in the field; a blank field and Enter clear it.
  test "the cash row in the three states at 1200, 901 and 390 px, in both fonts",
       %{base_url: base_url} do
    %{view: view, tree: tree, regions: regions, archived: archived} = seed()

    locale =
      "portfolixir_locale"
      |> PreferenceCookieHelpers.cookie_pair("de")
      |> String.split("=", parts: 2)
      |> List.last()

    args =
      Jason.encode!(%{
        locale: locale,
        view: @view_name,
        planned: "#{base_url}/classifications/#{tree.id}?view=#{view.id}",
        unplanned: "#{base_url}/classifications/#{regions.id}?view=#{view.id}",
        archived: archived.id
      })

    {output, status} = System.cmd("node", [@script, args], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result["ok"] == true, result["error"] || inspect(result)
  end
end
