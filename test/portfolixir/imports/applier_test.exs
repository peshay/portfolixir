defmodule Portfolixir.Imports.ApplierTest do
  # What an apply books, creates and reports, over whole files. Which security
  # a row means is applier_security_ladder_test.exs, a refused mapping
  # applier_mapping_test.exs, currencies applier_settlement_test.exs.
  #
  # The exports are synthetic: every name, amount and identifier is invented.
  #
  # async: false: the enrichment cases set the application's environment and
  # read what its workers do, and other import tests use the same ISINs.
  use Portfolixir.DataCase, async: false

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.DatabaseProbe, only: [entries_since: 1, journal_mark: 0]
  import Portfolixir.LogoFixtures, only: [png: 0, stub_logo_lookup!: 1]
  import Portfolixir.PPExport
  import Portfolixir.StubPlug, only: [recorded: 1, send_as: 3, send_json: 2]
  import Portfolixir.WorldFixtures, only: [base_world: 0, base_world: 1, bucket!: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Imports
  alias Portfolixir.Imports.Mapping
  alias Portfolixir.Imports.Preview
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  # The provider an imported security's quotes come from: it tells the test
  # which one it is asked for, and whether that one is stored by then.
  defmodule QuoteSource do
    @moduledoc false
    @behaviour Portfolixir.Catalog.QuoteSync.Provider

    @impl true
    def id, do: :applier_test

    @impl true
    def fetch(security, _opts) do
      test = Application.fetch_env!(:portfolixir, QuoteSync)[:reports_to]
      send(test, {:asked, security.id, Catalog.get_security(security.id) != nil})
      {:ok, []}
    end
  end

  @arbolia %{"name" => "Arbolia Inc.", "isin" => "USEXMPL10014", "currency" => "EUR"}

  defp portfolio!, do: base_world().portfolio

  # 13 rows, one of each supported kind: two securities, two cash accounts
  # and two depots.
  defp sample, do: parse!(fixture!("sample.json"), "sample.json")

  defp file(rows), do: rows |> json() |> parse!()

  defp fee(account, amount, date), do: deposit(account, amount, date, %{"type" => "FEE"})

  # The sample's accounts mapped as an operator maps them: `cash` and `depot`
  # answer the choice for a name of the file.
  defp mapping(cash, depot) do
    %{
      cash_accounts: Map.new(["Test-Cash", "Test-Cash-2"], &{&1, cash.(&1)}),
      depots:
        Map.new(
          ["Test-Depot", "Test-Depot-2"],
          &{&1, %{target: depot.(&1), cash: "Test-Cash"}}
        )
    }
  end

  defp all_created, do: mapping(&{:create, &1}, &{:create, &1})

  # Every account of the file mapped onto the stored one of its name.
  defp all_stored do
    cash = Map.new(Portfolios.list_cash_accounts(), &{&1.name, &1.id})
    depots = Map.new(Portfolios.list_securities_accounts(), &{&1.name, &1.id})
    mapping(&{:existing, cash[&1]}, &{:existing, depots[&1]})
  end

  defp put_env!(key, value) do
    prior = Application.get_env(:portfolixir, key)
    Application.put_env(:portfolixir, key, value)

    on_exit(fn ->
      if is_nil(prior),
        do: Application.delete_env(:portfolixir, key),
        else: Application.put_env(:portfolixir, key, prior)
    end)
  end

  defp booked(portfolio) do
    portfolio.id |> Ledger.list_transactions_for_portfolio() |> Enum.sort_by(& &1.date, Date)
  end

  # User story:
  # As a local portfolio maintainer who picked the portfolio to import into,
  # I want the securities, cash accounts and depots of my export created once
  # each and every row booked on that portfolio,
  # so that the ledger holds what the export holds. A created security keeps
  # the export as its quote source, for the quotes and logos fetched later.
  test "an import creates what the file names once and books every row on the portfolio" do
    portfolio = portfolio!()
    assert {{:ok, result}, wrote} = attempt(sample(), %{portfolio_id: portfolio.id})

    assert wrote == %{securities: 2, cash_accounts: 2, depots: 2, bookings: 13}

    assert {result.created_securities, result.created_cash_accounts,
            result.created_securities_accounts, result.created_transactions} == {2, 2, 2, 13}

    assert {result.skipped_duplicates, result.skipped_entries} == {0, []}

    created = Enum.map(result.created_security_ids, &Catalog.get_security!/1)

    assert Enum.sort(Enum.map(created, &{&1.isin, &1.provider, &1.feed})) == [
             {"IEEXMPL20018", "portfolio_performance", "PORTFOLIO_PERFORMANCE"},
             {"USEXMPL10014", "portfolio_performance", "PORTFOLIO_PERFORMANCE"}
           ]

    assert length(booked(portfolio)) == 13
  end

  test "a stored security with the file's ISIN is reused" do
    portfolio = portfolio!()

    {:ok, stored} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Arbolia Inc.",
        isin: "USEXMPL10014",
        currency_code: "EUR"
      })

    assert apply!(sample(), portfolio).created_securities == 1

    # The file's buy, sale and dividend of it.
    assert Enum.count(booked(portfolio), &(&1.security_id == stored.id)) == 3
  end

  # User story (ADR-0017, Scope: bulk imports journal per-record entries):
  # As a local portfolio maintainer who reads the journal to see where a
  # booking came from,
  # I want each booking of an import to have an entry of its own that says the
  # import created it,
  # so that an imported history can be audited like one entered by hand.
  test "each imported booking leaves its own create entry" do
    portfolio = portfolio!()
    mark = journal_mark()

    apply!(
      file([
        deposit("Giro", "1000.00", "2026-01-02"),
        purchase({"Depot", "Giro"}, @arbolia, {"5", "500.00"}, "2026-01-05"),
        fee("Giro", "4.90", "2026-01-31")
      ]),
      portfolio
    )

    bookings = booked(portfolio)
    assert Enum.map(bookings, & &1.type) == ~w(deposit buy fee)

    created =
      for {%{id: id}, cash} <- Enum.zip(bookings, ~w(1000.00 500.00 4.90)) do
        {:import_session, :create, "#{id}", nil, %{"id" => id, "gross_amount" => cash}}
      end

    written =
      for %{resource_type: "transaction"} = entry <- entries_since(mark) do
        {entry.actor_type, entry.operation, entry.resource_id, entry.before,
         Map.take(entry.after, ["id", "gross_amount"])}
      end

    assert written == created
  end

  describe "what follows the commit" do
    # User story:
    # As a local portfolio maintainer importing a history,
    # I want quotes and logos fetched for the securities an import created
    # once the import is stored,
    # so that the fetch finds the securities, and the import never waits.
    test "the quotes of each created security are fetched after the import" do
      put_env!(QuoteSync,
        enabled?: true,
        adapter_for: %{"portfolio_performance" => QuoteSource},
        reports_to: self()
      )

      result = apply!(sample(), portfolio!())
      assert length(result.created_security_ids) == 2
      for id <- result.created_security_ids, do: assert_receive({:asked, ^id, true}, 500)
    end

    test "the logos of the created securities are found after the import" do
      put_env!(:enable_logo_discovery, true)
      dir = stub_logo_lookup!(recorded(&logo_host/1))

      result = apply!(sample(), portfolio!())
      created = Enum.map(result.created_security_ids, &Catalog.get_security!/1)
      assert Enum.sort(Enum.map(created, & &1.asset_class)) == ["equity", "etf"]

      assert_logos(result.created_security_ids, dir)
    end

    # User story:
    # As a local portfolio maintainer who imported before logos were fetched,
    # I want a later import of the same file to fetch the missing ones, and to
    # name each row it skipped and why (#769),
    # so that no row needs a click, and no skip is silent.
    test "a re-import fetches missing logos and names each row it skipped" do
      portfolio = portfolio!()
      ids = apply!(sample(), portfolio).created_security_ids
      assert Enum.all?(ids, &is_nil(Catalog.get_security!(&1).attributes["logo_path"]))

      put_env!(:enable_logo_discovery, true)
      dir = stub_logo_lookup!(recorded(&logo_host/1))

      assert {{:ok, again}, wrote} = attempt(sample(), %{portfolio_id: portfolio.id})
      assert wrote == %{}

      assert Enum.map(again.duplicate_entries, &{&1.row, &1.layer}) ==
               for(n <- 1..13, do: {n, :hash})

      assert Enum.all?(again.duplicate_entries, &(&1.reason =~ "already"))

      assert_logos(ids, dir)
    end
  end

  # A page that names an image, and the image.
  defp logo_host(%{request_path: "/logo.png"} = conn), do: send_as(conn, "image/png", png())

  defp logo_host(conn) do
    if conn.request_path =~ "/api/rest_v1/page/summary/",
      do: send_json(conn, %{"originalimage" => %{"source" => "https://example.test/logo.png"}}),
      else: Plug.Conn.send_resp(conn, 404, "not found")
  end

  defp assert_logos(ids, dir) do
    drained!()

    for id <- ids do
      attributes = Catalog.get_security!(id).attributes
      assert attributes["logo_path"] == "/security_logos/#{id}.png"
      assert attributes["logo_source"] == "wikipedia"
      assert File.exists?(Path.join(dir, "#{id}.png"))
    end
  end

  # Waits for the worker's queue: each call is answered after the work before it.
  defp drained! do
    unless MapSet.size(:sys.get_state(LogoDiscovery).queued) == 0, do: drained!()
  end

  describe "accounts mapped by the operator" do
    # User story:
    # As a local portfolio maintainer importing into a portfolio I name,
    # I want the names of depots and cash accounts read from the file and the
    # portfolio's from me,
    # so that the export decides none of my own names.
    test "a mapping creates the portfolio it names and the accounts it lists" do
      preview = sample()
      assert Mapping.unique_cash_pp_names(preview) == ["Test-Cash", "Test-Cash-2"]
      assert Mapping.unique_depot_pp_names(preview) == ["Test-Depot", "Test-Depot-2"]

      new = %{name: "Mapping-Portfolio", base_currency_code: "EUR"}
      params = Map.put(all_created(), :portfolio, {:create, new})
      assert {{:ok, _result}, wrote} = attempt(preview, params)

      assert wrote ==
               %{portfolios: 1, cash_accounts: 2, depots: 2, securities: 2, bookings: 13}

      assert [%{name: "Mapping-Portfolio", id: id}] = Portfolios.list_portfolios()

      assert names(Portfolios.list_cash_accounts_for_portfolio(id)) ==
               ["Test-Cash", "Test-Cash-2"]

      assert names(Portfolios.list_securities_accounts_for_portfolio(id)) ==
               ["Test-Depot", "Test-Depot-2"]
    end

    # User story (#369):
    # As a maintainer importing an export that holds a foreign-currency cash
    # account,
    # I want that account created in its own currency, and one whose rows name
    # none in EUR,
    # so that its bookings are not refused by the account's currency check.
    test "a created cash account takes the currency of the file's bookings on it" do
      rows = [
        deposit("Example Savings USD", "19235.74", "2025-06-08", %{"currency" => "USD"}),
        deposit("Giro EUR", "100.00", "2025-06-08"),
        deposit("No currency", "50.00", "2025-06-08", %{"currency" => nil})
      ]

      names = ["Example Savings USD", "Giro EUR", "No currency"]

      params = %{
        portfolio: {:existing, portfolio!().id},
        cash_accounts: Map.new(names, &{&1, {:create, &1}}),
        depots: %{}
      }

      assert {{:ok, _result}, %{bookings: 3, cash_accounts: 3}} = attempt(file(rows), params)

      currencies = Map.new(Portfolios.list_cash_accounts(), &{&1.name, &1.currency_code})
      assert Enum.map(names, &currencies[&1]) == ["USD", "EUR", "EUR"]
    end

    # User story (ADR-0024, epic story 5):
    # As a local portfolio maintainer importing an export,
    # I want the import bound to the default portfolio and the accounts it
    # creates tagged with a bucket I can edit,
    # so that a fresh import lands grouped without my naming a portfolio.
    test "without a portfolio choice the default one takes the import, its accounts tagged" do
      params = Map.put(all_created(), :bucket_tag, "PP Import 2026-07-12")

      assert {{:ok, %{created_portfolio: %{name: "Default"}}}, %{portfolios: 1, bookings: 13}} =
               attempt(sample(), params)

      assert [%{name: "Default", source: :import}] = Portfolios.portfolio_admin_list()

      assert [%{name: "PP Import 2026-07-12", dimension: "tag", id: bucket}] =
               Buckets.list_buckets()

      tagged = %{
        depots: %{"Test-Depot" => [bucket], "Test-Depot-2" => [bucket]},
        cash_accounts: %{"Test-Cash" => [bucket], "Test-Cash-2" => [bucket]}
      }

      assert tags() == tagged

      # Applied again onto the same accounts: no second bucket, no second tag,
      # and the result names no portfolio it created.
      again = Map.put(all_stored(), :bucket_tag, "PP Import 2026-07-12")

      assert {{:ok, %{skipped_duplicates: 13, created_portfolio: nil}}, wrote} =
               attempt(sample(), again)

      assert wrote == %{}
      assert Enum.map(Buckets.list_buckets(), & &1.id) == [bucket]
      assert tags() == tagged
    end

    # User story (ADR-0024, epic story 5):
    # As the operator who filed my accounts in buckets of my own,
    # I want the import's bucket on the accounts it creates alone,
    # so that an import into an account never changes where I filed it.
    test "a mapped account keeps its own buckets, a created one gets the import's" do
      world = base_world(cash_name: "Test-Cash", depot_name: "Test-Depot")
      [own, imported] = [bucket!("Own"), bucket!("PP Import")]
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), world.cash, [own.id])
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), world.depot, [own.id])

      stored = fn name, account ->
        if name == account.name, do: {:existing, account.id}, else: {:create, name}
      end

      params =
        mapping(&stored.(&1, world.cash), &stored.(&1, world.depot))
        |> Map.merge(%{portfolio: {:existing, world.portfolio.id}, bucket_tag: imported.name})

      assert {{:ok, _result}, %{cash_accounts: 1, depots: 1, bookings: 13}} =
               attempt(sample(), params)

      assert tags() == %{
               depots: %{"Test-Depot" => [own.id], "Test-Depot-2" => [imported.id]},
               cash_accounts: %{"Test-Cash" => [own.id], "Test-Cash-2" => [imported.id]}
             }

      # A tag that names a stored bucket is that bucket.
      assert length(Buckets.list_buckets()) == 2
    end

    test "no bucket is created without a tag, nor when the import creates no account" do
      assert {{:ok, _result}, %{cash_accounts: 2}} =
               attempt(sample(), Map.put(all_created(), :bucket_tag, nil))

      assert Buckets.list_buckets() == []

      assert {{:ok, _result}, wrote} =
               attempt(sample(), Map.put(all_stored(), :bucket_tag, "Should Not Exist"))

      assert {wrote, Buckets.list_buckets()} == {%{}, []}
    end
  end

  defp names(records), do: records |> Enum.map(& &1.name) |> Enum.sort()

  # The buckets of every account, by its name.
  defp tags do
    %{
      depots:
        Map.new(
          Portfolios.list_securities_accounts(),
          &{&1.name, Buckets.depot_default_bucket_ids(&1.id)}
        ),
      cash_accounts:
        Map.new(
          Portfolios.list_cash_accounts(),
          &{&1.name, Buckets.cash_account_bucket_ids(&1.id)}
        )
    }
  end

  # User story (#533):
  # As a maintainer who edits and re-exports a Portfolio Performance file,
  # I want the same booking skipped although its decimals, its time or its
  # security's name are written differently, and another booking imported,
  # so that small edits of the export double nothing and lose nothing.
  test "a booking written differently is skipped, a different booking is not" do
    portfolio = portfolio!()

    json = fn day, shares, amount, time, name ->
      security = %{@arbolia | "name" => name}
      fields = %{"time" => time}
      file([purchase({"Depot", "Cash"}, security, {shares, amount}, day, fields)])
    end

    csv = fn price ->
      row = "2024-04-02 00:00:00;Kauf;Arbolia Inc.;10;#{price};1.500,00;;;1.500,00;Depot;Cash;;"
      parse!(csv([row]), "synthetic.csv")
    end

    first = json.("2024-04-01", "10", "1500.00", "10:00", "Arbolia Inc.")
    apply!(first, portfolio)
    # The price column holds six places.
    apply!(csv.("150,12345678"), portfolio)

    # Row 1 of a CSV is its header.
    for {what, again, row} <- [
          {"other decimals, time and name",
           json.("2024-04-01", "10.0", "1500", "11:11", "Arbolia Inc"), 1},
          {"a price that differs beyond the stored places", csv.("150,12345699"), 2}
        ] do
      assert {what, redrop!(again, portfolio)} == {what, %{row => :economics}}
    end

    other = json.("2024-04-01", "11", "1500.00", "10:00", "Arbolia Inc.")

    assert %{created_transactions: 1, skipped_duplicates: 0} = apply!(other, portfolio)
  end

  # User story:
  # As a local portfolio maintainer,
  # I want an import that fails on a row to leave nothing behind,
  # so that I can correct the file and import it again.
  test "a row the ledger refuses takes the whole import back" do
    %Preview{entries: entries} = preview = sample()
    {before, [last]} = Enum.split(entries, -1)
    broken = %{preview | entries: before ++ [%{last | quantity: Decimal.new("-1")}]}

    {answer, wrote} = attempt(broken, %{portfolio_id: portfolio!().id})

    assert {:error, %{row: 13, reason: {:insert_failed, _changeset}}} = answer
    assert wrote == %{}
  end

  # User story (#482):
  # As a maintainer importing an export that holds the odd zero-amount cash
  # row among thousands of good ones,
  # I want that row skipped and reported,
  # so that one degenerate row does not block my whole history. An amount is
  # judged as its column keeps it, at six places, a trade without one counts
  # as a cash row, and an outbound delivery needs none.
  test "a cash row whose amount is nothing is skipped by name, the rows beside it book" do
    portfolio = portfolio!()

    delivery = %{
      "type" => "OUTBOUND_DELIVERY",
      "portfolio" => "Depot",
      "date" => "2024-01-04",
      "currency" => "EUR",
      "shares" => num("5"),
      "security" => @arbolia
    }

    preview =
      file([
        purchase({"Depot", "Cash"}, @arbolia, {"10", "1000.00"}, "2024-01-02"),
        deposit("Cash", "0", "2024-01-03", %{"type" => "TAX"}),
        delivery,
        fee("Cash", "0.0000004", "2024-01-05"),
        fee("Cash", "0.0000005", "2024-01-06"),
        fee("Cash", "0.000001", "2024-01-07"),
        purchase({"Depot", "Cash"}, @arbolia, {"10", "0"}, "2024-01-08", %{"amount" => nil})
      ])

    assert %{total: %{unimportable: 3, new: 4}} =
             Imports.reimport_counts(preview, portfolio_id: portfolio.id)

    result = apply!(preview, portfolio)

    assert result.skipped_entries == [
             %{row: 2, reason: "skipped: zero or missing gross_amount for tax"},
             %{row: 4, reason: "skipped: zero or missing gross_amount for fee"},
             %{row: 7, reason: "skipped: zero or missing gross_amount for buy"}
           ]

    assert Enum.map(booked(portfolio), &{&1.type, digits(&1.gross_amount)}) == [
             {"buy", "1000"},
             {"outbound_delivery", nil},
             {"fee", "0.000001"},
             {"fee", "0.000001"}
           ]
  end

  # User story (#585, story 6.C-1):
  # As a local portfolio maintainer importing deliveries,
  # I want the price a delivery row states stored,
  # so that a delivery enters the holding at its real cost instead of zero.
  # An outbound delivery takes out the average cost, whatever its own price.
  test "a delivery's price is stored and enters the holding's cost; one without costs nothing" do
    portfolio = portfolio!()
    fund = "iShares Core Examplia World UCITS ETF"

    deliveries =
      parse!(
        csv([
          # The buy gives the created depot its cash account.
          "2024-01-15 10:01:00;Kauf;Arbolia Inc.;10;150,00;1.500,00;2,50;;1.502,50;Test-Depot;Test-Cash;;",
          "2024-09-04 00:00:00;Einlieferung;#{fund};5;100,50;502,50;;;502,50;Test-Depot;;;",
          "2024-10-01 00:00:00;Auslieferung;#{fund};2;110,00;220,00;;;220,00;Test-Depot;;;",
          "2024-11-01 00:00:00;Einlieferung;#{fund};1;;0,00;;;0,00;Test-Depot;;;"
        ]),
        "deliveries.csv"
      )

    assert apply!(deliveries, portfolio).skipped_entries == []

    assert Enum.map(booked(portfolio), &{&1.type, digits(&1.price)}) == [
             {"buy", "150"},
             {"inbound_delivery", "100.5"},
             {"outbound_delivery", "110"},
             {"inbound_delivery", nil}
           ]

    # 5 × 100.50 = 502.50, less 2 at the average of 100.50, plus 1 at nothing.
    fund_id = List.last(booked(portfolio)).security_id

    [holding] =
      Enum.filter(Ledger.holdings_for_portfolio(portfolio.id), &(&1.security_id == fund_id))

    assert {digits(holding.quantity), digits(holding.cost_basis), digits(holding.avg_cost)} ==
             {"4", "301.5", "75.375"}

    assert redrop!(deliveries, portfolio) == Map.new(2..5, &{&1, :hash})
  end

  describe "a bond's coupon" do
    @larkspur %{
      "name" => "Larkspur Rail AG 4,00 % Anleihe 2031",
      "isin" => "XSLARKSPUR33",
      "currency" => "EUR"
    }
    @wrenfield %{
      "name" => "Wrenfield Gardens AG 5,00 % Anleihe 2030",
      "isin" => "XSWRENFLD206",
      "currency" => "EUR"
    }

    # User story (#928; ADR-0051 I10):
    # As the operator importing a bond's history,
    # I want its coupon booked with the bond its row names, from either
    # format, and the account's own interest with none,
    # so that the coupon counts as that bond's income. Neither books on a
    # depot, and a depot the row names is not created for it (ADR-0050 §4).
    test "an interest row keeps the security it names, and no depot, from either format" do
      coupon =
        &interest("Coupon-Cash", "400.00", "2026-04-15", Map.put(&1, "security", @larkspur))

      account = interest("Coupon-Cash", "1.10", "2026-03-31")

      bought =
        purchase({"Coupon-Depot", "Coupon-Cash"}, @larkspur, {"100", "9955.00"}, "2025-03-10")

      files = [
        {"JSON", file([bought, account, coupon.(%{})])},
        {"JSON, a depot named",
         file([bought, account, coupon.(%{"portfolio" => "Coupon-Only-Depot"})])},
        {"CSV",
         parse!(
           csv([
             "2025-03-10 10:00:00;Kauf;#{@larkspur["name"]};100;99,50;9.950,00;5,00;;9.955,00;Coupon-Depot;Coupon-Cash;;",
             "2026-03-31 00:00:00;Zinsen;;;;1,10;;;1,10;Coupon-Cash;;;",
             "2026-04-15 09:30:00;Zinsen;#{@larkspur["name"]};;;400,00;;;400,00;Coupon-Cash;;;"
           ]),
           "coupon.csv"
         )}
      ]

      for {format, preview} <- files do
        portfolio = base_world(name: format).portfolio
        assert {format, apply_beside!(preview, portfolio).created_transactions} == {format, 3}
        [%{security_id: bond} | interest] = booked(portfolio)

        assert {format,
                Enum.map(
                  interest,
                  &{&1.type, digits(&1.gross_amount), &1.security_id, &1.securities_account_id}
                )} ==
                 {format, [{"interest", "1.1", nil, nil}, {"interest", "400", bond, nil}]}

        depots = names(Portfolios.list_securities_accounts_for_portfolio(portfolio.id))
        assert {format, depots} == {format, ["Coupon-Depot", "Main Depot"]}
      end
    end

    # User story (#928; ADR-0051 amendment point 4, ADR-0050 §6):
    # As the operator of two bonds that pay an equal coupon on the same day to
    # the same account,
    # I want both booked, each with its bond,
    # so that a coupon is never lost by being taken for the other bond's.
    test "two equal coupons of two bonds are two bookings, each with its bond" do
      portfolio = portfolio!()

      rows =
        for bond <- [@wrenfield, @larkspur],
            do:
              interest("Twin-Cash", "50.00", "2026-05-15", %{
                "time" => "08:00",
                "security" => bond
              })

      result = apply!(file(rows), portfolio)
      assert {result.created_transactions, result.collapsed_duplicates} == {2, []}

      paid = Enum.map(booked(portfolio), &Catalog.get_security!(&1.security_id).isin)
      assert Enum.sort(paid) == ["XSLARKSPUR33", "XSWRENFLD206"]
    end
  end

  describe "the result's lists" do
    # User story (E25 S5, F40):
    # As the operator re-importing a large export,
    # I want the result's lists in the file's row order, built without copying
    # every list on every row,
    # so that a large re-import finishes in time proportional to its size.
    test "skipped and duplicate rows are listed in the file's order" do
      portfolio = portfolio!()

      preview =
        file(for amount <- ["0", "10", "0", "20"], do: fee("Cash", amount, "2024-01-10"))

      assert Enum.map(apply!(preview, portfolio).skipped_entries, & &1.row) == [1, 3]

      again = apply!(preview, portfolio)
      assert Enum.map(again.skipped_entries, & &1.row) == [1, 3]
      assert Enum.map(again.duplicate_entries, & &1.row) == [2, 4]
    end

    # Sixteen times the rows is about sixteen times the work; a list copied on
    # every row makes it more than thirty times.
    test "a large import's result is built in linear time" do
      portfolio = portfolio!()
      %Preview{entries: [row]} = file([fee("Cash", "0", "2024-01-10")])

      # The work of the apply in reductions, the VM's own count of what this
      # process did: unlike a duration, it does not grow with the machine's load.
      work = fn rows ->
        preview = %Preview{entries: for(n <- 1..rows, do: %{row | source_row: n})}
        {:reductions, before} = Process.info(self(), :reductions)
        result = apply!(preview, portfolio)
        {:reductions, later} = Process.info(self(), :reductions)

        assert length(result.skipped_entries) == rows
        later - before
      end

      _warm = work.(100)
      small = work.(1_000)
      large = work.(16_000)

      assert large < small * 22, "16,000 rows took #{large} reductions against #{small} for 1,000"
    end
  end
end
