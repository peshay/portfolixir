defmodule Portfolixir.Invariants.BlastRadiusWideningTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  alias Portfolixir.Catalog.LogoFetch
  alias Portfolixir.Catalog.QuoteWrite
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.LibSource

  # User story (2026-07-29, ADR-0032 §3.3; carried forward by ADR-0039):
  # As a maintainer who accepted targeted cache invalidation,
  # I want a mechanical gate that fails if the blast-radius resolver ever
  # answers narrowly for a write it cannot resolve,
  # so that a write kind nobody wired up degrades to "recompute everything" and
  # never to "recompute nothing".
  #
  # Acceptance criteria:
  # - Every public resolver of the module is known here: a new one fails until
  #   its own rows stand below.
  # - A type nobody wired up answers `:all` for every record there is, and a
  #   quote without a security's id does too.
  # - A type the module names answers `:all` for a record that says neither
  #   whose it is nor what it holds. Those no figure reads are registered, each
  #   with its reason: an empty answer is a decision, never a default.
  # - Only the last clause of a resolver leaves the type open, and it answers
  #   `:all`. This is read from the source, whatever the clause is written like.
  #
  # The exchange-rate resolver takes no argument, so it has no record to fail
  # on: `test/portfolixir/derived/blast_radius_test.exs` holds the three currency
  # sets it reads by a portfolio of each, and the foreign security's by any kind
  # of booking.

  @source "lib/portfolixir/derived/blast_radius.ex"

  # The resolvers of a write take its type and its record.
  @of_writes [:for_write, :securities_for_write]
  @of_quotes [:for_quote, :securities_for_quote]
  @of_rates [:for_exchange_rate]

  test "every public function of the module is a resolver this gate knows" do
    assert BlastRadius.__info__(:functions) |> Keyword.keys() |> Enum.sort() ==
             Enum.sort(@of_writes ++ @of_quotes ++ @of_rates),
           "a new resolver needs its rows in #{Path.relative_to_cwd(__ENV__.file)}"
  end

  test "a write of a type nobody wired up recomputes everything, whatever its record" do
    ids = %{id: 1, portfolio_id: 1, security_id: 1}
    records = [%{} | for(field <- Map.keys(ids), do: Map.take(ids, [field]))]
    records = [ids | records] ++ for module <- stored(), do: struct(module, ids)

    narrow =
      for resolver <- @of_writes,
          record <- records,
          answers_less?(resolver, "a_write_nobody_wired_up", record),
          do: {resolver, shape(record)}

    assert narrow == []

    for resolver <- @of_quotes, id <- [nil, "7", %{security_id: 7}] do
      assert apply(BlastRadius, resolver, [id]) == :all, "#{resolver} of #{inspect(id)}"
    end
  end

  # The types whose record, for all it leaves open, moves no portfolio's
  # figures; each is answered for its own struct only.
  @standard "a standard the findings read under the rules' own counter, not a figure"
  @knowledge "knowledge about a security, which no walk, quote, rate or rule reads"
  @merge "a merge's own record: the rows it moves are journaled one by one"
  @news "a news item's place or label, which no walk, quote, rate or rule reads"
  @crash "a window's name or span, which the crash rankings read when asked"
  @request "a request that left the instance; an image it brings is journaled as the security's"
  @arrangement "what a dashboard shows and over which span, read when it is drawn"
  @no_portfolio %{
    {"policy_rule", "PolicyRule"} => @standard,
    {"policy_rule_version", "PolicyRuleVersion"} => @standard,
    {"merge_record", "MergeRecord"} => @merge,
    {"retired_import_hash", "RetiredImportHash"} => @merge,
    {"security_note", "SecurityNote"} => @knowledge,
    {"security_event", "SecurityEvent"} => @knowledge,
    {"prediction", "Prediction"} => @knowledge,
    {"news_label", "Label"} => @news,
    {"news_item", "Item"} => @news,
    {"setting", "Setting"} => "a preference such as the view a page opens on, not a figure",
    {"crash_window_name", "WindowName"} => @crash,
    {"crash_manual_window", "ManualWindow"} => @crash,
    {"dashboard", "Dashboard"} => @arrangement,
    {"period", "SavedPeriod"} => @arrangement,
    {"dashboard_seed", "Seed"} => @arrangement,
    {"logo_fetch", "LogoFetch"} => @request
  }

  test "a record that cannot be resolved recomputes every portfolio, but for what no figure reads" do
    assert_registry(narrowed(:for_write), @no_portfolio, "writes that move no portfolio")
  end

  # The types that write nothing a security's own series is read from.
  @no_security %{
    "who holds what, not the security's own row, quotes or splits" =>
      ~w(portfolio cash_account securities_account),
    "how holdings are grouped, weighted or limited" =>
      ~w(bucket cash_account_bucket_assignment depot_bucket_assignment position_bucket_override
         view classification category security_category_assignment target target_plan
         policy_rule policy_rule_version snapshot),
    "what is known, said or foretold about a security" =>
      ~w(security_note security_event security_identifier_alias prediction news_item news_label
         crash_window_name crash_manual_window),
    "what a merge leaves behind: the rows it moves are journaled one by one" =>
      ~w(merge_record retired_import_hash),
    "the taxpayer's side, read from the bookings" =>
      ~w(allowance_order tax_parameters tax_profile tax_statement_snapshot),
    "how the app is arranged, not what it holds" => ~w(dashboard period setting),
    "a request that left the instance, not a record of the security" => ~w(logo_fetch)
  }

  test "a record that cannot be resolved recomputes every security, but for what holds none of its data" do
    cash_only = %{{"transaction", "Transaction"} => "a booking of cash alone names no security"}

    registered =
      for {reason, types} <- @no_security,
          type <- types,
          into: cash_only,
          do: {{type, :any}, reason}

    assert_registry(narrowed(:securities_for_write), registered, "writes that move no security")
  end

  test "only the last clause of a resolver leaves the type open, and it answers :all" do
    source = LibSource.read!(@source)

    for resolver <- @of_writes do
      assert open_clauses(source, resolver) == [{:last, :all}], "#{resolver}"
    end

    attack = """
    defmodule Attack do
      def for_write("portfolio", %{id: id}), do: [id]
      def for_write(type, %{owner: owner}) when is_binary(type), do: [owner]
      def for_write(_type, %{__struct__: _any}), do: []
      def for_write(type, _record) when type in @listed, do: []
      def for_write(_type, _record), do: :all
    end
    """

    assert open_clauses(attack, :for_write) == [:earlier, :earlier, {:last, :all}]
  end

  # `{type, struct's name}` of every write whose record leaves everything open
  # and which the resolver answers with less than `:all`; `{type, :any}` where
  # it does so for a record of any shape.
  defp narrowed(resolver) do
    for type <- named_types(), reduce: [] do
      found ->
        narrow = for record <- unresolved(), answers_less?(resolver, type, record), do: record

        if %{} in narrow,
          do: [{type, :any} | found],
          else: for(%module{} <- narrow, uniq: true, do: {type, name(module)}) ++ found
    end
  end

  defp answers_less?(resolver, type, record),
    do: apply(BlastRadius, resolver, [type, record]) != :all

  # Every type the module names, in a clause or in a list.
  defp named_types do
    tree = @source |> LibSource.read!() |> LibSource.parse!()
    listed = tree |> LibSource.attributes() |> Map.fetch!(:feeds_no_security_data) |> words()

    named =
      for {resolver, head, _body} <- LibSource.defs(tree),
          resolver in @of_writes,
          type = type_argument(head),
          is_binary(type),
          do: type

    Enum.uniq(named ++ listed)
  end

  defp words({:sigil_w, _, [{:<<>>, _, [text]}, _]}), do: String.split(text)

  # A bulk write's aggregate, a record that lost its ids, and the struct of
  # what the journal alone holds, of every table and of every kind of booking
  # with nothing filled in.
  defp unresolved do
    [%{}, %{id: nil, portfolio_id: nil, security_id: nil}] ++
      Enum.map([LogoFetch, QuoteWrite | stored()], &struct/1) ++
      for kind <- Transaction.kinds(), do: %Transaction{type: kind}
  end

  defp shape(%module{}), do: name(module)
  defp shape(record), do: Map.keys(record)

  # The modules the app stores its records as.
  defp stored do
    {:ok, modules} = :application.get_key(:portfolixir, :modules)
    for module <- modules, Code.ensure_loaded?(module), schema?(module), do: module
  end

  defp schema?(module), do: function_exported?(module, :__schema__, 1)

  defp name(module), do: module |> Module.split() |> List.last()

  # The clauses of `resolver` that take a type they do not name, in order: the
  # function's last with its answer, one before it as `:earlier`.
  defp open_clauses(source, resolver) do
    clauses =
      for {^resolver, head, body} <- source |> LibSource.parse!() |> LibSource.defs(),
          do: {type_argument(head), body[:do]}

    last = length(clauses)

    for {{:open, answer}, place} <- Enum.with_index(clauses, 1),
        do: if(place == last, do: {:last, answer}, else: :earlier)
  end

  # The type a clause's head names: one word, `:listed` where a guard takes it
  # from a list, `:open` else.
  defp type_argument({:when, _, [{_name, _, [type | _]}, guard]}) do
    listed? =
      LibSource.found?(guard, fn
        {:in, _, [{name, _, _}, _list]} -> match?({^name, _, _}, type)
        _node -> false
      end)

    if listed?, do: :listed, else: named(type)
  end

  defp type_argument({_name, _, [type | _]}), do: named(type)

  defp named(type), do: if(is_binary(type), do: type, else: :open)
end
