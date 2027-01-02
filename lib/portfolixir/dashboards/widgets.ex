defmodule Portfolixir.Dashboards.Widgets do
  @moduledoc """
  The widget registry (ADR-0062 §1, §5): every widget kind, registered once,
  in code.

  A kind holds:

    * `key` — a stable string (`"movers"`). Keys are matched against this
      list **as strings**; no atom is ever made from a stored or sent key
      (`fetch/1` takes a binary and compares it).
    * `title` — an English msgid the screen translates (`title/1`, context
      `"widget kind"`); `group` — the catalogue's topic (`group_title/1`).
    * `description` — one sentence, an English msgid, that says what the
      kind shows (`description/1`; ADR-0062's third amendment of 2027-01-01,
      point 4; Sprint 46 V1).
    * `sizes` — the subset of `sizes/0` it supports, smallest first. `S`,
      `M`, `L` and `XL` are the grid sizes (`dimensions/1`), Apple's widget
      families small, medium, large and extra large (`family/1`; ADR-0062's
      amendment of 2026-11-25, point 3; Sprint 32 E4): one square unit of 3
      columns by 2 rows, every size a multiple of it, every size of a fixed
      height. A size of a kind is one content at every width (ADR-0062's
      amendment of 2026-12-03, point 1; the content table in `DESIGN.md`),
      and a size that adds nothing is not offered. **„Zeile“**
      (`row`; the amendment's point 3, Sprint 32 S2) is the size of a
      section widget: the full width, 12 columns by 1 row in the stored
      grid, so validation and the arrangement treat it as any item, and
      drawn at its content's height (`height/1`), every row after it
      starting below it. `full` is the widget's **full size**, opened in
      place on its dashboard (ADR-0062's amendment of 2026-12-13, the
      addition of 2026-12-15, point 6; Sprint 41 F1), no longer a page of
      its own, and never a size a layout item may take. What the full size
      draws is the kind's **full form** (`full_form/1`): its „Zeile“ where
      it registers one, else its largest grid size. `full` stays in the
      `sizes` of `performance` and `bitcoin_cycle` as the catalogue
      answers it.
    * `default_size` — the size the kind opens in when it is chosen
      (`default_size/1`; the same amendment's point 5): the smallest
      that shows everything its sentence says, by the content table in
      `DESIGN.md`, its one size where it has only one, and the largest for
      the two whose picture needs the width, `bitcoin_cycle` and
      `crash_chart`.
    * `begins_with` — by size, the settings a new item of the kind begins
      with (`begins_with/2`), where a dashboard's own would leave it nearly
      empty; most kinds have none and follow the dashboard. It is read where
      a widget is looked at and added
      (`Portfolixir.Dashboards.Layout.new_item/3`), never where one is stored:
      a dashboard's items, a template's and an agent's keep what they name.
    * `form` — the form of its picture (`"line"`, `"table"`, …), which the
      choice of widgets draws as a small sign
      (`PortfolixirWeb.Dashboard.WidgetSign`; Sprint 46 V2); the API does not
      answer it.
    * `source` — the one existing read it draws: the `/api/v1` route
      templates (`routes`, `GET` each), the context function behind them
      (`function`, `{module, name, arity}`) and, where the widget's figures
      come from a context function with no route of its own, a `note` naming
      the nearest route. A widget's source is the registry's, never the
      layout's (§11).
    * `period` — `:none`, or the rule by which it follows the dashboard's
      period (§5): `periods` (the fixed keys of the period vocabulary it
      answers, `Portfolixir.Periods`), `param` (the source route's query
      parameter), `values` (dashboard period → the source's own value of
      `param`), `ranges` (the periods it answers as a `from`/`to` range,
      as `Portfolixir.Periods.resolve/2` spans them: ADR-0061 §3's money
      window for the short ones), `years` (the periods it answers as
      `year=`, `year:YYYY` standing for every keyed year), `keyed` (a
      keyed period answered with the source's own value of `param`, as
      `values`) and `translated` (the
      periods it answers with a different span, which the screen names:
      „Quartal“ for 3M).
    * `scope` — `:view` when it takes a view (all of today's portfolio reads
      do), else `:none`.
    * `compact` — `true`: every kind draws on a phone (§1, §6). Since the
      amendment of 2026-12-10 a sized kind draws its size's own content
      there, and since that of 2026-12-13 (point 1; Sprint 41 N5) a
      section does too: no kind draws a compact form of its own. The
      field stays as the API's catalogue answers it (point 8 of the
      amendment of 2026-12-10: no payload changes).

  Besides a view and a period, which its `scope` and its `period` allow, a
  layout item keeps the settings `settings/2` names for its kind and size:
  the figure and the level „Wertentwicklung“ opens with at „Zeile“
  (ADR-0062's amendment of 2026-12-31, point 3), and the table and the falls
  „Dips im Vergleich“ opens with (that of 2027-01-01, point 3).

  The dashboard's periods are `periods/0`, the fixed keys of the period
  vocabulary (`Portfolixir.Periods.keys/0`; ADR-0062's amendment of
  2026-11-25, point 6; Sprint 32 T1), with `"1y"` the default;
  a keyed one, `year:YYYY`, is taken wherever a fixed one is.

  Nothing here reads data: a widget carries no figure of its own.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Periods

  @periods Periods.keys()
  @default_period "1y"

  @sizes ~w(S M L XL row full)
  # „Zeile“ (`row`, Sprint 32 S2): 12 × 1 in the stored grid, drawn at its
  # content's height.
  @dimensions %{"S" => {3, 2}, "M" => {6, 2}, "L" => {6, 4}, "XL" => {12, 4}, "row" => {12, 1}}
  @families %{"S" => "small", "M" => "medium", "L" => "large", "XL" => "extra large"}

  @groups ~w(overview performance allocation risk analyses cashflow tax)

  # The section „Wertentwicklung“ keeps what its two switches show: the
  # figure, the TTWROR or the value, and the level. „Dips im Vergleich“ keeps
  # its table, how far each security fell or how it recovered, and the falls
  # it shows, from 5 % or from 10 %. „Kennzahlen“ keeps its form, all of its
  # figures or the three of one line (Sprint 46 W2). Each list in the order the
  # switch offers it, the first the one it opens on when none is kept.
  @dips_settings %{"mode" => ~w(fall recovery), "depth" => ~w(dip crash)}
  @settings %{
    {"performance", "row"} => %{
      "mode" => ~w(ttwror value),
      "level" => ~w(total category security)
    },
    {"dips", "L"} => @dips_settings,
    {"dips", "XL"} => @dips_settings,
    {"wealth_key_figures", "row"} => %{"form" => ~w(full line)}
  }

  # ADR-0061's windows: 1T to Tag, 1W to Woche, 1M to Monat, 3M to Quartal,
  # YTD to YTD, 1J, 3J and Max to 1J (ADR-0062 §5); by the amendment of
  # 2026-11-25, point 6, mtd and prev_month to Monat, qtd, prev_quarter
  # and q1 to q4 to Quartal, prev_year and year:YYYY to 1J. The two
  # rolling keys the vocabulary adds take the nearest window: 6M the
  # quarter, 5J the year, as 3J does (Sprint 32 T1).
  @movers_period %{
    periods: @periods,
    param: "window",
    values: %{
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
    },
    ranges: [],
    years: [],
    keyed: %{"year:YYYY" => "1y"},
    # An own period (`saved:<id>`, Sprint 32 T2) is read as the window its
    # span's days come nearest to: up to 1 day Tag, up to 7 Woche, up to
    # 31 Monat, up to 184 Quartal (6M is Quartal too), else 1J.
    spans: [
      %{window: "day", up_to_days: 1},
      %{window: "week", up_to_days: 7},
      %{window: "month", up_to_days: 31},
      %{window: "quarter", up_to_days: 184}
    ],
    spans_else: "1y",
    # Tag, Woche and Monat are calendar windows to date (ADR-0061 §3),
    # not the spans ending today that performance reads for 1T, 1W and
    # 1M, so the screen names them: „folgt · Woche“ (Sprint 31
    # closing act, correctness lens C1); a previous month, quarter or year
    # is read as the current window, and says so.
    translated: (@periods -- ~w(ytd 1y)) ++ ["year:YYYY", "saved:<id>"]
  }

  # The performance family takes ytd, 1y, 3y, 5y and max as `period=`, a
  # year as `year=` and any span as `from=`/`to=`
  # (`PortfolixirWeb.Api.V1.PeriodParam`), so every other key is the range
  # `Portfolixir.Periods` spans for it: every period is its own, none
  # translated.
  @performance_period %{
    periods: @periods,
    param: "period",
    values: %{"ytd" => "ytd", "1y" => "1y", "3y" => "3y", "5y" => "5y", "max" => "max"},
    ranges: ~w(1d 1w 1m 3m 6m mtd prev_month qtd prev_quarter q1 q2 q3 q4 saved:<id>),
    years: ~w(prev_year year:YYYY),
    keyed: %{},
    spans: [],
    spans_else: nil,
    translated: []
  }

  # Sprint 32 S5: „Crash-Chart“ draws the crash benchmark's closes from the
  # period's first day to today, every period a range ending today, the
  # quotes route's from=/to=; none translated.
  @crash_chart_period %{
    periods: @periods,
    param: "from",
    values: %{},
    ranges: @periods ++ ["saved:<id>"],
    years: ~w(prev_year year:YYYY),
    keyed: %{},
    spans: [],
    spans_else: nil,
    translated: [],
    whole_ranges: true
  }

  @kinds [
    %{
      key: "total_value",
      title: "Total value",
      description:
        gettext_noop("The whole wealth in one figure, with its return over the period."),
      group: "overview",
      # Board 01 ④: S the figure and its change, M the figure with two
      # companions, L the figure with its course (Sprint 32 E4).
      sizes: ~w(S M L),
      # Opens at S: the figure and its return are the S whole.
      default_size: "S",
      form: "number",
      source: %{
        routes: [
          "GET /api/v1/valuation",
          "GET /api/v1/views/:view_id/valuation",
          "GET /api/v1/performance",
          "GET /api/v1/views/:view_id/performance"
        ],
        function: {Portfolixir.Portfolios.Valuation, :for_view, 2},
        note:
          "The total and the cash quote are the valuation read's; the change over the " <>
            "item's period is the performance read's, GET /api/v1/performance with the " <>
            "period's parameters (Sprint 31 closing act, F2)."
      },
      # At S it draws the change the performance read gives for its
      # period, so it takes the dashboard periods by performance's rule
      # (Sprint 31 D8): its head names the period, its menu pins one.
      period: @performance_period,
      scope: :view,
      compact: true
    },
    %{
      key: "data_quality",
      title: "Data quality",
      description:
        gettext_noop("What is missing or out of date in the data, with a link to put it right."),
      group: "overview",
      # S the count, L the list (Sprint 31's M, read as L); M, since the
      # amendment of 2026-12-03 (Sprint 34 C1), the list today's desk S drew.
      sizes: ~w(S M L),
      # Opens at M: the S counts, the M names the findings and links each.
      default_size: "M",
      form: "list",
      source: %{
        routes: [
          "GET /api/v1/securities",
          "GET /api/v1/transactions/cash_mismatch",
          "GET /api/v1/transactions/rate_only",
          "GET /api/v1/splits/incomplete",
          # --- S33 L1 begin ---
          "GET /api/v1/transactions/cross_currency_transfer",
          # --- S33 L1 end ---
          # --- S33 D4 begin ---
          "GET /api/v1/transactions/dated_ahead"
          # --- S33 D4 end ---
        ],
        function: {Portfolixir.Catalog.DataQuality, :count, 2},
        note:
          "The counts have no route of their own: each is the length of the list " <>
            "GET /api/v1/securities?data_quality=<finding> answers (the held " <>
            "securities), and of the ledger checks' lists."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "due",
      title: "Due",
      description:
        gettext_noop("The next date of the securities, a company's results for example."),
      group: "overview",
      # M since the amendment of 2026-12-03 (Sprint 34 C1): the next dates.
      sizes: ~w(S M),
      # Opens at M: the kind of event and the dates after it come with the M.
      default_size: "M",
      form: "dates",
      source: %{
        routes: ["GET /api/v1/events/upcoming"],
        function: {Portfolixir.Knowledge.Events, :upcoming, 1},
        note: nil
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "off_target",
      title: "Off target",
      description:
        gettext_noop("Categories that are further from their target than the threshold."),
      group: "overview",
      # S the count, L the list (Sprint 31 closing act, DS1; its M read as
      # L); M, since the amendment of 2026-12-03 (Sprint 34 C1), the largest
      # drifts.
      sizes: ~w(S M L),
      # Opens at L: every category with its bar; the M stops at three.
      default_size: "L",
      form: "target",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/allocation"],
        function: {Portfolixir.Portfolios.Allocation, :for_portfolio, 3},
        note:
          "No route of its own: the categories beyond the drift threshold of the " <>
            "allocation read with view=, per portfolio."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "performance",
      title: "Performance",
      description:
        gettext_noop("The curve of the return or of the value, by category on request."),
      group: "performance",
      # S the return and its spark, L the return and its course, XL the
      # course by category (Sprint 31's S, M and L); „Zeile“ the
      # whole section (Sprint 32 W1, `PerformanceSection`).
      sizes: ~w(S L XL row full),
      # Opens at „Zeile“: only „Zeile“ switches between the value, the return and the categories.
      default_size: "row",
      form: "line",
      source: %{
        routes: [
          "GET /api/v1/performance",
          "GET /api/v1/views/:view_id/performance",
          "GET /api/v1/performance/bands",
          "GET /api/v1/performance/benchmark"
        ],
        function: {Portfolixir.Portfolios.Performance, :for_view, 2},
        note:
          "At XL and at „Zeile“'s levels the bands read, GET /api/v1/performance/bands; " <>
            "at „Zeile“ the benchmark comparison, GET /api/v1/performance/benchmark, with " <>
            "the benchmarks the operator picked."
      },
      period: @performance_period,
      scope: :view,
      compact: true
    },
    %{
      key: "movers",
      title: "Tops and flops",
      description: gettext_noop("What rose and what fell the most over the period."),
      group: "performance",
      # M since the amendment of 2026-12-03 (Sprint 34 C1): three and three.
      sizes: ~w(S M L),
      # Opens at M: both ends side by side; the S names one of each.
      default_size: "M",
      form: "bars",
      source: %{
        routes: ["GET /api/v1/movers", "GET /api/v1/views/:view_id/movers"],
        function: {Portfolixir.Portfolios.Performance.Movers, :read, 3},
        note: nil
      },
      period: @movers_period,
      scope: :view,
      compact: true
    },
    %{
      key: "monthly_returns",
      title: "Monthly returns",
      description: gettext_noop("Each month as a shaded cell, with the year's total."),
      group: "performance",
      # ADR-0063 §1 (board ux-design-2027-01-01-sprint45/01 ①): L the newest
      # four years, „Zeile“ every year.
      sizes: ~w(L row),
      # Opens at L: four years of cells fit half the width.
      default_size: "L",
      form: "heat",
      source: %{
        routes: ["GET /api/v1/performance", "GET /api/v1/views/:view_id/performance"],
        function: {Portfolixir.Portfolios.Performance, :for_view, 2},
        note:
          "calendar=true: the answer's calendar, whole years whatever period stands above " <>
            "the dashboard. An L draws the newest four."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "trading_activity",
      title: "Trading activity",
      description: gettext_noop("What was bought and sold each month, with what it cost."),
      group: "performance",
      # ADR-0063 §2 (board ux-design-2027-01-01-sprint45/01 ②): M the sums and
      # the bars, L the costs and the deliveries with them, „Zeile“ a table too.
      sizes: ~w(M L row),
      # Opens at L: the costs are the L's; the M has the bars alone.
      default_size: "L",
      form: "bars",
      source: %{
        routes: [
          "GET /api/v1/trading_activity",
          "GET /api/v1/views/:view_id/trading_activity"
        ],
        function: {Portfolixir.Portfolios.TradingActivity, :for_view, 2},
        note:
          "months and totals with the period's parameters, by volume or by count, with the " <>
            "fees, the taxes and the deliveries."
      },
      period: @performance_period,
      scope: :view,
      compact: true
    },
    %{
      key: "snapshots",
      title: "Snapshots",
      description: gettext_noop("What has happened since the last snapshot."),
      group: "performance",
      sizes: ~w(S M),
      # Opens at M: the frozen holdings beside the real return, which the S leaves out.
      default_size: "M",
      form: "number",
      source: %{
        routes: [
          "GET /api/v1/snapshots",
          "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison"
        ],
        function: {Portfolixir.Portfolios.Snapshots, :list_snapshots, 1},
        note:
          "The latest snapshot of the list and its comparison in the first portfolio: " <>
            "the real TTWROR since its as_of date and its daily chain."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "allocation_drift",
      title: "Allocation and drift",
      description: gettext_noop("Actual against target by category, with the gap between them."),
      group: "allocation",
      # Sprint 31's M and T both read as L; T was M, only narrower (board 07
      # ①, finding 6).
      sizes: ~w(L),
      default_size: "L",
      form: "target",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/allocation"],
        function: {Portfolixir.Portfolios.Allocation, :for_portfolio, 3},
        note: "The allocation read is portfolio-bound; its view= narrows it to a view."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "bitcoin_cycle",
      title: "Bitcoin cycle",
      description: gettext_noop("Where Bitcoin stands against its earlier halving cycles."),
      group: "analyses",
      # XL is Sprint 31's L; Lane L draws the cycle chart in it (plan L3).
      # „Zeile“ (Sprint 46 C3; board 01 ⑨) gives the chart the whole width,
      # the bands a table under it.
      sizes: ~w(L XL row full),
      # Opens as „Zeile“: the chart and the bands' table need the width.
      default_size: "row",
      form: "line",
      source: %{
        routes: [
          "GET /api/v1/securities/:security_id/cycles",
          "GET /api/v1/securities/:security_id/quotes"
        ],
        function: {Portfolixir.Catalog.SecurityCycles, :for_security, 2},
        note: nil
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "sale_review",
      title: "Sale review",
      description: gettext_noop("The latest sales with their result and their return per year."),
      group: "analyses",
      # „Zeile“ (Sprint 32 S2): the Overview's card „Closed trades“ is a
      # section of today's screens, its list of five one band across the
      # page; the first kind to take the size before Lane W's sections.
      sizes: ~w(L row),
      # Opens at L: the latest sales are five rows; „Zeile“ adds the older ones.
      default_size: "L",
      form: "table",
      source: %{
        routes: ["GET /api/v1/realized_gains"],
        function: {Portfolixir.Portfolios.RealizedGains, :newest_trades, 2},
        note:
          "Today's card „Closed trades“ in a frame (ADR-0062 §12): the newest closed " <>
            "trades of the realized-gains read, the rows GET /api/v1/realized_gains " <>
            "answers under trades, newest close first, with its exclusions."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    # --- S32 S5 begin ---
    %{
      key: "distance_to_high",
      title: "Distance to high",
      description: gettext_noop("How far each position is below its 52-week high."),
      group: "analyses",
      # Sprint 32 S5 (I61; boards 03, 05): the scope's holdings with their
      # distance to the 52-week high and their largest drawdown, from the
      # per-security metrics read (ADR-0047); L a list, XL a longer one.
      sizes: ~w(L XL),
      # Opens at L: its bars fit half the width.
      default_size: "L",
      form: "bars",
      source: %{
        routes: [
          "GET /api/v1/valuation",
          "GET /api/v1/views/:view_id/valuation",
          "GET /api/v1/securities/:security_id/metrics"
        ],
        function: {Portfolixir.Catalog.SecurityMetrics, :for_security, 2},
        note:
          "The securities are the positions the scope holds today (the valuation read's, " <>
            "a view's or every depot's); one metrics read per security: " <>
            "metrics.distance_to_extremes.distance_to_high_pct and its high, and " <>
            "metrics.max_drawdown[\"365d\"].value; listed by the distance, ascending, a " <>
            "refused one last."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "crash_chart",
      title: "Dips and crashes",
      description: gettext_noop("The falls of the world market: name, length, depth, recovery."),
      group: "risk",
      # Sprint 32 S5 (I61; board 11 ①, ②): the crash benchmark's closes with
      # every crash window shaded and named; L and XL, XL the year, a copy
      # pinned to 1M the zoom. „Zeile“ (Sprint 46 C1; board 01 ⑥) lists every
      # fall of the period under the course, as long as it gets.
      sizes: ~w(L XL row),
      # Opens as „Zeile“: every fall of the period needs the width and the height.
      default_size: "row",
      # Over every stored close: the dashboards' year holds one fall or two, so
      # the count, the deepest and the longest said the same one and the list
      # was a line. L follows the dashboard: half the width holds one or two
      # falls of any period, and it is the size pinned as the zoom.
      begins_with: %{"XL" => %{"period" => "max"}, "row" => %{"period" => "max"}},
      form: "falls",
      source: %{
        routes: ["GET /api/v1/crashes", "GET /api/v1/securities/:security_id/quotes"],
        function: {Portfolixir.Crashes, :list_windows, 1},
        note:
          "The windows of GET /api/v1/crashes?min_depth=dip that overlap the period (a " <>
            "detected one from its start to recovered_on, or to today while provisional; a manual one to its " <>
            "trough) over the crash benchmark's quotes from the period's from to its to, " <>
            "their adjusted_close. How far it is below its high today is of every stored " <>
            "close, not of the period's: last_decline of the window that runs, if one does."
      },
      period: @crash_chart_period,
      scope: :none,
      compact: true
    },
    %{
      key: "dips",
      title: "Dips compared",
      description: gettext_noop("How the positions did in every single fall."),
      group: "risk",
      # Sprint 44 W1 (ADR-0062's amendment of 2027-01-01; board
      # ux-design-2027-01-01-sprint44/01 ①): six falls at XL, three at L.
      sizes: ~w(L XL),
      # Opens at XL: six falls and whole names; the L has room for three.
      default_size: "XL",
      form: "heat",
      source: %{
        routes: ["GET /api/v1/crashes/comparison", "GET /api/v1/views/:view_id/valuation"],
        function: {Portfolixir.Crashes, :comparison, 2},
        note:
          "min_depth=dip or crash, windows=6 (20 at the full size), over universe=view:<id> " <>
            "(the widget's view; held without one) or universe=catalogue; order is the " <>
            "column's: fell_less, back_first, name, or return, rise or days_back with a " <>
            "window's key. An L draws the three newest windows, its counts run over the six."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    # --- S32 S5 end ---
    # --- S32 W2 begin ---
    %{
      key: "allocation",
      title: "Allocation",
      description: gettext_noop("The wealth as a ring, from the category down to the position."),
      group: "allocation",
      # Sprint 32 W2 (I57; board 02 ②): the section „Allokation“ —
      # tree or positions, the sunburst, the drift table with the
      # display-only hints of ADR-0023, the classification choice — a
      # section widget in the size „Zeile“.
      sizes: ~w(row),
      default_size: "row",
      form: "ring",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/allocation"],
        function: {Portfolixir.Portfolios.Allocation, :for_portfolio, 3},
        note:
          "The allocation read of the first portfolio: " <>
            "classification_id the tree picked (the default steering tree until one is), " <>
            "view= the widget's view; min_drift= is the drift chips'."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    # --- S32 W2 end ---
    # --- S32 W3 begin ---
    %{
      key: "snapshot_comparison",
      title: "Comparison against a snapshot",
      description:
        gettext_noop("The portfolio against what it was, frozen on the day of a snapshot."),
      group: "performance",
      # Sprint 32 W3 (I57; board 02 ②): the comparison that heads the
      # page „Snapshots“ (ADR-0027), a section widget in the size „Zeile“;
      # a snapshot carries its own scope, so it takes no view.
      sizes: ~w(row),
      default_size: "row",
      form: "line",
      source: %{
        routes: [
          "GET /api/v1/snapshots",
          "GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison"
        ],
        function: {Portfolixir.Portfolios.SnapshotComparison, :for_snapshot, 2},
        note:
          "The snapshot compared is the newest of GET /api/v1/snapshots until the list " <>
            "picks another; its comparison in the first portfolio, as the Snapshots page " <>
            "reads it."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "snapshot_list",
      title: "Snapshot list",
      description: gettext_noop("All snapshots with their date and their view."),
      group: "performance",
      # Sprint 32 W3 (I57; board 02 ②): the tab's list of snapshots; a
      # snapshot is made and deleted on the tab, linked („Neuer Snapshot →“).
      sizes: ~w(row),
      default_size: "row",
      form: "dates",
      source: %{
        routes: ["GET /api/v1/snapshots"],
        function: {Portfolixir.Portfolios.Snapshots, :list_snapshots, 1},
        note: nil
      },
      period: :none,
      scope: :none,
      compact: true
    },
    # --- S32 W3 end ---
    # --- S32 W4 begin ---
    %{
      key: "own_rules",
      title: "Own rules",
      description: gettext_noop("The operator's own limits, and whether they are kept."),
      group: "risk",
      # Sprint 32 W4 (I57; board 02 ②): the operator's own rules and their
      # findings (ADR-0049 §9); the rule dialog stays on the Risk tab.
      sizes: ~w(row),
      default_size: "row",
      form: "target",
      source: %{
        routes: [
          "GET /api/v1/portfolios/:portfolio_id/policy_findings",
          "GET /api/v1/portfolios/:portfolio_id/policy_rules"
        ],
        function: {Portfolixir.Portfolios.PolicyFindings, :for_portfolio, 2},
        note:
          "The findings of the rules in force for the widget's view, breached and " <>
            "undetermined first, with view=; the rules' list for the scheduled and the " <>
            "retired ones."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "key_figures",
      title: "Risk figures",
      description: gettext_noop("Volatility, largest fall and correlation."),
      group: "risk",
      # Sprint 32 W4: the risk figures of the Risk tab (ADR-0047 §3);
      # M the volatility, the drawdown and the risk-adjusted return.
      sizes: ~w(M row),
      # Opens at „Zeile“: the correlation is „Zeile“'s alone.
      default_size: "row",
      form: "number",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/risk"],
        function: {Portfolixir.Portfolios.Risk, :for_portfolio, 2},
        note:
          "metrics of the risk read with view=: volatility, max_drawdown and " <>
            "risk_adjusted_return of the window 365d, and correlations."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "crash_section",
      title: "Crashes",
      description: gettext_noop("What lost and what gained in one particular fall."),
      group: "risk",
      # Sprint 32 W4: the Risk tab's whole section „Crashes“ (ADR-0058 §9);
      # „Dips im Vergleich“ (`dips`) is its compact relative.
      sizes: ~w(row),
      default_size: "row",
      form: "bars",
      source: %{
        routes: [
          "GET /api/v1/crashes",
          "GET /api/v1/crashes/:key/rankings",
          "GET /api/v1/views/:view_id/performance"
        ],
        function: {Portfolixir.Crashes, :rankings, 3},
        note:
          "The window picked (the newest until one is), its list (losers, winners or " <>
            "rebounders) over universe=view:<id> (held without a view) or catalogue; the " <>
            "view's first booking day, from its performance read, says whether Holdings " <>
            "can show the window."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "top_holdings",
      title: "Largest single names",
      description: gettext_noop("The largest positions with their weight and the threshold."),
      group: "risk",
      # Sprint 32 W4: the lens's Top-N single names, generic thresholds.
      sizes: ~w(row),
      default_size: "row",
      form: "target",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/risk"],
        function: {Portfolixir.Portfolios.Risk, :for_portfolio, 2},
        note: "top_holdings of the risk read with view=, each weight on the steerable basis."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "concentration",
      title: "Concentration risk",
      description: gettext_noop("Whether the portfolio hangs on a few positions."),
      group: "risk",
      # Sprint 32 W4: the HHI with its band; S the figure alone.
      sizes: ~w(S row),
      # Opens at S: one figure and the scale that explains it.
      default_size: "S",
      form: "number",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/risk"],
        function: {Portfolixir.Portfolios.Risk, :for_portfolio, 2},
        note: "hhi of the risk read with view=: its value and band."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "asset_class_limits",
      title: "Asset-class caps",
      description: gettext_noop("Whether an asset class is above its cap."),
      group: "risk",
      # Sprint 32 W4: the asset-class caps and the correlations' table.
      sizes: ~w(row),
      default_size: "row",
      form: "target",
      source: %{
        routes: ["GET /api/v1/portfolios/:portfolio_id/risk"],
        function: {Portfolixir.Portfolios.Risk, :for_portfolio, 2},
        note:
          "asset_class_caps and asset_class_violations of the risk read (none " <>
            "configured on the screen), and metrics.correlations."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    # --- S32 W4 end ---
    # --- S32 W1 begin ---
    # Sprint 32 W1 (I57; board 02 ①): the sections of „Bestände“
    # as section widgets, each drawn by its module under
    # `PortfolixirWeb.Dashboard.Widgets` from the read its section reads.
    %{
      key: "wealth_key_figures",
      title: "Key figures",
      description: gettext_noop("Total value, result and return, with the split by asset class."),
      group: "overview",
      # Board 06 ① A at „Zeile“; S what the total consists of, M the same and
      # the three returns, neither the total (amendment of 2026-12-31).
      sizes: ~w(S M row),
      # Opens at „Zeile“: the total and the split together are „Zeile“'s alone.
      default_size: "row",
      form: "number",
      source: %{
        routes: [
          "GET /api/v1/valuation",
          "GET /api/v1/views/:view_id/valuation",
          "GET /api/v1/performance",
          "GET /api/v1/views/:view_id/performance"
        ],
        function: {Portfolixir.Portfolios.Performance, :for_view, 2},
        note:
          "The shares of the asset classes and the cash, " <>
            "by_asset_class of the valuation read, at every size; at row also its total, " <>
            "securities, cash and cash quote; at M and row " <>
            "result (end_value - start_value - net_external_flows), " <>
            "ttwror, irr (mwr under a year), the bridge start_value + net_external_flows " <>
            "+ result = end_value, wealth_multiple and unrated_value of the performance " <>
            "read with the period's parameters. At row with settings.form line it draws the " <>
            "total, the cash quote and the ttwror alone."
      },
      period: @performance_period,
      scope: :view,
      compact: true
    },
    %{
      key: "data_notes",
      title: "Data notes",
      description: gettext_noop("Why the total may differ from what is expected."),
      group: "overview",
      # „Zeile“ only, drawn only while a note exists (plan W1).
      sizes: ~w(row),
      default_size: "row",
      form: "list",
      source: %{
        routes: [
          "GET /api/v1/valuation",
          "GET /api/v1/views/:view_id/valuation",
          "GET /api/v1/performance",
          "GET /api/v1/holdings/negative",
          "GET /api/v1/securities"
        ],
        function: {Portfolixir.Portfolios.Valuation, :for_view, 2},
        note:
          "The valuation read's positions without a " <>
            "price or a rate, at a trade price or an old quote, and its cash without a " <>
            "rate; the performance read's suspect_dates; the negative holdings; the bonds " <>
            "on two scales and the implausible quotes " <>
            "(GET /api/v1/securities?data_quality=<finding>)."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "contribution",
      title: "Contribution by position",
      description: gettext_noop("How much each position added to the result or took from it."),
      group: "performance",
      # „Zeile“ the whole table; L the period's result and the six largest
      # (Sprint 38 C3), XL the eight largest with their start and end
      # value (plan W1).
      sizes: ~w(L XL row),
      # Opens at L: the five that count most; „Zeile“ has every position.
      default_size: "L",
      form: "bars",
      source: %{
        routes: [
          "GET /api/v1/performance/contribution",
          "GET /api/v1/views/:view_id/performance/contribution"
        ],
        function: {Portfolixir.Portfolios.Performance.Contribution, :for_view, 2},
        note:
          "The positions, the remainder and " <>
            "totals.result of the contribution read with the period's parameters; L and " <>
            "XL the largest positions by the absolute contribution."
      },
      period: @performance_period,
      scope: :view,
      compact: true
    },
    %{
      key: "positions",
      title: "Positions",
      description: gettext_noop("Every position by depot, with a choice of columns."),
      group: "overview",
      # „Zeile“ only: the section is its table and its column picker (plan
      # W1); a fixed tile would show neither.
      sizes: ~w(row),
      default_size: "row",
      form: "table",
      source: %{
        routes: [
          "GET /api/v1/portfolios/:portfolio_id/holdings",
          "GET /api/v1/valuation",
          "GET /api/v1/views/:view_id/valuation"
        ],
        function: {Portfolixir.Ledger, :holdings_for_portfolio, 1},
        note:
          "Each portfolio's holdings projection narrowed to " <>
            "the view's depots and securities, the picker's columns its fields; the market " <>
            "value the view valuation's positions[].market_value for the same depot and " <>
            "security."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    %{
      key: "cash_accounts",
      title: "Cash accounts",
      description: gettext_noop("The balance of each account, and the cash quote."),
      group: "overview",
      # „Zeile“ the section's table; S the scope's cash (plan W1).
      sizes: ~w(S row),
      # Opens at „Zeile“: the S sums the accounts, „Zeile“ lists them.
      default_size: "row",
      form: "table",
      source: %{
        routes: ["GET /api/v1/valuation", "GET /api/v1/views/:view_id/valuation"],
        function: {Portfolixir.Portfolios.Valuation, :for_view, 2},
        note:
          "The valuation read's cash_balances, each " <>
            "account's balance in its own currency; at S its total_cash."
      },
      period: :none,
      scope: :view,
      compact: true
    },
    # --- S32 W1 end ---
    # --- S42 T1 begin ---
    # Sprint 42 T1 (ADR-0062's amendment of 2026-12-13, point 2; board
    # ux-design-2026-12-13-sprint41/03 A): the budget section of the tab
    # „Steuern“ as a section widget in the group „Steuern“. The taxpayer
    # and the tax year are the widget's own switches in its head, not
    # stored, opening where the page opens: a tax year is the year of a
    # bank's statement, not a period's window, and a statement carries no
    # view.
    %{
      key: "tax_budget",
      title: "Tax-free trim budget",
      description:
        gettext_noop(
          "How much gain a tax year still leaves tax-free, by its recorded statements."
        ),
      group: "tax",
      sizes: ~w(row),
      default_size: "row",
      form: "table",
      source: %{
        routes: ["GET /api/v1/tax/trim_budget"],
        function: {Portfolixir.Tax, :holder_summary, 2},
        note:
          "The roll-up of the latest recorded statement per institution for the " <>
            "widget's holder= and tax_year=, as the Tax page reads it: the budget is " <>
            "loss_pot_equities + loss_pot_other + allowance_remaining, stated with its " <>
            "as_of and its staleness."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    # --- S42 T1 end ---
    # --- S42 T2 begin ---
    # Sprint 42 T2 (ADR-0062's amendment of 2026-12-13, point 2, and of
    # 2026-12-17, point 3): the tab's recorded statements, with the same
    # two switches. The forms stay on the page, which the widget's links
    # open with the form open (`/tax?form=statement`, `/tax?form=order`);
    # a statement is corrected and deleted there.
    %{
      key: "tax_statements",
      title: "Recorded statements",
      description: gettext_noop("The recorded tax statements, by bank."),
      group: "tax",
      sizes: ~w(row),
      default_size: "row",
      form: "table",
      source: %{
        routes: ["GET /api/v1/tax/statement_snapshots"],
        function: {Portfolixir.Tax, :list_snapshots, 1},
        note:
          "The statements of the widget's holder= and tax_year=, newest as_of first, " <>
            "each with its tax_free_trim_budget and findings, as the Tax page lists them."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    # --- S42 T2 end ---
    # --- S42 P1 begin ---
    # Sprint 42 P1 (ADR-0062's amendment of 2026-12-13, point 2, and of
    # 2026-12-17, point 4; boards ux-design-2026-12-13-sprint41/03 and
    # ux-design-2026-12-17-sprint42/01 ①): the two sections of the page
    # „Prognosen“, one read each. Their filters are each widget's own, for
    # the page's life, never stored; a prediction belongs to no view and
    # the page reads no period (ADR-0055 §4), so neither takes one. The
    # read's `from`/`to` stays the agent's refinement.
    %{
      key: "prediction_calibration",
      title: "Calibration",
      description: gettext_noop("How well the recorded predictions came true."),
      group: "analyses",
      sizes: ~w(row),
      default_size: "row",
      form: "number",
      source: %{
        routes: ["GET /api/v1/predictions/calibration"],
        function: {Portfolixir.Predictions, :calibration_report, 2},
        note:
          "The calibration report over every security, filtered by the widget's own " <>
            "author and model, as the Predictions page reads it; its computation_basis " <>
            "stands in the widget's info."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "prediction_list",
      title: "All predictions",
      description: gettext_noop("Every prediction with its probability and its outcome."),
      group: "analyses",
      sizes: ~w(row),
      default_size: "row",
      form: "list",
      source: %{
        routes: ["GET /api/v1/predictions"],
        function: {Portfolixir.Predictions, :list_with_resolution, 2},
        note:
          "Every prediction with its resolution, newest first, filtered by the widget's " <>
            "own status, author and model; Due is the read's due_before today, as the " <>
            "Predictions page lists it."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    # --- S42 P1 end ---
    # --- S45 C begin ---
    # Sprint 45 C (ADR-0062's second amendment of 2027-01-01, points 1 to 3;
    # board ux-design-2027-01-01-sprint45/02; #1611): what the page „Cashflow“
    # showed, as sections, one read each. A section shows every year over
    # every portfolio, so none takes a period or a view.
    %{
      key: "income",
      title: "Income",
      description: gettext_noop("Dividends and interest by year and by position."),
      group: "cashflow",
      sizes: ~w(row),
      default_size: "row",
      form: "bars",
      source: %{
        routes: ["GET /api/v1/income"],
        function: {Portfolixir.Portfolios.Income, :report, 1},
        note:
          "annual as a row per year, each opening its months, gross; the five securities " <>
            "with the largest gross of positions, summed over their payment currencies; and " <>
            "positions, a row per security and payment currency."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "external_flows",
      title: "Deposits & withdrawals",
      description: gettext_noop("What was paid in and taken out."),
      group: "cashflow",
      sizes: ~w(row),
      default_size: "row",
      form: "bars",
      source: %{
        routes: ["GET /api/v1/external_flows"],
        function: {Portfolixir.Portfolios.ExternalFlows, :report, 1},
        note: "annual as a row per year, each opening its months."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "costs",
      title: "Costs",
      description: gettext_noop("Fees and taxes by year."),
      group: "cashflow",
      sizes: ~w(row),
      default_size: "row",
      form: "bars",
      source: %{
        routes: ["GET /api/v1/costs"],
        function: {Portfolixir.Portfolios.Costs, :report, 1},
        note: "annual as a row per year, each opening its months."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "realized_gains",
      title: "Trades",
      description: gettext_noop("Closed purchases and sales with their gain."),
      group: "cashflow",
      sizes: ~w(row),
      default_size: "row",
      form: "table",
      source: %{
        routes: ["GET /api/v1/realized_gains"],
        function: {Portfolixir.Portfolios.RealizedGains, :report, 1},
        note:
          "summary as three figures; annual as a row per year, each opening its months; and " <>
            "trades, a row per closed trade, the newest first."
      },
      period: :none,
      scope: :none,
      compact: true
    },
    %{
      key: "sale_hindsight",
      title: "After the sale",
      description: gettext_noop("How it went on after a sale, set against a comparison."),
      group: "cashflow",
      sizes: ~w(row),
      default_size: "row",
      form: "table",
      source: %{
        routes: ["GET /api/v1/sales/hindsight"],
        function: {Portfolixir.Portfolios.Performance.SaleHindsight, :report, 1},
        note:
          "rows with their four spans against the comparison chosen in the widget: benchmark " <>
            "none, rate:<decimal> or security:<id>, or include=reinvestment; without a " <>
            "choice the first flagged benchmark."
      },
      period: :none,
      scope: :none,
      compact: true
    }
    # --- S45 C end ---
  ]

  @by_key Map.new(@kinds, &{&1.key, &1})
  @keys Enum.map(@kinds, & &1.key)

  @type size :: String.t()
  @type period_rule ::
          :none
          | %{
              periods: [String.t()],
              param: String.t(),
              values: %{String.t() => String.t()},
              ranges: [String.t()],
              years: [String.t()],
              keyed: %{String.t() => String.t()},
              spans: [%{window: String.t(), up_to_days: pos_integer()}],
              spans_else: String.t() | nil,
              translated: [String.t()]
            }
  @type kind :: %{
          optional(:begins_with) => %{size() => %{String.t() => String.t()}},
          key: String.t(),
          title: String.t(),
          description: String.t(),
          group: String.t(),
          sizes: [size()],
          default_size: size(),
          form: String.t(),
          source: %{routes: [String.t()], function: mfa(), note: String.t() | nil},
          period: period_rule(),
          scope: :view | :none,
          compact: true
        }

  @doc "Every registered kind, in the catalogue's order."
  @spec kinds() :: [kind()]
  def kinds, do: @kinds

  @doc "Every registered kind's key, in the catalogue's order."
  @spec keys() :: [String.t()]
  def keys, do: @keys

  @doc """
  The kind registered under `key`, matched as a string: `{:ok, kind}`, or
  `:error` for an unknown key and for anything that is not a binary.
  """
  @spec fetch(term()) :: {:ok, kind()} | :error
  def fetch(key) when is_binary(key), do: Map.fetch(@by_key, key)
  def fetch(_key), do: :error

  @doc """
  What the kind `key`'s full size draws (ADR-0062's addition of
  2026-12-15, point 6; Sprint 41 F1): its „Zeile“ (`row`) where it
  registers one, else its largest grid size; always one of its registered
  sizes, never `full`. `nil` for an unknown key and for anything that is
  not a binary.
  """
  @spec full_form(term()) :: size() | nil
  def full_form(key) do
    case fetch(key) do
      {:ok, %{sizes: sizes}} ->
        if "row" in sizes,
          do: "row",
          else: sizes |> Enum.filter(&Map.has_key?(@dimensions, &1)) |> List.last()

      :error ->
        nil
    end
  end

  @doc """
  The settings a layout item of the kind `key` at `size` keeps besides a
  view and a period, each with the values it takes, the first the one that
  counts where none is kept (ADR-0062's amendments of 2026-12-31 and
  2027-01-01, point 3 of each): `mode` and `level` for `performance` at
  `row`, `mode` and `depth` for `dips`, `form` for `wealth_key_figures` at
  `row` (the third of that day, point 8), and none for any other.
  """
  @spec settings(term(), term()) :: %{String.t() => [String.t(), ...]}
  def settings(key, size), do: Map.get(@settings, {key, size}, %{})

  @doc """
  The settings a new item of the kind `key` at `size` begins with, as a layout
  item names them; an empty map for most, which follow the dashboard, and for a
  kind or a size that is none (Sprint 46; board
  `ux-design-2027-01-01-sprint46/01` ⑥, whose „Dips und Crashes“ reads Max).
  """
  @spec begins_with(term(), term()) :: %{String.t() => String.t()}
  def begins_with(key, size) do
    case fetch(key) do
      {:ok, %{begins_with: %{^size => settings}}} -> settings
      _none -> %{}
    end
  end

  @doc "The sizes a kind may support: the four families, `row` and `full`."
  @spec sizes() :: [size()]
  def sizes, do: @sizes

  @doc """
  The width and height on the 12-column grid of a grid size, or `:error`
  for `full` (the full size, opened in place, not a grid size) and
  anything else.
  """
  @spec dimensions(term()) :: {:ok, {pos_integer(), pos_integer()}} | :error
  def dimensions(size) when is_binary(size), do: Map.fetch(@dimensions, size)
  def dimensions(_size), do: :error

  @doc """
  The widget family a grid size names (Apple's WidgetKit families):
  `"small"`, `"medium"`, `"large"`, `"extra large"`; `nil` for anything
  else.
  """
  @spec family(term()) :: String.t() | nil
  def family(size) when is_binary(size), do: Map.get(@families, size)
  def family(_size), do: nil

  @doc """
  How a grid size is drawn: `"fixed"`, its rows' fixed height (the
  families), or `"content"`, as tall as its content (`row`, „Zeile“);
  `nil` for anything else.
  """
  @spec height(term()) :: String.t() | nil
  def height("row"), do: "content"
  def height(size) when is_map_key(@families, size), do: "fixed"
  def height(_size), do: nil

  @doc "The catalogue's groups, in its order."
  @spec groups() :: [String.t()]
  def groups, do: @groups

  @doc """
  The periods above every dashboard: the fixed keys of the period
  vocabulary (`Portfolixir.Periods.keys/0`, ADR-0062 §5 as amended on
  2026-11-25).
  """
  @spec periods() :: [String.t()]
  def periods, do: @periods

  @doc "The dashboard's default period: one year."
  @spec default_period() :: String.t()
  def default_period, do: @default_period

  @doc """
  Whether the kind `key` answers the dashboard period `period`: a key of
  the vocabulary by its form (`Portfolixir.Periods.key?/1`), for a kind
  with a period rule.
  """
  @spec takes_period?(term(), term()) :: boolean()
  def takes_period?(key, period) when is_binary(period) do
    case fetch(key) do
      {:ok, %{period: %{periods: periods}}} -> period in periods or Periods.key?(period)
      _none -> false
    end
  end

  def takes_period?(_key, _period), do: false

  @doc """
  Whether the kind `key` answers `period` with another span than the
  period's own, which the screen names („folgt · Quartal“ for 3M).
  """
  @spec translated?(term(), term()) :: boolean()
  def translated?(key, period) do
    case fetch(key) do
      {:ok, %{period: %{translated: translated}}} when is_binary(period) ->
        period in translated or (keyed?(period) and "year:YYYY" in translated) or
          (Periods.saved_id(period) != :error and "saved:<id>" in translated)

      _none ->
        false
    end
  end

  @doc """
  The query parameters of the kind's source route for the dashboard period
  `period` on `today`: `{:ok, %{"window" => "quarter"}}`, `{:ok,
  %{"period" => "ytd"}}`, `{:ok, %{"year" => "2025"}}`, or for a range
  `{:ok, %{"from" => "2026-10-22", "to" => "2026-11-21"}}`, as
  `Portfolixir.Periods.resolve/3` spans it (`saved`, where a stored
  period is looked up, as there). `{:error, :no_period}` for a
  kind that takes none, `{:error, :unknown_period}` for a period it does
  not answer, or one that has not begun on `today`, `{:error,
  :unknown_kind}` for an unknown key.
  """
  @spec source_params(term(), term(), Date.t(), :stored | [Periods.SavedPeriod.t()]) ::
          {:ok, %{String.t() => String.t()}}
          | {:error, :no_period | :unknown_period | :unknown_kind}
  def source_params(key, period, %Date{} = today, saved \\ :stored) do
    case fetch(key) do
      :error -> {:error, :unknown_kind}
      {:ok, %{period: :none}} -> {:error, :no_period}
      {:ok, %{period: rule}} -> rule_params(rule, period, today, saved)
    end
  end

  # The period resolved first, so a quarter or a year not yet begun is no
  # period for any kind; then the rule's own value, a range or a year as
  # the vocabulary spans it.
  defp rule_params(%{param: param, values: values, keyed: keyed} = rule, period, today, saved) do
    case Periods.resolve(period, today, saved) do
      {:ok, term} ->
        cond do
          Map.has_key?(values, period) ->
            {:ok, %{param => Map.fetch!(values, period)}}

          keyed?(period) and is_map_key(keyed, "year:YYYY") ->
            {:ok, %{param => keyed["year:YYYY"]}}

          rule.spans != [] ->
            {:ok, %{param => span_window(rule, term)}}

          # Sprint 32 S5: „Crash-Chart“ reads every period as a whole range.
          Map.get(rule, :whole_ranges, false) ->
            spelled(whole_range(term, today))

          true ->
            spelled(term)
        end

      {:error, _refusal} ->
        {:error, :unknown_period}
    end
  end

  # The window an own period's span comes nearest to, by its days.
  defp span_window(%{spans: spans, spans_else: fallback}, {:range, from, to}) do
    days = Date.diff(to, from) + 1

    case Enum.find(spans, &(days <= &1.up_to_days)) do
      %{window: window} -> window
      nil -> fallback
    end
  end

  defp spelled({:range, from, to}),
    do: {:ok, %{"from" => Date.to_iso8601(from), "to" => Date.to_iso8601(to)}}

  defp spelled({:year, year}), do: {:ok, %{"year" => Integer.to_string(year)}}
  defp spelled(_key), do: {:error, :unknown_period}

  defp keyed?(period), do: is_binary(period) and String.starts_with?(period, "year:")

  # --- S32 S5 begin ---
  # A whole range from the period's first day to its last, for a kind that
  # reads a series over the period itself („Crash-Chart“): a range as the
  # vocabulary spans it; YTD from 1 January, 1J, 3J and 5J the day after
  # the date as many years back, Max from the series' floor, each to
  # today; a year from 1 January to 31 December, or to today while it runs.
  defp whole_range({:range, from, to}, _today), do: {:range, from, to}
  defp whole_range("ytd", today), do: {:range, Date.new!(today.year, 1, 1), today}
  defp whole_range("max", today), do: {:range, ~D[1900-01-01], today}

  defp whole_range({:year, year}, today),
    do: {:range, Date.new!(year, 1, 1), Enum.min([Date.new!(year, 12, 31), today], Date)}

  defp whole_range(years_back, today) when years_back in ~w(1y 3y 5y) do
    years = String.to_integer(String.trim_trailing(years_back, "y"))
    {:range, today |> Date.shift(year: -years) |> Date.add(1), today}
  end

  defp whole_range(_term, _today), do: :error
  # --- S32 S5 end ---

  @doc "`{module, name, arity}` written as Elixir names it: `Mod.fun/2`."
  @spec function_name(mfa()) :: String.t()
  def function_name({module, name, arity}),
    do: "#{inspect(module)}.#{name}/#{arity}"

  @doc """
  The sentence that says what the kind shows, in the current locale; `nil`
  for an unknown key.
  """
  @spec description(term()) :: String.t() | nil
  def description(key) do
    case fetch(key) do
      {:ok, %{description: msgid}} -> Gettext.gettext(PortfolixirWeb.Gettext, msgid)
      :error -> nil
    end
  end

  @doc "The size the kind opens in when it is chosen; `nil` for an unknown key."
  @spec default_size(term()) :: size() | nil
  def default_size(key) do
    case fetch(key) do
      {:ok, %{default_size: size}} -> size
      :error -> nil
    end
  end

  @doc "The kind's title in the current locale; `nil` for an unknown key."
  @spec title(term()) :: String.t() | nil
  def title("total_value"), do: pgettext("widget kind", "Total value")
  def title("data_quality"), do: pgettext("widget kind", "Data quality")
  def title("due"), do: pgettext("widget kind", "Due")
  def title("off_target"), do: pgettext("widget kind", "Off target")
  def title("performance"), do: pgettext("widget kind", "Performance")
  def title("movers"), do: pgettext("widget kind", "Tops and flops")
  def title("monthly_returns"), do: pgettext("widget kind", "Monthly returns")
  def title("trading_activity"), do: pgettext("widget kind", "Trading activity")
  def title("snapshots"), do: pgettext("widget kind", "Snapshots")
  def title("allocation_drift"), do: pgettext("widget kind", "Allocation and drift")
  def title("bitcoin_cycle"), do: pgettext("widget kind", "Bitcoin cycle")
  def title("sale_review"), do: pgettext("widget kind", "Sale review")
  def title("distance_to_high"), do: pgettext("widget kind", "Distance to high")
  def title("crash_chart"), do: pgettext("widget kind", "Dips and crashes")
  def title("dips"), do: pgettext("widget kind", "Dips compared")
  # --- S32 W2 begin ---
  def title("allocation"), do: pgettext("widget kind", "Allocation")
  # --- S32 W2 end ---
  # --- S32 W3 begin ---
  def title("snapshot_comparison"), do: pgettext("widget kind", "Comparison against a snapshot")
  def title("snapshot_list"), do: pgettext("widget kind", "Snapshot list")
  # --- S32 W3 end ---
  # --- S32 W4 begin ---
  def title("own_rules"), do: pgettext("widget kind", "Own rules")
  def title("key_figures"), do: pgettext("widget kind", "Risk figures")
  def title("crash_section"), do: pgettext("widget kind", "Crashes")
  def title("top_holdings"), do: pgettext("widget kind", "Largest single names")
  def title("concentration"), do: pgettext("widget kind", "Concentration risk")
  def title("asset_class_limits"), do: pgettext("widget kind", "Asset-class caps")
  # --- S32 W4 end ---
  # --- S32 W1 begin ---
  def title("wealth_key_figures"), do: pgettext("widget kind", "Key figures")
  def title("data_notes"), do: pgettext("widget kind", "Data notes")
  def title("contribution"), do: pgettext("widget kind", "Contribution by position")
  def title("positions"), do: pgettext("widget kind", "Positions")
  def title("cash_accounts"), do: pgettext("widget kind", "Cash accounts")
  # --- S32 W1 end ---
  # --- S42 T1 begin ---
  def title("tax_budget"), do: pgettext("widget kind", "Tax-free trim budget")
  # --- S42 T1 end ---
  # --- S42 T2 begin ---
  def title("tax_statements"), do: pgettext("widget kind", "Recorded statements")
  # --- S42 T2 end ---
  # --- S42 P1 begin ---
  def title("prediction_calibration"), do: pgettext("widget kind", "Calibration")
  def title("prediction_list"), do: pgettext("widget kind", "All predictions")
  # --- S42 P1 end ---
  # --- S45 C begin ---
  def title("income"), do: pgettext("widget kind", "Income")
  def title("external_flows"), do: pgettext("widget kind", "Deposits & withdrawals")
  def title("costs"), do: pgettext("widget kind", "Costs")
  def title("realized_gains"), do: pgettext("widget kind", "Trades")
  def title("sale_hindsight"), do: pgettext("widget kind", "After the sale")
  # --- S45 C end ---
  def title(_key), do: nil

  @doc "The group's title in the current locale; `nil` for an unknown group."
  @spec group_title(term()) :: String.t() | nil
  def group_title("overview"), do: pgettext("widget group", "Overview")
  def group_title("performance"), do: pgettext("widget group", "Performance")
  def group_title("allocation"), do: pgettext("widget group", "Allocation")
  def group_title("risk"), do: pgettext("widget group", "Risk")
  def group_title("analyses"), do: pgettext("widget group", "Analyses")
  def group_title("cashflow"), do: pgettext("widget group", "Cash flow")
  def group_title("tax"), do: pgettext("widget group", "Taxes")
  def group_title(_group), do: nil
end
