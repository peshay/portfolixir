defmodule Portfolixir.Catalog.SecurityTest do
  # What a caller may write of a security: identifiers, lengths and the halving
  # chain, not what a provider stated. Every name and identifier is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security

  defp new(attrs),
    do: Security.changeset(%Security{}, Map.merge(%{name: "S", currency_code: "EUR"}, attrs))

  # User story (#763, #888, F31; security review 2026-10-12, H57):
  # As an operator whose tickers and provider ids travel in a provider's
  # request path,
  # I want one refused when it carries whitespace or URL syntax or is made
  # only of dots,
  # so that a mistyped or imported value can never reach a provider as
  # anything but a symbol, nor wait in my catalog for the next sync.
  #
  # Acceptance criteria:
  # - Real shapes pass.
  # - `ticker_valid?/1`, the rule for a writer that decides before it writes,
  #   answers as the changeset does.
  test "a ticker or a provider id that could change a request path is refused" do
    for value <- ["XMPL-B", "^GXMPL", "EURUSD=X", "VMR.DE", "0000.HK", "vmr.de", "..a"] do
      assert {value, errors_on(new(%{ticker_symbol: value}))} == {value, %{}}
      assert {value, errors_on(new(%{online_id: value}))} == {value, %{}}
      assert Security.ticker_valid?(value), value
    end

    for value <- ["A B", "A/B", "A?B", "A#B", "A%2FB", ".", "..", "..."] do
      assert {value, errors_on(new(%{ticker_symbol: value, online_id: value}))} ==
               {value,
                %{ticker_symbol: ["is not a ticker symbol"], online_id: ["is not a provider id"]}}

      refute Security.ticker_valid?(value), value
    end

    # A security may have no ticker; as one, no value and no text are none.
    for value <- ["", nil, 42], do: refute(Security.ticker_valid?(value), inspect(value))
  end

  # User story (E25 S3, F29):
  # As an operator,
  # I want a security's name, identifiers and quote-feed URLs held to a
  # length their columns store,
  # so that an over-long value is a field error, not a failed write.
  test "a text is as long as its column holds, counted in characters" do
    for {field, character, longest, message} <- [
          {:name, "Ä", 255, "should be at most 255 character(s)"},
          {:feed_url, "Ä", 255, "should be at most 255 character(s)"},
          {:latest_feed_url, "Ä", 255, "should be at most 255 character(s)"},
          {:ticker_symbol, "A", 64, "is not a ticker symbol"},
          {:online_id, "a", 128, "is not a provider id"}
        ] do
      fits = String.duplicate(character, longest)
      assert {field, errors_on(new(%{field => fits}))} == {field, %{}}
      long = new(%{field => fits <> character})
      assert {field, errors_on(long)} == {field, %{field => [message]}}
    end

    assert Security.ticker_valid?(String.duplicate("A", 64))
    refute Security.ticker_valid?(String.duplicate("A", 65))
  end

  # User story (#1415):
  # As the operator whose agent sends a security back with a field emptied,
  # I want the currency the quote sync stored left alone,
  # so that no caller clears what a provider stated.
  test "a caller's null clears no provider currency the sync stored" do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{name: "Stated Line", currency_code: "EUR"})

    read_at = ~U[2026-11-09 08:15:00Z]
    sync = Actor.system_job("quote_sync")
    {:ok, stated} = Catalog.put_provider_currency(sync, security, "USD", read_at)

    {:ok, _updated} =
      Catalog.update_security(Actor.api_token_rw("agent"), stated, %{
        "note" => "cleared?",
        "provider_currency" => nil,
        "provider_currency_at" => nil
      })

    assert %{note: "cleared?", provider_currency: "USD", provider_currency_at: ^read_at} =
             Repo.reload!(security)
  end

  # User story (ADR-0059 §4; Sprint 29 H1, FR-58):
  # As the operator or the agent who knows which chain a coin lives on,
  # I want to bind a security to a registered chain through its update, and
  # to clear the binding again,
  # so that the halvings it gets are the ones of the chain I chose.
  #
  # Acceptance criteria:
  # - halving_chain takes a registered chain by its name or its atom, and nil
  #   clears it; each write is one journaled security update whose before and
  #   after name the chain.
  # - An unknown chain ("zcash") is a field error on halving_chain and writes
  #   nothing.
  # - Nothing binds by itself: a security whose provider id is "bitcoin"
  #   stays unbound.
  test "a halving chain is bound, rebound and cleared by journaled updates, never guessed" do
    agent = Actor.api_token_rw("synthetic-agent")

    {:ok, coin} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Coin H1",
        currency_code: "EUR",
        asset_class: "crypto",
        provider: "coingecko",
        online_id: "bitcoin",
        ticker_symbol: "BTC"
      })

    assert coin.halving_chain == nil
    mark = journal_mark()

    {:ok, bound} = Catalog.update_security(agent, coin, %{"halving_chain" => "bitcoin"})
    assert bound.halving_chain == :bitcoin

    {:ok, rebound} = Catalog.update_security(agent, bound, %{halving_chain: :litecoin})
    assert rebound.halving_chain == :litecoin

    assert {:error, changeset} =
             Catalog.update_security(agent, rebound, %{"halving_chain" => "zcash"})

    assert errors_on(changeset) == %{halving_chain: ["is not a registered chain"]}

    {:ok, cleared} = Catalog.update_security(agent, rebound, %{"halving_chain" => nil})
    assert cleared.halving_chain == nil
    assert Catalog.get_security(coin.id).halving_chain == nil

    assert Enum.map(entries_since(mark), fn entry ->
             {entry.operation, entry.before["halving_chain"], entry.after["halving_chain"]}
           end) == [
             {:update, nil, "bitcoin"},
             {:update, "bitcoin", "litecoin"},
             {:update, "litecoin", nil}
           ]
  end
end
