defmodule PortfolixirWeb.DashboardTaxWidgetsTest do
  # The sections of the tab „Steuern“ on a dashboard, „Steuerfreier
  # Verkaufsspielraum“ and „Erfasste Abrechnungen“: the taxpayer and the tax
  # year are each widget's own switches, not stored, opening where the page
  # opens; every figure is its route's for the same taxpayer and year, and
  # the page draws its sections with the same modules. How a lone taxpayer's
  # switch looks is measured by test/browser/dashboard_widths_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.TaxFixtures, only: [statement!: 4]
  import Portfolixir.WorldFixtures, only: [base_world: 0, day: 1, deposit!: 3]
  import PortfolixirWeb.ConnCase, only: [api_data: 2]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      document: 1,
      entries: 2,
      money: 1,
      node!: 2,
      open: 2,
      settle: 1,
      text: 1,
      text: 2,
      texts: 2
    ]

  alias Portfolixir.Clock
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.Format

  @budget "#dashboard-tax-budget"
  @statements "#dashboard-tax-statements"
  @money_fields Enum.map(StatementSnapshot.money_fields(), &Atom.to_string/1)

  # A booking, so the dashboard reads its widgets (it reads none without
  # one), and statements of the taxpayer „Owner“ in two tax years: the
  # year the page opens on (last year) at two banks, the year before at
  # one; and a second taxpayer with a statement in last year alone. Every
  # figure differs between the years. The first statement gives every money
  # field an amount of its own, so a figure left out, one in another's place
  # and one with the wrong sign shows. Each statement is older than the age
  # threshold, so the budget is stale.
  defp world! do
    deposit!(base_world(), "1000", day(-300))
    last = Clock.today().year - 1

    statement!("Owner", "Musterbank", day(-200), %{
      tax_year: last,
      taxable_income: "4200.00",
      allowance_granted: "1000.00",
      allowance_used: "640.00",
      loss_pot_equities: "2500.00",
      loss_pot_other: "300.00",
      loss_carryforward_prior_years: "70.00",
      withholding_tax_pot: "36.00",
      withholding_tax_credited: "21.50",
      capital_gains_tax_withheld: "800.00",
      solidarity_surcharge_withheld: "44.00",
      church_tax_rate: "0.09",
      church_tax_withheld: "72.00"
    })

    statement!("Owner", "Beispielbank", day(-150), %{
      tax_year: last,
      taxable_income: "380.00",
      capital_gains_tax_withheld: "95.00",
      solidarity_surcharge_withheld: "5.22"
    })

    statement!("Owner", "Musterbank", day(-500), %{
      tax_year: last - 1,
      taxable_income: "1500.00",
      allowance_granted: "801.00",
      allowance_used: "120.50",
      loss_pot_equities: "310.25",
      capital_gains_tax_withheld: "150.00",
      solidarity_surcharge_withheld: "8.25"
    })

    statement!("Second holder", "Musterbank", day(-180), %{
      tax_year: last,
      taxable_income: "90.00",
      allowance_granted: "200.00",
      allowance_used: "90.00"
    })

    %{last: last, before: last - 1}
  end

  # The taxpayers and the years a widget offers, and the ones pressed.
  defp switch(page, root) do
    for role <- ~w(tax-holders tax-years), into: %{} do
      options = "#{root} [data-role='#{role}'] "
      {role, {texts(page, options <> "button"), text(page, options <> ".is-active")}}
    end
  end

  defp scope(page, root) do
    %{"tax-holders" => {_holders, holder}, "tax-years" => {_years, year}} = switch(page, root)
    {holder, String.to_integer(year)}
  end

  defp press(view, root, "tax-years", year),
    do: press(view, "#{root} [data-role='tax-years'] button[phx-value-year='#{year}']")

  defp press(view, root, "tax-holders", holder),
    do: press(view, "#{root} [data-role='tax-holders'] button[phx-value-holder='#{holder}']")

  defp press(view, button), do: view |> element(button) |> render_click()

  # Every figure the route answers for the scope is the one the budget
  # prints: the budget, its terms and the ceiling, the allowance used of
  # granted and the as-of date on the basis line, the institutions. The
  # value's whole text, so „12,860.00“ is no „2,860.00“.
  defp assert_budget(page, root, {holder, year}) do
    route = api_data("/api/v1/tax/trim_budget", %{holder: holder, tax_year: year})
    body = node!(page, root <> " [data-role='tax-budget-body']")

    figures =
      for node <- Floki.find(body, "[data-figure]"), into: %{} do
        {node |> Floki.attribute("data-figure") |> hd(), text(node, "dd")}
      end

    fields =
      ~w(loss_pot_equities loss_pot_other allowance_remaining tax_free_trim_budget allowance_ceiling)

    shown = for field <- fields, value = route[field], into: %{}, do: {field, money(value)}

    assert text(body, "[data-role='budget-value']") ==
             money(route["tax_free_trim_budget"]) <> " EUR"

    assert Map.take(figures, fields) == shown

    basis = text(body, "[data-role='budget-basis']")
    stale = Floki.find(body, "[data-role='budget-stale']") != []

    if route["as_of"] do
      used = money(route["allowance_used"])
      granted = money(route["allowance_granted"])

      said =
        [
          "Allowance #{used} of #{granted} used",
          Format.date(Date.from_iso8601!(route["as_of"]))
        ] ++ route["institutions"]

      assert Enum.reject(said, &(basis =~ &1)) == []
      assert stale == route["staleness"]["warning"]
    else
      assert {basis, route["institutions"], stale} ==
               {"No statement recorded for this year. Record a statement →", [], false}
    end

    route
  end

  # User story:
  # As the operator who keeps the tab „Steuern“ as a dashboard,
  # I want the tax-free sale headroom as a widget,
  # so that the budget stands on my dashboard as the page shows it, for
  # the year a bank's statement covers, each figure the API's.
  #
  # Acceptance criteria:
  # - The widget opens on the taxpayer and the year the page opens on.
  # - Every figure it prints equals GET /api/v1/tax/trim_budget's for
  #   the same taxpayer and year, and so do the page's.
  # - Its foot names the year and the taxpayer and says that no view
  #   applies, and carries no link; the stale warning's „Neue
  #   Abrechnung erfassen →“ leads to the page's statement form for that
  #   taxpayer and year.
  test "the budget is the route's for the taxpayer and year the page opens on", %{conn: conn} do
    %{last: last} = world!()
    dashboard!("Steuern", stacked([{"tax_budget", "row"}]))
    view = open(conn, "/")
    page = open(conn, "/tax")

    for {drawn, root} <- [{view, @budget}, {page, "#tax-budget"}] do
      assert {root, scope(drawn, root)} == {root, {"Owner", last}}
      route = assert_budget(drawn, root, {"Owner", last})
      assert Enum.sort(route["institutions"]) == ["Beispielbank", "Musterbank"]
    end

    foot = @budget <> " [data-role='widget-foot']"

    assert text(view, foot <> " [data-role='widget-scope']") ==
             "Tax year #{last} · Owner · whatever the view"

    refute has_element?(view, foot <> " a")
    refute has_element?(view, @budget <> " [data-role='widget-period']")

    assert attribute(view, @budget <> " [data-role='budget-stale'] a", "href") ==
             "/tax?" <> URI.encode_query(form: "statement", holder: "Owner", year: last)
  end

  # User story (S42 closing act, lens 1 F3):
  # As the operator switching a tax widget's year or taxpayer,
  # I want its figures to be the switched scope's, and its switch to keep
  # offering every year and taxpayer while they are read,
  # so that the buttons do not shrink to one under my pointer and grow
  # back when the answer lands.
  #
  # Acceptance criteria, for both kinds, each beside the other and moving
  # alone:
  # - In the HTML a click answers, before the read lands, its taxpayers or
  #   years are the ones offered before it, the clicked one pressed.
  # - Once it landed every figure is the route's for the scope: another
  #   year, a taxpayer without a statement in it, that taxpayer's own year.
  # - Nothing is stored: the dashboard reopens where the page opens.
  test "a switch prints the route's figures for its scope and keeps every choice", %{conn: conn} do
    %{last: last, before: before} = world!()
    dashboard!("Steuern", stacked([{"tax_budget", "row"}, {"tax_statements", "row"}]))
    view = open(conn, "/")
    opened = {"Owner", last}

    for {root, assert_figures} <- [
          {@budget, &assert_budget/3},
          {@statements, &assert_statements/3}
        ] do
      offered = switch(view, root)
      assert {["Owner", "Second holder"], "Owner"} = offered["tax-holders"]
      refute has_element?(view, root <> " .segmented-control--single")
      assert [_, _ | _] = elem(offered["tax-years"], 0)

      for {role, choice, scope} <- [
            {"tax-years", before, {"Owner", before}},
            {"tax-holders", "Second holder", {"Second holder", before}},
            {"tax-years", last, {"Second holder", last}}
          ] do
        shown = switch(view, root)[role]
        clicked = view |> press(root, role, choice) |> switch(root)
        assert {root, clicked[role]} == {root, {elem(shown, 0), to_string(choice)}}
        assert elem(clicked["tax-holders"], 0) == elem(offered["tax-holders"], 0)

        settle(view)
        assert scope(view, root) == scope
        assert_figures.(view, root, scope)
      end
    end

    reopened = open(conn, "/")
    assert Enum.map([@budget, @statements], &scope(reopened, &1)) == [opened, opened]
  end

  # User story:
  # As the operator who keeps two budgets side by side, one per year,
  # I want each widget's switch to move that widget alone,
  # so that I can compare the two years.
  #
  # Acceptance criteria:
  # - Of two items of the kind, the year picked on the second leaves the first
  #   on the year it opened with; each prints its own scope's figures.
  test "two items of the kind keep their own switches", %{conn: conn} do
    %{last: last, before: before} = world!()
    dashboard!("Steuern", stacked([{"tax_budget", "row"}, {"tax_budget", "row"}]))
    view = open(conn, "/")
    press(view, @budget <> "-2", "tax-years", before)
    settle(view)

    for {root, year} <- [{@budget, last}, {@budget <> "-2", before}] do
      assert {root, scope(view, root)} == {root, {"Owner", year}}
      assert_budget(view, root, {"Owner", year})
    end
  end

  # The statement figures the paper prints as negatives: the loss pots, the
  # allowance's and the taxes' consumption (ADR-0031 §2), each a magnitude
  # in the route.
  @negative_on_paper ~w(loss_pot_equities loss_pot_other loss_carryforward_prior_years
                        allowance_used capital_gains_tax_withheld
                        solidarity_surcharge_withheld church_tax_withheld)

  defp on_paper(field, value) do
    value = Decimal.new(value)

    if field in @negative_on_paper and Decimal.positive?(value),
      do: Format.money(Decimal.negate(value)),
      else: Format.money(value)
  end

  # The name the list gives each money field of the route.
  @named %{
    "taxable_income" => "Taxable investment income",
    "allowance_granted" => "Allowance granted",
    "allowance_used" => "Allowance used",
    "loss_pot_equities" => "Losses, equities",
    "loss_pot_other" => "Losses, other",
    "loss_carryforward_prior_years" => "Loss carry-forward",
    "withholding_tax_pot" => "Foreign withholding pot",
    "withholding_tax_credited" => "Withholding tax credited",
    "capital_gains_tax_withheld" => "Capital-gains tax withheld",
    "solidarity_surcharge_withheld" => "Solidarity surcharge withheld",
    "church_tax_withheld" => "Church tax withheld"
  }

  # Every statement of the route for the scope is an entry, in its order. The
  # entry prints every money field a statement holds under its own name, and
  # every figure it prints is the route's: each field, the institution's budget
  # and the date.
  defp assert_statements(page, root, {holder, year}) do
    route = api_data("/api/v1/tax/statement_snapshots", %{holder: holder, tax_year: year})
    prefix = if root == @statements, do: "dashboard-tax-statements-", else: ""
    ids = page |> document() |> Floki.attribute(root <> " tr[data-role='entry']", "id")
    assert ids == for(statement <- route, do: "#{prefix}tax-statement-#{statement["id"]}")

    for {{name, figures}, statement} <- Enum.zip(entries(page, root), route) do
      assert name == statement["institution"]
      assert figures["As of"] == Format.date(Date.from_iso8601!(statement["as_of"]))
      assert Map.keys(@named) -- @money_fields == [] and @money_fields -- Map.keys(@named) == []

      for field <- @money_fields do
        assert {field, figures[@named[field] <> " EUR"]} ==
                 {field, on_paper(field, statement[field])}
      end

      assert figures["Tax-free trim budget EUR"] == money(statement["tax_free_trim_budget"])
    end

    route
  end

  # User story:
  # As the operator who keeps the tab „Steuern“ as a dashboard,
  # I want the recorded statements of a taxpayer and a year as a widget,
  # with its links to the forms on the page,
  # so that I read what each bank stated on my dashboard, each figure
  # the API's, and reach the form that records or corrects one.
  #
  # Acceptance criteria:
  # - Each statement prints every money field it holds, each figure GET
  #   /api/v1/tax/statement_snapshots' for the same taxpayer and year, with
  #   the sign the paper prints; the page draws its list with the widget's
  #   component.
  # - „Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen →“
  #   lead to /tax?form=statement and /tax?form=order for the widget's
  #   taxpayer and year, the foot's „Abrechnungen bearbeiten →“ to /tax
  #   for them, and follow the switch; the foot names both.
  # - A switch on this widget moves its list, not the budget beside it.
  test "each statement is the route's, and the links open the forms for its scope", %{conn: conn} do
    %{last: last, before: before} = world!()
    dashboard!("Steuern", stacked([{"tax_statements", "row"}, {"tax_budget", "row"}]))
    view = open(conn, "/")

    assert scope(view, @statements) == {"Owner", last}
    assert [_newest, full] = assert_statements(view, @statements, {"Owner", last})
    amounts = Enum.map(@money_fields, &Decimal.new(full[&1]))
    assert Enum.all?(amounts, &Decimal.positive?/1) and Enum.uniq(amounts) == amounts
    assert_statements(open(conn, "/tax"), "#tax-statements", {"Owner", last})

    links = fn ->
      for link <- view |> document() |> Floki.find(@statements <> " a"),
          into: %{},
          do: {text(link), link |> Floki.attribute("href") |> hd()}
    end

    address = fn query, year ->
      "/tax?" <> URI.encode_query(query ++ [holder: "Owner", year: year])
    end

    for year <- [last, before] do
      press(view, @statements, "tax-years", year)
      settle(view)

      assert links.() == %{
               "Record a statement →" => address.([form: "statement"], year),
               "Record an allowance order →" => address.([form: "order"], year),
               "Edit statements →" => address.([], year)
             }

      assert text(view, @statements <> " [data-role='widget-scope']") ==
               "Tax year #{year} · Owner"
    end

    assert text(view, @statements <> " [data-role='widget-foot'] a") == "Edit statements →"
    assert scope(view, @budget) == {"Owner", last}
  end
end
