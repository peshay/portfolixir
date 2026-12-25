defmodule Portfolixir.Catalog.QuotesTest do
  # Stored closes as they are: the reads, the sync's writer, the journaled
  # writer a person or an agent uses, and what the release of manual quotes
  # reads. Who may call the two writers outside the journal is in
  # `test/invariants/quote_writers_test.exs`, closes read across a split in
  # `quotes_split_adjustment_test.exs`. Names, closes and dates are synthetic.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 4, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quote
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.QuoteSync.Fake
  alias Portfolixir.Journal

  @agent Actor.api_token_rw("agent")

  setup do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Northwind Harbour Holdings",
        currency_code: "EUR",
        ticker_symbol: "NWH",
        provider: "coingecko",
        online_id: "northwind-harbour"
      })

    %{security: security}
  end

  describe "the reads" do
    # Another security's quotes, which none of them may answer.
    setup do
      other = create_security!(name: "Meridian ETF", ticker: nil)
      put_quotes!(other, [{~D[2026-04-01], "7"}, {~D[2026-05-10], "8"}, {~D[2026-05-20], "9"}])
      :ok
    end

    test "the latest quote is the newest by date, in whatever order they came",
         %{security: security} do
      assert Quotes.latest(security.id) == nil

      put_quotes!(security, [
        {~D[2026-05-01], "100"},
        {~D[2026-05-15], "120"},
        {~D[2026-04-01], "80"}
      ])

      assert row(Quotes.latest(security.id)) == {~D[2026-05-15], "120", "manual"}
    end

    test "the latest two come newest first, one alone where one is stored",
         %{security: security} do
      put_quotes!(security, [{~D[2026-05-14], "110"}])
      assert Enum.map(Quotes.latest_two(security.id), & &1.date) == [~D[2026-05-14]]

      put_quotes!(security, [{~D[2026-05-13], "100"}, {~D[2026-05-15], "120"}])

      assert Enum.map(Quotes.latest_two(security.id), & &1.date) ==
               [~D[2026-05-15], ~D[2026-05-14]]
    end

    test "the quote standing for a day is the closest one on or before it",
         %{security: security} do
      put_quotes!(security, [{~D[2026-05-01], "100"}, {~D[2026-05-10], "110"}])

      rows = [
        {"before the first quote", ~D[2026-04-30], nil},
        {"on the first quote's day", ~D[2026-05-01], ~D[2026-05-01]},
        {"between the two", ~D[2026-05-09], ~D[2026-05-01]},
        {"on the second quote's day", ~D[2026-05-10], ~D[2026-05-10]},
        {"after the last", ~D[2026-05-12], ~D[2026-05-10]}
      ]

      found =
        for {name, day, _expected} <- rows do
          standing = Quotes.at_or_before(security.id, day)
          {name, day, standing && standing.date}
        end

      assert found == rows
    end

    # User story (#1473, ADR-0051's amendment of 2026-11-21):
    # As a local portfolio maintainer,
    # I want a stored close of 0 or below read as no price,
    # so that a feed's placeholder never values a position.
    #
    # Acceptance criteria:
    # - The latest quote passes over it unless told otherwise; the quote
    #   standing for a day and a range do where they are asked for prices.
    # - The stored decimal decides: 0.000001 is a price, -0.000001 is none.
    # - A range's limit counts the prices, not the closes passed over.
    test "a close of zero or below is no price", %{security: security} do
      {first, last} = {~D[2026-05-20], ~D[2026-05-24]}
      closes = ["90", "0", "0.000001", "-0.000001", "0"]

      for {day, close} <- Enum.zip(Date.range(first, last), closes),
          do: store_close!(security, day, close)

      days = fn opts -> Enum.map(Quotes.range(security.id, first, last, opts), & &1.date.day) end

      assert Quotes.latest(security.id).date.day == 22
      assert Quotes.latest(security.id, positive: false).date.day == 24

      assert Quotes.at_or_before(security.id, last).date.day == 24
      assert Quotes.at_or_before(security.id, last, positive: true).date.day == 22

      assert days.([]) == [20, 21, 22, 23, 24]
      assert days.(positive: true) == [20, 22]
      assert days.(positive: true, limit: 1) == [22]
    end

    # User story (#1473, ADR-0051's amendment of 2026-11-21):
    # As the code that prices a position from the stored closes,
    # I want every read of a latest close to pass over a close of 0 or below,
    # so that a feed's placeholder prices nothing, whichever read is asked.
    #
    # Acceptance criteria:
    # - For one security or several, as stored or adjusted for splits, the
    #   latest close is the last positive one; a security without one is absent.
    # - `positive: false` serves the stored newest row, for a surface that
    #   lists stored rows as they are.
    test "a close of zero or below is no latest close, in any read", %{security: priced} do
      placeholder = create_security!(name: "Placeholder Fund", ticker: nil)
      put_quote!(priced, ~D[2026-11-10], "10", "manual")
      store_close!(priced, ~D[2026-11-11], "-2")
      store_close!(placeholder, ~D[2026-11-11], "0")
      ids = [priced.id, placeholder.id]

      for {name, read} <- [
            {"latest/1", &Quotes.latest/1},
            {"adjusted_latest/1", &Quotes.adjusted_latest/1}
          ] do
        assert {name, read.(priced.id).date, read.(placeholder.id)} ==
                 {name, ~D[2026-11-10], nil}
      end

      for {name, read} <- [
            {"latest_by_security_ids/1", &Quotes.latest_by_security_ids/1},
            {"adjusted_latest_by_security_ids/1", &Quotes.adjusted_latest_by_security_ids/1}
          ] do
        dates = Map.new(read.(ids), fn {id, row} -> {id, row.date} end)
        assert {name, dates} == {name, %{priced.id => ~D[2026-11-10]}}
      end

      for id <- ids, do: assert(Quotes.latest(id, positive: false).date == ~D[2026-11-11])
    end

    test "a range holds both its days, ascending", %{security: security} do
      put_quotes!(security, [
        {~D[2026-06-01], "130"},
        {~D[2026-05-31], "125"},
        {~D[2026-05-15], "120"},
        {~D[2026-05-01], "100"},
        {~D[2026-04-30], "80"}
      ])

      assert Enum.map(Quotes.range(security.id, ~D[2026-05-01], ~D[2026-05-31]), & &1.date) ==
               [~D[2026-05-01], ~D[2026-05-15], ~D[2026-05-31]]
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want the sync's writes to be idempotent per security and day, and to
  # leave my hand-entered quotes alone,
  # so that repeated background syncs never duplicate or corrupt the history,
  # and a correction is never silently replaced by provider data.
  #
  # Acceptance criteria:
  # - A day keeps one row: a second write of it replaces its close and source,
  #   whichever source either has.
  # - With `protect_manual: true` a stored manual row keeps both, and the
  #   answer counts it as skipped beside the rows written.
  # - A batch with one row that is no quote stores none of its rows.
  describe "upsert_many/3" do
    test "the same rows again store nothing twice", %{security: security} do
      rows = [
        %{date: ~D[2026-05-15], close: Decimal.new("123.45"), source: "coingecko"},
        %{date: ~D[2026-05-14], close: Decimal.new("120.10"), source: "coingecko"}
      ]

      stored = [{~D[2026-05-14], "120.1", "coingecko"}, {~D[2026-05-15], "123.45", "coingecko"}]

      assert Quotes.upsert_many(security.id, rows) == {:ok, 2}
      assert stored(security) == stored
      assert Quotes.upsert_many(security.id, rows) == {:ok, 2}
      assert stored(security) == stored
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
    test "stores a history longer than one INSERT can bind", %{security: security} do
      rows =
        for back <- 1..10_923 do
          %{date: Date.add(~D[2026-05-15], -back), close: "#{back}.5", source: "coingecko"}
        end

      assert {:ok, 10_923, 0} = Quotes.upsert_many(security.id, rows, protect_manual: true)

      assert Repo.aggregate(where(Quote, security_id: ^security.id), :count) == 10_923
    end

    test "a day written again takes the new close and source", %{security: security} do
      for {day, was, now} <- [
            {~D[2026-05-13], "manual", "coingecko"},
            {~D[2026-05-14], "coingecko", "manual"}
          ] do
        put_quote!(security, day, "100", was)
        row = %{date: day, close: Decimal.new("125"), source: now}

        assert {was, Quotes.upsert_many(security.id, [row])} == {was, {:ok, 1}}
        assert {was, List.last(stored(security))} == {was, {day, "125", now}}
      end
    end

    test "protect_manual keeps the manual rows and counts them", %{security: security} do
      put_quote!(security, ~D[2026-05-15], "100", "manual")
      put_quote!(security, ~D[2026-05-14], "90", "coingecko")

      rows =
        for {day, close} <- [
              {~D[2026-05-15], "125"},
              {~D[2026-05-14], "95"},
              {~D[2026-05-13], "85"}
            ],
            do: %{date: day, close: Decimal.new(close), source: "coingecko"}

      assert Quotes.upsert_many(security.id, rows, protect_manual: true) == {:ok, 2, 1}

      assert stored(security) == [
               {~D[2026-05-13], "85", "coingecko"},
               {~D[2026-05-14], "95", "coingecko"},
               {~D[2026-05-15], "100", "manual"}
             ]
    end

    test "a row of an unknown source refuses its whole batch", %{security: security} do
      rows =
        for {day, source} <- [{~D[2026-05-14], "coingecko"}, {~D[2026-05-15], "rumour"}],
            do: %{date: day, close: Decimal.new("100"), source: source}

      assert {:error, changeset} = Quotes.upsert_many(security.id, rows)
      assert errors_on(changeset) == %{source: ["is invalid"]}
      assert stored(security) == []
    end
  end

  # E25 S6 (#891), G27 and F20 under decision T-9: every authored quote write
  # is journaled with the rows it replaced as its before-image, an authored
  # row is always stored as manual, and a manual row has a journaled way back
  # to provider data.
  describe "the authored writes and the release" do
    # User story:
    # As the operator auditing the price history the valuations stand on,
    # I want every quote an agent or a person writes to leave a journal entry
    # holding the closes it replaced,
    # so that an overwritten provider close is never lost without a trace.
    #
    # Acceptance criteria:
    # - An authored upsert over a provider row stores the row as manual and
    #   journals one `upsert` entry under the actor, with the provider's prior
    #   close and source as its before-image and the written row as its after.
    # - The answer names the replaced dates; a new date is not one of them,
    #   a provider's close entered unchanged is.
    # - A caller naming a provider source still stores a manual row.
    # - A manual close entered anew is journaled the same way.
    test "an authored upsert journals the closes it replaces", %{security: security} do
      provided = [{~D[2026-03-02], "41.1", "coingecko"}, {~D[2026-03-04], "40.9", "coingecko"}]

      assert %{status: :ok} =
               sync(security, [{~D[2026-03-02], "41.10"}, {~D[2026-03-04], "40.90"}])

      assert stored(security) == provided
      assert quote_entries(security) == []

      assert {:ok, %{upserted: 3, replaced: [~D[2026-03-02], ~D[2026-03-04]]}} =
               Catalog.upsert_quotes(@agent, security.id, [
                 %{"date" => "2026-03-02", "close" => "42.50", "source" => "coingecko"},
                 %{"date" => "2026-03-03", "close" => "42.75"},
                 %{"date" => "2026-03-04", "close" => "40.90"}
               ])

      written = [
        {~D[2026-03-02], "42.5", "manual"},
        {~D[2026-03-03], "42.75", "manual"},
        {~D[2026-03-04], "40.9", "manual"}
      ]

      assert stored(security) == written

      assert [entry] = quote_entries(security)
      assert entry.operation == :upsert
      assert {entry.actor_type, entry.actor_label} == {:api_token_rw, "agent"}
      assert entry.before["security_id"] == security.id
      assert image(entry.before) == provided
      assert image(entry.after) == written

      assert {:ok, %{upserted: 1, replaced: [~D[2026-03-03]]}} =
               Catalog.upsert_quotes(@agent, security.id, [
                 %{"date" => "2026-03-03", "close" => "43"}
               ])

      assert [again, ^entry] = quote_entries(security)
      assert image(again.before) == [{~D[2026-03-03], "42.75", "manual"}]
    end

    # User story:
    # As the operator's agent that pinned a close by hand,
    # I want to release the manual rows of a date range back to provider data,
    # journaled,
    # so that the next sync can store the provider's close again.
    #
    # Acceptance criteria:
    # - A release removes only the manual rows from the range's first day
    #   through its last, journals one
    #   `delete` entry holding them as its before-image and no after-image
    #   (ADR-0017, amendment of 2026-11-04; #1378), and names the dates.
    # - A provider row inside the range and a manual row outside it stay.
    # - After the release, a stubbed sync restores the provider close.
    test "after a release a stubbed sync restores the provider close", %{security: security} do
      assert %{status: :ok} =
               sync(security, [{~D[2026-03-02], "41.10"}, {~D[2026-03-04], "40.90"}])

      assert {:ok, %{replaced: [~D[2026-03-02]]}} =
               Catalog.upsert_quotes(@agent, security.id, [
                 %{"date" => "2026-03-01", "close" => "42.00"},
                 %{"date" => "2026-03-02", "close" => "42.50"},
                 %{"date" => "2026-03-05", "close" => "42.80"},
                 %{"date" => "2026-03-06", "close" => "43.00"}
               ])

      # Manual wins (ADR-0028): the sync leaves the pinned row alone, and says so.
      {result, log} = with_log(fn -> sync(security, [{~D[2026-03-02], "41.20"}]) end)
      assert %{status: :ok, skipped_manual: 1} = result
      assert log =~ "quote sync skipped 1 manual quote row(s) for security ##{security.id}"
      assert {~D[2026-03-02], "42.5", "manual"} in stored(security)

      assert Catalog.release_manual_quotes(
               @agent,
               security.id,
               ~D[2026-03-02],
               ~D[2026-03-05]
             ) == {:ok, %{released: [~D[2026-03-02], ~D[2026-03-05]]}}

      assert stored(security) == [
               {~D[2026-03-01], "42", "manual"},
               {~D[2026-03-04], "40.9", "coingecko"},
               {~D[2026-03-06], "43", "manual"}
             ]

      assert [release, _upsert] = quote_entries(security)
      assert release.operation == :delete

      assert image(release.before) == [
               {~D[2026-03-02], "42.5", "manual"},
               {~D[2026-03-05], "42.8", "manual"}
             ]

      assert release.after == nil

      assert %{status: :ok, skipped_manual: 0} = sync(security, [{~D[2026-03-02], "41.20"}])
      assert {~D[2026-03-02], "41.2", "coingecko"} in stored(security)
    end

    # User story:
    # As the operator reading the journal,
    # I want a quote write or a release that changes nothing to leave no entry,
    # so that the journal records changes rather than requests.
    #
    # Acceptance criteria:
    # - Re-sending a manual row with its stored close writes no entry and
    #   names no replaced date.
    # - A release over a range without manual rows writes no entry.
    test "a quote write or a release that changes nothing leaves no entry",
         %{security: security} do
      rows = [%{"date" => "2026-03-02", "close" => "42.50"}]
      unchanged = {:ok, %{upserted: 1, replaced: []}}

      assert Catalog.upsert_quotes(@agent, security.id, rows) == unchanged
      assert length(quote_entries(security)) == 1

      assert Catalog.upsert_quotes(@agent, security.id, rows) == unchanged

      assert Catalog.release_manual_quotes(
               @agent,
               security.id,
               ~D[2026-04-01],
               ~D[2026-04-30]
             ) == {:ok, %{released: []}}

      assert length(quote_entries(security)) == 1
    end
  end

  # User story (Sprint 17 V2, T-9, pick G3-A):
  # As the operator about to release manual quotes,
  # I want to know how many of a security's stored quotes are manual, from
  # when to when, and in which stretches, over the whole history, and how
  # many a chosen range holds,
  # so that I release what I mean and not only what the chart's range shows,
  # and the page shows no note where nothing is manual.
  #
  # Acceptance criteria:
  # - count, first and last cover every stored manual quote (0 and nil
  #   without one); stored_count every stored quote.
  # - A stretch is a run of manual quotes with no quote of another source
  #   between them, however many days lie between two of them: its first and
  #   last date and its count, ascending.
  # - stretches: n keeps the newest n stretches, still ascending;
  #   stretch_count counts them all.
  # - A range counts its manual quotes, both days included.
  describe "the manual quotes of a security" do
    test "are counted and listed in stretches over the whole history" do
      none = %{count: 0, first: nil, last: nil, stretch_count: 0, stretches: []}
      july = %{from: ~D[2026-06-30], to: ~D[2026-07-03], count: 3}
      september = %{from: ~D[2026-09-14], to: ~D[2026-09-16], count: 2}
      one_day = %{from: ~D[2026-09-21], to: ~D[2026-09-21], count: 1}

      mixed = %{
        "provider" => [~D[2026-06-26], ~D[2026-07-06], ~D[2026-09-11], ~D[2026-09-17]],
        "manual" => [
          ~D[2026-06-30],
          ~D[2026-07-01],
          ~D[2026-07-03],
          ~D[2026-09-14],
          ~D[2026-09-16],
          ~D[2026-09-21]
        ]
      }

      rows = [
        {"no quote", %{}, [], Map.put(none, :stored_count, 0)},
        {"provider quotes alone", %{"provider" => [~D[2026-09-01]]}, [],
         Map.put(none, :stored_count, 1)},
        {"manual quotes alone", %{"manual" => [~D[2026-08-03], ~D[2026-08-04], ~D[2026-08-10]]},
         [],
         %{
           count: 3,
           first: ~D[2026-08-03],
           last: ~D[2026-08-10],
           stored_count: 3,
           stretch_count: 1,
           stretches: [%{from: ~D[2026-08-03], to: ~D[2026-08-10], count: 3}]
         }},
        {"both", mixed, [],
         %{
           count: 6,
           first: ~D[2026-06-30],
           last: ~D[2026-09-21],
           stored_count: 10,
           stretch_count: 3,
           stretches: [july, september, one_day]
         }},
        {"both, the newest two stretches", mixed, [stretches: 2],
         %{
           count: 6,
           first: ~D[2026-06-30],
           last: ~D[2026-09-21],
           stored_count: 10,
           stretch_count: 3,
           stretches: [september, one_day]
         }}
      ]

      for {name, days, opts, summary} <- rows do
        security = create_security!(name: "Meridian ETF, #{name}", ticker: nil)
        put_days!(security, days)
        assert {name, Quotes.manual_summary(security.id, opts)} == {name, summary}
      end
    end

    test "are counted in a range, both its days included", %{security: security} do
      put_days!(security, %{
        "provider" => [~D[2026-07-06]],
        "manual" => [~D[2026-06-30], ~D[2026-07-01], ~D[2026-09-14]]
      })

      rows = [
        {~D[2026-06-30], ~D[2026-07-01], 2},
        {~D[2026-07-02], ~D[2026-09-13], 0},
        {~D[2026-01-01], ~D[2026-12-31], 3}
      ]

      assert Enum.map(rows, fn {from, to, _count} ->
               {from, to, Quotes.manual_count(security.id, from, to)}
             end) == rows
    end

    # User story (#1356):
    # As the agent reading a security's quotes or its manual stretches with a
    # limit,
    # I want each order to be one no two rows tie on,
    # so that a limit keeps the same rows on every read.
    #
    # Acceptance criteria:
    # - The database stores one quote a date for a security, whatever its
    #   source; so no two quotes share a date and no two stretches a first one.
    test "share no date with a quote of another source", %{security: security} do
      put_days!(security, %{"manual" => [~D[2026-03-02]]})

      second = %Quote{
        security_id: security.id,
        date: ~D[2026-03-02],
        close: Decimal.new("10"),
        source: "portfolio_performance"
      }

      assert_raise Ecto.ConstraintError, ~r/security_quotes_security_id_date_index/, fn ->
        Repo.insert!(second)
      end
    end
  end

  # Every stored quote of the security, oldest first.
  defp stored(security) do
    Quote |> where(security_id: ^security.id) |> order_by(:date) |> Repo.all() |> Enum.map(&row/1)
  end

  defp row(%Quote{} = quote), do: {quote.date, digits(quote.close), quote.source}

  # The rows a journal entry's image holds, as `row/1` writes them.
  defp image(%{"quotes" => rows}) do
    Enum.map(rows, fn row ->
      {Date.from_iso8601!(row["date"]), digits(Decimal.new(row["close"])), row["source"]}
    end)
  end

  defp quote_entries(security) do
    Journal.list_entries(
      resource_type: "security_quotes",
      resource_id: Integer.to_string(security.id)
    )
  end

  defp sync(security, points) do
    rows = for {date, close} <- points, do: %{date: date, close: Decimal.new(close)}
    Fake.put_response(security.id, {:ok, rows})
    QuoteSync.sync_security(security, adapter_for: %{"coingecko" => Fake})
  end

  # A quote on each day, "manual" through the authored write.
  defp put_days!(security, days) do
    for day <- Map.get(days, "provider", []),
        do: put_quote!(security, day, "100", "portfolio_performance")

    manual = Enum.map(Map.get(days, "manual", []), &%{"date" => &1, "close" => "101"})
    {:ok, _} = Quotes.upsert_authored(@agent, security.id, manual)
  end
end
