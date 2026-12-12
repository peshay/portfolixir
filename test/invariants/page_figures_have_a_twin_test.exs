defmodule Portfolixir.Invariants.PageFiguresHaveATwinTest do
  use ExUnit.Case, async: true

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
  # - Every call of `Decimal.add`, `Decimal.sub`, `Decimal.mult` and
  #   `Decimal.div` in a file under lib/portfolixir_web/ sits in a function
  #   registered below with its kind: `:figure` (a figure a reader could
  #   check), `:geometry` (chart coordinates, scales, pixel layout), `:unit`
  #   (the same figure in another unit, or rounded for display) or `:input`
  #   (what the operator typed, parsed). A function the registry does not
  #   name fails the test.
  # - A `:figure` row names its twin and its pin (a test file, and a string
  #   that file holds naming the row), or says why no twin exists. A row
  #   still waiting for its pin sits in `@awaiting_pin`, which P3 empties.
  # - A row whose function no longer calls Decimal arithmetic fails, and so
  #   does a pin whose file is gone or no longer names its row.
  # - The scan is AST-based: a call in a comment, a doc or a string never
  #   counts. The attack cases at the end stay in the test.
  #
  # How the scan treats the ways around it:
  # - The pipe (`x |> Decimal.add(y)`) and the capture (`&Decimal.add/2`)
  #   hold the same remote-call node as the plain call, so they are found
  #   and counted against their enclosing function.
  # - `alias Decimal, as: D` and `import Decimal` are refused outright under
  #   the web layer, whatever the module then calls: with them `D.add/2` or
  #   a bare `add/2` would be invisible to the scan. A plain `alias Decimal`
  #   renames nothing and is allowed.
  # - `apply(Decimal, :add, args)` (also `Kernel.apply`, `:erlang.apply`,
  #   `Function.capture`, piped or not) and a call of add/sub/mult/div on a
  #   variable (`mod.add(a, b)`) are refused outright: the scan cannot know
  #   which module or function they reach.
  # - A template holds Elixir the AST keeps as a string: inside a `~H`
  #   sigil (or `~L`, `~E`) each `Decimal.add(`, `.sub(`, `.mult(` or
  #   `.div(` is found by a text match and counted against the function
  #   that holds the sigil (three functions do so today: both merge
  #   previews' differences and the risk lens's rate). A match in a template
  #   comment counts too: stricter, never looser. A `.heex` file has no
  #   enclosing function; its matches count against `{file, "(template)"}`.
  #   lib/portfolixir_web/ holds no `.heex` file today; the glob reads any
  #   that lands. Since `alias Decimal, as:` and `import Decimal` are
  #   refused module-wide, a template can reach the arithmetic only by name.
  # - Not covered: a helper outside lib/portfolixir_web/ that a page calls
  #   to do the arithmetic for it. Such a helper is a context function, so
  #   the figure it answers has an owner the API can serve.
  #
  # Source: the plan's Lane P (sprint-plan-2026-12-12-sprint40.md, P1 and
  # D-1 item 7); the shape of context_web_boundary_test.exs.

  @ops [:add, :sub, :mult, :div]
  @defs [:def, :defp, :defmacro, :defmacrop]
  @template_sigils [:sigil_H, :sigil_L, :sigil_E]
  @template_call ~r/\bDecimal\s*\.\s*(add|sub|mult|div)\b/

  # -- the registry -------------------------------------------------------------
  #
  # Every key is {file, "name/arity"}: the function that holds the calls,
  # all its clauses together.

  # A figure a reader could check, with its twin and its pin, or the reason
  # it has none.
  @figures %{
    {"lib/portfolixir_web/live/transactions/settlement_form.ex", "prefill/3"} => [
      twin:
        "the settlement form's prefilled rate and amount: 1 / the stored rate on or " <>
          "before the booking day (GET /api/v1/exchange_rates) at six places, × the " <>
          "security amount at the cent. Findings (P3): S2, the amount multiplies the " <>
          "rate already rounded, so 100,000 USD prefills 90,909.10 EUR where the stored " <>
          "rate converts to 90,909.09; S3, saved as prefilled the booking keeps the rate " <>
          "its amounts imply (0.909090, the field showed 0.909091). The pin states both",
      pin:
        {"test/portfolixir_web/live/transaction_settlement_form_test.exs",
         "the prefilled rate and amount are the stored exchange rate's"}
    ],
    {"lib/portfolixir_web/live/transactions/settlement_form.ex", "product/2"} => [
      twin:
        "the settlement form's amount from a typed rate: the saved booking's " <>
          "settlement_amount (GET /api/v1/transactions/:id); the booking as saved",
      pin:
        {"test/portfolixir_web/live/transaction_settlement_form_test.exs",
         "the typed amount's rate and the typed rate's amount are the saved booking's"}
    ],
    {"lib/portfolixir_web/live/transactions/settlement_form.ex", "ratio/2"} => [
      twin:
        "the settlement form's rate from a typed amount: the saved booking's " <>
          "settlement_fx_rate (GET /api/v1/transactions/:id), which the ledger derives " <>
          "from the two amounts at the same six places; the booking as saved",
      pin:
        {"test/portfolixir_web/live/transaction_settlement_form_test.exs",
         "the typed amount's rate and the typed rate's amount are the saved booking's"}
    ],
    {"lib/portfolixir_web/live/imports_live.ex", "correction_totals/1"} => [
      twin:
        "the import correction's total per cash account: what the confirm does to " <>
          "each account, GET /api/v1/cash_accounts balance after − before (no read " <>
          "answers a correction before it is confirmed); balances as of today",
      pin:
        {"test/portfolixir_web/live/imports_correction_live_test.exs",
         "the total per account is each account's balance change across the confirm"}
    ],
    {"lib/portfolixir_web/live/classifications_live.ex", "position_sum/2"} => [
      twin:
        "the plan editor's category sum (ADR-0030 §2): GET " <>
          "/api/v1/portfolios/:portfolio_id/position_targets, the category's " <>
          "target_weight rows summed and its effective_targets[] position_sum, in " <>
          "percent, the plan as saved",
      pin:
        {"test/portfolixir_web/live/classifications_position_targets_test.exs",
         "the category's position sum is the position targets read, summed"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex", "pair_amount/2"} => [
      twin:
        "a booking's stored amount: GET /api/v1/transactions/:id gross_amount, else " <>
          "quantity × price (an equal booking pair of the security merge preview); one " <>
          "booking's own fields, no period. Finding (S2, P3): the column is the cash " <>
          "moved for an imported buy and quantity × price for an API buy, so it " <>
          "contradicts the Transaktionen tab's Brutto for the one and the history's " <>
          "Betrag for the other; the pin states the difference as it stands",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "an equal booking's amount is the stored booking's"}
    ],
    {"lib/portfolixir_web/live/transaction_management_live.ex", "stored_value/1"} => [
      twin:
        "a booking's gross where it moves no cash: GET /api/v1/transactions/:id " <>
          "gross_amount, else quantity × price; one booking's own fields, no period",
      pin:
        {"test/portfolixir_web/live/transaction_history_cash_moved_test.exs",
         "a booking that moves no cash reads the booking's quantity × price"}
    ],
    {"lib/portfolixir_web/live/securities_live.ex", "tx_gross/1"} => [
      twin:
        "a booking's gross: GET /api/v1/transactions/:id quantity × price, or its " <>
          "gross_amount where no price is stored; one booking's own fields, no period",
      pin:
        {"test/portfolixir_web/live/securities_transactions_gross_test.exs",
         "a trade's Brutto is the booking's quantity × price"}
    ],
    {"lib/portfolixir_web/live/portfolio_accounts/merge_preview.ex", "cash_preview/1"} => [
      twin:
        "the cash account merge preview's difference between keeping and removing " <>
          "the equal bookings (in its template): GET " <>
          "/api/v1/cash_accounts/:id/merge_preview, the two outcomes' balance apart; " <>
          "balances as of today",
      pin:
        {"test/portfolixir_web/live/accounts_merge_live_test.exs",
         "the balances and their difference are the merge preview's outcomes"}
    ],
    {"lib/portfolixir_web/live/portfolio_accounts/merge_preview.ex", "depot_collapse_effects/1"} =>
      [
        twin:
          "GET /api/v1/securities_accounts/:id/merge_preview other_depots[] " <>
            "quantity_after − quantity_before of the \"true\" outcome; holdings as of today",
        pin:
          {"test/portfolixir_web/live/accounts_merge_live_test.exs",
           "a collapse's change in a third depot is the merge preview's other_depots"}
      ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex", "body/1"} => [
      twin:
        "the security merge preview's difference between keeping and removing the " <>
          "equal bookings, in shares (in its template): GET " <>
          "/api/v1/securities/:id/merge_preview, the two outcomes' after quantities " <>
          "summed and taken apart; holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the holdings sum and its difference are the merge preview's outcomes"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex", "sum/2"} => [
      twin:
        "GET /api/v1/securities/:id/merge_preview positions[] quantities, summed per " <>
          "side; holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the holdings sum and its difference are the merge preview's outcomes"}
    ],
    {"lib/portfolixir_web/live/securities/merge_preview.ex", "holdings/2"} => [
      twin:
        "GET /api/v1/holdings/by_security quantity for each side (Source, Target); " <>
          "the target's holdings outside the source's depots plus GET " <>
          "/api/v1/securities/:id/merge_preview outcomes' positions[] after quantities, " <>
          "summed (Holdings afterwards, either answer); holdings as of today",
      pin:
        {"test/portfolixir_web/live/securities_merge_live_test.exs",
         "the holdings sum and its difference are the merge preview's outcomes"}
    ],
    {"lib/portfolixir_web/live/portfolio/contribution_table.ex", "sum/1"} => [
      twin:
        "GET /api/v1/performance/contribution positions[] start_value, net_flows, " <>
          "income, costs and end_value, summed per column (totals answers result only); " <>
          "period 1Y, view Everything",
      pin:
        {"test/portfolixir_web/live/performance_contribution_live_test.exs",
         "the sum row's columns are the contribution read's positions, summed per column"}
    ],
    {"lib/portfolixir_web/live/income_live.ex", "month_bars/2"} => [
      twin:
        "GET /api/v1/portfolios/:portfolio_id/income annual[].months[m] dividends + " <>
          "interest; period the calendar months of the drilled year",
      pin:
        {"test/portfolixir_web/live/income_live_test.exs",
         "a drilled month's bar total is the income read's dividends plus interest"}
    ],
    {"lib/portfolixir_web/live/classifications_live.ex", "visible_value/1"} => [
      twin: "GET /api/v1/category-results categories[].current_value (ADR-0041 §4)",
      pin:
        {"test/portfolixir_web/live/classifications_partial_value_test.exs",
         "a category shows its priced members' sum and names what it leaves out"}
    ],
    {"lib/portfolixir_web/live/classifications_live.ex", "unsorted_total/1"} => [
      no_twin:
        "the Unsorted row's value is a sum over the securities the row lists " <>
          "beneath it, each printed with its own market value; the category-result " <>
          "read reports categories, not the rest a tree files nowhere"
    ],
    {"lib/portfolixir_web/components/security_chart.ex", "point_display/3"} => [
      no_twin:
        "the percent mode's tooltip is the change from the drawn range's first " <>
          "close to the hovered close, both closes on the chart and in the quotes " <>
          "read; a change between two points of a range the reader picks is not a " <>
          "read's figure"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "value_label/4"} => [
      no_twin:
        "the privacy mode's tooltip is the hovered value over the chart's first " <>
          "value, both points of the performance read's series[].value; it stands " <>
          "in for the hidden amount and no read answers the ratio"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex", "bridge/1"} => [
      no_twin:
        "the bridge's rounding gap: end − (start + flows + result), each term the " <>
          "performance read's figure rounded to the cent; it says how far the " <>
          "rounding moved the printed terms, and no read answers a display residue"
    ],
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex", "apart/3"} => [
      no_twin:
        "the difference between two reads the warning prints side by side, the " <>
          "performance read's end_value and the valuation's total_with_cash; it is " <>
          "a consistency alarm across two twins, not a figure of its own"
    ],
    {"lib/portfolixir_web/live/imports_live.ex", "correction_total/1"} => [
      no_twin:
        "a sum over the per-account totals the same sentence names " <>
          "(correction_totals/1, its own row), formed only when all share one currency"
    ],
    {"lib/portfolixir_web/live/income_live.ex", "top_contributors/1"} => [
      no_twin:
        "a per-security sum over the rows of the positions table on the same page, " <>
          "each row the income read's positions[] (one per security and payment currency)"
    ],
    {"lib/portfolixir_web/live/income_live.ex", "accumulated_months/2"} => [
      no_twin:
        "a running sum over the month totals the bar chart above it prints " <>
          "(month_bars/2, its own row); the last point is the year's total"
    ],
    {"lib/portfolixir_web/live/sale_hindsight_section.ex", "invested/1"} => [
      no_twin:
        "a sum over the buys the sale's row lists beneath it, each with the " <>
          "hindsight read's reinvestment.buys[].amount_taken"
    ],
    {"lib/portfolixir_web/live/transaction_management_live.ex", "sum_amount/1"} => [
      no_twin:
        "the summary's per-kind, per-currency sum over the bookings the list shows, " <>
          "each the row's Betrag cell (the same tx_money/1)"
    ],
    {"lib/portfolixir_web/live/transactions/booking_delete_dialog.ex", "quantity_clauses/3"} => [
      no_twin:
        "a what-if before a delete: the holdings' own fold (Positions.calculate/1) " <>
          "over the security's bookings with the row and without it; no read answers " <>
          "a deletion before it happens, and after it the holdings read does"
    ]
  }

  # A figure whose pin P3 writes this sprint (plan, Lane P). P3's last
  # commit empties this section: each row moves up to `@figures` with its
  # pin's file and the string that names it.
  @awaiting_pin %{}

  @geometry %{
    {"lib/portfolixir_web/components/cycle_chart.ex", "aligned_band/3"} =>
      "the analog band's price ends over the window's base close, the y of the " <>
        "band on the aligned chart; the band's prices are printed from the read",
    {"lib/portfolixir_web/components/cycle_chart.ex", "aligned_marks/2"} =>
      "a top's or a low's close over the window's base close, the y of its mark " <>
        "on the aligned chart; the mark's text names its day",
    {"lib/portfolixir_web/live/dashboard/widget.ex", "bar_width/3"} =>
      "a bar's length in percent of the widget's track, against the largest bar",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", "bar_width/2"} =>
      "a drift bar's length in percent of its track, against the worst drift",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", "shares/1"} =>
      "the stacked bars' CSS widths, each weight in percent of the larger bar's " <>
        "sum; the weights are printed as the allocation read answers them",
    {"lib/portfolixir_web/live/dashboard/widgets/key_figures.ex", "share/1"} =>
      "the cash quote as the split bar's two CSS widths, clamped to 0–100; the " <>
        "legend prints the quote from the valuation read",
    {"lib/portfolixir_web/live/dashboard/widgets/line.ex", "fraction/3"} =>
      "a value's height between the line's low and high, 0 to 1",
    {"lib/portfolixir_web/live/dashboard/widgets/line.ex", "path/3"} =>
      "the line widget's SVG path: the span between low and high for the y scale",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "anchored_returns/2"} =>
      "a benchmark's drawn level, its growth set on the portfolio's level at the " <>
        "anchor day (ADR-0046's amendment of 2026-12-12, point 1); the tooltip " <>
        "prints the comparison's own cumulative_return (point 2)",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex", "hhi_position/1"} =>
      "the HHI marker's left offset in percent of the scale (0–10,000 to 0–100); " <>
        "the figure is printed as the risk read answers it",
    {"lib/portfolixir_web/live/dashboard_live.ex", "drift_bar_width/2"} =>
      "a drift bar's length against the worst alert's drift",
    {"lib/portfolixir_web/live/income_live.ex", "bar_height/2"} =>
      "a bar's height in percent of the tallest bar",
    {"lib/portfolixir_web/live/portfolio/contribution_table.ex", "bar_width/2"} =>
      "a contribution bar's length against the largest contribution",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex", "index_basis/1"} =>
      "the privacy mode's 100 % of the axis, the bands' total on the first day " <>
        "above zero; the ticks read in percent of it and the amount is never printed",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex", "lines_geometry/2"} =>
      "the TTWROR lines' SVG paths and starts: a return in percent as a float y",
    {"lib/portfolixir_web/live/portfolio/stacked_chart.ex", "runs/1"} =>
      "the TTWROR lines' unbroken runs, each return in percent as a float y",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "bar_style/2"} =>
      "a drawdown bar's CSS left and width on the scale",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "position/2"} =>
      "a value's offset in percent between the scale's ends",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "round_to/3"} =>
      "a scale end rounded out to the tick step",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "scale/1"} =>
      "the bars' scale: low, high and the tick step that fits four ticks",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "ticks/1"} =>
      "the axis ticks from low to high by the step",
    {"lib/portfolixir_web/live/risk/crash_section.ex", "tick_label/1"} =>
      "an axis tick's label in whole percent, a step the scale chose",
    {"lib/portfolixir_web/live/tax_live.ex", "utilisation/1"} =>
      "the allowance meter's fill width in whole percent, clamped to 0–100; the " <>
        "granted and used amounts are printed as the tax read answers them"
  }

  @unit %{
    {"lib/portfolixir_web/format.ex", "percent_as_displayed/1"} =>
      "a fraction as the percent the house format prints, rounded to one place, " <>
        "to decide the sign a reader sees",
    {"lib/portfolixir_web/live/classifications_live.ex", "fraction_to_percent/1"} =>
      "a stored target weight (a fraction) as the percent the plan editor shows",
    {"lib/portfolixir_web/live/classifications_live.ex", "to_percent/1"} =>
      "a fraction PlanSum.compute/4 answers (the plan's sum, a parent's sum, the " <>
        "remainder) as the percent the editor prints",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation_drift.ex", "threshold_pp/0"} =>
      "Allocation.off_target_threshold/0 (a fraction) as the percentage points " <>
        "the screens name",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "active_rate_percent/1"} =>
      "the chosen fixed rate (a fraction) as the percent the picker's field shows",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "benchmark_name/1"} =>
      "a fixed rate (a fraction) as the percent its name prints",
    {"lib/portfolixir_web/live/dashboard/widgets/performance_section.ex", "chart_series/4"} =>
      "the performance read's cumulative TTWROR (a fraction) as the percent the " <>
        "chart draws in TTWROR mode",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex", "metrics/1"} =>
      "the risk read's risk_free_rate (a fraction) as the percent its sub-line " <>
        "prints (in its template)",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex", "negative?/1"} =>
      "a fraction as a percent, to decide the sign the house format prints",
    {"lib/portfolixir_web/live/dashboard/widgets/risk_lens.ex", "signed_percent/1"} =>
      "a fraction of the risk read as the signed percent it prints",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_comparison.ex", "percent_change/1"} =>
      "the snapshot comparison read's index (base 1) as the change in percent, " <>
        "the same figure in another unit: 1.05 draws +5",
    {"lib/portfolixir_web/live/dashboard/widgets/snapshot_comparison.ex", "signed_fraction/1"} =>
      "the snapshot comparison read's index (base 1) as the signed change it " <>
        "prints, the same figure in another unit: 1.05 reads +5.0 %",
    {"lib/portfolixir_web/live/sale_hindsight_section.ex", "rate_text/1"} =>
      "a fixed rate (a fraction) as the percent the sentence prints",
    {"lib/portfolixir_web/live/securities/bond_strip.ex", "percent/1"} =>
      "a bond's stored ratio (coupon, yield) as the percent it prints",
    {"lib/portfolixir_web/live/securities/logo_override_dialog.ex", "file_size/1"} =>
      "a file's size in bytes as megabytes",
    {"lib/portfolixir_web/prediction_label.ex", "points/1"} =>
      "a prediction's fraction as the signed percentage points it prints",
    {"lib/portfolixir_web/prediction_label.ex", "probability/1"} =>
      "a prediction's stored probability (a fraction) as whole percent",
    {"lib/portfolixir_web/prediction_label.ex", "sign_class/1"} =>
      "a fraction as a percent, to decide the sign the house format prints"
  }

  @input %{
    {"lib/portfolixir_web/benchmark_scope.ex", "rate_from_percent/1"} =>
      "the benchmark picker's rate, typed in percent, as the fraction " <>
        "Benchmark.exact_rate/1 takes",
    {"lib/portfolixir_web/live/classifications_live.ex", "parse_percent_fraction/1"} =>
      "a weight the operator typed in percent, parsed to the fraction the plan stores",
    {"lib/portfolixir_web/live/classifications_live.ex", "to_fraction/1"} =>
      "a percent the plan editor's form holds, as the fraction the plan stores " <>
        "and PlanSum.compute/4 reads",
    {"lib/portfolixir_web/live/dashboard/widgets/allocation.ex", "min_drift_decimal/1"} =>
      "the drift filter chip the operator chose, in percentage points, as the " <>
        "fraction Allocation.drift_at_least?/2 compares",
    {"lib/portfolixir_web/live/transactions/settlement_form.ex", "security_amount/1"} =>
      "the typed quantity × the typed price, sent on save as the booking's " <>
        "security_amount and checked by the ledger's settlement guard; never " <>
        "printed (transaction_settlement_form_test.exs holds what is stored)"
  }

  @sections [
    figure: @figures,
    figure: @awaiting_pin,
    geometry: @geometry,
    unit: @unit,
    input: @input
  ]

  @registry Map.new(for {kind, rows} <- @sections, {key, row} <- rows, do: {key, {kind, row}})

  # -- the tests ----------------------------------------------------------------

  test "every Decimal call under lib/portfolixir_web/ sits in a registered function" do
    %{calls: calls, refusals: refusals} = scan_web_layer()

    assert refusals == [],
           "Arithmetic the scan cannot attribute (see this test's header for why each " <>
             "is refused):\n" <> Enum.join(refusals, "\n")

    unregistered = offenders(calls, @registry)

    assert unregistered == [],
           "Decimal arithmetic in a function the registry does not name. A page " <>
             "figure belongs to its context; if the function must stay, register it " <>
             "in #{Path.relative_to_cwd(__ENV__.file)} with its kind (and, for a " <>
             "figure, its twin and pin):\n" <> Enum.map_join(unregistered, "\n", &row_name/1)

    # The scan sees what it polices: no section repeats another's key, and
    # the web layer holds well over fifty such functions today.
    assert map_size(@registry) ==
             Enum.sum(for {_kind, rows} <- @sections, do: map_size(rows)),
           "a function is registered in two sections"

    assert map_size(calls) > 50, "the scan found only #{map_size(calls)} functions"
  end

  test "every registered row still occurs" do
    %{calls: calls} = scan_web_layer()
    gone = stale(calls, @registry)

    assert gone == [],
           "Registered functions that no longer call Decimal arithmetic; remove " <>
             "their rows:\n" <> Enum.map_join(gone, "\n", &row_name/1)
  end

  test "every figure names its twin and its pin, and every pin names its row" do
    problems = pin_problems(@registry)

    assert problems == [], "Registry rows that do not hold:\n" <> Enum.join(problems, "\n")

    for {key, row} <- @figures do
      refute match?({:awaiting, _}, row[:pin]),
             "#{row_name(key)}: an awaiting pin belongs in @awaiting_pin"
    end

    for {key, row} <- @awaiting_pin do
      assert match?({:awaiting, _}, row[:pin]) and is_binary(row[:twin]),
             "#{row_name(key)}: a row in @awaiting_pin names its twin and awaits its pin"
    end

    %{calls: calls, files: files} = scan_web_layer()
    kinds = Enum.frequencies_by(@registry, fn {_key, {kind, _row}} -> kind end)
    pinned = Enum.count(@figures, fn {_key, row} -> Keyword.has_key?(row, :pin) end)

    IO.puts(
      "\npage_figures_have_a_twin: #{files} files read, " <>
        "#{calls |> Map.values() |> Enum.sum()} Decimal calls in #{map_size(calls)} " <>
        "functions: figure #{kinds[:figure]} (pinned #{pinned}, no twin " <>
        "#{map_size(@figures) - pinned}, awaiting a pin #{map_size(@awaiting_pin)}), " <>
        "geometry #{kinds[:geometry]}, unit #{kinds[:unit]}, input #{kinds[:input]}" <>
        Enum.map_join(@awaiting_pin, "", fn {key, row} ->
          "\n  awaiting (#{elem(row[:pin], 1)}): #{row_name(key)}"
        end)
    )
  end

  # -- the attack cases ---------------------------------------------------------

  @scratch "lib/portfolixir_web/live/scratch_attack.ex"

  # A scratch module under the web layer, fed to the scanner as source: no
  # file is written into lib/.
  test "an unregistered Decimal call in a scratch module under the web layer is refused" do
    source = """
    defmodule PortfolixirWeb.ScratchAttack do
      @moduledoc "Decimal.add(a, b) in a doc never counts."

      # Decimal.sub(a, b) in a comment never counts.
      def plain(a, b), do: Decimal.add(a, b)
      defp piped(a, b), do: a |> Decimal.sub(b)
      defp captured(list), do: Enum.reduce(list, &Decimal.mult/2)
      def nested(a) when is_struct(a), do: Enum.map([a], fn x -> Decimal.div(x, 2) end)
      def quoted, do: "Decimal.add(1, 2) in a string never counts"
      def drawn(assigns), do: ~H"<b>{Decimal.add(@a, @b)}</b> <%= Decimal.sub(@a, @b) %>"
    end
    """

    %{calls: calls, refusals: []} = scan(@scratch, source)

    assert calls == %{
             {@scratch, "plain/2"} => 1,
             {@scratch, "piped/2"} => 1,
             {@scratch, "captured/1"} => 1,
             {@scratch, "nested/1"} => 1,
             {@scratch, "drawn/1"} => 2
           }

    heex = "lib/portfolixir_web/live/scratch_attack.html.heex"
    assert scan_template(heex, "{Decimal.mult(@a, @b)}").calls == %{{heex, "(template)"} => 1}

    assert offenders(calls, @registry) == Enum.sort(Map.keys(calls))

    # A registered row lets its function through, and only it.
    registry = Map.put(@registry, {@scratch, "plain/2"}, {:unit, "a reason"})
    refute {@scratch, "plain/2"} in offenders(calls, registry)
    assert {@scratch, "piped/2"} in offenders(calls, registry)
  end

  test "an alias, an import, an apply or a dynamic call is refused" do
    for {body, reason} <- [
          {"alias Decimal, as: D\n  def f(a, b), do: D.add(a, b)", "alias Decimal, as:"},
          {"import Decimal\n  def f(a, b), do: add(a, b)", "import Decimal"},
          {"import Decimal, only: [add: 2]\n  def f(a, b), do: add(a, b)", "import Decimal"},
          {"def f(a, b), do: apply(Decimal, :add, [a, b])", "apply"},
          {"def f(a, b), do: Kernel.apply(Decimal, :sub, [a, b])", "apply"},
          {"def f(a, b), do: Decimal |> apply(:mult, [a, b])", "apply"},
          {"def f(mod, a, b), do: mod.div(a, b)", "a call on a variable"}
        ] do
      source = "defmodule PortfolixirWeb.ScratchAttack do\n  #{body}\nend\n"
      %{refusals: refusals} = scan(@scratch, source)

      assert [refusal] = refusals, "not refused: #{body}"
      assert refusal =~ reason and refusal =~ @scratch, "#{body}: #{refusal}"
    end

    # A plain alias renames nothing, and a template without arithmetic is
    # markup.
    source = """
    defmodule PortfolixirWeb.ScratchAttack do
      alias Decimal
      def f(assigns), do: ~H"<b>{@a}</b>"
    end
    """

    assert %{calls: calls, refusals: []} = scan(@scratch, source)
    assert calls == %{}
  end

  test "a row whose function is gone is refused" do
    %{calls: calls} = scan_web_layer()
    gone = {"lib/portfolixir_web/live/income_live.ex", "vanished_total/1"}
    registry = Map.put(@registry, gone, {:figure, no_twin: "a sum over listed rows"})

    assert stale(calls, registry) == [gone]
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
    assert [_problem] = pin_problems(%{key => {:geometry, ""}})
  end

  # -- the scan -----------------------------------------------------------------

  defp scan_web_layer do
    ex = Path.wildcard("lib/portfolixir_web/**/*.ex")
    templates = Path.wildcard("lib/portfolixir_web/**/*.{heex,leex,eex}")

    scans = for path <- ex, do: scan(path, File.read!(path))
    template_scans = for path <- templates, do: scan_template(path, File.read!(path))

    %{
      calls: (scans ++ template_scans) |> Enum.map(& &1.calls) |> Enum.reduce(%{}, &Map.merge/2),
      refusals: Enum.flat_map(scans, & &1.refusals),
      files: length(ex) + length(templates)
    }
  end

  # %{calls: %{{path, "name/arity"} => count}, refusals: [String.t()]}
  defp scan(path, source) do
    {calls, refusals} =
      source
      |> Code.string_to_quoted!(file: path)
      |> unpipe()
      |> walk(path, "(module body)", {[], []})

    %{calls: Enum.frequencies(calls), refusals: Enum.reverse(refusals)}
  end

  # A `.heex` file: every match counts against the file as a whole.
  defp scan_template(path, text) do
    %{calls: Enum.frequencies(for _match <- template_calls(text), do: {path, "(template)"})}
  end

  defp template_calls(text), do: Regex.scan(@template_call, text)

  # `a |> f(b)` becomes `f(a, b)`, so `Decimal |> apply(...)` reads as the
  # apply it is.
  defp unpipe(ast) do
    Macro.prewalk(ast, fn
      {:|>, _meta, [lhs, {call, meta, args}]} when is_list(args) -> {call, meta, [lhs | args]}
      node -> node
    end)
  end

  defp walk({kind, _meta, [head | body]}, path, _fun, acc) when kind in @defs,
    do: walk(body, path, function_name(head), acc)

  defp walk({{:., _, [receiver, op]}, _, args} = node, path, fun, {calls, refusals})
       when op in @ops and is_list(args) do
    acc =
      cond do
        decimal?(receiver) ->
          {[{path, fun} | calls], refusals}

        variable?(receiver) and args != [] ->
          {calls, ["#{path} #{fun}: #{Macro.to_string(node)}: a call on a variable" | refusals]}

        true ->
          {calls, refusals}
      end

    walk(args, path, fun, walk(receiver, path, fun, acc))
  end

  defp walk({:alias, _, [target, opts]} = node, path, _fun, {calls, refusals})
       when is_list(opts) do
    if decimal?(target) and Keyword.has_key?(opts, :as),
      do: {calls, ["#{path}: #{Macro.to_string(node)}: alias Decimal, as: hides it" | refusals]},
      else: {calls, refusals}
  end

  defp walk({:import, _, [target | _]} = node, path, fun, {calls, refusals}) do
    if decimal?(target),
      do: {calls, ["#{path}: #{Macro.to_string(node)}: import Decimal hides it" | refusals]},
      else: walk(target, path, fun, {calls, refusals})
  end

  defp walk({sigil, _, [{:<<>>, _, parts}, _modifiers]}, path, fun, {calls, refusals})
       when sigil in @template_sigils do
    found = for part <- parts, is_binary(part), _match <- template_calls(part), do: {path, fun}
    {found ++ calls, refusals}
  end

  defp walk({call, _, [module | _] = args} = node, path, fun, {calls, refusals}) do
    if apply?(call) and decimal?(module) do
      {calls, ["#{path} #{fun}: #{Macro.to_string(node)}: apply hides the call" | refusals]}
    else
      walk(args, path, fun, walk(call, path, fun, {calls, refusals}))
    end
  end

  defp walk({left, _, right}, path, fun, acc),
    do: walk(right, path, fun, walk(left, path, fun, acc))

  defp walk({left, right}, path, fun, acc),
    do: walk(right, path, fun, walk(left, path, fun, acc))

  defp walk(list, path, fun, acc) when is_list(list),
    do: Enum.reduce(list, acc, &walk(&1, path, fun, &2))

  defp walk(_leaf, _path, _fun, acc), do: acc

  defp function_name({:when, _, [head | _guards]}), do: function_name(head)

  defp function_name({name, _, args}) when is_atom(name),
    do: "#{name}/#{length(List.wrap(args))}"

  defp function_name(head), do: Macro.to_string(head)

  defp decimal?({:__aliases__, _, [:Decimal]}), do: true
  defp decimal?({:__aliases__, _, [:"Elixir", :Decimal]}), do: true
  defp decimal?(Decimal), do: true
  defp decimal?(_other), do: false

  defp variable?({name, _, context}), do: is_atom(name) and is_atom(context)
  defp variable?(_other), do: false

  defp apply?(:apply), do: true
  defp apply?({:., _, [{:__aliases__, _, [:Kernel]}, :apply]}), do: true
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
      {twin, {:awaiting, by}, nil} when is_binary(twin) and twin != "" and is_binary(by) ->
        []

      {twin, {file, string}, nil} when is_binary(twin) and twin != "" ->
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
