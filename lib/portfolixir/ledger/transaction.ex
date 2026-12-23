defmodule Portfolixir.Ledger.Transaction do
  use Ecto.Schema
  import Ecto.Changeset

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Input.Text
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.SecuritiesAccount

  @manual_trade_types ["buy", "sell"]
  # Sprint 21 α6 (#1052, #1206; board 03, pick N12 A): the one-amount cash
  # kinds the booking drawer books and corrects, in its select's order. A
  # transfer, a delivery, a balance snapshot and a split are not among them:
  # each has two legs or a rule of its own (K10 keeps the split out).
  @manual_cash_types ["dividend", "interest", "deposit", "removal", "fee", "tax", "tax_refund"]
  @kinds [
    "buy",
    "sell",
    "dividend",
    "interest",
    "deposit",
    "removal",
    "fee",
    "tax",
    "tax_refund",
    "cash_transfer",
    "inbound_delivery",
    "outbound_delivery",
    "security_transfer",
    "balance_adjustment",
    "split"
  ]

  # A split (ADR-0028) records only security + date + ratio; every
  # cash/price/quantity field of the additive kinds must stay blank.
  @split_blank_fields [
    :quantity,
    :price,
    :gross_amount,
    :security_amount,
    :settlement_amount,
    :settlement_fx_rate,
    :cash_account_id,
    :counter_cash_account_id,
    :securities_account_id,
    :counter_securities_account_id
  ]

  @type t :: %__MODULE__{}

  schema "transactions" do
    field(:type, :string)
    field(:date, :date)
    field(:quantity, :decimal)
    field(:price, :decimal)
    field(:fees, :decimal, default: Decimal.new("0"))
    field(:taxes, :decimal, default: Decimal.new("0"))
    field(:gross_amount, :decimal)
    field(:currency_code, :string)
    # Cross-currency settlement (issue #388, ADR-0015). For a trade booked in
    # the security's own currency but settled through a different-currency cash
    # account, these carry the three linked figures: the trade amount in the
    # security currency, the cash amount in the settlement (account) currency,
    # and the settlement FX rate (settlement units per 1 security unit). All
    # three are nil for same-currency bookings.
    field(:security_amount, :decimal)
    field(:settlement_amount, :decimal)
    field(:settlement_fx_rate, :decimal)
    field(:notes, :string)
    field(:import_hash, :string)
    # Split ratio as a pair of positive integers (ADR-0028): 10:1 forward,
    # 1:10 reverse. Normalized to lowest terms at write time; nil for every
    # other kind. Integers keep a 1:3 reverse split exact where a decimal
    # ratio cannot.
    field(:split_ratio_numerator, :integer)
    field(:split_ratio_denominator, :integer)

    belongs_to(:portfolio, Portfolio)
    belongs_to(:securities_account, SecuritiesAccount)
    belongs_to(:cash_account, CashAccount)
    belongs_to(:security, Security)
    belongs_to(:counter_cash_account, CashAccount, foreign_key: :counter_cash_account_id)

    belongs_to(:counter_securities_account, SecuritiesAccount,
      foreign_key: :counter_securities_account_id
    )

    timestamps()
  end

  def manual_trade_types, do: @manual_trade_types
  def manual_cash_types, do: @manual_cash_types
  def kinds, do: @kinds

  @doc """
  Enforces currency consistency between a transaction and its linked cash
  accounts (issue #343, revised by issue #388 / ADR-0015).

  A transaction is booked in its security's own currency. When that currency
  equals the linked cash account's currency the booking settles natively and
  carries no FX fields. When it differs (e.g. a USD security bought through a
  EUR account) the booking is a **cross-currency settlement**: instead of
  rejecting it (the original #343 policy) we require a stored
  `settlement_fx_rate` so per-position cost basis stays in the security
  currency while the cash leg settles in the account currency. The rate is
  part of the transaction data — never looked up inside the pure reducer.

  A `cash_transfer` takes no such escape (#1490; the security review of
  2026-11-11, N-02, and its D-2): it carries a single amount in one
  currency and only ever moves money between accounts of that currency. Two
  accounts of different currencies are an error on `cash_account_id` naming
  both, a settlement rate or not; either account in another currency than
  the booking's is an error on its own field. The check runs on insert and
  on an update that changes the type, the currency, the amount or either
  account, so a transfer stored before the refusal still takes a note.

  `cash_currencies` is a `%{cash_account_id => currency_code}` map supplied
  by the caller (the context loads it from the database); accounts missing
  from the map are skipped so a stale or not-yet-persisted reference is left
  to the existing `assoc_constraint`. This is pure validation: no stored
  amount is FX-converted here.

  `security_currency`, the currency of the booking's security where the
  caller knows it, adds the third-currency refusal (#1199; the ADR-0015
  amendment of 2026-10-09, point 1): a buy or sell priced in neither that
  currency nor its cash account's is an error on `currency_code` naming
  both, on insert and on an update that changes a field
  `Ledger.SettlementGuard` runs on.
  """
  @spec validate_cash_account_currency(
          Ecto.Changeset.t(),
          %{optional(term()) => String.t()},
          String.t() | nil
        ) :: Ecto.Changeset.t()
  def validate_cash_account_currency(changeset, cash_currencies, security_currency \\ nil)
      when is_map(cash_currencies) do
    currency_code = get_field(changeset, :currency_code)

    if get_field(changeset, :type) == "cash_transfer" do
      check_transfer_currency(changeset, currency_code, cash_currencies)
    else
      changeset
      |> check_trade_currency(currency_code, security_currency, cash_currencies)
      |> check_account_currency(:cash_account_id, currency_code, cash_currencies)
      |> check_counter_account_currency(currency_code, cash_currencies)
    end
  end

  # #1490 (the security review of 2026-11-11, N-02, and its D-2): a cash
  # transfer carries one amount, which the projection moves out of the
  # sending account and into the receiving one, each in its own currency,
  # and never converts. So its two accounts and its currency are one
  # currency, and the settlement rate ADR-0015 accepts for a trade is no
  # escape here: two accounts of different currencies are an error on the
  # sending account naming both, and either account in another currency
  # than the booking's is an error on its own field, as the receiving one
  # always was.
  #
  # The check runs on insert and on an update that changes the type, the
  # currency, the amount or either account, as `SettlementGuard`'s checks
  # do: a transfer stored across two currencies before the refusal still
  # takes a notes-only edit and keeps its figures, and the read-only check
  # (`Ledger.CrossCurrencyTransfers.report/0`) lists it for the operator to
  # correct. Nothing is rewritten.
  @transfer_trigger_fields [
    :type,
    :currency_code,
    :gross_amount,
    :cash_account_id,
    :counter_cash_account_id
  ]

  defp check_transfer_currency(changeset, currency_code, cash_currencies) do
    sending = Map.get(cash_currencies, get_field(changeset, :cash_account_id))
    receiving = Map.get(cash_currencies, get_field(changeset, :counter_cash_account_id))

    cond do
      not transfer_check_runs?(changeset) ->
        changeset

      is_binary(sending) and is_binary(receiving) and sending != receiving ->
        # The codes are bindings, so a page translates the rule and the API
        # and MCP read the English with both currencies named. A receiving
        # account in another currency than the booking's keeps its own error
        # beside it, as before.
        changeset
        |> add_error(
          :cash_account_id,
          "holds %{currency} and the receiving account %{counter_currency}: a cash " <>
            "transfer moves one amount between two accounts of one currency",
          currency: sending,
          counter_currency: receiving,
          validation: :transfer_currency
        )
        |> check_counter_account_currency(currency_code, cash_currencies)

      true ->
        changeset
        |> refuse_other_currency(:cash_account_id, sending, currency_code)
        |> check_counter_account_currency(currency_code, cash_currencies)
    end
  end

  defp transfer_check_runs?(%Ecto.Changeset{data: %{__meta__: %{state: :built}}}), do: true

  defp transfer_check_runs?(changeset),
    do: Enum.any?(@transfer_trigger_fields, &changed?(changeset, &1))

  defp refuse_other_currency(changeset, field, account_currency, currency_code)
       when is_binary(account_currency) and account_currency != currency_code do
    add_error(changeset, field, "must match the transaction currency (%{currency})",
      currency: currency_code
    )
  end

  defp refuse_other_currency(changeset, _field, _account_currency, _currency_code),
    do: changeset

  # #1199 (the ADR-0015 amendment of 2026-10-09, point 1): a buy or sell is
  # priced in its security's currency (the booking form, ADR-0015) or in its
  # cash account's (the import form, ADR-0033), never in a third: no stored
  # leg converts a third currency, so no closed trade could read its lots in
  # one. The check runs where `SettlementGuard` runs its own
  # (`SettlementGuard.runs?/1`: on insert, and on an update that changes the
  # currency, the security, the cash account, the depot, the type or an
  # amount), so a stored row priced in a third currency still takes a
  # notes-only edit and keeps its figures. It needs both currencies; a trade
  # without a security or a cash account is left to the checks it has.
  defp check_trade_currency(changeset, currency_code, security_currency, cash_currencies)
       when is_binary(security_currency) and is_binary(currency_code) do
    account_currency = Map.get(cash_currencies, get_field(changeset, :cash_account_id))

    if get_field(changeset, :type) in SettlementGuard.guarded_types() and
         is_binary(account_currency) and
         currency_code not in [security_currency, account_currency] and
         SettlementGuard.runs?(changeset) do
      refuse_trade_currency(changeset, security_currency, account_currency)
    else
      changeset
    end
  end

  defp check_trade_currency(changeset, _currency_code, _security_currency, _cash_currencies),
    do: changeset

  # The codes are bindings, so a page translates the rule and the API and
  # MCP read the English with both currencies named.
  defp refuse_trade_currency(changeset, currency, currency) do
    add_error(
      changeset,
      :currency_code,
      "must be %{currency} (the currency of the security and of its cash account)",
      currency: currency,
      validation: :trade_currency
    )
  end

  defp refuse_trade_currency(changeset, security_currency, account_currency) do
    add_error(
      changeset,
      :currency_code,
      "must be %{security_currency} (the security's currency) or %{account_currency} " <>
        "(the cash account's)",
      security_currency: security_currency,
      account_currency: account_currency,
      validation: :trade_currency
    )
  end

  # A currency mismatch is no longer a rejection (ADR-0015): it requires a
  # stored settlement FX rate so the cross-currency settlement is auditable.
  defp check_account_currency(changeset, field, currency_code, cash_currencies) do
    account_id = get_field(changeset, field)

    case Map.get(cash_currencies, account_id) do
      nil -> changeset
      account_currency when account_currency == currency_code -> changeset
      _account_currency -> require_settlement_fx_rate(changeset)
    end
  end

  defp require_settlement_fx_rate(changeset) do
    case get_field(changeset, :settlement_fx_rate) do
      %Decimal{} = rate ->
        if Decimal.compare(rate, 0) == :gt do
          # H35: a rate is not the cash the broker settled.
          SettlementGuard.validate_rate_only(changeset)
        else
          add_error(
            changeset,
            :settlement_fx_rate,
            "must be greater than 0 for a cross-currency settlement"
          )
        end

      _missing ->
        add_error(
          changeset,
          :settlement_fx_rate,
          "is required for a cross-currency settlement"
        )
    end
  end

  defp check_counter_account_currency(changeset, currency_code, cash_currencies) do
    counter_id = get_field(changeset, :counter_cash_account_id)

    case Map.get(cash_currencies, counter_id) do
      nil ->
        changeset

      counter_currency when counter_currency == currency_code ->
        changeset

      _counter_currency ->
        # The code is a binding, so a page translates the rule and the API
        # and MCP read the same English as before.
        add_error(
          changeset,
          :counter_cash_account_id,
          "must match the transaction currency (%{currency})",
          currency: currency_code
        )
    end
  end

  @public_fields [
    :portfolio_id,
    :securities_account_id,
    :cash_account_id,
    :counter_cash_account_id,
    :counter_securities_account_id,
    :security_id,
    :type,
    :date,
    :quantity,
    :price,
    :fees,
    :taxes,
    :gross_amount,
    :currency_code,
    :security_amount,
    :settlement_amount,
    :settlement_fx_rate,
    :notes,
    :split_ratio_numerator,
    :split_ratio_denominator
  ]

  @doc """
  The public changeset: what the UI and the API may set. `import_hash` is not
  among the fields and is refused when present (#766): it says "this row came
  from an import", and only the importer may say so — a caller-set hash could
  make a later import skip a row or fail its unique index.
  """
  def changeset(transaction, attrs) do
    transaction
    |> cast(attrs, @public_fields)
    |> refuse_import_hash(attrs)
    |> validate_changeset()
  end

  @doc """
  The importer's changeset (#766): the public fields plus `import_hash`, the
  SHA-256 content hash `Portfolixir.Imports.Applier` computes.
  """
  def import_changeset(transaction, attrs) do
    transaction
    |> cast(attrs, [:import_hash | @public_fields])
    |> validate_changeset()
  end

  # ADR-0050 §1: an imported row keeps its content hash, and no balance anchor
  # or split carries one — so an imported row never becomes either kind. The
  # refusal names the field the caller sent (the database check behind it
  # would name `import_hash`, which no caller sets).
  defp refuse_imported_retype(%Ecto.Changeset{data: %{import_hash: hash}} = changeset)
       when is_binary(hash) do
    if get_change(changeset, :type) in ["balance_adjustment", "split"] do
      add_error(
        changeset,
        :type,
        "cannot become a balance anchor or a split: the row was imported"
      )
    else
      changeset
    end
  end

  defp refuse_imported_retype(changeset), do: changeset

  defp refuse_import_hash(changeset, attrs) do
    if Map.has_key?(attrs, :import_hash) or Map.has_key?(attrs, "import_hash") do
      add_error(changeset, :import_hash, "is set by the importer")
    else
      changeset
    end
  end

  defp validate_changeset(changeset) do
    changeset
    |> normalize_currency_code()
    |> put_decimal_default(:fees)
    |> put_decimal_default(:taxes)
    # E25 S4 (G16, G17): every amount is rounded to its column's scale and
    # bounded by its column's precision BEFORE the sign checks below, so the
    # value checked is the value stored, answered and journaled.
    |> bound_to_columns()
    |> validate_required([:portfolio_id, :type, :date, :currency_code])
    |> BoundedDate.validate([:date])
    |> Text.validate(:notes, multiline: true, max: Text.free_text_max())
    |> check_constraint(:notes, name: :transactions_notes_length_check)
    |> validate_inclusion(:type, @kinds)
    |> refuse_imported_retype()
    |> validate_length(:currency_code, is: 3)
    |> Text.validate(:currency_code, max: 3)
    |> validate_required_for_kind()
    |> validate_split_ratio_scope()
    |> validate_decimal_signs()
    # #395 (risk-tier, ADR-0036): a cross-currency trade's cash agrees with
    # its settlement; runs on insert and on amount/type changes only (D-5).
    |> SettlementGuard.validate()
    |> declare_constraints()
  end

  # The taxes sign rule's message, answered by the changeset's check and by
  # the database's (`transactions_taxes_non_negative_check`).
  @negative_taxes_message "must be greater than or equal to 0 — a refunded tax is booked as a " <>
                            "separate tax_refund transaction whose positive gross_amount " <>
                            "credits the cash account"

  # The foreign keys, the per-kind CHECKs and the unique indexes every writer
  # of a transaction declares, so a refusal by the database is a changeset
  # error, never a raised constraint error.
  defp declare_constraints(changeset) do
    changeset
    |> assoc_constraint(:portfolio)
    |> assoc_constraint(:security)
    |> assoc_constraint(:cash_account)
    |> assoc_constraint(:securities_account)
    |> assoc_constraint(:counter_cash_account)
    |> assoc_constraint(:counter_securities_account)
    |> foreign_key_constraint(:cash_account_id, name: :transactions_cash_account_portfolio_fkey)
    |> foreign_key_constraint(:securities_account_id,
      name: :transactions_securities_account_portfolio_fkey
    )
    |> foreign_key_constraint(:counter_cash_account_id,
      name: :transactions_counter_cash_account_portfolio_fkey
    )
    |> foreign_key_constraint(:counter_securities_account_id,
      name: :transactions_counter_securities_account_portfolio_fkey
    )
    |> check_constraint(:type, name: :transactions_type_check)
    |> check_constraint(:type, name: :transactions_buy_sell_required_fields_check)
    |> check_constraint(:type, name: :transactions_dividend_required_fields_check)
    |> check_constraint(:type, name: :transactions_cash_only_required_fields_check)
    |> check_constraint(:type, name: :transactions_fee_tax_required_fields_check)
    |> check_constraint(:type, name: :transactions_cash_transfer_required_fields_check)
    |> check_constraint(:type, name: :transactions_delivery_required_fields_check)
    |> check_constraint(:type, name: :transactions_security_transfer_required_fields_check)
    |> check_constraint(:type, name: :transactions_balance_adjustment_required_fields_check)
    |> check_constraint(:type, name: :transactions_split_required_fields_check)
    |> check_constraint(:type, name: :transactions_split_ratio_only_for_split_check)
    |> unique_constraint(:import_hash, name: :transactions_import_hash_unique_index)
    # ADR-0050 §3: a hash a merge retired is held as firmly as a live one; the
    # database trigger raises this constraint name for either writer.
    |> unique_constraint(:import_hash,
      name: :transactions_import_hash_retired,
      message: "was retired by a merge and cannot be booked again"
    )
    # ADR-0050 §1: anchors and splits are never imported, so they never hold a
    # hash a merge would have to retire.
    |> check_constraint(:import_hash,
      name: :transactions_import_hash_kind_check,
      message: "is never set on a balance anchor or a split"
    )
    # Sprint 30 A4 (#1356): the database's half of the taxes sign rule, for a
    # value that reaches it past `validate_decimal_signs/1`.
    |> check_constraint(:taxes,
      name: :transactions_taxes_non_negative_check,
      message: @negative_taxes_message
    )
    |> unique_constraint(:date,
      name: :transactions_one_split_per_portfolio_security_day_index,
      message: "a split for this security and portfolio is already booked on this date"
    )
  end

  # The `numeric(precision, scale)` of each amount column (ADR-0016 §2).
  @money_fields [
    :price,
    :fees,
    :taxes,
    :gross_amount,
    :security_amount,
    :settlement_amount,
    :settlement_fx_rate
  ]
  @money_column {20, 6}
  @quantity_column {30, 12}

  @doc """
  The `numeric(precision, scale)` of every amount column, as
  `[{field, {precision, scale}}]` (ADR-0016 §2): the bounds the changeset
  applies, which the import parsers mirror to name a row that would not fit
  (E25 S5, F39).
  """
  @spec amount_columns() :: [{atom(), {pos_integer(), non_neg_integer()}}]
  def amount_columns,
    do: [{:quantity, @quantity_column} | Enum.map(@money_fields, &{&1, @money_column})]

  @doc """
  `value` as the column of the amount `field` keeps it, rounded to its scale
  (ADR-0016 §2): the value the changeset judges and stores. The import judges
  a row's figures by it, so one the ledger rounds to 0 is no amount.
  """
  @spec column_value(atom(), Decimal.t()) :: Decimal.t()
  def column_value(field, %Decimal{} = value) do
    {_precision, scale} = Keyword.fetch!(amount_columns(), field)
    BoundedDecimal.round_to_scale(value, scale)
  end

  defp bound_to_columns(changeset) do
    amount_columns()
    |> Enum.reduce(changeset, fn {field, column}, acc ->
      BoundedDecimal.bound_to_column(acc, field, column)
    end)
  end

  # The foreign-key columns a lifecycle merge re-points (ADR-0050 §13).
  @reassign_fields [
    :cash_account_id,
    :counter_cash_account_id,
    :securities_account_id,
    :counter_securities_account_id,
    :security_id
  ]

  @doc """
  The lifecycle merge's re-point (ADR-0050 §7 steps 4 and 5, §13): casts only
  the foreign-key columns a merge moves — the two cash legs, the two depot
  legs and the security — plus, on a balance anchor, the restated amount.

  It does **not** re-run the public changeset's validators: a merge's
  same-portfolio and same-currency guards leave every validator's inputs
  unchanged, and the merge writer asserts distinct legs, one portfolio and
  one currency on the columns it writes before it builds this. It declares
  the foreign keys (the composite `(account, portfolio)` keys included), the
  per-kind CHECKs (a transfer's distinct legs among them) and the unique
  indexes, so a refusal by the database is a changeset error. A restated
  amount is rounded to its column's scale and bounded by its precision like
  every other writer's. An amount on any other kind is refused: a merge
  moves bookings, it never changes what they booked.
  """
  def reassign_changeset(%__MODULE__{} = transaction, attrs) when is_map(attrs) do
    transaction
    |> cast(attrs, @reassign_fields)
    |> cast_anchor_amount(attrs)
    |> validate_distinct_accounts(:cash_account_id, :counter_cash_account_id)
    |> validate_distinct_accounts(:securities_account_id, :counter_securities_account_id)
    |> declare_constraints()
  end

  defp cast_anchor_amount(%Ecto.Changeset{data: %{type: type}} = changeset, attrs) do
    cond do
      not (Map.has_key?(attrs, :gross_amount) or Map.has_key?(attrs, "gross_amount")) ->
        changeset

      type == "balance_adjustment" ->
        changeset
        |> cast(attrs, [:gross_amount])
        |> validate_required([:gross_amount])
        |> BoundedDecimal.bound_to_column(:gross_amount, @money_column)

      true ->
        add_error(changeset, :gross_amount, "is restated by a merge only on a balance anchor")
    end
  end

  # Per-kind required-field matrix. Keep this aligned with the per-kind
  # CHECK constraints in
  # priv/repo/migrations/20260517100000_extend_transactions_for_pp_import.exs.
  defp validate_required_for_kind(changeset) do
    case get_field(changeset, :type) do
      kind when kind in ["buy", "sell"] ->
        # `price >= 0` (not strict > 0) so spin-offs, free-allotments
        # and worthless write-offs in PP exports import cleanly.
        changeset
        |> validate_required([
          :security_id,
          :securities_account_id,
          :cash_account_id,
          :quantity,
          :price
        ])
        |> validate_number(:quantity, greater_than: 0)
        |> validate_number(:price, greater_than_or_equal_to: 0)

      "dividend" ->
        changeset
        |> validate_required([:security_id, :cash_account_id, :gross_amount])

      kind when kind in ["interest", "deposit", "removal"] ->
        changeset
        |> validate_required([:cash_account_id, :gross_amount])

      # gross_amount is the absolute balance, so it may be negative (overdraft).
      "balance_adjustment" ->
        changeset
        |> validate_required([:cash_account_id, :gross_amount])

      kind when kind in ["fee", "tax", "tax_refund"] ->
        changeset
        |> validate_required([:cash_account_id, :gross_amount])

      "cash_transfer" ->
        changeset
        |> validate_required([:cash_account_id, :counter_cash_account_id, :gross_amount])
        |> validate_distinct_accounts(:cash_account_id, :counter_cash_account_id)

      # Since #779 a delivery's booked price drives the day's external flow
      # and the lot queue, so it is bounded like a trade's: never negative
      # (0 is a write-off).
      kind when kind in ["inbound_delivery", "outbound_delivery"] ->
        changeset
        |> validate_required([:security_id, :securities_account_id, :quantity])
        |> validate_number(:quantity, greater_than: 0)
        |> validate_number(:price, greater_than_or_equal_to: 0)

      "security_transfer" ->
        changeset
        |> validate_required([
          :security_id,
          :securities_account_id,
          :counter_securities_account_id,
          :quantity
        ])
        |> validate_distinct_accounts(:securities_account_id, :counter_securities_account_id)
        |> validate_number(:quantity, greater_than: 0)

      # A split (ADR-0028 §1) is security + effective date + positive integer
      # ratio pair, normalized to lowest terms at write time. It has no cash
      # leg and no price, so every additive-kind field must stay blank.
      "split" ->
        changeset
        |> validate_required([:security_id, :split_ratio_numerator, :split_ratio_denominator])
        |> validate_number(:split_ratio_numerator, greater_than: 0)
        |> validate_number(:split_ratio_denominator, greater_than: 0)
        |> normalize_split_ratio()
        |> validate_split_changes_share_count()
        |> validate_blank_split_fields()

      _other ->
        changeset
    end
  end

  # Marker encoding, import dedup identity and event equality all use the
  # normalized pair (ADR-0028 §1), so lowest terms are enforced at write time.
  defp normalize_split_ratio(changeset) do
    numerator = get_field(changeset, :split_ratio_numerator)
    denominator = get_field(changeset, :split_ratio_denominator)

    if is_integer(numerator) and is_integer(denominator) and numerator > 0 and denominator > 0 do
      gcd = Integer.gcd(numerator, denominator)

      changeset
      |> put_change(:split_ratio_numerator, div(numerator, gcd))
      |> put_change(:split_ratio_denominator, div(denominator, gcd))
    else
      changeset
    end
  end

  # A pair that normalizes to 1:1 (1:1, 5:5, ...) scales nothing and is
  # rejected as meaningless.
  defp validate_split_changes_share_count(changeset) do
    numerator = get_field(changeset, :split_ratio_numerator)
    denominator = get_field(changeset, :split_ratio_denominator)

    if numerator == 1 and denominator == 1 do
      add_error(
        changeset,
        :split_ratio_numerator,
        "must change the share count (a 1:1 split is meaningless)"
      )
    else
      changeset
    end
  end

  defp validate_blank_split_fields(changeset) do
    changeset =
      Enum.reduce(@split_blank_fields, changeset, fn field, acc ->
        case get_field(acc, field) do
          nil -> acc
          _present -> add_error(acc, field, "must be blank for a split")
        end
      end)

    # Fees and taxes default to zero on every kind; a split just may not
    # carry a non-zero amount (it has no cash leg).
    Enum.reduce([:fees, :taxes], changeset, fn field, acc ->
      case get_field(acc, field) do
        nil -> acc
        %Decimal{} = value -> if Decimal.equal?(value, 0), do: acc, else: blank_error(acc, field)
        _other -> blank_error(acc, field)
      end
    end)
  end

  defp blank_error(changeset, field), do: add_error(changeset, field, "must be blank for a split")

  # The ratio columns exist only for splits (mirrors the
  # `transactions_split_ratio_only_for_split_check` constraint).
  defp validate_split_ratio_scope(changeset) do
    case get_field(changeset, :type) do
      "split" ->
        changeset

      _other ->
        Enum.reduce([:split_ratio_numerator, :split_ratio_denominator], changeset, fn field,
                                                                                      acc ->
          case get_field(acc, field) do
            nil -> acc
            _present -> add_error(acc, field, "is only allowed for a split")
          end
        end)
    end
  end

  defp validate_distinct_accounts(changeset, field, counter_field) do
    a = get_field(changeset, field)
    b = get_field(changeset, counter_field)

    if not is_nil(a) and not is_nil(b) and a == b do
      # The other field is a binding: a page names it by its label, the API
      # and MCP by its key, as before.
      add_error(changeset, counter_field, "must differ from %{field}", field: field)
    else
      changeset
    end
  end

  # The taxes rule keeps ONE representation of a refund; the message names it
  # (issue #686 gap D1) so every surface — API, MCP, any future form — hands
  # the remedy over at the exact moment the caller's intent is unambiguous.
  # The database holds the same rule, answered with the same message
  # (`declare_constraints/1`).
  defp validate_decimal_signs(changeset) do
    changeset
    |> validate_number(:fees, greater_than_or_equal_to: 0)
    |> validate_number(:taxes, greater_than_or_equal_to: 0, message: @negative_taxes_message)
    |> validate_number(:settlement_amount, greater_than_or_equal_to: 0)
    |> validate_number(:security_amount, greater_than_or_equal_to: 0)
    |> validate_gross_amount_sign()
  end

  # Amounts are positive magnitudes — the sign comes from the kind (project
  # invariant #3). The single exception is `balance_adjustment`, whose
  # `gross_amount` is an absolute balance and may be negative (overdraft, ADR-0009).
  # `validate_number/3` ignores a nil field, so kinds without a gross_amount
  # (buy/sell/deliveries/transfers) are unaffected.
  defp validate_gross_amount_sign(changeset) do
    case get_field(changeset, :type) do
      "balance_adjustment" -> changeset
      _other -> validate_number(changeset, :gross_amount, greater_than: 0)
    end
  end

  defp normalize_currency_code(changeset) do
    update_change(changeset, :currency_code, fn
      value when is_binary(value) -> value |> String.trim() |> String.upcase()
      value -> value
    end)
  end

  defp put_decimal_default(changeset, field) do
    case get_field(changeset, field) do
      nil -> put_change(changeset, field, Decimal.new("0"))
      _value -> changeset
    end
  end
end
