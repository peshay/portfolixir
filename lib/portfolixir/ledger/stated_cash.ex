defmodule Portfolixir.Ledger.StatedCash do
  @moduledoc """
  An edit of a trade's figures states its cash (ADR-0053, amendment of
  2026-11-02, #1371), and with it the settlement of a trade booked in its
  cash account's currency (its second amendment of 2026-12-24, #1669).

  A buy or a sell that stores a cash amount (`gross_amount`) and no
  settlement legs is read two ways: the cash projection reads the stored
  cash, the FIFO lots (and the holding's cost, quantity × price) read the
  figures. ADR-0053 §2 keeps the two together at import, to the cent. This
  module keeps them together on every later write:

    * an update that changes the **quantity, the price, the fees or the
      taxes** of such a row, or turns a buy into a sell or back (the
      relation's sign flips), must state `gross_amount` too, or it is
      refused on `gross_amount`; the stored cash is the broker's figure, so
      it is never re-derived behind the operator's back (answer (b));
    * the stated cash must agree with the new figures **to the cent, as §2
      asks of an imported row**: `quantity × price + fees + taxes` on a
      buy, `− fees − taxes` on a sell (`SettlementGuard.expected_cash/4`),
      both sides rounded to two places as §2 rounds them, within
      `tolerance/2`: a cent, plus the stored price's own rounding (below)
      while the edit leaves the price as stored; a price the edit sets is
      exact, so its tolerance is the cent alone;
    * an update that states a cash alone, different from the stored one,
      is checked against the stored figures the same way: the row keeps
      the relation on every write (the amendment's point 1);
    * an update that turns another kind (a dividend, a delivery) into a buy
      or a sell brings it under the relation in the same write: the cash it
      keeps or states must agree with the trade's figures. A trade it books
      in another currency than its cash account's, with a rate and no
      settlement amount, states its cash instead, in the account's currency
      as a new one does (ADR-0015): the figures are in the other currency,
      so they give none to compare;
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

  **A cash account in another currency** (ADR-0015: the settlement amount,
  the cash, the fees and the taxes are in the cash account's currency). An
  update that moves a booking onto one states each of these it stores anew,
  or it is refused on every one it leaves out (`validate_new_currency/2`):
  no rate converts a stored amount, and kept it would be read as that many
  units of the new account's currency.

  **Risk tier (ADR-0036):** how a stored booking is corrected. Nothing here
  rewrites a stored row; `report/0` is read-only.
  """

  import Ecto.Changeset, only: [get_field: 2, add_error: 4, changed?: 2]
  import Ecto.Query, only: [from: 2]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Journal
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Repo

  @trade_types ["buy", "sell"]
  @figure_fields [:quantity, :price, :fees, :taxes]

  @required_message "is required when quantity, price, fees, taxes or buy/sell change on a " <>
                      "booking that stores its cash"
  @settlement_message "is required when quantity, price, fees, taxes, buy/sell or the cash " <>
                        "change on a booking that stores its settlement"
  @mismatch_message "does not match quantity × price, fees and taxes — expected %{expected}"
  @restate_message "is stored in %{stored_currency}: state it in %{currency}"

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
  its cash, and either carries no settlement amount or is booked in its cash
  account's currency (`in_account_currency?/3`). A settlement amount exempts
  only a trade priced in another currency than its cash.
  """
  @spec applies?(Transaction.t() | map()) :: boolean()
  def applies?(%{type: type, gross_amount: %Decimal{}, settlement_amount: settlement} = row)
      when type in @trade_types do
    is_nil(settlement) or
      in_account_currency?(
        Map.get(row, :currency_code),
        Map.get(row, :cash_account_id),
        Map.get(row, :security_id)
      )
  end

  def applies?(_row), do: false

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
            type: String.t(),
            cash: Decimal.t(),
            fees: Decimal.t() | nil,
            taxes: Decimal.t() | nil
          },
          %{settlement_amount: Decimal.t() | nil, security_amount: Decimal.t() | nil}
        ) :: %{settlement_amount: Decimal.t(), security_amount: Decimal.t() | nil}
  def settlement_at_own_rate(%{type: type, cash: cash, fees: fees, taxes: taxes}, stored) do
    settlement = SettlementGuard.trade_amount(type, cash, fees, taxes)

    %{
      settlement_amount: settlement,
      security_amount: in_security_currency(settlement, stored)
    }
  end

  @doc """
  The rate a stored settlement shows, its settlement amount over its
  security amount at six places, as the ledger derives one; `nil` without
  the two.
  """
  @spec own_rate(%{settlement_amount: Decimal.t() | nil, security_amount: Decimal.t() | nil}) ::
          Decimal.t() | nil
  def own_rate(%{
        settlement_amount: %Decimal{} = settlement,
        security_amount: %Decimal{} = security
      }) do
    if amount?(security), do: settlement |> Decimal.div(security) |> Decimal.round(6)
  end

  def own_rate(_stored), do: nil

  # Multiplied first: 909.09 × 2,000.00 ÷ 1,818.18 is 1,000.00 exactly, where
  # the rate in between would be rounded.
  defp in_security_currency(settlement, %{
         settlement_amount: %Decimal{} = stored,
         security_amount: %Decimal{} = security
       }) do
    if amount?(stored),
      do: settlement |> Decimal.mult(security) |> Decimal.div(stored) |> Decimal.round(2)
  end

  defp in_security_currency(_settlement, _stored), do: nil

  @doc """
  The difference a stated cash may show against the cash `quantity` at
  `price` derives: one cent (ADR-0016 §4) plus |quantity| × half a unit of
  the price's last digit, read at two to six places (the moduledoc's "The
  price's own rounding"). 10 at 81.00: 0.01 + 10 × 0.005 = 0.06.
  """
  @spec tolerance(Decimal.t(), Decimal.t()) :: Decimal.t()
  def tolerance(%Decimal{} = quantity, %Decimal{} = price) do
    quantity
    |> Decimal.abs()
    |> Decimal.mult(half_unit(price))
    |> Decimal.add(SettlementGuard.tolerance())
  end

  defp half_unit(price) do
    %Decimal{exp: exp} = Decimal.normalize(price)
    places = exp |> min(-2) |> max(-6)
    Decimal.new(1, 5, places - 1)
  end

  @doc """
  Whether `cash` agrees with `derived`, the cash `quantity` at `price` gives:
  both rounded to two places, as ADR-0053 §2 compares an imported row's
  readings, and apart by no more than `tolerance/2`.
  """
  @spec agrees?(Decimal.t(), Decimal.t(), Decimal.t(), Decimal.t()) :: boolean()
  def agrees?(%Decimal{} = cash, %Decimal{} = derived, quantity, price),
    do: within?(cash, derived, tolerance(quantity, price))

  defp within?(cash, derived, tolerance) do
    cash
    |> Decimal.round(2)
    |> Decimal.sub(Decimal.round(derived, 2))
    |> Decimal.abs()
    |> Decimal.compare(tolerance) != :gt
  end

  # An edit's tolerance: the stored price keeps its own rounding, a price
  # the edit sets is exact, so the cent alone (the sprint PR's closing act:
  # 100,000 at 0.10 would otherwise allow 500.01), unless the caller says it
  # is a rounded one: the import correction's, which its file derives from
  # the cash as the import does.
  defp edit_tolerance(changeset, opts) do
    if changed?(changeset, :price) and not Keyword.get(opts, :rounded_price, false),
      do: SettlementGuard.tolerance(),
      else: tolerance(get_field(changeset, :quantity), get_field(changeset, :price))
  end

  @doc """
  The update step: `changeset` is an update of a stored row built from
  `attrs`, the caller's attributes, which alone tell whether an amount was
  stated (a stated cash equal to the stored one is no change). Refuses on
  `gross_amount` an update of the four figures, or of the type between buy
  and sell, of a row the rule covers that states no cash, or states one the
  new figures do not agree with (`agrees?/4`, the cent alone when the edit
  sets the price), a cash stated alone the stored figures do not agree
  with, and a cash stated null or blank alone ("can't be blank"); leaves
  every other write alone. Of a row that stores its settlement and stays in
  another currency than its security, the same updates, and a cash stated
  alone, state `settlement_amount` and `security_amount` too, or are refused
  on each one left out or empty (#1669). The row the update stores is covered as the
  stored one is (`applies?/1`): a settlement amount the update sends is no
  exemption for a trade booked in its account's currency (#1493, N-05). An
  update that turns a trade priced in its security's currency into one
  booked in its account's is checked in the same write: its kept or stated
  cash against the new figures, a figure changed or not (Sprint 35's closing
  act). So is one that turns another kind into a buy or a sell the rule
  covers, which states its cash where it is booked in another currency than
  its cash account's.

  `rounded_price: true` says that a price the update sets is a rounded
  figure and keeps its own rounding (`tolerance/2`): the import correction's.
  """
  @spec validate(Ecto.Changeset.t(), map(), keyword()) :: Ecto.Changeset.t()
  def validate(%Ecto.Changeset{data: %Transaction{} = stored} = changeset, attrs, opts \\ [])
      when is_map(attrs) do
    cond do
      entered?(stored, changeset) ->
        check_kept(changeset, opts)

      retyped?(stored, changeset) ->
        if settled_in_account_currency?(changeset),
          do: check_kept(changeset, opts),
          else: check_stated(changeset, stated?(attrs, :gross_amount))

      not (applies?(stored) and covered?(changeset)) ->
        changeset

      triggered?(changeset) ->
        check(changeset, attrs, opts)

      cleared?(changeset) ->
        add_error(changeset, :gross_amount, "can't be blank", validation: :required)

      true ->
        changeset
    end
  end

  # The row as the update stores it: no settlement amount, or one booked in
  # its cash account's currency (#1493, N-05: a caller's settlement amount is
  # no way past the rule).
  defp covered?(changeset),
    do: is_nil(get_field(changeset, :settlement_amount)) or booked_in_account?(changeset)

  defp booked_in_account?(changeset) do
    in_account_currency?(
      get_field(changeset, :currency_code),
      get_field(changeset, :cash_account_id),
      get_field(changeset, :security_id)
    )
  end

  # --- S35 closing act begin ---
  # An update that brings a stored-cash trade into the rule's scope: the
  # stored row a trade priced in its security's currency with its legs (the
  # settlement guard's), the row the update stores a buy or a sell booked in
  # its account's currency with a cash. The kept or stated cash must agree
  # with the new figures, a figure changed or not (the L-lane lens of the
  # closing act: a new security and price, or a new security and currency
  # alone, stored 806.00 against 906.00). An update that keeps the row in its
  # security's currency is left to the guard, as before.
  defp entered?(stored, changeset) do
    stored_cash_trade?(stored) and not applies?(stored) and
      get_field(changeset, :type) in @trade_types and
      not is_nil(get_field(changeset, :gross_amount)) and
      booked_in_account?(changeset)
  end

  defp stored_cash_trade?(%Transaction{type: type, gross_amount: %Decimal{}})
       when type in @trade_types,
       do: true

  defp stored_cash_trade?(_stored), do: false

  # The kept or the stated cash against the new figures, the rule's own
  # message; an error the cast already put on the cash stands alone.
  defp check_kept(changeset, opts) do
    if changeset.errors[:gross_amount],
      do: changeset,
      else: check_agreement(changeset, get_field(changeset, :gross_amount), opts)
  end

  # --- S35 closing act end ---

  # Another kind that becomes a buy or a sell: a dividend's credit or a
  # delivery's amount says nothing of what the trade cost, so the cash the
  # row stores after the update, kept or stated, must agree with its figures.
  # A trade priced in its security's currency with its legs is the settlement
  # guard's, whose triggers name the type; without a cash the ledger books
  # the figures.
  defp retyped?(%Transaction{type: type}, changeset) do
    type not in @trade_types and get_field(changeset, :type) in @trade_types and
      not is_nil(get_field(changeset, :gross_amount)) and covered?(changeset)
  end

  # Whether the booking is in its cash account's currency, so its cash and
  # its figures are one currency's.
  defp settled_in_account_currency?(changeset) do
    account_id = get_field(changeset, :cash_account_id)
    currency = get_field(changeset, :currency_code)

    is_nil(account_id) or is_nil(currency) or account_in?(account_id, currency)
  end

  defp check_stated(changeset, true), do: changeset
  defp check_stated(changeset, false), do: refuse_unstated(:gross_amount, changeset)

  # A cash stated null or blank, no figure changed, on a row that stays a
  # buy or a sell: the stored cash is the broker's, so clearing it would let
  # the cash projection re-derive it behind the operator's back (the sprint
  # PR's closing act). A blank cast is nil, so "" is refused the same way.
  defp cleared?(changeset) do
    changed?(changeset, :gross_amount) and is_nil(get_field(changeset, :gross_amount)) and
      get_field(changeset, :type) in @trade_types
  end

  # The four figures, a buy turned into a sell or back (the relation's sign
  # flips), and a cash stated alone: the amendment's point 1, the row
  # "keeps the §2 relation on every write".
  defp triggered?(changeset) do
    Enum.any?(@figure_fields, &changed?(changeset, &1)) or
      (changed?(changeset, :type) and get_field(changeset, :type) in @trade_types) or
      (changed?(changeset, :gross_amount) and not is_nil(get_field(changeset, :gross_amount)))
  end

  defp stated?(attrs, field),
    do: Map.has_key?(attrs, field) or Map.has_key?(attrs, Atom.to_string(field))

  # Every reason at once: each amount left out on its own field, and the cash
  # against the new figures where it was stated.
  defp check(changeset, attrs, opts) do
    left_out = Enum.reject([:gross_amount | legs(changeset)], &given?(changeset, attrs, &1))
    changeset = Enum.reduce(left_out, without_comparison(changeset, left_out), &refuse_unstated/2)

    check_kept(changeset, opts)
  end

  defp given?(changeset, attrs, field),
    do: stated?(attrs, field) and not is_nil(get_field(changeset, field))

  # The settlement the row stores beside its cash, while the row the update
  # stores is of a security in another currency than its booking's (#1669);
  # in one currency they convert nothing.
  defp legs(%{data: stored} = changeset) do
    case Enum.filter([:settlement_amount, :security_amount], &Map.fetch!(stored, &1)) do
      [] ->
        []

      legs ->
        if security_in?(get_field(changeset, :security_id), get_field(changeset, :currency_code)),
          do: [],
          else: legs
    end
  end

  defp security_in?(security_id, currency_code)
       when is_integer(security_id) and is_binary(currency_code) do
    Repo.exists?(
      from(s in Security, where: s.id == ^security_id and s.currency_code == ^currency_code)
    )
  end

  defp security_in?(_security_id, _currency_code), do: true

  defp refuse_unstated(:gross_amount, changeset),
    do: add_error(changeset, :gross_amount, @required_message, validation: :stated_cash)

  defp refuse_unstated(leg, changeset),
    do: add_error(changeset, leg, @settlement_message, validation: :stated_cash)

  defp check_agreement(changeset, cash, opts) do
    derived =
      derived_cash(
        get_field(changeset, :type),
        get_field(changeset, :quantity),
        get_field(changeset, :price),
        get_field(changeset, :fees),
        get_field(changeset, :taxes)
      )

    if is_nil(derived) or
         within?(cash, derived, edit_tolerance(changeset, opts)) do
      changeset
    else
      add_error(changeset, :gross_amount, @mismatch_message,
        expected: Decimal.round(derived, 2),
        validation: :stated_cash
      )
    end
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
  """
  @spec validate_new_currency(Ecto.Changeset.t(), map()) :: Ecto.Changeset.t()
  def validate_new_currency(%Ecto.Changeset{data: %Transaction{} = stored} = changeset, attrs)
      when is_map(attrs) do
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
        Enum.reject(changeset.errors, fn {_field, {_message, opts}} ->
          opts[:validation] in [:settlement_guard, :stated_cash]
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
  The stored buys and sells whose cash misses their figures (#1371;
  ADR-0053, amendment of 2026-11-02, point 4), read-only: every row the
  rule covers (a stored cash, and no settlement amount or a booking in its
  cash account's currency: `applies?/1`, so a row an update stored past the
  rule before #1493 or #1669 is listed too) whose `gross_amount`
  does not agree (`agrees?/4`) with `quantity × price` plus fees and taxes
  on a buy, less them on a sale. A row edited before the rule keeps its
  figures here until the operator states the cash; an imported row that
  passed §2 is not listed, whatever its price's rounding.

  Returns `%{as_of, note, remedy, tolerance_rule, rows}`. Each row carries
  the stored figures, the security's name, the cash account, `stored_cash`
  (the `gross_amount` the cash projection reads), `derived_cash` (what the
  figures give, the lots' reading), `difference` (`stored_cash -
  derived_cash`) and the row's `tolerance` (`tolerance/2`), all exact
  Decimals; ordered by date, then id. Nothing is rewritten.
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
          t.type in ^@trade_types and not is_nil(t.gross_amount) and
            (is_nil(t.settlement_amount) or t.currency_code == c.currency_code),
        order_by: [t.date, t.id],
        select: %{
          id: t.id,
          portfolio_id: t.portfolio_id,
          security_id: t.security_id,
          security_name: s.name,
          cash_account_id: t.cash_account_id,
          date: t.date,
          type: t.type,
          currency_code: t.currency_code,
          quantity: t.quantity,
          price: t.price,
          fees: t.fees,
          taxes: t.taxes,
          gross_amount: t.gross_amount
        }
      )
      |> Repo.all()
      |> Enum.flat_map(&mismatch_row/1)

    %{
      as_of: Clock.today(),
      note:
        "Stored buys and sells whose cash amount (gross_amount) misses quantity × price " <>
          "plus fees and taxes on a buy, less them on a sale, by more than its tolerance: " <>
          "the cash balance reads the stored cash, the FIFO lots, realized gains and the " <>
          "holding's cost read the figures, so they read different amounts. A trade " <>
          "booked in its cash account's currency is listed with or without a settlement " <>
          "amount; one priced in its security's currency with a settlement amount is the " <>
          "settlement check's.",
      remedy:
        "State the cash in the booking form (Edit) or as gross_amount with PATCH " <>
          "/api/v1/transactions/:id: the amount settled, or the one the figures give. " <>
          "A trade that stores its settlement in two currencies states settlement_amount " <>
          "and security_amount with it. Nothing is changed automatically.",
      tolerance_rule:
        "Both sides rounded to two places, as ADR-0053 §2 compares an imported row; a " <>
          "row is listed when they differ by more than 0.01 plus |quantity| × half a unit " <>
          "of the price's last digit (read at two to six places), the price's own rounding " <>
          "at import. An edit allows that rounding only for a price it leaves as stored; a " <>
          "price it sets is checked to the cent.",
      rows: rows
    }
  end

  # A stored buy or sell always carries its quantity and price (the
  # transactions_buy_sell_required_fields_check constraint).
  defp mismatch_row(row) do
    derived = derived_cash(row.type, row.quantity, row.price, row.fees, row.taxes)

    if is_nil(derived) or agrees?(row.gross_amount, derived, row.quantity, row.price) do
      []
    else
      {stored, row} = Map.pop!(row, :gross_amount)

      [
        Map.merge(row, %{
          stored_cash: stored,
          derived_cash: derived,
          difference: Decimal.sub(stored, derived),
          tolerance: tolerance(row.quantity, row.price)
        })
      ]
    end
  end
end
