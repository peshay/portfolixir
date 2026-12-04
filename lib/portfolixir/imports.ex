defmodule Portfolixir.Imports do
  @moduledoc """
  Top-level public API for bulk-importing transaction exports.

  Today only Portfolio Performance CSV and JSON v1 are supported (see
  AGENTS.md goal #9). PP XML, the binary `.portfolio` workspace file
  and broker-PDF intake are explicit follow-ups.

  Workflow:

      {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "Alle_Buchungen.json")

      preview.entries              # normalised Entry list
      Preview.counts_by_kind(preview)
      Preview.unique_securities(preview)
      Preview.unique_pp_account_pairs(preview)

      # Imports.apply/2 turns a preview plus mapping into committed rows via
      # Ecto.Multi, using content-hash idempotency so re-runs skip duplicates.
  """

  alias Portfolixir.Actor
  alias Portfolixir.Imports.Applier
  alias Portfolixir.Imports.Correction
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.PortfolioPerformance
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.RefusedMatch
  alias Portfolixir.Imports.SecurityResolver
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle.AccountNames
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount

  @spec parse_portfolio_performance(binary(), keyword()) :: {:ok, Preview.t()} | {:error, term()}
  def parse_portfolio_performance(body, opts \\ []) when is_binary(body) do
    PortfolioPerformance.parse(body, opts)
  end

  @doc """
  Runs the ADR-0029 §2 identity ladder over a parsed preview against the
  current database: one classified resolution row per unique security
  reference (matched / create / needs-decision / config-at-risk), plus the
  pre-apply inverse check (config-bearing securities matched by zero
  entries). Read-only — the preview UI uses it to drive the security-mapping
  step before `apply/2`. Each reference resolves in file order against the
  catalog plus the securities the apply would create on earlier rows, as the
  apply resolves it (#1203); each resolution's `approval` is what the apply
  checks it against, the catalog alone.
  """
  @spec resolve_securities(Preview.t()) :: %{
          resolutions: [map()],
          unmatched_config: [map()],
          unmatched_config_scope: :full_export | :incremental
        }
  def resolve_securities(%Preview{} = preview) do
    index = SecurityResolver.load_index()
    resolutions = SecurityResolver.resolution_plan(preview, index)

    %{
      resolutions: resolutions,
      unmatched_config: SecurityResolver.unmatched_config_securities(resolutions, index),
      unmatched_config_scope: SecurityResolver.unmatched_config_scope(resolutions, index)
    }
  end

  @doc """
  Whether a resolution of `resolve_securities/1` still needs the operator's
  choice, given its key's counts from `reimport_counts/2`'s `securities`: a
  surfaced decision whose rows are all already imported by their hash needs
  none, because the apply never reaches it (ADR-0050 §3, #923); a key
  collision always does. See `SecurityResolver.decision_needed?/2`.
  """
  @spec security_decision_needed?(map(), Applier.layer_counts()) :: boolean()
  defdelegate security_decision_needed?(resolution, counts),
    to: SecurityResolver,
    as: :decision_needed?

  @doc """
  Whether the apply resolves nothing for a security key, given its counts
  from `reimport_counts/2`'s `securities`: every row of it is skipped before
  the ladder runs (#923), so no security is created or matched for it. See
  `SecurityResolver.resolves_nothing?/1`.
  """
  @spec security_resolves_nothing?(Applier.layer_counts()) :: boolean()
  defdelegate security_resolves_nothing?(counts), to: SecurityResolver, as: :resolves_nothing?

  @doc """
  Why the apply skips `entry` as unimportable, or `nil`
  (`Applier.unimportable_reason/1`): `{:never_imported, kind}` or
  `{:no_amount, kind}`, for the Imports page to say in its own words.
  """
  @spec unimportable_reason(Portfolixir.Imports.Entry.t()) ::
          nil | {:never_imported, String.t()} | {:no_amount, String.t()}
  defdelegate unimportable_reason(entry), to: Applier

  @doc """
  The already-imported counts of a parsed preview (ADR-0050 §3), before the
  apply: per layer that judges a row (`:hash`, `:retired`, `:unimportable`,
  `:economics`, `:internal_transfer`, `:new`) in `total`, and per file
  cash-account and depot name, where a row counts under every name it
  carries; per security reference (`securities`, keyed as
  `resolve_securities/1` keys its resolutions) on the hash layers alone
  (#923); and the file's names unknown to the stored history
  (`unseen_names`, ADR-0050 §2 as amended on 2026-10-07: no row under the
  name is held by a stored or a retired content hash, while another name of
  the file has one), which the preview leaves without a prefill. See
  `Portfolixir.Imports.Applier.reimport_counts/3`; `dry_run: false` counts on
  the hash layers alone, without the dry run of the apply that judges the
  rest. The dry run's answer can only release an unseen name, one whose rows
  it finds all already booked on its resolution (ADR-0050 as amended on
  2026-10-09, #1195); a dry run that stops releases nothing.

  Read-only. The hash names the portfolio the import binds to: `:portfolio_id`
  when given, otherwise the internal default portfolio the Imports view binds
  to (ADR-0024), read without creating it — before the first import there is
  none, and every importable row is new.

  With `economic_keys: true` the answer also carries the import
  correction's economic keys from the same simulated run
  (`Applier.reimport_counts/3`), for `cash_corrections/2`'s `:keys`.

  With `mapping:` (the operator's choices in the mapped apply's shape:
  `:cash_accounts`, `:depots`, `:security_mappings`; board 07 ②, pick N20
  A, #1180) the dry run binds each name the mapping names as the apply under
  that mapping binds it, and resolves the rest as the prefill does: a row's
  count after the operator's choice is what the confirm skips and books.

  `amounts` says what the confirm books, per kind and currency and per file
  cash-account name, from the dry run's own bookings (Sprint 35 P3, N-03);
  `:error` without a dry run that ran to its end. See
  `Applier.reimport_counts/3`.
  """
  @spec reimport_counts(Preview.t(), keyword()) :: %{
          optional(:economic_keys) => {:ok, map()} | :error,
          total: Applier.layer_counts(),
          cash_accounts: %{String.t() => Applier.layer_counts()},
          depots: %{String.t() => Applier.layer_counts()},
          securities: %{String.t() => Applier.layer_counts()},
          unseen_names: Applier.unseen_names(),
          held_back: [Applier.held_back_group()],
          amounts: {:ok, Applier.book_amounts()} | :error
        }
  def reimport_counts(%Preview{} = preview, opts \\ []) when is_list(opts) do
    Applier.reimport_counts(preview, import_portfolio_id(opts),
      dry_run: Keyword.get(opts, :dry_run, true),
      economic_keys: Keyword.get(opts, :economic_keys, false),
      mapping: Keyword.get(opts, :mapping),
      include_portfolios: Keyword.get(opts, :include_portfolios, [])
    )
  end

  @doc """
  How each Portfolio Performance cash-account and depot name of a parsed
  preview resolves (ADR-0050 §4), for the preview's prefill: the one function
  the applier resolves an unmapped name with
  (`Portfolixir.Lifecycle.AccountNames.resolve/2`) — the exact live name of
  the kind in the portfolio, then a former name.

    * `{:ok, id, :live | :former}` — prefill that account;
    * `:none` — prefill "+ Create new";
    * `{:ambiguous, tier, ids}` — prefill nothing: the apply refuses the name
      unmapped.

  Read-only. The portfolio is `:portfolio_id` when given, otherwise the
  internal default portfolio the Imports view binds to (ADR-0024), read
  without creating it.
  """
  @spec resolve_accounts(Preview.t(), keyword()) :: %{
          cash_accounts: %{String.t() => AccountNames.resolution()},
          depots: %{String.t() => AccountNames.resolution()}
        }
  def resolve_accounts(%Preview{} = preview, opts \\ []) when is_list(opts) do
    portfolio_id = import_portfolio_id(opts)
    cash = AccountNames.index(CashAccount, portfolio_id)
    depots = AccountNames.index(SecuritiesAccount, portfolio_id)

    %{
      cash_accounts:
        Map.new(Mapping.unique_cash_pp_names(preview), &{&1, AccountNames.resolve(cash, &1)}),
      depots:
        Map.new(Mapping.unique_depot_pp_names(preview), &{&1, AccountNames.resolve(depots, &1)})
    }
  end

  @doc """
  What remembering the Portfolio Performance name `name` on the account
  `account_id` would do, for the preview to say before the import is applied
  (ADR-0050 §4): `:same_name`, `:already`, `:append`, `{:move, from_id}` (a
  former name of that account moves), `{:not_offered, live_on_id}` (the live
  name of that account: the choice holds for this import only; merge or
  rename that account to change it), or `:not_found`. Read-only.
  """
  @spec remember_outcome(:cash_account | :securities_account, String.t(), integer()) ::
          AccountNames.remember_outcome() | :not_found
  def remember_outcome(:cash_account, name, account_id),
    do: AccountNames.remember_outcome(CashAccount, account_id, name)

  def remember_outcome(:securities_account, name, account_id),
    do: AccountNames.remember_outcome(SecuritiesAccount, account_id, name)

  defp import_portfolio_id(opts) do
    Keyword.get_lazy(opts, :portfolio_id, fn ->
      case Portfolios.first_portfolio() do
        nil -> nil
        portfolio -> portfolio.id
      end
    end)
  end

  @spec apply(Preview.t(), Applier.apply_params()) :: {:ok, Applier.Result.t()} | {:error, term()}
  defdelegate apply(preview, params), to: Applier

  @doc """
  The bookings already imported whose stored cash differs from what the
  rows of a parsed preview book today (ADR-0053 §6, A6), for the preview's
  correction section: each found by the content hash its row still carries,
  in file order. See `Portfolixir.Imports.Correction.detect/3`.

  Read-only. The portfolio is `:portfolio_id` when given, otherwise the
  internal default portfolio the Imports view binds to (ADR-0024), read
  without creating it — before the first import there is none, and nothing
  is listed.

  A row matched by its figures (A12) reads the economic keys of the apply's
  simulated run. `:keys` hands them over (`{:ok, keys}` from
  `reimport_counts/2`'s `economic_keys`, or `:error` to list by the hash
  alone); without it the run is made here, only when
  `correction_needs_dry_run?/2` says a row needs it.
  """
  @spec cash_corrections(Preview.t(), keyword()) :: [Correction.Item.t()]
  def cash_corrections(%Preview{} = preview, opts \\ []) when is_list(opts),
    do: Correction.detect(preview, import_portfolio_id(opts), Keyword.take(opts, [:keys]))

  @doc """
  Whether `cash_corrections/2` needs the apply's simulated run for
  `preview` (ADR-0053 A12, #1205): the portfolio holds a booking, and a row
  no stored content hash holds reads differently under A4's old reading
  (its hash amount is not its cash, or a JSON trade's hash price is not its
  price). Otherwise no row can be matched by its figures, and the hash
  lookup alone lists the correction. See
  `Portfolixir.Imports.Correction.economic_keys_needed?/2`. Read-only; the
  portfolio as for `cash_corrections/2`.
  """
  @spec correction_needs_dry_run?(Preview.t(), keyword()) :: boolean()
  def correction_needs_dry_run?(%Preview{} = preview, opts \\ []) when is_list(opts),
    do: Correction.economic_keys_needed?(preview, import_portfolio_id(opts))

  @doc """
  The row errors of a parsed preview as the preview shows them in the
  portfolio: `preview.errors`, except that a credit row ADR-0053 A5 refuses
  whose would-be booking the stored history already holds (by its content
  hash, held by a live transaction or retired by a merge: the row was
  imported under an older reading) says that it
  is already imported and cannot be corrected here, instead of asking for
  the booking by hand, which would book it twice (#1118; how such a booking
  is corrected is #1193). See `Portfolixir.Imports.Correction.stored_refusals/2`.

  A row ADR-0053 A8 or A9 refuses whose content hash the history does not
  hold, but whose remedy's booking a stored booking of the portfolio
  already is — entered by hand after an earlier drop, or imported from an
  export that drifted since — carries `booked` (#1219): the bookings found
  by their figures on the economic layer (`Portfolixir.Imports.RefusedMatch`),
  with the refusal's `head` and the `again` that end the sentence the page
  shows instead of the remedy ("… — already booked: …"; board
  ux-design-2026-11-01-sprint22/03 ③). Two or more bookings are all named
  and none is chosen. Its `message` stays the parsed one.

  Read-only. The portfolio as for `cash_corrections/2`; without one, the
  errors as parsed.
  """
  @spec row_errors(Preview.t(), keyword()) :: [
          %{
            required(:row) => pos_integer() | nil,
            required(:message) => String.t(),
            optional(:booked) => %{
              head: String.t(),
              again: String.t(),
              bookings: [Transaction.t()]
            }
          }
        ]
  def row_errors(%Preview{errors: errors} = preview, opts \\ []) when is_list(opts) do
    portfolio_id = import_portfolio_id(opts)
    stored = Correction.stored_refusals(preview, portfolio_id)
    booked = RefusedMatch.booked(preview, portfolio_id, MapSet.new(Map.keys(stored)))
    framing = Map.new(preview.refused_credits, &{&1.row, &1})

    Enum.map(errors, fn error ->
      case {Map.fetch(stored, error.row), Map.fetch(booked, error.row)} do
        {{:ok, message}, _booked} ->
          %{error | message: message}

        {:error, {:ok, bookings}} ->
          case Map.get(framing, error.row) do
            %{head: head, again: again} ->
              Map.put(error, :booked, %{head: head, again: again, bookings: bookings})

            _kept_before_the_framing ->
              error
          end

        {:error, :error} ->
          error
      end
    end)
  end

  @doc """
  Corrects the bookings `cash_corrections/2` lists for `preview`, on
  behalf of `actor` (ADR-0053 §6, A6): the correction section's own confirm,
  separate from `apply/2`, whose hash hits still change nothing (ADR-0050
  §3). Each booking's cash — and a JSON trade's price, and a cross-currency
  trade's settlement legs — is rewritten through the ledger's own update,
  journaled with its before-image, under the apply's lock. Answers the
  corrected items; a second run finds nothing to correct. See
  `Portfolixir.Imports.Correction.apply/3`.

  An operator action like the import itself: no API route and no MCP tool
  (ADR-0029). The portfolio is `:portfolio_id` when given, otherwise the
  internal default portfolio (ADR-0024); without one there is nothing to
  correct.
  """
  @spec correct_cash(Actor.t(), Preview.t(), keyword()) ::
          {:ok, [Correction.Item.t()]} | {:error, %{row: term(), reason: term()}}
  def correct_cash(%Actor{} = actor, %Preview{} = preview, opts \\ []) when is_list(opts) do
    case import_portfolio_id(opts) do
      nil -> {:ok, []}
      portfolio_id -> Correction.apply(actor, preview, portfolio_id)
    end
  end

  @doc """
  `correct_cash/3` for the lines the correction's dialog offered, each
  `{row, transaction_id}` (ADR-0053's note of 2026-10-31 under A12, #1205):
  only those still carrying a confirm under the lock are written. Answers
  the corrected items and the confirmable lines found that the dialog did
  not offer, which are not written. See
  `Portfolixir.Imports.Correction.apply_listed/4`.
  """
  @spec correct_listed_cash(Actor.t(), Preview.t(), [{term(), integer()}], keyword()) ::
          {:ok, [Correction.Item.t()], [Correction.Item.t()]}
          | {:error, %{row: term(), reason: term()}}
  def correct_listed_cash(%Actor{} = actor, %Preview{} = preview, listed, opts \\ [])
      when is_list(listed) and is_list(opts) do
    case import_portfolio_id(opts) do
      nil -> {:ok, [], []}
      portfolio_id -> Correction.apply_listed(actor, preview, portfolio_id, listed)
    end
  end

  @doc """
  The actor a correction confirmed on the Imports page is journaled under:
  the operator (`:owner_ui`), labelled as an import correction, so the
  journal tells it from an edit made by hand (ADR-0053 §6).
  """
  @spec correction_actor() :: Actor.t()
  def correction_actor, do: Actor.new(:owner_ui, "import correction")
end
