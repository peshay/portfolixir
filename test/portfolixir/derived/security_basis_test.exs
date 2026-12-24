defmodule Portfolixir.Derived.SecurityBasisTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 2,
      create_security!: 1,
      put_quote!: 3,
      split_row!: 4
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Ledger.Transaction

  defp security!(name), do: create_security!(name: name, ticker: nil)

  defp version(%Security{id: id}), do: DataVersion.current(DataVersion.security_basis(id))

  # The bases, of those named in `bases`, whose version moved in `write`.
  defp moved(bases, write) do
    before = Map.new(bases, fn {name, basis} -> {name, DataVersion.current(basis)} end)
    write.()
    for {name, basis} <- bases, DataVersion.current(basis) > before[name], do: name
  end

  # User story (2026-09-23, issue #825, ADR-0047 §8, ADR-0039 §2 / C3):
  # As the maintainer of the derived-value layer,
  # I want a per-security data-version basis that every write feeding one
  # security's own series bumps,
  # so that a memo of a security's metrics could be invalidated even for a
  # security no portfolio has ever held (a benchmark, a watch-only candidate).
  test "a security and a portfolio with one number have a basis each" do
    refute DataVersion.security_basis(42) == DataVersion.portfolio_basis(42)
  end

  # Acceptance criteria:
  # - A quote write for a security nobody ever transacted bumps its basis,
  #   and no other security's.
  # - The portfolio bases (and the global basis) still bump as before.
  test "a quote moves its security's basis, its holders' and the global one, no other" do
    [holder, bystander] = for name <- ["Holder", "Bystander"], do: base_world(name: name)
    [held, watched] = for name <- ["Held AG", "Benchmark Index Fund"], do: security!(name)
    buy!(holder, held)

    bases = [
      held: DataVersion.security_basis(held.id),
      watched: DataVersion.security_basis(watched.id),
      holder: DataVersion.portfolio_basis(holder.portfolio.id),
      bystander: DataVersion.portfolio_basis(bystander.portfolio.id),
      global: DataVersion.global_basis()
    ]

    assert moved(bases, fn -> put_quote!(held, ~D[2024-03-01], "11") end) ==
             [:held, :holder, :global]

    assert moved(bases, fn -> put_quote!(watched, ~D[2024-03-01], "101.5") end) ==
             [:watched, :global]
  end

  # Acceptance criteria:
  # - A split booked for the security, and an edit of the security itself,
  #   bump its basis; a write that feeds no security's own data does not.
  test "a split and an edit move their security's basis alone, a new portfolio moves none" do
    world = base_world()
    [own, other] = for name <- ["Own AG", "Other AG"], do: security!(name)
    buy!(world, own)

    bases = [
      own: DataVersion.security_basis(own.id),
      other: DataVersion.security_basis(other.id)
    ]

    for {write, run, moves} <- [
          {"a split", fn -> split_row!(world.portfolio, own, ~D[2026-02-02], {2, 1}) end, [:own]},
          {"an edit",
           fn ->
             {:ok, _} = Catalog.update_security(Actor.owner_ui(), own, %{name: "Own Works AG"})
           end, [:own]},
          {"a new portfolio", fn -> base_world(name: "Unrelated") end, []}
        ] do
      assert {write, moved(bases, run)} == {write, moves}
    end
  end

  # The cycles read (`security_cycles`, ADR-0060 §10) reads the security's
  # halving events under its own basis, so a halving is security data; every
  # other event kind stays knowledge that feeds no figure.
  test "a halving the chain reader writes bumps its security's basis" do
    {:ok, security} =
      Catalog.update_security(Actor.owner_ui(), security!("Halving AG"), %{
        halving_chain: :bitcoin
      })

    before = version(security)

    {:ok, _event} =
      Events.put_chain_halving(
        Actor.system_job("chain_read"),
        security.id,
        :bitcoin,
        1_050_000,
        %{
          date: ~D[2028-04-10],
          date_end: ~D[2028-04-20],
          timing: :window,
          confirmed: false,
          source_quality: :unverified,
          checked_at: ~D[2026-11-13],
          machine_generated: false
        },
        today: ~D[2026-11-13]
      )

    assert version(security) > before
  end

  # Acceptance criteria:
  # - A write that cannot be placed at a security widens to every security,
  #   so that no memo outlives it.
  test "a write names the securities it feeds, or all where it cannot be placed" do
    for {write, type, record, securities} <- [
          {"a trade", "transaction", %Transaction{security_id: 3}, [3]},
          {"a cash-only booking", "transaction", %Transaction{security_id: nil}, []},
          {"a booking without its fields", "transaction", %{id: nil}, :all},
          {"a security", "security", %Security{id: 5}, [5]},
          {"a bulk write", "security", %{id: nil, security_ids: [3, 1, 3]}, [1, 3]},
          {"a security without its number", "security", %{id: nil}, :all},
          {"a halving", "security_event", %SecurityEvent{kind: :halving, security_id: 7}, [7]},
          {"another event", "security_event", %SecurityEvent{kind: :earnings, security_id: 7},
           []},
          {"a portfolio", "portfolio", %{id: 1}, []},
          {"a type nobody classified", "a_write_kind_nobody_classified", %{id: 1}, :all}
        ] do
      assert {write, BlastRadius.securities_for_write(type, record)} == {write, securities}
    end

    assert BlastRadius.securities_for_quote(7) == [7]
    assert BlastRadius.securities_for_quote(nil) == :all
  end
end
