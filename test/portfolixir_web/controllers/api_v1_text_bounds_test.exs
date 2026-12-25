defmodule PortfolixirWeb.ApiV1TextBoundsTest do
  # What a text may hold is text_test.exs's subject, that every schema asks it
  # of every text it stores text_sweep_test.exs's.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 1, create_security!: 1, tree!: 1]
  import PortfolixirWeb.ConnCase, only: [api_request: 3]

  # User story (E25 S4, G17 and G24; S6, G01 and G02; S7, G20):
  # As the operator's agent writing a name or a note over the API,
  # I want a text the record cannot keep refused as an error at its field,
  # so that an over-long or garbled one costs me one round trip and never a
  # server error, and no hidden character lands in a record I review.
  #
  # Acceptance criteria:
  # - Every writer of a name or a note answers 422 naming each such field, a
  #   rule's version its own under it, and stores nothing.
  # - The answer names the length a text may have, and the character where it
  #   cannot be seen.
  # - A note and a security's attribute keep their tabs and line breaks.
  test "a text its record cannot keep is a 422 on its field, on every writer of one" do
    world = base_world(name: "Text bounds")
    security = create_security!(name: "Helios Solar Systems SE", isin: "NLEXMPL41019")
    tree = tree!("Strategy")

    pid = world.portfolio.id
    accounts = "/api/v1/cash_accounts"
    depot = %{"portfolio_id" => pid, "cash_account_id" => world.cash.id}

    deposit = %{
      "portfolio_id" => pid,
      "cash_account_id" => world.cash.id,
      "type" => "deposit",
      "date" => "2026-01-02",
      "gross_amount" => "100",
      "currency_code" => "EUR"
    }

    floor = %{
      "subject_type" => "cash",
      "measure" => "weight",
      "kind" => "floor",
      "threshold" => "5",
      "severity" => "warn"
    }

    notes = "/api/v1/securities/#{security.id}/notes"

    thesis = %{
      "kind" => "thesis",
      "source_quality" => "primary",
      "as_of" => "2026-01-02"
    }

    earnings = %{
      "kind" => "earnings",
      "date" => "2026-11-20",
      "timing" => "estimated",
      "source_quality" => "awareness"
    }

    statement = %{"tax_year" => 2025, "as_of" => "2025-12-31"}
    order = %{"tax_year" => 2026, "amount_granted" => "1000"}
    line = "must not contain control characters or line breaks"
    text = "must not contain control characters other than tabs and line breaks"

    stored = fingerprint()

    # The write and its wrapper; the record without its texts, those of one
    # line and those of many.
    for {method, path, wrapper, record, names, texts} <- [
          {:post, "/api/v1/portfolios", "portfolio", %{"base_currency_code" => "EUR"}, ["name"],
           ["notes"]},
          {:post, accounts, "cash_account", %{"portfolio_id" => pid, "currency_code" => "EUR"},
           ["name"], ["notes"]},
          {:patch, "#{accounts}/#{world.cash.id}", "cash_account", %{}, ["name"], ["notes"]},
          {:post, "/api/v1/securities_accounts", "securities_account", depot, ["name"],
           ["notes"]},
          {:post, "/api/v1/securities", "security", %{"currency_code" => "EUR"}, ["name"],
           ["note"]},
          {:patch, "/api/v1/securities/#{security.id}", "security", %{},
           ["exchange_code", "isin", "ticker_symbol", "wkn"], ["note"]},
          {:post, "/api/v1/securities/#{security.id}/isin-change", "isin_change",
           %{"new_isin" => "NLEXMPL41027"}, ["note"], []},
          {:post, "/api/v1/transactions", "transaction", deposit, [], ["notes"]},
          {:post, "/api/v1/classifications", "classification", %{}, ["name"], ["description"]},
          {:post, "/api/v1/classifications/#{tree.id}/categories", "category", %{}, ["name"],
           ["description"]},
          {:post, "/api/v1/buckets", "bucket", %{}, ["name"], []},
          {:post, "/api/v1/views", "view", %{}, ["name"], []},
          {:post, "/api/v1/snapshots", nil, %{"as_of" => "2026-01-02"}, ["name"], []},
          {:post, notes, "note", thesis, [], ["body", "invalidation_condition"]},
          {:post, "/api/v1/securities/#{security.id}/events", "event", earnings, [], ["note"]},
          {:post, "/api/v1/portfolios/#{pid}/policy_rules", "rule", %{"version" => floor},
           ["name"], []},
          {:post, "/api/v1/tax/profiles", "profile", %{"valid_from" => "2026-01-01"}, ["holder"],
           ["note"]},
          {:post, "/api/v1/tax/statement_snapshots", "statement_snapshot", statement,
           ["holder", "institution"], ["note"]},
          {:put, "/api/v1/tax/allowance_orders", "allowance_order", order,
           ["holder", "institution"], ["note"]}
        ] do
      texts = Map.new(names, &{&1, line}) |> Map.merge(Map.new(texts, &{&1, text}))
      record = Map.merge(record, Map.new(texts, fn {field, _said} -> {field, "a\u0000b"} end))
      errors = refused!(method, path, if(wrapper, do: %{wrapper => record}, else: record))

      assert {path, Enum.sort(Map.keys(errors))} == {path, Enum.sort(Map.keys(texts))}

      for {field, said} <- texts,
          do: assert(said in errors[field], "#{path} #{field}: #{inspect(errors[field])}")
    end

    for {path, body, errors} <- [
          {"#{accounts}/#{world.cash.id}",
           %{
             "cash_account" => %{"name" => "Giro\u200B", "notes" => String.duplicate("ö", 10_001)}
           },
           %{
             "name" => [
               "must not contain invisible characters (U+200B); retype the text without them"
             ],
             "notes" => ["should be at most 10000 character(s)"]
           }},
          {"/api/v1/securities/#{security.id}",
           %{"security" => %{"attributes" => %{"segments" => %{"nested" => ["bad\u0000"]}}}},
           %{
             "attributes" => [
               "must not contain control characters (a value keeps its tabs and line breaks)"
             ]
           }}
        ] do
      assert {path, refused!(:patch, path, body)} == {path, errors}
    end

    version = %{"rule" => %{"name" => "Floor", "version" => Map.put(floor, "note", "a\u0000b")}}

    assert refused!(:post, "/api/v1/portfolios/#{pid}/policy_rules", version) ==
             %{"version" => %{"note" => [text]}}

    assert fingerprint() == stored

    for {method, path, wrapper, record, field, kept} <- [
          {:post, "/api/v1/transactions", "transaction", deposit, "notes", "one\ntwo\tthree"},
          {:patch, "/api/v1/securities/#{security.id}", "security", %{}, "attributes",
           %{"summary" => "one\ntwo\tthree"}}
        ] do
      conn = api_request(method, path, %{wrapper => Map.put(record, field, kept)})
      assert %{"data" => %{^field => ^kept}} = json_response(conn, conn.status)
    end
  end

  defp refused!(method, path, body) do
    conn = api_request(method, path, body)
    assert conn.status == 422, "#{method} #{path} #{inspect(body)}: #{conn.status}"
    Jason.decode!(conn.resp_body)["errors"]
  end
end
