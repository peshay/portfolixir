defmodule PortfolixirWeb.PortfolioAccounts.MergePreviewTest do
  # What step 2 of an account merge says about the answer the context gives
  # for a pair (ADR-0050 §7, §8, §10): the refusal, the positions, what
  # removing the equal bookings changes elsewhere, and the external flows.
  # The dialog around it is walked in accounts_merge_live_test.exs. Every
  # name, amount and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.MergeWorlds,
    only: [
      cash_example!: 2,
      import_dividend!: 4,
      import_trade!: 5,
      legacy_guard: 1,
      stated_balance!: 3
    ]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 1,
      book!: 3,
      bucket!: 1,
      cash!: 2,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      depot!: 3,
      security_transfer!: 6,
      split!: 3
    ]

  import PortfolixirWeb.PageHelpers, only: [texts: 2, texts: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.PortfolioAccounts.MergePreview
  alias PortfolixirWeb.PrivacyMode

  @owner Actor.owner_ui()

  setup do
    base_world(cash_name: "Savings", depot_name: "Depot 1")
  end

  # User story:
  # As the operator whose merge is refused,
  # I want the step to say why, to name each set balance, booking or position
  # it means by its account, day and number, and to give the way out,
  # so that I correct that row and no other, in the language I read.
  #
  # Acceptance criteria:
  # - Every reason the preview refuses a cash account or a depot for reads its
  #   own sentence and remedy, in English and in German; a day reads as the
  #   page's language writes it.
  # - A set balance the amount column cannot hold names itself and the trades
  #   without an amount it would take in, not one booked after it or on the
  #   target; one that is too large names no trade.
  # - A position whose buckets differ names both sides' buckets.
  test "a refusal says its reason, the rows it means and the remedy", ctx do
    %{portfolio: portfolio, cash: savings, depot: depot} = ctx
    account = &cash!(portfolio, &1)

    credit = add_depot(portfolio, cash_name: "Credit", liquidity_role: "credit_line").cash
    filed = account.("Filed")
    :ok = Buckets.set_cash_account_buckets(@owner, filed, [bucket!("Core").id])
    elsewhere = base_world(name: "Second", cash_name: "Elsewhere", depot_name: "Depot 9")
    closed = account.("Closed")
    {:ok, _} = Portfolios.delete_cash_account(@owner, closed)

    old = account.("Old savings")
    fund = create_security!(name: "Fraction Fund", ticker: "SFF")
    [third, ninth] = for units <- ~w(0.333333333333 0.111111111111), do: {units, "3.333333"}
    fine = account.("Savings 2")
    buy = import_trade!("buy", {depot, old}, fund, third, ~D[2025-01-10])
    sell = import_trade!("sell", {depot, old}, fund, ninth, ~D[2025-01-20])
    _after_it = import_trade!("buy", {depot, old}, fund, third, ~D[2025-03-10])
    _on_the_target = import_trade!("buy", {depot, fine}, fund, third, ~D[2025-01-15])
    unstorable = stated_balance!(fine, "100.00", ~D[2025-02-01])

    rich = account.("Rich")
    deposit!(%{ctx | cash: rich}, "99999999999999.00", ~D[2025-01-02])
    large = account.("Savings 3")
    too_large = stated_balance!(large, "100.00", ~D[2025-02-01])

    imported = account.("Imported")
    hashed = stated_balance!(imported, "300.00", ~D[2025-06-30])

    heron = create_security!(name: "Heron", ticker: "HRN")
    meridian = create_security!(name: "Meridian", ticker: "MRD")
    split_view = depot!(portfolio, savings, "Depot 2")
    speculative = bucket!("Speculative")

    for security <- [heron, meridian], held <- [split_view, depot] do
      import_trade!("buy", {held, savings}, security, {"1", "10.00"}, ~D[2025-01-05])
    end

    for security <- [heron, meridian] do
      :ok = Buckets.set_position_override(@owner, split_view, security, [speculative.id])
    end

    filed_depot = depot!(portfolio, savings, "Depot 3")
    :ok = Buckets.set_depot_default_buckets(@owner, filed_depot, [speculative.id])
    closed_depot = depot!(portfolio, savings, "Depot 4")
    {:ok, _} = Portfolios.delete_securities_account(@owner, closed_depot)

    align_en = "Remedy: align the two, or go back and choose another target, then check again."

    align_de =
      "Abhilfe: die beiden angleichen oder zurückgehen und ein anderes Ziel wählen, dann erneut prüfen."

    gone_en = [
      "Merging is not possible: the target no longer exists.",
      "Remedy: go back and choose another target."
    ]

    gone_de = [
      "Zusammenführen nicht möglich: Das Ziel gibt es nicht mehr.",
      "Abhilfe: zurückgehen und ein anderes Ziel wählen."
    ]

    records_en = [
      "Merging is not possible: the two belong to different portfolio records.",
      align_en
    ]

    records_de = [
      "Zusammenführen nicht möglich: Die beiden gehören zu verschiedenen Portfoliodatensätzen.",
      align_de
    ]

    buckets_en = [
      "Merging is not possible: the two sit in different buckets, so the views would change retroactively.",
      align_en
    ]

    buckets_de = [
      "Zusammenführen nicht möglich: Die beiden liegen in verschiedenen Buckets, die Ansichten würden sich rückwirkend ändern.",
      align_de
    ]

    assert_said([
      {"an account into itself", answered("cash", savings, savings),
       ["Merging is not possible: an account cannot be merged into itself.", align_en],
       [
         "Zusammenführen nicht möglich: Ein Konto kann nicht in sich selbst zusammengeführt werden.",
         align_de
       ]},
      {"an account that is gone", answered("cash", old, closed), gone_en, gone_de},
      {"an account of another portfolio", answered("cash", elsewhere.cash, savings), records_en,
       records_de},
      {"an account in another currency",
       answered("cash", cash!(portfolio, "Dollars", "USD"), savings),
       [
         "Merging is not possible: the accounts hold different currencies, and a merge never converts an amount.",
         align_en
       ],
       [
         "Zusammenführen nicht möglich: Die Konten führen verschiedene Währungen, und beim Zusammenführen wird nie ein Betrag umgerechnet.",
         align_de
       ]},
      {"an account of another liquidity role", answered("cash", credit, savings),
       ["Merging is not possible: the accounts have different liquidity roles.", align_en],
       [
         "Zusammenführen nicht möglich: Die Konten haben verschiedene Liquiditätsrollen.",
         align_de
       ]},
      {"an account in another bucket", answered("cash", filed, savings), buckets_en, buckets_de},
      {"a set balance with too many decimal places", answered("cash", old, fine),
       [
         "Merging is not possible: a set balance would need more decimal places than an amount can hold, because a trade was booked without its amount.",
         "Set balance of Savings 2 on 2025-02-01 · no. #{unstorable.id}",
         "Buy without an amount in Old savings on 2025-01-10 · no. #{buy.id}",
         "Sell without an amount in Old savings on 2025-01-20 · no. #{sell.id}",
         "Remedy: record that booking's amount in the Transactions tab, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Ein gesetzter Saldo bräuchte mehr Nachkommastellen, als ein Betrag halten kann, weil ein Kauf oder Verkauf ohne Betrag gebucht wurde.",
         "Gesetzter Saldo von Savings 2 am 01.02.2025 · Nr. #{unstorable.id}",
         "Kauf ohne Betrag in Old savings am 10.01.2025 · Nr. #{buy.id}",
         "Verkauf ohne Betrag in Old savings am 20.01.2025 · Nr. #{sell.id}",
         "Abhilfe: den Betrag dieser Buchung im Tab Transaktionen erfassen, dann erneut prüfen."
       ]},
      {"a set balance that would be too large", answered("cash", rich, large),
       [
         "Merging is not possible: a set balance would be larger than an amount can hold (at most 14 digits before the decimal point), because the two accounts' balances add up.",
         "Set balance of Savings 3 on 2025-02-01 · no. #{too_large.id}",
         "Remedy: correct the set balance or the booking that is too large, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Ein gesetzter Saldo wäre größer, als ein Betrag sein kann (höchstens 14 Stellen vor dem Komma), weil sich die Salden beider Konten addieren.",
         "Gesetzter Saldo von Savings 3 am 01.02.2025 · Nr. #{too_large.id}",
         "Abhilfe: den zu großen gesetzten Saldo oder die zu große Buchung korrigieren, dann erneut prüfen."
       ]},
      {"a set balance with an import hash",
       %{kind: "cash", source: imported, target: savings, refused: [legacy_guard(hashed)]},
       [
         "Merging is not possible: a set balance still carries an import hash from before the import-hash check and cannot be adjusted.",
         "Set balance of Imported on 2025-06-30 · no. #{hashed.id}",
         "Remedy: change that booking's kind back to the one it was imported as, or delete it, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Ein gesetzter Saldo trägt noch einen Import-Hash aus der Zeit vor der Import-Hash-Prüfung und kann nicht angepasst werden.",
         "Gesetzter Saldo von Imported am 30.06.2025 · Nr. #{hashed.id}",
         "Abhilfe: die Art dieser Buchung auf die zurücksetzen, mit der sie importiert wurde, oder sie löschen, dann erneut prüfen."
       ]},
      {"a depot into itself", answered("depot", depot, depot),
       ["Merging is not possible: a depot cannot be merged into itself.", align_en],
       [
         "Zusammenführen nicht möglich: Ein Depot kann nicht in sich selbst zusammengeführt werden.",
         align_de
       ]},
      {"a depot that is gone", answered("depot", depot, closed_depot), gone_en, gone_de},
      {"a depot of another portfolio", answered("depot", elsewhere.depot, depot), records_en,
       records_de},
      {"a depot in another bucket", answered("depot", filed_depot, depot), buckets_en,
       buckets_de},
      {"positions in other buckets", answered("depot", split_view, depot),
       [
         "Merging is not possible: for 2 positions the buckets differ, so the views would change retroactively.",
         "Heron — Depot 2: #{speculative.name} · Depot 1: no buckets",
         "Meridian — Depot 2: #{speculative.name} · Depot 1: no buckets",
         "Remedy: give the position the same buckets in both depots, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Bei 2 Positionen unterscheiden sich die Buckets, die Ansichten würden sich rückwirkend ändern.",
         "Heron — Depot 2: #{speculative.name} · Depot 1: keine Buckets",
         "Meridian — Depot 2: #{speculative.name} · Depot 1: keine Buckets",
         "Abhilfe: die Buckets der Position in beiden Depots angleichen, dann erneut prüfen."
       ]}
    ])
  end

  # User story (ADR-0050 §16 invariant 9; board 13's line):
  # As the operator deciding whether equal bookings are duplicates,
  # I want the option that removes them to say what else it changes: another
  # account's balance, a position, a set balance that takes the amount in,
  # so that I see what I move outside the two accounts before I choose.
  #
  # Acceptance criteria:
  # - Two transfers of each of two accounts to third accounts, and a buy of
  #   each: the third accounts' balances, the position's change, and the
  #   third account whose set balance absorbs its transfer.
  # - The source's own set balance is named by the source's name.
  # - Two depots' equal bookings on one cash account: that account's balance
  #   and its set balance.
  test "removing the equal bookings names what it changes elsewhere", ctx do
    %{portfolio: portfolio, cash: savings, depot: depot} = ctx
    old = cash!(portfolio, "Old savings")
    side = cash!(portfolio, "Side account")
    fund_cash = cash!(portfolio, "Fund cash")
    heron = create_security!(name: "Heron", ticker: "HRN")

    for from <- [old, savings] do
      deposit!(%{ctx | cash: from}, "1000.00", ~D[2025-01-02])
      cash_transfer!(ctx, from, side, "50.00", ~D[2025-03-01])
      cash_transfer!(ctx, from, fund_cash, "30.00", ~D[2025-03-02])
      import_trade!("buy", {depot, from}, heron, {"5", "88.00"}, ~D[2025-03-03])
    end

    stated_balance!(side, "100.00", ~D[2025-04-01])

    first = cash!(portfolio, "First")
    second = cash!(portfolio, "Second")
    cash_example!(first, second)

    broker = cash!(portfolio, "Broker cash")
    settled = cash!(portfolio, "Settled cash")

    {depot_2, depot_3} =
      {depot!(portfolio, broker, "Depot 2"), depot!(portfolio, broker, "Depot 3")}

    for held <- [depot_2, depot_3] do
      import_trade!("buy", {held, settled}, heron, {"5", "88.00"}, ~D[2025-07-01])
      import_dividend!({held, broker}, heron, "50.00", ~D[2025-07-02])
    end

    stated_balance!(settled, "1000.00", ~D[2025-08-01])

    elsewhere = fn locale ->
      for {name, asked} <- [
            {"third accounts and a position", answered("cash", old, savings)},
            {"the source's own set balance", answered("cash", first, second)},
            {"two depots on one cash account", answered("depot", depot_2, depot_3)}
          ],
          into: %{},
          do: {name, texts(step(asked, locale), ".merge-option__extra")}
    end

    assert elsewhere.("en") == %{
             "third accounts and a position" => [
               "Also changes: Side account 100.00 → 100.00 · Fund cash 60.00 → 30.00 · " <>
                 "Heron in Depot 1 −5 shares · a set balance of Side account on 2025-04-01 absorbs 50.00"
             ],
             "the source's own set balance" => [
               "Also changes: a set balance of First on 2025-04-30 absorbs 12.40"
             ],
             "two depots on one cash account" => [
               "Also changes: Broker cash 100.00 → 50.00 · Settled cash 1,000.00 → 1,000.00 · " <>
                 "a set balance of Settled cash on 2025-08-01 absorbs −440.00"
             ]
           }

    assert elsewhere.("de") == %{
             "third accounts and a position" => [
               "Ändert auch: Side account 100,00 → 100,00 · Fund cash 60,00 → 30,00 · " <>
                 "Heron in Depot 1 −5 Stück · ein gesetzter Saldo von Side account am 01.04.2025 nimmt 50,00 auf"
             ],
             "the source's own set balance" => [
               "Ändert auch: ein gesetzter Saldo von First am 30.04.2025 nimmt 12,40 auf"
             ],
             "two depots on one cash account" => [
               "Ändert auch: Broker cash 100,00 → 50,00 · Settled cash 1.000,00 → 1.000,00 · " <>
                 "ein gesetzter Saldo von Settled cash am 01.08.2025 nimmt −440,00 auf"
             ]
           }
  end

  # User story (ADR-0050 §7):
  # As the operator merging two depots at one broker,
  # I want each position the merge touches, one in a third depot included,
  # with its quantity, average cost and realized result before and after, and
  # the rounding a split leaves,
  # so that I do not read a figure the merge restates as a gain or a mistake.
  #
  # Acceptance criteria:
  # - A 1:3 split of one share in each depot leaves 0.666667 combined and
  #   0.666666 rounded apart; the line says so.
  # - Depot 2 sold 10 it never bought, Depot 1 bought them: the sale's result
  #   is a dash before and 100.00 after, and a line says what the dash means.
  # - Depot 2 sent 2 shares to Depot 5: that position's average moves from
  #   105.00 to 102.67, and a line says why it is listed.
  # - The narrow lines carry the table's figures; German writes them its way.
  # - Two depots with neither carry none of the three lines.
  test "a depot merge lists each position with what the merge restates", ctx do
    %{portfolio: portfolio, cash: cash, depot: target} = ctx
    source = depot!(portfolio, cash!(portfolio, "Broker cash"), "Depot 2")
    third = depot!(portfolio, cash, "Depot 5")
    [heron, kestrel, meridian] = for name <- ~w(Heron Kestrel Meridian), do: security!(name)

    trade = fn type, depot, security, amounts, date ->
      import_trade!(type, {depot, cash}, security, amounts, date)
    end

    trade.("buy", target, heron, {"1", "10.00"}, ~D[2025-01-10])
    trade.("buy", source, heron, {"1", "10.00"}, ~D[2025-01-12])
    split!(heron, ~D[2025-03-01], {1, 3})

    trade.("buy", target, kestrel, {"10", "60.00"}, ~D[2025-01-10])
    trade.("sell", source, kestrel, {"10", "70.00"}, ~D[2025-01-15])

    trade.("buy", third, meridian, {"10", "100.00"}, ~D[2025-01-05])
    trade.("buy", target, meridian, {"7", "110.00"}, ~D[2025-01-06])
    trade.("buy", source, meridian, {"3", "130.00"}, ~D[2025-01-07])
    security_transfer!(ctx, source, third, meridian, "2", ~D[2025-02-01])

    asked = answered("depot", source, target)
    english = step(asked, "en")

    assert cells(english, "table.merge-positions") == [
             [
               "Heron",
               "0.333333 + 0.333333 → 0.666667",
               "30.00 · 30.00 → 30.00",
               "0.00 · 0.00 → 0.00"
             ],
             ["Kestrel", "−10 + 10 → 0", "0.00 · 60.00 → 0.00", "— · 0.00 → 100.00"],
             ["Meridian", "1 + 7 → 8", "130.00 · 110.00 → 116.00", "0.00 · 0.00 → 0.00"],
             ["Meridian in Depot 5", "12 → 12", "105.00 → 102.67", "0.00 → 0.00"]
           ]

    assert narrow(english) == [
             "Heron 0.333333 + 0.333333 → 0.666667 Avg. cost: 30.00 · 30.00 → 30.00 Realized (moving avg.): 0.00 · 0.00 → 0.00",
             "Kestrel −10 + 10 → 0 Avg. cost: 0.00 · 60.00 → 0.00 Realized (moving avg.): — · 0.00 → 100.00",
             "Meridian 1 + 7 → 8 Avg. cost: 130.00 · 110.00 → 116.00 Realized (moving avg.): 0.00 · 0.00 → 0.00",
             "Meridian in Depot 5 12 → 12 Avg. cost: 105.00 → 102.67 Realized (moving avg.): 0.00 → 0.00"
           ]

    assert explained(english) == [
             "A dash under “Realized (moving avg.)”: the depot has no booking of the security, or a price or cost is not derivable, as for a sale of more shares than the depot then held.",
             "A row “in” another depot is a position the merge restates there: a transfer between Depot 2 and that depot then carries the cost of the merged position. Before above, after below.",
             "Rounding at a split: Heron on 2025-03-01 (1:3) — combined 0.666667, rounded apart 0.666666 (+0.000001). Expected, not a refusal."
           ]

    german = step(asked, "de")

    assert List.last(cells(german, "table.merge-positions")) ==
             ["Meridian in Depot 5", "12 → 12", "105,00 → 102,67", "0,00 → 0,00"]

    assert explained(german) == [
             "Ein Strich unter „Realisiert (gleit. Ø)“: Das Depot hat keine Buchung des Wertpapiers, oder ein Kurs oder Einstand ist nicht ableitbar, etwa bei einem Verkauf von mehr Anteilen, als das Depot zu dem Zeitpunkt hielt.",
             "Eine Zeile „in“ einem anderen Depot ist eine Position, die die Zusammenführung dort neu bewertet: Ein Übertrag zwischen Depot 2 und diesem Depot trägt dann die Kosten der zusammengeführten Position. Oben vorher, unten danach.",
             "Rundung beim Split: Heron am 01.03.2025 (1:3) — zusammen 0,666667, getrennt gerundet 0,666666 (+0,000001). Erwartet, keine Ablehnung."
           ]

    {plain_source, plain_target} =
      {depot!(portfolio, cash, "Depot 6"), depot!(portfolio, cash, "Depot 7")}

    osprey = security!("Osprey")
    trade.("buy", plain_source, osprey, {"4", "20.00"}, ~D[2025-01-10])
    trade.("buy", plain_target, osprey, {"6", "30.00"}, ~D[2025-01-10])
    assert explained(step(answered("depot", plain_source, plain_target), "en")) == []
  end

  # User story (Sprint 23 V2, #957; board ux-design-2026-11-02-sprint23/01):
  # As the operator choosing whether equal bookings are duplicates,
  # I want each flow of my return the removal touches to say where it is and
  # what its amount is valued at,
  # so that I do not take a day's price for a booked one.
  #
  # Acceptance criteria:
  # - An interest payment a set balance takes in reads "absorbed by the set
  #   balance", in that account, at the booked value.
  # - A delivery booked without a price reads "at the day's price", and its
  #   amount a dash: the preview states no figure for it.
  test "a flow names its place and what its amount is valued at", ctx do
    %{portfolio: portfolio, cash: cash, depot: target} = ctx
    first = cash!(portfolio, "First")
    second = cash!(portfolio, "Second")
    cash_example!(first, second)
    source = depot!(portfolio, cash, "Depot 2")
    heron = security!("Heron")

    for depot <- [source, target],
        do: delivery!(%{ctx | depot: depot}, "inbound_delivery", heron, "10", ~D[2025-03-03])

    flows = fn locale ->
      Enum.flat_map(
        [answered("cash", first, second), answered("depot", source, target)],
        &cells(step(&1, locale), "table.merge-flows-table")
      )
    end

    assert flows.("en") == [
             ["2025-04-30", "absorbed by the set balance", "Interest First", "—"] ++
               ["12.40 EUR at the booked value"],
             ["2025-03-03", "removed", "Inbound delivery · Heron Depot 2", "−10"] ++
               ["— at the day's price"]
           ]

    assert flows.("de") == [
             ["30.04.2025", "vom gesetzten Saldo aufgenommen", "Zinsen First", "—"] ++
               ["12,40 EUR zum gebuchten Wert"],
             ["03.03.2025", "entfällt", "Einlieferung · Heron Depot 2", "−10"] ++
               ["— zum Tageskurs"]
           ]
  end

  # User story (#1506; ADR-0050 §5, amended 2027-01-01):
  # As the operator about to confirm a merge that drops transfers,
  # I want each dropped transfer that had cost something listed with its fees
  # and taxes, and their sum,
  # so that I know what the Costs tab will no longer count.
  #
  # Acceptance criteria:
  # - Each dropped transfer with a fee or a tax is a row: the day, the amount
  #   (a depot: the security and its units), the fees, the taxes, each in the
  #   currency the cost report reads it in, with every digit booked; the
  #   narrow lines carry the same figures.
  # - The line under it sums them per currency and says where they go.
  # - The count beside them says whether the dropped transfers cost anything:
  #   with none that did there is no table.
  # - German writes them its way, and the privacy mode shows no figure.
  test "the dropped transfers state the fees and taxes that leave the costs", ctx do
    %{portfolio: portfolio, cash: cash, depot: depot} = ctx
    [first, second, third] = for name <- ~w(First Second Third), do: cash!(portfolio, name)
    depot_2 = depot!(portfolio, cash, "Depot 2")
    heron = security!("Heron")
    kestrel = create_security!(name: "Kestrel", ticker: nil, currency: "USD")

    for {from, to, costs, day} <- [
          {first, second, %{fees: "1.50", taxes: "0.25"}, ~D[2025-02-01]},
          {second, first, %{fees: "0.004"}, ~D[2025-02-02]},
          {first, second, %{}, ~D[2025-02-03]},
          {third, second, %{}, ~D[2025-02-04]}
        ] do
      book!(
        ctx,
        "cash_transfer",
        Map.merge(
          %{
            cash_account_id: from.id,
            counter_cash_account_id: to.id,
            gross_amount: "1200.00",
            date: day
          },
          costs
        )
      )
    end

    for {security, costs, day} <- [
          {heron, %{fees: "4.00", taxes: "1.00"}, ~D[2025-03-01]},
          {kestrel, %{fees: "2.00"}, ~D[2025-03-02]}
        ] do
      book!(
        ctx,
        "security_transfer",
        Map.merge(
          %{
            securities_account_id: depot_2.id,
            counter_securities_account_id: depot.id,
            security_id: security.id,
            quantity: "1.5",
            currency_code: security.currency_code,
            date: day
          },
          costs
        )
      )
    end

    of_cash = answered("cash", first, second)
    of_depots = answered("depot", depot_2, depot)

    said = fn html ->
      {texts(html, "[data-role='merge-counts'] dd small"), cells(html, "table.merge-transfers"),
       texts(html, "[data-role='dropped-transfer-line']"),
       texts(html, "[data-role='dropped-transfers-sum']")}
    end

    assert said.(step(of_cash, "en")) == {
             ["— they cancel out in the balance; fees and taxes: table"],
             [
               ["2025-02-01", "1,200.00 EUR", "1.50 EUR", "0.25 EUR"],
               ["2025-02-02", "1,200.00 EUR", "0.004 EUR", "0.00 EUR"]
             ],
             [
               "2025-02-01 1,200.00 EUR fees 1.50 EUR, taxes 0.25 EUR",
               "2025-02-02 1,200.00 EUR fees 0.004 EUR, taxes 0.00 EUR"
             ],
             [
               "Together: fees 1.504 EUR, taxes 0.25 EUR. They leave the section “Costs” with the transfers; nothing is booked in their place."
             ]
           }

    assert said.(step(of_cash, "de")) == {
             ["— im Saldo heben sie sich auf; Gebühren und Steuern: Tabelle"],
             [
               ["01.02.2025", "1.200,00 EUR", "1,50 EUR", "0,25 EUR"],
               ["02.02.2025", "1.200,00 EUR", "0,004 EUR", "0,00 EUR"]
             ],
             [
               "01.02.2025 1.200,00 EUR Gebühren 1,50 EUR, Steuern 0,25 EUR",
               "02.02.2025 1.200,00 EUR Gebühren 0,004 EUR, Steuern 0,00 EUR"
             ],
             [
               "Zusammen: Gebühren 1,504 EUR, Steuern 0,25 EUR. Mit den Umbuchungen entfallen sie im Abschnitt „Kosten“; an ihrer Stelle wird nichts gebucht."
             ]
           }

    assert said.(step(of_depots, "en")) == {
             ["— fees and taxes: table"],
             [
               ["2025-03-01", "Heron", "1.5", "4.00 EUR", "1.00 EUR"],
               ["2025-03-02", "Kestrel", "1.5", "2.00 USD", "0.00 USD"]
             ],
             [
               "2025-03-01 · Heron 1.5 shares fees 4.00 EUR, taxes 1.00 EUR",
               "2025-03-02 · Kestrel 1.5 shares fees 2.00 USD, taxes 0.00 USD"
             ],
             [
               "Together: fees 4.00 EUR, taxes 1.00 EUR · fees 2.00 USD, taxes 0.00 USD. They leave the section “Costs” with the transfers; nothing is booked in their place."
             ]
           }

    assert said.(step(answered("cash", third, second), "en")) ==
             {["— they cancel out in the balance; no fees or taxes"], [], [], []}

    PrivacyMode.put(true)
    hidden = step(of_cash, "en") <> step(of_depots, "en")
    PrivacyMode.put(false)
    refute hidden =~ ~r/1\.50|0\.25|0\.004|1,200|4\.00|1\.5/
  end

  # -- helpers ----------------------------------------------------------------

  defp security!(name), do: create_security!(name: name, ticker: String.upcase(name))

  # What the dialog hands the step: the pair and the context's answer for it.
  defp answered(kind, source, target) do
    answer =
      case kind do
        "cash" -> Lifecycle.preview_cash_merge(source.id, target.id)
        "depot" -> Lifecycle.preview_depot_merge(source.id, target.id)
      end

    shown =
      case answer do
        {:ok, preview} -> %{preview: preview}
        {:error, {:refused, guards}} -> %{refused: guards}
      end

    Map.merge(shown, %{kind: kind, source: source, target: target})
  end

  defp step(asked, locale) do
    names = Map.new(Buckets.list_buckets(), &{&1.id, &1.name})

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(
        &MergePreview.step/1,
        Map.merge(asked, %{bucket_names: names, myself: "#merge-dialog"})
      )
    end)
  end

  # Each row's refusal, line by line, in both languages; every wrong row fails
  # at once, by its name.
  defp assert_said(rows) do
    wrong =
      for {name, asked, english, german} <- rows,
          {locale, expected} <- [{"en", english}, {"de", german}],
          said <- [texts(step(asked, locale), "[data-role='merge-refused'] p", sep: "")],
          said != expected,
          do: {name, said, expected}

    assert wrong == []
  end

  defp cells(html, table) do
    for row <- html |> Floki.parse_document!() |> Floki.find("#{table} tbody tr"),
        do: texts(row, "td")
  end

  defp narrow(html), do: texts(html, ".merge-lines.merge-narrow li")

  # The lines under the positions table, after its own basis.
  defp explained(html) do
    texts(html, "p.merge-basis + p.merge-basis:not([data-role])") ++
      texts(html, "[data-role='merge-rounding'] li")
  end
end
