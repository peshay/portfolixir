---
layout: docs
title: "ADR-0002: Thin MCP companion over the JSON API"
description: "The MCP companion calls the public JSON API only, never the database or the application's code. It runs on its own, checks every HTTP request itself, and serves the protocol's current revision and the older handshake from one definition."
---

# ADR-0002: Thin MCP companion over the JSON API only

- **Status:** Accepted, amended on 2026-12-18
- **Date:** 2026-05-23
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0002-thin-mcp-over-json-api.md)

## Context

Portfolixir offers its actions to agents through a companion server in
`mcp-server/`, which speaks the Model Context Protocol (MCP). The companion
could either reach into the application, through the database or the Elixir
contexts, or call the public JSON API like any other client.

Later the protocol changed. Its revision 2026-07-28 drops the opening
handshake and the session that the revision 2025-11-25 has. The operator's
agent runs in a client that the operator does not build, so the operator
cannot decide when that client moves.

## Decision

### 1. The companion calls the public JSON API and nothing else

The companion is a thin TypeScript wrapper around `/api/v1`, which is the one
supported contract for every integration. It never touches the database or the
Elixir contexts. *Why:* the agent then meets the same validation and
authorization as every other client and has no way around them, and there is
no second path to the data to keep in step.

### 2. It runs on its own, with two tokens

The companion can be installed and run without Docker Compose. It sends the
API token with every call to the API. When it serves HTTP, its own clients
must present a second token, and it does not start while that token is
missing, too short or a placeholder.

### 3. It serves two protocol revisions from one definition

The current revision, 2026-07-28, and the older handshake are served side by
side, over stdio and over HTTP, with the same tools, prompts and
instructions. *Why:* a companion that spoke only the new revision would lock
out every client that has not moved. Such a client reads what it read before.

The older handshake stays as long as the MCP SDK that the companion is built
on serves it. Ending it earlier needs a decision of its own, because it locks
clients out. The version check in every sprint names the protocol's newest
revision beside the one the companion serves.

### 4. The companion's own checks come first

Over HTTP the companion checks the host, then the origin, then the token, and
it throttles wrong tokens. This happens in both revisions, before the
request's body is read and before a server object is made for it. *Why:* the
SDK's handler checks none of the three.

### 5. No messages of its own, and lists that hold for five minutes

`GET /mcp` and `DELETE /mcp` answer 405. *Why:* the companion sends no message
of its own, so it has no stream to hold open and no session to end. The older
revision allows this answer.

In the current revision, the lists of tools and prompts say that they hold for
five minutes and for the asking client alone. *Why five minutes:* a list
changes only when the companion is replaced or started under another profile,
and it is too long to fetch twice in one conversation. *Why for one client:*
it stands behind a token.

### 6. What is not adopted

The companion offers tools and prompts and no other part of the protocol. The
newer optional parts are not adopted, and each stays an idea:

- **Long calls as tasks, events, skills and a server card.** The SDK marks
  them as experimental or beta, so their format may still change. Events also
  come close to push delivery to outside endpoints, which gate B3.7 in
  `AGENTS.md` keeps closed.
- **A question to the operator inside a call.** A preview and its apply stay
  two calls until a decision of its own says who confirms.
- **A widget in the agent's own window** (MCP Apps). Nothing more is decided
  about it.

## Consequences

- Whatever the agent needs must first exist as an endpoint of the JSON API.
- After the companion is replaced by another release, a client may use the old
  list of tools for up to five minutes.
- The API contract's manifest gets an entry when the companion moves to a new
  protocol revision, although no endpoint and no tool changes.

## Amendment (2026-12-18): the protocol revisions the companion serves

1. Both revisions are served side by side. See §3.
2. The companion's own checks stay in front. See §4.
3. `GET /mcp` and `DELETE /mcp` answer 405. See §5.
4. A list holds for five minutes, for the asking client alone. See §5.
5. The contract's manifest records the move, and no tool changes. See the
   consequences.
6. The newer optional parts are not adopted. See §6.
7. The older handshake stays as long as the SDK serves it. See §3.
