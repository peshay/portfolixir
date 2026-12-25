defmodule PortfolixirWeb.ApiV1ContributionTest do
  # The contribution reads over the API (FR-41, ADR-0051 §6 and §11): of a
  # portfolio, of a view and of everything. What a position contributes is
  # `Portfolixir.Portfolios.Performance.ContributionTest`'s.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 4,
      book_cash!: 5,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      create_security!: 1,
      day: 1,
      deliver_untraded!: 4,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      sell!: 3,
      view!: 2,
      view_over!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Interleave

  @totals %{"result" => "371", "positions" => "366", "remainder" => "5"}

  @no_remainder %{
    "interest" => "0",
    "standalone_fees_and_taxes" => "0",
    "cash_currency_effect" => "0",
    "unrated_value" => "0"
  }

  # All in EUR, the year before this one (`year`):
  #
  #   01-02  deposit 10000; buy Alpha Fund 10 @ 100, fees 2 (closes 100,
  #          then 130 on 12-31)
  #   03-02  buy Beta Share 5 @ 40, fees 1; 03-20 sell it 5 @ 50, fees 1
  #          (never quoted: priced by its own trades)
  #   04-01  inbound delivery Gamma Fund 3, no price, never quoted
  #   05-04  dividend Alpha Fund 20; 06-01 interest 12; 07-01 fee 7
  #
  # Over that year: Alpha 1300 − 0 − 1000 + 20 − 2 = 318; Beta 0 − 0 −
  # (200 − 250) − 2 = 48; Gamma 0, valued on no day. Remainder: interest 12,
  # standalone fees and taxes −7, currency 0. The money result is the end
  # value 1300 + 9071 cash, less the 10000 deposited: 371 = 366 + 5.
  defp world! do
    year = Clock.today().year - 1
    on = &Date.new!(year, &1, &2)

    world = base_world()
    alpha = create_security!(name: "Alpha Fund", ticker: "ALF", isin: "DE000APICON4")
    beta = create_security!(name: "Beta Share", ticker: "BTS")
    gamma = create_security!(name: "Gamma Fund", ticker: "GMF")

    deposit!(world, "10000", on.(1, 2))
    buy!(world, alpha, quantity: "10", price: "100", fees: "2", date: on.(1, 2))
    put_quotes!(alpha, [{on.(1, 2), "100"}, {on.(12, 31), "130"}])
    buy!(world, beta, quantity: "5", price: "40", fees: "1", date: on.(3, 2))
    sell!(world, beta, quantity: "5", price: "50", fees: "1", date: on.(3, 20))
    deliver_untraded!(world, gamma, "3", date: on.(4, 1))
    book_cash!(world, "dividend", "20", on.(5, 4), security_id: alpha.id)
    book_cash!(world, "interest", "12", on.(6, 1))
    book_cash!(world, "fee", "7", on.(7, 1))

    Map.merge(world, %{year: year, alpha: alpha, beta: beta, gamma: gamma})
  end

  defp of_portfolio(world, read \\ "/contribution"),
    do: "/api/v1/portfolios/#{world.portfolio.id}/performance" <> read

  defp of_view(view, read \\ "/contribution"),
    do: "/api/v1/views/#{view.id}/performance" <> read

  @of_all "/api/v1/performance/contribution"

  # User story (FR-41, ADR-0051 §6 and §11; the metric rule of AGENTS.md):
  # As the operator's agent asking which position made how much of a
  # period's result,
  # I want one read that answers each position's money contribution with the
  # remainder lines and the totals, and how they were computed,
  # so that the table sums to the "+x EUR in the period" figure beside the
  # TTWROR, and I do not mistake a row for a share of the result or a return.
  #
  # Acceptance criteria:
  # - The answer names its scope, period, currency and window; financial
  #   decimals are strings, dates ISO.
  # - Positions are sorted by contribution, largest first, with no rank or
  #   label; one bought and sold inside the window is listed, and one that
  #   counted zero is named with its days and why.
  # - The totals' result is the performance read's
  #   end_value − start_value − net_external_flows, which that read answers as
  #   `result` and names in its basis.
  # - year= and from=/to= are the performance read's.
  # - computation_basis states the input series, the window, that there is no
  #   reference, what a day without a price or a rate does, and the
  #   assumptions: the definition of a row and of the sum, that an interest
  #   booking naming a security, a bond's coupon, is that position's income
  #   (#928), that the remainder is never a plug, currency move and rounding,
  #   and in which currency a trade's costs are read (#708, #1051).
  test "answers each position's contribution, the remainder, the totals and their basis" do
    w = world!()
    data = api_data(of_portfolio(w) <> "?year=#{w.year}")
    window = %{"start_date" => "#{w.year}-01-02", "end_date" => "#{w.year}-12-31"}

    assert Map.drop(data, ["positions", "as_of", "computation_basis"]) ==
             Map.merge(window, %{
               "portfolio_id" => w.portfolio.id,
               "view_id" => nil,
               "period" => "#{w.year}",
               "base_currency" => "EUR",
               "remainder" => %{
                 "interest" => "12",
                 "standalone_fees_and_taxes" => "-7",
                 "cash_currency_effect" => "0",
                 "unrated_value" => "0"
               },
               "totals" => @totals,
               "unvalued_cash_accounts" => [],
               "stale" => false
             })

    assert {:ok, %DateTime{}, _offset} = DateTime.from_iso8601(data["as_of"])
    assert [alpha, beta, gamma] = data["positions"]

    assert alpha == %{
             "security_id" => w.alpha.id,
             "name" => "Alpha Fund",
             "isin" => "DE000APICON4",
             "start_value" => "0",
             "end_value" => "1300",
             "net_flows" => "1000",
             "income" => "20",
             "costs" => "2",
             "contribution" => "318",
             "held_at_start" => false,
             "held_at_end" => true,
             "unvalued_days" => 0,
             "unvalued_reason" => nil
           }

    assert {beta["security_id"], beta["contribution"], beta["net_flows"], beta["costs"]} ==
             {w.beta.id, "48", "-50", "2"}

    assert {beta["held_at_start"], beta["held_at_end"]} == {false, false}

    # Held from 1 April to 31 December.
    assert {gamma["security_id"], gamma["contribution"], gamma["unvalued_reason"],
            gamma["unvalued_days"]} == {w.gamma.id, "0", "no_price", 275}

    performance = api_data(of_portfolio(w, "?year=#{w.year}"))

    assert {performance["end_value"], performance["start_value"],
            performance["net_external_flows"], performance["result"]} ==
             {"10371", "0", "10000", "371"}

    assert performance["computation_basis"]["assumptions"] =~
             "result = end_value − start_value − net_external_flows"

    march = api_data(of_portfolio(w) <> "?from=#{w.year}-03-01&to=#{w.year}-03-31")
    assert march["period"] == "#{w.year}-03-01..#{w.year}-03-31"
    assert march["start_date"] == "#{w.year}-03-01"
    assert [%{"name" => "Beta Share", "contribution" => "48"} | _] = march["positions"]

    basis = data["computation_basis"]
    assert basis["window"] == window
    assert Map.fetch!(basis, "reference") == nil

    for {key, says} <- [
          {"input_series", "ADR-0010"},
          {"input_series", "per position"},
          {"gaps", "counts zero"},
          {"gaps", "the affected positions are listed with their days"},
          {"gaps", "unvalued_cash_accounts"},
          {"assumptions", "end_value − start_value − net_flows + income − costs"},
          {"assumptions",
           "income is the dividends and the interest bookings that name the position's security"},
          {"assumptions", "interest is the interest bookings that name no security"},
          {"assumptions", "end value − start value − net external flows"},
          {"assumptions", "never a plug"},
          {"assumptions", "base currency, currency move included"},
          {"assumptions", "34 significant digits"},
          {"assumptions", "settlement difference"},
          {"assumptions", "read in the currency of the trade's cash account (#708, #1051)"},
          {"assumptions", "count zero while that currency has no rate path"},
          {"assumptions", "unvalued_cash_accounts"},
          {"assumptions", "its cash leg less its fees and taxes, which are its costs"}
        ] do
      assert basis[key] =~ says, "#{key} does not say: #{says}"
    end
  end

  # User story (FR-41, ADR-0051 §4):
  # As the operator's agent asking for a window that holds no walked day,
  # I want the read's honest emptiness,
  # so that a future year or a range before the history never reads as a
  # table of zeros.
  #
  # Acceptance criteria:
  # - A future year, a range before the history and a portfolio with nothing
  #   booked answer start_date null, no positions, and "0" lines and totals;
  #   the performance read's `result` is "0" with them.
  test "an empty window has no start, no positions and zero totals" do
    w = world!()
    nothing_booked = base_world(name: "Nothing Booked")

    for path <- [
          of_portfolio(w) <> "?year=#{w.year + 2}",
          of_portfolio(w) <> "?from=2001-01-01&to=2001-12-31",
          of_portfolio(nothing_booked)
        ] do
      data = api_data(path)
      assert {path, data["start_date"], data["positions"]} == {path, nil, []}
      assert {path, data["computation_basis"]["window"]["start_date"]} == {path, nil}
      assert {path, data["remainder"]} == {path, @no_remainder}
      assert {path, data["totals"] |> Map.values() |> Enum.uniq()} == {path, ["0"]}
      assert is_binary(data["end_date"]), path

      performance = api_data(String.replace(path, "/contribution", ""))
      assert {path, performance["result"]} == {path, "0"}
    end
  end

  # User story (FR-41, ADR-0051 §6):
  # As the operator's agent asking about a view,
  # I want the contribution in the performance family's two forms,
  # so that a portfolio narrowed with view= and a view across every
  # portfolio answer like the performance and benchmark reads do.
  #
  # Acceptance criteria:
  # - The portfolio read with view= names both, and echoes the view.
  # - The view read answers the view across every portfolio, in EUR,
  #   portfolio_id null; it takes the period parameters of the portfolio read.
  # - What an account outside the view earned is in neither.
  test "takes a view in the performance family's two forms" do
    w = world!()
    view = view_over!([w.depot], [w.cash])
    outside = %{w | cash: cash!(w.portfolio, "Outside")}
    book_cash!(outside, "interest", "30", Date.new!(w.year, 6, 1))
    assert api_data(of_portfolio(w) <> "?year=#{w.year}")["totals"]["result"] == "401"

    for {path, portfolio_id} <- [
          {of_portfolio(w) <> "?view=#{view.id}&", w.portfolio.id},
          {of_view(view) <> "?", nil}
        ] do
      data = api_data(path <> "year=#{w.year}")
      assert {path, data["portfolio_id"], data["view_id"]} == {path, portfolio_id, view.id}
      assert {path, data["view"]} == {path, %{"id" => view.id, "name" => view.name}}
      assert {path, data["period"], data["base_currency"]} == {path, "#{w.year}", "EUR"}
      assert {path, data["totals"]} == {path, @totals}

      assert {path, Enum.map(data["positions"], & &1["contribution"])} ==
               {path, ["318", "48", "0"]}

      march = api_data(path <> "from=#{w.year}-03-01&to=#{w.year}-03-31")
      assert {path, march["period"]} == {path, "#{w.year}-03-01..#{w.year}-03-31"}
    end
  end

  # User story (#1056):
  # As the agent asked which position made how much of everything's result,
  # with no view picked,
  # I want the contribution of every account in one read,
  # so that I answer the operator's Everything scope without creating a
  # catch-all view first.
  #
  # Acceptance criteria:
  # - The read answers the view read's shape with portfolio_id and view_id
  #   null and no view echo; a view of everything reads the same figures.
  # - Its basis alone names the scope and the currency, and says that the
  #   screen's Everything scope is computed in the first portfolio's base
  #   currency.
  test "answers the contribution of every account without a view" do
    w = world!()
    total = api_data(@of_all <> "?year=#{w.year}")
    view = api_data(of_view(view!("Everything", :all)) <> "?year=#{w.year}")

    assert {total["portfolio_id"], total["view_id"]} == {nil, nil}
    refute Map.has_key?(total, "view")
    assert total["totals"] == @totals

    differ = ["view", "view_id", "as_of", "computation_basis"]
    assert Map.drop(total, differ) == Map.drop(view, differ)

    {scope, basis} = Map.pop!(total["computation_basis"], "input_series")
    {series, view_basis} = Map.pop!(view["computation_basis"], "input_series")
    assert basis == view_basis
    assert String.starts_with?(scope, series)
    assert scope =~ "Scope: every account in every portfolio, each counted once, with no view"
    assert scope =~ "in EUR, converted through the EUR hub"
    assert scope =~ "computed in the first portfolio's base currency"

    refute series =~ "Scope:"
    portfolio = api_data(of_portfolio(w) <> "?year=#{w.year}")
    refute portfolio["computation_basis"]["input_series"] =~ "Scope:"
  end

  # User story (#1056):
  # As the agent asking for everything on an instance whose first portfolio is
  # in another currency,
  # I want the answer in euros and over every account whatever else I send,
  # so that one read means one scope.
  #
  # Acceptance criteria:
  # - A first portfolio in TRY: 1250 TRY in, 10 units of a TRY fund at 100
  #   TRY, now 120 TRY; a EUR portfolio: 1000 EUR in, 10 units at 100 EUR, now
  #   110 EUR. At 1.25 TRY a euro throughout, the first fund made 160 EUR and
  #   the second 100 EUR.
  # - view= and portfolio_id= are ignored, as on GET /api/v1/valuation.
  test "everything is in euros over every account, whatever the first portfolio or the query is" do
    [start, today] = [day(-10), day(0)]
    put_rate!("TRY", day(-11), "1.25")

    lira = base_world(name: "Lira", currency: "TRY")
    lira_fund = create_security!(name: "Lira Fund", ticker: "LRF", currency: "TRY")
    deposit!(lira, "1250", start, currency: "TRY")
    buy!(lira, lira_fund, quantity: "10", price: "100", date: start, currency: "TRY")
    put_quotes!(lira_fund, [{start, "100"}, {today, "120"}])

    euro = base_world(name: "Euro")
    euro_fund = create_security!(name: "Euro Fund", ticker: "EUF")
    deposit!(euro, "1000", start)
    buy!(euro, euro_fund, quantity: "10", price: "100", date: start)
    put_quotes!(euro_fund, [{start, "100"}, {today, "110"}])

    plain = api_data(@of_all)
    assert {plain["base_currency"], plain["totals"]["result"]} == {"EUR", "260"}

    assert Enum.map(plain["positions"], &{&1["name"], &1["contribution"]}) ==
             [{"Lira Fund", "160"}, {"Euro Fund", "100"}]

    narrow = view_over!([euro.depot], [euro.cash])
    scoped = api_data(@of_all <> "?view=#{narrow.id}&portfolio_id=#{euro.portfolio.id}")
    assert Map.delete(scoped, "as_of") == Map.delete(plain, "as_of")
  end

  # User story (#1055, ADR-0051 §10):
  # As the operator's agent reading a period that holds a deposit made before
  # the instance had any rate for its currency,
  # I want the performance and the contribution reads to name the account,
  # so that I report what its first rate brought into the result neither as a
  # currency gain nor as a return.
  #
  # Acceptance criteria:
  # - 2000 TRY paid in on 07-14, the first rate (0.8 a euro) stored for 08-01:
  #   every form of both reads names the account with its balance in TRY, the
  #   18 days it counted zero, and the first rate's date.
  # - A window that ends before the first rate answers first_rate_date null
  #   and unvalued_through_end true.
  # - The result is 2500, all of it in remainder.unrated_value and none of it in
  #   cash_currency_effect. Every form of the performance read names the same
  #   amount as unrated_value beside a ttwror of 0, and its basis says so
  #   (#1690).
  test "names a cash account held before its first rate, on both reads and in both forms" do
    year = Clock.today().year - 1
    world = base_world(cash_name: "Giro")
    lira = cash!(world.portfolio, "Tagesgeld TRY", "TRY")
    deposit!(world, "1000", Date.new!(year, 7, 1))
    deposit!(%{world | cash: lira}, "2000", Date.new!(year, 7, 14), currency: "TRY")
    put_rate!("TRY", Date.new!(year, 8, 1), "0.8")
    view = view_over!([world.depot], [world.cash, lira])

    named = %{
      "cash_account_id" => lira.id,
      "name" => "Tagesgeld TRY",
      "currency_code" => "TRY",
      "balance" => "2000",
      "unvalued_days" => 18,
      "unvalued_reason" => "no_rate",
      "unvalued_through_end" => false,
      "first_rate_date" => "#{year}-08-01"
    }

    unrated = %{named | "unvalued_through_end" => true, "first_rate_date" => nil}

    for read <- ["?", "/contribution?"],
        path <- [
          of_portfolio(world, read),
          of_portfolio(world, read) <> "view=#{view.id}&",
          of_view(view, read)
        ] do
      assert {path, api_data(path <> "year=#{year}")["unvalued_cash_accounts"]} ==
               {path, [named]}

      july = api_data(path <> "from=#{year}-07-01&to=#{year}-07-31")
      assert {path, july["unvalued_cash_accounts"]} == {path, [unrated]}
    end

    contribution = api_data(of_portfolio(world) <> "?year=#{year}")
    assert contribution["remainder"] == %{@no_remainder | "unrated_value" => "2500"}
    assert contribution["totals"]["result"] == "2500"
    assert contribution["positions"] == []

    for path <- [of_portfolio(world, "?"), of_view(view, "?"), "/api/v1/performance?"] do
      performance = api_data(path <> "year=#{year}")
      figures = ~w(result unrated_value invested_capital wealth_multiple ttwror)

      assert {path, Enum.map(figures, &performance[&1])} ==
               {path, ["2500", "2500", "3500", "1", "0"]}

      assert performance["computation_basis"]["gaps"] =~ "unrated_value", path
    end
  end

  # User story (FR-41, ADR-0051 §6):
  # As the operator's agent sending a wrong id or period,
  # I want the performance read's answers,
  # so that one error contract covers the whole family.
  #
  # Acceptance criteria:
  # - An unknown or malformed portfolio or view, and an unknown view= on a
  #   portfolio, are 404; a malformed view= is a 422 on view.
  # - An unknown period, a malformed year, and a half-given or backwards range
  #   are a 422 on period, in all three forms.
  test "answers the performance read's errors" do
    w = world!()
    view = view!("Error View", :all)

    for path <- [
          "/api/v1/portfolios/999999/performance/contribution",
          "/api/v1/portfolios/abc/performance/contribution",
          of_portfolio(w) <> "?view=999999",
          "/api/v1/views/999999/performance/contribution",
          "/api/v1/views/abc/performance/contribution"
        ] do
      body = api_conn() |> get(path) |> json_response(404)
      assert {path, body} == {path, %{"errors" => %{"detail" => "not found"}}}
    end

    assert api_errors(of_portfolio(w) <> "?view=abc") == %{"view" => ["is invalid"]}

    for form <- [of_portfolio(w), of_view(view), @of_all],
        query <- [
          "?period=2w",
          "?year=abc",
          "?from=2025-01-01",
          "?from=2025-05-01&to=2025-01-01",
          "?from=2025-13-01&to=2025-12-31"
        ] do
      assert {form <> query, api_errors(form <> query)} ==
               {form <> query, %{"period" => ["is invalid"]}}
    end
  end

  # User story (FR-41, ADR-0051 §6):
  # As the operator's agent reading a view's contribution while the operator
  # deletes that view,
  # I want the read to answer not found,
  # so that the race costs me one round trip and never a server error.
  #
  # Acceptance criteria:
  # - A view deleted after the request looked it up and before the
  #   contribution loads it is a 404, narrowing a portfolio and across them.
  test "a view deleted during the read is a 404 in both forms" do
    w = world!()

    for form <- [&(of_portfolio(w) <> "?view=#{&1.id}"), &of_view/1] do
      view = view_over!([w.depot], [w.cash])

      {conn, deleted} =
        Interleave.run(
          &(&1.query =~ ~s(FROM "views")),
          fn -> Buckets.delete_view(Actor.owner_ui(), view) end,
          fn -> get(api_conn(), form.(view)) end
        )

      assert {:ok, _view} = deleted
      assert json_response(conn, 404) == %{"errors" => %{"detail" => "not found"}}
    end
  end
end
