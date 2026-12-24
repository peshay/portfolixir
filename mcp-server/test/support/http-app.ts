import { once } from "node:events";
import { createServer, request as httpRequest, type IncomingHttpHeaders } from "node:http";
import type { AddressInfo } from "node:net";

import type { McpServer } from "@modelcontextprotocol/server";

import { allowedHostsFor, allowedOriginsFor, createHttpApp, mcpGate, type GateStep } from "../../src/http.js";
import type { McpProfile } from "../../src/profiles.js";

/** The bearer token every app here is started with: synthetic. */
export const appToken = "http-app-test-mcp-bearer-5b9e2d7a1c4f8063";

/** An API no request of these tests reaches. */
export const unreachableApi = {
  request: async () => {
    throw new Error("the API is not reached by these requests");
  }
};

export interface HttpAppSetup {
  profile?: McpProfile;
  /** The address the companion is told it is bound to; the app listens on 127.0.0.1 whatever it says. */
  boundHost?: string;
  /** The names the operator adds. */
  extraHosts?: string[];
  /** Makes the server for one request; the companion's own when absent. */
  serverFactory?: () => McpServer;
  /** Rebuilds the gate's steps, for an attack on it. */
  gate?: (steps: GateStep[]) => GateStep[];
}

export interface HttpApp {
  port: number;
  url: URL;
  close(): Promise<void>;
}

/** The companion's HTTP app on a loopback port the OS picks, behind its gate; nothing reaches the API. */
export async function startHttpApp(setup: HttpAppSetup = {}): Promise<HttpApp> {
  const { profile, boundHost = "127.0.0.1", extraHosts = [], serverFactory, gate } = setup;
  const listener = createServer();
  listener.listen(0, "127.0.0.1");
  await once(listener, "listening");
  const { port } = listener.address() as AddressInfo;
  const options = {
    client: unreachableApi,
    token: appToken,
    allowedHosts: allowedHostsFor(boundHost, port, ...extraHosts),
    allowedOrigins: allowedOriginsFor(boundHost, port, ...extraHosts),
    profile,
    serverFactory
  };
  listener.on("request", createHttpApp(options, gate?.(mcpGate(options))));

  return {
    port,
    url: new URL(`http://127.0.0.1:${port}/mcp`),
    close: async () => {
      listener.closeAllConnections();
      listener.close();
      await once(listener, "close");
    }
  };
}

export interface HttpAnswer {
  status: number;
  headers: IncomingHttpHeaders;
  body: string;
}

/** One raw request to the app, so a test can set the Host, which fetch does not let it. */
export function send(
  app: Pick<HttpApp, "port">,
  headers: Record<string, string>,
  body?: string,
  { method = "POST", path = "/mcp" } = {}
): Promise<HttpAnswer> {
  return new Promise((resolve, reject) => {
    const request = httpRequest({ host: "127.0.0.1", port: app.port, path, method, headers }, (response) => {
      let text = "";
      response.setEncoding("utf8");
      response.on("data", (chunk: string) => (text += chunk));
      response.on("end", () => resolve({ status: response.statusCode ?? 0, headers: response.headers, body: text }));
    });
    request.setTimeout(5_000, () => request.destroy(new Error(`${method} ${path}: nothing within 5 s`)));
    request.on("error", reject);
    request.end(body);
  });
}

/** What the protocol asks of every POST, and the token that passes the gate. */
export const jsonHeaders = { "content-type": "application/json", accept: "application/json, text/event-stream" };
export const bearer = `Bearer ${appToken}`;

/** The protocol's current revision, the older one a client's handshake opens, and what a request of the current one carries. */
export const currentRevision = "2026-07-28";
export const handshakeRevision = "2025-11-25";
export const currentMeta = {
  "io.modelcontextprotocol/protocolVersion": currentRevision,
  "io.modelcontextprotocol/clientInfo": { name: "portfolixir-http-app-test", version: "0.0.0" },
  "io.modelcontextprotocol/clientCapabilities": {}
};
