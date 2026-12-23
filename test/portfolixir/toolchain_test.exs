defmodule Portfolixir.ToolchainTest do
  # One Elixir, one Erlang/OTP, one Hex and one Node across CI, the images, the
  # agent's install script and the documents. Reads repository files, and runs
  # the install script's download helper on a local file.
  use ExUnit.Case, async: true

  alias Portfolixir.Workflows

  @install_script ".claude/scripts/install-elixir-toolchain.sh"

  setup_all do
    steps =
      for {_path, workflow} <- Workflows.all(),
          {_job, spec} <- workflow["jobs"],
          step <- spec["steps"],
          do: step

    %{steps: steps}
  end

  # User story (the 2026-09-24 runtime hotfix, Sprint 16 plan D-2):
  # As an operator who runs the image the documented deployment builds,
  # I want that image to ship exactly the Elixir and Erlang/OTP patch CI tests,
  # pinned in the same places the agent's toolchain and the dialyzer cache read,
  # so that the runtime cannot fall behind the tested one without a commit --
  # which is how every instance came to run an OTP whose TLS client had
  # published certificate-verification bypasses while CI tested a patched one.
  #
  # Acceptance criteria:
  # - Every CI job names one exact Elixir version and one exact OTP patch.
  # - The dialyzer cache key names the same versions.
  # - The development image and the release build stage are the Hex team's
  #   image for exactly those versions, on one Debian release; the release's
  #   runtime stage is that Debian release. images_test.exs holds each pinned
  #   by digest.
  # - The agent install script defaults to the same versions.
  test "CI, both images, the PLT key and the install script name one Elixir and one OTP",
       %{steps: steps} do
    {elixir, otp} = ci_beam!(steps)

    # A bare major ("27") lets setup-beam float to whatever patch is newest;
    # the image cannot follow a float, so both sides name an exact version.
    assert elixir =~ ~r/^\d+\.\d+\.\d+$/, "CI's Elixir version is not exact: #{elixir}"
    assert otp =~ ~r/^\d+\.\d+(\.\d+)+$/, "CI's OTP version is not an exact patch: #{otp}"

    assert [%{"with" => cache}] = uses(steps, "actions/cache")
    plt = "${{ runner.os }}-plt-otp#{otp}-elixir#{elixir}-"
    assert cache["key"] == plt <> "${{ hashFiles('**/mix.lock') }}"
    assert String.trim(cache["restore-keys"]) == plt

    # One FROM per stage, so a stale extra stage cannot hide beside a match.
    assert [development] = images("Dockerfile")
    assert [build, runtime] = images("Dockerfile.release")
    beam = "hexpm/elixir:#{elixir}-erlang-#{otp}-debian-"
    assert [_, debian] = Regex.run(~r/^#{Regex.escape(beam)}([a-z]+-\d{8})@/, development)
    assert String.starts_with?(build, beam <> debian <> "-slim@")

    # The release carries the build stage's ERTS, linked against that Debian
    # release's libraries.
    assert String.starts_with?(runtime, "debian:#{debian}-slim@")

    install = File.read!(@install_script)
    assert install =~ ~s(ELIXIR_VERSION="${ELIXIR_VERSION:-#{elixir}}")
    assert install =~ ~s(OTP_VERSION="${OTP_VERSION:-#{otp}}")
  end

  # User story (#728):
  # As a maintainer whose MCP gates decide whether an MCP change may land,
  # I want the Node version those gates run under pinned, and pinned in the
  # SAME place local runs, the container and the type definitions read,
  # so that the runtime cannot change under the project with no commit, no PR
  # and no failing check -- which is why `@types/node` had nothing to agree
  # with and stayed parked in Sprint 7.
  #
  # Acceptance criteria:
  # - Every job that sets Node up names one major.
  # - `mcp-server/package.json` declares the same major in `engines.node`, and
  #   `@types/node` follows it rather than the registry's latest: type
  #   definitions describe the runtime.
  # - The MCP container image names the same major.
  test "CI, the container and the type definitions name one Node major", %{steps: steps} do
    assert [major] =
             steps
             |> uses("actions/setup-node")
             |> Enum.map(& &1["with"]["node-version"])
             |> Enum.uniq()

    package = "mcp-server/package.json" |> File.read!() |> Jason.decode!()
    assert package["engines"]["node"] == ">=#{major} <#{String.to_integer(major) + 1}"
    assert package["devDependencies"]["@types/node"] =~ ~r/^\^#{major}\./

    # An exact tag (24.x.y-alpine, #761) or the floating major both name it.
    for image <- images("mcp-server/Dockerfile"), do: assert(image =~ ~r/^node:#{major}[.-]/)
  end

  # User story:
  # As a maintainer building and starting the Docker images,
  # I want both images to install one pinned Hex before dependencies are
  # fetched,
  # so that a build does not change with the day it runs on, and a startup
  # prints no package-manager update warning.
  test "both images install one pinned Hex before they fetch dependencies" do
    versions =
      for path <- ["Dockerfile", "Dockerfile.release"] do
        dockerfile = File.read!(path)
        assert [_, version] = Regex.run(~r/^\s+HEX_VERSION=(\d+\.\d+\.\d+)\b/m, dockerfile), path

        assert [_before, afterwards] =
                 String.split(dockerfile, "mix local.hex ${HEX_VERSION} --force"),
               path

        assert afterwards =~ "mix deps.get", path
        version
      end

    assert [_one] = Enum.uniq(versions), "the images name Hex #{inspect(versions)}"
  end

  # User story (#1132):
  # As a stranger building Portfolixir from source,
  # I want mix.exs to refuse an Elixir the code, the test suite and the
  # development tooling cannot run on,
  # so that an older Elixir stops at once with the version named, instead of
  # failing in a compile step, in a dependency, or in a suite whose grouped
  # async modules run unserialised and bring back the lock waits #1047
  # removed.
  #
  # Acceptance criteria:
  # - mix.exs requires Elixir 1.18 or newer: ExUnit's `group:`, which the
  #   suite's async modules use, exists from 1.18 on. 1.17 is refused.
  # - The floor satisfies every dependency's own Elixir requirement, and
  #   CI's Elixir satisfies the floor.
  # - The development guide names the floor.
  test "mix.exs refuses an Elixir older than the suite and the dependencies need",
       %{steps: steps} do
    requirement = Mix.Project.config()[:elixir]
    floor = "1.18.0"

    assert Enum.any?(
             Path.wildcard("test/**/*_test.exs"),
             &(File.read!(&1) =~ ~r/use [\w.]+, async: true, group: :/)
           ),
           "the floor's reason, ExUnit groups, is no longer used"

    {ci_elixir, _otp} = ci_beam!(steps)
    for version <- [floor, ci_elixir], do: assert(Version.match?(version, requirement), version)
    for older <- ["1.16.3", "1.17.3"], do: refute(Version.match?(older, requirement), older)

    # Every dependency's own floor, where its mix.exs states one literally or
    # through a module attribute, admits ours.
    stated =
      for {app, path} <- Mix.Project.deps_paths(),
          source = Path.join(path, "mix.exs"),
          File.exists?(source),
          [_, dep_requirement] <-
            [Regex.run(~r/(?:elixir:|@elixir_requirement) "([^"]+)"/, File.read!(source))],
          do: {app, dep_requirement}

    assert {:yaml_elixir, "~> 1.17"} in stated

    for {app, dep_requirement} <- stated do
      assert Version.match?(floor, dep_requirement),
             "#{app} needs #{dep_requirement}, which Elixir #{floor} does not meet"
    end

    assert File.read!("docs/development/guide.md") =~ "Elixir 1.18 or newer"
  end

  # User story (E25 S8, F60 -- #893):
  # As an agent whose toolchain the install script fetches,
  # I want every archive it downloads checked against a SHA-256 written in this
  # repository,
  # so that a tampered download is refused before it replaces a toolchain that
  # works.
  #
  # Acceptance criteria:
  # - The script hard-codes a SHA-256 for the OTP and the Elixir archive; a
  #   version override without its own checksum is refused.
  # - Its one download helper removes and refuses an archive whose SHA-256
  #   differs, and every download goes through it, before the installed
  #   toolchain is removed.
  test "the install script refuses a toolchain archive with another checksum" do
    script = File.read!(@install_script)
    assert script =~ ~r/^OTP_SHA256="\$\{OTP_SHA256:-[0-9a-f]{64}\}"$/m
    assert script =~ ~r/^ELIXIR_SHA256="\$\{ELIXIR_SHA256:-[0-9a-f]{64}\}"$/m
    assert [_one] = Regex.scan(~r/^\s*curl /m, script), "a download beside the helper"

    for {download, dir} <- [
          {~s(fetch_verified "https://builds.hex.pm/builds/otp/), ~s(rm -rf "${OTP_DIR}")},
          {~s(fetch_verified "https://github.com/elixir-lang/elixir/), ~s(rm -rf "${ELIXIR_DIR}")}
        ] do
      assert [before, _after] = String.split(script, dir), dir
      assert before =~ download, "#{dir} runs before its archive is verified"
    end

    assert [helper] = Regex.run(~r/^fetch_verified\(\) \{\n.*?^\}$/ms, script)
    archive = "synthetic toolchain archive\n"
    sha256 = :crypto.hash(:sha256, archive) |> Base.encode16(case: :lower)

    assert {"", 0, true} = fetch_verified(helper, archive, sha256)
    assert {output, 1, false} = fetch_verified(helper, archive, String.duplicate("0", 64))
    assert output =~ "refusing"
  end

  # Runs the download helper on a local file:// archive, no network: what it
  # prints, its status, and whether the file it was to write is there.
  defp fetch_verified(helper, archive, sha256) do
    name = "fetch-verified-#{System.pid()}-#{System.unique_integer([:positive])}"
    dir = Path.join(System.tmp_dir!(), name)
    [source, dest] = for file <- ["toolchain.tar.gz", "downloaded"], do: Path.join(dir, file)
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    File.write!(source, archive)

    script = "set -euo pipefail\n#{helper}\nfetch_verified \"$@\""
    args = ["-c", script, "_", "file://#{source}", dest, sha256]
    {output, status} = System.cmd("bash", args, stderr_to_stdout: true)
    {output, status, File.exists?(dest)}
  end

  # The one Elixir and the one OTP the jobs name.
  defp ci_beam!(steps) do
    versions =
      for %{"with" => with} <- uses(steps, "erlef/setup-beam"),
          do: {with["elixir-version"], with["otp-version"]}

    assert [version] = Enum.uniq(versions), "CI jobs disagree: #{inspect(versions)}"
    version
  end

  defp uses(steps, action),
    do: Enum.filter(steps, &String.starts_with?(&1["uses"] || "", action <> "@"))

  # The image each stage of a Dockerfile starts from.
  defp images(path),
    do:
      ~r/^FROM (\S+)/m |> Regex.scan(File.read!(path), capture: :all_but_first) |> List.flatten()
end
