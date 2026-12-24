defmodule Portfolixir.Catalog.SecuritySearchTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog
  import Portfolixir.StubPlug, only: [send_json: 2]

  alias Portfolixir.Catalog.SecuritySearch
  alias Portfolixir.Catalog.SecuritySearch.{PortfolioPerformance, SearchResult}
  alias PortfolixirWeb.Api.V1.JSON

  test "returns empty list for blank queries without invoking providers" do
    assert {:ok, []} = SecuritySearch.search("")
    assert {:ok, []} = SecuritySearch.search("   ")
    assert {:ok, []} = SecuritySearch.search(nil)
  end

  test "returns canned Fake results for known queries" do
    {:ok, [hit]} = SecuritySearch.search("arbolia")
    assert %SearchResult{provider: :portfolio_performance, isin: "USEXMPL10014"} = hit
  end

  test "merges results from multiple providers and dedupes by provider+online_id" do
    first = %SearchResult{
      provider: :portfolio_performance,
      online_id: "x",
      name: "First"
    }

    second = %SearchResult{
      provider: :portfolio_performance,
      online_id: "x",
      name: "Duplicate"
    }

    third = %SearchResult{provider: :coingecko, online_id: "y", name: "Third"}

    provider_a = make_stub_module([first])
    provider_b = make_stub_module([second, third])

    {:ok, results} =
      SecuritySearch.search("anything", providers: [provider_a, provider_b])

    online_ids = Enum.map(results, & &1.online_id)
    assert "x" in online_ids
    assert "y" in online_ids
    assert length(results) == 2
  end

  test "isolates a crashing provider" do
    crashing = make_crash_module()
    healthy = make_stub_module([%SearchResult{provider: :coingecko, online_id: "ok", name: "Ok"}])

    {{:ok, results}, log} =
      with_log(fn ->
        # #1268: the stream kills a provider task at timeout_ms + 500, and
        # the crashing task logs its warning only after it has raised and
        # been rescued. At 500 (a 1 s kill) a loaded machine can kill it
        # before it logs, so the capture sees nothing; the budget is a cap,
        # not a delay, so a generous one costs a passing run nothing. The
        # capture's other loss (a stale :logger handler list) is fixed by
        # LogNoiseTest running not async (#1345).
        SecuritySearch.search("anything",
          providers: [crashing, healthy],
          timeout_ms: 10_000
        )
      end)

    assert [%SearchResult{online_id: "ok"}] = results
    assert log =~ "security search provider #{inspect(crashing)} failed"
  end

  # User story (E25 S3, F29, #888):
  # As an operator who creates securities from a public search API I do not
  # control,
  # I want every field of a search answer checked for its type and bounded in
  # size, and the raw answer never echoed,
  # so that a hostile or broken answer can neither bloat my catalog and my
  # agent's responses nor carry arbitrary structures into them.
  #
  # Acceptance criteria:
  # - A text field of the wrong type or over its bound is absent from the
  #   result; a result whose name is unusable is dropped.
  # - Markets keep only type-matched, bounded fields; properties keep only
  #   bounded scalars whose key and text meet the text rule (no control
  #   character, which the database refuses in a stored attribute).
  # - The raw echo carries only the allow-listed keys, as bounded scalars, and
  #   neither the serialized result nor the attributes it would write hold
  #   anything else.
  test "a hostile Portfolio Performance answer leaves the search bounded" do
    body = [
      %{
        "description" => "Synthetic Corp",
        "isin" => %{"not" => "a string"},
        "wkn" => String.duplicate("W", 5000),
        "type" => "Common Stock",
        "unlisted_blob" => String.duplicate("s", 100_000),
        "markets" => [
          %{
            "symbol" => "SYN",
            "currency" => "EUR",
            "exchange" => "XETR",
            "exchangeName" => String.duplicate("E", 5000),
            "url" => %{"not" => "a url"},
            "properties" => %{
              "nested" => %{"a" => 1},
              "ok" => "fine",
              "big" => String.duplicate("b", 5000),
              "nul_value" => "a\u0000b",
              "nul\u0000key" => "x",
              "control" => "a\u0007b"
            }
          },
          %{"symbol" => ["not", "a", "symbol"], "currency" => "EUR"}
        ]
      },
      %{"description" => String.duplicate("N", 10_000), "type" => "ETF"},
      %{"description" => ["not", "a", "name"]}
    ]

    assert {:ok, [%{markets: [market]} = result]} =
             SecuritySearch.search("synthetic",
               providers: [PortfolioPerformance],
               req: [plug: &send_json(&1, body)]
             )

    assert {result.name, result.isin, result.wkn} == {"Synthetic Corp", nil, nil}
    assert result.raw == %{"type" => "Common Stock"}

    assert {market.symbol, market.exchange_name, market.url} == {"SYN", nil, nil}
    assert market.properties == %{"ok" => "fine"}

    encoded = result |> JSON.search_result() |> Jason.encode!()
    refute encoded =~ "unlisted_blob"
    assert byte_size(encoded) < 2_000

    assert SearchResult.to_security_attrs(result, market).attributes ==
             %{"type" => "Common Stock", "ok" => "fine"}
  end

  # ---- helpers ------------------------------------------------------------

  defp make_stub_module(results) do
    name = String.to_atom("Stub#{System.unique_integer([:positive])}")

    Module.create(
      name,
      quote do
        @behaviour Portfolixir.Catalog.SecuritySearch.Provider

        @impl true
        def id, do: :stub

        @impl true
        def search(_query, _opts), do: {:ok, unquote(Macro.escape(results))}
      end,
      Macro.Env.location(__ENV__)
    )

    name
  end

  defp make_crash_module do
    name = String.to_atom("Crashy#{System.unique_integer([:positive])}")

    Module.create(
      name,
      quote do
        @behaviour Portfolixir.Catalog.SecuritySearch.Provider

        @impl true
        def id, do: :crashy

        @impl true
        def search(_query, _opts), do: raise("boom")
      end,
      Macro.Env.location(__ENV__)
    )

    name
  end
end
