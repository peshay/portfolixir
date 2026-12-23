defmodule PortfolixirWeb.DateInputTest do
  # A day typed into a text field and shown in one. The dialog that uses it
  # is test/portfolixir_web/live/dashboard_period_menu_test.exs.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.DateInput

  # User story:
  # As the operator on a German screen, which writes 01.06.2026 everywhere,
  # I want a date field to take and show its day that way, and to take an
  # ISO date I paste,
  # so that I need not switch to 2026-06-01 for one dialog.
  #
  # Acceptance criteria:
  # - Each row of the first table: what is typed, and what the context gets.
  #   A real day arrives as its ISO date; a day that does not exist, and any
  #   other text, arrives as typed, so that the changeset refuses it.
  # - Each row of the second: the page's language, a stored day as the field
  #   shows it and the format its placeholder names.
  test "a typed day arrives as its ISO date, and is shown as the page writes it" do
    for {typed, arrives, a_day?} <- [
          {"01.06.2026", "2026-06-01", true},
          {"1.6.2026", "2026-06-01", true},
          {"29.02.2028", "2028-02-29", true},
          {"2026-06-15", "2026-06-15", true},
          {" 15.06.2026 ", "2026-06-15", true},
          {"31.02.2026", "31.02.2026", false},
          {"2026-02-31", "2026-02-31", false},
          {"06/15/2026", "06/15/2026", false},
          {"15.06.26", "15.06.26", false},
          {"am 15.06.2026", "am 15.06.2026", false},
          {"", "", false}
        ] do
      assert DateInput.to_iso(typed) == arrives, inspect(typed)
      assert match?({:ok, _day}, Date.from_iso8601(arrives)) == a_day?, inspect(typed)
    end

    assert DateInput.to_iso(nil) == nil

    for {locale, shown, format} <- [
          {"de", "01.06.2026", "TT.MM.JJJJ"},
          {"en", "2026-06-01", "YYYY-MM-DD"}
        ] do
      assert DateInput.value(~D[2026-06-01], locale) == shown
      assert DateInput.value(nil, locale) == ""
      assert DateInput.placeholder(locale) == format

      Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
        assert {DateInput.value(~D[2026-06-01]), DateInput.placeholder()} == {shown, format}
      end)

      # The browser lets through what the field shows.
      assert shown =~ ~r/\A(?:#{DateInput.pattern()})\z/
    end
  end
end
