defmodule PortfolixirWeb.Browser.TableAnatomyTest do
  # The parts every table is made of, as a browser draws them: the column a
  # table is read for, its signed cells and figures, the line that says what
  # it adds up, the summary that opens it, its frame and its tips, and the
  # figures of a merge. LiveViewTest applies no CSS, so the file boots the
  # endpoint once on the review seed and opens each page once in Chromium
  # through `table_anatomy.js` with Playwright, in German; each case is one
  # question and reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.PreferenceCookieHelpers
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 300_000

  @script Path.expand("table_anatomy.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 300_000)
    base_url = serve!()
    ReviewSeedBoard.load_seed!()
    %{found: run!(@script, %{base_url: base_url, locale: locale(), ids: world!()})}
  end

  # User story (#1009; boards 04-tables-conformance ① and
  # 03-gamma-surface-repairs G5; DESIGN.md → Amendment 2026-08-22):
  # As the operator reading a table wider than its scroller,
  # I want the column it is read for at the scroller's right edge while the
  # others pass under it,
  # so that the figure the page is about is on screen at every width.
  #
  # Acceptance criteria (a year's months and the drift at 390 px, one
  # account's balance at 700 px):
  # - It stands at the edge whether the table is scrolled or not, over the
  #   other cells, its seam with it.
  # - Head and cells are opaque and stand on their row's own ground, striped
  #   and under the pointer.
  test "the column a table is read for stays in view", %{found: found} do
    assert_answers(found, "pinned", 5)
  end

  # User story (#833, #869, #1010, #1142; boards 04-num-and-focus,
  # 05-numeric-inputs, 04-tables-conformance ② and 02-money-findings ②):
  # As the operator reading figures down a column,
  # I want them on one edge, and a loss in the colour of a loss,
  # so that I compare them without reading each one twice.
  #
  # Acceptance criteria:
  # - A figure's head, its cells and the field it is typed into end at the
  #   right edge, in digits of one width.
  # - A gain is green, a loss red, on a muted row as well, and the dash for a
  #   figure there is none of muted, in every table.
  test "figures share an edge and carry their sign's colour", %{found: found} do
    assert_answers(found, "cells", 8)
  end

  # User story (#854, #911, #1011; boards 04-tables-conformance ⑤,
  # 04-tab-row-and-disclosure and 03-gamma-surface-repairs G4):
  # As the operator reading what a table adds up and opening another,
  # I want every basis line and every summary in one quiet voice,
  # so that neither reads as body text or as a link.
  #
  # Acceptance criteria:
  # - A basis line is 12 px and muted; one that stands alone brings no margin.
  # - A summary is 12 px at 500, spaced 0.04 em and muted, "New snapshot" as
  #   any other, and draws no marker beside its chevron.
  test "basis lines and summaries speak in one voice", %{found: found} do
    assert_answers(found, "voices", 6)
  end

  # User story (#842, #1053, #1069, #1071; boards 07-floor ⑤ and ⑥,
  # 03-gamma-surface-repairs G2, 02-bucket-overflow-chip and
  # 13-l5a-merged-from):
  # As the operator reading a table on a phone,
  # I want the table and what is in it to keep inside its frame,
  # so that no word is cut and no empty band stands above it.
  #
  # Acceptance criteria:
  # - The drift's and the cash accounts' table start at their frame's edge.
  # - The drift's tip reads from its left edge and wraps inside its box and
  #   the window, at 390 px.
  # - The accounts fit their frame at 1200 px and at 390 px: the chip that
  #   opens an account's other buckets and the lines that say what an account
  #   was merged from or called stay inside their cell.
  test "a table and its parts keep inside their frame", %{found: found} do
    assert_answers(found, "boxes", 5)
  end

  # User story (the closing act of the merge preview, UAT-1, UAT-2, DC-1,
  # DC-7 and DC-11; board 02-merge-preview):
  # As the operator choosing where a merge's history goes,
  # I want the accounts that can take it told from those that cannot, and the
  # sum readable at every width,
  # so that I check the figure before I confirm.
  #
  # Acceptance criteria:
  # - An account that can take it is drawn in the text colour, one that
  #   cannot muted, and the one the keys are on has the accent ring.
  # - The sum keeps its + and =: between the figures at 1200 px, before their
  #   names at 390 px; its figures have digits of one width.
  test "a merge tells its accounts apart and keeps its sum", %{found: found} do
    assert_answers(found, "merges", 4)
  end

  # A question that measured nothing would find nothing.
  defp assert_answers(found, question, rows) do
    assert found[question] == []
    assert found["rows"][question] == rows
  end

  # What the seed does not hold in one place: a security sold with a gain and
  # with a loss; an account to merge into another with an equal booking, and
  # one in another currency, which cannot take it and had a long name; a depot
  # in more buckets than its cell shows; a dashboard of the cash accounts.
  defp world! do
    today = Date.utc_today()
    ago = &Date.add(today, -&1)

    world = base_world(name: "Harbour", cash_name: "Harbour Cash", depot_name: "Harbour Depot")
    other = cash!(world.portfolio, "Quay Cash", "EUR")

    # Its cell names what it was called.
    called = "Haushaltskasse der Nordmeer Schifffahrt und Logistik Beteiligungsgesellschaft"
    dollars = cash!(world.portfolio, called, "USD")
    {:ok, _} = Portfolios.update_cash_account(Actor.owner_ui(), dollars, %{name: "Dollar Cash"})

    for cash <- [world.cash, other], do: deposit!(%{world | cash: cash}, "250.00", ago.(60))

    # One more than the four an account's cell shows, and another.
    names = ~w(Freibetrag Rücklage Altersvorsorge Wohnungsfonds Wertpapierkredit Familienkasse)
    buckets = for name <- names, do: bucket!(name).id
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, buckets)

    security = create_security!(name: "Larkspur Rail AG", ticker: nil)
    put_quote!(security, today, "101")
    buy!(world, security, quantity: "10", price: "100", date: ago.(50))
    sell!(world, security, quantity: "4", price: "120", date: ago.(20))
    sell!(world, security, quantity: "3", price: "80", date: ago.(10))

    %{
      security: security.id,
      cash: world.cash.id,
      other: other.id,
      board: dashboard!("Cash", [item("cash_accounts", "row", 1, 1)]).id
    }
  end

  defp locale do
    "portfolixir_locale"
    |> PreferenceCookieHelpers.cookie_pair("de")
    |> String.split("=", parts: 2)
    |> List.last()
  end
end
