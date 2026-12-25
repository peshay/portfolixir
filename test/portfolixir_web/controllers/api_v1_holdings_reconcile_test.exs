defmodule PortfolixirWeb.ApiV1HoldingsReconcileTest do
  # An external position list compared with the ledger over the API,
  # POST /api/v1/holdings/reconcile (ADR-0029 §6, FR-35): what the answer
  # serves, what it refuses, its scope, and that it stores nothing. The ladder
  # a row is matched by is held by
  # test/portfolixir/portfolios/reconcile_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, base_world: 0, buy!: 3, create_security!: 1, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Repo

  @guidance "resolve a difference by booking the missing transaction of the correct kind; " <>
              "balance snapshots and unpriced deliveries are last resorts that distort cost basis"

  @path "/api/v1/holdings/reconcile"

  defp reconcile(body),
    do: :post |> api_request(@path, body) |> json_response(200) |> Map.fetch!("data")

  # `quantity` shares of a security held in `world`; `attrs` are its identifiers.
  defp held!(world, name, quantity, attrs \\ %{}) do
    attrs = Map.merge(%{name: name, currency_code: "EUR", asset_class: "equity"}, attrs)
    {:ok, security} = Catalog.create_security(Actor.owner_ui(), attrs)
    buy!(world, security, quantity: quantity, price: "100")
    security
  end

  defp identity(security) do
    %{
      "id" => security.id,
      "name" => security.name,
      "ticker_symbol" => security.ticker_symbol,
      "isin" => security.isin,
      "wkn" => security.wkn,
      "currency_code" => security.currency_code
    }
  end

  # User story (ADR-0029 §6, FR-35; #609):
  # As the operating LLM agent holding a broker's position list,
  # I want it matched against the ledger with the exact difference of each
  # position, and the rows and positions that match nothing named,
  # so that a discrepancy is an exact, bookable fact instead of arithmetic done
  # in my head.
  #
  # Acceptance criteria:
  # - Quantities and differences are decimal strings; matched rows keep the
  #   order I sent them in, and each names its row.
  # - A match by name and currency says so and that the security is to be
  #   confirmed before anything is booked; a row that names a security_id is
  #   that security whatever its identifier says.
  # - An identifier of two securities is answered with both; one that needs a
  #   currency, and a holding the list does not have, are named.
  # - A security is its identity alone, no filler field.
  # - The answer states its scope, its day, its rule and how to resolve a
  #   difference.
  test "a list is answered by what matched, what did not and what it misses" do
    world = base_world()
    # The rows name the first three in the reverse order of their ids.
    pinned = held!(world, "Pinned AG", "3")
    named = held!(world, "Named AG", "10")
    identified = held!(world, "Identified AG", "10", %{isin: "DEEXMPL70014", wkn: "IDENT7"})
    alpha = held!(world, "Alpha AG", "1", %{wkn: "AMBIG1"})
    beta = held!(world, "Beta AG", "1", %{ticker_symbol: "AMBIG1"})
    absent = held!(world, "Absent AG", "6.5", %{isin: "USEXMPL70059"})

    data =
      reconcile(%{
        "rows" => [
          %{"identifier" => "DEEXMPL70014", "quantity" => "12.5"},
          %{"identifier" => "Named AG", "quantity" => "9.5", "currency" => "EUR"},
          %{
            "identifier" => "what the broker calls it",
            "quantity" => "3",
            "security_id" => pinned.id
          },
          %{"identifier" => "AMBIG1", "quantity" => "2", "currency" => "EUR"},
          %{"identifier" => "unknown thing", "quantity" => "1"}
        ]
      })

    match = fn security, via, caveat, row, identifier, {ledger, external, delta} ->
      %{
        "security" => identity(security),
        "matched_via" => via,
        "weak_match" => caveat != nil,
        "caveat" => caveat,
        "ledger_quantity" => ledger,
        "external_quantity" => external,
        "delta" => delta,
        "aggregated" => false,
        "rows" => [
          %{
            "index" => row,
            "identifier" => identifier,
            "quantity" => external,
            "matched_via" => via
          }
        ]
      }
    end

    confirm = "confirm the security before booking"

    assert data["matched"] == [
             match.(identified, "isin", nil, 0, "DEEXMPL70014", {"10", "12.5", "2.5"}),
             match.(named, "name", confirm, 1, "Named AG", {"10", "9.5", "-0.5"}),
             match.(pinned, "pinned", nil, 2, "what the broker calls it", {"3", "3", "0"})
           ]

    assert [%{"candidates" => candidates} = ambiguous] = data["ambiguous"]
    assert Enum.sort_by(candidates, & &1["id"]) == [identity(alpha), identity(beta)]

    assert Map.delete(ambiguous, "candidates") ==
             %{"identifier" => "AMBIG1", "quantity" => "2", "currency" => "EUR", "row_index" => 3}

    assert data["unmatched"] == [
             %{
               "identifier" => "unknown thing",
               "quantity" => "1",
               "currency" => nil,
               "row_index" => 4,
               "reason" => "currency_required"
             }
           ]

    missing = Map.new(data["missing_from_list"], &{&1["security"], &1["ledger_quantity"]})
    assert missing[identity(absent)] == "6.5"

    assert data["guidance"] == @guidance
    assert {note, basis} = Map.pop!(data["basis"], "note")
    assert note =~ "delta = external_quantity - ledger_quantity"

    assert basis == %{
             "as_of" => Date.to_iso8601(Date.utc_today()),
             "scope" => "instance",
             "portfolio_id" => nil,
             "view_id" => nil
           }
  end

  # User story (ADR-0029 §6):
  # As the operating agent sending a list it parsed,
  # I want a row this read cannot take refused, named by its number,
  # so that a bad list is an error I can act on, never a position misread, and
  # an oversized one costs the server nothing.
  #
  # Acceptance criteria:
  # - A quantity is a dot-decimal string: a comma, a thousands separator, an
  #   exponent and none at all are refused, not reinterpreted.
  # - An identifier is a non-empty string, a currency a string, a security_id a
  #   positive integer, a row an object and the rows a list of at least one.
  # - More than 10,000 rows are refused with the limit.
  test "a list with a row it cannot read is refused, the row named" do
    good = %{"identifier" => "DEEXMPL70014", "quantity" => "1"}
    canonical = "quantity must be a canonical dot-decimal string"
    blank = "identifier must be a non-empty string"
    pin = "security_id must be a positive integer"
    list = "rows must be a non-empty list of {identifier, quantity} objects"

    rows = [
      {[%{good | "quantity" => "12,5"}], "row 1: " <> canonical},
      {[good, %{good | "quantity" => "1,000.5"}], "row 2: " <> canonical},
      {[%{good | "quantity" => "1e3"}], "row 1: " <> canonical},
      {[Map.delete(good, "quantity")], "row 1: " <> canonical},
      {[%{good | "identifier" => "   "}], "row 1: " <> blank},
      {[%{good | "identifier" => 123}], "row 1: " <> blank},
      {[Map.put(good, "currency", 5)], "row 1: currency must be a string"},
      {[Map.put(good, "security_id", "abc")], "row 1: " <> pin},
      {[Map.put(good, "security_id", -3)], "row 1: " <> pin},
      {["not an object"], "row 1: must be a {identifier, quantity} object"},
      {[], list},
      {nil, list},
      {List.duplicate(good, 10_001), "too many rows: at most 10000 rows are accepted per request"}
    ]

    for {sent, message} <- rows do
      answer = :post |> api_request(@path, %{"rows" => sent}) |> json_response(422)
      assert [shown] = answer["errors"]["rows"], message
      assert String.starts_with?(shown, message), "#{message}: #{shown}"
    end
  end

  # User story (ADR-0029 §6, FR-13):
  # As the operating agent reconciling one depot's list,
  # I want the comparison bounded by a portfolio or a view, and the answer to
  # say which,
  # so that positions held elsewhere do not bleed into the differences, and a
  # scope the server cannot read is an error, never the whole instance.
  #
  # Acceptance criteria:
  # - Of 10, 5 and 2 shares in three depots, a portfolio counts its own two, a
  #   view the one it holds, and no scope, a blank view included, all of them.
  # - An id sent as text is taken; one that is none is a 422, an unknown one a
  #   404, both scopes at once a 422.
  test "a portfolio or a view bounds the comparison, and the answer says which" do
    world = base_world()
    other = base_world()

    second =
      Map.merge(world, add_depot(world.portfolio, depot_name: "Second", cash_name: "Second Cash"))

    security = create_security!(name: "Everywhere AG", isin: "DEEXMPL70022")

    for {held_in, shares} <- [{world, "10"}, {second, "5"}, {other, "2"}],
        do: buy!(held_in, security, quantity: shares, price: "100")

    view = view_over!([second.depot], [])
    portfolio = world.portfolio.id
    rows = [%{"identifier" => "DEEXMPL70022", "quantity" => "10"}]

    for {sent, {scope, portfolio_id, view_id}, held, delta} <- [
          {%{}, {"instance", nil, nil}, "17", "-7"},
          {%{"view" => ""}, {"instance", nil, nil}, "17", "-7"},
          {%{"portfolio_id" => portfolio}, {"portfolio", portfolio, nil}, "15", "-5"},
          {%{"portfolio_id" => "#{portfolio}"}, {"portfolio", portfolio, nil}, "15", "-5"},
          {%{"view" => view.id}, {"view", nil, view.id}, "5", "5"}
        ] do
      data = reconcile(Map.put(sent, "rows", rows))
      basis = data["basis"]

      assert {sent, {basis["scope"], basis["portfolio_id"], basis["view_id"]}} ==
               {sent, {scope, portfolio_id, view_id}}

      assert [matched] = data["matched"], inspect(sent)
      assert {sent, matched["ledger_quantity"], matched["delta"]} == {sent, held, delta}
    end

    not_found = %{"detail" => "not found"}

    for {sent, status, errors} <- [
          {%{"portfolio_id" => portfolio, "view" => view.id}, 422,
           %{"scope" => ["pass either portfolio_id or view, not both"]}},
          {%{"portfolio_id" => "abc"}, 422, %{"portfolio_id" => ["is invalid"]}},
          {%{"portfolio_id" => 1.5}, 422, %{"portfolio_id" => ["is invalid"]}},
          {%{"view" => "abc"}, 422, %{"view" => ["is invalid"]}},
          {%{"portfolio_id" => portfolio + 1_000_000}, 404, not_found},
          {%{"view" => view.id + 1_000_000}, 404, not_found}
        ] do
      answer = api_request(:post, @path, Map.put(sent, "rows", rows))
      assert {sent, json_response(answer, status)} == {sent, %{"errors" => errors}}
    end
  end

  # User story (NFR-4):
  # As the owner of the instance,
  # I want the comparison to store nothing,
  # so that a broker's list is compared and forgotten.
  #
  # Acceptance criteria:
  # - No security, booking or journal entry is created, not for a name nobody
  #   holds either.
  test "a comparison stores nothing" do
    held!(base_world(), "Held AG", "10", %{isin: "DEEXMPL70030"})

    count = fn ->
      for schema <- [
            Portfolixir.Catalog.Security,
            Portfolixir.Ledger.Transaction,
            Portfolixir.Journal.Entry
          ],
          do: Repo.aggregate(schema, :count)
    end

    before = count.()

    reconcile(%{
      "rows" => [
        %{"identifier" => "DEEXMPL70030", "quantity" => "999"},
        %{"identifier" => "Never Seen Before AG", "quantity" => "1", "currency" => "EUR"}
      ]
    })

    assert count.() == before
  end
end
