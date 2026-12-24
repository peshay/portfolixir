defmodule PortfolixirWeb.ViewSwitcherTest do
  # The row of views above the figures of a page (`PortfolixirWeb.ViewSwitcher`,
  # ADR-0024), drawn without a page.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1]

  alias PortfolixirWeb.ViewSwitcher

  # User story (#1122, board 01, found while drawing 4; #720 D4):
  # As the operator arriving on Wealth from the Overview,
  # I want the row of views named by the word the Overview's view sentence
  # uses, in my language,
  # so that both pages speak of the same thing.
  #
  # Acceptance criteria:
  # - The row and its links bear the name „Aktive Ansicht“, in English
  #   "Active view".
  test "the row of views is named in the page's language" do
    for {language, name} <- [{"en", "Active view"}, {"de", "Aktive Ansicht"}] do
      html =
        Gettext.with_locale(PortfolixirWeb.Gettext, language, fn ->
          render_component(&ViewSwitcher.view_switcher/1, current_path: "/portfolio", views: [])
        end)

      page = document(html)
      assert attribute(page, "[role='group'].view-switcher", "aria-label") == name
      assert attribute(page, "nav.view-switcher__options", "aria-label") == name
    end
  end
end
