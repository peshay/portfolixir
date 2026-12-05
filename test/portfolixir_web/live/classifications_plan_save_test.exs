defmodule PortfolixirWeb.ClassificationsPlanSaveTest do
  # S37 W1 (R-057 and #1520 / R-014 of the architecture review of 2026-11-24;
  # ADR-0030, amendment of 2026-12-05): what "Save plan" writes and clears is
  # the context's rule (`Targets.edit_plan/5`). These tests drive the page as
  # the operator does and read the stored plan afterwards; the audit's runs
  # are named at each test.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.Targets

  setup do
    world = base_world()
    owner = Actor.owner_ui()

    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    [equity, bonds] =
      for name <- ["Equity", "Bonds"] do
        {:ok, category} =
          Classifications.create_category(owner, %{classification_id: tree.id, name: name})

        category
      end

    Map.merge(world, %{tree: tree, equity: equity, bonds: bonds})
  end

  defp open(conn, tree, query \\ "") do
    {:ok, view, _html} = live(conn, "/classifications/#{tree.id}#{query}")
    render_async(view)
    view
  end

  defp store!(ctx, entries, opts \\ []) do
    {:ok, _} = Targets.set_targets(Actor.owner_ui(), ctx.portfolio.id, ctx.tree.id, entries, opts)
    :ok
  end

  # The stored plan as `{category_id, security_id | nil} => weight`.
  defp stored_rows(ctx, opts \\ []) do
    opts = Keyword.put(opts, :classification_id, ctx.tree.id)

    rows =
      Targets.list_targets(ctx.portfolio.id, opts) ++
        Targets.list_position_targets(ctx.portfolio.id, opts)

    Map.new(rows, fn row ->
      {{row.category_id, row.security_id},
       Decimal.to_string(Decimal.normalize(row.target_weight))}
    end)
  end

  defp sum_cell(view), do: view |> element("[data-role='soll-sum']") |> render() |> text()

  defp text(html),
    do: html |> Floki.parse_fragment!() |> Floki.text() |> String.split() |> Enum.join(" ")

  defp result(view), do: view |> element("#classifications-result") |> render() |> text()

  # User story (#1520; R-014, runs 1 and 5, their assertions turned round):
  # As the operator removing one category's target from a plan,
  # I want an emptied field to remove the stored weight when I save,
  # so that the plan stored is the plan the editor showed me, and "Plan
  # saved" is true.
  #
  # Acceptance criteria:
  # - A stored category weight blanked and saved is gone: the row is
  #   deleted, the field stays empty and the Σ reads what it read while I
  #   typed (60 % with "Not allocated 40 %", not 100 %).
  # - The page answers "Plan saved" in its result slot and leaves the focus
  #   where it stands: no `focus-into-view` is pushed for a save that passes.
  # - A parent's weight moved down to its children: the blanked parent's row
  #   is gone and the children's rows are stored (90 %, not 100 % beside
  #   "children Σ 50%").
  test "a stored category weight blanked in the editor is deleted by the save",
       %{conn: conn} = ctx do
    store!(ctx, [
      %{category_id: ctx.equity.id, target_weight: "0.6"},
      %{category_id: ctx.bonds.id, target_weight: "0.4"}
    ])

    view = open(conn, ctx.tree)
    assert has_element?(view, "#soll-weight-#{ctx.bonds.id}[value='40']")
    assert sum_cell(view) =~ "100%"

    view |> form("#soll-plan-form") |> render_change(%{"weights" => %{"#{ctx.bonds.id}" => ""}})
    assert sum_cell(view) == "60%"
    assert view |> element("[data-role='soll-remainder']") |> render() |> text() == "40%"

    view |> form("#soll-plan-form") |> render_submit(%{"weights" => %{"#{ctx.bonds.id}" => ""}})

    assert has_element?(view, "#classifications-result .data-note--note", "Plan saved")
    refute_push_event(view, "focus-into-view", %{})

    assert stored_rows(ctx) == %{{ctx.equity.id, nil} => "0.6"}
    assert has_element?(view, "#soll-weight-#{ctx.bonds.id}[value='']")
    assert sum_cell(view) == "60%"
    assert view |> element("[data-role='soll-remainder']") |> render() |> text() == "40%"
  end

  test "a parent's weight moved down to its children leaves the parent blank",
       %{conn: conn} = ctx do
    owner = Actor.owner_ui()

    [world, emerging] =
      for name <- ["World", "Emerging"] do
        {:ok, category} =
          Classifications.create_category(owner, %{
            classification_id: ctx.tree.id,
            parent_id: ctx.equity.id,
            name: name
          })

        category
      end

    store!(ctx, [
      %{category_id: ctx.equity.id, target_weight: "0.6"},
      %{category_id: ctx.bonds.id, target_weight: "0.4"}
    ])

    view = open(conn, ctx.tree)

    typed = %{
      "weights" => %{"#{ctx.equity.id}" => "", "#{world.id}" => "30", "#{emerging.id}" => "20"}
    }

    view |> form("#soll-plan-form") |> render_change(typed)
    assert sum_cell(view) == "90%"

    view |> form("#soll-plan-form") |> render_submit(typed)
    assert result(view) =~ "Plan saved"

    assert stored_rows(ctx) == %{
             {ctx.bonds.id, nil} => "0.4",
             {world.id, nil} => "0.3",
             {emerging.id, nil} => "0.2"
           }

    assert sum_cell(view) == "90%"
    assert has_element?(view, "#soll-weight-#{ctx.equity.id}[value='']")
  end

  # Acceptance criteria (the amendment's point 2, third rule):
  # - A field the form did not send is left alone: a submit that carries one
  #   category's field changes no other row.
  test "a field the submit does not carry leaves its row alone", %{conn: conn} = ctx do
    store!(ctx, [
      %{category_id: ctx.equity.id, target_weight: "0.6"},
      %{category_id: ctx.bonds.id, target_weight: "0.4"}
    ])

    view = open(conn, ctx.tree)

    # `element/2`, not `form/2`: only the named field is sent.
    view
    |> element("#soll-plan-form")
    |> render_submit(%{"weights" => %{"#{ctx.equity.id}" => "55"}})

    assert stored_rows(ctx) == %{{ctx.equity.id, nil} => "0.55", {ctx.bonds.id, nil} => "0.4"}
  end

  # User story (R-057's run):
  # As the operator whose agent wrote this plan over the API,
  # I want "Save plan" with no field changed to write nothing,
  # so that the editor does not rewrite what the API stored and the journal
  # holds no entry for a save that changed nothing.
  #
  # Acceptance criteria:
  # - After two API writes (an explicit 50 % for a category, a position
  #   target of 30 % under it) the roll-up reads explicit 0.5, position sum
  #   0.3, conflict true.
  # - The operator opens the editor and saves without changing a field: the
  #   roll-up reads the same, and the journal has no new entry.
  # - The page says so: "No changes to save.", in the result slot, the focus
  #   left where it stands.
  test "a save with no field changed writes nothing and journals nothing",
       %{conn: conn} = ctx do
    timber = create_security!(name: "Nordic Timber Test AB", ticker: "NTT")

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), timber.id, ctx.tree.id, ctx.equity.id)

    api =
      build_conn()
      |> put_req_header("accept", "application/json")
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    path = "/api/v1/portfolios/#{ctx.portfolio.id}/targets"

    for entry <- [
          %{"category_id" => ctx.equity.id, "target_weight" => "0.5"},
          %{"category_id" => ctx.equity.id, "security_id" => timber.id, "target_weight" => "0.3"}
        ] do
      assert api
             |> put(path, Jason.encode!(%{classification_id: ctx.tree.id, targets: [entry]}))
             |> json_response(200)
    end

    roll_up = fn ->
      [equity] = Targets.effective_targets(ctx.portfolio.id, classification_id: ctx.tree.id)

      {Decimal.to_string(equity.explicit), Decimal.to_string(equity.position_sum),
       equity.conflict}
    end

    assert roll_up.() == {"0.5", "0.3", true}
    entries = length(Journal.list_entries())

    view = open(conn, ctx.tree)
    assert has_element?(view, "#soll-position-sum-#{ctx.equity.id}", "30")

    view |> form("#soll-plan-form") |> render_submit()

    assert roll_up.() == {"0.5", "0.3", true}
    assert length(Journal.list_entries()) == entries

    assert has_element?(view, "#classifications-result .data-note--note", "No changes to save.")
    refute result(view) =~ "Plan saved"
    refute_push_event(view, "focus-into-view", %{})
  end
end
