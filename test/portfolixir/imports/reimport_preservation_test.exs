defmodule Portfolixir.Imports.ReimportPreservationTest do
  # What the operator and the agent keep beside the bookings survives an
  # import (issue #664; ADR-0029 §4, ADR-0044, ADR-0048 §7, ADR-0049 §8;
  # risk-tier: import idempotency, ADR-0036). The API reference and the MCP
  # tools' descriptions promise it and name this file.
  #
  # Every row of every table is compared, its ids and timestamps included, so
  # a table a later release adds is held by these cases too.
  #
  # The exports, `golden_path_*.json` and `wrong_ordering_new_identity.json`,
  # are synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]

  import Portfolixir.PPExport,
    only: [apply!: 2, attempt: 2, fixture!: 1, parse!: 2, redrop!: 2]

  import Portfolixir.WorldFixtures,
    only: [assign!: 2, category!: 2, policy_rule!: 3, policy_rule!: 4, put_targets!: 2, tree!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Applier.Result
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Portfolios.Targets

  # User story (issue #664, ADR-0029 §4):
  # As a local portfolio maintainer who applies the same Portfolio
  # Performance export a second time,
  # I want the import to write nothing at all,
  # so that refreshing my bookkeeping can never delete or rewrite what I and
  # my agent keep beside it: classification, plans and their targets, the cash
  # target, notes and attributes, the research log, the calendar, the rules.
  test "importing the same export again writes to no table" do
    %{portfolio: portfolio} = configured!()
    before = fingerprint()

    assert redrop!(export("golden_path_initial.json"), portfolio) ==
             %{1 => :hash, 2 => :hash, 3 => :hash}

    assert changed_since(before) == []
  end

  # User story (ADR-0029 §4, the epic's acceptance criterion; #831):
  # As a local portfolio maintainer whose export comes back with a security
  # renamed, an ISIN changed and its decimals written differently,
  # I want the import to add the one new booking and nothing else,
  # so that my configuration keeps describing the portfolio I hold.
  #
  # Acceptance criteria:
  # - The ISIN change recorded first rewrites the security's ISIN and keeps
  #   the old one as an alias; its note and attributes stay.
  # - The preview matches the old ISIN through the alias, and shows the
  #   renamed security, which has no ISIN, as one to create and the stored
  #   one, whose configuration nothing in the file matches, as left over.
  # - With the renamed one mapped onto the stored one, the three booked rows
  #   are skipped, the new one books onto the same security, and only the
  #   ledger, the journal and the derived layer's version change.
  test "a later export with a renamed and a re-ISINed security adds its new booking alone" do
    %{portfolio: portfolio, coin: coin, stock: stock} = configured!()

    before = fingerprint()
    {:ok, %{security: changed}} = Catalog.record_isin_change(owner(), stock, "DE000ACME115")

    assert changed_since(before) ==
             ~w(audit_journal derived_data_version_events securities security_identifier_aliases)

    assert %{changed | isin: stock.isin, updated_at: stock.updated_at} == stock
    assert %{isin: "DE000ACME115", note: "core holding"} = changed
    assert [%{former_isin: "DE000ACME016"}] = Catalog.list_identifier_aliases(changed)

    preview = export("golden_path_mutated.json")

    assert %{resolutions: resolutions, unmatched_config: [%{security: %{id: left_over}}]} =
             Imports.resolve_securities(preview)

    assert %{"Acme AG" => by_alias, "BTC (Cold Wallet)" => renamed} =
             Map.new(resolutions, &{&1.ref.name, &1})

    assert by_alias.matched == %{security_id: stock.id, tier: :former_isin}
    assert renamed.status == :create
    assert left_over == coin.id

    before = fingerprint()

    {{:ok, %Result{} = result}, written} =
      attempt(preview, %{
        portfolio_id: portfolio.id,
        security_mappings: %{renamed.key => {:existing, coin.id}},
        approved_resolutions: %{by_alias.key => {:matched, stock.id}}
      })

    assert written == %{bookings: 1}
    assert changed_since(before) == ~w(audit_journal derived_data_version_events transactions)

    assert result.skipped_duplicates == 3
    assert result.unresolved_entries == []
    assert Enum.map(result.alias_matches, & &1.former_isin) == ["DE000ACME016", "DE000ACME016"]

    assert [%{security_id: overridden, recorded_isin_change: false}] = result.security_overrides
    assert overridden == coin.id
    assert Repo.get_by!(Transaction, date: ~D[2025-01-10]).security_id == stock.id
  end

  # User story (ADR-0029 §3 and §4, the wrong order):
  # As a local portfolio maintainer who imports an export that already names a
  # security's new ISIN before I recorded the change,
  # I want the row left to my decision,
  # so that the paper is neither merged nor created a second time meanwhile.
  #
  # Acceptance criteria:
  # - The row is a decision: its new ISIN stands against the stored WKN. The
  #   stored security is its candidate, so only the other one, which the file
  #   does not name, is listed as left over.
  # - An apply books nothing, creates nothing and reports the row.
  test "a new ISIN before its change is recorded is a decision, and nothing is written" do
    %{portfolio: portfolio, coin: coin, stock: stock} = configured!()
    preview = export("wrong_ordering_new_identity.json")

    assert %{resolutions: [row], unmatched_config: left_over} =
             Imports.resolve_securities(preview)

    assert %{status: :needs_decision, conflict: %{type: :identifier_veto}} = row
    assert Enum.map(row.conflict.candidates, & &1.id) == [stock.id]
    assert Enum.map(left_over, & &1.security.id) == [coin.id]

    before = fingerprint()
    assert {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})
    assert changed_since(before) == []

    assert [%{reason: reason}] = result.unresolved_entries
    assert reason =~ "stronger identifier"
  end

  # --- the world ----------------------------------------------------------------

  # The first import, and everything that is kept beside its bookings: at
  # least one row of each kind on the security that is renamed later (`coin`,
  # which has no ISIN) or on the one whose ISIN changes (`stock`).
  defp configured! do
    {:ok, portfolio} =
      Portfolios.create_portfolio(owner(), %{name: "Import target", base_currency_code: "EUR"})

    assert %{created_securities: 2, created_transactions: 3} =
             apply!(export("golden_path_initial.json"), portfolio)

    world = %{
      portfolio: portfolio,
      coin: Repo.get_by!(Security, name: "Bitcoin"),
      stock: Repo.get_by!(Security, isin: "DE000ACME016")
    }

    strategy!(world)
    calendar_and_log!(world)

    %{
      world
      | coin: keep!(world.coin, "cold storage", %{"custom_risk_bucket" => "speculative"}),
        stock: keep!(world.stock, "core holding", %{"review_after" => "2026-12-31"})
    }
  end

  # The operator's note and attributes of their own on a security.
  defp keep!(security, note, attributes) do
    attributes = Map.merge(security.attributes || %{}, attributes)

    {:ok, security} =
      Catalog.update_security(owner(), security, %{note: note, attributes: attributes})

    Repo.get!(Security, security.id)
  end

  # A classification, an archived, an active and a draft plan with targets for
  # categories and positions (ADR-0027, ADR-0030), the cash target (ADR-0020)
  # and two rules, one with two versions.
  defp strategy!(%{portfolio: portfolio, coin: coin, stock: stock} = world) do
    tree = tree!("Preserved strategy")
    [crypto, equities] = for name <- ["Crypto", "Equities"], do: category!(tree, name)
    assign!(coin, crypto)
    assign!(stock, equities)

    put_targets!(world, [
      {crypto, "0.30"},
      {equities, "0.60"},
      {crypto, coin, "0.30"},
      {equities, stock, "0.45"}
    ])

    [first] = Targets.list_plans(portfolio.id, classification_id: tree.id)
    {:ok, second} = Targets.duplicate_plan(owner(), first, %{name: "Version 2"})
    {:ok, second} = Targets.activate_plan(owner(), second)
    {:ok, _draft} = Targets.duplicate_plan(owner(), second, %{name: "Version 3 draft"})
    :ok = Targets.set_cash_target(owner(), portfolio.id, Decimal.new("0.10"))

    cap = %{
      subject_type: "security",
      security_id: stock.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard"
    }

    then = Date.add(Clock.today(), -10)
    loose = Map.merge(cap, %{threshold: "12", valid_from: then})
    rule = policy_rule!(world, "Acme at most 10 %", loose, today: then)
    {:ok, _version} = PolicyRules.add_version(owner(), rule, cap)

    policy_rule!(world, "Crypto in band", %{
      subject_type: "category",
      classification_id: tree.id,
      category_id: crypto.id,
      measure: "drift",
      kind: "band",
      lower: "-3",
      upper: "3",
      severity: "warn"
    })
  end

  # What an agent records between two imports.
  defp calendar_and_log!(%{coin: coin, stock: stock}) do
    for note <- [
          %{security_id: stock.id, kind: "thesis", body: "core holding", conviction: "high"},
          %{security_id: coin.id, kind: "evidence", body: "custody audit pending"}
        ] do
      said = %{author: "agent", source_quality: "primary", as_of: ~D[2026-07-01]}
      {:ok, _note} = Knowledge.append_note(owner(), Map.merge(note, said))
    end

    for event <- [
          %{security_id: stock.id, kind: "earnings", date: ~D[2026-11-04], timing: "exact"},
          %{
            security_id: coin.id,
            kind: "lockup_expiry",
            date: ~D[2026-12-01],
            date_end: ~D[2026-12-31],
            timing: "window"
          }
        ] do
      {:ok, _event} = Events.create_event(owner(), Map.put(event, :source_quality, "primary"))
    end
  end

  defp export(name), do: parse!(fixture!(name), name)

  # The tables whose rows differ from `before`, by name.
  defp changed_since(before) do
    now = fingerprint()
    for table <- Enum.sort(Map.keys(now)), now[table] != before[table], do: table
  end

  defp owner, do: Actor.owner_ui()
end
