defmodule Portfolixir.Imports.SecurityResolver do
  @moduledoc """
  The ADR-0029 §2 stable-identity ladder for import securities.

  A security reference from a Portfolio Performance export resolves against
  existing securities by descending a fixed ladder — 1 ISIN (current ISINs
  first, then the §3 former-ISIN aliases), 2 WKN, 3 `(ticker, currency)`,
  4 `(name, currency)`. Determinism rules, all binding:

    * a tier applies only when its field is present on **both** sides, in the
      catalog normal form (trimmed, upcased ISIN/WKN/ticker; trimmed name
      without format characters, E25 S5 G23); a name and its joined form
      (`Portfolixir.Imports.SecurityName.joined/1`: "V + S AG", "V+SAG") are
      one name, whichever of them is stored;
    * a tier with zero candidates falls through to the next tier;
    * a tier matching **ambiguously** (>= 2 candidates) neither picks nor
      falls through — the entry becomes a surfaced decision;
    * **stronger-identifier veto**: a weaker-tier unique match whose candidate
      differs on a *strictly stronger* identifier present on both sides (entry
      ISIN vs. candidate ISIN, entry WKN vs. candidate WKN, and — at the name
      tier — entry ticker vs. candidate ticker, since ticker+currency is
      stronger than name+currency), and any cross-tier disagreement (WKN
      selects A, ticker+currency selects B), is surfaced as a conflict, never
      accepted silently;
    * an entry without a currency does not enter tiers 3–4;
    * matching never mutates matched master data — the resolver is read-only.

  Lookup structures are **multi-valued (grouped)** wherever the schema does
  not guarantee uniqueness, so ambiguity is expressible instead of silently
  last-won; only the ISIN maps stay single-valued (both `securities.isin` and
  `security_identifier_aliases.former_isin` carry unique indexes, and the §3
  bidirectional guard keeps the two disjoint).

  On top of the ladder this module derives the preview machinery of §2:
  `resolution_plan/2` (one classified row per unique reference, with a stable
  form-safe key), `config_at_risk/2` (a to-be-created reference near-matching
  an existing security that carries stored category assignments or position
  targets, ADR-0030; names compared by `skeleton/1`), and `unmatched_config_securities/2` (the pre-apply
  inverse check: config-bearing, transacted securities matched by zero
  entries).
  """

  alias Portfolixir.Catalog.IdentifierAlias
  alias Portfolixir.Catalog.IdentifierAliases
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications
  alias Portfolixir.Imports.Entry
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Imports.SecurityName
  alias Portfolixir.Input.Text
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Repo

  import Ecto.Query

  @type tier :: :isin | :former_isin | :wkn | :ticker | :name

  @type ref :: %{
          isin: String.t() | nil,
          wkn: String.t() | nil,
          ticker: String.t() | nil,
          name: String.t() | nil,
          currency: String.t() | nil
        }

  @type conflict :: %{
          type: :ambiguous | :identifier_veto | :cross_tier,
          tier: tier(),
          candidates: [Security.t()]
        }

  @type outcome :: {:match, Security.t(), tier()} | {:conflict, conflict()} | :create

  defmodule Index do
    @moduledoc false
    defstruct securities_by_id: %{},
              by_isin: %{},
              by_former_isin: %{},
              by_wkn: %{},
              by_ticker_ccy: %{},
              by_name_ccy: %{},
              by_name: %{},
              by_skeleton: %{},
              by_ticker: %{},
              assignment_ids: MapSet.new(),
              position_target_ids: MapSet.new(),
              transacted_ids: MapSet.new()

    @type t :: %__MODULE__{}
  end

  @doc """
  Loads a read-only snapshot of every existing security, the former-ISIN alias
  table, and the config-bearing/transacted security-id sets the §2 preview
  machinery needs. Grouped maps are multi-valued.
  """
  @spec load_index() :: Index.t()
  def load_index do
    %Index{
      ladder_index()
      | assignment_ids: Classifications.security_ids_with_assignments(),
        position_target_ids: Targets.security_ids_with_position_targets(),
        transacted_ids: Ledger.security_ids_with_transactions()
    }
  end

  @doc """
  The ladder's part of `load_index/0` — every security and the former-ISIN
  alias table as stored — without the configuration sets the preview
  machinery adds: what `resolve/2` reads.
  """
  @spec ladder_index() :: Index.t()
  def ladder_index do
    index_from(Repo.all(from(s in Security, order_by: s.id)), IdentifierAliases.by_former_isin())
  end

  @doc """
  The ladder's index over `securities` and the former-ISIN map
  `former_isins` (`former_isin => security_id`), as `load_index/0` builds it
  from the stored catalog. A security merge builds it over the catalog it
  would leave behind (ADR-0050 §9's resolvability precondition): the source
  gone, the target with the identifiers it will carry, and every former ISIN
  of either a former ISIN of the target. An entry of `former_isins` naming a
  security that is not in `securities` is left out.
  """
  @spec index_from([Security.t()], %{optional(String.t()) => integer()}) :: Index.t()
  def index_from(securities, former_isins) when is_list(securities) and is_map(former_isins) do
    by_id = Map.new(securities, &{&1.id, &1})

    by_former_isin =
      for {former, security_id} <- former_isins,
          %Security{} = security <- [Map.get(by_id, security_id)],
          into: %{},
          do: {former, security}

    %Index{
      securities_by_id: by_id,
      by_isin: Map.new(for(s <- securities, s.isin, do: {s.isin, s})),
      by_former_isin: by_former_isin,
      by_wkn: group_by_field(securities, & &1.wkn),
      by_ticker_ccy: group_by_field(securities, &ticker_ccy_key/1),
      by_name_ccy: group_by_field(securities, &name_ccy_key/1),
      by_name: group_by_field(securities, &normalize_name(&1.name)),
      by_skeleton: group_by_field(securities, &skeleton(&1.name)),
      by_ticker: group_by_field(securities, & &1.ticker_symbol)
    }
  end

  @doc """
  `index` with `security` added as `index_from/2` would hold it: the import
  run's in-memory record of a security it creates, so the file's later rows
  resolve onto it (ADR-0029 §2). The apply adds each security it creates; the
  preview's plan adds the one each creation would make (`simulated/3`), so the
  two resolve every row alike (#1203).
  """
  @spec put_security(Index.t(), Security.t()) :: Index.t()
  def put_security(%Index{} = index, %Security{} = security) do
    %{
      index
      | securities_by_id: Map.put(index.securities_by_id, security.id, security),
        by_isin: put_unique(index.by_isin, security.isin, security),
        by_wkn: put_grouped(index.by_wkn, security.wkn, security),
        by_ticker_ccy: put_grouped(index.by_ticker_ccy, ticker_ccy_key(security), security),
        by_name_ccy: put_grouped(index.by_name_ccy, name_ccy_key(security), security),
        by_name: put_grouped(index.by_name, normalize_name(security.name), security),
        by_skeleton: put_grouped(index.by_skeleton, skeleton(security.name), security),
        by_ticker: put_grouped(index.by_ticker, security.ticker_symbol, security)
    }
  end

  defp put_unique(map, nil, _security), do: map
  defp put_unique(map, key, security), do: Map.put(map, key, security)

  defp put_grouped(map, nil, _security), do: map
  defp put_grouped(map, key, security), do: Map.update(map, key, [security], &(&1 ++ [security]))

  @doc """
  The security the apply would create for a reference, held in memory only
  under `id` (a negative integer, which no stored security has): the fields
  `Portfolixir.Imports.Applier` creates it with, the currency falling back to
  `default_currency`. Neither stored nor validated; the preview's plan and the
  dry run resolve the file's later rows onto it (#1203).
  """
  @spec simulated(ref(), String.t(), neg_integer()) :: Security.t()
  def simulated(%{} = ref, default_currency, id) when is_integer(id) and id < 0 do
    %Security{
      id: id,
      name: ref.name || "(unnamed)",
      isin: ref.isin,
      wkn: ref.wkn,
      ticker_symbol: ref.ticker,
      currency_code: ref.currency || default_currency,
      provider: "portfolio_performance",
      feed: "PORTFOLIO_PERFORMANCE"
    }
  end

  @doc """
  What the apply checks a preview's approval against (ADR-0029 §2, the
  preview→apply revalidation): the ladder's outcome for `ref` on `index`, the
  catalog as it stands before the run, as a digest — `{:matched, id}`,
  `:create`, `:create_at_risk` (a creation that would strand strategy
  configuration) or `:conflict`.
  """
  @spec approval(ref(), Index.t()) ::
          {:matched, integer()} | :create | :create_at_risk | :conflict
  def approval(%{} = ref, %Index{} = index) do
    case resolve(ref, index) do
      {:match, security, _tier} ->
        {:matched, security.id}

      :create ->
        if config_at_risk(ref, index) == [], do: :create, else: :create_at_risk

      {:conflict, _conflict} ->
        :conflict
    end
  end

  defp group_by_field(securities, fun) do
    securities
    |> Enum.map(&{fun.(&1), &1})
    |> Enum.reject(fn {key, _} -> is_nil(key) end)
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  defp ticker_ccy_key(%Security{ticker_symbol: nil}), do: nil
  defp ticker_ccy_key(%Security{ticker_symbol: ticker, currency_code: ccy}), do: {ticker, ccy}

  defp name_ccy_key(%Security{name: name, currency_code: ccy}) do
    case name |> normalize_name() |> SecurityName.joined() do
      nil -> nil
      joined -> {joined, ccy}
    end
  end

  @doc """
  Catalog normal form for an import security reference: trimmed/upcased
  ISIN/WKN/ticker/currency, trimmed name, blank values to `nil`. Accepts the
  parser's `Entry.security_ref` map (string or atom access tolerated via
  `Map.get/2` on atom keys only — parser refs carry atom keys).
  """
  @spec normalize_ref(map()) :: ref()
  def normalize_ref(ref) when is_map(ref) do
    %{
      isin: IdentifierAlias.normalize_isin(Map.get(ref, :isin)),
      wkn: normalize_code(Map.get(ref, :wkn)),
      ticker: normalize_code(Map.get(ref, :ticker)),
      name: normalize_name(Map.get(ref, :name)),
      currency: normalize_code(Map.get(ref, :currency))
    }
  end

  defp normalize_code(value) when is_binary(value) do
    case value |> String.trim() |> String.upcase() do
      "" -> nil
      normalized -> normalized
    end
  end

  defp normalize_code(_value), do: nil

  # The catalog normal form of a name drops the format characters that render
  # as nothing (E25 S5, G23), as the catalog does when it stores one, so a
  # name differing from a stored one only by them matches it.
  defp normalize_name(value) when is_binary(value) do
    case value |> Text.strip_format_characters() |> String.trim() do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp normalize_name(_value), do: nil

  # Lookalike letters from other scripts, folded onto the Latin letter they
  # render as once lowercased: Cyrillic and Greek.
  @confusables %{
    "\u0430" => "a",
    "\u0432" => "b",
    "\u0441" => "c",
    "\u0501" => "d",
    "\u0435" => "e",
    "\u04BB" => "h",
    "\u0456" => "i",
    "\u0458" => "j",
    "\u043A" => "k",
    "\u04CF" => "l",
    "\u043C" => "m",
    "\u043D" => "h",
    "\u043E" => "o",
    "\u0440" => "p",
    "\u051B" => "q",
    "\u0455" => "s",
    "\u0442" => "t",
    "\u0443" => "y",
    "\u051D" => "w",
    "\u0445" => "x",
    "\u03B1" => "a",
    "\u03B2" => "b",
    "\u03B5" => "e",
    "\u03B9" => "i",
    "\u03BA" => "k",
    "\u03BD" => "v",
    "\u03BF" => "o",
    "\u03C1" => "p",
    "\u03C4" => "t",
    "\u03C5" => "u",
    "\u03C7" => "x"
  }

  @doc """
  The skeleton a name is compared by in the configuration-at-risk check
  (E25 S5, G23): a Hangul filler as the space it renders as, no
  default-ignorable characters (H12), compatibility-normalized (NFKC, so a
  full-width or styled letter is its plain one), lowercased, lookalike
  Cyrillic and Greek letters folded onto the Latin letter they render as,
  every run of whitespace one space, and the name in its joined form
  (`Portfolixir.Imports.SecurityName.joined/1`). Two names with one skeleton
  look alike to a reader; `nil` for a name with nothing left.
  """
  @spec skeleton(String.t() | nil) :: String.t() | nil
  def skeleton(name) when is_binary(name) do
    if String.valid?(name) do
      name
      |> Text.fold_blank_fillers()
      |> Text.strip_format_characters()
      |> String.normalize(:nfkc)
      |> String.downcase()
      |> String.graphemes()
      |> Enum.map_join(&Map.get(@confusables, &1, &1))
      |> String.split()
      |> Enum.join(" ")
      |> SecurityName.joined()
      |> case do
        "" -> nil
        folded -> folded
      end
    end
  end

  def skeleton(_name), do: nil

  @doc """
  A stable, form-field-safe key for a normalized reference: the SHA-256 (hex,
  truncated to 128 bits) of the reference's identity fields, each
  length-prefixed and an absent one marked as such (E25 S5, F36), so two
  different references never encode to one string — the fields used to be
  joined with an unescaped `|`, and a separator moved from one field into its
  neighbour gave two references one key and one preview decision. The
  preview's override form, the applier's `security_mappings`, and the
  preview→apply revalidation all address a reference by this key; it lives
  only as long as a preview, so no stored value depends on its form.
  """
  @spec key(ref()) :: String.t()
  def key(%{} = ref) do
    [ref.isin, ref.wkn, ref.ticker, ref.name, ref.currency]
    |> Enum.map(fn
      nil -> "-"
      field -> [Integer.to_string(byte_size(field)), ":", field]
    end)
    |> then(&:crypto.hash(:sha256, &1))
    |> Base.encode16(case: :lower)
    |> binary_part(0, 32)
  end

  @doc """
  The references keyed by `key_fun` (`key/1` by default), one entry per
  distinct reference in first-seen order — or, **failing closed** (E25 S5,
  F36), `{:error, {:security_key_collision, key}}` when one key stands for
  two distinct references: one decision would otherwise apply to a security
  nobody decided. `key/1` is injective up to its 128-bit digest, so this is
  a tripwire, not a path.
  """
  @spec unique_keys([ref()], (ref() -> String.t())) ::
          {:ok, [{String.t(), ref()}]} | {:error, {:security_key_collision, String.t()}}
  def unique_keys(refs, key_fun \\ &key/1) do
    refs
    |> Enum.uniq()
    |> Enum.reduce_while({[], %{}}, fn ref, {keyed, seen} ->
      key = key_fun.(ref)

      case Map.fetch(seen, key) do
        :error -> {:cont, {[{key, ref} | keyed], Map.put(seen, key, ref)}}
        {:ok, _other} -> {:halt, {:error, {:security_key_collision, key}}}
      end
    end)
    |> case do
      {:error, _} = collision -> collision
      {keyed, _seen} -> {:ok, Enum.reverse(keyed)}
    end
  end

  @doc "True when the reference carries no usable identity at all."
  @spec blank_ref?(ref()) :: boolean()
  def blank_ref?(%{} = ref) do
    is_nil(ref.isin) and is_nil(ref.wkn) and is_nil(ref.ticker) and is_nil(ref.name)
  end

  @doc """
  Descends the ladder for one normalized reference against the index. Returns
  `{:match, security, tier}`, `{:conflict, conflict}` (a surfaced decision),
  or `:create`.
  """
  @spec resolve(ref(), Index.t()) :: outcome()
  def resolve(%{} = ref, %Index{} = index) do
    ref
    |> tier_outcomes(index)
    |> walk_tiers(ref)
  end

  # Per-tier outcome: :absent (field missing on the entry side — candidates
  # carry the field by index construction), :none (zero candidates, falls
  # through), {:unique, security} or {:unique, security, label},
  # {:ambiguous, securities}.
  defp tier_outcomes(ref, index) do
    [
      {:isin, isin_tier(ref, index)},
      {:wkn, grouped_tier(index.by_wkn, ref.wkn)},
      {:ticker, grouped_tier(index.by_ticker_ccy, currency_key(ref.ticker, ref.currency))},
      {:name,
       grouped_tier(
         index.by_name_ccy,
         currency_key(SecurityName.joined(ref.name), ref.currency)
       )}
    ]
  end

  defp currency_key(_value, nil), do: nil
  defp currency_key(nil, _currency), do: nil
  defp currency_key(value, currency), do: {value, currency}

  # Tier 1: current ISINs first, then the §3 alias table. Both maps are
  # single-valued under unique indexes and disjoint under the bidirectional
  # guard, so this tier cannot be ambiguous.
  defp isin_tier(%{isin: nil}, _index), do: :absent

  defp isin_tier(%{isin: isin}, index) do
    case Map.fetch(index.by_isin, isin) do
      {:ok, security} ->
        {:unique, security, :isin}

      :error ->
        case Map.fetch(index.by_former_isin, isin) do
          {:ok, security} -> {:unique, security, :former_isin}
          :error -> :none
        end
    end
  end

  defp grouped_tier(_map, nil), do: :absent

  defp grouped_tier(map, key) do
    case Map.get(map, key, []) do
      [] -> :none
      [security] -> {:unique, security}
      securities -> {:ambiguous, securities}
    end
  end

  defp walk_tiers([], _ref), do: :create

  defp walk_tiers([{_tier, outcome} | rest], ref) when outcome in [:absent, :none] do
    walk_tiers(rest, ref)
  end

  defp walk_tiers([{tier, {:ambiguous, candidates}} | _rest], _ref) do
    {:conflict, %{type: :ambiguous, tier: tier, candidates: candidates}}
  end

  defp walk_tiers([{tier, unique} | rest], ref) do
    {security, label} =
      case unique do
        {:unique, security, label} -> {security, label}
        {:unique, security} -> {security, tier}
      end

    with :ok <- stronger_identifier_veto(tier, ref, security),
         :ok <- cross_tier_agreement(security, rest) do
      {:match, security, label}
    else
      {:conflict, _} = conflict -> conflict
    end
  end

  # ADR-0029 §2 stronger-identifier veto: only identifiers STRICTLY stronger
  # than the matched tier can contradict it. An alias-tier hit is part of tier
  # 1 and deliberately not vetoed by the candidate's different current ISIN —
  # that difference is the recorded ISIN change itself.
  defp stronger_identifier_veto(:isin, _ref, _security), do: :ok

  defp stronger_identifier_veto(tier, ref, security) do
    stronger =
      case tier do
        :wkn -> [:isin]
        :ticker -> [:isin, :wkn]
        :name -> [:isin, :wkn, :ticker]
      end

    case Enum.find(stronger, &identifier_mismatch?(&1, ref, security)) do
      nil -> :ok
      _field -> {:conflict, %{type: :identifier_veto, tier: tier, candidates: [security]}}
    end
  end

  defp identifier_mismatch?(:isin, ref, security) do
    is_binary(ref.isin) and is_binary(security.isin) and ref.isin != security.isin
  end

  defp identifier_mismatch?(:wkn, ref, security) do
    is_binary(ref.wkn) and is_binary(security.wkn) and ref.wkn != security.wkn
  end

  defp identifier_mismatch?(:ticker, ref, security) do
    is_binary(ref.ticker) and is_binary(security.ticker_symbol) and
      ref.ticker != security.ticker_symbol
  end

  # Cross-tier disagreement: a weaker applicable tier uniquely selecting a
  # DIFFERENT security than the accepted match is surfaced, never resolved by
  # rank alone.
  defp cross_tier_agreement(security, weaker_tiers) do
    disagreeing =
      for {tier, {:unique, other}} <- weaker_tiers, other.id != security.id, do: {tier, other}

    case disagreeing do
      [] ->
        :ok

      [{tier, other} | _] ->
        {:conflict, %{type: :cross_tier, tier: tier, candidates: [security, other]}}
    end
  end

  @doc """
  The §2 config-at-risk check (FR-7) for a reference that would be created:
  existing securities that near-match it (same normalized name in any
  currency, or same ticker in any currency) **and** carry stored category
  assignments or position targets (ADR-0030). Returns
  `[%{security: security, assignments?: boolean, position_targets?: boolean}]`.
  """
  @spec config_at_risk(ref(), Index.t()) :: [map()]
  def config_at_risk(%{} = ref, %Index{} = index) do
    # By skeleton (E25 S5, G23): a name that only looks like a stored one
    # (invisible characters, lookalike letters, case) near-matches it.
    by_name =
      case skeleton(ref.name) do
        nil -> []
        folded -> Map.get(Map.get(index, :by_skeleton, %{}), folded, [])
      end

    (by_name ++ Map.get(index.by_ticker, ref.ticker, []))
    |> Enum.uniq_by(& &1.id)
    |> Enum.filter(&config_bearing?(&1.id, index))
    |> Enum.map(fn security ->
      %{
        security: security,
        assignments?: MapSet.member?(index.assignment_ids, security.id),
        position_targets?: MapSet.member?(index.position_target_ids, security.id)
      }
    end)
  end

  defp config_bearing?(id, index) do
    MapSet.member?(index.assignment_ids, id) or MapSet.member?(index.position_target_ids, id)
  end

  @doc """
  Classifies every unique security reference of a preview: one row per
  normalized reference (rows repeating a reference collapse onto it), with

    * `key` — the stable `key/1` string,
    * `ref` — the normalized reference,
    * `rows` — the source rows carrying it,
    * `status` — `:matched` | `:create` | `:needs_decision` | `:config_at_risk`,
    * `matched` — `%{security_id:, tier:}` for `:matched`,
    * `name_differs` — the file's name when it differs from the stored one
      (matched rows only; matching never renames stored master data),
    * `conflict` / `candidates` — the surfaced decision for `:needs_decision`,
    * `at_risk` — the `config_at_risk/2` list for `:config_at_risk`.
  """
  #
  # A key that stands for two references (E25 S5, F36) fails closed: every
  # reference behind it is a decision no choice can settle, and the apply
  # refuses the file (`unique_keys/2`).
  #
  # #1203: the references are classified in the order the file first names
  # them, each against the catalog plus the securities the run would create
  # on earlier rows (`simulated/3`, `put_security/2`), as the apply resolves
  # each row against its live index. A plain creation enters that index; a
  # decision, a flagged creation or a key collision creates nothing under
  # the preview's defaults, so it does not. `approval` is what the apply
  # checks the row against: the catalog alone (`approval/2`).
  @spec resolution_plan(Preview.t(), Index.t(), (ref() -> String.t())) :: [map()]
  def resolution_plan(%Preview{entries: entries}, %Index{} = index, key_fun \\ &key/1) do
    referenced =
      entries
      |> Entry.flatten()
      |> Enum.filter(& &1.security)
      |> Enum.map(fn entry -> {effective_ref(entry), entry.source_row} end)
      |> Enum.reject(fn {ref, _row} -> blank_ref?(ref) end)

    grouped = Enum.group_by(referenced, &elem(&1, 0), &elem(&1, 1))
    in_file_order = referenced |> Enum.map(&elem(&1, 0)) |> Enum.uniq()

    colliding =
      grouped
      |> Map.keys()
      |> Enum.frequencies_by(key_fun)
      |> Enum.flat_map(fn {key, count} -> if count > 1, do: [key], else: [] end)
      |> MapSet.new()

    in_file_order
    |> Enum.map_reduce(index, fn ref, live ->
      key = key_fun.(ref)
      rows = Map.fetch!(grouped, ref)

      if MapSet.member?(colliding, key) do
        {key_collision(ref, key, rows), live}
      else
        row = classify(ref, key, rows, live)
        {Map.put(row, :approval, approval(ref, index)), simulate_creation(live, row)}
      end
    end)
    |> elem(0)
    |> Enum.sort_by(&{status_rank(&1.status), &1.label})
  end

  # The security a plain creation would make, in the plan's in-memory index
  # under the next free negative id (#1203).
  defp simulate_creation(live, %{status: :create, ref: ref}) do
    id = -(Enum.count(live.securities_by_id, fn {id, _security} -> id < 0 end) + 1)
    put_security(live, simulated(ref, "EUR", id))
  end

  defp simulate_creation(live, _row), do: live

  # The layers on which the apply skips a row before it resolves any security
  # (ADR-0050 §3; the applier's per-row order): an unimportable line, then a
  # held or retired content hash (an in-file repeat counts `:hash`). A row
  # held back because another portfolio holds it (#1313) is judged after the
  # ladder, so its key may be resolved.
  @skipped_before_resolution [:hash, :retired, :unimportable]

  @doc """
  Whether the apply resolves nothing for a key, given its counts from
  `Portfolixir.Imports.reimport_counts/2` (`securities`, on the hash layers
  alone): the key has a counted row, and every one of them is skipped before
  the ladder runs — a hash, retired or in-file hit, or an unimportable line
  (#923). An allowlist, so a row on any other layer, a layer added later
  included, means the key may be resolved.
  """
  @spec resolves_nothing?(map()) :: boolean()
  def resolves_nothing?(counts) when is_map(counts) do
    Enum.any?(counts, fn {_layer, n} -> n > 0 end) and
      Enum.all?(counts, fn {layer, n} -> n == 0 or layer in @skipped_before_resolution end)
  end

  @doc """
  Whether a row of `resolution_plan/2` still needs the operator's choice,
  given its key's counts from `Portfolixir.Imports.reimport_counts/2`
  (`securities`, on the hash layers alone).

  A surfaced decision (`:needs_decision` or `:config_at_risk`) needs none
  when the apply resolves nothing for its key (`resolves_nothing?/1`, #923):
  the apply skips such rows before it resolves any security (ADR-0050 §3),
  so it never reaches the choice — the account rows' rule (board 04, note
  4). A key with a new row, or one judged after the ladder (an equal booking
  by its economics, an internal transfer), keeps the rule, as does a key with
  no counted row. A key collision needs one whatever its counts: no choice
  settles it, and the apply refuses the file (E25 S5, F36). A matched or
  plain create row surfaces none.
  """
  @spec decision_needed?(map(), map()) :: boolean()
  def decision_needed?(%{status: status} = resolution, counts)
      when status in [:needs_decision, :config_at_risk] do
    key_collision?(resolution) or not resolves_nothing?(counts)
  end

  def decision_needed?(_resolution, _counts), do: false

  defp key_collision?(%{conflict: %{type: :key_collision}}), do: true
  defp key_collision?(_resolution), do: false

  defp key_collision(ref, key, rows) do
    ref
    |> base_row(key, rows)
    |> Map.merge(%{
      status: :needs_decision,
      conflict: %{type: :key_collision, tier: nil, candidates: []},
      approval: :conflict
    })
  end

  @doc """
  The effective normalized reference of an entry: the parsed security ref with
  the booking currency as currency fallback (a CSV export carries no security
  currency, but its bookings do). No further guessing — a reference that still
  has no currency skips tiers 3–4.
  """
  @spec effective_ref(Entry.t()) :: ref()
  def effective_ref(%Entry{security: security} = entry) do
    normalized = normalize_ref(security || %{})
    %{normalized | currency: normalized.currency || normalize_code(entry.currency_code)}
  end

  defp base_row(ref, key, rows) do
    %{
      key: key,
      ref: ref,
      label: ref.name || ref.isin || ref.wkn || ref.ticker,
      rows: Enum.sort(rows),
      matched: nil,
      name_differs: nil,
      conflict: nil,
      candidates: [],
      at_risk: []
    }
  end

  defp classify(ref, key, rows, index) do
    base = base_row(ref, key, rows)

    case resolve(ref, index) do
      {:match, security, tier} ->
        base
        |> Map.put(:status, :matched)
        |> Map.put(:matched, %{security_id: security.id, tier: tier})
        |> Map.put(:name_differs, differing_name(ref, security))
        |> Map.put(:security, security)

      {:conflict, conflict} ->
        base
        |> Map.put(:status, :needs_decision)
        |> Map.put(:conflict, conflict)
        |> Map.put(:candidates, conflict.candidates)

      :create ->
        case config_at_risk(ref, index) do
          [] -> Map.put(base, :status, :create)
          at_risk -> base |> Map.put(:status, :config_at_risk) |> Map.put(:at_risk, at_risk)
        end
    end
  end

  # Matching never mutates stored master data (ADR-0029 §2), so a renamed
  # export would otherwise match silently and leave no trace that the file now
  # calls the security something else. The row carries the file's name; the
  # stored one is untouched (#609).
  defp differing_name(%{name: name}, security) when is_binary(name) do
    if comparable_name(name) == comparable_name(security.name), do: nil, else: name
  end

  defp differing_name(_ref, _security), do: nil

  defp comparable_name(nil), do: nil
  defp comparable_name(name), do: name |> String.split() |> Enum.join(" ") |> String.downcase()

  # Decisions first, then warnings, creations, matches — the order the
  # preview renders attention in.
  defp status_rank(:needs_decision), do: 0
  defp status_rank(:config_at_risk), do: 1
  defp status_rank(:create), do: 2
  defp status_rank(:matched), do: 3

  # Below this many leftovers the list is readable, so it is shown even for an
  # incremental file — the noise problem #607 describes starts at dozens.
  @leftover_noise_floor 5

  @doc """
  The §2 pre-apply inverse check: every config-bearing security (stored
  assignments or position targets) that is **transacted** (surfacing is scoped
  to securities affected by imports — a watch-only row without bookings is
  excluded so it does not drown the signal) and matches zero entries of the
  import — neither as a match nor as a candidate of a surfaced decision or
  config-at-risk warning. Returns
  `[%{security:, assignments?:, position_targets?:}]`.
  """
  @spec unmatched_config_securities([map()], Index.t()) :: [map()]
  def unmatched_config_securities(resolutions, %Index{} = index) do
    case unmatched_config_scope(resolutions, index) do
      :incremental -> []
      :full_export -> leftovers(resolutions, index)
    end
  end

  @doc """
  Whether the import looks like a **full re-export** — the case the §2 inverse
  check is written for — or an **incremental** file (issue #607).

  The check lists every transacted, config-bearing security the import does not
  touch. On a full re-export that is exactly the renamed or ISIN-changed
  security. On a small incremental file it is every *other* configured security
  in the portfolio, so the one real signal drowns in dozens of irrelevant rows.

  Two conditions must BOTH hold for the check to be skipped:

    * the file references fewer than half of the transacted securities, so it
      reads as adding bookings rather than re-exporting a history; and
    * the resulting list would be long enough to actually drown the signal
      (more than #{@leftover_noise_floor} rows).

  A short leftover list is signal, not noise, and is shown whatever the file
  looks like. Coverage rather than portfolio/depot scoping because a preview's
  accounts are still unmapped PP names at this point — the security references
  are the only resolved thing available before apply. Both thresholds lean
  toward showing: a false `:full_export` costs noise, a false `:incremental`
  hides a rename.
  """
  @spec unmatched_config_scope([map()], Index.t()) :: :full_export | :incremental
  def unmatched_config_scope(resolutions, %Index{} = index) do
    transacted = index.transacted_ids
    covered = MapSet.size(MapSet.intersection(touched_ids(resolutions), transacted))
    total = MapSet.size(transacted)
    broad? = total == 0 or covered * 2 >= total

    if broad? or length(leftovers(resolutions, index)) <= @leftover_noise_floor do
      :full_export
    else
      :incremental
    end
  end

  defp leftovers(resolutions, %Index{} = index) do
    touched = touched_ids(resolutions)

    index.securities_by_id
    |> Map.values()
    |> Enum.filter(fn security ->
      config_bearing?(security.id, index) and
        MapSet.member?(index.transacted_ids, security.id) and
        not MapSet.member?(touched, security.id)
    end)
    |> Enum.sort_by(& &1.name)
    |> Enum.map(fn security ->
      %{
        security: security,
        assignments?: MapSet.member?(index.assignment_ids, security.id),
        position_targets?: MapSet.member?(index.position_target_ids, security.id)
      }
    end)
  end

  defp touched_ids(resolutions) do
    resolutions
    |> Enum.flat_map(fn resolution ->
      matched = if resolution.matched, do: [resolution.matched.security_id], else: []

      matched ++
        Enum.map(resolution.candidates, & &1.id) ++
        Enum.map(resolution.at_risk, & &1.security.id)
    end)
    |> MapSet.new()
  end
end
