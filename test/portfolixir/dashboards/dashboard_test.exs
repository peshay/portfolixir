defmodule Portfolixir.Dashboards.DashboardTest do
  # A dashboard is a row — a name, its place in the menu, a layout and a
  # lock_version — in a table armed with the journal-actor guard, so no write
  # lands unjournaled (FR-60, ADR-0062 §2, §3). A read never writes, and a
  # fresh instance stores nothing.
  #
  # group: :dashboards -- a create takes the advisory lock that counts the
  # dashboards (`Portfolixir.LockTable` row 30).
  use Portfolixir.DataCase, async: true, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1]
  import Portfolixir.StoredRows, only: [under_actor!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets

  defp errors(changeset), do: Ecto.Changeset.traverse_errors(changeset, fn {msg, _} -> msg end)

  defp layout_error(changeset) do
    [{message, meta}] = Keyword.get_values(changeset.errors, :layout)
    {message, Map.new(meta)}
  end

  # User story:
  # As the operator naming a dashboard in any script,
  # I want a name of one to sixty characters on one line, counted as the
  # database counts them and with nothing hidden in it,
  # so that the menu shows every name whole and none fails in the database.
  #
  # Acceptance criteria:
  # - A name is trimmed before its length is counted; an empty one is refused.
  # - 60 characters pass, whatever their bytes, and 61 are refused; a
  #   combining mark and each part of an emoji sequence count as one.
  # - A control character and an invisible one are refused.
  test "the name is trimmed, 1 to 60 characters, nothing hidden in it" do
    accented = "e\u0301"
    family = "👨\u200D👩\u200D👧"
    assert {String.length(family), length(String.codepoints(family))} == {1, 5}

    long = fn text, times -> String.duplicate(text, times) end

    padded =
      for space <- [" ", "\t", "\n", "\u00A0", "\u3000"], do: space <> long.("x", 60) <> space

    blank = "can't be blank"
    too_long = "should be at most %{count} character(s)"
    control = "must not contain control characters or line breaks"
    hidden = "must not contain invisible characters (%{characters}); retype the text without them"

    # {what is typed, the name stored}, then {the refusal, what is typed}.
    taken =
      [{"  Kurzfristig  ", "Kurzfristig"}, {long.(accented, 30), long.(accented, 30)}] ++
        [{long.(family, 12), long.(family, 12)}] ++
        for(typed <- padded, do: {typed, long.("x", 60)}) ++
        for(char <- ["ä", "€", "𝄞", "😀"], do: {long.(char, 60), long.(char, 60)})

    refused = [
      {blank, ["", "   ", "\t\n", nil]},
      {too_long, [long.(accented, 31), long.(family, 13)]},
      {too_long, for(char <- ["x", "ä", "€", "𝄞", "😀"], do: long.(char, 61))},
      {control, ["Two\nlines", "Nul\0", "Bell\a", "Del\x7F", "Next\u0085line", "C1\u009B"]},
      {hidden, ["Bidi\u202E", "Zero\u200Bwidth", "Mark\uFEFFed"]},
      {"is invalid", [7]}
    ]

    named = fn attrs -> Dashboard.changeset(%Dashboard{}, attrs) end

    for {typed, name} <- taken do
      changeset = named.(%{"name" => typed})
      assert {typed, changeset.valid?, changeset.changes[:name]} == {typed, true, name}
    end

    for {refusal, names} <- refused, typed <- names do
      assert {typed, errors(named.(%{"name" => typed}))} == {typed, %{name: [refusal]}}
    end

    assert errors(named.(%{})) == %{name: [blank]}
  end

  # User story:
  # As the agent writing a layout through the API,
  # I want a refused layout to name the first bad item on the changeset,
  # so that the 422 can say which widget to fix.
  #
  # Acceptance criteria:
  # - A valid layout is put normalized; an absent one is the empty layout.
  # - A refused one is one error on :layout carrying index, field and reason.
  test "the layout is validated on the changeset, naming the first bad item" do
    changeset =
      Dashboard.changeset(%Dashboard{}, %{
        "name" => "Mine",
        "layout" => [Map.delete(item("due", "S", 1, 1), "settings")]
      })

    assert changeset.valid?
    assert Ecto.Changeset.get_change(changeset, :layout) == [item("due", "S", 1, 1)]

    assert Ecto.Changeset.get_field(Dashboard.changeset(%Dashboard{}, %{"name" => "M"}), :layout) ==
             []

    refused =
      Dashboard.changeset(%Dashboard{}, %{
        "name" => "Mine",
        "layout" => [item("due", "S", 1, 1), item("due", "S", 12, 1)]
      })

    refute refused.valid?

    assert {"is off the grid", %{index: 1, field: "col", reason: :off_grid}} =
             layout_error(refused)
  end

  # User story:
  # As the operator auditing my instance,
  # I want the dashboards table to refuse a write that carries no actor, and
  # to hold the bounds of a name, a layout and a position itself,
  # so that every stored dashboard write is journaled (ADR-0017) and no write
  # stores what the screens cannot draw.
  #
  # Acceptance criteria:
  # - An insert outside the journal is refused by the guard trigger.
  # - Under an actor each row past a bound is refused by the bound it breaks.
  # - The longest names the changeset takes are stored: 60 characters of four
  #   bytes each, 30 letters with their marks, 12 emoji sequences.
  test "the table refuses an unjournaled write and holds its bounds" do
    insert = fn name, layout, position ->
      Repo.query(
        "INSERT INTO dashboards (name, position, layout, lock_version, inserted_at, updated_at) " <>
          "VALUES ($1, $2, $3, 1, now(), now())",
        [name, position, layout]
      )
    end

    assert {:error, %Postgrex.Error{postgres: %{message: message}}} = insert.("Mine", [], 1)
    assert message =~ "journal"

    under_actor!(fn ->
      # The column itself is 60 characters wide, before the check on it.
      for {what, name, layout, position, bound} <- [
            {"no name", "", [], 1, "dashboards_name_check"},
            {"61 characters", String.duplicate("a", 61), [], 1, :string_data_right_truncation},
            {"41 items", "Mine", List.duplicate(%{}, 41), 1, "dashboards_layout_check"},
            {"no list", "Mine", %{}, 1, "dashboards_layout_check"},
            {"position 0", "Mine", [], 0, "dashboards_position_check"}
          ] do
        Repo.query!("SAVEPOINT bound")
        assert {:error, %Postgrex.Error{postgres: refused}} = insert.(name, layout, position)
        assert {what, refused[:constraint] || refused.code} == {what, bound}
        Repo.query!("ROLLBACK TO SAVEPOINT bound")
      end
    end)

    for {text, times} <- [{"😀", 60}, {"e\u0301", 30}, {"👨\u200D👩\u200D👧", 12}] do
      name = String.duplicate(text, times)
      assert Repo.get!(Dashboard, dashboard!(name, []).id).name == name
    end
  end

  # User story:
  # As the operator opening a fresh instance,
  # I want the template „Überblick“ offered and every read to send the
  # database nothing but reads,
  # so that looking at the app never writes (ADR-0062 §3).
  #
  # Acceptance criteria:
  # - On an empty table the list is empty and the entry is the template,
  #   marked as one; an id no row carries, or none can, reads as none.
  # - The reads and the validation of a layout send only SELECTs.
  test "the reads send only SELECTs and offer the template on an empty table" do
    {_read, queries} =
      capture_queries(fn ->
        assert Dashboards.list_dashboards() == []
        assert [%{type: :template, template: %{key: "overview"}}] = Dashboards.entries()

        for id <- [1, -1, 0, 9_223_372_036_854_775_807, 9_223_372_036_854_775_808, "1", nil],
            do: assert(Dashboards.get_dashboard(id) == nil, inspect(id))

        assert {:ok, _layout} = Dashboards.validate_layout([item("due", "S", 1, 1)])
        assert Dashboards.suggested_name("Mine") == "Mine"
      end)

    # The list, the entries, the two ids a row can carry, the names.
    assert length(queries) >= 5
    assert Enum.reject(queries, &(&1.query =~ ~r/\A\s*SELECT\b/i)) == []
  end

  # User story:
  # As the developer of a page or a route that shows dashboards,
  # I want the kinds, the templates, the limits and the check of a layout from
  # the one context,
  # so that the screen and the API offer and refuse the same.
  test "the context answers the registry, the templates and the limits" do
    assert Dashboards.widgets() == Widgets.kinds()
    assert {:ok, %{key: "movers"}} = Dashboards.fetch_widget("movers")
    assert Dashboards.fetch_widget("nope") == :error

    assert Dashboards.templates() == Templates.templates()
    assert {:ok, %{key: "overview"}} = Dashboards.fetch_template("overview")
    assert Dashboards.max_dashboards() == 50
    assert Dashboards.name_max() == 60
    assert {:error, %{index: 0}} = Dashboards.validate_layout([%{}])
  end

  # User story (ADR-0062's amendment of 2026-11-25, point 5):
  # As the operator naming a copy,
  # I want a name suggested that no dashboard of mine holds,
  # so that two dashboards are never called the same by default.
  #
  # Acceptance criteria:
  # - A free name is suggested as it is; a taken one as „… (2)“, then the
  #   first free number; a name compared trimmed, case as stored; a
  #   suggestion longer than the name's limit is cut before its number.
  test "a taken name is suggested with the first free number" do
    long = String.duplicate("x", Dashboards.name_max())

    assert Dashboards.suggested_name(" Überblick ") == "Überblick"
    dashboard!("Überblick", [])
    assert Dashboards.suggested_name(" Überblick ") == "Überblick (2)"
    dashboard!("Überblick (3)", [])
    assert Dashboards.suggested_name("Überblick") == "Überblick (2)"
    dashboard!("Überblick (2)", [])
    assert Dashboards.suggested_name("Überblick") == "Überblick (4)"
    assert Dashboards.suggested_name("überblick") == "überblick"

    dashboard!(long, [])
    assert Dashboards.suggested_name(long) == String.duplicate("x", 56) <> " (2)"
  end

  # User story:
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
    {:ok, overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})

    shown = fn dashboard ->
      {Dashboards.display_name(dashboard),
       in_german(fn -> Dashboards.display_name(dashboard) end)}
    end

    assert {overview.name, shown.(overview)} == {"Overview", {"Overview", "Überblick"}}
    assert in_german(fn -> Dashboards.suggested_name("Überblick") end) == "Überblick (2)"
    assert in_german(fn -> Dashboards.suggested_name("Overview") end) == "Overview (2)"

    {:ok, renamed} =
      Dashboards.update_dashboard(Actor.owner_ui(), overview.id, %{"name" => "Mein Blick"})

    assert shown.(renamed) == {"Mein Blick", "Mein Blick"}
    assert shown.(dashboard!("Overview", [])) == {"Overview", "Overview"}
  end

  defp in_german(fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fun)
end
