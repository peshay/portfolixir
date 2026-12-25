defmodule Portfolixir.Invariants.DialogRefusalsGermanTest do
  # That each message of the templates has its German is localization_test.exs;
  # a refusal no template holds, because it was reworded or added in the
  # changeset alone, is found here. The messages Ecto itself brings ("has
  # already been taken") are not read.
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Expo.Message.Plural
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # What the dialogs of a security, a cash account and a depot write.
  @schemas [
    "lib/portfolixir/catalog/security.ex",
    "lib/portfolixir/portfolios/cash_account.ex",
    "lib/portfolixir/portfolios/securities_account.ex"
  ]

  # The rules and rows a schema names whose words no dialog shows.
  @said_elsewhere %{
    "lib/portfolixir/catalog/identifier_alias.ex" =>
      "a former ISIN is a row of its own, which the import page, a merge and the API write",
    "lib/portfolixir/lifecycle/account_names.ex" =>
      "a taken name is refused in the page's own words (named_record_refusal_test, " <>
        "dialog_field_errors_de_test)",
    "lib/portfolixir/lifecycle/freeze.ex" =>
      "a frozen currency is refused in the page's own words, with what freezes it " <>
        "(security_form_dialog_test, reference_counts_test)",
    "lib/portfolixir/news/alias.ex" =>
      "no dialog has a field for a news alias; the API writes them"
  }

  @open %{
    "is not a provider id" => "no dialog has a field for it; a picked listing brings it",
    "is not a CIK (1 to 10 digits)" => "no dialog has a field for it; the API writes it",
    "lists the token \"%{token}\" twice" => "no dialog has a field for a news alias",
    "is not a registered chain" =>
      "German owed: the dialog has the field, but offers the registered chains alone",
    "format, bidirectional or tag characters" =>
      "German owed: a new account's name refused for an invisible character names them " <>
        "in English inside the German sentence"
  }

  # User story (#921, pick H8.3, board 08-dialogs-copy):
  # As the operator whose entry a German dialog refuses,
  # I want each reason a field can be refused for in German,
  # so that a rule reworded or added later does not answer in English.
  #
  # Acceptance criteria:
  # - Every sentence in the code of the schemas the dialogs write, and of each
  #   module with a changeset they name, has its German in the errors domain;
  #   one with a value in it (a date's bounds) is a message there as it reads.
  # - A sentence no dialog can show, or whose German is owed, is named with its
  #   reason.
  test "every refusal written behind a security's and an account's dialog has its German" do
    {elsewhere, read} =
      @schemas
      |> Enum.flat_map(&[&1 | rules(&1)])
      |> Enum.uniq()
      |> Enum.split_with(&is_map_key(@said_elsewhere, &1))

    assert_registry(elsewhere, @said_elsewhere, "modules whose words no dialog shows")
    assert "lib/portfolixir/input/text.ex" in read

    sentences = Enum.flat_map(read, &(&1 |> LibSource.read!() |> sentences()))
    assert length(sentences) > 20

    "priv/gettext/de/LC_MESSAGES/errors.po"
    |> Expo.PO.parse_file!()
    |> without_german(sentences)
    |> assert_registry(@open, "refusals without German in errors.po")
  end

  # Acceptance criteria (ADR-0015):
  # - The booking drawer and the import page show the settlement guard's
  #   refusals: each has its German. What the API says about a stored row, a
  #   sentence with its full stop, is no refusal.
  test "every refusal of the settlement guard has its German" do
    sentences =
      "lib/portfolixir/ledger/settlement_guard.ex"
      |> LibSource.read!()
      |> sentences()
      |> Enum.reject(&String.ends_with?(&1, "."))

    assert length(sentences) == 7

    assert "priv/gettext/de/LC_MESSAGES/errors.po"
           |> Expo.PO.parse_file!()
           |> without_german(sentences) == []
  end

  # The check above, attacked: a refusal by each way of writing one.
  test "a refusal without its German is found however it is written" do
    source = ~S'''
    defmodule Portfolixir.Catalog.Bond do
      @moduledoc "A bond must have a name"
      @kinds ~w(annual semi_annual)
      @shape ~r/\A[a-z] [a-z]\z/
      @late "must not be after today"

      @doc "Refuses a WKN that is none."
      def changeset(bond, attrs) do
        bond
        |> cast(attrs, [:wkn, :isin])
        |> validate_format(:wkn, @shape, message: "must be a WKN (six letters or digits)")
        |> validate_change(:isin, fn :isin, _ -> [isin: {"must be an ISIN", validation: :isin}] end)
        |> add_error(:issue_date, @late)
        |> add_error(:maturity_date, "must be a date between #{first()} and #{last()}")
        |> add_error(:name, "must have " <> "%{count} letters", count: 3)
        |> add_error(:note, refusal(:note))
      end

      defp refusal(:note), do: ~s(must not say "%{word}")
    end
    '''

    sentences = [
      "must not be after today",
      "must be a WKN (six letters or digits)",
      "must be an ISIN",
      "must be a date between … and …",
      "must have %{count} letters",
      ~s(must not say "%{word}")
    ]

    assert sentences(source) == sentences

    catalogue = ~S'''
    msgid "must not be after today"
    msgstr "darf nicht nach heute liegen"

    msgid "is not a WKN (six letters or digits)"
    msgstr "ist keine WKN (sechs Buchstaben oder Ziffern)"

    msgid "must be an ISIN"
    msgstr ""

    msgid "must be a date between 1900-01-01 and 2999-12-31"
    msgstr "muss ein Datum zwischen 1900-01-01 und 2999-12-31 sein"

    msgid "must have %{count} letters"
    msgid_plural "must have %{count} letters"
    msgstr[0] "muss %{count} Buchstaben haben"
    msgstr[1] ""

    msgid "must not say \"%{word}\""
    msgstr "darf nicht „%{word}“ sagen"
    '''

    assert catalogue |> Expo.PO.parse_string!() |> without_german(sentences) == [
             "must be a WKN (six letters or digits)",
             "must be an ISIN",
             "must have %{count} letters"
           ]
  end

  # The files of the modules `schema` names that work on a changeset.
  defp rules(schema) do
    for module <- schema |> LibSource.read!() |> SourceAliases.references(),
        path = "lib/#{module |> Module.concat() |> Macro.underscore()}.ex",
        File.exists?(path),
        LibSource.read!(path) =~ "Changeset",
        do: path
  end

  # Every text of two words or more in the code of `source`, a joined one
  # whole, "…" where a value stands in it.
  defp sentences(source),
    do: source |> LibSource.parse!() |> texts() |> Enum.filter(&(&1 =~ ~r/\p{L}\s+\p{L}/u))

  defp texts({:@, _, [{doc, _, _}]}) when doc in [:moduledoc, :doc, :typedoc], do: []
  defp texts({sigil, _, _}) when sigil in [:sigil_w, :sigil_r], do: []
  defp texts({joined, _, _} = node) when joined in [:<>, :<<>>, :sigil_s], do: [text(node)]
  defp texts({form, _, arguments}), do: texts(form) ++ texts(arguments)
  defp texts({left, right}), do: texts(left) ++ texts(right)
  defp texts(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &texts/1)
  defp texts(node), do: [text(node)]

  defp text({:<>, _, [left, right]}), do: text(left) <> text(right)
  defp text({:<<>>, _, parts}), do: Enum.map_join(parts, &text/1)
  defp text({:sigil_s, _, [text, _modifiers]}), do: text(text)
  defp text(text) when is_binary(text), do: text
  defp text(_value), do: "…"

  # Those of `sentences` no message of the catalogue has the German of.
  defp without_german(%Expo.Messages{messages: messages}, sentences) do
    german = for message <- messages, german?(message), do: IO.iodata_to_binary(message.msgid)

    Enum.reject(sentences, fn sentence ->
      pattern = sentence |> Regex.escape() |> String.replace("…", ".+")
      Enum.any?(german, &(&1 =~ ~r/\A#{pattern}\z/u))
    end)
  end

  defp german?(%Plural{msgstr: forms}), do: Enum.all?(Map.values(forms), &said?/1)
  defp german?(%{msgstr: german}), do: said?(german)

  defp said?(german), do: IO.iodata_length(german) > 0
end
