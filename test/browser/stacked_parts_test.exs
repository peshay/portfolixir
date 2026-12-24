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
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.PreferenceCookieHelpers

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("stacked_parts.js", __DIR__)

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
    seed!()

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{
        "name" => "Teile eines Ganzen",
        "layout" => [%{"kind" => "performance", "size" => "XL", "col" => 1, "row" => 1}]
      })

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", dashboard_id: dashboard.id}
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
       %{base_url: base_url, dashboard_id: id} do
    {result, output} = run!("wealth", base_url, id)
    assert result == %{"ok" => true}, output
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
       %{base_url: base_url, dashboard_id: id} do
    {result, output} = run!("dashboard", base_url, id)
    assert result == %{"ok" => true}, output
  end

  defp run!(case_name, base_url, dashboard_id) do
    locale =
      "portfolixir_locale"
      |> PreferenceCookieHelpers.cookie_pair("de")
      |> String.split("=", parts: 2)
      |> List.last()

    argument =
      Jason.encode!(%{
        base_url: base_url,
        case: case_name,
        dashboard_id: dashboard_id,
        locale: locale
      })

    {output, status} = System.cmd("node", [@script, argument], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    {result, output}
  end

  defp seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      ExUnit.CaptureIO.capture_io(fn -> Code.eval_file("priv/demo/finding_surfaces_seed.exs") end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end
end
