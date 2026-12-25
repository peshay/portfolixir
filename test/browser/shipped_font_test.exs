defmodule PortfolixirWeb.Browser.ShippedFontTest do
  # The app's own Inter, in a real browser (Sprint 30 F1, #1221; plan D-4
  # and D-1 criterion 1, board ux-design-2026-11-15-sprint30/03). Until F1
  # `--font-sans` named Inter but no font file shipped, so a device without
  # Inter drew every page in its own sans and every width floor depended on
  # it. LiveViewTest loads no font and runs no layout, so this test boots
  # the endpoint on a free loopback port and drives Chromium through
  # `shipped_font.js` with Playwright.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds (none: an empty
  # instance). No external network: the browser talks to 127.0.0.1, and the
  # test asserts that no request leaves for another origin.
  use PortfolixirWeb.ConnCase, async: false

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("shipped_font.js", __DIR__)

  # The characters each subset's files are for, as the browser writes a
  # range. They belong to the files that
  # test/portfolixir_web/plugs/shipped_font_test.exs pins: a letter left out
  # draws in the fallback, though the file holds it.
  @characters %{
    "latin" =>
      "U+0-FF, U+131, U+152-153, U+2BB-2BC, U+2C6, U+2DA, U+2DC, U+304, U+308, U+329, " <>
        "U+2000-206F, U+20AC, U+2122, U+2191, U+2193, U+2212, U+2215, U+FEFF, U+FFFD",
    "latin-ext" =>
      "U+100-2BA, U+2BD-2C5, U+2C7-2CC, U+2CE-2D7, U+2DD-2FF, U+304, U+308, U+329, " <>
        "U+1D00-1DBF, U+1E00-1E9F, U+1EF2-1EFF, U+2020, U+20A0-20AB, U+20AD-20C0, U+2113, " <>
        "U+2C60-2C7F, U+A720-A7FF"
  }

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
    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}"}
  end

  # User story (Sprint 30 F1, #1221):
  # As an operator on a device without Inter installed,
  # I want every page to draw in the app's own Inter, and to come up in the
  # fallback when the font file cannot load,
  # so that the pages read as they were measured, and a missing font never
  # costs me a working page.
  #
  # Acceptance criteria:
  # - The Overview loads Inter from the app's own /fonts/ (the latin face,
  #   loaded), the walks' font check passes, and no request leaves the
  #   app's origin.
  # - With every request under /fonts/ refused, the page connects, its text
  #   draws in the stack after Inter (the same width as that stack), the
  #   Inter faces stand at `error`, and the walks' font check refuses the
  #   page: a walk never measures the fallback as Inter.
  # - The check refuses a page whose Inter comes from `local()`, one that
  #   declares no Inter face, and one whose face names a file the app does
  #   not serve; it passes the app's own faces drawn on a walk's page.
  # - Each of the four faces draws in every weight from 100 to 900 and never
  #   hides text while its file loads (`swap`), covers every character its
  #   subset is for and no other, and a letter fetches the one file that
  #   covers it, in its style.
  test "the page draws in its own Inter, and in the fallback, connected, when the font is blocked",
       %{base_url: base_url} do
    {output, status} = System.cmd("node", [@script, base_url], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    assert result["ok"] == true, output

    own = result["own"]
    assert own["check"] == nil, output
    assert own["font"]["loaded"] == true, output
    assert "/fonts/inter-latin-wght-normal.woff2" in own["font"]["fetched"], output
    assert own["foreign"] == [], output

    blocked = result["blocked"]
    assert blocked["connected"] == true, output
    assert blocked["heading"] == true, output
    assert "/fonts/inter-latin-wght-normal.woff2" in blocked["blocked"], output
    assert blocked["font"]["loaded"] == false, output
    refute "loaded" in blocked["font"]["faces"], output
    assert "error" in blocked["font"]["faces"], output
    assert blocked["widths"]["own"] == blocked["widths"]["rest"], output
    assert blocked["check"] =~ "did not load it: no Inter face loaded", output

    faces =
      for {style, letter, subset} <- [
            {"normal", "a", "latin"},
            {"normal", "ő", "latin-ext"},
            {"italic", "a", "latin"},
            {"italic", "ő", "latin-ext"}
          ],
          do: %{
            "style" => style,
            "letter" => letter,
            "faces" => ["#{style}; 100 900; swap; loaded"],
            "characters" => [@characters[subset]],
            "fetched" => ["/fonts/inter-#{subset}-wght-#{style}.woff2"]
          }

    assert result["faces"] == faces

    attacks = result["attacks"]
    assert attacks["own"] == nil, output
    assert attacks["local"] =~ "loads from elsewhere than /fonts/", output
    assert attacks["none"] =~ "declares no @font-face for Inter", output
    assert attacks["missing"] =~ "no Inter face loaded", output
  end
end
