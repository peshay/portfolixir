defmodule PortfolixirWeb.Transactions.SettlementForm do
  @moduledoc """
  The booking form's cross-currency settlement (#395 rescoped, pick F3-A of
  board `ux-design-2026-09-23/03-settlement-inputs`; ADR-0015).

  A buy or sell of a security whose currency differs from the depot's cash
  account is a cross-currency settlement: booked in the security's currency,
  its cash leg in the account's. Before this module the form stamped the
  account currency on every booking, so a USD price was saved as euros. Now a
  fieldset asks for the settlement exactly when the two currencies differ:

    * the **settlement amount** in the account currency and the **rate**
      (account units per one security unit) derive each other as either is
      typed; a changed quantity or price re-derives the amount from the rate;
    * both are prefilled from the stored exchange rates on or before the
      booking date and say so — a suggestion, the broker statement wins. The
      amount is worked out at the unrounded rate and rounded once, so it is
      the stored rate's own conversion, which the six places the rate field
      shows miss by a cent on a large trade (#1608);
    * on save the booking carries `security_amount = quantity × price`, the
      settlement amount, and a cash amount computed by the settlement guard's
      own arithmetic (`Ledger.SettlementGuard.expected_cash/4`: plus fees and
      taxes on a buy, less them on a sell), so the form cannot produce a
      booking the guard refuses. The rate itself is not sent: the ledger
      derives it from the two amounts (the broker's actual rate, ADR-0015);
    * a depot whose account is in another currency empties both figures and
      suggests them anew: an amount typed or stored in euros is no amount in
      pounds (`in_account_currency/2`, also run on a save sent before the
      page answered the change).

  Fees and taxes are in the account currency, the currency of the cash leg
  they are part of.

  **A stored trade priced in its security's currency** opens with what it
  stores (`opened/3`), the security amount as a field of its own. A changed
  quantity or price fills in both sides at the booking's own rate, the stored
  amounts' ratio; changed back, the stored amounts are back. A settlement amount
  or a rate the operator types stands as on a new booking, a security amount
  until the quantity or the price changes, and each amount the form holds in
  place of a stored one names that one (`figure/1`). A save with the stored
  figures and amounts sends no amount, only a rate put right, so a note rewrites
  none (ADR-0053, third amendment of 2026-12-24, #1698). A stored cash that
  misses the settlement is named beside the cash the form gives, which goes into
  every save that has the ledger compare the two.

  **The importer's form stays as it is.** The Portfolio Performance importer
  books a cross-currency trade in the *account's* currency (price in EUR, the
  two settlement legs stored beside it). Editing such a row keeps that form:
  it opens with `settlement_mode = "account"`, which suppresses the fieldset,
  so its figures are never re-read as a booking in the security's currency.
  The page shows its cash, also where the row stores none, and both legs as
  fields of their own, and a save states all three (ADR-0053, second
  amendment of 2026-12-24, #1669). A security in a third currency empties the
  leg in the security's: the stored one is in the old one's. Nor is
  the row read in another account's currency:
  the row keeps its currency whatever depot is chosen (`kept_currency/2`),
  and the ledger refuses one whose cash account is in another.

  **A row without its legs keeps its stored currency** (ADR-0015, amendment
  of 2026-11-01, #1335). A buy or sell stored in another currency than its
  security's with no settlement amount (an import made before #1196, with no
  hub rate for its day) opens with `settlement_mode = "stored"`: no fieldset,
  the price read in the row's `currency_code`, and a save that sends none of
  the settlement fields. It becomes a cross-currency booking only through the
  rate backfill's derivation, never through an edit in the drawer.
  """

  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Fx
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.StatedCash
  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.DecimalInput
  alias PortfolixirWeb.Format

  @trade_types ["buy", "sell"]
  @fields [
    "settlement_amount",
    "settlement_fx_rate",
    "settlement_source",
    "settlement_mode",
    "settlement_currency"
  ]
  @trade_fields ["quantity", "price"]
  # What a suggestion is worked out from: its pair, its day and the trade.
  @suggestion_targets ["security_id", "securities_account_id", "date", "type" | @trade_fields]
  # What moves the security amount of a stored trade: its figures, and the
  # currency they are in.
  @traded_targets ["security_id" | @trade_fields]
  @typed_sources ["amount", "rate"]
  @amount_fields ["settlement_amount", "security_amount"]

  @typedoc """
  What a stored trade priced in its security's currency opens with (`opened/3`):
  its two currencies as `pair`, its figures, both amounts of its settlement and
  its rate; `at`, the two amounts whose ratio is the booking's own rate; and
  `stored`, each amount it stores with its currency, and the rate it stores;
  `cash_misses?`, whether its cash is not the one its settlement gives.
  """
  @type opened :: map()

  @doc """
  The two currencies when the form describes a cross-currency trade, else nil.
  """
  @spec pair(map(), [map()], [map()]) :: %{security: String.t(), account: String.t()} | nil
  def pair(%{"settlement_mode" => mode}, _securities_accounts, _securities)
      when mode in ["account", "stored"],
      do: nil

  def pair(params, securities_accounts, securities) do
    with true <- params["type"] in @trade_types,
         %{cash_account: %{currency_code: account}} <-
           find_by_id(securities_accounts, params["securities_account_id"]),
         %{currency_code: security} when is_binary(security) and security != account <-
           find_by_id(securities, params["security_id"]) do
      %{security: security, account: account}
    else
      _same_currency_or_incomplete -> nil
    end
  end

  defp find_by_id(list, id) when is_binary(id) and id != "",
    do: Enum.find(list, &(to_string(&1.id) == id))

  defp find_by_id(_list, _id), do: nil

  @doc """
  The form with its settlement emptied where the fields that sent it asked
  for another currency than the pair's account (`settlement_currency`, the
  fieldset's hidden field); any other form as it is.
  """
  @spec in_account_currency(map(), map() | nil) :: map()
  def in_account_currency(%{"settlement_currency" => asked} = params, %{account: account})
      when asked != account do
    params
    |> Map.drop(["settlement_source", "settlement_currency"])
    |> Map.merge(%{"settlement_amount" => "", "settlement_fx_rate" => ""})
  end

  def in_account_currency(params, _pair), do: params

  @doc """
  The form's derivation on a change event. `target` is the field the
  operator just edited (the event's `_target`), `opened` what a stored trade
  opened with (`opened/3`), `nil` for any other form.
  """
  @spec derive(map(), String.t() | nil, map() | nil, opened() | nil) :: map()
  def derive(params, target, pair, opened \\ nil)

  def derive(%{"settlement_mode" => "account"} = params, _target, nil, _opened), do: params

  def derive(params, _target, nil, nil),
    do: Map.drop(params, @fields -- ["settlement_mode"])

  def derive(params, _target, nil, _opened),
    do: Map.drop(params, ["security_amount" | @fields] -- ["settlement_mode"])

  # The figure the operator typed last is authoritative (closing act, both
  # hunters: a note or a fee used to re-derive the amount from the rounded
  # rate, moving the broker's figure by a cent). A typed amount survives a
  # changed quantity or price — the rate follows it; a typed rate makes the
  # amount follow it; nothing else re-derives a typed figure. Only a
  # suggestion (the stored rate) is refreshed when the pair, the date or the
  # trade changes, from the stored rate each time, never from the rounded one
  # the form shows (#1608).
  #
  # A typed security amount is quantity × price in the statement's rounding, so
  # it types no settlement: the next quantity or price works both out anew.
  def derive(params, target, pair, opened) do
    params = params |> in_account_currency(pair) |> follow_figures(target, pair, opened)
    security_amount = security_amount(params)
    amount = decimal(params["settlement_amount"])
    rate = decimal(params["settlement_fx_rate"])
    typed = params["settlement_source"] in @typed_sources

    cond do
      target == "settlement_amount" ->
        params
        |> Map.put("settlement_source", "amount")
        |> put_rate(ratio(amount, security_amount))

      target == "security_amount" ->
        follow_security_amount(params, pair, opened)

      target == "settlement_fx_rate" ->
        follow_rate(params, rate, security_amount, pair, opened)

      typed and target in @traded_targets ->
        follow_typed(params, security_amount, amount, rate)

      typed ->
        params

      own_pair?(pair, opened) ->
        follow_own(params, target, opened)

      is_nil(rate) or target in @suggestion_targets ->
        prefill(params, pair, security_amount)

      true ->
        params
    end
  end

  # The security amount a stored trade's form holds is quantity × price, and the
  # stored one while both are the stored figures.
  defp follow_figures(params, _target, _pair, nil), do: params

  defp follow_figures(params, target, pair, opened) do
    if target in @traded_targets or not Map.has_key?(params, "security_amount") do
      amount =
        if own_pair?(pair, opened) and same_figures?(params, opened, [:quantity, :price]),
          do: opened.security_amount,
          else: StatedCash.traded_amount(decimal(params["quantity"]), decimal(params["price"]))

      Map.put(params, "security_amount", if(amount, do: amount_form(amount), else: ""))
    else
      params
    end
  end

  # The settlement at the booking's own rate, the stored one while the figures
  # are the stored ones.
  defp follow_own(%{"settlement_source" => "own"} = params, target, _opened)
       when target not in @trade_fields,
       do: params

  defp follow_own(params, _target, opened) do
    params = Map.put(params, "settlement_source", "own")

    if same_figures?(params, opened, [:quantity, :price, :security_amount]) do
      params
      |> Map.put("settlement_amount", amount_form(opened.settlement_amount))
      |> put_rate(opened.settlement_fx_rate)
    else
      security_amount = security_amount(params)
      settlement = StatedCash.settlement_of(security_amount, opened.at)
      params |> put_amount(settlement) |> put_rate(ratio(settlement, security_amount))
    end
  end

  # A typed security amount: the euros follow a rate typed or suggested, and
  # the booking's own where the stored dollars are not its quantity × price, so
  # its euros are other figures' too; otherwise the rate follows the two. What
  # was typed before it stays what it was.
  defp follow_security_amount(params, pair, opened) do
    source = params["settlement_source"]
    security_amount = security_amount(params)

    cond do
      source == "stored" ->
        prefill(params, pair, security_amount)

      source == "rate" or (source == "own" and contradicts?(opened)) ->
        put_amount(params, product(security_amount, decimal(params["settlement_fx_rate"])))

      true ->
        put_rate(params, ratio(decimal(params["settlement_amount"]), security_amount))
    end
  end

  defp contradicts?(%{security_amount: amount, quantity: quantity, price: price, pair: pair}),
    do: not StatedCash.traded?(amount, quantity, price, pair.security)

  # A typed rate moves the euros. An emptied one states none: typed euros stand
  # without it, otherwise the booking's own rate stands in, or the suggested
  # one, so no amount is left that belongs to a rate the form no longer shows.
  defp follow_rate(params, %Decimal{} = rate, security_amount, _pair, _opened) do
    params
    |> Map.put("settlement_source", "rate")
    |> put_amount(product(security_amount, rate))
  end

  defp follow_rate(%{"settlement_source" => "amount"} = params, nil, _amount, _pair, _opened),
    do: params

  defp follow_rate(params, nil, security_amount, pair, opened) do
    if own_pair?(pair, opened),
      do: params |> Map.delete("settlement_source") |> follow_own(nil, opened),
      else: prefill(params, pair, security_amount)
  end

  defp own_pair?(pair, opened), do: opened != nil and opened.pair == pair

  # Whether the ledger reads the saved rate off the two amounts. A stored trade
  # saved with its amounts keeps its rate or sends one put right, and a trade
  # worth nothing sends the form's.
  defp rate_derived?(form, pair, opened),
    do: not own_pair?(pair, opened) and not same?(security_amount(form) || 1, 0)

  defp same_figures?(params, opened, fields),
    do: Enum.all?(fields, &same?(decimal(params[to_string(&1)]), Map.fetch!(opened, &1)))

  # A blank fee is none.
  defp same?(one, other), do: Decimal.equal?(one || 0, other || 0)

  defp follow_typed(%{"settlement_source" => "amount"} = params, security_amount, amount, _rate),
    do: put_rate(params, ratio(amount, security_amount))

  defp follow_typed(params, security_amount, _amount, rate),
    do: put_amount(params, product(security_amount, rate))

  defp ratio(%Decimal{} = amount, %Decimal{} = security_amount) do
    if Decimal.compare(security_amount, 0) == :gt, do: Decimal.div(amount, security_amount)
  end

  defp ratio(_amount, _security_amount), do: nil

  defp product(%Decimal{} = security_amount, %Decimal{} = rate),
    do: Decimal.mult(security_amount, rate)

  defp product(_security_amount, _rate), do: nil

  @doc """
  The rate a cross-currency trade under entry settles at, account units per
  one security unit: the two amounts' own ratio, unrounded, as the ledger
  derives it on save; the typed rate while the amounts do not give one; nil
  without either.
  """
  @spec rate(map(), map() | nil) :: Decimal.t() | nil
  def rate(_params, nil), do: nil

  def rate(params, _pair) do
    ratio(decimal(params["settlement_amount"]), security_amount(params)) ||
      decimal(params["settlement_fx_rate"])
  end

  defp prefill(params, pair, security_amount) do
    case stored_rate(pair, params["date"]) do
      {:ok, rate} ->
        params
        |> Map.put("settlement_source", "stored")
        |> put_rate(rate)
        |> put_amount(product(security_amount, rate))

      :error ->
        params
        |> Map.put("settlement_source", "none")
        |> Map.put("settlement_fx_rate", "")
        |> Map.put("settlement_amount", "")
    end
  end

  defp stored_rate(pair, date) do
    with {:ok, date} <- BoundedDate.parse(date),
         {:ok, rate} <- Fx.rate(pair.security, pair.account, date) do
      {:ok, rate}
    else
      _no_date_or_rate -> :error
    end
  end

  # A derived figure is written in the page's locale (#869): only the
  # separator follows the page; the rate keeps six places, the amount two.
  defp put_rate(params, nil), do: params

  defp put_rate(params, rate),
    do: Map.put(params, "settlement_fx_rate", rate |> Decimal.round(6) |> plain())

  defp put_amount(params, nil), do: params

  defp put_amount(params, amount),
    do: Map.put(params, "settlement_amount", amount |> Decimal.round(2) |> DecimalInput.value())

  @doc """
  The params the ledger receives on save. `{:error, errors}` when a
  cross-currency trade has no settlement amount — named on the field rather
  than left to the ledger's rate error, which names a field the form does not
  show.
  """
  @spec prepare(map(), map() | nil, opened() | nil) ::
          {:ok, map()} | {:error, %{String.t() => String.t()}}
  def prepare(params, pair, opened \\ nil)

  # The importer's account-currency form states its cash and both sides of its
  # settlement in fields of their own (ADR-0053, second amendment of
  # 2026-12-24, #1669); the ledger reads the rate off the two.
  def prepare(%{"settlement_mode" => "account"} = params, nil, _opened),
    do: {:ok, Map.drop(params, @fields -- ["settlement_amount"])}

  # Leaving the pair (an edit to a security in the account's currency): the
  # legs and the cash amount they implied go, or the booking keeps a cash
  # amount its new figures do not produce (closing act, edge-case hunter).
  def prepare(%{"settlement_mode" => "security"} = params, nil, _opened) do
    {:ok,
     params
     |> Map.drop(@fields)
     |> Map.merge(%{
       "security_amount" => nil,
       "settlement_amount" => nil,
       "settlement_fx_rate" => nil,
       "gross_amount" => nil
     })}
  end

  def prepare(params, nil, _opened), do: {:ok, Map.drop(params, @fields)}

  def prepare(params, pair, opened) do
    # A form without the field states quantity × price.
    shown = Enum.filter(@amount_fields, &(&1 != "security_amount" or is_map_key(params, &1)))
    required = gettext("is required when the security and the cash account differ in currency")

    case Enum.filter(shown, &is_nil(decimal(params[&1]))) do
      [] ->
        with {:ok, prepared} <- prepare_settled(params, pair),
             do: {:ok, keep_stored(prepared, params, own_pair?(pair, opened) && opened)}

      left_out ->
        {:error, Map.new(left_out, &{&1, required})}
    end
  end

  # A stored trade saved with the figures and amounts it stores sends none, with
  # its side and its costs unchanged no cash either; a rate the form shows for the
  # stored one goes along. The form's own figures are compared: "974.075", as
  # `prepared` holds one, is ambiguous on a German page.
  defp keep_stored(prepared, _params, false), do: prepared

  defp keep_stored(prepared, params, opened) do
    if same_figures?(params, opened, [:quantity, :price, :settlement_amount, :security_amount]) do
      prepared
      |> Map.drop(@amount_fields)
      |> keep_rate(decimal(params["settlement_fx_rate"]) || opened.settlement_fx_rate, opened)
      |> keep_cash(params, opened)
      |> state_amounts(prepared, opened)
    else
      prepared
    end
  end

  # A cash that misses the rate it is held at takes both amounts along: the
  # ledger asks for them where the rate is rounded, and names a wrong one.
  defp state_amounts(kept, prepared, %{stored: stored} = opened) do
    at_rate = StatedCash.settlement_of(opened.security_amount, opened.at)

    if is_map_key(kept, "gross_amount") and not same?(at_rate, opened.settlement_amount) and
         nil in [stored.settlement_amount, stored.security_amount],
       do:
         kept
         |> Map.merge(Map.take(prepared, @amount_fields))
         |> Map.put_new("settlement_fx_rate", plain_string(opened.settlement_fx_rate)),
       else: kept
  end

  defp keep_rate(prepared, rate, opened) do
    if same?(rate, opened.stored.settlement_fx_rate),
      do: Map.delete(prepared, "settlement_fx_rate"),
      else: Map.put(prepared, "settlement_fx_rate", plain_string(rate))
  end

  # A cash that misses the settlement goes along where the ledger compares them:
  # this form has no field a refusal could name.
  defp keep_cash(prepared, params, opened) do
    if params["type"] == opened.type and same_figures?(params, opened, [:fees, :taxes]) and
         not (opened.cash_misses? and compared?(prepared, params, opened)),
       do: Map.delete(prepared, "gross_amount"),
       else: prepared
  end

  # An amount typed, another depot or security, and the first rate of a trade
  # that lacks its security amount, which is compared at that rate.
  defp compared?(prepared, params, opened) do
    moved? = &(params[to_string(&1)] != to_string(Map.fetch!(opened, &1)))

    params["settlement_source"] != "own" or
      Enum.any?([:securities_account_id, :security_id], moved?) or
      (is_nil(opened.stored.security_amount) and is_map_key(prepared, "settlement_fx_rate"))
  end

  defp prepare_settled(params, pair) do
    amount = decimal(params["settlement_amount"])
    security_amount = security_amount(params)
    expected = cash_for(params, amount)

    if expected && Decimal.negative?(expected) do
      {:error, %{"settlement_amount" => gettext("is less than the fees and taxes of this sale")}}
    else
      {:ok,
       params
       |> Map.drop(@fields)
       |> Map.merge(%{
         "currency_code" => pair.security,
         "security_amount" => security_amount && plain_string(security_amount),
         "settlement_amount" => plain_string(amount),
         # The ledger derives the rate from the two amounts (the broker's
         # actual rate, ADR-0015); a trade worth nothing has no amounts to
         # derive it from, so the form's rate is recorded instead.
         "settlement_fx_rate" => zero_trade_rate(security_amount, params),
         "gross_amount" => cash_string(expected)
       })}
    end
  end

  defp cash_for(params, settlement) do
    SettlementGuard.expected_cash(
      params["type"],
      settlement,
      decimal(params["fees"]),
      decimal(params["taxes"])
    )
  end

  # No cash moves on a trade worth nothing: no cash amount is recorded.
  defp cash_string(%Decimal{} = expected) do
    if Decimal.eq?(expected, 0), do: nil, else: plain_string(expected)
  end

  defp cash_string(nil), do: nil

  defp zero_trade_rate(%Decimal{} = security_amount, params) do
    with true <- Decimal.eq?(security_amount, 0),
         %Decimal{} = rate <- decimal(params["settlement_fx_rate"]) do
      plain_string(rate)
    else
      _derived_by_the_ledger -> nil
    end
  end

  defp zero_trade_rate(_security_amount, _params), do: nil

  defp plain_string(decimal), do: Decimal.to_string(decimal, :normal)

  @doc """
  The fieldset's values for a stored booking (the edit drawer); a row in the
  importer's account-currency form is marked so it edits as it was booked.
  """
  @spec from_transaction(%Transaction{}, [map()]) :: map()
  def from_transaction(%Transaction{settlement_amount: %Decimal{}} = transaction, securities) do
    case find_by_id(securities, to_string(transaction.security_id)) do
      %{currency_code: currency} when currency != transaction.currency_code ->
        %{
          "settlement_mode" => "account",
          "settlement_amount" => plain(transaction.settlement_amount),
          "security_amount" =>
            if(transaction.security_amount, do: plain(transaction.security_amount), else: "")
        }

      _booked_in_the_security_currency ->
        %{
          "settlement_mode" => "security",
          "settlement_amount" => amount_form(transaction.settlement_amount),
          "settlement_fx_rate" =>
            transaction.settlement_fx_rate && plain(transaction.settlement_fx_rate),
          "settlement_source" => "amount"
        }
    end
  end

  def from_transaction(%Transaction{} = transaction, securities) do
    cond do
      legless(transaction, securities) ->
        %{"settlement_mode" => "stored"}

      # A rate stored without either amount (#1290's rate-only row) opens in
      # the rate field as stored, as if typed: the settlement amount typed
      # beside it then derives the rate the ledger keeps (closing act, S1).
      match?(%Decimal{}, transaction.settlement_fx_rate) ->
        %{
          "settlement_fx_rate" => plain(transaction.settlement_fx_rate),
          "settlement_source" => "rate"
        }

      true ->
        %{}
    end
  end

  @doc """
  What a stored trade priced in its security's currency and settled in its
  account's opens with: its figures, both sides of its settlement and its rate;
  `nil` for every other booking. One without a security amount opens with
  quantity × price, one without a settlement amount with its cash before fees
  and taxes, one without a rate with the one the two give. One that lacks either
  amount, or stores two of nothing, follows the rate it stores (#1700).
  """
  @spec opened(%Transaction{}, [map()], [map()]) :: opened() | nil
  def opened(%Transaction{type: type} = transaction, securities, cash_accounts)
      when type in @trade_types do
    %{currency_code: currency, settlement_fx_rate: rate, fees: fees, taxes: taxes} = transaction
    before_costs = SettlementGuard.trade_amount(type, transaction.gross_amount, fees, taxes)

    with %Decimal{} = settlement <- transaction.settlement_amount || before_costs,
         %{currency_code: ^currency} <-
           find_by_id(securities, to_string(transaction.security_id)),
         %{currency_code: account} when account != currency <-
           find_by_id(cash_accounts, to_string(transaction.cash_account_id)) do
      amounts = %{
        settlement_amount: settlement,
        security_amount:
          transaction.security_amount ||
            StatedCash.traded_amount(transaction.quantity, transaction.price)
      }

      transaction
      |> Map.take([:type, :quantity, :price, :fees, :taxes, :securities_account_id, :security_id])
      |> Map.merge(amounts)
      |> Map.merge(%{
        settlement_fx_rate: if(rate?(rate), do: rate, else: StatedCash.own_rate(amounts)),
        pair: %{security: currency, account: account},
        at: own_ratio(transaction) || amounts,
        stored: %{
          settlement_amount: in_currency(transaction.settlement_amount, account),
          security_amount: in_currency(transaction.security_amount, currency),
          gross_amount: in_currency(transaction.gross_amount, account),
          settlement_fx_rate: rate
        },
        cash_misses?: not SettlementGuard.settled?(%{transaction | settlement_amount: settlement})
      })
    else
      _one_currency_or_the_accounts -> nil
    end
  end

  def opened(%Transaction{}, _securities, _cash_accounts), do: nil

  defp in_currency(amount, currency), do: amount && {amount, currency}

  # The stored rate of a trade whose two amounts show none: it lacks one, or it
  # was booked at price 0, and both are 0.
  defp own_ratio(%{settlement_fx_rate: rate} = transaction) do
    if rate?(rate) and is_nil(StatedCash.own_rate(transaction)),
      do: %{settlement_amount: rate, security_amount: Decimal.new(1)}
  end

  defp rate?(rate), do: rate != nil and Decimal.positive?(rate)

  @doc "The fieldset's values for what a stored trade opens with."
  @spec opened_form(opened() | nil) :: map()
  def opened_form(nil), do: %{}

  def opened_form(opened) do
    %{
      "settlement_mode" => "security",
      "settlement_source" => "own",
      "settlement_amount" => amount_form(opened.settlement_amount),
      "security_amount" => amount_form(opened.security_amount),
      "settlement_fx_rate" => opened.settlement_fx_rate && plain(opened.settlement_fx_rate)
    }
  end

  @doc """
  The currency a stored booking keeps whatever depot its correction names:
  its own, where it opens in the importer's account-currency form or without
  its legs; `nil` where the depot's cash account sets it.
  """
  @spec kept_currency(%Transaction{}, [map()]) :: String.t() | nil
  def kept_currency(%Transaction{} = transaction, securities) do
    if from_transaction(transaction, securities)["settlement_mode"] in ["account", "stored"],
      do: transaction.currency_code
  end

  @doc """
  The currencies of a buy or sell stored in another currency than its
  security's without a settlement amount (ADR-0015, amendment of
  2026-11-01, #1335): `%{booking: stored, security: security's}`, else nil.
  """
  @spec legless(%Transaction{}, [map()]) :: %{booking: String.t(), security: String.t()} | nil
  def legless(
        %Transaction{type: type, settlement_amount: nil, currency_code: booking} = transaction,
        securities
      )
      when type in @trade_types and is_binary(booking) do
    case find_by_id(securities, to_string(transaction.security_id)) do
      %{currency_code: security} when is_binary(security) and security != booking ->
        %{booking: booking, security: security}

      _same_currency_or_unknown ->
        nil
    end
  end

  def legless(%Transaction{}, _securities), do: nil

  # What the form's own field holds, where it shows one, else quantity × price.
  defp security_amount(%{"security_amount" => typed}), do: decimal(typed)

  defp security_amount(params) do
    with %Decimal{} = quantity <- decimal(params["quantity"]),
         %Decimal{} = price <- decimal(params["price"]) do
      Decimal.mult(quantity, price)
    end
  end

  # The one decimal-input rule (#869): typed text in the page's locale, or a
  # figure the booking form's boundary has already read. Finite only (E25 S4,
  # F17): `NaN` or `Infinity` is no amount or rate.
  defp decimal(value) do
    case DecimalInput.parse(value) do
      {:ok, decimal} -> decimal
      _blank_or_refused -> nil
    end
  end

  defp plain(decimal), do: decimal |> Decimal.normalize() |> DecimalInput.value()

  # The settlement amount opens in the form its derivation writes (#869
  # review round): two places, as `put_amount/2` rounds, so the field does
  # not switch from "1664,4" to "1664,40" once a rate is typed. Only padded,
  # never rounded: a stored figure with more places keeps them.
  defp amount_form(decimal) do
    normalized = Decimal.normalize(decimal)

    normalized
    |> Decimal.round(max(-normalized.exp, 2))
    |> DecimalInput.value()
  end

  @doc "The sentence that names the booking's own rate, `nil` without one."
  @spec own_rate_note(Decimal.t() | nil, %{security: String.t(), account: String.t()}) ::
          String.t() | nil
  def own_rate_note(nil, _pair), do: nil

  def own_rate_note(rate, pair) do
    gettext(
      "The settlement amounts follow this booking's own rate, %{rate} %{account} per %{security}.",
      rate: plain(rate),
      account: pair.account,
      security: pair.security
    )
  end

  # The booking day in running text reads the page's language (Sprint 19
  # U3): the date field's ISO, once it reads as a date (the shared rule,
  # `BoundedDate`), goes through `Format.date`; a text that does not read yet
  # is said as typed. An ISO date must not break at its hyphens in the narrow
  # drawer; a non-breaking hyphen (U+2011) keeps it one word.
  defp unbroken_date(text) do
    shown =
      case BoundedDate.parse(text) do
        {:ok, date} -> Format.date(date)
        {:error, _reason} -> to_string(text)
      end

    String.replace(shown, "-", "\u2011")
  end

  attr(:field, :string, required: true)
  attr(:label, :string, required: true)
  attr(:form, :map, required: true)
  attr(:errors, :map, required: true)
  attr(:help, :string, default: nil)
  attr(:described, :string, default: nil)
  attr(:stored, :any, default: nil)

  @doc """
  One figure of a settlement. Where the form holds another amount than the
  booking stores (`stored`, with its currency), the stored one stands beside
  it: what the form fills in never takes a statement's figure unsaid (#1698).
  """
  def figure(%{field: field, form: form} = assigns) do
    text = joined([assigns.help, stored_line(assigns.stored, decimal(form[field]))])
    error = assigns.errors[field] && "tx-error-#{field}"
    # Names of their own: one equal to its attribute again would not be sent.
    ids = joined([error, text && "#{field}-help", assigns.described])
    assigns = assign(assigns, text: text, ids: ids)

    ~H"""
    <label>
      <span><%= @label %></span>
      <input
        name={"transaction[#{@field}]"}
        value={@form[@field]}
        inputmode="decimal"
        class="num"
        aria-invalid={@errors[@field] && "true"}
        aria-describedby={@ids}
      />
      <p :if={@errors[@field]} id={"tx-error-#{@field}"} class="field-error" role="alert">
        <%= @errors[@field] %>
      </p>
      <p :if={@text} id={"#{@field}-help"} class="form-help"><%= @text %></p>
    </label>
    """
  end

  defp joined(parts) do
    if Enum.any?(parts), do: parts |> Enum.filter(& &1) |> Enum.join(" ")
  end

  # Never beside the figure it would name again.
  defp stored_line({%Decimal{} = stored, currency}, shown) do
    if is_nil(shown) or Format.money(shown) != Format.money(stored),
      do: gettext("Stored: %{amount}.", amount: "#{Format.money(stored)} #{currency}")
  end

  defp stored_line(_none_stored, _shown), do: nil

  # The cash a save would book, beside the stored one, where that one is not
  # what the settlement gives, or moves with no stored settlement to name (#1698).
  defp cash_line(form, pair, opened) do
    settlement = opened && decimal(form["settlement_amount"])
    cash = settlement && cash_for(form, settlement)
    beside = cash && stored_line(opened.stored.gross_amount, cash)

    if cash && (opened.cash_misses? || (beside && opened.stored.settlement_amount == nil)) do
      amount = "#{Format.money(cash)} #{pair.account}"
      joined([gettext("Cash amount: %{amount}.", amount: amount), beside])
    end
  end

  # The fieldset's fields, each with what the booking stores for it.
  defp figures(%{account: account, security: security}, opened) do
    amount = &gettext("Settlement amount (%{account})", account: &1)
    rate = gettext("Rate %{account} per %{security}", account: account, security: security)

    [
      {"settlement_amount", amount.(account), opened && opened.stored.settlement_amount},
      opened && {"security_amount", amount.(security), opened.stored.security_amount},
      {"settlement_fx_rate", rate, nil}
    ]
    |> Enum.filter(& &1)
  end

  attr(:pair, :map, required: true)
  attr(:form, :map, required: true)
  attr(:errors, :map, required: true)
  attr(:opened, :any, default: nil)

  @doc """
  The fieldset (board 03, variant A): shown when the currencies differ, the
  two linked inputs, where the suggestion came from, and the guard in one
  sentence so its 422 never surprises. A stored trade's form (`opened/3`)
  shows the security amount between the two and names the booking's own rate.
  """
  def fieldset(assigns) do
    assigns = assign(assigns, :cash_line, cash_line(assigns.form, assigns.pair, assigns.opened))

    ~H"""
    <fieldset id="settlement-fieldset" class="settlement-fieldset">
      <legend>
        <%= gettext("Settlement in %{account}", account: @pair.account) %>
        <span class="settlement-fieldset__pair">
          · <%= gettext("security in %{security}, account in %{account}",
            security: @pair.security,
            account: @pair.account
          ) %>
        </span>
      </legend>
      <input type="hidden" name="transaction[settlement_source]" value={@form["settlement_source"]} />
      <input type="hidden" name="transaction[settlement_currency]" value={@pair.account} />
      <div class="form-grid">
        <.figure
          :for={{field, label, stored} <- figures(@pair, @opened)}
          field={field}
          label={label}
          form={@form}
          errors={@errors}
          described="settlement-help"
          stored={stored}
        />
      </div>
      <p id="settlement-help" class="form-help" data-role="settlement-help">
        <%= case @form["settlement_source"] do %>
          <% "stored" -> %>
            <%= gettext("Rate suggested from the stored exchange rates on or before %{date}.",
              date: unbroken_date(@form["date"])
            ) %>
          <% "none" -> %>
            <%= gettext(
              "No stored exchange rate on or before %{date} — enter the settlement amount from the broker statement.",
              date: unbroken_date(@form["date"])
            ) %>
          <% "own" -> %>
            <%= own_rate_note(StatedCash.own_rate(@opened.at), @pair) %>
          <% _entered -> %>
        <% end %>
        <%= if rate_derived?(@form, @pair, @opened),
          do:
            gettext("The saved rate follows from the amounts in %{security} and %{account}.",
              security: @pair.security,
              account: @pair.account
            ) %>
        <%= gettext(
          "The cash amount is the settlement amount plus fees and taxes on a buy, less them on a sale; fees and taxes are in %{account}.",
          account: @pair.account
        ) %>
        <strong :if={@cash_line} data-role="settlement-cash"><%= @cash_line %></strong>
      </p>
    </fieldset>
    """
  end
end
