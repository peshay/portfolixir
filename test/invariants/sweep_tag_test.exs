defmodule Portfolixir.Invariants.SweepTagTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource
  alias Portfolixir.RepositoryFiles

  # User story (Sprint 30 plan M2, Sprint 29 retrospective carry-forward 1):
  # As the orchestrating session that integrates parallel stories,
  # I want every test module that walks the whole application (every route,
  # every template, every schema, every `lib/**` file) to carry
  # `@moduletag :sweep`,
  # so that a story agent runs them all with `mix test --only sweep` beside
  # `mix test test/invariants`, and a sweep added later cannot drop out of
  # that run by being left untagged.
  #
  # Acceptance criteria:
  # - A test module outside `test/invariants` (run as a directory anyway)
  #   and `test/browser` (run by its own job) that calls
  #   `Path.wildcard("lib/**…")` or `Path.wildcard("lib/portfolixir_web/**…")`,
  #   or holds such a file glob (`"lib/**/…"`) in any form that reaches it —
  #   piped, captured, in a module attribute or a list (Sprint 30 closing
  #   act, correctness lens, finding 1) —, reads the router's routes (`Router.__routes__/0`,
  #   `Phoenix.Router.routes/1`) or lists every compiled module
  #   (`:application.get_key(:portfolixir, :modules)`,
  #   `Application.spec(:portfolixir, :modules)`) carries
  #   `@moduletag :sweep`.
  # - No module tagged `:browser` carries the tag: an `--include` beats the
  #   helper's `exclude: [:browser]`, so `mix test --only sweep` would start
  #   Chromium.
  # - An untagged copy of a sweep, a tag only in a comment and a test-level
  #   `@tag :sweep` are refused; the scan sees the sweeps it polices.

  @skipped_dirs ["test/invariants/", "test/browser/"]

  # The test files git tracks, read in one go.
  setup_all do
    texts =
      for {"test/" <> _ = path, text} <- RepositoryFiles.texts(),
          String.ends_with?(path, "_test.exs"),
          do: {path, text}

    %{texts: Map.new(texts)}
  end

  test "every test module that walks the whole application carries @moduletag :sweep", %{
    texts: texts
  } do
    files = Enum.reject(texts, fn {path, _text} -> String.starts_with?(path, @skipped_dirs) end)
    assert length(files) > 500

    walkers = for {path, source} <- files, walks_application?(source), do: path
    untagged = for path <- walkers, not sweep_tagged?(texts[path]), do: path

    assert untagged == [],
           "test modules that walk every route, template, schema or lib/** file " <>
             "without @moduletag :sweep, so `mix test --only sweep` misses them:\n" <>
             Enum.join(untagged, "\n")

    # The scan sees what it polices: the routes, the lib/** walks and the
    # module listings each have more than one sweep today.
    assert length(walkers) >= 15, "the scan saw only #{length(walkers)} sweeps"
    assert "test/portfolixir/localization_test.exs" in walkers

    # Sprint 30 closing act, correctness lens, finding 1: F2's check walks
    # every lib/** file through a module attribute and `&Path.wildcard/1`;
    # the scan must see it.
    assert "test/portfolixir_web/css_unused_bare_class_test.exs" in walkers
  end

  # It walks a list of schemas of its own.
  test "the field label sweep carries the tag", %{texts: texts} do
    assert sweep_tagged?(texts["test/portfolixir_web/field_label_test.exs"])
  end

  test "no browser walk carries the sweep tag", %{texts: texts} do
    tagged =
      for {"test/browser/" <> _ = path, text} <- texts, sweep_tagged?(text), do: path

    assert tagged == [], "browser walks tagged :sweep:\n" <> Enum.join(tagged, "\n")
  end

  describe "the checker (attack cases)" do
    test "each way to walk the whole application is a sweep, a narrower walk is none" do
      for {body, sweep?} <- [
            {~s|Path.wildcard("lib/**/*.ex")|, true},
            {~s|Path.wildcard("lib/portfolixir_web/**/*.ex")|, true},
            {~s{"lib/**/*.ex" |> Path.wildcard()}, true},
            {~s{Enum.flat_map(["lib/**/*.ex"], &Path.wildcard/1)}, true},
            {"PortfolixirWeb.Router.__routes__()", true},
            {"PortfolixirWeb.Router |> Phoenix.Router.routes()", true},
            {"Phoenix.Router.routes(PortfolixirWeb.Router)", true},
            {":application.get_key(:portfolixir, :modules)", true},
            {"Application.spec(:portfolixir, :modules)", true},
            {~s|Path.wildcard("lib/portfolixir/news/**/*.ex")|, false},
            {~s|Path.wildcard("docs/**/*.md")|, false},
            {~s|:application.get_key(:portfolixir, :vsn)|, false},
            {~s|:ok # Path.wildcard("lib/**/*.ex")|, false},
            {~s|for filter <- ["lib/**", "priv/**"], do: filter|, false}
          ],
          tag <- ["", "@moduletag :sweep"] do
        assert walks_application?(synthetic(body, tag)) == sweep?, "#{tag} #{body}"
      end
    end

    test "the module's own tag counts, one in a comment, on a test or another does not" do
      for tag <- ["# @moduletag :sweep", "@tag :sweep", "@moduletag :slow", "@describetag :sweep"] do
        refute sweep_tagged?(synthetic(~s|Path.wildcard("lib/**/*.ex")|, tag)), tag
      end

      for tag <- ["@moduletag :sweep", "@moduletag [:sweep]"] do
        assert sweep_tagged?(synthetic(~s|Path.wildcard("lib/**/*.ex")|, tag)), tag
      end
    end
  end

  defp synthetic(body, tag) do
    """
    defmodule SyntheticSweepTest do
      use ExUnit.Case, async: true
      #{tag}

      test "walks" do
        #{body}
      end
    end
    """
  end

  # Each form `walk?/1` knows is written with one of these words, so a text
  # without them need not be parsed: the tree holds a thousand test files.
  @walk_words ["lib/**", "lib/portfolixir_web/**", "routes", ":modules"]

  # True when the source calls one of the walks over the whole application.
  defp walks_application?(source) do
    String.contains?(source, @walk_words) and
      source |> Code.string_to_quoted!() |> LibSource.found?(&walk?/1)
  end

  defp walk?({{:., _, [{:__aliases__, _, [:Path]}, :wildcard]}, _, [pattern | _]})
       when is_binary(pattern),
       do: String.starts_with?(pattern, ["lib/**", "lib/portfolixir_web/**"])

  # Any string in the module that globs files under all of lib/** is a walk,
  # whatever reaches Path.wildcard with it: a pipe, a capture, a module
  # attribute or a list (Sprint 30 closing act, correctness lens, finding 1).
  # A comment is not in the AST; a bare "lib/**", a workflow's path filter,
  # names no file.
  defp walk?(literal) when is_binary(literal),
    do: String.starts_with?(literal, ["lib/**/", "lib/portfolixir_web/**/"])

  defp walk?({{:., _, [{:__aliases__, _, aliases}, :__routes__]}, _, []}),
    do: List.last(aliases) == :Router

  defp walk?({{:., _, [{:__aliases__, _, [:Phoenix, :Router]}, :routes]}, _, _}), do: true
  defp walk?({{:., _, [:application, :get_key]}, _, [:portfolixir, :modules]}), do: true

  defp walk?({{:., _, [{:__aliases__, _, [:Application]}, :spec]}, _, [:portfolixir, :modules]}),
    do: true

  defp walk?(_node), do: false

  # True when the module body sets `@moduletag :sweep` (alone or in a list).
  defp sweep_tagged?(source) do
    source =~ ":sweep" and
      source
      |> Code.string_to_quoted!()
      |> LibSource.found?(fn
        {:@, _, [{:moduletag, _, [tags]}]} -> :sweep in List.wrap(tags)
        _node -> false
      end)
  end
end
