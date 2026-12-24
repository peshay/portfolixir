defmodule PortfolixirWeb.Api.V1.DriftParamTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Api.V1.DriftParam

  # User story (E25 S4, G15):
  # As the operator's agent asking for the rows that drift,
  # I want a threshold that is not a finite number refused as a field error,
  # so that a typo costs me one round trip and never a server error.
  #
  # Acceptance criteria:
  # - No min_drift, or a blank one, is no threshold; a decimal of 0 or more is
  #   taken digit for digit.
  # - A negative one, a text, NaN or an infinity in any spelling the decimal
  #   parser reads, and anything but a string are refused, naming min_drift.
  test "min_drift is a decimal of 0 or more, or absent" do
    for {name, params, expected} <- [
          {"absent", %{}, {:ok, nil}},
          {"blank", %{"min_drift" => ""}, {:ok, nil}},
          {"zero", %{"min_drift" => "0"}, {:ok, Decimal.new("0")}},
          {"a fraction", %{"min_drift" => "0.050"}, {:ok, Decimal.new("0.050")}},
          {"negative", %{"min_drift" => "-0.1"}, {:error, :min_drift}},
          {"a text", %{"min_drift" => "lots"}, {:error, :min_drift}},
          {"more than a number", %{"min_drift" => "0.05x"}, {:error, :min_drift}},
          {"NaN", %{"min_drift" => "NaN"}, {:error, :min_drift}},
          {"nan", %{"min_drift" => "nan"}, {:error, :min_drift}},
          {"Infinity", %{"min_drift" => "Infinity"}, {:error, :min_drift}},
          {"-Infinity", %{"min_drift" => "-Infinity"}, {:error, :min_drift}},
          {"inf", %{"min_drift" => "inf"}, {:error, :min_drift}},
          {"-inf", %{"min_drift" => "-inf"}, {:error, :min_drift}},
          {"a list", %{"min_drift" => ["0.1"]}, {:error, :min_drift}}
        ],
        do: assert(DriftParam.parse(params) == expected, name)
  end
end
