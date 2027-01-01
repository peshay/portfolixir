defmodule PortfolixirWeb.BucketsLiveTest do
  # The page Views (`/buckets`): the rows of views and of buckets, and how each
  # is created, renamed, deleted and, a view, given its buckets. A view's
  # delete dialog is delete_preview_dialog_live_test; which accounts a view
  # covers, and what a refused definition leaves, is
  # test/portfolixir/buckets/views_test.
  # group: :dashboards -- the async modules that store the default view or that
  # the migration's notice is dismissed never run at the same time: each is one
  # row for the instance (Settings), and a sandboxed test holds it until it
  # ends, so another module's write of the same key would wait for that long.
  # The group is the dashboards' because dashboard_page_test.exs creates one
  # and stores the default view, and a module has one group.
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      delivery!: 5,
      deposit!: 3,
      put_quote!: 3,
      unique: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, text: 2, texts: 2, texts: 3]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Journal
  alias Portfolixir.Settings

  @owner Actor.owner_ui()

  defp open(conn), do: open(conn, "/buckets")

  defp open_menu(view, kind, %{id: id}),
    do: view |> element("##{kind}-kebab-#{id}") |> render_click()

  # A row's actions are in its menu (#802): its kebab, then the entry.
  defp menu_click(view, kind, record, event) do
    open_menu(view, kind, record)
    view |> element("[role='menu'] button[phx-click='#{event}']") |> render_click()
  end

  # The rename form of a row, sent with a new name.
  defp rename(view, kind, %{id: id}, name),
    do: view |> form("##{kind}-#{id} form", %{kind => %{name: name}}) |> render_submit()

  defp create(view, kind, name),
    do: view |> form("##{kind}-form", %{kind => %{name: name}}) |> render_submit()

  defp record!("bucket", name), do: bucket!(name)
  defp record!("view", name), do: view!(name, :all)

  defp stored("bucket", %{id: id}), do: Buckets.get_bucket(id)
  defp stored("view", %{id: id}), do: Buckets.get_view(id)

  # Another tab, or the agent.
  defp delete!("bucket", bucket),
    do: {:ok, _} = Buckets.delete_bucket(Actor.api_token_rw(), bucket)

  defp delete!("view", view), do: {:ok, _} = Buckets.delete_view(Actor.api_token_rw(), view)

  # What the page's result says, without the × that dismisses it: a success as
  # a note in the region of role status, a refusal as a problem in the alert.
  defp note(view), do: answer(view, "#buckets-result-status .data-note--note")
  defp problem(view), do: answer(view, "#buckets-result-alert .data-note--problem")

  defp answer(view, result), do: view |> text(result <> " .data-note__body") |> undismissed()
  defp undismissed(text), do: String.trim_trailing(text, " ×")

  # User story (#802; I1, board ux-design-2026-11-03-sprint23-i1 ⑥):
  # As a local portfolio maintainer opening the Views page,
  # I want the lists first, each explained once behind its heading's ⓘ, and
  # the forms behind "+",
  # so that the page is a reading surface, not a tutorial with forms.
  #
  # Acceptance criteria:
  # - Views stand before buckets, as the switcher shows them; no paragraph and
  #   no line that repeats the ⓘ stands above a list.
  # - The ⓘ of "Views" says what a view is and how to get one, that of
  #   "Buckets" that buckets overlap and are never a sum.
  # - The assignment line leads to Accounts & depots, where a default bucket
  #   is set, and names the accounts without one.
  # - Both forms are closed until "+" opens them.
  test "the page explains its two lists behind their headings and opens its forms by +",
       %{conn: conn} do
    base_world(name: "Muster", cash_name: "Girokonto", depot_name: "Depot 1")
    view = open(conn)

    assert text(view, "#app-topbar-title") =~ "Views"

    assert view
           |> document()
           |> Floki.find("#buckets-workspace > section")
           |> Floki.attribute("id") == ["views-section", "buckets-section"]

    assert text(view, "#views-section h2 [data-role='views-info'] p") ==
             "Two steps: 1. Create buckets — tags on depots, cash accounts and positions. " <>
               "2. Create a view — a saved include/exclude filter over buckets; exclude always " <>
               "wins. A view is what a dashboard's scope menu offers, so both are needed."

    assert text(view, "#buckets-section h2 [data-role='buckets-info'] p") ==
             "Buckets are overlapping tags, not a partition: a holding can carry several " <>
               "buckets at once. Per-bucket figures may overlap and must never be read as a sum."

    # Every other line of the page's text, each of them below a list.
    assert texts(view, "#buckets-workspace p:not([role='tooltip'])", sep: "") == [
             "No views yet.",
             "No buckets yet.",
             "Default buckets are set on the account row → Accounts & depots. " <>
               "Depot 1, Girokonto have no default bucket."
           ]

    assert attribute(view, "[data-role='assignment-basis'] a", "href") == "/portfolios"

    for kind <- ["view", "bucket"] do
      plus = "button[aria-controls='#{kind}-form-panel']"
      assert has_element?(view, "##{kind}-form-panel[hidden] ##{kind}-form"), kind
      assert attribute(view, plus, "aria-expanded") == "false", kind

      view |> element(plus) |> render_click()
      assert has_element?(view, "##{kind}-form-panel:not([hidden]) ##{kind}-form"), kind
      assert attribute(view, plus, "aria-expanded") == "true", kind
    end
  end

  # User story (#802; the fix round for views that match nothing):
  # As a local portfolio maintainer reading the page,
  # I want each view's row to say what it does and what it covers, and each
  # bucket's row its colour and where it is used,
  # so that I see the state of my filters without opening one, and fix a
  # view that covers nothing instead of wondering about a silent 0.
  #
  # Acceptance criteria:
  # - A view's row shows its rule and its total, positions and accounts, and
  #   the dialog that deletes the view names it the same way (Sprint 26 V4,
  #   board 04). "Everything" is a row of its own, marked as the default.
  # - A view that matches no account, because its only bucket was deleted,
  #   says so; no other does.
  # - A bucket's row shows its colour, the accounts it is the default on with
  #   the positions that inherit it, and the positions that carry it directly.
  # - The assignment line names the accounts without a default bucket only.
  test "each view's row says what it covers and each bucket's row where it is used",
       %{conn: conn} do
    # "Depot" holds ACME (100) and BETA (50), "Crypto Depot" COIN (30) under
    # the bucket Crypto; 870 of cash are left on "Giro", none on "Crypto Cash".
    world = base_world(name: "Main", cash_name: "Giro", depot_name: "Depot")

    second =
      add_depot(world.portfolio, depot_name: "Crypto Depot", cash_name: "Crypto Cash")

    [acme, beta, coin] =
      for {name, close} <- [{"ACME", "100"}, {"BETA", "50"}, {"COIN", "30"}] do
        security = create_security!(name: name, ticker: name)
        put_quote!(security, day(0), close)
        security
      end

    deposit!(world, "1000", ~D[2026-01-02])
    buy!(world, acme, quantity: "1", price: "90", date: ~D[2026-01-05])
    buy!(world, beta, quantity: "1", price: "40", date: ~D[2026-01-05])
    delivery!(Map.merge(world, second), "inbound_delivery", coin, "1", ~D[2026-01-06])

    {:ok, crypto} =
      Buckets.create_bucket(@owner, %{name: unique("Crypto"), color: "#f59e0b"})

    [household, spare, doomed] = Enum.map(["Household", "Spare", "Doomed"], &bucket!/1)
    :ok = Buckets.set_depot_default_buckets(@owner, second.depot, [crypto.id])
    # ACME tagged by hand, beside its depot.
    :ok = Buckets.set_position_override(@owner, world.depot, acme, [household.id])

    without_crypto = view!("Without crypto", :all)
    :ok = Buckets.set_view_buckets(@owner, without_crypto, [], [crypto.id])
    only_crypto = view!("Only crypto", [crypto])
    orphaned = view!("Orphaned", [doomed])
    {:ok, _} = Buckets.delete_bucket(@owner, doomed)

    view = open(conn)

    for {row, rule, figures, mark} <- [
          {"view-everything", "All depots, cash accounts and positions · no filters",
           "1,050.00 EUR · 3 positions · 4 accounts", ["Default"]},
          {"view-#{without_crypto.id}", "Everything · except #{crypto.name}",
           "1,020.00 EUR · 2 positions · 3 accounts", []},
          {"view-#{only_crypto.id}", "Only #{crypto.name}", "30.00 EUR · 1 position · 1 account",
           []},
          {"view-#{orphaned.id}", "Only nothing included", "0.00 EUR · 0 positions · 0 accounts",
           ["matches no accounts"]}
        ] do
      assert {text(view, "##{row} [data-role='view-rule']"),
              text(view, "##{row} [data-role='view-figures']"),
              texts(view, "##{row} .bucket-list__name > *")} == {rule, figures, mark}
    end

    # The box of the delete's dialog names a view as its row does.
    for {saved, subject} <- [
          {without_crypto, "Everything · except #{crypto.name} 2 positions 3 accounts"},
          {only_crypto, "Only #{crypto.name} 1 position 1 account"},
          {orphaned, "Only nothing included 0 positions 0 accounts"}
        ] do
      menu_click(view, "view", saved, "ask_delete_view")
      assert text(view, "[data-role='delete-preview-subject']") == "#{saved.name} #{subject}"
      view |> element("[data-role='delete-preview-cancel']") |> render_click()
    end

    for {bucket, usage, swatch} <- [
          {crypto, "Default on Crypto Depot · 1 position inherits", ["background:#f59e0b"]},
          {household, "1 position directly: ACME · no default", []},
          {spare, "unused", []}
        ] do
      assert text(view, "#bucket-#{bucket.id} [data-role='bucket-usage']") == usage

      assert view
             |> document()
             |> Floki.find("#bucket-#{bucket.id} .cat-swatch")
             |> Floki.attribute("style") == swatch,
             usage
    end

    assert text(view, "[data-role='assignment-basis'] span") ==
             "Crypto Cash, Depot, Giro have no default bucket."
  end

  # User story (ADR-0024, modification 6; #1064, J7 = A):
  # As a local portfolio maintainer,
  # I want to create buckets on the Views page and to be told that it worked,
  # so that I can tag holdings without touching the API.
  #
  # Acceptance criteria:
  # - The bucket is stored with the colour picked, or without one, and listed.
  # - The page answers with a note in its result slot, and × empties the slot.
  test "a bucket is created with its colour or without one", %{conn: conn} do
    view = open(conn)

    for {color, stored} <- [{"#0ea5e9", "#0ea5e9"}, {"", nil}] do
      name = unique("Retirement")
      view |> form("#bucket-form", bucket: %{name: name, color: color}) |> render_submit()

      assert %{id: id, color: ^stored} = Enum.find(Buckets.list_buckets(), &(&1.name == name))
      assert text(view, "#bucket-#{id} .bucket-list__name") == name

      assert text(view, "#buckets-result.inline-result--page .data-note") =~
               ~r/^Note Bucket created/

      assert note(view) == "Bucket created"

      view |> element("#buckets-result .inline-result__dismiss") |> render_click()
      refute has_element?(view, "#buckets-result .data-note"), color
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want to create a view and pick its include/exclude buckets,
  # so that I can scope my analytics to part of my wealth.
  #
  # Acceptance criteria:
  # - Creating a view stores it, over everything at first.
  # - "Edit buckets" opens the picker. The buckets to include are offered once
  #   "Include all buckets" is off, before anything is saved.
  # - Cancel closes the picker and leaves the view as it was; saving stores the
  #   flag and both sets, and the picker opens on them again.
  test "a view is created and its buckets are picked", %{conn: conn} do
    [core, speculative] = [bucket!("Core"), bucket!("Speculative")]
    name = unique("No speculation")
    view = open(conn)

    view |> form("#view-form", view: %{name: name}) |> render_submit()
    created = Enum.find(Buckets.list_views(), &(&1.name == name))
    everything = {:ok, %{include: :all, exclude: []}}
    assert Buckets.view_filter(created.id) == everything

    menu_click(view, "view", created, "edit_view_buckets")
    refute has_element?(view, "#view-bucket-form legend", "Include buckets")
    view |> picked(core, speculative) |> render_change()
    view |> element("#view-bucket-modal button", "Cancel") |> render_click()
    refute has_element?(view, "#view-bucket-modal")
    assert Buckets.view_filter(created.id) == everything

    menu_click(view, "view", created, "edit_view_buckets")
    view |> picked(core, speculative) |> render_submit()
    refute has_element?(view, "#view-bucket-modal")
    assert note(view) == "View buckets saved"

    assert Buckets.view_filter(created.id) ==
             {:ok, %{include: [core.id], exclude: [speculative.id]}}

    menu_click(view, "view", created, "edit_view_buckets")

    assert view
           |> document()
           |> Floki.find("#view-bucket-form input[checked]")
           |> Floki.attribute("id") == [
             "view-include-#{core.id}",
             "view-exclude-#{speculative.id}"
           ]
  end

  # The open picker with "Include all buckets" off and a bucket on either side.
  defp picked(view, include, exclude) do
    view |> form("#view-bucket-form", %{"include_all" => "false"}) |> render_change()
    assert has_element?(view, "#view-bucket-form legend", "Include buckets")

    form(view, "#view-bucket-form", %{
      "include" => ["#{include.id}"],
      "exclude" => ["#{exclude.id}"]
    })
  end

  # User story (#802, Part 4 rule 11 of the 2026-09-12 review; #836):
  # As a local portfolio maintainer,
  # I want to rename a bucket or a view in its row, or to think better of it,
  # so that a name is corrected where I read it.
  #
  # Acceptance criteria:
  # - "Rename" in the row's menu turns the row into a form; Cancel closes it
  #   and the name stays.
  # - Saving stores the new name, shows it in the row and says so.
  test "a bucket and a view are renamed in their row", %{conn: conn} do
    for {kind, said} <- [{"bucket", "Bucket updated"}, {"view", "View updated"}] do
      record = record!(kind, "Core")
      row = "##{kind}-#{record.id}"
      view = open(conn)

      menu_click(view, kind, record, "edit_#{kind}")
      assert attribute(view, row <> " input[name='#{kind}[name]']", "value") == record.name
      view |> element(row <> " form button", "Cancel") |> render_click()
      refute has_element?(view, row <> " form"), kind
      assert stored(kind, record).name == record.name

      renamed = unique("Foundation")
      menu_click(view, kind, record, "edit_#{kind}")
      rename(view, kind, record, renamed)

      assert note(view) == said
      assert stored(kind, record).name == renamed
      assert text(view, row <> " .bucket-list__name") == renamed
    end
  end

  # User story (#802; #836; E25 S6, G19, decision T-10; board 12):
  # As the operator deleting a bucket some positions carry as their own,
  # I want the row's menu to ask first and to say that a position whose only
  # specific bucket this is stays at "no buckets (excluded)",
  # so that I know it will not start inheriting its depot's buckets and
  # appear in views it was not in.
  #
  # Acceptance criteria:
  # - A row's actions are in its menu and nowhere else, and its kebab
  #   announces whether the menu is open, as "true" or "false".
  # - A bucket's Delete asks in the browser's dialog; a view's asks in the
  #   app's own (Sprint 26 V4), so it carries no such question.
  # - The bucket is gone, and the page says so.
  test "a row's actions are in its menu, a bucket's delete with its consequence",
       %{conn: conn} do
    [bucket, saved] = [bucket!("Crypto"), view!("Without crypto", :all)]
    view = open(conn)

    for {kind, record, actions, question} <- [
          {"view", saved, ["Edit buckets", "Set as default", "Rename", "Delete"], []},
          {"bucket", bucket, ["Rename", "Delete"],
           [
             "Delete this bucket? It is removed from every assignment and view. A position " <>
               "whose only specific bucket is this one stays at “no buckets (excluded)” and " <>
               "does not inherit from its depot."
           ]}
        ] do
      kebab = "##{kind}-kebab-#{record.id}"
      assert attribute(view, kebab, "aria-expanded") == "false", kind
      refute has_element?(view, "##{kind}-#{record.id} button:not(#{kebab})"), kind

      open_menu(view, kind, record)
      assert attribute(view, kebab, "aria-expanded") == "true", kind
      assert texts(view, "[role='menu'] [role='menuitem']") == actions

      assert view
             |> document()
             |> Floki.find("[role='menu'] button")
             |> Floki.attribute("data-confirm") ==
               question
    end

    view |> element("[role='menu'] button", "Delete") |> render_click()
    assert note(view) == "Bucket deleted"
    assert Buckets.get_bucket(bucket.id) == nil
    refute has_element?(view, "#bucket-#{bucket.id}")
  end

  # User story (ADR-0024; #1620: the choice left the page „Vermögen“):
  # As a local portfolio maintainer with views of my own,
  # I want to set which one the dashboards open on, where the views stand,
  # so that my daily check-in starts on the slice I steer.
  #
  # Acceptance criteria:
  # - The row of the default wears the badge and its menu offers nothing more;
  #   every other row's menu sets its view as the default. "Everything", which
  #   has no other action, has a menu only where it is not the default.
  # - Chosen, the badge moves, the page names the view, and the dashboard opens
  #   on it.
  test "the default view is set in its row's menu", %{conn: conn} do
    world = base_world(name: "Muster")
    buy!(world, create_security!(name: "ACME"), date: day(1))
    mine = view!("Mine", :all)
    view = open(conn)

    for {row, name, stored} <- [
          {"view-#{mine.id}", mine.name, mine.id},
          {"view-everything", "Everything", nil}
        ] do
      kebab = "##{row} button[phx-click='open_row_menu']"
      refute has_element?(view, "##{row} [data-role='view-default']"), name

      view |> element(kebab) |> render_click()
      view |> element("[role='menu'] button", "Set as default") |> render_click()

      assert note(view) == "Default view: #{name}"
      refute has_element?(view, "[role='menu']")
      assert has_element?(view, "##{row} [data-role='view-default']"), name
      assert texts(view, "[data-role='view-default']") == ["Default"]
      assert Settings.default_view_id() == stored

      assert conn |> open("/") |> text("[data-role='dashboard-scope-name']") == name

      if stored do
        view |> element(kebab) |> render_click()
        assert texts(view, "[role='menuitem']") == ["Edit buckets", "Rename", "Delete"]
      else
        refute has_element?(view, kebab)
      end
    end
  end

  # User story (ADR-0024; fix round, migration notice edge state):
  # As a local portfolio maintainer whose portfolios were just migrated,
  # I want a one-time "your portfolios are now views" notice on the page that
  # lists them, so that I understand where my groupings went — once.
  #
  # Acceptance criteria:
  # - After the ADR-0024 seed the notice lists the seeded views.
  # - Dismissed, it is gone from the page and from the next visit.
  # - Without a seeded view left there is no notice: it never announces an
  #   empty list.
  describe "the notice of the migration" do
    setup do
      name = unique("Main")
      base_world(name: name)
      {:ok, _summary} = Buckets.seed_scope_buckets_at_head(@owner)
      %{name: name}
    end

    test "lists the seeded views until it is dismissed", %{conn: conn, name: name} do
      view = open(conn)
      assert text(view, "[data-role='migration-notice'] h2") == "Portfolios are now views"
      assert texts(view, "[data-role='migration-views'] li") == [name]

      view |> element("[data-role='dismiss-migration-notice']") |> render_click()
      refute has_element?(view, "[data-role='migration-notice']")
      refute has_element?(open(conn), "[data-role='migration-notice']")
    end

    test "is gone with the last seeded view", %{conn: conn} do
      Enum.each(Buckets.migration_summary().views, &delete!("view", &1))
      refute has_element?(open(conn), "[data-role='migration-notice']")
    end
  end

  # User story (#1064; the closing act of PR γ, the design critic's #8):
  # As a local portfolio maintainer,
  # I want a name that cannot be saved refused in words, in the page's
  # language and with the field named as the form names it,
  # so that a duplicate or a blank name does not fail in silence.
  #
  # Acceptance criteria:
  # - Creating and renaming answer alike, as a problem in the result slot.
  # - Nothing is stored, and a row in rename stays in rename.
  test "a blank name and a name already taken are refused in words", %{conn: conn} do
    for {locale, kind, act, name, sentence} <- [
          {"en", "bucket", :create, :blank, "Name can't be blank"},
          {"en", "view", :create, :blank, "Name can't be blank"},
          {"en", "bucket", :rename, :taken, "Name has already been taken"},
          {"en", "view", :rename, :taken, "Name has already been taken"},
          {"de", "bucket", :create, :taken, "Name ist bereits vergeben"},
          {"de", "view", :create, :taken, "Name ist bereits vergeben"},
          {"de", "bucket", :rename, :blank, "Name darf nicht leer sein"},
          {"de", "view", :rename, :blank, "Name darf nicht leer sein"}
        ] do
      row = "#{act} a #{kind}, #{name}"
      record = record!(kind, "Core")
      name = if name == :taken, do: record!(kind, "Taken").name, else: ""

      names = fn ->
        {Enum.map(Buckets.list_buckets(), & &1.name), Enum.map(Buckets.list_views(), & &1.name)}
      end

      before = names.()
      view = open(if(locale == "de", do: german(conn), else: conn))

      if act == :create do
        create(view, kind, name)
      else
        menu_click(view, kind, record, "edit_#{kind}")
        rename(view, kind, record, name)
        assert has_element?(view, "##{kind}-#{record.id} form"), row
      end

      assert {row, problem(view)} == {row, sentence}
      assert names.() == before, row
    end
  end

  # User story (security review 2026-10-12, H44):
  # As the operator saving a view's bucket picker,
  # I want a save the page refuses to change nothing about the view,
  # so that the message "That bucket no longer exists" is true and the view
  # my rules read keeps the scope it had.
  #
  # Acceptance criteria:
  # - The page names what is gone.
  # - include_all and both sets are as they were, and the journal has no entry.
  test "a view's buckets are saved whole or not at all", %{conn: conn} do
    doomed = bucket!("Doomed")
    income = view!("Income", :all)
    view = open(conn)
    menu_click(view, "view", income, "edit_view_buckets")
    view |> form("#view-bucket-form", %{"include_all" => "false"}) |> render_change()
    delete!("bucket", doomed)

    view
    |> form("#view-bucket-form", %{"include" => ["#{doomed.id}"]})
    |> render_submit()

    assert problem(view) == "That bucket no longer exists. Refresh and try again."
    assert Buckets.view_filter(income.id) == {:ok, %{include: :all, exclude: []}}
    assert Journal.list_entries(resource_type: "view", resource_id: "#{income.id}") == []
  end

  # User story (E25 S6 review round, G19):
  # As the operator acting on a bucket or a view that someone else removed a
  # moment ago,
  # I want the page to stand, and a delete to say that the bucket is gone,
  # so that a stale page never ends under my click.
  #
  # Acceptance criteria:
  # - A bucket's delete names the bucket as gone, and its row leaves; so does
  #   setting a view as the default, which would otherwise seem to have worked.
  # - Every other act on a record that is gone changes nothing and says
  #   nothing.
  test "an act on a bucket or a view that is gone leaves the page standing", %{conn: conn} do
    for {row, kind, event, form, said} <- [
          {"delete a bucket", "bucket", "delete_bucket", nil,
           ["That bucket no longer exists. Refresh and try again."]},
          {"rename a bucket", "bucket", "edit_bucket", "#bucket-list form", []},
          {"rename a view", "view", "edit_view", "#view-list form", []},
          {"delete a view", "view", "ask_delete_view", nil, []},
          {"open a view's buckets", "view", "edit_view_buckets", nil, []},
          {"set a view as default", "view", "set_default_view", nil,
           ["That view no longer exists. Refresh and try again."]},
          {"save a view's buckets", "view", "edit_view_buckets", "#view-bucket-form", []}
        ] do
      record = record!(kind, "Core")
      view = open(conn)

      if form do
        menu_click(view, kind, record, event)
        delete!(kind, record)
        view |> form(form) |> render_submit()
      else
        delete!(kind, record)
        menu_click(view, kind, record, event)
        refute has_element?(view, "dialog"), row
      end

      answers = view |> texts("#buckets-result .data-note__body") |> Enum.map(&undismissed/1)
      assert {row, answers} == {row, said}
      assert stored(kind, record) == nil
      assert has_element?(view, "##{kind}-#{record.id}") == (said == []), row
    end
  end
end
