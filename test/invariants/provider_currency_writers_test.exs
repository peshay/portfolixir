defmodule Portfolixir.Invariants.ProviderCurrencyWritersTest do
  # The quote provider's stated currency (#1415): `provider_currency` and
  # `provider_currency_at` are written by one changeset,
  # `Security.provider_currency_changeset/3`, inside
  # `Catalog.put_provider_currency/4`. This gate reads from the source who
  # calls that function and who writes either column.
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.LibSource

  # Every caller, and why it may set what a provider stated.
  @callers %{
    {"lib/portfolixir/catalog/quote_sync.ex", :keep_provider_currency} =>
      "the quote sync's record of what its provider stated, a refused answer's too, as the " <>
        "system job `quote_sync` (B5)",
    {"lib/portfolixir/lifecycle/security_merge.ex", :carry_provider_currency} =>
      "a security merge carries the source's value and its time onto a target that has none, " <>
        "under the merge's actor, because the source's quotes move with it"
  }

  # The one function that may name either column in a write.
  @writers %{
    {"lib/portfolixir/catalog/security.ex", :provider_currency_changeset} =>
      "the changeset `put_provider_currency/4` builds"
  }

  @columns ~w(provider_currency provider_currency_at)
  @field_writes ~w(cast put_change force_change change insert_all update_all)a

  # User story (Sprint 28 closing act, QA2):
  # As the maintainer of the provider-currency column,
  # I want every caller of `Catalog.put_provider_currency/4` and every write
  # naming `provider_currency` or `provider_currency_at` known by name,
  # so that no API controller, import or second job can set what a provider
  # stated under another actor without a reviewer reading it.
  #
  # Acceptance criteria:
  # - The functions calling `put_provider_currency` are exactly the
  #   classified callers.
  # - The functions whose change, put_change, force_change, cast, update_all
  #   or insert_all names either column (a module attribute's list
  #   included) are exactly the registered builder, and no raw SQL UPDATE of
  #   securities sets either.
  test "the provider currency's callers and writers are exactly the classified set" do
    sources = for path <- Path.wildcard("lib/**/*.ex"), do: {path, LibSource.read!(path)}

    sources
    |> Enum.flat_map(fn {path, source} -> callers(path, source) end)
    |> assert_registry(@callers, "callers of Catalog.put_provider_currency/4")

    sources
    |> Enum.flat_map(fn {path, source} -> writers(path, source) end)
    |> assert_registry(@writers, "writers of a security's provider_currency (#1415)")
  end

  # Each function as it stands in a module, and what the sweep names it for.
  # `@fields` is a list the module holds.
  @samples [
    {"a call of the writer",
     ~s|def f(actor, s), do: Catalog.put_provider_currency(actor, s, "USD", DateTime.utc_now())|,
     :caller},
    {"a change", ~s{def f(s), do: s |> Ecto.Changeset.change(provider_currency: "USD")}, :writer},
    {"a put_change", "def f(cs), do: Changeset.put_change(cs, :provider_currency_at, nil)",
     :writer},
    {"an imported force_change", ~s|def f(cs), do: force_change(cs, :provider_currency, "USD")|,
     :writer},
    {"a cast", "def f(s, p), do: Ecto.Changeset.cast(s, p, [:name, :provider_currency])",
     :writer},
    {"a cast of a list the module holds", "def f(s, p), do: cast(s, p, @fields)", :writer},
    {"an update_all",
     "def f(id), do: from(s in Security, where: s.id == ^id) " <>
       "|> Repo.update_all(set: [provider_currency_at: nil])", :writer},
    {"an upsert",
     "def f(rows), do: Repo.insert_all(Security, rows, " <>
       "on_conflict: {:replace, [:provider_currency]})", :writer},
    {"raw SQL", ~s|def f, do: Repo.query!("UPDATE securities SET provider_currency = 'USD'")|,
     :raw_sql},
    {"a value that spells the column",
     ~s|def f(s), do: Ecto.Changeset.change(s, name: "provider_currency")|, nil},
    {"a read", "def f(s), do: s.provider_currency", nil}
  ]

  test "the sweep names each kind of caller and writer, and no other function" do
    named =
      for {what, code, _expected} <- @samples do
        source = """
        defmodule Sample do
          @fields [:name, :provider_currency]
          #{code}
        end
        """

        case {callers("sample.ex", source), writers("sample.ex", source)} do
          {[{"sample.ex", :f}], []} -> {what, :caller}
          {[], [{"sample.ex", :f}]} -> {what, :writer}
          {[], [{"sample.ex", :raw_sql}]} -> {what, :raw_sql}
          {[], []} -> {what, nil}
        end
      end

    assert named == for({what, _code, expected} <- @samples, do: {what, expected})
  end

  defp callers(path, source) do
    for {name, _head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
        LibSource.found?(body, &calls_the_writer?/1),
        uniq: true,
        do: {path, name}
  end

  defp calls_the_writer?({{:., _, [_module, :put_provider_currency]}, _, _args}), do: true
  defp calls_the_writer?({:put_provider_currency, _, args}), do: is_list(args)
  defp calls_the_writer?(_node), do: false

  # A function that writes either column, named as an atom, in a word list or by
  # an attribute that holds one; and a raw SQL UPDATE of securities that sets one.
  defp writers(path, source) do
    tree = LibSource.parse!(source)
    attributes = LibSource.attributes(tree)

    functions =
      for {name, _head, body} <- LibSource.defs(tree),
          LibSource.found?(body, &writes_a_column?(&1, attributes)),
          uniq: true,
          do: {path, name}

    raw_sql =
      for text <- LibSource.nodes(tree),
          is_binary(text) and text =~ ~r/\bUPDATE\s+securities\s+SET\b[^;]*\bprovider_currency/i,
          uniq: true,
          do: {path, :raw_sql}

    functions ++ raw_sql
  end

  defp writes_a_column?({{:., _, [_module, fun]}, meta, args}, attributes),
    do: writes_a_column?({fun, meta, args}, attributes)

  defp writes_a_column?({fun, _, args}, attributes) when fun in @field_writes and is_list(args),
    do: LibSource.names_field?(args, @columns, attributes)

  defp writes_a_column?(_node, _attributes), do: false
end
