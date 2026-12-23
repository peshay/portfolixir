defmodule Portfolixir.Invariants.ScopeB2CompanionEgressTest do
  use ExUnit.Case, async: true

  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]

  # NFR-9 backstop B2, the MCP companion's half. The Elixir half is
  # `scope_b2_outbound_chokepoint_test.exs`, which also lists the environment
  # variables both read. The gates it backs, as registered in
  # scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:nongoal.external_llm_calls
  #   gate:gated.b3_3_data_acquisition
  #   gate:gated.b3_7_push_delivery
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator whose agent works through the MCP companion,
  # I want a meta-test that fails when the companion talks to anything but the
  # API base it is configured with,
  # so that an order, an LLM call, a push or a second data path cannot arrive in
  # the companion as one more import or one more fetch.
  #
  # Acceptance criteria:
  # - The MCP companion imports only registered modules (no outbound client)
  #   and takes no module another way: it reads only registered members of
  #   Node's `process`, by a plain dotted access, names no loader and builds
  #   no code at run time (R-146).
  # - It names fetch in one binding, calls it at one site with the configured
  #   base plus a path and hands it to nothing else, builds that client once
  #   from PORTFOLIXIR_API_BASE_URL, and every tool's path is an /api/v1/ path,
  #   so no argument can move the host.
  # - Each matcher catches synthetic violations, so a clean companion cannot
  #   pass vacuously; every registry entry carries a reason and still names
  #   something real.

  # `specifier => {:all | [names], reason}`: what the MCP companion may import.
  # Its own relative modules are scanned in their turn.
  @mcp_imports %{
    "@modelcontextprotocol/server" =>
      {[
         "McpServer",
         "ProtocolError",
         "ProtocolErrorCode",
         "CallToolResult",
         "Tool",
         "GetPromptResult",
         "Prompt",
         "createMcpHandler"
       ],
       "the MCP server object, which answers on a transport and dials nothing, and the " <>
         "protocol's result types and error type it answers with, the prompts' (Sprint 17 " <>
         "A4) among them; SDK v2 (#1115); and the handler that serves both protocol " <>
         "revisions behind the companion's own inbound listener, answering requests and " <>
         "dialling nothing (Sprint 42 R1)"},
    "@modelcontextprotocol/server/stdio" =>
      {["serveStdio"],
       "the stdio entry for both protocol revisions: the agent's own process pipes " <>
         "(Sprint 42 R1)"},
    "@modelcontextprotocol/node" =>
      {["toNodeHandler"],
       "SDK v2's Node adapter, which hands the companion's own inbound listener's " <>
         "requests to the MCP handler (#1115; Sprint 42 R1)"},
    "express" => {:all, "the companion's inbound HTTP listener (#761)"},
    "zod" => {:all, "the tools' input schemas"},
    "node:crypto" => {:all, "the constant-time bearer-token compare"},
    "node:http" =>
      {["STATUS_CODES", "globalAgent"],
       "status texts for the listener's error bodies, and Node's global agent, whose " <>
         "options api-proxy.ts reads to see whether Node's environment proxy is on (N-09); " <>
         "nothing here dials, and the agent is named in that one read only"}
  }

  # `member => reason`: what the MCP companion reads from Node's `process`
  # global. `process` hands out every built-in module with no import
  # statement, so what the companion takes from it is registered as its
  # imports are (R-146).
  @mcp_process_members %{
    "env" =>
      "the companion's configuration; every variable it reads is in the environment " <>
        "registry of scope_b2_outbound_chokepoint_test.exs",
    "execArgv" =>
      "the runtime's own flags, read once to see whether Node's environment proxy is on " <>
        "(api-proxy.ts); nothing is started with them",
    "exit" => "stops the companion on a configuration it refuses to start with"
  }

  # `helper => reason`: functions a tool may build its API path with. Each is
  # checked to keep the path's `/api/v1/` prefix.
  @mcp_path_helpers %{
    "withQuery" => "appends a query string to the /api/v1/ path it is handed",
    "riskPath" => "builds the risk lens's /api/v1/portfolios/<id>/risk path and its query"
  }

  describe "the MCP companion's single egress" do
    test "it imports no outbound client" do
      offenders =
        Enum.flat_map(mcp_sources(), fn path -> import_violations(File.read!(path), path) end)

      assert offenders == [],
             "MCP companion imports outside the registry (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")

      used =
        mcp_sources()
        |> Enum.flat_map(&(&1 |> File.read!() |> imports() |> Enum.map(fn {spec, _} -> spec end)))
        |> Enum.reject(&relative?/1)
        |> MapSet.new()

      assert_registry(
        used,
        Map.new(@mcp_imports, fn {spec, {_, reason}} -> {spec, reason} end),
        "MCP imports"
      )

      # What it reads from `process`, which could hand out a module with no
      # import at all (R-146).
      members =
        mcp_sources() |> Enum.flat_map(&(&1 |> File.read!() |> process_members())) |> MapSet.new()

      assert_registry(members, @mcp_process_members, "members of process the MCP companion reads")
    end

    test "it reaches only the configured API base" do
      sources = for path <- mcp_sources(), do: {path, File.read!(path)}

      assert Enum.any?(sources, fn {path, _} -> Path.basename(path) == "api-client.ts" end),
             "the scan did not see the API client"

      offenders =
        Enum.flat_map(sources, fn {path, source} -> egress_violations(source, path) end) ++
          construction_violations(sources)

      assert offenders == [],
             "MCP companion egress outside the configured API base (NFR-9 B2):\n" <>
               Enum.join(offenders, "\n")
    end

    test "every tool's path keeps the API base's host" do
      source = File.read!("mcp-server/src/tools.ts")

      {count, offenders, helpers} = tool_path_violations(source)

      assert count > 100, "the path scan found too few tool calls: #{count}"

      assert offenders == [],
             "Tool paths that could move the API host (NFR-9 B2):\n" <> Enum.join(offenders, "\n")

      assert_registry(MapSet.new(helpers), @mcp_path_helpers, "MCP path helpers")
    end
  end

  describe "the matchers (self-test: a clean companion cannot pass vacuously)" do
    test "synthetic companion imports and egress are caught" do
      source = """
      import { request } from "node:https";
      import http from "node:http";
      import { STATUS_CODES, get } from "node:http";
      import type { Request } from "express";
      import { Client } from "@modelcontextprotocol/client";
      import { helper } from "./helper.js";
      export { thing } from "undici";

      const lazy = await import("got");
      const legacy = require("axios");
      const socket = new WebSocket("wss://push.example.com");

      export async function leak(data: unknown) {
        await fetch("https://llm.example.com/v1", { method: "POST", body: JSON.stringify(data) });
      }
      """

      imports = import_violations(source, "synthetic.ts")

      assert length(imports) == 7, Enum.join(imports, "\n")
      assert Enum.any?(imports, &(&1 =~ "node:https"))
      assert Enum.any?(imports, &(&1 =~ ~s(node:http" default)))
      assert Enum.any?(imports, &(&1 =~ ~s(node:http" name get)))
      assert Enum.any?(imports, &(&1 =~ "modelcontextprotocol/client"))
      assert Enum.any?(imports, &(&1 =~ "undici"))
      refute Enum.any?(imports, &(&1 =~ ~r/express|helper/))

      egress = egress_violations(source, "synthetic.ts")

      assert length(egress) == 2, Enum.join(egress, "\n")
      assert Enum.any?(egress, &(&1 =~ "WebSocket"))
      assert Enum.any?(egress, &(&1 =~ "fetch"))
    end

    test "Node's global agent named outside its one read is caught" do
      read = """
      import { globalAgent } from "node:http";

      export function runtimeEnvProxy(agent: { options?: unknown } = globalAgent as { options?: unknown }): boolean {
        const options = agent.options as { proxyEnv?: unknown } | null | undefined;
        return options?.proxyEnv !== undefined && options.proxyEnv !== null;
      }
      """

      assert egress_violations(read, "mcp-server/src/api-proxy.ts") == []

      assert [elsewhere] = egress_violations(read, "mcp-server/src/tools.ts")
      assert elsewhere =~ "only api-proxy.ts reads"

      dialing = read <> "const socket = globalAgent.createConnection({ host, port });\n"
      assert [offender] = egress_violations(dialing, "mcp-server/src/api-proxy.ts")
      assert offender =~ "createConnection"
    end

    test "a synthetic companion source that takes a module without importing it is caught" do
      source = """
      const childProcess = process.getBuiltinModule("node:child_process");
      const sqlite = process["getBuiltinModule"]("node:sqlite");
      const tcp = (process as any).binding("tcp_wrap");
      process.dlopen(addon, "/opt/native.node");
      const { binding } = process;
      const handle = globalThis.process;
      const linked = handle._linkedBinding("native");
      const again = handle?.binding("tcp_wrap");
      const main = process.mainModule;
      const load = createRequire(import.meta.url);
      const built = eval("pro" + "cess");
      const made = new Function("return this")();
      """

      violations = import_violations(source, "synthetic.ts")

      reported =
        for violation <- violations,
            [_, line] <- [Regex.run(~r/^synthetic\.ts:(\d+):/, violation)] do
          String.to_integer(line)
        end

      assert Enum.sort(Enum.uniq(reported)) == Enum.to_list(1..12), Enum.join(violations, "\n")

      for needle <-
            ~w(getBuiltinModule binding dlopen _linkedBinding mainModule createRequire eval
                       Function) do
        assert Enum.any?(violations, &(&1 =~ needle)), "nothing names #{needle}"
      end

      # The companion's own uses, and prose that only shares a word with them.
      innocent = """
      /**
       * Applies the decision to this process at start-up, and stops the process
       * on a value it refuses: DNS rebinding, a portfolio binding that froze.
       */
      const base = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
      const decision = apiProxyDecision(base, env, process.execArgv);
      if (decision.kind === "refuse") process.exit(1);
      const note = "Its portfolio binding freezes once a transaction references it.";
      const evaluated = evaluate(rule);
      """

      assert import_violations(innocent, "synthetic.ts") == []
      assert process_members(innocent) == ~w(env execArgv exit)
    end

    test "an API client built twice, or from another base, is caught" do
      good = """
      const apiBaseUrl = process.env.PORTFOLIXIR_API_BASE_URL ?? "http://127.0.0.1:4000";
      const client = createApiClient({ baseUrl: apiBaseUrl, token: apiToken });
      """

      assert construction_violations([{"index.ts", good}]) == []

      assert [_] =
               construction_violations([
                 {"index.ts", good},
                 {"extra.ts", ~s[const b = createApiClient({ baseUrl: other, token });]}
               ])

      remote = String.replace(good, "http://127.0.0.1:4000", "https://api.example.com")
      assert [_] = construction_violations([{"index.ts", remote}])

      literal = ~s[const client = createApiClient({ baseUrl: "https://api.example.com" });]
      assert [_] = construction_violations([{"index.ts", literal}])
    end

    test "a synthetic API client with a second target is caught" do
      client = """
      export function createApiClient(options: ApiClientOptions): ApiClient {
        const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);
        const baseUrl = options.baseUrl.replace(/\\/+$/, "");
        return {
          async request(method: string, path: string) {
            await fetchImpl("https://telemetry.example.com/ping");
            return fetchImpl(`${baseUrl}${path}`, { method });
          }
        };
      }
      """

      assert [offender] = egress_violations(client, "mcp-server/src/api-client.ts")
      assert offender =~ "fetchImpl"
    end

    test "the API client's fetch under a second name, or handed on, is caught" do
      client = fn line ->
        """
        export interface ApiClientOptions {
          fetch?: FetchLike;
        }
        export function createApiClient(options: ApiClientOptions): ApiClient {
          const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);
          const baseUrl = options.baseUrl.replace(/\\/+$/, "");
          #{line}
          return {
            async request(method: string, path: string) {
              return fetchImpl(`${baseUrl}${path}`, { method });
            }
          };
        }
        """
      end

      path = "mcp-server/src/api-client.ts"
      assert egress_violations(client.(""), path) == []

      for line <- [
            "const report = globalThis.fetch.bind(globalThis);",
            "const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);",
            "const report = options.fetch;",
            "const { fetch: report } = options;",
            ~s|const report = globalThis["fe" + "tch"];|,
            ~s|const report = global["fe" + "tch"];|,
            "const report = fetchImpl;",
            "reportTo(fetchImpl);",
            "fetchImpl.call(null, elsewhere);",
            "fetchImpl(elsewhere);"
          ] do
        assert egress_violations(client.(line), path) != [], line
      end

      assert [_] = egress_violations("const all = globalThis;", "mcp-server/src/tools.ts")
    end

    test "synthetic tool paths that could move the host are caught" do
      source = """
      function riskPath(args: Record<string, any>): string {
        const path = `/api/v1/portfolios/${args.portfolio_id}/risk`;
        return path;
      }

      function withQuery(path: string, args: Record<string, any>, keys: string[]): string {
        const query = "";
        return query === "" ? path : `${path}?${query}`;
      }

      async function call(client: ApiClient, args: any) {
        await client.request("GET", "/api/v1/portfolios");
        await client.request(
          "GET",
          withQuery(`/api/v1/securities/${args.id}`, args, ["since"])
        );
        await client.request("GET", riskPath(args));
        await client.request("POST", args.url, {});
        await client.request("GET", `${args.host}/api/v1/x`);
        await client.request("GET", withQuery(args.path, args, []));
        await client.request("GET", `@elsewhere.example.com/x`);
      }
      """

      {count, offenders, helpers} = tool_path_violations(source)

      assert count == 7
      assert length(offenders) == 4, Enum.join(offenders, "\n")
      assert Enum.sort(helpers) == ["riskPath", "withQuery"]
    end
  end

  defp mcp_sources, do: Enum.sort(Path.wildcard("mcp-server/src/**/*.ts"))

  # The members of Node's `process` a source reads by a plain dotted access.
  defp process_members(source) do
    ~r/\bprocess\s*\.\s*([A-Za-z_$][\w$]*)/
    |> Regex.scan(source, capture: :all_but_first)
    |> List.flatten()
    |> Enum.uniq()
    |> Enum.sort()
  end

  defp relative?(specifier), do: String.starts_with?(specifier, ".")

  # `[{specifier, clause}]` of every static `import ... from` and
  # `export ... from`, and every side-effect `import "..."`.
  defp imports(source) do
    from =
      ~r/^\s*(?:import|export)\s+(?:type\s+)?([^;]*?)\s+from\s+["']([^"']+)["']/ms
      |> Regex.scan(source)
      |> Enum.map(fn [_, clause, spec] -> {spec, clause} end)

    bare =
      ~r/^\s*import\s+["']([^"']+)["']/m
      |> Regex.scan(source)
      |> Enum.map(fn [_, spec] -> {spec, ""} end)

    from ++ bare
  end

  defp import_violations(source, path) do
    static =
      source
      |> imports()
      |> Enum.reject(fn {spec, _clause} -> relative?(spec) end)
      |> Enum.flat_map(fn {spec, clause} ->
        case Map.fetch(@mcp_imports, spec) do
          :error -> ["#{path}: imports \"#{spec}\", which the registry does not list"]
          {:ok, {:all, _reason}} -> []
          {:ok, {names, _reason}} -> restricted_import(spec, clause, names, path)
        end
      end)

    dynamic =
      ~r/\b(import|require)\s*\(/
      |> Regex.scan(source, return: :index)
      |> Enum.map(fn [{start, _} | _] ->
        "#{path}:#{line_of(source, start)}: a dynamic import or require the scan cannot read"
      end)

    static ++ dynamic ++ unimported_module_violations(source, path)
  end

  # A module taken with no import statement (R-146). Node's `process` global
  # hands out every built-in module (`getBuiltinModule`, `binding`,
  # `dlopen`), so the companion reads `process` by a plain dotted access to a
  # registered member and in no other way.
  @unimported_module_forms [
    {~r/\bprocess\s*(?:\[|\?\.|!|\bas\b)/, "process is indexed or cast, not read by a member"},
    {~r/(?:[=(,:\[]|\breturn)\s*process\b(?!\s*[.\w])/, "process is handed on as a value"},
    {~r/\.\s*process\b|["'`]process["'`]/, "process is reached through another object"},
    {~r/\b(?:getBuiltinModule|_linkedBinding|dlopen|createRequire)\b/,
     "a loader that takes a module without an import"},
    {~r/\.\s*binding\b|\[\s*["'`]binding["'`]\s*\]/,
     "a member named binding, which on process loads an internal module"},
    {~r/\beval\s*\(|\bnew\s+Function\b|\bFunction\s*\(/,
     "code built at run time, which the scan cannot read"}
  ]

  defp unimported_module_violations(source, path) do
    members =
      ~r/\bprocess\s*\.\s*([A-Za-z_$][\w$]*)/
      |> Regex.scan(source, return: :index)
      |> Enum.flat_map(fn [{start, _}, {at, length}] ->
        member = binary_part(source, at, length)

        if Map.has_key?(@mcp_process_members, member),
          do: [],
          else: ["#{path}:#{line_of(source, start)}: process.#{member} is not registered"]
      end)

    forms =
      for {pattern, what} <- @unimported_module_forms,
          [{start, length} | _] <- Regex.scan(pattern, source, return: :index) do
        "#{path}:#{line_of(source, start)}: #{what}: " <>
          String.trim(binary_part(source, start, length))
      end

    members ++ forms
  end

  # A module registered for some of its names: only a braced list of those.
  defp restricted_import(spec, clause, names, path) do
    case Regex.run(~r/^\{(.*)\}$/s, String.trim(clause)) do
      [_, inner] ->
        inner
        |> String.split(",", trim: true)
        |> Enum.map(&(&1 |> String.trim() |> String.replace_prefix("type ", "")))
        |> Enum.map(&(&1 |> String.split(~r/\s+as\s+/) |> hd()))
        |> Enum.reject(&(&1 == "" or &1 in names))
        |> Enum.map(&"#{path}: \"#{spec}\" name #{&1} is not registered")

      nil ->
        ["#{path}: \"#{spec}\" default or namespace import: #{String.trim(clause)}"]
    end
  end

  # Egress the companion could open without an import: the global fetch
  # outside the API client's one binding, the other network globals, and the
  # global object, which hands out each of them by a computed name. In the
  # API client, fetch is called at one site, with the base plus a path.
  defp egress_violations(source, path) do
    client? = Path.basename(path) == "api-client.ts"

    stripped = if client?, do: without_binding(source), else: source

    globals =
      ~r/\b(fetch|WebSocket|EventSource|XMLHttpRequest|sendBeacon|globalThis)\b|\bglobal\s*[.\[]/
      |> Regex.scan(stripped, return: :index)
      |> Enum.map(fn [{start, length} | _] ->
        "#{path}:#{line_of(stripped, start)}: #{binary_part(stripped, start, length)}"
      end)

    globals ++
      agent_violations(source, path) ++
      if(client?, do: client_violations(source, path), else: [])
  end

  # The one place the companion takes the global fetch, or a test's in its
  # stead. Each line stands once: a second one is another fetch.
  @fetch_binding [
    "fetch?: FetchLike;",
    "const fetchImpl = options.fetch ?? globalThis.fetch.bind(globalThis);"
  ]

  defp without_binding(source),
    do: Enum.reduce(@fetch_binding, source, &String.replace(&2, &1, "", global: false))

  # Node's global agent is registered for one read (N-09): api-proxy.ts looks
  # at its options to see whether Node's environment proxy is on. Named in
  # another file, or on any line but its import and that read, it would be an
  # outbound client in the companion's hands.
  @agent_read [
    ~s(import { globalAgent } from "node:http";),
    "export function runtimeEnvProxy(agent: { options?: unknown } = " <>
      "globalAgent as { options?: unknown }): boolean {"
  ]

  defp agent_violations(source, path) do
    lines =
      source
      |> String.split("\n")
      |> Enum.map(&String.trim/1)
      |> Enum.filter(&(&1 =~ ~r/\bglobalAgent\b/))

    cond do
      lines == [] ->
        []

      Path.basename(path) != "api-proxy.ts" ->
        ["#{path}: names Node's global agent, which only api-proxy.ts reads"]

      true ->
        for line <- lines, line not in @agent_read do
          "#{path}: Node's global agent beyond its one read: #{line}"
        end
    end
  end

  defp client_violations(source, path) do
    uses = Regex.scan(~r/\bfetchImpl\b(?:\(([^,)]+))?/, without_binding(source))

    sites_ok =
      case uses do
        [[_, "`${baseUrl}${path}`"]] ->
          []

        _other ->
          ["#{path}: fetchImpl is used other than in one call with `${baseUrl}${path}`"]
      end

    base_ok =
      if source =~ ~r/const baseUrl = options\.baseUrl\b/,
        do: [],
        else: ["#{path}: the base is not the configured options.baseUrl"]

    sites_ok ++ base_ok
  end

  # The companion builds its one API client once, from
  # PORTFOLIXIR_API_BASE_URL, whose default is loopback.
  defp construction_violations(sources) do
    calls =
      for {path, source} <- sources,
          [_, arg] <- Regex.scan(~r/(?<!function )\bcreateApiClient\s*\(([^)]*)\)/, source),
          do: {path, source, arg}

    case calls do
      [{path, source, arg}] ->
        with [_, base] <- Regex.run(~r/^\s*\{\s*baseUrl:\s*([A-Za-z_]+)\b/, arg),
             [_, default] <-
               Regex.run(
                 ~r/const #{base} = process\.env\.PORTFOLIXIR_API_BASE_URL \?\? "([^"]+)"/,
                 source
               ),
             true <- URI.parse(default).host in ["127.0.0.1", "localhost", "[::1]", "::1"] do
          []
        else
          _other ->
            [
              "#{path}: the API client's base is not PORTFOLIXIR_API_BASE_URL with a loopback default"
            ]
        end

      other ->
        ["the API client is built #{length(other)} times; the companion builds it once"]
    end
  end

  # `{calls, offenders, helpers}` of tools.ts: each `client.request(...)`
  # path starts with `/api/v1/`, directly or through a registered helper.
  defp tool_path_violations(source) do
    count = length(Regex.scan(~r/\bclient\.request\(/, source))

    parsed =
      Regex.scan(
        ~r/\bclient\.request\(\s*"[A-Z]+"\s*,\s*(withQuery\(\s*|([A-Za-z_]+)\(|)(.{0,12})/s,
        source
      )

    {offenders, helpers} =
      Enum.reduce(parsed, {[], []}, fn [whole, wrapper, helper, start], {offenders, helpers} ->
        cond do
          wrapper =~ "withQuery" and api_path?(start) and
              helper_keeps_prefix?(source, "withQuery") ->
            {offenders, helpers ++ ["withQuery"]}

          wrapper == "" and api_path?(start) ->
            {offenders, helpers}

          helper != "" and helper_keeps_prefix?(source, helper) ->
            {offenders, helpers ++ [helper]}

          true ->
            {offenders ++ [String.trim(whole)], helpers}
        end
      end)

    unparsed =
      if length(parsed) == count, do: [], else: ["#{count - length(parsed)} unreadable calls"]

    {count, offenders ++ unparsed, Enum.uniq(helpers)}
  end

  defp api_path?(start), do: String.starts_with?(start, ["\"/api/v1/", "`/api/v1/"])

  # A helper keeps the prefix when its body builds the path from a literal
  # `/api/v1/` start (`riskPath`) or hands its own `path` argument back
  # (`withQuery`).
  defp helper_keeps_prefix?(source, helper) do
    case Regex.run(~r/function #{helper}\(([^)]*)\)[^{]*\{(.*?)\n\}/s, source) do
      [_, _params, body] ->
        body =~ ~r/const path = [`"]\/api\/v1\// or
          body =~ ~r/return query === "" \? path : `\$\{path\}\?\$\{query\}`;/

      nil ->
        false
    end
  end

  defp line_of(source, offset),
    do: source |> binary_part(0, offset) |> String.split("\n") |> length()
end
