defmodule PortfolixirWeb.Browser.StackedPartsTest do
  # The stacked chart as parts of a whole, measured in a real browser
  # (Sprint 38 K3; board 02 ② „Teile eines Ganzen“, variant A, 45 % with
  # its edge; ADR-0062's amendment of 2026-12-08, point 1; polish list
  # #1358's open line „the stacked chart's values on its bands“).
  # LiveViewTest applies no CSS, so this test boots the endpoint on a free
  # loopback port, seeds the review seed
  # (priv/demo/finding_surfaces_seed.exs), stores a dashboard with
  # „Wertentwicklung nach Kategorien“ (performance XL) and drives Chromium
  # through `stacked_parts.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network: the
  # browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("stacked_parts.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Teile eines Ganzen",
        "layout" => [%{"kind" => "performance", "size" => "XL", "col" => 1, "row" => 1}]
      })

    args = %{base_url: base_url, dashboard_id: dashboard.id, locale: locales()["de"]}
    %{found: run!(@script, args)}
  end

  # User story (board 02 ②; #1358's open line; rules 2, 4 and 5):
  # As the operator reading what my wealth is made of on Wealth's page,
  # I want the stack's values beside the plot at every width, in the
  # interface's type, and each band a wash with its edge in full colour,
  # so that no value's box ever stands on a band and neighbouring bands
  # stay apart while the areas read light.
  #
  # Acceptance criteria (the review seed, /portfolio?level=category, DE,
  # at 1200, 834, 760 and 390 px, in Inter and in DejaVu Sans):
  # - At least two values; no value's box reaches into the plot's area or
  #   leaves the chart; each value at 12 px or more in the page's type.
  # - Every band is a wash of 45 % without a rim, its edge 1.5 px in the
  #   band's own colour at full strength, its swatch in the legend in that
  #   same colour: in the light, in the dark and with the amounts hidden.
  # - Under the pointer, a band that opens its level is a wash of 62 %.
  test "Wealth's stack stands its values beside the plot and draws its bands as washes with edges",
       %{found: found} do
    assert found["wealth"] == []
  end

  # User story (board 02 ② and board 03 „Wertentwicklung nach
  # Kategorien“ XL; #1358's open line):
  # As the operator reading „Wertentwicklung nach Kategorien“ on a
  # dashboard,
  # I want its values beside the plot and its bands washes with their
  # edges, at every width the tile is drawn wide,
  # so that the tile reads in the one chart language.
  #
  # Acceptance criteria (the same, on a dashboard with the XL tile, at
  # 1200, 834 and 760 px).
  test "the XL tile stands its values beside the plot and draws its bands as washes with edges",
       %{found: found} do
    assert found["dashboard"] == []
  end
end
