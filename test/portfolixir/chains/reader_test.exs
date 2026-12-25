defmodule Portfolixir.Chains.ReaderTest do
  # ADR-0059 §5, §6, §7, §8, §9, §10 (FR-58): the run that stores what the
  # Esplora adapter read. Every answer is synthetic
  # (Portfolixir.EsploraFixtures: ten minutes a block from the real genesis
  # time); no test touches the network. The run's lock is scoped to the
  # test's connection (DataCase), so the module runs async.
  use Portfolixir.DataCase, async: true

  import Ecto.Query
  import ExUnit.CaptureLog
  import Portfolixir.CycleFixtures, only: [chain_coin!: 0, chain_coin!: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.EsploraFixtures

  alias Portfolixir.Chains.ChainRead
  alias Portfolixir.Chains.Reader
  alias Portfolixir.Journal.Entry, as: JournalEntry
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.LibSource
  alias Portfolixir.SourceAliases

  @now ~U[2026-11-12 12:00:00Z]
  @evening ~U[2026-11-12 18:00:00Z]
  @next_day ~U[2026-11-13 12:00:00Z]
  @tip 870_000
  @past [210_000, 420_000, 630_000, 840_000]

  defp run(opts \\ []), do: Reader.run(:bitcoin, Keyword.put_new(opts, :now, @now))

  defp state, do: Repo.get_by(ChainRead, chain: "bitcoin")

  defp halvings(security) do
    Repo.all(
      from(e in SecurityEvent,
        where: e.security_id == ^security.id and e.kind == :halving,
        order_by: e.chain_height
      )
    )
  end

  defp halving(security, height),
    do: Repo.get_by(SecurityEvent, security_id: security.id, chain_height: height)

  # A block answer of the synthetic chain with another timestamp.
  defp retimed(height, unix),
    do: {"block/#{hash(height)}", {200, Jason.encode!(%{block(height) | "timestamp" => unix})}}

  # What mempool.space was asked since the last call, and which of it a
  # past halving's hash.
  defp asked, do: for({"mempool.space", path} <- requested(), do: path)

  defp asked_halvings(asked), do: Enum.filter(@past, &("block-height/#{&1}" in asked))

  # The synthetic chain with its last 2,016 blocks `spacing` seconds apart.
  defp chain_at(tip, spacing) do
    {:chain, tip, Map.new([retimed(tip - 2016, timestamp(tip) - 2016 * spacing)])}
  end

  # A chain whose tip was mined a minute before `now`, the blocks before it
  # ten minutes apart: in order and inside every bound but the tip's.
  defp chain_up_to(tip, now) do
    tip_at = DateTime.to_unix(now) - 60
    late = Enum.filter([tip, tip - 2016, 1_050_000], &(&1 <= tip))
    {:chain, tip, Map.new(late, &retimed(&1, tip_at - (tip - &1) * 600))}
  end

  # User story:
  # As the operator who bound a security to Bitcoin,
  # I want the run to store each past halving as the chain states it,
  # so that Bitcoin's chart aligns on facts read from the chain itself and
  # nobody types a halving date.
  #
  # Acceptance criteria (ADR-0059 §5, §7, §8):
  # - Each halving k × 210,000 at or below tip − 5 lands as a `halving` event
  #   with `timing: exact`, `confirmed: true`, `source_quality: primary`,
  #   `machine_generated: false`, the UTC date of the block's timestamp (the
  #   block of 2024 was mined at 00:09 UTC), the source's
  #   `{base}/block/{hash}` and `checked_at` the day it was read.
  # - Each write is journaled under the system job `chain_read`.
  # - The state row records the host, the tip, the timestamps of the tip and
  #   of tip − 2,016 and the time of the run, and holds no error.
  # - A confirmed halving is never asked nor written again; the genesis
  #   block is asked once a day of each source.
  # - With fewer than six confirmations a halving stays unconfirmed.
  describe "past halvings" do
    test "a run stores them confirmed, journals them and records what it read" do
      security = chain_coin!()
      fourth = ~U[2024-04-20 00:09:27Z]
      mined = retimed(840_000, DateTime.to_unix(fourth))
      serve(%{"mempool.space" => {:chain, @tip, Map.new([mined])}})
      mark = journal_mark()

      assert run() ==
               {:ok, %{chain: :bitcoin, host: "mempool.space", tip: @tip, securities: 1}}

      assert [first, second, third, last, estimate] = halvings(security)
      assert {estimate.chain_height, estimate.timing} == {1_050_000, :window}

      for {event, height, date} <- [
            {first, 210_000, ~D[2013-01-01]},
            {second, 420_000, ~D[2016-12-29]},
            {third, 630_000, ~D[2020-12-26]},
            {last, 840_000, ~D[2024-04-20]}
          ] do
        assert %{
                 chain_height: ^height,
                 date: ^date,
                 date_end: nil,
                 timing: :exact,
                 confirmed: true,
                 source_quality: :primary,
                 machine_generated: false,
                 checked_at: ~D[2026-11-12]
               } = event

        assert event.source_url == "https://mempool.space/api/block/" <> hash(height)
      end

      written = for entry <- entries_since(mark), do: {entry.actor_type, entry.actor_label}
      assert written == List.duplicate({:system_job, "chain_read"}, 5)
      assert Enum.all?(entries_since(mark), &(&1.resource_type == "security_event"))

      tip_at = DateTime.from_unix!(timestamp(@tip))
      tip_2016_at = DateTime.from_unix!(timestamp(@tip - 2016))

      assert %{
               source_host: "mempool.space",
               tip_height: @tip,
               tip_at: ^tip_at,
               tip_2016_at: ^tip_2016_at,
               last_ok_at: @now,
               last_tried_at: @now,
               last_error: nil,
               genesis_checked_on: ~D[2026-11-12],
               genesis_checked_host: "mempool.space"
             } = state()
    end

    test "a later run asks no confirmed halving again, and the genesis block once a day" do
      security = chain_coin!()
      serve(%{"mempool.space" => {:chain, @tip}, "blockstream.info" => {:chain, @tip}})
      assert {:ok, _summary} = run()

      asked = asked()
      assert {"block-height/0" in asked, asked_halvings(asked)} == {true, @past}
      stored = Enum.filter(halvings(security), & &1.confirmed)

      assert {:ok, _summary} = run(now: @evening)
      evening = asked()
      assert {"block-height/0" in evening, asked_halvings(evening)} == {false, []}

      assert {:ok, _summary} = run(now: @next_day)
      next_day = asked()
      assert {"block-height/0" in next_day, asked_halvings(next_day)} == {true, []}

      # Another source is another genesis check, on the same day too.
      serve(%{"mempool.space" => {:status, 503}, "blockstream.info" => {:chain, @tip}})
      {result, _log} = with_log(fn -> run(now: DateTime.add(@next_day, 3600)) end)
      assert {:ok, %{host: "blockstream.info"}} = result
      assert {"blockstream.info", "block-height/0"} in requested()

      assert Enum.filter(halvings(security), & &1.confirmed) == stored
    end

    test "the estimate becomes the block's date, confirmed from the sixth confirmation on" do
      now = ~U[2029-01-01 12:00:00Z]
      security = chain_coin!()

      # The run at 1,049,990 is the earlier one a halving the registry does
      # not know needs, so only the depth holds the second run's back.
      serve(%{"mempool.space" => {:chain, 1_049_990}})
      assert {:ok, _summary} = run(now: now)
      estimate = halving(security, 1_050_000)
      assert estimate.timing == :window

      # The halving's own block as the tip, and the fifth confirmation.
      for {tip, minutes} <- [{1_050_000, 30}, {1_050_004, 60}] do
        serve(%{"mempool.space" => {:chain, tip}})
        assert {:ok, _summary} = run(now: DateTime.add(now, minutes, :minute))
        pending = halving(security, 1_050_000)
        assert pending.id == estimate.id
        assert {pending.timing, pending.date_end} == {:exact, nil}
        assert {pending.confirmed, pending.source_quality} == {false, :unverified}
        assert pending.date == ~D[2028-12-21]
        assert halving(security, 1_260_000).timing == :window
      end

      serve(%{"mempool.space" => {:chain, 1_050_005}})
      assert {:ok, _summary} = run(now: DateTime.add(now, 7200))
      confirmed = halving(security, 1_050_000)
      assert confirmed.id == estimate.id
      assert {confirmed.confirmed, confirmed.source_quality} == {true, :primary}

      assert [%{chain_height: 1_260_000}] = Enum.reject(halvings(security), & &1.confirmed)
    end
  end

  # User story (ADR-0059 §5):
  # As the operator whose server keeps the time of its own place,
  # I want a halving dated by the UTC day of its block,
  # so that the date is the one the chain states, wherever the server stands.
  #
  # Acceptance criteria:
  # - The reader asks the server's clock for the day of a run and for nothing
  #   else: no block's time and no end of the estimate goes through a zone.
  #
  # The source is read, not a run: a VM takes its zone when it starts, and on a
  # server in UTC a date moved to the server's day is the same date.
  test "no halving's date goes through the server's time zone" do
    sources = Enum.map(Path.wildcard("lib/portfolixir/chains/*.ex"), &File.read!/1)
    assert Enum.flat_map(sources, &zone_reads/1) == ["Portfolixir.Clock.local_date(now)"]

    for {moved, read} <- [
          {"DateTime.from_unix!(unix) |> Clock.local_date()", "Portfolixir.Clock.local_date()"},
          {"DateTime.shift_zone!(at, zone)", "DateTime.shift_zone!(at, zone)"},
          {":calendar.universal_time_to_local_time(at)",
           ":calendar.universal_time_to_local_time(at)"}
        ] do
      assert zone_reads("alias Portfolixir.Clock\ndef date(at), do: #{moved}") == [read]
    end
  end

  # The calls that read the server's clock or move a time into a zone.
  defp zone_reads(source) do
    for {{:., _, [module, name]}, _, _args} = call <-
          source |> SourceAliases.resolve() |> LibSource.nodes(),
        zoned?(module, name),
        do: Macro.to_string(call)
  end

  defp zoned?({:__aliases__, _, [:Portfolixir, :Clock]}, _name), do: true
  defp zoned?({:__aliases__, _, [:DateTime]}, name), do: name in [:now, :shift_zone, :shift_zone!]
  defp zoned?({:__aliases__, _, [:NaiveDateTime]}, name), do: name == :local_now
  defp zoned?(module, _name), do: module == :calendar

  # User story (ADR-0059 §5, §7, precision of 2026-11-13):
  # As the operator whose halvings land as primary-quality facts,
  # I want a single lying answer neither to confirm a halving nor to lock
  # the honest sources out,
  # so that a false tip does no lasting harm.
  #
  # Acceptance criteria:
  # - A first run confirms no halving the registry does not know, however
  #   deep it lies; a later run, bounded by the stored tip, does.
  # - A tip further ahead of the stored one than the time since its block
  #   allows is refused and stores nothing, so the honest source is read
  #   again. The bounds themselves are esplora_test.exs.
  describe "a forged tip" do
    test "on a first run confirms no unknown halving until a later run" do
      security = chain_coin!()
      now = ~U[2028-04-20 12:00:00Z]
      serve(%{"mempool.space" => chain_up_to(1_050_010, now)})
      assert {:ok, %{tip: 1_050_010}} = run(now: now)

      confirmed = for event <- halvings(security), event.confirmed, do: event.chain_height
      assert confirmed == @past

      fifth = halving(security, 1_050_000)
      assert {fifth.confirmed, fifth.source_quality} == {false, :unverified}
      assert {fifth.timing, fifth.date} == {:exact, ~D[2028-04-20]}

      later = DateTime.add(now, 6 * 3600)
      serve(%{"mempool.space" => chain_up_to(1_050_040, later)})
      assert {:ok, %{tip: 1_050_040}} = run(now: later)

      fifth = halving(security, 1_050_000)
      assert {fifth.confirmed, fifth.source_quality} == {true, :primary}
    end

    test "ahead of the stored one is refused and locks no honest source out" do
      security = chain_coin!()
      serve(%{"mempool.space" => {:chain, 925_000}})
      assert {:ok, %{tip: 925_000}} = run(now: @next_day)
      estimate = halving(security, 1_050_000)

      # 950,000 is what a first run would still take that day; the stored
      # tip's block, 100 days old, allows some 941,000.
      later = DateTime.add(@next_day, 1, :day)

      serve(%{
        "mempool.space" => {:status, 503},
        "blockstream.info" => chain_up_to(950_000, later)
      })

      {result, _log} = with_log(fn -> run(now: later) end)
      assert {:error, [_primary, %{error: "tip_ahead"}]} = result
      assert state().last_error == "mempool.space: http_503; blockstream.info: tip_ahead"
      assert state().tip_height == 925_000
      assert halving(security, 1_050_000) == estimate

      serve(%{"mempool.space" => {:chain, 925_001}})
      assert {:ok, %{tip: 925_001}} = run(now: DateTime.add(later, 6 * 3600))
    end
  end

  # User story:
  # As the operator reading the next halving on the chart,
  # I want it stored as a window between the recent block time and the
  # protocol's target, refreshed at most once a day,
  # so that the estimate states how well it is known and stays current
  # within a day.
  #
  # Acceptance criteria (ADR-0059 §6):
  # - One unconfirmed event for the first k × 210,000 above the tip, `timing:
  #   window`, `source_quality: unverified`: one end at the tip's timestamp +
  #   the remaining blocks × the mean block time of the last 2,016 blocks,
  #   the other at the ten-minute target; `date` the earlier, `date_end` the
  #   later of the two UTC dates.
  # - Its note names the tip, both timestamps, the mean and both ends.
  # - A second run the same day writes nothing; the next day's run writes it.
  describe "the next halving" do
    test "is a window between the recent mean block time and the target" do
      rows = [
        {"nine minutes a block", 540, ~D[2028-08-18], ~D[2028-12-21]},
        {"eleven minutes a block: the target first", 660, ~D[2028-12-21], ~D[2029-04-25]}
      ]

      estimates =
        for {name, spacing, _from, _to} <- rows, into: %{} do
          security = chain_coin!()
          serve(%{"mempool.space" => chain_at(@tip, spacing)})
          assert {:ok, _summary} = run()
          {name, halving(security, 1_050_000)}
        end

      assert Map.new(estimates, fn {name, e} -> {name, {e.timing, e.date, e.date_end}} end) ==
               Map.new(rows, fn {name, _spacing, from, to} -> {name, {:window, from, to}} end)

      estimate = estimates["nine minutes a block"]
      assert estimate.confirmed == false
      assert estimate.source_quality == :unverified
      assert estimate.machine_generated == false
      assert estimate.checked_at == ~D[2026-11-12]
      assert estimate.source_url == "https://mempool.space/api/block/" <> hash(@tip)

      for basis <- ~w(870000 2025-07-20T10:15:05Z 2025-07-07T19:51:05Z 540 2028-08-18 2028-12-21) do
        assert estimate.note =~ basis
      end

      refute estimate.note =~ "\n"
    end

    test "is written at most once a day" do
      security = chain_coin!()
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, _summary} = run()
      first = halving(security, 1_050_000)

      serve(%{"mempool.space" => chain_at(@tip + 100, 540)})
      mark = journal_mark()
      assert {:ok, _summary} = run(now: @evening)
      assert halving(security, 1_050_000) == first
      assert entries_since(mark) == []

      assert {:ok, _summary} = run(now: @next_day)
      next = halving(security, 1_050_000)
      assert next.checked_at == ~D[2026-11-13]
      assert next.date == ~D[2028-08-18]
      assert next.date_end == ~D[2028-12-21]
      assert [%JournalEntry{operation: :update}] = entries_since(mark)
    end
  end

  # User story:
  # As the operator with several securities, some bound and some not,
  # I want every security bound to Bitcoin to get its own halvings and no
  # other security any,
  # so that a binding is the only opt-in and each security carries the
  # facts about itself.
  #
  # Acceptance criteria (ADR-0059 §4, §10):
  # - Each security bound to Bitcoin gets the halvings and the estimate.
  # - An unbound security and one bound to a chain without a source get none.
  # - With no security bound to Bitcoin the run makes no request and stores
  #   no state.
  # - A security bound later gets its past halvings on the next run; the
  #   rows of the first are not written again.
  describe "the bound securities" do
    test "each security bound to Bitcoin gets its halvings, no other does" do
      first = chain_coin!()
      second = chain_coin!()
      unbound = chain_coin!(nil)
      litecoin = chain_coin!(:litecoin)
      serve(%{"mempool.space" => {:chain, @tip}})

      assert {:ok, _summary} = run()

      assert length(halvings(first)) == 5
      assert length(halvings(second)) == 5
      assert halvings(unbound) == []
      assert halvings(litecoin) == []
    end

    test "with no security bound to Bitcoin the run asks no host" do
      chain_coin!(nil)
      chain_coin!(:litecoin)
      serve(%{"mempool.space" => {:chain, @tip}})

      assert {:ok, :unbound} = run()
      assert requested() == []
      assert state() == nil
    end

    test "a security bound later gets its past halvings; the first's rows stay" do
      first = chain_coin!()
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, _summary} = run()
      stored = halvings(first)

      second = chain_coin!()
      _ = requested()
      mark = journal_mark()
      assert {:ok, _summary} = run(now: @evening)

      assert asked_halvings(asked()) == @past
      assert length(halvings(second)) == 5
      assert halvings(first) == stored

      written = entries_since(mark)
      assert length(written) == 5
      assert Enum.all?(written, &(&1.after["security_id"] == second.id))
    end

    test "a chain without a source is refused" do
      assert {:error, :no_source} = Reader.run(:litecoin, now: @now)
    end
  end

  # User story:
  # As the operator whose chain source fails,
  # I want a failed run to change nothing stored but its health,
  # so that the last estimate stands with its date and a dead source shows.
  #
  # Acceptance criteria (ADR-0059 §7, §8, §9):
  # - Both sources failing: no event written, the state row's `last_error`
  #   names each source's failure, `last_tried_at` moves, `last_ok_at` stays.
  # - The stored tip is handed to the adapter, so a source more than 6
  #   behind it is refused and the fallback answers; the stored tip never
  #   goes back.
  describe "the state row" do
    test "both sources failing change nothing but the state's error" do
      security = chain_coin!()
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, _summary} = run()
      before = halvings(security)
      serve(%{"mempool.space" => {:status, 503}, "blockstream.info" => {:status, 503}})
      mark = journal_mark()

      {result, log} = with_log(fn -> run(now: @next_day) end)
      assert {:error, failures} = result
      assert length(failures) == 2
      assert log =~ "chain read bitcoin: mempool.space: http_503"

      assert halvings(security) == before
      assert entries_since(mark) == []

      state = state()
      assert state.last_ok_at == @now
      assert state.last_tried_at == @next_day
      assert state.last_error == "mempool.space: http_503; blockstream.info: http_503"
      assert state.tip_height == @tip

      # The next success clears the error.
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, _summary} = run(now: DateTime.add(@next_day, 3600))
      assert state().last_error == nil
    end

    test "a source far behind the stored tip is refused; one block behind, it is taken" do
      chain_coin!()
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, _summary} = run()

      serve(%{"mempool.space" => {:chain, @tip - 7}, "blockstream.info" => {:chain, @tip + 1}})
      assert {:ok, %{host: "blockstream.info"}} = run(now: @evening)
      assert state().source_host == "blockstream.info"

      # One block behind is taken, and the state keeps the higher tip.
      serve(%{"mempool.space" => {:chain, @tip}})
      assert {:ok, %{host: "mempool.space", tip: @tip}} = run(now: @next_day)
      assert {state().source_host, state().tip_height} == {"mempool.space", @tip + 1}
      assert state().tip_at == DateTime.from_unix!(timestamp(@tip + 1))
    end
  end

  # User story:
  # As the operator whose instance must never hold half a run,
  # I want a write the events refuse to roll back every write of the run,
  # and a run that raises to stay its chain's,
  # so that the halvings are either all of one reading or none of it.
  #
  # Acceptance criteria (ADR-0059 §7):
  # - A refused write (here a source link that is not http(s)) writes no
  #   event and records `write_failed` in the state row.
  # - `run_all/1` answers `{:error, :crashed}` for a run that raised and
  #   logs it.
  describe "a run that cannot finish" do
    test "a refused write rolls the run back and is recorded" do
      security = chain_coin!()

      read = reading(@tip, %{base: "ftp://mempool.space/api"})
      {result, log} = with_log(fn -> run(read: read) end)

      assert {:error, {:write_failed, {:invalid, [:source_url]}}} = result
      assert log =~ "write_failed"
      assert halvings(security) == []

      assert state().last_error =~ "write_failed"
      assert state().last_ok_at == nil
    end

    # 600 × (e + U+0301) are 1,200 code points: cut by graphemes, the state
    # row's changeset would refuse them.
    test "an error of combining characters is cut to the column by code points" do
      chain_coin!()
      error = String.duplicate("e\u0301", 600)

      read = fn _heights_for, _opts ->
        {:error, [%{source: :mempool, host: "h", error: error}]}
      end

      {result, _log} = with_log(fn -> run(read: read) end)
      assert {:error, [_failure]} = result

      stored = state().last_error
      assert String.starts_with?(stored, "h: e\u0301")
      assert length(String.codepoints(stored)) <= 512
      assert String.valid?(stored)
    end

    test "a run that raises stays its chain's" do
      chain_coin!()
      read = fn _heights_for, _opts -> raise "synthetic adapter bug" end

      {results, log} = with_log(fn -> Reader.run_all(read: read, now: @now) end)

      assert results == [bitcoin: {:error, :crashed}]
      assert log =~ "synthetic adapter bug"
    end
  end

  # User story (ADR-0059 §3, §5, precision of 2026-11-13):
  # As the operator whose own instance takes a key in its URL's path,
  # I want the halvings' links to name my host and the block, nothing else,
  # so that the key never lands in an event, the journal or an API answer.
  #
  # Acceptance criteria:
  # - Every halving read from the own URL links to its host and block, the
  #   past ones and the estimate alike; a port other than 443 stays, an IPv6
  #   literal host is bracketed.
  # - No journal entry of the run carries the path.
  # (The public sources keep `{base}/block/{hash}`: "past halvings".)
  test "the own source's link names its host and port, never its path" do
    key = "k3y-SYNTHETIC-SECRET"

    rows = [
      {"no port", "https://node.example.com/#{key}/api", "node.example.com",
       "https://node.example.com/block/"},
      {"port 443", "https://node.example.com:443/#{key}/api", "node.example.com",
       "https://node.example.com/block/"},
      {"another port", "https://node.example.com:8443/#{key}/api", "node.example.com",
       "https://node.example.com:8443/block/"},
      {"IPv6", "https://[2a00:1450:4001:80b::200e]/#{key}/api", "2a00:1450:4001:80b::200e",
       "https://[2a00:1450:4001:80b::200e]/block/"},
      {"IPv6 and a port", "https://[2a00:1450:4001:80b::200e]:8443/#{key}/api",
       "2a00:1450:4001:80b::200e", "https://[2a00:1450:4001:80b::200e]:8443/block/"}
    ]

    mark = journal_mark()

    # A coin of its own for each row: the earlier ones' halvings are not
    # written again.
    links =
      for {name, base, host, _prefix} <- rows, into: %{} do
        security = chain_coin!()
        read = reading(@tip, %{source: :own, host: host, base: base})
        assert {:ok, _summary} = run(read: read)
        {name, Enum.map(halvings(security), & &1.source_url)}
      end

    assert links ==
             Map.new(rows, fn {name, _base, _host, prefix} ->
               {name, Enum.map(@past ++ [@tip], &(prefix <> hash(&1)))}
             end)

    entries = entries_since(mark)
    assert Enum.count(entries, &(&1.resource_type == "security_event")) == 5 * length(rows)

    assert Enum.filter(
             entries,
             &(inspect(&1, limit: :infinity, printable_limit: :infinity) =~ key)
           ) == []
  end

  # User story:
  # As the operator looking at the chart's cycle bar,
  # I want a chain without a successful run for 24 hours to read as stale,
  # so that a dead collector is visibly dead within a day.
  #
  # Acceptance criteria (ADR-0059 §8):
  # - Stale when `last_ok_at` lies 24 hours or more before `now`; a chain
  #   that never answered counts from its first try.
  # - A chain never tried is not stale.
  test "a chain is stale from exactly 24 hours without a successful run" do
    at = ~U[2026-11-11 12:00:00Z]
    answered = %ChainRead{last_ok_at: at, inserted_at: DateTime.add(at, -10, :day)}
    unanswered = %ChainRead{last_ok_at: nil, inserted_at: at}
    day = 24 * 3600

    rows = [
      {"a second short of a day after its success", answered, day - 1, false},
      {"a day after its success", answered, day, true},
      {"never answered, a second short of a day after its first try", unanswered, day - 1, false},
      {"never answered, a day after its first try", unanswered, day, true},
      {"never tried", nil, day, false}
    ]

    assert for({name, state, seconds, _stale?} <- rows, do: {name, stale?(state, at, seconds)}) ==
             for({name, _state, _seconds, stale?} <- rows, do: {name, stale?})
  end

  defp stale?(state, at, seconds), do: Reader.stale?(state, DateTime.add(at, seconds))
end
