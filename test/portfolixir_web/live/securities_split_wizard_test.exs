defmodule PortfolixirWeb.SecuritiesSplitWizardTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits

  defp world_with_position do
    world = base_world(name: "Wizard World", cash_name: "Wizard Cash", depot_name: "Wizard Depot")
    security = create_security!(name: "Wizard Co", ticker: "WIZ", asset_class: "equity")
    buy!(world, security, quantity: "10", price: "100", date: Date.add(Date.utc_today(), -40))
    {world, security}
  end

  defp open_wizard(conn, security) do
    {:ok, view, _html} = live(conn, "/securities/#{security.id}")
    view |> element("#detail-record-split") |> render_click()
    view
  end

  defp wizard_change(view, numerator, denominator, date) do
    view
    |> form("#split-wizard-form", %{
      "split" => %{
        "ratio_numerator" => numerator,
        "ratio_denominator" => denominator,
        "date" => Date.to_iso8601(date)
      }
    })
    |> render_change()
  end

  defp wizard_submit(view, numerator, denominator, date) do
    view
    |> form("#split-wizard-form", %{
      "split" => %{
        "ratio_numerator" => numerator,
        "ratio_denominator" => denominator,
        "date" => Date.to_iso8601(date)
      }
    })
    |> render_submit()
  end

  defp split_transactions(security) do
    security.id
    |> Ledger.list_transactions_for_security()
    |> Enum.filter(&(&1.type == "split"))
  end

  # User story (ADR-0028 §1, UX-DR9, issue #591):
  # As a local portfolio maintainer working in the UI,
  # I want a "Record split" affordance on the security detail page that opens
  # an accessible guided dialog,
  # so that I can book a split without knowing the ledger representation.
  #
  # Acceptance criteria:
  # - The detail pane offers a "Record split" trigger.
  # - The dialog satisfies UX-DR9 as a native <dialog> opened by the
  #   ModalDialog hook (issue 646): showModal() supplies the focus trap,
  #   the implicit dialog role and Esc handling; the hook's data-close-event
  #   routes cancel back to the component.
  # - The close button removes the dialog.
  test "the security detail offers a Record split trigger opening an accessible dialog", %{
    conn: conn
  } do
    {_world, security} = world_with_position()

    view = open_wizard(conn, security)

    assert has_element?(
             view,
             ~s(dialog#split-wizard-dialog[phx-hook="ModalDialog"][data-close-event][aria-labelledby])
           )

    assert has_element?(view, "#split-wizard-form input[name='split[ratio_numerator]']")
    assert has_element?(view, "#split-wizard-form input[name='split[ratio_denominator]']")
    assert has_element?(view, "#split-wizard-form input[name='split[date]'][pattern]")

    # Focus lands on the first field when the dialog mounts (UX-DR9).
    assert has_element?(view, "input[name='split[ratio_numerator]'][phx-mounted]")

    # The close event removes the dialog (Esc routes through the hook's
    # cancel listener, which pushes the same event).
    view |> element("#split-wizard-dialog button[aria-label='Close']") |> render_click()
    refute has_element?(view, "#split-wizard-dialog")
  end

  # User story (the closing act's finding; board
  # ux-review-2026-10-03/03-gamma-surface-repairs, G7):
  # As the operator recording a split for a security whose name ends in an
  # abbreviation ("… Namens-Aktien o.N."),
  # I want the dialog's first sentence to read cleanly,
  # so that the name's own full stop and the sentence's do not stand side
  # by side as "o.N..".
  #
  # Acceptance criteria:
  # - The name is quoted and set in <bdi>, as stored names inside a
  #   translated sentence are elsewhere, and the sentence goes on after it
  #   with a comma: "Aktiensplit für „<name>“, das Verhältnis als neue:alte
  #   Aktien — 2:1 verdoppelt die Anzahl, 1:10 ist ein Reverse-Split."
  test "the intro sentence does not put a full stop after a name ending in one", %{conn: conn} do
    world = base_world(name: "Wizard World", cash_name: "Wizard Cash", depot_name: "Wizard Depot")

    security =
      create_security!(
        name: "Nordwind Industrie AG Namens-Aktien o.N.",
        ticker: "NWI",
        asset_class: "equity"
      )

    buy!(world, security, quantity: "10", price: "100", date: Date.add(Date.utc_today(), -40))

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?locale=de")
    view |> element("#detail-record-split") |> render_click()

    help = view |> element("#split-wizard-dialog .dialog-help") |> render()
    refute help =~ "o.N.."

    text = help |> Floki.parse_fragment!() |> Floki.text() |> String.split() |> Enum.join(" ")

    assert text ==
             "Aktiensplit für „Nordwind Industrie AG Namens-Aktien o.N.“, das Verhältnis als neue:alte Aktien — 2:1 verdoppelt die Anzahl, 1:10 ist ein Reverse-Split."

    assert help =~ "<bdi>Nordwind Industrie AG Namens-Aktien o.N.</bdi>"
  end

  # User story (ADR-0028 §1 + §2, issue #591):
  # As a local portfolio maintainer entering a split,
  # I want a live preview of the per-portfolio fan-out with every warning,
  # so that I see the effect — and any basis doubt — before confirming.
  #
  # Acceptance criteria:
  # - Entering a 2:1 ratio and an effective date previews quantity before/after
  #   and the resulting current position per portfolio.
  # - With no quotes around the effective date, the preview shows the
  #   insufficient-quotes basis warning (#590 guard).
  test "entering a 2:1 ratio and date previews per-portfolio quantities and warnings", %{
    conn: conn
  } do
    {_world, security} = world_with_position()

    view = open_wizard(conn, security)
    wizard_change(view, "2", "1", Date.add(Date.utc_today(), -10))

    assert has_element?(view, "#split-wizard-preview td[data-role='qty-before']", "10")
    assert has_element?(view, "#split-wizard-preview td[data-role='qty-after']", "20")
    assert has_element?(view, "#split-wizard-preview td[data-role='qty-current']", "20")
    assert has_element?(view, "#split-wizard-preview td[data-role='portfolio']", "Wizard World")

    assert has_element?(
             view,
             "#split-wizard-warnings [data-warning='insufficient_quotes_to_verify_basis']"
           )
  end

  # User story (ADR-0028 §3, docs/handbook/interface.md):
  # As a maintainer previewing a split on a German page,
  # I want the preview's quantities in the page's number format, every digit
  # kept,
  # so that they read as the same holding does on the page behind the dialog.
  #
  # Acceptance criteria:
  # - 1,234.5 shares under a 1:8 reverse split read "1.234,5" before and
  #   "154,3125" after on a German page, "1,234.5" and "154.3125" on an
  #   English one: the preview is never rounded to a display scale.
  test "the preview's quantities read in the page's number format, unrounded", %{conn: conn} do
    world = base_world(name: "Wizard World", cash_name: "Wizard Cash", depot_name: "Wizard Depot")
    security = create_security!(name: "Wizard Co", ticker: "WIZ", asset_class: "equity")
    buy!(world, security, quantity: "1234.5", price: "10", date: Date.add(Date.utc_today(), -40))

    for {locale, before_split, after_split} <- [
          {"de", "1.234,5", "154,3125"},
          {"en", "1,234.5", "154.3125"}
        ] do
      view =
        conn
        |> PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
          "portfolixir_locale",
          locale
        )
        |> open_wizard(security)

      wizard_change(view, "1", "8", Date.add(Date.utc_today(), -10))

      figures =
        for role <- ~w(qty-before qty-after qty-current) do
          view
          |> element("#split-wizard-preview td[data-role='#{role}']")
          |> render()
          |> Floki.parse_fragment!()
          |> Floki.text()
          |> String.trim()
        end

      assert figures == [before_split, after_split, after_split]
    end
  end

  # User story (ADR-0028 §1 PP-rewritten-history guard, issue #591):
  # As a maintainer whose imported history may already be post-split,
  # I want the preview to warn when the effective date predates the earliest
  # transaction,
  # so that I do not double-apply a split PP already rewrote.
  test "an effective date before the imported history renders the history warning", %{conn: conn} do
    {_world, security} = world_with_position()

    view = open_wizard(conn, security)
    wizard_change(view, "2", "1", Date.add(Date.utc_today(), -60))

    assert has_element?(
             view,
             "#split-wizard-warnings [data-warning='effective_date_before_history']"
           )
  end

  # User story (ADR-0028 §2 misclassification guard, issues #590/#591):
  # As a maintainer booking a split against stored manual quotes,
  # I want the preview to render the stored closes around the effective date
  # and warn when they contradict their basis classification,
  # so that no PP-style silent double adjustment can happen.
  #
  # Acceptance criteria:
  # - Continuous manual (raw-classified) closes across the effective date
  #   trigger the contradiction warning, and the warning names the
  #   treat-quotes-as-raw override flag.
  # - The stored closes around the effective date are visible in the dialog.
  test "contradicting quotes around the effective date warn before confirming", %{conn: conn} do
    {_world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)
    put_quote!(security, Date.add(effective_date, -1), "100")
    put_quote!(security, Date.add(effective_date, 1), "100")

    view = open_wizard(conn, security)
    wizard_change(view, "2", "1", effective_date)

    assert has_element?(view, "#split-wizard-warnings [data-warning='quote_basis_contradiction']")

    warning =
      view
      |> element("#split-wizard-warnings [data-warning='quote_basis_contradiction']")
      |> render()

    assert warning =~ "Treat synced quotes as raw"

    quotes_html = view |> element("#split-wizard-quotes") |> render()
    assert quotes_html =~ Date.to_iso8601(Date.add(effective_date, -1))
    assert quotes_html =~ "100"
  end

  # User story (ADR-0028 §1, issue #591):
  # As a local portfolio maintainer confirming the previewed split,
  # I want the confirmation to create exactly the Story-17.2 ledger event,
  # so that the wizard stays a UI layer over `book_split/2`, never a second
  # write path.
  #
  # Acceptance criteria:
  # - Confirming books one `split` row for the positioned portfolio with the
  #   ratio normalized to lowest terms (4:2 → 2:1), like `book_split/2`.
  # - Holdings reflect the scaled quantity.
  # - The dialog closes on success.
  test "confirming books the split ledger event and refreshes holdings", %{conn: conn} do
    {world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)

    view = open_wizard(conn, security)
    wizard_change(view, "4", "2", effective_date)
    wizard_submit(view, "4", "2", effective_date)

    assert [split] = split_transactions(security)
    assert split.portfolio_id == world.portfolio.id
    assert split.date == effective_date
    assert split.split_ratio_numerator == 2
    assert split.split_ratio_denominator == 1

    assert [holding] = Ledger.holdings_for_security(security.id)
    assert Decimal.equal?(holding.quantity, Decimal.new("20"))

    refute has_element?(view, "#split-wizard-dialog")
  end

  # User story (ADR-0028 §1, issue #591):
  # As a maintainer who mistyped the ratio,
  # I want an identity ratio rejected inline,
  # so that a meaningless 1:1 split can never be booked.
  test "an identity ratio renders an inline error and books nothing", %{conn: conn} do
    {_world, security} = world_with_position()

    view = open_wizard(conn, security)
    wizard_change(view, "3", "3", Date.add(Date.utc_today(), -10))

    assert has_element?(view, "#split-wizard-error")
    assert view |> element("#split-wizard-error") |> render() =~ "1:1"

    wizard_submit(view, "3", "3", Date.add(Date.utc_today(), -10))
    assert split_transactions(security) == []
    assert has_element?(view, "#split-wizard-dialog")
  end

  # User story (E25 S4, G12):
  # As a maintainer entering a ratio that, with the splits already booked,
  # would scale the security past its bound,
  # I want the wizard to say so inline,
  # so that the dialog stays usable and nothing is booked.
  test "a ratio past the cumulative split bound renders an inline error and books nothing", %{
    conn: conn
  } do
    {_world, security} = world_with_position()

    {:ok, _} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: Date.add(Date.utc_today(), -20),
        ratio_numerator: 1_000_000_000,
        ratio_denominator: 1
      })

    view = open_wizard(conn, security)
    wizard_change(view, "10000", "1", Date.add(Date.utc_today(), -10))

    assert view |> element("#split-wizard-error") |> render() =~ "10^12"

    wizard_submit(view, "10000", "1", Date.add(Date.utc_today(), -10))
    assert length(split_transactions(security)) == 1
    assert has_element?(view, "#split-wizard-dialog")
  end

  # User story (ADR-0028 §1 write idempotency, issue #591):
  # As a maintainer retrying a booking that already exists,
  # I want the same-day duplicate rejected with a message naming the existing
  # event,
  # so that a retried timeout can never compound a multiplicative event.
  test "a same-day duplicate is rejected naming the existing event", %{conn: conn} do
    {_world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)

    {:ok, _transactions} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: effective_date,
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    view = open_wizard(conn, security)
    wizard_submit(view, "3", "1", effective_date)

    error = view |> element("#split-wizard-error") |> render()
    assert error =~ "already booked"
    assert error =~ "2:1"
    assert error =~ "Wizard World"

    assert length(split_transactions(security)) == 1
    assert has_element?(view, "#split-wizard-dialog")
  end

  # User story (E17 closing-act review, findings 8 and 10):
  # As a German-locale user working through the split wizard,
  # I want the quotes column labelled "Schlusskurs" (not the close-button's
  # "Schließen"), dates in error copy formatted for my locale, and the Book
  # button visibly busy while submitting,
  # so that the dialog copy reads correctly and double-submits are
  # discouraged.
  #
  # Acceptance criteria:
  # - The DE quotes table header says "Schlusskurs"; the close button keeps
  #   "Schließen".
  # - The Book button carries phx-disable-with.
  # - The existing-split error renders the date as DD.MM.YYYY under de.
  test "DE copy uses Schlusskurs, a localized error date and a busy Book button", %{conn: conn} do
    {_world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)
    put_quote!(security, Date.add(effective_date, -2), "100")
    put_quote!(security, Date.add(effective_date, 1), "50")

    conn =
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

    view = open_wizard(conn, security)

    assert has_element?(view, "#split-wizard-form button[type='submit'][phx-disable-with]")

    wizard_change(view, "2", "1", effective_date)
    quotes_table = view |> element("#split-wizard-quotes") |> render()
    assert quotes_table =~ "Schlusskurs"
    refute quotes_table =~ "Schließen"
    assert has_element?(view, "button[aria-label='Schließen']")

    {:ok, _transactions} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: effective_date,
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    wizard_submit(view, "2", "1", effective_date)
    error = view |> element("#split-wizard-error") |> render()
    assert error =~ Calendar.strftime(effective_date, "%d.%m.%Y")
    refute error =~ Date.to_iso8601(effective_date)
  end

  # User story (E17 UX review, finding 1):
  # As a local portfolio maintainer previewing a split the ledger is
  # guaranteed to reject,
  # I want the Book button disabled with a title naming the blocker,
  # so that I never submit a booking that can only fail.
  #
  # Acceptance criteria:
  # - A same-day preview with a conflicting ratio disables Book and the
  #   button's title names the conflicting-ratio blocker.
  # - A clean preview keeps Book enabled without a blocker title.
  test "a conflicting-ratio preview disables Book with a blocker title", %{conn: conn} do
    {_world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)

    {:ok, _transactions} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: effective_date,
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    view = open_wizard(conn, security)
    wizard_change(view, "3", "1", effective_date)

    assert has_element?(view, "#split-wizard-warnings [data-warning='conflicting_split_ratio']")
    assert has_element?(view, "#split-wizard-form button[type='submit'][disabled][title]")

    button = view |> element("#split-wizard-form button[type='submit']") |> render()
    assert button =~ "different ratio"

    # A clean preview on another date re-enables the button without a title.
    wizard_change(view, "3", "1", Date.add(Date.utc_today(), -5))
    refute has_element?(view, "#split-wizard-form button[type='submit'][disabled]")
    refute has_element?(view, "#split-wizard-form button[type='submit'][title]")
  end

  # User story (E17 UX review, finding 2):
  # As a maintainer re-opening the wizard on an already-booked split,
  # I want the preview rows that booking would skip visibly marked,
  # so that I can tell which portfolios would actually get a new row.
  #
  # Acceptance criteria:
  # - The already-booked portfolio row is muted and labelled "already booked".
  # - With every row skipped the Book button is disabled with a blocker title.
  test "an already-booked preview row is muted and labelled", %{conn: conn} do
    {_world, security} = world_with_position()
    effective_date = Date.add(Date.utc_today(), -10)

    {:ok, _transactions} =
      Splits.book_split(Actor.owner_ui(), %{
        security_id: security.id,
        date: effective_date,
        ratio_numerator: 2,
        ratio_denominator: 1
      })

    view = open_wizard(conn, security)
    wizard_change(view, "2", "1", effective_date)

    assert has_element?(view, "#split-wizard-preview [data-role='row-flag']", "already booked")
    assert has_element?(view, "#split-wizard-preview tr.is-retired")
    assert has_element?(view, "#split-wizard-form button[type='submit'][disabled][title]")
  end

  # User story (E17 UX review, findings 1 and 2):
  # As a maintainer whose only position was opened after the effective date,
  # I want the unbookable row marked and the doomed booking blocked,
  # so that the preview and the booking outcome never diverge silently.
  #
  # Acceptance criteria:
  # - The row of a portfolio positioned only after the effective date is
  #   muted and labelled "no position at date".
  # - The Book button is disabled with a title naming the blocker.
  test "a portfolio positioned only after the date is marked and Book disabled", %{conn: conn} do
    world = base_world(name: "Late World", cash_name: "Late Cash", depot_name: "Late Depot")
    security = create_security!(name: "Late Co", ticker: "LATE", asset_class: "equity")
    buy!(world, security, quantity: "10", price: "100", date: Date.add(Date.utc_today(), -5))

    view = open_wizard(conn, security)
    wizard_change(view, "2", "1", Date.add(Date.utc_today(), -10))

    assert has_element?(
             view,
             "#split-wizard-warnings [data-warning='no_position_at_effective_date']"
           )

    assert has_element?(
             view,
             "#split-wizard-preview [data-role='row-flag']",
             "no position at date"
           )

    assert has_element?(view, "#split-wizard-preview tr.is-retired")
    assert has_element?(view, "#split-wizard-form button[type='submit'][disabled][title]")
  end
end
