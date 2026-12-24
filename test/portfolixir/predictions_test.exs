defmodule Portfolixir.PredictionsTest do
  # ADR-0055 §§1-2 (risk tier: a record that must never change). The write
  # path of the predictions table, its bounds and every way of bending a
  # prediction, each refused. The database half of the permanence (a raw
  # UPDATE, DELETE and TRUNCATE) is pinned in
  # test/portfolixir/journal/append_only_test.exs.
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Derived.BlastRadius
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Journal
  alias Portfolixir.Knowledge
  alias Portfolixir.Portfolios
  alias Portfolixir.Predictions
  alias Portfolixir.Predictions.Prediction
  alias Portfolixir.Repo

  # 2026-11-05 14:30 UTC: the made day is 2026-11-05.
  @now ~U[2026-11-05 14:30:00.123456Z]

  defp agent, do: Actor.api_token_rw("research-agent")
  defp operator, do: Actor.owner_ui()

  defp security!(name \\ "Forecast Co.") do
    create_security!(name: name, ticker: nil, asset_class: "equity")
  end

  defp benchmark!(name \\ "World Index") do
    {:ok, security} =
      Catalog.create_security(operator(), %{
        name: name,
        currency_code: "EUR",
        asset_class: "etf",
        is_benchmark: true
      })

    # A benchmark security needs a stored quote: one old close, far from every
    # date a call here reads.
    put_quote!(security, ~D[2020-01-02], "100")
    security
  end

  defp note!(security) do
    {:ok, note} =
      Knowledge.append_note(operator(), %{
        security_id: security.id,
        author: "agent",
        kind: "thesis",
        body: "Margins widen as the new plant ramps up.",
        source_quality: "primary",
        as_of: ~D[2026-11-01]
      })

    note
  end

  defp attrs(security, extra \\ %{}) do
    Map.merge(
      %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.70",
        "benchmark" => "rate:0",
        "resolves_on" => "2027-05-05",
        "model" => "example-model-1"
      },
      extra
    )
  end

  defp create(actor, attrs), do: Predictions.create_prediction(actor, attrs, now: @now)

  defp count, do: Repo.aggregate(Prediction, :count, :id)

  # What a table's row answers: the stored field, or the message that refuses
  # it, with nothing stored.
  defp answer(field, attrs, now) do
    before = count()

    case Predictions.create_prediction(agent(), attrs, now: now) do
      {:ok, prediction} ->
        Map.fetch!(prediction, field)

      {:error, changeset} ->
        assert count() == before
        assert [message] = errors_on(changeset)[field]
        message
    end
  end

  # User story (ADR-0055 §1):
  # As the operator's agent stating a view on a security,
  # I want to record one call — a direction against a benchmark by a date,
  # with my probability and the model I run on —
  # so that the call can be scored later against what the prices did.
  #
  # Acceptance criteria:
  # - The prediction stores the security, direction, probability as a
  #   Decimal of two places, the benchmark as its kind and its security or
  #   rate, resolves_on, the model, the linked note and the rationale.
  # - made_at is the server's clock; author and actor come from the
  #   credential: agent and the token's name for a token, operator and none
  #   for the pages.
  # - The write is journaled as `prediction` / create under the token.
  describe "create_prediction/3" do
    test "stores an agent's call against a benchmark security and journals it under the token" do
      security = security!()
      benchmark = benchmark!()
      note = note!(security)

      assert {:ok, %Prediction{} = prediction} =
               create(
                 agent(),
                 attrs(security, %{
                   "probability" => "0.7",
                   "benchmark" => "security:#{benchmark.id}",
                   "note_id" => note.id,
                   "rationale" => "The thesis entry's plant ramp-up, priced in by spring."
                 })
               )

      assert prediction.security_id == security.id
      assert prediction.direction == :outperform
      assert prediction.probability == Decimal.new("0.70")
      assert prediction.benchmark_kind == :security
      assert prediction.benchmark_security_id == benchmark.id
      assert prediction.benchmark_rate == nil
      assert Prediction.benchmark(prediction) == "security:#{benchmark.id}"
      assert prediction.resolves_on == ~D[2027-05-05]
      assert prediction.made_at == @now
      assert prediction.author == :agent
      assert prediction.actor == "research-agent"
      assert prediction.model == "example-model-1"
      assert prediction.note_id == note.id
      assert prediction.rationale =~ "plant ramp-up"

      stored = Predictions.get_prediction(prediction.id)
      assert stored.probability == Decimal.new("0.70")
      assert stored.made_at == @now

      assert [entry] = Journal.list_entries(resource_type: "prediction")
      assert entry.operation == :create
      assert entry.actor_type == :api_token_rw
      assert entry.actor_label == "research-agent"
      assert entry.resource_id == to_string(prediction.id)
      assert entry.after["probability"] == "0.70"
      assert entry.after["author"] == "agent"
    end

    test "an operator's call carries no model and a rate benchmark keeps its rate" do
      security = security!()

      assert {:ok, prediction} =
               create(
                 operator(),
                 attrs(security, %{
                   "direction" => "underperform",
                   "probability" => "0.55",
                   "benchmark" => "rate:0.02"
                 })
                 |> Map.delete("model")
               )

      assert prediction.author == :operator
      assert prediction.actor == nil
      assert prediction.model == nil
      assert prediction.direction == :underperform
      assert prediction.benchmark_kind == :rate
      assert prediction.benchmark_rate == Decimal.new("0.02")
      assert prediction.benchmark_security_id == nil
      assert Prediction.benchmark(prediction) == "rate:0.02"

      assert [entry] = Journal.list_entries(resource_type: "prediction")
      assert entry.actor_type == :owner_ui
    end

    test "without a clock given, made_at is the server's time now" do
      security = security!()
      before = DateTime.utc_now()

      assert {:ok, prediction} =
               Predictions.create_prediction(
                 agent(),
                 attrs(security, %{
                   "resolves_on" => Date.to_iso8601(Date.add(Date.utc_today(), 30))
                 })
               )

      assert DateTime.compare(prediction.made_at, before) != :lt
      assert DateTime.compare(prediction.made_at, DateTime.utc_now()) != :gt
    end

    test "a clock without a sub-second part is stored at microsecond precision" do
      now = ~U[2026-11-05 15:00:00Z]

      assert {:ok, prediction} =
               Predictions.create_prediction(agent(), attrs(security!()), now: now)

      assert prediction.made_at == ~U[2026-11-05 15:00:00.000000Z]
      assert Prediction.made_on(prediction) == ~D[2026-11-05]
    end

    # A test or a script may pass the values themselves under atom keys, the API
    # and the companion their strings.
    test "a direction given as its atom is stored; another shape or none is refused" do
      security = security!()

      rows = [
        {:underperform, :underperform},
        {1, "is invalid"},
        {"sideways_zz", "must be outperform or underperform"},
        {"", "can't be blank"}
      ]

      got =
        for {given, _answer} <- rows do
          {given, answer(:direction, attrs(security, %{"direction" => given}), @now)}
        end

      assert got == rows
      assert_raise ArgumentError, fn -> String.to_existing_atom("sideways_zz") end

      values = %{
        security_id: security.id,
        direction: :underperform,
        probability: Decimal.new("0.65"),
        benchmark: "rate:0",
        resolves_on: ~D[2027-05-05],
        model: "example-model-1"
      }

      assert answer(:direction, values, @now) == :underperform
    end
  end

  # User story (ADR-0055 §1):
  # As the operator who reads the calibration report,
  # I want a call stated between 50 and 99 % and due within 7 to 1,830 days,
  # so that each one can be scored, and none only after everyone forgot it.
  #
  # Acceptance criteria:
  # - A probability is a decimal string, or a Decimal, from 0.50 to 0.99 in
  #   steps of 0.01, never a float; below 0.50 the refusal names the opposite
  #   call: the other direction and its probability.
  # - resolves_on lies 7 to 1,830 days after the UTC day made, whatever the
  #   hour.
  # - A refused call stores nothing.
  describe "the bounds of a call" do
    test "a probability is a decimal string from 0.50 to 0.99 in steps of 0.01" do
      security = security!()
      shape = ~s(must be a decimal string from "0.50" to "0.99", such as "0.70")

      opposite =
        "must be at least 0.50: a call below 50 % is the opposite call, so record it as "

      certain = "must be at most 0.99: a call stated as certain cannot be scored for calibration"

      rows = [
        {"0.50", "outperform", Decimal.new("0.50")},
        {"0.99", "outperform", Decimal.new("0.99")},
        {Decimal.new("0.65"), "outperform", Decimal.new("0.65")},
        {"0.49", "outperform", opposite <> "underperform with probability 0.51"},
        {"0.49", "underperform", opposite <> "outperform with probability 0.51"},
        {"0.49", nil, opposite <> "the other direction with probability 0.51"},
        {"1.00", "outperform", certain},
        {"0.555", "outperform", "must be in steps of 0.01, such as 0.55 or 0.56"},
        {0.7, "outperform", shape},
        {1, "outperform", shape},
        {"NaN", "outperform", shape},
        {Decimal.new("NaN"), "outperform", shape},
        {"seventy", "outperform", shape}
      ]

      got =
        for {probability, direction, _answer} <- rows do
          given = %{"probability" => probability, "direction" => direction}
          {probability, direction, answer(:probability, attrs(security, given), @now)}
        end

      assert got == rows
    end

    test "resolves_on lies 7 to 1,830 days after the UTC day made" do
      security = security!()
      day_end = ~U[2026-11-05 23:59:59.999999Z]
      made = "after the day the prediction is made (2026-11-05, UTC): "
      too_soon = "must be at least 7 days " <> made <> "2026-11-12 or later"
      too_late = "must be at most 1830 days " <> made <> "2031-11-09 or earlier"

      rows = [
        {@now, ~D[2026-11-11], too_soon},
        {@now, ~D[2026-11-12], ~D[2026-11-12]},
        {@now, ~D[2031-11-09], ~D[2031-11-09]},
        {@now, ~D[2031-11-10], too_late},
        {day_end, ~D[2026-11-11], too_soon},
        {day_end, ~D[2026-11-12], ~D[2026-11-12]}
      ]

      got =
        for {now, resolves_on, _answer} <- rows do
          given = %{"resolves_on" => Date.to_iso8601(resolves_on)}
          {now, resolves_on, answer(:resolves_on, attrs(security, given), now)}
        end

      assert got == rows
    end

    # User story (ADR-0055 amendment of 2026-11-05, §3):
    # As the operator's agent naming a fixed-rate benchmark,
    # I want a rate above 1 refused with the fraction form named,
    # so that rate:5 meant as 5 % is never stored as 500 % a year on a record
    # nobody can correct.
    #
    # Acceptance criteria:
    # - rate:1 (100 % a year) and rate:-0.999999 (the engine's floor) are
    #   accepted; a higher rate is refused on benchmark, the message naming
    #   the fraction form (rate:0.02 is 2 % a year).
    # - The database refuses a raw row above 1 by its own CHECK.
    test "a fixed rate is a fraction from -0.999999 to 1" do
      security = security!()

      for rate <- ["1", "-0.999999", "0.02"] do
        given = attrs(security, %{"benchmark" => "rate:" <> rate})
        assert answer(:benchmark_rate, given, @now) == Decimal.new(rate)
      end

      for rate <- ["1.000001", "5", "10"] do
        given = attrs(security, %{"benchmark" => "rate:" <> rate})
        assert {:error, changeset} = create(agent(), given)
        assert [message] = errors_on(changeset).benchmark
        assert message =~ "a fraction from -0.999999 to 1"
        assert message =~ "rate:0.02 is 2 % a year"
      end

      assert_raise Postgrex.Error, ~r/predictions_benchmark_rate_cap_check/, fn ->
        Repo.transaction(fn ->
          Repo.query!(
            "SELECT set_config('portfolixir.journal_actor', 'system_job:rate-cap', true)"
          )

          Repo.query!(
            "INSERT INTO predictions (security_id, direction, probability, benchmark_kind, " <>
              "benchmark_rate, resolves_on, made_at, author) " <>
              "VALUES ($1, 'outperform', 0.70, 'rate', 5, " <>
              "(now() AT TIME ZONE 'UTC')::date + 30, now() AT TIME ZONE 'UTC', 'operator')",
            [security.id]
          )
        end)
      end
    end
  end

  # User story (ADR-0055 §§1-2):
  # As the operator who reads the calibration report,
  # I want every way of bending a prediction refused at the write,
  # so that the report scores only calls stated plainly, ahead of their
  # outcome, by an author who cannot hide which model made them.
  #
  # Acceptance criteria (each refused, nothing stored):
  # - a caller-supplied made_at, author or actor;
  # - an agent's write without a model, an operator's write with one;
  # - a note_id of another security;
  # - a benchmark security without a stored quote, the security itself as
  #   its benchmark, a malformed benchmark or none.
  describe "create_prediction/3 refuses" do
    setup do
      %{security: security!()}
    end

    test "a caller-supplied made_at, author or actor", %{security: security} do
      for {key, value} <- [
            {"made_at", "2020-01-01T00:00:00Z"},
            {"author", "operator"},
            {"actor", "someone-else"}
          ] do
        assert {:error, changeset} = create(agent(), Map.put(attrs(security), key, value))
        field = if is_atom(key), do: key, else: String.to_existing_atom(key)
        assert [message] = errors_on(changeset)[field]
        assert message =~ "cannot be given"
      end

      assert count() == 0
    end

    test "an agent's write without a model, an operator's with one", %{security: security} do
      for model <- [nil, "", "   "] do
        assert {:error, changeset} =
                 create(agent(), Map.put(attrs(security), "model", model))

        assert ["is required for an agent's prediction: name the model you run on"] =
                 errors_on(changeset).model
      end

      assert {:error, changeset} = create(agent(), Map.delete(attrs(security), "model"))
      assert [_required] = errors_on(changeset).model

      assert {:error, changeset} = create(operator(), attrs(security))

      assert ["is recorded only for an agent's prediction; the operator's carries none"] =
               errors_on(changeset).model

      assert {:error, changeset} =
               create(agent(), attrs(security, %{"model" => String.duplicate("m", 101)}))

      assert [too_long] = errors_on(changeset).model
      assert too_long =~ "100"

      assert count() == 0
    end

    test "a note_id of another security, and one that does not exist", %{security: security} do
      other_note = note!(security!("Other Co."))

      assert {:error, changeset} =
               create(agent(), attrs(security, %{"note_id" => other_note.id}))

      assert ["must reference a research-log entry of the same security"] =
               errors_on(changeset).note_id

      assert {:error, changeset} = create(agent(), attrs(security, %{"note_id" => 999_999_999}))

      assert ["must reference a research-log entry of the same security"] =
               errors_on(changeset).note_id

      assert count() == 0
    end

    # ADR-0046's amendment of 2026-11-07: the flag `is_benchmark` gates
    # nothing; any other security with a stored quote is a benchmark
    # (catalog/benchmark_security_test.exs).
    test "a benchmark security with no stored quote, the security itself, or none",
         %{security: security} do
      plain = security!("Plain Co.")
      shape = "must be security:<id> of a benchmark security or rate:<decimal>, such as rate:0"

      rate =
        "rate must be an annual rate as a fraction from -0.999999 to 1: rate:0.02 is 2 % a " <>
          "year, rate:1 is 100 %, rate:0 the absolute call"

      rows = [
        {"security:#{plain.id}", "has no stored quote"},
        {"security:999999999", "is not a benchmark security"},
        {"security:#{security.id}", "must differ from the security the call is about"},
        {nil, "can't be blank"},
        {"", "can't be blank"},
        {"index", shape},
        {"security:abc", shape},
        {"security:-1", shape},
        {"security:0", shape},
        # One above the largest id the column holds.
        {"security:9223372036854775808", shape},
        {7, shape},
        {"rate:abc", rate},
        {"rate:11", rate},
        {"rate:NaN", rate}
      ]

      got =
        for {benchmark, _message} <- rows do
          {benchmark, answer(:benchmark, attrs(security, %{"benchmark" => benchmark}), @now)}
        end

      assert got == rows

      without = Map.delete(attrs(security), "benchmark")
      assert answer(:benchmark, without, @now) == "can't be blank"

      put_quote!(plain, ~D[2026-11-02], "10")
      refute plain.is_benchmark
      quoted = attrs(security, %{"benchmark" => "security:#{plain.id}"})
      assert answer(:benchmark_security_id, quoted, @now) == plain.id
    end

    test "a security that does not exist, beside every other field's refusal" do
      gone = %{"security_id" => 999_999_999, "direction" => "sideways"}
      assert {:error, changeset} = create(agent(), Map.merge(attrs(security!()), gone))

      errors = errors_on(changeset)
      assert errors.security_id == ["does not exist"]
      assert errors.direction == ["must be outperform or underperform"]
      assert count() == 0
    end

    test "invisible characters in the model and an overlong rationale", %{security: security} do
      assert {:error, changeset} =
               create(agent(), attrs(security, %{"model" => "example#{<<0x200B::utf8>>}model"}))

      assert [_invisible] = errors_on(changeset).model

      assert {:error, changeset} =
               create(agent(), attrs(security, %{"rationale" => String.duplicate("r", 4001)}))

      assert [too_long] = errors_on(changeset).rationale
      assert too_long =~ "4000"
      assert count() == 0
    end
  end

  # User story (ADR-0055 §5, the storage half; the status is
  # predictions/resolution_test.exs):
  # As the agent coming back to its calls,
  # I want to read one prediction and list them by security, author, model
  # and the date they resolve on,
  # so that I can find the calls that are due.
  #
  # Acceptance criteria:
  # - get_prediction/1 answers the struct or nil.
  # - list_predictions/2 filters by security_id, author, model and
  #   due_before (open, resolves_on on or before the date), newest first; an
  #   author outside the set matches nothing and mints no atom.
  describe "get_prediction/1 and list_predictions/2" do
    test "filter by security, author, model and due_before" do
      a = security!("Alpha Co.")
      b = security!("Beta Co.")

      {:ok, p1} = create(agent(), attrs(a, %{"resolves_on" => "2026-12-01"}))

      {:ok, p2} =
        create(agent(), attrs(b, %{"resolves_on" => "2027-06-01", "model" => "example-model-2"}))

      {:ok, p3} =
        create(operator(), attrs(a, %{"resolves_on" => "2027-01-01"}) |> Map.delete("model"))

      assert Predictions.get_prediction(p1.id).id == p1.id
      assert Predictions.get_prediction(999_999_999) == nil

      # The made day (2026-11-05) is today: every call here is still open.
      ids = fn filters ->
        filters |> Predictions.list_predictions(today: ~D[2026-11-05]) |> Enum.map(& &1.id)
      end

      assert ids.([]) == [p3.id, p2.id, p1.id]
      assert ids.(security_id: a.id) == [p3.id, p1.id]
      assert ids.(author: :agent) == [p2.id, p1.id]
      assert ids.(author: "operator") == [p3.id]
      assert ids.(author: "nobody_zz") == []
      assert ids.(model: "example-model-2") == [p2.id]
      assert ids.(due_before: ~D[2027-01-01]) == [p3.id, p1.id]
      assert ids.(due_before: ~D[2026-11-30]) == []
      assert ids.(security_id: a.id, author: :agent, due_before: ~D[2027-12-31]) == [p1.id]
      assert ids.(limit: 1) == [p3.id]
      assert_raise ArgumentError, fn -> String.to_existing_atom("nobody_zz") end
    end
  end

  # User story (#1365):
  # As the operator removing a security's benchmark flag,
  # I want to know how many recorded predictions keep measuring against it,
  # so that I read that the flag only gates new calls, not the recorded ones.
  #
  # Acceptance criteria:
  # - Counts the predictions whose benchmark is the security, of every
  #   author; a call about the security itself is not counted.
  # - A security no prediction measures against counts 0.
  describe "count_measuring_against/1" do
    test "counts the predictions that name the security as their benchmark" do
      index = benchmark!("Measured Index")
      other = benchmark!("Other Index")
      a = security!("Alpha Co.")

      {:ok, _} = create(agent(), attrs(a, %{"benchmark" => "security:#{index.id}"}))

      {:ok, _} =
        create(
          operator(),
          attrs(a, %{"benchmark" => "security:#{index.id}"}) |> Map.delete("model")
        )

      {:ok, _} = create(agent(), attrs(a, %{"benchmark" => "security:#{other.id}"}))
      # A call about the index itself measures against a rate, not against it.
      {:ok, _} = create(agent(), attrs(index))

      assert Predictions.count_measuring_against(index.id) == 2
      assert Predictions.count_measuring_against(other.id) == 1
      assert Predictions.count_measuring_against(a.id) == 0
    end
  end

  # User story (the model chips of the calibration report):
  # As the operator filtering the calibration report by model,
  # I want every model an agent has named offered as a chip,
  # so that a model's calls are one click away, whichever filter is on.
  #
  # Acceptance criteria:
  # - The distinct models of every stored prediction, sorted by name; an
  #   operator's call, which names none, adds nothing.
  describe "list_models/0" do
    test "the distinct models the agent named, by name" do
      a = security!("Alpha Co.")

      {:ok, _} = create(agent(), attrs(a, %{"model" => "example-model-2"}))
      {:ok, _} = create(agent(), attrs(a, %{"model" => "example-model-1"}))
      {:ok, _} = create(agent(), attrs(a, %{"model" => "example-model-2"}))
      {:ok, _} = create(operator(), attrs(a) |> Map.delete("model"))

      assert Predictions.list_models() == ["example-model-1", "example-model-2"]
    end
  end

  # User story (ADR-0055 §3):
  # As the operator whose pages are served from derived values,
  # I want a prediction — a record no walk, quote, rate or rule reads — to
  # leave every portfolio's and every security's derived values current,
  # so that an agent recording calls does not keep the refresher
  # recomputing them.
  #
  # Acceptance criteria:
  # - A prediction write leaves a portfolio's basis version and every
  #   security's unchanged, the called one's and the benchmark's included.
  # - Resolved per struct: a record of another shape still widens.
  test "a prediction moves no portfolio's and no security's derived values" do
    {:ok, portfolio} =
      Portfolios.create_portfolio(operator(), %{name: "Radius Folio", base_currency_code: "EUR"})

    [called | _] = securities = for name <- ~w(Alpha Beta), do: security!(name <> " Radius Co.")
    index = benchmark!("Radius Index")

    bases = [
      DataVersion.portfolio_basis(portfolio.id)
      | Enum.map([index | securities], &DataVersion.security_basis(&1.id))
    ]

    before = Enum.map(bases, &DataVersion.current/1)
    call = attrs(called, %{"benchmark" => "security:#{index.id}"})
    assert {:ok, _prediction} = create(agent(), call)
    assert Enum.map(bases, &DataVersion.current/1) == before

    assert BlastRadius.for_write("prediction", %Prediction{}) == []
    assert BlastRadius.for_write("prediction", %{security_id: 1}) == :all
    assert BlastRadius.securities_for_write("prediction", %Prediction{}) == []
  end
end
