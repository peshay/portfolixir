defmodule PortfolixirWeb.Browser.ClassificationTreeTest do
  # A classification's page in a real browser: what LiveViewTest cannot see,
  # because it runs no client script and applies no stylesheet. One tree with a
  # plan is seeded and walked once by `classification_tree.js`, which answers
  # per question what breaks it. What the page says is the live tests'
  # (classification_tree_rows_test, classifications_plan_save_test and their
  # neighbours); the cash target's row of the plan is plan_cash_row_test's.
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

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      category!: 3,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 3,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      sell!: 3,
      tree!: 1
    ]

  alias PortfolixirWeb.BrowserWalk

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("classification_tree.js", __DIR__)

  # User story (#805, #873, #1091, #1158, #1165; #1362; #635; #945):
  # As the operator reading my classification on the desktop and on the phone,
  # and working on its plan with the keyboard,
  # I want every figure whole under the head that names it, every name whole
  # beside it, and the focus where the answer is,
  # so that no figure is taken for another one, no name is guessed from
  # "Sta…", and I never look for what the page said under the top bar.
  #
  # Acceptance criteria, in Inter and in the fallback font, at 1200, 1024 and
  # 390 px where a line names no others:
  # - columns: a category's figures end where the column their head names
  #   does, each on one line inside it; its buttons stand beside its name.
  # - names (1024 and 390 px; at 1200 px they have room): the count of a
  #   category's hidden positions drops under its name before the name is cut,
  #   which on the phone it never is; its colour keeps its size.
  # - notes: the count of what a value or a result leaves out stands under the
  #   figure, muted, a result's in the percentage's size; the dash of a figure
  #   that cannot be computed is muted and light; the row of what
  #   the plan leaves unallocated is muted; the note on the positions left out
  #   keeps its distance from the basis line.
  # - securities (at 620 px as well): a security's row is one line down to
  #   620 px. On the phone the name, which wraps, stands over the ticker and
  #   the currency beside it, and the value over the quantity with its unit.
  #   No row reaches past the list.
  # - checkbox: „Current positions only“ is a box of 14 px in the app's colour
  #   beside its words, on one line.
  # - focus: arriving at the plan its heading has the focus; a refused plan
  #   gives it to the page's result and, dismissed, back to the field; a
  #   deleted category's note, dismissed, to the page's heading. The plan's
  #   heading, the result and the field stand below the top bar and in the
  #   window, the first two in the app's own ring.
  test "the tree, its notes and the focus after an answer hold in a browser" do
    world = base_world()
    deposit!(world, "500000", day(-30))
    tree = tree!("Strategie")
    growth = category!(tree, "Langfristiges Wachstum")
    chips = category!(tree, "Halbleiter", parent_id: growth.id)
    empty = category!(tree, "Reserve für Forschung und nachhaltige Innovation weltweit")

    timber =
      bought!(world, "Nordic Timber and Forestry Holdings International AB", growth, "NTFH")

    put_quote!(timber, day(0), "123.45")
    # At its last trade price.
    bought!(world, "Lumen Halbleiter AG", chips, "LMN")
    # Delivered in, never traded or quoted: left out of the value and result.
    unpriced = filed!("Pellucid Holdings", growth, "PLCD")
    deliver_untraded!(world, unpriced, "3")
    # No longer held.
    sold = bought!(world, "Corvid Index Fund", growth, "CRVD")
    sell!(world, sold, quantity: "1000", price: "110", date: day(-5))
    put_targets!(world, [{growth, "0.6"}, {chips, "0.2"}])

    assert BrowserWalk.run!(@script, %{
             base_url: BrowserWalk.serve!(),
             locales: BrowserWalk.locales(),
             classification_id: tree.id,
             category_id: growth.id,
             emptied_id: empty.id
           }) == %{
             "columns" => [],
             "names" => [],
             "notes" => [],
             "securities" => [],
             "checkbox" => [],
             "focus" => []
           }
  end

  defp bought!(world, name, category, ticker) do
    security = filed!(name, category, ticker)
    buy!(world, security, quantity: "1000", price: "100", date: day(-10))
    security
  end

  defp filed!(name, category, ticker) do
    security = create_security!(name: name, ticker: ticker)
    assign!(security, category)
    security
  end
end
