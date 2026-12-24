defmodule Portfolixir.Catalog.LogoLookup.WikipediaTest do
  # Which titles and which search a security asks for stands in
  # logo_lookup_test.exs, what a hostile text costs to read in
  # net/provider_parse_bounds_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_json: 2, send_json: 3]

  alias Portfolixir.Catalog.LogoLookup.Wikipedia

  @search "/w/rest.php/v1/search/page"
  @summary "/api/rest_v1/page/summary/"

  # Asks for `query` where the search answers `pages` and every page `summary`;
  # what it answers, and the pages it looked up.
  defp search(query, pages, summary) do
    req =
      recorded(fn
        %{request_path: @search} = conn -> send_json(conn, %{pages: pages})
        conn -> send_json(conn, summary)
      end)

    found = Wikipedia.search_logo(query, req: req)
    [{"en.wikipedia.org", @search} | looked_up] = requests()
    {found, for({_host, path} <- looked_up, do: String.replace_prefix(path, @summary, ""))}
  end

  # User story:
  # Equity / ETF / Fund logos come from Wikipedia REST, since there is no
  # free open-data equivalent of CoinGecko for stocks.
  #
  # Acceptance criteria:
  # - The adapter calls `/api/rest_v1/page/summary/{title}` with the
  #   security name URL-encoded.
  # - The summary's thumbnail is preferred over `originalimage`, because the
  #   store has a deliberately small image-size limit.
  # - `:not_found` without an image or on HTTP 404, so the dispatcher can try
  #   another title; an error on any other status, so that the caller does not
  #   silently swallow a problem.
  test "a page gives its small image, else its original one" do
    thumbnail = %{source: "https://wikipedia/thumb.png"}
    original = %{source: "https://wikipedia/huge.png"}

    for {page, status, summary, found} <- [
          {"an original image", 200, %{originalimage: original}, {:ok, original.source}},
          {"both images", 200, %{originalimage: original, thumbnail: thumbnail},
           {:ok, thumbnail.source}},
          {"no image", 200, %{title: "Arbolia Inc."}, :not_found},
          {"no page", 404, %{}, :not_found},
          {"a failing server", 500, %{}, {:error, {:http_status, 500}}}
        ] do
      req = recorded(&send_json(&1, summary, status))
      assert {page, Wikipedia.lookup("Arbolia Inc.", req: req)} == {page, found}
      assert {page, requests()} == {page, [{"en.wikipedia.org", @summary <> "Arbolia%20Inc."}]}
    end
  end

  # User story:
  # As a local portfolio maintainer updating the Alderbright logo,
  # I want Wikipedia lookup to use the logo image from Wikidata instead of
  # the page's generic campus photo,
  # so that the logo update stores a small actual logo and does not hit the
  # image-size guard.
  #
  # Acceptance criteria:
  # - A Wikidata P154 logo claim is converted into a Commons PNG redirect.
  # - The logo redirect wins over summary thumbnail/original images.
  test "the logo Wikidata names wins over the page's photos" do
    summary = %{
      wikibase_item: "Q0000042",
      thumbnail: %{source: "https://wikipedia/Campus-small.jpg"},
      originalimage: %{source: "https://wikipedia/Campus-large.jpg"}
    }

    claim = %{mainsnak: %{datavalue: %{value: "Alderbright Inc Logo 2015.svg"}}}

    req =
      recorded(fn
        %{host: "en.wikipedia.org"} = conn -> send_json(conn, summary)
        conn -> send_json(conn, %{entities: %{"Q0000042" => %{claims: %{"P154" => [claim]}}}})
      end)

    # Special:FilePath with a width renders an SVG logo to PNG, so the logo
    # store accepts it instead of rejecting the raw SVG (#483).
    assert Wikipedia.lookup("Alderbright Inc.", req: req) ==
             {:ok,
              "https://commons.wikimedia.org/wiki/Special:FilePath/" <>
                "Alderbright%20Inc%20Logo%202015.svg?width=256"}

    assert requests() == [
             {"en.wikipedia.org", @summary <> "Alderbright%20Inc."},
             {"www.wikidata.org", "/wiki/Special:EntityData/Q0000042.json"}
           ]
  end

  # User story:
  # As a maintainer adding an obscure security, I want the fuzzy Wikipedia search
  # to refuse a company-like page that has nothing to do with my security, so I
  # don't get a wrong brand's logo (e.g. "Swarmer Inc" -> Docker) (#487). A
  # missing logo is better than a wrong one.
  #
  # Acceptance criteria:
  # - The page reads like a company's, and like nothing else.
  # - Its title shares a word with the name or is made of its initials: many a
  #   company stands under another title than its brokerage name.
  test "a search result is used when it reads like the company asked for" do
    image = "https://wikipedia/found.png"

    for {query, title, description, used} <- [
          {"Arbolia Inc.", "Arbolia Inc.", "American technology company", true},
          {"Oberland Motoren Werke AG", "OMW", "German manufacturer of vehicles", true},
          {"Swarmer Inc", "Docker (container engine)", "containerization software", false},
          {"Swarmer Inc", "Hollow Inc", "American technology company", false},
          {"Pomegranate", "Pomegranate", "A fruit-bearing shrub", false},
          {"Pomegranate", "Pomegranate", "A shrub", false},
          {"Pomegranate", "Pomegranate", "film about a software company", false}
        ] do
      page = %{title: title, key: "The_Page", description: description}
      answer = search(query, [page], %{originalimage: %{source: image}})
      expected = if used, do: {{:ok, image}, ["The_Page"]}, else: {:not_found, []}
      assert {query, title, description, answer} == {query, title, description, expected}
    end
  end

  # User story (E25 S3, F30, #888):
  # As an operator whose logo discovery reads a public API I do not control,
  # I want a search answer bounded by the page size the lookup asked for, and
  # a malformed one read as "no logo here",
  # so that one lookup can never fan out into an unbounded number of requests
  # and a changed or hostile payload never crashes it.
  test "a search answer longer than the page asked for is cut to it" do
    pages = for n <- 1..50, do: %{key: "S_#{n}", title: "Synthetic #{n}", description: "company"}

    assert search("Synthetic", pages, %{title: "no image"}) ==
             {:not_found, ["S_1", "S_2", "S_3", "S_4", "S_5"]}
  end

  test "a search result with a field of the wrong type is skipped" do
    company = %{title: "Synthetic", description: "company"}

    for {page, looked_up} <- [
          {"not a map", []},
          {%{company | description: %{nested: "company"}}, []},
          {%{company | title: ["Synthetic"]}, []},
          # What can still be read of these is used.
          {Map.put(company, :excerpt, ["company"]), ["Synthetic"]},
          {Map.put(company, :key, 42), ["Synthetic"]}
        ] do
      answer = search("Synthetic", [page], %{title: "no image"})
      assert {page, answer} == {page, {:not_found, looked_up}}
    end
  end

  test "a page or a Wikidata entry with a field of the wrong type has no image" do
    entries = [
      ["not", "a", "map"],
      %{"Q1" => "not a map"},
      %{"Q1" => %{claims: ["not", "a", "map"]}},
      %{"Q1" => %{claims: %{"P154" => %{not: "a list"}}}},
      %{"Q1" => %{claims: %{"P154" => ["not a map"]}}},
      %{"Q1" => %{claims: %{"P154" => [%{mainsnak: ["x"]}]}}},
      %{"Q1" => %{claims: %{"P154" => [%{mainsnak: %{datavalue: "x"}}]}}},
      %{"Q1" => %{claims: %{"P154" => [%{mainsnak: %{datavalue: %{value: %{}}}}]}}}
    ]

    for {summary, entities} <-
          Enum.map(entries, &{%{wikibase_item: "Q1", thumbnail: "x"}, &1}) ++
            [
              {%{thumbnail: ["x"], originalimage: "x"}, nil},
              {%{wikibase_item: 42}, nil},
              {%{thumbnail: %{source: 42}}, nil}
            ] do
      req =
        recorded(fn
          %{host: "en.wikipedia.org"} = conn -> send_json(conn, summary)
          conn -> send_json(conn, %{entities: entities})
        end)

      found = Wikipedia.lookup("Synthetic", req: req)
      assert {summary, entities, found} == {summary, entities, :not_found}
      assert length(requests()) == if(entities, do: 2, else: 1)
    end
  end
end
