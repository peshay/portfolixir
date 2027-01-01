import { describe, it } from "node:test";

import { assertRefused, assertSays, assertSent } from "./support/calls.js";

// The tops and flops per calendar window (ADR-0061 §9): one read for a view
// and for everything, calling the public JSON API only (ADR-0002). What holds
// for every tool (its hints, its profiles, an argument it does not name)
// stands in published.test.ts, profiles.test.ts and closed-arguments.test.ts.
const MOVERS = "portfolixir.views.movers";

describe("the movers tool", () => {
  // User story (ADR-0061 §7, §9):
  // As the agent the operator runs,
  // I want what moved most in a view, or in everything, over a calendar
  // window as a tool calling the API,
  // so that I read the same two rankings the operator's Overview shows.
  //
  // Acceptance criteria:
  // - With an id it reads that view, without one everything; window, limit
  //   and include_unanswered go along as given, false too.
  // - A window that is not one of day, week, month, quarter, ytd and 1y, and
  //   a limit outside 1 to 50 are refused before any request.
  // - The description names both rankings and their halves.
  it("reads a view's or everything's, over each window", async () => {
    await assertSent([
      ["everything over the day", MOVERS, {}, "GET /api/v1/movers?basis=short"],
      ["a view over the day", MOVERS, { id: 3 }, "GET /api/v1/views/3/movers?basis=short"],
      [
        "a view with its unanswered",
        MOVERS,
        { id: 3, window: "week", limit: 50, include_unanswered: true },
        "GET /api/v1/views/3/movers?window=week&limit=50&include_unanswered=true&basis=short"
      ],
      [
        "everything without the unanswered",
        MOVERS,
        { window: "1y", include_unanswered: false },
        "GET /api/v1/movers?window=1y&include_unanswered=false&basis=short"
      ],
      ["the day, named", MOVERS, { window: "day" }, "GET /api/v1/movers?window=day&basis=short"],
      ["the month", MOVERS, { window: "month" }, "GET /api/v1/movers?window=month&basis=short"],
      ["the quarter", MOVERS, { window: "quarter" }, "GET /api/v1/movers?window=quarter&basis=short"],
      ["the year so far", MOVERS, { window: "ytd" }, "GET /api/v1/movers?window=ytd&basis=short"]
    ]);
  });

  it("refuses a window or a limit it does not have, before any request", async () => {
    await assertRefused([
      ["a window of two weeks", MOVERS, { window: "fortnight" }, /"window"/],
      ["a window in capitals", MOVERS, { window: "Week" }, /"window"/],
      ["no rows", MOVERS, { limit: 0 }, /"limit"/],
      ["51 rows", MOVERS, { limit: 51 }, /"limit"/],
      ["a view that is none", MOVERS, { id: 0 }, /"id"/]
    ]);
  });

  it("says what it ranks", () => {
    assertSays({
      [MOVERS]: {
        "whom the first ranking holds": /price_return ranks the securities held at its end by EUR price return/,
        "whom the second holds": /contribution every position, sold ones too .* by EUR money contribution/,
        "their two halves": /Each has highest and lowest/
      }
    });
  });
});
