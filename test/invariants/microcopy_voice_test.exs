defmodule Portfolixir.Invariants.MicrocopyVoiceTest do
  use ExUnit.Case, async: true

  @de "priv/gettext/de/LC_MESSAGES/default.po"
  @de_errors "priv/gettext/de/LC_MESSAGES/errors.po"

  # {what no text says, the catalogs, the lines read of each (`msgstr`, the
  # German text, or `msgid`, the English source), what a line must not match, a
  # line it refuses}
  @unsaid [
    {"an instruction that opens a German text, or du", [@de], "msgstr",
     ~r/(Tippe |Wähle |Lege |Passe |Klicke |\bdu\b|\bdein)/, ~s(msgstr "Hier siehst du alles")},
    # Lower case wherever it stands ("— wähle einen"), a capital after the
    # opening quote or a sentence's end.
    {"a du imperative anywhere in a German text", [@de, @de_errors], "msgstr",
     ~r/\b(erfasse|korrigiere|wähle|entferne|aktualisiere|versuche|importiere|synchronisiere|bearbeite|weise|gib|tippe|lege|passe|klicke|prüfe|öffne|aktiviere)\b|(^msgstr(\[\d\])? "|[.!?—:;] )(Erfasse|Korrigiere|Wähle|Entferne|Aktualisiere|Versuche|Importiere|Synchronisiere|Bearbeite|Gib|Tippe|Lege|Passe|Klicke|Prüfe|Öffne|Aktiviere) /u,
     ~s(msgstr[1] "Kein Kurs. Aktualisiere die Seite")},
    {"journalisiert", [@de, @de_errors], "msgstr", ~r/journalisiert/,
     ~s(msgstr "Die Änderung wird journalisiert")},
    {"you or your", [@de], "msgid", ~r/\b([Yy]ou|[Yy]our)\b/, ~s(msgid "Your file stays")},
    {"journaled", ["priv/gettext/default.pot", "priv/gettext/errors.pot"], "msgid",
     ~r/\bjournal(l)?ed\b/i, ~s(msgid_plural "%{count} deletions are journaled")}
  ]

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
  # - No German translation starts an instruction ("Tippe", "Wähle"), carries
  #   a "du" imperative after a dash or a semicolon ("— wähle einen", "gib den
  #   Text … ein") or addresses the reader ("du", "dein").
  # - The English source strings carry no "you" / "your".
  # - Neither language says "journaled" / "journalisiert"; the journal records
  #   it ("hält … fest"). Singular and plural forms are read.
  test "no text addresses or coaches the reader, or says journaled" do
    for {unsaid, _catalogs, read, pattern, refused} <- @unsaid do
      assert String.starts_with?(refused, read) and refused =~ pattern, unsaid
    end

    offending =
      for {unsaid, catalogs, read, pattern, _refused} <- @unsaid,
          catalog <- catalogs,
          line <- catalog |> File.read!() |> String.split("\n"),
          String.starts_with?(line, read),
          line =~ pattern,
          do: "#{unsaid}, #{catalog}: #{line}"

    assert offending == [], Enum.join(offending, "\n")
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

  test "a running action's German label is the impersonal passive" do
    entries = entries(@de)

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
  test "a text ends in an ellipsis in both languages or in neither" do
    entries = entries(@de)
    assert {"Manage logo…", "Logo verwalten…"} in entries

    differing =
      for {msgid, msgstr} <- entries,
          String.ends_with?(msgid, "…") != String.ends_with?(msgstr, "…"),
          do: "#{msgid} → #{msgstr}"

    assert differing == [], Enum.join(differing, "\n")
  end

  # `{msgid, msgstr}` of every entry without a plural.
  defp entries(catalog) do
    for entry <- catalog |> File.read!() |> String.split(~r/\n\n+/),
        [_, msgid, msgstr] <- [Regex.run(~r/^msgid "(.*)"\nmsgstr "(.*)"$/m, entry)],
        do: {msgid, msgstr}
  end
end
