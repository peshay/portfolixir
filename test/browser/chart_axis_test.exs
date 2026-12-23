defmodule PortfolixirWeb.Browser.ChartAxisTest do
  # The words on a chart and a note's pin, as a browser draws them and as the
  # exported file keeps them. A chart is drawn in the units of its viewBox
  # and scaled to the page; the hooks `ChartCrosshair` and `ChartScale` write
  # the scale its words undo. LiveViewTest runs no script and scales nothing,
  # so the file boots the endpoint once and opens each page once in Chromium
  # through `chart_axis.js` with Playwright; each case is one question and
  # reads its own findings.
  #
  # Excluded from the test job (test/test_helper.exs); run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared with the LiveView processes the
  # browser's requests start. Synthetic data only, no external network.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      put_quotes!: 2,
      sell!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.BrowserWalk, only: [hold_sandbox!: 2, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Derived.Memo
  alias Portfolixir.DerivedConfig
  alias Portfolixir.Knowledge
  alias PortfolixirWeb.PreferenceCookieHelpers

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("chart_axis.js", __DIR__)

  setup_all do
    hold_sandbox!(setup_sandbox(%{async: false}), 180_000)

    # A period the page has read is drawn again without a load in between.
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])

    %{found: run!(@script, %{base_url: serve!(), locale: locale(), ids: world!()})}
  end

  # User story (#1088, I23; the closing acts of Sprint 19, 27 and 28; board
  # 05-dates-charts ②):
  # As the operator reading a chart on a phone,
  # I want its words at the size the page's words have,
  # so that they are not 3 px tall because the chart shrank to the screen.
  #
  # Acceptance criteria (a security's chart and the chart of the levels'
  # returns, at 1200 px, at 390 px and back in a period it showed before):
  # - An axis label is 9 px, the levels' in the muted text colour and the
  #   mono font; the sentence of a chart without quotes 13 px.
  # - A note's pin is 12 px across in a rim of 1.5 px, its glyph 5 px in its
  #   middle, its count 9 px beside it.
  test "a chart's words keep their size at every width", %{found: found} do
    assert_answers(found, "sizes", 8)
  end

  # User story (#1088, #1366; board 05-dates-charts ③):
  # As the operator reading a narrow chart, or one of a security whose
  # quotes are long,
  # I want each value whole and at its line,
  # so that none is squeezed into a gutter too narrow for it.
  #
  # Acceptance criteria:
  # - On a wide chart the values end left of the plot, level with their
  #   lines.
  # - At 390 px, and at any width where a value is wider than the gutter,
  #   they start 4 px into the plot and 3 px above their lines, the top one
  #   level with its own. None is cut off.
  test "a chart's values stand at their lines, none cut off", %{found: found} do
    assert_answers(found, "places", 6)
  end

  # User story (the closing act of Sprint 19, judgement (b)):
  # As the operator reading a value on the line it crosses,
  # I want its halo in the colour it stands on,
  # so that it parts the two without a rim of its own.
  #
  # Acceptance criteria (in the light and in the dark):
  # - A value's halo is 3 px of the chart's ground, under its glyphs; a
  #   booking's marker has the ground's colour as well.
  test "a halo has the colour it stands on", %{found: found} do
    assert_answers(found, "halos", 5)
  end

  # User story (the closing acts of Sprint 19, finding 1, and 28, ND3; board
  # 05-dates-charts):
  # As the operator exporting a chart from my desk or from my phone,
  # I want the file to show what the page shows,
  # so that no value is lost under its halo or off the file's edge.
  #
  # Acceptance criteria:
  # - A wide chart's file holds each part where the page draws it, in the
  #   page's colours and fonts.
  # - A phone's file is 640 px wide with words of 9 px, its values inside the
  #   plot and its pins as on the page; its ground is the chart's own, in the
  #   dark as well, in the drawing and in the picture.
  # - The chart on the page keeps its words' size afterwards.
  test "the exported file shows what the page shows", %{found: found} do
    assert_answers(found, "file", 7)
  end

  # A question that measured nothing would find nothing.
  defp assert_answers(found, question, rows) do
    assert found[question] == []
    assert found["rows"][question] == rows
  end

  # A security with a year and more of quotes, bookings and two notes of
  # opposite tone on one day; one whose quotes have nine digits; one without
  # any; and a tree that holds the first.
  defp world! do
    today = Date.utc_today()
    ago = &Date.add(today, -&1)

    world = base_world(name: "Harbour", cash_name: "Harbour Cash", depot_name: "Harbour Depot")

    [noted, dear, quiet] =
      for name <- ["Quintessa Harbour Works AG", "Larkspur Rail AG", "Wharfside Cranes AG"],
          do: create_security!(name: name, ticker: nil)

    for {security, close} <- [{noted, 100}, {dear, 154_400_000}] do
      put_quotes!(security, for(day <- 400..0//-1, do: {ago.(day), "#{close + rem(day, 30)}"}))
    end

    # Money that is older than a year: the whole time starts on another day.
    deposit!(world, "2000", ago.(500))
    buy!(world, noted, quantity: "10", price: "100", date: ago.(200))
    sell!(world, noted, quantity: "4", price: "110", date: ago.(90))

    for {headline, tone} <- [{"Pier three opened", 1}, {"Crane order lost", -1}] do
      {:ok, _note} =
        Knowledge.append_note(Actor.owner_ui(), %{
          "security_id" => noted.id,
          "author" => "operator",
          "kind" => "evidence",
          "body" => "Synthetic finding.",
          "source_quality" => "primary",
          "as_of" => Date.to_iso8601(ago.(60)),
          "headline" => headline,
          "event_type" => "guidance",
          "tone" => tone
        })
    end

    assign!(noted, category!(tree!("Regions"), "Harbour towns"))

    %{noted: noted.id, dear: dear.id, quiet: quiet.id}
  end

  defp locale do
    "portfolixir_locale"
    |> PreferenceCookieHelpers.cookie_pair("de")
    |> String.split("=", parts: 2)
    |> List.last()
  end
end
