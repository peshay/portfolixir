// Calls the MCP companion's plan tools over stdio and holds each answer
// against the JSON API's for the same view and tree (Sprint 37 UAT).
//
//   UAT_TOKEN=<local token> node mcp-compare.mjs <base url> <mcp-server dir> <tree id> <view id> [out.json]
//
// Run it with the companion built (`npm ci && npm run build` in mcp-server).
import { spawn } from "node:child_process";
import path from "node:path";
import fs from "node:fs";
import readline from "node:readline";
const [base, dir, tree, view, out] = process.argv.slice(2);
const token = process.env.UAT_TOKEN;

// JSON-RPC over the companion's stdio, one message per line.
const env = { ...process.env, PORTFOLIXIR_API_BASE_URL: base, PORTFOLIXIR_API_TOKEN: token };
for (const k of Object.keys(env)) if (/^(https?|no|all)_proxy$/i.test(k) || k === "NODE_USE_ENV_PROXY") delete env[k];
const child = spawn(process.execPath, [path.join(path.resolve(dir), "dist/index.js")], { env, stdio: ["pipe", "pipe", "inherit"] });
const waiting = new Map();
readline.createInterface({ input: child.stdout }).on("line", (line) => {
  const msg = JSON.parse(line);
  if (msg.id !== undefined && waiting.has(msg.id)) { waiting.get(msg.id)(msg); waiting.delete(msg.id); }
});
let next = 1;
const rpc = (method, params) => new Promise((resolve) => {
  const id = next++;
  waiting.set(id, resolve);
  child.stdin.write(JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n");
});
const init = await rpc("initialize", { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "uat-sprint37", version: "0" } });
child.stdin.write(JSON.stringify({ jsonrpc: "2.0", method: "notifications/initialized" }) + "\n");
const tools = (await rpc("tools/list", {})).result.tools;
const client = {
  callTool: async (params) => { const r = await rpc("tools/call", params); return r.result || { isError: true, content: [{ type: "text", text: JSON.stringify(r.error) }] }; },
  close: async () => child.kill()
};
const api = async (p) => (await (await fetch(`${base}/api/v1${p}`, { headers: { Authorization: `Bearer ${token}` } })).json());
const P = 1, T = Number(tree), V = Number(view);
const pairs = [
  ["portfolixir.portfolios.allocation", { portfolio_id: P, classification_id: T, view: V }, `/portfolios/${P}/allocation?classification_id=${T}&view=${V}`],
  ["portfolixir.targets.list", { portfolio_id: P, classification_id: T, view: V }, `/portfolios/${P}/targets?classification_id=${T}&view=${V}`],
  ["portfolixir.targets.list_positions", { portfolio_id: P, classification_id: T, view: V }, `/portfolios/${P}/position_targets?classification_id=${T}&view=${V}`],
  ["portfolixir.plans.list", { portfolio_id: P, classification_id: T }, `/portfolios/${P}/plans?classification_id=${T}`],
  ["portfolixir.portfolios.cash_target", { portfolio_id: P, view: V }, `/portfolios/${P}/cash_target?view=${V}`]
];
const sort = (x) => Array.isArray(x) ? x.map(sort) : (x && typeof x === "object" ? Object.fromEntries(Object.keys(x).sort().map((k) => [k, sort(x[k])])) : x);
const result = {};
for (const [name, args, p] of pairs) {
  const tool = tools.find((t) => t.name === name);
  const answer = await client.callTool({ name, arguments: args });
  const textPart = (answer.content || []).find((c) => c.type === "text");
  let got = answer.structuredContent;
  if (!got && textPart) { try { got = JSON.parse(textPart.text); } catch (_) { got = textPart.text; } }
  const want = await api(p);
  const a = JSON.stringify(sort(got)), b = JSON.stringify(sort(want)), c = JSON.stringify(sort(want.data));
  result[name] = { found: !!tool, isError: !!answer.isError, equal_to_api: a === b || a === c, mcp: got, api: want,
    schema_props: tool && Object.keys((tool.inputSchema || {}).properties || {}), description: tool && tool.description };
  console.log(name, "isError", !!answer.isError, "equal", result[name].equal_to_api);
}
if (out) fs.writeFileSync(out, JSON.stringify(result, null, 2));
await client.close();
