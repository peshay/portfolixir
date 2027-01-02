defmodule PortfolixirWeb.ApiV1ContractMetaTest do
  # ADR-0044 §8 (issue #752): the manifest is tied to the router and the MCP
  # tool inventory in both directions, so a surface change without a
  # manifest entry fails the build; and an entry that shipped is closed, so
  # the change stands where a consumer that polls `since=` is told of it. The
  # two inventories are tied to each other as well: a route without a tool is
  # named with its reason.
  use ExUnit.Case, async: true
  @moduletag :sweep

  alias PortfolixirWeb.Api.V1.Contract

  @lists ~w(endpoints tools parameters prompts removed_endpoints removed_tools removed_prompts)a

  # What the author of the next entry does; the failures below say it.
  @next_entry "The author of a new entry dates it at least a day after the entry before it " <>
                "and appends that entry's fingerprint, which this file prints once it is " <>
                "missing, to @shipped."

  # The fingerprints of the entries below the newest, version 1 first, eight to
  # a row. An entry that stops being the newest appends its own; none changes.
  @shipped ~w(
    b7f0158c cc66e1ff f03c4f42 94c1b16c 817b146a 3ca7d3b2 12ad4646 1e6d9801
    27bfb210 1e14a61e 952fddfd 1960137b bcbab956 d3b18632 9b769cae f01bf895
    a22eafda 91d3310b e3a769c9 8dd0aee6 42891d16 f7a021ce 393803e1 3d748a1b
    0743de76 13c13cb2 ca6244d9 6590b7e5 78dbb3af 68f6a51c 9fd7904e cab88d29
    4901c4fc ad3febc2 9168bfcf fe299dbb be3afbdc f640f802 b70b357d bbec2f25
    560194c9 b253f7bd 31da32ca 2d279be4 22823633 50b1875c 69cf85b8 4a21ad1a
    3b401d42 1d2e7d87
  )

  # The pairs that shipped on one day before this check stood. A day a consumer
  # stored cannot be changed afterwards: a poll with a pair's day hears of its
  # second entry with the first entry that is dated later.
  @same_day [{1, 2}, {11, 12}, {16, 17}, {34, 35}, {40, 41}, {44, 45}]

  # The routes no tool of the MCP companion asks, each with the reason.
  @without_tool %{
    "GET /api/v1/cash_accounts/:id" => "the list answers the same row",
    "GET /api/v1/securities/:security_id/logo" => "the attributes of the security hold it",
    "GET /api/v1/securities_accounts/:id" => "the list answers the same row",
    "GET /api/v1/transactions/:id" => "the list answers the same row",
    "PATCH /api/v1/portfolios/:portfolio_id" => "deprecated for buckets and views (ADR-0024)"
  }

  # User story (ADR-0044 §8, issue #752):
  # As the operating agent that cached its tool descriptions at connect time,
  # I want the contract read to be trustworthy — every endpoint and tool the
  # surface offers appears in exactly the manifest, and every manifest entry
  # names something real,
  # so that "changed since <date>" means the surface moved, not that someone
  # remembered to write it down.
  #
  # Acceptance criteria:
  # - The union of the manifest's endpoints equals the router's /api/v1
  #   inventory exactly (both directions).
  # - The union of the manifest's tools equals the MCP companion's tool
  #   inventory exactly (both directions).
  # - Versions are strictly increasing newest first, and every entry has a
  #   summary and names what moved: an endpoint, a tool, a prompt or a
  #   parameter.
  test "the manifest's endpoints are exactly the router's /api/v1 inventory" do
    router = MapSet.new(routes())
    manifest = Contract.endpoints()

    assert MapSet.difference(router, manifest) |> Enum.sort() == [],
           "routes without a manifest entry — add them to the newest Contract entry:\n" <>
             Enum.join(MapSet.difference(router, manifest), "\n")

    assert MapSet.difference(manifest, router) |> Enum.sort() == [],
           "manifest endpoints the router no longer serves — record the removal:\n" <>
             Enum.join(MapSet.difference(manifest, router), "\n")
  end

  test "the manifest's tools are exactly the MCP companion's tool inventory" do
    source = File.read!("mcp-server/src/tools.ts")

    companion =
      ~r/tool\(\s*"(portfolixir\.[a-z0-9_.]+)"/
      |> Regex.scan(source)
      |> Enum.map(fn [_, name] -> name end)
      |> MapSet.new()

    manifest = Contract.tools()

    assert MapSet.difference(companion, manifest) |> Enum.sort() == [],
           "MCP tools without a manifest entry — add them to the newest Contract entry:\n" <>
             Enum.join(MapSet.difference(companion, manifest), "\n")

    assert MapSet.difference(manifest, companion) |> Enum.sort() == [],
           "manifest tools the companion no longer offers — record the removal:\n" <>
             Enum.join(MapSet.difference(manifest, companion), "\n")
  end

  # User story (FR-16):
  # As the operating agent that reaches the app through the companion alone,
  # I want a tool for every route,
  # so that nothing the API can do stays out of my reach unnoticed.
  #
  # Acceptance criteria:
  # - Every route under /api/v1 is asked by the companion, or stands in
  #   @without_tool with the reason; a route that is asked is struck there.
  # - Every request the companion makes has a route.
  test "every route is asked by the MCP companion, or named here with the reason" do
    asked = MapSet.new(companion_requests())
    routes = Map.new(routes(), &{Regex.replace(~r/:[a-z_]+/, &1, "1"), &1})

    unasked = for {request, route} <- routes, request not in asked, do: route

    assert Enum.sort(unasked) == Enum.sort(Map.keys(@without_tool)),
           "no MCP tool asks #{inspect(unasked -- Map.keys(@without_tool))}: add one, or the " <>
             "reason to @without_tool; asked by now: #{inspect(Map.keys(@without_tool) -- unasked)}"

    assert Enum.reject(asked, &is_map_key(routes, &1)) == []
  end

  # User story (#1024):
  # As the operating agent that read the companion's prompts at connect time,
  # I want the manifest to name every MCP prompt the companion offers, as it
  # names every tool,
  # so that a prompt added, renamed or removed without an entry fails the
  # build instead of changing what my agent is told unannounced.
  #
  # Acceptance criteria:
  # - The union of the manifest's prompts, removals applied, equals the
  #   companion's prompt inventory (PROMPTS in mcp-server/src/prompts.ts)
  #   exactly, in both directions.
  test "the manifest's prompts are exactly the MCP companion's prompt inventory" do
    source = File.read!("mcp-server/src/prompts.ts")
    [prompts] = Regex.run(~r/^export const PROMPTS: Prompt\[\] = \[$.*?^\];$/ms, source)

    # A prompt's own name sits four spaces in; an argument's name eight.
    companion =
      ~r/^ {4}name: "([a-z0-9_]+)",$/m
      |> Regex.scan(prompts, capture: :all_but_first)
      |> List.flatten()
      |> MapSet.new()

    assert MapSet.size(companion) > 0, "no prompt found in mcp-server/src/prompts.ts"

    manifest = Contract.prompts()

    assert MapSet.difference(companion, manifest) |> Enum.sort() == [],
           "MCP prompts without a manifest entry — add them to the newest Contract entry:\n" <>
             Enum.join(MapSet.difference(companion, manifest), "\n")

    assert MapSet.difference(manifest, companion) |> Enum.sort() == [],
           "manifest prompts the companion no longer offers — record the removal:\n" <>
             Enum.join(MapSet.difference(manifest, companion), "\n")
  end

  test "entries are well-formed, newest first, and each names what moved" do
    entries = Contract.entries()
    versions = Enum.map(entries, & &1.version)

    assert versions == Enum.sort(versions, :desc)
    assert versions == Enum.uniq(versions)

    for entry <- entries do
      named = for list <- @lists, do: Map.fetch!(entry, list)

      assert String.length(entry.summary) > 20, "entry #{entry.version} has no summary"
      assert Enum.all?(named, &is_list/1), "entry #{entry.version} lacks one of its lists"
      assert Enum.concat(named) != [], "entry #{entry.version} names nothing that moved"
    end

    assert Contract.version() == hd(entries).version
    assert Contract.last_changed_at() == hd(entries).date
  end

  # User story (ADR-0044 §8, issue #752):
  # As the operating agent that stored the day of the last change it was told of,
  # I want every change of the surface to stand in an entry I have not been
  # served yet, dated after the day I stored,
  # so that "changed: false" means that nothing moved.
  #
  # Acceptance criteria:
  # - An entry below the newest keeps its day, the names it lists and the
  #   number of parameters it states: what comes later stands in a new entry, a
  #   removal under removed_*. A word of its text may still be corrected.
  # - Polling with the day of any entry answers every later entry.
  test "an entry below the newest names what it named when it shipped" do
    [_newest | shipped] = entries = Contract.entries()
    now = Map.new(entries, &{&1.version, fingerprint(&1)})

    rewritten =
      for {print, version} <- Enum.with_index(@shipped, 1), now[version] != print, do: version

    assert rewritten == [],
           "the entries of versions #{Enum.join(rewritten, ", ")} shipped with other names, another day " <>
             "or other parameters, and a consumer that stored a later day is not told: put the " <>
             "change into a new entry at the head, a removal under removed_*"

    unpinned = for entry <- shipped, entry.version > length(@shipped), do: entry

    assert unpinned == [],
           "no longer the newest, to append to @shipped: " <>
             "#{Enum.map_join(Enum.reverse(unpinned), " ", &fingerprint/1)}. #{@next_entry}"
  end

  test "the fingerprint notices each list and the day, and no corrected word" do
    baseline = List.last(Contract.entries())
    add = fn names -> ["new" | names] end

    filed =
      for list <- @lists, do: {"one more of #{list}", &Map.update!(&1, list, add), true}

    rows =
      filed ++
        [
          {"a route struck", &Map.update!(&1, :endpoints, fn [_struck | rest] -> rest end), true},
          {"another day", &%{&1 | date: Date.add(&1.date, 1)}, true},
          {"a corrected summary", &%{&1 | summary: "In other words."}, false}
        ]

    noticed =
      for {name, change, _expected} <- rows,
          do: {name, fingerprint(change.(baseline)) != fingerprint(baseline)}

    assert noticed == for({name, _change, expected} <- rows, do: {name, expected})
  end

  test "polling with the day of any entry answers every later entry" do
    entries = Contract.entries()

    unheard =
      for older <- entries,
          newer <- entries,
          newer.version > older.version,
          newer not in Contract.entries_since(older.date),
          do: {older.version, newer.version}

    assert Enum.sort(unheard) == @same_day,
           "a consumer that stored the first entry's day is not told of the second: " <>
             "#{inspect(Enum.sort(unheard) -- @same_day)}; registered but told: " <>
             "#{inspect(@same_day -- unheard)}. #{@next_entry}"
  end

  defp routes do
    for route <- PortfolixirWeb.Router.__routes__(),
        String.starts_with?(route.path, "/api/v1"),
        do: "#{route.verb |> to_string() |> String.upcase()} #{route.path}"
  end

  # The requests written in the companion's source, "GET /api/v1/views/1", an
  # argument of a path as 1. A path put together before its request
  # (`const path = …`) is a read's.
  defp companion_requests do
    source = Regex.replace(~r/\$\{[^{}`"]*\}/, File.read!("mcp-server/src/tools.ts"), "1")

    written =
      ~r'(?:request\(\s*"([A-Z]+)",\s*(?:withQuery\(\s*)?|const path = )["`](/api/v1(?:\$\{[^{}]*\}|[^"`$?])*)'

    for [_, verb, path] <- Regex.scan(written, source),
        path <- paths(path),
        do: "#{if verb == "", do: "GET", else: verb} #{path}"
  end

  # The paths a path stands for: `${id ? `views/1/` : ""}` chooses between its
  # texts, `${id ?? …}` is one argument, however it is written.
  defp paths(path) do
    case Regex.run(~r/\$\{[^{}]*\}/, path) do
      nil ->
        [path]

      [choice] ->
        texts = Regex.scan(~r/["`]([^"`]*)["`]/, choice, capture: :all_but_first)
        texts = if choice =~ "??", do: ["1"], else: List.flatten(texts)
        Enum.map(texts, &String.replace(path, choice, &1))
    end
  end

  # What a consumer was told by an entry; the wording is left out.
  defp fingerprint(entry) do
    names = for list <- @lists -- [:parameters], do: Enum.sort(Map.fetch!(entry, list))
    told = Jason.encode!([entry.version, entry.date, length(entry.parameters) | names])

    :crypto.hash(:sha256, told) |> Base.encode16(case: :lower) |> binary_part(0, 8)
  end
end
