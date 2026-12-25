defmodule Portfolixir.Ledger.StatedCash do
  @moduledoc """
  An edit of a trade's figures states its cash (ADR-0053, amendment of
  2026-11-02, #1371), and with it the settlement of a trade booked in its
  cash account's currency (its second amendment of 2026-12-24, #1669) or in
  its security's (its third, #1698).

  A buy or a sell that stores a cash amount (`gross_amount`) and no
  settlement legs is read two ways: the cash projection reads the stored
  cash, the FIFO lots (and the holding's cost, quantity × price) read the
  figures. ADR-0053 §2 keeps the two together at import, to the cent. This
  module keeps them together on every later write:

    * an update that changes the **quantity, the price, the fees or the
      taxes** of such a row, or turns a buy into a sell or back (the
      relation's sign flips), must state `gross_amount` too, or it is
      refused on `gross_amount`; the stored cash is the broker's figure, so
      it is never re-derived behind the operator's back (ADR-0053 §9);
    * the stated cash must agree with the new figures **to the cent, as §2
      asks of an imported row**: `quantity × price + fees + taxes` on a
      buy, `− fees − taxes` on a sell (`SettlementGuard.expected_cash/4`),
      both sides rounded to two places as §2 rounds them, within
      `tolerance/3`, the roundings of a statement (below); a price the edit
      sets is exact and carries none;
    * an update that states a cash alone, different from the stored one,
      is checked against the stored figures the same way: the row keeps
      the relation on every write (the amendment's point 1);
    * an update that turns another kind (a dividend, a delivery) into a buy
      or a sell brings it under the relation in the same write: the cash it
      keeps or states must agree with the trade's figures. A trade it books
      in another currency than its cash account's, with a rate and without
      both settlement amounts, states its cash, in the account's currency as a
      new one does (ADR-0015), and that is held against the rate (below);
    * an update that states the cash null or blank, changing none of the
      figures, is refused on `gross_amount` ("can't be blank"): clearing
      the broker's cash would have the cash projection re-derive it;
    * an update that changes none of these (a note, a date, an account)
      needs no cash and keeps it, even on a row whose cash already misses
      its figures: such a row is listed by `report/0`, never revalidated
      behind the operator's back.

  **The price's own rounding.** An imported price is a rounded figure: a
  Portfolio Performance CSV row stores its Kurs cell as written (two to four
  places, the display of Betrag ÷ Stück), a JSON row its cash net of fees
  and taxes ÷ shares rounded half up to the price column's six places. §2
  never relates quantity × price to the cash, so a row that passed it misses
  quantity × price ± fees and taxes by up to its quantity × half a unit of
  the price's last digit: 7 at 14.29 for a Betrag of 100.00 by 0.03, 1,234
  at 12.3457 for 15,234.56 by 0.0338, 123,456.789 at 8.099960 by 0.047.
  The stored price keeps no trace of how many places were written, so the
  last digit is read off the price as stored, its trailing zeros dropped,
  at two places at least (Portfolio Performance writes a Kurs to at least
  two) and six at most (the column's scale).

  `report/0` keeps that allowance for every stored price, so an untouched
  import is never listed; an edit allows it only for the price it leaves
  as stored, since a price the operator types carries no rounding of its
  own (100,000 shares re-priced to 0.10 would otherwise allow 500.01).

  **The statement's other roundings**, of its units, its total and its rate, are
  in `tolerance/3` (point 4 of the third amendment of 2026-12-24): a right
  statement refused is worse than a cent that slips through.

  **The rule's scope is a trade booked in its cash account's currency**
  (`in_account_currency?/3`), whether or not it carries a settlement amount:
  there the price, the fees, the taxes and the cash are in one currency, so
  no caller's settlement amount is a way past the rule (#1493, N-05). A
  trade priced in its security's currency and settled in the account's is
  ADR-0015's: its quantity × price is in another currency than its cash, so
  the settlement guard alone relates its legs and its cash. An update that
  books such a row in its account's currency (a new security, a new booking
  currency) brings it under this rule in the same write: its cash, kept or
  stated, must agree with the new figures even when no figure changed
  (Sprint 35's closing act). A cross-currency row stored without its legs
  (ADR-0015, amendment of 2026-11-01) follows this rule in the currency it
  is stored in; no exchange rate enters the relation.

  **A cash beside a rate** (point 3 of the third amendment; #1700): a trade
  priced in its security's currency that stores its cash and its
  `settlement_fx_rate` and lacks a settlement amount, or both. Its cash is held
  against quantity × price **at that rate** on every write that changes a figure
  of it, a new booking's too (`validate_new/1`); a price in a third currency has
  no rate to the account's. A rate stated beside both amounts is theirs.

  **The settlement beside the cash** (ADR-0053, second amendment of
  2026-12-24; #1669). A trade booked in its account's currency while its
  security has another one, the form an import stores, holds its trade
  amount twice more: `settlement_amount` in the account's currency and
  `security_amount` in the security's. An update that changes a figure, the
  side or the cash states both too, or it is refused on each one it leaves
  out: the settlement guard holds the cash against the settlement amount and
  reads neither the quantity nor the price, so a quantity corrected alone
  left the whole trade's money behind. The guard still holds the two against
  each other, and the ledger reads the rate off the two amounts.
  `settlement_at_own_rate/2` is what the booking drawer fills in.

  The same is asked of such a row that stores no cash (its account pays
  quantity × price), of one the update books in its security's currency, and
  of a trade, a dividend or a delivery the update brings into this form: the
  amounts it keeps are the old size's each time. Neither of the two is
  emptied alone: without them the position loses its cost.

  **A trade priced in its security's currency** (ADR-0053, third amendment of
  2026-12-24; #1698), the form the booking drawer stores: 10 at 200.00 USD,
  1,818.18 EUR = 2,000.00 USD. An update of its quantity, its price, its booking
  currency or its security amount states the cash and both amounts, those it
  stores, or is refused on each one left out: a quantity of 5 alone left the
  money of 10 behind. The security amount agrees with quantity × price on every
  write that sets one of them, and neither amount is emptied alone. A stored row
  that contradicts itself keeps its note, its date and its fees editable.

  **A delivery** (point 2 of that amendment; #1699) states each settlement
  amount it stores with a new quantity, price or booking currency: the holding's
  cost reads the security amount. It moves no cash, so its amounts are held
  against nothing, and one stated as null goes.

  **A cash account in another currency** (ADR-0015: the settlement amount,
  the cash, the fees and the taxes are in the cash account's currency). An
  update that moves a booking onto one states each of these it stores anew,
  or it is refused on every one it leaves out (`validate_new_currency/2`):
  no rate converts a stored amount, and kept it would be read as that many
  units of the new account's currency. So is the security amount of a booking
  of any kind that gets a security in another currency; an interest that loses
  its security loses the amount with it.

  **Risk tier (ADR-0036):** how a stored booking is corrected. Nothing here
  rewrites a stored row; `report/0` is read-only.
  """

  import Ecto.Changeset, only: [get_field: 2, add_error: 4, changed?: 2, put_change: 3]
  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Catalog.Currencies
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @trade_types ["buy", "sell"]
  @delivery_types ["inbound_delivery", "outbound_delivery"]
  @figure_fields [:quantity, :price, :fees, :taxes]
  @priced_fields [:quantity, :price, :currency_code]
  # The trade amount in the account's and in the security's currency (ADR-0015).
  @legs [:settlement_amount, :security_amount]
  @rated_fields @legs ++ [:settlement_fx_rate]
  # What the cash of a trade settled at a rate is held against, beside its
  # quantity, its price and its currency.
  @settled_fields [:type, :fees, :taxes, :gross_amount, :settlement_amount, :settlement_fx_rate]

  @required_message "is required when quantity, price, fees, taxes or buy/sell change on a " <>
                      "booking that stores its cash"
  @settlement_message "is required when quantity, price, fees, taxes, buy/sell or the cash " <>
                        "change on a booking that stores its settlement"
  @mismatch_message "does not match quantity × price, fees and taxes — expected %{expected}"
  @rate_mismatch_message "does not match quantity × price at the rate %{rate}, fees and " <>
                           "taxes — expected %{expected}; if the rate is rounded, state " <>
                           "both settlement amounts"
  @restate_message "is stored in %{stored_currency}: state it in %{currency}"
  @anew_message "is required when quantity, price, currency or security amount change: " <>
                  "the stored amount belongs to the old figures"
  @security_mismatch_message "does not match quantity × price — expected %{expected}"
  @ratio_message "does not match the two settlement amounts — expected %{expected}"

  # What a booking stores in its cash account's currency (ADR-0015).
  @account_currency_fields [
    :gross_amount,
    :settlement_amount,
    :settlement_fx_rate,
    :fees,
    :taxes
  ]

  @doc "The four fields whose change requires the cash to be stated."
  @spec figure_fields() :: [atom()]
  def figure_fields, do: @figure_fields

  @doc """
  Whether a stored booking falls under the rule: a buy or a sell that stores
  its cash and no settlement amount, or any of the three amounts and is booked
  in its cash account's currency (`in_account_currency?/3`). A settlement
  amount exempts only a trade priced in another currency than its cash.
  """
  @spec applies?(Transaction.t() | map()) :: boolean()
  def applies?(%{type: type} = row) when type in @trade_types do
    stored = Enum.filter([:gross_amount | @legs], &Map.get(row, &1))

    (:gross_amount in stored and :settlement_amount not in stored) or
      (stored != [] and booked_in_account_currency?(row))
  end

  def applies?(_row), do: false

  defp booked_in_account_currency?(row) do
    in_account_currency?(
      Map.get(row, :currency_code),
      Map.get(row, :cash_account_id),
      Map.get(row, :security_id)
    )
  end

  @doc """
  Whether a trade of the security `security_id` booked in `currency_code` on
  the cash account `cash_account_id` is in that account's currency. `false`
  where one of the three is missing, so a trade the rule cannot place keeps
  the exemption a settlement amount gives it.
  """
  @spec in_account_currency?(String.t() | nil, integer() | nil, integer() | nil) :: boolean()
  def in_account_currency?(currency_code, cash_account_id, security_id)
      when is_binary(currency_code) and is_integer(cash_account_id) and is_integer(security_id),
      do: account_in?(cash_account_id, currency_code)

  def in_account_currency?(_currency_code, _cash_account_id, _security_id), do: false

  defp account_in?(cash_account_id, currency_code) do
    Repo.exists?(
      from(c in CashAccount,
        where: c.id == ^cash_account_id and c.currency_code == ^currency_code
      )
    )
  end

  @doc """
  Whether a stored booking's cash is the one its import stored: it carries
  an import hash, and its journal (ADR-0017) records no update that changed
  its `gross_amount`. The drawer's help line says "(as imported)" only then
  (the sprint PR's closing act).
  """
  @spec cash_as_imported?(Transaction.t()) :: boolean()
  def cash_as_imported?(%Transaction{id: id, import_hash: hash}) when is_binary(hash) do
    [resource_type: "transaction", resource_id: to_string(id), operation: :update]
    |> Journal.list_entries()
    |> Enum.all?(&(not cash_changed?(&1.before, &1.after)))
  end

  def cash_as_imported?(%Transaction{}), do: false

  # An update's entry carries the row before and after it (ADR-0017).
  defp cash_changed?(%{} = before, %{} = after_),
    do: not same_amount?(Map.get(before, "gross_amount"), Map.get(after_, "gross_amount"))

  defp same_amount?(same, same), do: true

  defp same_amount?(a, b) when is_binary(a) and is_binary(b),
    do: Decimal.equal?(Decimal.new(a), Decimal.new(b))

  defp same_amount?(_a, _b), do: false

  @doc """
  The cash `quantity × price` with the fees and taxes gives: plus them on a
  buy, less them on a sell. Exact, nothing rounded; `nil` for another kind
  or without a quantity and a price.
  """
  @spec derived_cash(String.t(), Decimal.t() | nil, Decimal.t() | nil, term(), term()) ::
          Decimal.t() | nil
  def derived_cash(type, %Decimal{} = quantity, %Decimal{} = price, fees, taxes)
      when type in @trade_types,
      do: SettlementGuard.expected_cash(type, Decimal.mult(quantity, price), fees, taxes)

  def derived_cash(_type, _quantity, _price, _fees, _taxes), do: nil

  @doc """
  The settlement a trade booked in its cash account's currency has at another
  `cash`, at the rate `stored` settled at, its settlement amount over its
  security amount: `settlement_amount` is the cash less the fees and taxes on
  a buy, plus them on a sell (`SettlementGuard.trade_amount/4`, so the two
  meet the guard), `security_amount` that amount at the rate, to the cent.
  `security_amount` is `nil` where the stored amounts give no rate.
  """
  @spec settlement_at_own_rate(
          %{
            required(:type) => String.t(),
            required(:cash) => Decimal.t(),
            required(:fees) => Decimal.t() | nil,
            required(:taxes) => Decimal.t() | nil,
            optional(atom()) => term()
          },
          %{settlement_amount: Decimal.t() | nil, security_amount: Decimal.t() | nil}
        ) :: %{settlement_amount: Decimal.t(), security_amount: Decimal.t() | nil}
  def settlement_at_own_rate(%{type: type, cash: cash, fees: fees, taxes: taxes}, stored) do
    settlement = SettlementGuard.trade_amount(type, cash, fees, taxes)

    %{
      settlement_amount: settlement,
      security_amount: converted(settlement, stored.security_amount, stored.settlement_amount)
    }
  end

  @doc """
  The rate a stored settlement shows, its settlement amount over its
  security amount at six places, as the ledger derives one; `nil` without
  the two.
  """
  @spec own_rate(map()) :: Decimal.t() | nil
  def own_rate(%{
        settlement_amount: %Decimal{} = settlement,
        security_amount: %Decimal{} = security
      }) do
    if amount?(security), do: settlement |> Decimal.div(security) |> Decimal.round(6)
  end

  def own_rate(_stored), do: nil

  @doc """
  The settlement amount a trade priced in its security's currency has at
  another `security_amount`, at the rate `stored` settled at, to the cent;
  `nil` where the stored amounts give no rate (#1698).
  """
  @spec settlement_of(Decimal.t() | nil, map()) :: Decimal.t() | nil
  def settlement_of(security_amount, %{settlement_amount: settlement, security_amount: security}),
    do: converted(security_amount, settlement, security)

  @doc """
  The security amount of a trade priced in its security's currency (ADR-0015):
  `quantity` × `price` to the cent; `nil` without the two.
  """
  @spec traded_amount(Decimal.t() | nil, Decimal.t() | nil) :: Decimal.t() | nil
  def traded_amount(%Decimal{} = quantity, %Decimal{} = price),
    do: quantity |> Decimal.mult(price) |> Decimal.round(2)

  def traded_amount(_quantity, _price), do: nil

  # Multiplied first: 909.09 × 2,000.00 ÷ 1,818.18 is 1,000.00 exactly, where
  # the rate in between would be rounded.
  defp converted(%Decimal{} = amount, %Decimal{} = to, %Decimal{} = from) do
    if amount?(from),
      do: amount |> Decimal.mult(to) |> Decimal.div(from) |> Decimal.round(2)
  end

  defp converted(_amount, _to, _from), do: nil

  @doc """
  The difference an amount in `currency` may show against `quantity` ×
  `price`, the roundings of a statement (ADR-0053, third amendment of
  2026-12-24, point 4): one cent (ADR-0016 §4), half a unit more in a currency
  without decimals; |quantity| × half a unit of the price's last digit, read at
  two to six places, from the whole unit in such a currency; |price| × one unit
  of the quantity's last digit, read at three to six, at most fifty of the
  currency's smallest units, nothing for a whole quantity. 10 at 81.00: 0.01 +
  10 × 0.005 = 0.06.
  """
  @spec tolerance(Decimal.t(), Decimal.t(), String.t() | nil) :: Decimal.t()
  def tolerance(%Decimal{} = quantity, %Decimal{} = price, currency) do
    quantity
    |> price_rounding(price, currency)
    |> Decimal.add(units_rounding(quantity, price, currency))
    |> Decimal.add(total_rounding(currency))
  end

  # What the rounding of the price is worth: a yen price is whole.
  defp price_rounding(quantity, price, currency),
    do: rounding(quantity, price, if(Currencies.whole_units?(currency), do: 0, else: 2))

  # One whole unit of a fraction's last digit: a fund house rounds its units
  # down. Kept under any fee a person forgets. A whole quantity is a count.
  defp units_rounding(quantity, price, currency) do
    most = if Currencies.whole_units?(currency), do: 50, else: "0.5"

    if Decimal.integer?(quantity),
      do: Decimal.new(0),
      else: price |> rounding(quantity, 3) |> Decimal.mult(2) |> Decimal.min(most)
  end

  # What the rounding of the rate and of the converted total is worth: a statement
  # prints four places of the rate or of its inverse, 1.0547 for 0.948137. `share`
  # is the most it explains of the converted amount.
  defp settled_rounding(amount, rate, account, share \\ 1) do
    widest = rate |> Decimal.mult(rate) |> Decimal.max(1)
    of_rate = widest |> Decimal.mult("0.00005") |> Decimal.min(Decimal.mult(rate, share))
    amount |> Decimal.mult(of_rate) |> Decimal.add(total_rounding(account))
  end

  defp total_rounding(currency) do
    if Currencies.whole_units?(currency),
      do: Decimal.add(SettlementGuard.tolerance(), "0.5"),
      else: SettlementGuard.tolerance()
  end

  # What half a unit of `factor`'s last digit is worth on `amount`: the digit
  # read at `places` at least and six, the columns' scale, at most.
  defp rounding(amount, factor, places) do
    %Decimal{exp: exp} = Decimal.normalize(factor)
    last = exp |> min(-places) |> max(-6)
    amount |> Decimal.abs() |> Decimal.mult(Decimal.new(1, 5, last - 1))
  end

  # Both rounded to two places, as ADR-0053 §2 compares an imported row's
  # readings.
  defp within?(cash, derived, tolerance) do
    cash
    |> Decimal.round(2)
    |> Decimal.sub(Decimal.round(derived, 2))
    |> Decimal.abs()
    |> Decimal.compare(tolerance) != :gt
  end

  @doc "Whether `amount`, in `currency`, is `quantity` × `price` within `tolerance/3`."
  @spec traded?(Decimal.t(), Decimal.t(), Decimal.t(), String.t() | nil) :: boolean()
  def traded?(amount, quantity, price, currency),
    do: within?(amount, Decimal.mult(quantity, price), tolerance(quantity, price, currency))

  # What a trade's figures give for its cash, in the currency of its cash
  # account, `account`, with its tolerance, the price's own part of that, and the
  # refusal of a cash that misses it; `nil` where they give none. Priced in the
  # security's own currency (`own_currency?`) it is converted at the rate (#1700);
  # with both settlement amounts it is the guard's.
  defp cash_reading(%{quantity: %Decimal{} = quantity, price: %Decimal{} = price} = row, places) do
    rate = row.settlement_fx_rate

    settled =
      cond do
        row.currency_code == places.account ->
          {Decimal.new(1), Decimal.new(0), @mismatch_message}

        places.own_currency? and lacks_a_leg?(row) and rate?(rate) ->
          amount = Decimal.mult(quantity, price)
          rounding = settled_rounding(amount, rate, places.account, "0.001")
          {rate, rounding, @rate_mismatch_message}

        true ->
          nil
      end

    with {rate, rounding, message} <- settled do
      at_rate = &Decimal.mult(&1, rate)

      %{
        derived: derived_cash(row.type, quantity, at_rate.(price), row.fees, row.taxes),
        tolerance:
          quantity |> tolerance(price, row.currency_code) |> at_rate.() |> Decimal.add(rounding),
        price_rounding: quantity |> price_rounding(price, row.currency_code) |> at_rate.(),
        message: message
      }
    end
  end

  defp cash_reading(_incomplete, _places), do: nil

  defp lacks_a_leg?(row), do: Enum.any?(@legs, &is_nil(Map.fetch!(row, &1)))

  # A rate of zero or below is refused as one (ADR-0015) and converts nothing.
  defp rate?(%Decimal{} = rate), do: Decimal.compare(rate, 0) == :gt
  defp rate?(nil), do: false

  # An edit's tolerance: the stored price keeps its own rounding, a price
  # the edit sets is exact, so it has none (the sprint PR's closing act:
  # 100,000 at 0.10 would otherwise allow 500.01), unless the caller says it
  # is a rounded one: the import correction's, which its file derives from
  # the cash as the import does.
  defp edit_tolerance(changeset, reading, opts) do
    if changed?(changeset, :price) and not Keyword.get(opts, :rounded_price, false),
      do: Decimal.sub(reading.tolerance, reading.price_rounding),
      else: reading.tolerance
  end

  @doc """
  The update step: `changeset` is an update of a stored row built from
  `attrs`, the caller's attributes, which alone tell whether an amount was
  stated (a stated cash equal to the stored one is no change). Refuses on
  `gross_amount` an update of the four figures, or of the type between buy
  and sell, of a row the rule covers that states no cash, or states one the
  new figures do not agree with (`tolerance/3`, the price exact where the
  edit sets it), a cash stated alone the stored figures do not agree
  with, and a cash stated null or blank alone ("can't be blank"); leaves
  every other write alone. Of a row that stores its settlement and stays in
  another currency than its security, the same updates, and a cash stated
  alone, state `settlement_amount` and `security_amount` too, or are refused
  on each one left out or empty (#1669), also where they book the trade in its
  security's currency; an update that empties one of the two alone is refused
  on it as on the cash. The row the update stores is covered as the stored
  one is (`applies?/1`): a settlement amount the update sends is no exemption
  for a trade booked in its account's currency (#1493, N-05). An update that
  turns a trade priced in its security's currency into one booked in its
  account's is checked in the same write: its kept or stated cash against the
  new figures, a figure changed or not (Sprint 35's closing act). So is one
  that turns another kind into a buy or a sell the rule covers, which states
  its cash where it is booked in another currency than its cash account's.
  Both state the settlement the row stores as well, the first where more than
  its price changes. A trade priced in its security's currency, and a delivery,
  state theirs as the moduledoc says (#1698, #1699).

  `rounded_price: true` says that a price the update sets is a rounded
  figure and keeps its own rounding (`tolerance/3`): the import correction's.
  """
  @spec validate(Ecto.Changeset.t(), map(), keyword()) :: Ecto.Changeset.t()
  def validate(%Ecto.Changeset{data: %Transaction{} = stored} = changeset, attrs, opts)
      when is_map(attrs) do
    changeset = validate_stated(changeset, applied?(stored, changeset), attrs, opts)

    # An amount kept across two currencies is asked for, not compared
    # (`validate_new_currency/2`).
    if kept_across(changeset, attrs), do: changeset, else: validate_security_amount(changeset)
  end

  defp validate_stated(%{data: stored} = changeset, applied?, attrs, opts) do
    cond do
      entered?(stored, changeset) ->
        asked = if resized?(changeset), do: legs(changeset), else: []
        changeset |> ask(attrs, asked) |> check_kept(opts)

      retyped?(stored, changeset) ->
        changeset |> ask(attrs, legs(changeset)) |> check_retyped(attrs, opts)

      applied? and (resized?(changeset) or changed?(changeset, :price)) ->
        check(changeset, attrs, opts)

      priced_anew?(changeset) or delivered_anew?(changeset) ->
        changeset |> ask(attrs, [:gross_amount | @legs], @anew_message) |> check_kept(opts)

      applied? or settled_at_rate?(changeset) ->
        changeset |> refuse_cleared() |> check_revalued(opts)

      true ->
        changeset
    end
  end

  defp applied?(stored, changeset),
    do: applies?(stored) and (trade?(changeset) or covered?(changeset))

  defp check_revalued(changeset, opts),
    do: if(revalued?(changeset), do: check_kept(changeset, opts), else: changeset)

  # Whether the cash is compared in another way than the stored one was: in
  # another booking currency, or beside another figure of a trade settled at a
  # rate. On a trade booked in its account's currency the rate converts nothing
  # the cash is held against.
  defp revalued?(changeset) do
    changed?(changeset, :currency_code) or
      (changed_any?(changeset, @settled_fields) and not settled_in_account_currency?(changeset))
  end

  # A trade priced in its security's currency and settled in another one.
  defp settled_at_rate?(changeset) do
    trade?(changeset) and priced_in_security_currency?(changeset) and
      crosses_currencies?(changeset)
  end

  # A trade settled at a rate with another quantity, price, booking currency or
  # security amount: the amounts beside it are those of the old figures
  # (ADR-0053, third amendment of 2026-12-24, #1698).
  defp priced_anew?(changeset) do
    (changed_any?(changeset, @priced_fields) or restated?(changeset, :security_amount)) and
      settled_at_rate?(changeset)
  end

  # Another amount, not an emptied one (`refuse_cleared/1`).
  defp restated?(changeset, field),
    do: changed?(changeset, field) and not is_nil(get_field(changeset, field))

  # A delivery that stores a settlement, with another quantity, price or
  # booking currency (the same amendment, point 2, #1699). It moves no cash, so
  # its amounts are asked for and held against nothing.
  defp delivered_anew?(%{data: stored} = changeset) do
    get_field(changeset, :type) in @delivery_types and
      Enum.any?(@legs, &Map.fetch!(stored, &1)) and changed_any?(changeset, @priced_fields)
  end

  defp priced_in_security_currency?(changeset),
    do: security_in?(get_field(changeset, :security_id), get_field(changeset, :currency_code))

  # A booking without a security, an interest or a deposit, is in none's.
  defp security_in?(security_id, currency_code),
    do: currency_of(Security, security_id) in [nil, currency_code]

  defp currency_of(_schema, nil), do: nil

  defp currency_of(schema, id),
    do: Repo.one(from(row in schema, where: row.id == ^id, select: row.currency_code))

  defp changed_any?(changeset, fields), do: Enum.any?(fields, &changed?(changeset, &1))

  @doc """
  The step of a new booking (ADR-0053, third amendment of 2026-12-24): holds the
  `security_amount` of a trade priced in its security's currency to quantity ×
  price (#1698), and the `gross_amount` of one settled at a rate without both
  its amounts to that at the rate (#1700). The cash of a trade in one currency
  is not compared here.
  """
  @spec validate_new(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  def validate_new(%Ecto.Changeset{} = changeset) do
    changeset = changeset |> validate_security_amount() |> validate_rate()

    if settled_at_rate?(changeset),
      do: check_kept(changeset, rounded_price: true),
      else: changeset
  end

  # Holds a trade priced in its security's currency to its security amount
  # (#1698), the price's own rounding allowed for a price the write sets too.
  # Only where the write changes one of the figures or brings the row into this
  # form: a stored row that contradicts itself takes a note, a date or a fee.
  defp validate_security_amount(%Ecto.Changeset{data: %Transaction{} = stored} = changeset) do
    with %Decimal{} = amount <- get_field(changeset, :security_amount),
         false <- refused?(changeset, :security_amount),
         true <- trade?(changeset) and security_amount_anew?(stored, changeset),
         true <- priced_in_security_currency?(changeset),
         %Decimal{} = quantity <- get_field(changeset, :quantity),
         %Decimal{} = price <- get_field(changeset, :price),
         false <- traded?(amount, quantity, price, get_field(changeset, :currency_code)) do
      add_error(changeset, :security_amount, @security_mismatch_message,
        expected: traded_amount(quantity, price),
        validation: :stated_cash
      )
    else
      _agreed_or_not_compared -> changeset
    end
  end

  # The last step of every write: a rate stated beside both settlement amounts
  # is the one they show (`own_rate/1`), within its own rounding and both cents'
  # (the same amendment, point 4).
  defp validate_rate(changeset) do
    with true <- changeset.valid? and changed_any?(changeset, @rated_fields),
         [%Decimal{} = settlement, %Decimal{} = security, %Decimal{} = rate] <-
           Enum.map(@rated_fields, &get_field(changeset, &1)),
         %Decimal{} = own <- own_rate(%{settlement_amount: settlement, security_amount: security}),
         account = currency_of(CashAccount, get_field(changeset, :cash_account_id)),
         cent = Decimal.mult(SettlementGuard.tolerance(), rate),
         rounding = security |> settled_rounding(rate, account) |> Decimal.add(cent),
         false <- within?(settlement, Decimal.mult(security, rate), rounding) do
      add_error(changeset, :settlement_fx_rate, @ratio_message,
        expected: own,
        validation: :stated_cash
      )
    else
      _agreed_or_not_compared -> changeset
    end
  end

  defp security_amount_anew?(%{id: nil}, _changeset), do: true

  defp security_amount_anew?(stored, changeset) do
    changed_any?(changeset, [:security_amount | @priced_fields]) or
      stored.type not in @trade_types or
      not security_in?(stored.security_id, stored.currency_code)
  end

  # The row as the update stores it: without one of its two settlement
  # amounts, or booked in its cash account's currency (#1493, N-05: a caller's
  # settlement amount is no way past the rule).
  defp covered?(changeset) do
    Enum.any?(@legs, &is_nil(get_field(changeset, &1))) or booked_in_account?(changeset)
  end

  defp booked_in_account?(changeset) do
    in_account_currency?(
      get_field(changeset, :currency_code),
      get_field(changeset, :cash_account_id),
      get_field(changeset, :security_id)
    )
  end

  defp trade?(changeset), do: get_field(changeset, :type) in @trade_types

  # --- S35 closing act begin ---
  # An update that brings a trade into the rule's scope: the stored row a
  # trade priced in its security's currency with its legs (the settlement
  # guard's), the row the update stores a buy or a sell booked in its
  # account's currency. The kept or stated cash must agree with the new
  # figures, a figure changed or not (the L-lane lens of the closing act: a
  # new security and price, or a new security and currency alone, stored
  # 806.00 against 906.00). An update that keeps the row in its security's
  # currency is left to the guard, as before.
  defp entered?(%Transaction{type: type} = stored, changeset) when type in @trade_types do
    not applies?(stored) and not booked_in_account_currency?(stored) and
      trade?(changeset) and booked_in_account?(changeset)
  end

  defp entered?(_another_kind, _changeset), do: false

  # The kept or the stated cash against the new figures, the rule's own
  # message; an error already on the cash or on a figure stands alone, and
  # without a cash the ledger books the figures.
  defp check_kept(changeset, opts) do
    cash = get_field(changeset, :gross_amount)

    if is_nil(cash) or refused?(changeset, :gross_amount),
      do: changeset,
      else: check_agreement(changeset, cash, opts)
  end

  # Whether `field` is refused already, or one of the two figures it would be
  # held against: a quantity below zero gives no amount.
  defp refused?(changeset, field),
    do: Enum.any?([field, :quantity, :price], &Keyword.has_key?(changeset.errors, &1))

  # --- S35 closing act end ---

  # Another kind that becomes a buy or a sell: a dividend's credit or a
  # delivery's amount says nothing of what the trade cost, so the cash the
  # row stores after the update, kept or stated, must agree with its figures.
  # A trade priced in its security's currency with its legs is the settlement
  # guard's, whose triggers name the type; without a cash the ledger books
  # the figures.
  defp retyped?(%Transaction{type: type}, changeset),
    do: type not in @trade_types and trade?(changeset)

  defp check_retyped(changeset, attrs, opts) do
    cond do
      is_nil(get_field(changeset, :gross_amount)) or not covered?(changeset) -> changeset
      settled_in_account_currency?(changeset) -> check_kept(changeset, opts)
      true -> changeset |> ask(attrs, [:gross_amount]) |> check_kept(opts)
    end
  end

  # Whether the booking is in its cash account's currency, so its cash and
  # its figures are one currency's.
  defp settled_in_account_currency?(changeset) do
    account_id = get_field(changeset, :cash_account_id)
    currency = get_field(changeset, :currency_code)

    is_nil(account_id) or is_nil(currency) or account_in?(account_id, currency)
  end

  # An amount stated null or blank, no figure changed, on a row that stays a
  # buy or a sell: the stored cash is the broker's, so clearing it would let
  # the cash projection re-derive it behind the operator's back (the sprint
  # PR's closing act), and without its settlement the position loses its cost
  # (#1669). A blank cast is nil, so "" is refused the same way.
  defp refuse_cleared(changeset) do
    fields = if trade?(changeset), do: [:gross_amount | legs(changeset)], else: []

    fields
    |> Enum.filter(&(changed?(changeset, &1) and is_nil(get_field(changeset, &1))))
    |> Enum.reject(&Keyword.has_key?(changeset.errors, &1))
    |> Enum.reduce(changeset, &add_error(&2, &1, "can't be blank", validation: :required))
  end

  # The figures, a buy turned into a sell or back (the relation's sign
  # flips), and a cash stated alone: the amendment's point 1, the row
  # "keeps the §2 relation on every write". Without the price, which a trade
  # brought into its account's currency has new with it: its kept cash agrees
  # with the new figures, so its amounts are the same trade's (#1669).
  defp resized?(changeset) do
    changed_any?(changeset, @figure_fields -- [:price]) or
      (changed?(changeset, :type) and get_field(changeset, :type) in @trade_types) or
      restated?(changeset, :gross_amount)
  end

  defp stated?(attrs, field),
    do: Map.has_key?(attrs, field) or Map.has_key?(attrs, Atom.to_string(field))

  # Every reason at once: each amount left out on its own field, and the cash
  # against the new figures where it was stated. A fee or a side of a trade
  # settled at a rate moves its cash alone, the settlement being the trade
  # before them.
  defp check(changeset, attrs, opts) do
    cash_alone? = settled_at_rate?(changeset) and not priced_anew?(changeset)
    legs = if cash_alone?, do: [], else: legs(changeset)
    changeset |> ask(attrs, [:gross_amount | legs]) |> check_kept(opts)
  end

  # Refuses each of `fields` that the row stores and the update leaves out.
  defp ask(%{data: stored} = changeset, attrs, fields, message \\ nil) do
    left_out = Enum.filter(fields, &(Map.fetch!(stored, &1) && not given?(changeset, attrs, &1)))

    Enum.reduce(left_out, without_comparison(changeset, left_out), fn field, acc ->
      add_error(acc, field, message || required_message(field), validation: :stated_cash)
    end)
  end

  defp required_message(:gross_amount), do: @required_message
  defp required_message(_leg), do: @settlement_message

  # An empty amount states none of a trade, but for the cash of one worth
  # nothing: none moves, and the ledger stores no cash of 0. (The cash is only
  # asked of a stored trade, which has a quantity and a price: an emptied one
  # is refused and reads as stored.) A delivery moves no cash at all, so an
  # amount it no longer has goes.
  defp given?(changeset, attrs, field) do
    stated?(attrs, field) and
      (not is_nil(get_field(changeset, field)) or not trade?(changeset) or
         (field == :gross_amount and moves_nothing?(changeset)))
  end

  defp moves_nothing?(changeset) do
    [quantity, price, fees, taxes] = Enum.map(@figure_fields, &get_field(changeset, &1))
    cash = derived_cash(get_field(changeset, :type), quantity, price, fees, taxes)
    Decimal.equal?(cash, 0)
  end

  # The settlement the row stores beside its cash, while the trade the update
  # stores crosses two currencies (#1669); in one they convert nothing.
  defp legs(%{data: stored} = changeset) do
    legs = Enum.filter(@legs, &Map.fetch!(stored, &1))
    if legs != [] and crosses_currencies?(changeset), do: legs, else: []
  end

  # Whether the security's currency is another one than the cash account's,
  # whichever of the two the update books in.
  defp crosses_currencies?(changeset) do
    account = currency_of(CashAccount, get_field(changeset, :cash_account_id))
    not security_in?(get_field(changeset, :security_id), account)
  end

  defp check_agreement(changeset, cash, opts) do
    with %{derived: %Decimal{} = derived} = reading <- edited_cash_reading(changeset),
         false <- within?(cash, derived, edit_tolerance(changeset, reading, opts)) do
      add_error(changeset, :gross_amount, reading.message,
        expected: Decimal.round(derived, 2),
        rate: get_field(changeset, :settlement_fx_rate),
        validation: :stated_cash
      )
    else
      _agreed_or_not_compared -> changeset
    end
  end

  # The figures of the row the update stores, read as a stored row's are.
  defp edited_cash_reading(changeset) do
    fields = [:type, :currency_code, :settlement_fx_rate] ++ @legs ++ @figure_fields

    fields
    |> Map.new(&{&1, get_field(changeset, &1)})
    |> cash_reading(%{
      account: currency_of(CashAccount, get_field(changeset, :cash_account_id)),
      own_currency?: priced_in_security_currency?(changeset)
    })
  end

  @doc """
  The step of an update that moves a booking to a cash account in another
  currency: refuses each amount the row stores in the old account's currency
  (`@account_currency_fields`, and the price of a trade that was booked in it
  and is no longer) that `attrs` do not state, a stated null included, on the
  field and naming both currencies. A figure of 0 is 0 in every currency.

  The comparison of the cash with the settlement or the figures gives way to
  it: with an amount left out it compared two currencies. A cash transfer is
  left to its own check (#1490): it moves one amount in the currency the
  update names, between two accounts of that currency. A booking currency
  already refused is said alone, since the price's follows it.

  A booking of any kind that gets a security in another currency states its
  `security_amount` the same way (ADR-0053, second and third amendment of
  2026-12-24, #1669 and #1699): the stored one is money of the old security's
  currency. Stated as null it goes, where no other rule asks for it.
  """
  @spec validate_new_currency(Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def validate_new_currency(%Ecto.Changeset{data: %Transaction{}} = changeset, attrs)
      when is_map(attrs) do
    changeset
    |> validate_new_account_currency(attrs)
    |> validate_new_security_currency(attrs)
    |> validate_rate()
  end

  defp validate_new_security_currency(changeset, attrs) do
    case kept_across(changeset, attrs) do
      {from, to} -> refuse_kept(changeset, :security_amount, stored_currency: from, currency: to)
      nil -> drop_unread(changeset, attrs)
    end
  end

  # An interest whose security is taken off: no currency reads its security
  # amount any more, and the next security would have given it its own.
  defp drop_unread(changeset, attrs) do
    if changed?(changeset, :security_id) and is_nil(get_field(changeset, :security_id)) and
         not stated?(attrs, :security_amount),
       do: put_change(changeset, :security_amount, nil),
       else: changeset
  end

  # The currencies of the old and the new security where the update keeps the
  # stored security amount from one to the other, else `nil`.
  defp kept_across(%{data: stored} = changeset, attrs) do
    with true <- changed?(changeset, :security_id),
         true <- amount?(stored.security_amount) and not stated?(attrs, :security_amount),
         from when is_binary(from) <- currency_of(Security, stored.security_id),
         to when is_binary(to) and to != from <-
           currency_of(Security, get_field(changeset, :security_id)) do
      {from, to}
    else
      _the_same_currency_or_stated -> nil
    end
  end

  defp validate_new_account_currency(%{data: stored} = changeset, attrs) do
    with true <- changed?(changeset, :cash_account_id),
         false <- get_field(changeset, :type) == "cash_transfer",
         nil <- changeset.errors[:currency_code],
         {from, to} when from != to <- account_currencies(stored, changeset),
         [_ | _] = left_out <- left_out(stored, changeset, attrs, from) do
      Enum.reduce(left_out, without_comparison(changeset, left_out), fn field, acc ->
        currency = if field == :price, do: get_field(changeset, :currency_code), else: to
        refuse_kept(acc, field, stored_currency: from, currency: currency)
      end)
    else
      _nothing_left_out -> changeset
    end
  end

  # The currencies of the stored and the new cash account; `nil` where one
  # of them is missing.
  defp account_currencies(stored, changeset) do
    ids = [stored.cash_account_id, get_field(changeset, :cash_account_id)]

    if Enum.all?(ids, &is_integer/1) do
      currencies =
        from(c in CashAccount, where: c.id in ^ids, select: {c.id, c.currency_code})
        |> Repo.all()
        |> Map.new()

      with [from, to] when is_binary(from) and is_binary(to) <-
             Enum.map(ids, &Map.get(currencies, &1)),
           do: {from, to}
    end
  end

  defp left_out(stored, changeset, attrs, from) do
    price =
      if stored.currency_code == from and changed?(changeset, :currency_code),
        do: [:price],
        else: []

    Enum.filter(@account_currency_fields ++ price, fn field ->
      amount?(Map.fetch!(stored, field)) and not stated?(attrs, field)
    end)
  end

  defp amount?(%Decimal{} = amount), do: not Decimal.equal?(amount, 0)
  defp amount?(nil), do: false

  defp without_comparison(changeset, left_out) do
    if Enum.any?([:gross_amount, :settlement_amount], &(&1 in left_out)) do
      errors =
        Enum.reject(changeset.errors, fn {field, {_message, opts}} ->
          field != :security_amount and opts[:validation] in [:settlement_guard, :stated_cash]
        end)

      %{changeset | errors: errors}
    else
      changeset
    end
  end

  defp refuse_kept(changeset, field, currencies) do
    if changeset.errors[field],
      do: changeset,
      else:
        add_error(changeset, field, @restate_message, [validation: :stated_cash] ++ currencies)
  end

  @doc """
  The stored buys and sells one of whose amounts misses their figures (#1371;
  ADR-0053, amendment of 2026-11-02, point 4, and third amendment of
  2026-12-24), read-only: the cash (`gross_amount`) of every row booked in its
  cash account's currency, with or without a settlement amount, and of one held
  at its rate (#1700), against `quantity × price` plus fees and taxes on a buy,
  less them on a sale; the `security_amount` of one priced in its security's
  currency against `quantity × price` (#1698). A row stays until the operator
  states the amount; an imported row that passed §2 is not listed, whatever its
  price's rounding.

  Returns `%{as_of, note, remedy, tolerance_rule, rows}`. Each row carries
  the stored figures and rate, the security's name, the cash account and its
  currency; for the cash, in that currency, `stored_cash`, `derived_cash` (what
  the figures give, the lots' reading), their `difference` and the `tolerance`;
  for the security amount, in the booking currency, the same four. All are exact
  Decimals, the four of an amount that agrees or is not compared `nil`. Ordered
  by date, then id. Nothing is rewritten.
  """
  @spec report() :: %{
          as_of: Date.t(),
          note: String.t(),
          remedy: String.t(),
          tolerance_rule: String.t(),
          rows: [map()]
        }
  def report do
    rows =
      from(t in Transaction,
        left_join: s in assoc(t, :security),
        left_join: c in CashAccount,
        on: c.id == t.cash_account_id,
        where:
          t.type in ^@trade_types and
            (not is_nil(t.gross_amount) or not is_nil(t.security_amount)),
        order_by: [t.date, t.id],
        select: %{
          id: t.id,
          portfolio_id: t.portfolio_id,
          security_id: t.security_id,
          security_name: s.name,
          security_currency_code: s.currency_code,
          cash_account_id: t.cash_account_id,
          cash_account_currency_code: c.currency_code,
          date: t.date,
          type: t.type,
          currency_code: t.currency_code,
          quantity: t.quantity,
          price: t.price,
          fees: t.fees,
          taxes: t.taxes,
          gross_amount: t.gross_amount,
          settlement_amount: t.settlement_amount,
          settlement_fx_rate: t.settlement_fx_rate,
          security_amount: t.security_amount
        }
      )
      |> Repo.all()
      |> Enum.flat_map(&mismatch_row/1)

    %{
      as_of: Clock.today(),
      note:
        "Stored buys and sells with an amount that misses quantity × price by more than its " <>
          "tolerance: the cash balance reads the stored cash, the FIFO lots, realized gains " <>
          "and the holding's cost read the figures, so they read different amounts. The cash " <>
          "(gross_amount) of a trade booked in its cash account's currency is held against " <>
          "quantity × price plus fees and taxes on a buy, less them on a sale; of one " <>
          "priced in its security's currency against quantity × price at its " <>
          "settlement_fx_rate where it lacks settlement_amount or security_amount, and is " <>
          "the settlement check's where it stores both. Its security_amount is held against " <>
          "quantity × price. The four figures of an amount that agrees or is not compared " <>
          "are null.",
      remedy:
        "State the amount in the booking form (Edit) or with PATCH " <>
          "/api/v1/transactions/:id, a cash as gross_amount, a security amount as " <>
          "security_amount: the amount settled, or the one the figures give. Where the " <>
          "cash is right, the wrong figure is the quantity, the price or its " <>
          "settlement_fx_rate: state that one. " <>
          "A trade that stores its settlement in two currencies states gross_amount, " <>
          "settlement_amount and security_amount together, each as it stands or " <>
          "corrected. Nothing is changed automatically.",
      tolerance_rule:
        "Both sides rounded to two places, as ADR-0053 §2 compares an imported row; a " <>
          "row is listed when they differ by more than a statement's roundings: 0.01, or " <>
          "0.01 plus half a unit where the currency has no decimals; plus |quantity| × half " <>
          "a unit of the price's last digit (read at two to six places, at none to six " <>
          "where the currency has no decimals); plus, unless the quantity is whole, " <>
          "|price| × one unit of the quantity's last digit (read at three to six places), at " <>
          "most 0.50, or 50 where the currency has no decimals. " <>
          "An edit allows a cash the price's rounding only for a price it leaves as " <>
          "stored, a price it sets being exact; a security amount has it on every write. " <>
          "A cash held at a settlement_fx_rate has all of it at that rate, plus 0.01 (or as " <>
          "above) of its own and |quantity × price| × 0.00005 × the larger of 1 and the " <>
          "rate squared, at most a thousandth of the amount: a rate printed to four " <>
          "places, either way round.",
      rows: rows
    }
  end

  # A stored buy or sell always carries its quantity and price (the
  # transactions_buy_sell_required_fields_check constraint).
  defp mismatch_row(row) do
    cash = missed(row.gross_amount, cash_figure(row))
    security = missed(row.security_amount, security_figure(row))

    if cash || security do
      [
        row
        |> Map.drop([:gross_amount, :security_currency_code | @legs])
        |> Map.merge(%{
          stored_cash: cash[:stored],
          derived_cash: cash[:derived],
          difference: cash[:difference],
          tolerance: cash[:tolerance],
          stored_security_amount: security[:stored],
          derived_security_amount: security[:derived],
          security_amount_difference: security[:difference],
          security_amount_tolerance: security[:tolerance]
        })
      ]
    else
      []
    end
  end

  # What the row's figures give for each of its two amounts, with its
  # tolerance; `nil` where they give none.
  defp cash_figure(row) do
    places = %{
      account: row.cash_account_currency_code,
      own_currency?: row.currency_code == row.security_currency_code
    }

    if reading = cash_reading(row, places), do: {reading.derived, reading.tolerance}
  end

  defp security_figure(%{quantity: quantity, price: price, currency_code: currency} = row) do
    if currency == row.security_currency_code,
      do: {Decimal.mult(quantity, price), tolerance(quantity, price, currency)}
  end

  defp missed(%Decimal{} = stored, {derived, tolerance}) do
    difference = Decimal.sub(stored, derived)

    if not within?(stored, derived, tolerance),
      do: %{stored: stored, derived: derived, difference: difference, tolerance: tolerance}
  end

  defp missed(_none_stored, _not_compared), do: nil
end
