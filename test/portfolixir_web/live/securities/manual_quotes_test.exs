defmodule PortfolixirWeb.Securities.ManualQuotesTest do
  # What the Quotes tab says about manual quotes, drawn without a page (T-9;
  # board ux-design-2026-10-01/03-quote-release, pick G3-A). How the quotes
  # are counted is catalog/quotes_manual_summary_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [text: 1, text: 2, text: 3]

  alias PortfolixirWeb.Securities.ManualQuotes

  @first ~D[2026-03-02]
  @last ~D[2026-03-20]

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)

  # User story:
  # As the operator of a security with provider quotes, manual ones or both,
  # I want the note to count the manual quotes and to say so where every
  # stored quote is one, and no note where nothing is pinned,
  # so that an all-clear is not a finding and a demo dataset is not a puzzle
  # (pick G3-A ①, A7).
  #
  # Acceptance criteria:
  # - One quote reads in the singular, with its one day; several name the
  #   first and the last.
  # - Dates read the page's language and keep ISO in `datetime`.
  test "the note counts the manual quotes and says when there is no other" do
    for {name, manual, en, de} <- [
          {"some of the stored quotes", %{count: 4, first: @first, last: @last, stored_count: 9},
           "4 manual quotes in the stored history, from 2026-03-02 to 2026-03-20.",
           "4 manuelle Kurse in der gespeicherten Historie, vom 02.03.2026 bis 20.03.2026."},
          {"every stored quote", %{count: 4, first: @first, last: @last, stored_count: 4},
           "4 manual quotes in the stored history, from 2026-03-02 to 2026-03-20; every stored " <>
             "quote is manual.",
           "4 manuelle Kurse in der gespeicherten Historie, vom 02.03.2026 bis 20.03.2026; alle " <>
             "gespeicherten Kurse sind manuell."},
          {"one of the stored quotes", %{count: 1, first: @first, last: @first, stored_count: 9},
           "One manual quote in the stored history, on 2026-03-02.",
           "Ein manueller Kurs in der gespeicherten Historie, am 02.03.2026."},
          {"the only stored quote", %{count: 1, first: @first, last: @first, stored_count: 1},
           "One manual quote in the stored history, on 2026-03-02; it is the only stored quote.",
           "Ein manueller Kurs in der gespeicherten Historie, am 02.03.2026; er ist der einzige " <>
             "gespeicherte Kurs."}
        ],
        {locale, counted, precedence} <- [
          {"en", en,
           " A manual quote has precedence: the quote sync leaves it standing until it is released."},
          {"de", de,
           " Ein manueller Kurs hat Vorrang: Die Kursaktualisierung lässt ihn stehen, bis er " <>
             "freigegeben wird."}
        ] do
      html = in_locale(locale, fn -> render_component(&ManualQuotes.note/1, manual: manual) end)

      assert text(html, ".data-note__text", sep: "") == counted <> precedence,
             "#{name}, #{locale}"

      assert html =~ ~s(<time datetime="2026-03-02">), "#{name}, #{locale}"
    end

    none = %{count: 0, first: nil, last: nil, stored_count: 9}
    assert text(render_component(&ManualQuotes.note/1, manual: none)) == ""
  end

  # User story:
  # As the operator who released manual quotes,
  # I want the result to say how many went, from when to when, and what
  # follows for those days,
  # so that I know whether the next sync fills them or they stay empty (A5;
  # closing act, γ n6).
  #
  # Acceptance criteria:
  # - One day reads in the singular throughout.
  # - Without a provider the sync can ask, the days stay without a quote.
  # - A range that held none any more says that nothing was released.
  test "the result says what was released and what follows" do
    # The answer lists the days in no order the sentence relies on.
    several = [~D[2026-03-10], @last, @first]

    for {name, released, adapter?, en, de} <- [
          {"several days, a provider", several, true,
           "3 manual quotes released, from 2026-03-02 to 2026-03-20. The next quote sync stores " <>
             "the provider's close for these days.",
           "3 manuelle Kurse freigegeben, vom 02.03.2026 bis 20.03.2026. Die nächste " <>
             "Kursaktualisierung speichert für diese Tage den Schlusskurs des Anbieters."},
          {"several days, none", several, false,
           "3 manual quotes released, from 2026-03-02 to 2026-03-20. The quote sync fetches no " <>
             "quotes for this security: these days stay without a quote.",
           "3 manuelle Kurse freigegeben, vom 02.03.2026 bis 20.03.2026. Für dieses Wertpapier " <>
             "holt die Kursaktualisierung keine Kurse: Diese Tage bleiben ohne Kurs."},
          {"one day, a provider", [@first], true,
           "One manual quote released, on 2026-03-02. The next quote sync stores the provider's " <>
             "close for this day.",
           "Ein manueller Kurs freigegeben, am 02.03.2026. Die nächste Kursaktualisierung " <>
             "speichert für diesen Tag den Schlusskurs des Anbieters."},
          {"one day, none", [@first], false,
           "One manual quote released, on 2026-03-02. The quote sync fetches no quotes for this " <>
             "security: this day stays without a quote.",
           "Ein manueller Kurs freigegeben, am 02.03.2026. Für dieses Wertpapier holt die " <>
             "Kursaktualisierung keine Kurse: Dieser Tag bleibt ohne Kurs."},
          {"no day left", [], true,
           "No manual quote was left in the range; nothing was released.",
           "Im Zeitraum war kein manueller Kurs mehr; nichts wurde freigegeben."}
        ],
        {locale, sentence} <- [{"en", en}, {"de", de}] do
      html =
        in_locale(locale, fn ->
          released |> ManualQuotes.release_message(adapter?) |> Phoenix.HTML.safe_to_string()
        end)

      assert html |> Floki.parse_fragment!() |> text(sep: "") == sentence, "#{name}, #{locale}"
    end
  end
end
