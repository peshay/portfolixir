defmodule Portfolixir.Invariants.ScopeB2ScriptsTest do
  use ExUnit.Case, async: true

  # NFR-9 backstop B2 for the scripts (ADR-0025). The gates it backs, as
  # registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.order_placing_connection
  #   gate:gated.phase3_readonly_sync
  #
  # User story:
  # As the operator whose repository ships guidance and import files for a
  # broker, never code that logs in to one,
  # I want every script the repository holds to say what it reaches out with,
  # so that a broker sync, an order or a push cannot arrive as a file in
  # `scripts/` or `contrib/` that no gate of the app reads.
  #
  # Acceptance criteria:
  # - A script is a file git knows whose name or first line names an
  #   interpreter. Python, JavaScript, TypeScript and shell are read; any other
  #   language is registered before it is used.
  # - In Python and JavaScript every module a script imports is one that opens
  #   no connection, or is registered for that script. A module named at run time
  #   counts as one nobody registered.
  # - So are the network globals a script calls and the network programs it
  #   starts.
  # - Each registry entry names exactly what its scripts use, with its reason; a
  #   folder's entry stands for the scripts below it.
  # - Out of scope: `lib/` and every Elixir file outside `test/`
  #   (`scope_b2_outbound_chokepoint_test.exs` reads them, and the MCP companion
  #   in `mcp-server/src`), and the Elixir tests, whose providers are fakes.

  # `script or folder/ => {what it reaches out with, reason}`; the longest
  # path that covers a script is its entry.
  @registered %{
    ".claude/hooks/session-start.sh" =>
      {["the program mix deps.get", "the program mix local.hex", "the program mix local.rebar"],
       "a fresh agent container's start: Hex, Rebar and the locked dependencies"},
    ".claude/scripts/install-elixir-toolchain.sh" =>
      {[
         "the program apt-get",
         "the program curl",
         "the program mix local.hex",
         "the program mix local.rebar"
       ], "installs the pinned toolchain into a fresh agent container"},
    ".claude/skills/" =>
      {[
         "a language this gate does not read",
         "the module importlib.util",
         "the program docker",
         "the program npx",
         "the program pip",
         "the program rsync",
         "the program uv"
       ],
       "vendored agent skills, which no instance runs: a CI template, linters that name " <>
         "installers, tests that load a script by its path, and evals in a container"},
    "_bmad-output/" =>
      {["the module playwright", "a module or code named at run time"],
       "a sprint's boards and acceptance walks, kept as its evidence: a browser on a page " <>
         "of its own or on a development server"},
    "_bmad-output/implementation-artifacts/uat-sprint35-2026-12-04/uat.js" =>
      {["a module or code named at run time", "the global fetch"],
       "an acceptance walk that seeds a development server over its own API"},
    "_bmad-output/implementation-artifacts/uat-sprint37-2026-12-05/" =>
      {["the global fetch", "the module playwright", "the module urllib.request"],
       "an acceptance walk that seeds a development server over its own API"},
    "_bmad-output/planning-artifacts/design-language/mockups/ux-design-2026-11-15-sprint30/" =>
      {["the module http", "the module playwright", "the program npm"],
       "the boards of the typeface: serves them on loopback, the font from its npm package"},
    "docker/apt-install.sh" =>
      {["the program apt-get"], "installs the image's Debian packages while it is built"},
    "docker/entrypoint.sh" =>
      {["the program mix deps.get"], "the development container's start: its dependencies"},
    "docs/assets/docs-search.js" =>
      {["the global fetch"], "the documentation site reads its own search index"},
    "mcp-server/test/" =>
      {[
         "the global fetch",
         "the module @modelcontextprotocol/client",
         "the module @modelcontextprotocol/client/stdio",
         "the module @modelcontextprotocol/server",
         "the module express",
         "the module node:http",
         "the module node:net",
         "the module zod"
       ], "the MCP companion's tests: a client and a fake API on this machine's loopback"},
    "priv/demo/screenshots.mjs" =>
      {["a module or code named at run time"],
       "Playwright, by the path the caller names, on two demo instances; any other address " <>
         "is refused"},
    "scripts/render-apple-touch-icon.js" =>
      {["a module or code named at run time", "the module playwright"],
       "Playwright, from wherever it is installed, draws the shipped icon's own SVG"},
    "scripts/version-report.sh" =>
      {[
         "the program docker",
         "the program mix deps.audit",
         "the program mix hex.audit",
         "the program mix hex.outdated",
         "the program npm"
       ], "the maintenance lane's report: asks the package registries what is out of date"},
    "skills/" =>
      {["the module importlib.util"], "an agent skill's test loads the script by its path"},
    "test/browser/" =>
      {[
         "a module or code named at run time",
         "the module playwright",
         "the module playwright/package.json"
       ], "the browser walks, on the application the test run serves"},
    "test/docs_site/" =>
      {["the global fetch", "the module http"],
       "the walk of the documentation site it serves on loopback itself"}
  }

  @languages %{
    ".py" => :python,
    ".sh" => :shell,
    ".bash" => :shell,
    ".zsh" => :shell,
    ".js" => :javascript,
    ".mjs" => :javascript,
    ".cjs" => :javascript,
    ".jsx" => :javascript,
    ".ts" => :javascript,
    ".mts" => :javascript,
    ".cts" => :javascript,
    ".tsx" => :javascript
  }
  # Files that are scripts in a language this gate does not read.
  @unread ~w(.rb .pl .pm .php .ps1 .psm1 .bat .cmd .lua .go .r .groovy .awk .fish .ipynb .java .kt
             .kts .swift .rs .scala .cs .livemd .py3 .pyw)

  # Python's modules in use here that open no connection; `subprocess` only by
  # the program it starts, which is read beside it.
  @quiet_python ~w(__future__ argparse ast calendar collections colorsys concurrent.futures
                   contextlib copy csv dataclasses datetime decimal enum fnmatch functools glob
                   hashlib html io itertools json math os pathlib PIL platform posixpath pty pytest
                   random re ruamel select shlex shutil stat string subprocess sys tempfile
                   textwrap time tomllib typing unicodedata unittest urllib.parse uuid yaml)

  # Node's likewise.
  @quiet_node ~w(assert assert/strict buffer child_process crypto events fs fs/promises os path
                 readline stream string_decoder test timers/promises url util zlib)

  @network_programs ~w(curl wget aria2c httpie xh nc ncat netcat socat telnet ftp sftp scp rsync
                       ssh openssl gh docker podman npm npx yarn pnpm pip pip3 pipx uv apt apt-get
                       brew aws gcloud mail sendmail)

  # Programs that reach out only by some of their commands.
  @network_commands ~r/\bgit\s+(?:-C\s+\S+\s+)?(?:push|pull|fetch|clone|ls-remote|submodule)\b|\bmix\s+(?:deps\.(?:get|update|audit)|hex\.\w+|local\.\w+|archive\.install|phx\.server)\b|\/dev\/(?:tcp|udp)\//

  test "no script opens a connection unless it is registered with its reason" do
    scripts = scripts()

    assert Map.has_key?(scripts, "scripts/check_docs_links.py"),
           "the scan did not see scripts/; the listing is broken"

    found =
      for {path, language} <- scripts, do: {path, reaches(File.read!(path), language, scripts)}

    offenders = violations(found, @registered)

    assert offenders == [],
           "Scripts that reach out with something nobody registered, and entries that name " <>
             "what is gone (ADR-0025):\n" <> Enum.join(offenders, "\n")
  end

  describe "the reader (self-test: a clean tree cannot pass vacuously)" do
    test "each way a script reaches out is named, and a script that only reads is not" do
      for {name, language, source, expected} <- [
            {"a Python client", :python, "import requests\nrequests.post(ORDERS, json=order)",
             "the module requests"},
            {"a part of urllib", :python, "from urllib import request as r", "the module urllib"},
            {"its request by name", :python, "import json, urllib.request",
             "the module urllib.request"},
            {"an import inside a function", :python, "def sync():\n    import http.client as h",
             "the module http.client"},
            {"an import after another statement", :python, "import sys; import socket",
             "the module socket"},
            {"a broker's own package", :python, "from comdirect_api import Session",
             "the module comdirect_api"},
            {"a module by its name's text", :python, ~s|h = __import__("httpx")|,
             "the module httpx"},
            {"a module named at run time", :python, "h = __import__(NAME)",
             "a module or code named at run time"},
            {"a program from Python", :python, ~s|subprocess.run(["/usr/bin/curl", URL])|,
             "the program curl"},
            {"a program inside a shell line", :python, ~s|os.system("cd /tmp && wget " + URL)|,
             "the program wget"},
            {"curl", :shell, "token=$(curl -s -d \"$LOGIN\" \"$URL/oauth/token\")",
             "the program curl"},
            {"a program by its path", :shell, "/usr/bin/ssh depot@example.test",
             "the program ssh"},
            {"the shell's own socket", :shell, "exec 3<>/dev/tcp/example.test/443",
             "the program /dev/tcp/"},
            {"a push", :shell, "git  push origin main", "the program git push"},
            {"Python inside a shell script", :shell, "python3 - <<'EOF'\nimport requests\nEOF",
             "the module requests"},
            {"Node's client", :javascript, "import https from 'node:https';",
             "the module node:https"},
            {"a package", :javascript, ~s|const axios = require("axios");|, "the module axios"},
            {"a package by a path", :javascript, ~s|require("/opt/node_modules/undici")|,
             "the module undici"},
            {"an import when it is called", :javascript, ~s|const n = await import("net");|,
             "the module net"},
            {"a module named at run time", :javascript, "const c = require(name);",
             "a module or code named at run time"},
            {"code built at run time", :javascript, "new Function(body)();",
             "a module or code named at run time"},
            {"the global fetch", :javascript, "await fetch(url, { method: 'POST' });",
             "the global fetch"},
            {"fetch under another name", :javascript, "const send = globalThis.fetch;",
             "the global fetch"},
            {"a program from Node", :javascript, "execFileSync('curl', [url]);",
             "the program curl"},
            {"a language without a reader", :unread, "require 'net/http'",
             "a language this gate does not read"}
          ] do
        assert expected in reaches(source, language, %{}), name
      end

      quiet = [
        python: ~s|"""Reads a page.\n\nfrom the shelf import nothing\n"""\nimport json, os.path|,
        python: "# import requests\nfrom urllib.parse import urlsplit  # not curl\nimport helper",
        shell: "# curl would do\ncurl_opts=1\nls /var/lib/apt/lists\nmix test",
        javascript: ~s|// fetch(url)\nconst fs = require("node:fs");\nimport x from "./x.js";|
      ]

      for {language, source} <- quiet do
        assert reaches(source, language, %{"scripts/helper.py" => :python}) == [], source
      end
    end

    test "a sync beside the import files, or appended to a script, has no entry to stand on" do
      sync = "import urllib.request\nurllib.request.urlopen(LOGIN, data=password)\n"
      merged = File.read!("scripts/merge_gettext.py") <> sync
      assert reaches(File.read!("scripts/merge_gettext.py"), :python, %{}) == []

      found = [
        {"contrib/recipes/broker_sync.py", reaches(sync, :python, %{})},
        {"contrib/recipes/broker_sync.sh", reaches("curl -d @login", :shell, %{})},
        {"scripts/merge_gettext.py", reaches(merged, :python, %{})}
      ]

      assert violations(found, %{}) == [
               "contrib/recipes/broker_sync.py: the module urllib.request",
               "contrib/recipes/broker_sync.sh: the program curl",
               "scripts/merge_gettext.py: the module urllib.request"
             ]
    end

    test "an entry covers its own script or folder, the longest first, and nothing it lacks" do
      registered = %{
        "tools/" => {["the program curl"], "a folder of synthetic scripts for this test"},
        "tools/push.sh" => {["the program ssh"], "one script of that folder with its own entry"},
        "gone.sh" => {["the program npm"], "short"}
      }

      found = [
        {"tools/a.sh", ["the program curl"]},
        {"tools/b.sh", ["the program curl", "the program wget"]},
        {"tools/push.sh", ["the program curl"]},
        {"toolshed.sh", ["the program curl"]}
      ]

      assert violations(found, registered) == [
               "gone.sh: needs a written reason",
               "gone.sh: nothing it covers uses the program npm",
               "tools/b.sh: the program wget",
               "tools/push.sh: nothing it covers uses the program ssh",
               "tools/push.sh: the program curl",
               "toolshed.sh: the program curl"
             ]
    end

    test "a script is known by its name or by its first line" do
      for {line, language} <- [
            {"/usr/bin/env python3\n", :python},
            {"/bin/sh\n", :shell},
            {"/usr/bin/env -S bash -eu\n", :shell},
            {"/usr/bin/env node\n", :javascript},
            {"/usr/bin/env ruby\n", :unread},
            {nil, nil}
          ] do
        assert interpreter(line) == language, inspect(line)
      end

      assert language("scripts/check_docs_links.py") == :python
      assert language("README.md") == nil
    end
  end

  # `[message]`: what a script reaches out with past its entry, and what an entry
  # names that its scripts no longer use.
  defp violations(found, registered) do
    by_entry = Enum.group_by(found, fn {path, _} -> entry(path, registered) end)

    unregistered =
      for {key, scripts} <- by_entry,
          {path, uses} <- scripts,
          use <- uses -- elem(Map.get(registered, key, {[], nil}), 0),
          do: "#{path}: #{use}"

    stale =
      for {key, {names, _reason}} <- registered,
          used = by_entry |> Map.get(key, []) |> Enum.flat_map(&elem(&1, 1)),
          name <- names -- used,
          do: "#{key}: nothing it covers uses #{name}"

    unexplained =
      for {key, {_names, reason}} <- registered,
          String.length(reason) <= 20,
          do: "#{key}: needs a written reason"

    Enum.sort(unregistered ++ stale ++ unexplained)
  end

  defp entry(path, registered) do
    registered
    |> Map.keys()
    |> Enum.filter(
      &(path == &1 or (String.ends_with?(&1, "/") and String.starts_with?(path, &1)))
    )
    |> Enum.max_by(&String.length/1, fn -> nil end)
  end

  # `path => language` for every script git knows, new ones not yet added too.
  defp scripts do
    {listed, 0} = System.cmd("git", ~w(ls-files -z --cached --others --exclude-standard))

    for path <- String.split(listed, <<0>>, trim: true),
        not String.starts_with?(path, ["lib/", "mcp-server/src/"]),
        Path.extname(path) not in [".ex", ".exs"],
        File.regular?(path),
        language = language(path),
        into: %{},
        do: {path, language}
  end

  defp language(path) do
    extension = path |> Path.extname() |> String.downcase()

    cond do
      language = @languages[extension] -> language
      extension in @unread -> :unread
      true -> path |> first_line() |> interpreter()
    end
  end

  defp first_line(path) do
    File.open!(path, [:read], fn file ->
      case IO.binread(file, 2) do
        "#!" -> IO.binread(file, :line)
        _text -> nil
      end
    end)
  end

  defp interpreter(nil), do: nil

  defp interpreter(line) do
    cond do
      line =~ ~r/python/ -> :python
      line =~ ~r/\b(?:ba|z|da)?sh\b/ -> :shell
      line =~ ~r/\bnode\b/ -> :javascript
      true -> :unread
    end
  end

  # What a script reaches out with, by name.
  defp reaches(_source, :unread, _scripts), do: ["a language this gate does not read"]

  defp reaches(source, language, scripts) do
    code = code(source, language)
    own = own_modules(scripts)

    Enum.uniq(modules(code, language, own) ++ globals(code, language) ++ programs(code, language))
  end

  # The lines without their comments; a docstring stays, it reads as no import.
  defp code(source, :javascript),
    do: String.replace(source, ~r/^\s*(?:\/\/|\/?\*).*$|(?<=\s)\/\/.*$/m, "")

  defp code(source, _language), do: String.replace(source, ~r/(?:^|(?<=\s))#.*$/m, "")

  # The Python files and packages the repository itself holds.
  defp own_modules(scripts) do
    for {path, :python} <- scripts,
        name <- [Path.basename(path, ".py"), path |> Path.dirname() |> Path.basename()],
        into: MapSet.new(),
        do: name
  end

  defp modules(code, :javascript, _own) do
    named =
      for [module] <-
            Regex.scan(
              ~r/(?:\b(?:import|export)\b[^;"'`()]*?\bfrom\s*|^\s*import\s*|\b(?:require|import)\s*\(\s*)["'`]([^"'`$]+)["'`]/m,
              code,
              capture: :all_but_first
            ),
          module = module |> String.split("node_modules/") |> List.last(),
          not String.starts_with?(module, [".", "/"]),
          String.replace_prefix(module, "node:", "") not in @quiet_node,
          do: "the module #{module}"

    named ++
      at_run_time(
        code,
        ~r/\b(?:require|import)\s*\(\s*(?!["'`)])|\bgetBuiltinModule\b|(?<![\w$.])eval\s*\(|\bnew\s+Function\b/
      )
  end

  defp modules(code, language, own) do
    # A shell script hands Python its code in quotes or as a document.
    lead = if language == :shell, do: ~S/(?:^|[;:"'])/, else: "(?:^|[;:])"

    whole =
      Regex.scan(
        ~r/#{lead}[ \t]*import[ \t]+((?:\w+(?:\.\w+)*(?:[ \t]+as[ \t]+\w+)?[ \t]*,?[ \t]*)+)(?=$|[;"'\\])/m,
        code,
        capture: :all_but_first
      )

    parts =
      Regex.scan(
        ~r/(?:#{lead}[ \t]*from[ \t]+(?=\w[\w.]*[ \t]+import\b)|\b__import__\(\s*["'])(\w[\w.]*)/m,
        code,
        capture: :all_but_first
      )

    named =
      for [names] <- whole ++ parts,
          name <- String.split(names, ","),
          [module | _as] <- [String.split(name)],
          not quiet_python?(module, own),
          do: "the module #{module}"

    named ++
      at_run_time(code, ~r/(?<![\w.])(?:__import__\s*\((?!\s*["'])|(?:exec|eval)\s*\((?!\s*\)))/)
  end

  # `urllib.parse` opens nothing and `urllib.request` does: a module is quiet by
  # its whole name or a package above it.
  defp quiet_python?(module, own) do
    parts = String.split(module, ".")
    names = for count <- 1..length(parts), do: parts |> Enum.take(count) |> Enum.join(".")

    hd(parts) in own or Enum.any?(names, &(&1 in @quiet_python))
  end

  defp at_run_time(code, pattern),
    do: if(code =~ pattern, do: ["a module or code named at run time"], else: [])

  defp globals(code, :javascript) do
    for [name] <-
          Regex.scan(
            ~r/\b(?:fetch(?=\s*\()|(?<=[.])fetch|WebSocket|EventSource|XMLHttpRequest|sendBeacon)\b/,
            code
          ),
        uniq: true,
        do: "the global #{name}"
  end

  defp globals(_code, _language), do: []

  # A program stands as a word of a shell line, and in another language at the
  # start of a string or of a command inside one.
  defp programs(code, language) do
    names = Enum.join(@network_programs, "|")

    pattern =
      case language do
        :shell -> ~r/(?<![\w.$\/-])(?:[\w.\/]*\/bin\/)?(#{names})(?![\w.=-])/
        :python -> ~r/(?:["']|[|;&]\s*|\$\()(?:[\w.\/]*\/bin\/)?(#{names})(?=["'\s])/
        :javascript -> ~r/(?:["'`]|[|;&]\s*|\$\()(?:[\w.\/]*\/bin\/)?(#{names})(?=["'`\s])/
      end

    started = for match <- Regex.scan(pattern, code), do: List.last(match)
    commands = for [command] <- Regex.scan(@network_commands, code), do: command

    for name <- Enum.uniq(started ++ commands),
        do: "the program #{String.replace(name, ~r/\s+/, " ")}"
  end
end
