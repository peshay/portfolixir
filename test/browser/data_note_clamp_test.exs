defmodule PortfolixirWeb.Browser.DataNoteClampTest do
  # The data notes of the pages with a form in a real browser: where a note is
  # cut and what its "more" does (I1, #1351). LiveViewTest applies no CSS and
  # runs no client script, so this test boots the endpoint on a free loopback
  # port and drives Chromium through `data_note_clamp.js` with Playwright, on
  # the review seed (priv/demo/finding_surfaces_seed.exs). In a widget a note is
  # never cut (issue 1358; the dashboards' walks measure it there).
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network: the
  # browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import PortfolixirWeb.BrowserWalk, only: [locales: 0, run!: 2, serve!: 0]
  import PortfolixirWeb.ReviewSeedBoard, only: [load_seed!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Snapshots

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("data_note_clamp.js", __DIR__)

  # User story (I1, #1351; board ux-design-2026-11-01-sprint22/01-i1 ③, pick
  # Q1):
  # As the operator reading a page's data notes,
  # I want each note cut to two lines with "more" where it is cut, and what
  # fixes it still in view,
  # so that the notes do not fill the page while what they count stays
  # visible.
  #
  # Acceptance criteria (the review seed; the notes of a classification, of a
  # tax statement and of a snapshot's comparison):
  # - A note shows at most two lines at 1200 px and three at 390 px; one that
  #   holds more says "more" in its own ink, one that does not says nothing;
  #   the lines beyond are not drawn over what stands below.
  #   What fixes it stands below the text.
  # - "more" shows the text whole and becomes "less", which cuts it again.
  # - A note is measured anew when its box narrows; one left open stays open
  #   when the server redraws it.
  test "a data note is cut where it is long, and says so" do
    base_url = serve!()
    load_seed!()
    [seeded] = Snapshots.list_snapshots()

    {:ok, second} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Second",
        as_of: Date.add(Clock.today(), -30)
      })

    [%{id: tree} | _] = Classifications.list_classifications()

    args = %{
      base_url: base_url,
      locales: locales(),
      paths: %{
        snapshots: "/snapshots?snapshot=#{second.id}",
        tax: "/tax",
        classification: "/classifications/#{tree}"
      },
      other: "a[href='/snapshots?snapshot=#{seeded.id}']"
    }

    assert run!(@script, args) == %{"errors" => []}
  end
end
