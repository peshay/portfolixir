defmodule PortfolixirWeb.ApiV1PeriodKeysTest do
  # `period=` on the twelve routes of the performance family, which share one
  # parser (`PortfolixirWeb.Api.V1.PeriodParam`). What each key of the
  # vocabulary means stands in periods_test.
  #
  # group: :dashboards -- every module that creates a period or a dashboard
  # joins it (the creates' count locks, `Portfolixir.LockTable` rows 30, 31).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_days!: 3, create_security!: 0, view_over!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1, api_errors: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Periods

  # Ten shares bought four months ago, with a close in every month since.
  defp world do
    today = Clock.today()
    world = base_world()

    book_days!(world, create_security!(), [
      {Date.shift(today, month: -4), deposit: "2000", buy: {"10", "100"}, close: "100"},
      {Date.shift(today, month: -2), close: "107"},
      {Date.shift(today, month: -1), close: "114"},
      {today, close: "111"}
    ])

    Map.put(world, :view, view_over!([world.depot], [world.cash]))
  end

  # The twelve routes, each with what it needs besides a period.
  defp routes(world) do
    for scope <- ["/portfolios/#{world.portfolio.id}", "/views/#{world.view.id}", ""],
        read <- ["", "/benchmark?benchmark=rate:0.02", "/contribution", "/bands"],
        do: "/api/v1#{scope}/performance#{read}"
  end

  defp asking(route, query),
    do: route <> if(route =~ "?", do: "&", else: "?") <> query

  # When an answer was computed is not what it answers.
  defp read(path), do: path |> api_data() |> without_times()

  defp without_times(map) when is_map(map) do
    map
    |> Map.drop(~w(as_of computed_at stale))
    |> Map.new(fn {key, value} -> {key, without_times(value)} end)
  end

  defp without_times(list) when is_list(list), do: Enum.map(list, &without_times/1)
  defp without_times(other), do: other

  # User story (ADR-0062's amendment of 2026-11-25, point 6):
  # As my agent and I, asking any read of the performance family,
  # I want every period key of the vocabulary taken as `period=`,
  # so that "Vorquartal" or "lfd. Monat" is one call on every route, as on
  # the dashboard.
  #
  # Acceptance criteria:
  # - On each of the twelve routes, `period=prev_month` answers exactly what
  #   the span spelled out as `from`/`to` answers, and not what the route
  #   answers for its whole history.
  # - `from`/`to` keep their precedence over `period=`.
  # - A key that is none answers 422 on `period`.
  # - On one route, since they share the parser: `year:YYYY` answers what
  #   `year=` does, a stored period (`saved:<id>`, an open one ending today)
  #   its span, and a key not yet begun or of a deleted period is refused.
  test "every route takes a period key, from/to first, and refuses one that is none" do
    routes = routes(world())
    today = Clock.today()
    {:ok, {:range, from, to}} = Periods.resolve("prev_month", today)

    for route <- routes do
      span = read(asking(route, "from=#{from}&to=#{to}"))

      assert read(asking(route, "period=prev_month")) == span, route
      assert read(asking(route, "period=6m&from=#{from}&to=#{to}")) == span, "#{route}: from/to"
      refute read(route) == span, "#{route}: the whole history"
      assert api_errors(asking(route, "period=prev_week")) == %{"period" => ["is invalid"]}, route
    end

    [stored, deleted] =
      for name <- ["Seit Frühling", "Gelöscht"] do
        attrs = %{"name" => name, "from" => Date.shift(today, month: -3)}
        {:ok, period} = Periods.create_saved(Actor.owner_ui(), attrs)
        period
      end

    {:ok, _} = Periods.delete_saved(Actor.owner_ui(), deleted.id)
    route = "/api/v1/performance"

    for {key, spelled_out} <- [
          {"year:#{from.year}", "year=#{from.year}"},
          {"saved:#{stored.id}", "from=#{stored.from}&to=#{today}"}
        ] do
      assert read("#{route}?period=#{key}") == read("#{route}?#{spelled_out}"), key
    end

    for key <- ["year:#{today.year + 1}", "saved:#{deleted.id}"] do
      assert api_errors("#{route}?period=#{key}") == %{"period" => ["is invalid"]}, key
    end
  end
end
