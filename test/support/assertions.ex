defmodule Portfolixir.Assertions do
  @moduledoc "Assertions no single topic owns. Imported where they are used."
  import ExUnit.Assertions

  # `wait_until/1` returns as soon as its condition holds: the limit bounds a
  # condition that never does.
  @wait_timeout 10_000
  @poll_interval 10

  @doc "`actual` is a `Decimal` equal to `expected`, whatever its scale; `label` names the row."
  @spec assert_decimal(term(), String.t() | integer() | Decimal.t(), String.t() | atom()) :: true
  def assert_decimal(actual, expected, label \\ nil) do
    message = "#{label && "#{label}: "}expected #{expected}, got #{inspect(actual)}"
    assert is_struct(actual, Decimal), message
    assert Decimal.equal?(actual, Decimal.new(expected)), message
  end

  @doc """
  A decimal as its digits, without trailing zeros: `"12.4"` for 12.40. For a
  row that compares several figures at once; `nil` stays `nil`.
  """
  @spec digits(Decimal.t() | nil) :: String.t() | nil
  def digits(nil), do: nil
  def digits(%Decimal{} = number), do: number |> Decimal.normalize() |> Decimal.to_string(:normal)

  @doc """
  Asks `check` until it answers something other than `nil` or `false`, and
  answers that; fails after ten seconds. For a state another process reaches
  without a message to the test; with one, use `assert_receive`.
  """
  @spec wait_until((-> term())) :: term()
  def wait_until(check) when is_function(check, 0),
    do: wait_until(check, System.monotonic_time(:millisecond) + @wait_timeout)

  defp wait_until(check, deadline) do
    cond do
      value = check.() ->
        value

      System.monotonic_time(:millisecond) > deadline ->
        flunk("the awaited state never came: #{inspect(check)}")

      true ->
        Process.sleep(@poll_interval)
        wait_until(check, deadline)
    end
  end
end
