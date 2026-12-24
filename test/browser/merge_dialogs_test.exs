defmodule PortfolixirWeb.Browser.MergeDialogsTest do
  # Where a link to a merge lands on the page, in a real browser, driven by
  # `merge_dialogs.js`: LiveViewTest renders the server's markup, but applies
  # no CSS and runs no client script.
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, cash!: 2]

  import PortfolixirWeb.BrowserWalk, only: [serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Lifecycle
  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("merge_dialogs.js", __DIR__)

  defp walk!(args), do: BrowserWalk.run!(@script, Map.put(args, :base_url, serve!()))

  # User story (closing act of Sprint 17 PR gamma, D8):
  # As the operator who follows a link to one merge,
  # I want the entry it opens on screen, below the top bar, with the keyboard
  # on it,
  # so that the link does not leave me at the top of the page looking for it.
  #
  # Acceptance criteria:
  # - At 1280 px (the table) and at 390 px (the lines), the page scrolls to
  #   the linked entry: its top stands below the sticky top bar, not under it.
  # - The focus is on the summary of its result that shows at that width.
  test "a link to a merge brings its entry below the top bar and focuses it" do
    %{portfolio: portfolio, cash: target} = base_world(cash_name: "Checking")

    records =
      for n <- 1..8 do
        source = cash!(portfolio, "Savings #{n}")
        {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)

        {:ok, record, :applied} =
          Lifecycle.merge_cash_account(Actor.owner_ui(), source.id, target.id, %{
            plan_digest: preview.plan_digest
          })

        record
      end

    assert walk!(%{case: "record", merge_id: Enum.at(records, 4).id}) == %{"ok" => true}
  end
end
