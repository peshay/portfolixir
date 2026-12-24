defmodule Portfolixir.Input.BoundedDateSweepTest do
  # The Sprint 15 lesson: a rule added to a write path is swept over every
  # writer of the table. What a bounded date refuses is
  # bounded_date_test.exs's subject.
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Portfolixir.Catalog.MarketDataBounds
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.LibSource

  # Date fields no changeset casts, each with the writer that sets it.
  @not_cast %{
    # Set only by the context closing a version, from a date it computed or
    # a retirement date parsed through BoundedDate.parse/1.
    {Portfolixir.Portfolios.PolicyRuleVersion, :valid_until} => "set by the context"
  }

  defp schemas do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)

    Enum.filter(modules, fn module ->
      Code.ensure_loaded?(module) and function_exported?(module, :__schema__, 1) and
        not is_nil(module.__schema__(:source))
    end)
  end

  defp date_fields(module) do
    for field <- module.__schema__(:fields),
        module.__schema__(:type, field) == :date,
        not Map.has_key?(@not_cast, {module, field}),
        do: field
  end

  # Every function of the source that casts one of the `fields` and bounds it
  # neither itself nor in a local function it calls. The syntax tree is read,
  # never a comment or a doc string that merely names the call. A field list
  # that is no list there (a variable) may hold any field.
  defp unbounded(source, fields) do
    tree = tree(source)
    attributes = LibSource.attributes(tree)
    defs = LibSource.defs(tree)

    for {name, _head, body} <- defs,
        field <- fields,
        LibSource.found?(body, &casts?(&1, field, attributes)),
        not LibSource.found?(reached([name], defs), &bounds?(&1, field, attributes)),
        do: {name, field}
  end

  defp tree(source), do: source |> LibSource.parse!() |> Macro.prewalk(&LibSource.unpipe/1)

  defp casts?({:cast, _, [_data, _params, list | _opts]}, field, attributes) do
    list = resolve(list, attributes)
    names?(list, field) or LibSource.found?(list, &variable?/1)
  end

  defp casts?({{:., meta, [_module, :cast]}, _, args}, field, attributes),
    do: casts?({:cast, meta, args}, field, attributes)

  defp casts?(_node, _field, _attributes), do: false

  # BoundedDate.validate(changeset, fields) or MarketDataBounds.validate(
  # changeset, date_field, ...), not what stands in the changeset's place.
  defp bounds?(
         {{:., _, [{:__aliases__, _, module}, :validate]}, _, [_changeset, dates | _]},
         field,
         attributes
       ),
       do:
         List.last(module) in [:BoundedDate, :MarketDataBounds] and
           dates |> resolve(attributes) |> names?(field)

  defp bounds?(_node, _field, _attributes), do: false

  # The list with each module attribute in it replaced by its value.
  defp resolve(list, attributes) do
    Macro.postwalk(list, fn
      {:@, _, [{name, _, _}]} when is_map_key(attributes, name) ->
        resolve(attributes[name], Map.delete(attributes, name))

      node ->
        node
    end)
  end

  defp names?(list, field) do
    LibSource.found?(list, fn
      {:sigil_w, _, [{:<<>>, _, [words]}, ~c"a"]} -> Atom.to_string(field) in String.split(words)
      node -> node == field
    end)
  end

  defp variable?({name, _, context}), do: is_atom(name) and is_atom(context)
  defp variable?(_node), do: false

  # The bodies of the named functions and of every local function they call.
  defp reached(names, defs) do
    bodies = for {name, _head, body} <- defs, name in names, do: body

    called =
      for {name, _head, _body} <- defs,
          name not in names,
          LibSource.found?(bodies, &match?({^name, _, _}, &1)),
          uniq: true,
          do: name

    if called == [], do: bodies, else: reached(names ++ called, defs)
  end

  # User story (E25 S4, F70, #889; the test review, G-118):
  # As the maintainer adding a second changeset to a schema,
  # I want the sweep to judge every function that casts a date by itself,
  # so that one changeset's bound does not pass for another that has none.
  #
  # Acceptance criteria:
  # - A cast is refused by its function's name unless that function, or a local
  #   one it calls, hands the field to the bound; a bound named in a comment, or
  #   one on another field, is none.
  # - The fields of a cast are read through the module's attributes; a list the
  #   caller gives may hold any field.
  test "a cast of a date field without the bound is refused, whatever else bounds it" do
    for {what, code, unbounded} <- [
          {"bounded in its pipeline",
           "def new(s, a), do: s |> cast(a, [:as_of]) |> BoundedDate.validate([:as_of])", []},
          {"bounded among others",
           "def new(s, a), do: s |> cast(a, [:as_of]) |> BoundedDate.validate([:day, :as_of])",
           []},
          {"bounded with its value",
           "def new(s, a), do: s |> cast(a, [:as_of]) |> MarketDataBounds.validate(:as_of, :close, 1)",
           []},
          {"bounded in a local function",
           """
           def new(s, a), do: s |> cast(a, [:as_of]) |> rules()
           defp rules(c), do: c |> validate_required([:as_of]) |> dates()
           defp dates(c), do: BoundedDate.validate(c, [:as_of])
           """, []},
          {"another field cast", "def rename(s, a), do: cast(s, a, [:name])", []},
          {"other fields cast through an attribute",
           """
           @fields [:name, :note]
           def rename(s, a), do: cast(s, a, @fields)
           """, []},
          {"a second changeset without the bound",
           """
           def new(s, a), do: s |> cast(a, [:as_of]) |> BoundedDate.validate([:as_of])
           def redate(s, a), do: s |> cast(a, [:as_of]) |> validate_required([:as_of])
           """, [redate: :as_of]},
          {"named in a comment and a doc string",
           """
           # BoundedDate.validate(c, [:as_of])
           @doc "BoundedDate.validate(c, [:as_of])"
           def new(s, a), do: s |> cast(a, [:as_of]) |> BoundedDate.validate([:day])
           """, [new: :as_of]},
          {"cast through attributes",
           """
           @base ~w(note as_of)a
           @fields [:name | @base]
           @fields [:day | @fields]
           def new(s, a), do: Ecto.Changeset.cast(s, a, @fields, empty_values: [])
           """, [new: :as_of]},
          {"cast from a list the caller gives",
           "def confirm(s, a, fields), do: cast(s, a, fields)", [confirm: :as_of]}
        ] do
      assert {what, unbounded("defmodule Probe do\n#{code}\nend", [:as_of])} == {what, unbounded}
    end
  end

  # User story (E25 S4, F70, #889):
  # As the operator, or the agent, whose dates come from a form, the API or a
  # file,
  # I want every date a schema stores to meet the shared bounded date,
  # so that a year typed wrong is refused at the field, and a date field added
  # later cannot miss the rule unseen.
  #
  # Acceptance criteria:
  # - No function under lib/ casts a schema's date field without the bound,
  #   whether it stands in the schema's own file or in another.
  # - A date field that no function casts is bounded in its schema's file. The
  #   one exception is a policy rule version's end, which the context sets from
  #   a date it computed or parsed through the bound.
  test "every cast date field of every schema meets the bounded date" do
    schemas = Enum.group_by(schemas(), &source_path/1)
    dates = for module <- schemas(), field <- date_fields(module), do: {module, field}

    # The sweep saw the tables the finding named.
    for {module, field} <- [
          {Portfolixir.Ledger.Transaction, :date},
          {Portfolixir.Portfolios.PolicyRuleVersion, :valid_from},
          {Portfolixir.Portfolios.Snapshot, :as_of},
          {Portfolixir.Tax.StatementSnapshot, :as_of}
        ],
        do: assert({module, field} in dates)

    # A file without a schema casts another file's rows, so any date field.
    any = dates |> Enum.map(&elem(&1, 1)) |> Enum.uniq()

    unbounded =
      for path <- Path.wildcard("lib/**/*.ex"),
          source = LibSource.read!(path),
          source =~ "cast(",
          fields = if(own = schemas[path], do: Enum.flat_map(own, &date_fields/1), else: any),
          {function, field} <- unbounded(source, fields),
          do: "#{path}: #{function} casts :#{field}"

    assert unbounded == [],
           "bound the date with Portfolixir.Input.BoundedDate.validate/2: #{inspect(unbounded)}"

    # A field no function casts is set another way (`change/2`), and is bounded
    # in the module or named above.
    never =
      for {module, field} <- dates,
          tree = module |> source_path() |> LibSource.read!() |> tree(),
          attributes = LibSource.attributes(tree),
          not LibSource.found?(tree, &bounds?(&1, field, attributes)),
          do: {module, field}

    assert never == []
  end

  defp source_path(module),
    do: module.__info__(:compile)[:source] |> List.to_string() |> Path.relative_to_cwd()

  # User story (E25 S4, F70, #889):
  # As the maintainer reading the sweep, which takes the market-data rule for a
  # bound,
  # I want that rule to refuse what the bounded date refuses,
  # so that the sweep's word holds for quotes and rates as well.
  test "the market-data bound includes the bounded date" do
    changeset =
      {%{}, %{date: :date, close: :decimal}}
      |> Ecto.Changeset.cast(%{"date" => "1899-12-31", "close" => "1"}, [:date, :close])
      |> MarketDataBounds.validate(:date, :close, MarketDataBounds.close_column())

    assert [date: {message, _}] = changeset.errors
    assert message == BoundedDate.message()
    refute MarketDataBounds.plausible?(~D[1899-12-31], "1", MarketDataBounds.close_column())
  end
end
