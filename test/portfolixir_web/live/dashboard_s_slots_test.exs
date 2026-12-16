defmodule PortfolixirWeb.DashboardSSlotsTest do
  # S at every width (ADR-0062's amendment of 2026-12-03, point 1; the
  # content table of board `ux-design-2026-12-03-sprint33-i63` 02, column
  # S; Sprint 34 C2): every kind with an S draws the same S at the desk and
  # on the narrower grid — the figure, its line, the miniature course or
  # one companion, and one link — in one markup, each part in its slot
  # (`data-slot`), and no list. One test per kind on the review seed
  # (priv/demo/finding_surfaces_seed.exs). What the browser makes of it
  # (the same short form at 1200 and at 760 px) is measured by
  # test/browser/dashboard_lines_test.exs. Synthetic data only.
  #
  # async: false, group: :dashboards -- the review seed and the stored
  # dashboards share the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias PortfolixirWeb.ReviewSeedBoard

  @kinds ~w(total_value data_quality due off_target performance movers snapshots
            concentration wealth_key_figures cash_accounts)

  setup %{conn: conn} do
    ReviewSeedBoard.load_seed!()

    # The ten S, four to a row.
    layout =
      @kinds
      |> Enum.with_index()
      |> Enum.map(fn {kind, i} ->
        %{"kind" => kind, "size" => "S", "col" => 1 + rem(i, 4) * 3, "row" => 1 + div(i, 4) * 2}
      end)

    {:ok, dashboard} =
      Dashboards.create_dashboard(Actor.owner_ui(), %{"name" => "Klein", "layout" => layout})

    {:ok, view, _html} = live(conn, "/dashboards/#{dashboard.id}?locale=de")
    ReviewSeedBoard.render_board(view)
    %{doc: view |> render() |> Floki.parse_document!()}
  end

  # The S of `kind`: its slots' text (nil where it draws none), its
  # footer's links, and the lists and unfolding parts its body draws.
  defp s(doc, kind) do
    [section] = Floki.find(doc, "section[data-widget-kind='#{kind}'][data-size='S']")
    body = section |> Floki.filter_out(".widget__head") |> Floki.filter_out(".widget__foot")

    slot = fn name ->
      case Floki.find(section, "[data-slot='#{name}']") do
        [] -> nil
        nodes -> text(nodes)
      end
    end

    %{
      section: section,
      title: text(Floki.find(section, ".widget__head h2")),
      figure: slot.("figure"),
      line: slot.("line"),
      companions: Floki.find(section, "[data-slot='companions']"),
      links: Floki.find(section, "[data-slot='footer'] a"),
      lists: Floki.find(body, "ul, ol, .widget-row, .attention-list"),
      unfolds: Floki.find(body, "details"),
      compact: Floki.find(section, "[data-form='compact']")
    }
  end

  defp text(nodes),
    do: nodes |> Floki.text(sep: " ") |> String.replace(~r/\s+/u, " ") |> String.trim()

  # What every S holds to: one markup (no compact form beside it), no
  # list, a figure and its line, at most one link in its footer (since
  # Sprint 41 F4 only a form's or a worklist's), and its full size
  # offered (F2: „Vergrößern“, in its ⋯ where its head has no room).
  defp assert_short(s, kind) do
    assert s.compact == [], "#{kind}: an S draws one form"
    assert s.lists == [], "#{kind}: an S draws no list: #{inspect(Floki.raw_html(s.lists))}"
    assert s.figure not in [nil, ""], "#{kind}: no figure"
    assert s.line not in [nil, ""], "#{kind}: no line"
    assert length(s.links) <= 1, "#{kind}: #{length(s.links)} links in the footer"
    assert Floki.find(s.section, "[data-role='menu-full']") != [], "#{kind}: no full size"
  end

  defp spark?(s), do: Floki.find(s.companions, "svg") != []

  # User story (the amendment of 2026-12-03, point 1; table row
  # „Gesamtwert“):
  # As the operator who reads „Gesamtwert“ at S,
  # I want the total and its currency, the period's TTWROR under it, the
  # value's course in miniature, at every width,
  # so that the S says the same at the desk and on the unfolded phone.
  #
  # Acceptance criteria:
  # - The figure is the total with its currency; the line the period's
  #   TTWROR; the companion the sparkline; no foot link since Sprint 41 F4
  #   (its „In Vermögen →“ went: the full size shows more in place).
  # - One markup, no list.
  test "„Gesamtwert“ at S: the total, the TTWROR, the course and Wealth", %{doc: doc} do
    s = s(doc, "total_value")
    assert_short(s, "total_value")
    assert s.figure =~ ~r/\d+,\d\d EUR/
    assert s.line =~ "TTWROR"
    assert spark?(s)
    assert s.links == []
  end

  # User story (table row „Datenqualität“):
  # As the operator who reads „Datenqualität“ at S,
  # I want the count of findings and the most severe one, short,
  # so that an S says whether to look, and its link where.
  #
  # Acceptance criteria:
  # - The figure is the count of open points; the line the most severe
  #   finding's short line, linked to its list; the footer's one link
  #   the securities' check.
  # - One markup, no list.
  test "„Datenqualität“ at S: the count and the most severe finding", %{doc: doc} do
    s = s(doc, "data_quality")
    assert_short(s, "data_quality")
    assert s.figure =~ ~r/\A\d+ offene?r? Punkte?\z/
    assert Floki.find(s.section, "[data-slot='line'] a") != []
    assert text(s.links) =~ "prüfen"
  end

  # User story (Sprint 34 closing act, design critic, finding 9):
  # As the operator reading the first row's counts,
  # I want „Datenqualität“'s count and its unit as close as „Abseits des
  # Ziels“' are,
  # so that the two figures beside each other read alike.
  #
  # Acceptance criteria:
  # - In both, the figure's value holds the count and then its unit, with
  #   no text between them (until the closing act „Datenqualität“ drew a
  #   space at the figure's size before the unit's own 4 px margin, about
  #   11 px, and at 760 px in DejaVu Sans the wrapped unit began with it).
  test "„Datenqualität“ and „Abseits des Ziels“ set their unit right after the count",
       %{doc: doc} do
    for kind <- ~w(data_quality off_target) do
      [value] =
        Floki.find(s(doc, kind).section, "[data-slot='figure'] .widget-figure__value")

      [count, {"small", _attrs, _unit}] = Floki.children(value)
      assert count =~ ~r/\A\d+\z/, "#{kind}: #{inspect(count)} before its unit"
    end
  end

  # User story (table row „Fällig“):
  # As the operator who reads „Fällig“ at S,
  # I want the next date and its security, and how many more,
  # so that an S names the next thing due without a list.
  #
  # Acceptance criteria:
  # - The figure is the next date; the line its security; the footer says
  #   how many more there are (no link: no screen lists the dates) or,
  #   with none, the basis; no unfolding list.
  test "„Fällig“ at S: the next date, its security and how many more", %{doc: doc} do
    s = s(doc, "due")
    assert s.compact == []
    assert s.lists == [], inspect(Floki.raw_html(s.lists))
    assert s.unfolds == []
    assert s.figure =~ ~r/\A\d\d\.\d\d\.\d{4}\z/
    assert s.line not in [nil, ""]
    foot = text(Floki.find(s.section, "[data-slot='footer']"))
    assert foot =~ ~r/\+\d+ weitere|Ganzer Katalog/
  end

  # User story (table row „Abseits des Ziels“):
  # As the operator who reads „Abseits des Ziels“ at S,
  # I want the count of categories off target and the threshold,
  # so that an S says how many need me, and its link where.
  #
  # Acceptance criteria:
  # - The figure is the count of categories; the line the threshold; the
  #   footer no link since Sprint 41 F4 (its „In Vermögen →“ went); no
  #   list, drawn or hidden.
  test "„Abseits des Ziels“ at S: the count and the threshold", %{doc: doc} do
    s = s(doc, "off_target")
    assert_short(s, "off_target")
    assert s.figure =~ ~r/\A\d+ Kategorien?\z/
    assert s.line =~ "außerhalb ±5 pp"
    assert s.links == []
  end

  # User story (table row „Wertentwicklung“):
  # As the operator who reads „Wertentwicklung“ at S,
  # I want the period's TTWROR, its basis and the course in miniature,
  # so that an S says the return the same way at every width.
  #
  # Acceptance criteria:
  # - The figure is the period's TTWROR; the line its basis; the
  #   companion the sparkline; no foot link since Sprint 41 F4 (its
  #   „Ganze Ansicht →“ went).
  test "„Wertentwicklung“ at S: the TTWROR, its basis and the course", %{doc: doc} do
    s = s(doc, "performance")
    assert_short(s, "performance")
    assert s.figure =~ ~r/%\z/
    assert s.line =~ "TTWROR"
    assert spark?(s)
    assert s.links == []
  end

  # User story (table row „Tops und Flops“):
  # As the operator who reads „Tops und Flops“ at S,
  # I want the highest price return with its name and the lowest as one
  # row, not a list of four,
  # so that an S names the extremes and leaves the list to M.
  #
  # Acceptance criteria:
  # - The figure is the highest price return; the line its name; the
  #   companion the lowest, one row of name and figure; no foot link since
  #   Sprint 41 F4.
  test "„Tops und Flops“ at S: the highest, its name and the lowest", %{doc: doc} do
    s = s(doc, "movers")
    assert_short(s, "movers")
    assert s.figure =~ ~r/%\z/
    assert text(s.companions) =~ ~r/%/
    assert s.links == []
  end

  # User story (table row „Snapshots“):
  # As the operator who reads „Snapshots“ at S,
  # I want the real TTWROR since the latest snapshot, its date and how
  # many, and the course in miniature,
  # so that an S says what the snapshot shows since.
  #
  # Acceptance criteria:
  # - The figure is the real TTWROR since the latest snapshot; the line its
  #   date and how many; the companion the sparkline; the footer's one link
  #   the comparison.
  test "„Snapshots“ at S: the return since, the date and the course", %{doc: doc} do
    s = s(doc, "snapshots")
    assert_short(s, "snapshots")
    assert s.figure =~ ~r/%\z/
    assert s.line =~ ~r/\d\d\.\d\d\.\d{4}/
    assert spark?(s)
    assert text(s.links) =~ "Vergleichen"
  end

  # User story (table row „Klumpenrisiko“):
  # As the operator who reads „Klumpenrisiko“ at S,
  # I want the HHI, its band and the band's track,
  # so that an S places the index on its scale at every width.
  #
  # Acceptance criteria:
  # - The figure is the HHI; the line its band; the companion the track;
  #   no foot link since Sprint 41 F4 (its „Ganze Ansicht →“ went).
  test "„Klumpenrisiko“ at S: the HHI, its band and the track", %{doc: doc} do
    s = s(doc, "concentration")
    assert_short(s, "concentration")
    assert s.figure =~ ~r/\A[\d.]+\z/
    assert Floki.find(s.companions, ".risk-hhi__track") != []
    assert s.links == []
  end

  # User story (table row „Kennzahlen“):
  # As the operator who reads „Kennzahlen“ at S,
  # I want the total incl. cash and its split into securities and cash,
  # so that an S says the total and what it is made of.
  #
  # Acceptance criteria:
  # - The figure is the total incl. cash; the line its split into the
  #   securities and the cash; no foot link since Sprint 41 F4.
  test "„Kennzahlen“ at S: the total and its split", %{doc: doc} do
    s = s(doc, "wealth_key_figures")
    assert_short(s, "wealth_key_figures")
    assert s.figure =~ ~r/\d+,\d\d EUR/
    assert s.line =~ "Wertpapiere"
    assert s.line =~ "Cash"
    assert s.links == []
  end

  # User story (table row „Verrechnungskonten“):
  # As the operator who reads „Verrechnungskonten“ at S,
  # I want the view's cash, how many accounts and the cash quote,
  # so that an S says the cash at every width.
  #
  # Acceptance criteria:
  # - The head says „Cash“; the figure is the view's cash; the line how
  #   many accounts and the cash quote; no foot link since Sprint 41 F4.
  test "„Verrechnungskonten“ at S: the cash, the accounts and the quote", %{doc: doc} do
    s = s(doc, "cash_accounts")
    assert_short(s, "cash_accounts")
    assert s.title == "Cash"
    assert s.figure =~ ~r/\d+,\d\d EUR/
    assert s.line =~ ~r/Kont(o|en)/
    assert s.line =~ "Cashquote"
    assert s.links == []
  end
end
