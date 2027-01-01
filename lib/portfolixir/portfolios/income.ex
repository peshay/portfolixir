defmodule Portfolixir.Portfolios.Income do
  @moduledoc """
  Read-time income report, for one portfolio (`for_portfolio/2`) or over every
  portfolio (`report/1`): the dividends and interest already booked in the
  ledger, seen retrospectively (issue #331).

  This is a pure aggregation of existing `dividend` and `interest` transactions
  — no external data, no forecast (the dividend calendar is issue #320). It
  reports three views from one read:

    * an **annual matrix** (`year → month → {dividends, interest}`) with a
      yearly total per series, so the page can render a year × month grid;
    * a **per-position** table (security, gross, withheld tax, net, number of
      payments, last payment), so a maintainer sees which holding paid what;
      an interest booking that names a security (a bond's coupon) is that
      security's row, and the interest naming none shares the row without a
      security (ADR-0051's amendment of 2026-10-09, #928);
    * the **per-transaction** detail, so a year can be drilled into.

  A payment counts from its date: one dated after today is in none of the
  three until its day (`Portfolixir.Ledger.counts_as_of/2`; ADR-0004,
  amendment of 2026-12-24).

  ## Gross / withheld tax / net

  Portfolio Performance books a `dividend` with the **net** cash credited to the
  account in `gross_amount` and the withheld tax in the transaction's `taxes`
  field (the dividend's TAX units, see the import parsers). The income report
  therefore reads `net = gross_amount`, `withheld tax = taxes`, and
  `gross = net + withheld tax`. An `interest` booking, a bond's coupon
  included, is read the same way: a bank withholds tax on interest too, and
  the ledger stores it in `taxes` alike (#1309, the Sprint 22 plan's D-5).
  A booking without taxes has gross equal to net.

  ## Currency

  A booking's cash and withheld tax are read in its **cash account's
  currency**, the currency the account was credited in (the ADR-0015
  amendment of 2026-10-07): a dividend of a foreign security credited to an
  account in another currency is read in the account's, never in the
  security's. Amounts are converted into the portfolio's `base_currency_code`
  through the
  **EUR hub** (`Portfolixir.Fx`), at the most recent stored rate **on or before
  the booking date** — the same mechanics `Portfolixir.Portfolios.Valuation`
  uses, reused rather than reimplemented. Each per-transaction detail names
  the currency its native amounts are in (`currency`, the account's). The
  per-position table has one row per security and payment currency (#1274):
  `currency` names it, `native_gross`, `native_tax` and `native_net` are in
  it, `gross`, `tax` and `net` are their conversion, and `security_currency`
  is the security's own currency.

  A booking with no rate path to the base currency — no stored rate on or
  before its date — is **excluded** from every base-currency figure (the
  matrix, the year totals and the per-position rows) and **named** in
  `excluded` (count, and per currency its count and securities), as the
  sibling Cash-flow facets do (security review 2026-10-12, K07): never
  counted at parity, which would add two currencies one to one. The
  per-transaction detail keeps it, flagged `converted: false`, with its
  native amounts and `nil` base-currency `gross`, `tax` and `net`;
  `unconverted_count` counts it. A year whose payments are all excluded
  keeps its `annual` row with zero totals, and every year row carries
  `excluded_count` (#1293). The chosen basis is
  described in `base_currency`, `conversion_note` and `computation_basis`
  (FR-13, AGENTS.md metric rule).
  """

  alias Portfolixir.Fx
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount

  @zero Decimal.new("0")
  @months 1..12

  @doc """
  Builds the income report for `portfolio_id`.

  Options (for tests):

    * `:base_currency` — overrides the portfolio's base currency.
    * `:as_of` — the day the payments count up to, today by default.
  """
  def for_portfolio(portfolio_id, opts \\ []) when is_integer(portfolio_id) do
    base_currency =
      Keyword.get_lazy(opts, :base_currency, fn -> base_currency_for(portfolio_id) end)

    [portfolio_id: portfolio_id]
    |> Ledger.list_transactions()
    |> build(base_currency, opts)
    |> Map.merge(%{portfolio_id: portfolio_id, computation_basis: computation_basis()})
  end

  @doc """
  Builds the income report over every portfolio, in the fields of
  `for_portfolio/2` without a `portfolio_id`.

  Options: `:base_currency`; `:limit` keeps the newest `limit` years of
  `annual` and their `transactions`, `positions` staying the whole history's,
  `computation_basis.window` naming the cut (#776); `:as_of`, the day the
  payments count up to, today by default.
  """
  def report(opts \\ []) do
    limit = Keyword.get(opts, :limit)
    base_currency = Keyword.get_lazy(opts, :base_currency, &default_base/0)
    full = Ledger.list_transactions() |> build(base_currency, opts)
    annual = newest_years(full.annual, limit)
    years = MapSet.new(annual, & &1.year)

    Map.merge(full, %{
      annual: annual,
      transactions: Enum.filter(full.transactions, &(&1.year in years)),
      limit: limit,
      # #1254: whether the limit left years of the matrix out.
      truncated: length(annual) < length(full.annual),
      computation_basis: every_portfolio_basis(full.annual, annual)
    })
  end

  defp build(transactions, base_currency, opts) do
    payments =
      transactions
      |> Ledger.counts_as_of(opts[:as_of])
      |> Enum.filter(&(&1.type in ["dividend", "interest"]))

    rates =
      payments
      |> Enum.flat_map(&[{cash_currency(&1), &1.date}, {base_currency, &1.date}])
      |> Fx.dated_rates(:through)

    entries = Enum.map(payments, &entry(&1, base_currency, rates))

    {converted, unconverted} = Enum.split_with(entries, & &1.converted)

    %{
      base_currency: base_currency,
      conversion_note: conversion_note(base_currency),
      unconverted_count: length(unconverted),
      excluded: excluded(unconverted),
      annual: annual(converted, unconverted),
      positions: positions(converted),
      transactions: Enum.map(entries, &detail/1)
    }
  end

  # #776: a limit keeps the newest years of the matrix (sorted newest first);
  # the window names the cut when one happened, so a shorter answer never
  # reads as a shorter history.
  defp newest_years(annual, nil), do: annual
  defp newest_years(annual, n) when is_integer(n) and n > 0, do: Enum.take(annual, n)

  defp every_portfolio_basis(full, kept) do
    history =
      if length(kept) < length(full),
        do: "the newest #{length(kept)} years of the full ledger history",
        else: "full ledger history"

    Map.merge(computation_basis(), %{
      series: series("every portfolio"),
      window:
        history <>
          ", grouped by booking date; a booking dated after today counts from its day",
      transactions:
        "the payments of the years in annual, newest first; a limit leaves out the years " <>
          "before them here too, while positions always sum the full ledger history"
    })
  end

  defp default_base do
    case Portfolios.first_portfolio() do
      %{base_currency_code: base} when is_binary(base) -> base
      _none -> "EUR"
    end
  end

  # K07: what no total could include, named as the costs facet names it —
  # by the currency it was read in — with the securities of each currency
  # (a coupon names its bond). An interest payment naming no security adds
  # no name; interest_count counts it, so an interest-only exclusion still
  # names what it is (#1293).
  defp excluded(unconverted) do
    %{
      count: length(unconverted),
      currencies:
        unconverted
        |> Enum.group_by(& &1.currency)
        |> Enum.sort_by(fn {currency, _group} -> currency end)
        |> Enum.map(fn {currency, group} ->
          %{
            currency_code: currency,
            count: length(group),
            securities:
              group
              |> Enum.map(& &1.security_name)
              |> Enum.reject(&is_nil/1)
              |> Enum.uniq()
              |> Enum.sort(),
            interest_count: Enum.count(group, &is_nil(&1.security_name))
          }
        end)
    }
  end

  defp computation_basis do
    %{
      series: series("the portfolio"),
      currency:
        "each booking is read in its cash account's currency, the currency it was " <>
          "credited in, and converted from it",
      totals:
        "each month's total is its dividends plus its interest, gross; a year's " <>
          "dividends_total, interest_total and total sum its twelve months; an excluded " <>
          "payment is in no total",
      window:
        "full ledger history of the portfolio, grouped by booking date; a booking " <>
          "dated after today counts from its day",
      reference: "EUR hub rates, the most recent stored on or before each booking date",
      gaps:
        "a payment with no stored rate on or before its booking date is excluded from " <>
          "every total (annual, months, positions) and named in excluded; the transactions " <>
          "list keeps it with converted false, its native amounts and null base-currency " <>
          "gross, tax and net, never converted at parity; a year whose payments are all " <>
          "excluded keeps its annual row with zero totals, and each year's excluded_count " <>
          "counts its excluded payments",
      positions:
        "one row per security and payment currency (the cash account's): native_gross, " <>
          "native_tax and native_net in that currency, gross, tax and net their conversion; " <>
          "an excluded payment is in no row"
    }
  end

  defp series(whose) do
    "dividend and interest bookings of #{whose}; gross is net (gross_amount) plus " <>
      "the withheld tax (taxes), read alike on a dividend and on an interest booking, " <>
      "a bond's coupon included; a booking without taxes has gross equal to net"
  end

  @doc """
  The gross of one `dividend` or `interest` booking, in its cash account's
  currency: the cash credited (`gross_amount`) plus the tax withheld
  (`taxes`), as this report reads it (see "Gross / withheld tax / net"
  above). The security page's Transaktionen tab prints this figure as the
  booking's Brutto, so one booking has one gross on every screen (#1331).
  """
  @spec gross_of(map()) :: Decimal.t()
  def gross_of(%{} = tx) do
    Decimal.add(Map.get(tx, :gross_amount) || @zero, Map.get(tx, :taxes) || @zero)
  end

  # One normalised income entry, with both native and base-currency amounts. The
  # base-currency amounts feed the matrix and totals; the native gross/tax/net
  # and `currency` keep the original visible.
  defp entry(tx, base_currency, rates) do
    native_net = tx.gross_amount || @zero
    # #1309 (D-5, Sprint 22): interest, a bond's coupon included, is read
    # as a dividend is; the tax withheld on it is stored in taxes alike.
    native_tax = tx.taxes || @zero
    native_gross = gross_of(tx)
    cash_currency = cash_currency(tx)

    {gross, converted?} = convert(native_gross, cash_currency, base_currency, tx.date, rates)
    {tax, _} = convert(native_tax, cash_currency, base_currency, tx.date, rates)
    net = Decimal.sub(gross, tax)

    %{
      kind: tx.type,
      date: tx.date,
      year: tx.date.year,
      month: tx.date.month,
      security_id: tx.security_id,
      security_name: security_name(tx),
      security_currency: security_currency(tx),
      # The currency the native amounts are in, the cash account's; the
      # per-position table groups by it too (#1274).
      currency: cash_currency,
      native_gross: native_gross,
      native_tax: native_tax,
      native_net: native_net,
      gross: gross,
      tax: tax,
      net: net,
      converted: converted?
    }
  end

  # #1293: a year whose payments are all excluded keeps its row, with zero
  # totals and its excluded count, so the page can drill into the payments
  # the excluded note counts.
  defp annual(converted, unconverted) do
    by_year = Enum.group_by(converted, & &1.year)
    excluded_by_year = Enum.frequencies_by(unconverted, & &1.year)

    (Map.keys(by_year) ++ Map.keys(excluded_by_year))
    |> Enum.uniq()
    |> Enum.map(fn year ->
      year
      |> year_row(Map.get(by_year, year, []))
      |> Map.put(:excluded_count, Map.get(excluded_by_year, year, 0))
    end)
    |> Enum.sort_by(& &1.year, :desc)
  end

  defp year_row(year, year_entries) do
    months =
      Map.new(@months, fn month ->
        month_entries = Enum.filter(year_entries, &(&1.month == month))

        dividends = sum_gross(month_entries, "dividend")
        interest = sum_gross(month_entries, "interest")

        {month,
         %{dividends: dividends, interest: interest, total: Decimal.add(dividends, interest)}}
      end)

    dividends_total = sum_gross(year_entries, "dividend")
    interest_total = sum_gross(year_entries, "interest")

    %{
      year: year,
      months: months,
      dividends_total: dividends_total,
      interest_total: interest_total,
      total: Decimal.add(dividends_total, interest_total)
    }
  end

  # #1274 (board 02 ③): one row per security and PAYMENT currency, the cash
  # account's, so the row's native figures share one currency; a security
  # paid into a USD and a EUR account has two rows. The base-currency
  # figures beside them are what the totals sum.
  defp positions(entries) do
    entries
    |> Enum.group_by(&{&1.security_id, &1.currency})
    |> Enum.map(fn {{security_id, currency}, group} ->
      position_row(security_id, currency, group)
    end)
    |> Enum.sort_by(& &1.gross, {:desc, Decimal})
  end

  defp position_row(security_id, currency, group) do
    gross = sum(group, & &1.gross)
    tax = sum(group, & &1.tax)
    sample = hd(group)

    %{
      security_id: security_id,
      security_name: sample.security_name,
      # The security's own currency; a row naming no security (account
      # interest) takes its payment currency.
      security_currency: sample.security_currency || currency,
      currency: currency,
      native_gross: sum(group, & &1.native_gross),
      native_tax: sum(group, & &1.native_tax),
      native_net: sum(group, & &1.native_net),
      gross: gross,
      tax: tax,
      net: Decimal.sub(gross, tax),
      payment_count: length(group),
      last_payment: group |> Enum.map(& &1.date) |> Enum.max(Date)
    }
  end

  defp detail(entry) do
    %{
      kind: entry.kind,
      date: entry.date,
      year: entry.year,
      security_id: entry.security_id,
      security_name: entry.security_name,
      currency: entry.currency,
      native_gross: entry.native_gross,
      native_tax: entry.native_tax,
      native_net: entry.native_net,
      # K07: a payment with no rate path has no base-currency figure — nil,
      # never its native amount at parity; its native figures stand.
      gross: base_figure(entry, entry.gross),
      tax: base_figure(entry, entry.tax),
      net: base_figure(entry, entry.net),
      converted: entry.converted
    }
  end

  defp base_figure(%{converted: true}, amount), do: amount
  defp base_figure(%{converted: false}, _amount), do: nil

  defp sum_gross(entries, kind) do
    entries
    |> Enum.filter(&(&1.kind == kind))
    |> sum(& &1.gross)
  end

  defp sum(entries, fun) do
    Enum.reduce(entries, @zero, fn entry, acc -> Decimal.add(acc, fun.(entry)) end)
  end

  # Reuses the EUR-hub conversion (see `Portfolixir.Fx`) at the most recent
  # rate on or before the booking date, mirroring
  # `Portfolixir.Portfolios.Valuation`. A missing rate path flags the entry as
  # unconverted: it keeps its native amount for the detail and stays out of
  # every total (K07).
  defp convert(%Decimal{} = amount, from, base, %Date{} = date, rates)
       when is_binary(from) and is_binary(base) do
    case Fx.convert_dated(amount, from, base, date, rates) do
      {:ok, converted} -> {converted, true}
      {:error, _reason} -> {amount, false}
    end
  end

  defp convert(%Decimal{} = amount, _from, _base, _date, _rates), do: {amount, true}

  # The ADR-0015 amendment of 2026-10-07 (the income report's sibling of
  # #1107): a booking's cash and taxes are in its CASH ACCOUNT's currency, the
  # currency the projection credits them in. A dividend booked in a foreign
  # security's currency and credited to an account in another (ADR-0015, with
  # its stored settlement rate) is therefore read in the account's currency,
  # as the performance walk reads its cash. A booking without a cash account
  # is read in its own currency.
  defp cash_currency(%{cash_account: %CashAccount{currency_code: currency}})
       when is_binary(currency),
       do: currency

  defp cash_currency(tx), do: tx.currency_code

  defp security_name(%{security: %{name: name}}) when is_binary(name), do: name
  defp security_name(_tx), do: nil

  defp security_currency(%{security: %{currency_code: code}}) when is_binary(code), do: code
  defp security_currency(_tx), do: nil

  defp base_currency_for(portfolio_id) do
    case Portfolios.get_portfolio(portfolio_id) do
      %{base_currency_code: code} -> code
      _ -> nil
    end
  end

  defp conversion_note(base_currency) do
    "Amounts converted to #{base_currency} via the EUR hub at the most recent " <>
      "stored rate on or before each booking date; a payment with no such rate is " <>
      "excluded from every total and named in excluded, never counted at parity. " <>
      "Original currency retained. A booking's cash and " <>
      "withheld tax are read in its cash account's currency, the currency they " <>
      "were credited in."
  end
end
