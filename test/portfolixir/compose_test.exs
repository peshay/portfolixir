defmodule Portfolixir.ComposeTest do
  # The two Compose files, .env.example, and what the deployment guide says of
  # them.
  use ExUnit.Case, async: true

  alias Portfolixir.ComposeFile
  alias Portfolixir.DocsHandbook

  setup_all do
    %{services: Map.new(ComposeFile.paths(), &{&1, ComposeFile.read!(&1)["services"]})}
  end

  # User story (security review 2026-10-12, H70):
  # As the operator who runs the documented Compose deployment,
  # I want every container's log rotated,
  # so that a client that makes the application log a lot cannot fill the
  # disk the database lives on.
  #
  # Acceptance criteria:
  # - Every service of docker-compose.yml and docker-compose.dev.yml logs
  #   through Docker's `local` driver, at most five files of 10 MB each.
  # - The deployment guide (EN, DE) says how the logs are rotated in Compose
  #   and that a run outside Compose rotates its own.
  test "every service of both Compose files rotates its container log", %{services: services} do
    rotated = %{"driver" => "local", "options" => %{"max-size" => "10m", "max-file" => "5"}}
    every_service = %{"app" => rotated, "db" => rotated, "mcp" => rotated}

    for {path, services} <- services do
      assert Map.new(services, fn {name, service} -> {name, service["logging"]} end) ==
               every_service,
             path
    end
  end

  # User story (E25 S7, G26, T-8; Sprint 17 A1, #992):
  # As the operator who sets the read-only switch or a profile in .env,
  # I want the companion of either Compose file to get what I wrote, and the
  # shipped example to choose neither,
  # so that a companion I made read-only does not write, and a copied file
  # starts the agent's full one.
  #
  # Acceptance criteria:
  # - The service `mcp` of both Compose files gets the operator's
  #   PORTFOLIXIR_MCP_READ_ONLY and PORTFOLIXIR_MCP_PROFILE.
  # - Without them, and with a copied .env.example, the switch is false and
  #   the profile empty.
  test "both Compose files hand the companion the switch and the profile from .env",
       %{services: services} do
    names = ~w(PORTFOLIXIR_MCP_PROFILE PORTFOLIXIR_MCP_READ_ONLY)
    shipped = ".env.example" |> File.read!() |> ComposeFile.dotenv()
    assert Map.take(shipped, names) |> Map.values() == ["", "false"]

    for {path, services} <- services,
        {env, values} <- [
          {%{}, ["", "false"]},
          {shipped, ["", "false"]},
          {%{"PORTFOLIXIR_MCP_READ_ONLY" => "true"}, ["", "true"]},
          {%{"PORTFOLIXIR_MCP_PROFILE" => "book"}, ["book", "false"]}
        ] do
      given = services["mcp"] |> ComposeFile.environment(env) |> Map.take(names)
      assert {path, env, Map.values(given)} == {path, env, values}
    end
  end

  test "the deployment guide names log rotation in Compose and outside it" do
    for {page, sentences} <- [
          {"docs/home-deployment.md", ["`local` log driver", "outside Compose"]},
          {"docs/de/home-deployment.md", ["`local`-Log-Treiber", "außerhalb von Compose"]}
        ] do
      guide = DocsHandbook.text!(page)
      assert Enum.reject(sentences, &String.contains?(guide, &1)) == [], page
    end
  end
end
