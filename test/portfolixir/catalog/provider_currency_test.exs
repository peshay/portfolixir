defmodule Portfolixir.Catalog.ProviderCurrencyTest do
  # The currency a provider stated for a security's series, and its one
  # writer (#1415): what `Catalog.put_provider_currency/4` stores, and that no
  # other write of the catalog does. Which code calls it is held by
  # test/invariants/provider_currency_writers_test.exs, what the set of
  # mismatches makes of it by data_quality_currency_mismatch_test.exs, and
  # what a merge does with it by security_merge_identity_test.exs. Every name
  # and value is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.StubPlug, only: [recorded: 1, send_json: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Catalog.Security

  @read_at ~U[2026-11-09 08:15:00Z]
  @later ~U[2026-11-09 14:15:00Z]

  # User story:
  # As the maintainer of the provider-currency column,
  # I want no catalog write but the quote sync's to set it,
  # so that the set's answer is always what a provider stated, never what a
  # caller, a form or an import typed.
  #
  # Acceptance criteria:
  # - `create_security/2` and `update_security/3` with `provider_currency`
  #   and `provider_currency_at` among their attributes leave both null; the
  #   other attributes of the same write land.
  test "create and update never write the provider currency from a caller's attributes" do
    {:ok, created} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Typed Line",
        currency_code: "EUR",
        provider_currency: "USD",
        provider_currency_at: @read_at
      })

    assert %{name: "Typed Line", provider_currency: nil, provider_currency_at: nil} =
             Repo.reload!(created)

    {:ok, _updated} =
      Catalog.update_security(Actor.owner_ui(), created, %{
        "name" => "Typed Line renamed",
        "provider_currency" => "GBp",
        "provider_currency_at" => DateTime.to_iso8601(@read_at)
      })

    assert %{name: "Typed Line renamed", provider_currency: nil, provider_currency_at: nil} =
             Repo.reload!(created)
  end

  # User story:
  # As the maintainer of the one writer,
  # I want it to change the two columns and nothing else, whatever struct its
  # caller hands it,
  # so that a sync never writes back what it read before it asked the
  # provider.
  #
  # Acceptance criteria:
  # - The changeset's changes are exactly `provider_currency` and
  #   `provider_currency_at`.
  # - A caller's struct with a dirty name and currency writes neither: the
  #   write builds on the row it locked, and is journaled under the sync.
  test "the writer changes the two columns alone, whatever struct it is handed" do
    security = create_security!(name: "Pinned Line")
    changeset = Security.provider_currency_changeset(security, "USD", @read_at)

    assert changeset.changes == %{provider_currency: "USD", provider_currency_at: @read_at}

    dirty = %{security | name: "Changed since", currency_code: "USD", is_benchmark: true}
    mark = journal_mark()
    {:ok, _written} = state(dirty, "USD", @read_at)

    assert Repo.reload!(security) == %{
             security
             | provider_currency: "USD",
               provider_currency_at: @read_at,
               updated_at: Repo.reload!(security).updated_at
           }

    assert [%{operation: :update, actor_label: "quote_sync"}] = entries_since(mark)
  end

  # User story:
  # As the operator whose provider's answer is foreign text,
  # I want only a three-letter code stored, kept as written,
  # so that the set and its clause never carry control characters, symbols
  # or an unbounded string, and a minor unit stays apart from its major.
  #
  # Acceptance criteria:
  # - A value with a space, a symbol, an invisible character, a newline, four
  #   letters or none, or letters outside ASCII is a changeset error; nothing
  #   is stored or journaled.
  # - `GBp` and `usd` are stored as written.
  test "only three ASCII letters are stored, in the case the provider wrote" do
    security = create_security!(name: "Foreign Line")
    mark = journal_mark()

    for value <- [
          "US D",
          "€€€",
          "US" <> <<0x200B::utf8>> <> "D",
          "USD\n",
          "USDX",
          "",
          "U$D",
          "ＵＳＤ"
        ] do
      assert {^value, {:error, %Ecto.Changeset{errors: [{:provider_currency, _} | _]}}} =
               {value, state(security, value, @read_at)}
    end

    assert Repo.reload!(security).provider_currency == nil
    assert entries_since(mark) == []

    for value <- ["GBp", "usd"] do
      assert {:ok, %{provider_currency: ^value}} = state(security, value, @read_at)
      assert Repo.reload!(security).provider_currency == value
    end
  end

  # User story:
  # As the operator reading the set of mismatches,
  # I want a provider that now states something unstorable named per
  # security, and what it stated before left standing,
  # so that a sync refused for a malformed currency is not silent and does
  # not undo a good read.
  #
  # Acceptance criteria:
  # - A security whose provider stated its own currency, then a malformed
  #   one, is refused by the sync under `{:invalid_currency, _}`, which the
  #   log names, and the earlier read and its time stay.
  test "a malformed stated currency is refused by the sync; the earlier read stands" do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Garbled Line",
        currency_code: "EUR",
        ticker_symbol: "GRBL",
        provider: "manual"
      })

    assert {%{status: :ok}, _log} = sync(security, "EUR")

    assert %{provider_currency: "EUR", provider_currency_at: %DateTime{}} =
             read = Repo.reload!(security)

    assert {%{status: :error, reason: {:invalid_currency, _value}}, log} = sync(security, "€€€")
    assert log =~ "invalid_currency"
    assert Repo.reload!(security) == read
  end

  # User story:
  # As the maintainer of the writer's promise ("written only when the
  # currency differs from the one stored under the row's lock"),
  # I want the comparison to be with the stored row, not the caller's struct,
  # so that a sync holding a struct loaded before another sync's write
  # still records what its provider stated.
  #
  # Acceptance criteria:
  # - With `GBp` stored after the caller loaded its struct (which read
  #   `USD`), a later read of `USD` replaces it and moves the time.
  # - A read equal to the stored row writes nothing and journals nothing,
  #   whatever the caller's struct holds.
  test "a read is compared with the stored row, not with the caller's struct" do
    security = create_security!(name: "Stale Line", currency: "GBP")
    {:ok, loaded} = state(security, "USD", @read_at)
    {:ok, _other_sync} = state(security, "GBp", ~U[2026-11-09 10:00:00Z])

    assert {:ok, %{provider_currency: "USD", provider_currency_at: @later}} =
             state(loaded, "USD", @later)

    assert %{provider_currency: "USD", provider_currency_at: @later} =
             stored = Repo.reload!(security)

    mark = journal_mark()

    assert {:ok, %{provider_currency: "USD", provider_currency_at: @later}} =
             state(security, "USD", ~U[2026-11-09 18:00:00Z])

    assert entries_since(mark) == []
    assert Repo.reload!(security) == stored
  end

  # User story:
  # As the maintainer of the writer,
  # I want a write for a security deleted since its caller read it to answer
  # not_found and write nothing,
  # so that a sync or a merge racing a delete is named, not crashed or
  # journaled.
  #
  # Acceptance criteria:
  # - `put_provider_currency/4` on a deleted security answers
  #   `{:error, :not_found}`; no journal entry is written for it.
  test "the writer answers not_found for a security deleted since it was read" do
    security = create_security!(name: "Gone Line")
    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), security)
    mark = journal_mark()

    assert state(security, "USD", @read_at) == {:error, :not_found}
    assert entries_since(mark) == []
  end

  # What the quote sync writes after a read of the provider.
  defp state(security, currency, read_at),
    do: Catalog.put_provider_currency(Actor.system_job("quote_sync"), security, currency, read_at)

  # A sync whose provider answers one close in `currency`; its result and log.
  defp sync(security, currency) do
    chart = %{
      "meta" => %{"currency" => currency},
      "timestamp" => [1_715_001_600],
      "indicators" => %{"quote" => [%{"close" => [100.10]}]}
    }

    answer = &send_json(&1, %{"chart" => %{"result" => [chart]}})

    ExUnit.CaptureLog.with_log(fn ->
      QuoteSync.sync_security(Repo.reload!(security),
        adapter_for: %{"manual" => Yahoo},
        req: recorded(answer)
      )
    end)
  end
end
