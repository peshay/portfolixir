defmodule Portfolixir.Net.AdapterCalls do
  @moduledoc """
  Every request an outbound adapter makes on behalf of a caller, for the
  rules that hold for all of them: a new adapter, or a new request of one,
  gets its line here. The logo download asks a host the test configuration
  allows for its source.
  """

  alias Portfolixir.Catalog.LogoLookup.{CompaniesLogo, Wikipedia}
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Catalog.QuoteSync.Yahoo
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecuritySearch.{CoinGecko, PortfolioPerformance}
  alias Portfolixir.Fx.RateSync.Ecb

  @doc "`{name, call}` per request; `call` takes the caller's request options (`req:`)."
  @spec all() :: [{String.t(), (keyword() -> term())}]
  def all do
    [
      {"Yahoo quotes",
       &Yahoo.fetch(%Security{ticker_symbol: "SYN", provider: "portfolio_performance"}, req: &1)},
      {"ECB daily rates", &Ecb.fetch(req: &1)},
      {"ECB rate history", &Ecb.fetch_history(req: &1)},
      {"CoinGecko search", &CoinGecko.search("synthetic", req: &1)},
      {"CoinGecko image", &CoinGecko.fetch_image_url("synthetic-coin", req: &1)},
      {"Portfolio Performance search", &PortfolioPerformance.search("synthetic", req: &1)},
      {"Wikipedia summary", &Wikipedia.lookup("Synthetic", req: &1)},
      {"Wikipedia search", &Wikipedia.search_logo("Synthetic", req: &1)},
      {"companieslogo page", &CompaniesLogo.fetch_image_url("Synthetic Corp", req: &1)},
      {"logo download",
       &LogoStore.download_and_store(
         %Security{id: 1, name: "Synthetic Corp"},
         "https://example.test/synthetic.png",
         :wikipedia,
         req: &1,
         storage_dir: System.tmp_dir!()
       )}
    ]
  end
end
