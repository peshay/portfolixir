defmodule PortfolixirWeb.Api.V1.QuoteControllerTest do
  # The routes over one security's quotes. An unknown or merged-away security
  # stands in `PortfolixirWeb.Api.V1.MergedAwayReadsTest`, what a sync answers
  # in `PortfolixirWeb.ApiV1Test`.
  use PortfolixirWeb.ConnCase, async: true

  import Ecto.Query, only: [from: 2]
  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 4, put_quotes!: 2, split!: 3]

  import PortfolixirWeb.ConnCase,
    only: [
      api_conn: 0,
      api_data: 1,
      api_data: 2,
      api_errors: 2,
      api_request: 2,
      api_request: 3
    ]

  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Journal
  alias Portfolixir.Repo

  defmodule WaitingAdapter do
    @moduledoc false
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :waiting

    @impl true
    def fetch(_security, opts) do
      send(Keyword.fetch!(opts, :test_pid), {:fetching, self()})
      receive do: (:release -> {:ok, []})
    end
  end

  setup do
    security = create_security!(name: "Lakeside Grid Utilities AG", ticker: nil)
    %{security: security, path: "/api/v1/securities/#{security.id}/quotes"}
  end

  defp stored(security) do
    from(q in Quote, where: q.security_id == ^security.id, order_by: q.date)
    |> Repo.all()
    |> Enum.map(&{Date.to_iso8601(&1.date), digits(&1.close), &1.source})
  end

  defp journaled(security),
    do: Journal.list_entries(resource_type: "security_quotes", resource_id: "#{security.id}")

  # User story (#891, F20 and G27 under decision T-9):
  # As the operator whose valuations stand on stored closes,
  # I want a quote an agent writes over the API stored as manual whatever
  # source it names, and the dates it overwrote named in the answer,
  # so that no token holder can pass its own close off as provider data.
  #
  # Acceptance criteria:
  # - A row naming auto, coingecko or portfolio_performance is stored manual,
  #   a close finer than its column rounded half up.
  # - The answer carries upserted and replaced (ISO dates of the stored rows
  #   the write changed); a new date is not replaced.
  # - The write leaves one journal entry for the security's quotes.
  test "a quote written over the API is stored as manual and names what it replaced",
       %{security: security, path: path} do
    put_quote!(security, ~D[2026-02-02], "20", "portfolio_performance")

    answer =
      api_request(:put, path, %{
        "quotes" => [
          %{"date" => "2026-02-02", "close" => "21.00", "source" => "auto"},
          %{"date" => "2026-02-03", "close" => "21.50", "source" => "coingecko"},
          %{"date" => "2026-02-04", "close" => "21.7500005", "source" => "portfolio_performance"}
        ]
      })

    assert json_response(answer, 200)["data"] ==
             %{"upserted" => 3, "replaced" => ["2026-02-02"]}

    assert stored(security) == [
             {"2026-02-02", "21", "manual"},
             {"2026-02-03", "21.5", "manual"},
             {"2026-02-04", "21.750001", "manual"}
           ]

    assert [%{actor_type: :api_token_rw}] = journaled(security)
  end

  # User story (#889, F13, G16, G17):
  # As the operator's agent writing a quote history,
  # I want a batch with one row that cannot be stored refused as a whole, with
  # the reason,
  # so that I fix the batch instead of meeting a server error or a zero price.
  test "a batch with a row that cannot be stored is refused whole, on its field",
       %{security: security, path: path} do
    good = %{"date" => "2026-01-05", "close" => "11"}
    row = fn close -> %{"date" => "2026-01-02", "close" => close} end

    for {name, quotes, field, message} <- [
          {"one date twice", [row.("10"), good, row.("12")], "date", "2026-01-02"},
          {"a row that is a text", [good, "2026-01-02"], "quotes", "object"},
          {"a row that is a number", [good, 10], "quotes", "object"},
          {"a row that is null", [good, nil], "quotes", "object"},
          {"a row that is a list", [good, ["2026-01-02", "10"]], "quotes", "object"},
          {"no list", good, "quotes", "must be a list"},
          {"past its column", [good, row.("100000000000000")], "close",
           "must have at most 14 digits before the decimal point"},
          {"zero at its column", [good, row.("0.0000004")], "close", "must be greater than 0"}
        ] do
      answer = api_request(:put, path, %{"quotes" => quotes})

      assert {name, answer.status} == {name, 422}
      assert [text] = json_response(answer, 422)["errors"][field], name
      assert text =~ message, "#{name}: #{text}"
      assert {name, stored(security)} == {name, []}
    end
  end

  # User story (#891, T-9):
  # As the operator's agent that pinned closes by hand,
  # I want to release the manual rows of a date range,
  # so that the next quote sync stores the provider's closes for those dates.
  #
  # Acceptance criteria:
  # - POST quotes/release with from and to removes the manual rows in the
  #   range, journaled, and answers the released dates; provider rows stay.
  # - A missing, malformed or reversed range answers 422 naming the field and
  #   removes nothing.
  test "a release removes the manual rows of a range and names them",
       %{security: security, path: path} do
    put_quote!(security, ~D[2026-02-05], "20", "auto")

    api_request(:put, path, %{
      "quotes" => [
        %{"date" => "2026-02-02", "close" => "21.00"},
        %{"date" => "2026-02-03", "close" => "21.50"},
        %{"date" => "2026-03-02", "close" => "22.00"}
      ]
    })

    for {params, field, message} <- [
          {%{"to" => "2026-02-28"}, "from", "can't be blank"},
          {%{"from" => "2026-02-01"}, "to", "can't be blank"},
          {%{"from" => "2026-02-30", "to" => "2026-02-28"}, "from", "is invalid"},
          {%{"from" => "2026-02-01", "to" => "3000-01-01"}, "to", "is invalid"},
          {%{"from" => "2026-02-28", "to" => "2026-02-01"}, "to", "must be on or after from"}
        ] do
      answer = api_request(:post, path <> "/release", params)

      assert {params, json_response(answer, 422)} ==
               {params, %{"errors" => %{field => [message]}}}
    end

    assert length(stored(security)) == 4

    range = %{"from" => "2026-02-01", "to" => "2026-02-28"}

    assert json_response(api_request(:post, path <> "/release", range), 200)["data"] == %{
             "security_id" => security.id,
             "from" => "2026-02-01",
             "to" => "2026-02-28",
             "released" => ["2026-02-02", "2026-02-03"]
           }

    assert stored(security) == [{"2026-02-05", "20", "auto"}, {"2026-03-02", "22", "manual"}]

    assert [%{operation: :delete, actor_type: :api_token_rw}, %{operation: :upsert}] =
             journaled(security)
  end

  # User story (Sprint 17 V2, T-9):
  # As the agent asked to release a security's pinned closes,
  # I want to read which of its stored quotes are manual over the whole
  # history, in which stretches, how many lie in the range I would release and
  # whether the quote sync can refill a released day,
  # so that I release the range the operator means and can say what follows.
  #
  # Acceptance criteria:
  # - Without a range the answer carries none; data echoes the stretches'
  #   limit beside truncated, meta the limit alone (#1254).
  # - from and/or to add range {from, to, count}, both inclusive, an absent
  #   bound open.
  # - to before from answers 422 on to, an invalid date 422 naming it, as the
  #   release does.
  # - limit keeps the newest stretches; 0 answers 422.
  test "the manual quotes are summed over the history and counted over a range",
       %{security: security, path: path} do
    for date <- [~D[2026-06-29], ~D[2026-07-06]],
        do: put_quote!(security, date, "100", "portfolio_performance")

    put_quotes!(security, [
      {~D[2026-06-30], "104.00"},
      {~D[2026-07-01], "104.10"},
      {~D[2026-09-14], "105.95"},
      {~D[2026-09-15], "106.10"}
    ])

    path = path <> "/manual"
    newest = %{"from" => "2026-09-14", "to" => "2026-09-15", "count" => 2}

    summary = %{
      "security_id" => security.id,
      "count" => 4,
      "first" => "2026-06-30",
      "last" => "2026-09-15",
      "stored_count" => 6,
      "stretch_count" => 2,
      "stretches" => [%{"from" => "2026-06-30", "to" => "2026-07-01", "count" => 2}, newest],
      "limit" => 100,
      "truncated" => false,
      "sync_adapter" => false
    }

    assert api_conn() |> get(path) |> json_response(200) ==
             %{"data" => summary, "meta" => %{"limit" => 100}}

    assert api_conn() |> get(path, limit: 1) |> json_response(200) == %{
             "data" => %{summary | "stretches" => [newest], "limit" => 1, "truncated" => true},
             "meta" => %{"limit" => 1}
           }

    for {from, to, count} <- [
          {"2026-06-30", "2026-07-06", 2},
          {"2026-07-01", "2026-09-14", 2},
          {"2026-09-01", nil, 2},
          {nil, "2026-09-14", 3}
        ] do
      params = for {key, day} <- [from: from, to: to], day, do: {key, day}
      range = %{"from" => from, "to" => to, "count" => count}
      assert api_data(path, params) == Map.put(summary, "range", range)
    end

    for {params, errors} <- [
          {[from: "2026-09-01", to: "2026-06-30"], %{"to" => ["must be on or after from"]}},
          {[from: "2026-13-01"], %{"from" => ["is invalid"]}},
          {[limit: 0], %{"limit" => ["is invalid"]}}
        ] do
      assert {params, api_errors(path, params)} == {params, errors}
    end
  end

  # User story (ADR-0028 §2, FR-13, #590):
  # As an API or MCP client reading quotes after a split was booked,
  # I want each row to carry the stored close, the split-adjusted close and
  # the row's basis,
  # so that I can draw one series without deriving factors, while the stored
  # values stay as they are.
  test "the quotes read serves the stored close beside the split-adjusted one",
       %{security: security, path: path} do
    buy!(base_world(), security, quantity: "10", price: "100", date: ~D[2026-01-05])
    put_quotes!(security, [{~D[2026-01-31], "110"}, {~D[2026-02-05], "12"}])
    split!(security, ~D[2026-02-02], {10, 1})

    fields = ~w(date close adjusted_close basis adjusted)

    assert Enum.map(api_data(path), &Map.take(&1, fields)) == [
             %{
               "date" => "2026-01-31",
               "close" => "110",
               "adjusted_close" => "11",
               "basis" => "raw",
               "adjusted" => true
             },
             %{
               "date" => "2026-02-05",
               "close" => "12",
               "adjusted_close" => "12",
               "basis" => "raw",
               "adjusted" => false
             }
           ]
  end

  # User story (#888, G04):
  # As the operator or the agent asking for one security's quotes,
  # I want a second sync of the same security answered as "already running"
  # while the first runs, and the next one to run once it has ended,
  # so that repeated clicks or calls do not stack provider requests.
  test "a second sync of the same security answers 409 while one runs", %{security: security} do
    coin = %{security | provider: "coingecko"}
    options = [adapter_for: %{"coingecko" => WaitingAdapter}, test_pid: self()]
    first = Task.async(fn -> QuoteSync.sync_security(coin, options) end)
    assert_receive {:fetching, adapter}, 2_000

    route = "/api/v1/securities/#{security.id}/sync_quotes"

    assert json_response(api_request(:post, route), 409) ==
             %{"errors" => %{"detail" => "a quote sync for this security is already running"}}

    send(adapter, :release)
    assert %{status: :ok} = Task.await(first)
    assert %{"data" => %{"status" => _}} = json_response(api_request(:post, route), 200)
  end
end
