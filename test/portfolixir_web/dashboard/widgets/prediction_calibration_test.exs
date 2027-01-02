defmodule PortfolixirWeb.Dashboard.Widgets.PredictionCalibrationTest do
  # The module of the section „Kalibrierung“, drawn without a page, as the
  # Predictions tab and a dashboard draw it. Its figures against the API are
  # test/portfolixir_web/live/predictions_live_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, entries: 2, text: 2, texts: 2]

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

  defp report(calls),
    do:
      calls
      |> Calibration.report()
      |> Map.put(:computation_basis, Calibration.computation_basis())

  defp draw(calls),
    do:
      (&PredictionCalibration.body/1)
      |> render_component(report: report(calls))
      |> document()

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

    assert entries(below, "#prediction-bands") == [
             {"0.50–0.59", %{"Resolved" => "1", "Mean stated %" => "55.0"}},
             {"0.60–0.69", %{"Resolved" => "0", "Mean stated %" => "—"}},
             {"0.70–0.79", %{"Resolved" => "19", "Mean stated %" => "70.0"}},
             {"0.80–0.89", %{"Resolved" => "0", "Mean stated %" => "—"}},
             {"0.90–0.99", %{"Resolved" => "0", "Mean stated %" => "—"}}
           ]

    from = draw(seventies ++ misses.(5) ++ fifties)

    assert Floki.find(from, ".prediction-bands__why") == []
    assert texts(from, "#prediction-bands td[data-lead]") |> Enum.at(2) == "75.0"

    few = fn count, mean ->
      %{"Hit rate %" => "too few", "Resolved" => count, "Mean stated %" => mean}
    end

    assert entries(from, "#prediction-bands") == [
             {"0.50–0.59", few.("1", "55.0")},
             {"0.60–0.69", few.("0", "—")},
             {"0.70–0.79",
              %{"Hit rate %" => "75.0", "Resolved" => "20", "Mean stated %" => "70.0"}},
             {"0.80–0.89", few.("0", "—")},
             {"0.90–0.99", few.("0", "—")}
           ]
  end

  # User story (Sprint 46 G6):
  # As the operator asking how good the calls were,
  # I want four figures two by two and each model as one line,
  # so that I see the figures first, and read what one means when I ask.
  #
  # Acceptance criteria:
  # - The Brier score and the hit rate stand with their standard error, the hit
  #   rate over the mean stated probability; the sharpness; the count resolved.
  # - What each is computed from, that a lower Brier score is the better one and
  #   from how many calls on a band has a hit rate is the ⓘ's.
  # - A model is one entry under its author's, its Brier score the figure a
  #   phone shows, its standard errors opened with it.
  test "four figures, explained behind the ⓘ, and an entry per model" do
    drawn =
      draw(
        calls(3, :agent, "model-alpha-2", "0.70", :hit) ++ calls(1, :operator, nil, "0.80", :miss)
      )

    assert for(
             cell <- Floki.find(drawn, "[data-role='prediction-figures'] .figure-grid__cell"),
             do:
               {text(cell, "dt"), text(cell, "dd[data-figure]"),
                texts(cell, ".figure-grid__line")}
           ) == [
             {"Brier score", "0.228 ± 0.138", []},
             {"Sharpness", "0.23", []},
             {"Hit rate", "75.0% ± 25.0\u00A0pp", ["mean stated 72.5%"]},
             {"Resolved", "4", []}
           ]

    assert Floki.find(drawn, "[data-role='prediction-figures'] small:not(.value-suffix)") == []
    said = calls(1, :operator, nil, "0.80", :hit) |> report() |> PredictionCalibration.info()
    assert Enum.any?(said, &(&1 =~ "Lower is better."))
    assert Enum.any?(said, &(&1 =~ "from 20 resolved predictions"))

    assert for({name, _figures} <- entries(drawn, "#prediction-groups"), do: name) ==
             ["Operator", "Agent · all models", "model-alpha-2"]

    assert texts(drawn, "#prediction-groups td[data-lead]") == ["0.640", "0.090", "0.090"]
  end

  # User story:
  # As the operator reading the report in German,
  # I want every standard error of a hit rate in percentage points, and none
  # where one call has none,
  # so that the card and a model's entry do not read as different things.
  test "a hit rate's error is in percentage points on the card and in an entry" do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")

    drawn =
      draw(
        calls(1, :operator, nil, "0.80", :hit) ++
          calls(1, :agent, "model-alpha-2", "0.70", :hit) ++
          calls(1, :agent, "model-alpha-3", "0.60", :hit) ++
          calls(1, :agent, "model-alpha-3", "0.60", :miss)
      )

    figures = texts(drawn, "[data-role='prediction-figures'] dd[data-figure]")
    assert Enum.any?(figures, &String.ends_with?(&1, " ± 25,0\u00A0Pp"))

    assert for(
             {name, figures} <- entries(drawn, "#prediction-groups"),
             do: {name, figures["Trefferquote %"], error(figures)}
           ) == [
             {"Operator", "100,0", "—"},
             {"Agent · alle Modelle", "66,7", "33,3"},
             {"model-alpha-2", "100,0", "—"},
             {"model-alpha-3", "50,0", "50,0"}
           ]
  end

  # The one figure of an entry that is in percentage points.
  defp error(figures) do
    [error] = for {name, figure} <- figures, String.ends_with?(name, " Pp"), do: figure
    error
  end
end
