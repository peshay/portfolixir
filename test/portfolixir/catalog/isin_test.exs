defmodule Portfolixir.Catalog.IsinTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Isin
  alias Portfolixir.Portfolios.Reconcile

  # User story (E25 S5, G23):
  # As the operator whose imports match securities by ISIN,
  # I want one catalog rule for what an ISIN is, check digit included,
  # so that a lookalike identifier is recognised as no ISIN at all instead of
  # as a different security.
  #
  # Acceptance criteria:
  # - valid?/1 accepts twelve characters of the ISIN shape in catalog normal
  #   form whose ISO 6166 check digit agrees.
  # - A wrong check digit, a letter from another script, an invisible
  #   character and lowercase are refused.
  # - The reconcile types an ISIN by the same rule.
  test "an ISIN is twelve characters of its shape with a check digit that agrees" do
    for {value, valid?} <- [
          {"USEXMPL10014", true},
          {"DE000ACME008", true},
          {"DE000EXMPL09", true},
          {"USEXMPL10015", false},
          {"DE000ACME001", false},
          {"D\u0415000ACME008", false},
          {"DE000ACME008\u200B", false},
          {"DE000A\u200BCME08", false},
          {"usexmpl10014", false},
          {"DE000ACME08", false},
          {nil, false},
          {42, false}
        ] do
      assert {value, Isin.valid?(value), Reconcile.isin?(value)} == {value, valid?, valid?}
    end
  end
end
