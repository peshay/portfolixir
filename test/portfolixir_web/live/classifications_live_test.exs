defmodule PortfolixirWeb.ClassificationsLiveTest do
  # A classification's page (`/classifications/:id`) and the form for a new one:
  # the tree created, searched, edited and moved in. The figures of its rows are
  # classification_tree_rows_test, the figures after an edit
  # classifications_result_reload_test, the plan editor classifications_plan_*,
  # the deletes delete_preview_dialog_live_test, the page under a view
  # classifications_view_scope_test. Every name is synthetic.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose keys are
  # unique (see test/portfolixir/classifications_test.exs).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      category!: 2,
      category!: 3,
      create_security!: 1,
      holding_world!: 0,
      tree!: 1
    ]

  import PortfolixirWeb.ClassificationPage, only: [answer: 2, show_all: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, open: 2, settle: 1, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Catalog
  alias Portfolixir.Classifications

  defp builtin!(key) do
    :ok = Classifications.ensure_builtins()
    tree = Classifications.get_classification_by_key(key)
    {tree, Classifications.list_categories(tree.id)}
  end

  defp open_tree(conn, tree), do: open(conn, "/classifications/#{tree.id}")

  # The choices of a select: value, label, and whether it is the chosen one.
  defp choices(page, select) do
    for option <- page |> document() |> Floki.find("#{select} option") do
      [value] = Floki.attribute(option, "value")
      {value, text(option), Floki.attribute(option, "selected") != []}
    end
  end

  defp press_edit(page, category) do
    page
    |> element("button[phx-click='edit_category'][phx-value-id='#{category.id}']")
    |> render_click()
  end

  defp edit(page, category, fields) do
    press_edit(page, category)
    page |> form("form.cat-edit-form", %{"category" => fields}) |> render_submit()
    settle(page)
  end

  defp open?(page, category),
    do: has_element?(page, "details.cat-node[open][data-category='#{category.id}']")

  defp stored(%{id: id}), do: Classifications.get_category(id)

  # The tree's categories as stored, each with its parent.
  defp stored_shape(tree) do
    for category <- Classifications.list_categories(tree.id),
        into: %{},
        do: {category.name, category.parent_id}
  end

  # The names the page's answer isolates: a stored name may run the other way.
  defp isolated(page), do: texts(page, "#classifications-result .data-note__body bdi")

  # User story (issue #729, Sprint 7 UAT walkthrough finding):
  # As a German-speaking maintainer,
  # I want the built-in classification trees to speak my locale,
  # so that "Asset class" and "Currency" — app-generated system data, not
  # my own names — read as "Anlageklasse" and "Währung" like every other
  # built-in label.
  #
  # Acceptance criteria:
  # - The display localizes at render time keyed on the stored `key`, so
  #   the seed stays idempotent and the stored (English) name remains the
  #   stable identifier the API serves.
  # - A custom tree keeps its user-entered name in every locale.
  test "a built-in tree's name reads in the page's language, a custom tree's as typed",
       %{conn: conn} do
    {asset, _classes} = builtin!("asset_class")
    tree!("Meine Strategie")
    holding_world!()
    names = ["Anlageklasse", "Meine Strategie", "Währung"]

    list = conn |> german() |> open("/classifications")
    assert list |> texts("[data-role='classification-row'] a") |> Enum.sort() == names

    page = conn |> german() |> open_tree(asset)
    assert text(page, "#classification-heading") == "Anlageklasse Vordefiniert"

    wealth = conn |> german() |> open("/portfolio?tab=allocation")
    for name <- names, do: assert(render(wealth) =~ name)
  end

  # User story (E25 S4, F17; #353):
  # As a portfolio maintainer opening a built-in tree,
  # I want what the app derives left alone and only its colours open to me,
  # so that I cannot break a tree every other page reads.
  #
  # Acceptance criteria:
  # - The page marks the tree built-in and offers neither a new category nor a
  #   delete.
  # - A security dropped on it is refused with a sentence, and nothing moves.
  # - A category's colour can be changed, and the row shows it.
  test "a built-in tree takes a colour and refuses every other edit", %{conn: conn} do
    security = create_security!(name: "Arbolia", asset_class: "equity")
    {asset, [class | _]} = builtin!("asset_class")
    {currency, currencies} = builtin!("currency")
    page = open_tree(conn, asset)

    assert text(page, "#classification-heading") == "Asset class Built-in"
    refute has_element?(page, "form.category-form")
    refute has_element?(page, "button[phx-click^='ask_delete']")

    render_hook(page, "assign_security", %{
      "security_id" => security.id,
      "classification_id" => asset.id,
      "category_id" => class.id
    })

    assert answer(page, "alert") == "Built-in classifications cannot be edited"
    assert Catalog.get_security(security.id).asset_class == "equity"

    press_edit(page, class)

    page
    |> form("#recolor-form-#{class.id}")
    |> render_change(%{"color" => "#abcdef"})

    assert stored(class).color == "#abcdef"
    swatch = "details[data-category='#{class.id}'] > summary .cat-swatch"
    assert attribute(page, swatch, "style") == "background:#abcdef"

    # No security can be dropped on the currencies at all.
    page = open_tree(conn, currency)
    refute has_element?(page, "[data-dropzone], [data-select-toolbar]")

    render_hook(page, "assign_securities", %{
      "security_ids" => [security.id],
      "classification_id" => currency.id,
      "category_id" => hd(currencies).id
    })

    assert answer(page, "alert") == "Built-in classifications cannot be edited"
  end

  # User story:
  # As a portfolio maintainer,
  # I want to name a classification of my own and land on its page,
  # so that organising holdings starts with one field.
  test "a new classification needs a name and opens on its page", %{conn: conn} do
    # A blank name is refused in the page's language.
    refused = conn |> german() |> open("/classifications/new")
    refused |> form("#classification-form", classification: %{name: ""}) |> render_submit()
    assert answer(refused, "alert") == "Name darf nicht leer sein"
    assert Classifications.list_classifications() == []

    assert {:ok, page, _html} =
             conn
             |> open("/classifications/new")
             |> form("#classification-form", classification: %{name: "Strategy"})
             |> render_submit()
             |> follow_redirect(conn)

    assert [%{name: "Strategy"} = tree] = Classifications.list_classifications()
    assert text(settle(page), "#classification-heading") == "Strategy"
    assert has_element?(page, "#classifications-workspace[data-classification='#{tree.id}']")
    assert has_element?(page, "button.button-danger", "Delete classification")
  end

  # User story:
  # As a maintainer with many securities in a tree,
  # I want categories closed by default, a long name's full text at hand, the
  # ticker shown and a search over the tree,
  # so that the view is not one long wall of rows and a security is found in it.
  #
  # Acceptance criteria:
  # - The search reads name and ticker in any case, and also finds a security
  #   "Current positions only" hides.
  # - It opens the categories that hold a match and leaves the others out; no
  #   match says so.
  test "the search opens the categories that hold a match and hides the rest", %{conn: conn} do
    tree = tree!("Strategy")
    core = category!(tree, "Core")
    long = create_security!(name: "Some Very Long ETF Name UCITS Acc", ticker: "VLN")
    assign!(long, core)
    for name <- ["Arbolia", "Mirelund"], do: create_security!(name: name, ticker: nil)

    page = open_tree(conn, tree)
    refute has_element?(page, "details.cat-node[open]")

    for {query, found, categories} <- [
          {"long etf", ["Some Very Long ETF Name UCITS Acc"], ["Core"]},
          {"vln", ["Some Very Long ETF Name UCITS Acc"], ["Core"]},
          {"MIREL", ["Mirelund"], []},
          {"zzz", [], []}
        ] do
      page |> form("#tree-search-form", %{"query" => query}) |> render_change()

      assert {query, texts(page, "[data-role='security-row'] .row-name")} == {query, found}
      assert {query, texts(page, "section.tree .cat-name__text")} == {query, categories}
      assert {query, open?(page, core)} == {query, categories != []}

      assert {query, has_element?(page, ".tree .hint", "No securities match the search.")} ==
               {query, found == []}
    end

    page |> form("#tree-search-form", %{"query" => ""}) |> render_change()
    show_all(page)
    refute has_element?(page, "details.cat-node[open]")

    row = "li[data-security-id='#{long.id}']"
    assert attribute(page, "#{row} .row-name", "title") == "Some Very Long ETF Name UCITS Acc"
    assert text(page, "#{row} .row-ticker") == "VLN"

    assert texts(page, "#unsorted [data-role='security-row'] .row-name") ==
             ["Arbolia", "Mirelund"]
  end

  # User story:
  # As a portfolio maintainer,
  # I want to add a category under any other and to move selected securities
  # into any of them,
  # so that a tree grows and fills like a set of folders.
  #
  # Acceptance criteria:
  # - Both choices list every category in the tree's order, indented by level;
  #   the new category can also stand at the top.
  # - What the form holds is what is stored.
  test "a new category is added where and as the form says", %{conn: conn} do
    tree = tree!("Strategy")
    equity = category!(tree, "Equity")
    core = category!(tree, "Core", parent_id: equity.id)
    page = open_tree(conn, tree)

    parents = ".category-form select[name='category[parent_id]']"

    assert choices(page, parents) == [
             {"", "— Top level —", false},
             {"#{equity.id}", "Equity", false},
             {"#{core.id}", "— Core", false}
           ]

    page
    |> form(".category-form", %{
      "category" => %{
        "name" => "Small caps",
        "parent_id" => "#{core.id}",
        "color" => "#123456",
        "description" => "Below two billion"
      }
    })
    |> render_submit()

    assert answer(settle(page), "status") == "Category created"

    assert [added] =
             Enum.filter(Classifications.list_categories(tree.id), &(&1.name == "Small caps"))

    assert Map.take(added, [:parent_id, :color, :description]) ==
             %{parent_id: core.id, color: "#123456", description: "Below two billion"}

    # The toolbar of the selected securities offers it, too.
    assert text(page, "[data-select-toolbar] [data-move-selected]") == "Move to category"

    assert for({_value, label, _chosen} <- choices(page, "[data-move-target]"), do: label) ==
             ["Equity", "— Core", "— — Small caps"]
  end

  # Europa > Deutschland, Amerika > Kanada, USA.
  defp regions! do
    tree = tree!("Regionen")
    europe = category!(tree, "Europa")
    germany = category!(tree, "Deutschland", parent_id: europe.id)
    america = category!(tree, "Amerika")
    canada = category!(tree, "Kanada", parent_id: america.id)
    usa = category!(tree, "USA")
    %{tree: tree, europe: europe, germany: germany, america: america, canada: canada, usa: usa}
  end

  # User story (#1211, Sprint 21 γ6, board 06 ②, pick N18 A; #1323):
  # As the operator pressing ✎ on a category,
  # I want the category I edit to stay open, with every category above it, and
  # its form to offer the parents it can have,
  # so that the form is on the screen, not collapsed away, and I cannot pick a
  # cycle.
  #
  # Acceptance criteria:
  # - ✎ opens the category and every category above it, the form inside; the
  #   server keeps that state, which a re-render would otherwise drop.
  # - "Parent" offers the top level and every category, indented as in "New
  #   category", the current parent selected, without the category itself and
  #   those below it.
  test "the edit button opens the form in its category, with the parents it can have",
       %{conn: conn} do
    %{europe: europe, germany: germany, america: america, canada: canada, usa: usa} =
      regions = regions!()

    page = open_tree(conn, regions.tree)
    parent = "form.cat-edit-form .recolor-label select[name='category[parent_id]']"

    press_edit(page, europe)
    assert open?(page, europe)
    refute open?(page, germany)
    assert text(page, "form.cat-edit-form .recolor-label > span") == "Parent"

    assert choices(page, parent) == [
             {"", "— Top level —", true},
             {"#{america.id}", "Amerika", false},
             {"#{canada.id}", "— Kanada", false},
             {"#{usa.id}", "USA", false}
           ]

    press_edit(page, canada)
    assert open?(page, america)
    assert open?(page, canada)
    assert has_element?(page, "[data-category='#{canada.id}'] > .cat-body > form.cat-edit-form")

    assert choices(page, parent) == [
             {"", "— Top level —", false},
             {"#{europe.id}", "Europa", false},
             {"#{germany.id}", "— Deutschland", false},
             {"#{america.id}", "Amerika", true},
             {"#{usa.id}", "USA", false}
           ]

    page |> element("form.cat-edit-form button", "Cancel") |> render_click()
    refute has_element?(page, "form.cat-edit-form")
  end

  # User story (#1211, Sprint 21 γ6, board 06 ②, pick N18 A; #1328):
  # As the operator restructuring a classification tree,
  # I want to rename a category and to move it under another one in its edit
  # form, and the answer to a move brought to me,
  # so that I can move "USA" under "Amerika" on screen instead of deleting and
  # re-creating it, which loses its assignments, and read where it now sits
  # rather than have the answer land far above the tree.
  #
  # Acceptance criteria:
  # - An edit that keeps the parent answers "Category updated" and moves no
  #   focus.
  # - A move answers under which category or that it is on the top level now,
  #   the names in <bdi>; the answer is brought into view and focused, and the
  #   new parent renders open, so the moved row stays in view.
  test "the edit form renames a category and moves it, and a move's answer takes the focus",
       %{conn: conn} do
    %{tree: tree, america: america, canada: canada, usa: usa} = regions!()
    page = open_tree(conn, tree)

    edit(page, canada, %{"name" => "Canada", "description" => "Ten provinces"})
    assert answer(page, "status") == "Category updated"
    refute_push_event(page, "focus-into-view", %{})

    assert %{name: "Canada", description: "Ten provinces", parent_id: parent_id} = stored(canada)
    assert parent_id == america.id

    for {language, conn, parent, sentence, names} <- [
          {"en", conn, america, "“USA” now sits under “Amerika”.", ["USA", "Amerika"]},
          {"en", conn, nil, "“USA” now sits on the top level.", ["USA"]},
          {"de", german(conn), america, "„USA“ liegt jetzt unter „Amerika“.", ["USA", "Amerika"]},
          {"de", german(conn), nil, "„USA“ liegt jetzt auf der obersten Ebene.", ["USA"]}
        ] do
      page = open_tree(conn, tree)
      edit(page, usa, %{"parent_id" => "#{parent && parent.id}"})

      assert {language, stored(usa).parent_id} == {language, parent && parent.id}
      assert answer(page, "status") == sentence
      assert isolated(page) == names
      assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
      if parent, do: assert(open?(page, parent))
    end
  end

  # User story (#940; board 02 "a category below level 32 is refused"; #1211):
  # As the operator adding a category under the deepest one a tree allows, or
  # moving one whose own sub-categories would then reach past it,
  # I want the page to refuse it in its result slot, saying where the category
  # would have gone, the bound and what to pick instead, and to bring that
  # refusal to me,
  # so that I am not told "Category created" for a category every level column
  # then reads wrong.
  #
  # Acceptance criteria:
  # - The sentence names the level the category would sit on, the parent's
  #   stored name in <bdi>.
  # - The refusal is brought into view and focused; the tree stays as it was.
  test "a category past level 32 is refused, added or moved, and the refusal is focused",
       %{conn: conn} do
    tree = tree!("Tiefentest")

    levels =
      Enum.scan(1..32, nil, fn level, parent ->
        category!(tree, "Stufe #{level}", parent_id: parent && parent.id)
      end)

    branch = category!(tree, "Ast")
    category!(tree, "Blatt", parent_id: branch.id)
    shape = stored_shape(tree)

    add = fn page ->
      under = %{"name" => "Stufe 33", "parent_id" => "#{Enum.at(levels, 31).id}"}
      page |> form(".category-form", %{"category" => under}) |> render_submit()
    end

    move = &edit(&1, branch, %{"parent_id" => "#{Enum.at(levels, 30).id}"})

    for {conn, change, parent, sentence} <- [
          {conn, add, "Stufe 32",
           "Not added: under “Stufe 32” the new category would sit on level 33 — a " <>
             "classification has at most 32 levels. Under “Parent”, pick a category higher up."},
          {german(conn), add, "Stufe 32",
           "Nicht angelegt: Unter „Stufe 32“ läge die neue Kategorie auf Ebene 33 — eine " <>
             "Klassifizierung hat höchstens 32 Ebenen. Bei „Übergeordnet“ eine Kategorie " <>
             "weiter oben wählen."},
          {conn, move, "Stufe 31",
           "Not moved: under “Stufe 31” a category would sit on level 33 — a classification " <>
             "has at most 32 levels. Under “Parent”, pick a category higher up."},
          {german(conn), move, "Stufe 31",
           "Nicht verschoben: Unter „Stufe 31“ käme eine Kategorie auf Ebene 33 — eine " <>
             "Klassifizierung hat höchstens 32 Ebenen. Bei „Übergeordnet“ eine Kategorie " <>
             "weiter oben wählen."}
        ] do
      page = open_tree(conn, tree)
      change.(page)

      assert answer(page, "alert") == sentence
      assert isolated(page) == [parent]
      assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
    end

    assert stored_shape(tree) == shape
  end

  # User story (#940; board 02, found while drawing 6):
  # As the operator reading a refusal of a category's parent on the German
  # page,
  # I want the field it names in German, as the rest of the sentence is,
  # so that the page does not open a refusal with the English "Parent".
  test "a parent that would close a loop is refused with its field in the page's language",
       %{conn: conn} do
    %{tree: tree, europe: europe, germany: germany} = regions!()

    for {conn, sentence} <- [
          {conn, "Parent category would make the category its own ancestor"},
          {german(conn),
           "Übergeordnete Kategorie würde die Kategorie zu ihrer eigenen Oberkategorie machen"}
        ] do
      page = open_tree(conn, tree)

      render_hook(page, "update_category", %{
        "category" => %{"id" => "#{europe.id}", "parent_id" => "#{germany.id}"}
      })

      assert answer(page, "alert") == sentence
    end

    assert stored(europe).parent_id == nil
  end

  # User story (#1494, N-06 of the security review of 2026-11-11):
  # As the operator moving securities in the built-in asset-class tree,
  # I want a move onto a group node refused with a sentence that names the
  # group and its classes, and the focus brought to it,
  # so that I see why nothing moved and which class to pick instead.
  test "a security moved onto a group of asset classes stays, and the refusal names its classes",
       %{conn: conn} do
    security = create_security!(name: "Kestrel Turbo", asset_class: "equity")
    {asset, categories} = builtin!("asset_class")
    leverage = Enum.find(categories, &(&1.key == "leverage_products"))

    page = conn |> german() |> open_tree(asset)

    render_hook(page, "assign_securities", %{
      "security_ids" => [security.id],
      "classification_id" => asset.id,
      "category_id" => leverage.id
    })

    assert answer(page, "alert") ==
             "Nicht verschoben: „Hebelprodukte“ fasst Anlageklassen zusammen und ist selbst " <>
               "keine. Eine ihrer Klassen wählen: Optionsschein, Knock-out-Produkt, " <>
               "Faktor-Zertifikat."

    assert_push_event(page, "focus-into-view", %{id: "classifications-result"})
    assert Catalog.get_security(security.id).asset_class == "equity"
  end

  # User story:
  # As a maintainer using the new-category form on a classification tree,
  # I want the "Current positions only" checkbox and its label on one line,
  # so that the pair reads as one control instead of a bare box with a bold
  # label stacked underneath running into the next field (UX-DR19, issue
  # 635 — the global grid label stacked its children).
  #
  # Acceptance criteria:
  # - A label wrapping a checkbox lays out as a one-line flex control.
  # - The checkbox loses the 34px text-input min-height and takes the
  #   accent colour. (The markup was correct; the defect was CSS-level.)
  test "checkbox labels lay out box and label on one line (issue 635)" do
    css = File.read!("priv/static/app.css")

    assert css =~ ~r/label:has\(> input\[type="checkbox"\]\)\s*\{[^}]*display:\s*flex/s
    assert css =~ ~r/input\[type="checkbox"\]\s*\{[^}]*min-height:\s*0/s
    assert css =~ ~r/input\[type="checkbox"\]\s*\{[^}]*accent-color:\s*var\(--color-accent\)/s
  end
end
