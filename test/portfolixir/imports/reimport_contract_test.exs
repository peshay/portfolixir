defmodule Portfolixir.Imports.ReimportContractTest do
  # ADR-0050 §2 to §6 and the §16 invariants of its importer half (L2, #884;
  # risk-tier: import idempotency, ADR-0036): what importing again skips,
  # counts and creates. The exports are synthetic; every name, amount and
  # identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [capture_queries: 1, fingerprint: 0]
  import Portfolixir.PPExport

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, cash!: 2, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  setup do
    %{portfolio: portfolio!("Import target")}
  end

  # --- the exports ----------------------------------------------------------------

  defp fund, do: eur(%{"name" => "Contract Fund", "isin" => isin("XC", 1), "wkn" => "CTR001"})

  defp eur(security), do: Map.put(security, "currency", "EUR")

  # Four rows: "Giro", "Savings", "Depot" and the fund.
  defp household do
    [
      deposit("Giro", "1000.00", "2025-01-02"),
      buy(fund()),
      transfer("Giro", "Savings", "200.00"),
      interest("Savings", "1.25", "2025-03-31")
    ]
  end

  defp buy(security, date \\ "2025-01-10", accounts \\ {"Depot", "Giro"}),
    do: purchase(accounts, security, {"5", "500.00"}, date, %{"time" => "10:00"})

  defp transfer(from, to, amount) do
    deposit(from, amount, "2025-02-01", %{"type" => "CASH_TRANSFER", "otherAccount" => to})
  end

  # A tax of nothing, which no import books.
  defp nothing(account, fields \\ %{}),
    do: deposit(account, "0", "2025-05-02", Map.put(fields, "type", "TAX"))

  defp export(rows), do: parse!(json(rows))

  # --- what a result and a count say ------------------------------------------------

  defp layers(%Result{duplicate_entries: rows}), do: Enum.map(rows, &{&1.row, &1.layer})

  # The preview's counts by layer: `counted` names the layers above zero.
  defp count(counted) do
    none = [:hash, :retired, :unimportable, :economics, :internal_transfer, :held_back, :new]
    Map.merge(Map.new(none, &{&1, 0}), Map.new(counted))
  end

  describe "a held or retired hash triggers no resolution, creation or insert (§3, §16 inv 2 and 3)" do
    # User story:
    # As the operator re-importing an export I already imported,
    # I want every row the database already holds recognised before anything
    # is resolved or created,
    # so that a re-import after a rename, a deleted account or a changed
    # security creates nothing and books nothing.
    #
    # Acceptance criteria:
    # - An export imported again, its mapping asking for a new account under
    #   every name and for a bucket tag, creates nothing, no bucket either,
    #   and reports every row as a duplicate on layer `hash`.
    test "importing the same export again creates nothing, whatever the mapping says" do
      preview = export(household())

      # Nothing is stored yet, so the page prefills "+ Create new" for every name.
      create = prefilled(preview)

      assert {{:ok, _first}, %{cash_accounts: 2, depots: 1, securities: 1, bookings: 4}} =
               attempt(preview, create)

      {{:ok, again}, written} = attempt(preview, Map.put(create, :bucket_tag, "Contract import"))

      assert written == %{}
      assert Buckets.list_buckets() == []
      assert layers(again) == for(row <- 1..4, do: {row, :hash})

      # Nothing else is reported, and no count is off zero.
      assert again == %Result{
               skipped_duplicates: 4,
               already_imported: %{hash: 4, retired: 0, economics: 0},
               duplicate_entries: again.duplicate_entries
             }
    end

    # User story:
    # As the operator whose export names a security the catalog can no
    # longer resolve on its own,
    # I want the rows I already imported skipped before the identity ladder
    # runs,
    # so that an ambiguity or a changed identity that arose since the first
    # import neither blocks the re-import nor creates a duplicate security.
    #
    # Acceptance criteria:
    # - With the security's identifiers changed so that the ladder would
    #   create a new one, a re-import creates none.
    # - With two other securities sharing the file's WKN, a re-import reports
    #   no unresolved row and no divergence from an empty approved baseline.
    test "a hash hit never reaches the security ladder", %{portfolio: portfolio} do
      preview = export([buy(Map.delete(fund(), "isin"))])
      apply!(preview, portfolio)
      [imported] = Catalog.list_securities()

      {:ok, _} =
        Catalog.update_security(Actor.owner_ui(), imported, %{name: "Renamed", wkn: "CTR999"})

      {{:ok, changed}, written} = attempt(preview, prefilled(preview))
      assert {written, layers(changed)} == {%{}, [{1, :hash}]}
      assert changed.resolved_security_ids == []

      for name <- ["Twin A", "Twin B"] do
        {:ok, _} =
          Catalog.create_security(Actor.owner_ui(), %{
            name: name,
            wkn: "CTR001",
            currency_code: "EUR"
          })
      end

      none_approved = Map.put(prefilled(preview), :approved_resolutions, %{})
      {{:ok, ambiguous}, written} = attempt(preview, none_approved)
      assert {written, layers(ambiguous)} == {%{}, [{1, :hash}]}
      assert ambiguous.unresolved_entries == []
    end

    # User story:
    # As the operator who merged an obsolete account into its successor,
    # I want a row the merge removed recognised by its retired hash,
    # so that re-importing the export that still names the obsolete account
    # neither re-creates that account nor books the row, and never fails.
    test "a retired hash is a reported skip that creates no account", %{portfolio: portfolio} do
      preview = export([transfer("Savings (old)", "Savings", "250.00")])
      apply!(preview, portfolio)

      # What a merge of "Savings (old)" into "Savings" leaves behind (§5, §7
      # step 2, §11): the transfer between them deleted with its hash retired,
      # and the emptied source deleted.
      old = Repo.get_by!(CashAccount, name: "Savings (old)")
      retire_as_merge!(portfolio, Repo.one!(Transaction), old.id)
      {:ok, _} = Portfolios.delete_cash_account(Actor.owner_ui(), old)

      {{:ok, result}, written} = attempt(preview, prefilled(preview))

      assert {written, layers(result)} == {%{}, [{1, :retired}]}
      assert result.already_imported == %{hash: 0, retired: 1, economics: 0}
    end
  end

  # User story (§3, §16 inv 2):
  # As the operator who remaps a security in the preview and records the
  # file's ISIN as an ISIN change,
  # I want that decision to take effect even when every row of that security
  # is already imported,
  # so that the change I confirmed is not silently dropped by the duplicate
  # check.
  test "a recorded ISIN change takes effect when all its rows are hash hits" do
    [old, new] = [isin("XC", 2), isin("XC", 3)]
    stored = create_security!(name: "Contract Fund", ticker: nil, isin: old)
    file = export(for date <- ["2025-01-10", "2025-01-17"], do: buy(changed_isin(new), date))
    [%{key: key}] = Imports.resolve_securities(file).resolutions

    onto = fn choice -> Map.put(prefilled(file), :security_mappings, %{key => choice}) end

    # The first import remapped the rows without recording the change.
    assert {{:ok, _}, %{bookings: 2}} = attempt(file, onto.({:existing, stored.id}))
    assert Repo.reload!(stored).isin == old

    {{:ok, result}, written} = attempt(file, onto.({:existing, stored.id, :record_isin_change}))

    assert {written, layers(result)} == {%{}, [{1, :hash}, {2, :hash}]}

    assert [%{security_id: id, recorded_isin_change: true}] = result.security_overrides
    assert id == stored.id
    assert Repo.reload!(stored).isin == new
    assert [%{former_isin: ^old}] = Catalog.list_identifier_aliases(stored)
  end

  defp changed_isin(isin), do: Map.put(fund(), "isin", isin)

  # User story (§4, §16 inv 3):
  # As the operator importing a file that names a new account beside ones I
  # already imported,
  # I want exactly the accounts that receive a new booking created and tagged,
  # so that a "create" choice whose rows are all skipped leaves no empty
  # account and no stray tag behind.
  #
  # Acceptance criteria:
  # - A depot is created with its first row, on the cash account its rows
  #   name.
  # - Of the names mapped to "create" only the one with a new row is created,
  #   once, and only it carries the import's bucket: not one whose rows are
  #   already imported, not one whose only row books nothing, and not one
  #   whose only row is a transfer onto itself.
  test "an account is created with its first new row, and only then tagged" do
    grown =
      export(
        household() ++
          [
            deposit("Holiday", "300.00", "2025-04-01"),
            nothing("Ghost"),
            transfer("Echo", "Echo", "10.00")
          ]
      )

    # Prefilled while nothing is stored: "+ Create new" for every name.
    create = prefilled(grown)

    {{:ok, first}, written} =
      attempt(export(household()), Map.take(create, [:cash_accounts, :depots]))

    assert written == %{cash_accounts: 2, depots: 1, securities: 1, bookings: 4}
    assert {first.created_cash_accounts, first.created_securities_accounts} == {2, 1}

    assert [%{name: "Depot", cash_account: %{name: "Giro"}} = depot] =
             Portfolios.list_securities_accounts()

    {{:ok, result}, written} = attempt(grown, Map.put(create, :bucket_tag, "Contract tag"))

    assert written == %{cash_accounts: 1, bookings: 1}
    assert {result.created_cash_accounts, result.created_securities_accounts} == {1, 0}

    assert %{"Giro" => giro, "Savings" => savings, "Holiday" => holiday} =
             Map.new(Portfolios.list_cash_accounts(), &{&1.name, &1.id})

    assert result.created_cash_account_ids == [holiday]
    assert [bucket] = Buckets.list_buckets()

    assert for(id <- [giro, savings, holiday], do: Buckets.cash_account_bucket_ids(id)) ==
             [[], [], [bucket.id]]

    assert Buckets.depot_default_bucket_ids(depot.id) == []
  end

  describe "an internal transfer is skipped and reported (§5, §16 inv 7)" do
    # User story:
    # As the operator whose two Portfolio Performance accounts, or two depots,
    # map onto one of mine,
    # I want a transfer between them skipped and listed,
    # so that one void row never rolls back the whole import, today or at any
    # later re-import of the same export.
    test "a transfer whose two legs map onto one account is listed, never booked, every time" do
      world = base_world(name: "Both names on one")
      main = {:existing, world.cash.id}
      depot = %{target: {:existing, world.depot.id}, cash: main}

      file =
        export([
          deposit("Giro", "1000.00", "2025-01-02"),
          transfer("Giro", "Tagesgeld", "40.00"),
          buy(fund(), "2025-01-10", {"Depot 1", "Giro"}),
          %{
            "type" => "SECURITY_TRANSFER",
            "portfolio" => "Depot 1",
            "otherPortfolio" => "Depot 2",
            "date" => "2025-02-15",
            "currency" => "EUR",
            "amount" => num("300.00"),
            "shares" => num("3"),
            "security" => fund()
          }
        ])

      params = %{
        portfolio: {:existing, world.portfolio.id},
        cash_accounts: %{"Giro" => main, "Tagesgeld" => main},
        depots: %{"Depot 1" => depot, "Depot 2" => depot}
      }

      {{:ok, first}, written} = attempt(file, params)
      assert written == %{securities: 1, bookings: 2}
      assert first.skipped_duplicates == 0

      listed =
        [:row, :kind, :date, :gross_amount, :quantity, :currency_code] ++
          [:security_name, :pp_name, :pp_counter_name]

      assert Enum.map(first.internal_transfers, &Map.take(&1, listed)) == [
               %{
                 row: 2,
                 kind: "cash_transfer",
                 date: ~D[2025-02-01],
                 gross_amount: Decimal.new("40.00"),
                 quantity: nil,
                 currency_code: "EUR",
                 security_name: nil,
                 pp_name: "Giro",
                 pp_counter_name: "Tagesgeld"
               },
               %{
                 row: 4,
                 kind: "security_transfer",
                 date: ~D[2025-02-15],
                 gross_amount: nil,
                 quantity: Decimal.new("3"),
                 currency_code: "EUR",
                 security_name: "Contract Fund",
                 pp_name: "Depot 1",
                 pp_counter_name: "Depot 2"
               }
             ]

      {{:ok, again}, written} = attempt(file, params)
      assert written == %{}
      assert again.internal_transfers == first.internal_transfers
    end

    # User story:
    # As the operator whose export carries a transfer from an account to
    # itself,
    # I want it listed without an account being created for it,
    # so that the file's other rows import whatever its format.
    test "a transfer naming one unknown account twice creates nothing, as JSON and as CSV" do
      files = [
        {"JSON", json([transfer("Echo", "Echo", "10.00"), deposit("Giro", "5.00", "2025-01-03")]),
         1},
        {"CSV",
         csv([
           "2025-02-01 10:00:00;Umbuchung (Ausgang);;;;40,00;;;40,00;Echo;Echo;;",
           "2025-01-02 10:00:00;Einlage;;;;100,00;;;100,00;Giro;;;"
         ]), 2}
      ]

      for {format, body, row} <- files do
        portfolio = portfolio!(format)

        {{:ok, result}, written} =
          attempt(parse!(body, "self.#{String.downcase(format)}"), %{portfolio_id: portfolio.id})

        assert {format, written} == {format, %{cash_accounts: 1, bookings: 1}}

        assert [%{row: ^row, kind: "cash_transfer", pp_name: "Echo", pp_counter_name: "Echo"}] =
                 result.internal_transfers

        assert [%{name: "Giro"}] = Portfolios.list_cash_accounts_for_portfolio(portfolio.id)
      end
    end
  end

  # User story (§6, §16 inv 8):
  # As the operator whose two Portfolio Performance accounts map onto one of
  # mine,
  # I want two equal same-day bookings, one from each file account, both
  # imported,
  # so that twin fees or twin savings plans are never silently merged into
  # one. (One paper listed under its old and its new ISIN still collapses:
  # `ApplierSecurityLadderTest`.)
  test "twin rows from different file accounts are both booked", %{portfolio: portfolio} do
    main = {:existing, cash!(portfolio, "Main account").id}

    fees =
      for broker <- ["Broker A", "Broker B"],
          do: deposit(broker, "4.90", "2025-06-30", %{"type" => "FEE"})

    {{:ok, result}, written} =
      attempt(export(fees), %{
        cash_accounts: %{"Broker A" => main, "Broker B" => main},
        depots: %{}
      })

    assert written == %{bookings: 2}
    assert result.collapsed_duplicates == []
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
    # - Each row counts once in the total, by layer.
    # - Per file account and depot name every row naming it counts, on either
    #   leg.
    test "counts the rows the database already holds, per layer and per name", %{
      portfolio: portfolio
    } do
      assert Imports.reimport_counts(export(household())).total == count(new: 4)

      apply!(export(household()), portfolio)
      transfer = Repo.get_by!(Transaction, type: "cash_transfer")
      retire_as_merge!(portfolio, transfer, transfer.counter_cash_account_id)

      grown =
        export(household() ++ [deposit("Holiday", "300.00", "2025-04-01"), nothing("Giro")])

      counts = Imports.reimport_counts(grown)

      assert counts.total == count(hash: 3, retired: 1, unimportable: 1, new: 1)

      assert counts.cash_accounts == %{
               "Giro" => count(hash: 2, retired: 1, unimportable: 1),
               "Savings" => count(hash: 1, retired: 1),
               "Holiday" => count(new: 1)
             }

      assert counts.depots == %{"Depot" => count(hash: 1)}
    end

    # User story (#1180, Sprint 21 γ7, pick N20 A):
    # As the operator who maps a file name onto an existing account in the
    # preview,
    # I want the dry run to count the file under my mapping,
    # so that the count a row shows is what the confirm then skips and books.
    #
    # Acceptance criteria:
    # - "Tagesgeld Extra" has four new rows under the prefill. Mapped onto
    #   Tagesgeld, three are counted as already imported, by their figures,
    #   and one interest payment as new.
    # - The dry run writes nothing, and the apply under the same mapping skips
    #   and books exactly the rows it counted, in total and under the name.
    test "the dry run under the operator's mapping counts what the apply then skips and books", %{
      portfolio: portfolio
    } do
      apply!(export(savings_history("Tagesgeld")), portfolio)
      tagesgeld = Repo.get_by!(CashAccount, name: "Tagesgeld")

      renamed = savings_history("Tagesgeld Extra")
      file = export(renamed ++ [interest("Tagesgeld Extra", "1.40", "2026-03-31")])

      prefilled = Imports.reimport_counts(file, portfolio_id: portfolio.id)
      assert prefilled.cash_accounts["Tagesgeld Extra"] == count(new: 4)

      mapping =
        file
        |> prefilled()
        |> put_in([:cash_accounts, "Tagesgeld Extra"], {:existing, tagesgeld.id})

      before = fingerprint()
      counted = Imports.reimport_counts(file, portfolio_id: portfolio.id, mapping: mapping)
      assert fingerprint() == before

      assert counted.total == count(hash: 2, economics: 3, new: 1)
      assert counted.cash_accounts["Tagesgeld Extra"] == count(economics: 3, new: 1)

      {{:ok, result}, written} = attempt(file, mapping)

      assert written == %{bookings: 1}
      assert result.already_imported == %{hash: 2, retired: 0, economics: 3}
      # Rows 2, 4 and 5 name the account; 1 and 3 do not.
      assert layers(result) ==
               [{1, :hash}, {2, :economics}, {3, :hash}, {4, :economics}, {5, :economics}]
    end

    # Acceptance criteria (review round):
    # - A row repeating an earlier row of the same file exactly (the same
    #   content hash) counts `hash`, the layer that skips it at the apply once
    #   the first copy is booked; only the first copy counts `new`.
    test "a repeat of an earlier row in the same file counts as held, as the apply skips it", %{
      portfolio: portfolio
    } do
      file =
        export(
          for amount <- ["40.00", "40.00", "41.00"], do: deposit("Giro", amount, "2025-07-01")
        )

      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)
      assert counts.total == count(hash: 1, new: 2)
      assert counts.cash_accounts == %{"Giro" => count(hash: 1, new: 2)}

      result = apply!(file, portfolio)
      assert {result.created_transactions, layers(result)} == {2, [{2, :hash}]}
    end

    # User story (#923):
    # As the operator reviewing a preview that asks me to decide on a
    # security,
    # I want to know how many of that security's rows are already imported,
    # so that a decision the apply would never use does not hold the import.
    #
    # Acceptance criteria:
    # - Per security reference of the file, keyed as the resolution plan keys
    #   it, every row naming it counts on the hash layers: a held hash `hash`,
    #   a retired one `retired`, a repeat of an earlier new row of the file
    #   `hash`, and otherwise `new` or `unimportable`.
    # - A row the dry run would skip by its economics stays `new` under its
    #   security, as it is `economics` in the total.
    # - The first pass, without the dry run, counts them alike.
    test "counts each security's rows on the hash layers, keyed as the resolution plan", %{
      portfolio: portfolio
    } do
      other = eur(%{"name" => "Other Fund", "wkn" => "CTR002"})
      stored = [buy(fund()), buy(fund(), "2025-01-17")]
      apply!(export(stored), portfolio)

      removed = Repo.get_by!(Transaction, date: ~D[2025-01-17])
      retire_as_merge!(portfolio, removed, removed.cash_account_id)

      file =
        export(
          stored ++
            [
              # The first purchase in another precision: no hash holds it, and
              # its economics equal the stored booking's.
              Map.put(buy(fund()), "amount", num("500.000")),
              buy(other, "2025-02-03"),
              buy(other, "2025-02-03"),
              nothing("Giro", %{"security" => other})
            ]
        )

      %{resolutions: resolutions} = Imports.resolve_securities(file)
      keys = Map.new(resolutions, &{&1.label, &1.key})
      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)

      assert counts.total == count(hash: 2, retired: 1, economics: 1, unimportable: 1, new: 1)

      assert counts.securities == %{
               keys["Contract Fund"] => count(hash: 1, retired: 1, new: 1),
               keys["Other Fund"] => count(hash: 1, unimportable: 1, new: 1)
             }

      first_pass = Imports.reimport_counts(file, portfolio_id: portfolio.id, dry_run: false)
      assert first_pass.securities == counts.securities
    end

    # Acceptance criteria (#923 review round):
    # - A row repeating an earlier row's content hash counts as a hit under
    #   its security only when that earlier row carries the same security key.
    #   The hash names a security by its ISIN, the key by every identifier, so
    #   a repeat whose first copy names the security with one identifier fewer
    #   counts `new` under its own key: the apply may skip that first copy on a
    #   later layer and then resolve the repeat.
    test "an in-file repeat is a hit under its security only after a copy under the same key", %{
      portfolio: portfolio
    } do
      file = export([buy(Map.delete(fund(), "wkn")), buy(fund()), buy(fund())])

      %{resolutions: resolutions} = Imports.resolve_securities(file)
      keys = Map.new(resolutions, &{&1.ref.wkn, &1.key})
      counts = Imports.reimport_counts(file, portfolio_id: portfolio.id)

      assert counts.total == count(hash: 2, new: 1)

      assert counts.securities ==
               %{keys[nil] => count(new: 1), keys["CTR001"] => count(hash: 1, new: 1)}
    end
  end

  # Five rows; three name `savings`.
  defp savings_history(savings) do
    [
      deposit("Giro", "2000.00", "2026-01-02"),
      transfer("Giro", savings, "500.00"),
      buy(fund(), "2026-01-15"),
      interest(savings, "1.25", "2026-01-31"),
      interest(savings, "1.30", "2026-02-28")
    ]
  end

  describe "one history as CSV and as JSON books once (§2, ADR-0029 §2)" do
    # User story:
    # As the operator who imported a history as CSV and later as JSON,
    # I want the second import to find the security of the first by its name,
    # so that a purchase never books twice on a second security.
    #
    # Acceptance criteria:
    # - A purchase imported in one format, then in the other, books once on one
    #   security: for an ordinary name, a name with one-character words and a
    #   name with a space between every character, whether or not the JSON row
    #   names the ISIN.
    # - A name with one-character words is stored as the file writes it, and
    #   its legal form gives it its asset class. One with a space between every
    #   character is joined by the JSON import; a CSV import keeps it, and
    #   reads no legal form from it.
    test "a purchase imported in both formats, in either order, books once" do
      for {name, from_csv, from_json} <- both_formats(),
          {isin, layer} <- [{nil, :hash}, {isin("XC", 4), :economics}],
          {order, first, second, stored} <- [
            {"CSV, then JSON", csv_purchase(name), json_purchase(name, isin), from_csv},
            {"JSON, then CSV", json_purchase(name, isin), csv_purchase(name), from_json}
          ] do
        answer =
          taken_back(fn portfolio ->
            apply!(first, portfolio)
            [security] = Catalog.list_securities()
            {{security.name, security.asset_class}, redrop!(second, portfolio)}
          end)

        assert {name, isin, order, answer} ==
                 {name, isin, order, {stored, %{hd(second.entries).source_row => layer}}}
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
    #   other way round; also for a name with a space between every character,
    #   which the JSON import joins and the CSV import keeps as written.
    test "a purchase in the other format is a hash hit after the security was renamed" do
      for {name, _from_csv, _from_json} <- both_formats(),
          {order, first, second} <- [
            {"CSV, then JSON", csv_purchase(name), json_purchase(name, nil)},
            {"JSON, then CSV", json_purchase(name, nil), csv_purchase(name)}
          ] do
        answer =
          taken_back(fn portfolio ->
            apply!(first, portfolio)
            [security] = Catalog.list_securities()
            {:ok, _} = Catalog.update_security(Actor.owner_ui(), security, %{name: "Renamed"})
            redrop!(second, portfolio)
          end)

        assert {name, order, answer} == {name, order, %{hd(second.entries).source_row => :hash}}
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
    #   split off its sale included; a re-export whose time of day moved and
    #   the CSV book nothing.
    # - A longer export books its new row on the stored security. The preview
    #   shows it as matched by name and names the file's name beside the
    #   stored one, which stays.
    test "a security stored under its joined name keeps being found", %{portfolio: portfolio} do
      ref = eur(%{"name" => "V + S AG"})

      sale =
        Map.merge(buy(ref, "2025-01-13"), %{
          "type" => "SALE",
          "shares" => num("1"),
          "units" => [%{"type" => "TAX", "amount" => num("-20.00")}]
        })

      kept = export([buy(ref), sale])
      assert apply!(joined_reading(kept), portfolio).created_transactions == 3
      assert [%{id: id, name: "V+SAG"}] = Catalog.list_securities()

      assert redrop!(kept, portfolio) == %{1 => :hash, 2 => :hash, "2.tax_refund.1" => :hash}

      grown = export([buy(ref), sale, buy(ref, "2025-01-17")])
      assert %{resolutions: [row]} = Imports.resolve_securities(grown)
      assert %{status: :matched, matched: %{security_id: ^id, tier: :name}} = row
      assert row.name_differs == "V + S AG"

      {{:ok, _result}, written} = attempt(grown, %{portfolio_id: portfolio.id})
      assert written == %{bookings: 1}

      moved = export([Map.put(buy(ref), "time", "10:01")])
      assert redrop!(moved, portfolio) == %{1 => :economics}
      assert Map.keys(redrop!(csv_purchase("V + S AG"), portfolio)) == [2]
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
      ref = eur(%{"name" => "V + S AG"})
      kept = create_security!(name: "V + S AG", ticker: nil)

      joined = joined_reading(export([buy(ref)]))
      [%{key: key}] = Imports.resolve_securities(joined).resolutions

      assert {{:ok, %{created_security_ids: [second]}}, _came} =
               attempt(joined, %{
                 portfolio_id: portfolio.id,
                 security_mappings: %{key => :create}
               })

      assert %{resolutions: [row]} = Imports.resolve_securities(export([buy(ref, "2025-01-17")]))
      assert %{status: :needs_decision, conflict: %{type: :ambiguous, tier: :name}} = row
      assert Enum.sort(Enum.map(row.candidates, & &1.id)) == Enum.sort([kept.id, second])

      assert {:ok, plan} = Lifecycle.preview_security_merge(second, kept.id)
      assert %{passed: true} = Enum.find(plan.guards, &(&1.code == :identity_unresolvable))
    end
  end

  # A security's name as both files write it, and the name and the asset class
  # stored from the CSV and from the JSON.
  defp both_formats do
    spaced = "V e n t i s c a S . A . A c c i o n e s"

    [{spaced, {spaced, nil}, {"VentiscaS.A.Acciones", "equity"}}] ++
      for name <- ["Example Fund AG", "V + S AG", "B & L Brandt & Lund AG"],
          do: {name, {name, "equity"}, {name, "equity"}}
  end

  # One purchase of a security called `name`, as each export writes it.
  defp json_purchase(name, isin),
    do: parse!(json([buy(eur(%{"name" => name, "isin" => isin}))]), "#{name}.json")

  defp csv_purchase(name) do
    parse!(
      csv(["2025-01-10 10:00:00;Kauf;#{name};5;100,00;500,00;;;500,00;Depot;Giro;;"]),
      "#{name}.csv"
    )
  end

  # Runs `fun` with a portfolio of its own and takes back what it wrote, so
  # that every row of a table meets the same instance. By a savepoint, since
  # the dry run in `fun` rolls back a transaction of its own, and one inside
  # another ends both.
  defp taken_back(fun) do
    query = &Repo.query!(&1, [], sandbox_subtransaction: false)

    query.("SAVEPOINT table_row")
    answer = fun.(portfolio!("Both formats"))
    query.("ROLLBACK TO SAVEPOINT table_row")
    answer
  end

  # The entries as the JSON import read them while it joined every name most
  # of whose words were one character long.
  defp joined_reading(%Preview{entries: entries} = preview) do
    joined = fn entry ->
      %{entry | security: Map.update!(entry.security, :name, &String.replace(&1, " ", ""))}
    end

    whole = fn entry ->
      %{joined.(entry) | companion_entries: Enum.map(entry.companion_entries, joined)}
    end

    %{preview | entries: Enum.map(entries, whole)}
  end

  # User story (§4, §10):
  # As the operator renaming an account while an import runs,
  # I want the import to take the account-identity lock before it books onto
  # an existing account,
  # so that the rename and the import queue in one order and neither ends in a
  # deadlock.
  test "on both apply paths the identity lock precedes the first booking", %{
    portfolio: portfolio
  } do
    giro = cash!(portfolio, "Giro")

    auto =
      export([deposit("Giro", "100.00", "2025-01-02"), deposit("New", "50.00", "2025-01-03")])

    mapped =
      export([deposit("Giro", "300.00", "2025-02-02"), deposit("Other", "70.00", "2025-02-03")])

    for {file, params} <- [
          {auto, %{portfolio_id: portfolio.id}},
          {mapped,
           %{
             portfolio: {:existing, portfolio.id},
             cash_accounts: %{"Giro" => {:existing, giro.id}, "Other" => {:create, "Other"}},
             depots: %{},
             remember: %{cash_accounts: %{"Giro" => false}}
           }}
        ] do
      {{:ok, %Result{created_transactions: 2}}, queries} =
        capture_queries(fn -> Imports.apply(file, params) end)

      lock =
        Enum.find_index(queries, fn %{query: query, params: params} ->
          query =~ "pg_advisory_xact_lock" and
            params == [Lifecycle.AccountNames.lock_key(), portfolio.id]
        end)

      insert = Enum.find_index(queries, &(&1.query =~ ~s(INSERT INTO "transactions")))
      assert is_integer(lock) and is_integer(insert) and lock < insert
    end
  end

  # --- the world ------------------------------------------------------------------

  defp portfolio!(name) do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: name, base_currency_code: "EUR"})

    portfolio
  end

  # Deletes `booking` and retires its hash under a merge record: the two
  # writes a merge makes for a booking it drops (§5, §7 step 2).
  defp retire_as_merge!(portfolio, booking, source_id) do
    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), booking)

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
        import_hash: booking.import_hash,
        former_transaction_id: booking.id,
        merge_record_id: record.id,
        reason: "internal_transfer"
      })
  end
end
