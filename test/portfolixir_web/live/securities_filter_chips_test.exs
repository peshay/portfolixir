defmodule PortfolixirWeb.SecuritiesFilterChipsTest do
  # The filters of the securities list: the one-tap chips above the table,
  # the phone's sheet that holds the same families, the builder behind "More
  # filters", and the address that carries every one of them. Which security
  # belongs to a data-quality set is data_quality_test.exs.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      buy!: 2,
      buy!: 3,
      create_security!: 1,
      put_quote!: 3,
      put_rate!: 3,
      sell!: 3
    ]

  import PortfolixirWeb.PageHelpers
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]
  import PortfolixirWeb.SecuritiesPage, only: [listed: 1, result_note: 1]

  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Clock

  defp day(offset), do: Date.add(Clock.today(), offset)

  defp click(view, selector), do: view |> element(selector) |> render_click()

  defp pressed?(view, chip), do: attribute(view, chip, "aria-pressed") == "true"

  # The address the page went to, as a reader writes it.
  defp address(view), do: view |> assert_patch() |> URI.decode()

  # User story (#717, D2):
  # As a local portfolio maintainer,
  # I want "Held" and "Not held" as one-tap chips,
  # so that I read my positions, or what I could tidy up, with one tap.
  #
  # Acceptance criteria:
  # - A chip narrows the list and puts its choice into the address; not held
  #   is what was sold out and what was never bought.
  # - A tap on the pressed chip returns to the full list and its address.
  # - A German page names the chips "Im Bestand" and "Ohne Bestand".
  test "the holding chips narrow the list, and a second tap frees it", %{conn: conn} do
    world = base_world()
    buy!(world, create_security!(name: "Active ETF", ticker: "HELD"), quantity: "4")

    sold = create_security!(name: "Sold Out ETF", ticker: "FLAT")
    buy!(world, sold, quantity: "2", date: ~D[2026-01-03])
    sell!(world, sold, quantity: "2", date: ~D[2026-01-04])
    create_security!(name: "Never Held ETF", ticker: "NEVR")

    view = conn |> german() |> open("/securities")

    for {status, label, names} <- [
          {"held", "Im Bestand", ["Active ETF"]},
          {"not_held", "Ohne Bestand", ["Never Held ETF", "Sold Out ETF"]}
        ] do
      chip = "#sec-chip-#{status}"
      assert text(view, chip) == label

      click(view, chip)
      assert address(view) == "/securities?holding=#{status}"
      assert pressed?(view, chip), status
      assert listed(view) == names, status

      click(view, chip)
      assert address(view) == "/securities"
      refute pressed?(view, chip), status
      assert listed(view) == ["Active ETF", "Never Held ETF", "Sold Out ETF"]
    end
  end

  # User story (#717):
  # As a local portfolio maintainer,
  # I want the Unclassified chip keyed on the stored class,
  # so that the chip, the dashboard's count and the API's predicate (#705)
  # select the same set: a derived class is a guess, not a stated fact (#700).
  #
  # Acceptance criteria:
  # - A security without a stored class is listed, also where its name tells
  #   one; the address carries the canonical condition.
  test "the unclassified chip goes by the stored class, not the derived one", %{conn: conn} do
    create_security!(name: "Classified Equity AG", asset_class: "equity")
    overwrite!(create_security!(name: "World Index ETF"), asset_class: nil)

    view = open(conn, "/securities")
    click(view, "#sec-chip-unclassified")

    assert address(view) == "/securities?filter[]=asset_class:is_nil"
    assert pressed?(view, "#sec-chip-unclassified")
    assert listed(view) == ["World Index ETF"]

    click(view, "#sec-chip-unclassified")
    assert address(view) == "/securities"
    assert length(listed(view)) == 2
  end

  # User story (#717):
  # As a local portfolio maintainer,
  # I want the asset-class chips keyed on the effective class,
  # so that "show me the ETFs" lists every row that reads as an ETF.
  #
  # Acceptance criteria:
  # - One chip per class in use, named as the class.
  # - A row without a stored class goes by the one its name tells.
  # - Two class chips list both classes.
  test "the class chips go by the effective class, and two of them add up", %{conn: conn} do
    create_security!(name: "Plain Equity AG", asset_class: "equity")
    create_security!(name: "Synthetic Coin", asset_class: "crypto")
    create_security!(name: "Stored World ETF", asset_class: "etf")
    overwrite!(create_security!(name: "Legacy Index ETF"), asset_class: nil)

    view = open(conn, "/securities")

    assert texts(view, "[aria-labelledby='sec-family-class'] button") ==
             ["Equity", "ETF", "Cryptocurrency"]

    click(view, "#sec-chip-class-etf")
    assert address(view) == "/securities?class[]=etf"
    assert listed(view) == ["Legacy Index ETF", "Stored World ETF"]

    click(view, "#sec-chip-class-equity")
    assert address(view) == "/securities?class[]=etf&class[]=equity"
    assert listed(view) == ["Legacy Index ETF", "Plain Equity AG", "Stored World ETF"]
  end

  # User story (#717):
  # As a local portfolio maintainer,
  # I want one chip per currency in use, two of them adding up,
  # so that "the EUR and USD part of the catalog" is two taps.
  #
  # Acceptance criteria:
  # - A currency no security carries has no chip.
  test "the currency chips are the currencies in use, and two of them add up", %{conn: conn} do
    for {name, currency} <- [{"Euro AG", "EUR"}, {"Dollar Inc.", "USD"}, {"Pound plc", "GBP"}],
        do: create_security!(name: name, currency: currency)

    view = open(conn, "/securities")

    assert texts(view, "[aria-labelledby='sec-family-cur'] button") == ["EUR", "GBP", "USD"]

    click(view, "#sec-chip-cur-USD")
    assert address(view) == "/securities?cur[]=USD"
    assert listed(view) == ["Dollar Inc."]

    click(view, "#sec-chip-cur-EUR")
    assert listed(view) == ["Dollar Inc.", "Euro AG"]
  end

  # User story (#717, #705):
  # As a local portfolio maintainer,
  # I want the data-quality chips to be the predicates the dashboard counts
  # and the API serves,
  # so that a chip opens exactly the set an alarm links into.
  #
  # Acceptance criteria:
  # - Each chip lists its predicate's set and stands in the address as `dq`.
  # - A priced security in a currency with a stored rate misses no rate.
  test "each data-quality chip lists its predicate's set", %{conn: conn} do
    create_security!(name: "Unpriced AG")

    for {name, currency, offset} <- [
          {"Fresh AG", "EUR", 0},
          {"Stale AG", "EUR", -30},
          {"Rateless Inc.", "USD", 0},
          {"Rated AB", "SEK", 0},
          {"Listed Elsewhere plc", "EUR", 0}
        ],
        do: put_quote!(create_security!(name: name, currency: currency), day(offset), "50")

    put_rate!("SEK", ~D[2026-02-17], "11.20")

    "Listed Elsewhere plc" |> security_named() |> overwrite!(provider_currency: "GBP")

    view = open(conn, "/securities")

    for {id, names} <- [
          {"stale_quote", ["Stale AG", "Unpriced AG"]},
          {"missing_quote", ["Unpriced AG"]},
          {"missing_fx", ["Rateless Inc."]},
          {"currency_mismatch", ["Listed Elsewhere plc"]}
        ] do
      click(view, "#sec-chip-#{id}")
      assert address(view) == "/securities?dq=#{id}"
      assert pressed?(view, "#sec-chip-#{id}"), id
      assert listed(view) == names, id
      assert Enum.map(DataQuality.list(id), & &1.security.name) == names, id
    end
  end

  defp security_named(name),
    do: Enum.find(Portfolixir.Catalog.list_securities(), &(&1.name == name))

  # User story (#717):
  # As a local portfolio maintainer,
  # I want the builder behind "More filters" with a count,
  # so that it stays within reach and never hides a filter that is on.
  #
  # Acceptance criteria:
  # - It counts what no chip shows: a builder condition, and a data-quality
  #   set without a chip of its own.
  # - It opens the builder.
  test "More filters counts what no chip shows and opens the builder", %{conn: conn} do
    count = "#more-filters-toggle [data-role='more-filters-count']"

    for {query, shown} <- [
          {"", []},
          {"?filter[]=asset_class:is_nil", []},
          {"?dq=stale_quote", []},
          {"?dq=missing_logo", ["1"]},
          {"?dq=missing_logo&filter[]=name:contains:Count&filter[]=asset_class:is_nil", ["2"]}
        ] do
      assert conn |> open("/securities" <> query) |> texts(count) == shown, query
    end

    view = open(conn, "/securities")
    click(view, "#more-filters-toggle")
    assert has_element?(view, "#filter-popover #securities-filter-form")
  end

  # User story (#1104, board 02, pick N6 A):
  # As the operator filtering the list by a yes-or-no field,
  # I want the condition to read "Retired: no", or "Stillgelegt: nein" on a
  # German page, and the builder to offer the same two words,
  # so that the chip names the set the list shows in my language.
  #
  # Acceptance criteria:
  # - A condition on any boolean field reads "<field>: <yes or no>".
  # - Changing the builder's column from Name to a boolean one leaves one
  #   select, labelled "Value" once, its first word chosen, and no input for
  #   a value: the operator posted for Name is not the new field's.
  test "a yes-or-no condition reads and is built in those two words", %{conn: conn} do
    for {page, conditions, value, yes_no} <- [
          {conn, ["Retired: no", "Benchmark: yes"], "Value", ["yes", "no"]},
          {german(conn), ["Stillgelegt: nein", "Benchmark: ja"], "Wert", ["ja", "nein"]}
        ] do
      view =
        open(page, "/securities?filter[]=is_retired:is_false&filter[]=is_benchmark:is_true")

      assert texts(view, "#filter-chips .chip > span") == conditions

      click(view, "#more-filters-toggle")
      form = element(view, "#securities-filter-form")
      render_change(form, %{"field" => "name", "operator" => "eq", "value" => ""})
      assert has_element?(view, "#securities-filter-form input[name='value']")

      render_change(form, %{"field" => "is_retired", "operator" => "eq", "value" => ""})
      refute has_element?(view, "#securities-filter-form [name='value']")
      assert Enum.count(texts(form, "label > span"), &(&1 == value)) == 1
      assert texts(form, "select[name='operator'] option") == yes_no
      assert attribute(form, "select[name='operator'] option[selected]", "value") == "is_true"
    end
  end

  # User story:
  # As a local portfolio maintainer,
  # I want a condition I build to narrow the list and to stand above it,
  # so that I see what the list leaves out and can take it back.
  #
  # Acceptance criteria:
  # - The condition reads as field, operator and the value's own name; its
  #   cross removes it, and the list and its address are as before.
  test "a condition from the builder narrows the list until it is removed", %{conn: conn} do
    create_security!(name: "Arbolia Inc.", asset_class: "equity")
    create_security!(name: "Bitcoin", asset_class: "crypto")

    view = open(conn, "/securities")
    click(view, "#more-filters-toggle")

    view
    |> element("#securities-filter-form")
    |> render_submit(%{"field" => "asset_class", "operator" => "eq", "value" => "crypto"})

    assert address(view) == "/securities?filter[]=asset_class:eq:crypto"
    assert texts(view, "#filter-chips .chip") == ["Asset class = Cryptocurrency"]
    assert listed(view) == ["Bitcoin"]

    click(view, "#filter-chips .chip-remove")
    assert address(view) == "/securities"
    refute has_element?(view, "#filter-chips")
    assert listed(view) == ["Arbolia Inc.", "Bitcoin"]
  end

  # User story (#717):
  # As a local portfolio maintainer closing classification gaps,
  # I want "is unclassified" among the asset class's operators,
  # so that the builder reaches the set the chip does.
  #
  # Acceptance criteria:
  # - Applied, it presses the Unclassified chip and adds no condition of its
  #   own.
  test "the builder's \"is unclassified\" is the Unclassified chip", %{conn: conn} do
    create_security!(name: "Arbolia Inc.")
    overwrite!(create_security!(name: "Amblewick"), asset_class: nil)

    view = open(conn, "/securities")
    click(view, "#more-filters-toggle")
    form = element(view, "#securities-filter-form")

    render_change(form, %{"field" => "asset_class"})
    assert List.last(texts(form, "select[name='operator'] option")) == "is unclassified"

    render_submit(form, %{"field" => "asset_class", "operator" => "is_nil"})
    assert pressed?(view, "#sec-chip-unclassified")
    refute has_element?(view, "#filter-chips")
    assert listed(view) == ["Amblewick"]
  end

  # User story (#705):
  # As a maintainer looking at the securities list,
  # I want every data-quality set in the filter control itself,
  # so that I reach one without going by the dashboard's link.
  #
  # Acceptance criteria:
  # - It offers the sets the predicates define, each once.
  # - Choosing one narrows the list and presses its chip.
  test "the builder offers every data-quality set", %{conn: conn} do
    put_quote!(create_security!(name: "Fresh AG"), day(-1), "100")
    put_quote!(create_security!(name: "Stale AG"), day(-30), "100")

    view = open(conn, "/securities")
    click(view, "#more-filters-toggle")

    offered = view |> document() |> Floki.attribute("#securities-dq-form option", "value")
    assert offered == ["" | DataQuality.ids()]

    view |> element("#securities-dq-form") |> render_change(%{"dq" => "stale_quote"})
    assert address(view) == "/securities?dq=stale_quote"
    assert pressed?(view, "#sec-chip-stale_quote")
    assert listed(view) == ["Stale AG"]
  end

  @sheet "#securities-filter-sheet"
  @sheet_count "#filter-sheet-toggle [data-role='filter-sheet-count']"

  defp two_securities! do
    create_security!(name: "Arbolia Inc.", currency: "USD", asset_class: "equity")
    create_security!(name: "Bitcoin", currency: "EUR", asset_class: "crypto")
  end

  # User story (#800, review C4, variant B):
  # As a local portfolio maintainer filtering the list on the phone,
  # I want the chip families behind one Filter control that opens a sheet
  # and counts the chips that are on,
  # so that the list starts right under the search and every chip stays
  # within reach.
  #
  # Acceptance criteria:
  # - The control opens a dialog with every family and the builder's toggle;
  #   the row above the table stays as it is.
  # - A chip in the sheet applies at once and is counted; Reset clears every
  #   family; Done closes the sheet.
  test "the phone's sheet holds every family and counts the chips", %{conn: conn} do
    two_securities!()
    view = open(conn, "/securities")

    toggle = "#filter-sheet-toggle"
    assert attribute(view, toggle, "aria-haspopup") == "dialog"
    assert attribute(view, toggle, "aria-expanded") == "false"
    assert text(view, toggle) == "Filter"
    refute has_element?(view, @sheet)

    click(view, toggle)
    assert attribute(view, toggle, "aria-expanded") == "true"
    assert has_element?(view, ~s(dialog#{@sheet}[phx-hook="ModalDialog"]))

    assert view |> document() |> Floki.attribute("#{@sheet} .filter-sheet__families button", "id") ==
             ~w(sheet-chip-held sheet-chip-not_held sheet-chip-unclassified
                sheet-chip-stale_quote sheet-chip-missing_quote sheet-chip-missing_fx
                sheet-chip-currency_mismatch sheet-chip-cur-EUR sheet-chip-cur-USD
                sheet-chip-class-equity sheet-chip-class-crypto
                sheet-changed-since-chips-today sheet-changed-since-chips-7d
                sheet-changed-since-chips-30d sheet-more-filters-toggle)

    assert has_element?(view, "#securities-filter-chips #sec-chip-held")
    assert has_element?(view, "#securities-filter-chips #more-filters-toggle")

    click(view, "#sheet-chip-held")
    assert address(view) == "/securities?holding=held"
    assert has_element?(view, @sheet)
    assert pressed?(view, "#sheet-chip-held")
    assert text(view, @sheet_count) == "1"

    click(view, "#sheet-chip-class-crypto")
    assert address(view) == "/securities?class[]=crypto&holding=held"
    assert text(view, @sheet_count) == "2"

    click(view, "#filter-sheet-reset")
    assert address(view) == "/securities"
    refute has_element?(view, @sheet_count)
    refute pressed?(view, "#sheet-chip-held")

    click(view, "#filter-sheet-done")
    refute has_element?(view, @sheet)
    assert attribute(view, toggle, "aria-expanded") == "false"
  end

  # User story (#800): the same operator, building a condition on the phone.
  #
  # Acceptance criteria:
  # - The builder opens inside the sheet, once on the page.
  # - Escape closes the sheet: the dialog's hook sends the event its element
  #   names.
  test "the builder opens inside the sheet, and Escape closes it", %{conn: conn} do
    view = open(conn, "/securities")
    click(view, "#filter-sheet-toggle")
    click(view, "#sheet-more-filters-toggle")

    assert [_builder] = view |> document() |> Floki.find("#filter-popover")
    assert has_element?(view, "#{@sheet} #filter-popover")

    view |> element(@sheet) |> render_hook(attribute(view, @sheet, "data-close-event"), %{})
    refute has_element?(view, @sheet)
  end

  test "the sheet names its families and controls in German", %{conn: conn} do
    two_securities!()
    view = conn |> german() |> open("/securities")
    click(view, "#filter-sheet-toggle")

    assert texts(view, "#{@sheet} .filter-sheet__label, #{@sheet} .filter-chips__family") ==
             ["Bestand", "Datenqualität", "Währung", "Anlageklasse", "Geändert seit"]

    assert text(view, "#filter-sheet-reset") == "Zurücksetzen"
    assert text(view, "#filter-sheet-done") == "Fertig"
  end

  # User story (#651, UX-DR2):
  # As a local portfolio maintainer,
  # I want the list's filters in its address,
  # so that a link, the Overview's data-quality line among them, opens the
  # list filtered.
  #
  # Acceptance criteria:
  # - Each address below opens the list on the securities named beside it; a
  #   search stands in its field, a condition a chip shows presses it.
  # - Opening a security keeps the search in the address and in its field.
  test "an address opens the list filtered, and a row keeps it", %{conn: conn} do
    arbolia = create_security!(name: "Arbolia Inc.", currency: "USD", asset_class: "equity")
    bitcoin = create_security!(name: "Bitcoin", asset_class: "crypto")
    buy!(base_world(), bitcoin)
    overwrite!(create_security!(name: "Mystery Instrument"), asset_class: nil)

    for {query, names, chips} <- [
          {"q=Arbolia", ["Arbolia Inc."], []},
          {"holding=held", ["Bitcoin"], ["Held"]},
          {"filter[]=asset_class:is_nil", ["Mystery Instrument"], ["Unclassified"]},
          {"filter[]=currency_code:eq:USD", ["Arbolia Inc."], []}
        ] do
      view = open(conn, "/securities?" <> query)
      assert listed(view) == names, query
      assert texts(view, "#securities-filter-chips [aria-pressed='true']") == chips, query
    end

    view = open(conn, "/securities?q=Arbolia")
    field = "#securities-search-form input[name='query']"
    assert attribute(view, field, "value") == "Arbolia"

    click(view, "#security-row-#{arbolia.id} .row-target")
    assert address(view) == "/securities/#{arbolia.id}?q=Arbolia"
    assert attribute(view, field, "value") == "Arbolia"
  end

  # User story (#651):
  # As the operator following a link someone shortened or an old bookmark,
  # I want a filter the list does not know left out,
  # so that the page opens on the whole list instead of failing.
  #
  # Acceptance criteria:
  # - An unknown field, a condition without an operator, an operator the
  #   field does not have, an unknown set, holding status, currency or class,
  #   and a search that is a list: each is left out.
  test "an address with an unknown filter opens the whole list", %{conn: conn} do
    create_security!(name: "Sane AG")

    for query <- ~w(
          filter[]=bogus_key:eq:zzz filter[]=oops filter[]=name:is_true dq=bogus
          holding=bogus cur[]=euro class[]=bogus q[]=foo) do
      view = open(conn, "/securities?" <> query)
      assert listed(view) == ["Sane AG"], query
      refute has_element?(view, "#filter-chips"), query
      assert texts(view, "#securities-filter-chips [aria-pressed='true']") == [], query
    end
  end

  # User story (#1102):
  # As a maintainer following an Overview count to its list,
  # I want the page to leave out what the count leaves out, a benchmark and
  # a retired security,
  # so that a count of N opens a list of N.
  #
  # Acceptance criteria:
  # - Neither is listed among the unpriced or the ones without a logo; both
  #   stay on the unfiltered page.
  test "the data-quality lists leave out a retired security and a benchmark", %{conn: conn} do
    create_security!(name: "Open Gap AG")
    overwrite!(create_security!(name: "Retired Gap AG"), is_retired: true)
    overwrite!(create_security!(name: "Index Gap ETF"), is_benchmark: true)

    for {query, names} <- [
          {"?dq=missing_logo", ["Open Gap AG"]},
          {"?dq=missing_quote", ["Open Gap AG"]},
          {"", ["Index Gap ETF", "Open Gap AG", "Retired Gap AG"]}
        ] do
      assert conn |> open("/securities" <> query) |> listed() == names, query
    end
  end

  # User story (#561):
  # As a local portfolio maintainer looking at the securities without a logo,
  # I want one button that looks for all of them again, with its answer on
  # the page,
  # so that I need not go row by row.
  #
  # Acceptance criteria:
  # - Only the missing-logo list offers it; its answer stands above the list.
  # - Taking the filter off returns to the whole list, its address and no
  #   button.
  test "the missing-logo list offers one retry for all", %{conn: conn} do
    create_security!(name: "Logoless AG")
    view = open(conn, "/securities?dq=missing_logo")
    assert texts(view, "#filter-chips .chip") == ["No logo"]

    click(view, "#retry-missing-logos")
    assert result_note(view) == "Logo lookup queued for all securities without a logo."

    click(view, "#filter-chips .chip-remove")
    assert address(view) == "/securities"
    refute has_element?(view, "#filter-chips")
    refute has_element?(view, "#retry-missing-logos")
  end
end
