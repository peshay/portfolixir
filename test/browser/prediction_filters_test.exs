defmodule PortfolixirWeb.Browser.PredictionFiltersTest do
  # The chips of „Kalibrierung“ and „Alle Prognosen“ pressed in a real
  # browser (Sprint 42 closing act, lens 2 F1), through
  # `prediction_filters.js` with Playwright, on the review seed
  # (priv/demo/finding_surfaces_seed.exs: two open predictions on one
  # security, one the operator's, one an agent's with a model), the
  # starters stored as the boot stores them
  # (`Portfolixir.Dashboards.Starters.seed/0`).
  #
  # Why a browser: the chips sent their choice as `phx-value-value`, which
  # LiveView's client overwrites with the button's own DOM value, the empty
  # string, so every chip pressed „Alle“; `render_click` reads the markup
  # and passed (test/invariants/phx_value_value_test.exs now refuses the
  # key in every form, this walk pins what the operator sees).
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  #
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Repo

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("prediction_filters.js", __DIR__)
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

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", dashboard: predictions_starter!()}
  end

  # User story (S42 closing act, lens 2 F1):
  # As the operator who narrows the predictions on the starter „Prognosen“,
  # I want each chip I press to filter what the widget shows,
  # so that the dashboard's filters do what the page's do.
  #
  # Acceptance criteria:
  # - In „Alle Prognosen“, „Aufgelöst“ is pressed and leaves no row (both
  #   seeded predictions are open), „Alle“ brings both back, „Agent“ is
  #   pressed and leaves one row.
  # - In „Kalibrierung“, „Agent“ is pressed and its counts line says one
  #   open prediction, where it said two.
  # - The check's attack: a chip that stays unpressed, or rows that do not
  #   narrow, is named; three hidden copies of a row change no count.
  test "the chips of „Kalibrierung“ and „Alle Prognosen“ filter in a browser", %{
    base_url: base_url,
    dashboard: dashboard
  } do
    result = run!(base_url, dashboard)
    assert result["ok"] == true, result["error"] || inspect(result)

    assert result["start"]["rows"] == 2, inspect(result["start"])
    assert open_count(result["start"]["summary"]) == 2, inspect(result["start"])
    assert problems(result["steps"]) == [], inspect(result["steps"])

    # The walk counts only rows a reader sees.
    assert %{"planted" => 3, "before" => same, "after" => same} = result["attack"]

    # The check's own attack: a chip whose event arrived blank stays
    # unpressed and narrows nothing; each is named.
    blank =
      Enum.map(result["steps"], fn step ->
        %{step | "pressed" => "false", "rows" => 2, "summary" => result["start"]["summary"]}
      end)

    assert {:pressed, "list status resolved"} in problems(blank)
    assert {:narrowed, "list author agent"} in problems(blank)
    assert {:narrowed, "calibration author agent"} in problems(blank)

    assert_one_button!(result["phone"])
  end

  # User story (Sprint 46 G7; ADR-0062's third amendment of 2027-01-01):
  # As the operator reading „Alle Prognosen“ on a phone,
  # I want one button in place of three rows of chips,
  # so that the calls stand on the first screen.
  #
  # Acceptance criteria:
  # - In a wide window the chips stand as they did and no button.
  # - In a phone's window the button stands alone; pressed, every chip stands
  #   under it; a pressed chip narrows the list, leaves the chips open and is
  #   counted on the button; pressed again, the chips go and the list stays
  #   narrowed.
  defp assert_one_button!(looks) do
    assert [%{"name" => "wide", "of" => all} | _phone] = looks
    assert all > 4

    assert for(look <- looks, do: Map.drop(look, ["of"])) == [
             look("wide", nil, "false", all, 2),
             look("phone", "Filter", "false", 0, 2),
             look("phone, pressed", "Filter", "true", all, 2),
             look("phone, resolved", "Filter 1", "true", all, 0),
             look("phone, folded", "Filter 1", "false", 0, 0)
           ]
  end

  defp look(name, toggle, expanded, chips, rows),
    do: %{
      "name" => name,
      "toggle" => toggle,
      "expanded" => expanded,
      "chips" => chips,
      "rows" => rows
    }

  # What each step expects: its chip pressed, and the rows or the open
  # count it leaves.
  @expected %{
    "list status resolved" => {:rows, 0},
    "list status all" => {:rows, 2},
    "list author agent" => {:rows, 1},
    "calibration author agent" => {:open, 1}
  }

  defp problems(steps) do
    names = Enum.map(steps, & &1["name"])
    missing = for name <- Map.keys(@expected), name not in names, do: {:missing, name}

    pressed = for step <- steps, step["pressed"] != "true", do: {:pressed, step["name"]}

    narrowed =
      for step <- steps,
          {what, count} = Map.fetch!(@expected, step["name"]),
          shown(what, step) != count,
          do: {:narrowed, step["name"]}

    missing ++ pressed ++ narrowed
  end

  defp shown(:rows, step), do: step["rows"]
  defp shown(:open, step), do: open_count(step["summary"])

  # „0 aufgelöst · 2 offen · 0 nicht aufgelöst“: the second figure.
  defp open_count(summary) when is_binary(summary) do
    case Regex.scan(~r/\d+/, summary) do
      [_resolved, [open] | _rest] -> String.to_integer(open)
      _other -> nil
    end
  end

  defp open_count(_summary), do: nil

  defp run!(base_url, dashboard) do
    {output, status} =
      System.cmd("node", [@script, Jason.encode!(%{base_url: base_url, id: dashboard.id})],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output

    output
    |> String.split("\n", trim: true)
    |> List.last()
    |> Jason.decode!()
  end

  # The starters as the boot stores them; „Prognosen“ is the copy of the
  # template „predictions“.
  defp predictions_starter! do
    {:ok, %{stored: stored}} = Starters.seed()
    assert "predictions" in stored
    Enum.find(Dashboards.list_dashboards(), &(&1.template_key == "predictions"))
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
