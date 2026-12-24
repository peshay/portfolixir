defmodule Portfolixir.LogEscapeTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LogEscape

  # User story (security review 2026-10-12, H69):
  # As the operator who reads the application's log in a terminal,
  # I want every control character on its way to the console written as a
  # visible escape,
  # so that nothing a request carries can forge a log line or send my
  # terminal an escape sequence.
  #
  # Acceptance criteria:
  # - The C0 controls and DEL are escaped, line feeds and tabs kept, whether
  #   the entry is a string or a format with its arguments.
  # - The same holds for the control characters above ASCII (N-31): the C1
  #   controls and Unicode's line and paragraph separators; other text above
  #   ASCII is unchanged.
  # - Bytes that are no UTF-8 are escaped one by one, so the entry is always
  #   text the console can print.
  test "a log entry's control characters are written as visible escapes" do
    entries = [
      {"C0 controls and DEL in a string",
       {:string, "entry\e]0;TITLE\a\e[31mRED\e[0m\rOVER\x7F\nnext\tline"},
       ~S"entry\x1B]0;TITLE\x07\x1B[31mRED\x1B[0m\x0DOVER\x7F" <> "\nnext\tline"},
      # An entry is looked at only when it holds a suspect byte, so each edge of
      # the C0 ranges stands alone once.
      {"NUL alone", {:string, "\x00"}, ~S"\x00"},
      {"a backspace alone", {:string, "\x08"}, ~S"\x08"},
      {"a vertical tab alone", {:string, "\x0B"}, ~S"\x0B"},
      {"a unit separator alone", {:string, "\x1F"}, ~S"\x1F"},
      {"DEL alone", {:string, "\x7F"}, ~S"\x7F"},
      {"C0 controls in a format's argument", {~c"format ~ts", ["\e[2K\e[1AHIDDEN"]},
       ~S"format \x1B[2K\x1B[1AHIDDEN"},
      {"C1 controls and separators in a string",
       {:string, "\u009B31mRED\u0085next\u009D0;TITLE\u009C\u2028line\u2029paragraph"},
       ~S"\u009B31mRED\u0085next\u009D0;TITLE\u009C\u2028line\u2029paragraph"},
      {"the first and the last C1 control in a format's argument",
       {~c"format ~ts", ["\u009B2K\u009B1AHIDDEN\u0080\u009F"]},
       ~S"format \u009B2K\u009B1AHIDDEN\u0080\u009F"},
      {"a charlist as a format's argument", {~c"charlist ~ts", [[0x9B, ?3, ?1, ?m, 0x2028, ?é]]},
       ~S"charlist \u009B31m\u2028é"},
      {"other text above ASCII", {:string, "Zürich 10 € \u00A0\u2027"},
       "Zürich 10 € \u00A0\u2027"},
      {"bytes that are no UTF-8", {:string, "bytes" <> <<0x9B, ?3, ?1, ?m, 0xC2>> <> "-end"},
       ~S"bytes\x9B31m\xC2-end"},
      {"a C1 control split across two parts", {:string, ["split", <<0xC2>>, <<0x9B>>, "-end"]},
       ~S"split\xC2\x9B-end"}
    ]

    assert for({name, entry, _text} <- entries, do: {name, written(entry)}) ==
             for({name, _entry, text} <- entries, do: {name, text})
  end

  # The text of the entry the filter hands on to the console's formatter.
  defp written(message) do
    %{msg: {:string, text}} =
      LogEscape.filter(%{level: :warning, meta: %{}, msg: message}, [])

    IO.chardata_to_string(text)
  end
end
