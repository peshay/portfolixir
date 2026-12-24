defmodule PortfolixirWeb.SecuritiesDatesTabTest do
  # The Dates tab of a security (ADR-0048): its calendar events, each a fact
  # with its timing and its source in words. Names, dates and links are
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [has_element?: 2]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge.Events

  @entry "#detail-tab-panel-events [data-role='event-entry']"

  defp event!(security, attrs) do
    {:ok, event} =
      Events.create_event(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            kind: "earnings",
            timing: "estimated",
            source_quality: "primary"
          },
          attrs
        )
      )

    event
  end

  defp dates(conn, security), do: open(conn, "/securities/#{security.id}?tab=events")

  # User story (#828, ADR-0048; design pick D2-B of 2026-09-19):
  # As a local portfolio maintainer,
  # I want a security's dated calendar facts on their own tab,
  # so that a reporting date I must not miss is where I read the security.
  #
  # Acceptance criteria:
  # - The tab lists the events in the research timeline's shape, the kind,
  #   the timing qualifier and the source quality as words, never as slugs.
  test "the tab lists a security's events in words", %{conn: conn} do
    security = create_security!(name: "Event Co", ticker: "EVC")

    event!(security, %{
      date: ~D[2026-11-04],
      source_quality: "secondary_multi",
      note: "expected from the IR calendar"
    })

    view = dates(conn, security)

    assert has_element?(view, "#detail-tab-events[aria-selected='true']")

    assert texts(view, @entry) ==
             [
               "Earnings report 2026-11-04 Estimated Several secondary sources " <>
                 "expected from the IR calendar"
             ]
  end

  # User story (#828, ADR-0048 §3 vs §5.3 — the closing-act walkthrough of
  # 2026-09-19 found this on the seeded review instance):
  # As a local portfolio maintainer reading the Dates tab,
  # I want "the date is set" and "it happened" to read as different things,
  # so that a shareholder meeting nobody has ticked off does not appear to be
  # ticked off.
  #
  # Acceptance criteria:
  # - An `exact` event that is not confirmed renders the timing badge and no
  #   confirmed badge; confirming it adds the second badge.
  # - Neither badge's words contain the other's, in English or in German:
  #   "Confirmed date" beside "Confirmed" was the finding.
  test "an exact date and an event that took place do not read as the same fact",
       %{conn: conn} do
    security = create_security!(name: "Label Co", ticker: "LBC")

    event =
      event!(security, %{kind: "shareholder_meeting", date: ~D[2026-08-14], timing: "exact"})

    badges =
      &{texts(&1, "[data-role='event-timing']"), texts(&1, "[data-role='event-confirmed']")}

    pages = [
      {conn, "Announced", "Took place"},
      {german(conn), "Angekündigt", "Hat stattgefunden"}
    ]

    for {conn, timing, _took_place} <- pages do
      assert badges.(dates(conn, security)) == {[timing], []}
    end

    {:ok, _confirmed} = Events.update_event(Actor.owner_ui(), event, %{confirmed: true})

    for {conn, timing, took_place} <- pages do
      assert badges.(dates(conn, security)) == {[timing], [took_place]}
    end
  end

  # User story (#828):
  # As a local portfolio maintainer opening the tab of a security without
  # dates,
  # I want it to say so,
  # so that an empty tab does not read as one that failed to load.
  test "a security without events says so", %{conn: conn} do
    view = dates(conn, create_security!(name: "Quiet Co", ticker: "QTC"))

    assert text(view, "#detail-tab-panel-events .empty-state") ==
             "No dates recorded for this security."
  end

  # User story (#1365, the polish pass on the security page; board
  # ux-design-2026-11-06-sprint26-f1, "Found while drawing"):
  # As a local portfolio maintainer reading the Dates tab,
  # I want an entry's meta line to read as two facts and to be there only
  # when it says something,
  # so that „Quelle“ and „Zuletzt geprüft …“ do not run together and an
  # entry with neither does not end in empty space.
  test "an entry's meta line separates its facts and is absent when empty", %{conn: conn} do
    source = "https://ir.example.org/a"
    checked = ~D[2026-11-04]

    for {name, facts, line} <- [
          {"both", %{source_url: source, checked_at: checked},
           ["Quelle · Zuletzt geprüft 04.11.2026"]},
          {"the checked day alone", %{checked_at: checked}, ["Zuletzt geprüft 04.11.2026"]},
          {"the source alone", %{source_url: source}, ["Quelle"]},
          {"neither", %{}, []}
        ] do
      security = create_security!(name: "Meta Co, #{name}", ticker: nil)
      event!(security, Map.put(facts, :date, ~D[2026-11-20]))
      view = conn |> german() |> dates(security)

      assert texts(view, @entry <> " .research-entry__meta") == line, name
      assert view |> document() |> Floki.find(@entry) |> length() == 1, name
    end
  end
end
