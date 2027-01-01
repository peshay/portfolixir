defmodule PortfolixirWeb.ImplausibleQuoteLiveTest do
  # A held security whose stored quotes contradict its own bookings (#1101),
  # where Wealth's totals are read. How the note words it is
  # test/portfolixir_web/dashboard/widgets/data_notes_test.exs; the finding on a
  # dashboard and its list, dashboard_data_quality_test.exs; a security's own
  # page, securities_dq_notes_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [starter_path!: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, texts: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      buy!: 3,
      create_security!: 1,
      day: 1,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  @note "[data-role='dq-implausible-quote']"

  # User story (#1101; board 02, L2 A; #1351, board 01 ⑤; pick Q1):
  # As the operator reading the totals of my dashboards,
  # I want a problem note naming each held position valued at quotes that
  # contradict its own bookings, with the booking and the quote of its day,
  # so that I know the total is wrong, why, and what to check first.
  #
  # Acceptance criteria:
  # - It names the positions of every portfolio in their own currency, and no
  #   bond on two scales, which has its note before this one; it is the last of
  #   the problem notes.
  # - Its sentence opens the held securities of the set; each name opens the
  #   security's quotes, from the note's actions, where no clamp cuts it.
  test "„Datenhinweise“ names each position whose quotes contradict its bookings", %{conn: conn} do
    # Sold at 61.40 with no quote that day, 618.90 the day before.
    usd = base_world(name: "USD Depot", currency: "USD")
    arbolia = create_security!(name: "Arbolia Inc.", ticker: "ARBL", currency: "USD")
    buy!(usd, arbolia, quantity: "50", price: "58.20", currency: "USD", date: ~D[2025-11-03])
    sell!(usd, arbolia, quantity: "10", price: "61.40", currency: "USD", date: ~D[2026-04-03])
    put_quote!(arbolia, ~D[2026-04-02], "618.90")
    put_quote!(arbolia, day(0), "619.40")
    put_rate!("USD", ~D[2026-04-07], "1.10")

    world = base_world()
    wrenfield = create_security!(name: "Wrenfield Gardens AG", ticker: "WGA")
    buy!(world, wrenfield, quantity: "120", price: "48.20", date: ~D[2026-05-12])
    put_quote!(wrenfield, ~D[2026-05-12], "4.87")

    # On two scales, with a quote of its booking's day too.
    bond = create_security!(name: "Kestrel Anleihe 2030 2,75%", ticker: nil, asset_class: "bond")
    buy!(world, bond, quantity: "10000", price: "0.985", date: ~D[2026-03-12])
    put_quote!(bond, ~D[2026-03-12], "97.25")

    page = open(conn, starter_path!("holdings"))

    assert texts(page, @note <> " .data-note__actions .dq-negative-entry") == [
             "Arbolia Inc. (sell 2026-04-03 at 61.4 USD · quote 2026-04-02: 618.9 USD, " <>
               "10.08 times that)",
             "Wrenfield Gardens AG (buy 2026-05-12 at 48.2 EUR · quote 2026-05-12: 4.87 EUR, " <>
               "0.10 times that)"
           ]

    for security <- [arbolia, wrenfield] do
      link = "#{@note} .data-note__actions a[href='/securities/#{security.id}?tab=quotes']"
      assert texts(page, link) == [security.name]
    end

    assert page |> document() |> Floki.attribute(@note <> " .data-note__text a", "href") ==
             ["/securities?dq=implausible_quote&holding=held"]

    assert page
           |> document()
           |> Floki.attribute("[data-role='dq-notes'] .data-note--problem", "data-role") ==
             ["dq-two-scales", "dq-implausible-quote"]
  end
end
