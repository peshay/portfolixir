defmodule PortfolixirWeb.Securities.MergePreviewTest do
  # What step 2 of a security merge says about the answer the context gives
  # for a pair (ADR-0050 §8, §9, §10; board 03-security-merge): the refusal,
  # the counts, the source's settings, the master data that differ, the
  # realized gains it restates, and the result of the merge. The dialog
  # around it is walked in securities_merge_live_test.exs. Every name,
  # identifier, price and quantity is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import Portfolixir.MergeWorlds, only: [legacy_guard: 1]
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      assign!: 2,
      base_world: 1,
      book!: 3,
      bucket!: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      depot!: 3,
      policy_rule!: 3,
      put_quote!: 3,
      put_quote!: 4,
      put_targets!: 2,
      sell!: 3,
      split_row!: 4,
      tree!: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 1, texts: 2, texts: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Knowledge
  alias Portfolixir.Lifecycle
  alias Portfolixir.Predictions
  alias PortfolixirWeb.Securities.MergePreview

  @owner Actor.owner_ui()

  # This file's own: an ISIN is unique over the whole instance, and a test
  # that runs beside this one would wait for its row.
  @source_isin "XP0000000028"
  @target_isin "XP0000000010"

  # How a refusal ends: no way out at all, neither direction, or the merge
  # the other way.
  @no_way_round_en "This version has no way around it; both securities stay unchanged."
  @no_way_round_de "Diese Version kennt keinen Weg darum herum; beide Wertpapiere bleiben unverändert."
  @no_direction_en "No direction is possible; both securities stay unchanged."
  @no_direction_de "Keine Richtung ist möglich; beide Wertpapiere bleiben unverändert."
  @other_way_en "Remedy: merge the other way — the target into this security."
  @other_way_de "Abhilfe: in die andere Richtung zusammenführen — das Ziel in dieses Wertpapier."

  setup do
    base_world(name: "Main", cash_name: "Girokonto", depot_name: "Depot 1")
  end

  # User story (ADR-0050 §9, H11):
  # As the operator whose merge of two securities is refused for what the two
  # are,
  # I want the step to say why in words, and to name only a way out that
  # exists, the merge the other way among them,
  # so that I correct that one thing, or know that both stay as they are.
  #
  # Acceptance criteria:
  # - Every reason reads its own sentence and remedy, in English and in
  #   German, and the sides are source and target, "Quelle" and "Ziel".
  # - A position whose buckets differ stands on a line of its own, each side's
  #   buckets by name.
  # - Where the other way is refused too, its reasons follow with the sides
  #   swapped, and no direction is offered.
  test "a pair that cannot merge is told why, and what makes it fit", ctx do
    own = pair!("Heron")
    gone = pair!("Gone")
    {:ok, _} = Catalog.delete_security(@owner, elem(gone, 1))
    dollars = {listing!("Kestrel"), listing!("Kestrel", currency: "USD")}
    index = pair!("Index")
    {:ok, _} = Catalog.update_security(@owner, elem(index, 1), %{is_benchmark: true})
    retired = pair!("Osprey")
    {:ok, _} = Catalog.update_security(@owner, elem(retired, 1), %{is_retired: true})

    {raw, _} = basis = pair!("Raw")
    put_quote!(raw, ~D[2025-01-10], "10.00")
    {:ok, _} = Catalog.update_security(@owner, raw, %{treat_quotes_as_raw: true})

    filed = pair!("Filed")
    [speculative, core] = for name <- ~w(Speculative Core), do: bucket!(name)
    for security <- Tuple.to_list(filed), do: bought!(ctx, security, ~D[2025-01-10])
    sides = [core.id, speculative.id]
    :ok = Buckets.set_position_override(@owner, ctx.depot, elem(filed, 0), sides)
    filed_names = [core.name, speculative.name] |> Enum.sort() |> Enum.join(", ")

    assert_said([
      {"a security into itself", {elem(own, 0), elem(own, 0)},
       ["Merging is not possible: a security cannot be merged into itself."],
       [
         "Zusammenführen nicht möglich: Ein Wertpapier lässt sich nicht mit sich selbst zusammenführen."
       ]},
      {"a target deleted meanwhile", gone,
       [
         "Merging is not possible: the target no longer exists.",
         "Remedy: go back and choose another target."
       ],
       [
         "Zusammenführen nicht möglich: Das Ziel gibt es nicht mehr.",
         "Abhilfe: zurückgehen und ein anderes Ziel wählen."
       ]},
      {"two currencies", dollars,
       [
         "Merging is not possible: the securities trade in EUR and USD, and a merge never converts a booked amount.",
         "Also: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the source:Kestrel · EUR",
         "The other way is refused too: the securities trade in USD and EUR, and a merge never converts a booked amount.",
         "The other way is refused too: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the target:Kestrel · USD",
         "Remedy: go back and choose a target in the same currency.",
         @no_way_round_en
       ],
       [
         "Zusammenführen nicht möglich: Die Wertpapiere notieren in EUR und USD, und eine Zusammenführung rechnet nie einen gebuchten Betrag um.",
         "Außerdem: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name der Quelle:Kestrel · EUR",
         "Andersherum ebenso nicht: Die Wertpapiere notieren in USD und EUR, und eine Zusammenführung rechnet nie einen gebuchten Betrag um.",
         "Andersherum ebenso nicht: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name des Ziels:Kestrel · USD",
         "Abhilfe: zurückgehen und ein Ziel in derselben Währung wählen.",
         @no_way_round_de
       ]},
      {"one a benchmark", index,
       [
         "Merging is not possible: only one of the two is marked as a benchmark.",
         "Remedy: mark both the same, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Nur eines der beiden ist als Benchmark markiert.",
         "Abhilfe: beide gleich markieren, dann erneut prüfen."
       ]},
      {"a retired target", retired,
       [
         "Merging is not possible: the target is retired while the source is live.",
         "Remedy: reactivate the target, then check again.",
         @other_way_en
       ],
       [
         "Zusammenführen nicht möglich: Das Ziel ist stillgelegt, die Quelle nicht.",
         "Abhilfe: das Ziel reaktivieren, dann erneut prüfen.",
         @other_way_de
       ]},
      {"quotes of two bases", basis,
       [
         "Merging is not possible: the quotes would change their basis: only one of the two treats its synced quotes as raw.",
         "Remedy: set “treat synced quotes as raw” the same on both, then check again.",
         @other_way_en
       ],
       [
         "Zusammenführen nicht möglich: Die Kurse würden ihre Basis wechseln: Nur eines der beiden behandelt synchronisierte Kurse als roh.",
         "Abhilfe: „Synchronisierte Kurse als roh behandeln“ bei beiden gleich setzen, dann erneut prüfen.",
         @other_way_de
       ]},
      {"buckets that differ", filed,
       [
         "Merging is not possible: for 1 position the buckets differ, so the views would change retroactively.",
         "Depot 1 — source: #{filed_names} · target: no buckets",
         "The other way is refused too: for 1 position the buckets differ, so the views would change retroactively.",
         @no_direction_en,
         "Remedy: give the position the same buckets in both, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Bei 1 Position unterscheiden sich die Buckets, die Ansichten würden sich rückwirkend ändern.",
         "Depot 1 — Quelle: #{filed_names} · Ziel: keine Buckets",
         "Andersherum ebenso nicht: Bei 1 Position unterscheiden sich die Buckets, die Ansichten würden sich rückwirkend ändern.",
         @no_direction_de,
         "Abhilfe: der Position in beiden dieselben Buckets geben, dann erneut prüfen."
       ]}
    ])
  end

  # User story (ADR-0044, ADR-0050 §9):
  # As the operator whose duplicate carries a record that is never moved, a
  # research entry, a prediction or a rule that has been in force,
  # I want the step to say which, how many and since when, and to offer the
  # merge the other way only where that one is possible,
  # so that I turn the merge round, or know that both stay as they are.
  #
  # Acceptance criteria:
  # - Each record reads its own sentence, in English and in German; a day
  #   reads as the page's language writes it.
  # - Where the target carries one too, the reasons of the other way follow
  #   with the sides swapped, and no direction is offered.
  test "a record that never moves is named, with the way round where there is one", ctx do
    {noted, _} = notes = pair!("Noted")
    for day <- [~D[2025-06-02], ~D[2026-01-15]], do: note!(noted, day)
    {called, _} = prediction = pair!("Called")
    predict!(called)

    {source, target} = neither = pair!("Neither")
    note!(source, ~D[2026-01-15])
    {:ok, _} = Catalog.update_security(@owner, source, %{is_retired: true})
    note!(target, ~D[2025-06-02])
    predict!(target)
    policy_rule!(ctx, "Target cap", cap(target))

    {ruled, twin} = rules = pair!("Ruled")
    policy_rule!(ctx, "Single name cap", cap(ruled))
    overwrite!(twin, isin: "XP0000000031")

    assert_said([
      {"research entries", notes,
       [
         "Merging is not possible: the source has 2 research entries, the last of 2026-01-15. Research entries are never moved or deleted; a security with entries can only be the target.",
         @other_way_en
       ],
       [
         "Zusammenführen nicht möglich: Die Quelle hat 2 Research-Einträge, der letzte vom 15.01.2026. Research-Einträge werden nie verschoben oder gelöscht; ein Wertpapier mit Einträgen kann nur Ziel sein.",
         @other_way_de
       ]},
      {"a prediction", prediction,
       [
         "Merging is not possible: the source is named by 1 prediction. A prediction is never moved or deleted; a security a prediction names can only be the target.",
         @other_way_en
       ],
       [
         "Zusammenführen nicht möglich: Die Quelle wird von 1 Prognose genannt. Eine Prognose wird nie verschoben oder gelöscht; ein Wertpapier, das eine Prognose nennt, kann nur Ziel sein.",
         @other_way_de
       ]},
      {"neither way, for four reasons", neither,
       [
         "Merging is not possible: the source has 1 research entry, the last of 2026-01-15. Research entries are never moved or deleted; a security with entries can only be the target.",
         "The other way is refused too: the source is retired while the target is live.",
         "The other way is refused too: the target has 1 research entry, the last of 2025-06-02, and research entries are never moved or deleted.",
         "The other way is refused too: the target is named by 1 prediction, and a prediction is never moved or deleted.",
         "The other way is refused too: the target is read by policy rules: “Target cap”.",
         @no_direction_en
       ],
       [
         "Zusammenführen nicht möglich: Die Quelle hat 1 Research-Eintrag vom 15.01.2026. Research-Einträge werden nie verschoben oder gelöscht; ein Wertpapier mit Einträgen kann nur Ziel sein.",
         "Andersherum ebenso nicht: Die Quelle ist stillgelegt, das Ziel nicht.",
         "Andersherum ebenso nicht: Das Ziel hat 1 Research-Eintrag vom 02.06.2025, und Research-Einträge werden nie verschoben oder gelöscht.",
         "Andersherum ebenso nicht: Das Ziel wird von 1 Prognose genannt, und eine Prognose wird nie verschoben oder gelöscht.",
         "Andersherum ebenso nicht: Das Ziel wird von eigenen Regeln gelesen: „Target cap“.",
         @no_direction_de
       ]},
      {"a policy rule, an invalid ISIN the other way", rules,
       [
         "Merging is not possible: the source is read by policy rules:",
         "“Single name cap” (in force, view “Everything”)",
         "A rule that has been in force keeps its subject as part of its history.",
         "The other way is refused too: the target's ISIN fails its check digit, and that merge would write it onto this security.",
         "ISIN of the target:XP0000000031",
         @no_direction_en
       ],
       [
         "Zusammenführen nicht möglich: Die Quelle wird von eigenen Regeln gelesen:",
         "„Single name cap“ (gilt, Ansicht „Alles“)",
         "Eine Regel, die gegolten hat, behält ihren Bezug als Teil ihrer Geschichte.",
         "Andersherum ebenso nicht: Die ISIN des Ziels hat eine falsche Prüfziffer, und diese Zusammenführung würde sie auf dieses Wertpapier schreiben.",
         "ISIN des Ziels:XP0000000031",
         @no_direction_de
       ]}
    ])
  end

  # User story (ADR-0028 §2, ADR-0050 §9):
  # As the operator merging two securities whose splits do not agree,
  # I want the step to name the split, its ratio, the side and the booking
  # that stands in the way, and the split to delete or the security to book
  # it on,
  # so that I put that one split right and check again.
  #
  # Acceptance criteria, in English and in German:
  # - Two ratios on one day are said once, with the split to delete.
  # - A split one side lacks names what that side has before it, and the
  #   security to book it on: by its ISIN, or by its name where it has none.
  # - A split kept from an import that cannot move is named by its day and
  #   number.
  test "splits that do not agree are named, with the one to delete or to book", ctx do
    split = &split_row!(&1, &2, ~D[2025-03-01], &3)
    second = base_world(name: "Second", cash_name: "Second cash", depot_name: "Depot 9")

    {source, target} = ratios = pair!("Ratios")
    for security <- [source, target], do: bought!(ctx, security, ~D[2025-01-10])
    split.(ctx.portfolio, source, {2, 1})
    split.(ctx.portfolio, target, {3, 1})

    {source, target} = two_records = pair!("Two records")
    split.(ctx.portfolio, source, {2, 1})
    split.(second.portfolio, target, {3, 1})

    # Of one name, as duplicates are: the remedy tells them apart by the ISIN.
    {source, target} =
      lacking = {listing!("Lacking", isin: @source_isin), listing!("Lacking", isin: @target_isin)}

    put_quote!(source, ~D[2025-01-08], "10.00")
    split_row!(ctx.portfolio, target, ~D[2025-04-01], {3, 2})

    {source, target} = lacked = pair!("Lacked")
    bought!(ctx, target, ~D[2025-01-12])
    split.(ctx.portfolio, source, {2, 1})

    {source, target} = rescaled = pair!("Rescaled")
    bought!(ctx, source, ~D[2025-01-10])
    split.(ctx.portfolio, source, {2, 1})
    bought!(second, target, ~D[2025-01-12])
    split.(second.portfolio, target, {2, 1})
    broker = depot!(ctx.portfolio, ctx.cash, "Broker B")
    bought!(%{ctx | depot: broker}, target, ~D[2025-02-01])

    {source, target} = pair!("Legacy")
    kept = split.(ctx.portfolio, source, {2, 1})
    legacy = %{source: source, target: target, refused: [legacy_guard(kept)]}

    assert_said([
      {"two ratios in one portfolio", ratios,
       [
         "Merging is not possible: on 2025-03-01 in Main the source splits 2:1 and the target 3:1; one split cannot carry two ratios.",
         "Remedy: delete the split with the wrong ratio in the Transactions tab, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Am 01.03.2025 in Main splittet die Quelle 2:1 und das Ziel 3:1; ein Split trägt nicht zwei Verhältnisse.",
         "Abhilfe: den Split mit dem falschen Verhältnis im Tab Transaktionen löschen, dann erneut prüfen."
       ]},
      {"two ratios in two portfolios", two_records,
       [
         "Merging is not possible: on 2025-03-01 the securities split 2:1 (source) · 3:1 (target); one event cannot carry two ratios.",
         "Remedy: book the split on the security that lacks it, or delete the wrong split, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Am 01.03.2025 splitten die Wertpapiere 2:1 (Quelle) · 3:1 (Ziel); ein Ereignis trägt nicht zwei Verhältnisse.",
         "Abhilfe: den Split bei dem Wertpapier buchen, dem er fehlt, oder den falschen Split löschen, dann erneut prüfen."
       ]},
      {"a split the source lacks", lacking,
       [
         "Merging is not possible: the target's split of 2025-04-01 (3:2) is not a split of the source, which has a quote of 2025-01-08 before it.",
         "Remedy: book the split of 2025-04-01 (3:2) on #{@source_isin} too, or delete the wrong split, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Der Split des Ziels vom 01.04.2025 (3:2) ist kein Split der Quelle, die davor einen Kurs vom 08.01.2025 hat.",
         "Abhilfe: den Split vom 01.04.2025 (3:2) auch bei #{@source_isin} buchen oder den falschen Split löschen, dann erneut prüfen."
       ]},
      {"a split the target lacks", lacked,
       [
         "Merging is not possible: the source's split of 2025-03-01 (2:1) is not a split of the target, which has a booking of 2025-01-12 before it.",
         "Remedy: book the split of 2025-03-01 (2:1) on Lacked too, or delete the wrong split, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Der Split der Quelle vom 01.03.2025 (2:1) ist kein Split des Ziels, das davor eine Buchung vom 12.01.2025 hat.",
         "Abhilfe: den Split vom 01.03.2025 (2:1) auch bei Lacked buchen oder den falschen Split löschen, dann erneut prüfen."
       ]},
      {"a split that would rescale", rescaled,
       [
         "Merging is not possible: the split of 2025-03-01 would rescale bookings in Broker B it did not scale before.",
         "Remedy: book the split on the security that lacks it, or delete the wrong split, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Der Split vom 01.03.2025 würde Buchungen in Broker B umrechnen, die er vorher nicht umgerechnet hat.",
         "Abhilfe: den Split bei dem Wertpapier buchen, dem er fehlt, oder den falschen Split löschen, dann erneut prüfen."
       ]},
      {"a split with an import hash", legacy,
       [
         "Merging is not possible: a split of the source still carries an import hash from before the import-hash check and cannot be moved.",
         "Split on 2025-03-01 · no. #{kept.id}",
         "Remedy: change its kind back to the one it was imported as, or delete it, then check again."
       ],
       [
         "Zusammenführen nicht möglich: Ein Split der Quelle trägt noch einen Import-Hash aus der Zeit vor der Import-Hash-Prüfung und kann nicht verschoben werden.",
         "Split am 01.03.2025 · Nr. #{kept.id}",
         "Abhilfe: seine Art auf die zurücksetzen, als die er importiert wurde, oder ihn löschen, dann erneut prüfen."
       ]}
    ])
  end

  # User story (ADR-0050 §9; E25 G23):
  # As the operator merging a duplicate an import would no longer find, or
  # one whose ISIN is wrong,
  # I want the step to put each identifier it means on a line of its own with
  # its kind and side,
  # so that I correct that identifier, or know that both stay as they are.
  #
  # Acceptance criteria:
  # - A name that would lead nowhere is said for its side, an imported one as
  #   such, for either way of the merge, in English and in German.
  # - An ISIN whose check digit fails is said with the way to correct it.
  # - An identifier stands in the mono face, a name does not.
  test "an identifier that stops the merge stands on its line, by kind and side" do
    names = {listing!("Fund B"), listing!("Fund A")}
    imported = {imported!("Solo Fund", "SOLO"), listing!("Target Fund")}
    {source, _target} = bad_isin = pair!("Digits")
    overwrite!(source, isin: "XP0000000041")

    assert_said([
      {"a name that stops resolving", names,
       [
         "Merging is not possible: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the source:Fund B · EUR",
         "The other way is refused too: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the target:Fund A · EUR",
         @no_way_round_en
       ],
       [
         "Zusammenführen nicht möglich: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name der Quelle:Fund B · EUR",
         "Andersherum ebenso nicht: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name des Ziels:Fund A · EUR",
         @no_way_round_de
       ]},
      {"an imported name that stops resolving", imported,
       [
         "Merging is not possible: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the source (as imported):Solo Fund · EUR",
         "The other way is refused too: after the merge, 1 identifier of the two would no longer lead to the target:",
         "Name of the target:Target Fund · EUR",
         @no_way_round_en
       ],
       [
         "Zusammenführen nicht möglich: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name der Quelle (wie importiert):Solo Fund · EUR",
         "Andersherum ebenso nicht: nach der Zusammenführung würde 1 Kennung der beiden nicht mehr zum Ziel führen:",
         "Name des Ziels:Target Fund · EUR",
         @no_way_round_de
       ]},
      {"an invalid ISIN", bad_isin,
       [
         "Merging is not possible: the source's ISIN fails its check digit, and the merge would write it onto the target.",
         "ISIN of the source:XP0000000041",
         "Remedy: correct or clear the source's ISIN in its master data, then check again.",
         @other_way_en
       ],
       [
         "Zusammenführen nicht möglich: Die ISIN der Quelle hat eine falsche Prüfziffer, und die Zusammenführung würde sie auf das Ziel schreiben.",
         "ISIN der Quelle:XP0000000041",
         "Abhilfe: die ISIN der Quelle in ihren Stammdaten korrigieren oder leeren, dann erneut prüfen.",
         @other_way_de
       ]}
    ])

    mono = &texts(step(answered(&1), "en"), "[data-role='merge-refused'] bdi.mono")
    assert Enum.map([bad_isin, names], mono) == [["XP0000000041"], []]
  end

  # User story:
  # As the operator about to merge two securities that carry more than
  # bookings,
  # I want the step to count what moves and what the target already has, to
  # name each of the source's settings, manual quotes, events and master data
  # that differ with what becomes of it and why, and the result to say the
  # same in one line,
  # so that nothing the merge carries, drops or keeps surprises me later
  # (ADR-0050 §8, §9; ADR-0048's amendment, item 8).
  #
  # Acceptance criteria, in English and in German:
  # - Each kind with a figure other than zero has its line in the counts; the
  #   halving both listings hold is dropped with its reason.
  # - Each setting says what it is and where, its value, and whether it moves
  #   or is dropped with the reason; buckets read by name.
  # - A quote collision with a manual quote shows both closes and their
  #   source, twin events both stay.
  # - A ticker the target lacks is adopted, a WKN out of shape is not, the
  #   provider's currency is carried, a name and an asset class follow the
  #   target.
  # - With every section filled, no line of the German step writes a date as
  #   ISO.
  # - The result counts what the choice made of it, and names the ISIN only
  #   where one was chosen; the target's name is isolated.
  test "the step and its result name what moves, what is dropped and why", ctx do
    {pair, long, short} = filled!(ctx)
    asked = answered(pair)

    for {section, english, german} <- [
          {"merge-counts",
           [
             ["3", "bookings move to the target"],
             ["1", "booking is equal in both securities — choice below"],
             ["1", "split stands the same in both — the target's stays"],
             ["2", "quotes of the source fill gaps in the target"],
             ["2", "days with a quote in both — the target's applies — 1 of them manual, table"],
             ["9", "settings of the source: 3 move, 6 are dropped — table"],
             ["1", "event moves — 1 of them stands the same in the target, table"],
             [
               "1",
               "halving of the source is dropped — the target holds it or is bound to another chain"
             ]
           ],
           [
             ["3", "Buchungen wechseln zum Ziel"],
             ["1", "Buchung ist in beiden gleich — Wahl unten"],
             ["1", "Split steht gleich in beiden — der des Ziels bleibt"],
             ["2", "Kurse der Quelle füllen Lücken im Ziel"],
             ["2", "Tage mit Kurs in beiden — der des Ziels gilt — 1 davon manuell, Tabelle"],
             ["9", "Einstellungen der Quelle: 3 wechseln, 6 entfallen — Tabelle"],
             ["1", "Termin wechselt — 1 davon steht gleich im Ziel, Tabelle"],
             [
               "1",
               "Halving der Quelle entfällt — das Ziel hat es schon oder ist an eine andere Kette gebunden"
             ]
           ]},
          {"merge-quote-collisions", [["2025-03-03", "50.00 Auto", "49.50 Manual"]],
           [["03.03.2025", "50,00 Automatisch", "49,50 Manuell"]]},
          {"merge-settings",
           [
             [
               "Category tree “Region”",
               "Europe",
               "is dropped The target stands in “Europe” there."
             ],
             [
               "Category tree “Style”",
               "Growth",
               "is dropped The target stands in “Value” there."
             ],
             ["Category tree “Sector”", "Tech", "moves The target has none in this tree."],
             [
               "Position target “Plan”, active",
               "20.0 % in “Europe”",
               "is dropped The target already has a position target in this plan."
             ],
             [
               "Position target “Plan”, active",
               "10.0 % in “Growth”",
               "is dropped The target does not stand in “Growth”; the target would be stale."
             ],
             [
               "Position target “Plan”, active",
               "15.0 % in “Tech”",
               "moves The target takes it over in its category."
             ],
             [
               "Position buckets Depot 1",
               long,
               "is dropped The target's position has the same buckets."
             ],
             [
               "Position buckets Depot 2",
               short,
               "moves The target holds nothing there; the views stay the same."
             ],
             [
               "Position buckets Depot 3",
               long,
               "is dropped The target's own buckets there are cleared: the source's position inherits."
             ]
           ],
           [
             ["Kategorie Baum „Region“", "Europe", "entfällt Das Ziel steht dort in „Europe“."],
             ["Kategorie Baum „Style“", "Growth", "entfällt Das Ziel steht dort in „Value“."],
             ["Kategorie Baum „Sector“", "Tech", "wechselt Das Ziel hat in diesem Baum keine."],
             # A defect, reported: the plan's state stands in English on the German
             # page, which has "aktiv" for it. These three lines read as the page
             # does until MergePreview.plan_status/1 takes the state as it is
             # stored, a text and no atom.
             [
               "Positionsziel „Plan“, active",
               "20,0 % in „Europe“",
               "entfällt Das Ziel hat in diesem Plan schon ein Positionsziel."
             ],
             [
               "Positionsziel „Plan“, active",
               "10,0 % in „Growth“",
               "entfällt Das Ziel steht nicht in „Growth“; das Positionsziel wäre veraltet."
             ],
             [
               "Positionsziel „Plan“, active",
               "15,0 % in „Tech“",
               "wechselt Das Ziel übernimmt es in seiner Kategorie."
             ],
             [
               "Buckets der Position Depot 1",
               long,
               "entfällt Die Position des Ziels hat dieselben Buckets."
             ],
             [
               "Buckets der Position Depot 2",
               short,
               "wechselt Das Ziel hat dort keinen Bestand; die Ansichten bleiben gleich."
             ],
             [
               "Buckets der Position Depot 3",
               long,
               "entfällt Die eigenen Buckets des Ziels dort entfallen: Die Position der Quelle erbt die des Depots."
             ]
           ]},
          {"merge-events", [["2025-06-02", "Earnings report", "both stay"]],
           [["02.06.2025", "Geschäftszahlen", "beide bleiben"]]},
          {"merge-master-data",
           [
             ["Ticker", "CARB", "—", "CARB adopted: the target had none."],
             [
               "Name",
               "Carry Coin Class B",
               "Carry Coin",
               "Carry Coin The target's value applies."
             ],
             [
               "Asset class",
               "ETF",
               "Cryptocurrency",
               "Cryptocurrency The target's value applies."
             ],
             ["WKN", "A1B2C", "—", "— not adopted: a WKN is six letters or digits."],
             [
               "Provider currency",
               "USD",
               "—",
               "USD carried: the target had none; the provider stated another currency than the security's."
             ]
           ],
           [
             ["Ticker", "CARB", "—", "CARB übernommen: Das Ziel hatte keine."],
             ["Name", "Carry Coin Class B", "Carry Coin", "Carry Coin Der Wert des Ziels gilt."],
             ["Anlageklasse", "ETF", "Kryptowährung", "Kryptowährung Der Wert des Ziels gilt."],
             [
               "WKN",
               "A1B2C",
               "—",
               "— nicht übernommen: Eine WKN besteht aus sechs Buchstaben oder Ziffern."
             ],
             [
               "Anbieterwährung",
               "USD",
               "—",
               "USD übernommen: Das Ziel hatte keine; der Anbieter nannte eine andere Währung als die des Wertpapiers."
             ]
           ]}
        ] do
      assert {section, rows(asked, "en", section)} == {section, english}
      assert {section, rows(asked, "de", section)} == {section, german}
    end

    assert Regex.scan(~r/\S*\d{4}-\d{2}-\d{2}/, asked |> step("de") |> text()) == []

    plain = pair!("Plain")
    bought!(ctx, elem(plain, 0), ~D[2025-01-10])

    for {asked, choices, english, german} <- [
          {asked, %{identity: :adopt_source_isin, collapse: true},
           "Merged into <bdi>Carry Coin</bdi>: 2 bookings moved, 1 duplicate removed, 1 split collapsed, 2 quotes added, 6 settings dropped. ISIN now #{@source_isin}.",
           "Zusammengeführt in <bdi>Carry Coin</bdi>: 2 Buchungen verschoben, 1 Duplikat entfernt, 1 Split zusammengelegt, 2 Kurse ergänzt, 6 Einstellungen entfallen. ISIN jetzt #{@source_isin}."},
          {asked, %{identity: :keep_target_isin, collapse: false},
           "Merged into <bdi>Carry Coin</bdi>: 3 bookings moved, 1 split collapsed, 2 quotes added, 6 settings dropped. ISIN now #{@target_isin}.",
           "Zusammengeführt in <bdi>Carry Coin</bdi>: 3 Buchungen verschoben, 1 Split zusammengelegt, 2 Kurse ergänzt, 6 Einstellungen entfallen. ISIN jetzt #{@target_isin}."},
          {answered(plain), %{identity: nil, collapse: nil},
           "Merged into <bdi>Plain</bdi>: 1 booking moved.",
           "Zusammengeführt in <bdi>Plain</bdi>: 1 Buchung verschoben."}
        ],
        {locale, sentence} <- [{"en", english}, {"de", german}] do
      said = fn -> MergePreview.result_message(asked.preview, choices) end
      message = Gettext.with_locale(PortfolixirWeb.Gettext, locale, said)
      assert Phoenix.HTML.safe_to_string(message) == sentence
    end
  end

  # User story (#1198 and the amendment's D-5; security review of 2026-10-12,
  # K11):
  # As the operator confirming a security merge on the page,
  # I want the step to state the FIFO realized gains per close year and the
  # open lots' cost, before and after, or one line where neither moves, and
  # to name a sale that leaves every sum,
  # so that I confirm from the figures the merge restates, and never from a
  # table of zeros or a change nothing explains.
  #
  # Acceptance criteria, in English and in German:
  # - A restated pair shows the close year and the open positions as source
  #   and target before, the figure afterwards and the change, in the table
  #   and in its two-line form, with the sentence that names the currency
  #   and the two queues.
  # - A pair whose realized amounts and open cost stay has one line and no
  #   table.
  # - A sale whose lot has no figure in its currency is counted under the
  #   table, on each side; a row in another currency than the security's
  #   names it.
  test "the step states the realized gains the merge restates", ctx do
    sold! = fn security ->
      buy!(ctx, security, quantity: "10", price: "200", date: ~D[2025-02-03])
      sell!(ctx, security, quantity: "10", price: "150", date: ~D[2025-03-03])
    end

    {source, target} = restated = pair!("Restated")
    buy!(ctx, source, quantity: "10", price: "100", date: ~D[2025-01-02])
    sold!.(target)

    {source, target} = settled = pair!("Settled")
    buy!(ctx, source, quantity: "10", price: "100", date: ~D[2025-04-01])
    sold!.(target)

    {source, target} =
      dollars = {listing!("Dollar", currency: "USD"), listing!("Dollar", currency: "USD")}

    buy!(ctx, source, quantity: "10", price: "80", date: ~D[2025-01-02])

    book!(ctx, "sell",
      securities_account_id: ctx.depot.id,
      cash_account_id: ctx.cash.id,
      security_id: target.id,
      date: ~D[2025-03-03],
      quantity: "10",
      price: "120",
      currency_code: "USD",
      security_amount: "1200",
      settlement_amount: "960",
      settlement_fx_rate: "0.8",
      gross_amount: "960"
    )

    rows = [
      {"restated", restated,
       [
         "Realized gains (FIFO)",
         "Close year Source · Target → afterwards Change",
         "2025 — · -500.00 → 500.00 +1,000.00",
         "Open positions (cost) 1,000.00 + 0.00 → 2,000.00 +1,000.00",
         "Realized 2025 — · -500.00 → 500.00 Change +1,000.00",
         "Open positions (cost) 1,000.00 + 0.00 → 2,000.00 Change +1,000.00",
         "In EUR, the security's currency. Before, each security over its own FIFO queue; afterwards over the merged one, so a sale closes the oldest lots of both. Realized and open cost change by the same amount, unless a sale no lot covered before is covered afterwards; the proceeds stay."
       ],
       [
         "Realisierte Gewinne (FIFO)",
         "Abschlussjahr Quelle · Ziel → danach Änderung",
         "2025 — · -500,00 → 500,00 +1.000,00",
         "Offene Positionen (Einstand) 1.000,00 + 0,00 → 2.000,00 +1.000,00",
         "Realisiert 2025 — · -500,00 → 500,00 Änderung +1.000,00",
         "Offene Positionen (Einstand) 1.000,00 + 0,00 → 2.000,00 Änderung +1.000,00",
         "In EUR, der Währung des Wertpapiers. Vorher je Wertpapier über seine eigene FIFO-Reihe, danach über die zusammengeführte: Ein Verkauf schließt dann die ältesten Posten beider. Realisiert und offener Einstand ändern sich um denselben Betrag, außer ein Verkauf, den vorher kein Posten deckte, wird danach gedeckt; die Erlöse bleiben."
       ]},
      {"settled", settled,
       [
         "Realized gains (FIFO): no realized amount and no open cost moves; which lot a sale closes, and with it holding periods and annualized returns, may."
       ],
       [
         "Realisierte Gewinne (FIFO): Kein realisierter Betrag und kein offener Einstand ändert sich; welchen Posten ein Verkauf schließt, und mit ihm Haltedauern und annualisierte Renditen, kann sich ändern."
       ]},
      {"dollars", dollars,
       [
         "Realized gains (FIFO)",
         "Close year Source · Target → afterwards Change",
         "Open positions (cost) · EUR 800.00 + 0.00 → 0.00 -800.00",
         "Open positions (cost) · EUR 800.00 + 0.00 → 0.00 Change -800.00",
         "In USD, the security's currency. Before, each security over its own FIFO queue; afterwards over the merged one, so a sale closes the oldest lots of both. Realized and open cost change by the same amount, unless a sale no lot covered before is covered afterwards; the proceeds stay.",
         "Afterwards 1 sale is not convertible — a buy it closes has no figure in the sale's currency — and is in no sum above; before, source 0 · target 0."
       ],
       [
         "Realisierte Gewinne (FIFO)",
         "Abschlussjahr Quelle · Ziel → danach Änderung",
         "Offene Positionen (Einstand) · EUR 800,00 + 0,00 → 0,00 -800,00",
         "Offene Positionen (Einstand) · EUR 800,00 + 0,00 → 0,00 Änderung -800,00",
         "In USD, der Währung des Wertpapiers. Vorher je Wertpapier über seine eigene FIFO-Reihe, danach über die zusammengeführte: Ein Verkauf schließt dann die ältesten Posten beider. Realisiert und offener Einstand ändern sich um denselben Betrag, außer ein Verkauf, den vorher kein Posten deckte, wird danach gedeckt; die Erlöse bleiben.",
         "Danach ist 1 Verkauf ohne Umrechnung — ein Kauf, den er schließt, hat keinen Gegenwert in der Währung des Verkaufs — und in keiner Summe oben; vorher Quelle 0 · Ziel 0."
       ]}
    ]

    for {name, pair, english, german} <- rows do
      asked = answered(pair)
      assert {name, realized(asked, "en")} == {name, english}
      assert {name, realized(asked, "de")} == {name, german}
    end
  end

  # -- helpers ----------------------------------------------------------------

  # Two listings of a coin that differ in everything a merge carries or drops:
  # in Depot 1 an equal booking, a split and the same buckets, a position of
  # the source's own in Depot 2 and in Depot 3, quotes, events, two trees with
  # targets, and identifiers.
  defp filled!(ctx) do
    source =
      listing!("Carry Coin Class B", isin: @source_isin, asset_class: "etf", ticker: "CARB")

    target = listing!("Carry Coin", isin: @target_isin, asset_class: "crypto")
    overwrite!(source, wkn: "A1B2C")

    {:ok, _} =
      Catalog.put_provider_currency(
        Actor.system_job("quote_sync"),
        source,
        "USD",
        ~U[2026-11-09 08:15:00Z]
      )

    [depot_2, depot_3] = for n <- 2..3, do: depot!(ctx.portfolio, ctx.cash, "Depot #{n}")
    for security <- [source, target], do: bought!(ctx, security, ~D[2025-01-10])

    for security <- [source, target],
        do: split_row!(ctx.portfolio, security, ~D[2025-02-03], {2, 1})

    for depot <- [depot_2, depot_3], do: bought!(%{ctx | depot: depot}, source, ~D[2025-02-10])

    [long, short] = for name <- ["Long term", "Short term"], do: bucket!(name)

    for depot <- [ctx.depot, depot_2, depot_3],
        do: :ok = Buckets.set_depot_default_buckets(@owner, depot, [long.id])

    for {depot, security, bucket} <- [
          {ctx.depot, source, long},
          {depot_2, source, short},
          {depot_3, target, short}
        ],
        do: :ok = Buckets.set_position_override(@owner, depot, security, [bucket.id])

    planned!(ctx, source, target)

    put_quote!(target, ~D[2025-03-03], "50.00", "auto")
    put_quote!(target, ~D[2025-03-04], "51.00", "auto")
    put_quote!(source, ~D[2025-03-03], "49.50")
    put_quote!(source, ~D[2025-03-04], "50.90", "auto")
    for day <- 5..6, do: put_quote!(source, Date.new!(2025, 3, day), "52.00")

    for security <- [source, target] do
      {:ok, bound} = Catalog.update_security(@owner, security, %{halving_chain: :litecoin})
      event!(bound, %{kind: "halving", chain_height: 840_000, date: ~D[2019-08-05]})
      event!(bound, %{kind: "earnings", date: ~D[2025-06-02]})
    end

    {{source, target}, long.name, short.name}
  end

  # Three trees the source is filed in, the target in two of them, with a
  # target weight for the source in each and one for the target in the first.
  defp planned!(ctx, source, target) do
    [region, style, sector] = for name <- ["Region", "Style", "Sector"], do: tree!(name)

    [europe, growth, value, tech] =
      for {tree, name} <- [
            {region, "Europe"},
            {style, "Growth"},
            {style, "Value"},
            {sector, "Tech"}
          ],
          do: category!(tree, name)

    for {security, category} <- [
          {source, europe},
          {target, europe},
          {source, growth},
          {target, value},
          {source, tech}
        ],
        do: assign!(security, category)

    put_targets!(ctx, [{europe, "0.5"}, {europe, source, "0.2"}, {europe, target, "0.3"}])
    put_targets!(ctx, [{growth, "0.1"}, {growth, source, "0.1"}])
    put_targets!(ctx, [{tech, "0.2"}, {tech, source, "0.15"}])
  end

  defp event!(security, attrs) do
    base = %{
      security_id: security.id,
      timing: "exact",
      confirmed: true,
      source_quality: "primary"
    }

    {:ok, event} = Knowledge.Events.create_event(@owner, Map.merge(base, attrs))
    event
  end

  defp listing!(name, opts \\ []),
    do: create_security!(Keyword.merge([name: name, ticker: nil], opts))

  # Two listings of one name, which find each other by it.
  defp pair!(name), do: {listing!(name), listing!(name)}

  defp bought!(world, security, date),
    do: buy!(world, security, quantity: "2", price: "10.00", date: date)

  # A security a file created from its name alone, given a ticker since.
  defp imported!(name, ticker) do
    {:ok, security} =
      Catalog.create_security(Actor.import_session(), %{
        name: name,
        currency_code: "EUR",
        provider: "portfolio_performance",
        feed: "PORTFOLIO_PERFORMANCE"
      })

    {:ok, security} = Catalog.update_security(@owner, security, %{ticker_symbol: ticker})
    security
  end

  defp note!(security, as_of) do
    {:ok, note} =
      Knowledge.append_note(@owner, %{
        security_id: security.id,
        author: "operator",
        kind: "evidence",
        body: "a synthetic finding that must never vanish",
        source_quality: "primary",
        as_of: as_of
      })

    note
  end

  defp predict!(security) do
    {:ok, prediction} =
      Predictions.create_prediction(Actor.api_token_rw("agent"), %{
        "security_id" => security.id,
        "direction" => "outperform",
        "probability" => "0.60",
        "benchmark" => "rate:0",
        "resolves_on" => Date.to_iso8601(Date.add(Date.utc_today(), 30)),
        "model" => "example-model-1"
      })

    prediction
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

  # What the dialog hands the step: the pair and the context's answer for it,
  # and for a refusal that keeps both, what refuses the other way.
  defp answered({source, target}) do
    pair = %{source: source, target: target}

    case Lifecycle.preview_security_merge(source.id, target.id) do
      {:ok, preview} ->
        Map.put(pair, :preview, preview)

      {:error, {:refused, guards}} ->
        Map.merge(pair, %{refused: guards, reverse: reverse(guards, source, target)})
    end
  end

  defp reverse(guards, source, target) do
    if Enum.any?(guards, &(Map.get(&1, :remedy) == :keep_both)) do
      case Lifecycle.preview_security_merge(target.id, source.id) do
        {:error, {:refused, reverse}} -> Enum.reject(reverse, & &1.passed)
        {:ok, _preview} -> []
      end
    end
  end

  defp step(asked, locale) do
    choices = %{identity: nil, collapse: nil, isin_changed_on: nil}

    Gettext.with_locale(PortfolixirWeb.Gettext, locale, fn ->
      render_component(
        &MergePreview.step/1,
        Map.merge(asked, %{choices: choices, myself: "#merge-dialog"})
      )
    end)
  end

  # Each row's refusal, line by line, in both languages; every wrong row fails
  # at once, by its name. What was asked is a pair, or the answer for one.
  defp assert_said(rows) do
    refused = "[data-role='merge-refused']"

    wrong =
      for {name, asked, english, german} <- rows,
          asked = if(is_map(asked), do: asked, else: answered(asked)),
          {locale, expected} <- [{"en", english}, {"de", german}],
          said = texts(step(asked, locale), "#{refused} p, #{refused} li", sep: ""),
          said != expected,
          do: {name, said, expected}

    assert wrong == []
  end

  # The lines of the realized-gains block, in the page's order.
  defp realized(asked, locale) do
    block = "[data-role='merge-fifo']"
    asked |> step(locale) |> texts("#{block} h3, #{block} tr, #{block} li, #{block} p")
  end

  # The cells of each row of a section, or of each line of the counts.
  defp rows(asked, locale, "merge-counts") do
    [figures, lines] =
      for part <- ~w(dt dd),
          do: asked |> step(locale) |> texts("[data-role='merge-counts'] #{part}")

    Enum.zip_with(figures, lines, &[&1, &2])
  end

  defp rows(asked, locale, section) do
    for row <-
          asked |> step(locale) |> document() |> Floki.find("[data-role='#{section}'] tbody tr"),
        do: texts(row, "td")
  end
end
