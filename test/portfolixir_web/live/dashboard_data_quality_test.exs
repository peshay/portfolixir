defmodule PortfolixirWeb.DashboardDataQualityTest do
  # „Datenqualität“ on a dashboard: what it draws at S and at L, and that
  # each count is the length of the list its link opens. How a finding is
  # worded is test/portfolixir_web/dashboard/data_quality_findings_test.exs;
  # which securities a set holds test/portfolixir/catalog/data_quality_test.exs;
  # the M dashboard_anatomy_kinds_test.exs.
  #
  # group: :dashboards -- every test stores a dashboard, and a create takes
  # the count lock (`Portfolixir.LockTable` row 30).
  use PortfolixirWeb.ConnCase, async: true, group: :dashboards

  import Phoenix.LiveViewTest, only: [has_element?: 2]
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 1, put_quote!: 3, sell!: 3]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2, texts: 3]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Clock

  @large "#dashboard-data-quality"
  @small "#dashboard-data-quality-2"

  # The widget at L and at S, alone on the dashboard `/` opens.
  setup do
    dashboard!("Overview", stacked([{"data_quality", "L"}, {"data_quality", "S"}]))
    :ok
  end

  defp days_ago(days), do: Date.add(Clock.today(), -days)

  # A security bought at `price` and last quoted at `close`, `days` ago.
  defp held!(world, attrs, price, {days, close}) do
    security = create_security!([ticker: nil] ++ attrs)
    buy!(world, security, quantity: "10", price: price, date: days_ago(200))
    put_quote!(security, days_ago(days), close)
    security
  end

  # Bought like `held!/4` and sold out since.
  defp sold!(world, attrs, price, quote) do
    security = held!(world, attrs, price, quote)
    sell!(world, security, quantity: "10", price: price, date: days_ago(100))
    security
  end

  defp with_logo!(security) do
    {:ok, _} = Catalog.put_logo_attributes(security, %{"logo_path" => "logos/any.png"})
    security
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

    for {role, set, catalogue} <- [
          {"dq-quotes", "stale_quote", all},
          {"dq-class", nil, all -- ["Nie Gehalten"]},
          {"dq-logo", "missing_logo", all}
        ] do
      held = attribute(view, "#{@large} a[data-role='#{role}']", "href")
      wider = attribute(view, "#{@large} [data-catalog-of='#{role}'] a", "href")
      assert held =~ "holding=held"
      refute wider =~ "holding="
      assert {role, listed(conn, held)} == {role, ["Halde Kupfer"]}
      assert {role, listed(conn, wider)} == {role, catalogue}

      if set do
        assert {role, answered("data_quality=#{set}&holding_status=held")} ==
                 {role, ["Halde Kupfer"]}

        assert {role, answered("data_quality=#{set}")} == {role, catalogue}
      end
    end

    assert text(view, "#{@small} [data-slot='figure']") == "3 open points"
    first = "#{@small} [data-slot='line'] a.is-attention"
    assert text(view, first) == "1 quote older than 7 days"
    assert attribute(view, first, "href") == "/securities?dq=stale_quote&holding=held"
  end

  # User story (#1068, D-15, board 01 pin 5; #1121; Sprint 32 L2):
  # As the operator whose total a bond on two scales inflates or deflates a
  # hundredfold,
  # I want what makes the total wrong named as a problem, with what it does
  # to the total, before what only wants attention,
  # so that the alarm stands where the figure it concerns is read.
  #
  # Acceptance criteria:
  # - Bonds on two scales in either direction are one finding, at problem
  #   severity, its effect on the total after its link; its list holds those
  #   bonds and no bond on one scale, under a chip that names the set.
  # - The head's severities name the problems before the attention, whatever
  #   the order of the lines; S draws the first problem.
  # - No all-clear, no card: the findings are one list.
  test "a problem says what it does to the total and leads the severities", %{conn: conn} do
    world = base_world()
    held!(world, [name: "Vorwärts Anleihe", asset_class: "bond"], "0.985", {1, "97.25"})
    held!(world, [name: "Rückwärts Anleihe", asset_class: "bond"], "98.40", {1, "0.981"})
    held!(world, [name: "Musterland Anleihe", asset_class: "bond"], "99.10", {1, "98.40"})
    held!(world, [name: "Nordwind Industrie"], "12", {30, "12.50"})
    foreign = held!(world, [name: "Lerchenfeld Optik"], "20", {1, "21"})

    {:ok, _} =
      Catalog.put_provider_currency(
        Actor.system_job("quote_sync"),
        foreign,
        "USD",
        DateTime.utc_now()
      )

    view = open(conn, "/")

    assert findings(view) == [
             "Attention: one held security without a quote in 7 days",
             "Note: 5 without a logo",
             "Problem: 2 held bonds priced on two scales",
             "Problem: one held security whose provider reports another currency than its own"
           ]

    assert texts(view, "#{@large} li.is-problem > [data-effect-of]", sep: "") == [
             "— each counts a hundredfold too high or too low in the total above",
             "— its quotes may be stored in the wrong currency, so its value in the total " <>
               "above is wrong"
           ]

    assert text(view, "#{@large} [data-role='data-quality-severity']") ==
             "2 problems · 1 attention"

    refute has_element?(view, "#{@large} a [data-effect-of]")
    refute has_element?(view, "#{@large} [data-role='data-quality-empty'], #{@large} .stat")

    assert text(view, "#{@small} [data-slot='figure']") == "4 open points"
    first = "#{@small} [data-slot='line'] a.is-problem"
    assert text(view, first) == "2 bonds on two price scales"
    bonds = attribute(view, first, "href")
    assert attribute(view, "#{@large} a[data-role='dq-two-scales']", "href") == bonds
    assert listed(conn, bonds) == ["Rückwärts Anleihe", "Vorwärts Anleihe"]

    chips = conn |> german() |> open(bonds) |> texts("#filter-chips .chip", sep: "")
    assert Enum.any?(chips, &(&1 =~ "Auf zwei Skalen bepreist")), inspect(chips)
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
        buy!(world, security, quantity: "1", price: "10", date: days_ago(20))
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
