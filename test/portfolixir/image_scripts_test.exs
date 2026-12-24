defmodule Portfolixir.ImageScriptsTest do
  # The two scripts the steps of Dockerfile.release run, docker/trust-build-ca.sh
  # and docker/apt-install.sh, each from a copy whose paths lie in the test's
  # own folder, the commands it calls replaced: no container, no network,
  # nothing installed. Which step runs one, and with which secret, is
  # images_test.exs's subject.
  use ExUnit.Case, async: true

  import Portfolixir.ScratchDir, only: [scratch_dir!: 1]

  alias Portfolixir.StubCommands

  # User story (#1136, Sprint 20 Lane M):
  # As an operator building the release image behind a proxy that re-signs
  # TLS,
  # I want the build CA trusted in the step that sources the script and in
  # no other,
  # so that no later step of the build stage trusts it, and no layer, build
  # cache entry or `--target build` image carries it.
  #
  # Acceptance criteria:
  # - With the secret, docker/trust-build-ca.sh adds the CA to the stage's
  #   store and points Hex at that store, so the step's downloads trust it
  #   (#1026).
  # - When the step's shell exits, the CA is taken out again and the store is
  #   rebuilt fresh, so no file holds the CA when the step's layer is written.
  # - The step keeps its own exit status. A CA that cannot be taken out fails
  #   a step that would have passed, with one line that says so.
  # - Without the secret the script adds nothing and arms nothing.
  test "the build CA is trusted for the step that sources the script and taken out when it ends" do
    # What either run leaves behind, whatever the step did.
    after_step = %{output: "", local: [], store: "synthetic system store\n", ca_elsewhere: []}

    trusted = %{
      during: "hex=<dir>/certs/ca-certificates.crt store_has_ca=1",
      calls: ["update-ca-certificates", "update-ca-certificates --fresh"]
    }

    plain = %{during: "hex= store_has_ca=0", calls: []}

    for {what, step, status} <- [
          {"a step that passes", "true", 0},
          {"a step that fails", "false", 1},
          {"a step that exits", "exit 3", 3}
        ],
        {secret, ca?, during} <- [{"with the secret", true, trusted}, {"without", false, plain}] do
      row = "#{what}, #{secret}"
      expected = after_step |> Map.merge(during) |> Map.put(:status, status)
      assert {row, run_trust_build_ca(ca: ca?, step: step)} == {row, expected}
    end

    stuck = run_trust_build_ca(ca: true, step: "true", fail_fresh: true)
    assert stuck.status != 0
    assert [line] = String.split(stuck.output, "\n", trim: true)
    assert line =~ "trust-build-ca"
    assert line =~ "build CA"

    assert run_trust_build_ca(ca: true, step: "exit 3", fail_fresh: true).status == 3
  end

  # Sources docker/trust-build-ca.sh as a step of Dockerfile.release does,
  # from a copy whose secret, local CA directory and system store point into
  # a directory of the test's own, with an update-ca-certificates stub ahead
  # on PATH. The stub records its arguments and rebuilds the store from a
  # synthetic system bundle and every local .crt, as Debian's does; told to,
  # it fails on --fresh. The step records what it sees, then runs `step`.
  defp run_trust_build_ca(opts) do
    dir = scratch_dir!("trust-build-ca")
    local = Path.join(dir, "local")
    store = Path.join(dir, "certs/ca-certificates.crt")
    secret = Path.join(dir, "build_ca")
    log = Path.join(dir, "calls.log")
    seen = Path.join(dir, "seen")
    script = Path.join(dir, "trust-build-ca")

    for path <- [local, Path.dirname(store)], do: File.mkdir_p!(path)
    File.write!(store, "synthetic system store\n")
    if opts[:ca], do: File.write!(secret, "synthetic CA\n")

    File.write!(
      script,
      "docker/trust-build-ca.sh"
      |> File.read!()
      |> String.replace("/run/secrets/build_ca", secret)
      |> String.replace("/usr/local/share/ca-certificates/", local <> "/")
      |> String.replace("/etc/ssl/certs/ca-certificates.crt", store)
    )

    stub = ~S"""
    echo "update-ca-certificates $*" >>"$STUB_LOG"
    if [ "$*" = "--fresh" ] && [ -n "${STUB_FAIL_FRESH:-}" ]; then
      exit 1
    fi
    {
      echo "synthetic system store"
      for crt in "$STUB_LOCAL"/*.crt; do
        if [ -f "$crt" ]; then cat "$crt"; fi
      done
    } >"$STUB_STORE"
    """

    record =
      ~S[echo "hex=${HEX_CACERTS_PATH:-} store_has_ca=$(grep -c 'synthetic CA' "$STUB_STORE")" >"$STUB_SEEN"]

    env = [
      {"PATH", StubCommands.path!(dir, %{"update-ca-certificates" => stub})},
      {"STUB_LOG", log},
      {"STUB_LOCAL", local},
      {"STUB_STORE", store},
      {"STUB_SEEN", seen},
      {"STUB_FAIL_FRESH", if(opts[:fail_fresh], do: "1")},
      {"HEX_CACERTS_PATH", nil}
    ]

    {output, status} =
      System.cmd("sh", ["-c", ". #{script} && #{record} && #{opts[:step]}"],
        env: env,
        stderr_to_stdout: true
      )

    ca_elsewhere =
      for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
          path != secret,
          File.regular?(path),
          File.read!(path) =~ "synthetic CA",
          do: path

    %{
      status: status,
      output: output,
      during: seen |> File.read!() |> String.replace(dir, "<dir>") |> String.trim(),
      calls: log |> StubCommands.calls() |> Enum.map(&String.trim/1),
      local: File.ls!(local),
      store: File.read!(store),
      ca_elsewhere: ca_elsewhere
    }
  end

  # The sources a Debian bookworm image ships, in deb822 form, and the same
  # two archives in the one-line form of sources.list.
  @debian_sources """
  Types: deb
  URIs: http://deb.debian.org/debian
  Suites: bookworm bookworm-updates
  Components: main
  Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg

  Types: deb
  URIs: http://deb.debian.org/debian-security
  Suites: bookworm-security
  Components: main
  Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg
  """

  @debian_list """
  deb http://deb.debian.org/debian bookworm main
  deb http://deb.debian.org/debian-security bookworm-security main
  """

  # User story (#1092, Sprint 19 B2a): the spec's matrix, run on the apt
  # script itself with apt-get and rm stubbed and every path it touches moved
  # into the test's own directory -- no network, nothing installed and
  # nothing removed outside that directory.
  #
  # Acceptance criteria:
  # - No input, or empty ones: apt-get update, then apt-get install -y
  #   --no-install-recommends, then the lists are removed, with no APT_CONFIG
  #   and no proxy variable added, on the image's own sources.
  # - A mirror: apt reads, through APT_CONFIG, copies of both source forms in
  #   which DEBIAN_MIRROR's base replaces http://deb.debian.org for debian and
  #   DEBIAN_SECURITY_MIRROR's (DEBIAN_MIRROR's when empty) for
  #   debian-security, each in the scheme written.
  # - The secret: the sources that name deb.debian.org move to https, and apt
  #   verifies against the secret where it is mounted; nothing else holds its
  #   content.
  # - With any input, HTTP_PROXY, HTTPS_PROXY and NO_PROXY reach apt in lower
  #   case, the only spelling apt reads, and a lower-case value already set is
  #   kept.
  # - A mirror that is not an http(s) base URL, that names its archive path,
  #   or that carries credentials stops the step before apt with one line;
  #   so does an https mirror with neither the secret nor a CA store.
  # - The image's own sources are never changed, and the copy is gone after.
  test "the apt script follows the build's CA and mirror inputs" do
    proxies = "http_proxy=http://proxy.example:3128 https_proxy=http://proxy.example:3128"

    plain = run_apt_install(proxy: true)
    assert plain.status == 0, plain.output
    assert plain.apt_config == nil
    assert plain.lists == []

    assert plain.calls == [
             "apt-get update",
             "APT_CONFIG=",
             "http_proxy= https_proxy= no_proxy=",
             "apt-get install -y --no-install-recommends pkg-a pkg-b",
             "APT_CONFIG=",
             "http_proxy= https_proxy= no_proxy=",
             "rm -rf <dir>/lists/marker"
           ]

    assert run_apt_install(mirror: "", security: "", proxy: true).calls == plain.calls

    mirror = run_apt_install(mirror: "http://mirror.example/", proxy: true)
    assert mirror.status == 0, mirror.output
    assert "#{proxies} no_proxy=mirror.lan" in mirror.calls
    assert mirror.lists == []
    refute mirror.apt_config =~ "CAInfo"

    for form <- [mirror.one_line, mirror.deb822] do
      assert form =~ ~r{http://mirror\.example/debian\s}
      assert form =~ ~r{http://mirror\.example/debian-security\s}
      refute form =~ "deb.debian.org"
    end

    preset = run_apt_install(mirror: "http://mirror.example/", proxy: true, preset: true)
    assert preset.status == 0, preset.output

    assert ("http_proxy=http://preset.example:8080 https_proxy=http://preset.example:8080 " <>
              "no_proxy=preset.lan") in preset.calls

    https_store = run_apt_install(mirror: "https://mirror.example/", system_ca: true)
    assert https_store.status == 0, https_store.output
    assert https_store.deb822 =~ "URIs: https://mirror.example/debian-security\n"

    https_bare = run_apt_install(mirror: "https://mirror.example/")
    assert https_bare.status == 2
    assert https_bare.calls == []
    assert [line] = String.split(https_bare.output, "\n", trim: true)
    assert line =~ "build_ca"

    ca = run_apt_install(ca: true, proxy: true)
    assert ca.status == 0, ca.output
    assert "#{proxies} no_proxy=mirror.lan" in ca.calls
    assert ca.apt_config =~ ~s(Acquire::https::CAInfo "#{ca.secret}";)

    for form <- [ca.one_line, ca.deb822] do
      assert form =~ ~r{https://deb\.debian\.org/debian\s}
      assert form =~ ~r{https://deb\.debian\.org/debian-security\s}
      refute form =~ "http://"
    end

    kept = run_apt_install(ca: true, mirror: "http://mirror.example/pub//")
    assert kept.status == 0, kept.output
    assert kept.deb822 =~ "URIs: http://mirror.example/pub/debian\n"
    assert kept.deb822 =~ "URIs: http://mirror.example/pub/debian-security\n"
    assert kept.apt_config =~ ~s(Acquire::https::CAInfo "#{kept.secret}";)

    split =
      run_apt_install(
        ca: true,
        mirror: "http://mirror.example/",
        security: "https://security.example/"
      )

    assert split.status == 0, split.output
    assert split.one_line =~ "deb http://mirror.example/debian bookworm main\n"
    assert split.one_line =~ "deb https://security.example/debian-security bookworm-security"

    security_only = run_apt_install(ca: true, security: "http://security.example/")
    assert security_only.status == 0, security_only.output
    assert security_only.deb822 =~ "URIs: https://deb.debian.org/debian\n"
    assert security_only.deb822 =~ "URIs: http://security.example/debian-security\n"

    for {variable, value, says} <- [
          {:mirror, "ftp://mirror.example/", "http:// or https://"},
          {:mirror, "mirror.example", "http:// or https://"},
          {:mirror, "https://", "http:// or https://"},
          {:mirror, "https://a|b/", "character"},
          {:mirror, "https://user:token@mirror.example/", "credentials"},
          {:mirror, "http://ftp.example.org/debian/", "http://ftp.example.org/"},
          {:mirror, "http://ftp.example.org/debian", "http://ftp.example.org/"},
          {:mirror, "http://ftp.example.org/debian-security/", "http://ftp.example.org/"},
          {:security, "http://ftp.example.org/debian-security", "http://ftp.example.org/"},
          {:security, "http://user@security.example/", "credentials"}
        ] do
      result = run_apt_install([{variable, value}])
      name = if variable == :mirror, do: "DEBIAN_MIRROR", else: "DEBIAN_SECURITY_MIRROR"
      assert result.status == 2, value
      assert result.calls == [], value
      assert [line] = String.split(result.output, "\n", trim: true), value
      assert line =~ name, value
      assert line =~ says, value
    end

    for result <- [plain, mirror, preset, https_store, ca, kept, split, security_only] do
      assert result.left_behind == []
      assert result.own == {@debian_list, @debian_sources}
      assert result.secret_elsewhere == []
    end
  end

  # Runs docker/apt-install.sh from a copy whose apt directory, secret, CA
  # store and package lists point into a directory of the test's own, with two
  # stubs ahead on PATH. apt-get records its arguments, APT_CONFIG and the
  # lower-case proxy variables, and copies exactly the source list and the
  # source parts APT_CONFIG names; rm records its arguments and removes only
  # inside that directory.
  defp run_apt_install(inputs) do
    dir = scratch_dir!("apt-install")
    etc = Path.join(dir, "etc/apt")
    tmp = Path.join(dir, "tmp")
    seen = Path.join(dir, "seen")
    lists = Path.join(dir, "lists")
    log = Path.join(dir, "calls.log")
    secret = Path.join(dir, "build_ca")
    system_ca = Path.join(dir, "system-ca.crt")
    script = Path.join(dir, "apt-install.sh")

    for path <- [Path.join(etc, "sources.list.d"), tmp, seen, lists],
        do: File.mkdir_p!(path)

    File.write!(Path.join(etc, "sources.list"), @debian_list)
    File.write!(Path.join(etc, "sources.list.d/debian.sources"), @debian_sources)
    File.write!(Path.join(lists, "marker"), "")
    if inputs[:ca], do: File.write!(secret, "synthetic CA\n")
    if inputs[:system_ca], do: File.write!(system_ca, "synthetic store\n")

    File.write!(
      script,
      "docker/apt-install.sh"
      |> File.read!()
      |> String.replace("/etc/apt/", etc <> "/")
      |> String.replace("/run/secrets/build_ca", secret)
      |> String.replace("/etc/ssl/certs/ca-certificates.crt", system_ca)
      |> String.replace("/var/lib/apt/lists/", lists <> "/")
    )

    apt_get = ~S"""
    set -eu
    {
      echo "apt-get $*"
      echo "APT_CONFIG=${APT_CONFIG:-}"
      echo "http_proxy=${http_proxy:-} https_proxy=${https_proxy:-} no_proxy=${no_proxy:-}"
    } >>"$STUB_LOG"
    if [ -n "${APT_CONFIG:-}" ]; then
      cp "$APT_CONFIG" "$STUB_SEEN/apt.conf"
      list=$(sed -n 's/^Dir::Etc::SourceList "\(.*\)";$/\1/p' "$APT_CONFIG")
      parts=$(sed -n 's/^Dir::Etc::SourceParts "\(.*\)";$/\1/p' "$APT_CONFIG")
      cp "$list" "$STUB_SEEN/sources.list"
      cat "$parts"/*.sources >"$STUB_SEEN/parts"
    fi
    """

    rm = ~S"""
    echo "rm $*" >>"$STUB_LOG"
    for arg in "$@"; do
      case "$arg" in
        "$STUB_DIR"/*) command -p rm -rf -- "$arg" ;;
      esac
    done
    """

    proxy = fn value -> if inputs[:proxy], do: value end
    preset = fn value -> if inputs[:preset], do: value end

    env = [
      {"PATH", StubCommands.path!(dir, %{"apt-get" => apt_get, "rm" => rm})},
      {"TMPDIR", tmp},
      {"STUB_DIR", dir},
      {"STUB_LOG", log},
      {"STUB_SEEN", seen},
      {"DEBIAN_MIRROR", inputs[:mirror]},
      {"DEBIAN_SECURITY_MIRROR", inputs[:security]},
      {"HTTP_PROXY", proxy.("http://proxy.example:3128")},
      {"HTTPS_PROXY", proxy.("http://proxy.example:3128")},
      {"NO_PROXY", proxy.("mirror.lan")},
      {"http_proxy", preset.("http://preset.example:8080")},
      {"https_proxy", preset.("http://preset.example:8080")},
      {"no_proxy", preset.("preset.lan")},
      {"APT_CONFIG", nil}
    ]

    {output, status} =
      System.cmd("sh", [script, "pkg-a", "pkg-b"], env: env, stderr_to_stdout: true)

    read_if_there = fn path -> if File.exists?(path), do: File.read!(path) end
    apt_config = read_if_there.(Path.join(seen, "apt.conf"))

    # The source list and parts APT_CONFIG names are the step's own copies.
    if apt_config do
      work = Regex.escape(tmp) <> "/[^/]+"
      assert apt_config =~ ~r/^Dir::Etc::SourceList "#{work}\/sources\.list";$/m
      assert apt_config =~ ~r/^Dir::Etc::SourceParts "#{work}\/sources\.list\.d";$/m
    end

    secret_elsewhere =
      for path <- Path.wildcard(Path.join(dir, "**/*"), match_dot: true),
          path != secret,
          File.regular?(path),
          File.read!(path) =~ "synthetic CA",
          do: path

    %{
      status: status,
      output: output,
      secret: secret,
      calls: log |> StubCommands.calls() |> Enum.map(&String.replace(&1, dir, "<dir>")),
      apt_config: apt_config,
      one_line: read_if_there.(Path.join(seen, "sources.list")),
      deb822: read_if_there.(Path.join(seen, "parts")),
      lists: File.ls!(lists),
      left_behind: File.ls!(tmp),
      own:
        {File.read!(Path.join(etc, "sources.list")),
         File.read!(Path.join(etc, "sources.list.d/debian.sources"))},
      secret_elsewhere: secret_elsewhere
    }
  end
end
