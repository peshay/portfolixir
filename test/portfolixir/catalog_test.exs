defmodule Portfolixir.CatalogTest do
  # The catalog's create, list, search-result and backfill calls. What a field
  # accepts stands in catalog/security_test.exs, which class a name gives in
  # catalog/security_asset_class_inference_test.exs. ISINs are unique
  # instance-wide, so these are this file's own.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog
  import Portfolixir.StoredRows, only: [overwrite!: 2, under_actor!: 1]
  import Portfolixir.WorldFixtures, only: [create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecuritySearch.{Market, SearchResult}

  defp create!(attrs) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), Map.merge(%{currency_code: "EUR"}, attrs))

    security
  end

  defp names(securities), do: Enum.map(securities, & &1.name)

  # User story:
  # As a local portfolio maintainer adding a security by hand,
  # I want its codes stored in one spelling and its flags off,
  # so that it is found and listed like every other one.
  test "a new security stores its codes upcased and starts active, no benchmark" do
    security =
      create!(%{
        name: "Gravonia Federal Bond",
        ticker_symbol: "gfbd",
        isin: "decatalog008",
        currency_code: "usd",
        asset_class: "government_bond"
      })

    assert {security.ticker_symbol, security.isin, security.currency_code} ==
             {"GFBD", "DECATALOG008", "USD"}

    assert {security.asset_class, security.is_retired, security.is_benchmark} ==
             {"government_bond", false, false}

    assert security.attributes == %{}

    unknown = %{name: "Foo", currency_code: "EUR", asset_class: "yacht"}
    assert {:error, changeset} = Catalog.create_security(Actor.owner_ui(), unknown)
    assert errors_on(changeset) == %{asset_class: ["is invalid"]}
  end

  # User story:
  # As a local portfolio maintainer importing from Portfolio Performance,
  # I want a security without a class stored with the one its name says,
  # so that the list shows a state bond's flag and finds an ETF as an ETF.
  test "a security created without a class stores the one its name gives" do
    for {name, class} <- [
          {"iShares Core Examplia Emerging Markets IMI UCITS ETF", "etf"},
          {"Vanguard Examplia Em.Markets U.ETF Registered Shares USD Acc.oN", "etf"},
          {"AIS-Amundi Index Examplia World Act.Nom.UCITS ETF DR D oN", "etf"},
          {"Amu.Examplia Wld Inds Screened UETF Reg.Shs UCITS ETF Acc o.N.", "etf"},
          {"Bitcoin", "crypto"},
          {"Republic of Examplia 0% 2034", "government_bond"},
          {"Anleihe USA 21/47", "government_bond"},
          {"Anleihe Norwegen 23/41", "government_bond"},
          {"Anleihe Singapur 17/43", "government_bond"},
          {"Mystery Holding", nil}
        ] do
      security = create!(%{name: name, provider: "portfolio_performance"})
      assert {name, security.asset_class} == {name, class}
    end
  end

  # User story (#766):
  # As the operator whose securities carry a stored logo,
  # I want an update of a security's attributes to change the keys it names,
  # so that an edit neither wipes what a provider wrote nor takes the logo's
  # own bookkeeping.
  #
  # Acceptance criteria:
  # - Named keys merge into the stored map; null removes the key it is given
  #   for, and in place of the whole map replaces nothing.
  # - The `logo_*` keys are the logo's: an update neither sets nor changes one.
  test "an update merges the attributes and leaves the logo's own" do
    actor = Portfolixir.Actor.owner_ui()
    sector = %{"sector" => "Technology", "region" => "EU"}

    {:ok, security} =
      Catalog.create_security(actor, %{name: "Attr Co", currency_code: "EUR", attributes: sector})

    logo = %{"logo_path" => "/security_logos/attr.png", "logo_source" => "wikipedia"}
    {:ok, security} = Catalog.put_logo_attributes(security, logo)

    forged = %{"logo_path" => "logos/other.png", "logo_source" => "manual", "logo_locked" => true}
    named = %{"sector" => "Health", "region" => nil}

    assert {:ok, security} =
             Catalog.update_security(actor, security, %{attributes: Map.merge(forged, named)})

    merged = Map.put(logo, "sector", "Health")
    assert security.attributes == merged

    assert {:ok, %{attributes: ^merged}} =
             Catalog.update_security(actor, security, %{attributes: nil})
  end

  describe "list_securities/1" do
    setup do
      create!(%{
        name: "Arbolia Inc.",
        ticker_symbol: "TREE",
        isin: "DECATALOG016",
        wkn: "WOOD42",
        asset_class: "equity"
      })

      create!(%{
        name: "Bitcoin",
        ticker_symbol: "BTC",
        asset_class: "crypto",
        attributes: %{"exchange_name" => "Coinbase"}
      })

      create!(%{
        name: "Cragmoor",
        ticker_symbol: "CRGM",
        asset_class: "equity",
        is_retired: true
      })

      # Text keys, as the API hands them over.
      {:ok, _benchmark} =
        Catalog.create_security(Actor.owner_ui(), %{
          "name" => "Dunmere World Index",
          "ticker_symbol" => "AXDW",
          "currency_code" => "EUR",
          "asset_class" => "etf",
          "is_benchmark" => true
        })

      %{all: ["Arbolia Inc.", "Bitcoin", "Cragmoor", "Dunmere World Index"]}
    end

    # User story:
    # As the operator looking for a security,
    # I want a part of its name or of any code it goes by to find it,
    # so that I need not know which of them I remember.
    #
    # Acceptance criteria (closing act, EH-3; E25 G24's read side):
    # - A text the database cannot hold (a NUL byte, broken UTF-8) in a search
    #   box, a link or a filter finds nothing instead of failing.
    test "a query finds a part of the name, ISIN, ticker or WKN, in any case" do
      for {query, found} <- [
            {"arBOL", ["Arbolia Inc."]},
            {"decatalog01", ["Arbolia Inc."]},
            {"tree", ["Arbolia Inc."]},
            {"ood4", ["Arbolia Inc."]},
            {"moor", ["Cragmoor"]},
            {"no such", []},
            {"a\u0000b", []},
            {"Arbolia" <> <<0>>, []},
            {<<0xFF, 0xFE>>, []}
          ] do
        assert {query, names(Catalog.list_securities(query: query))} == {query, found}
      end

      for bad <- ["Arbolia" <> <<0>>, <<0xFF, 0xFE>>], op <- [:contains, :eq] do
        filter = %{key: :name, op: op, value: bad}
        assert {filter, Catalog.list_securities(filters: [filter])} == {filter, []}
      end
    end

    # User story (#572, ADR-0046 §1; PR #1102):
    # As a caller of the securities read, the catalog-hygiene checks among
    # them,
    # I want to narrow it by the retired and the benchmark flag in both
    # directions, or by a field's value,
    # so that a retired security or a benchmark can be left out — or found — in
    # the query, before any limit or offset cuts the page.
    test "a flag or a filter narrows the list, both ways", %{all: all} do
      for {options, listed} <- [
            {[], all},
            {[is_retired: true], ["Cragmoor"]},
            {[is_retired: false], all -- ["Cragmoor"]},
            {[is_benchmark: true], ["Dunmere World Index"]},
            {[is_benchmark: false], all -- ["Dunmere World Index"]},
            {[holding_status: :all], all},
            {[filters: [%{key: :asset_class, op: :eq, value: "crypto"}]], ["Bitcoin"]},
            {[filters: [%{key: :is_retired, op: :is_true, value: true}]], ["Cragmoor"]}
          ] do
        assert {options, names(Catalog.list_securities(options))} == {options, listed}
      end

      [benchmark] = Catalog.list_securities(is_benchmark: true)
      {:ok, _} = Catalog.update_security(Actor.owner_ui(), benchmark, %{is_benchmark: false})
      assert Catalog.list_securities(is_benchmark: true) == []
    end

    # Which filters a field allows stands in catalog/security_fields_test.exs.
    test "a filter its field does not allow is dropped with a warning", %{all: all} do
      for {filter, logged} <- [
            {%{key: :attr_exchange_name, op: :eq, value: "Coinbase"}, ~s(value: "Coinbase")},
            {%{key: :name, op: :gt, value: "A"}, "op: :gt"}
          ] do
        {listed, log} = with_log(fn -> Catalog.list_securities(filters: [filter]) end)

        assert {filter, names(listed)} == {filter, all}
        assert log =~ "dropping invalid security filter"
        assert log =~ logged
      end
    end

    test "a sort orders the list, an unknown one by name", %{all: all} do
      for {sort, listed} <- [
            {{:name, :desc}, Enum.reverse(all)},
            {{:nope, :desc}, all},
            {{:ticker_symbol, :asc},
             ["Dunmere World Index", "Bitcoin", "Cragmoor", "Arbolia Inc."]},
            {{:ticker_symbol, :desc},
             ["Arbolia Inc.", "Cragmoor", "Bitcoin", "Dunmere World Index"]}
          ] do
        assert {sort, names(Catalog.list_securities(sort: sort))} == {sort, listed}
      end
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

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), first, %{note: "edited"})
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

  # User story:
  # As a local portfolio maintainer adding a security from a search hit,
  # I want it stored with where it came from, and one I already have shown to
  # me instead,
  # so that the quote sync knows its feed and no security is stored twice.
  describe "create_from_search_result/3" do
    defp hit(fields) do
      struct!(
        %SearchResult{
          provider: :portfolio_performance,
          name: "Fennmoor Werke AG",
          asset_class: "equity",
          currency_code: "EUR",
          feed: "PORTFOLIO_PERFORMANCE"
        },
        fields
      )
    end

    test "a new security carries its provider, online id and feed" do
      assert {:ok, security} =
               Catalog.create_from_search_result(Actor.owner_ui(), hit(online_id: "uuid-1"))

      assert {security.provider, security.online_id, security.feed} ==
               {"portfolio_performance", "uuid-1", "PORTFOLIO_PERFORMANCE"}
    end

    test "a hit that shares an online id, an ISIN or a ticker with a security is a conflict" do
      existing =
        create!(%{
          name: "Stored AG",
          provider: "portfolio_performance",
          online_id: "uuid-1",
          isin: "DECATALOG024",
          ticker_symbol: "STRD"
        })

      # Each row shares one key only, and differs in the others.
      for shared <- [
            [online_id: "uuid-1", isin: "DECATALOG032", ticker_symbol: "FNW"],
            [online_id: "uuid-2", isin: "DECATALOG024", ticker_symbol: "FNW"],
            [online_id: nil, isin: nil, ticker_symbol: "STRD"]
          ] do
        answer = Catalog.create_from_search_result(Actor.owner_ui(), hit(shared))
        assert {shared, answer} == {shared, {:conflict, existing}}
      end

      other_currency = hit(ticker_symbol: "STRD", currency_code: "USD")
      assert {:ok, _} = Catalog.create_from_search_result(Actor.owner_ui(), other_currency)
    end
  end

  # User story (#1146):
  # As the operator who merges a search result's online fields into a
  # security the new-security dialog found,
  # I want the merge to keep my note and what another writer stored in the
  # security's attributes while the dialog was open,
  # so that a change a second tab, the logo discovery or the logo
  # reconciliation made is not undone by the map the dialog loaded.
  #
  # Acceptance criteria:
  # - The merge writes only the attribute keys the search result sets, into
  #   the attributes as stored when the write locks the row.
  # - A key another writer changed or removed after the dialog loaded the
  #   security keeps that change; a key it added stays; the logo
  #   bookkeeping written meanwhile stays.
  test "merging a search result keeps the note and what was written meanwhile" do
    loaded =
      create!(%{
        name: "Fennmoor Werke",
        ticker_symbol: "FNW",
        asset_class: "equity",
        note: "user note",
        attributes: %{"local" => "as loaded", "dropped" => "as loaded"}
      })

    {:ok, changed} =
      Catalog.update_security(Actor.owner_ui(), loaded, %{
        attributes: %{"local" => "changed meanwhile", "dropped" => nil, "added" => "meanwhile"}
      })

    {:ok, _logo} =
      Catalog.put_logo_attributes(changed, %{
        "logo_path" => "logos/fnw.png",
        "logo_source" => "test"
      })

    market = %Market{symbol: "FNW", currency_code: "EUR", exchange_name: "Xetra"}
    result = hit(online_id: "uuid-fennmoor", ticker_symbol: "FNW", markets: [market])

    assert {:ok, _merged} =
             Catalog.merge_search_result(Actor.owner_ui(), loaded, result, market)

    stored = Repo.get!(Security, loaded.id)

    assert {stored.name, stored.online_id, stored.note} ==
             {"Fennmoor Werke AG", "uuid-fennmoor", "user note"}

    assert stored.attributes == %{
             "local" => "changed meanwhile",
             "added" => "meanwhile",
             "exchange_name" => "Xetra",
             "logo_path" => "logos/fnw.png",
             "logo_source" => "test"
           }
  end

  # User story:
  # As a local portfolio maintainer,
  # I want securities stored before their class was inferred to get it once,
  # so that a security shown as ETF is also returned when I filter for ETF.
  #
  # Acceptance criteria:
  # - A row without a class gets the one its name gives, and the class filter
  #   returns it.
  # - A row with a class, whatever its name says, and one whose name gives
  #   none are left unchanged.
  test "the backfill stores the inferred class of the securities without one" do
    [legacy, _classed, _unclear] =
      for {name, class} <- [
            {"iShares Core Examplia World UCITS ETF", nil},
            {"Muster Industrie AG", "fund"},
            {"Mystery Holding 2030", nil}
          ],
          do: %{name: name} |> create!() |> overwrite!(asset_class: class)

    etfs = [filters: [%{key: :asset_class, op: :eq, value: "etf"}]]
    assert Security.effective_asset_class(legacy) == "etf"
    assert Catalog.list_securities(etfs) == []

    # A migration writes past the journal; the guard asks for an actor.
    assert under_actor!(&Catalog.backfill_inferred_asset_classes/0) == 1

    assert names(Catalog.list_securities(etfs)) == [legacy.name]

    assert Map.new(Catalog.list_securities(), &{&1.name, &1.asset_class}) == %{
             "Muster Industrie AG" => "fund",
             "Mystery Holding 2030" => nil,
             "iShares Core Examplia World UCITS ETF" => "etf"
           }
  end
end
