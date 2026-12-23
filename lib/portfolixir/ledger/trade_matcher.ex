defmodule Portfolixir.Ledger.TradeMatcher do
  @moduledoc """
  FIFO trade matcher.

  Folds a chronological list of buy/sell transactions for one security
  into:

  - `:open_lots`    — remaining unmatched buy quantities (oldest first)
  - `:closed_trades` — realised round-trips, one entry per sell, with
                      weighted-average cost basis across consumed lots and
                      the consumed lots themselves (`lots`: open date,
                      quantity taken, prorated cost; #984); its
                      `realized_pnl_pct` is `nil` where its basis is zero
                      (#1142)
  - `:orphan_sells` — sell quantities with no preceding buy stock, so the
                      caller can surface them rather than silently losing
                      data; the closed trade of the same sell carries the
                      sell's fees and taxes prorated by the quantity it
                      closes, the rest going with the orphan quantity,
                      except where that quantity is no more than what the
                      splits' rounding can leave: they stay as recorded

  All math is `Decimal`. The matcher is pure and database-agnostic.

  It adds each row's `fees` and `taxes` to `quantity × price`, so they must
  be in the price's currency. A booking records them in its cash account's
  currency (`Ledger.SettlementGuard`); for a cross-currency trade booked in
  the security's currency, `Ledger` converts them at the trade's own stored
  `settlement_fx_rate` before they arrive here (the ADR-0015 amendment of
  2026-10-07, #1108). The rate is transaction data, never a lookup.

  A closed trade is in its sell's `currency_code`, whatever booked its lots
  (the ADR-0015 amendment of 2026-10-09, point 2, #1198). A lot booked in
  that currency enters as booked; a lot booked in another enters through
  its own stored legs, which `Ledger` hands over as transaction data
  (`:legs`, `%{currency => %{unit_price, fees, taxes}}`), never through a
  rate looked up. A lot with no leg in the sell's currency makes the trade
  unavailable (point 3), and so does a lot or a sell priced in a third
  currency (`:third_currency`), even where the two share it: it keeps the
  sell's own figures, `nil` for every figure derived from the lots, its
  `unavailable_reason` and `lots_missing_leg` (each such lot's open date,
  booking currency and `reason`; a third-currency sell names every lot it
  closes). The reason is, first match wins: `:third_currency` where the sell
  or a lot it names is priced in a third currency; `:other_account_currency`
  where a lot was paid through an account in neither the security's currency
  nor the sale's, so no leg of it can be in the sale's currency; `:zero_amount`
  where a lot of zero amount lacks its leg, which the rate backfill does not
  complete; else `:missing_settlement_leg`, which a rate for the lot's date
  fixes (#1310, #1311). A third-currency sell's `proceeds`,
  `sell_fees` and `sell_taxes` are `nil` too: its fees are in its account's
  currency, under its price's code no figure. A trade whose sell and lots
  share one currency, not a third, computes exactly as before (point 4); its
  `unavailable_reason` is `nil` and `lots_missing_leg` `[]`.

  An available trade whose sell closes a lot booked in another currency also
  carries `cash_result` (the amendment's note of 2026-10-31): the trade re-read
  in the currency of the cash its sell moved (`:cash_currency`, transaction
  data), the sell and each lot through the same stored legs, so its
  `realized` is the cash the bookings moved. It is `nil` where the sell or a
  lot has no leg in that currency, where a lot's buy moved cash in another,
  and for a trade whose sell and lots share one currency.

  Matching still considers only the priced `buy`/`sell` kinds. A `split`
  (ADR-0028 §3) is a named mandatory change site: it scales open lot
  quantities by its ratio and divides the per-share `buy_price`, keeping
  each lot's total cost invariant (`decorate_open_lot` computes
  quantity x buy_price). The queue is the security's across every portfolio
  (the ADR-0015 amendment of 2026-10-09), and a sale consumes the oldest lot
  whatever portfolio bought it, so a split scales **every** open lot when
  its date passes, whatever portfolio label the lot carries (security
  review 2026-10-12, K09; owner decision T-21). A split is booked one row
  per positioned portfolio (ADR-0028 §1); the rows of one event — the same
  date and the same normalized ratio — scale the queue once.
  """

  alias Portfolixir.Ledger.Projection

  @zero Decimal.new(0)
  # One unit of the scale a split rounds a quantity to (ADR-0028 §3): half
  # of it is what rounding one lot may lose, the other half what rounding a
  # position may add.
  @split_unit Decimal.new("0.000001")

  # A trade's reason is its lots' first in this order: a cause no rate
  # fixes comes before one a rate does (#1310, #1311).
  @reason_order [:third_currency, :other_account_currency, :zero_amount, :missing_settlement_leg]

  @type tx :: %{
          required(:type) => String.t(),
          required(:date) => Date.t(),
          required(:quantity) => Decimal.t(),
          required(:price) => Decimal.t(),
          optional(:id) => term(),
          optional(:portfolio_id) => term(),
          optional(:fees) => Decimal.t(),
          optional(:taxes) => Decimal.t(),
          optional(:currency_code) => String.t(),
          optional(:legs) => %{optional(String.t()) => map()},
          optional(:third_currency) => boolean(),
          optional(:cash_currency) => String.t() | nil,
          optional(:split_ratio_numerator) => pos_integer(),
          optional(:split_ratio_denominator) => pos_integer()
        }

  @doc """
  Match `transactions` (any chronological order — they will be sorted by
  the shared `{date, intra_day_order, id}` replay order, oldest first, so a
  split applies before its day's trades) into open lots, closed trades and
  orphan sells.
  """
  @spec match([tx()]) :: %{
          open_lots: list(map()),
          closed_trades: list(map()),
          orphan_sells: list(map())
        }
  def match(transactions) when is_list(transactions) do
    sorted = Projection.replay_sort(transactions)

    state = %{
      lots: :queue.new(),
      closed: [],
      orphans: [],
      splits: MapSet.new(),
      split_rounding: @zero
    }

    final =
      Enum.reduce(sorted, state, fn tx, acc ->
        case tx.type do
          "buy" -> handle_buy(acc, tx)
          "sell" -> handle_sell(acc, tx)
          "split" -> handle_split(acc, tx)
          _ -> acc
        end
      end)

    %{
      open_lots: :queue.to_list(final.lots),
      closed_trades: Enum.reverse(final.closed),
      orphan_sells: Enum.reverse(final.orphans)
    }
  end

  defp handle_buy(state, tx) do
    lot = %{
      open_date: tx.date,
      quantity: tx.quantity,
      original_quantity: tx.quantity,
      buy_price: tx.price,
      buy_fees: fee(tx, :fees),
      buy_taxes: fee(tx, :taxes),
      currency_code: Map.get(tx, :currency_code),
      # ADR-0033 lot legs: per-unit security-currency basis (nil when no
      # native leg is derivable) and the per-unit settlement leg with its
      # currency. Callers that pass plain trade maps default to the
      # transaction price — the same-currency degenerate pair.
      buy_price_native: Map.get(tx, :native_unit_price, tx.price),
      settlement_unit_price: Map.get(tx, :settlement_unit_price, tx.price),
      settlement_currency: Map.get(tx, :settlement_currency, Map.get(tx, :currency_code)),
      # #1198: the lot in each other currency its stored legs reach, per
      # share with its fees and taxes in that currency (`Ledger`).
      legs: Map.get(tx, :legs, %{}),
      # Point 3: a lot priced in a third currency enters no closed trade.
      third_currency: Map.get(tx, :third_currency, false),
      # #1310: the security's currency, the other end of the lot's own legs.
      security_currency: Map.get(tx, :security_currency),
      # The note of 2026-10-31: the currency of the cash the lot's buy moved.
      cash_currency: Map.get(tx, :cash_currency),
      # The portfolio that bought the lot; a split scales the lot whatever
      # it is (K09).
      portfolio_id: Map.get(tx, :portfolio_id)
    }

    %{state | lots: :queue.in(lot, state.lots)}
  end

  # Scales every open lot of the security's queue, whatever its portfolio
  # (K09, T-21): lot quantity multiplies by p/q (quantized once at volume
  # scale 6, ADR-0028 §3), the per-share buy_price divides by the ratio at
  # full precision, so the lot's total cost stays invariant. Fee/tax
  # prorating stays consistent because `original_quantity` scales alongside
  # `quantity`. The event's other rows (one per portfolio, ADR-0028 §1) find
  # it applied and scale nothing.
  defp handle_split(state, tx) do
    ratio = normalized_ratio(tx.split_ratio_numerator, tx.split_ratio_denominator)
    event = {tx.date, ratio}

    if MapSet.member?(state.splits, event) do
      state
    else
      lots =
        state.lots
        |> :queue.to_list()
        |> Enum.map(&scale_lot(&1, ratio))

      %{
        state
        | lots: :queue.from_list(lots),
          splits: MapSet.put(state.splits, event),
          split_rounding: split_rounding(state.split_rounding, ratio, length(lots))
      }
    end
  end

  # The most by which the open lots can sum to less than the shares held
  # because each lot is rounded at a split and the position once (ADR-0028
  # §3, the note of 2026-10-28): one unit per lot, and what earlier splits
  # left, scaled with the shares.
  defp split_rounding(carried, {numerator, denominator}, lots) do
    carried
    |> Decimal.mult(numerator)
    |> Decimal.div(denominator)
    |> Decimal.add(Decimal.mult(@split_unit, lots))
  end

  defp normalized_ratio(numerator, denominator) do
    divisor = Integer.gcd(numerator, denominator)
    {div(numerator, divisor), div(denominator, divisor)}
  end

  defp scale_lot(lot, {numerator, denominator} = ratio) do
    %{
      lot
      | quantity: Projection.scale_quantity(lot.quantity, ratio),
        original_quantity: Projection.scale_quantity(lot.original_quantity, ratio),
        buy_price: lot.buy_price |> Decimal.mult(denominator) |> Decimal.div(numerator),
        # The per-unit legs divide like the buy price, so the lot's total
        # cost pair stays invariant through the split (ADR-0028 §3).
        buy_price_native: scale_unit_price(lot.buy_price_native, numerator, denominator),
        settlement_unit_price:
          scale_unit_price(lot.settlement_unit_price, numerator, denominator),
        legs:
          Map.new(lot.legs, fn {currency, leg} ->
            {currency,
             %{leg | unit_price: scale_unit_price(leg.unit_price, numerator, denominator)}}
          end)
    }
  end

  defp scale_unit_price(nil, _numerator, _denominator), do: nil

  defp scale_unit_price(%Decimal{} = price, numerator, denominator),
    do: price |> Decimal.mult(denominator) |> Decimal.div(numerator)

  defp handle_sell(state, tx) do
    consume(state, tx.quantity, tx, [])
  end

  defp consume(state, remaining_sell_qty, tx, consumed_lots) do
    if Decimal.equal?(remaining_sell_qty, 0) do
      finalize_sell(state, tx, consumed_lots, Decimal.new(0))
    else
      case :queue.out(state.lots) do
        {:empty, _} ->
          orphan_state =
            if consumed_lots == [] do
              %{state | orphans: [orphan(tx, remaining_sell_qty) | state.orphans]}
            else
              # We consumed at least one lot; record the closed trade for
              # what we did consume AND log the remainder as orphan so the
              # caller knows the sell over-shot.
              partial_orphan = orphan(tx, remaining_sell_qty)
              %{state | orphans: [partial_orphan | state.orphans]}
            end

          finalize_sell(orphan_state, tx, consumed_lots, remaining_sell_qty)

        {{:value, lot}, rest} ->
          cond do
            Decimal.compare(lot.quantity, remaining_sell_qty) in [:gt] ->
              # Lot has more than enough — partial consume, lot stays.
              remaining_in_lot = Decimal.sub(lot.quantity, remaining_sell_qty)
              consumed = %{lot | quantity: remaining_sell_qty}
              residual_lot = %{lot | quantity: remaining_in_lot}
              new_lots = :queue.in_r(residual_lot, rest)

              finalize_sell(
                %{state | lots: new_lots},
                tx,
                [consumed | consumed_lots],
                Decimal.new(0)
              )

            Decimal.equal?(lot.quantity, remaining_sell_qty) ->
              # Exact consume — lot fully consumed.
              finalize_sell(%{state | lots: rest}, tx, [lot | consumed_lots], Decimal.new(0))

            true ->
              # Lot fully consumed, still need more.
              new_remaining = Decimal.sub(remaining_sell_qty, lot.quantity)
              consume(%{state | lots: rest}, new_remaining, tx, [lot | consumed_lots])
          end
      end
    end
  end

  defp finalize_sell(state, _tx, [], _remaining), do: state

  defp finalize_sell(state, tx, consumed_lots, _remaining_after_orphan) do
    consumed = Enum.reverse(consumed_lots)
    currency = Map.get(tx, :currency_code)

    # Point 3: a sell priced in a third currency carries its fees in its
    # account's currency, which no leg converts into its price's, so no lot
    # it closes enters it.
    entered =
      if Map.get(tx, :third_currency, false),
        do: Enum.map(consumed, &{:missing, :third_currency, &1}),
        else: Enum.map(consumed, &enter(&1, currency))

    trade =
      case Enum.reject(entered, &match?({:ok, _lot}, &1)) do
        [] ->
          tx
          |> closed_trade(Enum.map(entered, fn {:ok, lot} -> lot end), state.split_rounding)
          |> Map.put(:cash_result, cash_result(tx, consumed, state.split_rounding))

        missing ->
          unavailable_trade(tx, consumed, missing, state.split_rounding)
      end

    %{state | closed: [trade | state.closed]}
  end

  @doc """
  An open lot as it enters a sale in `currency` (#1198; the ADR-0015
  amendment of 2026-10-09, point 2), for the matcher and for the preview of a
  sale not stored yet (`Ledger.sell_consumption_preview/3`).

  A lot enters the sell's currency as booked where it is booked in it, so a
  one-currency trade computes exactly as before (point 4); otherwise through
  its own stored leg in that currency, its price per share and its fees and
  taxes replaced by the leg's, or not at all (point 3), with the reason. A
  lot priced in a third currency enters not at all, even a sell in that
  currency: its fees are in its account's currency (point 3 ahead of point 4,
  the note of 2026-10-31).
  """
  @spec enter(map(), String.t() | nil) :: {:ok, map()} | {:missing, atom(), map()}
  def enter(%{third_currency: true} = lot, _currency), do: {:missing, :third_currency, lot}
  def enter(%{currency_code: currency} = lot, currency), do: {:ok, lot}

  def enter(lot, currency) do
    case Map.get(lot.legs, currency) do
      %{unit_price: %Decimal{} = price, fees: %Decimal{} = fees, taxes: %Decimal{} = taxes} ->
        {:ok, %{lot | buy_price: price, buy_fees: fees, buy_taxes: taxes}}

      _no_leg ->
        {:missing, missing_reason(lot, currency), lot}
    end
  end

  # Why a lot has no leg in the sale's currency (#1310, #1311). Its own legs
  # reach only the security's currency and its account's: a sale in neither
  # is a currency no stored leg of the lot can ever bridge, whatever rate is
  # stored (:other_account_currency). A lot of zero amount (a free
  # allotment) is one the rate backfill does not complete (:zero_amount).
  # Otherwise the leg could be stored, from a rate for the lot's date or by
  # hand (:missing_settlement_leg).
  defp missing_reason(lot, currency) do
    reachable = Enum.filter([lot.security_currency, lot.cash_currency], &is_binary/1)

    cond do
      length(reachable) == 2 and currency not in reachable -> :other_account_currency
      Decimal.equal?(lot.buy_price, 0) -> :zero_amount
      true -> :missing_settlement_leg
    end
  end

  # The ADR-0015 amendment's note of 2026-10-31 (#1198): a trade whose sell
  # closes a lot booked in another currency, re-read in the currency of the
  # cash its sell moved, through the same stored legs: the sell as booked
  # where it is booked in that currency, else at its settlement leg; each lot
  # as booked where it is booked in it, else at its settlement leg, and only
  # where its own buy moved cash in that currency. Its result is the cash the
  # bookings moved, the sell's less the lots' (prorated), fees and taxes as
  # recorded. `nil` where a side has no such leg, and for a trade whose sell
  # and lots share one currency (point 4), which keeps the close-date
  # conversion.
  defp cash_result(tx, consumed, split_rounding) do
    cash = Map.get(tx, :cash_currency)

    with true <- is_binary(cash),
         true <- Enum.any?(consumed, &(&1.currency_code != Map.get(tx, :currency_code))),
         {:ok, sell} <- sell_in(tx, cash),
         {:ok, lots} <- lots_in(consumed, cash) do
      %{currency_code: cash, realized: closed_trade(sell, lots, split_rounding).realized_pnl_abs}
    else
      _no_cash_leg -> nil
    end
  end

  defp sell_in(%{currency_code: currency} = tx, currency), do: {:ok, tx}

  defp sell_in(tx, currency) do
    case Map.get(Map.get(tx, :legs, %{}), currency) do
      %{unit_price: %Decimal{} = price, fees: %Decimal{} = fees, taxes: %Decimal{} = taxes} ->
        {:ok, Map.merge(tx, %{price: price, fees: fees, taxes: taxes})}

      _no_leg ->
        :error
    end
  end

  defp lots_in(consumed, currency) do
    Enum.reduce_while(consumed, {:ok, []}, fn lot, {:ok, acc} ->
      with ^currency <- lot.cash_currency,
           {:ok, entered} <- enter(lot, currency) do
        {:cont, {:ok, [entered | acc]}}
      else
        _no_leg -> {:halt, :error}
      end
    end)
    |> case do
      {:ok, lots} -> {:ok, Enum.reverse(lots)}
      :error -> :error
    end
  end

  # Point 3: never summed. The sell's own figures stay; every figure derived
  # from the lots is nil; the reason and the lots that lack their leg are
  # named, each with its own reason, so a reader can say what fixes it: a
  # third currency, which no rate fixes, comes first (#1310). A sell priced
  # in a third currency states no proceeds: its fees and taxes are in its
  # account's currency, which no leg converts into its price's.
  defp unavailable_trade(tx, consumed, missing, split_rounding) do
    total_qty = sum_decimals(consumed, & &1.quantity)

    {sell_fees, sell_taxes, proceeds} =
      if Map.get(tx, :third_currency, false) do
        {nil, nil, nil}
      else
        {fees, taxes} = sell_costs(tx, total_qty, split_rounding)
        {fees, taxes, proceeds(total_qty, tx.price, fees, taxes)}
      end

    reasons = Enum.map(missing, fn {:missing, lot_reason, _lot} -> lot_reason end)
    reason = Enum.find(@reason_order, &(&1 in reasons))

    %{
      open_date: List.first(consumed).open_date,
      close_date: tx.date,
      quantity: total_qty,
      avg_buy_price: nil,
      avg_sell_price: tx.price,
      buy_fees: nil,
      buy_taxes: nil,
      sell_fees: sell_fees,
      sell_taxes: sell_taxes,
      basis: nil,
      proceeds: proceeds,
      realized_pnl_abs: nil,
      realized_pnl_pct: nil,
      holding_period_days: holding_period_days(consumed, tx.date, total_qty),
      currency_code: Map.get(tx, :currency_code),
      lots: Enum.map(consumed, &%{open_date: &1.open_date, quantity: &1.quantity, cost: nil}),
      unavailable_reason: reason,
      lots_missing_leg:
        Enum.map(missing, fn {:missing, lot_reason, lot} ->
          %{open_date: lot.open_date, currency_code: lot.currency_code, reason: lot_reason}
        end),
      cash_result: nil
    }
  end

  # The sell's fees and taxes for the quantity its lots cover: as recorded,
  # digit for digit, where they cover all of it, else prorated as a lot's
  # are. The rest goes with the orphan quantity, which is in no figure. A
  # quantity no larger than the splits' rounding is no share that came from
  # elsewhere: selling all a split left is a sale the lots cover.
  defp sell_costs(tx, matched_qty, split_rounding) do
    fees = fee(tx, :fees)
    taxes = fee(tx, :taxes)
    uncovered = Decimal.sub(tx.quantity, matched_qty)

    if Decimal.compare(uncovered, split_rounding) == :gt,
      do: {prorate(fees, matched_qty, tx.quantity), prorate(taxes, matched_qty, tx.quantity)},
      else: {fees, taxes}
  end

  defp proceeds(quantity, price, fees, taxes) do
    quantity |> Decimal.mult(price) |> Decimal.sub(fees) |> Decimal.sub(taxes)
  end

  defp holding_period_days(consumed, close_date, total_qty) do
    consumed
    |> Enum.reduce(Decimal.new(0), fn lot, acc ->
      days = Decimal.new(Date.diff(close_date, lot.open_date))
      Decimal.add(acc, Decimal.mult(lot.quantity, days))
    end)
    |> safe_div(total_qty)
    |> Decimal.round(0)
    |> Decimal.to_integer()
  end

  defp closed_trade(tx, consumed, split_rounding) do
    total_qty = sum_decimals(consumed, & &1.quantity)

    # Use the sum of lot-level gross amounts as the basis (not avg * qty)
    # to avoid Decimal.div precision drift when ratios don't terminate.
    gross_basis =
      Enum.reduce(consumed, Decimal.new(0), fn lot, acc ->
        Decimal.add(acc, Decimal.mult(lot.quantity, lot.buy_price))
      end)

    weighted_buy_price = safe_div(gross_basis, total_qty)

    allocated_buy_fees =
      consumed
      |> Enum.reduce(Decimal.new(0), fn lot, acc ->
        Decimal.add(acc, prorate(lot.buy_fees, lot.quantity, lot.original_quantity))
      end)

    allocated_buy_taxes =
      consumed
      |> Enum.reduce(Decimal.new(0), fn lot, acc ->
        Decimal.add(acc, prorate(lot.buy_taxes, lot.quantity, lot.original_quantity))
      end)

    {sell_fees, sell_taxes} = sell_costs(tx, total_qty, split_rounding)

    basis =
      gross_basis
      |> Decimal.add(allocated_buy_fees)
      |> Decimal.add(allocated_buy_taxes)

    proceeds = proceeds(total_qty, tx.price, sell_fees, sell_taxes)

    realized = Decimal.sub(proceeds, basis)
    realized_pct = return_on(realized, basis)

    %{
      open_date: List.first(consumed).open_date,
      close_date: tx.date,
      quantity: total_qty,
      avg_buy_price: weighted_buy_price,
      avg_sell_price: tx.price,
      buy_fees: allocated_buy_fees,
      buy_taxes: allocated_buy_taxes,
      sell_fees: sell_fees,
      sell_taxes: sell_taxes,
      basis: basis,
      proceeds: proceeds,
      realized_pnl_abs: realized,
      realized_pnl_pct: realized_pct,
      holding_period_days: holding_period_days(consumed, tx.date, total_qty),
      currency_code: Map.get(tx, :currency_code),
      lots: Enum.map(consumed, &consumed_lot/1),
      unavailable_reason: nil,
      lots_missing_leg: []
    }
  end

  # #984 (Sprint 17 T1): the lots a sell consumed, oldest first, each with
  # the cost the trade's basis already counts for it — quantity × buy price
  # plus the lot's buy fees and taxes prorated by the quantity taken, through
  # the same `prorate/3` the basis uses. Their costs sum to `basis` exactly
  # where every prorated share terminates; where one does not, the two sums
  # round in a different order at Decimal's precision and may part in the
  # last digit (1E-31 in the closing act's probe, money lens note 1), which
  # the six-place rate cannot see. The annualized return
  # (`Ledger.TradeReturn`) solves over these flows, each at its own open
  # date, rather than over one averaged date.
  defp consumed_lot(lot) do
    %{open_date: lot.open_date, quantity: lot.quantity, cost: lot_cost(lot)}
  end

  @doc """
  The cost a lot carries for its `quantity` — quantity × buy price plus its
  buy fees and taxes prorated by that quantity — in the lot's currency: what
  a consumed lot's `cost` states (#984), and for an open lot what is still
  open of it. The security merge preview sums it over the open lots (K11).
  """
  @spec lot_cost(map()) :: Decimal.t()
  def lot_cost(lot) do
    fees = prorate(lot.buy_fees, lot.quantity, lot.original_quantity)
    taxes = prorate(lot.buy_taxes, lot.quantity, lot.original_quantity)

    lot.quantity
    |> Decimal.mult(lot.buy_price)
    |> Decimal.add(fees)
    |> Decimal.add(taxes)
  end

  defp orphan(tx, qty) do
    %{
      date: tx.date,
      quantity: qty,
      price: tx.price,
      currency_code: Map.get(tx, :currency_code)
    }
  end

  defp fee(tx, key) do
    case Map.get(tx, key) do
      nil -> Decimal.new(0)
      %Decimal{} = d -> d
      other -> Decimal.new(to_string(other))
    end
  end

  defp sum_decimals(list, fun) do
    Enum.reduce(list, Decimal.new(0), fn item, acc -> Decimal.add(acc, fun.(item)) end)
  end

  # Avoid the `consumed / original * fees` Decimal.div round-trip when
  # consumed equals original — common path for full-lot consumes.
  defp prorate(value, consumed, original) do
    cond do
      Decimal.equal?(value, 0) -> Decimal.new(0)
      Decimal.equal?(consumed, original) -> value
      true -> Decimal.mult(value, safe_div(consumed, original))
    end
  end

  defp safe_div(_num, %Decimal{coef: 0}), do: Decimal.new(0)
  defp safe_div(num, den), do: Decimal.div(num, den)

  # #1142 (plan D-6): a trade whose basis is zero — a buy booked at a price
  # of 0 with no fees or taxes, a bonus or free share — has no percentage
  # return. Its result is undefined against no cost, not 0 %, which would
  # read as a flat trade; `realized_pnl_abs` still states it.
  defp return_on(_realized, %Decimal{coef: 0}), do: nil
  defp return_on(realized, basis), do: Decimal.div(realized, basis)
end
