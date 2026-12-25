defmodule PortfolixirWeb.SharedComponentsLiveTest do
  # Sprint 21 γ8, board ux-design-2026-10-09/08-shared-copy: the shared
  # components and copy, as the pages render them. How they are drawn is
  # measured in `test/browser/shared_components_test.exs`.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.WorldFixtures

  defp security!(name) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        currency_code: "EUR",
        provider: "manual",
        asset_class: "equity"
      })

    security
  end

  # User story (#1166 and #1160, Sprint 21 γ8; board 08, N13 = A):
  # As the operator dismissing a page's answer with the keyboard,
  # I want the focus to fall back to the section's heading when the control
  # that produced the answer is gone, and the slot to take no room before any
  # action,
  # so that the focus never drops to the page body and the block below the
  # slot starts where the page draws it.
  #
  # Acceptance criteria:
  # - Each slot is an inline result whose regions hold no element at rest;
  #   Accounts' slot is a direct child of its section's grid, the structure
  #   whose empty slot the stylesheet takes out of the flow.
  # - Every page's slot names a fallback that is on the page: the section's
  #   heading (`tabindex="-1"`, `.result-focus-fallback`), and on Securities,
  #   which has no section heading, the toolbar's first control, the search
  #   field; the Quotes tab's release result falls back to the tab itself.
  # - The history keeps its delete's landing, `#transaction-history-heading`.
  test "every result slot is empty at rest and names a fallback on the page", %{conn: conn} do
    WorldFixtures.base_world(name: "Shared", currency: "EUR")
    security = security!("Larkspur Rail AG")

    # {page, slot, fallback, whether the fallback is a heading}
    pages = [
      {"/portfolios", "accounts-result", "#accounts-heading", true},
      {"/securities", "securities-action-result", "#securities-search", false},
      {"/securities/#{security.id}?tab=quotes", "quotes-release-result", "#detail-tab-quotes",
       false},
      {"/snapshots", "snapshots-action-result", "#snapshots-heading", true},
      {"/transactions", "transactions-result", "#transaction-history-heading", true},
      {"/buckets", "buckets-result", "#views-heading", true},
      {"/risk", "policy-rules-result", "#policy-rules-title", true},
      {"/classifications/new", "classifications-result", "#classification-create-heading", true}
    ]

    for {path, slot, fallback, heading?} <- pages do
      {:ok, view, _html} = live(conn, path)

      assert has_element?(
               view,
               "##{slot}[phx-hook='InlineResult'][data-focus-fallback='#{fallback}']"
             ),
             "#{path}: ##{slot} names no fallback #{fallback}"

      assert has_element?(view, "##{slot}.inline-result .inline-result__region"), path

      refute has_element?(view, "##{slot} .inline-result__region > *"),
             "#{path}: ##{slot} is not empty at rest"

      assert has_element?(view, fallback), "#{path}: #{fallback} is not on the page"

      if heading? do
        assert has_element?(view, "#{fallback}.result-focus-fallback[tabindex='-1']"),
               "#{path}: #{fallback} cannot take the focus"
      end

      if slot == "accounts-result" do
        assert has_element?(view, "#accounts-panel.workspace-section > #accounts-result")
      end
    end
  end
end
