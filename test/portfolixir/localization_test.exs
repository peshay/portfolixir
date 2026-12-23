defmodule Portfolixir.LocalizationTest do
  # The gettext catalogues, read as the entries they hold: what the interface
  # says in German, and what no entry of theirs may carry. That a string of
  # the source is in the template at all is CI's `mix gettext.extract
  # --check-up-to-date` (ci_test.exs).
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Expo.Message.Plural
  alias Expo.Message.Singular

  @domains ["default", "errors"]

  # Messages whose `%{count}` is no count of things, each with its reason.
  @no_count_of_things %{
    "%{field} is longer than %{count} characters" => "a field's limit, which is never one"
  }

  # Each catalogue is parsed once, the four beside each other.
  setup_all do
    [template, german, errors_template, errors_german] =
      for domain <- @domains,
          path <- ["priv/gettext/#{domain}.pot", "priv/gettext/de/LC_MESSAGES/#{domain}.po"] do
        Task.async(fn -> messages!(path) end)
      end
      |> Task.await_many()

    %{
      templates: %{"default" => template, "errors" => errors_template},
      german: %{"default" => german, "errors" => errors_german}
    }
  end

  # User story:
  # As a local portfolio maintainer running the German instance,
  # I want the words I meet on every screen -- the areas, the theme and
  # accent pickers, the first steps, the allocation, the income page and the
  # securities table's headers -- in the German agreed for them,
  # so that a reworded or lost entry is seen in review and not by me.
  test "the interface's core words read in German as agreed", %{german: german} do
    messages = Map.new(german["default"], &{{context(&1), text(&1.msgid)}, &1})

    for {english, agreed} <- [
          # The areas and the pickers; the Overview was the Dashboard once
          # (ADR-0022).
          {"Overview", "Übersicht"},
          {"Securities", "Wertpapiere"},
          {"Transactions", "Transaktionen"},
          {"Theme", "Erscheinungsbild"},
          {"Light", "Hell"},
          {"Dark", "Dunkel"},
          {"Accent color", "Akzentfarbe"},
          {"Violet", "Violett"},
          {"Teal", "Petrol"},
          {"Coral", "Koralle"},
          {"Language", "Sprache"},
          {"German", "Deutsch"},
          # The first steps: depots and cash accounts, no "portfolio"
          # (ADR-0024).
          {"Create securities", "Wertpapiere anlegen"},
          {"Create one cash account", "Ein Verrechnungskonto anlegen"},
          {"Record manual buy and sell transactions",
           "Manuelle Kauf- und Verkaufstransaktionen erfassen"},
          {"Costs and note", "Kosten und Notiz"},
          {"Books to depot", "Bucht auf Depot"},
          # The allocation
          {"Σ target top level:", "Σ Soll oberste Ebene:"},
          {"subcategories:", "Unterkategorien:"},
          {"of", "von"},
          # The income page
          {"Income", "Erträge"},
          {"Received dividends and interest", "Erhaltene Dividenden und Zinsen"},
          {"Annual overview", "Jahresübersicht"},
          {"No dividends or interest booked yet.", "Noch keine Dividenden oder Zinsen gebucht."},
          {"Net", "Netto"},
          {"Withheld tax", "Einbehaltene Steuer"},
          {"Payments", "Zahlungen"},
          {"Last payment", "Letzte Zahlung"},
          {"Per position", "Je Position"},
          # The securities table's headers (#701)
          {"Asset class", "Anlageklasse"},
          {"Latest price", "Letzter Kurs"},
          {"Day change", "Tagesänderung"},
          {"Note", "Notiz"},
          {"Exchange", "Börse"}
        ] do
      assert message = messages[{nil, english}], "no German entry for #{inspect(english)}"
      assert text(message.msgstr) == agreed, english
    end
  end

  # User story:
  # As a contributor adding visible Portfolixir behavior,
  # I want every message of the templates to have its German, each plural form
  # too,
  # so that no string ships that a German screen shows in English.
  #
  # Acceptance criteria:
  # - Every message of each template, under its context, is in the German
  #   catalogue, and no form of its translation is empty.
  test "every message of the templates has its German, each plural form too", %{
    templates: templates,
    german: german
  } do
    for domain <- @domains do
      translated = Map.new(german[domain], &{key(&1), forms(&1)})
      assert map_size(translated) > 0, domain

      missing =
        for message <- templates[domain],
            forms = Map.get(translated, key(message), [""]),
            "" in forms,
            do: inspect(key(message))

      assert missing == [],
             "without German in de/LC_MESSAGES/#{domain}.po (run `mix gettext.extract " <>
               "--merge` and translate):\n  #{Enum.join(missing, "\n  ")}"
    end
  end

  # User story:
  # As a German-locale maintainer,
  # I want count-bearing strings to use real plural forms,
  # so that a count of one never reads "1 held positions" and the German
  # catalogue can apply its own plural rules (issue 636).
  #
  # Acceptance criteria:
  # - No message without plural forms interpolates `%{count}`: a count
  #   belongs in `ngettext/3`, where the catalogue owns the plural forms.
  test "count interpolations go through ngettext, not gettext (issue 636)", %{
    templates: templates
  } do
    messages = Enum.flat_map(@domains, &templates[&1])
    assert Enum.any?(messages, &match?(%Plural{}, &1))

    counting =
      for %Singular{msgid: msgid} <- messages, text(msgid) =~ "%{count}", do: text(msgid)

    assert Enum.sort(counting) == Enum.sort(Map.keys(@no_count_of_things)), """
    gettext() with a %{count} interpolation hard-codes one plural form; use
    ngettext/3 so the catalogue owns pluralisation:
    #{Enum.join(counting -- Map.keys(@no_count_of_things), "\n")}
    """
  end

  # User story (#701; feedback triage 2026-08-15 F2):
  # As a local portfolio maintainer running the German instance,
  # I want the securities table's column headers translated like everything else,
  # so that I stop reading German cells under English headers.
  #
  # Why a meta-test and not just a fix: no check of a catalogue could have
  # caught this. The labels were hard-coded `label:` strings in a field registry,
  # so they never entered a gettext catalog at all -- there was nothing for a
  # "missing translation" check to find. The registry is the drift source, so the
  # assertion is on the registry.
  #
  # Acceptance criteria:
  # - No field-definition label is a bare string literal: every `label:` in a
  #   `*_fields.ex` registry goes through gettext.
  # - This holds for any future field table, not only the securities one.
  test "no field-definition label bypasses the gettext catalog (#701)" do
    registries = Path.wildcard("lib/**/*_fields.ex")

    assert registries != [], "expected at least one field registry to guard"

    offenders =
      Enum.flat_map(registries, fn path ->
        path
        |> File.read!()
        |> String.split("\n")
        |> Enum.with_index(1)
        # A label given as a bare string literal, e.g. `label: "Asset class"`.
        |> Enum.filter(fn {line, _} -> Regex.match?(~r/label:\s*"/, line) end)
        |> Enum.map(fn {line, lineno} -> "#{path}:#{lineno}: #{String.trim(line)}" end)
      end)

    assert offenders == [], """
    Field-definition labels must go through gettext, or they never enter a
    catalog and no localization check can see them missing.
    Use `label: gettext("...")`.

    #{Enum.join(offenders, "\n")}
    """
  end

  # User story (#704; feedback triage 2026-08-15 F5):
  # As a local portfolio maintainer reading the snapshot comparison,
  # I want its basis stated in product language,
  # so that the screen tells me what the number covers without citing an
  # internal decision record I have no way to read.
  #
  # Acceptance criteria:
  # - No message cites an ADR identifier, in English or in German.
  # - The computation-basis *content* stays -- it is the disclosure the identity
  #   gate made mandatory, and dropping it would trade one defect for a worse
  #   one. Only the citation goes.
  test "no user-facing string cites an internal ADR (#704)", context do
    messages =
      for catalogue <- [context.templates, context.german],
          {_domain, messages} <- catalogue,
          message <- messages,
          do: message

    offenders =
      for message <- messages,
          said <- [elem(key(message), 1) | forms(message)],
          said =~ ~r/ADR-\d{4}/,
          uniq: true,
          do: said

    assert offenders == [], """
    User-facing strings must not cite ADR identifiers -- the reader has no way
    to resolve them. Keep the computation-basis content, drop the citation.

    #{Enum.join(offenders, "\n")}
    """

    # The content the citation was attached to is still on the surface.
    assert Enum.any?(messages, &(text(&1.msgid) =~ "dividends are not yet included"))
  end

  defp messages!(path) do
    %Expo.Messages{messages: messages} = Expo.PO.parse_file!(path)
    assert messages != [], path
    messages
  end

  # A long string stands on several lines, each a part of the list.
  defp text(parts), do: IO.iodata_to_binary(parts)

  defp context(%{msgctxt: nil}), do: nil
  defp context(%{msgctxt: parts}), do: text(parts)

  defp key(%Singular{msgid: msgid} = message), do: {context(message), text(msgid)}

  defp key(%Plural{msgid: one, msgid_plural: many} = message),
    do: {context(message), text(one) <> " | " <> text(many)}

  # German has two plural forms; an entry with one is short of the other.
  defp forms(%Singular{msgstr: msgstr}), do: [text(msgstr)]
  defp forms(%Plural{msgstr: forms}), do: for(form <- [0, 1], do: text(forms[form] || []))
end
