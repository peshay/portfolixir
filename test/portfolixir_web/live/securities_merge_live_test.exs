defmodule PortfolixirWeb.SecuritiesMergeLiveTest do
  # ADR-0050 §8, §9, §10 on the securities page (L5b, #608; board
  # 03-security-merge, pick G3-A: the identity choice as two option cards,
  # one consequence line each, never preselected; the flow reuses G2-B's two
  # steps). The merge the page applies is the one the API applies
  # (Portfolixir.Lifecycle); what is pinned here is what the operator sees
  # and sends. What the preview says of each refusal, setting and identifier
  # is securities/merge_preview_test.exs. Every name, identifier, price and
  # quantity is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.MergeWorlds, only: [import_row!: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      create_security!: 1,
      delivery!: 6,
      depot!: 3,
      policy_rule!: 3,
      put_quote!: 3,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias Portfolixir.Knowledge
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.MergeFlowsCase, as: MergeFlows

  @owner Actor.owner_ui()
  @dialog "#security-merge-dialog"
  @confirm "#{@dialog} [data-role='merge-confirm']"
  @fund "Meridian Global Equity ETF"

  setup do
    world = base_world(name: "Main", cash_name: "Checking", depot_name: "Depot 1")

    Map.merge(world, %{
      target: security!(@fund, isin: "XM0000000013"),
      source: security!(@fund, isin: "XM0000000021"),
      today: Clock.today()
    })
  end

  # User story:
  # As the operator who found a duplicate security,
  # I want "Merge into…" in its row menu to open a first step where I search
  # the target, see every candidate that cannot take the history with its
  # reason, and never the duplicate itself,
  # so that I choose the target among hundreds of securities knowing why the
  # others are out (board 03, step 1).
  #
  # Acceptance criteria:
  # - The row menu lists "Merge into…" after "Mark as benchmark" and before
  #   "Delete", not in the danger colour.
  # - Step 1 of 2 is titled for the source and names its ISIN, currency,
  #   bookings and creation date.
  # - The list is empty until a search; a search lists matching securities,
  #   never the source; one of another currency or benchmark flag is
  #   disabled and names its reason; the only legal target is chosen.
  # - "Continue to preview" goes on to step 2.
  test "step 1 searches the target and names why a candidate cannot take the history", ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, source, "5", "110.00", ~D[2025-02-10])
    bought!(ctx, target, "10", "100.00", ~D[2025-01-10])
    bought!(ctx, target, "2", "120.00", ~D[2025-07-01])
    usd = security!("Meridian Global Equity ETF USD", isin: "XM0000000039", currency: "USD")
    bench = security!("Meridian World Index", isin: "XM0000000062")
    {:ok, _} = Catalog.update_security(@owner, bench, %{is_benchmark: true})

    view = open(ctx.conn, "/securities")
    open_menu(view, source)

    assert text(view, "#row-menu-#{source.id}") =~ ~r/Mark as benchmark.*Merge into….*Delete/
    refute has_element?(view, "[data-role='menu-merge'].row-context-menu__item--danger")
    view |> element("#row-menu-#{source.id} [data-role='menu-merge']") |> render_click()

    assert text(view, "#{@dialog} h2") == "Merge #{@fund} Step 1 of 2 · Target"

    assert said(view, "merge-route") =~
             "XM0000000021 · EUR · 1 booking · created #{Date.to_iso8601(ctx.today)}"

    assert merge_targets(view) == []
    search(view, "Meridian")

    assert Enum.sort(merge_targets(view)) ==
             Enum.sort(["#{target.id}", "#{usd.id}", "#{bench.id}"])

    assert has_element?(view, "#merge-target-#{target.id}:not([disabled])[checked]")

    for {security, disabled?, words} <- [
          {target, false, "2 bookings"},
          {usd, true, "different currency"},
          {bench, true, "only one of the two is a benchmark"}
        ] do
      assert has_element?(view, "#merge-target-#{security.id}[disabled]") == disabled?
      assert has_element?(view, "[data-role='merge-target'][data-id='#{security.id}']", words)
    end

    assert has_element?(view, @dialog, "Not selectable (2)")

    click(view, "merge-continue")
    assert has_element?(view, @dialog, "Step 2 of 2 · Preview")
  end

  # User story (UX-DR26, a cut list says so; the search's cap of 25):
  # As the operator searching the target by a word that many securities
  # carry,
  # I want the first step to say that it lists only the first of them, and to
  # choose nothing for me from a cut list,
  # so that I do not take the 25 rows for all there is, nor a target for the
  # only one that can take the history.
  #
  # Acceptance criteria:
  # - Exactly 25 matches beside the source are 25 rows, with no word of a
  #   cut; the only legal one is chosen.
  # - With a 26th, the 25 rows stay and the step says "More than 25
  #   securities match; the first 25 by name are shown, and a narrower search
  #   finds the rest."
  # - The 26th could take the history as well, so nothing is chosen, and
  #   "Continue to preview" waits.
  # - A search narrowed to the 26th lists and chooses it.
  # - What the step chose for a narrow search it lets go when the next one is
  #   cut; the operator's own pick stays through both.
  test "step 1 says that a search over the cap is cut, and chooses nothing from it", ctx do
    %{source: source, target: target} = ctx
    for i <- 11..34, do: security!("Meridian Global Note #{i}", currency: "USD")

    chosen = "#{@dialog} input[type='radio'][checked]"
    cut = "#{@dialog} [data-role='merge-cut']"
    waiting = "#{@dialog} [data-role='merge-continue'][disabled]"

    view = open(ctx.conn, "/securities")
    open_target_search(view, source)
    search(view, "Meridian")

    assert length(merge_targets(view)) == 25
    refute has_element?(view, cut)
    assert has_element?(view, "#merge-target-#{target.id}[checked]")

    last = security!("Meridian Global Zone ETF", isin: "XM0000000047")
    search(view, "Meridian")

    assert length(merge_targets(view)) == 25
    refute "#{last.id}" in merge_targets(view)

    assert text(view, cut) ==
             "More than 25 securities match; the first 25 by name are shown, " <>
               "and a narrower search finds the rest."

    refute has_element?(view, chosen)
    assert has_element?(view, waiting)

    search(view, "Meridian Global Zone")
    assert merge_targets(view) == ["#{last.id}"]
    refute has_element?(view, cut)
    assert has_element?(view, "#merge-target-#{last.id}[checked]")

    search(view, @fund)
    assert has_element?(view, "#merge-target-#{target.id}[checked]")
    search(view, "Meridian")
    assert has_element?(view, cut)
    refute has_element?(view, chosen)
    assert has_element?(view, waiting)

    pick(view, target)

    for query <- [@fund, "Meridian"] do
      search(view, query)
      assert has_element?(view, "#merge-target-#{target.id}[checked]")
    end
  end

  # User story (with Sprint 23 V2, #957, board 01 ①b, the empty state; the
  # closing act's UAT-2; and Sprint 40 P3, #1603; R-048, the parity pin):
  # As the operator repairing a duplicate that carries a second ISIN and a
  # second copy of the history,
  # I want the preview of exactly that pair to ask which ISIN stays, as two
  # cards each saying what becomes of the other, nothing preselected, and
  # what to do with the equal bookings, over a holdings sum that is the one
  # the agent reads for the same pair,
  # so that I make both decisions myself and see their consequence where I
  # make them (pick G3 = A, ADR-0050 §8, §9).
  #
  # Acceptance criteria (the registry rows `securities/merge_preview.ex`
  # holdings/2, sum/2 and body/1 in page_figures_have_a_twin_test.exs):
  # - Source and target stand as two cards, the source's role "Source ·
  #   deleted", each with its ISIN.
  # - "ISIN afterwards" offers "Keep XS…17" and "Adopt XS…25", each with one
  #   consequence line; neither is checked.
  # - Period: holdings as of today, every booking counted from its date. The
  #   target is held in Depot 1 and in a second depot the source does not
  #   hold; the two share one equal buy in Depot 1. Source and Target equal
  #   each side's quantity over every depot in GET
  #   /api/v1/holdings/by_security. "Holdings afterwards" equals the
  #   target's holdings outside the source's depots plus the outcome's
  #   positions[] after quantities, summed (GET
  #   /api/v1/securities/:id/merge_preview): "keep both" until the
  #   duplicates are to go, the line under it the other outcome with the
  #   difference of the two.
  # - The counts name the moved bookings, the equal one, the quote that
  #   fills a gap and the day both have a quote; the colliding manual quote
  #   is listed with both closes. The equal booking has a two-line form
  #   under 720 px beside the table (DC-10).
  # - With flow_changes empty, one basis line says that no external flow
  #   moves, and there is no flow section.
  # - The confirm is disabled with both missing choices named; choosing
  #   "Adopt" shows the date of the ISIN change prefilled with today.
  test "the preview asks for the ISIN and the duplicates, and its sum is the API's", ctx do
    %{source: source, target: target} = ctx
    second = depot!(ctx.portfolio, ctx.cash, "Depot 2")

    for {world, security, quantity, price, date} <- [
          {ctx, target, "12.5", "100.00", ~D[2025-01-10]},
          {%{ctx | depot: second}, target, "3.25", "104.00", ~D[2025-01-20]},
          {ctx, target, "2", "120.00", ~D[2025-07-01]},
          {ctx, source, "2", "120.00", ~D[2025-07-01]},
          {ctx, source, "4.75", "105.00", ~D[2025-02-12]}
        ],
        do: bought!(world, security, quantity, price, date)

    put_quote!(target, ~D[2025-12-31], "71.40")
    put_quote!(source, ~D[2025-12-31], "71.55")
    put_quote!(source, ~D[2026-01-02], "72.00")

    api = api_data(api_path(source, target))["outcome_by_collapse_key_equal"]

    held =
      for row <- api_data("/api/v1/holdings/by_security")["holdings"],
          into: %{},
          do: {row["security_id"], Decimal.new(row["quantity"])}

    sum = fn outcome, side ->
      for %{^side => %{"quantity" => quantity}} <- api[outcome]["positions"],
          reduce: Decimal.new(0) do
        total -> Decimal.add(total, quantity)
      end
    end

    elsewhere = Decimal.sub(held[target.id], sum.("false", "target"))
    [keep, collapsed] = for key <- ~w(false true), do: Decimal.add(elsewhere, sum.(key, "after"))

    # The world's own figures: 6.75 + 17.75 = 24.5, and 22.5 without the
    # equal buy; the second depot's 3.25 is in both.
    assert Enum.map([held[source.id], held[target.id], elsewhere, keep, collapsed], &digits/1) ==
             ~w(6.75 17.75 3.25 24.5 22.5)

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    for part <- ["Source · deleted", "XM0000000021", "Target · stays", "XM0000000013"],
        do: assert(said(view, "merge-pair") =~ part)

    assert said(view, "merge-identity-choice") =~
             "Keep XM0000000013 the target's ISIN " <>
               "XM0000000021 becomes a former ISIN of this security. " <>
               "Adopt XM0000000021 the source's ISIN " <>
               "XM0000000013 becomes a former ISIN; the target carries XM0000000021 afterwards."

    for name <- ~w(identity collapse),
        do: refute(has_element?(view, "#{@dialog} input[name='merge[#{name}]'][checked]"))

    refute has_element?(view, "#{@dialog} input[name='merge[isin_changed_on]']")

    assert said(view, "merge-identity") ==
             "Source 6.75 shares + + Target 17.75 shares = = Holdings afterwards 24.5 shares 22.5 shares if the equal booking is removed (-2)"

    assert has_element?(view, "[data-role='merge-pairs'] .merge-wide table.merge-table")

    assert text(view, "[data-role='merge-pairs'] .merge-lines.merge-narrow li") =~
             ~r/^2025-07-01 · Buy .*Depot 1/

    counts = "#{@dialog} [data-role='merge-counts']"

    assert Enum.zip(texts(view, "#{counts} dt"), texts(view, "#{counts} dd")) == [
             {"2", "bookings move to the target"},
             {"1", "booking is equal in both securities — choice below"},
             {"1", "quote of the source fills a gap in the target"},
             {"1", "day with a quote in both — the target's applies — 1 of them manual, table"}
           ]

    assert said(view, "merge-quote-collisions") =~ ~r/2025-12-31 71\.40 .*71\.55/

    assert MergeFlows.api_flow_changes(api_path(source, target)) == []
    MergeFlows.assert_empty(view, @dialog)

    assert has_element?(view, "#{@confirm}[disabled]")

    assert said(view, "merge-why") ==
             "Choice for the ISIN missing · Choice for the equal booking missing"

    answer(view, "Adopt XM0000000021")
    changed_on = "#{@dialog} input[name='merge[isin_changed_on]']"
    assert attribute(view, changed_on, "value") == Date.to_iso8601(ctx.today)
    assert has_element?(view, "#{@confirm}[disabled]")

    answer(view, "remove as duplicates")

    assert said(view, "merge-identity") =~
             "Holdings afterwards 22.5 shares 24.5 shares if the equal booking is kept (+2)"

    refute has_element?(view, "#{@confirm}[disabled]")
    assert has_element?(view, @confirm, "Merge into #{@fund}")
  end

  # User story (Sprint 40 P3, #1603; R-048, the parity pin):
  # As the owner who does not read code,
  # I want the amount the security merge preview prints for an equal booking
  # held against the booking the agent reads,
  # so that the figure the dialog computes and the stored booking cannot
  # drift apart unnoticed.
  #
  # Acceptance criteria (the registry row
  # `securities/merge_preview.ex pair_amount/2` in
  # page_figures_have_a_twin_test.exs):
  # - Period: none; one booking's own fields.
  # - Two equal pairs: a buy written as the importer writes it (gross_amount
  #   1,506.20, the cash moved with its 2.50 fees) and one written as the
  #   API writes it (no gross_amount, 1.00 fees).
  # - Each pair's Amount equals the source booking's GET
  #   /api/v1/transactions/:id gross_amount, else quantity × price, to the
  #   printed cent.
  #
  # Finding (S2, recorded with P3's report; the row says so): the column
  # states no single figure. For the imported buy it prints the cash moved,
  # fees in (1,506.20), where the security's Transaktionen tab prints Brutto
  # 1,503.70 for the same booking; for the API buy it prints quantity ×
  # price, fees out (349.97), where the history's Betrag of the same booking
  # is the cash moved, 350.97. The assertions below state the difference as
  # it stands.
  test "an equal booking's amount is the stored booking's", ctx do
    %{source: source, target: target} = ctx

    [_target, {source_imported, source_api_buy}] =
      for security <- [target, source] do
        imported =
          import_row!(%{
            portfolio_id: ctx.portfolio.id,
            securities_account_id: ctx.depot.id,
            cash_account_id: ctx.cash.id,
            security_id: security.id,
            type: "buy",
            date: ~D[2025-03-03],
            quantity: "10",
            price: "150.37",
            fees: "2.50",
            gross_amount: "1506.20",
            currency_code: "EUR"
          })

        by_api =
          buy!(ctx, security, quantity: "3.5", price: "99.99", fees: "1.00", date: ~D[2025-06-02])

        {imported, by_api}
      end

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    amounts =
      for row <-
            view
            |> document()
            |> Floki.find("[data-role='merge-pairs'] .merge-wide table.merge-table tbody tr"),
          into: %{} do
        [date, _kind, _quantity, amount, _place] = texts(row, "td")
        {date, amount}
      end

    pairs = api_data(api_path(source, target))["key_equal_pairs"]

    twins =
      for pair <- pairs, into: %{} do
        booking = api_data("/api/v1/transactions/#{pair["source_transaction_id"]}")

        amount =
          booking["gross_amount"] ||
            Decimal.mult(Decimal.new(booking["quantity"]), Decimal.new(booking["price"]))

        {booking["date"], "#{Format.money(Decimal.new(amount), "en")} EUR"}
      end

    assert amounts == twins
    assert amounts == %{"2025-03-03" => "1,506.20 EUR", "2025-06-02" => "349.97 EUR"}

    # The finding, as it stands: the same two source bookings on the
    # security's Transaktionen tab (Brutto) and in the history (Betrag).
    detail = open(ctx.conn, "/securities/#{source.id}?tab=transactions")
    gross = ~s(tr[data-tx-id="#{source_imported.id}"] td[data-role="gross"])
    assert text(detail, gross) == "1,503.70"

    history = open(ctx.conn, "/transactions")
    row = ~s(#transaction-list tr[data-transaction="#{source_api_buy.id}"])
    assert text(history, ~s(#{row} td[data-role="amount"])) == "-350.97 EUR"
  end

  # User story (Sprint 23 V2, #957; board ux-design-2026-11-02-sprint23/01
  # ①b: the security preview takes the depot's section unchanged):
  # As the operator choosing whether two securities' equal bookings are
  # duplicates,
  # I want the preview to list every external flow removing them drops or
  # moves, with the method behind the section's ⓘ,
  # so that I see how my time-weighted return changes before I choose,
  # exactly as the agent reads it from the API.
  #
  # Acceptance criteria:
  # - After the equal bookings' choice, the depot preview's section lists
  #   one row per flow_changes entry of the API's "true" outcome for the
  #   same pair, in its order: same count, kind, date, booking, quantity and
  #   amount.
  # - A collapsed inbound delivery of 10 at 80.00 reads "removed", -10 and
  #   -800.00 EUR "at the booked price" in its depot; a buy of 5 at 88.00
  #   whose depot is in a view and whose cash account is not reads "removed
  #   at the view boundary", -440.00 EUR "at the booked value" in that view.
  # - Under 720 px the same rows are two-line rows; the ⓘ holds the five
  #   method sentences, the basis line stays visible.
  test "step 2 lists the external flows a collapse removes, as the API does", ctx do
    %{source: source, target: target} = ctx
    core = bucket!("Core")
    :ok = Buckets.set_depot_default_buckets(@owner, ctx.depot, [core.id])
    core_view = view!("Core view", [core])

    [{s_in, s_buy}, _target] =
      for security <- [source, target] do
        delivered =
          delivery!(ctx, "inbound_delivery", security, "10", ~D[2025-03-03], price: "80.00")

        {delivered, bought!(ctx, security, "5", "88.00", ~D[2025-07-01])}
      end

    api = MergeFlows.api_flow_changes(api_path(source, target))
    kinds = Enum.map(api, &{&1["kind"], &1["collapsed_transaction_id"]})
    assert kinds == [{"removed", s_in.id}, {"boundary_removed", s_buy.id}]

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)
    MergeFlows.assert_parity(view, @dialog, api)

    assert MergeFlows.cells(view, @dialog) == [
             [
               "2025-03-03",
               "removed",
               "Inbound delivery · #{@fund} Depot 1",
               "-10",
               "-800.00 EUR at the booked price"
             ],
             [
               "2025-07-01",
               "removed at the view boundary",
               "Buy · #{@fund} View “#{core_view.name}”",
               "—",
               "-440.00 EUR at the booked value"
             ]
           ]

    MergeFlows.assert_section(view, @dialog)
  end

  # User story (with Sprint 19 PR γ U3, issue 1061; board 05, found while
  # drawing 3 — the detail Overview):
  # As the operator who made both choices,
  # I want the confirm to apply exactly the plan I read, with my choices,
  # then close, report inline and open the survivor, whose detail says it
  # carries a former ISIN and what it was merged from, each day as the
  # page's language writes it,
  # so that the repair is visible where I read the security afterwards
  # (board 03, "Danach").
  #
  # Acceptance criteria:
  # - Each choice is made on the card that says it. Confirming merges under
  #   the preview's digest and both choices: the source is gone, the target
  #   holds the equal booking once and carries the adopted ISIN, the old one
  #   is a former ISIN from the date given, the record names the choices.
  # - The result is reported inline; the survivor's detail opens and its
  #   basis line names the former ISIN and the merge, the merge's date
  #   linking its record in the merge list (Sprint 17 V1, G2-A ⑤).
  # - In German the line reads "frühere ISIN … (bis 15.09.2025)" and
  #   "zusammengeführt am <today, DD.MM.YYYY> …", and the record's ISIN line
  #   "Änderung vom 15.09.2025".
  # - The line is a flex row, so its clauses sit in one inline span: a link
  #   among them would otherwise split the sentence into flex items.
  test "confirming applies the digest and both choices, and the survivor says so", ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, target, "10", "100.00", ~D[2025-01-10])
    for security <- [target, source], do: bought!(ctx, security, "2", "120.00", ~D[2025-07-01])
    bought!(ctx, source, "3", "105.00", ~D[2025-02-12])

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    answer(view, "Adopt XM0000000021")
    answer(view, "remove as duplicates")

    view
    |> form("#{@dialog} form[data-role='merge-choice-form']")
    |> render_change(%{merge: %{isin_changed_on: "2025-09-15"}})

    # The merge runs in the background (the closing act, EH-2).
    click(view, "merge-confirm")
    render_async(view)

    refute Catalog.get_security(source.id)
    survivor = Catalog.get_security(target.id)
    assert survivor.isin == "XM0000000021"
    assert booked(target) == ~w(10 3 2)

    assert [%{former_isin: "XM0000000013", changed_on: ~D[2025-09-15]}] =
             Catalog.list_identifier_aliases(survivor)

    record = Lifecycle.merge_of(:security, source.id)
    assert record.target_id == target.id

    assert %{"collapse_key_equal" => true, "identity_choice" => "adopt_source_isin"} =
             record.manifest["choices"]

    refute has_element?(view, @dialog)
    assert has_element?(view, "#securities-action-result bdi", @fund)

    assert text(view, "#securities-action-result") =~
             ": 1 booking moved, 1 duplicate removed. ISIN now XM0000000021."

    path = "/securities/#{target.id}"
    assert_patch(view, path)

    for {page, locale, former, merged} <- [
          {view, "en", "former ISIN XM0000000013 (until 2025-09-15)",
           "merged on #{Format.date(ctx.today, "en")} from “#{@fund}” (then XM0000000021)"},
          {open(ctx.conn, "#{path}?locale=de"), "de",
           "frühere ISIN XM0000000013 (bis 15.09.2025)",
           "zusammengeführt am #{Format.date(ctx.today, "de")} aus „#{@fund}“ (damals XM0000000021)"}
        ] do
      basis = node!(page, "[data-role='overview-basis']")
      assert text(basis) =~ former
      assert text(basis) =~ merged
      assert [{"span", attributes, _clauses}] = Floki.children(basis)
      assert {"class", "summary-basis__text"} in attributes

      link = "a[data-role='overview-merge-link']"
      assert text(basis, link) == Format.date(ctx.today, locale)
      assert attribute(basis, link, "href") == "/portfolios?merge=#{record.id}#merge-records"
    end

    accounts = open(ctx.conn, "/portfolios?locale=de&merge=#{record.id}")
    entry = text(accounts, "[data-role='merge-records']")
    assert entry =~ "Änderung vom 15.09.2025"
    refute entry =~ "2025-09-15"
  end

  # User story:
  # As the operator who opened the menu on the security that carries the
  # research log,
  # I want the preview to refuse, say why in words, and offer the merge the
  # other way when that one passes,
  # so that I never lose a research entry and still reach the repair
  # (ADR-0044, ADR-0050 §9's reverse direction).
  #
  # Acceptance criteria:
  # - A problem note names the reason, and there is no confirm; the remedy
  #   names the other way by the sides' roles, never by a stored ISIN or
  #   name (H11; the pair cards above name both).
  # - "Merge the other way" swaps the pair and shows its preview.
  test "a refusal names its reason, and offers the merge the other way when it is real", ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, source, "3", "105.00", ~D[2025-02-12])
    note!(source)

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    refusal = said(view, "merge-refused")
    assert refusal =~ "Merging is not possible: the source has 1 research entry"
    assert refusal =~ "Remedy: merge the other way — the target into this security."
    refute refusal =~ "XM0000000021"
    refute has_element?(view, @confirm)

    click(view, "merge-other-way")

    refute has_element?(view, "#{@dialog} [data-role='merge-refused']")
    assert has_element?(view, @confirm)

    assert said(view, "merge-pair") =~
             ~r/Source · deleted.*XM0000000013.*Target · stays.*XM0000000021/
  end

  # User story:
  # As the operator whose duplicate is read by a policy rule while the other
  # security carries research entries,
  # I want the preview to say that neither direction is possible, naming
  # both reasons and the rule, and to offer no way it cannot keep,
  # so that I know both securities stay as they are (board 03, "keine
  # Richtung möglich").
  test "no direction possible: both reasons, the rule named, no remedy invented", ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, source, "3", "105.00", ~D[2025-02-12])
    policy_rule!(ctx, "Single name cap", cap(source))
    note!(target)

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    refusal = said(view, "merge-refused")

    for part <- [
          "Merging is not possible: the source is read by policy rules:",
          "Single name cap",
          "The other way is refused too: the target has 1 research entry",
          "No direction is possible; both securities stay unchanged."
        ],
        do: assert(refusal =~ part)

    refute has_element?(view, "#{@dialog} [data-role='merge-other-way']")
  end

  # User story (closing act, CR-2):
  # As the operator whose duplicate carries an ISIN that fails its check
  # digit, or a WKN the catalog no longer accepts on a change,
  # I want the preview to refuse the ISIN by name with the way out, and to
  # show a WKN it will not adopt,
  # so that the merge I confirm is never refused by the catalog afterwards.
  #
  # Acceptance criteria:
  # - The refusal names the source's ISIN on a data line of its own (H11),
  #   offers "Check again", and no confirm.
  # - Once the ISIN is cleared and the WKN kept, "Check again" shows the
  #   preview, whose master data list the WKN as not adopted, with the WKN's
  #   rule.
  test "an ISIN failing its check digit is refused by name; a WKN out of shape is not adopted",
       ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, source, "2", "10.00", ~D[2025-01-10])
    overwrite!(source, isin: "XM0000004560", wkn: "A1B2C")

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)

    lead = text(view, "#{@dialog} .merge-refusal__lead")

    assert lead =~
             "the source's ISIN fails its check digit, and the merge would write it onto the target."

    # H11: a value stands as data on its own line, never in a sentence.
    for stored <- ["XM0000004560", "A1B2C", source.name],
        do: refute(sentences(view) =~ stored)

    assert text(view, "#{@dialog} .merge-refusal__position") == "ISIN of the source: XM0000004560"
    refute has_element?(view, @confirm)

    overwrite!(source, isin: nil)
    click(view, "merge-recheck")

    assert said(view, "merge-master-data") =~
             "WKN A1B2C — — not adopted: a WKN is six letters or digits."
  end

  # User story:
  # As the operator whose securities changed while I read the preview,
  # I want the confirm to refuse and show me the new plan, with my choices
  # cleared and the dialog scrolled back to the note at its head (the
  # closing act, DC-2), and to apply what I then answer to that plan,
  # so that nothing I did not read is ever written (ADR-0050 §10).
  #
  # Acceptance criteria:
  # - Nothing is merged; the note says what changed, the cards and the sum
  #   read the new state, no choice is marked and the confirm waits.
  # - "Keep XM…13" and "keep both", chosen on their cards and confirmed: the
  #   target keeps its ISIN and holds the equal booking twice, the source's
  #   ISIN is a former one, the record names the choices.
  test "a changed plan clears the choices, and the fresh one is merged as answered then", ctx do
    %{source: source, target: target} = ctx
    bought!(ctx, target, "10", "100.00", ~D[2025-01-10])
    bought!(ctx, source, "3", "105.00", ~D[2025-02-12])
    for security <- [target, source], do: bought!(ctx, security, "2", "120.00", ~D[2025-07-01])

    view = open(ctx.conn, "/securities")
    to_preview(view, source, target)
    for words <- ["Adopt XM0000000021", "remove as duplicates"], do: answer(view, words)

    bought!(ctx, target, "1", "101.00", ~D[2025-08-01])
    click(view, "merge-confirm")
    render_async(view)

    assert Catalog.get_security(source.id)

    assert said(view, "merge-stale") ==
             "Attention The securities changed while the preview was open. Nothing was merged; the preview now shows the new state. " <>
               "Changed since opening: bookings of the target 2 → 3"

    assert said(view, "merge-identity") ==
             "Source 5 shares + + Target 13 shares = = Holdings afterwards 18 shares 16 shares if the equal booking is removed (-2)"

    refute has_element?(view, "#{@dialog} input[type='radio'][checked]")
    assert has_element?(view, "#{@confirm}[disabled]")
    assert_push_event(view, "modal:scroll-top", %{id: "security-merge-dialog"})

    for words <- ["Keep XM0000000013", "keep both"], do: answer(view, words)
    click(view, "merge-confirm")
    render_async(view)

    refute Catalog.get_security(source.id)
    survivor = Catalog.get_security(target.id)
    assert survivor.isin == "XM0000000013"
    assert [%{former_isin: "XM0000000021"}] = Catalog.list_identifier_aliases(survivor)
    assert booked(target) == ~w(10 3 2 2 1)

    assert %{"collapse_key_equal" => false, "identity_choice" => "keep_target_isin"} =
             Lifecycle.merge_of(:security, source.id).manifest["choices"]
  end

  # User story:
  # As the operator trying to delete a duplicate that carries bookings,
  # I want "Cannot delete" to offer "Merge into…" beside "Retire instead",
  # so that I find the repair where the bookings stop me (board 03, second
  # entry); not where a rule reads the security, since the merge would be
  # refused as well.
  test "Cannot delete offers Merge into… for bookings, not for a rule", ctx do
    bought!(ctx, ctx.source, "3", "105.00", ~D[2025-02-12])
    ruled = security!("Kestrel Industrial Group NV", isin: "XM0000000047")
    policy_rule!(ctx, "Kestrel cap", cap(ruled))

    view = open(ctx.conn, "/securities")
    delete_row(view, ctx.source)

    blocked = "#delete-blocked-dialog"
    offer = "#{blocked} [data-role='delete-blocked-merge']"

    # Since #918 (pick H8.2 = A) the sentence names the events a merge
    # carries too, and what retiring keeps.
    assert has_element?(
             view,
             blocked,
             "If it is a duplicate, “Merge into…” moves its bookings, quotes and events into the other security."
           )

    view |> element(offer) |> render_click()
    refute has_element?(view, blocked)
    assert has_element?(view, @dialog, "Step 1 of 2 · Target")

    click(view, "merge-dismiss")
    delete_row(view, ruled)
    assert has_element?(view, blocked)
    refute has_element?(view, offer)
  end

  # User story (with Sprint 19 PR γ U3, issue 1061; board 05, the merge
  # dialogs' "Heute / Nachher"):
  # As a German-speaking operator merging two securities,
  # I want both steps in German, the two sides named as the merge's, and
  # every date in them — when each side was created, the equal bookings, the
  # colliding quotes — as DD.MM.YYYY,
  # so that the dialog does not mix "angelegt 2026-10-03" with the German
  # date of its own basis line.
  #
  # Acceptance criteria:
  # - The menu, the title, both steps, the ISIN choice and the confirm read
  #   German; a retired twin is out as "stillgelegt" (the closing act,
  #   UAT-6), not the policy rule's "beendet".
  # - The sum's sides are "Quelle" and "Ziel", not the allocation's "Soll"
  #   that a bare "Target" translates to elsewhere.
  # - Both sides' cards read "angelegt <DD.MM.YYYY>"; the equal bookings'
  #   table and their two-line phone form read "01.07.2025", the quote
  #   collisions "31.12.2025"; nothing in the preview prints an ISO date.
  # - The line that no external flow moves follows the FIFO line.
  test "the dialog speaks German in both steps", ctx do
    %{source: source, target: target} = ctx

    for {security, close} <- [{target, "71.40"}, {source, "71.55"}] do
      bought!(ctx, security, "2", "120.00", ~D[2025-07-01])
      put_quote!(security, ~D[2025-12-31], close)
    end

    retired = security!("#{@fund} (old)", isin: "XM0000000039")
    {:ok, _} = Catalog.update_security(@owner, retired, %{is_retired: true})

    view = open(ctx.conn, "/securities?locale=de")
    open_menu(view, source)
    entry = "#row-menu-#{source.id} [data-role='menu-merge']"
    assert text(view, entry) == "Zusammenführen in…"
    view |> element(entry) |> render_click()

    assert text(view, "#{@dialog} h2") == "#{@fund} zusammenführen Schritt 1 von 2 · Ziel"
    search(view, "Meridian")

    candidate = text(view, "#{@dialog} [data-role='merge-target'][data-id='#{retired.id}']")
    assert candidate =~ "stillgelegt"
    refute candidate =~ "beendet"

    click(view, "merge-continue")
    preview = text(view, @dialog)
    assert preview =~ "Schritt 2 von 2 · Vorschau"
    assert preview =~ ~r/ISIN danach .*XM0000000013 behalten/
    refute preview =~ ~r/\b\d{4}-\d{2}-\d{2}\b/

    assert texts(view, "[data-role='merge-identity'] i") == [
             "Quelle",
             "+ Ziel",
             "= Bestand danach"
           ]

    assert said(view, "merge-confirm") == "In #{@fund} zusammenführen"

    created = Format.date(ctx.today, "de")
    assert length(Regex.scan(~r/angelegt #{created}/, said(view, "merge-pair"))) == 2
    assert text(view, "[data-role='merge-pairs'] .merge-wide table") =~ "01.07.2025 Kauf"

    assert text(view, "[data-role='merge-pairs'] .merge-lines.merge-narrow li") =~
             "01.07.2025 · Kauf"

    assert said(view, "merge-quote-collisions") =~ "31.12.2025"

    assert has_element?(
             view,
             "#{@dialog} [data-role='merge-fifo'] + p[data-role='merge-flows-none']",
             "Externe Zu- und Abflüsse: Keiner entfällt oder wandert; die Rendite liest dieselben Flüsse."
           )
  end

  # User story (Sprint 28 closing act, board 08's finding on QA1):
  # As the operator reading a merge preview in its dialog,
  # I want a master-data row's reason to wrap under its value,
  # so that „übernommen: …“ reads whole instead of scrolling the table
  # sideways out of the dialog.
  #
  # Acceptance criteria:
  # - The reason under a value wraps (white-space normal) and breaks a long
  #   word where it must, whatever the data table's cells do.
  test "a master-data row's reason wraps under its value" do
    css = File.read!("priv/static/app.css")

    [_, body] =
      Regex.run(~r/(?:^|\n)\.merge-table td small \{([^}]*)\}/, css) ||
        flunk("no rule for .merge-table td small")

    assert body =~ ~r/white-space:\s*normal;/
    assert body =~ ~r/overflow-wrap:\s*anywhere;/
  end

  # -- helpers ----------------------------------------------------------------

  # What stands in the dialog's one part of `role`.
  defp said(view, role), do: text(view, "#{@dialog} [data-role='#{role}']")

  # The refusal's sentences, without the data lines under them (H11).
  defp sentences(view) do
    refusal = view |> element("#{@dialog} [data-role='merge-refused']") |> render() |> document()
    sentences = refusal |> Floki.filter_out(".merge-refusal__position") |> text()
    assert sentences =~ "Merging is not possible:"
    sentences
  end

  defp click(view, role),
    do: view |> element("#{@dialog} [data-role='#{role}']") |> render_click()

  defp open_menu(view, security) do
    view
    |> element(
      ~s(#securities-table button[phx-click="open_row_menu"][phx-value-id="#{security.id}"])
    )
    |> render_click()
  end

  defp delete_row(view, security) do
    open_menu(view, security)

    view
    |> element(~s(#row-menu-#{security.id} button[phx-value-action="delete"]))
    |> render_click()
  end

  defp search(view, query) do
    view
    |> element("#{@dialog} form[data-role='merge-search']")
    |> render_change(%{merge: %{q: query}})
  end

  defp open_target_search(view, source) do
    open_menu(view, source)
    view |> element("#row-menu-#{source.id} [data-role='menu-merge']") |> render_click()
  end

  # The ids of the securities step 1 lists, in the list's order.
  defp merge_targets(view) do
    view
    |> document()
    |> Floki.find("#{@dialog} [data-role='merge-target']")
    |> Floki.attribute("data-id")
  end

  defp pick(view, target) do
    view
    |> element("#{@dialog} form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})
  end

  defp to_preview(view, source, target) do
    open_target_search(view, source)
    search(view, target.name)
    pick(view, target)
    click(view, "merge-continue")
  end

  defp answer(view, words), do: MergeFlows.answer(view, @dialog, words)

  # The quantities of a security's bookings, the oldest first.
  defp booked(security) do
    security.id
    |> Ledger.list_transactions_for_security()
    |> Enum.sort_by(& &1.date, Date)
    |> Enum.map(&digits(&1.quantity))
  end

  defp api_path(source, target),
    do: "/api/v1/securities/#{source.id}/merge_preview?target_id=#{target.id}"

  defp security!(name, opts), do: create_security!([name: name, ticker: nil] ++ opts)

  defp bought!(world, security, quantity, price, date),
    do: buy!(world, security, quantity: quantity, price: price, date: date)

  defp note!(security) do
    {:ok, note} =
      Knowledge.append_note(@owner, %{
        security_id: security.id,
        author: "operator",
        kind: "evidence",
        body: "a synthetic finding that must never vanish",
        source_quality: "primary",
        as_of: ~D[2026-01-15]
      })

    note
  end

  defp cap(security) do
    %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "12",
      severity: "hard"
    }
  end
end
