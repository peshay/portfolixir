defmodule PortfolixirWeb.DashboardDataQualityTest do
  # „Datenqualität“ on a dashboard: what it draws at S and at L, and that
  # each count is the length of the list its link opens. How a finding is
  # worded is dashboard_live_components_test.exs; which securities a set holds
  # test/portfolixir/catalog/data_quality_test.exs; the M
  # dashboard_anatomy_kinds_test.exs.
  #
  # group: :dashboards -- every test stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [has_element?: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, day: 1, put_quote!: 3, sell!: 3]

  import Portfolixir.StoredRows, only: [overwrite!: 2]
  import PortfolixirWeb.ConnCase, only: [api_conn: 0, api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2, texts: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Repo

  @large "#dashboard-data-quality"
  @small "#dashboard-data-quality-2"

  # The widget at L and at S, alone on the dashboard `/` opens.
  setup do
    dashboard!("Overview", stacked([{"data_quality", "L"}, {"data_quality", "S"}]))
    :ok
  end

  # A security bought at `price` and last quoted at `close`, `days` ago.
  defp held!(world, attrs, price, {days, close}) do
    security = create_security!([ticker: nil] ++ attrs)
    buy!(world, security, quantity: "10", price: price, date: day(-200))
    put_quote!(security, day(-days), close)
    security
  end

  # Bought like `held!/4` and sold out since.
  defp sold!(world, attrs, price, quote) do
    security = held!(world, attrs, price, quote)
    sell!(world, security, quantity: "10", price: price, date: day(-100))
    security
  end

  defp with_logo!(security) do
    {:ok, _} = Catalog.put_logo_attributes(security, %{"logo_path" => "logos/any.png"})
    security
  end

  # What a sync keeps of the currency the provider states.
  defp provider_states!(security, currency) do
    {:ok, _} =
      Catalog.put_provider_currency(
        Actor.system_job("quote_sync"),
        security,
        currency,
        DateTime.utc_now()
      )
  end

  defp update!(security, attrs) do
    {:ok, security} = Catalog.update_security(Actor.owner_ui(), security, attrs)
    security
  end

  # The findings as L draws them: each its severity (for a screen reader), its
  # sentence and the catalogue's count.
  defp findings(view),
    do: texts(view, "#{@large} #dashboard-dq-line > li > .widget-findings__text", sep: "")

  # The securities a page's list holds, and those the API answers, by name.
  defp listed(conn, href) do
    names = names()

    for row <- conn |> open(href) |> document() |> Floki.attribute("tr.security-row", "id") do
      "security-row-" <> id = row
      names[String.to_integer(id)]
    end
    |> Enum.sort()
  end

  defp answered(query),
    do: ("/api/v1/securities?" <> query) |> api_data() |> Enum.map(& &1["name"]) |> Enum.sort()

  defp names, do: Map.new(Catalog.list_securities(), &{&1.id, &1.name})

  # A finding's link opens the `held` securities it counts. The catalogue's
  # count beside it opens the `catalogue`'s, and is not there where the two are
  # one. The API answers the same for `set`, where the finding is one.
  defp assert_lists(conn, view, {role, set, held, catalogue}) do
    counted = attribute(view, "#{@large} a[data-role='#{role}']", "href")
    assert counted =~ "holding=held"
    assert {role, listed(conn, counted)} == {role, held}

    wider = view |> document() |> Floki.attribute("[data-catalog-of='#{role}'] a", "href")
    refute Enum.any?(wider, &(&1 =~ "holding=")), role

    assert {role, Enum.map(wider, &listed(conn, &1))} ==
             {role, if(held == catalogue, do: [], else: [catalogue])}

    if set do
      assert {role, answered("data_quality=#{set}&holding_status=held")} == {role, held}
      assert {role, answered("data_quality=#{set}")} == {role, catalogue}
    end
  end

  # User story (issue 1417, board 04 ②; #705; #1068, D-15):
  # As the operator who sold securities long ago and never retired them,
  # I want each finding to count my held securities first and the
  # catalogue's beside it where that is another number, each with the list
  # it counted,
  # so that the findings clear when what I hold is in order, and the
  # catalogue stays one link away.
  #
  # Acceptance criteria:
  # - At L each finding is one line in the page's language, the catalogue's
  #   count in parentheses after it.
  # - The held count opens Securities with the Held chip, the catalogue's
  #   without it; each list holds what its count says and what the API answers
  #   for the same set.
  # - At S the figure counts the findings, and the line is the most severe
  #   one's: the stale quote before the two notes, its link the list's.
  test "each finding counts the held first, and each count opens its list", %{conn: conn} do
    world = base_world()
    held!(world, [name: "Halde Kupfer", asset_class: nil], "20", {30, "21"})
    sold!(world, [name: "Verkauft Textil", asset_class: nil], "40", {30, "43"})
    create_security!(name: "Nie Gehalten", ticker: nil)

    view = open(conn, "/")

    assert findings(view) == [
             "Attention: one held security without a quote in 7 days (3 in the catalog)",
             "Note: one without an asset class (2 in the catalog)",
             "Note: one without a logo (3 in the catalog)"
           ]

    assert conn |> german() |> open("/") |> findings() == [
             "Achtung: ein gehaltenes Wertpapier ohne Kurs seit 7 Tagen (im Katalog 3)",
             "Hinweis: 1 ohne Anlageklasse (im Katalog 2)",
             "Hinweis: 1 ohne Logo (im Katalog 3)"
           ]

    all = ["Halde Kupfer", "Nie Gehalten", "Verkauft Textil"]

    for finding <- [
          {"dq-quotes", "stale_quote", ["Halde Kupfer"], all},
          {"dq-class", nil, ["Halde Kupfer"], all -- ["Nie Gehalten"]},
          {"dq-logo", "missing_logo", ["Halde Kupfer"], all}
        ],
        do: assert_lists(conn, view, finding)

    assert text(view, "#{@small} [data-slot='figure']") == "3 open points"
    first = "#{@small} [data-slot='line'] a.is-attention"
    assert text(view, first) == "1 quote older than 7 days"
    assert attribute(view, first, "href") == "/securities?dq=stale_quote&holding=held"
  end

  # User story (#1068, D-15, board 01 pin 5; #1121; #1101, L2 A; #1415; Sprint
  # 32 L2):
  # As the operator whose total a bond on two scales, a series that contradicts
  # its own bookings or one in the wrong currency makes wrong,
  # I want what makes it wrong named as a problem, with what it does to the
  # total, before what only wants attention,
  # so that the alarm stands where the figure it concerns is read.
  #
  # Acceptance criteria:
  # - Each of the three is one finding at problem severity, its effect after
  #   its link, in one order. Its list holds the held securities it counts and
  #   no other: bonds on two scales in either direction, and never again as
  #   quotes against their bookings; a security whose provider states its own
  #   currency in none.
  # - The catalogue's count holds the sold and the never held besides.
  # - The head's severities name the problems before the attention, whatever
  #   the order of the lines; S draws the first problem.
  # - No all-clear, no card: the findings are one list.
  test "a problem says what it does to the total and leads the severities", %{conn: conn} do
    world = base_world()
    forward = held!(world, [name: "Vorwärts Anleihe", asset_class: "bond"], "0.985", {1, "97.25"})
    held!(world, [name: "Rückwärts Anleihe", asset_class: "bond"], "98.40", {1, "0.981"})
    held!(world, [name: "Musterland Anleihe", asset_class: "bond"], "99.10", {1, "98.40"})
    held!(world, [name: "Nordwind Industrie"], "12", {30, "12.50"})

    # A quote of the booking's day, a tenth and a quarter of the price paid; a
    # bond on two scales has one too.
    for {security, close} <- [
          {held!(world, [name: "Arbolia Pumpen"], "48.20", {1, "4.90"}), "4.87"},
          {held!(world, [name: "Wrenfield Gardens"], "61.40", {1, "6.20"}), "6.14"},
          {sold!(world, [name: "Linden Optik"], "400", {1, "105"}), "100"},
          {forward, "97.25"}
        ],
        do: put_quote!(security, day(-200), close)

    for {security, currency} <- [
          {held!(world, [name: "Lerchenfeld Optik"], "20", {1, "21"}), "USD"},
          {held!(world, [name: "Eigene Währung"], "20", {1, "21"}), "EUR"},
          {create_security!(name: "Hafen Fracht", ticker: nil), "USD"}
        ],
        do: provider_states!(security, currency)

    view = open(conn, "/")

    assert findings(view) == [
             "Attention: one held security without a quote in 7 days (2 in the catalog)",
             "Note: 8 without a logo (10 in the catalog)",
             "Problem: 2 held bonds priced on two scales",
             "Problem: 2 held securities whose quotes do not match their bookings " <>
               "(3 in the catalog)",
             "Problem: one held security whose provider reports another currency than its own " <>
               "(2 in the catalog)"
           ]

    assert texts(view, "#{@large} li.is-problem > [data-effect-of]", sep: "") == [
             "— each counts a hundredfold too high or too low in the total above",
             "— so their value in the total above, or their cost, is wrong",
             "— its quotes may be stored in the wrong currency, so its value in the total " <>
               "above is wrong"
           ]

    bonds = ["Rückwärts Anleihe", "Vorwärts Anleihe"]
    against = ["Arbolia Pumpen", "Wrenfield Gardens"]

    for finding <- [
          {"dq-two-scales", "two_scales", bonds, bonds},
          {"dq-implausible-quote", "implausible_quote", against,
           ["Arbolia Pumpen", "Linden Optik", "Wrenfield Gardens"]},
          {"dq-currency-mismatch", "currency_mismatch", ["Lerchenfeld Optik"],
           ["Hafen Fracht", "Lerchenfeld Optik"]}
        ],
        do: assert_lists(conn, view, finding)

    assert text(view, "#{@large} [data-role='data-quality-severity']") ==
             "3 problems · 1 attention"

    refute has_element?(view, "#{@large} a [data-effect-of]")
    refute has_element?(view, "#{@large} [data-role='data-quality-empty'], #{@large} .stat")

    assert text(view, "#{@small} [data-slot='figure']") == "5 open points"
    first = "#{@small} [data-slot='line'] a.is-problem"
    assert text(view, first) == "2 bonds on two price scales"

    assert attribute(view, first, "href") ==
             attribute(view, "#{@large} a[data-role='dq-two-scales']", "href")
  end

  # User story (#1068; #1101; #1415; #717):
  # As the operator whom a finding brought to its list,
  # I want the list to say which set it shows,
  # so that I know what is left out and can take the filter off.
  #
  # Acceptance criteria:
  # - A set with a chip of its own in the row above the list presses that
  #   chip; any other stands as a chip to remove, and has none in the row.
  # - The chip of a differing currency stands beside the missing rate's.
  test "a finding's list names its set, in both languages", %{conn: conn} do
    create_security!(name: "Halde Kupfer")

    for {set, stands, german, english} <- [
          {"two_scales", :to_remove, "Auf zwei Skalen bepreist", "Priced on two scales"},
          {"implausible_quote", :to_remove, "Kurs passt nicht zu Buchungen",
           "Quote does not match bookings"},
          {"asset_class_outside_set", :to_remove, "Anlageklasse außerhalb der Liste",
           "Asset class outside the set"},
          {"currency_mismatch", :in_the_row, "Währung abweichend", "Currency mismatch"}
        ],
        {conn, name} <- [{german(conn), german}, {conn, english}] do
      list = open(conn, "/securities?dq=" <> set)

      chips = %{
        in_the_row: texts(list, "#securities-filter-chips [aria-pressed='true']", sep: ""),
        to_remove: texts(list, "#filter-chips .chip > span", sep: "")
      }

      assert {set, chips} == {set, Map.put(%{in_the_row: [], to_remove: []}, stands, [name])}
      assert {set, has_element?(list, "#sec-chip-#{set}")} == {set, stands == :in_the_row}
    end

    row = conn |> open("/securities") |> document()
    chips = Floki.attribute(row, "#securities-filter-chips .filter-chip", "id")
    beside = ["sec-chip-missing_fx", "sec-chip-currency_mismatch"]
    assert beside in Enum.chunk_every(chips, 2, 1), inspect(chips)
  end

  # User story (#1494, N-06 of the security review of 2026-11-11):
  # As the operator and as the agent, over a catalogue in which a move once
  # stored a group's key as an asset class,
  # I want those securities found, and nothing changed for me,
  # so that I set each one's class myself.
  #
  # Acceptance criteria:
  # - Held and in the catalogue they are one set, on the widget, in the list
  #   and over the API, whose answer carries the class as stored, what the set
  #   is and how to repair it.
  # - It wants attention: the allocation is wrong by it, no value is. The list
  #   says the same, and that nothing is changed automatically.
  test "a stored class outside the set is a finding, and stays as stored", %{conn: conn} do
    world = base_world()

    turbo =
      world
      |> held!([name: "Kestrel Turbo"], "12.50", {1, "12.50"})
      |> with_logo!()
      |> overwrite!(asset_class: "leverage_products")

    [name: "Ostsee Express", ticker: nil]
    |> create_security!()
    |> overwrite!(asset_class: "investment_products")

    with_logo!(held!(world, [name: "Halde Kupfer"], "40", {1, "40"}))

    view = open(conn, "/")

    assert findings(view) == [
             "Attention: one held security whose stored asset class is none of the classes " <>
               "(2 in the catalog)"
           ]

    assert text(view, "#{@large} li.is-attention > [data-effect-of]") ==
             "— the allocation by asset class files it under no class"

    set = "asset_class_outside_set"
    both = ["Kestrel Turbo", "Ostsee Express"]
    assert_lists(conn, view, {"dq-asset-class-outside-set", set, ["Kestrel Turbo"], both})

    note = "[data-role='securities-dq-asset-class'].data-note--attention .data-note__body"

    assert conn |> german() |> open("/securities?dq=" <> set) |> text(note) ==
             "Gefiltert: Wertpapiere, deren gespeicherte Anlageklasse keine der Klassen ist, " <>
               "etwa der Schlüssel einer Gruppe, den eine Verschiebung vor ihrer Ablehnung " <>
               "speicherte. Die Klasse jedes Wertpapiers selbst setzen: unter „Bearbeiten“ " <>
               "oder per Verschieben im Baum „Anlageklasse“. Nichts wird automatisch geändert."

    answer = api_conn() |> get("/api/v1/securities?data_quality=" <> set) |> json_response(200)

    assert answer["data"] |> Enum.map(& &1["asset_class"]) |> Enum.sort() ==
             ["investment_products", "leverage_products"]

    assert answer["note"] =~ "none of the asset classes"
    assert answer["remedy"] =~ "PATCH /api/v1/securities/:id"
    assert answer["remedy"] =~ "Nothing is changed automatically."

    stored = Repo.reload!(turbo)
    assert {stored.asset_class, stored.updated_at} == {"leverage_products", turbo.updated_at}
  end

  # User story (#1081, D-3; PR #1102):
  # As the operator who retires a security that was sold out or delisted, and
  # keeps an index to compare with,
  # I want both left out where nothing is left to do for them,
  # so that a count holds what still needs work, as its list does.
  #
  # Acceptance criteria:
  # - Of three held securities without a quote, a class and a logo, one a
  #   benchmark: the quotes and the logos leave the benchmark out, the classes
  #   count it. Retired, a security leaves all three.
  # - Each list holds what its count says. Every one of them is held, so no
  #   finding carries a catalogue's count.
  # - The head counts the one attention, and no severity without a finding.
  test "a retired security leaves every finding, a benchmark the quotes and the logos",
       %{conn: conn} do
    world = base_world()

    [_watch, closed, index] =
      for name <- ["Beobachtet Eins", "Geschlossen Zwei", "Index Drei"] do
        security = create_security!(name: name, ticker: nil, asset_class: nil)
        buy!(world, security, quantity: "1", price: "10", date: day(-20))
        security
      end

    update!(index, %{is_benchmark: true})

    said = fn quotes, classes, logos ->
      view = open(conn, "/")
      assert findings(view) == ["Attention: " <> quotes, "Note: " <> classes, "Note: " <> logos]
      assert text(view, "#{@large} [data-role='data-quality-severity']") == "1 attention"

      for role <- ~w(dq-quotes dq-class dq-logo),
          do: listed(conn, attribute(view, "#{@large} a[data-role='#{role}']", "href"))
    end

    assert said.(
             "2 held securities without a quote in 7 days",
             "3 without an asset class",
             "2 without a logo"
           ) == [
             ["Beobachtet Eins", "Geschlossen Zwei"],
             ["Beobachtet Eins", "Geschlossen Zwei", "Index Drei"],
             ["Beobachtet Eins", "Geschlossen Zwei"]
           ]

    update!(closed, %{is_retired: true})

    assert said.(
             "one held security without a quote in 7 days",
             "2 without an asset class",
             "one without a logo"
           ) == [["Beobachtet Eins"], ["Beobachtet Eins", "Index Drei"], ["Beobachtet Eins"]]
  end

  # User story (issue 1417, board 04 ⑤; UX-DR2, no all-clear badge):
  # As the operator whose held securities are all in order,
  # I want the widget quiet while only sold, retired or never-held
  # securities are flagged,
  # so that the hint clears without my retiring anything.
  #
  # Acceptance criteria:
  # - With a note alone, a logo to find, the head names no severity.
  # - Without one, S and L say "No open points." and draw no finding.
  # - The catalogue's sets stay reachable: Securities has their chip and list,
  #   and the API answers the same.
  test "with nothing open among the held it says so, and the catalogue keeps its sets",
       %{conn: conn} do
    world = base_world()
    copper = held!(world, [name: "Halde Kupfer"], "20", {0, "21"})

    world
    |> held!([name: "Halde Alt", asset_class: nil], "5", {30, "6"})
    |> update!(%{is_retired: true})

    sold!(world, [name: "Verkauft Textil", asset_class: nil], "40", {30, "43"})

    view = open(conn, "/")
    assert findings(view) == ["Note: one held security without a logo (2 in the catalog)"]
    refute has_element?(view, "[data-role='data-quality-severity']")

    with_logo!(copper)
    view = open(conn, "/")

    for tile <- [@large, @small] do
      assert text(view, "#{tile} [data-role='data-quality-empty']") == "No open points."
      refute has_element?(view, "#{tile} [data-role^='dq-']"), tile
    end

    refute has_element?(view, "[data-role='data-quality-line']")
    refute has_element?(view, "[data-role='data-quality-severity']")

    assert conn |> open("/securities") |> has_element?("#sec-chip-stale_quote")

    for set <- ~w(stale_quote missing_logo) do
      assert {set, listed(conn, "/securities?dq=#{set}")} == {set, ["Verkauft Textil"]}
      assert {set, answered("data_quality=#{set}")} == {set, ["Verkauft Textil"]}
    end
  end
end
