defmodule PortfolixirWeb.SecurityMetricsEventsPanelTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Knowledge.Events

  # User story (#828, ADR-0048; design pick D2-B of 2026-09-19):
  # As a local portfolio maintainer,
  # I want a security's dated calendar facts on their own tab,
  # so that a reporting date I must not miss is where I read the security.
  #
  # Acceptance criteria:
  # - "Dates" (de "Termine") is the ninth tab of the detail pane and lists
  #   the events in the research timeline's shape, with the timing qualifier
  #   and the source quality as words.
  # - The Research tab keeps exactly what it had.
  test "the detail pane carries a Termine tab with the security's events", %{conn: conn} do
    security = create_security!(name: "Event Co", ticker: "EVC")

    {:ok, _} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: security.id,
        kind: "earnings",
        date: ~D[2026-11-04],
        timing: "estimated",
        source_quality: "secondary_multi",
        note: "expected from the IR calendar"
      })

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=events")

    assert has_element?(view, "#detail-tab-events")
    panel = view |> element("#detail-tab-panel-events") |> render()

    assert panel =~ "Earnings report"
    assert panel =~ "2026-11-04"
    # The qualifier and the source quality read as words, never as slugs.
    assert panel =~ "Estimated"
    assert panel =~ "Several secondary sources"
    # The slug appears only as the badge's class hook, never as read text.
    refute panel =~ ">secondary_multi<"
    assert panel =~ "expected from the IR calendar"
  end

  # User story (#828, ADR-0048 §3 vs §5.3 — the closing-act walkthrough of
  # 2026-09-19 found this on the seeded review instance):
  # As a local portfolio maintainer reading the Termine tab,
  # I want "the date is set" and "it happened" to read as different things,
  # so that a shareholder meeting nobody has ticked off does not appear to be
  # ticked off.
  #
  # Acceptance criteria:
  # - `timing: exact` does not render a label containing the word the
  #   `confirmed` badge uses, in English or in German — the two fields are
  #   independent and the row must not say otherwise.
  # - An `exact` event that is not confirmed renders the timing badge and no
  #   confirmed badge; confirming it adds the second badge.
  test "an exact date and a confirmed event do not read as the same fact", %{conn: conn} do
    security = create_security!(name: "Label Co", ticker: "LBC")

    {:ok, unconfirmed} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: security.id,
        kind: "shareholder_meeting",
        date: ~D[2026-08-14],
        timing: "exact",
        source_quality: "primary"
      })

    for locale <- ~w(en de) do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=events&locale=#{locale}")
      panel = view |> element("#detail-tab-panel-events") |> render()

      timing = view |> element("[data-role='event-timing']") |> render()
      refute has_element?(view, "[data-role='event-confirmed']")

      # The collision the walkthrough caught: "Confirmed date" beside a
      # "Confirmed" badge. Whatever the two labels become, neither may
      # contain the other.
      confirmed_label =
        Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
          Gettext.gettext(PortfolixirWeb.Gettext, "Took place")
        end)

      refute String.contains?(String.downcase(timing), String.downcase(confirmed_label)),
             "#{locale}: the timing badge #{inspect(timing)} reads as the confirmed badge " <>
               "#{inspect(confirmed_label)}"

      refute panel =~ confirmed_label
    end

    Gettext.put_locale(PortfolixirWeb.Gettext, "en")

    {:ok, _} = Events.update_event(Actor.owner_ui(), unconfirmed, %{confirmed: true})
    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=events&locale=en")

    assert has_element?(view, "[data-role='event-confirmed']")
    assert view |> element("[data-role='event-confirmed']") |> render() =~ "Took place"
    assert view |> element("[data-role='event-timing']") |> render() =~ "Announced"
  end

  test "a security with no events says so", %{conn: conn} do
    security = create_security!(name: "Quiet Co", ticker: "QTC")

    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=events")

    assert has_element?(view, "#detail-tab-panel-events .empty-state")
  end

  # User story (#1365, the polish pass on the security page; board
  # ux-design-2026-11-06-sprint26-f1, "Found while drawing"):
  # As a local portfolio maintainer reading the Termine tab,
  # I want an entry's meta line to read as two facts and to be there only
  # when it says something,
  # so that „Quelle“ and „Zuletzt geprüft …“ do not run together and an
  # entry with neither does not end in empty space.
  #
  # Acceptance criteria:
  # - With a source and a checked day, the meta line reads
  #   „Quelle · Zuletzt geprüft 04.11.2026“, the separator every meta line
  #   in the app uses.
  # - With only one of them, it reads that one alone, with no separator.
  # - With neither, the entry has no meta line.
  test "a Termine entry's meta line separates its facts and is absent when empty", %{conn: conn} do
    security = create_security!(name: "Meta Co", ticker: "MTC")

    for {date, extra} <- [
          {~D[2026-11-20], %{source_url: "https://ir.example.org/a", checked_at: ~D[2026-11-04]}},
          {~D[2026-11-21], %{checked_at: ~D[2026-11-04]}},
          {~D[2026-11-22], %{}}
        ] do
      {:ok, _} =
        Events.create_event(
          Actor.owner_ui(),
          Map.merge(
            %{
              security_id: security.id,
              kind: "earnings",
              date: date,
              timing: "estimated",
              source_quality: "primary"
            },
            extra
          )
        )
    end

    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    {:ok, view, _html} = live(conn, "/securities/#{security.id}?tab=events&locale=de")

    metas =
      view
      |> element("#detail-tab-panel-events")
      |> render()
      |> Floki.parse_fragment!()
      |> Floki.find("[data-role='event-entry']")
      |> Enum.map(fn entry ->
        entry
        |> Floki.find(".research-entry__meta")
        |> Enum.map(&(&1 |> Floki.text() |> String.split() |> Enum.join(" ")))
      end)

    assert Enum.sort(metas) ==
             Enum.sort([
               ["Quelle · Zuletzt geprüft 04.11.2026"],
               ["Zuletzt geprüft 04.11.2026"],
               []
             ])
  end
end
