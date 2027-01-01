defmodule Portfolixir.Ledger.HistoryTest do
  # The transaction history read a page at a time (#1517): which bookings a
  # filter keeps, in which order, what stands beside them (the months, the
  # sums per kind, the choices a filter offers) and the balance of an account
  # after a booking. Each answer is the one the whole ledger gives.
  use Portfolixir.DataCase, async: true

  import Portfolixir.StoredRows, only: [overwrite!: 2, store_past_changeset!: 1]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      book!: 3,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      cash_transfer!: 5,
      create_security!: 1,
      delivery!: 5,
      deposit!: 3,
      sell!: 3,
      split_row!: 4
    ]

  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.History
  alias Portfolixir.Ledger.Projection
  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.Transactions.HistoryFilters

  # A ledger with every way a filter can meet a row: a booking without a
  # security, one without a cash account, a transfer between two accounts, a
  # name with an umlaut and one with the letters LIKE reads as wildcards.
  defp ledger! do
    world = base_world(cash_name: "Giro")
    savings = cash!(world.portfolio, "Savings", "EUR")
    oil = create_security!(name: "Öl & Gas 100% AG", ticker: "OEL")
    wood = create_security!(name: "Nordic_Wood", ticker: "WOOD")

    rows = %{
      deposit: book_cash!(world, "deposit", "1000", ~D[2026-01-05], notes: "First Saving\nplan"),
      oil: buy!(world, oil, quantity: "2", price: "10", date: ~D[2026-01-05]),
      wood: buy!(world, wood, quantity: "3", price: "20", date: ~D[2026-02-10]),
      dividend: book_cash!(world, "dividend", "4", ~D[2026-02-28], security_id: wood.id),
      transfer: cash_transfer!(world, world.cash, savings, "200", ~D[2026-03-01]),
      delivery: delivery!(world, "inbound_delivery", wood, "1", ~D[2026-03-02]),
      split: split_row!(world.portfolio, wood, ~D[2026-03-03], {2, 1}),
      saved:
        book!(world, "interest", %{
          cash_account_id: savings.id,
          date: ~D[2026-03-31],
          gross_amount: "1"
        })
    }

    for {_label, row} <- rows, do: overwrite!(row, updated_at: ~N[2026-04-01 08:00:00])
    overwrite!(rows.wood, updated_at: ~N[2026-04-02 08:00:00])

    %{world: world, savings: savings, oil: oil, wood: wood, rows: rows}
  end

  defp labels(bookings, rows) do
    labels = Map.new(rows, fn {label, row} -> {row.id, label} end)
    Enum.map(bookings, &Map.fetch!(labels, &1.id))
  end

  # User story (#1517):
  # As the operator looking for a booking in a ledger of many years,
  # I want each filter to keep what it kept while the page held every row,
  # so that a faster page finds the same bookings.
  #
  # Acceptance criteria:
  # - Each filter alone keeps the rows the page's own matcher kept: kinds and
  #   accounts as "one of these", an account as either end of a transfer, a
  #   security, a first and a last day with the day itself, a change strictly
  #   after the cut, given ids.
  # - A search finds its words in the security's name, the kind, the note and
  #   the currency, across their seams, whatever the case; `%` and `_` stand
  #   for themselves, blank finds everything, and a text no note can hold
  #   finds nothing.
  # - Filters compose as AND.
  # - The newest booking comes first, a day's later booking before its
  #   earlier one, each with its security and accounts.
  test "each filter keeps what the page's own matcher kept" do
    %{world: %{cash: cash}, savings: savings, oil: oil, wood: wood, rows: rows} = ledger!()
    stored = Ledger.list_transactions()
    all = [:saved, :split, :delivery, :transfer, :dividend, :wood, :oil, :deposit]

    for {name, filter, typed, kept} <- [
          {"none", %{}, %{}, all},
          {"two kinds", %{types: ["buy", "split"]}, %{"types" => ["buy", "split"]},
           [:split, :wood, :oil]},
          {"a kind not booked", %{types: ["sell"]}, %{"types" => ["sell"]}, []},
          {"no kind at all", %{types: []}, %{"types" => ["nonsense"]}, []},
          {"the account a transfer leaves", %{cash_account_ids: [cash.id]},
           %{"account_ids" => ["#{cash.id}"]}, [:transfer, :dividend, :wood, :oil, :deposit]},
          {"the account a transfer reaches", %{cash_account_ids: [savings.id]},
           %{"account_ids" => ["#{savings.id}"]}, [:saved, :transfer]},
          {"both accounts", %{cash_account_ids: [cash.id, savings.id]},
           %{"account_ids" => ["#{cash.id}", "#{savings.id}"]},
           [:saved, :transfer, :dividend, :wood, :oil, :deposit]},
          {"no account at all", %{cash_account_ids: []}, %{"account_ids" => ["0"]}, []},
          {"a security", %{security_ids: [wood.id]}, %{"security_id" => "#{wood.id}"},
           [:split, :delivery, :dividend, :wood]},
          {"from a day", %{from: ~D[2026-03-02]}, %{"from" => "2026-03-02"},
           [:saved, :split, :delivery]},
          {"to a day", %{to: ~D[2026-02-10]}, %{"to" => "2026-02-10"}, [:wood, :oil, :deposit]},
          {"a name in other case", %{text: "ÖL & gas"}, %{"query" => "ÖL & gas"}, [:oil]},
          {"a name in small letters", %{text: "öl"}, %{"query" => "öl"}, [:oil]},
          {"a per cent sign", %{text: "0%"}, %{"query" => "0%"}, [:oil]},
          {"an underscore", %{text: "c_w"}, %{"query" => "c_w"},
           [:split, :delivery, :dividend, :wood]},
          {"a wildcard alone", %{text: "%a%"}, %{"query" => "%a%"}, []},
          {"a kind", %{text: "transfer"}, %{"query" => "transfer"}, [:transfer]},
          {"a note over its line break", %{text: "saving\nPLAN"}, %{"query" => "saving\nPLAN"},
           [:deposit]},
          {"a name and the kind after it", %{text: "wood buy"}, %{"query" => "wood buy"},
           [:wood]},
          {"a kind and the currency after it", %{text: "interest eur"},
           %{"query" => "interest eur"}, [:saved]},
          {"blanks around it", %{text: "  giro  "}, %{"query" => "  giro  "}, []},
          {"blank", %{text: "  "}, %{"query" => "  "}, all},
          {"a zero byte", %{text: "wood\0"}, %{"query" => "wood\0"}, []},
          {"broken bytes", %{text: <<"wood", 255>>}, %{"query" => <<"wood", 255>>}, []},
          {"composed", %{types: ["buy", "dividend"], from: ~D[2026-02-01], text: "wood"},
           %{"types" => ["buy", "dividend"], "from" => "2026-02-01", "query" => "wood"},
           [:dividend, :wood]}
        ] do
      matched =
        HistoryFilters.filter_transactions(
          stored,
          Map.merge(HistoryFilters.default_filters(), typed)
        )

      assert {name, labels(matched, rows)} == {name, kept}
      assert {name, filter |> History.page(100) |> labels(rows)} == {name, kept}
    end

    cut = ~N[2026-04-01 08:00:00]
    assert stored |> HistoryFilters.filter_changed_since(%{cut: cut}) |> labels(rows) == [:wood]
    assert %{updated_since: cut} |> History.page(100) |> labels(rows) == [:wood]

    ids = MapSet.new([rows.oil.id, rows.split.id])
    assert %{ids: ids} |> History.page(100) |> labels(rows) == [:split, :oil]
    assert History.page(%{ids: MapSet.new()}, 100) == []

    assert %{security_ids: [oil.id]} |> History.page(100) |> hd() |> Map.take(preloaded()) ==
             stored |> Enum.find(&(&1.id == rows.oil.id)) |> Map.take(preloaded())
  end

  defp preloaded, do: [:id, :security, :cash_account, :securities_account]

  # User story (#1517):
  # As the operator of a ledger of many years,
  # I want the page to read only the newest bookings of what I filter,
  # so that it opens as fast as on its first day.
  #
  # Acceptance criteria:
  # - A page holds at most its limit, the newest rows first.
  # - The months count every booking the filter keeps, on the page or not.
  test "a page holds the newest bookings, and the months count them all" do
    %{rows: rows} = ledger!()

    assert %{} |> History.page(3) |> labels(rows) == [:saved, :split, :delivery]
    assert History.months(%{}) == %{"2026-03" => 4, "2026-02" => 2, "2026-01" => 2}
    assert History.months(%{types: ["buy"]}) == %{"2026-02" => 1, "2026-01" => 1}
    assert History.months(%{types: []}) == %{}
  end

  # User story (#1517; #1209, #1577):
  # As the operator reading the summary above the history,
  # I want its counts and sums over every booking the filter keeps,
  # so that they never depend on how many rows are loaded.
  #
  # Acceptance criteria:
  # - One booking stands for the bookings of a kind, a currency and an
  #   account currency, and the projection reads from it the cash all of them
  #   moved, whether their cash was stated or follows from their figures.
  # - A transfer across two currencies is counted apart, and marked as left
  #   out of the sums.
  test "the sums of a kind are one booking the projection reads" do
    %{world: world, savings: savings, oil: oil, wood: wood} = ledger!()
    dollars = cash!(world.portfolio, "Dollars", "USD")
    sell!(world, oil, quantity: "1", price: "5", fees: "7", taxes: "1", date: ~D[2026-05-01])
    stated = buy!(world, oil, quantity: "1", price: "10", date: ~D[2026-05-02])
    overwrite!(stated, gross_amount: Decimal.new("10.99"))

    store_past_changeset!(%Transaction{
      portfolio_id: world.portfolio.id,
      type: "cash_transfer",
      date: ~D[2026-05-03],
      cash_account_id: world.cash.id,
      counter_cash_account_id: dollars.id,
      gross_amount: Decimal.new("50"),
      currency_code: "EUR"
    })

    kinds =
      for sum <- History.sums(%{}), reduce: %{} do
        kinds ->
          Map.update(
            kinds,
            {sum.booking.type, sum.left_out?},
            {sum.count, moved(sum.booking)},
            fn {count, cash} -> {count + sum.count, Decimal.add(cash, moved(sum.booking))} end
          )
      end

    assert Map.new(kinds, fn {kind, {count, cash}} ->
             {kind, {count, cash && Decimal.to_string(Decimal.normalize(cash), :normal)}}
           end) == %{
             {"deposit", false} => {1, "1000"},
             {"buy", false} => {3, "-90.99"},
             {"sell", false} => {1, "-3"},
             {"dividend", false} => {1, "4"},
             {"interest", false} => {1, "1"},
             {"cash_transfer", false} => {1, "-200"},
             {"cash_transfer", true} => {1, "-50"},
             {"inbound_delivery", false} => {1, nil},
             {"split", false} => {1, nil}
           }

    assert [%{count: 2, booking: %{cash_account: %{currency_code: "EUR"}}}] =
             History.sums(%{types: ["buy"], security_ids: [wood.id, oil.id], to: ~D[2026-05-01]})

    assert History.sums(%{types: ["sell"], cash_account_ids: [savings.id]}) == []
  end

  defp moved(booking), do: Projection.cash_amount(booking)

  # User story (#1517; #414):
  # As the operator who narrows the history,
  # I want the chips and the selects to offer what the ledger holds,
  # so that no choice finds nothing, whatever part of the list is loaded.
  #
  # Acceptance criteria:
  # - The kinds booked, sorted; the cash accounts a booking names at either
  #   end; the securities booked, each once, with what tells two of one name
  #   apart. An account or a security without a booking is none of them.
  test "the choices are what the whole ledger holds" do
    assert History.choices() == %{types: [], cash_account_ids: MapSet.new(), securities: []}

    %{world: world, savings: savings, oil: oil, wood: wood} = ledger!()
    cash!(world.portfolio, "Unused", "EUR")
    create_security!(name: "Only watched", ticker: "WATCH")

    choices = History.choices()

    assert choices.types ==
             ~w(buy cash_transfer deposit dividend inbound_delivery interest split)

    assert choices.cash_account_ids == MapSet.new([world.cash.id, savings.id])

    assert Enum.sort_by(choices.securities, & &1.id) ==
             for(
               security <- Enum.sort_by([oil, wood], & &1.id),
               do: Map.take(security, [:id, :name, :isin, :wkn, :ticker_symbol])
             )
  end

  # User story (#1517; #414, ADR-0009):
  # As the operator reading an account's balance beside its bookings,
  # I want it to come from the account's whole history,
  # so that it is the same whether ten or ten thousand rows are loaded.
  #
  # Acceptance criteria:
  # - The balances asked for are the ones the fold over the whole ledger
  #   gives, a transfer's for the account in question and a set balance
  #   included, and no other row's is handed over.
  test "the balances after the bookings asked for come from the whole account" do
    %{world: world, savings: savings, rows: rows} = ledger!()
    set = book_cash!(world, "balance_adjustment", "500", ~D[2026-02-20], [])
    whole = Projection.cash_balance_series(Ledger.list_transactions(), world.cash.id)

    asked = [rows.transfer.id, rows.dividend.id, set.id, rows.split.id]
    balances = History.balances(world.cash.id, asked)

    assert Enum.sort(Map.keys(balances)) ==
             Enum.sort([rows.transfer.id, rows.dividend.id, set.id])

    for {id, balance} <- balances, do: assert(Decimal.equal?(balance, whole[id]))
    assert Decimal.equal?(balances[rows.transfer.id], "304")

    assert %{} = saved = History.balances(savings.id, [rows.saved.id])
    assert Decimal.equal?(saved[rows.saved.id], "201")
  end

  # User story (#1517; Sprint 18, the closing act, R2; ADR-0009):
  # As the operator about to delete an old booking,
  # I want to read from which day a set balance makes it irrelevant,
  # so that the dialog is right for a booking far down the list as well.
  #
  # Acceptance criteria:
  # - Per account, the day of the first balance set on or after the booking's
  #   day, the booking itself left out.
  test "the first balances set from a booking's day on" do
    %{world: world, savings: savings, rows: rows} = ledger!()
    deposit!(world, "1", ~D[2026-06-01])
    before = book_cash!(world, "balance_adjustment", "10", ~D[2026-02-09], [])
    same_day = book_cash!(world, "balance_adjustment", "20", ~D[2026-02-10], [])
    book_cash!(world, "balance_adjustment", "30", ~D[2026-02-11], [])

    book!(world, "balance_adjustment", %{
      cash_account_id: savings.id,
      date: ~D[2026-04-01],
      gross_amount: "40"
    })

    assert History.first_set_balances(rows.wood) == %{
             world.cash.id => ~D[2026-02-10],
             savings.id => ~D[2026-04-01]
           }

    assert History.first_set_balances(same_day)[world.cash.id] == ~D[2026-02-11]
    assert History.first_set_balances(before)[world.cash.id] == ~D[2026-02-10]
  end
end
