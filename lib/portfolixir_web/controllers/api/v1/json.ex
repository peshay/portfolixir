defmodule PortfolixirWeb.Api.V1.JSON do
  @moduledoc false

  alias Ecto.Changeset
  alias Portfolixir.Buckets.Bucket
  alias Portfolixir.Buckets.View
  alias Portfolixir.Catalog.IdentifierAlias
  alias Portfolixir.Catalog.Quote, as: SecurityQuote
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecuritySearch.SearchResult
  alias Portfolixir.Classifications.Assignment
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Clock
  alias Portfolixir.Fx.ExchangeRate
  alias Portfolixir.Journal.Entry, as: JournalEntry
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.PnlDecomposition
  alias Portfolixir.Ledger.PriceOnDay
  alias Portfolixir.Ledger.TradeReturn
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.{CashAccount, Portfolio, SecuritiesAccount, Target}
  alias Portfolixir.Portfolios.Composition
  alias Portfolixir.Portfolios.Performance.SaleHindsight
  alias Portfolixir.Portfolios.Snapshot
  alias Portfolixir.Portfolios.TargetPlan
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.Budget, as: TaxBudget
  alias Portfolixir.Tax.Consistency, as: TaxConsistency
  alias Portfolixir.Tax.Consistency.Finding, as: TaxFinding
  alias Portfolixir.Tax.Parameters, as: TaxParameters
  alias Portfolixir.Tax.Profile, as: TaxProfile
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.Api.V1.SinceParam

  # Slim listing projection (FR-33): a FIXED whitelist for routine listings so
  # notes, feed config, attributes and timestamps don't ride along on every
  # page an LLM operator requests. Deliberately not a generic field selector —
  # scope-locked to the securities list; `?projection=full` returns `security/1`.
  def security_listing(%Security{} = security) do
    %{
      id: security.id,
      name: security.name,
      ticker_symbol: security.ticker_symbol,
      isin: security.isin,
      wkn: security.wkn,
      currency_code: security.currency_code,
      asset_class: security.asset_class
    }
  end

  # The selectable security fields (#732, extending FR-37) — kept in lockstep
  # with `security/1` by the read-ergonomics inventory test, so the whitelist
  # can never silently offer less than the full serializer emits.
  @security_fields [
    :id,
    :name,
    :ticker_symbol,
    :isin,
    :wkn,
    :currency_code,
    :exchange_code,
    :asset_class,
    :note,
    :feed,
    :feed_url,
    :latest_feed,
    :latest_feed_url,
    :is_retired,
    :is_benchmark,
    :treat_quotes_as_raw,
    :online_id,
    :provider,
    :attributes,
    :coupon_rate,
    :coupon_frequency,
    :maturity_date,
    :issue_date,
    :face_value,
    :face_value_currency_code,
    :identifier_aliases,
    :thesis_state,
    :bond,
    :news_identity,
    :news_watch,
    :halving_chain,
    :inserted_at,
    :updated_at
  ]

  def security_fields, do: @security_fields

  def security(%Security{} = security) do
    %{
      id: security.id,
      name: security.name,
      ticker_symbol: security.ticker_symbol,
      isin: security.isin,
      wkn: security.wkn,
      currency_code: security.currency_code,
      exchange_code: security.exchange_code,
      asset_class: security.asset_class,
      note: security.note,
      feed: security.feed,
      feed_url: security.feed_url,
      latest_feed: security.latest_feed,
      latest_feed_url: security.latest_feed_url,
      is_retired: security.is_retired,
      # ADR-0046 §1: a benchmark security — listable with is_benchmark=,
      # never offered in a booking form, compared against by the performance
      # benchmark reads.
      is_benchmark: security.is_benchmark,
      # ADR-0028 §2 escape hatch: forces the raw quote basis for this
      # security's provider-synced rows (providers that never back-adjust).
      treat_quotes_as_raw: security.treat_quotes_as_raw,
      online_id: security.online_id,
      provider: security.provider,
      attributes: security.attributes || %{},
      # #330 (ADR-0052 §1): a bond's master data, settable here and read for
      # the two bond classes; the coupon is percent of face per year.
      coupon_rate: decimal(security.coupon_rate),
      coupon_frequency: security.coupon_frequency,
      maturity_date: date(security.maturity_date),
      issue_date: date(security.issue_date),
      face_value: decimal(security.face_value),
      face_value_currency_code: security.face_value_currency_code,
      # Recorded former-ISIN aliases (ADR-0029 §3); a list only when preloaded
      # (the detail route), `null` on responses that did not load them.
      identifier_aliases: identifier_aliases_field(security),
      # ADR-0044 §1 (#749): the thesis state derived from the research log —
      # a map only on the detail read (which computes it), `null` on
      # listings, which never do.
      thesis_state: thesis_state_field(security),
      # #330 (ADR-0052 §2–§4): the bond reading — a map only on the detail
      # read of a bond (`Portfolios.Bonds.bond?/1`: a bond class, or no
      # stored class and a maturity date or coupon, #1068), `null` for any
      # other security and on listings.
      bond: bond_field(security),
      # ADR-0056 §2 (Sprint 27, N8): the news identity the matcher reads —
      # the CIK and the literal aliases — and whether the security is in the
      # news universe without a holding or a target. Written through the
      # update as `news_identity` and `news_watch`.
      news_identity: %{
        cik: security.news_cik,
        aliases: Enum.map(security.news_aliases || [], &news_alias/1)
      },
      news_watch: security.news_watch,
      # ADR-0059 §4 (Sprint 29 H1): the registered chain the security is
      # bound to, or null; written through the update.
      halving_chain: security.halving_chain && Atom.to_string(security.halving_chain),
      inserted_at: timestamp(security.inserted_at),
      updated_at: timestamp(security.updated_at)
    }
  end

  defp news_alias(news_alias),
    do: %{token: news_alias.token, context: news_alias.context, case: news_alias.case}

  defp thesis_state_field(%Security{thesis_state: %{status: _} = state}), do: thesis_state(state)
  defp thesis_state_field(_security), do: nil

  defp bond_field(%Security{bond: %{as_of: _} = reading}), do: bond_reading(reading)
  defp bond_field(_security), do: nil

  @doc """
  One `implausible_quote` finding (#1101, plan D-7) as the securities
  listing's envelope serves it under `data_quality=implausible_quote`: the
  latest booking whose quote is outside [1/2, 2] of its price per unit,
  the quote it was compared with (`close` on the booking's split basis),
  the `ratio` close ÷ price rounded half up at scale 6,
  `bookings_outside`, and `held`, whether the security is held now: the
  set is held or not since #1414. Decimals are strings; the envelope's
  `computation_basis` states the rule and what the set covers.
  """
  def implausible_quote_finding(finding) do
    %{
      security_id: finding.security_id,
      kind: finding.kind,
      date: date(finding.date),
      price: decimal(finding.price),
      currency_code: finding.currency_code,
      quote_date: date(finding.quote_date),
      close: decimal(finding.close),
      ratio: decimal(Decimal.round(finding.ratio, 6, :half_up)),
      bookings_outside: finding.bookings_outside,
      held: finding.held
    }
  end

  @doc """
  One `currency_mismatch` finding (#1415, Sprint 28 Q3) as the securities
  listing's envelope serves it under `data_quality=currency_mismatch`: the
  security's `currency_code`, the `provider_currency` the quote sync stored
  and `provider_currency_at`, the time of the sync that read it (ISO 8601,
  UTC). The envelope's `computation_basis` states the rule.
  """
  def currency_mismatch_finding(finding) do
    %{
      security_id: finding.security_id,
      currency_code: finding.currency_code,
      provider_currency: finding.provider_currency,
      provider_currency_at: datetime(finding.provider_currency_at)
    }
  end

  @doc """
  A bond's reading (#330, ADR-0052): the nominal held under the hundredth
  convention, the remaining term, the current yield and the linear yield to
  maturity, each with its `computation_basis`, and the two-scales finding
  (`null` unless the bond is priced on two scales, with its `direction`
  since #1068). Decimals are strings, yields ratios.
  """
  def bond_reading(reading) do
    %{
      as_of: date(reading.as_of),
      quantity: decimal(reading.quantity),
      nominal_held: %{
        amount: decimal(reading.nominal_held.amount),
        currency_code: reading.nominal_held.currency_code,
        computation_basis: reading.nominal_held.computation_basis
      },
      remaining_term: %{
        days: reading.remaining_term.days,
        years: decimal(reading.remaining_term.years),
        whole_years: reading.remaining_term.whole_years,
        whole_months: reading.remaining_term.whole_months,
        matured: reading.remaining_term.matured,
        insufficient_data: reading.remaining_term.insufficient_data,
        missing: reading.remaining_term.missing,
        computation_basis: reading.remaining_term.computation_basis
      },
      current_yield: bond_yield(reading.current_yield),
      yield_to_maturity: bond_yield(reading.yield_to_maturity),
      two_scales: two_scales(reading.two_scales)
    }
  end

  defp bond_yield(yield) do
    %{
      value: decimal(yield.value),
      price: %{
        value: decimal(yield.price.value),
        date: date(yield.price.date),
        source: enum_string(yield.price.source)
      },
      matured: yield.matured,
      insufficient_data: yield.insufficient_data,
      missing: yield.missing,
      price_on_unit_scale: yield.price_on_unit_scale,
      computation_basis: yield.computation_basis
    }
  end

  defp two_scales(nil), do: nil

  # #1068: `direction` is "forward" (quotes near 100, bookings near 1) or
  # "reverse" (quotes near 1, bookings near 100); the booking keys keep
  # their names in both and hold the bookings in the band.
  defp two_scales(finding) do
    %{
      direction: Atom.to_string(finding.direction),
      latest_quote: %{
        close: decimal(finding.latest_quote.close),
        date: date(finding.latest_quote.date)
      },
      unit_scale_bookings: finding.unit_scale_bookings,
      last_unit_scale_booking: %{
        price: decimal(finding.last_unit_scale_booking.price),
        date: date(finding.last_unit_scale_booking.date)
      },
      rule: finding.rule
    }
  end

  @doc """
  The B4.1 thesis state (ADR-0044 §1) as a projection over the research log:
  `status` (`none` | `intact` | `retracted`), the thesis fields of the
  current thesis entry, the entry it derives from, the retraction that
  flipped it, last reviewed and by whom, and `basis` stating the derivation.
  """
  def thesis_state(%{status: status} = state) do
    %{
      status: Atom.to_string(status),
      thesis: state.thesis,
      conviction: enum_string(state.conviction),
      invalidation_condition: state.invalidation_condition,
      time_stop: date(state.time_stop),
      as_of: date(state.as_of),
      derived_from_entry_id: state.derived_from_entry_id,
      retracted_by_entry_id: state.retracted_by_entry_id,
      last_reviewed_at: date(state.last_reviewed_at),
      last_reviewed_by: enum_string(state.last_reviewed_by),
      basis: state.basis
    }
  end

  @doc """
  One research-log entry (ADR-0044 §2). Closed-set fields are strings, dates
  ISO-8601; `superseded_by_ids` (newest first) and the `superseded` flag come
  from the read-side annotation, so a superseded entry is shown as superseded
  rather than hidden (§6).
  """
  def security_note(%SecurityNote{} = note) do
    %{
      id: note.id,
      security_id: note.security_id,
      author: enum_string(note.author),
      machine_generated: note.machine_generated,
      kind: enum_string(note.kind),
      body: note.body,
      source_url: note.source_url,
      source_quality: enum_string(note.source_quality),
      as_of: date(note.as_of),
      supersedes_id: note.supersedes_id,
      superseded_by_ids: note.superseded_by_ids || [],
      superseded: (note.superseded_by_ids || []) != [],
      valid_until: date(note.valid_until),
      conviction: enum_string(note.conviction),
      invalidation_condition: note.invalidation_condition,
      time_stop: date(note.time_stop),
      # S28 N5 (ADR-0044's amendment of 2026-11-06): a headline, an event
      # type and a tone on an evidence or event_result entry, and the news
      # label an entry written from a story took them from.
      headline: note.headline,
      event_type: enum_string(note.event_type),
      tone: note.tone,
      news_label_id: note.news_label_id,
      inserted_at: timestamp(note.inserted_at)
    }
  end

  defp enum_string(nil), do: nil
  defp enum_string(value) when is_atom(value), do: Atom.to_string(value)

  defp identifier_aliases_field(%Security{identifier_aliases: aliases}) when is_list(aliases) do
    Enum.map(aliases, &identifier_alias/1)
  end

  defp identifier_aliases_field(_security), do: nil

  def identifier_alias(%IdentifierAlias{} = alias_row) do
    %{
      id: alias_row.id,
      security_id: alias_row.security_id,
      former_isin: alias_row.former_isin,
      changed_on: date(alias_row.changed_on),
      note: alias_row.note,
      inserted_at: timestamp(alias_row.inserted_at),
      updated_at: timestamp(alias_row.updated_at)
    }
  end

  def logo_status(%Security{} = security) do
    status = Portfolixir.Catalog.logo_status(security)

    %{
      security_id: security.id,
      path: status.path,
      source: status.source,
      has_logo: status.has_logo,
      locked: status.locked,
      file_missing: status.file_missing
    }
  end

  def search_result(%SearchResult{} = result) do
    %{
      provider: provider(result.provider),
      online_id: result.online_id,
      name: result.name,
      isin: result.isin,
      wkn: result.wkn,
      ticker_symbol: result.ticker_symbol,
      asset_class: result.asset_class,
      currency_code: result.currency_code,
      feed: result.feed,
      markets: Enum.map(result.markets || [], &market/1),
      raw: result.raw || %{}
    }
  end

  def portfolio(%Portfolio{} = portfolio) do
    %{
      id: portfolio.id,
      name: portfolio.name,
      base_currency_code: portfolio.base_currency_code,
      notes: portfolio.notes,
      cash_target_weight: decimal(portfolio.cash_target_weight),
      inserted_at: timestamp(portfolio.inserted_at),
      updated_at: timestamp(portfolio.updated_at)
    }
  end

  def cash_account(%CashAccount{} = account) do
    %{
      id: account.id,
      portfolio_id: account.portfolio_id,
      name: account.name,
      currency_code: account.currency_code,
      notes: account.notes,
      liquidity_role: account.liquidity_role,
      # ADR-0050 §4: the names an import still books onto this account.
      former_names: account.former_names,
      inserted_at: timestamp(account.inserted_at),
      updated_at: timestamp(account.updated_at)
    }
  end

  def securities_account(%SecuritiesAccount{} = account) do
    cash_account =
      case Ecto.assoc_loaded?(account.cash_account) do
        true -> cash_account(account.cash_account)
        false -> nil
      end

    %{
      id: account.id,
      portfolio_id: account.portfolio_id,
      cash_account_id: account.cash_account_id,
      name: account.name,
      notes: account.notes,
      # ADR-0050 §4: the names an import still books onto this depot.
      former_names: account.former_names,
      cash_account: cash_account,
      inserted_at: timestamp(account.inserted_at),
      updated_at: timestamp(account.updated_at)
    }
  end

  # The selectable transaction fields (FR-37, #665) — kept in lockstep with
  # `transaction/1` by the read-ergonomics inventory test, so the whitelist
  # can never silently offer less than the full serializer emits.
  @transaction_fields [
    :id,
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
    :gross_amount,
    :fees,
    :taxes,
    :currency_code,
    :security_amount,
    :settlement_amount,
    :settlement_fx_rate,
    :split_ratio_numerator,
    :split_ratio_denominator,
    :notes,
    :import_hash,
    :inserted_at,
    :updated_at
  ]

  def transaction_fields, do: @transaction_fields

  def transaction(%Transaction{} = transaction) do
    %{
      id: transaction.id,
      portfolio_id: transaction.portfolio_id,
      securities_account_id: transaction.securities_account_id,
      cash_account_id: transaction.cash_account_id,
      counter_cash_account_id: transaction.counter_cash_account_id,
      counter_securities_account_id: transaction.counter_securities_account_id,
      security_id: transaction.security_id,
      type: transaction.type,
      date: date(transaction.date),
      quantity: decimal(transaction.quantity),
      price: decimal(transaction.price),
      gross_amount: decimal(transaction.gross_amount),
      fees: decimal(transaction.fees),
      taxes: decimal(transaction.taxes),
      currency_code: transaction.currency_code,
      security_amount: decimal(transaction.security_amount),
      settlement_amount: decimal(transaction.settlement_amount),
      settlement_fx_rate: decimal(transaction.settlement_fx_rate),
      # Split ratio (ADR-0028): a pair of positive integers, normalized to
      # lowest terms at write time; null for every other kind. Integers, not
      # financial decimals, so they serialize as JSON numbers.
      split_ratio_numerator: transaction.split_ratio_numerator,
      split_ratio_denominator: transaction.split_ratio_denominator,
      notes: transaction.notes,
      import_hash: transaction.import_hash,
      inserted_at: timestamp(transaction.inserted_at),
      updated_at: timestamp(transaction.updated_at)
    }
  end

  @doc """
  The split booking preview (ADR-0028 §1, issue #589): the normalized ratio
  as integers, the warnings as strings, and one row per affected portfolio
  with all quantities as Decimal strings.
  """
  def split_preview(preview) do
    %{
      security_id: preview.security_id,
      date: date(preview.date),
      ratio_numerator: preview.ratio_numerator,
      ratio_denominator: preview.ratio_denominator,
      warnings: Enum.map(preview.warnings, &Atom.to_string/1),
      quotes_around: Enum.map(preview.quotes_around, &preview_quote/1),
      quote_basis_check: quote_basis_check(preview.quote_basis_check),
      portfolios: Enum.map(preview.portfolios, &split_preview_row/1)
    }
  end

  defp preview_quote(row) do
    %{date: date(row.date), close: decimal(row.close), source: row.source}
  end

  # ADR-0028 §2 misclassification guard: stored closes around the effective
  # date checked against the per-row basis classification. The note names the
  # `treat_quotes_as_raw` escape hatch, so an agent seeing a contradiction on
  # a synced series knows the sanctioned fix.
  defp quote_basis_check(check) do
    %{
      status: Atom.to_string(check.status),
      expected_basis: check.expected_basis && Atom.to_string(check.expected_basis),
      observed: check.observed && Atom.to_string(check.observed),
      note: quote_basis_note(check.status)
    }
  end

  defp quote_basis_note(:contradiction) do
    "The stored closes around the effective date contradict the per-row source " <>
      "classification. If this synced series never back-adjusts after splits, set the " <>
      "security's treat_quotes_as_raw flag to force the raw basis; do not book blindly " <>
      "(risk of double adjustment)."
  end

  defp quote_basis_note(:insufficient_quotes) do
    "Insufficient quotes around the effective date to verify the quote basis."
  end

  defp quote_basis_note(_consistent) do
    "The stored closes around the effective date match the per-row source classification."
  end

  defp split_preview_row(row) do
    %{
      portfolio_id: row.portfolio_id,
      portfolio_name: row.portfolio_name,
      quantity_before: decimal(row.quantity_before),
      quantity_after: decimal(row.quantity_after),
      current_position: decimal(row.current_position),
      # Booking creates a row only for portfolios positioned at the effective
      # date; false means this row would not be booked (E17 review, finding 5).
      bookable: row.bookable
    }
  end

  def trades(%{open_lots: lots, closed_trades: closed, orphan_sells: orphans} = trades) do
    %{
      # FR-13: state the matching method so a consumer never has to assume how
      # lots were paired against sells. Trades are matched first-in, first-out.
      method: "fifo",
      # #776: the matcher needs the whole history, so each leg is filtered by
      # its own date, and cut to its newest rows, after it. Recorded here so
      # the decision travels with the payload.
      basis: %{
        bound:
          "from/to: each leg is filtered by its own date (open lots by open date, " <>
            "closed trades by close date, orphan sells by sell date); limit: of what " <>
            "is left, the newest rows of each leg, counted in totals before the cut; " <>
            "the FIFO matcher always reads the whole history",
        method: "fifo"
      },
      limit: trades.limit,
      truncated: trades.truncated,
      totals: trades.totals,
      # #984: the per-trade annualized return is a metric, so its rule
      # travels here (AGENTS.md metric rule) — the same sentence the
      # realized-gains read carries.
      computation_basis: %{
        annualized_return: TradeReturn.basis(),
        # #1369 (Sprint 23 R4): an open lot is priced as the holdings read
        # prices its holding, and names the source.
        latest_price: Ledger.holding_price_basis(),
        # #1142 (plan D-6): a return on no cost is null, never 0.
        realized_pnl_pct: Ledger.realized_pnl_pct_basis(),
        unrealized_pnl_pct: Ledger.unrealized_pnl_pct_basis(),
        decomposition_pct: PnlDecomposition.pct_basis(),
        # The ADR-0015 amendment of 2026-10-07 (#1108): the currency the
        # fees and taxes in every lot and closed trade are in.
        fees_and_taxes: Ledger.trade_fees_basis(),
        # #1212 (Sprint 21 α11): which figures carry the fees and taxes.
        fees_and_taxes_in_figures: Ledger.trade_figures_fees_basis(),
        orphan_sells:
          "a sell the FIFO matcher could not pair with a buy, with the quantity no lot " <>
            "covered: an inbound delivery opens no lot, and a sell larger than the shares " <>
            "bought leaves its remainder here; it is no closed trade, and GET " <>
            "/api/v1/realized_gains names the same sells in unmatched_sells"
      },
      open_lots: Enum.map(lots, &open_lot/1),
      closed_trades: Enum.map(closed, &closed_trade/1),
      orphan_sells: Enum.map(orphans, &orphan_sell/1)
    }
  end

  # `buy_price` stays the recorded transaction-currency price;
  # `buy_price_native` is the security-currency basis the unrealized P&L is
  # computed against (ADR-0033 — nil when no native leg is derivable, in
  # which case the P&L is nil too, never a blind cross-currency comparison).
  # The decomposition fields mirror `holding/2`, against the EUR hub.
  defp open_lot(lot) do
    %{
      open_date: date(lot.open_date),
      quantity: decimal(lot.quantity),
      original_quantity: decimal(lot.original_quantity),
      buy_price: decimal(lot.buy_price),
      buy_price_native: decimal(lot.buy_price_native),
      buy_fees: decimal(lot.buy_fees),
      buy_taxes: decimal(lot.buy_taxes),
      latest_price: decimal(lot.latest_price),
      price_source: reason(lot.price_source),
      price_date: date(lot.price_date),
      unrealized_pnl_abs: decimal(lot.unrealized_pnl_abs),
      unrealized_pnl_pct: decimal(lot.unrealized_pnl_pct),
      currency_code: lot.currency_code,
      base_cost: decimal(lot.base_cost),
      base_currency: lot.base_currency,
      price_return_abs: decimal(lot.price_return_abs),
      price_return_pct: decimal(lot.price_return_pct),
      currency_return_abs: decimal(lot.currency_return_abs),
      currency_return_pct: decimal(lot.currency_return_pct),
      total_return_base_abs: decimal(lot.total_return_base_abs),
      total_return_base_pct: decimal(lot.total_return_base_pct),
      decomposed: lot.decomposed,
      undecomposed_reason: reason(lot.undecomposed_reason)
    }
  end

  defp closed_trade(trade) do
    %{
      open_date: date(trade.open_date),
      close_date: date(trade.close_date),
      quantity: decimal(trade.quantity),
      avg_buy_price: decimal(trade.avg_buy_price),
      avg_sell_price: decimal(trade.avg_sell_price),
      buy_fees: decimal(trade.buy_fees),
      buy_taxes: decimal(trade.buy_taxes),
      sell_fees: decimal(trade.sell_fees),
      sell_taxes: decimal(trade.sell_taxes),
      basis: decimal(trade.basis),
      proceeds: decimal(trade.proceeds),
      realized_pnl_abs: decimal(trade.realized_pnl_abs),
      realized_pnl_pct: decimal(trade.realized_pnl_pct),
      holding_period_days: trade.holding_period_days,
      currency_code: trade.currency_code,
      # #984: computation_basis.annualized_return states the rule.
      annualized_return: decimal(trade.annualized_return),
      annualized_return_reason: reason(trade.annualized_return_reason),
      # #1198: computation_basis.fees_and_taxes states the rule; null and []
      # on every available trade.
      unavailable_reason: reason(Map.get(trade, :unavailable_reason)),
      lots_missing_leg:
        trade
        |> Map.get(:lots_missing_leg, [])
        |> Enum.map(
          &%{
            open_date: date(&1.open_date),
            currency_code: &1.currency_code,
            # #1310: why this lot did not enter, missing_settlement_leg or
            # third_currency.
            reason: reason(Map.get(&1, :reason))
          }
        )
    }
  end

  defp orphan_sell(orphan) do
    %{
      date: date(orphan.date),
      quantity: decimal(orphan.quantity),
      price: decimal(orphan.price),
      currency_code: orphan.currency_code
    }
  end

  def quote(%SecurityQuote{} = quote) do
    %{
      id: quote.id,
      security_id: quote.security_id,
      date: date(quote.date),
      close: decimal(quote.close),
      source: quote.source,
      inserted_at: timestamp(quote.inserted_at),
      updated_at: timestamp(quote.updated_at)
    }
  end

  @doc """
  A stored quote row plus its split-adjustment view (ADR-0028 §2, FR-13):
  `close` stays the stored value (NFR-2), `adjusted_close` is the display
  basis, `basis` states the row's storage basis (`raw`/`provider_mirror`)
  and `adjusted` whether a factor applied.
  """
  def quote(%SecurityQuote{} = quote, adjusted_row) do
    quote
    |> __MODULE__.quote()
    |> Map.merge(%{
      adjusted_close: decimal(adjusted_row.close),
      basis: Atom.to_string(adjusted_row.basis),
      adjusted: adjusted_row.adjusted?
    })
  end

  def holdings(holdings, portfolio_id) when is_list(holdings) do
    %{
      # FR-13/ADR-0033: state the currency basis and read date so a consumer
      # never has to assume which figure is in which currency. The label is
      # enforced by the cost pair the ledger fold carries — no longer an
      # assumption. There is no stored snapshot, so `as_of` documents the
      # read date.
      currency_basis: "security_currency",
      currency_basis_note: holdings_currency_basis_note(),
      # #1142 (plan D-6): the percentages' rules, null on a zero cost basis.
      computation_basis: %{
        latest_price: Ledger.holding_price_basis(),
        unrealized_pnl_pct: Ledger.unrealized_pnl_pct_basis(),
        decomposition_pct: PnlDecomposition.pct_basis(),
        # #1212 (Sprint 21 α11): whether the buys' fees and taxes are in
        # the costs; they are not, while a closed trade's basis counts them.
        fees_and_taxes_in_figures: Ledger.holding_fees_basis()
      },
      as_of: date(Clock.today()),
      data: Enum.map(holdings, &holding(&1, portfolio_id))
    }
  end

  defp holdings_currency_basis_note do
    "cost_basis, avg_cost, latest_price, market_value and unrealized_pnl_* " <>
      "are in each security's own currency (currency_code). base_cost is the " <>
      "settlement-leg amount actually paid, and price_return_*/" <>
      "currency_return_*/total_return_base_* are in base_currency; total = " <>
      "price + currency exactly (ADR-0033). decomposed false with " <>
      "undecomposed_reason (missing_native_cost | missing_base_cost | " <>
      "missing_fx | no_price) marks a row whose figure is honestly " <>
      "unavailable, never guessed."
  end

  # The selectable holding-row fields (FR-37, #665) — kept in lockstep with
  # `holding/2` by the read-ergonomics inventory test.
  @holding_fields [
    :portfolio_id,
    :securities_account_id,
    :security_id,
    :security_name,
    :isin,
    :wkn,
    :currency_code,
    :quantity,
    :avg_cost,
    :cost_basis,
    :latest_price,
    :price_source,
    :price_date,
    :market_value,
    :unrealized_pnl_abs,
    :unrealized_pnl_pct,
    :base_cost,
    :base_currency,
    :price_return_abs,
    :price_return_pct,
    :currency_return_abs,
    :currency_return_pct,
    :total_return_base_abs,
    :total_return_base_pct,
    :decomposed,
    :undecomposed_reason
  ]

  def holding_fields, do: @holding_fields

  def holding(holding, portfolio_id) do
    %{
      portfolio_id: portfolio_id,
      securities_account_id: holding.securities_account_id,
      security_id: holding.security_id,
      security_name: holding.security_name,
      isin: holding.isin,
      wkn: holding.wkn,
      currency_code: holding.currency_code,
      quantity: decimal(holding.quantity),
      avg_cost: decimal(holding.avg_cost),
      cost_basis: decimal(holding.cost_basis),
      latest_price: decimal(holding.latest_price),
      # #1316, #1332 (ADR-0010): where the price comes from — the newest of
      # the latest quote and the last own booked price (the price on today).
      price_source: reason(holding.price_source),
      price_date: date(holding.price_date),
      market_value: decimal(holding.market_value),
      unrealized_pnl_abs: decimal(holding.unrealized_pnl_abs),
      unrealized_pnl_pct: decimal(holding.unrealized_pnl_pct),
      # ADR-0033: the base-currency P&L decomposition (strings, full
      # precision); nil components with decomposed false and a named reason
      # when not derivable — honesty over availability.
      base_cost: decimal(holding.base_cost),
      base_currency: holding.base_currency,
      price_return_abs: decimal(holding.price_return_abs),
      price_return_pct: decimal(holding.price_return_pct),
      currency_return_abs: decimal(holding.currency_return_abs),
      currency_return_pct: decimal(holding.currency_return_pct),
      total_return_base_abs: decimal(holding.total_return_base_abs),
      total_return_base_pct: decimal(holding.total_return_base_pct),
      decomposed: holding.decomposed,
      undecomposed_reason: reason(holding.undecomposed_reason)
    }
  end

  defp reason(nil), do: nil
  defp reason(reason) when is_atom(reason), do: Atom.to_string(reason)

  def holdings_by_security(%{holdings: holdings} = report) do
    %{
      currency: report.currency,
      as_of: date(report.as_of),
      note: report.note,
      holdings: Enum.map(holdings, &holdings_by_security_row/1)
    }
  end

  defp holdings_by_security_row(row) do
    %{
      security_id: row.security_id,
      quantity: decimal(row.quantity),
      market_value: decimal(row.market_value),
      valued: row.valued,
      price_date: date(row.price_date),
      # #406: the resolved native price and the honest unvalued reason
      # ("no_price" | "missing_fx" | null) — a missing-FX security keeps its
      # price visible instead of being reported as priceless.
      latest_price: decimal(row.latest_price),
      price_currency: row.price_currency,
      price_source: row.price_source,
      unvalued_reason: row.unvalued_reason
    }
  end

  @doc """
  Serializes the negative-holdings data-quality report (#570): every
  (depot, security) position with a negative derived quantity plus each
  listed security's total across all depots, quantities as Decimal strings.
  """
  def negative_holdings(report) do
    %{
      as_of: date(report.as_of),
      note: report.note,
      rows: Enum.map(report.rows, &negative_holding_row/1),
      totals: Enum.map(report.totals, &negative_holding_total/1)
    }
  end

  defp negative_holding_row(row) do
    %{
      portfolio_id: row.portfolio_id,
      securities_account_id: row.securities_account_id,
      depot_name: row.depot_name,
      security_id: row.security_id,
      security_name: row.security_name,
      isin: row.isin,
      quantity: decimal(row.quantity),
      total_quantity: decimal(row.total_quantity)
    }
  end

  defp negative_holding_total(total) do
    %{
      security_id: total.security_id,
      security_name: total.security_name,
      total_quantity: decimal(total.total_quantity)
    }
  end

  @doc """
  Serializes the split events missing a positioned portfolio (#1292): the
  ratio parts stay integers, each missing portfolio's quantity entering the
  date is a Decimal string.
  """
  def incomplete_splits(report) do
    %{
      as_of: date(report.as_of),
      note: report.note,
      remedy: report.remedy,
      rows:
        Enum.map(report.rows, fn row ->
          %{
            security_id: row.security_id,
            security_name: row.security_name,
            isin: row.isin,
            date: date(row.date),
            ratio_numerator: row.ratio_numerator,
            ratio_denominator: row.ratio_denominator,
            booked_portfolio_ids: row.booked_portfolio_ids,
            transaction_ids: row.transaction_ids,
            missing_portfolios:
              Enum.map(row.missing_portfolios, fn missing ->
                %{
                  portfolio_id: missing.portfolio_id,
                  portfolio_name: missing.portfolio_name,
                  quantity_before: decimal(missing.quantity_before)
                }
              end)
          }
        end)
    }
  end

  @doc """
  Serializes the stored rate-only cross-currency trades (#1290): every
  financial figure a Decimal string.
  """
  def rate_only_trades(report) do
    %{
      as_of: date(report.as_of),
      note: report.note,
      remedy: report.remedy,
      rows:
        Enum.map(report.rows, fn row ->
          %{
            id: row.id,
            portfolio_id: row.portfolio_id,
            security_id: row.security_id,
            security_name: row.security_name,
            cash_account_id: row.cash_account_id,
            cash_account_currency_code: row.cash_account_currency_code,
            date: date(row.date),
            type: row.type,
            currency_code: row.currency_code,
            quantity: decimal(row.quantity),
            price: decimal(row.price),
            fees: decimal(row.fees),
            taxes: decimal(row.taxes),
            settlement_fx_rate: decimal(row.settlement_fx_rate),
            booked_cash: decimal(row.booked_cash),
            expected_cash: decimal(row.expected_cash),
            difference: decimal(row.difference)
          }
        end)
    }
  end

  # --- S33 L1 begin ---
  @doc """
  Serializes `Portfolixir.Ledger.CrossCurrencyTransfers.report/0` (#1490,
  N-02): the stored cash transfers between accounts of two currencies, each
  with both accounts and their currencies, every financial figure a Decimal
  string.
  """
  def cross_currency_transfers(report) do
    %{
      as_of: date(report.as_of),
      note: report.note,
      remedy: report.remedy,
      rows:
        Enum.map(report.rows, fn row ->
          %{
            id: row.id,
            portfolio_id: row.portfolio_id,
            date: date(row.date),
            currency_code: row.currency_code,
            gross_amount: decimal(row.gross_amount),
            settlement_fx_rate: decimal(row.settlement_fx_rate),
            settlement_amount: decimal(row.settlement_amount),
            cash_account_id: row.cash_account_id,
            cash_account_name: row.cash_account_name,
            cash_account_currency_code: row.cash_account_currency_code,
            counter_cash_account_id: row.counter_cash_account_id,
            counter_cash_account_name: row.counter_cash_account_name,
            counter_cash_account_currency_code: row.counter_cash_account_currency_code
          }
        end)
    }
  end

  # --- S33 L1 end ---

  # --- S33 D4 begin ---
  @doc """
  Serializes `Portfolixir.Ledger.DatedAhead.report/0` (#1509, R-002;
  ADR-0004's amendment of 2026-12-03, point 2): the stored bookings dated
  after today, each counting from its date, every financial figure a
  Decimal string.
  """
  def dated_ahead(report) do
    %{
      as_of: date(report.as_of),
      time_zone: report.time_zone,
      note: report.note,
      remedy: report.remedy,
      rows:
        Enum.map(report.rows, fn row ->
          %{
            id: row.id,
            portfolio_id: row.portfolio_id,
            type: row.type,
            date: date(row.date),
            days_ahead: row.days_ahead,
            currency_code: row.currency_code,
            gross_amount: decimal(row.gross_amount),
            quantity: decimal(row.quantity),
            price: decimal(row.price),
            security_id: row.security_id,
            security_name: row.security_name,
            cash_account_id: row.cash_account_id,
            securities_account_id: row.securities_account_id
          }
        end)
    }
  end

  # --- S33 D4 end ---

  @doc """
  Serializes `Portfolixir.Ledger.StatedCash.report/0` (#1371, #1698; ADR-0053,
  amendment of 2026-11-02, point 4, and third amendment of 2026-12-24): the
  stored buys and sells whose cash misses quantity × price ± fees and taxes, or
  whose security amount misses quantity × price, each with its figures and, for
  either amount, what is stored, derived, the difference and the tolerance (null
  for one that agrees), every financial figure a Decimal string.
  """
  def cash_mismatch_trades(report) do
    %{
      as_of: date(report.as_of),
      note: report.note,
      remedy: report.remedy,
      tolerance_rule: report.tolerance_rule,
      rows:
        Enum.map(report.rows, fn row ->
          %{
            id: row.id,
            portfolio_id: row.portfolio_id,
            security_id: row.security_id,
            security_name: row.security_name,
            cash_account_id: row.cash_account_id,
            date: date(row.date),
            type: row.type,
            currency_code: row.currency_code,
            quantity: decimal(row.quantity),
            price: decimal(row.price),
            fees: decimal(row.fees),
            taxes: decimal(row.taxes),
            settlement_fx_rate: decimal(row.settlement_fx_rate),
            stored_cash: decimal(row.stored_cash),
            derived_cash: decimal(row.derived_cash),
            difference: decimal(row.difference),
            tolerance: decimal(row.tolerance),
            cash_account_currency_code: row.cash_account_currency_code,
            stored_security_amount: decimal(row.stored_security_amount),
            derived_security_amount: decimal(row.derived_security_amount),
            security_amount_difference: decimal(row.security_amount_difference),
            security_amount_tolerance: decimal(row.security_amount_tolerance)
          }
        end)
    }
  end

  @doc """
  Serializes a `Portfolixir.Portfolios.Reconcile` result (ADR-0029 §6): the
  self-describing basis, the verbatim resolution guidance, matched rows with
  their `matched_via` tier and Decimal-string quantities/delta, ambiguous rows
  with candidates, unmatched rows with a reason, and held ledger positions
  absent from the external list.
  """
  def reconcile(result) do
    %{
      basis: %{
        as_of: date(result.basis.as_of),
        scope: Atom.to_string(result.basis.scope),
        portfolio_id: result.basis.portfolio_id,
        view_id: result.basis.view_id,
        note: result.basis.note
      },
      guidance: result.guidance,
      # Input row order, not security id (#609): a finding maps back to the
      # line the caller sent by position, and each match is keyed by the
      # lowest input index it aggregates.
      matched:
        result.matched
        |> Enum.sort_by(&lowest_row_index/1)
        |> Enum.map(&reconcile_match/1),
      ambiguous: Enum.map(result.ambiguous, &reconcile_ambiguous/1),
      unmatched: Enum.map(result.unmatched, &reconcile_unmatched/1),
      missing_from_list: Enum.map(result.missing_from_list, &reconcile_missing/1)
    }
  end

  defp reconcile_match(match) do
    %{
      security: reconcile_security(match.security),
      matched_via: Atom.to_string(match.matched_via),
      weak_match: match.weak_match,
      caveat: match.caveat,
      ledger_quantity: decimal(match.ledger_quantity),
      external_quantity: decimal(match.external_quantity),
      delta: decimal(match.delta),
      aggregated: match.aggregated,
      rows:
        Enum.map(match.rows, fn row ->
          %{
            index: row.index,
            identifier: row.identifier,
            quantity: decimal(row.quantity),
            matched_via: Atom.to_string(row.matched_via)
          }
        end)
    }
  end

  defp reconcile_ambiguous(entry) do
    %{
      identifier: entry.identifier,
      quantity: decimal(entry.quantity),
      currency: entry.currency,
      row_index: entry.row_index,
      candidates: Enum.map(entry.candidates, &reconcile_security/1)
    }
  end

  defp reconcile_unmatched(entry) do
    %{
      identifier: entry.identifier,
      quantity: decimal(entry.quantity),
      currency: entry.currency,
      row_index: entry.row_index,
      reason: Atom.to_string(entry.reason)
    }
  end

  defp reconcile_missing(entry) do
    %{
      security: reconcile_security(entry.security),
      ledger_quantity: decimal(entry.ledger_quantity)
    }
  end

  defp lowest_row_index(match) do
    match.rows |> Enum.map(& &1.index) |> Enum.min()
  end

  # Identity only (#609): the reconcile rows exist to be matched back to an
  # external list, so the listing projection's `asset_class` rode along as a
  # mostly-null filler on every row. Deliberately narrower than
  # `security_listing/1`.
  defp reconcile_security(nil), do: nil

  defp reconcile_security(%Security{} = security) do
    %{
      id: security.id,
      name: security.name,
      ticker_symbol: security.ticker_symbol,
      isin: security.isin,
      wkn: security.wkn,
      currency_code: security.currency_code
    }
  end

  # `include_positions: false` (FR-37, #665) omits the position rows for a
  # roll-up-only read; the totals, cash balances and note are untouched and
  # `positions_included` states which shape the caller got.
  def valuation(%{positions: positions} = valuation, opts \\ []) do
    include_positions? = Keyword.get(opts, :include_positions, true)

    base = %{
      portfolio_id: valuation.portfolio_id,
      base_currency: valuation.base_currency,
      # FR-13: describe the read date and the chosen basis so a consumer never
      # has to assume how totals were built. There is no stored snapshot, so
      # `as_of` documents the read date (mirrors the income report).
      as_of: date(Clock.today()),
      valuation_note: valuation_note(valuation.base_currency),
      total_value: decimal(valuation.total_value),
      total_cash: decimal(valuation.total_cash),
      counting_cash: decimal(valuation.counting_cash),
      total_with_cash: decimal(valuation.total_with_cash),
      cash_quote: decimal(valuation.cash_quote),
      unvalued_count: valuation.unvalued_count,
      # #1081 (D-3): the cash the totals leave out, counted in every form and
      # with or without the position rows, so the routine roll-up read says
      # what total_cash does not hold; cash_balances names each account.
      unvalued_cash_count: valuation.unvalued_cash_count,
      trade_priced_count: valuation.trade_priced_count,
      stale_priced_count: valuation.stale_priced_count,
      newest_quote_date: newest_quote_date(valuation),
      positions_included: include_positions?,
      cash_balances: Enum.map(valuation.cash_balances, &valuation_cash/1)
    }

    if include_positions? do
      Map.put(base, :positions, Enum.map(positions, &valuation_position/1))
    else
      base
    end
  end

  defp valuation_note(base_currency) do
    "Totals are in #{base_currency} (base_currency), converted via the EUR " <>
      "hub at each position's stored rate. " <>
      price_rule_note() <>
      " `price_source`, `price_date` and " <>
      "`valued` indicate per-position price staleness (stale_priced_count " <>
      "counts quoted positions whose quote is older than the data-quality " <>
      "threshold; newest_quote_date is the newest stored quote date across " <>
      "the quoted, non-retired positions, null when none is quote-priced), " <>
      "and `unvalued_reason` says " <>
      "why a position is unvalued (no_price: nothing resolves; missing_fx: " <>
      "latest_price/price_currency are known but no stored rate path " <>
      "reaches the base currency). " <> unvalued_cash_note()
  end

  # #1081 (D-3): every valuation form says what its cash total leaves out,
  # so an agent's include_positions=false read does not hide it.
  defp unvalued_cash_note do
    "A cash account whose currency has no stored rate path to the base " <>
      "currency is left out of total_cash and total_with_cash: " <>
      "unvalued_cash_count counts such accounts in scope that hold a non-zero " <>
      "balance, and cash_balances lists each with valued: false and its " <>
      "balance in its own currency, never converted."
  end

  @doc """
  Serializes the cross-portfolio view valuation (ADR-0024): the `for_portfolio`
  shape with `view_id` in place of `portfolio_id`, plus account-level `overlap`
  data (which depots/cash accounts carry more than one of the view's included
  buckets — badge data; the totals are already deduplicated) and
  `by_asset_class`, what the total with cash consists of.

  With `view_id` nil it serializes the view-less total of every account
  (`Valuation.for_view(nil)`, #1007) in the same shape, its note naming that
  scope.
  """
  def view_valuation(%{positions: positions} = valuation, opts \\ []) do
    include_positions? = Keyword.get(opts, :include_positions, true)

    base = %{
      view_id: valuation.view_id,
      base_currency: valuation.base_currency,
      # FR-13: `as_of` documents the read date (no stored snapshot exists) and
      # the note states the cross-portfolio, count-once basis of the totals.
      as_of: date(Clock.today()),
      valuation_note: view_valuation_note(valuation.base_currency, valuation.view_id),
      total_value: decimal(valuation.total_value),
      total_cash: decimal(valuation.total_cash),
      counting_cash: decimal(valuation.counting_cash),
      total_with_cash: decimal(valuation.total_with_cash),
      cash_quote: decimal(valuation.cash_quote),
      unvalued_count: valuation.unvalued_count,
      # #1081 (D-3): as on the portfolio valuation.
      unvalued_cash_count: valuation.unvalued_cash_count,
      trade_priced_count: valuation.trade_priced_count,
      stale_priced_count: valuation.stale_priced_count,
      newest_quote_date: newest_quote_date(valuation),
      # ADR-0062, amendment of 2026-12-31, point 2: with and without the
      # position rows, so the roll-up read says what the total consists of.
      by_asset_class: composition(valuation.by_asset_class),
      overlap: view_overlap(valuation.overlap),
      # Whether the view's resolution matches no account at all (fix round):
      # clients can hint "matches no accounts" instead of a silent 0 total.
      matches_no_accounts: Map.get(valuation, :matches_no_accounts, false),
      # FR-37 reaching the view scope (#740): the roll-up-only shape omits the
      # position rows and says so, exactly like the portfolio valuation.
      positions_included: include_positions?,
      cash_balances: Enum.map(valuation.cash_balances, &valuation_cash/1)
    }

    if include_positions? do
      Map.put(base, :positions, Enum.map(positions, &valuation_position/1))
    else
      base
    end
  end

  # #1007 (D-5): the view-less read, `view_id` nil, is the total of every
  # account, and its note says so instead of describing a view. The
  # dashboard's card is valued in the first portfolio's base currency and
  # follows the default view, so the note names the conditions under which
  # the two figures agree rather than claiming they always do.
  defp view_valuation_note(base_currency, nil) do
    "Totals are in #{base_currency} across ALL portfolios and every account, " <>
      "each counted once, with no view, converted via the EUR hub. It equals " <>
      "the dashboard's total when the first portfolio's base currency is EUR " <>
      "and no default view is set. " <> price_flags_note()
  end

  defp view_valuation_note(base_currency, _view_id) do
    "Totals are in #{base_currency} across ALL portfolios, converted via the " <>
      "EUR hub; each account matching the view counts exactly once, however " <>
      "many included buckets it carries (`overlap` lists the multi-bucket " <>
      "accounts). " <> price_flags_note()
  end

  # #1508 (ADR-0010's amendment of 2026-12-03): every valuation form states
  # the price rule, the one the performance walk reads for each day; the
  # API reference sends a reader of the performance read here for it.
  defp price_rule_note do
    "Price: " <> PriceOnDay.basis(:instance) <> "."
  end

  defp price_flags_note do
    price_rule_note() <>
      " `price_source`, `price_date` and `valued` indicate " <>
      "per-position price staleness (stale_priced_count counts quoted " <>
      "positions whose quote is older than the data-quality threshold; " <>
      "newest_quote_date is the newest stored quote date across the quoted, " <>
      "non-retired positions, null when none is quote-priced), and " <>
      "`unvalued_reason` says why a position is unvalued (no_price | missing_fx). " <>
      unvalued_cash_note()
  end

  # #798: the freshness read, ISO-dated; absent or nil when no held position
  # is quote-priced.
  defp newest_quote_date(%{newest_quote_date: %Date{} = date}), do: Date.to_iso8601(date)
  defp newest_quote_date(_valuation), do: nil

  defp composition(%{classes: classes, cash: cash} = parts) do
    %{
      classes:
        Enum.map(classes, fn part ->
          %{
            asset_class: part.asset_class,
            value: decimal(part.value),
            share: decimal(part.share),
            position_count: part.position_count
          }
        end),
      cash: %{value: decimal(cash.value), share: decimal(cash.share)},
      unvalued_position_count: parts.unvalued_position_count,
      computation_basis: Composition.computation_basis()
    }
  end

  defp view_overlap(overlap) do
    %{
      overlapping: overlap.overlapping?,
      securities_account_ids: overlap.securities_account_ids,
      cash_account_ids: overlap.cash_account_ids
    }
  end

  defp valuation_cash(cash) do
    %{
      cash_account_id: cash.cash_account_id,
      name: cash.name,
      currency: cash.currency,
      balance: decimal(cash.balance),
      base_value: decimal(cash.base_value),
      valued: cash.valued,
      liquidity_role: cash.liquidity_role,
      deployable: cash.deployable
    }
  end

  defp valuation_position(position) do
    %{
      securities_account_id: position.securities_account_id,
      security_id: position.security_id,
      security_name: position.security_name,
      asset_class: position.asset_class,
      security_currency: position.security_currency,
      quantity: decimal(position.quantity),
      latest_price: decimal(position.latest_price),
      # #779: when the price is from — a stale quote reads as a live one
      # without it.
      price_date: date(position.price_date),
      # #406: the currency the resolved price is denominated in, and the
      # honest unvalued reason ("no_price" | "missing_fx" | null) — a
      # missing-FX position keeps its native price visible.
      price_currency: position.price_currency,
      price_source: position.price_source,
      market_value: decimal(position.market_value),
      weight: decimal(position.weight),
      valued: position.valued,
      unvalued_reason: position.unvalued_reason
    }
  end

  def target(%Target{} = target) do
    %{
      portfolio_id: target.portfolio_id,
      classification_id: target.classification_id,
      category_id: target.category_id,
      # `null` for a category target; the security id for a position target
      # (ADR-0030, #481).
      security_id: target.security_id,
      target_weight: decimal(target.target_weight)
    }
  end

  @doc """
  A **position** target row (ADR-0030, #481): the target fields plus the
  `stale` flag (#481 fix round) — `true` when the security no longer sits under
  the stored category in the row's classification, so a reclassified security's
  row is visibly steering its old category instead of being silently miscounted
  — and `security_name` (UAT polish round), read from the batch-preloaded
  security association so a client can name the position without a second call.
  """
  def position_target(%Target{} = target) do
    target
    |> target()
    |> Map.put(:security_name, position_security_name(target))
    |> Map.put(:stale, target.stale == true)
  end

  @doc """
  A position-target row with its `drift_weight` (FR-37 reaching the position
  level, #740) and the `drift_target_weight` it was measured against
  (ADR-0040, amendment of 2026-12-05, point 6): the security's actual weight
  minus its position SOLL as the allocation read compared it, which under a
  short plan is not the row's `target_weight`. Both are Decimal strings, or
  `null` when the allocation carries no row for the security.
  """
  def position_target(%Target{} = target, %{drift_weight: drift, drift_target_weight: against}) do
    target
    |> position_target()
    |> Map.put(:drift_weight, decimal(drift))
    |> Map.put(:drift_target_weight, decimal(against))
  end

  # The association is batch-preloaded by `Targets.list_position_targets/2`;
  # a not-loaded or vanished security serializes as `nil` rather than raising.
  defp position_security_name(%Target{security: %Security{name: name}}), do: name
  defp position_security_name(%Target{}), do: nil

  @doc """
  A category's **effective** target roll-up (ADR-0030, #481) with financial
  weights as strings: the explicit category weight (or `null`), the position
  sum (or `null`), the resolved effective weight, the `conflict` flag that
  surfaces an explicit/position mismatch, and the `has_stale` flag (#481 fix
  round) marking a category whose position rows include a stale one.
  """
  def effective_target(effective) do
    %{
      category_id: effective.category_id,
      explicit: decimal(effective.explicit),
      position_sum: decimal(effective.position_sum),
      effective: decimal(effective.effective),
      conflict: effective.conflict,
      has_stale: effective.has_stale
    }
  end

  @doc """
  The per-plan cash target (ADR-0020) as a Decimal string, or `nil` when none is
  steered. The cash target moved off the portfolio object onto the (view,
  classification) plan; this serializes the plan's cash target weight.
  """
  def cash_target(weight), do: %{cash_target_weight: decimal(weight)}

  @doc """
  A SOLL plan version (ADR-0027). It carries no cash target: that is the
  view's (note of 2026-12-05; R-136), served by `cash_target/1`.
  """
  def plan(%TargetPlan{} = plan) do
    %{
      id: plan.id,
      portfolio_id: plan.portfolio_id,
      view_id: plan.view_id,
      classification_id: plan.classification_id,
      name: plan.name,
      status: plan.status
    }
  end

  @doc "A depot snapshot marker (ADR-0027) — scope + as-of date, no values."
  def snapshot(%Snapshot{} = snapshot) do
    %{
      id: snapshot.id,
      name: snapshot.name,
      view_id: snapshot.view_id,
      as_of: Date.to_iso8601(snapshot.as_of)
    }
  end

  @doc """
  The counterfactual comparison (ADR-0027): buy-and-hold of the snapshot's
  frozen holdings vs. the scope's real TTWROR since the as-of date. All
  financial decimals as strings; self-describing via `basis` and explicit
  `gaps` (AR-4).
  """
  def snapshot_comparison(comparison) do
    %{
      snapshot: %{
        id: comparison.snapshot.id,
        name: comparison.snapshot.name,
        as_of: Date.to_iso8601(comparison.snapshot.as_of),
        view_id: comparison.snapshot.view_id
      },
      base_currency: comparison.base_currency,
      as_of: Date.to_iso8601(comparison.as_of),
      today: Date.to_iso8601(comparison.today),
      as_of_value: decimal(comparison.as_of_value),
      current_value: decimal(comparison.current_value),
      snapshot_return: decimal(comparison.snapshot_return),
      real_ttwror: decimal(comparison.real_ttwror),
      # ADR-0027's 2026-08-15 amendment §4 (#708) is review-blocking and it
      # binds this payload as much as the screen: the pre-cost return is never
      # served alone. These three travel together, and `basis` below states
      # which cost kinds left the return and which stayed in it.
      real_ttwror_before_costs: decimal(comparison.real_ttwror_before_costs),
      transaction_costs: decimal(comparison.transaction_costs),
      cost_recovery: %{
        state: to_string(comparison.cost_recovery.state),
        outstanding: decimal(comparison.cost_recovery.outstanding),
        transaction_costs: decimal(comparison.cost_recovery.transaction_costs)
      },
      series:
        Enum.map(comparison.series, fn point ->
          %{
            date: Date.to_iso8601(point.date),
            snapshot_value: decimal(point.snapshot_value),
            snapshot_indexed: decimal(point.snapshot_indexed),
            real_indexed: decimal(point.real_indexed)
          }
        end),
      gaps: %{
        unvalued_securities:
          Enum.map(comparison.gaps.unvalued_securities, fn gap ->
            %{
              security_id: gap.security_id,
              security_name: gap.security_name,
              reason: gap.reason
            }
          end)
      },
      basis: comparison_basis(comparison.basis)
    }
  end

  # The window's dates serialize as ISO strings like every other date in this
  # module; the rest of the basis is already JSON-shaped.
  defp comparison_basis(%{window: %{from: from, to: to}} = basis) do
    %{basis | window: %{from: Date.to_iso8601(from), to: Date.to_iso8601(to)}}
  end

  defp comparison_basis(basis), do: basis

  # FR-37 (#665) read ergonomics: `include_positions: false` omits the
  # per-category (and unassigned) position rows for a roll-up-only read, and
  # `min_drift` (a non-negative Decimal) keeps only the category rows whose
  # absolute drift_weight meets the threshold — a category without a target
  # carries a null drift (ADR-0023, amendment of 2026-12-05) and is filtered
  # out with it; one with a stored 0 % drifts by its actual weight. The response states its own basis:
  # `positions_included`, the applied `min_drift` and `categories_total` (the
  # pre-filter row count), so a filtered read is never mistaken for the whole
  # tree. Filtered rows are returned flat — a kept child's ancestor may be
  # absent when its own drift is under the threshold.
  # `tax_context` (issue #667): the caller-built trim-budget block, attached
  # only when requested so the trim decision's tax headroom is readable where
  # the drift is read — the block itself states that it is holder-scoped,
  # never portfolio-scoped.
  def allocation(allocation, opts \\ []) do
    include_positions? = Keyword.get(opts, :include_positions, true)
    min_drift = Keyword.get(opts, :min_drift)

    categories =
      allocation.categories
      |> Enum.filter(&Allocation.drift_at_least?(&1, min_drift))
      |> Enum.map(&allocation_category(&1, include_positions?))

    allocation
    |> allocation_base(categories, include_positions?, min_drift)
    |> put_tax_context(Keyword.get(opts, :tax_context))
  end

  defp put_tax_context(payload, nil), do: payload
  defp put_tax_context(payload, tax_context), do: Map.put(payload, :tax_context, tax_context)

  defp allocation_base(allocation, categories, include_positions?, min_drift) do
    %{
      portfolio_id: allocation.portfolio_id,
      classification_id: allocation.classification_id,
      classification_name: allocation.classification_name,
      base_currency: allocation.base_currency,
      total_value: decimal(allocation.total_value),
      unvalued_count: allocation.unvalued_count,
      unvalued_position_count: allocation.unvalued_position_count,
      positions_included: include_positions?,
      min_drift: decimal(min_drift),
      categories_total: length(allocation.categories),
      categories: categories,
      cash: allocation_cash(allocation.cash),
      top_level_target_sum: decimal(allocation.top_level_target_sum),
      # ADR-0040 §4: the remainder travels with the weights, so an agent never
      # has to subtract to discover that a plan is short on purpose; and the
      # drift base is named, so drift is never read without knowing what it is
      # drift against. `allocated_portion` means each category and position
      # target was scaled to fill what the cash target leaves before the
      # comparison (amendment of 2026-12-05, point 5); each row names the
      # scaled target in `drift_target_weight`.
      unallocated_remainder: decimal(Map.get(allocation, :unallocated_remainder)),
      drift_basis: Map.get(allocation, :drift_basis),
      # The plan's sum without the cash target. Since ADR-0040's amendment of
      # 2026-12-05 it is no figure of its own (`top_level_target_sum` rolls a
      # blank parent up itself); it stays for readers of the old shape.
      deep_target_sum: decimal(Map.get(allocation, :deep_target_sum)),
      unassigned: allocation_unassigned(allocation.unassigned, include_positions?)
    }
    |> put_positions_basis(include_positions?)
  end

  # The position rows' drift-share basis and its gaps (AGENTS.md; E25 S4,
  # G14) travel with the position rows: a roll-up-only read carries none.
  defp put_positions_basis(payload, true),
    do: Map.put(payload, :computation_basis, Allocation.computation_basis())

  defp put_positions_basis(payload, false), do: payload

  @excluded_members_note "excluded_members names each member left out, once across the tree."

  # #1368 (ADR-0010; plan D-4): the price rule is part of the computation
  # basis (AGENTS.md: every metric states it in its payload).
  @category_price_rule "Each member is priced by the valuation's rule: its latest quote, " <>
                         "or its last own booked price where that is newer or no quote " <>
                         "exists (ADR-0010), each position naming it in " <>
                         "price_source (quote | trade) and price_date, so a category adds up " <>
                         "to what GET /api/v1/portfolios/:portfolio_id/valuation and the " <>
                         "holdings read give for the same positions; a member with neither is " <>
                         "excluded as no_usable_price. "

  @doc """
  Per-category result (ADR-0041 slice one, #712).

  Financial values are Decimal strings (AR-11). The payload states its
  computation basis in one line — this is a figure about the CURRENT
  COMPOSITION, with no period, no membership variant and no as-of — and every
  category names how many of its members it covers plus the rows it could not,
  so an aggregate always resolves into the rows behind it.

  The scope travels with it too (#901): `scope` is `portfolio` (one
  portfolio, `view_id` set when a view narrows it), `view` (a view across
  every portfolio, `portfolio_id` null) or `all` (every portfolio with no
  view, #1091, both ids null), `base_currency` is the currency of every
  money figure, and `basis_note` closes on the scope in words.

  `excluded_members` (#1091; the engine's list since #1048) names each
  member the roll-up leaves out once across the tree, in every form, with
  the category it is filed under, its reason and, when only the currency
  of its cost keeps it out, that cost in the currency it was paid in.
  """
  def category_result(result) do
    %{
      portfolio_id: result.portfolio_id,
      view_id: result.view_id,
      scope: Atom.to_string(result.scope),
      base_currency: result.base_currency,
      classification_id: result.classification_id,
      # ADR-0041 §1: one line, and it travels with the numbers.
      basis: result.basis,
      basis_note:
        "Invested, current value and result over the positions filed under " <>
          "each category today. A statement about the current composition: " <>
          "no period, no membership basis, no as-of. The percentage is the " <>
          "sum of results divided by the sum of invested, never a mean of the " <>
          "members' percentages. Invested is the members' base_cost, without the buys' " <>
          "fees and taxes, so the result is before them; a sold position's fees and taxes " <>
          "are in its closed trade's basis (GET /api/v1/securities/:security_id/trades). " <>
          @category_price_rule <>
          category_result_scope(result),
      categories: Enum.map(result.categories, &category_result_row/1),
      excluded_members: Enum.map(result.excluded_members, &category_excluded_member/1)
    }
  end

  defp category_excluded_member(member) do
    %{
      security_id: member.security_id,
      security_name: member.security_name,
      category_id: member.category_id,
      reason: reason(member.reason),
      # Decimal strings in the API's one form (normalized), as every other
      # amount of this payload; the screen prints them as money.
      native_costs:
        Enum.map(member.native_costs, &%{amount: decimal(&1.amount), currency: &1.currency})
    }
  end

  # Every form serves excluded_members (#1091), so every scope sentence names
  # it.
  defp category_result_scope(%{scope: :portfolio, view_id: nil} = result),
    do:
      "Scope: the positions of portfolio #{result.portfolio_id}, in its base " <>
        "currency #{result.base_currency}. " <> @excluded_members_note

  defp category_result_scope(%{scope: :portfolio} = result),
    do:
      "Scope: the positions of portfolio #{result.portfolio_id} that match view " <>
        "#{result.view_id}, in its base currency #{result.base_currency}. " <>
        @excluded_members_note

  defp category_result_scope(%{scope: :view} = result),
    do:
      "Scope: the positions matching view #{result.view_id} across every portfolio, " <>
        "each account counted once, in EUR; a member whose cost was not paid in " <>
        "EUR is excluded as missing_base_cost. " <> @excluded_members_note

  defp category_result_scope(%{scope: :all}),
    do:
      "Scope: the positions of every portfolio, each account counted once, in EUR, " <>
        "with no view; a member held in a portfolio whose base currency is not EUR " <>
        "has no EUR cost, is excluded as missing_base_cost and is named in " <>
        "excluded_members with its cost in the currency it was paid in."

  defp category_result_row(row) do
    %{
      category_id: row.category_id,
      parent_id: row.parent_id,
      name: row.name,
      invested: decimal(row.invested),
      current_value: decimal(row.current_value),
      result_abs: decimal(row.result_abs),
      # Null rather than "0" when nothing is invested: there is no percentage
      # to state, and a zero would claim the category is flat.
      result_pct: decimal(row.result_pct),
      covered_count: row.covered_count,
      member_count: row.member_count,
      excluded:
        Enum.map(row.excluded, fn entry ->
          %{
            security_id: entry.security_id,
            security_name: entry.security_name,
            reason: reason(entry.reason)
          }
        end),
      positions:
        Enum.map(row.positions, fn position ->
          %{
            security_id: position.security_id,
            security_name: position.security_name,
            quantity: decimal(position.quantity),
            # #1368 (ADR-0010): where the member's price comes from -- the
            # newest of the latest quote and the last own booked price.
            price_source: reason(position.price_source),
            price_date: date(position.price_date),
            invested: decimal(position.invested),
            current_value: decimal(position.current_value),
            result_abs: decimal(position.result_abs),
            result_pct: decimal(position.result_pct)
          }
        end)
    }
  end

  defp allocation_cash(cash) do
    %{
      market_value: decimal(cash.market_value),
      actual_weight: decimal(cash.actual_weight),
      target_weight: decimal(cash.target_weight),
      # true where a cash target is stored, a stored 0 included; without one
      # the two drift fields are null (ADR-0023, amendment of 2026-12-05,
      # point 3).
      has_target: Map.get(cash, :has_target, false),
      # The stored cash target, never scaled (ADR-0040, amendment of
      # 2026-12-05, points 4 and 6); null where none is stored.
      drift_target_weight: decimal(Map.get(cash, :drift_target_weight)),
      drift_weight: decimal(cash.drift_weight),
      drift_value: decimal(cash.drift_value),
      # true when cash is distributed into currency buckets (issue #407):
      # the currency classification attributes cash to its currency category,
      # so consumers should render no separate Cash row in that view.
      distributed: Map.get(cash, :distributed, false)
    }
  end

  # `target_weight` is the category's EFFECTIVE target (ADR-0030 slice 2a;
  # ADR-0040, amendment of 2026-12-05): the sum of its position rows when any
  # exist, else the explicit category weight, else the sum of its children's
  # effective targets. `target_source` says which: "positions", "own",
  # "children", or null for a category without a target. `conflict` flags a
  # diverging explicit weight, `has_stale` a stale position row filed under
  # the category.
  # The three sources as the strings the contract names; never an atom made
  # from input, and null where the category has no target.
  defp target_source(:positions), do: "positions"
  defp target_source(:own), do: "own"
  defp target_source(:children), do: "children"
  defp target_source(nil), do: nil

  defp allocation_category(category, include_positions?) do
    base = %{
      category_id: category.category_id,
      parent_id: category.parent_id,
      depth: category.depth,
      name: category.name,
      color: category.color,
      own_market_value: decimal(category.own_market_value),
      market_value: decimal(category.market_value),
      actual_weight: decimal(category.actual_weight),
      target_weight: decimal(category.target_weight),
      target_source: target_source(Map.get(category, :target_source)),
      # Whether the plan gives this category a target at all, a stored 0 %
      # included (ADR-0023, amendment of 2026-12-05, points 2 and 4): the one
      # fact `target_weight`, 0 without a target, cannot tell.
      has_target: category.has_target,
      # The target the drift was measured against (ADR-0040, amendment of
      # 2026-12-05, point 6): target_weight × (1 − cash target) / (sum − cash
      # target) where the plan is short of 100 %, target_weight otherwise,
      # null for a row without a target. An agent does not divide to check.
      drift_target_weight: decimal(Map.get(category, :drift_target_weight)),
      # Both null for a row without a target: no target, no drift.
      drift_weight: decimal(category.drift_weight),
      drift_value: decimal(category.drift_value),
      child_target_sum: decimal(category.child_target_sum),
      conflict: category.conflict,
      has_stale: category.has_stale,
      # The held securities without a value its weight leaves out, in it and
      # in its subcategories (Sprint 43).
      unvalued_position_count: category.unvalued_position_count
    }

    if include_positions? do
      Map.put(base, :positions, Enum.map(category.positions, &allocation_position/1))
    else
      base
    end
  end

  # Without a position SOLL, `drift_value` is the position's share of its
  # category's drift and `rebalance_quantity` the indicative quantity to sell
  # (positive) or buy (negative) at the implied unit price — display-only
  # hints (ADR-0023), nil without a plan, in a category without a target
  # (amendment of 2026-12-05) and for SOLL-less `unassigned` positions.
  # With a position SOLL (ADR-0030 slice 2a) the row carries
  # `target_weight` and its own `drift_weight` (actual − target), and both
  # hints derive from that own drift; `held` is false for a SOLL-only row
  # (IST 0 — a position planned but not yet bought), whose hint prices at the
  # latest stored quote (null when no price exists) with `quote_date` naming
  # that quote's date (#481 slice 2a fix round). `held` means holdings
  # presence, not "valued". `stale` marks a row whose attached SOLL row no
  # longer matches the security's current category. Unassigned entries attach
  # their position SOLL too. All financial decimals are strings.
  #
  # `unit_price` is the price `rebalance_quantity` was divided by, in the base
  # currency, and `hint_basis` whether the hint is the position's own or a
  # share of its category's; both null without a hint (ADR-0062, amendment of
  # 2026-12-31, points 4 and 6). A held row's price is of `price_date`, an
  # unheld one's of `quote_date`.
  defp allocation_position(position) do
    %{
      security_id: position.security_id,
      security_name: position.security_name,
      quantity: decimal(position.quantity),
      market_value: decimal(position.market_value),
      weight: decimal(position.weight),
      target_weight: decimal(position.target_weight),
      # Its position target as its drift counts it, scaled as its category's
      # (ADR-0040, amendment of 2026-12-05, point 6); null without one.
      drift_target_weight: decimal(Map.get(position, :drift_target_weight)),
      drift_weight: decimal(position.drift_weight),
      drift_value: decimal(position.drift_value),
      rebalance_quantity: decimal(position.rebalance_quantity),
      unit_price: decimal(position.unit_price),
      hint_basis: hint_basis(position.hint_basis),
      held: position.held,
      stale: Map.get(position, :stale, false),
      price_date: date(Map.get(position, :price_date)),
      quote_date: date(Map.get(position, :quote_date))
    }
  end

  defp hint_basis(:own_target), do: "own_target"
  defp hint_basis(:category_share), do: "category_share"
  defp hint_basis(nil), do: nil

  defp allocation_unassigned(nil, _include_positions?), do: nil

  defp allocation_unassigned(unassigned, include_positions?) do
    base = %{
      market_value: decimal(unassigned.market_value),
      actual_weight: decimal(unassigned.actual_weight)
    }

    if include_positions? do
      Map.put(base, :positions, Enum.map(unassigned.positions, &allocation_position/1))
    else
      base
    end
  end

  def risk(risk) do
    %{
      portfolio_id: risk.portfolio_id,
      base_currency: risk.base_currency,
      # FR-13: `as_of` documents the read date; the lens is derived on read from
      # the live valuation, so there is no stored snapshot date to report. The
      # note states the basis so a consumer never has to assume what the weights
      # and HHI are a share of.
      as_of: date(Clock.today()),
      risk_note: risk_note(),
      steerable_basis: decimal(risk.steerable_basis),
      top_n: risk.top_n,
      top_holdings: Enum.map(risk.top_holdings, &risk_holding/1),
      hhi: risk_hhi(risk.hhi),
      asset_class_caps:
        Map.new(risk.asset_class_caps, fn {class, cap} -> {class, decimal(cap)} end),
      asset_class_violations: Enum.map(risk.asset_class_violations, &risk_violation/1),
      metrics: portfolio_metrics(Map.get(risk, :metrics))
    }
  end

  # FR-40 / ADR-0047 §9: the portfolio and view figures, additively on the risk
  # read. The shared basis sits once inside `metrics`, because the lens figures
  # beside it (weights, HHI) have their own `risk_note` and are not measured
  # over the walk; the window rides each metric with `observations` and
  # `required` (§6 as amended, #838). No key here is a verdict (§7, pinned by
  # `metrics_carry_no_verdict_test.exs`).
  defp portfolio_metrics(nil), do: nil

  defp portfolio_metrics(metrics) do
    %{
      as_of: date(metrics.as_of),
      base_currency: metrics.base_currency,
      computation_basis: metrics.computation_basis,
      volatility: by_window(metrics.volatility, &windowed_value/1),
      max_drawdown: by_window(metrics.max_drawdown, &drawdown/1),
      risk_adjusted_return: by_window(metrics.risk_adjusted_return, &risk_adjusted/1),
      correlations: correlations(metrics.correlations)
    }
  end

  defp risk_adjusted(metric) do
    metric
    |> windowed_value()
    |> Map.put(:risk_free_rate, decimal(metric.risk_free_rate))
  end

  defp correlations(matrix) do
    %{
      window: metric_window(matrix.window),
      leading_names: matrix.leading_names,
      security_ids: matrix.security_ids,
      pairs:
        Enum.map(matrix.pairs, fn pair ->
          %{
            security_id_a: pair.security_id_a,
            security_id_b: pair.security_id_b,
            value: decimal(pair.value),
            observations: pair.observations,
            required: pair.required,
            insufficient_data: pair.insufficient_data
          }
        end),
      excluded: matrix.excluded
    }
  end

  defp risk_note do
    "Weights and caps are on a 0-100 percentage scale, the HHI on 0-10000, over the " <>
      "steerable basis (the valued positions, scoped by the active view); a security " <>
      "held across depots is merged into one single-name exposure. A holding below zero " <>
      "(GET /api/v1/holdings/negative) counts with its negative value; a weight and the " <>
      "HHI can then lie outside these ranges."
  end

  defp risk_holding(holding) do
    %{
      security_id: holding.security_id,
      security_name: holding.security_name,
      asset_class: holding.asset_class,
      market_value: decimal(holding.market_value),
      weight: decimal(holding.weight),
      severity: holding.severity
    }
  end

  defp risk_hhi(hhi) do
    %{value: decimal(hhi.value), band: hhi.band}
  end

  defp risk_violation(violation) do
    %{
      asset_class: violation.asset_class,
      current_weight: decimal(violation.current_weight),
      cap: decimal(violation.cap),
      overage: decimal(violation.overage)
    }
  end

  # #724: the realized-gains roll-up. The FX basis (D-1) travels in the
  # payload — computation_basis per the AGENTS.md metric rule.
  def realized_gains(report) do
    %{
      base_currency: report.base_currency,
      limit: report.limit,
      truncated: report.truncated,
      conversion_note: report.conversion_note,
      computation_basis: report.computation_basis,
      excluded: report.excluded,
      # #984 (T1b): the sells no buy was matched to, named (UX-DR25).
      unmatched_sells: %{
        count: report.unmatched_sells.count,
        sells:
          Enum.map(report.unmatched_sells.sells, fn sell ->
            %{
              security_id: sell.security_id,
              security_name: sell.security_name,
              date: date(sell.date),
              quantity: decimal(sell.quantity)
            }
          end)
      },
      # #807: the three figures and the closed round-trips they are derived
      # from — the same converted set the matrix sums, never a wider one.
      summary: %{
        realized_total: decimal(report.summary.realized_total),
        hit_rate: decimal(report.summary.hit_rate),
        average_holding_period_days: report.summary.average_holding_period_days,
        trade_count: report.summary.trade_count
      },
      trades_limit: report.trades_limit,
      trades_truncated: report.trades_truncated,
      trades_total: report.trades_total,
      trades: Enum.map(report.trades, &realized_trade/1),
      annual:
        Enum.map(report.annual, fn year ->
          %{
            year: year.year,
            total: decimal(year.total),
            months:
              Map.new(year.months, fn {month, total} ->
                {Integer.to_string(month), decimal(total)}
              end)
          }
        end)
    }
  end

  defp realized_trade(trade) do
    %{
      security_id: trade.security_id,
      security_name: trade.security_name,
      open_date: date(trade.open_date),
      close_date: date(trade.close_date),
      quantity: decimal(trade.quantity),
      basis: decimal(trade.basis),
      proceeds: decimal(trade.proceeds),
      holding_period_days: trade.holding_period_days,
      currency_code: trade.currency_code,
      realized_pnl_abs: decimal(trade.realized_pnl_abs),
      realized_pnl_pct: decimal(trade.realized_pnl_pct),
      realized_base: decimal(trade.realized_base),
      # #1198 (the ADR-0015 amendment's note of 2026-10-31):
      # computation_basis.realized_base states both paths.
      realized_base_source: reason(trade.realized_base_source),
      # #984: computation_basis.annualized_return states the rule.
      annualized_return: decimal(trade.annualized_return),
      annualized_return_reason: reason(trade.annualized_return_reason)
    }
  end

  # #725: the deposits-and-withdrawals roll-up.
  def external_flows(report) do
    %{
      base_currency: report.base_currency,
      limit: report.limit,
      truncated: report.truncated,
      conversion_note: report.conversion_note,
      computation_basis: report.computation_basis,
      excluded: report.excluded,
      annual:
        Enum.map(report.annual, fn year ->
          %{
            year: year.year,
            deposits_total: decimal(year.deposits_total),
            withdrawals_total: decimal(year.withdrawals_total),
            net_total: decimal(year.net_total),
            months:
              Map.new(year.months, fn {month, series} ->
                {Integer.to_string(month),
                 %{
                   deposits: decimal(series.deposits),
                   withdrawals: decimal(series.withdrawals),
                   net: decimal(series.net)
                 }}
              end)
          }
        end)
    }
  end

  def costs(report) do
    %{
      base_currency: report.base_currency,
      limit: report.limit,
      truncated: report.truncated,
      conversion_note: report.conversion_note,
      computation_basis: report.computation_basis,
      excluded: report.excluded,
      annual:
        Enum.map(report.annual, fn year ->
          %{
            year: year.year,
            fees_total: decimal(year.fees_total),
            taxes_total: decimal(year.taxes_total),
            total: decimal(year.total),
            months:
              Map.new(year.months, fn {month, series} ->
                {Integer.to_string(month),
                 %{
                   fees: decimal(series.fees),
                   taxes: decimal(series.taxes),
                   total: decimal(series.total)
                 }}
              end)
          }
        end)
    }
  end

  def income(%{portfolio_id: portfolio_id} = income),
    do: Map.put(income_figures(income), :portfolio_id, portfolio_id)

  # Over every portfolio (#1611): `limit` counts its years, so the bound of its
  # payments has fields of its own.
  def income(income),
    do:
      income
      |> income_figures()
      |> Map.merge(Map.take(income, [:transactions_limit, :transactions_truncated]))

  defp income_figures(income) do
    %{
      base_currency: income.base_currency,
      conversion_note: income.conversion_note,
      computation_basis: income.computation_basis,
      unconverted_count: income.unconverted_count,
      excluded: income.excluded,
      annual: Enum.map(income.annual, &income_year/1),
      positions: Enum.map(income.positions, &income_position/1),
      limit: income.limit,
      truncated: income.truncated,
      transactions_total: income.transactions_total,
      transactions: Enum.map(income.transactions, &income_transaction/1)
    }
  end

  defp income_year(year) do
    %{
      year: year.year,
      dividends_total: decimal(year.dividends_total),
      interest_total: decimal(year.interest_total),
      total: decimal(year.total),
      excluded_count: year.excluded_count,
      months:
        Map.new(year.months, fn {month, series} ->
          {Integer.to_string(month),
           %{
             dividends: decimal(series.dividends),
             interest: decimal(series.interest),
             total: decimal(series.total)
           }}
        end)
    }
  end

  defp income_position(position) do
    %{
      security_id: position.security_id,
      security_name: position.security_name,
      security_currency: position.security_currency,
      currency: position.currency,
      native_gross: decimal(position.native_gross),
      native_tax: decimal(position.native_tax),
      native_net: decimal(position.native_net),
      gross: decimal(position.gross),
      tax: decimal(position.tax),
      net: decimal(position.net),
      payment_count: position.payment_count,
      last_payment: date(position.last_payment)
    }
  end

  defp income_transaction(transaction) do
    %{
      kind: transaction.kind,
      date: date(transaction.date),
      year: transaction.year,
      security_id: transaction.security_id,
      security_name: transaction.security_name,
      currency: transaction.currency,
      native_gross: decimal(transaction.native_gross),
      native_tax: decimal(transaction.native_tax),
      native_net: decimal(transaction.native_net),
      gross: decimal(transaction.gross),
      tax: decimal(transaction.tax),
      net: decimal(transaction.net),
      converted: transaction.converted
    }
  end

  def performance(result, include_series? \\ false) do
    base = %{
      portfolio_id: result.portfolio_id,
      period: period_field(result.period),
      base_currency: result.base_currency,
      start_date: date(result.start_date),
      end_date: date(result.end_date),
      start_value: decimal(result.start_value),
      end_value: decimal(result.end_value),
      net_external_flows: decimal(result.net_external_flows),
      # S40 P2 (#1604): the period's money result, end_value − start_value −
      # net_external_flows, as the walk's summary answers it; the basis's
      # assumptions say so.
      result: decimal(result.result),
      # #1690 (ADR-0010, amendment of 2026-12-24): the part of it that entered
      # the total less what left it for want of an exchange rate, in no return.
      unrated_value: decimal(result.unrated_value),
      ttwror: decimal(result.ttwror),
      irr: decimal(result.irr),
      # #568 (ADR-0034): invested capital (opening value + net period flows +
      # unrated_value), the wealth multiple (null when net invested is not positive) and the
      # non-annualized period MWR — windows under a year should read `mwr`;
      # `mwr_reason` says why there is none (its amendment of 2026-12-24).
      invested_capital: decimal(result.invested_capital),
      wealth_multiple: decimal(result.wealth_multiple),
      mwr: decimal(result.mwr),
      mwr_reason: reason(result.mwr_reason),
      suspect_dates: Enum.map(result.suspect_dates, &date/1),
      # ADR-0039 C4 (FR-1 property 3): freshness is structural in every
      # payload — as_of is the walk's compute instant (for a durable value,
      # possibly older than the request), stale marks a superseded value
      # served while a fresh one computes. Never dropped: pinned by
      # json_freshness_meta_test.exs (I4).
      as_of: datetime(result.as_of),
      stale: result.stale,
      computation_basis:
        result.computation_basis
        |> computation_basis()
        |> Map.put(:assumptions, result.computation_basis.assumptions),
      # #1055 (ADR-0051 §10): the cash accounts that held money and counted
      # zero on some window day for want of a rate path; [] when none did.
      unvalued_cash_accounts: Enum.map(result.unvalued_cash_accounts, &unvalued_cash_account/1)
    }

    base = put_calendar(base, result)

    if include_series? do
      Map.put(base, :series, Enum.map(result.series, &performance_point/1))
    else
      base
    end
  end

  # ADR-0063 §3: the months and years, where the read was asked for them.
  defp put_calendar(payload, %{calendar: calendar}) do
    Map.put(payload, :calendar, %{
      start_date: date(calendar.start_date),
      end_date: date(calendar.end_date),
      years: Enum.map(calendar.years, &calendar_year/1),
      computation_basis:
        calendar.computation_basis
        |> computation_basis()
        |> Map.merge(Map.take(calendar.computation_basis, ~w(window_rule time_zone assumptions)a))
    })
  end

  defp put_calendar(payload, _result), do: payload

  defp calendar_year(year) do
    %{
      year: year.year,
      return: decimal(year.return),
      result: decimal(year.result),
      months:
        Map.new(year.months, fn {month, figures} ->
          {Integer.to_string(month),
           %{
             return: decimal(figures.return),
             result: decimal(figures.result),
             partial: figures.partial
           }}
        end)
    }
  end

  # The metric's computation basis (AGENTS.md analytics rule): stated in the
  # payload itself, with the window's dates serialized like every other date.
  defp computation_basis(basis) do
    %{
      input_series: basis.input_series,
      window: %{
        start_date: date(basis.window.start_date),
        end_date: date(basis.window.end_date)
      },
      reference: basis.reference,
      gaps: basis.gaps
    }
  end

  # The #563 period terms serialized for JSON: a year as its string, a custom
  # range as "from..to" (the requested bounds; start_date/end_date carry the
  # clamped effective ones). Fixed periods pass through unchanged.
  defp period_field({:year, year}), do: Integer.to_string(year)
  defp period_field({:range, from, to}), do: "#{from}..#{to}"
  defp period_field(period) when is_binary(period), do: period

  @doc """
  The cross-portfolio view performance (#577): the `performance/2` shape keyed
  by `view_id` instead of `portfolio_id`, covering the deduplicated account
  scope the view valuation covers.

  With `view_id` nil it serializes the Everything walk
  (`Performance.for_view(nil)`, #1056) in the same shape, its basis naming
  that scope and its currency.
  """
  def view_performance(result, include_series? \\ false) do
    result
    |> performance(include_series?)
    |> Map.delete(:portfolio_id)
    |> Map.put(:view_id, result.view_id)
    |> everything_basis(result)
  end

  # #1056 (Sprint 19 plan D-7): a performance-family read with no view and
  # no portfolio is the Everything scope, and it answers in the EUR hub,
  # where the screen's Everything scope is computed in the first portfolio's
  # base currency. The payload says so where the agent reads the basis, in
  # the field that describes the input; a view's and a portfolio's basis
  # stay as they were. Nothing here changes a figure.
  defp everything_basis(payload, %{view_id: nil, portfolio_id: nil}) do
    update_in(payload, [:computation_basis, :input_series], fn input_series ->
      input_series <>
        ". Scope: every account in every portfolio, each counted once, with no view, " <>
        "in EUR, converted through the EUR hub; the screen's " <>
        "Everything scope is computed in the first portfolio's base currency, so " <>
        "the two differ when that is not EUR"
    end)
  end

  defp everything_basis(payload, _scoped), do: payload

  @doc """
  What was bought and sold per month (ADR-0063 §2): amounts as strings, counts
  as numbers, a month as `YYYY-MM`.
  """
  def trading_activity(activity) do
    everything_basis(
      %{
        portfolio_id: activity.portfolio_id,
        view_id: activity.view_id,
        period: period_field(activity.period),
        base_currency: activity.base_currency,
        start_date: date(activity.start_date),
        end_date: date(activity.end_date),
        months:
          Enum.map(activity.months, fn month ->
            month
            |> trading_figures()
            |> Map.merge(%{
              month: Calendar.strftime(month.month, "%Y-%m"),
              partial: month.partial
            })
          end),
        totals: trading_figures(activity.totals),
        excluded: activity.excluded,
        suspect_dates: Enum.map(activity.suspect_dates, &date/1),
        computation_basis:
          activity.computation_basis
          |> computation_basis()
          |> Map.merge(
            Map.take(activity.computation_basis, ~w(window_rule time_zone assumptions)a)
          )
      },
      activity
    )
  end

  defp trading_figures(figures) do
    amounts = Map.new(~w(buys sells fees taxes)a, &{&1, decimal(Map.fetch!(figures, &1))})

    figures
    |> Map.take(~w(buy_count sell_count deliveries_in deliveries_out excluded_count)a)
    |> Map.merge(amounts)
  end

  @doc """
  The benchmark comparison (ADR-0046 §4, #572): both comparisons with every
  financial value a string, the requested and the covered window, the flows
  excluded from the replay, and the computation basis with the frictionless
  assumption stated in the payload. The bought-once series rides along only
  on request, like the performance series. `costs_paid` (ADR-0046, amended
  2026-11-04) carries the fees and taxes the real portfolio booked in the
  requested window and scope, with its own basis.
  """
  def benchmark_comparison(result, include_series? \\ false) do
    bought_once = %{
      benchmark_return: decimal(result.bought_once.benchmark_return),
      portfolio_ttwror: decimal(result.bought_once.portfolio_ttwror)
    }

    bought_once =
      if include_series? do
        Map.put(
          bought_once,
          :series,
          Enum.map(
            result.bought_once.series,
            &%{date: date(&1.date), cumulative_return: decimal(&1.cumulative_return)}
          )
        )
      else
        bought_once
      end

    %{
      portfolio_id: result.portfolio_id,
      period: period_field(result.period),
      base_currency: result.base_currency,
      benchmark: benchmark_reference(result.benchmark),
      requested_window: benchmark_window(result.requested_window),
      window: benchmark_window(result.window),
      excluded_flows:
        Enum.map(result.excluded_flows, &%{date: date(&1.date), flow: decimal(&1.flow)}),
      bought_once: bought_once,
      savings_plan: Map.new(result.savings_plan, &savings_plan_figure/1),
      as_of: datetime(result.as_of),
      stale: result.stale,
      unvalued_cash_accounts: Enum.map(result.unvalued_cash_accounts, &unvalued_cash_account/1),
      costs_paid: costs_paid(result.costs_paid),
      computation_basis: benchmark_basis(result.computation_basis)
    }
  end

  defp savings_plan_figure({key, value})
       when key in [:portfolio_mwr_reason, :benchmark_mwr_reason],
       do: {key, reason(value)}

  defp savings_plan_figure({key, value}), do: {key, decimal(value)}

  # ADR-0046, amended 2026-11-04: the fees and taxes booked in the
  # comparison's requested window and scope, the same for every benchmark of
  # one request; the two sums as Decimal strings, the window as ISO dates.
  defp costs_paid(costs) do
    %{
      fees: decimal(costs.fees),
      taxes: decimal(costs.taxes),
      window: benchmark_window(costs.window),
      excluded: costs.excluded,
      computation_basis: Map.update!(costs.computation_basis, :window, &benchmark_window/1)
    }
  end

  @doc """
  What a sale missed (I18 modes 1 and 2; the Sprint 25 plan's D-3): the
  rows of `SaleHindsight.report/1` with every financial value a Decimal
  string, every date ISO 8601, each status and reason a string, and the
  computation basis in the payload. The benchmark is named as the benchmark
  comparison names it, or null when none was asked for.
  """
  def sale_hindsight(report) do
    %{
      as_of: date(report.today),
      spans: SaleHindsight.span_labels(),
      benchmark: hindsight_benchmark(report.benchmark),
      # Sprint 26 closing act, A2: the include applied, echoed as benchmark
      # is, so a block that did not come (a misspelled key) is never silent.
      include: Enum.map(report.include, &Atom.to_string/1),
      rows: Enum.map(report.rows, &hindsight_row/1),
      limit: report.limit,
      truncated: report.truncated,
      computation_basis: report.computation_basis
    }
  end

  defp hindsight_benchmark(nil), do: nil

  defp hindsight_benchmark({:rate, rate}),
    do: benchmark_reference(%{kind: :rate, annual_rate: rate})

  defp hindsight_benchmark({:security, security}) do
    benchmark_reference(%{
      kind: :security,
      security_id: security.id,
      name: security.name,
      currency_code: security.currency_code
    })
  end

  defp hindsight_row(row) do
    %{
      sale_id: row.sale_id,
      portfolio_id: row.portfolio_id,
      securities_account_id: row.securities_account_id,
      date: date(row.date),
      security: %{
        id: row.security.id,
        name: row.security.name,
        currency_code: row.security.currency_code
      },
      quantity: decimal(row.quantity),
      price: decimal(row.price),
      currency_code: row.currency_code,
      start: window_end(row.start),
      start_reason: reason(row.start_reason),
      spans: Enum.map(row.spans, &hindsight_span/1)
    }
    |> put_reinvestment(row)
  end

  # --- Sprint 26 R2 begin ---
  # What a switch cost (I18 mode 3; ADR-0057 §4), only when asked for with
  # include=reinvestment: the block's amounts in its currency_code (the
  # sale's cash account's), each span's figures in EUR, all Decimal strings.
  defp put_reinvestment(json, %{reinvestment: block}),
    do: Map.put(json, :reinvestment, reinvestment(block))

  defp put_reinvestment(json, _row), do: json

  defp reinvestment(block) do
    %{
      status: Atom.to_string(block.status),
      reason: reason(block.reason),
      cash_account_id: block.cash_account_id,
      currency_code: block.currency_code,
      proceeds: decimal(block.proceeds),
      buys: Enum.map(block.buys, &reinvestment_buy/1),
      days_to_first_buy: block.days_to_first_buy,
      share_of_proceeds_matched: decimal(block.share_of_proceeds_matched),
      unallocated: decimal(block.unallocated),
      spans: Enum.map(block.spans, &reinvestment_span/1)
    }
  end

  defp reinvestment_buy(buy) do
    %{
      buy_id: buy.buy_id,
      date: date(buy.date),
      security: %{
        id: buy.security.id,
        name: buy.security.name,
        currency_code: buy.security.currency_code
      },
      quantity: decimal(buy.quantity),
      cash_debit: decimal(buy.cash_debit),
      amount_taken: decimal(buy.amount_taken),
      share_of_buy: decimal(buy.share_of_buy)
    }
  end

  defp reinvestment_span(span) do
    %{
      span: span.span,
      end_on: date(span.end_on),
      status: Atom.to_string(span.status),
      side: reason(span.side),
      reason: reason(span.reason),
      kept: decimal(span.kept),
      switched: decimal(span.switched),
      difference: decimal(span.difference),
      fees_inside: decimal(span.fees_inside),
      taxes_apart: decimal(span.taxes_apart),
      income_apart: decimal(span.income_apart)
    }
  end

  # --- Sprint 26 R2 end ---

  defp hindsight_span(span) do
    %{
      span: span.span,
      end_on: date(span.end_on),
      days: span.days,
      status: Atom.to_string(span.status),
      reason: reason(span.reason),
      security: hindsight_side(span.security),
      benchmark: hindsight_side(span.benchmark),
      difference: decimal(span.difference)
    }
  end

  defp hindsight_side(nil), do: nil

  defp hindsight_side(side) do
    %{return: decimal(side.return), start: window_end(side.start), end: window_end(side.end)}
  end

  # One end of a WindowReturn window: the date asked for, the close's own
  # date, the close (split-adjusted) and as stored, its source, and the EUR
  # rate and value.
  defp window_end(nil), do: nil

  defp window_end(point) do
    %{
      stands_for: date(point.stands_for),
      date: date(point.date),
      close: decimal(point.close),
      stored_close: decimal(point.stored_close),
      source: point.source,
      fx_rate: decimal(point.fx_rate),
      eur_value: decimal(point.eur_value)
    }
  end

  @doc """
  The view twin of `benchmark_comparison/2`: keyed by `view_id`. With
  `view_id` nil, the Everything comparison (#1056), its basis naming that
  scope and its currency.
  """
  def view_benchmark_comparison(result, include_series? \\ false) do
    result
    |> benchmark_comparison(include_series?)
    |> Map.delete(:portfolio_id)
    |> Map.put(:view_id, result.view_id)
    |> everything_basis(result)
  end

  defp benchmark_reference(%{kind: :rate, annual_rate: rate}),
    do: %{kind: "rate", annual_rate: decimal(rate)}

  defp benchmark_reference(%{kind: :security} = benchmark) do
    %{
      kind: "security",
      security_id: benchmark.security_id,
      name: benchmark.name,
      currency_code: benchmark.currency_code
    }
  end

  # The covered window also names the day the benchmark is rebased to; the
  # requested window has none.
  defp benchmark_window(%{start_date: start_date, end_date: end_date} = window) do
    base = %{start_date: date(start_date), end_date: date(end_date)}

    case Map.fetch(window, :rebase_day) do
      {:ok, rebase_day} -> Map.put(base, :rebase_day, date(rebase_day))
      :error -> base
    end
  end

  defp benchmark_basis(basis) do
    %{
      input_series: basis.input_series,
      window: benchmark_window(basis.window),
      reference: basis.reference,
      gaps: basis.gaps,
      assumptions: basis.assumptions,
      frictionless: basis.frictionless,
      # ADR-0046's amendment of 2026-11-07: flagged, held or unheld; null
      # for a fixed rate.
      benchmark_security: benchmark_standing(Map.get(basis, :benchmark_security))
    }
  end

  defp benchmark_standing(nil), do: nil

  defp benchmark_standing(standing) when standing in [:flagged, :held, :unheld],
    do: Atom.to_string(standing)

  @doc """
  The contribution analysis (FR-41, ADR-0051 §11): which position made how
  much of a period's money result, in both scopes. `portfolio_id` and
  `view_id` name the scope (the view form's `portfolio_id` is null); every
  financial value is a Decimal string and every date ISO. Positions keep the
  engine's order, largest contribution first, and carry no rank or label.
  An empty window keeps the performance read's emptiness: `start_date` null,
  no positions, and "0" lines and totals. `unvalued_cash_accounts` names the
  cash accounts that counted zero in the window, as the performance read of
  the same window does (#1055). The computation basis has the performance
  read's shape plus ADR-0046's `assumptions`; with both ids null, the
  Everything read (#1056), it names that scope and its currency.
  """
  def contribution(result) do
    result
    |> contribution_payload()
    |> everything_basis(result)
  end

  defp contribution_payload(result) do
    %{
      portfolio_id: result.portfolio_id,
      view_id: result.view_id,
      period: period_field(result.period),
      base_currency: result.base_currency,
      start_date: date(result.start_date),
      end_date: date(result.end_date),
      positions: Enum.map(result.positions, &contribution_position/1),
      remainder: %{
        interest: decimal(result.remainder.interest),
        standalone_fees_and_taxes: decimal(result.remainder.standalone_fees_and_taxes),
        cash_currency_effect: decimal(result.remainder.cash_currency_effect),
        unrated_value: decimal(result.remainder.unrated_value)
      },
      totals: %{
        result: decimal(result.totals.result),
        positions: decimal(result.totals.positions),
        remainder: decimal(result.totals.remainder)
      },
      unvalued_cash_accounts: Enum.map(result.unvalued_cash_accounts, &unvalued_cash_account/1),
      as_of: datetime(result.as_of),
      stale: result.stale,
      computation_basis:
        result.computation_basis
        |> computation_basis()
        |> Map.put(:assumptions, result.computation_basis.assumptions)
    }
  end

  defp contribution_position(position) do
    %{
      security_id: position.security_id,
      name: position.name,
      isin: position.isin,
      start_value: decimal(position.start_value),
      end_value: decimal(position.end_value),
      net_flows: decimal(position.net_flows),
      income: decimal(position.income),
      costs: decimal(position.costs),
      contribution: decimal(position.contribution),
      held_at_start: position.held_at_start,
      held_at_end: position.held_at_end,
      unvalued_days: position.unvalued_days,
      unvalued_reason: reason(position.unvalued_reason)
    }
  end

  @doc """
  The stacked value chart's bands (I23, FR-53,
  `Portfolixir.Portfolios.Performance.Bands`): every financial value a
  string, `dates` ISO, each band's `values` aligned with `dates`, and the
  computation basis with its level, classification, merge rule and category
  change in the payload. With both ids null, the Everything read, the basis
  names that scope and its currency.
  """
  def bands(result) do
    %{
      portfolio_id: result.portfolio_id,
      view_id: result.view_id,
      period: period_field(result.period),
      base_currency: result.base_currency,
      start_date: date(result.start_date),
      end_date: date(result.end_date),
      level: Atom.to_string(result.level),
      sort: Atom.to_string(result.sort),
      scale: Atom.to_string(result.scale),
      classification: bands_classification(result.classification),
      category_id: bands_filter(result.category_id),
      category: result.category,
      dates: Enum.map(result.dates, &date/1),
      bands: bands_of(result),
      parent: parent_line(result.parent),
      as_of: datetime(result.as_of),
      stale: result.stale,
      computation_basis:
        result.computation_basis
        |> computation_basis()
        |> Map.merge(
          Map.take(result.computation_basis, [
            :filter,
            :level,
            :classification,
            :merge_rule,
            :category_change,
            :assumptions,
            # FR-57, scale=ttwror: in place of the merge rule.
            :flows,
            :start_rule,
            :selection_rule
          ])
        )
    }
    |> bands_scope_basis(result)
  end

  # The view forms of the bands read answer in the currency asked for
  # (`base_currency=`, default EUR; the closing act's money lens, M1), so
  # their basis names it rather than the family's fixed EUR sentence.
  defp bands_scope_basis(payload, %{portfolio_id: nil} = result) do
    scope =
      if result.view_id == nil,
        do: "every account in every portfolio, each counted once, with no view",
        else: "the view's accounts across all portfolios, each counted once"

    update_in(payload, [:computation_basis, :input_series], fn input_series ->
      input_series <>
        ". Scope: #{scope}, in #{result.base_currency}, converted through the EUR hub; " <>
        "base_currency= names the currency (a supported code, default EUR), and the " <>
        "screen asks for its page's base currency, so both answer the same figures " <>
        "when asked alike"
    end)
  end

  defp bands_scope_basis(payload, _portfolio), do: payload

  defp bands_classification(nil), do: nil

  defp bands_classification(classification),
    do: %{classification | chosen_by: Atom.to_string(classification.chosen_by)}

  # The filter echoed as the parameter names it (FR-56).
  defp bands_filter(:unclassified), do: "unclassified"
  defp bands_filter(id), do: id

  defp bands_of(%{scale: :ttwror, bands: lines}), do: Enum.map(lines, &line/1)
  defp bands_of(%{bands: bands}), do: Enum.map(bands, &band/1)

  defp parent_line(nil), do: nil
  defp parent_line(parent), do: line(parent)

  # One band's own TTWROR (FR-57): its returns aligned with dates, null
  # before its first point and after it holds nothing.
  defp line(line) do
    %{
      key: line.key,
      kind: Atom.to_string(line.kind),
      id: line.id,
      name: line.name,
      color: line.color,
      tree_index: line.tree_index,
      start_value: decimal(line.start_value),
      end_value: decimal(line.end_value),
      net_flows: decimal(line.net_flows),
      ttwror: decimal(line.ttwror),
      returns: Enum.map(line.returns, &decimal/1)
    }
  end

  defp band(band) do
    %{
      key: band.key,
      kind: Atom.to_string(band.kind),
      id: band.id,
      name: band.name,
      color: band.color,
      tree_index: band.tree_index,
      values: Enum.map(band.values, &decimal/1),
      start_value: decimal(band.start_value),
      end_value: decimal(band.end_value),
      net_flows: decimal(band.net_flows),
      share: decimal(band.share),
      change: decimal(band.change),
      members:
        Enum.map(band.members, fn member ->
          %{key: member.key, kind: Atom.to_string(member.kind), id: member.id, name: member.name}
        end)
    }
  end

  # One cash account the walk counted zero on some window day (#1055): its
  # native balance a Decimal string in its own currency, never converted; the
  # first rate's date ISO, or null when it did not arrive inside the window.
  defp unvalued_cash_account(account) do
    %{
      cash_account_id: account.cash_account_id,
      name: account.name,
      currency_code: account.currency_code,
      balance: decimal(account.balance),
      unvalued_days: account.unvalued_days,
      unvalued_reason: reason(account.unvalued_reason),
      unvalued_through_end: account.unvalued_through_end,
      first_rate_date: date(account.first_rate_date)
    }
  end

  defp performance_point(point) do
    %{
      date: date(point.date),
      value: decimal(point.value),
      flow: decimal(point.flow),
      cumulative_ttwror: decimal(point.cumulative_ttwror)
    }
  end

  def classification_tree(%{classification: classification} = tree) do
    classification
    |> classification()
    |> Map.merge(%{
      categories: Enum.map(tree.categories, &category/1),
      assignments: Enum.map(tree.assignments, &assignment/1)
    })
  end

  # The same tree with a number in place of each assignment row: a category's
  # own, not its children's.
  def classification_tree_counts(%{classification: classification} = tree) do
    counts = Enum.frequencies_by(tree.assignments, & &1.category_id)

    classification
    |> classification()
    |> Map.merge(%{
      categories:
        Enum.map(
          tree.categories,
          &Map.put(category(&1), :assignment_count, Map.get(counts, &1.id, 0))
        ),
      assignment_count: length(tree.assignments)
    })
  end

  def classification(%Classification{} = classification) do
    %{
      id: classification.id,
      name: classification.name,
      key: classification.key,
      built_in: classification.built_in,
      position: classification.position,
      description: classification.description
    }
  end

  def category(%Category{} = category) do
    %{
      id: category.id,
      classification_id: category.classification_id,
      parent_id: category.parent_id,
      name: category.name,
      key: category.key,
      color: category.color,
      description: category.description,
      position: category.position
    }
  end

  def assignment(%Assignment{} = assignment) do
    %{
      security_id: assignment.security_id,
      classification_id: assignment.classification_id,
      category_id: assignment.category_id
    }
  end

  def assignment(%{security_id: security_id, category_id: category_id}) do
    %{security_id: security_id, category_id: category_id}
  end

  def exchange_rate(%ExchangeRate{} = rate) do
    %{
      base_currency: rate.base_currency,
      quote_currency: rate.quote_currency,
      date: date(rate.date),
      rate: decimal(rate.rate),
      source: rate.source
    }
  end

  @doc "What is stored of one used currency's rates (`Portfolixir.Fx.Coverage`)."
  def rate_coverage(row) do
    %{
      currency: row.currency,
      first_date: date(row.first_date),
      newest_date: date(row.newest_date),
      newest_rate: decimal(row.newest_rate),
      first_booking_date: date(row.first_booking_date),
      gap: row.gap
    }
  end

  def fx_sync_result(%{provider: provider, status: status, upserted: upserted} = result) do
    %{
      provider: Atom.to_string(provider),
      status: Atom.to_string(status),
      upserted: upserted,
      # `latest` = the daily feed; `history` = the one-shot backfill of the
      # provider's historical series (issue #737).
      scope: result |> Map.get(:scope, :latest) |> Atom.to_string(),
      # #1196: the settlement legs a history run derived once its rates were
      # stored; null for the daily sync, which derives none.
      settlement_legs: fx_settlement_legs(Map.get(result, :settlement_legs))
    }
  end

  defp fx_settlement_legs(nil), do: nil

  defp fx_settlement_legs(%{status: status} = legs) do
    %{
      status: Atom.to_string(status),
      derived: legs.derived,
      skipped_no_rate: legs.skipped_no_rate,
      skipped_changed: legs.skipped_changed,
      # #1311: a zero amount (a free allotment), apart from a missing rate.
      skipped_zero_amount: Map.get(legs, :skipped_zero_amount),
      stopped_at_transaction_id: Map.get(legs, :stopped_at_transaction_id)
    }
  end

  def journal_entry(%JournalEntry{} = entry) do
    %{
      id: entry.id,
      actor_type: to_string(entry.actor_type),
      actor_label: entry.actor_label,
      operation: to_string(entry.operation),
      resource_type: entry.resource_type,
      resource_id: entry.resource_id,
      before: entry.before,
      after: entry.after,
      omitted: journal_omitted(entry),
      scenario_id: entry.scenario_id,
      inserted_at: datetime(entry.inserted_at)
    }
  end

  defp journal_omitted(%JournalEntry{omitted: nil}), do: nil

  defp journal_omitted(%JournalEntry{omitted: omitted} = entry) do
    %{
      before_bytes: omitted.before_bytes,
      after_bytes: omitted.after_bytes,
      since: if(omitted.fits_alone, do: SinceParam.starting_at(entry.inserted_at, entry.id))
    }
  end

  @doc """
  Serializes a bucket. `dimension` is `"tag"` (free overlapping tag) or
  `"scope"` (the exclusive dimension: at most one per account, ADR-0024) and
  is fixed at creation. The internal seed marker (`source_portfolio_id`) is
  deliberately not exposed.
  """
  def bucket(%Bucket{} = bucket) do
    %{
      id: bucket.id,
      name: bucket.name,
      color: bucket.color,
      dimension: bucket.dimension,
      inserted_at: timestamp(bucket.inserted_at),
      updated_at: timestamp(bucket.updated_at)
    }
  end

  @doc """
  Serializes a view with its resolved include/exclude bucket-id sets. `include`
  is the literal string `"all"` when the view includes every bucket
  (`include_all`), otherwise the list of included bucket ids; `exclude` is the
  list of excluded bucket ids (exclude wins).
  """
  def view(%View{} = view, %{include: include, exclude: exclude}) do
    %{
      id: view.id,
      name: view.name,
      include_all: view.include_all,
      include: view_include(include),
      exclude: exclude,
      inserted_at: timestamp(view.inserted_at),
      updated_at: timestamp(view.updated_at)
    }
  end

  defp view_include(:all), do: "all"
  defp view_include(ids) when is_list(ids), do: ids

  @doc "The active `view` scope echoed into a scoped analytics response (FR-13)."
  def active_view(%View{} = view), do: %{id: view.id, name: view.name}

  # -- tax (ADR-0031) --------------------------------------------------------

  @doc "Year-scoped statutory parameters; rates are fractions, as strings."
  def tax_parameters(%TaxParameters{} = parameters) do
    %{
      id: parameters.id,
      jurisdiction: parameters.jurisdiction,
      tax_year: parameters.tax_year,
      capital_gains_tax_rate: decimal(parameters.capital_gains_tax_rate),
      solidarity_surcharge_rate: decimal(parameters.solidarity_surcharge_rate),
      saver_allowance_single: decimal(parameters.saver_allowance_single),
      saver_allowance_joint: decimal(parameters.saver_allowance_joint),
      church_tax_rates: Enum.map(parameters.church_tax_rates, &decimal/1),
      built_in: parameters.built_in
    }
  end

  @doc "An effective-dated taxpayer profile."
  def tax_profile(%TaxProfile{} = profile) do
    %{
      id: profile.id,
      holder: profile.holder,
      valid_from: date(profile.valid_from),
      jurisdiction: profile.jurisdiction,
      church_tax_liable: profile.church_tax_liable,
      church_tax_rate: decimal(profile.church_tax_rate),
      assessment_type: profile.assessment_type,
      note: profile.note
    }
  end

  @doc "A configured Freistellungsauftrag — the instructed amount."
  def allowance_order(%AllowanceOrder{} = order) do
    %{
      id: order.id,
      holder: order.holder,
      institution: order.institution,
      tax_year: order.tax_year,
      amount_granted: decimal(order.amount_granted),
      note: order.note,
      author: tax_author(order.author),
      corrected_by: tax_author(order.corrected_by)
    }
  end

  # K12 (T-16): who recorded a tax row and who corrected it last, "operator"
  # (the Tax page) or "agent" (an API or MCP token); null for a row stored
  # before authors existed that the journal could not trace, and for
  # `corrected_by` until a correction.
  defp tax_author(nil), do: nil
  defp tax_author(author) when is_atom(author), do: Atom.to_string(author)

  @doc """
  A recorded tax statement plus the two derived figures and the advisory
  findings (ADR-0031 §4/§5).

  `allowance_remaining` and `tax_free_trim_budget` are derived at read time and
  always travel with the `as_of` they rest on and a `stale` flag — the
  allowance is consumed chronologically by dividends and interest, so the
  number decays without any action by the maintainer. The recorded pots are
  transcriptions, never derived from holdings.
  """
  def tax_statement_snapshot(%StatementSnapshot{} = snapshot, opts \\ []) do
    findings = Keyword.get(opts, :findings, [])
    today = Keyword.get(opts, :today, Clock.today())

    snapshot
    |> Map.take(StatementSnapshot.money_fields())
    |> Map.new(fn {field, value} -> {field, decimal(value)} end)
    |> Map.merge(%{
      id: snapshot.id,
      institution: snapshot.institution,
      holder: snapshot.holder,
      tax_year: snapshot.tax_year,
      as_of: date(snapshot.as_of),
      source: snapshot.source,
      author: tax_author(snapshot.author),
      corrected_by: tax_author(snapshot.corrected_by),
      church_tax_rate: decimal(snapshot.church_tax_rate),
      note: snapshot.note,
      allowance_remaining: decimal(TaxBudget.allowance_remaining(snapshot)),
      tax_free_trim_budget: decimal(TaxBudget.tax_free_trim_budget(snapshot)),
      expected_capital_gains_tax: decimal(TaxConsistency.expected_capital_gains_tax(snapshot)),
      stale: TaxBudget.stale?(snapshot, today),
      staleness: tax_staleness(Keyword.get(opts, :staleness)),
      findings: Enum.map(findings, &tax_finding/1)
    })
  end

  @doc """
  The activity-aware staleness assessment (issue #667), passed in by the
  caller (it needs a ledger count — serializers never query). States its own
  computation basis: the counted kinds, the window and the age threshold.
  """
  def tax_staleness(nil), do: nil

  def tax_staleness(staleness) do
    %{
      as_of: date(staleness.as_of),
      today: date(staleness.today),
      age_days: staleness.age_days,
      age_threshold_days: staleness.age_threshold_days,
      age_warning: staleness.age_warning,
      activity_kinds: staleness.activity_kinds,
      activity_since_count: staleness.activity_since_count,
      activity_warning: staleness.activity_warning,
      warning: staleness.warning,
      basis: staleness.basis
    }
  end

  @doc """
  One advisory consistency finding: which two numbers disagree, and by how
  much. Never a proposed correction — the recorded statement stays the
  authority.
  """
  def tax_finding(%TaxFinding{} = finding) do
    %{
      code: Atom.to_string(finding.code),
      severity: Atom.to_string(finding.severity),
      field: Atom.to_string(finding.field),
      recorded: decimal(finding.recorded),
      expected: decimal(finding.expected),
      gap: decimal(finding.gap)
    }
  end

  @doc """
  The per-holder roll-up (ADR-0031 §5). Always states which institutions it
  covers, which of them rest on a statement the agent recorded or corrected
  last (`agent_institutions`, K12), and whether it is complete: a configured allowance order with no
  snapshot for the year makes the sum a partial picture, and it says so rather
  than presenting a confident total. `computation_basis` states what the budget
  adds up and the reading of the law it rests on.
  """
  def tax_trim_budget(summary, opts \\ []) do
    %{
      holder: summary.holder,
      tax_year: summary.tax_year,
      institutions: summary.institutions,
      agent_institutions: summary.agent_institutions,
      as_of: date(summary.as_of),
      loss_pot_equities: decimal(summary.loss_pot_equities),
      loss_pot_other: decimal(summary.loss_pot_other),
      allowance_granted: decimal(summary.allowance_granted),
      allowance_used: decimal(summary.allowance_used),
      allowance_remaining: decimal(summary.allowance_remaining),
      tax_free_trim_budget: decimal(summary.tax_free_trim_budget),
      allowance_ceiling: decimal(summary.allowance_ceiling),
      complete: summary.complete?,
      missing_institutions: summary.missing_institutions,
      staleness: tax_staleness(Keyword.get(opts, :staleness)),
      computation_basis: TaxBudget.computation_basis()
    }
  end

  @doc """
  A changeset's errors as text per field. Total (H30): only the placeholders
  a message carries are filled, each from its option rendered as text, so an
  option no text can show (a cast error's type, a tuple) never raises; a
  placeholder without its option stays as written.
  """
  def errors(%Changeset{} = changeset) do
    Changeset.traverse_errors(changeset, fn {message, opts} ->
      Regex.replace(~r/%{(\w+)}/, message, fn whole, key ->
        case Enum.find(opts, fn {opt, _value} -> Atom.to_string(opt) == key end) do
          {_opt, value} -> error_value(value)
          nil -> whole
        end
      end)
    end)
  end

  defp error_value(value) when is_binary(value), do: value
  defp error_value(values) when is_list(values), do: Enum.map_join(values, ", ", &error_value/1)

  defp error_value(value) do
    if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
  end

  @doc """
  One security event (ADR-0048 §6). The closed sets travel as strings; there
  is no financial decimal on this object at all — an event carries no money.
  """
  def security_event(%SecurityEvent{} = event) do
    %{
      id: event.id,
      security_id: event.security_id,
      kind: to_string(event.kind),
      date: date(event.date),
      date_end: date(event.date_end),
      timing: to_string(event.timing),
      confirmed: event.confirmed,
      source_url: event.source_url,
      source_quality: to_string(event.source_quality),
      checked_at: date(event.checked_at),
      days_since_checked: event.days_since_checked,
      note: event.note,
      machine_generated: event.machine_generated,
      # ADR-0048's amendment of 2026-11-12: a halving's block height, null on
      # every other kind.
      chain_height: event.chain_height,
      inserted_at: timestamp(event.inserted_at),
      updated_at: timestamp(event.updated_at)
    }
  end

  @doc """
  The per-security derived metrics payload (FR-39, ADR-0047 §3, §6).

  The shared parts of the basis — input series, reference, gaps, assumptions —
  sit once; the part that varies, the window, rides each metric beside its
  observation count. Every financial decimal is a string.

  No key here is a signal, a recommendation, a rating, a score or an action:
  level (a) reports what was recorded and the rule that would read a
  cross-over is FR-43, gated at B3.6. The boundary is pinned mechanically by
  `test/invariants/metrics_carry_no_verdict_test.exs` (identity I6).
  """
  def security_metrics(payload) do
    %{
      security_id: payload.security_id,
      security_name: payload.security_name,
      currency_code: payload.currency_code,
      as_of: date(payload.as_of),
      latest_close: close_point(payload.latest_close),
      computation_basis: payload.computation_basis,
      metrics: %{
        sma_50: moving_average(payload.metrics.sma_50),
        sma_200: moving_average(payload.metrics.sma_200),
        volatility: by_window(payload.metrics.volatility, &windowed_value/1),
        max_drawdown: by_window(payload.metrics.max_drawdown, &drawdown/1),
        momentum: by_window(payload.metrics.momentum, &windowed_value/1),
        distance_to_extremes: extremes(payload.metrics.distance_to_extremes)
      }
    }
  end

  defp by_window(metrics, renderer),
    do: Map.new(metrics, fn {label, m} -> {label, renderer.(m)} end)

  defp moving_average(metric) do
    metric
    |> windowed_value()
    |> Map.put(:distance_pct, decimal(metric.distance_pct))
  end

  defp windowed_value(metric) do
    %{
      value: decimal(metric.value),
      window: metric_window(metric.window),
      observations: metric.observations,
      required: metric.required,
      insufficient_data: metric.insufficient_data
    }
  end

  defp drawdown(metric) do
    metric
    |> windowed_value()
    |> Map.merge(%{
      peak_date: date(metric.peak_date),
      trough_date: date(metric.trough_date),
      recovery_date: date(metric.recovery_date)
    })
  end

  defp extremes(metric) do
    %{
      high: close_point(metric.high),
      low: close_point(metric.low),
      distance_to_high_pct: decimal(metric.distance_to_high_pct),
      distance_to_low_pct: decimal(metric.distance_to_low_pct),
      window: metric_window(metric.window),
      observations: metric.observations,
      required: metric.required,
      insufficient_data: metric.insufficient_data
    }
  end

  defp metric_window(nil), do: nil

  defp metric_window(%{start_date: start_date, end_date: end_date}),
    do: %{start_date: date(start_date), end_date: date(end_date)}

  defp close_point(nil), do: nil
  defp close_point(%{date: date, close: close}), do: %{date: date(date), close: decimal(close)}

  # --- S29 H6 begin ---
  @doc """
  The halving cycles read (FR-58, ADR-0060 §11) as the API answers it: the
  context's payload (`Portfolixir.Catalog.SecurityCycles.for_security/2`)
  with every Decimal a string, every date and time ISO 8601 and every enum
  its name (`plain/1`). The keys are the context's, so the read and the
  payload a test recomputes are one shape; the verdict walk
  (`metrics_carry_no_verdict_test.exs`) reads this rendering.
  """
  def security_cycles(payload), do: plain(payload)

  @doc "One chain's entry of `Portfolixir.Chains` (ADR-0059 §8, §11), rendered by `plain/1`."
  def chain(entry), do: plain(entry)

  @doc """
  A payload made of maps, lists and scalars, rendered for the API: a Decimal
  as `decimal/1` spells it, a `Date`, `DateTime` or `NaiveDateTime` ISO
  8601, an atom other than `nil`, `true` and `false` its name; keys stay as
  they are.
  """
  def plain(%Decimal{} = value), do: decimal(value)
  def plain(%Date{} = value), do: date(value)
  def plain(%DateTime{} = value), do: datetime(value)
  def plain(%NaiveDateTime{} = value), do: timestamp(value)
  def plain(value) when is_boolean(value) or is_nil(value), do: value
  def plain(value) when is_atom(value), do: Atom.to_string(value)
  def plain(value) when is_list(value), do: Enum.map(value, &plain/1)

  def plain(%{} = value) when not is_struct(value),
    do: Map.new(value, fn {key, inner} -> {key, plain(inner)} end)

  def plain(value) when is_binary(value) or is_number(value), do: value
  # --- S29 H6 end ---

  def decimal(nil), do: nil

  def decimal(%Decimal{} = decimal) do
    decimal
    |> Decimal.normalize()
    |> Decimal.to_string(:normal)
  end

  def decimal(value), do: to_string(value)

  def date(nil), do: nil
  def date(%Date{} = date), do: Date.to_iso8601(date)

  def timestamp(nil), do: nil
  def timestamp(%NaiveDateTime{} = timestamp), do: NaiveDateTime.to_iso8601(timestamp)

  def datetime(nil), do: nil
  def datetime(%DateTime{} = datetime), do: DateTime.to_iso8601(datetime)

  defp provider(nil), do: nil
  defp provider(provider) when is_atom(provider), do: Atom.to_string(provider)
  defp provider(provider), do: to_string(provider)

  defp market(market) do
    %{
      symbol: market.symbol,
      currency_code: market.currency_code,
      exchange_code: market.exchange_code,
      exchange_name: market.exchange_name,
      url: market.url
    }
  end
end
