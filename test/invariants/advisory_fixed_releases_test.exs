defmodule Portfolixir.Invariants.AdvisoryFixedReleasesTest do
  use ExUnit.Case, async: true

  alias Mix.Dep.Lock

  # User story (2026-10-12 security review triage, H28 and T-11):
  # As the operator who never reads the code,
  # I want a meta-test that fails when the money library every figure runs
  # on is not declared in mix.exs, or when the lock falls below the release
  # that fixed a published advisory on the HTTP server or the cookie signer,
  # so that Dependabot can propose the moves and a downgrade cannot reopen a
  # fixed advisory unnoticed.
  #
  # Acceptance criteria:
  # - mix.exs declares decimal, and what it asks of each package below admits
  #   the fixed release and none before it, so a floor that moves up moves the
  #   requirement with it.
  # - mix.lock holds bandit, plug_crypto and decimal at or above the releases
  #   that fixed their advisories; the floors move up, never down.
  # - The test reads the manifests, not the running VM, so it holds in every
  #   environment the suite runs in.

  # The release that fixed the newest published advisory on each package, as
  # the advisory feed names it. A later advisory moves its floor up.
  @floors %{bandit: "1.14.0", plug_crypto: "2.2.1", decimal: "3.1.2"}

  test "mix.exs declares decimal, and no requirement admits a release before the fix" do
    declared =
      for dependency <- Mix.Project.config()[:deps],
          is_map_key(@floors, elem(dependency, 0)),
          into: %{},
          do: {elem(dependency, 0), elem(dependency, 1)}

    assert is_map_key(declared, :decimal), "mix.exs does not declare decimal"

    for {package, requirement} <- declared do
      assert loose(requirement, @floors[package]) == nil,
             "#{package} is asked for as #{inspect(requirement)}, which " <>
               "#{loose(requirement, @floors[package])}"
    end
  end

  test "a requirement that lags behind its floor is named with what it admits" do
    for requirement <- ["~> 3.1.2", ">= 3.1.2 and < 4.0.0", "== 3.1.2", "~> 3.1.2 or ~> 4.0"],
        do: assert(loose(requirement, "3.1.2") == nil, requirement)

    for {requirement, floor, problem} <- [
          {"~> 3.1.2", "3.1.3", "admits 3.1.2"},
          {"~> 3.1.2", "3.2.1", "refuses the fixed release 3.2.1"},
          {"~> 3.1", "3.1.2", "admits 3.1.0"},
          {">= 3.1.1", "3.1.2", "admits 3.1.1"},
          {"~> 2.0 or ~> 3.1.2", "3.1.2", "admits 2.0.0"},
          {">= 0.0.0", "3.1.2", "admits 0.0.0"},
          {">= 3.1.2-rc.0", "3.1.2", "admits 3.1.2-rc.0"}
        ],
        do: assert(loose(requirement, floor) == problem, requirement)
  end

  test "the lock holds every package at or above the release that fixed its advisory" do
    lock = Lock.read()

    for {package, floor} <- @floors do
      locked = locked_version(lock, package)
      assert locked, "#{package} is not in mix.lock"

      assert Version.compare(locked, floor) in [:eq, :gt],
             "#{package} is locked at #{locked}, below the fixed release #{floor}"
    end
  end

  # What a requirement does wrong for a package fixed in `floor`, or nil. A
  # release before the floor is any with a lower number, published or not: the
  # advisory feed is not asked here.
  defp loose(requirement, floor) do
    %Version{major: major, minor: minor, patch: patch} = Version.parse!(floor)

    before =
      for x <- 0..major,
          y <- 0..max(minor, 20),
          z <- 0..max(patch, 20),
          Version.compare("#{x}.#{y}.#{z}", floor) == :lt do
        "#{x}.#{y}.#{z}"
      end

    admitted = Enum.find(before ++ ["#{floor}-rc.0"], &Version.match?(&1, requirement))

    cond do
      not Version.match?(floor, requirement) -> "refuses the fixed release #{floor}"
      admitted -> "admits #{admitted}"
      true -> nil
    end
  end

  defp locked_version(lock, package) do
    case Map.get(lock, package) do
      {:hex, ^package, version, _hash, _managers, _deps, _repo, _outer_hash} -> version
      {:hex, ^package, version, _hash, _managers, _deps, _repo} -> version
      _other -> nil
    end
  end
end
