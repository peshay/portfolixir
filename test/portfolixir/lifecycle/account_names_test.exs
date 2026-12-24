defmodule Portfolixir.Lifecycle.AccountNamesTest do
  # ADR-0050 §4 (L2, #884; risk-tier: import idempotency, ADR-0036): the
  # identity of a cash account or a depot by name. One resolution (exact live
  # name, then former name, an ambiguous tier resolving to nothing), one name
  # guard on every writer under one advisory lock, and the writers of former
  # names: the rename rule, the remembered remap and the removal. The importer
  # half is pinned in test/portfolixir/imports/former_names_reimport_test.exs.
  # The accounts and every name are synthetic.
  use Portfolixir.DataCase, async: true

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Interleave
  alias Portfolixir.Journal
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.StoredRows

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Household",
        base_currency_code: "EUR"
      })

    %{portfolio: portfolio}
  end

  describe "the rename rule (§4, writers of former names)" do
    # User story:
    # As the operator renaming an imported cash account or depot,
    # I want the old name remembered on the renamed account,
    # so that an import that still names it books there instead of on a new
    # account under the old name.
    #
    # Acceptance criteria:
    # - A rename appends the previous name to former_names, journaled with its
    #   before and after in the rename's own journal entry.
    # - Renaming back to a former name consumes it.
    # - The same holds for a depot.
    test "a rename keeps the previous name; renaming back consumes it", %{portfolio: portfolio} do
      giro = cash!(portfolio, "Giro")

      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})
      assert main.former_names == ["Giro"]

      [entry | _] = Journal.list_entries(resource_type: "cash_account", resource_id: "#{giro.id}")
      assert entry.operation == :update
      assert entry.before["name"] == "Giro"
      assert entry.after["name"] == "Main account"
      assert entry.after["former_names"] == ["Giro"]

      {:ok, household} = Portfolios.update_cash_account(agent(), main, %{name: "Household"})
      assert household.former_names == ["Giro", "Main account"]

      {:ok, back} = Portfolios.update_cash_account(agent(), household, %{name: "Giro"})
      assert back.former_names == ["Main account", "Household"]

      depot = depot!(portfolio, "Depot", giro)
      {:ok, depot} = Portfolios.update_securities_account(agent(), depot, %{name: "Broker depot"})
      assert depot.former_names == ["Depot"]

      {:ok, depot} = Portfolios.update_securities_account(agent(), depot, %{notes: "one broker"})
      assert depot.former_names == ["Depot"]
    end

    # User story:
    # As the operator with two accounts of one name from before the guard,
    # I want renaming one of them to leave the name with the other,
    # so that the rename ends the ambiguity instead of moving it.
    #
    # Acceptance criteria:
    # - The previous name is not recorded while another account of the kind
    #   in the portfolio still carries it as its live name.
    test "a previous name another live account carries is not kept", %{portfolio: portfolio} do
      a = legacy_cash!(portfolio, "Giro")
      b = legacy_cash!(portfolio, "Giro")

      {:ok, renamed} = Portfolios.update_cash_account(agent(), a, %{name: "Main account"})
      assert renamed.former_names == []
      assert reload(b).name == "Giro"
    end

    # User story:
    # As the owner reading the audit journal after an agent renamed an
    # account from a copy it had loaded earlier,
    # I want the rename's entry to start from the account as it was stored,
    # so that a former-name change someone else made in between is not
    # credited to the rename.
    #
    # Acceptance criteria:
    # - The rename's before-image carries the stored former names, not the
    #   caller's copy; its after-image the names the rename rule left.
    # - The same holds for a depot.
    test "a rename journals the stored row as its before-image", %{portfolio: portfolio} do
      giro = cash!(portfolio, "Giro")
      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})
      stale = reload(main)
      {:ok, _} = AccountNames.remove_former_name(agent(), main, "Giro")

      {:ok, primary} = Portfolios.update_cash_account(agent(), stale, %{name: "Primary"})
      assert primary.former_names == ["Main account"]

      [entry | _] = Journal.list_entries(resource_type: "cash_account", resource_id: "#{giro.id}")
      assert entry.before["name"] == "Main account"
      assert entry.before["former_names"] == []
      assert entry.after["former_names"] == ["Main account"]

      depot = depot!(portfolio, "Depot", giro)
      {:ok, renamed} = Portfolios.update_securities_account(agent(), depot, %{name: "Broker"})
      stale_depot = reload(renamed)
      {:ok, _} = AccountNames.remove_former_name(agent(), renamed, "Depot")

      {:ok, _} = Portfolios.update_securities_account(agent(), stale_depot, %{name: "Main depot"})

      [entry | _] =
        Journal.list_entries(resource_type: "securities_account", resource_id: "#{depot.id}")

      assert entry.before["former_names"] == []
      assert entry.after["former_names"] == ["Broker"]
    end
  end

  describe "the name guard (§4)" do
    # User story:
    # As the operator whose imports route by name,
    # I want no writer to give an account a name that already routes an
    # import elsewhere,
    # so that a new account can never re-route an old export and double its
    # history.
    #
    # Acceptance criteria:
    # - A create whose name is another account's live name, or a former name,
    #   of the same kind in the portfolio answers a field error on name and
    #   writes nothing.
    # - A rename to another account's live or former name answers the same.
    # - Another portfolio and the other kind are not checked against.
    test "a new live name may equal neither a live nor a former name of the kind", %{
      portfolio: portfolio
    } do
      giro = cash!(portfolio, "Giro")
      savings = cash!(portfolio, "Savings")

      assert {:error, changeset} = create_cash(portfolio, "Giro")

      assert %{name: ["is already the name of cash account ##{giro.id} in this portfolio"]} ==
               errors_on(changeset)

      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})

      assert {:error, changeset} = create_cash(portfolio, "Giro")

      # #965: the holder by its kind and id; its stored name travels as data.
      assert %{name: [message]} = errors_on(changeset)
      assert message =~ "is a former name of cash account ##{main.id}: "
      assert message =~ "an import naming it books there"
      assert {_message, opts} = changeset.errors[:name]
      assert opts[:holder_name] == "Main account"

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), savings, %{name: "Giro"})

      assert %{name: [_former]} = errors_on(changeset)

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), savings, %{name: "Main account"})

      assert %{name: ["is already the name of cash account #" <> _]} = errors_on(changeset)

      assert reload(savings).name == "Savings"
      assert Portfolios.count_cash_accounts() == 2

      # Taking back its own former name is a rename back, not a conflict.
      assert {:ok, %{name: "Giro", former_names: ["Main account"]}} =
               Portfolios.update_cash_account(agent(), main, %{name: "Giro"})

      # The other kind and another portfolio are other scopes.
      assert {:ok, _depot} = create_depot(portfolio, "Savings", savings)

      {:ok, other} =
        Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Other", base_currency_code: "EUR"})

      assert {:ok, _cash} = create_cash(other, "Savings")
    end

    test "the guard holds for depots too", %{portfolio: portfolio} do
      cash = cash!(portfolio, "Giro")
      depot = depot!(portfolio, "Depot", cash)
      other = depot!(portfolio, "Second depot", cash)

      assert {:error, changeset} = create_depot(portfolio, "Depot", cash)

      assert %{name: ["is already the name of securities account ##{depot.id} in this portfolio"]} ==
               errors_on(changeset)

      {:ok, _renamed} = Portfolios.update_securities_account(agent(), depot, %{name: "Broker"})

      assert {:error, changeset} =
               Portfolios.update_securities_account(agent(), other, %{name: "Depot"})

      assert %{name: [message]} = errors_on(changeset)
      assert message =~ "is a former name of securities account ##{depot.id}: "
      assert {_message, opts} = changeset.errors[:name]
      assert opts[:holder_name] == "Broker"
    end

    # User story:
    # As the maintainer moving an unreferenced account to another portfolio,
    # I want its live and former names held against that portfolio's
    # accounts,
    # so that a move cannot carry a name into a portfolio where it already
    # routes an import elsewhere.
    #
    # Acceptance criteria:
    # - A live name another account of the kind carries there refuses on name.
    # - A former name another account carries there, live or former, refuses
    #   on former_names.
    test "a move to another portfolio is held against that portfolio's names", %{
      portfolio: portfolio
    } do
      {:ok, other} =
        Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Other", base_currency_code: "EUR"})

      _there = cash!(other, "Giro")
      _also_there = cash!(other, "Savings")

      mover = cash!(portfolio, "Savings")

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), mover, %{portfolio_id: other.id})

      assert %{name: ["is already the name of cash account #" <> _]} = errors_on(changeset)

      giro = cash!(portfolio, "Giro")
      {:ok, renamed} = Portfolios.update_cash_account(agent(), giro, %{name: "Household"})

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), renamed, %{portfolio_id: other.id})

      # #965: the name itself travels as data, not inside the sentence.
      assert %{former_names: [message]} = errors_on(changeset)
      assert message =~ "include the name of cash account #"
      assert {_message, opts} = changeset.errors[:former_names]
      assert opts[:former_name] == "Giro"

      # A former name another account there carries as a former name.
      {:ok, bank_there} =
        Portfolios.update_cash_account(agent(), cash!(other, "Bank"), %{name: "Bank (new)"})

      {:ok, bank_here} =
        Portfolios.update_cash_account(agent(), cash!(portfolio, "Bank"), %{name: "Bank (old)"})

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), bank_here, %{portfolio_id: other.id})

      assert %{former_names: [message]} = errors_on(changeset)

      assert message ==
               "include a former name of cash account ##{bank_there.id} in this portfolio"

      assert {_message, opts} = changeset.errors[:former_names]
      assert opts[:former_name] == "Bank"

      assert reload(bank_here).portfolio_id == portfolio.id
    end

    # User story:
    # As the operator with duplicate names from before the guard,
    # I want those accounts to stay editable,
    # so that the guard refuses new duplicates without locking old ones.
    #
    # Acceptance criteria:
    # - An update that leaves the name alone is not checked.
    test "an existing duplicate is not migrated, and stays editable", %{portfolio: portfolio} do
      a = legacy_cash!(portfolio, "Giro")
      _b = legacy_cash!(portfolio, "Giro")

      assert {:ok, %{notes: "kept"}} =
               Portfolios.update_cash_account(agent(), a, %{notes: "kept"})
    end

    # User story (closing-act finding EH-5):
    # As the operator whose agent names accounts over the API,
    # I want a name stored the way the rename dialog and the importer read
    # it — without leading or trailing spaces —
    # so that two accounts whose names look identical on every page cannot
    # both exist, and an import naming the account finds it.
    #
    # Acceptance criteria:
    # - A create or a rename stores the name trimmed, for both kinds.
    # - A name that differs from a live name only by surrounding spaces is
    #   that name: the guard refuses it.
    # - A rename to the stored name plus spaces changes nothing.
    test "a name is stored trimmed, and spaces do not make it another name", %{
      portfolio: portfolio
    } do
      giro = cash!(portfolio, "Tagesgeld ")
      assert giro.name == "Tagesgeld"

      assert {:error, changeset} = create_cash(portfolio, "Tagesgeld")

      assert %{name: ["is already the name of cash account ##{giro.id} in this portfolio"]} ==
               errors_on(changeset)

      assert {:ok, %{name: "Tagesgeld", former_names: []}} =
               Portfolios.update_cash_account(agent(), giro, %{name: "  Tagesgeld  "})

      savings = cash!(portfolio, "Savings")

      assert {:error, changeset} =
               Portfolios.update_cash_account(agent(), savings, %{name: " Tagesgeld"})

      assert %{name: ["is already the name of cash account #" <> _]} = errors_on(changeset)

      depot = depot!(portfolio, " Broker depot ", giro)
      assert depot.name == "Broker depot"
      assert {:error, _changeset} = create_depot(portfolio, "Broker depot", giro)
    end

    test "the guard runs under the portfolio's account-identity advisory lock", %{
      portfolio: portfolio
    } do
      Repo.transaction(fn ->
        {:ok, _cash} = create_cash(portfolio, "Giro")

        # pg_advisory_xact_lock(int, int) shows as classid, objid, objsubid 2.
        assert Repo.one(
                 from(l in "pg_locks",
                   where:
                     l.locktype == "advisory" and l.pid == fragment("pg_backend_pid()") and
                       fragment("?::bigint", l.classid) == ^AccountNames.lock_key() and
                       fragment("?::bigint", l.objid) ==
                         ^AccountNames.lock_portfolio_key(portfolio.id) and
                       l.objsubid == 2,
                   select: count()
                 )
               ) == 1
      end)
    end
  end

  describe "resolution: exact live name, then former name (§4)" do
    # User story:
    # As the importer resolving a Portfolio Performance account name,
    # I want one resolution for the preview's prefill and the apply,
    # so that the two never disagree, and an ambiguous name resolves to
    # nothing instead of the last account read.
    #
    # Acceptance criteria:
    # - An exact live name resolves to its account (tier live), then a former
    #   name (tier former), otherwise to none.
    # - Two live accounts of one name resolve ambiguous, naming both.
    # - The resolution is scoped to the kind and the portfolio.
    test "live first, then former, and an ambiguous tier resolves to nothing", %{
      portfolio: portfolio
    } do
      giro = cash!(portfolio, "Giro")
      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})
      a = legacy_cash!(portfolio, "Shared")
      b = legacy_cash!(portfolio, "Shared")
      depot = depot!(portfolio, "Depot", main)

      index = AccountNames.index(CashAccount, portfolio.id)

      assert AccountNames.resolve(index, "Main account") == {:ok, main.id, :live}
      assert AccountNames.resolve(index, "Giro") == {:ok, main.id, :former}
      assert AccountNames.resolve(index, "Unknown") == :none
      assert AccountNames.resolve(index, "Shared") == {:ambiguous, :live, Enum.sort([a.id, b.id])}
      assert AccountNames.resolve(index, "Depot") == :none

      depots = AccountNames.index(SecuritiesAccount, portfolio.id)
      assert AccountNames.resolve(depots, "Depot") == {:ok, depot.id, :live}
      assert AccountNames.resolve(depots, "Giro") == :none

      assert AccountNames.resolve(AccountNames.index(CashAccount, nil), "Giro") == :none
    end
  end

  describe "the remembered remap (§4)" do
    # User story:
    # As the operator mapping a Portfolio Performance name onto an account of
    # another name in the import preview,
    # I want the mapping remembered as a former name of that account,
    # so that the next import resolves the name by itself.
    #
    # Acceptance criteria:
    # - The name is appended to the account's former names, journaled under
    #   the importing actor.
    # - A name the account already carries, live or former, writes nothing.
    # - A former name of another account moves: removed there, appended here,
    #   each journaled; the outcome names the account it left.
    # - A live name of another account is not remembered and writes nothing;
    #   the outcome names that account.
    test "appends, moves, or is not offered", %{portfolio: portfolio} do
      import_actor = Actor.import_session()
      broker = cash!(portfolio, "Broker USD")
      giro = cash!(portfolio, "Giro")
      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})
      household = cash!(portfolio, "Household")

      assert AccountNames.remember_outcome(CashAccount, broker.id, "Cash USD") == :append

      assert {:ok, :appended} =
               AccountNames.remember(import_actor, CashAccount, broker.id, "Cash USD")

      assert reload(broker).former_names == ["Cash USD"]

      [entry | _] =
        Journal.list_entries(resource_type: "cash_account", resource_id: "#{broker.id}")

      assert entry.actor_type == :import_session
      assert entry.after["former_names"] == ["Cash USD"]

      assert {:ok, :already} =
               AccountNames.remember(import_actor, CashAccount, broker.id, "Cash USD")

      assert {:ok, :same_name} =
               AccountNames.remember(import_actor, CashAccount, broker.id, "Broker USD")

      assert AccountNames.remember_outcome(CashAccount, household.id, "Giro") == {:move, main.id}

      assert {:ok, {:moved, from}} =
               AccountNames.remember(import_actor, CashAccount, household.id, "Giro")

      assert from == main.id
      assert reload(main).former_names == []
      assert reload(household).former_names == ["Giro"]

      assert AccountNames.remember_outcome(CashAccount, household.id, "Broker USD") ==
               {:not_offered, broker.id}

      before = journal_count()

      assert {:ok, {:not_offered, holder}} =
               AccountNames.remember(import_actor, CashAccount, household.id, "Broker USD")

      assert holder == broker.id
      assert reload(household).former_names == ["Giro"]
      assert journal_count() == before
    end
  end

  describe "the row lock of a former-name write (§4, review round)" do
    # User story:
    # As the operator booking onto an account while an import remembers a
    # name on it,
    # I want the import's lock on the account to leave bookings alone,
    # so that a booking over the API does not wait for the whole import.
    #
    # Acceptance criteria:
    # - Remembering and removing a former name read the account FOR NO KEY
    #   UPDATE — which a foreign-key check's KEY SHARE does not wait on —
    #   never FOR UPDATE; the advisory lock already serializes name writers.
    test "remember and removal lock the row FOR NO KEY UPDATE", %{portfolio: portfolio} do
      broker = cash!(portfolio, "Broker USD")

      queries =
        capture_queries(fn ->
          {:ok, :appended} =
            AccountNames.remember(Actor.import_session(), CashAccount, broker.id, "Cash USD")

          {:ok, _} = AccountNames.remove_former_name(agent(), reload(broker), "Cash USD")
        end)

      row_reads = Enum.filter(queries, &(&1 =~ ~r/FROM "cash_accounts".*FOR (NO KEY )?UPDATE/s))

      # Each write reads the row under its lock, and the journal re-reads it
      # for the before-image under the same mode (E25 S6, F49).
      assert length(row_reads) >= 2
      assert Enum.all?(row_reads, &(&1 =~ "FOR NO KEY UPDATE"))
    end
  end

  describe "what a rename dialog reads before it writes (§4, L5a)" do
    # User story:
    # As the operator about to rename an account,
    # I want to be told whether its current name stays a former name, and
    # which account a refused name belongs to,
    # so that the dialog says what the rename rule and the guard will do.
    #
    # Acceptance criteria:
    # - previous_name_outcome/1 answers :kept, or {:not_kept, holder} while
    #   another account of the kind in the portfolio carries the name live.
    # - conflict/4 answers nil for a free name, {:live, holder} or
    #   {:former, holder} for a name another account answers to, never the
    #   account's own names. A name the text rule refuses is not looked up:
    #   the write answers it (K13).
    test "answers the rename rule's case and the guard's holder", %{portfolio: portfolio} do
      giro = cash!(portfolio, "Giro")
      assert AccountNames.previous_name_outcome(giro) == :kept

      twin = legacy_cash!(portfolio, "Giro")

      assert AccountNames.previous_name_outcome(giro) ==
               {:not_kept, %{id: twin.id, name: "Giro"}}

      {:ok, main} =
        Portfolios.update_cash_account(agent(), cash!(portfolio, "Old"), %{name: "Main"})

      for name <- ["Free", "Free\u0000"],
          do: assert(AccountNames.conflict(CashAccount, portfolio.id, name, giro.id) == nil)

      assert AccountNames.conflict(CashAccount, portfolio.id, "Old", giro.id) ==
               {:former, %{id: main.id, name: "Main"}}

      assert AccountNames.conflict(CashAccount, portfolio.id, "Main", giro.id) ==
               {:live, %{id: main.id, name: "Main"}}

      assert AccountNames.conflict(CashAccount, portfolio.id, "Old", main.id) == nil
    end
  end

  describe "removing a former name (§4)" do
    # User story:
    # As the operator who no longer wants an old name routed to an account,
    # I want to remove it from the account's former names,
    # so that an import naming it creates a new account again.
    #
    # Acceptance criteria:
    # - The name leaves former_names, journaled with before and after.
    # - A name the account does not carry answers :not_a_former_name.
    test "removes one former name, journaled", %{portfolio: portfolio} do
      giro = cash!(portfolio, "Giro")
      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})

      assert {:ok, %CashAccount{former_names: []}} =
               Portfolios.remove_cash_account_former_name(agent(), main, "Giro")

      [entry | _] = Journal.list_entries(resource_type: "cash_account", resource_id: "#{main.id}")
      assert entry.before["former_names"] == ["Giro"]
      assert entry.after["former_names"] == []
      assert entry.actor_type == :api_token_rw

      assert {:error, :not_a_former_name} =
               Portfolios.remove_cash_account_former_name(agent(), main, "Giro")

      depot = depot!(portfolio, "Depot", main)
      {:ok, depot} = Portfolios.update_securities_account(agent(), depot, %{name: "Broker"})

      assert {:ok, %SecuritiesAccount{former_names: []}} =
               Portfolios.remove_securities_account_former_name(agent(), depot, "Depot")
    end

    # User story (E25 S7 review round, S7E-6):
    # As the agent removing a former name stored before invisible characters
    # were refused,
    # I want the removal to take the name the way the MCP companion hands it to
    # me — each invisible character spelled [U+XXXX] —
    # so that a legacy name I can read is a name I can remove.
    #
    # Acceptance criteria:
    # - The stored former name whose escaped spelling is the name given is
    #   removed, for a cash account and a depot, journaled like any removal.
    # - A former name stored with those very letters is matched as written
    #   first; a name matching neither is no former name.
    test "a legacy former name is removed by its escaped spelling", %{portfolio: portfolio} do
      cash = cash!(portfolio, "Main account")
      {:ok, depot} = create_depot(portfolio, "Broker depot", cash)
      hidden = "Giro\u200B"
      cash = StoredRows.overwrite!(cash, former_names: [hidden, "Giro[U+200B]"])
      depot = StoredRows.overwrite!(depot, former_names: ["Depot\u202E"])

      remove = &Portfolios.remove_cash_account_former_name(agent(), cash, &1)

      assert {:error, :not_a_former_name} = remove.("Giro[U+200C]")
      assert {:ok, %CashAccount{former_names: [^hidden]}} = remove.("Giro[U+200B]")
      assert {:ok, %CashAccount{former_names: []}} = remove.("Giro[U+200B]")

      [entry | _] = Journal.list_entries(resource_type: "cash_account", resource_id: "#{cash.id}")
      assert {entry.before["former_names"], entry.after["former_names"]} == {[hidden], []}

      assert {:ok, %SecuritiesAccount{former_names: []}} =
               Portfolios.remove_securities_account_former_name(agent(), depot, "Depot[U+202E]")
    end
  end

  describe "an account gone under a former-name write (§4, E25 S6 F49)" do
    # User story:
    # As the importer remembering a name, or the operator removing one, on an
    # account another writer deleted,
    # I want a not-found answer, never a server error,
    # so that the import reports the account as gone and the page reloads.
    #
    # Acceptance criteria:
    # - The outcome read and the remember of an account that does not exist
    #   answer :not_found; the remember writes nothing.
    # - An account deleted between the write's read of its portfolio and its
    #   row lock answers {:error, :not_found}, and the write journals nothing.
    test "a missing account answers not_found", %{portfolio: portfolio} do
      gone = cash!(portfolio, "Gone")
      {:ok, _} = Portfolios.delete_cash_account(agent(), gone)
      before = journal_count()

      assert AccountNames.remember_outcome(CashAccount, gone.id, "Old name") == :not_found

      assert {:error, :not_found} =
               AccountNames.remember(Actor.import_session(), CashAccount, gone.id, "Old name")

      assert journal_count() == before
    end

    test "an account deleted between the read and the lock answers not_found", %{
      portfolio: portfolio
    } do
      giro = cash!(portfolio, "Giro")
      {:ok, main} = Portfolios.update_cash_account(agent(), giro, %{name: "Main account"})
      before = journal_count()

      portfolio_read? = fn
        %{source: "cash_accounts", query: query} -> not (query =~ "FOR")
        _metadata -> false
      end

      # The delete runs inside the removal's transaction here, so it is
      # rolled back with the removal's refusal (`Portfolixir.Interleave`).
      assert {{:error, :not_found}, {:ok, %CashAccount{}}} =
               Interleave.run(
                 portfolio_read?,
                 fn -> Portfolios.delete_cash_account(agent(), main) end,
                 fn -> Portfolios.remove_cash_account_former_name(agent(), main, "Giro") end
               )

      assert journal_count() == before
    end
  end

  describe "the names a merge appends (§4, §7 step 7)" do
    # User story:
    # As the operator merging an account whose name another live account of
    # the portfolio also carries (a duplicate from before the guard),
    # I want the merge to leave that name where it is, and say so,
    # so that an import naming it keeps booking to the account that carries
    # it.
    #
    # Acceptance criteria:
    # - The source's live name, held live by a third account, is not
    #   appended; it is answered as not kept, held by that account, as its
    #   live name.
    # - A name held as a former name by a third account is answered as not
    #   kept, as a former name; a free one is appended.
    test "a name a third account carries is not kept, and says how", %{portfolio: portfolio} do
      source = legacy_cash!(portfolio, "Giro")
      third = legacy_cash!(portfolio, "Giro")
      target = cash!(portfolio, "Main account")

      {:ok, holder} =
        Portfolios.update_cash_account(agent(), cash!(portfolio, "Tagesgeld"), %{name: "Savings"})

      source =
        source
        |> CashAccount.former_names_changeset(["Tagesgeld", "Reserve"])
        |> then(&Multi.update(Multi.new(), :account, &1))
        |> Journal.record(Actor.owner_ui(),
          resource_type: "cash_account",
          operation: :update,
          source: :account,
          before: source
        )
        |> Repo.transaction()
        |> then(fn {:ok, %{account: account}} -> account end)

      assert AccountNames.merge_names(source, target) ==
               {["Reserve"],
                [
                  %{name: "Giro", held_by: third.id, as: :live},
                  %{name: "Tagesgeld", held_by: holder.id, as: :former}
                ]}
    end
  end

  # --- helpers -------------------------------------------------------------

  defp create_cash(portfolio, name) do
    Portfolios.create_cash_account(agent(), %{
      portfolio_id: portfolio.id,
      name: name,
      currency_code: "EUR"
    })
  end

  defp cash!(portfolio, name) do
    {:ok, cash} = create_cash(portfolio, name)
    cash
  end

  defp create_depot(portfolio, name, cash) do
    Portfolios.create_securities_account(agent(), %{
      portfolio_id: portfolio.id,
      cash_account_id: cash.id,
      name: name
    })
  end

  defp depot!(portfolio, name, cash) do
    {:ok, depot} = create_depot(portfolio, name, cash)
    depot
  end

  # A duplicate name from before the guard: inserted the way the old writer
  # did, journaled, without the changeset's guard.
  defp legacy_cash!(portfolio, name) do
    {:ok, %{account: account}} =
      Multi.new()
      |> Multi.insert(
        :account,
        Ecto.Changeset.change(%CashAccount{}, %{
          portfolio_id: portfolio.id,
          name: name,
          currency_code: "EUR"
        })
      )
      |> Journal.record(Actor.owner_ui(),
        resource_type: "cash_account",
        operation: :create,
        source: :account
      )
      |> Repo.transaction()

    account
  end

  defp reload(%schema{id: id}), do: Repo.get!(schema, id)

  defp journal_count, do: Repo.aggregate(Portfolixir.Journal.Entry, :count, :id)

  defp capture_queries(fun) do
    test_pid = self()
    handler = "account-names-lock-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, %{query: query}, _config ->
          if self() == test_pid, do: send(test_pid, {:query, query})
        end,
        nil
      )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end

    collect_queries([])
  end

  defp collect_queries(acc) do
    receive do
      {:query, query} -> collect_queries([query | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # User story (#1192, Sprint 21 β5):
  # As the maintainer reading the account-name guard,
  # I want the two name-error helpers that no caller reaches to be gone,
  # so that the guard's public surface is what the forms and the API call,
  # and no message is kept working for a caller that never came.
  #
  # Acceptance criteria:
  # - Portfolios.securities_account_name_error/2 and
  #   AccountNames.name_error/3 are no longer exported; the guard's own
  #   read, AccountNames.conflict/4, stays.
  test "the name-error helpers without a caller are gone" do
    # function_exported?/3 is false for a module not loaded yet (#936).
    Code.ensure_loaded!(Portfolios)
    Code.ensure_loaded!(AccountNames)

    refute function_exported?(Portfolios, :securities_account_name_error, 2)
    refute function_exported?(AccountNames, :name_error, 3)
    assert function_exported?(AccountNames, :conflict, 4)
  end
end
