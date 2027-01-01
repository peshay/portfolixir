defmodule PortfolixirWeb.Transactions.FiguresTest do
  # A booking's money and size as the history, its summary and the delete
  # dialog write them. That a page shows them on its rows is
  # live/transaction_management_live_test and
  # live/transaction_history_cash_moved_test.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Transactions.Figures

  # User story (#799):
  # As the operator reading the history on a phone,
  # I want a booking's size on one line, its quantity without the zeros it
  # is stored with,
  # so that the row says how much of what at which price.
  #
  # Acceptance criteria:
  # - A trade reads its quantity times its price in the booking's currency,
  #   a booking without a price its units, a split its ratio.
  # - A booking without a quantity has no size.
  test "phone_size/1 says how much a booking moved" do
    for {booking, german, english} <- [
          {%{quantity: "0.537", price: "93.1046"}, "0,537 × 93,1046 EUR", "0.537 × 93.1046 EUR"},
          {%{quantity: "200.000000000000", price: "10"}, "200 × 10,00 EUR", "200 × 10.00 EUR"},
          {%{quantity: "1000000", price: "0.000045"}, "1.000.000 × 0,000045 EUR",
           "1,000,000 × 0.000045 EUR"},
          {%{quantity: "1", price: nil}, "1 Stück", "1 unit"},
          {%{quantity: "0.5", price: nil}, "0,5 Stück", "0.5 units"},
          {%{type: "split", split_ratio_numerator: 10, split_ratio_denominator: 1}, "10:1",
           "10:1"},
          {%{type: "deposit", quantity: nil}, nil, nil}
        ] do
      booking =
        Map.new(booking, fn
          {key, figure} when key in [:quantity, :price] -> {key, figure && Decimal.new(figure)}
          other -> other
        end)

      booking = Map.merge(%{type: "buy", currency_code: "EUR"}, booking)
      assert in_locale("de", fn -> Figures.phone_size(booking) end) == german
      assert in_locale("en", fn -> Figures.phone_size(booking) end) == english
    end
  end

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)
end
