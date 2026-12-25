defmodule Portfolixir.Imports.UnseenNameProbeTest do
  # ADR-0050 §2's first limit, and the probe its amendment of 2026-10-07
  # builds (#904; risk-tier: import idempotency, ADR-0036): a file's cash
  # account or depot name is **unknown to the stored history** when none of
  # the rows listed under it has a content hash held by a live transaction or
  # a retired hash, while at least one other name of the same file in the
  # same portfolio has such a hit (point 1). The hash layers
  # `reimport_counts` already reads decide the first pass; the amendment of
  # 2026-10-09 (#1195) lets the refined pass release a name whose importable
  # rows the dry run finds all booked on its resolution, and a stopped dry
  # run releases nothing. Names compare as exact strings after trimming
  # surrounding whitespace (point 6, #973).
  #
  # These tests pin the signal itself, for P3 and P4 alone; what the preview
  # does with a name it leaves unknown, end to end, is pinned in
  # `PortfolixirWeb.ImportsUnseenNameLiveTest`.
  #
  # The exports are synthetic Portfolio Performance JSON; every name, amount
  # and identifier is invented.
  use Portfolixir.DataCase, async: true

  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [store_cash!: 2]
  import Portfolixir.WorldFixtures, only: [cash!: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Imports
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount

  @fund %{"name" => "Example Fund", "isin" => isin("XN", 1), "currency" => "EUR"}
  @none %{cash_accounts: [], depots: []}

  defp agent, do: Actor.api_token_rw("synthetic-agent")

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Import target",
        base_currency_code: "EUR"
      })

    %{portfolio: portfolio}
  end

  # What the preview counts: `:first` from the hash layers alone, `:refined`
  # once the dry run has answered.
  defp counts(rows, portfolio, pass \\ :refined) do
    rows
    |> export()
    |> Imports.reimport_counts(portfolio_id: portfolio.id, dry_run: pass == :refined)
  end

  # User story:
  # As the operator who renamed an imported account in Portfolio
  # Performance and dropped its export again,
  # I want the preview to know that no booking was ever imported under the
  # new name, while the file's other names were,
  # so that it can stop the default that would book the account's whole
  # history a second time.
  #
  # Acceptance criteria (amendment points 1, 4 and 6; the signal of P1, P4
  # and P5):
  # - After "Tagesgeld" is renamed "Tagesgeld Extra" in the file (one of its
  #   rows a transfer from "Test-Cash"), "Tagesgeld Extra" is the one name
  #   unknown to the stored history; "Test-Cash" and "Depot Muster", whose
  #   other rows are hash hits, are not. A depot renamed in the file is
  #   unknown the same way.
  # - A file in which every name has a hit names nothing, a new booking among
  #   its rows.
  # - Names compare as exact strings, as resolution and the guard compare them
  #   (#973): another letter case, inner whitespace or Unicode form is another
  #   name; surrounding spaces are trimmed.
  # - The first pass (hash layers alone) and the refined pass say the same:
  #   the refined pass books a renamed name's rows on an account it would
  #   create, so they count new.
  test "a name the stored history never held is unknown, compared as an exact string", %{
    portfolio: portfolio
  } do
    apply!(export(history()), portfolio)
    apply!(export(history(savings: "Café-Konto")), portfolio)
    nfd = :unicode.characters_to_nfd_binary("Café-Konto")
    refute nfd == "Café-Konto"

    for {rows, unknown} <- [
          {history(savings: "Tagesgeld Extra"),
           %{cash_accounts: ["Tagesgeld Extra"], depots: []}},
          {history(depot: "Depot Muster Neu"),
           %{cash_accounts: [], depots: ["Depot Muster Neu"]}},
          {history() ++ [interest("Tagesgeld", "1.40", "2026-03-31")], @none},
          {history(savings: "TAGESGELD"), %{cash_accounts: ["TAGESGELD"], depots: []}},
          {history(savings: "Tages  geld"), %{cash_accounts: ["Tages  geld"], depots: []}},
          {history(savings: nfd), %{cash_accounts: [nfd], depots: []}},
          {history(savings: " Tagesgeld "), @none},
          {history(savings: "Café-Konto"), @none}
        ],
        pass <- [:first, :refined] do
      assert {pass, counts(rows, portfolio, pass).unseen_names} == {pass, unknown}
    end

    renamed = counts(history(savings: "Tagesgeld Extra"), portfolio)
    assert %{hash: 0, retired: 0, new: 3} = renamed.cash_accounts["Tagesgeld Extra"]
    assert %{hash: 2} = renamed.cash_accounts["Test-Cash"]
  end

  # User story:
  # As the operator importing a file for the first time,
  # I want the preview's prefill to stay as it is, also when the file repeats
  # a booking exactly,
  # so that a first import is never mistaken for a file that overlaps the
  # stored history.
  #
  # Acceptance criteria (amendment points 1 and 4; the signal of P3):
  # - A file in which no name has a hit names nothing, on a fresh portfolio
  #   and with accounts of those names created by hand.
  # - A file in which "Test-Cash" repeats one deposit counts that repeat as a
  #   hash hit for the row (what the apply will do) but names no name unknown:
  #   nothing is stored.
  test "a first import names nothing, a repeat inside it included", %{portfolio: portfolio} do
    repeated = history() ++ [deposit("Test-Cash", "2000.00", "2026-01-02")]

    for accounts_by_hand <- [[], ["Test-Cash", "Tagesgeld"]] do
      for name <- accounts_by_hand, do: cash!(portfolio, name)

      assert counts(history(), portfolio).unseen_names == @none
      first = counts(repeated, portfolio)
      assert {first.cash_accounts["Test-Cash"].hash, first.unseen_names} == {1, @none}
    end
  end

  # User story:
  # As the operator whose export holds a booking the import never books (a
  # fee of 0.00) under a name of its own,
  # I want that name not to count as unknown to the stored history,
  # so that a row the apply skips before any name resolves never makes me
  # map an account nothing will be booked on.
  #
  # Acceptance criteria:
  # - The history applied, then dropped again with a fee of 0.00 on
  #   "Spesenkonto" (unimportable: a cash kind without a positive amount),
  #   names no name unknown, in the first pass and the refined one; the row
  #   counts as unimportable under the name.
  # - So does a removal without an amount on "Nebenkonto" whose negative
  #   tax splits a refund off: the refund is skipped with its row.
  test "a name whose only rows are unimportable is not unknown", %{portfolio: portfolio} do
    apply!(export(history()), portfolio)

    refund = %{"type" => "TAX", "amount" => num("-1.00")}

    removal =
      "Nebenkonto"
      |> deposit("0", "2026-02-16", %{"type" => "REMOVAL", "units" => [refund]})
      |> Map.delete("amount")

    fee = deposit("Spesenkonto", "0.00", "2026-02-15", %{"type" => "FEE"})

    for pass <- [:first, :refined] do
      counts = counts(history() ++ [fee, removal], portfolio, pass)

      assert counts.cash_accounts["Spesenkonto"].unimportable == 1
      assert counts.cash_accounts["Nebenkonto"].unimportable == 2
      assert counts.unseen_names == @none
    end
  end

  # User story:
  # As the operator re-importing after a merge removed a booking,
  # I want a name whose only booking is a retired content hash to count as
  # known,
  # so that a merge never makes a file's names look renamed.
  #
  # Acceptance criteria (point 1, "or a retired hash"):
  # - "Festgeld" names only a transfer from "Test-Cash"; after "Festgeld" is
  #   merged into "Test-Cash", that transfer is removed and its hash retired.
  #   Dropping the same file again names no name unknown.
  test "a retired hash is a hit", %{portfolio: portfolio} do
    rows = [
      deposit("Test-Cash", "2000.00", "2026-01-02"),
      transfer("Test-Cash", "Festgeld", "300.00", "2026-01-05")
    ]

    apply!(export(rows), portfolio)
    {source, target} = {named!("Festgeld").id, named!("Test-Cash").id}
    {:ok, plan} = Lifecycle.preview_cash_merge(source, target)
    choice = %{plan_digest: plan.plan_digest, collapse_key_equal: false}
    {:ok, _record, :applied} = Lifecycle.merge_cash_account(agent(), source, target, choice)

    counts = counts(rows, portfolio)

    assert counts.cash_accounts["Festgeld"].retired == 1
    assert counts.unseen_names == @none
  end

  # User story (#1195; ADR-0050 as amended on 2026-10-09, P8 and P9):
  # As the operator who re-drops an export whose rows under one name drifted
  # (a time moved), or who renamed an account in Portfolixir and in
  # Portfolio Performance alike,
  # I want a name whose rows the dry run finds all booked on its resolution
  # to count as known once the dry run answers, and one with a row still to
  # book to stay unknown,
  # so that a drop that would book nothing under the name stops asking, and
  # one that would book something still asks before it lands anywhere.
  #
  # Acceptance criteria (amendment points 1 and 4), "Tagesgeld" renamed
  # "Tagesgeld Extra" in Portfolixir:
  # - The purchase re-exported at 10:30 instead of 10:00: the first pass
  #   (hash layers alone) names "Depot Muster" unknown; the refined pass,
  #   which finds the purchase already booked on Depot Muster against
  #   Test-Cash, names nothing.
  # - The file renamed alike: the first pass names "Tagesgeld Extra"; the
  #   refined pass, which counts its three rows economics, names nothing.
  # - The same with 1.35 EUR of interest on 2026-03-31 added: the refined
  #   pass counts economics 3, new 1, and still names it.
  # - A cash account and a depot whose names stand only where a transfer
  #   arrives: that transfer is new, so the refined pass still names each.
  test "the dry run releases a name whose rows are all booked on its resolution, and no other",
       %{portfolio: portfolio} do
    apply!(export(history()), portfolio)
    rename!("Tagesgeld", "Tagesgeld Extra")

    renamed = history(savings: "Tagesgeld Extra")
    newer = renamed ++ [interest("Tagesgeld Extra", "1.35", "2026-03-31")]
    extra = %{cash_accounts: ["Tagesgeld Extra"], depots: []}
    saved = %{cash_accounts: ["Rücklage"], depots: []}
    second = %{cash_accounts: [], depots: ["Depot Zwei"]}
    to_savings = transfer("Test-Cash", "Rücklage", "300.00", "2026-03-02")
    to_depot = moved("Depot Muster", "Depot Zwei", "4", "2026-03-03")

    for {rows, kind, unknown, booked, new, still_unknown} <- [
          {history(time: "10:30"), :depots, %{cash_accounts: [], depots: ["Depot Muster"]}, 1, 0,
           @none},
          {renamed, :cash_accounts, extra, 3, 0, @none},
          {newer, :cash_accounts, extra, 3, 1, extra},
          {history() ++ [to_savings], :cash_accounts, saved, 0, 1, saved},
          {history() ++ [to_depot], :depots, second, 0, 1, second}
        ] do
      assert counts(rows, portfolio, :first).unseen_names == unknown

      refined = counts(rows, portfolio)
      [name] = unknown[kind]
      assert %{hash: 0, retired: 0, economics: ^booked, new: ^new} = refined[kind][name]
      assert {name, new, refined.unseen_names} == {name, new, still_unknown}
    end
  end

  # User story (#1195; ADR-0050 as amended on 2026-10-09, P7):
  # As the operator who mapped a renamed name onto its old account with
  # "Remember this mapping" ticked,
  # I want the remembered former name to vouch for nothing on its own,
  # so that a name Portfolio Performance has since given to another account
  # is never prefilled onto the wrong one.
  #
  # Acceptance criteria (amendment point 3):
  # - P1's file applied with "Tagesgeld Extra" mapped onto Tagesgeld and
  #   remembered (it inserts nothing). A later export that adds 1.35 EUR of
  #   interest on 2026-03-31 under "Tagesgeld Extra" still names it unknown
  #   after the dry run answers: economics 3, new 1.
  # - P1's file without the new booking is named by the first pass and
  #   released by the refined one.
  test "a former name alone does not make a name known", %{portfolio: portfolio} do
    apply!(export(history()), portfolio)
    tagesgeld = named!("Tagesgeld")
    renamed = history(savings: "Tagesgeld Extra")
    depot = Repo.one!(from(a in SecuritiesAccount, where: a.name == "Depot Muster"))

    {{:ok, _result}, written} =
      attempt(export(renamed), %{
        portfolio: {:existing, portfolio.id},
        cash_accounts: %{
          "Test-Cash" => {:existing, named!("Test-Cash").id},
          "Tagesgeld Extra" => {:existing, tagesgeld.id}
        },
        depots: %{"Depot Muster" => %{target: {:existing, depot.id}, cash: "Test-Cash"}}
      })

    assert written == %{}
    assert Repo.reload!(tagesgeld).former_names == ["Tagesgeld Extra"]

    unknown = %{cash_accounts: ["Tagesgeld Extra"], depots: []}
    refined = counts(renamed ++ [interest("Tagesgeld Extra", "1.35", "2026-03-31")], portfolio)
    assert %{hash: 0, economics: 3, new: 1} = refined.cash_accounts["Tagesgeld Extra"]
    assert refined.unseen_names == unknown

    assert counts(renamed, portfolio, :first).unseen_names == unknown
    assert counts(renamed, portfolio).unseen_names == @none
  end

  # User story (#1195; ADR-0050 as amended on 2026-10-09,
  # point 1):
  # As the operator whose new file name resolves onto the same account as
  # the name its transfer comes from,
  # I want the name to stay unknown after the dry run answers,
  # so that the resolution the probe exists to question is never prefilled
  # on a transfer the import only drops.
  #
  # Acceptance criteria (amendment point 1):
  # - Tagesgeld renamed "Tagesgeld Extra" in Portfolixir (keeping
  #   "Tagesgeld" as a former name); the history re-exported under the old
  #   names plus a transfer of 50.00 EUR from "Tagesgeld Extra" to
  #   "Tagesgeld": the first pass names "Tagesgeld Extra" unknown. The dry
  #   run, which resolves both of its legs onto Tagesgeld, counts the
  #   transfer internal_transfer 1, new 0, and still names it: an internal
  #   transfer is void, not booked. (Mutation: counting an internal
  #   transfer as booked releases the name.)
  test "a name whose rows are internal transfers stays unknown", %{portfolio: portfolio} do
    apply!(export(history()), portfolio)
    assert rename!("Tagesgeld", "Tagesgeld Extra").former_names == ["Tagesgeld"]

    drop = history() ++ [transfer("Tagesgeld Extra", "Tagesgeld", "50.00", "2026-03-02")]
    unknown = %{cash_accounts: ["Tagesgeld Extra"], depots: []}

    assert counts(drop, portfolio, :first).unseen_names == unknown

    refined = counts(drop, portfolio)

    assert %{internal_transfer: 1, economics: 0, new: 0} =
             refined.cash_accounts["Tagesgeld Extra"]

    assert refined.unseen_names == unknown
  end

  # User story (#1195; ADR-0050 as amended on 2026-10-09, P10):
  # As the operator whose file carries a name two of my accounts share from
  # before the name guard,
  # I want a dry run that stops to release nothing,
  # so that a name is never prefilled on counts the apply's own run did not
  # finish.
  #
  # Acceptance criteria (amendment point 2):
  # - P8's drifted drop with a new deposit of 300.00 EUR under "Festgeld",
  #   which two accounts carry: the dry run stops, the counts stay on the
  #   hash layers (the purchase counts new, not economics), and both
  #   "Festgeld" and "Depot Muster" stay unknown.
  test "a stopped dry run releases nothing", %{portfolio: portfolio} do
    apply!(export(history()), portfolio)
    store_cash!(portfolio, "Festgeld")
    store_cash!(portfolio, "Festgeld")

    drop = history(time: "10:30") ++ [deposit("Festgeld", "300.00", "2026-03-02")]
    refined = counts(drop, portfolio)

    assert %{economics: 0, new: 1} = refined.depots["Depot Muster"]
    assert refined.unseen_names == %{cash_accounts: ["Festgeld"], depots: ["Depot Muster"]}
  end

  # --- the exports ---------------------------------------------------------------

  # The history the instance imported: Test-Cash, Tagesgeld and Depot
  # Muster. `drift` renames one of the last two as Portfolio Performance
  # would export it after a rename; its `time` moves the purchase, as a
  # drifted re-export does.
  defp history(drift \\ []) do
    savings = Keyword.get(drift, :savings, "Tagesgeld")
    depot = Keyword.get(drift, :depot, "Depot Muster")
    time = Keyword.get(drift, :time, "10:00")

    [
      deposit("Test-Cash", "2000.00", "2026-01-02"),
      transfer("Test-Cash", savings, "500.00", "2026-01-05"),
      purchase({depot, "Test-Cash"}, @fund, {"10", "1000.00"}, "2026-01-15", %{"time" => time}),
      interest(savings, "1.25", "2026-01-31"),
      interest(savings, "1.30", "2026-02-28")
    ]
  end

  defp transfer(from, to, amount, date),
    do: deposit(from, amount, date, %{"type" => "CASH_TRANSFER", "otherAccount" => to})

  defp moved(from, to, shares, date) do
    %{
      "type" => "SECURITY_TRANSFER",
      "portfolio" => from,
      "otherPortfolio" => to,
      "date" => date,
      "currency" => "EUR",
      "shares" => num(shares),
      "security" => @fund
    }
  end

  defp export(rows), do: parse!(json(rows))

  # --- the world -------------------------------------------------------------

  defp named!(name), do: Repo.one!(from(a in CashAccount, where: a.name == ^name))

  defp rename!(name, new) do
    {:ok, account} = Portfolios.update_cash_account(agent(), named!(name), %{name: new})
    account
  end
end
