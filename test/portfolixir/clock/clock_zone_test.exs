defmodule Portfolixir.ClockZoneTest do
  # E25 S6 (#891), G08: "today" was read from three clocks. The domain now
  # reads `Portfolixir.Clock.today/0` (the BEAM's local day), and every
  # database connection sets its session zone to the BEAM's on connect, so
  # `CURRENT_DATE` in a trigger is the same day as the code's. The snapshot
  # writers keep honouring an injected day.
  #
  # async: false — the zone test sets TZ for the BEAM process.
  use Portfolixir.DataCase, async: false

  import ExUnit.CaptureLog

  alias Portfolixir.Actor
  alias Portfolixir.BootConfig
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.Repo.SessionZone
  alias Portfolixir.Tax

  # User story:
  # As the operator who sets TZ for the instance,
  # I want the product to know that zone by name,
  # so that the database can be told the same zone.
  #
  # Acceptance criteria:
  # - TZ names it: a name, a ":name" or a zoneinfo path; anything else is no zone.
  # - Without TZ the system's link names it, else the system's zone file; where
  #   neither does, there is no zone.
  test "the host clock's zone is read from TZ, else from the system's link or zone file" do
    dir = Path.join(System.tmp_dir!(), "portfolixir-zone-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)

    [tokyo, elsewhere, berlin, missing] =
      Enum.map(~w(link-to-a-zone link-elsewhere zone-file missing), &Path.join(dir, &1))

    File.ln_s!("/usr/share/zoneinfo/Asia/Tokyo", tokyo)
    File.ln_s!("/opt/clock/localtime", elsewhere)
    File.write!(berlin, "Europe/Berlin\n")

    rows = [
      {"a name", "America/New_York", tokyo, berlin, "America/New_York"},
      {"a name behind a colon", ":America/New_York", tokyo, berlin, "America/New_York"},
      {"a path", ":/usr/share/zoneinfo/America/New_York", tokyo, berlin, "America/New_York"},
      {"a POSIX rule", "CET-1CEST,M3.5.0,M10.5.0/3", tokyo, berlin, nil},
      {"no zone's name", "not a zone; at all", tokyo, berlin, nil},
      {"no TZ, the link", nil, tokyo, berlin, "Asia/Tokyo"},
      {"an empty TZ", "", tokyo, berlin, "Asia/Tokyo"},
      {"a link to no zone", nil, elsewhere, berlin, "Europe/Berlin"},
      {"no link", nil, missing, berlin, "Europe/Berlin"},
      {"no link and no file", nil, missing, missing, nil}
    ]

    assert for(
             {row, tz, link, file, _zone} <- rows,
             do: {row, with_tz(tz, fn -> Clock.zone(link, file) end)}
           ) == for({row, _tz, _link, _file, zone} <- rows, do: {row, zone})

    assert with_tz(nil, fn -> Clock.zone() end) ==
             with_tz(nil, fn -> Clock.zone("/etc/localtime", "/etc/timezone") end)
  end

  defp with_tz(tz, fun), do: BootConfig.with_env(%{"TZ" => tz}, fun)

  # User story:
  # As the operator of an instance whose database runs in another zone than
  # the application,
  # I want each database session to use the application's zone,
  # so that a trigger's CURRENT_DATE is the day the application checks with.
  #
  # Acceptance criteria:
  # - Aligning a connection sets its TimeZone to the given zone; a zone the
  #   database does not know leaves the session as it was and never fails
  #   the connection.
  # - The repository aligns every connection it opens, to Clock.zone/0.
  test "a database session takes the application's zone" do
    {:ok, conn} = Postgrex.start_link(connection_opts())

    try do
      assert SessionZone.align(conn, "America/New_York") == :ok
      assert show_zone(conn) == "America/New_York"

      # An unknown zone is logged once per zone name and VM: a name of its
      # own keeps the warning this test asserts on.
      zone = "Not/A_Zone#{System.unique_integer([:positive])}"
      log = capture_log(fn -> assert SessionZone.align(conn, zone) == :unknown end)
      assert log =~ "database session zone not aligned"
      assert log =~ "the database knows no zone named #{inspect(zone)}"
      assert show_zone(conn) == "America/New_York"
    after
      GenServer.stop(conn)
    end

    assert Repo.config()[:after_connect] == {SessionZone, :after_connect, []}

    case Clock.zone() do
      nil -> :ok
      zone -> assert %{rows: [[^zone]]} = Repo.query!("SHOW TimeZone")
    end
  end

  # User story:
  # As a test or a job that decides what "today" is,
  # I want the snapshot writers to use the day I inject,
  # so that their future-date check is decided against that day.
  #
  # Acceptance criteria:
  # - A depot snapshot and a tax statement snapshot dated after the real
  #   day are accepted with a later injected day, and refused with an
  #   injected day before them.
  test "the snapshot writers honour an injected today" do
    later = Date.add(Clock.today(), 10)
    as_of = Date.add(Clock.today(), 5)

    assert {:ok, _} =
             Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Injected", as_of: as_of},
               today: later
             )

    assert {:error, _} =
             Snapshots.create_snapshot(Actor.owner_ui(), %{name: "Refused", as_of: as_of},
               today: Clock.today()
             )

    attrs = %{institution: "Clock Bank", holder: "Owner", tax_year: as_of.year, as_of: as_of}
    assert {:ok, snapshot} = Tax.create_snapshot(Actor.owner_ui(), attrs, today: later)
    assert {:error, _} = Tax.create_snapshot(Actor.owner_ui(), attrs, today: Clock.today())

    assert {:error, _} =
             Tax.update_snapshot(Actor.owner_ui(), snapshot, %{as_of: Date.add(later, 1)},
               today: later
             )
  end

  defp show_zone(conn) do
    %{rows: [[zone]]} = Postgrex.query!(conn, "SHOW TimeZone", [])
    zone
  end

  defp connection_opts do
    Repo.config()
    |> Keyword.take([:hostname, :port, :username, :password, :database, :socket_dir])
  end
end
