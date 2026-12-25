defmodule PortfolixirWeb.DecimalInputsLiveTest do
  # A figure typed into a form and read back from it in the page's language,
  # once for each form that takes one. Which spelling is which figure is
  # decimal_input_test; which figure of a settlement follows which is
  # settlement_form_test. Every name and figure is synthetic: 1 EUR = 1.10
  # USD on the booking day.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2]
  import Portfolixir.StoredRows, only: [store_booking!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 0,
      create_security!: 1,
      cross_trade!: 3,
      deposit!: 3,
      policy_rule!: 4,
      put_quote!: 3,
      put_rate!: 3
    ]

  import PortfolixirWeb.BookingDrawer,
    only: [
      cancel: 1,
      change: 3,
      choices: 2,
      edit: 2,
      fields: 1,
      input: 2,
      record: 1,
      save: 1,
      save: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.PolicyRules
  alias Portfolixir.Tax

  # A day of this file's own: a rate is one row per currency and day.
  @day ~D[2024-06-13]

  @ambiguous "ist mehrdeutig: ohne Tausendertrennzeichen eingeben"

  # User story (#869):
  # As the operator booking a trade across two currencies on a German page,
  # I want the prefilled settlement amount and rate to read like the figures
  # I type,
  # so that one form does not carry two ways of writing a number.
  #
  # Acceptance criteria:
  # - The amount and the rate the form works out take the page's separator; a
  #   typed amount stays as typed.
  test "the settlement the form works out reads in the page's language", %{conn: conn} do
    put_rate!("USD", @day, "1.10")
    world = base_world()
    usd = create_security!(currency: "USD")

    for {conn, prefilled, derived} <- [
          {german(conn), {"1818,18", "0,909091"}, {"1800", "0,9"}},
          {conn, {"1818.18", "0.909091"}, {"1800", "0.9"}}
        ] do
      view = conn |> open("/transactions") |> record()

      for {field, value} <- trade(world, usd, "10", "200"), do: change(view, field, value)
      assert settlement(view) == prefilled

      change(view, :settlement_amount, "1800")
      assert settlement(view) == derived
    end
  end

  # User story (#869):
  # As the operator correcting a stored booking on a German page,
  # I want its figures to open with a decimal comma,
  # so that the edit reads like the drawer I booked it in.
  #
  # Acceptance criteria:
  # - The digits are the stored ones, only the separator is swapped.
  # - Saved unchanged, the booking is the same.
  test "a booking's edit opens in the page's language and saves what it showed",
       %{conn: conn} do
    figures = [quantity: "40", price: "45.6", fees: "1.5", date: @day]
    buy = buy!(base_world(), create_security!(), figures)
    before = Ledger.get_transaction(buy.id)

    view = conn |> german() |> open("/transactions") |> edit(buy)
    assert Enum.map([:quantity, :price, :fees], &input(view, &1)) == ["40", "45,6", "1,5"]

    save(view)
    refute has_element?(view, "#booking-drawer")
    assert %{Ledger.get_transaction(buy.id) | updated_at: before.updated_at} == before
  end

  # User story (#869):
  # As the operator correcting a stored trade across two currencies,
  # I want its settlement amount to open in the form the drawer works it out
  # in,
  # so that the field does not switch from "1664,4" to "1664,40" the moment I
  # type a rate.
  #
  # Acceptance criteria:
  # - A stored amount opens with at least two places and keeps any further
  #   ones; one a changed quantity or a typed rate gives has two (a quantity
  #   moves it since ADR-0053's third amendment, #1698).
  # - Saved unchanged, the booking keeps its settlement amount.
  test "an edited settlement amount keeps one form", %{conn: conn} do
    world = base_world()
    usd = create_security!(currency: "USD")

    [short, long] =
      for settled <- ["1664.4", "1664.4035"] do
        amounts = [quantity: "40", price: "45.5", settled: settled, gross: settled]
        cross_trade!(world, usd, [date: @day] ++ amounts)
      end

    view = conn |> german() |> open("/transactions") |> edit(short)
    assert input(view, :settlement_amount) == "1664,40"

    change(view, :quantity, "41")
    assert input(view, :settlement_amount) == "1706,01"

    view |> change(:quantity, "40") |> change(:settlement_fx_rate, "0,9")
    assert input(view, :settlement_amount) == "1638,00"

    view |> cancel() |> edit(short) |> save()
    refute has_element?(view, "#booking-drawer")
    assert_decimal(Ledger.get_transaction(short.id).settlement_amount, "1664.4")

    edit(view, long)
    assert input(view, :settlement_amount) == "1664,4035"
  end

  # User story (#869):
  # As the operator typing a figure,
  # I want a figure that reads two ways to be refused and named on its field,
  # so that "1.664" on a German page is never stored as 1.664 when I meant
  # 1664, nor "1,250" on an English page the other way round.
  #
  # Acceptance criteria:
  # - Nothing is booked; the field carries the reason in the page's language
  #   and is marked invalid; every figure stays as typed.
  test "a figure that reads two ways is refused on its field", %{conn: conn} do
    world = base_world()
    fund = create_security!()

    for {conn, field, typed, reason} <- [
          {german(conn), :quantity, [quantity: "1.664", price: "45,60"], @ambiguous},
          {conn, :fees, [quantity: "10", fees: "1,250"],
           "is ambiguous: enter it without a thousands separator"}
        ] do
      view = conn |> open("/transactions") |> record()
      save(view, trade(world, fund, "10", "200") |> Keyword.merge(typed))

      assert text(view, "#tx-error-#{field}") == reason
      assert attribute(view, "[name='transaction[#{field}]']", "aria-invalid") == "true"
      for {name, figure} <- typed, do: assert(input(view, name) == figure)
    end

    assert Ledger.count_transactions() == 0
  end

  # User story (#869, #1052, #1371):
  # As the operator typing a figure into the booking drawer on a German page,
  # I want "1.250" refused in whichever field I type it, for every kind,
  # so that no field books a figure a thousand times too small.
  #
  # Acceptance criteria:
  # - For every kind the drawer offers, a trade across two currencies and a
  #   correction included, each field that takes a figure names the reason
  #   and stores nothing.
  test "no figure field of the drawer takes a figure that reads two ways", %{conn: conn} do
    put_rate!("USD", @day, "1.10")
    world = base_world()
    fund = create_security!()
    dollars = create_security!(currency: "USD")
    deposit = deposit!(world, "100", @day)

    buy_with_its_cash =
      store_booking!(world, fund, %{
        type: "buy",
        date: @day,
        quantity: Decimal.new("10"),
        price: Decimal.new("20"),
        fees: Decimal.new("0"),
        currency_code: "EUR",
        gross_amount: Decimal.new("200")
      })

    stored = Ledger.list_transactions()

    view = conn |> german() |> open("/transactions")
    kinds = for {kind, _label} <- view |> record() |> choices(:type), do: kind

    drawers =
      for(kind <- kinds, do: {kind, &booking(&1, world, kind, fund)}) ++
        for(kind <- ["buy", "sell"], do: {kind <> " in USD", &booking(&1, world, kind, dollars)}) ++
        for(kept <- [buy_with_its_cash, deposit], do: {"a stored " <> kept.type, &edit(&1, kept)})

    refused =
      Enum.flat_map(drawers, fn {drawer, open_drawer} ->
        view |> cancel() |> open_drawer.()
        figures = figures(view)

        for {field, _figure} <- figures do
          save(view, Keyword.replace!(figures, field, "1.250"))
          assert text(view, "#tx-error-#{field}") == @ambiguous, "#{drawer}: #{field}"
          assert Ledger.list_transactions() == stored, "#{drawer}: #{field}"
          {drawer, field}
        end
      end)

    # Every drawer was reached, and with them the fields that only some show.
    names = &Enum.uniq(for {name, _} <- &1, do: name)
    assert names.(refused) == names.(drawers)
    assert {"a stored buy", :gross_amount} in refused
    assert {"dividend", :taxes} in refused

    for field <- [:settlement_amount, :settlement_fx_rate],
        do: assert({"buy in USD", field} in refused)
  end

  # User story (#869):
  # As the operator whose booking was refused for another reason,
  # I want the figures I typed to come back exactly as I typed them,
  # so that a refusal does not rewrite "2,5" into "2.5" behind my back.
  test "a refused booking keeps the figures as typed", %{conn: conn} do
    trade = trade(base_world(), create_security!(), "2,5", "")
    view = conn |> german() |> open("/transactions") |> record() |> save(trade ++ [fees: "0,99"])

    assert Ledger.count_transactions() == 0
    assert has_element?(view, "#tx-error-price")
    assert {input(view, :quantity), input(view, :fees)} == {"2,5", "0,99"}
  end

  # User story (#869):
  # As the operator whose fee was refused,
  # I want the costs section to open and to say why,
  # so that the refusal does not hide behind a closed fold.
  # That it stays open while the fee is typed again is the browser's
  # (test/browser/transactions_page_test.exs).
  test "a refused fee opens the costs and names the reason there", %{conn: conn} do
    trade = trade(base_world(), create_security!(), "10", "200")
    view = conn |> german() |> open("/transactions") |> record()
    refute has_element?(view, "details#transaction-costs[open]")

    save(view, trade ++ [fees: "1.664"])
    assert has_element?(view, "details#transaction-costs[open] #tx-error-fees")
  end

  # User story (#869; UX-DR13):
  # As the operator changing a rule's line on a German page,
  # I want the line to open as "7,5", as the sentence below it writes it, to
  # accept "12,5", and a refused figure tied to its field,
  # so that the dialog shows one number one way, and a screen reader tells me
  # which field to correct and why.
  #
  # Acceptance criteria:
  # - A grouped line, from or to is refused on its field, which is marked
  #   invalid and names its message, an alert; no version is stored.
  # - "12,5" stores a version with 12.5.
  test "a rule's line reads and saves in the page's language", %{conn: conn} do
    rule = capped_at("7.5")
    english = open_rule(conn, rule)
    view = conn |> german() |> open_rule(rule)
    line = "#policy-rule-form input[name='rule[threshold]']"
    assert Enum.map([english, view], &attribute(&1, line, "value")) == ["7.5", "7,5"]

    submit_rule(view, threshold: "1.000")
    assert_refused(view, "#policy-rule-form", "rule[threshold]", "rule-error-threshold")

    change_rule(view, kind: "band")
    submit_rule(view, lower: "1.000", upper: "2.500")
    assert_refused(view, "#policy-rule-form", "rule[lower]", "rule-error-lower")
    assert_refused(view, "#policy-rule-form", "rule[upper]", "rule-error-upper")
    assert [_only] = PolicyRules.get_rule(rule.id).versions

    change_rule(view, kind: "cap")
    submit_rule(view, threshold: "12,5")
    refute has_element?(view, "dialog#policy-rule-dialog")
    assert_decimal(List.last(PolicyRules.get_rule(rule.id).versions).threshold, "12.5")
  end

  # User story (#869):
  # As the operator copying a German tax statement into the app,
  # I want its figures accepted as printed, "12000,00" and "140,25", and a
  # statement I correct to open with them,
  # so that the Tax page does not refuse the decimal comma the rest of the
  # app accepts.
  #
  # Acceptance criteria:
  # - The statement and the allowance order store the typed figures; a
  #   correction opens with them, trailing zeros dropped.
  # - A grouped figure is refused and nothing is stored.
  test "the tax forms read and show figures in the page's language", %{conn: conn} do
    view = conn |> german() |> open("/tax?holder=Owner&year=2025")

    typed = %{taxable_income: "12000,00", solidarity_surcharge_withheld: "140,25"}
    bank = %{institution: "Beispielbank", as_of: "2025-12-31"}
    view |> form("#tax-statement-form", statement: Map.merge(bank, typed)) |> render_submit()

    assert [statement] = Tax.list_snapshots(holder: "Owner", tax_year: 2025)
    assert_decimal(statement.taxable_income, "12000")
    assert_decimal(statement.solidarity_surcharge_withheld, "140.25")

    render_click(view, "edit_statement", %{"id" => to_string(statement.id)})
    field = &"#tax-statement-form input[name='statement[#{&1}]']"
    assert attribute(view, field.("taxable_income"), "value") == "12000"
    assert attribute(view, field.("solidarity_surcharge_withheld"), "value") == "140,25"

    order = &%{institution: "Beispielbank", amount_granted: &1}
    refused = view |> form("#tax-order-form", order: order.("1.000")) |> render_submit()
    assert refused =~ "ist mehrdeutig"
    assert Tax.list_allowance_orders(holder: "Owner", tax_year: 2025) == []

    view |> form("#tax-order-form", order: order.("801,50")) |> render_submit()
    assert [stored] = Tax.list_allowance_orders(holder: "Owner", tax_year: 2025)
    assert_decimal(stored.amount_granted, "801.50")
  end

  # User story (#869; UX-DR13):
  # As the operator setting a cash balance on a German page,
  # I want the field's example and my figure to use the decimal comma, and a
  # refusal tied to the field it is about,
  # so that the balance I read off the bank's page goes in as printed, and I
  # hear which field to correct.
  #
  # Acceptance criteria:
  # - The placeholder reads "4250,00"; "1250,50" sets a balance of 1250.50.
  # - A grouped amount is refused on the amount, a day that does not exist on
  #   the date, each alone; both set nothing.
  test "the balance dialog reads and shows figures in the page's language", %{conn: conn} do
    %{portfolio: portfolio, cash: cash} = base_world()
    view = conn |> german() |> open("/portfolios")
    view |> element("#set-balance-#{cash.id}") |> render_click()

    dialog = "#balance-dialog"
    set = &(view |> form("#{dialog} form", balance: %{date: &1, amount: &2}) |> render_submit())
    assert attribute(view, "#{dialog} input[name='balance[amount]']", "placeholder") == "4250,00"

    assert set.("2026-04-01", "1.250") =~ @ambiguous
    assert_refused(view, dialog, "balance[amount]", "balance-error")
    refute has_element?(view, "#{dialog} input[name='balance[date]'][aria-invalid]")

    set.("2026-02-30", "10")
    assert_refused(view, dialog, "balance[date]", "balance-error")
    refute has_element?(view, "#{dialog} input[name='balance[amount]'][aria-invalid]")
    assert Ledger.count_transactions() == 0

    set.("2026-04-01", "1250,50")
    refute has_element?(view, dialog)
    assert_decimal(Ledger.cash_balances(portfolio_id: portfolio.id)[cash.id], "1250.50")
  end

  # A trade's fields in the order the operator fills them in, the security
  # last: with it the form works the settlement out.
  defp trade(world, security, quantity, price) do
    [
      date: @day,
      securities_account_id: world.depot.id,
      quantity: quantity,
      price: price,
      security_id: security.id
    ]
  end

  # A new booking of `kind`, its fields filled in, the security last.
  defp booking(view, world, kind, security) do
    view |> record() |> change(:type, kind)
    fields = fields(view)

    for {field, value} <- [
          date: @day,
          securities_account_id: world.depot.id,
          cash_account_id: world.cash.id,
          quantity: "10",
          price: "200",
          gross_amount: "100",
          security_id: security.id
        ],
        to_string(field) in fields,
        do: change(view, field, value)
  end

  # The fields of the drawer that take a figure, each with what it holds.
  defp figures(view) do
    for name <-
          view |> document() |> Floki.attribute("#transaction-form [inputmode=decimal]", "name") do
      field = name |> String.trim_leading("transaction[") |> String.trim_trailing("]")
      field = String.to_existing_atom(field)
      {field, input(view, field) || ""}
    end
  end

  defp settlement(view), do: {input(view, :settlement_amount), input(view, :settlement_fx_rate)}

  # A rule that caps a held security at `threshold` percent of the portfolio.
  defp capped_at(threshold) do
    [bought, since] = Enum.map([-5, -3], &Date.add(Clock.today(), &1))
    world = base_world()
    timber = create_security!(name: "Nordic Timber Holdings AB", asset_class: "equity")
    buy!(world, timber, quantity: "10", price: "124", date: bought)
    put_quote!(timber, bought, "124")

    cap = %{
      subject_type: "security",
      security_id: timber.id,
      measure: "weight",
      kind: "cap",
      threshold: threshold,
      severity: "hard",
      valid_from: since
    }

    policy_rule!(world, "Einzeltitel begrenzen", cap, today: since)
  end

  defp open_rule(conn, rule) do
    view = open(conn, "/risk")
    view |> element("#policy-findings button[phx-value-id='#{rule.id}']") |> render_click()
    view
  end

  defp change_rule(view, fields),
    do: view |> form("#policy-rule-form", rule: Map.new(fields)) |> render_change()

  defp submit_rule(view, fields),
    do: view |> form("#policy-rule-form", rule: Map.new(fields)) |> render_submit()

  # The field `name` is marked invalid and names its message, an alert.
  defp assert_refused(view, form, name, message) do
    field = "#{form} input[name='#{name}']"
    assert attribute(view, field, "aria-invalid") == "true", name
    assert attribute(view, field, "aria-describedby") == message, name
    assert attribute(view, "#{form} ##{message}", "role") == "alert", name
  end
end
