defmodule Portfolixir.Invariants.DerivedNeverAWriteSourceTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # User story (ADR-0039 §5 I7):
  # As a maintainer trusting every financial write to be derived from the
  # ledger alone,
  # I want a mechanical gate that fails when any module outside the derived
  # layer's few named collaborators references Portfolixir.Derived,
  # so that no booking, import decision or consistency finding can ever read
  # the materialized layer instead of the ledger — statically checkable, the
  # same construction as web_repo_boundary_test.exs.
  #
  # Acceptance criteria:
  # - No source file under lib/portfolixir/ or lib/portfolixir_web/ references
  #   the derived layer, except:
  #   * the derived layer itself (lib/portfolixir/derived/**),
  #   * the registered readers (the performance walk, its warm-up and the
  #     benchmark comparison that reads through the same mechanism),
  #   * the write seams, which may reference ONLY the Invalidation announcer —
  #     writes announce, they never read.
  # - The scan is AST-based and resolves aliases (N-82), so "Derived" in a
  #   comment or string never counts, and an aliased `Invalidation.after_write`
  #   does.
  # - An allowlist entry names what its source still references, and no
  #   lifecycle merge has one.
  # - No module that writes a row, itself or through a function of another
  #   module, reads the layer: not directly, not through a registered reader, nor
  #   through a module that reads one. Only the dashboards do, whose widgets name
  #   the reads they show, and store no figure.

  @sources Path.wildcard("lib/portfolixir/**/*.ex") ++
             Path.wildcard("lib/portfolixir_web/**/*.ex")

  # File => module paths under Portfolixir.Derived it may reference.
  @allowed %{
    "lib/portfolixir/portfolios/performance.ex" => [[:Portfolixir, :Derived]],
    "lib/portfolixir/portfolios/performance/warmup.ex" => [[:Portfolixir, :Derived]],
    # The benchmark comparison (ADR-0046 §5): a registered read model over
    # a walk and a benchmark price series, memoised through the same
    # facade the walk uses. It has no write path.
    "lib/portfolixir/portfolios/performance/benchmark.ex" => [[:Portfolixir, :Derived]],
    # The contribution analysis (ADR-0051 §12, FR-41): a registered read model
    # over the walk kept apart per position inside a period's window, keyed
    # under the portfolio basis (or the global basis for a view across
    # portfolios) at lifetime `:request`. It has no write path.
    "lib/portfolixir/portfolios/performance/contribution.ex" => [[:Portfolixir, :Derived]],
    # The stacked value chart's bands (FR-53, I34 step 1): a registered read
    # model over the contribution walk keeping each day's terms apart, keyed
    # like the contribution table plus the request, at lifetime `:request`.
    # It has no write path.
    "lib/portfolixir/portfolios/performance/bands.ex" => [[:Portfolixir, :Derived]],
    # The per-security derived metrics (ADR-0047 §8, FR-39): a registered read
    # model over one security's stored close series, served through the same
    # facade at lifetime `:none` — it has no write path, and the reason its
    # lifetime is `:none` is that its invalidation seam does not exist yet.
    "lib/portfolixir/catalog/security_metrics.ex" => [[:Portfolixir, :Derived]],
    # The halving cycles read (ADR-0060 §10, FR-58): a registered read model
    # over one security's closes and halving events, served through the same
    # facade at lifetime `:none`, computed at every read. It has no write path.
    "lib/portfolixir/catalog/security_cycles.ex" => [[:Portfolixir, :Derived]],
    # The per-portfolio and per-view derived metrics (ADR-0047 §8, FR-40): a
    # registered read model over the walk and the Top-N close series, keyed
    # under the portfolio basis at lifetime `:request`. It has no write path.
    "lib/portfolixir/portfolios/risk_metrics.ex" => [[:Portfolixir, :Derived]],
    # The policy findings (ADR-0049 §5): a registered read model over the
    # reads above, keyed under the portfolio basis and the rules counter at
    # lifetime `:request`. It has no write path.
    "lib/portfolixir/portfolios/policy_findings.ex" => [[:Portfolixir, :Derived]],
    "lib/portfolixir/journal.ex" => [[:Portfolixir, :Derived, :Invalidation]],
    "lib/portfolixir/fx.ex" => [[:Portfolixir, :Derived, :Invalidation]],
    "lib/portfolixir/catalog/quotes.ex" => [[:Portfolixir, :Derived, :Invalidation]],
    # The policy-rule write path (ADR-0049 §5) announces its own rules
    # counter; it reads nothing derived.
    "lib/portfolixir/portfolios/policy_rules.ex" => [[:Portfolixir, :Derived, :Invalidation]],
    # Supervision only: the memo table's owner, the background refresher and
    # the post-commit bump (E25 S6, F47) start with the app, and the
    # refresher is handed the warm-up it must call. Starting a process is not
    # reading a derived value.
    "lib/portfolixir/application.ex" => [
      [:Portfolixir, :Derived, :Memo],
      [:Portfolixir, :Derived, :Refresher],
      [:Portfolixir, :Derived, :PostCommit]
    ],
    # The release twin of `mix portfolixir.derived.rebuild` (ADR-0045 §2,
    # #760): the same drop-and-rebuild call the Mix task makes, reachable
    # from an image without Mix. Rebuilding is not reading a derived value.
    "lib/portfolixir/release.ex" => [[:Portfolixir, :Derived]]
  }

  # The derived layer itself: its facade and its internals.
  defp derived_layer?(path) do
    path == "lib/portfolixir/derived.ex" or String.starts_with?(path, "lib/portfolixir/derived/")
  end

  # ADR-0050 §13: a lifecycle merge restates balance anchors and checks the
  # merged balance from the Ledger projection over stored rows (§7 steps 4
  # and 6), and a depot or security merge states positions and checks the
  # merged quantities from the Ledger's own folds (§7's depot linearity, §9's
  # security linearity), never from a derived value — its writes announce through the journal like every
  # other write. Its modules are named here, so a move
  # out of the scanned tree, or an allowlist entry, cannot take them out of
  # the gate.
  @merge_sources ~w(
    lib/portfolixir/lifecycle/cash_merge.ex
    lib/portfolixir/lifecycle/depot_merge.ex
    lib/portfolixir/lifecycle/merge_figures.ex
    lib/portfolixir/lifecycle/merge_flow.ex
    lib/portfolixir/lifecycle/merge_writer.ex
    lib/portfolixir/lifecycle/plan_digest.ex
    lib/portfolixir/lifecycle/position_membership.ex
    lib/portfolixir/lifecycle/security_merge.ex
  )

  test "a module references of the derived layer what the allowlist names, and no merge module any" do
    found = for path <- @sources, into: %{}, do: {path, derived_references(LibSource.read!(path))}

    offenders =
      for {path, references} <- Enum.sort(found),
          not derived_layer?(path),
          reference <- references -- Map.get(@allowed, path, []) do
        "#{path}: references #{Enum.join(reference, ".")}"
      end

    stale =
      for {path, modules} <- @allowed,
          module <- modules -- Map.get(found, path, []),
          do: "#{path}: #{Enum.join(module, ".")}"

    assert offenders == [],
           "Only the ledger is authoritative: write paths and surfaces must not " <>
             "read the derived layer, and a write seam may name its announcer alone " <>
             "(ADR-0039 I7). Offenders:\n" <> Enum.join(offenders, "\n")

    assert stale == [],
           "Allowlisted references no source makes any more:\n" <> Enum.join(stale, "\n")

    assert @merge_sources -- @sources == [], "merge modules that left the ADR-0039 I7 scan"

    assert Enum.filter(@merge_sources, &Map.has_key?(@allowed, &1)) == [],
           "a merge module may not be allowlisted"
  end

  @benchmark [:Portfolixir, :Portfolios, :Performance, :Benchmark]

  # What a reader computes from its arguments alone: a call of it reads nothing
  # stored, so it is not the way to the layer.
  @pure %{
    {@benchmark, :exact_rate} => "a rate as the exact Decimal it was typed as (ADR-0055)",
    {@benchmark, :daily_rate_factor} => "a yearly rate's factor of one day (ADR-0046)"
  }

  # The modules that write and reach the layer all the same, by what they store.
  @writes_no_figure %{
    "lib/portfolixir/application.ex" =>
      "the boot: it seeds the built-in trees and the starters, and hands on the warm-up",
    "lib/portfolixir/dashboards.ex" =>
      "a dashboard's layout, checked against the widgets there are",
    "lib/portfolixir/dashboards/starters.ex" => "the starter dashboards' layouts, stored once"
  }

  test "no module that writes a row reaches the derived layer" do
    trees =
      for path <- @sources,
          not String.starts_with?(path, "lib/portfolixir_web/"),
          not derived_layer?(path),
          into: %{},
          do: {path, path |> LibSource.read!() |> SourceAliases.resolve()}

    readers = reading_the_layer(trees)
    writers = writing_functions(trees)
    writing = for {path, _through} <- readers, writes?(trees[path], writers), do: path
    routes = for path <- writing -- Map.keys(@writes_no_figure), do: route(path, readers, trees)

    assert routes == [],
           "A module that writes reaches the derived layer: read the ledger instead, or list " <>
             "the module in @writes_no_figure if it stores no figure (ADR-0039 I7):\n" <>
             (routes |> Enum.sort_by(&String.length/1) |> Enum.join("\n"))

    assert Map.keys(@writes_no_figure) -- writing == [], "a listed module that reads no layer"

    called =
      for {_path, tree} <- trees,
          node <- LibSource.nodes(tree),
          {pure, _args} <- [pure(node)],
          uniq: true,
          do: pure

    assert Map.keys(@pure) -- called == [], "a pure function no module calls any more"
  end

  test "a reader is found through the modules between it and the layer" do
    modules = fn modules ->
      for {name, body} <- modules, into: %{} do
        {name, SourceAliases.resolve("defmodule Portfolixir.#{name} do\n#{body}\nend")}
      end
    end

    reads = %{
      "Walk" => "def figures(id), do: Portfolixir.Derived.fetch(:walk, id, fn -> id end)",
      "Portfolios.Performance.Benchmark" => """
        def compare(id), do: Portfolixir.Derived.fetch(:comparison, id, fn -> id end)
        def exact_rate(rate), do: rate
      """,
      "Risk" => "alias Portfolixir.Walk\ndef lens(id), do: Walk.figures(id)",
      "Tax" => """
        def book(figure), do: record(figure)
        defdelegate keep(figure), to: Portfolixir.Tax, as: :book
        def all(figure), do: Repo.all(figure)
        defp record(figure), do: Repo.insert(figure)
      """
    }

    for {what, writer, found} <- [
          {"a reader called", "def book(id), do: Repo.insert(Portfolixir.Walk.figures(id))",
           true},
          {"a figure handed to a writer",
           "def book(id), do: Portfolixir.Tax.book(Portfolixir.Walk.figures(id))", true},
          {"a figure handed to a writer's other name",
           "def book(id), do: Portfolixir.Tax.keep(Portfolixir.Walk.figures(id))", true},
          {"a figure beside a read of a module that writes elsewhere",
           "def list(id), do: Portfolixir.Tax.all(Portfolixir.Walk.figures(id))", false},
          {"a reader handed on",
           "def book(id), do: id |> with_figures(Portfolixir.Walk) |> Repo.insert()", true},
          {"a reader's reader",
           "alias Portfolixir.{Risk}\ndef book(id), do: Repo.insert(Risk.lens(id))", true},
          {"a pure function of a reader",
           "alias Portfolixir.Portfolios.Performance.Benchmark\ndef book(rate), do: Repo.insert(Benchmark.exact_rate(rate))",
           false},
          {"a reader's figures beside it",
           "alias Portfolixir.Portfolios.Performance.Benchmark\ndef book(rate), do: Repo.insert(Benchmark.exact_rate(Benchmark.compare(rate)))",
           true},
          {"no reader", "def book(id), do: Repo.insert(Portfolixir.Projection.balance(id))",
           false}
        ] do
      trees = reads |> Map.put("Ledger", writer) |> modules.()
      reads? = is_map_key(reading_the_layer(trees), "Ledger")
      assert (reads? and writes?(trees["Ledger"], writing_functions(trees))) == found, what
    end
  end

  # The scan reads synthetic sources here, so that a tree with no offender does
  # not pass for want of a scan. Which form an alias takes decides nothing: the
  # forms are source_aliases_test.exs's.
  test "the scan reads the layer's facade and its modules, and no other of the name" do
    misread =
      for {what, body, expected} <- [
            {"the facade", "def book(basis), do: Portfolixir.Derived.peek(:kind, basis, 1)",
             [[:Portfolixir, :Derived]]},
            {"the facade under another name",
             "alias Portfolixir.Derived, as: Store\n  def reader, do: {Store, :peek}",
             [[:Portfolixir, :Derived]]},
            {"one of its modules",
             "alias Portfolixir.Derived.Invalidation\n  def book(s), do: Invalidation.after_write(s)",
             [[:Portfolixir, :Derived, :Invalidation]]},
            {"another module under the name, a comment and a string",
             "alias Portfolixir.Portfolios.Performance, as: Derived\n  # Portfolixir.Derived.peek/3\n" <>
               ~s|  def book(id), do: {Derived.walk(id), "Portfolixir.Derived"}|, []}
          ],
          read = derived_references("defmodule Portfolixir.Ledger.Synthetic do\n  #{body}\nend\n"),
          read != expected,
          do: "#{what}: #{inspect(read)}"

    assert misread == [], Enum.join(misread, "\n")
  end

  # The sources (by path, their trees resolved) that name the layer's facade, or
  # a module of a source that does, until none is added: each with the module it
  # names.
  defp reading_the_layer(trees) do
    named =
      for {path, tree} <- trees,
          into: %{},
          do: {path, tree |> Macro.prewalk(&without_pure/1) |> named()}

    spread([[:Portfolixir, :Derived]], trees, named, %{})
  end

  defp spread(readers, trees, named, found) do
    new =
      for {path, modules} <- named,
          not is_map_key(found, path),
          reader = Enum.find(modules, &(&1 in readers)),
          into: %{},
          do: {path, reader}

    if new == %{} do
      found
    else
      new
      |> Enum.flat_map(fn {path, _reader} -> own_modules(trees[path]) end)
      |> spread(trees, named, Map.merge(found, new))
    end
  end

  # `a.ex names B, which names C`: the way from a source to the layer.
  defp route(path, readers, trees) do
    next = Enum.find(Map.keys(readers), &(readers[path] in own_modules(trees[&1])))
    module = Enum.join(readers[path], ".")
    if next, do: "#{path} -> #{route(next, readers, trees)}", else: "#{path} -> #{module}"
  end

  defp named(tree),
    do: for({:__aliases__, _, path} <- LibSource.nodes(tree), uniq: true, do: path)

  defp own_modules(tree),
    do: for({:defmodule, _, [{:__aliases__, _, path} | _]} <- LibSource.nodes(tree), do: path)

  defp pure({{:., _, [{:__aliases__, _, path}, name]}, _, args})
       when is_map_key(@pure, {path, name}),
       do: {{path, name}, args}

  defp pure(_node), do: nil

  defp without_pure(node) do
    case pure(node) do
      {_pure, args} -> {:pure, [], args}
      nil -> node
    end
  end

  @writes ~w(insert insert! insert_or_update insert_or_update! insert_all update update!
             update_all delete delete! delete_all)a

  # Whether a source writes a row, itself or through one of `writers`.
  defp writes?(tree, writers), do: Enum.any?(calls(tree), &(&1 in writers))

  # The functions of the sources that write a row, `{module, name}` each: by a
  # write of their own, or through a function of any module that does.
  defp writing_functions(trees) do
    functions =
      for {_path, tree} <- trees,
          module <- own_modules(tree),
          {name, calls} <- delegated(tree) ++ defined(tree),
          do: {{module, name}, calls}

    writers_among(functions, MapSet.new([:write]))
  end

  defp defined(tree) do
    calls = Enum.group_by(LibSource.defs(tree), &elem(&1, 0), &calls(elem(&1, 2)))

    for {name, reached} <- LibSource.reaches(tree),
        do: {name, calls |> Map.take(reached) |> Map.values() |> List.flatten()}
  end

  defp delegated(tree) do
    for {:defdelegate, _, [{name, _, _}, options]} <- LibSource.nodes(tree) do
      {:__aliases__, _, module} = options[:to]
      {name, [{module, options[:as] || name}]}
    end
  end

  defp writers_among(functions, writers) do
    {new, rest} =
      Enum.split_with(functions, fn {_function, calls} -> Enum.any?(calls, &(&1 in writers)) end)

    if new == [],
      do: writers,
      else: writers_among(rest, for({function, _calls} <- new, into: writers, do: function))
  end

  # `:write` for each row a tree writes, and the functions of other modules it calls.
  defp calls(tree) do
    for node <- LibSource.nodes(tree), called = call(node), uniq: true, do: called
  end

  defp call({{:., _, [{:__aliases__, _, module}, name]}, _, _args} = node),
    do: if(LibSource.repo_call?(node, @writes), do: :write, else: {module, name})

  defp call(node), do: if(LibSource.repo_call?(node, @writes), do: :write)

  # Every module path under Portfolixir.Derived a source references, resolved
  # through its alias directives in every form they take
  # (Portfolixir.SourceAliases), deduplicated.
  defp derived_references(source) do
    source
    |> SourceAliases.references()
    |> Enum.filter(&List.starts_with?(&1, [:Portfolixir, :Derived]))
  end
end
