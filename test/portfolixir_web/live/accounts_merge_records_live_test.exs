defmodule PortfolixirWeb.AccountsMergeRecordsLiveTest do
  # ADR-0050 §12's human view (Sprint 17 V1; board
  # ux-design-2026-10-01/02-merge-records, pick G2-A): the merge records as a
  # collapsed section at the end of Accounts & depots, every kind in one
  # list, newest first, read-only. The words of each line are
  # portfolio_accounts/merge_records_test.exs. Every name, identifier, amount
  # and date is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest, only: [has_element?: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      cash!: 2,
      cash_transfer!: 5,
      create_security!: 1,
      deposit!: 3,
      depot!: 3,
      put_quote!: 3
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, node!: 2, open: 2, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.Format

  @agent Actor.api_token_rw("synthetic")
  @owner Actor.owner_ui()

  setup do
    world = base_world(name: "Main", cash_name: "Checking", depot_name: "Depot 1")
    Map.put(world, :today, Format.date(Clock.today(), "de"))
  end

  # User story:
  # As the operator who merged accounts, depots and securities over weeks,
  # I want one list of every merge at the end of Accounts & depots, newest
  # first, saying when, what kind, what went into what, what it did and
  # who ran it, and on a phone each as a two-line row,
  # so that I can read back what the merges did without asking the agent
  # (ADR-0050 §12; pick G2-A).
  #
  # Acceptance criteria:
  # - A section "Zusammenführungen" after the accounts table and before the
  #   compatibility records, its list collapsed under "N Einträge · zuletzt
  #   <date>".
  # - One table for all three kinds, newest first: the date, the kind, the
  #   source → the target (a link), the result in the confirmation's own
  #   words, and "Operator" or "Agent".
  # - Beside it one phone row per merge in the same order: the pair as the
  #   name line, "date · kind · by" as the identifier line, and the same
  #   result (UX-DR27).
  # - Read-only: no button, no form and no undo wording in the section.
  test "lists every merge newest first in one collapsed section", ctx do
    %{portfolio: portfolio, cash: checking, depot: depot} = ctx
    [old, savings] = for name <- ["Savings (old)", "Savings"], do: cash!(portfolio, name)

    for {amount, day} <- [{"100.00", 5}, {"40.00", 6}],
        do: deposit!(%{ctx | cash: old}, amount, Date.new!(2026, 1, day))

    cash_merge = merged!(@agent, :cash, old, savings)
    depot_merge = merged!(@owner, :depot, depot!(portfolio, checking, "Depot 2 (old)"), depot)

    [target, source] =
      for {name, isin} <- [
            {"Alder Creek Timber Fund", "XM0000001011"},
            {"Alder Creek Timber Fund Class B", "XM0000001029"}
          ],
          do: create_security!(name: name, ticker: nil, isin: isin)

    buy!(ctx, source, quantity: "2", price: "10.00", date: ~D[2026-02-02])
    put_quote!(source, ~D[2026-02-02], "10.00")
    security_merge = merged!(@agent, :security, source, target)

    view = open(ctx.conn, "/portfolios?locale=de")

    ids = view |> document() |> Floki.find("[id]") |> Floki.attribute("id")
    order = ["accounts-panel", "merge-records", "portfolio-admin"]
    assert Enum.filter(ids, &(&1 in order)) == order

    section = section(view)
    assert text(section, "h2") =~ "Zusammenführungen"
    assert attribute(section, "details.section-disclosure", "open") == nil

    assert text(section, "[data-role='merge-records-summary']") ==
             "3 Einträge · zuletzt #{ctx.today}"

    result = ".merge-manifest > summary"

    moved = [
      "1 Buchung verschoben, 1 Kurs ergänzt",
      "0 Buchungen verschoben",
      "2 Buchungen verschoben"
    ]

    rows = Floki.find(section, ".merge-records-table tbody tr")

    assert Enum.map(rows, fn row ->
             {Floki.attribute(row, "data-merge"), text(row, ".cell-date"),
              text(row, ".cell-kind"), text(row, ".merge-record__source"),
              text(row, "a.merge-record__target"),
              attribute(row, "a.merge-record__target", "href"), text(row, ".cell-actor")}
           end) == [
             {["#{security_merge.id}"], ctx.today, "Wertpapier", source.name, target.name,
              "/securities/#{target.id}", "Agent"},
             {["#{depot_merge.id}"], ctx.today, "Depot", "Depot 2 (old)", "Depot 1",
              "#account-row-depot-#{depot.id}", "Operator"},
             {["#{cash_merge.id}"], ctx.today, "Verrechnungskonto", "Savings (old)", "Savings",
              "#account-row-cash-#{savings.id}", "Agent"}
           ]

    assert Enum.map(rows, &text(&1, result)) == moved

    phone_rows = Floki.find(section, "ul.merge-records__rows > li.phone-row")

    assert Enum.map(phone_rows, fn row ->
             {Floki.attribute(row, "data-merge"), text(row, ".phone-row__ids"), text(row, result)}
           end) == [
             {["#{security_merge.id}"], "#{ctx.today} · Wertpapier · Agent", Enum.at(moved, 0)},
             {["#{depot_merge.id}"], "#{ctx.today} · Depot · Operator", Enum.at(moved, 1)},
             {["#{cash_merge.id}"], "#{ctx.today} · Verrechnungskonto · Agent", Enum.at(moved, 2)}
           ]

    assert phone_rows |> List.last() |> text(".phone-row__name") =~
             ~r/^Savings \(old\) →? ?in Savings$/

    # Read-only (ADR-0050 §12): nothing in the section writes, and nothing
    # suggests a merge can be taken back.
    assert Floki.find(section, "button, form") == []
    refute Floki.text(section) =~ ~r/rückgängig|undo/i
  end

  # User story:
  # As the operator reading what a merge did,
  # I want its result to open into the count per table, the choice I made
  # and the check the merge passed, in words,
  # so that "2 removed" says what was removed and why (pick G2-A ③).
  #
  # Acceptance criteria:
  # - The result's summary is the confirmation's phrase; the removed
  #   bookings are named per reason in the disclosure.
  # - Each table with a figure other than zero is a line with a fixed
  #   German label; the choice and the check are lines of their own, and no
  #   other line, so no manifest key, reaches the screen.
  test "a result opens into the counts per table, the choice and the check", ctx do
    old = cash!(ctx.portfolio, "Savings (old)")
    for cash <- [old, ctx.cash], do: deposit!(%{ctx | cash: cash}, "50.00", ~D[2026-03-02])
    deposit!(%{ctx | cash: old}, "70.00", ~D[2026-03-03])
    cash_transfer!(ctx, old, ctx.cash, "20.00", ~D[2026-03-04])
    merged!(@owner, :cash, old, ctx.cash)

    row =
      ctx.conn
      |> open("/portfolios?locale=de")
      |> section()
      |> node!(".merge-records-table tbody tr")

    assert text(row, ".merge-manifest > summary") == "1 Buchung verschoben, 2 entfernt"

    lines =
      Enum.zip(
        texts(row, ".merge-manifest__counts dt"),
        texts(row, ".merge-manifest__counts dd")
      )

    assert lines == [
             {"Buchungen", "1 verschoben · 1 Duplikat entfernt · 1 interne Umbuchung entfallen"},
             {"Frühere Namen", "1 übernommen"},
             {"Wahl", "gleiche Buchungen: als Duplikate entfernt"},
             {"Prüfung", "Saldo an 4 Tagen bestätigt"}
           ]
  end

  # User story:
  # As the operator whose earlier merge target was merged on or deleted,
  # I want the row to say where the bookings live now, or that the target is
  # gone,
  # so that a merge chain never ends at a name the page no longer shows
  # (pick G2-A ⑥).
  #
  # Acceptance criteria:
  # - A target a later merge took away: its recorded name, muted, and
  #   "jetzt in <survivor>" linking the live end of the chain.
  # - A target deleted since: "ein inzwischen gelöschtes Depot", no link.
  test "a later merge reads 'now in', a deleted target names its kind", ctx do
    %{portfolio: portfolio} = ctx

    [old, savings, reserve] =
      for name <- ["Savings (old)", "Savings", "Reserve"], do: cash!(portfolio, name)

    first = merged!(@owner, :cash, old, savings)
    merged!(@owner, :cash, savings, reserve)

    [depot_3, depot_4] = for n <- 3..4, do: depot!(portfolio, ctx.cash, "Depot #{n}")
    gone = merged!(@owner, :depot, depot_3, depot_4)
    survivor = Portfolios.get_securities_account(depot_4.id)
    {:ok, _deleted} = Portfolios.delete_securities_account(@owner, survivor)

    section = ctx.conn |> open("/portfolios?locale=de") |> section()

    chained = node!(section, ".merge-records-table tr[data-merge='#{first.id}']")
    assert text(chained, ".merge-record__target") == "Savings"
    assert Floki.find(chained, "a.merge-record__target") == []
    assert text(chained, ".merge-record__later") == "jetzt in Reserve"

    assert attribute(chained, ".merge-record__later a", "href") ==
             "#account-row-cash-#{reserve.id}"

    deleted = node!(section, ".merge-records-table tr[data-merge='#{gone.id}']")
    assert text(deleted, ".merge-record__target--deleted") == "ein inzwischen gelöschtes Depot"
    assert Floki.find(deleted, "a") == []
  end

  # User story:
  # As the operator looking at an account that absorbed another,
  # I want the date in its "merged from" line to take me to that merge's
  # record,
  # so that the survivor's line and the list are one reading (pick G2-A ⑤,
  # replacing G13.1's "the line links nothing").
  #
  # Acceptance criteria:
  # - The date in "zusammengeführt aus … · <date>" links
  #   /portfolios?merge=<record id>#merge-records.
  # - That URL renders the section open and that record's result open, no
  #   other, and names the record to the hook that brings it into view
  #   (measured in test/browser/merge_dialogs_test.exs).
  test "the survivor's date opens its record in the list", ctx do
    [old, savings, fixed, reserve] =
      for name <- ["Savings (old)", "Savings", "Fixed deposit", "Reserve"],
          do: cash!(ctx.portfolio, name)

    record = merged!(@owner, :cash, old, savings)
    merged!(@owner, :cash, fixed, reserve)

    view = open(ctx.conn, "/portfolios?locale=de")
    link = "#account-row-cash-#{savings.id} [data-role='account-merged-link']"
    assert has_element?(view, link, ctx.today)
    assert attribute(view, link, "href") == "/portfolios?merge=#{record.id}#merge-records"

    section = ctx.conn |> open("/portfolios?locale=de&merge=#{record.id}") |> section()
    assert Floki.attribute(section, "phx-hook") == ["MergeFocus"]
    assert Floki.attribute(section, "data-focus") == ["#{record.id}"]
    assert attribute(section, "details.section-disclosure", "open") != nil

    assert section
           |> Floki.find("[data-merge]")
           |> Enum.filter(&(Floki.find(&1, "details.merge-manifest[open]") != []))
           |> Floki.attribute("data-merge")
           |> Enum.uniq() == ["#{record.id}"]
  end

  # -- helpers ----------------------------------------------------------------

  defp section(view), do: node!(view, "#merge-records")

  # The merge as each context call makes it, equal bookings removed and the
  # target's ISIN kept.
  defp merged!(actor, kind, source, target) do
    {preview, merge} =
      case kind do
        :cash -> {&Lifecycle.preview_cash_merge/2, &Lifecycle.merge_cash_account/4}
        :depot -> {&Lifecycle.preview_depot_merge/2, &Lifecycle.merge_depot/4}
        :security -> {&Lifecycle.preview_security_merge/2, &Lifecycle.merge_security/4}
      end

    {:ok, plan} = preview.(source.id, target.id)

    {:ok, record, :applied} =
      merge.(actor, source.id, target.id, %{
        plan_digest: plan.plan_digest,
        collapse_key_equal: true,
        identity_choice: "keep_target_isin"
      })

    record
  end
end
