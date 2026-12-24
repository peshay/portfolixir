defmodule PortfolixirWeb.Browser.TouchAndFocusTest do
  # How large a control's target is, how the focus is drawn and what the
  # sticky top bar leaves in view, measured in a real browser. LiveViewTest
  # applies no CSS and runs no client script, so the file boots the endpoint
  # once on the review seed and opens each page once in Chromium through
  # `touch_and_focus.js` with Playwright; each case reads its own findings.
  # What the pages say is the live tests'.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.NewsFixtures, only: [aggregator_item!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      put_quotes!: 2,
      split!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias PortfolixirWeb.PreferenceCookieHelpers
  alias PortfolixirWeb.ReviewSeedBoard
  alias PortfolixirWeb.TemplateTree

  @moduletag :browser
  @moduletag timeout: 240_000

  @script Path.expand("touch_and_focus.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 240_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    results = focusable_results()
    args = %{base_url: base_url, locale: locale(), ids: world!(), results: results}

    %{found: run!(@script, args), results: length(results)}
  end

  # User story (UX-DR6; #1013, #1033, #1062, #1085, #1164, FR-55; boards
  # 06-touch-focus and 07-floor):
  # As the operator on a phone or a tablet,
  # I want every control to answer a tap within 44 px,
  # so that I hit it with a thumb, and the text around it does not make room
  # for it.
  #
  # Acceptance criteria:
  # - On a touch screen at least 44 x 44 px answer a tap at an icon button, a
  #   chart's range, a chip's plus and cross, an ⓘ and a result's cross, and
  #   44 px of height at a word: a chart's switch, a rule's name, the views'
  #   link, the version, the remedy inside a note, a bond's, a help line, a
  #   warning or a refusal. No neighbour answers inside the box drawn.
  # - Where the control stands in a sentence, the line keeps its height; an
  #   ⓘ keeps its 28 px picture; the chart's eight ranges stand on one line
  #   at 390 px, a switch's words in its middle, a chip's cross fills the
  #   chip's end.
  # - With a mouse an icon button is 30 x 30 px, a chip's plus 22 x 22, a
  #   result's cross 22.4 x 16. Beside a title of several lines a dialog's
  #   close button keeps its size and 8 px.
  test "a thumb hits every control, and a mouse sees it at its size", %{found: found} do
    assert found["touch"] == []
    assert found["rows"]["touch"] == 58
  end

  # User story (UX-DR6, DESIGN.md → Buttons and inputs):
  # As the operator on a phone or a tablet,
  # I want no control smaller than the thumb that taps it,
  # so that a rule written for one place takes nothing from its target there.
  #
  # Acceptance criteria:
  # - On every page this walk opens on a touch screen, in the filters' sheet and
  #   in the split's dialog 44 px of height answer a tap at each button,
  #   disclosure, choice and tick, and 44 px of width where it shows no word.
  # - The ones that are smaller today are listed in the walk; one that has its
  #   44 px again is refused there.
  test "no control of a touch screen is smaller than a thumb", %{found: found} do
    assert found["sized"] == []
    assert found["rows"]["sized"] == 15
  end

  # User story (#1062; the review of Sprint 19 U5):
  # As the operator on a phone held sideways,
  # I want a row's menu beside the control that opened it and all of it
  # within reach,
  # so that the taller items do not push the last one off the screen.
  #
  # Acceptance criteria (a window 400 px high, a row at its top and its foot
  # and on either side of its middle):
  # - The menu leaves its kebab free and keeps 8 px from the window's edges.
  # - Its items are 44 px tall, and the last one can be scrolled into it.
  test "a row's menu never covers its kebab and stays within reach", %{found: found} do
    assert found["menu"] == []
    assert found["rows"]["menu"] == 4
  end

  # User story (DESIGN.md → Colors; #912, #1033, #1062, #1085, #1166, I23,
  # D4 and the closing acts of Sprints 15, 21, 28 and 42):
  # As the operator moving by keyboard,
  # I want every control and every heading or result that takes the focus to
  # draw one ring,
  # so that I see where I am, in either theme.
  #
  # Acceptance criteria:
  # - The ring is 2 px in the accent, 2 px outside the control; a chart's
  #   range and a chip's cross draw it 2 px inside, where their group and
  #   their chip end, a tab of a security's page 6 px, where its row clips.
  # - The search field draws it around its glyph and its input, the logo
  #   dialog's chooser for the file input it stands for.
  # - A result's corners are the medium radius, a heading's and a finding's
  #   row the small one.
  # - Each result a template makes `focusable` draws it, on whatever page.
  test "every control reached by keyboard draws the accent ring", ctx do
    assert ctx.found["rings"] == []
    assert ctx.found["rows"]["rings"] == 37 + ctx.results
  end

  # User story (WCAG 2.4.7):
  # As the operator moving by keyboard,
  # I want every control of a page to look different while it has the focus,
  # so that no rule written for one place takes the focus out of sight there.
  #
  # Acceptance criteria:
  # - On every page this walk opens and in the logo's dialog, each control the
  #   keyboard reaches, its frame, its label or what stands in it draws an
  #   outline, a ground, an edge or a colour it does not draw without the focus.
  # - The three that draw nothing today are listed in the walk; one that shows
  #   the focus again is refused there.
  test "no control hides that it has the focus", %{found: found} do
    assert found["shown"] == []
    assert found["rows"]["shown"] == 22
  end

  # User story (#912, #920, #1064, #1166; WCAG 2.4.11):
  # As the operator whose action brings an answer or a heading into view,
  # I want it to stop below the sticky top bar,
  # so that I read it and see the focus on it.
  #
  # Acceptance criteria:
  # - Each result a template makes `focusable`, the securities' and the
  #   classification's in its place as well, the history's heading and result, a
  #   section's heading and a booking's kebab, at 1200 and at 390 px, stop 8 to
  #   24 px below the bar; those the page focuses have the focus.
  test "what an action brings into view stops below the top bar", ctx do
    assert ctx.found["stops"] == []
    assert ctx.found["rows"]["stops"] == 7 + ctx.results
  end

  # The result slots a page can give the focus to, each with the classes it is
  # drawn with. A page without one here would measure nothing.
  defp focusable_results do
    results =
      for file <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          {_function, tags} <- TemplateTree.templates(File.read!(file)),
          {_id, tag} <- tags,
          String.ends_with?(to_string(tag.tag), "inline_result"),
          tag.attrs["focusable"],
          uniq: true,
          do: %{
            id: tag.attrs["id"],
            classes: Enum.join(["inline-result" | TemplateTree.classes(tag)], " ")
          }

    assert [_ | _] = results
  end

  # What the seed does not hold: a dashboard with the largest drifts and the
  # tax statements, a depot in five buckets, a split booked on a security with
  # a chart, and a news item to file.
  defp world! do
    today = Date.utc_today()

    world =
      base_world(name: "Split Portfolio", cash_name: "Split Cash", depot_name: "Split Depot")

    # One more than the four an account's cell shows.
    buckets = for n <- 1..5, do: bucket!("Purpose #{n}").id
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, buckets)

    security = create_security!(name: "Quintessa Harbour Works AG")
    put_quotes!(security, for(day <- 0..30, do: {Date.add(today, -day), "#{40 + day}"}))
    buy!(world, security, quantity: "10", price: "40", date: Date.add(today, -20))
    [split | _] = split!(security, today, {2, 1})
    aggregator_item!("Harbour works leave the rates unchanged")

    board =
      dashboard!("Tax", [item("off_target", "L", 1, 1), item("tax_statements", "row", 1, 9)])

    %{
      board: board.id,
      view: Enum.find(Buckets.list_views(), &(&1.name == "Ohne Krypto")).id,
      bond: Enum.find(Catalog.list_securities(), &(&1.name =~ "Placeholder Anleihe")).id,
      tree: hd(Classifications.list_classifications()).id,
      split_security: security.id,
      split_booking: split.id,
      split_date: Date.to_iso8601(today)
    }
  end

  defp locale do
    "portfolixir_locale"
    |> PreferenceCookieHelpers.cookie_pair("en")
    |> String.split("=", parts: 2)
    |> List.last()
  end
end
