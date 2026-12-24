defmodule Portfolixir.Portfolios.Performance.BandsMemoTest do
  # The stacked chart's bands under ADR-0039's memo (I34 step 1, Sprint 29
  # P1), with the derived layer ON (the test config keeps it off, so the
  # async engine suite never sees a hit). The memo table is global, hence
  # async: false.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      deposit!: 4,
      put_quotes!: 2,
      put_rate!: 3,
      tree!: 1,
      view_over!: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Derived.Memo
  alias Portfolixir.Derived.Registry
  alias Portfolixir.DerivedConfig
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance.Bands

  @today ~D[2026-06-30]

  setup do
    Memo.reset()
    on_exit(&Memo.reset/0)
    DerivedConfig.enable!(lifetimes: [])
    :ok
  end

  # -- the synthetic world ------------------------------------------------------
  #
  # Invented figures only. One EUR-base portfolio with a EUR and a USD cash
  # account, each with its own depot; EUR/USD 1.25 (a reciprocal that
  # terminates, so every figure is exact). The tree "Strategy": Alpha in
  # Growth, Beta and Ucorp in Income.
  defp world! do
    world = base_world(name: "Bands memo", cash_name: "Cash EUR", depot_name: "Depot EUR")

    usd =
      world.portfolio
      |> add_depot(cash_currency: "USD", cash_name: "Cash USD", depot_name: "Depot USD")
      |> Map.put(:portfolio, world.portfolio)

    [alpha, beta] = Enum.map(~w(Alpha Beta), &create_security!(name: &1))
    ucorp = create_security!(name: "Ucorp", currency: "USD")
    start = ~D[2025-12-01]

    put_rate!("USD", start, "1.25")
    deposit!(world, "10000", start)
    deposit!(usd, "1000", start, currency: "USD")
    buy!(world, alpha, quantity: "10", price: "100", date: start)
    buy!(world, beta, quantity: "20", price: "50", date: ~D[2026-02-02])
    buy!(usd, ucorp, quantity: "5", price: "80", date: start, currency: "USD")
    put_quotes!(alpha, [{start, "100"}, {~D[2026-03-02], "110"}])
    put_quotes!(beta, [{~D[2026-02-02], "50"}, {~D[2026-04-01], "55"}])
    put_quotes!(ucorp, [{start, "80"}, {~D[2026-06-01], "90"}])

    tree = tree!("Strategy")
    growth = category!(tree, "Growth")
    income = category!(tree, "Income")
    assign!(alpha, growth)
    for security <- [beta, ucorp], do: assign!(security, income)

    %{world: world, alpha: alpha, beta: beta, tree: tree, growth: growth, income: income}
  end

  # The two scopes a stack is read in: one portfolio, and a view across
  # portfolios, Everything unless `opts` name one.
  defp read(w, scope, opts) do
    opts = Keyword.merge([today: @today, classification_id: w.tree.id], opts)

    {:ok, result} =
      case scope do
        :portfolio -> Bands.for_portfolio(w.world.portfolio.id, opts)
        :everything -> Bands.for_view(opts[:view], opts)
      end

    result
  end

  # User story (I34 step 1, Sprint 29 P1; ADR-0039 §2, FR-53; the owner's
  # case of 2026-11-10):
  # As the operator looking at 3 years, then 1 year, then 3 years again on
  # the stacked value chart,
  # I want each request's bands served as their own derived value,
  # so that a period I already looked at is not walked a second time, and
  # never shows another request's bands.
  #
  # Acceptance criteria, in a portfolio and across portfolios:
  # - `performance_bands` and `performance_view_bands` live for the request.
  # - Requests that differ in the walk's end date, the period, the view, the
  #   level, the sort, the scale, the category or the classification, and
  #   across portfolios in the base currency, are entries of their own: the
  #   first read of each is computed, never another's answer, and the
  #   repeated read is the remembered one, unchanged.
  # - A custom range, and a calendar year past today, are computed on every
  #   read and never remembered.
  # - The bands' walk fills no walk analytic and no contribution table.
  test "every request's bands are remembered, each under its own entry" do
    w = world!()
    depot_alone = view_over!([w.world.depot], [])
    cash_alone = view_over!([], [w.world.cash])

    requests = [
      [period: "3y"],
      [period: "3y", view: depot_alone.id],
      [period: "3y", view: cash_alone.id],
      [period: "3y", today: ~D[2026-06-29]],
      [period: "1y"],
      [period: "max"],
      [period: {:year, 2026}],
      [period: "3y", level: :total],
      [period: "3y", level: :security],
      [period: "3y", sort: :change],
      [period: "3y", scale: :ttwror],
      [period: "3y", category_id: w.income.id],
      [period: "3y", category_id: :unclassified],
      [period: "3y", classification_id: nil]
    ]

    never_kept = [[period: {:range, ~D[2026-02-01], ~D[2026-05-31]}], [period: {:year, 2027}]]

    for {scope, analytic, requests} <- [
          {:portfolio, :performance_bands, requests},
          {:everything, :performance_view_bands,
           requests ++ [[period: "3y", base_currency: "USD"]]}
        ] do
      for request <- requests do
        label = "#{scope} #{inspect(request)}"
        computed = read(w, scope, request)
        refute MemoProbe.marked?(computed), "#{label}: another request's answer"
        MemoProbe.mark!()
        again = read(w, scope, request)
        assert MemoProbe.marked?(again), "#{label}: walked again"
        assert MemoProbe.unmarked(again) == computed, label
      end

      assert [%{start_date: ~D[2026-02-01]}, %{bands: []}] =
               Enum.map(never_kept, &read(w, scope, &1))

      assert MemoProbe.entries()[analytic] == length(requests), "#{scope}: a range is kept"
      assert Registry.lifetime(analytic) == :request
    end

    assert Enum.sort(Map.keys(MemoProbe.entries())) == [
             :performance_bands,
             :performance_view_bands
           ]
  end

  # User story (I34 step 2, Sprint 31 P2):
  # As the operator switching to a period whose chart is remembered,
  # I want the page to find the remembered bands without starting a walk,
  # so that it can draw them at once instead of a "computing" skeleton.
  #
  # Acceptance criteria:
  # - `cached_for_view/2` answers `{:ok, bands}` only when the memo holds the
  #   request's bands for the current data version, the very answer
  #   `for_view/2` gave; it never computes and never stores.
  # - Before a read, after a write that bumps the basis, for a custom range
  #   and with the derived layer off it answers `:miss`; so does a request
  #   `for_view/2` refuses.
  test "the cached read answers a current hit only, and never computes" do
    w = world!()
    seen = [period: "1y", classification_id: w.tree.id, today: @today]
    ranged = Keyword.put(seen, :period, {:range, ~D[2026-02-01], ~D[2026-05-31]})

    assert Bands.cached_for_view(nil, seen) == :miss
    assert MemoProbe.entries() == %{}

    answer = read(w, :everything, seen)
    read(w, :everything, ranged)
    assert Bands.cached_for_view(nil, seen) == {:ok, answer}
    assert Bands.cached_for_view(nil, ranged) == :miss

    for {option, other} <- [period: "3y", level: :security, level: :nope] do
      assert Bands.cached_for_view(nil, Keyword.put(seen, option, other)) == :miss,
             "#{option}: #{other}"
    end

    assert DerivedConfig.with_layer_off(fn -> Bands.cached_for_view(nil, seen) end) == :miss

    put_quotes!(w.alpha, [{~D[2026-06-15], "130"}])
    assert Bands.cached_for_view(nil, seen) == :miss
    assert MemoProbe.entries() == %{performance_view_bands: 1}
  end

  # -- every write that moves the bands invalidates them --------------------------

  # Every kind of write and the scopes whose request it moves. A category
  # change and a rename move the category stack, read in the portfolio, not
  # the security stack, read across portfolios: no tree groups that one.
  defp writes(w) do
    [
      {"a booking", [:portfolio, :everything],
       fn -> buy!(w.world, w.alpha, quantity: "4", price: "105", date: ~D[2026-05-04]) end},
      {"a quote", [:portfolio, :everything],
       fn -> put_quotes!(w.alpha, [{~D[2026-06-15], "130"}]) end},
      {"a category change", [:portfolio], fn -> assign!(w.beta, w.growth) end},
      {"an FX rate", [:portfolio, :everything],
       fn -> put_rate!("USD", ~D[2026-06-01], "1.6") end},
      {"a renamed category", [:portfolio],
       fn ->
         {:ok, _} = Classifications.update_category(Actor.owner_ui(), w.income, %{name: "Yield"})
       end},
      {"a renamed classification", [:portfolio],
       fn ->
         tree = Classifications.get_classification(w.tree.id)

         {:ok, _} =
           Classifications.update_classification(Actor.owner_ui(), tree, %{name: "Sleeves"})
       end}
    ]
  end

  @requests [portfolio: [period: "ytd"], everything: [period: "max", level: :security]]

  # User story (I34 step 1, Sprint 29 P1; ADR-0039 §4 "versioned", §5 I4):
  # As the operator who just booked, priced, filed or renamed something,
  # I want the next stacked chart to show it,
  # so that a remembered chart is never older than my records.
  #
  # Acceptance criteria:
  # - Before each write, the repeated read is a hit (the memo is there to be
  #   invalidated).
  # - After a booking, a quote, a category change, an FX rate and a renamed
  #   category or classification, the next read in a portfolio and across
  #   portfolios is not the remembered answer: it equals a read with the
  #   derived layer off, but for the instant of its walk, and differs from
  #   the answer before the write where the write moves that request, and
  #   only there.
  test "after every kind of write that moves the bands the next read is a fresh one" do
    w = world!()

    for {label, moved, write} <- writes(w) do
      before = Map.new(@requests, fn {scope, opts} -> {scope, read(w, scope, opts)} end)
      MemoProbe.mark!()

      for {scope, opts} <- @requests do
        assert MemoProbe.marked?(read(w, scope, opts)), "#{label}: #{scope} was not remembered"
      end

      write.()

      for {scope, opts} <- @requests do
        now = read(w, scope, opts)
        fresh = DerivedConfig.with_layer_off(fn -> read(w, scope, opts) end)

        refute MemoProbe.marked?(now), "#{label}: a remembered #{scope} outlived the write"
        assert figures(now) == figures(fresh), "#{label}, #{scope}"

        changed? = figures(now) != figures(before[scope])
        assert changed? == scope in moved, "#{label}, #{scope}: moved or not"
      end
    end
  end

  # The answer without the instant its walk was computed, which a
  # recomputation moves.
  defp figures(answer), do: answer |> MemoProbe.unmarked() |> Map.delete(:as_of)
end
