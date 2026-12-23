defmodule Portfolixir.Input.TextSweepTest do
  # E25 S4, G17 and G24 (#889): the Sprint 15 lesson — an invariant added to a
  # write path is swept over every writer of the table. Every varchar column a
  # schema casts from outside meets the shared text rule, or is a closed set
  # the changeset checks by membership; a column added later without either
  # fails here by name. The sweep reads each schema's syntax tree, so a comment
  # or a doc string that names the call does not count as the call.
  use Portfolixir.DataCase, async: true
  @moduletag :sweep

  alias Portfolixir.LibSource

  # Written only by the application itself, never from a caller's text.
  @internal_schemas [
    Portfolixir.Journal.Entry,
    Portfolixir.Lifecycle.MergeRecord,
    Portfolixir.Lifecycle.RetiredImportHash,
    Portfolixir.Derived.Value
  ]

  @not_free_text %{
    {Portfolixir.Ledger.Transaction, :import_hash} => "the importer's SHA-256 digest",
    {Portfolixir.Classifications.Classification, :key} => "set only for built-in trees",
    {Portfolixir.Classifications.Category, :key} => "set only for built-in categories",
    {Portfolixir.Classifications.Category, :color} => "a #rrggbb format check",
    {Portfolixir.Buckets.Bucket, :color} => "a #RRGGBB format check",
    {Portfolixir.Fx.ExchangeRate, :base_currency} => "a supported-currency check",
    {Portfolixir.Fx.ExchangeRate, :quote_currency} => "a supported-currency check",
    {Portfolixir.Catalog.Security, :feed} => "a supported-feed check",
    {Portfolixir.Catalog.Security, :latest_feed} => "a supported-feed check",
    # ADR-0056 §9, plan D-6: a feed's title and excerpt are foreign text kept
    # as received — invisible characters are evidence, spelled [U+XXXX] by
    # the companion — so `Portfolixir.News.Shapes.feed_text/3` bounds them
    # (length, encoding, control characters) without refusing those.
    {Portfolixir.News.Item, :title} => "foreign text, Shapes.feed_text/3 (plan D-6)",
    {Portfolixir.News.Item, :excerpt} => "foreign text, Shapes.feed_text/3 (plan D-6)"
  }

  # Structured fields whose text never comes from a caller as such.
  @not_free_structure %{
    {Portfolixir.Portfolios.CashAccount, :former_names} =>
      "the account's own previous names, each already met the text rule",
    {Portfolixir.Portfolios.SecuritiesAccount, :former_names} =>
      "the account's own previous names, each already met the text rule",
    {Portfolixir.Tax.Parameters, :church_tax_rates} => "a list of decimals",
    {Portfolixir.News.Item, :title_words} =>
      "the words of the item's own stored title, normalized for the Jaccard similarity",
    {Portfolixir.News.Item, :candidates} => "a list of security ids",
    {Portfolixir.News.Item, :note_ids} => "a list of research-log entry ids"
  }

  defp varchar_columns do
    %{rows: rows} =
      Repo.query!("""
      SELECT table_name, column_name
      FROM information_schema.columns
      WHERE table_schema = 'public' AND data_type IN ('character varying', 'text')
      """)

    MapSet.new(rows, fn [table, column] -> {table, column} end)
  end

  defp schemas do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    Enum.filter(modules, fn module ->
      Code.ensure_loaded?(module) and function_exported?(module, :__schema__, 1) and
        is_binary(module.__schema__(:source)) and module not in @internal_schemas
    end)
  end

  # The fields `source` hands to `function`, called on `module`'s alias or, for
  # `nil`, without one: each a field alone or in a list of fields. A pipe is
  # read as the call it stands for.
  defp checked_by(source, module, function) do
    {_tree, fields} =
      source
      |> LibSource.parse!()
      |> Macro.prewalk([], fn node, fields ->
        node = LibSource.unpipe(node)

        case node do
          {{:., _, [{:__aliases__, _, path}, ^function]}, _, [_changeset, checked | _options]} ->
            {node, if(List.last(path) == module, do: List.wrap(checked) ++ fields, else: fields)}

          {^function, _, [_changeset, checked | _options]} when is_nil(module) ->
            {node, List.wrap(checked) ++ fields}

          _other ->
            {node, fields}
        end
      end)

    fields
  end

  defp source!(module),
    do: module.__info__(:compile)[:source] |> List.to_string() |> File.read!()

  test "every text column a schema casts meets the text rule or a closed set" do
    probe = """
    # Text.validate(changeset, :commented)
    @doc "Text.validate(changeset, :documented)"
    def changeset(cs), do: cs |> Text.validate([:one, :two], max: 5) |> Text.validate(:three)
    """

    assert Enum.sort(checked_by(probe, :Text, :validate)) == [:one, :three, :two]

    varchar = varchar_columns()

    swept =
      for module <- schemas(),
          source = source!(module),
          bounded = checked_by(source, :Text, :validate),
          closed = checked_by(source, nil, :validate_inclusion),
          field <- module.__schema__(:fields),
          module.__schema__(:type, field) == :string,
          column = Atom.to_string(module.__schema__(:field_source, field)),
          MapSet.member?(varchar, {module.__schema__(:source), column}),
          not Map.has_key?(@not_free_text, {module, field}) do
        assert field in bounded or field in closed,
               "#{inspect(module)}.#{field} is a text column its changeset neither bounds " <>
                 "with Portfolixir.Input.Text.validate/3 nor checks against a closed set"

        {module, field}
      end

    for named <- [
          {Portfolixir.Portfolios.Portfolio, :name},
          {Portfolixir.Portfolios.CashAccount, :name},
          {Portfolixir.Portfolios.SecuritiesAccount, :name},
          {Portfolixir.Catalog.Security, :name},
          {Portfolixir.Classifications.Classification, :name},
          {Portfolixir.Buckets.View, :name},
          {Portfolixir.Ledger.Transaction, :notes},
          {Portfolixir.Knowledge.SecurityNote, :body}
        ] do
      assert named in swept
    end
  end

  # The S3/S4 review round (G24): a jsonb column refuses a NUL in a key or a
  # value as the text columns do, so a free-form map a schema casts meets the
  # text rule at any depth, and one added later without it fails here by name.
  test "every free-form map or list a schema casts meets the text rule at any depth" do
    swept =
      for module <- schemas(),
          bounded = module |> source!() |> checked_by(:Text, :validate_map),
          field <- module.__schema__(:fields),
          structured?(module.__schema__(:type, field)),
          not Map.has_key?(@not_free_structure, {module, field}) do
        assert field in bounded,
               "#{inspect(module)}.#{field} is a free-form field its changeset does not bound " <>
                 "with Portfolixir.Input.Text.validate_map/3"

        {module, field}
      end

    assert {Portfolixir.Catalog.Security, :attributes} in swept
  end

  defp structured?(:map), do: true
  defp structured?({:map, _inner}), do: true
  defp structured?({:array, _inner}), do: true
  defp structured?(_type), do: false
end
