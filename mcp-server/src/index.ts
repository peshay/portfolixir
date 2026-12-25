#!/usr/bin/env node

import { serveStdio } from "@modelcontextprotocol/server/stdio";

import { createApiClient } from "./api-client.js";
import { apiLinkWarning } from "./api-link.js";
import { keepApiOffProxy } from "./api-proxy.js";
import { mcpHost, mcpTokenWarning, requireMcpPort, requireMcpToken, startHttpServer } from "./http.js";
import { createPortfolixirMcpServer } from "./server.js";
import { profileSwitch, type McpProfile } from "./profiles.js";

const apiBaseUrl = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
const apiToken = process.env.PORTFOLIXIR_API_TOKEN;

if (!apiToken) {
  console.error("PORTFOLIXIR_API_TOKEN is required");
  process.exit(1);
}

// The API calls carry the API token, so they never go through Node's
// environment proxy (K16): with that proxy on and the API host not in
// NO_PROXY, the companion stops naming NO_PROXY.
try {
  keepApiOffProxy(apiBaseUrl);
} catch (error) {
  console.error(error instanceof Error ? error.message : String(error));
  process.exit(1);
}

// A plain-http base beyond this machine carries the API token unencrypted:
// named in one line at start, never refused, never with the token (N-93).
const linkWarning = apiLinkWarning(apiBaseUrl);

if (linkWarning) {
  console.error(linkWarning);
}

// The tool profile (A1, #992), read together with the older read-only switch
// (E25 S7, G26): a value either cannot read, or a pair that contradicts
// itself, stops the companion with the variables named rather than running it
// with writes open.
let profile: McpProfile;

try {
  profile = profileSwitch(
    process.env.PORTFOLIXIR_MCP_PROFILE,
    process.env.PORTFOLIXIR_MCP_READ_ONLY
  );
} catch (error) {
  console.error(error instanceof Error ? error.message : String(error));
  process.exit(1);
}

const client = createApiClient({ baseUrl: apiBaseUrl, token: apiToken });
const transport = process.env.PORTFOLIXIR_MCP_TRANSPORT ?? "stdio";

if (transport === "http") {
  // HTTP mode refuses to start without a sound token (#761, E25 S1 F01): a
  // listener that answers 401 forever is a misconfiguration, and a short or
  // placeholder token is not a credential. The message names the variable.
  // A port that is not a whole number from 1 to 65535 stops it the same way,
  // the variable and its value named (#1043).
  let token: string;
  let port: number;

  try {
    token = requireMcpToken(process.env.PORTFOLIXIR_MCP_TOKEN);
    port = requireMcpPort(process.env.PORTFOLIXIR_MCP_PORT ?? "4001");
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exit(1);
  }

  // A token the floor accepts but that is plainly not random is named in a
  // warning, never refused (H20, #1202, T-17).
  const tokenWarning = mcpTokenWarning(token);

  if (tokenWarning) {
    console.error(tokenWarning);
  }

  // A listener that cannot start stops the companion with the address and
  // the cause named (#1043), never with "listening" and exit 0. An empty or
  // blank host is the loopback default, never every interface (#1137).
  try {
    await startHttpServer({
      client,
      token,
      host: mcpHost(process.env.PORTFOLIXIR_MCP_HOST),
      port,
      extraHosts: (process.env.PORTFOLIXIR_MCP_ALLOWED_HOSTS ?? "").split(","),
      profile
    });
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exit(1);
  }
} else if (transport === "stdio") {
  // Both revisions from one definition (Sprint 42 R1; ADR-0002's amendment
  // of 2026-12-18, point 1): the SDK's entry reads the client's opening, a
  // handshake or the current revision's discover, and pins one server from
  // the factory for the connection. stdout carries the protocol alone, so
  // an error outside a request is named on stderr, by its message.
  serveStdio(() => createPortfolixirMcpServer(client, { profile }), {
    onerror: (error) => console.error(`Portfolixir MCP stdio: ${error.message}`)
  });
} else {
  console.error(`Unsupported PORTFOLIXIR_MCP_TRANSPORT: ${transport}`);
  process.exit(1);
}
