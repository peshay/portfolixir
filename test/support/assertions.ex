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

  @doc "`actual` is a `Decimal` written as `expected`, scale included; `label` names the row."
  @spec assert_decimal_text(term(), String.t(), String.t() | atom()) :: true
  def assert_decimal_text(actual, expected, label \\ nil) do
    message = "#{label && "#{label}: "}expected #{expected}, got #{inspect(actual)}"
    assert is_struct(actual, Decimal), message
    assert Decimal.to_string(actual, :normal) == expected, message
  end

  @doc """
  A decimal as its digits, without trailing zeros: `"12.4"` for 12.40. For a
  row that compares several figures at once; `nil` stays `nil`.
  """
  @spec digits(Decimal.t() | nil) :: String.t() | nil
  def digits(nil), do: nil
  def digits(%Decimal{} = number), do: number |> Decimal.normalize() |> Decimal.to_string(:normal)

  @doc "`decimal` rounded half up to `places`, as its digits: for a figure that does not end."
  @spec digits(Decimal.t() | nil, non_neg_integer()) :: String.t() | nil
  def digits(nil, _places), do: nil
  def digits(decimal, places), do: decimal |> Decimal.round(places) |> digits()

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

  @doc "Whether an atom is spelled `name`, asked without making one."
  @spec atom?(String.t()) :: boolean()
  def atom?(name) when is_binary(name) do
    is_atom(String.to_existing_atom(name))
  rescue
    ArgumentError -> false
  end

  @doc """
  How many atoms `call` makes when it runs a second time: what its first run
  loads is not in it. The count is the VM's, so the module is not async.
  """
  @spec atoms_made((-> term())) :: integer()
  def atoms_made(call) when is_function(call, 0) do
    call.()
    before = :erlang.system_info(:atom_count)
    call.()
    :erlang.system_info(:atom_count) - before
  end

  @doc """
  The reductions `call` takes in a process of its own: the work the VM counts,
  alike on a slow machine and a fast one. For a bound on how work grows with
  its input, read on a small input and on one twice as large; the bytes a
  copied binary holds are not in it.
  """
  @spec reductions((-> term())) :: pos_integer()
  def reductions(call) when is_function(call, 0) do
    fn ->
      {:reductions, before} = Process.info(self(), :reductions)
      call.()
      {:reductions, now} = Process.info(self(), :reductions)
      now - before
    end
    |> Task.async()
    |> Task.await(:infinity)
  end
end
