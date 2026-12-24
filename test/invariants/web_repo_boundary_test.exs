defmodule Portfolixir.Invariants.WebRepoBoundaryTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  # User story:
  # As a maintainer keeping the web layer a thin shell over the contexts,
  # I want a meta-test that fails when any module under lib/portfolixir_web/
  # calls the Repo directly,
  # so that the context boundary cannot be regressed by a LiveView,
  # controller, or plug reaching the database instead of going through a
  # domain context (Catalog, Portfolios, Ledger).
  #
  # Acceptance criteria:
  # - No source file under lib/portfolixir_web/ contains a direct `Repo.` call,
  #   and none names `Portfolixir.Repo` at all: not as a call's target, not
  #   under another name, not as a value handed to a function that queries
  #   with it (N-82).
  # - The scan is AST-based so the literal text "Repo." inside a comment,
  #   doc string, or string literal never counts as an offender, and it
  #   resolves the file's alias directives in every form they take
  #   (Portfolixir.SourceAliases).
  #
  # Design note (meta-test vs. the `boundary` library): the `boundary` hex
  # package was considered and rejected. It would add a compile-time
  # dependency and per-module `use Boundary` annotations across every context
  # and web module to express the same single rule. This focused AST scan
  # encodes exactly the invariant we care about — the web layer never touches
  # the Repo — with no new dependency and no production-code churn.

  @web_sources Path.wildcard("lib/portfolixir_web/**/*.ex")

  @repo [:Portfolixir, :Repo]

  test "no module under lib/portfolixir_web/ calls the Repo directly" do
    offenders =
      for path <- @web_sources,
          source = LibSource.read!(path),
          reference <- repo_references(source) do
        "#{path}: #{reference}"
      end

    assert offenders == [],
           "Web modules must go through a context, not the Repo directly:\n" <>
             Enum.join(offenders, "\n")
  end

  # The scan reads synthetic sources here, so that a tree with no offender does
  # not pass for want of a scan. The forms an alias takes are
  # source_aliases_test.exs's.
  test "the scan finds a call on a Repo and the Repo as a value, and no other of the name" do
    misread =
      for {what, body, expected} <- [
            {"a call under its own name",
             ["alias Portfolixir.Repo", "def rows(q), do: Repo.all(q)"],
             ["direct Repo.all call", "names Portfolixir.Repo"]},
            {"a call under another name",
             ["alias Portfolixir.Repo, as: Store", "def rows(q), do: Store.all(q)"],
             ["names Portfolixir.Repo"]},
            {"a value handed on",
             [~s|def raw, do: Ecto.Adapters.SQL.query!(Portfolixir.Repo, "select 1", [])|],
             ["names Portfolixir.Repo"]},
            {"another module that ends in Repo", ["def rows(q), do: Reporting.Repo.all(q)"],
             ["direct Repo.all call"]},
            {"a context, another module named Repo, a comment and a string",
             [
               "alias Portfolixir.{Catalog, Portfolios}",
               "alias Portfolixir.Portfolios.Report, as: Repo",
               "# Portfolixir.Repo.all/1 in a comment, and Repo. in a string below.",
               ~s|def rows(id), do: {Catalog.get(id), Portfolios, "Repo.all", Repo}|
             ], []}
          ],
          source = "defmodule PortfolixirWeb.Synthetic do\n  #{Enum.join(body, "\n  ")}\nend\n",
          read = repo_references(source),
          read != expected,
          do: "#{what}: #{inspect(read)}"

    assert misread == [], Enum.join(misread, "\n")
  end

  # What in a source reaches the Repo: every remote call whose target is
  # written with a last segment `Repo` (`Repo.x`, `Portfolixir.Repo.x`,
  # `Any.Repo.x`), and every mention of `Portfolixir.Repo` once the file's
  # aliases are resolved, as a call's target or as a value. Reading the AST
  # (not raw text) means "Repo." appearing only in a comment or string never
  # registers.
  defp repo_references(source) do
    calls =
      source
      |> LibSource.parse!()
      |> collect(fn
        {{:., _dot_meta, [target, fun]}, _meta, _args} when is_atom(fun) ->
          if repo_target?(target), do: ["direct Repo.#{fun} call"], else: []

        _other ->
          []
      end)

    named =
      for path <- SourceAliases.references(source), List.starts_with?(path, @repo) do
        "names #{Enum.join(path, ".")}"
      end

    calls ++ named
  end

  # The call target is written as a Repo when its last alias segment is
  # `Repo`, covering `Repo.x`, `Portfolixir.Repo.x` and any other module of
  # that name.
  defp repo_target?({:__aliases__, _meta, segments}), do: List.last(segments) == :Repo
  defp repo_target?(_target), do: false

  # Walk an AST, applying `matcher` to every node and concatenating its lists.
  defp collect(ast, matcher) do
    {_ast, acc} =
      Macro.prewalk(ast, [], fn node, acc ->
        {node, matcher.(node) ++ acc}
      end)

    acc
  end
end
