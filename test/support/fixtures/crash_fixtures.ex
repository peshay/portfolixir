defmodule Portfolixir.CrashFixtures do
  @moduledoc """
  A crash benchmark with its falls, and the securities that fell with it.

  A module that calls `crash_world!/0`, `bear_market_world!/0` or
  `choose_crash_benchmark!/1` chooses the crash benchmark, so it joins
  `group: :crash_benchmark` (`Portfolixir.LockTable` row 27).
  """
  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 3,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      put_quotes!: 2,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Settings

  @doc "Chooses `security` as the crash benchmark; `nil` chooses none."
  def choose_crash_benchmark!(security) do
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), security && security.id)
    :ok
  end

  @doc """
  An index chosen as the crash benchmark, and the key of each of its three
  windows: `:old` from day -700, its low on -600, recovered on -500; `:dip`,
  named „Synthetic dip“, from -60, its low on -45, recovered on -35; and
  `:running` from -35, its low on -5. „Synthetic Holding“ is held and fell in
  all three; „Synthetic Outsider“, only in the catalogue, in the last two.
  """
  def crash_world! do
    world = base_world()
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {day(-700), "120"},
      {day(-600), "90"},
      {day(-500), "125"},
      {day(-60), "130"},
      {day(-45), "110"},
      {day(-35), "131"},
      {day(-5), "115"},
      {day(-1), "118"}
    ])

    held = create_security!(name: "Synthetic Holding", ticker: "SHD")

    put_quotes!(held, [
      {day(-700), "50"},
      {day(-650), "30"},
      {day(-600), "35"},
      {day(-560), "45"},
      {day(-512), "48"},
      {day(-60), "60"},
      {day(-50), "52"},
      {day(-36), "60"},
      {day(-5), "58"}
    ])

    outsider = create_security!(name: "Synthetic Outsider", ticker: "SOU")

    put_quotes!(outsider, [
      {day(-60), "12"},
      {day(-50), "9"},
      {day(-36), "12"},
      {day(-5), "11"}
    ])

    deposit!(world, "10000", day(-720))
    buy!(world, held, quantity: "10", price: "45", date: day(-720))
    choose_crash_benchmark!(index)

    keys =
      Map.new([old: -700, dip: -60, running: -35], fn {window, start} ->
        {window, "d:#{index.id}:#{day(start)}"}
      end)

    {:ok, _} =
      Crashes.name_window(Actor.owner_ui(), keys.dip, %{"name" => "Synthetic dip"})

    Map.merge(world, %{index: index, held: held, outsider: outsider, keys: keys})
  end

  @doc """
  An index chosen as the crash benchmark, and the key of each of its four
  windows, on days as the operator reads them: `:spring` (2020-02-19 to
  2020-03-23), before the depot's first booking on 2021-05-04; `:bear`
  (2022-01-03 to 2022-10-12, recovered 2023-06-01), its recovery span over;
  `:recent`, from day -60 to its low on day -40, recovered on day -20, its
  recovery span still open; and `:ongoing`, from day -20, its low on day -5.
  „Synthetic Faller“ and „Synthetic Riser“ are held in the one depot of
  `:view`; „Synthetic Outsider“ is in the catalogue only.
  """
  def bear_market_world! do
    world = base_world()
    index = create_security!(name: "Synthetic Crash Index", ticker: "SCI")

    put_quotes!(index, [
      {~D[2020-02-19], "100"},
      {~D[2020-03-23], "70"},
      {~D[2020-08-18], "101"},
      {~D[2022-01-03], "120"},
      {~D[2022-10-12], "90"},
      {~D[2023-01-12], "100"},
      {~D[2023-06-01], "125"},
      {day(-60), "130"},
      {day(-40), "110"},
      {day(-20), "131"},
      {day(-5), "115"},
      {day(-1), "118"}
    ])

    faller = create_security!(name: "Synthetic Faller", ticker: "SFL", isin: "DE000CRSH6F1")

    put_quotes!(faller, [
      {~D[2020-02-19], "40"},
      {~D[2020-03-23], "20"},
      {~D[2021-05-04], "45"},
      {~D[2022-01-03], "50"},
      {~D[2022-10-12], "30"},
      {~D[2023-01-12], "45"},
      {~D[2023-03-01], "50"},
      {day(-60), "60"},
      {day(-40), "48"},
      {day(-20), "58"},
      {day(-5), "50"},
      {day(-1), "52"}
    ])

    riser = create_security!(name: "Synthetic Riser", ticker: "SRS", isin: "DE000CRSH6R1")

    put_quotes!(riser, [
      {~D[2020-02-19], "18"},
      {~D[2020-03-23], "19"},
      {~D[2021-05-04], "19"},
      {~D[2022-01-03], "20"},
      {~D[2022-10-12], "22"},
      {~D[2023-01-12], "25"},
      {day(-60), "25"},
      {day(-40), "26"},
      {day(-20), "27"},
      {day(-5), "28"}
    ])

    outsider = create_security!(name: "Synthetic Outsider", ticker: "SOU", isin: "DE000CRSH6O1")

    put_quotes!(outsider, [
      {~D[2020-02-19], "10"},
      {~D[2020-03-23], "9"},
      {~D[2022-01-03], "10"},
      {~D[2022-10-12], "8"},
      {~D[2023-01-12], "9"}
    ])

    deposit!(world, "10000", ~D[2021-05-04])
    buy!(world, faller, quantity: "10", price: "45", date: ~D[2021-05-04])
    buy!(world, riser, quantity: "10", price: "19", date: ~D[2021-05-04])
    choose_crash_benchmark!(index)

    Map.merge(world, %{
      index: index,
      faller: faller,
      riser: riser,
      outsider: outsider,
      view: view_over!([world.depot], []),
      spring: "d:#{index.id}:2020-02-19",
      bear: "d:#{index.id}:2022-01-03",
      recent: "d:#{index.id}:#{day(-60)}",
      ongoing: "d:#{index.id}:#{day(-20)}"
    })
  end

  @doc """
  Stores a window by hand, from `start` to its low on `trough`, each a date
  or a number of days from today; its key.
  """
  def manual_window!(name, start, trough) do
    {:ok, window} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => name,
        "start" => date(start),
        "trough" => date(trough)
      })

    "m:#{window.id}"
  end

  defp date(%Date{} = date), do: date
  defp date(offset), do: day(offset)
end
