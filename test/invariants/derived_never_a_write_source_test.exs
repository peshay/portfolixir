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
  # - The scan is AST-based and resolves aliases, so "Derived" in a comment or
  #   string never counts, and an aliased `Invalidation.after_write` does,
  #   in whichever form the alias is written (N-82, the last block below).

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

  test "no module outside the allowlist references the derived layer" do
    offenders =
      for path <- @sources,
          not derived_layer?(path),
          reference <- derived_references(LibSource.read!(path)),
          reference not in Map.get(@allowed, path, []) do
        "#{path}: references #{Enum.join(reference, ".")}"
      end

    assert offenders == [],
           "Only the ledger is authoritative: write paths and surfaces must not " <>
             "read the derived layer (ADR-0039 I7). Offenders:\n" <>
             Enum.join(Enum.uniq(offenders), "\n")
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

  test "the lifecycle merge modules are scanned and read nothing derived" do
    for path <- @merge_sources do
      assert path in @sources, "#{path} left the ADR-0039 I7 scan"
      refute Map.has_key?(@allowed, path), "#{path} may not be allowlisted"

      assert derived_references(LibSource.read!(path)) == [],
             "#{path} references the derived layer"
    end
  end

  test "the write seams reference the announcer only, never the reading API" do
    for {path, allowed} <- @allowed,
        allowed == [[:Portfolixir, :Derived, :Invalidation]] do
      references = derived_references(LibSource.read!(path))

      assert Enum.all?(references, &(&1 == [:Portfolixir, :Derived, :Invalidation])),
             "#{path} may only announce writes via Derived.Invalidation, " <>
               "found: #{inspect(references)}"
    end
  end

  # User story (security review 2026-11, N-82):
  # As the maintainer who trusts this gate instead of reading every diff,
  # I want the scan to find a reference to the derived layer however the
  # module's alias is written,
  # so that the way a file spells an alias cannot decide whether ADR-0039 I7
  # holds for it.
  #
  # Acceptance criteria:
  # - The scan resolves every form of alias directive: one module, one module
  #   under another name (`as:`), several modules in braces, a `require` with
  #   `as:`, and an alias built on an earlier alias.
  # - It reads synthetic sources here, so a tree with no offender does not
  #   pass for want of a scan.
  describe "the scan reads a reference in every form an alias takes" do
    @facade [:Portfolixir, :Derived]
    @announcer [:Portfolixir, :Derived, :Invalidation]

    # {the form, a module body that reads or announces through it, the
    # references the scan must report}
    @forms [
      {"the module by its full name",
       ["def book(basis), do: Portfolixir.Derived.peek(:kind, basis, 1)"], [@facade]},
      {"the module with its Elixir prefix",
       ["def book(basis), do: Elixir.Portfolixir.Derived.peek(:kind, basis, 1)"], [@facade]},
      {"the module as a quoted atom",
       [~s|def book(basis), do: :"Elixir.Portfolixir.Derived".peek(:kind, basis, 1)|], [@facade]},
      {"one alias",
       ["alias Portfolixir.Derived", "def book(basis), do: Derived.peek(:kind, basis, 1)"],
       [@facade]},
      {"an alias under another name",
       [
         "alias Portfolixir.Derived, as: Memoised",
         "def book(basis), do: Memoised.peek(:kind, basis, 1)"
       ], [@facade]},
      {"several aliases in braces",
       [
         "alias Portfolixir.{Derived, Journal}",
         "def book(basis), do: {Journal, Derived.peek(:kind, basis, 1)}"
       ], [@facade]},
      {"braces with options",
       [
         "alias Portfolixir.{Journal, Derived}, warn: false",
         "def book(basis), do: Derived.peek(:kind, basis, 1)"
       ], [@facade]},
      {"a require under another name",
       [
         "require Portfolixir.Derived, as: Memoised",
         "def book(basis), do: Memoised.peek(:kind, basis, 1)"
       ], [@facade]},
      {"an alias built on an alias",
       [
         "alias Portfolixir, as: App",
         "alias App.Derived",
         "def book(basis), do: Derived.peek(:kind, basis, 1)"
       ], [@facade]},
      {"an alias inside a function",
       [
         "def book(basis) do",
         "  alias Portfolixir.Derived, as: Memoised",
         "  Memoised.peek(:kind, basis, 1)",
         "end"
       ], [@facade]},
      {"the module handed on as a value",
       ["alias Portfolixir.{Derived}", "def reader, do: {Derived, :peek}"], [@facade]},
      {"submodules in braces",
       [
         "alias Portfolixir.Derived.{Invalidation, Memo}",
         "def book(scope), do: {Memo, Invalidation.after_write(scope)}"
       ], [@announcer, [:Portfolixir, :Derived, :Memo]]},
      {"a submodule through the facade's alias",
       [
         "alias Portfolixir.Derived, as: Memoised",
         "alias Memoised.Invalidation",
         "def book(scope), do: Invalidation.after_write(scope)"
       ], [@facade, @announcer]}
    ]

    for {form, body, expected} <- @forms do
      test form do
        assert unquote(body) |> synthetic() |> derived_references() |> Enum.sort() ==
                 Enum.sort(unquote(expected))
      end
    end

    test "a module that names nothing derived has no reference" do
      source =
        synthetic([
          "alias Portfolixir.{Journal, Ledger}",
          "alias Portfolixir.Portfolios.Performance, as: Derived",
          "# Portfolixir.Derived.peek/3 in a comment, and in a string below.",
          ~s|def book(id), do: {Journal, Ledger, Derived.walk(id), "Portfolixir.Derived"}|
        ])

      assert derived_references(source) == []
    end
  end

  defp synthetic(body) do
    "defmodule Portfolixir.Ledger.Synthetic do\n  " <> Enum.join(body, "\n  ") <> "\nend\n"
  end

  # Every module path under Portfolixir.Derived a source references, resolved
  # through its alias directives in every form they take
  # (Portfolixir.SourceAliases), deduplicated.
  defp derived_references(source) do
    source
    |> SourceAliases.references()
    |> Enum.filter(&List.starts_with?(&1, [:Portfolixir, :Derived]))
  end
end
