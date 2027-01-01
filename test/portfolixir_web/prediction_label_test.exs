defmodule PortfolixirWeb.PredictionLabelTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.PredictionLabel

  # User story (Sprint 26 closing act, UAT persona on V1):
  # As the operator checking a resolved call by hand,
  # I want the return, the benchmark's return and the excess to add up,
  # so that "+2.4 % − +0.2 % = +2.3 pp" does not look like a wrong sum.
  #
  # Acceptance criteria:
  # - A return and an excess are signed and show two decimals: 2.448 %,
  #   0.183 % and 2.265 pp read "+2.45 %", "+0.18 %" and "+2.27 pp", which
  #   add up.
  # - A figure that rounds to zero has no sign.
  test "a call's return and excess are signed and show two decimals" do
    for {label, fraction, words} <- [
          {:return, "0.02448", "+2.45%"},
          {:return, "0.00183", "+0.18%"},
          {:excess, "0.02265", "+2.27\u00A0pp"},
          {:return, "-0.05", "−5.00%"},
          {:excess, "-0.10", "−10.00\u00A0pp"},
          {:return, "0.00001", "0.00%"}
        ] do
      read = apply(PredictionLabel, label, [Decimal.new(fraction)])
      assert read == words, "#{label} of #{fraction} reads #{read}"
    end
  end
end
