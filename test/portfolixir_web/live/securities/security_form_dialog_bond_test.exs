defmodule PortfolixirWeb.Securities.SecurityFormDialogBondTest do
  # The bond section of the dialog that creates and edits a security (#330,
  # ADR-0052): when it stands, how its figures are written and refused on a
  # German page, and that a listing written to a stored bond leaves its terms
  # alone. The rest of the dialog is security_form_dialog_test.exs; the terms
  # on the bond's page are bond_master_data_live_test.exs. Every bond and
  # term is invented.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.Assertions, only: [assert_decimal: 2, assert_decimal: 3]
  import Portfolixir.WorldFixtures, only: [create_security!: 1]
  import PortfolixirWeb.PageHelpers, only: [click: 2, click: 3, form_values: 2, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  import PortfolixirWeb.SecurityDialog,
    only: [
      field_errors: 2,
      find_listing: 2,
      open_edit: 2,
      open_new: 1,
      pick_market: 2,
      save: 2
    ]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios.Bonds

  @form "#security-dialog-form"
  @section "#{@form} [data-role='bond-fields']"

  @euro_chosen "#{@section} select[name='security[face_value_currency_code]'] option[value='EUR'][selected]"

  # A bond with every term but the denomination's currency.
  defp bond!(attrs \\ %{}) do
    bond = %{
      name: "Musterland Anleihe 2031",
      currency_code: "EUR",
      asset_class: "government_bond",
      coupon_rate: "2.5",
      coupon_frequency: "annual",
      maturity_date: ~D[2031-06-15],
      issue_date: ~D[2021-06-15],
      face_value: "1000"
    }

    {:ok, security} = Catalog.create_security(Actor.owner_ui(), Map.merge(bond, attrs))
    security
  end

  defp stored(%{id: id}), do: Catalog.get_security(id)

  # User story (#1068, D-15; review of the master-data signal):
  # As the operator whose security shows no asset class but carries a
  # maturity date and a coupon, and is therefore read as a bond,
  # I want the dialog's bond section to show that data while the class reads
  # blank,
  # so that the data that brings it under the guard can be seen and cleared
  # where it was entered.
  #
  # Acceptance criteria:
  # - Editing it, the class select is blank and the bond section shows the
  #   stored maturity and coupon.
  # - Emptying both and saving clears them; the security is then no bond.
  test "the section stands for a blank class carrying a maturity or a coupon", %{conn: conn} do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: "Ostsee Logistik 4,10\u00A0% 2028/2033",
        currency_code: "EUR",
        coupon_rate: "4.1",
        maturity_date: ~D[2033-06-30]
      })

    assert security.asset_class == nil

    view = open_edit(german(conn), security)
    assert has_element?(view, @section)

    assert %{"asset_class" => "", "maturity_date" => "2033-06-30", "coupon_rate" => "4,1"} =
             form_values(view, @form)

    save(view, %{"coupon_rate" => "", "maturity_date" => ""})

    assert %{coupon_rate: nil, maturity_date: nil} = cleared = stored(security)
    refute Bonds.bond?(cleared)
  end

  # User story (#330, the dialog's bond section F1 and F2):
  # As the operator entering a bond's master data on a German page,
  # I want a bond section in the security dialog while the asset class reads
  # Anleihe or Staatsanleihe, with figures typed the way the page writes
  # them and errors on their fields,
  # so that I enter the data where all master data is entered, and a typo
  # is refused where I made it.
  #
  # Acceptance criteria:
  # - Editing a share shows no bond section; switching the asset class to
  #   either of the two shows it, its denomination currency preset to the
  #   security's, with the convention stated once.
  # - Saving "2,5" %, jährlich, a maturity and a denomination of 1000 stores
  #   them, and the Overview's bond block shows them at once.
  # - Emptying a field clears it.
  test "the section stands for the two bond classes, saves and clears", %{conn: conn} do
    security = create_security!(name: "Musterland Anleihe 2031", asset_class: "equity")
    view = open_edit(german(conn), security)

    for {class, section?} <- [{"equity", false}, {"bond", true}, {"government_bond", true}] do
      view |> form(@form, security: %{asset_class: class}) |> render_change()
      assert has_element?(view, @section) == section?, class
    end

    assert text(view, "#{@section} legend") == "Anleihedaten"
    assert has_element?(view, @euro_chosen)

    assert text(view, "#{@section} .form-help") =~
             "Im Bestand ist ein Stück ein Hundertstel des Nominals"

    save(view, %{
      "coupon_rate" => "2,5",
      "coupon_frequency" => "annual",
      "maturity_date" => "2031-06-15",
      "issue_date" => "2021-06-15",
      "face_value" => "1000",
      "face_value_currency_code" => "EUR"
    })

    saved = stored(security)
    assert_decimal(saved.coupon_rate, "2.5")
    assert_decimal(saved.face_value, "1000")

    assert %{
             asset_class: "government_bond",
             coupon_frequency: "annual",
             maturity_date: ~D[2031-06-15],
             issue_date: ~D[2021-06-15],
             face_value_currency_code: "EUR"
           } = saved

    assert text(view, "[data-role='bond-strip']") =~ "Kupon 2,5\u00A0% p. a. jährlich"

    click(view, "#detail-edit")
    assert %{"coupon_rate" => "2,5"} = form_values(view, @form)
    save(view, %{"coupon_rate" => "", "issue_date" => ""})

    assert %{coupon_rate: nil, issue_date: nil, maturity_date: ~D[2031-06-15]} = stored(security)
  end

  # User story (#330, closing act on U7, finding 7; board
  # ux-review-2026-10-03/04-bond-repairs, B5):
  # As the operator correcting a bond's master data on a German page,
  # I want every refusal of one save shown at once, a figure the page
  # cannot read and a date the security cannot carry alike,
  # so that I fix the form in one round instead of meeting the next error
  # after the first is fixed.
  #
  # Acceptance criteria:
  # - "1.000" or "2.500,0" as the coupon with a maturity on or before the
  #   issue date: the coupon's ambiguity and "muss nach dem Emissionstag
  #   liegen" under the maturity stand together after one save.
  # - A refused coupon keeps a maturity the security can carry from being
  #   stored too: nothing of a refused save is written.
  test "every refusal of one save stands at its field, and nothing is stored", %{conn: conn} do
    bond = bond!()
    view = open_edit(german(conn), bond)
    maturity_marked = "#{@section} input[name='security[maturity_date]'][aria-invalid='true']"

    for {coupon, maturity, date_errors} <- [
          {"1.000", "2020-06-15", ["muss nach dem Emissionstag liegen"]},
          {"2.500,0", "2021-06-15", ["muss nach dem Emissionstag liegen"]},
          {"1.000", "2032-06-15", []}
        ] do
      row = "#{coupon} until #{maturity}"

      save(view, %{
        "coupon_rate" => coupon,
        "maturity_date" => maturity,
        "issue_date" => "2021-06-15"
      })

      assert ["ist mehrdeutig: ohne Tausendertrennzeichen eingeben" <> _] =
               field_errors(view, "coupon_rate")

      assert field_errors(view, "maturity_date") == date_errors, row
      assert has_element?(view, maturity_marked) == (date_errors != []), row

      kept = stored(bond)
      assert_decimal(kept.coupon_rate, "2.5", row)
      assert kept.maturity_date == ~D[2031-06-15], row
    end
  end

  # User story (#330, closing act on U7, finding 8):
  # As the operator editing a bond that has no denomination,
  # I want a save that touches no denomination to write no denomination
  # currency,
  # so that the currency select starting on the security's currency is a
  # convenience, not a value stored behind my back.
  #
  # Acceptance criteria:
  # - Editing a bond without a denomination and saving a new coupon leaves
  #   face_value_currency_code empty, though the select showed EUR.
  # - Entering a denomination writes the currency the select shows with it.
  test "the denomination's currency is written only with a denomination", %{conn: conn} do
    bond = bond!(%{face_value: nil})
    view = open_edit(german(conn), bond)
    assert has_element?(view, @euro_chosen)

    save(view, %{"coupon_rate" => "3"})
    plain = stored(bond)
    assert_decimal(plain.coupon_rate, "3")
    assert plain.face_value_currency_code == nil

    click(view, "#detail-edit")
    save(view, %{"face_value" => "1000", "face_value_currency_code" => "USD"})

    denominated = stored(bond)
    assert_decimal(denominated.face_value, "1000")
    assert denominated.face_value_currency_code == "USD"
  end

  # The bond the fake's Brackenford listing matches by its provider and online
  # id. Both and the ISIN are unique in the database, and no other module
  # stores them: one that did would wait for this test's end (#1047).
  defp listed_bond! do
    bond!(%{
      name: "Brackenford Corp. Anleihe 2031",
      ticker_symbol: "BRKF",
      isin: "USEXMPL40078",
      currency_code: "USD",
      asset_class: "bond",
      provider: "portfolio_performance",
      online_id: "usexmpl40078",
      coupon_rate: "3.75"
    })
  end

  # The dialog on a listing that matches a stored bond. The listing reads as a
  # share, so the class is set back to bond: the section then stands with
  # blank fields, its currency select on the listing's currency.
  defp open_conflict(conn) do
    view = open_new(conn)
    find_listing(view, "brackenford")
    pick_market(view, "NASDAQ")
    assert text(view, "#{@form} [role='alert'] strong") == "This security already exists"

    view |> form(@form, security: %{asset_class: "bond"}) |> render_change()

    assert %{"coupon_rate" => "", "maturity_date" => "", "face_value_currency_code" => "USD"} =
             form_values(view, @form)

    view
  end

  defp assert_terms_kept(bond) do
    kept = stored(bond)
    assert_decimal(kept.coupon_rate, "3.75")
    assert_decimal(kept.face_value, "1000")
    assert {kept.issue_date, kept.maturity_date} == {~D[2021-06-15], ~D[2031-06-15]}
    assert kept.face_value_currency_code == nil, "a denomination currency nobody chose"
    kept
  end

  # User story (#330, closing act on U7, finding 1):
  # As the operator adding a listing of a bond the catalog already holds,
  # I want "Update existing" to leave the bond's master data alone unless I
  # type a value into its section,
  # so that resolving a duplicate never wipes the coupon, maturity and
  # denomination entered before.
  #
  # Acceptance criteria:
  # - With the conflict shown and the bond section blank, "Update existing"
  #   keeps the coupon, maturity, issue date and denomination, and writes no
  #   denomination currency: the select only starts on the listing's.
  # - A bond field chosen in that form is written: the payment becomes
  #   semi-annual.
  test "Update existing keeps the terms the form left blank", %{conn: conn} do
    bond = listed_bond!()
    view = open_conflict(conn)

    save(view, %{"coupon_frequency" => "semi_annual"})

    refute has_element?(view, @form)
    assert assert_terms_kept(bond).coupon_frequency == "semi_annual"
  end

  # User story (#330, closing act on U7, finding 1):
  # As the operator merging a listing's online fields into a bond the
  # catalog already holds,
  # I want the merge to leave the bond's master data alone,
  # so that "Merge online fields" brings the listing's fields and nothing
  # else changes.
  #
  # Acceptance criteria:
  # - With the conflict shown and the bond section blank, "Merge online
  #   fields" keeps the coupon, its payment, the maturity, the issue date and
  #   the denomination, and writes no denomination currency.
  test "Merge online fields keeps the terms the form left blank", %{conn: conn} do
    bond = listed_bond!()
    view = open_conflict(conn)

    # Every field of the form as the page holds it, the blank bond fields
    # and the preset currency select included.
    view |> form(@form) |> render_change()
    click(view, "#security-form-dialog button", "Merge online fields")

    refute has_element?(view, @form)
    assert assert_terms_kept(bond).coupon_frequency == "annual"
  end
end
