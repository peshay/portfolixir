defmodule PortfolixirWeb.DashboardNewMSizesTest do
  # The four new M's (ADR-0062's amendment of 2026-12-03, points 1 and 6;
  # the content table of board `ux-design-2026-12-03-sprint33-i63` 02,
  # column M). Sprint 34 C1 let „Datenqualität“, „Fällig“, „Abseits des
  # Ziels“ and „Tops und Flops“ take M; C3 draws each kind's own M from the
  # read the kind already makes (ADR-0062, Ladder): one markup at every
  # width, its parts in their slots (`data-slot`), no compact form beside
  # it. One test per kind on the review seed
  # (priv/demo/finding_surfaces_seed.exs). What the browser makes of it
  # (the M fits its 6 x 2 tile, nothing cut) is measured by
  # test/browser/dashboard_lines_test.exs and widget_anatomy_test.exs.
  # Synthetic data only.
  #
  # async: false, group: :dashboards -- the review seed and the stored
  # dashboards share the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Dashboards
  alias Portfolixir.Knowledge.Events
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.ReviewSeedBoard

  @kinds ~w(data_quality due off_target movers)

  setup %{conn: conn} do
    ReviewSeedBoard.load_seed!()
    month_event_due_on_every_day!()

    layout =
      @kinds
      |> Enum.with_index()
      |> Enum.map(fn {kind, i} ->
        %{"kind" => kind, "size" => "M", "col" => 1 + rem(i, 2) * 6, "row" => 1 + div(i, 2) * 2}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Mittel", "layout" => layout})

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    ReviewSeedBoard.render_board(view)
    %{doc: view |> render() |> Floki.parse_document!()}
  end

  # The seed dates one event to a month, 45 days ahead. The calendar read
  # counts a month's event as due while its month reaches into the next 30
  # days (`Events.upcoming/1`), which it does on about every second day of a
  # year: the catalogue then holds four due dates, and on the other days
  # three. „Fällig“ at M lists the next date and three after it, so its test
  # passed on 2026-12-17 and failed on 2026-12-18 with nothing changed. This
  # file moves that event to the last day of the read's 30, whose month
  # reaches in on every day; it stays the last of the four, as on the days
  # the seed's own date made it due.
  defp month_event_due_on_every_day! do
    watch = Enum.find(Catalog.list_securities(), &(&1.name == "Helios Solar Systems SE"))
    [event] = Enum.filter(Events.list_for_security(watch.id), &(&1.timing == :month))

    {:ok, _event} =
      Events.update_event(Actor.owner_ui(), event, %{
        date: Date.add(Portfolixir.Clock.today(), 30)
      })

    :ok
  end

  # The M of `kind`: its slots' text (nil where it draws none), its
  # footer's links and any compact form.
  defp m(doc, kind) do
    [section] = Floki.find(doc, "section[data-widget-kind='#{kind}'][data-size='M']")

    slot = fn name ->
      case Floki.find(section, "[data-slot='#{name}']") do
        [] -> nil
        nodes -> text(nodes)
      end
    end

    %{
      section: section,
      class: hd(Floki.attribute(section, "class")),
      title: text(Floki.find(section, ".widget__head h2")),
      figure: slot.("figure"),
      line: slot.("line"),
      foot: Floki.find(section, "[data-slot='footer']"),
      links: Floki.find(section, "[data-slot='footer'] a"),
      compact: Floki.find(section, "[data-form='compact']")
    }
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/u, " ") |> String.trim()

  # What every new M holds to: its section at M with its title, one
  # markup (no compact form beside it).
  defp assert_m(m, kind, title) do
    assert m.class =~ "widget--m", kind
    assert m.title =~ title, kind
    assert m.compact == [], "#{kind}: an M draws one form"
  end

  # User story (the amendment of 2026-12-03, point 1; table row
  # „Datenqualität“, M; #1358's „Hidden finding“):
  # As the operator who reads „Datenqualität“ at M,
  # I want the count, the counts by severity, the three most severe
  # findings as counted lines and „Prüfen“ to the list,
  # so that the tile says what to look at first and each line opens it.
  #
  # Acceptance criteria:
  # - The figure is the count of open points (the seed's five); the line
  #   the counts by severity, the most severe first: „2 Probleme · 1
  #   Achtung · 2 Hinweise“.
  # - The body lists the three most severe, each its counted short line
  #   linked to the list it opens, its severity's word before it for a
  #   screen reader: the bonds on two price scales, the quote series
  #   against its bookings, the stale quotes; no note among them.
  # - The footer's one link „Wertpapiere prüfen →“ opens the held
  #   securities' list.
  test "„Datenqualität“ at M: the count, the severities, the three most severe and „Prüfen“",
       %{doc: doc} do
    m = m(doc, "data_quality")
    assert_m(m, "data_quality", "Datenqualität")
    assert m.figure == "5 offene Punkte"
    assert m.line == "2 Probleme · 1 Achtung · 2 Hinweise"

    rows = Floki.find(m.section, "[data-slot='body'][data-role='data-quality-top'] a")

    assert Enum.flat_map(rows, &Floki.attribute(&1, "data-role")) ==
             ~w(dq-two-scales dq-implausible-quote dq-quotes)

    # The severity's word stands before each line for a screen reader.
    assert Enum.map(rows, &text(Floki.find(&1, ".visually-hidden"))) ==
             ["Problem:", "Problem:", "Achtung:"]

    assert Enum.map(rows, &text(Floki.filter_out(&1, ".visually-hidden"))) == [
             "3 Anleihen auf zwei Preisskalen",
             "1 Kursreihe gegen ihre Buchungen",
             "19 Kurse älter als 7 Tage"
           ]

    assert Enum.flat_map(rows, &Floki.attribute(&1, "href")) == [
             "/securities?dq=two_scales&holding=held",
             "/securities?dq=implausible_quote&holding=held",
             "/securities?dq=stale_quote&holding=held"
           ]

    assert [link] = m.links
    assert text(link) == "Wertpapiere prüfen →"
    assert Floki.attribute(link, "href") == ["/securities?holding=held"]
  end

  # User story (table row „Fällig“, M):
  # As the operator who reads „Fällig“ at M,
  # I want the next date, its security and its kind of event, and the
  # next three dates after it, each with its security,
  # so that the tile names what comes up without a list screen.
  #
  # Acceptance criteria:
  # - The figure is the next date of the catalogue's calendar read
  #   (`Events.upcoming/1` over 30 days); the line its security, „ohne
  #   Bestand“ where none is held, and its kind of event.
  # - The body lists the three dates after it, each with its security's
  #   name in a name slot, linked to the security's events.
  # - The footer has no link (no screen lists the dates): it says how many
  #   more are due, or, with none, the short basis.
  test "„Fällig“ at M: the next date with its security and kind, and the next three",
       %{doc: doc} do
    m = m(doc, "due")
    assert_m(m, "due", "Fällig")

    names = Map.new(Catalog.list_securities(), &{&1.id, &1.name})
    [next | rest] = Events.upcoming(days: 30, limit: 8)

    assert m.figure == Format.date(next.date)
    assert m.line =~ names[next.security_id]
    assert m.line =~ "Ende der Haltefrist"
    assert m.line =~ "ohne Bestand"

    rows = Floki.find(m.section, "[data-slot='body'] [data-role='upcoming-event']")
    assert length(rows) == 3

    for {row, event} <- Enum.zip(rows, Enum.take(rest, 3)) do
      assert text(Floki.find(row, ".num")) == Format.date(event.date)
      assert text(Floki.find(row, "[data-name-slot]")) == names[event.security_id]
      assert Floki.attribute(row, "href") == ["/securities/#{event.security_id}?tab=events"]
    end

    assert m.links == []
    assert text(m.foot) =~ "Ganzer Katalog · nächste 30 Tage"
  end

  # User story (table row „Abseits des Ziels“, M):
  # As the operator who reads „Abseits des Ziels“ at M,
  # I want how many categories are off target, the threshold and the plan,
  # and the three largest drifts in percentage points,
  # so that the tile names the worst without the full table.
  #
  # Acceptance criteria:
  # - The figure is the count of categories off target (the seed's five);
  #   the line the threshold and the plan: „außerhalb ±5 pp · Plan
  #   „Plan““.
  # - The body lists the drift report's first three, worst first, each its
  #   name in a name slot and its drift signed in pp: Growth −29,9 pp,
  #   Global Core −18,8 pp, Platforms −11,1 pp.
  # - The footer names the view and, since Sprint 41 F4, links nowhere
  #   else (its „In Vermögen →“ went; „Vergrößern“ shows more in place).
  test "„Abseits des Ziels“ at M: the count, the threshold and plan, the three largest drifts",
       %{doc: doc} do
    m = m(doc, "off_target")
    assert_m(m, "off_target", "Abseits des Ziels")
    assert m.figure == "5 Kategorien"
    assert m.line == "außerhalb ±5 pp · Plan „Plan“"

    rows = Floki.find(m.section, "[data-slot='body'] [data-role='drift-alert']")

    assert Enum.map(rows, &text(Floki.find(&1, "[data-name-slot]"))) ==
             ["Growth", "Global Core", "Platforms"]

    assert Enum.map(rows, &text(Floki.find(&1, ".num"))) ==
             ["−29,9 pp", "−18,8 pp", "−11,1 pp"]

    assert m.links == []
    assert text(m.foot) =~ "Ansicht Alles"
  end

  # User story (table row „Tops und Flops“, M):
  # As the operator who reads „Tops und Flops“ at M,
  # I want the three highest and the three lowest price returns with their
  # bars, from the figure's line down,
  # so that the tile shows who moved without the switch the L carries.
  #
  # Acceptance criteria:
  # - No figure and no switch; the body, from the figure's line, holds
  #   „Höchste“ and „Niedrigste“, three rows each, every row its name in a
  #   name slot, its price return and its bar: Allianz +31,4%, Apple
  #   +25,3%, NVIDIA +19,9%; iShares -0,6%, Vanguard +0,3%, Bitcoin
  #   +12,3% (the movers read over the dashboard's 1J).
  # - No contribution is listed; since Sprint 41 F4 the footer links
  #   nowhere else (its „In Vermögen →“ went).
  test "„Tops und Flops“ at M: the three highest and the three lowest price returns with bars",
       %{doc: doc} do
    m = m(doc, "movers")
    assert_m(m, "movers", "Tops und Flops")
    assert m.figure == nil
    assert Floki.find(m.section, "[data-role='movers-switch']") == []
    assert Floki.find(m.section, "[data-role='movers-contribution']") == []

    halves =
      for half <- ~w(highest lowest) do
        rows =
          Floki.find(
            m.section,
            "[data-role='movers-m'] [data-half='#{half}'] [data-role='movers-row']"
          )

        assert length(Floki.find(rows, "[data-anatomy='bar']")) == 3, half

        Enum.map(rows, fn row ->
          {text(Floki.find(row, "[data-name-slot]")),
           text(Floki.find(row, "[data-role='movers-figure']"))}
        end)
      end

    assert halves == [
             [
               {"Allianz SE vinkulierte Namens-Aktien o.N.", "+31,4%"},
               {"Apple Inc. Registered Shares o.N.", "+25,3%"},
               {"NVIDIA Corporation Registered Shares DL-,001", "+19,9%"}
             ],
             [
               {"iShares Core MSCI World UCITS ETF USD (Acc)", "-0,6%"},
               {"Vanguard FTSE All-World UCITS ETF USD Acc", "+0,3%"},
               {"Bitcoin", "+12,3%"}
             ]
           ]

    assert m.links == []
  end
end
