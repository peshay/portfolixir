defmodule PortfolixirWeb.DashboardUpcomingTest do
  # „Fällig“ at S and at M. What is due, and that a month or a window is due
  # when any of its days is, is test/portfolixir/knowledge/events_test.exs;
  # its line with nothing due dashboard_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 0, buy!: 3, create_security!: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, lines: 2, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge.Events
  alias PortfolixirWeb.Format

  @small "#dashboard-upcoming"
  @medium "#dashboard-upcoming-2"

  # A security held and one that is not, and both sizes on the dashboard `/`
  # opens.
  setup do
    dashboard!("Due", stacked([{"due", "S"}, {"due", "M"}]))
    held = create_security!(name: "Held Co", ticker: nil)
    buy!(base_world(), held, quantity: "1", price: "100", date: ~D[2026-01-05])
    %{held: held, candidate: create_security!(name: "Candidate Co", ticker: nil)}
  end

  defp event!(security, days, kind \\ "earnings", known \\ %{timing: "exact"}) do
    {:ok, _event} =
      Events.create_event(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            kind: kind,
            source_quality: "primary",
            date: Date.add(Clock.today(), days)
          },
          known
        )
      )
  end

  # User story (#828, ADR-0048 §2; ADR-0062's amendment of 2026-12-03, points
  # 1 and 6; #1087):
  # As the operator planning a purchase,
  # I want the next dates of the whole catalogue, a security I do not hold
  # marked and never left out,
  # so that a candidate cannot have a date I do not see.
  #
  # Acceptance criteria:
  # - The dates are those of GET /api/v1/events/upcoming for 30 days, in its
  #   order and the language's form, each linked to its security's events.
  # - S names the next one with its security; M its kind of event too, and
  #   the dates after it, each named whole for a screen reader.
  test "the dates are the route's, a security without a position marked", context do
    event!(context.candidate, 3)
    event!(context.held, 5, "ex_dividend")
    event!(context.candidate, 12)

    dates =
      for event <- api_data("/api/v1/events/upcoming?days=30")["events"] do
        {"/securities/#{event["security_id"]}?tab=events",
         event["date"] |> Date.from_iso8601!() |> Calendar.strftime("%d.%m.%Y")}
      end

    assert [next | [{_, second}, {_, third}] = later] = dates
    view = context.conn |> german() |> open("/")

    for {tile, line} <- [
          {@small, "Candidate Co · ohne Bestand"},
          {@medium, "Candidate Co · ohne Bestand · Geschäftszahlen"}
        ] do
      link = tile <> " [data-slot='figure'] a"

      assert {tile, attribute(view, link, "href"), text(view, link)} ==
               Tuple.insert_at(next, 0, tile)

      assert {tile, text(view, tile <> " [data-slot='line']")} == {tile, line}
    end

    rows = @medium <> " [data-slot='body'] [data-role='upcoming-event']"

    assert for(
             row <- view |> document() |> Floki.find(rows),
             do: {attribute(row, "a", "href"), text(row, ".num")}
           ) == later

    assert texts(view, rows) == ["#{second} Held Co", "#{third} Candidate Co ○"]

    named = ["Held Co · Ex-Dividenden-Tag", "Candidate Co · Geschäftszahlen · ohne Bestand"]
    nodes = view |> document() |> Floki.find(rows)
    assert Floki.attribute(nodes, "title") == named

    assert Floki.attribute(nodes, "aria-label") ==
             Enum.zip_with([second, third], named, &"#{&1} · #{&2}")
  end

  # User story (Sprint 46's operator's walk):
  # As the operator who plans by these dates,
  # I want a date said as well as it is known,
  # so that I do not wait for a day nobody has announced.
  #
  # Acceptance criteria:
  # - A period is its first and last day, a month is the month, as the
  #   security's own page says them; an estimate says that it is one.
  test "a period, a month and an estimate are said as such", %{conn: conn, held: held} do
    today = Clock.today()
    # The month a day of which is due on every date the suite runs on; which of
    # the three comes first follows from it.
    month = today |> Date.add(10) |> Date.beginning_of_month()
    event!(held, 1, "earnings", %{timing: "window", date_end: Date.add(today, 4)})
    event!(held, 2, "earnings", %{timing: "estimated"})
    event!(held, 0, "earnings", %{timing: "month", date: month})

    named =
      Map.new([
        {"#{day(today, 1)} – #{day(today, 4)}", {"", "Innerhalb eines Zeitraums"}},
        {day(today, 2), {"Geschätzt", "Geschätzt"}},
        {Format.month(month, "de"), {"", "Monat bekannt, Tag nicht"}}
      ])

    view = conn |> german() |> open("/")
    period = "#{day(today, 1)} – #{day(today, 4)}"
    figure = text(view, @small <> " [data-slot='figure'] a")
    assert text(view, @medium <> " [data-slot='figure'] a") == figure
    next = if figure == day(today, 1), do: period, else: figure

    # At the head a period is its first day, and its last stands under it.
    for tile <- [@small, @medium] do
      said = text(view, tile <> " [data-slot='figure']")

      assert {tile, said =~ "Geschätzt", said =~ "bis #{day(today, 4)}"} ==
               {tile, next == day(today, 2), next == period}
    end

    rows =
      view
      |> document()
      |> Floki.find(@medium <> " [data-slot='body'] [data-role='upcoming-event']")

    dates = Enum.map(rows, &text(&1, ".num"))
    assert Enum.sort([next | dates]) == named |> Map.keys() |> Enum.sort()

    for {row, date} <- Enum.zip(rows, dates), {mark, timing} = named[date] do
      assert text(row, "a") == String.trim("#{date} Held Co #{mark}")

      assert attribute(row, "a", "aria-label") ==
               "#{date} · Held Co · Geschäftszahlen · #{timing}"
    end
  end

  defp day(today, days), do: today |> Date.add(days) |> Format.date("de")

  # User story (Sprint 34 C2, C3 and its closing act):
  # As the operator reading „Fällig“,
  # I want its footer to count every date due in the 30 days after the ones
  # it names, and to name the days where there is none,
  # so that a busy month is not told as a quiet one.
  #
  # Acceptance criteria:
  # - S names one date, M four; each counts the rest.
  test "the footer counts what is due after the dates the tile names", %{conn: conn, held: held} do
    basis = "Next 30 days"

    for {due, small, medium} <- [
          {1, {1, basis}, {1, basis}},
          {2, {1, "+1 more"}, {2, basis}},
          {20, {1, "+19 more"}, {4, "+16 more"}}
        ] do
      for day <- (Events.count_events() + 1)..due, do: event!(held, day)
      view = open(conn, "/")

      [drawn_small, drawn_medium] =
        for tile <- [@small, @medium] do
          {length(texts(view, tile <> " a[href$='?tab=events']")),
           text(view, tile <> " .widget__foot")}
        end

      assert {due, drawn_small, drawn_medium} == {due, small, medium}
    end
  end

  # User story (#1351, board 01 ①; Sprint 34 C2):
  # As the operator wondering why a date stands on „Fällig“,
  # I want the ⓘ beside its heading to say when a month or a range is due, and
  # which securities and days the tile looks at,
  # so that the tile itself keeps to its dates.
  test "the ⓘ says what counts as due, in both languages", %{conn: conn} do
    for {conn, said} <- [
          {conn,
           [
             "A date given as a range or a month counts as due when any day it could fall on " <>
               "is inside the horizon.",
             "Dated facts about any security in the catalog — held or not — falling in the " <>
               "next 30 days."
           ]},
          {german(conn),
           [
             "Ein als Zeitraum oder Monat angegebener Termin gilt als fällig, sobald " <>
               "irgendein Tag, auf den er fallen kann, im Horizont liegt.",
             "Datierte Fakten zu jedem Wertpapier im Katalog — gehalten oder nicht —, die in " <>
               "den nächsten 30 Tagen anstehen."
           ]}
        ],
        view = open(conn, "/"),
        tile <- [@small, @medium] do
      assert {tile, lines(view, tile <> " .section-title p[role='tooltip']")} == {tile, said}
    end
  end
end
