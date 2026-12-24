defmodule Portfolixir.Chains.EsploraTest do
  # ADR-0059 §3, §7, §10 (Sprint 29, H2): the Esplora adapter. Every answer
  # is synthetic (Portfolixir.EsploraFixtures); no test touches the network.
  # The tests that set the operator's own URL change the application
  # environment and live in esplora_own_url_test.exs, which is not async.
  use ExUnit.Case, async: true

  import Portfolixir.EsploraFixtures

  alias Portfolixir.Chains.Esplora
  alias Portfolixir.Net.Http

  @now ~U[2026-11-12 12:00:00Z]
  @tip 870_000
  # The fallback is honest at a tip of its own, so that a reading that mixed
  # the two sources would show.
  @fallback_tip @tip + 3
  @signet_genesis "00000008819873e925422c1ff0f99f7cc9bbb232af63a077a480a3633bee1ef6"

  defp period(tip), do: [tip, tip - 2016]

  defp read(opts), do: Esplora.read(&period/1, Keyword.put_new(opts, :now, @now))

  # The reading of a source that answered everything right, without the
  # attempts before it.
  defp honest(source, tip) do
    host = %{mempool: "mempool.space", blockstream: "blockstream.info"}[source]

    %{
      source: source,
      host: host,
      base: "https://#{host}/api",
      tip: tip,
      genesis_checked: true,
      blocks: Map.new(period(tip), &{&1, %{height: &1, hash: hash(&1), timestamp: timestamp(&1)}})
    }
  end

  # The requests an ordinary run makes of a source at `tip`.
  defp asked(host, tip) do
    blocks = Enum.flat_map(period(tip), &["block-height/#{&1}", "block/#{hash(&1)}"])
    for path <- ["blocks/tip/height", "block-height/0" | blocks], do: {host, path}
  end

  # What a run makes of a primary that answers `spec` beside an honest
  # fallback: `{:read, reading}` where the primary's answers were taken, or the
  # code they were refused with, where the reading is the fallback's alone.
  # Anything else comes back whole.
  defp answer(spec, opts \\ []) do
    serve(%{"mempool.space" => spec, "blockstream.info" => {:chain, @fallback_tip}})
    fallback = honest(:blockstream, @fallback_tip)

    with {:ok, reading} <- read(opts) do
      case Map.pop(reading, :attempts) do
        {[], %{source: :mempool} = reading} -> {:read, reading}
        {[%{source: :mempool, host: "mempool.space", error: code}], ^fallback} -> code
        _mixed -> reading
      end
    end
  end

  # The rows `{name, body, code}` whose body at `path` of an otherwise valid
  # chain was not refused with their code.
  defp not_refused(rows, path) do
    for {name, body, code} <- rows,
        got = answer({:chain, @tip, %{path => {200, body}}}),
        got != code,
        do: {name, got}
  end

  # User story:
  # As the operator whose instance reads Bitcoin's halvings from the chain,
  # I want the chain source to ask one public Esplora host for the tip height
  # and the few blocks a run needs, and nothing else,
  # so that the app learns the two figures ADR-0059 opens and no host learns
  # more than that a block was read.
  #
  # Acceptance criteria:
  # - A run asks mempool.space for the tip, the hash at height 0 when the
  #   genesis check is due, and the hash and block of each height asked:
  #   only the three Esplora reads, six requests on an ordinary run.
  # - blockstream.info is not asked while mempool.space answers.
  # - The reading carries the source, its host and base, the tip, each
  #   block's height, hash and timestamp, and whether the genesis was checked.
  # - The genesis check runs only when the caller says it is due.
  # - A hash is asked and handed on in lower case, however the source writes it.
  describe "a run asks one source for what it needs" do
    test "mempool.space answers the tip, the genesis hash and the blocks asked" do
      assert answer({:chain, @tip}) == {:read, honest(:mempool, @tip)}
      assert requested() == asked("mempool.space", @tip)
    end

    test "the genesis check runs only when it is due" do
      assert {:read, reading} =
               answer({:chain, @tip}, genesis_due?: fn "mempool.space" -> false end)

      refute reading.genesis_checked
      refute {"mempool.space", "block-height/0"} in requested()
    end

    test "the heights asked follow from the tip, each read once" do
      serve(%{"mempool.space" => {:chain, 840_005}})

      assert {:ok, reading} =
               Esplora.read(fn tip -> [tip, 840_000, tip] end,
                 now: @now,
                 genesis_due?: fn _ -> false end
               )

      assert Map.new(reading.blocks, fn {height, block} -> {height, block.timestamp} end) ==
               Map.new([840_000, 840_005], &{&1, timestamp(&1)})

      assert Enum.map(requested(), &elem(&1, 1)) == [
               "blocks/tip/height",
               "block-height/840005",
               "block/#{hash(840_005)}",
               "block-height/840000",
               "block/#{hash(840_000)}"
             ]
    end

    test "hashes in upper case are read, asked and handed on in lower case" do
      tip_hash = hash(@tip)
      upper = %{block(@tip) | "id" => String.upcase(tip_hash)}

      spec =
        {:chain, @tip,
         %{
           "block-height/0" => {200, String.upcase(genesis_hash())},
           "block-height/#{@tip}" => {200, String.upcase(tip_hash) <> "\n"},
           "block/#{tip_hash}" => {200, Jason.encode!(upper)}
         }}

      assert answer(spec) == {:read, honest(:mempool, @tip)}
      assert requested() == asked("mempool.space", @tip)
    end
  end

  # User story:
  # As the operator whose halvings land as primary-quality facts,
  # I want every answer checked before the run hands it on,
  # so that a lagging source, a source on another chain or a lying answer
  # writes nothing, and the fallback is asked instead.
  #
  # Acceptance criteria (ADR-0059 §7), each refused with its code:
  # - the tip is a decimal integer of at most 12 digits (`invalid_tip`), and
  #   no more is asked of a source whose tip is refused;
  # - a hash has exactly 64 hex characters (`invalid_hash`), so that no answer
  #   steers the next request's path;
  # - a block's `id` and `height` echo the hash and height asked
  #   (`block_mismatch`), and its fields are there (`invalid_block`);
  # - a timestamp is an integer between the genesis block's time and the
  #   server's clock + 2 hours (`timestamp_out_of_bounds`);
  # - of two blocks 2,016 heights apart the higher one is the later
  #   (`blocks_out_of_order`);
  # - the hash at height 0 equals Bitcoin's genesis hash (`wrong_chain`).
  # - A refused primary is followed by the fallback, whose reading is the
  #   whole answer: nothing of the primary's is mixed in.
  describe "every answer is checked before it is handed on" do
    test "a tip that is not a plain number of at most 12 digits is invalid_tip" do
      rows = [
        {"words", "eight hundred", "invalid_tip"},
        {"empty", "", "invalid_tip"},
        {"negative", "-5", "invalid_tip"},
        {"signed", "+870000", "invalid_tip"},
        {"a fraction", "870000.5", "invalid_tip"},
        {"a whole float", "870000.0", "invalid_tip"},
        {"in exponent form", "8.7e5", "invalid_tip"},
        {"a hex number", "0xD4630", "invalid_tip"},
        {"fullwidth digits", "８７００００", "invalid_tip"},
        {"two numbers", "870000 870001", "invalid_tip"},
        {"a number with a NUL", "870000\0", "invalid_tip"},
        {"a number as a JSON string", ~s("870000"), "invalid_tip"},
        {"a JSON object", ~s({"height": 870000}), "invalid_tip"},
        {"thirteen digits", "1000000000000", "invalid_tip"},
        {"forty digits", String.duplicate("9", 40), "invalid_tip"},
        {"twelve digits, a number past any bound", "999999999999", "tip_ahead"}
      ]

      assert not_refused(rows, "blocks/tip/height") == []

      primary = for {"mempool.space", path} <- requested(), do: path
      assert Enum.uniq(primary) == ["blocks/tip/height"]

      assert answer({:chain, @tip, %{"blocks/tip/height" => {200, " #{@tip}\r\n"}}}) ==
               {:read, honest(:mempool, @tip)}
    end

    test "a hash that is not 64 hex characters is invalid_hash and never asked for" do
      a = &String.duplicate("a", &1)

      rows =
        for {name, body} <- [
              {"63 characters", a.(63)},
              {"65 characters", a.(65)},
              {"64 letters that are not hex", String.duplicate("g", 64)},
              {"a path", "../../blocks/tip/height" <> a.(41)},
              {"a dot segment", "../" <> a.(61)},
              {"an encoded slash", a.(58) <> "%2F..%2F"},
              {"a query", a.(60) <> "?x=1"},
              {"white space inside", a.(32) <> " " <> a.(31)},
              {"a newline inside", a.(32) <> "\n" <> a.(32)},
              {"a JSON string", ~s(") <> a.(62) <> ~s(")}
            ],
            do: {name, body, "invalid_hash"}

      assert not_refused(rows, "block-height/#{@tip}") == []

      refute Enum.any?(requested(), fn {host, path} ->
               host == "mempool.space" and String.starts_with?(path, "block/")
             end)
    end

    test "a block that is not the one asked is block_mismatch, a malformed one invalid_block" do
      json = Jason.encode!(block(@tip))
      with_fields = &Jason.encode!(Map.merge(block(@tip), &1))

      # Two `height` keys, of which the decoder keeps the first.
      heights = fn first, second ->
        String.replace(
          json,
          ~s("height":#{@tip}),
          ~s("height":#{first},"height":#{second})
        )
      end

      rows = [
        {"the height below", with_fields.(%{"height" => @tip - 1}), "block_mismatch"},
        {"the height above", with_fields.(%{"height" => @tip + 1}), "block_mismatch"},
        {"a negative height", with_fields.(%{"height" => -@tip}), "block_mismatch"},
        {"a height of 41 digits", with_fields.(%{"height" => 10 ** 40 + @tip}), "block_mismatch"},
        {"another block's hash", with_fields.(%{"id" => hash(@tip - 1)}), "block_mismatch"},
        {"two heights, the lie first", heights.(@tip - 1, @tip), "block_mismatch"},
        {"a height as text", with_fields.(%{"height" => "#{@tip}"}), "invalid_block"},
        {"a height as a float", with_fields.(%{"height" => @tip * 1.0}), "invalid_block"},
        {"a number as its id", with_fields.(%{"id" => 12_345}), "invalid_block"},
        {"a timestamp as text", with_fields.(%{"timestamp" => "#{timestamp(@tip)}"}),
         "invalid_block"},
        {"a fractional timestamp", with_fields.(%{"timestamp" => timestamp(@tip) + 0.5}),
         "invalid_block"},
        {"a null timestamp", with_fields.(%{"timestamp" => nil}), "invalid_block"},
        {"a list as its timestamp", with_fields.(%{"timestamp" => [1]}), "invalid_block"},
        {"a timestamp past a float's range",
         String.replace(json, ~s("timestamp":#{timestamp(@tip)}), ~s("timestamp":1e999)),
         "invalid_block"},
        {"no timestamp", Jason.encode!(Map.delete(block(@tip), "timestamp")), "invalid_block"},
        {"not JSON", "<html>block</html>", "invalid_block"},
        {"a JSON list", "[1, 2]", "invalid_block"}
      ]

      assert not_refused(rows, "block/#{hash(@tip)}") == []

      # What was checked is what is handed on, whatever stands around it.
      nested = String.duplicate("[", 30_000) <> String.duplicate("]", 30_000)

      for {name, body} <- [
            {"two heights, the lie second", heights.(@tip, @tip - 1)},
            {"another field nested thirty thousand deep",
             String.replace(json, ~s("tx_count":1), ~s("tx_count":#{nested}))}
          ] do
        assert body != json

        assert {name, answer({:chain, @tip, %{"block/#{hash(@tip)}" => {200, body}}})} ==
                 {name, {:read, honest(:mempool, @tip)}}
      end
    end

    test "a timestamp before the genesis block or past the clock's two hours is refused" do
      clock = DateTime.to_unix(@now)
      with_time = &Jason.encode!(Map.put(block(&1), "timestamp", &2))

      rows =
        for {name, timestamp} <- [
              {"zero", 0},
              {"negative", -1},
              {"a second before the genesis block", genesis_time() - 1},
              {"a second past the two hours", clock + 7_201},
              {"a day ahead of the clock", clock + 86_400},
              {"of 31 digits", 10 ** 30}
            ],
            do: {name, with_time.(@tip, timestamp), "timestamp_out_of_bounds"}

      assert not_refused(rows, "block/#{hash(@tip)}") == []

      # The genesis block's own on the lower block, so that the two stay in order.
      for {name, height, timestamp} <- [
            {"exactly two hours ahead", @tip, clock + 7_200},
            {"the genesis block's own", @tip - 2016, genesis_time()}
          ] do
        body = with_time.(height, timestamp)

        assert {:read, reading} =
                 answer({:chain, @tip, %{"block/#{hash(height)}" => {200, body}}}),
               name

        assert {name, reading.blocks[height].timestamp} == {name, timestamp}
      end
    end

    test "a tip block no later than the block 2,016 below it is blocks_out_of_order" do
      at = &Jason.encode!(Map.put(block(@tip), "timestamp", timestamp(@tip - 2016) + &1))

      rows = [
        {"ten minutes earlier", at.(-600), "blocks_out_of_order"},
        {"the same second", at.(0), "blocks_out_of_order"}
      ]

      assert not_refused(rows, "block/#{hash(@tip)}") == []

      assert {:read, _reading} =
               answer({:chain, @tip, %{"block/#{hash(@tip)}" => {200, at.(1)}}})
    end

    test "a genesis hash other than Bitcoin's is wrong_chain, none is invalid_hash" do
      rows = [
        {"testnet's in upper case", String.upcase(testnet_genesis_hash()), "wrong_chain"},
        {"zeros", String.duplicate("0", 64), "wrong_chain"},
        {"empty", "", "invalid_hash"}
      ]

      assert not_refused(rows, "block-height/0") == []
    end

    test "a primary that lies only at its last block leaves nothing of its own" do
      last = @tip - 2016
      lying = Jason.encode!(Map.put(block(last), "height", last + 1))

      assert answer({:chain, @tip, %{"block/#{hash(last)}" => {200, lying}}}) ==
               "block_mismatch"

      assert requested() ==
               asked("mempool.space", @tip) ++ asked("blockstream.info", @fallback_tip)
    end
  end

  # User story (ADR-0059 §7):
  # As the operator whose halvings land as primary-quality facts,
  # I want a tip bounded from below by the last stored one and the fourth
  # halving, and from above by the clock and the stored one,
  # so that a lagging source is passed over and a forged tip neither confirms
  # a halving that has not happened nor locks the honest sources out.
  #
  # Acceptance criteria, each edge from both sides:
  # - Not more than 6 below the last stored tip (`tip_behind`), not below the
  #   fourth halving's height, 840,000 (`tip_too_low`).
  # - Not above the height ten-minute spacing gives since the genesis block,
  #   times 1.1; with a stored tip and its block's time, not above that tip +
  #   the seconds since / 600 × 1.1 + 36, where a time after the clock counts
  #   as no time; without one, not above the same bound from the fourth
  #   halving's block (`tip_ahead`). The lower of the two holds.
  # - Nothing more is asked of a source whose tip is refused.
  test "the tip's bounds, each with its code" do
    in_march = ~U[2027-03-15 12:00:00Z]
    # 6,500 s are 10 blocks at the target, and 11.9 with the factor.
    stored = [last_tip: @tip, last_tip_at: DateTime.add(@now, -6_500)]
    ahead = [last_tip: @tip, last_tip_at: DateTime.add(@now, 7_200)]
    # (now − the genesis block's time) / 600 × 1.1 = 1,033,043.5. It binds
    # where the other bound is wider: a stored tip as old as the genesis block.
    genesis = [last_tip: 840_000, last_tip_at: DateTime.from_unix!(genesis_time())]
    # 840,000 + (now − 2024-04-20 00:09:27 UTC) / 600 × 1.1 + 36.
    first_run = 988_376
    honest_at = [now: in_march, last_tip: 925_000, last_tip_at: ~U[2026-11-13 12:00:00Z]]

    # The two widest ceilings lie past the clock on a synthetic chain of ten
    # minutes a block: a run there asks for no block.
    rows = [
      {"6 below the stored tip", @tip - 6, [last_tip: @tip], &period/1, :read},
      {"7 below the stored tip", @tip - 7, [last_tip: @tip], &period/1, "tip_behind"},
      {"far below both", @tip - 210_000, [last_tip: @tip], &period/1, "tip_behind"},
      {"zero after a stored tip", 0, [last_tip: @tip], &period/1, "tip_behind"},
      {"the fourth halving", 840_000, [], &period/1, :read},
      {"one below the fourth halving", 839_999, [], &period/1, "tip_too_low"},
      {"too low for the heights a run asks", 5, [], &period/1, "tip_too_low"},
      {"the stored tip's bound", @tip + 11 + 36, stored, &period/1, :read},
      {"one above it", @tip + 11 + 37, stored, &period/1, "tip_ahead"},
      {"a stored tip's time after the clock", @tip + 36, ahead, &period/1, :read},
      {"one above that", @tip + 37, ahead, &period/1, "tip_ahead"},
      {"the genesis block's bound", 1_033_043, genesis, fn _ -> [] end, :read},
      {"one above that bound", 1_033_044, genesis, &period/1, "tip_ahead"},
      {"a first run's bound", first_run, [], fn _ -> [] end, :read},
      {"one above a first run's", first_run + 1, [], &period/1, "tip_ahead"},
      {"past the fifth halving, a first run", 1_050_010, [now: in_march], &period/1, "tip_ahead"},
      {"past the fifth halving, after a stored tip", 1_050_010, honest_at, &period/1, "tip_ahead"}
    ]

    wrong =
      for {name, tip, opts, heights, expected} <- rows,
          got = bounded(tip, opts, heights),
          got != expected,
          do: {name, got}

    assert wrong == []
  end

  # `:read` where a run takes `tip`, or the code it is refused with; a refused
  # source that was asked for more comes back with what it was asked.
  defp bounded(tip, opts, heights) do
    serve(%{"mempool.space" => {:chain, tip}})
    result = Esplora.read(heights, Keyword.put_new(opts, :now, @now))
    asked = for {"mempool.space", path} <- requested(), do: path

    case {result, asked} do
      {{:ok, %{tip: ^tip}}, _asked} -> :read
      {{:error, [%{source: :mempool, error: code} | _]}, ["blocks/tip/height"]} -> code
      other -> other
    end
  end

  # User story:
  # As the operator whose chain source may fail,
  # I want a failing primary followed by the fallback in the same run, and a
  # run where both fail to hand nothing on,
  # so that one bad host never stops the halvings and never writes half an
  # answer (ADR-0059 §7).
  #
  # Acceptance criteria:
  # - A timeout, a 429, a 5xx, a 404, a refused connection or a body over
  #   the 64 KiB cap on the primary is followed by the fallback.
  # - A redirect is never followed, whatever its status and target, not even
  #   within the same host: the answer is refused as `redirect_refused` and
  #   its location is not asked. Without a location a 300, 302 or 304 is the
  #   status it is.
  # - Both failing answer `{:error, failures}` with each source's reason, and
  #   no part of any answer.
  # - A source slower than the deadline is a `timeout`. Where the caller sets
  #   no deadline it is ten seconds, for the whole request and for the wait
  #   for its next bytes.
  describe "failure behaviour" do
    test "a failing primary is followed by the fallback, its reason named" do
      tip = &{:chain, @tip, %{"blocks/tip/height" => &1}}
      too_deep = String.duplicate("[", 40_000) <> String.duplicate("]", 40_000)

      rows = [
        {"503", {:status, 503}, "http_503"},
        {"429", {:status, 429}, "http_429"},
        {"404", {:status, 404}, "http_404"},
        {"300 without a location", tip.({300, ""}), "http_300"},
        {"302 without a location", tip.({302, ""}), "http_302"},
        {"304", tip.({304, ""}), "http_304"},
        {"no answer in time", tip.(:timeout), "timeout"},
        {"a refused connection", &Req.Test.transport_error(&1, :econnrefused), "transport_error"},
        {"a tip of a byte over 64 KiB", tip.({200, String.duplicate("1", 64 * 1024 + 1)}),
         "body_too_large"},
        {"a block over 64 KiB", {:chain, @tip, %{"block/#{hash(@tip)}" => {200, too_deep}}},
         "body_too_large"}
      ]

      wrong = for {name, spec, code} <- rows, got = answer(spec), got != code, do: {name, got}
      assert wrong == []
    end

    test "a redirect is refused and its location never asked" do
      path = "/api/blocks/tip/height"

      rows = [
        {301, "https://elsewhere.example.com" <> path},
        {302, "https://elsewhere.example.com" <> path},
        {303, "https://elsewhere.example.com" <> path},
        {307, "https://elsewhere.example.com" <> path},
        {308, "https://elsewhere.example.com" <> path},
        {302, "https://blockstream.info" <> path},
        {302, "https://mempool.space/api/v2/blocks/tip/height"},
        {302, "http://mempool.space" <> path},
        {302, "https://10.0.0.1" <> path},
        {302, "//elsewhere.example.com" <> path},
        {302, "file:///etc/passwd"},
        {302, "data:text/plain,870000"}
      ]

      once = [{"mempool.space", "blocks/tip/height"} | asked("blockstream.info", @fallback_tip)]

      wrong =
        for {status, location} <- rows,
            spec = {:chain, @tip, %{"blocks/tip/height" => {:redirect, status, location}}},
            got = {answer(spec), requested()},
            got != {"redirect_refused", once},
            do: {status, location, got}

      assert wrong == []
    end

    test "both sources failing hand nothing on, each with its reason" do
      lying = Jason.encode!(Map.put(block(@tip), "id", hash(@tip - 1)))

      rows = [
        {"both behind the stored tip", {:chain, @tip - 100}, {:chain, @tip - 50},
         {"tip_behind", "tip_behind"}},
        {"a status, another chain", {:status, 502},
         {:chain, @tip, %{"block-height/0" => {200, testnet_genesis_hash()}}},
         {"http_502", "wrong_chain"}},
        {"another chain, a page", {:chain, @tip, %{"block-height/0" => {200, @signet_genesis}}},
         {:chain, @tip, %{"blocks/tip/height" => {200, "<html>870000</html>"}}},
         {"wrong_chain", "invalid_tip"}},
        {"another block, a status", {:chain, @tip, %{"block/#{hash(@tip)}" => {200, lying}}},
         {:status, 503}, {"block_mismatch", "http_503"}}
      ]

      wrong =
        for {name, primary, fallback, {first, second}} <- rows,
            :ok = serve(%{"mempool.space" => primary, "blockstream.info" => fallback}),
            got = read(last_tip: @tip),
            got !=
              {:error,
               [
                 %{source: :mempool, host: "mempool.space", error: first},
                 %{source: :blockstream, host: "blockstream.info", error: second}
               ]},
            do: {name, got}

      assert wrong == []
    end

    test "a tip slower than the deadline is a timeout and the fallback reads" do
      slow = fn conn ->
        Process.sleep(1_500)
        Plug.Conn.send_resp(conn, 200, Integer.to_string(@tip))
      end

      assert answer(slow, deadline_ms: 1_000) == "timeout"
    end

    test "a request has ten seconds unless the caller says otherwise" do
      serve(%{"mempool.space" => {:chain, @tip}})

      for {opts, deadline_ms} <- [{[], 10_000}, {[deadline_ms: 1_000], 1_000}] do
        client = client_options(fn -> assert {:ok, _reading} = read(opts) end)

        assert Enum.sort(Keyword.take(client, [:deadline_ms, :receive_timeout])) ==
                 [deadline_ms: deadline_ms, receive_timeout: deadline_ms]
      end
    end
  end

  # The options the adapter builds its client with while `read` runs, traced
  # in a process of its own: a process cannot trace itself.
  defp client_options(read) do
    # A module that is not loaded yet has no function to trace.
    Code.ensure_loaded!(Http)
    session = :trace.session_create(:esplora_client, self(), [])
    assert :trace.function(session, {Http, :new, 1}, true, [:local]) == 1

    reader =
      Task.async(fn ->
        receive do: (:read -> read.())
      end)

    :trace.process(session, reader.pid, true, [:call])
    send(reader.pid, :read)
    Task.await(reader)

    assert_receive {:trace, _pid, :call, {Http, :new, [options]}}
    :trace.session_destroy(session)
    options
  end

  # User story:
  # As the operator,
  # I want the caller's heights and options to reach a request only as what
  # the adapter knows,
  # so that no caller can put a path, a URL, a negative height or one above
  # the tip into a request, nor switch a check off by a wrong type.
  #
  # Acceptance criteria:
  # - `heights_for` returning a path, a float or no list raises before any
  #   block is asked: that is the caller's fault.
  # - A negative height or one above the tip fails the source that answered
  #   the tip (`heights_out_of_range`: a tip is the source's claim, so the
  #   heights it yields are too) before any block is asked, and the next
  #   source is asked.
  # - An option the adapter does not know (a URL, a host, a plug), a
  #   `last_tip` that is no non-negative integer and a `last_tip_at` that is no
  #   `DateTime` raise before any request, naming the option.
  describe "the caller's heights and options" do
    test "heights that are no list of integers raise before any block is asked" do
      serve(%{"mempool.space" => {:chain, @tip}})

      for heights <- [["1/../../x"], [1.0], :not_a_list] do
        assert_raise ArgumentError, ~r/heights_for must return a list/, fn ->
          Esplora.read(fn _tip -> heights end, now: @now, genesis_due?: fn _ -> false end)
        end

        assert {heights, requested()} == {heights, [{"mempool.space", "blocks/tip/height"}]}
      end
    end

    test "a height below 0 or above the tip fails each source before any block is asked" do
      serve(%{"mempool.space" => {:chain, @tip}, "blockstream.info" => {:chain, @tip}})

      for heights_for <- [fn _tip -> [-1] end, fn tip -> [tip + 1] end] do
        assert Esplora.read(heights_for, now: @now, genesis_due?: fn _ -> false end) ==
                 {:error,
                  [
                    %{source: :mempool, host: "mempool.space", error: "heights_out_of_range"},
                    %{
                      source: :blockstream,
                      host: "blockstream.info",
                      error: "heights_out_of_range"
                    }
                  ]}

        assert requested() == [
                 {"mempool.space", "blocks/tip/height"},
                 {"blockstream.info", "blocks/tip/height"}
               ]
      end
    end

    test "an option the adapter does not know or cannot read raises before any request" do
      serve(%{"mempool.space" => {:chain, @tip}})

      rows =
        for(value <- ["870000", 870_000.0, -1, :tip], do: {:last_tip, value}) ++
          [{:last_tip_at, "2026-11-12"}] ++
          for(
            option <- [:url, :base, :host, :plug, :allowed_hosts, :max_redirects],
            do: {option, "https://elsewhere.example.com"}
          )

      for {option, value} <- rows do
        assert_raise ArgumentError, ~r/\b#{option}\b/, fn -> read([{option, value}]) end
      end

      assert requested() == []
    end
  end

  # User story:
  # As the operator who may point the chain source at an own instance,
  # I want the URL I set checked as every outbound URL is,
  # so that a plain-http or private address is refused with its reason
  # rather than reached (ADR-0059 §3, §14).
  #
  # Acceptance criteria:
  # - https, no userinfo, no query or fragment, not even an empty one, a host
  #   resolving to public addresses only; each refusal names its reason. Which
  #   addresses are public is test/portfolixir/net/url_policy_test.exs.
  test "the operator's own URL is a plain https base on a public host" do
    rows = [
      {"https://node.example.com/api", :ok},
      {"https://node.example.com:8443/api", :ok},
      {"http://node.example.com/api", :scheme},
      {"node.example.com/api", :scheme},
      {"", :scheme},
      {nil, :scheme},
      {"https://user:pass@node.example.com/api", :userinfo},
      {"https://internal.test/api", :private_address},
      {"https://unresolvable.test/api", :unresolvable},
      {"https://node.example.com/api?x=1", :query},
      {"https://node.example.com/api?", :query},
      {"https://node.example.com/api#frag", :query},
      {"https://node.example.com/api#", :query}
    ]

    wrong =
      for {url, expected} <- rows,
          got = Esplora.check_own_url(url),
          got != if(expected == :ok, do: :ok, else: {:error, {:url_not_allowed, expected}}),
          do: {url, got}

    assert wrong == []
  end
end
