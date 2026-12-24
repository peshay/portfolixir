defmodule Portfolixir.Invariants.AreaTabIconsTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # User story (#668, DESIGN.md → Components → Tabs; #857):
  # As a local portfolio maintainer moving between the pages of one area,
  # I want each of its tabs to carry an icon, whichever page builds the row,
  # so that one row does not look like another kind of control.
  #
  # Acceptance criteria:
  # - Every tab the web layer's source builds, a map with a label, an address
  #   and whether it is the current one, names its icon: the component draws a
  #   tab that names none without one, and says nothing.
  # - The reading sees the rows of the shell and the one the news page builds
  #   itself, and names a tab without an icon.
  # - How a row with its icons is drawn is app_shell_test.exs.
  test "every tab a page builds names an icon" do
    sources =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"), do: {path, LibSource.read!(path)}

    rows = for {path, source} <- sources, tabs(source) != [], do: Path.basename(path)
    assert ["app_shell.ex", "news_live.ex"] -- rows == []

    assert for({path, source} <- sources, label <- without_icon(source), do: {path, label}) == []

    assert without_icon("""
           def tabs(current) do
             [
               %{label: gettext("Feeds"), href: "/news/feeds", current: true, icon: :rss},
               %{label: gettext("Stories"), href: "/news", current: false}
             ]
           end
           """) == [~s|gettext("Stories")|]
  end

  defp without_icon(source), do: for({label, nil} <- tabs(source), do: label)

  # The tabs a source builds, each label as it is written with its icon.
  defp tabs(source) do
    for {:%{}, _, fields} <- source |> LibSource.parse!() |> LibSource.nodes(),
        Keyword.keyword?(fields) and [:label, :href, :current] -- Keyword.keys(fields) == [],
        do: {Macro.to_string(fields[:label]), fields[:icon]}
  end
end
