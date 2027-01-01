defmodule PortfolixirWeb.MergedAwayRedirectLiveTest do
  # ADR-0050 §12 (L5a): /securities/:id naming a merged-away security leads to
  # the survivor with a notice, board 03's note for an old link. What a
  # benchmark merged away does is dashboard_benchmark_live_test.exs. Every name
  # is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [create_security!: 1, merge_security!: 2, merge_security!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock
  alias PortfolixirWeb.Format

  # The instance on loopback, where the browser labels every request it
  # sends, so a choice made by following the page's own links is remembered
  # (H41).
  setup %{conn: conn}, do: %{conn: %{conn | host: "localhost"}}

  # User story:
  # As the operator following an old link to a security that was merged
  # into another,
  # I want to land on the security its history lives on now, told once why,
  # so that a bookmark never ends on an empty page or a silent swap.
  #
  # Acceptance criteria:
  # - /securities/<merged-away id> patches to /securities/<survivor>, keeping
  #   the detail tab, and opens the survivor's detail.
  # - The detail says the link led to a security merged into this one, with
  #   the merge's date; the note has a dismiss and is gone after the next
  #   navigation.
  # - A merge chain is followed to its live end; an id no merge names still
  #   selects nothing.
  # - Once the survivor at the chain's end is deleted (allowed once it holds
  #   nothing), the old link no longer patches to it: it selects nothing,
  #   like an id no merge names.
  test "an old security link lands on the survivor with a note", %{conn: conn} do
    first = security!("Chain Fund")
    second = security!("Chain Fund")
    merge_security!(first, second)
    last = security!("Chain Fund")
    merge_security!(second, last)

    assert {:error, {:live_redirect, %{to: to}}} =
             live(conn, "/securities/#{first.id}?tab=chart")

    assert to == "/securities/#{last.id}?merged_from=#{first.id}&tab=chart"
    {:ok, view, _html} = live(conn, to)
    assert has_element?(view, "#security-detail-pane h2", "Chain Fund")

    assert view |> element("#security-detail-pane [data-role='merged-notice']") |> render() =~
             "The link led to a security that was merged into this one on " <>
               "#{Format.date(Clock.today(), "en")}."

    view |> element("#security-detail-pane [data-role='merged-notice'] button") |> render_click()
    refute has_element?(view, "[data-role='merged-notice']")

    {:ok, view, _html} = live(conn, "/securities/999999999")
    refute has_element?(view, "#security-detail-pane")

    {:ok, view, _html} = live(conn, to <> "&locale=de")

    assert view |> element("[data-role='merged-notice']") |> render() =~
             "Der Link führte zu einem Wertpapier, das am #{Format.date(Clock.today(), "de")} " <>
               "hierher zusammengeführt wurde."

    # A crafted merged_from without a merge behind it notes nothing, nor does
    # one naming a merge into another security.
    stranger = security!("Stranger Fund")

    for {shown, from} <- [{last, last}, {stranger, first}] do
      {:ok, view, _html} = live(conn, "/securities/#{shown.id}?merged_from=#{from.id}")
      assert has_element?(view, "#security-detail-pane h2", shown.name)
      refute has_element?(view, "[data-role='merged-notice']"), "#{shown.name} from #{from.name}"
    end

    {:ok, _} = Catalog.delete_security(Actor.owner_ui(), last)
    assert {:ok, view, _html} = live(conn, "/securities/#{first.id}")
    refute has_element?(view, "#security-detail-pane")
  end

  # User story (security review 2026-10-12, H16):
  # As the operator following a link to a security a merge took away,
  # I want to land on the survivor whatever list or filter parameters the
  # link carries,
  # so that a bookmark of my filtered list never ends on an error page.
  #
  # Acceptance criteria:
  # - A link with list parameters (the list page's own chips) lands on the
  #   survivor and carries them as `key[]` pairs; a map-shaped parameter is
  #   dropped, never a 500.
  test "a bookmark of the filtered list lands on the survivor with its chips", %{conn: conn} do
    source = security!("Synthetic Merge Fund")
    target = security!("Synthetic Merge Fund")
    merge_security!(source, target)

    assert {:error, {:live_redirect, %{to: to}}} =
             live(
               conn,
               "/securities/#{source.id}?cur[]=EUR&class[]=etf" <>
                 "&filter[]=name:contains:Synthetic&tab=chart&f[a]=1"
             )

    assert URI.parse(to).path == "/securities/#{target.id}"

    assert Enum.sort(query_pairs(to)) == [
             {"class[]", "etf"},
             {"cur[]", "EUR"},
             {"filter[]", "name:contains:Synthetic"},
             {"merged_from", "#{source.id}"},
             {"tab", "chart"}
           ]
  end

  # User story (H16):
  # As the operator clicking a row the agent merged away since the list was
  # read,
  # I want the survivor's detail with the note, whatever chips are active,
  # so that a stale row never ends on an error page. The list does not reload
  # on a merge made elsewhere, so the row stays clickable.
  test "a row merged away meanwhile opens the survivor, a chip active", %{conn: conn} do
    source = security!("Synthetic Merge Fund")
    target = security!("Synthetic Merge Fund")
    {:ok, view, _html} = live(conn, "/securities?cur[]=EUR")
    assert has_element?(view, "#security-row-#{source.id}")

    merge_security!(source, target, Actor.api_token_rw("synthetic"))
    view |> element("#security-row-#{source.id}") |> render_click()

    assert has_element?(view, "#security-row-#{target.id}.is-selected")
    assert has_element?(view, "#security-detail-pane [data-role='merged-notice']")
  end

  # Two of the same name, so a merge resolves the source's stored identity.
  defp security!(name), do: create_security!(name: name, ticker: nil)

  defp query_pairs(to),
    do: to |> URI.parse() |> Map.fetch!(:query) |> URI.query_decoder() |> Enum.to_list()
end
