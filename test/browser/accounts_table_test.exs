defmodule PortfolixirWeb.Browser.AccountsTableTest do
  # The accounts table in a real browser: when it is a table and when cards,
  # where the bucket picker opens and how a chip is drawn. LiveViewTest
  # applies no CSS, so the file seeds one small world, boots the endpoint
  # once and opens the page in Chromium through `accounts_table.js`, at a
  # desktop's width and at a phone's; each case reads its own findings. What
  # the page says and does is the live test's (portfolio_accounts_live_test).
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      cash!: 2,
      cash!: 3,
      deposit!: 3,
      deposit!: 4,
      put_rate!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("accounts_table.js", __DIR__)
  @wealth "#b45309"
  @long_term "#0f766e"

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 120_000)
    world!()
    args = %{base_url: serve!(), locales: locales(), wealth: @wealth, long_term: @long_term}
    %{found: run!(@script, args)}
  end

  # User story (#1145, #1162; board 05, picks N15 = A and N16 = A; the closing
  # act of Sprint 16, UAT-4; board 01 ④):
  # As the operator on a phone, on a tablet or on a laptop with the sidebar
  # open,
  # I want the accounts as a table where it fits and as cards where it does
  # not,
  # so that no width cuts off a row's menu or its buckets, and every value
  # stands under its name.
  #
  # Acceptance criteria (in Inter and in the fallback font):
  # - The table's own width decides, not the window's: 840 px is a table, 839
  #   px are cards, at one window. Each is drawn the same, with its bucket
  #   picker open, in every window that has room for it, the cards down to 320
  #   px. Only the date under an amount asks for the window's width: it stands
  #   on one line from 1200 px on.
  # - A card hides the head and its tips. Each account's menu stands at the
  #   end of the name's own line, the name wraps beside it and runs under
  #   nothing, and the rest stands below. No control lies outside the table;
  #   just above 840 px the wider fallback font may take it into the page's
  #   gutter, never past the page.
  # - The card names its values: "Buckets" and the liquidity role, each with
  #   its tip beside it, 11 px, 600 and muted. The table does not, its head
  #   says so.
  # - In the table an amount and "Set balance" stand on one line each, and a
  #   long name breaks inside its column, which is 13.5 rem at least.
  # - The table is calm: no row has a ground of its own, one line stands
  #   between two bands and none inside one. A cash account stands indented
  #   under its depot, joined to it by a drawn corner.
  test "the accounts are a table where it fits and cards elsewhere", %{found: found} do
    assert found["layout"] == []
  end

  # User story (#1145; the review of the γ5 range):
  # As the operator on a laptop with the sidebar open,
  # I want the bucket picker to open within the page and over the table,
  # so that no choice is cut off and no row moves away under my mouse.
  #
  # Acceptance criteria:
  # - At 1116 px, just above the cards, and at 1200 px it opens under its +,
  #   at least 260 px wide, ends inside the page and lies over what is below
  #   it, past the table's own end. No row moves.
  # - In a card it stands in its row, as wide as the buckets' cell.
  test "the bucket picker opens inside the page", %{found: found} do
    assert found["picker"] == []
  end

  # User story (ADR-0024, #559; #1161, board 05 ③; the review of Sprint 19):
  # As the operator reading and changing an account's buckets,
  # I want a chip to show its kind and its colour, and its × to be part of
  # it,
  # so that the one scope reads apart from the tags, and a chip with a × is
  # no box in a pill.
  #
  # Acceptance criteria:
  # - A scope's chip is filled in its bucket's colour with white words; a
  #   tag's is outlined in its bucket's colour, or in the accent when it has
  #   none, with the page's ink on a light ground.
  # - A name of more than 14 characters is cut with an ellipsis, a shorter one
  #   is not.
  # - The × is 22 × 22 px, 44 × 44 px under a finger, fills the pill's end,
  #   square on its left and round on its right, and casts no shadow. A chip
  #   with a × is as high as one without.
  test "a chip shows its kind, and its × is part of it", %{found: found} do
    assert found["chips"] == []
  end

  # User story (#1620; the closing act's design critic):
  # As the operator on a phone whose figures leave a currency out,
  # I want each currency's rates and its first booking before them in view,
  # so that I see which of the two fetches helps without dragging the table.
  #
  # Acceptance criteria (in Inter and in the fallback font, at 390 px):
  # - A currency booked before its rates begin and one without any rate: no
  #   cell of the table is cut by its frame or by the cell beside it.
  # - The table stands under its heading, without room for a fetch that says
  #   nothing yet.
  # - That the two buttons answer a thumb is the touch walk's
  #   (touch_and_focus_test).
  test "the exchange rates fit a phone", %{found: found} do
    assert found["rates"] == []
  end

  # A pair with one set of buckets, a scope and a tag; a pair with a set each,
  # one of them a tag with a long name; a cash account of its own with a name
  # of one long word and no bucket. The first account's balance has seven
  # digits, the widest the table's bound was measured with. Two accounts in a
  # currency of their own, one with rates that begin after its booking, one
  # with none.
  defp world! do
    muster = base_world(cash_name: "Test-Cash", depot_name: "Depot Muster")

    plan =
      add_depot(muster.portfolio,
        cash_name: "Wertpapierverrechnungskonto",
        depot_name: "Depot Sparplan"
      )

    cash!(muster.portfolio, "Haushaltsgemeinschaftsruecklagenkonto")
    deposit!(muster, "4230150.15", ~D[2026-01-02])

    for {name, currency} <- [{"Dollarkonto", "USD"}, {"Frankenkonto", "CHF"}] do
      foreign = %{muster | cash: cash!(muster.portfolio, name, currency)}
      deposit!(foreign, "60", ~D[2026-01-02], currency: currency)
    end

    put_rate!("USD", ~D[2026-02-02], "1.0832")

    wealth = bucket!(%{name: "Wealth", dimension: "scope", color: @wealth})
    long_term = bucket!(%{name: "Langfristig", color: @long_term})
    savings = bucket!(%{name: "Sparplan"})
    transfer = bucket!(%{name: "PP Import 2026-07-12 Broker Depot Transfer"})

    file!(muster, [wealth, long_term], [wealth, long_term])
    file!(plan, [savings], [transfer])
  end

  defp bucket!(attrs) do
    {:ok, bucket} = Buckets.create_bucket(Actor.owner_ui(), attrs)
    bucket.id
  end

  defp file!(%{depot: depot, cash: cash}, of_depot, of_cash) do
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, of_depot)
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, of_cash)
  end
end
