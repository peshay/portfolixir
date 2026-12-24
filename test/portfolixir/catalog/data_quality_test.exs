defmodule Portfolixir.Catalog.DataQualityTest do
  # The named checks of the catalog: which securities each one lists, and
  # that its count is that list's length. What the two price guards compare
  # stands with them, in `bonds_test.exs` and `quote_plausibility_test.exs`.
  # Every name is synthetic.
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [assert_decimal: 2, atom?: 1]
  import Portfolixir.LogoFixtures, only: [logo_dir!: 0]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 2,
      buy!: 3,
      create_security!: 1,
      day: 1,
      put_quote!: 3,
      put_quote!: 4,
      put_rate!: 3,
      sell!: 3
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.QuotePlausibility

  @read_at ~U[2026-11-09 08:15:00Z]
  @hygiene ~w(stale_quote missing_quote missing_logo)

  # User story (#705; ADR-0046 §1; #1103):
  # As the LLM agent maintaining this catalog,
  # I want the conditions the dashboard counts to be predicates I can ask for
  # by name, beside my own narrowing,
  # so that I work the same sets the human surface links to.
  #
  # Acceptance criteria:
  # - `stale_quote` covers a security with no quote at all; `missing_quote` is
  #   the narrower set inside it; `missing_logo` lists what has no logo.
  # - A benchmark and a retired security are in none of the three.
  # - The caller's options narrow a set further and never widen it: asking for
  #   what the set leaves out matches nothing.
  # - The count is the list's length under the same options.
  test "the quote and logo checks, alone and beside the caller's options" do
    quote_and_logo_world()
    update!(create_security!(name: "Index ETF", ticker: nil), %{is_benchmark: true})
    update!(create_security!(name: "Retired AG", ticker: nil), %{is_retired: true})

    rows = [
      {"stale_quote", [], ["Stale AG", "Unpriced AG"]},
      {"stale_quote", [query: "Unpriced"], ["Unpriced AG"]},
      {"stale_quote", [is_retired: true], []},
      {"missing_quote", [], ["Unpriced AG"]},
      {"missing_quote", [is_benchmark: true], []},
      {"missing_logo", [], ["Stale AG", "Unpriced AG"]},
      {"missing_logo", [is_retired: true], []},
      {"missing_logo", [is_benchmark: true], []},
      {"missing_logo", [logo_status: "missing"], ["Stale AG", "Unpriced AG"]},
      {"missing_logo", [logo_status: "present"], []}
    ]

    assert Enum.map(rows, fn {id, opts, _} -> {id, opts, names(DataQuality.list(id, opts))} end) ==
             rows

    assert Enum.map(rows, fn {id, opts, _} -> {id, opts, DataQuality.count(id, opts)} end) ==
             Enum.map(rows, fn {id, opts, names} -> {id, opts, length(names)} end)
  end

  # User story (#705):
  # As the operator following a count to its list,
  # I want one rule behind both for every predicate,
  # so that a count of N always links to a list of N. Four of the counts skip
  # the metrics their list carries, so each set here holds something.
  test "the count is the list's length for every predicate" do
    quote_and_logo_world()
    world = base_world()

    stated!("Dollar Line", "EUR", "USD")
    overwrite!(create_security!(name: "Kestrel Turbo"), asset_class: "leverage_products")
    put_quote!(create_security!(name: "Rateless Inc", currency: "ZAR"), day(-1), "10")
    bond = create_security!(name: "Kestrel Anleihe", asset_class: "bond")
    traded_and_quoted!(world, bond, "0.991", "99.10")
    traded_and_quoted!(world, create_security!(name: "Wrenfield AG"), "48.20", "4.87")

    lengths = Map.new(DataQuality.ids(), &{&1, length(DataQuality.list(&1))})

    assert Enum.filter(lengths, fn {_id, length} -> length == 0 end) == []
    assert Map.new(DataQuality.ids(), &{&1, DataQuality.count(&1)}) == lengths
  end

  # An id arrives from a query string or an MCP argument: nothing but one of
  # the names is a predicate, and asking makes no atom of a text.
  test "an unknown predicate is refused and never becomes an atom" do
    assert Enum.all?(DataQuality.ids(), &DataQuality.valid?/1)

    for other <- ["no_such_predicate_705", "", :stale_quote, nil, 7] do
      refute DataQuality.valid?(other), inspect(other)
    end

    refute atom?("no_such_predicate_705")
  end

  # Nothing known of a row's prices is no evidence that it has one, and what
  # names no security is no finding of a rule that reads the security. The
  # logo rule is all query; without a predicate the rows pass through.
  test "a row with neither security nor prices is unpriced and no other finding" do
    assert Map.new([nil | DataQuality.ids()], &{&1, DataQuality.refine([%{}], &1)}) == %{
             nil => [%{}],
             "stale_quote" => [%{}],
             "missing_quote" => [%{}],
             "missing_logo" => [%{}],
             "missing_fx" => [],
             "two_scales" => [],
             "implausible_quote" => [],
             "currency_mismatch" => [],
             "asset_class_outside_set" => []
           }
  end

  # User story (#789):
  # As a maintainer reading a price on any surface,
  # I want the "stale" question answered by the one predicate the filter and
  # the Wealth finding already use,
  # so that the marker under a price, the chip and the count can never
  # disagree about what stale means.
  #
  # Acceptance criteria:
  # - A price is stale once it is older than seven days, as of the day the
  #   caller names; no price is not stale, there is nothing to mark.
  test "a price is stale from its eighth day" do
    assert DataQuality.stale_days() == 7

    for {date, stale?} <- [
          {~D[2026-09-15], false},
          {~D[2026-09-08], false},
          {~D[2026-09-07], true},
          {~D[2025-09-15], true},
          {nil, false}
        ] do
      assert DataQuality.stale_quote?(date, ~D[2026-09-15]) == stale?, inspect(date)
    end
  end

  # "Is this price old by now?" is a local-calendar question, so `today` is the
  # caller's to supply from `Portfolixir.Clock`. A one-argument form would
  # answer it in UTC — the wrong day east of UTC, per #609 — and would read the
  # host clock from inside the domain, leaving callers untestable against a
  # frozen date.
  test "stale_quote? has no one-argument form that would answer in UTC" do
    # function_exported?/3 answers false for a module not loaded yet.
    Code.ensure_loaded!(DataQuality)
    refute function_exported?(DataQuality, :stale_quote?, 1)
    assert function_exported?(DataQuality, :stale_quote?, 2)
  end

  # User story (#933):
  # As an operator whose instance lost logo files,
  # I want a stored logo whose file is gone listed and counted as without a
  # logo, whatever its lock,
  # so that the Overview's count and the list it links to show me what to
  # fetch or upload again, while my deliberate "no logo" choice stays out.
  #
  # Acceptance criteria:
  # - One predicate: (no path AND not locked) OR file marked missing. A marked
  #   discovered and a marked locked manual logo are in missing_logo; a
  #   present logo and the "no logo" choice are not.
  # - logo_status: :missing is that predicate and :present its complement
  #   among stored paths; the count and the list agree.
  # - A marked retired security stays out of missing_logo.
  test "a logo marked file-missing is missing whatever its lock; no logo is not" do
    dir = logo_dir!()

    logo! = fn name, attrs ->
      security = create_security!(name: name, ticker: nil)
      path = "/security_logos/#{security.id}.png"
      {:ok, security} = Catalog.put_logo_attributes(security, Map.put(attrs, "logo_path", path))
      security
    end

    logo!.("Discovered AG", %{"logo_source" => "wikipedia"})
    logo!.("Manual AG", %{"logo_source" => "manual", "logo_locked" => true})
    present = logo!.("Present AG", %{"logo_source" => "wikipedia"})
    File.write!(Path.join(dir, "#{present.id}.png"), "bytes")
    update!(logo!.("Retired AG", %{"logo_source" => "wikipedia"}), %{is_retired: true})

    chosen = create_security!(name: "Chosen AG", ticker: nil)
    {:ok, _} = Catalog.put_logo_attributes(chosen, %{"logo_locked" => true})
    create_security!(name: "Plain AG", ticker: nil)

    assert {:ok, %{marked: 3}} = LogoStore.reconcile_missing_files(storage_dir: dir)

    missing = ["Discovered AG", "Manual AG", "Plain AG"]
    assert names(DataQuality.list("missing_logo")) == missing
    assert DataQuality.count("missing_logo") == 3

    listed = fn status -> Enum.map(Catalog.list_securities(logo_status: status), & &1.name) end
    assert listed.(:missing) == missing ++ ["Retired AG"]
    assert listed.(:present) == ["Present AG"]
  end

  # User story (PR #1102):
  # As the maintainer whose sold-out and delisted securities stay in the
  # catalog because their bookings do,
  # I want retiring a security to take it out of every catalog-hygiene set,
  # on every surface,
  # so that retiring clears all three of its findings instead of one.
  #
  # Acceptance criteria:
  # - The securities page loads its rows with `list_opts/1` and applies
  #   `refine/3` itself: the two halves together are the list, and the query
  #   half alone leaves a retired security out, before any page is cut.
  # - On rows loaded without the query half, `refine/3` still leaves it out
  #   of the two quote sets.
  # - Reactivated, it is back in every set it matches.
  test "each half of the hygiene checks leaves a retired security out" do
    %{stale: stale, unpriced: unpriced} = quote_and_logo_world()
    update!(stale, %{is_retired: true})
    unpriced = update!(unpriced, %{is_retired: true})
    put_quote!(create_security!(name: "Still Stale AG", ticker: nil), day(-40), "9")

    for id <- @hygiene do
      assert Keyword.fetch!(DataQuality.list_opts(id), :is_retired) == false, id
      rows = Catalog.list_securities_with_metrics(DataQuality.list_opts(id))
      assert DataQuality.refine(rows, id) == DataQuality.list(id), id
    end

    refute Keyword.has_key?(DataQuality.list_opts("missing_fx"), :is_retired)

    everything = Catalog.list_securities_with_metrics()
    today = Clock.today()
    assert "Unpriced AG" in names(everything)
    assert names(DataQuality.refine(everything, "stale_quote", today)) == ["Still Stale AG"]
    assert names(DataQuality.refine(everything, "missing_quote", today)) == []

    update!(unpriced, %{is_retired: false})

    assert Enum.map(@hygiene, &names(DataQuality.list(&1))) == [
             ["Still Stale AG", "Unpriced AG"],
             ["Unpriced AG"],
             ["Still Stale AG", "Unpriced AG"]
           ]
  end

  # User story (#717; ADR-0046 §1; PR #1102):
  # As the operator whose valuation needs a rate for every price,
  # I want the priced securities whose currency has no stored rate named, a
  # benchmark and a retired one among them,
  # so that a missing rate path, which breaks a comparison or a value
  # whatever the security, is never hidden with the hygiene findings.
  #
  # Acceptance criteria:
  # - A security without a price, one in the hub's own currency and one whose
  #   currency has a rate are not in the set.
  test "missing_fx lists what is priced without a rate, retired and benchmark included" do
    put_rate!("CHF", ~D[2025-07-19], "0.95")

    for {name, currency, flags} <- [
          {"Euro AG", "EUR", %{}},
          {"Gold ETC", "ZAR", %{is_benchmark: true}},
          {"Rand Co", "ZAR", %{}},
          {"Rated AG", "CHF", %{}},
          {"Retired Rand Co", "ZAR", %{is_retired: true}}
        ] do
      security = create_security!(name: name, ticker: nil, currency: currency)
      put_quote!(update!(security, flags), day(-1), "10")
    end

    create_security!(name: "Unpriced Rand Co", ticker: nil, currency: "ZAR")

    assert names(DataQuality.list("missing_fx")) == ["Gold ETC", "Rand Co", "Retired Rand Co"]
  end

  # User story (#1068, D-15):
  # As the operator whose Overview counts what needs work,
  # I want the bonds the two-scales guard flags, in either direction, as a
  # data-quality set of their own,
  # so that the Overview's count, the securities page's list and the agent's
  # read are one rule (#705).
  #
  # Acceptance criteria:
  # - two_scales holds a bond quoted near 100 beside a buy near 1, and one
  #   quoted near 1 beside a buy near 100; a bond on one scale is not in it.
  # - Like missing_fx it is not catalog hygiene: a retired bond and a
  #   benchmark bond stay in it, since their figures are as wrong as before;
  #   the query half adds nothing.
  test "two_scales holds the bonds the guard names, retired and benchmark included" do
    world = base_world()

    for {name, price, close, flags} <- [
          {"Birkenhain Anleihe 2029", "98.40", "0.981", %{is_retired: true}},
          {"Kestrel Anleihe 2030", "0.991", "99.10", %{is_benchmark: true}},
          {"Musterland Anleihe 2029", "99.10", "98.40", %{}},
          {"Ostsee Anleihe 2033", "0.991", "99.10", %{}}
        ] do
      bond = create_security!(name: name, ticker: nil, asset_class: "bond")
      traded_and_quoted!(world, bond, price, close)
      update!(bond, flags)
    end

    assert DataQuality.list_opts("two_scales") == []

    assert names(DataQuality.list("two_scales")) ==
             ["Birkenhain Anleihe 2029", "Kestrel Anleihe 2030", "Ostsee Anleihe 2033"]

    assert DataQuality.count("two_scales") == 3
    assert DataQuality.count("two_scales", query: "Kestrel") == 1
  end

  # User story (#1101, Sprint 20 plan D-7; widened by #1414, the owner's
  # answer of 2026-11-07 to OQ-1):
  # As the operator whose Overview counts what needs work,
  # I want every security whose quotes contradict its own bookings, held or
  # not, as a data-quality set of its own,
  # so that a unit error in a sold security's stored series — which still
  # feeds the snapshot comparison, sale hindsight and the long TTWROR
  # windows — is named, and every surface reads one rule (#705).
  #
  # Acceptance criteria:
  # - implausible_quote holds a held security bought at 48.20 and quoted
  #   4.87 that day, and a security sold out since (its sell at 61.40
  #   beside 618.90 the day before); its query half leaves out benchmarks
  #   only.
  # - It leaves out a bond the two-scales guard names.
  # - A caller's holding_status narrows it: held answers the held one,
  #   not_held the sold-out one; is_benchmark: true contradicts the set.
  # - Retired, the sold-out one leaves and the held one stays, its value as
  #   wrong as before; a benchmark leaves, held or not.
  # - The count is the list's length, and the in-memory half applies the same
  #   exclusions.
  # - Its computation basis is the guard's, its assumptions opening with what
  #   the set covers.
  test "implausible_quote is every security whose quotes contradict its bookings, held or not" do
    world = base_world()

    held = create_security!(name: "Wrenfield Gardens AG", ticker: nil, asset_class: "equity")
    buy!(world, held, quantity: "120", price: "48.20", date: ~D[2026-05-12])
    put_quote!(held, ~D[2026-05-12], "4.87")

    sold_out = create_security!(name: "Arbolia Inc.", ticker: nil, asset_class: "equity")
    buy!(world, sold_out, quantity: "10", price: "58.20", date: ~D[2025-11-03])
    sell!(world, sold_out, quantity: "10", price: "61.40", date: ~D[2026-04-03])
    put_quote!(sold_out, ~D[2026-04-02], "618.90")

    bond = create_security!(name: "Kestrel Anleihe 2030", ticker: nil, asset_class: "bond")
    traded_and_quoted!(world, bond, "0.985", "97.25")

    assert DataQuality.list_opts("implausible_quote") == [is_benchmark: false]
    assert names(DataQuality.list("two_scales")) == ["Kestrel Anleihe 2030"]

    # The list, the count and the in-memory half over every row of the catalog.
    answers = fn ->
      {names(DataQuality.list("implausible_quote")), DataQuality.count("implausible_quote"),
       names(DataQuality.refine(Catalog.list_securities_with_metrics(), "implausible_quote"))}
    end

    both = ["Arbolia Inc.", "Wrenfield Gardens AG"]
    assert answers.() == {both, 2, both}

    for {opts, names} <- [
          {[holding_status: :held], ["Wrenfield Gardens AG"]},
          {[holding_status: "not_held"], ["Arbolia Inc."]},
          {[is_benchmark: true], []}
        ] do
      assert names(DataQuality.list("implausible_quote", opts)) == names, inspect(opts)
      assert DataQuality.count("implausible_quote", opts) == length(names), inspect(opts)
    end

    held = update!(held, %{is_retired: true})
    update!(sold_out, %{is_retired: true})
    assert answers.() == {["Wrenfield Gardens AG"], 1, ["Wrenfield Gardens AG"]}

    held = update!(held, %{is_benchmark: true})
    assert answers.() == {[], 0, []}
    assert DataQuality.implausible_quote_finding(held) == nil

    basis = DataQuality.computation_basis("implausible_quote")
    guard = QuotePlausibility.computation_basis()
    assert Map.delete(basis, :assumptions) == Map.delete(guard, :assumptions)
    assert String.ends_with?(basis.assumptions, guard.assumptions)
    assert basis.assumptions =~ "every security with a priced booking, held or not"
    assert basis.assumptions =~ "benchmark securities are left out"
    assert basis.assumptions =~ "a retired security unless it is held"
  end

  # User story (#1414; the owner's answer to OQ-1):
  # As the operator whose sold security's provider series was split-adjusted
  # backwards after the sale,
  # I want the set to name it against its bookings in the old units, each
  # finding saying whether the security is held,
  # so that the series that still feeds sale hindsight and the long TTWROR
  # windows is checked like a held one, and I can tell the two apart.
  #
  # Acceptance criteria:
  # - "Linden Optik AG", bought at 400.00 and sold at 420.00, its provider
  #   series (source auto) back-adjusted for an unrecorded 1:4 split to
  #   100.00 and 105.00 on those days, is named: the latest booking (the
  #   sell), ratio 0.25, both bookings outside, held false.
  # - The held "Wrenfield Gardens AG" is named with held true.
  # - The security's own finding (`implausible_quote_finding/1`, the
  #   security's Overview) names the sold one too, held false.
  test "a sold security's backwards-adjusted series is named, with held false" do
    world = base_world()

    linden = create_security!(name: "Linden Optik AG", ticker: nil, asset_class: "equity")
    buy!(world, linden, quantity: "10", price: "400.00", date: ~D[2023-03-01])
    sell!(world, linden, quantity: "10", price: "420.00", date: ~D[2024-06-03])
    put_quote!(linden, ~D[2023-03-01], "100.00", "auto")
    put_quote!(linden, ~D[2024-06-03], "105.00", "auto")

    held = create_security!(name: "Wrenfield Gardens AG", ticker: nil, asset_class: "equity")
    buy!(world, held, quantity: "120", price: "48.20", date: ~D[2026-05-12])
    put_quote!(held, ~D[2026-05-12], "4.87")

    listed = Enum.map(DataQuality.list("implausible_quote"), & &1.security)
    assert Enum.map(listed, & &1.id) == [linden.id, held.id]

    assert [sold, kept] = DataQuality.implausible_quote_findings(listed)

    assert {sold.security_id, sold.kind, sold.date, sold.bookings_outside, sold.held} ==
             {linden.id, "sell", ~D[2024-06-03], 2, false}

    assert_decimal(sold.ratio, "0.25")
    assert {kept.security_id, kept.held} == {held.id, true}

    assert %{kind: "sell", held: false} = DataQuality.implausible_quote_finding(linden)
    assert %{kind: "buy", held: true} = DataQuality.implausible_quote_finding(held)
  end

  # User story (#1415):
  # As the operator and as the agent working the catalog,
  # I want every security whose provider stated another currency than its
  # own in one data-quality set,
  # so that a series stored in the wrong currency before the sync's check,
  # or by a ticker that moved to another listing, is named and can be fixed.
  #
  # Acceptance criteria:
  # - The set holds a security whose stored provider currency differs from
  #   its currency_code: USD for EUR, and GBp (pence) for GBP or usd for USD,
  #   compared as written.
  # - A security whose provider stated its own currency is not in it, nor
  #   one no sync has read a currency for (null: not yet known), nor one
  #   whose own currency the operator corrected to the stated one.
  # - Benchmarks are left out, as from the other catalog-hygiene sets; a
  #   retired security is left out unless it is held, on rows loaded without
  #   the query half too.
  # - Its count is its list's length, with and without a caller's narrowing.
  test "currency_mismatch holds the securities whose provider stated another currency" do
    stated!("Dollar Line", "EUR", "USD")
    stated!("Pence Line", "GBP", "GBp")
    stated!("Lower Line", "USD", "usd")
    stated!("Own Line", "EUR", "EUR")
    create_security!(name: "Never Read")
    update!(stated!("Benchmark Line", "EUR", "USD"), %{is_benchmark: true})
    update!(stated!("Retired Line", "EUR", "USD"), %{is_retired: true})

    held = stated!("Held Retired Line", "EUR", "USD")
    buy!(base_world(), held)
    update!(held, %{is_retired: true})

    corrected = stated!("Corrected Line", "EUR", "USD")
    assert "Corrected Line" in names(DataQuality.list("currency_mismatch"))
    corrected = update!(corrected, %{currency_code: "USD"})
    assert {corrected.provider_currency, corrected.provider_currency_at} == {"USD", @read_at}

    in_set = ["Dollar Line", "Held Retired Line", "Lower Line", "Pence Line"]
    assert names(DataQuality.list("currency_mismatch")) == in_set
    assert DataQuality.count("currency_mismatch") == 4

    # A caller's narrowing, by list and by count alike.
    assert names(DataQuality.list("currency_mismatch", is_retired: true)) == ["Held Retired Line"]
    assert DataQuality.count("currency_mismatch", is_retired: true) == 1
    assert DataQuality.count("currency_mismatch", is_benchmark: true) == 0

    # Rows loaded without the query half: the retired one, not held, stays out.
    assert DataQuality.list_opts("currency_mismatch") == [is_benchmark: false]
    rows = Catalog.list_securities_with_metrics()
    refute "Retired Line" in names(DataQuality.refine(rows, "currency_mismatch"))
  end

  # User story (#1415; the AGENTS.md metric rule):
  # As the agent reading the set,
  # I want its rule stated beside it, and each listed security's stored
  # provider currency and the time it was read,
  # so that I can check a finding without fetching anything.
  #
  # Acceptance criteria:
  # - `currency_mismatch_findings/1` names, per security, its currency_code,
  #   the stored provider currency and when it was read.
  # - `computation_basis("currency_mismatch")` names the input (the stored
  #   provider currency and provider_currency_at), the reference
  #   (currency_code), the window (the read that stored it, which a value
  #   that cannot be stored leaves standing), the gaps (null is not yet
  #   known, never a mismatch), the threshold (any difference, letter case
  #   included) and which securities are left out.
  test "the currency findings and basis name the stored provider currency and when it was read" do
    dollar = stated!("Dollar Line", "EUR", "USD")

    assert DataQuality.currency_mismatch_findings([dollar]) == [
             %{
               security_id: dollar.id,
               currency_code: "EUR",
               provider_currency: "USD",
               provider_currency_at: @read_at
             }
           ]

    basis = DataQuality.computation_basis("currency_mismatch")

    assert basis.input_series =~ "provider_currency"
    assert basis.input_series =~ "provider_currency_at"
    assert basis.reference =~ "currency_code"
    assert basis.window =~ "stored"
    assert basis.window =~ "earlier read standing"
    assert basis.gaps =~ "not yet known"
    assert basis.threshold =~ "GBp"
    assert basis.assumptions =~ "benchmark"
    assert basis.assumptions =~ "unless it is held"
  end

  # User story (#1494):
  # As the operator and as the agent working the catalog,
  # I want every security whose stored asset class is none of the classes
  # in one data-quality set,
  # so that a group's key stored by a move before the refusal is named and
  # I set each one's class myself.
  #
  # Acceptance criteria:
  # - The set holds a security stored with a group's key
  #   (leverage_products, investment_products) or any other code outside
  #   the set, benchmark and retired ones included: the stored value is
  #   wrong whatever the flags.
  # - A security with a class of the set, or none (automatic), is not in it,
  #   nor is a row that names no security.
  # - Its count is its list's length; reading it rewrites nothing.
  test "asset_class_outside_set holds the securities stored with a code outside the set" do
    stored! = fn name, code, flags ->
      security = update!(create_security!(name: name, ticker: nil), flags)
      overwrite!(security, asset_class: code)
    end

    stored!.("Harbor Index Line", "not_a_class", %{is_benchmark: true})
    lever = stored!.("Kestrel Turbo", "leverage_products", %{})
    stored!.("Ostsee Express", "investment_products", %{is_retired: true})
    stored!.("Unsorted Line", nil, %{})
    create_security!(name: "Arbolia", ticker: nil)

    outside = ["Harbor Index Line", "Kestrel Turbo", "Ostsee Express"]

    assert DataQuality.list_opts("asset_class_outside_set") == []
    assert names(DataQuality.list("asset_class_outside_set")) == outside
    assert DataQuality.count("asset_class_outside_set") == 3
    assert DataQuality.count("asset_class_outside_set", is_retired: true) == 1

    # Rows loaded without the query half, one that names no security among them.
    rows = [%{} | Catalog.list_securities_with_metrics()]
    assert names(DataQuality.refine(rows, "asset_class_outside_set")) == outside

    # Listed, never rewritten.
    reread = Repo.get!(Security, lever.id)
    assert {reread.asset_class, reread.updated_at} == {"leverage_products", lever.updated_at}
  end

  # User story (#1113, #1186; PR #1102):
  # As the operator's agent paging through a data-quality set,
  # I want the page cut after the set's rule and after the sort I asked for,
  # so that a short or empty page means the set has ended, not that the page
  # was cut from the whole catalog before the rule ran.
  #
  # Acceptance criteria:
  # - With fresh and retired securities sorting first, a set's pages are full
  #   but the last, for the rules read off the quotes and the rates and for
  #   missing_logo, which pages in its query.
  # - A sort by a quote's figure sorts the whole set before the page is cut.
  # - A delta read keeps its change order under the same sort, and its page.
  test "a set is paged after its rule, its sort and its delta cut" do
    # Changed in this order, which is neither the names' nor the prices'.
    for {name, age, close, opts} <- [
          {"D Stale AG", 30, "30", []},
          {"F Unpriced AG", nil, nil, []},
          {"A Retired AG", nil, nil, [flags: %{is_retired: true}]},
          {"C Stale AG", 30, "10", []},
          {"B Fresh AG", 1, "10", [logo: true]},
          {"E Stale AG", 30, "20", []},
          {"G Rateless Inc", 1, "10", [logo: true, currency: "ZAR"]},
          {"H Rateless Inc", 1, "10", [logo: true, currency: "ZAR"]}
        ] do
      security =
        create_security!(name: name, ticker: nil, currency: Keyword.get(opts, :currency, "EUR"))

      update!(security, Keyword.get(opts, :flags, %{}))
      if close, do: put_quote!(security, day(-age), close)
      if opts[:logo], do: {:ok, _} = Catalog.put_logo_attributes(security, %{"logo_path" => "/l"})
    end

    price = [sort: {:latest_price, :desc}]
    delta = [delta: %{cut: ~N[2000-01-01 00:00:00], after_id: nil}] ++ price

    rows = [
      {"stale_quote", [limit: 2], ["C Stale AG", "D Stale AG"]},
      {"stale_quote", [limit: 2, offset: 2], ["E Stale AG", "F Unpriced AG"]},
      {"stale_quote", [limit: 2, offset: 4], []},
      {"stale_quote", [offset: 3], ["F Unpriced AG"]},
      {"missing_quote", [limit: 1], ["F Unpriced AG"]},
      {"missing_fx", [limit: 1], ["G Rateless Inc"]},
      {"missing_fx", [limit: 1, offset: 1], ["H Rateless Inc"]},
      {"missing_logo", [limit: 2], ["C Stale AG", "D Stale AG"]},
      {"missing_logo", [limit: 2, offset: 2], ["E Stale AG", "F Unpriced AG"]},
      {"stale_quote", price ++ [limit: 2], ["D Stale AG", "E Stale AG"]},
      {"stale_quote", price ++ [limit: 2, offset: 2], ["C Stale AG", "F Unpriced AG"]},
      {"missing_logo", price ++ [limit: 2, offset: 2], ["C Stale AG", "F Unpriced AG"]},
      {"stale_quote", delta ++ [limit: 2, offset: 1], ["F Unpriced AG", "C Stale AG"]},
      {"missing_logo", delta ++ [limit: 2, offset: 1], ["F Unpriced AG", "C Stale AG"]}
    ]

    assert Enum.map(rows, fn {id, opts, _} -> {id, opts, names(DataQuality.list(id, opts))} end) ==
             rows
  end

  # One security with a price of yesterday and a logo, one last priced a month
  # ago, one never priced.
  defp quote_and_logo_world do
    fresh = create_security!(name: "Fresh AG", ticker: "FRS")
    put_quote!(fresh, day(-1), "100")
    {:ok, _} = Catalog.put_logo_attributes(fresh, %{"logo_path" => "/logos/frs.png"})

    stale = create_security!(name: "Stale AG", ticker: "STL")
    put_quote!(stale, day(-30), "100")

    %{stale: stale, unpriced: create_security!(name: "Unpriced AG", ticker: "UNP")}
  end

  # Bought at `price` and quoted at `close` on one day.
  defp traded_and_quoted!(world, security, price, close) do
    buy!(world, security, quantity: "100", price: price, date: ~D[2026-03-12])
    put_quote!(security, ~D[2026-03-12], close)
  end

  # A security traded in `currency` whose provider stated `provider_currency`.
  defp stated!(name, currency, provider_currency) do
    security = create_security!(name: name, currency: currency, ticker: nil)
    sync = Actor.system_job("quote_sync")

    {:ok, security} =
      Catalog.put_provider_currency(sync, security, provider_currency, @read_at)

    security
  end

  defp update!(security, attrs) do
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), security, attrs)
    security
  end

  # In the order of the answer: by name unless the caller sorts.
  defp names(rows), do: Enum.map(rows, & &1.security.name)
end
