defmodule PortfolixirWeb.Api.V1.MergeFifoRestatementTest do
  # The realized gains the app reads are FIFO, one queue per security across
  # every depot (Portfolixir.Portfolios.RealizedGains over
  # Portfolixir.Ledger.TradeMatcher). A security merge pools two queues, so
  # it can restate them; a depot merge cannot. The merge previews state what
  # each does, over the API and on the page. Every name and amount is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  setup %{conn: conn} do
    api =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("content-type", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Restatement",
        base_currency_code: "EUR"
      })

    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: "Broker cash",
        currency_code: "EUR"
      })

    %{api: api, ui: conn, portfolio: portfolio, cash: cash}
  end

  # The duplicate ADR-0050 §1 names: the source holds a January lot, the
  # target a February lot and a March sale, in one depot. FIFO over the
  # target alone: the March sale consumes the February lot (10 x 150 -
  # 10 x 200 = -500). FIFO over the pooled queue after the merge: it
  # consumes the January lot instead (10 x 150 - 10 x 100 = +500).
  defp security_merge_world!(ctx) do
    depot = depot!(ctx, "Depot 1")
    target = security!("Harbour Fund")
    source = security!("Harbour Fund")

    trade!(ctx, depot, source, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, depot, target, "buy", "10", "200", ~D[2025-02-03])
    trade!(ctx, depot, target, "sell", "10", "150", ~D[2025-03-03])

    %{depot: depot, target: target, source: source}
  end

  # User story (security review 2026-10-12, K11):
  # As the operator or the agent about to merge a duplicate security,
  # I want the preview to state the FIFO realized gains per close year and
  # the open lots' cost of each security before and of the merged one after,
  # so that a merge that cannot be undone never moves the realized gains I
  # read without my having been shown it.
  #
  # Acceptance criteria:
  # - Each outcome of the security merge preview carries fifo_realized: per
  #   close year the source's, the target's and the merged realized result
  #   and the change, and the open lots' cost likewise, as decimal strings.
  # - The after-figure equals GET /api/v1/realized_gains right after the
  #   apply (ADR-0050 §16 invariant 12), per close year and in total.
  # - The holdings figures the preview states stay equal to the holdings
  #   read after the apply.
  test "security merge: the preview's FIFO after-figure is the realized gains read after the apply",
       ctx do
    w = security_merge_world!(ctx)

    before = realized!(ctx)
    preview = security_preview!(ctx, w.source, w.target)
    assert preview["choice_required"] == false
    assert preview["identity_choice_required"] == false
    outcome = preview["outcome_by_collapse_key_equal"]["false"]
    [position] = outcome["positions"]

    # Controls: the app reads -500 before, the preview's target-before agrees.
    assert Decimal.equal?(dec(before["summary"]["realized_total"]), dec("-500"))

    fifo = outcome["fifo_realized"]
    assert is_map(fifo), "the security merge preview states no FIFO realized gains"

    assert [%{"year" => 2025, "currency_code" => "EUR"} = year] = fifo["years"]
    assert year["source"] == nil
    assert Decimal.equal?(dec(year["target"]), dec("-500"))
    assert Decimal.equal?(dec(year["after"]), dec("500"))
    assert Decimal.equal?(dec(year["change"]), dec("1000"))

    # The open lots: the source's January lot before; the target's February
    # lot after. Realized and open cost move by the same amount.
    assert [%{"currency_code" => "EUR"} = open] = fifo["open_lots"]
    assert Decimal.equal?(dec(open["source"]), dec("1000"))
    assert Decimal.equal?(dec(open["target"]), dec("0"))
    assert Decimal.equal?(dec(open["after"]), dec("2000"))
    assert Decimal.equal?(dec(open["change"]), dec("1000"))
    assert fifo["unchanged"] == false

    # Both values of the choice state it (no pair here, so the same).
    assert preview["outcome_by_collapse_key_equal"]["true"]["fifo_realized"] == fifo
    assert preview["fifo_basis"] =~ "FIFO"

    apply_security_merge!(ctx, w.source, w.target, preview)
    after_merge = realized!(ctx)

    # Control: invariant 12 holds for the holdings figures the preview states.
    holding = holding!(ctx, w.depot, w.target)

    for field <- ["quantity", "cost_basis", "avg_cost"],
        do: assert(Decimal.equal?(dec(holding[field]), dec(position["after"][field])), field)

    promised = sum_after(fifo)
    read = dec(after_merge["summary"]["realized_total"])

    assert Decimal.equal?(promised, read),
           "preview promised FIFO realized after = #{promised}; " <>
             "GET /api/v1/realized_gains after the apply = #{read}"

    [%{"year" => 2025, "total" => year_total}] = after_merge["annual"]
    assert Decimal.equal?(dec(year_total), dec(year["after"]))
  end

  # User story (#1523, R-017; the ADR-0015 amendment's note of 2026-10-31):
  # As the agent previewing a security merge whose source holds a franc
  # share imported from a euro account and sold through the booking form,
  # while the franc moved against the euro,
  # I want the preview's basis to name both paths of the realized-gains
  # read,
  # so that I look for the euro figure the read answers (the cash the two
  # bookings moved) and not for the franc result converted at the sale's
  # date.
  #
  # Acceptance criteria (exact Decimal expectations, risk-tier; the franc
  # world of closed_trade_currency_test.exs on a duplicate security):
  # - The preview's after-figure, 153.39 CHF to the cent, equals the trades
  #   read's realized_pnl_abs after the apply.
  # - The realized-gains read after the apply reads realized_base 150.90
  #   EUR and realized_base_source settlement_legs, not 161.46 EUR.
  # - fifo_basis names both paths and the field that says which: today it
  #   names one ("converts them at each close date").
  # - No figure of the preview changes.
  test "security merge: the basis names both paths of the realized-gains read (franc world)",
       ctx do
    {:ok, _} =
      [{~D[2026-07-11], "0.94"}, {~D[2026-10-21], "0.95"}]
      |> Enum.map(fn {date, rate} ->
        %{base_currency: "EUR", quote_currency: "CHF", date: date, rate: rate, source: "manual"}
      end)
      |> Fx.upsert_many()

    depot = depot!(ctx, "Franc Depot")
    source = franc_security!()
    target = franc_security!()

    # The imported buy: in the account's currency, its legs beside it.
    franc_trade!(ctx, depot, source,
      type: "buy",
      date: ~D[2026-07-11],
      quantity: "20",
      price: "50",
      fees: "4",
      currency_code: "EUR",
      security_amount: "940",
      settlement_amount: "1000",
      settlement_fx_rate: "1.063830",
      gross_amount: "1004"
    )

    # The booking-form sale in francs, settled in euros.
    franc_trade!(ctx, depot, source,
      type: "sell",
      date: ~D[2026-10-21],
      quantity: "20",
      price: "55",
      fees: "3.00",
      currency_code: "CHF",
      security_amount: "1100",
      settlement_amount: "1157.90",
      settlement_fx_rate: Decimal.div(Decimal.new("1157.90"), Decimal.new("1100")),
      gross_amount: "1154.90"
    )

    # The duplicate holds a later lot of its own, so the merge has two sides.
    franc_trade!(ctx, depot, target,
      type: "buy",
      date: ~D[2026-11-02],
      quantity: "5",
      price: "60",
      currency_code: "CHF",
      security_amount: "300",
      settlement_amount: "315.00",
      settlement_fx_rate: Decimal.div(Decimal.new("315.00"), Decimal.new("300")),
      gross_amount: "315.00"
    )

    preview = security_preview!(ctx, source, target)
    fifo = preview["outcome_by_collapse_key_equal"]["false"]["fifo_realized"]

    assert [%{"year" => 2026, "currency_code" => "CHF"} = year] = fifo["years"]
    assert Decimal.equal?(Decimal.round(dec(year["after"]), 2), dec("153.39"))

    basis = preview["fifo_basis"]

    for phrase <- ["realized_base_source", "settlement_legs", "close_date_rate"] do
      assert basis =~ phrase, "fifo_basis names no #{phrase}: #{basis}"
    end

    refute basis =~ "converts them at each close date"

    apply_security_merge!(ctx, source, target, preview)

    [closed] =
      ctx.api
      |> get("/api/v1/securities/#{target.id}/trades")
      |> json_response(200)
      |> get_in(["data", "closed_trades"])

    assert Decimal.equal?(dec(closed["realized_pnl_abs"]), dec(year["after"]))

    row =
      realized!(ctx)["trades"]
      |> Enum.find(&(&1["security_id"] == target.id))

    assert Decimal.equal?(dec(row["realized_base"]), dec("150.90"))
    assert row["realized_base_source"] == "settlement_legs"
  end

  # User story (#1585; ADR-0050 §16 invariant 12, ADR-0004's amendment of
  # 2026-12-03):
  # As the agent previewing a security merge where the target holds a sale
  # dated after today,
  # I want the preview's FIFO restatement to count a booking from its date,
  # as the realized-gains read does,
  # so that the realized gains promised today are the ones read right after
  # the apply.
  #
  # Acceptance criteria:
  # - The source bought 10 at 100 in January, the target 10 at 200 in
  #   February and has a sale of 10 at 150 dated tomorrow.
  # - fifo_realized lists no close year and is unchanged, and fifo_basis
  #   says a booking dated after today is in no figure; GET
  #   /api/v1/realized_gains reads 0 before the apply and right after it,
  #   the sum of the preview's after-figures.
  test "security merge: a sale dated after today is in no FIFO figure, as in the read", ctx do
    depot = depot!(ctx, "Depot 1")
    target = security!("Harbour Fund")
    source = security!("Harbour Fund")
    trade!(ctx, depot, source, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, depot, target, "buy", "10", "200", ~D[2025-02-03])
    trade!(ctx, depot, target, "sell", "10", "150", Date.add(Portfolixir.Clock.today(), 1))

    assert Decimal.equal?(dec(realized!(ctx)["summary"]["realized_total"]), dec("0"))
    preview = security_preview!(ctx, source, target)
    fifo = preview["outcome_by_collapse_key_equal"]["false"]["fifo_realized"]

    assert fifo["years"] == []
    assert fifo["unchanged"] == true
    assert preview["fifo_basis"] =~ "one dated after today is in no figure"

    apply_security_merge!(ctx, source, target, preview)
    read = dec(realized!(ctx)["summary"]["realized_total"])

    assert Decimal.equal?(sum_after(fifo), read),
           "preview promised FIFO realized after = #{sum_after(fifo)}; " <>
             "GET /api/v1/realized_gains after the apply = #{read}"
  end

  # User story (security review 2026-10-12, K11):
  # As the operator reading the merge preview,
  # I want the change it states to be the change the app's realized gains
  # make,
  # so that the headline realized figure moves only by what I was shown.
  #
  # Acceptance criteria:
  # - The sum of the preview's per-year changes equals the change of
  #   GET /api/v1/realized_gains across the apply.
  test "security merge: the app's realized gains change only by what the preview states", ctx do
    w = security_merge_world!(ctx)

    before = realized!(ctx)
    preview = security_preview!(ctx, w.source, w.target)
    fifo = preview["outcome_by_collapse_key_equal"]["false"]["fifo_realized"]
    assert is_map(fifo), "the security merge preview states no FIFO realized gains"

    stated_change =
      Enum.reduce(fifo["years"], Decimal.new(0), &Decimal.add(&2, dec(&1["change"])))

    apply_security_merge!(ctx, w.source, w.target, preview)
    after_merge = realized!(ctx)

    actual_change =
      Decimal.sub(
        dec(after_merge["summary"]["realized_total"]),
        dec(before["summary"]["realized_total"])
      )

    assert Decimal.equal?(stated_change, actual_change),
           "preview states a realized change of #{stated_change}; the app's realized " <>
             "gains moved by #{actual_change} " <>
             "(#{before["summary"]["realized_total"]} -> #{after_merge["summary"]["realized_total"]})"
  end

  # User story (security review 2026-10-12, K11):
  # As the operator merging two depots,
  # I want the depot preview to name its realized column for the moving
  # average it is and to say the FIFO realized gains do not change,
  # so that two figures called "realized" are never read as one.
  #
  # Acceptance criteria:
  # - positions_basis names realized_result a moving-average result and
  #   says the FIFO realized gains do not change, the queue belonging to
  #   the security.
  # - GET /api/v1/realized_gains reads the same before and after the apply.
  test "depot merge: the preview says FIFO realized gains do not change, and they do not", ctx do
    target = depot!(ctx, "Depot T")
    source = depot!(ctx, "Depot S")
    security = security!("Meridian Fund")

    trade!(ctx, source, security, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, target, security, "buy", "10", "200", ~D[2025-02-03])
    trade!(ctx, target, security, "sell", "10", "150", ~D[2025-03-03])

    before = realized!(ctx)

    preview =
      ctx.api
      |> get("/api/v1/securities_accounts/#{source.id}/merge_preview?target_id=#{target.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert preview["choice_required"] == false
    [position] = preview["outcome_by_collapse_key_equal"]["false"]["positions"]
    assert position["security_id"] == security.id

    assert preview["positions_basis"] =~ "moving-average result"
    assert preview["positions_basis"] =~ "FIFO realized gains"
    assert preview["positions_basis"] =~ "do not change"

    assert %{"already_applied" => false} =
             ctx.api
             |> post("/api/v1/securities_accounts/#{source.id}/merge", %{
               target_id: target.id,
               plan_digest: preview["plan_digest"]
             })
             |> json_response(201)

    after_merge = realized!(ctx)

    assert Decimal.equal?(
             dec(after_merge["summary"]["realized_total"]),
             dec(before["summary"]["realized_total"])
           )
  end

  # User story (security review 2026-10-12, K11):
  # As the operator merging two depots on the page,
  # I want the realized column named for its moving average, and a line
  # saying the FIFO realized gains do not change,
  # so that I do not take the column for the realized gains the Income page
  # and the Trades tab read.
  #
  # Acceptance criteria:
  # - The column and the phone line read "Realized (moving avg.)"; no
  #   "Realized gain/loss" stands in the positions.
  # - The basis line says the FIFO realized gains do not change.
  test "depot merge dialog: the realized column is the moving average, FIFO unchanged", ctx do
    target = depot!(ctx, "Depot T")
    source = depot!(ctx, "Depot S")
    security = security!("Meridian Fund")

    trade!(ctx, source, security, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, target, security, "buy", "10", "200", ~D[2025-02-03])

    {:ok, view, _html} = live(ctx.ui, "/portfolios")
    view |> element("#account-kebab-#{source.id}") |> render_click()
    view |> element("#account-row-menu-#{source.id} [data-role='menu-merge']") |> render_click()

    view
    |> element("#merge-dialog form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})

    view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()

    html = view |> element("#merge-dialog") |> render()

    assert has_element?(view, "#merge-dialog table.merge-positions th", "Realized (moving avg.)")

    assert has_element?(
             view,
             "#merge-dialog [data-role='merge-position-line']",
             "Realized (moving avg.)"
           )

    refute html =~ "Realized gain/loss"
    assert html =~ "Realized gains by FIFO"
    assert html =~ "do not change"
  end

  # User story (security review 2026-10-12, K11):
  # As the operator merging two depots whose bookings are equal,
  # I want the depot preview's FIFO sentence to name the one choice that
  # does move the queue,
  # so that "remove as duplicates" is never shown beside a sentence saying
  # the FIFO realized gains cannot change.
  #
  # Acceptance criteria:
  # - With equal bookings (choice_required true), positions_basis says the
  #   FIFO realized gains do not change unless equal bookings are removed
  #   as duplicates, which takes them out of the queue.
  # - The dialog's basis line says the same.
  test "depot merge with equal bookings: the FIFO sentence names the duplicate removal", ctx do
    target = depot!(ctx, "Depot T")
    source = depot!(ctx, "Depot S")
    security = security!("Meridian Fund")

    trade!(ctx, source, security, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, target, security, "buy", "10", "100", ~D[2025-01-02])
    trade!(ctx, target, security, "buy", "5", "100", ~D[2025-02-03])

    preview =
      ctx.api
      |> get("/api/v1/securities_accounts/#{source.id}/merge_preview?target_id=#{target.id}")
      |> json_response(200)
      |> Map.fetch!("data")

    assert preview["choice_required"] == true

    assert preview["positions_basis"] =~
             "do not change unless equal bookings are removed as duplicates, which takes " <>
               "them out of the queue"

    {:ok, view, _html} = live(ctx.ui, "/portfolios")
    view |> element("#account-kebab-#{source.id}") |> render_click()
    view |> element("#account-row-menu-#{source.id} [data-role='menu-merge']") |> render_click()

    view
    |> element("#merge-dialog form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})

    view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()

    assert view
           |> element("#merge-dialog .merge-basis", "Realized gains by FIFO")
           |> render()
           |> Floki.parse_fragment!()
           |> Floki.text() =~
             "do not change unless equal bookings are removed as duplicates, which takes them " <>
               "out of the queue"
  end

  # User story (security review 2026-10-12, K11):
  # As the operator confirming a security merge on the page,
  # I want step 2 to state the FIFO realized gains per close year and the
  # open lots' cost, before and after, under the holdings,
  # so that I confirm from the figure the merge restates.
  #
  # Acceptance criteria:
  # - Step 2 carries the "Realized gains (FIFO)" block with the close year,
  #   source · target → afterwards and the change, and the open lots' row.
  test "security merge dialog: step 2 states the FIFO realized gains the merge restates", ctx do
    w = security_merge_world!(ctx)

    to_security_preview(ctx, w.source, w.target)
    |> then(fn view ->
      html = view |> element("#security-merge-dialog") |> render()

      # Control: step 2, the preview the operator confirms from.
      assert html =~ "Holdings afterwards"
      assert has_element?(view, "#security-merge-dialog [data-role='merge-confirm']")

      assert has_element?(
               view,
               "#security-merge-dialog [data-role='merge-fifo'] .merge-block-head",
               "Realized gains (FIFO)"
             )

      row =
        view
        |> element("#security-merge-dialog [data-role='merge-fifo-year'][data-year='2025']")
        |> render()

      assert row =~ "-500.00"
      assert row =~ "500.00"
      assert row =~ "+1,000.00"

      open = view |> element("#security-merge-dialog [data-role='merge-fifo-open']") |> render()
      assert open =~ "1,000.00 + 0.00"
      assert open =~ "2,000.00"
    end)
  end

  # User story (security review 2026-10-12, K11):
  # As the operator merging a duplicate whose lots do not interleave,
  # I want one line saying the FIFO realized gains do not change,
  # so that a table of zeros does not stand where nothing moves.
  #
  # Acceptance criteria:
  # - The preview's fifo_realized says unchanged true; the page shows the
  #   one line in place of the table.
  test "a security merge that moves no FIFO figure says so in one line", ctx do
    depot = depot!(ctx, "Depot 1")
    target = security!("Harbour Fund")
    source = security!("Harbour Fund")

    trade!(ctx, depot, target, "buy", "10", "200", ~D[2025-02-03])
    trade!(ctx, depot, target, "sell", "10", "150", ~D[2025-03-03])
    trade!(ctx, depot, source, "buy", "10", "100", ~D[2025-04-01])

    preview = security_preview!(ctx, source, target)
    fifo = preview["outcome_by_collapse_key_equal"]["false"]["fifo_realized"]
    assert is_map(fifo), "the security merge preview states no FIFO realized gains"
    assert fifo["unchanged"] == true

    # unchanged says what it compares: the amounts, not which lot a sale
    # closes (the source's later lot can stand open in the target's place).
    assert preview["fifo_basis"] =~
             "unchanged: no realized amount and no open cost moves; which lot a sale closes, " <>
               "and with it holding periods and annualized returns, may"

    view = to_security_preview(ctx, source, target)

    assert has_element?(
             view,
             "#security-merge-dialog [data-role='merge-fifo']",
             "Realized gains (FIFO): no realized amount and no open cost moves; which lot a " <>
               "sale closes, and with it holding periods and annualized returns, may."
           )

    refute has_element?(view, "#security-merge-dialog [data-role='merge-fifo'] table")
  end

  # -- helpers ------------------------------------------------------------------

  # User story (#1198, Sprint 21 α3; the ADR-0015 amendment of 2026-10-09,
  # point 3):
  # As the operator about to merge a duplicate dollar security whose pooled
  # queue would close a lot that has no leg in the sale's currency,
  # I want the preview to count that closed trade as unavailable, outside
  # every sum, rather than add euros under a dollar code,
  # so that the restatement I am shown is the realized gains I will read.
  #
  # Acceptance criteria:
  # - The source holds a lot booked in EUR without legs, the target a sale
  #   of it in USD with its legs. After the merge the sale closes that lot:
  #   no year is restated (the trade is in no sum), unavailable_trades reads
  #   source 0, target 0, after 1, and unchanged is false.
  test "security merge: a pooled trade without its leg is counted unavailable, never summed",
       ctx do
    depot = depot!(ctx, "Depot Dollar")

    {:ok, target} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Harbour Dollar",
        currency_code: "USD",
        asset_class: "etf"
      })

    {:ok, source} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Harbour Dollar",
        currency_code: "USD",
        asset_class: "etf"
      })

    trade!(ctx, depot, source, "buy", "10", "80", ~D[2025-01-02])

    {:ok, _sale} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: ctx.cash.id,
        security_id: target.id,
        type: "sell",
        date: ~D[2025-03-03],
        quantity: "10",
        price: "120",
        currency_code: "USD",
        security_amount: "1200",
        settlement_amount: "960",
        settlement_fx_rate: "0.8",
        gross_amount: "960"
      })

    preview = security_preview!(ctx, source, target)
    fifo = preview["outcome_by_collapse_key_equal"]["false"]["fifo_realized"]

    assert fifo["years"] == []
    assert fifo["unavailable_trades"] == %{"source" => 0, "target" => 0, "after" => 1}
    assert fifo["unchanged"] == false

    # User story (#1198, Sprint 21 α3; the amendment's D-5, "α3's
    # unavailable state appears in the preview's after-figure, named"):
    # As the operator confirming that merge on the page,
    # I want the restatement to name the sale that becomes not convertible,
    # with the count on each side,
    # so that a change the table shows is never a trade that left every sum
    # without my being told.
    #
    # Acceptance criteria:
    # - Under the restatement, one sentence in the realized facet's words:
    #   afterwards 1 sale is not convertible and in no sum, before 0 on the
    #   source and 0 on the target.
    view = to_security_preview(ctx, source, target)

    assert view
           |> element("#security-merge-dialog [data-role='merge-fifo-unavailable']")
           |> render()
           |> Floki.parse_fragment!()
           |> Floki.text()
           |> String.replace(~r/\s+/, " ")
           |> String.trim() ==
             "Afterwards 1 sale is not convertible — a buy it closes has no figure in the " <>
               "sale's currency — and is in no sum above; before, source 0 · target 0."
  end

  defp to_security_preview(ctx, source, target) do
    {:ok, view, _html} = live(ctx.ui, "/securities")

    view
    |> element(
      ~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{source.id}"])
    )
    |> render_click()

    view |> element("#row-menu-#{source.id} [data-role='menu-merge']") |> render_click()

    view
    |> element("#security-merge-dialog form[data-role='merge-search']")
    |> render_change(%{merge: %{q: target.name}})

    view
    |> element("#security-merge-dialog form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})

    view |> element("#security-merge-dialog [data-role='merge-continue']") |> render_click()
    view
  end

  defp sum_after(fifo) do
    Enum.reduce(fifo["years"], Decimal.new(0), fn year, acc ->
      case year["after"] do
        nil -> acc
        value -> Decimal.add(acc, dec(value))
      end
    end)
  end

  defp realized!(ctx) do
    ctx.api |> get("/api/v1/realized_gains") |> json_response(200) |> Map.fetch!("data")
  end

  defp security_preview!(ctx, source, target) do
    ctx.api
    |> get("/api/v1/securities/#{source.id}/merge_preview?target_id=#{target.id}")
    |> json_response(200)
    |> Map.fetch!("data")
  end

  defp apply_security_merge!(ctx, source, target, preview) do
    assert %{"already_applied" => false} =
             ctx.api
             |> post("/api/v1/securities/#{source.id}/merge", %{
               target_id: target.id,
               plan_digest: preview["plan_digest"]
             })
             |> json_response(201)
  end

  defp holding!(ctx, depot, security) do
    ctx.api
    |> get("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")
    |> json_response(200)
    |> Map.fetch!("data")
    |> Enum.find(&(&1["securities_account_id"] == depot.id and &1["security_id"] == security.id))
  end

  defp depot!(ctx, name) do
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: ctx.cash.id,
        name: name
      })

    depot
  end

  defp security!(name) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        currency_code: "EUR",
        asset_class: "etf"
      })

    security
  end

  defp trade!(ctx, depot, security, type, quantity, price, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: ctx.cash.id,
        security_id: security.id,
        type: type,
        date: date,
        quantity: quantity,
        price: price,
        currency_code: "EUR"
      })

    tx
  end

  defp franc_security! do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Lakeside Turbines AG",
        currency_code: "CHF",
        asset_class: "equity"
      })

    security
  end

  defp franc_trade!(ctx, depot, security, opts) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        Map.merge(
          %{
            portfolio_id: ctx.portfolio.id,
            securities_account_id: depot.id,
            cash_account_id: ctx.cash.id,
            security_id: security.id
          },
          Map.new(opts)
        )
      )

    tx
  end

  defp dec(nil), do: flunk("expected a decimal string, got nil")
  defp dec(value) when is_binary(value), do: Decimal.new(value)
end
