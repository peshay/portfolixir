defmodule PortfolixirWeb.AreaTabsDesignTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  # User story (#668, DESIGN.md → Components → Tabs / UX-DR16, UX-DR6):
  # As a local portfolio maintainer navigating the Wealth area on any device,
  # I want both levels of tabs to meet the coarse-pointer touch-target floor
  # and the second to say its level structurally,
  # so that the tab system matches the design language instead of rendering
  # plain text links. The first level's row — icon, label, level and hook —
  # is components/app_shell_test.exs.
  #
  # Acceptance criteria:
  # - Both tab levels take the 44px touch-target floor under pointer: coarse;
  #   the first level carries a desktop min-height instead of being
  #   padding-derived.
  # - A security's detail tabs carry their level (data-tab-level).
  # - The active-tab weight change is width-reserved (UX-DR18 technique:
  #   invisible bold shadow text), so the row does not shift.
  describe "the two levels of tabs (#668)" do
    test "the securities detail tabs are marked second-level", %{conn: conn} do
      {:ok, security} =
        Portfolixir.Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Tabbed Co.",
          ticker_symbol: "TAB",
          currency_code: "EUR",
          asset_class: "equity"
        })

      {:ok, view, _html} = live(conn, "/securities/#{security.id}")

      assert has_element?(view, ~s(#detail-pane-tabs[data-tab-level="2"]))
    end

    test "the stylesheet grants both tab levels the coarse-pointer floor" do
      app_css = File.read!("priv/static/app.css")

      # Desktop: the first level is no longer padding-derived.
      assert app_css =~ ~r/\.area-tab \{[^}]*min-height: 34px/s

      # Coarse pointer: both levels take the 44px floor (UX-DR6).
      assert app_css =~
               ~r/@media \(pointer: coarse\) \{\s*\.area-tab,\s*\.detail-pane-tab \{\s*min-height: 44px/s

      # Width reserve (UX-DR18): invisible bold shadow text on the label.
      assert app_css =~ ~r/\.area-tab__label::after \{[^}]*content: attr\(data-label\)/s
      assert app_css =~ ~r/\.area-tab__label::after \{[^}]*font-weight: 600/s
    end
  end

  # User story (#702, regression from #668; feedback triage 2026-08-15 F3):
  # As a local portfolio maintainer checking my wealth on a phone,
  # I want the Wealth tab row to scroll horizontally when its tabs do not fit,
  # so that the fifth tab is reachable at 390 px instead of being clipped off
  # the edge of the screen with no way to get to it.
  #
  # Acceptance criteria:
  # - `.area-tabs` scrolls horizontally instead of clipping (`overflow-x: auto`).
  # - Tabs do not compress to fit: each keeps its intrinsic width (`flex: none`),
  #   otherwise "it fits" is achieved by squashing the labels rather than by
  #   scrolling, which is the same defect wearing a different shape.
  # - The scroller carries a scroll-snap affordance so a tab does not come to
  #   rest half-cut -- being half-cut is what made the fourth tab read as the
  #   last one.
  # - An edge fade marks the row as continuing past the viewport, so the
  #   scrollability is discoverable without horizontal scrollbars (which phones
  #   do not render).
  # - The row does not become a second vertical stack: no `flex-wrap: wrap`.
  describe "the area tab row survives a 390px viewport (#702)" do
    test "the stylesheet makes the tab row scroll instead of clipping" do
      app_css = File.read!("priv/static/app.css")

      [area_tabs_rule] = Regex.run(~r/\.area-tabs \{[^}]*\}/s, app_css)

      # Scrolls rather than clips.
      assert area_tabs_rule =~ "overflow-x: auto"

      # ...and is not "fixed" by wrapping into a second row, which changes the
      # navigation model rather than the overflow behaviour. That question
      # belongs to the design engagement (#707), not to this defect fix.
      refute area_tabs_rule =~ "flex-wrap: wrap"

      # Tabs keep their intrinsic width, so overflow is real overflow.
      assert app_css =~ ~r/\.area-tab \{[^}]*flex: none/s

      # Comes to rest on a tab boundary rather than mid-label.
      assert area_tabs_rule =~ "scroll-snap-type"
      assert app_css =~ ~r/\.area-tab \{[^}]*scroll-snap-align/s

      # The edge fade: the affordance that the row continues.
      assert area_tabs_rule =~ "mask-image"
    end
  end

  # User story (#857, board 04 of the 2026-09-23 pass):
  # As the operator on a phone opening Risk, Tax or Snapshots,
  # I want the tab I am on to be in view when the page opens,
  # so that the row says where I am instead of showing the first four tabs.
  #
  # Acceptance criteria:
  # - The tab row carries a hook that scrolls the aria-current tab into view
  #   on mount, without animation under prefers-reduced-motion.
  # - The hook marks the row's scroll edge, and the stylesheet drops the right
  #   fade at the row's end and adds a left fade away from its start — or the
  #   repair only moves the active tab under the mask.
  describe "the active area tab is in view on mount (#857)" do
    test "the hook scrolls the current tab into view and marks the scroll edges" do
      hook = area_tabs_hook()

      assert hook =~ ~s([aria-current="page"])
      assert hook =~ "prefers-reduced-motion"
      assert hook =~ "data-scroll-start"
      assert hook =~ "data-scroll-end"
      # Scrolls the row only — scrollIntoView would also move the page.
      refute hook =~ "scrollIntoView"
    end

    # User story (#876, pick G10 = A of board
    # ux-design-2026-09-24/10-area-tab-end; DESIGN.md → Tab row overflow, D6):
    # As the operator opening Tax or Risk on a phone,
    # I want the tab row to come to rest with a whole tab at its left edge,
    # so that no fragment of the tab before ("ow" of "Cashflow") sits under the
    # left fade — "a tab never comes to rest half-cut" holds at the row's end
    # as well.
    #
    # Acceptance criteria:
    # - The stylesheet gives the row a trailing inset from a custom property
    #   the hook writes; without script it is zero.
    # - When the row overflows, the hook sizes the inset to the distance from
    #   the row's maximum scroll to the next tab start, so the row's end is a
    #   tab boundary; a row that does not overflow gets none. It measures again
    #   on resize.
    # - The active tab comes to rest on a tab start — the last one at or
    #   before its centring target at which the tab is whole, else the first
    #   after — never on the raw centring target the browser would clamp.
    # - After a LiveView patch the hook restores the inset and the resting
    #   position, as it restores the edge marks.
    test "the row's end is a tab boundary, and the active tab rests on one" do
      app_css = File.read!("priv/static/app.css")
      [area_tabs_rule] = Regex.run(~r/\n\.area-tabs \{[^}]*\}/s, app_css)
      assert area_tabs_rule =~ ~r/--area-tabs-tail:\s*0px;/
      assert area_tabs_rule =~ ~r/padding-inline-end:\s*var\(--area-tabs-tail\);/

      hook = area_tabs_hook()

      assert hook =~ ~s(setProperty("--area-tabs-tail")
      assert hook =~ ~r/fitTail: function/
      assert hook =~ ~r/restingLeft: function/
      assert hook =~ ~r/mounted: function \(\) \{.*this\.fitTail\(\);.*this\.reveal\(\);/s
      assert hook =~ ~r/updated: function \(\) \{.*this\.fitTail\(\);.*this\.markEdges\(\);/s
      assert hook =~ ~r/addEventListener\("resize", this\.onResize\)/
      assert hook =~ ~r/left: this\.restingLeft\(/
      refute hook =~ "Math.max(0, target)"
    end
  end

  # The AreaTabs hook's source in layout_view.ex, up to the next hook.
  defp area_tabs_hook do
    "lib/portfolixir_web/layout_view.ex"
    |> File.read!()
    |> String.split("Hooks.AreaTabs")
    |> Enum.at(1)
    |> String.split("Hooks.")
    |> hd()
  end
end
