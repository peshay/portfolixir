defmodule PortfolixirWeb.ApiV1SplitsTest do
  # The split flow over the API (ADR-0028 §1): previewed, booked in every
  # portfolio that holds the security, read among the bookings, and deleted as
  # the one fact it is (#912). What a split does, and what it is refused for, is
  # the ledger's (splits_test, split_transaction_test, split_delete_test under
  # test/portfolixir/ledger). Every name and figure is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      put_quotes!: 2,
      split!: 3
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Journal
  alias Portfolixir.Ledger

  @split_on ~D[2026-02-02]
  @two_for_one %{"split_ratio_numerator" => 2, "split_ratio_denominator" => 1}

  # Two portfolios that hold 10 and 4 of one security before the split's day.
  setup do
    [first, second] = for name <- ["Split First", "Split Second"], do: base_world(name: name)
    security = create_security!(name: "Kestrel Robotik SE", ticker: "KRS")
    buy = buy!(first, security, quantity: "10", price: "100", date: ~D[2026-01-02])
    buy!(second, security, quantity: "4", price: "100", date: ~D[2026-01-02])
    %{first: first, second: second, security: security, buy: buy}
  end

  # 10 for 5 on the split's day, unless `attrs` say otherwise.
  defp split_body(security, attrs) do
    Map.merge(
      %{
        "security_id" => security.id,
        "date" => Date.to_iso8601(@split_on),
        "ratio_numerator" => 10,
        "ratio_denominator" => 5
      },
      attrs
    )
  end

  defp preview(security, attrs \\ %{}),
    do: api_request(:post, "/api/v1/splits/preview", split_body(security, attrs))

  defp book(security, attrs \\ %{}),
    do: api_request(:post, "/api/v1/splits", split_body(security, attrs))

  defp booked(conn), do: json_response(conn, 201)["data"]["transactions"]

  defp split_ids(security) do
    for %{type: "split", id: id} <- Ledger.list_transactions(security_id: security.id), do: id
  end

  # User story (ADR-0028 §1, §5; #589):
  # As an agent operating Portfolixir over the JSON API,
  # I want to see what a split would do in each portfolio before I book it,
  # so that I can check quantities, position and warnings before anything is
  # written.
  #
  # Acceptance criteria:
  # - The answer carries the ratio in its lowest terms, the warnings, and a row
  #   per portfolio with its quantities as decimal strings.
  # - A portfolio that bought after the split's day is listed as one the booking
  #   makes no row in.
  # - Nothing is written.
  test "a preview answers what the split does in each portfolio", context do
    %{first: first, second: second, security: security} = context
    late = base_world(name: "Split Late")
    buy!(late, security, quantity: "5", price: "50", date: ~D[2026-03-01])

    data = security |> preview() |> json_response(200) |> Map.fetch!("data")
    {check, data} = Map.pop!(data, "quote_basis_check")
    assert check["status"] == "insufficient_quotes"

    rows =
      for {world, name, before, scaled, today, bookable} <- [
            {first, "Split First", "10", "20", "20", true},
            {second, "Split Second", "4", "8", "8", true},
            {late, "Split Late", "0", "0", "5", false}
          ] do
        %{
          "portfolio_id" => world.portfolio.id,
          "portfolio_name" => name,
          "quantity_before" => before,
          "quantity_after" => scaled,
          "current_position" => today,
          "bookable" => bookable
        }
      end

    assert data == %{
             "security_id" => security.id,
             "date" => "2026-02-02",
             "ratio_numerator" => 2,
             "ratio_denominator" => 1,
             "warnings" => ["insufficient_quotes_to_verify_basis"],
             "quotes_around" => [],
             "portfolios" => rows
           }

    assert split_ids(security) == []
  end

  # User story (ADR-0028 §2, #590):
  # As an MCP agent previewing a split booking,
  # I want the preview to carry the stored closes around the effective date
  # and the basis check, with the flag that overrides it named,
  # so that I can detect an already-adjusted history before booking.
  test "a preview carries the closes around the day and the check of their basis",
       %{security: security} do
    # No jump at the split: the closes stored as raw are adjusted already.
    put_quotes!(security, [{~D[2026-02-01], "10"}, {~D[2026-02-02], "10.2"}])

    data =
      security
      |> preview(%{"ratio_denominator" => 1})
      |> json_response(200)
      |> Map.fetch!("data")

    assert data["warnings"] == ["quote_basis_contradiction"]

    assert %{"status" => "contradiction", "expected_basis" => "raw", "observed" => "continuous"} =
             data["quote_basis_check"]

    assert data["quote_basis_check"]["note"] =~ "treat_quotes_as_raw"

    assert [
             %{"date" => "2026-02-01", "close" => "10", "source" => "manual"},
             %{"date" => "2026-02-02", "close" => "10.2", "source" => "manual"}
           ] = data["quotes_around"]
  end

  # User story (ADR-0028 §1, §5; #589):
  # As an agent operating Portfolixir over the JSON API,
  # I want one call to book a split in every portfolio that holds the security,
  # and the split among the bookings I read,
  # so that nothing of the ledger is lost on the read.
  #
  # Acceptance criteria:
  # - The booking answers 201 with one row per portfolio; GET
  #   /api/v1/transactions answers the same rows.
  # - A row has the ratio in its lowest terms as whole numbers, and null for the
  #   fields a split does not have.
  test "a booked split is a row in each portfolio, read among the bookings", context do
    %{first: first, second: second, security: security} = context
    rows = security |> book() |> booked()

    assert Enum.map(rows, & &1["portfolio_id"]) == [first.portfolio.id, second.portfolio.id]

    own = Map.merge(@two_for_one, %{"date" => "2026-02-02", "security_id" => security.id})
    none = ~w(quantity price gross_amount cash_account_id securities_account_id)
    row = Map.merge(own, Map.from_keys(none, nil))
    for answered <- rows, do: assert(Map.take(answered, Map.keys(row)) == row)

    for {world, answered} <- Enum.zip([first, second], rows) do
      listed = api_data("/api/v1/transactions?portfolio_id=#{world.portfolio.id}")
      assert Enum.filter(listed, &(&1["type"] == "split")) == [answered]
    end
  end

  # User story (ADR-0028 §1; #589; E17 review, findings 2 and 4; E25 S4, G12;
  # #965, ADR-0054 §4):
  # As an agent sending a split that cannot be booked,
  # I want the wrong field named with its reason, by the preview as by the
  # booking,
  # so that I can correct the call, and a stored name, which may read like an
  # instruction, never stands in the app's own words.
  #
  # Acceptance criteria:
  # - Each refusal is a 422 on its field, never a 500; an unknown security is a
  #   404. The preview answers the same.
  # - Only the booking refuses a day that carries a split: the same one on date
  #   and another ratio on ratio, both by the booked row's id, the first with
  #   its portfolio's id and no name.
  # - None of them writes a row.
  test "a split that cannot be booked is refused at its field", context do
    %{first: first, second: second, security: security} = context
    unheld = create_security!(name: "Unheld Co", ticker: "UNH")
    unknown = %{security | id: unheld.id + 1000}
    split!(security, ~D[2026-01-10], {100_000_000, 1})
    [row, _row] = split!(security, @split_on, {2, 1})
    pair = "must be a pair of positive integers"

    # What the split says other than 10 for 5 on a free day, the field, the
    # message.
    refused = [
      {"five for five", %{"ratio_numerator" => 5}, "ratio",
       "must change the share count (a 1:1 split is meaningless)"},
      {"a part of zero", %{"ratio_numerator" => 0}, "ratio", pair},
      {"a part past its column", %{"ratio_numerator" => 3_000_000_000}, "ratio", pair},
      {"past the cumulative bound", %{"ratio_numerator" => 100_000}, "ratio",
       "would take the security's splits, each counted by its own magnitude, past a " <>
         "combined factor of 10^12"},
      {"a day ahead", %{"date" => Date.to_iso8601(day(3))}, "date", "must not be in the future"}
    ]

    free = %{"date" => "2026-01-20"}

    for {name, attrs, field, message} <- refused, ask <- [&preview/2, &book/2] do
      answer = security |> ask.(Map.merge(free, attrs)) |> json_response(422)
      assert {name, answer} == {name, %{"errors" => %{field => [message]}}}
    end

    for ask <- [&preview/2, &book/2] do
      assert unheld |> ask.(%{}) |> json_response(422) == %{
               "errors" => %{
                 "security_id" => [
                   "no portfolio holds a position in this security at the effective date"
                 ]
               }
             }

      assert unknown |> ask.(%{}) |> json_response(404) == %{
               "errors" => %{"detail" => "not found"}
             }
    end

    assert security |> book() |> json_response(422) == %{
             "errors" => %{
               "date" => [
                 "a split for this security is already booked on 2026-02-02: transaction " <>
                   "##{row.id} records ratio 2:1 for portfolio ##{row.portfolio_id}"
               ]
             }
           }

    assert security |> book(%{"ratio_numerator" => 15}) |> json_response(422) == %{
             "errors" => %{
               "ratio" => [
                 "a split with a different ratio is already booked for this security on " <>
                   "2026-02-02: transaction ##{row.id} records ratio 2:1. Delete that event " <>
                   "first if it is wrong."
               ]
             }
           }

    assert row.portfolio_id in [first.portfolio.id, second.portfolio.id]
    assert length(split_ids(security)) == 4
    assert split_ids(unheld) == []
  end

  # User story (U1, #912; ADR-0028 §1):
  # As the agent correcting a split booked with the wrong ratio,
  # I want one call that deletes the split as the one fact it is, from any of
  # its rows,
  # so that I never leave the ledger with the event half deleted, and can book
  # the corrected ratio right after.
  #
  # Acceptance criteria:
  # - The delete answers every removed row as the booking answered it, by
  #   portfolio; no split row is left, and each removal is journaled under the
  #   token.
  # - The corrected ratio is booked on the same day.
  test "a split is deleted whole from any of its rows", %{security: security} do
    [_first, second] = rows = security |> book() |> booked()

    deleted = :delete |> api_request("/api/v1/splits/#{second["id"]}") |> json_response(200)
    assert deleted["data"]["transactions"] == rows
    assert split_ids(security) == []

    entries = Journal.list_entries(resource_type: "transaction", operation: :delete)

    assert Enum.sort(for entry <- entries, do: {entry.resource_id, entry.actor_type}) ==
             Enum.sort(for row <- rows, do: {"#{row["id"]}", :api_token_rw})

    assert [%{"split_ratio_numerator" => 3}, _row] =
             security |> book(%{"ratio_numerator" => 15}) |> booked()
  end

  # User story (U1, #912; the refusals the confirmation states):
  # As the agent deleting a split by one of its rows,
  # I want an unknown or already deleted row answered 404 and a booking of
  # another kind answered 422 naming the delete that fits it,
  # so that a wrong id never removes another booking.
  test "a delete of no split deletes nothing", %{security: security, buy: buy} do
    [gone, left] = split!(security, @split_on, {2, 1})
    assert :delete |> api_request("/api/v1/transactions/#{gone.id}") |> response(204)

    for id <- [999_999_999, "abc", gone.id] do
      answer = api_request(:delete, "/api/v1/splits/#{id}")
      assert {id, answer.status} == {id, 404}
    end

    assert :delete |> api_request("/api/v1/splits/#{buy.id}") |> json_response(422) == %{
             "errors" => %{
               "transaction_id" => [
                 "is not a split; a booking of another kind is deleted with " <>
                   "DELETE /api/v1/transactions/:id"
               ]
             }
           }

    assert Ledger.get_transaction(buy.id)
    assert split_ids(security) == [left.id]
  end

  # User story (ADR-0028 §1; #589, #912; E25 S6, #891):
  # As an API or MCP client,
  # I want the transaction endpoints to refuse a split of my own and a change to
  # a stored one, with the call that does it,
  # so that a split enters, moves and leaves the ledger in every portfolio at
  # once, through the checks that book it.
  #
  # Acceptance criteria:
  # - A POST of a split, and a PATCH that turns a booking into one, answer 422
  #   on type naming the split flow.
  # - A PATCH of a split's day answers 422 on date naming the whole-split delete
  #   and the booking.
  # - Nothing is written.
  test "the transaction endpoints leave a split to the split flow", context do
    %{first: first, security: security, buy: buy} = context
    [row, _row] = split!(security, @split_on, {2, 1})
    stored = Ledger.list_transactions(security_id: security.id)

    split =
      Map.merge(@two_for_one, %{
        "portfolio_id" => first.portfolio.id,
        "security_id" => security.id,
        "type" => "split",
        "date" => "2026-03-01",
        "currency_code" => "EUR"
      })

    flow = ["booked via the dedicated split flow"]
    calls = ["DELETE /api/v1/splits/:transaction_id", "POST /api/v1/splits"]

    for {method, path, attrs, field, said} <- [
          {:post, "/api/v1/transactions", split, "type", flow},
          {:patch, "/api/v1/transactions/#{buy.id}", %{"type" => "split"}, "type", flow},
          {:patch, "/api/v1/transactions/#{row.id}", %{"date" => "2026-01-20"}, "date", calls}
        ] do
      answer = method |> api_request(path, %{"transaction" => attrs}) |> json_response(422)
      assert %{^field => [message]} = answer["errors"], "#{method} #{path}"
      for words <- said, do: assert(message =~ words, "#{method} #{path}")
    end

    assert Ledger.list_transactions(security_id: security.id) == stored
  end
end
