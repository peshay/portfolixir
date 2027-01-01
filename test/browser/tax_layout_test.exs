defmodule PortfolixirWeb.Browser.TaxLayoutTest do
  # The Tax page in a real browser: what LiveViewTest cannot see, because it
  # applies no stylesheet. The page is walked by `tax_layout.js`, which answers
  # per question what breaks it. What the page says is tax_live_test's.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.TaxFixtures, only: [allowance_order!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Tax
  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("tax_layout.js", __DIR__)

  # User story (security review 2026-10-12, K12):
  # As the operator reading my allowance orders on a phone,
  # I want an order the agent gave to say so beside its bank,
  # so that I see at once which orders are not mine.
  #
  # Acceptance criteria:
  # - The mark of an order the agent gave stands on the line of its bank,
  #   muted beside the bank's name.
  test "the mark of an order the agent gave stands beside its bank" do
    allowance_order!("Owner", "Harbour Bank", 2025, "600")

    {:ok, _order} =
      Tax.put_allowance_order(Actor.api_token_rw("mcp"), %{
        holder: "Owner",
        institution: "Harbour Savings",
        tax_year: 2025,
        amount_granted: "400"
      })

    assert BrowserWalk.run!(@script, %{base_url: BrowserWalk.serve!()}) ==
             %{"tax" => []}
  end
end
