defmodule PortfolixirWeb.ApiV1SecurityHalvingChainTest do
  # ADR-0059 §4, §11 (Sprint 29 H1, FR-58): a security's halving_chain over
  # the securities routes. The MCP tool is portfolixir.securities.update.
  # Every name and identifier is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_request: 2, api_request: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Knowledge.Events

  defp coin!(name, chain \\ nil) do
    coin = create_security!(name: name, ticker: nil, asset_class: "crypto")
    {:ok, coin} = Catalog.update_security(Actor.owner_ui(), coin, %{halving_chain: chain})
    coin
  end

  defp patch_security(id, security),
    do: api_request(:patch, "/api/v1/securities/#{id}", %{"security" => security})

  # User story (ADR-0059 §4, §11):
  # As the agent that knows which chain a coin lives on,
  # I want to bind a security to a registered chain with securities.update,
  # read the binding back on every security read, and clear it with null,
  # so that the operator's screen and my reads agree on what is bound.
  #
  # Acceptance criteria:
  # - PATCH with halving_chain "bitcoin" answers 200 with data.halving_chain
  #   "bitcoin"; GET /securities/:id and ?fields=halving_chain read it.
  # - An unknown chain ("zcash", a number) answers 422 naming halving_chain
  #   and writes nothing; null clears it.
  test "binds, reads, refuses and clears a halving chain" do
    id = coin!("Coin API").id
    assert %{"halving_chain" => nil} = api_data("/api/v1/securities/#{id}")

    assert %{"data" => %{"halving_chain" => "bitcoin"}} =
             id |> patch_security(%{"halving_chain" => "bitcoin"}) |> json_response(200)

    assert %{"halving_chain" => "bitcoin"} = api_data("/api/v1/securities/#{id}")

    assert %{"id" => id, "halving_chain" => "bitcoin"} in api_data(
             "/api/v1/securities?fields=id,halving_chain"
           )

    for bad <- ["zcash", "Bitcoin", 7] do
      answer = id |> patch_security(%{"halving_chain" => bad}) |> json_response(422)
      assert %{"errors" => %{"halving_chain" => [_ | _]}} = answer, inspect(bad)
    end

    assert Catalog.get_security(id).halving_chain == :bitcoin

    assert %{"data" => %{"halving_chain" => nil}} =
             id |> patch_security(%{"halving_chain" => nil}) |> json_response(200)
  end

  defp post_event(security_id, event),
    do: api_request(:post, "/api/v1/securities/#{security_id}/events", %{"event" => event})

  defp halving(height) do
    %{
      "kind" => "halving",
      "chain_height" => height,
      "date" => "2019-08-05",
      "timing" => "exact",
      "confirmed" => true,
      "source_quality" => "primary"
    }
  end

  # User story (ADR-0048's amendment of 2026-11-12, items 1 to 4):
  # As the agent recording a halving through the API,
  # I want a halving refused with a code that names why when the security
  # is unbound or bound to a chain the app reads itself, and stored with its
  # chain_height otherwise,
  # so that I know whether to bind first or to leave it to the chain.
  #
  # Acceptance criteria:
  # - On an unbound security: 422 errors.code "no_halving_chain".
  # - On a litecoin-bound security: 201 with kind "halving" and chain_height
  #   840000; a height that is no halving of litecoin is 422 naming
  #   chain_height.
  # - On a bitcoin-bound security: create, update and delete of a halving
  #   answer 422 errors.code "halving_from_chain" with errors.chain
  #   "bitcoin", and the stored row is unchanged.
  test "a halving over the events routes: no chain, a hand-written chain, the chain's own" do
    unbound = coin!("Coin Unbound")

    assert %{"errors" => %{"code" => "no_halving_chain", "kind" => [_]}} =
             unbound.id |> post_event(halving(840_000)) |> json_response(422)

    litecoin = coin!("Coin Litecoin", :litecoin)

    assert %{"data" => %{"kind" => "halving", "chain_height" => 840_000}} =
             litecoin.id |> post_event(halving(840_000)) |> json_response(201)

    assert %{"errors" => %{"chain_height" => [message]}} =
             litecoin.id |> post_event(halving(420_000)) |> json_response(422)

    assert message =~ "litecoin"

    bitcoin = coin!("Coin Bitcoin", :bitcoin)

    {:ok, event} =
      Events.put_chain_halving(Actor.system_job("chain_read"), bitcoin.id, :bitcoin, 840_000, %{
        date: ~D[2024-04-20],
        timing: :exact,
        confirmed: true,
        source_quality: :primary
      })

    path = "/api/v1/security_events/#{event.id}"

    for {write, answer} <- [
          create: post_event(bitcoin.id, halving(840_000)),
          update: api_request(:patch, path, %{"event" => %{"note" => "by hand"}}),
          delete: api_request(:delete, path)
        ] do
      assert %{"errors" => %{"code" => "halving_from_chain", "chain" => "bitcoin"}} =
               json_response(answer, 422),
             "#{write}"
    end

    assert Events.get_event(event.id) == event
  end

  # User story (ADR-0059 §4):
  # As the agent that rebinds a coin to another chain,
  # I want the answer to count the halving events the rebinding deleted,
  # so that I know what my write removed without a second read.
  #
  # Acceptance criteria:
  # - A PATCH that sends halving_chain answers halving_events_deleted beside
  #   data: 0 when the chain stays, the number deleted when it changes.
  # - A PATCH without halving_chain carries no such key.
  test "a rebinding counts the halving events it deleted" do
    id = coin!("Coin Rebound", :litecoin).id

    for height <- [840_000, 1_680_000],
        do: id |> post_event(halving(height)) |> json_response(201)

    assert %{"halving_events_deleted" => 0, "data" => %{"halving_chain" => "litecoin"}} =
             id |> patch_security(%{"halving_chain" => "litecoin"}) |> json_response(200)

    assert %{"halving_events_deleted" => 2, "data" => %{"halving_chain" => "bitcoin_cash"}} =
             id |> patch_security(%{"halving_chain" => "bitcoin_cash"}) |> json_response(200)

    refute id
           |> patch_security(%{"note" => "Synthetic."})
           |> json_response(200)
           |> Map.has_key?("halving_events_deleted")
  end
end
