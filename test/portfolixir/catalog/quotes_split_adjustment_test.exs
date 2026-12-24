defmodule Portfolixir.Catalog.QuotesSplitAdjustmentTest do
  # The stored closes of a security read across its booked splits: what the
  # reads load and hand to the rule. The rule's own cases, by basis, ratio and
  # day, are in `quote_adjustment_test.exs`.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 4, put_quotes!: 2, split!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Clock

  # A security two portfolios hold, split ten for one on 1 February.
  setup do
    security = create_security!(name: "Meridian Works", ticker: "MRW", asset_class: "equity")

    for {name, quantity} <- [{"North", "10"}, {"South", "4"}] do
      world = base_world(name: name, cash_name: "#{name} Cash", depot_name: "#{name} Depot")
      buy!(world, security, quantity: quantity, price: "100", date: ~D[2026-01-05])
    end

    assert [_north, _south] = split!(security, ~D[2026-02-01], {10, 1})
    %{security: security}
  end

  # User story (ADR-0028 §2/§5, issue #590):
  # As a local portfolio maintainer,
  # I want the security-level split events derived from the booked ledger
  # rows — deduplicated across the per-portfolio fan-out,
  # so that every quote read shares one canonical event list.
  #
  # Acceptance criteria:
  # - A split booked in several portfolios is one event of its date and
  #   ratio; the events come ascending by date.
  test "a split booked in two portfolios is one event", %{security: security} do
    split!(security, ~D[2026-03-01], {1, 3})
    split!(security, ~D[2026-01-20], {2, 1})

    events = [
      %{date: ~D[2026-01-20], ratio: {2, 1}},
      %{date: ~D[2026-02-01], ratio: {10, 1}},
      %{date: ~D[2026-03-01], ratio: {1, 3}}
    ]

    assert Quotes.split_events(security.id) == events
    assert Quotes.split_events_by_security([security.id]) == %{security.id => events}
  end

  # User story (ADR-0028 §2/§5 quote-basis matrix, issue #590):
  # As a local portfolio maintainer viewing a security's price history after
  # booking a split,
  # I want the displayed series continuous, whoever stored each close, with
  # the stored values untouched and reachable,
  # so that the chart never shows a phantom crash and never double-adjusts.
  #
  # Acceptance criteria:
  # - A manual close before the split is divided by its ratio, a provider's
  #   is not.
  # - A security set to treat its quotes as raw has its provider's closes
  #   divided too.
  # - The rows in the database keep their closes (NFR-2).
  test "a price history across the split is read without a jump", %{security: security} do
    put_quotes!(security, [
      {~D[2026-01-06], "100"},
      {~D[2026-01-31], "110"},
      {~D[2026-02-01], "11"},
      {~D[2026-02-05], "12"}
    ])

    put_quote!(security, ~D[2026-01-20], "10.5", "coingecko")

    assert shown(adjusted_year(security)) == [
             {~D[2026-01-06], "10", "100", :raw, true},
             {~D[2026-01-20], "10.5", "10.5", :provider_mirror, false},
             {~D[2026-01-31], "11", "110", :raw, true},
             {~D[2026-02-01], "11", "11", :raw, false},
             {~D[2026-02-05], "12", "12", :raw, false}
           ]

    stored = stored_year(security)
    assert Enum.map(stored, &digits(&1.close)) == ~w(100 10.5 110 11 12)
  end

  test "a security set to treat its quotes as raw has a provider's closes divided",
       %{security: security} do
    {:ok, security} =
      Catalog.update_security(Actor.owner_ui(), security, %{treat_quotes_as_raw: true})

    put_quote!(security, ~D[2026-01-31], "110", "coingecko")
    put_quote!(security, ~D[2026-02-05], "12", "coingecko")

    assert shown(adjusted_year(security)) == [
             {~D[2026-01-31], "11", "110", :raw, true},
             {~D[2026-02-05], "12", "12", :raw, false}
           ]
  end

  # User story (ADR-0028 §2, issue #590):
  # As every read model pricing a current position,
  # I want the latest close served in the current basis,
  # so that a stale raw quote from before the effective date never values a
  # post-split quantity at the unsplit price.
  test "a latest close from before the split is divided by it", %{security: security} do
    put_quotes!(security, [{~D[2026-01-30], "90"}, {~D[2026-01-31], "110"}])

    latest = Quotes.adjusted_latest(security.id)
    assert shown([latest]) == [{~D[2026-01-31], "11", "110", :raw, true}]
    assert Quotes.adjusted_latest_by_security_ids([security.id]) == %{security.id => latest}
  end

  test "a split security without quotes has no latest close", %{security: security} do
    assert Quotes.adjusted_latest(security.id) == nil
    assert Quotes.adjusted_latest_by_security_ids([security.id]) == %{}
  end

  # User story (ADR-0028 §2, issue #590):
  # As a user of the securities list and detail metrics,
  # I want the day change and the change over a month computed on adjusted
  # closes,
  # so that a raw series across a split shows the real price move instead of
  # a phantom -90 % day.
  test "the list's price figures show no jump across a split", %{security: security} do
    today = Clock.today()
    split!(security, Date.add(today, -5), {10, 1})

    put_quotes!(security, [
      {Date.add(today, -40), "100"},
      {Date.add(today, -6), "110"},
      {today, "11"}
    ])

    assert [%{metrics: metrics}] = Quotes.attach_metrics([security])

    # 110 before the split is 11 after it, 100 is 10.
    assert {digits(metrics.latest_price), digits(metrics.day_change_abs),
            digits(metrics.day_change_pct), digits(metrics.performance_1m)} ==
             {"11", "0", "0", "0.1"}
  end

  # User story (E17 closing-act review, finding 6):
  # As an API consumer requesting a security's quote history,
  # I want the adjusted view computed from the same stored rows the response
  # pairs it with,
  # so that a concurrent upsert between two reads can never misalign the two.
  #
  # Acceptance criteria:
  # - `adjust_rows/2` answers one adjusted row for each row it is given, in
  #   their order, as `adjusted_range/3` does for the same rows, whatever is
  #   stored meanwhile.
  test "adjust_rows/2 adjusts the rows it is given and no later one", %{security: security} do
    put_quotes!(security, [{~D[2026-01-10], "110"}, {~D[2026-02-02], "11"}])
    given = stored_year(security)
    adjusted = Quotes.adjust_rows(given, security)

    assert shown(adjusted) == [
             {~D[2026-01-10], "11", "110", :raw, true},
             {~D[2026-02-02], "11", "11", :raw, false}
           ]

    assert adjusted_year(security) == adjusted

    put_quotes!(security, [{~D[2026-01-15], "105"}])
    assert Quotes.adjust_rows(given, security) == adjusted
  end

  defp stored_year(security), do: Quotes.range(security.id, ~D[2026-01-01], ~D[2026-12-31])

  defp adjusted_year(security),
    do: Quotes.adjusted_range(security.id, ~D[2026-01-01], ~D[2026-12-31])

  # Rows as {day, close as read, stored close, basis, adjusted}.
  defp shown(rows) do
    for row <- rows,
        do: {row.date, digits(row.close), digits(row.stored_close), row.basis, row.adjusted?}
  end
end
