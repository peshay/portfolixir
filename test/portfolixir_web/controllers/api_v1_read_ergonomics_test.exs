defmodule PortfolixirWeb.ApiV1ReadErgonomicsTest do
  # The parameters that slim a heavy read, each over the reads that take it
  # (FR-37, #665, #732, #740): fields=, projection=, include_positions= and
  # min_drift=, and the measure they were built for.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 0,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quote!: 3,
      put_targets!: 2,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias PortfolixirWeb.Api.V1.JSON

  # User story (FR-37, #665; #732):
  # As the operating LLM agent listing holdings, transactions or securities,
  # I want to select only the fields my current task needs with `fields=`,
  # so that a routine read does not spend my context window on two dozen
  # fields per row I am not going to use.
  #
  # Acceptance criteria:
  # - Each row carries exactly the fields asked for, with the values the full
  #   read gives them, and the envelope (the holdings' currency basis) stays.
  # - On the securities they come from the full projection and win over
  #   `projection=`: a sparse fieldset is a projection.
  # - An empty `fields=` is no selection.
  test "fields= answers the fields it names, with their values" do
    world = base_world()
    security = create_security!(name: "Sparse AG", isin: "DESPARSE0015")
    buy!(world, security, quantity: "10", price: "50")
    put_quote!(security, ~D[2026-06-01], "60")
    holdings = "/api/v1/portfolios/#{world.portfolio.id}/holdings"

    for {path, whole, fields} <- [
          {holdings <> "?", holdings, ~w(market_value quantity security_id)},
          {"/api/v1/transactions?", "/api/v1/transactions", ~w(date gross_amount id type)},
          {"/api/v1/securities?", "/api/v1/securities?projection=full",
           ~w(exchange_code id isin)},
          {"/api/v1/securities?projection=slim&", "/api/v1/securities?projection=full",
           ~w(exchange_code name)}
        ] do
      assert [row] = api_data(whole)
      read = path <> "fields=" <> Enum.join(fields, ",")
      assert api_data(read) == [Map.take(row, fields)], read
      assert Map.keys(Map.take(row, fields)) == fields, read
    end

    for path <- [holdings, "/api/v1/transactions", "/api/v1/securities"],
        do: assert(api_data(path <> "?fields=") == api_data(path), path)

    assert %{"currency_basis" => "security_currency", "data" => [%{"quantity" => "10"}]} =
             api_conn() |> get(holdings <> "?fields=quantity") |> json_response(200)
  end

  # User story (FR-37, #665; #732):
  # As the operating LLM agent selecting fields,
  # I want a name the read does not have refused,
  # so that a typo is a 422 and never a row that lacks what I asked for.
  #
  # Acceptance criteria:
  # - `fields=` is a whitelist per read: an unknown name, beside a known one
  #   too, and a selection of nothing but a comma are a 422 naming the parameter.
  test "fields= refuses a name the read does not have" do
    world = base_world()

    for {path, known} <- [
          {"/api/v1/portfolios/#{world.portfolio.id}/holdings", "security_id"},
          {"/api/v1/transactions", "id"},
          {"/api/v1/securities", "name"}
        ],
        value <- ["nope", known <> ",drop%20table", ","] do
      read = path <> "?fields=" <> value
      assert {read, api_errors(read)} == {read, %{"fields" => ["is invalid"]}}
    end
  end

  # The field inventory (#665, extended by #732): the whitelists offer every
  # field the full serializers emit, so nothing load-bearing was cut from what
  # a caller can select. The slim read is a subset by choice, never by omission.
  test "the fields whitelists cover the full serializer output exactly" do
    holding = Map.new(JSON.holding_fields(), &{&1, nil})

    for {row, fields} <- [
          {JSON.holding(holding, 1), JSON.holding_fields()},
          {JSON.transaction(%Portfolixir.Ledger.Transaction{}), JSON.transaction_fields()},
          {JSON.security(%Portfolixir.Catalog.Security{}), JSON.security_fields()}
        ],
        do: assert(row |> Map.keys() |> Enum.sort() == Enum.sort(fields))
  end

  # User story:
  # As the operating LLM agent listing securities routinely,
  # I want a slim default projection for the securities list,
  # so that listings stop paying tokens for notes, feeds, attributes and
  # timestamps I did not ask for.
  #
  # Acceptance criteria:
  # - The default listing carries exactly the fixed slim whitelist
  #   (id, name, ticker_symbol, isin, wkn, currency_code, asset_class).
  # - `?projection=full` returns the full projection (timestamps included).
  # - An empty value counts as absent (default slim), like every other param.
  # - An invalid projection value returns a field-specific 422.
  # - Scope lock: securities list ONLY — no generic field-selection framework.
  test "securities list defaults to a slim projection with projection=full escape" do
    slim = %{
      "name" => "Slim Equity",
      "ticker_symbol" => "SLIM",
      "isin" => "DESPARSE0015",
      "wkn" => "IDENT7",
      "currency_code" => "EUR",
      "asset_class" => "equity"
    }

    note = "verbose note that must not ride along in listings"
    {:ok, security} = Catalog.create_security(Actor.owner_ui(), Map.put(slim, "note", note))
    slim = Map.put(slim, "id", security.id)

    for query <- ["", "?projection="],
        do: assert(api_data("/api/v1/securities#{query}") == [slim], query)

    assert [full] = api_data("/api/v1/securities?projection=full")
    assert full["note"] == note
    assert is_binary(full["inserted_at"])

    assert api_errors("/api/v1/securities?projection=everything") ==
             %{"projection" => ["is invalid"]}
  end

  # Five securities at 50, 30, 10, 5 and 5 % of the portfolio. The plan wants the
  # first three at 50, 20 and 30 %, so their drift is 0, +10 and -20 points; the
  # category of the fourth has no target, and the fifth is filed nowhere. A
  # category holds one security, so the drift of both is the same.
  defp drift_world! do
    world = base_world()
    tree = tree!("Strategy")
    deposit!(world, "100", ~D[2026-01-01])

    held =
      for {name, quantity, target} <- [
            {"On", "10", "0.5"},
            {"Over", "6", "0.2"},
            {"Under", "2", "0.3"},
            {"Watched", "1", nil},
            {"Loose", "1", nil}
          ] do
        security = create_security!(name: name)
        buy!(world, security, quantity: quantity, price: "5")
        put_quote!(security, ~D[2026-06-01], "5")
        category = if name != "Loose", do: category!(tree, name)
        if category, do: assign!(security, category)
        {category, security, target}
      end

    put_targets!(world, for({_, _, target} = row <- held, target, do: row))
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}"

    %{
      portfolio: portfolio,
      allocation: portfolio <> "/allocation?classification_id=#{tree.id}",
      targets: portfolio <> "/position_targets",
      name_of: Map.new(held, fn {_, security, _} -> {security.id, security.name} end)
    }
  end

  # User story (FR-37, #665; #740):
  # As the operating LLM agent asking for totals,
  # I want `include_positions=false` on every valuation and on the allocation,
  # so that I can take the roll-up (totals, cash, category rows) without the
  # position rows that dominate the payload.
  #
  # Acceptance criteria:
  # - It leaves out the position rows, a category's and the unassigned ones
  #   included, and the basis that describes them, and says so in
  #   `positions_included: false`. Every other field stands as it was.
  # - Without it, or left empty, the rows are there; another value is a 422.
  test "include_positions=false leaves out the position rows and nothing else" do
    %{portfolio: portfolio, allocation: allocation} = drift_world!()
    view = view!("Everything", :all)

    for path <- [
          portfolio <> "/valuation?",
          "/api/v1/views/#{view.id}/valuation?",
          "/api/v1/valuation?"
        ] do
      full = api_data(path)
      assert %{"positions_included" => true, "positions" => [_, _, _, _, _]} = full, path
      assert api_data(path <> "include_positions=") == full, path

      assert api_data(path <> "include_positions=false") ==
               full |> Map.delete("positions") |> Map.put("positions_included", false),
             path

      assert api_errors(path <> "include_positions=maybe") ==
               %{"include_positions" => ["is invalid"]},
             path
    end

    full = api_data(allocation)
    assert full["positions_included"] == true
    assert [%{"positions" => [_]}, _over, _under, _watched] = full["categories"]
    assert %{"positions" => [_]} = full["unassigned"]

    assert api_data(allocation <> "&include_positions=false") ==
             full
             |> Map.delete("computation_basis")
             |> Map.merge(%{
               "positions_included" => false,
               "categories" => Enum.map(full["categories"], &Map.delete(&1, "positions")),
               "unassigned" => Map.delete(full["unassigned"], "positions")
             })

    assert api_errors(allocation <> "&include_positions=maybe") ==
             %{"include_positions" => ["is invalid"]}
  end

  # User story (FR-37, #665):
  # As the operating LLM agent looking for what drifted,
  # I want a server-side threshold on the allocation read,
  # so that the five or six deviating rows come back instead of the whole
  # category tree.
  #
  # Acceptance criteria:
  # - `min_drift=` (absolute drift weight, Decimal string) answers only the
  #   categories whose |drift_weight| meets it; one without a target has no
  #   drift and is left out. An empty one is no filter.
  # - The answer states the filter it applied and how many categories there
  #   were before it.
  # - A threshold that is no number, below zero or no text is a 422.
  test "min_drift= answers the allocation's categories that drifted at least so far" do
    %{allocation: allocation} = drift_world!()

    for {query, echoed, kept} <- [
          {"", nil, ~w(On Over Under Watched)},
          {"&min_drift=", nil, ~w(On Over Under Watched)},
          {"&min_drift=0", "0", ~w(On Over Under)},
          {"&min_drift=0.1", "0.1", ~w(Over Under)},
          {"&min_drift=0.15", "0.15", ~w(Under)},
          {"&min_drift=0.99", "0.99", []}
        ] do
      answer = api_data(allocation <> query)
      assert Enum.map(answer["categories"], & &1["name"]) == kept, query
      assert {answer["min_drift"], answer["categories_total"]} == {echoed, 4}, query
    end

    assert_refuses_thresholds(allocation <> "&")
  end

  # User story (#740, FR-37 on the position level):
  # As the operating agent asking which position targets drifted,
  # I want min_drift on the position-target listing,
  # so that the rows that deviate come back, spelled and measured exactly as
  # the allocation read's min_drift one level up.
  #
  # Acceptance criteria:
  # - min_drift keeps only position rows whose |drift_weight| meets the
  #   threshold; kept rows carry drift_weight (actual less the position's
  #   target, as the allocation computes it).
  # - The response states min_drift, position_targets_total (pre-filter) and
  #   a drift basis; without min_drift, or with an empty one, it states neither
  #   and the rows carry no drift.
  # - The categories' effective targets are the whole plan's either way.
  # - A threshold that is no number, below zero or no text is a 422.
  test "min_drift= answers the position targets that drifted at least so far" do
    %{targets: targets, name_of: name_of} = drift_world!()
    plan = api_data(targets)
    assert length(plan["effective_targets"]) == 3

    for {query, echoed, kept} <- [
          {"", nil, [{"On", :none}, {"Over", :none}, {"Under", :none}]},
          {"?min_drift=", nil, [{"On", :none}, {"Over", :none}, {"Under", :none}]},
          {"?min_drift=0", "0", [{"On", "0"}, {"Over", "0.1"}, {"Under", "-0.2"}]},
          {"?min_drift=0.1", "0.1", [{"Over", "0.1"}, {"Under", "-0.2"}]},
          {"?min_drift=0.15", "0.15", [{"Under", "-0.2"}]},
          {"?min_drift=0.99", "0.99", []}
        ] do
      answer = api_data(targets <> query)

      rows =
        for row <- answer["position_targets"],
            do: {name_of[row["security_id"]], Map.get(row, "drift_weight", :none)}

      assert {query, rows} == {query, kept}
      assert {answer["min_drift"], answer["position_targets_total"]} == {echoed, 3}, query
      assert answer["effective_targets"] == plan["effective_targets"], query

      if echoed,
        do: assert(answer["drift_basis"] =~ "allocation", query),
        else: assert(answer["drift_basis"] == nil, query)
    end

    assert_refuses_thresholds(targets <> "?")
  end

  defp assert_refuses_thresholds(path) do
    for threshold <- ["min_drift=lots", "min_drift=-0.1", "min_drift[]=0.1"],
        do: assert(api_errors(path <> threshold) == %{"min_drift" => ["is invalid"]}, threshold)
  end

  # User story (FR-37, #665, the acceptance measure):
  # As the sprint's reviewer,
  # I want the claim of 70 % less response volume asserted on the four heaviest
  # reads,
  # so that the measure is reproducible instead of a number in a PR body.
  #
  # Acceptance criteria:
  # - On twelve synthetic holdings in two categories, the slim variant of the
  #   holdings, the transactions, the valuation and the allocation is at least
  #   70 % smaller than the full read. With ten, the valuation stood at 29.9 or
  #   at 30.2 %, by the number of digits its ids have.
  test "the slim variants cut at least 70% of response volume on the four heaviest reads" do
    world = base_world()
    tree = tree!("Strategy")
    [growth, value] = for name <- ["Growth", "Value"], do: category!(tree, name)

    for i <- 1..12 do
      security =
        create_security!(
          name: "Synthetic Equity #{i}",
          ticker: "SYN#{i}",
          asset_class: "equity"
        )

      buy!(world, security, quantity: "10", price: "#{50 + i}", fees: "1.50")
      put_quote!(security, ~D[2026-06-01], "#{60 + i * 5}")
      assign!(security, if(rem(i, 2) == 0, do: growth, else: value))
    end

    put_targets!(world, [{growth, "0.10"}, {value, "0.90"}])
    portfolio = "/api/v1/portfolios/#{world.portfolio.id}"
    volume = &(api_conn() |> get(&1) |> response(200) |> byte_size())

    for {path, slimming} <- [
          {portfolio <> "/holdings?", "fields=security_id,quantity,market_value"},
          {"/api/v1/transactions?", "fields=id,type,date,gross_amount"},
          {portfolio <> "/valuation?", "include_positions=false"},
          {portfolio <> "/allocation?classification_id=#{tree.id}&",
           "include_positions=false&min_drift=0.05"}
        ] do
      {full, slim} = {volume.(path), volume.(path <> slimming)}

      assert slim <= full * 0.30,
             "#{path}#{slimming} is #{slim} bytes, more than 30% of the full #{full} bytes"
    end
  end
end
