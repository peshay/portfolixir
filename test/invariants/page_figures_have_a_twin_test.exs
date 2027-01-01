defmodule Portfolixir.Invariants.PageFiguresHaveATwinTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # User story (Sprint 40 P1, #1603; R-048 of the architecture triage):
  # As the owner who does not read code,
  # I want every figure the web layer computes itself to name the context
  # function or API field that answers the same figure, and the test that
  # holds the page against it,
  # so that a page and the agent's read cannot drift apart unnoticed: the
  # period result was written out three times in the web layer, and the
  # performance read did not answer it (fixed by P2).
  #
  # Acceptance criteria:
  # - Every call of `Decimal.add`, `Decimal.sub`, `Decimal.mult`,
  #   `Decimal.div`, `Decimal.to_float` and `Decimal.from_float` in
  #   lib/portfolixir_web.ex or a file under lib/portfolixir_web/ sits in a
  #   function registered below with its kind: `:figure` (a figure a reader
  #   could check), `:geometry` (chart coordinates, scales, pixel layout,
  #   axis ticks), `:unit` (the same figure in another unit or type, or
  #   rounded for display) or `:input` (what the operator typed, parsed). A
  #   function the registry does not name fails the test. The float
  #   conversions count because arithmetic on floats is arithmetic outside
  #   Decimal (the plan's "a float sum"): each function that converts says
  #   what for. A text read as a float (`Float.parse`, `String.to_float`,
  #   `List.to_float`, Erlang's `binary_to_float` and `list_to_float`) counts
  #   as a conversion: `Float.parse(Decimal.to_string(a))` is
  #   `Decimal.to_float(a)` in two steps.
  # - A `:figure` row names its twin and its pin (a test file, and a string
  #   that file holds naming the row), or says why no twin exists. There is
  #   no waiting state: a row lands with its pin or its reason (P3 wrote the
  #   last pins and removed the section that held the rows awaiting them).
  # - A row whose function no longer calls Decimal arithmetic fails, and so
  #   does a pin whose file is gone or no longer names its row.
  # - The scan is AST-based: a call in a comment, a doc or a string never
  #   counts. The attack cases at the end stay in the test.
  #
  # How the scan treats the ways around it:
  # - A row's key is {file, "Module.name/arity"}, the function that holds
  #   the calls with all its clauses, named with its module: a `defmodule`
  #   nested in another is its own module, so its functions never ride on
  #   a row of the outer module's.
  # - The pipe (`x |> Decimal.add(y)`) and the capture (`&Decimal.add/2`)
  #   hold the same remote-call node as the plain call, so they are found
  #   and counted against their enclosing function.
  # - `alias Decimal, as: D`, `require Decimal, as: D`, `import Decimal` and
  #   `defdelegate …, to: Decimal` are refused outright under the web
  #   layer, whatever the module then calls: with them `D.add/2`, a bare
  #   `add/2` or a delegate would be invisible to the scan. A plain
  #   `alias Decimal` renames nothing and is allowed. The modules that read a
  #   text as a float (`Float`, `String`, `List`, `:erlang`) are refused the
  #   same way.
  # - A call of one of the six on a receiver that is not a module named in
  #   the source (a variable, `@attr`, `money()`, `&1`) is refused, and so
  #   is `Decimal.unquote(op)(…)` or any computed function name on Decimal:
  #   the scan cannot know which module or function it reaches. `apply`
  #   with three arguments (also `Kernel.apply`, `Elixir.Kernel.apply`,
  #   `:erlang.apply`, `Function.capture`, piped or not) is refused when its
  #   module is Decimal, one that reads a text as a float, or not a module
  #   named in the source; `apply(__MODULE__, which, [])` names its module and
  #   passes. A module named in the source is an alias, `__MODULE__` or an
  #   atom.
  # - A template holds Elixir the AST keeps as a string. Inside a `~H`
  #   sigil (or `~L`, `~E`) and in a `.heex` file, each `{…}` and
  #   `<%= … %>` expression is parsed with `Code.string_to_quoted` and
  #   walked like the code around it, so an apply, a computed receiver or a
  #   call by `:"Elixir.Decimal"` is refused or counted as in code. A sigil
  #   counts against the function that holds it (three do today: both merge
  #   previews' differences and the risk lens's rate); a `.heex` file has no
  #   enclosing function and counts against {file, "(template)"}. What does
  #   not parse (an EEx comment, a block's `<% end %>`, a brace in a
  #   `<script>`, where HEEx reads none) is matched by @template_call, which
  #   counts `Decimal.op`, `"Elixir.Decimal".op`, a text read as a float and
  #   `apply(Decimal`: a match in a template comment counts too, stricter,
  #   never looser. lib/portfolixir_web/ holds no `.heex` file today; the
  #   glob reads any that lands.
  #
  # Known limits, stated, not covered:
  # - A helper outside lib/portfolixir_web/ that a page calls to do the
  #   arithmetic for it. Such a helper is a context function, so the figure
  #   it answers has an owner the API can serve.
  # - The registry names functions, not calls: a registered function may
  #   gain a clause or another sum unnoticed, an anonymous or nested
  #   function's calls count toward the function that holds it, and the
  #   callers of a registered helper are not followed (the charts'
  #   `to_float/1` and `chart_float/1` are registered as `:geometry`; what
  #   their callers compute with the floats is read by the row, not the
  #   scan).
  # - Integer arithmetic on rounded amounts (`Decimal.to_integer(a) +
  #   Decimal.to_integer(b)`) and an exponent edited by hand
  #   (`%{d | exp: d.exp + 2}`) are arithmetic the scan does not see.
  # - Other Decimal functions are not counted: `negate`, `abs`, `rem`,
  #   `div_int`, `sqrt`, `min`, `max`, `round`.
  # - `Code.eval_string` and its kin run code the scan reads as a string.
  # - A pin is checked for its file and a string that file holds, not for a
  #   test that asserts anything: the review reads the pin.
  #
  # Source: the plan's Lane P (sprint-plan-2026-12-12-sprint40.md, P1 and
  # D-1 item 7); the shape of context_web_boundary_test.exs.

  @ops [:add, :sub, :mult, :div, :to_float, :from_float]
  @text_to_float [
    {[:Float], :parse},
    {[:String], :to_float},
    {[:List], :to_float},
    {:erlang, :binary_to_float},
    {:erlang, :list_to_float}
  ]
  # The modules whose functions the scan counts, by the name it knows them by.
  @counted_modules [[:Decimal] | @text_to_float |> Enum.map(&elem(&1, 0)) |> Enum.uniq()]
  @defs [:def, :defp, :defmacro, :defmacrop]
  @template_sigils [:sigil_H, :sigil_L, :sigil_E]
  @template_call ~r/\bDecimal"?\s*\.\s*(add|sub|mult|div|to_float|from_float)\b|\b(Float\s*\.\s*parse|(String|List)\s*\.\s*to_float|(binary|list)_to_float)\b|\bapply\s*\(\s*:?"?(Elixir\.)?(Decimal|Float|String|List|erlang)\b/

  # -- the registry -------------------------------------------------------------
  #
  # Every key is {file, "Module.name/arity"}: the function that holds the
  # calls, all its clauses together, with the module that defines it.

  # A figure a reader could check, with its twin and its pin, or the reason
  # it has none.
  @figures %{
    {"lib/portfolixir_web/live/transactions/settlement_form.ex",
     "PortfolixirWeb.Transactions.SettlementForm.product/2"} => [
      twin:
        "the settlement form's amount from a typed rate: the saved booking's " <>
          "settlement_amount (GET /api/v1/transactions/:id); the booking as saved. " <>
          "The suggested amount is the same product at 1 / the stored rate on or " <>
          "before the booking day (GET /api/v1/exchange_rates), unrounded (#1608), " <>
          "pinned beside it: the prefilled rate and amount are the stored exchange " <>
          "rate's",
      pin:
        {"test/portfolixir_web/live/transaction_settlement_form_test.exs",
         "the typed amount's rate and the typed rate's amount are the saved booking's"}
    ],
    {"lib/portfolixir_web/live/transactions/settlement_form.ex",
     "PortfolixirWeb.Transactions.SettlementForm.ratio/2"} => [
      twin:
        "the settlement form's rate from a typed amount: the saved booking's " <>
          "settlement_fx_rate (GET /api/v1/transactions/:id), which the ledger derives " <>
          "from the two amounts at the same six places; the booking as saved",
      pin:
        {"test/portfolixir_web/live/transaction_settlement_form_test.exs",
         "the typed amount's rate and the typed rate's amount are the saved booking's"}
    ],
    {"lib/portfolixir_web/live/imports_live.ex", "PortfolixirWeb.ImportsLive.correction_totals/1"} =>
      [
        twin:
          "the import correction's total per cash account: what the confirm does to " <>
            "each account, GET /api/v1/cash_accounts balance after − before (no read " <>
            "answers a correction before it is confirmed); balances as of today",
        pin:
          {"test/portfolixir_web/live/imports_correction_confirm_live_test.exs",
           "the total per account is each account's balance change across the confirm"}
      ],
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.position_sum/2"} => [
      twin:
        "the plan editor's category sum (ADR-0030 §2): GET " <>
          "/api/v1/portfolios/:portfolio_id/position_targets, the category's " <>
          "target_weight rows summed and its effective_targets[] position_sum, in " <>
          "percent, the plan as saved",
      pin:
        {"test/portfolixir_web/live/classifications_position_targets_test.exs",
         "the category's position sum is the position targets read, summed"}
    ],
    {"lib/portfolixir_web/live/transactions/figures.ex",
     "PortfolixirWeb.Transactions.Figures.stored_value/1"} => [
      twin:
        "a booking's gross where it moves no cash: GET /api/v1/transactions/:id " <>
          "gross_amount, else quantity × price; one booking's own fields, no period",
      pin:
        {"test/portfolixir_web/live/transaction_history_cash_moved_test.exs",
         "a booking that moves no cash reads the booking's quantity × price"}
    ],
    {"lib/portfolixir_web/live/securities/booking_gross.ex",
     "PortfolixirWeb.Securities.BookingGross.amount/1"} => [
      twin:
        "a booking's gross: GET /api/v1/transactions/:id quantity × price, or its " <>
          "gross_amount where no price is stored; one booking's own fields, no " <>
          "period. The security merge preview's equal bookings print the tab's " <>
          "figure (#1607), held against it in securities_merge_live_test.exs",
      pin:
        {"test/portfolixir_web/live/securities_transactions_tab_test.exs",
         "a booking's gross is Income's, or the API's quantity × price"}
    ],
    {"lib/portfolixir_web/live/portfolio_accounts/merge_preview.ex",
     "PortfolixirWeb.PortfolioAccounts.MergePreview.cash_preview/1"} => [
      twin:
        "the cash account merge preview's difference between keeping and removing " <>
          "the equal bookings (in its template): GET " <>
          "/api/v1/cash_accounts/:id/merge_preview, the two outcomes' balance apart; " <>
          "balances as of today",
      pin:
        {"test/portfolixir_web/live/accounts_merge_live_test.exs",
         "the preview is the API's for that pair, and its sum follows the duplicate choice"}
    ],
    {"lib/portfolixir_web/live/portfolio_accounts/merge_preview.ex",
     "PortfolixirWeb.PortfolioAccounts.MergePreview.depot_collapse_effects/1"} => [
      twin:
        "GET /api/v1/securities_accounts/:id/merge_preview other_depots[] " <>
          "quantity_after − quantity_before of the \"true\" outcome; holdings as of today",
      pin:
        {"test/portfolixir_web/live/accounts_merge_live_test.exs",
         "a collapse's change in a third depot is the merge preview's other_depots"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex",
     "PortfolixirWeb.Securities.MergePreview.body/1"} => [
      twin:
        "the security merge preview's difference between keeping and removing the " <>
          "equal bookings, in shares (in its template): GET " <>
          "/api/v1/securities/:id/merge_preview, the two outcomes' after quantities " <>
          "summed and taken apart; holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the preview asks for the ISIN and the duplicates, and its sum is the API's"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex",
     "PortfolixirWeb.Securities.MergePreview.sum/2"} => [
      twin:
        "GET /api/v1/securities/:id/merge_preview positions[] quantities, summed per " <>
          "side; holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the preview asks for the ISIN and the duplicates, and its sum is the API's"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex",
     "PortfolixirWeb.Securities.MergePreview.holdings/2"} => [
      twin:
        "GET /api/v1/holdings/by_security quantity for each side (Source, Target); " <>
          "the target's holdings outside the source's depots plus GET " <>
          "/api/v1/securities/:id/merge_preview outcomes' positions[] after quantities, " <>
          "summed (Holdings afterwards, either answer); holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the preview asks for the ISIN and the duplicates, and its sum is the API's"}
    ],
    {"lib/portfolixir_web/live/portfolio/contribution_table.ex",
     "PortfolixirWeb.Portfolio.ContributionTable.sum/1"} => [
      twin:
        "GET /api/v1/performance/contribution positions[] start_value, net_flows, " <>
          "income, costs and end_value, summed per column (totals answers result only); " <>
          "period 1Y, view Everything",
      pin:
        {"test/portfolixir_web/live/dashboard_contribution_widget_test.exs",
         "the table is the contribution read, and its sum the badge's figure"}
    ],
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.visible_value/1"} => [
      twin:
        "GET /api/v1/category-results categories[].current_value (ADR-0041 §4). The " <>
          "Unsorted row's value is the same function over the securities the row lists " <>
          "beneath it, each printed with its own market value; no read answers that sum, " <>
          "because category-results reports categories, not the rest a tree files nowhere",
      pin:
        {"test/portfolixir_web/live/classification_tree_rows_test.exs",
         "a category shows its priced members' sum and names what it leaves out"}
    ],
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.point_display/3"} => [
      no_twin:
        "the percent mode's tooltip is the change from the drawn range's first " <>
          "close to the hovered close, both closes on the chart and in the quotes " <>
          "read; a change between two points of a range the reader picks is not a " <>
          "read's figure"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
     "PortfolixirWeb.Dashboard.Widgets.PerformanceSection.value_label/4"} => [
      no_twin:
        "the privacy mode's tooltip is the hovered value over the chart's first " <>
          "value, both points of the performance read's series[].value; it stands " <>
          "in for the hidden amount and no read answers the ratio"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex",
     "PortfolixirWeb.Dashboard.Widgets.KeyFigures.bridge/1"} => [
      no_twin:
        "the bridge's rounding gap: end − (start + flows + result), each term the " <>
          "performance read's figure rounded to the cent; it says how far the " <>
          "rounding moved the printed terms, and no read answers a display residue"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex",
     "PortfolixirWeb.Dashboard.Widgets.KeyFigures.apart/3"} => [
      no_twin:
        "the difference between two reads the warning prints side by side, the " <>
          "performance read's end_value and the valuation's total_with_cash; it is " <>
          "a consistency alarm across two twins, not a figure of its own"
    ],
    {"lib/portfolixir_web/live/imports_live.ex", "PortfolixirWeb.ImportsLive.correction_total/1"} =>
      [
        no_twin:
          "a sum over the per-account totals the same sentence names " <>
            "(correction_totals/1, its own row), formed only when all share one currency"
      ],
    {"lib/portfolixir_web/live/dashboard/widgets/income.ex",
     "PortfolixirWeb.Dashboard.Widgets.Income.sum/2"} => [
      no_twin:
        "a per-security sum over the income read's positions[] (one per security and " <>
          "payment currency), which the security's opened entry lists one by one"
    ],
    {"lib/portfolixir_web/live/sale_hindsight_section.ex",
     "PortfolixirWeb.SaleHindsightSection.invested/1"} => [
      no_twin:
        "a sum over the buys the sale's row lists beneath it, each with the " <>
          "hindsight read's reinvestment.buys[].amount_taken"
    ],
    {"lib/portfolixir_web/live/transactions/history_table.ex",
     "PortfolixirWeb.Transactions.HistoryTable.sum_amount/1"} => [
      no_twin:
        "the summary's per-kind, per-currency sum over the bookings the list shows, " <>
          "each the row's Betrag cell (the same tx_money/1)"
    ],
    {"lib/portfolixir_web/live/transactions/booking_delete_dialog.ex",
     "PortfolixirWeb.Transactions.BookingDeleteDialog.quantity_clauses/3"} => [
      no_twin:
        "a what-if before a delete: the holdings' own fold (Positions.calculate/1) " <>
          "over the security's bookings with the row and without it; no read answers " <>
          "a deletion before it happens, and after it the holdings read does"
    ]
  }

  @geometry %{
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex",
     "PortfolixirWeb.Dashboard.Widgets.KeyFigures.waterfall/1"} =>
      "where each step of the value bridge starts and ends on its way, the bars' " <>
        "ends; the step's figure is the bridge's own",
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex",
     "PortfolixirWeb.Dashboard.Widgets.KeyFigures.bar_style/2"} =>
      "a step's start and width in percent of the scale all steps share",
    {"lib/portfolixir_web/components/years_table.ex",
     "PortfolixirWeb.Components.YearsTable.drawn/3"} =>
      "a slot's amounts as floats for its bars' ends and the plot's axis; the " <>
        "table beside it prints the Decimals themselves",
    {"lib/portfolixir_web/components/years_table.ex",
     "PortfolixirWeb.Components.YearsTable.tick/3"} =>
      "an axis tick, a float the scale chose, as the Decimal its label " <>
        "prints at the step's places",
    {"lib/portfolixir_web/components/chart_plot.ex",
     "PortfolixirWeb.Components.ChartPlot.corners/5"} =>
      "a price box's corners as floats for the plot's x and y scales; the " <>
        "box's prices are printed from the read",
    {"lib/portfolixir_web/components/chart_plot.ex", "PortfolixirWeb.Components.ChartPlot.draw/2"} =>
      "the plot's points and boxes as floats for its axis range and SVG " <>
        "coordinates; the last value is printed from the Decimal itself",
    {"lib/portfolixir_web/components/chart_plot.ex",
     "PortfolixirWeb.Components.ChartPlot.bare_text/3"} =>
      "an axis value, a float the scale chose, as the Decimal its label prints " <>
        "without a sign",
    {"lib/portfolixir_web/components/chart_plot.ex",
     "PortfolixirWeb.Components.ChartPlot.height/2"} =>
      "a month's bar in parts of the plot's height",
    {"lib/portfolixir_web/components/chart_plot.ex",
     "PortfolixirWeb.Components.ChartPlot.month_bars/1"} =>
      "the largest amount of either side as a float, for the axis of the months' " <>
        "bars; the amounts are printed from the read",
    {"lib/portfolixir_web/components/chart_plot.ex",
     "PortfolixirWeb.Components.ChartPlot.tick_text/3"} =>
      "an axis tick, a float the scale chose, as the Decimal its label " <>
        "prints at the step's places",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.aligned_band/3"} =>
      "the analog band's price ends over the window's base close, the y of the " <>
        "band on the aligned chart; the band's prices are printed from the read",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.aligned_geometry/1"} =>
      "the aligned chart's log scale: each index (a close over the window's " <>
        "base close) as a float log10 for its y",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.aligned_marks/2"} =>
      "a top's or a low's close over the window's base close, the y of its mark " <>
        "on the aligned chart; the mark's text names its day",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.index_text/1"} =>
      "an aligned-chart tick, a power of two the log scale chose, as the " <>
        "Decimal its label prints",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.number/1"} =>
      "a label's x or y, written as text for the SVG, back as the float its box " <>
        "is measured with",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.timeline_values/3"} =>
      "the bands' and cones' prices as floats, so the price chart's axis " <>
        "reaches them; the prices are printed from the read",
    {"lib/portfolixir_web/components/cycle_chart.ex",
     "PortfolixirWeb.Components.CycleChart.to_float/1"} =>
      "an index as the float the aligned chart's y scale takes its log of",
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.chart_float/1"} =>
      "a close as the float the chart's scale draws; the tooltip prints the " <>
        "close as a Decimal",
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.format_axis_value/1"} =>
      "an axis tick, a float of the chart's geometry, as the Decimal its " <>
        "label prints",
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.format_percent/2"} =>
      "a percent axis tick, a float of the chart's geometry, as its signed " <>
        "label",
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.tick_text/2"} =>
      "an axis tick from the round-step scale, a float, as the Decimal its " <>
        "label prints",
    {"lib/portfolixir_web/live/dashboard/figures.ex", "PortfolixirWeb.Dashboard.Figures.parts/1"} =>
      "where a target bar's parts stand on its track, in percent of it; the figures are drawn beside it",
    {"lib/portfolixir_web/live/dashboard/figures.ex", "PortfolixirWeb.Dashboard.Figures.share/2"} =>
      "a value's place on a target bar's track, in percent, held inside it",
    {"lib/portfolixir_web/live/dashboard/figures.ex",
     "PortfolixirWeb.Dashboard.Figures.target_scale/1"} =>
      "the length of a list's tracks: its largest value or target and a twentieth of room",
    {"lib/portfolixir_web/live/dashboard/widget.ex",
     "PortfolixirWeb.Dashboard.Widget.bar_width/3"} =>
      "a bar's length in percent of the widget's track, against the largest bar",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.cash_node/2"} =>
      "the cash slice's angular span on the sunburst, its weight as a " <>
        "float; its percent and value are printed from the allocation read",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.layout_level/4"} =>
      "a ring's arcs on the sunburst, each category's weight as a float " <>
        "offset; percent and value are printed from the allocation read",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.layout_positions/4"} =>
      "the outer ring's arcs, each position's weight as a float offset; " <>
        "percent and value are printed from the allocation read",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.positive_unassigned_node/2"} =>
      "the unassigned slice's angular span on the sunburst, its weight as a " <>
        "float; its percent and value are printed from the allocation read",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.security_nodes/2"} =>
      "where a category's own positions start on its arc: their weights " <>
        "summed as floats, never printed",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex",
     "PortfolixirWeb.Dashboard.Widgets.AllocationDrift.bar_width/2"} =>
      "a drift bar's length in percent of its track, against the worst drift",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex",
     "PortfolixirWeb.Dashboard.Widgets.AllocationDrift.shares/1"} =>
      "the stacked bars' CSS widths, each weight in percent of the larger bar's " <>
        "sum; the weights are printed as the allocation read answers them",
    {"lib/portfolixir_web/live/dashboard/widgets/line.ex",
     "PortfolixirWeb.Dashboard.Widgets.Line.fraction/3"} =>
      "a value's height between the line's low and high, 0 to 1",
    {"lib/portfolixir_web/live/dashboard/widgets/line.ex",
     "PortfolixirWeb.Dashboard.Widgets.Line.path/3"} =>
      "the line widget's SVG path: the span between low and high for the y scale",
    {"lib/portfolixir_web/live/dashboard/widgets/monthly_returns.ex",
     "PortfolixirWeb.Dashboard.Widgets.MonthlyReturns.step/2"} =>
      "a cell's shade, which of the six fixed steps the month's return lies in; " <>
        "the return is printed from the read",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
     "PortfolixirWeb.Dashboard.Widgets.PerformanceSection.anchored_returns/2"} =>
      "a benchmark's drawn level, its growth set on the portfolio's level at the " <>
        "anchor day (ADR-0046's amendment of 2026-12-12, point 1); the tooltip " <>
        "prints the comparison's own cumulative_return (point 2)",
    {"lib/portfolixir_web/live/dashboard/widgets/positions.ex",
     "PortfolixirWeb.Dashboard.Widgets.Positions.percent/1"} =>
      "how wide a share or a return is drawn, for the tile from which the list is " <>
        "a table; the figure is printed as the read answers it",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex",
     "PortfolixirWeb.Dashboard.Widgets.RiskLens.hhi_position/1"} =>
      "the HHI marker's left offset in percent of the scale (0–10,000 to 0–100); " <>
        "the figure is printed as the risk read answers it",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_comparison.ex",
     "PortfolixirWeb.Dashboard.Widgets.SnapshotComparison.comparison_chart/1"} =>
      "the real series' change in percent as the float y of the overlay " <>
        "line; the cards and the table print the read's decimals",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.index_basis/1"} =>
      "the privacy mode's 100 % of the axis, the bands' total on the first day " <>
        "above zero; the ticks read in percent of it and the amount is never printed",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.lines_geometry/2"} =>
      "the TTWROR lines' SVG paths and starts: a return in percent as a float y",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.percent_tick/2"} =>
      "a TTWROR axis tick, a float the scale chose, as its signed label",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.runs/1"} =>
      "the TTWROR lines' unbroken runs, each return in percent as a float y",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.tick_label/3"} =>
      "an axis tick, a float the scale chose, as its label; in the privacy " <>
        "mode a whole percent of the axis's 100 % (index_basis/1)",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.to_float/1"} =>
      "a band's value as the float the stacked areas are drawn with; the " <>
        "table prints the read's decimals",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex",
     "PortfolixirWeb.Portfolio.StackedChart.unit/3"} =>
      "the privacy mode's axis unit, one percent of the index's total as a " <>
        "float; the amount is never printed",
    {"lib/portfolixir_web/live/risk/crash_section.ex",
     "PortfolixirWeb.Risk.CrashSection.bar_style/2"} =>
      "a drawdown bar's CSS left and width on the scale",
    {"lib/portfolixir_web/live/risk/crash_section.ex",
     "PortfolixirWeb.Risk.CrashSection.position/2"} =>
      "a value's offset in percent between the scale's ends",
    {"lib/portfolixir_web/live/risk/crash_section.ex",
     "PortfolixirWeb.Risk.CrashSection.round_to/3"} => "a scale end rounded out to the tick step",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "PortfolixirWeb.Risk.CrashSection.scale/1"} =>
      "the bars' scale: low, high and the tick step that fits four ticks",
    {"lib/portfolixir_web/live/risk/crash_section.ex",
     "PortfolixirWeb.Risk.CrashSection.tick_label/1"} =>
      "an axis tick's label in whole percent, a step the scale chose",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "PortfolixirWeb.Risk.CrashSection.ticks/1"} =>
      "the axis ticks from low to high by the step",
    {"lib/portfolixir_web/live/securities_live.ex",
     "PortfolixirWeb.SecuritiesLive.build_chart_overlays/6"} =>
      "the moving averages as the float y of their overlay lines; the " <>
        "metric grid prints the engine's decimals",
    {"lib/portfolixir_web/live/securities_live.ex",
     "PortfolixirWeb.SecuritiesLive.display_basis_point/2"} =>
      "an average-cost point in display basis as the float y of the cost " <>
        "line",
    {"lib/portfolixir_web/live/dashboard/widgets/tax_budget.ex",
     "PortfolixirWeb.Dashboard.Widgets.TaxBudget.utilisation/1"} =>
      "the allowance meter's fill width in whole percent, clamped to 0–100; the " <>
        "granted and used amounts are printed as the tax read answers them"
  }

  @unit %{
    {"lib/portfolixir_web/components/security_chart.ex",
     "PortfolixirWeb.Components.SecurityChart.chart_decimal/1"} =>
      "a chart value that arrives as a Decimal, an integer, a float or a " <>
        "string as the Decimal the tooltip prints, the same figure in another " <>
        "type; the quotes read answers decimals",
    {"lib/portfolixir_web/format.ex", "PortfolixirWeb.Format.file_size/1"} =>
      "a size in bytes as megabytes",
    {"lib/portfolixir_web/format.ex", "PortfolixirWeb.Format.millions/2"} =>
      "an amount in millions, for a place with room for a few characters",
    {"lib/portfolixir_web/format.ex", "PortfolixirWeb.Format.percent_as_displayed/1"} =>
      "a fraction as the percent the house format prints, rounded to one place, " <>
        "to decide the sign a reader sees",
    {"lib/portfolixir_web/live/dashboard/widgets/crash_chart.ex",
     "PortfolixirWeb.Dashboard.Widgets.CrashChart.depth_figure/1"} =>
      "a fall's depth as percent, to a second place where one place would read " <>
        "as a threshold it does not reach",
    {"lib/portfolixir_web/live/dashboard/widgets/cycle.ex",
     "PortfolixirWeb.Dashboard.Widgets.Cycle.in_unit/2"} =>
      "a band's price in thousands, as the axis of the picture writes them; the " <>
        "price itself stands beside the picture",
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.fraction_to_percent/1"} =>
      "a stored target weight (a fraction) as the percent the plan editor shows",
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.to_percent/1"} =>
      "a fraction PlanSum.compute/4 answers (the plan's sum, a parent's sum, the " <>
        "remainder) as the percent the editor prints",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex",
     "PortfolixirWeb.Dashboard.Widgets.AllocationDrift.threshold/0"} =>
      "Allocation.off_target_threshold/0 (a fraction) as the percentage points " <>
        "the screens name",
    {"lib/portfolixir_web/live/dashboard/widgets/monthly_returns.ex",
     "PortfolixirWeb.Dashboard.Widgets.MonthlyReturns.displayed_sign/2"} =>
      "the sign of a month's or a year's result in the unit the table prints it in, " <>
        "for its colour",
    {"lib/portfolixir_web/live/dashboard/widgets/monthly_returns.ex",
     "PortfolixirWeb.Dashboard.Widgets.MonthlyReturns.figure/2"} =>
      "the calendar's result of a month or a year in thousands or millions where " <>
        "the table stands in them; the tooltip has it to the cent",
    {"lib/portfolixir_web/live/dashboard/widgets/monthly_returns.ex",
     "PortfolixirWeb.Dashboard.Widgets.MonthlyReturns.scale/1"} =>
      "the largest month in thousands or millions, to pick the unit the whole table " <>
        "stands in",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
     "PortfolixirWeb.Dashboard.Widgets.PerformanceSection.active_rate_percent/1"} =>
      "the chosen fixed rate (a fraction) as the percent the picker's field shows",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
     "PortfolixirWeb.Dashboard.Widgets.PerformanceSection.benchmark_name/1"} =>
      "a fixed rate (a fraction) as the percent its name prints",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex",
     "PortfolixirWeb.Dashboard.Widgets.PerformanceSection.chart_series/4"} =>
      "the performance read's cumulative TTWROR (a fraction) as the percent the " <>
        "chart draws in TTWROR mode",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex",
     "PortfolixirWeb.Dashboard.Widgets.RiskLens.ratio_line/1"} =>
      "the risk read's risk_free_rate (a fraction) as the percent its line prints",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_comparison.ex",
     "PortfolixirWeb.Dashboard.Widgets.SnapshotComparison.percent_change/1"} =>
      "the snapshot comparison read's index (base 1) as the change in percent, " <>
        "the same figure in another unit: 1.05 draws +5",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_comparison.ex",
     "PortfolixirWeb.Dashboard.Widgets.SnapshotComparison.signed_fraction/1"} =>
      "the snapshot comparison read's index (base 1) as the signed change it " <>
        "prints, the same figure in another unit: 1.05 reads +5.0 %",
    {"lib/portfolixir_web/live/sale_hindsight_section.ex",
     "PortfolixirWeb.SaleHindsightSection.rate_text/1"} =>
      "a fixed rate (a fraction) as the percent the sentence prints",
    {"lib/portfolixir_web/live/securities/bond_strip.ex",
     "PortfolixirWeb.Securities.BondStrip.percent/1"} =>
      "a bond's stored ratio (coupon, yield) as the percent it prints",
    {"lib/portfolixir_web/live/securities_live.ex",
     "PortfolixirWeb.SecuritiesLive.decimal_for_display/1"} =>
      "a figure that arrives as a Decimal, an integer, a float or a string " <>
        "as the Decimal the page prints, the same figure in another type; the " <>
        "reads it prints are typed Decimal",
    {"lib/portfolixir_web/prediction_label.ex", "PortfolixirWeb.PredictionLabel.points/1"} =>
      "a prediction's fraction as the signed percentage points it prints",
    {"lib/portfolixir_web/prediction_label.ex", "PortfolixirWeb.PredictionLabel.whole_percent/1"} =>
      "a prediction's stored probability (a fraction) as whole percent",
    {"lib/portfolixir_web/prediction_label.ex", "PortfolixirWeb.PredictionLabel.sign_class/1"} =>
      "a fraction as a percent, to decide the sign the house format prints"
  }

  @input %{
    {"lib/portfolixir_web/benchmark_scope.ex",
     "PortfolixirWeb.BenchmarkScope.rate_from_percent/1"} =>
      "the benchmark picker's rate, typed in percent, as the fraction " <>
        "Benchmark.exact_rate/1 takes",
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.parse_percent_fraction/1"} =>
      "a weight the operator typed in percent, parsed to the fraction the plan stores",
    {"lib/portfolixir_web/live/classifications_live.ex",
     "PortfolixirWeb.ClassificationsLive.to_fraction/1"} =>
      "a percent the plan editor's form holds, as the fraction the plan stores " <>
        "and PlanSum.compute/4 reads",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex",
     "PortfolixirWeb.Dashboard.Widgets.Allocation.min_drift_decimal/1"} =>
      "the drift filter chip the operator chose, in percentage points, as the " <>
        "fraction Allocation.drift_at_least?/2 compares",
    {"lib/portfolixir_web/live/transactions/settlement_form.ex",
     "PortfolixirWeb.Transactions.SettlementForm.security_amount/1"} =>
      "the typed quantity × the typed price, sent on save as the booking's " <>
        "security_amount and checked by the ledger's settlement guard; never " <>
        "printed (transaction_settlement_form_test.exs holds what is stored)"
  }

  @sections [
    figure: @figures,
    geometry: @geometry,
    unit: @unit,
    input: @input
  ]

  @registry Map.new(for {kind, rows} <- @sections, {key, row} <- rows, do: {key, {kind, row}})

  # -- the tests ----------------------------------------------------------------

  test "the web layer calculates only in registered functions, and each of them still does" do
    %{calls: calls, refusals: refusals, paths: paths} = scan_web_layer()

    assert refusals == [],
           "Arithmetic the scan cannot attribute (see this test's header for why each " <>
             "is refused):\n" <> Enum.join(refusals, "\n")

    unregistered = offenders(calls, @registry)

    assert unregistered == [],
           "Decimal arithmetic or a float conversion in a function the registry " <>
             "does not name. A page " <>
             "figure belongs to its context; if the function must stay, register it " <>
             "in #{Path.relative_to_cwd(__ENV__.file)} with its kind (and, for a " <>
             "figure, its twin and pin):\n" <> Enum.map_join(unregistered, "\n", &row_name/1)

    gone = stale(calls, @registry)

    assert gone == [],
           "Registered functions that no longer call Decimal arithmetic; remove " <>
             "their rows:\n" <> Enum.map_join(gone, "\n", &row_name/1)

    # The scan sees what it polices: no section repeats another's key, the web
    # layer holds over ninety such functions today, and lib/portfolixir_web.ex,
    # the quotes every LiveView and controller takes in, is read with the rest.
    assert map_size(@registry) ==
             Enum.sum(for {_kind, rows} <- @sections, do: map_size(rows)),
           "a function is registered in two sections"

    assert map_size(calls) > 90, "the scan found only #{map_size(calls)} functions"
    assert "lib/portfolixir_web.ex" in paths
  end

  test "every figure names its twin and its pin, and every pin names its row" do
    problems = pin_problems(@registry)

    assert problems == [], "Registry rows that do not hold:\n" <> Enum.join(problems, "\n")
  end

  # The period's result has one owner, `Performance.summarise/2` (#1604). The
  # contribution read is a context and has no row above, so its arithmetic is
  # named here: a position's own contribution, and adding contributions up.
  test "the contribution read takes the period's result from its owner" do
    path = "lib/portfolixir/portfolios/performance/contribution.ex"
    module = "Portfolixir.Portfolios.Performance.Contribution."

    assert scan(path, LibSource.read!(path)) == %{
             calls: %{{path, module <> "row/3"} => 4, {path, module <> "sum/1"} => 1},
             refusals: []
           }
  end

  # -- the attack cases ---------------------------------------------------------

  @scratch "lib/portfolixir_web/live/scratch_attack.ex"
  @mod "PortfolixirWeb.ScratchAttack."

  # A scratch module under the web layer, fed to the scanner as source: no
  # file is written into lib/. Each body with the calls that count, by the
  # function that holds them.
  @counted [
    {"a plain call", "def f(a, b), do: Decimal.add(a, b)", %{"f/2" => 1}},
    {"a pipe", "defp f(a, b), do: a |> Decimal.sub(b)", %{"f/2" => 1}},
    {"a capture", "defp f(list), do: Enum.reduce(list, &Decimal.mult/2)", %{"f/1" => 1}},
    {"a nested function, under a guard",
     "def f(a) when is_struct(a), do: Enum.map([a], fn x -> Decimal.div(x, 2) end)",
     %{"f/1" => 1}},
    {"two float conversions", "def f(a, b), do: Decimal.to_float(a) + Decimal.to_float(b)",
     %{"f/2" => 2}},
    {"a conversion back", "def f(x), do: x |> Decimal.from_float()", %{"f/1" => 1}},
    {"a text read as a float, by each way",
     """
     def f(a), do: a |> Decimal.to_string() |> Float.parse() |> elem(0)
     def g(a, b), do: String.to_float(a) / List.to_float(b)
     def h(list), do: Enum.map(list, &:erlang.binary_to_float/1)
     def i(assigns), do: ~H"<b>{Elixir.Float.parse(@a)}</b>"
     """, %{"f/1" => 1, "g/2" => 2, "h/1" => 1, "i/1" => 1}},
    {"a template's two expressions",
     ~S|def f(assigns), do: ~H"<b>{Decimal.add(@a, @b)}</b> <%= Decimal.sub(@a, @b) %>"|,
     %{"f/1" => 2}},
    {"a template's call by the module's atom",
     ~S[def f(assigns), do: ~H|<b>{:"Elixir.Decimal".add(@a, @b)}</b>|], %{"f/1" => 1}},
    {"a nested module, whose function is its own row",
     "def f(a, b), do: Decimal.add(a, b)\n" <>
       "defmodule Totals do\n def f(a, b), do: Decimal.add(a, b)\n end",
     %{"f/2" => 1, "Totals.f/2" => 1}},
    {"a doc, a comment and a string",
     ~S|@doc "Decimal.add(a, b)"| <>
       "\n# Decimal.sub(a, b)\n" <> ~S|def f, do: "Decimal.add(1, 2)"|, %{}},
    {"a text read as a whole number", "def f(a), do: String.to_integer(a)", %{}}
  ]

  test "every form of a Decimal call counts for the function that holds it" do
    misread =
      for {form, body, expected} <- @counted,
          source = "defmodule PortfolixirWeb.ScratchAttack do\n#{body}\nend\n",
          %{calls: calls, refusals: refusals} = scan(@scratch, source),
          {calls, refusals} !=
            {Map.new(expected, fn {fun, count} -> {{@scratch, @mod <> fun}, count} end), []},
          do: "#{form}: #{inspect(calls)} #{inspect(refusals)}"

    assert misread == [], Enum.join(misread, "\n")

    heex = "lib/portfolixir_web/live/scratch_attack.html.heex"
    assert scan_template(heex, "{Decimal.mult(@a, @b)}").calls == %{{heex, "(template)"} => 1}
  end

  test "a function without a row is refused, and so is a row without its function" do
    [plain, piped] = for fun <- ["plain/2", "piped/2"], do: {@scratch, @mod <> fun}
    calls = %{plain => 1, piped => 1}

    assert offenders(calls, @registry) == [piped, plain]
    assert offenders(calls, Map.put(@registry, plain, {:unit, "a reason"})) == [piped]

    assert stale(calls, %{plain => {:unit, "a reason"}, {@scratch, "f/1"} => {:unit, "a reason"}}) ==
             [{@scratch, "f/1"}]
  end

  test "an alias, an import, an apply or a dynamic call is refused" do
    for {body, reason} <- [
          {"alias Decimal, as: D\n  def f(a, b), do: D.add(a, b)", "alias Decimal, as:"},
          {"require Decimal, as: D\n  def f(a, b), do: D.add(a, b)", "require Decimal, as:"},
          {"import Decimal\n  def f(a, b), do: add(a, b)", "import Decimal"},
          {"import Decimal, only: [add: 2]\n  def f(a, b), do: add(a, b)", "import Decimal"},
          {"defdelegate f(a, b), to: Decimal, as: :add", "defdelegate"},
          {"alias Float, as: F\n  def f(a), do: F.parse(a)", "alias Float, as:"},
          {"import String, only: [to_float: 1]\n  def f(a), do: to_float(a)", "import String"},
          {"def f(a), do: apply(:erlang, :binary_to_float, [a])", "apply"},
          {"def f(a, b), do: apply(Decimal, :add, [a, b])", "apply"},
          {"def f(a, b), do: Kernel.apply(Decimal, :sub, [a, b])", "apply"},
          {"def f(a, b), do: Elixir.Kernel.apply(Decimal, :sub, [a, b])", "apply"},
          {"def f(a, b), do: Decimal |> apply(:mult, [a, b])", "apply"},
          {"def f(a, b) do\n    m = Decimal\n    apply(m, :add, [a, b])\n  end", "apply"},
          {"def f(a, b), do: :erlang.apply(String.to_existing_atom(\"Elixir.Decimal\"), " <>
             ":add, [a, b])", "apply"},
          {"def f(mod, a, b), do: mod.div(a, b)", "not a module name"},
          {"@d Decimal\n  def f(a, b), do: @d.add(a, b)", "not a module name"},
          {"defp money, do: Decimal\n  def f(a, b), do: money().add(a, b)", "not a module name"},
          {"def f(a, b), do: then(Decimal, & &1.add(a, b))", "not a module name"},
          {"def f(mod, list), do: Enum.reduce(list, &mod.add/2)", "not a module name"},
          {"for {name, op} <- [f: :add] do\n    def unquote(name)(a, b), " <>
             "do: Decimal.unquote(op)(a, b)\n  end", "a computed name"},
          {"def f(assigns), do: ~H\"<b>{apply(Decimal, :add, [@a, @b])}</b>\"", "apply"},
          {"def f(assigns), do: ~H\"<b><%= @d.add(@a, @b) %></b>\"", "not a module name"}
        ] do
      source = "defmodule PortfolixirWeb.ScratchAttack do\n  #{body}\nend\n"
      %{refusals: refusals} = scan(@scratch, source)

      assert length(refusals) == 1, "not refused once: #{body}: #{inspect(refusals)}"
      [refusal] = refusals
      assert refusal =~ reason and refusal =~ @scratch, "#{body}: #{refusal}"
    end

    # A `.heex` file's expressions are read the same way.
    heex = "lib/portfolixir_web/live/scratch_attack.html.heex"
    assert [refusal] = scan_template(heex, "<b>{apply(Decimal, :add, [@a, @b])}</b>").refusals
    assert refusal =~ "apply" and refusal =~ heex

    # A plain alias renames nothing, a template without arithmetic is
    # markup, a field named like an operation is a field, an apply on a
    # module named in the source is a call the scan can follow, and a brace
    # in a script is JavaScript, which HEEx does not read.
    source = """
    defmodule PortfolixirWeb.ScratchAttack do
      alias Decimal
      def f(assigns), do: ~H"<b :if={@row.add}>{@a}</b> <%= if @a do %>x<% end %>"
      def g(row), do: {row.sub, Date.add(row.date, 1), apply(__MODULE__, :f, [row])}
      def h(row), do: apply(Enum, :count, [row])
      defmacro __using__(which), do: apply(__MODULE__, which, [])
      def s(assigns), do: ~H|<script>if (a) { el.classList.add("x"); }</script>|
    end
    """

    assert %{calls: calls, refusals: []} = scan(@scratch, source)
    assert calls == %{}
  end

  test "a row whose pin file is missing, or no longer names it, is refused" do
    key = {@scratch, "plain/2"}
    this_file = Path.relative_to_cwd(__ENV__.file)

    missing = %{key => {:figure, twin: "an API field", pin: {"test/no_such_pin_test.exs", "x"}}}
    assert [problem] = pin_problems(missing)
    assert problem =~ "test/no_such_pin_test.exs"

    unnamed = %{
      key =>
        {:figure, twin: "an API field", pin: {this_file, "a string " <> "this file never holds"}}
    }

    assert [_problem] = pin_problems(unnamed)

    named = %{key => {:figure, twin: "an API field", pin: {this_file, "plain/2"}}}
    assert pin_problems(named) == []

    # A figure with neither a pin nor a reason, and a kind without its
    # reason, are refused too.
    assert [_problem] = pin_problems(%{key => {:figure, twin: "an API field"}})

    # No row waits for its pin: the awaiting form P1 allowed until P3 is
    # refused like any pin that names no file.
    assert [_problem] =
             pin_problems(%{key => {:figure, twin: "an API field", pin: {:awaiting, "later"}}})

    assert [_problem] = pin_problems(%{key => {:geometry, ""}})
  end

  # -- the scan -----------------------------------------------------------------

  defp scan_web_layer do
    ex = ["lib/portfolixir_web.ex" | Path.wildcard("lib/portfolixir_web/**/*.ex")]
    templates = Path.wildcard("lib/portfolixir_web/**/*.{heex,leex,eex}")

    scans =
      for(path <- ex, do: scan(path, LibSource.read!(path))) ++
        for path <- templates, do: scan_template(path, File.read!(path))

    %{
      calls: scans |> Enum.map(& &1.calls) |> Enum.reduce(%{}, &Map.merge/2),
      refusals: Enum.flat_map(scans, & &1.refusals),
      paths: ex ++ templates
    }
  end

  # %{calls: %{{path, "Module.name/arity"} => count}, refusals: [String.t()]}
  defp scan(path, source) do
    source
    |> LibSource.parse!()
    |> unpipe()
    |> walk(%{path: path, module: nil, fun: "(module body)"}, {[], []})
    |> result()
  end

  # A `.heex` file: it has no module and no function, so what it holds
  # counts against {file, "(template)"}.
  defp scan_template(path, text) do
    text
    |> walk_template(%{path: path, module: nil, fun: "(template)"}, {[], []})
    |> result()
  end

  defp result({calls, refusals}),
    do: %{calls: Enum.frequencies(calls), refusals: Enum.reverse(refusals)}

  defp key(%{path: path, module: nil, fun: fun}), do: {path, fun}
  defp key(%{path: path, module: module, fun: fun}), do: {path, "#{module}.#{fun}"}

  defp count(ctx, {calls, refusals}), do: {[key(ctx) | calls], refusals}

  defp refuse(ctx, node, why, {calls, refusals}) do
    {path, fun} = key(ctx)
    {calls, ["#{path} #{fun}: #{Macro.to_string(node)}: #{why}" | refusals]}
  end

  # `a |> f(b)` becomes `f(a, b)`, so `Decimal |> apply(...)` reads as the
  # apply it is; and a text read as a float becomes the conversion it is.
  defp unpipe(ast) do
    Macro.prewalk(ast, fn
      {:|>, _meta, [lhs, {call, meta, args}]} when is_list(args) ->
        {call, meta, [lhs | args]}

      {:., meta, [module, name]} = node ->
        if {named(module), name} in @text_to_float,
          do: {:., meta, [{:__aliases__, meta, [:Decimal]}, :to_float]},
          else: node

      node ->
        node
    end)
  end

  defp walk({kind, _meta, [head | body]}, ctx, acc) when kind in @defs,
    do: walk(body, %{ctx | fun: function_name(head)}, acc)

  defp walk({:defmodule, _meta, [name, body]}, ctx, acc),
    do: walk(body, %{ctx | module: module_name(ctx.module, name), fun: "(module body)"}, acc)

  defp walk({directive, _, [target, opts]} = node, ctx, acc)
       when directive in [:alias, :require] and is_list(opts) do
    if counted?(target) and Keyword.has_key?(opts, :as),
      do: refuse(ctx, node, "#{directive} #{Macro.to_string(target)}, as: hides it", acc),
      else: acc
  end

  defp walk({:import, _, [target | _]} = node, ctx, acc) do
    if counted?(target),
      do: refuse(ctx, node, "import #{Macro.to_string(target)} hides it", acc),
      else: walk(target, ctx, acc)
  end

  defp walk({:defdelegate, _, [_head, opts]} = node, ctx, acc) when is_list(opts) do
    target = Keyword.get(opts, :to)

    if counted?(target) or not module_name?(target),
      do: refuse(ctx, node, "defdelegate to a counted (or to no named) module hides it", acc),
      else: acc
  end

  defp walk({sigil, _, [{:<<>>, _, parts}, _modifiers]}, ctx, acc)
       when sigil in @template_sigils do
    Enum.reduce(parts, acc, fn
      part, acc when is_binary(part) -> walk_template(part, ctx, acc)
      other, acc -> walk(other, ctx, acc)
    end)
  end

  # `&mod.add/2`: a capture holds the call with no arguments.
  defp walk({:&, _, [{:/, _, [{{:., _, [receiver, op]}, _, []}, _arity]}]} = node, ctx, acc)
       when op in @ops do
    acc = remote_call(receiver(receiver), :named, :captured, node, ctx, acc)
    walk(receiver, ctx, acc)
  end

  # `Decimal.unquote(op)(a, b)` parses as a call of `Decimal.unquote/1`
  # whose result is called: the name is computed either way.
  defp walk({{:., _, [receiver, op]}, _, args} = node, ctx, acc)
       when is_list(args) and (op in @ops or op == :unquote or not is_atom(op)) do
    name = if op == :unquote or not is_atom(op), do: :computed, else: :named
    called = if args == [], do: :field, else: :called
    acc = remote_call(receiver(receiver), name, called, node, ctx, acc)
    walk(args, ctx, walk(receiver, ctx, acc))
  end

  defp walk({call, _, [module, _fun, _args] = args} = node, ctx, acc) do
    if apply?(call) and (counted?(module) or receiver(module) != :module) do
      refuse(ctx, node, "apply hides the call", acc)
    else
      walk(args, ctx, walk(call, ctx, acc))
    end
  end

  defp walk({left, _, right}, ctx, acc), do: walk(right, ctx, walk(left, ctx, acc))

  defp walk({left, right}, ctx, acc), do: walk(right, ctx, walk(left, ctx, acc))

  defp walk(list, ctx, acc) when is_list(list), do: Enum.reduce(list, acc, &walk(&1, ctx, &2))

  defp walk(_leaf, _ctx, acc), do: acc

  # A field access (`row.sub`) has no arguments and calls nothing.
  defp remote_call(:module, _name, _called, _node, _ctx, acc), do: acc

  defp remote_call(_decimal_or_computed, :computed, _called, node, ctx, acc),
    do: refuse(ctx, node, "a computed name of the function called", acc)

  defp remote_call(:decimal, :named, _called, _node, ctx, acc), do: count(ctx, acc)
  defp remote_call(:computed, :named, :field, _node, _ctx, acc), do: acc

  defp remote_call(:computed, :named, _called, node, ctx, acc),
    do: refuse(ctx, node, "a receiver that is not a module name", acc)

  # A template: each `{…}` and `<%= … %>` expression is parsed and walked
  # like the code around it; what does not parse (an EEx comment, a block's
  # `<% end %>`, a brace in a script) is matched by @template_call and every
  # match counts.
  defp walk_template(text, ctx, acc) do
    {expressions, rest} = template_parts(text, [], [])
    acc = Enum.reduce(expressions, acc, &walk(unpipe(&1), ctx, &2))
    Enum.reduce(Regex.scan(@template_call, rest), acc, fn _match, acc -> count(ctx, acc) end)
  end

  # HEEx reads no `{…}` inside `<script>` and `<style>`: there a brace is
  # text and only `<% … %>` is an expression.
  defp template_parts(text, expressions, rest, raw \\ nil)

  defp template_parts(text, expressions, rest, raw) do
    case :binary.match(text, ["{", "<%", "<script", "<style", "</script", "</style"]) do
      :nomatch ->
        {Enum.reverse(expressions), IO.iodata_to_binary(Enum.reverse([text | rest]))}

      {at, length} ->
        <<before::binary-size(at), tail::binary>> = text
        template_part(tail, length, expressions, [before | rest], raw)
    end
  end

  defp template_part("<%" <> tail, _length, expressions, rest, raw) do
    case :binary.split(tail, "%>") do
      [inner, after_tag] ->
        case eex_expression(inner) do
          {:ok, ast} -> template_parts(after_tag, [ast | expressions], rest, raw)
          :error -> template_parts(after_tag, expressions, [inner | rest], raw)
        end

      [_unclosed] ->
        template_parts("", expressions, [tail | rest], raw)
    end
  end

  defp template_part("{" <> tail, _length, expressions, rest, nil) do
    with {:ok, length} <- closing_brace(tail, 0, 0, false),
         <<code::binary-size(length), "}", after_brace::binary>> = tail,
         {:ok, ast} <- parse(code) do
      template_parts(after_brace, [ast | expressions], rest, nil)
    else
      _no_expression -> template_parts(tail, expressions, ["{" | rest], nil)
    end
  end

  defp template_part(tail, length, expressions, rest, raw) do
    <<tag::binary-size(length), after_tag::binary>> = tail

    raw =
      case tag do
        "<" <> name when name in ["script", "style"] -> raw || name
        "</" <> name when name == raw -> nil
        _brace_or_other_close -> raw
      end

    template_parts(after_tag, expressions, [tag | rest], raw)
  end

  # An EEx comment stays text for @template_call; a block opener
  # (`<%= for x <- xs do %>`) parses once its `end` is supplied.
  defp eex_expression(inner) do
    code = String.trim(inner)

    if String.starts_with?(code, ["#", "!--"]) do
      :error
    else
      code = String.trim_leading(code, "=")

      with :error <- parse(code), do: parse(code <> "\nend")
    end
  end

  defp parse(code) do
    case Code.string_to_quoted(code, emit_warnings: false) do
      {:ok, ast} -> {:ok, ast}
      {:error, _reason} -> :error
    end
  end

  # The offset of the `}` that closes an expression: braces nest, a brace
  # in a double-quoted string does not count, and a brace never closed
  # within 5,000 bytes is markup.
  defp closing_brace(_text, at, _depth, _string?) when at > 5_000, do: :error
  defp closing_brace(<<>>, _at, _depth, _string?), do: :error

  defp closing_brace(<<"\\", _c, rest::binary>>, at, depth, true),
    do: closing_brace(rest, at + 2, depth, true)

  defp closing_brace(<<"\"", rest::binary>>, at, depth, string?),
    do: closing_brace(rest, at + 1, depth, not string?)

  defp closing_brace(<<_c, rest::binary>>, at, depth, true),
    do: closing_brace(rest, at + 1, depth, true)

  defp closing_brace(<<"}", _rest::binary>>, at, 0, false), do: {:ok, at}

  defp closing_brace(<<"}", rest::binary>>, at, depth, false),
    do: closing_brace(rest, at + 1, depth - 1, false)

  defp closing_brace(<<"{", rest::binary>>, at, depth, false),
    do: closing_brace(rest, at + 1, depth + 1, false)

  defp closing_brace(<<_c, rest::binary>>, at, depth, false),
    do: closing_brace(rest, at + 1, depth, false)

  defp function_name({:when, _, [head | _guards]}), do: function_name(head)

  defp function_name({name, _, args}) when is_atom(name),
    do: "#{name}/#{length(List.wrap(args))}"

  defp function_name(head), do: Macro.to_string(head)

  # A nested `defmodule Inner` inside `Outer` defines `Outer.Inner`;
  # `__MODULE__.Inner` and `Elixir.Inner` name the module outright.
  defp module_name(outer, {:__aliases__, _, [{:__MODULE__, _, _} | parts]}),
    do: Enum.join([outer | parts], ".")

  defp module_name(_outer, {:__aliases__, _, [:"Elixir" | parts]}), do: Enum.join(parts, ".")

  defp module_name(outer, {:__aliases__, _, parts}),
    do: [outer | parts] |> Enum.reject(&is_nil/1) |> Enum.join(".")

  defp module_name(_outer, name), do: Macro.to_string(name)

  defp decimal?(module), do: named(module) == [:Decimal]
  defp counted?(module), do: named(module) in @counted_modules

  # A module's name without its `Elixir.` prefix, however it is written.
  defp named({:__aliases__, _, [:"Elixir" | parts]}), do: parts
  defp named({:__aliases__, _, parts}), do: parts
  defp named(Decimal), do: [:Decimal]
  defp named(other), do: other

  defp receiver(ast) do
    cond do
      decimal?(ast) -> :decimal
      module_name?(ast) -> :module
      true -> :computed
    end
  end

  # A module the source names outright: an alias (`Date`, `__MODULE__.X`),
  # `__MODULE__` or an atom. Anything else (a variable, an attribute, a
  # call, `&1`, an `unquote`) is computed, and the scan cannot know it.
  defp module_name?({:__aliases__, _, [{:__MODULE__, _, context} | parts]}) when is_atom(context),
    do: Enum.all?(parts, &is_atom/1)

  defp module_name?({:__aliases__, _, parts}), do: Enum.all?(parts, &is_atom/1)
  defp module_name?({:__MODULE__, _, context}), do: is_atom(context)
  defp module_name?(atom), do: is_atom(atom)

  defp apply?(:apply), do: true
  defp apply?({:., _, [{:__aliases__, _, [:Kernel]}, :apply]}), do: true
  defp apply?({:., _, [{:__aliases__, _, [:"Elixir", :Kernel]}, :apply]}), do: true
  defp apply?({:., _, [:erlang, :apply]}), do: true
  defp apply?({:., _, [{:__aliases__, _, [:Function]}, :capture]}), do: true
  defp apply?(_call), do: false

  # -- the checks ---------------------------------------------------------------

  defp offenders(calls, registry),
    do: calls |> Map.keys() |> Enum.reject(&Map.has_key?(registry, &1)) |> Enum.sort()

  defp stale(calls, registry),
    do: registry |> Map.keys() |> Enum.reject(&Map.has_key?(calls, &1)) |> Enum.sort()

  defp pin_problems(registry) do
    registry
    |> Enum.sort()
    |> Enum.flat_map(fn {key, {kind, row}} -> row_problems(row_name(key), kind, row) end)
  end

  defp row_problems(name, :figure, row) do
    case {row[:twin], row[:pin], row[:no_twin]} do
      {twin, {file, string}, nil}
      when is_binary(twin) and twin != "" and is_binary(file) and is_binary(string) ->
        cond do
          not File.exists?(file) ->
            ["#{name}: its pin #{file} does not exist"]

          not String.contains?(File.read!(file), string) ->
            ["#{name}: #{file} lacks #{inspect(string)}"]

          true ->
            []
        end

      {nil, nil, why} when is_binary(why) and why != "" ->
        []

      _other ->
        ["#{name}: a figure names its twin and its pin, or why it has no twin"]
    end
  end

  defp row_problems(name, kind, why) do
    if is_binary(why) and String.trim(why) != "",
      do: [],
      else: ["#{name}: a #{inspect(kind)} row says why in one line"]
  end

  defp row_name({path, fun}), do: "#{path} #{fun}"
end
