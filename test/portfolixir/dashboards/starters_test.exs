defmodule Portfolixir.Dashboards.StartersTest do
  # `Dashboards.Starters` (ADR-0062's amendment of 2026-11-25, point 5; I57):
  # each template marked as a starter is stored once, on the first start of the
  # release that brings it, by a boot task under the system actor, journaled,
  # and recorded in a seed table by its key, so a starter the operator deleted
  # is never stored again. An instance that already stores a dashboard counts
  # „Überblick“ as seeded. What a starter holds is templates_test.exs; that a
  # release's boot takes this step is application_boot_warnings_test.exs.
  #
  # async: false -- the refusals below are a trigger installed on
  # `dashboards` or `dashboard_seeds` inside the test's own sandbox
  # transaction, and creating a trigger locks its table against every
  # concurrent writer until the test ends; the boot step's tests also set
  # the application's configuration, which every process reads.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog
  import Portfolixir.DashboardFixtures, only: [fill_menu!: 1, overview_until_sprint33_layout: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2, under_actor!: 1]

  require Logger

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Seed
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Journal

  # The starters of this release, in the menu's order.
  @starters ~w(overview holdings allocation_targets snapshots risk taxes predictions cashflow)

  # The starters the releases up to Sprint 41 stored, and those up to Sprint 44.
  @until_sprint41 ~w(overview holdings allocation_targets snapshots risk)
  @until_sprint44 @until_sprint41 ++ ~w(taxes predictions)

  # The switch and the log level as a release has them: it sets no switch, and
  # the test environment, which turns the step off, logs from warning up.
  defp as_a_release! do
    switch = Application.fetch_env!(:portfolixir, :seed_starters_on_boot)
    Application.delete_env(:portfolixir, :seed_starters_on_boot)
    Logger.put_module_level(Starters, :info)

    on_exit(fn ->
      Application.put_env(:portfolixir, :seed_starters_on_boot, switch)
      Logger.delete_module_level(Starters)
    end)
  end

  # What the boot step logs; it answers :ok whatever happens.
  defp boot, do: capture_log([level: :info], fn -> assert Starters.seed_on_boot() == :ok end)

  defp stored, do: Enum.map(Dashboards.list_dashboards(), & &1.template_key)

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
  # - The starters are the templates marked so, in the menu's order.
  # - On an instance with no dashboard, a run stores each as a copy (its
  #   template_key recorded), journaled under the system actor
  #   „dashboard_starters“, and records each key in the seed table, the
  #   records journaled too.
  # - A second run stores nothing and journals nothing.
  # - After the operator deleted some, the first, one between and the last, the
  #   run (the task restarted) stores nothing again.
  test "a starter is stored once, and a deleted one never again" do
    assert Enum.map(Templates.starters(), & &1.key) == @starters
    assert Starters.seed() == {:ok, %{stored: @starters, counted: []}}
    assert stored() == @starters

    for dashboard <- Dashboards.list_dashboards() do
      {:ok, template} = Templates.fetch(dashboard.template_key)
      assert {dashboard.name, dashboard.layout} == {template.title, template.layout}
    end

    # What the boot wrote, and under whom; the journal lists the newest first.
    by_the_boot = fn type ->
      for entry <- Enum.reverse(journaled(type)),
          do: {entry.after["template_key"], entry.operation, entry.actor_type, entry.actor_label}
    end

    creates = for key <- @starters, do: {key, :create, :system_job, "dashboard_starters"}
    assert seeds() == Enum.sort(@starters)
    assert by_the_boot.("dashboard") == creates
    assert by_the_boot.("dashboard_seed") == creates

    assert Starters.seed() == {:ok, %{stored: [], counted: []}}
    assert stored() == @starters

    deleted = ~w(overview taxes cashflow)

    for dashboard <- Dashboards.list_dashboards(),
        dashboard.template_key in deleted,
        do: {:ok, _deleted} = Dashboards.delete_dashboard(Actor.owner_ui(), dashboard.id)

    assert Starters.seed() == {:ok, %{stored: [], counted: []}}
    assert stored() == @starters -- deleted
    assert length(journaled("dashboard")) == length(@starters) + length(deleted)
    assert length(journaled("dashboard_seed")) == length(@starters)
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
  #   the operator's, each recorded.
  test "an instance that stores a dashboard counts „Überblick“ as seeded" do
    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Meins"})

    assert {:ok, %{stored: tl(@starters), counted: ["overview"]}} == Starters.seed()
    assert [^mine | others] = Dashboards.list_dashboards()
    assert Enum.map(others, & &1.template_key) == tl(@starters)
    assert seeds() == Enum.sort(@starters)

    assert length(journaled("dashboard")) == 1 + length(tl(@starters))
  end

  # User story:
  # As the operator whose instance starts, reading its log after an update,
  # I want the boot to store the starters unless the configuration turns it
  # off, and to say what it did, and nothing on a start with nothing to do,
  # so that the update needs nothing from me and the log does not repeat it on
  # every restart.
  #
  # Acceptance criteria:
  # - With `:seed_starters_on_boot` false the step stores and logs nothing.
  # - Without the switch, as a release starts, the first step logs the
  #   starters stored and counted at info; the next one stores nothing and logs
  #   nothing about them.
  test "the boot step stores the starters unless it is off, and logs only what it did" do
    as_a_release!()

    Application.put_env(:portfolixir, :seed_starters_on_boot, false)
    refute boot() =~ "starter dashboards"
    assert stored() == []

    Application.delete_env(:portfolixir, :seed_starters_on_boot)
    assert boot() =~ "[info] starter dashboards: stored #{inspect(@starters)}, counted []"
    assert stored() == @starters

    refute boot() =~ "starter dashboards"
    assert stored() == @starters
  end

  # User story:
  # As the operator whose menu is nearly full,
  # I want a starter that finds no room named and tried again later,
  # so that the limit holds and no starter is lost.
  #
  # Acceptance criteria:
  # - With one place left, the first starter takes it; each other is named in a
  #   warning and neither stored nor recorded.
  # - Once a place is free, the next start stores the next one.
  test "a starter without room is named, not recorded, and stored once there is room" do
    as_a_release!()

    [first | _others] = fill_menu!(49)

    log = boot()
    assert log =~ ~s(stored ["holdings"], counted ["overview"])

    for key <- @starters -- ~w(overview holdings),
        do: assert(log =~ "[warning] starter dashboard #{key} not stored", key)

    assert length(stored()) == 50
    assert seeds() == ~w(holdings overview)

    {:ok, _} = Dashboards.delete_dashboard(Actor.owner_ui(), first.id)
    assert boot() =~ ~s(stored ["allocation_targets"], counted [])
  end

  # User story (ADR-0062's amendment of 2026-12-03, point 4):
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
    as_a_release!()
    earlier = overview_until_sprint33_layout()
    {:ok, template} = Templates.fetch("overview")
    refute template.layout == earlier

    # The earlier release's boot: the copy stored and recorded.
    {:ok, %{id: id}} =
      Dashboards.copy_template(Actor.system_job("dashboard_starters"), "overview", %{})

    overwrite!(Dashboards.get_dashboard(id), layout: earlier)
    record!(["overview"])

    boot()

    assert %{layout: ^earlier, template_key: "overview"} = Dashboards.get_dashboard(id)
    assert Enum.count(stored(), &(&1 == "overview")) == 1
    refute Enum.any?(journaled("dashboard"), &(&1.operation == :update))

    {:ok, fresh} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    assert fresh.layout == template.layout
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
    as_a_release!()

    refuse_inserts_into!("dashboards", "dashboards_template_key_check")

    assert {:error, %Ecto.Changeset{} = refused} = Starters.seed()
    assert Keyword.has_key?(refused.errors, :template_key)
    assert stored() == []
    assert seeds() == []
    assert journaled("dashboard") == []

    assert boot() =~ "[warning] starter dashboards not seeded"
    assert seeds() == []

    allow_inserts_into!("dashboards")
    refuse_inserts_into!("dashboard_seeds", "dashboard_seeds_template_key_check")

    assert {:error, %Ecto.Changeset{} = unrecorded} = Starters.seed()
    assert Keyword.has_key?(unrecorded.errors, :template_key)
    assert stored() == []
    assert seeds() == []
    assert journaled("dashboard") == []
    assert journaled("dashboard_seed") == []

    allow_inserts_into!("dashboard_seeds")

    assert {:ok, %{stored: @starters, counted: []}} == Starters.seed()
    assert stored() == @starters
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
    as_a_release!()

    refuse_inserts_into!("dashboards")

    log = boot()
    assert log =~ "[warning] starter dashboards not seeded"
    assert log =~ "synthetic refusal of an insert into dashboards"
    assert stored() == []
    assert seeds() == []
  end

  # Records `keys` as an earlier release's boot recorded them.
  defp record!(keys) do
    under_actor!(fn ->
      for key <- keys, do: {:ok, _seed} = Repo.insert(Seed.changeset(key, DateTime.utc_now()))
    end)
  end

  # User story:
  # As the operator whose instance stores the dashboards of earlier
  # releases, mine among them,
  # I want the starters a release brings stored once beside them, at
  # „Überblick“'s position after the starters before it,
  # so that the menu reads like the tabs and my own dashboards stay after
  # them (ADR-0062's amendments of 2026-12-13, point 2, of 2026-12-17, point
  # 5, and the second of 2027-01-01, point 1).
  #
  # Acceptance criteria:
  # - An instance as Sprint 44 left it: „Überblick“, a dashboard of the
  #   operator's own, then the six starters that came after it at „Überblick“'s
  #   position, the seven recorded. The run stores „Cashflow“ alone, counts
  #   nothing, and records it.
  # - A starter the operator deleted before the update stays away.
  # - The dashboards read in the tabs' order, then the operator's own.
  test "an instance with dashboards gets the new starters after the earlier ones, before the operator's own" do
    actor = Actor.system_job("dashboard_starters")
    {:ok, overview} = Dashboards.copy_template(actor, "overview", %{})
    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Meins"})

    earlier =
      for key <- tl(@until_sprint44) do
        {:ok, copy} = Dashboards.copy_template(actor, key, %{}, position: overview.position)
        copy
      end

    record!(@until_sprint44)
    {[gone], earlier} = Enum.split_with(earlier, &(&1.template_key == "risk"))
    {:ok, _deleted} = Dashboards.delete_dashboard(Actor.owner_ui(), gone.id)

    assert Starters.seed() == {:ok, %{stored: ["cashflow"], counted: []}}

    assert stored() == (@starters -- ["risk"]) ++ [nil]
    ids = Enum.map(Dashboards.list_dashboards(), & &1.id)
    assert Enum.take(ids, 6) == Enum.map([overview | earlier], & &1.id)
    assert List.last(ids) == mine.id

    assert seeds() == Enum.sort(@starters)
    assert Starters.seed() == {:ok, %{stored: [], counted: []}}
  end

  # User story:
  # As the operator who put the menu in an order of my own,
  # I want a starter a later release brings stored right after „Überblick“,
  # so that an update neither moves what I ordered nor hides the new one behind
  # my own dashboards.
  #
  # Acceptance criteria:
  # - After a save moved the operator's dashboard first, which numbers the menu
  #   without a tie, the run stores the new starters right after the stored
  #   copy of „Überblick“, in the tabs' order; no other dashboard moves.
  test "a new starter follows „Überblick“ in a menu the operator ordered" do
    actor = Actor.system_job("dashboard_starters")
    {:ok, overview} = Dashboards.copy_template(actor, "overview", %{})

    for key <- tl(@until_sprint41),
        do: Dashboards.copy_template(actor, key, %{}, position: overview.position)

    {:ok, mine} = Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Meins"})
    record!(@until_sprint41)

    {:ok, _first} =
      Dashboards.replace_dashboard(
        Actor.owner_ui(),
        mine.id,
        %{"name" => "Meins", "layout" => [], "lock_version" => mine.lock_version},
        place: 1
      )

    ordered = Dashboards.list_dashboards()

    assert Enum.map(ordered, &{&1.template_key, &1.position}) ==
             Enum.zip([nil | @until_sprint41], 1..6)

    new = ~w(taxes predictions cashflow)
    assert {:ok, %{stored: ^new}} = Starters.seed()
    assert stored() == [nil, "overview"] ++ new ++ tl(@until_sprint41)
    assert Enum.reject(Dashboards.list_dashboards(), &(&1.template_key in new)) == ordered
  end
end
