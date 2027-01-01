defmodule PortfolixirWeb.DashboardSectionFailureTest do
  # What each widget draws whose background read fails (DESIGN.md → the
  # widget's states). The reads fail because columns they read are renamed
  # inside the test's own transaction, rolled back with it, after the data
  # is stored and before the page mounts: the page's own reads still answer,
  # each widget's fails. A new kind with a read of its own is a row of
  # @failures.
  #
  # async: false -- the renames lock the tables until the test ends.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, node!: 2, open: 2, text: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Repo

  # Each kind with the size it is drawn at, the element that says its
  # failure, whether that is a problem note cut to its tile (the whole text
  # behind it), and the sentence.
  @failures [
    {"wealth_key_figures", "row", "[data-role='key-figures-failed']", :line,
     "Couldn't load the key figures."},
    {"summary_line", "row", "[data-role='summary-line-failed']", :line,
     "Couldn't load the key figures."},
    {"contribution", "row", "[data-role='contribution-widget-failed']", :line,
     "Couldn't load the contributions."},
    {"positions", "row", "[data-role='positions-failed']", :line, "Couldn't load the positions."},
    {"cash_accounts", "row", "[data-role='cash-failed']", :line,
     "Couldn't load the cash accounts."},
    {"allocation", "row", "[data-role='allocation-failed']", :line,
     "Couldn't load the allocation."},
    {"snapshot_comparison", "row", "[data-role='snapshot-comparison-failed']", :line,
     "Could not load the comparison"},
    {"snapshot_list", "row", "[data-role='snapshot-list-failed']", :line,
     "Couldn't load the snapshots."},
    {"own_rules", "row", "[data-role='own-rules-failed']", :line, "Couldn't load the rules."},
    {"key_figures", "row", "[data-role='key_figures-failed']", :line,
     "Couldn't load the risk figures."},
    {"top_holdings", "row", "[data-role='top_holdings-failed']", :line,
     "Couldn't load the risk figures."},
    {"concentration", "row", "[data-role='concentration-failed']", :line,
     "Couldn't load the risk figures."},
    {"asset_class_limits", "row", "[data-role='asset_class_limits-failed']", :line,
     "Couldn't load the risk figures."},
    {"prediction_calibration", "row", "[data-role='prediction-calibration-failed']", :line,
     "Couldn't load the predictions."},
    {"prediction_list", "row", "[data-role='prediction-list-failed']", :line,
     "Couldn't load the predictions."},
    {"movers", "L", "#movers-error", :note, "Couldn't load the tops and flops."},
    {"sale_review", "L", "#trades-card-error", :note, "Couldn't load the closed trades."}
  ]

  # User story:
  # As the operator whose dashboard draws a widget whose read fails,
  # I want the widget to say so in its own words and keep its frame,
  # so that a failed read is never mistaken for an empty one, a quiet market
  # or one still loading, and the rest of the page stays usable.
  #
  # Acceptance criteria:
  # - With the cash accounts', the snapshots', the rules', the categories'
  #   and the predictions' reads failing, each widget keeps its title and says the
  #   sentence its row names, once.
  # - „Tops und Flops“ and „Verkaufsrückblick“ say it as a problem note cut
  #   to their tile.
  # - No widget is left waiting on its skeleton, and the page stays up.
  test "a widget whose read fails says so in its own words", %{conn: conn} do
    today = Clock.today()
    world = base_world(name: "Fehler", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "1000", Date.add(today, -100))
    security = create_security!(name: "Quickturn Test Retail")
    buy!(world, security, quantity: "4", price: "100", date: Date.add(today, -90))
    sell!(world, security, quantity: "2", price: "105", date: Date.add(today, -10))
    put_quotes!(security, [{Date.add(today, -90), "100"}, {today, "110"}])

    {:ok, _snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Vorher", as_of: Date.add(today, -50)})

    tree!("Strategy")

    dashboard =
      dashboard!("Fehler", stacked(for {kind, size, _, _, _} <- @failures, do: {kind, size}))

    for sql <- [
          "ALTER TABLE cash_accounts RENAME COLUMN liquidity_role TO liquidity_role_unreadable",
          "ALTER TABLE depot_snapshots RENAME COLUMN view_id TO view_id_unreadable",
          "ALTER TABLE policy_rules RENAME COLUMN name_author TO name_author_unreadable",
          "ALTER TABLE classification_categories RENAME COLUMN color TO color_unreadable",
          "ALTER TABLE predictions RENAME COLUMN resolves_on TO resolves_on_unreadable"
        ],
        do: Repo.query!(sql)

    capture_log(fn ->
      view = open(conn, "/dashboards/#{dashboard.id}")
      page = document(view)

      drawn =
        for {kind, size, selector, _form, _sentence} <- @failures do
          widget = node!(page, "section.dashboard-widget[data-widget-kind='#{kind}']")
          assert text(node!(widget, ".widget__head h2")) != "", kind
          assert Floki.find(widget, "[aria-busy='true']") == [], kind

          note = "#{selector}.data-note--problem.data-note--clamped .data-note__text"

          {form, said} =
            case Floki.find(widget, note) do
              [] -> {:line, Floki.find(widget, selector)}
              notes -> {:note, notes}
            end

          said_at = "[data-role$='-failed'], [data-role$='-error'], .data-note--problem"

          assert length(Floki.find(widget, said_at)) == 1,
                 "#{kind} says its failure more than once"

          {kind, size, selector, form, said |> Enum.map(&text/1) |> Enum.join(" / ")}
        end

      assert drawn == @failures
      assert Process.alive?(view.pid)
    end)
  end
end
