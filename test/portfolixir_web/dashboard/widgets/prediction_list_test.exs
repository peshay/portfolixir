defmodule PortfolixirWeb.Dashboard.Widgets.PredictionListTest do
  # The module of the section „Alle Prognosen“, drawn without a page, as the
  # Predictions tab and a dashboard draw it. Its rows against the API are
  # test/portfolixir_web/live/predictions_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Predictions.Resolution
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList

  @today ~D[2026-12-25]

  # One call of the list's read, `days` away from its day.
  defp call(id, days, resolution) do
    %{
      prediction: %Prediction{
        id: id,
        author: :operator,
        direction: :outperform,
        probability: Decimal.new("0.70"),
        benchmark_kind: :rate,
        benchmark_rate: Decimal.new(0),
        made_at: ~U[2026-09-01 12:00:00.000000Z],
        resolves_on: Date.add(@today, days),
        security_id: 1,
        security: %Security{id: 1, name: "Synthetic Gearworks AG"}
      },
      resolution:
        struct!(
          Resolution,
          [start_on: ~D[2026-09-01], end_on: Date.add(@today, days)] ++ resolution
        )
    }
  end

  # The answer the list draws from, `call` its only one.
  defp answer(%{prediction: %{id: id}} = call),
    do: %{ids: %{nil => [id]}, calls: %{id => call}, today: @today}

  # User story:
  # As the operator scanning every call across securities,
  # I want each one's state in words of one form, and its excess without a gain
  # or loss colour,
  # so that a green figure beside "missed" does not read as a verdict.
  test "a call's state and its excess, in the table and in its phone row" do
    hit = [status: :resolved, outcome: :hit, excess: Decimal.new("0.1")]
    miss = [status: :resolved, outcome: :miss, excess: Decimal.new("-0.05")]
    unresolved = [status: :unresolved, reason: :no_start_close]

    # locale, call, the table's badge and excess, the phone row's figure and state
    rows = [
      {"en", call(1, -10, hit), {"hit", "+10.00\u00A0pp"}, {"+10.00\u00A0pp", "hit"}},
      {"de", call(1, -10, hit), {"getroffen", "+10,00\u00A0Pp"}, {"+10,00\u00A0Pp", "getroffen"}},
      {"en", call(2, -10, miss), {"missed", "−5.00\u00A0pp"}, {"−5.00\u00A0pp", "missed"}},
      {"de", call(2, -10, miss), {"verfehlt", "−5,00\u00A0Pp"}, {"−5,00\u00A0Pp", "verfehlt"}},
      {"en", call(3, -10, unresolved), {"not resolved", "—"}, {"—", "no start close"}},
      {"de", call(3, -10, unresolved), {"nicht aufgelöst", "—"}, {"—", "kein Startkurs"}},
      {"en", call(4, -2, status: :open), {"open · waiting for the close", "—"},
       {"—", "waiting for the close"}},
      {"de", call(4, -2, status: :open), {"offen · wartet auf den Schlusskurs", "—"},
       {"—", "wartet auf Schlusskurs"}},
      {"en", call(5, 60, status: :open), {"open · 60 days left", "—"}, {"60 days left", "open"}},
      {"de", call(5, 60, status: :open), {"offen · noch 60 Tage", "—"}, {"noch 60 Tage", "offen"}}
    ]

    for {locale, call, table, phone} <- rows do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      drawn =
        (&PredictionList.table/1)
        |> render_component(answer: answer(call), count: 1)
        |> document()

      row = "#prediction-list-table tbody tr"

      assert {locale, {text(drawn, "#{row} .badge"), text(drawn, "#{row} td:last-child")},
              {text(drawn, ".phone-row__figure"), text(drawn, ".phone-row__figure2")}} ==
               {locale, table, phone}

      assert Floki.find(drawn, ".is-positive, .is-negative") == [], "#{locale} #{inspect(table)}"
    end
  end
end
