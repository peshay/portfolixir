defmodule Portfolixir.Catalog.LogoLookupTest do
  # What each source makes of an answer stands in its own file in logo_lookup/.
  use Portfolixir.DataCase, async: true

  import ExUnit.CaptureLog, only: [with_log: 1]
  import Portfolixir.LogoFixtures, only: [logo_dir!: 0, png: 0]
  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3, send_json: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]

  alias Portfolixir.Catalog.LogoLookup
  alias Portfolixir.Catalog.Security

  @imported "portfolio_performance"
  @image "https://example.test/logo.png"
  # What a source answers that has the image, and one that has none.
  @article %{originalimage: %{source: @image}}
  @bare_article %{title: "An article without an image"}
  @logo_page ~s(<meta property="og:image" content="#{@image}">)

  # Looks up `security` where the outside world holds `pages`, by the address
  # `address/2` gives, and answers `missing` for any other. Gives what was
  # found and the addresses asked, in order.
  defp find(security, pages, missing \\ 404) do
    req =
      recorded(fn conn ->
        case pages[address({conn.host, conn.request_path})] do
          nil -> send_json(conn, %{}, missing)
          page when is_binary(page) -> send_as(conn, "text/html", page)
          page -> send_json(conn, page, 200)
        end
      end)

    found = LogoLookup.find_url(struct!(Security, security), req: req)
    {found, Enum.map(requests(), &address/1)}
  end

  defp address({"en.wikipedia.org", "/api/rest_v1/page/summary/" <> title}),
    do: URI.decode(title)

  defp address({"en.wikipedia.org", "/w/rest.php/v1/search/page"}), do: :search
  defp address({host, path}), do: host <> path

  # Of the titles a name is asked by, only the last has an image.
  defp assert_titles(rows) do
    for {provider, class, name, titles} <- rows do
      security = %{provider: provider, asset_class: class, name: name}

      assert {name, find(security, %{List.last(titles) => @article})} ==
               {name, {{:ok, @image, :wikipedia}, titles}}
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want Portfolixir to find a logo for each new security on its own
  # (crypto via CoinGecko, equities/ETFs via Wikipedia), so I don't have to
  # download images manually like I did in Portfolio Performance.
  #
  # Acceptance criteria:
  # - A coin is asked by its CoinGecko id, or by the one its ticker names:
  #   an import carries no id.
  # - A company is asked by its name. A bare one may name a fruit or a place,
  #   so it is asked as "(company)" first; a name with a legal form is not.
  # - An all-caps or broker-spelled name is asked in Wikipedia's spelling too,
  #   after the stored one.
  # - An import needs no asset class for that.
  # - Whatever has no logo of its own (index, commodity, bond, unknown coin) is
  #   skipped without a request.
  test "a coin is asked at CoinGecko by its id, or by the one its ticker names" do
    coin = %{image: %{thumb: "thumb.png", small: "small.png", large: @image}}
    address = "api.coingecko.com/api/v3/coins/bitcoin"

    for security <- [
          %{provider: "coingecko", asset_class: "crypto", online_id: "bitcoin", name: "Any"},
          %{provider: @imported, asset_class: "crypto", ticker_symbol: "BTC", name: "Any"},
          %{provider: @imported, ticker_symbol: "BTC", name: "Bitcoin"}
        ] do
      assert {security, find(security, %{address => coin})} ==
               {security, {{:ok, @image, :coingecko}, [address]}}
    end
  end

  test "a company is asked by its name, a bare name as a company first" do
    assert_titles([
      {"manual", "equity", "Arbolia Inc.", ["Arbolia Inc."]},
      {"manual", "equity", "Velmora SE", ["Velmora SE"]},
      {"manual", "equity", "Torvane, Inc", ["Torvane, Inc"]},
      {"manual", "equity", "Stahlmond AG", ["Stahlmond AG"]},
      {"manual", "equity", "Arbolia", ["Arbolia (company)"]},
      {"manual", "equity", "Example", ["Example (company)", "Example"]},
      {"manual", "equity", "ALDERBRIGHT INC", ["ALDERBRIGHT INC", "Alderbright Inc."]},
      {"manual", "equity", "FJORDAN WIND SYS. DK -,20",
       [
         "FJORDAN WIND SYS. DK -,20 (company)",
         "FJORDAN WIND SYS. DK -,20",
         "Fjordan Wind Sys. Dk -,20",
         "Fjordan Wind Sys"
       ]},
      {@imported, nil, "Imported Fund", ["Imported Fund (company)"]},
      {@imported, nil, "Zelvaro", ["Zelvaro (company)"]}
    ])
  end

  # User story:
  # As a local portfolio maintainer adding ETFs and leverage certificates,
  # I want Portfolixir to use the issuer's logo (iShares, Vanguard, BNP
  # Paribas, …) before trying the individual product's name,
  # so that these rows get a recognizable logo automatically.
  #
  # Acceptance criteria:
  # - The issuer's titles are asked first, the fund's own name after them; a
  #   leverage product has no logo of its own.
  # - Broker exports abbreviate the big houses and leave out the asset class,
  #   or carry "Registered Shares" and so infer as equity: the issuer is
  #   recognized all the same.
  # - An accented issuer is recognized as brokers spell it.
  test "a product with a known issuer is asked by its issuer first" do
    vanguard = "Vanguard Examplia All-World UCITS ETF"
    knock_out = "Société Générale Effekten GmbH MiniL O.End Examplia 40 14881,465523"
    xtrackers = "Xtr.(IE) - Examplia World Quality Registered Shares 1C USD o.N."
    wisdom_tree = "WisdomTree Tidal Soluti.U.E. Registered Shares USD Acc.o.N."

    assert_titles([
      {"manual", "etf", "iShares Core Examplia World UCITS ETF", ["iShares"]},
      {@imported, nil, "iShares Core Examplia Emerging Markets IMI UCITS ETF", ["iShares"]},
      {"manual", "etf", vanguard, ["The Vanguard Group", vanguard <> " (company)", vanguard]},
      {"manual", "etf", "Lyxor Examplia UCITS ETF", ["Lyxor Asset Management", "Lyxor"]},
      {@imported, "etf", "iShsII-Gl.Tidal Ener.Tra.U.ETF Reg. Shs USD Acc. oN", ["iShares"]},
      {@imported, "etf", "Amu.Examplia Wld Inds Screened UETF Reg.Shs UCITS ETF Acc o.N.",
       ["Amundi"]},
      {@imported, "etf", "MUL-Am.Examplia Smart Mobil.Filt. UCITS ETF USD Acc.oN", ["Amundi"]},
      {@imported, "etf", "Gl.X-Eur.TIDAL TECH ETF Reg.Shs EUR Acc. oN", ["Global X ETFs"]},
      {@imported, "etf", "Glbl X ETFs-TIDAL TECH ETF Reg.Shs EUR Acc. oN", ["Global X ETFs"]},
      {@imported, "etf", "L&G Tidal Tech.& Innov.U.ETF Reg.Shs USD Dis. o.N.",
       ["Legal & General"]},
      {@imported, "equity", xtrackers, ["DWS Group"]},
      {@imported, "equity", wisdom_tree, ["WisdomTree Investments"]},
      {@imported, "knock_out", "BNP Paribas Issuance B.V. Call Turbo o.End Examplia 40",
       ["BNP Paribas"]},
      {@imported, "knock_out", knock_out, ["Société Générale"]}
    ])
  end

  test "a security without a logo of its own is skipped without a request" do
    for security <- [
          %{provider: "manual", asset_class: "index", name: "X"},
          %{provider: "manual", asset_class: "commodity", name: "X"},
          %{provider: "manual", asset_class: "bond", name: "X"},
          %{provider: "manual", asset_class: "crypto", name: "X"},
          %{provider: "manual", asset_class: "warrant", name: "Generic Turbo XYZ"},
          %{provider: "manual", asset_class: nil, name: "Zelvaro"},
          %{provider: @imported, asset_class: "commodity", name: "Gold"},
          %{
            provider: @imported,
            asset_class: "crypto",
            ticker_symbol: "ZZZ",
            name: "Mystery Coin"
          }
        ] do
      assert {security, find(security, %{})} == {security, {:skip, []}}
    end
  end

  # User story:
  # As a maintainer with broker-spelled names ("HALDEN SCIENCES") that don't
  # resolve to an exact Wikipedia title, I want a name search to recover the
  # logo, without ever matching an unrelated topic.
  #
  # Acceptance criteria:
  # - The search comes after every title.
  # - It asks for the name without the broker's noise: nominal value, share
  #   kind and class, depositary receipt, "HLDGS".
  test "a name that is no article's title is searched for" do
    halden = %{
      key: "Halden_Sciences",
      title: "Halden Sciences",
      description: "American biotechnology company"
    }

    assert find(
             %{provider: "manual", asset_class: "equity", name: "HALDEN SCIENCES"},
             %{:search => %{pages: [halden]}, "Halden_Sciences" => @article}
           ) ==
             {{:ok, @image, :wikipedia},
              [
                "HALDEN SCIENCES (company)",
                "HALDEN SCIENCES",
                "Halden Sciences",
                :search,
                "Halden_Sciences"
              ]}
  end

  test "the search leaves out what a broker adds to a name" do
    for {name, query} <- [
          {"FJORDAN WIND SYS. DK -,20", "FJORDAN WIND SYS"},
          {"QMX ENTERTAINMENT HLDGS A", "QMX ENTERTAINMENT"},
          {"Oberland Motoren Werke AG Vorzugsaktien o.St. EO 1", "Oberland Motoren Werke AG"},
          {"Examplia Pharma (Spons.ADRs)/4 o.N.", "Examplia Pharma"},
          {"EXAMPLIA-NORDIC Reg.Shs", "EXAMPLIA NORDIC"}
        ] do
      test_pid = self()

      answer = fn
        %{request_path: "/w/rest.php/v1/search/page"} = conn ->
          send(test_pid, {:searched, URI.decode_query(conn.query_string)["q"]})
          send_json(conn, %{pages: []}, 200)

        conn ->
          send_json(conn, %{}, 404)
      end

      security = %Security{provider: "manual", asset_class: "equity", name: name}
      found = LogoLookup.find_url(security, req: [plug: answer])

      searched =
        receive do
          {:searched, searched} -> searched
        after
          0 -> :not_asked
        end

      assert {name, found, searched} == {name, :skip, query}
    end
  end

  # User story:
  # As a maintainer whose equities get no logo from Wikipedia, I want
  # companieslogo.com asked last, by the issuer of a fund or a leverage
  # product and else by the company's name, also when Wikipedia fails.
  test "companieslogo.com is asked last, by the issuer where there is one" do
    lanzhuo = %{provider: "manual", asset_class: "equity", name: "Lanzhuo"}
    fund = %{provider: "manual", asset_class: "etf", name: "iShares Core Examplia UCITS ETF"}
    warrant = %{provider: "manual", asset_class: "warrant", name: "BNP Paribas Turbo Call"}

    for {security, slug} <- [{lanzhuo, "lanzhuo"}, {fund, "ishares"}, {warrant, "bnp-paribas"}],
        {wikipedia, pages, missing} <- [
          {"has no article", %{}, 404},
          {"has articles without an image",
           %{
             "Lanzhuo (company)" => @bare_article,
             "Lanzhuo" => @bare_article,
             "iShares" => @bare_article,
             "BNP Paribas" => @bare_article
           }, 404},
          {"fails", %{}, 500}
        ] do
      address = "companieslogo.com/#{slug}/logo/"
      {found, asked} = find(security, Map.put(pages, address, @logo_page), missing)

      assert {slug, wikipedia, found, List.last(asked)} ==
               {slug, wikipedia, {:ok, @image, :companieslogo}, address}
    end
  end

  test "a security no source has an image for is skipped, a failing source is an error" do
    company = %{provider: "manual", asset_class: "equity", name: "Whatever Inc."}
    warrant = %{provider: "manual", asset_class: "warrant", name: "BNP Paribas Turbo Call"}
    coin = %{provider: "coingecko", asset_class: "crypto", online_id: "bitcoin", name: "Bitcoin"}

    assert find(company, %{"Whatever Inc." => @bare_article}) ==
             {:skip, ["Whatever Inc.", :search, "companieslogo.com/whatever/logo/"]}

    for security <- [company, warrant, coin] do
      assert {found, [_ | _]} = find(security, %{}, 500)
      assert {security.name, found} == {security.name, {:error, {:http_status, 500}}}
    end
  end

  # User story:
  # As a maintainer, imported companies whose PP name carries no legal form
  # ("Amblewick", "Zelvaro", "XUNMAO WINDFORGE") infer no asset class but are
  # still companies: background discovery must try them, like the manual
  # "Update logo" already does. Commodities/bonds stay flag/initials.
  test "the background looks for companies, coins and products of a known issuer" do
    for {provider, class, name, candidate} <- [
          {"manual", "equity", "Anything", true},
          {"manual", "crypto", "Bitcoin", true},
          {"manual", "knock_out", "BNP Paribas Turbo", true},
          {"manual", "knock_out", "Société Générale Effekten GmbH MiniL", true},
          {@imported, nil, "Zelvaro", true},
          {@imported, nil, "XUNMAO WINDFORGE", true},
          {"manual", nil, "Zelvaro", false},
          {"manual", "warrant", "Generic Turbo", false},
          {"manual", "government_bond", "Republic of Examplia 2030", false},
          {@imported, "commodity", "Gold", false},
          {@imported, "government_bond", "Anleihe USA 21/47", false}
        ] do
      security = %Security{provider: provider, asset_class: class, name: name}

      assert {provider, class, name, LogoLookup.candidate?(security)} ==
               {provider, class, name, candidate}
    end
  end

  # User story (E25 S3, F30, #888, and its review round):
  # As the discovery job, the securities page and the API's rediscover action,
  # I want an unexpected failure inside a logo lookup returned as a named error,
  # so that no caller crashes on one upstream's answer, and a fault of my own
  # instance is not blamed on a provider.
  #
  # Acceptance criteria:
  # - An answer with a field of the wrong type is a skip.
  # - An exception anywhere in the lookup is {:error, :malformed_upstream},
  #   one while the found logo is stored {:error, :store_failed}.
  # - A security deleted by the time its found logo is recorded answers
  #   {:error, :not_found} (the journal's locked re-read, E25 S6, F49).
  test "an answer no source expects is a value, never a crash" do
    security = %Security{id: 1, provider: "manual", asset_class: "equity", name: "Synthetic Corp"}

    answer = fn
      %{host: "en.wikipedia.org"} = conn -> send_json(conn, %{wikibase_item: "Q1"}, 200)
      %{host: "www.wikidata.org"} = conn -> send_json(conn, %{entities: ["not a map"]}, 200)
      conn -> send_json(conn, %{}, 404)
    end

    assert LogoLookup.run(security, req: [plug: answer]) == :skip

    # A request option the client refuses raises inside the adapter, before
    # any request.
    {result, log} =
      with_log(fn -> LogoLookup.run(security, req: [plug: answer, not_a_req_option: true]) end)

    assert result == {:error, :malformed_upstream}
    assert log =~ "logo lookup for security #1 met a malformed upstream answer: ArgumentError"
    assert log =~ "logo lookup failed for security #1: :malformed_upstream"
  end

  test "a local fault while a found logo is stored is not blamed on the source" do
    stored = create_security!(name: "Synthetic Coin", ticker: nil, asset_class: "crypto")
    security = %{stored | provider: "coingecko", online_id: "synthetic-coin"}
    vanished = stored.id + 1_000_000

    answer = fn
      %{host: "api.coingecko.com"} = conn ->
        send_json(conn, %{image: %{large: "https://coingecko/synthetic.png"}}, 200)

      conn ->
        send_as(conn, "image/png", png())
    end

    for {fault, id, error, logged} <- [
          # A struct that names no stored row cannot be recorded at all.
          {"no stored row", nil, :store_failed, "could not be stored"},
          {"the row is gone by then", vanished, :not_found,
           "logo download failed for security ##{vanished}: :not_found"}
        ] do
      {result, log} =
        with_log(fn ->
          LogoLookup.run(%{security | id: id}, req: [plug: answer], storage_dir: logo_dir!())
        end)

      assert {fault, result} == {fault, {:error, error}}
      assert log =~ logged
      refute log =~ "malformed upstream"
    end
  end
end
