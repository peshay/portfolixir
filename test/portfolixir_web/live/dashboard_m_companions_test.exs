defmodule PortfolixirWeb.DashboardMCompanionsTest do
  # The M's companions (ADR-0062's amendment of 2026-12-03, point 1; the
  # content table of board `ux-design-2026-12-03-sprint33-i63` 02, column
  # M; Sprint 34 C4): „Gesamtwert“ M is its S and three companions, the
  # period's result, IRR and the cash quote, the old Overview's strip
  # cells; „Snapshots“ M its S with the snapshot's name and the frozen
  # holdings' return, the costs since and what is left out; „Kennzahlen“ M
  # its S and the period's result, TTWROR and IRR; „Kennzahlen des
  # Portfolios“ M the volatility with its basis, and the maximum drawdown
  # and the risk-adjusted return (Sprint 39 R3). Each part in its slot
  # (`data-slot`), one markup at every width. Every companion is a figure
  # the kind's read already makes (ADR-0062, Ladder), compared here with
  # the route that answers it for the same scope (Everything) and period
  # (the dashboard's 1J), on the review seed
  # (priv/demo/finding_surfaces_seed.exs). What the browser makes of it
  # (nothing cut at the tile's bottom, #1358) is measured by
  # test/browser/dashboard_lines_test.exs. Synthetic data only.
  #
  # async: false, group: :dashboards -- the review seed and the stored
  # dashboards share the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO
  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Format

  @seed "priv/demo/finding_surfaces_seed.exs"
  @kinds ~w(total_value snapshots wealth_key_figures key_figures)

  setup %{conn: conn} do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end

    layout =
      @kinds
      |> Enum.with_index()
      |> Enum.map(fn {kind, i} ->
        %{"kind" => kind, "size" => "M", "col" => 1 + rem(i, 2) * 6, "row" => 1 + div(i, 2) * 2}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Begleiter", "layout" => layout})

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    render_async(view)
    %{doc: view |> render() |> Floki.parse_document!()}
  end

  defp api(path) do
    build_conn()
    |> put_req_header("accept", "application/json")
    |> put_req_header("authorization", "Bearer test-api-token")
    |> get(path)
    |> json_response(200)
    |> Map.fetch!("data")
  end

  # GET /api/v1/performance with the parameters the dashboard's 1J reads
  # for `kind`, as the route takes them.
  defp performance(kind) do
    {:ok, params} = Widgets.source_params(kind, "1y", Clock.today())
    api("/api/v1/performance?" <> URI.encode_query(params))
  end

  defp d(value), do: Decimal.new(value)
  defp pct(value), do: Format.signed_percent(d(value)) <> "%"

  defp result(perf),
    do:
      perf["end_value"]
      |> d()
      |> Decimal.sub(d(perf["start_value"]))
      |> Decimal.sub(d(perf["net_external_flows"]))

  # The M of `kind`: its slots' text as it reads (a screen reader's words
  # left out) and its companions, each by its role: {label, figure}.
  defp m(doc, kind) do
    [section] = Floki.find(doc, "section[data-widget-kind='#{kind}'][data-size='M']")

    slot = fn name ->
      case Floki.find(section, "[data-slot='#{name}']") do
        [] -> nil
        nodes -> nodes |> Floki.filter_out(".visually-hidden") |> text()
      end
    end

    companions =
      for cell <- Floki.find(section, "[data-slot='companions'] .widget-companions__cell"),
          into: %{} do
        {hd(Floki.attribute(cell, "data-role")),
         {text(Floki.find(cell, "dt")), text(Floki.find(cell, "dd"))}}
      end

    %{
      section: section,
      figure: slot.("figure"),
      line: slot.("line"),
      companions: companions,
      links: Floki.find(section, "[data-slot='footer'] a"),
      compact: Floki.find(section, "[data-form='compact']")
    }
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/u, " ") |> String.trim()

  # User story (the amendment of 2026-12-03, point 1; table row
  # „Gesamtwert“, M):
  # As the operator who reads „Gesamtwert“ at M,
  # I want the total, the period's TTWROR and beside them the period's
  # result, IRR and cash quote, as the old Overview's strip showed them,
  # so that the tile answers what the strip answered.
  #
  # Acceptance criteria:
  # - The figure is the total with its currency (GET /api/v1/valuation);
  #   the line the period's TTWROR (GET /api/v1/performance over 1J).
  # - Three companions: „Ergebnis · 1J“, the read's end value less its
  #   start value and net flows; „IRR · 1J“, its IRR; „Cashquote“, the
  #   valuation's cash quote. One markup, no compact form.
  # - The footer: what the total leaves out in the S's brief words, and
  #   the one link into Wealth.
  test "„Gesamtwert“ at M: the total, the TTWROR, the result, IRR and cash quote", %{doc: doc} do
    m = m(doc, "total_value")
    valuation = api("/api/v1/valuation")
    perf = performance("total_value")

    assert m.figure == Format.money(d(valuation["total_with_cash"])) <> " EUR"
    assert m.line == pct(perf["ttwror"]) <> " TTWROR · 1J"

    assert m.companions == %{
             "total-result" =>
               {"Ergebnis · 1J", Format.signed_decimal(result(perf), 2) <> " EUR"},
             "total-irr" => {"IRR · 1J", pct(perf["irr"])},
             "total-cash-quote" =>
               {"Cashquote", Format.percent(d(valuation["cash_quote"])) <> " %"}
           }

    # The seed's figures, as the board's table names the cells. Since
    # Sprint 40 S3 (review seed step 27) the result is 800.00 lower: Depot
    # Süd's euro deposit counts as a flow, while the dollar shares it bought
    # are left out of the value, as the seed stores no USD rate („Nicht
    # alles enthalten“ below says so). The IRR moves with it (+9,4 % before).
    assert m.companions["total-result"] == {"Ergebnis · 1J", "+6.548,65 EUR"}
    assert m.companions["total-irr"] == {"IRR · 1J", "+8,4%"}

    assert text(Floki.find(m.section, "[data-role='wealth-card-excluded-brief']")) ==
             "Nicht alles enthalten"

    assert m.compact == [], "an M draws one form"
    assert [link] = m.links
    assert text(link) == "In Vermögen →"
  end

  # User story (table row „Snapshots“, M):
  # As the operator who reads „Snapshots“ at M,
  # I want the real return since the latest snapshot, its date and name,
  # and beside it what the frozen holdings returned, the trading costs
  # since and what the comparison leaves out,
  # so that the M says more than its S, not only a name.
  #
  # Acceptance criteria:
  # - The figure is the real TTWROR since the latest snapshot; the line
  #   „seitdem“, its date and its name, the name in a name slot.
  # - Three companions from the comparison
  #   (GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison):
  #   „Eingefroren“, the snapshot's return; „Kosten seitdem“, its
  #   transaction costs; „Ausgelassen“, how many securities it could not
  #   value.
  # - The footer's one link „Vergleichen →“. One markup, no compact form.
  test "„Snapshots“ at M: the return since, the frozen return, the costs and what is left out",
       %{doc: doc} do
    m = m(doc, "snapshots")
    [latest | _older] = api("/api/v1/snapshots")["snapshots"]
    portfolio = Portfolios.first_portfolio()
    cmp = api("/api/v1/portfolios/#{portfolio.id}/snapshots/#{latest["id"]}/comparison")
    as_of = Format.date(Date.from_iso8601!(latest["as_of"]))
    left_out = length(cmp["gaps"]["unvalued_securities"])

    assert m.figure == pct(cmp["real_ttwror"])
    assert m.line == "seitdem · #{as_of} · #{latest["name"]}"
    assert text(Floki.find(m.section, "[data-slot='line'] [data-name-slot]")) == latest["name"]

    assert m.companions == %{
             "snapshots-frozen" => {"Eingefroren", pct(cmp["snapshot_return"])},
             "snapshots-costs" =>
               {"Kosten seitdem", Format.money(d(cmp["transaction_costs"])) <> " EUR"},
             "snapshots-left-out" =>
               {"Ausgelassen",
                if(left_out == 1, do: "1 Wertpapier", else: "#{left_out} Wertpapiere")}
           }

    assert m.compact == [], "an M draws one form"
    assert [link] = m.links
    assert text(link) == "Vergleichen →"
  end

  # User story (table row „Kennzahlen“, M; #1358: „Kennzahlen“ M cut its
  # TTWROR and IRR at the tile's bottom):
  # As the operator who reads „Kennzahlen“ at M,
  # I want the total incl. cash, its split, and the period's result, TTWROR
  # and IRR as companions in their slots,
  # so that every figure stands whole in the tile.
  #
  # Acceptance criteria:
  # - The figure is the total incl. cash with its currency; the line its
  #   split into securities and cash (GET /api/v1/valuation), in words, as
  #   the board's M draws it.
  # - Three companions from GET /api/v1/performance over 1J: „Ergebnis ·
  #   1J“, „TTWROR · 1J“, „IRR · 1J“. One markup, no compact form.
  # - The footer's one link „Ganze Ansicht →“.
  test "„Kennzahlen“ at M: the total, its split, and the result, TTWROR and IRR in their slots",
       %{doc: doc} do
    m = m(doc, "wealth_key_figures")
    valuation = api("/api/v1/valuation")
    perf = performance("wealth_key_figures")

    assert m.figure == Format.money(d(valuation["total_with_cash"])) <> " EUR"

    assert m.line ==
             "Wertpapiere #{Format.money(d(valuation["total_value"]))} · " <>
               "Cash #{Format.money(d(valuation["total_cash"]))}"

    assert m.companions == %{
             "kf-result" => {"Ergebnis · 1J", Format.signed_decimal(result(perf), 2) <> " EUR"},
             "kf-ttwror" => {"TTWROR · 1J", pct(perf["ttwror"])},
             "kf-irr" => {"IRR · 1J", pct(perf["irr"])}
           }

    assert m.compact == [], "an M draws one form"
    assert [link] = m.links
    assert text(link) == "Ganze Ansicht →"
  end

  # User story (ADR-0062's amendment of 2026-12-08, point 2, table row
  # „Kennzahlen des Portfolios“, M; board ux-design-2026-12-10-sprint39/02,
  # rule 3, „eine Zahl führt“; Sprint 39 R3):
  # As the operator who reads „Kennzahlen des Portfolios“ at M,
  # I want the volatility as the figure with its basis on the line, and the
  # maximum drawdown and the risk-adjusted return as its companions,
  # so that one figure leads and the tile stands on the lines its row
  # neighbours share, where three equal figures stood side by side.
  #
  # Acceptance criteria:
  # - The figure is GET /api/v1/portfolios/:portfolio_id/risk's volatility
  #   over its window 365d for the widget's scope (Everything), as the tab
  #   formats it.
  # - The line states the figure's basis: „Volatilität p. a. · tägliche
  #   Renditen · 1J“.
  # - Two companions, named as the tab names them: „Max. Rückgang“, the
  #   read's max_drawdown over 365d; „Risikoadjustierte Rendite“, its
  #   risk_adjusted_return over 365d.
  # - One markup, no compact form; the footer's one link „Ganze Ansicht →“.
  test "„Kennzahlen des Portfolios“ at M: the volatility leads, its basis on the line",
       %{doc: doc} do
    m = m(doc, "key_figures")
    portfolio = Portfolios.first_portfolio()
    metrics = api("/api/v1/portfolios/#{portfolio.id}/risk")["metrics"]
    volatility = metrics["volatility"]["365d"]
    drawdown = metrics["max_drawdown"]["365d"]
    risk_adjusted = metrics["risk_adjusted_return"]["365d"]

    # The seed's year carries every figure: none refuses.
    for metric <- [volatility, drawdown, risk_adjusted], do: refute(metric["insufficient_data"])

    assert m.figure == Format.percent(d(volatility["value"])) <> " %"
    assert m.line == "Volatilität p. a. · tägliche Renditen · 1J"

    assert m.companions == %{
             "risk-m-max-drawdown" =>
               {"Max. Rückgang",
                Format.plain_signed_decimal(Decimal.mult(d(drawdown["value"]), 100), 1) <> " %"},
             "risk-m-risk-adjusted-return" =>
               {"Risikoadjustierte Rendite", Format.plain_decimal(d(risk_adjusted["value"]), 2)}
           }

    assert m.compact == [], "an M draws one form"
    assert [link] = m.links
    assert text(link) == "Ganze Ansicht →"
  end
end
