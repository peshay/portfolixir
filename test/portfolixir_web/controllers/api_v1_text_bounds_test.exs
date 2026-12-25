defmodule PortfolixirWeb.ApiV1TextBoundsTest do
  # What a text may hold is text_test.exs's subject, that every schema asks it
  # of every text it stores text_sweep_test.exs's.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [fingerprint: 0]
  import Portfolixir.WorldFixtures, only: [base_world: 0, create_security!: 1, tree!: 1]
  import PortfolixirWeb.ConnCase, only: [api_refused!: 3, api_request: 3]

  @nul "a\u0000b"

  # What is said of it in a text of one line, and of many.
  @one_line "must not contain control characters or line breaks"
  @many_lines "must not contain control characters other than tabs and line breaks"

  defp deposit(world, notes) do
    %{
      "portfolio_id" => world.portfolio.id,
      "cash_account_id" => world.cash.id,
      "type" => "deposit",
      "date" => "2026-01-02",
      "gross_amount" => "100",
      "currency_code" => "EUR",
      "notes" => notes
    }
  end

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
  test "a control character is a 422 on its field, on every writer of a text" do
    %{portfolio: %{id: pid}, cash: %{id: cash_id}} = world = base_world()
    security = create_security!(name: "Helios Solar Systems SE", isin: "NLEXMPL41019")
    tree = tree!("Strategy")
    of_security = "/api/v1/securities/#{security.id}"
    rules = "/api/v1/portfolios/#{pid}/policy_rules"

    floor = %{
      "subject_type" => "cash",
      "measure" => "weight",
      "kind" => "floor",
      "threshold" => "5",
      "severity" => "warn"
    }

    stored = fingerprint()

    # The write, its body and what it says of each text in it.
    for {method, path, body, refused} <- [
          {:post, "/api/v1/portfolios",
           %{"portfolio" => %{"base_currency_code" => "EUR", "name" => @nul, "notes" => @nul}},
           %{"name" => @one_line, "notes" => @many_lines}},
          {:post, "/api/v1/cash_accounts",
           %{
             "cash_account" => %{
               "portfolio_id" => pid,
               "currency_code" => "EUR",
               "name" => @nul,
               "notes" => @nul
             }
           }, %{"name" => @one_line, "notes" => @many_lines}},
          {:patch, "/api/v1/cash_accounts/#{cash_id}",
           %{"cash_account" => %{"name" => @nul, "notes" => @nul}},
           %{"name" => @one_line, "notes" => @many_lines}},
          {:post, "/api/v1/securities_accounts",
           %{
             "securities_account" => %{
               "portfolio_id" => pid,
               "cash_account_id" => cash_id,
               "name" => @nul,
               "notes" => @nul
             }
           }, %{"name" => @one_line, "notes" => @many_lines}},
          {:post, "/api/v1/securities",
           %{"security" => %{"currency_code" => "EUR", "name" => @nul, "note" => @nul}},
           %{"name" => @one_line, "note" => @many_lines}},
          {:patch, of_security,
           %{
             "security" => %{
               "exchange_code" => @nul,
               "isin" => @nul,
               "ticker_symbol" => @nul,
               "wkn" => @nul,
               "note" => @nul
             }
           },
           %{
             "exchange_code" => @one_line,
             "isin" => @one_line,
             "ticker_symbol" => @one_line,
             "wkn" => @one_line,
             "note" => @many_lines
           }},
          {:post, of_security <> "/isin-change",
           %{"isin_change" => %{"new_isin" => "NLEXMPL41027", "note" => @nul}},
           %{"note" => @one_line}},
          {:post, "/api/v1/transactions", %{"transaction" => deposit(world, @nul)},
           %{"notes" => @many_lines}},
          {:post, "/api/v1/classifications",
           %{"classification" => %{"name" => @nul, "description" => @nul}},
           %{"name" => @one_line, "description" => @many_lines}},
          {:post, "/api/v1/classifications/#{tree.id}/categories",
           %{"category" => %{"name" => @nul, "description" => @nul}},
           %{"name" => @one_line, "description" => @many_lines}},
          {:post, "/api/v1/buckets", %{"bucket" => %{"name" => @nul}}, %{"name" => @one_line}},
          {:post, "/api/v1/views", %{"view" => %{"name" => @nul}}, %{"name" => @one_line}},
          {:post, "/api/v1/snapshots", %{"as_of" => "2026-01-02", "name" => @nul},
           %{"name" => @one_line}},
          {:post, of_security <> "/notes",
           %{
             "note" => %{
               "kind" => "thesis",
               "source_quality" => "primary",
               "as_of" => "2026-01-02",
               "body" => @nul,
               "invalidation_condition" => @nul
             }
           }, %{"body" => @many_lines, "invalidation_condition" => @many_lines}},
          {:post, of_security <> "/events",
           %{
             "event" => %{
               "kind" => "earnings",
               "date" => "2026-11-20",
               "timing" => "estimated",
               "source_quality" => "awareness",
               "note" => @nul
             }
           }, %{"note" => @many_lines}},
          {:post, rules, %{"rule" => %{"name" => @nul, "version" => floor}},
           %{"name" => @one_line}},
          {:post, "/api/v1/tax/profiles",
           %{"profile" => %{"valid_from" => "2026-01-01", "holder" => @nul, "note" => @nul}},
           %{"holder" => @one_line, "note" => @many_lines}},
          {:post, "/api/v1/tax/statement_snapshots",
           %{
             "statement_snapshot" => %{
               "tax_year" => 2025,
               "as_of" => "2025-12-31",
               "holder" => @nul,
               "institution" => @nul,
               "note" => @nul
             }
           }, %{"holder" => @one_line, "institution" => @one_line, "note" => @many_lines}},
          {:put, "/api/v1/tax/allowance_orders",
           %{
             "allowance_order" => %{
               "tax_year" => 2026,
               "amount_granted" => "1000",
               "holder" => @nul,
               "institution" => @nul,
               "note" => @nul
             }
           }, %{"holder" => @one_line, "institution" => @one_line, "note" => @many_lines}}
        ] do
      errors = api_refused!(method, path, body)
      assert {path, Enum.sort(Map.keys(errors))} == {path, Enum.sort(Map.keys(refused))}

      # An identifier's own rule may have more to say of it.
      for {field, said} <- refused,
          do: assert(said in errors[field], "#{path} #{field}: #{inspect(errors[field])}")
    end

    version = Map.put(floor, "note", @nul)

    assert api_refused!(:post, rules, %{"rule" => %{"name" => "Floor", "version" => version}}) ==
             %{"version" => %{"note" => [@many_lines]}}

    assert fingerprint() == stored
  end

  test "a text too long, an unseen character and a garbled attribute are named in the answer" do
    account = "/api/v1/cash_accounts/#{base_world().cash.id}"
    security = "/api/v1/securities/#{create_security!(name: "Helios Solar Systems SE").id}"
    stored = fingerprint()

    for {path, body, errors} <- [
          {account, %{"cash_account" => %{"name" => "Giro\u200B"}},
           %{
             "name" => [
               "must not contain invisible characters (U+200B); retype the text without them"
             ]
           }},
          {account, %{"cash_account" => %{"notes" => String.duplicate("ö", 10_001)}},
           %{"notes" => ["should be at most 10000 character(s)"]}},
          {security, %{"security" => %{"attributes" => %{"segments" => %{"nested" => [@nul]}}}},
           %{
             "attributes" => [
               "must not contain control characters (a value keeps its tabs and line breaks)"
             ]
           }}
        ] do
      assert {path, api_refused!(:patch, path, body)} == {path, errors}
    end

    assert fingerprint() == stored
  end

  test "a note and an attribute keep their tabs and line breaks" do
    lines = "one\ntwo\tthree"
    attributes = %{"summary" => lines}
    security = "/api/v1/securities/#{create_security!(name: "Helios Solar Systems SE").id}"

    booked =
      api_request(:post, "/api/v1/transactions", %{"transaction" => deposit(base_world(), lines)})

    assert %{"data" => %{"notes" => ^lines}} = json_response(booked, 201)

    changed = api_request(:patch, security, %{"security" => %{"attributes" => attributes}})
    assert %{"data" => %{"attributes" => ^attributes}} = json_response(changed, 200)
  end
end
