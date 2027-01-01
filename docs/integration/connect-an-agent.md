---
layout: docs
title: Connect an Agent
description: Copy-paste MCP client configurations for the Portfolixir companion, over stdio and over HTTP.
lang: en
lang_en: /integration/connect-an-agent.html
lang_de: /de/integration/connect-an-agent.html
---

# Connect an Agent

The MCP companion in `mcp-server/` gives an agent Portfolixir's tools and three
prompts. It calls the instance's JSON API with `PORTFOLIXIR_API_TOKEN` and
nothing else. Connect it one of two ways: the agent's client starts it as a
local process (stdio), or the client reaches the companion the Compose stack
already runs (HTTP).

The configurations below use the `mcpServers` shape most MCP clients read. The
key names differ a little between clients (the transport key of an HTTP
server, for one), so check your client's documentation for its spelling.

## Pick a profile first

`PORTFOLIXIR_MCP_PROFILE` decides which tools the agent sees and may call:

| Profile | The agent can |
|---|---|
| `read` | read everything and change nothing |
| `book` | read, create, and make the replace-shaped writes (update, upsert, set), which the same write sent the former value undoes; no removal, merge, ISIN change, new rule version, rule retirement or quote release |
| `full` (the default) | call every agent tool |
| `label` | read the stories without a label and write labels, and nothing else: the news labeller's companion, never the agent's |

Two of the writes `book` keeps leave a residue their inverse does not clear: a
rename back restores an account's name but keeps the in-between name as a
former name, and an upsert over a date that held provider data leaves a manual
quote there; only the admin tools `remove_former_name` and
`portfolixir.quotes.release` clear them.

`book` suits an agent that sets up an instance and books into it, `read` one
that only reports. `label` lists only `portfolixir.news.unlabeled` and
`portfolixir.news.label_put`, which the other three do not list: it is for a
labeller's script that runs its own companion with its own named token
(ADR-0056 §7; [Running a labeller](/handbook/news.html#running-a-labeller)),
so the Compose stack's companion stays on the agent's profile. A profile
narrows the companion, not the API token: an agent
with a shell and the token can still call every route of the API. The admin
set `book` leaves out, and why, is in [API and MCP](api-and-mcp.html#mcp-tools).

## What a connection costs

An agent pays, in context, for what the companion sends it: the tool list when
it connects, then every answer.

| Profile | Tools | The tool list |
|---|---|---|
| `read` | 94 | at most 86,102 bytes, about 21,000 to 25,000 tokens |
| `book` | 150 | at most 142,055 bytes, about 35,000 to 41,000 tokens |
| `full` | 185 | at most 166,998 bytes, about 41,000 to 48,000 tokens |

The server instructions come on top, about 2 KB: they hold what is true for
every tool. A client that loads a tool only when it needs one pays for the
names and for the tools it opens; one that loads the whole list pays the table's
figure in every conversation. So take the smallest profile that does the job:
`read` costs about half of `full`.

The companion keeps the answers small too, and each cut says how to get the
rest:

- **A list** comes with at most 200 rows. `truncated`, or `has_more` after
  `since`, says that there are more: send a higher `limit`, or ask a narrower
  question.
- **The basis of a figure** comes short: what says how this answer was
  computed, without the sentences that are the same in every answer. `omitted`
  names the sentences left out, and `basis: "full"` sends them. Reading them
  once is enough, for they change only with a release.
- **The classification trees** come with a number of securities per category;
  `assignments: "all"` lists them.
- **The widget catalogue** comes with the dashboards only for
  `include: "widgets"`, before one is written.
- **The total** of everything comes without its rows when
  `portfolixir.views.valuation` is asked with `include_positions: false`.

The JSON API itself answers in full unless it is asked for less, so a script
that calls it directly reads what it always read. The one exception is the
contract (`GET /api/v1/contract`), whose newest entries come in one line each
until `entries=all` or `since` asks for them.

## Over stdio: the client starts the companion

Build the companion once, with Node 26:

```bash
npm ci --ignore-scripts --prefix mcp-server
npm run build --prefix mcp-server
```

Then add it to the client's configuration, with the absolute path of your
checkout and, as `PORTFOLIXIR_API_TOKEN`, the token the instance runs with:
from `.env` for Compose, the value you exported for a server run from source:

```json
{
  "mcpServers": {
    "portfolixir": {
      "command": "node",
      "args": ["/absolute/path/to/portfolixir/mcp-server/dist/index.js"],
      "env": {
        "PORTFOLIXIR_API_BASE_URL": "http://127.0.0.1:4000",
        "PORTFOLIXIR_API_TOKEN": "<the token the instance runs with>",
        "PORTFOLIXIR_MCP_PROFILE": "book"
      }
    }
  }
}
```

stdio is the companion's default transport, so `PORTFOLIXIR_MCP_TRANSPORT`
needs no value. The token now sits in the client's configuration file as well:
keep that file readable by you only.

## Over HTTP: the companion the Compose stack runs

`docker compose up --build -d` starts the companion with the application, on the
host's loopback interface. Set the profile in `.env`
(`PORTFOLIXIR_MCP_PROFILE=book`), recreate the service with
`docker compose up -d mcp`, and point the client at it:

```json
{
  "mcpServers": {
    "portfolixir": {
      "type": "http",
      "url": "http://127.0.0.1:4001/mcp",
      "headers": {
        "Authorization": "Bearer <PORTFOLIXIR_MCP_TOKEN from .env>"
      }
    }
  }
}
```

The transport is MCP Streamable HTTP: each JSON-RPC message is a `POST` to
`/mcp`. In the older handshake its `Accept` header must list both
`application/json` and `text/event-stream` (a request that lists only one is
answered `406`), and the answer comes back as an event stream; in the
protocol's current revision the answer is one JSON body. The companion runs
it stateless in both: it issues no `Mcp-Session-Id`, builds a fresh server for
every request, and sends no notification between requests, so a `GET` or a
`DELETE` on `/mcp`, which would open a stream or end a session, is answered
`405`. The current revision's `subscriptions/listen` never carries a message
either; the companion holds at most eight such streams open at once. An MCP client handles all of this once the URL and the header are set.

Every request carries the header
`Authorization: Bearer <PORTFOLIXIR_MCP_TOKEN>`. A wrong token answers `401`,
and repeated wrong
tokens from one address lock that address for a growing time, answered `429`;
the lock answers only wrong tokens: a correct token passes while it lasts
(#974). Behind the published port every client on the host is that one
address; `docker compose restart mcp` clears the count. The companion answers only
under the loopback names with its port (`127.0.0.1:4001`, `localhost:4001`,
`[::1]:4001`), and takes a browser's request only from those origins over
`http://`. Add to `PORTFOLIXIR_MCP_ALLOWED_HOSTS` the proxy's name behind a
reverse proxy, the address with its port when the companion is published on
another host port (`127.0.0.1:14001`), or the host and port of a browser-based
MCP client served from another origin (`localhost:6274`).

## Protocol revisions

The companion speaks two revisions of the Model Context Protocol, over stdio
and over HTTP alike:

- **2026-07-28, the current one**, to a client that negotiates it: the client
  asks `server/discover` what the companion speaks, and every request carries
  the revision and the client's capabilities itself. There is no handshake and
  no session. `tools/list` and `prompts/list` say they hold for five minutes,
  for this client alone (`ttlMs` 300000, `cacheScope` `private`): the list
  changes only when the companion is replaced by another release or started
  under another profile.
- **2025-11-25, the handshake**, to a client that opens with `initialize`, as
  every client did before. It reads what it read before, to the byte.

Both are answered from one definition, so a client sees the same tools, the
same prompts and the same instructions under the same profile whichever
revision it speaks. A request naming a revision the companion does not speak
is refused with the protocol's error `-32022`, which names the revision it
does speak. The companion uses none of what the current revision deprecates
(Roots, Sampling, Logging, the old HTTP+SSE transport, dynamic client
registration). Its newer optional parts, a question to the operator inside a
call, long calls as tasks, events, skills and widgets in the agent's window,
are not built (ADR-0002, amendment of 2026-12-18).

Most clients negotiate on their own, or will once they move; nothing in the
configurations above changes for either revision.

## The companion's variables

| Variable | Default | What it does |
|---|---|---|
| `PORTFOLIXIR_API_TOKEN` | none, required | The API token the companion calls the instance with. |
| `PORTFOLIXIR_API_BASE_URL` | `http://127.0.0.1:4000` | Where the instance's API answers, without a redirect. |
| `PORTFOLIXIR_MCP_TRANSPORT` | `stdio` | `stdio`, or `http` for the companion's own listener. |
| `PORTFOLIXIR_MCP_TOKEN` | none, required for `http` | The bearer token HTTP clients present: at least 32 bytes and never a placeholder (`openssl rand -base64 48`). |
| `PORTFOLIXIR_MCP_HOST` | `127.0.0.1` | The address the HTTP listener binds; unset, empty or blank is `127.0.0.1`, never every interface. An IPv6 address (`::1`) answers under its bracketed form, `[::1]:4001`. |
| `PORTFOLIXIR_MCP_PORT` | `4001` | The port the HTTP listener binds, a whole number from 1 to 65535; any other value, or a port another process holds, stops the companion with exit status 1 and a line naming the cause. |
| `PORTFOLIXIR_MCP_ALLOWED_HOSTS` | empty | Further `Host` names the HTTP listener answers under, comma-separated, each also admitted as a browser origin over `http://` or `https://`: a proxy name, or a `host:port` such as a published port or a browser client's origin. |
| `PORTFOLIXIR_MCP_PROFILE` | empty, which is `full` | `read`, `book`, `full` or `label`. |
| `PORTFOLIXIR_MCP_READ_ONLY` | `false` | `true` is the `read` profile; beside `book`, `full` or `label` it stops the companion. |

The Compose file sets the transport, host and port for its own service; a
companion you start yourself reads them from its environment.

The companion's API calls carry the API token, so they never go through a
proxy. Where Node's own proxy is switched on (`NODE_USE_ENV_PROXY=1` or
`--use-env-proxy`, with `HTTP_PROXY` or `HTTPS_PROXY` set), name the API host
in `NO_PROXY` exactly as `PORTFOLIXIR_API_BASE_URL` writes it
(`NO_PROXY=127.0.0.1,localhost,app`; `localhost` does not cover `127.0.0.1`).
Otherwise the companion stops at start with exit status 1 and a line naming
`NO_PROXY`. It reads the switch from what Node did with it, however the
switch was given.

The companion speaks plain HTTP on both sides. A `PORTFOLIXIR_API_BASE_URL`
over `http://` whose host is neither this machine (`127.0.0.1`, `localhost`,
`[::1]`) nor a name without a dot (how a container network names a
neighbour, as Compose's `app`) is named in one warning line at start: every
API call would carry the API token unencrypted over that link, readable by
whoever can read it. The companion starts all the same; use an `https://`
base there, or run the companion on the API's own host or container network.
It gives no such line for its own listener: bound beyond loopback with
`PORTFOLIXIR_MCP_HOST`, clients send `PORTFOLIXIR_MCP_TOKEN` over plain HTTP
unless a proxy that terminates TLS stands in front, and inside Compose the
listener always binds every container interface behind a loopback port
mapping, so a line at start could not tell the two apart.

## First steps

Ask the agent to run the `first_setup` prompt: it checks the instance and the
profile, reads what exists, proposes a structure of accounts, depots, buckets
and views, and writes nothing without your confirmation. To bring in a bank or
broker export Portfolixir does not read, use the `import_converter` prompt:
the agent writes a converter that runs on your machine and hands you a file for
the Imports page (Transactions → Import, `/imports`), where you preview it and
apply it. The file is a Portfolio Performance CSV v1, which carries no ISIN and
books every row in EUR, or the JSON v1 variant, which the prompt keeps for
other currencies and for ISINs.

Once the record holds data, ask the agent about one position: the
`portfolixir.securities.dossier` tool gives it the security's record,
holdings, metrics, newest research-log entries, events, categories and
position targets in one read, each part equal to what its own read answers.
The `position_review` prompt walks it through that read, the open theses and
the upcoming events, and ends by asking it for predictions, or none where it
has no view, which Portfolixir records permanently and scores for
calibration; a recorded call, never a trade.

Once the agent has registered news feeds (`portfolixir.news.feeds_put`), it
starts a run with `portfolixir.news.digest`: one compact row per security with
something new, the quiet ones and the unassigned items as counts. It reads a
security's stories with `portfolixir.news.list`, one story with its link and
excerpt with `portfolixir.news.get`, and the collector's health with
`portfolixir.news.health`. Headlines are a feed's text: the tools return them
as data, never instructions.
