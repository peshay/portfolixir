defmodule Portfolixir.Derived.BlastRadius do
  @moduledoc """
  Which portfolios' derived-value bases a write can affect (ADR-0032 §3,
  carried forward into ADR-0039's single mechanism).

  The owner chose targeted invalidation over one global counter, so this module
  exists to answer "which portfolios?" — and its whole design is about the
  *direction it fails in*.

  ## Two rules that make the narrow answer safe

  **0. Counter legs stay inside the portfolio.** Composite foreign keys pin a
  transfer's counter account to the transaction's own portfolio, so a transfer
  cannot cross a portfolio boundary and there is no second leg to invalidate.

  **1. Affected is historical, not current.** The series is a daily walk over
  the whole history, so a portfolio that held a security in 2019 and sold out in
  2020 is still affected by a 2019 quote for it. Every lookup here reads *ever
  transacted*, never *holds now*. Getting this wrong is the single most likely
  way to produce a stale series that looks current.

  **2. Anything unproven widens to `:all`.** The clauses below are an
  **allowlist of narrow cases**. Every resource type nobody wired up, and every
  listed type whose record does not carry the fields needed to resolve it,
  returns `:all`. So:

  - forgetting a new write kind costs **a recomputation** — exactly today's
    behaviour;
  - no path exists in which a write silently affects nothing.

  There is deliberately **no catch-all that returns a narrow answer**, and
  `test/invariants/blast_radius_widening_test.exs` asserts that by walking this
  module's AST. A narrowing default is the one mistake that would turn this
  optimisation into a correctness bug.
  """

  import Ecto.Query

  alias Portfolixir.Catalog.LogoFetch
  alias Portfolixir.Catalog.QuoteWrite
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Crashes.ManualWindow
  alias Portfolixir.Crashes.WindowName
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Seed
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.News.Item, as: NewsItem
  alias Portfolixir.News.Label
  alias Portfolixir.Periods.SavedPeriod
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.PolicyRule
  alias Portfolixir.Portfolios.PolicyRuleVersion
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Repo
  alias Portfolixir.Settings.Setting

  @type radius :: :all | [integer()]

  @typedoc """
  A write's portfolio radius: a `radius/0`, or `:none` for a write that
  feeds no derived value at all, not even the global basis (`[]` still
  bumps the global basis, which a setting such as the crash benchmark
  needs). Only an explicit clause answers `:none`, never a default.
  """
  @type write_radius :: radius() | :none

  @doc """
  The portfolios a journaled write can affect, or `:all` when that cannot be
  proven narrower; `:none` for a write no derived value reads (a dashboard),
  which bumps no basis.
  """
  @spec for_write(String.t(), map()) :: write_radius()
  def for_write(resource_type, record)

  def for_write("transaction", %{__struct__: Transaction} = tx), do: transaction_radius(tx)
  def for_write("cash_account", %{portfolio_id: id}) when is_integer(id), do: [id]
  def for_write("securities_account", %{portfolio_id: id}) when is_integer(id), do: [id]

  def for_write("portfolio", %{__struct__: Portfolio, id: id}) when is_integer(id), do: [id]

  # A policy rule (ADR-0049) is a standard over figures, not a figure: its
  # writes change no ledger, quote or FX data, so no portfolio's walk moves.
  # The findings read keys on the portfolio's own rules counter, which the
  # rule write path bumps itself (`DataVersion.bump_rules/2`). An ANSWER of
  # "none", resolved per struct — never a default.
  def for_write("policy_rule", %{__struct__: PolicyRule}), do: []
  def for_write("policy_rule_version", %{__struct__: PolicyRuleVersion}), do: []

  # The two records a lifecycle merge leaves behind (ADR-0050 §3, §12) are
  # read by no walk: the rows the merge moves, restates or deletes are
  # journaled one by one and bump their own radius (#851's union of both
  # images). The record of the merge adds nothing to that — resolved per
  # struct, never a default.
  def for_write("merge_record", %{__struct__: MergeRecord}), do: []
  def for_write("retired_import_hash", %{__struct__: RetiredImportHash}), do: []

  # A research entry (ADR-0044) and a security event (ADR-0048) are knowledge
  # about a security, not figures: no walk, quote, rate or rule reads them,
  # so no portfolio's derived values move (E25 S6, F53). Resolved per struct,
  # like the policy rules above — a record of another shape still widens.
  def for_write("security_note", %{__struct__: SecurityNote}), do: []
  def for_write("security_event", %{__struct__: SecurityEvent}), do: []

  # A prediction (ADR-0055) is a recorded call, resolved at read from stored
  # closes: no walk, quote, rate or rule reads it, so no portfolio's derived
  # values move. Resolved per struct, like the knowledge records above.
  def for_write("prediction", %{__struct__: Prediction}), do: []

  # --- S28 N1 begin ---
  # A news label (ADR-0056 §7) is an outside model's proposal about a story:
  # no walk, quote, rate or rule reads it, so no portfolio's derived values
  # move. Resolved per struct, like the knowledge records above; a labeller
  # writes many a day, and a widening would recompute every figure each time.
  def for_write("news_label", %{__struct__: Label}), do: []
  # --- S28 N1 end ---

  # --- S28 N4 begin ---
  # A news item assigned by hand (ADR-0056 §9, news.assign) moves between
  # securities' stories: no walk, quote, rate or rule reads an item, so no
  # portfolio's derived values move. Resolved per struct, like the label.
  def for_write("news_item", %{__struct__: NewsItem}), do: []
  # --- S28 N4 end ---

  # The default view (H61) is a preference: which scope a page opens on, read
  # by no walk, quote, rate or rule, so no portfolio's derived values move.
  # Resolved per struct, like the knowledge records above.
  def for_write("setting", %{__struct__: Setting}), do: []

  # --- S29 C3 begin ---
  # A crash window's name (ADR-0058 §3) labels a window derived at read, and
  # a manual window (§4) is a span a person drew: no walk, quote, rate or
  # rule reads either, and the crash rankings read both at request time, so
  # no portfolio's derived values move. Resolved per struct, like the
  # knowledge records above.
  def for_write("crash_window_name", %{__struct__: WindowName}), do: []
  def for_write("crash_manual_window", %{__struct__: ManualWindow}), do: []
  # --- S29 C3 end ---

  # A dashboard (ADR-0062 §2) is an arrangement of widgets, not data: no
  # walk, quote, rate, rule or setting reads it, so no derived value moves,
  # not even a global one: `:none`, no bump at all. `[]` would bump the
  # global basis and discard every memoised view walk, band and comparison
  # on each pin, edit save and agent put (Sprint 31 closing act, O2).
  # Resolved per struct, like the knowledge records above.
  def for_write("dashboard", %{__struct__: Dashboard}), do: :none

  # A stored period (ADR-0062's amendment of 2026-11-25, point 6; Sprint
  # 32 T2) is a name for a span, read at the moment a widget or a route
  # resolves it; no memoised value holds it, so no derived value moves:
  # `:none`, as a dashboard.
  def for_write("period", %{__struct__: SavedPeriod}), do: :none
  # A seed record (Sprint 32 S3) names a starter template stored once; no
  # read but the boot's seed run reads it: `:none`.
  def for_write("dashboard_seed", %{__struct__: Seed}), do: :none

  # A request for a logo (#1501) is what left the instance, not data: the
  # image it may bring is journaled as the security's own update, so no
  # derived value moves: `:none`, as a dashboard.
  def for_write("logo_fetch", %{__struct__: LogoFetch}), do: :none

  # An authored write to a security's quotes (E25 S6, T-9) is journaled as
  # one aggregate of the security's rows: its radius is a quote write's, every
  # portfolio that ever transacted the security — resolved per struct.
  def for_write("security_quotes", %{__struct__: QuoteWrite, security_id: id})
      when is_integer(id),
      do: for_quote(id)

  # Everything else — unlisted resource types, and listed ones whose record
  # cannot be resolved (a bulk write journals an aggregate with no id). Widening
  # is the only safe default; see the moduledoc.
  def for_write(_resource_type, _record), do: :all

  @doc """
  The portfolios a quote write for `security_id` can affect: every portfolio
  that has **ever** transacted it.
  """
  @spec for_quote(integer()) :: radius()
  def for_quote(security_id) when is_integer(security_id), do: portfolios_of_security(security_id)

  def for_quote(_security_id), do: :all

  # -- the per-security radius (#825) ---------------------------------------
  #
  # A security basis (`DataVersion.security_basis/1`) carries a value that
  # depends only on ONE security's own data: its row, its stored quotes and its
  # booked splits (the `security_metrics` inputs, ADR-0047 §8). The two
  # resolvers below answer "which securities?" under the same two rules as the
  # portfolio resolvers: the narrow answers are an allowlist, and an
  # unresolvable record — or a resource type nobody classified — widens to
  # `:all`, every security in the catalog.
  #
  # The one list that answers `[]` is `@feeds_no_security_data`: journaled
  # resource types classified, one by one, as writing nothing a security's own
  # series reads (`security_event` except a halving, which
  # `securities_for_write/2` resolves to its security first). It is an
  # explicit enumeration, not a default — a new resource type is absent from
  # it and so widens.
  @feeds_no_security_data ~w(
    allowance_order bucket cash_account cash_account_bucket_assignment category
    classification crash_manual_window crash_window_name dashboard depot_bucket_assignment
    logo_fetch merge_record news_item news_label period policy_rule
    policy_rule_version portfolio position_bucket_override prediction retired_import_hash
    securities_account security_category_assignment security_event security_identifier_alias
    security_note setting snapshot target target_plan tax_parameters tax_profile
    tax_statement_snapshot view
  )

  @doc """
  The securities whose own basis a journaled write can affect, or `:all` when
  that cannot be proven narrower.

  A transaction resolves to its own security (a split re-bases the security's
  display series; any other kind is included so an edit that turns a split
  into another kind still bumps). A security write resolves to the security,
  or to the ids a bulk write's aggregate carries.
  """
  @spec securities_for_write(String.t(), map()) :: radius()
  def securities_for_write(resource_type, record)

  def securities_for_write("transaction", %{__struct__: Transaction, security_id: id})
      when is_integer(id),
      do: [id]

  # A cash-only booking (deposit, fee, transfer, ...) names no security.
  def securities_for_write("transaction", %{__struct__: Transaction, security_id: nil}), do: []

  def securities_for_write("security", %{__struct__: Security, id: id}) when is_integer(id),
    do: [id]

  # The bulk asset-class write journals an aggregate carrying the affected ids.
  def securities_for_write("security", %{security_ids: ids}) when is_list(ids),
    do: ids |> Enum.uniq() |> Enum.sort()

  # An authored quote write (E25 S6, T-9): the security's own quotes.
  def securities_for_write("security_quotes", %{__struct__: QuoteWrite, security_id: id})
      when is_integer(id),
      do: securities_for_quote(id)

  # A halving (ADR-0059, ADR-0060 §10) is security data: the cycles read
  # (`security_cycles`) reads the security's halving events under its own
  # basis, so a halving write resolves to its security. Every other event
  # kind is knowledge that no figure reads (the list below). The closing
  # act's lens on Lane H found halving writes leaving the basis alone; the
  # read is at `:none`, so nothing served was stale, but a lifetime moved off
  # `:none` would have been.
  def securities_for_write("security_event", %SecurityEvent{kind: :halving, security_id: id})
      when is_integer(id),
      do: [id]

  def securities_for_write(resource_type, _record)
      when resource_type in @feeds_no_security_data,
      do: []

  # Everything else — an unclassified resource type, or a listed one whose
  # record cannot be resolved. Widening is the only safe default.
  def securities_for_write(_resource_type, _record), do: :all

  @doc "The securities whose own basis a quote write for `security_id` affects: itself."
  @spec securities_for_quote(integer()) :: radius()
  def securities_for_quote(security_id) when is_integer(security_id), do: [security_id]

  def securities_for_quote(_security_id), do: :all

  @doc """
  The portfolios an exchange-rate write can affect: those with any
  foreign-currency touch — a cash account, a security ever transacted, or a
  booking whose own currency differs from the portfolio's base currency.

  These are the three currency sets the walk converts in (its preloaded rate
  series, `Performance.init_fx/4`): a delivery booked over the API may carry
  a price currency apart from its security's, and the walk converts its lot
  price and its flow in that currency (ADR-0039, amendment of 2026-12-03).
  A portfolio that touches no currency but its base is never converted, so a
  rate cannot move it. `test/portfolixir/derived/blast_radius_test.exs`
  requires all three sets.
  """
  @spec for_exchange_rate() :: radius()
  def for_exchange_rate do
    (foreign_account_portfolios() ++
       foreign_security_portfolios() ++ foreign_booking_portfolios())
    |> Enum.uniq()
    |> Enum.sort()
  end

  # -- internals -------------------------------------------------------------

  # A split carries no cash legs and scales every holder of its security; the
  # additive kinds move their own portfolio, plus the counter-leg of a transfer.
  defp transaction_radius(%{type: "split", security_id: security_id})
       when is_integer(security_id) do
    portfolios_of_security(security_id)
  end

  # Both counter legs are pinned to the transaction's own portfolio by composite
  # foreign keys — `transactions_counter_cash_account_portfolio_fkey` and
  # `transactions_counter_securities_account_portfolio_fkey`, each referencing
  # `(id, portfolio_id)`. A transfer therefore cannot cross a portfolio
  # boundary, so there is no second leg to resolve. If that FK is ever relaxed,
  # this clause must gain the counter lookup; until then, resolving it would be
  # dead code pretending to be a safety measure.
  defp transaction_radius(%{portfolio_id: portfolio_id}) when is_integer(portfolio_id) do
    [portfolio_id]
  end

  defp transaction_radius(_tx), do: :all

  # "Ever transacted", not "currently held" — the walk is historical.
  defp portfolios_of_security(security_id) do
    Transaction
    |> where([t], t.security_id == ^security_id)
    |> select([t], t.portfolio_id)
    |> distinct(true)
    |> Repo.all()
    |> Enum.sort()
  end

  defp foreign_account_portfolios do
    CashAccount
    |> join(:inner, [a], p in Portfolio, on: p.id == a.portfolio_id)
    |> where([a, p], a.currency_code != p.base_currency_code)
    |> select([a], a.portfolio_id)
    |> distinct(true)
    |> Repo.all()
  end

  defp foreign_security_portfolios do
    Transaction
    |> join(:inner, [t], p in Portfolio, on: p.id == t.portfolio_id)
    |> join(:inner, [t, _p], s in Security, on: s.id == t.security_id)
    |> where([_t, p, s], s.currency_code != p.base_currency_code)
    |> select([t], t.portfolio_id)
    |> distinct(true)
    |> Repo.all()
  end

  # A booking's own currency: the walk converts a trade's or a delivery's
  # price, and a delivery's flow, in it.
  defp foreign_booking_portfolios do
    Transaction
    |> join(:inner, [t], p in Portfolio, on: p.id == t.portfolio_id)
    |> where([t, p], t.currency_code != p.base_currency_code)
    |> select([t], t.portfolio_id)
    |> distinct(true)
    |> Repo.all()
  end
end
