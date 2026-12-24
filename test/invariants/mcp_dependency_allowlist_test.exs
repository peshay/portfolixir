defmodule Portfolixir.Invariants.McpDependencyAllowlistTest do
  use ExUnit.Case, async: true

  # User story:
  # As a maintainer keeping the MCP companion thin,
  # I want a meta-test that fails when the MCP server gains a dependency
  # outside an explicit allowlist or any database driver,
  # so that ADR-0002 (thin MCP over the JSON API) cannot be regressed by a
  # dependency that bypasses the API to reach data directly.
  #
  # Acceptance criteria:
  # - mcp-server runtime dependencies are a subset of an explicit allowlist.
  # - mcp-server devDependencies are a subset of an explicit allowlist.
  # - No dependency (runtime or dev) matches a known database / ORM / direct
  #   data-access driver pattern.
  # - The package names what it installs under these two keys alone, so no
  #   optional, peer or bundled package and no override stays unread.

  # The MCP server may only depend on the MCP SDK, its HTTP layer, and schema
  # validation. Anything that reaches data must go through the JSON API, so a
  # new dependency here is a deliberate decision that must extend this list.
  # SDK v2 (#1115) splits the SDK: the server package, and its Node adapter
  # for the HTTP transport; the client package is a test dependency only,
  # the MCP host the companion's own tests connect with.
  @listed %{
    "dependencies" => ~w(
      @modelcontextprotocol/server @modelcontextprotocol/node express zod
    ),
    "devDependencies" => ~w(
      @modelcontextprotocol/client @types/express @types/node tsx typescript
    )
  }

  # Words that name a database driver, ORM, query builder, or other direct
  # data-access library.
  @data_access ~w(
    pg postgres postgresql mysql mariadb sqlite sqlite3 mssql tedious oracledb
    mongo mongodb mongoose redis ioredis cassandra
    ecto knex prisma typeorm sequelize objection drizzle kysely mikro bookshelf
  )

  test "the companion depends on the listed packages alone, and on no way to a database" do
    problems = "mcp-server/package.json" |> File.read!() |> Jason.decode!() |> problems()

    assert problems == [],
           "MCP must not depend on more than ADR-0002 allows; extend @listed only for a " <>
             "package that still goes through the JSON API:\n" <> Enum.join(problems, "\n")
  end

  test "an unlisted package, another key and a database driver are each named" do
    for {key, package, problems} <- [
          {"dependencies", "axios", ["axios is not listed under dependencies"]},
          {"dependencies", "tsx", ["tsx is not listed under dependencies"]},
          {"devDependencies", "zod", ["zod is not listed under devDependencies"]},
          {"devDependencies", "pg-native",
           ["pg-native is not listed under devDependencies", "pg-native reaches a database"]},
          {"dependencies", "@prisma/client",
           [
             "@prisma/client is not listed under dependencies",
             "@prisma/client reaches a database"
           ]},
          {"optionalDependencies", "zod", ["optionalDependencies is read by no list"]},
          {"overrides", "zod", ["overrides is read by no list"]},
          {"resolutions", "zod", ["resolutions is read by no list"]},
          {"dependencies", "express", []}
        ] do
      assert problems(%{"name" => "mcp-server", key => %{package => "1.0.0"}}) == problems,
             "#{key}: #{package}"
    end
  end

  defp problems(manifest) do
    unread =
      for {key, _packages} <- manifest,
          key =~ ~r/dependenc|override|resolution/i,
          not is_map_key(@listed, key),
          do: "#{key} is read by no list"

    unread ++
      for {key, listed} <- @listed,
          {package, _version} <- Map.get(manifest, key, %{}),
          {failed?, problem} <- [
            {package not in listed, "is not listed under #{key}"},
            {data_access?(package), "reaches a database"}
          ],
          failed?,
          do: "#{package} #{problem}"
  end

  # A word of the name, its scope's among them: "express" holds no "pg", and a
  # name that only contains one is no driver.
  defp data_access?(package),
    do:
      package |> String.downcase() |> String.split(~r{[-./@]}) |> Enum.any?(&(&1 in @data_access))
end
