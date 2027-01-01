defmodule PortfolixirWeb.Dashboard.Widgets.PredictionCalibrationTest do
  # The module of the section „Kalibrierung“, drawn without a page, as the
  # Predictions tab and a dashboard draw it. Its figures against the API are
  # test/portfolixir_web/live/predictions_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias Portfolixir.Predictions.Calibration
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Predictions.Resolution
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration

  # `n` resolved calls of one author, as the calibration read answers them.
  defp calls(n, author, model, probability, outcome) do
    call = %{
      prediction: %Prediction{
        author: author,
        model: model,
        probability: Decimal.new(probability)
      },
      resolution: %Resolution{
        status: :resolved,
        outcome: outcome,
        start_on: ~D[2026-09-01],
        end_on: ~D[2026-12-15]
      }
    }

    List.duplicate(call, n)
  end

  defp draw(calls) do
    report =
      calls
      |> Calibration.report()
      |> Map.put(:computation_basis, Calibration.computation_basis())

    (&PredictionCalibration.body/1) |> render_component(report: report) |> document()
  end

  # User story (ADR-0055 §4):
  # As the operator opening a link to the report,
  # I want a model in it that no stored one can be to filter nothing,
  # so that a broken link shows the whole report instead of an error.
  test "a model filters only where a stored one can be spelled so" do
    longest = String.duplicate("m", 100)

    for {value, model} <- [
          {"model-alpha-3", "model-alpha-3"},
          {longest, longest},
          {longest <> "m", nil},
          {"", nil},
          {<<0>>, nil},
          {"model\x01x", nil},
          {"a\nb", nil},
          {"a\u200Bb", nil},
          {<<255>>, nil},
          {%{"0" => "model-alpha-3"}, nil},
          {nil, nil}
        ] do
      assert {value, PredictionCalibration.model(value)} == {value, model}
    end
  end

  # User story (ADR-0055 §4 condition 1):
  # As the operator with a small sample,
  # I want the bands to say why they show no hit rate yet, and to show it once a
  # band has enough calls,
  # so that a few calls in a band never read as a calibration.
  test "the bands say why below 20 calls and show a hit rate from 20" do
    seventies = calls(15, :agent, "model-alpha-2", "0.70", :hit)
    misses = &calls(&1, :agent, "model-alpha-2", "0.70", :miss)
    fifties = calls(1, :operator, nil, "0.55", :hit)

    below = draw(seventies ++ misses.(4) ++ fifties)

    assert text(below, ".prediction-bands__why") ==
             "A hit rate per band shows from 20 resolved predictions in the band; none has " <>
               "reached 20 yet. Until then the Brier score with its standard error carries " <>
               "the finding."

    assert text(below, ".prediction-bands__counts") ==
             "Resolved per band: 0.50–0.59: 1 · 0.60–0.69: 0 · 0.70–0.79: 19 · " <>
               "0.80–0.89: 0 · 0.90–0.99: 0"

    assert Floki.find(below, "[data-role='prediction-bands'] table") == []

    from = draw(seventies ++ misses.(5) ++ fifties)

    assert Floki.find(from, ".prediction-bands__why, .prediction-bands__counts") == []

    assert texts(from, "[data-role='prediction-bands'] tbody tr") == [
             "0.50–0.59 1 55.0% too few · 1 of 20",
             "0.60–0.69 0 — too few · 0 of 20",
             "0.70–0.79 20 70.0% 75.0%",
             "0.80–0.89 0 — too few · 0 of 20",
             "0.90–0.99 0 — too few · 0 of 20"
           ]
  end

  # User story:
  # As the operator reading the report in German,
  # I want every standard error of a hit rate in percentage points, and none
  # where one call has none,
  # so that the card, the table and the phone's rows do not read as different
  # things.
  test "a hit rate's error is in percentage points on the card, in the table and its phone rows" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    drawn =
      draw(
        calls(1, :operator, nil, "0.80", :hit) ++
          calls(1, :agent, "model-alpha-2", "0.70", :hit) ++
          calls(1, :agent, "model-alpha-3", "0.60", :hit) ++
          calls(1, :agent, "model-alpha-3", "0.60", :miss)
      )

    assert text(drawn, "[data-role='prediction-hit-rate'] .stat__sub") ==
             "± 25,0\u00A0Pp Standardfehler · Ø angegeben 67,5\u00A0%"

    rows = [
      {"Operator —", "100,0\u00A0% ± —"},
      {"Agent alle Modelle", "66,7\u00A0% ± 33,3\u00A0Pp"},
      {"Agent model-alpha-2", "100,0\u00A0% ± —"},
      {"Agent model-alpha-3", "50,0\u00A0% ± 50,0\u00A0Pp"}
    ]

    table =
      for row <- Floki.find(drawn, "#prediction-groups-table tbody tr") do
        [author, model, _resolved, _brier, _sharpness, hit_rate, _mean] = texts(row, "td")
        {"#{author} #{model}", String.replace(hit_rate, "±\u00A0", "±")}
      end

    assert table == rows

    assert texts(drawn, "#prediction-groups-phone-rows .phone-row__figure2") ==
             for({_name, hit_rate} <- rows, do: "Trefferquote #{hit_rate}")
  end
end
