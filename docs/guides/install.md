---
layout: docs
title: Install and open it for the first time
description: Install Portfolixir at home with Docker Compose, log in, and find your way around the first screen.
lang: en
lang_en: /guides/install.html
lang_de: /de/guides/install.html
kind: guide
---

This guide is for you if you want Portfolixir running on your own machine and
have never set it up before. It takes the shortest route: Docker Compose on
one computer, reachable from that computer only. At the end you are logged in
and looking at the empty Overview, ready for your first import.

## What you need

- **A computer with Docker Engine 28.3.3 or newer, with Docker Compose.** On
  an older engine the port mappings that keep Portfolixir on this machine do
  not hold; the [prerequisites](/home-deployment.html#prerequisites) of the
  home deployment guide say why.
- **Git and OpenSSL** on the command line: Git fetches the files, OpenSSL
  makes the passwords.
- **Some time for the first start.** The first build pulls the base images
  and downloads packages from the internet. Behind a proxy, read the
  [prerequisites](/home-deployment.html#prerequisites) first: they show how
  to pass the proxy into the build.

You need no portfolio data yet. Everything you see in this guide comes from
an empty instance.

## Steps

1. **Get the files.** Clone the repository and change into its folder:

   ```bash
   git clone https://github.com/peshay/portfolixir.git
   cd portfolixir
   ```

   Every command below runs in this folder.
2. **Create the settings file.** Portfolixir reads its secrets from a file
   called `.env`. Make it from the example that ships with the files, and
   keep it readable by you only:

   ```bash
   install -m 600 .env.example .env
   ```

   The file holds passwords and tokens. Never commit it and never share it.
3. **Set the passwords in `.env`.** Open `.env` in a text editor and give
   each of these five entries a value of its own. Run the command beside
   each entry and paste what it prints:

   | Entry | Command | What it is for |
   |---|---|---|
   | `SECRET_KEY_BASE` | `openssl rand -base64 48` | signs your login cookie |
   | `POSTGRES_PASSWORD` | `openssl rand -hex 32` | the database password |
   | `PORTFOLIXIR_API_TOKEN` | `openssl rand -base64 48` | the token of the JSON API, which your agent's companion uses |
   | `PORTFOLIXIR_MCP_TOKEN` | `openssl rand -base64 48` | the token an MCP client shows the companion |
   | `PORTFOLIXIR_UI_PASSWORD` | `openssl rand -base64 24` | the password of the web pages |

   The database password uses `-hex` on purpose: it ends up inside a
   connection string, where some characters of the other form would break
   it. If you would rather type a passphrase of your own for
   `PORTFOLIXIR_UI_PASSWORD`, make it at least 12 characters long and put it
   in single quotes, like `PORTFOLIXIR_UI_PASSWORD='my long passphrase'`.
   Without the quotes, Compose reads a dollar sign in it as a variable. Such
   a passphrase may hold no single quote and may not end in a backslash.
   Leave every other entry of `.env` as it is for now.
4. **Start Portfolixir.** Build and start the stack in the background:

   ```bash
   docker compose up --build -d
   ```

   The first start builds the release, sets up the database and starts
   three services: the database, the application and the MCP companion for
   your agent. The command returns once the stack is up. If a secret is
   missing or too short, the stack refuses to start and names it; fix
   that entry in `.env` and run the command again.
5. **Open the address.** In a browser on the same computer, open
   `http://127.0.0.1:4000`. Portfolixir answers on this computer only: other
   machines on your network cannot reach it. The companion for your agent
   listens beside it at `http://127.0.0.1:4001/mcp`; you need that address
   when you [connect your agent](/guides/connect-agent.html).
6. **Log in with the password of the web pages.** The login asks only for a
   password, there is no user name. Type the value of
   `PORTFOLIXIR_UI_PASSWORD` into "Password" and choose "Log in". The two
   letters under the button switch the language between English and German.

   {% include screenshot.html name="guide-install-login" alt="The login of Portfolixir: one password field, the log-in button and the language switch." caption="The login asks for the password from .env, nothing else." %}

   A wrong password is refused with a short note, and after several wrong
   tries the page asks you to wait a few seconds before the next one. A login
   stays valid for 30 days and renews itself each time you load a page.
7. **Look around the first screen.** After the login you land on the
   "Overview", a dashboard. On an empty instance its four cards,
   "Securities", "Cash accounts", "Depots" and "Transactions", all read 0.
   The sidebar on the left holds three groups:

   - "Dashboards": the "Overview" and the other ready-made dashboards, such
     as "Holdings" and "Allocation & targets", and "New dashboard" for one of
     your own.
   - "Discover": "Wealth" with value, performance and allocation,
     "Securities", "News" and "All widgets".
   - "Maintenance": "Transactions", where the import lives,
     "Accounts & depots", "Views", "Classifications" and the
     "Audit journal", which records every change.

   On a phone the sidebar becomes a bar at the foot of the screen:
   "Dashboards", "Securities", "News" and "More", which opens the other
   pages, the "Maintenance" group among them.

   "Log out" sits at the foot of the sidebar. The buttons at the top right
   hide every amount (handy when someone looks over your shoulder), choose
   a light or dark theme, pick an accent colour, and switch the language.

   {% include screenshot.html name="guide-install-first" alt="The empty Overview after the first login: four cards reading 0 and the sidebar with its three groups." caption="The first screen: an empty Overview. The import fills it." %}
{: .doc-steps}

{% include callout.html text="Left empty, `PORTFOLIXIR_UI_PASSWORD` leaves the web pages open to anyone who reaches them, with no login. Keep it set. Changing it later ends every login made with the old password." %}

## If something does not fit

- **The stack does not start.** The application refuses to start with a
  token shorter than 32 bytes, with a value still reading
  `replace-with-…` from the example, or with a database password that is
  empty or short. Read the reason with `docker compose logs app`, correct
  the entry in `.env`, and start again with `docker compose up -d`.
- **The first build fails while downloading.** Your network probably needs
  a proxy. The [prerequisites](/home-deployment.html#prerequisites) show
  how to pass one into the build, also for a proxy that intercepts TLS.
- **The browser cannot reach `http://127.0.0.1:4000`.** Use a browser on
  the same computer: the address is this machine's own. To reach Portfolixir
  from another device, put a reverse proxy in front of it, as
  [Reverse proxy](/home-deployment.html#reverse-proxy) describes, rather
  than opening the port.
- **The login page never appears and the Overview opens at once.**
  `PORTFOLIXIR_UI_PASSWORD` is empty. Set it in `.env` and recreate the
  application with `docker compose up -d`.
- **You want to stop it.** `docker compose down` stops Portfolixir and
  keeps your data in its volumes; `docker compose up -d` starts it again.
  Do not add `-v` unless you mean it: `docker compose down -v` deletes the
  database with every record.
- **You cannot run Docker on this computer.** The README's
  [Run from source](https://github.com/peshay/portfolixir#run-from-source)
  starts Portfolixir with Elixir and a PostgreSQL you run yourself, without
  Compose. It is a development server, not a release; the password and the
  token this guide puts in `.env` are exported in the shell there.

The [home deployment guide](/home-deployment.html) stays the full reference
for everything this guide leaves out: every setting of `.env` in
[Secrets and settings](/home-deployment.html#secrets-and-settings),
[database roles](/home-deployment.html#database-roles-recommended-for-a-new-install)
for a new install, [backup and restore](/home-deployment.html#backup-and-restore)
and the [upgrade](/home-deployment.html#upgrade).

## What comes next

- [Import your first export](/guides/first-import.html) brings your
  bookings from Portfolio Performance in, so the Overview fills up.
- [Connect your agent](/guides/connect-agent.html) uses the two tokens you
  just set to give your agent the same records you see.
- Before you keep real data in Portfolixir, set up
  [backups](/home-deployment.html#backup-and-restore).
