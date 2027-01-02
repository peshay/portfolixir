defmodule PortfolixirWeb.Dashboard.Widgets.PredictionListTest do
  # The module of the section „Alle Prognosen“, drawn without a page, as the
  # Predictions tab and a dashboard draw it. Its rows against the API are
  # test/portfolixir_web/live/predictions_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, minus: 1, text: 2, texts: 2]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Predictions.Resolution
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList
  alias PortfolixirWeb.Format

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
  #
  # Acceptance criteria (Sprint 46 G7):
  # - An entry is its security with the probability as the figure a phone shows;
  #   the state, the excess in percentage points and the day it was made are
  #   columns of their own.
  # - The claim and its author stand under every entry, open or not; an
  #   unresolved call's reason with them.
  test "a call is an entry with its state, its excess and the day it was made" do
    hit = [status: :resolved, outcome: :hit, excess: Decimal.new("0.1")]
    miss = [status: :resolved, outcome: :miss, excess: Decimal.new("-0.05")]
    unresolved = [status: :unresolved, reason: :no_start_close]

    # locale, call, its state, its excess, and the reason under it
    rows = [
      {"en", call(1, -10, hit), "hit", "+10.00", ""},
      {"de", call(1, -10, hit), "getroffen", "+10,00", ""},
      {"en", call(2, -10, miss), "missed", minus("-5.00"), ""},
      {"de", call(2, -10, miss), "verfehlt", minus("-5,00"), ""},
      {"en", call(3, -10, unresolved), "not resolved", "—", "no start close · "},
      {"de", call(3, -10, unresolved), "nicht aufgelöst", "—", "kein Startkurs · "},
      {"en", call(4, -2, status: :open), "open · waiting for the close", "—", ""},
      {"de", call(4, -2, status: :open), "offen · wartet auf den Schlusskurs", "—", ""},
      {"en", call(5, 60, status: :open), "open · 60 days left", "—", ""},
      {"de", call(5, 60, status: :open), "offen · noch 60 Tage", "—", ""}
    ]

    for {locale, call, state, excess, reason} <- rows do
      Gettext.put_locale(PortfolixirWeb.Gettext, locale)

      drawn =
        (&PredictionList.table/1)
        |> render_component(answer: answer(call), count: 1)
        |> document()

      [probability, _state, in_points, _made] = texts(drawn, "thead th.num")
      assert String.ends_with?(probability, " %")
      assert String.ends_with?(in_points, if(locale == "de", do: " Pp", else: " pp"))

      assert {locale, texts(drawn, "#prediction-entries tbody td.num")} ==
               {locale, ["70", state, excess, Format.date(~D[2026-09-01])]}

      assert texts(drawn, "td[data-lead]") == ["70"]

      until = Format.date(call.prediction.resolves_on)

      assert {locale, text(drawn, ".entries__note")} ==
               {locale,
                if(locale == "de",
                  do: "Steigt bis #{until} · #{reason}Operator",
                  else: "Rises by #{until} · #{reason}Operator"
                )}

      assert Floki.find(drawn, ".is-positive, .is-negative") == [], "#{locale} #{state}"
    end
  end
end
