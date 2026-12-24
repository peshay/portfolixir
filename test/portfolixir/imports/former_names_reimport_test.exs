defmodule Portfolixir.Imports.FormerNamesReimportTest do
  # ADR-0050 §4 and §10 (L2, #884; risk-tier: import idempotency, ADR-0036):
  # a file's account names resolve by exact live name, then by former name,
  # through one function the preview's prefill and the apply share; an
  # ambiguous name fails closed; a remap in the preview is remembered from the
  # mapping at apply start; and a mapping that names an account or a security
  # merged away since aborts, naming the survivor. The exports are synthetic;
  # every name, amount and identifier is invented.
  #
  # That a rename records the former name is pinned with the writers
  # (`AccountNamesTest`, `FormerNamesControllerTest`), and for a rename made
  # before former names existed with the backfill (`FormerNamesBackfillTest`).
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [store_cash!: 2]
  import Portfolixir.WorldFixtures, only: [cash!: 2, create_security!: 1, depot!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Import target",
        base_currency_code: "EUR"
      })

    %{portfolio: portfolio}
  end

  describe "after an imported cash account and depot were renamed (§16 inv 1, 5 and 6)" do
    setup %{portfolio: portfolio} do
      {giro, depot} = imported!(portfolio)

      %{
        main: renamed!(giro, "Main account"),
        broker: renamed!(depot, "Broker depot")
      }
    end

    # User story:
    # As the operator whose agent renamed an imported cash account and depot,
    # I want the next import of a re-export that changed inside Portfolio
    # Performance to find the renamed accounts by their former names,
    # so that the rename never books the history a second time.
    #
    # Acceptance criteria:
    # - The preview resolves both old names to the renamed rows, tier former.
    # - A re-export in another decimal precision, which no content hash
    #   matches, creates nothing with that prefill, and nothing without any
    #   mapping; every row is found by its figures.
    test "a drifted export under the old names creates nothing", %{
      portfolio: portfolio,
      main: main,
      broker: broker
    } do
      drifted =
        export([
          deposit("Giro", "1000.0", "2025-01-02"),
          buy("2025-01-10", {"5.0", "500.000"}),
          interest("Giro", "1.250", "2025-03-31")
        ])

      assert Imports.resolve_accounts(drifted) == %{
               cash_accounts: %{"Giro" => {:ok, main.id, :former}},
               depots: %{"Depot" => {:ok, broker.id, :former}}
             }

      for params <- [prefilled(drifted), %{portfolio_id: portfolio.id}] do
        {{:ok, result}, written} = attempt(drifted, params)

        assert written == %{}

        assert Enum.map(result.duplicate_entries, &{&1.row, &1.layer}) ==
                 for(row <- 1..3, do: {row, :economics})
      end
    end

    # User story:
    # As the operator importing a later export that still names the old
    # accounts,
    # I want its new rows booked once, on the renamed accounts,
    # so that the history stays in one place and nothing is doubled.
    test "a later export books its new rows once, on the renamed accounts", %{
      main: main,
      broker: broker
    } do
      newer =
        export(
          household() ++
            [deposit("Giro", "250.00", "2025-04-01"), buy("2025-04-02", {"5", "250.00"})]
        )

      {{:ok, _result}, written} = attempt(newer, prefilled(newer))
      assert written == %{bookings: 2}

      new = Repo.all(from(t in Transaction, where: t.date >= ^~D[2025-04-01], order_by: t.date))

      assert Enum.map(new, &{&1.type, &1.cash_account_id, &1.securities_account_id}) ==
               [{"deposit", main.id, nil}, {"buy", main.id, broker.id}]

      assert {{:ok, _result}, again} = attempt(newer, prefilled(newer))
      assert again == %{}
    end
  end

  # User story (§4 resolution):
  # As the operator with two accounts of one name from before the guard,
  # I want the import to prefill nothing for that name and refuse to guess,
  # so that a row never books onto whichever account was read last.
  #
  # Acceptance criteria:
  # - A re-import whose rows naming it are all hash hits needs no decision.
  # - For a new row the preview's resolution is ambiguous and names both
  #   accounts, and an apply that leaves the name unmapped is refused with the
  #   name and both ids, and writes nothing.
  # - The name mapped explicitly books onto the chosen account.
  test "an ambiguous name fails closed until the operator chooses", %{portfolio: portfolio} do
    {giro, _depot} = imported!(portfolio)
    twin = store_cash!(portfolio, "Giro")
    ids = Enum.sort([giro.id, twin.id])

    assert {{:ok, _all_hash_hits}, written} =
             attempt(export(household()), %{portfolio_id: portfolio.id})

    assert written == %{}

    newer = export([deposit("Giro", "250.00", "2025-04-01")])
    assert Imports.resolve_accounts(newer).cash_accounts == %{"Giro" => {:ambiguous, :live, ids}}

    for unmapped <- [%{portfolio_id: portfolio.id}, %{cash_accounts: %{}, depots: %{}}] do
      assert attempt(newer, unmapped) ==
               {{:error, {:ambiguous_account_name, :cash_account, "Giro", ids}}, %{}}
    end

    chosen = %{cash_accounts: %{"Giro" => {:existing, twin.id}}, depots: %{}}
    assert {{:ok, _result}, %{bookings: 1}} = attempt(newer, chosen)
    assert Repo.get_by!(Transaction, date: ~D[2025-04-01]).cash_account_id == twin.id
  end

  # User story (§4, the importer's lazy creation passes the name guard):
  # As the operator who keeps "+ Create new" for a name another account
  # already answers to,
  # I want the import refused, naming the guard's reason, instead of creating
  # a second account under that name,
  # so that an old export can never be re-routed onto a new account.
  test "a create choice under a former name is refused", %{portfolio: portfolio} do
    giro = cash!(portfolio, "Giro")
    renamed!(giro, "Main account")

    {answer, written} =
      attempt(export([deposit("Giro", "10.00", "2025-05-01")]), %{
        cash_accounts: %{"Giro" => {:create, "Giro"}},
        depots: %{}
      })

    assert {:error, {:cash_create_failed, "Giro", changeset}} = answer
    assert written == %{}
    assert %{name: [message]} = errors_on(changeset)
    assert message =~ "is a former name of cash account ##{giro.id}"
  end

  describe "a remembered remap (§4 writers of former names)" do
    # User story:
    # As the operator who maps a Portfolio Performance name onto an account
    # of another name in the preview,
    # I want the mapping remembered by default,
    # so that the next import resolves the name by itself — and I want to be
    # able to leave a one-off remap unremembered.
    #
    # Acceptance criteria:
    # - `remember: false` writes no name.
    # - Without it the file name becomes a former name of the chosen account,
    #   journaled under the import actor, and the result reports it; from the
    #   mapping at apply start, so also when every row is a hash hit.
    test "is on by default, runs at apply start, and can be switched off", %{
      portfolio: portfolio
    } do
      broker = cash!(portfolio, "Broker USD")
      file = export([deposit("Cash USD", "100.00", "2025-01-02")])
      mapping = %{cash_accounts: %{"Cash USD" => {:existing, broker.id}}, depots: %{}}
      one_off = Map.put(mapping, :remember, %{cash_accounts: %{"Cash USD" => false}})

      assert {{:ok, %{remembered_names: []}}, %{bookings: 1}} = attempt(file, one_off)
      assert Repo.reload!(broker).former_names == []

      {{:ok, result}, written} = attempt(file, mapping)

      assert written == %{}
      assert result.already_imported.hash == 1
      assert result.remembered_names == [remembered(broker, "Cash USD", :appended)]
      assert Repo.reload!(broker).former_names == ["Cash USD"]

      [entry | _] =
        Journal.list_entries(resource_type: "cash_account", resource_id: "#{broker.id}")

      assert entry.actor_type == :import_session
      assert entry.after["former_names"] == ["Cash USD"]

      assert Imports.resolve_accounts(file).cash_accounts ==
               %{"Cash USD" => {:ok, broker.id, :former}}
    end

    # User story:
    # As the operator remapping a name another account already answers to,
    # I want the preview to tell me what remembering does before I apply,
    # so that remembering never fails an import and never moves a name
    # silently.
    #
    # Acceptance criteria:
    # - A former name of another account moves to the chosen account; the
    #   preview's outcome and the result name the account it left.
    # - A live name of another account is not remembered; the outcome names
    #   that account, the import applies, and nothing is written.
    # - A depot's name is remembered on the chosen depot.
    test "moves another account's former name, and leaves another's live name alone", %{
      portfolio: portfolio
    } do
      main = renamed!(cash!(portfolio, "Giro"), "Main account")
      household = cash!(portfolio, "Household")
      savings = cash!(portfolio, "Savings")
      depot = depot!(portfolio, household, "Depot")
      second = depot!(portfolio, household, "Second depot")

      for {name, outcome} <- [
            {"Giro", {:move, main.id}},
            {"Savings", {:not_offered, savings.id}}
          ] do
        assert Imports.remember_outcome(:cash_account, name, household.id) == outcome
      end

      file =
        export([
          deposit("Giro", "10.00", "2025-05-01"),
          deposit("Savings", "20.00", "2025-05-02"),
          buy("2025-05-03", {"5", "500.00"}, {"Old depot", "Household"})
        ])

      onto = {:existing, household.id}

      {{:ok, result}, written} =
        attempt(file, %{
          cash_accounts: %{"Giro" => onto, "Savings" => onto, "Household" => onto},
          depots: %{"Old depot" => %{target: {:existing, second.id}, cash: "Household"}}
        })

      assert written == %{bookings: 3, securities: 1}

      assert Enum.sort_by(result.remembered_names, & &1.name) == [
               remembered(household, "Giro", {:moved, main.id}),
               remembered(second, "Old depot", :appended),
               remembered(household, "Savings", {:not_offered, savings.id})
             ]

      assert for(account <- [main, household, savings], do: Repo.reload!(account).former_names) ==
               [[], ["Giro"], []]

      assert for(depot <- [depot, second], do: Repo.reload!(depot).former_names) ==
               [[], ["Old depot"]]
    end
  end

  # User story (§10):
  # As the operator whose preview sat open while an account or a security was
  # merged,
  # I want the apply to stop before it writes anything and name what survived,
  # so that a stale mapping never books onto something that is gone.
  #
  # Acceptance criteria:
  # - It aborts with resolution_diverged, the kind, the file's name (for a
  #   security its key), the stale id and the survivor at the live end of the
  #   merge chain; with no survivor for an account deleted without a merge.
  # - It aborts although every row of the file is a hash hit.
  test "a mapping onto something gone since the preview aborts and names the survivor", %{
    portfolio: portfolio
  } do
    {giro, depot} = imported!(portfolio)
    [fund] = Catalog.list_securities()
    preview = export(household())
    [%{key: key}] = Imports.resolve_securities(preview).resolutions

    # "Savings (old)" was merged into "Savings", and that one into "Giro".
    [old, middle, deleted] =
      for name <- ["Savings (old)", "Savings", "Gone"], do: cash!(portfolio, name)

    merged_away!(:cash_account, old, middle)
    merged_away!(:cash_account, middle, giro)
    {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), deleted)

    old_depot = depot!(portfolio, giro, "Old depot")
    merged_away!(:securities_account, old_depot, depot)

    second_fund = create_security!(name: "Former Names Fund B", ticker: nil)
    merged_away!(:security, second_fund, fund)

    sound = prefilled(preview)

    stale = [
      {put_in(sound.cash_accounts["Giro"], {:existing, old.id}),
       %{kind: :cash_account, name: "Giro", id: old.id, merged_into: giro.id}},
      {put_in(sound.cash_accounts["Giro"], {:existing, deleted.id}),
       %{kind: :cash_account, name: "Giro", id: deleted.id, merged_into: nil}},
      {put_in(sound.depots["Depot"].target, {:existing, old_depot.id}),
       %{kind: :securities_account, name: "Depot", id: old_depot.id, merged_into: depot.id}},
      {Map.put(sound, :security_mappings, %{key => {:existing, second_fund.id}}),
       %{kind: :security, key: key, id: second_fund.id, merged_into: fund.id}}
    ]

    for {params, reason} <- stale,
        do: assert(attempt(preview, params) == {{:error, {:resolution_diverged, reason}}, %{}})
  end

  # --- the exports ----------------------------------------------------------------

  # Three rows on "Giro" and "Depot".
  defp household do
    [
      deposit("Giro", "1000.00", "2025-01-02"),
      buy("2025-01-10", {"5", "500.00"}),
      interest("Giro", "1.25", "2025-03-31")
    ]
  end

  defp buy(date, traded, accounts \\ {"Depot", "Giro"}) do
    fund = %{"name" => "Former Names Fund", "isin" => isin("XF", 1), "currency" => "EUR"}
    purchase(accounts, fund, traded, date, %{"time" => "10:00"})
  end

  defp export(rows), do: parse!(json(rows))

  # --- the world ------------------------------------------------------------------

  # Imports the household; answers its cash account and its depot.
  defp imported!(portfolio) do
    assert apply!(export(household()), portfolio).created_transactions == 3
    {Repo.get_by!(CashAccount, name: "Giro"), Repo.get_by!(SecuritiesAccount, name: "Depot")}
  end

  defp renamed!(%schema{} = account, name) do
    {:ok, renamed} =
      case schema do
        CashAccount -> Portfolios.update_cash_account(Actor.owner_ui(), account, %{name: name})
        _depot -> Portfolios.update_securities_account(Actor.owner_ui(), account, %{name: name})
      end

    renamed
  end

  # What the result says of a name of the file and the account it was mapped onto.
  defp remembered(%schema{id: id}, name, outcome) do
    kind = if schema == CashAccount, do: :cash_account, else: :securities_account
    %{kind: kind, name: name, account_id: id, outcome: outcome}
  end

  # What a merge leaves of its source: a merge record naming the target, and
  # the source deleted through the hardened delete (ADR-0050 §7 step 7).
  defp merged_away!(kind, source, target) do
    owner = Actor.owner_ui()

    {:ok, _record} =
      Lifecycle.record_merge(owner, %{
        kind: kind,
        source_id: source.id,
        target_id: target.id,
        portfolio_id: Map.get(source, :portfolio_id),
        source_snapshot: %{"name" => source.name},
        manifest: %{},
        plan_digest: "sha256:synthetic-plan"
      })

    {:ok, _deleted} =
      case kind do
        :cash_account -> Portfolios.delete_cash_account(owner, source)
        :securities_account -> Portfolios.delete_securities_account(owner, source)
        :security -> Catalog.delete_security(owner, source)
      end
  end
end
