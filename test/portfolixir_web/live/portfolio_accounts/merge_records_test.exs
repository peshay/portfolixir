defmodule PortfolixirWeb.PortfolioAccounts.MergeRecordsTest do
  # The words the merge records say a merge's figures in (ADR-0050 §12;
  # board ux-design-2026-10-01/02-merge-records, pick G2-A). The list on its
  # page is walked in accounts_merge_records_live_test.exs. Every name,
  # identifier and figure is synthetic.
  use Portfolixir.DataCase, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.MergeWorlds,
    only: [cash_example!: 2, depot_example!: 3, import_trade!: 5, stated_balance!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      base_world: 0,
      cash!: 2,
      create_security!: 1,
      split_row!: 4
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Lifecycle
  alias PortfolixirWeb.PortfolioAccounts.MergeRecords

  @owner Actor.owner_ui()

  # This file's own: an ISIN is unique over the whole instance, and a test
  # that runs beside this one would wait for its row.
  @target_isin "XR0000000018"
  @source_isin "XR0000000026"

  @isins %{
    "identifiers.source_isin" => @source_isin,
    "identifiers.target_isin" => @target_isin
  }

  @adopted %{
    "choices.identity_choice" => "adopt_source_isin",
    "identifier_aliases.created.changed_on" => "2025-09-15"
  }

  # What a merge's figures say on one line of the list, `nil` for a line left
  # out: {label, German label, kind, figures, words, German words}.
  @rows [
    {"Bookings", "Buchungen", :security, %{"transactions.moved" => 2}, "2 moved", "2 verschoben"},
    {"Bookings", "Buchungen", :cash_account,
     %{
       "transactions.moved" => 1,
       "transactions.deleted" => 6,
       "transactions.deleted_by_reason.collapsed_duplicate" => 1,
       "transactions.deleted_by_reason.internal_transfer" => 2,
       "transactions.deleted_by_reason.folded_anchor" => 1,
       "transactions.deleted_by_reason.collapsed_split" => 1
     },
     "1 moved · 1 duplicate removed · 2 internal transfers dropped · " <>
       "1 same-day set balance dropped · 1 split collapsed · 1 removed",
     "1 verschoben · 1 Duplikat entfernt · 2 interne Umbuchungen entfallen · " <>
       "1 gesetzter Saldo desselben Tages entfallen · 1 Split zusammengelegt · 1 entfernt"},
    {"Transfer costs", "Kosten der Umbuchungen", :cash_account,
     %{
       "transactions.internal_transfer_costs" => [
         %{currency_code: "EUR", fees: Decimal.new("1.504"), taxes: Decimal.new("0.25")}
       ]
     }, "fees 1.504 EUR, taxes 0.25 EUR, no longer in the costs",
     "Gebühren 1,504 EUR, Steuern 0,25 EUR, nicht mehr in den Kosten"},
    {"Transfer costs", "Kosten der Umbuchungen", :securities_account,
     %{
       "transactions.internal_transfer_costs" => [
         %{currency_code: "CHF", fees: Decimal.new("0"), taxes: Decimal.new("0")},
         %{currency_code: "EUR", fees: Decimal.new("4"), taxes: Decimal.new("0")},
         %{currency_code: "USD", fees: Decimal.new("0"), taxes: Decimal.new("2")}
       ]
     }, "fees 4.00 EUR, taxes 0.00 EUR · fees 0.00 USD, taxes 2.00 USD, no longer in the costs",
     "Gebühren 4,00 EUR, Steuern 0,00 EUR · Gebühren 0,00 USD, Steuern 2,00 USD, nicht mehr in den Kosten"},
    {"Transfer costs", "Kosten der Umbuchungen", :cash_account,
     %{
       "transactions.internal_transfer_costs" => [
         %{currency_code: "EUR", fees: Decimal.new("0"), taxes: Decimal.new("0")}
       ]
     }, nil, nil},
    {"Transfer costs", "Kosten der Umbuchungen", :cash_account,
     %{"transactions.internal_transfer_costs" => nil}, "not recorded", "nicht festgehalten"},
    {"Set balances", "Gesetzte Salden", :cash_account,
     %{"transactions.restated" => 2, "restated_anchors" => 1},
     "2 adjusted · 1 now covers both accounts", "2 angepasst · 1 gilt jetzt für beide Konten"},
    {"Linked depots", "Verknüpfte Depots", :cash_account, %{"securities_accounts.repointed" => 1},
     "1 moved to the target", "1 zum Ziel verschoben"},
    {"Quotes", "Kurse", :security, %{"quotes.moved" => 3, "quotes.dropped" => 2},
     "3 added · 2 dropped, the target had one on those days",
     "3 ergänzt · 2 verworfen, das Ziel hatte an diesen Tagen einen"},
    {"Classifications", "Klassifizierungen", :security,
     %{"category_assignments.moved" => 1, "category_assignments.dropped" => 2},
     "1 assignment moved · 2 dropped", "1 Zuordnung verschoben · 2 entfallen"},
    {"Position targets", "Positionsziele", :security,
     %{"position_targets.moved" => 2, "position_targets.deleted" => 1}, "2 moved · 1 dropped",
     "2 verschoben · 1 entfallen"},
    {"Events", "Termine", :security,
     %{
       "security_events.moved" => 2,
       "security_events.dropped" => 1,
       "security_events.possible_duplicates" => 1
     }, "2 moved · 1 dropped · 1 possibly twice now",
     "2 verschoben · 1 entfallen · 1 jetzt möglicherweise doppelt"},
    {"Split events", "Splits", :security,
     %{"split_events.source" => 1, "split_events.target" => 2},
     "1 of the source · 2 of the target", "1 der Quelle · 2 des Ziels"},
    {"Position buckets", "Buckets der Position", :securities_account,
     %{
       "position_bucket_overrides.carried" => 1,
       "position_bucket_overrides.dropped" => 2,
       "position_bucket_overrides.cleared" => 3
     }, "1 carried over · 2 dropped · 3 cleared on the target",
     "1 übernommen · 2 entfallen · 3 beim Ziel geleert"},
    {"Bucket assignments", "Bucket-Zuordnungen", :cash_account,
     %{"cash_account_buckets.removed" => 1}, "1 removed", "1 entfernt"},
    {"Bucket assignments", "Bucket-Zuordnungen", :securities_account,
     %{"securities_account_buckets.removed" => 2}, "2 removed", "2 entfernt"},
    {"Former names", "Frühere Namen", :cash_account,
     %{"former_names.appended" => 2, "former_names.not_kept" => 1}, "2 carried over · 1 not kept",
     "2 übernommen · 1 nicht übernommen"},
    {"Former ISINs", "Frühere ISINs", :security, %{"identifier_aliases.reassigned" => 1},
     "1 carried over", "1 übernommen"},
    {"Master data", "Stammdaten", :security,
     %{"identifiers.adopted" => 2, "identifiers.differences" => 1},
     "2 fields adopted, the target had none · 1 differs, the target's stands",
     "2 Felder übernommen, das Ziel hatte keine · 1 abweichend, das des Ziels gilt"},
    {"Master data", "Stammdaten", :security,
     %{"identifiers.adopted" => 2, "identifiers.source_isin" => "XR0000000026"},
     "1 field adopted, the target had none", "1 Feld übernommen, das Ziel hatte keins"},
    {"Master data", "Stammdaten", :security,
     %{"identifiers.adopted" => 1, "identifiers.source_isin" => "XR0000000026"}, nil, nil},
    {"Master data", "Stammdaten", :security, Map.put(@isins, "identifiers.adopted", 1),
     "1 field adopted, the target had none", "1 Feld übernommen, das Ziel hatte keins"},
    {"Rounding at a split", "Rundung beim Split", :securities_account,
     %{"rounding_differences" => 1}, "1 difference", "1 Abweichung"},
    {"ISIN", "ISIN", :security, %{"identifiers.source_isin" => "XR0000000026"},
     "XR0000000026 adopted from the source", "XR0000000026 von der Quelle übernommen"},
    {"ISIN", "ISIN", :security, %{"identifiers.target_isin" => "XR0000000018"}, nil, nil},
    {"ISIN", "ISIN", :security, %{"choices.identity_choice" => "keep_target_isin"}, nil, nil},
    {"ISIN", "ISIN", :security, @isins, nil, nil},
    {"ISIN", "ISIN", :security,
     %{
       "identifiers.source_isin" => "XR0000000026",
       "identifiers.target_isin" => "  ",
       "choices.identity_choice" => "keep_target_isin"
     }, "XR0000000026 adopted from the source", "XR0000000026 von der Quelle übernommen"},
    {"ISIN", "ISIN", :security, Map.put(@isins, "choices.identity_choice", "keep_target_isin"),
     "XR0000000018 stays; XR0000000026 is now a former ISIN",
     "XR0000000018 bleibt; XR0000000026 ist jetzt frühere ISIN"},
    {"ISIN", "ISIN", :security, Map.merge(@isins, @adopted),
     "XR0000000026 adopted; XR0000000018 is now a former ISIN · change dated 2025-09-15",
     "XR0000000026 übernommen; XR0000000018 ist jetzt frühere ISIN · Änderung vom 15.09.2025"},
    {"ISIN", "ISIN", :security,
     Map.merge(@isins, %{@adopted | "identifier_aliases.created.changed_on" => "autumn"}),
     "XR0000000026 adopted; XR0000000018 is now a former ISIN · change dated autumn",
     "XR0000000026 übernommen; XR0000000018 ist jetzt frühere ISIN · Änderung vom autumn"},
    {"Choice", "Wahl", :cash_account, %{"choices.collapse_key_equal" => true},
     "equal bookings: removed as duplicates", "gleiche Buchungen: als Duplikate entfernt"},
    {"Choice", "Wahl", :cash_account, %{"choices.collapse_key_equal" => false},
     "equal bookings: both kept", "gleiche Buchungen: beide behalten"},
    {"Choice", "Wahl", :cash_account, %{"choices.collapse_key_equal" => nil}, nil, nil},
    {"Check", "Prüfung", :cash_account,
     %{"transactions.moved" => 1, "linearity.dates_checked" => 3}, "Balance confirmed on 3 days",
     "Saldo an 3 Tagen bestätigt"},
    {"Check", "Prüfung", :cash_account,
     %{"transactions.deleted" => 1, "linearity.dates_checked" => 1}, "Balance confirmed on 1 day",
     "Saldo an 1 Tag bestätigt"},
    {"Check", "Prüfung", :cash_account,
     %{"transactions.moved" => 0, "linearity.dates_checked" => 3}, "nothing to check",
     "nichts zu prüfen"},
    {"Check", "Prüfung", :cash_account, %{"transactions.moved" => 1}, "nothing to check",
     "nichts zu prüfen"},
    {"Check", "Prüfung", :securities_account,
     %{
       "transactions.moved" => 1,
       "linearity.dates_checked" => 2,
       "linearity.securities_checked" => 1
     }, "Quantity confirmed on 2 days for 1 security",
     "Stückzahl an 2 Tagen für 1 Wertpapier bestätigt"},
    {"Check", "Prüfung", :securities_account,
     %{"transactions.moved" => 1, "linearity.dates_checked" => 2}, "nothing to check",
     "nichts zu prüfen"},
    {"Check", "Prüfung", :security,
     %{
       "transactions.moved" => 1,
       "linearity.dates_checked" => 2,
       "linearity.depots_checked" => 3
     }, "Quantity confirmed on 2 days in 3 depots", "Stückzahl an 2 Tagen in 3 Depots bestätigt"},
    {"Check", "Prüfung", :security, %{"transactions.moved" => 1, "linearity.dates_checked" => 2},
     "nothing to check", "nichts zu prüfen"}
  ]

  # User story:
  # As the operator reading what a merge did,
  # I want each table it changed on a line of its own, in words, with the
  # choice I made and the check it passed last,
  # so that "6 removed" says what was removed and why (pick G2-A ③).
  #
  # Acceptance criteria:
  # - Each line has a fixed label in both languages, names every figure of
  #   its table that is not zero, and is left out without one; a removed
  #   booking no reason explains is said as removed.
  # - Dropped transfers state the fees and taxes that left the costs, per
  #   currency with every digit; a record written before a merge recorded
  #   them says "not recorded", never 0 (#1506).
  # - An ISIN only the source had is named on the ISIN line and not counted
  #   among the adopted fields; a blank one is none.
  # - Without an ISIN on either side, or with two and no recorded choice, there
  #   is no ISIN line, whatever else a record of an older build holds (#1067,
  #   #1167); a change's date it does not hold as a date is said as stored.
  # - No choice line where the merge had nothing to choose. A merge that
  #   neither moved nor removed a booking had nothing to check, whatever its
  #   kind and however many days it read (#1032).
  test "each figure of a merge is said on its line, in both languages" do
    wrong =
      for {label, german_label, kind, figures, english, german} <- @rows,
          {locale, label, expected} <- [{"en", label, english}, {"de", german_label, german}],
          said <- [in_locale(locale, fn -> line(kind, figures, label) end)],
          said != expected,
          do: {label, figures, said, expected}

    assert wrong == []
  end

  # User story:
  # As the operator comparing two merges,
  # I want the lines in one order,
  # so that I find the same table at the same place.
  #
  # Acceptance criteria:
  # - A merge that changed every table reads the bookings first and the
  #   choice and the check last, in both languages.
  test "the lines keep one order" do
    figures = %{
      "transactions.moved" => 1,
      "transactions.internal_transfer_costs" => nil,
      "transactions.restated" => 1,
      "securities_accounts.repointed" => 1,
      "quotes.moved" => 1,
      "category_assignments.moved" => 1,
      "position_targets.moved" => 1,
      "security_events.moved" => 1,
      "split_events.source" => 1,
      "position_bucket_overrides.carried" => 1,
      "cash_account_buckets.removed" => 1,
      "former_names.appended" => 1,
      "identifier_aliases.reassigned" => 1,
      "identifiers.differences" => 1,
      "rounding_differences" => 1,
      "identifiers.source_isin" => @source_isin,
      "choices.collapse_key_equal" => true,
      "linearity.dates_checked" => 1
    }

    labels = fn ->
      for {label, _words} <- MergeRecords.lines(:security, summary(figures)), do: label
    end

    assert in_locale("en", labels) == [
             "Bookings",
             "Transfer costs",
             "Set balances",
             "Linked depots",
             "Quotes",
             "Classifications",
             "Position targets",
             "Events",
             "Split events",
             "Position buckets",
             "Bucket assignments",
             "Former names",
             "Former ISINs",
             "Master data",
             "Rounding at a split",
             "ISIN",
             "Choice",
             "Check"
           ]

    assert in_locale("de", labels) == [
             "Buchungen",
             "Kosten der Umbuchungen",
             "Gesetzte Salden",
             "Verknüpfte Depots",
             "Kurse",
             "Klassifizierungen",
             "Positionsziele",
             "Termine",
             "Splits",
             "Buckets der Position",
             "Bucket-Zuordnungen",
             "Frühere Namen",
             "Frühere ISINs",
             "Stammdaten",
             "Rundung beim Split",
             "ISIN",
             "Wahl",
             "Prüfung"
           ]
  end

  # User story:
  # As the maintainer adding a figure to the list,
  # I want a test that fails when a figure with a label changes no line,
  # so that a removal reason never hides in the bare "removed", nor a table
  # in no line at all.
  #
  # Acceptance criteria:
  # - Every figure the list has a label for stands in a row of the table
  #   above whose line reads otherwise without it.
  # - But for the figures without a word of their own: two maps, whose
  #   figures the list says one by one, and the two halves of an ISIN change
  #   that its line takes from the target's ISIN and from the former ISIN's
  #   date.
  test "a figure with a label is heard on its line" do
    heard =
      for {label, _german, kind, figures, english, _} <- @rows,
          english not in [nil, "nothing to check"],
          {path, _figure} <- figures,
          in_locale("en", fn -> line(kind, Map.delete(figures, path), label) end) != english,
          uniq: true,
          do: path

    assert Enum.sort(Enum.map(MergeRecords.labelled_paths(), &Enum.join(&1, ".")) -- heard) ==
             ~w(choices.isin_changed_on identifier_aliases.created
                identifier_aliases.created.former_isin transactions.deleted_by_reason)
  end

  # User story (#1032, pick H8.7):
  # As the operator reading back a merge,
  # I want its result in one phrase that names what I would miss: the
  # duplicates I chose, a split collapsed with the target's, the quotes and
  # settings,
  # so that the phrase and the opened lines tell one story.
  #
  # Acceptance criteria:
  # - An account or a depot: the bookings moved and removed; none removed is
  #   left out, none moved is said.
  # - A security: the duplicates and the splits apart, never one total; the
  #   dropped settings are the assignments, targets and position buckets.
  test "a merge's result is one phrase of what it moved and removed" do
    every = %{
      "transactions.moved" => 1,
      "transactions.deleted" => 3,
      "transactions.deleted_by_reason.collapsed_duplicate" => 2,
      "transactions.deleted_by_reason.collapsed_split" => 1,
      "quotes.moved" => 3,
      "category_assignments.dropped" => 1,
      "position_targets.deleted" => 1,
      "position_bucket_overrides.dropped" => 1,
      "position_bucket_overrides.cleared" => 1
    }

    rows = [
      {:cash_account, %{"transactions.moved" => 2}, "2 bookings moved", "2 Buchungen verschoben"},
      {:securities_account, %{"transactions.moved" => 0}, "0 bookings moved",
       "0 Buchungen verschoben"},
      {:cash_account, every, "1 booking moved, 3 removed", "1 Buchung verschoben, 3 entfernt"},
      {:security, %{"transactions.moved" => 1, "quotes.moved" => 1},
       "1 booking moved, 1 quote added", "1 Buchung verschoben, 1 Kurs ergänzt"},
      {:security, every,
       "1 booking moved, 2 duplicates removed, 1 split collapsed, 3 quotes added, 4 settings dropped",
       "1 Buchung verschoben, 2 Duplikate entfernt, 1 Split zusammengelegt, 3 Kurse ergänzt, 4 Einstellungen entfallen"}
    ]

    wrong =
      for {kind, figures, english, german} <- rows,
          {locale, expected} <- [{"en", english}, {"de", german}],
          said <- [
            in_locale(locale, fn -> MergeRecords.result_phrase(kind, summary(figures)) end)
          ],
          said != expected,
          do: {kind, said, expected}

    assert wrong == []
  end

  # User story:
  # As the operator opening the list,
  # I want it to say when it is empty, when it is cut and when a link names a
  # merge it does not show,
  # so that I read neither a missing feature nor a part for the whole
  # (pick G2-A ⑦; UX-DR26).
  #
  # Acceptance criteria:
  # - Nothing merged yet: one sentence naming where a merge starts, and no
  #   list, disclosure or action.
  # - A whole list counts its entries; a cut one says it shows the newest.
  # - A link to a merge past the cut opens the section and says so; a whole
  #   list knows no such merge and says nothing.
  test "the list says when it is empty, cut, or misses the linked merge" do
    record = %{
      id: 7,
      kind: :cash_account,
      date: ~D[2026-09-30],
      source_name: "Tagesgeld",
      target: {:live, %{name: "Girokonto", href: "#account-row-cash-1"}},
      actor: :operator,
      summary: summary(%{"transactions.moved" => 3})
    }

    section = fn assigns ->
      in_locale("de", fn -> render_component(&MergeRecords.section/1, assigns) end)
    end

    empty = section.(records: [])

    assert text(empty, ".empty-state") ==
             "Noch keine Zusammenführung — „Zusammenführen in…“ steht im Zeilenmenü jedes Kontos, Depots und Wertpapiers."

    assert Floki.find(document(empty), "details, table, button") == []

    summary = "[data-role='merge-records-summary']"
    missing = "[data-role='merge-records-focus-missing']"
    open = "details.section-disclosure[open]"

    read = fn assigns ->
      html = section.(assigns)
      {text(html, summary), Floki.find(document(html), open) != [], texts(html, missing)}
    end

    assert read.(records: [record]) == {"1 Eintrag · zuletzt 30.09.2026", false, []}

    assert read.(records: [record], more?: true) ==
             {"die neuesten 1 · zuletzt 30.09.2026", false, []}

    assert read.(records: [record], more?: true, focus: 3) ==
             {"die neuesten 1 · zuletzt 30.09.2026", true,
              ["Die Zusammenführung, die der Link nennt, steht nicht unter den neuesten 1."]}

    assert read.(records: [record], focus: 3) == {"1 Eintrag · zuletzt 30.09.2026", false, []}
    assert read.(records: [record], focus: 7) == {"1 Eintrag · zuletzt 30.09.2026", true, []}
  end

  # User story:
  # As the maintainer adding a merge writer or a manifest key,
  # I want a test that fails when a key the writers emit has no words,
  # so that a raw key never reaches the operator's screen (Sprint 17 V1).
  #
  # Acceptance criteria:
  # - Every key a cash account's, a depot's and a security's merge record
  #   emits, with and without an ISIN that changes, is one the list has a
  #   line for, the four reasons a booking is removed for among them.
  # - Every key the list has a line for is one of theirs, so no line waits
  #   for a figure nothing writes.
  test "every figure the three merges record has its line" do
    %{portfolio: portfolio, cash: cash, depot: depot} = base_world()
    old = cash!(portfolio, "Old savings")
    cash_example!(old, cash)
    for account <- [old, cash], do: stated_balance!(account, "10.00", ~D[2025-09-30])

    second = add_depot(portfolio, cash_name: "Broker cash", depot_name: "Depot 2")

    [heron, kestrel] =
      for name <- ~w(Heron Kestrel), do: create_security!(name: name, ticker: nil)

    depot_example!({second.depot, second.cash}, {depot, cash}, {heron, kestrel})

    [target, source] =
      for isin <- [@target_isin, @source_isin],
          do: create_security!(name: "Osprey", ticker: nil, isin: isin)

    for security <- [target, source] do
      import_trade!("buy", {depot, cash}, security, {"2", "10.00"}, ~D[2025-01-10])
      split_row!(portfolio, security, ~D[2025-03-01], {2, 1})
    end

    [plain_target, plain_source] =
      for _side <- 1..2, do: create_security!(name: "Plover", ticker: nil)

    records = [
      merged!(&Lifecycle.preview_cash_merge/2, &Lifecycle.merge_cash_account/4, old, cash),
      merged!(&Lifecycle.preview_depot_merge/2, &Lifecycle.merge_depot/4, second.depot, depot),
      merged!(&Lifecycle.preview_security_merge/2, &Lifecycle.merge_security/4, source, target),
      merged!(
        &Lifecycle.preview_security_merge/2,
        &Lifecycle.merge_security/4,
        plain_source,
        plain_target
      )
    ]

    recorded =
      for record <- records,
          path <- record.manifest |> Lifecycle.manifest_summary() |> paths(),
          uniq: true,
          do: path

    assert recorded -- MergeRecords.labelled_paths() == []

    assert MergeRecords.labelled_paths() -- recorded == []
  end

  # -- helpers ----------------------------------------------------------------

  defp in_locale(locale, fun), do: Gettext.with_locale(PortfolixirWeb.Gettext, locale, fun)

  # The words `figures` leave on the line of `label`, `nil` without such a line.
  defp line(kind, figures, label),
    do: kind |> MergeRecords.lines(summary(figures)) |> Map.new() |> Map.get(label)

  # A record's figures by their dotted path, each one the list has words for.
  defp summary(figures) do
    Enum.reduce(figures, %{}, fn {path, figure}, summary ->
      keys = String.split(path, ".")
      assert keys in MergeRecords.labelled_paths()
      put_in(summary, Enum.map(keys, &Access.key(&1, %{})), figure)
    end)
  end

  defp merged!(preview, merge, source, target) do
    {:ok, plan} = preview.(source.id, target.id)

    {:ok, record, :applied} =
      merge.(@owner, source.id, target.id, %{
        plan_digest: plan.plan_digest,
        collapse_key_equal: true,
        identity_choice: "adopt_source_isin"
      })

    record
  end

  defp paths(summary) do
    Enum.flat_map(summary, fn
      {key, inner} when is_map(inner) and inner != %{} -> Enum.map(paths(inner), &[key | &1])
      {key, _figure} -> [[key]]
    end)
  end
end
