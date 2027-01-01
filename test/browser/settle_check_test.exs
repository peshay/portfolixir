defmodule PortfolixirWeb.Browser.SettleCheckTest do
  # The walks' wait (the Sprint 28 closing act, browser job; one helper,
  # test/browser/settle.js, for every walk since Sprint 29 M2): the privacy
  # walk's `settle/2` waited at most 8 s for a page's busy marks
  # to go and then went on silently, so on CI's slower runner the walk read
  # Wealth's stacked chart before its bands had landed and left the page
  # while the bands' task was mid-query; the killed task took the test's
  # one shared database connection with it, and every later page answered
  # 500 (DBConnection.OwnershipError). The wait is checked here on pages
  # the browser draws itself, through `settle_check.js`, with no
  # server and no database.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  use ExUnit.Case, async: true

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("settle_check.js", __DIR__)

  # One run of the script answers every case.
  setup_all do
    {output, status} = System.cmd("node", [@script], stderr_to_stdout: true)
    assert status == 0, "the browser run failed:\n" <> output

    result = output |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()
    refute result["error"], "the browser run failed: #{result["error"]}"
    {:ok, result: result}
  end

  # User story (the Sprint 28 closing act, browser job):
  # As the owner who trusts the privacy walk instead of reading every page,
  # I want the walk to read a page only once every load it started has
  # landed, and to fail on a page whose loads never land,
  # so that a green walk has read every figure and has killed no load
  # mid-query.
  #
  # Acceptance criteria:
  # - A page whose busy mark never goes is answered as connected and not
  #   settled, naming what it still waits for, once the wait's time is up.
  # - A load that starts a moment after the first one landed (as a dashboard's
  #   remembered period asks for one once the page is connected) is waited
  #   for too: the wait returns only after it has landed.
  # - Neither the walk nor the page can see a load the server is still about to
  #   start, so the wait asks the server until it twice in a row has nothing
  #   more to say: a load that starts with its third answer, the first a change
  #   of the page and the second none, is waited for. The question changes
  #   nothing on the server.
  # - A page that never connects is answered at once as not connected and
  #   is not waited on for its loads.
  test "the walk's wait answers when every load has landed, and names a page that never settles",
       %{result: result} do
    stuck = result["stuck"]

    assert match?(%{"connected" => true, "settled" => false}, stuck["answer"]),
           "a page that never settles is not named: #{inspect(stuck)}"

    assert Enum.any?(stuck["answer"]["pending"], &(&1 =~ "stuck-load")),
           "the wait does not name what the page still waits for: #{inspect(stuck)}"

    second = result["second"]

    assert match?(%{"connected" => true, "settled" => true}, second["answer"]) and
             second["landed"] == true,
           "the wait returned before the second load landed: #{inspect(second)}"

    asked = result["asked"]

    assert match?(%{"connected" => true, "settled" => true}, asked["answer"]) and
             asked["landed"] == true,
           "the wait returned before the server had answered all: #{inspect(asked)}"

    assert asked["first"] == ["cids_will_destroy", %{"cids" => []}]

    unconnected = result["unconnected"]

    assert match?(%{"connected" => false}, unconnected["answer"]) and unconnected["ms"] < 5000,
           "a page that never connects is waited on: #{inspect(unconnected)}"
  end

  # User story (Sprint 29 M2, the Sprint 28 retrospective's carry-forward 1):
  # As the owner whose CI browser job failed three times for a walk that
  # left a page mid-load,
  # I want every way out of a page to wait for the page's loads,
  # so that no walk kills a load mid-query and takes the shared database
  # connection with it.
  #
  # Acceptance criteria:
  # - A click on a link on a live page (one with the LiveView client) is
  #   made only once the page's load has landed.
  # - On a live page whose load never lands the way out fails, naming what
  #   it waits for, and the click is not made; a second way out while it is
  #   still busy fails at once, and one after its load landed goes.
  # - A page without the LiveView client (a blank page, an error page, a
  #   page the walk drew) is left at once: nothing on the server to stop.
  test "a walk leaves a live page only once its loads have landed", %{result: result} do
    assert result["leaving"]["landed"] == true,
           "the click was made before the page's load landed: #{inspect(result["leaving"])}"

    stuck = result["stuckLeave"]

    assert match?(%{"failed" => true, "clicked" => false}, stuck) and
             stuck["message"] =~ "stuck-load",
           "a page whose load never lands was left: #{inspect(stuck)}"

    again = result["stuckAgain"]

    assert match?(%{"failed" => true}, again) and again["ms"] < 1000,
           "a page the wait gave up on was waited on again, or left: #{inspect(again)}"

    assert result["landedLate"] == true,
           "a page whose load landed late was not left: #{inspect(result["landedLate"])}"

    assert result["withoutClient"]["ms"] < 1000,
           "a page without the LiveView client was waited on: #{inspect(result["withoutClient"])}"
  end

  # User story (Sprint 45, the line of a page without its connection):
  # As the owner whose browser job failed for loads killed mid-query,
  # I want a walk to take a page's connection away only through the shared
  # wait,
  # so that a walk of a lost connection, which stops the page's LiveView as
  # leaving it does, kills no load either.
  #
  # Acceptance criteria:
  # - The page's sockets are closed only once its load has landed, and no new
  #   one is let through from then on.
  # - The page is not taken for one being left: a way out past the helper
  #   after the loss would still fail the walk.
  test "a walk takes a page's connection only once its loads have landed", %{result: result} do
    assert result["lost"] == %{
             "landed" => true,
             "shut" => true,
             "kept" => 0,
             "marked" => false
           }
  end

  # User story (Sprint 29 M2):
  # As the owner whose browser job failed for a page left mid-load,
  # I want a walk to fail when it leaves a live page past the shared wait,
  # however its source writes the click,
  # so that no walk has to be read for the way it names a link.
  #
  # Acceptance criteria:
  # - A live page left for another document or for another LiveView fails the
  #   walk at its end, naming the page: by a link held in a variable, one
  #   clicked over several lines or by the keyboard, by a button, by a redirect
  #   LiveView announces, and by a second one after a followed first.
  # - A page left through the helper, and a patch of a page, fail nothing.
  test "a walk that leaves a live page past the wait fails at its end", %{result: result} do
    ways = result["ways"]
    other = "left /a for another document without follow() or visit()"
    live = "left /a for /b without follow() or visit()"

    assert ways == %{
             "heldLink" => other,
             "linkOverLines" => other,
             "keyboard" => other,
             "button" => other,
             "liveRedirect" => live,
             "secondRedirect" => live,
             "followedLink" => "left",
             "visited" => "left",
             "patch" => "left"
           }
  end
end
