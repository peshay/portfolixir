defmodule Portfolixir.LockRace.SettingsFirstWriteTest do
  # The journaled setting writes (#1356, Sprint 29's edge/order lens on
  # #1458; the crash benchmark's from ADR-0058 §1), raced on two real
  # connections by the lock-order harness (#996). With no setting stored,
  # the prior read's FOR UPDATE locks no row, so two first writes both read
  # "none", the later one replaces the first's value and its journal entry
  # still says there was nothing before. Each write now takes a transaction
  # advisory lock on the setting's key before the prior read, so the second
  # waits for the first's commit and its entry's before is the first's
  # after.
  #
  # `Portfolixir.LockTable` row 27 registers the lock: one key per setting,
  # taken before any row lock.
  #
  # async: false -- the races share a scratch database and the barrier's
  # limits. Every name and figure is synthetic.
  use ExUnit.Case, async: false

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Journal
  alias Portfolixir.LockRace
  alias Portfolixir.Repo
  alias Portfolixir.Settings
  alias Portfolixir.WorldFixtures

  @moduletag :lock_race

  setup_all do
    %{db: LockRace.database!()}
  end

  setup %{db: db} do
    Repo.put_dynamic_repo(db.repo)
    :ok
  end

  # A security the crash benchmark takes: one with a stored quote.
  defp index!(name) do
    security = WorldFixtures.create_security!(name: name, ticker: nil)

    {:ok, _count} =
      Quotes.upsert_many(security.id, [%{date: ~D[2020-02-19], close: "100", source: "manual"}])

    security.id
  end

  # User story (#1356; ADR-0054 §3, every write journaled; ADR-0058 §1):
  # As the operator reading the journal,
  # I want two writes of one setting, even the first two at once, to chain:
  # the later one's before is the earlier one's after,
  # so that the journal never claims a value replaced nothing.
  #
  # Acceptance criteria, for each setting that journals its writes:
  # - With no setting stored, a second writer waits for the first.
  # - The stored value is the second's; the second's entry names the
  #   first's value as its before.
  test "two first writes of a setting wait for each other and chain in the journal", %{db: db} do
    half = Decimal.new("0.5")
    [index_a, index_b] = for name <- ["A", "B"], do: index!("Synthetic Race Index #{name}")

    rows = [
      {"default_view_id", &Settings.set_default_view/2, {11, "11"}, {12, "12"}},
      {"news_cluster_window_hours", &Settings.set_news_cluster_window_hours/2, {24, "24"},
       {48, "48"}},
      {"news_cluster_similarity", &Settings.set_news_cluster_similarity/2, {half, "0.5"},
       {Decimal.new("0.75"), "0.75"}},
      {"crash_benchmark_security_id", &Settings.set_crash_benchmark/2, {index_a, "#{index_a}"},
       {index_b, "#{index_b}"}},
      {"period_quick_choice", &Settings.set_period_quick_choice(&1, &2, fn -> :ok end),
       {["ytd", "1y"], "ytd,1y"}, {["max"], "max"}}
    ]

    for {key, write, {first, first_stored}, {second, second_stored}} <- rows do
      LockRace.race!(
        db,
        {fn -> write.(Actor.owner_ui(), first) end, LockRace.query?("FOR UPDATE")},
        fn -> write.(Actor.api_token_rw("mcp"), second) end,
        row: key
      )

      entries =
        for entry <- Journal.list_entries(resource_type: "setting"), entry.after["key"] == key do
          {entry.before["value"], entry.after["value"]}
        end

      assert {key, entries} ==
               {key, [{first_stored, second_stored}, {nil, first_stored}]}

      assert {key, Settings.get(key)} == {key, second_stored}
    end
  end
end
