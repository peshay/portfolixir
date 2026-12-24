defmodule Portfolixir.Lifecycle.DepotMergeReimportTest do
  # What importing an export again does after its two depots were merged:
  # ADR-0050 §2 and its §16 invariants 1, 5 and the depot half of 6
  # (risk-tier: import idempotency, ADR-0036). The exports are synthetic;
  # every name, amount and identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.WorldFixtures, only: [portfolio!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios.SecuritiesAccount

  setup do
    portfolio = portfolio!("Depot import target")

    assert %{created_transactions: 7, created_securities_accounts: 2} =
             apply!(household(:applied), portfolio)

    %{
      portfolio: portfolio,
      source: Repo.get_by!(SecuritiesAccount, name: "Depot 2"),
      target: Repo.get_by!(SecuritiesAccount, name: "Depot 1")
    }
  end

  # User story:
  # As the operator who merged "Depot 2" into "Depot 1",
  # I want the next import of the same export, byte-identical or drifted, to
  # create nothing, and a later export that still names the old depot to book
  # its new rows once, on the survivor,
  # so that the merge never books the history a second time and the history
  # stays in one depot.
  #
  # Acceptance criteria:
  # - The export as it was applied creates no booking, account, depot or
  #   security, with the preview's prefill and without a mapping; each row is
  #   reported with the layer that caught it: `hash` for a row that moved or
  #   stayed, `retired` for the security transfer between the two depots and a
  #   collapsed row.
  # - The drifted export (another decimal precision, so no content hash
  #   matches) creates nothing either: "Depot 2" resolves to the survivor as a
  #   former name, its rows are caught by their figures, and the transfer
  #   between the two is a reported internal transfer.
  # - A newer file's new purchase naming "Depot 2" is booked on "Depot 1", and
  #   nothing else; the file imported again creates nothing.
  for collapse? <- [false, true] do
    @tag collapse: collapse?
    test "an export imported again books only what is new (collapse_key_equal #{collapse?})",
         %{portfolio: portfolio, target: target} = ctx do
      merge!(ctx)
      assert Repo.reload!(target).former_names == ["Depot 2"]

      applied = household(:applied)
      drifted = household(:drifted)

      # Rows: 1 and 2 the deposits, 3 the target's purchase, 4 the source's,
      # 5 the transfer, 6 and 7 the purchases of equal key, the source's first.
      pair = if ctx.collapse, do: :retired, else: :hash
      stayed = for row <- 1..4, do: {row, :hash}

      files = [
        {"as applied", applied, stayed ++ [{5, :retired}, {6, pair}, {7, :hash}], []},
        {"drifted", drifted, for(row <- [1, 2, 3, 4, 6, 7], do: {row, :economics}), [5]}
      ]

      for {file, preview, layers, transfers} <- files,
          {mapping, params} <- [
            {"prefilled", prefilled(preview)},
            {"unmapped", %{portfolio_id: portfolio.id}}
          ] do
        {{:ok, result}, written} = attempt(preview, params)

        assert {file, mapping, written} == {file, mapping, %{}}

        assert {file, mapping, Enum.map(result.duplicate_entries, &{&1.row, &1.layer})} ==
                 {file, mapping, layers}

        assert {file, mapping, Enum.map(result.internal_transfers, & &1.row)} ==
                 {file, mapping, transfers}
      end

      assert Imports.resolve_accounts(drifted).depots == %{
               "Depot 2" => {:ok, target.id, :former},
               "Depot 1" => {:ok, target.id, :live}
             }

      newer = household(:applied, [buy({"Depot 2", "Giro"}, {"1", "110.00"}, "2025-06-01")])
      {{:ok, _result}, written} = attempt(newer, prefilled(newer))

      assert {"newer", written} == {"newer", %{bookings: 1}}
      assert Repo.get_by!(Transaction, date: ~D[2025-06-01]).securities_account_id == target.id

      {{:ok, _result}, written} = attempt(newer, prefilled(newer))
      assert {"newer, once more", written} == {"newer, once more", %{}}
    end
  end

  # Two depots at one broker in one file: a deposit on each cash account, a
  # purchase into each depot, a transfer from "Depot 2" to "Depot 1", and one
  # purchase on the same day with the same amount into each depot, paid from
  # "Giro" (the pair of equal key a merge asks about). The drifted variant
  # writes every number with another precision, as an export after an edit
  # inside Portfolio Performance would.
  defp household(variant, more \\ []) do
    {giro, giro_2, first, second, moved, pair} =
      case variant do
        :applied ->
          {"10000.00", "5000.00", {"5", "500.00"}, {"3", "330.00"}, "1", {"2", "200.00"}}

        :drifted ->
          {"10000.0", "5000.000", {"5.0", "500.0"}, {"3.00", "330.0"}, "1.0", {"2.0", "200.000"}}
      end

    transfer = %{
      "type" => "SECURITY_TRANSFER",
      "portfolio" => "Depot 2",
      "otherPortfolio" => "Depot 1",
      "date" => "2025-02-15",
      "currency" => "EUR",
      "shares" => num(moved),
      "security" => fund()
    }

    rows = [
      deposit("Giro", giro, "2025-01-02"),
      deposit("Giro 2", giro_2, "2025-01-03"),
      buy({"Depot 1", "Giro"}, first, "2025-01-10"),
      buy({"Depot 2", "Giro 2"}, second, "2025-01-20"),
      transfer,
      buy({"Depot 2", "Giro"}, pair, "2025-03-01"),
      buy({"Depot 1", "Giro"}, pair, "2025-03-01")
    ]

    parse!(json(rows ++ more))
  end

  defp fund, do: %{"name" => "Example Depot Fund", "isin" => isin("XT", 2), "currency" => "EUR"}

  defp buy(accounts, amounts, date), do: purchase(accounts, fund(), amounts, date)

  defp merge!(ctx) do
    {:ok, preview} = Lifecycle.preview_depot_merge(ctx.source.id, ctx.target.id)
    assert [_pair] = preview.key_equal_pairs
    assert [_transfer] = preview.internal_transfers

    {:ok, _record, :applied} =
      Lifecycle.merge_depot(
        Actor.api_token_rw("synthetic-agent"),
        ctx.source.id,
        ctx.target.id,
        %{
          plan_digest: preview.plan_digest,
          collapse_key_equal: ctx.collapse
        }
      )
  end
end
