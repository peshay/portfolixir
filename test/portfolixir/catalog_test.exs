defmodule Portfolixir.CatalogTest do
  use Portfolixir.DataCase

  import ExUnit.CaptureLog
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 3]

  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecuritySearch.{Market, SearchResult}
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios

  @png <<137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8,
         6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 120, 156, 99, 250, 207, 0, 0,
         0, 3, 0, 1, 5, 12, 60, 192, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130>>

  describe "create_security/1" do
    test "creates with required fields and normalises codes" do
      assert {:ok, security} =
               Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                 name: "Arbolia Inc.",
                 ticker_symbol: "arbl",
                 currency_code: "usd",
                 asset_class: "equity"
               })

      assert security.ticker_symbol == "ARBL"
      assert security.currency_code == "USD"
      assert security.asset_class == "equity"
      assert security.is_retired == false
      assert security.attributes == %{}
    end

    test "rejects an unknown asset class" do
      assert {:error, changeset} =
               Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                 name: "Foo",
                 currency_code: "EUR",
                 asset_class: "yacht"
               })

      assert {"is invalid", _} = changeset.errors[:asset_class]
    end

    # User story:
    # As a local portfolio maintainer adding government bonds,
    # I want Portfolixir to classify obvious state debt as its own type,
    # so that the UI can use the ISIN country code for a flag fallback.
    #
    # Acceptance criteria:
    # - `government_bond` is an accepted asset class.
    # - A clearly named government bond without an explicit type is inferred
    #   as `government_bond`.
    # - The ISIN is still normalized independently of the inferred type.
    test "accepts and infers government bond asset class" do
      assert {:ok, explicit} =
               Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                 name: "Gravonia Federal Bond",
                 isin: "deexmpl20530",
                 currency_code: "EUR",
                 asset_class: "government_bond"
               })

      assert explicit.asset_class == "government_bond"
      assert explicit.isin == "DEEXMPL20530"

      assert {:ok, inferred} =
               Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                 name: "Republic of Examplia 0% 2034",
                 isin: "DEEXMPL20340",
                 currency_code: "EUR"
               })

      assert inferred.asset_class == "government_bond"
    end

    test "infers Portfolio Performance style ETF, crypto and state-bond names" do
      examples = [
        {"iShares Core Examplia Emerging Markets IMI UCITS ETF", "IEEXMPL20026", "etf"},
        {"Vanguard Examplia Em.Markets U.ETF Registered Shares USD Acc.oN", "IEEXMPL20034",
         "etf"},
        {"AIS-Amundi Index Examplia World Act.Nom.UCITS ETF DR D oN", "LUEXMPL20067", "etf"},
        {"Amu.Examplia Wld Inds Screened UETF Reg.Shs UCITS ETF Acc o.N.", "IEEXMPL20042", "etf"},
        {"Bitcoin", nil, "crypto"},
        {"Anleihe USA 21/47", "USEXMPL21490", "government_bond"},
        {"Anleihe Norwegen 23/41", "XSEXMPL23417", "government_bond"},
        {"Anleihe Singapur 17/43", "XSEXMPL17435", "government_bond"}
      ]

      for {name, isin, expected_class} <- examples do
        assert {:ok, security} =
                 Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                   name: name,
                   isin: isin,
                   currency_code: "EUR",
                   provider: "portfolio_performance"
                 })

        assert security.asset_class == expected_class
      end
    end

    # User story:
    # As a local portfolio maintainer creating a security,
    # I want logo lookup to start automatically after the record is inserted,
    # so that I don't have to run "Update logo" row by row.
    #
    # Acceptance criteria:
    # - With logo discovery enabled, `create_security/1` starts background
    #   logo lookup after insert.
    # - Tests pass a Req plug and temporary storage, so no external network is used.
    # - The stored security gets `attributes["logo_path"]`.
    test "starts automatic logo discovery after creating a security" do
      prior_enabled = Application.get_env(:portfolixir, :enable_logo_discovery, false)
      prior_opts = Application.get_env(:portfolixir, :logo_discovery_opts, [])

      tmp =
        Path.join(
          System.tmp_dir!(),
          "portfolixir-auto-logo-#{System.unique_integer([:positive])}"
        )

      stub = [
        plug: fn conn ->
          cond do
            conn.request_path =~ "/api/rest_v1/page/summary/" ->
              conn
              |> Plug.Conn.put_resp_content_type("application/json")
              |> Plug.Conn.send_resp(
                200,
                Jason.encode!(%{
                  "originalimage" => %{"source" => "https://example.test/logo.png"}
                })
              )

            conn.request_path == "/logo.png" ->
              conn
              |> Plug.Conn.put_resp_content_type("image/png")
              |> Plug.Conn.send_resp(200, @png)
          end
        end
      ]

      Application.put_env(:portfolixir, :enable_logo_discovery, true)
      Application.put_env(:portfolixir, :logo_discovery_opts, req: stub, storage_dir: tmp)

      try do
        assert {:ok, security} =
                 Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
                   name: "Automatic Logo Inc.",
                   currency_code: "USD",
                   asset_class: "equity"
                 })

        assert wait_until(fn ->
                 Catalog.get_security(security.id).attributes["logo_path"]
               end) == "/security_logos/#{security.id}.png"

        assert File.exists?(Path.join(tmp, "#{security.id}.png"))
      after
        Application.put_env(:portfolixir, :enable_logo_discovery, prior_enabled)
        Application.put_env(:portfolixir, :logo_discovery_opts, prior_opts)
        File.rm_rf(tmp)
      end
    end
  end

  describe "list_securities/1" do
    setup do
      {:ok, a} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Arbolia Inc.",
          ticker_symbol: "ARBL",
          isin: "USEXMPL10014",
          currency_code: "USD",
          asset_class: "equity"
        })

      {:ok, b} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Bitcoin",
          ticker_symbol: "BTC",
          currency_code: "EUR",
          asset_class: "crypto",
          attributes: %{"exchange_name" => "Coinbase"}
        })

      {:ok, c} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Cragmoor",
          ticker_symbol: "CRGM",
          currency_code: "USD",
          asset_class: "equity",
          is_retired: true
        })

      %{a: a, b: b, c: c}
    end

    test "query filters by name/ticker/isin/wkn (case-insensitive)", %{a: a} do
      assert [^a] = Catalog.list_securities(query: "arbolia")
      assert [^a] = Catalog.list_securities(query: "usexmpl")
    end

    # User story (PR #1102):
    # As a caller of the securities read, the catalog-hygiene checks among
    # them,
    # I want to narrow it by the retired flag in both directions,
    # so that a retired security can be left out — or found — in the query,
    # before any limit or offset cuts the page.
    #
    # Acceptance criteria:
    # - is_retired: true lists only the retired security, false only the
    #   others, and without the option every security is listed.
    test "is_retired narrows the read in both directions", %{a: a, b: b, c: c} do
      assert Catalog.list_securities(is_retired: true) == [c]
      assert Catalog.list_securities(is_retired: false) == [a, b]
      assert Catalog.list_securities() == [a, b, c]
    end

    # User story (closing act, EH-3):
    # As the operator (or a crafted link) searching with text the database
    # cannot hold,
    # I want the search to find nothing instead of failing,
    # so that a NUL byte or broken UTF-8 in a search box, a URL or a filter
    # never crashes the page (E25 G24's read side).
    #
    # Acceptance criteria:
    # - A query and a text filter value carrying NUL or invalid UTF-8 match
    #   nothing; the rest of the list is unaffected.
    test "a query or filter value the database cannot hold matches nothing", %{a: a} do
      for bad <- ["a\u0000b", "Arbolia" <> <<0>>, <<0xFF, 0xFE>>] do
        assert Catalog.list_securities(query: bad) == []

        assert Catalog.list_securities(filters: [%{key: :name, op: :contains, value: bad}]) ==
                 []

        assert Catalog.list_securities(filters: [%{key: :name, op: :eq, value: bad}]) == []
      end

      assert [^a] = Catalog.list_securities(query: "arbolia")
    end

    test "enum filter on asset_class returns matching rows", %{b: b} do
      assert [^b] =
               Catalog.list_securities(filters: [%{key: :asset_class, op: :eq, value: "crypto"}])
    end

    test "boolean filter on is_retired", %{c: c} do
      assert [^c] =
               Catalog.list_securities(filters: [%{key: :is_retired, op: :is_true, value: true}])
    end

    test "JSONB attribute filter is rejected by the whitelist (not filterable in v1)", %{
      a: a,
      b: b,
      c: c
    } do
      # Filter is dropped with a warning — list returns everything unfiltered.
      {results, log} =
        with_log(fn ->
          Catalog.list_securities(
            filters: [%{key: :attr_exchange_name, op: :eq, value: "Coinbase"}],
            sort: {:name, :asc}
          )
        end)

      assert [^a, ^b, ^c] = results
      assert log =~ "dropping invalid security filter"
      assert log =~ ~s(value: "Coinbase")
    end

    test "invalid filters are silently dropped", %{a: a, b: b, c: c} do
      # gt on a string field is not allowed → filter is dropped, all rows returned
      {results, log} =
        with_log(fn ->
          Catalog.list_securities(
            filters: [%{key: :name, op: :gt, value: "A"}],
            sort: {:name, :asc}
          )
        end)

      assert [^a, ^b, ^c] = results
      assert log =~ "dropping invalid security filter"
      assert log =~ "op: :gt"
    end

    test "unknown sort key falls back to name asc", %{a: a, b: b, c: c} do
      assert [^a, ^b, ^c] = Catalog.list_securities(sort: {:nope, :asc})
    end

    test "sort by ticker_symbol descending", %{a: a, b: b, c: c} do
      assert [^c, ^b, ^a] = Catalog.list_securities(sort: {:ticker_symbol, :desc})
    end

    # User story:
    # As a local portfolio maintainer,
    # I want to filter the securities list by current holding status,
    # so that I can separate active positions from sold-out or never-held securities.
    #
    # Acceptance criteria:
    # - `:held` returns securities with a non-zero derived net quantity (every
    #   quantity-moving kind, deliveries included — see HeldSecuritiesTest).
    # - `:not_held` returns securities with zero or no derived quantity.
    # - `:all` keeps the existing unfiltered list behavior.
    test "filters by derived holding status", %{a: a, b: b, c: c} do
      {portfolio, cash_account, depot} = create_trade_accounts()

      assert {:ok, _} =
               Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
                 portfolio_id: portfolio.id,
                 securities_account_id: depot.id,
                 cash_account_id: cash_account.id,
                 security_id: a.id,
                 type: "buy",
                 date: ~D[2026-01-02],
                 quantity: Decimal.new("3"),
                 price: Decimal.new("10"),
                 fees: Decimal.new("0"),
                 taxes: Decimal.new("0"),
                 currency_code: "EUR"
               })

      assert {:ok, _} =
               Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
                 portfolio_id: portfolio.id,
                 securities_account_id: depot.id,
                 cash_account_id: cash_account.id,
                 security_id: b.id,
                 type: "buy",
                 date: ~D[2026-01-03],
                 quantity: Decimal.new("2"),
                 price: Decimal.new("20"),
                 fees: Decimal.new("0"),
                 taxes: Decimal.new("0"),
                 currency_code: "EUR"
               })

      assert {:ok, _} =
               Ledger.create_transaction(Portfolixir.Actor.owner_ui(), %{
                 portfolio_id: portfolio.id,
                 securities_account_id: depot.id,
                 cash_account_id: cash_account.id,
                 security_id: b.id,
                 type: "sell",
                 date: ~D[2026-01-04],
                 quantity: Decimal.new("2"),
                 price: Decimal.new("21"),
                 fees: Decimal.new("0"),
                 taxes: Decimal.new("0"),
                 currency_code: "EUR"
               })

      assert [^a] = Catalog.list_securities(holding_status: :held, sort: {:name, :asc})
      assert [^b, ^c] = Catalog.list_securities(holding_status: :not_held, sort: {:name, :asc})
      assert [^a, ^b, ^c] = Catalog.list_securities(holding_status: :all, sort: {:name, :asc})
    end
  end

  # User story (#1294):
  # As a reader who pages through the securities,
  # I want every sort to break its ties by id,
  # so that a walk by limit and offset returns each security once, in the
  # same order on every read.
  #
  # Acceptance criteria:
  # - Securities that tie on the sort key (a column, a number or a text among
  #   the attributes nobody set, one latest price, a figure nobody has) come
  #   in ascending id, whichever the sort's direction, though an edit left
  #   their rows in another order in the table.
  # - A page cut by limit and offset is a slice of that order.
  test "every sort breaks its ties by ascending id" do
    [first | _] =
      securities =
      for _n <- 1..5 do
        security = create_security!(name: "Tied Security", ticker: nil)
        put_quote!(security, ~D[2026-02-10], "10")
        security
      end

    {:ok, _} = Catalog.update_security(Portfolixir.Actor.owner_ui(), first, %{note: "edited"})
    ids = securities |> Enum.map(& &1.id) |> Enum.sort()

    sorts = [
      nil,
      {:name, :asc},
      {:name, :desc},
      {:currency_code, :asc},
      {:currency_code, :desc},
      {:asset_class, :desc},
      {:attr_market_cap_rank, :asc},
      {:attr_market_cap_rank, :desc},
      {:attr_exchange_name, :asc},
      {:attr_exchange_name, :desc},
      {:latest_price, :asc},
      {:latest_price, :desc},
      {:performance_1y, :asc},
      {:performance_1y, :desc}
    ]

    read = fn opts ->
      opts |> Catalog.list_securities_with_metrics() |> Enum.map(& &1.security.id)
    end

    assert Map.new(sorts, &{&1, read.(sort: &1)}) == Map.new(sorts, &{&1, ids})

    page = Enum.slice(ids, 1, 2)
    paged = Map.new(sorts, &{&1, read.(sort: &1, limit: 2, offset: 1)})
    assert paged == Map.new(sorts, &{&1, page})
  end

  describe "create_from_search_result/3" do
    test "creates a new security with provider+online_id attribution" do
      result = %SearchResult{
        provider: :portfolio_performance,
        online_id: "uuid-1",
        name: "Test Inc.",
        isin: "US0000000001",
        ticker_symbol: "TST",
        asset_class: "equity",
        currency_code: "USD",
        feed: "PORTFOLIO_PERFORMANCE",
        markets: []
      }

      assert {:ok, security} =
               Catalog.create_from_search_result(Portfolixir.Actor.owner_ui(), result)

      assert security.provider == "portfolio_performance"
      assert security.online_id == "uuid-1"
      assert security.feed == "PORTFOLIO_PERFORMANCE"
    end

    test "returns :conflict when provider+online_id already exists" do
      result = %SearchResult{
        provider: :portfolio_performance,
        online_id: "uuid-dup",
        name: "Dup Inc.",
        ticker_symbol: "DUP",
        asset_class: "equity",
        currency_code: "USD",
        feed: "PORTFOLIO_PERFORMANCE",
        markets: []
      }

      assert {:ok, _existing} =
               Catalog.create_from_search_result(Portfolixir.Actor.owner_ui(), result)

      assert {:conflict, conflict} =
               Catalog.create_from_search_result(Portfolixir.Actor.owner_ui(), result)

      assert conflict.online_id == "uuid-dup"
    end

    test "returns :conflict on ISIN match without online_id" do
      {:ok, _existing} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Foo SA",
          ticker_symbol: "FOO",
          currency_code: "EUR",
          asset_class: "equity",
          isin: "DE0000000001"
        })

      result = %SearchResult{
        provider: :portfolio_performance,
        online_id: nil,
        name: "Foo SA",
        isin: "DE0000000001",
        ticker_symbol: "FOO",
        currency_code: "EUR",
        feed: "PORTFOLIO_PERFORMANCE",
        markets: []
      }

      assert {:conflict, _} =
               Catalog.create_from_search_result(Portfolixir.Actor.owner_ui(), result)
    end
  end

  describe "merge_search_result/3" do
    test "updates online fields and merges attributes without clobbering note" do
      {:ok, existing} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Foo",
          ticker_symbol: "FOO",
          currency_code: "EUR",
          asset_class: "equity",
          isin: "DE0000000002",
          note: "user note",
          attributes: %{"local" => "keep"}
        })

      result = %SearchResult{
        provider: :portfolio_performance,
        online_id: "uuid-merge",
        name: "Foo NEW",
        isin: "DE0000000002",
        currency_code: "EUR",
        ticker_symbol: "FOO",
        asset_class: "equity",
        feed: "PORTFOLIO_PERFORMANCE",
        markets: [%Market{symbol: "FOO", currency_code: "EUR", exchange_name: "Xetra"}]
      }

      assert {:ok, updated} =
               Catalog.merge_search_result(
                 Portfolixir.Actor.owner_ui(),
                 existing,
                 result,
                 hd(result.markets)
               )

      assert updated.note == "user note"
      assert updated.online_id == "uuid-merge"
      assert updated.attributes["local"] == "keep"
      assert updated.attributes["exchange_name"] == "Xetra"
    end

    # User story (#1146):
    # As the operator who merges a search result's online fields into a
    # security the new-security dialog found,
    # I want the merge to keep what another writer stored in the security's
    # attributes while the dialog was open,
    # so that a change a second tab, the logo discovery or the logo
    # reconciliation made is not undone by the map the dialog loaded.
    #
    # Acceptance criteria:
    # - The merge writes only the attribute keys the search result sets, into
    #   the attributes as stored when the write locks the row.
    # - A key another writer changed or removed after the dialog loaded the
    #   security keeps that change; a key it added stays; the logo
    #   bookkeeping written meanwhile stays.
    test "keeps attributes written while the dialog was open" do
      {:ok, loaded} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Fennmoor Werke AG",
          ticker_symbol: "FNW",
          currency_code: "EUR",
          asset_class: "equity",
          attributes: %{"local" => "as loaded", "dropped" => "as loaded"}
        })

      {:ok, changed} =
        Catalog.update_security(Portfolixir.Actor.owner_ui(), loaded, %{
          attributes: %{"local" => "changed meanwhile", "dropped" => nil, "added" => "meanwhile"}
        })

      {:ok, _logo} =
        Catalog.put_logo_attributes(changed, %{
          "logo_path" => "logos/fnw.png",
          "logo_source" => "test"
        })

      result = %SearchResult{
        provider: :portfolio_performance,
        online_id: "uuid-fennmoor",
        name: "Fennmoor Werke AG",
        currency_code: "EUR",
        ticker_symbol: "FNW",
        asset_class: "equity",
        feed: "PORTFOLIO_PERFORMANCE",
        markets: [%Market{symbol: "FNW", currency_code: "EUR", exchange_name: "Xetra"}]
      }

      assert {:ok, merged} =
               Catalog.merge_search_result(
                 Portfolixir.Actor.owner_ui(),
                 loaded,
                 result,
                 hd(result.markets)
               )

      assert merged.online_id == "uuid-fennmoor"

      assert merged.attributes == %{
               "local" => "changed meanwhile",
               "added" => "meanwhile",
               "exchange_name" => "Xetra",
               "logo_path" => "logos/fnw.png",
               "logo_source" => "test"
             }

      assert Repo.get!(Security, loaded.id).attributes == merged.attributes
    end
  end

  describe "backfill_inferred_asset_classes/0" do
    # User story:
    # As a local portfolio maintainer,
    # I want imported securities to be filterable by their inferred asset class,
    # so that a security shown as ETF is also returned when I filter for ETF.
    #
    # Acceptance criteria:
    # - Legacy rows with asset_class = nil get the inferred class persisted.
    # - After backfill, the column-backed asset_class filter returns the row.
    # - Rows with an explicit class, or no inferable class, are left unchanged.
    test "persists inferred classes so display and filters agree" do
      legacy = legacy_security_without_asset_class("iShares Core Examplia World UCITS ETF")
      etf_filter = [%{key: :asset_class, op: :eq, value: "etf"}]

      assert Security.effective_asset_class(legacy) == "etf"
      assert is_nil(legacy.asset_class)
      assert [] == Catalog.list_securities(filters: etf_filter)

      assert 1 == backfill_as_migration()

      assert Repo.get!(Security, legacy.id).asset_class == "etf"
      assert [%{id: id}] = Catalog.list_securities(filters: etf_filter)
      assert id == legacy.id
    end

    test "leaves explicit and non-inferable asset classes unchanged" do
      {:ok, explicit} =
        Catalog.create_security(Portfolixir.Actor.owner_ui(), %{
          name: "Arbolia Inc.",
          ticker_symbol: "ARBL",
          currency_code: "USD",
          asset_class: "equity"
        })

      mystery = legacy_security_without_asset_class("Mystery Holding 2030")
      assert is_nil(Security.effective_asset_class(mystery))

      assert 0 == backfill_as_migration()

      assert Repo.get!(Security, explicit.id).asset_class == "equity"
      assert is_nil(Repo.get!(Security, mystery.id).asset_class)
    end
  end

  # Simulates a security imported before asset-class inference: a persisted row
  # whose name implies a class but whose asset_class column is nil. Created
  # through the journaled actor-first writes (the `securities` table is
  # guard-armed, FR-28): `create_security/2` infers and persists a class on
  # write, then `set_asset_class/3` clears it back to nil — reproducing the
  # legacy state without a raw, un-journaled `Repo.update`.
  defp legacy_security_without_asset_class(name) do
    actor = Portfolixir.Actor.owner_ui()

    {:ok, security} =
      Catalog.create_security(actor, %{name: name, currency_code: "EUR"})

    Catalog.set_asset_class(actor, [security.id], nil)
    Catalog.get_security!(security.id)
  end

  # `backfill_inferred_asset_classes/0` is a migration-only data backfill that
  # writes `securities` via un-journaled `update_all`. Real migrations run before
  # the `securities` guard trigger is armed (FR-28); to exercise the backfill's
  # inference logic against the already-armed test database we replay the
  # migration environment with the documented escape hatch
  # (`session_replication_role = replica`, ADR-0017), then restore it.
  defp backfill_as_migration do
    {:ok, count} =
      Repo.transaction(fn ->
        Repo.query!("SET LOCAL session_replication_role = replica")
        count = Catalog.backfill_inferred_asset_classes()
        Repo.query!("SET LOCAL session_replication_role = DEFAULT")
        count
      end)

    count
  end

  defp create_trade_accounts do
    assert {:ok, portfolio} =
             Portfolios.create_portfolio(Portfolixir.Actor.owner_ui(), %{
               name: "Holding Filter Portfolio",
               base_currency_code: "EUR"
             })

    assert {:ok, cash_account} =
             Portfolios.create_cash_account(Portfolixir.Actor.owner_ui(), %{
               portfolio_id: portfolio.id,
               name: "Holding Filter Cash",
               currency_code: "EUR"
             })

    assert {:ok, depot} =
             Portfolios.create_securities_account(Portfolixir.Actor.owner_ui(), %{
               portfolio_id: portfolio.id,
               cash_account_id: cash_account.id,
               name: "Holding Filter Depot"
             })

    {portfolio, cash_account, depot}
  end

  defp wait_until(fun, attempts \\ 30)

  defp wait_until(fun, attempts) when attempts > 0 do
    case fun.() do
      nil ->
        Process.sleep(25)
        wait_until(fun, attempts - 1)

      false ->
        Process.sleep(25)
        wait_until(fun, attempts - 1)

      value ->
        value
    end
  end

  defp wait_until(_fun, 0), do: nil
end
