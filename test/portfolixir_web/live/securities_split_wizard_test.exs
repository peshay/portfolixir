defmodule PortfolixirWeb.SecuritiesSplitWizardTest do
  # "Record split" on a security's page: the wizard over
  # `Portfolixir.Ledger.Splits`, and from it the delete of a split booked
  # wrongly (ADR-0028; #912, board ux-design-2026-10-02/02-booking-delete).
  # Which warnings a split earns is ledger/splits_test.exs. Every name, figure
  # and date is synthetic; dates are relative to today.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3, split!: 3]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, click: 2, click: 3, document: 1, open: 2, text: 2, text: 3, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  @wizard "#split-wizard-dialog"
  @book "#split-wizard-form button[type='submit']"

  # A security ten shares of which were bought 40 days ago, and the day its
  # split is recorded for.
  setup do
    world = world!("Wizard")
    security = create_security!(name: "Kestrel Robotik SE", ticker: "KRS", asset_class: "equity")
    buy!(world, security, quantity: "10", price: "100", date: ago(40))
    %{world: world, security: security, day: ago(10)}
  end

  defp world!(name),
    do: base_world(name: "#{name} World", cash_name: "#{name} Cash", depot_name: "#{name} Depot")

  defp ago(days), do: Date.add(Clock.today(), -days)

  defp open_wizard(conn, security) do
    view = open(conn, "/securities/#{security.id}")
    click(view, "#detail-record-split")
    view
  end

  defp fill(view, {new, old}, date) do
    form(view, "#split-wizard-form",
      split: %{ratio_numerator: new, ratio_denominator: old, date: Date.to_iso8601(date)}
    )
  end

  defp preview(view, ratio, date), do: view |> fill(ratio, date) |> render_change()
  defp book(view, ratio, date), do: view |> fill(ratio, date) |> render_submit()

  # The preview's rows: portfolio, quantity before, after and today.
  defp previewed(view) do
    for row <- view |> document() |> Floki.find("#split-wizard-preview tbody tr"),
        do: texts(row, "td")
  end

  defp warnings(view),
    do:
      view
      |> document()
      |> Floki.attribute("#split-wizard-warnings [role='alert']", "data-warning")

  # User story (ADR-0028 §1, UX-DR9, issue #591; #646):
  # As a local portfolio maintainer working in the UI,
  # I want a "Record split" control on the security's page that opens an
  # accessible guided dialog,
  # so that I can book a split without knowing how the ledger stores it.
  #
  # Acceptance criteria:
  # - The dialog is a native <dialog> named by its title and opened by the
  #   ModalDialog hook, which routes Esc to the same event as Close.
  # - Focus lands on the first field; the date field takes an ISO date.
  # - Book says that it is busy while the split is booked.
  # - Close removes the dialog.
  test "Record split opens a guided dialog that Close removes", %{conn: conn} = ctx do
    view = open_wizard(conn, ctx.security)

    dialog = "dialog#{@wizard}[phx-hook='ModalDialog'][data-close-event='close']"
    assert text(view, "##{attribute(view, dialog, "aria-labelledby")}") == "Record split"

    fields = ~w(ratio_numerator ratio_denominator date)
    assert has_element?(view, "input[name='split[ratio_numerator]'][phx-mounted]")
    assert has_element?(view, "input[name='split[date]'][pattern]")

    assert view |> document() |> Floki.attribute("#split-wizard-form input", "name") ==
             Enum.map(fields, &"split[#{&1}]")

    assert attribute(view, @book, "phx-disable-with") == "Booking…"

    click(view, "#{@wizard} button[aria-label='Close']")
    refute has_element?(view, @wizard)
  end

  # User story (E17 closing-act review, findings 8 and 10; the name: board
  # ux-review-2026-10-03/03-gamma-surface-repairs, G7):
  # As a German-locale user recording a split for a security whose name ends
  # in an abbreviation ("… Namens-Aktien o.N."),
  # I want the wizard's sentences, labels and dates to read as German,
  # so that nothing reads "o.N..", a column of closes is not named after the
  # close button, and a date reads as on the page behind it.
  #
  # Acceptance criteria:
  # - The name is quoted, in <bdi>, and the first sentence goes on after it.
  # - The closes' column says "Schlusskurs", the close button "Schließen".
  # - The refusal of a booked split writes its date as DD.MM.YYYY.
  test "the German wizard reads as German", %{conn: conn, world: world, day: day} do
    name = "Nordwind Industrie AG Namens-Aktien o.N."
    security = create_security!(name: name, ticker: "NWI", asset_class: "equity")
    buy!(world, security, quantity: "10", price: "100", date: ago(40))
    put_quote!(security, Date.add(day, -2), "100")
    put_quote!(security, Date.add(day, 1), "50")

    view = conn |> german() |> open_wizard(security)

    assert text(view, "#{@wizard} .dialog-help", sep: "") ==
             "Aktiensplit für „#{name}“, das Verhältnis als neue:alte Aktien — 2:1 verdoppelt " <>
               "die Anzahl, 1:10 ist ein Reverse-Split."

    assert text(view, "#{@wizard} .dialog-help bdi") == name

    preview(view, {2, 1}, day)
    assert texts(view, "#split-wizard-quotes th") == ["Datum", "Schlusskurs", "Quelle"]
    assert has_element?(view, "#{@wizard} .modal-head button[aria-label='Schließen']")

    split!(security, day, {2, 1})
    book(view, {2, 1}, day)
    refusal = text(view, "#split-wizard-error")
    assert refusal =~ "am #{Calendar.strftime(day, "%d.%m.%Y")} "
    refute refusal =~ Date.to_iso8601(day)
  end

  # User story (ADR-0028 §1 to §3, issue #591; docs/handbook/interface.md):
  # As a local portfolio maintainer entering a split,
  # I want a live preview of what it does in each portfolio, in the page's
  # number format and with every doubt about the price basis,
  # so that I see the effect before I confirm, and it reads as the same
  # holding does on the page behind the dialog.
  #
  # Acceptance criteria:
  # - A row per portfolio: the quantity before and after the day, and the
  #   position of today, which holds what was bought since.
  # - 1,234.5 shares under a 1:8 reverse split read "154.3125" after: the
  #   preview is never rounded to a display scale.
  # - With no quotes around the day the preview says that they are missing.
  test "the preview shows each portfolio's quantities, unrounded, in both languages",
       %{conn: conn, world: world, security: security, day: day} do
    second = world!("Second")
    buy!(world, security, quantity: "1224.5", price: "10", date: ago(30))
    buy!(world, security, quantity: "2", price: "10", date: ago(5))
    buy!(second, security, quantity: "4", price: "10", date: ago(30))

    english = open_wizard(conn, security)
    preview(english, {1, 8}, day)

    assert previewed(english) == [
             ["Wizard World", "1,234.5", "154.3125", "156.3125"],
             ["Second World", "4", "0.5", "0.5"]
           ]

    assert warnings(english) == ["insufficient_quotes_to_verify_basis"]

    german = conn |> german() |> open_wizard(security)
    preview(german, {1, 8}, day)

    assert previewed(german) == [
             ["Wizard World", "1.234,5", "154,3125", "156,3125"],
             ["Second World", "4", "0,5", "0,5"]
           ]
  end

  # User story (ADR-0028 §2 misclassification guard, issues #590/#591):
  # As a maintainer booking a split against stored manual quotes,
  # I want the preview to show the stored closes around the day and to warn
  # when they contradict their price basis,
  # so that no silent double adjustment can happen.
  #
  # Acceptance criteria:
  # - Closes that do not move across the day of a 2:1 split, entered by hand
  #   and so taken as raw, contradict it; the warning names the setting that
  #   treats quotes as raw.
  # - The closes stand in the dialog.
  test "closes that contradict the split are shown and warned about",
       %{conn: conn, security: security, day: day} do
    put_quote!(security, Date.add(day, -1), "100")
    put_quote!(security, Date.add(day, 1), "100")

    view = open_wizard(conn, security)
    preview(view, {2, 1}, day)

    assert warnings(view) == ["quote_basis_contradiction"]
    assert text(view, "#split-wizard-warnings") =~ ~s("Treat synced quotes as raw")

    for back <- [-1, 1] do
      date = day |> Date.add(back) |> Date.to_iso8601()
      assert [date, "100.00 EUR", "Manual"] in closes(view), date
    end
  end

  defp closes(view) do
    for row <- view |> document() |> Floki.find("#split-wizard-quotes tbody tr"),
        do: texts(row, "td")
  end

  # User story (ADR-0028 §1, issue #591):
  # As a local portfolio maintainer confirming the previewed split,
  # I want the confirmation to book exactly one ledger event,
  # so that the wizard stays a view over `Splits.book_split/2`, never a
  # second write path.
  #
  # Acceptance criteria:
  # - One `split` row for the portfolio, its ratio in lowest terms (4:2 is
  #   2:1); the holding is scaled.
  # - The dialog closes and the page says what was booked.
  test "Book writes one split in lowest terms and scales the holding",
       %{conn: conn, world: world, security: security, day: day} do
    view = open_wizard(conn, security)
    preview(view, {4, 2}, day)
    book(view, {4, 2}, day)

    assert [split] = Splits.booked_on(security.id, day)
    assert split.portfolio_id == world.portfolio.id
    assert {split.split_ratio_numerator, split.split_ratio_denominator} == {2, 1}

    assert [holding] = Ledger.holdings_for_security(security.id)
    assert Decimal.equal?(holding.quantity, Decimal.new("20"))

    refute has_element?(view, @wizard)
    assert text(view, "#securities-action-result-status") =~ "Split booked for one portfolio."
  end

  # User story (ADR-0028 §1, issue #591; the bound: E25 S4, G12):
  # As a maintainer who mistyped the ratio,
  # I want a ratio that means nothing, or that with the splits already booked
  # scales the security past its bound, refused in the dialog,
  # so that it stays usable and nothing is booked.
  test "a ratio that cannot be booked is refused in the dialog", %{conn: conn, day: day} = ctx do
    split!(ctx.security, ago(20), {1_000_000_000, 1})
    view = open_wizard(conn, ctx.security)

    for {name, ratio, refusal} <- [
          {"one to one", {3, 3},
           "The ratio must change the share count — a 1:1 split does nothing."},
          {"past the bound with the booked one", {10_000, 1},
           "This ratio, together with the splits already booked for this security, would scale it " <>
             "by more than 10^12."}
        ] do
      preview(view, ratio, day)
      assert text(view, "#split-wizard-error") == refusal, "#{name}, on the preview"

      book(view, ratio, day)
      assert text(view, "#split-wizard-error") == refusal, "#{name}, on Book"
      assert Splits.booked_on(ctx.security.id, day) == [], name
    end
  end

  # User story (ADR-0028 §1 write idempotency, issue #591; #912, H2-A, A8):
  # As a maintainer retrying a booking that already exists, or one whose day
  # took another ratio meanwhile,
  # I want the refusal to name the booked event and to lead to deleting it,
  # so that a retried timeout never compounds a split and "delete that event
  # first" is never a dead end.
  test "a second split on a booked day is refused, naming the first and the way to delete it",
       %{conn: conn, security: security, day: day} do
    [booked] = split!(security, day, {2, 1})

    recorded =
      "on #{Date.to_iso8601(day)}: transaction ##{booked.id} records ratio 2:1 for portfolio " <>
        ~s("Wizard World". Delete that event first if it is wrong.)

    for {name, ratio, refusal} <- [
          {"the same ratio", {2, 1}, "A split for this security is already booked "},
          {"another ratio", {3, 1}, "A split with a different ratio is already booked "}
        ] do
      view = open_wizard(conn, security)
      book(view, ratio, day)
      assert text(view, "#split-wizard-error > span:first-child") == refusal <> recorded, name

      click(view, "#split-wizard-error button.link-button", "Delete the booked split…")
      refute has_element?(view, @wizard), name
      assert text(view, "dialog#booking-delete-dialog h2") == "Delete split", name
    end

    assert [%{id: id}] = Splits.booked_on(security.id, day)
    assert id == booked.id
  end

  # User story (#1066, board 08 J8, variant A; UX-DR7; the review of U6):
  # As the operator whose "Record split" warns that another ratio is booked on
  # the day,
  # I want the preview to show no quantity the refusal will never let happen,
  # and the warning and the cell to say why,
  # so that I do not read two figures from two worlds as the split's effect,
  # and a screen reader does not read a bare dash.
  #
  # Acceptance criteria:
  # - Under the conflict the quantities after the split and today are a muted
  #   dash hidden from assistive technology, beside a visually hidden reason;
  #   the quantity before keeps its figure.
  # - The same ratio on that day and another ratio on another day conflict
  #   with nothing the refusal is about: every figure stands.
  test "a preview shows no quantity a conflict never lets happen",
       %{conn: conn, security: security, day: day} do
    split!(security, day, {1, 2})
    figures = "#split-wizard-preview td[data-role^='qty-']"
    dash = "#split-wizard-preview td.split-na"

    for {conn, warning, reason} <- [
          {conn,
           "(1:2). Booking is refused while it stands, and the preview shows no quantity after it.",
           "no quantity after: a different ratio is booked on this day"},
          {german(conn),
           "(1:2). Die Buchung wird abgelehnt, solange er steht, und die Vorschau zeigt keine " <>
             "Stückzahl danach.",
           "keine Stückzahl danach: an diesem Tag ist ein anderes Verhältnis gebucht"}
        ] do
      view = open_wizard(conn, security)
      preview(view, {4, 1}, day)

      assert text(view, "[data-warning='conflicting_split_ratio'] > span:first-child") =~ warning
      assert texts(view, figures) == ["10" | List.duplicate("— " <> reason, 2)]
      assert texts(view, "#{dash} [aria-hidden='true']") == ["—", "—"]
      assert texts(view, "#{dash} .visually-hidden") == [reason, reason]
    end

    for {name, ratio, date, quantities} <- [
          {"the ratio booked on that day", {1, 2}, day, ["10", "5", "5"]},
          {"another ratio on another day", {4, 1}, Date.add(day, -5), ["10", "40", "20"]}
        ] do
      view = open_wizard(conn, security)
      preview(view, ratio, date)
      assert texts(view, figures) == quantities, name
      refute has_element?(view, dash), name
    end
  end

  # User story (E17 UX review, findings 1 and 2):
  # As a local portfolio maintainer previewing a split that the ledger would
  # refuse, or that would skip a portfolio,
  # I want Book disabled with a title naming what is in the way, and the row
  # that would be skipped marked,
  # so that I never submit a booking that can only fail and can tell which
  # portfolios would get a new row.
  #
  # Acceptance criteria:
  # - A skipped row is muted and says why; Book's title names the blocker.
  # - A day before the first booking also warns that an imported history may
  #   already hold the split (ADR-0028 §1).
  # - A split that can be booked enables Book again, without a title.
  test "a preview that cannot be booked marks the row and says why Book is off",
       %{conn: conn, security: security, day: day} do
    split!(security, day, {2, 1})
    late = create_security!(name: "Late Co", ticker: "LATE", asset_class: "equity")
    buy!(world!("Late"), late, quantity: "10", price: "100", date: ago(5))

    booked_day = open_wizard(conn, security)
    before_the_buy = open_wizard(conn, late)
    unverified = "insufficient_quotes_to_verify_basis"

    for {name, view, ratio, date, warned, flags, blocker} <- [
          {"another ratio on a booked day", booked_day, {3, 1}, day,
           ["conflicting_split_ratio", unverified], [],
           "a split with a different ratio is already booked on this date."},
          {"the same ratio on a booked day", booked_day, {2, 1}, day,
           ["already_booked", unverified], ["already booked"],
           "this split is already booked for every positioned portfolio."},
          {"a day before the position", before_the_buy, {2, 1}, day,
           ["effective_date_before_history", "no_position_at_effective_date", unverified],
           ["no position at date"], "no portfolio holds a position at the effective date."}
        ] do
      preview(view, ratio, date)
      assert Enum.sort(warnings(view)) == Enum.sort(warned), name

      assert texts(view, "#split-wizard-preview tr.is-retired [data-role='row-flag']") == flags,
             name

      assert has_element?(view, "#{@book}[disabled]"), name
      assert attribute(view, @book, "title") == "Booking is blocked: " <> blocker, name
    end

    preview(booked_day, {3, 1}, ago(5))
    refute has_element?(booked_day, "#split-wizard-preview .is-retired")
    refute has_element?(booked_day, "#{@book}[disabled]")
    assert attribute(booked_day, @book, "title") == nil
  end

  # User story (U1, #912; H2-A, A8):
  # As the operator whose corrected split ratio "Record split" refuses
  # because the wrong one is booked on that day,
  # I want the warning to name the booked ratio and lead to deleting it,
  # so that I correct the split where I noticed it, without the agent.
  #
  # Acceptance criteria:
  # - The warning names the booked ratio, says that booking is refused while
  #   it stands, and carries "Delete the booked split…".
  # - That link closes the wizard and opens the split's delete dialog on the
  #   security's page; its confirm deletes the split and says so in the
  #   page's result, and "Record split" then books the corrected ratio.
  test "a wrong split is deleted from the wizard and booked anew",
       %{conn: conn, security: security, day: day} do
    [wrong] = split!(security, day, {2, 1})
    view = open_delete(conn, security, day)

    refute has_element?(view, @wizard)
    dialog = "dialog#booking-delete-dialog[data-focus-fallback='#detail-record-split']"
    assert text(view, "#{dialog} h2") == "Delete split"

    click(view, "#booking-delete-confirm")
    refute has_element?(view, "#booking-delete-dialog")
    assert Splits.booked_on(security.id, day) == []

    assert text(view, "#securities-action-result") =~
             "Split deleted: Kestrel Robotik SE · 2:1 · #{Date.to_iso8601(day)}."

    click(view, "#detail-record-split")
    book(view, {3, 1}, day)
    assert [%{id: id, split_ratio_numerator: 3}] = Splits.booked_on(security.id, day)
    assert id != wrong.id
  end

  # User story (U1, #912; H2-A, A4 and A8; the closing act, R5):
  # As the operator deleting the booked split from "Record split" while the
  # agent extends it to another portfolio,
  # I want the confirm to delete nothing and show the split as it now is,
  # so that I never delete more than the dialog listed.
  #
  # Acceptance criteria:
  # - A row added meanwhile keeps the dialog open on the security's page
  #   with the changed-split note and the new row count; nothing is deleted.
  test "a split extended while its delete dialog was open is shown anew",
       %{conn: conn, security: security, day: day} do
    split!(security, day, {2, 1})
    view = open_delete(conn, security, day)

    buy!(world!("Other"), security, quantity: "4", price: "80", date: ago(30))
    assert [_added] = split!(security, day, {2, 1})

    click(view, "#booking-delete-confirm")

    assert has_element?(view, "dialog#booking-delete-dialog [data-role='booking-delete-changed']")
    assert text(view, "#booking-delete-subject") =~ "2 rows"
    assert length(Splits.booked_on(security.id, day)) == 2
  end

  # The delete dialog of the 2:1 split booked on `day`, opened from the
  # warning a preview of 3:1 shows; it is open, its rows read, when this returns.
  defp open_delete(conn, security, day) do
    view = open_wizard(conn, security)
    preview(view, {3, 1}, day)

    warning = "#split-wizard-warnings [data-warning='conflicting_split_ratio']"

    assert text(view, "#{warning} > span:first-child") =~
             "already booked for this security on this date (2:1). Booking is refused while it stands"

    click(view, "#{warning} button.link-button", "Delete the booked split…")

    # The wizard asks the page to open the dialog, which reads the split's rows
    # then: an answer of the page after the click has them read.
    assert has_element?(view, "#booking-delete-dialog")
    view
  end
end
