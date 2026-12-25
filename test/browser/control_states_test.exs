defmodule PortfolixirWeb.Browser.ControlStatesTest do
  # The states of the shared controls, measured in a real browser: the focus
  # ring and the touch size, the look of a disabled button and of a link, a
  # form row's heights and gaps, and where the focus goes when an answer is
  # dismissed. LiveViewTest applies no CSS and runs no client script, so the
  # file boots the endpoint once on the review seed and walks the pages in
  # Chromium through `control_states.js` with Playwright; each case reads its
  # own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, keep_derived!: 0, locales: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("control_states.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    keep_derived!()

    %{found: run!(@script, %{base_url: base_url, locales: locales(), ids: accounts!()})}
  end

  # User story (#834, #837, #842, S35 L4; DESIGN.md → Do's and Don'ts;
  # EXPERIENCE.md → the coarse-pointer table):
  # As the operator working a page by keyboard or with a thumb,
  # I want every shared control to show where the focus is and to be large
  # enough to hit,
  # so that I can see where I am and need not zoom to act.
  #
  # Acceptance criteria:
  # - By keyboard, the row's kebab, its menu's items, the "+N" bucket chip,
  #   a merge's target and option and the summary's left-out link draw the
  #   2 px accent ring, 2 px outside; a detail tab draws it inside, because
  #   the scrolling row clips what stands outside a tab.
  # - On a touch screen the kebab is at least 44 x 44 px, and the menu's
  #   items, the chip and the merge's cards are at least 44 px tall.
  test "a control shows the focus and fits a thumb", %{found: found} do
    assert found["controls"] == []
  end

  # User story (Sprint 35's closing act, D4 and A1):
  # As the operator whose action is running, or who reads a summary,
  # I want a disabled button to look disabled and a link to look like one,
  # so that I do not press what does nothing and see what I can follow.
  #
  # Acceptance criteria:
  # - A button of no class, once disabled, draws muted text on the ground
  #   and border it had, no shadow and the not-allowed cursor, and keeps
  #   that look under the pointer.
  # - The summary's „N transfers … not summed“ is underlined in the accent.
  test "a disabled button and a link look like what they are", %{found: found} do
    assert found["looks"] == []
  end

  # User story (#412, #635, #869; UX-DR14, UX-DR19; board 11 part 4):
  # As the operator entering data,
  # I want the fields and buttons of a row to share one height and one
  # spacing, whatever a neighbour says,
  # so that a form lines up and a refusal does not deform it.
  #
  # Acceptance criteria:
  # - An input, a select and a button are 34 px tall; those of one row end
  #   on one edge.
  # - A label stands 4 px over its field, the fields of a grid 16 px apart
  #   and those of an inline row 8 px.
  # - An error under one field leaves the height of the field beside it.
  # - A checkbox stands beside its words on one line, 14 px on a side and in
  #   the app's colour (#635), whatever its form says of labels: a new
  #   account's buckets, a security's quotes, the history's columns, a view's
  #   buckets.
  # - The error page's one line keeps the page's 16 px gutter.
  test "a form row lines up and an error page keeps its gutter", %{found: found} do
    assert found["forms"] == []
  end

  # User story (#1166; board 08, N13 = A; WCAG 2.4.3):
  # As the operator dismissing an action's answer with the keyboard,
  # I want the focus back on the control that produced it, else on the
  # section's heading,
  # so that the next Tab continues where I was, not at the top of the page.
  #
  # Acceptance criteria:
  # - One answer: the control that asked for it takes the focus.
  # - A second answer in the same words, which changes nothing on the page:
  #   the second control takes it, not the first; a click on the answer's
  #   words moves it to neither.
  # - Two answers from row menus: the second row's kebab takes it, since the
  #   menu's item left with its menu. So it does after two rows edited in the
  #   drawer, whose own button left with it.
  # - A refusal that names a field: the field takes it, not the button that
  #   sent it; the control last used does where the field is hidden since.
  # - An answer in other words than the one before it: what had the focus when
  #   it arrived takes it.
  # - The answer of a deleted row: the section's heading takes it.
  test "a dismissed answer gives the focus back", %{found: found} do
    assert found["dismissed"] == []
  end

  # What the seed does not hold: more buckets than a cell shows, two accounts
  # a merge asks a choice for, each with a booking, two accounts nothing refers
  # to, and a transfer across two currencies.
  defp accounts! do
    owner = Actor.owner_ui()
    seeded = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Tagesgeld"))
    francs = Enum.find(Portfolios.list_cash_accounts(), &(&1.currency_code == "CHF"))

    [left, right, free, spare] =
      for name <- ["Reserve links", "Reserve rechts", "Leeres Konto", "Zweites leeres Konto"] do
        {:ok, account} =
          Portfolios.create_cash_account(owner, %{
            portfolio_id: seeded.portfolio_id,
            name: name,
            currency_code: "EUR"
          })

        account
      end

    booked =
      for account <- [left, right] do
        {:ok, interest} =
          Ledger.create_transaction(owner, %{
            portfolio_id: seeded.portfolio_id,
            cash_account_id: account.id,
            type: "interest",
            date: ~D[2025-03-31],
            gross_amount: "12.40",
            currency_code: "EUR"
          })

        interest.id
      end

    buckets =
      for n <- 1..6 do
        {:ok, bucket} = Buckets.create_bucket(owner, %{name: "Beutel #{n}"})
        bucket.id
      end

    for account <- [left, right],
        do: :ok = Buckets.set_cash_account_buckets(owner, account, buckets)

    transfer!(left, francs)

    [first, second | _] =
      for %{isin: "" <> _} = security <- Catalog.list_securities(), do: security

    %{
      left: left.id,
      right: right.id,
      free: free.id,
      spare: spare.id,
      booked: booked,
      plan: plan!(),
      security: security!().id,
      with_isin: [first.id, second.id]
    }
  end

  # A position the seed's plan gives a target of its own, so its row is open.
  defp plan! do
    strategies =
      Enum.find(Classifications.list_classifications(), &(&1.name == "Strategies"))

    platforms =
      Enum.find(Classifications.list_categories(strategies.id), &(&1.name == "Platforms"))

    apple = Enum.find(Catalog.list_securities(), &(&1.name =~ "Apple"))
    %{classification: strategies.id, category: platforms.id, security: apple.id}
  end

  # Such a transfer is refused since #1490, so it is stored as one was before.
  defp transfer!(from, to) do
    store_past_changeset!(%Transaction{
      portfolio_id: from.portfolio_id,
      type: "cash_transfer",
      date: ~D[2026-03-04],
      cash_account_id: from.id,
      counter_cash_account_id: to.id,
      gross_amount: Decimal.new("475.00"),
      currency_code: "CHF"
    })
  end

  defp security!,
    do: Enum.find(Catalog.list_securities(), &(&1.name == "Meridian Global Equity ETF"))
end
