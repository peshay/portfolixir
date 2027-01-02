defmodule PortfolixirWeb.Dashboard.Widgets.DistanceToHighTest do
  # The module of the widget „Abstand zum Hoch“, drawn without a page from
  # rows as its read gives them. Its figures, its order and its count against
  # GET /api/v1/securities/:id/metrics are
  # test/portfolixir_web/live/dashboard_distance_widget_test.exs.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.DashboardFixtures, only: [item: 4]
  import Portfolixir.WorldFixtures, only: [view!: 2]
  import PortfolixirWeb.PageHelpers, only: [classes: 2, document: 1, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.DistanceToHigh
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  defp draw(size, card) do
    [item] = Widget.items([item("distance_to_high", size, 1, 1)], nil, [])
    document(render_component(&DistanceToHigh.widget/1, item: item, card: card))
  end

  # A row of the read: its name and currency, and its high, its distance and
  # its largest drawdown, each `nil` where the metrics read refuses.
  defp row({name, currency, high, distance, drawdown}) do
    decimal = &(&1 && Decimal.new(&1))

    %{
      security_id: 1,
      name: name,
      currency: currency,
      high: decimal.(high),
      high_date: high && ~D[2026-01-10],
      distance: decimal.(distance),
      drawdown: decimal.(drawdown)
    }
  end

  defp card(rows), do: %{state: :ok, rows: Enum.map(rows, &row/1)}

  # User story (the closing act of Sprint 39, the accessibility pass):
  # As the operator who hears the widget read out under a 440 px tile,
  # I want each row's cells in the order the screen draws them, the
  # distance named as the high and the drawdown are,
  # so that what I hear is what I see.
  #
  # Acceptance criteria:
  # - At both sizes each row's cells stand in the markup as the row under
  #   440 px draws them: the name, the distance, its bar (which says nothing),
  #   the 52-week high, the largest drawdown, the three figures each with
  #   its label, which has the unit the figure leaves out (Sprint 46).
  # - The head's columns follow the cells' order, so each cell's column
  #   head is its own; „Abstand %“ stands over the distance and the bar. The
  #   head a phone draws in its place names the two parts of a row's first line
  #   and is for the eye alone.
  # - An L's footer says that the full size has the 52-week high, for the widths
  #   that leave it out (test/browser/dashboard_lists.js); an XL, which has it at
  #   every width, says nothing of it.
  test "the rows read in the order a narrow tile draws them" do
    rows = card([{"Synthetic Fund", "EUR", "120", "-0.25", "-0.4"}])

    for size <- ~w(L XL) do
      page = draw(size, rows)

      assert texts(page, "[data-role='distance-row'] > *") ==
               [
                 "Synthetic Fund",
                 "Abstand % −25,0",
                 "",
                 "52W-Hoch 120,00",
                 "max. Rückgang % −40,0"
               ],
             size

      assert for(
               th <- Floki.find(page, "thead th"),
               do: {text(th), th |> Floki.attribute("colspan") |> List.first()}
             ) ==
               [
                 {"Wertpapier", nil},
                 {"Abstand %", "2"},
                 {"52W-Hoch", nil},
                 {"Größter Rückgang %", nil}
               ],
             size

      assert texts(page, ".widget-distance-head[aria-hidden='true'] > span") ==
               ["Wertpapier", "Abstand %"]

      assert texts(page, "[data-role='distance-foot-high']") ==
               if(size == "L", do: ["52W-Hoch in voller Größe"], else: [])
    end
  end

  # User story:
  # As the operator whose view was deleted while the page read it, or
  # holds nothing today,
  # I want the widget to say which of the two it is,
  # so that an empty list never stands for a failed read.
  #
  # Acceptance criteria:
  # - The read of a view that no longer exists answers no rows but
  #   :no_view, drawn „Die Abstände konnten nicht geladen werden.“.
  # - A view that holds nothing answers no rows, drawn „Kein Wertpapier in
  #   dieser Ansicht im Bestand.“; neither draws a table.
  test "a deleted view reads apart from an empty one" do
    [empty, gone] = for name <- ["Leer", "Weg"], do: view!(name, [])
    {:ok, _} = Buckets.delete_view(Actor.owner_ui(), gone)

    for {view, answer, sentence} <- [
          {gone, %{state: :no_view}, "Die Abstände konnten nicht geladen werden."},
          {empty, %{state: :ok, rows: []}, "Kein Wertpapier in dieser Ansicht im Bestand."}
        ] do
      assert DistanceToHigh.read(view.id) == answer
      page = draw("L", answer)

      assert texts(page, "[data-role='distance-failed'], [data-role='distance-empty']") == [
               sentence
             ]

      assert Floki.find(page, "[data-role='distance-table']") == []
    end
  end

  # User story (Sprint 39 R1):
  # As the operator holding a security with no close in the last year,
  # beside one quoted in another currency,
  # I want its row to say that there is no high, and each high its own
  # currency,
  # so that a missing figure never reads as a zero and no amount reads in
  # a currency it is not in.
  #
  # Acceptance criteria:
  # - A row without a high reads „—“ for its high, its distance and its
  #   largest drawdown; its bar's track is kept (so its row is as tall as
  #   the others), draws no fill and is marked as having no figure.
  # - With highs in two currencies each carries its own and the footer's
  #   line names none; in one currency the line names it once.
  test "a security with no 52-week high, and highs in two currencies" do
    euro = {"Synthetic Euro Fund", "EUR", "120", "-0.25", "-0.25"}
    dollar = {"Synthetic Dollar Fund", "USD", "60", "-0.05", "-0.1"}
    unquoted = {"Synthetic Unquoted Bond", "GBP", nil, nil, nil}

    for {rows, highs, foot} <- [
          {[euro, dollar, unquoted], ["120,00 EUR", "60,00 USD", "—"], []},
          {[euro, unquoted], ["120,00", "—"], ["Kurse in EUR"]},
          {[unquoted], ["—"], []}
        ] do
      page = draw("L", card(rows))
      assert texts(page, "[data-role='distance-high']") == highs
      assert texts(page, "[data-role='distance-foot']") == foot

      last = page |> Floki.find("[data-role='distance-row']") |> List.last()

      for role <- ~w(value drawdown),
          do: assert(text(last, "[data-role='distance-#{role}']") == "—")

      assert "is-none" in classes(last, "[data-anatomy='bar']")
      assert Floki.find(last, ".widget-bar__fill") == []
    end
  end

  # User story (the test review of 2026-12-22):
  # As the operator who shows the dashboard with the privacy mode on,
  # I want the widget drawn with highs in two currencies as it is in one,
  # so that hiding my amounts never takes the page away.
  #
  # Acceptance criteria:
  # - With highs in two currencies each hidden high is one bar, followed by
  #   its currency; in one currency it is the bar alone.
  # - No high's digits stand anywhere in the widget; the distances stay.
  test "in the privacy mode a high in one of two currencies is a bar" do
    PrivacyMode.put(true)
    euro = {"Synthetic Euro Fund", "EUR", "120", "-0.25", "-0.25"}
    dollar = {"Synthetic Dollar Fund", "USD", "60", "-0.05", "-0.1"}

    for {rows, currencies} <- [{[euro, dollar], ["EUR", "USD"]}, {[euro], [""]}] do
      page = draw("L", card(rows))
      highs = Floki.find(page, "[data-role='distance-high']")

      assert Enum.map(highs, &text/1) == currencies
      assert Enum.map(highs, &length(Floki.find(&1, ".pf-mask"))) == Enum.map(rows, fn _ -> 1 end)
      refute Floki.raw_html(page) =~ ~r/120,00|60,00/
      assert "−25,0" in texts(page, "[data-role='distance-value']")
    end
  end
end
