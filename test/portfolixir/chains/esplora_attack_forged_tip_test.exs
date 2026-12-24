defmodule Portfolixir.Chains.EsploraAttackForgedTipTest do
  # Sprint 29, the closing act's security lens on Lane H (finding 1, S1): a
  # lying Esplora source answers a tip far AHEAD of the stored one, below
  # the genesis ceiling of ADR-0059 §7, with blocks that echo their heights
  # and timestamps inside the bounds. Before the fix the forged tip was
  # stored: every honest source then read as `tip_behind` for about two
  # years, and from late February 2027 a forged tip confirmed the fifth
  # halving. The tip is now bounded from above by the stored one as well
  # (ADR-0059 §7, precision of 2026-11-13). Every answer is synthetic; no
  # test opens a socket.
  use Portfolixir.DataCase, async: true

  import Ecto.Query
  import ExUnit.CaptureLog
  import Portfolixir.EsploraFixtures

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Chains
  alias Portfolixir.Chains.ChainRead
  alias Portfolixir.Knowledge.SecurityEvent

  @honest 925_000

  defp bound! do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Synthetic Coin #{System.unique_integer([:positive])}",
        currency_code: "USD",
        asset_class: "crypto"
      })

    {:ok, bound} =
      Catalog.update_security(Actor.api_token_rw("synthetic-agent"), security, %{
        halving_chain: :bitcoin
      })

    bound
  end

  # The fourth halving's block, 840,000, mined 2024-04-20 00:09:27 UTC.
  @fourth_halving_time 1_713_571_767

  # The first run's ceiling (ADR-0059 §7, precision of 2026-11-13, the
  # re-check): the fourth halving + the seconds since its block / 600 × 1.1
  # + 36.
  defp first_run_ceiling(now),
    do: 840_000 + div((DateTime.to_unix(now) - @fourth_halving_time) * 11, 600 * 10) + 36

  # A forged chain: tip `tip`, every block echoes its height and hash, the
  # tip's time is `now - 60`, tip - 2016 two weeks earlier, everything in
  # bounds and in order; the real genesis hash at 0, synthetic halvings.
  defp forged(tip, now) do
    t_tip = DateTime.to_unix(now) - 60

    fn conn ->
      case suffix(conn.request_path) do
        "blocks/tip/height" ->
          Plug.Conn.send_resp(conn, 200, Integer.to_string(tip))

        "block-height/" <> height ->
          Plug.Conn.send_resp(conn, 200, hash(String.to_integer(height)))

        "block/" <> asked ->
          height =
            Enum.find(
              [tip, tip - 2016, 210_000, 420_000, 630_000, 840_000, 1_050_000],
              &(hash(&1) == asked)
            )

          ts =
            cond do
              height == tip -> t_tip
              height == tip - 2016 -> t_tip - 2016 * 600
              height == 1_050_000 -> t_tip - 600 * (tip - 1_050_000)
              true -> timestamp(height)
            end

          json(conn, %{block(height) | "timestamp" => ts})
      end
    end
  end

  defp halving(security, height) do
    Repo.one!(
      from(e in SecurityEvent,
        where: e.security_id == ^security.id and e.chain_height == ^height
      )
    )
  end

  # User story (ADR-0059 §7):
  # As the operator whose halvings land as primary-quality facts,
  # I want a tip far ahead of the stored one refused by a run,
  # so that one lying answer does not lock the honest sources out.
  #
  # Acceptance criteria:
  # - After an honest run at 925,000, a fallback that answers a tip above
  #   what that tip and its block's time allow, and below what a first run
  #   would take, fails with `tip_ahead`: the run hands on both. The stored
  #   tip and the next halving's estimate stay as they were. The bounds
  #   themselves are esplora_test.exs.
  # - The honest sources, back at the real tip, are read again: no
  #   `tip_behind`.
  test "a forged tip ahead of the stored one is refused and locks nobody out" do
    security = bound!()
    now = ~U[2026-11-13 12:00:00Z]

    serve(%{"mempool.space" => {:chain, @honest}})
    assert {:ok, %{run: %{status: :ok, tip: @honest}}} = Chains.refresh("bitcoin", now: now)
    estimate = halving(security, 1_050_000)

    later = DateTime.add(now, 600)
    # The stored tip's block is 99 days old: 925,000 + 15,703 + 36 pass.
    forged_tip = 950_000
    assert forged_tip < first_run_ceiling(later)

    serve(%{
      "mempool.space" => {:status, 503},
      "blockstream.info" => forged(forged_tip, later)
    })

    {result, _log} = with_log(fn -> Chains.refresh("bitcoin", now: later) end)
    assert {:ok, %{run: %{status: :failed, error: error}}} = result
    assert error == "mempool.space: http_503; blockstream.info: tip_ahead"

    assert Repo.get_by!(ChainRead, chain: "bitcoin").tip_height == @honest
    assert halving(security, 1_050_000) == estimate

    at = DateTime.add(later, 6 * 3600)
    serve(%{"mempool.space" => {:chain, @honest + 1}})
    assert {:ok, %{run: %{status: :ok, tip: tip}}} = Chains.refresh("bitcoin", now: at)
    assert tip == @honest + 1
  end

  # User story (ADR-0059 §5, §7, precision of 2026-11-13, the re-check):
  # As the operator whose instance reads the chain for the first time, or
  # for the first time successfully,
  # I want a first answer bounded by what the protocol already fixed, and
  # a halving the registry does not know confirmed only by a later run,
  # so that a single lying first answer can never confirm a halving.
  #
  # Acceptance criteria:
  # - With no stored tip, in April 2028 (the fifth halving's real
  #   neighbourhood) a forged tip of 1,050,010 passes the ceiling; the
  #   halving at 1,050,000 lands unconfirmed and `unverified`, the four
  #   known halvings confirmed. A later run, bounded by the stored tip,
  #   that reads it again confirms it.
  # - An honest first run still confirms the four known halvings.
  describe "a first run" do
    test "a forged tip in April 2028 lands the fifth halving unconfirmed until a later run" do
      security = bound!()
      at = ~U[2028-04-20 12:00:00Z]
      forged_tip = 1_050_010
      assert forged_tip <= first_run_ceiling(at)

      serve(%{"mempool.space" => forged(forged_tip, at)})
      assert {:ok, %{run: %{status: :ok, tip: ^forged_tip}}} = Chains.refresh("bitcoin", now: at)

      fifth = halving(security, 1_050_000)
      assert {fifth.confirmed, fifth.source_quality} == {false, :unverified}
      assert fifth.date == ~D[2028-04-20]

      for height <- [210_000, 420_000, 630_000, 840_000] do
        known = halving(security, height)
        assert {known.confirmed, known.source_quality} == {true, :primary}
      end

      later = DateTime.add(at, 6 * 3600)
      serve(%{"mempool.space" => forged(forged_tip + 30, later)})

      assert {:ok, %{run: %{status: :ok, tip: tip}}} = Chains.refresh("bitcoin", now: later)
      assert tip == forged_tip + 30

      fifth = halving(security, 1_050_000)
      assert {fifth.confirmed, fifth.source_quality} == {true, :primary}
    end

    test "an honest first run still confirms the four known halvings" do
      security = bound!()
      serve(%{"mempool.space" => {:chain, @honest}})

      assert {:ok, %{run: %{status: :ok, tip: @honest}}} =
               Chains.refresh("bitcoin", now: ~U[2026-11-13 12:00:00Z])

      for height <- [210_000, 420_000, 630_000, 840_000] do
        known = halving(security, height)
        assert {known.confirmed, known.source_quality, known.timing} == {true, :primary, :exact}
      end

      assert halving(security, 1_050_000).timing == :window
    end
  end
end
