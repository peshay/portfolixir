defmodule Portfolixir.Dashboards.WidgetsTest do
  # The widget registry (FR-60, ADR-0062 §1, §5). A kind is registered once,
  # in code, with its title, group, sizes, the one existing read it draws, its
  # period rule and whether it takes a view, and only with its compact form.
  # Keys are matched as strings; nothing here makes an atom.
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Periods
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Movers

  # Every kind in the catalogue's order: its key, its sizes (the families
  # smallest first, then „Zeile“ and `full`), its group and the German title
  # the boards draw.
  @registry [
    {"total_value", ~w(S M L), "overview", "Gesamtwert"},
    {"data_quality", ~w(S M L), "overview", "Datenqualität"},
    {"due", ~w(S M), "overview", "Fällig"},
    {"off_target", ~w(S M L), "overview", "Abseits des Ziels"},
    {"performance", ~w(S L XL row full), "performance", "Wertentwicklung"},
    {"movers", ~w(S M L), "performance", "Tops und Flops"},
    {"monthly_returns", ~w(L row), "performance", "Rendite je Monat"},
    {"trading_activity", ~w(M L row), "performance", "Handelsaktivität"},
    {"snapshots", ~w(S M), "performance", "Snapshots"},
    {"allocation_drift", ~w(L), "allocation", "Allokation und Drift"},
    {"bitcoin_cycle", ~w(L XL row full), "analyses", "Bitcoin-Zyklus"},
    {"sale_review", ~w(L row), "analyses", "Verkaufsrückblick"},
    # The themes' kinds (I61).
    {"distance_to_high", ~w(L XL), "analyses", "Abstand zum Hoch"},
    {"crash_chart", ~w(L XL row), "risk", "Dips und Crashes"},
    {"dips", ~w(L XL), "risk", "Dips im Vergleich"},
    # The sections of the starters (I57): „Allokation & Ziele“,
    {"allocation", ~w(row), "allocation", "Allokation"},
    # „Snapshots“,
    {"snapshot_comparison", ~w(row), "performance", "Vergleich gegen einen Snapshot"},
    {"snapshot_list", ~w(row), "performance", "Snapshot-Liste"},
    # „Risiko“,
    {"own_rules", ~w(row), "risk", "Eigene Regeln"},
    {"key_figures", ~w(M row), "risk", "Risiko-Kennzahlen"},
    {"crash_section", ~w(row), "risk", "Crashes"},
    {"top_holdings", ~w(row), "risk", "Größte Einzelpositionen"},
    {"concentration", ~w(S row), "risk", "Klumpenrisiko"},
    {"asset_class_limits", ~w(row), "risk", "Anlageklassen-Obergrenzen"},
    # „Bestände“,
    {"wealth_key_figures", ~w(S M row), "overview", "Kennzahlen"},
    {"data_notes", ~w(row), "overview", "Datenhinweise"},
    {"contribution", ~w(L XL row), "performance", "Beitrag je Position"},
    {"positions", ~w(row), "overview", "Positionen"},
    {"cash_accounts", ~w(S row), "overview", "Verrechnungskonten"},
    # „Steuern“
    {"tax_budget", ~w(row), "tax", "Steuerfreier Verkaufsspielraum"},
    {"tax_statements", ~w(row), "tax", "Erfasste Abrechnungen"},
    # and „Prognosen“.
    {"prediction_calibration", ~w(row), "analyses", "Kalibrierung"},
    {"prediction_list", ~w(row), "analyses", "Alle Prognosen"},
    # The sections of „Cashflow“.
    {"income", ~w(row), "cashflow", "Erträge"},
    {"external_flows", ~w(row), "cashflow", "Ein- & Auszahlungen"},
    {"costs", ~w(row), "cashflow", "Kosten"},
    {"realized_gains", ~w(row), "cashflow", "Trades"},
    {"sale_hindsight", ~w(row), "cashflow", "Nach dem Verkauf"}
  ]

  # User story:
  # As the operator, or the agent I run, composing a dashboard,
  # I want every widget kind registered once with its sizes, its group and the
  # read it draws,
  # so that a layout can name a kind and the server knows what it shows.
  #
  # Acceptance criteria:
  # - The registry holds exactly the kinds of the table, in its order, each
  #   with those sizes and in that group; the groups are the catalogue's seven.
  # - Every kind is registered as drawing on a phone (ADR-0062 §1; since
  #   the amendment of 2026-12-10 a sized kind draws its size's content).
  # - Lookup is by string key; an unknown string, an atom or another term
  #   finds nothing.
  test "the registry holds every kind with its sizes and group" do
    registered = for kind <- Widgets.kinds(), do: {kind.key, kind.sizes, kind.group}
    assert registered == for({key, sizes, group, _german} <- @registry, do: {key, sizes, group})

    assert Widgets.keys() == Enum.map(@registry, &elem(&1, 0))
    assert Widgets.groups() == ~w(overview performance allocation risk analyses cashflow tax)

    for kind <- Widgets.kinds() do
      assert Widgets.fetch(kind.key) == {:ok, kind}, kind.key
      assert kind.compact == true, kind.key
      assert kind.group in Widgets.groups(), kind.key
    end

    for unknown <- ["total_values", "", :total_value, nil, %{"kind" => "movers"}] do
      assert Widgets.fetch(unknown) == :error, inspect(unknown)
    end
  end

  # User story:
  # As the operator, or the agent I run, composing a dashboard,
  # I want the sizes to be Apple's families, each a multiple of one unit and
  # of a fixed height, and „Zeile“ for a section of a screen,
  # so that a dashboard reads as calm rows, a native widget can later take the
  # same sizes, and a section reads as it does on its screen.
  #
  # Acceptance criteria (ADR-0062's amendment of 2026-11-25, point 3):
  # - S, M, L and XL are named small to extra large and drawn at a fixed
  #   height; „Zeile“ (`row`) spans the whole width, is no family and is as
  #   tall as its content; `full` is the full size, never placed.
  # - W and T, the names before, are no size any more.
  # - Each kind lists its families smallest first, no two of one area.
  test "a size has its columns and rows, its family and its height" do
    sizes = [
      {"S", {:ok, {3, 2}}, "small", "fixed"},
      {"M", {:ok, {6, 2}}, "medium", "fixed"},
      {"L", {:ok, {6, 4}}, "large", "fixed"},
      {"XL", {:ok, {12, 4}}, "extra large", "fixed"},
      {"row", {:ok, {12, 1}}, nil, "content"},
      {"full", :error, nil, nil},
      {"W", :error, nil, nil},
      {"T", :error, nil, nil},
      {nil, :error, nil, nil}
    ]

    assert Widgets.sizes() == ~w(S M L XL row full)

    known =
      for {size, _dimensions, _family, _height} <- sizes,
          do: {size, Widgets.dimensions(size), Widgets.family(size), Widgets.height(size)}

    assert known == sizes

    area = fn size ->
      {:ok, {width, height}} = Widgets.dimensions(size)
      width * height
    end

    for kind <- Widgets.kinds() do
      families = Enum.filter(kind.sizes, &Widgets.family/1)
      assert families == families |> Enum.sort_by(area) |> Enum.uniq_by(area), kind.key
    end
  end

  # User story (Sprint 41 F1; idea I67; ADR-0062's amendment of
  # 2026-12-13, the addition of 2026-12-15, point 6; board 04 A):
  # As the operator, or the agent I run, looking at a widget,
  # I want the registry to name for every kind what its full size draws,
  # so that „Vergrößern“ opens one known form and an agent reads which.
  #
  # Acceptance criteria:
  # - Every kind has a full form, and it is one of its registered sizes:
  #   its „Zeile“ (`row`) where it registers one, else its largest grid
  #   size; never `full`, which stays in `sizes` for `performance` and
  #   `bitcoin_cycle` as the catalogue answers it.
  # - „Wertentwicklung“ opens its section, „Bitcoin-Zyklus“ its „Zeile“
  #   with the chart over the whole width (Sprint 46 C3), „Gesamtwert“ its L,
  #   „Fällig“ its M, „Risiko-Kennzahlen“ its section, „Allokation und
  #   Drift“ its one L, „Dips und Crashes“ the „Zeile“ with every fall
  #   (Sprint 46 C1).
  # - An unknown key, an atom or another term has none.
  test "every kind has a full form, one of its registered sizes" do
    for kind <- Widgets.kinds() do
      form = Widgets.full_form(kind.key)
      assert form in kind.sizes, "#{kind.key}: #{inspect(form)} is not one of its sizes"
      refute form == "full", kind.key

      expected =
        if "row" in kind.sizes,
          do: "row",
          else:
            kind.sizes |> Enum.filter(&match?({:ok, _}, Widgets.dimensions(&1))) |> List.last()

      assert form == expected, kind.key
    end

    assert Widgets.full_form("performance") == "row"
    assert Widgets.full_form("bitcoin_cycle") == "row"
    assert Widgets.full_form("total_value") == "L"
    assert Widgets.full_form("due") == "M"
    assert Widgets.full_form("key_figures") == "row"
    assert Widgets.full_form("allocation_drift") == "L"
    assert Widgets.full_form("crash_chart") == "row"

    assert {:ok, %{sizes: performance}} = Widgets.fetch("performance")
    assert {:ok, %{sizes: bitcoin_cycle}} = Widgets.fetch("bitcoin_cycle")
    assert "full" in performance
    assert "full" in bitcoin_cycle

    assert Widgets.full_form("total_values") == nil
    assert Widgets.full_form(:performance) == nil
    assert Widgets.full_form(nil) == nil
  end

  # The size each kind opens in when it is chosen (Sprint 46 V1).
  @opens_in %{
    "total_value" => "S",
    "data_quality" => "M",
    "due" => "M",
    "off_target" => "L",
    "performance" => "row",
    "movers" => "M",
    "monthly_returns" => "L",
    "trading_activity" => "L",
    "snapshots" => "M",
    "allocation_drift" => "L",
    "sale_review" => "L",
    "distance_to_high" => "L",
    "dips" => "XL",
    "key_figures" => "row",
    "concentration" => "S",
    "wealth_key_figures" => "row",
    "contribution" => "L",
    "cash_accounts" => "row"
  }

  # User story (Sprint 46 V1; ADR-0062's third amendment of 2027-01-01,
  # point 4):
  # As the operator, or the agent I run, choosing a widget,
  # I want each kind to say in one sentence what it shows, and to open in the
  # size it reads best in,
  # so that I choose by what a widget answers and not by its title and the
  # letters „S M L“.
  #
  # Acceptance criteria:
  # - Every kind has one sentence, an English msgid that ends in a full stop,
  #   of at most 80 characters, no two alike and none its title; the screen
  #   reads it in the operator's language.
  # - Every kind has a recommended size, one the grid takes: the size of the
  #   table above, and „Zeile“ where it is the kind's only one, or where the
  #   kind is the Bitcoin cycle or „Dips und Crashes“.
  # - An unknown key, an atom or another term has neither.
  test "every kind says what it shows, and in which size it opens" do
    for kind <- Widgets.kinds() do
      assert String.match?(kind.description, ~r/\A[A-Z][^.!?\n]{10,78}\.\z/), kind.key
      refute kind.description =~ kind.title, kind.key
      # Which year or month it shows is its own head's to say.
      refute kind.description =~ ~r/\b(this|last) (year|month)\b/, kind.key

      assert Gettext.with_locale(PortfolixirWeb.Gettext, "en", fn ->
               Widgets.description(kind.key)
             end) == kind.description

      assert Widgets.default_size(kind.key) == Map.get(@opens_in, kind.key, "row"),
             kind.key

      assert kind.default_size == Widgets.default_size(kind.key), kind.key
      assert kind.default_size in kind.sizes, kind.key
      assert {:ok, _cells} = Widgets.dimensions(kind.default_size), kind.key
    end

    # The two whose picture needs the whole width and the height it takes: an
    # XL is 496 px high, which holds no chart with its list (point 7).
    for kind <- Widgets.kinds(),
        not is_map_key(@opens_in, kind.key),
        kind.key not in ~w(bitcoin_cycle crash_chart) do
      assert kind.sizes == ["row"], kind.key
    end

    descriptions = Enum.map(Widgets.kinds(), & &1.description)
    assert descriptions == Enum.uniq(descriptions)

    for unknown <- ["total_values", :performance, nil] do
      assert Widgets.description(unknown) == nil
      assert Widgets.default_size(unknown) == nil
    end
  end

  # User story (Sprint 46, the design critic's finding on „Widget hinzufügen“):
  # As the operator adding a widget that lists what happened over the years,
  # I want it to begin with all of them where the dashboard shows one,
  # so that it shows what it promises and not one line of it.
  #
  # Acceptance criteria:
  # - „Dips und Crashes“ begins with its period pinned to Max at „Zeile“ and at
  #   XL, the two that list the falls; its L and every other kind begin with
  #   nothing and follow the dashboard.
  # - An unknown key or size begins with nothing.
  test "a kind says what a new item of it begins with, by size" do
    begins =
      for kind <- Widgets.kinds(),
          size <- kind.sizes,
          {:ok, _dimensions} <- [Widgets.dimensions(size)],
          settings = Widgets.begins_with(kind.key, size),
          settings != %{},
          do: {{kind.key, size}, settings}

    assert Map.new(begins) == %{
             {"crash_chart", "XL"} => %{"period" => "max"},
             {"crash_chart", "row"} => %{"period" => "max"}
           }

    for {kind, size} <- [
          {"crash_chart", "S"},
          {"crashes", "row"},
          {:crash_chart, "row"},
          {nil, nil}
        ],
        do: assert(Widgets.begins_with(kind, size) == %{})
  end

  # User story:
  # As the operator reading the app in German,
  # I want each widget's title in the words the boards use,
  # so that the catalogue reads as the screens do.
  #
  # Acceptance criteria:
  # - The title is an English msgid; the screen's German is the board's name.
  # - The group titles read Überblick, Performance, Allokation, Risiko,
  #   Analysen, Cashflow and Steuern.
  test "titles are English msgids translated to the boards' German" do
    for {key, _sizes, _group, german} <- @registry do
      {:ok, kind} = Widgets.fetch(key)

      assert Gettext.with_locale(PortfolixirWeb.Gettext, "en", fn -> Widgets.title(key) end) ==
               kind.title

      assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> Widgets.title(key) end) ==
               german
    end

    assert Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
             Enum.map(Widgets.groups(), &Widgets.group_title/1)
           end) ==
             [
               "Überblick",
               "Performance",
               "Allokation",
               "Risiko",
               "Analysen",
               "Cashflow",
               "Steuern"
             ]
  end

  # User story:
  # As the agent composing a dashboard without reading the code,
  # I want each kind to name the API route it draws and the function behind
  # it,
  # so that I can read what a widget shows from the API itself.
  #
  # Acceptance criteria:
  # - Every source route is a route the router answers, under /api/v1, GET.
  # - Every source function exists with the arity named.
  # - A kind that takes a view names a route with a view.
  test "every source names routes the router answers and a function that exists" do
    routes =
      MapSet.new(PortfolixirWeb.Router.__routes__(), fn route ->
        String.upcase(to_string(route.verb)) <> " " <> route.path
      end)

    for kind <- Widgets.kinds() do
      assert kind.source.routes != [], kind.key

      for route <- kind.source.routes do
        assert String.starts_with?(route, "GET /api/v1/"), "#{kind.key}: #{route}"
        assert MapSet.member?(routes, route), "#{kind.key}: #{route} is no route"
      end

      {module, fun, arity} = kind.source.function
      assert Code.ensure_loaded?(module), inspect(module)

      assert function_exported?(module, fun, arity),
             "#{kind.key}: #{inspect(kind.source.function)}"

      if kind.scope == :view do
        assert Enum.any?(kind.source.routes, &(&1 =~ ":view_id" or &1 =~ "/portfolios/")),
               kind.key
      else
        assert kind.scope == :none, kind.key
      end
    end

    assert Widgets.function_name({Movers, :read, 3}) ==
             "Portfolixir.Portfolios.Performance.Movers.read/3"
  end

  # The reads of the kinds that draw one screen's section or card: whether
  # the kind takes a view, its routes in full, the function behind them.
  @reads %{
    "movers" =>
      {:view, ["GET /api/v1/movers", "GET /api/v1/views/:view_id/movers"], {Movers, :read, 3}},
    "monthly_returns" =>
      {:view, ["GET /api/v1/performance", "GET /api/v1/views/:view_id/performance"],
       {Portfolixir.Portfolios.Performance, :for_view, 2}},
    "trading_activity" =>
      {:view, ["GET /api/v1/trading_activity", "GET /api/v1/views/:view_id/trading_activity"],
       {Portfolixir.Portfolios.TradingActivity, :for_view, 2}},
    "bitcoin_cycle" =>
      {:none,
       [
         "GET /api/v1/securities/:security_id/cycles",
         "GET /api/v1/securities/:security_id/quotes"
       ], {Portfolixir.Catalog.SecurityCycles, :for_security, 2}},
    "sale_review" =>
      {:none, ["GET /api/v1/realized_gains"],
       {Portfolixir.Portfolios.RealizedGains, :newest_trades, 2}},
    "allocation" =>
      {:view, ["GET /api/v1/portfolios/:portfolio_id/allocation"],
       {Portfolixir.Portfolios.Allocation, :for_portfolio, 3}},
    "dips" =>
      {:view, ["GET /api/v1/crashes/comparison", "GET /api/v1/views/:view_id/valuation"],
       {Portfolixir.Crashes, :comparison, 2}},
    "snapshot_comparison" =>
      {:none,
       [
         "GET /api/v1/snapshots",
         "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison"
       ], {Portfolixir.Portfolios.SnapshotComparison, :for_snapshot, 2}},
    "snapshot_list" =>
      {:none, ["GET /api/v1/snapshots"], {Portfolixir.Portfolios.Snapshots, :list_snapshots, 1}},
    "own_rules" =>
      {:view,
       [
         "GET /api/v1/portfolios/:portfolio_id/policy_findings",
         "GET /api/v1/portfolios/:portfolio_id/policy_rules"
       ], {Portfolixir.Portfolios.PolicyFindings, :for_portfolio, 2}},
    "key_figures" =>
      {:view, ["GET /api/v1/portfolios/:portfolio_id/risk"],
       {Portfolixir.Portfolios.Risk, :for_portfolio, 2}},
    "crash_section" =>
      {:view,
       [
         "GET /api/v1/crashes",
         "GET /api/v1/crashes/:key/rankings",
         "GET /api/v1/views/:view_id/performance"
       ], {Portfolixir.Crashes, :rankings, 3}},
    "top_holdings" =>
      {:view, ["GET /api/v1/portfolios/:portfolio_id/risk"],
       {Portfolixir.Portfolios.Risk, :for_portfolio, 2}},
    "concentration" =>
      {:view, ["GET /api/v1/portfolios/:portfolio_id/risk"],
       {Portfolixir.Portfolios.Risk, :for_portfolio, 2}},
    "asset_class_limits" =>
      {:view, ["GET /api/v1/portfolios/:portfolio_id/risk"],
       {Portfolixir.Portfolios.Risk, :for_portfolio, 2}},
    "tax_budget" =>
      {:none, ["GET /api/v1/tax/trim_budget"], {Portfolixir.Tax, :holder_summary, 2}},
    "tax_statements" =>
      {:none, ["GET /api/v1/tax/statement_snapshots"], {Portfolixir.Tax, :list_snapshots, 1}},
    "prediction_calibration" =>
      {:none, ["GET /api/v1/predictions/calibration"],
       {Portfolixir.Predictions, :calibration_report, 2}},
    "prediction_list" =>
      {:none, ["GET /api/v1/predictions"], {Portfolixir.Predictions, :list_with_resolution, 2}},
    "income" => {:none, ["GET /api/v1/income"], {Portfolixir.Portfolios.Income, :report, 1}},
    "external_flows" =>
      {:none, ["GET /api/v1/external_flows"], {Portfolixir.Portfolios.ExternalFlows, :report, 1}},
    "costs" => {:none, ["GET /api/v1/costs"], {Portfolixir.Portfolios.Costs, :report, 1}},
    "realized_gains" =>
      {:none, ["GET /api/v1/realized_gains"], {Portfolixir.Portfolios.RealizedGains, :report, 1}},
    "sale_hindsight" =>
      {:none, ["GET /api/v1/sales/hindsight"],
       {Portfolixir.Portfolios.Performance.SaleHindsight, :report, 1}}
  }

  # User story:
  # As the operator who reads a section as a widget,
  # and the agent who reads the same figures,
  # I want the kind to name the very read the screen draws, and whether a
  # view narrows it,
  # so that the agent's figures are the ones on the dashboard.
  test "a section's kind names the read its screen draws, and whether it takes a view" do
    for {key, read} <- @reads do
      {:ok, kind} = Widgets.fetch(key)
      assert {key, {kind.scope, kind.source.routes, kind.source.function}} == {key, read}
    end

    {:ok, review} = Widgets.fetch("sale_review")
    assert review.source.note =~ "newest"
  end

  # User story:
  # As the operator switching the period above a dashboard,
  # I want each widget to follow it by a rule its kind states,
  # so that a widget without the period says which one it shows instead.
  #
  # Acceptance criteria (Sprint 32 T1: the dashboard's list is the period
  # vocabulary, `Portfolixir.Periods`, with 6m and 5y added):
  # - The dashboard's periods are the vocabulary's fixed keys, with 1y the
  #   default.
  # - Tops and flops map 1d→day, 1w→week, 1m→month, 3m and 6m→quarter,
  #   ytd→ytd and 1y, 3y, 5y, max→1y; by ADR-0062's amendment of
  #   2026-11-25, point 6, mtd and prev_month→month, qtd, prev_quarter and
  #   q1 to q4→quarter, prev_year and year:YYYY→1y. Every key but ytd and
  #   1y is marked as translated (Tag, Woche and Monat are calendar windows
  #   to date, not the trailing spans performance reads; a previous month
  #   or quarter is read as the current one), and the screen says it.
  # - Performance takes ytd, 1y, 3y, 5y and max as its period, every other
  #   span as from/to (ADR-0061 §3's money window for the short ones),
  #   prev_year and year:YYYY as year=: every period is its own, none
  #   translated.
  # - „Crash-Chart“ answers every period as a whole range.
  # - A kind without a period takes none.
  test "period rules: none, the movers' windows, performance's periods and ranges" do
    assert Widgets.periods() == Periods.keys()
    assert "6m" in Widgets.periods() and "5y" in Widgets.periods()
    assert Widgets.default_period() == "1y"

    {:ok, movers} = Widgets.fetch("movers")

    assert movers.period.periods == Widgets.periods()
    assert movers.period.param == "window"

    assert movers.period.values == %{
             "1d" => "day",
             "1w" => "week",
             "1m" => "month",
             "3m" => "quarter",
             "6m" => "quarter",
             "1y" => "1y",
             "3y" => "1y",
             "5y" => "1y",
             "max" => "1y",
             "mtd" => "month",
             "prev_month" => "month",
             "qtd" => "quarter",
             "prev_quarter" => "quarter",
             "q1" => "quarter",
             "q2" => "quarter",
             "q3" => "quarter",
             "q4" => "quarter",
             "ytd" => "ytd",
             "prev_year" => "1y"
           }

    assert movers.period.keyed == %{"year:YYYY" => "1y"}
    assert movers.period.ranges == []
    assert movers.period.years == []

    assert movers.period.translated ==
             (Widgets.periods() -- ~w(ytd 1y)) ++ ["year:YYYY", "saved:<id>"]

    for {_period, window} <- movers.period.values,
        do: assert(window in Movers.windows())

    {:ok, performance} = Widgets.fetch("performance")
    assert performance.period.periods == Widgets.periods()
    assert performance.period.param == "period"

    assert performance.period.values == %{
             "ytd" => "ytd",
             "1y" => "1y",
             "3y" => "3y",
             "5y" => "5y",
             "max" => "max"
           }

    assert performance.period.ranges ==
             ~w(1d 1w 1m 3m 6m mtd prev_month qtd prev_quarter q1 q2 q3 q4 saved:<id>)

    assert performance.period.years == ~w(prev_year year:YYYY)
    assert performance.period.keyed == %{}
    assert performance.period.translated == []

    for {_period, value} <- performance.period.values,
        do: assert(value in Performance.periods())

    # Every fixed key is answered exactly once by each rule.
    for rule <- [movers.period, performance.period] do
      answered =
        Map.keys(rule.values) ++ (rule.ranges -- ["saved:<id>"]) ++ (rule.years -- ["year:YYYY"])

      assert Enum.sort(answered) == Enum.sort(Widgets.periods())
    end

    # „Gesamtwert“ draws, at S, the change the performance read gives for
    # its period (Sprint 31 D8, the width walk's finding 3): it takes the
    # dashboard periods by the same rule.
    {:ok, total_value} = Widgets.fetch("total_value")
    assert total_value.period == performance.period

    # A kind that takes performance's period rule names the routes the
    # rule's parameters are for (Sprint 31 closing act, F2): the change
    # „Gesamtwert“ draws is GET /api/v1/performance's.
    for kind <- [total_value, performance],
        route <- ["GET /api/v1/performance", "GET /api/v1/views/:view_id/performance"] do
      assert route in kind.source.routes, "#{kind.key}: #{route}"
    end

    # Sprint 32 S5: „Crash-Chart“ draws the benchmark's quotes from the
    # period's first day to today, every period a from/to range.
    {:ok, crash_chart} = Widgets.fetch("crash_chart")

    assert crash_chart.period.whole_ranges
    assert crash_chart.period.periods == Widgets.periods()
    assert crash_chart.period.values == %{}
    assert crash_chart.period.translated == []

    # Sprint 32 W1: „Kennzahlen“ and „Beitrag je Position“ draw the performance
    # read, by its rule, and since Sprint 45 „Handelsaktivität“.
    {:ok, performance} = Widgets.fetch("performance")

    for key <- ~w(wealth_key_figures contribution trading_activity) do
      {:ok, kind} = Widgets.fetch(key)
      assert kind.period == performance.period, key
    end

    for key <-
          Widgets.keys() --
            ~w(movers performance total_value crash_chart wealth_key_figures
               contribution trading_activity) do
      {:ok, kind} = Widgets.fetch(key)
      assert kind.period == :none, key
    end
  end

  # User story:
  # As the operator switching the period above a dashboard, and the agent who
  # reads the same route,
  # I want each kind to ask its route for the period I chose,
  # so that a widget's figure is that route's answer for that period.
  #
  # Acceptance criteria:
  # - A range is ADR-0061 §3's money window `S + 1` to `T` (its baseline is
  #   the close of the day before `from`): 1T is today alone, 1W the seven days
  #   after T − 7, 1M and 3M the days after the date one and three months back.
  # - „Crash-Chart“ asks for a range whatever the period, Max from 1900.
  # - A quarter or a year not yet begun is no period any kind answers.
  test "source_params/3 turns a dashboard period into the source route's parameters" do
    today = ~D[2026-11-21]
    range = fn from, to -> {:ok, %{"from" => from, "to" => to}} end

    rows = [
      {"movers", "1m", today, {:ok, %{"window" => "month"}}},
      {"movers", "3m", today, {:ok, %{"window" => "quarter"}}},
      {"movers", "6m", today, {:ok, %{"window" => "quarter"}}},
      {"movers", "5y", today, {:ok, %{"window" => "1y"}}},
      {"movers", "max", today, {:ok, %{"window" => "1y"}}},
      {"movers", "prev_month", today, {:ok, %{"window" => "month"}}},
      {"movers", "q1", today, {:ok, %{"window" => "quarter"}}},
      {"movers", "year:2023", today, {:ok, %{"window" => "1y"}}},
      {"performance", "ytd", today, {:ok, %{"period" => "ytd"}}},
      {"performance", "5y", today, {:ok, %{"period" => "5y"}}},
      {"performance", "1d", today, range.("2026-11-21", "2026-11-21")},
      {"performance", "1w", today, range.("2026-11-15", "2026-11-21")},
      {"performance", "1m", today, range.("2026-10-22", "2026-11-21")},
      {"performance", "3m", ~D[2026-05-31], range.("2026-03-01", "2026-05-31")},
      {"performance", "6m", today, range.("2026-05-22", "2026-11-21")},
      {"performance", "mtd", today, range.("2026-11-01", "2026-11-21")},
      {"performance", "prev_quarter", today, range.("2026-07-01", "2026-09-30")},
      {"performance", "prev_year", today, {:ok, %{"year" => "2025"}}},
      {"performance", "year:2023", today, {:ok, %{"year" => "2023"}}},
      {"total_value", "1m", today, range.("2026-10-22", "2026-11-21")},
      {"crash_chart", "1w", today, range.("2026-11-15", "2026-11-21")},
      {"crash_chart", "mtd", today, range.("2026-11-01", "2026-11-21")},
      {"crash_chart", "ytd", today, range.("2026-01-01", "2026-11-21")},
      {"crash_chart", "1y", today, range.("2025-11-22", "2026-11-21")},
      {"crash_chart", "3y", today, range.("2023-11-22", "2026-11-21")},
      {"crash_chart", "max", today, range.("1900-01-01", "2026-11-21")},
      {"crash_chart", "year:2024", today, range.("2024-01-01", "2024-12-31")},
      {"performance", "q2", ~D[2026-03-31], {:error, :unknown_period}},
      {"performance", "year:2027", today, {:error, :unknown_period}},
      {"movers", "year:2027", today, {:error, :unknown_period}},
      {"movers", "quarter", today, {:error, :unknown_period}},
      {"dips", "1y", today, {:error, :no_period}},
      {"nope", "1y", today, {:error, :unknown_kind}}
    ]

    asked =
      for {kind, period, day, _answer} <- rows,
          do: {kind, period, day, Widgets.source_params(kind, period, day)}

    assert asked == rows
  end

  # User story:
  # As the operator choosing a widget's period,
  # I want only the periods its kind answers taken, and one that its source
  # reads over another span marked,
  # so that no widget is stored that shows nothing, and no figure passes for
  # one of the span I chose.
  test "takes_period?/2 answers by string, for the kinds with a period only" do
    assert Widgets.takes_period?("movers", "3y")
    assert Widgets.takes_period?("performance", "1d")
    assert Widgets.takes_period?("total_value", "max")
    assert Widgets.takes_period?("movers", "5y")
    assert Widgets.takes_period?("movers", "q3")
    assert Widgets.takes_period?("performance", "year:2024")
    refute Widgets.takes_period?("movers", "quarter")
    refute Widgets.takes_period?("dips", "1y")
    refute Widgets.takes_period?("nope", "1y")
    refute Widgets.takes_period?("movers", :"1y")
  end

  test "translated?/2 marks what tops and flops read with another span" do
    for key <-
          ~w(1d 1w 1m 3m 6m 3y 5y max mtd prev_month qtd prev_quarter q1 q4 prev_year year:2024),
        do: assert(Widgets.translated?("movers", key), key)

    refute Widgets.translated?("movers", "ytd")
    refute Widgets.translated?("movers", "1y")
    refute Widgets.translated?("performance", "mtd")
    refute Widgets.translated?("performance", "year:2024")
    refute Widgets.translated?("dips", "1y")
  end

  # User story (Sprint 32 T2):
  # As the operator pinning a widget to „Seit Umschichtung“,
  # I want each kind to read my own period by its stated rule,
  # so that Wertentwicklung reads exactly its span and Tops und Flops the
  # window nearest to it, and says so.
  #
  # Acceptance criteria:
  # - saved:<id> is taken by every kind with a period, by its form.
  # - Performance reads its from and to (to today for an open one).
  # - Tops und Flops read the window by the span's days: Tag up to 1, Woche
  #   up to 7, Monat up to 31, Quartal up to 184, else 1J; translated.
  # - A deleted period is no period any kind answers.
  test "a saved period is read by its span, tops and flops by its length" do
    {:ok, movers} = Widgets.fetch("movers")

    assert movers.period.spans == [
             %{window: "day", up_to_days: 1},
             %{window: "week", up_to_days: 7},
             %{window: "month", up_to_days: 31},
             %{window: "quarter", up_to_days: 184}
           ]

    assert "saved:<id>" in movers.period.translated
    {:ok, performance} = Widgets.fetch("performance")
    assert "saved:<id>" in performance.period.ranges
    assert performance.period.spans == []

    today = ~D[2026-11-25]

    saved = fn name, from, to ->
      %Portfolixir.Periods.SavedPeriod{
        id: System.unique_integer([:positive]),
        name: name,
        from: from,
        to: to
      }
    end

    week = saved.("Woche", ~D[2026-11-19], ~D[2026-11-25])
    month = saved.("Monat", ~D[2026-10-26], nil)
    summer = saved.("Sommer", ~D[2026-06-01], ~D[2026-08-31])
    long = saved.("Seit Umschichtung", ~D[2025-03-01], nil)
    stored = [week, month, summer, long]

    params = &Widgets.source_params(&1, "saved:#{&2.id}", today, stored)

    assert params.("performance", summer) ==
             {:ok, %{"from" => "2026-06-01", "to" => "2026-08-31"}}

    assert params.("performance", long) == {:ok, %{"from" => "2025-03-01", "to" => "2026-11-25"}}
    assert params.("movers", week) == {:ok, %{"window" => "week"}}
    assert params.("movers", month) == {:ok, %{"window" => "month"}}
    assert params.("movers", summer) == {:ok, %{"window" => "quarter"}}
    assert params.("movers", long) == {:ok, %{"window" => "1y"}}

    assert Widgets.takes_period?("movers", "saved:#{week.id}")
    assert Widgets.translated?("movers", "saved:#{week.id}")
    refute Widgets.translated?("performance", "saved:#{week.id}")

    assert Widgets.source_params("performance", "saved:#{week.id}", today, []) ==
             {:error, :unknown_period}
  end
end
