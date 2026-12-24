defmodule Portfolixir.LegacyHashRows do
  @moduledoc """
  Imported bookings an edit of an earlier release changed to a kind that may
  hold no import hash, a stated balance or a split, and that kept theirs
  (ADR-0050 §1). The check that refuses such a row is taken off `transactions`
  and added back by the migration's own step, `NOT VALID` over the row, as on
  an upgraded instance. Both lock the table for the rest of the test, so a
  module that stores one is not async.
  """

  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Portfolixir.MergeWorlds, only: [import_dividend!: 5, import_row!: 2]

  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo
  alias Portfolixir.StoredRows

  @migration "priv/repo/migrations/20260925130000_create_retired_import_hashes.exs"
  @migration_module Portfolixir.Repo.Migrations.CreateRetiredImportHashes

  @doc "A deposit imported on `account`, today its stated balance of `amount` at the end of `date`."
  @spec legacy_anchor!(struct(), String.t(), Date.t(), String.t()) :: Transaction.t()
  def legacy_anchor!(account, amount, date, import_hash) do
    %{
      portfolio_id: account.portfolio_id,
      cash_account_id: account.id,
      type: "deposit",
      date: date,
      gross_amount: amount,
      currency_code: account.currency_code
    }
    |> import_row!(import_hash)
    |> retype!(type: "balance_adjustment")
  end

  @doc "A dividend of `security` imported in `depot`, paid on `cash`, today its 2:1 split."
  @spec legacy_split!({struct(), struct()}, struct(), Date.t(), String.t()) :: Transaction.t()
  def legacy_split!({_depot, _cash} = accounts, security, date, import_hash) do
    accounts
    |> import_dividend!(security, "1.00", date, import_hash)
    |> retype!(
      type: "split",
      split_ratio_numerator: 2,
      split_ratio_denominator: 1,
      gross_amount: nil,
      cash_account_id: nil,
      securities_account_id: nil
    )
  end

  defp retype!(row, fields) do
    Repo.query!("ALTER TABLE transactions DROP CONSTRAINT transactions_import_hash_kind_check")
    legacy = StoredRows.overwrite!(row, fields)
    capture_log(fn -> migration().add_kind_check(Repo) end)
    legacy
  end

  defp migration do
    case Code.ensure_loaded(@migration_module) do
      {:module, module} -> module
      {:error, _not_loaded} -> @migration |> Code.require_file() |> hd() |> elem(0)
    end
  end
end
