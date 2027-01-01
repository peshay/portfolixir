defmodule PortfolixirWeb.Browser.TransactionsPageTest do
  # The transactions page in a real browser: what LiveViewTest cannot see,
  # because it runs no client script and applies no stylesheet. One history
  # is seeded and walked once by `transactions_page.js`, which answers per
  # question what breaks it. What the page says is the live tests'
  # (transaction_management_live_test and its neighbours).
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

  import Portfolixir.StoredRows, only: [store_deposits!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      buy!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      deposit!: 3,
      split!: 3
    ]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("transactions_page.js", __DIR__)

  # User story (#1084 and #913; #869; Sprint 22 R10; #912, WCAG 2.4.3 and
  # 2.4.11):
  # As the operator working on the history with the keyboard, on the desktop
  # and on the phone,
  # I want its tables to fit their boxes, the costs I opened to stay open
  # while I type, and a dialog to give the focus back to the row I came from,
  # so that no figure is cut off or torn from its currency, and I never look
  # for the field or the row I was at, in a history of any length.
  #
  # Acceptance criteria:
  # - history: at 1200 px, over every account and narrowed to one, the table
  #   fits its wrapper; only names wrap; a date, a kind and a figure stand on
  #   one line, and the figures, a split's ratio and the balance among them,
  #   end at their column's right edge. In Inter and in the fallback font.
  #   In a narrower box, where the table scrolls, that holds as well, a name
  #   keeps twelve characters, and the balance stays in view.
  # - costs: opened by hand or by a refused fee, the costs of the drawer's
  #   form stay open through the patch each figure typed brings, and folded
  #   by hand they stay folded.
  # - lots: the table of the lots a sale closes fits the drawer, its headings
  #   wrapping for it; each figure stands on one line with its currency.
  # - focus: at 1200 and at 390 px a dialog opened from a row's menu gives
  #   the focus back to the kebab shown at that width, without moving the
  #   page, and below the top bar when the row was scrolled away; to the
  #   history's heading when the row is gone, with the result in view; and to
  #   nothing when the operator has gone on elsewhere on the page.
  # - next (#1517): at 1200 and at 390 px the button under the list, pressed
  #   with the keyboard, loads the next bookings and hands the focus to the
  #   first of them, in view and without moving the page; the last load takes
  #   the button with it.
  # - typing: at 1200 and at 390 px a quantity typed key by key into the
  #   drawer arrives whole; the focus stays in the field and the field where
  #   it stands.
  # - filters: at 1200 and at 390 px a word typed into the search of „Weitere
  #   Filter“ narrows the history letter by letter; the fold stays open and
  #   the search keeps the focus.
  test "the history, the booking drawer and the focus after a dialog hold in a browser" do
    world = base_world(cash_name: "Verrechnungskonto Nord", depot_name: "Depot Langfristig")
    savings = add_depot(world.portfolio, cash_name: "Tagesgeld", depot_name: "Depot 2").cash
    timber = create_security!(name: "Nordic Timber and Forestry Holdings International AB")
    kestrel = create_security!(name: "Kestrel NV")

    deposit!(world, "250000", ~D[2026-01-02])
    # The two lots of the sale.
    buy!(world, timber, quantity: "12", price: "1024.50", date: ~D[2026-01-05])
    buy!(world, timber, quantity: "4", price: "987.25", date: ~D[2026-02-05])
    cash_transfer!(world, world.cash, savings, "1200", ~D[2026-03-02])
    buy!(world, kestrel, quantity: "10", price: "24", date: ~D[2026-03-03])
    split!(kestrel, ~D[2026-03-10], {10, 1})
    store_deposits!(world, 180, ~D[2025-12-31])
    [kept | rest] = for day <- 1..28, do: deposit!(world, "#{100 + day}", Date.new!(2026, 4, day))

    assert BrowserWalk.run!(@script, %{
             base_url: BrowserWalk.serve!(),
             cash_account_id: world.cash.id,
             kept_id: kept.id,
             deleted_ids: rest |> Enum.take(2) |> Enum.map(& &1.id),
             sale: %{
               date: "2026-06-01",
               depot_id: world.depot.id,
               security_id: timber.id,
               price: "1150",
               one_lot: "6",
               two_lots: "15"
             }
           }) == %{
             "history" => [],
             "costs" => [],
             "lots" => [],
             "focus" => [],
             "next" => [],
             "typing" => [],
             "filters" => []
           }
  end
end
