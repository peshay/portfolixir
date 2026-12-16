defmodule Portfolixir.Invariants.ReviewSeedRenderAsyncTest do
  use ExUnit.Case, async: true

  # User story (Sprint 41 plan M2, #1606; the sprint workflow's planning
  # rule of Sprint 40's process finding 3):
  # As the session whose gate run must not go red by chance,
  # I want every test that loads the review seed and renders a board to
  # wait for the board's reads with the time sized to that fixture,
  # so that the `render_async` flake (#1273, #1587, #1606) is closed as a
  # class and not one file at a time.
  #
  # Acceptance criteria:
  # - A test file that loads `priv/demo/finding_surfaces_seed.exs` and
  #   calls `render_async` does so through `PortfolixirWeb.ReviewSeedBoard`
  #   (its `render_board/1`), never `render_async/1` with the suite's
  #   default and never with a time of its own.
  # - The browser walks (`test/browser/`) are out of scope: they wait in
  #   the browser, not on `render_async`.
  # - The scan sees what it polices: the four files that load the seed and
  #   render a board are found, and an attack case (a call with the
  #   default, piped or not) is refused.

  @seed "finding_surfaces_seed"

  test "a test that loads the review seed waits for a board through ReviewSeedBoard" do
    files =
      for path <- Path.wildcard("test/**/*_test.exs"),
          not String.starts_with?(path, "test/browser/"),
          path != Path.relative_to_cwd(__ENV__.file),
          source = File.read!(path),
          String.contains?(source, @seed) or String.contains?(source, "load_seed!"),
          do: {path, source}

    rendering = for {path, source} <- files, renders_async?(source), do: path
    offenders = for {path, source} <- files, own_wait?(source), do: path

    assert offenders == [],
           "test files that load the review seed and call render_async themselves; " <>
             "use PortfolixirWeb.ReviewSeedBoard.render_board/1, sized to the fixture " <>
             "(#1606):\n" <> Enum.join(offenders, "\n")

    # The scan sees the four files that load the seed and render a board.
    for path <- [
          "test/portfolixir_web/live/dashboard_anatomy_kinds_test.exs",
          "test/portfolixir_web/live/dashboard_m_companions_test.exs",
          "test/portfolixir_web/live/dashboard_new_m_sizes_test.exs",
          "test/portfolixir_web/live/dashboard_s_slots_test.exs"
        ] do
      assert path in rendering, "the scan no longer sees #{path} rendering a board"
    end
  end

  test "the scan refuses a call with the default, piped or not, and a time of its own" do
    assert own_wait?("render_async(view)")
    assert own_wait?("view |> render_async()")
    assert own_wait?("render_async(view, 10_000)")
    assert own_wait?("html = render_async( page )")
    refute own_wait?("ReviewSeedBoard.render_board(view)")
    refute own_wait?("render_board(view)")
    # A comment that names the function is no call.
    refute own_wait?("# render_async(view) waits two seconds by default")
  end

  defp renders_async?(source), do: own_wait?(source) or source =~ "render_board("

  defp own_wait?(source) do
    source
    |> String.split("\n")
    |> Enum.reject(&(String.trim_leading(&1) |> String.starts_with?("#")))
    |> Enum.any?(&(&1 =~ ~r/\brender_async\(/))
  end
end
