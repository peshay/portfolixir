defmodule Portfolixir.Imports.CashCorrectionTest do
  # Risk-tier: money and import idempotency (ADR-0036; ADR-0053 §6 and its
  # amendments' A6 and A10 to A12). A booking an import stored under an older
  # reading of its row keeps its content hash, so a re-drop of the file books
  # nothing. The correction finds those bookings with the file, lists each
  # whose stored cash or price differs from what the row books today, and
  # rewrites them through a confirm of its own.
  #
  # `old_reading/1` rebuilds what the importer booked before ADR-0053: each
  # row's whole cash cell, a JSON trade's price read from it, and the refund
  # split off the row beside it. Every name and amount is synthetic; the
  # K-numbers are the ADR's worked examples.
  #
  # One file for the list and the confirm: a case reads the lines a file
  # brings and then what confirming exactly those writes, with one set of
  # readers, so a cut between the two would cut the cases.
  #
  # async: false: other import tests use the same ISINs, and two inserts of
  # one ISIN wait for each other.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [capture_queries: 1, entries_since: 1, journal_mark: 0]
  import Portfolixir.PPExport
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [add_depot: 2, create_security!: 1, portfolio!: 1, put_rate!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Derived
  alias Portfolixir.Derived.DataVersion
  alias Portfolixir.Fx
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Correction.Item
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.SettlementGuard
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios

  @arbolia %{"name" => "Arbolia Inc.", "isin" => "USEXMPL10014", "currency" => "EUR"}
  @accounts {"Test-Depot", "Test-Cash"}
  @larkspur "Larkspur Rail AG 4,00 % Anleihe 2031"
  @wrenfield "Wrenfield Gardens AG 5,00 % Anleihe 2030"

  defp cash_in(date, amount), do: deposit("Test-Cash", amount, date)

  defp bought(date, shares, amount),
    do: purchase(@accounts, @arbolia, {shares, amount}, date, %{"time" => "10:00"})

  # K9's sale of 10: a fee of 5.00 and a tax refund of 25.00 inside the row.
  defp sold(date, time, amount, units \\ [{"FEE", "5.00"}, {"TAX", "-25.00"}]) do
    units = for {type, amount} <- units, do: %{"type" => type, "amount" => num(amount)}

    purchase(@accounts, @arbolia, {"10", amount}, date, %{
      "type" => "SALE",
      "time" => time,
      "units" => units
    })
  end

  defp dividend(date, amount),
    do: Map.merge(cash_in(date, amount), %{"type" => "DIVIDEND", "security" => @arbolia})

  # A history whose one refund-carrying sale, at `time`, today's reading
  # books at 95.00 and 10.00 a share, the older one at 120.00 and 12.50.
  defp one_sale(time) do
    parse!(
      json([
        cash_in("2026-03-02", "1100.00"),
        bought("2026-03-03", "10", "100.00"),
        sold("2026-06-15", time, "120.00")
      ])
    )
  end

  @one_sale_line {3, "120", "95", "-25", [gross_amount: {"120", "95"}, price: {"12.5", "10"}]}

  # A sale of a USD security through a EUR account: its settlement legs
  # follow its cash (ADR-0015, ADR-0033).
  defp cross_currency do
    security = %{"name" => "Harborline Freight Inc", "currency" => "USD"}
    accounts = {"FX-Depot", "FX-Cash"}
    sale = sold("2026-03-16", "15:30", "120.00")

    parse!(
      json([
        deposit("FX-Cash", "1000.00", "2026-01-02"),
        purchase(accounts, security, {"10", "100.00"}, "2026-01-15", %{"time" => "10:00"}),
        %{sale | "security" => security, "account" => "FX-Cash", "portfolio" => "FX-Depot"}
      ])
    )
  end

  # `preview` with the rows it refuses among its entries, as an importer that
  # did not refuse them yet read the file.
  defp with_refused(%Preview{entries: entries, refused_credits: refused} = preview) do
    all = Enum.sort_by(entries ++ Enum.map(refused, & &1.entry), & &1.source_row)
    %{preview | entries: all, refused_credits: [], errors: []}
  end

  defp listed(%Preview{} = preview, %{id: id}),
    do: Imports.cash_corrections(preview, portfolio_id: id)

  defp correct!(%Preview{} = preview, %{id: id}) do
    assert {:ok, corrected} =
             Imports.correct_cash(Imports.correction_actor(), preview, portfolio_id: id)

    corrected
  end

  # Each listed booking as {row, its cash effect as stored, as the file
  # states it, their difference, the fields the confirm changes}.
  defp lines(items) do
    for %Item{} = item <- items do
      {item.row, digits(item.booked), digits(item.stated), digits(item.difference), changes(item)}
    end
  end

  defp changes(%Item{changes: changes, transaction: stored}) do
    for {field, new} <- Enum.sort(changes),
        do: {field, {digits(Map.fetch!(stored, field)), digits(new)}}
  end

  defp states(items), do: Enum.map(items, &{&1.row, &1.state})

  # A line's cash accounts, each as {stored, as the file states it, difference}.
  defp per_account(%Item{accounts: accounts}) do
    Map.new(accounts, fn %{account: %{name: name}, booked: booked, stated: stated, delta: delta} ->
      {name, {digits(booked), digits(stated), digits(delta)}}
    end)
  end

  # What `fun` changed in the stored bookings, of every field but the
  # timestamps: {from, to} by booking and field. No booking comes or goes.
  @fields Transaction.__schema__(:fields) -- [:inserted_at, :updated_at]

  defp written(fun) do
    stored = fn -> Map.new(Repo.all(Transaction), &{&1.id, Map.take(&1, @fields)}) end
    before = stored.()
    fun.()
    after_ = stored.()
    assert Map.keys(after_) == Map.keys(before)

    for {id, row} <- before,
        changed = for({field, old} <- row, old != after_[id][field], do: field),
        changed != [],
        into: %{},
        do: {id, for(f <- Enum.sort(changed), do: {f, {digits(row[f]), digits(after_[id][f])}})}
  end

  defp balances(portfolio) do
    names = Map.new(Portfolios.list_cash_accounts(), &{&1.id, &1.name})

    for {id, balance} <- Ledger.cash_balances(portfolio_id: portfolio.id),
        into: %{},
        do: {names[id], digits(balance)}
  end

  defp booking(portfolio, kind) do
    portfolio.id
    |> Ledger.list_transactions_for_portfolio()
    |> Enum.find(&(&1.type == kind))
  end

  defp edit!(%Transaction{} = booking, attrs, actor \\ Actor.owner_ui()) do
    {:ok, edited} = Ledger.update_transaction(actor, booking, attrs)
    edited
  end

  # Four files as {name, body, balances under the older reading, the lines a
  # re-drop lists, their sum per account, balances under today's reading}.
  # Not listed: a split-off refund, a row without units, a row that moves no
  # cash, and row 18 of hash_pin.csv, which has no Gesamtpreis.
  defp files do
    converter =
      csv([
        "2023-03-01;Einlage;;;;1.100,00;;;;Test-Cash;;;",
        "2023-03-04 10:01:00;Kauf;Arbolia Inc.;10;10,00;100,00;;;;Test-Depot;Test-Cash;;",
        "2023-06-14 15:30:00;Verkauf;Arbolia Inc.;10;10,00;120,00;5,00;-25,00;;" <>
          "Test-Depot;Test-Cash;;"
      ])

    [
      {"hash_pin.csv", fixture!("hash_pin.csv"),
       %{"Pin-Cash" => "8098.59", "Pin-Cash-2" => "700"},
       [
         {3, "-1500", "-1503.5", "-3.5", [gross_amount: {"1500", "1503.5"}]},
         {4, "11.54", "9.13", "-2.41", [gross_amount: {"11.54", "9.13"}]},
         {6, "10", "9.5", "-0.5", [gross_amount: {"10", "9.5"}]},
         {7, "725.8", "711.3", "-14.5", [gross_amount: {"725.8", "711.3"}]},
         {17, "5.75", "4.55", "-1.2", [gross_amount: {"5.75", "4.55"}]}
       ], %{"Pin-Cash" => "-22.11"}, %{"Pin-Cash" => "8076.48", "Pin-Cash-2" => "700"}},
      {"converter.csv", converter, %{"Test-Cash" => "1145"},
       [{4, "120", "95", "-25", [gross_amount: {"120", "95"}]}], %{"Test-Cash" => "-25"},
       %{"Test-Cash" => "1120"}},
      {"sale_with_negative_tax.json", fixture!("sale_with_negative_tax.json"),
       %{"Test-Cash" => "1145"}, [@one_sale_line], %{"Test-Cash" => "-25"},
       %{"Test-Cash" => "1120"}},
      {"sample_with_negative_tax.json", fixture!("sample_with_negative_tax.json"),
       %{"Test-Cash" => "181.5"},
       [{1, "181.49", "181.48", "-0.01", [gross_amount: {"181.49", "181.48"}]}],
       %{"Test-Cash" => "-0.01"}, %{"Test-Cash" => "181.49"}}
    ]
  end

  # User story (ADR-0053 §6, A1, A2, A6; K7, K8, K15):
  # As the operator whose instance imported a file while the importer booked
  # a row's whole amount as its cash and a refund split off it once more,
  # I want a re-drop to list each booking that differs from the file, and a
  # confirm that rewrites those,
  # so that I see what is off before anything is written, and every balance
  # is then the one Portfolio Performance shows, the old amount in the journal.
  #
  # Acceptance criteria:
  # - A trade's price is among the changes for a JSON file, which has no
  #   price of its own; a CSV row's price is its Kurs and stays.
  # - The ordinary apply of the file writes nothing and leaves the list.
  # - The confirm writes the listed fields and nothing else, no id and no
  #   content hash; each booking leaves one journal entry of the operator's,
  #   labelled "import correction", with its figures before and after; the
  #   portfolio's derived values are invalidated (ADR-0039).
  # - A second drop lists nothing.
  test "a file stored under the older reading is listed, and its confirm writes what was listed" do
    for {name, body, older, lines, total, corrected} <- files() do
      preview = parse!(body, name)
      portfolio = portfolio!(name)
      apply!(old_reading(preview), portfolio)
      assert {name, balances(portfolio)} == {name, older}

      items = listed(preview, portfolio)
      assert {name, lines(items)} == {name, lines}
      assert {name, sum_per_account(items)} == {name, total}

      assert {name, written(fn -> redrop!(preview, portfolio) end)} == {name, %{}}
      assert {name, lines(listed(preview, portfolio))} == {name, lines}

      mark = journal_mark()
      version = derived_version(portfolio)
      written = written(fn -> correct!(preview, portfolio) end)

      assert {name, written} == {name, Map.new(items, &{&1.transaction.id, changes(&1)})}
      assert {name, journaled(mark)} == {name, written}
      assert {name, balances(portfolio)} == {name, corrected}
      assert derived_version(portfolio) > version
      assert {name, listed(preview, portfolio)} == {name, []}
    end
  end

  defp sum_per_account(items) do
    items
    |> Enum.flat_map(& &1.accounts)
    |> Enum.group_by(& &1.account.name, & &1.delta)
    |> Map.new(fn {name, deltas} -> {name, digits(Enum.reduce(deltas, &Decimal.add/2))} end)
  end

  defp derived_version(portfolio),
    do: Derived.current_version(DataVersion.portfolio_basis(portfolio.id))

  # The confirm's journal entries as `written/1` answers what it wrote.
  defp journaled(mark) do
    for entry <- entries_since(mark), into: %{} do
      assert {entry.resource_type, entry.operation} == {"transaction", :update}
      assert {entry.actor_type, entry.actor_label} == {:owner_ui, "import correction"}
      number = &(&1 && digits(Decimal.new(&1)))

      changed =
        for field <- [:gross_amount, :price],
            {old, new} = {entry.before["#{field}"], entry.after["#{field}"]},
            old != new,
            do: {field, {number.(old), number.(new)}}

      {String.to_integer(entry.resource_id), changed}
    end
  end

  # User story (ADR-0053 §6, K8, UX-DR2):
  # As the operator re-dropping a file whose bookings all agree with it, or
  # dropping one for the first time,
  # I want nothing listed and nothing written,
  # so that the preview shows no correction and no all-clear either.
  test "nothing is listed for a file whose bookings agree with it, or that was never imported" do
    never = portfolio!("Never imported")

    for {name, body, _older, _lines, _total, today} <- files() do
      preview = parse!(body, name)
      portfolio = portfolio!(name)
      apply!(preview, portfolio)
      assert {name, balances(portfolio)} == {name, today}

      assert {name, listed(preview, portfolio)} == {name, []}
      assert {name, listed(preview, never)} == {name, []}
      assert {name, listed(preview, %{id: nil})} == {name, []}

      assert {name, written(fn -> redrop!(preview, portfolio) end)} == {name, %{}}
      assert {name, written(fn -> correct!(preview, portfolio) end)} == {name, %{}}
    end
  end

  # User story (ADR-0053 §6; K15, ADR-0015):
  # As the operator whose corrected sale settled a USD security through a
  # EUR account,
  # I want its settlement legs listed and rewritten with its cash,
  # so that the settlement guard holds in the same write.
  #
  # Acceptance criteria:
  # - Stored legs 125.00 EUR = 156.25 USD, read off the older cash and the
  #   fee; the file's cash gives 100.00 EUR = 125.00 USD, both at the stored
  #   hub rate of 1.25 USD.
  test "a cross-currency trade's settlement legs are listed and rewritten with its cash" do
    put_rate!("USD", ~D[2026-01-01], "1.25")
    portfolio = portfolio!("Cross-currency")
    apply!(old_reading(cross_currency()), portfolio)

    rewritten = [
      gross_amount: {"120", "95"},
      price: {"12.5", "10"},
      security_amount: {"156.25", "125"},
      settlement_amount: {"125", "100"}
    ]

    assert [%Item{transaction: %{id: id}} = sale] = listed(cross_currency(), portfolio)

    assert lines([sale]) ==
             [{3, "120", "95", "-25", rewritten ++ [settlement_fx_rate: {"0.8", "0.8"}]}]

    assert written(fn -> correct!(cross_currency(), portfolio) end) == %{id => rewritten}
    assert SettlementGuard.violations() == []
    assert balances(portfolio) == %{"FX-Cash" => "1020"}
  end

  # User story (ADR-0053 §6, ADR-0033 requirement 4):
  # As the operator correcting a cross-currency trade whose hub rate is
  # another than at its import, or no longer stored,
  # I want its legs converted at the hub rate stored for its day, and at the
  # rate the trade stores only without one,
  # so that the correction neither guesses a rate nor leaves the legs
  # disagreeing with the cash.
  test "a cross-currency trade's legs follow the stored hub rate, else the trade's own" do
    put_rate!("USD", ~D[2026-01-01], "1.25")
    portfolio = portfolio!("Another hub rate, or none")
    apply!(old_reading(cross_currency()), portfolio)

    for {hub_rate, change, security_amount, rate} <- [
          {"one of its day, stored since", fn -> put_rate!("USD", ~D[2026-03-16], "1.60") end,
           "160", "0.625"},
          {"none any more", fn -> Repo.delete_all(Fx.ExchangeRate) end, "125", "0.8"}
        ] do
      change.()
      assert [%Item{changes: changes}] = listed(cross_currency(), portfolio)

      legs = Enum.map([:settlement_amount, :security_amount, :settlement_fx_rate], &changes[&1])
      assert {hub_rate, Enum.map(legs, &digits/1)} == {hub_rate, ["100", security_amount, rate]}
    end
  end

  # User story (ADR-0053 §6 and A11, ADR-0033 requirement 4):
  # As the operator who gave an imported cross-currency sale a settlement
  # amount by hand, where no hub rate was ever stored,
  # I want the sale left as I made it, and its line to show the settlement
  # the file's cash gives without a rate,
  # so that no native leg is invented.
  test "a hand-set settlement without a rate stays, and its line guesses no rate" do
    portfolio = portfolio!("Settlement without a rate")
    apply!(old_reading(cross_currency()), portfolio)
    sale = booking(portfolio, "sell")
    assert sale.settlement_amount == nil
    edit!(sale, %{settlement_amount: "125.00"})

    assert [%Item{state: :edited} = line] = listed(cross_currency(), portfolio)

    assert changes(line) == [
             gross_amount: {"120", "95"},
             price: {"12.5", "10"},
             settlement_amount: {"125", "100"}
           ]

    assert written(fn -> correct!(cross_currency(), portfolio) end) == %{}
  end

  # User story (ADR-0053 A1, A6):
  # As the operator who has since deleted by hand the refund split off a
  # sale stored under the older reading,
  # I want the correction not to list the sale,
  # so that it never takes out a refund the account no longer holds.
  test "a refund-carrying row whose refund is no longer stored is not listed" do
    portfolio = portfolio!("Refund deleted by hand")
    apply!(old_reading(one_sale("15:30")), portfolio)
    assert lines(listed(one_sale("15:30"), portfolio)) == [@one_sale_line]

    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), booking(portfolio, "tax_refund"))
    assert balances(portfolio) == %{"Test-Cash" => "1120"}

    assert listed(one_sale("15:30"), portfolio) == []
    assert written(fn -> correct!(one_sale("15:30"), portfolio) end) == %{}
  end

  # User story (ADR-0053 A2, A6, A11):
  # As the operator whose JSON sale's stored cash differs from the file while
  # its price agrees,
  # I want its correction to rewrite only what differs, and a cash I changed
  # by hand to stay as I made it.
  #
  # Acceptance criteria:
  # - The sale is set from 95.00 to 95.05, as far as the stored figures allow
  #   a stated cash (ADR-0053's amendment of 2026-11-02).
  # - Set by the operator it reads edited, and the confirm leaves it; set by
  #   the importer's own actor, a stand-in for a state no one else touched,
  #   the confirm writes the cash alone.
  test "a JSON sale whose price agrees lists its cash alone" do
    for {actor, state, writes} <- [
          {Actor.owner_ui(), :edited, []},
          {Actor.import_session(), :confirm, [gross_amount: {"95.05", "95"}]}
        ] do
      portfolio = portfolio!("Set by #{actor.type}")
      apply_beside!(one_sale("15:30"), portfolio)
      %{id: id} = portfolio |> booking("sell") |> edit!(%{gross_amount: "95.05"}, actor)

      items = listed(one_sale("15:30"), portfolio)
      assert {actor.type, states(items)} == {actor.type, [{3, state}]}
      assert lines(items) == [{3, "95.05", "95", "-0.05", [gross_amount: {"95.05", "95"}]}]

      written = written(fn -> correct!(one_sale("15:30"), portfolio) end)
      assert {actor.type, Map.get(written, id, [])} == {actor.type, writes}
    end
  end

  # User story (ADR-0053 §6, #1371):
  # As the operator whose instance holds a sale stored without its cash,
  # before a trade had to state it,
  # I want it corrected to the file's cash,
  # so that the confirm does not stop at a booking that states none.
  test "a sale stored without its cash is corrected to the file's cash" do
    portfolio = portfolio!("Sale without its cash")
    apply!(one_sale("15:30"), portfolio)
    %{id: id} = portfolio |> booking("sell") |> overwrite!(gross_amount: nil)

    assert [%Item{state: :confirm} = line] = listed(one_sale("15:30"), portfolio)
    assert changes(line) == [gross_amount: {nil, "95"}]

    assert written(fn -> correct!(one_sale("15:30"), portfolio) end) ==
             %{id => [gross_amount: {nil, "95"}]}
  end

  # User story (ADR-0053 §6):
  # As the operator dropping a file whose every row the preview refuses, or
  # confirming a correction before any portfolio exists,
  # I want nothing listed and nothing corrected,
  # so that an empty file or a fresh instance never errs.
  test "a file with no entries lists nothing, and no portfolio corrects nothing" do
    assert Imports.correct_cash(Imports.correction_actor(), one_sale("15:30")) == {:ok, []}

    refused =
      preview!(
        csv([
          "2024-06-14 15:30:00;Verkauf;Arbolia Inc.;100;0,01;1,00;5,90;-25,00;20,10;" <>
            "Test-Depot;Test-Cash;;"
        ])
      )

    assert %Preview{entries: [], errors: [_refusal]} = refused
    assert listed(refused, portfolio!("Nothing to list")) == []
  end

  # User story (#1193, #1188, #1177; ADR-0053 A5, A8 to A10; K19, K20):
  # As the operator whose instance imported a row before the importer refused
  # it (a sale its refund leaves nothing of, a transfer with a refund, a sale
  # with a refunded fee),
  # I want the re-drop to list it per cash account, stored against the file,
  # with the rule that refuses it and no confirm,
  # so that I put it right by hand and no write the ledger would refuse is
  # ever offered.
  #
  # Acceptance criteria:
  # - A row whose every account agrees with the file is not listed.
  # - Its row error says that it is already imported, and points to the list
  #   where the list has it.
  # - The confirm writes nothing.
  test "a stored booking whose row the preview now refuses is listed without a confirm" do
    # The fee of 5.00 and its refund of 2.00 are booked as fees of 7.00.
    refunded_fee = fn units ->
      json([
        cash_in("2026-04-01", "1000.00"),
        bought("2026-04-02", "10", "100.00"),
        sold("2026-04-15", "15:30", "120.00", [{"FEE", "5.00"}, {"FEE", "-2.00"} | units])
      ])
    end

    in_list = "already imported; listed under “Already imported, with a different amount”."
    in_german = "bereits importiert; aufgeführt unter „Bereits importiert, mit anderem Betrag“."

    transfer =
      {"transfer with a tax refund of 5.00: a transfer moves cash between two accounts, and a " <>
         "refund split off it would land on one side only — #{in_list}",
       "Umbuchung mit Steuererstattung 5,00: Eine Umbuchung bewegt Geld zwischen zwei Konten, " <>
         "eine abgespaltene Erstattung landete nur auf einer Seite — #{in_german}"}

    fee =
      {"sell with a negative fee (-2.00): the import does not book a fee refund yet — already " <>
         "imported with fees of 7.00",
       "Verkauf mit einer negativen Gebühr (-2,00): Eine Gebührenerstattung bucht der Import " <>
         "noch nicht — bereits importiert mit Gebühren von 7,00"}

    rows = [
      # the row and the reading it is stored under, the file, the balances as
      # stored, {its line per account, its refusal} or nil, its row error
      {"K19: A5, the older reading", fixture!("k19_refused_sale.json"), &old_reading/1,
       %{"Test-Cash" => "945.1"},
       {3, %{"Test-Cash" => {"45.1", "20.1", "-25"}},
        %{rule: :a5, kind: "sell", refund: "25", rest: "-4.9", fees: "5", gross: "0.1"}},
       {"sell with Gesamtpreis 20.10 and a tax refund of 25.00: -4.90 would remain for the " <>
          "sale — #{in_list}",
        "Verkauf mit Gesamtpreis 20,10 und Steuererstattung 25,00: Dem Verkauf blieben -4,90 " <>
          "— #{in_german}"}},
      {"K20: A8, the reading of Sprint 20", fixture!("k17_transfer_negative_tax.json"), & &1,
       %{"Test-Cash" => "900", "Test-Savings" => "105"},
       {2, %{"Test-Cash" => {"-100", "-100", "0"}, "Test-Savings" => {"105", "100", "-5"}},
        %{rule: :a8, kind: "cash_transfer", refund: "5", rest: "105", fees: "0", gross: "100"}},
       transfer},
      {"K20: A8, the older reading", fixture!("k17_transfer_negative_tax.json"), &old_reading/1,
       %{"Test-Cash" => "905", "Test-Savings" => "100"},
       {2, %{"Test-Cash" => {"-95", "-100", "-5"}, "Test-Savings" => {"100", "100", "0"}},
        %{rule: :a8, kind: "cash_transfer", refund: "5", rest: "105", fees: "0", gross: "100"}},
       transfer},
      {"A9 with a tax refund, the older reading", refunded_fee.([{"TAX", "-25.00"}]),
       &old_reading/1, %{"Test-Cash" => "1045"},
       {3, %{"Test-Cash" => {"145", "120", "-25"}},
        %{rule: :a9, kind: "sell", refund: "25", rest: "95", fees: "7", gross: "102"}},
       {"#{elem(fee, 0)}; listed under “Already imported, with a different amount”.",
        "#{elem(fee, 1)}; aufgeführt unter „Bereits importiert, mit anderem Betrag“."}},
      {"A9 alone, every account agrees", refunded_fee.([]), & &1, %{"Test-Cash" => "1020"}, nil,
       {"#{elem(fee, 0)}, and it cannot be corrected here. Do not book the sale again; see " <>
          "“A negative tax inside a row” in the product documentation.",
        "#{elem(fee, 1)} und hier nicht zu korrigieren. Den Verkauf nicht noch einmal " <>
          "buchen; siehe „Eine negative Steuer in einer Zeile“ in der Produktdokumentation."}}
    ]

    for {name, body, reading, stored, line, {english, german}} <- rows do
      preview = preview!(body)
      assert [%{row: row}] = preview.refused_credits
      portfolio = portfolio!(name)
      apply_beside!(reading.(with_refused(preview)), portfolio)
      assert {name, balances(portfolio)} == {name, stored}

      items = listed(preview, portfolio)
      assert {name, Enum.map(items, &refused_line/1)} == {name, List.wrap(line)}
      assert Enum.all?(items, &(&1.state == :refused and &1.changes == %{}))

      for {locale, message} <- [{"en", english}, {"de", german}] do
        errors = body |> preview!(locale) |> Imports.row_errors(portfolio_id: portfolio.id)
        assert {name, errors} == {name, [%{row: row, message: message}]}
      end

      assert {name, written(fn -> correct!(preview, portfolio) end)} == {name, %{}}
    end
  end

  # A refusal names its rule and the booking's kind beside its figures.
  defp refused_line(%Item{row: row, refusal: refusal} = item) do
    {words, figures} = Map.split(refusal, [:rule, :kind])
    {row, per_account(item), Map.merge(words, Map.new(figures, fn {k, n} -> {k, digits(n)} end))}
  end

  # User story (#1193, #1194; ADR-0053 A10, A11):
  # As the operator who put a stored sale the preview now refuses right by
  # hand,
  # I want its line to read edited since its import, not refused,
  # so that I am not told again to replace a booking I already fixed.
  test "A10, A11: a refused booking edited by hand reads as edited" do
    portfolio = portfolio!("Refused, then edited")
    preview = preview!(fixture!("k19_refused_sale.json"))
    apply!(old_reading(with_refused(preview)), portfolio)

    # The cash 20.10 less the 20.00 its fees are raised by: a stated cash
    # agrees with the booking's figures.
    portfolio |> booking("sell") |> edit!(%{gross_amount: "0.10", fees: "25.00"})
    assert balances(portfolio) == %{"Test-Cash" => "925.1"}

    assert [%Item{row: 3, state: :edited} = line] = listed(preview, portfolio)
    assert line.edited_on == Date.utc_today()
    assert per_account(line) == %{"Test-Cash" => {"25.1", "20.1", "-5"}}
    assert written(fn -> correct!(preview, portfolio) end) == %{}
  end

  # User story (#1194; ADR-0053 A11, K21, K26):
  # As the operator who set a dividend's amount by hand after importing it,
  # I want the re-drop to name it as edited since its import and leave it,
  # so that a correction never rewrites a figure I made, while the sale
  # stored under the older reading is still corrected.
  test "K21: a booking edited by hand since its import is named, not rewritten" do
    portfolio = portfolio!("K21")

    preview =
      parse!(
        json([
          cash_in("2026-03-02", "1100.00"),
          bought("2026-03-03", "10", "100.00"),
          dividend("2026-05-15", "9.13"),
          sold("2026-06-15", "15:30", "120.00")
        ])
      )

    apply!(old_reading(preview), portfolio)
    portfolio |> booking("dividend") |> edit!(%{gross_amount: "9.20"})
    assert balances(portfolio) == %{"Test-Cash" => "1154.2"}

    assert [edited, sale] = items = listed(preview, portfolio)

    assert lines(items) == [
             {3, "9.2", "9.13", "-0.07", [gross_amount: {"9.2", "9.13"}]},
             put_elem(@one_sale_line, 0, 4)
           ]

    assert states(items) == [{3, :edited}, {4, :confirm}]
    assert edited.edited_on == Date.utc_today()

    assert written(fn -> assert [%Item{row: 4}] = correct!(preview, portfolio) end) ==
             %{sale.transaction.id => changes(sale)}

    # Portfolio Performance's 1,129.13 and the operator's 0.07.
    assert balances(portfolio) == %{"Test-Cash" => "1129.2"}
    assert states(listed(preview, portfolio)) == [{3, :edited}]
  end

  # User story (#1194; ADR-0053 A11, K26):
  # As the operator who corrected a dividend from a converter's file and
  # later drops the fuller export of the same row, with its Gesamtpreis,
  # I want the dividend offered for correction again,
  # so that the correction's own write never counts as an edit of mine.
  test "A11: a booking corrected once is corrected again by a fuller file" do
    portfolio = portfolio!("Corrected twice")

    file = fn total ->
      parse!(
        csv([
          "2026-03-02;Einlage;;;;1.100,00;;;;Test-Cash;;;",
          "2026-05-15;Dividende;Arbolia Inc.;10;;10,00;0,50;-1,00;#{total};Test-Cash;;;"
        ]),
        "dividend.csv"
      )
    end

    apply!(old_reading(file.("")), portfolio)
    assert balances(portfolio) == %{"Test-Cash" => "1111"}

    for {total, from, to, difference, balance} <- [
          {"", "10", "9", "-1", "1110"},
          {"10,50", "9", "9.5", "0.5", "1110.5"}
        ] do
      items = listed(file.(total), portfolio)
      assert {total, states(items)} == {total, [{3, :confirm}]}
      assert lines(items) == [{3, from, to, difference, [gross_amount: {from, to}]}]

      assert [%Item{row: 3}] = correct!(file.(total), portfolio)
      assert {total, balances(portfolio)} == {total, %{"Test-Cash" => balance}}
    end
  end

  # User story (#1194; ADR-0053 A11):
  # As the operator who gave an imported dividend, whose row states no share
  # count, its count by hand,
  # I want the re-drop to name the dividend as edited since its import,
  # so that a figure I filled in counts as mine, like one I changed.
  test "A11: a blank figure filled in by hand is an edit" do
    portfolio = portfolio!("Quantity filled in")

    preview =
      parse!(
        csv([
          "2026-03-02;Einlage;;;;1.100,00;;;1.100,00;Test-Cash;;;",
          "2026-05-15;Dividende;Arbolia Inc.;;;10,00;;1,00;9,00;Test-Cash;;;"
        ]),
        "dividend.csv"
      )

    apply!(old_reading(preview), portfolio)
    assert %{quantity: nil} = dividend = booking(portfolio, "dividend")
    edit!(dividend, %{quantity: "10"})

    assert [%Item{row: 3, state: :edited} = line] = listed(preview, portfolio)
    assert line.edited_on == Date.utc_today()
    assert lines([line]) == [{3, "10", "9", "-1", [gross_amount: {"10", "9"}]}]
  end

  # User story (ADR-0053 A11):
  # As the operator who corrected only the tax or the fee of an imported
  # dividend, which leaves its cash as it is,
  # I want the re-drop to name the dividend as edited since its import and
  # leave it,
  # so that no confirm rewrites a booking I already put right.
  #
  # Acceptance criteria:
  # - Betrag 11.54 with 2.41 of tax and a Gesamtpreis of 9.13, stored under
  #   the older reading at 11.54: once its tax is set to 2.40, or a fee of
  #   0.10 entered, its line reads edited today and the confirm writes nothing.
  test "A11: a tax or a fee set by hand is an edit" do
    preview =
      parse!(
        csv([
          "2026-03-02;Einlage;;;;1.100,00;;;1.100,00;Test-Cash;;;",
          "2026-05-15;Dividende;Arbolia Inc.;10;;11,54;;2,41;9,13;Test-Cash;;;"
        ]),
        "dividend.csv"
      )

    for {name, figures} <- [{"the tax", %{taxes: "2.40"}}, {"the fee", %{fees: "0.10"}}] do
      portfolio = portfolio!(name)
      apply_beside!(old_reading(preview), portfolio)
      assert {name, states(listed(preview, portfolio))} == {name, [{3, :confirm}]}

      portfolio |> booking("dividend") |> edit!(figures)
      assert [%Item{} = line] = listed(preview, portfolio)
      assert {name, line.state, line.edited_on} == {name, :edited, Date.utc_today()}
      assert lines([line]) == [{3, "11.54", "9.13", "-2.41", [gross_amount: {"11.54", "9.13"}]}]
      assert {name, written(fn -> correct!(preview, portfolio) end)} == {name, %{}}
    end
  end

  # User story (ADR-0053 A11, ADR-0050 §7 to §9):
  # As the operator who, after an import under the older reading, merged the
  # sale's cash account, its depot and its security into others,
  # I want the sale still corrected,
  # so that a merge's re-pointing never counts as an edit of mine.
  test "A11: a sale that merges moved keeps its confirm" do
    portfolio = portfolio!("Merged since")
    apply!(old_reading(one_sale("15:30")), portfolio)
    sale = booking(portfolio, "sell")
    kept = add_depot(portfolio, cash_name: "Kept Cash", depot_name: "Kept Depot")
    security = create_security!(name: "Arbolia Kept", ticker: nil)

    merges = [
      cash_account_id:
        {kept.cash.id, &Lifecycle.preview_cash_merge/2, &Lifecycle.merge_cash_account/4},
      securities_account_id:
        {kept.depot.id, &Lifecycle.preview_depot_merge/2, &Lifecycle.merge_depot/4},
      security_id: {security.id, &Lifecycle.preview_security_merge/2, &Lifecycle.merge_security/4}
    ]

    for {field, {target, preview, merge}} <- merges do
      source = Map.fetch!(sale, field)
      {:ok, plan} = preview.(source, target)

      {:ok, _record, :applied} =
        merge.(Actor.owner_ui(), source, target, %{plan_digest: plan.plan_digest})

      assert Map.fetch!(booking(portfolio, "sell"), field) == target
      items = listed(one_sale("15:30"), portfolio)
      assert {field, states(items)} == {field, [{3, :confirm}]}
      assert {field, lines(items)} == {field, [@one_sale_line]}
    end

    assert [%Item{row: 3}] = correct!(one_sale("15:30"), portfolio)
    assert digits(booking(portfolio, "sell").gross_amount) == "95"
  end

  # User story (ADR-0053 A11 and its amendment of 2026-12-24, ADR-0015):
  # As the operator who entered the broker's settlement on an imported
  # cross-currency sale, or whose agent did,
  # I want the re-drop to name the sale as edited since its import and leave
  # it,
  # so that the amounts and the rate of the broker's statement never give way
  # to a hub rate's.
  #
  # Acceptance criteria:
  # - Stored are 125.00 EUR = 156.25 USD at the hub's 0.8, the broker's
  #   statement says 150.00 USD. The line shows the booking's settlement and
  #   the one the file's cash gives, 100.00 EUR = 125.00 USD.
  # - Each figure counts alone. A note does not, nor does a system job's
  #   write.
  # - A confirm writes no such booking, one a list offered before the edit
  #   included.
  test "A11: a settlement figure set by hand is an edit" do
    put_rate!("USD", ~D[2026-01-01], "1.25")
    broker = %{settlement_amount: "125.00", security_amount: "150.00"}

    # Priced in dollars the sale states its three amounts (its third amendment).
    in_dollars = %{
      currency_code: "USD",
      price: "15.625",
      gross_amount: "120.00",
      settlement_amount: "125.00",
      security_amount: "156.25"
    }

    for {name, actor, figures, state} <- [
          {"the broker's amounts", Actor.owner_ui(), broker, :edited},
          {"the security amount", Actor.api_token_rw(), %{security_amount: "150.00"}, :edited},
          {"the settlement amount", Actor.owner_ui(), %{settlement_amount: "125.01"}, :edited},
          {"the rate", Actor.owner_ui(), %{settlement_fx_rate: "0.833333"}, :edited},
          {"the currency", Actor.owner_ui(), in_dollars, :edited},
          {"a note", Actor.owner_ui(), %{notes: "Statement 7"}, :confirm},
          {"a system job", Actor.system_job("settlement_backfill"), broker, :confirm}
        ] do
      portfolio = portfolio!(name)
      apply_beside!(old_reading(cross_currency()), portfolio)
      assert [%Item{row: 3, state: :confirm}] = listed(cross_currency(), portfolio)

      %{id: id} = portfolio |> booking("sell") |> edit!(figures, actor)
      assert [%Item{} = line] = listed(cross_currency(), portfolio)
      assert {name, line.state} == {name, state}

      if name == "the broker's amounts" do
        assert line.edited_on == Date.utc_today()

        assert lines([line]) == [
                 {3, "120", "95", "-25",
                  [
                    gross_amount: {"120", "95"},
                    price: {"12.5", "10"},
                    security_amount: {"150", "125"},
                    settlement_amount: {"125", "100"},
                    settlement_fx_rate: {"0.833333", "0.8"}
                  ]}
               ]
      end

      offered = fn ->
        Imports.correct_listed_cash(Imports.correction_actor(), cross_currency(), [{3, id}],
          portfolio_id: portfolio.id
        )
      end

      expected = if state == :confirm, do: [id], else: []
      assert {name, Map.keys(written(offered))} == {name, expected}
      assert {name, written(fn -> correct!(cross_currency(), portfolio) end)} == {name, %{}}
    end
  end

  # User story (#1194; ADR-0053 A11, K21's last sentence):
  # As the operator whose cross-currency sale got its settlement legs from
  # the backfill after its import,
  # I want that sale still corrected,
  # so that a system job's legs never count as a hand edit.
  test "K21: a sale whose only update is the backfill's legs keeps its confirm" do
    portfolio = portfolio!("K21 backfill")
    apply!(old_reading(cross_currency()), portfolio)
    assert booking(portfolio, "sell").security_amount == nil

    put_rate!("USD", ~D[2026-01-01], "1.25")
    assert {:ok, _} = Ledger.SettlementBackfill.run(Actor.system_job("settlement_backfill"))
    assert digits(booking(portfolio, "sell").security_amount) == "156.25"

    assert states(listed(cross_currency(), portfolio)) == [{3, :confirm}]
    assert [%Item{row: 3}] = correct!(cross_currency(), portfolio)
    assert digits(booking(portfolio, "sell").gross_amount) == "95"
  end

  # User story (#1194; ADR-0053 A11, K22):
  # As the operator whose JSON sale holds the file's cash but the older
  # price,
  # I want it listed on its price with a confirm that writes the price alone,
  # so that its realized result leaves the refund out.
  test "K22: a JSON sale whose cash agrees is listed on its price" do
    portfolio = portfolio!("K22")
    apply!(one_sale("15:30"), portfolio)

    # Below the ledger: no actor's edit is journaled.
    portfolio |> booking("sell") |> overwrite!(price: Decimal.new("12.50"))
    assert realized(portfolio) == "20"

    assert [%Item{state: :confirm, transaction: %{id: id}} = sale] =
             listed(one_sale("15:30"), portfolio)

    assert lines([sale]) == [{3, "95", "95", "0", [price: {"12.5", "10"}]}]

    assert written(fn -> correct!(one_sale("15:30"), portfolio) end) ==
             %{id => [price: {"12.5", "10"}]}

    assert realized(portfolio) == "-5"
  end

  # User story (ADR-0053 A11, amendment of 2026-11-02 and second one of
  # 2026-12-24, ADR-0015):
  # As the operator whose large JSON purchase holds the file's cash but the
  # older price,
  # I want the confirm to write the price alone, whichever currency the
  # security trades in,
  # so that a price the file rounds to six places is taken as the import took
  # it, and neither the cash nor the settlement moves.
  #
  # Acceptance criteria:
  # - 123,456.789 shares for 1,000,000.00 EUR, 4.90 of it a fee: the price
  #   8.099960 misses the cash by 0.05, its own rounding, and is written.
  # - Of a USD security the settlement, 999,995.10 EUR = 1,249,993.88 USD,
  #   and its rate stay as stored.
  test "a JSON purchase's rounded price is written alone, its settlement kept" do
    put_rate!("USD", ~D[2026-01-01], "1.25")

    for {currency, legs} <- [
          {"EUR", [nil, nil, nil]},
          {"USD", ["999995.1", "1249993.875", "0.8"]}
        ] do
      portfolio = portfolio!("Rounded price #{currency}")
      security = %{"name" => "Rounded Price #{currency} Inc.", "currency" => currency}
      fee = %{"units" => [%{"type" => "FEE", "amount" => num("4.90")}]}
      bought = {"123456.789", "1000000.00"}
      file = parse!(json([purchase(@accounts, security, bought, "2026-01-16", fee)]))

      apply!(file, portfolio)
      buy = booking(portfolio, "buy")

      assert {currency,
              Enum.map(
                [:settlement_amount, :security_amount, :settlement_fx_rate],
                &digits(Map.fetch!(buy, &1))
              )} ==
               {currency, legs}

      overwrite!(buy, price: Decimal.new("8.10"))

      assert {currency, written(fn -> correct!(file, portfolio) end)} ==
               {currency, %{buy.id => [price: {"8.1", "8.09996"}]}}
    end
  end

  defp realized(portfolio) do
    %{closed_trades: [trade]} =
      Ledger.list_trades_for_security(booking(portfolio, "sell").security_id,
        latest_price: Decimal.new("10.00")
      )

    digits(trade.realized_pnl_abs)
  end

  # User story (#1205; ADR-0053 A12, K23, K26):
  # As the operator re-dropping a re-export whose sale's time moved by a
  # minute,
  # I want the sale stored under the older reading found by its figures and
  # offered for correction,
  # so that a drifted re-export does not leave it 25.00 too high without a
  # word.
  test "K23: a drifted re-export's row is matched by its figures, with a confirm" do
    portfolio = portfolio!("K23")
    apply!(old_reading(one_sale("15:30")), portfolio)
    assert balances(portfolio) == %{"Test-Cash" => "1145"}

    assert written(fn -> redrop!(one_sale("15:31"), portfolio) end) == %{}
    items = listed(one_sale("15:31"), portfolio)
    assert [%Item{state: :confirm, match: :figures}] = items
    assert lines(items) == [@one_sale_line]

    assert [_corrected] = correct!(one_sale("15:31"), portfolio)
    assert balances(portfolio) == %{"Test-Cash" => "1120"}
    assert listed(one_sale("15:31"), portfolio) == []
  end

  # User story (#1205, #1194; ADR-0053 A11, A12, the decision noted there on
  # 2026-10-31):
  # As the operator who booked a sale by hand, with the figures an old import
  # would have stored,
  # I want a drifted re-export's row that its figures match to name it as
  # made by hand, without a confirm,
  # so that a correction never rewrites a figure I made, whether I edited an
  # imported booking or entered it myself.
  test "A12: a booking entered by hand that a drifted row's figures match is named, not rewritten" do
    portfolio = portfolio!("A12 by hand")
    apply!(old_reading(one_sale("15:30")), portfolio)

    imported = booking(portfolio, "sell")
    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), imported)

    entered = imported |> Map.take(@fields -- [:id, :import_hash]) |> Map.reject(&empty?/1)
    {:ok, %{id: id, import_hash: nil}} = Ledger.create_transaction(Actor.owner_ui(), entered)
    assert balances(portfolio) == %{"Test-Cash" => "1145"}

    assert [%Item{row: 3, match: :figures, state: :edited, transaction: %{id: ^id}} = line] =
             listed(one_sale("15:31"), portfolio)

    assert line.edited_on == Date.utc_today()
    assert written(fn -> correct!(one_sale("15:31"), portfolio) end) == %{}
  end

  defp empty?({_field, value}), do: is_nil(value)

  # A coupon with withheld tax as a Portfolio Performance CSV writes it:
  # Betrag 400,00, Steuern 100,00, Gesamtpreis 300,00. Without a bond it is
  # interest on the account itself.
  defp taxed_coupons(rows) do
    coupons =
      for {time, bond} <- rows,
          do: "2026-04-15 #{time}:00;Zinsen;#{bond};;;400,00;;100,00;300,00;Test-Cash;;;"

    parse!(
      csv(["2025-03-02 00:00:00;Einlage;;;;10.000,00;;;10.000,00;Test-Cash;;;" | coupons]),
      "coupons.csv"
    )
  end

  # Applied as before ADR-0051's amendment of 2026-10-09, which keeps a
  # coupon's bond with it: only the coupons of the bonds `linked` name them.
  defp apply_without_bonds!(preview, portfolio, linked \\ []) do
    apply_beside!(preview, portfolio)

    for %{type: "interest"} = coupon <- Ledger.list_transactions_for_portfolio(portfolio.id),
        coupon = Repo.preload(coupon, :security),
        coupon.security && coupon.security.name not in linked,
        do: overwrite!(coupon, security_id: nil)
  end

  # User story (ADR-0053 A12 with ADR-0051's amendment of 2026-10-09, point 4):
  # As the operator whose instance imported a taxed coupon before the
  # importer booked its Gesamtpreis and before it kept the coupon's bond,
  # I want a re-export whose coupon moved its time of day to list that
  # booking with its correction,
  # so that a row the import counts as already booked does not stay too high
  # without a word.
  #
  # Acceptance criteria:
  # - The re-export books nothing and finds the coupon by its figures.
  # - The confirm writes the cash alone, never the bond (ADR-0051).
  test "A12: a coupon stored with its Betrag and without its bond is listed, with a confirm" do
    # The coupon as a JSON export writes it, a tax refund of 5.00 split off it.
    refunded_coupon = fn time ->
      bond = %{"name" => @larkspur, "isin" => "XSLARKSPUR33", "currency" => "EUR"}
      refund = %{"type" => "TAX", "amount" => num("-5.00")}
      fields = %{"time" => time, "security" => bond, "units" => [refund]}

      parse!(
        json([
          cash_in("2025-03-02", "10000.00"),
          interest("Test-Cash", "400.00", "2026-04-15", fields)
        ])
      )
    end

    rows = [
      {"CSV", &taxed_coupons([{&1, @larkspur}]), 3, {"400", "300", "-100"}, {"10400", "10300"}},
      {"JSON", refunded_coupon, 2, {"400", "395", "-5"}, {"10405", "10400"}}
    ]

    for {format, export, row, {stored, stated, difference}, {too_high, right}} <- rows do
      portfolio = portfolio!(format)
      apply_without_bonds!(old_reading(export.("09:30")), portfolio)
      assert {format, balances(portfolio)} == {format, %{"Test-Cash" => too_high}}

      assert %{^row => :economics} = redrop!(export.("09:31"), portfolio)

      items = listed(export.("09:31"), portfolio)
      changes = [gross_amount: {stored, stated}]
      assert {format, lines(items)} == {format, [{row, stored, stated, difference, changes}]}
      assert [%Item{state: :confirm, match: :figures, transaction: %{id: id}}] = items

      assert {format, written(fn -> correct!(export.("09:31"), portfolio) end)} ==
               {format, %{id => changes}}

      assert {format, balances(portfolio)} == {format, %{"Test-Cash" => right}}
      assert {format, listed(export.("09:31"), portfolio)} == {format, []}
    end
  end

  # User story (ADR-0053 A12's twin rule, with ADR-0051's amendment of
  # 2026-10-09, point 4):
  # As the operator whose two bonds paid an equal coupon on one day, both
  # stored without their bond,
  # I want such a coupon corrected only when one booking can be meant and no
  # other row can mean it,
  # so that no booking is corrected for another bond's row.
  #
  # Acceptance criteria:
  # - Two bookings: each row is listed with two bookings matching it.
  # - One booking, the second coupon collapsed onto the first by the earlier
  #   import: each row is listed as claimed by the other.
  test "A12: equal coupons stored without their bonds are listed without a confirm" do
    moved = taxed_coupons([{"09:31", @larkspur}, {"09:31", @wrenfield}])

    two = portfolio!("Two coupons without their bonds")
    stored = taxed_coupons([{"09:30", @larkspur}, {"09:30", @wrenfield}])
    apply_without_bonds!(old_reading(stored), two)
    items = listed(moved, two)
    assert states(items) == [{3, :twin}, {4, :twin}]
    assert Enum.map(items, & &1.matches) == [2, 2]
    assert written(fn -> correct!(moved, two) end) == %{}

    one = portfolio!("Two coupons collapsed into one")
    apply_without_bonds!(old_reading(taxed_coupons([{"09:30", @larkspur}])), one)
    items = listed(moved, one)
    assert states(items) == [{3, :claimed}, {4, :claimed}]
    assert Enum.map(items, & &1.claimed_by) == [4, 3]
    assert written(fn -> correct!(moved, one) end) == %{}
  end

  # User story (ADR-0053 A12 with ADR-0051's amendment of 2026-10-09, point 4):
  # As the operator whose account was credited taxed interest of its own on
  # the day a bond paid a coupon in the same figures,
  # I want the coupon's row matched to the booking that names its bond, and to
  # one without a security only when none does,
  # so that each of the two is corrected for its own row.
  #
  # Acceptance criteria:
  # - Both stored at the Betrag: each row lists its own booking.
  # - The interest stored as it books today: the coupon alone is listed.
  # - The coupon stored without its bond as it books today, only its time
  #   moved: the interest alone is listed, by its hash.
  test "A12: a coupon stored with its bond is not mixed up with the account's interest" do
    export = fn coupon, interest -> taxed_coupons([{coupon, @larkspur}, {interest, nil}]) end

    # The rows of `older` as booked under the older reading, the rest as today.
    stored = fn older ->
      preview = export.("09:30", "10:30")

      entries =
        for {today, then_} <- Enum.zip(preview.entries, old_reading(preview).entries),
            do: if(today.source_row in older, do: then_, else: today)

      %{preview | entries: entries}
    end

    moved = export.("09:31", "10:31")

    both = portfolio!("Coupon and interest at the Betrag")
    apply_without_bonds!(stored.([3, 4]), both, [@larkspur])
    assert balances(both) == %{"Test-Cash" => "10800"}
    items = listed(moved, both)
    assert states(items) == [{3, :confirm}, {4, :confirm}]
    assert [%{name: @larkspur}, nil] = Enum.map(items, & &1.transaction.security)
    assert [_coupon, _interest] = correct!(moved, both)
    assert balances(both) == %{"Test-Cash" => "10600"}

    coupon = portfolio!("The coupon alone at the Betrag")
    apply_without_bonds!(stored.([3]), coupon, [@larkspur])
    assert [%Item{row: 3, state: :confirm, match: :figures}] = listed(moved, coupon)

    interest = portfolio!("The interest alone at the Betrag")
    apply_without_bonds!(stored.([4]), interest)

    assert [%Item{row: 4, state: :confirm, match: :hash}] =
             listed(export.("09:31", "10:30"), interest)
  end

  # User story (#1205; ADR-0053 A12, the follow-up on the dry run's cost):
  # As the operator dropping a large file,
  # I want the correction to run the apply's simulation only when a row could
  # be matched by its figures,
  # so that a re-drop whose rows all hit their hashes, or a file no older
  # reading can match, is listed in the time the hash lookup takes.
  test "A12: the simulation runs only when a row without a hash hit has an old reading" do
    portfolio = portfolio!("Holds the sale")
    empty = portfolio!("Holds nothing")
    apply!(old_reading(one_sale("15:30")), portfolio)
    kept = one_sale("15:30")
    [new] = parse!(json([dividend("2026-07-15", "9.13")])).entries

    rows = [
      {"every row a hash hit", kept, portfolio, [:hash], 0},
      {"a new row whose cash is what its hash reads",
       %{kept | entries: kept.entries ++ [%{new | source_row: 4}]}, portfolio, [:hash], 0},
      {"no booking to match", one_sale("15:31"), empty, [], 0},
      {"a drifted row", one_sale("15:31"), portfolio, [:figures], 1}
    ]

    for {name, preview, holder, matches, runs} <- rows do
      {items, queries} = capture_queries(fn -> listed(preview, holder) end)
      # Each simulation opens its read-only transaction with this statement.
      simulations = Enum.count(queries, &(&1.query == "SET TRANSACTION READ ONLY"))
      assert {name, Enum.map(items, & &1.match), simulations} == {name, matches, runs}
    end
  end

  # User story (#1205, #1193; the lock table's row 10):
  # As the operator whose confirm locks many bookings of a portfolio,
  # I want it to lock them in id order,
  # so that two writers taking the same bookings never take them in opposite
  # orders.
  test "the confirm takes the bookings' row locks in id order" do
    portfolio = portfolio!("Row locks by id")
    apply!(old_reading(one_sale("15:30")), portfolio)

    {[_corrected], queries} = capture_queries(fn -> correct!(one_sale("15:31"), portfolio) end)

    # The statements that lock several bookings, not the journal's lock of
    # one row by its id.
    locks =
      for %{query: "SELECT" <> _ = query} <- queries,
          query =~ ~s(FROM "transactions") and query =~ "FOR NO KEY UPDATE",
          not String.contains?(query, ~s("id" = $1)),
          do: query

    assert length(locks) >= 2
    assert Enum.all?(locks, &(&1 =~ ~r/ORDER BY \w+\."id"/)), Enum.join(locks, "\n")
  end

  # Two sales on one day, each with its refund of 25.00, at the given times.
  defp two_sales({time, amount}, {other_time, other_amount}) do
    parse!(
      json([
        cash_in("2026-06-01", "1100.00"),
        bought("2026-06-02", "20", "200.00"),
        sold("2026-06-15", time, amount),
        sold("2026-06-15", other_time, other_amount)
      ])
    )
  end

  # User story (#1205; ADR-0053 A12's twin rule, K24):
  # As the operator with two equal sales on one day,
  # I want a row matched by its figures corrected only when exactly one stored
  # booking holds them and no other row claims it,
  # so that the correction never corrects the wrong twin.
  test "K24: a row matched by its figures has a confirm only without a twin" do
    equal = fn time, other -> two_sales({time, "120.00"}, {other, "120.00"}) end
    stored = old_reading(equal.("15:30", "16:10"))

    both = portfolio!("K24 both moved")
    apply!(stored, both)
    assert balances(both) == %{"Test-Cash" => "1190"}
    items = listed(equal.("15:31", "16:11"), both)
    assert states(items) == [{3, :twin}, {4, :twin}]
    assert Enum.map(items, & &1.matches) == [2, 2]
    assert written(fn -> correct!(equal.("15:31", "16:11"), both) end) == %{}

    one = portfolio!("K24 B moved")
    apply_beside!(stored, one)
    b_moved = equal.("15:30", "16:11")
    items = listed(b_moved, one)
    assert states(items) == [{3, :confirm}, {4, :twin}]
    assert Enum.map(items, & &1.match) == [:hash, :figures]
    assert [%Item{row: 3}] = correct!(b_moved, one)
    assert balances(one) == %{"Test-Cash" => "1165"}

    # Its twin corrected, one booking is left that B can mean.
    assert [%Item{row: 4, state: :confirm, match: :figures}] = listed(b_moved, one)
    assert [%Item{row: 4}] = correct!(b_moved, one)
    assert balances(one) == %{"Test-Cash" => "1140"}
  end

  # User story (#1205, #1193; ADR-0053 A1, A6 on A12's figure path, the twin
  # rule applied to split-off refunds):
  # As the operator with two sales on one day, each with an equal refund split
  # off it, who has since deleted one of those refunds by hand,
  # I want a drifted re-export to count one stored refund for one row only,
  # so that a confirm never takes out a refund the account no longer holds.
  test "A12: one stored refund counts as the split-off refund of one row only" do
    stored = old_reading(two_sales({"15:30", "120.00"}, {"16:10", "130.00"}))
    drifted = two_sales({"15:31", "120.00"}, {"16:11", "130.00"})

    both = portfolio!("Both refunds stored")
    apply!(stored, both)
    items = listed(drifted, both)
    assert states(items) == [{3, :confirm}, {4, :confirm}]
    assert Enum.map(items, & &1.match) == [:figures, :figures]

    assert lines(items) == [
             @one_sale_line,
             {4, "130", "105", "-25", [gross_amount: {"130", "105"}, price: {"13.5", "11"}]}
           ]

    assert [_a, _b] = correct!(drifted, both)
    assert balances(both) == %{"Test-Cash" => "1150"}

    # The one refund left cannot be told apart by its figures.
    one = portfolio!("B's refund deleted")
    apply_beside!(stored, one)
    refunds = Repo.all(from(t in Transaction, where: t.type == "tax_refund", order_by: t.id))
    {:ok, _} = Ledger.delete_transaction(Actor.owner_ui(), List.last(refunds))
    assert balances(one) == %{"Test-Cash" => "1175"}
    assert listed(drifted, one) == []
    assert written(fn -> correct!(drifted, one) end) == %{}
  end

  # User story (#1205; ADR-0053's note of 2026-10-31 under A12, "the confirm
  # writes what its dialog offered"):
  # As the operator who confirms the lines a dialog offered,
  # I want each line matched by its file row and its stored booking,
  # so that a booking offered for one row is never written with another row's
  # figures.
  test "the listed confirm writes a line only by its row and booking" do
    portfolio = portfolio!("Listed confirm")
    apply!(old_reading(one_sale("15:30")), portfolio)
    drifted = one_sale("15:31")
    [%Item{row: 3, transaction: %{id: id}}] = listed(drifted, portfolio)

    confirm = fn offered ->
      actor = Imports.correction_actor()
      Imports.correct_listed_cash(actor, drifted, offered, portfolio_id: portfolio.id)
    end

    assert {:ok, [], [%Item{row: 3}]} = confirm.([{4, id}])
    assert balances(portfolio) == %{"Test-Cash" => "1145"}

    assert {:ok, [%Item{row: 3}], []} = confirm.([{3, id}])
    assert balances(portfolio) == %{"Test-Cash" => "1120"}
  end

  # User story (ADR-0053 K19, K21 and K23 on one account, K26):
  # As the operator re-dropping a JSON history imported under the older
  # reading, with one booking edited by hand, one row whose time drifted, and
  # one stored sale the preview now refuses,
  # I want exactly those three lines, and a confirm that corrects the drifted
  # sale alone,
  # so that what is left on the account is named on the page.
  test "round trip 3: the refused, the edited and the drifted on one account" do
    portfolio = portfolio!("Round trip 3")

    history = fn time ->
      preview!(
        json([
          cash_in("2026-03-02", "1100.00"),
          bought("2026-03-03", "10", "100.00"),
          bought("2026-04-02", "10", "100.00"),
          sold("2026-04-15", "11:00", "20.10"),
          dividend("2026-05-15", "9.13"),
          sold("2026-06-15", time, "120.00")
        ])
      )
    end

    apply!(old_reading(with_refused(history.("15:30"))), portfolio)
    portfolio |> booking("dividend") |> edit!(%{gross_amount: "9.20"})
    assert balances(portfolio) == %{"Test-Cash" => "1099.3"}

    drifted = history.("15:31")
    items = listed(drifted, portfolio)
    assert states(items) == [{4, :refused}, {5, :edited}, {6, :confirm}]
    assert Enum.map(items, & &1.match) == [:hash, :hash, :figures]

    # Portfolio Performance's 1,049.23, the refused sale's 25.00 and the 0.07.
    assert [%Item{row: 6}] = correct!(drifted, portfolio)
    assert balances(portfolio) == %{"Test-Cash" => "1074.3"}
    assert states(listed(drifted, portfolio)) == [{4, :refused}, {5, :edited}]
  end
end
