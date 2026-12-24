defmodule PortfolixirWeb.ClassificationsLiveTest do
  use PortfolixirWeb.ConnCase

  alias Portfolixir.Actor

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures

  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Portfolios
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

  # User story:
  # As a new user who created categories but hasn't sorted holdings into them
  # yet, I want the Classifications page to tell me holdings are still unassigned
  # and how to fix it, so the portfolio's large "Unassigned" share is not a dead
  # end (#499).
  test "nudges to assign securities when categories exist but some are unsorted (#499)",
       %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, _core} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    _sec = security!(%{name: "Unassigned Co"})

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Show all securities so the unassigned one is listed under Unsorted.
    view
    |> element("form[phx-change='toggle_current_only']")
    |> render_change(%{"current_only" => "false"})

    assert has_element?(view, "[data-role='assignment-nudge']")
    assert render(view) =~ "category"
  end

  # User story:
  # As a maintainer setting target weights, I want the editor to warn me when a
  # target sits on a category with nothing assigned to it (#501), so I don't set
  # a target that can never be reached and shows permanent drift.
  test "warns when a target is set on a category with no assigned positions (#501)",
       %{conn: conn} do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
        name: "P",
        base_currency_code: "EUR"
      })

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, empty} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Empty"
      })

    {:ok, filled} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Filled"
      })

    security = security!(%{name: "Held Co"})

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        security.id,
        classification.id,
        filled.id
      )

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), portfolio.id, classification.id, [
        %{"category_id" => empty.id, "target_weight" => "0.5"},
        %{"category_id" => filled.id, "target_weight" => "0.5"}
      ])

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # Exactly one warning — on the empty category, not the one with an assignment.
    assert has_element?(view, "[data-role='empty-category-warning']")

    warnings =
      view |> render() |> :binary.matches(~s(data-role="empty-category-warning")) |> length()

    assert warnings == 1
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

  test "assigns and unassigns a security via the drag events", %{conn: conn} do
    security = security!()

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    render_hook(view, "assign_security", %{
      "security_id" => security.id,
      "classification_id" => classification.id,
      "category_id" => category.id
    })

    expected = [%{security_id: security.id, category_id: category.id}]
    assert assignments(classification.id) == expected

    render_hook(view, "unassign", %{
      "security_id" => security.id,
      "classification_id" => classification.id
    })

    assert assignments(classification.id) == []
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
  # As a portfolio maintainer reviewing a classification tree,
  # I want each assigned security to show its current quantity and market value
  # and, by default, to hide securities I no longer hold (with a per-category
  # "+N without holdings" counter), so legacy/sold positions don't clutter the
  # view and the category totals reflect what I actually own.
  #
  # Acceptance criteria:
  # - Each assigned security shows current quantity (summed across all
  #   securities accounts) and current EUR market value.
  # - A "current positions only" toggle (default ON) hides zero-holding
  #   securities; a per-category counter shows "+N without holdings".
  # - Category rows aggregate value and position count of the VISIBLE
  #   securities.
  test "shows holdings/value, hides sold positions by default, toggles to show all", %{conn: conn} do
    world = base_world()
    active = create_security!(name: "Active ETF", ticker: "ACT", currency: "EUR")
    sold = create_security!(name: "Sold ETF", ticker: "SLD", currency: "EUR")

    # Fund the cash account, then build one active and one fully sold position.
    deposit!(world, "10000", ~D[2026-01-01])
    buy!(world, active, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(world, sold, quantity: "5", price: "50", date: ~D[2026-01-02])
    sell!(world, sold, quantity: "5", price: "60", date: ~D[2026-01-03])

    # Price the active position via a quote: 10 * 110 = 1,100.00 EUR.
    put_quote!(active, ~D[2026-01-05], "110")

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
        active.id,
        classification.id,
        category.id
      )

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        sold.id,
        classification.id,
        category.id
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    # The async holdings load completes; render the up-to-date DOM.
    html = render(view)

    # Default (current positions only ON): the active position is shown with its
    # quantity and EUR market value; the sold position is hidden.
    assert html =~ "Active ETF"
    assert html =~ "10"
    assert html =~ "1,100.00"
    refute html =~ "Sold ETF"

    # The per-category counter discloses the hidden zero-holding security.
    assert html =~ ~r/data-role="without-holdings"[^>]*>\s*\+1/

    # The category aggregates the value and count of the VISIBLE securities.
    assert html =~ ~r/data-role="category-value"[^>]*>\s*1,100\.00/
    assert html =~ ~r/data-role="category-positions"[^>]*>\s*1\b/

    # Toggling "current positions only" OFF reveals the sold position too.
    shown =
      view
      |> element("form[phx-change='toggle_current_only']")
      |> render_change(%{"current_only" => "false"})

    assert shown =~ "Active ETF"
    assert shown =~ "Sold ETF"

    # With every position visible, the "+N without holdings" counter is gone and
    # the category now aggregates both positions (1,100.00 + 0.00 sold = still
    # 1,100.00 in value, but two visible positions).
    refute shown =~ ~r/data-role="without-holdings"/
    assert shown =~ ~r/data-role="category-positions"[^>]*>\s*2\b/
  end

  # =====================================================================
  # SOLL plan editor (ADR-0020, Story 4 / issue #467)
  # =====================================================================

  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios.Targets

  # A custom classification with two categories on top of the base world, so the
  # SOLL editor has a portfolio, a view and categories to steer.
  defp soll_world do
    world = base_world()

    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Strategy"})

    {:ok, equity} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Equity"
      })

    {:ok, bonds} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Bonds"
      })

    Map.merge(world, %{classification: classification, equity: equity, bonds: bonds})
  end

  # User story:
  # As a portfolio maintainer,
  # I want to define a view's SOLL plan (per-category target weights and a cash
  # target) for a classification on the classifications page, for the view the
  # screen reads ("Everything" by default),
  # so that each view carries its own coherent 100% steering plan.
  #
  # Acceptance criteria:
  # - The SOLL area's head names the scope it edits ("für Ansicht Alles");
  #   the view switcher above it picks the scope (#1091, pick J10 A).
  # - With no plan yet, the editor shows the empty state ("Plan anlegen").
  # - Saving per-category weights writes the (Gesamt, classification) plan,
  #   and the view's cash target is saved in its own row (S37 L1); the
  #   values round-trip into the Targets context.
  test "creates a Gesamt SOLL plan with category weights and a cash target", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity, bonds: bonds} =
      soll_world()

    {:ok, view, html} = live_drained(conn, "/classifications/#{classification.id}")

    # The editor edits the Everything plan and says so; the empty state invites
    # a plan.
    assert has_element?(view, ~s([data-role="soll-editor-scope"]), "for view Everything")
    refute has_element?(view, "select[name='soll_view']")
    assert html =~ "Create plan"

    # Materialise the empty plan, then save weights, and the cash target in
    # its own row.
    view |> element("button[phx-click='create_soll_plan']") |> render_click()

    view
    |> form("#soll-plan-form", %{
      "weights" => %{
        "#{equity.id}" => "60",
        "#{bonds.id}" => "30"
      }
    })
    |> render_submit()

    view |> form("#soll-view-cash-form", %{"cash_target" => "10"}) |> render_submit()

    targets =
      portfolio.id
      |> Targets.list_targets(classification_id: classification.id, view: nil)
      |> Map.new(&{&1.category_id, &1.target_weight})

    assert Decimal.equal?(targets[equity.id], Decimal.new("0.6"))
    assert Decimal.equal?(targets[bonds.id], Decimal.new("0.3"))
    assert Decimal.equal?(Targets.get_cash_target(portfolio.id, view: nil), Decimal.new("0.1"))
  end

  # User story:
  # As a maintainer reopening an existing plan,
  # I want the editor pre-filled with the plan's stored weights and cash target,
  # so I can review and edit it rather than re-enter it.
  #
  # Acceptance criteria:
  # - A plan that exists renders filled inputs and a "Plan löschen" action.
  test "shows an existing plan filled, with a delete action", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.75"}],
        view: nil
      )

    :ok = Targets.set_cash_target(Actor.owner_ui(), portfolio.id, "0.25", view: nil)

    {:ok, view, html} = live_drained(conn, "/classifications/#{classification.id}")

    assert html =~ "Delete plan"
    # Weights are shown as percentages (75% / 25%).
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='75']")
    assert has_element?(view, "input[name='cash_target'][value='25']")
  end

  # User story:
  # As a maintainer who set up a plan under one view,
  # I want to delete a view's plan,
  # so the portfolio page falls back to IST-only for that view.
  #
  # Acceptance criteria:
  # - "Plan löschen" removes the plan; afterwards no plan exists.
  test "deletes a plan and falls back to no plan", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.5"}],
        view: nil
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    view
    |> element("button[phx-click='delete_soll_plan']")
    |> render_click()

    refute Targets.plan_exists?(portfolio.id, classification.id, view: nil)
    assert render(view) =~ "Create plan"
  end

  # User story:
  # As a maintainer steering several views,
  # I want a named view's plan to be independent from the Gesamt plan,
  # so the same classification can carry a different 100% plan per view.
  #
  # Acceptance criteria:
  # - Switching the view (the switcher's `?view=`, #1091) loads that
  #   (view, classification) plan only.
  # - A named view's plan does not see the Gesamt plan's weights.
  test "Gesamt and a named view carry independent plans", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()
    {:ok, named} = Buckets.create_view(Portfolixir.Actor.owner_ui(), %{name: "Stocks"})

    # Gesamt has Equity at 80%.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.8"}],
        view: nil
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")

    # Switching to the named view shows its own (empty) plan, not Gesamt's 80%.
    {:ok, switched_view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?view=#{named.id}")

    switched = render(switched_view)

    refute switched =~ ~s(name="weights[#{equity.id}]" value="80")
    assert switched =~ "Create plan"
  end

  # User story:
  # As a maintainer building a view's plan from scratch,
  # I want to copy another view's plan for the same classification,
  # so I can start from an existing plan instead of re-entering it.
  #
  # Acceptance criteria:
  # - "Aus anderer Ansicht übernehmen…" prefills the editor from a source plan;
  #   saving writes the target view's plan from those values.
  test "copies a plan from another view to prefill the editor", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity, bonds: bonds} =
      soll_world()

    {:ok, named} = Buckets.create_view(Portfolixir.Actor.owner_ui(), %{name: "Stocks"})

    # Gesamt holds the source plan.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [
          %{category_id: equity.id, target_weight: "0.7"},
          %{category_id: bonds.id, target_weight: "0.3"}
        ],
        view: nil
      )

    :ok = Targets.set_cash_target(Actor.owner_ui(), portfolio.id, "0.0", view: nil)

    # Open the empty named view, then copy from Gesamt.
    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?view=#{named.id}")

    copied =
      view
      |> element("form[phx-change='copy_soll_plan']")
      |> render_change(%{"copy_from" => "total"})

    # The form is now prefilled with Gesamt's weights for the named view.
    assert copied =~ ~s(name="weights[#{equity.id}]" value="70")
    assert copied =~ ~s(name="weights[#{bonds.id}]" value="30")

    # Saving writes the named view's plan from those values.
    view
    |> form("#soll-plan-form", %{
      "weights" => %{"#{equity.id}" => "70", "#{bonds.id}" => "30"}
    })
    |> render_submit()

    named_targets =
      portfolio.id
      |> Targets.list_targets(classification_id: classification.id, view: named.id)
      |> Map.new(&{&1.category_id, &1.target_weight})

    assert Decimal.equal?(named_targets[equity.id], Decimal.new("0.7"))
    assert Decimal.equal?(named_targets[bonds.id], Decimal.new("0.3"))
    # Gesamt is untouched.
    assert Decimal.equal?(
             Targets.get_cash_target(portfolio.id, view: nil),
             Decimal.new("0.0")
           )
  end

  # User story:
  # As a maintainer typing target weights,
  # I want a live Σ badge that sums the category weights and the view's stored
  # cash target (saved in its own row, S37 L1),
  # so I immediately see whether the plan adds up to 100%.
  #
  # Acceptance criteria:
  # - The Σ badge shows the running total and an OK marker at exactly 100%.
  # - Off 100% it shows a not-OK marker and the mismatch styling.
  test "live Σ badge tracks the running total as you type", %{conn: conn} do
    %{classification: classification, equity: equity, bonds: bonds} = soll_world()

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    view |> element("button[phx-click='create_soll_plan']") |> render_click()

    # 60 + 30 + 10 = 100 → OK.
    view |> form("#soll-view-cash-form", %{"cash_target" => "10"}) |> render_submit()

    balanced =
      view
      |> element("#soll-plan-form")
      |> render_change(%{
        "weights" => %{"#{equity.id}" => "60", "#{bonds.id}" => "30"}
      })

    assert balanced =~ "100"
    assert balanced =~ ~s(data-role="soll-sum")
    refute balanced =~ "is-target-mismatch"

    # 60 + 30 + 20 = 110 → mismatch. The typed weights stay across the
    # cash row's save.
    off = view |> form("#soll-view-cash-form", %{"cash_target" => "20"}) |> render_submit()

    assert off =~ "110"
    assert off =~ "is-target-mismatch"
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
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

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

  # User story:
  # As a German-speaking maintainer,
  # I want the SOLL editor labels in German,
  # so the plan editor reads in my language.
  #
  # Acceptance criteria:
  # - With locale=de the editor's head reads "Soll-Plan" and "für Ansicht
  #   Alles", and the empty state offers "Plan anlegen" (#1091, pick J10 A:
  #   the editor speaks the view switcher's words).
  test "renders the SOLL editor labels in German", %{conn: conn} do
    %{classification: classification} = soll_world()

    {:ok, _view, html} = live_drained(conn, "/classifications/#{classification.id}?locale=de")

    assert html =~ "Soll-Plan"
    assert html =~ "für Ansicht <bdi>Alles</bdi>"
    assert html =~ "Plan anlegen"
    refute html =~ "Soll-Plan für Sicht"
  end

  # User story (rewritten in Sprint 37 A1; ADR-0040, amendment of 2026-12-05,
  # point 2):
  # As a maintainer steering a nested classification,
  # I want the running Σ to be the plan's sum as the allocation read answers
  # it (the root categories' effective targets plus the cash target, from the
  # one function both call),
  # so a hierarchical plan whose parents already sum to 100% is not double-counted
  # by also adding the children's weights, and the editor and Wealth never
  # name two sums for one plan.
  #
  # The story read "exactly like the portfolio page's allocation engine"
  # while the two summed by different rules (the architecture review of
  # 2026-11-24, R-003): each of the three Σ tests below now compares the
  # editor's figure with `Allocation.for_portfolio/3`'s own.
  #
  # Acceptance criteria:
  # - With a parent at 100% and a child under it at 100%, the Σ badge shows the
  #   top-level total (100%), not the doubled ~200%: a parent with a weight of
  #   its own counts with it, and its children's sum stays a hint beside it.
  # - The Σ row carries the OK styling (no mismatch) because the top-level total
  #   plus cash is exactly 100%.
  # - The Σ is the allocation read's `top_level_target_sum`.
  test "Σ counts a parent's own weight, not its children, for a hierarchical plan", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

    {:ok, child} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Large caps",
        parent_id: equity.id
      })

    # The single top-level category is steered to 100%; its child carries its own
    # 100% (a fully-allocated sub-plan). The Σ must read 100%, not 200%.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [
          %{category_id: equity.id, target_weight: "1.0"},
          %{category_id: child.id, target_weight: "1.0"}
        ],
        view: nil
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    sum = view |> element("[data-role='soll-sum']") |> render()

    # Only the top-level Equity (100%) feeds the Σ; the child's 100% is excluded.
    assert sum =~ "100%"
    refute sum =~ "200%"
    # 100% top-level + no cash target == 100% → OK, no mismatch styling.
    refute view |> element("tr.soll-row--sum") |> render() =~ "is-target-mismatch"
    assert_sum_is_the_allocation_reads(view, portfolio, classification)
  end

  # The editor's Σ, as printed, is the allocation read's top_level_target_sum
  # in percent (Sprint 37 A1): both come from `PlanSum.compute/5`.
  defp assert_sum_is_the_allocation_reads(view, portfolio, classification) do
    {:ok, allocation} = Portfolios.Allocation.for_portfolio(portfolio.id, classification.id)

    printed =
      view
      |> element("[data-role='soll-sum']")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.text()

    [_, figure] = Regex.run(~r/([\d.]+)\s*%/, printed)

    assert Decimal.equal?(
             Decimal.new(figure),
             Decimal.mult(allocation.top_level_target_sum, 100)
           ),
           "the editor shows #{figure} %, the allocation read #{allocation.top_level_target_sum}"
  end

  # User story:
  # As a maintainer steering a nested classification,
  # I want the running Σ to roll a blank parent's weight up from its children's
  # weights,
  # so a plan defined only on sub-categories still counts toward 100% instead of
  # being silently ignored.
  #
  # Acceptance criteria:
  # - With a top-level parent left blank but two children carrying 60% and 40%,
  #   the Σ badge rolls up to the children's total (100%).
  # - The Σ row carries the OK styling (no mismatch) because the rolled-up
  #   top-level total plus cash is exactly 100%.
  test "Σ rolls up a blank parent's weight from its children", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

    {:ok, large} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Large caps",
        parent_id: equity.id
      })

    {:ok, small} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Small caps",
        parent_id: equity.id
      })

    # The Equity parent is left blank; only its children carry weights (60 + 40).
    # The Σ must roll these up to 100%, not ignore the un-weighted parent.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [
          %{category_id: large.id, target_weight: "0.6"},
          %{category_id: small.id, target_weight: "0.4"}
        ],
        view: nil
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    sum = view |> element("[data-role='soll-sum']") |> render()

    # 60% + 40% roll up to the blank Equity parent → Σ reads 100%.
    assert sum =~ "100%"
    # 100% rolled-up top-level + no cash target == 100% → OK, no mismatch styling.
    refute view |> element("tr.soll-row--sum") |> render() =~ "is-target-mismatch"
    assert_sum_is_the_allocation_reads(view, portfolio, classification)
  end

  # User story (closing-act finding UAT-8):
  # As a maintainer reading the plan editor in German,
  # I want its running sums in the page's number format,
  # so that the editor and the Allocation basis line print one plan's sum
  # the same way.
  #
  # Acceptance criteria:
  # - On a German page the Σ row and a parent's children-Σ hint print a
  #   decimal comma ("95,5%", "31,5%"), never a decimal point.
  test "the plan editor's sums follow the page's number format", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity, bonds: bonds} =
      soll_world()

    {:ok, large} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Large caps",
        parent_id: equity.id
      })

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [
          %{category_id: equity.id, target_weight: "0.555"},
          %{category_id: large.id, target_weight: "0.315"},
          %{category_id: bonds.id, target_weight: "0.4"}
        ],
        view: nil
      )

    conn =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    sum = view |> element("[data-role='soll-sum']") |> render()
    assert sum =~ "95,5%"
    refute sum =~ "95.5"

    hint = view |> element("[data-role='soll-child-hint']") |> render()
    assert hint =~ "31,5%"
    refute hint =~ "31.5"
  end

  # User story:
  # As a maintainer steering a nested classification,
  # I want the running Σ to mix an explicit top-level weight with a blank parent
  # whose weight rolls up from its child,
  # so a partly-flat, partly-nested plan still totals correctly.
  #
  # Acceptance criteria:
  # - With one top-level parent set explicitly to 50% and another top-level
  #   parent left blank but carrying a single 50% child, the Σ badge reads 100%.
  # - The Σ row carries the OK styling (no mismatch).
  test "Σ mixes an explicit top-level weight with a rolled-up blank parent",
       %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity, bonds: bonds} =
      soll_world()

    {:ok, govies} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Government",
        parent_id: bonds.id
      })

    # Equity is explicit at 50%; Bonds is blank but its only child carries 50%.
    # Σ = 50 (explicit) + 50 (rolled up) = 100%.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [
          %{category_id: equity.id, target_weight: "0.5"},
          %{category_id: govies.id, target_weight: "0.5"}
        ],
        view: nil
      )

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")

    sum = view |> element("[data-role='soll-sum']") |> render()

    assert sum =~ "100%"
    refute view |> element("tr.soll-row--sum") |> render() =~ "is-target-mismatch"
    assert_sum_is_the_allocation_reads(view, portfolio, classification)
  end

  # User story (#468, deep-link target):
  # As a maintainer who clicked the "Create a plan for this view" hint on the
  # Portfolio page (a view that had no plan),
  # I want the classifications editor to open with that view AND classification
  # already selected,
  # so that I edit the right (view, classification) plan instead of starting on
  # Gesamt and re-picking the view.
  #
  # Acceptance criteria:
  # - /classifications/<id>?view=<view_id> opens the screen on the named view:
  #   its switcher chip is active (#1091, pick J10 A moved the link from
  #   `?soll_view=` to the switcher's `?view=`).
  # - The editor loads that (view, classification) plan, not the Gesamt plan.
  test "the SOLL deep-link opens the screen on the view from the view param", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()
    {:ok, named} = Buckets.create_view(Portfolixir.Actor.owner_ui(), %{name: "Strategie"})

    # Gesamt has Equity at 80%; the named view has its own (different) plan.
    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.8"}],
        view: nil
      )

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.4"}],
        view: named.id
      )

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?view=#{named.id}")

    # The named view's chip is the active one, and the editor says so.
    assert has_element?(view, "#view-switch-#{named.id}.is-active")
    assert has_element?(view, ~s([data-role="soll-editor-scope"]), "for view Strategie")

    # The editor loads the named view's plan (40%), not Gesamt's (80%).
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='40']")
    refute has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")
  end

  # User story (#468, deep-link target — Gesamt):
  # As a maintainer who clicked the hint from the Total (Gesamt) view,
  # I want the deep-link with view=total to land on the Gesamt plan,
  # so the bridge works for the portfolio-wide plan too.
  #
  # Acceptance criteria:
  # - /classifications/<id>?view=total opens on "Everything" and loads its
  #   plan (#1091, pick J10 A).
  test "the SOLL deep-link with view=total opens on Everything", %{conn: conn} do
    %{portfolio: portfolio, classification: classification, equity: equity} = soll_world()

    {:ok, _} =
      Targets.set_targets(
        Actor.owner_ui(),
        portfolio.id,
        classification.id,
        [%{category_id: equity.id, target_weight: "0.8"}],
        view: nil
      )

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?view=total")

    assert has_element?(view, "#view-switch-total.is-active")
    assert has_element?(view, "input[name='weights[#{equity.id}]'][value='80']")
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

  # User story (#712, ADR-0041 §§1-4):
  # As a local portfolio maintainer looking at my strategy tree,
  # I want each category to say what it cost me and what it has made, and to
  # open into the positions that produced it,
  # so that "how is my Core doing?" is answered where the positions already sit
  # side by side.
  #
  # This is the HUMAN half of the two-way coverage rule for the API and MCP
  # surface shipped with it; the tree is the surface ADR-0041 §5 names.
  #
  # Acceptance criteria:
  # - The category row states invested, current value and the result.
  # - The percentage is money-weighted (Σ result ÷ Σ invested), so it agrees
  #   with the engine rather than being recomputed in the view.
  # - The basis is stated on the surface, once: this is about the CURRENT
  #   COMPOSITION, not a period return.
  # - A category whose members are not all derivable says so, rather than
  #   presenting a partial sum as complete.
  test "a category states what it cost, what it is worth and what it made", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Ergebnis"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    world = Portfolixir.WorldFixtures.base_world()
    alpha = Portfolixir.WorldFixtures.create_security!(name: "Alpha AG", ticker: "ALP")

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        alpha.id,
        classification.id,
        category.id
      )

    Portfolixir.WorldFixtures.deposit!(world, "10000", ~D[2026-01-01])
    Portfolixir.WorldFixtures.buy!(world, alpha, quantity: "10", price: "100")
    Portfolixir.WorldFixtures.put_quote!(alpha, Date.utc_today(), "150")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    html = render(view)

    # Invested 1,000 -> worth 1,500: a result of +500, i.e. +50%.
    assert html =~ ~r/data-role="category-invested"[^>]*>\s*1,000\.00/
    assert html =~ ~r/data-role="category-result"[^>]*>/
    assert html =~ "500.00"
    assert html =~ "50.0"

    # The basis is stated on the surface, not left for the reader to assume.
    assert html =~ "current composition"

    # #1048: nothing is left out, so there is no note -- and no all-clear
    # either (UX-DR2).
    refute html =~ ~s(data-role="category-result-excluded")

    # The status region is there whenever the result is, so a note that
    # arrives in it later is announced; here it is empty.
    assert [region] =
             html
             |> Floki.parse_document!()
             |> Floki.find(~s([role="status"][data-role="category-result-excluded-region"]))

    assert Floki.children(region) |> Enum.filter(&is_tuple/1) == []
  end

  # User story (#1119, Sprint 20 γ closing act):
  # As an operator using a screen reader on the classification screen,
  # I want the note on the members the result leaves out announced when it
  # arrives with the result,
  # so that I hear it, which a region that enters the page together with its
  # note does not promise.
  #
  # Acceptance criteria:
  # - Before the result has loaded, the page already holds the empty
  #   role="status" region the note arrives in.
  # - Once the result leaves a member out, the note is inside that region.
  test "the excluded-members region is there before the result arrives", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Vorab"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    world = Portfolixir.WorldFixtures.base_world()
    usd = security!(%{name: "Dollar Corp", currency_code: "USD"})

    {:ok, _} =
      Classifications.assign_security(
        Portfolixir.Actor.owner_ui(),
        usd.id,
        classification.id,
        category.id
      )

    Portfolixir.WorldFixtures.deposit!(world, "10000", ~D[2026-01-01])
    Portfolixir.WorldFixtures.buy!(world, usd, quantity: "1", price: "100", currency_code: "USD")

    {:ok, view, html} = live(conn, "/classifications/#{classification.id}")
    region = ~s([role="status"][data-role="category-result-excluded-region"])

    # The mount's render, before the result's task has answered.
    refute html =~ ~s(data-role="category-result-basis")
    assert [before] = html |> Floki.parse_document!() |> Floki.find(region)
    assert Floki.children(before) == []

    render_async(view)

    assert [landed] = view |> render() |> Floki.parse_document!() |> Floki.find(region)
    assert Floki.find(landed, ~s([data-role="category-result-excluded"])) != []
  end

  # ADR-0041 §4 on the human surface, plus the loss case: a category whose
  # members are not all derivable must SAY so rather than present a partial sum
  # as complete, and a negative result must read as negative without relying on
  # colour alone (UX-DR7 -- the sign is in the text).
  test "a partial, losing category names its coverage and its loss", %{conn: conn} do
    {:ok, classification} =
      Classifications.create_classification(Portfolixir.Actor.owner_ui(), %{name: "Teilweise"})

    {:ok, category} =
      Classifications.create_category(Portfolixir.Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Core"
      })

    world = Portfolixir.WorldFixtures.base_world()
    losing = Portfolixir.WorldFixtures.create_security!(name: "Losing AG", ticker: "LOS")
    dark = Portfolixir.WorldFixtures.create_security!(name: "Dark AG", ticker: "DRK")

    for security <- [losing, dark] do
      {:ok, _} =
        Classifications.assign_security(
          Portfolixir.Actor.owner_ui(),
          security.id,
          classification.id,
          category.id
        )
    end

    Portfolixir.WorldFixtures.deposit!(world, "10000", ~D[2026-01-01])
    Portfolixir.WorldFixtures.buy!(world, losing, quantity: "10", price: "100")
    Portfolixir.WorldFixtures.deliver_untraded!(world, dark, "10")

    # Only the losing position has a quote: 1,000 invested, now worth 800.
    Portfolixir.WorldFixtures.put_quote!(losing, Date.utc_today(), "80")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{classification.id}")
    html = render(view)

    # The loss carries its sign in the text, not only in the colour.
    assert html =~ "-200.00"
    assert html =~ "is-negative"

    # The unpriceable member is not folded in at zero: invested is the covered
    # 1,000, and the row says it covers 1 of its 2 members.
    assert html =~ ~r/data-role="category-invested"[^>]*>\s*1,000\.00/
    assert html =~ ~r/data-role="category-result-partial"[^>]*>\s*1\s*\/\s*2/

    # #1048: the member left out is named where the totals are read, with
    # its reason in words -- not only as a bare "1/2" with a title. With
    # neither a quote nor a trade price no rule values it (#1368), so
    # "Value" has no figure for it either, and the note says nothing of it.
    assert note_text(html) ==
             "1 position is not included in “Cost” and “Result”: Dark AG (Core), no usable price."
  end

  # The note's sentence as a reader gets it: the body's text, whitespace
  # collapsed.
  defp note_text(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find(~s([data-role="category-result-excluded"] .data-note__body))
    |> Floki.text()
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  defp note_lines(html) do
    html
    |> Floki.parse_document!()
    |> Floki.find(~s([data-role="category-result-excluded-list"] li))
    |> Enum.map(fn line ->
      line
      |> Floki.children()
      |> Enum.filter(&is_tuple/1)
      |> Enum.map(&(&1 |> Floki.text() |> String.replace(~r/\s+/u, " ") |> String.trim()))
    end)
  end

  # A EUR portfolio holding Kestrel Systems AG (10 at 580,00 EUR, now 750)
  # and a USD portfolio holding Harborline Freight Inc (10 at 150,00 USD,
  # now 180), both under "Wachstum" > "Plattformen" (board 10's names; all
  # invented), with a stored EUR/USD rate so "Value" can count the USD one
  # -- unless `rate: false`.
  defp currency_tree!(opts \\ []) do
    euro = base_world()

    dollar =
      base_world(
        name: "Dollar",
        currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Dollar Depot"
      )

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Strategie"})

    {:ok, growth} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Wachstum"
      })

    {:ok, platforms} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Plattformen",
        parent_id: growth.id
      })

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Kern global",
        parent_id: growth.id
      })

    kestrel = create_security!(name: "Kestrel Systems AG", ticker: "KST")

    harborline =
      create_security!(name: "Harborline Freight Inc", ticker: "HBF", currency: "USD")

    for security <- [kestrel, harborline] do
      {:ok, _} =
        Classifications.assign_security(
          Actor.owner_ui(),
          security.id,
          classification.id,
          platforms.id
        )
    end

    deposit!(euro, "20000", ~D[2026-01-01])
    deposit!(dollar, "20000", ~D[2026-01-01], currency: "USD")
    buy!(euro, kestrel, quantity: "10", price: "580")
    buy!(dollar, harborline, quantity: "10", price: "150", currency: "USD")
    put_quote!(kestrel, Date.utc_today(), "750")
    put_quote!(harborline, Date.utc_today(), "180")

    if Keyword.get(opts, :rate, true) do
      {:ok, _} =
        Portfolixir.Fx.upsert_many([
          %{
            base_currency: "EUR",
            quote_currency: "USD",
            date: Date.add(Date.utc_today(), -10),
            rate: Decimal.new("1.1"),
            source: "manual"
          }
        ])
    end

    %{
      euro: euro,
      dollar: dollar,
      harborline: harborline,
      classification: classification,
      growth: growth,
      platforms: platforms,
      core: core
    }
  end

  defp file!(security, classification, category) do
    {:ok, _} =
      Classifications.assign_security(
        Actor.owner_ui(),
        security.id,
        classification.id,
        category.id
      )
  end

  # User story (#1048; pick J10.2 A of board 10, ADR-0041 §1 and §4):
  # As a local portfolio maintainer with a portfolio outside EUR,
  # I want the classification screen to add only EUR into "Cost" and
  # "Result", to say that its figures are in EUR, and to name a member it
  # leaves out with the cost it was paid,
  # so that "Cost" and "Result" add one currency under a cell that promises
  # EUR, and the member left out has an address instead of being silently
  # mixed in.
  #
  # Acceptance criteria:
  # - "Cost" and "Result" sum the EUR members only.
  # - One attention note between the basis line and the tree head, inside a
  #   status region, names the member with its category and its native cost,
  #   in the board's words, never converted, and carries no button.
  # - A member is said to be in "Value" exactly when the valuation that
  #   column reads gives it a value, whatever its reason.
  # - Past one member the note states the count, says how many are in
  #   "Value", and lists the members in a disclosure: name, category, cost
  #   or reason.
  # - With nothing excluded there is no note (asserted on the all-EUR test
  #   above), and a member with no usable price is named with its reason
  #   (the partial test above).
  test "a member whose cost was not paid in EUR is left out of Cost and Result and named (#1048)",
       %{conn: conn} do
    world = currency_tree!()

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    html = render(view)
    doc = Floki.parse_document!(html)

    # "Plattformen" adds the EUR member only: 5.800,00, not 7.300,00 -- and
    # its value still counts the USD member (7.500,00 + 1.800 / 1,1).
    platforms =
      doc
      |> Floki.find("summary.cat-summary")
      |> Enum.find(&(Floki.text(Floki.find(&1, ".cat-name__text")) == "Plattformen"))

    assert Floki.text(Floki.find(platforms, ~s([data-role="category-invested"]))) =~ "5.800,00"
    assert Floki.text(Floki.find(platforms, ~s([data-role="category-result"]))) =~ "+1.700,00"
    assert Floki.text(Floki.find(platforms, ~s([data-role="category-value"]))) =~ "9.136,36"
    refute html =~ "7.300,00"

    # The board's sentence, word for word, with the native figure.
    assert note_text(html) ==
             "1 Position ist in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr " <>
               "Einstand nicht in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), " <>
               "Einstand 1.500,00 USD. Im „Wert“ ist sie enthalten."

    # An attention data note in a status region, between the basis line and
    # the tree head; no control (UX-DR25 clause 3), and one member needs no
    # disclosure.
    assert [note] = Floki.find(doc, ~s([role="status"] > [data-role="category-result-excluded"]))
    # Sprint 23, Lane I (board ux-design-2026-11-03-sprint23-i1 ③): it
    # names a row left out, so it clamps; "no control" means none in its
    # body (the clamp's own "more" sits outside it).
    assert Floki.attribute(note, "class") == ["data-note data-note--attention data-note--clamped"]
    assert Floki.find(note, "bdi") |> Floki.text() == "Harborline Freight Inc"
    assert Floki.find(note, ".data-note__body button, .data-note__body a, details") == []

    assert html =~
             ~r/data-role="category-result-basis".*data-role="category-result-excluded".*data-role="tree-head"/s
  end

  test "past one member the note counts them and lists them in a disclosure (#1048)",
       %{conn: conn} do
    # No EUR/USD rate: "Wert" cannot value the two USD members.
    world = currency_tree!(rate: false)

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    # A EUR member delivered in, never traded or quoted: no rule values it,
    # in "Wert" either (#1368).
    brackwater = create_security!(name: "Brackwater Dormant AG", ticker: "BRW")
    file!(brackwater, world.classification, world.platforms)
    deliver_untraded!(world.euro, brackwater, "2")

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    html = render(view)

    # The count, and no word of "Wert": it values none of the three, the
    # two USD members for want of a rate and Brackwater for want of any
    # price (UX-DR26: never said of a member whose row prints "—").
    assert note_text(html) =~
             ~r/^3 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten\. Die 3 Positionen /

    # The members, by name, as aligned lines: name · category · cost or
    # reason. The lead names no reason, since the reasons differ, so a cost
    # line carries its own (closing act, UAT).
    assert note_lines(html) == [
             ["Ashgrove Mining Ltd", "Kern global", "Einstand 250,00 USD, nicht in EUR bezahlt"],
             ["Brackwater Dormant AG", "Plattformen", "kein brauchbarer Kurs"],
             [
               "Harborline Freight Inc",
               "Plattformen",
               "Einstand 1.500,00 USD, nicht in EUR bezahlt"
             ]
           ]

    doc = Floki.parse_document!(html)

    assert [_] =
             Floki.find(
               doc,
               ~s([data-role="category-result-excluded"] details.perf-table-disclosure)
             )

    assert Floki.find(doc, ~s([data-role="category-result-excluded"] .data-note__body button)) ==
             []
  end

  test "the note's English source says the same, and every member paid elsewhere is in Value (#1048)",
       %{conn: conn} do
    world = currency_tree!()

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.classification.id}")
    html = render(view)

    assert note_text(html) =~
             ~r/^2 positions are not included in “Cost” and “Result” because their cost was not paid in EUR\. They are included in “Value”\. The 2 positions /

    assert note_lines(html) == [
             ["Ashgrove Mining Ltd", "Kern global", "cost 250.00 USD"],
             ["Harborline Freight Inc", "Plattformen", "cost 1,500.00 USD"]
           ]
  end

  # Acceptance criteria (Sprint 23's sprint PR closing act, coverage of
  # R3's sentence, #1368):
  # - Two members out, one of them valued (Harborline, paid in USD) and one
  #   no rule can value (Brackwater, delivered in, never traded): the lead
  #   reads "1 of them is included in “Value”." in the singular, and
  #   „1 davon ist im „Wert“ enthalten.“ in German.
  test "one valued member among those left out reads in the singular (#1368, closing act)",
       %{conn: conn} do
    world = currency_tree!()

    brackwater = create_security!(name: "Brackwater Dormant AG", ticker: "BRW")
    file!(brackwater, world.classification, world.platforms)
    deliver_untraded!(world.euro, brackwater, "2")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.classification.id}")

    assert note_text(render(view)) =~
             ~r/^2 positions are not included in “Cost” and “Result”\. 1 of them is included in “Value”\. /

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_text(render(view)) =~ "1 davon ist im „Wert“ enthalten."
  end

  # User story (closing act of Sprint 19 PR α, UAT):
  # As a local portfolio maintainer reading the disclosure under a lead that
  # names no reason, because the members are out for different ones,
  # I want a member out for its cost's currency to say so on its line,
  # so that "cost 1,500.00 USD" beside another member's reason in words does
  # not read as a line with no reason.
  #
  # Acceptance criteria:
  # - Under the generic lead, such a line reads "cost 1,500.00 USD, not paid
  #   in EUR"; a member whose costs include EUR reads "cost 1,000.00 EUR +
  #   1,500.00 USD, not paid in EUR alone"; a reason in words is unchanged.
  # - Under the lead that names the currency for every member, the lines
  #   keep the cost alone (the English test above); the one-member sentence
  #   is unchanged (the tests above).
  test "under a lead with mixed reasons a cost line says why it is out (#1048, closing act)",
       %{conn: conn} do
    world = currency_tree!()

    # Harborline also held in the EUR portfolio: out whole, with both costs.
    cross_trade!(world.euro, world.harborline,
      quantity: "10",
      price: "110",
      settled: "1000",
      gross: "1000",
      date: ~D[2026-01-02]
    )

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    brackwater = create_security!(name: "Brackwater Dormant AG", ticker: "BRW")
    file!(brackwater, world.classification, world.platforms)
    deliver_untraded!(world.euro, brackwater, "2")

    {:ok, view, _html} = live_drained(conn, "/classifications/#{world.classification.id}")
    html = render(view)

    assert note_text(html) =~
             ~r/^3 positions are not included in “Cost” and “Result”\. 2 of them are included in “Value”\. The 3 positions /

    assert note_lines(html) == [
             ["Ashgrove Mining Ltd", "Kern global", "cost 250.00 USD, not paid in EUR"],
             ["Brackwater Dormant AG", "Plattformen", "no usable price"],
             [
               "Harborline Freight Inc",
               "Plattformen",
               "cost 1,000.00 EUR + 1,500.00 USD, not paid in EUR alone"
             ]
           ]

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_lines(render(view)) |> List.last() == [
             "Harborline Freight Inc",
             "Plattformen",
             "Einstand 1.000,00 EUR + 1.500,00 USD, nicht nur in EUR bezahlt"
           ]
  end

  # User story (closing act of Sprint 19 PR α, screenshots at 390 px):
  # As a local portfolio maintainer reading the disclosure on a phone,
  # I want a cost line's reason to wrap inside the note,
  # so that "Einstand 1.500,00 USD, nicht in EUR bezahlt" is read whole
  # instead of being cut off at the note's edge.
  #
  # Acceptance criteria:
  # - Under the lead with mixed reasons, a cost line's cell is no `num`
  #   cell: each amount sits in its own `num` span, which keeps it
  #   unbroken, and the rest of the line -- the reason clause included --
  #   sits outside every `num` span, so it can wrap. The line's text is
  #   unchanged (the test above).
  # - Under the lead that names the currency for every member, the line is
  #   the cost alone in one `num` cell, as before.
  test "a cost line's reason can wrap; only its amounts stay unbroken (#1048, closing act)",
       %{conn: conn} do
    world = currency_tree!()

    cross_trade!(world.euro, world.harborline,
      quantity: "10",
      price: "110",
      settled: "1000",
      gross: "1000",
      date: ~D[2026-01-02]
    )

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    brackwater = create_security!(name: "Brackwater Dormant AG", ticker: "BRW")
    file!(brackwater, world.classification, world.platforms)
    deliver_untraded!(world.euro, brackwater, "2")

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_cost_cells(render(view)) == [
             %{
               num_cell?: false,
               amounts: ["250,00 USD"],
               outside: "Einstand , nicht in EUR bezahlt"
             },
             %{num_cell?: false, amounts: [], outside: "kein brauchbarer Kurs"},
             %{
               num_cell?: false,
               amounts: ["1.000,00 EUR", "1.500,00 USD"],
               outside: "Einstand + , nicht nur in EUR bezahlt"
             }
           ]
  end

  test "under the currency's lead a cost line stays one unbroken cost (#1048, closing act)",
       %{conn: conn} do
    world = currency_tree!()

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_cost_cells(render(view)) == [
             %{num_cell?: true, amounts: [], outside: "Einstand 250,00 USD"},
             %{num_cell?: true, amounts: [], outside: "Einstand 1.500,00 USD"}
           ]
  end

  # A cost in two currencies is long even without a reason: under the
  # currency's lead too, only each amount stays unbroken, so the line wraps
  # inside the note at 390 px (closing act).
  test "under the currency's lead a two-currency cost wraps between its amounts (#1048, closing act)",
       %{conn: conn} do
    world = currency_tree!()

    cross_trade!(world.euro, world.harborline,
      quantity: "10",
      price: "110",
      settled: "1000",
      gross: "1000",
      date: ~D[2026-01-02]
    )

    ashgrove = create_security!(name: "Ashgrove Mining Ltd", ticker: "ASH", currency: "USD")
    file!(ashgrove, world.classification, world.core)
    buy!(world.dollar, ashgrove, quantity: "4", price: "62.5", currency: "USD")
    put_quote!(ashgrove, Date.utc_today(), "70")

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_cost_cells(render(view)) == [
             %{num_cell?: true, amounts: [], outside: "Einstand 250,00 USD"},
             %{
               num_cell?: false,
               amounts: ["1.000,00 EUR", "1.500,00 USD"],
               outside: "Einstand +"
             }
           ]
  end

  # Each disclosure line's third cell: whether the cell itself is a `num`
  # cell (unbroken as a whole), the texts of the `num` spans inside it (each
  # unbroken on its own), and the text outside them, whitespace collapsed.
  defp note_cost_cells(html) do
    collapse = &(&1 |> String.replace(~r/\s+/u, " ") |> String.trim())

    html
    |> Floki.parse_document!()
    |> Floki.find(~s([data-role="category-result-excluded-list"] li))
    |> Enum.map(fn line ->
      [_name, _category, {_tag, attrs, children}] =
        line |> Floki.children() |> Enum.filter(&is_tuple/1)

      classes = attrs |> Map.new() |> Map.get("class", "") |> String.split()

      %{
        num_cell?: "num" in classes,
        amounts:
          children
          |> Enum.filter(&is_tuple/1)
          |> Floki.find(".num")
          |> Enum.map(&collapse.(Floki.text(&1))),
        outside: children |> Enum.filter(&is_binary/1) |> Enum.join(" ") |> collapse.()
      }
    end)
  end

  # ADR-0041 §4 names every exclusion, not only the currency's: a member whose
  # cost cannot be derived from its bookings, one with no stored exchange
  # rate, and one settled from a cash account outside the portfolio's
  # currency are each named with their reason in words -- and none of them
  # is said to be in "Value". No rate is stored in this world.
  test "every other reason the roll-up names is said in words (#1048)", %{conn: conn} do
    euro = base_world()

    usd_cash =
      base_world(
        name: "Mixed",
        cash_currency: "USD",
        cash_name: "Dollar Cash",
        depot_name: "Mixed Depot"
      )

    dollar =
      base_world(name: "Dollar", currency: "USD", cash_name: "Yen Cash", depot_name: "Yen Depot")

    {:ok, classification} =
      Classifications.create_classification(Actor.owner_ui(), %{name: "Gründe"})

    {:ok, core} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: classification.id,
        name: "Kern"
      })

    # Bought in USD, settled at 900,00 EUR; no EUR/USD rate stored.
    norate = create_security!(name: "Norate Shipping Inc", ticker: "NRS", currency: "USD")
    deposit!(euro, "10000", ~D[2026-01-01])

    cross_trade!(euro, norate,
      quantity: "10",
      price: "100",
      settled: "900",
      gross: "900",
      date: ~D[2026-01-02]
    )

    # A EUR portfolio's position paid from a USD cash account.
    leg = create_security!(name: "Legwise Corp", ticker: "LGW", currency: "USD")
    deposit!(usd_cash, "10000", ~D[2026-01-01], currency: "USD")
    buy!(usd_cash, leg, quantity: "5", price: "20", currency: "USD")

    # A yen security bought in dollars with no yen amount recorded.
    kyoto = create_security!(name: "Kyoto Works", ticker: "KYW", currency: "JPY")
    deposit!(dollar, "1000", ~D[2026-01-01], currency: "USD")
    buy!(dollar, kyoto, quantity: "4", price: "25", currency: "USD")

    for {security, close} <- [{norate, "110"}, {leg, "22"}, {kyoto, "3000"}] do
      file!(security, classification, core)
      put_quote!(security, Date.utc_today(), close)
    end

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{classification.id}?locale=de")

    html = render(view)

    assert note_text(html) =~
             ~r/^3 Positionen sind in „Einstand“ und „Ergebnis“ nicht enthalten\. Die 3 Positionen /

    refute note_text(html) =~ "„Wert“"

    assert note_lines(html) == [
             ["Kyoto Works", "Kern", "kein Einstand aus den Buchungen ableitbar"],
             [
               "Legwise Corp",
               "Kern",
               "kein Einstand in der Basiswährung ihres Portfolios ableitbar"
             ],
             ["Norate Shipping Inc", "Kern", "kein Wechselkurs gespeichert"]
           ]
  end

  # The note takes its category names from the tree on screen. When a
  # member's category id is not among them, the member is still named, only
  # without a category, and the page does not fail. Deleting the category
  # reaches that path for a moment: the answer to the confirm carries the new
  # tree beside the result read before it, and the result read again (#1110)
  # lands after. So the first assertion reads that answer, not the page a
  # moment later, and the last one the page once the new result is in.
  test "a member whose category the tree does not name is named without one (#1048)",
       %{conn: conn} do
    world = currency_tree!()

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    # Sprint 26 V4: the delete confirms in its dialog.
    render_hook(view, "ask_delete_category", %{"id" => to_string(world.platforms.id)})

    answer =
      render_hook(view, "confirm_delete_preview", %{
        "kind" => "category",
        "id" => to_string(world.platforms.id)
      })

    assert note_text(answer) =~
             ~r/bezahlt wurde: Harborline Freight Inc, Einstand 1\.500,00 USD\./

    assert note_text(render_async(view)) == ""
  end

  test "a USD member that Value cannot price is not said to be in it (#1048)", %{conn: conn} do
    world = currency_tree!(rate: false)

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    html = render(view)

    # No EUR/USD rate: "Plattformen" values only its EUR member and names
    # the one it leaves out (#1362's S2 line, board
    # ux-design-2026-11-03-sprint23-i1 ⑨), so the note does not say the
    # member is in it.
    assert html
           |> Floki.parse_document!()
           |> Floki.find("summary.cat-summary")
           |> Enum.find(&(Floki.text(Floki.find(&1, ".cat-name__text")) == "Plattformen"))
           |> Floki.find(~s([data-role="category-value"]))
           |> Floki.text(sep: " ")
           |> String.replace(~r/\s+/u, " ")
           |> String.trim() == "7.500,00 ohne 1 Position"

    assert note_text(html) ==
             "1 Position ist in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr " <>
               "Einstand nicht in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), " <>
               "Einstand 1.500,00 USD."
  end

  test "a native cost prints in two decimals after a partial sell (#1048)", %{conn: conn} do
    world = currency_tree!()

    # 10 at 150,00 and 2 at 151,00 USD (1.802,00 for 12), then 4 sold: the
    # 8 left carry two thirds of the cost, 1.201,333... USD.
    buy!(world.dollar, world.harborline, quantity: "2", price: "151", currency: "USD")

    sell!(world.dollar, world.harborline,
      quantity: "4",
      price: "180",
      currency: "USD",
      date: ~D[2026-01-03]
    )

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_text(render(view)) =~
             "Harborline Freight Inc (Plattformen), Einstand 1.201,33 USD."
  end

  test "a security held in a EUR and a USD portfolio is out whole, with both costs (#1048)",
       %{conn: conn} do
    world = currency_tree!()

    # Harborline is also held in the EUR portfolio: 10 at 110,00 USD,
    # settled at 1.000,00 EUR.
    cross_trade!(world.euro, world.harborline,
      quantity: "10",
      price: "110",
      settled: "1000",
      gross: "1000",
      date: ~D[2026-01-02]
    )

    {:ok, view, _html} =
      live_drained(conn, "/classifications/#{world.classification.id}?locale=de")

    assert note_text(render(view)) ==
             "1 Position ist in „Einstand“ und „Ergebnis“ nicht enthalten, weil ihr " <>
               "Einstand nicht nur in EUR bezahlt wurde: Harborline Freight Inc (Plattformen), " <>
               "Einstand 1.000,00 EUR + 1.500,00 USD. Im „Wert“ ist sie enthalten."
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
