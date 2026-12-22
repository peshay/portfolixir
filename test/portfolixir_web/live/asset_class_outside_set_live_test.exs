defmodule PortfolixirWeb.AssetClassOutsideSetLiveTest do
  # --- S35 L2 begin ---
  # #1494 (N-06 of the security review of 2026-11-11): the read-only check
  # of the securities whose stored asset class is none of the classes, the
  # rows a move onto a group node stored before Sprint 35 refused it. One
  # rule (`Catalog.DataQuality`), so the Overview's count, the securities
  # list behind `?dq=asset_class_outside_set` and the agent's read
  # (`GET /api/v1/securities?data_quality=asset_class_outside_set`) are one
  # set. Listed, never rewritten. Every name and figure is invented.
  use PortfolixirWeb.ConnCase

  # The Overview opens at the size that draws the line's full sentences.
  setup {Portfolixir.DashboardFixtures, :overview_at_m}

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3]

  import PortfolixirWeb.ConnCase, only: [api_conn: 0]
  import PortfolixirWeb.PageHelpers, only: [open: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Repo

  # User story (#1494):
  # As the operator reading the Overview, and as the agent reading the API,
  # I want the securities whose stored asset class is none of the classes
  # counted on the data-quality line and listed by one read,
  # so that a group's key stored by a move before the refusal is found and
  # I set each one's class myself; nothing is rewritten for me.
  #
  # Acceptance criteria:
  # - The line reads „ein gehaltenes Wertpapier, dessen gespeicherte
  #   Anlageklasse keine der Klassen ist“, links to
  #   /securities?dq=asset_class_outside_set&holding=held, „(im Katalog 2)“
  #   after it to the catalogue's list, and „— die Aufteilung nach
  #   Anlageklasse ordnet es keiner Klasse zu“ outside the link, at
  #   attention severity.
  # - The count is the API's answer for the same set: held 1, catalogue 2;
  #   a security of a class of the set is in neither. The API's rows carry
  #   the stored asset_class, and its envelope a note and a remedy.
  # - The securities page behind the link lists exactly the set under an
  #   attention note that says what is listed and that nothing is changed
  #   automatically; the stored class is unchanged after every read.
  test "a stored asset class outside the set is a finding that opens the securities on its rows",
       %{conn: conn} do
    world = base_world(name: "Class World")

    turbo = create_security!(name: "Kestrel Turbo", ticker: "KTB")
    buy!(world, turbo, quantity: "4", price: "12.50", date: ~D[2026-05-12])
    put_quote!(turbo, ~D[2026-05-12], "12.50")
    turbo = overwrite!(turbo, asset_class: "leverage_products")

    overwrite!(create_security!(name: "Ostsee Express", ticker: "OEX"),
      asset_class: "investment_products"
    )

    fine = create_security!(name: "Arbolia Equity", ticker: "ARB")
    buy!(world, fine, quantity: "2", price: "40.00", date: ~D[2026-05-12])
    put_quote!(fine, ~D[2026-05-12], "40.00")

    view = conn |> german() |> open("/")

    assert text(view, ~s(#dashboard-dq-line a[data-role="dq-asset-class-outside-set"])) ==
             "ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine der Klassen ist"

    assert has_element?(
             view,
             ~s(#dashboard-dq-line a[data-role="dq-asset-class-outside-set"][href="/securities?dq=asset_class_outside_set&holding=held"])
           )

    assert has_element?(
             view,
             ~s(#dashboard-dq-line [data-catalog-of="dq-asset-class-outside-set"] a[href="/securities?dq=asset_class_outside_set"]),
             "im Katalog 2"
           )

    assert text(view, ~s(#dashboard-dq-line [data-effect-of="dq-asset-class-outside-set"])) ==
             "— die Aufteilung nach Anlageklasse ordnet es keiner Klasse zu"

    outside = fn params ->
      api_conn()
      |> get("/api/v1/securities", [data_quality: "asset_class_outside_set"] ++ params)
      |> json_response(200)
    end

    held = outside.(holding_status: "held")
    assert Enum.map(held["data"], & &1["name"]) == ["Kestrel Turbo"]
    assert Enum.map(held["data"], & &1["asset_class"]) == ["leverage_products"]

    catalogue = outside.([])

    assert catalogue["data"] |> Enum.map(& &1["name"]) |> Enum.sort() ==
             ["Kestrel Turbo", "Ostsee Express"]

    assert catalogue["note"] =~ "none of the asset classes"
    assert catalogue["remedy"] =~ "PATCH /api/v1/securities/:id"
    assert catalogue["remedy"] =~ "Nothing is changed automatically."

    {:ok, list, _html} = live(german(conn), "/securities?dq=asset_class_outside_set")

    assert has_element?(list, "td", "Kestrel Turbo")
    assert has_element?(list, "td", "Ostsee Express")
    refute has_element?(list, "td", "Arbolia Equity")

    assert has_element?(list, ~s([data-role="securities-dq-asset-class"].data-note--attention))

    assert text(list, ~s([data-role="securities-dq-asset-class"] .data-note__body)) ==
             "Gefiltert: Wertpapiere, deren gespeicherte Anlageklasse keine der Klassen ist, " <>
               "etwa der Schlüssel einer Gruppe, den eine Verschiebung vor ihrer Ablehnung " <>
               "speicherte. Die Klasse jedes Wertpapiers selbst setzen: unter „Bearbeiten“ " <>
               "oder per Verschieben im Baum „Anlageklasse“. Nichts wird automatisch geändert."

    # Listed, never rewritten.
    reread = Repo.get!(Security, turbo.id)
    assert reread.asset_class == "leverage_products"
    assert reread.updated_at == turbo.updated_at
  end

  # --- S35 L2 end ---
end
