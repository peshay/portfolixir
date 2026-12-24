defmodule Portfolixir.Catalog.LogoLookup.CompaniesLogoTest do
  # What a hostile page costs to read stands in net/provider_parse_bounds_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.StubPlug, only: [recorded: 1, requests: 0, send_as: 3, send_as: 4]

  alias Portfolixir.Catalog.LogoLookup.CompaniesLogo

  # User story:
  # As a maintainer whose equities get no logo from CoinGecko/Wikipedia,
  # I want companieslogo.com tried as a fallback, so well-known companies
  # (e.g. Lanzhuo) still get a logo without manual work.
  test "a company's page gives the image it names as its og:image" do
    for {page, html, found} <- [
          {"the property first",
           ~s(<html><head><meta property="og:image" content="https://x/lanzhuo.png"></head></html>),
           {:ok, "https://x/lanzhuo.png"}},
          {"the content first", ~s(<meta content="https://x/lanzhuo.png" property="og:image">),
           {:ok, "https://x/lanzhuo.png"}},
          {"another property alone",
           ~s(<head><meta property="og:title" content="Lanzhuo"></head>), :not_found},
          {"no meta tag", "<html><head></head></html>", :not_found}
        ] do
      req = recorded(&send_as(&1, "text/html", html))
      assert {page, CompaniesLogo.fetch_image_url("Lanzhuo Inc.", req: req)} == {page, found}
      assert {page, requests()} == {page, [{"companieslogo.com", "/lanzhuo/logo/"}]}
    end
  end

  test "a name without a page of its own is asked by its first word" do
    req =
      recorded(fn
        %{request_path: "/coastal/logo/"} = conn ->
          send_as(conn, "text/html", ~s(<meta property="og:image" content="https://x/cmd.png">))

        conn ->
          send_as(conn, "text/html", "", 404)
      end)

    assert CompaniesLogo.fetch_image_url("Coastal Micro Devices", req: req) ==
             {:ok, "https://x/cmd.png"}

    assert for({_host, path} <- requests(), do: path) ==
             ["/coastal-micro-devices/logo/", "/coastal/logo/"]
  end

  test "a page's address leaves out legal forms and what stands in brackets" do
    for {name, slugs} <- [
          {"Arbolia Inc.", ["arbolia"]},
          {"Coastal Micro Devices", ["coastal-micro-devices", "coastal"]},
          {"Alderbright A (ex Glimmerline)", ["alderbright-a", "alderbright"]}
        ] do
      assert {name, CompaniesLogo.slug_candidates(name)} == {name, slugs}
    end
  end
end
