defmodule Portfolixir.Portfolios.ReconcileTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.WorldFixtures, only: [base_world: 0, base_world: 1, buy!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Portfolios.Reconcile

  @guidance "resolve a difference by booking the missing transaction of the correct kind; " <>
              "balance snapshots and unpriced deliveries are last resorts that distort cost basis"
  @weak_caveat "confirm the security before booking"

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{name: "Example AG", currency_code: "EUR"}, attrs)
      )

    security
  end

  defp row(identifier, quantity, extra \\ %{}) do
    Map.merge(
      %{identifier: identifier, quantity: Decimal.new(quantity), currency: nil, security_id: nil},
      extra
    )
  end

  # User story:
  # As the operating agent reconciling an external broker position list,
  # I want each row matched through the ADR-0029 stable-identity ladder with
  # its matched tier reported and the quantity delta computed exactly,
  # so that a discrepancy is an exact, bookable fact instead of arithmetic
  # done in a token predictor's head (ADR-0029 6, FR-35).
  #
  # Acceptance criteria:
  # - A valid ISIN matches the security that has it, or had it before; any
  #   other identifier its WKN, then its ticker or its name with the currency.
  #   Codes match in any letter case and without the spaces around them.
  # - A security found through several of these is one match, by the strongest.
  # - A ticker's or a name's match is weak and carries the caveat.
  # - delta = external - ledger, exactly: negative when the ledger holds more.
  # - The answer embeds the resolution guidance verbatim.
  #
  # A row: what it shows, the security held, how many, the list's row, the
  # delta and the tier.
  @matched [
    {"the current ISIN, in lower case", %{name: "Identified AG", isin: "DEEXMPL30018"}, "10",
     {"deexmpl30018", "12.5", nil}, {"2.5", :isin}},
    {"an ISIN the security had before", %{name: "Renamed AG", former_isin: "DEEXMPL30026"}, "3",
     {"DEEXMPL30026", "3", nil}, {"0", :former_isin}},
    {"a WKN with spaces around it", %{name: "Wkn AG", wkn: "IDENT7"}, "7", {" IDENT7 ", "7", nil},
     {"0", :wkn}},
    {"a WKN that is the ticker too",
     %{name: "Sametick AG", wkn: "SAME01", ticker_symbol: "SAME01"}, "5", {"SAME01", "5", "EUR"},
     {"0", :wkn}},
    {"a ticker, in lower case", %{name: "Ticker AG", ticker_symbol: "TCK"}, "4",
     {"tck", "4", "eur"}, {"0", :ticker}},
    {"a name with spaces around it", %{name: "Nameonly Corp"}, "10",
     {" Nameonly Corp ", "9.5", "EUR"}, {"-0.5", :name}},
    # The import's name tier reads a name and its joined form as one name: an
    # earlier JSON import stored the list's "V + S AG" as "V+SAG".
    {"a name stored in its joined form", %{name: "V+SAG"}, "5", {"V + S AG", "5", "EUR"},
     {"0", :name}},
    # Twelve letters whose check digit is wrong are no ISIN, so they are a name.
    {"a name that looks like an ISIN", %{name: "DEEXMPL30019"}, "1", {"DEEXMPL30019", "1", "EUR"},
     {"0", :name}}
  ]

  test "an identifier finds the security it names, by the strongest tier" do
    world = base_world()

    held =
      for {label, attrs, quantity, _row, _expected} <- @matched do
        {label, held!(world, attrs, quantity), quantity}
      end

    rows =
      for {_label, _attrs, _held, {identifier, quantity, currency}, _expected} <- @matched,
          do: row(identifier, quantity, %{currency: currency})

    result = Reconcile.run(rows)
    by_security = Map.new(result.matched, &{&1.security.id, &1})

    read =
      for {label, security, _quantity} <- held do
        matched = by_security[security.id]

        {label,
         matched &&
           %{
             ledger: digits(matched.ledger_quantity),
             external: digits(matched.external_quantity),
             delta: digits(matched.delta),
             tier: matched.matched_via,
             weak: matched.weak_match,
             caveat: matched.caveat
           }}
      end

    expected =
      for {label, _attrs, ledger, {_identifier, external, _currency}, {delta, tier}} <- @matched do
        weak = tier in [:ticker, :name]
        caveat = if weak, do: @weak_caveat

        {label,
         %{
           ledger: ledger,
           external: external,
           delta: delta,
           tier: tier,
           weak: weak,
           caveat: caveat
         }}
      end

    assert read == expected
    assert {result.ambiguous, result.unmatched, result.missing_from_list} == {[], [], []}
    assert result.guidance == @guidance
  end

  defp held!(world, attrs, quantity) do
    {former, attrs} = Map.pop(attrs, :former_isin)
    security = security!(if former, do: Map.put(attrs, :isin, former), else: attrs)
    buy!(world, security, quantity: quantity)

    if former,
      do: {:ok, _} = Catalog.record_isin_change(Actor.owner_ui(), security, "DEEXMPL30034")

    security
  end

  # User story:
  # As the operating agent,
  # I want an identifier that names no security reported unmatched with its
  # reason, never guessed,
  # so that a bare ticker cannot become another currency's security
  # (ADR-0029 6).
  #
  # Acceptance criteria:
  # - A valid ISIN is looked up as an ISIN only: a security that is merely
  #   named like it does not match.
  # - A name or a ticker without its currency is unmatched with the reason
  #   :currency_required, although one security bears it.
  # - An identifier of spaces matches nothing.
  test "an identifier that names no security is unmatched, with the reason" do
    world = base_world()

    for attrs <- [%{name: "USEXMPL10014"}, %{name: "Bitcoin", ticker_symbol: "BTC"}],
        do: buy!(world, security!(attrs), quantity: "1")

    result =
      Reconcile.run([
        row("USEXMPL10014", "1", %{currency: "EUR"}),
        row("Bitcoin", "1"),
        row("BTC", "1"),
        row("   ", "1", %{currency: "EUR"})
      ])

    assert Enum.map(result.unmatched, &{&1.identifier, &1.reason}) == [
             {"USEXMPL10014", :no_match},
             {"Bitcoin", :currency_required},
             {"BTC", :currency_required},
             {"   ", :no_match}
           ]

    assert {result.matched, result.ambiguous} == {[], []}
  end

  # User story:
  # As the operating agent,
  # I want the exactly-one rule applied ACROSS THE UNION of the remaining
  # tiers for non-ISIN identifiers,
  # so that a string matching one security's WKN and another's ticker is
  # surfaced as ambiguous with candidates, never silently picked (ADR-0029 6).
  #
  # Acceptance criteria:
  # - Cross-tier ambiguity (WKN of A, ticker of B) reports both candidates,
  #   and neither is reported as absent from the list.
  test "a WKN-of-A / ticker-of-B identifier is ambiguous with both candidates" do
    world = base_world()
    a = security!(%{name: "Alpha AG", wkn: "AMBIG1"})
    b = security!(%{name: "Beta AG", ticker_symbol: "AMBIG1"})
    buy!(world, a, quantity: "1")
    buy!(world, b, quantity: "2")

    result = Reconcile.run([row("AMBIG1", "3", %{currency: "EUR"})])

    assert result.matched == []
    assert [ambiguous] = result.ambiguous
    assert ambiguous.identifier == "AMBIG1"
    assert Enum.sort(Enum.map(ambiguous.candidates, & &1.id)) == Enum.sort([a.id, b.id])
    assert result.missing_from_list == []
  end

  # User story:
  # As the operating agent,
  # I want rows resolving to the same security aggregated,
  # so that I never see two contradictory deltas for one position (ADR-0029 6).
  #
  # Acceptance criteria:
  # - External quantities of rows for one security are summed exactly.
  # - The aggregation is noted (aggregated flag, contributing rows listed
  #   with their own tiers); the match is the strongest row's.
  test "rows for one security aggregate into one with summed external quantity" do
    world = base_world()
    security = security!(%{name: "Split Lot AG", isin: "DEEXMPL30034"})
    buy!(world, security, quantity: "10")

    result =
      Reconcile.run([
        row("Split Lot AG", "0.5", %{currency: "EUR"}),
        row("DEEXMPL30034", "4.25"),
        row("DEEXMPL30034", "5.25")
      ])

    assert [matched] = result.matched
    assert matched.aggregated
    assert {matched.matched_via, matched.weak_match} == {:isin, false}
    assert {digits(matched.external_quantity), digits(matched.delta)} == {"10", "0"}

    assert Enum.map(matched.rows, &{&1.index, &1.identifier, digits(&1.quantity), &1.matched_via}) ==
             [
               {0, "Split Lot AG", "0.5", :name},
               {1, "DEEXMPL30034", "4.25", :isin},
               {2, "DEEXMPL30034", "5.25", :isin}
             ]
  end

  # User story:
  # As the operating agent,
  # I want ledger positions absent from the external list surfaced,
  # so that a position the broker no longer shows is a visible gap, not a
  # silent omission (FR-7).
  #
  # Acceptance criteria:
  # - A held security matched by no row appears under missing_from_list with
  #   its exact ledger quantity.
  # - Matched securities do not appear there.
  test "held ledger positions absent from the list are surfaced" do
    world = base_world()
    listed = security!(%{name: "Listed AG", isin: "DEEXMPL30042"})
    absent = security!(%{name: "Forgotten AG", isin: "FREXMPL30056"})
    buy!(world, listed, quantity: "2")
    buy!(world, absent, quantity: "6.5")

    result = Reconcile.run([row("DEEXMPL30042", "2")])

    assert [missing] = result.missing_from_list
    assert {missing.security.id, digits(missing.ledger_quantity)} == {absent.id, "6.5"}
  end

  # User story:
  # As the operating agent,
  # I want an explicit security_id pin to override the ladder,
  # so that a decided identity sticks without re-deciding each call.
  #
  # Acceptance criteria:
  # - A pinned row matches that security regardless of its identifier.
  # - An unknown pinned id is surfaced as unmatched, never silently dropped.
  test "an explicit security_id pins the match; an unknown pin is surfaced" do
    world = base_world()
    security = security!(%{name: "Pinned AG"})
    buy!(world, security, quantity: "3")

    result =
      Reconcile.run([
        row("whatever the broker calls it", "3", %{security_id: security.id}),
        row("ghost", "1", %{security_id: security.id + 1_000_000})
      ])

    assert [matched] = result.matched
    assert {matched.security.id, matched.matched_via} == {security.id, :pinned}
    assert digits(matched.delta) == "0"

    assert [%{identifier: "ghost", reason: :unknown_security_id}] = result.unmatched
  end

  # User story:
  # As the operating agent,
  # I want an optional portfolio scope bounding the compare,
  # so that I can reconcile one depot list without other portfolios' positions
  # bleeding into the deltas — and the response states its basis (FR-13).
  #
  # Acceptance criteria:
  # - Unscoped: quantities sum across the whole instance; basis says so.
  # - portfolio_id scope: only that portfolio's ledger quantities count.
  test "the portfolio scope bounds the compare and the basis states it" do
    first = base_world(name: "First")
    second = base_world(name: "Second")
    security = security!(%{name: "Everywhere AG", isin: "DEEXMPL30026"})
    buy!(first, security, quantity: "10")
    buy!(second, security, quantity: "4")
    rows = [row("DEEXMPL30026", "14")]

    read = fn result ->
      assert [matched] = result.matched
      basis = Map.take(result.basis, [:scope, :portfolio_id, :as_of])
      {basis, digits(matched.ledger_quantity), digits(matched.delta)}
    end

    today = Clock.today()

    assert read.(Reconcile.run(rows)) ==
             {%{scope: :instance, portfolio_id: nil, as_of: today}, "14", "0"}

    id = first.portfolio.id

    assert read.(Reconcile.run(rows, portfolio_id: id)) ==
             {%{scope: :portfolio, portfolio_id: id, as_of: today}, "10", "4"}
  end
end
