defmodule Portfolixir.Portfolios.Allocation do
  @moduledoc """
  Read-time SOLL/IST allocation breakdown for one portfolio and classification.

  Groups the live valuation's valued positions into the chosen classification's
  categories (the IST side), joins each category's stored target weight (the SOLL
  side, see `Portfolixir.Portfolios.Targets`), and reports the drift between
  them — all in one call, so the weekly check does not need to join holdings,
  classifications, and targets by hand.

  Categories form a **tree** (`parent_id`). A position assigned to a child
  counts toward that child **and every ancestor**: a parent's IST is the
  rolled-up value of its whole subtree, so a strategy node like *Growth* with a
  50% target is compared against the sum of its sub-categories rather than
  showing 0%. Each row therefore carries both `own_market_value` (positions
  assigned directly to it) and `market_value` (the rolled-up subtree total);
  `actual_weight` uses the rolled-up value. Rows come back in tree order
  (parent before its children) with a `depth`, so the table can indent. A
  category is a row while it shows a position, holds value or has a target, or
  a category under it does; its value may then be zero or negative (an oversold
  holding), and only a category with none of the three is left out.

  Weights are shares of the **steering basis**: the (possibly view-scoped) valued
  positions' total market value *plus* the deployable cash (`free_cash` accounts
  with a non-negative balance, FR6; ADR-0009). To keep a holding out of the
  steering basis while it still counts toward total wealth, tag it with a bucket
  and exclude that bucket from the active view (ADR-0018): the position then falls
  outside the view's scope and never enters this 100%. (This replaces the retired
  per-security `excluded_from_allocation_targets` flag / ADR-0013.) Cash is
  **part** of the basis: a
  maintainer who steers a cash quote (e.g. ~5%) gets a dedicated `cash` row
  (actual share, target from the active view's plan cash target, drift) in the
  same drift logic, and every category percentage shrinks accordingly once cash
  joins the 100% (issue #335). Drift is
  `actual_weight - target_weight` per category (positive = overweight,
  negative = underweight; ADR-0023); `drift_value` restates that drift as an
  amount in the base currency, i.e. how much to sell (positive) or buy
  (negative) to reach the target. A category row or the cash row **without a
  target** has no drift: `has_target` is false, `drift_weight` and
  `drift_value` are `nil`, and its positions carry no category-share hint. A
  stored 0 % is a target, and its row drifts by its actual weight (ADR-0023,
  amendment of 2026-12-05). Because parents aggregate their children,
  the displayed IST percentages intentionally do not sum to 100% across levels
  — only the leaves (plus unassigned) do.

  ## Currency classification: cash by currency (issue #407)

  When the active classification is the built-in **currency** tree, each cash
  account's deployable balance is attributed to its own `currency_code` bucket
  instead of appearing as a separate currency-less "Cash" row. EUR cash flows
  into the EUR category, USD cash into USD, and so on; foreign-currency balances
  are converted to the base currency via the EUR hub before being added (same
  `base_value` the valuation already computes). This gives a complete picture of
  currency exposure — securities and cash together — without changing the steering
  basis or totals. The `cash` field in the result carries `distributed: true` so
  the UI knows not to render a separate Cash row for this view. All other
  classifications (asset-class, custom) are unaffected: they keep the separate
  Cash row as before.

  ## Target consistency (advisory)

  Targets can be set freely at any level, so the SOLL side is not forced to be
  internally consistent. To make divergence visible without enforcing it, the
  breakdown carries two derived, display-only figures:

  - Each row exposes `child_target_sum`: the sum of the **direct** children's
    effective targets, or `nil` when no direct child has one. The UI
    compares it against the row's own `target_weight`.
  - The breakdown exposes `top_level_target_sum`: the plan's sum, the **root**
    categories' effective targets **plus the cash target**, compared by the UI
    against `100%` (`1`) — so the Σ check reflects categories + cash vs 100%.

  Both are pure read-time hints; nothing here blocks saving targets, and the
  comparison the UI draws uses exact `Decimal.equal?/2`.

  A category's effective target and the plan's sum come from
  `Portfolixir.Portfolios.PlanSum`, the function the plan editor calls too
  (ADR-0040, amendment of 2026-12-05): the position sum where the category
  has position rows, else its own weight, else the sum of its children's
  effective targets. Each row names the source it read in `target_source`
  (`:positions`, `:own`, `:children`, or `nil` without a target), so a blank
  parent over targeted children carries their sum as its target and counts
  into the plan's sum with it.

  ## View-bound SOLL plans (ADR-0020)

  The SOLL side is driven by the **active view's plan** for the classification.
  Targets are keyed by `(view, classification)`; `view: nil` is the portfolio-wide
  **Gesamt** plan that reproduces today's behaviour. `for_portfolio/3` loads
  **only** the addressed plan (its category targets and its cash target), so no
  foreign target from another view ever leaks into the breakdown — the ghost-row /
  ~200% Σ incoherence is gone by construction. When the active view carries **no
  plan** for the classification, the result is **IST-only**: no targets, no cash
  target, a zero `top_level_target_sum`, and `has_plan: false` so callers can hide
  the SOLL/drift columns. Loading happens in this impure shell; the pure builder
  receives the plan as injected data (AR-2).

  ## Position-level SOLL (ADR-0030 slice 2a, #481)

  When the active plan carries **position rows** (SOLL on individual securities),
  the breakdown reflects them:

  - A category's `target_weight` is the **effective** target (ADR-0030): the sum
    of its position rows when any exist (positions are the source of truth),
    else the explicit category-row weight, else its children's sum. `conflict`
    flags a category whose explicit weight and position sum disagree,
    `has_stale` one whose position
    rows include a stale row (its security no longer sits under the filed
    category); both are display-only, nothing is resolved or dropped. The
    Σ figures (`child_target_sum`, `top_level_target_sum`) consume the same
    effective values, so no surface disagrees with another.
  - A category's `positions` are the **union** of its in-scope held positions
    and the plan's position-target rows, matched by security. Each entry carries
    `target_weight` (its position SOLL, `nil` when none), `held`, and — when it
    has its own SOLL — its own `drift_weight` (actual weight − target weight,
    ADR-0023) with `drift_value` and the indicative `rebalance_quantity`.
    Entries without their own SOLL keep the category-share hints, where the
    category has a target to drift from.
  - The owner's display rule (binding, #481): a position row is **shown** when
    it has holdings in scope OR a position SOLL target > 0 in the active plan;
    a SOLL-only row shows with IST 0 (quantity, value, weight all zero) and the
    full underweight drift — "this needs buying". A row is **hidden** only when
    its SOLL is 0/absent AND its holdings are zero.
  - **Held means holdings presence** (fix round): any in-scope position with a
    non-zero quantity, valued or not. A held-but-unpriceable security is never
    re-labelled "not held" and never receives a fabricated latest-quote buy
    hint; it keeps the existing unvalued surfaces (`unvalued_count`) and stays
    off the valued rows. Since its category's weight leaves it out, the
    category counts it in `unvalued_position_count`, with those of the
    categories under it; the read's own counts the scope's. A security held
    in several depots counts once.
  - A SOLL-only (unheld) entry's indicative quantity is priced at the security's
    **latest stored quote** converted to the base currency; the entry carries
    that quote's date as `quote_date` (nil without a stored quote) so the hint
    can state its price basis. Without a price no quantity is invented (`nil`).
    A held entry keeps the valuation's implied unit price. Either way the
    entry names that price, in the base currency, in `unit_price` and what
    the hint rests on in `hint_basis`: `:own_target` or `:category_share`
    (ADR-0062, amendment of 2026-12-31); both are nil where there is no
    quantity. The price's date is `price_date` for a held entry.
    A target row whose
    security is held under a *different* category (an ancestor filing, or a
    stale row) attaches its SOLL to the security's held entry — IST is never
    faked to zero for a security that is held — while the target keeps counting
    toward the category it was filed under. Each entry with an attached SOLL
    row carries that row's `stale` flag so the affected row itself can be
    marked, not only the category.
  - **Unassigned entries attach their position SOLL too** (fix round): a
    held-but-unassigned security whose (stale) SOLL row still steers a
    category's Σ shows that SOLL — target, own drift, hint — on its unassigned
    row instead of hiding it.
  - `deep_target_sum` is the plan's sum without the cash target. It was a
    figure of its own (fix round) while the top-level Σ counted only the roots
    that carry a weight themselves; since ADR-0040's amendment of 2026-12-05
    the rolled-up sum is the plan's sum, and the field stays for readers of
    the old shape.

  ## What a drift is measured against (ADR-0040 §2, amendment of 2026-12-05)

  Every drift is `actual − target` (ADR-0023), and every row and position
  entry **with a target** names the target it was compared with in
  `drift_target_weight` (nil without one):

  - **The cash row** is compared with its stored target in every plan: the
    cash target is a share of the whole portfolio and is never scaled.
  - **A category or a position** is compared with its target `t` where the
    plan sums to 100 % or more. Where the plan's sum `S` is above 0 and below
    100 % and the categories carry `S − c` of it (`c` the cash target; 0
    where none is stored or cash is distributed into the categories, as on
    the currency tree), it is compared with `t × (1 − c) / (S − c)`: the
    targeted categories fill what the cash target leaves. Without a cash
    target that is `t / S`. `drift_basis` is then `"allocated_portion"`.
  - **A cash target alone** (`S − c = 0`) scales nothing: the cash row drifts
    against its target, no category has one, and `drift_basis` is
    `"full_plan"`, as for every plan in which no target is scaled.
  - A position target on an unassigned security is compared as stored.
  """

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Classifications
  alias Portfolixir.Fx
  alias Portfolixir.Portfolios.PlanSum
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Portfolios.Valuation

  @zero Decimal.new("0")
  @one Decimal.new("1")

  # The drift that counts as off target: 5 pp, as a weight.
  @off_target_threshold Decimal.new("0.05")

  @doc """
  Whether a category row's drift meets an absolute threshold on `drift_weight`.

  One predicate for every surface: the JSON API's `min_drift=` filter, the
  allocation page's drift-threshold chips and, through `off_target?/1`, the
  Overview's drift widgets all call it, so "the categories drifting more
  than 5 pp" selects one set of rows rather than several that quietly
  disagree. `nil` means no threshold and keeps every row.

  A row without a target carries `drift_weight: nil` (ADR-0023, amendment of
  2026-12-05, point 1): it has nothing to deviate from, so a threshold never
  selects it. A stored 0 % is a target, and its row drifts by its actual
  weight (point 2). The position-targets read reaches the nil clause too,
  for a targeted security without an allocation row. The comparison is on
  the absolute drift (an underweight category is as interesting as an
  overweight one) and inclusive at the boundary.
  """
  @spec drift_at_least?(map(), Decimal.t() | nil) :: boolean()
  def drift_at_least?(_category, nil), do: true
  def drift_at_least?(%{drift_weight: nil}, %Decimal{}), do: false

  def drift_at_least?(%{drift_weight: %Decimal{} = drift}, %Decimal{} = threshold),
    do: Decimal.compare(Decimal.abs(drift), threshold) != :lt

  @doc """
  The drift that counts as off target, as a weight: `0.05`, 5 percentage
  points. It stands beside `drift_at_least?/2` (ADR-0023, amendment of
  2026-12-05, point 4), so no screen keeps a threshold of its own.
  """
  @spec off_target_threshold() :: Decimal.t()
  def off_target_threshold, do: @off_target_threshold

  @doc """
  Whether a category row or the cash row counts as off target: its drift
  meets `off_target_threshold/0` by `drift_at_least?/2`, inclusive. A row
  without a target has no drift and never counts; a row with a stored 0 %
  counts by its actual weight.
  """
  @spec off_target?(map()) :: boolean()
  def off_target?(row), do: drift_at_least?(row, @off_target_threshold)

  @doc """
  The computation basis of the position rows' drift share (AGENTS.md: every
  metric states its inputs and its treatment of gaps in the payload). The
  gaps list the cases where a position's share is `nil`, among them a position
  valued at 0 (E25 S4, G14). The category rows' drift is named by
  `drift_basis`.
  """
  @spec computation_basis() :: map()
  def computation_basis do
    %{
      drift_value:
        "drift_weight restated in base currency; a position without its own target carries " <>
          "its category's drift_value shared by market value within the category's rolled-up " <>
          "value, and rebalance_quantity is that share at the position's implied unit price " <>
          "(market_value / quantity)",
      rebalance_quantity:
        "the units that close the gap, in drift_value's sign: above 0 is units to sell, " <>
          "below 0 units to buy; display arithmetic, without fees or taxes, never an order",
      unit_price:
        "the price rebalance_quantity was divided by, in base currency: a held position's " <>
          "implied unit price, of price_date (its latest quote, or its last own booked price " <>
          "where that is newer or no quote exists), an unheld one's latest stored quote, of " <>
          "quote_date; converted at the latest stored exchange rate",
      hint_basis:
        "own_target: the hint closes the position's own drift; category_share: it is the " <>
          "position's share of its category's drift, by market value",
      gaps: [
        "without a plan no drift figure is computed",
        "a category or cash row without a target (has_target false) carries no drift_weight " <>
          "and no drift_value (null), and a position in it without its own target no drift " <>
          "share and no rebalance_quantity; a stored target of 0 is a target",
        "an unassigned position without its own target carries no drift share",
        "a position valued at 0 carries no drift share and no rebalance_quantity (null): it " <>
          "holds no share of its category's value and has no implied unit price",
        "unit_price and hint_basis are null wherever rebalance_quantity is",
        "a held security without a value is in no weight and no position entry: a category's " <>
          "unvalued_position_count counts those in it and its subcategories, the payload's " <>
          "those of the whole scope, a security held in several depots once"
      ]
    }
  end

  @doc """
  The cash row's actual weight on its own: the counting cash as a share of the
  steering basis (valued positions plus deployable cash) — the same figure as
  `for_portfolio/3`'s `cash.actual_weight` under **any** classification, since
  cash's share does not depend on how the securities are sorted. For a reader
  that needs the cash share without a tree (the policy-rules read, ADR-0049
  §2). Options as `for_portfolio/3` (`:view`, `:pricing_context`, ...).

  Returns `%{actual_weight: fraction, total_value: basis}` or
  `{:error, :view_not_found}`.
  """
  @spec cash_weight(integer(), keyword()) :: map() | {:error, :view_not_found}
  def cash_weight(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    with %{} = valuation <- given_or_valued(portfolio_id, opts) do
      total = Decimal.add(valuation.total_value, valuation.counting_cash)
      %{actual_weight: weight(valuation.counting_cash, total), total_value: total}
    end
  end

  @doc """
  Builds the allocation breakdown for `portfolio_id` against `classification_id`.

  Options are passed through to `Valuation.for_portfolio/2` (e.g. `:prices`,
  `:base_currency`, and `:pricing_context` — the one pricing pass a caller
  computing both a total and its drift shares between them, ADR-0035), or
  `:valuation`, the scope's valuation when the caller already holds it.
  `:view` (a `%View{}`, a view id, or `nil` = Gesamt) scopes
  **both** the IST valuation (#444) and the SOLL plan (ADR-0020): only the
  addressed view's `(view, classification)` plan is loaded. `:plan` (a plan
  version of this classification, by id or struct; #1185) reads that version's
  category and position targets instead of the view's active plan, so a draft
  is measured as it would steer once activated; the cash target stays the
  view's. Returns `{:ok, breakdown}` or `{:error, :not_found}` when the
  classification does not exist.
  """
  def for_portfolio(portfolio_id, classification_id, opts \\ [])
      when is_integer(portfolio_id) and is_integer(classification_id) do
    case Classifications.security_category_map(classification_id) do
      {:error, reason} ->
        {:error, reason}

      {:ok, security_categories} ->
        classification = Classifications.get_classification(classification_id)
        categories = Classifications.list_categories(classification_id)
        view = Keyword.get(opts, :view)

        # A vanished view degrades to `{:error, :view_not_found}` (fix round)
        # instead of raising out of an async render or API request.
        with %{} = valuation <- given_or_valued(portfolio_id, opts) do
          soll =
            plan_soll(
              portfolio_id,
              classification_id,
              {view, Keyword.get(opts, :plan)},
              security_categories,
              categories
            )

          soll = put_unheld_prices(soll, valuation, opts)

          {:ok, build(valuation, classification, categories, security_categories, soll)}
        end
    end
  end

  # A caller that already valued this scope passes it as `:valuation` (the
  # findings read values its context once, E25 S4); it must be the valuation
  # `:view` names.
  defp given_or_valued(portfolio_id, opts),
    do: Keyword.get_lazy(opts, :valuation, fn -> Valuation.for_portfolio(portfolio_id, opts) end)

  # The SOLL side is the active view's plan only (ADR-0020). A view "has a plan"
  # for this surface when it carries a `(view, classification)` category plan OR
  # a portfolio-wide cash target (the legacy cash-target home, which may be
  # steered without any category targets — the prior Gesamt behaviour). With no
  # plan at all, the breakdown is IST-only: no targets, no cash target,
  # `has_plan: false`, so callers can hide the SOLL/drift columns. The plan —
  # explicit category rows AND position rows (ADR-0030 slice 2a) — is read here,
  # in the impure shell, and injected into the pure `build/5` as data (AR-2).
  # The already-loaded classification data is handed to the stale annotation
  # (`lookup:`) so it is not re-derived per call (fix round, perf).
  defp plan_soll(portfolio_id, classification_id, {view, plan}, security_categories, categories) do
    cash_target = Targets.get_cash_target(portfolio_id, view: view)
    scope = if plan, do: [plan: plan], else: [view: view]

    category_plan? =
      not is_nil(plan) or Targets.plan_exists?(portfolio_id, classification_id, view: view)

    cond do
      category_plan? ->
        explicit =
          portfolio_id
          |> Targets.list_targets([classification_id: classification_id] ++ scope)
          |> Map.new(&{&1.category_id, &1.target_weight})

        position_targets =
          Targets.list_position_targets(
            portfolio_id,
            [
              classification_id: classification_id,
              lookup: {classification_id, security_categories, categories}
            ] ++ scope
          )

        %{
          explicit: explicit,
          position_targets: position_targets,
          unheld_prices: %{},
          cash_target: cash_target,
          has_plan: true
        }

      not is_nil(cash_target) ->
        %{
          explicit: %{},
          position_targets: [],
          unheld_prices: %{},
          cash_target: cash_target,
          has_plan: true
        }

      true ->
        %{
          explicit: %{},
          position_targets: [],
          unheld_prices: %{},
          cash_target: nil,
          has_plan: false
        }
    end
  end

  # Base-currency unit prices for the plan's SOLL-only securities (position
  # targets whose security carries no holding in scope — "held" is holdings
  # presence, fix round): the indicative ADR-0023 quantity for "this needs
  # buying" is priced at the latest stored quote (or the test `:prices`
  # override), converted via the EUR hub, and each price carries the quote's
  # date (`quote_date`) so the hint can state its basis (fix round). A
  # missing quote, currency or FX path yields a `nil` price — no price is ever
  # invented. Impure (quote + FX reads), so it lives in the shell next to the
  # other loads (AR-2); the quotes come from ONE batched query and the FX rate
  # is resolved once per currency (fix round, perf — `Fx.convert/3` is
  # rate-then-multiply, so the cached-rate multiplication is Decimal-identical).
  defp put_unheld_prices(%{position_targets: []} = soll, _valuation, _opts), do: soll

  defp put_unheld_prices(soll, valuation, opts) do
    held = held_security_ids(valuation)
    price_overrides = Keyword.get(opts, :prices, %{})

    unheld_targets = Enum.reject(soll.position_targets, &MapSet.member?(held, &1.security_id))

    # Display-basis closes (ADR-0028 §2): a stale raw close from before a
    # split's effective date is served divided by the later ratio, so a buy
    # hint is never priced at the unsplit value.
    quotes = Quotes.adjusted_latest_by_security_ids(Enum.map(unheld_targets, & &1.security_id))
    rates = base_rates_by_currency(unheld_targets, valuation.base_currency)

    unheld_prices =
      Map.new(unheld_targets, fn target ->
        {target.security_id, unheld_price_info(target, price_overrides, quotes, rates)}
      end)

    %{soll | unheld_prices: unheld_prices}
  end

  # "Held" means holdings presence (fix round): any in-scope position with a
  # non-zero quantity, valued or not. A held-but-unpriceable security must
  # never be re-labelled "not held" or given a fabricated latest-quote buy
  # hint; valuation stays a separate concern on the valued set.
  defp held_security_ids(valuation) do
    for position <- valuation.positions,
        not Decimal.equal?(position.quantity, @zero),
        into: MapSet.new() do
      position.security_id
    end
  end

  # One FX-rate read per distinct security currency (fix round). A currency
  # without a rate path to the base is simply absent from the map.
  defp base_rates_by_currency(targets, base_currency) do
    targets
    |> Enum.map(&(&1.security && &1.security.currency_code))
    |> Enum.uniq()
    |> Enum.reduce(%{}, fn currency, acc ->
      with true <- is_binary(currency) and is_binary(base_currency),
           {:ok, rate} <- Fx.rate(currency, base_currency) do
        Map.put(acc, currency, rate)
      else
        _missing -> acc
      end
    end)
  end

  defp unheld_price_info(target, price_overrides, quotes, rates) do
    {native, quote_date} =
      case Map.get(price_overrides, target.security_id) do
        %Decimal{} = price ->
          # A test override is not a stored quote — no quote date to state.
          {price, nil}

        _no_override ->
          case Map.get(quotes, target.security_id) do
            %{close: %Decimal{} = close, date: date} -> {close, date}
            _none -> {nil, nil}
          end
      end

    rate = Map.get(rates, target.security && target.security.currency_code)

    price =
      if is_nil(native) or is_nil(rate) do
        nil
      else
        Decimal.mult(native, rate)
      end

    %{price: price, quote_date: quote_date}
  end

  defp build(valuation, classification, categories, security_categories, soll) do
    %{cash_target: cash_target, has_plan: has_plan} = soll
    {steering_positions, unvalued_positions} = Enum.split_with(valuation.positions, & &1.valued)

    # The steering basis (the 100%) is the (possibly view-scoped) valued
    # securities PLUS the deployable cash (`free_cash` accounts with a
    # non-negative balance, FR6; ADR-0009). Cash is part of the target mix: a
    # maintainer who steers ~5% cash wants it tracked in the same drift logic, so
    # its weight enters the same 100% as the categories (issue #335). Category
    # percentages, target/actual/drift, the Σ header and the sunburst are all
    # shares of this basis. To keep a holding out of the basis while it still
    # counts toward total wealth, exclude its bucket from the active view
    # (ADR-0018), which removes it from the valuation's scoped positions.
    securities_value = valuation.total_value
    counting_cash = valuation.counting_cash
    total = Decimal.add(securities_value, counting_cash)

    {positions_by_category, unassigned_positions} =
      group_positions(steering_positions, security_categories)

    own_value_by_category =
      positions_by_category
      |> Map.new(fn {category_id, positions} ->
        {category_id, sum_values(positions)}
      end)
      |> merge_currency_cash(classification, categories, valuation.cash_balances)

    # The SOLL side resolves to the EFFECTIVE targets, and one function says
    # what they are and what they sum to (`PlanSum`; ADR-0040, amendment of
    # 2026-12-05): a category with position rows is steered by their sum
    # (ADR-0030: positions are the source of truth), else by its own weight,
    # else by its children's sum. The rows, `kept`, `child_target_sum`,
    # `top_level_target_sum` and the remainder all read that one answer, and
    # the plan editor calls the same function, so no surface names another
    # sum for the plan.
    position_rows_by_category = Enum.group_by(soll.position_targets, & &1.category_id)
    position_sums = position_sums(position_rows_by_category)
    category_flags = category_flags(position_rows_by_category, position_sums, soll.explicit)

    # When cash is distributed into currency buckets (issue #407), the cash
    # target is not added to the sum: cash is already inside the categories.
    distribute_cash? = classification.key == "currency"

    plan_sum =
      PlanSum.compute(categories, soll.explicit, position_sums, cash_target,
        cash_distributed: distribute_cash?
      )

    # Held is holdings presence (fix round), so the "unheld" SOLL-only rows
    # are exactly the targets on securities with no in-scope holding at all.
    position_soll = position_soll(soll, held_security_ids(valuation))

    # ADR-0040: a plan may deliberately allocate less than 100%. The gap is the
    # unallocated remainder, and drift is measured against the portion actually
    # steered so the gap is not distributed across the targeted categories as
    # phantom overweight. `drift_base` is nil for a full plan, which is what
    # keeps a Σ = 1 plan byte-identical to before. The cash target is a share
    # of the whole and stays out of the scaling (amendment of 2026-12-05,
    # points 4 and 5): the categories fill what it leaves.
    top_level_sum = plan_sum.sum
    drift_base = drift_base(plan_sum, cash_target, distribute_cash?)

    entries_by_category =
      Map.new(categories, fn %{id: id} ->
        held = Map.get(positions_by_category, id, [])
        {id, category_position_entries(held, id, position_soll, total, drift_base)}
      end)

    children_by_parent = Enum.group_by(categories, & &1.parent_id)
    rolled = rolled_values(categories, children_by_parent, own_value_by_category)
    unvalued = unvalued_by_category(unvalued_positions, security_categories, categories)
    kept = kept_categories(categories, rolled, entries_by_category, plan_sum)

    rows =
      children_by_parent
      |> preorder()
      |> Enum.filter(fn {category, _depth} -> MapSet.member?(kept, category.id) end)
      |> Enum.map(fn {category, depth} ->
        category
        |> row(
          depth,
          %{
            own_value: Map.get(own_value_by_category, category.id, @zero),
            rolled_value: Map.get(rolled, category.id, @zero),
            target: PlanSum.target(plan_sum, category.id),
            target_source: PlanSum.source(plan_sum, category.id),
            child_target_sum: Map.get(plan_sum.child_sums, category.id),
            flags: Map.get(category_flags, category.id),
            unvalued: Map.get(unvalued, category.id, 0),
            positions: Map.fetch!(entries_by_category, category.id)
          },
          total,
          drift_base
        )
        |> with_rebalance_hints(has_plan)
      end)

    %{
      portfolio_id: valuation.portfolio_id,
      classification_id: classification.id,
      classification_name: classification.name,
      # The stored key travels with the name so a display can localize a
      # built-in tree's English seed name (#729); the API keeps serialising
      # the stored name, which is what an agent addresses it by.
      classification_key: classification.key,
      # A built-in tree has no plan editor on any screen (pick J10 A), so
      # the no-plan hint names the API instead of linking there (#1532).
      classification_built_in: classification.built_in,
      base_currency: valuation.base_currency,
      total_value: total,
      unvalued_count: valuation.unvalued_count,
      unvalued_position_count: security_count(unvalued_positions),
      has_plan: has_plan,
      categories: rows,
      cash: cash_row(counting_cash, cash_target, total, distribute_cash?),
      top_level_target_sum: top_level_sum,
      # ADR-0040 §1: computed, never stored -- a stored remainder is a second
      # number that can disagree with the weights it derives from.
      unallocated_remainder: plan_sum.remainder,
      # AGENTS.md requires a metric to state its computation basis in the
      # payload, and this is the one figure whose base moved. It says whether
      # a category or position target was scaled; each row names the target
      # it was compared with in `drift_target_weight`.
      drift_basis: if(drift_base, do: "allocated_portion", else: "full_plan"),
      # The sum without the cash target: no longer a figure of its own
      # (ADR-0030, amendment of 2026-12-05), kept for readers of the old
      # shape.
      deep_target_sum: plan_sum.category_sum,
      unassigned: unassigned(unassigned_positions, total, position_soll)
    }
  end

  # For the built-in currency classification, cash accounts' deployable balances
  # are attributed to their currency's category (EUR cash → EUR bucket, USD → USD,
  # etc.) rather than appearing as a separate row. The base_value (already
  # converted to the portfolio base currency by Valuation.cash_for/2 via the EUR
  # hub) is added directly, so multi-currency cash is correctly represented in the
  # base-currency basis without a second FX call here. Issue #407; only the
  # currency classification is affected — all other classifications are unchanged.
  defp merge_currency_cash(own_value_by_category, %{key: "currency"}, categories, balances) do
    category_by_key = Map.new(categories, &{&1.key, &1.id})

    Enum.reduce(balances, own_value_by_category, fn entry, acc ->
      with true <- entry.deployable,
           true <- entry.valued,
           %Decimal{} = base_value <- entry.base_value,
           {:ok, category_id} <- Map.fetch(category_by_key, entry.currency) do
        Map.update(acc, category_id, base_value, &Decimal.add(&1, base_value))
      else
        _ -> acc
      end
    end)
  end

  defp merge_currency_cash(own_value_by_category, _classification, _categories, _balances) do
    own_value_by_category
  end

  # The cash row sits in the same drift logic as the categories: its actual
  # weight is the counting cash as a share of the steering basis (so it shrinks
  # the categories' shares once cash joins the 100%), its target is the active
  # view's plan cash target, and the drift is `actual - target` (ADR-0023),
  # restated in the base currency like every category drift. Always present so the UI/API
  # can render the row even when there is no cash yet or no cash target set.
  #
  # For the built-in currency classification (issue #407), `distributed: true`
  # is added to signal to the UI that cash has been attributed to currency
  # buckets and no separate Cash row should be rendered.
  #
  # The cash target is a share of the whole portfolio and is never scaled
  # (ADR-0040, amendment of 2026-12-05, point 4): the drift is the actual
  # weight minus the stored target in every plan, short of 100 % or not,
  # distributed or not. `drift_target_weight` names that target (point 6) and
  # is nil where no cash target is stored.
  #
  # The row follows the categories' rule (ADR-0023, amendment of 2026-12-05,
  # point 3): `has_target` is true where a cash target is stored, a stored 0
  # included, and without one the row has no drift. `target_weight` stays 0
  # without a target, for readers of the old shape.
  defp cash_row(counting_cash, cash_target, total, distributed?) do
    actual = weight(counting_cash, total)
    drift_weight = cash_target && Decimal.sub(actual, cash_target)

    %{
      market_value: counting_cash,
      actual_weight: actual,
      target_weight: cash_target || @zero,
      has_target: not is_nil(cash_target),
      drift_target_weight: cash_target,
      drift_weight: drift_weight,
      drift_value: drift_weight && Decimal.mult(drift_weight, total),
      distributed: distributed?
    }
  end

  # Groups each valued position under the category it is directly assigned to,
  # collecting positions with no assignment into the unassigned pot.
  defp group_positions(positions, security_categories) do
    positions
    |> Enum.reduce({%{}, []}, fn position, {by_category, unassigned} ->
      case Map.get(security_categories, position.security_id) do
        nil ->
          {by_category, [position | unassigned]}

        category_id ->
          {Map.update(by_category, category_id, [position], &[position | &1]), unassigned}
      end
    end)
  end

  # How many securities nothing values stand in each category and in the ones
  # under it: what its weight leaves out and its rows cannot name. A security
  # sits in one category of a tree, so a parent's count is a sum.
  defp unvalued_by_category(positions, security_categories, categories) do
    parent_by_id = Map.new(categories, &{&1.id, &1.parent_id})
    {by_category, _unassigned} = group_positions(positions, security_categories)

    for {category_id, rows} <- by_category,
        id <- add_ancestors(category_id, parent_by_id, MapSet.new([category_id])),
        reduce: %{} do
      counts -> Map.update(counts, id, security_count(rows), &(&1 + security_count(rows)))
    end
  end

  defp security_count(positions),
    do: positions |> MapSet.new(& &1.security_id) |> MapSet.size()

  defp sum_values(positions) do
    Enum.reduce(positions, @zero, &Decimal.add(&2, &1.market_value))
  end

  # One entry per security (a security held in several depots is merged),
  # largest first — the per-position breakdown behind a category's own value,
  # e.g. the outermost sunburst ring. `drift_value` and `rebalance_quantity`
  # stay nil here; category rows overwrite them when the view has a plan
  # (ADR-0023), so every entry has a uniform shape for the UI/API.
  # `target_weight`/`drift_weight`/`stale` (ADR-0030 slice 2a) stay nil/false
  # until a position SOLL row attaches; `held` is true by construction here and
  # `quote_date` (the unheld hint's price basis, fix round) stays nil — held
  # entries price at the valuation, and carry that price's basis
  # (`price_source`, `price_date`, the catalog's `retired` flag) so the
  # freshness marker (issue 789) reads the same date the valuation does. A
  # security held in several depots shares one price, so the first row's is
  # the entry's.
  defp position_entries(positions, total) do
    positions
    |> Enum.group_by(&{&1.security_id, &1.security_name})
    |> Enum.map(fn {{security_id, security_name}, grouped} ->
      value = sum_values(grouped)
      first = hd(grouped)

      %{
        security_id: security_id,
        security_name: security_name,
        quantity: sum_quantities(grouped),
        market_value: value,
        weight: weight(value, total),
        target_weight: nil,
        drift_target_weight: nil,
        drift_weight: nil,
        drift_value: nil,
        rebalance_quantity: nil,
        unit_price: nil,
        hint_basis: nil,
        held: true,
        stale: false,
        quote_date: nil,
        price_source: Map.get(first, :price_source),
        price_date: Map.get(first, :price_date),
        retired: Map.get(first, :retired, false)
      }
    end)
    |> Enum.sort_by(& &1.market_value, {:desc, Decimal})
  end

  # The sum of each category's position rows — the effective steering number
  # once positions exist (ADR-0030: positions are the source of truth).
  defp position_sums(position_rows_by_category) do
    Map.new(position_rows_by_category, fn {category_id, rows} ->
      {category_id, Enum.reduce(rows, @zero, &Decimal.add(&2, &1.target_weight))}
    end)
  end

  # Per-category advisory flags (ADR-0030): `conflict` when an explicit
  # category weight coexists with a differing position sum (the sum steers,
  # the mismatch is surfaced, nothing is dropped), `has_stale` when any of the
  # category's position rows is stale. Categories without position rows are
  # absent — their rows default both flags to false.
  defp category_flags(position_rows_by_category, position_sums, explicit) do
    Map.new(position_rows_by_category, fn {category_id, rows} ->
      explicit_weight = Map.get(explicit, category_id)
      sum = Map.fetch!(position_sums, category_id)

      {category_id,
       %{
         conflict: not is_nil(explicit_weight) and not Decimal.equal?(explicit_weight, sum),
         has_stale: Enum.any?(rows, & &1.stale)
       }}
    end)
  end

  # The position-SOLL lookup the row builder joins against: every position
  # target by security (a held entry attaches its SOLL wherever it renders),
  # plus the SOLL-only rows — securities without ANY holding in scope (held =
  # presence, fix round) — grouped under the category they were filed under,
  # with their injected latest-quote base prices.
  defp position_soll(soll, held_ids) do
    %{
      by_security: Map.new(soll.position_targets, &{&1.security_id, &1}),
      unheld_by_category:
        soll.position_targets
        |> Enum.reject(&MapSet.member?(held_ids, &1.security_id))
        |> Enum.group_by(& &1.category_id),
      unheld_prices: soll.unheld_prices
    }
  end

  # The union of a category's in-scope held positions and the plan's position
  # SOLL rows (ADR-0030 slice 2a), with the owner's display rule applied:
  # shown when held in scope OR SOLL > 0; hidden only when SOLL is 0/absent
  # AND holdings are zero. Held entries come largest first as before; the
  # SOLL-only rows follow, largest target first.
  defp category_position_entries(held_positions, category_id, position_soll, total, drift_base) do
    held_entries =
      held_positions
      |> position_entries(total)
      |> Enum.map(&attach_position_soll(&1, position_soll.by_security, total, drift_base))

    unheld_entries =
      position_soll.unheld_by_category
      |> Map.get(category_id, [])
      |> Enum.map(&unheld_entry(&1, position_soll.unheld_prices, total, drift_base))
      |> Enum.sort_by(& &1.target_weight, {:desc, Decimal})

    Enum.reject(held_entries ++ unheld_entries, &hidden_position?/1)
  end

  # The owner's hide rule (#481, binding): a row disappears only when it has
  # neither holdings nor a positive SOLL — everything else stays visible.
  defp hidden_position?(entry) do
    zero_soll? = is_nil(entry.target_weight) or Decimal.equal?(entry.target_weight, @zero)
    zero_soll? and Decimal.equal?(entry.quantity, @zero)
  end

  # A held entry with its own position SOLL gets its own drift (ADR-0023 sign:
  # actual weight − target weight, positive = overweight), restated in the
  # base currency, and the indicative quantity at the valuation's implied unit
  # price. The SOLL row's stale flag rides along (fix round) so the affected
  # row itself can be marked. Entries without a SOLL row pass through untouched
  # and later receive the category-share hints exactly as before.
  defp attach_position_soll(entry, by_security, total, drift_base) do
    case Map.get(by_security, entry.security_id) do
      nil ->
        entry

      target ->
        # Renormalised on the same base as the category above it (ADR-0040 §2):
        # a category's effective target IS the sum of its position targets
        # (ADR-0030), so scaling one without the other would make the Σ family
        # disagree with its own rows.
        drift_target = drift_target(target.target_weight, drift_base)
        drift_weight = Decimal.sub(entry.weight, drift_target)
        drift_value = Decimal.mult(drift_weight, total)

        put_hint(
          %{
            entry
            | target_weight: target.target_weight,
              drift_target_weight: drift_target,
              drift_weight: drift_weight,
              drift_value: drift_value,
              stale: target.stale == true
          },
          implied_price_quantity(entry, drift_value),
          implied_unit_price(entry),
          :own_target
        )
    end
  end

  # drift_value / (market_value / quantity) = drift_value × quantity /
  # market_value — multiplications before the division so exact fixtures stay
  # exact (ADR-0016). No hint without a defined implied unit price.
  defp implied_price_quantity(entry, drift_value) do
    if Decimal.equal?(entry.quantity, @zero) or Decimal.equal?(entry.market_value, @zero) do
      nil
    else
      drift_value |> Decimal.mult(entry.quantity) |> Decimal.div(entry.market_value)
    end
  end

  # The unit price a held entry's hint is taken at: the price it was valued
  # at, in the base currency. Exact where the market value is a multiple of the
  # quantity; else its last digits come from the division (ADR-0016).
  defp implied_unit_price(entry) do
    if Decimal.equal?(entry.quantity, @zero) or Decimal.equal?(entry.market_value, @zero),
      do: nil,
      else: Decimal.div(entry.market_value, entry.quantity)
  end

  # The hint and what it was computed with (ADR-0062, amendment of 2026-12-31,
  # point 4): the quantity, its price and its basis stand together or not at
  # all, so no price is read beside a missing quantity.
  defp put_hint(entry, quantity, unit_price, basis) do
    %{
      entry
      | rebalance_quantity: quantity,
        unit_price: quantity && unit_price,
        hint_basis: quantity && basis
    }
  end

  # A SOLL-only row (#481: "this needs buying"): IST 0 across the board, the
  # full underweight drift, and — where a latest-quote base price exists — the
  # indicative buy quantity, with the quote's date as its stated price basis
  # (fix round). Without a price the quantity stays nil; a price is never
  # invented.
  defp unheld_entry(target, unheld_prices, total, drift_base) do
    drift_target = drift_target(target.target_weight, drift_base)
    drift_weight = Decimal.sub(@zero, drift_target)
    drift_value = Decimal.mult(drift_weight, total)

    %{price: price, quote_date: quote_date} =
      Map.get(unheld_prices, target.security_id) || %{price: nil, quote_date: nil}

    rebalance_quantity =
      if is_nil(price) or Decimal.equal?(price, @zero) do
        nil
      else
        Decimal.div(drift_value, price)
      end

    %{
      security_id: target.security_id,
      security_name: target.security && target.security.name,
      quantity: @zero,
      market_value: @zero,
      weight: @zero,
      target_weight: target.target_weight,
      drift_target_weight: drift_target,
      drift_weight: drift_weight,
      drift_value: drift_value,
      rebalance_quantity: nil,
      unit_price: nil,
      hint_basis: nil,
      held: false,
      stale: target.stale == true,
      quote_date: quote_date
    }
    |> put_hint(rebalance_quantity, price, :own_target)
  end

  defp sum_quantities(positions) do
    Enum.reduce(positions, @zero, &Decimal.add(&2, &1.quantity))
  end

  # Rolled-up value per category = own value + every descendant's own value.
  # Computed once by memoised post-order walk from the roots.
  defp rolled_values(categories, children_by_parent, own_value_by_category) do
    roots = Map.get(children_by_parent, nil, [])

    {rolled, _} =
      Enum.reduce(roots, {%{}, MapSet.new()}, fn category, acc ->
        accumulate(category, children_by_parent, own_value_by_category, acc)
      end)

    # Categories whose parent is missing/cyclic never reached from a root still
    # get at least their own value, so nothing silently drops out of the total.
    Enum.reduce(categories, rolled, fn category, acc ->
      Map.put_new(acc, category.id, Map.get(own_value_by_category, category.id, @zero))
    end)
  end

  defp accumulate(category, children_by_parent, own_value_by_category, {rolled, seen}) do
    if MapSet.member?(seen, category.id) do
      {rolled, seen}
    else
      seen = MapSet.put(seen, category.id)
      children = Map.get(children_by_parent, category.id, [])

      {rolled, seen} =
        Enum.reduce(children, {rolled, seen}, fn child, acc ->
          accumulate(child, children_by_parent, own_value_by_category, acc)
        end)

      own = Map.get(own_value_by_category, category.id, @zero)

      subtotal =
        Enum.reduce(children, own, fn child, acc ->
          Decimal.add(acc, Map.get(rolled, child.id, @zero))
        end)

      {Map.put(rolled, category.id, subtotal), seen}
    end
  end

  # A row survives when it shows a position, its subtree holds value (cash
  # distributed into a currency included) or it carries a target; ancestors of
  # any survivor are kept too, so the tree never shows an orphaned child. The
  # value alone does not decide: beside an oversold holding it can be zero or
  # negative, and the positions stay (#570's rule for the unassigned pot).
  defp kept_categories(categories, rolled, entries_by_category, plan_sum) do
    parent_by_id = Map.new(categories, &{&1.id, &1.parent_id})

    directly_kept =
      for category <- categories,
          Map.fetch!(entries_by_category, category.id) != [] or
            positive?(Map.get(rolled, category.id, @zero)) or
            PlanSum.has_target?(plan_sum, category.id),
          into: MapSet.new(),
          do: category.id

    Enum.reduce(directly_kept, directly_kept, fn id, kept ->
      add_ancestors(id, parent_by_id, kept)
    end)
  end

  defp add_ancestors(id, parent_by_id, kept) do
    case Map.get(parent_by_id, id) do
      nil ->
        kept

      parent_id ->
        if MapSet.member?(kept, parent_id) do
          kept
        else
          add_ancestors(parent_id, parent_by_id, MapSet.put(kept, parent_id))
        end
    end
  end

  # ADR-0040 §2. The TARGET is renormalised to the allocated portion; the ACTUAL
  # is left alone. With targets 0.5/0.3 (Σ 0.8) the drift base becomes
  # 0.625/0.375, so the deliberately unsteered 0.2 stops appearing as +0.1 of
  # phantom overweight on each steered category.
  #
  # The alternative reading -- renormalise both sides to the steered set -- is
  # excluded by the invariant #709 states rather than by preference: it rescales
  # the actual, so a plan summing to 1.0 that holds untargeted value would change
  # behaviour, and such a plan must be untouched by construction. `drift_base` is
  # nil there, and every call below degrades to plain `actual - target`.
  #
  # A sum ABOVE 100% is an error (ADR-0040 §3), not a base: renormalising it
  # would make an unsatisfiable plan look satisfiable, so it is left alone and
  # the mismatch cue keeps reporting it.
  #
  # The allocated portion is the part BESIDE the cash target (amendment of
  # 2026-12-05, point 5; #1484, R-027). The cash target `c` is a share of the
  # whole portfolio, so the categories, which carry `S − c` of the sum `S`,
  # fill the `1 − c` it leaves: a target `t` is compared as
  # `t × (1 − c) / (S − c)`. The base is that pair, `{1 − c, S − c}`:
  #
  #   - without a cash target, or where cash is distributed into the
  #     categories (the currency tree, #407), `c` counts as 0 and the pair is
  #     `{1, S}`, §2's `t / S`, digit for digit as before;
  #   - where the categories carry nothing (`S − c = 0`, a cash target alone)
  #     there is no category target to scale and nothing to divide by: nil.
  defp drift_base(plan_sum, cash_target, cash_distributed?) do
    sum = plan_sum.sum
    cash = if cash_distributed?, do: @zero, else: cash_target || @zero

    cond do
      not (Decimal.gt?(sum, @zero) and Decimal.lt?(sum, @one)) ->
        nil

      Decimal.equal?(cash, @zero) ->
        {@one, sum}

      Decimal.gt?(plan_sum.category_sum, @zero) ->
        {Decimal.sub(@one, cash), plan_sum.category_sum}

      true ->
        nil
    end
  end

  # One multiplication and one division per target rather than a shared scale
  # factor multiplied in: ADR-0016 keeps exact fixtures exact by avoiding a
  # compounded intermediate (0.55 × 0.95 / 0.55 is 0.95; 0.55 × (0.95 / 0.55)
  # is not).
  defp drift_target(target_weight, nil), do: target_weight

  defp drift_target(target_weight, {share, portion}),
    do: target_weight |> Decimal.mult(share) |> Decimal.div(portion)

  # Depth-first preorder (parent before children), each level kept in the
  # categories' own position order, tagging every node with its depth.
  defp preorder(children_by_parent), do: preorder(children_by_parent, nil, 0)

  defp preorder(children_by_parent, parent_id, depth) do
    children_by_parent
    |> Map.get(parent_id, [])
    |> Enum.flat_map(fn category ->
      [{category, depth} | preorder(children_by_parent, category.id, depth + 1)]
    end)
  end

  defp row(category, depth, %{flags: flags} = values, total, drift_base) do
    actual = weight(values.rolled_value, total)
    target_weight = values.target || @zero
    # The target the drift is measured against (point 6): the scaled target
    # where the plan is short, the target itself otherwise, nil without one.
    #
    # No target, no drift (ADR-0023, amendment of 2026-12-05, point 1): a row
    # the plan gives no target has nothing to deviate from, so its drift is
    # nil, never its whole weight against a target of 0. A stored 0 % is a
    # target (point 2), and its row drifts by its actual weight.
    drift_target = values.target && drift_target(values.target, drift_base)
    drift_weight = drift_target && Decimal.sub(actual, drift_target)

    %{
      category_id: category.id,
      parent_id: category.parent_id,
      depth: depth,
      name: category.name,
      color: category.color,
      own_market_value: values.own_value,
      market_value: values.rolled_value,
      actual_weight: actual,
      # The EFFECTIVE target (`PlanSum`): the position sum when position rows
      # exist, else the explicit category weight, else the children's sum;
      # `target_source` says which (`:positions`, `:own`, `:children`, nil
      # without a target), and `conflict`/`has_stale` surface a divergent
      # explicit weight or a stale position row.
      target_weight: target_weight,
      target_source: values.target_source,
      # Whether the active plan steers this category at all — the one fact
      # `target_weight` (0 when absent) cannot tell apart from a target of 0.
      # Decided here once and served (ADR-0023, amendment of 2026-12-05,
      # point 4): the screens, the Overview's widgets and the policy-rules
      # read (ADR-0049 §3) ask the row and keep no rule of their own.
      has_target: not is_nil(values.target),
      drift_target_weight: drift_target,
      drift_weight: drift_weight,
      drift_value: drift_weight && Decimal.mult(drift_weight, total),
      child_target_sum: values.child_target_sum,
      conflict: (flags && flags.conflict) || false,
      has_stale: (flags && flags.has_stale) || false,
      unvalued_position_count: values.unvalued,
      positions: values.positions
    }
  end

  # Display-only rebalancing hints (ADR-0023): each position's proportional
  # share of the category drift (weighted by market value within the rolled-up
  # subtree value) and that share as an indicative quantity at the position's
  # implied base-currency unit price (market_value / quantity — the same price
  # basis the valuation used). Positive = sell, negative = buy. Derived data
  # only; nothing here is persisted, and there is no fee/tax modelling. Both
  # multiplications happen before the division so exact fixtures stay exact
  # (ADR-0016: full precision in compute, round at display).
  #
  # A row without a target has no drift to share (ADR-0023, amendment of
  # 2026-12-05, point 1): its positions keep what they carry, nil for one
  # without a target of its own and its own drift and hint for one with
  # (ADR-0030 §4).
  defp with_rebalance_hints(row, false), do: row
  defp with_rebalance_hints(%{drift_value: nil} = row, true), do: row

  defp with_rebalance_hints(row, true) do
    if Decimal.equal?(row.market_value, @zero) do
      row
    else
      # An entry with its own position SOLL (ADR-0030 slice 2a) already
      # carries its own drift/hint from `attach_position_soll` — only the
      # SOLL-less entries receive the category-share figures, unchanged.
      positions =
        Enum.map(row.positions, fn
          %{target_weight: %Decimal{}} = position ->
            position

          position ->
            category_share(position, row)
        end)

      %{row | positions: positions}
    end
  end

  # A position valued at 0 has no share of the category's drift (E25 S4,
  # G14): its figures stay nil, the way an unassigned position's do, never a
  # signed zero that sorts among the tradeable rows. The payload's
  # computation_basis names the case as a gap.
  defp category_share(position, row) do
    if Decimal.equal?(position.market_value, @zero) do
      position
    else
      drift_value =
        row.drift_value |> Decimal.mult(position.market_value) |> Decimal.div(row.market_value)

      put_hint(
        %{position | drift_value: drift_value},
        rebalance_quantity(position, row),
        implied_unit_price(position),
        :category_share
      )
    end
  end

  # No hint without a defined implied unit price: a zero quantity or a
  # zero-valued position (e.g. a stored 0 close) makes market_value/quantity
  # meaningless, and the qty-cancellation below would suggest trading a
  # worthless position.
  defp rebalance_quantity(position, row) do
    if Decimal.equal?(position.quantity, @zero) or
         Decimal.equal?(position.market_value, @zero) do
      nil
    else
      # share / unit_price = (drift × mv / rolled) / (mv / qty) = drift × qty / rolled.
      row.drift_value |> Decimal.mult(position.quantity) |> Decimal.div(row.market_value)
    end
  end

  # Unassigned entries attach their position SOLL too (fix round): a
  # held-but-unassigned security with a (stale) SOLL row still steers its filed
  # category's Σ, so the unassigned row must show that SOLL — target, own
  # drift, hint — instead of hiding it behind the category badge.
  defp unassigned(positions, total, position_soll) do
    value = sum_values(positions)

    # Any positions, whatever the summed value (#570, review fix): a pot
    # whose value went negative — or netted to exactly zero — through import
    # debris must stay visible; dropping it would also hide any healthy
    # unassigned positions grouped with the debris.
    if positions != [] do
      %{
        market_value: value,
        actual_weight: weight(value, total),
        positions:
          positions
          |> position_entries(total)
          # nil base on purpose (ADR-0040 §2): an unassigned position belongs to
          # no category, so its target is not part of the allocated portion and
          # must not be renormalised against it. Same rule as distributed cash --
          # renormalise only what the base is made of.
          |> Enum.map(&attach_position_soll(&1, position_soll.by_security, total, nil))
      }
    else
      nil
    end
  end

  defp weight(market_value, total) do
    if Decimal.equal?(total, @zero) do
      @zero
    else
      Decimal.div(market_value, total)
    end
  end

  defp positive?(decimal), do: Decimal.compare(decimal, @zero) == :gt
end
