defmodule PortfolixirWeb.ApiV1BasisParamTest do
  # basis=short on the reads that state how their figures are computed
  # (ADR-0054, amendment of 2027-01-01, point 2): what it leaves out, what it
  # names, and that it cannot leave out a sentence that says something about
  # this one answer.
  #
  # group: :crash_benchmark -- the worlds choose the crash benchmark, one
  # settings row for the instance (see
  # test/invariants/metrics_carry_no_verdict_test.exs).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1, api_errors: 1]

  alias Portfolixir.Clock
  alias Portfolixir.Crashes.Rankings
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Api.V1.BasisParam
  alias PortfolixirWeb.Api.V1.StandingSentences
  alias PortfolixirWeb.ApiReads

  @registry "lib/portfolixir_web/controllers/api/v1/standing_sentences.txt"
  @refresh "PORTFOLIXIR_WRITE_STANDING_SENTENCES"

  # A read states its basis under one of these; a text below one of @stated is
  # part of it.
  @basis ~w(computation_basis basis basis_note valuation_note)
  @stated ~r/^(computation_basis|basis|\w+_basis|\w+_note)$/

  # Naming a shorter text in `omitted` costs as much as the text.
  @sentence 40
  @day ~r/\d{4}-\d\d-\d\d/

  # What a parameter can change in a read's basis, asked beside the plain read.
  @asked %{
    "/costs" => ["limit=1"],
    "/crashes" => ["min_depth=dip", "min_depth=crash"],
    "/crashes/comparison" => [
      "include_manual=true",
      "include_manual=true&universe=held&order=name&windows=1&limit=1",
      "include_manual=true&universe=view::view_id&order=back_first"
    ],
    "/external_flows" => ["limit=1"],
    "/income" => ["limit=1&transactions_limit=1"],
    "/movers" => ["window=day", "window=1y&limit=1", "window=ytd&include_unanswered=true"],
    "/performance" => ["year=2026", "calendar=true"],
    "/performance/bands" => [
      "level=total&scale=ttwror",
      "level=category&classification_id=:classification_id&category_id=:category_id",
      "level=security&sort=change&year=2026"
    ],
    "/performance/benchmark" => [
      "benchmark=security::security_id",
      "benchmark=security::security_id&year=2026"
    ],
    "/performance/contribution" => ["year=2026"],
    "/portfolios/:portfolio_id/allocation" => [
      "classification_id=:classification_id",
      "classification_id=:classification_id&view=:view_id&tax_context=true&min_drift=1"
    ],
    "/portfolios/:portfolio_id/holdings" => ["security_id=:security_id", "fields=security_id"],
    "/portfolios/:portfolio_id/income" => ["limit=1"],
    "/portfolios/:portfolio_id/policy_findings" => ["view=:view_id", "status=breached"],
    "/portfolios/:portfolio_id/risk" => ["view=:view_id&risk_free_rate=0.02&top_n=1"],
    "/predictions" => ["status=open&limit=1", "author=agent"],
    "/predictions/calibration" => ["author=operator", "model=example-model-1"],
    "/realized_gains" => ["limit=1&trades_limit=1"],
    "/sales/hindsight" => [
      "benchmark=rate:0.02",
      "benchmark=security::security_id&limit=1",
      "include=reinvestment"
    ],
    "/securities" => ["projection=full"],
    "/securities/:security_id/cycles" => ["include=aligned"],
    "/securities/:security_id/metrics" => ["as_of=2026-09-19"],
    "/securities/:security_id/trades" => ["from=2026-01-01&limit=1"],
    "/trading_activity" => ["from=2026-01-01&to=2026-12-31"],
    "/valuation" => ["include_positions=false"]
  }

  # User story (ADR-0054, amendment of 2027-01-01, point 2):
  # As the agent asking how the portfolio did,
  # I want the figures with what is particular to this answer's basis, and the
  # sentences I have read before named in place of repeated,
  # so that four fifths of an answer are not the same words each time, and I
  # still see that the figure has a basis and which part of it I did not read.
  #
  # Acceptance criteria:
  # - basis=short answers every key the full answer has but those `omitted`
  #   names by their path, and they are the full answer's own; basis=full, the
  #   empty value and no parameter answer the same, without `omitted`.
  # - The return of a view stays under 2,000 characters.
  # - Any other value is a 422 naming basis, before the read is looked up; a
  #   read that states no basis does not take the parameter.
  test "leaves out the sentences that are the same in every answer, and names them" do
    rows = ApiReads.every_read!()
    path = ApiReads.address("/views/:view_id/performance", rows)
    # Without the second it was read in, which two reads may not share.
    answer = &drop(ApiReads.answer(path <> &1), "data.as_of")
    full = answer.("")
    short = answer.("?basis=short")

    assert {omitted, kept} = Map.pop(short, "omitted")
    assert "data.computation_basis.gaps" in omitted
    assert Enum.reduce(omitted, full, &drop(&2, &1)) == kept

    assert kept["data"]["computation_basis"]["window"] ==
             full["data"]["computation_basis"]["window"]

    assert String.length(Jason.encode!(short)) < 2000

    for same <- ["?basis=full", "?basis="], do: assert(answer.(same) == full)

    for wrong <- ~w(brief SHORT short,full),
        unknown <- [path, "/api/v1/views/9000000000/performance"],
        do:
          assert(
            api_errors(unknown <> "?basis=#{wrong}") == %{"basis" => ["must be short or full"]}
          )

    assert api_errors("/api/v1/widgets?basis=short") == %{
             "basis" => ["is unknown: this request takes no parameters"]
           }

    refute Map.has_key?(ApiReads.answer("/api/v1/portfolios?basis=short"), "omitted")

    assert api_conn() |> get(path <> "0000?basis=short") |> json_response(404) |> Map.keys() == [
             "errors"
           ]
  end

  # User story (the same):
  # As the agent asking what moved today in a portfolio without a close,
  # I want the short form to still tell me why nothing could be measured,
  # so that a caveat of this answer is not taken for a sentence I have read.
  #
  # Acceptance criterion: a text under a registered key that is not letter for
  # letter the registered one is answered, and `omitted` does not name it.
  test "answers a registered key's text where it says something else this time" do
    world = base_world()
    buy!(world, create_security!(name: "Synthetic Unquoted", ticker: nil), quantity: "1")

    gaps = ["data", "contribution", "computation_basis", "gaps"]
    short = ApiReads.answer("/api/v1/movers?window=day&basis=short")

    assert get_in(short, gaps) =~ "so there is no day D"
    refute Enum.join(gaps, ".") in short["omitted"]

    # Over a week the same key holds the standing sentence, and is left out.
    week = ApiReads.answer("/api/v1/movers?window=week&basis=short")
    assert Enum.join(gaps, ".") in week["omitted"]
  end

  # User story (the same):
  # As the maintainer whose next sentence may say something about one answer
  # only,
  # I want the sentences left out held against what the reads answer in worlds
  # that differ,
  # so that the short form cannot swallow a fact in silence.
  #
  # Acceptance criteria:
  # - Every read is asked in two worlds that differ in currency, prices, dates
  #   and holder, the metric reads in every shape they answer, and each with the
  #   parameters that change its basis.
  # - A text that differs between two answers of a route is in both short forms:
  #   a sentence is left out only under the key, and letter for letter in the
  #   form, that standing_sentences.txt holds for its route.
  # - What that file holds is what the walk finds, no more and no less. Writing
  #   it anew: #{@refresh}=1 and this test.
  # - Nothing inside a list is left out, and no text shorter than its own name.
  # - Nor one that names today: the worlds are read on one day, so a bond's "as
  #   of today" is the same in all of them, and another sentence tomorrow.
  @tag :sweep
  test "no sentence that differs between two worlds is left out" do
    answers = worlds()
    standing = standing(answers)
    found = Enum.map(standing, &elem(&1, 0))

    if System.get_env(@refresh) do
      File.write!(@registry, StandingSentences.write(found, File.read!(@registry)))
    end

    stored = @registry |> File.read!() |> StandingSentences.parse()

    # A rule's own day reads as today's on the day it is written, and is found
    # from the next one on; until the file is written again it is answered in full.
    missing = for {sentence, text} <- standing, not (text =~ @day), do: sentence

    assert {stored -- found, missing -- stored} == {[], []},
           "#{@registry} does not hold what the reads answer. If the change is meant, run this " <>
             "test once with #{@refresh}=1, then again.\nno longer so: " <>
             "#{inspect(stored -- found, pretty: true)}\nnot in it: " <>
             inspect(missing -- stored, pretty: true)

    swallowed =
      for {route, answers} <- Enum.group_by(answers, &elem(&1, 0), &elem(&1, 1)),
          path <- answers |> Enum.flat_map(&left_out(route, &1)) |> Enum.uniq(),
          answers |> Enum.flat_map(&List.wrap(texts(&1)[path])) |> Enum.uniq() |> length() != 1,
          do: {route, path}

    assert swallowed == []
  end

  # --- the worlds: [{route, the whole answer}] ---

  defp worlds do
    shapes =
      for world <-
            ~w(hindsight trades contribution bands security_metrics risk cycles movers crashes)a,
          {path, data} <- ApiReads.payloads(world),
          do: {ApiReads.route(path), %{"data" => data}}

    other = [currency: "USD", close: 37, days: 400, holder: "Second Reader"]
    shapes ++ every_read([]) ++ every_read(other)
  end

  defp every_read(opts) do
    rows = ApiReads.every_read!(opts)
    bond = held_bond!(rows, Keyword.get(opts, :currency, "EUR"))

    tree =
      Enum.find(api_data("/api/v1/classifications"), &(&1["id"] == rows[":classification_id"]))

    rows = Map.put(rows, ":category_id", hd(tree["categories"])["id"])

    plain =
      for route <- ApiReads.routes() -- ["/dashboards/:id", "/crashes/:key/rankings"],
          query <- [nil | asked(route)],
          do: {route, ApiReads.address(route, rows, query)}

    windows = api_data("/api/v1/crashes?min_depth=dip")

    rankings =
      for %{"key" => key} <- windows["detected"] ++ windows["manual"],
          list <- Rankings.lists(),
          rest <- ["", "&universe=held&projection=full&limit=1"],
          path = "/api/v1/crashes/#{key}/rankings?list=#{list}#{rest}",
          do: {ApiReads.route(path), path}

    answers(plain ++ rankings ++ [{"/securities/:id", "/api/v1/securities/#{bond.id}"}])
  end

  # Nearly four hundred reads in all, most of which walk every day again: four
  # at once, so that a busy machine does not stretch them past the test's time.
  defp answers(addresses) do
    addresses
    |> Task.async_stream(fn {route, path} -> {route, ApiReads.answer(path)} end,
      max_concurrency: 4,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, answer} -> answer end)
  end

  # A portfolio's read and a view's take what the read over every portfolio
  # takes, and a portfolio's narrows to a view.
  defp asked(route) do
    case Regex.run(~r"^/(portfolios/:portfolio_id|views/:view_id)(/.+)$", route) do
      [_route, "portfolios" <> _id, read] when is_map_key(@asked, read) ->
        ["view=:view_id" | @asked[read]]

      [_route, _scope, read] ->
        Map.get(@asked, route, Map.get(@asked, read, []))

      nil ->
        Map.get(@asked, route, [])
    end
  end

  defp held_bond!(%{":portfolio_id" => portfolio_id} = rows, currency) do
    bond =
      create_security!(
        name: "Synthetic Bond",
        ticker: nil,
        currency: currency,
        asset_class: "government_bond",
        coupon_rate: "2.5",
        face_value: "100",
        maturity_date: Date.add(Clock.today(), 900)
      )

    world = %{
      portfolio: Portfolios.get_portfolio(portfolio_id),
      cash: Portfolios.get_cash_account(rows["cash_accounts"]),
      depot: Portfolios.get_securities_account(rows["securities_accounts"])
    }

    buy!(world, bond,
      quantity: "20",
      price: "98",
      currency: currency,
      date: Date.add(Clock.today(), -9)
    )

    put_quote!(bond, Clock.today(), "97.25")
    bond
  end

  # --- the sentences ---

  # What the registry must hold: for each read that states a basis, the texts
  # of it that are one and the same in every answer that has them, and that at
  # least two answers have.
  defp standing(answers) do
    for {route, answers} <- Enum.group_by(answers, &elem(&1, 0), &elem(&1, 1)),
        Enum.any?(answers, &states_basis?/1),
        {path, texts} <-
          answers |> Enum.flat_map(&texts/1) |> Enum.group_by(&elem(&1, 0), &elem(&1, 1)),
        match?([_text, _again | _more], texts),
        [text] <- [Enum.uniq(texts)],
        not String.contains?(text, Date.to_iso8601(Clock.today())),
        do: {{route, path, StandingSentences.digest(text)}, text}
  end

  defp states_basis?(%{} = map) do
    Enum.any?(map, fn
      {"basis", basis} -> is_map(basis)
      {key, _value} when key in @basis -> true
      {_key, value} -> states_basis?(value)
    end)
  end

  defp states_basis?(_value), do: false

  # Every sentence of an answer's basis by its key path, none inside a list.
  defp texts(answer, path \\ [], stated \\ false)

  defp texts(%{} = map, path, stated) do
    for {key, value} <- map,
        found <- texts(value, [key | path], stated or key =~ @stated),
        into: %{},
        do: found
  end

  defp texts(text, path, true) when is_binary(text) and byte_size(text) >= @sentence,
    do: %{(path |> Enum.reverse() |> Enum.join(".")) => text}

  defp texts(_value, _path, _stated), do: %{}

  defp left_out(route, answer),
    do:
      route |> BasisParam.short(Jason.encode!(answer)) |> Jason.decode!() |> Map.fetch!("omitted")

  defp drop(answer, path), do: answer |> pop_in(String.split(path, ".")) |> elem(1)
end
