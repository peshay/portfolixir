defmodule Portfolixir.DocsGuidesTest do
  use ExUnit.Case, async: true

  @guides ~w(install first-import targets connect-agent)
  @po "priv/gettext/de/LC_MESSAGES/default.po"

  # User story (Sprint 36 G1–G4, board 02 A):
  # As a newcomer who follows a guide step by step,
  # I want every button, tab and field a step names to read exactly as it
  # does on my screen, in my language,
  # so that I find it without guessing.
  #
  # Acceptance criteria:
  # - Each of the four guides exists in English and German, as a guide
  #   (`kind: guide`) whose steps are one numbered list marked
  #   `{: .doc-steps}`.
  # - Every label a step quotes ("…" in English, „…“ in German) is a string
  #   of the app's translation catalogue: the English an msgid, the German an
  #   msgstr (a soft hyphen in the catalogue aside).
  test "every label a guide's steps quote is the screen's own, in its language" do
    {msgids, msgstrs} = catalogue()

    for slug <- @guides, {lang, path, pattern, known} <- variants(slug, msgids, msgstrs) do
      text = File.read!(path)
      assert text =~ ~r/^kind: guide$/m, "#{path}: not a guide"

      labels = text |> steps(path) |> then(&Regex.scan(pattern, &1, capture: :all_but_first))
      assert labels != [], "#{path}: the steps quote no label"

      for [label] <- labels do
        assert MapSet.member?(known, label),
               "#{path}: the #{lang} label #{inspect(label)} is not in #{@po}"
      end
    end
  end

  defp variants(slug, msgids, msgstrs) do
    [
      {"English", "docs/guides/#{slug}.md", ~r/"([^"\n]+)"/, msgids},
      {"German", "docs/de/guides/#{slug}.md", ~r/„([^“\n]+)“/, msgstrs}
    ]
  end

  # The numbered steps, up to their `{: .doc-steps}` mark, without the
  # pictures' include tags (their alt and caption are no labels).
  defp steps(text, path) do
    with [before, _after] <- String.split(text, "\n{: .doc-steps}\n", parts: 2),
         [_intro, steps] <- Regex.split(~r/^1\. /m, before, parts: 2) do
      String.replace(steps, ~r/\{%.*?%\}/s, "")
    else
      _no_steps -> flunk("#{path}: no numbered steps marked {: .doc-steps}")
    end
  end

  defp catalogue do
    po = Expo.PO.parse_file!(@po)

    Enum.reduce(po.messages, {MapSet.new(), MapSet.new()}, fn message, {ids, strs} ->
      {MapSet.put(ids, flat(message.msgid)), MapSet.put(strs, flat(message.msgstr))}
    end)
  end

  defp flat(%{} = plural), do: plural |> Map.values() |> List.first() |> flat()
  defp flat(parts), do: parts |> IO.iodata_to_binary() |> String.replace("\u00AD", "")
end
