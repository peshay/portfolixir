defmodule Portfolixir.Imports.Entry do
  @moduledoc """
  Normalised representation of one row from a Portfolio Performance
  export, independent of source format (JSON or CSV).

  An entry is parser-side only — it carries the strings/decimals as
  they appeared in the export plus a `kind` mapped to one of
  `Portfolixir.Ledger.Transaction.kinds/0`. Turning an entry into a
  ledger transaction is the job of `Portfolixir.Imports.Applier`
  (Story 5), which resolves PP account/portfolio names to real
  Portfolixir IDs and computes the idempotency hash.

  All financial fields are `Decimal` — never floats — to satisfy the
  AGENTS.md money-precision rule.
  """

  @type security_ref :: %{
          optional(:isin) => String.t() | nil,
          optional(:wkn) => String.t() | nil,
          optional(:ticker) => String.t() | nil,
          optional(:name) => String.t() | nil,
          optional(:currency) => String.t() | nil
        }

  @type t :: %__MODULE__{
          source_row: pos_integer() | String.t() | nil,
          kind: String.t(),
          date: Date.t() | nil,
          time: Time.t() | nil,
          currency_code: String.t() | nil,
          gross_amount: Decimal.t() | nil,
          hash_amount: Decimal.t() | nil,
          hash_price: Decimal.t() | nil,
          fees: Decimal.t() | nil,
          taxes: Decimal.t() | nil,
          quantity: Decimal.t() | nil,
          price: Decimal.t() | nil,
          security: security_ref() | nil,
          written_name: String.t() | nil,
          pp_portfolio_name: String.t() | nil,
          pp_account_name: String.t() | nil,
          pp_counter_portfolio_name: String.t() | nil,
          pp_counter_account_name: String.t() | nil,
          note: String.t() | nil,
          warnings: [String.t()],
          companion_entries: [t()],
          companion_index: pos_integer() | nil
        }

  defstruct source_row: nil,
            kind: nil,
            date: nil,
            time: nil,
            currency_code: nil,
            gross_amount: nil,
            # The amount the content hash reads (ADR-0053 §3), apart from the
            # cash the entry books: a Portfolio Performance CSV row's Betrag,
            # a JSON row's `amount` (which a row with a split-off refund no
            # longer books whole, A1). `nil` makes the hash read
            # `gross_amount`.
            hash_amount: nil,
            # The price the content hash reads (ADR-0053 A3), apart from the
            # price the entry books: a JSON purchase's or sale's price derived
            # the way it was before the amendment of 2026-10-07, set only on a
            # row with a negative tax unit. `nil` makes the hash read `price`.
            hash_price: nil,
            fees: nil,
            taxes: nil,
            quantity: nil,
            price: nil,
            security: nil,
            # The security's name as the file writes it, set where the parser
            # reads another (a letter-spaced name a JSON row joins,
            # `SecurityName.read/1`), on the row and its companions: a CSV
            # import hashes that name. `nil` where `security` holds it.
            written_name: nil,
            pp_portfolio_name: nil,
            pp_account_name: nil,
            pp_counter_portfolio_name: nil,
            pp_counter_account_name: nil,
            note: nil,
            warnings: [],
            companion_entries: [],
            # Set by `flatten/1` on a split-off companion: its 1-based
            # position among its parent's companions (E25 S5, F37).
            companion_index: nil

  @doc """
  Flattens an entry list so each parent's `companion_entries` becomes
  a top-level entry of its own, ordered right after the parent and marked
  with its `companion_index` (1-based), so the applier can hash it with its
  parent and judge it after it (E25 S5, F37).
  """
  @spec flatten([t()]) :: [t()]
  def flatten(entries) do
    Enum.flat_map(entries, fn entry ->
      companions =
        entry.companion_entries
        |> Enum.with_index(1)
        |> Enum.map(fn {companion, index} -> %{companion | companion_index: index} end)

      [%{entry | companion_entries: []} | companions]
    end)
  end
end
