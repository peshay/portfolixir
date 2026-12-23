defmodule PortfolixirWeb.DesignConformanceCssTest do
  use ExUnit.Case, async: true
  @moduletag :sweep

  # User story (#854, DESIGN.md → Data as table — one disclosure; board
  # ux-design-2026-09-23/04-tab-row-and-disclosure, "after"):
  # As a local portfolio maintainer opening a table behind a disclosure,
  # I want exactly one marker on the summary — the chevron that turns when it
  # opens —
  # so that the row does not read "▸ ›" with two arrows pointing at nothing.
  #
  # Acceptance criteria:
  # - No `.disclosure-summary::before` rule draws a triangle in app.css.
  # - Every `<summary>` of the class `disclosure-summary` in the templates,
  #   whatever else it carries, renders the chevron icon, so dropping the
  #   triangle leaves none of them without a marker. The one exception is a
  #   picker trigger whose own icon names it (the Wealth holdings "Columns"
  #   picker, converted to `.popover` by #850).
  test "a disclosure summary carries exactly one marker, the chevron" do
    refute File.read!("priv/static/app.css") =~ ~r/\.disclosure-summary::before\s*\{/

    summaries =
      for path <- Path.wildcard("lib/portfolixir_web/**/*.ex"),
          [summary] <- Regex.scan(~r/<summary\b.*?<\/summary>/s, File.read!(path)),
          summary =~ ~r/\A<summary[^>]*\bdisclosure-summary\b/,
          not (summary =~ "gettext(\"Columns\")"),
          do: {path, summary}

    assert length(summaries) > 20

    missing =
      for {path, summary} <- summaries, not (summary =~ "disclosure-chevron"), do: path

    assert missing == [], "disclosure summaries without the chevron: #{inspect(missing)}"
  end
end
