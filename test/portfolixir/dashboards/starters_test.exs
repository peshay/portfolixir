defmodule Portfolixir.Dashboards.StartersTest do
  # Sprint 32 S3 (ADR-0062's amendment of 2026-11-25, point 5; I57; board
  # ux-design-2026-11-25-sprint32/02 A): each template marked as a starter
  # is stored once, on the first start of the release that brings it, by a
  # boot task under the system actor, journaled, and recorded in a seed
  # table by its key, so a starter the operator deleted is never stored
  # again. An instance that already stores a dashboard counts „Überblick“
  # as seeded. A read still never writes
  # (test/portfolixir/dashboards/dashboard_test.exs keeps Sprint 31's).
  #
  # async: false -- the refusals below are a trigger installed on
  # `dashboards` or `dashboard_seeds` inside the test's own sandbox
  # transaction, and creating a trigger locks its table against every
  # concurrent writer until the test ends; the boot step's test also sets
  # the application's configuration, which every process reads.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog

  require Logger

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Seed
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Journal

  # The starters of this release, in the menu's order: „Überblick“ and,
  # since Sprint 32 W2 to W4, „Bestände“, „Allokation & Ziele“,
  # „Snapshots“ and „Risiko“; since Sprint 42 T3 and P2 „Steuern“ and
  # „Prognosen“.
  @starters ~w(overview holdings allocation_targets snapshots risk taxes predictions)

  # The starters the releases up to Sprint 41 stored (Sprint 32 W1 to W4).
  @until_sprint41 ~w(overview holdings allocation_targets snapshots risk)

  defp seeds, do: Seed |> Repo.all() |> Enum.map(& &1.template_key) |> Enum.sort()

  defp journaled(type), do: Journal.list_entries(resource_type: type)

  # The database refuses every insert into `table` for the rest of the
  # test's transaction: as a check constraint the write's changeset names
  # (`constraint`, answered as a changeset error), or, without one, as an
  # error no changeset knows (raised). Rolled back with the test.
  defp refuse_inserts_into!(table, constraint \\ nil) do
    raise_clause =
      if constraint,
        do: "USING ERRCODE = 'check_violation', CONSTRAINT = '#{constraint}'",
        else: ""

    Repo.query!("""
    CREATE FUNCTION synthetic_refused_#{table}() RETURNS trigger LANGUAGE plpgsql AS $$
    BEGIN
      RAISE EXCEPTION 'synthetic refusal of an insert into #{table}' #{raise_clause};
    END
    $$
    """)

    Repo.query!("""
    CREATE TRIGGER synthetic_refused_#{table} BEFORE INSERT ON #{table}
    FOR EACH ROW EXECUTE FUNCTION synthetic_refused_#{table}()
    """)

    :ok
  end

  defp allow_inserts_into!(table) do
    Repo.query!("DROP TRIGGER synthetic_refused_#{table} ON #{table}")
    :ok
  end

  # User story:
  # As the operator updating to a release that brings starter dashboards,
  # I want each stored once, as mine from then on, and never brought back
  # once I deleted it,
  # so that the update gives me the screens as dashboards without undoing
  # what I chose.
  #
  # Acceptance criteria:
  # - The starters are the templates marked so; in this release
  #   „Überblick“, „Bestände“, „Allokation & Ziele“, „Snapshots“ and
  #   „Risiko“ (Sprint 32 W1 to W4), and „Steuern“ and „Prognosen“
  #   after „Risiko“ (Sprint 42 T3, P2).
  # - On an instance with no dashboard, a run stores each as a copy (its
  #   template_key recorded), journaled under the system actor
  #   „dashboard_starters“, and records each key in the seed table, the
  #   records journaled too.
  # - A second run stores nothing and journals nothing.
  # - After the operator deleted a starter, the run (the task restarted)
  #   stores nothing again.
  test "a starter is stored once, and a deleted one never again" do
    assert Enum.map(Templates.starters(), & &1.key) == @starters

    assert {:ok, %{stored: @starters, counted: []}} = Starters.seed()

    stored_all = Dashboards.list_dashboards()
    assert Enum.map(stored_all, & &1.template_key) == @starters
    [%Dashboard{name: "Overview"} = stored | _others] = stored_all

    for dashboard <- stored_all do
      {:ok, template} = Templates.fetch(dashboard.template_key)
      assert dashboard.layout == template.layout
      assert dashboard.name == template.title
    end

    assert seeds() == Enum.sort(@starters)

    creates = Journal.list_entries(resource_type: "dashboard")
    assert length(creates) == length(@starters)

    for create <- creates do
      assert {create.operation, create.actor_type, create.actor_label} ==
               {:create, :system_job, "dashboard_starters"}
    end

    records = Journal.list_entries(resource_type: "dashboard_seed")

    assert Enum.sort(Enum.map(records, &{&1.operation, &1.after["template_key"]})) ==
             Enum.sort(Enum.map(@starters, &{:create, &1}))

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()
    assert length(Dashboards.list_dashboards()) == length(@starters)

    {:ok, _} = Dashboards.delete_dashboard(Actor.owner_ui(), stored.id)

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()
    assert Enum.map(Dashboards.list_dashboards(), & &1.template_key) == tl(@starters)

    assert length(Journal.list_entries(resource_type: "dashboard")) ==
             length(@starters) + 1

    assert length(Journal.list_entries(resource_type: "dashboard_seed")) == length(@starters)
  end

  # User story:
  # As the operator who already made a dashboard before the update,
  # I want „Überblick“ not stored a second time beside mine,
  # so that the update does not add what I already have (ADR-0062's
  # amendment of 2026-11-25, point 5).
  #
  # Acceptance criteria:
  # - With one dashboard stored, the run stores no „Überblick“ and
  #   records it as seeded (counted); the other starters are stored beside
  #   the operator's (Sprint 32 W2), each recorded.
  test "an instance that stores a dashboard counts „Überblick“ as seeded" do
    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Meins"})

    assert {:ok, %{stored: tl(@starters), counted: ["overview"]}} == Starters.seed()
    assert [^mine | others] = Dashboards.list_dashboards()
    assert Enum.map(others, & &1.template_key) == tl(@starters)
    assert seeds() == Enum.sort(@starters)

    assert length(Journal.list_entries(resource_type: "dashboard")) ==
             1 + length(tl(@starters))
  end

  # User story:
  # As the operator whose instance starts,
  # I want the boot to seed the starters unless the configuration turns it
  # off, and never stop the boot,
  # so that the update needs nothing from me.
  #
  # Acceptance criteria:
  # - `seed_on_boot/0` with `:seed_starters_on_boot` false stores nothing;
  #   with it true it seeds; it answers :ok either way.
  # - `Portfolixir.Application.after_start/0` names it among its steps.
  test "the boot step is gated by its configuration and wired into the start" do
    original = Application.get_env(:portfolixir, :seed_starters_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_starters_on_boot, original) end)

    Application.put_env(:portfolixir, :seed_starters_on_boot, false)
    assert Starters.seed_on_boot() == :ok
    assert Dashboards.list_dashboards() == []

    Application.put_env(:portfolixir, :seed_starters_on_boot, true)
    assert Starters.seed_on_boot() == :ok
    assert Enum.map(Dashboards.list_dashboards(), & &1.template_key) == @starters

    source = File.read!("lib/portfolixir/application.ex")
    assert source =~ "alias Portfolixir.Dashboards.Starters"
    assert source =~ "Starters.seed_on_boot()"
  end

  # „Überblick“ as the releases up to Sprint 33 stored it: four S in the
  # first row, Snapshots S beside the sale review.
  @overview_until_sprint33 Portfolixir.DashboardFixtures.overview_until_sprint33_layout()

  # User story (ADR-0062's amendment of 2026-12-03, point 4; Sprint 34 C5):
  # As the operator whose instance stored „Überblick“ before this release,
  # I want my copy to keep its widgets after the update, while a new one
  # from the gallery takes the template's new layout,
  # so that the update never rearranges a dashboard that is mine.
  #
  # Acceptance criteria:
  # - The template's layout is no longer the one the releases up to
  #   Sprint 33 stored.
  # - A copy of „Überblick“ stored in that layout, recorded as seeded, is
  #   read after the release's boot step with its items unchanged, item by
  #   item; the step stores no second „Überblick“ and journals no update of
  #   the copy.
  # - A copy made now („Neues Dashboard“ from the gallery,
  #   `Dashboards.copy_template/3`) takes the template's new layout.
  test "a stored „Überblick“ keeps its items after the release's boot; a new copy takes the new layout" do
    original = Application.get_env(:portfolixir, :seed_starters_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_starters_on_boot, original) end)
    Application.put_env(:portfolixir, :seed_starters_on_boot, true)

    {:ok, template} = Templates.fetch("overview")
    refute template.layout == @overview_until_sprint33

    # The earlier release's boot: the copy stored and recorded.
    {:ok, stored} =
      Dashboards.copy_template(Actor.system_job("dashboard_starters"), "overview", %{})

    Repo.transaction(fn ->
      Repo.query!("SELECT set_config('portfolixir.journal_actor', 'system_job:test', true)")

      Repo.query!("UPDATE dashboards SET layout = $1 WHERE id = $2", [
        @overview_until_sprint33,
        stored.id
      ])
    end)

    {:ok, _seed} = Repo.insert(Seed.changeset("overview", DateTime.utc_now()))
    updates_before = Enum.count(journaled("dashboard"), &(&1.operation == :update))

    assert Starters.seed_on_boot() == :ok

    read = Dashboards.get_dashboard(stored.id)
    assert read.layout == @overview_until_sprint33
    assert read.template_key == "overview"

    assert Enum.count(Dashboards.list_dashboards(), &(&1.template_key == "overview")) == 1
    assert Enum.count(journaled("dashboard"), &(&1.operation == :update)) == updates_before

    {:ok, fresh} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    assert fresh.layout == template.layout
  end

  # User story:
  # As the operator reading the instance's log after an update,
  # I want the start to say which starters it stored or counted, and to
  # say nothing on a start that had nothing to do,
  # so that the log shows what the update did without repeating it on
  # every restart.
  #
  # Acceptance criteria:
  # - The first boot step logs the starters stored (each of `@starters`)
  #   and counted (none) at info.
  # - The next one stores nothing and logs nothing about the starters.
  test "the boot step logs what it stored, and nothing on a start with nothing to do" do
    original = Application.get_env(:portfolixir, :seed_starters_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_starters_on_boot, original) end)
    Application.put_env(:portfolixir, :seed_starters_on_boot, true)
    # The test environment logs from warning up; the run's info is read.
    Logger.put_module_level(Starters, :info)
    on_exit(fn -> Logger.delete_module_level(Starters) end)

    first = capture_log([level: :info], fn -> assert Starters.seed_on_boot() == :ok end)
    assert first =~ "starter dashboards: stored #{inspect(@starters)}, counted []"

    again = capture_log([level: :info], fn -> assert Starters.seed_on_boot() == :ok end)
    refute again =~ "starter dashboards"
    assert length(Dashboards.list_dashboards()) == length(@starters)
  end

  # User story:
  # As the operator whose database refuses a starter's write,
  # I want the run to store nothing at all and the start to go on,
  # so that no half-seeded state is left and the next start tries again.
  #
  # Acceptance criteria:
  # - The dashboard's insert refused: `seed/1` answers {:error, changeset}
  #   naming the refused field; no dashboard, no seed record, no journal
  #   entry.
  # - The boot step answers :ok and logs a warning „not seeded“.
  # - The record's insert refused after the dashboard was stored: the
  #   dashboard is taken back with it — nothing stored, nothing recorded,
  #   nothing journaled —, so the next start cannot store it twice.
  # - Once the database takes the writes again, the next run stores each
  #   starter once.
  test "a refused write stores and records nothing, and the next start tries again" do
    original = Application.get_env(:portfolixir, :seed_starters_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_starters_on_boot, original) end)
    Application.put_env(:portfolixir, :seed_starters_on_boot, true)

    refuse_inserts_into!("dashboards", "dashboards_template_key_check")

    assert {:error, %Ecto.Changeset{} = refused} = Starters.seed()
    assert Keyword.has_key?(refused.errors, :template_key)
    assert Dashboards.list_dashboards() == []
    assert seeds() == []
    assert journaled("dashboard") == []

    log = capture_log(fn -> assert Starters.seed_on_boot() == :ok end)
    assert log =~ "starter dashboards not seeded"
    assert seeds() == []

    allow_inserts_into!("dashboards")
    refuse_inserts_into!("dashboard_seeds", "dashboard_seeds_template_key_check")

    assert {:error, %Ecto.Changeset{} = unrecorded} = Starters.seed()
    assert Keyword.has_key?(unrecorded.errors, :template_key)
    assert Dashboards.list_dashboards() == []
    assert seeds() == []
    assert journaled("dashboard") == []
    assert journaled("dashboard_seed") == []

    allow_inserts_into!("dashboard_seeds")

    assert {:ok, %{stored: @starters, counted: []}} == Starters.seed()
    assert Enum.map(Dashboards.list_dashboards(), & &1.template_key) == @starters
    assert seeds() == Enum.sort(@starters)
  end

  # User story:
  # As the operator whose instance starts while its database fails in a
  # way no write expects,
  # I want the start to go on and the failure logged,
  # so that a starter never stops the instance.
  #
  # Acceptance criteria:
  # - An error the run does not answer as a refusal (raised by the
  #   database) is logged as a warning „not seeded“ with its message; the
  #   boot step answers :ok, and nothing is stored.
  test "an error the run does not expect is logged, never raised" do
    original = Application.get_env(:portfolixir, :seed_starters_on_boot)
    on_exit(fn -> Application.put_env(:portfolixir, :seed_starters_on_boot, original) end)
    Application.put_env(:portfolixir, :seed_starters_on_boot, true)

    refuse_inserts_into!("dashboards")

    log = capture_log(fn -> assert Starters.seed_on_boot() == :ok end)
    assert log =~ "starter dashboards not seeded"
    assert log =~ "synthetic refusal of an insert into dashboards"
    assert Dashboards.list_dashboards() == []
    assert seeds() == []
  end

  # --- S42 T3 begin ---
  # Sprint 42 T3 (ADR-0062's amendment of 2026-12-13, point 2, and of
  # 2026-12-17, point 5; plan D-6): the release that brings „Steuern“.
  # An instance from Sprint 41 as its boot left it: „Überblick“ first,
  # then a dashboard of the operator's own, the four starters of Wealth's
  # tabs stored at „Überblick“'s position, as the boot stores them, and
  # the five recorded.
  defp stored_until_sprint41! do
    actor = Actor.system_job("dashboard_starters")
    {:ok, overview} = Dashboards.copy_template(actor, "overview", %{})
    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Meins"})

    for key <- tl(@until_sprint41) do
      {:ok, _copy} = Dashboards.copy_template(actor, key, %{}, position: overview.position)
    end

    # The seed table is armed with the journal guard: its rows go only
    # under an actor, as the earlier boot wrote them.
    {:ok, _} =
      Repo.transaction(fn ->
        Repo.query!("SELECT set_config('portfolixir.journal_actor', 'system_job:test', true)")

        for key <- @until_sprint41,
            do: {:ok, _seed} = Repo.insert(Seed.changeset(key, DateTime.utc_now()))
      end)

    mine
  end

  # User story:
  # As the operator updating to the release that brings the tab „Steuern“
  # as a dashboard,
  # I want it stored once, right after „Risiko“, and never brought back
  # once I deleted it,
  # so that the update gives me the tab as a dashboard without undoing
  # what I chose.
  #
  # Acceptance criteria:
  # - „Steuern“ (`taxes`) is a starter after „Risiko“; what it lists is the
  #   table of the tabs' starters below.
  # - On a fresh instance the run stores it after „Risiko“ under the
  #   system actor, journaled, and records it; a second run stores
  #   nothing.
  # - Deleted by the operator, the next run does not store it again.
  test "„Steuern“ is stored once after „Risiko“, and a deleted one never again" do
    assert {:ok, %{stored: @starters, counted: []}} = Starters.seed()

    keys = Enum.map(Dashboards.list_dashboards(), & &1.template_key)
    assert Enum.drop_while(keys, &(&1 != "risk")) == ["risk", "taxes", "predictions"]
    assert "taxes" in seeds()

    [create] =
      Enum.filter(journaled("dashboard"), &(&1.after["template_key"] == "taxes"))

    assert {create.operation, create.actor_type, create.actor_label} ==
             {:create, :system_job, "dashboard_starters"}

    assert Enum.any?(journaled("dashboard_seed"), &(&1.after["template_key"] == "taxes"))

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()

    [taxes] = Enum.filter(Dashboards.list_dashboards(), &(&1.template_key == "taxes"))
    {:ok, _} = Dashboards.delete_dashboard(Actor.owner_ui(), taxes.id)

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()
    refute "taxes" in Enum.map(Dashboards.list_dashboards(), & &1.template_key)
  end

  # User story:
  # As the operator whose instance stores the dashboards of earlier
  # releases, mine among them,
  # I want „Steuern“ stored once beside them, at „Überblick“'s position
  # after the starters before it,
  # so that the menu reads like the tabs and my own dashboards stay after
  # them.
  #
  # Acceptance criteria:
  # - With the five starters up to Sprint 41 stored and recorded and a
  #   dashboard of the operator's own, the run stores „Steuern“ and
  #   „Prognosen“ (P2) alone, counts nothing, and records them.
  # - The dashboards read Überblick, Bestände, Allokation & Ziele,
  #   Snapshots, Risiko, Steuern, Prognosen, then the operator's own.
  test "an instance with dashboards gets „Steuern“ at „Überblick“'s position, after the starters before it" do
    mine = stored_until_sprint41!()

    assert {:ok, %{stored: ["taxes", "predictions"], counted: []}} == Starters.seed()

    assert Enum.map(Dashboards.list_dashboards(), &{&1.template_key, &1.id}) ==
             Enum.map(@until_sprint41 ++ ["taxes", "predictions"], &{&1, id_of(&1)}) ++
               [{nil, mine.id}]

    assert seeds() == Enum.sort(@starters)
    assert {:ok, %{stored: [], counted: []}} == Starters.seed()
  end

  defp id_of(key),
    do: Enum.find(Dashboards.list_dashboards(), &(&1.template_key == key)).id

  # --- S42 T3 end ---

  # --- S42 P2 begin ---
  # User story:
  # As the operator updating to the release that brings the tab
  # „Prognosen“ as a dashboard,
  # I want it stored once, right after „Steuern“, and never brought back
  # once I deleted it,
  # so that the update gives me the report as a dashboard without undoing
  # what I chose (ADR-0062, amendments of 2026-12-13, point 2, and of
  # 2026-12-17, point 5; Sprint 42 P2).
  #
  # Acceptance criteria:
  # - „Prognosen“ (`predictions`) is the last starter, after „Steuern“; what
  #   it lists is the table of the tabs' starters below.
  # - On a fresh instance the run stores it after „Steuern“ under the
  #   system actor, journaled, and records it; a second run stores
  #   nothing.
  # - Deleted by the operator, the next run does not store it again.
  test "„Prognosen“ is stored once after „Steuern“, and a deleted one never again" do
    assert {:ok, %{stored: @starters, counted: []}} = Starters.seed()

    keys = Enum.map(Dashboards.list_dashboards(), & &1.template_key)
    assert Enum.drop_while(keys, &(&1 != "taxes")) == ["taxes", "predictions"]
    assert "predictions" in seeds()

    [create] =
      Enum.filter(journaled("dashboard"), &(&1.after["template_key"] == "predictions"))

    assert {create.operation, create.actor_type, create.actor_label} ==
             {:create, :system_job, "dashboard_starters"}

    assert Enum.any?(journaled("dashboard_seed"), &(&1.after["template_key"] == "predictions"))

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()

    [predictions] =
      Enum.filter(Dashboards.list_dashboards(), &(&1.template_key == "predictions"))

    {:ok, _} = Dashboards.delete_dashboard(Actor.owner_ui(), predictions.id)

    assert {:ok, %{stored: [], counted: []}} = Starters.seed()
    refute "predictions" in Enum.map(Dashboards.list_dashboards(), & &1.template_key)
  end

  # User story:
  # As the operator whose instance already stores „Steuern“ and my own
  # dashboards,
  # I want „Prognosen“ stored once beside them, after „Steuern“ and before
  # mine,
  # so that the menu reads like the tabs.
  #
  # Acceptance criteria:
  # - On an instance as a release with „Steuern“ alone left it (the six
  #   starters stored at „Überblick“'s position and recorded, the
  #   operator's own after „Überblick“), the run stores „Prognosen“ alone,
  #   counts nothing, and records it; the dashboards read the six
  #   starters, „Prognosen“, then the operator's own.
  test "an instance that stores „Steuern“ gets „Prognosen“ after it, before the operator's own" do
    mine = stored_until_sprint41!()

    # A start of a release with „Steuern“ alone: stored at „Überblick“'s
    # position, as the boot stores it, and recorded.
    actor = Actor.system_job("dashboard_starters")
    position = Dashboards.get_dashboard(id_of("overview")).position
    {:ok, _taxes} = Dashboards.copy_template(actor, "taxes", %{}, position: position)

    {:ok, _} =
      Repo.transaction(fn ->
        Repo.query!("SELECT set_config('portfolixir.journal_actor', 'system_job:test', true)")
        {:ok, _seed} = Repo.insert(Seed.changeset("taxes", DateTime.utc_now()))
      end)

    assert {:ok, %{stored: ["predictions"], counted: []}} == Starters.seed()

    assert Enum.map(Dashboards.list_dashboards(), & &1.template_key) ==
             @until_sprint41 ++ ["taxes", "predictions", nil]

    assert List.last(Dashboards.list_dashboards()).id == mine.id
    assert seeds() == Enum.sort(@starters)
  end

  # --- S42 P2 end ---

  # User story (ADR-0062's amendment of 2026-11-25, point 5):
  # As the operator after the update,
  # I want each tab of Wealth among my dashboards, listing the tab's
  # sections,
  # so that the tab is there as a dashboard I can change piece by piece.
  #
  # Acceptance criteria:
  # - Each is a starter that asks for no scope and is offered, its sections
  #   in the tab's order, each a „Zeile“, one under the other.
  # - Its title is the tab's, in German too.
  # („Bestände“ is test/portfolixir/dashboards/holdings_starter_test.exs.)
  test "a tab's starter lists the tab's sections in order, each a row" do
    for {key, title, german, kinds} <- [
          {"allocation_targets", "Allocation & targets", "Allokation & Ziele",
           ~w(summary_line allocation)},
          {"snapshots", "Snapshots", "Snapshots", ~w(snapshot_comparison snapshot_list)},
          {"risk", "Risk", "Risiko",
           ~w(own_rules key_figures crash_section top_holdings concentration asset_class_limits)},
          {"taxes", "Taxes", "Steuern", ~w(tax_budget tax_statements)},
          {"predictions", "Predictions", "Prognosen", ~w(prediction_calibration prediction_list)}
        ] do
      {:ok, template} = Templates.fetch(key)
      assert {key, template.starter, template.asks_scope} == {key, true, false}

      assert {key, template.title, in_german(fn -> Templates.title(key) end)} ==
               {key, title, german}

      assert Templates.offered([template]) == [template]

      assert {key, Enum.map(template.layout, &{&1["kind"], &1["size"], &1["col"], &1["row"]})} ==
               {key, for({kind, row} <- Enum.with_index(kinds, 1), do: {kind, "row", 1, row})}
    end
  end

  # User story (the S32 closing act):
  # As the operator whose page speaks German,
  # I want a starter named in the page's language until I rename it, and my
  # own name shown as I wrote it in every language,
  # so that the screens speak one language and a rename is never translated
  # away.
  #
  # Acceptance criteria:
  # - Stored as „Overview“ it is shown as „Überblick“ on a German page.
  # - Renamed, it shows the name it was given, and so does a dashboard of the
  #   operator's own that is called „Overview“.
  # - The name the gallery suggests is free of both the stored and the shown
  #   one.
  test "a starter is shown in the page's language until it is renamed" do
    {:ok, _seeded} = Starters.seed()
    [overview | _others] = Dashboards.list_dashboards()

    shown = fn dashboard ->
      {Dashboards.display_name(dashboard),
       in_german(fn -> Dashboards.display_name(dashboard) end)}
    end

    assert {overview.name, shown.(overview)} == {"Overview", {"Overview", "Überblick"}}
    assert in_german(fn -> Dashboards.suggested_name("Überblick") end) == "Überblick (2)"
    assert in_german(fn -> Dashboards.suggested_name("Overview") end) == "Overview (2)"

    {:ok, renamed} = Dashboards.rename_dashboard(Actor.owner_ui(), overview.id, "Mein Blick")
    assert shown.(renamed) == {"Mein Blick", "Mein Blick"}

    {:ok, own} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Overview"})
    assert shown.(own) == {"Overview", "Overview"}
  end

  defp in_german(fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fun)
end
