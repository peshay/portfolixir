defmodule PortfolixirWeb.ViewSwitcherTest do
  # The row of views above the figures of a page (`PortfolixirWeb.ViewSwitcher`,
  # ADR-0024), drawn without a page.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, classes: 2, text: 2, texts: 2]

  alias PortfolixirWeb.ViewSwitcher

  @mine %{id: 7, name: "Mine"}
  @house %{id: 8, name: "Household"}

  defp switcher(assigns, language \\ "en") do
    Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
      render_component(
        &ViewSwitcher.view_switcher/1,
        Keyword.merge([current_path: "/portfolio", views: [@mine, @house]], assigns)
      )
    end)
  end

  # User story (#1122, board 01, found while drawing 4; #720 D4; ADR-0024
  # modification 6):
  # As the operator arriving on Wealth from the Overview,
  # I want the row of views named by the word the Overview's view sentence
  # uses, in my language, with the page that manages views one link away,
  # so that both pages speak of the same thing and I find where views are
  # made.
  #
  # Acceptance criteria:
  # - The row and its links bear the name „Aktive Ansicht“, in English
  #   "Active view".
  # - The link to /buckets reads "Views" and nothing more: an ellipsis would
  #   promise a dialog.
  # - Without a view the row says so and links to the same page; with one it
  #   does not.
  test "the row and its links are named in the page's language" do
    for {language, name, manage, empty} <- [
          {"en", "Active view", "Views", "No views yet — create one to filter this page."},
          {"de", "Aktive Ansicht", "Ansichten",
           "Noch keine Ansichten — eine erstellen um diese Seite zu filtern."}
        ] do
      row = switcher([views: []], language)

      assert attribute(row, "[role='group'].view-switcher", "aria-label") == name
      assert attribute(row, "nav.view-switcher__options", "aria-label") == name
      assert text(row, "[data-role='manage-views'][href='/buckets']") == manage
      assert text(row, "[data-role='no-views']") == empty
      assert attribute(row, "[data-role='no-views'] a", "href") == "/buckets"
    end

    assert texts(switcher([]), "[data-role='no-views']") == []
  end

  # User story (ADR-0024; ADR-0020, #468; fix round, picker a11y):
  # As a local portfolio maintainer, by eye or by screen reader,
  # I want the row to say which view the page shows and which views carry a
  # target plan for the tree I am looking at,
  # so that I read the figures in their scope and see where I can steer.
  #
  # Acceptance criteria:
  # - Exactly one chip is active: the view's, or Everything's without one. A
  #   view is also named in words below the row.
  # - A chip with a plan carries the dot and says so in its title; its
  #   accessible name stays the view's name.
  test "the active view and the planned ones are marked" do
    plan = "Has a target plan for the current classification"

    table = [
      # {active view, planned views, chips: {id, name, active?, planned?}}
      {nil, [],
       [
         {"view-switch-total", "Everything", true, false},
         {"view-switch-7", "Mine", false, false},
         {"view-switch-8", "Household", false, false}
       ]},
      {@house, [nil, 7],
       [
         {"view-switch-total", "Everything", false, true},
         {"view-switch-7", "Mine", false, true},
         {"view-switch-8", "Household", true, false}
       ]}
    ]

    for {active, planned, chips} <- table do
      row = switcher(active_view: active, planned_view_ids: planned)
      assert row |> texts(".view-switcher__options a") |> length() == length(chips)

      for {id, name, active?, planned?} <- chips do
        chip = "a##{id}"
        assert attribute(row, chip, "aria-label") == name
        assert text(row, chip) == if(planned?, do: name <> " •", else: name)
        assert attribute(row, chip, "title") == if(planned?, do: plan)
        assert attribute(row, chip, "aria-current") == if(active?, do: "true")
        assert "is-active" in classes(row, chip) == active?, id
      end

      assert texts(row, "[data-role='active-view'][role='status']") ==
               if(active, do: ["Scoped to view: #{active.name}"], else: [])
    end
  end

  # User story (ADR-0022 follow-up; ADR-0024):
  # As a local portfolio maintainer on a page's tab,
  # I want a view's link to change the view and nothing else,
  # so that picking one does not throw me back to the page's first tab.
  #
  # Acceptance criteria:
  # - A chip links to the page's own address with `view` set; every other
  #   parameter stays, a view already there is replaced.
  test "a view's link keeps the rest of the page's address" do
    for {current_path, everything, mine} <- [
          {"/portfolio", "/portfolio?view=total", "/portfolio?view=7"},
          {"/portfolio?tab=allocation", "/portfolio?tab=allocation&view=total",
           "/portfolio?tab=allocation&view=7"},
          {"/portfolio?alloc=positions&tab=allocation&view=8",
           "/portfolio?alloc=positions&tab=allocation&view=total",
           "/portfolio?alloc=positions&tab=allocation&view=7"}
        ] do
      row = switcher(current_path: current_path)
      assert attribute(row, "#view-switch-total", "href") == everything
      assert attribute(row, "#view-switch-7", "href") == mine
    end
  end

  # User story (ADR-0024, user-settable default view):
  # As a local portfolio maintainer,
  # I want the row to say when the view I look at is my default, and to offer
  # making it so when it is not,
  # so that I can pin my daily scope without editing configuration.
  #
  # Acceptance criteria:
  # - The view shown is the default, Everything included: it is marked.
  # - It is not: the button "Set as default" stands instead.
  # - A page that does not handle the button shows neither.
  test "the default view is marked, any other can be made it" do
    for {active, default, shown?, marker, button} <- [
          {@mine, 7, true, ["Default view"], []},
          {@mine, nil, true, [], ["Set as default"]},
          {nil, nil, true, ["Default view"], []},
          {nil, 7, true, [], ["Set as default"]},
          {@mine, 7, false, [], []},
          {@mine, nil, false, [], []}
        ] do
      row = switcher(active_view: active, default_view_id: default, show_default_control: shown?)

      assert {texts(row, "[data-role='default-view-marker']"),
              texts(row, "button[data-role='set-default-view'][phx-click='set_default_view']")} ==
               {marker, button},
             "shown #{inspect(active)}, default #{inspect(default)}, control #{shown?}"
    end
  end
end
