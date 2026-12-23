defmodule PortfolixirWeb.ImportsSecurityPickerLiveTest do
  # Board ux-design-2026-10-27/02-imports-mapping, Q1 B (security review
  # 2026-10-12, H45; Sprint 21 γ7): the preview's security mapping without
  # the catalog in every row. A plain creation reads as its answer, "Created
  # as new: …", and "Map elsewhere…" opens the merge dialog's search field
  # and its radio cards inside the row, loaded on demand; a decision row's
  # candidates are its cards. No row renders the catalog. The bound itself
  # is pinned in `PortfolixirWeb.ImportsSecurityMappingBoundTest`. Every
  # name, amount and identifier is synthetic.
  use PortfolixirWeb.ConnCase

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Imports
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo

  @sorrel %{"name" => "Sorrel Bay Foods AG", "currency" => "EUR"}
  @holding %{"name" => "Larkspur Rail Holding AG", "isin" => "DE0007654329", "currency" => "EUR"}
  @brightwater %{"name" => "Brightwater Utilities SE", "wkn" => "BWU001", "currency" => "EUR"}

  # What the picker says where more securities match than it lists.
  @cut "More than 25 securities match; the first 25 by name are shown, " <>
         "and a narrower search finds the rest."

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "PP Import Target",
        base_currency_code: "EUR"
      })

    larkspur = security!(%{name: "Larkspur Rail AG", isin: "DE0001234565"})
    bright_a = security!(%{name: "Brightwater Utilities SE", wkn: "BWU001", isin: nil})
    bright_b = security!(%{name: "Brightwater Utilities SE", wkn: "BWU001", ticker_symbol: nil})
    for i <- 1..12, do: security!(%{name: "Catalog Security #{i}"})

    %{portfolio: portfolio, larkspur: larkspur, bright: [bright_a, bright_b]}
  end

  # User story (H45, Sprint 21 γ7, Q1 B): As the operator reviewing the
  # securities a file creates, I want each plain creation to read as its
  # answer with one control to map it elsewhere, and nothing suggested until
  # I search, so that the preview carries no catalog list per row and the
  # common case reads at a glance.
  #
  # Acceptance criteria:
  # - A plain creation reads "Created as new: Sorrel Bay Foods AG" with the
  #   button "Map elsewhere…"; its choice rides as the hidden input
  #   `security[<key>][choice]` = "create". No `<select>` and no `<option>`
  #   anywhere in the securities step.
  # - "Map elsewhere…" opens, inside the row, a group labelled "Map
  #   elsewhere: Larkspur Rail Holding AG": the search field ("Search
  #   securities: name, ISIN, WKN or ticker", placeholder "Name, ISIN, WKN
  #   or ticker"), the cards' legend "Map to" with the one card "+ Create
  #   new: Larkspur Rail Holding AG", checked, and the basis line "The
  #   catalog is searched by name, ISIN, WKN and ticker; nothing is
  #   suggested."
  # - A search lists its hits as cards after the creation: "Larkspur Rail
  #   AG", "EUR · DE0001234565 · created <date>", "0 bookings"; a search
  #   with no hit says "No security matches."
  # - A pick closes the picker into "Mapped to: Larkspur Rail AG · EUR ·
  #   DE0001234565" with "Change…", the ISIN change is offered as before,
  #   and the summary counts one new security, not two.
  # - Confirmed, the holding's purchase is booked on Larkspur Rail AG and no
  #   security named "Larkspur Rail Holding AG" is created.
  test "a creation reads as its answer, and the remap opens a search on ask", %{
    conn: conn,
    larkspur: larkspur
  } do
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@sorrel, "2026-01-15"), purchase(@holding, "2026-01-16")])

    mapping = "#import-security-mapping"
    refute has_element?(view, mapping <> " select")
    refute has_element?(view, mapping <> " option")

    sorrel = row(view, "Sorrel Bay Foods AG")

    assert text(view, sorrel <> " .mapping-target__current") =~
             "Created as new: Sorrel Bay Foods AG"

    assert has_element?(view, sorrel <> " button.link-button", "Map elsewhere…")

    assert has_element?(
             view,
             sorrel <>
               ~s( input[type="hidden"][name="security[#{key("Sorrel Bay Foods AG")}][choice]"][value="create"])
           )

    assert text(view, mapping <> " [data-role='plain-creates'] summary") ==
             "2 new securities will be created"

    holding = row(view, "Larkspur Rail Holding AG")
    view |> element(holding <> " button.link-button", "Map elsewhere…") |> render_click()

    picker =
      holding <>
        " .mapping-remap[role='group'][aria-label='Map elsewhere: Larkspur Rail Holding AG']"

    assert has_element?(view, picker)

    assert has_element?(
             view,
             picker <>
               " .search-field input[type='search'][aria-label='Search securities: name, ISIN, WKN or ticker'][placeholder='Name, ISIN, WKN or ticker']"
           )

    assert text(view, picker <> " .merge-targets legend") == "Map to"

    assert texts(view, picker <> " .merge-target .merge-target__name b") == [
             "+ Create new: Larkspur Rail Holding AG"
           ]

    assert has_element?(
             view,
             picker <> " .merge-target input[type='radio'][value='create'][checked]"
           )

    assert text(view, picker <> " .mapping-remap__basis") ==
             "The catalog is searched by name, ISIN, WKN and ticker; nothing is suggested."

    search(view, "Larkspur Rail Holding AG", "Lark")

    assert texts(view, picker <> " .merge-target .merge-target__name b") == [
             "+ Create new: Larkspur Rail Holding AG",
             "Larkspur Rail AG"
           ]

    created = PortfolixirWeb.Format.date(NaiveDateTime.to_date(larkspur.inserted_at))

    assert text(view, picker <> " .merge-target[data-id='#{larkspur.id}'] small") ==
             "EUR · DE0001234565 · created #{created}"

    assert text(view, picker <> " .merge-target[data-id='#{larkspur.id}'] .merge-target__balance") ==
             "0 bookings"

    search(view, "Larkspur Rail Holding AG", "Nothing like it")
    assert has_element?(view, picker <> " .mapping-remap__empty", "No security matches.")

    search(view, "Larkspur Rail Holding AG", "Lark")
    choose(view, "Larkspur Rail Holding AG", "existing:#{larkspur.id}")

    refute has_element?(view, holding <> " .mapping-remap")

    assert text(view, holding <> " .mapping-target__current") ==
             "Mapped to: Larkspur Rail AG · EUR · DE0001234565 Change…"

    assert has_element?(view, holding <> " button.link-button", "Change…")

    assert has_element?(
             view,
             holding <>
               ~s( input[type="checkbox"][name="security[#{key("Larkspur Rail Holding AG")}][record_isin_change]"])
           )

    assert text(view, mapping <> " [data-role='plain-creates'] summary") ==
             "1 new security will be created"

    view |> element("form#pp-import-apply") |> render_submit()
    assert render_async(view, 2_000) =~ "Created transactions: 2"

    assert Repo.one(
             from(t in Transaction, where: t.security_id == ^larkspur.id, select: count(t.id))
           ) == 1

    refute Enum.any?(Catalog.list_securities(), &(&1.name == "Larkspur Rail Holding AG"))
  end

  # User story (#1342, the picker half; board ux-design-2026-11-01-sprint22/01-i1 ⑧):
  # As a screen-reader user searching the import's security picker,
  # I want to hear how many securities my search found, or that none did,
  # so that I know what the cards hold without tabbing into them.
  #
  # Acceptance criteria:
  # - The opened picker carries one `role="status"` region
  #   (`[data-role='remap-status']`) before any search, empty, so the first
  #   announcement is not lost.
  # - A search with hits puts "1 security matches." / "2 securities
  #   match." into it, for assistive technology only (the cards show the
  #   hits); a search with none puts the visible "No security matches."
  #   into it. At rest, and holding only the count, the region leaves the
  #   picker's grid flow (it adds no row and no gap).
  test "the picker announces its hit count and its empty state", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@holding, "2026-01-16")])

    holding = row(view, "Larkspur Rail Holding AG")
    view |> element(holding <> " button.link-button", "Map elsewhere…") |> render_click()

    status = holding <> " .mapping-remap [role='status'][data-role='remap-status']"
    assert has_element?(view, status)
    assert text(view, status) == ""

    search(view, "Larkspur Rail Holding AG", "Lark")
    assert text(view, status <> " .visually-hidden") == "1 security matches."

    search(view, "Larkspur Rail Holding AG", "Catalog Security 1")
    assert text(view, status <> " .visually-hidden") =~ ~r/^\d+ securities match\.$/

    search(view, "Larkspur Rail Holding AG", "Nothing like it")
    assert text(view, status <> " .mapping-remap__empty") == "No security matches."
    refute has_element?(view, status <> " .visually-hidden")

    # At rest and with only the count, the region adds no grid row or gap.
    assert File.read!("priv/static/app.css") =~
             ~r/\.mapping-remap__status:not\(:has\(\.mapping-remap__empty\)\) \{\s*position: absolute;/
  end

  # User story (UX-DR26, a cut list says so; the picker's cap of 25, Q1 B):
  # As the operator mapping a security elsewhere by a word that many
  # securities carry,
  # I want the picker to say that it shows only the first of them,
  # so that I narrow the search instead of taking the 25 cards for all there
  # is.
  #
  # Acceptance criteria:
  # - Exactly 25 matches are 25 cards and "25 securities match.", the whole
  #   answer, with no word of a cut.
  # - With a 26th, the 25 cards stay and the status region holds one line,
  #   visible as well as announced: "More than 25 securities match; the
  #   first 25 by name are shown, and a narrower search finds the rest." The
  #   cap is never announced as the count, and the line takes its row in the
  #   picker (the region leaves the flow only at rest or with the count).
  # - A search narrowed to the 26th finds it and counts one.
  test "a search over the cap says that its list is cut and does not count the cap", %{
    conn: conn
  } do
    for i <- 11..35, do: security!(%{name: "Quayside Fund #{i}"})

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@holding, "2026-01-16")])

    holding = row(view, "Larkspur Rail Holding AG")
    view |> element(holding <> " button.link-button", "Map elsewhere…") |> render_click()

    status = holding <> " .mapping-remap [data-role='remap-status']"
    cards = holding <> " .mapping-remap .merge-target[data-id]"

    search(view, "Larkspur Rail Holding AG", "Quayside")
    assert length(ids(view, cards)) == 25
    assert text(view, status) == "25 securities match."
    refute has_element?(view, status <> " [data-role='remap-cut']")

    last = security!(%{name: "Quayside Fund 36"})
    search(view, "Larkspur Rail Holding AG", "Quayside Fund")

    assert text(view, status) == @cut
    assert text(view, status <> " > p[data-role='remap-cut']") == @cut
    refute has_element?(view, status <> " .visually-hidden")
    assert length(ids(view, cards)) == 25
    refute "#{last.id}" in ids(view, cards)

    search(view, "Larkspur Rail Holding AG", "Quayside Fund 36")
    assert ids(view, cards) == ["#{last.id}"]
    assert text(view, status) == "1 security matches."

    assert File.read!("priv/static/app.css") =~
             ~r/\.mapping-remap__status:has\(\.mapping-remap__cut\) \{\s*position: static;/
  end

  # User story (H45, Sprint 21 γ7, Q1 B; board 02, found while drawing 2):
  # As the operator asked to decide between securities that share an
  # identifier, I want the candidates themselves as the choices, with
  # "+ Create new" beside them and a search for the rare case that is
  # neither, so that the row answers its own question without listing the
  # catalog.
  #
  # Acceptance criteria:
  # - The decision row shows its two candidates and "+ Create new:
  #   Brightwater Utilities SE" as radio cards, none checked, and the button
  #   "Search for another security…"; "Decide…" is gone.
  # - Beside the cards the securities step offers no list of the catalog and
  #   names no security that is no candidate.
  # - The still-to-map hint names the security until a card is chosen; a
  #   chosen candidate unlocks the confirm.
  # - "Search for another security…" opens the search inside the row.
  test "a decision row's candidates are its cards, and a search is one ask away", %{
    conn: conn,
    bright: [bright_a, bright_b]
  } do
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@sorrel, "2026-01-15"), purchase(@brightwater, "2026-01-17")])

    decision = "#import-security-mapping [data-role='security-decision']"

    assert texts(view, decision <> " .merge-target .merge-target__name b") == [
             "Brightwater Utilities SE",
             "Brightwater Utilities SE",
             "+ Create new: Brightwater Utilities SE"
           ]

    assert has_element?(view, decision <> " .merge-target[data-id='#{bright_a.id}']")
    assert has_element?(view, decision <> " .merge-target[data-id='#{bright_b.id}']")
    refute has_element?(view, decision <> " input[type='radio'][checked]")
    refute render(view) =~ "Decide…"

    mapping = "#import-security-mapping"
    for list <- ~w(select option datalist), do: refute(has_element?(view, "#{mapping} #{list}"))
    for i <- 1..12, do: refute(text(view, mapping) =~ "Catalog Security #{i}")
    refute text(view, mapping) =~ "Larkspur Rail AG"

    assert has_element?(view, decision <> " button.link-button", "Search for another security…")

    assert view |> element("#import-missing-hint") |> render() =~
             "security: Brightwater Utilities SE"

    choose(view, "Brightwater Utilities SE", "existing:#{bright_a.id}")

    assert has_element?(
             view,
             decision <> " input[type='radio'][value='existing:#{bright_a.id}'][checked]"
           )

    refute has_element?(view, "#pp-import-confirm[disabled]")

    view
    |> element(decision <> " button.link-button", "Search for another security…")
    |> render_click()

    assert has_element?(view, decision <> " .mapping-remap .search-field input[type='search']")
  end

  # User story (H45, Sprint 21 γ7, Q1 B; the γ7 review, R-B1): As the
  # operator who opened "N new securities will be created" to map one of
  # them elsewhere, I want the section to stay open while I open the
  # picker, search and pick, so that my picker never opens into a collapsed
  # section.
  #
  # Acceptance criteria:
  # - The plain creations' `<details>` keeps the `open` the browser set on
  #   it across every patch with the shell's `DisclosureState` hook (an id
  #   of its own; the house fix for a `<details>` inside a live form, #869),
  #   since the server renders no `open` and a patch would otherwise
  #   remove it.
  # - It still does after the picker opened, a search and a pick.
  test "the plain creations' section keeps the open state the browser gave it", %{
    conn: conn,
    larkspur: larkspur
  } do
    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@sorrel, "2026-01-15"), purchase(@holding, "2026-01-16")])

    assert keeps_open?(view)

    holding = row(view, "Larkspur Rail Holding AG")
    view |> element(holding <> " button.link-button", "Map elsewhere…") |> render_click()
    search(view, "Larkspur Rail Holding AG", "Lark")
    assert keeps_open?(view)

    choose(view, "Larkspur Rail Holding AG", "existing:#{larkspur.id}")
    assert keeps_open?(view)
  end

  # User story (H45, Sprint 21 γ7, Q1 B; the γ7 review, R-S1): As the
  # operator mapping a security with the keyboard, I want the focus in the
  # search field when the picker opens, on "Change…" once I picked, and the
  # cards browsed with the arrow keys without each arrow committing a pick,
  # so that I never lose my place to the page's top and can look at every
  # card before I choose one.
  #
  # Acceptance criteria:
  # - At rest no row's control takes the focus (`phx-mounted` focus on no
  #   "Map elsewhere…").
  # - The opened picker's search field takes the focus as it mounts.
  # - After a pick, that row's "Change…" takes the focus as it mounts; no
  #   other row's control does.
  # - The picker's cards and a decision row's cards are a `RemapCards`
  #   group (`phx-hook`, an id of their own): the arrow keys, Home and End
  #   move the focus between the cards without checking one; Space or Enter
  #   picks the focused card, and Enter never submits the import.
  test "the picker keeps the keyboard's place: focus on open and on pick, cards browsed by arrow",
       %{conn: conn, larkspur: larkspur} do
    {:ok, view, _html} = live(conn, "/imports")

    upload(view, [
      purchase(@sorrel, "2026-01-15"),
      purchase(@holding, "2026-01-16"),
      purchase(@brightwater, "2026-01-17")
    ])

    assert focus_on_mount(view, "#import-security-mapping button.link-button") == []

    holding = row(view, "Larkspur Rail Holding AG")
    view |> element(holding <> " button.link-button", "Map elsewhere…") |> render_click()
    assert focus_on_mount(view, holding <> " .mapping-remap input[type='search']") == [true]

    cards = holding <> " .mapping-remap fieldset.merge-targets"

    assert has_element?(
             view,
             cards <>
               "[phx-hook='RemapCards'][id='remap-cards-#{key("Larkspur Rail Holding AG")}']"
           )

    decision = "#import-security-mapping [data-role='security-decision'] fieldset.merge-targets"

    assert has_element?(
             view,
             decision <>
               "[phx-hook='RemapCards'][id='decision-cards-#{key("Brightwater Utilities SE")}']"
           )

    search(view, "Larkspur Rail Holding AG", "Lark")
    choose(view, "Larkspur Rail Holding AG", "existing:#{larkspur.id}")

    assert focus_on_mount(view, holding <> " button.link-button") == [true]
    assert focus_on_mount(view, row(view, "Sorrel Bay Foods AG") <> " button.link-button") == []

    hook = File.read!("lib/portfolixir_web/layout_view.ex")
    [_, remap_cards] = String.split(hook, "Hooks.RemapCards = {", parts: 2)
    [remap_cards | _] = String.split(remap_cards, "\n            };", parts: 2)

    for key <- ~w(ArrowDown ArrowUp ArrowRight ArrowLeft Home End Enter),
        do: assert(remap_cards =~ ~s("#{key}"), "RemapCards does not handle #{key}")

    assert remap_cards =~ "preventDefault"
    assert remap_cards =~ ".focus()"
  end

  # User story (H45, Sprint 21 γ7, Q1 B; design critic D, DD-S2): As the
  # operator searching for another security on a decision row, I want the
  # search to list only securities the row's cards do not already show, so
  # that one security never stands twice in the row's one radio group.
  #
  # Acceptance criteria:
  # - A search on a decision row that finds its candidates and one other
  #   security lists only the other one under the search; each candidate
  #   stays one card above.
  # - A search that finds only the row's candidates says "No other security
  #   matches."
  test "a decision row's search lists only securities its cards do not show", %{
    conn: conn,
    bright: [bright_a, bright_b]
  } do
    other = security!(%{name: "Brightwater Harbour AG"})

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@brightwater, "2026-01-17")])

    decision = "#import-security-mapping [data-role='security-decision']"

    view
    |> element(decision <> " button.link-button", "Search for another security…")
    |> render_click()

    search(view, "Brightwater Utilities SE", "Brightwater")

    for id <- [bright_a.id, bright_b.id],
        do: assert(length(ids(view, decision <> " .merge-target[data-id='#{id}']")) == 1)

    assert ids(view, decision <> " .mapping-remap .merge-target") == ["#{other.id}"]

    search(view, "Brightwater Utilities SE", "Brightwater Utilities")
    refute has_element?(view, decision <> " .mapping-remap .merge-target")
    assert has_element?(view, decision <> " .mapping-remap__empty", "No other security matches.")
  end

  # User story (UX-DR26, a cut list says so; design critic D, DD-S2):
  # As the operator searching for another security on a decision row,
  # I want the row's own candidates to take no place in the search's 25,
  # so that no match goes missing because the cards above already show two.
  #
  # Acceptance criteria:
  # - A word that the row's two candidates and 25 other securities carry
  #   lists the 25 others and announces "25 securities match."
  # - With a 26th other, the 25 stay and the picker says the list is cut.
  test "a decision row's candidates take no place in the search's cap", %{conn: conn} do
    for i <- 11..35, do: security!(%{name: "Brightwater Water Works #{i}"})

    {:ok, view, _html} = live(conn, "/imports")
    upload(view, [purchase(@brightwater, "2026-01-17")])

    decision = "#import-security-mapping [data-role='security-decision']"
    status = decision <> " .mapping-remap [data-role='remap-status']"
    cards = decision <> " .mapping-remap .merge-target"

    view
    |> element(decision <> " button.link-button", "Search for another security…")
    |> render_click()

    search(view, "Brightwater Utilities SE", "Brightwater")
    assert length(ids(view, cards)) == 25
    assert text(view, status) == "25 securities match."

    last = security!(%{name: "Brightwater Water Works 36"})
    search(view, "Brightwater Utilities SE", "Brightwater")
    assert length(ids(view, cards)) == 25
    refute "#{last.id}" in ids(view, cards)
    assert text(view, status) == @cut
  end

  # --- the file ----------------------------------------------------------------

  defp purchase(security, date) do
    %{
      "type" => "PURCHASE",
      "account" => "Test-Cash",
      "portfolio" => "Test-Depot",
      "date" => date,
      "time" => "10:00",
      "currency" => "EUR",
      "amount" => Jason.Fragment.new("100.00"),
      "shares" => Jason.Fragment.new("10"),
      "security" => security
    }
  end

  defp upload(view, rows) do
    body = Jason.encode!(%{"version" => 1, "transactions" => rows})

    view
    |> file_input("#pp-import-form", :pp_file, [
      %{
        name: "synthetic.json",
        content: body,
        type: "application/json",
        last_modified: 1_700_000_000_000
      }
    ])
    |> render_upload("synthetic.json")

    render_async(view)
  end

  # --- the page ----------------------------------------------------------------

  # The resolution key of the file's security named `name`.
  defp key(name) do
    {:ok, preview} =
      Imports.parse_portfolio_performance(
        Jason.encode!(%{
          "version" => 1,
          "transactions" => [
            purchase(
              Enum.find([@sorrel, @holding, @brightwater], &(&1["name"] == name)),
              "2026-01-15"
            )
          ]
        }),
        filename: "key.json"
      )

    %{resolutions: [res]} = Imports.resolve_securities(preview)
    res.key
  end

  defp row(_view, name), do: "#import-security-mapping [data-security-row='#{key(name)}']"

  # The search field belongs to the picker's own form (its `form`
  # attribute), so typing in it searches and never submits the import.
  defp search(view, name, query) do
    view
    |> element("form#remap-search-#{key(name)}")
    |> render_change(%{"remap" => %{key(name) => %{"q" => query}}})
  end

  defp choose(view, name, choice) do
    view
    |> element("form#pp-import-apply")
    |> render_change(%{"security" => %{key(name) => %{"choice" => choice}}})
  end

  # For each element `selector` finds, whether it takes the focus as it
  # mounts (`phx-mounted` holding a focus command); elements without one
  # are left out.
  defp focus_on_mount(view, selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.flat_map(&Floki.attribute(&1, "phx-mounted"))
    |> Enum.map(fn ops -> Enum.any?(Jason.decode!(ops), &match?(["focus", _], &1)) end)
  end

  # Whether the plain creations' <details> carries the shell's hook that
  # restores the `open` the browser set on it after each patch.
  defp keeps_open?(view) do
    has_element?(
      view,
      "#import-security-mapping details#import-plain-creates[data-role='plain-creates'][phx-hook='DisclosureState']"
    )
  end

  defp ids(view, selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.flat_map(&Floki.attribute(&1, "data-id"))
  end

  defp text(view, selector) do
    view
    |> element(selector)
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text(sep: " ")
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  defp texts(view, selector) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find(selector)
    |> Enum.map(&(&1 |> Floki.text() |> String.replace(~r/\s+/u, " ") |> String.trim()))
  end

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{currency_code: "EUR", asset_class: "equity"}, attrs)
      )

    security
  end
end
