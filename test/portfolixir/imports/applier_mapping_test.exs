defmodule Portfolixir.Imports.ApplierMappingTest do
  # ADR-0050 §4 and §10 (L2, #884; risk-tier: import idempotency,
  # ADR-0036), the closing act's patch-coverage pass: the mapping an apply
  # takes is validated before anything is written, and the accounts it
  # creates lazily are linked the way the mapping or the documented fallback
  # says. Pinned here:
  #
  #   * a choice of an account in another portfolio, a mapping of the wrong
  #     shape and one that names no cash account are refused by name and
  #     write nothing;
  #   * a depot the mapping creates on an existing cash account links to it;
  #   * a depot name two accounts of the portfolio carry fails closed;
  #   * a depot a security transfer creates on its counter leg, with no cash
  #     side in the file, links to the portfolio's first cash account.
  #
  # The exports are synthetic Portfolio Performance JSON; every name, amount
  # and identifier is invented.
  #
  # async: false: other import tests use the same ISIN, and two inserts of
  # one ISIN wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.PPExport,
    only: [attempt: 2, deposit: 3, json: 1, num: 1, parse!: 1, purchase: 5]

  import Portfolixir.StoredRows, only: [store_depot!: 3]
  import Portfolixir.WorldFixtures, only: [cash!: 2, depot!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.SecuritiesAccount

  @fund %{"name" => "Example Fund", "isin" => "DE000EXMPL17", "currency" => "EUR"}

  setup do
    %{portfolio: portfolio!("Import target")}
  end

  # User story:
  # As the operator whose import mapping names an account of another
  # portfolio, or arrives malformed from a client,
  # I want the apply refused by name before anything is written, the
  # portfolio it was to create included,
  # so that no row books onto an account the import's portfolio does not
  # own, and no half-read mapping is guessed at.
  test "a foreign or malformed mapping is refused by name and writes nothing",
       %{portfolio: portfolio} do
    foreign = cash!(portfolio!("Elsewhere"), "Savings abroad").id
    preview = parse!(json(household()))
    create = %{target: {:create, "Depot"}, cash: "Giro"}

    refused = [
      {"a cash account of another portfolio", {:existing, foreign}, create,
       {:invalid_account_choice, :cash_account, "Giro", {:existing, foreign}}},
      {"a cash choice of no known shape", {:existing, "7"}, create,
       {:invalid_cash_choice, "Giro", {:existing, "7"}}},
      {"a depot's cash account of no known shape", {:create, "Giro"},
       %{create | cash: {:existing, "7"}}, {:invalid_depot_cash_ref, {:existing, "7"}}},
      {"a depot on a cash account the mapping does not name", {:create, "Giro"},
       %{create | cash: "Missing"}, {:unresolved_depot_cash_ref, "Missing"}},
      {"a depot choice of no known shape", {:create, "Giro"}, %{create | target: :skip},
       {:invalid_depot_choice, "Depot", :skip}}
    ]

    for {what, cash, depot, reason} <- refused,
        target <- [
          {:existing, portfolio.id},
          {:create, %{name: "New", base_currency_code: "EUR"}}
        ],
        params = %{
          portfolio: target,
          cash_accounts: %{"Giro" => cash},
          depots: %{"Depot" => depot}
        } do
      assert {what, elem(target, 0), attempt(preview, params)} ==
               {what, elem(target, 0), {{:error, reason}, %{}}}
    end
  end

  # User story:
  # As the operator mapping the file's depot to a new depot on the cash
  # account I already keep,
  # I want the new depot linked to that account,
  # so that its trades settle where I said.
  #
  # Acceptance criteria:
  # - A {:create, name} depot with cash {:existing, id} is created under that
  #   name, linked to that cash account; no cash account is created.
  test "a depot created on an existing cash account links to it", %{portfolio: portfolio} do
    main = cash!(portfolio, "Main cash")

    assert {:ok, %Result{created_cash_accounts: 0, created_securities_accounts: 1}} =
             Imports.apply(parse!(json(household())), %{
               portfolio: {:existing, portfolio.id},
               cash_accounts: %{"Giro" => {:existing, main.id}},
               depots: %{
                 "Depot" => %{target: {:create, "Broker depot"}, cash: {:existing, main.id}}
               }
             })

    assert %SecuritiesAccount{cash_account_id: cash_id} =
             Repo.get_by!(SecuritiesAccount, portfolio_id: portfolio.id, name: "Broker depot")

    assert cash_id == main.id
  end

  # User story:
  # As the operator with two depots of one name from before the guard,
  # I want an import naming that depot refused rather than booked on
  # whichever was read last,
  # so that I choose the depot myself.
  #
  # Acceptance criteria:
  # - The auto-resolving apply answers {:ambiguous_account_name,
  #   :securities_account, name, both ids} and writes nothing.
  test "an ambiguous depot name fails closed", %{portfolio: portfolio} do
    cash = cash!(portfolio, "Giro")

    ids =
      Enum.sort([
        store_depot!(portfolio, cash, "Depot").id,
        store_depot!(portfolio, cash, "Depot").id
      ])

    assert attempt(parse!(json([purchase()])), %{portfolio_id: portfolio.id}) ==
             {{:error, {:ambiguous_account_name, :securities_account, "Depot", ids}}, %{}}
  end

  # User story:
  # As the operator importing a security transfer into a depot the portfolio
  # does not have yet, from a file that names no cash account for it,
  # I want the new depot linked to the portfolio's first cash account, by
  # name,
  # so that the transfer books and I can re-wire the depot afterwards.
  #
  # Acceptance criteria:
  # - The counter depot is created under its file name, linked to the cash
  #   account first by name ("Alpha cash", not the "Zeta cash" the source
  #   depot uses), and the transfer books between the two depots.
  test "a counter depot with no cash side links to the first cash account", %{
    portfolio: portfolio
  } do
    zeta = cash!(portfolio, "Zeta cash")
    alpha = cash!(portfolio, "Alpha cash")
    depot!(portfolio, zeta, "Depot")

    assert {:ok, %Result{created_transactions: 2, created_securities_accounts: 1}} =
             Imports.apply(
               parse!(json([inbound_delivery("Depot"), security_transfer("Depot", "Depot 2")])),
               %{portfolio_id: portfolio.id}
             )

    assert %SecuritiesAccount{cash_account_id: cash_id} =
             Repo.get_by!(SecuritiesAccount, portfolio_id: portfolio.id, name: "Depot 2")

    assert cash_id == alpha.id
  end

  # --- the export ---------------------------------------------------------------

  defp household do
    [
      deposit("Giro", "1000.00", "2025-01-02"),
      purchase()
    ]
  end

  defp purchase,
    do: purchase({"Depot", "Giro"}, @fund, {"5", "500.00"}, "2025-01-10", %{"time" => "10:00"})

  defp inbound_delivery(depot) do
    %{
      "type" => "INBOUND_DELIVERY",
      "portfolio" => depot,
      "date" => "2025-02-01",
      "currency" => "EUR",
      "amount" => num("300.00"),
      "shares" => num("6"),
      "security" => @fund
    }
  end

  defp security_transfer(from, to) do
    %{
      "type" => "SECURITY_TRANSFER",
      "portfolio" => from,
      "otherPortfolio" => to,
      "date" => "2025-02-15",
      "currency" => "EUR",
      "amount" => num("150.00"),
      "shares" => num("3"),
      "security" => @fund
    }
  end

  # --- world --------------------------------------------------------------------

  defp portfolio!(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end
end
