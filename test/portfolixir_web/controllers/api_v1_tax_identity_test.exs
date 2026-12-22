defmodule PortfolixirWeb.ApiV1TaxIdentityTest do
  # E25 S6 (#891), G22: the allocation read's tax context and the trim-budget
  # read iterated raw holder spellings, so statements under two case
  # spellings of one taxpayer yielded two partial budgets. They now roll up
  # per identity, the database's fold of the holder.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.TaxFixtures, only: [statement!: 4]
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios

  defp owner, do: Actor.owner_ui()

  # User story:
  # As the agent reading the tax headroom beside the allocation drift,
  # I want one trim budget per taxpayer, whatever case their statements
  # were recorded in,
  # so that I neither read half a budget nor count one twice.
  #
  # Acceptance criteria:
  # - Two statements under two case spellings of one holder yield one entry
  #   in the allocation read's trim_budgets, covering both institutions.
  # - GET /api/v1/tax/trim_budget under either spelling rolls up both.
  test "two case spellings of one holder yield one trim budget" do
    today = Clock.today()
    as_of = Enum.max([Date.add(today, -2), Date.new!(today.year, 1, 1)], Date)

    amounts = %{
      allowance_granted: "1000.00",
      allowance_used: "400.00",
      loss_pot_equities: "2500.00"
    }

    statement!("Carla Probe", "Bank Fünf", as_of, amounts)
    statement!("CARLA PROBE", "Bank Sechs", as_of, amounts)

    {:ok, portfolio} =
      Portfolios.create_portfolio(owner(), %{name: "Tax Identity", base_currency_code: "EUR"})

    {:ok, classification} = Classifications.create_classification(owner(), %{name: "Strategy"})

    allocation =
      api_data("/api/v1/portfolios/#{portfolio.id}/allocation",
        classification_id: classification.id,
        tax_context: true
      )

    assert [budget] = allocation["tax_context"]["trim_budgets"]
    assert length(budget["institutions"]) == 2

    trim = api_data("/api/v1/tax/trim_budget", holder: "carla probe", tax_year: as_of.year)
    assert length(trim["institutions"]) == 2
  end
end
