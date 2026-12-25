defmodule PortfolixirWeb.CashflowBackfillTest do
  # The notes on what no stored rate converts, on every facet of the Cash-flow
  # page, and the backfill they offer. Every name is synthetic.
  # async: false — the backfill runs in the view's own task, so the fake's
  # history response is shared through the application env.
  use PortfolixirWeb.ConnCase, async: false

  import ExUnit.CaptureLog
  import Phoenix.LiveViewTest
  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      book_cash!: 5,
      buy!: 3,
      create_security!: 1,
      deposit!: 4,
      sell!: 3
    ]

  alias Portfolixir.Fx.RateSync.Fake
  alias Portfolixir.Portfolios.RealizedGains

  @trades "/cashflow?tab=realized"

  setup do
    on_exit(fn -> Fake.clear_shared_history_response() end)
    :ok
  end

  # A world whose bookings are in pounds, which no stored rate converts.
  defp pound_world do
    world = base_world()

    Map.merge(
      world,
      add_depot(world.portfolio, currency: "GBP", cash_name: "Pound Cash", depot_name: "Pounds")
    )
  end

  # "Pound Equity", bought for 20 pounds and sold for 60 on 20 February 2026.
  defp sell_pounds!(world) do
    pounds = create_security!(name: "Pound Equity", ticker: "PGB", currency: "GBP")

    buy!(world, pounds, quantity: "2", price: "10", date: ~D[2026-01-09], currency: "GBP")
    sell!(world, pounds, quantity: "2", price: "30", date: ~D[2026-02-20], currency: "GBP")

    pounds
  end

  # A deposit, a fee and a dividend in pounds: each is excluded on its own facet.
  defp book_pounds!(world, pounds) do
    deposit!(world, "100", ~D[2026-01-05], currency: "GBP")
    book_cash!(world, "fee", "5", ~D[2026-02-20], currency_code: "GBP")

    book_cash!(world, "dividend", "3", ~D[2026-02-10],
      currency_code: "GBP",
      security_id: pounds.id
    )
  end

  defp publish!(date, rate) do
    Fake.put_shared_history_response(
      {:ok,
       [%{base_currency: "EUR", quote_currency: "GBP", date: date, rate: rate, source: "ecb"}]}
    )
  end

  # User story (issue #737):
  # As a local portfolio maintainer reading "1 sale could not be converted",
  # I want the notice to offer the backfill of the historical ECB series right
  # there,
  # so that the stated limit has a remedy on the surface instead of a dead end
  # — and the sale leaves the exclusion as soon as its date has a rate.
  #
  # Acceptance criteria:
  # - The realized exclusion note carries the backfill control with the limit
  #   that remains stated (a day the ECB did not publish stays excluded).
  # - Clicking it runs the backfill in the background; on success the facet
  #   re-reads: the note is gone, excluded.count is 0 and the converted total
  #   is the exact Decimal.
  test "the realized exclusion note backfills the series and the sale converts", %{conn: conn} do
    sell_pounds!(pound_world())
    publish!(~D[2026-02-20], "0.85")
    view = open(conn, @trades)

    note = text(view, "#realized-excluded")
    assert note =~ "Pound Equity"
    assert note =~ "Backfill historical rates"
    assert note =~ "did not publish stays excluded"

    clicking = view |> element("#fx-backfill-button") |> render_click()
    assert clicking =~ "Backfilling…"

    render_async(view)
    html = render_async(view)

    # The sale converted: the note is gone, the February figure is on screen.
    refute has_element?(view, "#realized-excluded")
    assert RealizedGains.report().excluded.count == 0

    # The engine's own arithmetic: EUR-hub triangulation, amount × (1 / rate).
    expected = Decimal.mult(Decimal.new("40"), Decimal.div(Decimal.new(1), Decimal.new("0.85")))
    [%{months: months}] = RealizedGains.report().annual
    assert Decimal.equal?(months[2], expected)
    assert html =~ "47.06"
  end

  test "a failed backfill is named in the note, nothing else changes", %{conn: conn} do
    sell_pounds!(pound_world())
    Fake.put_shared_history_response({:error, :boom})
    view = open(conn, @trades)

    log =
      capture_log(fn ->
        view |> element("#fx-backfill-button") |> render_click()
        render_async(view)
      end)

    assert log =~ "fx history fetch failed via #{inspect(Fake)}: :boom"

    assert text(view, "#realized-excluded [data-role='fx-backfill-result']") =~ "Backfill failed"
    assert RealizedGains.report().excluded.count == 1
  end

  test "a backfill that misses the date keeps the note and reports the count", %{conn: conn} do
    sell_pounds!(pound_world())
    publish!(~D[2026-02-19], "0.90")
    view = open(conn, @trades)

    view |> element("#fx-backfill-button") |> render_click()
    render_async(view)

    note = text(view, "#realized-excluded")
    assert note =~ "Pound Equity"
    assert note =~ "Backfill stored 1 rate."
    assert RealizedGains.report().excluded.count == 1
  end

  # User story (#1351):
  # As the operator reading Income, Flows or Costs,
  # I want each facet's exclusion note cut to two lines with its backfill in
  # view,
  # so that the facet reads as its figures, and what they leave out is counted
  # first and one tap from its names.
  #
  # Acceptance criteria:
  # - Each note clamps; its text leads with the count and says why the daily
  #   sync is no remedy, and the backfill's button is in its actions.
  test "Income, Flows and Costs clamp their exclusion note with the backfill in view", %{
    conn: conn
  } do
    world = pound_world()
    book_pounds!(world, create_security!(name: "Pound Equity", currency: "GBP"))

    for facet <- ["income", "flows", "costs"] do
      page = conn |> open("/cashflow?tab=#{facet}") |> document()
      note = "##{facet}-excluded.data-note--clamped"

      assert text(page, note <> " .data-note__text") =~
               ~r/^1 \w+ could not be converted .* The daily rate sync cannot fill a past date\./,
             facet

      assert text(page, note <> " .data-note__actions #fx-backfill-button") ==
               "Backfill historical rates",
             facet
    end
  end

  # User story (#1150):
  # As the operator reading the Cash-flow page in German,
  # I want every sentence that means an exchange rate to say "Wechselkurs",
  # never "Kurs",
  # so that "Kurs" keeps meaning a security's price, and the control beside a
  # note about exchange rates does not read as a fetch of quotes.
  #
  # Acceptance criteria:
  # - On each of the four facets the note says "kein gespeicherter Wechselkurs"
  #   at the facet's own date, the ⓘ converts "zum Wechselkurs", and the
  #   backfill's reason and button say "Wechselkurse". None of them says "zum
  #   Kurs", "kein Kurs", "kein gespeicherter Kurs", "Kurssynchronisation" or
  #   "Historische Kurse".
  # - The Income ⓘ states its own rule, the last rate on or before the day.
  # - The backfill's result reads "Nachladen hat 1 Wechselkurs gespeichert."
  # - The hint that no security-currency cost is derivable, on a security's
  #   Holdings tab and in the sell preview, says it too.
  test "every facet's note, ⓘ and backfill say Wechselkurs in German", %{conn: conn} do
    world = pound_world()
    book_pounds!(world, sell_pounds!(world))
    german = german(conn)
    never = ["kein Wechselkurs gespeichert", "nie zum Wechselkurs eines Nachbartags"]

    for {facet, note, info} <- [
          {"income",
           "1 Zahlung konnte nicht umgerechnet werden — kein gespeicherter Wechselkurs nach EUR " <>
             "an oder vor ihrem Buchungstag — und ist aus jeder Summe ausgeschlossen. " <>
             "Betroffene Währung: GBP (Pound Equity).",
           [
             "zum letzten gespeicherten Wechselkurs an oder vor dem jeweiligen Buchungsdatum",
             "eine Zahlung ohne solchen Wechselkurs ist ausgeschlossen"
           ]},
          {"flows",
           "1 Zahlungsstrom konnte nicht konvertiert werden — kein gespeicherter Wechselkurs zu " <>
             "seinem Buchungsdatum — und ist aus allen Summen ausgeschlossen. " <>
             "Betroffenes Konto: Pound Cash.",
           ["zum Wechselkurs ihres eigenen Buchungstags" | never]},
          {"costs",
           "1 Kostenposten konnte nicht konvertiert werden — kein gespeicherter Wechselkurs zu " <>
             "seinem Buchungsdatum — und ist aus allen Summen ausgeschlossen. " <>
             "Betroffene Währung: GBP.", ["zum Wechselkurs seines eigenen Buchungstags" | never]},
          {"realized",
           "1 Verkauf konnte nicht konvertiert werden — kein gespeicherter Wechselkurs an seinem " <>
             "Schlussdatum — und ist aus jeder Summe ausgeschlossen: Pound Equity.",
           ["zum Wechselkurs seines eigenen Schlusstags" | never]}
        ] do
      page = german |> open("/cashflow?tab=#{facet}") |> document()
      noted = text(page, "##{facet}-excluded .data-note__text")
      composition = text(page, "[data-role='facet-composition']")

      assert String.starts_with?(
               noted,
               note <>
                 " Die tägliche Synchronisation der Wechselkurse kann einen vergangenen Tag " <>
                 "nicht nachtragen."
             ),
             "#{facet}: #{noted}"

      assert text(page, "#fx-backfill-button") == "Historische Wechselkurse nachladen", facet
      assert Enum.reject(info, &(composition =~ &1)) == [], facet

      for price <- [
            "zum Kurs",
            "kein Kurs",
            "kein gespeicherter Kurs",
            "Kurs an oder vor",
            "Kurssynchronisation",
            "Historische Kurse"
          ] do
        refute noted <> composition =~ price, "#{facet}: #{price}"
      end
    end

    publish!(~D[2026-02-19], "0.90")
    view = open(german, "/cashflow?tab=costs")
    view |> element("#fx-backfill-button") |> render_click()
    render_async(view)

    assert text(view, "[data-role='fx-backfill-result']") ==
             "Nachladen hat 1 Wechselkurs gespeichert."

    hint =
      Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
        Gettext.gettext(
          PortfolixirWeb.Gettext,
          "No security-currency cost is derivable from the recorded booking (no settlement legs, no stored rate at the booking date)."
        )
      end)

    assert hint ==
             "Aus der erfassten Buchung ist kein Einstand in Wertpapierwährung ableitbar (keine Abrechnungsbeine, kein gespeicherter Wechselkurs am Buchungstag)."
  end
end
