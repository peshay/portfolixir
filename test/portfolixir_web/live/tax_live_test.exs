defmodule PortfolixirWeb.TaxLiveTest do
  # The Tax page: the budget and its notes, the recorded statements and the two
  # forms. A form an address opens stands in tax_form_address_test.exs, the rule
  # behind a finding in consistency_test.exs. Names and figures are invented; the
  # banks are this file's own, so that no other test waits for its rows.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4, statement!: 4]
  import Portfolixir.WorldFixtures, only: [base_world: 0, book_cash!: 4, day: 1]

  import PortfolixirWeb.PageHelpers,
    only: [
      attribute: 3,
      classes: 2,
      document: 1,
      entries: 2,
      free_paragraphs: 1,
      minus: 1,
      node!: 2,
      open: 2,
      text: 1,
      text: 2,
      text: 3,
      texts: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Tax
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.TaxLive

  @page "/tax?holder=Owner&year=2025"

  # A statement whose withheld taxes agree with its other figures: a quarter of
  # the 11,000.00 above the allowance less the 200.00 credited is 2,550.00.
  @statement %{
    taxable_income: "12000.00",
    allowance_granted: "1000.00",
    allowance_used: "1000.00",
    loss_pot_equities: "2500.00",
    withholding_tax_credited: "200.00",
    capital_gains_tax_withheld: "2550.00",
    solidarity_surcharge_withheld: "140.25"
  }

  defp record!(changes \\ %{}, holder \\ "Owner", as_of \\ ~D[2025-12-31]),
    do: statement!(holder, "Harbour Bank", as_of, Map.merge(@statement, changes))

  # What a form posts, sent as its button sends it.
  defp send_form(view, form, fields) do
    view |> form("#tax-#{form}-form", %{form => fields}) |> render_submit()
  end

  # A row's menu opened, and one of its actions pressed.
  defp open_menu(view, row), do: view |> element("#tax-row-kebab-#{row}") |> render_click()

  defp press_in_menu(view, action),
    do: view |> element("[role='menu'] button[phx-click='#{action}']") |> render_click()

  # User story:
  # As the operator with a broker's statement in hand,
  # I want to type in its figures as printed and read the tax-free budget off
  # them,
  # so that recording a statement is a two-minute job once a year.
  #
  # Acceptance criteria:
  # - A figure is stored as a magnitude; one left empty is not on the statement
  #   and counts as zero. The statement is the operator's own.
  # - The list prints it with the paper's sign: a loss pot, the allowance used
  #   and the taxes withheld read negative, the income does not.
  # - The budget is both loss pots and what is left of the allowance, with the
  #   date and the bank it rests on.
  test "a recorded statement is listed and carries the budget", %{conn: conn} do
    view = open(conn, @page)

    send_form(view, "statement", %{
      "institution" => "Harbour Bank",
      "as_of" => "2025-12-31",
      "taxable_income" => "12000.00",
      "allowance_granted" => "1000.00",
      "allowance_used" => "1000.00",
      "loss_pot_equities" => "2500.00",
      "loss_pot_other" => "",
      "withholding_tax_credited" => "200.00",
      "capital_gains_tax_withheld" => "2550.00",
      "solidarity_surcharge_withheld" => "140.25"
    })

    assert [stored] = Tax.list_snapshots(holder: "Owner", tax_year: 2025)
    assert digits(stored.taxable_income) == "12000"
    assert digits(stored.loss_pot_equities) == "2500"
    assert digits(stored.loss_pot_other) == "0"
    assert stored.author == :operator

    page = document(view)
    assert has_element?(view, "#tax-statement-#{stored.id}")
    assert [{"Harbour Bank", figures}] = entries(page, "#tax-statements")

    for {name, figure} <- [
          {"Taxable investment income", "12,000.00"},
          {"Allowance used", minus("-1,000.00")},
          {"Losses, equities", minus("-2,500.00")},
          {"Losses, other", "0.00"},
          {"Withholding tax credited", "200.00"},
          {"Capital-gains tax withheld", minus("-2,550.00")},
          {"Solidarity surcharge withheld", minus("-140.25")}
        ] do
      assert {name, figures[name <> " EUR"]} == {name, figure}
    end

    assert text(page, "[data-role='budget-value']") == "2,500.00 EUR"

    assert text(page, "[data-role='budget-basis']") ==
             "Allowance 1,000.00 of 1,000.00 used · as of 2025-12-31 · Harbour Bank"
  end

  # User story:
  # As the operator before the first statement,
  # I want the page to say that none is recorded and why it asks for one,
  # so that an empty budget is not read as a budget of zero.
  #
  # Acceptance criteria:
  # - The budget and the list each say that no statement is recorded.
  # - That the pots are typed in, not computed from the bookings, and that this
  #   is no tax advice stands behind the composition's ⓘ, not on the page.
  test "without a statement the budget and the list say that none is recorded", %{conn: conn} do
    page = conn |> open("/tax") |> document()

    assert text(page, "[data-role='budget-basis']") == "No statement recorded for this year."

    assert text(page, "[data-role='statements-empty']") ==
             "No statement recorded for this taxpayer and year."

    assert free_paragraphs(page) == ["budget-basis", "statements-empty"]

    info = node!(page, "[data-role='budget-composition'] details[data-role='budget-info']")
    assert text(info, "summary") == "ⓘ"

    assert text(info, "[role='tooltip']") =~
             "never computed from the ledger. Not for want of FIFO"

    assert text(info, "[role='tooltip']") =~ "This is not tax advice."
  end

  # User story:
  # As the operator whose budget rests on incomplete or doubtful statements,
  # I want each doubt named where the figure stands, with the press that settles
  # it,
  # so that I trust no budget a missing statement or a mistyped figure has bent.
  #
  # Acceptance criteria:
  # - The budget's attention notes say that its statement is old and which bank
  #   of an allowance order has no statement.
  # - A statement whose taxes do not match its other figures is stored, and an
  #   attention note per figure says the fact and the remedy.
  # - Every note clamps under an id of its own; its button stands in its
  #   actions, below the cut: a new statement opens the closed statement form, a
  #   check opens the statement for correction.
  # - The page states facts and does not address the reader.
  test "the notes say what is wrong with the budget and hold its remedy", %{conn: conn} do
    record!(%{capital_gains_tax_withheld: "2000.00"})
    allowance_order!("Owner", "Harbour Savings", 2025, "500.00")
    age = Date.diff(Clock.today(), ~D[2025-12-31])

    view = open(conn, @page)
    page = document(view)
    notes = Floki.find(page, "#tax-budget .data-note, #tax-statements .data-note")

    assert for(
             note <- notes,
             do:
               {attribute(note, ".data-note", "data-role"), text(note, ".data-note__text"),
                texts(note, ".data-note__actions button")}
           ) == [
             {"budget-stale", "Stale — the statement is #{age} days old.",
              ["Record a new statement"]},
             {"budget-incomplete",
              "Incomplete: no statement recorded for Harbour Savings. The total covers the " <>
                "listed institutions only.", []},
             {"statement-finding",
              "Withheld capital-gains tax 2,000.00 against 2,550.00 reconstructed from the " <>
                "statement — gap 550.00. Re-check the figure against the statement.",
              ["Check against the statement"]},
             {"statement-finding",
              "Solidarity surcharge 140.25 against 110.00 expected — gap 30.25. Re-check the " <>
                "figure against the statement.", ["Check against the statement"]}
           ]

    for note <- notes do
      assert ["data-note--attention", "data-note--clamped"] -- classes(note, ".data-note") == []
    end

    ids = Enum.map(notes, &attribute(&1, ".data-note", "id"))
    assert Enum.uniq(ids) == ids and nil not in ids

    refute text(page) =~ ~r/\byou\b/i

    for {note, opened, bank} <- [
          {"tax-budget-stale", "Record a statement", nil},
          {List.last(ids), "Correct statement", "Harbour Bank"}
        ] do
      assert has_element?(view, "#tax-statement-panel[hidden]"), note
      view |> element("##{note} .data-note__actions button") |> render_click()
      refute has_element?(view, "#tax-statement-panel[hidden]"), note
      assert text(view, "button[aria-controls='tax-statement-panel']") == opened, note
      assert attribute(view, "input[name='statement[institution]']", "value") == bank, note
      view |> element("#tax-statement-form button", "Cancel") |> render_click()
    end
  end

  # User story:
  # As a local portfolio maintainer reading the tax page,
  # I want the staleness warning to be a function of activity, not only of
  # the calendar,
  # so that a fresh statement is not permanently flagged as noise while a
  # statement invalidated by yesterday's dividend is flagged immediately.
  #
  # Acceptance criteria:
  # - A recent statement with no tax-relevant booking since its date shows no
  #   warning; with one after its date the warning names the booking.
  test "the staleness warning reacts to activity, not the mere passage of a day", %{conn: conn} do
    statement = record!(%{}, "Owner", day(-5))
    scope = "/tax?holder=Owner&year=#{statement.tax_year}"

    view = open(conn, scope)
    refute has_element?(view, "[data-role='budget-stale']")

    book_cash!(base_world(), "interest", "10.00", day(-2))

    # The switch's option of the present scope patches to it, which reads anew.
    render_patch(view, scope)

    assert text(view, "[data-role='budget-stale'] .data-note__text") ==
             "Stale — 1 tax-relevant booking since the statement date consumes pots or allowance."
  end

  # User story:
  # As the operator whose statement was refused,
  # I want the note to name the field in my words and the form to keep what I
  # typed,
  # so that I correct the one field instead of typing the statement again.
  #
  # Acceptance criteria:
  # - The problem note reads "<label>: <message>" in the page's language, the
  #   label being the field's own on the form; the field carries aria-invalid and
  #   points at the note.
  # - The form shows what was posted, not its defaults, and nothing is stored.
  # - A figure typed with the paper's minus is refused in the same way; the page
  #   never drops the sign and stores the rest.
  # - A correction is refused the same way and leaves the statement as it was.
  test "a refused statement names its field, keeps what was typed and stores nothing", %{
    conn: conn
  } do
    typed = %{
      "institution" => "Harbour Bank",
      "as_of" => "2025-12-31",
      "taxable_income" => "1234.56",
      "loss_pot_equities" => "250",
      "note" => "Synthetic note"
    }

    input = fn field -> "#tax-statement-form input[name='statement[#{field}]']" end

    for {reader, words} <- [
          {conn, "Taxpayer: must not contain control characters or line breaks"},
          {german(conn),
           "Steuerpflichtige Person: darf keine Steuerzeichen und keine Zeilenumbrüche enthalten"}
        ] do
      view = open(reader, @page)
      send_form(view, "statement", Map.put(typed, "holder", "Guest\u0000"))
      page = document(view)

      assert text(page, "#tax-form-error .data-note__body") == words
      assert attribute(page, input.("holder"), "aria-invalid") == "true", words
      assert attribute(page, input.("holder"), "aria-describedby") == "tax-form-error", words
      assert attribute(page, input.("holder"), "value") =~ "Guest", words

      assert Map.new(typed, fn {field, _} -> {field, attribute(page, input.(field), "value")} end) ==
               typed
    end

    view = open(conn, @page)
    send_form(view, "statement", %{typed | "loss_pot_equities" => "-2500.00"})

    assert text(view, "#tax-form-error .data-note__body") ==
             "Loss pot, equities: is recorded as a positive magnitude — enter the amount " <>
               "without its sign"

    assert attribute(view, input.("loss_pot_equities"), "value") == "-2500.00"
    assert Tax.list_snapshots() == []

    {:ok, stored} = Tax.fetch_snapshot(record!().id)
    view = open(conn, @page)
    open_menu(view, "statement-#{stored.id}")
    press_in_menu(view, "edit_statement")

    # The browser's own required check lets a space through.
    send_form(view, "statement", %{"institution" => " "})
    assert text(view, "#tax-form-error .data-note__body") == "Institution: can't be blank"
    assert Tax.fetch_snapshot(stored.id) == {:ok, stored}
  end

  test "every field a statement can be refused on is named by its label, not by its raw key" do
    # Set by the system, never read from the form.
    set = [:id, :source, :author, :corrected_by, :inserted_at, :updated_at]
    fields = StatementSnapshot.__schema__(:fields) -- set

    assert length(fields) > length(StatementSnapshot.money_fields())
    assert Enum.filter(fields, &(TaxLive.form_error_label(&1) == to_string(&1))) == []
  end

  # User story:
  # As the operator who mistyped a statement,
  # I want to correct or delete it from its row's menu,
  # so that no button that deletes stands on the page for a press by mistake.
  #
  # Acceptance criteria:
  # - The opened entry ends in one button, which opens the menu with "Correct"
  #   and "Delete"; deleting asks first.
  # - The correction opens with the stored figures and stores what was changed.
  test "a recorded statement is corrected and deleted from its row's menu", %{conn: conn} do
    statement = record!()
    row = "statement-#{statement.id}"
    view = open(conn, @page)

    buttons = view |> document() |> Floki.find("#tax-#{row} .entries__detail button")
    assert Enum.map(buttons, &attribute(&1, "button", "id")) == ["tax-row-kebab-#{row}"]

    refute has_element?(view, "[role='menu']")
    open_menu(view, row)
    assert texts(view, "[role='menu'] button") == ["Correct", "Delete"]

    assert attribute(view, "[role='menu'] button[phx-click='delete_statement']", "data-confirm") ==
             "Delete this recorded statement?"

    press_in_menu(view, "edit_statement")
    assert attribute(view, "input[name='statement[loss_pot_equities]']", "value") == "2500"
    send_form(view, "statement", %{"loss_pot_equities" => "3000.00", "note" => "page 4"})

    {:ok, corrected} = Tax.fetch_snapshot(statement.id)
    assert digits(corrected.loss_pot_equities) == "3000"
    assert digits(corrected.taxable_income) == "12000"
    assert corrected.note == "page 4"
    assert corrected.corrected_by == :operator

    open_menu(view, row)
    press_in_menu(view, "delete_statement")
    assert Tax.list_snapshots(holder: "Owner", tax_year: 2025) == []
    assert has_element?(view, "[data-role='statements-empty']")
  end

  # User story:
  # As the operator correcting a statement that another tab, the API or the
  # agent deleted meanwhile,
  # I want to be told the statement is gone,
  # so that my corrections do not vanish without a word.
  #
  # Acceptance criteria:
  # - Saving a correction of a statement deleted since the form opened keeps
  #   the statement panel open with a problem note naming the gone statement.
  # - Recording an allowance order whose stored order is deleted while it is
  #   replaced shows a problem note naming the gone order.
  test "a statement or an order deleted meanwhile is named as gone", %{conn: conn} do
    statement = record!()
    view = open(conn, @page)

    open_menu(view, "statement-#{statement.id}")
    press_in_menu(view, "edit_statement")
    {:ok, _} = Tax.delete_snapshot(Actor.owner_ui(), statement.id)
    send_form(view, "statement", %{"loss_pot_equities" => "3000.00"})

    assert text(view, "#tax-form-error") =~ "This statement no longer exists"
    refute has_element?(view, "#tax-statement-panel[hidden]")

    order = allowance_order!("Owner", "Harbour Bank", 2025, "800.00")

    with_order_deleted_after_its_read(view.pid, order, fn ->
      send_form(view, "order", %{"institution" => "Harbour Bank", "amount_granted" => "1000.00"})
    end)

    assert text(view, "#tax-order-panel .data-note") =~ "This allowance order no longer exists"
  end

  # Another writer deletes the order right after the page's write read it,
  # in the page's own process, as a concurrent delete would commit between
  # the read and the write's lock.
  defp with_order_deleted_after_its_read(pid, order, fun) do
    handler = "tax-order-race-#{System.unique_integer([:positive])}"

    :ok =
      :telemetry.attach(
        handler,
        [:portfolixir, :repo, :query],
        fn _event, _measurements, %{query: query}, _config ->
          if self() == pid and query =~ ~r/FROM "allowance_orders"/ and
               not (query =~ "FOR") and Process.get(:order_deleted) == nil do
            Process.put(:order_deleted, true)
            {:ok, _} = Tax.delete_allowance_order(Actor.owner_ui(), order.id)
          end
        end,
        nil
      )

    try do
      fun.()
    after
      :telemetry.detach(handler)
    end
  end

  # User story:
  # As the operator who told a bank how much of the allowance to apply,
  # I want to record that order and to take it back from its row's menu,
  # so that the page compares what I ordered with what the bank applied.
  test "a configured allowance order can be recorded and removed", %{conn: conn} do
    view = open(conn, @page)
    send_form(view, "order", %{"institution" => "Harbour Bank", "amount_granted" => "1000.00"})

    assert [order] = Tax.list_allowance_orders(holder: "Owner", tax_year: 2025)
    assert {digits(order.amount_granted), order.author} == {"1000", :operator}
    assert text(view, "#tax-order-#{order.id}") == "Harbour Bank 1,000.00"

    open_menu(view, "order-#{order.id}")
    press_in_menu(view, "delete_allowance_order")
    assert Tax.list_allowance_orders(holder: "Owner", tax_year: 2025) == []
    refute has_element?(view, "#tax-order-#{order.id}")
  end

  # User story:
  # As the operator opening a mangled link to the Tax page,
  # I want the page I would get without a taxpayer in the address,
  # so that a text no statement can carry ends no page.
  #
  # Acceptance criteria:
  # - A `holder` the text rule refuses (a NUL, another control character, more
  #   than 255 characters) reads as absent: the page opens for the default
  #   taxpayer, over HTTP and in the same page after a patch to that address.
  test "a taxpayer no statement can carry opens the page's default", %{conn: conn} do
    record!(%{}, "Guest")
    family = "/tax?holder=Family&year=2025"
    view = open(conn, family)

    for holder <- ["a%00b", "a%01b", String.duplicate("a", 256)] do
      address = "/tax?holder=#{holder}&year=2025"
      assert conn |> get(address) |> html_response(200) |> active_holder() == "Guest"

      assert view |> render_patch(family) |> active_holder() == "Family"
      assert view |> render_patch(address) |> active_holder() == "Guest"
    end
  end

  defp active_holder(html), do: text(html, "[data-role='tax-holders'] [aria-current='true']")

  # User story:
  # As a local portfolio maintainer reading the Tax page,
  # I want the budget as a fill level with its composition beside it and the
  # entry forms behind a disclosure,
  # so that the page answers "how much can be sold tax-free" first and asks
  # for input only on demand.
  #
  # Acceptance criteria:
  # - Taxpayer and year are segmented controls; the budget renders as a
  #   meter (track, fill, remaining amount, basis line, no threshold
  #   colouring) with the composition beside it, which names each part of the
  #   budget: both loss pots and the allowance that is left (ADR-0031,
  #   amendment of 2026-12-24).
  # - A taxpayer the address spells in another case is one entry of the switch,
  #   in the address's spelling and current.
  # - Both forms are closed disclosures; the orders list sits behind a
  #   disclosure carrying its purpose line.
  # - What stands free on the page is the basis line of the budget and of each
  #   statement: no paragraph explains the page.
  test "the budget is a meter with its composition beside it and the scope is segmented", %{
    conn: conn
  } do
    record!(%{allowance_used: "640.00", loss_pot_other: "300.00"})
    record!(%{}, "Partner", ~D[2024-12-31])

    view = open(conn, @page)
    page = document(view)

    # The selected option of each switch is the current one.
    assert texts(page, "[data-role='tax-holders'] a") == ["Owner", "Partner"]
    assert text(page, "[data-role='tax-holders'] a[aria-current='true']") == "Owner"
    assert text(page, "[data-role='tax-years'] a[aria-current='true']") == "2025"

    respelled = conn |> open("/tax?holder=OWNER&year=2025") |> document()
    assert texts(respelled, "[data-role='tax-holders'] a") == ["OWNER", "Partner"]
    assert text(respelled, "[data-role='tax-holders'] a[aria-current='true']") == "OWNER"

    # 640 of 1,000 used; what is left, 2,500 + 300 + 360, is the value.
    meter = node!(page, "[data-role='budget-meter']")
    assert attribute(meter, ".budget-meter__fill", "style") == "width: 64%"
    assert text(meter, "[data-role='budget-value']") == "3,160.00 EUR"

    assert text(meter, "[data-role='budget-basis']") ==
             "Allowance 640.00 of 1,000.00 used · as of 2025-12-31 · Harbour Bank"

    composition = texts(page, "[data-role='budget-composition'] dl > div")

    assert Enum.take(composition, 4) == [
             "Loss pot, equities 2,500.00",
             "Loss pot, other 300.00",
             "Remaining allowance 360.00",
             "Trim budget 3,160.00"
           ]

    assert free_paragraphs(page) == ["budget-basis"]

    # Switching the taxpayer patches the scope.
    view |> element("[data-role='tax-holders'] a", "Partner") |> render_click()
    assert_patch(view, "/tax?holder=Partner&year=2025")
    assert text(view, "[data-role='budget-basis']") == "No statement recorded for this year."
  end

  # User story (ADR-0031, amendment of 2026-12-24):
  # As a local portfolio maintainer sizing a sale by the budget,
  # I want the page to say why the general loss pot counts and how sure that
  # rule is,
  # so that I can check it before I rely on the figure.
  #
  # Acceptance criteria:
  # - The composition's ⓘ names section 20(6) EStG, and that the rule was
  #   read in commentaries and no tax adviser confirmed it, in both languages.
  test "the composition's ⓘ says why both loss pots count and how sure that is", %{conn: conn} do
    record!(%{loss_pot_other: "300.00"})

    for {reader, said} <- [
          {conn,
           ["section 20(6) EStG", "read in commentaries", "not confirmed by a tax adviser"]},
          {german(conn),
           [
             "§ 20 Abs. 6 EStG",
             "in Kommentaren nachgelesen",
             "nicht von einer Steuerberatung bestätigt"
           ]}
        ] do
      tip = reader |> open(@page) |> text("[data-role='budget-info'] [role='tooltip']")
      assert Enum.reject(said, &(tip =~ &1)) == []
    end
  end

  test "both forms are closed disclosures and the orders sit behind one with their purpose", %{
    conn: conn
  } do
    record!()
    allowance_order!("Owner", "Harbour Bank", 2025, "1000.00")

    view = open(conn, @page)

    for form <- ["statement", "order"] do
      button = "button[aria-controls='tax-#{form}-panel']"

      assert has_element?(view, "#tax-#{form}-panel[hidden]"), form
      assert attribute(view, button, "aria-expanded") == "false", form
      view |> element(button) |> render_click()
      refute has_element?(view, "#tax-#{form}-panel[hidden]"), form
      assert attribute(view, button, "aria-expanded") == "true", form
    end

    page = document(view)

    # The sign convention is field help on the amounts, not a paragraph.
    assert text(page, "#tax-statement-form #tax-amount-help") =~ "Amounts without their sign"

    amounts = Floki.find(page, ".tax-form__amounts input")
    assert amounts != []

    assert Enum.uniq(for amount <- amounts, do: attribute(amount, "input", "aria-describedby")) ==
             ["tax-amount-help"]

    orders = node!(page, "details[data-role='orders']")
    assert text(orders, "summary") == "Configured allowance orders · Harbour Bank 1,000.00"
    assert text(orders, "p") =~ "What was instructed per institution"
  end

  # User story:
  # As a local portfolio maintainer using a screen reader,
  # I want a statement's or an allowance order's actions button to announce
  # whether its menu is open,
  # so that I hear "collapsed" or "expanded" instead of nothing at all.
  #
  # Acceptance criteria:
  # - Both row kebabs render `aria-expanded="false"` closed and `"true"` open,
  #   never a valueless attribute and never no attribute at all.
  test "the statement and order row kebabs render aria-expanded as a string in both states",
       %{conn: conn} do
    statement = record!()
    order = allowance_order!("Owner", "Harbour Bank", 2025, "1000.00")
    view = open(conn, @page)

    for row <- ["statement-#{statement.id}", "order-#{order.id}"] do
      assert attribute(view, "#tax-row-kebab-#{row}", "aria-expanded") == "false"
      open_menu(view, row)
      assert attribute(view, "#tax-row-kebab-#{row}", "aria-expanded") == "true"
    end
  end

  # User story:
  # As the operator whose agent records statements and allowance orders too,
  # I want the page to mark what the agent wrote,
  # so that I know which part of the budget rests on the agent's figures and take
  # no instruction of the agent's for mine.
  #
  # Acceptance criteria:
  # - The source of a statement the agent recorded ends with its mark.
  # - The budget's basis line marks each institution whose counted statement the
  #   agent recorded or corrected last, the mark joined to the name by a no-break
  #   space.
  # - An order the agent put is marked in the list and in the closed summary.
  # - What the operator wrote carries no mark.
  # - The summary's text, the orders and the mark included, is one element beside
  #   the chevron, so that the flex summary lays it out as one item.
  # How the mark in the order list lies and what colour it has is measured in
  # test/browser/tax_layout_test.exs.
  test "what the agent recorded, corrected or ordered carries its mark", %{conn: conn} do
    agent = Actor.api_token_rw("mcp")
    scope = %{holder: "Owner", institution: "Harbour Savings", tax_year: 2025}

    record!()
    {:ok, recorded} = Tax.create_snapshot(agent, Map.put(scope, :as_of, ~D[2025-12-31]))
    mine = statement!("Owner", "Harbour Trust", ~D[2025-12-31], %{})
    {:ok, _corrected} = Tax.update_snapshot(agent, mine, %{taxable_income: "10"})

    my_order = allowance_order!("Owner", "Harbour Bank", 2025, "600")
    {:ok, order} = Tax.put_allowance_order(agent, Map.put(scope, :amount_granted, "400"))

    view = open(conn, @page)
    page = document(view)

    assert text(page, "#tax-statement-#{recorded.id} .figure-facts") =~ "Recorded by: Agent"

    assert text(page, "[data-role='budget-basis']", sep: "") ==
             "Allowance 1,000.00 of 1,000.00 used · as of 2025-12-31 · Harbour Bank, " <>
               "Harbour Savings\u00A0(Statement by: Agent), Harbour Trust\u00A0(Statement by: Agent)"

    {"summary", _attrs, children} = node!(page, "[data-role=orders] > summary")

    # The chevron and one text element, and no bare text beside them.
    assert [{"svg", _, _}, {"span", _, _} = summary] =
             Enum.reject(children, &(is_binary(&1) and String.trim(&1) == ""))

    assert text(summary, sep: "") ==
             "Configured allowance orders · Harbour Bank 600.00 · " <>
               "Harbour Savings 400.00\u00A0(Allowance order by: Agent)"

    assert text(page, "#tax-order-#{my_order.id}") == "Harbour Bank 600.00"

    assert text(page, "#tax-order-#{order.id}") ==
             "Harbour Savings · Allowance order by: Agent 400.00"
  end
end
