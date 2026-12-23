defmodule Portfolixir.CrashFixtures do
  @moduledoc """
  A crash benchmark with three falls, and the securities that fell with it.

  A module that calls `crash_world!/0` chooses the crash benchmark, so it
  joins `group: :crash_benchmark` (`Portfolixir.LockTable` row 27).
  """
  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.Settings

  @doc "Today and `offset` days."
  def day(offset), do: Date.add(Clock.today(), offset)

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
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), index.id)

    keys =
      Map.new([old: -700, dip: -60, running: -35], fn {window, start} ->
        {window, "d:#{index.id}:#{day(start)}"}
      end)

    {:ok, _} =
      Crashes.name_window(Actor.owner_ui(), keys.dip, %{"name" => "Synthetic dip"})

    Map.merge(world, %{index: index, held: held, outsider: outsider, keys: keys})
  end

  @doc "Stores a window by hand, from day `start` to its low on day `trough`; its key."
  def manual_window!(name, start, trough) do
    {:ok, window} =
      Crashes.create_manual_window(Actor.owner_ui(), %{
        "name" => name,
        "start" => day(start),
        "trough" => day(trough)
      })

    "m:#{window.id}"
  end
end
