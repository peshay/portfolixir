defmodule PortfolixirWeb.ApiV1DataQualityTest do
  # `data_quality=` on the securities list. Which securities a set holds, and
  # how it pages, is in `Portfolixir.Catalog.DataQualityTest`.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3, sell!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Journal

  # User story (#705, FR two-way coverage):
  # As the LLM agent maintaining this catalog,
  # I want to ask the API for the securities with a stale quote, no quote or no
  # logo,
  # so that I can work the same sets the dashboard counts and links to, instead
  # of only being told how many there are.
  #
  # Acceptance criteria:
  # - `?data_quality=` accepts each predicate and returns exactly the set the
  #   shared predicate defines, so the agent and the human surface can never
  #   disagree about what "stale" means.
  # - It composes with the list's other narrowings; blank counts as absent.
  # - An unknown value is a field-specific 422, never a silent full list.
  test "the list narrows to each data-quality set, and refuses an unknown one" do
    today = Date.utc_today()

    fresh = create_security!(name: "Fresh AG", ticker: "FRS")
    put_quote!(fresh, Date.add(today, -1), "100")
    {:ok, _} = Catalog.put_logo_attributes(fresh, %{"logo_path" => "/logos/frs.png"})
    put_quote!(create_security!(name: "Stale AG", ticker: "STL"), Date.add(today, -30), "100")
    create_security!(name: "Unpriced AG", ticker: "UNP")

    rows = [
      {"stale_quote", ["Stale AG", "Unpriced AG"]},
      {"missing_quote", ["Unpriced AG"]},
      {"missing_logo", ["Stale AG", "Unpriced AG"]},
      {"stale_quote&query=Unpriced", ["Unpriced AG"]},
      {"", ["Fresh AG", "Stale AG", "Unpriced AG"]}
    ]

    assert Enum.map(rows, fn {query, _names} -> {query, listed("data_quality=" <> query)} end) ==
             rows

    assert Map.new(DataQuality.ids(), &{&1, listed("data_quality=" <> &1)}) ==
             Map.new(DataQuality.ids(), fn id ->
               {id, Enum.map(DataQuality.list(id), & &1.security.name)}
             end)

    assert api_errors("/api/v1/securities?data_quality=__bad__") ==
             %{"data_quality" => ["is invalid"]}
  end

  # User story (#1101, Sprint 20 plan D-7; contract entry 16; widened by
  # #1414, contract entry 29):
  # As the LLM agent the operator runs,
  # I want to ask for every security whose quotes contradict its own
  # bookings, held or not, with the booking each one contradicts, whether
  # it is held, and the rule,
  # so that I can work the set the Overview counts and the data notes name, and
  # check each finding without a second read.
  #
  # Acceptance criteria:
  # - data_quality=implausible_quote answers the held "Wrenfield Gardens
  #   AG" (bought 48.20, quoted 4.87 that day) and the sold-out "Arbolia
  #   Inc." (sold 61.40 beside 618.90 the day before); holding_status=held
  #   narrows it to Wrenfield, not_held to Arbolia, the findings with it.
  # - The envelope's findings name each booking exactly: security_id, kind,
  #   date, price, currency_code, quote_date, close, ratio (close / price
  #   at scale 6, half up), bookings_outside and held (true for Wrenfield,
  #   false for Arbolia).
  # - The envelope's computation_basis is the set's own (the AGENTS.md metric
  #   rule); another data_quality carries neither key.
  test "data_quality=implausible_quote lists the set, held or not, with its findings and basis" do
    world = base_world()
    wrenfield = create_security!(name: "Wrenfield Gardens AG", ticker: "WGA")
    buy!(world, wrenfield, quantity: "120", price: "48.20", date: ~D[2026-05-12])
    put_quote!(wrenfield, ~D[2026-05-12], "4.87")

    arbolia = create_security!(name: "Arbolia Inc.", ticker: "ARBL")
    buy!(world, arbolia, quantity: "10", price: "58.20", date: ~D[2025-11-03])
    sell!(world, arbolia, quantity: "10", price: "61.40", date: ~D[2026-04-03])
    put_quote!(arbolia, ~D[2026-04-02], "618.90")

    create_security!(name: "Unpriced AG", ticker: "UNP")

    sold = %{
      "security_id" => arbolia.id,
      "kind" => "sell",
      "date" => "2026-04-03",
      "price" => "61.4",
      "currency_code" => "EUR",
      "quote_date" => "2026-04-02",
      "close" => "618.9",
      "ratio" => "10.079805",
      "bookings_outside" => 1,
      "held" => false
    }

    bought = %{
      "security_id" => wrenfield.id,
      "kind" => "buy",
      "date" => "2026-05-12",
      "price" => "48.2",
      "currency_code" => "EUR",
      "quote_date" => "2026-05-12",
      "close" => "4.87",
      "ratio" => "0.101037",
      "bookings_outside" => 1,
      "held" => true
    }

    for {query, names, findings} <- [
          {"implausible_quote", ["Arbolia Inc.", "Wrenfield Gardens AG"], [sold, bought]},
          {"implausible_quote&holding_status=held", ["Wrenfield Gardens AG"], [bought]},
          {"implausible_quote&holding_status=not_held", ["Arbolia Inc."], [sold]}
        ] do
      answer = envelope("data_quality=" <> query)
      assert names(answer["data"]) == names, query
      assert answer["findings"] == findings, query
      assert answer["computation_basis"] == basis("implausible_quote"), query
    end

    other = envelope("data_quality=stale_quote")
    refute Map.has_key?(other, "findings")
    refute Map.has_key?(other, "computation_basis")
  end

  # User story (PR #1102):
  # As the operator's agent tidying sold-out and delisted securities the
  # catalog keeps for their bookings,
  # I want PATCH is_retired -- what portfolixir.securities.update sends -- to
  # take the security out of the catalog-hygiene sets, journaled as my
  # token's write,
  # so that tidying clears the lists I work and the audit trail says who did
  # it.
  #
  # Acceptance criteria:
  # - PATCH {is_retired: true} takes the security out of stale_quote, and the
  #   journal holds the flag before and after under the token.
  # - PATCH {is_retired: false} puts it back.
  test "retiring a security over the API takes it out of a set, journaled under the token" do
    create_security!(name: "Kept Unpriced AG", ticker: "KPT")
    delisted = create_security!(name: "Delisted AG", ticker: "DEL")

    patch = fn retired? ->
      body = %{security: %{is_retired: retired?}}
      json_response(api_request(:patch, "/api/v1/securities/#{delisted.id}", body), 200)
    end

    assert listed("data_quality=stale_quote") == ["Delisted AG", "Kept Unpriced AG"]

    assert %{"data" => %{"is_retired" => true}} = patch.(true)
    assert listed("data_quality=stale_quote") == ["Kept Unpriced AG"]

    assert [entry] =
             Journal.list_entries(
               resource_type: "security",
               operation: :update,
               resource_id: to_string(delisted.id)
             )

    assert {entry.actor_type, entry.before["is_retired"], entry.after["is_retired"]} ==
             {:api_token_rw, false, true}

    assert %{"data" => %{"is_retired" => false}} = patch.(false)
    assert listed("data_quality=stale_quote") == ["Delisted AG", "Kept Unpriced AG"]
  end

  # User story (#1186):
  # As the operator's agent listing the catalog by a quote metric,
  # I want a metric sort to sort the whole set and the page to be cut after it,
  # so that the first page holds the highest (or lowest) figures, not a name
  # page reordered or name order under a sort I asked for.
  #
  # Acceptance criteria:
  # - The plain list pages through its closes down and up; a security with no
  #   quote comes last either way. A data-quality set pages the same way.
  # - A delta read (since=) under the same metric sort keeps its change order
  #   (oldest change first) and its page, on both.
  test "a metric sort sorts the whole set and pages after it" do
    # Changed in this order, which is neither the names' nor the closes'.
    for {name, close} <- [
          {"D Delta AG", "20"},
          {"B Beta AG", "10"},
          {"A Alpha AG", "30"},
          {"C Gamma AG", "40"}
        ] do
      put_quote!(create_security!(name: name, ticker: nil), ~D[2026-02-10], close)
    end

    create_security!(name: "E Unpriced AG", ticker: nil)

    desc = "sort=latest_price&direction=desc&limit=2"
    asc = "sort=latest_price&direction=asc&limit=2"
    delta = "since=2000-01-01T00:00:00Z&" <> desc

    rows = [
      {desc, ["C Gamma AG", "A Alpha AG"]},
      {desc <> "&offset=2", ["D Delta AG", "B Beta AG"]},
      {desc <> "&offset=4", ["E Unpriced AG"]},
      {asc, ["B Beta AG", "D Delta AG"]},
      {asc <> "&offset=2", ["A Alpha AG", "C Gamma AG"]},
      {asc <> "&offset=4", ["E Unpriced AG"]},
      {"data_quality=missing_logo&" <> desc <> "&offset=2", ["D Delta AG", "B Beta AG"]},
      {delta <> "&offset=1", ["B Beta AG", "A Alpha AG"]},
      {"data_quality=missing_logo&" <> delta <> "&offset=1", ["B Beta AG", "A Alpha AG"]}
    ]

    assert Enum.map(rows, fn {query, _names} -> {query, listed(query)} end) == rows
  end

  # User story (#1415; the AGENTS.md metric rule):
  # As the agent working the catalog,
  # I want `data_quality=currency_mismatch` to list the securities whose
  # provider stated another currency, each with what was stated and when,
  # and the rule beside them,
  # so that I read the same set the Overview counts and can check it.
  #
  # Acceptance criteria:
  # - The listing holds the security whose stored provider currency differs
  #   from its own, not the one whose provider stated its own currency.
  # - The envelope adds findings (security_id, currency_code,
  #   provider_currency, provider_currency_at as ISO 8601 UTC) and the set's
  #   own computation_basis.
  test "data_quality=currency_mismatch lists the set with its findings and basis" do
    dollar = create_security!(name: "Dollar Line", ticker: "DLN")
    own = create_security!(name: "Own Line", ticker: "OWN")

    for {security, currency} <- [{dollar, "USD"}, {own, "EUR"}] do
      {:ok, _} =
        Catalog.put_provider_currency(
          Actor.system_job("quote_sync"),
          security,
          currency,
          ~U[2026-11-09 08:15:00Z]
        )
    end

    answer = envelope("data_quality=currency_mismatch")

    assert names(answer["data"]) == ["Dollar Line"]

    assert answer["findings"] == [
             %{
               "security_id" => dollar.id,
               "currency_code" => "EUR",
               "provider_currency" => "USD",
               "provider_currency_at" => "2026-11-09T08:15:00Z"
             }
           ]

    assert answer["computation_basis"] == basis("currency_mismatch")
  end

  defp envelope(query),
    do: api_conn() |> get("/api/v1/securities?" <> query) |> json_response(200)

  defp listed(query), do: names(api_data("/api/v1/securities?" <> query))

  defp names(rows), do: Enum.map(rows, & &1["name"])

  # The set's basis as the domain states it, its keys as JSON writes them.
  defp basis(id),
    do: Map.new(DataQuality.computation_basis(id), fn {key, text} -> {to_string(key), text} end)
end
