---
layout: docs
title: "ADR-0045: optional built-in authentication for the web UI, and the deployment contract that goes with it"
description: "The web UI is open by default, and one environment variable puts it behind a single operator password. Production listens on loopback unless told otherwise and answers only under its own host names. The documented deployment is a production release without default secrets."
---

# ADR-0045: optional built-in authentication for the web UI, and the deployment contract that goes with it

- **Status:** Accepted on 2026-09-05, amended on 2026-09-06, 2026-09-24,
  2026-10-08 and 2026-10-28
- **Full text as signed:** [the record before it was shortened](https://github.com/peshay/portfolixir/blob/134fee47a/docs/decisions/0045-optional-built-in-authentication.md)
- **Answers:** the PRD's open question OQ-8, whether the app should have a
  login of its own

## Context

The web UI had no login and relied on a trusted network or a reverse proxy. A
login of its own was planned only for the time when the app would store bank
and broker credentials.

A security review found the need earlier. Every write can be made from the
pages, so the API token kept nobody on the same network out. Production
listened on every network interface, and the documented deployment was the
development setup with its public default secrets. No request was checked
against its `Host` header, so a hostile website could read the pages through
the operator's own browser (DNS rebinding).

## Decision

### 1. One password, opt-in, enforced on every browser route and the socket

**One operator password locks the web UI.** It comes from the environment
variable `PORTFOLIXIR_UI_PASSWORD`. There is no user name, no registration and
no recovery. Without the variable the UI stays open. *Why:* an upgrade must
change nothing for an instance that already runs.

**It guards every page, the stored logos and the LiveView socket.** *Why:* the
socket would otherwise be a way around the check on the pages.

**The API accepts only its tokens,** which stay the agent's credential. It
never accepts the password or a login.

**The password and the tokens of the API and the MCP companion are compared in
constant time.** Neither the log nor a cookie holds them.

#### How long a login lasts

**A login lasts 30 days, and use renews it.** `PORTFOLIXIR_SESSION_DAYS` sets
another number. With `0` a login ends when the browser closes, and the server
checks no age. *Why:* a regular user is never asked again.

**The server decides whether a login still holds.** It checks the age at every
request, and in an open page before each event and when the time runs out. Only
a request renews a login, never the socket. *Why:* a signed cookie stays valid
as long as `SECRET_KEY_BASE` is unchanged, whatever expiry the browser was
told.

**A changed password ends every login made under the old one.** The session
carries a fingerprint of the password, made with a key derived from
`SECRET_KEY_BASE`. *Why:* the cookie is signed but not encrypted, and a plain
hash would let its reader test guesses.

**The server keeps no list of sessions.** Logging out drops the cookie in that
browser and closes its open pages, but a copy taken earlier stays valid.
*Why:* a new password or a new `SECRET_KEY_BASE` ends every login, the copies
included.

#### Wrong guesses

Repeated wrong passwords or tokens lock their source address, for longer with
each further failure.

**The UI password stays lock-first:** a locked address is refused even with the
correct password. *Why:* a person chooses the password and nothing enforces its
length, so only the lock limits guessing.

**A token is compared first,** by the API and by the MCP companion, so a
correct token passes while its address is locked. *Why:* in the Compose
deployment all clients of the host share one address, and a forgotten client
with an old token would lock the operator's agent out. A locked guesser who
guesses right is let in, and that price is accepted.

**A token needs at least 32 bytes.** The floor holds where a token is checked
at boot. That is in a release, in the companion's HTTP mode, and in a server
run from source whose tokens have names (ADR-0054). A server run from source
that sets only `PORTFOLIXIR_API_TOKEN` may have a shorter one. So the API
compares first only while every configured token meets the floor, and
otherwise the lock comes first.

**The floor checks the length only,** apart from refusing the placeholders of
the example files. Only a random token makes a right guess infeasible. A token
with few distinct characters is named in a warning at startup and not refused.
*Why:* a refusal would stop instances that work today.

### 2. The deployment contract

**Production listens on loopback only** unless `PHX_BIND_ALL` is set, so other
machines reach it only when the operator has chosen that. Beyond loopback, a
missing or a short password is named in a warning at startup, and the app still
starts.

**The app answers only under its own host names,** which are `PHX_HOST`, the
loopback names and those the operator adds. A request under any other name is
refused before it reaches a route. *Why:* this stops DNS rebinding.

**The session cookie** is `HttpOnly` and `SameSite=Lax`, and `Secure` over
HTTPS. The signing salts of the cookie and of LiveView are derived from
`SECRET_KEY_BASE`. *Why:* a salt written in the source is public.

**Forwarding headers are believed only from a proxy the operator has named.**
The scheme is also believed from loopback. *Why:* a client could otherwise
choose the address its failures are counted under.

**The redirect to HTTPS and HSTS are opt-in,** through `PHX_FORCE_SSL`. *Why:*
an instance on loopback without TLS must keep working.

**The documented deployment is a production configuration.** The development
setup has a Compose file of its own.

- It runs a release build, and every secret is required, with no default.
- The database port is not published, and the other ports are published on
  loopback only.
- The images of the app and of the companion run as a user that is not root.
  Every image is pinned by digest.
- The Compose file hands the password, the session days, the host name and the
  HTTPS setting to the app, so setting one variable switches the login on.

**In Compose it is the port mapping, not the app, that keeps other machines
out.** Inside its container the app has to listen on every interface, so the
other containers of the stack reach it too. The mapping needs Docker Engine
28.3.3 or newer, because older versions could let other machines through. The
app cannot tell a mapped port from an open one, so the warning about a missing
password appears there too.

### 3. What this is not

- **No user model:** no users, roles or rights per portfolio. Only a decision
  against the rule of one operator (NFR-6) would reopen that.
- **No replacement for a reverse proxy's login.** Both can be used together.
- **No change to how agents authenticate** or to the journal's actors
  (ADR-0017).
- **No claim that the app is ready for production.**
- **No permission to store bank and broker credentials.** The login is one of
  three conditions of the PRD's Phase 3, whose own record decides the rest.

## Consequences

- A forgotten password is replaced in the environment, followed by a restart.
- Someone who guesses from the operator's address locks the operator out of the
  login as well. Behind a proxy that is not named, all clients share the
  proxy's address.
- The password has no counterpart in the API or the MCP companion. It is a
  credential for the browser.

## Amendments

- **Amendment, 2026-09-06 (#777): how long a login lasts.** See §1.
- **Amendment, 2026-09-24 (E25 S1, #886): a session is bound to the
  password.** See §1.
- **Amendment, 2026-09-24 (E25 S2, #887): the loopback-only reach,
  qualified.** See §2, the port mapping.
- **Note (2026-10-08, Sprint 20, #974): the bearer tokens compare first.** See
  §1, "Wrong guesses". Whether the login should let a correct password through
  its lock is left open.
- **Correction (2026-10-28, #1202): the floor checks length only.** See §1.
- **Note (2026-10-28): an open page keeps the lifetime too.** See §1.
- **Note (2026-10-31): the claims pinned.** It changed no decision.
