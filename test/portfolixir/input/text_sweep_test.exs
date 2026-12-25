defmodule Portfolixir.Input.TextSweepTest do
  # The Sprint 15 lesson: a rule added to a write path is swept over every
  # writer of the table. What the text rule refuses is text_test.exs's subject.
  use Portfolixir.DataCase, async: true
  @moduletag :sweep

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Crashes.ManualWindow
  alias Portfolixir.Crashes.WindowName
  alias Portfolixir.Input.Text
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.LibSource
  alias Portfolixir.News.Feed
  alias Portfolixir.Portfolios.Snapshot
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.StatementSnapshot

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
    {Security, :feed} => "a supported-feed check",
    {Security, :latest_feed} => "a supported-feed check",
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

  # User story (E25 S4, G17, #889):
  # As the operator, or the agent, whose texts come from a form, the API or a
  # file,
  # I want every text a schema stores to meet the shared text rule,
  # so that a text the database would refuse is an error at its field, and a
  # column added later cannot miss the rule unseen.
  #
  # Acceptance criteria:
  # - Every text column of a schema stands in `Text.validate/3`, or in a check
  #   against a closed set, in the schema's own code; a comment or a doc string
  #   that names the call is no call.
  # - Excepted are the schemas the application alone writes and the columns
  #   registered above, each with the check it has instead.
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
          {Security, :name},
          {Portfolixir.Classifications.Classification, :name},
          {Portfolixir.Buckets.View, :name},
          {Portfolixir.Ledger.Transaction, :notes},
          {SecurityNote, :body}
        ] do
      assert named in swept
    end
  end

  @today ~D[2026-01-15]
  @now ~U[2026-01-15 10:00:00.000000Z]

  # Checked, and cast by no writer: the label of the token that wrote the row,
  # which the context states.
  @never_cast [{ManualWindow, :actor}]

  # The names things are told apart by lose the characters that render as
  # nothing (E25 S5, G23; S6, G21), where every other text refuses them.
  @stripped [
    {Security, :name},
    {AllowanceOrder, :holder},
    {AllowanceOrder, :institution},
    {Portfolixir.Tax.Profile, :holder},
    {StatementSnapshot, :holder},
    {StatementSnapshot, :institution}
  ]

  # The changeset of the writer that takes `value` for `field`.
  defp write(Feed, :last_error, value),
    do: Feed.health_changeset(%Feed{}, %{last_error: value})

  defp write(Security, :provider_currency, value),
    do: Security.provider_currency_changeset(%Security{}, value, @now)

  defp write(Prediction, :actor, value),
    do: Prediction.changeset(%Prediction{}, %{}, %{made_at: @now, author: :agent, actor: value})

  defp write(Prediction, field, value) do
    system = %{made_at: @now, author: :agent, actor: nil}
    Prediction.changeset(%Prediction{}, %{field => value}, system)
  end

  defp write(WindowName, field, value),
    do: WindowName.create_changeset(1, @today, %{field => value})

  defp write(module, field, value)
       when module in [ManualWindow, SecurityEvent, SecurityNote, Snapshot, StatementSnapshot],
       do: module.changeset(struct(module), %{field => value}, @today)

  defp write(module, field, value), do: module.changeset(struct(module), %{field => value})

  # Each table's checks of a text's length: name and definition.
  defp length_checks do
    %{rows: rows} =
      Repo.query!("""
      SELECT conrelid::regclass::text, conname, pg_get_constraintdef(oid)
      FROM pg_constraint
      WHERE contype = 'c' AND convalidated AND pg_get_constraintdef(oid) ~ '_length\\('
      """)

    rows
  end

  # How many characters each text column holds: the number of its CHECK, which
  # may be under the column's own width, or that width.
  defp widths do
    %{rows: columns} =
      Repo.query!("""
      SELECT table_name, column_name, character_maximum_length
      FROM information_schema.columns
      WHERE table_schema = 'public' AND character_maximum_length IS NOT NULL
      """)

    checked =
      for [table, _name, definition] <- length_checks(),
          [_match, column, width] <-
            Regex.scan(~r/char_length\(\(?(\w+)\)?(?:::text)?\) <= (\d+)/, definition),
          do: {{table, column}, String.to_integer(width)}

    columns
    |> Map.new(fn [table, column, width] -> {{table, column}, width} end)
    |> Map.merge(Map.new(checked))
  end

  # User story (E25 S3 F29, S4 G17 and G24, S6 G01 and G02, S7 G20):
  # As the operator, or the agent, who writes a text,
  # I want one its column cannot hold, or one with a character nobody sees,
  # refused at its field by the schema that stores it,
  # so that it is an error I can read and never a failed statement, whichever
  # way it came in.
  #
  # Acceptance criteria:
  # - A text one character longer than its column holds, one with a NUL and one
  #   with a zero-width space are errors at their field; a security's name and
  #   a tax record's holder and institution lose the last instead.
  # - A long text is taken up to the length its CHECK allows, and the database
  #   holds the merged attributes at twice the changeset's bound.
  test "every text a schema takes is refused past its column, with a NUL or an unseen character" do
    widths = widths()
    checks = length_checks()

    swept =
      for module <- schemas(),
          table = module.__schema__(:source),
          field <- module |> source!() |> checked_by(:Text, :validate) |> Enum.uniq(),
          {module, field} not in @never_cast do
        width = Map.fetch!(widths, {table, Atom.to_string(field)})

        for {refused, value} <- [
              {"a text of #{width + 1}", String.duplicate("ö", width + 1)},
              {"a NUL", "a\u0000b"}
            ] do
          assert Keyword.has_key?(write(module, field, value).errors, field),
                 "#{inspect(module)}.#{field} takes #{refused}"
        end

        unseen = write(module, field, "a\u200Bb")

        if {module, field} in @stripped,
          do: assert(unseen.changes[field] == "ab"),
          else:
            assert(
              Keyword.has_key?(unseen.errors, field),
              "#{inspect(module)}.#{field} takes an unseen character"
            )

        long? = Enum.any?(checks, &(Enum.at(&1, 1) == "#{table}_#{field}_length_check"))

        if long? do
          # An error a short text has as well is not about the length.
          [full, short] =
            for length <- [width, 1],
                do:
                  Keyword.take(write(module, field, String.duplicate("ö", length)).errors, [field])

          assert full == short, "#{inspect(module)}.#{field} at #{width}"
        end

        {module, field, long?}
      end

    for {module, field, long?} <- [
          {Security, :name, false},
          {Security, :note, true},
          {SecurityNote, :body, true},
          {SecurityNote, :invalidation_condition, true},
          {SecurityEvent, :note, true},
          {Portfolixir.Portfolios.PolicyRuleVersion, :note, true},
          {Portfolixir.Ledger.Transaction, :notes, true}
        ] do
      assert {module, field, long?} in swept
    end

    assert Enum.any?(checks, fn [table, _name, definition] ->
             table == "securities" and
               definition =~
                 "octet_length((attributes)::text) <= #{2 * Text.attributes_max_bytes()}"
           end)
  end

  # User story (E25 S4, G24, #889):
  # As the operator, or the agent, who hands over a free-form map,
  # I want its keys and values to meet the text rule at any depth,
  # so that a NUL inside it, which a jsonb column refuses as a text column does,
  # is an error at its field.
  #
  # Acceptance criteria:
  # - Every map and list a schema casts stands in `Text.validate_map/3`; the
  #   fields registered above hold no caller's text, each with what it holds.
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

    assert {Security, :attributes} in swept
  end

  defp structured?(:map), do: true
  defp structured?({:map, _inner}), do: true
  defp structured?({:array, _inner}), do: true
  defp structured?(_type), do: false
end
