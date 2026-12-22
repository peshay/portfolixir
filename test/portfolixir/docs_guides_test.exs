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

  # User story:
  # As an operator who follows the buckets-and-views guide click by click,
  # I want every control it names in bold to read exactly as it does on my
  # screen, in my language,
  # so that I find the button, the menu and the dialog it sends me to.
  #
  # Acceptance criteria:
  # - In the guide's numbered steps and bullets, bold names a control and
  #   nothing else; only the bold sentence that opens a bullet is its heading.
  # - Every such name is a string of the app's translation catalogue: the
  #   English an msgid, the German an msgstr.
  # - A name the guide makes up (in backticks) stands for the string's
  #   variable ("Buckets for My wealth"), and the "+" the page draws before a
  #   word is left aside ("+ View").
  test "every control the buckets-and-views guide names in bold is the screen's own" do
    {msgids, msgstrs} = catalogue()

    for {lang, path, _pattern, known} <- variants("buckets-and-views", msgids, msgstrs) do
      text = File.read!(path)
      assert bold_controls(text) != [], "#{path}: the steps name no control in bold"

      assert unknown_controls(text, known) == [],
             "#{path}: #{lang} controls that are not in #{@po}: " <>
               inspect(unknown_controls(text, known))
    end
  end

  # The check above, attacked: a name the app does not have is refused in a
  # step and in a bullet, broken over two lines or not, beside names it has.
  test "a bold control the app does not have is refused" do
    {msgids, _msgstrs} = catalogue()

    guide = """
    Under **No step**, nothing is read.

    1. Under **2. Views**, click **+ View** and type `My wealth`. Click **Edit view
       buckets**; the dialog **Buckets for My wealth** opens.

    - **What a bullet is about.** Rename it on **Views** (**Rename
      view**).
    """

    assert unknown_controls(guide, msgids) == ["2. Views", "Edit view buckets", "Rename view"]
  end

  # Sprint 36's closing act ran the guides against a running app (the
  # correctness hunter) and had a newcomer follow them in German (the UAT
  # persona). Where a guide said something the app does not do, or left out
  # the way a reader needed:
  #
  # Acceptance criteria:
  # - install: on a phone the sidebar is a bar whose "More" holds
  #   "Maintenance"; a computer without Docker is pointed to the README's
  #   run from source.
  # - first-import: a refusal carries its remedy only where the app names
  #   one; a renamed account is offered as "+ Create new" when every row
  #   carries the new name, and the whole history counts again.
  # - targets: a security can be filed by selecting its row and "Move to
  #   category", not only by dragging; the Drift column shows an
  #   amount, not a weight beside it; a view with a cash target and no plan
  #   for the tree shows a target in the Cash row only; Wealth's tab
  #   "Allocation & targets" opens the dashboard of that name.
  # - targets, since Sprint 37 (D1; ADR-0040, amendment of 2026-12-05): a
  #   parent category left empty counts with the sum of its sub-categories'
  #   targets, where the guide told the reader to type that sum because
  #   Wealth gave an empty parent no target; the cash target is typed in the
  #   view's own row, not at the plan's foot.
  # - buckets-and-views: "New view" appears behind "+ View"; a view's buckets
  #   are edited from its row's menu; a new view includes every bucket, so
  #   "Include buckets" appears once "Include all buckets" is cleared; "Set
  #   as default" stands beside the row of views, and "Default view" is the
  #   mark that takes its place.
  # - The Wealth look-up page's first task names every figure of the band
  #   at the top, the wealth multiple among them.
  test "the guides say what the app does where the closing act found them wrong" do
    for {path, fragments} <- [
          {"docs/guides/install.md",
           [
             "\"More\", which opens the other pages, the \"Maintenance\" group",
             "#run-from-source"
           ]},
          {"docs/de/guides/install.md",
           [
             "„Mehr“, das die übrigen Seiten öffnet, darunter die Gruppe „Pflege“",
             "#run-from-source"
           ]},
          {"docs/guides/first-import.md",
           [
             "its remedy where the app names one",
             "\"+ Create new\"",
             "counts the whole history again"
           ]},
          {"docs/de/guides/first-import.md",
           [
             "der Abhilfe, wo die App eine nennt",
             "„+ Neu anlegen“",
             "zählt die ganze Historie noch einmal"
           ]},
          {"docs/guides/targets.md",
           [
             "\"Move to category\"",
             "that you leave empty counts with the sum of its sub-categories' targets",
             "\"Cash target of the view\"",
             "\"Save cash target\"",
             "The \"Drift\" column shows it as an amount",
             "Only the Cash row has a target",
             "it opens the dashboard of that name"
           ]},
          {"docs/de/guides/targets.md",
           [
             "„In Kategorie verschieben“",
             "die du leer lässt, zählt mit der Summe der Ziele ihrer Unterkategorien",
             "„Cash-Ziel der Ansicht“",
             "„Cash-Ziel speichern“",
             "Die Spalte „Drift“ zeigt sie als Betrag",
             "Nur die Zeile Cash hat ein Soll",
             "Er öffnet das Dashboard dieses Namens"
           ]},
          {"docs/guides/buckets-and-views.md",
           [
             "Click **+ View**, type `My wealth` into **New view**",
             "Open the ⋮ menu at the end of the new row (**Actions for My wealth**)",
             "clear **Include all buckets**, then check `Mine` under **Include buckets**",
             "**Set as default** beside that row; the mark **Default view** takes its place",
             "open the ⋮ menu of the strategy view, choose **Edit buckets**"
           ]},
          {"docs/de/guides/buckets-and-views.md",
           [
             "Klicke **+ Ansicht**, tippe `Mein Vermögen` in **Neue Ansicht**",
             "Öffne das ⋮-Menü am Ende der neuen Zeile (**Aktionen für Mein Vermögen**)",
             "**Alle Buckets einbeziehen** und hake dann `Meins` unter **Buckets einbeziehen** an",
             "**Als Standard festlegen** neben dieser Reihe; an seine Stelle tritt der Vermerk **Standard-Ansicht**",
             "das ⋮-Menü der Strategie-Ansicht, wähle **Buckets bearbeiten**"
           ]},
          # The newcomer looked for the wealth multiple on the Wealth page
          # and found it only in the folded rules: the first task names
          # every figure of the band at the top.
          {"docs/handbook/wealth.md",
           ["the invested capital and the wealth multiple](#wealth-page)"]},
          {"docs/de/handbook/wealth.md",
           ["eingesetztes Kapital und Vermögens-Multiplikator](#vermögens-seite)"]}
        ] do
      flat = path |> File.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert flat =~ fragment, "#{path}: #{fragment}"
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

  defp unknown_controls(text, known) do
    known = MapSet.new(known, &String.replace(&1, ~r/%\{\w+\}/, "…"))
    names = ~r/`([^`\n]+)`/ |> Regex.scan(text, capture: :all_but_first) |> List.flatten()

    Enum.reject(bold_controls(text), fn label ->
      word = String.replace_prefix(label, "+ ", "")

      MapSet.member?(known, word) or
        Enum.any?(names, &MapSet.member?(known, String.replace(word, &1, "…")))
    end)
  end

  # What the list items name in bold, without the sentence that opens a
  # bullet as its heading.
  defp bold_controls(text) do
    for [item] <- Regex.scan(~r/^(?:\d+\.|-) .*(?:\n {2,}.*)*/m, text),
        flat = String.replace(item, ~r/\s+/, " "),
        body = String.replace(flat, ~r/\A- \*\*[^*]+[.?]\*\*/, ""),
        [label] <- Regex.scan(~r/\*\*([^*]+)\*\*/, body, capture: :all_but_first),
        do: label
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
