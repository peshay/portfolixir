---
layout: docs
title: "ADR-0002: Thin MCP companion over the JSON API"
description: Decision that the MCP companion wraps the public JSON API only.
---

# ADR-0002: Thin MCP companion over the JSON API only

- **Status:** Accepted. Amended on 2026-12-18 by the Sprint 42 planning PR
  (the protocol revisions the companion serves; see the amendment at the
  end).
- **Date:** 2026-05-23

## Context

Portfolixir exposes its supported actions to MCP clients through a companion
server in `mcp-server/`. The companion could either reach into the application
directly (shared database or Elixir contexts) or call the public JSON API like
any other client.

## Decision

The MCP companion is a thin TypeScript wrapper that calls the public `/api/v1`
JSON API only. It must not access the database or Elixir contexts directly. The
companion stays installable and runnable separately from Docker Compose.

## Consequences

- The JSON API is the single supported integration contract; MCP and other
  clients exercise the same code paths, validation, and authorisation.
- No second data path to keep in sync with the domain, and no way for MCP to
  bypass API-level rules.
- The companion needs its own local auth: `PORTFOLIXIR_API_TOKEN` to call the
  API, and `PORTFOLIXIR_MCP_TOKEN` for its HTTP transport.
- Any capability MCP needs must first exist as a JSON API endpoint.

## Amendment: the protocol revisions the companion serves (2026-12-18, Sprint 42 planning; idea I68)

**Context.** The Model Context Protocol's current revision is 2026-07-28
([its changelog](https://modelcontextprotocol.io/specification/2026-07-28/changelog)).
It drops the handshake and the session: a request carries its revision and
the client's capabilities itself, and a client asks `server/discover` what
a server speaks. It adds a hint on a list answer for how long it holds, and
it deprecates Roots, Sampling, Logging, the HTTP+SSE transport and dynamic
client registration. The next revision is announced for 2027-03-30. The
specification's site did not answer from the planning session: what the
revision changes is read from its changelog as search results quote it,
from the protocol's blog and release pages, and from the documentation in
the SDK's installed package, which the measurements below were run
against.

The owner asked on 2026-12-18 that the companion speak it. What was
measured that day, on `main` (`6f1242a`):

- **The companion answers the older handshake only.** It runs on the MCP
  TypeScript SDK v2 (`@modelcontextprotocol/server` 2.5.0,
  `@modelcontextprotocol/node` 2.1.2), which serves both. Asked for
  2026-07-28 in a handshake it answers 2025-11-25, and it answers
  `server/discover` with "Method not found". A client that negotiates
  falls back to the handshake, over stdio and over HTTP.
- **It uses none of what the revision deprecates.** It declares tools and
  prompts and nothing else, and it authenticates with a local bearer
  token, not OAuth.
- **Its HTTP door holds no session already**: it makes one server per
  request. A `GET /mcp` with the token holds an event stream open that
  never carries a message, and a `DELETE /mcp` answers 200.
- **Serving both is two entry points.** On a copy, the stdio entry made
  with the SDK's `serveStdio` and the HTTP entry with its
  `createMcpHandler` under `toNodeHandler` (10 lines in, 18 out) gave a
  negotiating client 2026-07-28 over both transports, with the 183 tools
  of the full profile, the three prompts and the instructions it gets
  today, and a client that opens with the handshake 2025-11-25 as today.
  The companion's 384 tests passed unchanged on that copy, so none of
  them holds the revision yet.
- **The SDK's newest release** (`server` 2.6.0 and `node` 2.1.3 of
  2026-12-17) built, passed the same 384 tests and `npm audit` on a copy.

**Decision.**

1. **The companion serves the protocol's current revision and the older
   handshake side by side**, over stdio and over HTTP, from one definition
   of its tools, its prompts and its instructions. A client that
   negotiates gets 2026-07-28. A client that opens with the handshake gets
   what it gets today, to the byte: the capture
   `mcp-server/test/fixtures/stdio-surface.json` does not change. *Why
   both:* the operator's agent runs in a client the operator does not
   build, and a companion that spoke the new revision alone would lock out
   every client that has not moved.
2. **The gate in front is the companion's own, and it does not move.**
   The Host guard, the Origin guard and the token gate with its throttle
   answer in that order, before a body is read and before a server is
   made, for a request of either revision. The SDK's handler checks
   neither a host nor an origin nor a token, and says so; the transport's
   own host check, which stood behind the companion's guard, goes with the
   transport. A test holds that a refused request makes no server, and is
   attacked with each guard removed in turn.
3. **`GET /mcp` and `DELETE /mcp` answer 405.** The companion sends no
   message of its own, so it has no stream to hold open and no session to
   end. A client of the older revision reads 405 as "no stream here",
   which that revision allows; the SDK's client, opened with the
   handshake, listed and called through it on the copy.
4. **A list answer says how long it holds**, in the current revision:
   `ttlMs` of five minutes and `cacheScope: private` on `tools/list` and
   `prompts/list`. *Why five minutes:* the list changes only when the
   companion is replaced by another release or started under another
   profile, so the bound is how long a client may hold the list of the
   release before; the full profile's list is about 245 kB, which a client
   need not fetch twice in a conversation. *Why private:* the list stands
   behind a token.
5. **The contract's manifest records the move** as an entry without an
   endpoint or a tool, as entry 23 recorded the move to the SDK's v2. No
   tool's name, schema, hint or answer changes.
6. **Not adopted, each an idea (I68) and none built:** a question to the
   operator inside a call (`input_required`), long calls as tasks, events
   from the server, skills shipped by the server, a widget shown in the
   agent's own window (MCP Apps) and a server card. *Why:* Tasks, Events,
   Skills and Server Cards are experimental or beta in the SDK, so their
   wire format may still move; events from the companion stand next to
   gate B3.7; and "preview, then apply" stays two calls until a decision
   of its own says who confirms.
7. **The older handshake is served while the SDK serves it.** Ending it
   earlier is a decision of its own, because it locks a client out. The
   sprint's version check names the protocol's newest revision beside the
   one the companion serves, from Sprint 42 on.

**What the owner may flip**, each by naming it on the planning PR:

| Phrase | What changes |
|---|---|
| „Revision später“ | Lane R leaves Sprint 42; the SDK's bump stays with the version check, and the amendment waits for the sprint that takes the lane |
| „kein Cache-Hinweis“ | point 4 is not built; a list answer keeps the SDK's default, which is "do not hold" |
| „Liste eine Stunde“ | point 4's `ttlMs` is an hour |
| „nur die neue Revision“ | point 1 serves 2026-07-28 alone; a client that opens with the handshake is refused with the revisions the companion speaks |
