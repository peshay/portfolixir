import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type RefusedRow, type Says, type SentRow } from "./support/calls.js";

// The accounts a booking lands on: the internal portfolios, the cash accounts
// and the depots with their names, their balances and their merges, each tool
// calling the public JSON API only (ADR-0002). What every merge, every delete
// and every write says in the same words stands in descriptions.test.ts, what
// holds for every tool in published.test.ts, profiles.test.ts and
// closed-arguments.test.ts.
const PORTFOLIOS = "portfolixir.portfolios.list";
const PORTFOLIO_CREATE = "portfolixir.portfolios.create";

const CASH_LIST = "portfolixir.cash_accounts.list";
const CASH_CREATE = "portfolixir.cash_accounts.create";
const CASH_UPDATE = "portfolixir.cash_accounts.update";
const CASH_DELETE = "portfolixir.cash_accounts.delete";
const CASH_MERGE = "portfolixir.cash_accounts.merge";
const CASH_MERGE_PREVIEW = "portfolixir.cash_accounts.merge_preview";
const CASH_FORMER_NAME = "portfolixir.cash_accounts.remove_former_name";
const SET_BALANCE = "portfolixir.cash_accounts.set_balance";

const DEPOT_LIST = "portfolixir.securities_accounts.list";
const DEPOT_CREATE = "portfolixir.securities_accounts.create";
const DEPOT_UPDATE = "portfolixir.securities_accounts.update";
const DEPOT_DELETE = "portfolixir.securities_accounts.delete";
const DEPOT_MERGE = "portfolixir.securities_accounts.merge";
const DEPOT_MERGE_PREVIEW = "portfolixir.securities_accounts.merge_preview";
const DEPOT_FORMER_NAME = "portfolixir.securities_accounts.remove_former_name";

const BALANCE = { id: 3, date: "2026-06-01", amount: "4250.00" };

describe("the account tools", () => {
  // User story (ADR-0002; ADR-0050 §4, §7, #328):
  // As the agent keeping the operator's accounts through the companion,
  // I want each read, each change and each step of a merge to reach its one
  // route with what I gave it,
  // so that a balance lands on the account I named and a merge does what the
  // operator approved.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, the record in the body under its
  //   own name; a former name is removed by a query parameter.
  // - A merge's answer is sent as it was given, and a merge without one sends
  //   none.
  it("send each account's read and write to its route", async () => {
    const portfolio = { name: "Synthetic", base_currency_code: "EUR" };
    const depot = { cash_account_id: 2, name: "Synthetic depot" };
    const overdraft = { date: "2026-06-30", amount: "-120.50", notes: "statement" };

    const rows: SentRow[] = [
      ["the portfolios", PORTFOLIOS, {}, "GET /api/v1/portfolios"],
      ["a new portfolio", PORTFOLIO_CREATE, { portfolio }, "POST /api/v1/portfolios", { portfolio }],

      ["the cash accounts", CASH_LIST, {}, "GET /api/v1/cash_accounts"],
      ...["free_cash", "credit_line", "reserve"].flatMap((liquidity_role): SentRow[] => {
        const cash_account = { name: "Synthetic cash", currency_code: "EUR", liquidity_role };
        const changed = { name: "Renamed", liquidity_role };

        return [
          [
            `a new account of ${liquidity_role}`,
            CASH_CREATE,
            { cash_account },
            "POST /api/v1/cash_accounts",
            { cash_account }
          ],
          [
            `an account renamed and made ${liquidity_role}`,
            CASH_UPDATE,
            { id: 3, cash_account: changed },
            "PATCH /api/v1/cash_accounts/3",
            { cash_account: changed }
          ]
        ];
      }),
      ["a cash account removed", CASH_DELETE, { id: 3 }, "DELETE /api/v1/cash_accounts/3"],
      [
        "a former name removed",
        CASH_FORMER_NAME,
        { id: 3, name: "Giro & Savings" },
        "DELETE /api/v1/cash_accounts/3/former_names?name=Giro+%26+Savings"
      ],
      [
        "a balance",
        SET_BALANCE,
        BALANCE,
        "POST /api/v1/cash_accounts/3/balance",
        { date: "2026-06-01", amount: "4250.00" }
      ],
      ["an overdrawn balance", SET_BALANCE, { id: 3, ...overdraft }, "POST /api/v1/cash_accounts/3/balance", overdraft],

      ["the depots", DEPOT_LIST, {}, "GET /api/v1/securities_accounts"],
      [
        "a new depot",
        DEPOT_CREATE,
        { securities_account: depot },
        "POST /api/v1/securities_accounts",
        { securities_account: depot }
      ],
      [
        "a depot's other cash account",
        DEPOT_UPDATE,
        { id: 6, securities_account: { cash_account_id: 3 } },
        "PATCH /api/v1/securities_accounts/6",
        { securities_account: { cash_account_id: 3 } }
      ],
      ["a depot removed", DEPOT_DELETE, { id: 4 }, "DELETE /api/v1/securities_accounts/4"],
      [
        "a depot's former name removed",
        DEPOT_FORMER_NAME,
        { id: 4, name: "Depot" },
        "DELETE /api/v1/securities_accounts/4/former_names?name=Depot"
      ]
    ];

    for (const kind of ["cash_accounts", "securities_accounts"]) {
      const approved = { target_id: 5, plan_digest: "sha256:abc" };

      rows.push(
        [
          `the preview of a merge of ${kind}`,
          `portfolixir.${kind}.merge_preview`,
          { id: 3, target_id: 5 },
          `GET /api/v1/${kind}/3/merge_preview?target_id=5`
        ],
        [
          `a merge of ${kind}`,
          `portfolixir.${kind}.merge`,
          { id: 3, ...approved },
          `POST /api/v1/${kind}/3/merge`,
          approved
        ],
        ...[true, false].map((collapse_key_equal): SentRow => [
          `a merge of ${kind} that answers ${collapse_key_equal} on its equal bookings`,
          `portfolixir.${kind}.merge`,
          { id: 3, ...approved, collapse_key_equal },
          `POST /api/v1/${kind}/3/merge`,
          { ...approved, collapse_key_equal }
        ])
      );
    }

    await assertSent(rows);
  });

  // Acceptance criteria (ADR-0050 §7, §11):
  // - A liquidity role of its own, a move to another portfolio, a merge
  //   without the digest of the preview the operator approved and an answer
  //   in words are refused before any request.
  it("refuse a call that leaves out what the operator decides, before any request", async () => {
    const cash = { name: "Synthetic cash", currency_code: "EUR", liquidity_role: "savings" };

    const rows: RefusedRow[] = [
      ["a role of its own", CASH_CREATE, { cash_account: cash }, /"liquidity_role"/],
      ["a changed role of its own", CASH_UPDATE, { id: 3, cash_account: { liquidity_role: "savings" } }, /"liquidity_role"/],
      ["a cash account's other portfolio", CASH_UPDATE, { id: 3, cash_account: { portfolio_id: 2 } }, /"portfolio_id"/],
      ["a depot's other portfolio", DEPOT_UPDATE, { id: 4, securities_account: { portfolio_id: 2 } }, /"portfolio_id"/]
    ];

    for (const merge of [CASH_MERGE, DEPOT_MERGE]) {
      const answered = { id: 3, target_id: 5, plan_digest: "sha256:abc", collapse_key_equal: "yes" };

      rows.push(
        [`${merge} without its preview's digest`, merge, { id: 3, target_id: 5 }, /"plan_digest"/],
        [`${merge} answered in words`, merge, answered, /"collapse_key_equal"/]
      );
    }

    await assertRefused(rows);
  });

  // User story (#831's lesson: agents read descriptions, not pages; ADR-0024;
  // ADR-0050 §3, §4, §7, §8, §10 and §11, #884, #919, #957; FR-32):
  // As the agent about to rename, delete, merge or set the balance of an
  // account,
  // I want each tool to say what the next import does afterwards and what the
  // API refuses,
  // so that a rename opens no second account, a booked history is never
  // re-denominated, and a balance is not set where a booking is missing.
  //
  // Acceptance criteria:
  // - The portfolio tools send a grouping to buckets and views.
  // - Both renames say the same, but for the account they name: which name an
  //   import books by, what becomes of the previous one, when it is not kept.
  // - Both removals of a former name say what the next import then does, and
  //   how a name with an invisible character is given back.
  // - Each merge says what it moves, and which name it does not keep; each
  //   preview, which figures it restates.
  const says: Says = {
    [CASH_UPDATE]: {
      "what freezes with a booking": /currency_code and its portfolio binding freeze/,
      "which reference freezes it": [/either leg/, /linked depot/]
    },
    [`${CASH_UPDATE} > cash_account > currency_code`]: {
      "when it freezes": /Frozen once a transaction \(either leg\) or a linked depot references the account/
    },
    [CASH_DELETE]: {
      "which booking keeps it": /either leg/,
      "what goes with it": /bucket links are removed first, journaled/
    },
    [SET_BALANCE]: {
      "what to do first": /booking the missing transaction of the correct kind/,
      "that it is a last resort": /last resort/
    },
    [CASH_MERGE]: {
      "what becomes of a name another account carries": /not kept \(the preview lists it in former_names\.not_kept with held_by\)/,
      "where an import then books": /books to that other account/
    },
    [CASH_MERGE_PREVIEW]: {
      "what a restated balance needs": /record the amount of each trade errors\.bookings names first/,
      "when no booking is named": /with none named, the sum is too large/
    },
    [DEPOT_DELETE]: {
      "which booking keeps it": /either leg/,
      "what goes with it": /position overrides are removed first, journaled/
    },
    [DEPOT_MERGE]: {
      "which cash account a booking keeps": /each keeping its cash account/,
      "what a position keeps": /view membership/,
      "what becomes of a name another depot carries": /not kept/,
      "where an import then books": /books to that other depot/
    },
    [DEPOT_MERGE_PREVIEW]: {
      "whose average its result is, and on which basis": [/realized_result/, /moving-average/, /positions_basis/],
      "when the FIFO gains change": /FIFO realized gains do not change unless equal bookings are removed/,
      "the external flows that move": [
        /flow_changes/,
        /boundary_removed/,
        /transfer or trade straddling/,
        /flow_basis/
      ]
    }
  };

  for (const merge of [CASH_MERGE, DEPOT_MERGE]) {
    says[merge] = {
      ...says[merge],
      "what becomes of the source's name": /Its name, and each of its former names, becomes a former name of the target/
    };
  }

  for (const tool of [PORTFOLIOS, PORTFOLIO_CREATE]) {
    says[tool] = { "that it is deprecated": /deprecated/i, "what groups instead": [/buckets/i, /views/i] };
  }

  for (const [kind, noun] of [
    ["cash_accounts", "cash account"],
    ["securities_accounts", "securities account"]
  ]) {
    says[`portfolixir.${kind}.list`] = { "the names an import still books by": /former_names/ };
    says[`portfolixir.${kind}.create`] = { "which name it refuses": /live or former name answers 422/ };
    says[`portfolixir.${kind}.update`] = {
      ...says[`portfolixir.${kind}.update`],
      "what becomes of the previous name": [
        /keeps the previous name as a former name of this account/,
        /listed in former_names/
      ],
      "which name an import books by": /live name first, then by the former names/,
      "which export it covers": /re-export that changed inside Portfolio Performance/,
      "when an import creates an account": [
        /checks each row's content hash before it resolves an account/,
        /creates an account only with its first new booking/,
        /no empty account appears under the old name/
      ],
      "the way back": /Renaming back to a former name consumes it/,
      "when the previous name is not kept": [
        new RegExp(`While another ${noun} in the portfolio still carries the previous name as its live name`),
        /the previous name is not kept: an import naming it books to that other account/
      ],
      "which name it refuses": /live or former name is refused with 422 on errors\.name/
    };
    says[`portfolixir.${kind}.remove_former_name`] = {
      "what the journal keeps": /journaled/,
      "what the next import does": /An import that still names '<name>' will then create a new account\./,
      "how to give back a name with an invisible character": /spelled \[U\+XXXX\]; pass it as listed/
    };
  }

  it("say what the next import does and what is refused", () => {
    assertSays(says);
  });
});
