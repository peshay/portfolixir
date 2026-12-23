import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { allTools } from "../src/tools.js";
import { assertSays, description, type Says } from "./support/calls.js";

// What several tools' descriptions have to tell the agent in the same words,
// or against each other: which of two scopes a figure has, what a figure
// leaves out, what a call removes or makes permanent, what a retry does. The
// words of one tool alone stand with its calls; that a host receives a
// description as it is defined, in published.test.ts.

// The reads that exist at two scopes, steered to each other and not merged:
// what the view tool reads when it is given no id, and where the portfolio
// tool sends a question about everything.
const EVERY_ACCOUNT = "with no id, every account in EUR";
const TWINS = [
  ["valuation", "with no id, the total of every account", "For a total, read that, not a sum of portfolios."],
  ["performance", EVERY_ACCOUNT, "For every account, read that; returns of several portfolios do not add up."],
  ["benchmark", EVERY_ACCOUNT, "For every account, read that; returns of several portfolios do not add up."],
  ["contribution", EVERY_ACCOUNT, "For every account, read that, not a sum of portfolios."],
  ["bands", EVERY_ACCOUNT, "For every account, read that, not a sum of portfolios."]
] as const;

const names = (tools: ReturnType<typeof allTools>) => tools.map((tool) => tool.name);

describe("the tools' descriptions", () => {
  // User story (A2, #993; #1007, #1056; FR-41, ADR-0051 §6; FR-53):
  // As the agent asked for a figure that exists at two scopes,
  // I want both tools of a pair to name each other and say how their scopes
  // differ,
  // so that I pick the scope the question asks for instead of guessing.
  //
  // Acceptance criteria:
  // - Each portfolio-scope description names its view twin, and each view
  //   description names its portfolio twin, as "Scope twin: <name>".
  // - Both sides state the difference: one portfolio record in its base
  //   currency, with a view that narrows within it, against a view across
  //   every portfolio, each account counted once, in EUR; and that the view
  //   tool without an id reads every account.
  // - The portfolio side sends a question about every account to its twin,
  //   not to a sum of portfolios; for the two returns it adds that returns of
  //   several portfolios do not add up.
  it("name the twin of a read that exists at two scopes, and the difference", () => {
    for (const [figure, withoutId, steer] of TWINS) {
      const [portfolio, view] = [`portfolixir.portfolios.${figure}`, `portfolixir.views.${figure}`];

      for (const [tool, twin] of [
        [portfolio, view],
        [view, portfolio]
      ]) {
        for (const words of [
          `Scope twin: ${twin}`,
          "ONE portfolio record in its base currency, its view narrowing within that portfolio",
          "a view across EVERY portfolio, each account counted once, in EUR",
          withoutId
        ]) {
          assert.ok(description(tool).includes(words), `${tool} says "${words}"`);
        }
      }

      assert.ok(description(portfolio).includes(steer), `${portfolio} says "${steer}"`);
    }
  });

  // User story (#1212; #1369; ADR-0010, amendment of 2026-12-03):
  // As the operating LLM agent,
  // I want the holdings, category-result and trades tools to say whether a
  // buy's and a sell's fees and taxes are in the figures they serve, and at
  // which price an open lot is valued,
  // so that I do not set an open position's cost against a closed trade's
  // basis as if they counted the same, nor take a lot's price for a quote.
  const figures: Says = {
    "portfolixir.holdings.list": {
      "that its costs leave out the buys' fees and taxes":
        /cost_basis and base_cost leave out the buys' fees and taxes/,
      "where the payload states it": /computation_basis/
    },
    "portfolixir.portfolios.category_results": {
      "that invested leaves them out": /invested \(the members' base_cost, without the buys' fees and taxes\)/
    },
    "portfolixir.trades.list": {
      "that a closed trade carries them":
        /basis includes the buys' fees and taxes, proceeds are net of the sell's/,
      "that an open lot leaves them out, and whose they are":
        /an open lot's prices, base_cost and P&L leave them out; its buy_fees\/buy_taxes are the whole buy's, for original_quantity, the share already sold being in the closed trade's/,
      "an open lot's price, its source and its date":
        /latest_price \(price on today, ADR-0010\), price_source, price_date/
    }
  };

  it("say which figures carry fees and taxes, and at which price an open lot stands", () => {
    assertSays(figures);
  });

  // User story (E25 S7, G31; the review round, R1):
  // As the agent about to retry a write that timed out,
  // I want every write whose retry can add a second record to say, where I
  // read it, that a timeout means the outcome is unknown,
  // so that I re-read before I retry instead of storing a duplicate.
  //
  // Acceptance criteria:
  // - The tools that write and are not idempotent state the outcome-unknown
  //   rule and the re-read, and no other tool does.
  it("state the outcome-unknown rule on every write a retry could duplicate, and on no other", () => {
    const says = /answers outcome unknown .* so re-read before retrying; a retry can duplicate it\./;

    assert.deepEqual(
      names(allTools().filter((tool) => says.test(tool.description))),
      names(allTools().filter(({ annotations }) => !annotations.readOnlyHint && !annotations.idempotentHint))
    );
  });

  // User story (E25 S7, G28; the review round, R1, R6; #1378 with ADR-0017's
  // amendment of 2026-11-04):
  // As the agent about to delete a tree, a category or a view, or to store an
  // entry or a policy rule,
  // I want the description to name everything one call removes or makes
  // permanent, and what the journal keeps of it,
  // so that I do not take a one-row delete for what is a cascade.
  //
  // Acceptance criteria:
  // - The classification, category and view deletes name each kind of row the
  //   delete removes with them, and say that the journal keeps each removed
  //   row as its own delete; the journal tool says that a delete's after is
  //   null, and up to which release it was not.
  // - Each append-only write says that what it adds is permanent; a rule's
  //   says since when, and that retiring is the only way to end it.
  // - The security create says that it reaches a provider.
  // - A tool hinted as only adding claims no change to a stored row.
  const removesOrKeeps: Says = {
    "portfolixir.classifications.delete": {
      "that it is a cascade": /ONE CALL REMOVES/,
      categories: /every category of the tree, at every depth/,
      assignments: /every security's assignment in it/,
      "target weights": /every target weight on its categories/,
      plans: /every target plan of the tree/,
      "the journal's order": /journaled as its own delete before the classification's/
    },
    "portfolixir.classifications.categories.delete": {
      "that it is a cascade": /ONE CALL REMOVES/,
      "sub-categories": /its sub-categories at every depth/,
      assignments: /assignments to any of them/,
      "target weights": /target weights on any of them/,
      "the journal's order": /journaled as its own delete, the lowest categories first/
    },
    "portfolixir.views.delete": {
      "that it is a cascade": /ONE CALL REMOVES/,
      "bucket sets": /include and exclude bucket sets/,
      plans: /every target plan scoped to the view/,
      snapshots: /every depot snapshot taken in its scope/,
      "the journal's order": /journaled one delete each before the view's/
    },
    "portfolixir.journal.list": {
      "what a delete's after holds": /A delete's after is null/,
      "the last release that kept the older shapes": /2026\.11\.8 or earlier/
    },
    "portfolixir.notes.append": { "that it is permanent": /PERMANENT/ },
    "portfolixir.predictions.create": { "that it is permanent": /PERMANENT/ },
    "portfolixir.policy_rules.create": {
      "since when it is permanent": /PERMANENT once in force/,
      "how it ends": /can only be retired/
    },
    "portfolixir.policy_rules.add_version": {
      "since when it is permanent": /PERMANENT once in force/,
      "what becomes of the version in force": /the previous version is closed the day before/,
      "what becomes of a scheduled one": /only scheduled .* is replaced by adding a version/
    },
    "portfolixir.securities.create": { "that it reaches a provider": /provider/ }
  };

  it("name what a call removes, replaces or makes permanent", () => {
    assertSays(removesOrKeeps);

    for (const { name, annotations } of allTools()) {
      if (annotations.readOnlyHint || annotations.destructiveHint) continue;

      assert.doesNotMatch(
        description(name),
        /\b(is archived|are dropped|is dropped|written onto|is closed|is replaced)\b/,
        `${name} says it changes stored rows but is hinted as only adding`
      );
    }
  });

  // User story (E25 S7, G30, the wording half; T-8):
  // As the operator whose agent's own token can store policy rules,
  // I want the rule tools to call a rule a stored rule and to point to the
  // audit journal for who wrote it,
  // so that a rule the agent wrote is not presented to it as my standard.
  //
  // Acceptance criteria:
  // - No policy-rule tool and not the findings read calls a rule the
  //   operator's, in its title, its description or its schema.
  // - The list, show, create and add_version descriptions point to the audit
  //   journal for who wrote a rule or a version.
  it("call a policy rule a stored rule and point to the journal for its author", () => {
    const ruleTools = allTools().filter((tool) => /\.policy_(rules\.|findings$)/.test(tool.name));

    assert.equal(ruleTools.length, 8);

    for (const { name, title, inputSchema } of ruleTools) {
      assert.doesNotMatch(`${title} ${description(name)} ${JSON.stringify(inputSchema)}`, /operator's/i, name);
    }

    for (const tool of ["list", "get", "create", "add_version"]) {
      assertSays({
        [`portfolixir.policy_rules.${tool}`]: {
          "that it is a stored rule": /a stored rule/,
          "where its author is": /audit journal \(portfolixir\.journal\.list/
        }
      });
    }
  });
});
