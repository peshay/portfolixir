defmodule Portfolixir.News.TextTest do
  # A feed's titles and excerpts leave the parser as plain text (ADR-0056
  # §9, "Stored text is data"; Sprint 27 plan D-6). Synthetic strings only.
  # Invisible characters are written as escapes here, never literally, so the
  # repository's invisible-Unicode gate stays quiet.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [reductions: 1]

  alias Portfolixir.Input.Text, as: InputText
  alias Portfolixir.News.Text

  # A row is its name, what the feed sent and the title kept of it; a failure
  # shows every row that reads otherwise.
  defp assert_titles(rows) do
    assert for({name, raw, _title} <- rows, do: {name, raw, Text.title(raw)}) == rows
  end

  # User story:
  # As the operator and the agent who read a feed's headlines,
  # I want every title and excerpt stored as plain text, its HTML removed
  # and its entities decoded once,
  # so that nothing a feed sends is ever rendered as markup, and an escaped
  # tag stays the visible text it was meant to be.
  #
  # Acceptance criteria:
  # - Tags, comments and the content of script and style elements are
  #   removed by a single pass; a block tag leaves a space, an inline one
  #   nothing.
  # - A `<` that opens no tag is text; a quoted `>` inside a tag does not
  #   end it; an unclosed tag or comment swallows the rest.
  # - Entities are decoded once, after the tags are gone: `&lt;script&gt;`
  #   becomes the text `<script>`, and `&amp;lt;` becomes `&lt;`.
  test "markup goes, the text it holds stays" do
    assert_titles([
      {"inline tags", ~s(<b>Bold</b> and <a href="https://x.example/">a link</a>),
       "Bold and a link"},
      {"inline tags leave nothing", "H<sub>2</sub>O and <EM>CO</EM><sub>2</sub>", "H2O and CO2"},
      {"block tags leave a space", "<p>One</p><p>Two</p><br/>Three<li>Four</li>",
       "One Two Three Four"},
      {"a closing block tag leaves one too", "One</p>Two</b>", "One Two"},
      {"script and style, in any letter case",
       "<script>evil()</script>Text<STYLE>p { x: 1 }</STYLE> stays", "Text stays"},
      {"a script closed by its own tag alone", "<script>a</scriptx>b</script >after", "after"},
      {"a script never closed", "<script>never closed", nil},
      {"comments", "<!-- hidden -->Visible<!-- x > y -->", "Visible"},
      {"a comment never closed", "Visible<!-- never closed", "Visible"},
      {"tags closed out of order", "<b><i><u>Hello</b></i></u", "Hello"},
      {"nested tags", "<div><span><a><b><i>Deep</i>er</b></a></span></div", "Deeper"},
      {"a quoted bracket", ~s(<a title="x>y" data-z='a>b'>Link</a>), "Link"},
      {"a tag and its quote never closed", ~s(<b unclosed attr="oops), nil},
      {"nothing between two tags", "<b> </b>", nil},
      {"brackets that compare", "a < b and c > d", "a < b and c > d"},
      {"a bracket before a digit", "1 <2", "1 <2"},
      {"a bracket before a tag", "<<b>>x", "<>x"}
    ])
  end

  test "entities are decoded once, after the tags are gone" do
    assert_titles([
      {"an escaped tag", "&lt;script&gt;alert(1)&lt;/script&gt;", "<script>alert(1)</script>"},
      {"an entity escaped twice", "&amp;lt;b&amp;gt;", "&lt;b&gt;"},
      {"the entities of XML", "AT&amp;T &quot;quoted&quot; &apos;s", ~s(AT&T "quoted" 's)},
      {"common names of HTML", "caf&eacute; &ndash; M&uuml;ller &euro;5&nbsp;&hellip;",
       "café – Müller €5 …"},
      {"no entity, left as written", "AT&T and &unknown; and &", "AT&T and &unknown; and &"},
      {"numeric references", "&#65;&#x42;&#X43;", "ABC"},
      {"references to no character", "&#xD800; &#x110000; &#99999999999;",
       "&#xD800; &#x110000; &#99999999999;"}
    ])
  end

  # User story:
  # As the operator,
  # I want control characters removed and whitespace collapsed, and
  # invisible characters kept as the feed sent them,
  # so that the text reads as one line, and the evidence of a hidden
  # character is spelled by the companion and the screen, not erased
  # (ADR-0054 §4; D-6).
  #
  # Acceptance criteria:
  # - Tab, line feed and carriage return become a space; every other C0
  #   control, DEL and every C1 control is removed, whether sent raw or as a
  #   numeric reference.
  # - Runs of whitespace collapse to one space, the ends trimmed.
  # - Zero-width and bidirectional characters are kept as received.
  # - Text that is not valid UTF-8 has its broken bytes replaced, not passed on.
  test "controls go, whitespace collapses, invisible characters stay" do
    invisible = "a\u200Bb\u200Ec\u202Ed\u2066e\u2069f\uFEFFg"
    assert InputText.invisible_count(invisible) == 6

    assert_titles([
      {"controls", "a\u0000b\u0007c\u007Fd\u0085e\u009Ff", "abcdef"},
      {"controls as references", "ref&#0;&#7;&#x9F;s", "refs"},
      {"line breaks and tabs", "line\none\ttab\r\nend", "line one tab end"},
      {"runs of whitespace", "  a \n\n  b\u00A0\u00A0c\u3000d  ", "a b c d"},
      {"invisible characters", invisible, invisible},
      {"a byte that is not UTF-8", <<"ok ", 0xFF, " end">>, "ok \uFFFD end"},
      {"a character cut short", <<0xC3, 0x28, "x">>, "\uFFFD(x"},
      {"whitespace alone", "   ", nil},
      {"nothing", "", nil},
      {"no text", nil, nil}
    ])
  end

  # User story:
  # As the operator,
  # I want a title capped at 160 and an excerpt at 600 characters, and the
  # cleaning linear in the text's length,
  # so that a feed cannot store an article, and a hostile excerpt cannot
  # make the parse slow.
  #
  # Acceptance criteria:
  # - A title keeps at most 160 code points, an excerpt 600, cut between
  #   graphemes (so at most as many graphemes as well), counted as
  #   PostgreSQL counts a text's length.
  # - Twice the length of a pathological shape (open brackets, ampersands,
  #   unclosed comments, unclosed quotes, nested tags) costs about twice the
  #   work.
  test "a title keeps 160 code points, an excerpt 600, no grapheme split" do
    long = &String.duplicate/2
    # One grapheme, two code points.
    accented = "e\u0301"

    assert Text.title_max() == 160
    assert Text.excerpt_max() == 600

    assert_titles([
      {"one code point too many", long.("a", 161), long.("a", 160)},
      {"eighty graphemes of two code points", long.(accented, 100), long.(accented, 80)},
      {"a grapheme across the cap", "x" <> long.(accented, 100), "x" <> long.(accented, 79)},
      {"the text left counts, not its markup", long.("<b>a</b>", 200), long.("a", 160)}
    ])

    assert Text.excerpt(long.("b", 601)) == long.("b", 600)
    assert Text.excerpt(long.("é word ", 300)) == long.("é word ", 85) <> "é wor"
  end

  test "the cleaning's work grows with the text, whatever the text repeats" do
    for {name, open, piece, excerpt} <- [
          {"open brackets", "", "<", String.duplicate("<", 600)},
          {"ampersands", "", "&", String.duplicate("&", 600)},
          {"open references", "", "&#", String.duplicate("&#", 300)},
          {"line breaks", "", "a \n", String.trim(String.duplicate("a ", 300))},
          {"open comments", "", "<!--", nil},
          {"nested tags", "", "<b><i>", nil},
          {"an open quote", ~s(<a title="), "x", nil},
          {"a script almost closed", "<script>", "</scrip", nil}
        ] do
      [once, twice] = for n <- [4_000, 8_000], do: open <> String.duplicate(piece, n)
      assert Text.excerpt(once) == excerpt, name

      assert reductions(fn -> Text.excerpt(twice) end) <
               3 * reductions(fn -> Text.excerpt(once) end),
             name
    end
  end
end
