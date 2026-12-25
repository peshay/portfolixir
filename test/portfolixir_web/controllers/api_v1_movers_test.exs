defmodule PortfolixirWeb.ApiV1MoversTest do
  # The tops and flops over the API (FR-59; ADR-0061 §9): `GET
  # /api/v1/views/:view_id/movers` and `GET /api/v1/movers`, each
  # `Portfolixir.Portfolios.Performance.Movers.read/3`'s answer for the same
  # window. The rankings and their basis are held by
  # test/portfolixir/portfolios/performance/movers_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2, view!: 2]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Performance.Movers

  # Three securities priced every day of the last 40, each moving by its own
  # step a day, so every short window has a figure and the halves are 2 and 1;
  # a fourth has no close at all and is counted, never ranked.
  defp world do
    today = Clock.today()
    world = base_world()
    deposit!(world, "10000", Date.add(today, -60))

    held =
      for {key, step} <- [climber: "1.5", steady: "0.25", faller: "-0.75", unpriced: nil],
          into: %{} do
        security = create_security!(name: "Movers #{key}")

        if step do
          step = Decimal.new(step)
          close = &(step |> Decimal.mult(&1) |> Decimal.add(100))
          put_quotes!(security, for(day <- 0..40, do: {Date.add(today, day - 40), close.(day)}))
        end

        buy!(world, security, quantity: "3", price: "100", date: Date.add(today, -30))
        {key, security.id}
      end

    Map.merge(held, %{today: today, view: view!("Movers view", :all)})
  end

  # The read's answer as JSON has to carry it: a figure is a plain decimal
  # string, a date is ISO 8601 and a name is a string.
  defp wire(%Decimal{} = figure),
    do: figure |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp wire(%Date{} = date), do: Date.to_iso8601(date)
  defp wire(value) when is_boolean(value) or is_nil(value), do: value
  defp wire(value) when is_atom(value), do: Atom.to_string(value)
  defp wire(list) when is_list(list), do: Enum.map(list, &wire/1)
  defp wire(%{} = map), do: Map.new(map, fn {key, value} -> {wire(key), wire(value)} end)
  defp wire(value), do: value

  defp ids(rows), do: Enum.map(rows, & &1["security"]["id"])

  # User story (FR-59, ADR-0061 §9):
  # As the operator's agent asking what moved in a view, or in everything,
  # I want both rankings over the API, every figure as the read derives it,
  # so that I tell the operator the same tops and flops the screen shows.
  #
  # Acceptance criteria:
  # - For every window each route answers the read's own figures, as strings
  #   without an exponent; the view's route names its view.
  # - `include_unanswered=true` adds each security without a figure with its
  #   reason: no close at the start, or a contribution of exactly 0, which
  #   stands in neither half (ADR-0061's amendment of 2026-11-19).
  test "both routes answer the read's rankings for every window" do
    world = world()

    for window <- Movers.windows(),
        {path, view_id} <- [
          {"/api/v1/views/#{world.view.id}/movers", world.view.id},
          {"/api/v1/movers", nil}
        ] do
      {:ok, read} = Movers.read(view_id, window, today: world.today)
      {view, data} = Map.pop(api_data("#{path}?window=#{window}"), "view")

      assert {path, window, view["id"]} == {path, window, view_id}
      assert data == wire(read), "#{path} #{window}"
    end

    week = api_data("/api/v1/movers?window=week&include_unanswered=true")
    prices = week["price_return"]
    assert ids(prices["highest"]) == [world.climber, world.steady]
    assert ids(prices["lowest"]) == [world.faller]
    assert {prices["answered"], prices["unanswered"]["no_close_at_start"]} == {3, 1}

    # The climber's three at 160 today.
    money = week["contribution"]
    assert [%{"end_value" => "480"} | _] = money["highest"]
    assert money["unanswered"] == %{"no_valuation" => 0, "zero_contribution" => 1}

    for {ranking, reason} <- [{prices, "no_close_at_start"}, {money, "zero_contribution"}] do
      assert [%{"reason" => ^reason} = entry] = ranking["unanswered_entries"]
      assert ids([entry]) == [world.unpriced]
    end
  end

  # Acceptance criteria (ADR-0061 §4, §9; #771):
  # - Without a window the read answers the day, the one the Overview shows;
  #   without a limit five per half.
  # - A limit above 50 is cut to 50, and the answer says the limit it used.
  test "without a window it answers the day, and a limit is cut to 50" do
    world = world()
    plain = api_data("/api/v1/views/#{world.view.id}/movers")
    assert {plain["window"], plain["start_on"], plain["limit"]} == {"day", nil, 5}

    for {limit, used} <- [{"", 5}, {"999", 50}],
        do: assert(api_data("/api/v1/movers?limit=#{limit}")["limit"] == used, limit)

    one = api_data("/api/v1/movers?window=month&limit=1")
    assert one["limit"] == 1

    assert {ids(one["price_return"]["highest"]), ids(one["price_return"]["lowest"])} ==
             {[world.climber], [world.faller]}
  end

  # User story (ADR-0061 §9):
  # As the operator's agent that misspelt a window or a parameter,
  # I want the read refused, naming what it does not take and what it does,
  # so that a typo costs one round trip and never answers another window.
  #
  # Acceptance criteria:
  # - Both routes name the windows, the limit's bound, the two values of
  #   `include_unanswered` and, for any other parameter, the three they take.
  # - A view that does not exist, or an id that is none, answers 404.
  test "what it does not take is refused by name, an unknown view not found" do
    view = view!("Refusals", :all)
    window = "is invalid: day, week, month, quarter, ytd or 1y"
    limit = "is invalid: a positive integer, at most 50"
    unknown = "is unknown: this read takes only window, limit, include_unanswered"

    for base <- ["/api/v1/views/#{view.id}/movers", "/api/v1/movers"],
        {query, field, message} <- [
          {"window=fortnight", "window", window},
          {"window[]=week", "window", window},
          {"limit=0", "limit", limit},
          {"limit=five", "limit", limit},
          {"include_unanswered=yes", "include_unanswered", "is invalid: true or false"},
          {"window=week&as_of=2026-01-01", "as_of", unknown},
          {"view_id=#{view.id}", "view_id", unknown}
        ] do
      path = "#{base}?#{query}"
      assert {path, api_errors(path)} == {path, %{field => [message]}}
    end

    for id <- ["0", "abc", "999999999"] do
      answer = api_conn() |> get("/api/v1/views/#{id}/movers") |> json_response(404)
      assert {id, answer} == {id, %{"errors" => %{"detail" => "not found"}}}
    end
  end
end
