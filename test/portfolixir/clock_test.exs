defmodule Portfolixir.ClockTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Clock

  # User story (2026-07-29, issue #609):
  # As a maintainer running Portfolixir east of UTC,
  # I want "today" to mean the day it is on the host,
  # so that a split effective today is bookable between local midnight and UTC
  # midnight instead of being rejected as a future date.
  #
  # Acceptance criteria:
  # - Clock.today/0 is the host's local calendar date, not the UTC one.
  test "today is the host's local calendar date" do
    {{year, month, day}, _time} = :calendar.local_time()

    assert Clock.today() == Date.new!(year, month, day)
  end

  # User story (ADR-0050 §12, L5a):
  # As the operator reading when an account was merged,
  # I want a stored UTC timestamp read as the day it was where the instance
  # runs,
  # so that a merge made just after local midnight is dated that day.
  #
  # Acceptance criteria:
  # - Clock.local_date/1 is the host's calendar date at the given instant;
  #   now reads as today.
  test "a stored UTC instant reads as the host's calendar date" do
    assert Clock.local_date(DateTime.utc_now()) == Clock.today()

    instant = ~U[2026-09-24 23:30:00Z]

    {{year, month, day}, _time} =
      :calendar.universal_time_to_local_time({{2026, 9, 24}, {23, 30, 0}})

    assert Clock.local_date(instant) == Date.new!(year, month, day)
  end

  # The VM reads TZ once, when it starts, and where it is unset, as in CI, the
  # host's day and the UTC day are one: a second VM with a zone of its own
  # tells them apart. In March Berlin is an hour ahead of UTC until the 29th.
  test "an instant's day is the one of the zone the instance runs in" do
    {:ok, berlin, _node} =
      :peer.start_link(%{
        connection: :standard_io,
        env: [{~c"TZ", ~c"Europe/Berlin"}],
        args: Enum.flat_map(:code.get_path(), &[~c"-pa", &1])
      })

    {:ok, _started} = :peer.call(berlin, :application, :ensure_all_started, [:elixir])

    days =
      for instant <- [~U[2026-03-10 22:59:59Z], ~U[2026-03-10 23:00:00Z]],
          do: :peer.call(berlin, Clock, :local_date, [instant])

    :peer.stop(berlin)
    assert days == [~D[2026-03-10], ~D[2026-03-11]]
  end
end
