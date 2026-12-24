defmodule Portfolixir.Portfolios.CashAccountTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures, only: [base_world: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  # User story (ADR-0009):
  # As a local portfolio maintainer with overdraft, Lombard and reserve
  # accounts,
  # I want to say what each cash account is to me,
  # so that only genuine spendable cash counts as deployable.
  #
  # Acceptance criteria:
  # - An account is free cash until I say otherwise, and takes either of the
  #   two other roles.
  # - A role the app does not know, or none, is refused.
  test "the liquidity role is free cash until another of the three is chosen" do
    %{cash: cash} = base_world()
    choose = &Portfolios.update_cash_account(Actor.owner_ui(), cash, %{"liquidity_role" => &1})

    assert CashAccount.liquidity_roles() == ~w(free_cash credit_line reserve)
    assert cash.liquidity_role == "free_cash"

    for role <- ~w(credit_line reserve) do
      assert {:ok, %{liquidity_role: ^role}} = choose.(role)
    end

    for {role, message} <- [{"bogus", "is invalid"}, {nil, "can't be blank"}] do
      assert {:error, changeset} = choose.(role)
      assert {role, errors_on(changeset)} == {role, %{liquidity_role: [message]}}
    end
  end
end
