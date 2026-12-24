defmodule Portfolixir.ImagesTest do
  # The three Dockerfiles, what their build context leaves out, and the pins of
  # every image the repository names. What the scripts their steps run do is
  # image_scripts_test.exs's subject.
  use ExUnit.Case, async: true

  import Portfolixir.ScratchDir, only: [scratch_dir!: 1]

  alias Portfolixir.ComposeFile
  alias Portfolixir.RepositoryFiles
  alias Portfolixir.StubCommands
  alias Portfolixir.Workflows

  @guides ["docs/home-deployment.md", "docs/de/home-deployment.md"]

  # User story (E25 S2, F25; ADR-0045 §2 "digest-pinned images"; E25 S8, F60;
  # #1218):
  # As an operator building and running the documented images,
  # I want every image the repository names pinned by tag and digest, and each
  # kept current by Dependabot,
  # so that what I run is exactly what the repository names, a re-pushed tag
  # changes nothing, and an OS or database fix arrives as a reviewed digest
  # move rather than never.
  #
  # Acceptance criteria:
  # - Every stage of the three Dockerfiles and every image of both Compose
  #   files names a tag and a sha256 digest; the companion's two stages name
  #   the same one.
  # - Every CI service container names one exact PostgreSQL tag and digest,
  #   the same in every job, and pulls it through Google's Docker Hub mirror,
  #   so no unauthenticated Docker Hub quota a shared runner can spend turns a
  #   job red; the digest keeps the image byte-identical.
  # - Dependabot watches the Compose files as well as the Dockerfiles, and
  #   never proposes a PostgreSQL major, which needs a dump and restore rather
  #   than a bump.
  test "every image is pinned by tag and digest" do
    digest = "@sha256:[0-9a-f]{64}"

    dockerfiles =
      for path <- ["Dockerfile", "Dockerfile.release", "mcp-server/Dockerfile"],
          ["FROM " <> image | _instructions] <- stages(path),
          do: {path, String.replace_suffix(image, " AS build", "")}

    compose =
      for path <- ComposeFile.paths(),
          {_service, %{"image" => image}} <- ComposeFile.read!(path)["services"],
          do: {path, image}

    assert length(dockerfiles) == 5
    assert length(compose) == 2

    for {path, image} <- dockerfiles ++ compose do
      assert image =~ ~r/^[\w.\/-]+:[\w.-]+#{digest}$/, "#{path}: not pinned: #{image}"
    end

    assert [_one] = Enum.uniq(for {"mcp-server/Dockerfile", image} <- dockerfiles, do: image)

    services =
      for {_job, spec} <- Workflows.jobs("ci.yml"),
          {_service, service} <- spec["services"] || %{},
          do: service["image"]

    assert [postgres] = Enum.uniq(services), "CI jobs disagree on the database image"
    assert postgres =~ ~r/^mirror\.gcr\.io\/library\/postgres:\d+\.\d+#{digest}$/

    dependabot = YamlElixir.read_from_file!(".github/dependabot.yml")["updates"]

    assert [%{"directory" => "/", "ignore" => ignored}] =
             Enum.filter(dependabot, &(&1["package-ecosystem"] == "docker-compose"))

    assert ignored == [
             %{
               "dependency-name" => "postgres",
               "update-types" => ["version-update:semver-major"]
             }
           ]
  end

  # User story (E25 S2, F65):
  # As an operator building the images from my own checkout,
  # I want the build context to leave out everything git leaves out,
  # so that my agent memory, local settings, secrets, stored logos and
  # generated files never end up inside an image.
  #
  # Acceptance criteria:
  # - Every pattern of every tracked .gitignore appears in .dockerignore, one
  #   in a folder's own .gitignore with that folder before it.
  # - A pattern git matches at any depth (no slash but a trailing one) appears
  #   in its any-depth form, `**/<pattern>`, because .dockerignore anchors
  #   every pattern at the context root; a negation keeps its `!`.
  # - .dockerignore takes nothing back that git leaves out: each `!` line
  #   mirrors one of a .gitignore.
  # - No Dockerfile has an ignore file of its own, which Docker would read
  #   instead.
  # - `.git` itself and a CA bundle that lands in the checkout stay out too.
  test "the build context leaves out everything git leaves out" do
    ignores = for path <- RepositoryFiles.tracked(), Path.basename(path) == ".gitignore", do: path
    assert ".gitignore" in ignores and "_bmad/custom/.gitignore" in ignores

    gitignores = Map.new(ignores, &{&1, File.read!(&1)})

    dockerignore = File.read!(".dockerignore")

    assert build_context_problems(gitignores, dockerignore) == []
    assert [".git", "**/*.pem"] -- patterns(dockerignore) == []

    assert Enum.filter(RepositoryFiles.tracked(), &String.ends_with?(&1, ".dockerignore")) ==
             [".dockerignore", "mcp-server/.dockerignore"]
  end

  test "a pattern the build context lacks, or takes back, is found" do
    gitignores = %{
      ".gitignore" => "# local\n/_build/\n.env\n!.env.example\n",
      "tool/own/.gitignore" => "*.user.toml\n/state/\nnested/cache\n"
    }

    complete = [
      "/_build/",
      "**/.env",
      "!**/.env.example",
      "/tool/own/**/*.user.toml",
      "/tool/own/state/",
      "/tool/own/nested/cache",
      "# the build's own",
      "**/*.log"
    ]

    assert build_context_problems(gitignores, Enum.join(complete, "\n")) == []

    for line <- Enum.take(complete, 6) do
      lacking = Enum.join(complete -- [line], "\n")
      assert [problem] = build_context_problems(gitignores, lacking)
      assert problem =~ line
    end

    for back <- ["!tool/own/mine.user.toml", "!.env", "!**/.env"] do
      assert [problem] =
               build_context_problems(gitignores, Enum.join(complete ++ [back], "\n"))

      assert problem =~ back
    end
  end

  # What `dockerignore` lacks of the `.gitignore` files (`path => text`), and
  # what it takes back that none of them does.
  defp build_context_problems(gitignores, dockerignore) do
    docker = patterns(dockerignore)

    expected =
      for {path, text} <- gitignores, pattern <- patterns(text) do
        {path, pattern, dockerignore_form(Path.dirname(path), pattern)}
      end

    lacking =
      for {path, pattern, form} <- expected,
          form not in docker,
          do: "lacks #{pattern} of #{path}, as #{form}"

    mirrored = for {_path, _pattern, form} <- expected, do: form
    taken_back = for "!" <> _ = line <- docker, line not in mirrored, do: "takes back #{line}"

    lacking ++ taken_back
  end

  defp patterns(text) do
    text
    |> String.split("\n")
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
  end

  defp dockerignore_form(folder, "!" <> pattern), do: "!" <> dockerignore_form(folder, pattern)

  defp dockerignore_form(folder, pattern) do
    anchored? = pattern |> String.trim_trailing("/") |> String.contains?("/")

    case {folder, anchored?} do
      {".", true} -> pattern
      {".", false} -> "**/" <> pattern
      {folder, true} -> "/#{folder}/" <> String.trim_leading(pattern, "/")
      {folder, false} -> "/#{folder}/**/" <> pattern
    end
  end

  # User story (FR-55, #1429; Sprint 28 plan D-7; the 2026-09-24 runtime
  # hotfix):
  # As the operator who builds the release image with Docker Compose,
  # I want the version the image is built from to enter as build arguments
  # the upgrade command sets from my checkout, and that command to fetch the
  # current base images,
  # so that the instance names its release although the image never sees
  # `.git`, reads "unknown" rather than a guess when I build without them, and
  # a runtime fix shipped in a base image reaches me.
  #
  # Acceptance criteria:
  # - Dockerfile.release's build stage declares PORTFOLIXIR_VERSION,
  #   PORTFOLIXIR_COMMIT and PORTFOLIXIR_BUILD_DATE, each empty by default,
  #   and sets them as environment for its compile step, after the dependency
  #   steps; the runtime stage names none of them.
  # - docker-compose.yml passes each to the app's build from the environment,
  #   empty when unset (`${NAME:-}`), so a missing one never stops a build.
  # - The home deployment guide's upgrade command (EN, DE) sets all three
  #   from the checkout on the line that builds, with --pull.
  test "the release image takes its version as build arguments the upgrade sets" do
    [build, runtime] = stages("Dockerfile.release")
    names = ~w(PORTFOLIXIR_VERSION PORTFOLIXIR_COMMIT PORTFOLIXIR_BUILD_DATE)

    {deps, [fetched | after_deps]} = Enum.split_while(build, &(not (&1 =~ "mix deps.compile")))

    assert Enum.drop_while(after_deps, &String.starts_with?(&1, "COPY ")) ==
             Enum.map(names, &~s(ARG #{&1}="")) ++
               ["ENV " <> Enum.map_join(names, " ", &"#{&1}=${#{&1}}")] ++
               ["RUN mix compile && mix phx.digest && mix release"]

    for name <- names do
      refute Enum.any?(deps ++ [fetched], &(&1 =~ name)), "#{name} is declared before the deps"
      refute Enum.any?(runtime, &(&1 =~ name)), "#{name} reaches the runtime stage"
    end

    compose = YamlElixir.read_from_file!("docker-compose.yml")
    args = get_in(compose, ["services", "app", "build", "args"])
    assert args == Map.new(names, &{&1, "${#{&1}:-}"})

    command = """
    PORTFOLIXIR_VERSION="$(git describe --tags --exact-match --match '[0-9][0-9][0-9][0-9].*' 2>/dev/null || git rev-parse --abbrev-ref HEAD)" \\
    PORTFOLIXIR_COMMIT="$(git rev-parse HEAD)" \\
    PORTFOLIXIR_BUILD_DATE="$(git log -1 --format=%cs)" \\
    docker compose build --pull
    """

    for guide <- @guides, do: assert(File.read!(guide) =~ command, guide)
  end

  # User story (the 2026-09-24 runtime hotfix; #676):
  # As the maintainer who reviews the toolchain every sprint,
  # I want the version report to print the OTP inside the image the release is
  # built from, next to CI's pin,
  # so that a frozen tag cannot hide an old runtime, which is what reading the
  # tag did.
  #
  # Acceptance criteria:
  # - The report runs the release's build image and prints the OTP_VERSION
  #   file it holds; without Docker it says that it did not read it.
  # - An outdated package or an advisory does not end the report.
  test "the version report reads the OTP inside the release's build image" do
    dir = scratch_dir!("version-report")
    File.mkdir_p!(Path.join(dir, "otp/releases/27"))
    File.write!(Path.join(dir, "otp/releases/27/OTP_VERSION"), "27.0.1.9")

    [["FROM " <> image | _instructions], _runtime] = stages("Dockerfile.release")
    image = String.replace_suffix(image, " AS build", "")

    # `docker run ... -c <script>` runs the script here, where erl's root is
    # the folder above.
    docker = ~S"""
    if [ "$1" = info ]; then exit "$STUB_DOCKER"; fi
    echo "docker $1 $2 $3 $4 $5"
    while [ "$1" != -c ]; do shift; done
    sh -c "$2"
    """

    stubs = %{
      "docker" => docker,
      "erl" => ~s(printf '%s' "$STUB_DIR/otp"\n),
      "mix" => "exit 1\n",
      "npm" => "exit 1\n"
    }

    for {docker_info, says} <- [
          {"0",
           "image: #{image}\ndocker run --rm --entrypoint sh #{image}\n" <>
             "OTP_VERSION inside the image: 27.0.1.9"},
          {"1", "image: #{image}\ndocker is not available: the OTP inside the image was NOT read"}
        ] do
      env = [
        {"PATH", StubCommands.path!(dir, stubs)},
        {"STUB_DIR", dir},
        {"STUB_DOCKER", docker_info}
      ]

      {report, status} =
        System.cmd("bash", ["scripts/version-report.sh"], env: env, stderr_to_stdout: true)

      assert status == 0, report
      assert report =~ says
      assert report =~ "Report complete."
    end
  end

  # User story (ADR-0045 §2; #761):
  # As an operator whose application and companion answer on the network,
  # I want both images to run as a user of their own,
  # so that neither process is root in its container.
  #
  # Acceptance criteria:
  # - The last USER of the runtime stage, which is the one the container
  #   starts as, is the image's own user.
  test "the application's image and the companion's run as a user of their own" do
    for {path, user} <- [{"Dockerfile.release", "portfolixir"}, {"mcp-server/Dockerfile", "node"}] do
      [_build, runtime] = stages(path)
      assert {path, List.last(for "USER " <> name <- runtime, do: name)} == {path, user}
    end
  end

  # User story (E25 S2, F59 and F62):
  # As an operator running the release image beside a database and a companion
  # container,
  # I want the release to start without Erlang distribution, its tree owned by
  # root and not writable by the user it runs as, with the stored logos on a
  # named volume of their own,
  # so that no distribution listener is open to the sibling containers, the
  # running application cannot change its own code, and the logos survive a
  # rebuild and are part of the backup.
  #
  # Acceptance criteria:
  # - The runtime stage sets RELEASE_DISTRIBUTION=none.
  # - No COPY in the runtime stage carries --chown, so the user it runs as,
  #   which the case above holds, owns nothing of the release.
  # - The runtime stage creates the logo directory for the runtime user, names
  #   it in PORTFOLIXIR_LOGO_DIR, and keeps the release's temporary files
  #   outside the release tree (RELEASE_TMP).
  # - docker-compose.yml mounts a named volume at that directory and declares it.
  # - The deployment guide's backup section (EN, DE) covers the volume.
  test "the release runs as a user that cannot write its tree, without distribution" do
    [_build, runtime] = stages("Dockerfile.release")

    env =
      for "ENV " <> pairs <- runtime,
          pair <- String.split(pairs),
          into: %{},
          do: pair |> String.split("=", parts: 2) |> List.to_tuple()

    assert env["RELEASE_DISTRIBUTION"] == "none"

    copies = Enum.filter(runtime, &String.starts_with?(&1, "COPY "))
    assert copies != []
    for copy <- copies, do: refute(copy =~ "--chown", "the runtime user would own: #{copy}")

    logo_dir = "/var/lib/portfolixir/logos"
    assert env["PORTFOLIXIR_LOGO_DIR"] == logo_dir

    assert Enum.any?(
             runtime,
             &(&1 =~ "install -d -o portfolixir -g portfolixir -m 0750 #{logo_dir}")
           )

    assert "WORKDIR /opt/app" in runtime
    assert String.starts_with?(env["RELEASE_TMP"], "/tmp/")

    compose = YamlElixir.read_from_file!("docker-compose.yml")
    assert compose["services"]["app"]["volumes"] == ["portfolixir-logos:#{logo_dir}"]
    assert Map.has_key?(compose["volumes"], "portfolixir-logos")

    for path <- @guides do
      guide = File.read!(path)
      assert guide =~ "portfolixir-logos", path
      assert guide =~ "tar -C #{logo_dir} -cf -", path
    end
  end

  # User story (E25 S8, F58 -- #893):
  # As an operator building the MCP companion's image, or installing the
  # companion on its own,
  # I want the dependency install to run no dependency lifecycle script, as
  # CI's install already runs none,
  # so that a compromised package in the tree cannot execute code in the image
  # build or on my machine merely by being installed.
  #
  # Acceptance criteria:
  # - Every npm install in mcp-server/Dockerfile is `npm ci --ignore-scripts`.
  # - The image is built in two stages, and the runtime stage copies only the
  #   package manifest, the production modules and dist/ from the build: no
  #   source, no compiler, no dev dependency, no install of its own.
  # - mcp-server/.npmrc sets ignore-scripts=true, so an ad-hoc `npm install`
  #   in the companion's folder runs none either.
  # - The documented standalone install (README, CONTRIBUTING, the home
  #   deployment guide in English and German) is
  #   `npm ci --ignore-scripts --prefix mcp-server`.
  test "the MCP image and the documented install run no dependency lifecycle scripts" do
    [build, runtime] = stages("mcp-server/Dockerfile")

    installs = Regex.scan(~r/\bnpm (?:ci|install|i|add)\b.*/, Enum.join(build ++ runtime, "\n"))
    assert installs == [["npm ci --ignore-scripts"]]
    assert "RUN npm run build && npm prune --omit=dev" in build

    assert Enum.filter(runtime, &(&1 =~ ~r/^(COPY|ADD|RUN) /)) == [
             "COPY --from=build /app/package.json ./",
             "COPY --from=build /app/node_modules ./node_modules",
             "COPY --from=build /app/dist ./dist"
           ]

    assert File.read!("mcp-server/.npmrc") =~ ~r/^ignore-scripts=true$/m

    for doc <- ["README.md", "CONTRIBUTING.md" | @guides] do
      text = File.read!(doc)
      assert text =~ "npm ci --ignore-scripts --prefix mcp-server", doc
      refute text =~ "npm install --prefix mcp-server", "#{doc}: still runs install scripts"
    end
  end

  # User story (#1026, Sprint 18 C5, decided by the plan's D-7):
  # As an operator building behind a proxy that re-signs TLS,
  # I want to hand the image builds my proxy's CA without editing a
  # Dockerfile,
  # so that the first package download does not stop the build.
  #
  # Acceptance criteria:
  # - Every step of Dockerfile.release's build stage that downloads (Hex,
  #   then the dependencies) mounts an optional build secret `build_ca` and
  #   sources the script that trusts it first, itself: BuildKit keeps no secret
  #   in its cache key, so a step cached from a build without the secret would
  #   otherwise go on without the CA. Nothing else in the stage points Hex away
  #   from its own bundle. What the script does is image_scripts_test.exs's
  #   subject.
  # - The companion's npm install runs with the secret as an extra CA, in the
  #   same instruction.
  # - No runtime stage trusts the secret: the companion's names it nowhere, and
  #   the release's names it on its apt step alone (#1092), which reads it
  #   where it is mounted. The CA never reaches an image that ships.
  # - The deployment guide (EN, DE) names the secret and how to pass it.
  test "every step that downloads can trust a proxy's CA, and no image keeps it" do
    mount = "--mount=type=secret,id=build_ca"
    [build, runtime] = stages("Dockerfile.release")

    assert "COPY --chmod=0755 docker/trust-build-ca.sh /usr/local/bin/trust-build-ca" in build
    refute Enum.any?(build, &(&1 =~ "HEX_CACERTS_PATH"))

    for download <- ["mix local.hex", "mix deps.get"] do
      assert [step] = Enum.filter(build, &(&1 =~ download)), download
      assert String.starts_with?(step, "RUN #{mount} . /usr/local/bin/trust-build-ca && "), step
    end

    assert [apt_step] = Enum.filter(runtime, &(&1 =~ "build_ca"))
    assert apt_step =~ "sh /run/apt-install.sh ", apt_step
    refute Enum.any?(runtime, &(&1 =~ "trust-build-ca"))

    [companion, companion_runtime] = stages("mcp-server/Dockerfile")

    assert ("RUN #{mount} if [ -s /run/secrets/build_ca ]; then " <>
              "export NODE_EXTRA_CA_CERTS=/run/secrets/build_ca; fi && " <>
              "npm ci --ignore-scripts") in companion

    refute Enum.any?(companion_runtime, &(&1 =~ "build_ca"))

    for guide <- @guides do
      text = File.read!(guide)
      assert text =~ "--secret id=build_ca,src=", guide
      assert text =~ "docker-compose.override.yml", guide
    end
  end

  # User story (#1092, Sprint 19 B2a):
  # As an operator building the release image behind a proxy that only
  # tunnels HTTPS, or on a host whose egress blocks deb.debian.org,
  # I want the image's Debian downloads to take the build CA and mirrors of
  # my choosing, and the guide to give the route,
  # so that the first `apt-get` does not stop the build.
  #
  # Acceptance criteria:
  # - Both stages of Dockerfile.release declare the build arguments
  #   DEBIAN_MIRROR and DEBIAN_SECURITY_MIRROR before their apt step, and
  #   install their Debian packages through one script,
  #   docker/apt-install.sh, in a step that mounts the optional `build_ca`
  #   secret readable by apt's unprivileged downloader and mounts the script
  #   rather than copying it. No other step runs apt-get. What the script does
  #   is image_scripts_test.exs's subject.
  # - The deployment guide (EN, DE) gives the route: both mirrors and the
  #   paths each serves, a CA bundle for a proxy that does not re-sign every
  #   host, written outside the checkout and read there, the host's network
  #   for a proxy on the host's loopback, and the move with docker save and
  #   docker load for the host's platform.
  test "both release stages install their packages through the apt script" do
    for stage <- stages("Dockerfile.release") do
      {before, [step | rest]} = Enum.split_while(stage, &(not (&1 =~ "apt-install")))

      assert String.starts_with?(
               step,
               "RUN --mount=type=secret,id=build_ca,mode=0444 " <>
                 "--mount=type=bind,source=docker/apt-install.sh,target=/run/apt-install.sh " <>
                 "sh /run/apt-install.sh "
             ),
             step

      for arg <- ["ARG DEBIAN_MIRROR", "ARG DEBIAN_SECURITY_MIRROR"], do: assert(arg in before)
      refute Enum.any?(stage, &(&1 =~ "apt-get")), "an apt-get outside the script"
      refute Enum.any?(rest, &(&1 =~ "apt-install")), "a second apt step"
    end

    for guide <- @guides do
      text = Portfolixir.DocsHandbook.text!(guide)

      for fragment <- [
            "--build-arg DEBIAN_MIRROR=http://mirror.example/",
            "DEBIAN_SECURITY_MIRROR",
            "`debian-security`",
            "cat proxy-ca.crt /etc/ssl/certs/ca-certificates.crt > $HOME/build-ca.pem",
            "--secret id=build_ca,src=$HOME/build-ca.pem",
            "file: $HOME/build-ca.pem",
            # What the script refuses: credentials in the authority.
            "`user:password@`",
            "--network host",
            "network: host",
            "--platform linux/",
            "docker save -o",
            "docker load -i"
          ] do
        assert text =~ fragment, "#{guide}: #{fragment}"
      end

      refute text =~ "> build-ca.pem", "#{guide}: the bundle is written into the checkout"

      refute text =~ ~r{/(path/to|pfad/zu)/build-ca\.pem},
             "#{guide}: the bundle under a placeholder path, not where it was written"
    end
  end

  # The stages of a Dockerfile, each the list of its instructions, one line
  # each, the comments left out.
  defp stages(path) do
    path
    |> File.read!()
    |> String.replace(~r/^\s*#.*\n/m, "")
    |> String.replace("\\\n", " ")
    |> String.split("\n", trim: true)
    |> Enum.map(&(&1 |> String.split() |> Enum.join(" ")))
    |> Enum.chunk_while(
      [],
      fn
        "FROM " <> _ = from, [] -> {:cont, [from]}
        "FROM " <> _ = from, stage -> {:cont, Enum.reverse(stage), [from]}
        instruction, stage -> {:cont, [instruction | stage]}
      end,
      &{:cont, Enum.reverse(&1), []}
    )
  end
end
