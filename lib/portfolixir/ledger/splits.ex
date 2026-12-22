defmodule Portfolixir.Ledger.Splits do
  @moduledoc """
  The dedicated split booking flow (ADR-0028 §1, issue #589).

  To the operator a split is a security-level fact — "security X split R on
  date D" — but it is stored as one `split` transaction per portfolio holding
  a non-zero position at the effective date. `preview_split/1` shows that
  fan-out (quantity before/after the split and the resulting current position
  per portfolio, plus warnings) without writing anything; `book_split/2`
  inserts the whole row group atomically in one `Ecto.Multi`, each row
  journaled individually (ADR-0017) through the same
  `Ledger.create_transaction/3` path as every other ledger write, passing
  `split_flow: true`: the one caller the ledger books a split for (K10).

  **Group identity is the natural key `(security_id, date, normalized
  ratio)`** — deliberately no grouping column and no migration (migrations
  are immutable and additive-only): the ratio pair is normalized to lowest
  terms at write time, so the rows of one fan-out are exactly the `split`
  rows sharing that key, and deleting the group means deleting those rows.

  Validation is deterministic and shell-friendly: a future effective date is
  rejected (`{:error, :future_effective_date}`), a security nobody holds at
  the effective date is rejected (`{:error, :no_position}`), and a same-day
  booking with a **different** normalized ratio is rejected
  (`{:error, {:conflicting_split_ratio, transaction}}`) — conflicting
  security-level events would corrupt every quote consumer that dedupes the
  fan-out rows into one event per `(security, date)`. Re-booking the
  **identical** split is an extend operation: portfolios that already carry
  the row are skipped and only the missing ones are inserted (so a portfolio
  positioned later via backdated bookings can be added by re-booking); when
  no portfolio is missing the booking returns
  `{:error, {:existing_split, transaction}}` naming the already-booked
  event. The preview additionally warns with
  `:effective_date_before_history` when the effective date predates the
  security's earliest transaction — an imported history may already carry
  post-split quantities, because Portfolio Performance's own split wizard
  rewrites history destructively (ADR-0028, Prior art) — with
  `:already_booked` when identical rows exist, with
  `:conflicting_split_ratio` when a same-day row carries a different ratio,
  and with `:no_position_at_effective_date` when no row is bookable (the
  preview would otherwise diverge silently from a `:no_position` booking).

  **A split is deleted the way it was booked, as one fact** (Sprint 18 U1,
  #912): `delete_split/2` removes every row of the event a given row belongs
  to, in every portfolio, in one transaction, each row journaled. Deleting a
  single row (`Ledger.delete_transaction/2`) leaves the others and with them
  the event — the chart keeps adjusting and a corrected ratio on that day is
  refused as conflicting. `event_rows/1` names the rows before anything is
  written, and `booked_on/2` the split rows a security carries on a day.

  The PP round-trip marker mapping of ADR-0028 §1 is dropped (FR-29 rescope,
  see the ADR's dated 2026-07-22 note): no marker or export code exists here.
  """

  import Ecto.Query

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Positions
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  # The first key of the split-event advisory lock
  # (pg_advisory_xact_lock(int, int)); the second is the security. Distinct
  # from the ISIN write lock and the account-identity lock.
  @event_lock_key 727_212_028
  @int4_max 2_147_483_647

  @zero Decimal.new("0")

  @split_unique_index "transactions_one_split_per_portfolio_security_day_index"

  @doc """
  Previews the per-portfolio fan-out of a split without writing anything.

  `attrs` carries `security_id`, `date` (a `%Date{}` or ISO string) and the
  ratio as `ratio_numerator`/`ratio_denominator` (positive integers, string
  or atom keys). Returns `{:ok, preview}` with the normalized ratio, the
  warnings and one row per portfolio holding a non-zero position at the
  effective date or currently — each with `quantity_before` (entering the
  effective date), `quantity_after` (scaled, quantized once at volume scale
  6 like the fold, ADR-0028 §3), the `current_position` the booking would
  result in (the bookings dated up to today, `Ledger.counts_as_of/2`), a
  `bookable` flag (false when `quantity_before` is zero, so booking would
  create no row for it) and an `already_booked` flag (true when the portfolio
  already carries the identical row, so booking would skip it, E17 UX review
  finding 2). Errors: `:security_not_found`,
  `:invalid_date`, `:future_effective_date`, `:invalid_ratio`,
  `:identity_ratio`, `:cumulative_factor_out_of_range` (the security's
  splits, each by its own magnitude, would multiply past
  `max_cumulative_factor/0`), `:no_position`.
  """
  def preview_split(attrs) when is_map(attrs) do
    with {:ok, params} <- validate(attrs),
         :ok <- check_cumulative_factor(params) do
      build_preview(params)
    end
  end

  @doc """
  Books a split on behalf of `actor`: one `split` transaction per portfolio
  holding a non-zero position at the effective date, inserted atomically in
  one `Ecto.Multi` with one journal entry per row (ADR-0017). Validation
  matches `preview_split/1`; portfolios positioned only after the effective
  date get no row (there is nothing to scale), and no positioned portfolio
  at all returns `{:error, :no_position}`. A same-day row with a different
  normalized ratio returns `{:error, {:conflicting_split_ratio, transaction}}`.
  Re-booking the identical split inserts only rows for positioned portfolios
  that do not carry one yet; when none is missing it returns
  `{:error, {:existing_split, transaction}}` naming the existing event.

  Returns `{:ok, transactions}` (the newly inserted rows) sorted by
  portfolio id.

  It takes the security's split-event lock before it reads the rows already
  booked, and books inside the same transaction, so a whole-split delete
  (`delete_split/2`) of the same security either finishes before the reads
  or waits for the rows (#912 review round). Right after it, the security's
  row in key-share mode, so a security merge in flight finishes before the
  positioned portfolios are read, and one that starts waits for the rows
  (H60).
  """
  def book_split(%Actor{} = actor, attrs) when is_map(attrs) do
    with {:ok, params} <- validate(attrs) do
      Multi.new()
      |> Multi.run(:lock, fn repo, _changes -> lock_event(repo, params.security.id) end)
      |> Multi.run(:missing, fn _repo, _changes -> missing_portfolios(params) end)
      |> Multi.merge(fn %{missing: missing} -> insert_multi(actor, params, missing) end)
      |> Repo.transaction()
      |> case do
        {:ok, %{missing: missing} = changes} ->
          {:ok, Enum.map(missing, &Map.fetch!(changes, {:split, &1}))}

        {:error, {:split, portfolio_id}, %Ecto.Changeset{} = changeset, _changes} ->
          conflict_or_changeset_error(params, portfolio_id, changeset)

        {:error, _step, reason, _changes} ->
          {:error, reason}
      end
    end
  end

  # What a booking adds, read under the event lock: the positioned
  # portfolios that carry no row of the event yet.
  defp missing_portfolios(params) do
    existing = existing_split_rows(params)

    with :ok <- check_ratio_conflict(params, existing),
         :ok <- check_cumulative_factor(params),
         {:ok, positions} <- positioned_portfolios(params) do
      already_booked = MapSet.new(existing, & &1.portfolio_id)

      case Enum.reject(positions, &MapSet.member?(already_booked, &1)) do
        [] -> {:error, {:existing_split, hd(existing)}}
        missing -> {:ok, missing}
      end
    end
  end

  # One split-event lock per security, for the rest of the transaction:
  # booking and the whole-split delete take it first, before any row lock,
  # so they wait on each other instead of each acting on what the other has
  # not committed yet. Two securities that share a key only serialize more
  # than they must.
  #
  # Then the security's row, in key-share mode, before the event's
  # portfolios are read (security review 2026-10-12, H60): a security merge
  # holds both securities FOR UPDATE while it moves their bookings, and
  # takes no split-event lock, so a split that read its fan-out under the
  # event lock alone read the portfolios as they stood before the merge. A
  # merge in flight now holds the split back until it has committed; a split
  # in flight holds the merge back until it has committed, and the merge
  # then reads its rows. Key share is the lock a split row's foreign key
  # takes on the security anyway, taken earlier: it meets only FOR UPDATE
  # (the merges, the hardened delete), and the split flow locks no depot, so
  # the merge's order (depots, then securities) is kept. A security gone by
  # then answers `:security_not_found`.
  defp lock_event(repo, security_id) when is_integer(security_id) do
    repo.query!("SELECT pg_advisory_xact_lock($1, $2)", [
      @event_lock_key,
      rem(security_id, @int4_max)
    ])

    from(s in Security, where: s.id == ^security_id, lock: "FOR KEY SHARE", select: s.id)
    |> repo.one()
    |> case do
      nil -> {:error, :security_not_found}
      _id -> {:ok, :locked}
    end
  end

  @doc """
  Deletes the split event `row` belongs to on behalf of `actor`: every
  `split` row sharing its group identity `(security_id, date, normalized
  ratio)`, in every portfolio, in one transaction, one journal entry per row
  with the row as its before-image (ADR-0017, ADR-0028 §1).

  The security's split-event lock is taken first, then the security's row
  in key-share mode (a security merge in flight finishes first, H60), the
  rows are then locked in id order before any is deleted, so two deletes of one event cannot each
  hold half of it, and a booking of the same split cannot add a row between
  the lock and the commit; `row` itself must still be stored then. A failure on any row rolls every row back — nothing is deleted and
  nothing journaled.

  `opts` takes `only:`, the ids of the rows a caller showed before the
  delete was confirmed (the screen's dialog lists them, Sprint 18 U1
  closing act R5): an event that carries a row outside them by the time it
  is locked — a re-book added a portfolio — is refused with
  `{:error, :changed}`, nothing deleted and nothing journaled; rows of the
  list deleted since are simply not there to delete.

  Returns `{:ok, deleted_rows}` ordered by portfolio, each with its
  `:portfolio` preloaded, `{:error, :not_found}` when `row` is gone,
  `{:error, :not_a_split}` when it is a booking of another kind, and
  `{:error, :changed}` as above. What the rows did follows at read time:
  holdings, the quote adjustment and every other fold read the ledger
  without them.
  """
  def delete_split(%Actor{} = actor, %Transaction{id: id}, opts \\ [])
      when is_integer(id) and is_list(opts) do
    only = Keyword.get(opts, :only)

    Multi.new()
    |> Multi.run(:rows, fn repo, _changes -> lock_event_rows(repo, id) end)
    |> Multi.run(:shown, fn _repo, %{rows: rows} -> only_shown(rows, only) end)
    |> Multi.run(:deleted, fn _repo, %{rows: rows} -> delete_rows(actor, rows) end)
    |> Repo.transaction()
    |> case do
      {:ok, %{deleted: deleted}} -> {:ok, deleted}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  @doc """
  The rows of the split event `row` belongs to — the split rows sharing its
  `(security_id, date, normalized ratio)` — ordered by portfolio, each with
  its `:portfolio` preloaded. Reads only; `[]` when none is stored any more.
  """
  def event_rows(%Transaction{type: "split"} = row) do
    Repo.all(
      from(t in Transaction,
        where: t.type == "split" and t.security_id == ^row.security_id and t.date == ^row.date,
        order_by: [t.portfolio_id, t.id],
        preload: [:portfolio]
      )
    )
    |> same_event(row)
  end

  @doc """
  The split rows `security_id` carries on `date`, ordered by portfolio, each
  with its `:portfolio` preloaded — the rows a new split on that day is
  checked against.
  """
  def booked_on(security_id, %Date{} = date) when is_integer(security_id) do
    Repo.all(
      from(t in Transaction,
        where: t.type == "split" and t.security_id == ^security_id and t.date == ^date,
        order_by: [t.portfolio_id, t.id],
        preload: [:portfolio]
      )
    )
  end

  @doc """
  The read-only check of stored split events that miss a positioned
  portfolio (#1292): every event, its rows sharing `(security_id, date,
  normalized ratio)`, that carries no row for a portfolio holding a non-zero
  position in the security entering the effective date.

  Since K09 a split scales every open FIFO lot of the security once,
  whatever portfolio the lot belongs to (ADR-0015, note of 2026-10-28),
  while the holdings fold scales a portfolio's position only through its own
  row (ADR-0028 §1): a missing row leaves that portfolio's lots scaled and
  its holding unscaled. The split flow books no such event since K10; one
  stored before, or through an import, is listed here.

  "Positioned" is the split flow's own set (`book_split/2`): the
  transactions dated strictly before the date, folded per portfolio, so
  re-booking the identical split adds exactly the rows listed missing.

  Returns `%{as_of, note, remedy, rows}`; each row carries the security
  (`security_id`, `security_name`, `isin`), `date`, `ratio_numerator`,
  `ratio_denominator`, the booked rows' `booked_portfolio_ids` and
  `transaction_ids`, and `missing_portfolios`, each with `portfolio_id`,
  `portfolio_name` and `quantity_before` (a Decimal). Rows are ordered by
  date, then security. Reads only: nothing is booked or rewritten.
  """
  def incomplete_events_report do
    rows =
      from(t in Transaction, where: t.type == "split", order_by: [t.portfolio_id, t.id])
      |> Repo.all()
      |> Enum.group_by(& &1.security_id)
      |> Enum.flat_map(fn {security_id, splits} -> incomplete_events(security_id, splits) end)
      |> Enum.sort_by(&{Date.to_gregorian_days(&1.date), &1.security_id})

    %{
      as_of: Clock.today(),
      note:
        "Stored split events whose rows miss a portfolio that held the security " <>
          "entering the effective date: that portfolio's FIFO lots are scaled by the " <>
          "split while its holding is not.",
      remedy:
        "Book the same split again through the split flow (POST /api/v1/splits with the " <>
          "security, date and ratio shown): it adds only the missing rows. If the split " <>
          "is wrong, delete the whole event instead (DELETE /api/v1/splits/:transaction_id). " <>
          "Nothing is changed automatically.",
      rows: rows
    }
  end

  defp incomplete_events(security_id, splits) do
    transactions = Ledger.list_transactions_for_security(security_id)
    accounts = Projection.account_portfolios(transactions)
    names = portfolio_names(transactions)
    security = Enum.find_value(transactions, & &1.security)

    splits
    |> Enum.group_by(&{&1.date, normalized_row_ratio(&1)})
    |> Enum.flat_map(fn {{date, ratio}, rows} ->
      before = transactions |> positions_before(date) |> sum_by_portfolio(accounts)
      booked = rows |> Enum.map(& &1.portfolio_id) |> Enum.uniq()

      case before |> positioned_ids() |> Enum.reject(&(&1 in booked)) |> Enum.sort() do
        [] -> []
        missing -> [incomplete_event(security, date, ratio, rows, missing, before, names)]
      end
    end)
  end

  defp incomplete_event(security, date, {p, q}, rows, missing, before, names) do
    %{
      security_id: security.id,
      security_name: security.name,
      isin: security.isin,
      date: date,
      ratio_numerator: p,
      ratio_denominator: q,
      booked_portfolio_ids: rows |> Enum.map(& &1.portfolio_id) |> Enum.uniq() |> Enum.sort(),
      transaction_ids: rows |> Enum.map(& &1.id) |> Enum.sort(),
      missing_portfolios:
        Enum.map(missing, fn portfolio_id ->
          %{
            portfolio_id: portfolio_id,
            portfolio_name: Map.get(names, portfolio_id),
            quantity_before: Map.fetch!(before, portfolio_id)
          }
        end)
    }
  end

  # The anchor is read without a lock and the whole day's split rows of its
  # security are then locked in id order: every delete of the event locks in
  # the same order, so two cannot deadlock on each other's halves. The anchor
  # must be among the locked rows — gone by then is gone.
  defp lock_event_rows(repo, id) do
    case repo.get(Transaction, id) do
      nil ->
        {:error, :not_found}

      %Transaction{type: "split"} = anchor ->
        lock_anchored_rows(repo, anchor)

      %Transaction{} ->
        {:error, :not_a_split}
    end
  end

  # A security merged away while the delete waited for its lock is gone, but
  # the merge moved its split rows onto the surviving security (H60): the
  # anchor is read again by id and its event locked once more, on the
  # security it names now. A second miss, or an anchor gone by then, is gone.
  defp lock_anchored_rows(repo, %Transaction{id: id} = anchor, retry? \\ true) do
    case lock_event(repo, anchor.security_id) do
      {:error, :security_not_found} ->
        case retry? && repo.get(Transaction, id) do
          %Transaction{type: "split", security_id: moved_to} = moved
          when moved_to != anchor.security_id ->
            lock_anchored_rows(repo, moved, false)

          _gone ->
            {:error, :not_found}
        end

      {:ok, :locked} ->
        locked =
          repo.all(
            from(t in Transaction,
              where:
                t.type == "split" and t.security_id == ^anchor.security_id and
                  t.date == ^anchor.date,
              order_by: t.id,
              lock: "FOR UPDATE"
            )
          )

        case Enum.find(locked, &(&1.id == id)) do
          nil ->
            {:error, :not_found}

          locked_anchor ->
            rows =
              locked
              |> same_event(locked_anchor)
              |> repo.preload(:portfolio)
              |> Enum.sort_by(&{&1.portfolio_id, &1.id})

            {:ok, rows}
        end
    end
  end

  # Without a list every row of the event goes; with one, a row the caller
  # was not shown refuses the whole delete.
  defp only_shown(rows, nil), do: {:ok, rows}

  defp only_shown(rows, only) when is_list(only) do
    if Enum.all?(rows, &(&1.id in only)), do: {:ok, rows}, else: {:error, :changed}
  end

  # Each row through the one journaled delete every other path uses; it runs
  # inside this transaction, so the first refusal rolls back the rows before
  # it as well.
  defp delete_rows(actor, rows) do
    rows
    |> Enum.reduce_while({:ok, []}, fn row, {:ok, deleted} ->
      case Ledger.delete_transaction(actor, row) do
        {:ok, gone} -> {:cont, {:ok, [gone | deleted]}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, deleted} -> {:ok, Enum.reverse(deleted)}
      error -> error
    end
  end

  defp same_event(rows, %Transaction{} = anchor) do
    ratio = normalized_row_ratio(anchor)
    Enum.filter(rows, &(normalized_row_ratio(&1) == ratio))
  end

  ## Validation

  defp validate(attrs) do
    with {:ok, security} <- fetch_security(attrs),
         {:ok, date} <- fetch_date(attrs),
         {:ok, ratio} <- fetch_ratio(attrs) do
      {:ok, %{security: security, date: date, ratio: ratio}}
    end
  end

  defp fetch_security(attrs) do
    case attrs |> get_attr(:security_id) |> Catalog.get_security() do
      %Security{} = security -> {:ok, security}
      nil -> {:error, :security_not_found}
    end
  end

  defp fetch_date(attrs) do
    with {:ok, date} <- parse_date(get_attr(attrs, :date)) do
      # The host's local day, not UTC: east of UTC a split effective today would
      # otherwise be rejected as future between local and UTC midnight (#609).
      if Date.compare(date, Clock.today()) == :gt do
        {:error, :future_effective_date}
      else
        {:ok, date}
      end
    end
  end

  # The one bounded date every writer shares (E25 S4, F70).
  defp parse_date(value) do
    case BoundedDate.parse(value) do
      {:ok, date} -> {:ok, date}
      {:error, _invalid_or_out_of_range} -> {:error, :invalid_date}
    end
  end

  # Normalized to lowest terms at write time (ADR-0028 §1): identity and
  # equality always use the canonical pair, and a pair that reduces to 1:1
  # scales nothing and is rejected as meaningless.
  defp fetch_ratio(attrs) do
    numerator = attrs |> get_attr(:ratio_numerator) |> parse_positive_integer()
    denominator = attrs |> get_attr(:ratio_denominator) |> parse_positive_integer()

    case {numerator, denominator} do
      {p, q} when is_integer(p) and is_integer(q) -> normalize_ratio(p, q)
      _invalid -> {:error, :invalid_ratio}
    end
  end

  defp normalize_ratio(numerator, denominator) do
    gcd = Integer.gcd(numerator, denominator)

    case {div(numerator, gcd), div(denominator, gcd)} do
      {1, 1} -> {:error, :identity_ratio}
      pair -> {:ok, pair}
    end
  end

  # The ratio parts persist into int4 columns; anything beyond that range is
  # rejected here as :invalid_ratio instead of surfacing as a database
  # exception (E17 review, finding 4).
  @max_ratio_part 2_147_483_647

  defp parse_positive_integer(value)
       when is_integer(value) and value > 0 and value <= @max_ratio_part,
       do: value

  defp parse_positive_integer(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, ""} when int > 0 and int <= @max_ratio_part -> int
      _invalid -> nil
    end
  end

  defp parse_positive_integer(_other), do: nil

  ## Existing same-day rows (extend / conflict handling)

  # All split rows already stored for (security, date), portfolio preloaded
  # so rejections can name the event like the unique-index path does.
  defp existing_split_rows(%{security: security, date: date}) do
    Repo.all(
      from(t in Transaction,
        where: t.type == "split" and t.security_id == ^security.id and t.date == ^date,
        order_by: t.portfolio_id,
        preload: [:portfolio]
      )
    )
  end

  # A same-day row with a DIFFERENT normalized ratio is a conflicting
  # security-level event: quote consumers dedupe the fan-out rows by
  # (security, date, ratio), so two ratios on one day would corrupt every
  # adjusted read. Rejected outright (E17 review, finding 2).
  defp check_ratio_conflict(%{ratio: ratio}, existing) do
    case Enum.find(existing, &(normalized_row_ratio(&1) != ratio)) do
      nil -> :ok
      conflicting -> {:error, {:conflicting_split_ratio, conflicting}}
    end
  end

  # The security's splits, each by its own magnitude (2:1 and 1:2 both count
  # 2), multiply to at most 10^12 with the new one included: no real share
  # history comes near it, and past it a quantity or a value leaves what the
  # later reads compute (the IRR's float step first). The event on the same
  # day is the one being extended, never counted twice (E25 S4, G12).
  @max_cumulative_factor 1_000_000_000_000

  @doc "The bound on a security's splits taken together, each by its own magnitude."
  @spec max_cumulative_factor() :: pos_integer()
  def max_cumulative_factor, do: @max_cumulative_factor

  defp check_cumulative_factor(%{security: security, date: date, ratio: ratio}) do
    {numerator, denominator} =
      from(t in Transaction,
        where: t.type == "split" and t.security_id == ^security.id and t.date != ^date,
        distinct: [t.date],
        order_by: [t.date, t.id]
      )
      |> Repo.all()
      |> Enum.map(&normalized_row_ratio/1)
      |> Enum.concat([ratio])
      |> Enum.reduce({1, 1}, fn {p, q}, {n, d} -> {n * max(p, q), d * min(p, q)} end)

    if numerator <= @max_cumulative_factor * denominator,
      do: :ok,
      else: {:error, :cumulative_factor_out_of_range}
  end

  # Stored rows are normalized at write time, but rows created through the
  # generic ledger path may not be — normalize before comparing.
  defp normalized_row_ratio(%Transaction{split_ratio_numerator: p, split_ratio_denominator: q}) do
    gcd = Integer.gcd(p, q)
    {div(p, gcd), div(q, gcd)}
  end

  ## Preview

  defp build_preview(%{security: security, date: date, ratio: {p, q}} = params) do
    transactions = Ledger.list_transactions_for_security(security.id)
    {identical, conflicting} = partition_existing_rows(params)
    accounts = Projection.account_portfolios(transactions)
    before_by_account = positions_before(transactions, date)
    before = sum_by_portfolio(before_by_account, accounts)
    scaled = before_by_account |> scale_positions(params) |> sum_by_portfolio(accounts)

    # Portfolios that already carry the identical row are excluded from the
    # synthetic set: their booked row is in `transactions` already, so adding
    # a synthetic twin would double-scale the simulated current position
    # (E17 review, finding 3).
    already_booked_ids = Enum.map(identical, & &1.portfolio_id)

    current =
      simulate_current(
        Ledger.counts_as_of(transactions),
        params,
        positioned_ids(before) -- already_booked_ids,
        accounts
      )

    case preview_rows(transactions, before, scaled, current, already_booked_ids) do
      [] ->
        {:error, :no_position}

      rows ->
        {quotes_around, basis_check} = quote_basis_guard(security, date, {p, q})

        {:ok,
         %{
           security_id: security.id,
           date: date,
           ratio_numerator: p,
           ratio_denominator: q,
           warnings:
             warnings(transactions, date) ++
               divergence_warnings(rows) ++
               existing_row_warnings(identical, conflicting) ++
               basis_warnings(basis_check),
           quotes_around: quotes_around,
           quote_basis_check: basis_check,
           portfolios: rows
         }}
    end
  end

  # The stored same-day rows split into the identical event (re-preview /
  # extend) and conflicting-ratio rows (rejected on booking).
  defp partition_existing_rows(%{ratio: ratio} = params) do
    params
    |> existing_split_rows()
    |> Enum.split_with(&(normalized_row_ratio(&1) == ratio))
  end

  # Booking creates rows only for portfolios positioned at the effective
  # date; when no preview row is bookable the booking would fail with
  # :no_position — say so up front instead of diverging silently (E17
  # review, finding 5).
  defp divergence_warnings(rows) do
    if Enum.any?(rows, & &1.bookable), do: [], else: [:no_position_at_effective_date]
  end

  defp existing_row_warnings(identical, conflicting) do
    already = if identical == [], do: [], else: [:already_booked]
    conflict = if conflicting == [], do: [], else: [:conflicting_split_ratio]
    already ++ conflict
  end

  # ADR-0028 §2 misclassification guard: the preview renders the stored
  # closes around the effective date and checks the observed jump against the
  # per-row basis classification (a jump indicates raw, continuity an
  # adjusted mirror). A contradiction warns instead of silently adjusting; a
  # missing close on either side reports "insufficient" instead of implying a
  # clean check. The escape hatch for never-adjusting providers is the
  # per-security `treat_quotes_as_raw` override (named in the shells' copy).
  defp quote_basis_guard(security, date, ratio) do
    window = QuoteAdjustment.basis_check_window_days()

    quotes_around =
      security.id
      |> Quotes.range(Date.add(date, -window), Date.add(date, window))
      |> Enum.map(&Map.take(&1, [:date, :close, :source]))

    {quotes_around, QuoteAdjustment.basis_check(quotes_around, date, ratio, security)}
  end

  defp basis_warnings(%{status: :contradiction}), do: [:quote_basis_contradiction]
  defp basis_warnings(%{status: :insufficient_quotes}), do: [:insufficient_quotes_to_verify_basis]
  defp basis_warnings(_consistent), do: []

  # The split applies first within its day (start-of-day, ADR-0028 §3), so
  # the position it scales — and the one shown as "before" — derives from
  # the transactions dated strictly before the effective date.
  defp positions_before(transactions, date) do
    transactions
    |> Enum.filter(&(Date.compare(&1.date, date) == :lt))
    |> Positions.calculate()
  end

  defp scale_positions(by_account, %{ratio: ratio}) do
    Map.new(by_account, fn {key, quantity} ->
      {key, Projection.scale_quantity(quantity, ratio)}
    end)
  end

  defp sum_by_portfolio(by_account, accounts) do
    Enum.reduce(by_account, %{}, fn {{account_id, _security_id}, quantity}, acc ->
      case Map.get(accounts, account_id) do
        nil -> acc
        portfolio_id -> Map.update(acc, portfolio_id, quantity, &Decimal.add(&1, quantity))
      end
    end)
  end

  defp positioned_ids(by_portfolio) do
    for {portfolio_id, quantity} <- by_portfolio,
        not Decimal.equal?(quantity, @zero),
        do: portfolio_id
  end

  # The resulting current position replays the real transactions plus one
  # synthetic split row per portfolio the booking would create, so nested
  # cases (later trades, further splits) fold exactly like the ledger will
  # after booking. Its caller hands it the bookings dated up to today
  # (`Ledger.counts_as_of/2`), the cut the positions read takes, so a trade
  # dated ahead is in neither (ADR-0004, amendment of 2026-12-03).
  defp simulate_current(transactions, params, booked_portfolio_ids, accounts) do
    synthetic = Enum.map(booked_portfolio_ids, &synthetic_split(params, &1))

    (transactions ++ synthetic)
    |> Positions.calculate()
    |> sum_by_portfolio(accounts)
  end

  defp synthetic_split(%{security: security, date: date, ratio: {p, q}}, portfolio_id) do
    %{
      type: "split",
      date: date,
      portfolio_id: portfolio_id,
      security_id: security.id,
      split_ratio_numerator: p,
      split_ratio_denominator: q
    }
  end

  # One row per portfolio positioned at the effective date (the bookable
  # set) or currently — the latter so a preview against an already-adjusted
  # history (before 0 → after 0, current unchanged) stays visible next to
  # the before-history warning instead of erroring opaquely.
  defp preview_rows(transactions, before, scaled, current, already_booked_ids) do
    names = portfolio_names(transactions)

    (positioned_ids(before) ++ positioned_ids(current))
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.map(fn portfolio_id ->
      quantity_before = Map.get(before, portfolio_id, @zero)

      %{
        portfolio_id: portfolio_id,
        portfolio_name: Map.get(names, portfolio_id),
        quantity_before: quantity_before,
        quantity_after: Map.get(scaled, portfolio_id, @zero),
        current_position: Map.get(current, portfolio_id, @zero),
        # Booking creates a row only for portfolios positioned at the
        # effective date (E17 review, finding 5).
        bookable: not Decimal.equal?(quantity_before, @zero),
        # Booking skips portfolios that already carry the identical row
        # (extend semantics) — the shells mark those rows (E17 UX review,
        # finding 2).
        already_booked: portfolio_id in already_booked_ids
      }
    end)
  end

  defp portfolio_names(transactions) do
    for %{portfolio: %{id: id, name: name}} <- transactions, into: %{}, do: {id, name}
  end

  defp warnings(transactions, date) do
    case transactions do
      [earliest | _rest] when earliest.date != nil ->
        if Date.compare(date, earliest.date) == :lt,
          do: [:effective_date_before_history],
          else: []

      _empty ->
        []
    end
  end

  ## Booking

  defp positioned_portfolios(%{security: security, date: date}) do
    transactions = Ledger.list_transactions_for_security(security.id)
    accounts = Projection.account_portfolios(transactions)

    transactions
    |> positions_before(date)
    |> sum_by_portfolio(accounts)
    |> positioned_ids()
    |> Enum.sort()
    |> case do
      [] -> {:error, :no_position}
      portfolio_ids -> {:ok, portfolio_ids}
    end
  end

  # One insert-plus-journal per positioned portfolio: each step runs the
  # regular `Ledger.create_transaction/2` (validation + journal in a nested
  # transaction), so a failure on any row rolls the whole group back.
  defp insert_multi(actor, params, portfolio_ids) do
    Enum.reduce(portfolio_ids, Multi.new(), fn portfolio_id, multi ->
      Multi.run(multi, {:split, portfolio_id}, fn _repo, _changes ->
        Ledger.create_transaction(actor, row_attrs(params, portfolio_id), split_flow: true)
      end)
    end)
  end

  defp row_attrs(%{security: security, date: date, ratio: {p, q}}, portfolio_id) do
    %{
      type: "split",
      portfolio_id: portfolio_id,
      security_id: security.id,
      date: date,
      # A split has no cash leg; the row's currency is the security's own.
      currency_code: security.currency_code,
      split_ratio_numerator: p,
      split_ratio_denominator: q
    }
  end

  # A violation of the partial unique index (one split per portfolio,
  # security and day — write idempotency for retried timeouts, ADR-0028 §1)
  # is answered by naming the existing event; any other changeset error
  # surfaces unchanged.
  defp conflict_or_changeset_error(params, portfolio_id, changeset) do
    with true <- split_conflict?(changeset),
         %Transaction{} = existing <- existing_split(params, portfolio_id) do
      {:error, {:existing_split, existing}}
    else
      _not_a_conflict -> {:error, changeset}
    end
  end

  defp split_conflict?(changeset) do
    Enum.any?(changeset.errors, fn
      {:date, {_message, opts}} -> opts[:constraint_name] == @split_unique_index
      _other -> false
    end)
  end

  defp existing_split(%{security: security, date: date}, portfolio_id) do
    Repo.one(
      from(t in Transaction,
        where:
          t.type == "split" and t.portfolio_id == ^portfolio_id and
            t.security_id == ^security.id and t.date == ^date,
        preload: [:portfolio]
      )
    )
  end

  defp get_attr(attrs, field) do
    case Map.get(attrs, field) do
      nil -> Map.get(attrs, Atom.to_string(field))
      value -> value
    end
  end
end
