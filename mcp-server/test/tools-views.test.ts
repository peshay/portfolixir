import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent, type Says, type SentRow } from "./support/calls.js";

// How the operator's holdings are grouped: the buckets and what carries them,
// the views over them with the default one, and the depot snapshots taken in
// a view's scope, each tool calling the public JSON API only (ADR-0002). The
// figures of a view stand in tools-figures.test.ts, what a view's delete
// removes and how its preview is asked for in descriptions.test.ts, what holds
// for every tool in published.test.ts, profiles.test.ts and
// closed-arguments.test.ts.
const BUCKETS = "portfolixir.buckets.list";
const BUCKET = "portfolixir.buckets.get";
const BUCKET_CREATE = "portfolixir.buckets.create";
const BUCKET_UPDATE = "portfolixir.buckets.update";
const BUCKET_DELETE = "portfolixir.buckets.delete";

const DEPOT_BUCKETS = "portfolixir.securities_accounts.set_buckets";
const CASH_BUCKETS = "portfolixir.cash_accounts.set_buckets";
const POSITION_BUCKETS = "portfolixir.securities_accounts.set_position_buckets";
const POSITION_BUCKETS_CLEAR = "portfolixir.securities_accounts.clear_position_buckets";

const VIEWS = "portfolixir.views.list";
const VIEW = "portfolixir.views.get";
const VIEW_CREATE = "portfolixir.views.create";
const VIEW_UPDATE = "portfolixir.views.update";
const VIEW_DELETE = "portfolixir.views.delete";
const VIEW_BUCKETS = "portfolixir.views.set_buckets";
const DEFAULT_VIEW = "portfolixir.settings.get_default_view";
const DEFAULT_VIEW_SET = "portfolixir.settings.set_default_view";

const SNAPSHOTS = "portfolixir.snapshots.list";
const SNAPSHOT_CREATE = "portfolixir.snapshots.create";
const SNAPSHOT_DELETE = "portfolixir.snapshots.delete";
const SNAPSHOT_COMPARISON = "portfolixir.snapshots.comparison";

describe("the bucket, view and snapshot tools", () => {
  // User story (ADR-0002; ADR-0024; ADR-0027; #894, #1315):
  // As the operator's agent grouping the holdings,
  // I want each bucket, each view, each assignment and each depot snapshot to
  // reach its one route with what I gave it,
  // so that a scope is what the operator asked for, and a restructuring (copy
  // the plan, freeze the state, compare later) never needs the screen.
  //
  // Acceptance criteria:
  // - Each row's call makes its one request, the record in the body under its
  //   own name.
  // - A set of buckets left out is sent as the empty set: on a position the
  //   explicit "no buckets", on a view a side that names none. include_all
  //   left out is not sent, so it stays as it is.
  // - A default view left out, or null, is sent as null: Everything.
  it("send each bucket's, view's and snapshot's call to its route", async () => {
    const snapshot = { name: "Before restructuring", as_of: "2026-02-15" };

    const rows: SentRow[] = [
      ["the buckets", BUCKETS, {}, "GET /api/v1/buckets"],
      ["a bucket", BUCKET, { id: 1 }, "GET /api/v1/buckets/1"],
      ...[{ name: "Retirement" }, { name: "Free", dimension: "tag" }, { name: "Main", dimension: "scope" }].map(
        (bucket): SentRow => [
          `a new bucket ${bucket.name}`,
          BUCKET_CREATE,
          { bucket },
          "POST /api/v1/buckets",
          { bucket }
        ]
      ),
      [
        "a bucket's color",
        BUCKET_UPDATE,
        { id: 1, bucket: { color: "#0f766e" } },
        "PATCH /api/v1/buckets/1",
        { bucket: { color: "#0f766e" } }
      ],
      ["a bucket removed", BUCKET_DELETE, { id: 1 }, "DELETE /api/v1/buckets/1"],

      [
        "a depot's buckets",
        DEPOT_BUCKETS,
        { id: 1, bucket_ids: [3, 4] },
        "PUT /api/v1/securities_accounts/1/buckets",
        { bucket_ids: [3, 4] }
      ],
      [
        "a depot without buckets",
        DEPOT_BUCKETS,
        { id: 1 },
        "PUT /api/v1/securities_accounts/1/buckets",
        { bucket_ids: [] }
      ],
      [
        "a cash account's bucket",
        CASH_BUCKETS,
        { id: 2, bucket_ids: [5] },
        "PUT /api/v1/cash_accounts/2/buckets",
        { bucket_ids: [5] }
      ],
      [
        "a cash account without buckets",
        CASH_BUCKETS,
        { id: 2 },
        "PUT /api/v1/cash_accounts/2/buckets",
        { bucket_ids: [] }
      ],
      [
        "a position's own bucket",
        POSITION_BUCKETS,
        { id: 1, security_id: 7, bucket_ids: [3] },
        "PUT /api/v1/securities_accounts/1/positions/7/buckets",
        { bucket_ids: [3] }
      ],
      [
        "a position in no bucket",
        POSITION_BUCKETS,
        { id: 1, security_id: 7 },
        "PUT /api/v1/securities_accounts/1/positions/7/buckets",
        { bucket_ids: [] }
      ],
      [
        "a position back to its depot's buckets",
        POSITION_BUCKETS_CLEAR,
        { id: 1, security_id: 7 },
        "DELETE /api/v1/securities_accounts/1/positions/7/buckets"
      ],

      ["the views", VIEWS, {}, "GET /api/v1/views"],
      ["a view", VIEW, { id: 2 }, "GET /api/v1/views/2"],
      ["a new view", VIEW_CREATE, { view: { name: "Liquid" } }, "POST /api/v1/views", { view: { name: "Liquid" } }],
      [
        "a view's rule",
        VIEW_UPDATE,
        { id: 2, view: { include_all: false } },
        "PATCH /api/v1/views/2",
        { view: { include_all: false } }
      ],
      ["a view removed", VIEW_DELETE, { id: 2 }, "DELETE /api/v1/views/2"],
      [
        "what a view's delete would remove",
        VIEW_DELETE,
        { id: 2, dry_run: true },
        "DELETE /api/v1/views/2?dry_run=true"
      ],
      [
        "a view's buckets",
        VIEW_BUCKETS,
        { id: 2, include: [3, 4], exclude: [9] },
        "PUT /api/v1/views/2/buckets",
        { include: [3, 4], exclude: [9] }
      ],
      ["a view of no bucket", VIEW_BUCKETS, { id: 2 }, "PUT /api/v1/views/2/buckets", { include: [], exclude: [] }],
      ...[false, true].map((include_all): SentRow => [
        `a view's buckets with include_all ${include_all}`,
        VIEW_BUCKETS,
        { id: 2, include: [3], include_all },
        "PUT /api/v1/views/2/buckets",
        { include: [3], exclude: [], include_all }
      ]),

      ["the default view", DEFAULT_VIEW, {}, "GET /api/v1/settings/default_view"],
      ["a new default view", DEFAULT_VIEW_SET, { view_id: 2 }, "PUT /api/v1/settings/default_view", { view_id: 2 }],
      ...[{}, { view_id: null }].map((everything): SentRow => [
        `no default view, as ${JSON.stringify(everything)}`,
        DEFAULT_VIEW_SET,
        everything,
        "PUT /api/v1/settings/default_view",
        { view_id: null }
      ]),

      ["the snapshots", SNAPSHOTS, {}, "GET /api/v1/snapshots?limit=200"],
      ["the newest snapshots", SNAPSHOTS, { limit: 2 }, "GET /api/v1/snapshots?limit=2"],
      ["a snapshot of everything", SNAPSHOT_CREATE, snapshot, "POST /api/v1/snapshots", snapshot],
      [
        "a snapshot of a view",
        SNAPSHOT_CREATE,
        { ...snapshot, view_id: 5 },
        "POST /api/v1/snapshots",
        { ...snapshot, view_id: 5 }
      ],
      ["a snapshot removed", SNAPSHOT_DELETE, { snapshot_id: 3 }, "DELETE /api/v1/snapshots/3"],
      [
        "a portfolio beside a snapshot",
        SNAPSHOT_COMPARISON,
        { portfolio_id: 1, snapshot_id: 3 },
        "GET /api/v1/portfolios/1/snapshots/3/comparison?basis=short"
      ]
    ];

    await assertSent(rows);
  });

  // Acceptance criteria (ADR-0024):
  // - A bucket's dimension is one of the two and is fixed at creation; a
  //   snapshot names its day.
  it("refuse a dimension of its own and a snapshot without its day, before any request", async () => {
    await assertRefused([
      ["a third dimension", BUCKET_CREATE, { bucket: { name: "Bad", dimension: "layer" } }, /"dimension"/],
      ["a changed dimension", BUCKET_UPDATE, { id: 1, bucket: { dimension: "scope" } }, /"dimension"/],
      ["a snapshot without its day", SNAPSHOT_CREATE, { name: "Before restructuring" }, /"as_of"/]
    ]);
  });

  // User story (#831's lesson: agents read descriptions, not pages; E25 S6;
  // #919, #1315; ADR-0027):
  // As the agent about to change what a view holds,
  // I want each tool to say what the change does to the accounts, the
  // positions and the stored definition,
  // so that no holding enters or leaves a scope unseen.
  //
  // Acceptance criteria:
  // - The view writes say that the journal keeps both sides of a change, and
  //   the set's, that include_all left out stays.
  // - A bucket's delete says that a position it leaves without a bucket does
  //   not fall back to its depot's.
  // - Both override writers say what a depot or a security deleted meanwhile
  //   answers.
  // - The comparison says that its two sides are on different bases.
  const says: Says = {
    [BUCKET_DELETE]: {
      "what a position it empties becomes": [/does not inherit its depot's buckets/, /keeps an empty set of its own and does not inherit/]
    },
    "portfolixir.securities_accounts.set_buckets": { "what a missing list does": /An empty or missing bucket_ids clears them/ },
    "portfolixir.cash_accounts.set_buckets": { "what a missing list does": /An empty or missing bucket_ids clears them/ },
    [POSITION_BUCKETS]: {
      "what a missing list does": /An empty or missing bucket_ids means deliberately none/,
      "how to inherit again": /portfolixir\.securities_accounts\.clear_position_buckets/
    },
    [VIEW_BUCKETS]: {
      "what becomes of include_all": /include_all in the same call narrows to the include list \(false\) or widens to all \(true\); left out, it stays/
    },
    [SNAPSHOT_COMPARISON]: {
      "that its two sides differ": /The two sides are NOT on one basis/
    }
  };

  it("say what a change does to a scope and what the journal keeps of it", () => {
    assertSays(says);
  });
});
