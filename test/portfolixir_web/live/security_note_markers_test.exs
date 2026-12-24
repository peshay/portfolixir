defmodule PortfolixirWeb.SecurityNoteMarkersTest do
  # ADR-0056 A2 and ADR-0044's amendment of 2026-11-06 (board
  # ux-design-2026-11-08-sprint28/01, „Marker A — Nadeln am oberen Rand“;
  # plan D-5): the security chart draws each research note with a headline
  # as a pin at the chart's top edge at its as_of, coloured by its tone,
  # never a raw item or a story; „Notizen“ beside „Transaktionen“ toggles
  # them, on the Chart tab and under the Overview's small chart. Synthetic
  # names and hosts only.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.NewsFixtures, only: [label!: 2, security!: 1, story!: 2]
  import Portfolixir.WorldFixtures, only: [put_quotes!: 2]
  import PortfolixirWeb.PageHelpers

  import PortfolixirWeb.PreferenceCookieHelpers,
    only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge
  alias PortfolixirWeb.Format

  @chart "#detail-tab-panel-chart"

  defp day(offset), do: Date.add(Clock.today(), offset)
  defp noon(offset), do: DateTime.new!(day(offset), ~T[12:00:00.000000], "Etc/UTC")

  defp note!(security, offset, attrs) do
    {:ok, note} =
      Knowledge.append_note(
        Actor.owner_ui(),
        Map.merge(
          %{
            security_id: security.id,
            author: "operator",
            kind: "evidence",
            body: "Synthetic finding.",
            source_quality: "primary",
            as_of: day(offset)
          },
          attrs
        )
      )

    note
  end

  # A security with closes over the last 100 days, three notes with a
  # headline on three days (positive, negative, none stated), two more on
  # one day, one note without a headline, and a story with its item on a
  # day no note names.
  defp noted! do
    security = security!("Northwind Harbour Logistics AG")
    put_quotes!(security, for(n <- 100..1//-1, do: {day(-n), "#{100 + rem(n, 7)}"}))

    for {offset, attrs} <- [
          {-80,
           %{
             headline: "Capital raise funds the terminal",
             event_type: "capital_measure",
             tone: 1
           }},
          {-60, %{headline: "Suit filed", event_type: "legal", tone: -1}},
          {-40, %{headline: "Plain headline"}},
          {-30, %{headline: "Outlook kept", event_type: "guidance", tone: 0}},
          {-30, %{headline: "New product line", event_type: "product", tone: 1}},
          {-20, %{}}
        ],
        do: note!(security, offset, attrs)

    story!(security, title: "Northwind Harbour named in a market wrap", at: noon(-10))
    security
  end

  defp pins(view, scope \\ @chart),
    do: view |> document() |> Floki.find(scope <> " g.note-pin")

  defp title(pin), do: pin |> Floki.find("title") |> Floki.text() |> String.split("\n")

  # User story (ADR-0056 A2; ADR-0044's amendment; plan D-5, marker A):
  # As the operator reading a security's chart,
  # I want each research note with a headline drawn as a pin at the top
  # edge at its date, coloured by its tone, its tooltip the headline, the
  # event type, the tone and the date,
  # so that I see when something judged worth keeping became public,
  # without the pins covering the trades or the price.
  #
  # Acceptance criteria:
  # - One pin per day with notes with a headline; a note without one, a
  #   story and its item draw nothing.
  # - The pin's class names its tone (pos, neg, neu); a day whose notes
  #   differ in tone is mixed and carries their count; the tone is also a
  #   glyph, never colour alone: a plus, a minus, a ± for a mixed day
  #   (closing act, ND3), none for a neutral one.
  # - Its title, and the payload's tooltip lines, read the headline, the
  #   event type in words, the tone in words and the date, every headline
  #   of the day.
  test "the Chart tab draws a pin per day with headline notes, never a story", %{conn: conn} do
    view = open(conn, "/securities/#{noted!().id}?tab=chart")

    drawn =
      for pin <- pins(view) do
        {pin |> Floki.attribute("data-date") |> hd(),
         pin |> Floki.attribute("class") |> hd() |> String.split() |> List.last(),
         length(Floki.find(pin, "path.note-pin__glyph")), texts(pin, ".note-pin__count")}
      end

    assert drawn == [
             {Date.to_iso8601(day(-80)), "note-pin--pos", 1, []},
             {Date.to_iso8601(day(-60)), "note-pin--neg", 1, []},
             {Date.to_iso8601(day(-40)), "note-pin--neu", 0, []},
             {Date.to_iso8601(day(-30)), "note-pin--mixed", 1, ["2"]}
           ]

    [raise_pin, _suit, plain, both] = pins(view)

    raised = [
      "Capital raise funds the terminal",
      "Capital measure · positive · #{Format.date(day(-80))}"
    ]

    assert title(raise_pin) == raised
    assert title(plain) == ["Plain headline", Format.date(day(-40))]

    for line <- ["Outlook kept", "New product line"], do: assert(line in title(both))
    assert Enum.any?(title(both), &(&1 =~ "Guidance · neutral"))

    [payload] = view |> document() |> Floki.find("#{@chart} script[data-chart-payload]")
    notes = Jason.decode!(Floki.text(payload, js: true))["notes"]
    assert Enum.map(notes, & &1["date"]) == Enum.map(drawn, &elem(&1, 0))
    assert hd(notes)["lines"] == [raised]
  end

  # User story (board 01 A: „Abschaltbar („Notizen“)“; plan N9):
  # As the operator who wants the price alone for a moment,
  # I want a „Notizen“ toggle beside „Transaktionen“ on the Chart tab and
  # under the Overview's small chart,
  # so that I can hide the pins and bring them back.
  #
  # Acceptance criteria:
  # - The Chart tab's toolbar has „Show notes“ after „Show transactions“,
  #   pressed by default; a click hides every pin and unpresses it; a
  #   second click brings them back.
  # - The Overview's small chart draws the same pins under its own toggle,
  #   which hides them there.
  # - The privacy mode keeps the pins and their titles: they name no
  #   amount.
  test "„Notizen“ toggles the pins on the Chart tab and the Overview", %{conn: conn} do
    path = "/securities/#{noted!().id}"
    view = open(conn, path <> "?tab=chart")

    toolbar = view |> document() |> Floki.find("#{@chart} .chart-toggles button")

    assert toolbar
           |> Floki.attribute("id")
           |> Enum.drop_while(&(&1 != "toggle-transactions"))
           |> Enum.take(2) == ["toggle-transactions", "toggle-notes"]

    assert text(view, "#toggle-notes") == "Show notes"

    for {view, toggle, scope} <- [
          {view, "#toggle-notes", @chart},
          {open(conn, path), "#toggle-notes-overview", ".overview-chart"}
        ] do
      state = fn -> {attribute(view, toggle, "aria-pressed"), length(pins(view, scope))} end
      assert state.() == {"true", 4}, scope
      view |> element(toggle) |> render_click()
      assert state.() == {"false", 0}, scope
      view |> element(toggle) |> render_click()
      assert state.() == {"true", 4}, scope
    end

    masked =
      conn |> german() |> put_preference_cookie("portfolixir_privacy", "on")

    private = open(masked, path <> "?tab=chart")

    assert private |> pins() |> hd() |> title() == [
             "Capital raise funds the terminal",
             "Kapitalmaßnahme · positiv · #{Format.date(day(-80), "de")}"
           ]

    assert length(pins(private)) == 4
    assert text(private, "#toggle-notes") =~ "Notizen"
  end

  # User story (plan D-1, criterion 5, end to end; ADR-0056 §8, A2, D6 and
  # D8):
  # As the operator who keeps a story,
  # I want the note I save from the tab „Nachrichten“ drawn on the chart at
  # the story's day and read on the Research tab as that pin, and nothing
  # before I save,
  # so that the chart and the log show what I judged worth keeping, and
  # only that.
  #
  # Acceptance criteria:
  # - With a story and no note, the chart draws no pin; opening „Ins
  #   Research-Log“ draws none.
  # - Saving it draws one pin at the story's day with the story's title as
  #   its headline, and the Research tab reads that headline, the label's
  #   words and „machine-made“.
  test "a story kept from the tab is drawn and logged, and only once kept", %{conn: conn} do
    security = security!("Kept Story AG")
    put_quotes!(security, for(n <- 30..1//-1, do: {day(-n), "50"}))
    headline = "Kept Story AG wins a synthetic tender"
    story = story!(security, title: headline, at: noon(-5))
    label!(story.id, event_type: "product", tone: 1, materiality: 2)

    view = open(conn, "/securities/#{security.id}?tab=chart")
    tab = &(view |> element("[role='tab'][phx-value-tab='#{&1}']") |> render_click())
    keep = fn -> view |> element("#open-promotion-#{story.id}") |> render_click() end

    assert pins(view) == []
    tab.("news")
    keep.()
    tab.("chart")
    assert pins(view) == []

    tab.("news")
    keep.()

    view
    |> form("#story-promotion-form", %{"promotion" => %{"body" => "Kept."}})
    |> render_submit()

    tab.("chart")
    assert [pin] = pins(view)
    assert Floki.attribute(pin, "data-date") == [Date.to_iso8601(day(-5))]
    assert pin |> Floki.attribute("class") |> hd() =~ "note-pin--pos"
    assert hd(title(pin)) == headline

    tab.("research")
    assert text(view, ".research-entry__headline") == headline
    assert has_element?(view, ".research-entry__headline .note-glyph--pos")
    assert text(view, ".research-entry__label") == "Product · positive machine-made"
  end
end
