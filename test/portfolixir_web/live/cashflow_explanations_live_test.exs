defmodule PortfolixirWeb.CashflowExplanationsLiveTest do
  # The exclusion notes of Income, Flows and Costs; the Trades facet's stand in
  # realized_trades_live_test.exs. Every name is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.WorldFixtures

  # GBP has no stored rate: a deposit, a fee and a dividend in it are excluded,
  # each on its facet.
  defp seed! do
    world = WorldFixtures.base_world(name: "Realized", currency: "EUR")
    gbp = WorldFixtures.create_security!(name: "Pound Equity", ticker: "PGB", currency: "GBP")

    gbp_world =
      Map.merge(
        world,
        WorldFixtures.add_depot(world.portfolio,
          currency: "GBP",
          cash_name: "GBP Cash",
          depot_name: "GBP Depot"
        )
      )

    WorldFixtures.deposit!(gbp_world, "100", ~D[2026-01-05], currency: "GBP")

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: gbp_world.cash.id,
        type: "fee",
        date: ~D[2026-02-20],
        gross_amount: "5",
        currency_code: "GBP"
      })

    {:ok, _} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: world.portfolio.id,
        cash_account_id: gbp_world.cash.id,
        security_id: gbp.id,
        type: "dividend",
        date: ~D[2026-02-10],
        gross_amount: "3",
        currency_code: "GBP"
      })

    world
  end

  defp squish(text), do: text |> String.replace(~r/\s+/u, " ") |> String.trim()

  defp text(view, selector) do
    view
    |> element(selector)
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.text()
    |> squish()
  end

  # User story (#1351, board 01 ③ on Cash flow's other facets):
  # As the operator reading Income, Flows or Costs,
  # I want each facet's exclusion note cut to two lines with its backfill in
  # view,
  # so that the facet reads as its figures, and what they leave out is
  # counted first and one tap from its names.
  #
  # Acceptance criteria:
  # - `#income-excluded`, `#flows-excluded` and `#costs-excluded` clamp; the
  #   backfill's reason reads in the text, its button in the actions.
  test "Income, Flows and Costs: the exclusion notes clamp, the backfill in view",
       %{conn: conn} do
    seed!()

    for {tab, id} <- [
          {"income", "income-excluded"},
          {"flows", "flows-excluded"},
          {"costs", "costs-excluded"}
        ] do
      {:ok, view, _html} = live(conn, "/cashflow?tab=#{tab}")
      render_async(view)

      note = "##{id}.data-note--clamped"
      assert text(view, note <> " .data-note__text") =~ ~r/^1 \w+ could not be converted/

      assert text(view, note <> " .data-note__text") =~
               "The daily rate sync cannot fill a past date."

      assert has_element?(view, note <> " .data-note__actions #fx-backfill-button")
    end
  end
end
