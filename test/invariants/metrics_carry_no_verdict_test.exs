defmodule Portfolixir.Invariants.MetricsCarryNoVerdictTest do
  @moduledoc """
  ADR-0047 §7 and identity **I6**: no metric payload carries a signal, a
  recommendation, a rating, a score or an action, and no widget draws one.

  This is the level (a)/(d) boundary made **mechanical** rather than
  remembered. Level (a) reports what the series did — an SMA-50 above an
  SMA-200 is two numbers and a distance. The *rule* that reads a cross-over is
  FR-43, gated at B3.6; scoring whether such a rule works is level (c), and
  replaying it over a history that did not have it is level (d), which is out.

  The check walks the **rendered** payload, not the source, because the
  payload is what a reviewer and an agent both read. The basis is walked like
  everything else: a verdict added as a key of it is one on the payload.
  """
  # The gate it backs, as registered in scope_b7_gate_registry_test.exs:
  #   gate:nongoal.advice
  #
  # group: :crash_benchmark -- the async modules that choose the crash
  # benchmark never run at the same time (the closing act of Sprint 29). The
  # choice is one settings row for the instance (settings_key_index), taken
  # under an advisory lock on its key, and a sandboxed test never commits: a
  # module choosing beside another one waited on the other's lock and row
  # until that test ended, into the 15 s query timeout under load. The key
  # is the setting's, so no fixture of a test's own avoids it.
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, deposit!: 3, policy_rule!: 4]

  import PortfolixirWeb.ApiReads, only: [seed_series!: 3]

  alias Portfolixir.Clock
  alias PortfolixirWeb.ApiReads
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.DistanceToHigh
  alias PortfolixirWeb.Dashboard.Widgets.OwnRules
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens
  alias PortfolixirWeb.Risk.CrashSection

  # The five words ADR-0047 §7 names, plus the two the neighbouring gates use
  # for the same thing (B3.6 rules, B3.7 push delivery). Matched as substrings
  # of a key, so `signal_strength` or `buy_score` cannot slip in under a
  # compound name.
  @forbidden ~w(signal recommend rating score action alert verdict advice)

  # Words that tell the operator what to do with a price, in the two
  # languages the screen speaks (AGENTS.md, „no advice“; board 05: „ohne
  # ‚günstig‘ oder ‚Kaufchance‘“). Matched case-folded as substrings.
  @verdict_words ~w(buy sell cheap bargain opportunity kauf verkauf günstig chance schnäppchen
                    empfehl) ++ @forbidden

  # What advice is said in (AGENTS.md, „Advice“). A booking's own fields hold
  # two of them, so a key with one is registered at its read.
  @advice_verbs ~w(buy sell hold wait)

  # {the read, its routes under /api/v1, the world it is walked over
  # (`ApiReads.payloads/1`), keys the walk must meet, so that a block renamed or missing
  # cannot pass empty, what it holds of the words above for a booking or in its
  # own prose: a key, or `key: value` with the value's first 40 characters}
  @reads [
    {"a security's metrics", ["/securities/:security_id/metrics"], :security_metrics,
     ~w(computation_basis insufficient_data), []},
    {"a portfolio's risk", ["/portfolios/:portfolio_id/risk"], :risk,
     ~w(metrics volatility correlations pairs excluded hhi), []},
    {"the trade reads", ["/realized_gains", "/securities/:security_id/trades"], :trades,
     ~w(annualized_return annualized_return_reason),
     ~w(avg_buy_price avg_sell_price buy_fees buy_taxes sell_fees sell_taxes) ++
       ["bound: from/to: each leg is filtered by its own"]},
    {"what a sale missed", ["/sales/hindsight"], :hindsight,
     ~w(spans status reinvestment benchmark),
     ~w(buy_id days_to_first_buy share_of_buy) ++ ["reason: no_buy_within_30_days"]},
    {"performance and contribution",
     for(
       form <- ["", "/portfolios/:portfolio_id", "/views/:view_id"],
       read <- ["/performance", "/performance/contribution"],
       do: form <> read
     ), :contribution,
     ~w(positions unvalued_reason remainder unvalued_cash_accounts unvalued_days gaps calendar
        months partial), []},
    {"the bands",
     for(
       form <- ["", "/portfolios/:portfolio_id", "/views/:view_id"],
       do: form <> "/performance/bands"
     ), :bands, ~w(bands computation_basis), []},
    {"the crash windows and rankings",
     ["/crashes", "/crashes/comparison", "/crashes/:key/rankings"], :crashes,
     ~w(entries unanswered_entries rows cells), []},
    {"the halving cycles and their band", ["/securities/:security_id/cycles"], :cycles,
     ~w(cycles intervals low_to_top aligned points reason projection not_a_forecast band agree
        state window_ended parts anchor factors_used cones apex low_so_far high_so_far
        provisional_anchor chain_source), []},
    {"tops and flops", ["/movers", "/views/:view_id/movers"], :movers,
     ~w(price_return contribution highest lowest unanswered_entries), []},
    {"the widget catalogue and the starters", ["/widgets", "/dashboards/:id"], :widgets,
     ~w(widgets title_key sizes source routes function period periods param values ranges
        translated scope compact full_form description default_size begins_with groups grid max_items layout settings name subtitle),
     []}
  ]

  # What reads of one resource say alike in their own prose: a holding, an
  # action denied.
  @log_notes [
    "basis: Derived from the security's research log",
    "log_note: Entries are append-only: never updated, "
  ]
  @result_note ["basis_note: Invested, current value and result over "]
  @rules_note ["rules_note: A rule is a stored standard over a figur"]
  # How many were booked of each.
  @trade_counts ~w(buy_count sell_count)

  # Every other GET route of the API, walked over `ApiReads.every_read!/0`, each with
  # what it holds of the words above, as in @reads; a route without a row holds
  # none. The Brier score is the measure of the operator's own predictions, and
  # a merge's `action` what becomes of a position's buckets.
  @rest %{
    "/category-results" => @result_note,
    "/portfolios/:portfolio_id/category-results" => @result_note,
    "/views/:view_id/category-results" => @result_note,
    "/holdings/negative" => ["note: Positions whose derived holding quantity"],
    "/journal" => ["type: buy", "type: sell"],
    "/notes/unreviewed" => ["basis: Held securities (net quantity <> 0 acros"],
    "/policy_rules/:id" => @rules_note,
    "/portfolios/:portfolio_id/allocation" => ["activity_kinds: sell"],
    "/portfolios/:portfolio_id/policy_findings" => [
      "findings_note: A finding is a stored rule applied to a "
    ],
    "/portfolios/:portfolio_id/policy_rules" => @rules_note,
    "/portfolios/:portfolio_id/trading_activity" => @trade_counts,
    "/views/:view_id/trading_activity" => @trade_counts,
    "/trading_activity" => @trade_counts,
    "/portfolios/:portfolio_id/snapshots/:id/comparison" => [
      "costs_scope: the fees and taxes on the buys and sells",
      "method: buy_and_hold_vs_ttwror"
    ],
    "/predictions/calibration" => ["brier_score", "score"],
    "/securities/:id" => ["basis: Derived from the security's research log"],
    "/securities/:id/dossier" => @log_notes,
    "/securities/:id/merge_preview" => [
      "fifo_basis: fifo_realized: the realized gains the ap",
      "flow_basis: flow_changes: what collapsing the key-eq"
    ],
    "/securities/:security_id/notes" => @log_notes,
    "/securities_accounts/:id/merge_preview" => [
      "action",
      "flow_basis: flow_changes: what collapsing the key-eq"
    ],
    "/tax/statement_snapshots" => ["activity_kinds: sell"],
    "/tax/statement_snapshots/:id" => ["activity_kinds: sell"],
    "/tax/trim_budget" => ["activity_kinds: sell"],
    "/transactions" => ["type: buy", "type: sell"],
    "/transactions/:id" => ["type: buy"],
    "/transactions/cash_mismatch" => ["note: Stored buys and sells with an amount tha"],
    "/transactions/cross_currency_transfer" => [
      "remedy: Correct each one yourself: delete the tr"
    ],
    "/transactions/dated_ahead" => ["remedy: Correct a mistyped date yourself (PATCH "],
    "/transactions/rate_only" => ["remedy: Record the cash the broker settled as th"]
  }

  # The reads of bookings only an older version could store. They answer no row
  # here; api_v1_ledger_data_quality_test pins a row of each key by key.
  @rowless ~w(/splits/incomplete /transactions/cash_mismatch
              /transactions/cross_currency_transfer /transactions/rate_only)

  # {the source, its read, keys the walk must meet, the widgets drawn from it:
  # function, kind, size and a word each draws}
  @widgets [
    {"„Abstand zum Hoch“", DistanceToHigh,
     ~w(rows security_id name currency high high_date distance drawdown)a,
     [{:widget, "distance_to_high", "L", "Synthetic Heavy"}]},
    {"the risk lens", RiskLens, ~w(top_holdings hhi metrics severity band)a,
     [
       {:key_figures_widget, "key_figures", "row", ""},
       {:key_figures_widget, "key_figures", "M", ""},
       {:top_holdings_widget, "top_holdings", "row", "Synthetic Heavy"},
       {:concentration_widget, "concentration", "row", ""},
       {:concentration_widget, "concentration", "S", ""},
       {:asset_class_limits_widget, "asset_class_limits", "row", "Synthetic Heavy"}
     ]},
    {"„Eigene Regeln“", OwnRules, ~w(findings summary state)a,
     [{:widget, "own_rules", "row", "Synthetic Heavy"}]}
  ]

  # User story (ADR-0047 §7, identity I6):
  # As the maintainer holding the scope ladder,
  # I want the key set of every metric read checked by the build,
  # so that a figure, a decomposition, a ranking or a band stays what it is,
  # and a verdict cannot be added to it by anyone who did not read the record.
  #
  # Acceptance criteria:
  # - No key of a rendered payload contains signal, recommend, rating, score,
  #   action, alert, verdict or advice.
  # - No word of a key is buy, sell, hold or wait, and no text outside the
  #   computation basis holds a verdict word, but for what @reads registers.
  # - Each read is walked in every shape it answers: with figures and with the
  #   reason why one is missing, empty and filled, whatever its parameters add.
  for {read, routes, world, met, booked} <- @reads do
    test "#{read}: no key and no text carries a verdict" do
      payloads = ApiReads.payloads(unquote(world))

      assert payloads
             |> Enum.map(fn {path, _data} -> ApiReads.route(path) end)
             |> Enum.uniq()
             |> Enum.sort() ==
               Enum.sort(unquote(routes))

      walked = Enum.flat_map(payloads, fn {_path, data} -> keys(data) end)

      assert unquote(met) -- walked == [], "the walk misses keys"
      assert for({path, data} <- payloads, key <- offenders(data), do: {path, key}) == []

      said = for {_path, data} <- payloads, said <- said(data), uniq: true, do: said
      assert Enum.sort(said) == Enum.sort(unquote(booked))
    end
  end

  # User story:
  # As the maintainer who adds a read to the API,
  # I want it walked from the router, without anyone listing it here,
  # so that a verdict cannot reach the agent through the one read nobody
  # thought of.
  #
  # Acceptance criteria:
  # - Every GET route of /api/v1 that no case above walks answers over a world
  #   that gives it rows; no key and no text of the answer carries a verdict but
  #   for what @rest registers.
  test "every other read of the API: no key and no text carries a verdict" do
    rest = ApiReads.routes() -- Enum.flat_map(@reads, &elem(&1, 1))
    assert Enum.reject(Map.keys(@rest) ++ ApiReads.asked() ++ @rowless, &(&1 in rest)) == []

    rows = ApiReads.every_read!()
    answers = for route <- rest, do: {route, route |> ApiReads.address(rows) |> ApiReads.answer()}

    misread =
      for {route, answer} <- answers,
          booked = Map.get(@rest, route, []),
          held = held(route, answer),
          Enum.sort(held) != Enum.sort(booked),
          do: "#{route}: #{inspect(held)}, registered #{inspect(booked)}"

    assert misread == [], Enum.join(misread, "\n")

    assert Enum.sort(for({route, answer} <- answers, rowless?(answer["data"]), do: route)) ==
             @rowless
  end

  # What an answer holds of the words above. The contract's change log tells in
  # prose what each read's fields are, so only its keys are walked.
  defp held("/contract", answer), do: offenders(answer)
  defp held(_route, answer), do: Enum.uniq(offenders(answer) ++ said(answer))

  defp rowless?(data) when is_list(data), do: data == []

  defp rowless?(data),
    do: Enum.any?(~w(rows entries events positions transactions), &(data[&1] == []))

  # User story (Sprint 32 S5 and W4; I57, I61; boards 02 ② and 05):
  # As the maintainer holding the scope ladder, where a distance to a high and
  # a risk stand closest to advice,
  # I want the widgets walked as a metric payload is — the keys of their read
  # and the words they draw, in English and German,
  # so that a distance, a breached rule or a band never reads as what to do.
  #
  # Acceptance criteria:
  # - No key of the read contains a forbidden word.
  # - No widget drawn from it holds a verdict word outside its ⓘ, whose method
  #   lines name what the widget does not say.
  for {source, module, met, drawn} <- @widgets do
    test "#{source}: no key and no drawn word carries a verdict" do
      held_and_capped!()
      read = unquote(module).read(nil)
      assert read.state == :ok
      assert unquote(met) -- keys(read) == [], "the walk misses keys"
      assert offenders(read) == []

      for {fun, kind, size, shown} <- unquote(Macro.escape(drawn)), locale <- ~w(en de) do
        text =
          words(Function.capture(unquote(module), fun, 1), locale,
            item: item(kind, size),
            card: read
          )

        assert text =~ shown, "#{kind} #{size}: #{text}"
        assert verdict_words(text) == [], "#{locale} #{kind} #{size}: #{text}"
      end
    end
  end

  test "the crash section embedded in a dashboard draws no verdict word" do
    for locale <- ~w(en de) do
      text =
        words(CrashSection, locale,
          id: "crashes",
          params: %{},
          view_id: nil,
          base_currency: "EUR",
          embedded: true
        )

      assert text =~ ~r/\w/
      assert verdict_words(text) == [], "#{locale}: #{text}"
    end
  end

  # The attack: a verdict as a key at any depth, as a text and as a drawn word.
  test "the walks name a verdict, and leave the basis' prose and the ⓘ out" do
    assert offenders(%{"rows" => [%{"basis" => %{"buy_signal" => 1}}]}) == ["buy_signal"]

    assert said(%{
             "hold" => true,
             "sma" => [%{"buy_zone" => false, "stance" => "Hold", "trend" => ["up", "buy"]}],
             "holding_period_days" => 3,
             "computation_basis" => %{"gaps" => "a trade's buy date without a close"}
           }) == ["hold", "buy_zone", "stance: Hold", "trend: buy"]

    assert verdict_words("Eine Kaufchance") == ["kauf", "chance"]

    draw = fn assigns ->
      ~H"""
      <p>Jetzt Verkaufen</p>
      <p data-role="section-info">Kein Signal</p>
      """
    end

    assert draw |> words("de", []) |> verdict_words() == ["kauf", "verkauf"]
  end

  defp keys(%{} = map) when not is_struct(map),
    do: Map.keys(map) ++ Enum.flat_map(map, fn {_key, value} -> keys(value) end)

  defp keys(list) when is_list(list), do: Enum.flat_map(list, &keys/1)
  defp keys(_value), do: []

  defp offenders(data) do
    data
    |> keys()
    |> Enum.uniq()
    |> Enum.filter(&(&1 |> without_transaction() |> String.contains?(@forbidden)))
  end

  # A transaction is no action.
  defp without_transaction(key),
    do: key |> to_string() |> String.downcase() |> String.replace("transaction", "")

  # Each key that has a verb of advice for a word, and, under its key, each text
  # with a verdict word or that is such a verb, the computation basis left out.
  defp said(%{} = map) do
    Enum.flat_map(map, fn
      {"computation_basis", _basis} -> []
      {key, value} -> if(advises?(key), do: [key], else: []) ++ said(key, value)
    end)
  end

  # A transaction is no action.
  defp said(key, text) when is_binary(text) do
    if advises?(text) or text |> String.replace("transaction", "") |> verdict_words() != [],
      do: ["#{key}: #{String.slice(text, 0, 40)}"],
      else: []
  end

  defp said(key, list) when is_list(list), do: Enum.flat_map(list, &said(key, &1))
  defp said(_key, %{} = map), do: said(map)
  defp said(_key, _value), do: []

  defp advises?(text),
    do: text |> String.downcase() |> String.split("_") |> Enum.any?(&(&1 in @advice_verbs))

  defp verdict_words(text) do
    folded = String.downcase(text)
    Enum.filter(@verdict_words, &String.contains?(folded, &1))
  end

  # The words a widget draws, its ⓘ left out.
  defp words(widget, locale, assigns) do
    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      widget
      |> render_component(assigns)
      |> Floki.parse_document!()
      |> Floki.filter_out("[data-role='section-info']")
      |> Floki.text(sep: " ")
    end)
  end

  defp item(kind, size) do
    [%{"kind" => kind, "size" => size, "col" => 1, "row" => 1}]
    |> Widget.items(nil, [])
    |> hd()
    |> Widget.with_period("1y", true)
  end

  # Two holdings, the heavier past the cap of a rule of its own.
  defp held_and_capped! do
    today = Clock.today()
    bought = Date.add(today, -399)
    world = base_world()
    heavy = create_security!(name: "Synthetic Heavy")
    light = create_security!(name: "Synthetic Light")
    deposit!(world, "20000", bought)
    buy!(world, heavy, quantity: "100", date: bought)
    buy!(world, light, quantity: "10", price: "40", date: bought)
    seed_series!(heavy, Enum.map(1..400, &(100 + rem(&1, 13))), today)
    seed_series!(light, Enum.map(1..400, &(40 + rem(&1, 7))), today)

    policy_rule!(
      world,
      "Heavy cap",
      %{
        subject_type: "security",
        security_id: heavy.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      },
      today: today
    )
  end
end
