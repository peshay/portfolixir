defmodule PortfolixirWeb.Dashboard.Widgets.CrashesTest do
  # The module of the widget „Crashes im Vergleich“, drawn without a page.
  # Its figures against the crash routes, and its switch, are
  # test/portfolixir_web/live/dashboard_crashes_widget_test.exs.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use Portfolixir.DataCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.CrashFixtures, only: [crash_world!: 0, manual_window!: 3]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import Portfolixir.WorldFixtures, only: [day: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Crashes
  alias PortfolixirWeb.Format

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  defp draw(card) do
    [item] = Widget.items([item("crashes", "L", 1, 1)], nil, [])

    document(render_component(&Crashes.widget/1, item: item, universe: card.universe, card: card))
  end

  defp role(name), do: "[data-role='crash-#{name}']"

  # User story (board ux-design-2026-11-25-sprint32/11 ③):
  # As the operator comparing the falls,
  # I want the running one first, the others newest first as the Risk tab
  # orders them, and for each that recovered after how many days,
  # so that I see how long the last ones took.
  #
  # Acceptance criteria:
  # - Of two windows that began on one day the detected one stands before the
  #   one stored by hand.
  # - „Erholt“ counts the days from a window's low to its recovery; the
  #   running window, whose dates end „läuft“, and one stored by hand have
  #   none.
  # - The table draws the newest four; the counts are those of every window.
  test "the windows stand in the Risk tab's order, each with its days to recover" do
    %{keys: keys} = crash_world!()
    same_day = manual_window!("Synthetic same-day fall", -60, -45)
    recent = manual_window!("Synthetic recent fall", -20, -10)

    # A universe nobody offers is the depot's.
    assert Enum.map(~w(held catalogue broker), &Crashes.universe/1) == ~w(held catalogue held)

    card = Crashes.read("held")
    ordered = [keys.running, recent, keys.dip, same_day, keys.old]
    assert Enum.map(card.windows, & &1.key) == ordered
    assert {card.count, card.detected, card.recovered} == {5, 3, 2}

    drawn = draw(card)

    rows =
      for row <- Floki.find(drawn, role("window")) do
        {row |> Floki.attribute("data-key") |> hd(), text(row, "th [data-name-slot]"),
         text(row, role("recovered"))}
      end

    assert rows == [
             {keys.running, "ohne Namen", "—"},
             {recent, "Synthetic recent fall", "—"},
             {keys.dip, "Synthetic dip", "10 Tage"},
             {same_day, "Synthetic same-day fall", "—"}
           ]

    running = "seit #{Format.date(day(-35))}, läuft"
    assert text(drawn, "#{role("window")}[data-key='#{keys.running}'] small") == running
    assert text(drawn, "[data-slot='line']") == "Synthetic Crash Index · ohne Namen · #{running}"
  end

  # A window as the read gives it: detected, recovered.
  defp window(changes) do
    Map.merge(
      %{
        key: "d:1:2026-03-02",
        name: nil,
        kind: "detected",
        start: ~D[2026-03-02],
        trough: ~D[2026-03-20],
        recovered_on: ~D[2026-05-29],
        provisional: false,
        benchmark_return: Decimal.new("-0.16"),
        lowest: %{security_id: 2, name: "Synthetic Holding", return: Decimal.new("-0.25")}
      },
      changes
    )
  end

  defp card(windows) do
    %{
      state: :ok,
      universe: "held",
      benchmark: %{id: 1, name: "Synthetic Calm Index"},
      windows: windows,
      count: length(windows),
      detected: length(windows),
      recovered: length(windows)
    }
  end

  # User story (Sprint 38 C2; board 03):
  # As the operator whose benchmark fell once, or never by a tenth,
  # I want one window shown as whole as four, and none said in words,
  # so that a single fall reads at a glance and an empty tile is never read
  # as a missing figure.
  #
  # Acceptance criteria:
  # - The one window is the figure, the line, one row and one of one; its
  #   dates name the year once where both lie in it. A window with no
  #   answered security shows a dash.
  # - With none there is one quiet line, no figure, no companions and no
  #   table; the footer still names the benchmark.
  test "one window is figure, line and row, and none is said in words" do
    tables = [
      {"one", %{}, "02.03. → 20.03.2026", "-25,0%", "Synthetic Holding -25,0%"},
      {"over new year, unanswered", %{start: ~D[2025-12-20], lowest: nil},
       "20.12.2025 → 20.03.2026", "—", "—"}
    ]

    for {name, changes, dates, lowest, lowest_named} <- tables do
      drawn = draw(card([window(changes)]))

      assert {name, text(drawn, "[data-role='crashes-newest'] .widget-figure__value")} ==
               {name, "-16,0%"}

      assert {name, text(drawn, "[data-slot='line']")} ==
               {name, "Synthetic Calm Index · ohne Namen · " <> dates}

      companions =
        for part <- ~w(count lowest recovered), do: text(drawn, "[data-role='crashes-#{part}']")

      assert {name, companions} ==
               {name, ["Fenster 1", "Tiefstes im Depot " <> lowest, "Erholt 1 von 1"]}

      assert {name, texts(drawn, "#{role("window")} > *")} ==
               {name, ["ohne Namen " <> dates, "-16,0%", lowest_named, "70 Tage"]}
    end

    none = draw(card([]))

    assert text(none, "[data-role='crashes-empty']") ==
             "Kein Crash-Fenster in den Schlusskursen des Benchmarks."

    for selector <-
          [
            "[data-role='crashes-newest']",
            "[data-slot='companions']",
            "[data-role='crashes-table']"
          ],
        do: assert({selector, Floki.find(none, selector)} == {selector, []})

    assert text(none, "[data-role='widget-scope']") =~ "Synthetic Calm Index"
  end
end
