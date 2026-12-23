defmodule Portfolixir.Invariants.ScopeB7GateRegistryTest do
  use ExUnit.Case, async: true

  alias Portfolixir.LibSource

  # NFR-9 backstop B7 (Sprint 16 Lane N, #885): the registry that couples every
  # hard gate's sentence in AGENTS.md to the invariant files that back it.
  #
  # User story:
  # As the owner who is author, approver and enforcer of the scope line,
  # I want the gate sentences in AGENTS.md and their mechanical backstops tied
  # to each other in both directions,
  # so that amending a sentence without its backstops, or dropping a backstop
  # without amending the sentence, fails the build — which is what NFR-9 means
  # by "removable only in the same PR as the ADR and the AGENTS.md amendment".
  #
  # Acceptance criteria:
  # - Each item of the permanent non-goals sentence and of the gated list is
  #   read out of AGENTS.md by its stable lead-in, and has exactly one registry
  #   entry; an entry whose item is no longer in the sentence fails as stale.
  # - The gates stated elsewhere (Phase 3 read-only sync, the document-intake
  #   hard rule, the partial weights) are found by their marker phrase.
  # - AGENTS.md drives too: each item of every "Do not implement" sentence is
  #   claimed by an entry (no claim stale), and each bullet of the Hard Rules
  #   states a registered gate or is on the short list of rules that state none
  #   — so deleting an entry with its backstops fails while AGENTS.md still
  #   states the gate, and a new gate fails until it is registered.
  # - Each sentence of a gate's bullet, its reason aside, is registered under
  #   the gate it speaks of, word for word: an exception that opens a part of it,
  #   a rung of the ladder, a definition. So is a sentence that forbids or allows
  #   something anywhere in the Hard Rules. The "Do not implement" sentence ends
  #   with the one clause that opens it. A new exception, a sentence of its own
  #   or words added to one, therefore meets the gate's backstops before it
  #   stands.
  # - Every entry names at least one backstop.
  # - Every backstop the registry names exists and declares the gate in a
  #   `gate:<id>` line; every gate an invariant file declares is registered for
  #   it; every scope_b*_test.exs file, and every test the Hard Rules name, is
  #   named by the registry.
  # - Every backstop runs: it holds tests that assert and no tag, and the suite
  #   leaves out the browser walks and the gallery alone, with no test skipped.
  # - The extraction and the coupling catch a synthetic amendment in each
  #   direction, so a clean tree cannot pass vacuously.
  #
  # B2 (the outbound chokepoint) landed after Lane S3 changed Net.Http's
  # redirect handling. It backs every gate whose capability needs a new
  # outbound connection: a write to an external endpoint (an order, a push),
  # a new host (an LLM API, a data source beyond quotes and FX, a bank), or a
  # new credential in the environment. Its half for the scripts outside the app
  # (ADR-0025) stands in a file of its own.

  @b1 "test/invariants/scope_b1_no_stored_credentials_test.exs"
  @b2 "test/invariants/scope_b2_outbound_chokepoint_test.exs"
  @b2_scripts "test/invariants/scope_b2_scripts_test.exs"
  @b3 "test/invariants/scope_b3_dependency_classes_test.exs"
  @b4 "test/invariants/scope_b4_non_goal_names_test.exs"
  @b5 "test/invariants/scope_b5_system_writers_and_schedulers_test.exs"
  @b6 "test/invariants/scope_b6_intake_formats_test.exs"
  @verdicts "test/invariants/metrics_carry_no_verdict_test.exs"
  @one_category "test/invariants/one_category_per_tree_test.exs"

  @non_goals_lead_in "Permanent non-goals — identity, not backlog, and no capacity argument " <>
                       "reopens them: "
  @gated_lead_in "Gated, and none of them openable by citing the ladder: "
  @hard_rule_lead_in "Do not implement "
  @hard_rule_end " unless a reviewed story explicitly changes scope"

  # The words that make a Hard Rules sentence state a gate or open one.
  @prohibition ~r/forbidden|\b[Gg]ated\b|Do not implement|non-goal|out of scope|\bstays? out\b/
  @opening ~r/\bin-scope\b|\ballowed\b|\bpermitted\b|\bexempt/

  # The bullets of the Hard Rules that state no gate, by their first words:
  # how the work is done, not what may be built.
  @other_rules [
    "Test first.",
    "Stay in scope.",
    "Do not silently change architecture decisions",
    "Use `Decimal` for money, quantities, prices, fees, taxes and FX rates",
    "Make no external network call in a test",
    "Never create atoms from external input",
    "Every metric in (a)–(c), and every analog band, must state its computation basis",
    "Machine-extracted data is a proposal until confirmed.",
    "Do not claim production readiness.",
    "Public files are normal, readable multiline files.",
    "Write every repository artifact in English"
  ]

  # `states`: the further sentences about the gate in full, so that words added to
  # one are an amendment.
  @registry [
    %{
      id: "nongoal.order_placing_connection",
      sentence: {:non_goal, "no order-placing broker connection"},
      backstops: [@b1, @b2, @b2_scripts, @b3, @b4]
    },
    %{
      id: "nongoal.order_creation",
      sentence: {:non_goal, "no order creation or transmission"},
      states: [
        "Display-only rebalancing hints are an in-scope exception per ADR-0023: computing and " <>
          "showing indicative corrective quantities next to the allocation drift is allowed, " <>
          "but anything that creates, stores, or transmits an order remains forbidden.",
        "The system prepares decisions; the operator executes them."
      ],
      hard_rule: ["order", "rebalance"],
      backstops: [@b3, @b4]
    },
    %{
      id: "nongoal.automated_trading_or_payment",
      sentence: {:non_goal, "no automated trading or payment"},
      hard_rule: ["trading", "payment"],
      backstops: [@b3, @b4, @b5]
    },
    %{
      id: "nongoal.advice",
      sentence: {:non_goal, "no advice"},
      states: [
        "Advice is an output that tells the operator what to do — buy, sell, hold, wait, or a " <>
          "rating that stands for one; a figure with its computation basis stated is not " <>
          "advice, and `metrics_carry_no_verdict_test.exs` keeps verdict words out of every " <>
          "metric payload (the rule review of 2026-11-12; ideas I6 and I8)."
      ],
      backstops: [@b3, @b4, @verdicts]
    },
    %{
      id: "nongoal.raw_news_archive",
      sentence: {:non_goal, "no raw news archive"},
      backstops: [@b3, @b4]
    },
    %{
      id: "nongoal.external_llm_calls",
      sentence: {:non_goal, "no external LLM calls from the app"},
      hard_rule: ["LLM behavior"],
      backstops: [@b2, @b3, @b4]
    },
    %{
      id: "gated.level_d_backtesting",
      sentence: {:gated, "rule backtesting (level (d))"},
      states: [
        "Analytics scope follows the scope ladder (ADR reference: identity gate B3.1), which " <>
          "replaced the blanket \"no advanced reports\" rule:",
        "(a) derived metrics per security and per view — moving averages, volatility, " <>
          "drawdown, momentum, distance to extremes: allowed;",
        "(b) comparison and decomposition — benchmark, contribution analysis, " <>
          "factor/sector/region exposure: allowed;",
        "(c) evaluation of decisions — prediction calibration, rule evaluation, signal " <>
          "quality: allowed;",
        "(d) backtesting rules against stored price history: forbidden, behind its own " <>
          "decision gate;",
        "an analog band for a coming event — the range that the stored past cycles' intervals " <>
          "and factors give when applied to the current anchors, with n and both ends shown, " <>
          "never a single date or price and never fitted: allowed (ADR-0060).",
        "A caller who wants a single figure records an ADR-0055 prediction.",
        "Level (c) scores what was recorded before its outcome was known; level (d) replays a " <>
          "counterfactual.",
        "If an analytic needs a history in which the rule was already there, it is (d).",
        "Scoring an analog band's rule on past cycles is such a replay, so it is (d)."
      ],
      backstops: [@b3, @b4, @b5]
    },
    %{
      id: "gated.b3_3_data_acquisition",
      # ADR-0056 B8 (Sprint 27 N3): B3.3 opened for news feeds; ADR-0059 §12
      # (Sprint 29 H3): and for one chain source, with the chain reader's code.
      sentence:
        {:gated,
         "data acquisition beyond quotes, FX, ADR-0056's news feeds and ADR-0059's chain " <>
           "source (B3.3)"},
      backstops: [@b2, @b3, @b4, @b5]
    },
    %{
      id: "gated.b3_7_push_delivery",
      sentence: {:gated, "push delivery to external endpoints (B3.7)"},
      backstops: [@b2, @b3, @b4, @b5]
    },
    %{
      id: "gated.b3_8_local_model",
      sentence: {:gated, "a local model beyond ADR-0021's PDF-intake path (B3.8)"},
      hard_rule: ["LLM behavior"],
      backstops: [@b3, @b4]
    },
    %{
      id: "gated.phase3_readonly_sync",
      sentence:
        {:marker,
         "read-only acquisition stays permitted in principle and gated in practice " <>
           "(Phase 3, still forbidden here until its ADR lands)"},
      states: [
        "Two precisions that narrow ambiguity without permitting anything new: the ban is on a " <>
          "connection that can act — place, modify or transmit an order, or move money, so " <>
          "read-only acquisition stays permitted in principle and gated in practice (Phase 3, " <>
          "still forbidden here until its ADR lands); and \"no advice\" does not retract " <>
          "ADR-0023's display-only rebalancing hints, which are arithmetic beside a drift figure."
      ],
      hard_rule: ["broker sync", "bank sync"],
      backstops: [@b1, @b2, @b2_scripts, @b3, @b4, @b5]
    },
    %{
      id: "gated.document_intake",
      sentence: {:marker, "Do not implement document intake (binary `.portfolio`, PP XML)"},
      states: [
        "The Portfolio Performance CSV/JSON v1 import flow is an in-scope exception.",
        "Broker-PDF transaction intake is also an in-scope exception per ADR-0021, constrained " <>
          "to a sandboxed, text-extraction-only, per-broker, preview-then-confirm importer " <>
          "(binary `.portfolio` intake stays out of scope).",
        "Why the binary `.portfolio` format stays out is not recorded."
      ],
      hard_rule: ["document intake (binary `.portfolio`, PP XML)"],
      backstops: [@b6]
    },
    %{
      id: "gated.partial_weight_classifications",
      sentence:
        {:marker,
         "Advanced classifications stay out of scope — stored partial-weight assignments of " <>
           "one security to several categories"},
      states: [
        "Advanced classifications stay out of scope — stored partial-weight assignments of one " <>
          "security to several categories (`CONTRIBUTING.md`).",
        "Level (b) may report a factor, sector or region breakdown from data the catalog " <>
          "already holds; a decomposition that needs such weights needs its own decision."
      ],
      backstops: [@one_category]
    }
  ]

  setup_all do
    raw = File.read!("AGENTS.md")
    {:ok, agents: normalize(raw), agents_raw: raw}
  end

  describe "AGENTS.md against the registry" do
    test "every permanent non-goal has exactly one entry, and none is stale", %{agents: agents} do
      items = list_items(agents, :non_goal)

      assert length(items) >= 6, "the non-goals sentence yielded too few items: #{inspect(items)}"

      assert_same_items(items, :non_goal, @registry)
    end

    test "every gated capability has exactly one entry, and none is stale", %{agents: agents} do
      items = list_items(agents, :gated)

      assert length(items) >= 4, "the gated list yielded too few items: #{inspect(items)}"

      assert_same_items(items, :gated, @registry)
    end

    test "every item of the hard rule is claimed by an entry, and no claim is stale", %{
      agents: agents
    } do
      items = list_items(agents, :hard_rule)

      assert length(items) >= 6, "the hard rule yielded too few items: #{inspect(items)}"

      {unclaimed, stale} = compare_hard_rule(items, @registry)

      assert unclaimed == [],
             "AGENTS.md's \"Do not implement\" rule names items no registry entry claims " <>
               "(NFR-9 B7): #{inspect(unclaimed)}"

      assert stale == [],
             "Registry entries claim hard-rule items AGENTS.md no longer names: #{inspect(stale)}"
    end

    test "every bullet of the Hard Rules states a registered gate or a rule that is none", %{
      agents_raw: raw
    } do
      bullets = hard_rules(raw)

      assert length(bullets) >= 14, "too few bullets read: #{inspect(bullets)}"

      assert unregistered_bullets(bullets, @registry) == [],
             "Hard Rules bullets that are neither a registered gate nor listed as a rule about " <>
               "the work — register the gate with its backstops (NFR-9 B7):\n" <>
               Enum.join(unregistered_bullets(bullets, @registry), "\n")

      assert @other_rules -- opened(bullets, @other_rules) == [],
             "rules AGENTS.md no longer states"
    end

    test "every sentence about a gate is registered under it, and none is stale", %{
      agents_raw: raw
    } do
      bullets = hard_rules(raw)

      assert unregistered_sentences(bullets, @registry) == [],
             "Hard Rules sentences that state, open or define a gate and that no registry entry " <>
               "carries — register each under its gate, with what its backstops check now " <>
               "(NFR-9 B7):\n" <> Enum.join(unregistered_sentences(bullets, @registry), "\n")

      assert stated(@registry) -- List.flatten(bullets) == [],
             "Registry entries carry sentences AGENTS.md no longer states"
    end

    test "every marker-found gate is still stated", %{agents: agents} do
      for %{sentence: {:marker, marker}} = entry <- @registry do
        assert String.contains?(agents, marker),
               "#{entry.id}: AGENTS.md no longer states #{inspect(marker)} — amend the " <>
                 "registry and its backstops in the same change (NFR-9 B7)"
      end
    end
  end

  describe "the registry against the backstops" do
    test "every named backstop exists and declares the gate it backs" do
      for entry <- @registry do
        assert entry.backstops != [], "#{entry.id} names no backstop (NFR-9 B7)"
      end

      for entry <- @registry, backstop <- entry.backstops do
        assert File.exists?(backstop), "#{entry.id}: backstop #{backstop} does not exist"

        assert entry.id in declared_gates(File.read!(backstop)),
               "#{backstop} does not declare gate:#{entry.id}"
      end
    end

    test "every gate a backstop declares is registered for it, and every backstop is named" do
      named = @registry |> Enum.flat_map(& &1.backstops) |> MapSet.new()
      files = backstop_files()

      assert MapSet.new(files) == named,
             "invariant files that declare a gate and registry backstops differ — register a new " <>
               "backstop, or remove a dropped one from the registry with its sentence " <>
               "(NFR-9 B7): files #{inspect(files)}, registry #{inspect(MapSet.to_list(named))}"

      for file <- files do
        for id <- declared_gates(File.read!(file)) do
          assert Enum.any?(@registry, &(&1.id == id and file in &1.backstops)),
                 "#{file} declares gate:#{id}, which the registry does not list for it"
        end
      end
    end
  end

  # User story:
  # As the owner who relies on a gate being checked in every run,
  # I want a backstop that no longer runs to fail the build,
  # so that a sentence of the Hard Rules is never held by a file that checks
  # nothing.
  describe "the backstops run" do
    test "each holds tests that assert, and no tag" do
      problems =
        for backstop <- @registry |> Enum.flat_map(& &1.backstops) |> Enum.uniq(),
            problem <- idle(File.read!(backstop)),
            do: "#{backstop}: #{problem}"

      assert problems == [], Enum.join(problems, "\n")
    end

    test "no test of the suite is skipped, and a run leaves out the browser and gallery alone" do
      skipped =
        for path <- Path.wildcard("test/**/*_test.exs"),
            source = File.read!(path),
            source =~ "skip",
            {tag, _value} = found <- tags(source),
            tag == :skip,
            do: {path, found}

      assert skipped == [], "a skipped test checks nothing: #{inspect(skipped)}"

      {_tree, options} =
        "test/test_helper.exs"
        |> File.read!()
        |> Code.string_to_quoted!()
        |> Macro.prewalk([], fn
          {{:., _, [{:__aliases__, _, [:ExUnit]}, _start]}, _, [options]} = node, found ->
            {node, [options | found]}

          node, found ->
            {node, found}
        end)

      assert [[assert_receive_timeout: _, exclude: [:browser, :gallery]]] = options
    end

    test "the Hard Rules name no test that is not a backstop, and AGENTS.md none that is gone", %{
      agents_raw: raw
    } do
      named = fn text -> ~r/\b\w+_test\.exs\b/ |> Regex.scan(text) |> List.flatten() end
      backstops = for entry <- @registry, file <- entry.backstops, do: Path.basename(file)
      existing = "test/**/*_test.exs" |> Path.wildcard() |> Enum.map(&Path.basename/1)

      assert named.(section(raw)) != [] and named.(section(raw)) -- backstops == []
      assert named.(raw) -- existing == []
    end

    test "a file without a test, or one that is tagged out, is idle" do
      two = """
        test "today's tree" do
          assert offenders() == []
        end

        test "a violation" do
          refute matcher("x") == []
        end
      """

      file = &"defmodule Portfolixir.Invariants.SyntheticTest do\n#{&1}\nend\n"

      assert idle(file.(two)) == []
      assert ["holds 0 tests that assert" <> _] = idle(file.("  # gate:nongoal.advice"))

      assert ["holds 0 tests that assert" <> _] =
               idle(file.(String.replace(two, ~r/assert|refute/, "inspect")))

      for tag <- [
            "@moduletag :skip",
            "@moduletag skip: \"later\"",
            "@moduletag [:browser]",
            "@describetag :skip",
            "@tag :skip",
            "@tag timeout: 1_000, skip: true"
          ] do
        assert ["is tagged " <> _ | _] = idle(file.("  #{tag}\n" <> two)), tag
      end
    end
  end

  describe "the coupling (self-test: a clean tree cannot pass vacuously)" do
    @synthetic """
    - Gated, and none of them openable by citing the ladder: rule backtesting
      (level (d)); push delivery to external endpoints (B3.7); scraping
      marketplaces (B3.9).
    - **Permanent non-goals — identity, not backlog**, and no capacity argument
      reopens them: no **order-placing** broker connection, no advice, no
      crypto lending. The system prepares decisions; the operator executes them.
    """

    test "a synthetic amendment reads out item by item" do
      text = normalize(@synthetic)

      assert list_items(text, :non_goal) ==
               ["no order-placing broker connection", "no advice", "no crypto lending"]

      assert list_items(text, :gated) == [
               "rule backtesting (level (d))",
               "push delivery to external endpoints (B3.7)",
               "scraping marketplaces (B3.9)"
             ]
    end

    test "an added sentence item is unregistered and a removed one is stale" do
      text = normalize(@synthetic)

      {unregistered, stale} = compare_items(list_items(text, :non_goal), :non_goal, @registry)

      assert unregistered == ["no crypto lending"]

      assert stale == [
               "no order creation or transmission",
               "no automated trading or payment",
               "no raw news archive",
               "no external LLM calls from the app"
             ]

      {unregistered, _stale} = compare_items(list_items(text, :gated), :gated, @registry)

      assert unregistered == ["scraping marketplaces (B3.9)"]
    end

    test "the hard rule reads out item by item, parentheses kept whole" do
      text =
        normalize("""
        - Do not implement document intake (binary `.portfolio`, PP XML),
          broker sync, crypto staking, or LLM behavior unless a reviewed story
          explicitly changes scope. The import flow is an in-scope exception.
        """)

      items = list_items(text, :hard_rule)

      assert items == [
               "document intake (binary `.portfolio`, PP XML)",
               "broker sync",
               "crypto staking",
               "LLM behavior"
             ]

      {unclaimed, stale} = compare_hard_rule(items, @registry)

      assert unclaimed == ["crypto staking"]
      assert stale == ["bank sync", "order", "payment", "rebalance", "trading"]
    end

    test "what is added to the hard rule's one opening is an item no entry claims" do
      for {added, unclaimed} <- [
            {"", []},
            {", or the sync only reads", ["or the sync only reads"]},
            {" (or the sync only reads)", ["(or the sync only reads)"]}
          ] do
        text =
          "Do not implement bank sync unless a reviewed story explicitly changes scope#{added}."

        {found, _stale} = text |> list_items(:hard_rule) |> compare_hard_rule(@registry)
        assert found == unclaimed
      end
    end

    test "every sentence with a lead-in is read, not the first alone" do
      text =
        normalize("""
        - Do not implement broker sync unless a reviewed story explicitly
          changes scope.
        - Do not implement margin lending or crypto staking. Ever.
        - Gated, and none of them openable by citing the ladder: push delivery to
          external endpoints (B3.7).
        - Gated, and none of them openable by citing the ladder: crypto lending.
        """)

      assert list_items(text, :hard_rule) ==
               ["broker sync", "margin lending or crypto staking"]

      assert list_items(text, :gated) ==
               ["push delivery to external endpoints (B3.7)", "crypto lending"]
    end

    @rules """
    ## Hard Rules

    - **Test first.** Write the test, see it fail.
    - Do not implement broker sync, or LLM behavior unless a reviewed story
      explicitly changes scope. The Portfolio Performance CSV/JSON v1 import
      flow is an in-scope exception. *Why:* each needs a decision.
    - Gated, and none of them openable by citing the ladder: rule backtesting
      (level (d)).
    - Analytics scope follows the **scope ladder** (ADR reference: identity gate
      B3.1), which replaced the blanket "no advanced reports" rule:
      - **(d) backtesting rules against stored price history: forbidden**, behind
        its own decision gate;

    ## Next
    - Nothing here is forbidden.
    """

    test "a bullet that is no registered gate and no known rule is caught" do
      assert @rules |> hard_rules() |> unregistered_bullets(@registry) == []

      for added <- [
            "- **Options pricing stays out of scope**; it needs its own decision.",
            "- No options pricing.",
            "- Automated tax filing is forbidden. Anything else is allowed."
          ] do
        bullets = @rules |> String.replace("\n\n## Next", "\n#{added}\n\n## Next") |> hard_rules()
        assert [caught] = unregistered_bullets(bullets, @registry)
        assert normalize(added) =~ caught
      end
    end

    test "a sentence that forbids, opens or adds to a gate is caught until registered" do
      assert @rules |> hard_rules() |> unregistered_sentences(@registry) == []

      for {beside, added} <- [
            {"in-scope exception.", "PP XML intake is also an in-scope exception."},
            {"needs a decision.", "PP XML intake is also an in-scope exception."},
            {"needs a decision.", "A bank's read-only feed may be read."},
            {"see it fail.", "Order drafts are allowed in a spike."},
            {"see it fail.", "Automated tax filing is forbidden."},
            {"(level (d)).", "Replays over one year count as (c)."}
          ] do
        bullets = @rules |> String.replace(beside, beside <> " " <> added) |> hard_rules()
        assert unregistered_sentences(bullets, @registry) == [added], added
      end

      for {words, wider} <- [
            {"CSV/JSON v1", "CSV/JSON/XML v1"},
            {"in-scope exception.", "in-scope exception, and so is its XML."},
            {"forbidden**, behind", "forbidden**, except over the last five years, behind"},
            {"decision gate;", "decision gate, or over the last five years;"}
          ] do
        bullets = @rules |> String.replace(words, wider) |> hard_rules()
        assert [caught] = unregistered_sentences(bullets, @registry)
        assert caught =~ normalize(wider)
      end
    end

    test "a reworded lead-in is refused rather than read as an empty list" do
      assert_raise ExUnit.AssertionError, ~r/lead-in/, fn ->
        list_items(normalize("Permanent goals: no advice."), :non_goal)
      end
    end

    test "gate declarations are read from a backstop's comment lines" do
      source = """
      defmodule Portfolixir.Invariants.SyntheticBackstopTest do
        # The gates it backs:
        #   gate:nongoal.advice
        #   gate:gated.b3_9_marketplaces
        @moduledoc false
        def text, do: "gate:not.a.declaration"
      end
      """

      assert declared_gates(source) == ["nongoal.advice", "gated.b3_9_marketplaces"]
    end
  end

  # --- AGENTS.md reading -----------------------------------------------------

  # One line of prose: emphasis markers dropped, every run of whitespace (the
  # Markdown line wraps and list indentation) collapsed to one space.
  defp normalize(text) do
    text
    |> String.replace("*", "")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  # The items of the non-goals sentence, the gated list or the "Do not implement"
  # rule: of every sentence with the stable lead-in, read up to its full stop. A
  # missing lead-in fails loudly: a reworded sentence is an amendment the
  # registry must follow, not an empty list.
  defp list_items(text, kind) do
    {lead_in, split} =
      case kind do
        :non_goal -> {@non_goals_lead_in, &String.split(&1, ", ")}
        :gated -> {@gated_lead_in, &String.split(&1, "; ")}
        :hard_rule -> {@hard_rule_lead_in, &hard_rule_items/1}
      end

    case String.split(text, lead_in) do
      [_before | [_ | _] = stated] ->
        Enum.flat_map(stated, &(&1 |> String.split(~r/\.(?: |$)/, parts: 2) |> hd() |> split.()))

      [_no_lead_in] ->
        flunk(
          "AGENTS.md no longer carries the #{kind} lead-in #{inspect(lead_in)} — the " <>
            "sentence was amended; amend this registry and its backstops with it (NFR-9 B7)"
        )
    end
  end

  # What follows the clause that opens the rule is an item of its own.
  defp hard_rule_items(sentence) do
    [items | added] = String.split(sentence, @hard_rule_end, parts: 2)

    (items |> split_outside_parens() |> Enum.map(&String.replace_prefix(&1, "or ", ""))) ++
      for words <- added, words != "", do: String.replace(words, ~r/\A[,\s]+/, "")
  end

  # "a (b, c), d" splits into ["a (b, c)", "d"]: a comma inside parentheses
  # belongs to its item.
  defp split_outside_parens(text) do
    {items, current, _depth} =
      text
      |> String.graphemes()
      |> Enum.reduce({[], "", 0}, fn
        "(", {items, current, depth} -> {items, current <> "(", depth + 1}
        ")", {items, current, depth} -> {items, current <> ")", depth - 1}
        ",", {items, current, 0} -> {items ++ [current], "", 0}
        char, {items, current, depth} -> {items, current <> char, depth}
      end)

    Enum.map(items ++ [current], &String.trim/1)
  end

  # `{unclaimed, stale}`: hard-rule items no entry claims, and claims whose
  # item the rule no longer names.
  defp compare_hard_rule(items, registry) do
    claimed = registry |> Enum.flat_map(&Map.get(&1, :hard_rule, [])) |> Enum.uniq()

    {items -- claimed, Enum.sort(claimed -- items)}
  end

  defp section(raw) do
    [_before, rest] = String.split(raw, "## Hard Rules\n", parts: 2)
    rest |> String.split("\n## ", parts: 2) |> hd()
  end

  # The Hard Rules section of AGENTS.md: a list of normalized sentences per
  # bullet, those of its nested bullets among them.
  defp hard_rules(raw) do
    for bullet <- raw |> section() |> String.split(~r/^(?=- )/m), String.trim(bullet) != "" do
      bullet
      |> String.split(~r/\n(?=\s*- )/)
      |> Enum.map(&(&1 |> normalize() |> String.replace_prefix("- ", "")))
      |> Enum.flat_map(&String.split(&1, ~r/(?<=\.)\s+(?=[A-Z])/))
    end
  end

  # The first sentences of the bullets that neither a gate's entry nor the list
  # of the other rules knows.
  defp unregistered_bullets(bullets, registry) do
    for [first | _] <- bullets,
        not registered?(first, registry),
        not other_rule?(first),
        do: first
  end

  # The sentences no entry carries: in a gate's bullet each but its reason,
  # anywhere else those that forbid or allow something.
  defp unregistered_sentences(bullets, registry) do
    for [first | _] = sentences <- bullets,
        sentence <- sentences,
        (registered?(first, registry) and not (sentence =~ ~r/^Why(?: \(inferred\))?: /)) or
          sentence =~ @prohibition or sentence =~ @opening,
        not registered?(sentence, registry),
        do: sentence
  end

  # A sentence with a lead-in is read item by item; any other stands in an entry
  # word for word.
  defp registered?(sentence, registry) do
    String.starts_with?(sentence, [@non_goals_lead_in, @gated_lead_in, @hard_rule_lead_in]) or
      sentence in stated(registry)
  end

  defp stated(registry), do: Enum.flat_map(registry, &Map.get(&1, :states, []))

  defp other_rule?(sentence), do: String.starts_with?(sentence, @other_rules)

  # Those of `openings` a sentence of the bullets begins with.
  defp opened(bullets, openings) do
    sentences = List.flatten(bullets)

    Enum.filter(openings, fn opening ->
      Enum.any?(sentences, &String.starts_with?(&1, opening))
    end)
  end

  # `{unregistered, stale}`: items the sentence states without an entry, and
  # entries whose item the sentence no longer states.
  defp compare_items(items, kind, registry) do
    registered = for %{sentence: {^kind, item}} <- registry, do: item

    {items -- registered, registered -- items}
  end

  defp assert_same_items(items, kind, registry) do
    registered = for %{sentence: {^kind, item}} <- registry, do: item

    assert registered == Enum.uniq(registered), "a #{kind} item is registered twice"

    {unregistered, stale} = compare_items(items, kind, registry)

    assert unregistered == [],
           "AGENTS.md states #{kind} gates without a registry entry and backstop " <>
             "(NFR-9 B7): #{inspect(unregistered)}"

    assert stale == [],
           "Registry entries whose #{kind} item AGENTS.md no longer states — amend them " <>
             "with their backstops in the same change: #{inspect(stale)}"
  end

  # --- backstops -------------------------------------------------------------

  # The scope files, and any other invariant that declares a gate.
  defp backstop_files do
    for path <- Path.wildcard("test/invariants/*_test.exs"),
        path != "test/invariants/scope_b7_gate_registry_test.exs",
        String.starts_with?(Path.basename(path), "scope_b") or
          declared_gates(File.read!(path)) != [],
        do: path
  end

  # Why a file checks nothing in a run, or could: too few tests that assert (one
  # of today's tree and one of a violation are the least), or a tag, by which a
  # run can leave it out.
  defp idle(source) do
    {_tree, tests} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk(0, fn
        {:test, _, [name | _] = arguments} = node, count when is_binary(name) ->
          {node, if(asserts?(List.last(arguments)), do: count + 1, else: count)}

        node, count ->
          {node, count}
      end)

    few = if tests < 2, do: ["holds #{tests} tests that assert, two are the least"], else: []

    few ++ for({tag, value} <- tags(source), do: "is tagged #{tag}: #{inspect(value)}")
  end

  defp asserts?(body) do
    LibSource.found?(body, fn
      {name, _, arguments} when is_atom(name) and is_list(arguments) ->
        String.starts_with?(Atom.to_string(name), ["assert", "refute", "flunk"])

      _node ->
        false
    end)
  end

  # `{tag, value}` for every tag a test file sets, whatever it sets it on.
  defp tags(source) do
    {_tree, found} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:@, _, [{kind, _, [value]}]} = node, found
        when kind in [:tag, :moduletag, :describetag] ->
          {node, found ++ Enum.map(List.wrap(value), &tag/1)}

        node, found ->
          {node, found}
      end)

    found
  end

  defp tag({tag, value}), do: {tag, value}
  defp tag(tag), do: {tag, true}

  # The ids of a backstop's `# gate:<id>` comment lines.
  defp declared_gates(source) do
    ~r/^\s*#\s*gate:([a-z0-9_.]+)\s*$/m
    |> Regex.scan(source)
    |> Enum.map(fn [_, id] -> id end)
  end
end
