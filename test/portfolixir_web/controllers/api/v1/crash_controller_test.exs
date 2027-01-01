defmodule PortfolixirWeb.Api.V1.CrashControllerTest do
  # ADR-0058 §9 (FR-54): the crash windows over the API — GET
  # /api/v1/crashes, GET /api/v1/crashes/:key/rankings, and the writes PUT
  # /api/v1/crashes/:key, POST /api/v1/crashes and DELETE
  # /api/v1/crashes/:key. Every name and figure is synthetic.
  # group: :crash_benchmark -- the crash benchmark is one settings row for the
  # instance (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Portfolixir.CrashFixtures, only: [choose_crash_benchmark!: 1, manual_window!: 3]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2]

  import PortfolixirWeb.ConnCase,
    only: [api_conn: 0, api_data: 1, api_data: 2, api_errors: 1, api_errors: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Journal

  @crashes "/api/v1/crashes"

  defp path(key), do: @crashes <> "/" <> URI.encode_www_form(key)
  defp rankings(key), do: path(key) <> "/rankings"

  defp name!(key, name) do
    {:ok, _name} = Crashes.name_window(Actor.owner_ui(), key, %{"name" => name})
  end

  defp spring_window!, do: manual_window!("Synthetic Spring", ~D[2020-02-19], ~D[2020-03-23])

  # A fall of 30 % from 19 February to 23 March 2020, recovered on 18 August,
  # and two securities priced on both ends of it.
  defp crash_world! do
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {~D[2020-02-19], "100"},
      {~D[2020-03-23], "70"},
      {~D[2020-08-18], "101"}
    ])

    faller = create_security!(name: "Synthetic Faller", ticker: "SFL", isin: "DE000CRSH101")
    put_quotes!(faller, [{~D[2020-02-19], "50"}, {~D[2020-03-23], "40"}])

    riser = create_security!(name: "Synthetic Riser", ticker: "SRS", isin: "DE000CRSH119")
    put_quotes!(riser, [{~D[2020-02-19], "20"}, {~D[2020-03-23], "22"}, {~D[2020-06-23], "30"}])

    young = create_security!(name: "Synthetic Young", ticker: "SYG")
    put_quotes!(young, [{~D[2020-03-20], "9"}])

    choose_crash_benchmark!(index)
    %{index: index, faller: faller, riser: riser, young: young, key: "d:#{index.id}:2020-02-19"}
  end

  # No float anywhere: every financial figure travels as a string.
  defp floats(value) when is_float(value), do: [value]
  defp floats(%{} = map), do: map |> Map.values() |> Enum.flat_map(&floats/1)
  defp floats(list) when is_list(list), do: Enum.flat_map(list, &floats/1)
  defp floats(_value), do: []

  # The answers of `projection=full` (I45), one file each: the answer's body
  # pretty-printed, the ids of this world's rows as tokens.
  @full_fixtures Path.expand("../../../../support/fixtures/crashes", __DIR__)

  # crash_world! with the riser held, and a manual window over the same
  # days for the answers without a crash benchmark.
  defp projection_world! do
    world = crash_world!()
    buy!(base_world(name: "Synthetic Held World"), world.riser, quantity: "1", price: "20")
    Map.put(world, :manual, spring_window!())
  end

  defp tokens(world) do
    [
      {"@index@", world.index.id},
      {"@faller@", world.faller.id},
      {"@riser@", world.riser.id},
      {"@young@", world.young.id},
      {"@manual@", String.trim_leading(world.manual, "m:")}
    ]
  end

  # The file's body with this world's ids, whitespace outside strings
  # removed: the bytes the read answered when it was captured.
  defp full_fixture(name, world) do
    @full_fixtures
    |> Path.join(name)
    |> File.read!()
    |> then(fn text ->
      Enum.reduce(tokens(world), text, fn {token, id}, acc ->
        String.replace(acc, token, to_string(id))
      end)
    end)
    |> Jason.Formatter.minimize()
  end

  # An answer's bytes with each object's members in key order, nothing else
  # touched: every key and every value's text as the read wrote them.
  defp canonical(body),
    do: body |> Jason.decode!(objects: :ordered_objects) |> sorted() |> Jason.encode!()

  defp sorted(%Jason.OrderedObject{values: values}) do
    members = values |> Enum.map(fn {key, value} -> {key, sorted(value)} end)
    %Jason.OrderedObject{values: Enum.sort_by(members, &elem(&1, 0))}
  end

  defp sorted(list) when is_list(list), do: Enum.map(list, &sorted/1)
  defp sorted(value), do: value

  # User story (ADR-0058 §1, §3, §9):
  # As the agent the operator runs,
  # I want one read of the crash windows — the detected ones with their
  # names, the manual ones, the names that lost their window, the crash
  # benchmark and the rule's basis,
  # so that I read the same windows the operator sees and know how they
  # were found.
  #
  # Acceptance criteria:
  # - Without a crash benchmark: detected [] with reason no_crash_benchmark,
  #   benchmark null; manual windows are listed regardless, kind manual,
  #   dates ISO, the creating token named.
  # - With one: each detected window with its key, kind detected, its name,
  #   its dates, its closes and decline as decimal strings, provisional,
  #   recovered_on and max_gap_days; the benchmark with its standing.
  # - A name given for another benchmark is listed under unmatched_names.
  # - The computation basis names the rule and its threshold.
  test "lists the detected and manual windows and the unmatched names" do
    manual_key = spring_window!()
    data = api_data(@crashes)

    assert %{
             "benchmark" => nil,
             "reason" => "no_crash_benchmark",
             "detected" => [],
             "unmatched_names" => [],
             "computation_basis" => %{"rule" => "peak_trough_v1", "threshold" => "0.10"}
           } = data

    assert [
             %{
               "key" => ^manual_key,
               "kind" => "manual",
               "name" => "Synthetic Spring",
               "start" => "2020-02-19",
               "trough" => "2020-03-23",
               "author" => "operator",
               "created_at" => created_at
             }
           ] = data["manual"]

    assert {:ok, _at, 0} = DateTime.from_iso8601(created_at)

    %{index: index, key: key} = crash_world!()
    name!(key, "Synthetic Covid Fall")
    data = api_data(@crashes)
    index_id = index.id

    assert %{
             "reason" => nil,
             "benchmark" => %{
               "id" => ^index_id,
               "name" => "Synthetic Crash Index",
               "currency_code" => "EUR",
               "benchmark_security" => "unheld"
             },
             "detected" => [
               %{
                 "key" => ^key,
                 "kind" => "detected",
                 "name" => "Synthetic Covid Fall",
                 "start" => "2020-02-19",
                 "trough" => "2020-03-23",
                 "peak_close" => "100",
                 "trough_close" => "70",
                 "decline" => "-0.3",
                 "depth" => "crash",
                 "recovered_on" => "2020-08-18",
                 "provisional" => false,
                 "max_gap_days" => 148
               }
             ],
             "computation_basis" => %{"currency" => "EUR", "gaps" => gaps}
           } = data

    assert gaps =~ "max_gap_days"
    assert floats(data) == []

    other = create_security!(name: "Synthetic Other Index", ticker: "SOI")
    put_quotes!(other, [{~D[2021-01-04], "10"}])
    choose_crash_benchmark!(other)

    assert %{"detected" => [], "unmatched_names" => [unmatched]} = api_data(@crashes)

    assert %{
             "key" => ^key,
             "name" => "Synthetic Covid Fall",
             "benchmark_security_id" => ^index_id,
             "benchmark_name" => "Synthetic Crash Index",
             "start" => "2020-02-19",
             "for_current_benchmark" => false
           } = unmatched
  end

  # User story (ADR-0058, amendment of 2027-01-01, J1 and J2):
  # As the agent the operator runs,
  # I want to ask for the dips beside the crashes,
  # so that I see more falls when I mean to, and never by surprise.
  #
  # Acceptance criteria:
  # - min_depth=dip answers every fall of 5 % and more, each with its depth;
  #   without it, empty or as crash, the read answers the crashes, and the
  #   basis names the depth and the threshold it answered from.
  # - The fall that runs names how far the last close is below its high,
  #   last_decline beside decline; null in a window that recovered.
  # - A dip's key is ranked and named like a crash's.
  # - Another value, and any other parameter, answers 422 naming it (§9; the
  #   closed reads of ADR-0056 §9).
  test "the dips are answered when they are asked for" do
    %{index: index, key: crash} = crash_world!()

    put_quotes!(index, [
      {~D[2020-09-01], "110"},
      {~D[2020-09-08], "102"},
      {~D[2020-09-09], "104.5"}
    ])

    dip = "d:#{index.id}:2020-09-01"

    for {params, windows, depth, threshold} <- [
          {%{}, [{crash, "crash"}], "crash", "0.10"},
          {%{min_depth: ""}, [{crash, "crash"}], "crash", "0.10"},
          {%{min_depth: "crash"}, [{crash, "crash"}], "crash", "0.10"},
          {%{min_depth: "dip"}, [{crash, "crash"}, {dip, "dip"}], "dip", "0.05"}
        ] do
      data = api_data(@crashes, params)
      assert {params, Enum.map(data["detected"], &{&1["key"], &1["depth"]})} == {params, windows}

      basis = data["computation_basis"]
      assert {params, basis["min_depth"], basis["threshold"]} == {params, depth, threshold}
      assert basis["last_decline"] =~ "the last close / peak - 1"
    end

    assert [%{"last_decline" => nil}, %{"last_decline" => "-0.05"}] =
             api_data(@crashes, %{min_depth: "dip"})["detected"]

    assert %{"window" => %{"key" => ^dip, "depth" => "dip"}} = api_data(rankings(dip))
    body = %{window: %{name: "Synthetic Autumn Dip"}}
    assert :put |> api_request(path(dip), body) |> json_response(200)

    assert %{"min_depth" => ["is invalid: crash or dip"]} =
             api_errors(@crashes, %{min_depth: "0.03"})

    assert %{"benchmark" => [message]} = api_errors(@crashes, %{benchmark: "security:1"})
    assert message =~ "is unknown"
  end

  # User story (ADR-0058, amendment of 2027-01-01, J3 to J5):
  # As the agent the operator runs,
  # I want the newest falls side by side in one answer,
  # so that I can say who held and who came back in several of them, and of
  # how many, without one read a fall and list.
  #
  # Acceptance criteria:
  # - A row per security with a cell per window, the benchmark's own row, the
  #   two counts each with its n, every figure a decimal string and no rank
  #   anywhere. A cell without a figure says why, one with it has no reason.
  # - The parameters: universe, min_depth, windows, include_manual, order and
  #   limit; empty reads as absent, the limit is capped at 50 and echoed, and
  #   truncated says whether rows were left out.
  # - A bad value and an unknown parameter answer 422 naming it, a view that
  #   does not exist 404.
  test "the comparison answers a row per security and a cell per window" do
    %{index: index, riser: riser, key: crash} = crash_world!()

    put_quotes!(index, [
      {~D[2020-06-23], "90"},
      {~D[2020-09-01], "110"},
      {~D[2020-09-08], "102"}
    ])

    dip = "d:#{index.id}:2020-09-01"
    comparison = @crashes <> "/comparison"
    data = api_data(comparison)

    assert [%{"key" => ^crash, "depth" => "crash", "counted" => true}] = data["windows"]
    assert %{"limit" => 8, "truncated" => false, "securities" => 3} = data
    assert %{"min_depth" => "crash", "order" => "fell_less", "universe" => "catalogue"} = data
    assert %{"id" => _id, "benchmark_security" => "unheld"} = data["benchmark"]
    assert %{"cells" => [%{"key" => ^crash, "return" => "-0.3"}]} = data["reference"]

    assert Enum.map(data["rows"], & &1["security"]["name"]) ==
             ["Synthetic Faller", "Synthetic Riser", "Synthetic Young"]

    assert [_faller, risen, young] = data["rows"]

    assert risen["cells"] == [
             %{
               "key" => crash,
               "return" => "0.1",
               "rise" => "0.5",
               "back_on" => "2020-02-19",
               "days_back" => 0,
               "not_yet" => false
             }
           ]

    assert %{"fell_less" => %{"count" => 1, "n" => 1}, "back_first" => %{"count" => 1, "n" => 1}} =
             risen

    assert young["cells"] == [
             %{
               "key" => crash,
               "return" => nil,
               "return_reason" => "no_close_at_start",
               "rise" => nil,
               "rise_reason" => "no_close_at_start"
             }
           ]

    assert %{"fell_less" => %{"count" => 0, "n" => 0}} = young
    assert floats(data) == []
    refute inspect(data["rows"]) =~ "rank"
    assert data["computation_basis"]["counts"] =~ "finished"

    windows = fn params -> comparison |> api_data(params) |> Map.fetch!("windows") end
    keys = fn params -> params |> windows.() |> Enum.map(& &1["key"]) end
    manual = spring_window!()

    assert keys.(%{min_depth: "", windows: "", order: "", include_manual: ""}) == [crash]
    assert keys.(%{min_depth: "dip"}) == [dip, crash]
    assert keys.(%{min_depth: "dip", windows: "1"}) == [dip]
    assert manual in keys.(%{include_manual: "true"})

    asked = api_data(comparison, %{universe: "catalogue", order: "rise:" <> crash, limit: "1"})
    assert [%{"security" => %{"id" => first}}] = asked["rows"]
    assert first == riser.id
    assert %{"limit" => 1, "truncated" => true, "securities" => 3} = asked
    assert %{"limit" => 50} = api_data(comparison, %{limit: "400"})

    for {params, field, message} <- [
          {%{universe: "all"}, "universe", "is invalid: catalogue, held or view:<id>"},
          {%{min_depth: "5"}, "min_depth", "is invalid: crash or dip"},
          {%{windows: "21"}, "windows", "is invalid: a whole number from 1 to 20"},
          {%{windows: "two"}, "windows", "is invalid: a whole number from 1 to 20"},
          {%{limit: "0"}, "limit", "is invalid: a positive integer, at most 50"},
          {%{include_manual: "yes"}, "include_manual", "is invalid: true or false"},
          {%{order: "best"}, "order",
           "is invalid: fell_less, back_first, name, or return, rise or days_back with a " <>
             "window of this answer, as return:<key>"},
          {%{order: "return:" <> dip}, "order",
           "is invalid: fell_less, back_first, name, or return, rise or days_back with a " <>
             "window of this answer, as return:<key>"}
        ] do
      assert {params, api_errors(comparison, params)} == {params, %{field => [message]}}
    end

    assert %{"list" => [unknown]} = api_errors(comparison, %{list: "losers"})
    assert unknown =~ "is unknown"
    assert api_conn() |> get(comparison, %{universe: "view:999999"}) |> json_response(404)
  end

  # User story (ADR-0058 §5, §6, §9, amendment F2, F3; I45):
  # As the agent the operator runs,
  # I want a crash window's lists over the API, each figure a decimal string
  # beside the crash benchmark's, with the basis that produced them,
  # so that I can quote who fell, who rose and who came back, and say how.
  #
  # Acceptance criteria:
  # - projection=full answers the whole audit trail: every key and every
  #   value's text of the captured answer, byte for byte once both sides put
  #   an object's members in one order (the VM orders an atom-keyed map's
  #   members by when each atom was made, which neither answer fixes, and JSON
  #   gives the order no meaning).
  # - The rows: losers (the default list) with the unanswered listed, winners
  #   over what any depot holds today, rebounders, and a manual window's list
  #   without a crash benchmark.
  test "projection=full answers each list's audit trail as captured" do
    world = projection_world!()

    full = fn key, query ->
      api_conn() |> get(rankings(key), Map.put(query, :projection, "full")) |> response(200)
    end

    for {file, query} <- [
          {"losers_full.json", %{include_unanswered: true}},
          {"winners_held_full.json", %{list: "winners", universe: "held"}},
          {"rebounders_full.json", %{list: "rebounders"}}
        ] do
      assert canonical(full.(world.key, query)) == full_fixture(file, world), file
    end

    choose_crash_benchmark!(nil)

    assert canonical(full.(world.manual, %{})) ==
             full_fixture("manual_no_benchmark_full.json", world)
  end

  # User story (I45):
  # As the agent the operator runs,
  # I want a crash list's default answer to carry the ranking and leave the
  # audit trail behind projection=full,
  # so that a read of who fell costs me the figures, not every close
  # behind them.
  #
  # Acceptance criteria:
  # - The default answer's entries carry rank, security, held, return and
  #   vs_benchmark_pp (rebounders also back_on, days_back and not_yet), each
  #   as the full answer has it: no close block (start, end, low,
  #   start_close) and no benchmark_return, whose figure is
  #   reference.return, once.
  # - The crash benchmark is named once, as the top-level benchmark: the
  #   basis does not repeat it, and states the projection.
  # - Everything else is the full answer's.
  # - projection=slim and an empty projection read as the default.
  test "answers slim by default, the closes and the benchmark once" do
    %{key: key} = projection_world!()
    entry = ~w(held rank return security vs_benchmark_pp)
    rebound = ~w(back_on days_back not_yet) ++ entry

    for {row, query, keys, names} <- [
          {"losers", %{list: "losers"}, entry, ["Synthetic Faller", "Synthetic Riser"]},
          {"winners cut at one", %{list: "winners", limit: 1, include_unanswered: true}, entry,
           ["Synthetic Riser"]},
          {"rebounders", %{list: "rebounders"}, rebound, ["Synthetic Riser"]},
          {"held today", %{universe: "held"}, entry, ["Synthetic Riser"]}
        ] do
      slim = api_data(rankings(key), query)
      full = api_data(rankings(key), Map.put(query, :projection, "full"))

      assert {row, Enum.map(slim["entries"], & &1["security"]["name"])} == {row, names}
      assert {row, slim["entries"]} == {row, Enum.map(full["entries"], &Map.take(&1, keys))}

      {projection, basis} = Map.pop!(slim["computation_basis"], "projection")
      assert projection =~ "projection=full", row
      assert projection =~ "reference.return", row
      assert {row, basis} == {row, Map.delete(full["computation_basis"], "benchmark")}

      shared = &Map.drop(&1, ["entries", "computation_basis"])
      assert {row, shared.(slim)} == {row, shared.(full)}

      for same <- ["slim", ""] do
        assert api_data(rankings(key), Map.put(query, :projection, same)) == slim, row
      end
    end
  end

  # Acceptance criteria (ADR-0058 §9; the repo's limit contract, #771):
  # - A limit above 50 is capped and echoed; zero or text answers 422.
  # - An unknown list, universe, include_unanswered or projection value
  #   answers 422 naming it (projection's names slim and full, I45); an
  #   unknown parameter answers 422 naming it.
  # - A key that names no window, in either spelling or none, answers 404;
  #   a view that does not exist answers 404.
  test "refuses a bad parameter with 422 and an unknown window or view with 404" do
    %{key: key} = crash_world!()

    assert %{"limit" => 50} = api_data(rankings(key), %{limit: 500})

    for {query, field} <- [
          {"list=fallers", "list"},
          {"universe=holdings", "universe"},
          {"universe=view:01", "universe"},
          {"limit=0", "limit"},
          {"limit=ten", "limit"},
          {"include_unanswered=yes", "include_unanswered"},
          {"projection=compact", "projection"},
          {"projection=FULL", "projection"},
          {"lists=winners", "lists"}
        ] do
      assert {query, [{^field, [message]}]} =
               {query, Enum.to_list(api_errors(rankings(key) <> "?" <> query))}

      if field == "projection", do: assert(message == "is invalid: slim or full", query)
    end

    for unknown <- [
          rankings("d:1:2020-02-19"),
          rankings("m:999999"),
          rankings("m:01"),
          rankings("crash"),
          rankings(key <> "x"),
          rankings(key) <> "?universe=view:999999"
        ] do
      assert api_conn() |> get(unknown) |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}},
             unknown
    end
  end

  # User story (ADR-0058 §3, §4, §9; amendment F1):
  # As the agent the operator runs,
  # I want to name a detected window, draw, edit and delete a manual one,
  # and make a name that lost its window into a manual one with a trough I
  # give, each with my own token,
  # so that every write the screen offers is mine to make as well.
  #
  # Acceptance criteria:
  # - POST {"window": {name, start, trough}} answers 201 with the manual
  #   window (key m:<id>, kind manual, the creating token).
  # - PUT on a detected key with {"window": {name}} names it, 200; on a
  #   manual key edits its fields, 200.
  # - POST {"window": {from_name, trough}} makes an unmatched name a manual
  #   window from its stored start, 201, and the name is gone.
  # - DELETE on a detected key removes its name, on a manual key the
  #   window, 200 with what was deleted; again, 404.
  # - Every write is journaled under the request's token.
  test "names, draws, edits and deletes windows, journaled under the token" do
    %{key: key} = crash_world!()

    write = fn method, path, window, status ->
      method |> api_request(path, %{window: window}) |> json_response(status) |> Map.get("data")
    end

    delete = fn key, status ->
      :delete |> api_request(path(key), %{}) |> json_response(status)
    end

    assert %{
             "key" => "m:" <> _id = manual_key,
             "kind" => "manual",
             "name" => "Synthetic War Leg",
             "start" => "2020-03-02",
             "trough" => "2020-03-16",
             "author" => "agent"
           } =
             write.(
               :post,
               @crashes,
               %{name: "Synthetic War Leg", start: "2020-03-02", trough: "2020-03-16"},
               201
             )

    assert %{"name" => "Synthetic Late Leg", "trough" => "2020-03-18"} =
             write.(
               :put,
               path(manual_key),
               %{name: "Synthetic Late Leg", trough: "2020-03-18"},
               200
             )

    assert %{"key" => ^key, "kind" => "detected", "name" => "Synthetic Covid Fall"} =
             write.(:put, path(key), %{name: "Synthetic Covid Fall"}, 200)

    assert %{"data" => %{"key" => ^key, "deleted" => "name", "name" => "Synthetic Covid Fall"}} =
             delete.(key, 200)

    assert %{"data" => %{"key" => ^manual_key, "deleted" => "manual_window"}} =
             delete.(manual_key, 200)

    for gone <- [key, manual_key] do
      assert delete.(gone, 404) == %{"errors" => %{"detail" => "not found"}}, gone
    end

    # A name for another benchmark's window is unmatched; it becomes a
    # manual window from its stored start and the trough given.
    name!(key, "Synthetic Old Name")
    other = create_security!(name: "Synthetic Other Index", ticker: "SOI")
    put_quotes!(other, [{~D[2021-01-04], "10"}])
    choose_crash_benchmark!(other)

    assert %{"kind" => "manual", "name" => "Synthetic Old Name", "start" => "2020-02-19"} =
             write.(:post, @crashes, %{from_name: key, trough: "2020-03-23"}, 201)

    assert Crashes.list_windows().unmatched_names == []

    # Sorted by kind and operation; the owner's own name and settings are the
    # fixture's.
    assert [actor_type: :api_token_rw]
           |> Journal.list_entries()
           |> Enum.map(&{&1.resource_type, &1.operation})
           |> Enum.sort() == [
             {"crash_manual_window", :create},
             {"crash_manual_window", :create},
             {"crash_manual_window", :delete},
             {"crash_manual_window", :update},
             {"crash_window_name", :create},
             {"crash_window_name", :delete},
             {"crash_window_name", :delete}
           ]
  end

  # Acceptance criteria (ADR-0058 §4, §9; F1):
  # - A field the write does not take answers 422 naming it, inside the
  #   wrapper and beside it; a wrapper that is not an object 422 naming it.
  # - A manual window under §4's rules (manual_windows_test.exs has each): a
  #   trough before the start answers 422 naming the field.
  # - A detected key takes only a name: start answers 422 naming it.
  # - A PUT whose window names no field would change nothing: 422 naming name.
  # - from_name naming no stored name, or a name whose window the rule still
  #   detects, answers 422 naming from_name, one not spelled as a detected
  #   key 422 with the key's form; start beside it 422 naming it.
  # - PUT or DELETE on a key that names nothing answers 404.
  # - Nothing is written on a refusal.
  test "a refused write names its field and writes nothing" do
    %{key: key} = crash_world!()
    name!(key, "Synthetic Kept Name")
    manual_key = spring_window!()

    window = %{name: "Synthetic Leg", start: "2020-03-02", trough: "2020-03-16"}
    from_name = &%{window: %{from_name: &1, trough: "2020-03-23"}}
    form = "is invalid: a detected window's key, d:<benchmark_security_id>:<start>"

    for {row, method, path, body, field, message} <- [
          {"a field inside the window", :post, @crashes,
           %{window: Map.put(window, :kind, "detected")}, "kind",
           "is unknown: window takes only name, start, trough"},
          {"a field beside the window", :post, @crashes, %{window: window, name: "x"}, "name",
           "is unknown: this write takes its fields under window"},
          {"a window that is no object", :post, @crashes, %{window: "spring"}, "window",
           "must be an object"},
          {"a trough before the start", :post, @crashes,
           %{window: %{window | trough: "2020-03-01"}}, "trough", "must be after start"},
          {"a start beside from_name", :post, @crashes,
           put_in(from_name.(key), [:window, :start], "2020-02-19"), "start",
           "is unknown: window takes only from_name, name, trough"},
          {"a name whose window is still detected", :post, @crashes, from_name.(key), "from_name",
           "names a window the rule still detects"},
          {"a key without a stored name", :post, @crashes, from_name.("d:1:2020-02-19"),
           "from_name", "names no stored name"},
          {"from_name a number", :post, @crashes, from_name.(12), "from_name", form},
          {"from_name a word", :post, @crashes, from_name.("spring"), "from_name", form},
          {"from_name without an id", :post, @crashes, from_name.("d:x:2020-02-19"), "from_name",
           form},
          {"from_name a manual key", :post, @crashes, from_name.("m:4"), "from_name", form},
          {"from_name with a short date", :post, @crashes, from_name.("d:1:2020-2-19"),
           "from_name", form},
          {"a start for a detected window", :put, path(key),
           %{window: %{name: "x", start: "2020-02-18"}}, "start",
           "is unknown: window takes only name"},
          {"a field a manual window does not take", :put, path(manual_key),
           %{window: %{name: "x", id: 1}}, "id",
           "is unknown: window takes only name, start, trough"},
          {"no field for a detected window", :put, path(key), %{window: %{}}, "name",
           "is missing"},
          {"no field for a manual window", :put, path(manual_key), %{window: %{}}, "name",
           "is missing"}
        ] do
      errors = method |> api_request(path, body) |> json_response(422) |> Map.fetch!("errors")
      assert {row, Map.keys(errors)} == {row, [field]}
      assert [answer] = errors[field]
      assert answer =~ message, row
    end

    for {method, body} <- [{:put, %{window: %{name: "x"}}}, {:delete, %{}}],
        unknown <- [
          "d:1:2020-02-19",
          "m:999999",
          "crash",
          # One past the largest id the database holds.
          "d:9223372036854775808:2020-02-19",
          "m:9223372036854775808"
        ] do
      assert method |> api_request(path(unknown), body) |> json_response(404) ==
               %{"errors" => %{"detail" => "not found"}},
             "#{method} #{unknown}"
    end

    assert %{detected: [%{name: "Synthetic Kept Name"}], manual: [%{key: ^manual_key}]} =
             Crashes.list_windows()

    assert Journal.list_entries(actor_type: :api_token_rw) == []
  end

  test "every crash route requires the token", %{conn: conn} do
    for {verb, route} <- [
          {:get, "/api/v1/crashes"},
          {:get, "/api/v1/crashes/m:1/rankings"},
          {:post, "/api/v1/crashes"},
          {:put, "/api/v1/crashes/m:1"},
          {:delete, "/api/v1/crashes/m:1"}
        ] do
      conn =
        conn
        |> put_req_header("accept", "application/json")
        |> dispatch(@endpoint, verb, route, %{})

      assert conn.status == 401, "#{verb} #{route}"
    end
  end
end
