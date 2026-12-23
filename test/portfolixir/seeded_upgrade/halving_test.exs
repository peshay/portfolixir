defmodule Portfolixir.SeededUpgrade.HalvingTest do
  # ADR-0059 §4 and ADR-0048's amendment of 2026-11-12 (Sprint 29 H1,
  # FR-58): the migrations that bind a security to a block chain and give an
  # event its chain height, one after the other, run once over the rows an
  # upgrading instance holds (docs/development/guide.md, "Upgrade migrations
  # over legacy rows"). Every value is synthetic.
  #
  # async: false -- see Portfolixir.SeededUpgrade, "Where the cases run".
  use ExUnit.Case, async: false

  import Portfolixir.SeededUpgrade, only: [insert!: 3]

  alias Portfolixir.SeededUpgrade

  @moduletag :seeded_upgrade

  # The migration before the binding, and the halving kind after it.
  @before_binding 20_261_112_153_000
  @halving_kind 20_261_112_200_100

  setup_all do
    %{upgrade: SeededUpgrade.upgrade!(from: @before_binding, to: @halving_kind, seed: &seed/1)}
  end

  # User story (ADR-0059 §4):
  # As the operator upgrading an instance that holds securities,
  # I want the binding column added without a guess,
  # so that every stored security reads unbound until I or my agent bind it.
  #
  # Acceptance criteria:
  # - Seeded with two securities, one of them a coin whose provider id is
  #   "bitcoin", the database migrates through the binding and both read
  #   halving_chain null.
  # - After the upgrade "bitcoin" is stored and "zcash" is refused by the
  #   database's check.
  @tag seeded_upgrade: 20_261_112_200_000
  test "the binding adds an unbound column and checks the registry's names",
       %{seeded_upgrade: migration, upgrade: upgrade} do
    assert migration in upgrade.migrated

    assert %{rows: [[nil], [nil]]} =
             SeededUpgrade.query!(upgrade, "SELECT halving_chain FROM securities ORDER BY id")

    assert refused_by(fn -> bind!(upgrade, "bitcoin") end) == nil
    assert refused_by(fn -> bind!(upgrade, "zcash") end) == "securities_halving_chain_check"
  end

  defp bind!(%{seeded: coin} = upgrade, chain) do
    SeededUpgrade.journaled!(upgrade, fn ->
      SeededUpgrade.query!(
        upgrade,
        "UPDATE securities SET halving_chain = $1 WHERE id = $2",
        [chain, coin]
      )
    end)
  end

  # User story (ADR-0048's amendment of 2026-11-12, items 1 and 2):
  # As the operator upgrading an instance whose calendar holds events,
  # I want the kind halving and its height added without touching them,
  # so that every stored event keeps its kind and a null height, and a
  # halving can only ever be stored with one height per security.
  #
  # Acceptance criteria:
  # - Seeded with an earnings and a guidance event, the database migrates
  #   through the halving kind; both keep their kind and read chain_height
  #   null.
  # - After the upgrade a halving at 840000 is stored; a second at the same
  #   height on the same security, a halving without a height and an
  #   earnings event with one are refused by the database.
  @tag seeded_upgrade: 20_261_112_200_100
  test "the halving kind keeps every stored event and holds one row per height",
       %{seeded_upgrade: migration, upgrade: upgrade} do
    assert migration in upgrade.migrated

    assert %{rows: [["earnings", nil], ["guidance_update", nil]]} =
             SeededUpgrade.query!(
               upgrade,
               "SELECT kind, chain_height FROM security_events ORDER BY kind"
             )

    for {name, kind, height, constraint} <- [
          {"a halving at its height", "halving", 840_000, nil},
          {"a second halving at the height", "halving", 840_000,
           "security_events_security_id_chain_height_index"},
          {"a halving without a height", "halving", nil, "security_events_chain_height_check"},
          {"another kind with a height", "earnings", 840_000,
           "security_events_chain_height_check"}
        ] do
      assert refused_by(fn -> insert_event!(upgrade, kind, height) end) == constraint, name
    end
  end

  defp insert_event!(%{seeded: coin} = upgrade, kind, height) do
    SeededUpgrade.journaled!(upgrade, fn ->
      insert!(upgrade, "security_events", [chain_height: height] ++ event(coin, kind))
    end)
  end

  # The constraint that refuses `write`; nil when the database takes it.
  defp refused_by(write) do
    write.()
    nil
  rescue
    error in Postgrex.Error -> error.postgres.constraint
  end

  # -- seeds: plain SQL, in the shape of the schema before the binding ---------

  # A coin with an earnings and a guidance event, beside a fund.
  defp seed(db) do
    coin = insert!(db, "securities", security("Coin", "bitcoin"))
    insert!(db, "securities", security("Fund", nil))

    for kind <- ["earnings", "guidance_update"],
        do: insert!(db, "security_events", event(coin, kind))

    coin
  end

  defp security(name, online_id),
    do: [name: name, currency_code: "EUR", provider: "coingecko", online_id: online_id]

  defp event(security, kind) do
    [
      security_id: security,
      kind: kind,
      date: ~D[2026-10-01],
      timing: "exact",
      source_quality: "primary"
    ]
  end
end
