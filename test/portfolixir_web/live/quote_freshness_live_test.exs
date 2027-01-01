defmodule PortfolixirWeb.QuoteFreshnessLiveTest do
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quotes!: 2]

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]

  import PortfolixirWeb.PageHelpers,
    only: [document: 1, node!: 2, open: 2, text: 1, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Classifications

  # User story (#789):
  # As a local portfolio maintainer reading a price,
  # I want a quote older than the data-quality threshold to be marked where
  # the price is read — the list row, the detail header and a dashboard's
  # positions — so that a five-week-old close never reads like today's.
  #
  # Acceptance criteria:
  # - The list row carries the marker on the line under the price; the
  #   day-change cell reads "—" instead of a change computed from the stale
  #   close. How the marker reads, in either language, is
  #   components/app_shell_test.exs.
  # - The detail header carries the same marker on the latest price (the date
  #   is not doubled) and "—" for the day change.
  # - The allocation's list of positions carries the marker beside the value.
  # - A fresh quote carries no marker; a retired security's stopped feed is
  #   expected and carries none, but its old close is still no basis for a
  #   day change.
  # - The threshold is `DataQuality.stale_days/0`, the one the filter chip
  #   and the finding of „Datenhinweise“ use.

  # Three held securities with two closes each, so a day change would compute
  # (+2.03 %, +1.0 %, +4.0 %) wherever the page did not blank it.
  setup do
    Classifications.ensure_builtins()
    world = base_world(name: "Freshness", cash_name: "Giro", depot_name: "Depot")
    today = Date.utc_today()
    old = Date.add(today, -(DataQuality.stale_days() + 28))

    [stale, fresh, retired] =
      for {name, ticker, day, closes} <- [
            {"Stale AG", "STL", old, ["41.79", "42.64"]},
            {"Fresh AG", "FRS", Date.add(today, -1), ["99", "100"]},
            {"Retired AG", "RTD", old, ["50", "52"]}
          ] do
        security = create_security!(name: name, ticker: ticker)
        put_quotes!(security, Enum.zip([Date.add(day, -1), day], closes))
        buy!(world, security, quantity: "10", price: "40", date: ~D[2026-01-05])
        security
      end

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired, %{is_retired: true})
    %{stale: stale, fresh: fresh, retired: retired, old: Date.to_iso8601(old)}
  end

  @marker "[data-role='quote-stale']"

  test "the list row marks a stale quote under the price and blanks the day change", ctx do
    {:ok, view, _html} = live(ctx.conn, "/securities")

    # {security, the marker, the close, what the day change reads, what it must not}
    for {security, marker, close, day_change, unread} <- [
          {ctx.stale, ["stale · #{ctx.old}"], "42.64", "—", "2.0"},
          # #1201 (Sprint 21, board 02 ⑦): the list's percent form, one
          # decimal with the sign glued on.
          {ctx.fresh, [], "100.00", "+1.0%", "stale"},
          {ctx.retired, [], "52.00", "—", "4.0"}
        ] do
      row = node!(view, "#security-row-#{security.id}")

      assert texts(row, @marker) == marker, security.name
      assert text(row) =~ close, security.name
      assert text(row) =~ day_change, security.name
      refute text(row) =~ unread, security.name
    end
  end

  test "the detail header marks the latest price and blanks the day change", ctx do
    # {security, the marker, whether the date stands in brackets instead}
    for {security, marker, bracketed} <- [
          {ctx.stale, ["stale · #{ctx.old}"], false},
          {ctx.retired, [], true}
        ] do
      {:ok, view, _html} = live(ctx.conn, "/securities/#{security.id}")
      latest = metric(view, "Latest price")

      assert texts(latest, @marker) == marker, security.name
      assert text(latest) =~ "(#{ctx.old})" == bracketed, security.name
      assert text(metric(view, "Day change"), "dd") == "—", security.name
    end
  end

  test "the allocation's list of positions marks a stale valuation beside its value", ctx do
    view = open(ctx.conn, starter_path!("allocation_targets"))
    view |> element("[data-role='allocation-mode-flat']") |> render_click()

    markers =
      for row <- view |> document() |> Floki.find("tr[data-role='flat-position']"),
          into: %{},
          do: {text(row, "[data-role='position-name']"), texts(row, @marker)}

    assert markers == %{
             "Stale AG" => ["stale · #{ctx.old}"],
             "Fresh AG" => [],
             "Retired AG" => []
           }
  end

  defp metric(view, label) do
    view
    |> document()
    |> Floki.find(".overview-metric")
    |> Enum.find(&(text(&1, "dt") == label)) || flunk("no metric #{label}")
  end
end
