defmodule Portfolixir.Catalog.QuotesTest do
  use Portfolixir.DataCase, async: true

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quote, as: SecurityQuote
  alias Portfolixir.Catalog.Quotes

  # User story:
  # As a local portfolio maintainer,
  # I want quote upserts to be idempotent per (security, date),
  # so that repeated background syncs never duplicate or corrupt the history.
  #
  # Acceptance criteria:
  # - `upsert_many/2` inserts new rows and overwrites the close of existing
  #   rows for the same `(security_id, date)`.
  # - Subsequent syncs from a different source overwrite the previous value
  #   and update `source`.

  defp security_fixture(attrs \\ %{}) do
    base =
      Enum.into(attrs, %{name: "Test Security", currency_code: "USD"})

    {:ok, security} = Catalog.create_security(Portfolixir.Actor.owner_ui(), base)
    security
  end

  defp insert_quote(security, date, close, source \\ "auto") do
    %SecurityQuote{}
    |> SecurityQuote.changeset(%{
      security_id: security.id,
      date: date,
      close: close,
      source: source
    })
    |> Repo.insert!()
  end

  describe "latest/1" do
    test "returns the most recent quote by date" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-01], "100.00")
      latest = insert_quote(sec, ~D[2026-05-15], "120.00")
      insert_quote(sec, ~D[2026-04-01], "80.00")

      assert %SecurityQuote{id: id} = Quotes.latest(sec.id)
      assert id == latest.id
    end

    test "returns nil when no quotes exist" do
      sec = security_fixture()
      assert Quotes.latest(sec.id) == nil
    end
  end

  describe "latest_two/1" do
    test "returns the two most recent quotes in descending date order" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-13], "100")
      insert_quote(sec, ~D[2026-05-14], "110")
      insert_quote(sec, ~D[2026-05-15], "120")

      assert [%SecurityQuote{date: ~D[2026-05-15]}, %SecurityQuote{date: ~D[2026-05-14]}] =
               Quotes.latest_two(sec.id)
    end

    test "returns a single-element list when only one quote exists" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-15], "120")
      assert [%SecurityQuote{date: ~D[2026-05-15]}] = Quotes.latest_two(sec.id)
    end
  end

  describe "at_or_before/2" do
    test "returns the closest quote on or before the requested date" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-01], "100")
      insert_quote(sec, ~D[2026-05-10], "110")

      assert %SecurityQuote{date: ~D[2026-05-10]} =
               Quotes.at_or_before(sec.id, ~D[2026-05-12])

      assert %SecurityQuote{date: ~D[2026-05-01]} =
               Quotes.at_or_before(sec.id, ~D[2026-05-05])
    end

    test "returns nil when no quote precedes the requested date" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-10], "110")
      assert Quotes.at_or_before(sec.id, ~D[2026-04-01]) == nil
    end
  end

  describe "range/3" do
    test "returns quotes within [from, to] in ascending date order" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-04-01], "80")
      insert_quote(sec, ~D[2026-05-01], "100")
      insert_quote(sec, ~D[2026-05-15], "120")
      insert_quote(sec, ~D[2026-06-01], "130")

      dates =
        Quotes.range(sec.id, ~D[2026-05-01], ~D[2026-05-31])
        |> Enum.map(& &1.date)

      assert dates == [~D[2026-05-01], ~D[2026-05-15]]
    end
  end

  describe "upsert_many/2" do
    test "inserts new quotes and is idempotent for repeated runs" do
      sec = security_fixture()

      rows = [
        %{date: ~D[2026-05-15], close: Decimal.new("123.45"), source: "coingecko"},
        %{date: ~D[2026-05-14], close: Decimal.new("120.10"), source: "coingecko"}
      ]

      assert {:ok, 2} = Quotes.upsert_many(sec.id, rows)
      assert {:ok, 2} = Quotes.upsert_many(sec.id, rows)

      assert length(Quotes.range(sec.id, ~D[2020-01-01], ~D[2030-01-01])) == 2
    end

    # User story:
    # As an operator whose provider serves decades of daily closes for one
    # security,
    # I want the whole history stored in one sync,
    # so that a long history is not the one thing the sync cannot store.
    #
    # Acceptance criteria:
    # - A history one row longer than a single INSERT can bind (65,535
    #   parameters, six a row) is stored whole and reported with its count.
    test "stores a history longer than one INSERT can bind" do
      sec = security_fixture()

      rows =
        for back <- 1..10_923 do
          %{date: Date.add(~D[2026-05-15], -back), close: "#{back}.5", source: "coingecko"}
        end

      assert {:ok, 10_923, 0} = Quotes.upsert_many(sec.id, rows, protect_manual: true)

      assert Repo.aggregate(where(SecurityQuote, security_id: ^sec.id), :count) == 10_923
    end

    test "overwrites the close and source on conflict" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-15], "100", "manual")

      {:ok, 1} =
        Quotes.upsert_many(sec.id, [
          %{date: ~D[2026-05-15], close: Decimal.new("125"), source: "coingecko"}
        ])

      latest = Quotes.latest(sec.id)
      assert Decimal.equal?(latest.close, Decimal.new("125"))
      assert latest.source == "coingecko"
    end

    # User story:
    # As a local portfolio maintainer,
    # I want the background sync's upserts to leave my hand-entered quotes
    # untouched,
    # so that a manual correction is never silently replaced by provider data.
    #
    # Acceptance criteria:
    # - With `protect_manual: true`, an existing row whose stored source is
    #   "manual" keeps its close and source, and the skipped count is
    #   reported alongside the upserted count.
    # - Non-manual rows are still inserted or replaced as before.
    test "protect_manual: true skips existing manual rows and reports the count" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-15], "100", "manual")
      insert_quote(sec, ~D[2026-05-14], "90", "coingecko")

      assert {:ok, 2, 1} =
               Quotes.upsert_many(
                 sec.id,
                 [
                   %{date: ~D[2026-05-15], close: Decimal.new("125"), source: "coingecko"},
                   %{date: ~D[2026-05-14], close: Decimal.new("95"), source: "coingecko"},
                   %{date: ~D[2026-05-13], close: Decimal.new("85"), source: "coingecko"}
                 ],
                 protect_manual: true
               )

      by_date =
        Quotes.range(sec.id, ~D[2026-01-01], ~D[2026-12-31])
        |> Map.new(&{&1.date, &1})

      assert Decimal.equal?(by_date[~D[2026-05-15]].close, Decimal.new("100"))
      assert by_date[~D[2026-05-15]].source == "manual"
      assert Decimal.equal?(by_date[~D[2026-05-14]].close, Decimal.new("95"))
      assert Decimal.equal?(by_date[~D[2026-05-13]].close, Decimal.new("85"))
    end

    test "a manual upsert without protect_manual still overwrites provider rows" do
      sec = security_fixture()
      insert_quote(sec, ~D[2026-05-15], "125", "coingecko")

      {:ok, 1} =
        Quotes.upsert_many(sec.id, [
          %{date: ~D[2026-05-15], close: Decimal.new("111"), source: "manual"}
        ])

      latest = Quotes.latest(sec.id)
      assert Decimal.equal?(latest.close, Decimal.new("111"))
      assert latest.source == "manual"
    end

    test "rejects rows with invalid sources" do
      sec = security_fixture()

      assert {:error, _} =
               Quotes.upsert_many(sec.id, [
                 %{date: ~D[2026-05-15], close: Decimal.new("100"), source: "rumour"}
               ])
    end
  end
end
