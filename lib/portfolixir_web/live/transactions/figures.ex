defmodule PortfolixirWeb.Transactions.Figures do
  @moduledoc """
  A booking's money and size as the transaction history shows them: the cash
  it moved in its account's currency and direction, its quantity × price, a
  split's ratio. The history's table and phone rows, its summary and the
  delete dialog read them here, so one booking reads the same in each.
  """
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Ledger.Projection
  alias PortfolixirWeb.Format

  # A cash transfer is not here: its sign is the account in view's
  # (`signed_money/3`).
  @outflow_kinds ~w(buy removal fee tax)

  @doc "A split's ratio as it is written, `10:1`; a dash for any other booking."
  def split_ratio_label(%{split_ratio_numerator: p, split_ratio_denominator: q})
      when is_integer(p) and is_integer(q),
      do: "#{p}:#{q}"

  def split_ratio_label(_transaction), do: "—"

  @doc """
  The booking's money as the history's phone row shows it — signed as the
  cash account sees it, with its currency — or "—" (#799). The delete
  dialog names a booking with it (U1, #912). `account_ids` are the account
  chips in view: a cash transfer reads from its receiving side when they
  select that account and not its sender (board 03, found while drawing).
  """
  def phone_amount(transaction, account_ids \\ []) do
    case tx_money(transaction) do
      nil ->
        "—"

      amount ->
        "#{signed_money(transaction, amount, account_ids)} #{money_currency(transaction)}"
    end
  end

  @doc """
  The booking's size as the history's phone row shows it — quantity × price,
  the quantity alone, a split's ratio — or `nil` (#799); the delete dialog's
  second figure (U1, #912). The price keeps its stored digits, as the Price
  column does (#1073), and names its own currency, the booking's (#1148,
  board 03, pick N11 A): "8 × 100,00 USD". A split's ratio carries none.
  """
  def phone_size(%{type: "split"} = transaction), do: split_ratio_label(transaction)

  def phone_size(%{quantity: %Decimal{} = quantity, price: %Decimal{} = price} = transaction),
    do:
      "#{Format.quantity(quantity)} × #{Format.stored_figure(price)} #{transaction.currency_code}"

  def phone_size(%{quantity: %Decimal{} = quantity}),
    do:
      ngettext("%{quantity} unit", "%{quantity} units", Format.plural_count(quantity),
        quantity: Format.quantity(quantity)
      )

  def phone_size(_transaction), do: nil

  @doc """
  The currency a booking's money is in: the cash a booking moves is in its
  cash account's currency (ADR-0015, amendment of 2026-10-07, point 1) — for
  a cross-currency trade that is not the booking's currency, which is the
  security's (closing act, UAT: a EUR debit read "CHF"). A booking that
  moves no cash shows its quantity × price, in the booking's currency.
  """
  def money_currency(%{cash_account: %{currency_code: code}} = transaction)
      when is_binary(code) do
    if cash_moved(transaction), do: code, else: transaction.currency_code
  end

  def money_currency(transaction), do: transaction.currency_code

  @doc """
  The booking's money, on the same basis as the summary's sums (#1209): the
  cash it moved in its cash account, read from the projection's own cash
  leg, so a buy's fees and taxes are in it and a sell's out of it whichever
  route stored the row (the API and the drawer's same-currency buy store no
  gross amount), and the column adds up to the balance's change. It is
  stated in the kind's own direction, which `signed_money/3` turns back
  into the account's, so the sign shown is the leg's: a sell whose fees
  exceed its proceeds reads negative. A kind with no cash leg keeps its
  stored amount, else quantity × price; a split has none.
  """
  def tx_money(%{type: "split"}), do: nil

  def tx_money(transaction) do
    case cash_moved(transaction) do
      %Decimal{} = cash -> in_kind_direction(transaction, cash)
      nil -> stored_value(transaction)
    end
  end

  defp in_kind_direction(%{type: type}, cash) when type in ["cash_transfer" | @outflow_kinds],
    do: outflow(cash)

  defp in_kind_direction(_transaction, cash), do: cash

  defp cash_moved(%{type: "split"}), do: nil
  defp cash_moved(transaction), do: Projection.cash_amount(transaction)

  defp stored_value(%{gross_amount: %Decimal{} = gross}), do: gross

  defp stored_value(%{quantity: %Decimal{} = quantity, price: %Decimal{} = price}),
    do: Decimal.mult(quantity, price)

  defp stored_value(_transaction), do: nil

  @doc """
  Signed as the cash account sees it: what leaves the account is negative,
  what arrives is positive. A balance snapshot is a level, not a flow, and
  keeps its stored sign. A cash transfer has two accounts, and the sign is
  the one in view's (board 03, found while drawing, item 1): with the
  account chips selecting its receiving account and not its sender, the
  money arrives — as the running balance beside it says. Otherwise, the
  sender first as the Konto cell names it, it leaves.

  #1147 (board 03, pick N10 A): a flow states its direction in text, "+"
  on every inflow and "-" on every outflow, and takes no gain/loss colour —
  a flow's sign is a direction, not a gain (the contribution table's rule).
  A figure that rounds to zero carries no sign (`Format.signed_decimal/2`).
  A booking that moves no cash (a delivery, a security transfer) has no
  direction in a cash account and keeps its bare figure, as a level does.
  """
  def signed_money(%{type: "balance_adjustment"}, %Decimal{} = amount, _account_ids),
    do: Format.money(amount)

  def signed_money(%{type: "cash_transfer"} = transaction, %Decimal{} = amount, account_ids) do
    if receiving_view?(transaction, account_ids),
      do: flow(amount),
      else: flow(outflow(amount))
  end

  def signed_money(%{type: type}, %Decimal{} = amount, _account_ids)
      when type in @outflow_kinds,
      do: flow(outflow(amount))

  def signed_money(transaction, %Decimal{} = amount, _account_ids) do
    if cash_moved(transaction),
      do: flow(amount),
      else: Format.money(amount)
  end

  defp flow(amount), do: Format.signed_decimal(amount, 2)

  # A zero leaves nothing, so it carries no minus: a buy at price 0 reads
  # "0,00", never "-0,00" (#1209).
  defp outflow(amount) do
    if Decimal.equal?(amount, 0), do: Decimal.new(0), else: Decimal.negate(amount)
  end

  defp receiving_view?(transaction, account_ids) do
    to_string(transaction.counter_cash_account_id) in account_ids and
      to_string(transaction.cash_account_id) not in account_ids
  end
end
