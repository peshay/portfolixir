defmodule PortfolixirWeb.StoredTextSentenceTest do
  # The sentences a stored name stands in: which msgid one that ends on a
  # name takes (#1208, DESIGN.md H8.8), and how the name is set apart from
  # the app's words (#968, DESIGN.md G12.2-B).
  use ExUnit.Case, async: true

  alias PortfolixirWeb.StoredText

  # User story (#1208, Sprint 21 γ1): As the operator reading a note that
  # ends on security names, I want a name that ends in a full stop
  # ("Larkspur Rail Corp.") to end the sentence once, so that the note never
  # reads "Corp..", in any language and wherever the sentence goes on.
  #
  # Acceptance criteria:
  # - A text whose last character is a full stop takes the sentence written
  #   without the stop (its own msgid); any other text takes the sentence
  #   with it.
  # - Each sentence is given the text, so the call site keeps both msgids
  #   literal for extraction, and the helper never rewrites a translation.
  test "a text that ends in a full stop takes the sentence without the stop" do
    with_stop = fn names -> "Left out: #{names}. Backfill below." end
    without_stop = fn names -> "Left out: #{names} Backfill below." end

    assert StoredText.ending_on("Larkspur Rail Corp.", with_stop, without_stop) ==
             "Left out: Larkspur Rail Corp. Backfill below."

    assert StoredText.ending_on("Arbolia Inc., Larkspur Rail Corp.", with_stop, without_stop) ==
             "Left out: Arbolia Inc., Larkspur Rail Corp. Backfill below."

    assert StoredText.ending_on("Larkspur Rail Corp", with_stop, without_stop) ==
             "Left out: Larkspur Rail Corp. Backfill below."

    # A full stop inside the text, not at its end, changes nothing.
    assert StoredText.ending_on("Arbolia Inc., Wrenfield Gardens AG", with_stop, without_stop) ==
             "Left out: Arbolia Inc., Wrenfield Gardens AG. Backfill below."
  end

  # User story (#968; pick H8.8):
  # As the operator reading a sentence around a stored name,
  # I want the name isolated from the app's words,
  # so that a right-to-left override a stored name still carries reorders at
  # most the name.
  test "isolate/2 sets each stored value in its own <bdi> and escapes the rest" do
    rlo = <<0x202E::utf8>>
    link = StoredText.link("/securities/7?x=1&y=2", "Meridian · XS0000000001")

    for {row, sentence, values, markup} <- [
          {"two values, everything else escaped",
           "Merged %{source} into %{target}: <b>2</b> moved.",
           [source: "Depot <2>", target: "Depot & 1"],
           "Merged <bdi>Depot &lt;2&gt;</bdi> into <bdi>Depot &amp; 1</bdi>: &lt;b&gt;2&lt;/b&gt; moved."},
          {"a direction control stays inside", "%{source} deleted", [source: "a#{rlo}b"],
           "<bdi>a#{rlo}b</bdi> deleted"},
          {"a link isolates its label", "in %{target}", [target: link],
           ~s(in <a href="/securities/7?x=1&amp;y=2"><bdi>Meridian · XS0000000001</bdi></a>)},
          {"no slot", "nothing moved", [source: "x"], "nothing moved"},
          # Never printed as the slot's key, and never an empty <bdi>.
          {"a slot without a value is left out", "Merged %{source} into %{target}",
           [target: "Depot 1"], "Merged  into <bdi>Depot 1</bdi>"}
        ] do
      # As gettext fills it: each binding is the slot's mark.
      translated =
        Enum.reduce([:source, :target], sentence, fn slot, text ->
          String.replace(text, "%{#{slot}}", StoredText.slot(slot))
        end)

      assert translated |> StoredText.isolate(values) |> Phoenix.HTML.safe_to_string() == markup,
             row
    end
  end
end
