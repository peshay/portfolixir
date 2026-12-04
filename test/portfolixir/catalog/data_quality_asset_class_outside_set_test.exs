defmodule Portfolixir.Catalog.DataQualityAssetClassOutsideSetTest do
  # --- S35 L2 begin ---
  # #1494 (N-06 of the security review of 2026-11-11): the read-only check of
  # the securities whose stored asset class is none of the classes, the rows
  # a move onto a group node stored before the refusal. Listed, never
  # rewritten. Every name is invented.
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Repo

  defp security!(name, attrs \\ %{}) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{name: name, currency_code: "EUR", asset_class: "equity"}, attrs)
      )

    security
  end

  # A row stored as the bulk move stored it before #1494: the class written
  # past the changeset, under an actor, as the guard-armed table requires.
  defp store_class!(security, code) do
    {:ok, _} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.update_all(
          from(s in Security, where: s.id == ^security.id),
          set: [asset_class: code]
        )
      end)

    Repo.get!(Security, security.id)
  end

  defp names(rows), do: rows |> Enum.map(& &1.security.name) |> Enum.sort()

  # User story (#1494):
  # As the operator and as the agent working the catalog,
  # I want every security whose stored asset class is none of the classes
  # in one data-quality set,
  # so that a group's key stored by a move before the refusal is named and
  # I set each one's class myself.
  #
  # Acceptance criteria:
  # - The set holds a security stored with a group's key
  #   (leverage_products, investment_products) or any other code outside
  #   the set, benchmark and retired ones included: the stored value is
  #   wrong whatever the flags.
  # - A security with a class of the set, or none (automatic), is not in it.
  # - Its count is its list's length; reading it rewrites nothing.
  test "asset_class_outside_set holds the securities stored with a code outside the set" do
    lever = store_class!(security!("Kestrel Turbo"), "leverage_products")
    store_class!(security!("Ostsee Express", %{is_retired: true}), "investment_products")
    store_class!(security!("Harbor Index Line", %{is_benchmark: true}), "not_a_class")
    security!("Arbolia")
    security!("Unsorted Line", %{asset_class: nil, name: "Unsorted Line"})

    assert "asset_class_outside_set" in DataQuality.ids()
    assert DataQuality.valid?("asset_class_outside_set")
    assert DataQuality.list_opts("asset_class_outside_set") == []

    assert names(DataQuality.list("asset_class_outside_set")) ==
             ["Harbor Index Line", "Kestrel Turbo", "Ostsee Express"]

    assert DataQuality.count("asset_class_outside_set") == 3

    # Rows loaded without the query half: the in-memory half alone.
    rows = Catalog.list_securities_with_metrics()

    assert names(DataQuality.refine(rows, "asset_class_outside_set")) ==
             ["Harbor Index Line", "Kestrel Turbo", "Ostsee Express"]

    # Listed, never rewritten.
    reread = Repo.get!(Security, lever.id)
    assert reread.asset_class == "leverage_products"
    assert reread.updated_at == lever.updated_at
  end

  # User story (#1494):
  # As the agent refining a list of rows by the check, some of them rows
  # that name no security,
  # I want a row without a security to be no finding,
  # so that the check names only securities whose stored class is wrong,
  # as currency_mismatch and two_scales do.
  #
  # Acceptance criteria:
  # - A row with no security is not in the set; one with a security stored
  #   outside the set beside it still is.
  test "asset_class_outside_set finds nothing in a row without a security" do
    store_class!(security!("Kestrel Turbo"), "leverage_products")
    [row] = Catalog.list_securities_with_metrics()

    assert DataQuality.refine([%{}], "asset_class_outside_set") == []
    assert DataQuality.refine([%{}, row], "asset_class_outside_set") == [row]
  end

  # --- S35 L2 end ---
end
