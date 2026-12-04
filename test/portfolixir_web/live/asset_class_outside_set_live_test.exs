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

  import Ecto.Query, only: [from: 2]
  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, put_quote!: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Repo

  defp german(conn),
    do:
      PortfolixirWeb.PreferenceCookieHelpers.put_preference_cookie(
        conn,
        "portfolixir_locale",
        "de"
      )

  defp text(view, selector) do
    view
    |> element(selector)
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text()
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  # A row stored as the bulk move stored it before #1494: the group's key
  # written past the changeset, under an actor, as the guard-armed table
  # requires.
  defp store_class!(security, code) do
    {:ok, _} =
      Repo.transaction(fn ->
        {type, _label} = Actor.to_columns(Actor.owner_ui())
        Repo.query!("SELECT set_config('portfolixir.journal_actor', $1, true)", [type])

        Repo.update_all(
          from(s in Security, where: s.id == ^security.id),
          set: [asset_class: code]
        )
      end)

    Repo.get!(Security, security.id)
  end

  defp api(conn, query) do
    conn
    |> Phoenix.ConnTest.recycle()
    |> put_req_header("authorization", "Bearer test-api-token")
    |> put_req_header("accept", "application/json")
    |> get("/api/v1/securities?" <> query)
    |> json_response(200)
  end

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
    turbo = store_class!(turbo, "leverage_products")

    store_class!(create_security!(name: "Ostsee Express", ticker: "OEX"), "investment_products")

    fine = create_security!(name: "Arbolia Equity", ticker: "ARB")
    buy!(world, fine, quantity: "2", price: "40.00", date: ~D[2026-05-12])
    put_quote!(fine, ~D[2026-05-12], "40.00")

    {:ok, view, _html} = live(german(conn), "/")
    render_async(view)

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

    held = api(conn, "data_quality=asset_class_outside_set&holding_status=held")
    assert Enum.map(held["data"], & &1["name"]) == ["Kestrel Turbo"]
    assert Enum.map(held["data"], & &1["asset_class"]) == ["leverage_products"]

    catalogue = api(conn, "data_quality=asset_class_outside_set")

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
