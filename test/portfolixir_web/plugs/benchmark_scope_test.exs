defmodule PortfolixirWeb.BenchmarkScopeTest do
  # `PortfolixirWeb.BenchmarkScope` alone: which benchmarks a request's address
  # and its remembered ones leave for the page and for the next request. Which
  # requests may change the choice at all is preference_persistence_test.exs;
  # which of them name a benchmark is decided where they are used
  # (dashboard/widgets/performance_section_test.exs).
  use ExUnit.Case, async: true

  import PortfolixirWeb.PreferenceCookieHelpers, only: [put_preference_cookie: 3, remembered: 2]

  alias PortfolixirWeb.BenchmarkScope

  # User story (#572, ADR-0046 §4; E25 S4, F06):
  # As a local portfolio maintainer comparing against at most two benchmarks,
  # I want the choice kept from page to page, each benchmark in one short and
  # exact spelling,
  # so that every page compares against what I picked, and never against a
  # rate the comparison cannot hold.
  #
  # Acceptance criteria:
  # - The first two that are well-formed are kept, the rate last, in the
  #   session and in the cookie. The field's percentage is kept as the
  #   fraction the comparison reads.
  # - A rate up to the bounds and at the finest scale the comparison holds is
  #   kept; one outside or finer is none.
  # - A choice that names none clears what was remembered.
  test "a choice keeps the first two well-formed benchmarks, in one spelling each" do
    table = [
      # {query, benchmarks kept}
      {"benchmark[]=security:7&benchmark_rate=2.5", ["security:7", "rate:0.025"]},
      {"benchmark[]=security:7&benchmark[]=bogus&benchmark[]=security:9&benchmark_rate=2.5",
       ["security:7", "security:9"]},
      {"benchmark=security:7", ["security:7"]},
      {"benchmark[]=security:7&benchmark[]=security:07", ["security:7"]},
      {"benchmark[]=rate:0.020&benchmark_rate=2.0", ["rate:0.02"]},
      {"benchmark[]=security:9223372036854775807", ["security:9223372036854775807"]},
      {"benchmark[]=security:9223372036854775808", []},
      {"benchmark[]=security:0", []},
      {"benchmark_rate=1000", ["rate:10"]},
      {"benchmark_rate=1000.0001", []},
      {"benchmark_rate=-99.9999", ["rate:-0.999999"]},
      {"benchmark_rate=-99.99999999999999999999", []},
      {"benchmark[]=rate:-0.9999999999999999999999", []},
      {"benchmark[]=rate:1e309", []},
      {"benchmark[]=rate:0.123456789012345", ["rate:0.123456789012345"]},
      {"benchmark[]=rate:0.02000000000000000001", []},
      {"benchmark_rate=2.0000000000000000001", []},
      {"benchmark[]=rate:1e-400", []},
      # Below Decimal's smallest exponent, which its normalize rounds to 0
      # (#1356).
      {"benchmark[]=rate:1E-6144", []},
      {"benchmark_rate=NaN", []},
      {"benchmark_rate=abc", []},
      {"benchmark[]=", []}
    ]

    for {query, kept} <- table do
      cookie = if kept == [], do: :deleted, else: Enum.join(kept, ",")
      assert {query, stored(query, "security:42")} == {query, {kept, cookie}}
    end
  end

  # User story (#572, ADR-0046 §4; E25 S4, F06):
  # As a local portfolio maintainer coming back to Wealth,
  # I want the benchmarks I chose last still chosen, and one remembered before
  # it was refused forgotten,
  # so that I choose them once.
  #
  # Acceptance criteria:
  # - Without a choice on the address the session takes the cookie's, whatever
  #   it held before.
  # - A remembered one that is none any more is dropped, and the cookie
  #   written without it; else the cookie stays as it is.
  test "without a choice the remembered benchmarks return, cleaned" do
    table = [
      # {cookie sent, benchmarks in the session, cookie written}
      {nil, [], nil},
      {"rate:0.02,security:3", ["rate:0.02", "security:3"], nil},
      {"rate:0.02,security:3,bogus", ["rate:0.02", "security:3"], "rate:0.02,security:3"},
      {"rate:1e-400,security:3", ["security:3"], "security:3"},
      {"bogus", [], :deleted}
    ]

    for {cookie, session, written} <- table,
        do: assert({cookie, stored("", cookie)} == {cookie, {session, written}})
  end

  # User story (the closing act of Sprint 29, #1416):
  # As the operator applying the picker again,
  # I want the benchmarks I had chosen kept in their order, and one ticked anew
  # after them,
  # so that the lines do not swap their colours.
  #
  # Acceptance criteria:
  # - The boxes come in the picker's order; the order sent along names the ones
  #   chosen before, first to last, and says nothing about one no longer
  #   ticked.
  test "the benchmarks chosen before keep their order, one ticked anew comes after" do
    table = [
      # {boxes ticked, order sent along, benchmarks kept}
      {[9, 7], "security:7,security:9", ["security:7", "security:9"]},
      {[9, 7], "security:7", ["security:7", "security:9"]},
      {[9, 7], "", ["security:9", "security:7"]},
      {[9], "security:7,security:9", ["security:9"]},
      {[9, 7, 5], "security:5", ["security:5", "security:9"]}
    ]

    for {ticked, order, kept} <- table do
      boxes = Enum.map(ticked, &{"benchmark[]", "security:#{&1}"})
      query = URI.encode_query([{"benchmark[]", ""}, {"benchmark_order", order} | boxes])

      assert {ticked, order, elem(stored(query, nil), 0)} == {ticked, order, kept}
    end
  end

  # What a request of the instance's own page leaves in the session, which
  # still holds a choice from before, and in the cookie.
  defp stored(query, cookie) do
    conn =
      :get
      |> Plug.Test.conn("/?" <> query)
      |> Map.put(:secret_key_base, PortfolixirWeb.Endpoint.config(:secret_key_base))
      |> Plug.Conn.put_req_header("sec-fetch-site", "same-origin")

    conn =
      if cookie, do: put_preference_cookie(conn, "portfolixir_benchmarks", cookie), else: conn

    conn =
      conn
      |> Plug.Test.init_test_session(%{"active_benchmarks" => ["security:99"]})
      |> BenchmarkScope.call(BenchmarkScope.init([]))

    {Plug.Conn.get_session(conn, "active_benchmarks"), remembered(conn, "portfolixir_benchmarks")}
  end
end
