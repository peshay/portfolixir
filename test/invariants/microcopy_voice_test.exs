defmodule Portfolixir.Invariants.MicrocopyVoiceTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  @de "priv/gettext/de/LC_MESSAGES/default.po"
  @catalogs %{
    de: [@de, "priv/gettext/de/LC_MESSAGES/errors.po"],
    en: ["priv/gettext/default.pot", "priv/gettext/errors.pot"]
  }

  # {what no text says, the language it is said in, what a text must not hold}
  @unsaid [
    {"du", :de, ~r/\b(du|dich|dir|dein\w*|euch|eure\w*)\b/iu},
    # A capital where no sentence begins, so "Sie bleibt in der Summe" stays;
    # a modal verb after one that begins a sentence asks somebody.
    {"the formal Sie", :de,
     ~r/(?<=[\p{L}\p{N},)“%] )(Sie|Ihnen|Ihr|Ihre\w?)\b|\bSie (können|müssen|sollten|dürfen|möchten|wollen)\b/u},
    {"journalisiert", :de, ~r/journalisiert/i},
    {"you", :en, ~r/\byou(r|rs|rself|rselves)?\b/i},
    {"journaled", :en, ~r/\bjournal(l)?ed\b/i}
  ]
  @imperative "a du imperative"

  # Each catalog's messages, parsed once.
  setup_all do
    paths = @catalogs |> Map.values() |> List.flatten()
    %{messages: Map.new(paths, &{&1, Expo.PO.parse_file!(&1).messages})}
  end

  # The texts that say one of these today, {what, words only this text holds}.
  @open %{
    {@imperative, "leere dort sein Positionsziel"} =>
      "the delete preview's remedy; to be said in the infinitive",
    {"you", "Enter the details yourself"} =>
      "the new security without a search; to be said without “yourself”",
    {"you", "Correct each one yourself"} =>
      "the remedy of a transfer between currencies; to be said without “yourself”",
    {"you", "correct a mistyped date yourself"} =>
      "the remedy of a booking dated ahead; to be said without “yourself”",
    {"you", "Set each one's class yourself"} =>
      "the filter of securities without a class; to be said without “yourself”"
  }

  # User story (#791, the review's D11; Sprint 19 U6 and R10d; EXPERIENCE.md →
  # Voice and Tone, UX-DR11; the impersonal-voice rule of 2026-07-23,
  # review-blocking):
  # As the operator reading any surface,
  # I want no string to address me or coach me, a remedy said in the
  # infinitive wherever it stands, and the journal named in plain words,
  # so that the interface states conditions and offers controls instead of
  # giving instructions.
  #
  # Acceptance criteria:
  # - No German text addresses the reader as "du" or as "Sie", in any case, or
  #   carries a du imperative ("Lade die Datei …", "— wähle einen"), of any verb
  #   the German texts use in the infinitive.
  # - No English source text says "you", "your", "yours" or "yourself".
  # - Neither language says "journaled" / "journalisiert"; the journal records
  #   it ("hält … fest").
  # - Singular and plural forms are read, of the app's texts and of its errors.
  test "no text addresses or coaches the reader, or says journaled", %{messages: messages} do
    texts =
      Map.new(@catalogs, fn {language, paths} ->
        {language, Enum.flat_map(paths, &texts(language, messages[&1]))}
      end)

    assert length(texts.de) > 4000 and length(texts.en) > 3000

    offending =
      for {language, texts} <- texts,
          imperatives = imperatives(texts),
          text <- texts,
          what <- unsaid(language, text, imperatives),
          do: {what, text}

    assert_registry(
      for({what, text} <- offending, do: {what, open(what, text) || text}),
      @open,
      "texts that address the reader"
    )
  end

  # {a text, the language, what it says that no text may}
  @said [
    {"Hier siehst du alles", :de, ["du"]},
    {"Du kannst es erneut versuchen.", :de, ["du"]},
    {"Deine Datei bleibt liegen.", :de, ["du"]},
    {"Das bleibt dir. Für dich und deinen Plan.", :de, ["du"]},
    {"Laden Sie Ihre Datei erneut hoch.", :de, ["the formal Sie"]},
    {"Die Summe zeigt Ihnen den Plan", :de, ["the formal Sie"]},
    {"Sie können es erneut versuchen.", :de, ["the formal Sie"]},
    {"Sie bleibt in der Summe. Ihre Kurse prüfen: Sie sind veraltet.", :de, []},
    {"Die Änderung wird journalisiert", :de, ["journalisiert"]},
    {"Lade die Datei neu hoch.", :de, [@imperative]},
    {"Den Import prüfen und starte ihn erneut", :de, [@imperative]},
    {"Lösche die Datei.", :de, [@imperative]},
    {"Kein Kurs. Aktualisiere die Seite", :de, [@imperative]},
    {"Kein Typ — wähle einen", :de, [@imperative]},
    {"Speichere „Plan“", :de, [@imperative]},
    {"Den Text prüfen; gib ihn ein", :de, [@imperative]},
    {"Tippe auf eine Zeile", :de, [@imperative]},
    {"Suche", :de, []},
    {"Neue Kategorie, eine gleiche Rolle", :de, []},
    {"Your file stays", :en, ["you"]},
    {"Check the file yourself and try again.", :en, ["you"]},
    {"The choice is yours", :en, ["you"]},
    {"%{count} deletions are journaled", :en, ["journaled"]},
    {"The youngest entry of the journal", :en, []}
  ]

  test "a text that addresses the reader is found in each form" do
    # The infinitives the imperatives above are made of.
    imperatives =
      imperatives([
        "Datei hochladen",
        "Import starten, prüfen und löschen",
        "Seite aktualisieren.",
        "Kategorie wählen oder speichern",
        "Titel suchen; an jeden neuen, einen gleichen"
      ])

    misread =
      for {text, language, expected} <- @said,
          found = unsaid(language, text, imperatives),
          found != expected,
          do: "#{text}: #{inspect(found)}"

    assert misread == [], Enum.join(misread, "\n")
  end

  # User story (#1157, Sprint 21 γ8; board ux-design-2026-10-09/08-shared-copy,
  # "#1157"; EXPERIENCE.md → Voice and Tone, the impersonal voice):
  # As the operator reading the German interface while an action runs,
  # I want its progress label said in the impersonal passive,
  # so that "Suche…" does not read as the noun "Search" and no label speaks
  # in the first person ("Synchronisiere…").
  #
  # Acceptance criteria:
  # - Every msgid whose first word ends in "-ing" and that ends in "…" has a
  #   German msgstr with "wird" or "werden" ("Wird importiert…").
  # - The board's five labels read as it gives them: "Wird gesucht…",
  #   "Logo wird gesucht…", "Wird synchronisiert…", "Wird gespeichert…",
  #   "Wird nachgeladen…".
  @progress_labels %{
    "Searching…" => "Wird gesucht…",
    "Looking up logo…" => "Logo wird gesucht…",
    "Syncing…" => "Wird synchronisiert…",
    "Saving…" => "Wird gespeichert…",
    "Backfilling…" => "Wird nachgeladen…"
  }

  test "a running action's German label is the impersonal passive", %{messages: messages} do
    entries = entries(messages[@de])

    offending =
      for {msgid, msgstr} <- entries,
          msgid =~ ~r/^[A-Z][a-z]*ing\b.*…$/u,
          not (msgstr =~ ~r/\b([Ww]ird|werden)\b/u),
          do: "#{msgid} → #{msgstr}"

    assert offending == [], "first-person progress labels:\n" <> Enum.join(offending, "\n")

    found = Map.new(entries)

    for {msgid, msgstr} <- @progress_labels do
      assert found[msgid] == msgstr
    end
  end

  # User story (board 08, found while drawing):
  # As the operator opening a row menu in German,
  # I want an entry that ends in „…“ in English to end in it in German too
  # ("Logo verwalten…"),
  # so that the item says, as every other one does, that it opens a dialog.
  #
  # Acceptance criteria:
  # - A source string and its German text end in „…“ both or neither.
  test "a text ends in an ellipsis in both languages or in neither", %{messages: messages} do
    entries = entries(messages[@de])
    assert {"Manage logo…", "Logo verwalten…"} in entries

    differing =
      for {msgid, msgstr} <- entries,
          String.ends_with?(msgid, "…") != String.ends_with?(msgstr, "…"),
          do: "#{msgid} → #{msgstr}"

    assert differing == [], Enum.join(differing, "\n")
  end

  # `{msgid, msgstr}` of every message without a plural.
  defp entries(messages) do
    for %Expo.Message.Singular{} = message <- messages,
        do: {IO.iodata_to_binary(message.msgid), IO.iodata_to_binary(message.msgstr)}
  end

  # The texts of a language in `messages`, each form of a plural one of them.
  defp texts(language, messages) do
    for message <- messages,
        text <- forms(language, message),
        do: IO.iodata_to_binary(text)
  end

  defp forms(:de, %Expo.Message.Plural{msgstr: forms}), do: Map.values(forms)
  defp forms(:de, message), do: [message.msgstr]
  defp forms(:en, %Expo.Message.Plural{} = message), do: [message.msgid, message.msgid_plural]
  defp forms(:en, message), do: [message.msgid]

  # What `text` says that no text of its language may.
  defp unsaid(language, text, imperatives) do
    said = for {what, ^language, pattern} <- @unsaid, text =~ pattern, do: what
    if language == :de and imperative?(text, imperatives), do: said ++ [@imperative], else: said
  end

  # The words that register `text` as open for `what`.
  defp open(what, text) do
    Enum.find_value(@open, fn {{open, words}, _why} ->
      open == what and String.contains?(text, words) and words
    end)
  end

  # A German infinitive that ends a clause, with its prefix and without one.
  @infinitive ~r/(?<![\p{L}-])\p{Ll}+e[lr]?n(?=$|[.,;:!?…)“]| und | oder )/u
  @prefix ~r/^(hinzu|zurück|zusammen|wieder|heraus|hinein|weg|hoch|nach|neu|fest|frei|auf|aus|ein|an|ab|um|zu|vor|mit|her|hin|los|durch|über|unter|weiter)(?=.{4})/u

  # The imperatives no such infinitive gives: the verbs that change their vowel,
  # and one the texts do not use.
  @irregular ~w(gib nimm lies sieh wirf hilf sprich triff vergiss miss tippe)

  # What ends a clause as an infinitive does and is none, and the noun that a
  # verb of the texts ("eingrenzen") would be read as.
  @no_verb ~w(eine jede seine gleiche neue aktive übrige gerechnete wurde endete grenze)

  # The du imperative of each verb `texts` use in the infinitive.
  defp imperatives(texts) do
    regular =
      for text <- texts,
          [infinitive] <- Regex.scan(@infinitive, text),
          verb <- [infinitive, String.replace(infinitive, @prefix, "")],
          do:
            verb |> String.replace(~r/eln$/, "len") |> String.replace(~r/n$/, "") |> ending_in_e()

    MapSet.new(regular ++ @irregular) |> MapSet.difference(MapSet.new(@no_verb))
  end

  defp ending_in_e(stem), do: if(String.ends_with?(stem, "e"), do: stem, else: stem <> "e")

  # An imperative in lower case wherever it stands, since a noun has a capital;
  # with a capital where a sentence begins and goes on.
  @word ~r/(?<![\p{L}-])\p{Ll}+(?![\p{L}-])/u
  @opening ~r/(?:^|[.!?:;—–] |[„(])(\p{Lu}\p{Ll}+)(?= [\p{L}„%])/u

  defp imperative?(text, imperatives) do
    words =
      List.flatten(Regex.scan(@word, text)) ++
        List.flatten(Regex.scan(@opening, text, capture: :all_but_first))

    Enum.any?(words, &(String.downcase(&1) in imperatives))
  end
end
