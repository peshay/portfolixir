defmodule PortfolixirWeb.AppShellTest do
  # The parts every page takes from the shell, drawn without a page. The
  # sidebar's version foot is version_foot_test.exs, the data notes are
  # data_note_clamp_test.exs and data_note_fold_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [rendered_to_string: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, text: 1, texts: 2]

  alias Portfolixir.LibSource
  alias PortfolixirWeb.AppShell

  # It reads the icon names out of every file of the web layer.
  @moduletag :sweep

  # User story (#668, DESIGN.md → Components → Tabs; #857):
  # As a local portfolio maintainer moving between the pages of one area,
  # I want each of its tabs to carry an icon and a label, and the row to say
  # which level of tabs it is,
  # so that the row reads the same to the eye and to a screen reader.
  #
  # Acceptance criteria:
  # - Every tab holds one icon hidden from assistive technology and a label
  #   of real text.
  # - The nesting is stated on the row (`data-tab-level`), not only by the
  #   icons, which a second-level row does not have.
  # - The row carries the hook that brings the current tab into view.
  test "every area tab carries an icon and a label, in a first-level row" do
    for {area, tabs, labels} <- [
          {"Wealth", AppShell.wealth_tabs(:risk),
           ["Holdings", "Allocation & targets", "Cash flow", "Snapshots", "Tax", "Risk"] ++
             ["Predictions"]},
          {"Transactions", AppShell.transactions_tabs(:history), ["History", "Import"]}
        ] do
      assigns = %{tabs: tabs}
      html = rendered_to_string(~H"<AppShell.area_tabs tabs={@tabs} />")

      assert attribute(html, "nav[data-role='area-tabs']", "data-tab-level") == "1", area
      assert attribute(html, "nav[data-role='area-tabs']", "phx-hook") == "AreaTabs", area
      assert texts(html, "a.area-tab > .area-tab__label") == labels, area

      for {tab, label} <- html |> document() |> Floki.find("a.area-tab") |> Enum.zip(labels) do
        assert length(Floki.find(tab, ".area-tab__icon[aria-hidden='true'] > svg")) == 1,
               "#{area}: „#{label}“ has no icon"
      end
    end
  end

  # The same rule in the source, since a page may build its row itself, as the
  # news page does, and the component draws a tab that names no icon without
  # one.
  test "every tab a page of the app builds names an icon" do
    tabs =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          {:%{}, _, fields} <-
            path |> LibSource.read!() |> LibSource.parse!() |> LibSource.nodes(),
          Keyword.keyword?(fields) and [:label, :href, :current] -- Keyword.keys(fields) == [],
          do: {path, Macro.to_string(fields[:label]), fields[:icon]}

    assert Enum.any?(tabs, fn {path, _label, _icon} -> path =~ "news_live" end)
    assert for({path, label, nil} <- tabs, do: {path, label}) == []
  end

  # User story (#789):
  # As a local portfolio maintainer reading a price,
  # I want an old quote marked in words with its day,
  # so that a five-week-old close never reads like today's.
  #
  # Acceptance criteria:
  # - The word and the day read in the page's language; the glyph is hidden
  #   from assistive technology.
  test "a stale quote is marked with a word and its day" do
    for {locale, reading} <- [{"en", "stale · 2026-08-11"}, {"de", "veraltet · 11.08.2026"}] do
      assigns = %{date: ~D[2026-08-11]}

      html =
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
          rendered_to_string(~H"<AppShell.quote_stale date={@date} />")
        end)

      assert text(html) == reading
      assert [_glyph] = html |> document() |> Floki.find("svg[aria-hidden='true']"), locale
    end
  end

  # User story (#668, #789):
  # As the operator reading a glyph beside a word,
  # I want every icon a page asks for to be drawn,
  # so that a misspelt or missing one does not show as the dot an unknown
  # name gets.
  #
  # Acceptance criteria:
  # - Every name the pages, the menu, the tabs and the severity marks give
  #   the icon set draws a glyph of its own, hidden from assistive
  #   technology.
  test "every icon a page asks for is in the set" do
    names = icon_names()
    # The scan found the names in each of the spellings it reads.
    assert Enum.all?(
             [:clock, :chevron_right, :ellipsis, :minimize, :alert_octagon],
             &(&1 in names)
           )

    fallback = icon(:no_such_icon)
    assert Enum.filter(names, &(icon(&1) == fallback)) == []
    assert icon(:clock) =~ ~s(aria-hidden="true")
  end

  defp icon(name) do
    assigns = %{name: name}
    rendered_to_string(~H"<AppShell.icon name={@name} />")
  end

  # The names as the sources write them: `icon name={:x}` or an `if` between
  # two, `icon: :x` of a menu entry or a tab, the menu's `nav_icon(:x)` and
  # the glyph of a severity.
  @asks ~r/(?:icon name=\{(?=:|if )|\bicon: |nav_icon\((?=:)|severity_glyph\(:\w+\), do: )([^}\n]*)/

  defp icon_names do
    names =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          [_ask, value] <- Regex.scan(@asks, LibSource.read!(path)),
          [_atom, name] <- Regex.scan(~r/(?<!\w):([a-z_]+)/, value),
          do: String.to_existing_atom(name)

    Enum.uniq(names)
  end
end
