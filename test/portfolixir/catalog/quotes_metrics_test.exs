defmodule Portfolixir.Catalog.QuotesMetricsTest do
  # The price figures of the securities list, read from stored closes. Closes
  # read across a split are in `quotes_split_adjustment_test.exs`.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.StoredRows, only: [store_close!: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, day: 1, put_quotes!: 2]

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Clock

  # User story (#1473, ADR-0051's amendment of 2026-11-21; ADR-0047's
  # amendment of 2026-12-12):
  # As a local portfolio maintainer scanning the securities list,
  # I want the last price, the day change and the change over a month and a
  # year read from the stored closes,
  # so that the table shows what the prices did, never a feed's placeholder
  # as -100 % and never a change over a window no price covers.
  #
  # Acceptance criteria:
  # - The day change is the latest close against the one before it, however
  #   many days lie between.
  # - A window (30 or 365 days) starts from the closest close on or before
  #   its first day; without one, or where the newest close is not after that
  #   day, the change is nil.
  # - A stored close of 0 or below is no price: not the latest, not the one
  #   before, not a window's start.
  # - Without a close every figure is nil.
  # - A share that does not end keeps the 34 digits of a Decimal's context.
  test "the list's price figures from the stored closes" do
    none = {nil, nil, nil, nil, nil, nil}

    # Closes as {days ago, close}; figures as {latest, days ago, day change,
    # its share, one month, one year}.
    rows = [
      {"no close", [], none},
      {"one close", [{0, "126"}], {"126", 0, nil, nil, nil, nil}},
      {"two closes", [{1, "120"}, {0, "126"}], {"126", 0, "6", "0.05", nil, nil}},
      {"a gap at each window's start", [{400, "50"}, {45, "90"}, {0, "99"}],
       {"99", 0, "9", "0.1", "0.1", "0.98"}},
      {"closes around each window's start",
       [
         {366, "40"},
         {365, "50"},
         {364, "60"},
         {31, "80"},
         {30, "90"},
         {29, "49.5"},
         {0, "99"}
       ], {"99", 0, "49.5", "1", "0.1", "0.98"}},
      {"none since the month's first day", [{400, "50"}, {31, "80"}, {30, "100"}],
       {"100", 30, "20", "0.25", nil, "1"}},
      {"none since the year's first day", [{366, "80"}, {365, "100"}],
       {"100", 365, "20", "0.25", nil, nil}},
      {"a zero as the latest, a negative at the month's start",
       [{40, "10"}, {30, "-1"}, {2, "11"}, {1, "0"}], {"11", 2, "1", "0.1", "0.1", nil}},
      {"a zero at the month's start and before the latest",
       [{40, "10"}, {30, "0"}, {2, "0"}, {1, "12"}], {"12", 1, "2", "0.2", "0.2", nil}},
      {"a zero at the year's start", [{400, "10"}, {365, "0"}, {0, "15"}],
       {"15", 0, "5", "0.5", "0.5", "0.5"}},
      {"shares that do not end", [{400, "30"}, {45, "90"}, {1, "100"}],
       {"100", 1, "10", "0.1111111111111111111111111111111111",
        "0.1111111111111111111111111111111111", "2.333333333333333333333333333333333"}}
    ]

    figures =
      for {name, closes, _figures} <- rows do
        security = create_security!(name: name, ticker: nil)
        # Past the changeset: today's rules refuse a close of 0 or below.
        for {age, close} <- closes, do: store_close!(security, day(-age), close)
        [%{metrics: metrics}] = Quotes.attach_metrics([security])
        {name, closes, figures(metrics)}
      end

    assert figures == rows
  end

  test "the securities keep their order, each with its own figures" do
    [first, second, third] =
      for close <- ["11", "22", "33"] do
        security = create_security!(name: "Priced at #{close}", ticker: nil)
        put_quotes!(security, [{day(0), close}])
        security
      end

    assert Quotes.attach_metrics([]) == []

    assert for(
             %{security: security, metrics: metrics} <-
               Quotes.attach_metrics([third, first, second]),
             do: {security.id, digits(metrics.latest_price)}
           ) == [{third.id, "33"}, {first.id, "11"}, {second.id, "22"}]
  end

  # User story (#1525, R-021; ADR-0047, amendment of 2026-12-12, point 1):
  # As the operator, and as the operator's agent, sorting the securities by a
  # trailing return,
  # I want a security whose quotes ended before the return's window apart from
  # those that have the figure,
  # so that it never sorts among them as 0 %.
  #
  # Acceptance criteria:
  # - Sorted by performance_1y or performance_1m, both stale securities come
  #   last in both directions, in name order, and the fresh ones by their
  #   figure.
  # - Both are fields the list, and with it the API, takes as a sort.
  test "a sort by a trailing return puts a security without it last" do
    for {name, closes} <- [
          {"Fresh Alpha AG", [{-400, "30"}, {-45, "90"}, {-1, "100"}]},
          {"Fresh Beta AG", [{-400, "50"}, {-45, "100"}, {-1, "80"}]},
          {"Stale Month AG", [{-60, "90"}, {-40, "100"}]},
          {"Stale Year AG", [{-500, "80"}, {-400, "100"}]}
        ] do
      security = create_security!(name: name, ticker: nil)
      put_quotes!(security, for({offset, close} <- closes, do: {day(offset), close}))
    end

    sortable = Enum.map(SecurityFields.sortable(), & &1.key)

    for key <- [:performance_1y, :performance_1m],
        {direction, fresh} <- [
          desc: ["Fresh Alpha AG", "Fresh Beta AG"],
          asc: ["Fresh Beta AG", "Fresh Alpha AG"]
        ] do
      assert key in sortable
      rows = Catalog.list_securities_with_metrics(sort: {key, direction})

      assert Enum.map(rows, & &1.security.name) == fresh ++ ["Stale Month AG", "Stale Year AG"],
             "#{key} #{direction}"
    end
  end

  defp figures(metrics) do
    {digits(metrics.latest_price),
     metrics.latest_price_date && Date.diff(Clock.today(), metrics.latest_price_date),
     digits(metrics.day_change_abs), digits(metrics.day_change_pct),
     digits(metrics.performance_1m), digits(metrics.performance_1y)}
  end
end
