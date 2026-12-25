defmodule Portfolixir.Tax.AllowanceOrdersTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 3]
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Journal
  alias Portfolixir.Tax

  # User story (2026-07-25, ADR-0031, story 19.2):
  # As a local portfolio maintainer,
  # I want the Freistellungsauftrag I instructed per institution and year to be
  # recorded data,
  # so that what the bank actually applied can be compared against what I asked
  # for.
  #
  # Acceptance criteria:
  # - AC-5: one order per (holder, institution, tax_year), amount >= 0.
  # - AC-6: every order write is journaled.
  # - §5a: "comdirect" and "Comdirect" are the SAME order — a case split would
  #   make story 19.4 report a missing instruction that is not missing.

  test "an order is recorded, replaced and deleted, every write journaled" do
    owner = Actor.owner_ui()

    sent = %{
      holder: "Owner",
      institution: "Order Bank",
      tax_year: 2026,
      amount_granted: Decimal.new("801.00")
    }

    {:ok, first} = Tax.put_allowance_order(owner, sent)
    assert [stored] = Tax.list_allowance_orders()
    assert stored.id == first.id

    assert Map.take(stored, [:holder, :institution, :tax_year]) ==
             Map.delete(sent, :amount_granted)

    assert_decimal(stored.amount_granted, sent.amount_granted, "the order's amount")

    {:ok, second} = Tax.put_allowance_order(owner, %{sent | amount_granted: "1000.00"})
    assert second.id == first.id
    assert [replaced] = Tax.list_allowance_orders()
    assert_decimal(replaced.amount_granted, "1000.00", "the replaced order's amount")

    {:ok, _deleted} = Tax.delete_allowance_order(owner, second)
    assert Tax.list_allowance_orders() == []

    {:ok, third} = Tax.put_allowance_order(owner, sent)
    assert {:ok, %{id: id}} = Tax.delete_allowance_order(owner, third.id)
    assert id == third.id
    assert Tax.delete_allowance_order(owner, third.id) == {:error, :not_found}

    assert [resource_type: "allowance_order"]
           |> Journal.list_entries()
           |> Enum.map(& &1.operation)
           |> Enum.sort() == [:create, :create, :delete, :delete, :update]

    assert_raise Postgrex.Error, ~r/requires a journal actor/, fn ->
      Repo.insert!(struct!(Tax.AllowanceOrder, sent))
    end
  end

  # §5a: the binding identity rule stories 19.3-19.5 inherit.
  test "an institution typed in another case updates the same order" do
    {:ok, first} =
      Tax.put_allowance_order(Actor.owner_ui(), %{
        holder: "Owner",
        institution: "comdirect",
        tax_year: 2026,
        amount_granted: Decimal.new("801.00")
      })

    {:ok, second} =
      Tax.put_allowance_order(Actor.owner_ui(), %{
        holder: "OWNER",
        institution: "Comdirect",
        tax_year: 2026,
        amount_granted: Decimal.new("1000.00")
      })

    assert second.id == first.id
    assert Decimal.equal?(second.amount_granted, Decimal.new("1000.00"))
    assert length(Tax.list_allowance_orders()) == 1

    # The operator's capitalisation is theirs — matching folds case, storage
    # does not.
    assert second.institution == "Comdirect"
    assert Enum.map(Tax.list_allowance_orders(institution: "COMDIRECT"), & &1.id) == [first.id]
  end

  test "internal whitespace is collapsed and an empty institution is rejected" do
    {:ok, order} =
      Tax.put_allowance_order(Actor.owner_ui(), %{
        holder: " Owner ",
        institution: "Order   Bank  AG",
        tax_year: 2026,
        amount_granted: Decimal.new("500.00")
      })

    assert order.holder == "Owner"
    assert order.institution == "Order Bank AG"

    assert {:error, changeset} =
             Tax.put_allowance_order(Actor.owner_ui(), %{
               holder: "Owner",
               institution: "  ",
               tax_year: 2026,
               amount_granted: Decimal.new("500.00")
             })

    assert %{institution: [_ | _]} = errors_on(changeset)
  end

  # User story:
  # As the operator or the agent recording what a bank was told,
  # I want an order no bank could have been given refused on its field,
  # so that no statement is compared with it.
  #
  # Acceptance criteria:
  # - Each refusal names its field alone, and nothing is stored.
  # - A bank or a year no column can hold is refused before the stored order is
  #   looked up.
  test "a refused order names its field and stores nothing" do
    order = %{
      holder: "Owner",
      institution: "Order Bank",
      tax_year: 2026,
      amount_granted: "100.00"
    }

    for {row, sent, errors} <- [
          {"a negative amount", %{amount_granted: "-1.00"},
           %{amount_granted: ["must not be negative"]}},
          {"a bank with a NUL", %{institution: "\u0000"},
           %{institution: ["must not contain control characters or line breaks"]}},
          {"a year past int4", %{tax_year: 99_999_999_999},
           %{tax_year: ["must be less than or equal to 2200"]}}
        ] do
      assert {:error, changeset} =
               Tax.put_allowance_order(Actor.owner_ui(), Map.merge(order, sent)),
             row

      assert {row, errors_on(changeset)} == {row, errors}
    end

    assert Tax.list_allowance_orders() == []
  end

  test "orders of different years and banks stand side by side, and the filters find them" do
    for {institution, year} <- [
          {"Order Bank A", 2025},
          {"Order Bank A", 2026},
          {"Order Bank B", 2026}
        ] do
      allowance_order!("Owner", institution, year, "300.00")
    end

    for {filters, found} <- [
          {[holder: "Owner"],
           [{"Order Bank A", 2026}, {"Order Bank B", 2026}, {"Order Bank A", 2025}]},
          {[holder: "Owner", tax_year: 2026], [{"Order Bank A", 2026}, {"Order Bank B", 2026}]},
          {[institution: "order bank a"], [{"Order Bank A", 2026}, {"Order Bank A", 2025}]},
          {[tax_year: 2024], []},
          {[holder: "Guest"], []}
        ] do
      assert {filters,
              Enum.map(Tax.list_allowance_orders(filters), &{&1.institution, &1.tax_year})} ==
               {filters, found}
    end
  end
end
