defmodule PortfolixirWeb.LedgerChecksLiveTest do
  # The ledger's read-only checks on the screen: each a finding of the
  # Overview's „Datenqualität“, whose link opens the history filtered to
  # exactly the rows the agent's read lists. How a finding is worded is
  # dashboard_live_components_test.exs, how the history's note and a row's
  # second line are, transactions/ledger_checks_test.exs; which bookings a
  # check lists, test/portfolixir/ledger/.
  #
  # group: :dashboards -- every test stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [has_element?: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.StoredRows, only: [store_booking!: 3, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      split_row!: 4
    ]

  import PortfolixirWeb.BookingDrawer, only: [change: 3, edit: 2, input: 2, save: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 3]

  import PortfolixirWeb.PageHelpers,
    only: [classes: 2, document: 1, open: 2, text: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo
  alias PortfolixirWeb.Format

  # Each check: the agent's read; the finding of `bookings!/1` on the Overview
  # and its severity; how many rows the read then lists; and how the history's
  # note over them begins.
  @checks [
    %{
      check: "cash_mismatch",
      read: "/api/v1/transactions/cash_mismatch",
      role: "dq-cash-mismatch",
      severity: "problem",
      count: 4,
      finding: "4 bookings whose amount misses their quantity × price, fees and taxes",
      note: "Filtered: 4 buys or sells whose amount misses their quantity × price, fees and taxes"
    },
    %{
      check: "rate_only",
      read: "/api/v1/transactions/rate_only",
      role: "dq-rate-only",
      severity: "problem",
      count: 2,
      finding: "2 cross-currency buys or sells with a rate and no cash amount",
      note: "Filtered: 2 cross-currency buys or sells with a rate and no cash amount"
    },
    %{
      check: "incomplete_split",
      read: "/api/v1/splits/incomplete",
      role: "dq-incomplete-split",
      severity: "problem",
      count: 1,
      finding: "one split missing a portfolio that held the security",
      note:
        "Filtered: 1 split missing a portfolio — Wexmoor Instruments AG · 2:1 · 2026-04-16: " <>
          "“Family Depot”, which held 12 shares before, is missing."
    },
    %{
      check: "cross_currency_transfer",
      read: "/api/v1/transactions/cross_currency_transfer",
      role: "dq-cross-currency-transfer",
      severity: "problem",
      count: 2,
      finding: "2 cash transfers between accounts of two currencies",
      note: "Filtered: 2 cash transfers between accounts of two currencies"
    },
    %{
      check: "dated_ahead",
      read: "/api/v1/transactions/dated_ahead",
      role: "dq-dated-ahead",
      severity: "attention",
      count: 1,
      finding: "one booking dated after today",
      note: "Filtered: 1 booking dated after today"
    }
  ]

  setup do
    dashboard!("Overview", stacked([{"data_quality", "L"}]))

    %{
      world: base_world(name: "Main Depot", cash_name: "Main Cash", depot_name: "Main Securities")
    }
  end

  defp security!(name, currency \\ "EUR"),
    do: create_security!(name: name, ticker: nil, currency: currency)

  # A euro buy whose figures give 10 × 81.00 = 810.00, with 5.00 of fees and
  # 1.00 of taxes 816.00, stored with `cash` before a write had to agree with
  # them (ADR-0053).
  defp edited!(world, security, date, cash, fields \\ %{}) do
    store_booking!(
      world,
      security,
      Map.merge(
        %{
          type: "buy",
          date: date,
          quantity: Decimal.new("10"),
          price: Decimal.new("81.00"),
          fees: Decimal.new("5.00"),
          taxes: Decimal.new("1.00"),
          currency_code: "EUR",
          gross_amount: Decimal.new(cash)
        },
        fields
      )
    )
  end

  # A dollar buy on the euro account, 5 × 200.00 = 1,000.00 USD, stored with
  # the 1,818.18 EUR that ten cost: beside their 2,000.00 USD, or at the
  # booking's own rate alone, which gives 909.09 EUR for five (ADR-0053, third
  # amendment of 2026-12-24).
  defp halved!(world, security, date, settlement) do
    store_booking!(
      world,
      security,
      Map.merge(
        %{
          type: "buy",
          date: date,
          quantity: Decimal.new("5"),
          price: Decimal.new("200.00"),
          currency_code: "USD",
          gross_amount: Decimal.new("1818.18")
        },
        settlement
      )
    )
  end

  # A dollar buy on the euro account with its rate and no amount, the shape a
  # write refuses since: 10 × 200.00 × 0.93 = 1,860.00 EUR, and 4.90 of fees.
  defp rate_only!(world, security, date) do
    store_booking!(world, security, %{
      type: "buy",
      date: date,
      quantity: Decimal.new("10"),
      price: Decimal.new("200.00"),
      fees: Decimal.new("4.90"),
      currency_code: "USD",
      settlement_fx_rate: Decimal.new("0.93")
    })
  end

  # A transfer of 100 EUR between accounts of two currencies, stored before the
  # refusal.
  defp across!(%{portfolio: portfolio}, from, to, date) do
    store_past_changeset!(%Transaction{
      portfolio_id: portfolio.id,
      type: "cash_transfer",
      date: date,
      cash_account_id: from.id,
      counter_cash_account_id: to.id,
      gross_amount: Decimal.new("100.00"),
      currency_code: "EUR",
      settlement_fx_rate: Decimal.new("1.1")
    })
  end

  # What each check lists, by check, beside a booking of its kind that is in
  # order: a cash within a cent, a buy and a transfer in one currency, a buy of
  # the security split elsewhere, a deposit of today.
  defp bookings!(world) do
    family =
      base_world(name: "Family Depot", cash_name: "Family Cash", depot_name: "Family Securities")

    arbolia = security!("Arbolia Inc.")
    larkspur = security!("Larkspur Robotics Inc", "USD")
    wexmoor = security!("Wexmoor Instruments AG")
    edited!(world, arbolia, ~D[2026-04-17], "816.01")
    cash_transfer!(world, world.cash, cash!(world.portfolio, "Savings", "EUR"), "50", day(-9))
    deposit!(world, "40.00", day(0))
    buy!(world, wexmoor, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(family, wexmoor, quantity: "12", price: "100", date: ~D[2026-01-02])
    dollars = cash!(world.portfolio, "Dollars", "USD")

    %{
      "cash_mismatch" => [
        edited!(world, arbolia, ~D[2026-04-16], "806.00"),
        edited!(world, arbolia, ~D[2026-04-15], "806.00", %{security_amount: Decimal.new("800")}),
        halved!(world, larkspur, ~D[2026-04-14], %{
          settlement_amount: Decimal.new("1818.18"),
          security_amount: Decimal.new("2000.00")
        }),
        halved!(world, larkspur, ~D[2026-04-13], %{settlement_fx_rate: Decimal.new("0.90909")})
      ],
      "rate_only" =>
        for(date <- [~D[2026-06-05], ~D[2026-06-07]], do: rate_only!(world, larkspur, date)),
      "incomplete_split" => [split_row!(world.portfolio, wexmoor, ~D[2026-04-16], {2, 1})],
      # Booked in the receiving account's currency, and in the sending one's.
      "cross_currency_transfer" => [
        across!(world, dollars, world.cash, ~D[2026-03-02]),
        across!(world, world.cash, dollars, ~D[2026-03-03])
      ],
      "dated_ahead" => [deposit!(world, "500.00", day(5))]
    }
  end

  # The bookings a page shows as rows of the table (`tr`) or of the phone
  # (`li`), by id.
  defp shown(view, tag) do
    view
    |> document()
    |> Floki.attribute("#{tag}[data-transaction]", "data-transaction")
    |> Enum.map(&String.to_integer/1)
    |> Enum.sort()
  end

  # The second line of a row of `bookings!/1`: what the check compares with it.
  # A split's row has none, the note says what it misses.
  # A trade whose amounts both miss names both, one in another currency than
  # its account's names the currency.
  defp second_line("cash_mismatch", %{currency_code: "EUR", security_amount: nil}),
    do: ["from its figures: 816.00"]

  defp second_line("cash_mismatch", %{currency_code: "EUR"}),
    do: ["from its figures: 816.00 · settlement amount from its figures: 810.00 EUR"]

  defp second_line("cash_mismatch", %{security_amount: %Decimal{}}),
    do: ["settlement amount from its figures: 1,000.00 USD"]

  defp second_line("cash_mismatch", %{settlement_fx_rate: %Decimal{}}),
    do: ["from its figures: 909.09 EUR"]

  defp second_line("rate_only", _booking),
    do: ["settlement amount at its own rate 0.93: 1,860.00 EUR"]

  defp second_line("incomplete_split", _booking), do: []

  defp second_line("cross_currency_transfer", %{date: ~D[2026-03-02]}),
    do: ["leaves in USD, arrives in EUR"]

  defp second_line("cross_currency_transfer", %{date: ~D[2026-03-03]}),
    do: ["leaves in EUR, arrives in USD"]

  defp second_line("dated_ahead", booking), do: ["counts from " <> Format.date(booking.date)]

  defp ids(rows), do: rows |> Enum.map(& &1.id) |> Enum.sort()

  # The bookings a read lists; a split's read lists events, each with its rows.
  defp listed(read) do
    read
    |> api_data()
    |> Map.fetch!("rows")
    |> Enum.flat_map(&(&1["transaction_ids"] || [&1["id"]]))
    |> Enum.sort()
  end

  # User story (Sprint 23 V1; #1371, #1698, ADR-0053; #1290, H35; #1292; #1490,
  # N-02; #1509, R-002):
  # As the operator reading the Overview,
  # I want the bookings the ledger's checks list named among the findings, each
  # with a link to exactly those bookings,
  # so that I see without the agent's read which bookings make a balance, a
  # cost or a holding wrong, and which do not count yet.
  #
  # Acceptance criteria:
  # - Each check that lists bookings is one finding that counts what the
  #   agent's read answers and opens the history under the check's filter.
  # - A booking dated ahead may be right as it stands, so it asks for
  #   attention; the other four are problems, and the head counts them first.
  test "each check with bookings is a finding that leads to them", %{conn: conn, world: world} do
    bookings!(world)
    view = open(conn, "/")

    for row <- @checks do
      %{check: check, role: role, severity: severity} = row
      finding = "#dashboard-dq-line li.is-#{severity} a[data-role='#{role}']"
      assert {check, texts(view, finding)} == {check, [row.finding]}
      assert has_element?(view, finding <> "[href='/transactions?dq=#{check}']"), check
      assert {check, length(api_data(row.read)["rows"])} == {check, row.count}
    end

    assert text(view, "[data-role='data-quality-severity']") =~ ~r/^4 problems · \d+ attention/
  end

  # User story (Sprint 23 V1, board 01 ①a; #1371; #1290; #1292; #1490; #1509):
  # As the operator who follows a finding,
  # I want the history to show exactly the bookings the finding counted, with
  # what is wrong with each,
  # so that I correct those and touch no other.
  #
  # Acceptance criteria (one case per check):
  # - The table and the phone's rows hold the bookings the agent's read lists,
  #   and none of the other checks' or of those in order.
  # - Above them stands the check's note, folded to a line and at the
  #   finding's severity, with its count and what it names.
  # - Each row carries its second line, in the table as on the phone.
  for row <- @checks do
    @row row
    test "the history under #{row.check} shows the bookings the read lists",
         %{conn: conn, world: world} do
      %{check: check, note: note, severity: severity} = @row
      bookings = bookings!(world)[check]
      history = open(conn, "/transactions?dq=" <> check)

      assert length(bookings) == @row.count
      assert listed(@row.read) == ids(bookings)
      assert history |> text("#transaction-dq-note-text") |> String.starts_with?(note)

      assert ["data-note", "data-note--" <> severity, "data-note--clamped"] ==
               classes(history, "#transaction-dq-note")

      for tag <- ["tr", "li"] do
        assert {tag, shown(history, tag)} == {tag, ids(bookings)}

        for booking <- bookings do
          line = "#{tag}[data-transaction='#{booking.id}'] [data-role='dq-figure']"
          assert {tag, texts(history, line)} == {tag, second_line(check, booking)}
        end
      end
    end
  end

  # User story (Sprint 23 V1, #1290; stacked PR closing act, S1):
  # As the operator repairing a rate-only trade from the filtered history,
  # I want the row's second line to give the figure for the field the booking
  # drawer offers, under that field's name,
  # so that following the screen books what the agent's documented PATCH books,
  # and the check then lists nothing.
  #
  # Acceptance criteria:
  # - The line names the drawer's field, and the drawer opens with the stored
  #   rate; the line's figure typed there and saved stores 1,864.90 EUR at the
  #   rate 0.93: the settlement amount and the 4.90 of fees, which is what the
  #   agent stores on a twin row with the read's `expected_cash`.
  # - The read is then empty.
  test "following a rate-only row in the drawer books what the agent's PATCH books",
       %{conn: conn, world: world} do
    larkspur = security!("Larkspur Robotics Inc", "USD")
    operators = rate_only!(world, larkspur, ~D[2026-06-05])
    agents = rate_only!(world, larkspur, ~D[2026-06-06])
    read = "/api/v1/transactions/rate_only"

    [_operators, %{"expected_cash" => cash}] = api_data(read)["rows"]
    patch = %{"transaction" => %{"gross_amount" => cash}}
    assert api_request(:patch, "/api/v1/transactions/#{agents.id}", patch).status == 200

    history = conn |> german() |> open("/transactions?dq=rate_only")
    line = text(history, "tr[data-transaction='#{operators.id}'] [data-role='dq-figure']")
    assert line == "Abrechnungsbetrag zum eigenen Kurs 0,93: 1.860,00 EUR"

    drawer = edit(history, operators)
    assert "Abrechnungsbetrag (EUR)" in texts(drawer, "#settlement-fieldset label span")
    assert input(drawer, :settlement_fx_rate) == "0,93"
    # The field takes the figure without its thousands separator (#869).
    drawer |> change(:settlement_amount, "1860,00") |> save()

    for booking <- [operators, agents] do
      stored = Repo.get!(Transaction, booking.id)
      assert Decimal.equal?(stored.gross_amount, "1864.90")
      assert Decimal.equal?(stored.settlement_fx_rate, "0.93")
    end

    assert listed(read) == []
  end

  # User story (Sprint 23 V1; stacked PR closing act, S3):
  # As the operator on the history filtered by a ledger check,
  # I want the Filter control's count to include the check's filter,
  # so that a demoted control never hides a filter that narrows the rows.
  #
  # Acceptance criteria:
  # - A check alone counts 1; with `since` beside it, 2.
  test "the Filter control counts the check beside since", %{conn: conn, world: world} do
    rate_only!(world, security!("Larkspur Robotics Inc", "USD"), ~D[2026-06-05])

    for {query, count} <- [{"", "1"}, {"&since=2026-01-01T00:00:00Z", "2"}] do
      history = open(conn, "/transactions?dq=rate_only" <> query)
      assert {query, text(history, "[data-role='filter-sheet-count']")} == {query, count}
    end
  end

  # User story (Sprint 23 V1):
  # As the operator whose bookings are in order,
  # I want no finding of the ledger's checks, and an old link to say so,
  # so that a repaired booking leaves no alarm behind.
  #
  # Acceptance criteria:
  # - With no booking listed none of the five findings stands on the Overview.
  # - A check that lists nothing any more shows its note and no row.
  # - A filter that names no check is ignored: the whole history, no note.
  test "bookings in order leave no finding, and an unknown check filters nothing",
       %{conn: conn, world: world} do
    clean = buy!(world, security!("Clean Co"), quantity: "2", price: "10", date: ~D[2026-03-02])

    view = open(conn, "/")
    assert has_element?(view, "#dashboard-dq-line a[data-role='dq-quotes']")

    for row <- @checks,
        do: refute(has_element?(view, "#dashboard-dq-line [data-role='#{row.role}']"), row.check)

    cleared = open(conn, "/transactions?dq=cash_mismatch")
    assert shown(cleared, "tr") == []

    assert text(cleared, "#transaction-dq-note-text") ==
             "Filtered by a data-quality check that lists no booking now."

    whole = open(conn, "/transactions?dq=no_such_check")
    assert shown(whole, "tr") == [clean.id]
    refute has_element?(whole, "#transaction-dq-note")
  end

  # User story (P1 x Sprint 23 V1, Sprint 26's closing act):
  # As the operator reading a check's rows while the privacy mode is on,
  # I want each row's second line to draw its figure as the bar, in the table
  # as on the phone,
  # so that the line keeps the mode and shows no stand-in text.
  #
  # Acceptance criteria:
  # - The line reads its words with a bar in each figure's place, neither the
  #   figure nor „••••“; a rate is no amount of mine and stays.
  test "a row's second line draws its figure as the bar in the privacy mode",
       %{conn: conn, world: world} do
    bookings!(world)
    conn = put_preference_cookie(conn, "portfolixir_privacy", "on")

    for {check, lines} <- [
          {"cash_mismatch",
           [
             {"from its figures:", 1},
             {"from its figures: EUR", 1},
             {"from its figures: · settlement amount from its figures: EUR", 2},
             {"settlement amount from its figures: USD", 1}
           ]},
          {"rate_only", List.duplicate({"settlement amount at its own rate 0.93: EUR", 1}, 2)}
        ],
        history = open(conn, "/transactions?dq=" <> check),
        tag <- ["tr", "li"] do
      drawn =
        for line <-
              history
              |> document()
              |> Floki.find("#{tag}[data-transaction] [data-role='dq-figure']"),
            do: {text(line), length(Floki.find(line, ".pf-mask"))}

      assert {check, tag, Enum.sort(drawn)} == {check, tag, lines}
    end
  end
end
