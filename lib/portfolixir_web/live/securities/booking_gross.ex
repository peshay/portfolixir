defmodule PortfolixirWeb.Securities.BookingGross do
  @moduledoc """
  The gross of one booking, as every place that prints it states it: the
  security's Transactions tab and the equal bookings of the security merge
  preview (#1607). The stored `gross_amount` of a trade is the cash moved
  where an import wrote it, fees and taxes in, and absent where it was
  entered by hand, so it is no gross.
  """

  alias Portfolixir.Portfolios.Income

  @income ~w(dividend interest)

  @doc """
  The gross of `booking`, or `nil` where it names no amount: a dividend's or
  an interest booking's is Income's, the cash credited plus the tax withheld
  (#1331); any other's is quantity × price, or its stored amount where it
  has no price.
  """
  @spec amount(map()) :: Decimal.t() | nil
  def amount(%{type: type} = booking) when type in @income, do: Income.gross_of(booking)

  def amount(%{quantity: %Decimal{} = quantity, price: %Decimal{} = price}),
    do: Decimal.mult(quantity, price)

  def amount(booking), do: booking.gross_amount

  @doc """
  The currency of that figure: quantity × price is in the booking's, a
  stored amount is cash, in the `account_currency` of its cash account (the
  booking's without one).
  """
  @spec currency(map(), String.t() | nil) :: String.t()
  def currency(%{type: type} = booking, account_currency) when type in @income,
    do: account_currency || booking.currency_code

  def currency(%{quantity: %Decimal{}, price: %Decimal{}} = booking, _account_currency),
    do: booking.currency_code

  def currency(booking, account_currency), do: account_currency || booking.currency_code
end
