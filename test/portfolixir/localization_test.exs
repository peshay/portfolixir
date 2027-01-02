defmodule Portfolixir.LocalizationTest do
  # The gettext catalogues, read as the entries they hold: what the interface
  # says in German, and what no entry of theirs may carry. That a string of
  # the source is in the template at all is CI's `mix gettext.extract
  # --check-up-to-date` (ci_test.exs).
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Expo.Message
  alias Expo.Message.Plural
  alias Expo.Message.Singular
  alias Portfolixir.LibSource

  @domains ["default", "errors"]

  # Words after a value that say it counts nothing: they end in "s" and are no
  # plural noun, or they part the value from the noun behind them. A word that
  # is a noun too ("closes") does not belong here.
  @no_noun ~w(absorbs afterwards ambiguous as becomes books carries claims contains does has
              holds is its keeps less matches stays this times vs was the without)

  # A value before a plural noun, outside `ngettext/3`, by the words of the
  # message around it: why it is never one, or what a one reads as.
  @fixed "a limit or a span the code fixes, never one"
  @with_its_unit "a percentage with its sign, which no plural follows"
  @past_the_limit "said only past the import's limit"
  @past_the_first_step "said only past the first hundred"
  @reads_badly_at_one "a real count or quantity: at one the English reads wrong (its German has " <>
                        "no plural to miss); found on 2026-12-23, for the screen's polish list"
  @no_plural_form %{
    "is longer than %{count} characters" => @fixed,
    "%{digits} digits before the decimal point" => @fixed,
    "at most %{max} levels" => @fixed,
    "holds at most %{max} periods" => @fixed,
    "More than %{max} securities match" => @fixed,
    "already holds %{max} widgets" => @fixed,
    "at most %{rows} rows" => @fixed,
    "at least %{required} shared observations" => @fixed,
    "from %{minimum} resolved predictions" => @fixed,
    "the chain's interval (%{interval} blocks)" => @fixed,
    "No quote in %{days} days" => @fixed,
    "next %{days} days" => @fixed,
    "Next %{days} days" => @fixed,
    "%{days} days before" => @fixed,
    "%{days} days after it" => @fixed,
    "at most %{days} days old" => @fixed,
    "within %{days} days" => @fixed,
    "the statement is %{days} days old" => "said only past 90 days",
    "%{days} of %{days_in_month} days" => "the days of a calendar month, 28 to 31",
    "The file has %{n} rows" => @past_the_limit,
    "The file expands to %{n} entries" => @past_the_limit,
    "while %{benchmark} closes lower" => "a verb, of the benchmark",
    "%{gap} percentage points to go" => "a figure with two decimals",
    "%{years} years from" => "a figure with two decimals",
    "%{pct} of holdings aren't assigned" => @with_its_unit,
    "%{target} counts as %{scaled}" => @with_its_unit,
    "%{quantity} shares" => @reads_badly_at_one,
    "%{change} shares" => @reads_badly_at_one,
    "%{quantity} units × 100 %{currency}" => @reads_badly_at_one,
    "%{shown} of %{total} transactions" => @past_the_first_step,
    "%{shown} of %{total} predictions" => @past_the_first_step,
    "of %{days_in_month} days" => "a month has 28 days or more",
    "%{total} categories" => @reads_badly_at_one,
    "%{total} securities assigned" => @reads_badly_at_one
  }

  # The words a label holds outside gettext, with what makes them the same in
  # every language.
  @same_in_every_language %{"MA" => "a moving average is \"MA200\" in German too"}

  # Each catalogue is parsed once, the four beside each other. The parse takes
  # under a second alone, and past the default 5 s in the crowded start of a
  # full run on a busy machine, so its wait has no limit of its own; the
  # callback's 60 s hold.
  setup_all do
    [template, german, errors_template, errors_german] =
      for domain <- @domains,
          path <- ["priv/gettext/#{domain}.pot", "priv/gettext/de/LC_MESSAGES/#{domain}.po"] do
        Task.async(fn -> messages!(path) end)
      end
      |> Task.await_many(:infinity)

    %{
      templates: %{"default" => template, "errors" => errors_template},
      german: %{"default" => german, "errors" => errors_german}
    }
  end

  # User story:
  # As a local portfolio maintainer running the German instance,
  # I want the words I meet on every screen -- the areas, the theme and
  # accent pickers, the first steps, the allocation, the section „Income“ and the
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
          # The section „Income“
          {"Income", "Erträge"},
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
  # - No translation is marked fuzzy: that is another message's German, which
  #   the merge took for a new message that reads much alike.
  test "every message of the templates has its German, each plural form too", %{
    templates: templates,
    german: german
  } do
    for domain <- @domains do
      missing = without_german(templates[domain], german[domain])

      assert missing == [],
             "without German in de/LC_MESSAGES/#{domain}.po (run `mix gettext.extract " <>
               "--merge` and translate):\n  #{Enum.map_join(missing, "\n  ", &inspect/1)}"
    end
  end

  # The check above, attacked: what a merge leaves when nobody translates.
  test "a message left without its German is found" do
    template = """
    msgid "Quote"
    msgstr ""

    msgctxt "a line of the plan"
    msgid "Quote"
    msgstr ""

    msgid "%{count} row"
    msgid_plural "%{count} rows"
    msgstr[0] ""
    msgstr[1] ""
    """

    sound = """
    msgid "Quote"
    msgstr "Kurs"

    msgctxt "a line of the plan"
    msgid "Quote"
    msgstr "Anteil"

    msgid "%{count} row"
    msgid_plural "%{count} rows"
    msgstr[0] "%{count} Zeile"
    msgstr[1] "%{count} Zeilen"
    """

    without = &without_german(parse!(template), parse!(&1))
    assert without.(sound) == []

    for {name, was, is, found} <- [
          {"an empty translation", ~s("Kurs"), ~s(""), {nil, "Quote"}},
          {"an empty one under a context", ~s("Anteil"), ~s(""), {"a line of the plan", "Quote"}},
          {"an empty plural form", ~s("%{count} Zeilen"), ~s(""),
           {nil, "%{count} row | %{count} rows"}},
          {"a guess of the merge", ~s(msgid "Quote"\nmsgstr "Kurs"),
           ~s(#, fuzzy\nmsgid "Quote"\nmsgstr "Kurse"), {nil, "Quote"}},
          {"a message that is not there", ~s(msgid "Quote"\nmsgstr "Kurs"),
           ~s(msgid "Quota"\nmsgstr "Kurs"), {nil, "Quote"}}
        ] do
      left = String.replace(sound, was, is)
      assert left != sound, name
      assert {name, without.(left)} == {name, [found]}
    end
  end

  # User story (issue 636):
  # As a German-locale maintainer,
  # I want count-bearing strings to use real plural forms,
  # so that a count of one never reads "1 held positions" and the German
  # catalogue can apply its own plural rules.
  #
  # Acceptance criteria:
  # - No message without plural forms interpolates `%{count}`, or puts any
  #   value before a plural noun ("%{total} categories"), whatever its
  #   context: a count belongs in `ngettext/3` or `pngettext/4`, where the
  #   catalogue owns the plural forms.
  # - A value that is never one is named with its reason, and a name nothing
  #   needs any more goes.
  test "a count before a plural noun goes through ngettext, not gettext (issue 636)", %{
    templates: templates
  } do
    messages = Enum.flat_map(@domains, &templates[&1])
    counts = counts_without_plural(messages)

    excused =
      for {text, count} <- counts,
          {words, _reason} <- @no_plural_form,
          String.contains?(text, words) and String.contains?(words, count),
          do: {text, count, words}

    left = counts -- for({text, count, _words} <- excused, do: {text, count})

    assert left == [], """
    gettext() with a count hard-codes one plural form; use ngettext/3 so the
    catalogue owns pluralisation, or name the words in @no_plural_form with the
    reason the value is never one (a word that is no noun goes to @no_noun):
    #{Enum.map_join(left, "\n", fn {text, count} -> "#{count}: #{text}" end)}
    """

    needless = Map.keys(@no_plural_form) -- for({_text, _count, words} <- excused, do: words)
    assert needless == [], "in @no_plural_form for no message: #{inspect(needless)}"
  end

  # The check above, attacked: the example the rule was written for, by the
  # ways a message can be written.
  test "a count without its plural is found under any name and context" do
    catalogue = """
    msgctxt "import summary"
    msgid "%{count} rows"
    msgstr ""

    msgid "Import: %{n} rows skipped"
    msgstr ""

    msgid "%{held} open positions"
    msgstr ""

    msgid "%{count} more"
    msgstr ""

    msgid "%{account} holds %{amount} as cash"
    msgstr ""

    msgid "%{count} row"
    msgid_plural "%{count} rows"
    msgstr[0] ""
    msgstr[1] ""
    """

    assert counts_without_plural(parse!(catalogue)) == [
             {"%{count} rows", "%{count} rows"},
             {"Import: %{n} rows skipped", "%{n} rows"},
             {"%{held} open positions", "%{held} open positions"},
             {"%{count} more", "%{count}"}
           ]
  end

  # User story (#701; feedback triage 2026-08-15 F2):
  # As a local portfolio maintainer running the German instance,
  # I want a table's column headers translated like everything else,
  # so that I stop reading German cells under English headers.
  #
  # The securities table's labels were bare strings in its field registry, so
  # they never entered a catalogue: no check of a catalogue can find them.
  #
  # Acceptance criteria:
  # - No `label:` in the source, whatever file, table or structure it stands
  #   in, holds a string that gettext does not carry.
  # - A label that is the same in every language is named with its reason.
  test "no label bypasses the gettext catalogue (#701)" do
    bare =
      for path <- Path.wildcard("lib/**/*.ex"),
          words <- bare_labels(LibSource.read!(path)),
          not is_map_key(@same_in_every_language, words),
          do: "#{path}: #{words}"

    assert bare == [],
           "a label goes through gettext (`label: gettext(\"...\")`), or no catalogue holds " <>
             "it and no check sees its German missing:\n  #{Enum.join(bare, "\n  ")}"
  end

  # The check above, attacked: a registry under any name, its labels written
  # on the line, below it, in a map or joined.
  test "a label gettext does not carry is found however it is written" do
    source = ~S"""
    defmodule Portfolixir.Ledger.TransactionColumns do
      use Gettext, backend: PortfolixirWeb.Gettext

      def columns(side) do
        [
          build(:date, :column, label: "Trade date"),
          build(:price, :column,
            label:
              "Price"
          ),
          %{key: :side, label: if(side == :buy, do: "Bought", else: gettext("Sold"))},
          %{key: :fees, label: "Fees " <> gettext("and taxes")},
          %{key: :note, label: gettext("Note")},
          %{key: :depot, label: pgettext("a column", "Depot")},
          %{key: :mark, label: "—"},
          %{key: :own, label: column_label(side)}
        ]
      end
    end
    """

    assert bare_labels(source) == ["Trade date", "Price", "Bought", "Fees "]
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

  defp parse!(catalogue), do: Expo.PO.parse_string!(catalogue).messages

  # The messages of a template that a catalogue leaves without its language:
  # absent, a form empty, or a guess.
  defp without_german(template, german) do
    translated =
      for message <- german, not Message.has_flag?(message, "fuzzy"), into: %{} do
        {key(message), forms(message)}
      end

    for message <- template, "" in Map.get(translated, key(message), [""]), do: key(message)
  end

  # Each value a message without plural forms puts before a plural noun, an
  # adjective between them or not, and each `%{count}`, as `{message, value}`.
  defp counts_without_plural(messages) do
    for %Singular{msgid: msgid} <- messages,
        text = text(msgid),
        count <- plural_nouns(text) ++ bare_counts(text),
        uniq: true,
        do: {text, count}
  end

  defp plural_nouns(text) do
    for [count, adjective, noun] <-
          Regex.scan(~r/(?<!#)%\{\w+\} (?:([a-z]+) )??([a-z]+s)\b/, text),
        noun not in @no_noun and adjective not in @no_noun,
        do: count
  end

  defp bare_counts(text) do
    counted? = Enum.any?(plural_nouns(text), &(&1 =~ "%{count}"))
    if text =~ "%{count}" and not counted?, do: ["%{count}"], else: []
  end

  # The words each `label:` of a source holds as they stand. What a call
  # answers is the call's own matter, gettext's above all.
  defp bare_labels(source) do
    {_tree, labels} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk([], fn
        {:label, value} = node, labels -> {node, [bare_words(value) | labels]}
        node, labels -> {node, labels}
      end)

    labels |> Enum.reverse() |> List.flatten()
  end

  defp bare_words({:if, _meta, [_condition, branches]}), do: bare_words(branches)
  defp bare_words({join, _meta, parts}) when join in [:<>, :<<>>, :||], do: bare_words(parts)
  defp bare_words({branch, value}) when branch in [:do, :else], do: bare_words(value)
  defp bare_words(parts) when is_list(parts), do: Enum.map(parts, &bare_words/1)
  defp bare_words(text) when is_binary(text), do: if(text =~ ~r/\p{L}/u, do: [text], else: [])
  defp bare_words(_other), do: []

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
