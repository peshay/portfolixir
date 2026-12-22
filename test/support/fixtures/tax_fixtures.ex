defmodule Portfolixir.TaxFixtures do
  @moduledoc "Recorded tax statements and allowance orders."

  alias Portfolixir.Actor
  alias Portfolixir.Tax

  @doc """
  Records the statement of `institution` for `holder` as of `as_of`, for that
  day's tax year. `amounts` are its stated fields, such as
  `%{allowance_granted: "1000.00", allowance_used: "400.00"}`.
  """
  def statement!(holder, institution, as_of, amounts) do
    {:ok, snapshot} =
      Tax.create_snapshot(
        Actor.owner_ui(),
        Map.merge(
          %{holder: holder, institution: institution, tax_year: as_of.year, as_of: as_of},
          amounts
        )
      )

    snapshot
  end

  @doc "Records the allowance `holder` granted to `institution` for `tax_year`."
  def allowance_order!(holder, institution, tax_year, amount) do
    {:ok, order} =
      Tax.put_allowance_order(Actor.owner_ui(), %{
        holder: holder,
        institution: institution,
        tax_year: tax_year,
        amount_granted: amount
      })

    order
  end
end
