defmodule PortfolixirWeb.ClassificationsLiveTest do
  use PortfolixirWeb.ConnCase

  alias Portfolixir.Actor

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures

  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios.Targets

  # User story:
  # As a portfolio maintainer,
  # I want a Portfolio-Performance-style classifications view: a sidebar list of
  # trees with a "+" to add more, and a detail pane per tree with an "Unsorted"
  # folder I can drag securities out of into (nested) categories,
  # so that organising holdings feels like working with folders.

  # Mounts the LiveView and drains its async holdings load before returning.
  # Every mount starts a holdings task (issue #334); a test exiting while the
  # task is in flight races the shared sandbox owner teardown and fails a
  # later test (flake). No test here asserts the pre-async skeleton.
  defp live_drained(conn, path) do
    {:ok, view, html} = live(conn, path)
    render_async(view)
    {:ok, view, html}
  end

  defp security!(attrs \\ %{}) do
    base = %{name: "Arbolia", currency_code: "USD", asset_class: "equity"}

    {:ok, security} =
      Catalog.create_security(Portfolixir.Actor.owner_ui(), Map.merge(base, attrs))

    security
  end

  # User story (ADR-0022):
  # As a local portfolio maintainer,
  # I want the Classifications page itself to list my trees,
  # so that every tree stays reachable now that the per-classification tree
  # left the sidebar — the page owns tree management.
  #
  # Acceptance criteria:
  # - /classifications lists each classification as a link to its detail page,
  #   built-ins marked as such.
  # - The page offers the New-classification action.
  # - The stale "pick a classification on the left" copy is gone.
  test "index lists the classification trees as links", %{conn: conn} do
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")

    {:ok, view, html} = live_drained(conn, "/classifications")

    assert has_element?(
             view,
             ~s([data-role="classification-index"] a[href="/classifications/#{asset.id}"]),
             "Asset class"
           )

    assert html =~ "Currency"
    assert has_element?(view, ~s(a[href="/classifications/new"]))
    refute html =~ "on the left"
  end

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
  test "built-in trees speak the locale; custom trees keep their names", %{conn: conn} do
    Classifications.ensure_builtins()

    {:ok, custom} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Meine Strategie"})

    de_conn = put_req_header(conn, "accept-language", "de")
    {:ok, _view, html} = live_drained(de_conn, "/classifications")

    assert html =~ "Anlageklasse"
    assert html =~ "Währung"
    assert html =~ "Meine Strategie"
    refute html =~ ">Asset class<"
    refute html =~ ">Currency<"

    asset = Classifications.get_classification_by_key("asset_class")

    {:ok, _view, detail} =
      live_drained(
        Phoenix.ConnTest.build_conn() |> put_req_header("accept-language", "de"),
        "/classifications/#{asset.id}"
      )

    assert detail =~ "Anlageklasse"

    # The Wealth allocation tree selector speaks the locale too.
    world = base_world()
    security = create_security!(name: "Locale ETF", ticker: "LOC")
    buy!(world, security)

    {:ok, wealth_view, _} =
      live(
        Phoenix.ConnTest.build_conn() |> put_req_header("accept-language", "de"),
        "/portfolio?tab=allocation"
      )

    wealth = render_async(wealth_view)
    assert wealth =~ "Anlageklasse"

    _ = custom
  end

  test "shows a built-in tree as read-only with an Unsorted folder", %{conn: conn} do
    security!()
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")

    {:ok, _view, html} = live_drained(conn, "/classifications/#{asset.id}")

    assert html =~ "Built-in"
    assert html =~ "Unsorted"
    # built-in trees expose no editing affordances
    refute html =~ "Delete classification"
  end

  test "creates a custom classification and redirects to its detail", %{conn: conn} do
    {:ok, view, _html} = live_drained(conn, "/classifications/new")

    assert {:ok, detail, html} =
             view
             |> form("#classification-form", classification: %{name: "Strategy"})
             |> render_submit()
             |> follow_redirect(conn)

    assert html =~ "Strategy"
    assert html =~ "Delete classification"

    # Drain the detail view's async holdings load before the test (and with
    # it the shared sandbox owner) exits — otherwise the in-flight task races
    # the ownership teardown and fails a later test (flake).
    render_async(detail)
  end

  # User story:
  # As a maintainer with many securities in a tree,
  # I want categories collapsed by default, long names truncated with a tooltip,
  # and the ticker shown, so the view is not one long wall of expanded rows.
  test "collapses categories by default, expands on search, shows ticker + tooltip", %{conn: conn} do
    security = security!(%{name: "Some Very Long ETF Name UCITS Acc", ticker_symbol: "VLN"})

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        category.id
      )

    {:ok, view, html} = live_drained(conn, "/classifications/#{classification.id}")

    # Categories start collapsed (no `open` attribute on the cat-node details).
    refute html =~ ~r/<details class="cat-node" open/
    # The ticker is shown and the full name is available via a title tooltip.
    assert html =~ "VLN"
    assert html =~ ~s(title="Some Very Long ETF Name UCITS Acc")

    # Searching expands matching categories so results stay visible.
    filtered =
      view
      |> form(".tree-search", %{"query" => "Long"})
      |> render_change()

    assert filtered =~ ~r/<details class="cat-node" open/
  end

  test "assigns and unassigns many securities via the bulk events", %{conn: conn} do
    one = security!(%{name: "One"})
    two = security!(%{name: "Two"})

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    render_hook(view, "assign_securities", %{
      "security_ids" => [one.id, two.id],
      "classification_id" => classification.id,
      "category_id" => category.id
    })

    assert length(assignments(classification.id)) == 2

    render_hook(view, "unassign_many", %{
      "security_ids" => [one.id, two.id],
      "classification_id" => classification.id
    })

    assert assignments(classification.id) == []
  end

  test "renders the multiselect toolbar on an editable tree", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, _category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, _view, html} = live_drained(conn, "/classifications/#{classification.id}")

    assert html =~ "data-select-toolbar"
    assert html =~ "Move to category"
  end

  test "exposes a parent select for building nested categories", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, _parent} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Equity"
      })

    {:ok, _view, html} = live_drained(conn, "/classifications/#{classification.id}")

    assert html =~ "Top level"
    assert html =~ "Equity"
  end

  test "rejects dropping onto a built-in tree", %{conn: conn} do
    security = security!()
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")

    # A category of the tree itself: an id no category carries is an
    # unreadable payload, which the page ignores (E25 S4, F17).
    [category | _] = Classifications.list_categories(asset.id)

    {:ok, view, _html} = live_drained(conn, "/classifications/#{asset.id}")

    html =
      render_hook(view, "assign_security", %{
        "security_id" => security.id,
        "classification_id" => asset.id,
        "category_id" => category.id
      })

    assert html =~ "cannot be edited"
  end

  test "filters the tree to securities matching the search", %{conn: conn} do
    security!(%{name: "Arbolia"})
    security!(%{name: "Mirelund"})

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, view, html} = live_drained(conn, "/classifications/#{classification.id}")
    assert html =~ "Arbolia"
    assert html =~ "Mirelund"

    filtered =
      view
      |> form("form.tree-search", %{"query" => "mirel"})
      |> render_change()

    assert filtered =~ "Mirelund"
    refute filtered =~ "Arbolia"
  end

  test "edits an existing category's name and description inline", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{category.id}']")
    |> render_click()

    assert has_element?(view, "form.cat-edit-form")

    view
    |> form("form.cat-edit-form", %{
      "category" => %{
        "id" => "#{category.id}",
        "name" => "Core holdings",
        "description" => "Buy and hold"
      }
    })
    |> render_submit()

    reloaded = Classifications.get_category(category.id)
    assert reloaded.name == "Core holdings"
    assert reloaded.description == "Buy and hold"
  end

  # User story:
  # As a maintainer (and against a crafted socket payload),
  # I want non-numeric or non-finite weights to be rejected gracefully,
  # so a bad value never crashes the plan editor.
  #
  # Acceptance criteria:
  # - A "NaN"/"Infinity" weight (which the number input's min/max can't stop on a
  #   crafted payload) does not crash the LiveView; nothing is persisted.
  test "rejects non-finite weights without crashing", %{conn: conn} do
    %{portfolio: portfolio} = base_world()
    classification = tree!("Strategy")
    equity = category!(classification, "Equity")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    view |> element("button[phx-click='create_soll_plan']") |> render_click()

    # A crafted submit with a non-finite value: the process must survive.
    view
    |> form("#soll-plan-form", %{"weights" => %{"#{equity.id}" => "NaN"}})
    |> render_submit()

    view |> form("#soll-view-cash-form", %{"cash_target" => "Infinity"}) |> render_submit()

    assert Process.alive?(view.pid)
    # Nothing crept into the plan from the bad payload.
    assert Targets.list_targets(portfolio.id, classification_id: classification.id, view: nil) ==
             []

    assert is_nil(Targets.get_cash_target(portfolio.id, view: nil))
  end

  # Exercises the category/classification lifecycle events end to end (the writes
  # are now actor-first + journaled, #353): create a category, recolor it, delete
  # it, then delete the classification.
  test "creates, recolors and deletes categories and the classification via live events",
       %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Lifecycle"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    render_hook(view, "create_category", %{
      "category" => %{"classification_id" => to_string(classification.id), "name" => "Core"}
    })

    category =
      Portfolixir.Repo.get_by(Portfolixir.Classifications.Category,
        classification_id: classification.id,
        name: "Core"
      )

    assert category

    render_hook(view, "recolor_category", %{
      "category_id" => to_string(category.id),
      "color" => "#abcdef"
    })

    assert Portfolixir.Repo.get(Portfolixir.Classifications.Category, category.id).color ==
             "#abcdef"

    # Sprint 26 V4: each delete confirms in its dialog.
    render_hook(view, "ask_delete_category", %{"id" => to_string(category.id)})

    render_hook(view, "confirm_delete_preview", %{
      "kind" => "category",
      "id" => to_string(category.id)
    })

    refute Portfolixir.Repo.get(Portfolixir.Classifications.Category, category.id)

    render_hook(view, "ask_delete_classification", %{})

    assert {:error, {:live_redirect, %{to: "/classifications"}}} =
             render_hook(view, "confirm_delete_preview", %{
               "kind" => "classification",
               "id" => to_string(classification.id)
             })

    refute Classifications.get_classification(classification.id)
  end

  # User story (#940; board 02 "a category below level 32 is refused"):
  # As the operator adding a category under the deepest one a tree allows,
  # I want the page to refuse it in the page's result slot, saying where the
  # category would have gone, the bound and what to pick instead, and to
  # bring that refusal to me,
  # so that I am not told "Category created" for a category every level
  # column then reads wrong.
  #
  # Acceptance criteria:
  # - Picking the category on level 32 as the parent and adding answers, in
  #   the result slot, "Nicht angelegt: Unter „Stufe 32“ läge die neue
  #   Kategorie auf Ebene 33 — eine Klassifizierung hat höchstens 32 Ebenen.
  #   Bei „Übergeordnet“ eine Kategorie weiter oben wählen." (English: "Not
  #   added: under “Stufe 32” the new category would sit on level 33 — a
  #   classification has at most 32 levels. Under “Parent”, pick a category
  #   higher up."), the stored name in <bdi>.
  # - The refusal is brought into view and focused (found while drawing, 5);
  #   nothing is created.
  test "a category below level 32 is refused in the page's result slot", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Tiefentest"})

    deepest =
      Enum.reduce(1..32, nil, fn level, parent ->
        {:ok, category} =
          Classifications.create_category(Actor.owner_ui(), %{
            classification_id: classification.id,
            name: "Stufe #{level}",
            parent_id: parent && parent.id
          })

        category
      end)

    for {locale, sentence} <- [
          {"de",
           "Nicht angelegt: Unter „<bdi>Stufe 32</bdi>“ läge die neue Kategorie auf Ebene 33 — " <>
             "eine Klassifizierung hat höchstens 32 Ebenen. Bei „Übergeordnet“ eine Kategorie " <>
             "weiter oben wählen."},
          {"en",
           "Not added: under “<bdi>Stufe 32</bdi>” the new category would sit on level 33 — " <>
             "a classification has at most 32 levels. Under “Parent”, pick a category higher up."}
        ] do
      {:ok, view, _html} =
        live_drained(conn, "/classifications/#{classification.id}?locale=#{locale}")

      view
      |> form(".category-form", %{
        "category" => %{"name" => "Stufe 33", "parent_id" => to_string(deepest.id)}
      })
      |> render_submit()

      assert view |> element("#classifications-result") |> render() =~ sentence
      assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
    end

    refute Portfolixir.Repo.get_by(Portfolixir.Classifications.Category,
             classification_id: classification.id,
             name: "Stufe 33"
           )
  end

  # User story (#940; board 02, found while drawing 6):
  # As the operator reading a refusal of a category's parent on the German
  # page,
  # I want the field it names in German, as the rest of the sentence is,
  # so that the page does not open a refusal with the English "Parent".
  #
  # Acceptance criteria:
  # - A parent that would make a category its own ancestor answers, in the
  #   result slot, "Übergeordnete Kategorie würde die Kategorie zu ihrer
  #   eigenen Oberkategorie machen" (English: "Parent category would make the
  #   category its own ancestor").
  # - Nothing is moved.
  test "a parent refusal names its field in the page's language", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Zyklustest"})

    {:ok, root} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Wurzel"
      })

    {:ok, child} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Zweig",
        parent_id: root.id
      })

    for {locale, sentence} <- [
          {"de",
           "Übergeordnete Kategorie würde die Kategorie zu ihrer eigenen Oberkategorie machen"},
          {"en", "Parent category would make the category its own ancestor"}
        ] do
      {:ok, view, _html} =
        live_drained(conn, "/classifications/#{classification.id}?locale=#{locale}")

      render_hook(view, "update_category", %{
        "category" => %{"id" => to_string(root.id), "parent_id" => to_string(child.id)}
      })

      assert view |> element("#classifications-result") |> render() =~ sentence
    end

    assert Portfolixir.Repo.reload!(root).parent_id == nil
  end

  defp regions_tree do
    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Regionen"})

    category = fn name, parent ->
      {:ok, category} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: name,
          parent_id: parent && parent.id
        })

      category
    end

    europe = category.("Europa", nil)
    germany = category.("Deutschland", europe)
    america = category.("Amerika", nil)
    canada = category.("Kanada", america)
    usa = category.("USA", nil)

    %{
      classification: classification,
      europe: europe,
      germany: germany,
      america: america,
      canada: canada,
      usa: usa
    }
  end

  defp parent_options(view) do
    view
    |> element("form.cat-edit-form .recolor-label select[name='category[parent_id]']")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.find("option")
    |> Enum.map(fn option ->
      {option |> Floki.attribute("value") |> List.first(), Floki.text(option) |> String.trim(),
       Floki.attribute(option, "selected") != []}
    end)
  end

  # User story (#1211, Sprint 21 γ6, board 06 ②, pick N18 A):
  # As the operator restructuring a classification tree,
  # I want a "Parent" select in a category's edit form,
  # so that I can move "USA" under "Amerika" on screen instead of deleting and
  # re-creating it, which loses its assignments.
  #
  # Acceptance criteria:
  # - The edit form carries "Parent" ("Übergeordnet") in `.recolor-label`,
  #   after the description: "— Top level —" and every category, indented as
  #   in "New category", the current parent selected; the category itself and
  #   its descendants are left out, so a cycle cannot be picked.
  # - Saving a new parent moves the category and answers "“USA” now sits
  #   under “Amerika”." („USA“ liegt jetzt unter „Amerika“.), the names in
  #   <bdi>; the new parent chain renders open, so the moved row stays in view.
  # - Saving the top level answers "“USA” now sits on the top level."
  #   („USA“ liegt jetzt auf der obersten Ebene.).
  # - An edit that does not change the parent keeps "Category updated".
  test "the edit form moves a category under another parent", %{conn: conn} do
    %{classification: classification, europe: europe, germany: germany} =
      tree = regions_tree()

    %{america: america, canada: canada, usa: usa} = tree

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Europa's options leave out Europa and Deutschland; the top level is
    # selected.
    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{europe.id}']")
    |> render_click()

    assert has_element?(view, "form.cat-edit-form .recolor-label", "Parent")

    assert parent_options(view) == [
             {"", "— Top level —", true},
             {"#{america.id}", "Amerika", false},
             {"#{canada.id}", "— Kanada", false},
             {"#{usa.id}", "USA", false}
           ]

    # Kanada's current parent is selected.
    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{canada.id}']")
    |> render_click()

    assert {"#{america.id}", "Amerika", true} in parent_options(view)
    refute Enum.any?(parent_options(view), fn {value, _, _} -> value == "#{canada.id}" end)
    assert {"#{germany.id}", "— Deutschland", false} in parent_options(view)

    # A rename that keeps the parent keeps its answer.
    view
    |> form("form.cat-edit-form", %{"category" => %{"name" => "Kanada"}})
    |> render_submit()

    assert view |> element("#classifications-result-status") |> render() =~ "Category updated"
    assert Portfolixir.Repo.reload!(canada).parent_id == america.id

    # USA moves under Amerika; the new parent chain is open.
    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{usa.id}']")
    |> render_click()

    view
    |> form("form.cat-edit-form", %{"category" => %{"parent_id" => "#{america.id}"}})
    |> render_submit()

    assert Portfolixir.Repo.reload!(usa).parent_id == america.id

    assert view |> element("#classifications-result-status") |> render() =~
             "“<bdi>USA</bdi>” now sits under “<bdi>Amerika</bdi>”."

    assert has_element?(view, "details.cat-node[open][data-category='#{america.id}']")

    # And back to the top level.
    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{usa.id}']")
    |> render_click()

    view
    |> form("form.cat-edit-form", %{"category" => %{"parent_id" => ""}})
    |> render_submit()

    assert Portfolixir.Repo.reload!(usa).parent_id == nil

    assert view |> element("#classifications-result-status") |> render() =~
             "“<bdi>USA</bdi>” now sits on the top level."

    # The German sentences.
    {:ok, de, _html} = live_drained(conn, "/classifications/#{classification.id}?locale=de")

    de |> element("button[phx-click='edit_category'][phx-value-id='#{usa.id}']") |> render_click()
    assert has_element?(de, "form.cat-edit-form .recolor-label", "Übergeordnet")

    de
    |> form("form.cat-edit-form", %{"category" => %{"parent_id" => "#{america.id}"}})
    |> render_submit()

    assert de |> element("#classifications-result-status") |> render() =~
             "„<bdi>USA</bdi>“ liegt jetzt unter „<bdi>Amerika</bdi>“."

    de |> element("button[phx-click='edit_category'][phx-value-id='#{usa.id}']") |> render_click()

    de
    |> form("form.cat-edit-form", %{"category" => %{"parent_id" => ""}})
    |> render_submit()

    assert de |> element("#classifications-result-status") |> render() =~
             "„<bdi>USA</bdi>“ liegt jetzt auf der obersten Ebene."
  end

  # User story (#1211, Sprint 21 γ6, board 06 ②; the γ closing act, DC2;
  # closes #1323):
  # As the operator pressing ✎ on a category,
  # I want the category I edit to stay open, with every category above it,
  # so that its edit form and its "Parent" select are on the screen, not
  # collapsed away until I reopen the row.
  #
  # Acceptance criteria:
  # - ✎ on "Deutschland" (under "Europa") renders both `details.cat-node`
  #   open, the edit form inside "Deutschland": the server keeps the open
  #   state (`opened_ids`) the re-render would otherwise drop, the
  #   mechanism the move uses for its new parent chain.
  # - ✎ on the top-level "Europa" renders it open.
  test "the edit button keeps the edited category and its ancestors open", %{conn: conn} do
    %{classification: classification, europe: europe, germany: germany} = regions_tree()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    refute has_element?(view, "details.cat-node[open][data-category='#{germany.id}']")

    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{germany.id}']")
    |> render_click()

    assert has_element?(view, "details.cat-node[open][data-category='#{germany.id}']")
    assert has_element?(view, "details.cat-node[open][data-category='#{europe.id}']")

    assert has_element?(
             view,
             "details.cat-node[open][data-category='#{germany.id}'] form.cat-edit-form"
           )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("button[phx-click='edit_category'][phx-value-id='#{europe.id}']")
    |> render_click()

    assert has_element?(view, "details.cat-node[open][data-category='#{europe.id}']")
  end

  # User story (#1211, Sprint 21 γ6, board 06 ②, pick N18 A, the refusal):
  # As the operator moving a category whose sub-tree would then reach past
  # the tree's last level,
  # I want the move refused in the page's result slot, saying where it would
  # have gone, the level, the bound and what to pick instead,
  # so that a move never leaves a category every level column reads wrong
  # (#940).
  #
  # Acceptance criteria:
  # - "Not moved: under “Stufe 31” a category would sit on level 33 — a
  #   classification has at most 32 levels. Under “Parent”, pick a category
  #   higher up." („Nicht verschoben: Unter „Stufe 31“ käme eine Kategorie auf
  #   Ebene 33 — …“), the level the changeset states, the name in <bdi>.
  # - The refusal is brought into view and focused; nothing moves.
  test "a move past level 32 is refused in the page's result slot", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Tiefentest"})

    create = fn name, parent ->
      {:ok, category} =
        Classifications.create_category(Actor.owner_ui(), %{
          classification_id: classification.id,
          name: name,
          parent_id: parent && parent.id
        })

      category
    end

    level_31 = Enum.reduce(1..31, nil, fn level, parent -> create.("Stufe #{level}", parent) end)
    branch = create.("Ast", nil)
    _leaf = create.("Blatt", branch)

    for {locale, sentence} <- [
          {"de",
           "Nicht verschoben: Unter „<bdi>Stufe 31</bdi>“ käme eine Kategorie auf Ebene 33 — " <>
             "eine Klassifizierung hat höchstens 32 Ebenen. Bei „Übergeordnet“ eine Kategorie " <>
             "weiter oben wählen."},
          {"en",
           "Not moved: under “<bdi>Stufe 31</bdi>” a category would sit on level 33 — " <>
             "a classification has at most 32 levels. Under “Parent”, pick a category higher up."}
        ] do
      {:ok, view, _html} =
        live_drained(conn, "/classifications/#{classification.id}?locale=#{locale}")

      view
      |> element("button[phx-click='edit_category'][phx-value-id='#{branch.id}']")
      |> render_click()

      view
      |> form("form.cat-edit-form", %{"category" => %{"parent_id" => "#{level_31.id}"}})
      |> render_submit()

      assert view |> element("#classifications-result-alert") |> render() =~ sentence
      assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
    end

    assert Portfolixir.Repo.reload!(branch).parent_id == nil
  end

  defp assignments(classification_id) do
    Classifications.list_trees()
    |> Enum.find(&(&1.classification.id == classification_id))
    |> Map.fetch!(:assignments)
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

  # --- S35 L2 begin ---
  # User story (#1494, N-06 of the security review of 2026-11-11):
  # As the operator moving securities in the built-in asset-class tree,
  # I want a move onto a group node refused with a sentence that names the
  # group and its classes, and the focus brought to it,
  # so that I see why nothing moved and which class to pick instead.
  #
  # Acceptance criteria:
  # - Moving onto „Hebelprodukte“ stores nothing: the security keeps its class.
  # - The page's result slot says, in German, that the group is none of the
  #   classes and names its three classes.
  # - The page moves the focus to the result slot (Sprint 34's process
  #   finding 2: an action's test asserts its sentence and its focus).
  test "a move onto a group node of the asset-class tree is refused with its sentence and focus (#1494)",
       %{conn: conn} do
    security = security!(%{name: "Kestrel Turbo", asset_class: "equity"})
    Classifications.ensure_builtins()
    asset = Classifications.get_classification_by_key("asset_class")

    leverage =
      asset.id
      |> Classifications.list_categories()
      |> Enum.find(&(&1.key == "leverage_products"))

    conn =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{asset.id}")

    render_hook(view, "assign_securities", %{
      "security_ids" => [security.id],
      "classification_id" => asset.id,
      "category_id" => leverage.id
    })

    assert Catalog.get_security(security.id).asset_class == "equity"

    alert =
      view
      |> element("#classifications-result-alert")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()
      |> String.replace(~r/\s+/, " ")

    assert alert =~
             "Nicht verschoben: „Hebelprodukte“ fasst Anlageklassen zusammen und ist selbst " <>
               "keine. Eine ihrer Klassen wählen: Optionsschein, Knock-out-Produkt, " <>
               "Faktor-Zertifikat."

    assert_push_event(view, "focus-into-view", %{id: "classifications-result"})
  end

  # --- S35 L2 end ---
end
