defmodule PortfolixirWeb.Browser.StackedPartsTest do
  # The stacked chart as parts of a whole, measured in a real browser
  # (Sprint 38 K3; board 02 ② „Teile eines Ganzen“, variant A, 45 % with
  # its edge; ADR-0062's amendment of 2026-12-08, point 1; polish list
  # #1358's open line „the stacked chart's values on its bands“).
  # LiveViewTest applies no CSS, so this test boots the endpoint on a free
  # loopback port, seeds the review seed
  # (priv/demo/finding_surfaces_seed.exs), stores a dashboard per case and
  # drives Chromium through `stacked_parts.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network: the
  # browser talks to 127.0.0.1.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 5]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("stacked_parts.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    dashboards =
      for {name, size, kept} <- [
            {"section", "row", %{"mode" => "value", "level" => "category"}},
            {"lines", "row", %{"mode" => "ttwror", "level" => "category"}},
            {"tile", "XL", %{}}
          ],
          into: %{},
          do: {name, dashboard!(name, [item("performance", size, 1, 1, kept)]).id}

    args = %{base_url: base_url, dashboards: dashboards, locale: locales()["de"]}
    %{found: run!(@script, args)}
  end

  # User story (board 02 ②; #1358's open line; rules 2, 4 and 5):
  # As the operator reading what my wealth is made of in the section
  # „Wertentwicklung“,
  # I want the stack's values beside the plot at every width, in the
  # interface's type, and each band a wash with its edge in full colour,
  # so that no value's box ever stands on a band and neighbouring bands
  # stay apart while the areas read light.
  #
  # Acceptance criteria (the review seed, the section kept at „Wert“ and
  # „Kategorien“, DE, at 1200, 834, 760 and 390 px, in Inter and in DejaVu
  # Sans):
  # - At least two values; no value's box reaches into the plot's area, onto
  #   another value or out of the chart; each value at 12 px or more in the
  #   page's type.
  # - Every band is a wash of 45 % without a rim, its edge 1.5 px in the
  #   band's own colour at full strength, its swatch in the legend in that
  #   same colour: in the light, in the dark and with the amounts hidden.
  # - Under the pointer, a band that opens its level is a wash of 62 %.
  test "the section's stack stands its values beside the plot and draws its bands as washes with edges",
       %{found: found} do
    assert found["section"] == []
  end

  # User story (#1620; rules 4, 5 and 8):
  # As the operator comparing my categories' returns on a phone,
  # I want the lines' values beside their plot, apart from each other,
  # so that I can read at which height a line runs.
  #
  # Acceptance criteria (the section kept at „% (TTWROR)“ and „Kategorien“,
  # at the same widths and in the same fonts): the values stand as the
  # stack's do.
  test "the section's lines stand their values beside the plot, none on another",
       %{found: found} do
    assert found["lines"] == []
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
    assert found["tile"] == []
  end
end
