defmodule PortfolixirWeb.Browser.TablesAndMergePreviewTest do
  # Figures in tables and fields, the accounts table and the merge preview,
  # measured in a real browser. LiveViewTest applies no CSS, so the file
  # boots the endpoint once on the review seed and walks the pages in
  # Chromium through `tables_and_merge_preview.js` with Playwright; each case
  # reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("tables_and_merge_preview.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()

    %{found: run!(@script, %{base_url: base_url, locales: locales(), ids: accounts!()})}
  end

  # User story (#833, #869; DESIGN.md → Components → data-table.cell and
  # Numeric inputs):
  # As the operator reading a column of figures, or typing one,
  # I want every figure to end on one edge in digits of one width,
  # so that I can compare them down a column and with what I type.
  #
  # Acceptance criteria:
  # - Every numeric header, cell and field is right-aligned in tabular
  #   digits: in each table with a rule of its own for its cells, in a plain
  #   one and in the booking form.
  test "every figure is right-aligned in tabular digits", %{found: found} do
    assert found["figures"] == []
  end

  # User story (#842 and its closing act, UAT-3; board 13-l5a-merged-from):
  # As the operator reading my accounts on the desk and on the phone,
  # I want the table to fit its frame, chips and long names included,
  # so that no chip lies off the screen and no line runs under the kebab.
  #
  # Acceptance criteria (1200 and 390 px):
  # - The table is as wide as its frame, which does not scroll sideways, and
  #   the "+N" bucket chip is in view.
  # - The "merged from" and "former" lines wrap inside their cell, also for
  #   a long name without a space.
  test "the accounts table fits its frame", %{found: found} do
    assert found["accounts"] == []
  end

  # User story (the merge's closing act, UAT-1, UAT-2, DC-7; board 02):
  # As the operator choosing where a merge's history goes,
  # I want the target I can take told from the one I cannot, and the sum
  # readable at any width,
  # so that I see what the merge does before I confirm it.
  #
  # Acceptance criteria (1200 and 390 px):
  # - A target's name and balance are in the text colour at weight 400, its
  #   meta line muted; a disabled target's name and balance are muted, its
  #   reason at weight 400.
  # - The balances, the sum's terms, its other answer, the two-line
  #   figures of a phone and the cost of a dropped transfer are in tabular
  #   digits; the dropped transfers fit the dialog's width (#1506).
  # - The sum's operators stand between its terms, and before the labels
  #   where it is a list.
  # - The merge of two securities shows their identifiers in the monospace
  #   face.
  test "the merge preview tells its targets and its sum apart", %{found: found} do
    assert found["merge"] == []
  end

  # What the seed does not hold: more buckets than a cell shows, a long
  # former name, and two accounts a merge asks a choice for.
  defp accounts! do
    owner = Actor.owner_ui()
    seeded = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Tagesgeld"))

    [left, right, long] =
      for name <- [
            "Reserve links",
            "Reserve rechts",
            "Gemeinschaftskontomiteinemsehrlangennamenohneleerzeichen"
          ] do
        {:ok, account} =
          Portfolios.create_cash_account(owner, %{
            portfolio_id: seeded.portfolio_id,
            name: name,
            currency_code: "EUR"
          })

        account
      end

    {:ok, _renamed} = Portfolios.update_cash_account(owner, long, %{name: "Gemeinschaftskonto"})

    for account <- [left, right] do
      {:ok, _interest} =
        Ledger.create_transaction(owner, %{
          portfolio_id: seeded.portfolio_id,
          cash_account_id: account.id,
          type: "interest",
          date: ~D[2025-03-31],
          gross_amount: "12.40",
          currency_code: "EUR"
        })
    end

    {:ok, _transfer} =
      Ledger.create_transaction(owner, %{
        portfolio_id: seeded.portfolio_id,
        cash_account_id: left.id,
        counter_cash_account_id: right.id,
        type: "cash_transfer",
        date: ~D[2025-04-02],
        gross_amount: "1234567.89",
        fees: "1234.50",
        taxes: "1234.25",
        currency_code: "EUR"
      })

    buckets =
      for n <- 1..6 do
        {:ok, bucket} = Buckets.create_bucket(owner, %{name: "Beutel mit Namen #{n}"})
        bucket.id
      end

    for account <- [left, right],
        do: :ok = Buckets.set_cash_account_buckets(owner, account, buckets)

    [security, other] =
      for name <- [
            "Apple Inc. Registered Shares o.N.",
            "Allianz SE vinkulierte Namens-Aktien o.N."
          ],
          do: Enum.find(Catalog.list_securities(), &(&1.name == name))

    [classification | _] = Classifications.list_classifications()

    %{
      left: left.id,
      right: right.id,
      security: security.id,
      isin: other.isin,
      holdings: starter_path!("holdings"),
      classification: classification.id
    }
  end
end
