defmodule Portfolixir.Invariants.StatusToastTest do
  use ExUnit.Case, async: true

  @toast ~r/status[-_]toast|AutoDismissToast/
  @sources ["lib/**/*.{ex,heex}", "priv/static/*.{js,css}"]

  # User story (#566):
  # As a local portfolio maintainer,
  # I want an action's answer on the page until I act again, never in a note
  # that floats and leaves on a timer,
  # so that I can read a result however long I take.
  #
  # Acceptance criteria:
  # - No page, script or stylesheet carries the retired toast: not its
  #   component, its hook or its rules.
  # - The walk reads the three files that carried it, and would name each of
  #   its parts.
  # - That an answer outlasts a minute on the page, whatever a script is
  #   called, is measured in test/browser/security_page_test.exs.
  test "no source of the app carries the retired toast" do
    files = Enum.flat_map(@sources, &Path.wildcard/1)

    for file <- ~w(lib/portfolixir_web/components/app_shell.ex lib/portfolixir_web/layout_view.ex
                   priv/static/app.css),
        do: assert(file in files, file)

    for part <- ["<AppShell.status_toast", "phx-hook=\"AutoDismissToast\"", ".status-toast {"],
        do: assert(part =~ @toast, part)

    assert Enum.filter(files, &(File.read!(&1) =~ @toast)) == []
  end
end
