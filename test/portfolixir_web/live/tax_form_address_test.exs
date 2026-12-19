defmodule PortfolixirWeb.TaxFormAddressTest do
  # Sprint 42 T2 (ADR-0062's amendment of 2026-12-17, point 3; board
  # ux-design-2026-12-17-sprint42/01 ② A): a form lives on its page, and
  # a widget's link opens it. `/tax?form=statement` and `/tax?form=order`
  # open the page with that form open, its first field focused and
  # brought into the window below the sticky top bar; `holder` and `year`
  # beside it select as they always did. Opening writes nothing, and a
  # value outside the closed list opens the page as it is. Synthetic data
  # only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Repo
  alias Portfolixir.Tax
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.StatementSnapshot

  defp statement! do
    today = Clock.today()

    {:ok, snapshot} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        %{
          institution: "Musterbank",
          holder: "Owner",
          tax_year: today.year - 2,
          as_of: Date.add(today, -400),
          taxable_income: Decimal.new("120.00"),
          allowance_granted: Decimal.new("500.00"),
          allowance_used: Decimal.new("120.00")
        },
        today: today
      )

    snapshot
  end

  defp counts,
    do: {Repo.aggregate(StatementSnapshot, :count), Repo.aggregate(AllowanceOrder, :count)}

  # How a patch writes the history: `assert_patch/2` matches the client
  # proxy's message on its address alone, and that message carries the
  # patch's `kind` too (`:replace` for `push_patch(..., replace: true)`,
  # `:push` otherwise), as the browser's LiveView client receives it.
  defp patch_kind(view, to) do
    %{proxy: {ref, topic, _}} = view
    assert_receive {^ref, {:patch, ^topic, %{to: ^to, kind: kind}}}
    kind
  end

  defp statement_params(year) do
    %{
      "statement" => %{
        "institution" => "Beispielbank",
        "tax_year" => Integer.to_string(year),
        "as_of" => Date.to_iso8601(Clock.today()),
        "taxable_income" => "80.00",
        "allowance_granted" => "500.00",
        "allowance_used" => "80.00"
      }
    }
  end

  defp hidden?(view, id),
    do:
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("##{id}")
      |> Floki.attribute("hidden") != []

  # User story:
  # As the operator who followed „Abrechnung erfassen →“ or
  # „Freistellungsauftrag hinterlegen →“ from a dashboard,
  # I want the Tax page to open with that form open and its first field
  # focused in the window, for the taxpayer and year I came from,
  # so that I start typing at once instead of finding the disclosure.
  #
  # Acceptance criteria:
  # - `form=statement` opens the statement form (its disclosure
  #   expanded), `form=order` the allowance-order form; the first field of
  #   each is the one the page brings into view and focuses.
  # - `holder` and `year` select the scope as without `form`.
  # - Opening writes nothing.
  # - An unknown `form` opens the page as it is: both forms closed, no
  #   field focused.
  test "form=statement opens the statement form for the scope, its first field focused",
       %{conn: conn} do
    snapshot = statement!()
    year = snapshot.tax_year
    before = counts()

    {:ok, view, _html} = live(conn, "/tax?form=statement&holder=Owner&year=#{year}")

    refute hidden?(view, "tax-statement-panel")
    assert hidden?(view, "tax-order-panel")

    assert has_element?(
             view,
             "button[aria-controls='tax-statement-panel'][aria-expanded='true']"
           )

    assert has_element?(view, "#tax-statement-panel #tax-statement-holder[value='Owner']")

    assert has_element?(
             view,
             "#tax-statement-panel input[name='statement[tax_year]'][value='#{year}']"
           )

    assert has_element?(view, "[data-role='tax-years'] .is-active", Integer.to_string(year))
    assert has_element?(view, "#tax-statement-#{snapshot.id}")
    assert_push_event(view, "focus-into-view", %{id: "tax-statement-holder"})
    assert counts() == before
  end

  test "form=order opens the allowance-order form, its first field focused", %{conn: conn} do
    snapshot = statement!()
    before = counts()

    {:ok, view, _html} = live(conn, "/tax?form=order&holder=Owner&year=#{snapshot.tax_year}")

    refute hidden?(view, "tax-order-panel")
    assert hidden?(view, "tax-statement-panel")
    assert has_element?(view, "button[aria-controls='tax-order-panel'][aria-expanded='true']")
    assert has_element?(view, "#tax-order-panel #tax-order-institution")
    assert_push_event(view, "focus-into-view", %{id: "tax-order-institution"})
    assert counts() == before
  end

  # User story (Sprint 42 closing act, UAT F-1):
  # As the operator who followed „Freistellungsauftrag hinterlegen →“ for
  # one taxpayer and year,
  # I want the allowance-order form to name the taxpayer and the tax year
  # it stores the order under,
  # so that I see for whom and which year I record it although the scope
  # switch lies above the window on a phone.
  #
  # Acceptance criteria:
  # - The order form opened at `/tax?form=order&holder=…&year=…` shows,
  #   inside its own element, „For <taxpayer> · tax year <year>“ for the
  #   address's taxpayer and year.
  # - The taxpayer is stored text: escaped, and isolated in `<bdi>`.
  # - The form's first field is still the institution.
  test "the allowance-order form names its taxpayer and tax year", %{conn: conn} do
    for {holder, year} <- [{"Guest", 2025}, {"Family", 2023}] do
      {:ok, view, _html} =
        live(conn, "/tax?" <> URI.encode_query(form: "order", holder: holder, year: year))

      assert has_element?(view, "#tax-order-form #tax-order-scope bdi", holder)

      assert view |> element("#tax-order-form #tax-order-scope") |> render() =~
               "For <bdi>#{holder}</bdi> · tax year #{year}"
    end

    {:ok, view, _html} =
      live(conn, "/tax?" <> URI.encode_query(form: "order", holder: "<i>Guest</i>", year: 2025))

    scope = view |> element("#tax-order-scope") |> render()
    assert scope =~ "&lt;i&gt;Guest&lt;/i&gt;"
    refute has_element?(view, "#tax-order-scope i")

    first_field =
      view
      |> render()
      |> Floki.parse_document!()
      |> Floki.find("#tax-order-form input, #tax-order-form select, #tax-order-form textarea")
      |> List.first()

    assert Floki.attribute(first_field, "id") == ["tax-order-institution"]
  end

  # User story (Sprint 42 closing act, lens 2 F4):
  # As the operator who saved an allowance order from the address a
  # widget's link opened,
  # I want the address to drop `form=order` once it is saved,
  # so that a reload or a link copied from the bar does not open the form
  # again, as a statement's save already does.
  #
  # Acceptance criteria:
  # - A valid order from `/tax?form=order&holder=Owner&year=Y` patches to
  #   `/tax?holder=Owner&year=Y`, the form closed and the order stored.
  # - A refused order keeps the address and the form open.
  test "a saved allowance order leaves form=order", %{conn: conn} do
    snapshot = statement!()
    year = snapshot.tax_year

    {:ok, view, _html} = live(conn, "/tax?form=order&holder=Owner&year=#{year}")

    view
    |> form("#tax-order-form", %{
      "order" => %{"institution" => "Musterbank", "amount_granted" => "x"}
    })
    |> render_submit()

    refute hidden?(view, "tax-order-panel")

    view
    |> form("#tax-order-form", %{
      "order" => %{"institution" => "Musterbank", "amount_granted" => "800.00"}
    })
    |> render_submit()

    assert patch_kind(view, "/tax?holder=Owner&year=#{year}") == :replace
    assert hidden?(view, "tax-order-panel")
    assert [%AllowanceOrder{institution: "Musterbank"}] = Repo.all(AllowanceOrder)
  end

  # User story (Sprint 42 closing act, UAT F-3):
  # As the operator who saved a statement or an allowance order from the
  # address a widget's link opened,
  # I want the browser's back to leave the page, not to reopen the empty
  # form I just saved,
  # so that the save is the end of the form's visit.
  #
  # Acceptance criteria:
  # - A save from `/tax?form=statement` or `/tax?form=order` patches to the
  #   address without `form`, replacing the form's address in the history
  #   (`kind: :replace`), so back leads where the link was followed from.
  # - A save from a form opened by its button, on an address without
  #   `form`, patches as before (`kind: :push`): no form address is left,
  #   and an address it leaves for another scope stays a step back.
  test "a save from a form's address replaces that address in the history", %{conn: conn} do
    year = Clock.today().year - 1

    {:ok, view, _html} = live(conn, "/tax?form=statement&holder=Owner&year=#{year}")

    view |> form("#tax-statement-form", statement_params(year)) |> render_submit()

    assert patch_kind(view, "/tax?holder=Owner&year=#{year}") == :replace
    assert hidden?(view, "tax-statement-panel")

    {:ok, view, _html} = live(conn, "/tax?form=order&holder=Owner&year=#{year}")

    view
    |> form("#tax-order-form", %{
      "order" => %{"institution" => "Beispielbank", "amount_granted" => "500.00"}
    })
    |> render_submit()

    assert patch_kind(view, "/tax?holder=Owner&year=#{year}") == :replace
  end

  test "a save from a form opened by its button patches as before", %{conn: conn} do
    year = Clock.today().year - 1

    {:ok, view, _html} = live(conn, "/tax?holder=Owner&year=#{year}")
    view |> element("button[aria-controls='tax-statement-panel']") |> render_click()
    view |> form("#tax-statement-form", statement_params(year)) |> render_submit()

    assert patch_kind(view, "/tax?holder=Owner&year=#{year}") == :push

    view |> element("button[aria-controls='tax-order-panel']") |> render_click()

    view
    |> form("#tax-order-form", %{
      "order" => %{"institution" => "Beispielbank", "amount_granted" => "500.00"}
    })
    |> render_submit()

    assert patch_kind(view, "/tax?holder=Owner&year=#{year}") == :push
  end

  test "an unknown form opens the page as it is", %{conn: conn} do
    snapshot = statement!()
    year = snapshot.tax_year

    for form <- ["new", "Statement", "statement ", "", "order;statement"] do
      {:ok, view, _html} =
        live(conn, "/tax?" <> URI.encode_query(form: form, holder: "Owner", year: year))

      assert hidden?(view, "tax-statement-panel"), form
      assert hidden?(view, "tax-order-panel"), form
      assert has_element?(view, "[data-role='tax-years'] .is-active", Integer.to_string(year))
      refute_push_event(view, "focus-into-view", %{id: _id})
    end
  end
end
