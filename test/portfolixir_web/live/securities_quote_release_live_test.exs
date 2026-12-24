defmodule PortfolixirWeb.SecuritiesQuoteReleaseLiveTest do
  # T-9's human view (Sprint 17 V2; board
  # ux-design-2026-10-01/03-quote-release, pick G3-A): a data note on the
  # security's Quotes tab counts its manual quotes over the whole history, and
  # its remedy "Release…" opens a range dialog whose confirm runs the journaled
  # release (Portfolixir.Catalog.Quotes.release_manual/4). Every name, close
  # and date is synthetic; dates are relative to the host's calendar day.
  use PortfolixirWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [wait_until: 1]

  import Portfolixir.WorldFixtures,
    only: [create_security!: 1, merge_security!: 3, put_quote!: 3]

  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quote, as: SecurityQuote
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Fake
  alias Portfolixir.Clock
  alias Portfolixir.Journal.Entry
  alias Portfolixir.Repo

  # A provider that answers every security with a close on each of the six
  # to four days before today — the days the setup pins by hand among them.
  # A module, not the per-process Fake: the sync runs in a Task the test's
  # process dictionary does not reach.
  defmodule ClosingAdapter do
    @moduledoc false
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :closing

    @impl true
    def fetch(_security, _opts) do
      today = Portfolixir.Clock.today()
      {:ok, Enum.map(-6..-4, &%{date: Date.add(today, &1), close: "101.00"})}
    end
  end

  setup do
    today = Clock.today()
    day = &Date.add(today, &1)

    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Meridian Global Equity ETF",
        currency_code: "EUR",
        asset_class: "etf",
        provider: "portfolio_performance"
      })

    # Provider closes on the last ten days; two of them pinned by hand, and an
    # older stretch of manual closes three years back, outside the chart's
    # one-year range.
    {:ok, _} =
      Quotes.upsert_many(
        security.id,
        Enum.map(-10..-1, &%{date: day.(&1), close: "100.00", source: "portfolio_performance"})
      )

    {:ok, _} =
      Quotes.upsert_authored(Actor.api_token_rw("synthetic"), security.id, [
        %{"date" => Date.to_iso8601(day.(-1100)), "close" => "80.00"},
        %{"date" => Date.to_iso8601(day.(-1099)), "close" => "80.50"},
        %{"date" => Date.to_iso8601(day.(-5)), "close" => "104.00"},
        %{"date" => Date.to_iso8601(day.(-4)), "close" => "104.20"}
      ])

    # A displayed date reads the page's language (Sprint 19 U3, board 05):
    # `de` for the note, the chips and the result; `iso` for the fields.
    %{
      security: security,
      day: day,
      iso: &Date.to_iso8601(day.(&1)),
      de: &PortfolixirWeb.Format.date(day.(&1), "de")
    }
  end

  # Who fetches the security's quotes; nobody does in the configuration.
  defp adapter!(adapter) do
    config = Application.get_env(:portfolixir, QuoteSync, [])
    adapters = %{"portfolio_performance" => adapter}
    Application.put_env(:portfolixir, QuoteSync, Keyword.put(config, :adapter_for, adapters))
    on_exit(fn -> Application.put_env(:portfolixir, QuoteSync, config) end)
  end

  defp quotes_tab(conn, security),
    do: conn |> german() |> open("/securities/#{security.id}?tab=quotes")

  # What a node reads as: its inline parts joined as they stand, so a date
  # and the full stop after it stay together.
  defp said(view, selector), do: text(view, selector, sep: "")

  defp click(view, selector, label \\ nil),
    do: view |> element(selector, label) |> render_click()

  defp manual_dates(security) do
    SecurityQuote
    |> where([q], q.security_id == ^security.id and q.source == "manual")
    |> order_by([q], asc: q.date)
    |> select([q], q.date)
    |> Repo.all()
  end

  # User story:
  # As the operator reading a security's quotes,
  # I want the Quotes tab to say how many of its stored quotes are manual,
  # over the whole history and not only the chart's range, and to release
  # them through a dialog titled with the security, its range prefilled, the
  # stretches as chips, what happens in one sentence and a confirm that names
  # how many,
  # so that I know a pinned close exists before I wonder why the sync left
  # it, and confirm a range I can read (pick G3-A ①–⑥).
  #
  # Acceptance criteria:
  # - A note above the table counts every stored manual quote, from the first
  #   to the last; it clamps and carries "Freigeben…" as its remedy below the
  #   cut.
  # - "Freigeben…" opens a native dialog "Manuelle Kurse freigeben — <name>".
  # - Von/Bis are ISO text fields prefilled with the first and last manual
  #   date; one chip per stretch ("<from> – <to> · n") plus "Alle · N", the
  #   chip matching the pair pressed.
  # - The consequence sentence: removed, journaled with their closes,
  #   provider quotes stay, the next sync fills the days, until then none.
  # - The confirm is .button-danger "4 manuelle Kurse freigeben"; a chip
  #   fills the pair and the confirm follows it.
  test "the note counts the manual quotes, its remedy opens the release prefilled", ctx do
    adapter!(Fake)
    view = quotes_tab(ctx.conn, ctx.security)

    note = "#detail-tab-panel-quotes [data-role='manual-quotes-note'].data-note--clamped"

    assert said(view, note) =~
             "4 manuelle Kurse in der gespeicherten Historie, vom #{ctx.de.(-1100)} bis #{ctx.de.(-4)}. Ein manueller Kurs hat Vorrang"

    release = "#{note} .data-note__actions [data-role='release-manual-quotes']"
    assert said(view, release) == "Freigeben…"
    click(view, release)

    dialog = "dialog#quote-release-dialog"

    assert said(view, "#{dialog} .modal-head h2") ==
             "Manuelle Kurse freigeben — Meridian Global Equity ETF"

    assert range(view) == {ctx.iso.(-1100), ctx.iso.(-4)}

    older = "#{ctx.de.(-1100)} – #{ctx.de.(-1099)} · 2"
    newer = "#{ctx.de.(-5)} – #{ctx.de.(-4)} · 2"
    assert chips(view) == [{"Alle · 4", "true"}, {older, "false"}, {newer, "false"}]

    assert said(view, "#{dialog} [data-role='release-consequence']") ==
             "Die manuellen Schlusskurse im Zeitraum werden entfernt und mit ihren Werten im Journal festgehalten; Kurse des Anbieters im Zeitraum bleiben, wie sie sind. Die nächste Kursaktualisierung speichert für die freigegebenen Tage den Schlusskurs des Anbieters, bis dahin haben sie keinen Kurs."

    refute has_element?(view, "#{dialog} .data-note--attention")

    confirm = "#{dialog} button.button-danger[data-role='quote-release-confirm']"
    assert said(view, confirm) == "4 manuelle Kurse freigeben"

    click(view, "#{dialog} [data-role='release-stretches'] button", newer)
    assert range(view) == {ctx.iso.(-5), ctx.iso.(-4)}
    assert chips(view) == [{"Alle · 4", "false"}, {older, "false"}, {newer, "true"}]
    assert said(view, confirm) == "2 manuelle Kurse freigeben"
  end

  # The pair the dialog's two fields hold.
  defp range(view) do
    {attribute(view, "#quote-release-from", "value"),
     attribute(view, "#quote-release-to", "value")}
  end

  # The dialog's chips, each with whether it is pressed.
  defp chips(view) do
    for chip <-
          view
          |> document()
          |> Floki.find("#quote-release-dialog [data-role='release-stretches'] button"),
        do: {text(chip), chip |> Floki.attribute("aria-pressed") |> List.first()}
  end

  # User story:
  # As the operator of a security whose provider the quote sync cannot ask,
  # I want the dialog to say that the released days stay empty, and the
  # result to say it again and offer no sync,
  # so that I do not release a close nothing will replace by mistake, and the
  # follow-up the page offers is one that can help (A3, A5, UX-DR25 ③).
  #
  # Acceptance criteria:
  # - An attention note at the head of the dialog; the consequence drops its
  #   sentence about the next sync.
  # - The result's second sentence says that the days stay without a quote,
  #   and there is no "Kurse aktualisieren".
  # - Releasing every manual quote leaves no note and no "Freigeben…"; the
  #   dialog names the result's dismiss as where the focus goes then
  #   (closing act, γ D2).
  test "without a provider to ask, the dialog and the result say the days stay empty", ctx do
    view = quotes_tab(ctx.conn, ctx.security)
    click(view, "[data-role='release-manual-quotes']")

    assert said(view, "#quote-release-dialog .data-note--attention") =~
             "Für dieses Wertpapier holt die Kursaktualisierung keine Kurse: Die freigegebenen Tage bleiben ohne Kurs."

    refute said(view, "#quote-release-dialog [data-role='release-consequence']") =~
             "nächste Kursaktualisierung"

    assert attribute(view, "#quote-release-dialog", "data-focus-fallback") ==
             "#quotes-release-result .inline-result__dismiss"

    click(view, "[data-role='quote-release-confirm']")
    assert manual_dates(ctx.security) == []

    result = "#detail-tab-panel-quotes #quotes-release-result"

    assert said(view, result) =~
             "4 manuelle Kurse freigegeben, vom #{ctx.de.(-1100)} bis #{ctx.de.(-4)}. Für dieses Wertpapier holt die Kursaktualisierung keine Kurse: Diese Tage bleiben ohne Kurs."

    refute has_element?(view, "#{result} [data-role='release-sync']")
    refute has_element?(view, "[data-role='manual-quotes-note']")
    refute has_element?(view, "[data-role='release-manual-quotes']")
  end

  # User story:
  # As the operator who typed a range without a manual quote, or a "Bis"
  # before its "Von",
  # I want the confirm to say why it waits, and the wrong field named,
  # so that nothing is written by a range I did not mean (A4, A6).
  #
  # Acceptance criteria:
  # - A valid range with no manual quote: the confirm "Freigeben" disabled,
  #   its reason beside it ("Kein manueller Kurs im Zeitraum.").
  # - "Bis" before "Von", and a field that is no date: Enter in a field, or
  #   the confirm, says so at the field (aria-invalid) in the app's words;
  #   the dialog stays, nothing is written.
  # - Enter in a field on a range that holds manual quotes writes nothing:
  #   only the confirm releases (closing act, γ D1).
  test "a range that holds nothing waits, one that is no range is refused at the field", ctx do
    view = quotes_tab(ctx.conn, ctx.security)
    click(view, "[data-role='release-manual-quotes']")

    dialog = "#quote-release-dialog"
    confirm = "#{dialog} [data-role='quote-release-confirm']"
    error = "#{dialog} [data-role='quote-release-error']"
    fill = &form(view, "#quote-release-form", release: %{from: &1, to: &2})

    ctx.iso.(-3) |> fill.(ctx.iso.(-1)) |> render_change()
    assert said(view, confirm) == "Freigeben"
    assert has_element?(view, "#{confirm}[disabled]")
    assert said(view, "#{dialog} .merge-footer__why") == "Kein manueller Kurs im Zeitraum."

    for {name, from, to, field, refusal} <- [
          {"Bis before Von", ctx.iso.(-4), ctx.iso.(-1100), "to",
           "Das Enddatum liegt vor dem Startdatum."},
          {"a Von that is no date", "2026-02-30", ctx.iso.(-4), "from",
           "Kein Datum — Format JJJJ-MM-TT (ISO: YYYY-MM-DD)."}
        ],
        by <- ["Enter", "the confirm"] do
      row = "#{name}, by #{by}"
      from |> fill.(to) |> render_change()
      refute has_element?(view, error), row

      if by == "Enter",
        do: from |> fill.(to) |> render_submit(),
        else: click(view, "#{confirm}:not([disabled])")

      assert said(view, error) == refusal, row

      assert view |> document() |> Floki.attribute("#{dialog} input[aria-invalid='true']", "id") ==
               ["quote-release-#{field}"],
             row

      assert length(manual_dates(ctx.security)) == 4, row
    end

    # Enter on the whole range: re-counted and checked, never released.
    ctx.iso.(-1100) |> fill.(ctx.iso.(-4)) |> render_submit()
    refute has_element?(view, error)
    assert said(view, confirm) == "4 manuelle Kurse freigeben"
    assert length(manual_dates(ctx.security)) == 4
  end

  # User story:
  # As the operator who confirmed a release,
  # I want the closes released through the journaled write, the dialog
  # closed, and the result said in the tab with the sync as the next step,
  # so that I see what happened where I started (A5).
  #
  # Acceptance criteria:
  # - Confirming releases the manual quotes of the range as the operator
  #   (one journal entry, owner_ui), provider quotes untouched.
  # - The dialog closes; a note in the Quotes tab says how many were released
  #   from when to when (the answer's count), that the next sync stores the
  #   provider's close, with "Kurse aktualisieren"; it is dismissible.
  # - The dialog's hook reads where the focus goes from the dialog (closing
  #   act, γ D2).
  # - The data note now counts what is left.
  test "confirming releases through the journal and reports in the tab", ctx do
    adapter!(Fake)
    view = quotes_tab(ctx.conn, ctx.security)
    click(view, "[data-role='release-manual-quotes']")

    click(
      view,
      "#quote-release-dialog [data-role='release-stretches'] button",
      "#{ctx.de.(-5)} – "
    )

    click(view, "[data-role='quote-release-confirm']")

    assert manual_dates(ctx.security) == [ctx.day.(-1100), ctx.day.(-1099)]

    assert [entry] =
             Repo.all(
               from(e in Entry,
                 where: e.resource_type == "security_quotes" and e.operation == :delete
               )
             )

    assert entry.actor_type == :owner_ui
    refute has_element?(view, "#quote-release-dialog")

    hook = File.read!("lib/portfolixir_web/layout_view.ex")
    assert hook =~ ~s{this.el.getAttribute("data-focus-fallback")}
    assert hook =~ "document.querySelector(this.focusFallback)"

    result = "#detail-tab-panel-quotes #quotes-release-result"

    assert said(view, result) =~
             "2 manuelle Kurse freigegeben, vom #{ctx.de.(-5)} bis #{ctx.de.(-4)}. Die nächste Kursaktualisierung speichert für diese Tage den Schlusskurs des Anbieters."

    assert has_element?(
             view,
             "#{result} button[phx-click='sync_quotes_released']",
             "Kurse aktualisieren"
           )

    assert said(view, "[data-role='manual-quotes-note']") =~
             "2 manuelle Kurse in der gespeicherten Historie, vom #{ctx.de.(-1100)} bis #{ctx.de.(-1099)}."

    click(view, "#{result} .inline-result__dismiss")
    refute said(view, result) =~ "freigegeben"
  end

  # User story:
  # As the operator whose agent merged the shown security away meanwhile,
  # I want "Freigeben…" to follow the merge to the survivor,
  # so that the page shows the security that now holds the quotes instead of
  # failing (closing act, γ correctness CR-1).
  #
  # Acceptance criteria:
  # - Clicking "Freigeben…" for a security merged away since the page showed
  #   it opens no dialog and patches to the survivor with its merged notice,
  #   with a chip of the list active too (security review 2026-10-12, H16).
  test "Release… on a security merged away meanwhile follows the merge", ctx do
    for {name, chip} <- [{"Synthetic Fund", ""}, {"Synthetic Merge Fund", "&cur[]=EUR"}] do
      # The same name, so the merge resolves the source's stored identity.
      [source, target] = for _twin <- 1..2, do: create_security!(name: name, ticker: nil)

      put_quote!(source, ctx.day.(-3), "100")
      view = open(ctx.conn, "/securities/#{source.id}?tab=quotes" <> chip)
      merge_security!(source, target, Actor.api_token_rw("synthetic"))

      click(view, "[data-role='release-manual-quotes']")

      assert_patch(view)
      refute has_element?(view, "#quote-release-dialog"), "chip: #{chip}"
      assert has_element?(view, "#security-row-#{target.id}.is-selected"), "chip: #{chip}"
      assert has_element?(view, "#security-detail-pane [data-role='merged-notice']")
    end
  end

  # User story:
  # As the operator confirming a release,
  # I want the write to release the number of manual quotes the confirm
  # named, and to be asked again when the range holds another number by now,
  # so that I never approve two and release three (closing act, γ CR-2).
  #
  # Acceptance criteria:
  # - When a manual quote lands in the range after the dialog counted it,
  #   confirming writes nothing; the dialog says how many the range holds now
  #   and the confirm names the new count.
  # - Confirming again releases them all.
  test "a range recounted since the confirm was shown is asked again", ctx do
    view = quotes_tab(ctx.conn, ctx.security)
    click(view, "[data-role='release-manual-quotes']")

    assert said(view, "[data-role='quote-release-confirm']") == "4 manuelle Kurse freigeben"

    {:ok, _} =
      Quotes.upsert_authored(Actor.api_token_rw("synthetic"), ctx.security.id, [
        %{"date" => ctx.iso.(-50), "close" => "95.00"}
      ])

    click(view, "[data-role='quote-release-confirm']")

    assert length(manual_dates(ctx.security)) == 5
    assert has_element?(view, "#quote-release-dialog")

    assert said(view, "[data-role='quote-release-error']") ==
             "Der Zeitraum enthält inzwischen 5 manuelle Kurse — prüfen und erneut bestätigen."

    refute has_element?(view, "#quote-release-from[aria-invalid]")
    refute has_element?(view, "#quote-release-to[aria-invalid]")
    assert said(view, "[data-role='quote-release-confirm']") == "5 manuelle Kurse freigeben"

    click(view, "[data-role='quote-release-confirm']")

    assert manual_dates(ctx.security) == []
    refute has_element?(view, "#quote-release-dialog")
  end

  # User story (#1033; board ux-design-2026-10-02/07-phone-390, H7.4, code
  # only):
  # As the operator who just released manual quotes of one security,
  # I want "Kurse aktualisieren" in the release result to sync that
  # security,
  # so that the follow-up refills the released days without querying every
  # provider in the catalog, and its answer is about the security I am
  # looking at.
  #
  # Acceptance criteria:
  # - The follow-up syncs the released security only
  #   (`QuoteSync.sync_security/2`): another security with the same
  #   provider gets no quote from it.
  # - The released day takes the provider's close; a manual quote the
  #   release left keeps its place and is counted (H7.1b).
  # - The follow-up clears the release result, and its own result lands in
  #   the page-level slot, as before: "Kurse aktualisiert. Ein manueller
  #   Kurs blieb stehen, …".
  test "the release result's sync syncs the released security only", ctx do
    adapter!(ClosingAdapter)

    other = create_security!(name: "Halvorsen Shipping ASA", ticker: nil)

    {:ok, other} =
      Catalog.update_security(Actor.owner_ui(), other, %{provider: "portfolio_performance"})

    view = quotes_tab(ctx.conn, ctx.security)
    click(view, "[data-role='release-manual-quotes']")

    view
    |> form("#quote-release-form", release: %{from: ctx.iso.(-5), to: ctx.iso.(-5)})
    |> render_change()

    click(view, "[data-role='quote-release-confirm']")

    result = "#detail-tab-panel-quotes #quotes-release-result"
    follow_up = "#{result} button[phx-click='sync_quotes_released'][data-role='release-sync']"
    assert has_element?(view, follow_up, "Kurse aktualisieren")

    {_result, log} =
      ExUnit.CaptureLog.with_log(fn ->
        click(view, follow_up)
        wait_until(fn -> has_element?(view, "#sync-prices:not([disabled])") end)
      end)

    assert log =~ "manual quote row(s) for security ##{ctx.security.id}"

    assert Repo.all(from(q in SecurityQuote, where: q.security_id == ^other.id)) == []

    assert Repo.get_by!(SecurityQuote, security_id: ctx.security.id, date: ctx.day.(-5)).source ==
             "portfolio_performance"

    assert manual_dates(ctx.security) == [ctx.day.(-1100), ctx.day.(-1099), ctx.day.(-4)]

    refute said(view, result) =~ "freigegeben"

    assert said(view, "#securities-action-result") =~
             "Kurse aktualisiert. Ein manueller Kurs blieb stehen, wo der Anbieter einen Schlusskurs lieferte."
  end
end
