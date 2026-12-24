defmodule Portfolixir.Invariants.AppModulesLoadedTest do
  # Under `mix test` a module loads at its first use, one at a time through
  # the one code server. About ten scans of the whole app do that for each of
  # its 600 modules, and beside other tests they ran into their minute, each
  # time another one. test/test_helper.exs loads the app once, together.
  use ExUnit.Case, async: true

  # User story:
  # As the maintainer whose suite runs on a busy machine,
  # I want the app loaded before the first test,
  # so that no scan of it waits for the code server and fails by the clock.
  #
  # Acceptance criteria:
  # - Every module of the app is loaded when a test starts, but those a test
  #   unloads on purpose (Portfolixir.LazyLoad).
  test "every module of the app is loaded before the first test" do
    unloaded =
      for module <- Application.spec(:portfolixir, :modules),
          not String.starts_with?(inspect(module), "Portfolixir.LazyLoad."),
          :code.is_loaded(module) == false,
          do: module

    assert unloaded == []
  end
end
