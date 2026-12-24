import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { createApiClient } from "../src/api-client.js";
import { getPrompt } from "../src/prompts.js";
import { callTool, listTools } from "../src/tools.js";
import { assertRefused, assertSent } from "./support/calls.js";
import { createRecordingClient } from "./support/recording-client.js";

describe("Portfolixir MCP tools", () => {
  it("lists API-wrapper tools with string decimal schemas", () => {
    const tools = listTools();
    const names = tools.map((tool) => tool.name);

    assert.deepEqual(names, [
      "portfolixir.contract.get",
      // --- Sprint 28 V1 begin ---
      "portfolixir.version",
      // --- Sprint 28 V1 end ---
      "portfolixir.securities.list",
      "portfolixir.securities.get",
      "portfolixir.securities.create",
      "portfolixir.securities.update",
      "portfolixir.securities.delete",
      "portfolixir.securities.isin_change",
      "portfolixir.securities.delete_isin_alias",
      "portfolixir.securities.merge_preview",
      "portfolixir.securities.merge",
      "portfolixir.securities.search_online",
      "portfolixir.securities.metrics",
      "portfolixir.securities.dossier",
      "portfolixir.events.list",
      "portfolixir.events.create",
      "portfolixir.events.update",
      "portfolixir.events.delete",
      "portfolixir.events.upcoming",
      "portfolixir.events.unconfirmed",
      "portfolixir.events.stale",
      "portfolixir.notes.list",
      "portfolixir.notes.append",
      "portfolixir.notes.unreviewed",
      "portfolixir.notes.uncorroborated",
      "portfolixir.notes.expiring",
      "portfolixir.predictions.create",
      "portfolixir.predictions.list",
      "portfolixir.predictions.get",
      "portfolixir.predictions.calibration",
      "portfolixir.quotes.sync",
      "portfolixir.quotes.list",
      "portfolixir.quotes.upsert",
      "portfolixir.quotes.release",
      "portfolixir.quotes.manual",
      "portfolixir.portfolios.list",
      "portfolixir.portfolios.create",
      "portfolixir.cash_accounts.list",
      "portfolixir.cash_accounts.create",
      "portfolixir.cash_accounts.update",
      "portfolixir.cash_accounts.delete",
      "portfolixir.cash_accounts.remove_former_name",
      "portfolixir.cash_accounts.merge_preview",
      "portfolixir.cash_accounts.merge",
      "portfolixir.securities_accounts.list",
      "portfolixir.securities_accounts.create",
      "portfolixir.securities_accounts.update",
      "portfolixir.securities_accounts.delete",
      "portfolixir.securities_accounts.remove_former_name",
      "portfolixir.securities_accounts.merge_preview",
      "portfolixir.securities_accounts.merge",
      "portfolixir.transactions.list",
      "portfolixir.transactions.create",
      "portfolixir.transactions.update",
      "portfolixir.transactions.delete",
      "portfolixir.transactions.rate_only",
      "portfolixir.transactions.cash_mismatch",
      // --- S33 L1 begin ---
      "portfolixir.transactions.cross_currency_transfer",
      // --- S33 L1 end ---
      // --- S33 D4 begin ---
      "portfolixir.transactions.dated_ahead",
      // --- S33 D4 end ---
      "portfolixir.splits.preview",
      "portfolixir.splits.create",
      "portfolixir.splits.delete",
      "portfolixir.splits.incomplete",
      "portfolixir.holdings.list",
      "portfolixir.cashflow.realized_gains",
      "portfolixir.cashflow.external_flows",
      "portfolixir.cashflow.costs",
      "portfolixir.holdings.by_security",
      "portfolixir.holdings.negative",
      "portfolixir.holdings.reconcile",
      "portfolixir.portfolios.valuation",
      "portfolixir.exchange_rates.list",
      "portfolixir.exchange_rates.sync",
      "portfolixir.classifications.list",
      "portfolixir.classifications.create",
      "portfolixir.classifications.categories.create",
      "portfolixir.classifications.update",
      "portfolixir.classifications.delete",
      "portfolixir.classifications.categories.update",
      "portfolixir.classifications.categories.delete",
      "portfolixir.classifications.assign",
      "portfolixir.classifications.assign_bulk",
      "portfolixir.classifications.unassign",
      "portfolixir.trades.list",
      "portfolixir.sales.hindsight",
      "portfolixir.targets.list",
      "portfolixir.targets.set",
      "portfolixir.targets.delete",
      "portfolixir.targets.list_positions",
      "portfolixir.targets.delete_position",
      "portfolixir.portfolios.allocation",
    "portfolixir.portfolios.category_results",
      "portfolixir.portfolios.risk",
      "portfolixir.policy_rules.list",
      "portfolixir.policy_rules.get",
      "portfolixir.policy_rules.create",
      "portfolixir.policy_rules.add_version",
      "portfolixir.policy_rules.rename",
      "portfolixir.policy_rules.retire",
      "portfolixir.policy_rules.delete",
      "portfolixir.portfolios.policy_findings",
      "portfolixir.portfolios.cash_target",
      "portfolixir.portfolios.set_cash_target",
      "portfolixir.cash_accounts.set_balance",
      "portfolixir.portfolios.income",
      "portfolixir.portfolios.performance",
      "portfolixir.portfolios.benchmark",
      "portfolixir.portfolios.contribution",
      "portfolixir.portfolios.bands",
      "portfolixir.journal.list",
      "portfolixir.merges.list",
      "portfolixir.buckets.list",
      "portfolixir.buckets.get",
      "portfolixir.buckets.create",
      "portfolixir.buckets.update",
      "portfolixir.buckets.delete",
      "portfolixir.views.list",
      "portfolixir.views.get",
      "portfolixir.views.create",
      "portfolixir.views.update",
      "portfolixir.views.delete",
      "portfolixir.views.set_buckets",
      "portfolixir.views.valuation",
      "portfolixir.views.performance",
      "portfolixir.views.benchmark",
      "portfolixir.views.contribution",
      "portfolixir.views.bands",
      // --- S30 T2 begin ---
      "portfolixir.views.movers",
      // --- S30 T2 end ---
      "portfolixir.securities_accounts.set_buckets",
      "portfolixir.cash_accounts.set_buckets",
      "portfolixir.securities_accounts.set_position_buckets",
      "portfolixir.securities_accounts.clear_position_buckets",
      "portfolixir.settings.get_default_view",
      "portfolixir.settings.set_default_view",
      "portfolixir.plans.list",
      "portfolixir.plans.duplicate",
      "portfolixir.plans.activate",
      "portfolixir.plans.rename",
      "portfolixir.plans.delete",
      "portfolixir.snapshots.list",
      "portfolixir.snapshots.create",
      "portfolixir.snapshots.delete",
      "portfolixir.snapshots.comparison",
      "portfolixir.tax_parameters.list",
      "portfolixir.tax_parameters.upsert",
      "portfolixir.tax_profiles.list",
      "portfolixir.tax_profiles.create",
      "portfolixir.tax_profiles.update",
      "portfolixir.tax_profiles.delete",
      "portfolixir.allowance_orders.list",
      "portfolixir.allowance_orders.put",
      "portfolixir.allowance_orders.delete",
      "portfolixir.tax_snapshots.list",
      "portfolixir.tax_snapshots.get",
      "portfolixir.tax_snapshots.create",
      "portfolixir.tax_snapshots.update",
      "portfolixir.tax_snapshots.delete",
      "portfolixir.tax_snapshots.trim_budget",
      // --- Sprint 27 N8 begin ---
      "portfolixir.news.feeds_put",
      "portfolixir.news.feeds_delete",
      "portfolixir.news.sources_put",
      // --- Sprint 27 N8 end ---
      // --- Sprint 27 N7 begin ---
      "portfolixir.news.list",
      "portfolixir.news.get",
      "portfolixir.news.health",
      "portfolixir.news.digest",
      // --- Sprint 27 N7 end ---
      // --- S28 N4 begin ---
      "portfolixir.news.assign",
      // --- S28 N4 end ---
      // --- S28 N7 begin ---
      "portfolixir.news.registry",
      // --- S28 N7 end ---
      // --- S29 C5 begin ---
      "portfolixir.crashes.list",
      "portfolixir.crashes.rankings",
      "portfolixir.crashes.put",
      "portfolixir.crashes.delete",
      "portfolixir.crashes.benchmark_put",
      // --- S29 C5 end ---
      // --- S29 D3 begin ---
      "portfolixir.securities.logo_put",
      "portfolixir.securities.logo_delete",
      "portfolixir.securities.logo_discover",
      // --- S29 D3 end ---
      // --- S29 H6 begin ---
      "portfolixir.chains.list",
      "portfolixir.chains.refresh",
      "portfolixir.securities.cycles",
      // --- S29 H6 end ---
      // --- S31 D2 begin ---
      "portfolixir.dashboards.list",
      "portfolixir.dashboards.get",
      "portfolixir.dashboards.put",
      "portfolixir.dashboards.delete",
      // --- S31 D2 end ---
      // --- S32 T2 begin ---
      "portfolixir.periods.put"
      // --- S32 T2 end ---
    ]);

    const transactionCreate = tools.find((tool) => tool.name === "portfolixir.transactions.create");
    assert.equal(
      transactionCreate?.inputSchema.properties.transaction.properties.quantity.type,
      "string"
    );
    assert.equal(transactionCreate?.inputSchema.properties.transaction.properties.price.type, "string");
    // Cross-currency settlement fields are exposed as Decimal strings (#388, ADR-0015).
    assert.equal(
      transactionCreate?.inputSchema.properties.transaction.properties.security_amount.type,
      "string"
    );
    assert.equal(
      transactionCreate?.inputSchema.properties.transaction.properties.settlement_amount.type,
      "string"
    );
    assert.equal(
      transactionCreate?.inputSchema.properties.transaction.properties.settlement_fx_rate.type,
      "string"
    );
    // The settlement guard (#395) is stated where the agent reads the tool:
    // which figure must agree with which, and which patches re-check it.
    assert.match(transactionCreate?.description ?? "", /settlement_amount \+ fees \+ taxes/);
    assert.match(transactionCreate?.description ?? "", /settlement_amount - fees - taxes/);
    // Without gross_amount the cash booked is SettlementGuard.booked_cash/2's:
    // quantity × price plus fees and taxes on a buy, less them on a sell.
    assert.match(
      transactionCreate?.description ?? "",
      /books quantity × price plus fees and taxes \(less on a sell\) as the account's cash/
    );
    const transactionUpdate = tools.find((tool) => tool.name === "portfolixir.transactions.update");
    assert.match(transactionUpdate?.description ?? "", /re-checks the cross-currency settlement/);
    assert.match(transactionUpdate?.description ?? "", /notes or date on an older booking/);
    // #1214: an update that lost a lock cycle is a retryable 409, named where
    // the agent reads the tool.
    assert.match(transactionUpdate?.description ?? "", /409 with errors\.detail alone and saves nothing: re-read it and retry/);

    const securitiesList = tools.find((tool) => tool.name === "portfolixir.securities.list");
    assert.deepEqual(securitiesList?.inputSchema.properties.holding_status.enum, [
      "held",
      "not_held",
      "all"
    ]);

    const cashAccountCreate = tools.find((tool) => tool.name === "portfolixir.cash_accounts.create");
    assert.deepEqual(
      cashAccountCreate?.inputSchema.properties.cash_account.properties.liquidity_role.enum,
      ["free_cash", "credit_line", "reserve"]
    );

    const cashAccountUpdate = tools.find((tool) => tool.name === "portfolixir.cash_accounts.update");
    assert.deepEqual(
      cashAccountUpdate?.inputSchema.properties.cash_account.properties.liquidity_role.enum,
      ["free_cash", "credit_line", "reserve"]
    );

    const securitiesCreate = tools.find((tool) => tool.name === "portfolixir.securities.create");
    assert.equal(
      securitiesCreate?.inputSchema.properties.security.properties.asset_class.type,
      "string"
    );

    // E25 S6, F20 (decision T-9): a quote an agent writes is manual, so the
    // schema offers `manual` alone and may omit it; a provider source is the
    // sync's to state and is refused before any request (#508's closed set,
    // narrowed).
    const quoteUpsert = tools.find((tool) => tool.name === "portfolixir.quotes.upsert");
    assert.deepEqual(
      quoteUpsert?.inputSchema.properties.quotes.items.properties.source.enum,
      ["manual"]
    );
    assert.deepEqual(quoteUpsert?.inputSchema.properties.quotes.items.required, ["date", "close"]);
    for (const quote of [
      { date: "2026-06-19", close: "100.00", source: "manual" },
      { date: "2026-06-19", close: "100.00" }
    ]) {
      assert.doesNotThrow(() => quoteUpsert?.zodSchema.parse({ security_id: 1, quotes: [quote] }));
    }
    for (const source of ["e2e", "auto", "coingecko", "portfolio_performance"]) {
      assert.throws(() =>
        quoteUpsert?.zodSchema.parse({
          security_id: 1,
          quotes: [{ date: "2026-06-19", close: "100.00", source }]
        })
      );
    }

    assert.doesNotThrow(() =>
      securitiesCreate?.zodSchema.parse({
        security: {
          name: "Synthetic Government Bond",
          currency_code: "EUR",
          asset_class: "government_bond"
        }
      })
    );

    const performance = tools.find((tool) => tool.name === "portfolixir.portfolios.performance");
    assert.match(performance?.description ?? "", /irr/i);

    // #568 (ADR-0034): both performance tools document the money-weighted
    // companions riding the response — invested capital, wealth multiple
    // (null when net invested is not positive) and the period MWR.
    for (const name of ["portfolixir.portfolios.performance", "portfolixir.views.performance"]) {
      const description = tools.find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /invested_capital/);
      assert.match(description, /wealth_multiple/);
      assert.match(description, /mwr/);
      // ADR-0039 C4 (I4): freshness and the computation basis ride every
      // performance payload; the tool descriptions must say so, so the agent
      // reads as_of/stale instead of assuming a just-computed figure.
      assert.match(description, /as_of/);
      assert.match(description, /stale/);
      assert.match(description, /computation_basis/);
      // S40 P2 (#1604): the period's money result rides the payload, so the
      // agent reads it instead of subtracting it.
      assert.match(description, /\bresult\b/);
    }

    // ADR-0034 §2: the agent reads from the tool why a figure is null. irr has
    // none above 1000 (100,000 % a year) although the flows have a rate, as
    // in a window of a few days, and mwr then has none only where the window
    // had a day without money, as computation_basis.gaps says.
    assert.match(
      performance?.description ?? "",
      /null \(no sign change, no convergence, above 1000: 100,000 % a year\)/
    );
    assert.match(
      performance?.description ?? "",
      /mwr, the same rate not annualized: .*above irr's 1000 it is null only if a day held no money/
    );

    // S40 P2 (#1604): the portfolio tool says what result is and that it is
    // the contribution read's totals.result.
    assert.match(
      performance?.description ?? "",
      /result \(end_value - start_value - net_external_flows; contribution's totals\.result\)/
    );

    // ADR-0046 (#572): the two benchmark tools require the benchmark selector
    // and document both comparisons, the excluded flows, the freshness pair,
    // the computation basis and the frictionless assumption.
    for (const name of ["portfolixir.portfolios.benchmark", "portfolixir.views.benchmark"]) {
      const benchmarkTool = tools.find((tool) => tool.name === name);
      const description = benchmarkTool?.description ?? "";
      assert.ok(benchmarkTool?.inputSchema.required.includes("benchmark"), name);
      assert.equal(benchmarkTool?.inputSchema.properties.benchmark.type, "string");
      assert.match(description, /bought_once/);
      assert.match(description, /savings_plan/);
      assert.match(description, /end_value_delta/);
      assert.match(description, /excluded_flows/);
      assert.match(description, /rebase_day/);
      assert.match(description, /benchmark_mwr/);
      assert.match(description, /frictionless/);
      assert.match(description, /as_of/);
      assert.match(description, /stale/);
      assert.match(description, /computation_basis/);
      // Sprint 24 B1 (ADR-0046, amended 2026-11-04): the fees and taxes the
      // real portfolio booked in the window ride beside the gap, never in it.
      assert.match(description, /costs_paid/);
    }

    // ADR-0020: the target read/write tools and the per-plan cash-target tools
    // expose an integer `view` scope and a string cash_target_weight.
    const targetsList = tools.find((tool) => tool.name === "portfolixir.targets.list");
    assert.equal(targetsList?.inputSchema.properties.view.type, "integer");
    const targetsSet = tools.find((tool) => tool.name === "portfolixir.targets.set");
    assert.equal(targetsSet?.inputSchema.properties.view.type, "integer");
    const targetsDelete = tools.find((tool) => tool.name === "portfolixir.targets.delete");
    assert.equal(targetsDelete?.inputSchema.properties.view.type, "integer");

    // #481 fix round: the position-target tool descriptions state the [0,1]
    // string-fraction weight, that per-category/per-level sums are NOT enforced
    // in this slice, and the stale flag so an operating LLM reacts to it.
    const listPositions = tools.find(
      (tool) => tool.name === "portfolixir.targets.list_positions"
    );
    assert.match(listPositions?.description ?? "", /string fraction in \[0, ?1\]/);
    assert.match(listPositions?.description ?? "", /not enforced/i);
    assert.match(listPositions?.description ?? "", /stale/);
    assert.match(targetsSet?.description ?? "", /not enforced/i);

    // UAT polish round: each position row names its security.
    assert.match(listPositions?.description ?? "", /security_name/);
    // Sprint 37 closing act, A (ADR-0040, amendment of 2026-12-05, point 6):
    // with min_drift a row's drift comes with the target it was measured
    // against.
    assert.match(
      listPositions?.description ?? "",
      /kept rows carry drift_weight and drift_target_weight \(that renormalised target\)/
    );
    assert.match(listPositions?.description ?? "", /Without min_drift the rows carry neither/);

    // #481 slice 2a: the allocation reports the EFFECTIVE targets (ADR-0030)
    // including per-position SOLL/drift and the not-yet-held rows, so the
    // slice-1 "explicit category rows" breadcrumb must be gone; the pointer
    // to targets.list_positions stays for the maintenance view.
    const allocation = tools.find((tool) => tool.name === "portfolixir.portfolios.allocation");
    assert.match(allocation?.description ?? "", /targets\.list_positions/);
    assert.match(allocation?.description ?? "", /effective/i);
    assert.match(allocation?.description ?? "", /conflict/);
    assert.match(allocation?.description ?? "", /has_stale/);
    // Sprint 37 A1 (ADR-0040, amendment of 2026-12-05): a category's target
    // has three sources and the row names the one it read; the top-level sum
    // rolls a blank parent up, so no sentence explains a 0% top level.
    assert.match(allocation?.description ?? "", /target_source says which \(positions, own, children; null: no target\)/);
    assert.match(allocation?.description ?? "", /else its own weight, else its children's sum/);
    assert.match(allocation?.description ?? "", /top_level_target_sum is the roots' targets plus the cash target/);
    assert.doesNotMatch(allocation?.description ?? "", /untargeted top level/);
    // Sprint 37 A2 (ADR-0040, amendment of 2026-12-05, points 4 to 6): each
    // drift names the target it was measured against, the cash target is
    // never scaled, and no sentence says every target is renormalised.
    assert.match(allocation?.description ?? "", /drift_target_weight is the target a drift was measured against \(null: none\)/);
    assert.match(allocation?.description ?? "", /target \* \(1 - cash target\) \/ \(sum - cash target\)/);
    assert.match(allocation?.description ?? "", /the cash target is never scaled/);
    // Sprint 37 closing act, A: the formula's two exceptions, as contract
    // entry 37 states them, so the stated arithmetic reproduces every
    // drift_target_weight.
    assert.match(
      allocation?.description ?? "",
      /\(cash target 0 on the currency tree, whose cash is distributed; an unassigned security's position target is compared as stored\)/
    );
    assert.match(
      allocation?.description ?? "",
      /top_level_target_sum is the roots' targets plus the cash target \(not on the currency tree\)/
    );
    // Sprint 37 A3 (ADR-0023, amendment of 2026-12-05): the read says
    // whether a row has a target; without one it has no drift and no hint,
    // and a stored 0 is a target.
    assert.match(
      allocation?.description ?? "",
      /has_target \(rows, cash\) is false without a target: drift_weight and drift_value then null and its positions carry no category-share hint; a stored 0 is a target/
    );
    assert.match(allocation?.description ?? "", /targetless categories drop out/);
    assert.doesNotMatch(allocation?.description ?? "", /targets renormalised to the allocated share/);
    assert.match(allocation?.description ?? "", /not yet held/i);
    assert.doesNotMatch(allocation?.description ?? "", /explicit category rows/);

    const cashTargetGet = tools.find((tool) => tool.name === "portfolixir.portfolios.cash_target");
    assert.equal(cashTargetGet?.inputSchema.properties.view.type, "integer");
    const setCashTarget = tools.find(
      (tool) => tool.name === "portfolixir.portfolios.set_cash_target"
    );
    assert.deepEqual(setCashTarget?.inputSchema.properties.cash_target_weight.type, [
      "string",
      "null"
    ]);
    assert.deepEqual(setCashTarget?.inputSchema.required, ["portfolio_id", "cash_target_weight"]);
    assert.equal(setCashTarget?.inputSchema.properties.view.type, "integer");
  });

  // ADR-0024 modification 1: portfolios are demoted to internal compatibility
  // records. The portfolio tools stay callable (no breaking change in phase 1)
  // but their descriptions must steer agents to buckets/views for grouping.
  it("marks the portfolio list/create tools as deprecated, steering to buckets/views", () => {
    const tools = listTools();

    for (const name of ["portfolixir.portfolios.list", "portfolixir.portfolios.create"]) {
      const tool = tools.find((candidate) => candidate.name === name);
      assert.match(tool?.description ?? "", /deprecated/i, `${name} lacks a deprecation note`);
      assert.match(tool?.description ?? "", /buckets/i, `${name} does not steer to buckets`);
      assert.match(tool?.description ?? "", /views/i, `${name} does not steer to views`);
    }
  });

  // User story (#705):
  // As the LLM agent maintaining this catalog,
  // I want the data-quality sets as a named predicate on securities.list,
  // so that I can work the sets the dashboard counts instead of only being
  // told how many there are.
  //
  // Acceptance criteria:
  // - The tool exposes exactly the predicates the engine defines — since
  //   #717 that includes missing_fx (priced, but no stored rate to the
  //   base currency), since #1068 two_scales (a bond priced on two
  //   scales, either way), and since #1101 implausible_quote (a security
  //   whose quotes contradict its own bookings, held or not since #1414,
  //   with the findings and computation_basis the API's envelope carries).
  // - It forwards the choice to the API rather than filtering client-side.
  // - Its description says that missing_logo holds a stored logo whose file
  //   is gone (#933).
  // - Its description says what "stale" means, so an agent needs no second
  //   call to find out.
  it("exposes the data-quality predicates on securities.list and forwards them", async () => {
    const tools = listTools();
    const securitiesList = tools.find((tool) => tool.name === "portfolixir.securities.list");

    assert.deepEqual(securitiesList?.inputSchema.properties.data_quality.enum, [
      "stale_quote",
      "missing_quote",
      "missing_logo",
      "missing_fx",
      "two_scales",
      "implausible_quote",
      "currency_mismatch",
      "asset_class_outside_set"
    ]);

    // --- S35 L2 begin ---
    // #1494 (N-06): the securities whose stored asset class is none of the
    // classes, a group's key a move stored before the refusal; the API's
    // envelope says what it lists and what to do (note, remedy).
    assert.match(
      securitiesList?.description ?? "",
      /asset_class_outside_set \(stored asset_class not a class\) adds note, remedy/
    );
    const outside = createRecordingClient({ data: [] });
    await callTool(outside.client, "portfolixir.securities.list", { data_quality: "asset_class_outside_set" });
    assert.equal(outside.requests[0].path, "/api/v1/securities?data_quality=asset_class_outside_set");
    // --- S35 L2 end ---

    // --- Sprint 28 Q3 begin ---
    // #1415: the set of securities whose provider stated another currency.
    assert.match(securitiesList?.description ?? "", /currency_mismatch \(the provider's stated currency differs/);
    const mismatch = createRecordingClient({ data: [] });
    await callTool(mismatch.client, "portfolixir.securities.list", { data_quality: "currency_mismatch" });
    assert.equal(mismatch.requests[0].path, "/api/v1/securities?data_quality=currency_mismatch");
    // --- Sprint 28 Q3 end ---

    // The threshold and the stale/missing distinction travel with the tool.
    assert.match(securitiesList?.description ?? "", /7 days/);
    assert.match(securitiesList?.description ?? "", /INCLUDING never-priced/);
    assert.match(securitiesList?.description ?? "", /two_scales \(/);
    // --- S29 D1 begin ---
    // #1414: implausible_quote runs over every security with a priced
    // booking, held or not, each finding saying held; benchmarks out, a
    // retired one only while held, as currency_mismatch.
    assert.match(securitiesList?.description ?? "", /implausible_quote \(held or not: see findings' held;/);
    assert.match(securitiesList?.description ?? "", /both no benchmark, retired if held/);
    // --- S29 D1 end ---
    assert.match(securitiesList?.description ?? "", /findings and computation_basis/);
    // #933: a stored logo whose file is gone is in the missing_logo set.
    assert.match(securitiesList?.description ?? "", /missing_logo \(none and unlocked, or file gone\)/);

    const twoScales = createRecordingClient({ data: [] });
    await callTool(twoScales.client, "portfolixir.securities.list", { data_quality: "two_scales" });
    assert.equal(twoScales.requests[0].path, "/api/v1/securities?data_quality=two_scales");

    const implausible = createRecordingClient({ data: [] });
    await callTool(implausible.client, "portfolixir.securities.list", {
      data_quality: "implausible_quote"
    });
    assert.equal(
      implausible.requests[0].path,
      "/api/v1/securities?data_quality=implausible_quote"
    );

    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.securities.list", {
      data_quality: "stale_quote",
      holding_status: "held"
    });

    assert.equal(
      requests[0].path,
      "/api/v1/securities?holding_status=held&data_quality=stale_quote"
    );
  });

  it("calls the Phoenix API with bearer auth and returns structured content", async () => {
    const { client, requests } = createRecordingClient({
      data: [{ id: 7, name: "Synthetic" }]
    });

    const result = await callTool(client, "portfolixir.securities.list", {
      query: "syn",
      sort: "name",
      direction: "asc",
      holding_status: "held"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/securities?query=syn&sort=name&direction=asc&holding_status=held"
    );
    assert.equal(requests[0].token, "Bearer api-token");
    assert.deepEqual(result.structuredContent, { data: [{ id: 7, name: "Synthetic" }] });
    assert.match(result.content[0].text, /Synthetic/);
  });

  // User story (#1135):
  // As the operator's agent about to duplicate or delete a plan version,
  // I want the tool descriptions to say that position targets go with it,
  // so that I do not take a delete for one that leaves the position rows,
  // or a copy for one that drops them.
  //
  // Acceptance criteria:
  // - portfolixir.plans.duplicate and portfolixir.plans.delete name the
  //   category and the position targets, as Targets.targets_of_plan/1
  //   copies and deletes both; neither says "category targets" alone.
  it("names position targets on the plan duplicate and delete (#1135)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of ["portfolixir.plans.duplicate", "portfolixir.plans.delete"]) {
      assert.match(describe(name), /category and position targets/, name);
      assert.doesNotMatch(describe(name), /its category target(s| weights)/, name);
    }
  });

  // User story (Sprint 37 L1, #1531 and R-136; ADR-0027, note of 2026-12-05):
  // As an agent that lists, copies or deletes a plan version,
  // I want the tool descriptions to say that the cash target is the view's,
  // so that I do not look for it on a version, and do not take a delete for
  // one that leaves the scope actual-only while a cash target still steers.
  //
  // Acceptance criteria:
  // - portfolixir.plans.list promises no cash target on a version.
  // - portfolixir.plans.duplicate says the copy carries no cash target.
  // - portfolixir.plans.delete says the view's cash target stays and keeps
  //   steering, names the call that clears it, and no longer promises
  //   actual-only.
  it("says the cash target is the view's on the plan tools (S37 L1)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.doesNotMatch(describe("portfolixir.plans.list"), /and the cash target weight/);
    assert.match(describe("portfolixir.plans.list"), /no cash target: it is the view's/);
    assert.match(describe("portfolixir.plans.duplicate"), /not the view's cash target/);
    assert.doesNotMatch(describe("portfolixir.plans.duplicate"), /targets and cash target\)/);
    assert.match(describe("portfolixir.plans.delete"), /view's cash target stays and keeps steering/);
    assert.match(describe("portfolixir.plans.delete"), /portfolixir\.portfolios\.set_cash_target/);
    assert.doesNotMatch(describe("portfolixir.plans.delete"), /actual-only/);
  });

  // User story (Sprint 37 closing act, L; ADR-0027, note of 2026-12-05):
  // As an agent that takes a plan id from portfolixir.plans.list,
  // I want the list to say that the row a view's cash target is stored on
  // is no version,
  // so that I do not hand its id to the delete, the copy, the activation
  // or the rename, which answer 404 for it.
  //
  // Acceptance criteria:
  // - portfolixir.plans.list names that row by its null classification_id
  //   and says it is no version.
  // - portfolixir.plans.delete still deletes "one plan version".
  it("says the cash target's row is no version on the plans list (S37 closing act)", () => {
    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.match(describe("portfolixir.plans.list"), /its row \(null classification_id\) is no version/);
    assert.match(describe("portfolixir.plans.delete"), /^Delete one plan version /);
  });

  // User story (ADR-0027):
  // As the operator's agent,
  // I want depot snapshots to take and compare as the plan versions are to
  // copy and put in force, at parity with the API (FR-14, AR-11),
  // so that a restructuring (duplicate the plan, freeze the state, compare
  // later) never needs the screen.
  it("routes snapshot tools to the snapshots API with decimal-string output", async () => {
    const snapshot = { name: "Before restructuring", as_of: "2026-02-15" };

    await assertSent([
      ["everything", "portfolixir.snapshots.create", snapshot, "POST /api/v1/snapshots", snapshot],
      [
        "a view",
        "portfolixir.snapshots.create",
        { ...snapshot, view_id: 5 },
        "POST /api/v1/snapshots",
        { ...snapshot, view_id: 5 }
      ],
      [
        "a portfolio beside a snapshot",
        "portfolixir.snapshots.comparison",
        { portfolio_id: 1, snapshot_id: 3 },
        "GET /api/v1/portfolios/1/snapshots/3/comparison"
      ]
    ]);

    const tools = listTools();
    const comparison = tools.find((tool) => tool.name === "portfolixir.snapshots.comparison");
    assert.ok(comparison?.description.includes("string"));
  });

  it("issues a GET to /trades for portfolixir.trades.list", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        open_lots: [],
        closed_trades: [
          {
            open_date: "2026-01-10",
            close_date: "2026-04-10",
            quantity: "10",
            realized_pnl_abs: "500"
          }
        ],
        orphan_sells: []
      }
    });

    const result = await callTool(client, "portfolixir.trades.list", { security_id: 42 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities/42/trades");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /500/);
  });

  it("issues a GET to /valuation for portfolixir.portfolios.valuation", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        total_value: "2000",
        unvalued_count: 0,
        positions: [{ security_id: 9, market_value: "1000", weight: "0.5", valued: true }]
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.valuation", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/valuation");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /0\.5/);
  });

  // User story (FR-37, issue #665):
  // As the operating LLM agent,
  // I want sparse fieldsets, roll-up-only aggregates and the drift threshold
  // available over MCP exactly as over the API,
  // so that the read-ergonomics win reaches the surface I actually use.
  //
  // Acceptance criteria:
  // - transactions.list / holdings.list forward `fields` as a comma list.
  // - portfolios.valuation / portfolios.allocation forward include_positions;
  //   allocation also forwards min_drift (a Decimal string).
  // - The fields enums mirror the API whitelists.
  it("forwards the FR-37 read-ergonomics params (fields, include_positions, min_drift)", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.transactions.list", {
      fields: ["id", "type", "date", "gross_amount"]
    });
    assert.equal(requests[0].path, "/api/v1/transactions?fields=id%2Ctype%2Cdate%2Cgross_amount");

    await callTool(client, "portfolixir.holdings.list", {
      portfolio_id: 3,
      fields: ["security_id", "quantity", "market_value"]
    });
    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/3/holdings?fields=security_id%2Cquantity%2Cmarket_value"
    );

    await callTool(client, "portfolixir.portfolios.valuation", {
      portfolio_id: 3,
      include_positions: false
    });
    assert.equal(requests[2].path, "/api/v1/portfolios/3/valuation?include_positions=false");

    await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 2,
      include_positions: false,
      min_drift: "0.05"
    });
    assert.equal(
      requests[3].path,
      "/api/v1/portfolios/3/allocation?classification_id=2&include_positions=false&min_drift=0.05"
    );
  });

  // User story (issue #724):
  // As the operating LLM agent,
  // I want the realized-gains roll-up as a tool,
  // so that the figure the operator reads on the Cash-flow facet is the
  // same figure I reason over — FX basis and exclusions included.
  //
  // Acceptance criteria:
  // - cashflow.realized_gains reads GET /api/v1/realized_gains.
  // - The description states the D-1 basis: close-date EUR-hub conversion,
  //   unconvertible sales excluded and named.
  it("serves the realized-gains roll-up with its stated FX basis", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.cashflow.realized_gains", {});
    assert.equal(requests[0].path, "/api/v1/realized_gains");

    const tools = listTools();
    const tool = tools.find((t) => t.name === "portfolixir.cashflow.realized_gains");
    assert.ok(tool, "cashflow.realized_gains tool missing");
    assert.match(tool!.description ?? "", /EUR hub/);
    assert.match(tool!.description ?? "", /excluded/i);
    assert.match(tool!.description ?? "", /close date/i);
  });

  // User story (#1198, Sprint 21 α3; the ADR-0015 amendment's note of
  // 2026-10-31):
  // As the operating LLM agent,
  // I want the realized-gains tool to say that a sale closing a lot booked
  // in another currency reads the base-currency cash its bookings moved, and
  // which field names the path,
  // so that I do not explain its realized_base as a close-date conversion.
  //
  // Acceptance criteria:
  // - The description names the cash moved and realized_base_source, beside
  //   the close-date EUR-hub conversion every other sale keeps.
  it("names the two paths of realized_base on the realized-gains tool", () => {
    const description =
      listTools().find((t) => t.name === "portfolixir.cashflow.realized_gains")?.description ?? "";

    assert.match(description, /cash its bookings moved/);
    assert.match(description, /realized_base_source/);
    assert.match(description, /EUR hub rate of ITS OWN close date/);
  });

  // User story (#984 rescoped, Sprint 17 T1):
  // As the operating LLM agent,
  // I want both tools that serve closed trades to name the annualized return,
  // so that I read the per-trade figure the operator reads, and know a short
  // trade has none by rule rather than by a gap in the data.
  //
  // Acceptance criteria:
  // - cashflow.realized_gains and trades.list name annualized_return, its
  //   reason field, the 365-day threshold, the solver's limit of 1000
  //   (100,000 % a year, above which the reason is no_root), the trade
  //   currency and the payload's computation_basis.
  it("names the annualized return per trade on both trade tools", () => {
    const tools = listTools();

    for (const name of ["portfolixir.cashflow.realized_gains", "portfolixir.trades.list"]) {
      const description = tools.find((t) => t.name === name)?.description ?? "";
      assert.match(description, /annualized_return\b/, name);
      assert.match(description, /annualized_return_reason/, name);
      assert.match(description, /365 days/, name);
      assert.match(description, /no rate up to 1000/, name);
      assert.match(description, /trade currency/, name);
      assert.match(description, /computation_basis/, name);
    }
  });

  // User story (#1198 and #1199, Sprint 21 α1 and α3; the ADR-0015
  // amendment of 2026-10-09):
  // As the operating LLM agent,
  // I want the trade tools to say that a closed trade is in its sell's
  // currency and when it is unavailable, the realized-gains tool to name
  // both exclusion reasons, and the transaction writes to name the
  // third-currency refusal,
  // so that I never sum an unavailable trade and send a currency the ledger
  // takes.
  //
  // Acceptance criteria:
  // - trades.list names the sell's currency_code, the lot's own legs,
  //   unavailable_reason missing_settlement_leg and lots_missing_leg.
  // - cashflow.realized_gains names excluded's by_reason, no_rate and
  //   missing_settlement_leg.
  // - transactions.create names the 422 on currency_code; transactions.update
  //   names security_id among the fields that re-check and the currency.
  // - securities.merge_preview names unavailable_trades.
  it("names a closed trade in one currency, its unavailable state and the third-currency refusal", () => {
    const tools = listTools();
    const describe = (name: string) => tools.find((t) => t.name === name)?.description ?? "";

    const trades = describe("portfolixir.trades.list");
    assert.match(trades, /in its sell's currency_code, each lot entering through its own settlement legs/);
    assert.match(trades, /unavailable_reason is missing_settlement_leg/);
    assert.match(trades, /lots_missing_leg/);

    const gains = describe("portfolixir.cashflow.realized_gains");
    assert.match(gains, /by_reason: no_rate, missing_settlement_leg/);

    assert.match(describe("portfolixir.transactions.create"), /currency_code: the security's or the account's, else 422/);
    const update = describe("portfolixir.transactions.update");
    assert.match(update, /currency_code, security_id, cash_account_id/);
    assert.match(update, /and the trade's currency/);

    assert.match(describe("portfolixir.securities.merge_preview"), /unavailable_trades/);
    // Sprint 28 closing act, QA1: the provider's stated currency is a difference the merge carries.
    assert.match(
      describe("portfolixir.securities.merge_preview"),
      /provider_currency if it differs, carried to a target with none/
    );

    // #1310 (Sprint 22 R5): a third currency is a reason of its own, on the
    // trade and on each lot, and a third-currency sale states no proceeds.
    assert.match(trades, /third_currency/);
    assert.match(trades, /each lot with its reason/);
    assert.match(trades, /a sell's proceeds null too/);
    assert.match(gains, /by_reason: no_rate, missing_settlement_leg, third_currency, other_account_currency, zero_amount/);
    assert.match(trades, /other_account_currency or zero_amount/);
  });

  // User story (#984 rescoped, Sprint 17 T1b; UX-DR25):
  // As the operating LLM agent,
  // I want the realized-gains tool to tell me it names the sells no buy was
  // matched to,
  // so that I never present its totals as covering a delivered-in position's
  // sale.
  //
  // Acceptance criteria:
  // - The description names unmatched_sells, what each entry carries, the
  //   inbound-delivery reason and that they are in no figure.
  it("names the unmatched sells on the realized-gains tool", () => {
    const description =
      listTools().find((t) => t.name === "portfolixir.cashflow.realized_gains")?.description ?? "";

    assert.match(description, /unmatched_sells/);
    assert.match(description, /security, date and quantity/);
    assert.match(description, /inbound delivery opens no lot/);
    assert.match(description, /in no figure/);
  });

  // User story (issue #725):
  // As the operating LLM agent,
  // I want the deposits-and-withdrawals roll-up as a tool,
  // so that the "Ersparnis" figure and its stated difference from
  // invested_capital are readable where I reason.
  it("serves the external-flows roll-up and states the invested-capital difference", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.cashflow.external_flows", {});
    assert.equal(requests[0].path, "/api/v1/external_flows");

    const tools = listTools();
    const tool = tools.find((t) => t.name === "portfolixir.cashflow.external_flows");
    assert.ok(tool, "cashflow.external_flows tool missing");
    assert.match(tool!.description ?? "", /invested_capital/);
    assert.match(tool!.description ?? "", /EUR hub/);
    assert.match(tool!.description ?? "", /excluded/i);
  });

  // User story (issue #726):
  // As the operating LLM agent,
  // I want the fees-and-taxes roll-up as a tool,
  // so that the costs figure carries its legs-not-gross basis where I
  // reason, not in a doc page.
  it("serves the costs roll-up and states the legs-not-gross basis", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.cashflow.costs", {});
    assert.equal(requests[0].path, "/api/v1/costs");

    const tools = listTools();
    const tool = tools.find((t) => t.name === "portfolixir.cashflow.costs");
    assert.ok(tool, "cashflow.costs tool missing");
    assert.match(tool!.description ?? "", /legs/);
    assert.match(tool!.description ?? "", /gross/i);
    assert.match(tool!.description ?? "", /EUR hub/);
    assert.match(tool!.description ?? "", /excluded/i);
  });

  // User story (#1210, Sprint 21 γ4; ADR-0015's amendment of 2026-10-07,
  // identity 2):
  // As the operating LLM agent,
  // I want the costs tool to say that each month carries its own total,
  // so that I read months[m].total instead of adding fees and taxes.
  //
  // Acceptance criteria:
  // - The description names a total per month as well as per year, and the
  //   basis field that states it.
  it("says the costs roll-up carries a total per month (#1210)", () => {
    const tool = listTools().find((t) => t.name === "portfolixir.cashflow.costs");
    assert.ok(tool, "cashflow.costs tool missing");
    assert.match(tool!.description ?? "", /total per month and per year/);
    assert.match(tool!.description ?? "", /computation_basis\.totals/);
  });

  // User story (issue #732, extending FR-37):
  // As the operating LLM agent syncing the catalog,
  // I want `fields` on securities.list too,
  // so that the one list that already had the operator's column picker stops
  // being the one list without the agent's sparse fieldset.
  //
  // Acceptance criteria:
  // - securities.list forwards `fields` as a comma list.
  // - The enum mirrors the API's full-projection whitelist (spot-checked on
  //   full-only fields), and the description states that fields supersedes
  //   projection.
  it("forwards fields on securities.list and documents that it supersedes projection", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.securities.list", {
      fields: ["id", "name", "exchange_code"]
    });
    assert.equal(requests[0].path, "/api/v1/securities?fields=id%2Cname%2Cexchange_code");

    const tools = await listTools(client);
    const list = tools.find((t) => t.name === "portfolixir.securities.list");
    assert.ok(list, "securities.list tool missing");
    const fieldsSchema = (list!.inputSchema as any).properties.fields;
    assert.ok(fieldsSchema, "securities.list has no fields property");
    for (const fullOnly of ["exchange_code", "note", "attributes", "updated_at"]) {
      assert.ok(
        fieldsSchema.items.enum.includes(fullOnly),
        `fields enum misses full-projection field ${fullOnly}`
      );
    }
    assert.match(list!.description ?? "", /supersedes projection/i);
  });

  // User story (issue #667):
  // As the operating LLM agent deciding a trim from the allocation drift,
  // I want tax_context=true on the allocation tool and the activity-aware
  // staleness named in the tax tool descriptions,
  // so that the tax headroom and its freshness are readable where the
  // decision is made.
  //
  // Acceptance criteria:
  // - portfolios.allocation forwards tax_context.
  // - The tax_snapshots.list and trim_budget descriptions name the
  //   staleness object and its activity condition.
  it("forwards tax_context and documents the staleness assessment (#667)", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 2,
      tax_context: true
    });
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/allocation?classification_id=2&tax_context=true"
    );

    const tools = listTools();
    const snapshotList = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.list");
    assert.match(String(snapshotList?.description), /staleness/);
    assert.match(String(snapshotList?.description), /activity_since_count/);

    const trimBudget = tools.find(
      (tool) => tool.name === "portfolixir.tax_snapshots.trim_budget"
    );
    assert.match(String(trimBudget?.description), /staleness/);
    assert.match(String(trimBudget?.description), /activity_since_count/);
  });

  // User story (FR-38, issue #666):
  // As the operating LLM agent on a recurring run,
  // I want ?since= delta reads on transactions.list and securities.list over
  // MCP,
  // so that a sync run transfers only what changed since the last run —
  // pull-only by design (push delivery stays gated at B3.7).
  //
  // Acceptance criteria:
  // - Both list tools forward `since` as a query parameter.
  it("forwards since= for delta reads on transactions.list and securities.list", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.transactions.list", {
      since: "2026-06-01T00:00:00Z"
    });
    assert.equal(requests[0].path, "/api/v1/transactions?since=2026-06-01T00%3A00%3A00Z");

    await callTool(client, "portfolixir.securities.list", {
      since: "2026-06-01T00:00:00Z"
    });
    assert.equal(requests[1].path, "/api/v1/securities?since=2026-06-01T00%3A00%3A00Z");
  });

  // User story (issue #831, Sprint 14 D2):
  // As the operating LLM agent reading the research log and the calendar,
  // I want the re-import guarantee stated in the descriptions of the reads it
  // protects,
  // so that I stop re-asking whether a Portfolio Performance re-import wipes
  // them — the answer arrives where I read, not on a page I never open.
  //
  // Acceptance criteria:
  // - Every research-log read (notes.list, notes.unreviewed,
  //   notes.uncorroborated, notes.expiring) and every security-events read
  //   (events.list, events.upcoming, events.unconfirmed, events.stale) states
  //   that a Portfolio Performance re-import does not destroy the research
  //   log or the security events.
  it("states the re-import guarantee on every research-log and events read", () => {
    const tools = listTools();

    for (const name of [
      "portfolixir.notes.list",
      "portfolixir.notes.unreviewed",
      "portfolixir.notes.uncorroborated",
      "portfolixir.notes.expiring",
      "portfolixir.events.list",
      "portfolixir.events.upcoming",
      "portfolixir.events.unconfirmed",
      "portfolixir.events.stale"
    ]) {
      const description = String(tools.find((tool) => tool.name === name)?.description);

      assert.match(
        description,
        /A Portfolio Performance re-import does not destroy the research log or the security events/,
        name
      );
    }
  });

  // User story (FR-38, issue #830, Sprint 14 D-5):
  // As the operating LLM agent on a scheduled run,
  // I want since= on the other row-collection reads I poll — a security's
  // research log and events, the category and position target reads —
  // so that every read of the family is a delta read, not a full re-read.
  //
  // Acceptance criteria:
  // - notes.list, events.list, targets.list and targets.list_positions expose
  //   since as a string and forward it as a query parameter.
  // - The time-derived queues (notes.unreviewed/expiring/uncorroborated,
  //   events.upcoming/stale/unconfirmed) and the derived projections do NOT
  //   expose since: their membership moves with time or a basis, not a row.
  it("forwards since= on the row-collection reads of #830 and keeps it off the queues", async () => {
    const { client, requests } = createRecordingClient({ data: {} });
    const since = "2026-06-01T00:00:00Z";
    const encoded = "since=2026-06-01T00%3A00%3A00Z";

    await callTool(client, "portfolixir.notes.list", { security_id: 7, since });
    await callTool(client, "portfolixir.events.list", { security_id: 7, since });
    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3, since });
    await callTool(client, "portfolixir.targets.list_positions", { portfolio_id: 3, since });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        `/api/v1/securities/7/notes?${encoded}`,
        `/api/v1/securities/7/events?${encoded}`,
        `/api/v1/portfolios/3/targets?${encoded}`,
        `/api/v1/portfolios/3/position_targets?${encoded}`
      ]
    );

    const tools = listTools();
    const byName = (name: string) => tools.find((tool) => tool.name === name) as any;

    for (const name of [
      "portfolixir.notes.list",
      "portfolixir.events.list",
      "portfolixir.targets.list",
      "portfolixir.targets.list_positions"
    ]) {
      assert.equal(byName(name).inputSchema.properties.since?.type, "string", name);
      assert.match(String(byName(name).description), /since/, name);
    }

    for (const name of [
      "portfolixir.notes.unreviewed",
      "portfolixir.notes.expiring",
      "portfolixir.notes.uncorroborated",
      "portfolixir.events.upcoming",
      "portfolixir.events.stale",
      "portfolixir.events.unconfirmed",
      "portfolixir.portfolios.valuation",
      "portfolixir.portfolios.allocation",
      "portfolixir.portfolios.performance",
      "portfolixir.portfolios.risk"
    ]) {
      const tool = byName(name);
      assert.ok(tool, name);
      assert.equal(tool.inputSchema.properties?.since, undefined, name);
    }
  });

  // User story (Sprint 24 J2, I16; decision D-4):
  // As the agent reading the audit journal,
  // I want journal.list to take since= as the family's paged delta,
  // so that a walk from any date reaches every entry once, past the newest
  // 1000 a plain read stops at.
  //
  // Acceptance criteria:
  // - journal.list exposes since as a string (a date, an instant or the
  //   answered cursor) and forwards it with the other filters.
  // - Its description says the delta is oldest first, pages by as_of with
  //   has_more, and that the top-level as_of is the cursor, not meta.as_of.
  // - Closing act (J2, the agent's lens): it states the siblings' in-flight
  //   rule, in their words: an as_of with no ~id means poll later, a write
  //   is in flight, and a later read may re-deliver an entry, never skip one.
  it("forwards since= on journal.list and describes its paged delta", async () => {
    const { client, requests } = createRecordingClient({ data: [] });
    const cursor = "2026-10-28T09:15:02.250000Z~48";

    await callTool(client, "portfolixir.journal.list", { since: cursor, operation: "delete" });

    assert.equal(
      requests[0].path,
      "/api/v1/journal?operation=delete&since=2026-10-28T09%3A15%3A02.250000Z%7E48"
    );

    const journal = listTools().find((tool) => tool.name === "portfolixir.journal.list") as any;
    assert.equal(journal.inputSchema.properties.since?.type, "string");
    assert.match(String(journal.inputSchema.properties.since?.description), /cursor/);
    assert.match(journal.description, /oldest first/);
    assert.match(journal.description, /has_more/);
    assert.match(journal.description, /page by as_of/);
    assert.match(journal.description, /top-level as_of is the cursor, not meta\.as_of/);
    assert.match(journal.description, /with no ~id, poll later: a write is in flight/);
    assert.match(journal.description, /A later read may re-deliver an entry, never skip one/);
  });

  // User story (Sprint 7 closing act, #414 parity gap):
  // As the operating LLM agent,
  // I want the per-booking running balance of a cash account that the
  // Transactions page shows,
  // so that I can audit a statement over MCP without re-deriving the fold
  // myself from the bookings.
  //
  // Acceptance criteria:
  // - transactions.list accepts running_balance_for and forwards it.
  // - The tool description states the two properties an agent gets wrong
  //   otherwise: the whole-history fold, and null on untouched rows.
  it("forwards running_balance_for on transactions.list", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.transactions.list", {
      from: "2026-02-01",
      running_balance_for: 7
    });
    assert.equal(requests[0].path, "/api/v1/transactions?from=2026-02-01&running_balance_for=7");

    const listTool = listTools().find((tool) => tool.name === "portfolixir.transactions.list");
    assert.match(String(listTool?.description), /whole history/i);
    assert.match(String(listTool?.description), /null/i);
  });

  it("issues a GET to /holdings/by_security for portfolixir.holdings.by_security", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        currency: "EUR",
        as_of: "2026-06-14",
        note: "converted to the EUR hub",
        holdings: [{ security_id: 9, quantity: "10", market_value: "1000", valued: true }]
      }
    });

    const result = await callTool(client, "portfolixir.holdings.by_security", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/holdings/by_security");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /1000/);
  });

  // User story (#406):
  // As the operating LLM agent,
  // I want the holdings/valuation tools to teach me the honest unvalued
  // states (no_price vs missing_fx with the native price kept visible),
  // so that I can tell an import gap from a missing exchange rate instead of
  // reporting "no price at all" for a priced position.
  it("passes the unvalued_reason fields through and documents them", async () => {
    const { client } = createRecordingClient({
      data: {
        currency: "EUR",
        as_of: "2026-06-14",
        note: "unvalued_reason says which",
        holdings: [
          {
            security_id: 9,
            quantity: "5",
            market_value: null,
            valued: false,
            latest_price: "120",
            price_currency: "USD",
            price_source: "quote",
            unvalued_reason: "missing_fx"
          }
        ]
      }
    });

    const result = await callTool(client, "portfolixir.holdings.by_security", {});
    assert.match(result.content[0].text, /missing_fx/);
    assert.match(result.content[0].text, /120/);

    const bySecurity = listTools().find((tool) => tool.name === "portfolixir.holdings.by_security");
    assert.match(bySecurity?.description ?? "", /unvalued_reason/);
    assert.match(bySecurity?.description ?? "", /missing_fx/);

    const valuation = listTools().find((tool) => tool.name === "portfolixir.portfolios.valuation");
    assert.match(valuation?.description ?? "", /unvalued_reason/);

    const viewValuation = listTools().find((tool) => tool.name === "portfolixir.views.valuation");
    assert.match(viewValuation?.description ?? "", /unvalued_reason/);
  });

  // User story (#570):
  // As the operating LLM agent,
  // I want the negative-holdings data-quality report as a tool,
  // so that import debris from unmodeled corporate actions is visible to
  // automation the same way the Wealth page reports it.
  it("issues a GET to /holdings/negative for portfolixir.holdings.negative", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-08-01",
        note: "negative holdings are import debris",
        rows: [
          {
            portfolio_id: 1,
            securities_account_id: 4,
            depot_name: "Main Depot",
            security_id: 9,
            security_name: "Doomed Co.",
            isin: null,
            quantity: "-400",
            total_quantity: "-350"
          }
        ],
        totals: [{ security_id: 9, security_name: "Doomed Co.", total_quantity: "-350" }]
      }
    });

    const result = await callTool(client, "portfolixir.holdings.negative", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/holdings/negative");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /-400/);
    assert.match(result.content[0].text, /Doomed Co./);
  });

  // User story (#1292):
  // As the operating LLM agent,
  // I want the stored split events that miss a positioned portfolio as a
  // read-only tool,
  // so that a portfolio whose lots a split scales while its holding stays
  // unscaled is visible to me, with the remedy the API states.
  //
  // Acceptance criteria:
  // - portfolixir.splits.incomplete is a read-only GET of
  //   /api/v1/splits/incomplete, takes no argument, and passes the rows,
  //   Decimal strings included, through unchanged.
  it("issues a GET to /splits/incomplete for portfolixir.splits.incomplete", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-11-01",
        note: "split events missing a portfolio",
        remedy: "Book the same split again through the split flow",
        rows: [
          {
            security_id: 9,
            security_name: "Split Gap Co",
            isin: null,
            date: "2026-02-02",
            ratio_numerator: 2,
            ratio_denominator: 1,
            booked_portfolio_ids: [1],
            transaction_ids: [41],
            missing_portfolios: [{ portfolio_id: 2, portfolio_name: "Portfolio B", quantity_before: "7.5" }]
          }
        ]
      }
    });

    const result = await callTool(client, "portfolixir.splits.incomplete", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/splits/incomplete");
    assert.match(result.content[0].text, /"quantity_before":\s*"7\.5"/);

    const definition = listTools().find((tool) => tool.name === "portfolixir.splits.incomplete");
    assert.equal(definition?.annotations?.readOnlyHint, true);
  });

  // User story (#1290):
  // As the operating LLM agent,
  // I want the stored cross-currency trades with a settlement rate and
  // neither amount as a read-only tool,
  // so that T-19's rows reach me without a console, with the remedy the API
  // states.
  //
  // Acceptance criteria:
  // - portfolixir.transactions.rate_only is a read-only GET of
  //   /api/v1/transactions/rate_only, takes no argument, and passes the rows,
  //   Decimal strings included, through unchanged.
  it("issues a GET to /transactions/rate_only for portfolixir.transactions.rate_only", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-11-01",
        note: "trades with a settlement rate and neither amount",
        remedy: "Record the cash the broker settled as the trade's gross_amount",
        rows: [{ id: 41, booked_cash: "2004.9", expected_cash: "2004.908", difference: "-0.008" }]
      }
    });

    const result = await callTool(client, "portfolixir.transactions.rate_only", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/transactions/rate_only");
    assert.match(result.content[0].text, /"difference":\s*"-0\.008"/);

    const definition = listTools().find((tool) => tool.name === "portfolixir.transactions.rate_only");
    assert.equal(definition?.annotations?.readOnlyHint, true);
  });

  // --- S33 L1 begin ---
  // User story (#1490, N-02):
  // As the operating LLM agent,
  // I want the stored cash transfers between accounts of two currencies as a
  // read-only tool,
  // so that a transfer that moved one amount in two currencies reaches me
  // with the remedy the API states, and the operator corrects it.
  //
  // Acceptance criteria:
  // - portfolixir.transactions.cross_currency_transfer is a read-only GET of
  //   /api/v1/transactions/cross_currency_transfer, takes no argument, and
  //   passes the rows, Decimal strings included, through unchanged.
  it("issues a GET to /transactions/cross_currency_transfer for portfolixir.transactions.cross_currency_transfer", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-12-03",
        note: "cash transfers between accounts of two currencies",
        remedy: "Delete the transfer and record what happened",
        rows: [
          {
            id: 43,
            gross_amount: "100",
            cash_account_currency_code: "USD",
            counter_cash_account_currency_code: "EUR"
          }
        ]
      }
    });

    const result = await callTool(client, "portfolixir.transactions.cross_currency_transfer", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/transactions/cross_currency_transfer");
    assert.match(result.content[0].text, /"gross_amount":\s*"100"/);

    const definition = listTools().find(
      (tool) => tool.name === "portfolixir.transactions.cross_currency_transfer"
    );
    assert.equal(definition?.annotations?.readOnlyHint, true);
  });
  // --- S33 L1 end ---

  // --- S33 D4 begin ---
  // User story (#1509, R-002; ADR-0004's amendment of 2026-12-03, point 2):
  // As the operating LLM agent,
  // I want every booking dated after today as a read-only tool,
  // so that I know why a balance or a holding does not show a booking yet,
  // and can tell a value-dated booking from a mistyped date.
  //
  // Acceptance criteria:
  // - portfolixir.transactions.dated_ahead is a read-only GET of
  //   /api/v1/transactions/dated_ahead, takes no argument, and passes the
  //   rows, Decimal strings included, through unchanged.
  it("issues a GET to /transactions/dated_ahead for portfolixir.transactions.dated_ahead", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-12-03",
        time_zone: "UTC",
        note: "Each counts from its date",
        remedy: "Correct a mistyped date",
        rows: [{ id: 51, type: "deposit", date: "2026-12-08", days_ahead: 5, gross_amount: "500" }]
      }
    });

    const result = await callTool(client, "portfolixir.transactions.dated_ahead", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/transactions/dated_ahead");
    assert.match(result.content[0].text, /"gross_amount":\s*"500"/);

    const definition = listTools().find(
      (tool) => tool.name === "portfolixir.transactions.dated_ahead"
    );
    assert.equal(definition?.annotations?.readOnlyHint, true);
  });
  // --- S33 D4 end ---

  // User story (#1371; ADR-0053, amendment of 2026-11-02):
  // As the operating LLM agent,
  // I want the stored buys and sells whose cash misses quantity × price ±
  // fees and taxes as a read-only tool,
  // so that a booking whose cash balance and lot read two costs reaches me
  // with the remedy the API states.
  //
  // Acceptance criteria:
  // - portfolixir.transactions.cash_mismatch is a read-only GET of
  //   /api/v1/transactions/cash_mismatch, takes no argument, and passes the
  //   rows, Decimal strings included, through unchanged.
  it("issues a GET to /transactions/cash_mismatch for portfolixir.transactions.cash_mismatch", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        as_of: "2026-11-02",
        note: "buys and sells whose cash misses quantity × price",
        remedy: "State the cash in the booking form (Edit) or as gross_amount",
        tolerance_rule: "Both sides rounded to two places",
        rows: [{ id: 42, stored_cash: "806", derived_cash: "816", difference: "-10", tolerance: "0.06" }]
      }
    });

    const result = await callTool(client, "portfolixir.transactions.cash_mismatch", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/transactions/cash_mismatch");
    assert.match(result.content[0].text, /"difference":\s*"-10"/);

    const definition = listTools().find((tool) => tool.name === "portfolixir.transactions.cash_mismatch");
    assert.equal(definition?.annotations?.readOnlyHint, true);
  });

  // User story (#1371; ADR-0053, amendment of 2026-11-02):
  // As the operating LLM agent correcting an imported trade,
  // I want the update tool to say that a change of its figures states its
  // cash,
  // so that a 422 on gross_amount does not surprise me.
  it("says on portfolixir.transactions.update that a figure edit states the cash", () => {
    const update = listTools().find((tool) => tool.name === "portfolixir.transactions.update");
    assert.match(update?.description ?? "", /must state gross_amount, agreeing with quantity × price ± fees\/taxes within 0\.01 \+ an unchanged price's rounding/);
    // #1493 (N-05): a settlement amount exempts a cross-currency trade only.
    assert.match(update?.description ?? "", /On a trade with gross_amount, no cross-currency settlement_amount, a patch/);
  });

  // User story (ADR-0015):
  // As the operating LLM agent moving a trade to a depot whose cash account is
  // in another currency,
  // I want the update tool to say that it restates the stored amounts,
  // so that I send them with the first patch.
  it("says on portfolixir.transactions.update that a move to another currency restates the amounts", () => {
    const update = listTools().find((tool) => tool.name === "portfolixir.transactions.update");
    assert.match(update?.description ?? "", /A patch onto an account in another currency restates its amounts \(else 422\)/);
  });

  // User story:
  // As the operating LLM agent holding an external broker position list,
  // I want a read-only reconcile tool whose description steers me toward
  // booking the missing transaction of the correct kind (ADR-0029 6, FR-35),
  // so that the fix-it hammer lands at the moment of temptation instead of a
  // balance snapshot or unpriced delivery distorting the cost basis.
  it("exposes portfolixir.holdings.reconcile with a strict schema and steering description", () => {
    const reconcile = listTools().find((tool) => tool.name === "portfolixir.holdings.reconcile");

    assert.ok(reconcile);
    assert.equal(reconcile?.inputSchema.additionalProperties, false);
    assert.deepEqual(reconcile?.inputSchema.required, ["rows"]);

    const rows = reconcile?.inputSchema.properties.rows;
    assert.equal(rows.type, "array");
    assert.equal(rows.minItems, 1);
    assert.equal(rows.maxItems, 10000);
    assert.equal(rows.items.additionalProperties, false);
    assert.deepEqual(rows.items.required, ["identifier", "quantity"]);
    assert.equal(rows.items.properties.identifier.type, "string");
    assert.equal(rows.items.properties.quantity.type, "string");
    assert.equal(rows.items.properties.currency.type, "string");
    assert.equal(rows.items.properties.security_id.type, "integer");
    assert.equal(reconcile?.inputSchema.properties.portfolio_id.type, "integer");
    assert.equal(reconcile?.inputSchema.properties.view.type, "integer");

    // FR-35: the steering must live in the description the agent reads at the
    // moment of temptation.
    const description = reconcile?.description ?? "";
    assert.match(description, /read-only/i);
    assert.match(description, /booking the missing transaction of the correct kind/);
    assert.match(description, /balance snapshots/);
    assert.match(description, /unpriced/);
    assert.match(description, /last resorts/);
    assert.match(description, /distort/);
    assert.match(description, /confirm/i);
  });

  it("routes portfolixir.holdings.reconcile to POST /holdings/reconcile with the rows body", async () => {
    const { client, requests } = createRecordingClient({
      data: { guidance: "resolve a difference by booking", matched: [], unmatched: [] }
    });

    await callTool(client, "portfolixir.holdings.reconcile", {
      rows: [
        { identifier: "DE0007100000", quantity: "12.5" },
        { identifier: "BTC", quantity: "0.25", currency: "EUR", security_id: 4 }
      ],
      portfolio_id: 3
    });

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/holdings/reconcile");
    assert.deepEqual(requests[0].body, {
      rows: [
        { identifier: "DE0007100000", quantity: "12.5" },
        { identifier: "BTC", quantity: "0.25", currency: "EUR", security_id: 4 }
      ],
      portfolio_id: 3
    });
  });

  it("rejects a comma-decimal reconcile quantity before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await assert.rejects(
      callTool(client, "portfolixir.holdings.reconcile", {
        rows: [{ identifier: "DE0007100000", quantity: "12,5" }]
      })
    );

    await assert.rejects(callTool(client, "portfolixir.holdings.reconcile", { rows: [] }));

    assert.equal(requests.length, 0);
  });

  // DoS hardening (ADR-0029 §6): the external list is user-supplied content, so
  // the row count is capped before any API request.
  it("rejects more than 10,000 reconcile rows before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    const rows = Array.from({ length: 10001 }, () => ({
      identifier: "DE0007100000",
      quantity: "1"
    }));

    await assert.rejects(callTool(client, "portfolixir.holdings.reconcile", { rows }));

    assert.equal(requests.length, 0);
  });

  it("issues a GET to /income for portfolixir.portfolios.income", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        base_currency: "EUR",
        annual: [{ year: 2025, dividends_total: "200", interest_total: "15", total: "215" }],
        positions: [{ security_id: 9, gross: "200", tax: "30", net: "170" }],
        transactions: []
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.income", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/income");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /170/);
  });

  // User story (security review 2026-10-12, K07):
  // As the agent reading the income report,
  // I want its description to say how a payment with no rate path to the
  // base currency is treated,
  // so that I never read a total as converted when part of it could not be.
  //
  // Acceptance criteria:
  // - The description says such a payment is excluded from every total and
  //   named in excluded, and names computation_basis.
  it("states that the income report excludes and names a payment with no rate", () => {
    const description =
      listTools().find((tool) => tool.name === "portfolixir.portfolios.income")?.description ?? "";
    assert.match(description, /on or before/);
    assert.match(description, /excluded from every total/);
    assert.match(description, /excluded \(count, currencies/);
    assert.match(description, /computation_basis/);
    // #1274, #1293: a position row per payment currency, native and
    // converted; a year of excluded payments keeps its row and its count.
    assert.match(description, /a row per security and payment currency/);
    assert.match(description, /excluded_count/);
  });

  it("issues a POST to /exchange_rates/sync for portfolixir.exchange_rates.sync", async () => {
    const { client, requests } = createRecordingClient({
      data: { provider: "ecb", status: "ok", upserted: 25 }
    });

    const result = await callTool(client, "portfolixir.exchange_rates.sync", {});

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/exchange_rates/sync");
    assert.deepEqual(requests[0].body, {});
    assert.match(result.content[0].text, /ecb/);
  });

  // E25 S6, G27 under decision T-9: the journaled release of manual quotes;
  // its control on the security page landed in Sprint 17 (V2).
  it("releases a security's manual quotes of a range through the API", async () => {
    const { client, requests } = createRecordingClient({
      data: { security_id: 42, from: "2026-02-01", to: "2026-02-28", released: ["2026-02-02"] }
    });

    const result = await callTool(client, "portfolixir.quotes.release", {
      security_id: 42,
      from: "2026-02-01",
      to: "2026-02-28"
    });

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/securities/42/quotes/release");
    assert.deepEqual(requests[0].body, { from: "2026-02-01", to: "2026-02-28" });
    assert.match(result.content[0].text, /2026-02-02/);

    const release = listTools().find((tool) => tool.name === "portfolixir.quotes.release");
    assert.deepEqual(release?.inputSchema.required, ["security_id", "from", "to"]);
    assert.match(release?.description ?? "", /journal/i);
    // Sprint 17 V2: the operator's control has landed; the tool says where.
    assert.match(release?.description ?? "", /Quotes tab/);
    assert.doesNotMatch(release?.description ?? "", /lands no later than/);
    assert.throws(() => release?.zodSchema.parse({ security_id: 42, from: "2026-02-01" }));

    const upsert = listTools().find((tool) => tool.name === "portfolixir.quotes.upsert");
    assert.match(upsert?.description ?? "", /stored as manual/);
    assert.match(upsert?.description ?? "", /replaced/);
  });

  // User story:
  // As the agent asked to release a security's pinned closes,
  // I want a read that says which stored quotes are manual over the whole
  // history, in which stretches, how many a range holds and whether the sync
  // can refill a released day,
  // so that I release the range the operator means (Sprint 17 V2, T-9; the
  // read the Quotes tab's "Release…" stands on, under the two-way rule).
  //
  // Acceptance criteria:
  // - portfolixir.quotes.manual routes to GET
  //   /api/v1/securities/:security_id/quotes/manual with from, to and limit.
  // - It is read-only, and its description names the stretches, the range
  //   count, sync_adapter and the release it prepares.
  // - The release's description points at it.
  it("reads a security's manual quotes through the API", async () => {
    const { client, requests } = createRecordingClient({
      data: { security_id: 42, count: 7, stretches: [] },
      meta: { limit: 100 }
    });

    await callTool(client, "portfolixir.quotes.manual", { security_id: 42 });
    await callTool(client, "portfolixir.quotes.manual", {
      security_id: 42,
      from: "2026-06-30",
      to: "2026-09-16",
      limit: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities/42/quotes/manual");
    assert.equal(
      requests[1].path,
      "/api/v1/securities/42/quotes/manual?from=2026-06-30&to=2026-09-16&limit=5"
    );

    const tool = listTools().find((entry) => entry.name === "portfolixir.quotes.manual");
    assert.equal(tool?.annotations.readOnlyHint, true);
    assert.deepEqual(tool?.inputSchema.required, ["security_id"]);
    assert.match(tool?.description ?? "", /stretch/);
    assert.match(tool?.description ?? "", /sync_adapter/);
    assert.match(tool?.description ?? "", /range/);
    assert.match(tool?.description ?? "", /portfolixir\.quotes\.release/);
    assert.throws(() => tool?.zodSchema.parse({ security_id: 42, limit: 0 }));

    const release = listTools().find((entry) => entry.name === "portfolixir.quotes.release");
    assert.match(release?.description ?? "", /portfolixir\.quotes\.manual/);
  });

  // E25 S6, G06: a delta read's as_of lies no later than the oldest write
  // still in flight, and the tools say so where the agent reads them: the
  // next read may re-deliver a row, never skip one.
  it("states that a delta read's as_of may re-deliver a row but never skips one", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.securities.list",
      "portfolixir.transactions.list",
      "portfolixir.notes.list",
      "portfolixir.events.list",
      "portfolixir.targets.list",
      "portfolixir.targets.list_positions",
      // Closing act (J2, the agent's lens): the journal's paged delta too.
      "portfolixir.journal.list"
    ]) {
      assert.match(description(name), /never skips? one/, name);
    }
  });

  // K17: a capped delta read is a page. The tools say that a full page
  // carries has_more and a cursor as_of, and that the reads echo limit and
  // truncated, so a full page is never taken for the whole answer.
  it("states that a capped delta read pages with has_more and echoes limit and truncated", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.securities.list",
      "portfolixir.transactions.list",
      "portfolixir.notes.list",
      "portfolixir.events.list"
    ]) {
      assert.match(description(name), /has_more=true/, name);
      // One wording for the cursor, as the docs and the delta note say it.
      assert.match(description(name), /a cursor at the page's last (row|entry)/, name);
      assert.doesNotMatch(description(name), /cursor past/, name);
      assert.match(description(name), /truncated/, name);
      // A page held at the in-flight bound: no ~id, poll again later.
      assert.match(description(name), /no ~id/, name);
      assert.match(description(name), /poll later/, name);
      // A cursor belongs to the read that answered it, and a delta read
      // pages by it alone.
      assert.match(description(name), /this read's next since/, name);
      assert.match(description(name), /page by as_of/, name);
    }

    for (const name of [
      "portfolixir.securities.list",
      "portfolixir.transactions.list",
      "portfolixir.events.list"
    ]) {
      assert.match(description(name), /with since, page by as_of, never offset/, name);
    }

    // A delta read's page of the log holds the oldest entries after since.
    assert.match(description("portfolixir.notes.list"), /in a delta read, the oldest after since/);
    const notesLimit = listTools().find((tool) => tool.name === "portfolixir.notes.list")
      ?.inputSchema.properties?.limit as { description?: string } | undefined;
    assert.match(notesLimit?.description ?? "", /in a delta read, the oldest after since/);

    const rules = description("portfolixir.policy_rules.list");
    assert.match(rules, /paged as in portfolixir\.securities\.list/);
    assert.match(rules, /the top-level as_of is the cursor, not data\.as_of/);
    assert.match(rules, /truncated/);
  });

  // #1254 (Sprint 22, A1): every other capped list read echoes its limit and
  // truncated too, and its tool says so where it describes the read's shape,
  // so an agent never takes a capped answer for the whole one.
  it("names limit and truncated on every capped list read outside the delta reads", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.journal.list",
      "portfolixir.merges.list",
      "portfolixir.exchange_rates.list",
      "portfolixir.quotes.list",
      "portfolixir.quotes.manual",
      "portfolixir.snapshots.list",
      "portfolixir.cashflow.realized_gains",
      "portfolixir.cashflow.external_flows",
      "portfolixir.cashflow.costs",
      "portfolixir.sales.hindsight",
      "portfolixir.predictions.list",
      "portfolixir.notes.unreviewed",
      "portfolixir.notes.uncorroborated",
      "portfolixir.notes.expiring",
      "portfolixir.events.upcoming",
      "portfolixir.events.unconfirmed",
      "portfolixir.events.stale"
    ]) {
      assert.match(description(name), /\blimit\b/, name);
      assert.match(description(name), /\btruncated\b/, name);
    }
  });

  // E25 S6, F43: a delete removes its children through their journaled
  // writers first, one entry per row, and the tools say what goes with it.
  it("states the per-row journaled children of the classification, category, plan and view deletes", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.classifications.delete",
      "portfolixir.classifications.categories.delete",
      "portfolixir.plans.delete",
      "portfolixir.views.delete"
    ]) {
      assert.match(description(name), /journaled as its own delete|journaled one delete each/);
    }

    assert.match(description("portfolixir.classifications.delete"), /assignments/);
    assert.match(description("portfolixir.views.delete"), /snapshots/);
  });

  // User story (Sprint 25 X1, #894; plan D-4):
  // As the operating LLM agent about to run a cascading delete,
  // I want each of the three cascading delete tools to take dry_run and say
  // what it answers,
  // so that I can tell the operator what goes before anything goes.
  //
  // Acceptance criteria:
  // - The classification, category and view delete tools' schemas carry an
  //   optional boolean dry_run, and their descriptions name it, that it
  //   deletes nothing, that it answers would_remove per kind with the count
  //   and the ids, or the refusal the delete would answer.
  // - dry_run true is sent as dry_run=true on the DELETE; without it the
  //   DELETE is sent as before; a dry_run that is not a boolean is refused
  //   before any request.
  const dryRunDeletes: Array<[string, Record<string, unknown>, string]> = [
    ["portfolixir.classifications.delete", { id: 4 }, "/api/v1/classifications/4"],
    [
      "portfolixir.classifications.categories.delete",
      { classification_id: 3, id: 5 },
      "/api/v1/classifications/3/categories/5"
    ],
    ["portfolixir.views.delete", { id: 2 }, "/api/v1/views/2"]
  ];

  it("names dry_run on the three cascading delete tools", () => {
    for (const [name] of dryRunDeletes) {
      const tool = listTools().find((entry) => entry.name === name);
      const description = tool?.description ?? "";

      assert.deepEqual(tool?.inputSchema.properties?.dry_run, { type: "boolean" }, name);
      assert.ok(!tool?.inputSchema.required?.includes("dry_run"), name);
      assert.match(description, /dry_run true deletes nothing/, name);
      assert.match(description, /would_remove/, name);
      assert.match(description, /count and ids/, name);
      assert.match(description, /refusal/, name);
    }
  });

  it("sends dry_run=true on the three cascading deletes", async () => {
    for (const [name, args, path] of dryRunDeletes) {
      const { client, requests } = createRecordingClient({ data: { dry_run: true, would_remove: {} } });

      await callTool(client, name, { ...args, dry_run: true });
      await callTool(client, name, args);

      assert.equal(requests[0].method, "DELETE", name);
      assert.equal(requests[0].path, `${path}?dry_run=true`, name);
      assert.equal(requests[1].method, "DELETE", name);
      assert.equal(requests[1].path, path, name);

      await assert.rejects(callTool(client, name, { ...args, dry_run: "yes" }), name);
      assert.equal(requests.length, 2, name);
    }
  });

  // User story (Sprint 25 closing act, X1, #894):
  // As the operating LLM agent asking a cascading delete what it would remove,
  // I want a misspelled dry_run refused before any request,
  // so that a typo in the question never runs the real delete.
  //
  // Acceptance criteria:
  // - dryRun, dry-run and dryrun (each true) are refused by the three delete
  //   tools, naming the key, and no request is sent.
  it("refuses a misspelled dry_run on the three cascading deletes before any request", async () => {
    for (const [name, args] of dryRunDeletes) {
      const { client, requests } = createRecordingClient({ data: { deleted: true } });

      for (const key of ["dryRun", "dry-run", "dryrun"]) {
        await assert.rejects(callTool(client, name, { ...args, [key]: true }), new RegExp(key), `${name} ${key}`);
      }

      assert.equal(requests.length, 0, name);
    }
  });

  // E25 S6, F45 and T-10: view-definition writes are journaled with the sets
  // before and after, and a bucket delete rewrites every owner through its
  // journaled writer, an emptied override staying explicit-empty.
  it("states the journaled view writes and the bucket delete's explicit-empty rule", () => {
    const description = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    for (const name of ["portfolixir.views.update", "portfolixir.views.set_buckets"]) {
      assert.match(description(name), /journaled/i);
      assert.match(description(name), /before and after/);
    }

    assert.match(description("portfolixir.views.delete"), /journaled/);

    const bucketDelete = description("portfolixir.buckets.delete");
    assert.match(bucketDelete, /journaled/);
    assert.match(bucketDelete, /explicit-empty/);
    assert.match(bucketDelete, /does not inherit/);
  });

  // E25 S6, F44 and G09: an entry's as_of and an event's checked_at cannot
  // lie in the future, and the tools say so where the agent reads the schema.
  it("states the future-date refusals on the research and event writes", () => {
    const property = (name: string, path: string[]) => {
      let node: any = listTools().find((tool) => tool.name === name)?.inputSchema;
      for (const key of path) node = node?.properties?.[key];
      return (node?.description as string | undefined) ?? "";
    };

    assert.match(property("portfolixir.notes.append", ["note", "as_of"]), /not after today/);
    for (const name of ["portfolixir.events.create", "portfolixir.events.update"]) {
      assert.match(property(name, ["event", "checked_at"]), /no later than tomorrow/, name);
    }
  });

  // E25 S6, G01: the append-only and journaled knowledge text is capped in
  // code points, and the schemas carry the cap where the agent reads them.
  it("caps the research, event and rule-version text in code points", () => {
    const find = (name: string) => listTools().find((tool) => tool.name === name);
    const at = (name: string, path: string[]) => {
      let node: any = find(name)?.inputSchema;
      for (const key of path) node = node?.properties?.[key];
      return node;
    };

    assert.equal(at("portfolixir.notes.append", ["note", "body"]).maxLength, 20000);
    assert.equal(at("portfolixir.notes.append", ["note", "invalidation_condition"]).maxLength, 10000);
    assert.equal(at("portfolixir.events.create", ["event", "note"]).maxLength, 10000);
    assert.equal(at("portfolixir.events.update", ["event", "note"]).maxLength, 10000);
    assert.equal(at("portfolixir.policy_rules.create", ["rule", "version", "note"]).maxLength, 10000);
    assert.equal(at("portfolixir.policy_rules.add_version", ["version", "note"]).maxLength, 10000);

    const append = find("portfolixir.notes.append");
    const note = (body: string) => ({
      security_id: 1,
      note: { kind: "evidence", body, source_quality: "primary", as_of: "2026-01-02" }
    });
    // The cap counts code points, as the server does: 20000 astral characters
    // are 40000 UTF-16 units and still inside it.
    assert.doesNotThrow(() => append?.zodSchema.parse(note("\u{1F4C8}".repeat(20000))));
    assert.throws(() => append?.zodSchema.parse(note("a".repeat(20001))));
  });

  // #951 (E25 S6, G02; #1356): every other free-text note and description a
  // write stores is capped in code points by the API (10000, a category's
  // description 2000), and the schemas carry the cap where the agent reads
  // them, with the same code-point check before the call.
  it("caps the G02 notes and descriptions in code points", () => {
    const find = (name: string) => listTools().find((tool) => tool.name === name);
    const at = (name: string, path: string[]) => {
      let node: any = find(name)?.inputSchema;
      for (const key of path) node = node?.properties?.[key];
      return node;
    };

    const caps: Array<[string, string[], number]> = [
      ["portfolixir.portfolios.create", ["portfolio", "notes"], 10000],
      ["portfolixir.cash_accounts.create", ["cash_account", "notes"], 10000],
      ["portfolixir.cash_accounts.update", ["cash_account", "notes"], 10000],
      ["portfolixir.cash_accounts.set_balance", ["notes"], 10000],
      ["portfolixir.securities_accounts.create", ["securities_account", "notes"], 10000],
      ["portfolixir.securities_accounts.update", ["securities_account", "notes"], 10000],
      ["portfolixir.transactions.create", ["transaction", "notes"], 10000],
      ["portfolixir.transactions.update", ["transaction", "notes"], 10000],
      ["portfolixir.securities.create", ["security", "note"], 10000],
      ["portfolixir.securities.update", ["security", "note"], 10000],
      ["portfolixir.classifications.create", ["classification", "description"], 10000],
      ["portfolixir.classifications.update", ["classification", "description"], 10000],
      ["portfolixir.classifications.categories.create", ["category", "description"], 2000],
      ["portfolixir.classifications.categories.update", ["category", "description"], 2000],
      ["portfolixir.tax_profiles.create", ["note"], 10000],
      ["portfolixir.tax_profiles.update", ["note"], 10000],
      ["portfolixir.allowance_orders.put", ["note"], 10000],
      ["portfolixir.tax_snapshots.create", ["note"], 10000],
      ["portfolixir.tax_snapshots.update", ["note"], 10000]
    ];

    for (const [name, path, max] of caps) {
      assert.equal(at(name, path)?.maxLength, max, `${name} ${path.join(".")}`);
    }

    // The companion counts code points, as the server does: 10000 astral
    // characters are 20000 UTF-16 units and still inside the cap.
    const create = find("portfolixir.transactions.create");
    const booking = (notes: string) => ({
      transaction: {
        type: "deposit",
        date: "2026-01-02",
        portfolio_id: 1,
        cash_account_id: 1,
        gross_amount: "10.00",
        currency_code: "EUR",
        notes
      }
    });
    assert.doesNotThrow(() => create?.zodSchema.parse(booking("\u{1F4C8}".repeat(10000))));
    assert.throws(() => create?.zodSchema.parse(booking("a".repeat(10001))));

    const category = find("portfolixir.classifications.categories.update");
    const describe = (description: string) => ({
      classification_id: 1,
      id: 1,
      category: { description }
    });
    assert.doesNotThrow(() => category?.zodSchema.parse(describe("\u{1F4C8}".repeat(2000))));
    assert.throws(() => category?.zodSchema.parse(describe("a".repeat(2001))));
  });

  // E25 S6, F20: a tax statement's source is the system's to state.
  it("offers no source on the tax statement write tools", () => {
    for (const name of ["portfolixir.tax_snapshots.create", "portfolixir.tax_snapshots.update"]) {
      const tool = listTools().find((candidate) => candidate.name === name);
      assert.equal(tool?.inputSchema.properties.source, undefined, name);
    }
  });

  it("passes richer quote sync status responses through unchanged", async () => {
    const { client, requests } = createRecordingClient({
      data: { status: "skipped", reason: "missing_ticker" }
    });

    const result = await callTool(client, "portfolixir.quotes.sync", { security_id: 42 });

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/securities/42/sync_quotes");
    assert.deepEqual(requests[0].body, {});
    assert.deepEqual(result.structuredContent, {
      data: { status: "skipped", reason: "missing_ticker" }
    });
    assert.match(result.content[0].text, /missing_ticker/);
  });

  // --- Sprint 28 Q1 begin ---
  // #1410: a feed set to MANUAL or NONE stops every quote sync, and the
  // scheduled and full runs leave a retired security alone; the two tools an
  // agent reaches for say so.
  it("names the quote sync's stop on quotes.sync and securities.update", () => {
    const tools = listTools();
    const sync = tools.find((tool) => tool.name === "portfolixir.quotes.sync");
    const update = tools.find((tool) => tool.name === "portfolixir.securities.update");

    assert.match(sync?.description ?? "", /manual_feed \(feed MANUAL or NONE: every sync stops\)/);
    assert.match(sync?.description ?? "", /retired security syncs here; the scheduled and full runs skip it/);
    assert.match(update?.description ?? "", /feed MANUAL or NONE stops its quote sync/);
    // #1411 (Sprint 28 Q2): an answer in another currency stores nothing.
    assert.match(sync?.description ?? "", /currency_mismatch or invalid_currency \(another or no currency code stated: nothing stored\)/);

    const retired = update?.inputSchema.properties.security.properties.is_retired.description ?? "";
    assert.match(retired, /scheduled quote sync/);
  });
  // --- Sprint 28 Q1 end ---

  it("pages securities.list via limit/offset query params", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.securities.list", { query: "etf", limit: 50, offset: 100 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities?query=etf&limit=50&offset=100");
  });

  // User story:
  // As the operating LLM agent,
  // I want transactions_create to accept all 13 ledger kinds directly,
  // so that I can book dividends, deliveries and transfers without the
  // create-as-buy-then-update detour through momentarily-wrong ledger states.
  //
  // Acceptance criteria:
  // - Every one of the 13 kinds creates in one call, deliveries included.
  // - inbound_delivery REQUIRES a price on MCP create (an unpriced inbound
  //   delivery enters the cost basis at zero) — deliberately stricter than
  //   the API. outbound_delivery does not: the cost fold removes cost at the
  //   running average and ignores its price.
  // - balance_adjustment stays excluded (the set_balance tool owns it).
  it("creates every ledger kind directly (FR-31)", async () => {
    const transactionCreate = listTools().find(
      (tool) => tool.name === "portfolixir.transactions.create"
    );
    assert.deepEqual(transactionCreate?.inputSchema.properties.transaction.properties.type.enum, [
      "buy",
      "sell",
      "dividend",
      "interest",
      "deposit",
      "removal",
      "fee",
      "tax",
      "tax_refund",
      "cash_transfer",
      "inbound_delivery",
      "outbound_delivery",
      "security_transfer"
    ]);
    assert.match(
      String(transactionCreate?.description),
      /unpriced inbound delivery enters the cost basis at zero/i
    );
    assert.match(String(transactionCreate?.description), /positive magnitudes/i);
  });

  // User story (issue #686, gaps D2/D3):
  // As an agent that just met a tax refund on a loss sale,
  // I want the create tool's direction enumeration to name the kind that
  // credits a refund, the "never send negative values" prohibition to carry
  // its remedy, and the reconcile tool's repair list to reach tax_refund,
  // so that the surface leads me to the correct booking instead of a
  // set_balance anchor.
  //
  // Acceptance criteria:
  // - The direction enumeration's credit list names tax_refund.
  // - The prohibition sentence is followed by the tax_refund remedy.
  // - holdings.reconcile's repair guidance names tax_refund explicitly.
  it("leads a tax refund to tax_refund in the direction enumeration and the reconcile repair list (#686)", () => {
    const tools = listTools();

    const transactionCreate = tools.find(
      (tool) => tool.name === "portfolixir.transactions.create"
    );
    const description = String(transactionCreate?.description);
    // The credit half of the direction enumeration names the refund kind.
    assert.match(description, /deposit\/dividend\/interest\/tax_refund credit/);
    // The prohibition carries its remedy instead of stopping at the rule.
    assert.match(description, /never send negative values:.*?tax_refund/);

    const reconcile = tools.find((tool) => tool.name === "portfolixir.holdings.reconcile");
    assert.match(String(reconcile?.description), /tax_refund/);
  });

  // User story (#928, Sprint 21 α4; ADR-0051's amendment of 2026-10-09,
  // point 2):
  // As an agent booking a bond's coupon with transactions.create,
  // I want the description to say that an interest booking may name the
  // security whose coupon it is,
  // so that I name the bond and the coupon counts as that position's income
  // instead of landing in the interest line.
  //
  // Acceptance criteria:
  // - The create tool's description carries the sentence "An interest
  //   booking may name the security whose coupon it is".
  // - The sentence costs no budget: the description pays its bytes by a trim
  //   (test/schema-budget.test.ts holds every profile to its ceiling).
  it("says an interest booking may name the security whose coupon it is (#928)", () => {
    const transactionCreate = listTools().find(
      (tool) => tool.name === "portfolixir.transactions.create"
    );
    assert.match(
      String(transactionCreate?.description),
      /An interest booking may name the security whose coupon it is/
    );
  });

  it("creates every ledger kind directly over the API (FR-31, request shape)", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await callTool(client, "portfolixir.transactions.create", {
      transaction: {
        portfolio_id: 3,
        cash_account_id: 4,
        security_id: 9,
        type: "dividend",
        date: "2026-05-11",
        gross_amount: "12.34",
        currency_code: "EUR"
      }
    });
    // Outbound deliveries need no price — the cost fold removes cost at the
    // running average; a fabricated price would just persist a dead number.
    await callTool(client, "portfolixir.transactions.create", {
      transaction: {
        portfolio_id: 3,
        securities_account_id: 7,
        security_id: 9,
        type: "outbound_delivery",
        date: "2026-05-12",
        quantity: "615",
        currency_code: "EUR"
      }
    });
    await callTool(client, "portfolixir.transactions.create", {
      transaction: {
        portfolio_id: 3,
        securities_account_id: 7,
        counter_securities_account_id: 8,
        security_id: 9,
        type: "security_transfer",
        date: "2026-05-13",
        quantity: "4",
        currency_code: "EUR"
      }
    });

    assert.deepEqual(requests[0], {
      method: "POST",
      path: "/api/v1/transactions",
      body: {
        transaction: {
          portfolio_id: 3,
          cash_account_id: 4,
          security_id: 9,
          type: "dividend",
          date: "2026-05-11",
          gross_amount: "12.34",
          currency_code: "EUR"
        }
      },
      token: "Bearer api-token"
    });
    assert.equal(requests[1].method, "POST");
    assert.equal((requests[1].body as any).transaction.type, "outbound_delivery");
    assert.equal((requests[2].body as any).transaction.type, "security_transfer");
  });

  // User story:
  // As the operating LLM agent,
  // I want the semantic traps written into the tool descriptions I read,
  // so that I book correctly on the first attempt instead of learning by
  // mis-booking.
  //
  // Acceptance criteria:
  // - Create/update descriptions state that a dividend's gross_amount is the
  //   NET cash credited (withheld taxes ride in taxes).
  // - set_balance carries the fix-it-hammer warning (book the missing
  //   transaction of the correct kind; snapshots/unpriced deliveries are
  //   last resorts).
  it("documents booking semantics in the tool descriptions (FR-32)", () => {
    const byName = new Map(listTools().map((tool) => [tool.name, String(tool.description)]));

    for (const name of ["portfolixir.transactions.create", "portfolixir.transactions.update"]) {
      assert.match(byName.get(name) ?? "", /gross_amount is the NET cash credited/i, name);
    }

    assert.match(
      byName.get("portfolixir.cash_accounts.set_balance") ?? "",
      /book(ing)? the missing transaction of the correct kind/i
    );
    assert.match(byName.get("portfolixir.cash_accounts.set_balance") ?? "", /last resort/i);
  });

  it("rejects a delivery create without a price before any API call (FR-31 cost-basis guard)", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await assert.rejects(
      callTool(client, "portfolixir.transactions.create", {
        transaction: {
          portfolio_id: 3,
          securities_account_id: 7,
          security_id: 9,
          type: "inbound_delivery",
          date: "2026-05-14",
          quantity: "50",
          currency_code: "EUR"
        }
      }),
      /price/i
    );
    // Re-typing an existing booking into an inbound delivery without a price
    // would bypass the create guard — the update schema closes that path.
    await assert.rejects(
      callTool(client, "portfolixir.transactions.update", {
        id: 7,
        transaction: { type: "inbound_delivery", quantity: "50" }
      }),
      /price/i
    );
    // Buy stays guarded too: quantity and price remain required for trades.
    await assert.rejects(
      callTool(client, "portfolixir.transactions.create", {
        transaction: {
          portfolio_id: 3,
          securities_account_id: 7,
          security_id: 9,
          type: "buy",
          date: "2026-05-14",
          currency_code: "EUR"
        }
      }),
      /quantity|price/i
    );

    assert.equal(requests.length, 0);
  });

  // User story (ADR-0028 §1/§5, issue #589):
  // As an MCP agent operating the ledger without a UI,
  // I want dedicated split preview/create tools with integer ratio parts,
  // string quantities and descriptions that explain the fan-out, the
  // same-day rejection and the before-history warning,
  // so that I preview and book a corporate action safely in two calls.
  //
  // Acceptance criteria:
  // - Both tools expose integer ratio fields (never Decimal strings) and a
  //   closed schema (additionalProperties: false) plus a zod validator.
  // - preview POSTs to /api/v1/splits/preview, create POSTs to /api/v1/splits.
  // - The descriptions state the all-positioned-portfolios fan-out, the
  //   second-same-day rejection and that the before-history warning means the
  //   quantities may already be post-split (check the preview before booking).
  it("exposes the split flow as preview/create tools with integer ratio schemas", async () => {
    const tools = listTools();

    for (const name of ["portfolixir.splits.preview", "portfolixir.splits.create"]) {
      const tool = tools.find((candidate) => candidate.name === name);
      assert.ok(tool, `${name} is missing`);
      assert.equal(tool?.inputSchema.additionalProperties, false);
      assert.deepEqual(tool?.inputSchema.required, [
        "security_id",
        "date",
        "ratio_numerator",
        "ratio_denominator"
      ]);
      assert.equal(tool?.inputSchema.properties.ratio_numerator.type, "integer");
      assert.equal(tool?.inputSchema.properties.ratio_denominator.type, "integer");
      assert.equal(tool?.inputSchema.properties.date.type, "string");

      // int4 bound (E17 review, finding 4): the ratio parts persist into
      // int4 columns — schema and zod both cap them there.
      assert.equal(tool?.inputSchema.properties.ratio_numerator.maximum, 2147483647);
      assert.equal(tool?.inputSchema.properties.ratio_denominator.maximum, 2147483647);

      // Zod mirrors the schema: non-positive, oversized or missing ratio
      // parts fail before any API call is made.
      assert.throws(() =>
        tool?.zodSchema.parse({
          security_id: 1,
          date: "2026-02-02",
          ratio_numerator: 0,
          ratio_denominator: 1
        })
      );
      assert.throws(() =>
        tool?.zodSchema.parse({
          security_id: 1,
          date: "2026-02-02",
          ratio_numerator: 3000000000,
          ratio_denominator: 1
        })
      );
      assert.doesNotThrow(() =>
        tool?.zodSchema.parse({
          security_id: 1,
          date: "2026-02-02",
          ratio_numerator: 10,
          ratio_denominator: 5
        })
      );
    }

    const create = tools.find((tool) => tool.name === "portfolixir.splits.create");
    assert.match(create?.description ?? "", /all portfolios (holding|with) a position/i);
    assert.match(create?.description ?? "", /second .*same[- ]day .*(split|booking).*reject/i);
    assert.match(create?.description ?? "", /preview/i);

    const preview = tools.find((tool) => tool.name === "portfolixir.splits.preview");
    assert.match(preview?.description ?? "", /already .*post-split/i);
    assert.match(preview?.description ?? "", /effective_date_before_history/);
    // E17 review, finding 5: the per-row bookable flag makes the
    // preview/book divergence explicit.
    assert.match(preview?.description ?? "", /bookable/);
    assert.match(preview?.description ?? "", /no_position_at_effective_date/);
  });

  it("routes the split tools to POST /splits/preview and POST /splits", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.splits.preview", {
      security_id: 9,
      date: "2026-02-02",
      ratio_numerator: 10,
      ratio_denominator: 5
    });
    await callTool(client, "portfolixir.splits.create", {
      security_id: 9,
      date: "2026-02-02",
      ratio_numerator: 2,
      ratio_denominator: 1
    });

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/splits/preview");
    assert.deepEqual(requests[0].body, {
      security_id: 9,
      date: "2026-02-02",
      ratio_numerator: 10,
      ratio_denominator: 5
    });
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/splits");
    assert.deepEqual(requests[1].body, {
      security_id: 9,
      date: "2026-02-02",
      ratio_numerator: 2,
      ratio_denominator: 1
    });
  });

  // User story (Sprint 18 U1, #912; ADR-0028 §1):
  // As the agent correcting a split booked with the wrong ratio,
  // I want one tool that deletes the split as the one fact it is, from any
  // of its rows,
  // so that I never leave the ledger with the event half deleted between
  // calls, and an unattended book run cannot remove it.
  //
  // Acceptance criteria:
  // - portfolixir.splits.delete takes transaction_id (a positive integer, a
  //   closed schema) and routes to DELETE /api/v1/splits/:transaction_id.
  // - It is hinted destructive and idempotent, sits in the admin set, and is
  //   listed by the full profile only.
  // - Its description says every portfolio's row goes in one step, that the
  //   corrected ratio can then be booked, that transactions.delete removes
  //   one row only, and that the answer's decimals are strings.
  // - A missing or non-integer id never leaves the companion.
  it("deletes a split whole through DELETE /splits/:transaction_id, an admin tool", async () => {
    const { client, requests } = createRecordingClient({
      data: { transactions: [{ id: 7, type: "split", fees: "0" }] }
    });

    const result = await callTool(client, "portfolixir.splits.delete", { transaction_id: 7 });

    assert.equal(requests[0].method, "DELETE");
    assert.equal(requests[0].path, "/api/v1/splits/7");
    assert.equal((result.structuredContent as any).data.transactions[0].fees, "0");

    await assert.rejects(callTool(client, "portfolixir.splits.delete", {}));
    await assert.rejects(callTool(client, "portfolixir.splits.delete", { transaction_id: "7" }));
    await assert.rejects(callTool(client, "portfolixir.splits.delete", { transaction_id: 0 }));
    assert.equal(requests.length, 1);

    const tool = listTools().find((candidate) => candidate.name === "portfolixir.splits.delete");
    assert.ok(tool, "portfolixir.splits.delete is missing");
    assert.equal(tool?.inputSchema.additionalProperties, false);
    assert.deepEqual(tool?.inputSchema.required, ["transaction_id"]);
    assert.equal(tool?.inputSchema.properties.transaction_id.type, "integer");
    assert.equal(tool?.annotations.readOnlyHint, false);
    assert.equal(tool?.annotations.destructiveHint, true);
    assert.equal(tool?.annotations.idempotentHint, true);

    assert.ok(listTools({ profile: "full" }).some((listed) => listed.name === tool?.name));
    assert.ok(!listTools({ profile: "book" }).some((listed) => listed.name === tool?.name));
    assert.ok(!listTools({ profile: "read" }).some((listed) => listed.name === tool?.name));

    const text = tool?.description ?? "";
    for (const fragment of [
      /every portfolio/,
      /one step/,
      /portfolixir\.splits\.create/,
      /portfolixir\.transactions\.delete removes one row/,
      /Decimal strings/
    ]) {
      assert.match(text, fragment);
    }

    const update = listTools().find((candidate) => candidate.name === "portfolixir.transactions.update");
    assert.match(update?.description ?? "", /portfolixir\.splits\.delete/);
  });

  // ADR-0050 §11 (#831's lesson: agents read descriptions, not docs): the
  // three lifecycle deletes say what a referenced row answers — the counted
  // referenced_by, the remedy and its route — and that the memberships an
  // unreferenced row carries are removed journaled, never by a cascade.
  it("states the hardened delete answer on the three lifecycle delete tools", async () => {
    await assertSent([
      ["a cash account", "portfolixir.cash_accounts.delete", { id: 3 }, "DELETE /api/v1/cash_accounts/3"],
      ["a depot", "portfolixir.securities_accounts.delete", { id: 3 }, "DELETE /api/v1/securities_accounts/3"],
      ["a security", "portfolixir.securities.delete", { id: 3 }, "DELETE /api/v1/securities/3"]
    ]);

    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";

    const cash = describe("portfolixir.cash_accounts.delete");
    assert.match(cash, /either leg/);
    assert.match(cash, /referenced_by/);
    assert.match(cash, /remedy "merge"/);
    assert.match(cash, /GET \/api\/v1\/cash_accounts\/:id\/merge_preview\?target_id=/);
    assert.match(cash, /bucket links are removed first, journaled/);

    const depot = describe("portfolixir.securities_accounts.delete");
    assert.match(depot, /either leg/);
    assert.match(depot, /referenced_by/);
    assert.match(depot, /remedy "merge"/);
    assert.match(depot, /GET \/api\/v1\/securities_accounts\/:id\/merge_preview\?target_id=/);
    assert.match(depot, /position overrides are removed first, journaled/);

    const security = describe("portfolixir.securities.delete");
    assert.match(security, /referenced_by/);
    assert.match(security, /GET \/api\/v1\/securities\/:id\/merge_preview\?target_id=/);
    assert.match(security, /retire/);
    assert.match(security, /policy_rules/);
    assert.match(security, /category assignments, position targets, position bucket overrides/);
    assert.match(security, /no cascade/);

    // #954: a delete that loses a lock cycle is a clean 409, never a 500.
    for (const description of [cash, depot, security]) {
      assert.match(description, /loses a race to a concurrent write answers 409 with errors\.detail alone/);
      assert.match(description, /deletes nothing/);
    }
  });

  // #919 (#831's lesson: agents read descriptions, not docs): the two position
  // override writers hold the depot, then the security, and say that either
  // one deleted meanwhile answers 404.
  it("states that a vanished depot or security answers 404 on the override writers", () => {
    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";

    for (const name of [
      "portfolixir.securities_accounts.set_position_buckets",
      "portfolixir.securities_accounts.clear_position_buckets",
    ]) {
      assert.match(describe(name), /a depot or security deleted meanwhile answers 404/);
    }
  });

  // ADR-0050 §11 first bullet, §16 invariant 15 (#831's lesson: agents read
  // descriptions, not docs): the two update tools that expose a currency say
  // when it freezes and what a frozen change answers, on the tool and on the
  // currency_code property itself; the depot update exposes no portfolio_id,
  // so its binding cannot be moved from here at all.
  it("states the identity-field freezes on the update tools that expose a currency", () => {
    const tools = listTools();
    const find = (name: string) => tools.find((tool) => tool.name === name);
    const currencyDescription = (name: string, wrapper: string) => {
      const schema = find(name)?.inputSchema as {
        properties: Record<string, { properties: Record<string, { description?: string }> }>;
      };
      return schema.properties[wrapper].properties.currency_code.description ?? "";
    };

    const cash = find("portfolixir.cash_accounts.update")?.description ?? "";
    assert.match(cash, /currency_code and its portfolio binding freeze/);
    assert.match(cash, /either leg/);
    assert.match(cash, /linked depot/);
    assert.match(cash, /422/);
    assert.match(
      currencyDescription("portfolixir.cash_accounts.update", "cash_account"),
      /Frozen once a transaction \(either leg\) or a linked depot references the account/
    );

    const security = find("portfolixir.securities.update")?.description ?? "";
    assert.match(security, /currency_code freezes once the security has a transaction or a quote/);
    assert.match(security, /422/);
    assert.match(
      currencyDescription("portfolixir.securities.update", "security"),
      /Frozen once the security has a transaction or a quote/
    );

    const depotSchema = find("portfolixir.securities_accounts.update")?.inputSchema as {
      properties: { securities_account: { properties: Record<string, unknown> } };
    };
    assert.equal("portfolio_id" in depotSchema.properties.securities_account.properties, false);
  });

  // ADR-0050 §3, §4 (L2, #884; #831's lesson: agents read descriptions, not
  // docs): a rename over these tools is the agent's half of the re-import
  // hazard, so the two account update tools say what the next import of the
  // same export does after a rename, and where that stops.
  it("states what a rename means for the next import on the account update tools", () => {
    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";

    for (const name of ["portfolixir.cash_accounts.update", "portfolixir.securities_accounts.update"]) {
      const description = describe(name);
      assert.match(description, /checks each row's content hash before it resolves an account/);
      assert.match(description, /creates an account only with its first new booking/);
      assert.match(description, /no empty account appears under the old name/);
    }
  });

  // ADR-0050 §4 (L2, #884; #831's lesson: agents read descriptions, not
  // docs): a rename keeps the previous name as a former name, the import
  // resolves a file's account name by live name, then former name, and the
  // rename tools say which case applies; the removal tools say what a
  // removal costs; create and rename name the guard's 422.
  it("states the former-name cases on the account tools", () => {
    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";

    for (const [kind, noun] of [
      ["cash_accounts", "cash account"],
      ["securities_accounts", "securities account"]
    ]) {
      const update = describe(`portfolixir.${kind}.update`);
      assert.match(update, /keeps the previous name as a former name of this account/);
      assert.match(update, /listed in former_names/);
      assert.match(update, /live name first, then by the former names/);
      assert.match(update, /re-export that changed inside Portfolio Performance/);
      assert.match(update, /Renaming back to a former name consumes it/);
      assert.match(
        update,
        new RegExp(`While another ${noun} in the portfolio still carries the previous name as its live name, the previous name is not kept`)
      );
      assert.match(update, /an import naming it books to that other account/);
      assert.match(update, /422/);

      assert.match(describe(`portfolixir.${kind}.create`), /live or former name.*422/);
      assert.match(describe(`portfolixir.${kind}.list`), /former_names/);

      const remove = describe(`portfolixir.${kind}.remove_former_name`);
      assert.match(remove, /journaled/);
      assert.match(remove, /An import that still names '<name>' will then create a new account\./);
      // E25 S7 review round, S7E-6: a legacy name reaches the agent escaped,
      // and the API takes it back in that spelling.
      assert.match(remove, /spelled \[U\+XXXX\].*pass it as listed/);
    }
  });

  // User story (ADR-0050 §7, §8, §10, L3a, #328):
  // As the agent tidying up a household's accounts,
  // I want the merge preview and the merge as tools that say what the merge
  // does to the next import and what my choices mean,
  // so that I show the operator the consequence and send back exactly what
  // was approved.
  //
  // Acceptance criteria:
  // - merge_preview routes to GET /api/v1/cash_accounts/:id/merge_preview
  //   with target_id as a query parameter; merge routes to POST
  //   /api/v1/cash_accounts/:id/merge with target_id, plan_digest and, when
  //   given, collapse_key_equal in the body.
  // - The merge tool says that the source is deleted and cannot be restored,
  //   that its name becomes a former name so a later import books onto the
  //   target and a re-import of an applied export creates nothing, that
  //   collapse_key_equal is required when the preview lists key-equal pairs
  //   and never preselected, that a changed plan answers plan_changed with a
  //   fresh preview, and that a retry answers the original record.
  // - The preview tool says it writes nothing and states both outcomes.
  it("routes the cash-account merge preview and merge, and states the re-import contract", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await callTool(client, "portfolixir.cash_accounts.merge_preview", { id: 3, target_id: 5 });
    await callTool(client, "portfolixir.cash_accounts.merge", {
      id: 3,
      target_id: 5,
      plan_digest: "sha256:abc",
      collapse_key_equal: true
    });
    await callTool(client, "portfolixir.cash_accounts.merge", {
      id: 3,
      target_id: 5,
      plan_digest: "sha256:abc"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/cash_accounts/3/merge_preview?target_id=5");
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/cash_accounts/3/merge");
    assert.deepEqual(requests[1].body, { target_id: 5, plan_digest: "sha256:abc", collapse_key_equal: true });
    assert.deepEqual(requests[2].body, { target_id: 5, plan_digest: "sha256:abc" });

    await assert.rejects(
      callTool(client, "portfolixir.cash_accounts.merge", { id: 3, target_id: 5 }),
      /plan_digest/
    );
    await assert.rejects(
      callTool(client, "portfolixir.cash_accounts.merge", {
        id: 3,
        target_id: 5,
        plan_digest: "sha256:abc",
        collapse_key_equal: "yes"
      }),
      /collapse_key_equal/
    );

    const tools = listTools();
    const describe = (name: string) => tools.find((tool) => tool.name === name)?.description ?? "";
    const merge = describe("portfolixir.cash_accounts.merge");
    assert.match(merge, /deleted/);
    assert.match(merge, /cannot be undone/);
    assert.match(merge, /former name of the target/);
    assert.match(merge, /books onto the target/);
    assert.match(merge, /re-import of an export already applied creates nothing/);
    // A name another account still carries is not kept (L3–L5 review, F4).
    assert.match(merge, /not kept/);
    assert.match(merge, /former_names\.not_kept/);
    assert.match(merge, /books to that other account/);
    assert.match(merge, /collapse_key_equal is required when the preview lists key_equal_pairs/);
    assert.match(merge, /plan_changed/);
    assert.match(merge, /retry.*original merge record/);

    const preview = describe("portfolixir.cash_accounts.merge_preview");
    assert.match(preview, /writes nothing/);
    assert.match(preview, /outcome_by_collapse_key_equal/);
    assert.match(preview, /plan_digest/);
    // The two ways a restated anchor does not fit its column, and which
    // bookings the refusal asks to complete.
    assert.match(preview, /record the amount of each trade errors\.bookings names first/);
    assert.match(preview, /with none named, the sum is too large/);
    assert.match(describe("portfolixir.cash_accounts.delete"), /portfolixir\.cash_accounts\.merge_preview/);
  });

  // User story:
  // As an agent merging a depot into another under the operator's approval,
  // I want the preview and the merge as tools that say what the merge does to
  // the positions, the view membership and the next import,
  // so that I show the operator the consequence and send back exactly what
  // was approved.
  //
  // Acceptance criteria:
  // - merge_preview routes to GET /api/v1/securities_accounts/:id/merge_preview
  //   with target_id as a query parameter; merge routes to POST
  //   /api/v1/securities_accounts/:id/merge with target_id, plan_digest and,
  //   when given, collapse_key_equal in the body.
  // - The merge tool says that the source depot is deleted and cannot be
  //   restored, that bookings keep their cash account, that each position
  //   keeps its view membership, that the source's name becomes a former name
  //   so a later import books onto the target and a re-import of an applied
  //   export creates nothing, that collapse_key_equal is required when the
  //   preview lists key-equal pairs, that a changed plan answers plan_changed,
  //   and that a retry answers the original record.
  // - The preview tool says it writes nothing and states positions before and
  //   after for both outcomes, with their computation basis.
  it("routes the depot merge preview and merge, and states what the merge does", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await callTool(client, "portfolixir.securities_accounts.merge_preview", { id: 4, target_id: 6 });
    await callTool(client, "portfolixir.securities_accounts.merge", {
      id: 4,
      target_id: 6,
      plan_digest: "sha256:def",
      collapse_key_equal: false
    });
    await callTool(client, "portfolixir.securities_accounts.merge", {
      id: 4,
      target_id: 6,
      plan_digest: "sha256:def"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities_accounts/4/merge_preview?target_id=6");
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/securities_accounts/4/merge");
    assert.deepEqual(requests[1].body, { target_id: 6, plan_digest: "sha256:def", collapse_key_equal: false });
    assert.deepEqual(requests[2].body, { target_id: 6, plan_digest: "sha256:def" });

    await assert.rejects(
      callTool(client, "portfolixir.securities_accounts.merge", { id: 4, target_id: 6 }),
      /plan_digest/
    );
    await assert.rejects(
      callTool(client, "portfolixir.securities_accounts.merge", {
        id: 4,
        target_id: 6,
        plan_digest: "sha256:def",
        collapse_key_equal: "no"
      }),
      /collapse_key_equal/
    );

    const tools = listTools();
    const find = (name: string) => tools.find((tool) => tool.name === name);
    const describe = (name: string) => find(name)?.description ?? "";
    const merge = describe("portfolixir.securities_accounts.merge");
    assert.match(merge, /deleted/);
    assert.match(merge, /cannot be undone/);
    assert.match(merge, /cash account/);
    assert.match(merge, /view membership/);
    assert.match(merge, /former name of the target/);
    assert.match(merge, /books onto the target/);
    assert.match(merge, /re-import of an export already applied creates nothing/);
    assert.match(merge, /collapse_key_equal is required when the preview lists key_equal_pairs/);
    assert.match(merge, /plan_changed/);
    assert.match(merge, /retry.*original merge record/);
    assert.match(merge, /not kept/);
    assert.match(merge, /books to that other\s+depot/);
    assert.equal(find("portfolixir.securities_accounts.merge")?.annotations?.destructiveHint, true);
    assert.equal(find("portfolixir.securities_accounts.merge")?.annotations?.idempotentHint, true);

    const preview = describe("portfolixir.securities_accounts.merge_preview");
    assert.match(preview, /writes nothing/);
    assert.match(preview, /outcome_by_collapse_key_equal/);
    assert.match(preview, /realized_result/);
    assert.match(preview, /positions_basis/);
    assert.match(preview, /plan_digest/);
    // K11: the depot's realized_result is a moving average, and a depot
    // merge leaves the FIFO realized gains as they are.
    assert.match(preview, /moving-average/);
    assert.match(preview, /FIFO realized gains do not change unless equal bookings are removed/);
    // Issue 957: a collapse's removed and moved external flows, and their basis.
    assert.match(preview, /flow_changes/);
    assert.match(preview, /boundary_removed/);
    assert.match(preview, /transfer or trade straddling/);
    assert.match(preview, /flow_basis/);
    assert.equal(find("portfolixir.securities_accounts.merge_preview")?.annotations?.readOnlyHint, true);
    assert.match(
      describe("portfolixir.securities_accounts.delete"),
      /portfolixir\.securities_accounts\.merge_preview/
    );
  });

  // User story:
  // As an agent repairing a duplicate security under the operator's approval,
  // I want the security merge preview and the merge as tools that say what
  // the merge does to the quotes, the configuration, the identifiers and the
  // next import, and what each of my choices means,
  // so that I show the operator the consequence and send back exactly what
  // was approved.
  //
  // Acceptance criteria:
  // - merge_preview routes to GET /api/v1/securities/:id/merge_preview with
  //   target_id as a query parameter; merge routes to POST
  //   /api/v1/securities/:id/merge with target_id, plan_digest and, when
  //   given, collapse_key_equal, identity_choice and isin_changed_on.
  // - identity_choice takes keep_target_isin or adopt_source_isin only.
  // - The merge tool says that the source is deleted and cannot be undone,
  //   that identity_choice is required when both carry an ISIN and never
  //   preselected, what each value does, that the quotes fill the target's
  //   gaps with the target winning a collision, that the source's category
  //   assignments, position targets and events move, that afterwards every
  //   identity of the source resolves to the target so a later import books
  //   onto it and a re-import of an applied export creates nothing, that a
  //   merge leaving an identity unresolved is refused as
  //   identity_unresolvable, that a changed plan answers plan_changed, and
  //   that a retry answers the original record.
  // - The preview tool says it writes nothing and names what it states.
  // - portfolixir.securities.get says a merged-away id answers 404 naming
  //   the survivor in errors.merged_into.
  it("routes the security merge preview and merge, and states what the merge carries", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await callTool(client, "portfolixir.securities.merge_preview", { id: 7, target_id: 9 });
    await callTool(client, "portfolixir.securities.merge", {
      id: 7,
      target_id: 9,
      plan_digest: "sha256:ghi",
      collapse_key_equal: true,
      identity_choice: "adopt_source_isin",
      isin_changed_on: "2025-05-01"
    });
    await callTool(client, "portfolixir.securities.merge", {
      id: 7,
      target_id: 9,
      plan_digest: "sha256:ghi"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities/7/merge_preview?target_id=9");
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/securities/7/merge");
    assert.deepEqual(requests[1].body, {
      target_id: 9,
      plan_digest: "sha256:ghi",
      collapse_key_equal: true,
      identity_choice: "adopt_source_isin",
      isin_changed_on: "2025-05-01"
    });
    assert.deepEqual(requests[2].body, { target_id: 9, plan_digest: "sha256:ghi" });

    await assert.rejects(
      callTool(client, "portfolixir.securities.merge", {
        id: 7,
        target_id: 9,
        plan_digest: "sha256:ghi",
        identity_choice: "keep_both"
      }),
      /identity_choice/
    );

    const tools = listTools();
    const find = (name: string) => tools.find((tool) => tool.name === name);
    const describe = (name: string) => find(name)?.description ?? "";
    const merge = describe("portfolixir.securities.merge");
    assert.match(merge, /deleted/);
    assert.match(merge, /cannot be undone/);
    assert.match(merge, /identity_choice is required when both securities carry an ISIN/);
    assert.match(merge, /never preselected/);
    assert.match(merge, /keep_target_isin/);
    assert.match(merge, /adopt_source_isin/);
    assert.match(merge, /target's quote wins/);
    assert.match(merge, /category assignments, position targets/);
    assert.match(merge, /books onto the target/);
    assert.match(merge, /re-import of an export already applied creates nothing/);
    assert.match(merge, /identity_unresolvable/);
    // It claims only the identities the merge checks (L3–L5 review, F4).
    assert.doesNotMatch(merge, /every identity of the source resolves/);
    assert.match(merge, /every identity the merge checks resolves to the target/);
    assert.match(merge, /securities merged into\s+either before/);
    assert.match(merge, /plan_changed/);
    assert.match(merge, /retry.*original merge record/);
    assert.equal(find("portfolixir.securities.merge")?.annotations?.destructiveHint, true);
    assert.equal(find("portfolixir.securities.merge")?.annotations?.idempotentHint, true);

    const preview = describe("portfolixir.securities.merge_preview");
    assert.match(preview, /writes nothing/);
    assert.match(preview, /outcome_by_collapse_key_equal/);
    assert.match(preview, /after_by_identity_choice/);
    assert.match(preview, /manual_collisions/);
    assert.match(preview, /plan_digest/);
    // Security review 2026-10-12, K11: the merge pools two FIFO queues, and
    // the preview names the fields that state the restatement.
    assert.match(preview, /fifo_realized/);
    assert.match(preview, /close year/);
    assert.match(preview, /open_lots/);
    assert.match(preview, /fifo_basis/);
    assert.match(preview, /no realized amount and no open cost moves; which lot a sale closes/);
    // Issue 957: a collapse's removed and moved external flows, and their basis.
    assert.match(preview, /flow_changes/);
    assert.match(preview, /boundary_removed/);
    assert.match(preview, /flow_basis/);
    assert.match(preview, /moving-average/);
    assert.equal(find("portfolixir.securities.merge_preview")?.annotations?.readOnlyHint, true);
    assert.match(describe("portfolixir.securities.delete"), /portfolixir\.securities\.merge_preview/);
    assert.match(describe("portfolixir.securities.get"), /merged_into/);
  });

  it("routes the former-name removal to DELETE with the name as a query parameter", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 3 } });

    await callTool(client, "portfolixir.cash_accounts.remove_former_name", {
      id: 3,
      name: "Giro & Savings"
    });
    await callTool(client, "portfolixir.securities_accounts.remove_former_name", {
      id: 4,
      name: "Depot"
    });

    assert.equal(requests[0].method, "DELETE");
    assert.equal(requests[0].path, "/api/v1/cash_accounts/3/former_names?name=Giro+%26+Savings");
    assert.equal(requests[0].body, undefined);
    assert.equal(requests[1].method, "DELETE");
    assert.equal(requests[1].path, "/api/v1/securities_accounts/4/former_names?name=Depot");
  });

  it("routes update/delete tools to PATCH/DELETE on the right paths", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });

    await callTool(client, "portfolixir.transactions.update", {
      id: 7,
      transaction: { notes: "corrected" }
    });
    await callTool(client, "portfolixir.transactions.delete", { id: 7 });
    await callTool(client, "portfolixir.cash_accounts.update", {
      id: 3,
      cash_account: { name: "Renamed", liquidity_role: "reserve" }
    });
    await callTool(client, "portfolixir.securities_accounts.delete", { id: 4 });
    await callTool(client, "portfolixir.securities.update", { id: 9, security: { note: "x" } });

    assert.deepEqual(requests[0], {
      method: "PATCH",
      path: "/api/v1/transactions/7",
      body: { transaction: { notes: "corrected" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "DELETE",
      path: "/api/v1/transactions/7",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "PATCH",
      path: "/api/v1/cash_accounts/3",
      body: { cash_account: { name: "Renamed", liquidity_role: "reserve" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3], {
      method: "DELETE",
      path: "/api/v1/securities_accounts/4",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.equal(requests[4].method, "PATCH");
    assert.equal(requests[4].path, "/api/v1/securities/9");
  });

  // ADR-0028 §2 (issue #590): the per-security quote-basis override is
  // settable over MCP, and the quote/preview tools describe the adjusted
  // basis fields so an agent can act on them.
  it("forwards the treat_quotes_as_raw override and documents the quote basis (ADR-0028)", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 9 } });

    await callTool(client, "portfolixir.securities.update", {
      id: 9,
      security: { treat_quotes_as_raw: true }
    });

    assert.deepEqual(requests[0], {
      method: "PATCH",
      path: "/api/v1/securities/9",
      body: { security: { treat_quotes_as_raw: true } },
      token: "Bearer api-token"
    });

    const tools = listTools();
    const quotesList = tools.find((tool) => tool.name === "portfolixir.quotes.list");
    assert.match(quotesList!.description, /adjusted_close/);
    assert.match(quotesList!.description, /provider_mirror/);

    const preview = tools.find((tool) => tool.name === "portfolixir.splits.preview");
    assert.match(preview!.description, /quote_basis_check/);
    assert.match(preview!.description, /treat_quotes_as_raw/);
  });

  it("passes list filters through as query params", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.transactions.list", {
      from: "2026-01-01",
      to: "2026-03-31",
      portfolio_id: 3,
      securities_account_id: 7
    });
    await callTool(client, "portfolixir.holdings.list", { portfolio_id: 3, security_id: 9 });
    await callTool(client, "portfolixir.trades.list", { security_id: 9, from: "2026-01-01" });

    assert.equal(
      requests[0].path,
      "/api/v1/transactions?from=2026-01-01&to=2026-03-31&portfolio_id=3&securities_account_id=7"
    );
    assert.equal(requests[1].path, "/api/v1/portfolios/3/holdings?security_id=9");
    assert.equal(requests[2].path, "/api/v1/securities/9/trades?from=2026-01-01");
  });

  it("routes target weight tools to the portfolio targets endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [] } });

    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3, classification_id: 5 });
    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", { portfolio_id: 3, category_id: 9 });

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/portfolios/3/targets?classification_id=5",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/portfolios/3/targets",
      body: { classification_id: 5, targets: [{ category_id: 9, target_weight: "0.25" }] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "DELETE",
      path: "/api/v1/portfolios/3/targets/9",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  it("forwards the view scope through the target weight tools (ADR-0020)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [] } });

    await callTool(client, "portfolixir.targets.list", {
      portfolio_id: 3,
      classification_id: 5,
      view: 7
    });
    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      view: 7,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", {
      portfolio_id: 3,
      category_id: 9,
      view: 7
    });

    // GET/DELETE carry the view as a query param; PUT carries it in the body.
    assert.equal(requests[0].path, "/api/v1/portfolios/3/targets?classification_id=5&view=7");
    assert.deepEqual(requests[1].body, {
      classification_id: 5,
      view: 7,
      targets: [{ category_id: 9, target_weight: "0.25" }]
    });
    assert.equal(requests[2].path, "/api/v1/portfolios/3/targets/9?view=7");
  });

  // User story (#1133, answered by the Sprint 20 decision pass):
  // As the operator's agent restructuring a plan (ADR-0027),
  // I want the target writes to take the plan version they write,
  // so that I can edit a draft between portfolixir.plans.duplicate and
  // portfolixir.plans.activate.
  //
  // Acceptance criteria:
  // - portfolixir.targets.set carries plan_id in the PUT body; the two
  //   deletes carry it as a query parameter; without it nothing changes.
  // - plan_id is a positive integer in all three schemas; anything else is
  //   refused before a request is sent.
  // - targets.set's description says what plan_id writes and that an
  //   archived plan is refused; the deletes point to it.
  it("forwards plan_id through the target writes (#1133)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [], deleted: 0 } });

    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      plan_id: 21,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.delete", { portfolio_id: 3, category_id: 9, plan_id: 21 });
    await callTool(client, "portfolixir.targets.delete_position", {
      portfolio_id: 3,
      category_id: 9,
      security_id: 12,
      plan_id: 21
    });

    assert.deepEqual(requests[0].body, {
      classification_id: 5,
      plan_id: 21,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    assert.equal(requests[1].path, "/api/v1/portfolios/3/targets/9?plan_id=21");
    assert.equal(requests[2].path, "/api/v1/portfolios/3/position_targets/9/12?plan_id=21");

    for (const [name, args] of [
      ["portfolixir.targets.set", { portfolio_id: 3, classification_id: 5, targets: [{ category_id: 9, target_weight: "0.1" }] }],
      ["portfolixir.targets.delete", { portfolio_id: 3, category_id: 9 }],
      ["portfolixir.targets.delete_position", { portfolio_id: 3, category_id: 9, security_id: 12 }]
    ] as const) {
      await assert.rejects(callTool(client, name, { ...args, plan_id: "21" }));
      await assert.rejects(callTool(client, name, { ...args, plan_id: 0 }));

      const schema = listTools().find((tool) => tool.name === name)!.inputSchema as any;
      assert.deepEqual(schema.properties.plan_id, { type: "integer", minimum: 1 }, name);
    }

    assert.equal(requests.length, 3, "a refused plan_id sends nothing");

    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    assert.match(describe("portfolixir.targets.set"), /plan_id writes that plan version/);
    assert.match(describe("portfolixir.targets.set"), /archived/);
    // Sprint 37 L3 (#1532, R-028): a built-in tree has no plan editor on
    // any screen, so the tool that writes its plan says so.
    assert.match(
      describe("portfolixir.targets.set"),
      /A built-in tree \(asset class, currency\) takes its plan here; no screen edits one\./
    );
    assert.match(describe("portfolixir.targets.delete"), /plan_id/);
    assert.match(describe("portfolixir.targets.delete_position"), /plan_id/);
  });

  // User story (#1185, Sprint 21 β2):
  // As the operator's agent editing a draft plan (ADR-0027),
  // I want portfolixir.targets.list and portfolixir.targets.list_positions to
  // take the plan_id the writes take,
  // so that I can read the draft's targets back before I activate it.
  //
  // Acceptance criteria:
  // - Both reads carry plan_id as a query parameter; without it nothing
  //   changes.
  // - plan_id is a positive integer in both schemas, as on the writes;
  //   anything else is refused before a request is sent.
  // - Both descriptions say what plan_id reads; targets.list names the
  //   refusals inline (422 on plan_id when archived or of another portfolio,
  //   classification or view), since the read profile does not list
  //   targets.set, and list_positions points to targets.list; list_positions
  //   says its drift basis names a draft, and that a short plan's position
  //   targets are renormalised (ADR-0040), as its drift_basis says.
  it("forwards plan_id through the target reads (#1185)", async () => {
    const { client, requests } = createRecordingClient({ data: { targets: [], position_targets: [] } });

    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3, plan_id: 21 });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      classification_id: 5,
      plan_id: 21,
      min_drift: "0.02"
    });
    await callTool(client, "portfolixir.targets.list", { portfolio_id: 3 });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/targets?plan_id=21");
    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/3/position_targets?classification_id=5&min_drift=0.02&plan_id=21"
    );
    assert.equal(requests[2].path, "/api/v1/portfolios/3/targets");

    for (const name of ["portfolixir.targets.list", "portfolixir.targets.list_positions"]) {
      await assert.rejects(callTool(client, name, { portfolio_id: 3, plan_id: "21" }));
      await assert.rejects(callTool(client, name, { portfolio_id: 3, plan_id: 0 }));

      const schema = listTools().find((tool) => tool.name === name)!.inputSchema as any;
      assert.deepEqual(schema.properties.plan_id, { type: "integer", minimum: 1 }, name);
    }

    assert.equal(requests.length, 3, "a refused plan_id sends nothing");

    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    assert.match(describe("portfolixir.targets.list"), /plan_id reads that plan version/);
    assert.doesNotMatch(describe("portfolixir.targets.list"), /portfolixir\.targets\.set/);
    assert.match(
      describe("portfolixir.targets.list"),
      /422 on plan_id when archived or of another portfolio, classification or view/
    );
    assert.match(describe("portfolixir.targets.list_positions"), /plan_id: as on portfolixir\.targets\.list/);
    assert.match(describe("portfolixir.targets.list_positions"), /drift_basis names a draft/);
    assert.match(
      describe("portfolixir.targets.list_positions"),
      /minus its position target, renormalised for a short plan \(ADR-0040\)/
    );
  });

  // User story (#1143, #945's API half):
  // As the operator's agent writing a batch of targets over MCP,
  // I want the refused row the API names to reach me,
  // so that I can tell which row of the batch to correct.
  //
  // Acceptance criteria:
  // - A 422 from PUT /targets or PUT /cash_target that carries errors.row
  //   surfaces with the row's ids, or "cash", in the tool's failure.
  it("passes a refused target's errors.row through to the agent (#1143)", async () => {
    const answering = (errors: unknown) =>
      createApiClient({
        baseUrl: "http://portfolixir.test",
        token: "api-token",
        fetch: async () =>
          new Response(JSON.stringify({ errors }), {
            status: 422,
            headers: { "content-type": "application/json" }
          })
      });

    await assert.rejects(
      callTool(
        answering({ target_weight: ["must be less than or equal to 1"], row: { category_id: 9, security_id: 12 } }),
        "portfolixir.targets.set",
        { portfolio_id: 3, classification_id: 5, targets: [{ category_id: 9, security_id: 12, target_weight: "1.5" }] }
      ),
      /"row":\{"category_id":9,"security_id":12\}/
    );

    await assert.rejects(
      callTool(
        answering({ cash_target_weight: ["must be less than or equal to 1"], row: "cash" }),
        "portfolixir.portfolios.set_cash_target",
        { portfolio_id: 3, cash_target_weight: "1.5" }
      ),
      /"row":"cash"/
    );
  });

  it("routes position target tools and forwards a position security_id (ADR-0030, #481)", async () => {
    const { client, requests } = createRecordingClient({
      data: { position_targets: [], effective_targets: [] }
    });

    await callTool(client, "portfolixir.targets.set", {
      portfolio_id: 3,
      classification_id: 5,
      targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
    });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      classification_id: 5
    });
    await callTool(client, "portfolixir.targets.delete_position", {
      portfolio_id: 3,
      category_id: 9,
      security_id: 12
    });

    // A position target flows through the same set endpoint, carrying security_id.
    assert.deepEqual(requests[0], {
      method: "PUT",
      path: "/api/v1/portfolios/3/targets",
      body: {
        classification_id: 5,
        targets: [{ category_id: 9, security_id: 12, target_weight: "0.25" }]
      },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "GET",
      path: "/api/v1/portfolios/3/position_targets?classification_id=5",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "DELETE",
      path: "/api/v1/portfolios/3/position_targets/9/12",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story:
  // As the operating LLM agent steering a cash quote per view (ADR-0020),
  // I want to read, set and clear a cash target, and a set that names no
  // weight refused, so that a forgotten argument never clears the target.
  it("routes cash_target read/write to the /cash_target endpoint with a view scope", async () => {
    const { client, requests } = createRecordingClient({
      data: { cash_target_weight: "0.05" }
    });

    await callTool(client, "portfolixir.portfolios.cash_target", { portfolio_id: 3 });
    await callTool(client, "portfolixir.portfolios.cash_target", { portfolio_id: 3, view: 7 });
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      cash_target_weight: "0.05"
    });
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      view: 7,
      cash_target_weight: "0.2"
    });
    // Null clears the cash target; a call that names no weight is refused.
    await callTool(client, "portfolixir.portfolios.set_cash_target", {
      portfolio_id: 3,
      cash_target_weight: null
    });
    await assert.rejects(
      callTool(client, "portfolixir.portfolios.set_cash_target", { portfolio_id: 3 }),
      /cash_target_weight/
    );

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/portfolios/3/cash_target",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.equal(requests[1].path, "/api/v1/portfolios/3/cash_target?view=7");

    assert.deepEqual(requests[2], {
      method: "PUT",
      path: "/api/v1/portfolios/3/cash_target",
      body: { cash_target_weight: "0.05" },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3].body, { view: 7, cash_target_weight: "0.2" });
    assert.deepEqual(requests[4].body, { cash_target_weight: null });
    assert.equal(requests.length, 5);
  });

  it("issues a GET to /allocation for portfolixir.portfolios.allocation", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        classification_id: 5,
        categories: [
          // drift_weight = actual - target (positive = overweight, ADR-0023).
          { category_id: 9, actual_weight: "0.4", target_weight: "0.25", drift_weight: "0.15" }
        ]
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/allocation?classification_id=5");
    assert.match(result.content[0].text, /0\.15/);
  });

  it("issues a GET to /risk for portfolixir.portfolios.risk", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        steerable_basis: "1000",
        top_holdings: [{ security_id: 9, weight: "60", severity: "hard" }],
        hhi: { value: "4382", band: "concentrated" },
        asset_class_violations: []
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 3 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/risk");
    assert.equal(requests[0].token, "Bearer api-token");
    assert.match(result.content[0].text, /concentrated/);
    assert.match(result.content[0].text, /hard/);
  });

  it("encodes risk overrides (top_n, caps, bands) as bracketed query params", async () => {
    const { client, requests } = createRecordingClient({ data: { top_holdings: [] } });

    await callTool(client, "portfolixir.portfolios.risk", {
      portfolio_id: 3,
      top_n: 5,
      asset_class_caps: { equity: "50", etf: "30" },
      hhi_bands: { low: "1500", high: "5000" },
      etf_thresholds: { warn: "25" }
    });

    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/risk?top_n=5&asset_class_caps%5Bequity%5D=50" +
        "&asset_class_caps%5Betf%5D=30&hhi_bands%5Blow%5D=1500&hhi_bands%5Bhigh%5D=5000" +
        "&etf_thresholds%5Bwarn%5D=25"
    );
  });

  it("routes cash_accounts.set_balance to POST /cash_accounts/:id/balance", async () => {
    const { client, requests } = createRecordingClient({
      data: { id: 12, type: "balance_adjustment" },
      status: 201
    });

    await callTool(client, "portfolixir.cash_accounts.set_balance", {
      id: 3,
      date: "2026-06-01",
      amount: "4250.00"
    });

    assert.deepEqual(requests[0], {
      method: "POST",
      path: "/api/v1/cash_accounts/3/balance",
      body: { date: "2026-06-01", amount: "4250.00" },
      token: "Bearer api-token"
    });
  });

  it("issues a GET to /performance for portfolixir.portfolios.performance", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, period: "ytd", ttwror: "0.0825", irr: "0.0791" }
    });

    const result = await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 3,
      period: "ytd",
      series: true
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/portfolios/3/performance?period=ytd&series=true");
    assert.match(result.content[0].text, /0\.0825/);
    // The money-weighted IRR is surfaced alongside TTWROR, unchanged.
    assert.match(result.content[0].text, /0\.0791/);
    assert.equal((result.structuredContent as any).data.irr, "0.0791");
  });

  // ADR-0046 (#572): the benchmark twins forward the selector and the period
  // parameters to the two benchmark reads; a malformed selector never leaves
  // the companion.
  it("issues a GET to /performance/benchmark for the two benchmark tools", async () => {
    const { client, requests } = createRecordingClient({
      data: {
        portfolio_id: 3,
        period: "ytd",
        savings_plan: { end_value_delta: "200", benchmark_end_value: "1500" }
      }
    });

    const result = await callTool(client, "portfolixir.portfolios.benchmark", {
      portfolio_id: 3,
      benchmark: "rate:0.02",
      period: "ytd",
      series: true,
      view: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/benchmark?benchmark=rate%3A0.02&period=ytd&series=true&view=5"
    );
    assert.equal((result.structuredContent as any).data.savings_plan.end_value_delta, "200");

    await callTool(client, "portfolixir.views.benchmark", {
      id: 2,
      benchmark: "security:7",
      year: 2025
    });

    assert.equal(requests[1].method, "GET");
    assert.equal(requests[1].path, "/api/v1/views/2/performance/benchmark?benchmark=security%3A7&year=2025");

    await assert.rejects(
      callTool(client, "portfolixir.portfolios.benchmark", { portfolio_id: 3, benchmark: "index:7" })
    );
    assert.equal(requests.length, 2);
  });

  it("issues a GET to /journal with filters for portfolixir.journal.list", async () => {
    const { client, requests } = createRecordingClient({
      data: [
        { id: 1, resource_type: "security", operation: "create", actor_type: "owner_ui" }
      ],
      meta: { as_of: "2026-06-14T00:00:00Z", order: "inserted_at:desc,id:desc", count: 1 }
    });

    const result = await callTool(client, "portfolixir.journal.list", {
      resource_type: "security",
      operation: "create",
      limit: 50
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/journal?resource_type=security&operation=create&limit=50"
    );
    assert.equal((result.structuredContent as any).data[0].resource_type, "security");
  });

  // User story (ADR-0050 §12, L5a, #328):
  // As the agent auditing what happened to a household's accounts,
  // I want the merge records as a read-only tool,
  // so that I can explain a missing account or a former name.
  //
  // Acceptance criteria:
  // - portfolixir.merges.list routes to GET /api/v1/merges with limit.
  // - It is read-only, and its description says what each record carries,
  //   that the manifest is summarized as counts — the removed bookings also
  //   per reason (deleted_by_reason) —, that there is no unmerge, and where
  //   the operator reads the same list (Sprint 17 V1: Accounts & depots).
  it("routes portfolixir.merges.list to GET /api/v1/merges and says what it answers", async () => {
    const { client, requests } = createRecordingClient({ data: [], meta: { count: 0 } });

    await callTool(client, "portfolixir.merges.list", {});
    await callTool(client, "portfolixir.merges.list", { limit: 5 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/merges");
    assert.equal(requests[1].path, "/api/v1/merges?limit=5");
    await assert.rejects(callTool(client, "portfolixir.merges.list", { limit: 0 }), /limit/);

    const tool = listTools().find((entry) => entry.name === "portfolixir.merges.list");
    assert.equal(tool?.annotations.readOnlyHint, true);
    assert.match(tool?.description ?? "", /newest first/);
    assert.match(tool?.description ?? "", /manifest_summary/);
    // Sprint 17 V1: the removed bookings per reason, beside the total.
    assert.match(tool?.description ?? "", /deleted_by_reason/);
    assert.match(tool?.description ?? "", /internal_transfer, collapsed_duplicate, folded_anchor, collapsed_split/);
    assert.match(tool?.description ?? "", /merged_into/);
    // It names where a merged-away id answers so (L3–L5 review, SF-1).
    assert.match(tool?.description ?? "", /every route under a security/);
    assert.doesNotMatch(tool?.description ?? "", /elsewhere/);
    assert.match(tool?.description ?? "", /no unmerge/);
    assert.match(tool?.description ?? "", /Merges section at the end of Accounts & depots/);
    assert.doesNotMatch(tool?.description ?? "", /lands no later than/);
  });

  it("forwards the view scope param on the analytics tools", async () => {
    const { client, requests } = createRecordingClient({ data: { portfolio_id: 3 } });

    await callTool(client, "portfolixir.portfolios.valuation", { portfolio_id: 3, view: 5 });
    await callTool(client, "portfolixir.portfolios.allocation", {
      portfolio_id: 3,
      classification_id: 7,
      view: 5
    });
    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 3,
      period: "ytd",
      view: 5
    });
    await callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 3, view: 5, top_n: 4 });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/valuation?view=5");
    assert.equal(requests[1].path, "/api/v1/portfolios/3/allocation?classification_id=7&view=5");
    assert.equal(requests[2].path, "/api/v1/portfolios/3/performance?period=ytd&view=5");
    assert.equal(requests[3].path, "/api/v1/portfolios/3/risk?view=5&top_n=4");
  });

  it("routes bucket CRUD tools to the /buckets endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1, name: "Retirement" } });

    await callTool(client, "portfolixir.buckets.list", {});
    await callTool(client, "portfolixir.buckets.get", { id: 1 });
    await callTool(client, "portfolixir.buckets.create", { bucket: { name: "Retirement" } });
    await callTool(client, "portfolixir.buckets.update", { id: 1, bucket: { color: "#0f766e" } });
    await callTool(client, "portfolixir.buckets.delete", { id: 1 });

    assert.deepEqual(requests[0], {
      method: "GET",
      path: "/api/v1/buckets",
      body: undefined,
      token: "Bearer api-token"
    });
    assert.equal(requests[1].path, "/api/v1/buckets/1");
    assert.deepEqual(requests[2], {
      method: "POST",
      path: "/api/v1/buckets",
      body: { bucket: { name: "Retirement" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3], {
      method: "PATCH",
      path: "/api/v1/buckets/1",
      body: { bucket: { color: "#0f766e" } },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[4], {
      method: "DELETE",
      path: "/api/v1/buckets/1",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story (ADR-0024, epic story 2): as an MCP client I want the bucket
  // dimension on create, so that the LLM can distinguish the exclusive scope
  // dimension from free overlapping tags.
  it("passes the bucket dimension through on create and rejects unknown values", async () => {
    const { client, requests } = createRecordingClient({
      data: { id: 1, name: "Main", dimension: "scope" }
    });

    await callTool(client, "portfolixir.buckets.create", {
      bucket: { name: "Main", dimension: "scope" }
    });

    assert.deepEqual(requests[0].body, { bucket: { name: "Main", dimension: "scope" } });

    // The zod validator (enforced by the MCP server layer) pins the closed
    // dimension taxonomy.
    const create = listTools().find((tool) => tool.name === "portfolixir.buckets.create");
    assert.ok(create?.zodSchema.safeParse({ bucket: { name: "Main", dimension: "scope" } }).success);
    assert.ok(!create?.zodSchema.safeParse({ bucket: { name: "Bad", dimension: "layer" } }).success);
  });

  it("routes view CRUD and set_buckets to the /views endpoints", async () => {
    await assertSent([
      ["the views", "portfolixir.views.list", {}, "GET /api/v1/views"],
      ["a view", "portfolixir.views.get", { id: 2 }, "GET /api/v1/views/2"],
      [
        "a new view",
        "portfolixir.views.create",
        { view: { name: "Liquid" } },
        "POST /api/v1/views",
        { view: { name: "Liquid" } }
      ],
      [
        "a view's rule",
        "portfolixir.views.update",
        { id: 2, view: { include_all: false } },
        "PATCH /api/v1/views/2",
        { view: { include_all: false } }
      ],
      [
        "a view's buckets",
        "portfolixir.views.set_buckets",
        { id: 2, include: [3, 4], exclude: [9] },
        "PUT /api/v1/views/2/buckets",
        { include: [3, 4], exclude: [9] }
      ],
      ["a view removed", "portfolixir.views.delete", { id: 2 }, "DELETE /api/v1/views/2"]
    ]);
  });

  // User story: as an MCP client I want one tool for a view's cross-portfolio
  // total wealth, so that the LLM never has to sum portfolio valuations itself.
  it("issues a GET to /views/:id/valuation for portfolixir.views.valuation", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, total_with_cash: "750", overlap: { overlapping: false } }
    });

    const result = await callTool(client, "portfolixir.views.valuation", { id: 2 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/views/2/valuation");
    assert.equal((result.structuredContent as any).data.total_with_cash, "750");
  });

  // User story (#1007; Sprint 18 plan D-5):
  // As the agent meeting a fresh instance, which has no view,
  // I want the total across every portfolio from the view valuation tool
  // with no id,
  // so that my first figure costs one read, not a catch-all view created
  // first or a sum of portfolios.
  //
  // Acceptance criteria:
  // - Without id the tool reads GET /api/v1/valuation, include_positions
  //   passed on as on the view read; with an id it is unchanged.
  // - The schema requires nothing, and the description says what an omitted
  //   id reads.
  // - It claims the dashboard's figure only under the conditions that make
  //   it true (PR β review): the dashboard values its card in the first
  //   portfolio's base currency and follows the default view.
  it("reads the total across every portfolio when views.valuation has no id", async () => {
    const { client, requests } = createRecordingClient({ data: { view_id: null } });

    await callTool(client, "portfolixir.views.valuation", {});
    await callTool(client, "portfolixir.views.valuation", { include_positions: false });
    await callTool(client, "portfolixir.views.valuation", { id: 2 });

    assert.deepEqual(
      requests.map((request) => request.path),
      ["/api/v1/valuation", "/api/v1/valuation?include_positions=false", "/api/v1/views/2/valuation"]
    );

    const tool = listTools().find((candidate) => candidate.name === "portfolixir.views.valuation");
    assert.equal(tool?.inputSchema.required, undefined);
    assert.equal(tool?.inputSchema.properties.id.type, "integer");
    assert.match(tool?.description ?? "", /Omit id for the total of every account/);
    assert.match(
      tool?.description ?? "",
      /the dashboard's total if the first portfolio is in EUR and no default view is set/
    );
    assert.doesNotMatch(tool?.description ?? "", /Gesamt/);
  });

  // User story (#1056; Sprint 19 plan D-7):
  // As the agent asked how everything did, with no view picked,
  // I want the view performance, benchmark and contribution tools to read
  // every account when I give them no id,
  // so that the operator's Everything scope costs one read, not a catch-all
  // view created first or a sum of portfolios.
  //
  // Acceptance criteria:
  // - Without id each tool reads its view-less route (GET /api/v1/performance,
  //   /performance/benchmark, /performance/contribution) with the same query
  //   parameters; with an id each is unchanged.
  // - id is optional in each schema; the benchmark tool still requires
  //   benchmark, and a call without it never leaves the companion.
  // - Each description says what an omitted id reads: every account, in EUR.
  it("reads every account when the view performance family has no id", async () => {
    const { client, requests } = createRecordingClient({ data: { view_id: null } });

    await callTool(client, "portfolixir.views.performance", {});
    await callTool(client, "portfolixir.views.performance", { period: "ytd", series: true });
    await callTool(client, "portfolixir.views.benchmark", { benchmark: "security:7", year: 2025 });
    await callTool(client, "portfolixir.views.contribution", { from: "2025-01-01", to: "2025-06-30" });
    await callTool(client, "portfolixir.views.performance", { id: 3 });
    await callTool(client, "portfolixir.views.benchmark", { id: 3, benchmark: "rate:0" });
    await callTool(client, "portfolixir.views.contribution", { id: 3 });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [
        ["GET", "/api/v1/performance"],
        ["GET", "/api/v1/performance?period=ytd&series=true"],
        ["GET", "/api/v1/performance/benchmark?benchmark=security%3A7&year=2025"],
        ["GET", "/api/v1/performance/contribution?from=2025-01-01&to=2025-06-30"],
        ["GET", "/api/v1/views/3/performance"],
        ["GET", "/api/v1/views/3/performance/benchmark?benchmark=rate%3A0"],
        ["GET", "/api/v1/views/3/performance/contribution"]
      ]
    );

    // The refusal names the missing field.
    await assert.rejects(
      callTool(client, "portfolixir.views.benchmark", {}),
      /"path": \[\s*"benchmark"\s*\]/
    );
    assert.equal(requests.length, 7);

    const tools = listTools();
    for (const name of ["portfolixir.views.performance", "portfolixir.views.contribution"]) {
      const tool = tools.find((candidate) => candidate.name === name);
      assert.equal(tool?.inputSchema.required, undefined, name);
      assert.equal(tool?.inputSchema.properties.id.type, "integer", name);
      assert.match(tool?.description ?? "", /with no id, every account in EUR/, name);
    }

    const benchmark = tools.find((candidate) => candidate.name === "portfolixir.views.benchmark");
    assert.deepEqual(benchmark?.inputSchema.required, ["benchmark"]);
    assert.equal(benchmark?.inputSchema.properties.id.type, "integer");
    assert.match(benchmark?.description ?? "", /with no id, every account in EUR/);
  });

  // User story (#577): as an MCP client I want a view's cross-portfolio
  // TTWROR/IRR from one tool, so that the performance figures cover exactly
  // the accounts the view valuation covers.
  it("issues a GET to /views/:id/performance for portfolixir.views.performance", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, ttwror: "0.15", irr: "0.12" }
    });

    const result = await callTool(client, "portfolixir.views.performance", {
      id: 2,
      period: "ytd",
      series: true
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/views/2/performance?period=ytd&series=true");
    assert.equal((result.structuredContent as any).data.ttwror, "0.15");
  });

  // User story (#563): as an MCP client I want a previous year or a custom
  // from/to range as the performance period, matching the UI's period picker.
  // User story (FR-41, ADR-0051 §6 and §11):
  // As the operator's agent asking which position made how much of a
  // period's result,
  // I want one read-only tool per scope, twins of each other,
  // so that the answer comes from the API's contribution reads and states
  // its fields and its basis where I read the tool.
  //
  // Acceptance criteria:
  // - portfolixir.portfolios.contribution routes to GET
  //   /portfolios/:portfolio_id/performance/contribution with view, period,
  //   year and from/to; portfolixir.views.contribution to GET
  //   /views/:id/performance/contribution with period, year and from/to.
  // - Both are reads (readOnlyHint), so every profile lists them.
  // - Their schemas take no series and no financial value; the portfolio
  //   tool requires portfolio_id, the view tool id.
  // - The descriptions name the definition, the row fields, the remainder
  //   lines, the totals identity, the empty window, Decimal strings, as_of,
  //   stale and computation_basis.
  // - A period outside the enum never leaves the companion.
  it("issues a GET to /performance/contribution for the two contribution tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, totals: { result: "371", positions: "366", remainder: "5" } }
    });

    const result = await callTool(client, "portfolixir.portfolios.contribution", {
      portfolio_id: 3,
      period: "ytd",
      view: 5
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/contribution?period=ytd&view=5"
    );
    assert.equal((result.structuredContent as any).data.totals.result, "371");

    await callTool(client, "portfolixir.portfolios.contribution", {
      portfolio_id: 3,
      from: "2025-01-01",
      to: "2025-06-30"
    });
    // The contribution has no series: one passed is refused by name (N-08),
    // and nothing is sent.
    await assert.rejects(
      callTool(client, "portfolixir.views.contribution", { id: 2, year: 2025, series: true }),
      /"series"/
    );
    assert.equal(requests.length, 2);
    await callTool(client, "portfolixir.views.contribution", { id: 2, year: 2025 });

    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/3/performance/contribution?from=2025-01-01&to=2025-06-30"
    );
    assert.equal(requests[2].method, "GET");
    assert.equal(requests[2].path, "/api/v1/views/2/performance/contribution?year=2025");

    await assert.rejects(
      callTool(client, "portfolixir.portfolios.contribution", { portfolio_id: 3, period: "2w" })
    );
    assert.equal(requests.length, 3);

    const tools = listTools();
    const portfolioTool = tools.find((tool) => tool.name === "portfolixir.portfolios.contribution");
    const viewTool = tools.find((tool) => tool.name === "portfolixir.views.contribution");

    assert.deepEqual(portfolioTool?.inputSchema.required, ["portfolio_id"]);
    // #1056: with no id the view tool reads every account.
    assert.equal(viewTool?.inputSchema.required, undefined);
    assert.deepEqual(Object.keys(portfolioTool?.inputSchema.properties ?? {}).sort(), [
      "from",
      "period",
      "portfolio_id",
      "to",
      "view",
      "year"
    ]);
    assert.deepEqual(Object.keys(viewTool?.inputSchema.properties ?? {}).sort(), [
      "from",
      "id",
      "period",
      "to",
      "year"
    ]);

    for (const tool of [portfolioTool, viewTool]) {
      assert.equal(tool?.annotations.readOnlyHint, true, tool?.name);
      assert.equal(tool?.annotations.destructiveHint, false, tool?.name);

      for (const profile of ["read", "book", "full"] as const) {
        assert.ok(
          listTools({ profile }).some((listed) => listed.name === tool?.name),
          `${tool?.name} in ${profile}`
        );
      }
    }

    const portfolioText = portfolioTool?.description ?? "";
    for (const fragment of [
      /end_value - start_value - net_flows \+ income - costs/,
      /currency move included/,
      /held_at_start/,
      /unvalued_days/,
      /no_price\|no_rate/,
      /counts zero/,
      /largest first/,
      /interest, standalone_fees_and_taxes and cash_currency_effect/,
      /totals\.positions \+ totals\.remainder = totals\.result/,
      /start_date null/,
      /Decimal strings/,
      /as_of/,
      /stale/,
      /computation_basis/
    ]) {
      assert.match(portfolioText, fragment);
    }

    const viewText = viewTool?.description ?? "";
    assert.match(viewText, /portfolixir\.portfolios\.contribution shape/);
    assert.match(viewText, /portfolio_id null/);
    assert.match(viewText, /Decimal strings/);
  });

  // --- Sprint 28 S1 begin ---
  // User story (FR-56, Sprint 28 S1):
  // As the operator's agent reading a category the way the chart filters it,
  // I want category_id to take a category's id or "unclassified" at every
  // level, through both bands tools,
  // so that I read the same parts of a category the operator sees.
  //
  // Acceptance criteria:
  // - category_id "unclassified" passes through as the query parameter,
  //   with level category or total; an id with level category too.
  // - Any other string never leaves the companion.
  // - The descriptions name the filter, the direct band and that a call
  //   without level answers category.
  it("passes category_id as a filter at every level, unclassified included", async () => {
    const { client, requests } = createRecordingClient({ data: { bands: [] } });

    await callTool(client, "portfolixir.portfolios.bands", {
      portfolio_id: 3,
      level: "category",
      category_id: "unclassified"
    });

    await callTool(client, "portfolixir.views.bands", { id: 2, level: "category", category_id: 7 });
    await callTool(client, "portfolixir.views.bands", { level: "total", category_id: "unclassified" });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/performance/bands?level=category&category_id=unclassified",
        "/api/v1/views/2/performance/bands?level=category&category_id=7",
        "/api/v1/performance/bands?level=total&category_id=unclassified"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.views.bands", { category_id: "none" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { category_id: 0 }));
    assert.equal(requests.length, 3);

    const text = listTools().find((tool) => tool.name === "portfolixir.portfolios.bands")?.description ?? "";
    for (const fragment of [/category_id filters every level/, /kind direct/, /unclassified/, /category \(default/]) {
      assert.match(text, fragment);
    }
  });
  // --- Sprint 28 S1 end ---

  // --- Sprint 28 S3 begin ---
  // User story (FR-57, Sprint 28 S3; coverage rule):
  // As the operator's agent comparing how the parts of a view did,
  // I want both bands tools to take scale=ttwror,
  // so that I read each band's own TTWROR line the chart's TTWROR mode draws.
  //
  // Acceptance criteria:
  // - scale "ttwror" and "value" pass through as the query parameter, in
  //   both tools; any other value never leaves the companion.
  // - The schema lists scale as the enum value, ttwror; the descriptions
  //   name the line's returns, its flows, its 0 % start and parent.
  it("passes scale=ttwror through both bands tools", async () => {
    const { client, requests } = createRecordingClient({ data: { bands: [] } });

    await callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, scale: "ttwror" });
    await callTool(client, "portfolixir.views.bands", { id: 2, level: "security", scale: "value" });
    await callTool(client, "portfolixir.views.bands", { scale: "ttwror", category_id: 7 });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/performance/bands?scale=ttwror",
        "/api/v1/views/2/performance/bands?level=security&scale=value",
        "/api/v1/performance/bands?category_id=7&scale=ttwror"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.views.bands", { scale: "percent" }));
    await assert.rejects(callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, scale: "TTWROR" }));
    assert.equal(requests.length, 3);

    for (const name of ["portfolixir.portfolios.bands", "portfolixir.views.bands"]) {
      const tool = listTools().find((candidate) => candidate.name === name);
      const scale = (tool?.inputSchema as { properties: Record<string, { enum?: string[] }> }).properties
        .scale;
      assert.deepEqual(scale?.enum, ["value", "ttwror"], name);
    }

    const text = listTools().find((tool) => tool.name === "portfolixir.portfolios.bands")?.description ?? "";
    for (const fragment of [/scale=ttwror/, /returns/, /buys, sells, deliveries/, /0 %/, /parent/]) {
      assert.match(text, fragment);
    }
  });
  // --- Sprint 28 S3 end ---

  // User story (I23, FR-53; coverage rule):
  // As the operator's agent asking what a scope's wealth is made of,
  // I want one read-only tool per scope, twins of each other, that answers
  // the value series split into bands,
  // so that I read the same bands the stacked chart draws, from the API.
  //
  // Acceptance criteria:
  // - portfolixir.portfolios.bands routes to GET
  //   /portfolios/:portfolio_id/performance/bands with view, period, year,
  //   from/to, level, classification_id, category_id and sort;
  //   portfolixir.views.bands to GET /views/:id/performance/bands, or with
  //   no id to GET /performance/bands, without view.
  // - Both are reads (readOnlyHint), so every profile lists them.
  // - level and sort are enums; a value outside them never leaves the
  //   companion.
  // - The descriptions name the levels, the band fields, the merge into
  //   other, the change, Decimal strings and computation_basis.
  // - portfolixir.views.bands passes base_currency (three capital letters,
  //   the closing act's money lens, M1), so the agent reads the figures the
  //   screen draws in its base currency; a malformed code never leaves the
  //   companion.
  it("issues a GET to /performance/bands for the two bands tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 3, level: "category", bands: [] }
    });

    const result = await callTool(client, "portfolixir.portfolios.bands", {
      portfolio_id: 3,
      period: "ytd",
      view: 5,
      level: "security",
      category_id: 7,
      sort: "change"
    });

    assert.equal(requests[0].method, "GET");
    assert.equal(
      requests[0].path,
      "/api/v1/portfolios/3/performance/bands?period=ytd&view=5&level=security&category_id=7&sort=change"
    );
    assert.equal((result.structuredContent as any).data.level, "category");

    await callTool(client, "portfolixir.views.bands", { id: 2, year: 2025, classification_id: 4 });
    await callTool(client, "portfolixir.views.bands", { from: "2025-01-01", to: "2025-06-30" });

    assert.equal(requests[1].path, "/api/v1/views/2/performance/bands?year=2025&classification_id=4");
    assert.equal(requests[2].path, "/api/v1/performance/bands?from=2025-01-01&to=2025-06-30");

    await callTool(client, "portfolixir.views.bands", { period: "1y", base_currency: "USD" });
    assert.equal(requests[3].path, "/api/v1/performance/bands?period=1y&base_currency=USD");

    await assert.rejects(callTool(client, "portfolixir.portfolios.bands", { portfolio_id: 3, level: "sector" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { sort: "name" }));
    await assert.rejects(callTool(client, "portfolixir.views.bands", { base_currency: "usd" }));
    assert.equal(requests.length, 4);

    const tools = listTools();
    const portfolioTool = tools.find((tool) => tool.name === "portfolixir.portfolios.bands");
    const viewTool = tools.find((tool) => tool.name === "portfolixir.views.bands");

    assert.deepEqual(portfolioTool?.inputSchema.required, ["portfolio_id"]);
    assert.equal(viewTool?.inputSchema.required, undefined);
    assert.deepEqual(Object.keys(portfolioTool?.inputSchema.properties ?? {}).sort(), [
      "category_id",
      "classification_id",
      "from",
      "level",
      "period",
      "portfolio_id",
      "scale",
      "sort",
      "to",
      "view",
      "year"
    ]);
    assert.deepEqual(Object.keys(viewTool?.inputSchema.properties ?? {}).sort(), [
      "base_currency",
      "category_id",
      "classification_id",
      "from",
      "id",
      "level",
      "period",
      "scale",
      "sort",
      "to",
      "year"
    ]);

    for (const tool of [portfolioTool, viewTool]) {
      assert.equal(tool?.annotations.readOnlyHint, true, tool?.name);
      assert.equal(tool?.annotations.destructiveHint, false, tool?.name);

      for (const profile of ["read", "book", "full"] as const) {
        assert.ok(
          listTools({ profile }).some((listed) => listed.name === tool?.name),
          `${tool?.name} in ${profile}`
        );
      }
    }

    const portfolioText = portfolioTool?.description ?? "";
    for (const fragment of [
      /sum to it exactly on every date/,
      /total/,
      /unclassified/,
      /category_id/,
      /color/,
      /share/,
      /\(end_value - start_value - net_flows\) \/ start_value/,
      /other/,
      /ties by name/,
      /category of today/,
      /counts zero/,
      /Decimal strings/,
      /computation_basis/
    ]) {
      assert.match(portfolioText, fragment);
    }

    const viewText = viewTool?.description ?? "";
    assert.match(viewText, /portfolixir\.portfolios\.bands shape/);
    assert.match(viewText, /portfolio_id null/);
  });

  it("forwards year and from/to period params on the performance tools", async () => {
    const { client, requests } = createRecordingClient({
      data: { portfolio_id: 1, ttwror: "0.1" }
    });

    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 1,
      year: 2025
    });
    await callTool(client, "portfolixir.portfolios.performance", {
      portfolio_id: 1,
      from: "2025-01-01",
      to: "2025-12-31"
    });
    await callTool(client, "portfolixir.views.performance", {
      id: 2,
      year: 2025
    });

    assert.equal(requests[0].path, "/api/v1/portfolios/1/performance?year=2025");
    assert.equal(
      requests[1].path,
      "/api/v1/portfolios/1/performance?from=2025-01-01&to=2025-12-31"
    );
    assert.equal(requests[2].path, "/api/v1/views/2/performance?year=2025");
  });

  it("defaults omitted view bucket sets to empty arrays", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 2 } });

    await callTool(client, "portfolixir.views.set_buckets", { id: 2 });

    assert.deepEqual(requests[0].body, { include: [], exclude: [] });
  });

  // #1315: set_buckets saves include_all with both sets, as the bucket picker
  // does, so a view created with "all" included narrows in one call; omitted,
  // the flag is not sent and stays as it is.
  it("forwards include_all on views.set_buckets only when given", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 2 } });

    await callTool(client, "portfolixir.views.set_buckets", {
      id: 2,
      include: [3],
      include_all: false
    });

    assert.deepEqual(requests[0].body, { include: [3], exclude: [], include_all: false });

    const description =
      listTools().find((tool) => tool.name === "portfolixir.views.set_buckets")?.description ?? "";
    assert.match(description, /include_all/);
    assert.match(description, /left as it is/);
  });

  it("routes bucket assignment tools to the depot/cash/position endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: { bucket_ids: [3] } });

    await callTool(client, "portfolixir.securities_accounts.set_buckets", {
      id: 1,
      bucket_ids: [3, 4]
    });
    await callTool(client, "portfolixir.cash_accounts.set_buckets", { id: 2, bucket_ids: [5] });
    await callTool(client, "portfolixir.securities_accounts.set_position_buckets", {
      id: 1,
      security_id: 7,
      bucket_ids: [3]
    });
    await callTool(client, "portfolixir.securities_accounts.clear_position_buckets", {
      id: 1,
      security_id: 7
    });

    assert.deepEqual(requests[0], {
      method: "PUT",
      path: "/api/v1/securities_accounts/1/buckets",
      body: { bucket_ids: [3, 4] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/cash_accounts/2/buckets",
      body: { bucket_ids: [5] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2], {
      method: "PUT",
      path: "/api/v1/securities_accounts/1/positions/7/buckets",
      body: { bucket_ids: [3] },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[3], {
      method: "DELETE",
      path: "/api/v1/securities_accounts/1/positions/7/buckets",
      body: undefined,
      token: "Bearer api-token"
    });
  });

  // User story: as an MCP client I want to read and set the default view
  // (ADR-0024), so that the Wealth page / dashboard scope is scriptable.
  // No financial decimals are involved in this preference.
  it("routes the default-view preference tools to /settings/default_view", async () => {
    const { client, requests } = createRecordingClient({
      data: { view_id: 2, view: { id: 2, name: "Mine" } }
    });

    const result = await callTool(client, "portfolixir.settings.get_default_view", {});
    await callTool(client, "portfolixir.settings.set_default_view", { view_id: 2 });
    // Omitted view_id clears back to Everything (view_id null).
    await callTool(client, "portfolixir.settings.set_default_view", {});

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/settings/default_view");
    assert.equal((result.structuredContent as any).data.view.name, "Mine");
    assert.deepEqual(requests[1], {
      method: "PUT",
      path: "/api/v1/settings/default_view",
      body: { view_id: 2 },
      token: "Bearer api-token"
    });
    assert.deepEqual(requests[2].body, { view_id: null });
  });

  it("records the explicit-empty position override with an empty bucket_ids array", async () => {
    const { client, requests } = createRecordingClient({ data: { override: "explicit_empty" } });

    await callTool(client, "portfolixir.securities_accounts.set_position_buckets", {
      id: 1,
      security_id: 7
    });

    assert.deepEqual(requests[0].body, { bucket_ids: [] });
  });

  it("maps invalid tool names and upstream API errors to clear failures", async () => {
    const client = createApiClient({
      baseUrl: "http://portfolixir.test",
      token: "api-token",
      fetch: async () =>
        new Response(JSON.stringify({ errors: { name: ["can't be blank"] } }), {
          status: 422,
          headers: { "content-type": "application/json" }
        })
    });

    await assert.rejects(
      callTool(client, "portfolixir.unknown", {}),
      /Unknown Portfolixir MCP tool/
    );

    // Zod-valid payload (all required fields present) so the call reaches the
    // API and the upstream 422 is what surfaces — schema-invalid payloads now
    // fail earlier, in callTool's own validation.
    await assert.rejects(
      callTool(client, "portfolixir.securities.create", {
        security: { name: "", currency_code: "EUR" }
      }),
      /Portfolixir API request failed/
    );
  });

  // User story:
  // As an MCP operator whose security got a new ISIN through a corporate
  // action, I want a dedicated isin_change tool plus alias visibility and a
  // journaled alias delete (ADR-0029 §3, AR-11 parity), so that imports keep
  // matching the security via its former ISIN.
  it("routes securities.get to GET /api/v1/securities/:id", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 7 } });

    await callTool(client, "portfolixir.securities.get", { id: 7 });

    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/securities/7");
  });

  it("routes isin_change to POST /securities/:id/isin-change with the body", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 7 } });

    await callTool(client, "portfolixir.securities.isin_change", {
      security_id: 7,
      new_isin: "DE0007654321",
      changed_on: "2026-07-01",
      note: "merger rename"
    });

    assert.equal(requests[0].method, "POST");
    assert.equal(requests[0].path, "/api/v1/securities/7/isin-change");
    assert.deepEqual(requests[0].body, {
      isin_change: {
        new_isin: "DE0007654321",
        changed_on: "2026-07-01",
        note: "merger rename"
      }
    });
  });

  // User story (E25 S5, G23):
  // As the operating agent, I want the ISIN-change and security-update tools
  // to state which identifiers the catalog refuses, so that a lookalike never
  // replaces the identifier the exports carry and a 422 reads as a rule.
  it("states the catalog's identifier rules on isin_change and securities.update", () => {
    const find = (name: string) => listTools().find((tool) => tool.name === name);
    const isin = find("portfolixir.securities.isin_change")?.description ?? "";
    assert.match(isin, /check digit/);
    const update = find("portfolixir.securities.update")?.description ?? "";
    assert.match(update, /check digit/);
    assert.match(update, /WKN of six letters or digits/);
    assert.match(update, /printable ASCII/);
    assert.match(update, /format characters/);
  });

  it("rejects an isin_change call without new_isin before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 7 } });

    await assert.rejects(
      callTool(client, "portfolixir.securities.isin_change", { security_id: 7 })
    );

    assert.equal(requests.length, 0);
  });

  it("routes delete_isin_alias to DELETE /securities/:id/identifier_aliases/:alias_id", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.securities.delete_isin_alias", {
      security_id: 7,
      alias_id: 3
    });

    assert.equal(requests[0].method, "DELETE");
    assert.equal(requests[0].path, "/api/v1/securities/7/identifier_aliases/3");
  });

  // User story:
  // As the operating LLM agent,
  // I want the profile tools to say that a taxpayer liable for church tax
  // needs the rate, so that I send it instead of meeting the API's refusal.
  it("the tax profile tools say that a liable profile needs its church-tax rate", () => {
    const tool = (name: string) => listTools().find((candidate) => candidate.name === name);
    const create = tool("portfolixir.tax_profiles.create");
    const rate = (create?.inputSchema.properties as Record<string, { description?: string }>)
      .church_tax_rate;

    assert.match(create?.description ?? "", /must be above 0 on a liable profile and 0 otherwise/);
    assert.match(rate.description ?? "", /required when liable/);
    assert.match(
      tool("portfolixir.tax_profiles.update")?.description ?? "",
      /A liable profile needs church_tax_rate above 0/
    );
  });

  // User story (2026-07-25, ADR-0031, story 19.5):
  // As the operating LLM agent,
  // I want the recorded tax snapshots and the trim budget over MCP,
  // so that I can size a trim without scraping PDFs.
  it("routes the tax configuration tools to their /tax endpoints", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.tax_parameters.list", { jurisdiction: "DE" });
    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/tax/parameters?jurisdiction=DE");

    await callTool(client, "portfolixir.tax_parameters.upsert", {
      tax_year: 2027,
      capital_gains_tax_rate: "0.25",
      solidarity_surcharge_rate: "0.055",
      saver_allowance_single: "1100.00",
      saver_allowance_joint: "2200.00"
    });
    assert.equal(requests[1].method, "PUT");
    assert.equal(requests[1].path, "/api/v1/tax/parameters");
    assert.equal(requests[1].body.parameters.jurisdiction, "DE");
    assert.equal(requests[1].body.parameters.saver_allowance_single, "1100.00");

    await callTool(client, "portfolixir.tax_profiles.create", {
      holder: "Owner",
      valid_from: "2024-01-01"
    });
    assert.equal(requests[2].method, "POST");
    assert.equal(requests[2].path, "/api/v1/tax/profiles");
    assert.deepEqual(requests[2].body, {
      profile: { holder: "Owner", valid_from: "2024-01-01" }
    });

    await callTool(client, "portfolixir.tax_profiles.update", {
      profile_id: 4,
      church_tax_liable: true,
      church_tax_rate: "0.09"
    });
    assert.equal(requests[3].method, "PATCH");
    assert.equal(requests[3].path, "/api/v1/tax/profiles/4");
    // The path id does not ride along in the body.
    assert.deepEqual(requests[3].body, {
      profile: { church_tax_liable: true, church_tax_rate: "0.09" }
    });

    await callTool(client, "portfolixir.allowance_orders.put", {
      holder: "Owner",
      institution: "Example Bank",
      tax_year: 2025,
      amount_granted: "1000.00"
    });
    assert.equal(requests[4].method, "PUT");
    assert.equal(requests[4].path, "/api/v1/tax/allowance_orders");
    assert.equal(requests[4].body.allowance_order.amount_granted, "1000.00");

    await callTool(client, "portfolixir.allowance_orders.delete", { allowance_order_id: 9 });
    assert.equal(requests[5].method, "DELETE");
    assert.equal(requests[5].path, "/api/v1/tax/allowance_orders/9");
  });

  it("routes the tax snapshot tools and exposes every money field as a string", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.tax_snapshots.list", { holder: "Owner", tax_year: 2025 });
    assert.equal(requests[0].method, "GET");
    assert.equal(requests[0].path, "/api/v1/tax/statement_snapshots?holder=Owner&tax_year=2025");

    await callTool(client, "portfolixir.tax_snapshots.create", {
      institution: "Example Bank",
      holder: "Owner",
      tax_year: 2025,
      as_of: "2025-12-31",
      loss_pot_equities: "2500.00"
    });
    assert.equal(requests[1].method, "POST");
    assert.equal(requests[1].path, "/api/v1/tax/statement_snapshots");
    assert.equal(requests[1].body.statement_snapshot.loss_pot_equities, "2500.00");

    await callTool(client, "portfolixir.tax_snapshots.update", {
      snapshot_id: 3,
      allowance_used: "400.00"
    });
    assert.equal(requests[2].method, "PATCH");
    assert.equal(requests[2].path, "/api/v1/tax/statement_snapshots/3");
    assert.deepEqual(requests[2].body, { statement_snapshot: { allowance_used: "400.00" } });

    await callTool(client, "portfolixir.tax_snapshots.trim_budget", {
      holder: "Owner",
      tax_year: 2025
    });
    assert.equal(requests[3].method, "GET");
    assert.equal(requests[3].path, "/api/v1/tax/trim_budget?holder=Owner&tax_year=2025");

    const tools = listTools();
    const create = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.create");

    for (const field of [
      "taxable_income",
      "allowance_granted",
      "allowance_used",
      "loss_pot_equities",
      "loss_pot_other",
      "loss_carryforward_prior_years",
      "withholding_tax_pot",
      "withholding_tax_credited",
      "capital_gains_tax_withheld",
      "solidarity_surcharge_withheld",
      "church_tax_withheld"
    ]) {
      assert.equal(create?.inputSchema.properties[field].type, "string", field);
    }
  });

  // The agent must not try to reconstruct the pots from holdings: average cost
  // vs. mandated FIFO makes a derived pot wrong and invisibly so.
  it("tells the agent the tax pots are recorded, not derived, and why", async () => {
    const tools = listTools();
    const list = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.list");

    assert.ok(list?.description.includes("RECORDED, NOT DERIVED"));
    assert.ok(list?.description.includes("FIFO"));

    const budget = tools.find((tool) => tool.name === "portfolixir.tax_snapshots.trim_budget");
    assert.ok(budget?.description.includes("as_of"));
    assert.ok(budget?.description.includes("DECISION INPUT"));
  });

  it("rejects a tax snapshot without its identity before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await assert.rejects(
      callTool(client, "portfolixir.tax_snapshots.create", { institution: "Example Bank" })
    );

    assert.equal(requests.length, 0);
  });

  // User story (ADR-0044 §7, issue #750):
  // As the operating agent starting a research run,
  // I want the security's research log, the append tool and the three
  // hygiene reads as MCP tools wrapping the JSON API 1:1,
  // so that a run starts from one call and a refuted finding is withdrawn
  // by appending — the tool set has no update and no delete, by design.
  // ADR-0047 (FR-39): the per-security derived metrics, agent-first. The tool
  // wraps the read and its description carries the two things an agent would
  // otherwise get wrong — an insufficient_data marker is not an error to
  // retry, and the payload carries no verdict of any kind (§7, identity I6).
  it("wraps the per-security derived metrics and says what they are not", async () => {
    const { client, requests } = createRecordingClient({ data: { metrics: {} } });

    await callTool(client, "portfolixir.securities.metrics", { security_id: 7 });
    await callTool(client, "portfolixir.securities.metrics", {
      security_id: 7,
      as_of: "2026-09-19"
    });

    assert.deepEqual(requests, [
      {
        method: "GET",
        path: "/api/v1/securities/7/metrics",
        body: undefined,
        token: "Bearer api-token"
      },
      {
        method: "GET",
        path: "/api/v1/securities/7/metrics?as_of=2026-09-19",
        body: undefined,
        token: "Bearer api-token"
      }
    ]);

    const metrics = listTools().find((tool) => tool.name === "portfolixir.securities.metrics");
    assert.match(metrics?.description ?? "", /own currency/);
    assert.match(metrics?.description ?? "", /insufficient_data/);
    assert.match(metrics?.description ?? "", /NOT a reason to retry/);
    assert.match(metrics?.description ?? "", /no signal, recommendation, rating, score or action/);
  });

  // User story (Sprint 24, D1; FR-49; plan D-2):
  // As the agent preparing a decision about one position,
  // I want the position dossier as one read-only tool wrapping
  // GET /api/v1/securities/:id/dossier 1:1,
  // so that one call gives me every part, and its description tells me which
  // read each part mirrors and what is left out.
  //
  // Acceptance criteria:
  // - The tool sends one GET to /api/v1/securities/:id/dossier with the API
  //   token and nothing else; it takes only the id.
  // - It changes nothing (readOnlyHint), so every profile lists it.
  // - Its description names the seven parts, the reads they mirror, the
  //   parts left out with the reads that answer them, and the merged-away
  //   404 with errors.merged_into.
  it("wraps the position dossier as one read in every profile", async () => {
    const { client, requests } = createRecordingClient({ data: { security_id: 7 } });

    await callTool(client, "portfolixir.securities.dossier", { id: 7 });

    assert.deepEqual(requests, [
      {
        method: "GET",
        path: "/api/v1/securities/7/dossier",
        body: undefined,
        token: "Bearer api-token"
      }
    ]);

    const schema = listTools().find((tool) => tool.name === "portfolixir.securities.dossier")?.inputSchema;
    assert.deepEqual(Object.keys(schema?.properties ?? {}), ["id"]);
    assert.deepEqual(schema?.required, ["id"]);
    assert.equal(schema?.additionalProperties, false);

    for (const profile of ["read", "book", "full"] as const) {
      const listed = listTools({ profile }).find((tool) => tool.name === "portfolixir.securities.dossier");
      assert.equal(listed?.annotations.readOnlyHint, true, profile);
      assert.equal(listed?.annotations.destructiveHint, false, profile);
    }

    const description =
      listTools().find((tool) => tool.name === "portfolixir.securities.dossier")?.description ?? "";

    for (const part of ["security", "holdings", "metrics", "research", "events", "categories", "targets"]) {
      assert.match(description, new RegExp(`\\b${part}\\b`), part);
    }

    for (const read of [
      "securities.get",
      "holdings.list",
      "holdings.by_security",
      "securities.metrics",
      "notes.list",
      "events.list",
      "classifications.list",
      "targets.list_positions"
    ]) {
      assert.ok(description.includes(`portfolixir.${read}`) || description.includes(read), read);
    }

    assert.match(description, /quotes, trades, lots and transactions/);
    assert.match(description, /drift/);
    assert.match(description, /errors\.merged_into/);
    assert.match(description, /computation_basis/);
  });

  // User story (Sprint 24 closing act, D1; the agent's lens):
  // As the agent reading the dossier's targets part,
  // I want the description to say which plan its rows come from,
  // so that I never conclude "no target" when the only SOLL row sits in a
  // view's active plan.
  //
  // Acceptance criteria:
  // - The description names each portfolio's active plan of the unscoped view
  //   as the targets part's scope, and portfolixir.targets.list_positions
  //   with view= as the read of a view's plan.
  // User story (Sprint 24 closing act, D1; the agent's lens):
  // As the agent counting the dossier's holdings rows,
  // I want the description to say a row is one depot holding the security,
  // so that I do not read two rows as two portfolios.
  //
  // Acceptance criteria:
  // - The description says holdings.rows is one per depot (securities
  //   account) holding it, across portfolios, and no longer one per
  //   portfolio.
  it("says the dossier's holdings rows are one per depot", () => {
    const description =
      listTools().find((tool) => tool.name === "portfolixir.securities.dossier")?.description ?? "";

    assert.match(description, /holdings: rows, one per depot \(securities account\) holding it, across portfolios/);
    assert.doesNotMatch(description, /one per portfolio/);
  });

  it("names the plan the dossier's targets part reads", () => {
    const description =
      listTools().find((tool) => tool.name === "portfolixir.securities.dossier")?.description ?? "";

    assert.match(description, /targets: [^.]*each portfolio's active plan of the unscoped view/);
    assert.match(description, /a view's plan: portfolixir\.targets\.list_positions view=/);
  });

  // User story (Sprint 25, S2; FR-50, I18 modes 1 and 2; plan D-3):
  // As the agent asked what the operator's sales missed,
  // I want one read-only tool wrapping GET /api/v1/sales/hindsight with its
  // filters and the optional benchmark,
  // so that I hand over the server's figures, and its description tells me
  // what each span measures and that it judges no sale.
  //
  // Acceptance criteria:
  // - The tool sends one GET to /api/v1/sales/hindsight with the filters it
  //   was given as query parameters, and none it was not given.
  // - It changes nothing (readOnlyHint), so every profile lists it.
  // - Its description names the spans, the statuses and their reasons, the
  //   optional benchmark, the price-only basis and that it scores nothing and
  //   gives no verdict; from and to state the bounded date.
  it("wraps what a sale missed as one read in every profile", async () => {
    const { client, requests } = createRecordingClient({ data: { rows: [] } });

    await callTool(client, "portfolixir.sales.hindsight", {});
    await callTool(client, "portfolixir.sales.hindsight", {
      portfolio_id: 3,
      security_id: 9,
      from: "2025-01-01",
      to: "2025-12-31",
      benchmark: "security:12",
      limit: 50
    });
    await callTool(client, "portfolixir.sales.hindsight", { benchmark: "rate:0.02" });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path, request.body, request.token]),
      [
        ["GET", "/api/v1/sales/hindsight", undefined, "Bearer api-token"],
        [
          "GET",
          "/api/v1/sales/hindsight?portfolio_id=3&security_id=9&from=2025-01-01&to=2025-12-31&benchmark=security%3A12&limit=50",
          undefined,
          "Bearer api-token"
        ],
        ["GET", "/api/v1/sales/hindsight?benchmark=rate%3A0.02", undefined, "Bearer api-token"]
      ]
    );

    const schema = listTools().find((tool) => tool.name === "portfolixir.sales.hindsight")?.inputSchema as
      | { properties?: Record<string, { description?: string }>; required?: string[]; additionalProperties?: boolean }
      | undefined;
    assert.deepEqual(Object.keys(schema?.properties ?? {}), [
      "portfolio_id",
      "security_id",
      "from",
      "to",
      "benchmark",
      "limit",
      "include"
    ]);
    assert.equal(schema?.required, undefined);
    assert.equal(schema?.additionalProperties, false);
    assert.match(schema?.properties?.from?.description ?? "", /1900-01-01/);
    assert.match(schema?.properties?.to?.description ?? "", /1900-01-01/);
    assert.match(schema?.properties?.benchmark?.description ?? "", /with a stored quote/);

    for (const profile of ["read", "book", "full"] as const) {
      const listed = listTools({ profile }).find((tool) => tool.name === "portfolixir.sales.hindsight");
      assert.equal(listed?.annotations.readOnlyHint, true, profile);
      assert.equal(listed?.annotations.destructiveHint, false, profile);
    }

    const description =
      listTools().find((tool) => tool.name === "portfolixir.sales.hindsight")?.description ?? "";

    assert.match(description, /one row per sale booking/);
    for (const part of ["1m", "3m", "12m", "latest", "pending", "incomplete", "difference"]) {
      assert.match(description, new RegExp(`\\b${part}\\b`), part);
    }
    for (const reason of ["no_start_close", "no_end_close", "no_fx_rate", "no_benchmark_close"]) {
      assert.ok(description.includes(reason), reason);
    }
    assert.match(description, /rate:<decimal>/);
    assert.match(description, /security:<id> with a stored quote/);
    assert.match(description, /dividend payer's miss is understated/);
    assert.match(description, /IT SCORES NOTHING AND GIVES NO VERDICT/);
    assert.match(description, /\blimit\b/);
    assert.match(description, /\btruncated\b/);
    assert.match(description, /computation_basis/);
  });

  // --- Sprint 26 R2 begin ---
  // User story (Sprint 26, R2; ADR-0057 §4, I18 mode 3):
  // As the agent asked whether a switch was worth it,
  // I want the sale hindsight tool to take include reinvestment and its
  // description to say what the block is,
  // so that I hand over a comparison found by rule, before tax and price
  // only, and never present it as more.
  //
  // Acceptance criteria:
  // - include (only "reinvestment") is sent as include=reinvestment, beside
  //   benchmark when both are given.
  // - Any other include value, and any unknown key (a misspelled include),
  //   is refused before any request.
  // - The description names include reinvestment, that the buys are found
  //   by rule (the same cash account, 30 days, oldest proceeds first), the
  //   kept and the switched side, before tax with fees_inside and
  //   taxes_apart, price only with income_apart never added, unallocated
  //   and no_match.
  it("takes include reinvestment and says what a switch cost means", async () => {
    const { client, requests } = createRecordingClient({ data: { rows: [] } });

    await callTool(client, "portfolixir.sales.hindsight", { include: "reinvestment" });
    await callTool(client, "portfolixir.sales.hindsight", {
      benchmark: "rate:0.02",
      include: "reinvestment"
    });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/sales/hindsight?include=reinvestment",
        "/api/v1/sales/hindsight?benchmark=rate%3A0.02&include=reinvestment"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.sales.hindsight", { include: "reinvestmnt" }));
    await assert.rejects(callTool(client, "portfolixir.sales.hindsight", { include: "" }));
    for (const key of ["includ", "inclde", "Include"]) {
      await assert.rejects(
        callTool(client, "portfolixir.sales.hindsight", { [key]: "reinvestment" }),
        new RegExp(key),
        key
      );
    }
    assert.equal(requests.length, 2);

    const tool = listTools().find((entry) => entry.name === "portfolixir.sales.hindsight");
    const include = tool?.inputSchema.properties?.include as { type?: string; enum?: string[] } | undefined;
    assert.equal(include?.type, "string");
    assert.deepEqual(include?.enum, ["reinvestment"]);

    const description = tool?.description ?? "";
    assert.match(description, /include reinvestment/);
    assert.match(description, /FOUND BY RULE/);
    assert.match(description, /same cash account/);
    assert.match(description, /30 days/);
    assert.match(description, /oldest/);
    assert.match(description, /BEFORE TAX/);
    assert.match(description, /PRICE ONLY/);
    for (const part of [
      "kept",
      "switched",
      "fees_inside",
      "taxes_apart",
      "income_apart",
      "unallocated",
      "no_match",
      "share_of_proceeds_matched"
    ]) {
      assert.match(description, new RegExp(`\\b${part}\\b`), part);
    }
    assert.match(description, /never added/);
  });
  // --- Sprint 26 R2 end ---

  // --- Sprint 26 closing act R begin ---
  // User story (Sprint 26 closing act, A3; ADR-0046's rate:<decimal>):
  // As the agent asking what a sale missed against a savings rate,
  // I want the benchmark parameter's own description to give the rate's
  // scale,
  // so that I send rate:0.02 for 2 % a year and never rate:2 (200 %).
  //
  // Acceptance criteria:
  // - The benchmark property's description reads rate:0.02 = 2 % p.a. and
  //   names security:<id> with a stored quote (Sprint 29 B1, #1416).
  it("gives the benchmark rate's scale on the parameter itself", () => {
    const tool = listTools().find((entry) => entry.name === "portfolixir.sales.hindsight");
    const benchmark = tool?.inputSchema.properties?.benchmark as { description?: string } | undefined;
    assert.match(benchmark?.description ?? "", /rate:0\.02 = 2 % p\.a\./);
    assert.match(benchmark?.description ?? "", /security:<id> with a stored quote/);
  });
  // --- Sprint 26 closing act R end ---

  // --- S29 B1 begin ---
  // User story (Sprint 29 B1, #1416; ADR-0046's amendment of 2026-11-07):
  // As the agent comparing against the fund the operator holds,
  // I want every tool that takes benchmark=security:<id> to say that any
  // security with a stored quote is taken, flagged or not,
  // so that I do not ask the operator to flag a held fund, which would take
  // it out of the booking form and the data-quality checks.
  //
  // Acceptance criteria:
  // - The benchmark property of portfolios.benchmark, views.benchmark and
  //   sales.hindsight, and the descriptions of portfolios.benchmark,
  //   sales.hindsight and predictions.create, say "with a stored quote" and
  //   none of them says the security must be flagged is_benchmark.
  // - portfolios.benchmark names computation_basis.benchmark_security and
  //   its three values; views.benchmark answers its shape.
  it("says any security with a stored quote is a benchmark, flagged or not", () => {
    const tools = listTools();
    const find = (name: string) => tools.find((entry) => entry.name === name);
    const property = (name: string) =>
      ((find(name)?.inputSchema.properties?.benchmark as { description?: string } | undefined)
        ?.description ?? "");

    for (const name of [
      "portfolixir.portfolios.benchmark",
      "portfolixir.views.benchmark",
      "portfolixir.sales.hindsight"
    ]) {
      assert.match(property(name), /with a stored quote/, name);
      assert.doesNotMatch(property(name), /security flagged is_benchmark|<id> flagged is_benchmark/, name);
    }

    for (const name of [
      "portfolixir.portfolios.benchmark",
      "portfolixir.sales.hindsight",
      "portfolixir.predictions.create"
    ]) {
      const description = find(name)?.description ?? "";
      assert.match(description, /with a stored quote/, name);
      assert.doesNotMatch(description, /security flagged is_benchmark|<id> flagged is_benchmark|list flagged securities/, name);
    }

    assert.match(
      find("portfolixir.portfolios.benchmark")?.description ?? "",
      /benchmark_security \(flagged, held or unheld\)/
    );

    // The position_review prompt's benchmark line says the same.
    const review = JSON.stringify(getPrompt("position_review", undefined, "full"));
    assert.match(review, /security:<id> of a security with a stored quote/);
    assert.doesNotMatch(review, /security flagged is_benchmark/);
  });
  // --- S29 B1 end ---

  // User story (Sprint 25, F4; ADR-0055 §5):
  // As the operator's agent with a view on a position,
  // I want one write that records a call and three reads that resolve and
  // score the calls,
  // so that how much weight my calls deserve is a figure, not a memory,
  // and I learn before the first write that a call cannot be taken back.
  //
  // Acceptance criteria:
  // - predictions.create sends one POST to /api/v1/predictions with the
  //   prediction object; list, get and calibration send GETs with the
  //   filters they were given and none they were not.
  // - create is a write, not destructive and not idempotent, so book and
  //   full list it and read does not; the three reads are read-only and
  //   every profile lists them.
  // - create's schema requires model, takes probability as a string from
  //   "0.50" to "0.99" (a number, "0.49" and "1.00" are refused before any
  //   request) and states the bounded date on resolves_on; it takes no
  //   made_at, author or actor.
  // - Every description says a prediction is permanent: create's says it
  //   cannot be edited, withdrawn or deleted, that a mistaken one stays and
  //   counts and that a correction is a new prediction, and tells the agent
  //   to name its model; the reads say it briefly.
  it("records a permanent prediction and reads, resolves and scores them", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 1 } });
    const call = {
      security_id: 12,
      direction: "outperform",
      probability: "0.65",
      benchmark: "security:7",
      resolves_on: "2027-05-03",
      model: "example-model-1",
      note_id: 41,
      rationale: "The thesis entry's ramp-up."
    };

    await callTool(client, "portfolixir.predictions.create", call);
    await callTool(client, "portfolixir.predictions.list", {});
    await callTool(client, "portfolixir.predictions.list", {
      security_id: 12,
      status: "open",
      author: "agent",
      model: "example-model-1",
      due_before: "2027-01-01",
      limit: 20
    });
    await callTool(client, "portfolixir.predictions.get", { id: 5 });
    await callTool(client, "portfolixir.predictions.calibration", {});
    await callTool(client, "portfolixir.predictions.calibration", {
      author: "agent",
      model: "example-model-1",
      from: "2026-01-01",
      to: "2026-12-31"
    });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path, request.body]),
      [
        ["POST", "/api/v1/predictions", { prediction: call }],
        ["GET", "/api/v1/predictions", undefined],
        [
          "GET",
          "/api/v1/predictions?security_id=12&status=open&author=agent&model=example-model-1&due_before=2027-01-01&limit=20",
          undefined
        ],
        ["GET", "/api/v1/predictions/5", undefined],
        ["GET", "/api/v1/predictions/calibration", undefined],
        [
          "GET",
          "/api/v1/predictions/calibration?author=agent&model=example-model-1&from=2026-01-01&to=2026-12-31",
          undefined
        ]
      ]
    );

    const reads = ["portfolixir.predictions.list", "portfolixir.predictions.get", "portfolixir.predictions.calibration"];

    for (const profile of ["read", "book", "full"] as const) {
      const listed = listTools({ profile }).map((tool) => tool.name);
      for (const name of reads) {
        assert.ok(listed.includes(name), `${profile} lists ${name}`);
      }
      assert.equal(listed.includes("portfolixir.predictions.create"), profile !== "read", profile);
    }

    const create = listTools().find((tool) => tool.name === "portfolixir.predictions.create");
    assert.deepEqual(create?.annotations, {
      readOnlyHint: false,
      destructiveHint: false,
      idempotentHint: false,
      openWorldHint: false
    });
    for (const name of reads) {
      const read = listTools().find((tool) => tool.name === name);
      assert.equal(read?.annotations.readOnlyHint, true, name);
      assert.equal(read?.annotations.destructiveHint, false, name);
    }

    const schema = create?.inputSchema as {
      required?: string[];
      additionalProperties?: boolean;
      properties: Record<string, { type?: string; pattern?: string; description?: string; enum?: string[] }>;
    };
    assert.deepEqual(schema.required, ["security_id", "direction", "probability", "benchmark", "resolves_on", "model"]);
    assert.equal(schema.additionalProperties, false);
    assert.deepEqual(schema.properties.direction.enum, ["outperform", "underperform"]);
    assert.equal(schema.properties.probability.type, "string");
    assert.equal(schema.properties.probability.pattern, "^0\\.[5-9][0-9]$");
    assert.match(schema.properties.resolves_on.description ?? "", /1900-01-01/);
    assert.match(schema.properties.model.description ?? "", /the model you run on/);
    for (const key of ["made_at", "author", "actor"]) {
      assert.ok(!(key in schema.properties), key);
    }

    for (const refused of [
      { ...call, probability: 0.65 },
      { ...call, probability: "0.49" },
      { ...call, probability: "1.00" },
      { ...call, probability: "0.7" },
      { ...call, model: undefined },
      { ...call, made_at: "2020-01-01T00:00:00Z" }
    ]) {
      const before = requests.length;
      await assert.rejects(callTool(client, "portfolixir.predictions.create", refused), JSON.stringify(refused));
      assert.equal(requests.length, before, JSON.stringify(refused));
    }

    const description = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    const write = description("portfolixir.predictions.create");

    // Permanence is stated before the first write, ahead of the fields.
    assert.match(write, /PERMANENT: it cannot be edited, withdrawn or deleted/);
    assert.match(write, /a mistaken one stays and counts/);
    assert.match(write, /a correction is a new prediction/);
    assert.ok(write.indexOf("PERMANENT") < write.indexOf("probability is"));
    assert.match(write, /name the model you run on/);
    assert.match(write, /never a trade/);
    assert.match(write, /made_at/);
    assert.match(write, /portfolixir\.notes\.append/);

    for (const name of reads) {
      assert.match(description(name), /permanent/i, name);
      assert.match(description(name), /computation_basis/, name);
    }

    const list = description("portfolixir.predictions.list");
    assert.match(list, /due_before/);
    for (const reason of ["no_start_close", "no_end_close", "no_benchmark_close", "no_fx_rate"]) {
      assert.ok(list.includes(reason), reason);
    }
    assert.match(list, /\blimit\b/);
    assert.match(list, /\btruncated\b/);

    const get = description("portfolixir.predictions.get");
    assert.match(get, /the last on or before that day/);
    assert.match(get, /excess/);

    const calibration = description("portfolixir.predictions.calibration");
    for (const part of ["Brier", "standard_error", "0.25", "sharpness", "too_few", "20", "author", "model"]) {
      assert.ok(calibration.includes(part), part);
    }
  });

  // #838 (ADR-0047 §6 as amended 2026-09-19): the description tells the
  // agent where the threshold is — `required`, on every metric, in both
  // states — so it does not have to read the basis prose to find it.
  it("names `required` in the per-security metrics description", () => {
    const metrics = listTools().find((tool) => tool.name === "portfolixir.securities.metrics");
    assert.match(metrics?.description ?? "", /required/);
    assert.match(metrics?.description ?? "", /window null/);
  });

  // FR-40 (ADR-0047 §3 and §9): the portfolio and view figures ride the
  // existing risk read, additively. risk_free_rate is passed through as a
  // Decimal string, and the description states the invariant (flow-adjusted
  // factors, never the value series), the conversion of the matrix, and that
  // nothing here is a verdict.
  it("passes risk_free_rate to the risk read and describes the portfolio metrics", async () => {
    const { client, requests } = createRecordingClient({ data: { metrics: {} } });

    await callTool(client, "portfolixir.portfolios.risk", {
      portfolio_id: 3,
      view: 5,
      risk_free_rate: "0.02"
    });

    assert.equal(requests[0].path, "/api/v1/portfolios/3/risk?view=5&risk_free_rate=0.02");

    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    const description = risk?.description ?? "";
    assert.match(description, /flow-adjusted/);
    assert.match(description, /square root of 365/);
    assert.match(description, /risk_free_rate/);
    assert.match(description, /converted to the base currency/);
    assert.match(description, /required/);
    assert.match(description, /no signal, recommendation, rating, score or action/);
    assert.equal(
      (risk?.inputSchema as any).properties.risk_free_rate.type,
      "string"
    );
  });

  // Test review C-31: the description names one scale for the HHI. It put the
  // index on 0-10000 and, two sentences on, on the weights' 0-100.
  it("puts the risk read's weights and caps on 0-100 and its HHI on 0-10000", () => {
    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    assert.match(
      risk?.description ?? "",
      /Weights and caps are 0-100 percentages, the HHI 0-10000, all Decimal strings\./
    );
    assert.doesNotMatch(risk?.description ?? "", /HHI are 0-100/);
  });

  // ADR-0049 (FR-43): policy rules as versioned objects. The agent reads the
  // operator's standard from the instance instead of restating it from a
  // prompt, and an edit is a new version, never an overwrite.
  it("wraps the policy-rules surface: list, show, create, add a version, retire, delete", async () => {
    const rule = {
      name: "Single name at most 10 %",
      version: {
        subject_type: "security",
        security_id: 7,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      }
    };
    const version = {
      subject_type: "basis",
      measure: "volatility",
      window: "90d",
      kind: "cap",
      threshold: "15",
      severity: "warn",
      valid_from: "2026-10-01"
    };

    await assertSent([
      [
        "a view's rules on a day",
        "portfolixir.policy_rules.list",
        {
          portfolio_id: 3,
          view: 5,
          as_of: "2026-09-01",
          include_retired: true,
          since: "2026-09-01T00:00:00Z",
          limit: 20
        },
        "GET /api/v1/portfolios/3/policy_rules?view=5&as_of=2026-09-01&include_retired=true" +
          "&since=2026-09-01T00%3A00%3A00Z&limit=20"
      ],
      ["a rule", "portfolixir.policy_rules.get", { id: 9 }, "GET /api/v1/policy_rules/9"],
      [
        "a new rule",
        "portfolixir.policy_rules.create",
        { portfolio_id: 3, rule },
        "POST /api/v1/portfolios/3/policy_rules",
        { rule }
      ],
      [
        "a rule's new version",
        "portfolixir.policy_rules.add_version",
        { id: 9, version },
        "POST /api/v1/policy_rules/9/versions",
        { version }
      ],
      ["a rule's end today", "portfolixir.policy_rules.retire", { id: 9 }, "POST /api/v1/policy_rules/9/retire", {}],
      [
        "a rule's end on a day",
        "portfolixir.policy_rules.retire",
        { id: 9, valid_until: "2026-12-31" },
        "POST /api/v1/policy_rules/9/retire",
        { valid_until: "2026-12-31" }
      ],
      ["a rule removed", "portfolixir.policy_rules.delete", { id: 9 }, "DELETE /api/v1/policy_rules/9"]
    ]);

    const create = listTools().find((tool) => tool.name === "portfolixir.policy_rules.create");
    const published = (create?.inputSchema as any).properties.rule.properties.version;
    assert.equal(published.properties.threshold.type, "string");
    assert.equal(published.properties.lower.type, "string");
    assert.equal(published.properties.upper.type, "string");
    assert.deepEqual(published.properties.measure.enum, [
      "weight",
      "drift",
      "hhi",
      "volatility",
      "max_drawdown"
    ]);

    const addVersion = listTools().find(
      (tool) => tool.name === "portfolixir.policy_rules.add_version"
    );
    assert.match(addVersion?.description ?? "", /new version/);
    assert.match(addVersion?.description ?? "", /never changed or deleted/);

    // The validator agrees with the schema: a create without its version's
    // required fields fails before the round trip, and a decimal passed as a
    // number is refused rather than silently floated.
    await assertRefused([
      [
        "a rule without its version",
        "portfolixir.policy_rules.create",
        { portfolio_id: 3, rule: { name: "x", version: {} } },
        /"subject_type"/
      ],
      [
        "a threshold that is a number",
        "portfolixir.policy_rules.add_version",
        {
          id: 9,
          version: { subject_type: "basis", measure: "hhi", kind: "cap", threshold: 2500, severity: "warn" }
        },
        /"threshold"/
      ]
    ]);

    const retire = listTools().find((tool) => tool.name === "portfolixir.policy_rules.retire");
    assert.match(retire?.description ?? "", /stay readable/);

    // ADR-0049 §8 and #831's lesson: the re-import guarantee lives where the
    // agent reads — in the descriptions of the reads it protects.
    for (const name of [
      "portfolixir.policy_rules.list",
      "portfolixir.policy_rules.get",
      "portfolixir.portfolios.policy_findings"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /re-import does not destroy the policy rules/, name);
    }
  });

  // #872 (ADR-0049 §4 and §8 as amended by the Sprint 16 plan D-6): the name
  // is the operator's label, so a rename is a rule-level edit outside the
  // versioning, and the description says so where the agent reads it.
  it("wraps the rename of a policy rule: the name only, no version", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 9 } });

    await callTool(client, "portfolixir.policy_rules.rename", {
      id: 9,
      name: "Cash at least 2 %"
    });

    assert.equal(requests.length, 1);
    assert.equal(requests[0].method, "PATCH");
    assert.equal(requests[0].path, "/api/v1/policy_rules/9");
    assert.deepEqual(requests[0].body, { name: "Cash at least 2 %" });

    const rename = listTools().find((tool) => tool.name === "portfolixir.policy_rules.rename");
    const description = rename?.description ?? "";
    assert.match(description, /creates NO version/);
    assert.match(description, /versions do not change/);
    assert.match(description, /journal/i);
    assert.match(description, /retired/);
    assert.match(description, /portfolixir\.policy_rules\.add_version/);
    assert.deepEqual((rename?.inputSchema as any).required, ["id", "name"]);
    assert.equal((rename?.inputSchema as any).additionalProperties, false);
    assert.equal((rename?.inputSchema as any).properties.name.maxLength, 255);

    // The validator agrees with the schema: an empty name and a predicate
    // field are refused before the round trip.
    await assert.rejects(callTool(client, "portfolixir.policy_rules.rename", { id: 9, name: "" }));
    await assert.rejects(
      callTool(client, "portfolixir.policy_rules.rename", { id: 9, name: "x", threshold: "12" })
    );
    assert.equal(requests.length, 1);
  });

  // ADR-0049 §5: the findings read — did anything cross a line? — as one
  // call, with status=breached as the pull-only alarm list.
  it("wraps the findings read: status narrows, view scopes, no action", async () => {
    const { client, requests } = createRecordingClient({ data: { findings: [] } });

    await callTool(client, "portfolixir.portfolios.policy_findings", { portfolio_id: 3 });
    await callTool(client, "portfolixir.portfolios.policy_findings", {
      portfolio_id: 3,
      view: 5,
      status: "breached,undetermined"
    });

    assert.deepEqual(
      requests.map((request) => `${request.method} ${request.path}`),
      [
        "GET /api/v1/portfolios/3/policy_findings",
        "GET /api/v1/portfolios/3/policy_findings?view=5&status=breached%2Cundetermined"
      ]
    );

    const findings = listTools().find(
      (tool) => tool.name === "portfolixir.portfolios.policy_findings"
    );
    const description = findings?.description ?? "";
    assert.match(description, /undetermined/);
    assert.match(description, /NEVER a pass/);
    assert.match(description, /PULL ONLY/);
    assert.match(description, /no action/);
    assert.deepEqual(
      Object.keys((findings?.inputSchema as any).properties).sort(),
      ["portfolio_id", "status", "view"]
    );
  });

  // ADR-0048 (FR-44): security events, agent-first. The whole point of the
  // object is the DEFAULT SCOPE — the catalog, not the holdings — so the
  // upcoming tool's description has to say so where the agent reads it.
  it("wraps the security-events surface and defaults to the whole catalog", async () => {
    const { client, requests } = createRecordingClient({ data: { events: [] } });

    await callTool(client, "portfolixir.events.list", { security_id: 7 });
    await callTool(client, "portfolixir.events.create", {
      security_id: 7,
      event: {
        kind: "earnings",
        date: "2026-11-04",
        timing: "exact",
        source_quality: "primary"
      }
    });
    await callTool(client, "portfolixir.events.update", {
      id: 3,
      event: { confirmed: true, checked_at: "2026-09-19" }
    });
    await callTool(client, "portfolixir.events.delete", { id: 3 });
    await callTool(client, "portfolixir.events.upcoming", { days: 14 });
    await callTool(client, "portfolixir.events.unconfirmed", {});
    await callTool(client, "portfolixir.events.stale", { days: 90 });

    assert.deepEqual(
      requests.map((request) => `${request.method} ${request.path}`),
      [
        "GET /api/v1/securities/7/events",
        "POST /api/v1/securities/7/events",
        "PATCH /api/v1/security_events/3",
        "DELETE /api/v1/security_events/3",
        "GET /api/v1/events/upcoming?days=14",
        "GET /api/v1/events/unconfirmed",
        "GET /api/v1/events/stale?days=90"
      ]
    );

    const upcoming = listTools().find((tool) => tool.name === "portfolixir.events.upcoming");
    assert.match(upcoming?.description ?? "", /WHOLE CATALOG/);
    assert.match(upcoming?.description ?? "", /NEVER the default/);
    assert.match(upcoming?.description ?? "", /ANY day it could fall on/);
    assert.match(upcoming?.description ?? "", /PULL ONLY/);

    // The two queues are deliberately different questions, and the
    // descriptions have to keep them apart.
    const stale = listTools().find((tool) => tool.name === "portfolixir.events.stale");
    assert.match(stale?.description ?? "", /different read/);

    // Every parameter a tool advertises has to be one its route reads.
    // GET /api/v1/events/unconfirmed takes no horizon — every unconfirmed
    // past date belongs in the queue — so the schema must not offer `days`,
    // which would otherwise be accepted, dropped, and never echoed.
    const unconfirmed = listTools().find(
      (tool) => tool.name === "portfolixir.events.unconfirmed"
    );
    const unconfirmedProps = Object.keys(
      (unconfirmed?.inputSchema as { properties?: Record<string, unknown> })?.properties ?? {}
    );
    assert.deepEqual(unconfirmedProps.sort(), ["held_only", "kind", "limit", "security_id"]);

    const staleProps = Object.keys(
      (stale?.inputSchema as { properties?: Record<string, unknown> })?.properties ?? {}
    );
    assert.ok(staleProps.includes("days"));

    const create = listTools().find((tool) => tool.name === "portfolixir.events.create");
    assert.match(create?.description ?? "", /HOW WELL YOU KNOW THE DATE/);

    // The validator has to agree with the schema it advertises: a create
    // without the four required fields fails here, not after a round trip
    // to the API. An update body stays partial by definition.
    assert.equal(requests.length, 7);
    await assert.rejects(
      callTool(client, "portfolixir.events.create", { security_id: 7, event: {} })
    );
    await callTool(client, "portfolixir.events.update", { id: 3, event: { note: "partial" } });
    assert.equal(requests.length, 8);

    // An event is never converted into a transaction, and the tool set says
    // so rather than leaving an agent to invent the reconciliation.
    const list = listTools().find((tool) => tool.name === "portfolixir.events.list");
    assert.match(list?.description ?? "", /never converted into a transaction/);
  });

  it("wraps the research log: list, append and the three hygiene reads", async () => {
    const { client, requests } = createRecordingClient({ data: { entries: [] } });

    await callTool(client, "portfolixir.notes.list", { security_id: 7 });
    await callTool(client, "portfolixir.notes.append", {
      security_id: 7,
      note: {
        kind: "retraction",
        body: "checked the 10-Q; withdrawn",
        source_quality: "primary",
        as_of: "2026-08-02",
        supersedes_id: 41
      }
    });
    await callTool(client, "portfolixir.notes.unreviewed", { days: 90 });
    await callTool(client, "portfolixir.notes.uncorroborated", {
      security_id: 7,
      include_superseded: true
    });
    await callTool(client, "portfolixir.notes.expiring", { days: 7 });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [
        ["GET", "/api/v1/securities/7/notes"],
        ["POST", "/api/v1/securities/7/notes"],
        ["GET", "/api/v1/notes/unreviewed?days=90"],
        ["GET", "/api/v1/notes/uncorroborated?security_id=7&include_superseded=true"],
        ["GET", "/api/v1/notes/expiring?days=7"]
      ]
    );

    assert.deepEqual(requests[1].body, {
      note: {
        kind: "retraction",
        body: "checked the 10-Q; withdrawn",
        source_quality: "primary",
        as_of: "2026-08-02",
        supersedes_id: 41
      }
    });

    const names = listTools().map((tool) => tool.name);
    assert.ok(!names.includes("portfolixir.notes.update"));
    assert.ok(!names.includes("portfolixir.notes.delete"));

    // The descriptions carry the contract: entries never vanish, retraction
    // is the withdrawal, source quality is set rather than guessed.
    const list = listTools().find((tool) => tool.name === "portfolixir.notes.list");
    assert.match(list?.description ?? "", /NEVER vanish/);
    assert.match(list?.description ?? "", /retraction/);
    assert.match(list?.description ?? "", /thesis_state/);

    const append = listTools().find((tool) => tool.name === "portfolixir.notes.append");
    assert.match(append?.description ?? "", /SET, not guessed/);
    assert.deepEqual(append?.inputSchema.properties.note.properties.kind.enum, [
      "thesis",
      "evidence",
      "invalidation_check",
      "event_result",
      "risk",
      "retraction",
      "decision"
    ]);
    assert.deepEqual(append?.inputSchema.properties.note.properties.source_quality.enum, [
      "primary",
      "secondary_multi",
      "awareness",
      "unverified"
    ]);
  });

  // User story (the Sprint 25 closing act's agent's lens and UAT persona;
  // ADR-0055 amendment of 2026-11-05):
  // As the operator's agent about to record a permanent call,
  // I want the descriptions to say what the server will do with it,
  // so that I neither send a call the companion refuses, nor misread a rate,
  // nor wonder why a call past its date still reads open.
  //
  // Acceptance criteria:
  // - create: 0.49 is refused before any request and the other direction is
  //   recorded at 0.51; rate:0.02 is 2 % a year and a rate above 1 is
  //   refused; the start close is the last on or before the UTC day made; a
  //   call stays open after resolves_on until its end close is in (at most
  //   7 days); a prediction keeps its security and benchmark from being
  //   merged or deleted (retire only).
  // - list and get say open lasts until the end close is in.
  it("describes the start close, the wait for the end close, the rate and the lock", () => {
    const description = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    const write = description("portfolixir.predictions.create");

    assert.doesNotMatch(write, /0\.49 answers 422/);
    assert.match(write, /0\.49 is refused before any request; record the other direction at 0\.51/);
    assert.match(write, /rate:0\.02 is 2 % a year, above 1 is refused/);
    assert.match(write, /the last close on or before the UTC day made/);
    assert.match(write, /stays open after resolves_on until its end close is in \(at most 7 days\)/);
    assert.match(write, /from ever being merged or deleted \(retire only\)/);

    assert.match(description("portfolixir.predictions.list"), /until resolves_on has passed and its end close is in/);
    assert.match(description("portfolixir.predictions.get"), /open after it until its end close is in/);
  });

  // User story (the Sprint 25 closing act's UAT persona, N1):
  // As an outside aggregator appending news on a held position,
  // I want notes.append to say that a news entry clears the unreviewed list,
  // so that the thesis's own last_reviewed_at is read as the review signal.
  it("says a news entry counts for notes.unreviewed, the thesis review being last_reviewed_at", () => {
    const append = listTools().find((tool) => tool.name === "portfolixir.notes.append")?.description ?? "";
    assert.match(append, /counts for portfolixir\.notes\.unreviewed/);
    assert.match(append, /last_reviewed_at/);
    assert.match(append, /thesis and invalidation_check/);
  });

  // User story (Sprint 25, N1; idea I13, plan D-5):
  // As an outside aggregator that reads news on the operator's positions,
  // I want notes.append to tell me how a news item is recorded,
  // so that every item lands dated by when it became public, as a summary
  // with its link and never as the article, and a direction I read from it
  // is scored as a prediction.
  //
  // Acceptance criteria:
  // - The description names how a news story is kept: its cluster_id with
  //   the body, the server setting kind evidence, as_of, source_url and
  //   source_quality (S28 N5, ADR-0056 §8; it was the aggregator convention
  //   of the Sprint 27 closing act, AG5), a summary and never the article,
  //   and portfolixir.predictions.create with note_id for a direction.
  // - The rules it stated before still hold, each where the agent reads the
  //   tool: the permanence, the retraction, source quality set and not
  //   guessed, as_of the cut-off date, the dated block, the thesis fields on
  //   thesis entries only (their schema properties), and the credential's
  //   author.
  it("states how an outside aggregator records a news item on notes.append", () => {
    const append = listTools().find((tool) => tool.name === "portfolixir.notes.append");
    const description = append?.description ?? "";

    // S28 N5 (ADR-0056 §8): a news story is kept with its cluster_id, and
    // the server sets what the aggregator convention asked the agent for.
    assert.match(description, /A news story: cluster_id and body/);
    assert.match(description, /the server sets kind evidence/);
    assert.match(description, /as_of, source_url, source_quality \(send none\)/);
    assert.match(description, /A summary, never the article/);
    assert.match(description, /portfolixir\.predictions\.create with note_id/);

    for (const rule of [
      /PERMANENT/,
      /never updated or deleted, by anyone/,
      /kind=retraction with supersedes_id/,
      /SET, not guessed/,
      /as_of is the statement's cut-off date/,
      /valid_until carries a dated block/,
      /derived from the credential/,
      /machine_generated is reserved for a local-model path/,
      /journaled under the API token/
    ]) {
      assert.match(description, rule);
    }

    const note = append?.inputSchema.properties.note.properties ?? {};
    for (const field of ["conviction", "invalidation_condition", "time_stop"]) {
      assert.match(note[field]?.description ?? "", /thesis entries only/i, field);
    }
  });

  it("rejects a research-log entry outside the closed sets before any API request", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await assert.rejects(
      callTool(client, "portfolixir.notes.append", {
        security_id: 7,
        note: { kind: "hunch", body: "x", source_quality: "vibes", as_of: "2026-08-01" }
      })
    );

    assert.equal(requests.length, 0);
  });

  // #749: the security detail carries the derived thesis state, and the
  // sparse-fieldset whitelist can select it.
  it("exposes thesis_state on securities.get and in the fields whitelist", () => {
    const get = listTools().find((tool) => tool.name === "portfolixir.securities.get");
    assert.match(get?.description ?? "", /thesis_state/);

    const list = listTools().find((tool) => tool.name === "portfolixir.securities.list");
    assert.ok(list?.inputSchema.properties.fields.items.enum.includes("thesis_state"));
  });

  // User story (issue #740): FR-37's read-ergonomics parameters on the two
  // reads that skipped them — the view-scoped valuation and the
  // position-target listing — with the spelling the shipped tools use.
  it("passes include_positions to views.valuation and min_drift to targets.list_positions", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.views.valuation", { id: 2, include_positions: false });
    await callTool(client, "portfolixir.views.valuation", { id: 2 });
    await callTool(client, "portfolixir.targets.list_positions", {
      portfolio_id: 3,
      min_drift: "0.02"
    });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/views/2/valuation?include_positions=false",
        "/api/v1/views/2/valuation",
        "/api/v1/portfolios/3/position_targets?min_drift=0.02"
      ]
    );

    const positions = listTools().find((tool) => tool.name === "portfolixir.targets.list_positions");
    assert.equal(positions?.inputSchema.properties.min_drift.type, "string");
    assert.match(positions?.description ?? "", /min_drift/);

    const viewValuation = listTools().find((tool) => tool.name === "portfolixir.views.valuation");
    assert.equal(viewValuation?.inputSchema.properties.include_positions.type, "boolean");
    assert.match(viewValuation?.description ?? "", /positions_included/);
  });

  // User story (#901; ADR-0051 §6; #1091's read half):
  // As the agent asked for a category's result at the operator's scope,
  // I want the category-result tool to take the view scope in the API's two
  // forms, and no scope for every portfolio,
  // so that a view's figure, or the classification screen's, is one call,
  // whether the view narrows one portfolio or spans every portfolio.
  //
  // Acceptance criteria:
  // - portfolio_id alone reads the shipped route unchanged; with view, the
  //   same route narrowed with view=.
  // - view without portfolio_id reads /views/:view_id/category-results.
  // - Neither reads /category-results, every portfolio in EUR (#1091); it
  //   is no longer refused.
  // - The schema requires only classification_id, types view as an id, and
  //   the description states the three scopes and where the payload names
  //   its own.
  it("routes category_results to the portfolio, the view or the every-portfolio form", async () => {
    const { client, requests } = createRecordingClient({ data: {} });
    const name = "portfolixir.portfolios.category_results";

    await callTool(client, name, { portfolio_id: 3, classification_id: 5 });
    await callTool(client, name, { portfolio_id: 3, classification_id: 5, view: 7 });
    await callTool(client, name, { classification_id: 5, view: 7 });
    await callTool(client, name, { classification_id: 5 });
    await assert.rejects(
      callTool(client, name, { portfolio_id: 3 }),
      /"path": \[\s*"classification_id"\s*\]/
    );

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/portfolios/3/category-results?classification_id=5",
        "/api/v1/portfolios/3/category-results?classification_id=5&view=7",
        "/api/v1/views/7/category-results?classification_id=5",
        "/api/v1/category-results?classification_id=5"
      ]
    );

    const tool = listTools().find((candidate) => candidate.name === name);
    assert.deepEqual(tool?.inputSchema.required, ["classification_id"]);
    assert.equal(tool?.inputSchema.properties.view.type, "integer");
    assert.match(tool?.description ?? "", /view narrowing within/);
    assert.match(tool?.description ?? "", /across EVERY portfolio, each account counted once, in EUR/);
    assert.match(tool?.description ?? "", /missing_base_cost/);
    assert.match(tool?.description ?? "", /scope, view_id and base_currency/);
    assert.match(tool?.description ?? "", /neither: every portfolio, in EUR/);
  });

  // User story (#1368; plan R3 and D-4, ADR-0010):
  // As the agent reading a category's result,
  // I want the tool to say that a member without a quote is valued at its
  // last own trade price, as the valuation is, and where each member names
  // it,
  // so that I neither take a trade-priced member for a gap nor expect the
  // roll-up to disagree with the valuation's total.
  //
  // Acceptance criteria: the description names the price rule (since
  // ADR-0010's amendment of 2026-12-03, #1508, the newer of the latest
  // quote and the last own booked price), price_source
  // on each position, and that only a member with neither price is
  // no_usable_price.
  it("category_results names the price rule its members are valued by (#1368)", () => {
    const tool = listTools().find(
      (candidate) => candidate.name === "portfolixir.portfolios.category_results"
    );
    const text = tool?.description ?? "";

    assert.match(text, /newer of latest quote and last own booked price/);
    assert.match(text, /price_source \(quote \| trade\)/);
    assert.match(text, /neither quote nor trade price/);
  });

  // User story (issue #737): the one-shot historical backfill rides the
  // existing sync tool as scope=history; the default stays the daily feed.
  it("passes scope=history to exchange_rates.sync and keeps the empty body by default", async () => {
    const { client, requests } = createRecordingClient({ data: { scope: "history" } });

    await callTool(client, "portfolixir.exchange_rates.sync", { scope: "history" });
    await callTool(client, "portfolixir.exchange_rates.sync", {});

    assert.deepEqual(requests[0].method, "POST");
    assert.deepEqual(requests[0].path, "/api/v1/exchange_rates/sync");
    assert.deepEqual(requests[0].body, { scope: "history" });
    assert.deepEqual(requests[1].body, {});

    const sync = listTools().find((tool) => tool.name === "portfolixir.exchange_rates.sync");
    assert.deepEqual(sync?.inputSchema.properties.scope.enum, ["latest", "history"]);
    assert.match(sync?.description ?? "", /BACKFILL/);
    assert.match(sync?.description ?? "", /stays excluded/);
    // #1311 (Sprint 22 R5): a zero amount is counted apart from a missing rate.
    assert.match(sync?.description ?? "", /skipped_no_rate, skipped_changed, skipped_zero_amount/);

    await assert.rejects(
      callTool(client, "portfolixir.exchange_rates.sync", { scope: "everything" })
    );
  });

  // User story (#1196, Sprint 21 α2; ADR-0015's amendment of 2026-10-09, point 6):
  // As the operating agent that runs the history backfill after a first import,
  // I want the tool to say that the run derives the missing settlement legs and
  // to hand me its counts as the API answers them,
  // so that I know whether the import's trades now carry their legs.
  // Acceptance criteria: the description names settlement_legs, its counts and
  // that the daily sync derives none; the API's settlement_legs reaches the
  // agent unchanged.
  it("describes and passes through the settlement legs a history run derives", async () => {
    const legs = {
      status: "completed",
      derived: 2,
      skipped_no_rate: 0,
      skipped_changed: 0,
      stopped_at_transaction_id: null
    };
    const { client } = createRecordingClient({
      data: { provider: "ecb", status: "ok", upserted: 3, scope: "history", settlement_legs: legs }
    });

    const result = await callTool(client, "portfolixir.exchange_rates.sync", { scope: "history" });
    assert.deepEqual((result.structuredContent as any).data.settlement_legs, legs);

    const sync = listTools().find((tool) => tool.name === "portfolixir.exchange_rates.sync");
    assert.match(sync?.description ?? "", /settlement_legs/);
    assert.match(sync?.description ?? "", /derived, skipped_no_rate, skipped_changed/);
    assert.match(sync?.description ?? "", /latest derives none/);
  });

  // User story (ADR-0044 §8, issue #752): the contract-version read as a tool,
  // so an agent that cached the tool list can notice the surface moved.
  it("issues a GET to /contract for portfolixir.contract.get, with since=", async () => {
    const { client, requests } = createRecordingClient({
      data: { version: 2, last_changed_at: "2026-09-03", changed: true, entries: [] }
    });

    const result = await callTool(client, "portfolixir.contract.get", {});
    await callTool(client, "portfolixir.contract.get", { since: "2026-09-01" });

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [
        ["GET", "/api/v1/contract"],
        ["GET", "/api/v1/contract?since=2026-09-01"]
      ]
    );
    assert.equal((result.structuredContent as any).data.version, 2);

    const contract = listTools().find((tool) => tool.name === "portfolixir.contract.get");
    assert.match(contract?.description ?? "", /last_changed_at/);
    assert.match(contract?.description ?? "", /re-read the tool list/);
  });

  // --- Sprint 28 V1 begin ---
  // User story (FR-55, #1429):
  // As the agent the operator runs,
  // I want a tool that names the version the instance was built from,
  // so that I know which release I am talking to.
  //
  // Acceptance criteria:
  // - portfolixir.version takes no argument (an unknown one is refused) and
  //   sends GET /api/v1/version; it is a read in every profile.
  // - Its description names the three kinds and that the app requests
  //   nothing.
  it("issues a GET to /version for portfolixir.version, and takes no argument", async () => {
    const { client, requests } = createRecordingClient({
      data: { kind: "release", value: "2026.11.12", url: null }
    });

    const result = await callTool(client, "portfolixir.version", {});
    await assert.rejects(callTool(client, "portfolixir.version", { since: "2026-11-01" }));

    assert.deepEqual(
      requests.map((request) => [request.method, request.path]),
      [["GET", "/api/v1/version"]]
    );
    assert.equal((result.structuredContent as any).data.value, "2026.11.12");

    const version = listTools().find((tool) => tool.name === "portfolixir.version");
    assert.equal(version?.annotations.readOnlyHint, true);
    assert.deepEqual(version?.inputSchema.properties, {});
    for (const part of ["release", "build", "unknown", "never a guess", "requests nothing"]) {
      assert.match(version?.description ?? "", new RegExp(part));
    }
  });
  // --- Sprint 28 V1 end ---

  // Issue #771: the bounded list reads take limit on both halves, spelled once.
  it("passes limit through on the bounded list reads", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.exchange_rates.list", { limit: 5 });
    await callTool(client, "portfolixir.quotes.list", { security_id: 3, limit: 7 });
    await callTool(client, "portfolixir.transactions.list", { limit: 9 });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/exchange_rates?limit=5",
        "/api/v1/securities/3/quotes?limit=7",
        "/api/v1/transactions?limit=9"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.securities.list", { limit: 0 }));
  });

  // ADR-0046 §1/§4: the benchmark flag rides the securities read as a filter
  // and the writes as a field.
  it("forwards is_benchmark on the securities read and the writes", async () => {
    const { client, requests } = createRecordingClient({ data: [] });

    await callTool(client, "portfolixir.securities.list", { is_benchmark: true });
    await callTool(client, "portfolixir.securities.list", { is_benchmark: false, limit: 5 });
    await callTool(client, "portfolixir.securities.create", {
      security: { name: "World Index ETF", currency_code: "EUR", is_benchmark: true }
    });
    await callTool(client, "portfolixir.securities.update", {
      id: 7,
      security: { is_benchmark: false }
    });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/securities?is_benchmark=true",
        "/api/v1/securities?is_benchmark=false&limit=5",
        "/api/v1/securities",
        "/api/v1/securities/7"
      ]
    );
    assert.deepEqual(requests[2].body, {
      security: { name: "World Index ETF", currency_code: "EUR", is_benchmark: true }
    });
    assert.deepEqual(requests[3].body, { security: { is_benchmark: false } });

    await assert.rejects(callTool(client, "portfolixir.securities.list", { is_benchmark: "yes" }));
  });

  // User story (#1103, answered by the Sprint 20 decision pass):
  // As the operator's agent that retired securities in bulk,
  // I want portfolixir.securities.list to take is_retired, as it takes
  // is_benchmark,
  // so that I find what I retired in order to restore it without reading
  // the whole catalog.
  //
  // Acceptance criteria:
  // - is_retired true and false reach GET /api/v1/securities as sent, under
  //   the read profile; a non-boolean is refused before anything is sent.
  // - The description says what each value lists.
  it("forwards is_retired on the securities read under the read profile", async () => {
    const { client, requests } = createRecordingClient({ data: [] });
    const read = { profile: "read" } as const;

    await callTool(client, "portfolixir.securities.list", { is_retired: true }, read);
    await callTool(client, "portfolixir.securities.list", { is_retired: false, is_benchmark: false }, read);

    assert.deepEqual(
      requests.map((request) => request.path),
      ["/api/v1/securities?is_retired=true", "/api/v1/securities?is_benchmark=false&is_retired=false"]
    );

    await assert.rejects(callTool(client, "portfolixir.securities.list", { is_retired: "yes" }, read));
    assert.equal(requests.length, 2, "a refused argument sends nothing");

    const list = listTools({ profile: "read" }).find((tool) => tool.name === "portfolixir.securities.list");
    assert.equal((list!.inputSchema as any).properties.is_retired.type, "boolean");
    assert.match(list!.description, /is_retired=true lists only the retired securities, false leaves them out/);
  });

  // User story (PR #1102):
  // As the operator's agent, tidying sold-out and delisted securities, or
  // told by portfolixir.securities.delete to retire one that research notes
  // or policy-rule versions reference,
  // I want portfolixir.securities.update to take is_retired,
  // so that I can take a security out of the hygiene checks and apply the
  // remedy the delete names.
  //
  // Acceptance criteria:
  // - is_retired true and false reach PATCH /api/v1/securities/:id as sent,
  //   under the book profile, which keeps the tool because false restores
  //   the security.
  // - A non-boolean is refused before anything is sent.
  // - The property says what retiring does: the security leaves the
  //   stale_quote, missing_quote and missing_logo checks, false restores it,
  //   and its stale quote stops counting as a price measurement in
  //   performance, which can restate its TTWROR history (#610).
  // - securities.list says the first three sets hold no benchmark or retired
  //   security, and securities.delete names securities.update as the way to
  //   retire.
  it("forwards is_retired on securities.update under the book profile and refuses a non-boolean", async () => {
    const { client, requests } = createRecordingClient({ data: { id: 7 } });

    const book = { profile: "book" } as const;

    await callTool(client, "portfolixir.securities.update", { id: 7, security: { is_retired: true } }, book);
    await callTool(client, "portfolixir.securities.update", { id: 7, security: { is_retired: false } }, book);

    assert.deepEqual(requests, [
      {
        method: "PATCH",
        path: "/api/v1/securities/7",
        body: { security: { is_retired: true } },
        token: "Bearer api-token"
      },
      {
        method: "PATCH",
        path: "/api/v1/securities/7",
        body: { security: { is_retired: false } },
        token: "Bearer api-token"
      }
    ]);

    await assert.rejects(
      callTool(client, "portfolixir.securities.update", { id: 7, security: { is_retired: "yes" } }, book)
    );
    assert.equal(requests.length, 2, "a refused argument sends nothing");

    const update = listTools({ profile: "book" }).find((tool) => tool.name === "portfolixir.securities.update");
    const property = (update!.inputSchema as any).properties.security.properties.is_retired;

    assert.equal(property.type, "boolean");
    for (const statement of [/stale_quote/, /missing_quote/, /missing_logo/, /false restores/, /TTWROR/, /#610/]) {
      assert.match(property.description, statement);
    }

    const describe = (name: string) => listTools().find((tool) => tool.name === name)?.description ?? "";
    assert.match(describe("portfolixir.securities.list"), /none of these three holds a benchmark or a retired security/);
    assert.match(describe("portfolixir.securities.delete"), /portfolixir\.securities\.update with is_retired true/);
  });

  // Issue #776: the limit surface finished — the four research-log reads, the
  // snapshot list and the three cash-flow roll-ups take limit on both halves;
  // the trades read keeps from/to as its bound and carries no limit.
  it("passes limit through on the eight further bounded reads and not on trades", async () => {
    const { client, requests } = createRecordingClient({ data: {} });

    await callTool(client, "portfolixir.notes.list", { security_id: 7, limit: 3 });
    await callTool(client, "portfolixir.notes.unreviewed", { days: 90, limit: 4 });
    await callTool(client, "portfolixir.notes.uncorroborated", { limit: 6 });
    await callTool(client, "portfolixir.notes.expiring", { limit: 8 });
    await callTool(client, "portfolixir.snapshots.list", { limit: 2 });
    await callTool(client, "portfolixir.cashflow.realized_gains", { limit: 1 });
    await callTool(client, "portfolixir.cashflow.external_flows", { limit: 1 });
    await callTool(client, "portfolixir.cashflow.costs", { limit: 1 });
    await callTool(client, "portfolixir.trades.list", { security_id: 42 });

    assert.deepEqual(
      requests.map((request) => request.path),
      [
        "/api/v1/securities/7/notes?limit=3",
        "/api/v1/notes/unreviewed?days=90&limit=4",
        "/api/v1/notes/uncorroborated?limit=6",
        "/api/v1/notes/expiring?limit=8",
        "/api/v1/snapshots?limit=2",
        "/api/v1/realized_gains?limit=1",
        "/api/v1/external_flows?limit=1",
        "/api/v1/costs?limit=1",
        "/api/v1/securities/42/trades"
      ]
    );

    await assert.rejects(callTool(client, "portfolixir.notes.list", { security_id: 7, limit: 0 }));
    await assert.rejects(callTool(client, "portfolixir.cashflow.costs", { limit: -1 }));

    const trades = listTools().find((tool) => tool.name === "portfolixir.trades.list");
    assert.match(trades?.description ?? "", /no limit/i);
    assert.equal("limit" in (trades?.inputSchema as { properties: object }).properties, false);
  });

  // Issue #766: the research-log append no longer accepts provenance claims.
  it("rejects author and machine_generated on notes.append", () => {
    const append = listTools().find((tool) => tool.name === "portfolixir.notes.append");
    const noteProperties = append?.inputSchema.properties.note.properties ?? {};

    assert.ok(!("author" in noteProperties));
    assert.ok(!("machine_generated" in noteProperties));
  });

  // E25 S4, F70 (#889): every date a write stores is an ISO date inside one
  // bounded range; each write tool's date fields say so where the agent reads
  // the schema.
  it("states the bounded date range on every date a write tool stores", () => {
    const dateKeys = new Set([
      "date",
      "date_end",
      "checked_at",
      "as_of",
      "valid_from",
      "valid_until",
      "time_stop",
      "changed_on",
      "maturity_date",
      "issue_date",
      "resolves_on"
    ]);
    const writeTools = [
      "portfolixir.securities.create",
      "portfolixir.securities.update",
      "portfolixir.securities.isin_change",
      "portfolixir.events.create",
      "portfolixir.events.update",
      "portfolixir.notes.append",
      "portfolixir.predictions.create",
      "portfolixir.quotes.upsert",
      "portfolixir.transactions.create",
      "portfolixir.transactions.update",
      "portfolixir.splits.preview",
      "portfolixir.splits.create",
      "portfolixir.policy_rules.create",
      "portfolixir.policy_rules.add_version",
      "portfolixir.policy_rules.retire",
      "portfolixir.cash_accounts.set_balance",
      "portfolixir.snapshots.create",
      "portfolixir.tax_profiles.create",
      "portfolixir.tax_profiles.update",
      "portfolixir.tax_snapshots.create"
    ];

    const found: string[] = [];

    const walk = (toolName: string, schema: unknown, path: string) => {
      if (!schema || typeof schema !== "object") return;
      const node = schema as { properties?: Record<string, unknown>; items?: unknown };

      for (const [key, child] of Object.entries(node.properties ?? {})) {
        if (dateKeys.has(key)) {
          const description = (child as { description?: string }).description ?? "";
          found.push(`${toolName} ${path}${key}`);
          assert.match(description, /1900-01-01/, `${toolName} ${path}${key}`);
          assert.match(description, /2999-12-31/, `${toolName} ${path}${key}`);
        }

        walk(toolName, child, `${path}${key}.`);
      }

      walk(toolName, node.items, `${path}[].`);
    };

    for (const name of writeTools) {
      const definition = listTools().find((candidate) => candidate.name === name);
      assert.ok(definition, name);
      walk(name, definition?.inputSchema, "");
    }

    assert.ok(found.includes("portfolixir.transactions.create transaction.date"));
    assert.ok(found.includes("portfolixir.policy_rules.create rule.version.valid_from"));
    assert.ok(found.includes("portfolixir.snapshots.create as_of"));
    assert.ok(found.includes("portfolixir.securities.update security.maturity_date"));
    assert.ok(found.includes("portfolixir.securities.create security.issue_date"));
    assert.ok(found.includes("portfolixir.predictions.create resolves_on"));
  });

  // E25 S4, G11 (#889): a target batch is bounded, and the schema says so
  // with the API's fixed maximum.
  it("caps the target batch at the API's maximum", async () => {
    const setTool = listTools().find((tool) => tool.name === "portfolixir.targets.set");
    assert.equal(setTool?.inputSchema.properties.targets.maxItems, 10000);
    assert.match(setTool?.description ?? "", /once per batch/);

    const { client } = createRecordingClient();
    const row = { category_id: 1, target_weight: "0.1" };

    await assert.rejects(
      callTool(client, "portfolixir.targets.set", {
        portfolio_id: 1,
        classification_id: 1,
        targets: Array.from({ length: 10001 }, () => row)
      })
    );
  });

  // E25 S4, G14 (#889): the weight scale and the zero-value gap are stated
  // where the agent reads the tools.
  it("states the weight scale and the zero-value drift gap", () => {
    const describe = (name: string) =>
      listTools().find((tool) => tool.name === name)?.description ?? "";

    assert.match(describe("portfolixir.targets.set"), /at most 6 decimal places/);
    assert.match(describe("portfolixir.portfolios.allocation"), /valued at 0/);
    assert.match(describe("portfolixir.portfolios.allocation"), /computation_basis/);
  });

  // E25 S4, G16 and G17 (#889): a ledger amount is rounded to the column's
  // scale before it is checked, and one past the column's precision is a 422.
  it("states the ledger's amount scale and bound on the booking tools", () => {
    for (const name of [
      "portfolixir.transactions.create",
      "portfolixir.transactions.update",
      "portfolixir.cash_accounts.set_balance"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /rounded half up to 6 decimal places/, name);
      assert.match(description, /14 digits before the decimal point/, name);
    }
  });

  // E25 S4, G16 and G17, with S3 F26 (the S3/S4 review round): the same column
  // rule reaches the quote and tax writers, and the tools say so.
  it("states the stored scale and bound on the quote and tax write tools", () => {
    for (const name of [
      "portfolixir.quotes.upsert",
      "portfolixir.tax_parameters.upsert",
      "portfolixir.tax_profiles.create",
      "portfolixir.tax_profiles.update",
      "portfolixir.allowance_orders.put",
      "portfolixir.tax_snapshots.create",
      "portfolixir.tax_snapshots.update"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /rounded half up to/, name);
      assert.match(description, /14 digits before the decimal point/, name);
    }
  });

  // E25 S4, F70 and G24 (the S3/S4 review round): a read's date and text
  // filters meet the writers' rules, and the read tools say so.
  it("states the bounded date and the text rule on the read tools' filters", () => {
    const property = (name: string, key: string) => {
      const schema = listTools().find((tool) => tool.name === name)?.inputSchema as
        | { properties?: Record<string, { description?: string }> }
        | undefined;
      return schema?.properties?.[key]?.description ?? "";
    };

    for (const [name, key] of [
      ["portfolixir.transactions.list", "from"],
      ["portfolixir.transactions.list", "to"],
      ["portfolixir.quotes.list", "from"],
      ["portfolixir.quotes.list", "to"],
      ["portfolixir.trades.list", "from"],
      ["portfolixir.sales.hindsight", "from"],
      ["portfolixir.sales.hindsight", "to"],
      ["portfolixir.predictions.list", "due_before"],
      ["portfolixir.predictions.calibration", "from"],
      ["portfolixir.predictions.calibration", "to"],
      ["portfolixir.securities.metrics", "as_of"],
      ["portfolixir.policy_rules.list", "as_of"]
    ]) {
      assert.match(property(name, key), /1900-01-01/, `${name} ${key}`);
    }

    for (const [name, key] of [
      ["portfolixir.securities.list", "query"],
      ["portfolixir.journal.list", "resource_type"],
      ["portfolixir.tax_profiles.list", "holder"],
      ["portfolixir.allowance_orders.list", "institution"],
      ["portfolixir.tax_snapshots.list", "holder"],
      ["portfolixir.predictions.list", "model"],
      ["portfolixir.predictions.calibration", "model"]
    ]) {
      assert.match(property(name, key), /at most 255 characters/, `${name} ${key}`);
    }
  });

  // E25 S4, G24 (the S3/S4 review round): a security's free-form attributes
  // meet the text rule at any depth, and the security tools say so.
  it("states the attributes text rule on the security write tools", () => {
    for (const name of ["portfolixir.securities.create", "portfolixir.securities.update"]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /Every key of attributes, at any depth/, name);
    }
  });

  // E25 S4, F11 (#889): a parent that loops the tree or sits in another
  // classification is refused; the category tools say so. #940: so is a
  // parent that would put a category below the tree's last level, and the
  // tools name the bound, so an agent meets it in the description before the
  // API's 422 names the level.
  it("states the parent rule on the category write tools", () => {
    for (const name of [
      "portfolixir.classifications.categories.create",
      "portfolixir.classifications.categories.update"
    ]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /same classification/, name);
      assert.match(description, /a tree has at most 32 levels; any other parent answers 422/, name);
    }

    const update =
      listTools().find((tool) => tool.name === "portfolixir.classifications.categories.update")
        ?.description ?? "";
    assert.match(update, /nor one of its descendants/);
  });

  // E25 S4, F72 (#889): the risk read's top_n has a maximum, and the
  // correlation matrix covers a bounded number of leading names.
  it("bounds the risk read's top_n and states the correlation bound", async () => {
    const risk = listTools().find((tool) => tool.name === "portfolixir.portfolios.risk");
    assert.equal(risk?.inputSchema.properties.top_n.maximum, 1000);
    assert.match(risk?.description ?? "", /capped at 1000/);
    assert.match(risk?.description ?? "", /at most the 20 leading names/);
    assert.match(risk?.description ?? "", /leading_names/);

    const { client } = createRecordingClient();
    await assert.rejects(
      callTool(client, "portfolixir.portfolios.risk", { portfolio_id: 1, top_n: 1001 })
    );
  });

  // E25 S4, G12 (#889): a security's splits, each by its own magnitude,
  // multiply to at most 10^12; the split tools say so.
  // User story (#330, ADR-0052):
  // As the operator's agent recording a bond from a statement and reading it
  // back,
  // I want the bond's master data on the security write tools and its
  // reading named on securities.get,
  // so that what I set is what the Overview shows, and I know which figures
  // the detail read carries and how they were made.
  //
  // Acceptance criteria:
  // - securities.create and securities.update take coupon_rate and
  //   face_value as Decimal strings, coupon_frequency as annual or
  //   semi_annual, maturity_date and issue_date as bounded ISO dates, and
  //   face_value_currency_code, and forward them unchanged.
  // - securities.get names bond with nominal_held under the hundredth
  //   convention, the remaining term, both yields with their
  //   computation_basis, and two_scales.
  // - The fields whitelist mirrors the API's: the six fields and bond.
  // - face_value_currency_code describes itself: an ISO 4217 code from the
  //   set the security's currency_code takes (closing act on U7, finding 10).
  it("carries a bond's master data on the security writes and its reading on securities.get", async () => {
    const tools = listTools();
    const bondKeys = [
      "coupon_rate",
      "coupon_frequency",
      "maturity_date",
      "issue_date",
      "face_value",
      "face_value_currency_code"
    ];

    // An update takes null to clear a field; a create has nothing to clear.
    for (const [name, type] of [
      ["portfolixir.securities.create", "string"],
      ["portfolixir.securities.update", ["string", "null"]]
    ] as const) {
      const security = tools.find((tool) => tool.name === name)?.inputSchema.properties.security;

      for (const key of bondKeys) {
        assert.deepEqual(security?.properties[key]?.type, type, `${name} ${key}`);
      }

      assert.ok(security?.properties.coupon_frequency.enum.includes("annual"));
      assert.ok(security?.properties.coupon_frequency.enum.includes("semi_annual"));
      assert.match(security?.properties.coupon_rate.description ?? "", /percent of face/);

      // The closing act on U7, finding 10: the denomination's currency says
      // what it takes, the code set the security's own currency takes.
      const faceCurrency = security?.properties.face_value_currency_code.description ?? "";
      assert.match(faceCurrency, /ISO 4217/, `${name} face_value_currency_code`);
      assert.match(faceCurrency, /currency_code/, `${name} face_value_currency_code`);
    }

    const get = tools.find((tool) => tool.name === "portfolixir.securities.get")?.description ?? "";

    for (const fragment of [
      /bond/,
      /nominal_held \(quantity × 100/,
      /hundredth of the face amount/,
      /remaining_term/,
      /current_yield/,
      /yield_to_maturity/,
      /computation_basis/,
      /two_scales/,
      // #1068: the reading's two_scales says which way the scales differ,
      // and an unclassed security with bond master data has a reading.
      /direction/,
      /forward/,
      /reverse/,
      /maturity or coupon/
    ]) {
      assert.match(get, fragment);
    }

    const fields =
      tools.find((tool) => tool.name === "portfolixir.securities.list")?.inputSchema.properties
        .fields.items.enum ?? [];

    for (const key of [...bondKeys, "bond"]) {
      assert.ok(fields.includes(key), `fields enum misses ${key}`);
    }

    const { client, requests } = createRecordingClient({ data: {} });
    const bond = {
      coupon_rate: "2.5",
      coupon_frequency: "annual",
      maturity_date: "2031-06-15",
      issue_date: "2021-06-15",
      face_value: "1000",
      face_value_currency_code: "EUR"
    };

    await callTool(client, "portfolixir.securities.create", {
      security: { name: "Musterland Anleihe 2031", currency_code: "EUR", ...bond }
    });
    await callTool(client, "portfolixir.securities.update", { id: 7, security: bond });

    assert.deepEqual(requests[0].body, {
      security: { name: "Musterland Anleihe 2031", currency_code: "EUR", ...bond }
    });
    assert.deepEqual(requests[1].body, { security: bond });

    await assert.rejects(
      callTool(client, "portfolixir.securities.update", {
        id: 7,
        security: { coupon_frequency: "monthly" }
      })
    );
    await assert.rejects(
      callTool(client, "portfolixir.securities.update", { id: 7, security: { coupon_rate: 2.5 } })
    );

    await callTool(client, "portfolixir.securities.update", {
      id: 7,
      security: { coupon_rate: null, issue_date: null }
    });
    assert.deepEqual(requests[2].body, { security: { coupon_rate: null, issue_date: null } });
  });

  it("states the cumulative split bound on the split tools", () => {
    for (const name of ["portfolixir.splits.preview", "portfolixir.splits.create"]) {
      const description = listTools().find((tool) => tool.name === name)?.description ?? "";
      assert.match(description, /10\^12/, name);
    }
  });

  // User story (ADR-0002):
  // As the operator's agent keeping classifications, accounts, plans and tax
  // records through the companion,
  // I want each call to reach the one route the API serves it under, with
  // what I gave it,
  // so that a read answers what I asked and a write changes the record I
  // named.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request: the ids in the path, the filters
  //   in the query, the record in the body under its own name.
  // - A classification's and a category's position is sent up to both ends of
  //   the four bytes its column holds.
  it("sends each classification read and write to its route", async () => {
    const tree = { name: "Satellite", position: 2_147_483_647 };
    const category = { name: "Edge", parent_id: 8, position: 0 };

    await assertSent([
      ["the trees", "portfolixir.classifications.list", {}, "GET /api/v1/classifications"],
      [
        "a new tree",
        "portfolixir.classifications.create",
        { classification: tree },
        "POST /api/v1/classifications",
        { classification: tree }
      ],
      [
        "a tree's place",
        "portfolixir.classifications.update",
        { id: 3, classification: { position: -2_147_483_648 } },
        "PATCH /api/v1/classifications/3",
        { classification: { position: -2_147_483_648 } }
      ],
      ["a tree removed", "portfolixir.classifications.delete", { id: 4 }, "DELETE /api/v1/classifications/4"],
      [
        "a new category",
        "portfolixir.classifications.categories.create",
        { classification_id: 3, category },
        "POST /api/v1/classifications/3/categories",
        { category }
      ],
      [
        "a category's text and color",
        "portfolixir.classifications.categories.update",
        { classification_id: 3, id: 5, category: { description: "Core equity", color: "#2563eb" } },
        "PATCH /api/v1/classifications/3/categories/5",
        { category: { description: "Core equity", color: "#2563eb" } }
      ],
      [
        "a security's category",
        "portfolixir.classifications.assign",
        { classification_id: 3, security_id: 7, category_id: 9 },
        "PUT /api/v1/classifications/3/assignments",
        { security_id: 7, category_id: 9 }
      ],
      [
        "several securities' category",
        "portfolixir.classifications.assign_bulk",
        { classification_id: 3, category_id: 9, security_ids: [1, 2, 7] },
        "PUT /api/v1/classifications/3/assignments/bulk",
        { category_id: 9, security_ids: [1, 2, 7] }
      ],
      [
        "a security's category cleared",
        "portfolixir.classifications.unassign",
        { classification_id: 3, security_id: 7 },
        "DELETE /api/v1/classifications/3/assignments/7"
      ]
    ]);
  });

  it("sends each account, plan, snapshot and tax record's call to its route", async () => {
    const portfolio = { name: "Synthetic", base_currency_code: "EUR" };
    const cash_account = { name: "Synthetic cash", currency_code: "EUR", liquidity_role: "reserve" };
    const securities_account = { cash_account_id: 2, name: "Synthetic depot" };
    const quotes = [{ date: "2026-02-02", close: "101.25" }];

    await assertSent([
      ["the portfolios", "portfolixir.portfolios.list", {}, "GET /api/v1/portfolios"],
      ["a new portfolio", "portfolixir.portfolios.create", { portfolio }, "POST /api/v1/portfolios", { portfolio }],
      ["the cash accounts", "portfolixir.cash_accounts.list", {}, "GET /api/v1/cash_accounts"],
      [
        "a new cash account",
        "portfolixir.cash_accounts.create",
        { cash_account },
        "POST /api/v1/cash_accounts",
        { cash_account }
      ],
      ["the depots", "portfolixir.securities_accounts.list", {}, "GET /api/v1/securities_accounts"],
      [
        "a new depot",
        "portfolixir.securities_accounts.create",
        { securities_account },
        "POST /api/v1/securities_accounts",
        { securities_account }
      ],
      [
        "a depot's other cash account",
        "portfolixir.securities_accounts.update",
        { id: 6, securities_account: { cash_account_id: 3 } },
        "PATCH /api/v1/securities_accounts/6",
        { securities_account: { cash_account_id: 3 } }
      ],

      [
        "a provider's securities",
        "portfolixir.securities.search_online",
        { query: "synthetic coin", type: "crypto" },
        "GET /api/v1/securities/search?query=synthetic+coin&type=crypto"
      ],
      [
        "a security's quotes",
        "portfolixir.quotes.upsert",
        { security_id: 7, quotes },
        "PUT /api/v1/securities/7/quotes",
        { quotes }
      ],

      ["a portfolio's plans", "portfolixir.plans.list", { portfolio_id: 1 }, "GET /api/v1/portfolios/1/plans"],
      [
        "a tree's plans",
        "portfolixir.plans.list",
        { portfolio_id: 1, classification_id: 3 },
        "GET /api/v1/portfolios/1/plans?classification_id=3"
      ],
      [
        "a plan's copy",
        "portfolixir.plans.duplicate",
        { plan_id: 4, name: "Plan 2027" },
        "POST /api/v1/plans/4/duplicate",
        { name: "Plan 2027" }
      ],
      [
        "a plan's copy without a name",
        "portfolixir.plans.duplicate",
        { plan_id: 4 },
        "POST /api/v1/plans/4/duplicate",
        {}
      ],
      ["a plan put in force", "portfolixir.plans.activate", { plan_id: 12 }, "POST /api/v1/plans/12/activate", {}],
      [
        "a plan's name",
        "portfolixir.plans.rename",
        { plan_id: 12, name: "Plan 2027" },
        "PATCH /api/v1/plans/12",
        { name: "Plan 2027" }
      ],
      ["a plan removed", "portfolixir.plans.delete", { plan_id: 12 }, "DELETE /api/v1/plans/12"],
      ["a depot snapshot removed", "portfolixir.snapshots.delete", { snapshot_id: 3 }, "DELETE /api/v1/snapshots/3"],

      [
        "a holder's tax profiles",
        "portfolixir.tax_profiles.list",
        { holder: "Owner" },
        "GET /api/v1/tax/profiles?holder=Owner"
      ],
      ["a tax profile removed", "portfolixir.tax_profiles.delete", { profile_id: 4 }, "DELETE /api/v1/tax/profiles/4"],
      ["the allowance orders", "portfolixir.allowance_orders.list", {}, "GET /api/v1/tax/allowance_orders"],
      [
        "a bank's allowance order of a year",
        "portfolixir.allowance_orders.list",
        { holder: "Owner", institution: "Example Bank", tax_year: 2025 },
        "GET /api/v1/tax/allowance_orders?holder=Owner&institution=Example+Bank&tax_year=2025"
      ],
      [
        "a tax statement",
        "portfolixir.tax_snapshots.get",
        { snapshot_id: 3 },
        "GET /api/v1/tax/statement_snapshots/3"
      ],
      [
        "a tax statement removed",
        "portfolixir.tax_snapshots.delete",
        { snapshot_id: 3 },
        "DELETE /api/v1/tax/statement_snapshots/3"
      ]
    ]);
  });
});
