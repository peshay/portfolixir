defmodule Portfolixir.Imports.Applier do
  @moduledoc """
  Turns a parsed `Portfolixir.Imports.Preview` into committed ledger
  rows.

  All work happens inside a single `Repo.transaction/1`. If any entry
  hits a real error (invalid changeset, FK violation, …) the whole
  transaction rolls back and nothing is created.

  Idempotency: each entry receives a deterministic SHA-256
  `import_hash` derived from its stable identity (kind, date, security
  ISIN-or-name, quantity, the file's amount — a CSV row's Betrag even where
  it books its Gesamtpreis, ADR-0053 §3 —, PP account names, target
  portfolio id) by `Portfolixir.Imports.ImportHash`, injective since E25 S5
  (F36) with every stored hash still valid. The `transactions.import_hash`
  unique partial index rejects re-inserts; the applier counts those as
  `skipped_duplicates` and continues. The #533 economic key of a row that
  books other than its hash reads (a CSV row's Gesamtpreis beside its
  Betrag, a cash cell less a split-off refund, a JSON trade's price from its
  gross value) is checked under the hash's amount and price too (ADR-0053
  §4, A4), so a drifted re-export of a row booked before is skipped.

  The re-import contract (ADR-0050 §2–§6) fixes the order of the checks:

  - **Hash first** (§3). The content hash covers only file-side fields
    plus the portfolio, so it is computed before anything resolves. A row
    whose hash a transaction holds (layer `:hash`) or a merge retired
    (layer `:retired`, `retired_import_hashes`) is reported in
    `duplicate_entries` and triggers no security, cash or depot
    resolution, no creation and no insert.
  - **Preview decisions run from the mapping at apply start** (§3): every
    `{:existing, id}` security mapping of a key the file carries is
    executed before the first row — its `:record_isin_change` recorded —
    so it takes effect even when every row of its key is a hash hit.
    A `:create` mapping stays lazy: it creates on the first row that
    reaches it.
  - **Accounts are created lazily** (§4): a `create`-mapped or unmatched
    cash account or depot is materialized on the first row actually
    inserted, never up front. A choice whose rows are all skipped creates
    nothing, and the bucket tag touches exactly the accounts created.
  - **Accounts resolve by name, then by former name** (§4): a file name the
    mapping does not name resolves through
    `Portfolixir.Lifecycle.AccountNames.resolve/2`, the function the
    preview's prefill uses — the exact live name of the kind in the
    portfolio, then a former name. An ambiguous tier is refused when a row
    that passed the hash check needs the name (`{:ambiguous_account_name,
    kind, name, ids}`), never guessed.
  - **The account-identity lock first** (§4): both apply paths take the
    portfolio's `AccountNames.lock_identity/2` right after the portfolio is
    known, before any row is read for update or inserted, so an import keeps
    the lock order of every other writer of account names (the advisory lock,
    then row locks) and a concurrent rename waits instead of deadlocking.
    The ISIN write locks of the whole file follow it at once, in ascending
    key order (#1287), so another import or an ISIN change of the same ISINs
    queues there too.
  - **The mapping is revalidated and remembered at apply start** (§4, §10):
    an `{:existing, id}` account that has gone since the preview aborts with
    `{:resolution_diverged, %{kind, name, id, merged_into}}` (the survivor
    when a merge record names one); then every `{:existing, id}` choice whose
    file name differs from the account's is remembered as a former name of
    it (`remember`, on by default per name), reported in `remembered_names`.
  - **Internal transfers are void** (§5): a `cash_transfer` or
    `security_transfer` whose two legs resolve to one account is skipped
    unconditionally and reported in `internal_transfers`, never an abort.
  - **The in-run collapse key is scoped by the file's account names**
    (§6): `{dedup_key, time, pp_portfolio_name, pp_account_name,
    pp_counter_portfolio_name, pp_counter_account_name}`.
  - **A row behind a restated anchor is reported** (§2's third limit, §7
    step 4): a cash merge restates both accounts' balance anchors to the
    combined balance, so a row this import books on such an account dated
    on or before the first anchor at or after it — when a merge restated
    that anchor — is inserted, the anchor absorbs its amount, and the row
    is listed in `behind_restated_anchor` with the anchor.

  `already_imported` counts the skipped duplicates per layer (`:hash`,
  `:retired`, `:economics`); `reimport_counts/3` is the same count before
  the apply, per file account and depot name, for the preview — and per
  security key (`securities`), on the hash layers alone, so the preview can
  tell a security decision the apply never reaches (#923); with the file's
  names unknown to the stored history (`unseen_names`, the amendment of
  2026-10-07 to §2, #904), which the preview does not prefill until the
  refined pass releases them (the amendment of 2026-10-09, #1195).

  Behavior:

  - Resolves securities through the full ADR-0029 §2 stable-identity
    ladder (`Portfolixir.Imports.SecurityResolver`): ISIN — current
    first, then the §3 former-ISIN aliases —, WKN, ticker+currency,
    name+currency, all in catalog normal form. Missing securities are
    created from the entry's `security` ref; the journaled create path
    rejects an ISIN recorded as a former ISIN (bidirectional guard).
  - **Fails closed** (§2): entries the ladder flags — an ambiguous tier,
    a stronger-identifier veto / cross-tier conflict, or a creation that
    would strand strategy configuration (config-at-risk) — are reported
    in `unresolved_entries` (mirroring `skipped_entries`) and neither
    auto-created nor auto-matched. They are resolvable only via explicit
    per-entry `security_mappings` (`:create` acknowledgment,
    `{:existing, id}` remap, or `{:existing, id, :record_isin_change}`
    which records the journaled §3 ISIN change in the same import
    transaction). No API imports route exists today; this contract lives
    here so any future route inherits it.
  - **Preview→apply revalidation** (§2): when `approved_resolutions` is
    given, every non-overridden entry's ladder outcome is recomputed
    inside the import transaction against a pristine index snapshot and
    the whole apply aborts with `{:error, {:resolution_diverged, key}}`
    when it differs from what was approved — previews live for hours,
    consent must not go stale.
  - **N:1 resolution** (§2): several file rows may resolve to one
    security (old + new ISIN of one paper); rows collapsing to an
    identical resolved dedup key *and* intraday time within one apply
    run are deduplicated and surfaced in `collapsed_duplicates`, never
    double-inserted. Two same-day bookings distinct only by time keep
    importing separately.
  - Resolves cash accounts and depots by name, then by former name,
    *within the chosen portfolio*. Missing ones are created with their first
    inserted row, through the name guard.
  - Inserts one ledger row per entry, branching by kind.
  - Skips degenerate rows that can never form a valid transaction — a
    cash kind with a zero or missing gross_amount (e.g. a 0 EUR tax
    line, or an amount the column rounds to 0), or a kind no export carries (a balance anchor or a split,
    ADR-0050 §1) — recording each in `skipped_entries` with its row and a
    reason instead of aborting the whole import (#482). Genuine
    changeset/FK errors still roll the whole transaction back.
  - Reports created/skipped/error counts in the final result.

  Matching never mutates matched master data; the only in-transaction
  master-data write is the explicitly requested `:record_isin_change`.
  """

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.IdentifierAliases
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Fx
  alias Portfolixir.Fx.RateSync
  alias Portfolixir.Imports.DedupKey
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.ImportHash
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.SecurityResolver
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Lifecycle.MergeRecord
  alias Portfolixir.Lifecycle.RetiredImportHash
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias Portfolixir.Repo

  # An apply, and the dry run the preview counts with, hold one transaction
  # for the whole file: DBConnection's default 15 s checkout would cap them at
  # a few thousand new rows (the closing act, EH-1). The row cap bounds the
  # work; this bounds the wait.
  @transaction_timeout :timer.minutes(10)

  @doc "How long one apply (or its dry run) may hold its transaction, in ms."
  @spec transaction_timeout() :: pos_integer()
  def transaction_timeout, do: @transaction_timeout

  # The portfolio id no portfolio has (ids start at 1): the dry run of a
  # preview before the first import runs against it, an empty portfolio,
  # for the amounts the first confirm books (Sprint 35 P3).
  @no_portfolio 0

  # Security review 2026-10-12, H53: the dry run never waits for a lock. A
  # lock its reads would have to wait for (a table rebuilt by a migration,
  # say) stops it after this long, and the counts stay on the hash layers.
  @dry_run_lock_wait "1s"

  import Ecto.Query

  defmodule Result do
    @moduledoc false
    defstruct created_securities: 0,
              created_security_ids: [],
              resolved_security_ids: [],
              alias_matches: [],
              security_overrides: [],
              unresolved_entries: [],
              collapsed_duplicates: [],
              created_cash_accounts: 0,
              created_cash_account_ids: [],
              created_securities_accounts: 0,
              created_securities_account_ids: [],
              created_transactions: 0,
              skipped_duplicates: 0,
              skipped_entries: [],
              duplicate_entries: [],
              # ADR-0050 §3: the skipped duplicates counted per layer.
              already_imported: %{hash: 0, retired: 0, economics: 0},
              # ADR-0050 §5: transfers whose two legs resolve to one account.
              internal_transfers: [],
              # ADR-0050 §4: what remembering each remapped file name did —
              # :appended, {:moved, from_id} or {:not_offered, live_on_id}.
              remembered_names: [],
              # ADR-0050 §2, §7 step 4: rows inserted on an account on or
              # before an anchor a cash merge restated, which absorbs them.
              behind_restated_anchor: [],
              # Board 07 ⑨ (#1178): the portfolio record this import created
              # (`%{id, name, base_currency_code}`), or nil.
              created_portfolio: nil,
              # Board 07 ⑨ (#962): per file name the prefill resolved through
              # a former name (ADR-0050 §4), the account it reached and how
              # many bookings this import made through it
              # (`%{kind, name, account_id, count}`), and how many bookings
              # in all.
              former_name_matches: [],
              former_name_bookings: 0,
              # ADR-0050 as amended on 2026-11-01 (#1313): rows held back
              # because another portfolio already holds their content hash,
              # each `%{row, portfolio_id}`; booked only when the apply's
              # `include_portfolios` names that portfolio.
              held_back_entries: []

    @type t :: %__MODULE__{}
  end

  @type portfolio_choice ::
          {:existing, integer()}
          | {:create, %{name: String.t(), base_currency_code: String.t()}}

  @type account_choice ::
          {:existing, integer()} | {:create, String.t()}

  @type depot_mapping :: %{
          required(:target) => account_choice(),
          required(:cash) => String.t() | account_choice()
        }

  @typedoc """
  Explicit per-entry security decision (ADR-0029 §2), keyed by
  `Portfolixir.Imports.SecurityResolver.key/1`: acknowledge a creation,
  remap onto an existing security, or remap and record the entry's ISIN as
  a journaled §3 ISIN change in the same transaction.
  """
  @type security_mapping ::
          :create | {:existing, integer()} | {:existing, integer(), :record_isin_change}

  @typedoc "The preview's approved ladder baseline for non-overridden entries."
  @type approved_resolution :: {:matched, integer()} | :create

  @typedoc """
  The reference key the apply addresses a security decision by
  (`SecurityResolver.key/1`). A test seam only, so the fail-closed refusal of
  a key standing for two references (E25 S5, F36) can be driven: the key is
  injective up to its 128-bit digest, and neither the page nor the API sets it.
  """
  @type security_key :: (SecurityResolver.ref() -> String.t())

  @typedoc """
  The other portfolios whose already-imported rows the apply books anyway
  (ADR-0050 as amended on 2026-11-01, #1313): a row whose content hash
  another portfolio holds is held back unless that portfolio is named here.
  """
  @type include_portfolios :: [integer()]

  @type apply_params :: %{
          required(:portfolio_id) => integer(),
          optional(:include_portfolios) => include_portfolios(),
          optional(:default_currency_code) => String.t(),
          optional(:security_mappings) => %{String.t() => security_mapping()},
          optional(:approved_resolutions) => %{String.t() => approved_resolution()},
          optional(:security_key) => security_key()
        }

  @typedoc """
  The per-name "remember" of the mapping (ADR-0050 §4), **on by default**: a
  file name absent here, or `true`, is remembered as a former name of the
  `{:existing, id}` account it is mapped onto; `false` keeps the remap to this
  import.
  """
  @type remember :: %{
          optional(:cash_accounts) => %{String.t() => boolean()},
          optional(:depots) => %{String.t() => boolean()}
        }

  @type mapped_apply_params :: %{
          optional(:portfolio) => portfolio_choice(),
          required(:cash_accounts) => %{String.t() => account_choice()},
          required(:depots) => %{String.t() => depot_mapping()},
          optional(:remember) => remember(),
          optional(:include_portfolios) => include_portfolios(),
          optional(:bucket_tag) => String.t() | nil,
          optional(:default_currency_code) => String.t(),
          optional(:security_mappings) => %{String.t() => security_mapping()},
          optional(:approved_resolutions) => %{String.t() => approved_resolution()},
          optional(:security_key) => security_key()
        }

  @spec apply(Preview.t(), apply_params() | mapped_apply_params()) ::
          {:ok, Result.t()} | {:error, term()}
  # Mapping-driven path: the LiveView maps cash accounts and depots
  # explicitly and hands the resolver this struct. Without an explicit
  # `:portfolio` choice the import binds to the deterministic internal
  # default portfolio (ADR-0024) — the user never picks one. An optional
  # `:bucket_tag` names the tag-dimension bucket assigned to the accounts
  # this import CREATES (nil/blank skips tagging; existing-mapped accounts
  # keep their tags untouched).
  def apply(%Preview{entries: entries}, %{cash_accounts: _, depots: _} = params) do
    params = resolve_default_portfolio(params)
    default_currency = Map.get(params, :default_currency_code, "EUR")
    bucket_tag = normalize_bucket_tag(Map.get(params, :bucket_tag))
    flat_entries = Entry.flatten(entries)
    cash_currencies = cash_currencies_by_pp_name(flat_entries)

    Repo.transaction(
      fn ->
        with {:ok, portfolio_id, result} <-
               resolve_portfolio(
                 Map.get(params, :portfolio),
                 %Result{created_portfolio: Map.get(params, :created_portfolio)}
               ),
             :ok <- AccountNames.lock_identity(portfolio_id),
             :ok <- lock_file_isins(flat_entries, params),
             {:ok, cash_plan} <-
               plan_mapped_cash(params.cash_accounts, cash_currencies, default_currency),
             {:ok, depot_plan} <- plan_mapped_depots(params.depots, params.cash_accounts),
             :ok <- revalidate_mapped_accounts(params, portfolio_id),
             former = former_name_routes(flat_entries, params, portfolio_id),
             state =
               portfolio_id
               |> base_state(default_currency, params, result)
               |> Map.merge(cash_plan)
               |> Map.merge(depot_plan)
               |> put_held_back(flat_entries, params),
             {:ok, state} <- remember_mapped_names(state, params),
             state = resolve_unmapped_names(state, flat_entries),
             {:ok, state} <- execute_security_mappings(flat_entries, state),
             {:ok, final_state} <- reduce_entries(flat_entries, state),
             final_state = record_former_name_matches(final_state, flat_entries, former),
             {:ok, final_result} <- apply_bucket_tag(bucket_tag, final_state.result) do
          final_result
        else
          {:error, reason} -> Repo.rollback(reason)
        end
      end,
      timeout: @transaction_timeout
    )
    |> enrich_after_commit()
  end

  # Original auto-resolve path: kept for the JSON-API entry point and
  # the existing applier_test.exs suite. Resolves every file name by live
  # name, then former name (ADR-0050 §4), and creates missing securities,
  # cash accounts and depots inside the chosen portfolio with the PP
  # names verbatim, each with its first inserted row. Depots without an
  # explicit cash account fall back to the first cash account in the
  # portfolio (matching counter_depot behaviour before mapping was
  # introduced).
  def apply(%Preview{entries: entries}, %{portfolio_id: portfolio_id} = params)
      when is_integer(portfolio_id) do
    default_currency = Map.get(params, :default_currency_code, "EUR")
    flat_entries = Entry.flatten(entries)

    Repo.transaction(
      fn ->
        case run_auto(flat_entries, portfolio_id, default_currency, params, false) do
          {:ok, final_state} -> final_state.result
          {:error, reason} -> Repo.rollback(reason)
        end
      end,
      timeout: @transaction_timeout
    )
    |> enrich_after_commit()
  end

  # The auto-resolving apply's body, inside the caller's transaction: every
  # unmapped name resolved as the preview's prefill resolves it, every row
  # judged in file order. `simulate?` is the preview's dry run (H53): it
  # takes no lock and writes nothing, and every security, account and
  # booking the run would create is kept in memory instead, under a negative
  # id no stored row has, so the file's later rows resolve and are judged
  # against it as the apply's own run judges them.
  defp run_auto(flat_entries, portfolio_id, default_currency, params, simulate?) do
    unless simulate? do
      :ok = AccountNames.lock_identity(portfolio_id)
      :ok = lock_file_isins(flat_entries, params)
    end

    former = if simulate?, do: %{}, else: former_name_routes(flat_entries, params, portfolio_id)

    state =
      base_state(portfolio_id, default_currency, params, %Result{})
      |> Map.merge(%{simulate: simulate?})
      |> Map.merge(%{
        cash_by_name: %{},
        pending_cash: %{},
        depot_by_name: %{},
        pending_depots: %{}
      })
      |> resolve_unmapped_names(flat_entries)
      |> put_held_back(flat_entries, params)

    with {:ok, state} <- execute_security_mappings(flat_entries, state),
         {:ok, final_state} <- reduce_entries(flat_entries, state),
         do: {:ok, record_former_name_matches(final_state, flat_entries, former)}
  end

  # #1287 (security review 2026-10-12, H53): the ISIN write locks of the
  # whole file, taken once, right after the account-identity lock and before
  # the catalog is read or any row is locked: the key of each security whose
  # ISIN change the mapping records, then every ISIN the file's security
  # references carry, in ascending key order
  # (`IdentifierAliases.lock_security_isin_writes/3`, the order every ISIN
  # writer keeps). A security the run creates, and an ISIN change it records,
  # take their locks again, which the transaction already holds. Taken row by
  # row instead, after the bookings before it, the lock closed a cycle with
  # another import or an ISIN change. A mapping whose id is no integer is
  # left to `execute_security_mapping/4`, which refuses it as invalid.
  defp lock_file_isins(flat_entries, params) do
    changed =
      for {_key, {:existing, id, :record_isin_change}} <-
            Map.get(params, :security_mappings, %{}),
          is_integer(id),
          do: id

    isins = for entry <- flat_entries, %{isin: isin} <- file_ref(entry), do: isin
    {:ok, :locked} = IdentifierAliases.lock_security_isin_writes(Repo, changed, isins)
    :ok
  end

  # What the apply would do with every row, under the preview's prefill,
  # without writing anything (ADR-0050 §2–§5; the L3–L5 review round, F2):
  # the auto-resolving apply simulated in a read-only transaction that always
  # rolls back, answering each row's outcome in file order — `:inserted`,
  # `:collapsed`, `{:duplicate, layer}`, `:internal_transfer`, `:skipped` or
  # `{:unresolved, key, reason}`. `:error` when the run stops (an ambiguous
  # name, a refused write), when a writer of the portfolio's account names is
  # in flight, when a read would wait for a lock, or when the database gives
  # up on it (a lost or timed out connection): the counts then fall back to
  # the hash layers.
  #
  # Security review 2026-10-12, H53: a preview that is only being looked at
  # holds no lock another writer waits for. The run takes neither the
  # account-identity lock nor the ISIN write lock, inserts nothing (so no
  # trigger takes the import-hash lock), and reads the currencies without a
  # row lock; the database refuses any write it would still send.
  #
  # The one run answers both: each row's outcome in file order, and the
  # economic keys each row past the hash layer reached (`economic_keys/2`,
  # ADR-0053 A12), so a page that refines its counts and lists the
  # correction simulates the file once.
  #
  # With `mapping` (the operator's account and security choices, in the
  # mapped apply's shape; board 07 ②, pick N20 A, #1180) the run binds every
  # name the mapping names as the mapped apply binds it, and the rest as the
  # prefill resolves them, so the preview's count after a choice is what the
  # confirm skips and books.
  defp simulate(flat_entries, portfolio_id, mapping \\ nil, include \\ [])

  defp simulate(_flat_entries, nil, _mapping, _include), do: :error

  defp simulate(flat_entries, portfolio_id, mapping, include) do
    fn ->
      with :ok <- open_dry_run(portfolio_id),
           {:ok, final_state} <- run_dry(flat_entries, portfolio_id, mapping, include) do
        Repo.rollback(
          {:dry_run, Enum.reverse(final_state.outcomes), final_state.economic_keys,
           Enum.reverse(final_state.booked)}
        )
      else
        _stopped -> Repo.rollback(:stopped)
      end
    end
    |> Repo.transaction(timeout: @transaction_timeout)
    |> case do
      {:error, {:dry_run, outcomes, keys, booked}} -> {:ok, outcomes, keys, booked}
      _stopped -> :error
    end
  rescue
    DBConnection.ConnectionError -> :error
    # A lock the dry run would wait for, or a write it would send.
    Postgrex.Error -> :error
  end

  defp run_dry(flat_entries, portfolio_id, nil, include) do
    params = %{portfolio_id: portfolio_id, include_portfolios: include}
    run_auto(flat_entries, portfolio_id, "EUR", params, true)
  end

  # The mapped apply's own planning (`plan_mapped_cash/3`,
  # `plan_mapped_depots/2`) over the operator's choices, then the
  # auto-resolving run's body for every name they leave open. It remembers
  # no name and records no ISIN change: neither changes which account or
  # security a row resolves onto, and the dry run writes nothing.
  defp run_dry(flat_entries, portfolio_id, mapping, include) do
    cash_mapping = Map.get(mapping, :cash_accounts, %{})

    params = %{
      portfolio_id: portfolio_id,
      include_portfolios: include,
      security_mappings:
        Map.new(Map.get(mapping, :security_mappings, %{}), fn
          {key, {:existing, id, :record_isin_change}} -> {key, {:existing, id}}
          other -> other
        end)
    }

    with {:ok, cash_plan} <-
           plan_mapped_cash(cash_mapping, cash_currencies_by_pp_name(flat_entries), "EUR"),
         {:ok, depot_plan} <- plan_mapped_depots(Map.get(mapping, :depots, %{}), cash_mapping) do
      state =
        base_state(portfolio_id, "EUR", params, %Result{})
        |> Map.merge(%{simulate: true})
        |> Map.merge(cash_plan)
        |> Map.merge(depot_plan)
        |> resolve_unmapped_names(flat_entries)
        |> put_held_back(flat_entries, params)

      with {:ok, state} <- execute_security_mappings(flat_entries, state),
           do: reduce_entries(flat_entries, state)
    end
  end

  # The dry run's transaction is read-only and waits for no lock. Where a
  # writer of the portfolio's account names holds their lock (a rename, a
  # merge, an apply), the dry run does not take it, as the apply does, but
  # stops at once: its counts would read the names mid-change.
  defp open_dry_run(portfolio_id) do
    Repo.query!("SET TRANSACTION READ ONLY")
    Repo.query!("SET LOCAL lock_timeout = '#{@dry_run_lock_wait}'")

    %{rows: [[free?]]} =
      Repo.query!(
        """
        SELECT NOT EXISTS (
          SELECT 1 FROM pg_locks
          WHERE locktype = 'advisory' AND granted AND objsubid = 2
            AND database = (SELECT oid FROM pg_database WHERE datname = current_database())
            AND classid::bigint = $1 AND objid::bigint = $2
            AND pid <> pg_backend_pid())
        """,
        [AccountNames.lock_key(), AccountNames.lock_portfolio_key(portfolio_id)]
      )

    if free?, do: :ok, else: :error
  end

  @doc """
  The economic keys the apply would reach for each row of `preview` that no
  stored content hash holds, under the preview's prefill (ADR-0053 A12,
  #1205): `%{{source_row, companion_index} => [%{booked: key, old: key |
  nil}, ...]}`, every key the apply's pre-import check asks for the row.
  `booked` is the key of the booking as the file reads it today and, where
  it differs, `old` the key under A4's old reading (the hash's amount as the
  cash, a JSON trade's hash price as the price). The first element reads the
  row with the security it names; an interest row that names one has a
  second, the same two keys with no security, which a coupon imported before
  the importer kept its bond holds (ADR-0051's amendment of 2026-10-09,
  point 4). Judged by the same rolled-back
  run as the dry run of `reimport_counts/3`; a row whose account or
  security does not exist yet carries a placeholder that matches nothing.
  `:error` without a portfolio, or when the run stops. Writes nothing.
  """
  @spec economic_keys(Preview.t(), integer() | nil) :: {:ok, map()} | :error
  def economic_keys(%Preview{}, nil), do: :error

  def economic_keys(%Preview{entries: entries}, portfolio_id) when is_integer(portfolio_id) do
    # The same read-only, lock-free simulation as `reimport_counts/3`'s (H53).
    case entries |> Entry.flatten() |> simulate(portfolio_id) do
      {:ok, _outcomes, keys, _booked} -> {:ok, keys}
      :error -> :error
    end
  end

  @doc """
  `economic_keys/2` for the import correction's confirm
  (`Portfolixir.Imports.Correction.apply/3`, ADR-0053 A12, #1205), read
  inside the caller's transaction, which already holds the portfolio's
  account-identity lock (`Lifecycle.AccountNames.lock_identity/2`). The
  lock-free simulation stops when another writer holds that lock (H53),
  which suits a preview but would silently cut a confirmed correction down
  to its hash hits; under the lock no writer of the account names is in
  flight, and the names the keys resolve cannot change before the confirm
  writes. The same simulated run (`simulate?`: nothing is inserted, what
  the run would create is kept in memory); it takes no lock of its own and
  writes nothing. `:error` when the run stops (an ambiguous name).
  """
  @spec economic_keys_in_transaction(Preview.t(), integer()) :: {:ok, map()} | :error
  def economic_keys_in_transaction(%Preview{entries: entries}, portfolio_id)
      when is_integer(portfolio_id) do
    true = Repo.in_transaction?()

    case run_auto(
           Entry.flatten(entries),
           portfolio_id,
           "EUR",
           %{portfolio_id: portfolio_id},
           true
         ) do
      {:ok, final_state} -> {:ok, final_state.economic_keys}
      {:error, _stopped} -> :error
    end
  end

  @doc """
  The already-imported counts of a parsed preview, before any apply (ADR-0050
  §3): every row classified by the first check the applier would run on it —
  `:unimportable` (a cash kind without a positive amount, or a kind no export
  carries), `:hash` (a
  transaction holds its content hash), `:retired` (a merge retired it) or
  `:new` — in `total`, and again per file cash-account name (`cash_accounts`)
  and per file depot name (`depots`), where a row counts under every name it
  carries on either leg, and per security key (`securities`, below), on the
  hash layers alone. Read-only; the hash names `portfolio_id`, and without
  one every importable row is new.

  A tax refund split off a row counts by its own hashes, as the apply judges
  it, and `:unimportable` with a row that is (E25 S5, F37). A row repeating
  an earlier row of the same file exactly (the same content hash) counts
  `:hash`: the apply skips it on that layer once the first copy is booked,
  or on whatever later layer skipped the first. A row counted
  `:new` by its hash is then judged the way the apply judges it, under the
  preview's prefill (live name, then former name): the auto-resolving apply
  is simulated in a read-only transaction that always rolls back, keeping
  what it would create in memory and taking no lock another writer waits
  for (security review 2026-10-12, H53), and a row it skips as an equal
  economic booking or an in-run collapse counts `:economics`, a transfer
  whose two legs resolve to one account `:internal_transfer`. So a drifted
  re-export after a merge counts nothing `:new`. Where that run stops (a
  name the prefill finds ambiguous, a writer of the portfolio's account
  names in flight, a read that would wait for a lock), or with
  `dry_run: false`, the hash layers stand alone.
  A row still `:new` may be skipped by a decision the operator makes in the
  preview (a security choice, another account); an account whose rows are
  none of them `:new` is never created.

  `securities` counts the rows again per security reference of the file,
  keyed as `SecurityResolver.resolution_plan/2` keys its rows
  (`SecurityResolver.key/1` of the entry's effective reference), on the hash
  layers alone (#923): an unimportable line, a held hash, a retired one and
  a repeat of an earlier row of the file under the same key are what the
  apply skips before it resolves any security (§3), so a key with nothing
  else is one whose decision the apply never uses
  (`SecurityResolver.resolves_nothing?/1`). A repeat whose first copy sits
  under another key counts `:new`: that copy may be skipped on a later layer
  and leave the repeat to resolve its own key. The dry run's `:economics`
  and `:internal_transfer` are judged on resolved ids, after the ladder, and
  never count there; such a row stays `:new` under its security.

  `unseen_names` lists the file's cash-account and depot names **unknown to
  the stored history** (ADR-0050 §2's first limit, the amendment of
  2026-10-07, #904): a name none of whose rows has a content hash a live
  transaction or a retired hash holds, while another name of the file, in
  this portfolio, has a row that does. Such a name is typically one renamed
  in Portfolio Performance: names are hash inputs, so every row under it
  misses, and the preview must not prefill it. Only the stored hashes arm
  the probe — a repeat inside the file holds nothing yet. The refined pass
  (the amendment of 2026-10-09, #1195) then releases a name every importable
  row of which the dry run judges already booked on its resolution (none
  `:new`, none an internal transfer): the economic key cannot see a name,
  but it carries the accounts a row resolves onto, and a name the stored
  history never saw resolves onto an account the run would create, whose
  rows count new. A former name vouches for nothing on its own. A dry run
  that stops releases nothing, so the first pass (`dry_run: false`) and a
  stopped refined pass name the same; the refined pass never names one the
  first pass did not. Names compare as the file wrote them, exactly (the
  parsers trim surrounding whitespace; #973). A file with no hit at all
  names nothing.

  With `economic_keys: true` the answer also carries `economic_keys`, what
  `economic_keys/2` answers, taken from the same simulated run (`:error`
  when it stopped or with `dry_run: false`): the Imports page lists the
  correction's rows matched by their figures from the run that refines its
  counts, and simulates the file once (ADR-0053 A12, #1205).

  With `mapping:` (`:cash_accounts`, `:depots` and `:security_mappings` in
  the mapped apply's shape) the dry run binds the names it names as `apply/2`
  under that mapping binds them (board 07 ②, pick N20 A, #1180): the
  preview's count after the operator's choice is what the confirm skips and
  books. Every name it leaves open resolves as the prefill does.

  `amounts` says what the confirm books (Sprint 35 P3; the security triage
  of 2026-11-11, N-03 and its D-3): `{:ok, book_amounts()}` from the dry
  run's own bookings, the rows it would write under the same mapping, so
  never one already imported, held back, collapsed or an internal
  transfer; `:error` with `dry_run: false` or a dry run that stopped,
  because the hash layers alone would count rows the confirm skips. Before
  the first import (no portfolio) the amounts come from the same run
  against an empty portfolio. Its sums are the ledger's cash moved by the
  confirm, per cash account and per kind and currency
  (`Portfolixir.Imports.PreviewAmountsTest`).
  """
  @spec reimport_counts(Preview.t(), integer() | nil, keyword()) :: %{
          optional(:economic_keys) => {:ok, map()} | :error,
          total: layer_counts(),
          cash_accounts: %{String.t() => layer_counts()},
          depots: %{String.t() => layer_counts()},
          securities: %{String.t() => layer_counts()},
          unseen_names: unseen_names(),
          held_back: [held_back_group()],
          amounts: {:ok, book_amounts()} | :error
        }
  def reimport_counts(%Preview{entries: entries}, portfolio_id, opts \\ []) do
    flat_entries = Entry.flatten(entries)
    include = include_portfolios(Keyword.get(opts, :include_portfolios, []))
    hits = cross_portfolio_hits(flat_entries, portfolio_id)
    hash_layers = hold_back(row_layers(flat_entries, portfolio_id), hits, include)

    # `dry_run: false` counts on the hash layers alone: one read, where the
    # dry run costs what the apply costs (the Imports view shows these first
    # and refines them in the background, the closing act, EH-1).
    dry_run? = Keyword.get(opts, :dry_run, true)
    mapping = Keyword.get(opts, :mapping)

    simulation =
      if dry_run?,
        do: simulate(flat_entries, portfolio_id, mapping, include),
        else: :error

    outcomes =
      case simulation do
        {:ok, outcomes, _keys, _booked} when length(outcomes) == length(flat_entries) ->
          {:ok, outcomes}

        _stopped ->
          :error
      end

    layers =
      case outcomes do
        {:ok, outcomes} ->
          Enum.zip_with(hash_layers, outcomes, fn {layer, key}, outcome ->
            {later_layer(layer, outcome), key}
          end)

        :error ->
          hash_layers
      end

    empty = %{
      hash: 0,
      retired: 0,
      unimportable: 0,
      economics: 0,
      internal_transfer: 0,
      held_back: 0,
      new: 0
    }

    judged = judge_rows(flat_entries, layers)

    counts =
      judged
      |> Enum.reduce(%{total: empty, cash_accounts: %{}, depots: %{}}, fn {entry, layer}, acc ->
        count_row(acc, entry, layer, empty)
      end)

    # A repeat counts as a hit under its security only after a copy under the
    # same key: the hash names a security by its ISIN, the key by every
    # identifier, and a first copy under another key may be skipped on a
    # later layer, leaving the repeat to resolve its own key.
    security_keys = Enum.map(flat_entries, &security_key/1)

    securities =
      flat_entries
      |> judge_rows(
        Enum.zip_with(hash_layers, security_keys, fn {layer, hash}, key ->
          {layer, {hash, key}}
        end)
      )
      |> Enum.zip(security_keys)
      |> Enum.reduce(%{}, fn {{_entry, layer}, key}, acc ->
        count_security(acc, key, layer, empty)
      end)

    unseen =
      case outcomes do
        {:ok, _outcomes} -> release_booked(unseen_names(flat_entries, hash_layers), judged)
        :error -> unseen_names(flat_entries, hash_layers)
      end

    counts
    |> Map.put(:securities, securities)
    |> Map.put(:unseen_names, unseen)
    |> Map.put(:held_back, held_back_groups(judged, hits, include))
    |> Map.put(
      :amounts,
      amounts(simulation, dry_run?, portfolio_id, fn ->
        simulate(flat_entries, @no_portfolio, mapping, include)
      end)
    )
    |> put_economic_keys(simulation, Keyword.get(opts, :economic_keys, false))
  end

  # Sprint 35 P3 (N-03's second half, D-3 of the security triage of
  # 2026-11-11; board ux-design-2026-12-04-sprint35/01, variant A): what the
  # confirm books, from the dry run's own bookings — the rows it would
  # write, so never one already imported, held back, collapsed or an
  # internal transfer. Without a dry run (`dry_run: false`, or one that
  # stopped) no amount is stated: a figure from the hash layers alone would
  # count rows the confirm skips. Before the first import there is no
  # portfolio, and the dry run of the counts does not run (they stay on the
  # hash layers, as documented above); the amounts come from the same run
  # against an empty portfolio, which is what the confirm books into.
  defp amounts({:ok, _outcomes, _keys, booked}, _dry_run?, _portfolio_id, _run),
    do: {:ok, book_amounts(booked)}

  defp amounts(:error, true, nil, run) do
    case run.() do
      {:ok, _outcomes, _keys, booked} -> {:ok, book_amounts(booked)}
      :error -> :error
    end
  end

  defp amounts(_stopped, _dry_run?, _portfolio_id, _run), do: :error

  # The table's order of the kinds: the trades, the income, the flows, then
  # the bookings that move only shares (board 01 A).
  @amount_kinds ~w(buy sell dividend deposit removal interest fee tax tax_refund
                   cash_transfer inbound_delivery outbound_delivery security_transfer)

  @typedoc """
  What the confirm books, as `reimport_counts/3`'s `amounts` states it:
  per kind and currency (`kinds`) the count of bookings, the sum of the cash
  they move and the largest single amount (largest by its absolute value,
  signed as the booking moves its account, the first in file order on a
  tie), and per file cash-account name (`cash_accounts`, keyed as the
  counts are) how today's balance read of the account it resolves to
  moves, per currency: `Ledger.cash_balance_move/3` over the account's
  stored bookings and the ones the confirm books on it under that name,
  both cut at today — the figure the operator holds against the bank
  statement. Where it differs from the cash the bookings themselves move,
  `balance_causes` (same keys) says why: `booked` the sum of the cash legs
  `effects/1` puts on the account, `absorbed` the part a set balance
  (ADR-0009) dated on or after the rows absorbs, `anchored_on` the date of
  the account's latest set balance (nil without one), and `ahead` the part
  dated after today, which counts from its date (ADR-0004, amendment of
  2026-12-03); `booked` is always `absorbed + ahead + ` the account figure.
  Every amount is `Ledger.Projection`'s: a row's is `cash_amount/1` (the
  history's Betrag), a transfer moves both its names. A kind that moves no
  cash (a delivery, a security transfer) has a row with `currency`, `sum`
  and `largest` nil. Amounts are never added across currencies.
  """
  @type book_amounts :: %{
          kinds: [
            %{
              kind: String.t(),
              currency: String.t() | nil,
              count: pos_integer(),
              sum: Decimal.t() | nil,
              largest: Decimal.t() | nil
            }
          ],
          cash_accounts: %{String.t() => %{String.t() => Decimal.t()}},
          balance_causes: %{
            String.t() => %{
              String.t() => %{
                booked: Decimal.t(),
                absorbed: Decimal.t(),
                anchored_on: Date.t() | nil,
                ahead: Decimal.t()
              }
            }
          }
        }

  defp book_amounts(booked) do
    kinds =
      booked
      |> Enum.reduce(%{}, fn {_entry, transaction}, acc ->
        amount = Projection.cash_amount(transaction)
        currency = if amount, do: transaction.currency_code
        first = %{count: 1, sum: amount, largest: amount}
        Map.update(acc, {transaction.type, currency}, first, &add_amount(&1, amount))
      end)
      |> Enum.map(fn {{kind, currency}, row} ->
        Map.merge(row, %{kind: kind, currency: currency})
      end)
      |> Enum.sort_by(&{kind_rank(&1.kind), &1.currency || ""})

    # Per file name, currency and the account the name resolves to: the
    # rows the confirm books there, and the cash their legs put on it.
    legs =
      for {entry, transaction} <- booked,
          names = %{
            transaction.cash_account_id => entry.pp_account_name,
            transaction.counter_cash_account_id => entry.pp_counter_account_name
          },
          {account_id, {:add, delta}} <- Projection.effects(transaction).cash,
          name = account_id && Map.get(names, account_id),
          name != nil,
          reduce: %{} do
        acc ->
          Map.update(
            acc,
            {name, transaction.currency_code, account_id},
            [{transaction, delta}],
            &[{transaction, delta} | &1]
          )
      end

    today = Ledger.counting_day(nil)

    causes =
      Enum.reduce(legs, %{}, fn {{name, currency, account_id}, rows}, acc ->
        cause = balance_cause(account_id, Enum.reverse(rows), today)

        Map.update(acc, name, %{currency => cause}, fn per_currency ->
          Map.update(per_currency, currency, cause, &add_cause(&1, cause))
        end)
      end)

    cash =
      Map.new(causes, fn {name, per_currency} ->
        {name, Map.new(per_currency, fn {currency, cause} -> {currency, cause.moves} end)}
      end)

    balance_causes =
      Map.new(causes, fn {name, per_currency} ->
        {name, Map.new(per_currency, fn {currency, cause} -> {currency, explained(cause)} end)}
      end)

    %{kinds: kinds, cash_accounts: cash, balance_causes: balance_causes}
  end

  # How today's balance read of the account moves with the rows (the
  # Ledger's own fold, `Ledger.cash_balance_move/3`), against the cash the
  # rows' legs put on it: the part dated after today counts from its date;
  # the rest of the difference is what the account's latest set balance
  # absorbs (ADR-0009: a row dated on or before it changes no later balance).
  defp balance_cause(account_id, rows, today) do
    %{moves: moves, anchored_on: anchored_on} =
      Ledger.cash_balance_move(account_id, Enum.map(rows, &elem(&1, 0)))

    booked = sum_deltas(rows)

    ahead =
      rows
      |> Enum.filter(fn {transaction, _delta} -> Date.compare(transaction.date, today) == :gt end)
      |> sum_deltas()

    %{
      moves: moves,
      booked: booked,
      ahead: ahead,
      absorbed: booked |> Decimal.sub(ahead) |> Decimal.sub(moves),
      anchored_on: anchored_on
    }
  end

  defp sum_deltas(rows),
    do:
      Enum.reduce(rows, Decimal.new(0), fn {_transaction, delta}, sum ->
        Decimal.add(sum, delta)
      end)

  # A file name that resolves to two accounts in one currency (a mapping
  # that splits it): each account's figures add; the later set balance
  # names the date.
  defp add_cause(a, b) do
    %{
      moves: Decimal.add(a.moves, b.moves),
      booked: Decimal.add(a.booked, b.booked),
      ahead: Decimal.add(a.ahead, b.ahead),
      absorbed: Decimal.add(a.absorbed, b.absorbed),
      anchored_on: later_anchor(a.anchored_on, b.anchored_on)
    }
  end

  defp later_anchor(nil, date), do: date
  defp later_anchor(date, nil), do: date
  defp later_anchor(a, b), do: Enum.max([a, b], Date)

  defp explained(cause), do: Map.delete(cause, :moves)

  defp add_amount(row, nil), do: %{row | count: row.count + 1}

  defp add_amount(row, amount) do
    largest =
      if Decimal.compare(Decimal.abs(amount), Decimal.abs(row.largest)) == :gt,
        do: amount,
        else: row.largest

    %{row | count: row.count + 1, sum: Decimal.add(row.sum, amount), largest: largest}
  end

  defp kind_rank(kind),
    do: Enum.find_index(@amount_kinds, &(&1 == kind)) || length(@amount_kinds)

  # ADR-0053 A12 (#1205): the economic keys of the same run, for the import
  # correction, so a page that refines its counts and lists the correction
  # simulates the file once.
  defp put_economic_keys(counts, _simulation, false), do: counts

  defp put_economic_keys(counts, {:ok, _outcomes, keys, _booked}, true),
    do: Map.put(counts, :economic_keys, {:ok, keys})

  defp put_economic_keys(counts, :error, true), do: Map.put(counts, :economic_keys, :error)

  @typedoc "The file's names unknown to the stored history, as `reimport_counts/3` names them."
  @type unseen_names :: %{cash_accounts: [String.t()], depots: [String.t()]}

  # The amendment of 2026-10-07 to ADR-0050 §2 (#904): per file name, whether
  # any row listed under it is held by a stored hash — the first check's own
  # layers, before a repeat inside the file is folded in and before the dry
  # run; a name without, while some name has one, is unknown. Cash-account
  # and depot names are two kinds of name; a row counts under every name it
  # carries on either leg, as the counts do. An unimportable row, and a
  # refund split off one, names nothing: the apply skips it before any name
  # resolves, so a name it alone carries asks for no choice (the α closing
  # act, EC-F3).
  defp unseen_names(flat_entries, hash_layers) do
    held =
      flat_entries
      |> Enum.zip(hash_layers)
      |> Enum.reduce({%{}, nil}, fn {entry, {layer, _key}}, {acc, parent_layer} ->
        case entry.companion_index do
          nil -> {held_names(acc, entry, layer), layer}
          _companion when parent_layer in [:unimportable, :held_back] -> {acc, parent_layer}
          _companion -> {held_names(acc, entry, layer), parent_layer}
        end
      end)
      |> elem(0)

    unseen =
      if Enum.any?(held, fn {_name, held?} -> held? end),
        do: for({kind_name, false} <- held, do: kind_name),
        else: []

    %{
      cash_accounts: Enum.sort(for {:cash, name} <- unseen, do: name),
      depots: Enum.sort(for {:depot, name} <- unseen, do: name)
    }
  end

  # The amendment of 2026-10-09 to ADR-0050 §2 (#1195), point 1: once the
  # dry run has run to its end, a name the first pass named unknown is
  # released when none of its importable rows counts `:new` or
  # `:internal_transfer`: every one of them is already booked on the name's
  # resolution (`:economics`, or a repeat of such a row inside the file). A
  # name the stored history never saw resolves onto an account the run would
  # create, whose placeholder key matches no booking, so its rows count new.
  # The release only removes names: it never names one the first pass did
  # not, and only a hash hit arms the probe.
  defp release_booked(unseen, judged) do
    booking =
      for {entry, layer} <- judged,
          layer in [:new, :internal_transfer],
          {kind, names} <- [
            cash: [entry.pp_account_name, entry.pp_counter_account_name],
            depot: [entry.pp_portfolio_name, entry.pp_counter_portfolio_name]
          ],
          name <- names,
          name != nil,
          into: MapSet.new(),
          do: {kind, name}

    %{
      cash_accounts: Enum.filter(unseen.cash_accounts, &MapSet.member?(booking, {:cash, &1})),
      depots: Enum.filter(unseen.depots, &MapSet.member?(booking, {:depot, &1}))
    }
  end

  defp held_names(acc, _entry, :unimportable), do: acc
  # A held-back row (#1313) books nothing, as an unimportable one does: a
  # name it alone carries asks for no choice.
  defp held_names(acc, _entry, :held_back), do: acc

  defp held_names(acc, entry, layer) do
    held? = layer in [:hash, :retired]

    acc
    |> held_under(:cash, [entry.pp_account_name, entry.pp_counter_account_name], held?)
    |> held_under(:depot, [entry.pp_portfolio_name, entry.pp_counter_portfolio_name], held?)
  end

  defp held_under(acc, kind, names, held?) do
    names
    |> Enum.reject(&is_nil/1)
    |> Enum.reduce(acc, fn name, acc ->
      Map.update(acc, {kind, name}, held?, &(&1 or held?))
    end)
  end

  # Each row with the layer that judges it, in file order. A repeat of an
  # earlier new row of the file is held by the time the apply reaches it; a
  # companion counts by its own hashes, as the apply judges it, and one whose
  # row is unimportable is skipped with it (E25 S5, F37).
  defp judge_rows(flat_entries, layers) do
    {judged, _seen, _parent_layer} =
      flat_entries
      |> Enum.zip(layers)
      |> Enum.reduce({[], MapSet.new(), nil}, fn
        {%Entry{companion_index: nil} = entry, layer_key}, {acc, seen, _parent_layer} ->
          {layer, seen} = in_file_repeat(layer_key, seen)
          {[{entry, layer} | acc], seen, layer}

        {entry, _layer_key}, {acc, seen, parent_layer}
        when parent_layer in [nil, :unimportable] ->
          {[{entry, :unimportable} | acc], seen, parent_layer}

        # A refund split off a held-back row is held back with it, as the
        # apply holds it back (#1313).
        {entry, _layer_key}, {acc, seen, :held_back} ->
          {[{entry, :held_back} | acc], seen, :held_back}

        {entry, layer_key}, {acc, seen, parent_layer} ->
          {layer, seen} = in_file_repeat(layer_key, seen)
          {[{entry, layer} | acc], seen, parent_layer}
      end)

    Enum.reverse(judged)
  end

  # The key of the security reference a row carries, as the resolution plan
  # groups it; `nil` for a row naming no usable security, which counts
  # nowhere.
  defp security_key(%Entry{security: nil}), do: nil

  defp security_key(%Entry{} = entry) do
    ref = SecurityResolver.effective_ref(entry)
    if SecurityResolver.blank_ref?(ref), do: nil, else: SecurityResolver.key(ref)
  end

  defp count_security(acc, nil, _layer, _empty), do: acc

  defp count_security(acc, key, layer, empty) do
    bump = &Map.update!(&1, layer, fn n -> n + 1 end)
    Map.update(acc, key, bump.(empty), bump)
  end

  defp count_row(acc, entry, layer, empty) do
    bump = &Map.update!(&1, layer, fn n -> n + 1 end)

    %{
      total: bump.(acc.total),
      cash_accounts:
        count_names(
          acc.cash_accounts,
          [entry.pp_account_name, entry.pp_counter_account_name],
          empty,
          bump
        ),
      depots:
        count_names(
          acc.depots,
          [entry.pp_portfolio_name, entry.pp_counter_portfolio_name],
          empty,
          bump
        )
    }
  end

  # A row no hash holds, as the apply's own run judged it.
  defp later_layer(:new, {:duplicate, :economics}), do: :economics
  defp later_layer(:new, :collapsed), do: :economics
  defp later_layer(:new, :internal_transfer), do: :internal_transfer
  # A held-back row is judged last (#1313): an earlier layer the dry run
  # reaches comes first.
  defp later_layer(:held_back, {:duplicate, :economics}), do: :economics
  defp later_layer(:held_back, :collapsed), do: :economics
  defp later_layer(:held_back, :internal_transfer), do: :internal_transfer
  defp later_layer(layer, _outcome), do: layer

  # ADR-0050 as amended on 2026-11-01 (#1313): a row the first check finds
  # new in the target portfolio but held by another portfolio's content hash
  # (`cross_portfolio_hits/2`) is held back, unless that portfolio is
  # included. Every other layer stands: a hash hit in the target portfolio
  # comes first.
  defp hold_back(layers, hits, include) do
    Enum.zip_with(layers, hits, fn
      {:new, key}, portfolio_id when is_integer(portfolio_id) ->
        if portfolio_id in include, do: {:new, key}, else: {:held_back, key}

      layer_key, _hit ->
        layer_key
    end)
  end

  @typedoc """
  One other portfolio's held-back rows, as `reimport_counts/3` lists them
  (#1313): the portfolio, how many rows of the file it already holds that
  the target portfolio does not, those rows in file order, and whether the
  operator included them.
  """
  @type held_back_group :: %{
          portfolio_id: integer(),
          portfolio_name: String.t(),
          count: pos_integer(),
          entries: [Entry.t()],
          included: boolean()
        }

  # A group lists its portfolio's rows as judged: held back, or, once the
  # operator included the portfolio, new (the rows the confirm then books).
  # It lists and counts the file's rows: a refund split off a listed row is
  # folded back into it (`companion_entries`), so the row reads the cash the
  # file states (`RefusedMatch.cash_cell/1`), and is not a row of its own.
  defp held_back_groups(judged, hits, include) do
    names = portfolio_names()

    judged
    |> Enum.zip(hits)
    |> Enum.reduce({%{}, false}, fn
      {{%Entry{companion_index: nil} = entry, layer}, portfolio_id}, {acc, _listed?}
      when is_integer(portfolio_id) ->
        if layer == :held_back or (layer == :new and portfolio_id in include),
          do: {Map.update(acc, portfolio_id, [entry], &[entry | &1]), true},
          else: {acc, false}

      {{%Entry{companion_index: index} = companion, _layer}, portfolio_id}, {acc, true}
      when is_integer(index) ->
        {fold_companion(acc, portfolio_id, companion), true}

      {{%Entry{companion_index: nil}, _layer}, _portfolio_id}, {acc, _listed?} ->
        {acc, false}

      _companion, state ->
        state
    end)
    |> elem(0)
    |> Enum.sort_by(fn {portfolio_id, _entries} -> portfolio_id end)
    |> Enum.map(fn {portfolio_id, entries} ->
      %{
        portfolio_id: portfolio_id,
        portfolio_name: Map.get(names, portfolio_id, ""),
        count: length(entries),
        entries: Enum.reverse(entries),
        included: portfolio_id in include
      }
    end)
  end

  # The group's head is the companion's parent: the row it was split from.
  defp fold_companion(acc, portfolio_id, %Entry{} = companion) do
    Map.update!(acc, portfolio_id, fn [parent | rest] ->
      [%{parent | companion_entries: parent.companion_entries ++ [companion]} | rest]
    end)
  end

  # A companion's hit is its parent's: the apply holds a refund back with the
  # row it was split from.
  defp companion_hits(flat_entries, hits) do
    {hits, _parent} =
      flat_entries
      |> Enum.zip(hits)
      |> Enum.map_reduce(nil, fn
        {%Entry{companion_index: nil}, hit}, _parent -> {hit, hit}
        {_companion, _hit}, parent -> {parent, parent}
      end)

    hits
  end

  defp portfolio_names do
    from(p in Portfolio, select: {p.id, p.name}) |> Repo.all() |> Map.new()
  end

  @doc """
  Per row of `flat_entries` (`Entry.flatten/1`'s order), the id of the
  lowest-numbered OTHER portfolio than `portfolio_id` that already holds
  the row's content hash — a live transaction or a retired hash, by every
  hash the first check looks up (`row_hashes/2`) computed for that
  portfolio —, or `nil` (ADR-0050 as amended on 2026-11-01, #1313, point
  1). An unimportable row has none; a companion has its parent's. With no
  `portfolio_id` every portfolio is another. Read-only: one query per table
  over the whole file.
  """
  @spec cross_portfolio_hits([Entry.t()], integer() | nil) :: [integer() | nil]
  def cross_portfolio_hits(flat_entries, portfolio_id) do
    others =
      from(p in Portfolio, order_by: [asc: p.id], select: p.id)
      |> Repo.all()
      |> Enum.reject(&(&1 == portfolio_id))

    hits = other_hits(flat_entries, others)

    flat_entries
    |> Enum.zip(hits)
    |> Enum.map(fn {entry, hit} -> if unimportable(entry) == nil, do: hit end)
    |> then(&companion_hits(flat_entries, &1))
  end

  defp other_hits(flat_entries, []), do: Enum.map(flat_entries, fn _entry -> nil end)

  defp other_hits(flat_entries, others) do
    per_portfolio =
      Enum.map(others, fn other_id ->
        flat_entries |> row_identities(other_id) |> Enum.map(&{other_id, elem(&1, 1)})
      end)

    lookups = for rows <- per_portfolio, {_id, hashes} <- rows, hash <- hashes, do: hash

    held =
      MapSet.union(held_hashes(Transaction, lookups), held_hashes(RetiredImportHash, lookups))

    per_portfolio
    |> Enum.zip()
    |> Enum.map(fn row ->
      row
      |> Tuple.to_list()
      |> Enum.find_value(fn {other_id, hashes} ->
        if Enum.any?(hashes, &MapSet.member?(held, &1)), do: other_id
      end)
    end)
  end

  # Only integer ids include a portfolio; anything else includes nothing.
  defp include_portfolios(include) when is_list(include), do: Enum.filter(include, &is_integer/1)
  defp include_portfolios(_include), do: []

  # The apply judges again (the amendment, point 3): the cross-portfolio
  # hits are read inside the import transaction, after its locks, and a row
  # whose portfolio is not included is held back where it would be inserted
  # (`insert_transaction/4`).
  defp put_held_back(state, flat_entries, params) do
    include = include_portfolios(Map.get(params, :include_portfolios, []))

    hits =
      flat_entries
      |> cross_portfolio_hits(state.portfolio_id)
      |> Enum.map(fn hit -> if hit in include, do: nil, else: hit end)

    state
    |> Map.put(:held_back_hits, hits)
    |> Map.put(
      :held_back_names,
      if(Enum.any?(hits, &is_integer/1), do: portfolio_names(), else: %{})
    )
  end

  # A new row whose content hash an earlier row of the file already carries
  # is held by the time the apply reaches it.
  defp in_file_repeat({:new, key}, seen) do
    if MapSet.member?(seen, key), do: {:hash, seen}, else: {:new, MapSet.put(seen, key)}
  end

  defp in_file_repeat({layer, _key}, seen), do: {layer, seen}

  @typedoc "Rows per layer that judges them, as `reimport_counts/3` counts them."
  @type layer_counts :: %{
          hash: non_neg_integer(),
          retired: non_neg_integer(),
          unimportable: non_neg_integer(),
          economics: non_neg_integer(),
          internal_transfer: non_neg_integer(),
          held_back: non_neg_integer(),
          new: non_neg_integer()
        }

  defp count_names(acc, names, empty, bump) do
    names
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
    |> Enum.reduce(acc, fn name, acc -> Map.update(acc, name, bump.(empty), bump) end)
  end

  # One query per layer over the whole file, instead of one per row. A row
  # whose fields carry the hash's separator also consults the hash the
  # Sprint 15 formula gave it (E25 S5, F36), and a companion its own hashes
  # (F37), as the apply does. Answers `{layer, key}` per row, in file order:
  # the key finds a repeat inside the file, and stands in for the hash with
  # no portfolio yet (no real portfolio has id 0).
  defp row_layers(flat_entries, portfolio_id) do
    identities = row_identities(flat_entries, portfolio_id || 0)

    lookups =
      if is_integer(portfolio_id),
        do: Enum.flat_map(identities, fn {_key, hashes} -> hashes end),
        else: []

    held = held_hashes(Transaction, lookups)
    retired = held_hashes(RetiredImportHash, lookups)

    Enum.zip_with(flat_entries, identities, fn entry, {key, hashes} ->
      layer =
        cond do
          unimportable(entry) != nil -> :unimportable
          Enum.any?(hashes, &MapSet.member?(held, &1)) -> :hash
          Enum.any?(hashes, &MapSet.member?(retired, &1)) -> :retired
          true -> :new
        end

      {layer, key}
    end)
  end

  @doc """
  Every content hash that identifies each row of `flat_entries`
  (`Entry.flatten/1`'s order) in `portfolio_id`, in file order: the hashes the
  apply's first check looks up (ADR-0050 §3) — a row's own hash and the one
  the Sprint 15 formula gave it (E25 S5, F36), a companion's hash with its
  parent and the hashes it carried as a row of its own (F37), and each of
  them over the joined form of the security's name and over that name as the
  file writes it (`ImportHash.identifying/2`). A transaction
  holding any of them is the row's stored booking: the apply skips the row
  as a hash hit, and the cash correction of ADR-0053 §6 compares it with
  the row. Computes; never reads the database.
  """
  @spec row_hashes([Entry.t()], integer()) :: [[String.t()]]
  def row_hashes(flat_entries, portfolio_id) when is_integer(portfolio_id),
    do: flat_entries |> row_identities(portfolio_id) |> Enum.map(&elem(&1, 1))

  # Each row's content hash and every stored hash that identifies it; a
  # companion is hashed with the row before it.
  defp row_identities(flat_entries, portfolio_id) do
    {identities, _parent} =
      Enum.map_reduce(flat_entries, nil, fn
        %Entry{companion_index: nil} = entry, _parent ->
          [hash | _] = hashes = ImportHash.identifying(entry, portfolio_id)
          {{hash, hashes}, entry}

        %Entry{companion_index: index} = entry, parent ->
          [hash | _] =
            hashes = ImportHash.identifying_companion(parent, index, entry, portfolio_id)

          {{hash, hashes}, parent}
      end)

    identities
  end

  defp held_hashes(_schema, []), do: MapSet.new()

  defp held_hashes(schema, hashes) do
    from(row in schema, where: row.import_hash in ^hashes, select: row.import_hash)
    |> Repo.all()
    |> MapSet.new()
  end

  # Shared per-run state. The security index is loaded once inside the import
  # transaction; `pristine_index` stays the untouched snapshot the §2
  # preview→apply revalidation recomputes against, while `live_index` absorbs
  # securities created (or ISIN-changed via an override) during this run so
  # later rows of the same file resolve consistently. `key_resolutions`
  # memoizes the decision per unique reference key — N:1 friendly and
  # guaranteed stable within one run.
  #
  # Accounts (ADR-0050 §4): `cash_by_name` and `depot_by_name` map a file name
  # to an account id that exists — mapped onto an existing record, found by
  # name, or materialized earlier in this run. `pending_cash` and
  # `pending_depots` hold the `create` choices not yet materialized; a file
  # name in neither is unmatched and is created by name, lazily too.
  defp base_state(portfolio_id, default_currency, params, %Result{} = result) do
    index = SecurityResolver.load_index()

    %{
      portfolio_id: portfolio_id,
      default_currency: default_currency,
      pristine_index: index,
      live_index: index,
      security_mappings: Map.get(params, :security_mappings, %{}),
      security_key: Map.get(params, :security_key, &SecurityResolver.key/1),
      approved_resolutions: Map.get(params, :approved_resolutions),
      key_resolutions: %{},
      seen_run_keys: MapSet.new(),
      # ADR-0050 §4: `{:cash | :depot, file_name}` => the ids of an ambiguous
      # tier, refused when a row needs the name.
      ambiguous_names: %{},
      result: result,
      # H53: the dry run's in-memory record of what it would create — the
      # next negative id, the content hashes it would have stored, and the
      # currency of each cash account it would have created.
      simulate: false,
      next_simulated_id: -1,
      run_hashes: MapSet.new(),
      simulated_currencies: %{},
      existing_dedup_keys: load_existing_dedup_keys(portfolio_id),
      # ADR-0050 §2, §7 step 4: the anchors per account where a cash merge
      # restated one; empty, and no further read, where none did.
      restated_anchors: load_restated_anchors(portfolio_id)
    }
  end

  # The recorders prepend (E25 S5, F40): appending copied every list once per
  # row, quadratic inside the import transaction on a large re-import. Each
  # list is reversed once here, into the file's row order.
  @recorded_lists [
    :skipped_entries,
    :duplicate_entries,
    :collapsed_duplicates,
    :unresolved_entries,
    :internal_transfers,
    :alias_matches,
    :security_overrides,
    :remembered_names,
    :behind_restated_anchor,
    :held_back_entries
  ]

  defp enrich_after_commit({:ok, %Result{} = result}) do
    created_ids = Enum.reverse(result.created_security_ids)
    resolved_ids = result.resolved_security_ids |> Enum.reverse() |> Enum.uniq()

    Catalog.enrich_security_ids_async(created_ids)
    Catalog.enqueue_missing_security_logos_async()
    # The historical exchange rates a booking of this import predates arrive
    # by themselves, in the background, once (#1120, D-5 of the Sprint 20
    # plan); with background fetches off it does nothing.
    RateSync.backfill_when_needed_async()

    %Result{} =
      result =
      Enum.reduce(@recorded_lists, result, fn field, acc ->
        Map.update!(acc, field, &Enum.reverse/1)
      end)

    {:ok,
     %Result{result | created_security_ids: created_ids, resolved_security_ids: resolved_ids}}
  end

  defp enrich_after_commit(other), do: other

  # --- mapping resolvers (new path) ---

  # No explicit choice: bind to the deterministic internal default
  # portfolio (ADR-0024). Resolved under the import actor, so a
  # first-import "Default" shows source Import in the admin list, and before
  # the apply's transaction opens (security review 2026-10-12, H54): created
  # inside it, the record stayed uncommitted for the whole file, and a writer
  # resolving the default meanwhile created a second one. Resolved first, it
  # is created under the default-portfolio lock and committed at once
  # (`Portfolios.default_portfolio/1`); a failed import leaves it, as it
  # leaves an account the operator created first.
  #
  # A record it created is named in the result (board 07 ⑨, #1178).
  defp resolve_default_portfolio(params) do
    case Map.get(params, :portfolio) do
      nil ->
        case Portfolios.ensure_default_portfolio(Actor.import_session()) do
          {:created, portfolio} ->
            params
            |> Map.put(:portfolio, {:existing, portfolio.id})
            |> Map.put(:created_portfolio, created_portfolio(portfolio))

          {:existing, %{id: id}} ->
            Map.put(params, :portfolio, {:existing, id})
        end

      _choice ->
        params
    end
  end

  defp created_portfolio(portfolio),
    do: Map.take(portfolio, [:id, :name, :base_currency_code])

  defp resolve_portfolio({:existing, id}, result) when is_integer(id) do
    {:ok, id, result}
  end

  defp resolve_portfolio({:create, %{name: name, base_currency_code: ccy}}, %Result{} = result) do
    case Portfolios.create_portfolio(Actor.import_session(), %{
           name: name,
           base_currency_code: ccy
         }) do
      {:ok, %{id: id} = portfolio} ->
        {:ok, id, %Result{result | created_portfolio: created_portfolio(portfolio)}}

      {:error, changeset} ->
        {:error, {:portfolio_create_failed, changeset}}
    end
  end

  defp resolve_portfolio(other, _result), do: {:error, {:invalid_portfolio_choice, other}}

  # A newly-created cash account takes the currency of the bookings assigned to
  # that PP account (Portfolio Performance accounts are single-currency), so a
  # USD account is not created as the default EUR and then rejected by the
  # transaction currency-consistency check. Falls back to the default when no
  # booking reveals a currency. Mirrors the auto-resolve path's `create_cash/3`.
  defp cash_currencies_by_pp_name(flat_entries) do
    Enum.reduce(flat_entries, %{}, fn entry, acc ->
      acc
      |> put_account_currency(entry.pp_account_name, entry.currency_code)
      |> put_account_currency(entry.pp_counter_account_name, entry.currency_code)
    end)
  end

  defp put_account_currency(acc, name, currency)
       when is_binary(name) and is_binary(currency) do
    Map.put_new(acc, name, currency)
  end

  defp put_account_currency(acc, _name, _currency), do: acc

  # The mapping is validated up front and nothing is created (ADR-0050 §4): an
  # `{:existing, id}` choice binds the file name to that account, a
  # `{:create, name}` choice is held pending until a row that names it is
  # inserted.
  defp plan_mapped_cash(mapping, cash_currencies, default_currency) do
    Enum.reduce_while(mapping, {:ok, %{cash_by_name: %{}, pending_cash: %{}}}, fn
      {pp_name, {:existing, id}}, {:ok, plan} when is_integer(id) ->
        {:cont, {:ok, put_in(plan, [:cash_by_name, pp_name], id)}}

      {pp_name, {:create, name}}, {:ok, plan} when is_binary(name) ->
        currency = Map.get(cash_currencies, pp_name, default_currency)
        pending = %{name: name, currency_code: currency}
        {:cont, {:ok, put_in(plan, [:pending_cash, pp_name], pending)}}

      {pp_name, other}, _acc ->
        {:halt, {:error, {:invalid_cash_choice, pp_name, other}}}
    end)
  end

  defp plan_mapped_depots(mapping, cash_mapping) do
    Enum.reduce_while(mapping, {:ok, %{depot_by_name: %{}, pending_depots: %{}}}, fn
      {pp_name, depot_spec}, {:ok, plan} ->
        with {:ok, cash_ref} <- depot_cash_ref(depot_spec.cash, cash_mapping),
             {:ok, plan} <- plan_depot_choice(plan, pp_name, depot_spec.target, cash_ref) do
          {:cont, {:ok, plan}}
        else
          {:error, _} = err -> {:halt, err}
        end
    end)
  end

  defp depot_cash_ref(cash_ref, cash_mapping) when is_binary(cash_ref) do
    if Map.has_key?(cash_mapping, cash_ref),
      do: {:ok, {:pp, cash_ref}},
      else: {:error, {:unresolved_depot_cash_ref, cash_ref}}
  end

  defp depot_cash_ref({:existing, id}, _cash_mapping) when is_integer(id),
    do: {:ok, {:existing, id}}

  defp depot_cash_ref(other, _cash_mapping), do: {:error, {:invalid_depot_cash_ref, other}}

  defp plan_depot_choice(plan, pp_name, {:existing, id}, _cash_ref)
       when is_integer(id) do
    {:ok, put_in(plan, [:depot_by_name, pp_name], id)}
  end

  defp plan_depot_choice(plan, pp_name, {:create, name}, cash_ref) when is_binary(name) do
    {:ok, put_in(plan, [:pending_depots, pp_name], %{name: name, cash: cash_ref})}
  end

  defp plan_depot_choice(_plan, pp_name, other, _cash_ref) do
    {:error, {:invalid_depot_choice, pp_name, other}}
  end

  # --- the mapping at apply start (ADR-0050 §4, §10) ---

  # Stale-mapping revalidation (§10): every account the mapping names by id
  # must still exist in the import's portfolio. One that has gone aborts the
  # apply before anything is written, naming the survivor at the live end of
  # its merge chain when a merge record says so; one in another portfolio is
  # an invalid choice, as it always was.
  defp revalidate_mapped_accounts(params, portfolio_id) do
    cash =
      for {pp_name, {:existing, id}} <- params.cash_accounts,
          do: {:cash_account, CashAccount, pp_name, id}

    depots =
      for {pp_name, %{target: target, cash: cash}} <- params.depots,
          {kind, schema, id} <- mapped_depot_ids(target, cash),
          do: {kind, schema, pp_name, id}

    (cash ++ depots)
    |> Enum.sort()
    |> Enum.find_value(:ok, fn {kind, schema, pp_name, id} ->
      case Repo.one(from(a in schema, where: a.id == ^id, select: a.portfolio_id)) do
        ^portfolio_id ->
          nil

        nil ->
          diverged = %{
            kind: kind,
            name: pp_name,
            id: id,
            merged_into: Lifecycle.merged_into(kind, id)
          }

          {:error, {:resolution_diverged, diverged}}

        _another_portfolio ->
          {:error, {:invalid_account_choice, kind, pp_name, {:existing, id}}}
      end
    end)
  end

  defp mapped_depot_ids(target, cash) do
    Enum.flat_map(
      [{:securities_account, SecuritiesAccount, target}, {:cash_account, CashAccount, cash}],
      fn
        {kind, schema, {:existing, id}} when is_integer(id) -> [{kind, schema, id}]
        _create_or_file_name -> []
      end
    )
  end

  # The remembered remap (§4), run from the mapping at apply start so it takes
  # effect when every row of the name is a hash hit: each `{:existing, id}`
  # choice is remembered unless its per-name "remember" is false.
  # `AccountNames.remember/4` decides what that means — nothing for the
  # account's own names, an append, a move from another account's former
  # names, or nothing for another account's live name — and every outcome but
  # the first is reported.
  defp remember_mapped_names(state, params) do
    remember = Map.get(params, :remember, %{})

    cash =
      for {pp_name, {:existing, id}} <- params.cash_accounts,
          remember?(remember, :cash_accounts, pp_name),
          do: {:cash_account, CashAccount, pp_name, id}

    depots =
      for {pp_name, %{target: {:existing, id}}} <- params.depots,
          remember?(remember, :depots, pp_name),
          do: {:securities_account, SecuritiesAccount, pp_name, id}

    (cash ++ depots)
    |> Enum.sort()
    |> Enum.reduce_while({:ok, state}, fn {kind, schema, pp_name, id}, {:ok, state} ->
      case AccountNames.remember(Actor.import_session(), schema, id, pp_name) do
        {:ok, outcome} when outcome in [:same_name, :already] ->
          {:cont, {:ok, state}}

        {:ok, outcome} ->
          {:cont, {:ok, record_remembered(state, kind, pp_name, id, outcome)}}

        {:error, reason} ->
          {:halt, {:error, {:remember_failed, kind, pp_name, reason}}}
      end
    end)
  end

  defp remember?(remember, group, pp_name) do
    remember |> Map.get(group, %{}) |> Map.get(pp_name, true) != false
  end

  defp record_remembered(state, kind, pp_name, account_id, outcome) do
    remembered = %{kind: kind, name: pp_name, account_id: account_id, outcome: outcome}

    Map.update!(state, :result, fn %Result{} = r ->
      %Result{r | remembered_names: [remembered | r.remembered_names]}
    end)
  end

  # Account resolution (§4): every file name the mapping does not name
  # resolves through the function the preview's prefill uses — the exact live
  # name of the kind in the portfolio, then a former name. A name found by
  # neither stays unmatched and is created lazily, through the name guard; an
  # ambiguous tier is held, and refused when a row needs the name.
  defp resolve_unmapped_names(state, flat_entries) do
    state
    |> resolve_names(
      :cash,
      file_names(flat_entries, [:pp_account_name, :pp_counter_account_name]),
      AccountNames.index(CashAccount, state.portfolio_id),
      {:cash_by_name, :pending_cash}
    )
    |> resolve_names(
      :depot,
      file_names(flat_entries, [:pp_portfolio_name, :pp_counter_portfolio_name]),
      AccountNames.index(SecuritiesAccount, state.portfolio_id),
      {:depot_by_name, :pending_depots}
    )
  end

  defp file_names(flat_entries, fields) do
    flat_entries
    |> Enum.flat_map(fn entry -> Enum.map(fields, &Map.fetch!(entry, &1)) end)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp resolve_names(state, kind, names, index, {by_name, pending}) do
    Enum.reduce(names, state, fn pp_name, state ->
      if Map.has_key?(state[by_name], pp_name) or Map.has_key?(state[pending], pp_name) do
        state
      else
        case AccountNames.resolve(index, pp_name) do
          {:ok, id, _tier} -> put_in(state, [by_name, pp_name], id)
          :none -> state
          {:ambiguous, _tier, ids} -> put_in(state, [:ambiguous_names, {kind, pp_name}], ids)
        end
      end
    end)
  end

  # --- the bookings made through a former name (board 07 ⑨, #962) ---

  # Per kind and file name, the account a name reaches through a former
  # name (ADR-0050 §4's second tier), read under the account-identity lock
  # and before the run remembers any name: a name the mapping binds to that
  # same account, or leaves to the resolution. A remap onto another account
  # is the operator's choice, not a former name, and is not counted.
  defp former_name_routes(flat_entries, params, portfolio_id) do
    cash_choices = Map.get(params, :cash_accounts, %{})

    depot_choices =
      Map.new(Map.get(params, :depots, %{}), fn {name, %{target: target}} -> {name, target} end)

    Map.merge(
      former_routes(
        :cash,
        file_names(flat_entries, [:pp_account_name, :pp_counter_account_name]),
        AccountNames.index(CashAccount, portfolio_id),
        cash_choices
      ),
      former_routes(
        :depot,
        file_names(flat_entries, [:pp_portfolio_name, :pp_counter_portfolio_name]),
        AccountNames.index(SecuritiesAccount, portfolio_id),
        depot_choices
      )
    )
  end

  defp former_routes(kind, names, index, choices) do
    for name <- names,
        {:ok, id, :former} <- [AccountNames.resolve(index, name)],
        Map.get(choices, name, {:existing, id}) == {:existing, id},
        into: %{},
        do: {{kind, name}, id}
  end

  # The bookings the run inserted under each such name, in the file's
  # order of the names; a booking naming two counts once in the total.
  defp record_former_name_matches(state, _flat_entries, routes) when routes == %{}, do: state

  defp record_former_name_matches(state, flat_entries, routes) do
    inserted =
      flat_entries
      |> Enum.zip(Enum.reverse(state.outcomes))
      |> Enum.flat_map(fn
        {entry, :inserted} -> [routed_names(entry, routes)]
        _skipped -> []
      end)
      |> Enum.reject(&(&1 == []))

    counts =
      inserted
      |> List.flatten()
      |> Enum.frequencies()

    matches =
      inserted
      |> List.flatten()
      |> Enum.uniq()
      |> Enum.map(fn {kind, name} = key ->
        %{kind: kind, name: name, account_id: Map.fetch!(routes, key), count: counts[key]}
      end)

    Map.update!(state, :result, fn %Result{} = r ->
      %Result{r | former_name_matches: matches, former_name_bookings: length(inserted)}
    end)
  end

  defp routed_names(entry, routes) do
    [
      {:cash, entry.pp_account_name},
      {:cash, entry.pp_counter_account_name},
      {:depot, entry.pp_portfolio_name},
      {:depot, entry.pp_counter_portfolio_name}
    ]
    |> Enum.filter(&Map.has_key?(routes, &1))
    |> Enum.uniq()
  end

  # --- bucket tag for newly created accounts (ADR-0024 story 5) ---

  defp normalize_bucket_tag(nil), do: nil

  defp normalize_bucket_tag(tag) when is_binary(tag) do
    case String.trim(tag) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  # Assigns the tag-dimension bucket to every depot/cash account this import
  # CREATED (journaled through the Buckets context, inside the same import
  # transaction). No tag, or no newly created account, is a no-op — in
  # particular no bucket is created for an import that only mapped existing
  # records, and accounts mapped to existing records keep their tags.
  defp apply_bucket_tag(nil, %Result{} = result), do: {:ok, result}

  defp apply_bucket_tag(
         _tag,
         %Result{created_cash_account_ids: [], created_securities_account_ids: []} = result
       ) do
    {:ok, result}
  end

  defp apply_bucket_tag(tag, %Result{} = result) do
    actor = Actor.import_session()

    with {:ok, bucket} <- Buckets.ensure_tag_bucket(actor, tag),
         :ok <- tag_created_depots(actor, bucket, result.created_securities_account_ids),
         :ok <- tag_created_cash(actor, bucket, result.created_cash_account_ids) do
      {:ok, result}
    else
      {:error, reason} -> {:error, {:bucket_tag_failed, reason}}
    end
  end

  defp tag_created_depots(actor, bucket, depot_ids) do
    each_ok(depot_ids, fn id ->
      add_bucket(
        Buckets.depot_default_bucket_ids(id),
        bucket.id,
        &Buckets.set_depot_default_buckets(actor, %SecuritiesAccount{id: id}, &1)
      )
    end)
  end

  defp tag_created_cash(actor, bucket, cash_ids) do
    each_ok(cash_ids, fn id ->
      add_bucket(
        Buckets.cash_account_bucket_ids(id),
        bucket.id,
        &Buckets.set_cash_account_buckets(actor, %CashAccount{id: id}, &1)
      )
    end)
  end

  # Adds the bucket to the account's current set (freshly created accounts
  # start empty; already-tagged is a no-op, so a retry can't double-assign).
  defp add_bucket(current_ids, bucket_id, set_fun) do
    if bucket_id in current_ids, do: :ok, else: set_fun.(current_ids ++ [bucket_id])
  end

  defp each_ok(ids, fun) do
    Enum.reduce_while(ids, :ok, fn id, :ok ->
      case fun.(id) do
        :ok -> {:cont, :ok}
        {:error, _} = err -> {:halt, err}
      end
    end)
  end

  # Each row's outcome is kept, newest first, for the preview's dry run.
  defp reduce_entries(entries, initial_state) do
    initial_state =
      Map.merge(initial_state, %{
        parent: nil,
        outcome: nil,
        outcomes: [],
        economic_keys: %{},
        booked: []
      })

    hits = Map.get(initial_state, :held_back_hits) || Enum.map(entries, fn _entry -> nil end)

    entries
    |> Enum.zip(hits)
    |> Enum.reduce_while({:ok, initial_state}, fn {entry, hit}, {:ok, state} ->
      case process_row(entry, Map.put(state, :held_back_hit, hit)) do
        {:ok, state} -> {:cont, {:ok, %{state | outcomes: [state.outcome | state.outcomes]}}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  # A row of the file is processed on its own and remembered as the parent of
  # the companions `Entry.flatten/1` placed right after it; a companion (a tax
  # refund split off that row) is judged after its parent (E25 S5, F37). The recorders
  # and the insert leave the row's outcome in `state.outcome`.
  defp process_row(%Entry{companion_index: nil} = entry, state) do
    with {:ok, state} <- process_entry(entry, %{state | outcome: nil}) do
      {:ok, %{state | parent: %{entry: entry, outcome: state.outcome}}}
    end
  end

  defp process_row(%Entry{companion_index: index} = entry, state),
    do: process_companion(entry, index, %{state | outcome: nil})

  # E25 S5 (F37, and its review round): a companion is hashed with its parent
  # — the parent's hash and its position fold into its own — so two equal
  # refunds split off two different rows hash apart. Once its parent was
  # imported or found already booked, the companion is judged by its own
  # identity, never by its parent's outcome: the parent's hash and economic
  # key leave the split-off refund out, so they cannot say whether the refund
  # is booked. It is skipped when a transaction or a merge holds its hash or
  # the hash an import before this change gave it (a refund stored as a row
  # of its own), or when a booking stored before the run has its economic
  # key; it collapses onto an earlier companion of the file only when its
  # parent collapsed onto that companion's parent; otherwise it books. A
  # companion of a row that is not imported (unimportable, an internal
  # transfer, an undecided security) is skipped with it.
  defp process_companion(entry, index, %{parent: %{outcome: outcome, entry: parent}} = state)
       when outcome in [:inserted, :collapsed] or
              (is_tuple(outcome) and elem(outcome, 0) == :duplicate) do
    case unimportable(entry) do
      reason when is_binary(reason) ->
        {:ok, record_skip(state, entry, reason)}

      nil ->
        [import_hash | _] =
          hashes = ImportHash.identifying_companion(parent, index, entry, state.portfolio_id)

        case hash_layer(hashes, state) do
          nil -> insert_companion(entry, import_hash, outcome == :collapsed, state)
          layer -> {:ok, record_duplicate(state, entry, layer)}
        end
    end
  end

  defp process_companion(
         entry,
         _index,
         %{parent: %{outcome: {:unresolved, key, cause}}} = state
       ),
       do: {:ok, record_unresolved(state, entry, key, cause)}

  # #1313: a refund split off a held-back row is held back with it.
  defp process_companion(entry, _index, %{parent: %{outcome: {:held_back, other_id}}} = state),
    do: {:ok, record_held_back(state, entry, other_id)}

  defp process_companion(entry, _index, state) do
    parent_row = state.parent && state.parent.entry.source_row

    {:ok,
     record_skip(
       state,
       entry,
       "skipped: the row it was split from (row #{parent_row}) was not imported"
     )}
  end

  # A companion no stored hash holds: its accounts and security are its
  # parent's, resolved as any row's are. It is checked against the bookings
  # stored before the run (the economic key), and against the file's earlier
  # rows only when its parent collapsed: two equal refunds of two different
  # rows would share the in-run key, and must both book.
  defp insert_companion(%Entry{} = entry, import_hash, collapse?, state) do
    refs = account_refs(entry, state)

    case ambiguous_ref(refs) do
      nil ->
        case resolve_security(entry, state) do
          {status, state} when status in [:skip, :held_back] ->
            {:ok, state}

          {:ok, state, security_id} ->
            attrs =
              build_transaction_attrs(
                entry,
                state,
                Map.put(refs, :security_id, security_id),
                import_hash
              )

            insert_transaction(entry, attrs, state, collapse?)

          {:error, _} = error ->
            error
        end

      ambiguous ->
        {:error, ambiguous_account_error(ambiguous, state)}
    end
  end

  # Kinds that move shares but settle no cash, so they legitimately carry no
  # gross_amount. Every other importable kind needs a positive gross_amount.
  @cashless_kinds ~w(inbound_delivery outbound_delivery security_transfer)

  # The kinds a Portfolio Performance export carries — the parsers map to no
  # other. A balance anchor or a split is never imported (ADR-0050 §1): an
  # entry of any other kind is a reported skip, never a row and never a crash.
  @importable_kinds ~w(buy sell dividend interest deposit removal fee tax tax_refund
                       cash_transfer inbound_delivery outbound_delivery security_transfer)

  # The order of the checks is the re-import contract (ADR-0050 §2, §3): an
  # unimportable row first, then the content hash — held by a transaction or
  # retired by a merge — before anything resolves or is created.
  defp process_entry(%Entry{} = entry, state) do
    case unimportable(entry) do
      # A degenerate row (e.g. a 0 EUR tax line) can't become a valid
      # transaction, but it must not abort the whole atomic import (#482).
      # Skip it and report it; genuine changeset failures still roll back.
      reason when is_binary(reason) ->
        {:ok, record_skip(state, entry, reason)}

      nil ->
        [import_hash | _] = hashes = ImportHash.identifying(entry, state.portfolio_id)

        case hash_layer(hashes, state) do
          nil -> do_process_entry(entry, import_hash, state)
          layer -> {:ok, record_duplicate(state, entry, layer)}
        end
    end
  end

  # Why an entry can never become a transaction, or nil, as the result's
  # text names it.
  defp unimportable(%Entry{} = entry) do
    case unimportable_reason(entry) do
      nil -> nil
      {:never_imported, kind} -> "skipped: #{kind} is never imported"
      {:no_amount, kind} -> "skipped: zero or missing gross_amount for #{kind}"
    end
  end

  @doc """
  Why `entry` can never become a transaction, or `nil`: a kind no export
  carries (`{:never_imported, kind}`), or a kind that settles cash without a
  positive amount (`{:no_amount, kind}`), read as the ledger's column keeps
  it: an amount that rounds to 0 is none. The result's `skipped_entries`
  name the reason as text; the Imports page states it in its own words
  (board ux-design-2026-10-07/01-import-preview, found while drawing 1).
  """
  @spec unimportable_reason(Entry.t()) ::
          nil | {:never_imported, String.t()} | {:no_amount, String.t()}
  def unimportable_reason(%Entry{kind: kind}) when kind not in @importable_kinds,
    do: {:never_imported, kind}

  def unimportable_reason(%Entry{kind: kind, gross_amount: amount}) do
    if kind not in @cashless_kinds and not positive_amount?(amount), do: {:no_amount, kind}
  end

  defp positive_amount?(nil), do: false

  defp positive_amount?(%Decimal{} = amount),
    do: Decimal.gt?(Transaction.column_value(:gross_amount, amount), 0)

  # `:hash` when a transaction holds the hash (an exact re-insert, or an exact
  # duplicate earlier in this file: the query sees this transaction's own
  # inserts), `:retired` when a merge removed the row that held it (§3).
  #
  # A row whose fields carry the hash's separator is also looked up by the
  # hash the Sprint 15 formula gave it (E25 S5, F36), and one whose security's
  # name has a joined form by the hash over that form, or over the name the
  # file writes where the parser joined it (`ImportHash.identifying/2`): a row
  # stored under an earlier reading, or from the other format, keeps being
  # recognised, so nothing books twice.
  # The dry run (H53) stores nothing, so a row repeating one it would have
  # inserted is found in its own record first.
  defp hash_layer(hashes, state) do
    cond do
      Enum.any?(hashes, &MapSet.member?(state.run_hashes, &1)) -> :hash
      Repo.exists?(from(t in Transaction, where: t.import_hash in ^hashes)) -> :hash
      Repo.exists?(from(r in RetiredImportHash, where: r.import_hash in ^hashes)) -> :retired
      true -> nil
    end
  end

  # ADR-0050 as amended on 2026-11-01 (#1313): another portfolio holds the
  # row's content hash and the operator did not include it. Nothing resolves,
  # nothing is created, nothing books.
  defp record_held_back(state, %Entry{} = entry, other_id) do
    state
    |> Map.put(:outcome, {:held_back, other_id})
    |> Map.update!(:result, fn %Result{} = r ->
      %Result{
        r
        | held_back_entries: [
            %{
              row: entry.source_row,
              portfolio_id: other_id,
              # The name as the apply saw it, under its locks.
              portfolio_name: state |> Map.get(:held_back_names, %{}) |> Map.get(other_id, ""),
              companion: entry.companion_index != nil
            }
            | r.held_back_entries
          ]
      }
    end)
  end

  defp record_skip(state, %Entry{} = entry, reason) when is_binary(reason) do
    state
    |> Map.put(:outcome, :skipped)
    |> Map.update!(:result, fn %Result{} = r ->
      %Result{
        r
        | skipped_entries: [%{row: entry.source_row, reason: reason} | r.skipped_entries]
      }
    end)
  end

  # Past the hash: the accounts resolve first, without creating anything, so
  # an internal transfer (§5) is recognised before its security could be
  # created; then the security; then the economic and in-run layers decide;
  # only a row that inserts materializes the accounts it names (§4).
  defp do_process_entry(%Entry{} = entry, import_hash, state) do
    refs = account_refs(entry, state)

    cond do
      internal_transfer?(entry, refs) ->
        {:ok, record_internal_transfer(state, entry)}

      # A held-back row (#1313) books nothing, so it needs no name.
      is_integer(state.held_back_hit) and ambiguous_ref(refs) != nil ->
        {:ok, record_held_back(state, entry, state.held_back_hit)}

      ambiguous = ambiguous_ref(refs) ->
        {:error, ambiguous_account_error(ambiguous, state)}

      true ->
        resolve_and_insert(entry, import_hash, refs, state)
    end
  end

  defp resolve_and_insert(entry, import_hash, refs, state) do
    case resolve_security(entry, state) do
      # A surfaced-but-undecided security (§2 fail closed): the entry is
      # reported in `unresolved_entries` and creates nothing. A row another
      # portfolio already holds (#1313) is held back whatever its security's
      # state: it books nothing either way, so it needs no decision.
      {:skip, state} ->
        {:ok, hold_back_unresolved(state, entry)}

      {:held_back, state} ->
        {:ok, state}

      {:ok, state, security_id} ->
        ids = Map.put(refs, :security_id, security_id)

        insert_transaction(
          entry,
          build_transaction_attrs(entry, state, ids, import_hash),
          state
        )

      {:error, _} = error ->
        error
    end
  end

  defp hold_back_unresolved(%{held_back_hit: other_id} = state, entry)
       when is_integer(other_id) do
    state
    |> Map.update!(:result, fn %Result{unresolved_entries: [_this_row | rest]} = r ->
      %Result{r | unresolved_entries: rest}
    end)
    |> record_held_back(entry, other_id)
  end

  defp hold_back_unresolved(state, _entry), do: state

  # ADR-0050 §4: an ambiguous name is never guessed. The row passed the hash
  # check, so it needs the name, and the apply refuses it unmapped.
  defp ambiguous_ref(refs) do
    Enum.find_value(refs, fn
      {_leg, {:ambiguous, _kind, _pp_name} = ref} -> ref
      _other -> nil
    end)
  end

  defp ambiguous_account_error({:ambiguous, kind, pp_name}, state) do
    ids = Map.fetch!(state.ambiguous_names, {kind, pp_name})
    {:ambiguous_account_name, account_kind(kind), pp_name, ids}
  end

  defp account_kind(:cash), do: :cash_account
  defp account_kind(:depot), do: :securities_account

  # --- security resolution (ADR-0029 §2 ladder) ---

  defp resolve_security(%Entry{security: nil}, state), do: {:ok, state, nil}

  defp resolve_security(%Entry{} = entry, state) do
    ref = SecurityResolver.effective_ref(entry)

    if SecurityResolver.blank_ref?(ref) do
      {:ok, state, nil}
    else
      resolve_security_ref(entry, ref, SecurityResolver.key(ref), state)
    end
  end

  # One decision per unique reference key, memoized for the run: repeated
  # rows reuse it (each still labeled/reported individually), so a key can
  # never resolve two ways within one apply.
  defp resolve_security_ref(entry, ref, key, state) do
    case Map.fetch(state.key_resolutions, key) do
      {:ok, {:security, id, tier}} ->
        {:ok, state |> track_resolved_security(id) |> maybe_record_alias(entry, ref, tier, id),
         id}

      {:ok, {:unresolved, cause}} ->
        {:skip, record_unresolved(state, entry, key, cause)}

      :error ->
        first_resolution(entry, ref, key, state)
    end
  end

  # A remap ran at apply start and left its resolution cached, so the only
  # mapping a first resolution can meet is a `:create` acknowledgment.
  defp first_resolution(entry, ref, key, state) do
    case Map.fetch(state.security_mappings, key) do
      {:ok, :create} ->
        create_unless_held_back(entry, ref, key, state)

      {:ok, _executed_at_start} ->
        {:error, {:invalid_security_mapping, key}}

      :error ->
        with :ok <- revalidate_against_approval(ref, key, state) do
          ladder_resolution(entry, ref, key, state)
        end
    end
  end

  # Preview→apply revalidation (§2): re-run the ladder against the pristine
  # (transaction-start) index and abort when the outcome differs from what
  # the preview approved. Overridden keys skip this — their decision IS the
  # approval — and a key the preview never showed is likewise a divergence.
  defp revalidate_against_approval(_ref, _key, %{approved_resolutions: nil}), do: :ok

  defp revalidate_against_approval(ref, key, %{approved_resolutions: approved} = state) do
    # A plain create that has become config-at-risk since the preview is a
    # divergence from the approved `:create`, not a silent drop into
    # unresolved_entries: the digest folds the risk in, so it aborts back to
    # the preview (ADR-0029 §2). The preview's plan carries the same digest
    # (`SecurityResolver.approval/2`, #1203).
    digest = SecurityResolver.approval(ref, state.pristine_index)

    if Map.get(approved, key) == digest do
      :ok
    else
      {:error, {:resolution_diverged, key}}
    end
  end

  defp ladder_resolution(entry, ref, key, state) do
    case SecurityResolver.resolve(ref, state.live_index) do
      {:match, security, tier} ->
        state =
          state
          |> cache_resolution(key, {:security, security.id, tier})
          |> track_resolved_security(security.id)
          |> maybe_record_alias(entry, ref, tier, security.id)

        {:ok, state, security.id}

      {:conflict, conflict} ->
        mark_unresolved(entry, key, state, conflict_cause(conflict))

      :create ->
        case SecurityResolver.config_at_risk(ref, state.live_index) do
          [] ->
            create_unless_held_back(entry, ref, key, state)

          at_risk ->
            cause = {:config_at_risk, Enum.map(at_risk, &named(&1.security))}
            mark_unresolved(entry, key, state, cause)
        end
    end
  end

  # ADR-0050 as amended on 2026-11-01 (#1313): a row another portfolio
  # already holds creates nothing, so a security it alone would create is
  # not created (the closing act). The decision is not cached: a later row
  # of the same security that is not held back still creates it. No
  # booking of this portfolio can be on a security the catalog lacks, so
  # judging the hold-back here loses no duplicate the economic layer would
  # have found.
  defp create_unless_held_back(entry, ref, key, state) do
    case Map.get(state, :held_back_hit) do
      other_id when is_integer(other_id) -> {:held_back, record_held_back(state, entry, other_id)}
      _not_held_back -> create_security(entry, ref, key, state)
    end
  end

  defp mark_unresolved(entry, key, state, cause) do
    state = cache_resolution(state, key, {:unresolved, cause})
    {:skip, record_unresolved(state, entry, key, cause)}
  end

  @typedoc """
  Why no security resolves for a row (ADR-0029 §2), as each of the result's
  `unresolved_entries` carries it in `cause`, beside its English `reason`:
  several securities share the tier's identifier, a likely match differs
  on a stronger identifier, the identifiers point at different securities,
  or a creation would strand strategy configuration. The Imports page
  states it in its own words.
  """
  @type unresolved_cause ::
          {:ambiguous, atom(), pos_integer()}
          | {:identifier_veto, named()}
          | {:cross_tier, [named()]}
          | {:config_at_risk, [named()]}

  @typedoc "A security the cause names, by id and name."
  @type named :: %{id: integer(), name: String.t()}

  defp conflict_cause(%{type: :ambiguous, tier: tier, candidates: candidates}),
    do: {:ambiguous, tier, length(candidates)}

  defp conflict_cause(%{type: :identifier_veto, candidates: [candidate]}),
    do: {:identifier_veto, named(candidate)}

  defp conflict_cause(%{type: :cross_tier, candidates: candidates}),
    do: {:cross_tier, Enum.map(candidates, &named/1)}

  defp named(security), do: %{id: security.id, name: security.name}

  # The result's English text of each cause, unchanged since the reasons
  # were plain text.
  defp unresolved_text({:ambiguous, tier, count}),
    do: "ambiguous match: #{count} existing securities share the #{tier_word(tier)}"

  defp unresolved_text({:identifier_veto, candidate}) do
    "conflicts with \"#{candidate.name}\" (security ##{candidate.id}) on a " <>
      "stronger identifier — possibly an unrecorded ISIN change (ADR-0029 §3)"
  end

  defp unresolved_text({:cross_tier, candidates}) do
    names = Enum.map_join(candidates, ", ", &"\"#{&1.name}\" (##{&1.id})")
    "identifiers point at different existing securities: #{names}"
  end

  defp unresolved_text({:config_at_risk, at_risk}) do
    names = Enum.map_join(at_risk, ", ", &"\"#{&1.name}\" (##{&1.id})")

    "creating it would strand strategy configuration (category assignments " <>
      "or position targets) on: #{names} — requires an explicit decision"
  end

  defp tier_word(:wkn), do: "WKN"
  defp tier_word(:ticker), do: "ticker and currency"
  defp tier_word(:name), do: "name and currency"
  defp tier_word(other), do: to_string(other)

  # --- explicit security mappings (§2 overrides / API-shaped twin) ---

  # ADR-0050 §3: the operator's remaps — and the ISIN change a remap records —
  # run from the mapping at apply start, in the order the file first names
  # their keys, not from the first row that reaches them, so a key whose rows
  # are all hash hits still gets the decision the preview confirmed. A
  # `:create` acknowledgment stays lazy: it creates on the first row that
  # reaches it, because a security no inserted row needs would be exactly the
  # duplicate the hash-first order prevents. A mapping of a key the file does
  # not carry is not executed.
  #
  # One key standing for two references of the file fails closed (E25 S5,
  # F36): the apply is refused before any row, never decided twice.
  defp execute_security_mappings(flat_entries, state) do
    with {:ok, keyed} <-
           flat_entries
           |> Enum.flat_map(&file_ref/1)
           |> SecurityResolver.unique_keys(state.security_key) do
      Enum.reduce_while(keyed, {:ok, state}, fn {key, ref}, {:ok, state} ->
        case execute_security_mapping(ref, key, Map.get(state.security_mappings, key), state) do
          {:ok, state} -> {:cont, {:ok, state}}
          {:error, _} = error -> {:halt, error}
        end
      end)
    end
  end

  defp file_ref(%Entry{security: nil}), do: []

  defp file_ref(%Entry{} = entry) do
    ref = SecurityResolver.effective_ref(entry)
    if SecurityResolver.blank_ref?(ref), do: [], else: [ref]
  end

  defp execute_security_mapping(_ref, _key, nil, state), do: {:ok, state}
  defp execute_security_mapping(_ref, _key, :create, state), do: {:ok, state}

  defp execute_security_mapping(ref, key, {:existing, id}, state) when is_integer(id) do
    apply_existing_mapping(ref, key, id, false, state)
  end

  defp execute_security_mapping(ref, key, {:existing, id, :record_isin_change}, state)
       when is_integer(id) do
    apply_existing_mapping(ref, key, id, true, state)
  end

  defp execute_security_mapping(_ref, key, _other, _state) do
    {:error, {:invalid_security_mapping, key}}
  end

  defp apply_existing_mapping(ref, key, id, record_change?, state) do
    case Map.fetch(state.live_index.securities_by_id, id) do
      :error ->
        # ADR-0050 §10: a remap onto a security merged away since the preview
        # names the survivor; one deleted without a merge is invalid.
        case Lifecycle.merged_into(:security, id) do
          nil ->
            {:error, {:invalid_security_mapping, key}}

          survivor ->
            diverged = %{kind: :security, key: key, id: id, merged_into: survivor}
            {:error, {:resolution_diverged, diverged}}
        end

      {:ok, security} ->
        case maybe_record_isin_change(state, security, ref, key, record_change?) do
          {:ok, state, security, recorded?} ->
            state =
              state
              |> cache_resolution(key, {:security, security.id, :override})
              |> track_security_override(key, security.id, recorded?)

            {:ok, state}

          {:error, _} = error ->
            error
        end
    end
  end

  # Override durability (§2): a remap whose entry ISIN differs from the
  # matched security's current ISIN can record it as a §3 ISIN change in the
  # same journaled transaction, so the decision persists for future imports.
  # No-ops (no entry ISIN, equal ISINs, an ISIN-less target with no current
  # ISIN to alias, or the change already recorded) skip silently so a
  # re-apply after a divergence abort stays idempotent.
  defp maybe_record_isin_change(state, security, _ref, _key, false),
    do: {:ok, state, security, false}

  defp maybe_record_isin_change(state, security, %{isin: nil}, _key, true),
    do: {:ok, state, security, false}

  defp maybe_record_isin_change(state, %Security{isin: nil} = security, _ref, _key, true),
    do: {:ok, state, security, false}

  defp maybe_record_isin_change(state, %Security{} = security, %{isin: entry_isin}, key, true) do
    cond do
      security.isin == entry_isin ->
        {:ok, state, security, false}

      already_alias_of?(state.live_index, entry_isin, security.id) ->
        {:ok, state, security, false}

      true ->
        case Catalog.record_isin_change(Actor.import_session(), security, entry_isin) do
          {:ok, %{security: updated}} ->
            {:ok, update_index_after_isin_change(state, security, updated), updated, true}

          {:error, changeset} ->
            {:error, {:record_isin_change_failed, key, changeset}}
        end
    end
  end

  defp already_alias_of?(index, isin, security_id) do
    case Map.fetch(index.by_former_isin, isin) do
      {:ok, %Security{id: ^security_id}} -> true
      _other -> false
    end
  end

  defp update_index_after_isin_change(state, %Security{} = before, %Security{} = updated) do
    Map.update!(state, :live_index, fn index ->
      %{
        index
        | securities_by_id: Map.put(index.securities_by_id, updated.id, updated),
          by_isin: index.by_isin |> Map.delete(before.isin) |> Map.put(updated.isin, updated),
          by_former_isin:
            index.by_former_isin |> Map.delete(updated.isin) |> Map.put(before.isin, updated),
          by_wkn: replace_in_groups(index.by_wkn, updated),
          by_ticker_ccy: replace_in_groups(index.by_ticker_ccy, updated),
          by_name_ccy: replace_in_groups(index.by_name_ccy, updated),
          by_name: replace_in_groups(index.by_name, updated),
          by_ticker: replace_in_groups(index.by_ticker, updated)
      }
    end)
  end

  defp replace_in_groups(map, %Security{} = updated) do
    Map.new(map, fn {group_key, securities} ->
      {group_key, Enum.map(securities, &if(&1.id == updated.id, do: updated, else: &1))}
    end)
  end

  # Labels an alias-tier hit in the result ("matched via former ISIN") so the
  # imports view can surface which entries resolved through a recorded
  # ISIN change (ADR-0029 §3).
  defp maybe_record_alias(state, %Entry{} = entry, ref, :former_isin, security_id) do
    Map.update!(state, :result, fn %Result{} = r ->
      match = %{row: entry.source_row, former_isin: ref.isin, security_id: security_id}
      %Result{r | alias_matches: [match | r.alias_matches]}
    end)
  end

  defp maybe_record_alias(state, _entry, _ref, _tier, _security_id), do: state

  defp record_unresolved(state, %Entry{} = entry, key, cause) do
    state
    |> Map.put(:outcome, {:unresolved, key, cause})
    |> Map.update!(:result, fn %Result{} = r ->
      unresolved = %{
        row: entry.source_row,
        key: key,
        reason: unresolved_text(cause),
        cause: cause
      }

      %Result{r | unresolved_entries: [unresolved | r.unresolved_entries]}
    end)
  end

  defp track_security_override(state, key, security_id, recorded_isin_change?) do
    Map.update!(state, :result, fn %Result{} = r ->
      override = %{
        key: key,
        security_id: security_id,
        recorded_isin_change: recorded_isin_change?
      }

      %Result{r | security_overrides: [override | r.security_overrides]}
    end)
  end

  defp cache_resolution(state, key, resolution) do
    Map.update!(state, :key_resolutions, &Map.put(&1, key, resolution))
  end

  defp create_security(_entry, ref, key, state) do
    # Tag PP-imported securities so `Portfolixir.Catalog.QuoteSync`
    # routes them to the Yahoo adapter (uses bare ticker_symbol).
    # CSV-only entries lack a ticker — they'll still be tagged and the
    # user can fill in a ticker afterwards to enable sync.
    attrs = %{
      name: ref.name || "(unnamed)",
      isin: ref.isin,
      wkn: ref.wkn,
      ticker_symbol: ref.ticker,
      currency_code: ref.currency || state.default_currency,
      provider: "portfolio_performance",
      feed: "PORTFOLIO_PERFORMANCE"
    }

    case write_security(attrs, state) do
      {:ok, security, state} ->
        state =
          state
          |> Map.update!(:live_index, &SecurityResolver.put_security(&1, security))
          |> cache_resolution(key, {:security, security.id, :created})
          |> bump_result(:created_securities)
          |> track_created_security(security.id)
          |> track_resolved_security(security.id)

        {:ok, state, security.id}

      {:error, changeset} ->
        {:error, {:security_create_failed, changeset}}
    end
  end

  # The apply creates the security through the catalog's journaled write. The
  # dry run (H53) keeps it in memory under the next negative id, refused
  # where its changeset refuses it, as the write would refuse it; what only
  # the database checks (a unique index the index already rules out) it does
  # not reach.
  defp write_security(attrs, %{simulate: true} = state) do
    attrs
    |> then(&Security.changeset(%Security{}, &1))
    |> simulated_row(state)
  end

  defp write_security(attrs, state) do
    with {:ok, security} <- Catalog.create_security(Actor.import_session(), attrs),
         do: {:ok, security, state}
  end

  # A changeset's row, held in memory under the next negative id (H53).
  defp simulated_row(%Ecto.Changeset{valid?: true} = changeset, state) do
    id = state.next_simulated_id
    row = changeset |> Ecto.Changeset.apply_changes() |> Map.put(:id, id)
    {:ok, row, %{state | next_simulated_id: id - 1}}
  end

  defp simulated_row(%Ecto.Changeset{} = changeset, _state), do: {:error, changeset}

  # --- account resolution (ADR-0050 §4: resolving creates nothing) ---

  # Each of a row's four account names resolves to the id of an account that
  # exists (mapped onto an existing record, found by live or former name, or
  # materialized earlier in this run), to `{:ambiguous, kind, pp_name}` for a
  # name whose resolution tier names several accounts, or to
  # `{:pending, :cash | :depot, pp_name}`, one a `create` choice or an
  # unmatched name would create. Two legs are one account when their refs are
  # equal: the same id, or the same file name.
  defp account_refs(%Entry{} = entry, state) do
    %{
      cash_id: account_ref(:cash, entry.pp_account_name, state.cash_by_name, state),
      counter_cash_id:
        account_ref(:cash, entry.pp_counter_account_name, state.cash_by_name, state),
      depot_id: account_ref(:depot, entry.pp_portfolio_name, state.depot_by_name, state),
      counter_depot_id:
        account_ref(:depot, entry.pp_counter_portfolio_name, state.depot_by_name, state)
    }
  end

  defp account_ref(_kind, nil, _by_name, _state), do: nil

  defp account_ref(kind, pp_name, by_name, state) do
    cond do
      Map.has_key?(by_name, pp_name) -> Map.fetch!(by_name, pp_name)
      Map.has_key?(state.ambiguous_names, {kind, pp_name}) -> {:ambiguous, kind, pp_name}
      true -> {:pending, kind, pp_name}
    end
  end

  # ADR-0050 §5: a transfer whose two legs resolve to one account can never be
  # inserted (its CHECK rejects equal legs), and it is economically void.
  defp internal_transfer?(%Entry{kind: "cash_transfer"}, %{cash_id: a, counter_cash_id: b}),
    do: not is_nil(a) and a == b

  defp internal_transfer?(%Entry{kind: "security_transfer"}, %{depot_id: a, counter_depot_id: b}),
    do: not is_nil(a) and a == b

  defp internal_transfer?(_entry, _refs), do: false

  defp record_internal_transfer(state, %Entry{} = entry) do
    {pp_name, pp_counter_name} =
      case entry.kind do
        "security_transfer" -> {entry.pp_portfolio_name, entry.pp_counter_portfolio_name}
        _cash_transfer -> {entry.pp_account_name, entry.pp_counter_account_name}
      end

    transfer = %{
      row: entry.source_row,
      kind: entry.kind,
      date: entry.date,
      gross_amount: entry.gross_amount,
      quantity: entry.quantity,
      currency_code: entry.currency_code,
      security_name: entry.security && entry.security[:name],
      pp_name: pp_name,
      pp_counter_name: pp_counter_name,
      reason: "skipped: both legs resolve to one account, so the transfer is void"
    }

    state
    |> Map.put(:outcome, :internal_transfer)
    |> Map.update!(:result, fn %Result{} = r ->
      %Result{r | internal_transfers: [transfer | r.internal_transfers]}
    end)
  end

  # --- lazy creation (ADR-0050 §4) ---

  # Runs only for a row that inserts: every pending account the row's attrs
  # name is created now, a depot's linked cash account with it where that is
  # pending too. A pending depot of the primary leg links to the row's own cash
  # account; an unmapped counter depot falls back to the portfolio's first
  # cash account (a SECURITY_TRANSFER may carry no cash side). The user can
  # re-wire either after the import.
  defp materialize_accounts(%Entry{} = entry, attrs, state) do
    with {:ok, state, attrs} <-
           materialize(attrs, :cash_account_id, state, &materialize_cash(&1, entry, &2)),
         {:ok, state, attrs} <-
           materialize(attrs, :counter_cash_account_id, state, &materialize_cash(&1, entry, &2)),
         {:ok, state, attrs} <-
           materialize(
             attrs,
             :securities_account_id,
             state,
             &materialize_depot(&1, entry, &2, :row)
           ) do
      materialize(
        attrs,
        :counter_securities_account_id,
        state,
        &materialize_depot(&1, entry, &2, :counter)
      )
    end
  end

  defp materialize(attrs, field, state, create) do
    case Map.get(attrs, field) do
      {:pending, _kind, pp_name} ->
        with {:ok, state, id} <- create.(pp_name, state) do
          {:ok, state, Map.put(attrs, field, id)}
        end

      _id_or_nil ->
        {:ok, state, attrs}
    end
  end

  defp materialize_cash(pp_name, %Entry{} = entry, state) do
    case Map.fetch(state.cash_by_name, pp_name) do
      {:ok, id} ->
        {:ok, state, id}

      :error ->
        # A `create` choice carries its name and the currency of the file's
        # bookings on that account; an unmatched name is created as named, in
        # the currency of the row that creates it.
        %{name: name, currency_code: currency} =
          Map.get(state.pending_cash, pp_name, %{
            name: pp_name,
            currency_code: entry.currency_code || state.default_currency
          })

        create_cash(pp_name, name, currency, state)
    end
  end

  defp create_cash(pp_name, name, currency, state) do
    attrs = %{portfolio_id: state.portfolio_id, name: name, currency_code: currency}

    case write_account(CashAccount, attrs, state) do
      {:ok, cash, state} ->
        state =
          state
          |> Map.update!(:simulated_currencies, &simulated_currency(&1, cash))
          |> Map.update!(:cash_by_name, &Map.put(&1, pp_name, cash.id))
          |> Map.update!(:pending_cash, &Map.delete(&1, pp_name))
          |> bump_result(:created_cash_accounts)
          |> track_created_account(:created_cash_account_ids, cash.id)

        {:ok, state, cash.id}

      {:error, changeset} ->
        {:error, {:cash_create_failed, name, changeset}}
    end
  end

  defp materialize_depot(pp_name, %Entry{} = entry, state, leg) do
    case Map.fetch(state.depot_by_name, pp_name) do
      {:ok, id} ->
        {:ok, state, id}

      :error ->
        with {:ok, state, name, cash_id} <- depot_spec(pp_name, entry, state, leg) do
          create_depot(pp_name, name, cash_id, state)
        end
    end
  end

  defp depot_spec(pp_name, entry, state, leg) do
    case Map.fetch(state.pending_depots, pp_name) do
      {:ok, %{name: name, cash: {:existing, cash_id}}} ->
        {:ok, state, name, cash_id}

      {:ok, %{name: name, cash: {:pp, pp_cash}}} ->
        with {:ok, state, cash_id} <- materialize_cash(pp_cash, entry, state) do
          {:ok, state, name, cash_id}
        end

      :error ->
        unmatched_depot_cash(pp_name, entry, state, leg)
    end
  end

  defp unmatched_depot_cash(pp_name, %Entry{pp_account_name: nil}, _state, :row),
    do: {:error, {:depot_needs_cash, pp_name}}

  defp unmatched_depot_cash(pp_name, %Entry{pp_account_name: pp_cash} = entry, state, :row) do
    with {:ok, state, cash_id} <- materialize_cash(pp_cash, entry, state) do
      {:ok, state, pp_name, cash_id}
    end
  end

  defp unmatched_depot_cash(pp_name, _entry, state, :counter) do
    case List.first(Map.values(state.cash_by_name)) || first_cash_account_id(state) do
      nil -> {:error, {:counter_depot_needs_cash, pp_name}}
      cash_id -> {:ok, state, pp_name, cash_id}
    end
  end

  defp first_cash_account_id(state) do
    Repo.one(
      from(c in CashAccount,
        where: c.portfolio_id == ^state.portfolio_id,
        order_by: [asc: c.name, asc: c.id],
        limit: 1,
        select: c.id
      )
    )
  end

  defp create_depot(pp_name, name, cash_id, state) do
    attrs = %{portfolio_id: state.portfolio_id, cash_account_id: cash_id, name: name}

    case write_account(SecuritiesAccount, attrs, state) do
      {:ok, depot, state} ->
        state =
          state
          |> Map.update!(:depot_by_name, &Map.put(&1, pp_name, depot.id))
          |> Map.update!(:pending_depots, &Map.delete(&1, pp_name))
          |> bump_result(:created_securities_accounts)
          |> track_created_account(:created_securities_account_ids, depot.id)

        {:ok, state, depot.id}

      {:error, changeset} ->
        {:error, {:depot_create_failed, name, changeset}}
    end
  end

  # The apply creates an account through the portfolio's journaled write,
  # under the name guard; the dry run (H53) keeps it in memory, refused where
  # its changeset refuses it. The name it creates is one the resolution found
  # nowhere in the portfolio, so the guard would pass it.
  defp write_account(schema, attrs, %{simulate: true} = state),
    do: schema |> struct() |> schema.changeset(attrs) |> simulated_row(state)

  defp write_account(CashAccount, attrs, state) do
    with {:ok, cash} <- Portfolios.create_cash_account(Actor.import_session(), attrs),
         do: {:ok, cash, state}
  end

  defp write_account(SecuritiesAccount, attrs, state) do
    with {:ok, depot} <- Portfolios.create_securities_account(Actor.import_session(), attrs),
         do: {:ok, depot, state}
  end

  defp simulated_currency(currencies, %CashAccount{id: id, currency_code: currency})
       when id < 0,
       do: Map.put(currencies, id, currency)

  defp simulated_currency(currencies, _cash), do: currencies

  # --- transaction attrs by kind ---

  defp build_transaction_attrs(%Entry{} = entry, state, ids, import_hash) do
    base = %{
      portfolio_id: state.portfolio_id,
      type: entry.kind,
      date: entry.date,
      currency_code: entry.currency_code || state.default_currency,
      notes: entry.note,
      gross_amount: entry.gross_amount,
      fees: entry.fees || Decimal.new(0),
      taxes: entry.taxes || Decimal.new(0),
      import_hash: import_hash
    }

    extras =
      case entry.kind do
        kind when kind in ["buy", "sell"] ->
          %{
            security_id: ids.security_id,
            securities_account_id: ids.depot_id,
            cash_account_id: ids.cash_id,
            quantity: entry.quantity,
            price: entry.price
          }
          |> Map.merge(settlement_legs(entry, state, ids.security_id))

        "dividend" ->
          %{
            security_id: ids.security_id,
            securities_account_id: ids.depot_id,
            cash_account_id: ids.cash_id,
            quantity: entry.quantity
          }

        # ADR-0051's amendment of 2026-10-09 (#928): an interest booking
        # keeps the security its row names, a bond's coupon its bond, and no
        # depot: a CSV interest row names none, and a JSON row's `portfolio`
        # stays unread, so no depot is created for a coupon. A row naming
        # no security stores none.
        "interest" ->
          %{cash_account_id: ids.cash_id, security_id: ids.security_id}

        kind when kind in ["deposit", "removal"] ->
          %{cash_account_id: ids.cash_id}

        kind when kind in ["fee", "tax", "tax_refund"] ->
          %{
            cash_account_id: ids.cash_id,
            security_id: ids.security_id,
            securities_account_id: ids.depot_id
          }

        "cash_transfer" ->
          %{
            cash_account_id: ids.cash_id,
            counter_cash_account_id: ids.counter_cash_id
          }

        kind when kind in ["inbound_delivery", "outbound_delivery"] ->
          # The parsed per-share price (PP CSV `Kurs`) is persisted so a
          # priced inbound delivery enters the holdings cost fold with its
          # real cost (#585). The outbound price is data retention only —
          # the cost fold removes cost at the running average. A price-less
          # delivery keeps `price: nil` (zero cost, unchanged).
          %{
            security_id: ids.security_id,
            securities_account_id: ids.depot_id,
            quantity: entry.quantity,
            price: entry.price
          }

        "security_transfer" ->
          %{
            security_id: ids.security_id,
            securities_account_id: ids.depot_id,
            counter_securities_account_id: ids.counter_depot_id,
            quantity: entry.quantity
          }
      end

    Map.merge(base, extras)
  end

  # ADR-0033 (issue #569): a Portfolio Performance export books a
  # cross-currency trade in the ACCOUNT currency, so the row alone carries no
  # security-currency leg. Persist the ADR-0015 settlement fields at write
  # time — `settlement_amount` is the account-currency trade amount (read
  # off the cash amount net of fees and taxes, the settlement guard's
  # relation inverted, #395: PP prints the per-share Kurs rounded, so
  # quantity × Kurs can miss that amount by more than the guard's cent;
  # quantity × price only without a cash amount). The cash amount is the
  # entry's `gross_amount`: a JSON row's `amount`, a CSV row's Gesamtpreis,
  # or a converter-written row's Betrag (ADR-0053 §1), less a tax refund
  # split off a sale and plus one split off a purchase (§5, A1); the Betrag
  # PP writes beside a Gesamtpreis is its gross value, not the cash.
  # `security_amount`
  # is that amount converted through
  # the STORED hub rate at the booking date, `settlement_fx_rate` their
  # ratio — so the cost fold can carry an honest cost pair without any
  # read-time rate lookup. No stored rate for the booking date means no
  # derivable native leg: the fields stay nil and the position's
  # decomposition reads honestly unavailable, never a guess (requirement 4).
  defp settlement_legs(%Entry{} = entry, state, security_id) do
    entry_currency = entry.currency_code || state.default_currency

    with true <- is_integer(security_id),
         %Security{currency_code: security_currency} <-
           Map.get(state.live_index.securities_by_id, security_id),
         true <- is_binary(security_currency) and security_currency != entry_currency,
         %Decimal{} = quantity <- entry.quantity,
         %Decimal{} = price <- entry.price,
         %Date{} = date <- entry.date do
      settlement_amount =
        SettlementGuard.trade_amount(entry.kind, entry.gross_amount, entry.fees, entry.taxes) ||
          Decimal.mult(quantity, price)

      derived_settlement_legs(settlement_amount, entry_currency, security_currency, date)
    else
      _no_derivable_native_leg -> %{}
    end
  end

  @doc """
  The ADR-0015 settlement legs the import stores for a cross-currency trade
  whose trade amount in the account currency is `settlement_amount`
  (ADR-0033): that amount converted through the STORED hub rate at the
  booking `date` into the security's currency (`security_amount`), and
  their ratio, rounded to six places (`settlement_fx_rate`). `%{}` when no
  stored rate converts it, or it converts to zero: no native leg is derived
  then, never a guess. The cash correction of ADR-0053 §6 derives a
  corrected trade's legs here too, so they are the legs a fresh import of
  the row stores.
  """
  @spec derived_settlement_legs(Decimal.t(), String.t(), String.t(), Date.t()) :: map()
  def derived_settlement_legs(
        %Decimal{} = settlement_amount,
        account_currency,
        security_currency,
        %Date{} = date
      ) do
    with {:ok, %Decimal{} = security_amount} <-
           Fx.convert(settlement_amount, account_currency, security_currency, date),
         false <- Decimal.equal?(security_amount, 0) do
      %{
        security_amount: security_amount,
        settlement_amount: settlement_amount,
        settlement_fx_rate: settlement_amount |> Decimal.div(security_amount) |> Decimal.round(6)
      }
    else
      _no_derivable_native_leg -> %{}
    end
  end

  # `collapse?` is false only for a companion whose parent did not collapse
  # (E25 S5, F37): the in-run key would take two equal refunds of two
  # different rows for one.
  defp insert_transaction(entry, attrs, state, collapse? \\ true) do
    [%{booked: key} | _] = readings = economic_readings(entry, attrs)
    state = record_economic_keys(state, entry, readings)

    # Two-layer idempotency (#533): the stored content `import_hash` skips exact
    # re-inserts (and exact within-file duplicates), and since ADR-0050 §3 it
    # runs first, in `process_entry/2`, before anything resolves. On top of
    # that, a stable, formatting-tolerant key over the *resolved* DB identity
    # (portfolio, security/account ids, normalized decimals) skips a re-import
    # whose only difference is PP-export drift (decimal precision, or a
    # security rename when matched by ISIN). The key set is a PRE-import
    # snapshot and is deliberately NOT extended during the import: `time` is
    # not persisted on a transaction, so two legitimate same-day/same-amount
    # bookings (distinct only by time) must not collapse — within-file
    # de-duplication is the hash's job, not this key's.
    #
    # A row naming a pending account (ADR-0050 §4) carries a
    # `{:pending, kind, pp_name}` placeholder in its key, which matches no
    # existing and no earlier inserted booking: nothing was booked on an
    # account that does not exist yet.
    #
    # ADR-0053 §4 and A4: a Portfolio Performance CSV row books its
    # Gesamtpreis, a row with a split-off refund its cash cell less the
    # refund, and a JSON trade with one a price from its gross value, while a
    # booking stored before holds the file's amount and the old price, so
    # the pre-import set is also asked under that old reading.
    cond do
      booked_before?(state.existing_dedup_keys, readings) ->
        {:ok, record_duplicate(state, entry, :economics)}

      collapse? and MapSet.member?(state.seen_run_keys, run_key(key, entry)) ->
        {:ok, state |> bump_result(:skipped_duplicates) |> record_collapsed(entry)}

      # ADR-0050 as amended on 2026-11-01 (#1313): a row every layer would
      # book, but whose content hash another portfolio holds, is held back
      # unless the operator included that portfolio. It is judged last, so
      # a booking this portfolio already has still counts as one, and the
      # row's economic keys are read as before (ADR-0053 A12); nothing is
      # materialized for it.
      Map.get(state, :held_back_hit) |> is_integer() ->
        {:ok, record_held_back(state, entry, state.held_back_hit)}

      true ->
        with {:ok, state, attrs} <- materialize_accounts(entry, attrs, state) do
          insert_new_transaction(entry, attrs, run_key(DedupKey.of(attrs), entry), state)
        end
    end
  end

  # ADR-0053 A12 (#1205): the economic keys a row reached, under each of its
  # readings, for the import correction to find a drifted re-export's
  # booking by its figures (`economic_keys/2`): the very keys
  # `booked_before?/2` asks, so the correction can find every booking this
  # check takes for the row's. Only a row past the hash layer gets here, its
  # accounts and security resolved.
  defp record_economic_keys(state, %Entry{} = entry, readings) do
    Map.update!(
      state,
      :economic_keys,
      &Map.put(&1, {entry.source_row, entry.companion_index}, readings)
    )
  end

  # ADR-0053 §4 and A4: the economic key under both readings of a row,
  # against the pre-import set only. A row whose hash inputs differ from what
  # it books (a CSV row's Betrag beside the Gesamtpreis it books, a cash cell
  # beside the cash it books less a split-off refund, a JSON trade's old
  # price beside its price from the gross value) is a duplicate when either
  # key is stored: the booked cash and price, or the hash's amount and price,
  # which is what the importer booked before. A drifted re-export (a time of
  # day changed, so no hash matches) of a row booked under the old reading is
  # still recognised and not booked twice. It errs towards "already booked",
  # as ADR-0029's legacy hash does, and the result names the row it skipped.
  # The in-run key is the booked one alone.
  #
  # ADR-0051's amendment of 2026-10-09 (#928, I11): an interest row naming a
  # security is also asked for **with no security**, under each of those
  # readings, because the importer stored every interest booking without its
  # security before. A coupon stored then is recognised in a drifted
  # re-export and not booked twice; a pair of equal coupons of two bonds an
  # earlier import collapsed into one booking books nothing either.
  defp booked_before?(existing_keys, readings) do
    Enum.any?(readings, fn %{booked: booked, old: old} ->
      MapSet.member?(existing_keys, booked) or MapSet.member?(existing_keys, old)
    end)
  end

  # The keys of every reading a stored booking of the row may hold, as
  # `economic_keys/2` answers them: the booked one and the hash's old one,
  # and both again without the security of an interest row that names one.
  defp economic_readings(%Entry{} = entry, attrs) do
    for reading <- [attrs | without_security(attrs)] do
      old = with %{} = old_attrs <- old_reading(entry, reading), do: DedupKey.of(old_attrs)
      %{booked: DedupKey.of(reading), old: old}
    end
  end

  defp without_security(%{type: "interest", security_id: security_id} = attrs)
       when not is_nil(security_id),
       do: [%{attrs | security_id: nil}]

  defp without_security(_attrs), do: []

  # The booking's attrs as the hash reads its row: the hash amount as its
  # cash and, on a JSON trade with a negative tax unit, the hash price as its
  # price; `nil` when that is the booking itself.
  defp old_reading(%Entry{} = entry, attrs) do
    old_attrs =
      attrs
      |> put_old(:gross_amount, entry.hash_amount)
      |> put_old(:price, entry.hash_price)

    unless old_attrs == attrs, do: old_attrs
  end

  defp put_old(attrs, field, %Decimal{} = old) do
    with %Decimal{} = booked <- Map.get(attrs, field),
         false <- Decimal.equal?(old, booked) do
      %{attrs | field => old}
    else
      _same_or_none -> attrs
    end
  end

  defp put_old(attrs, _field, nil), do: attrs

  # N:1 within-run dedup (ADR-0029 §2): two file rows carrying different
  # identities of ONE paper (old + new ISIN) resolve to the same security and
  # therefore to an identical resolved dedup key while their content hashes
  # differ — they collapse to one insert, surfaced in the result. `entry.time`
  # joins the run key so two legitimate same-day bookings distinct only by
  # their intraday time never collapse, and the file's four account names join
  # it (ADR-0050 §6) so two equal rows from different file accounts that
  # resolve to one account (twin fees, twin savings plans after a merge) are
  # both inserted.
  defp run_key(key, %Entry{} = entry) do
    {key, entry.time, entry.pp_portfolio_name, entry.pp_account_name,
     entry.pp_counter_portfolio_name, entry.pp_counter_account_name}
  end

  # #769: a skipped duplicate names its source row and the layer that skipped
  # it, next to the unimportable rows, so a silent skip is visible where the
  # operator reads the result. ADR-0050 §3 adds the layer `:retired` and counts
  # each layer in `already_imported`.
  defp record_duplicate(state, %Entry{} = entry, layer) do
    reason =
      case layer do
        :hash ->
          "already booked: an identical row was imported before (stored content hash)"

        :retired ->
          "already booked: a merge removed the row with this content (retired content hash)"

        :economics ->
          "already booked: an existing booking has the same date, security, quantity and amount"
      end

    state
    |> bump_result(:skipped_duplicates)
    |> Map.put(:outcome, {:duplicate, layer})
    |> Map.update!(:result, fn %Result{} = r ->
      %Result{
        r
        | duplicate_entries: [
            %{row: entry.source_row, reason: reason, layer: layer} | r.duplicate_entries
          ],
          already_imported: Map.update!(r.already_imported, layer, &(&1 + 1))
      }
    end)
  end

  defp record_collapsed(state, %Entry{} = entry) do
    state
    |> Map.put(:outcome, :collapsed)
    |> Map.update!(:result, fn %Result{} = r ->
      collapsed = %{
        row: entry.source_row,
        reason: "collapsed: resolves to the same booking as an earlier row in this file"
      }

      %Result{r | collapsed_duplicates: [collapsed | r.collapsed_duplicates]}
    end)
  end

  # The dry run (H53) inserts nothing: the booking's changeset is validated
  # as the apply validates it, and the row is recorded as the run's own,
  # with its content hash, so a later repeat of it is found. What only the
  # database checks (a constraint, a trigger's refusal) it does not reach;
  # such a row counts new, so it releases no name.
  defp insert_new_transaction(entry, attrs, run_key, %{simulate: true} = state) do
    changeset =
      %Transaction{}
      |> Transaction.import_changeset(attrs)
      |> Transaction.validate_cash_account_currency(
        cash_currencies_for(attrs, state),
        security_currency_for(attrs, state)
      )

    if changeset.valid? do
      transaction = Ecto.Changeset.apply_changes(changeset)

      state =
        state
        |> bump_result(:created_transactions)
        |> Map.put(:outcome, :inserted)
        |> Map.update!(:seen_run_keys, &MapSet.put(&1, run_key))
        |> Map.update!(:run_hashes, &MapSet.put(&1, attrs[:import_hash]))
        |> Map.update!(:booked, &[{entry, transaction} | &1])
        |> record_behind_restated_anchor(entry, transaction)

      {:ok, state}
    else
      {:error, %{row: entry.source_row, reason: {:insert_failed, changeset}}}
    end
  end

  defp insert_new_transaction(entry, attrs, run_key, state) do
    changeset =
      %Transaction{}
      |> Transaction.import_changeset(attrs)
      |> Transaction.validate_cash_account_currency(
        cash_currencies_for(attrs, state),
        security_currency_for(attrs, state)
      )

    # The transactions table is journal-armed (ADR-0017): each imported booking
    # is journaled under an import actor in the same (nested) transaction as the
    # insert, mirroring how the applier already journals created securities.
    Multi.new()
    |> Multi.insert(:transaction, changeset)
    |> Journal.record(Actor.import_session(),
      resource_type: "transaction",
      operation: :create,
      source: :transaction
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{transaction: %Transaction{} = transaction}} ->
        state =
          state
          |> bump_result(:created_transactions)
          |> Map.put(:outcome, :inserted)
          |> Map.update!(:seen_run_keys, &MapSet.put(&1, run_key))
          |> record_behind_restated_anchor(entry, transaction)

        {:ok, state}

      {:error, :transaction, %Ecto.Changeset{} = changeset, _changes} ->
        {:error, %{row: entry.source_row, reason: {:insert_failed, changeset}}}
    end
  end

  # ADR-0050 §2's third limit, stated rather than hidden: a cash merge
  # restates the anchors of both accounts to the combined balance (§7 step
  # 4), so a stated balance now covers what was partly derived. A row this
  # import books on such an account dated on or before the first anchor at
  # or after it — when that anchor is one a merge restated — is inserted,
  # and the anchor absorbs its amount (ADR-0009). It is reported here with
  # the anchor, never silent.
  defp record_behind_restated_anchor(%{restated_anchors: anchors} = state, _entry, _row)
       when map_size(anchors) == 0,
       do: state

  defp record_behind_restated_anchor(state, %Entry{} = entry, %Transaction{} = row) do
    accounts =
      for {account_id, _leg} <- Projection.effects(row).cash,
          account_id != nil,
          uniq: true,
          do: account_id

    for account_id <- accounts, reduce: state do
      acc ->
        case first_anchor_from(Map.get(acc.restated_anchors, account_id, []), row.date) do
          %{restated: true} = anchor ->
            behind = %{
              row: entry.source_row,
              anchor_id: anchor.id,
              anchor_date: anchor.date,
              cash_account_id: account_id
            }

            Map.update!(acc, :result, fn %Result{} = r ->
              %Result{r | behind_restated_anchor: [behind | r.behind_restated_anchor]}
            end)

          _none_or_unrestated ->
            acc
        end
    end
  end

  # Anchors replay last within their day, so an anchor dated on the row's day
  # absorbs it as well.
  defp first_anchor_from(anchors, date),
    do: Enum.find(anchors, &(Date.compare(&1.date, date) != :lt))

  # The balance anchors of every account a cash merge restated one on, in
  # replay order, each marked whether a merge restated it (the merge
  # records' manifests name them, §12).
  defp load_restated_anchors(portfolio_id) do
    restated =
      from(m in MergeRecord,
        where: m.kind == :cash_account and m.portfolio_id == ^portfolio_id,
        select: m.manifest
      )
      |> Repo.all()
      |> Enum.flat_map(&Map.get(&1, "restated_anchors", []))
      |> Enum.flat_map(fn
        %{"id" => id} when is_integer(id) -> [id]
        _other -> []
      end)
      |> MapSet.new()

    if MapSet.size(restated) == 0 do
      %{}
    else
      ids = MapSet.to_list(restated)

      accounts =
        from(t in Transaction,
          where: t.id in ^ids and t.type == "balance_adjustment",
          distinct: true,
          select: t.cash_account_id
        )

      from(t in Transaction,
        where: t.type == "balance_adjustment" and t.cash_account_id in subquery(accounts),
        order_by: [asc: t.date, asc: t.id],
        select: {t.cash_account_id, t.id, t.date}
      )
      |> Repo.all()
      |> Enum.group_by(&elem(&1, 0), fn {_account, id, date} ->
        %{id: id, date: date, restated: MapSet.member?(restated, id)}
      end)
    end
  end

  # The currency consistency rule (issue #343) is enforced on every insert
  # path; the applier inserts changesets directly rather than going through
  # `Ledger.create_transaction/1`, so it loads the linked cash account
  # currencies and runs the same pure validator. An auto-created cash
  # account is created with the entry's currency, so only an existing
  # account with a different currency can trip this.
  #
  # #922: the currencies are read as the ledger's check reads them, under a
  # key-share lock in id order (`Ledger.locked_cash_account_currencies/1`),
  # inside the apply's transaction, so a currency change of the account
  # cannot commit between this check and the import's commit.
  #
  # #1199: the importer's copy of the third-currency refusal reads the
  # security's currency as the run resolved it.
  defp security_currency_for(attrs, state) do
    case Map.get(state.live_index.securities_by_id, attrs[:security_id]) do
      %Security{currency_code: currency} -> currency
      _none -> nil
    end
  end

  # The dry run (H53) takes no row lock: it reads the stored accounts'
  # currencies as they stand and its own accounts' from its record.
  defp cash_currencies_for(attrs, %{simulate: true} = state) do
    ids = Enum.reject([attrs[:cash_account_id], attrs[:counter_cash_account_id]], &is_nil/1)
    {simulated, stored} = Enum.split_with(ids, &(&1 < 0))

    from(c in CashAccount, where: c.id in ^stored, select: {c.id, c.currency_code})
    |> Repo.all()
    |> Map.new()
    |> Map.merge(Map.take(state.simulated_currencies, simulated))
  end

  defp cash_currencies_for(attrs, _state),
    do:
      Ledger.locked_cash_account_currencies([
        attrs[:cash_account_id],
        attrs[:counter_cash_account_id]
      ])

  # The portfolio's existing bookings as a set of stable dedup keys (#533). Loaded
  # once per import so a re-import can skip a booking that already exists even when
  # the exact content `import_hash` drifted (PP-export formatting/precision).
  defp load_existing_dedup_keys(portfolio_id) do
    from(t in Transaction, where: t.portfolio_id == ^portfolio_id)
    |> Repo.all()
    |> Enum.map(&DedupKey.of/1)
    |> MapSet.new()
  end

  # Increment one counter field on the Result struct inside `state`.
  defp bump_result(state, field) when is_atom(field) do
    Map.update!(state, :result, fn %Result{} = r ->
      Map.put(r, field, Map.fetch!(r, field) + 1)
    end)
  end

  defp track_created_security(state, security_id) do
    Map.update!(state, :result, fn %Result{} = r ->
      %Result{r | created_security_ids: [security_id | r.created_security_ids]}
    end)
  end

  defp track_created_account(state, field, account_id) when is_atom(field) do
    Map.update!(state, :result, fn %Result{} = r ->
      Map.update!(r, field, &[account_id | &1])
    end)
  end

  defp track_resolved_security(state, security_id) when is_integer(security_id) do
    Map.update!(state, :result, fn %Result{} = r ->
      %Result{r | resolved_security_ids: [security_id | r.resolved_security_ids]}
    end)
  end
end
