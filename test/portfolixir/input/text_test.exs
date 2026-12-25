defmodule Portfolixir.Input.TextTest do
  # E25 S4, G24 and G17 (#889): text the changesets accepted but PostgreSQL
  # refuses (a NUL character, a name longer than its column counted in code
  # points rather than graphemes) raised in the database instead of answering
  # a field error. One text rule is shared by every writer and mirrored in the
  # import parsers.
  use ExUnit.Case, async: true

  import Ecto.Changeset

  alias Portfolixir.Input.Text
  alias Portfolixir.InvisibleText

  defp errors(value, opts) do
    {%{}, %{name: :string}}
    |> cast(%{"name" => value}, [:name])
    |> Text.validate(:name, opts)
    |> Map.fetch!(:errors)
  end

  # One character by its code point: the source file carries no invisible
  # character itself (the repository's pre-commit hook refuses them).
  defp c(code_point), do: <<code_point::utf8>>

  # User story:
  # As an operator or agent naming a record,
  # I want a name the database cannot store to be refused with a field error,
  # so that a stray control character or an over-long pasted name never ends
  # the request with a server error.
  #
  # Acceptance criteria:
  # - A single-line value refuses NUL, every other C0 and C1 control
  #   character and DEL, and keeps the characters beside them; a multi-line
  #   value keeps tab, line feed and carriage return.
  # - A single-line value refuses Unicode's line separator (U+2028) and
  #   paragraph separator (U+2029) too, a line break by any other name; a
  #   multi-line value keeps them (ADR-0054 §4: a single-line field is one
  #   line; Sprint 28's closing act, NL4).
  # - The length bound counts code points, the unit of a varchar column, so a
  #   name of many combining marks is measured the way the database does.
  # - A value that is not valid UTF-8 is refused.
  # - A value refused twice over names its length (security review
  #   2026-10-12, H55).
  # - check/2 and a changeset give the same verdict.
  test "a value is stored or refused for one named reason" do
    # Three code points, one grapheme.
    combined = "e" <> c(0x0301) <> c(0x0301)
    assert String.length(combined) == 1

    notes = "line one\nline two\r\n\tindented"
    one_line = "must not contain control characters or line breaks"
    many_lines = "must not contain control characters other than tabs and line breaks"
    encoding = "must be valid UTF-8 text"
    too_long = "should be at most %{count} character(s)"

    invisible =
      "must not contain invisible characters (%{characters}); retype the text without them"

    for {opts, answer, message, values} <- [
          {[], :ok, nil, ["", "Café Growth ETF", String.duplicate("a", 256)]},
          {[], {:error, :control_characters}, one_line,
           ["a\u0000b", "a\u0007b", "a\nb", "a\tb", "a\u007Fb", "a\u0085b", notes] ++
             ["line one\u2028line two", "line one\u2029line two"]},
          {[], {:error, :invalid_encoding}, encoding, [<<0xFF>>, <<"ab", 0xFE, "cd">>]},
          {[], {:error, :invisible_characters}, invisible, ["Zero" <> c(0x200B) <> "width"]},
          {[multiline: true], :ok, nil, [notes, "line one\u2028line two\u2029"]},
          {[multiline: true], {:error, :control_characters}, many_lines,
           ["a\u0000b", "a\u0007b", "a\u001Bb", "a\u007Fb", "a\u0085b"]},
          {[multiline: true], {:error, :invalid_encoding}, encoding, [<<0xFF>>]},
          {[multiline: true], {:error, :invisible_characters}, invisible,
           [c(0x202E) <> "right to left"]},
          {[max: 5], :ok, nil,
           [String.duplicate("é", 5), String.duplicate("𝔘", 5), combined <> "ab"]},
          {[max: 5], {:error, :too_long}, too_long,
           [String.duplicate("é", 6), String.duplicate("𝔘", 6), combined <> combined, notes] ++
             ["Zero" <> c(0x200B) <> "width", "abcde\n"]},
          {[max: 5], {:error, :control_characters}, one_line, ["a\u0000b"]},
          {[max: 5], {:error, :invalid_encoding}, encoding, [<<0xFF>>]},
          {[multiline: true, max: 5], :ok, nil, ["a\nb"]},
          {[multiline: true, max: 5], {:error, :too_long}, too_long, [notes, "abcd\n\n"]},
          {[max: 255], :ok, nil,
           [
             String.duplicate("a", 255),
             String.duplicate("€", 255),
             String.duplicate(combined, 85)
           ]},
          {[max: 255], {:error, :too_long}, too_long,
           [String.duplicate("a", 256), String.duplicate("€", 256)] ++
             [String.duplicate(combined, 100)]}
        ],
        value <- values do
      name = "#{inspect(value)} #{inspect(opts)}"
      assert Text.check(value, opts) == answer, name

      assert Enum.map(errors(value, opts), fn {:name, {text, _}} -> text end) ==
               List.wrap(message),
             name
    end
  end

  test "every control character is refused, line breaks and tabs only on one line" do
    one_line = [max: 255]
    several = [multiline: true]
    refused = {:error, :control_characters}

    # What a changeset accepts, and what check/2 answers.
    verdict = fn text, opts -> {errors(text, opts) == [], Text.check(text, opts)} end

    for code_point <- Enum.concat(0x00..0x1F, 0x7F..0x9F), text = "a" <> c(code_point) <> "b" do
      name = inspect(text)
      assert verdict.(text, one_line) == {false, refused}, "#{name} on one line"

      assert verdict.(text, several) ==
               if(code_point in ~c"\t\n\r", do: {true, :ok}, else: {false, refused}),
             "#{name} in text of several lines"
    end

    # Their neighbours are a space, a tilde and a no-break space.
    for code_point <- [0x20, 0x7E, 0xA0], text = "a" <> c(code_point) <> "b" do
      assert verdict.(text, one_line) == {true, :ok}, inspect(text)
    end
  end

  # User story (security review 2026-10-12, H55):
  # As the operator or agent sending text to any writer,
  # I want an over-long value refused by its size before it is scanned,
  # so that one large field costs a bounded amount of work and memory.
  #
  # Acceptance criteria:
  # - A value of more bytes than its bound can hold is refused at once; one
  #   of fewer after a walk that builds no list, within a small heap.
  # - The walk counts code points, and a byte that starts none as one.
  test "an over-long value is refused within a small heap" do
    for {value, count} <- [
          {"", 0},
          {"e" <> c(0x0301) <> "€𝔘", 4},
          {<<0xC3>>, 1},
          {<<"a", 0xF0, 0x9F>>, 3},
          {<<"ab", 0xFE, "cd">>, 5}
        ] do
      assert Text.codepoint_length(value) == count, inspect(value)
    end

    # Eight million code points of three bytes each.
    value = String.duplicate("€", 8_000_000)
    test_pid = self()

    {pid, ref} =
      spawn_monitor(fn ->
        Process.flag(:max_heap_size, %{size: 2_000_000, kill: true, error_logger: false})

        for opts <- [[max: 255], [multiline: true, max: 7_000_000]],
            do: send(test_pid, {:answer, Text.check(value, opts)})
      end)

    assert_receive {:DOWN, ^ref, :process, ^pid, reason}, 5_000
    assert reason == :normal, "the check was killed: #{inspect(reason)}"
    assert_received {:answer, {:error, :too_long}}
    assert_received {:answer, {:error, :too_long}}
  end

  # User story (E25 S4, G17, #889):
  # As an operator whose plan or portfolio has a long name,
  # I want a name derived from it cut to its bound between two characters,
  # so that a copy or a seeded bucket is stored under a name I can read.
  #
  # Acceptance criteria:
  # - The bound counts code points, and what is left out is never part of a
  #   character.
  test "a text is cut to its bound without splitting a character" do
    combined = "e" <> c(0x0301) <> c(0x0301)

    for {what, text, max, cut} <- [
          {"short enough", "Growth", 120, "Growth"},
          {"as long as the bound", "Growth", 6, "Growth"},
          {"one too long", "Growth", 5, "Growt"},
          {"a character that fits", "a" <> combined, 4, "a" <> combined},
          {"one that fits in part", String.duplicate(combined, 10), 10,
           String.duplicate(combined, 3)},
          {"no room", "Growth", 0, ""}
        ] do
      assert {what, Text.truncate(text, max)} == {what, cut}
    end
  end

  # User story (E25 S4, G24):
  # As an agent storing attributes of its own on a security,
  # I want every key and every text of them judged, however deep it stands,
  # so that no part the database cannot store fails the whole write.
  test "check_map/2 judges every key and text value of a free-form map at any depth" do
    assert Text.check_map(%{"sector" => "Tech", "rank" => 3, "listed" => true, "gone" => nil}) ==
             :ok

    assert Text.check_map(%{"summary" => "line one\nline two\ttab"}) == :ok
    assert Text.check_map(%{"a" => %{"b" => ["ok", 1]}}) == :ok

    assert Text.check_map(%{"sector" => "Tech\u0000"}) == {:error, :control_characters}

    assert Text.check_map(%{"a" => %{"b" => ["ok", "bad\u0000"]}}) ==
             {:error, :control_characters}

    for {name, bad_key, refusal} <- [
          {"a control character", "b\u0000", :control_characters},
          {"a line break", "line\nbreak", :control_characters},
          {"an invisible character", "b" <> c(0x200B), :invisible_characters},
          {"a key past the bound", String.duplicate("k", 256), :too_long},
          {"a key that is not text", 1, :invalid_key}
        ],
        {place, map} <- [
          {"the outermost map", %{bad_key => 1}},
          {"a map in a map", %{"a" => %{bad_key => 1}}},
          {"a map in a list", %{"a" => ["ok", %{"b" => 1}, %{bad_key => 1}]}},
          {"a map in a list of lists", %{"a" => [[%{bad_key => 1}]]}}
        ] do
      assert Text.check_map(map) == {:error, refusal}, "#{name} in #{place}"
    end
  end

  # User story (E25 S4, G24; S7, G20):
  # As the operator whose text a writer refused,
  # I want the field error to say what it refused, in words,
  # so that I can fix the value without guessing at characters I cannot
  # see.
  #
  # Acceptance criteria:
  # - Without options a changeset's value is one-line text: a line break is
  #   refused as a control character or line break.
  # - An invisible-character refusal names at most five distinct characters
  #   by code point, then an ellipsis.
  # - A free-form map's refusal says what is wrong: a key that is not text,
  #   a value that is not UTF-8, an invisible character.
  # - A value that is not text (a number) is not the text rule's to judge;
  #   text that is not UTF-8 is escaped as it is, for check/2 to refuse.
  test "each refusal says what it refused" do
    plain =
      {%{}, %{name: :string}}
      |> cast(%{"name" => "line\nbreak"}, [:name])
      |> Text.validate(:name)

    assert [name: {"must not contain control characters or line breaks", _}] = plain.errors

    six = Enum.map_join([0x200B, 0x00AD, 0x2060, 0xFEFF, 0x200F, 0x2066], "x", &c/1)
    [name: {_message, keys}] = errors(six, max: 255)
    assert keys[:characters] == "U+200B, U+00AD, U+2060, U+FEFF, U+200F, …"

    map_error = fn attributes ->
      {%{}, %{attributes: :map}}
      |> cast(%{"attributes" => attributes}, [:attributes])
      |> Text.validate_map(:attributes)
      |> Map.fetch!(:errors)
      |> Keyword.fetch!(:attributes)
      |> elem(0)
    end

    assert map_error.(%{1 => "one"}) == "must have text keys"
    assert map_error.(%{"note" => <<0xFF>>}) == "must be valid UTF-8 text"

    assert map_error.(%{"note" => "zero" <> c(0x200B) <> "width"}) ==
             "must not contain invisible characters (format, bidirectional or tag characters)"

    assert Text.check(42, max: 1) == :ok
    assert Text.escape_invisible(<<0xFF>> <> c(0x200B)) == <<0xFF>> <> c(0x200B)
  end

  # User story (E25 S7, G20):
  # As an operator whose agent reads what is stored — research entries,
  # rule and event notes, names, imported rows —
  # I want text that carries characters I cannot see refused where it is
  # written,
  # so that no hidden instruction survives my review of an append-only
  # record because it renders as nothing on my screen.
  #
  # Acceptance criteria:
  # - Refused, with a field error naming the characters by code point: the
  #   Unicode tag characters (U+E0000-U+E007F), the bidirectional controls
  #   (U+061C, U+200E, U+200F, U+202A-U+202E, U+2066-U+2069), the other
  #   invisible format characters (the soft hyphen U+00AD, U+180E,
  #   U+200B-U+200D, U+2060-U+2065, U+206A-U+206F, U+FEFF, U+FFF9-U+FFFB,
  #   U+1BCA0-U+1BCA3, U+1D173-U+1D17A) and a run of two or more variation
  #   selectors.
  # - A single variation selector (an emoji's presentation) passes, and so
  #   does visible text in any script.
  # - The rule is part of the one text rule every writer meets: check/2,
  #   validate/3 and the free-form map check all refuse it.
  test "invisible characters are refused, named by code point; one variation selector passes" do
    for {code_points, named} <- [
          {[0x200B], "U+200B"},
          {[0x00AD], "U+00AD"},
          {[0x200D], "U+200D"},
          {[0x200C], "U+200C"},
          {[0x2060], "U+2060"},
          {[0xFEFF], "U+FEFF"},
          {[0x061C], "U+061C"},
          {[0x200F], "U+200F"},
          {[0x202E], "U+202E"},
          {[0x2066, 0x2069], "U+2066, U+2069"},
          {[0x180E], "U+180E"},
          {[0xFFF9], "U+FFF9"},
          {[0xE0001, 0xE0041, 0xE007F], "U+E0001, U+E0041, U+E007F"},
          {[0x1BCA0], "U+1BCA0"},
          {[0x1D173], "U+1D173"},
          {[0xFE00, 0xFE01], "U+FE00, U+FE01"},
          {[0xE0100, 0xE0101, 0xE0102], "U+E0100, U+E0101, U+E0102"},
          # Each character once, in the order found.
          {[0x200B, 0x200B, 0x00AD], "U+200B, U+00AD"}
        ] do
      text = "word" <> Enum.map_join(code_points, &c/1) <> "word"
      assert Text.check(text, multiline: true) == {:error, :invisible_characters}, named
      assert [name: {_message, keys}] = errors(text, max: 255)
      assert keys[:characters] == named
      assert keys[:validation] == :text, named
      assert Text.check_map(%{"sector" => text}) == {:error, :invisible_characters}, named
      assert Text.check_map(%{text => "Tech"}) == {:error, :invisible_characters}, named
    end

    for visible <- [
          "heart " <> c(0x2764) <> c(0xFE0F),
          "Gr" <> c(0xFC) <> c(0xDF) <> "e, " <> c(0x682A) <> c(0x5F0F) <> ", " <> c(0x05E2),
          "tab\tand\nline"
        ] do
      assert Text.check(visible, multiline: true) == :ok, inspect(visible)
    end
  end

  # User story (E25 S7, G20; pick G12.2 = B, board 12-e25-new-marks; the
  # emoji of the review round, S7E-3):
  # As the operator reading a record stored before the refusal existed,
  # I want the characters I cannot see counted and spelled out,
  # so that the screen can say how many there are and show where, the way the
  # MCP companion spells them for the agent.
  #
  # Acceptance criteria:
  # - A zero-width joiner is refused unless it joins two pictographs, the
  #   emoji I see as one glyph: a person at a laptop, a family, the rainbow
  #   flag.
  # - invisible_count/1 counts every refused code point (each selector of a
  #   run, never a single one).
  # - escape_invisible/1 replaces each by "[U+XXXX]" (upper-case hex, at
  #   least four digits) and leaves every other character as it is.
  # - Both agree with the shared cases the companion's escape is pinned to
  #   (mcp-server/test/fixtures/invisible-text.json).
  # - Between two letters every code point of the fixture's `refused` list is
  #   refused, on one line and on several, counted once and spelled; no other
  #   character is.
  test "each invisible character of the shared list is refused, and no other character" do
    refused = InvisibleText.refused()

    passed =
      for code_point <- refused,
          text = "a" <> c(code_point) <> "b",
          spelled = "U+" <> String.pad_leading(Integer.to_string(code_point, 16), 4, "0"),
          seen = [
            Text.check(text, max: 255),
            Text.check(text, multiline: true),
            Text.invisible_count(text),
            Text.escape_invisible(text)
          ],
          invisible = {:error, :invisible_characters},
          seen != [invisible, invisible, 1, "a[#{spelled}]b"],
          do: {spelled, seen}

    assert passed == []

    listed = MapSet.new(refused)

    others =
      for code_point <- Enum.concat(0x00..0xD7FF, 0xE000..0x10FFFF),
          code_point not in listed,
          into: "",
          do: <<?a, code_point::utf8>>

    assert Text.invisible_characters(others) == []
  end

  test "invisible characters are counted and escaped the way the companion escapes them" do
    assert Text.invisible_count(nil) == 0

    cases = InvisibleText.cases()
    assert length(cases) >= 10

    for row <- cases do
      assert %{"input" => input, "escaped" => escaped, "count" => count} = row
      assert Text.escape_invisible(input) == escaped, inspect(input)
      assert Text.invisible_count(input) == count, inspect(input)

      assert Text.check(input, multiline: true) ==
               if(count == 0, do: :ok, else: {:error, :invisible_characters})
    end
  end
end
