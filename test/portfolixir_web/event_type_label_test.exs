defmodule PortfolixirWeb.EventTypeLabelTest do
  # Sprint 28, N8 (EXPERIENCE.md → Voice and Tone): every event type a label
  # or a research entry can carry, and every tone, has its words, in English
  # and in German.
  use ExUnit.Case, async: true

  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.News.Label
  alias PortfolixirWeb.EventTypeLabel

  # User story (EXPERIENCE.md → Voice and Tone):
  # As the operator reading a story's label or a note's marker,
  # I want each event type and tone in words in my language,
  # so that I never read a code such as capital_measure.
  #
  # Acceptance criteria:
  # - Every event type of the label's set (the entry's set is part of it)
  #   and every tone has the word agreed for it in English and in German.
  # - An event type reads the same whether it comes as text or as an atom.
  test "every event type and tone has its word in both languages" do
    types = [
      # {event type, English, German}
      {"earnings", "Earnings", "Zahlen"},
      {"guidance", "Guidance", "Ausblick"},
      {"capital_measure", "Capital measure", "Kapitalmaßnahme"},
      {"legal", "Legal", "Recht"},
      {"m_and_a", "M&A", "Übernahme oder Fusion"},
      {"product", "Product", "Produkt"},
      {"regulatory", "Regulatory", "Regulierung"},
      {"macro", "Macro", "Makro"},
      {"noise", "Noise", "Rauschen"}
    ]

    tones = [{1, "positive", "positiv"}, {0, "neutral", "neutral"}, {-1, "negative", "negativ"}]

    assert Enum.sort(Label.event_types()) == types |> Enum.map(&elem(&1, 0)) |> Enum.sort()
    assert SecurityNote.event_types() -- Label.event_types() == []

    for {label, rows} <- [event_type: types, tone: tones],
        {value, english, german} <- rows,
        {locale, word} <- [{"en", english}, {"de", german}] do
      Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
        assert apply(EventTypeLabel, label, [value]) == word, "#{label} #{value} in #{locale}"
      end)
    end

    assert EventTypeLabel.event_type(:capital_measure) == "Capital measure"
  end

  # User story (Sprint 29 N3; board ux-design-2026-11-12-sprint29/03, A):
  # As the operator reading a research entry and its chart pin,
  # I want both to read „event type · tone“ from one function,
  # so that the entry's second line and the pin's tooltip never differ.
  #
  # Acceptance criteria:
  # - Both stated read „Earnings · positive“; one alone reads its word
  #   without a separator; neither reads "".
  test "line/2 reads „event type · tone“, each part only when stated" do
    assert EventTypeLabel.line("earnings", 1) == "Earnings · positive"
    assert EventTypeLabel.line(:legal, nil) == "Legal"
    assert EventTypeLabel.line(nil, -1) == "negative"
    assert EventTypeLabel.line(nil, nil) == ""
  end
end
