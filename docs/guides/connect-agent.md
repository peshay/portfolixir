---
layout: docs
title: Connect your agent
description: Give your LLM agent Portfolixir's records through the MCP companion, and ask it a first question.
lang: en
lang_en: /guides/connect-agent.html
lang_de: /de/guides/connect-agent.html
kind: guide
---

Portfolixir has two users: you, and the agent you run. This guide is for
you if you use an AI agent in an MCP client and want it to read the same
records you see on the screen. At the end your agent answers a first
question from Portfolixir's own figures, and you know where its changes are
recorded.

## What you need

- **A running Portfolixir with its `.env`**, as
  [Install and open it for the first time](/guides/install.html) sets it up.
  The two tokens this guide needs are already in that file.
- **An MCP client**: the app your agent runs in. It must either start a
  local MCP server itself or reach one over HTTP. Most clients read the
  configuration shape the [reference page](/integration/connect-an-agent.html)
  shows; the key names differ a little between clients, so keep your
  client's documentation at hand.
- **Node 26**, only if your client starts the companion itself (step 3,
  second way).
- **Some records**, ideally. An empty instance works too, but a first
  question about your portfolio needs an
  [import](/guides/first-import.html) first.

## Steps

1. **Find the two tokens in `.env`.** No screen in Portfolixir creates or
   shows a token: the API and the companion read them from the environment,
   which Docker Compose fills from `.env`. You set both when you installed:

   - `PORTFOLIXIR_API_TOKEN` is the token of the JSON API. The companion
     calls Portfolixir with it, and with nothing else.
   - `PORTFOLIXIR_MCP_TOKEN` is the token an MCP client shows the companion
     when it connects over HTTP.

   Treat both like passwords. They give full access to your records, so do
   not paste them into a chat with the agent; put them only into the
   client's configuration.
2. **Pick a profile.** The profile decides which tools the agent sees and
   may call. Set it as `PORTFOLIXIR_MCP_PROFILE`:

   - `read`: the agent reads everything and changes nothing. A good start.
   - `book`: it also creates records and makes changes that the same call
     with the former value undoes; it cannot delete or merge. Some changes
     leave something behind: an account renamed back keeps the in-between
     name as a former name, and a quote written over a provider's stays a
     manual one.
   - `full`, the default when the entry is empty: every agent tool.
   - `label` is for a news labeller's own companion, never for your agent.

   The table under [Pick a profile first](/integration/connect-an-agent.html#pick-a-profile-first)
   says exactly what each profile allows.
3. **Connect the client to the companion**, one of two ways.

   - **Over HTTP, to the companion Compose already runs.** It listens at
     `http://127.0.0.1:4001/mcp` on this computer. Put the profile into
     `.env`, for example `PORTFOLIXIR_MCP_PROFILE=read`, and recreate the
     companion so it reads the change:

     ```bash
     docker compose up -d mcp
     ```

     In your client, add a server with that address and the header
     `Authorization` with the value `Bearer` followed by a space and your
     `PORTFOLIXIR_MCP_TOKEN`. The block to copy is under
     [Over HTTP](/integration/connect-an-agent.html#over-http-the-companion-the-compose-stack-runs).
   - **Over stdio, started by the client.** Build the companion once, from
     the folder you installed in:

     ```bash
     npm ci --ignore-scripts --prefix mcp-server
     npm run build --prefix mcp-server
     ```

     In your client, add a server whose command is `node` with the absolute
     path of `mcp-server/dist/index.js` in your folder, and give it three
     environment entries: `PORTFOLIXIR_API_BASE_URL` with
     `http://127.0.0.1:4000`, `PORTFOLIXIR_API_TOKEN` with the API token
     (not the MCP token), and `PORTFOLIXIR_MCP_PROFILE`. The block to copy
     is under [Over stdio](/integration/connect-an-agent.html#over-stdio-the-client-starts-the-companion).
     The token now sits in the client's configuration file as well; keep
     that file readable by you only.
4. **Restart the client and look at what it offers.** The client lists
   Portfolixir's tools, each named `portfolixir.` and then what it reads or
   writes, for example `portfolixir.holdings.list`. Under `read` it lists
   only the tools that change nothing. It also lists three prompts, ready
   made conversations the companion offers: `first_setup`,
   `import_converter` and `position_review`.
5. **Ask a first question.** On an empty instance, ask the agent to run the
   `first_setup` prompt. It checks the instance and the profile, reads what
   exists, proposes cash accounts, depots, buckets and views, explains how
   your data gets in, and writes nothing without your confirmation. Once
   your bookings are in, ask something you can check on the screen, for
   example *What is my portfolio worth today, and how much of it is cash?*
   The agent reads the valuation (`portfolixir.portfolios.valuation`): the
   total in your base currency, the cash balances and the cash quote, with
   the positions it could not price flagged rather than guessed. Amounts
   arrive as decimal strings, so no cent gets lost on the way. Compare its
   answer with the cards on the "Overview".

   {% include screenshot.html name="dashboard" alt="The Overview of the demo instance with its value card, key figures and lists." caption="The Overview of the synthetic demo instance. Your agent's valuation read answers from the same records." width="1440" height="2160" %}
6. **Ask about the drift, if you have targets.** If you followed
   [Set targets and read the drift](/guides/targets.html), ask *How far is
   my portfolio from the targets of my tree?* The agent reads the allocation
   (`portfolixir.portfolios.allocation`): per category the actual weight,
   the target, the drift and the indicative quantity per position, together
   with the basis they are computed on. These are the figures of the
   dashboard "Allocation & targets". Like there, the quantities are arithmetic, never
   an order: the agent prepares, you decide.
7. **See what the agent changed.** With `book` or `full`, every write the
   agent makes lands in the "Audit journal", which you open in the sidebar
   under "Maintenance". Compose names the companion's token `mcp`, so each
   of its changes carries that name and can be told apart from yours.
{: .doc-steps}

{% include callout.html text="A profile narrows the companion, not the token: an agent that has a shell and `PORTFOLIXIR_API_TOKEN` can still call every route of the API. Portfolixir itself calls no external language model; your agent runs outside it and reaches it only through the companion and the API." %}

## If something does not fit

- **The client gets 401.** The token is wrong. Over HTTP the client sends
  `PORTFOLIXIR_MCP_TOKEN`, not the API token; over stdio the configuration
  holds `PORTFOLIXIR_API_TOKEN`.
- **The client gets 429.** Several wrong tokens from this computer locked
  it for a while, longer with each further try. Fix the token, then clear
  the count with `docker compose restart mcp`. The lock answers only wrong
  tokens: a correct one passes while it lasts.
- **The companion stops right after it starts.** It refuses a token shorter
  than 32 bytes or one still reading like the example; it also stops when
  its port is taken, or when Node's own proxy is on and the API host is
  missing from `NO_PROXY`. The line it prints names the cause.
- **A client from another address or name is refused.** The companion
  answers only under `127.0.0.1:4001`, `localhost:4001` and `[::1]:4001`.
  Add the further name to `PORTFOLIXIR_MCP_ALLOWED_HOSTS`, as
  [the companion's variables](/integration/connect-an-agent.html#the-companions-variables)
  describe.
- **The agent cannot write.** The profile is `read`. Change it, then
  recreate the companion (`docker compose up -d mcp`) or, over stdio,
  restart the client.
- **The stdio companion reaches no API.** `PORTFOLIXIR_API_BASE_URL` must
  name the address where the API answers without a redirect; with the
  Compose setup that is `http://127.0.0.1:4000`.

The [reference page](/integration/connect-an-agent.html) holds every
configuration block and every variable, and its
[First steps](/integration/connect-an-agent.html#first-steps) say what the
other prompts do. The [API and MCP](/integration/api-and-mcp.html) reference
lists every endpoint and tool.

## What comes next

- [Import your first export](/guides/first-import.html), if the agent has
  nothing to read yet, or ask it to run `import_converter` for a bank or
  broker export Portfolixir does not read: it writes a converter that runs
  on your machine and hands you a file for the import page.
- [Set targets and read the drift](/guides/targets.html), so the agent can
  tell you how far the portfolio is from your mix.
- The `position_review` prompt walks the agent through one security and
  ends by asking for predictions, which Portfolixir records and later
  scores. A recorded call, never a trade.
