defmodule PortfolixirWeb.SnapshotsFormAddressTest do
  # Sprint 42 L1 (ADR-0062's amendment of 2026-12-17, point 3; board
  # ux-design-2026-12-17-sprint42/01 ②; the line „„Neuer Snapshot →“ lands
  # far above its form“ of the polish list #1358): a form lives on its
  # page, and a widget's link opens it. `/snapshots?form=new` opens the
  # page with the disclosure „Neuer Snapshot“ open, its first field
  # focused and brought into the window below the sticky top bar, as the
  # Tax page answers `?form=` since Sprint 42 T2. Opening writes nothing,
  # and a value outside the closed list opens the page as it is.
  # Synthetic data only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Snapshots

  defp world! do
    world = base_world(name: "Snapshot form")
    deposit!(world, "1000", Date.add(Clock.today(), -30))

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Vor dem Umbau",
        as_of: Date.add(Clock.today(), -10)
      })

    Map.put(world, :snapshot, snapshot)
  end

  # How a patch writes the history: `assert_patch/2` matches the client
  # proxy's message on its address alone, and that message carries the
  # patch's `kind` too (`:replace` for `push_patch(..., replace: true)`,
  # `:push` otherwise), as the browser's LiveView client receives it.
  defp patch_kind(view, to) do
    %{proxy: {ref, topic, _}} = view
    assert_receive {^ref, {:patch, ^topic, %{to: ^to, kind: kind}}}
    kind
  end

  defp save_new!(view, name) do
    view
    |> form("#snapshot-create-form",
      snapshot: %{name: name, as_of: Date.to_iso8601(Clock.today())}
    )
    |> render_submit()

    Enum.find(Snapshots.list_snapshots(), &(&1.name == name))
  end

  defp disclosure_open?(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("details.snapshot-create")
    |> Floki.attribute("open") != []
  end

  # User story:
  # As the operator who followed „Neuer Snapshot →“ from a dashboard,
  # I want the Snapshots page to open with its form „Neuer Snapshot“ open
  # and its first field focused in the window,
  # so that I name the snapshot at once instead of finding the
  # disclosure 1,283 px down the page.
  #
  # Acceptance criteria:
  # - `form=new` opens the disclosure „Neuer Snapshot“; its first field,
  #   the name (`#snapshot-create-name`), is the one the page brings into
  #   view and focuses (the layout's `phx:focus-into-view`); that it stops
  #   below the sticky top bar is test/browser/widget_links_arrive_test.
  # - The comparison still opens on the newest snapshot, as without
  #   `form`.
  # - Opening writes nothing.
  # - An unknown `form` opens the page as it is: the disclosure closed, no
  #   field focused.
  test "form=new opens the form „Neuer Snapshot“, its first field focused", %{conn: conn} do
    w = world!()

    {:ok, closed, _html} = live(conn, "/snapshots")
    refute disclosure_open?(closed)

    {:ok, view, _html} = live(conn, "/snapshots?form=new")

    assert disclosure_open?(view)

    assert has_element?(
             view,
             "details.snapshot-create #snapshot-create-form #snapshot-create-name"
           )

    assert has_element?(view, "[data-role='snapshot-row'].is-selected", w.snapshot.name)
    assert_push_event(view, "focus-into-view", %{id: "snapshot-create-name"})
    assert [_] = Snapshots.list_snapshots()
  end

  # User story (S42 closing act, lens 1 F2):
  # As the operator who opened „Neuer Snapshot“ by `?form=new`,
  # I want the form to close once the snapshot is saved, as the Tax
  # page's form does after a save,
  # so that the page shows the new snapshot's comparison, not the form
  # again.
  #
  # Acceptance criteria:
  # - After a valid save from `/snapshots?form=new` the disclosure „Neuer
  #   Snapshot“ is closed, and the new snapshot is stored and compared.
  test "a save from form=new closes the form", %{conn: conn} do
    world!()
    {:ok, view, _html} = live(conn, "/snapshots?form=new")
    assert disclosure_open?(view)

    view
    |> form("#snapshot-create-form",
      snapshot: %{name: "Nach dem Umbau", as_of: Date.to_iso8601(Clock.today())}
    )
    |> render_submit()

    assert [_, _] = Snapshots.list_snapshots()
    assert has_element?(view, "[data-role='snapshot-row'].is-selected", "Nach dem Umbau")
    refute disclosure_open?(view)
  end

  # User story (S42 closing act, UAT F-3):
  # As the operator who saved a snapshot from `?form=new`,
  # I want the browser's back to leave the page, not to reopen the empty
  # form „Neuer Snapshot“ I just saved,
  # so that the save is the end of the form's visit.
  #
  # Acceptance criteria:
  # - A save from `/snapshots?form=new` patches to the new snapshot's
  #   address, without `form`, replacing the form's address in the
  #   history (`kind: :replace`).
  # - A save from the disclosure opened by hand, on an address without
  #   `form`, patches as before (`kind: :push`): the comparison it leaves
  #   stays a step back.
  test "a save from form=new replaces that address in the history", %{conn: conn} do
    world = world!()

    {:ok, view, _html} = live(conn, "/snapshots?form=new")
    saved = save_new!(view, "Nach dem Umbau")
    assert patch_kind(view, "/snapshots?snapshot=#{saved.id}") == :replace

    {:ok, view, _html} = live(conn, "/snapshots?snapshot=#{world.snapshot.id}")
    saved = save_new!(view, "Nach dem Ausbau")
    assert patch_kind(view, "/snapshots?snapshot=#{saved.id}") == :push
  end

  test "an unknown form opens the page as it is", %{conn: conn} do
    world!()

    {:ok, view, _html} = live(conn, "/snapshots")

    for form <- ["New", "new ", "", "statement", "new;order"] do
      render_patch(view, "/snapshots?" <> URI.encode_query(form: form))

      refute disclosure_open?(view), form
      # What a patch pushes has arrived when its markup is back: no wait.
      refute_push_event(view, "focus-into-view", %{id: _id}, 0)
    end

    assert [_] = Snapshots.list_snapshots()

    render_patch(view, "/snapshots?form=new")
    assert disclosure_open?(view)
    assert_push_event(view, "focus-into-view", %{id: "snapshot-create-name"}, 0)
  end
end
