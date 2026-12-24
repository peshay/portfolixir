defmodule PortfolixirWeb.SnapshotsLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.WorldFixtures

  # User story (Andi, 2026-07-16, ADR-0027):
  # As a local portfolio maintainer restructuring my strategy,
  # I want a Wealth tab where I freeze the current state as a named snapshot
  # and later see, as numbers and as a chart, whether keeping those holdings
  # would have beaten my real performance since,
  # so that the "was the restructuring worth it?" answer lives in the app.
  #
  # Acceptance criteria:
  # - The Snapshots tab lists snapshots and creates one (name, scope, as-of).
  # - Selecting a snapshot shows the comparison: as-of value, frozen value
  #   today, snapshot price return, real TTWROR since — plus the basis
  #   (gross, price-return only) as microcopy (UX-DR11).
  # - The chart's data is also reachable as a table (UX-DR10).
  # - Unvalued securities are surfaced as a gap notice, never silently.
  # - Deleting a snapshot removes it from the list.

  defp seeded_world do
    world = WorldFixtures.base_world(name: "Snap", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "EUR Stock", ticker: "EURS", currency: "EUR")

    WorldFixtures.deposit!(world, "10000", ~D[2026-01-02], [])
    WorldFixtures.buy!(world, sec, quantity: "5", price: "100", date: ~D[2026-01-05])
    WorldFixtures.put_quote!(sec, ~D[2026-02-14], "110")
    WorldFixtures.put_quote!(sec, ~D[2026-03-10], "120")

    Map.put(world, :security, sec)
  end

  test "creates a snapshot from the form and lists it", %{conn: conn} do
    seeded_world()

    {:ok, view, _html} = live(conn, "/snapshots")

    view
    |> form("#snapshot-create-form", %{
      "snapshot" => %{"name" => "Before restructuring", "as_of" => "2026-02-15", "view_id" => ""}
    })
    |> render_submit()

    assert render(view) =~ "Before restructuring"
    assert [snapshot] = Snapshots.list_snapshots()
    assert snapshot.name == "Before restructuring"
    assert snapshot.as_of == ~D[2026-02-15]
    assert snapshot.view_id == nil
  end

  test "selecting a snapshot renders the comparison with basis and table", %{conn: conn} do
    seeded_world()

    {:ok, _snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Before restructuring",
        as_of: ~D[2026-02-15]
      })

    {:ok, view, _html} = live(conn, "/snapshots")

    html =
      view
      |> element("[data-role=snapshot-row] a[data-role=snapshot-select]")
      |> render_click()

    # KPI values: frozen 5 × 110 = 550 at as-of; 5 × 120 = 600 today.
    assert html =~ "550.00"
    assert html =~ "600.00"

    # Self-describing basis (UX-DR11) and chart-as-table (UX-DR10).
    assert html =~ "gross"
    assert has_element?(view, "[data-role=comparison-table]")
    assert has_element?(view, "svg[role=img]")
  end

  test "unvalued securities appear as a gap notice", %{conn: conn} do
    world = seeded_world()
    ghost = WorldFixtures.create_security!(name: "Unquoted", ticker: "GHST", currency: "EUR")
    WorldFixtures.buy!(world, ghost, quantity: "3", price: "10", date: ~D[2026-01-20])

    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    html =
      view
      |> element("[data-role=snapshot-row] a[data-role=snapshot-select]")
      |> render_click()

    assert html =~ "Unquoted"
    assert has_element?(view, "[data-role=comparison-gaps]")
  end

  test "deletes a snapshot", %{conn: conn} do
    seeded_world()

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Old marker", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    view
    |> element("button.row-actions__kebab[phx-value-id='#{snapshot.id}']")
    |> render_click()

    view
    |> element("[role=menu] button[phx-click=delete_snapshot][phx-value-id='#{snapshot.id}']")
    |> render_click()

    refute render(view) =~ "Old marker"
    assert Snapshots.list_snapshots() == []
  end

  # User story (Sprint 7 closing act, second pass — #708 regression):
  # As a local portfolio maintainer who froze a snapshot while the portfolio
  # was still all cash ("before I start restructuring"), and then bought in
  # with fees,
  # I want the comparison page to say plainly that the frozen side has no
  # value to measure against,
  # so that the page renders instead of crashing on exactly the snapshot such
  # a restructuring starts from.
  #
  # Acceptance criteria:
  # - The engine reports cost_recovery state :not_comparable (frozen return is
  #   nil) while still carrying the paid costs and the pre-cost return.
  # - The page renders; the costs group shows the paid costs and states that
  #   the recovery question has no comparable pair, rather than omitting the
  #   costs or raising.
  #
  # Found by the review's second pass: recovery_label/1 had no clause for
  # :not_comparable on the claim that the costs group never renders in that
  # state — but the state arises precisely when costs and the pre-cost return
  # EXIST and only the frozen side's value is missing, so the group rendered
  # and the LiveView died with a FunctionClauseError.
  test "an all-cash snapshot followed by a costly buy renders, not crashes", %{conn: conn} do
    world = WorldFixtures.base_world(name: "Cash Snap", currency: "EUR")
    sec = WorldFixtures.create_security!(name: "Later Stock", ticker: "LTR", currency: "EUR")

    WorldFixtures.deposit!(world, "10000", ~D[2026-01-02], [])

    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "All cash", as_of: ~D[2026-01-10]})

    WorldFixtures.buy!(world, sec,
      quantity: "10",
      price: "100",
      date: ~D[2026-02-01],
      fees: "9.90"
    )

    WorldFixtures.put_quote!(sec, ~D[2026-03-10], "110")

    {:ok, view, _html} = live(conn, "/snapshots")

    view
    |> element("[data-role=snapshot-row] a[data-role=snapshot-select]")
    |> render_click()

    html = render(view)
    assert html =~ ~s(data-role="cost-recovery")
    assert html =~ ~s(data-role="transaction-costs")
    assert html =~ "9.90"
    # The state is named, never a crash and never a silently confident answer.
    assert html =~ "No comparable frozen value"
  end

  # Review finding: deleting a snapshot that vanished in another tab (or via
  # API/MCP) crashed the LiveView through a {:ok, _} match on :not_found.
  test "deleting an already-deleted snapshot does not crash", %{conn: conn} do
    seeded_world()

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Racy", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    {:ok, _} = Snapshots.delete_snapshot(Actor.owner_ui(), snapshot.id)

    view
    |> element("button.row-actions__kebab[phx-value-id='#{snapshot.id}']")
    |> render_click()

    html =
      view
      |> element("[role=menu] button[phx-click=delete_snapshot][phx-value-id='#{snapshot.id}']")
      |> render_click()

    refute html =~ "Racy"
    assert Snapshots.list_snapshots() == []
  end

  # Steve UAT finding: a failed create (duplicate name) used to collapse the
  # details and swallow the error — the form now stays open with an associated
  # error message.
  test "a duplicate snapshot name keeps the form open with a visible error", %{conn: conn} do
    seeded_world()

    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Twice", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    html =
      view
      |> form("#snapshot-create-form", %{
        "snapshot" => %{"name" => "Twice", "as_of" => "2026-03-01", "view_id" => ""}
      })
      |> render_submit()

    assert html =~ ~s(id="snapshot-form-error")
    assert html =~ "has already been taken"
    assert has_element?(view, "details.snapshot-create[open]")
    assert has_element?(view, "input[name='snapshot[name]'][aria-invalid='true']")
  end

  # User story (Sprint 42 closing act, lens 2 F3):
  # As the operator whose new snapshot is refused,
  # I want the form to keep what I typed beside the error,
  # so that I correct the one field instead of typing all of it again.
  #
  # Acceptance criteria:
  # - A save from `?form=new` with a date in the future is refused with
  #   its error, and the name, the date and the scope render as posted.
  # - A duplicate name keeps them as well.
  test "a refused save keeps the name, the date and the scope as typed", %{conn: conn} do
    seeded_world()
    {:ok, stocks} = Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Stocks"})

    # A name is unique within its scope.
    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Twice",
        as_of: ~D[2026-02-15],
        view_id: stocks.id
      })

    {:ok, view, _html} = live(conn, "/snapshots?form=new")

    for {name, as_of} <- [{"Probe A", "2099-01-01"}, {"Twice", "2026-03-01"}] do
      view
      |> form("#snapshot-create-form", %{
        "snapshot" => %{"name" => name, "as_of" => as_of, "view_id" => "#{stocks.id}"}
      })
      |> render_submit()

      assert has_element?(view, "#snapshot-form-error"), name
      assert has_element?(view, ~s(#snapshot-create-name[value="#{name}"])), name
      assert has_element?(view, ~s(input[name="snapshot[as_of]"][value="#{as_of}"])), name

      assert has_element?(
               view,
               ~s(select[name="snapshot[view_id]"] option[value="#{stocks.id}"][selected])
             ),
             name
    end
  end

  test "shows the empty state until accounts exist", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/snapshots")
    assert html =~ "Snapshots need a depot with a cash account."
  end

  test "ignores crafted non-integer event payloads instead of crashing", %{conn: conn} do
    seeded_world()

    {:ok, _} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Sturdy", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    assert render_click(view, "select_snapshot", %{"id" => "abc"}) =~ "Sturdy"
    assert render_click(view, "delete_snapshot", %{"id" => "abc"}) =~ "Sturdy"
    assert [_] = Snapshots.list_snapshots()
  end

  test "selecting a vanished snapshot flashes an error instead of crashing", %{conn: conn} do
    seeded_world()

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Fleeting", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")
    {:ok, _} = Snapshots.delete_snapshot(Actor.owner_ui(), snapshot.id)

    html = render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})
    assert html =~ "Could not load the comparison"

    # The canonical inline-result alert region (design-critic fix round),
    # not the legacy .alert-error paragraph.
    assert has_element?(
             view,
             "#snapshots-action-result-alert[role=alert]",
             "Could not load the comparison"
           )

    # An address that names no snapshot says the same; the note's × (#1366,
    # R-157) closes it and the page stays.
    {:ok, view, _html} = live(conn, "/snapshots?snapshot=#{snapshot.id}")
    dismiss = "#snapshots-action-result-alert [data-role='result-dismiss']"
    view |> element(dismiss) |> render_click()
    refute has_element?(view, dismiss)
    assert has_element?(view, "#snapshot-create-form")
  end

  test "a view-scoped snapshot lists its view name; deleting another snapshot keeps the comparison",
       %{conn: conn} do
    seeded_world()
    {:ok, view_record} = Portfolixir.Buckets.create_view(Actor.owner_ui(), %{name: "Stocks"})

    {:ok, scoped} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{
        name: "Scoped",
        as_of: ~D[2026-02-15],
        view_id: view_record.id
      })

    {:ok, other} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Other", as_of: ~D[2026-02-15]})

    {:ok, view, html} = live(conn, "/snapshots")
    assert html =~ "Stocks"

    render_click(view, "select_snapshot", %{"id" => "#{scoped.id}"})
    html = render_click(view, "delete_snapshot", %{"id" => "#{other.id}"})

    # The unrelated delete leaves the selected comparison on screen.
    assert has_element?(view, "[data-role=snapshot-comparison]")
    refute html =~ "Other"
  end

  test "a snapshot whose holdings are all unquoted renders the nothing-to-compare state",
       %{conn: conn} do
    world = WorldFixtures.base_world(name: "Bare", currency: "EUR")
    ghost = WorldFixtures.create_security!(name: "Unquoted", ticker: "GHST", currency: "EUR")
    WorldFixtures.deposit!(world, "1000", ~D[2026-01-02], [])
    WorldFixtures.buy!(world, ghost, quantity: "3", price: "10", date: ~D[2026-01-20])

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Bare marker", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")
    render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

    assert has_element?(view, "[data-role=comparison-empty]")
    assert has_element?(view, "[data-role=comparison-gaps]")
  end

  # User story (#671, EXPERIENCE.md → Component Patterns → Snapshots
  # comparison; DESIGN.md → data-note, disclosure, value-slot):
  # As a local portfolio maintainer reading the counterfactual comparison,
  # I want the snapshots surface to follow the design language — the
  # comparison primary, findings as data notes, the chart's table behind the
  # one quiet disclosure, and absent values quiet —
  # so that the surface conforms to the spec instead of its own idiom.
  #
  # Acceptance criteria:
  # - The comparison section renders above the snapshot list (the comparison
  #   is the surface; the list is secondary).
  # - The basis line states what is compared; the v1 gross/price-only
  #   limitation is a note-severity data note, not prose.
  # - Excluded securities render as an attention data note with glyph + word.
  # - A not-computable KPI renders as a quiet muted dash, not at value weight.
  # - The data-as-table disclosure is the quiet control with a stated purpose
  #   line (≤ 90 characters) and the defined chevron, as is the create form's.
  describe "design-language alignment (#671)" do
    test "the comparison renders above the snapshot list", %{conn: conn} do
      seeded_world()

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, _html} = live(conn, "/snapshots")
      html = render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

      comparison_at = :binary.match(html, ~s(data-role="snapshot-comparison")) |> elem(0)
      list_at = :binary.match(html, ~s(data-role="snapshot-list")) |> elem(0)
      assert comparison_at < list_at
    end

    # Since Sprint 23's Lane I (board ux-design-2026-11-03-sprint23-i1,
    # reading 3) the limitation states no data fact: it is method and sits in
    # the heading's ⓘ, not in a note.
    test "the basis is a line and the v1 limitation sits in the heading's ⓘ",
         %{conn: conn} do
      seeded_world()

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, _html} = live(conn, "/snapshots")
      render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

      basis = view |> element(~s([data-role="comparison-basis"])) |> render()
      assert basis =~ "2026-02-15"
      assert basis =~ "EUR"

      refute has_element?(view, ~s([data-role="comparison-limitation"]))

      info =
        view
        |> element(~s([data-role="snapshot-comparison"] [data-role="section-info"]))
        |> render()

      assert info =~ "dividends are not yet included"
    end

    test "excluded securities render as an attention data note", %{conn: conn} do
      world = seeded_world()
      ghost = WorldFixtures.create_security!(name: "Unquoted", ticker: "GHST", currency: "EUR")
      WorldFixtures.buy!(world, ghost, quantity: "3", price: "10", date: ~D[2026-01-20])

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, _html} = live(conn, "/snapshots")
      render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

      gaps = view |> element(~s([data-role="comparison-gaps"])) |> render()
      assert gaps =~ "data-note--attention"
      assert gaps =~ "Attention"
      assert gaps =~ "Unquoted"
    end

    test "a not-computable KPI is a quiet dash, not at value weight", %{conn: conn} do
      world = WorldFixtures.base_world(name: "Bare", currency: "EUR")
      ghost = WorldFixtures.create_security!(name: "Unquoted", ticker: "GHST", currency: "EUR")
      WorldFixtures.deposit!(world, "1000", ~D[2026-01-02], [])
      WorldFixtures.buy!(world, ghost, quantity: "3", price: "10", date: ~D[2026-01-20])

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Bare marker", as_of: ~D[2026-02-15]})

      {:ok, view, _html} = live(conn, "/snapshots")
      render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

      assert has_element?(view, ".stat .stat-empty")
      refute has_element?(view, ".stat strong .stat-empty")
    end

    test "both disclosures use the quiet summary; the table states its purpose",
         %{conn: conn} do
      seeded_world()

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, _html} = live(conn, "/snapshots")
      render_click(view, "select_snapshot", %{"id" => "#{snapshot.id}"})

      create = view |> element(".snapshot-create summary") |> render()
      assert create =~ "disclosure-summary"
      assert create =~ "disclosure-chevron"

      table_disclosure =
        view |> element(~s(details[data-role="comparison-disclosure"])) |> render()

      assert table_disclosure =~ "disclosure-summary"
      assert table_disclosure =~ "Data as table"
      assert table_disclosure =~ ~s(data-role="disclosure-purpose")
    end
  end

  # User story (#708, ADR-0027 amendment §4 — review-blocking):
  # As a maintainer who restructured a depot,
  # I want to see what the trades cost and whether they are earned back,
  # never the flattering pre-cost figure on its own,
  # so that "were the changes right?" and "have they paid for themselves?" are
  # both answered instead of one number serving neither.
  #
  # Acceptance criteria:
  # - When trades cost something, the surface shows the pre-cost return, the
  #   cost total and the recovery state TOGETHER.
  # - When nothing was paid, the group is absent — a second identical figure
  #   beside the real return would be noise dressed as insight.
  # - The basis line names which costs left the return and which stayed in it.
  describe "transaction costs on the comparison (#708)" do
    # A buy's gross_amount is INCLUSIVE of its fees (`Projection.buy_cost/1`),
    # and the top-up is funded to the cent, so nothing but the fee separates
    # the real side from the frozen one. A fixture that passes a bare
    # quantity x price beside a fee describes a trade whose fee never leaves
    # the cash account, and the pre-cost figure then removes a cost nobody
    # paid.
    # Its own world rather than `seeded_world/0`: that one leaves ~9,500 idle
    # cash, and cash drags the real return far below an equity-only frozen
    # side no matter what a fee does — so no fee could ever produce the middle
    # recovery state there.
    #
    # Here the portfolio is fully invested and the top-up is funded to the
    # cent, so nothing but the fee separates the two sides:
    #
    #   as-of 2026-02-15: 5 shares at 110 = 550, no cash -> 5 x 120 today.
    #   in-window: deposit 110 + fee, buy 1 at 110 with that fee. A buy's
    #   gross_amount is INCLUSIVE of its fee (`Projection.buy_cost/1`), so a
    #   fixture passing a bare quantity x price beside a fee would describe a
    #   trade whose fee never leaves the cash account.
    defp costly_world(fees) do
      world = WorldFixtures.base_world(name: "Snap", currency: "EUR")
      sec = WorldFixtures.create_security!(name: "EUR Stock", ticker: "EURS", currency: "EUR")

      book = fn attrs ->
        {:ok, _} =
          Ledger.create_transaction(
            Actor.owner_ui(),
            Map.merge(%{portfolio_id: world.portfolio.id, currency_code: "EUR"}, attrs)
          )
      end

      book.(%{
        cash_account_id: world.cash.id,
        type: "deposit",
        date: ~D[2026-01-02],
        gross_amount: "550"
      })

      book.(%{
        cash_account_id: world.cash.id,
        securities_account_id: world.depot.id,
        security_id: WorldFixtures.security_id_for(sec),
        type: "buy",
        date: ~D[2026-01-05],
        quantity: "5",
        price: "110",
        gross_amount: "550"
      })

      WorldFixtures.put_quote!(sec, ~D[2026-01-05], "110")
      WorldFixtures.put_quote!(sec, ~D[2026-02-14], "110")
      WorldFixtures.put_quote!(sec, ~D[2026-03-10], "120")

      {:ok, _snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{
          name: "Before restructuring",
          as_of: ~D[2026-02-15]
        })

      funding = Decimal.add(Decimal.new("110"), Decimal.new(fees))

      book.(%{
        cash_account_id: world.cash.id,
        type: "deposit",
        date: ~D[2026-02-20],
        gross_amount: Decimal.to_string(funding, :normal)
      })

      book.(%{
        cash_account_id: world.cash.id,
        securities_account_id: world.depot.id,
        security_id: WorldFixtures.security_id_for(sec),
        type: "buy",
        date: ~D[2026-02-20],
        quantity: "1",
        price: "110",
        gross_amount: Decimal.to_string(funding, :normal),
        fees: fees
      })

      Map.merge(world, %{security: sec, book: book})
    end

    defp open_comparison(conn) do
      {:ok, view, _html} = live(conn, "/snapshots")

      view
      |> element("[data-role=snapshot-row] a[data-role=snapshot-select]")
      |> render_click()

      view
    end

    test "the three figures appear together, never the pre-cost one alone", %{conn: conn} do
      costly_world("40")

      view = open_comparison(conn)

      assert has_element?(view, "#comparison-costs [data-role='pre-cost-return']")
      assert has_element?(view, "#comparison-costs [data-role='transaction-costs']")
      assert has_element?(view, "#comparison-costs [data-role='cost-recovery']")

      # The cost figure is the money, in the base currency.
      costs = view |> element("#comparison-costs [data-role='transaction-costs']") |> render()
      assert costs =~ "40"
      assert costs =~ "EUR"
    end

    test "with nothing paid the group is absent rather than duplicating a figure", %{conn: conn} do
      costly_world("0")

      view = open_comparison(conn)

      refute has_element?(view, "#comparison-costs")
      # The comparison itself still renders.
      assert has_element?(view, "[data-role='comparison-basis']")
    end

    # The three states of ADR-0027 amendment §3 are the point of the feature, so
    # each one is exercised on the surface rather than only in the engine. The
    # fixtures differ in what the REAL portfolio did after the snapshot, which
    # is what the states are actually about.
    # The boundary case, and it is the COMMON restructuring rather than an
    # exotic one: topping up a position already held gives the real side
    # exactly the frozen side's price path, so before costs the two are equal
    # and the fee is the entire gap. Reporting "behind even before costs" there
    # would be false, and false in the direction that discourages a correct
    # decision.
    test "partly recovered: before costs the two match, so the fee is the whole gap", %{
      conn: conn
    } do
      costly_world("40")

      view = open_comparison(conn)
      recovery = view |> element("[data-role='cost-recovery']") |> render()

      assert recovery =~ "Not yet"
      refute recovery =~ "Behind even before costs"
    end

    test "recovered: the real side is ahead even after its costs", %{conn: conn} do
      world = costly_world("40")

      # It sold out on 2026-02-20 at 110 and sat in cash; the frozen holdings
      # then fell to 90. Being in cash beat holding, costs and all.
      {:ok, _} =
        Ledger.create_transaction(Actor.owner_ui(), %{
          portfolio_id: world.portfolio.id,
          cash_account_id: world.cash.id,
          securities_account_id: world.depot.id,
          security_id: WorldFixtures.security_id_for(world.security),
          type: "sell",
          date: ~D[2026-02-21],
          quantity: "6",
          price: "110",
          gross_amount: "660",
          currency_code: "EUR"
        })

      WorldFixtures.put_quote!(world.security, ~D[2026-03-11], "90")

      recovery = open_comparison(conn) |> element("[data-role='cost-recovery']") |> render()
      assert recovery =~ "Yes"
    end

    test "not recovered: behind the frozen holdings even before costs", %{conn: conn} do
      world = costly_world("40")

      # Sold out early and sat in cash while the frozen holdings kept rising to
      # 120 — the costs are not why this is behind, and the label says so.
      {:ok, _} =
        Ledger.create_transaction(Actor.owner_ui(), %{
          portfolio_id: world.portfolio.id,
          cash_account_id: world.cash.id,
          securities_account_id: world.depot.id,
          security_id: WorldFixtures.security_id_for(world.security),
          type: "sell",
          date: ~D[2026-02-21],
          quantity: "6",
          price: "110",
          gross_amount: "660",
          currency_code: "EUR"
        })

      recovery = open_comparison(conn) |> element("[data-role='cost-recovery']") |> render()
      assert recovery =~ "Behind even before costs"
    end

    # Since Sprint 23's Lane I (board ux-design-2026-11-03-sprint23-i1,
    # Snapshots ①) the definition is method and sits in the heading's ⓘ.
    test "the heading's ⓘ names which costs left the return and which stayed", %{conn: conn} do
      costly_world("40")

      info =
        open_comparison(conn)
        |> element("[data-role='snapshot-comparison'] [data-role='section-info']")
        |> render()

      assert info =~ "Transaction costs"
      assert info =~ "standalone"
      assert info =~ "dividend withholding"
    end
  end

  # User story (#796):
  # As a local portfolio maintainer opening the Snapshots tab,
  # I want the newest snapshot's comparison on screen at once — the four
  # ADR-0027 figures, the shared chart with its disclosure and basis line —
  # with the list beneath selecting which snapshot is compared,
  # so that the page answers "would holding have won?" without a click.
  #
  # Acceptance criteria:
  # - With ≥ 1 snapshot the page opens on the comparison of the most recent
  #   one; the list row in comparison is marked; selecting another row swaps
  #   the comparison and the URL carries `?snapshot=`.
  # - The comparison uses the shared chart component (no hand-rolled
  #   polylines), with "Data as table" and the basis line "since <as-of> ·
  #   in <currency> · gross, price development only"; "costs = …" sits in
  #   the heading's ⓘ (Sprint 23 Lane I).
  # - The frozen figure carries the frozen values then and today; "Delete"
  #   is in the row menu with the confirmation; the create form is a closed
  #   disclosure; the paragraph is an ⓘ on the heading, no paragraph remains.
  describe "the comparison is the surface (#796)" do
    defp text(nodes),
      do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/, " ") |> String.trim()

    test "opens on the newest snapshot, marks its row, and swaps by URL", %{conn: conn} do
      seeded_world()

      {:ok, older} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Year start", as_of: ~D[2026-01-15]})

      {:ok, newer} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{
          name: "Before restructuring",
          as_of: ~D[2026-02-15]
        })

      {:ok, view, html} = live(conn, "/snapshots")
      doc = Floki.parse_document!(html)

      # Newest first, without a click.
      assert text(Floki.find(doc, ~s([data-role="snapshot-comparison"] h2))) =~
               "Before restructuring"

      marked = Floki.find(doc, ~s(tr[data-role="snapshot-row"].is-selected))
      assert text(marked) =~ "Before restructuring"
      assert [_] = Floki.find(marked, ~s([data-role="in-comparison"]))

      refute Floki.find(
               doc,
               ~s|tr[data-role="snapshot-row"]:not(.is-selected) [data-role="in-comparison"]|
             ) !=
               []

      # Selecting the older row patches the URL and swaps the comparison.
      view
      |> element(~s(a[data-role="snapshot-select"][href$="snapshot=#{older.id}"]))
      |> render_click()

      assert_patch(view, "/snapshots?snapshot=#{older.id}")
      swapped = Floki.parse_document!(render(view))
      assert text(Floki.find(swapped, ~s([data-role="snapshot-comparison"] h2))) =~ "Year start"

      assert text(Floki.find(swapped, ~s(tr[data-role="snapshot-row"].is-selected))) =~
               "Year start"

      # The URL is the address: mounting on it opens that comparison.
      {:ok, _view, html} = live(conn, "/snapshots?snapshot=#{newer.id}")

      assert text(
               Floki.find(Floki.parse_document!(html), ~s([data-role="snapshot-comparison"] h2))
             ) =~
               "Before restructuring"
    end

    test "renders the shared chart with its disclosure, the basis line and the four figures", %{
      conn: conn
    } do
      seeded_world()

      {:ok, _} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, html} = live(conn, "/snapshots")
      doc = Floki.parse_document!(html)

      # The shared chart, not the hand-rolled two-polyline SVG.
      assert has_element?(view, ~s([data-role="snapshot-comparison"] svg[role="img"] .quote-line))
      refute has_element?(view, ".snapshot-chart")
      assert [_] = Floki.find(doc, ~s([data-role="comparison-legend"]))

      basis = text(Floki.find(doc, ~s([data-role="comparison-basis"])))
      assert basis =~ "since 2026-02-15"
      assert basis =~ "gross, price development only"

      # The cost definition sits in the heading's ⓘ (Sprint 23 Lane I).
      assert text(
               Floki.find(doc, ~s([data-role="snapshot-comparison"] [data-role="section-info"]))
             ) =~
               "Transaction costs ="

      disclosure = Floki.find(doc, ~s(details[data-role="comparison-disclosure"]))
      assert text(Floki.find(disclosure, "summary")) =~ "Data as table"

      # The two figures always there; the frozen one carries its values.
      assert text(Floki.find(doc, ~s([data-role="kpi-real"]))) =~ "Real"
      frozen = text(Floki.find(doc, ~s([data-role="kpi-frozen"])))
      assert frozen =~ "Frozen"
      assert frozen =~ "550.00"
      assert frozen =~ "600.00"

      # No free-standing paragraph remains; the explanation is an ⓘ.
      assert Floki.find(doc, ".workspace-page p.muted") == []
      assert [_] = Floki.find(doc, ~s(details[data-role="snapshots-info"]))
      assert text(Floki.find(doc, ~s([data-role="snapshots-info"] p))) =~ "freezes the holdings"
    end

    test "delete sits in the row menu and the create form is a closed disclosure", %{conn: conn} do
      seeded_world()

      {:ok, snapshot} =
        Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

      {:ok, view, html} = live(conn, "/snapshots")
      doc = Floki.parse_document!(html)

      assert Floki.find(doc, ~s([data-role="snapshot-row"] button[phx-click="delete_snapshot"])) ==
               []

      assert Floki.find(doc, ~s([data-role="snapshot-row"] button[phx-click="select_snapshot"])) ==
               []

      assert Floki.find(doc, "details.snapshot-create[open]") == []
      assert [_] = Floki.find(doc, "details.snapshot-create")

      view
      |> element(~s(button.row-actions__kebab[phx-value-id="#{snapshot.id}"]))
      |> render_click()

      menu = Floki.parse_document!(render(view)) |> Floki.find(~s([role="menu"]))
      assert [_] = Floki.find(menu, ~s(button[phx-click="delete_snapshot"][data-confirm]))
      assert text(menu) =~ "Delete"
    end
  end

  # User story (#836):
  # As a local portfolio maintainer using a screen reader,
  # I want a snapshot row's actions button to announce whether its menu is open,
  # so that I hear "collapsed" or "expanded" instead of nothing at all.
  #
  # Acceptance criteria:
  # - The row kebab renders `aria-expanded="false"` closed and `"true"` open,
  #   never a valueless attribute and never no attribute at all.
  test "the snapshot row kebab renders aria-expanded as a string in both states",
       %{conn: conn} do
    seeded_world()

    {:ok, snapshot} =
      Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Marker", as_of: ~D[2026-02-15]})

    {:ok, view, _html} = live(conn, "/snapshots")

    kebab = "#snapshot-kebab-#{snapshot.id}"
    assert view |> element(kebab) |> render() =~ ~s(aria-expanded="false")

    view |> element(kebab) |> render_click()
    assert view |> element(kebab) |> render() =~ ~s(aria-expanded="true")
  end
end
