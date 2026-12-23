defmodule PortfolixirWeb.JsonDepthTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.JsonDepth

  # User story (security review 2026-10-12, H02):
  # As the operator whose instance answers on the network,
  # I want a JSON text nested past 100 levels refused before it is decoded,
  # so that a small message cannot cost the decoder time and memory far
  # beyond its size.
  #
  # Acceptance criteria:
  # - Lists and objects count alike, and only what is open at once counts.
  # - A bracket inside a string never counts, wherever the string ends.
  # - A text that is no JSON is the decoder's to refuse.
  test "a text nested past 100 levels is refused, and never reaches the decoder" do
    rows = [
      {"99 lists", nested(99), :decoded},
      {"100 lists", nested(100), :decoded},
      {"101 lists", nested(101), :too_deep},
      {"100 objects", nested(100, ~s({"a":), "}"), :decoded},
      {"101 objects", nested(101, ~s({"a":), "}"), :too_deep},
      {"99 lists in an object", ~s({"a":#{nested(99)}}), :decoded},
      {"100 lists in an object", ~s({"a":#{nested(100)}}), :too_deep},
      {"200 lists side by side", "[" <> String.duplicate("[],", 200) <> "[]]", :decoded},
      {"101 brackets in a string", ~s(["#{open(101)}"]), :decoded},
      {"101 brackets after an escaped quote", ~s(["\\"#{open(101)}"]), :decoded},
      {"101 lists after an escaped backslash", ~s(["\\\\",#{nested(101)}]), :too_deep},
      {"101 lists never closed", open(101), :too_deep},
      {"a string never closed", ~s(["a), :no_json},
      {"nothing", "", :no_json}
    ]

    wrong =
      for {name, json, expected} <- rows, (got = answer(json)) != expected, do: {name, got}

    assert wrong == []
  end

  # Both functions must agree; what is decoded is what the JSON library makes
  # of the text.
  defp answer(json) do
    case {JsonDepth.within_bound?(json), decode(json)} do
      {false, :too_deep} -> :too_deep
      {true, answer} when answer in [:decoded, :no_json] -> answer
      disagree -> disagree
    end
  end

  defp decode(json) do
    if JsonDepth.decode!(json) == Jason.decode!(json), do: :decoded, else: :changed
  rescue
    JsonDepth.TooDeepError -> :too_deep
    Jason.DecodeError -> :no_json
  end

  defp nested(levels, open \\ "[", close \\ "]"),
    do: String.duplicate(open, levels) <> "1" <> String.duplicate(close, levels)

  defp open(levels), do: String.duplicate("[", levels)
end
