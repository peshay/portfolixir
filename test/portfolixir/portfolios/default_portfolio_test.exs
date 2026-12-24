defmodule Portfolixir.Portfolios.DefaultPortfolioTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [store_past_changeset!: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 1, cash!: 2, portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Portfolio

  # User story (ADR-0024):
  # As a local portfolio maintainer,
  # I want depot and cash-account creation to bind to one deterministic
  # internal default portfolio without ever asking me,
  # so that grouping happens exclusively through buckets and views while the
  # compatibility record stays consistent.
  #
  # Acceptance criteria:
  # - With no portfolio on file, the default is created once, named "Default"
  #   with the EUR base currency, and journaled under the requesting actor.
  # - With portfolios on file, the default is the earliest record (stable id
  #   order) and no new portfolio is created.
  # - Repeated calls return the same record (deterministic, idempotent).
  test "resolves the default portfolio deterministically, creating it only when none exists" do
    assert Portfolios.count_portfolios() == 0

    default = Portfolios.default_portfolio(Actor.owner_ui())
    assert default.name == "Default"
    assert default.base_currency_code == "EUR"
    assert Portfolios.count_portfolios() == 1

    # Idempotent: a second call finds the same record.
    assert Portfolios.default_portfolio(Actor.owner_ui()).id == default.id
    assert Portfolios.count_portfolios() == 1

    # The internal create is journaled like any sanctioned portfolio write.
    assert [entry | _] =
             Journal.list_entries(
               resource_type: "portfolio",
               resource_id: to_string(default.id),
               operation: :create
             )

    assert entry.actor_type == :owner_ui
  end

  test "an existing installation keeps binding to its earliest portfolio" do
    # By name the later one would come first.
    first = portfolio!("Zeta")
    portfolio!("Beta")

    assert Portfolios.default_portfolio(Actor.owner_ui()).id == first.id
    assert Portfolios.count_portfolios() == 2
  end

  # User story (ADR-0024 modification 1):
  # As a local portfolio maintainer using the API/MCP surface,
  # I want every portfolio record — however it was created — listed with its
  # origin and bindings,
  # so that an LLM-first product never carries an invisible writable resource.
  #
  # Acceptance criteria:
  # - Every portfolio row appears with name, creation date, source (derived
  #   from the audit journal's create entry) and the count of bound depots
  #   and cash accounts.
  # - A record a migration or seed job created, and one without a journaled
  #   create (from before ADR-0017), reports the :seeded source rather than
  #   being dropped.
  test "the admin list shows every portfolio with its origin and its accounts" do
    ui = base_world(name: "Mine").portfolio
    cash!(ui, "Savings")

    for {actor, name} <- [
          {Actor.api_token_rw("mcp"), "Ghost"},
          {Actor.import_session(), "Imported"},
          {Actor.system_job("pp-import-seed"), "Seeded"}
        ] do
      attrs = %{name: name, base_currency_code: "USD"}
      {:ok, _portfolio} = Portfolios.create_portfolio(actor, attrs)
    end

    store_past_changeset!(%Portfolio{name: "Unjournaled", base_currency_code: "EUR"})

    rows = Portfolios.portfolio_admin_list()

    assert Enum.map(rows, &{&1.name, &1.source, &1.depot_count, &1.cash_account_count}) == [
             {"Mine", :ui, 1, 2},
             {"Ghost", :api, 0, 0},
             {"Imported", :import, 0, 0},
             {"Seeded", :seeded, 0, 0},
             {"Unjournaled", :seeded, 0, 0}
           ]

    assert %{id: id, inserted_at: %NaiveDateTime{}} = hd(rows)
    assert id == ui.id
  end
end
