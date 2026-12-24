defmodule PortfolixirWeb.RawSlugLabelsLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.WorldFixtures

  # User story (#785, the review's D2, second site):
  # As a local portfolio maintainer reading a security's overview,
  # I want its feed to read "Portfolio Performance",
  # so that the master data reads as words, not as an import identifier.
  test "the security overview names the feed, never its identifier", %{conn: conn} do
    security = WorldFixtures.create_security!(name: "Feed Co", ticker: "FED")

    {:ok, security} =
      Catalog.update_security(Actor.owner_ui(), security, %{
        feed: "PORTFOLIO_PERFORMANCE",
        latest_feed: "COINGECKO"
      })

    {:ok, _view, html} = live(conn, "/securities/#{security.id}")

    assert html =~ "Portfolio Performance"
    assert html =~ "CoinGecko"
    refute visible_text(html) =~ "PORTFOLIO_PERFORMANCE"
    refute visible_text(html) =~ "COINGECKO"
  end

  defp visible_text(html), do: html |> Floki.parse_document!() |> Floki.text(sep: " ")
end
