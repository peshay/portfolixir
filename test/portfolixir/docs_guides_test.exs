defmodule Portfolixir.DocsGuidesTest do
  use ExUnit.Case, async: true

  @po "priv/gettext/de/LC_MESSAGES/default.po"

  # The guides without one marked list of steps, and what they are instead.
  @without_mark %{
    "buckets-and-views" => "four use cases, each with steps of its own",
    "own-rules" => "a chapter per question around one list of steps",
    "widgets" => "the catalogue of the widgets, without steps"
  }

  # What stands on the screen where a string has a variable, beside the names
  # a guide makes up: the built-in view, and the unit of a line.
  @shown ["Everything", "Alles", "%", "pp", "Pp"]

  # User story (Sprint 36 G1–G4, board 02 A; the test review, G-109, G-110):
  # As a newcomer who follows a guide step by step,
  # I want every button, tab and field it names to read exactly as it does on
  # my screen, in my language,
  # so that I find it without guessing.
  #
  # Acceptance criteria:
  # - Every page of the guides, English and German, is a guide (`kind:
  #   guide`). Its steps are one numbered list marked `{: .doc-steps}`, or it
  #   is named with what it is instead.
  # - Every label a step or a bullet quotes ("…" in English, „…“ in German)
  #   or names in bold is a string of the app's translation catalogue, over a
  #   line's end or not: the English an msgid, the German an msgstr. The bold
  #   that opens a step is its action, the bold sentence that opens a bullet
  #   its heading.
  # - A name the guide makes up (in backticks) stands for the string's
  #   variable ("Buckets for My wealth"), a string that ends in one may be
  #   named without it ("Show the retired rules"), and the "+" the page draws
  #   before a word is left aside ("+ View").
  test "every label a guide names is the screen's own, in its language" do
    known = catalogue()

    for {language, folder} <- [en: "docs/guides", de: "docs/de/guides"] do
      paths = Path.wildcard("#{folder}/*.md")
      assert paths != [], folder

      for path <- paths, slug = Path.basename(path, ".md"), text = File.read!(path) do
        assert text =~ ~r/^kind: guide$/m, "#{path}: not a guide"

        assert marked?(text) != is_map_key(@without_mark, slug),
               "#{path}: its steps are one numbered list marked {: .doc-steps}, or " <>
                 "@without_mark says what the page is instead"

        assert labels(text, slug, language) != [], "#{path}: names no label"

        unknown = unknown(text, slug, language, known)
        assert unknown == [], "#{path}: labels that are not in #{@po}: #{inspect(unknown)}"
      end
    end
  end

  # The check above, attacked: a name the app does not have is refused in a
  # step and in a bullet, quoted or in bold, broken over two lines or not,
  # beside names it has.
  test "a label the app does not have is refused" do
    known = catalogue()

    use_case = """
    Under **No step**, nothing is read.

    1. Under **2. Views**, click **+ View** and type `My wealth`. Click **Edit view
       buckets**; the dialog **Buckets for My wealth** opens. Press "Store the
       view".

    - **What a bullet is about.** Rename it on **Views** (**Rename
      view**).
    """

    assert unknown(use_case, "buckets-and-views", :en, known) ==
             ["Store the view", "2. Views", "Edit view buckets", "Rename view"]

    steps = """
    - **An account.** Its "Name of the
      account" is yours.

    1. **Open the page.** Under "Maintenance", choose "Views".

       - **By hand**, with "Add view" or **Store it**.

       Then press "Save the
       view" and pick "Wealth → Hazard".
    {: .doc-steps}
    """

    assert marked?(steps)

    assert unknown(steps, "new-guide", :en, known) ==
             ["Name of the account", "Save the view", "Wealth → Hazard", "Store it"]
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
  #   as default" stands in the view's ⋮ menu, and the mark "Default" moves to
  #   its row.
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
             "In the sidebar, under \"Dashboards\", choose \"Allocation & targets\"."
           ]},
          {"docs/de/guides/targets.md",
           [
             "„In Kategorie verschieben“",
             "die du leer lässt, zählt mit der Summe der Ziele ihrer Unterkategorien",
             "„Cash-Ziel der Ansicht“",
             "„Cash-Ziel speichern“",
             "Die Spalte „Drift“ zeigt sie als Betrag",
             "Nur die Zeile Cash hat ein Soll",
             "Wähle in der Seitenleiste unter „Dashboards“ den Eintrag „Allokation & Ziele“."
           ]},
          {"docs/guides/buckets-and-views.md",
           [
             "Click **+ View**, type `My wealth` into **New view**",
             "Open the ⋮ menu at the end of the new row (**Actions for My wealth**)",
             "clear **Include all buckets**, then check `Mine` under **Include buckets**",
             "choose **Set as default**; the mark **Default** moves to its row",
             "open the ⋮ menu of the strategy view, choose **Edit buckets**"
           ]},
          {"docs/de/guides/buckets-and-views.md",
           [
             "Klicke **+ Ansicht**, tippe `Mein Vermögen` in **Neue Ansicht**",
             "Öffne das ⋮-Menü am Ende der neuen Zeile (**Aktionen für Mein Vermögen**)",
             "**Alle Buckets einbeziehen** und hake dann `Meins` unter **Buckets einbeziehen** an",
             "wähle **Als Standard festlegen**; der Vermerk **Standard** wandert in diese Zeile",
             "das ⋮-Menü der Strategie-Ansicht, wähle **Buckets bearbeiten**"
           ]},
          # The newcomer looked for the wealth multiple and found it only in
          # the folded rules: the first task names every figure of the
          # section „Key figures“.
          {"docs/handbook/wealth.md",
           ["the invested capital and the wealth multiple](#holdings-and-allocation)"]},
          {"docs/de/handbook/wealth.md",
           ["eingesetztes Kapital und Vermögens-Multiplikator](#bestände-und-allokation)"]}
        ] do
      flat = path |> File.read!() |> String.replace(~r/\s+/, " ")

      for fragment <- fragments do
        assert flat =~ fragment, "#{path}: #{fragment}"
      end
    end
  end

  defp marked?(text), do: text =~ ~r/^1\. .+\n\{: \.doc-steps\}\n/ms

  defp unknown(text, slug, language, known) do
    made_up = ~r/`([^`\n]+)`/ |> Regex.scan(text, capture: :all_but_first) |> List.flatten()

    Enum.reject(labels(text, slug, language), fn label ->
      label |> String.split(" → ") |> Enum.all?(&on_screen?(&1, known[language], made_up))
    end)
  end

  # A label without a letter is a figure ("7,5").
  defp on_screen?(label, known, made_up) do
    word = String.replace_prefix(label, "+ ", "")

    MapSet.member?(known, label) or MapSet.member?(known, word) or not (label =~ ~r/\p{L}/u) or
      Enum.any?(made_up ++ @shown, &MapSet.member?(known, String.replace(word, &1, "…")))
  end

  # What the steps and bullets of a guide quote, then what they name in bold.
  # The bullets on rules of one's own quote rules in a person's words, and the
  # catalogue's bold words are sizes and forms of a widget.
  defp labels(text, slug, language) do
    items = items(text)
    quoting = if slug == "own-rules", do: Enum.filter(items, &(&1 =~ ~r/\A\d/)), else: items
    naming = if slug == "widgets", do: [], else: Enum.map(items, &without_heading(&1, text))
    quoted = if language == :en, do: ~r/"([^"]+)"/, else: ~r/„([^“]+)“/

    for {items, label} <- [{quoting, quoted}, {naming, ~r/\*\*([^*]+)\*\*/}],
        item <- items,
        [name] <- Regex.scan(label, String.replace(item, ~r/\s+/, " "), capture: :all_but_first),
        do: name
  end

  # Each list item whole, its paragraphs and inner bullets with it, without
  # the pictures' include tags (their alt and caption are no labels).
  defp items(text) do
    text = String.replace(text, ~r/\{%.*?%\}|<!--.*?-->/s, "")

    ~r/^(?:\d+\.|-) .*(?:\n(?: {2,}.*|(?=\n {2,})))*/m |> Regex.scan(text) |> List.flatten()
  end

  defp without_heading(item, text) do
    heading =
      if marked?(text),
        do: ~r/^ *(?:\d+\.|-) \*\*[^*]+\*\*/m,
        else: ~r/^ *- \*\*[^*]+[.?]\*\*/m

    String.replace(item, heading, "")
  end

  # The app's strings in each language, as a guide may name them.
  defp catalogue do
    messages = Expo.PO.parse_file!(@po).messages

    %{
      en: named(for m <- messages, id <- [m.msgid, Map.get(m, :msgid_plural)], id, do: id),
      de: named(Enum.flat_map(messages, &forms(&1.msgstr)))
    }
  end

  defp forms(%{} = plural), do: Map.values(plural)
  defp forms(text), do: [text]

  defp named(strings) do
    for string <- strings,
        text = string |> IO.iodata_to_binary() |> String.replace("\u00AD", ""),
        name <- [
          text,
          String.replace(text, ~r/%\{\w+\}/, "…"),
          String.replace(text, ~r/\s*[:(]?\s*%\{\w+\}\)?\z/, "")
        ],
        name != "",
        into: MapSet.new(),
        do: name
  end
end
