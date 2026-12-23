defmodule Portfolixir.Imports.ReimportContractTest do
  # ADR-0050 §2–§6 and the §16 invariants of its importer half (L2, #884;
  # risk-tier: import idempotency, ADR-0036). Each describe block names the
  # invariant it pins. Written before the applier changed, so each shows red
  # against the resolve-then-hash order, the up-front account creation, the
  # whole-import rollback on an internal transfer and the unscoped in-run key.
  #
  # The exports are synthetic Portfolio Performance JSON; every name, amount
  # and identifier is invented.
  #
  # async: false — the applier's after-commit enrichment runs in a task that
  # needs the shared sandbox connection.
  use Portfolixir.DataCase, async: false

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios

  @fund %{
    "name" => "Example Fund",
    "isin" => "DE000EXMPL17",
    "wkn" => "EXF001",
    "currency" => "EUR"
  }

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Import target",
        base_currency_code: "EUR"
      })

    %{portfolio: portfolio}
  end

  describe "a held or retired hash triggers no resolution, creation or insert (§3, §16 inv 2 and 3)" do
    # User story:
    # As the operator re-importing an export I already imported,
    # I want every row the database already holds to be recognised before
    # anything is resolved or created,
    # so that a re-import after a rename, a deleted account or a changed
    # security creates nothing and books nothing.
    #
    # Acceptance criteria:
    # - A byte-identical re-import whose mapping says "create" for every
    #   account creates no cash account, no depot, no security and no
    #   transaction; every row is reported as a duplicate with layer `hash`.
    # - The result counts the already-imported rows per layer.
    # - A bucket tag given with such an import creates no bucket.
    test "a byte-identical re-import creates nothing, even where the mapping says create" do
      preview = parse!(household())

      assert {:ok, %Result{created_transactions: 4}} =
               Imports.apply(preview, create_everything(preview))

      counts = counts()

      assert {:ok, %Result{} = again} =
               Imports.apply(parse!(household()), create_everything(preview, "PP Import"))

      assert again.created_transactions == 0
      assert again.created_cash_accounts == 0
      assert again.created_securities_accounts == 0
      assert again.created_securities == 0
      assert again.created_cash_account_ids == []
      assert again.created_securities_account_ids == []
      assert counts() == counts
      assert Buckets.list_buckets() == []

      assert again.already_imported == %{hash: 4, retired: 0, economics: 0}

      assert Enum.map(again.duplicate_entries, &{&1.row, &1.layer}) ==
               Enum.map(1..4, &{&1, :hash})
    end

    # User story:
    # As the operator whose export names a security the catalog can no
    # longer resolve on its own,
    # I want the rows I already imported to be skipped before the identity
    # ladder runs,
    # so that an ambiguity or a changed identity that arose since the first
    # import neither blocks the re-import nor creates a duplicate security.
    #
    # Acceptance criteria:
    # - With the security's identifiers changed so that the ladder would create
    #   a new one, a re-import creates no security.
    # - With two other securities sharing the file's WKN, a re-import reports
    #   no unresolved entry and no divergence from an empty approved baseline.
    test "a hash hit never reaches the security ladder" do
      ref = Map.delete(@fund, "isin")
      rows = [purchase(1, security: ref)]
      preview = parse!(rows)

      assert {:ok, %Result{created_transactions: 1, created_securities: 1}} =
               Imports.apply(preview, create_everything(preview))

      [imported] = Catalog.list_securities()

      {:ok, _} =
        Catalog.update_security(Actor.owner_ui(), imported, %{name: "Renamed", wkn: "EXF999"})

      assert {:ok, %Result{} = changed} = Imports.apply(parse!(rows), prefilled_mapping(preview))

      assert changed.created_securities == 0
      assert changed.created_transactions == 0
      assert changed.resolved_security_ids == []
      assert [%{row: 1, layer: :hash}] = changed.duplicate_entries
      assert Catalog.count_securities() == 1

      _twin_a = security!(%{name: "Twin A", wkn: "EXF001"})
      _twin_b = security!(%{name: "Twin B", wkn: "EXF001"})

      assert {:ok, %Result{} = ambiguous} =
               Imports.apply(
                 parse!(rows),
                 Map.put(prefilled_mapping(preview), :approved_resolutions, %{})
               )

      assert ambiguous.unresolved_entries == []
      assert ambiguous.created_securities == 0
      assert [%{row: 1, layer: :hash}] = ambiguous.duplicate_entries
      assert Catalog.count_securities() == 3
    end

    # User story:
    # As the operator who merged an obsolete account into its successor,
    # I want a row the merge removed to be recognised by its retired hash,
    # so that re-importing the export that still names the obsolete account
    # neither re-creates that account nor books the row, and never fails.
    #
    # Acceptance criteria:
    # - A re-import whose only row carries a retired hash reports it as a
    #   duplicate with layer `retired`, and creates no account for its names.
    # - The result counts it under `retired`.
    test "a retired hash is a reported skip that creates no zombie account", %{
      portfolio: portfolio
    } do
      rows = [transfer(1, "Savings (old)", "Savings", "250.00")]
      preview = parse!(rows)

      assert {:ok, %Result{created_transactions: 1}} =
               Imports.apply(preview, create_everything(preview))

      # What a merge of "Savings (old)" into "Savings" leaves behind (§5, §7
      # step 2, §11): the internal transfer deleted with its hash retired, and
      # the emptied source deleted.
      [transfer] = Repo.all(from(t in Transaction, where: t.type == "cash_transfer"))
      old = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Savings (old)"))
      retire_as_merge!(portfolio, transfer, old.id)
      {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), old)

      preview = parse!(rows)
      assert {:ok, %Result{} = result} = Imports.apply(preview, prefilled_mapping(preview))

      assert result.created_transactions == 0
      assert result.created_cash_accounts == 0
      assert [%{row: 1, layer: :retired}] = result.duplicate_entries
      assert result.already_imported == %{hash: 0, retired: 1, economics: 0}
      assert Enum.map(Portfolios.list_cash_accounts(), & &1.name) == ["Savings"]
      refute Repo.exists?(from(t in Transaction, where: t.import_hash == ^transfer.import_hash))
    end
  end

  describe "preview decisions run from the mapping at apply start (§3, §16 inv 2)" do
    # User story:
    # As the operator who remaps a security in the preview and records the
    # file's ISIN as an ISIN change,
    # I want that decision to take effect even when every row of that
    # security is already imported,
    # so that the change I confirmed is not silently dropped by the
    # duplicate check.
    #
    # Acceptance criteria:
    # - A re-import whose rows are all hash hits still records the ISIN change
    #   the mapping asks for, and reports the override.
    test "an ISIN-change override takes effect when all its rows are hash hits" do
      existing = security!(%{name: "Example Fund", isin: "DE000OLD0006"})
      new_identity = Map.put(@fund, "isin", "DE000NEW0003")

      rows = [
        purchase(1, security: new_identity),
        purchase(2, security: new_identity, date: "2025-01-17")
      ]

      preview = parse!(rows)
      key = security_key(preview)

      # The first import remapped the rows without recording the change.
      assert {:ok, %Result{created_transactions: 2}} =
               Imports.apply(
                 preview,
                 preview
                 |> create_everything()
                 |> Map.put(:security_mappings, %{key => {:existing, existing.id}})
               )

      assert {:ok, %Result{} = result} =
               Imports.apply(
                 parse!(rows),
                 preview
                 |> prefilled_mapping()
                 |> Map.put(:security_mappings, %{
                   key => {:existing, existing.id, :record_isin_change}
                 })
               )

      assert result.created_transactions == 0
      assert result.already_imported == %{hash: 2, retired: 0, economics: 0}

      assert [%{security_id: id, recorded_isin_change: true}] = result.security_overrides
      assert id == existing.id

      updated = Catalog.get_security!(existing.id)
      assert updated.isin == "DE000NEW0003"
      assert [%{former_isin: "DE000OLD0006"}] = Catalog.list_identifier_aliases(updated)
    end
  end

  describe "accounts are created with their first inserted row (§4, §16 inv 3)" do
    # User story:
    # As the operator importing a file that names a new account beside ones I
    # already imported,
    # I want exactly the accounts that receive a new booking to be created and
    # tagged,
    # so that a "create" choice whose rows are all skipped leaves no empty
    # account and no stray tag behind.
    #
    # Acceptance criteria:
    # - Of three create-mapped names, only the one with a new row is created,
    #   once, and only it carries the import's bucket tag.
    # - A create-mapped account or depot whose rows are all skipped (already
    #   imported, unimportable, or an internal transfer) is not created.
    test "only the account with a new row is created, and only it is tagged" do
      preview = parse!(household())
      assert {:ok, _} = Imports.apply(preview, create_everything(preview))

      grown =
        parse!(
          household() ++
            [
              deposit(5, "Holiday", "300.00", "2025-04-01"),
              tax(6, "Ghost", "0.00"),
              transfer(7, "Echo", "Echo", "10.00")
            ]
        )

      assert {:ok, %Result{} = result} = Imports.apply(grown, create_everything(grown, "Tag"))

      assert result.created_transactions == 1
      assert result.created_cash_accounts == 1
      assert result.created_securities_accounts == 0

      names = Enum.map(Portfolios.list_cash_accounts(), & &1.name)
      assert Enum.sort(names) == ["Giro", "Holiday", "Savings"]
      assert Enum.map(Portfolios.list_securities_accounts(), & &1.name) == ["Depot"]

      [bucket] = Buckets.list_buckets()
      holiday = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Holiday"))
      assert result.created_cash_account_ids == [holiday.id]
      assert Buckets.cash_account_bucket_ids(holiday.id) == [bucket.id]

      for account <- Portfolios.list_cash_accounts(), account.id != holiday.id do
        assert Buckets.cash_account_bucket_ids(account.id) == []
      end

      for depot <- Portfolios.list_securities_accounts() do
        assert Buckets.depot_default_bucket_ids(depot.id) == []
      end
    end

    test "a create-mapped depot is created with its first inserted row, and its cash with it" do
      preview = parse!([purchase(1)])
      params = create_everything(preview, "Tag")

      assert {:ok, %Result{} = result} = Imports.apply(preview, params)

      assert result.created_cash_accounts == 1
      assert result.created_securities_accounts == 1

      assert [%{name: "Depot", cash_account: %{name: "Giro"}}] =
               Portfolios.list_securities_accounts()
    end
  end

  describe "an internal transfer is skipped and reported (§5, §16 inv 7)" do
    # User story:
    # As the operator whose two Portfolio Performance accounts both map onto
    # one Portfolixir account,
    # I want a transfer between them skipped and listed,
    # so that one void row never rolls back the whole import, today or at any
    # later re-import of the same export.
    #
    # Acceptance criteria:
    # - A cash transfer whose legs map to one account is not inserted and is
    #   listed in `internal_transfers` with its row, kind, date, amount and
    #   both file names; the other rows import.
    # - The same holds for a security transfer between two file depots mapped
    #   onto one depot.
    # - A re-import skips it again, still without an error.
    test "a cash transfer whose legs map to one account is listed, never booked", %{
      portfolio: portfolio
    } do
      main = cash!(portfolio, "Main account")

      rows = [
        deposit(1, "Giro", "100.00", "2025-01-02"),
        transfer(2, "Giro", "Tagesgeld", "40.00")
      ]

      params = %{
        cash_accounts: %{"Giro" => {:existing, main.id}, "Tagesgeld" => {:existing, main.id}},
        depots: %{}
      }

      assert {:ok, %Result{} = result} = Imports.apply(parse!(rows), params)

      assert result.created_transactions == 1
      assert result.skipped_duplicates == 0

      assert [
               %{
                 row: 2,
                 kind: "cash_transfer",
                 date: ~D[2025-02-01],
                 gross_amount: amount,
                 currency_code: "EUR",
                 pp_name: "Giro",
                 pp_counter_name: "Tagesgeld"
               }
             ] = result.internal_transfers

      assert Decimal.equal?(amount, Decimal.new("40.00"))
      refute Repo.exists?(from(t in Transaction, where: t.type == "cash_transfer"))

      assert {:ok, %Result{} = again} = Imports.apply(parse!(rows), params)
      assert again.created_transactions == 0
      assert [%{row: 2}] = again.internal_transfers
    end

    test "a security transfer between two file depots mapped onto one depot is listed", %{
      portfolio: portfolio
    } do
      main = cash!(portfolio, "Main account")

      {:ok, depot} =
        Portfolios.create_securities_account(Actor.owner_ui(), %{
          portfolio_id: portfolio.id,
          cash_account_id: main.id,
          name: "Broker depot"
        })

      rows = [
        purchase(1, account: "Giro", portfolio: "Depot 1"),
        security_transfer(2, "Depot 1", "Depot 2", "3")
      ]

      params = %{
        cash_accounts: %{"Giro" => {:existing, main.id}},
        depots: %{
          "Depot 1" => %{target: {:existing, depot.id}, cash: {:existing, main.id}},
          "Depot 2" => %{target: {:existing, depot.id}, cash: {:existing, main.id}}
        }
      }

      assert {:ok, %Result{} = result} = Imports.apply(parse!(rows), params)

      assert result.created_transactions == 1

      assert [
               %{
                 row: 2,
                 kind: "security_transfer",
                 quantity: quantity,
                 security_name: "Example Fund",
                 pp_name: "Depot 1",
                 pp_counter_name: "Depot 2"
               }
             ] = result.internal_transfers

      assert Decimal.equal?(quantity, Decimal.new("3"))
      refute Repo.exists?(from(t in Transaction, where: t.type == "security_transfer"))
    end

    test "on the name-matching path a transfer naming one account twice creates nothing", %{
      portfolio: portfolio
    } do
      rows = [transfer(1, "Echo", "Echo", "10.00"), deposit(2, "Giro", "5.00", "2025-01-03")]

      assert {:ok, %Result{} = result} =
               Imports.apply(parse!(rows), %{portfolio_id: portfolio.id})

      assert result.created_transactions == 1
      assert result.created_cash_accounts == 1
      assert [%{row: 1, pp_name: "Echo", pp_counter_name: "Echo"}] = result.internal_transfers
      assert Enum.map(Portfolios.list_cash_accounts(), & &1.name) == ["Giro"]
    end

    # The CSV path takes the same way: a transfer row whose Konto and
    # Gegenkonto are one name previews without an error, and the apply skips
    # and lists it.
    test "a CSV transfer naming one account as Konto and Gegenkonto is listed, never booked", %{
      portfolio: portfolio
    } do
      body =
        "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n" <>
          "2025-01-02 10:00:00;Einlage;;;;100,00;;;100,00;Giro;;;\n" <>
          "2025-02-01 10:00:00;Umbuchung (Ausgang);;;;40,00;;;40,00;Giro;Giro;;\n"

      {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.csv")
      assert preview.errors == []

      assert {:ok, %Result{} = result} = Imports.apply(preview, %{portfolio_id: portfolio.id})

      assert result.created_transactions == 1

      assert [%{row: 3, kind: "cash_transfer", pp_name: "Giro", pp_counter_name: "Giro"}] =
               result.internal_transfers

      refute Repo.exists?(from(t in Transaction, where: t.type == "cash_transfer"))
    end
  end

  describe "the in-run collapse key is scoped by the file's account names (§6, §16 inv 8)" do
    # User story:
    # As the operator whose two Portfolio Performance accounts map onto one
    # Portfolixir account,
    # I want two equal same-day bookings, one from each file account, both
    # imported,
    # so that twin fees or twin savings plans are never silently merged into
    # one, while one paper listed under its old and its new ISIN still
    # collapses.
    #
    # Acceptance criteria:
    # - Two fee rows with equal amount and date from different file accounts,
    #   mapped onto one account, are both inserted and neither is collapsed.
    # - Two rows of one booking under one file account, carrying the old and
    #   the new ISIN of one security, collapse to one insert, reported.
    test "twin rows from different file accounts are both inserted", %{portfolio: portfolio} do
      main = cash!(portfolio, "Main account")

      rows = [fee(1, "Broker A", "4.90"), fee(2, "Broker B", "4.90")]

      params = %{
        cash_accounts: %{"Broker A" => {:existing, main.id}, "Broker B" => {:existing, main.id}},
        depots: %{}
      }

      assert {:ok, %Result{} = result} = Imports.apply(parse!(rows), params)

      assert result.created_transactions == 2
      assert result.collapsed_duplicates == []
      assert Ledger.count_transactions() == 2
    end

    test "old and new ISIN of one booking under one account still collapse" do
      security = security!(%{name: "Example Fund", isin: "DE00000000A3"})
      {:ok, _} = Catalog.record_isin_change(Actor.owner_ui(), security, "DE00000000B1")

      rows = [
        purchase(1, security: Map.put(@fund, "isin", "DE00000000A3")),
        purchase(2, security: Map.put(@fund, "isin", "DE00000000B1"))
      ]

      preview = parse!(rows)
      assert {:ok, %Result{} = result} = Imports.apply(preview, create_everything(preview))

      assert result.created_transactions == 1
      assert [%{row: 2}] = result.collapsed_duplicates
    end
  end

  describe "the already-imported counts before the apply (§3)" do
    # User story:
    # As the operator reviewing a preview,
    # I want to know, per account and depot of the file, how many of its rows
    # are already imported and how many are new,
    # so that I can see before confirming that a "create" choice with no new
    # row will create nothing.
    #
    # Acceptance criteria:
    # - The read counts each row once in the total, by layer: `hash`,
    #   `retired`, `unimportable`, `economics`, `internal_transfer` or `new`.
    # - Per file account and depot name it counts every row naming it, on
    #   either leg.
    # - It writes nothing.
    test "counts the rows the database already holds, per layer and per name", %{
      portfolio: portfolio
    } do
      assert Imports.reimport_counts(parse!(household())).total ==
               %{
                 hash: 0,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 4
               }

      preview = parse!(household())
      assert {:ok, _} = Imports.apply(preview, create_everything(preview))

      [transfer] = Repo.all(from(t in Transaction, where: t.type == "cash_transfer"))
      retire_as_merge!(portfolio, transfer, transfer.counter_cash_account_id)

      grown =
        parse!(
          household() ++ [deposit(5, "Holiday", "300.00", "2025-04-01"), tax(6, "Giro", "0")]
        )

      before = counts()
      counts = Imports.reimport_counts(grown)
      assert counts() == before

      assert counts.total == %{
               hash: 3,
               retired: 1,
               unimportable: 1,
               economics: 0,
               internal_transfer: 0,
               held_back: 0,
               new: 1
             }

      assert counts.cash_accounts == %{
               "Giro" => %{
                 hash: 2,
                 retired: 1,
                 unimportable: 1,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 0
               },
               "Savings" => %{
                 hash: 1,
                 retired: 1,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 0
               },
               "Holiday" => %{
                 hash: 0,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 1
               }
             }

      assert counts.depots == %{
               "Depot" => %{
                 hash: 1,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 0
               }
             }
    end

    # Acceptance criteria (review round):
    # - A row repeating an earlier row of the same file exactly (the same
    #   content hash) counts `hash`, the layer that skips it at the apply
    #   once the first copy is booked; only the first copy counts `new`.
    test "a repeat of an earlier row in the same file counts as held, as the apply skips it", %{
      portfolio: portfolio
    } do
      rows = [
        deposit(1, "Giro", "40.00", "2025-07-01"),
        deposit(2, "Giro", "40.00", "2025-07-01"),
        deposit(3, "Giro", "41.00", "2025-07-01")
      ]

      counts = Imports.reimport_counts(parse!(rows), portfolio_id: portfolio.id)

      assert counts.total == %{
               hash: 1,
               retired: 0,
               unimportable: 0,
               economics: 0,
               internal_transfer: 0,
               held_back: 0,
               new: 2
             }

      assert counts.cash_accounts == %{
               "Giro" => %{
                 hash: 1,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 2
               }
             }

      assert {:ok, %Result{} = result} =
               Imports.apply(parse!(rows), %{portfolio_id: portfolio.id})

      assert result.created_transactions == 2
      assert Enum.map(result.duplicate_entries, &{&1.row, &1.layer}) == [{2, :hash}]
    end

    # User story (#923):
    # As the operator reviewing a preview that asks me to decide on a
    # security,
    # I want to know how many of that security's rows are already imported,
    # so that a decision the apply would never use does not hold the import.
    #
    # Acceptance criteria:
    # - Per security reference of the file, keyed as the resolution plan keys
    #   it, every row naming it counts on the hash layers: a held hash
    #   `hash`, a retired one `retired`, a repeat of an earlier new row of the
    #   file `hash`, and otherwise `new` or `unimportable`.
    # - Nothing else counts as imported there: a row the dry run would skip
    #   by its economics stays `new` under its security, as it is
    #   `economics` in the total.
    test "counts each security's rows on the hash layers, keyed as the resolution plan", %{
      portfolio: portfolio
    } do
      other = %{"name" => "Other Fund", "wkn" => "OTH001", "currency" => "EUR"}

      first = parse!([purchase(1), purchase(2, date: "2025-01-17")])

      assert {:ok, %Result{created_transactions: 2}} =
               Imports.apply(first, create_everything(first))

      removed = Repo.one!(from(t in Transaction, where: t.date == ^~D[2025-01-17]))
      retire_as_merge!(portfolio, removed, removed.cash_account_id)

      file =
        parse!([
          purchase(1),
          purchase(2, date: "2025-01-17"),
          # The first purchase again, in another decimal precision: no hash
          # holds it, and its economics equal the stored booking's.
          Map.put(purchase(3), "amount", num("500.000")),
          purchase(4, security: other, date: "2025-02-03"),
          purchase(5, security: other, date: "2025-02-03"),
          # A fee of 0 under the security: unimportable at the apply. (A
          # credit of 0 is a row error of the preview since ADR-0053 A5, so
          # it would be no entry to count.)
          %{
            "type" => "FEE",
            "account" => "Giro",
            "date" => "2025-03-02",
            "currency" => "EUR",
            "amount" => num("0"),
            "security" => other,
            "row" => 6
          }
        ])

      keys =
        Map.new(Imports.resolve_securities(file).resolutions, &{&1.label, &1.key})

      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)

      assert counts.total.economics == 1

      assert counts.securities == %{
               keys["Example Fund"] => %{
                 hash: 1,
                 retired: 1,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 1
               },
               keys["Other Fund"] => %{
                 hash: 1,
                 retired: 0,
                 unimportable: 1,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 1
               }
             }

      # The first pass the Imports view renders at once counts them alike.
      assert Imports.reimport_counts(file, portfolio_id: portfolio.id, dry_run: false).securities ==
               counts.securities
    end

    # Acceptance criteria (#923 review round):
    # - A row repeating an earlier row's content hash counts as a hit under
    #   its security only when that earlier row carries the same security
    #   key. The hash names a security by its ISIN, the key by every
    #   identifier, so a repeat whose first copy names the security with one
    #   identifier fewer counts `new` under its own key: the apply may skip
    #   that first copy on a later layer and then resolve the repeat.
    test "an in-file repeat is a hit under its security only after a copy under the same key", %{
      portfolio: portfolio
    } do
      isin_only = Map.delete(@fund, "wkn")

      file =
        parse!([
          purchase(1, security: isin_only),
          purchase(2, security: @fund),
          purchase(3, security: @fund)
        ])

      keys = Map.new(Imports.resolve_securities(file).resolutions, &{&1.ref.wkn, &1.key})
      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)

      assert %{hash: 2, new: 1} = counts.total

      assert counts.securities == %{
               keys[nil] => %{
                 hash: 0,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 1
               },
               keys["EXF001"] => %{
                 hash: 1,
                 retired: 0,
                 unimportable: 0,
                 economics: 0,
                 internal_transfer: 0,
                 held_back: 0,
                 new: 1
               }
             }
    end
  end

  describe "one history as CSV and as JSON books once (§2, ADR-0029 §2)" do
    # User story:
    # As the operator who imported a history as CSV and later as JSON,
    # I want the second import to find the security of the first by its name,
    # so that a purchase never books twice on a second security.
    #
    # Acceptance criteria:
    # - A purchase imported as CSV, then as JSON, and the other way round,
    #   books once on one security: for an ordinary name, a name with
    #   one-character words and a name with a space between every character,
    #   whether or not the JSON row names the ISIN.
    # - A name with one-character words is stored as the file writes it, and
    #   its legal form gives it its asset class.
    for {name, read_from_json} <- [
          {"Example Fund AG", "Example Fund AG"},
          {"V + S AG", "V + S AG"},
          {"B & L Brandt & Lund AG", "B & L Brandt & Lund AG"},
          {"V e n t i s c a S . A . A c c i o n e s", "VentiscaS.A.Acciones"}
        ],
        {identity, isin} <- [{"no ISIN", nil}, {"its ISIN", "DE000EXMPL17"}] do
      @tag security: %{"name" => name, "isin" => isin, "currency" => "EUR"}
      test "#{name}: a CSV, then a JSON naming #{identity}", %{portfolio: portfolio} = ctx do
        name = ctx.security["name"]
        assert %Result{created_transactions: 1} = apply_auto!(parse_csv!(name), portfolio)

        second = apply_auto!(parse!([purchase(1, security: ctx.security)]), portfolio)

        assert %Result{created_securities: 0, created_transactions: 0} = second
        assert [%{row: 1}] = second.duplicate_entries
        assert [%{name: ^name}] = Catalog.list_securities()
        assert Ledger.count_transactions() == 1
      end

      @tag security: %{"name" => name, "isin" => isin, "currency" => "EUR"}
      test "#{name}: a JSON naming #{identity}, then a CSV", %{portfolio: portfolio} = ctx do
        json = parse!([purchase(1, security: ctx.security)])
        assert %Result{created_transactions: 1} = apply_auto!(json, portfolio)

        assert [%{name: unquote(read_from_json), asset_class: "equity"}] =
                 Catalog.list_securities()

        second = apply_auto!(parse_csv!(ctx.security["name"]), portfolio)

        assert %Result{created_securities: 0, created_transactions: 0} = second
        assert [%{row: 2}] = second.duplicate_entries
        assert Catalog.count_securities() == 1
        assert Ledger.count_transactions() == 1
      end
    end

    # User story:
    # As the operator who renamed a security after importing its history,
    # I want the same history in the other format found by its content hash,
    # so that it books nothing a second time on a second security.
    #
    # Acceptance criteria:
    # - A row without an ISIN is found by the name the file writes, whatever
    #   the security is called by now (§3): a CSV, then the JSON, and the
    #   other way round.
    # - That holds for a name with a space between every character too, which
    #   the JSON import joins and the CSV import keeps as written.
    for name <- ["V + S AG", "V e n t i s c a S . A . A c c i o n e s"],
        {order, row} <- [{"a CSV, then a JSON", 1}, {"a JSON, then a CSV", 2}] do
      test "#{name}, renamed in between: #{order} is a hash hit", %{portfolio: portfolio} do
        csv = parse_csv!(unquote(name))

        json =
          parse!([purchase(1, security: %{"name" => unquote(name), "currency" => "EUR"})])

        {first, second} = if unquote(row) == 1, do: {csv, json}, else: {json, csv}

        assert %Result{created_transactions: 1} = apply_auto!(first, portfolio)
        [security] = Catalog.list_securities()
        {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{name: "Renamed"})

        result = apply_auto!(second, portfolio)

        assert %Result{created_securities: 0, created_transactions: 0} = result
        assert [%{row: unquote(row), layer: :hash}] = result.duplicate_entries
        assert Ledger.count_transactions() == 1
      end
    end

    # User story:
    # As the operator whose instance stored "V + S AG" as "V+SAG" from an
    # earlier JSON import,
    # I want the same export, a longer one and a CSV of it to keep finding
    # that security,
    # so that keeping names as written books nothing of mine twice.
    #
    # Acceptance criteria:
    # - The export dropped again is a hash hit on every row, the tax refund
    #   split off its sale included.
    # - A longer export books its new row on the stored security, and a
    #   re-export whose time of day moved books nothing.
    # - The preview shows the security as matched by name, and names the
    #   file's name beside the stored one, which stays.
    test "a security stored under its joined name keeps being found", %{portfolio: portfolio} do
      ref = %{"name" => "V + S AG", "currency" => "EUR"}

      sale =
        purchase(2, security: ref, date: "2025-01-13")
        |> Map.merge(%{
          "type" => "SALE",
          "shares" => num("1"),
          "units" => [%{"type" => "TAX", "amount" => num("-20.00")}]
        })

      rows = [purchase(1, security: ref), sale]

      assert %Result{created_transactions: 3} =
               apply_auto!(joined_reading(parse!(rows)), portfolio)

      assert [%{id: id, name: "V+SAG"}] = Catalog.list_securities()

      assert %Result{created_transactions: 0, already_imported: %{hash: 3}} =
               apply_auto!(parse!(rows), portfolio)

      grown = parse!(rows ++ [purchase(3, security: ref, date: "2025-01-17")])

      assert %{resolutions: [row]} = Imports.resolve_securities(grown)
      assert %{status: :matched, matched: %{security_id: ^id, tier: :name}} = row
      assert row.name_differs == "V + S AG"

      assert %Result{created_transactions: 1, created_securities: 0} =
               apply_auto!(grown, portfolio)

      moved = parse!([Map.put(purchase(1, security: ref), "time", "10:01")])

      assert %Result{created_transactions: 0, already_imported: %{economics: 1}} =
               apply_auto!(moved, portfolio)

      assert %Result{created_transactions: 0, created_securities: 0} =
               apply_auto!(parse_csv!("V + S AG"), portfolio)

      assert [%{id: ^id, name: "V+SAG"}] = Catalog.list_securities()
    end

    # User story:
    # As the operator whose history was booked twice, as CSV on "V + S AG"
    # and as JSON on "V+SAG",
    # I want to merge the second security into the first,
    # so that I can undo the double booking.
    #
    # Acceptance criteria:
    # - While both exist, a row naming neither ISIN, WKN nor ticker is a
    #   decision between the two, never a pick.
    # - The merge preview of "V+SAG" into "V + S AG" does not refuse it as
    #   unresolvable: a later import of the file finds the survivor.
    test "two securities one name was stored as are a decision, and can be merged", %{
      portfolio: portfolio
    } do
      ref = %{"name" => "V + S AG", "currency" => "EUR"}
      kept = security!(%{name: "V + S AG"})

      joined = parse!([purchase(1, security: ref)]) |> joined_reading()
      key = security_key(joined)

      assert {:ok, %Result{created_securities: 1}} =
               Imports.apply(joined, %{
                 portfolio_id: portfolio.id,
                 security_mappings: %{key => :create}
               })

      assert [second] = Enum.reject(Catalog.list_securities(), &(&1.id == kept.id))

      grown = parse!([purchase(1, security: ref, date: "2025-01-17")])
      assert %{resolutions: [row]} = Imports.resolve_securities(grown)
      assert %{status: :needs_decision, conflict: %{type: :ambiguous, tier: :name}} = row
      assert Enum.sort(Enum.map(row.candidates, & &1.id)) == Enum.sort([kept.id, second.id])

      assert {:ok, plan} = Lifecycle.preview_security_merge(second.id, kept.id)
      assert %{passed: true} = Enum.find(plan.guards, &(&1.code == :identity_unresolvable))
    end
  end

  describe "the import takes the account-identity lock before any row lock (§4, §10)" do
    # User story:
    # As the operator renaming an account while an import runs,
    # I want the import to take the account-identity lock before it books
    # onto an existing account,
    # so that the rename and the import queue in one order and neither ends
    # in a deadlock.
    #
    # Acceptance criteria:
    # - On both apply paths, the portfolio's account-identity lock is taken
    #   before the first transaction is inserted, also when the first row
    #   books onto an existing account and a later row creates one, and when
    #   nothing is remembered.
    test "on both apply paths the identity lock precedes the first booking", %{
      portfolio: portfolio
    } do
      giro = cash!(portfolio, "Giro")

      auto = [
        deposit(1, "Giro", "100.00", "2025-01-02"),
        deposit(2, "New", "50.00", "2025-01-03")
      ]

      queries =
        capture_queries(fn ->
          assert {:ok, %Result{created_transactions: 2}} =
                   Imports.apply(parse!(auto), %{portfolio_id: portfolio.id})
        end)

      assert_identity_lock_first(queries, portfolio.id)

      mapped = [
        deposit(1, "Giro", "300.00", "2025-02-02"),
        deposit(2, "Other", "70.00", "2025-02-03")
      ]

      queries =
        capture_queries(fn ->
          assert {:ok, %Result{created_transactions: 2}} =
                   Imports.apply(parse!(mapped), %{
                     portfolio: {:existing, portfolio.id},
                     cash_accounts: %{
                       "Giro" => {:existing, giro.id},
                       "Other" => {:create, "Other"}
                     },
                     depots: %{},
                     remember: %{cash_accounts: %{"Giro" => false}}
                   })
        end)

      assert_identity_lock_first(queries, portfolio.id)
    end
  end

  defp assert_identity_lock_first(queries, portfolio_id) do
    lock_params = [Lifecycle.AccountNames.lock_key(), portfolio_id]

    lock =
      Enum.find_index(queries, fn {query, params} ->
        query =~ "pg_advisory_xact_lock" and params == lock_params
      end)

    insert =
      Enum.find_index(queries, fn {query, _} -> query =~ ~s(INSERT INTO "transactions") end)

    assert lock, "the import never took the account-identity lock"
    assert insert, "the import inserted no transaction"

    assert lock < insert,
           "the identity lock came after the first booking (query #{lock} > #{insert})"
  end

  defp capture_queries(fun) do
    test_pid = self()
    handler = "reimport-identity-lock-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, %{query: query, params: params}, _config ->
          if self() == test_pid, do: send(test_pid, {:query, query, params})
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
      {:query, query, params} -> collect_queries([{query, params} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # --- the synthetic export ---------------------------------------------------

  defp household do
    [
      deposit(1, "Giro", "1000.00", "2025-01-02"),
      purchase(2),
      transfer(3, "Giro", "Savings", "200.00"),
      %{
        "type" => "INTEREST",
        "account" => "Savings",
        "date" => "2025-03-31",
        "currency" => "EUR",
        "amount" => num("1.25"),
        "row" => 4
      }
    ]
  end

  defp deposit(row, account, amount, date) do
    %{
      "type" => "DEPOSIT",
      "account" => account,
      "date" => date,
      "currency" => "EUR",
      "amount" => num(amount),
      "row" => row
    }
  end

  defp tax(row, account, amount) do
    %{
      "type" => "TAX",
      "account" => account,
      "date" => "2025-05-02",
      "currency" => "EUR",
      "amount" => num(amount),
      "row" => row
    }
  end

  defp fee(row, account, amount) do
    %{
      "type" => "FEE",
      "account" => account,
      "date" => "2025-06-30",
      "currency" => "EUR",
      "amount" => num(amount),
      "row" => row
    }
  end

  defp transfer(row, from, to, amount) do
    %{
      "type" => "CASH_TRANSFER",
      "account" => from,
      "otherAccount" => to,
      "date" => "2025-02-01",
      "currency" => "EUR",
      "amount" => num(amount),
      "row" => row
    }
  end

  defp purchase(row, opts \\ []) do
    %{
      "type" => "PURCHASE",
      "account" => Keyword.get(opts, :account, "Giro"),
      "portfolio" => Keyword.get(opts, :portfolio, "Depot"),
      "date" => Keyword.get(opts, :date, "2025-01-10"),
      "time" => "10:00",
      "currency" => "EUR",
      "amount" => num("500.00"),
      "shares" => num("5"),
      "security" => Keyword.get(opts, :security, @fund),
      "row" => row
    }
  end

  defp security_transfer(row, from, to, shares) do
    %{
      "type" => "SECURITY_TRANSFER",
      "portfolio" => from,
      "otherPortfolio" => to,
      "date" => "2025-02-15",
      "currency" => "EUR",
      "amount" => num("300.00"),
      "shares" => num(shares),
      "security" => @fund,
      "row" => row
    }
  end

  # A JSON number written as its literal digits, never through a float.
  defp num(digits), do: Jason.Fragment.new(digits)

  # The parser numbers rows by their position in the file; the "row" key only
  # documents the intended position and is dropped before encoding.
  defp parse!(rows) do
    body =
      Jason.encode!(%{"version" => 1, "transactions" => Enum.map(rows, &Map.delete(&1, "row"))})

    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.json")
    preview
  end

  # `purchase/2` as the CSV export of the same history writes it.
  defp parse_csv!(security_name) do
    body =
      "Datum;Typ;Wertpapier;Stück;Kurs;Betrag;Gebühren;Steuern;Gesamtpreis;Konto;Gegenkonto;Notiz;Quelle\n" <>
        "2025-01-10 10:00:00;Kauf;#{security_name};5;100,00;500,00;;;500,00;Depot;Giro;;\n"

    {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "synthetic.csv")
    assert preview.errors == []
    preview
  end

  # The entries as the JSON import read them while it joined every name most
  # of whose words were one character long.
  defp joined_reading(preview) do
    joined = fn entry ->
      %{entry | security: Map.update!(entry.security, :name, &String.replace(&1, " ", ""))}
    end

    entries =
      Enum.map(preview.entries, fn entry ->
        %{joined.(entry) | companion_entries: Enum.map(entry.companion_entries, joined)}
      end)

    %{preview | entries: entries}
  end

  defp apply_auto!(preview, portfolio) do
    assert {:ok, %Result{} = result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    result
  end

  # --- mappings ----------------------------------------------------------------

  # Every file name mapped to "+ Create new", as the preview prefills a name
  # the database does not carry (for example after a rename).
  defp create_everything(preview, bucket_tag \\ nil) do
    cash_names = Mapping.unique_cash_pp_names(preview)

    %{
      cash_accounts: Map.new(cash_names, &{&1, {:create, &1}}),
      depots:
        Map.new(Mapping.unique_depot_pp_names(preview), fn name ->
          {name, %{target: {:create, name}, cash: default_cash(preview, name, cash_names)}}
        end),
      bucket_tag: bucket_tag
    }
  end

  # The preview's prefill (`ImportsLive`): the shared resolution
  # (`Imports.resolve_accounts/2`, ADR-0050 §4) maps an exact live name, then
  # a former name, to its account, and any other name to "+ Create new".
  defp prefilled_mapping(preview) do
    %{cash_accounts: cash, depots: depots} = Imports.resolve_accounts(preview)
    cash_names = Mapping.unique_cash_pp_names(preview)

    %{
      cash_accounts: Map.new(cash, fn {name, resolution} -> {name, choice(resolution, name)} end),
      depots:
        Map.new(depots, fn {name, resolution} ->
          {name,
           %{target: choice(resolution, name), cash: default_cash(preview, name, cash_names)}}
        end)
    }
  end

  defp choice({:ok, id, _tier}, _name), do: {:existing, id}
  defp choice(:none, name), do: {:create, name}

  defp default_cash(preview, depot_name, cash_names) do
    cash = Mapping.default_cash_for_depot(preview, depot_name)
    if cash in cash_names, do: cash, else: nil
  end

  defp security_key(preview) do
    [key] = Enum.map(Imports.resolve_securities(preview).resolutions, & &1.key)
    key
  end

  # --- world ------------------------------------------------------------------

  defp cash!(portfolio, name) do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: "EUR"
      })

    cash
  end

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), Map.merge(%{currency_code: "EUR"}, attrs))

    security
  end

  # Deletes the transfer, journaled, and retires its hash under a merge record:
  # the two writes a merge makes for an internal transfer (§5, §7 step 2).
  defp retire_as_merge!(portfolio, transfer, source_id) do
    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), transfer)

    {:ok, record} =
      Lifecycle.record_merge(Actor.owner_ui(), %{
        kind: "cash_account",
        source_id: source_id,
        target_id: source_id + 1_000_000,
        portfolio_id: portfolio.id,
        source_snapshot: %{"name" => "merged away"},
        manifest: %{},
        plan_digest: "sha256:synthetic-plan"
      })

    {:ok, _} =
      Lifecycle.retire_import_hash(Actor.owner_ui(), %{
        import_hash: transfer.import_hash,
        former_transaction_id: transfer.id,
        merge_record_id: record.id,
        reason: "internal_transfer"
      })

    record
  end

  defp counts do
    %{
      cash: Portfolios.count_cash_accounts(),
      depots: length(Portfolios.list_securities_accounts()),
      securities: Catalog.count_securities(),
      transactions: Ledger.count_transactions()
    }
  end
end
