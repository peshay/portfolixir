defmodule PortfolixirWeb.Dashboard.Widgets.ReboundersTest do
  # The module of the widget „Erholer nach Crashes“, drawn without a page.
  # Its columns against the rankings route, and its switch, are
  # test/portfolixir_web/live/dashboard_rebounders_and_crash_chart_test.exs; the
  # columns' arrangement is test/browser/dashboard_lists.js.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.CrashFixtures, only: [crash_world!: 0, manual_window!: 3]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, day: 1, put_quotes!: 2, view!: 2]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Settings
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Rebounders

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  defp draw(card, size \\ "XL") do
    [item] = Widget.items([item("rebounders", size, 1, 1)], nil, [])
    document(render_component(&Rebounders.widget/1, item: item, universe: "held", card: card))
  end

  # A window's list as the read gives it, its entries `{name, rise}`.
  defp list(name, entries, changes \\ %{}) do
    Map.merge(
      %{
        key: "m:#{name}",
        name: name,
        start: ~D[2026-03-02],
        trough: ~D[2026-03-20],
        provisional: false,
        completes_on: ~D[2026-06-20],
        entries:
          for {{security, rise}, id} <- Enum.with_index(entries, 1) do
            %{
              security_id: id,
              name: security,
              return: rise && Decimal.new(rise),
              days_back: nil,
              not_yet: true
            }
          end
      },
      changes
    )
  end

  defp card(lists), do: %{state: :ok, universe: "held", lists: lists}

  # Each drawn column's rows: the name, whether it is marked, its rise and
  # the rise's class.
  defp columns(drawn) do
    for column <- Floki.find(drawn, "[data-role='rebounders-list']") do
      for row <- Floki.find(column, "[data-role='rebounder']") do
        {text(row, "bdi"), texts(row, "[data-role='rebounder-repeated']"),
         text(row, "[data-role='rebounder-return']"),
         List.last(classes(row, "[data-role='rebounder-return']"))}
      end
    end
  end

  # User story (Sprint 39 R2; ADR-0062's amendment of 2026-12-08, point 2):
  # As the operator who placed „Erholer nach Crashes“ at L or XL,
  # I want each window that has an answer to take a column, with up to seven
  # rebounders, and three where an L holds three windows,
  # so that one window fills its tile and no empty column stands for a list
  # the ranking does not have.
  #
  # Acceptance criteria:
  # - The rows drawn per column follow from the windows answered, not from
  #   the windows there are.
  # - With windows and no answer the tile says so and draws no column.
  test "the columns are the answered windows, their rows what the size holds" do
    rows = [
      {"L, one window", "L", [7], [7]},
      {"XL, one window", "XL", [7], [7]},
      {"L, two windows", "L", [7, 7], [7, 7]},
      {"XL, two windows", "XL", [7, 7], [7, 7]},
      {"L, three windows", "L", [7, 7, 7], [3, 3, 3]},
      {"XL, three windows", "XL", [7, 7, 7], [7, 7, 7]},
      {"L, one of three unanswered", "L", [7, 0, 7], [7, 7]},
      {"L, a short list", "L", [7, 2, 7], [3, 2, 3]},
      {"L, none answered", "L", [0], []},
      {"XL, none answered", "XL", [0, 0], []}
    ]

    for {name, size, answered, shown} <- rows do
      lists =
        for {count, column} <- Enum.with_index(answered, 1),
            do: list("Fall #{column}", List.duplicate({"Synthetic Fund", "0.1"}, count))

      drawn = draw(card(lists), size)
      assert {name, Enum.map(columns(drawn), &length/1)} == {name, shown}

      said = texts(drawn, "[data-role='rebounders-unanswered']")
      expected = if shown == [], do: ["Kein Wertpapier lieferte einen Wert."], else: []
      assert {name, said} == {name, expected}
    end
  end

  # User story (board ux-design-2026-11-25-sprint32/11 ⑤; D-15):
  # As the operator who wants to see what came back after the last crashes,
  # I want a name in more than one list marked by its name, a further fall
  # drawn as a loss and a list still inside its span said to be,
  # so that I see the repetition myself, with no score across crashes, and no
  # „Erholer“ colours a loss as a rebound.
  #
  # Acceptance criteria:
  # - „mehrfach“, the word also its tooltip, marks a name that stands in more
  #   than one drawn column; a name whose second place an L does not draw is
  #   not marked.
  # - A column says which window it follows and the span it is measured over.
  # - Each row's bar is its share of the list's largest figure, up or down.
  # - The ⓘ names the span and survivorship.
  test "a column names its window, its span, each rise by its sign and a repeated name" do
    first = [{"Climber", "0.5"}, {"Flat", "0"}, {"Sinker", "-0.2"}, {"Climber Two", "-0.3"}]
    second = [{"Climber", "0.115"}, {"Climber Two", "0.1"}]
    third = [{"Riser", "0.04"}, {"Diver", "-0.08"}]

    lists = [
      list("Synthetic dip", first),
      list(nil, second, %{key: "d:1", provisional: true}),
      list("Synthetic leg", third)
    ]

    drawn = draw(card(lists))

    assert columns(drawn) == [
             [
               {"Climber", ["mehrfach"], "+50,0%", "is-positive"},
               {"Flat", [], "0,0%", "is-flat"},
               {"Sinker", [], "-20,0%", "is-negative"},
               {"Climber Two", ["mehrfach"], "-30,0%", "is-negative"}
             ],
             [
               {"Climber", ["mehrfach"], "+11,5%", "is-positive"},
               {"Climber Two", ["mehrfach"], "+10,0%", "is-positive"}
             ],
             [{"Riser", [], "+4,0%", "is-positive"}, {"Diver", [], "-8,0%", "is-negative"}]
           ]

    assert drawn |> Floki.find("[data-role='rebounder-repeated']") |> Floki.attribute("title") ==
             List.duplicate("mehrfach", 4)

    # A list's bars are scaled to its largest figure, a fall's too (45 % of the
    # track).
    [_first, _second, third] = Floki.find(drawn, "[data-role='rebounders-list']")

    assert third |> Floki.find(".widget-bar__fill") |> Floki.attribute("style") ==
             ["width: 22.5%", "width: 45.0%"]

    # An L draws three rows of three windows each: „Climber Two“ stands once.
    marked = for column <- columns(draw(card(lists), "L")), {name, [_], _, _} <- column, do: name
    assert marked == ["Climber", "Climber"]

    assert texts(drawn, "[data-role='rebounders-list'] h3") ==
             ["Nach „Synthetic dip“", "Nach „ohne Namen“", "Nach „Synthetic leg“"]

    assert texts(drawn, "[data-role='rebounders-list'] .hint") == [
             "bis 3 Monate nach dem Tief des Fensters",
             "bis heute gemessen, vollständig am 20.06.2026",
             "bis 3 Monate nach dem Tief des Fensters"
           ]

    info = drawn |> texts("[data-role='section-info']") |> Enum.join(" ")
    assert info =~ "drei Kalendermonate"
    assert info =~ "Survivorship"
  end

  # User story (board 11 ⑤; ADR-0058 §6):
  # As the operator whose agent scopes a dashboard to a view, or whose crash
  # benchmark has not ended a fall yet,
  # I want the last three ended windows read over what the scope holds, and
  # an empty or failed read said for what it is,
  # so that no list stands for one the routes do not answer.
  #
  # Acceptance criteria:
  # - The windows are the newest three whose fall has ended, newest first;
  #   the running one, the newest of all, is none of them.
  # - „Im Depot“ on a dashboard scoped to a view reads the rankings route's
  #   list over that view; „Katalog“ reads what is not held too.
  # - No ended window and a failed read each have a sentence, and no column.
  test "the read is the last three ended windows over the scope" do
    %{keys: keys} = crash_world!()
    early = manual_window!("Synthetic early leg", -650, -600)
    late = manual_window!("Synthetic late leg", -58, -45)

    assert Rebounders.universe("catalogue", 7) == "catalogue"
    assert Rebounders.universe("held", nil) == "held"
    assert Rebounders.universe("held", 7) == "view:7"

    names = fn read -> Enum.map(read.lists, fn list -> Enum.map(list.entries, & &1.name) end) end
    universe = Rebounders.universe("held", view!("Alles", :all).id)
    read = Rebounders.read(universe)
    assert {read.state, read.universe} == {:ok, universe}
    assert Enum.map(read.lists, & &1.key) == [late, keys.dip, early]
    assert names.(read) == List.duplicate(["Synthetic Holding"], 3)

    for list <- read.lists do
      key = URI.encode_www_form(list.key)

      ranking =
        api_data("/api/v1/crashes/#{key}/rankings?list=rebounders&universe=#{universe}&limit=7")

      assert Enum.map(list.entries, &{&1.security_id, Decimal.to_string(&1.return, :normal)}) ==
               Enum.map(ranking["entries"], &{&1["security"]["id"], &1["return"]})
    end

    assert [["Synthetic Outsider", "Synthetic Holding"] | _] =
             names.(Rebounders.read("catalogue"))

    # A benchmark whose closes only rise has no window, ended or running,
    # but those stored by hand.
    for key <- [early, late], do: {:ok, _} = Crashes.delete_window(Actor.owner_ui(), key)
    rising = create_security!(name: "Synthetic Riser", ticker: "SRS")
    put_quotes!(rising, [{day(-300), "10"}, {day(-100), "20"}, {day(-1), "30"}])
    {:ok, _} = Settings.set_crash_benchmark(Actor.owner_ui(), rising.id)

    for {card, role, sentence} <- [
          {Rebounders.read("held"), "empty",
           "Kein beendetes Crash-Fenster in den Schlusskursen der Benchmark."},
          {:error, "failed", "Die Crash-Fenster konnten nicht geladen werden."}
        ] do
      drawn = draw(card, "L")
      assert {role, texts(drawn, "[data-role='rebounders-#{role}']")} == {role, [sentence]}
      assert {role, columns(drawn)} == {role, []}
    end
  end
end
