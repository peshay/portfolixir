defmodule PortfolixirWeb.Dashboard.Widgets.DipsTest do
  # The module of the widget „Dips im Vergleich“, drawn without a page: every
  # figure against GET /api/v1/crashes/comparison, and the words and marks a
  # cell, a head and the foot carry. The switches, the sorting heads and the
  # kept view on a page are test/portfolixir_web/live/dashboard_dips_test.exs;
  # what stands in the tile, the phone's form and the keyboard
  # test/browser/dashboard_dips_test.exs.
  # group: :crash_benchmark -- the modules that choose the crash benchmark
  # never run at the same time (`Portfolixir.LockTable` row 27).
  use PortfolixirWeb.ConnCase, async: true, group: :crash_benchmark

  import Phoenix.LiveViewTest, only: [render_component: 2]

  import Portfolixir.CrashFixtures,
    only: [choose_crash_benchmark!: 1, crash_world!: 0, falls_world!: 0]

  import Portfolixir.DashboardFixtures, only: [item: 4]

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, create_security!: 1, day: 1, put_quotes!: 2, view!: 2]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, document: 1, text: 1, text: 2, texts: 2]

  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Dips
  alias PortfolixirWeb.Format

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    :ok
  end

  @fall %{mode: "fall", depth: "dip"}
  @recovery %{mode: "recovery", depth: "dip"}

  defp tile(size), do: [item("dips", size, 1, 1)] |> Widget.items(nil, []) |> hd()

  # The answer a tile of `size` draws, as the page reads it.
  defp read(size, view, pick \\ %{}),
    do: size |> tile() |> Dips.ask(view, Map.merge(Dips.pick(), pick)) |> Dips.read()

  defp draw(card, size, view, pick \\ %{}) do
    assigns = [item: tile(size), card: card, view: view, pick: Map.merge(Dips.pick(), pick)]
    document(render_component(&Dips.widget/1, assigns))
  end

  defp comparison(query),
    do: api_data("/api/v1/crashes/comparison?min_depth=dip&windows=6&" <> query)

  # The rows drawn: each name, its cells and its count, as the eye reads them.
  defp rows(drawn) do
    for row <- Floki.find(drawn, "[data-role='dips-table'] tbody tr") do
      shown = Floki.filter_out(row, ".visually-hidden")

      {text(shown, "th"), texts(shown, "[data-role='dips-cell']"),
       text(shown, "[data-role='dips-count']")}
    end
  end

  defp figure(%{"return" => nil, "return_reason" => reason}, "fall"), do: word(reason)
  defp figure(%{"return" => return}, "fall"), do: percent(return)
  defp figure(%{"rise" => nil, "rise_reason" => reason}, "recovery"), do: word(reason)

  defp figure(%{"rise" => rise, "days_back" => days}, "recovery"),
    do: percent(rise) <> " " <> if(days, do: "#{days} Tage", else: "noch nicht")

  # A row's cells: only the running fall runs, another without a close at its
  # end has no price, nor has one that began when the security was priced.
  defp figures(%{"cells" => cells} = row, windows, mode) do
    for {cell, window} <- Enum.zip(cells, windows) do
      young = (row["first_close_on"] || "") > window["start"]

      case figure(cell, mode) do
        "läuft" -> if window["provisional"], do: "läuft", else: "kein Kurs"
        "zu jung" -> if young, do: "zu jung", else: "kein Kurs"
        shown -> shown
      end
    end
  end

  defp percent(fraction), do: Format.signed_percent(Decimal.new(fraction))

  defp word("no_close_at_start"), do: "zu jung"
  defp word("no_close_at_end"), do: "läuft"

  defp counted(%{"n" => 0}), do: "—"
  defp counted(%{"count" => count, "n" => n}), do: "#{count} von #{n}"

  # User story (Sprint 44 W1; board ux-design-2027-01-01-sprint44/01 ①;
  # ADR-0058's amendment of 2027-01-01, J3 to J5):
  # As the operator asking which of my holdings a falling market takes along
  # and which are back first,
  # I want a row per security under the market's own, a column per fall, and a
  # count of the finished falls in which it did better,
  # so that one table answers it, with the figures my agent reads.
  #
  # Acceptance criteria:
  # - At XL the six newest falls, at L the three newest, newest first; each
  #   cell is GET /api/v1/crashes/comparison's return („Gefallen“), or its rise
  #   over the days until back („Erholt“), „noch nicht“ for one not back yet
  #   and „zu jung“ for one whose closes start after the high. Its unit stands
  #   once, under the names' head: „Rendite %“, „Anstieg %“.
  # - The benchmark's row is first and says „(Vergleich)“, without a count.
  # - A row's count is the read's fell_less or back_first with its n, over the
  #   same six falls at both sizes, which its head says; „—“ where n is 0.
  test "every figure is the comparison's, under the benchmark's own row" do
    falls_world!()

    for {view, order, names, head} <- [
          {@fall, "fell_less", "Wertpapier Rendite %", "Weniger gefallen neueste 6"},
          {@recovery, "back_first", "Wertpapier Anstieg %", "Früher zurück neueste 6"}
        ],
        {size, falls} <- [{"L", 3}, {"XL", 6}] do
      drawn = draw(read(size, view), size, view)
      answer = comparison("universe=held&order=#{order}")
      cells = &(&1 |> Enum.take(falls) |> Enum.map(fn cell -> figure(cell, view.mode) end))

      market =
        {"Synthetic Market (Vergleich)", cells.(answer["reference"]["cells"]), "—"}

      expected =
        for row <- answer["rows"],
            do: {row["security"]["name"], cells.(row["cells"]), counted(row[order])}

      assert length(expected) == 3
      assert {size, view.mode, rows(drawn)} == {size, view.mode, [market | expected]}

      assert drawn |> Floki.find("[data-role='dips-table'] tbody tr") |> hd() |> text() =~
               "(Vergleich)"

      heads = drawn |> Floki.filter_out(".dips-sort__mark") |> texts("[data-role='dips-head']")
      assert {size, hd(heads), List.last(heads)} == {size, names, head}
      assert length(heads) == falls + 2
    end
  end

  # Acceptance criteria:
  # - A fall is named by its name over the month of its low, an unnamed one by
  #   the month it began in; the running one says „läuft“.
  # - The head's tooltip names its days whole, and the name runs in its own
  #   direction, so that one written from the right is cut at its end.
  # - In „Erholt“ a fall whose three months are not over says „bis heute“, and
  #   its tooltip when they are.
  test "a column names its fall and says when its figure can still move" do
    %{keys: keys} = falls_world!()

    heads = fn view ->
      drawn = "XL" |> read(view) |> draw("XL", view)

      assert length(Floki.find(drawn, "th[data-key] bdi[data-name-slot]")) ==
               length(Floki.find(drawn, "th[data-key]"))

      for head <- Floki.find(drawn, "th[data-key]") do
        {hd(Floki.attribute(head, "data-key")), text(head), attribute(head, "button", "title")}
      end
    end

    month = &Format.month(day(&1))
    date = &Format.date(day(&1))

    assert [{last, running, runs}, {sixth, "Autumn " <> autumn, words}, {fifth, unnamed, _} | _] =
             heads.(@fall)

    assert [last, sixth, fifth] == [keys.last, keys.sixth, keys.fifth]
    assert running == "ab #{month.(-30)} läuft"

    assert runs =~
             "ab #{month.(-30)}, Dip: Hoch #{date.(-30)}, Tief bisher #{date.(-10)}, läuft. "

    assert autumn == month.(-380)

    assert words =~
             "Autumn, Crash: Hoch #{date.(-400)}, Tief #{date.(-380)}, zurück #{date.(-340)}. "

    assert unnamed == "ab #{month.(-700)} #{month.(-685)}"

    %{index: index} = crash_world!()
    recent = Enum.find(heads.(@recovery), &(elem(&1, 0) == "d:#{index.id}:#{day(-60)}"))
    assert {_key, "Synthetic dip bis heute", said} = recent
    assert said =~ "bis heute gemessen, vollständig am"
  end

  # Acceptance criteria:
  # - A cell without a figure says why in a word, whole in its tooltip: „zu
  #   jung“ where the closes start after the high, „kein Kurs“ without one at
  #   the high or at the low, „kein EUR-Kurs“ without an exchange rate, „läuft“
  #   where the fall runs. A security priced before the fall is not too young:
  #   one whose closes stopped, and in „Erholt“ one without a close on any day
  #   down to the low.
  # - A figure of 0 carries no shade; one above or below it a shade of its
  #   sign, in six steps that end at 30 %. Two figures that read the same have
  #   the same shade.
  test "a cell without a figure says why, and a shade follows the figure" do
    falls_world!()
    card = read("L", @fall)

    with_cell = fn view, cell, window, since ->
      [first | falls] = card.windows
      [row | _] = card.rows
      [old | cells] = row.cells

      cell = Map.merge(%{old | return: nil, return_reason: "no_close_at_start"}, cell)

      changed = %{
        card
        | windows: [Map.merge(first, window) | falls],
          rows: [%{row | cells: [cell | cells], first_close_on: since}]
      }

      drawn = draw(changed, "L", view)

      Floki.find(drawn, "tbody tr:nth-child(2) [data-role='dips-cell']:nth-child(2)") |> hd()
    end

    title = fn cell -> cell |> List.wrap() |> Floki.attribute("title") |> List.first() end
    finished = %{provisional: false}
    [%{start: high} | _] = card.windows
    later = Date.add(high, 1)

    for {view, field, reason, window, word, whole} <- [
          {@fall, :return, "no_close_at_start", finished, "zu jung",
           "beginnen erst nach dem Hoch"},
          {@fall, :return, "no_close_at_end", finished, "kein Kurs", "Tief"},
          {@fall, :return, "no_fx_rate", finished, "kein EUR-Kurs", "Wechselkurs"},
          {@recovery, :rise, "no_close_at_end", %{provisional: true}, "läuft", "läuft"},
          {@recovery, :rise, "no_close_at_end", finished, "kein Kurs", Format.date(day(0))},
          {@recovery, :rise, "no_close_at_start", %{provisional: true}, "zu jung", "beginnen"}
        ] do
      cell = with_cell.(view, %{field => nil, :"#{field}_reason" => reason}, window, later)
      assert {reason, text(cell)} == {reason, word}
      assert title.(cell) =~ whole
      assert Floki.attribute(cell, "data-step") == []
    end

    unpriced = %{return: nil, return_reason: "no_close_at_start", rise: nil}
    stopped = Map.put(unpriced, :rise_reason, "no_close_at_start")

    for view <- [@fall, @recovery], since <- [high, Date.add(high, -900), nil] do
      cell = with_cell.(view, stopped, finished, since)
      assert {view, since, text(cell)} == {view, since, "kein Kurs"}

      assert title.(cell) ==
               "Kein Schlusskurs in den sieben Tagen bis zum Hoch am #{Format.date(high)}"
    end

    for fall <- [
          %{return: Decimal.new("0"), return_reason: nil},
          %{return_reason: "no_close_at_end"}
        ] do
      cell = with_cell.(@recovery, Map.merge(stopped, fall), finished, high)
      assert text(cell) == "kein Kurs"
      assert title.(cell) == "Kein Schlusskurs zwischen dem Hoch und dem Tief"
    end

    for {figure, step} <- [
          {"0", nil},
          {"0.0004", nil},
          {"-0.001", "fall-1"},
          {"-0.05", "fall-1"},
          {"-0.0504", "fall-1"},
          {"-0.0505", "fall-2"},
          {"-0.12", "fall-3"},
          {"-0.2", "fall-4"},
          {"-0.25", "fall-5"},
          {"-0.31", "fall-6"},
          {"-0.9", "fall-6"},
          {"0.07", "rise-2"},
          {"1.4", "rise-6"}
        ] do
      cell = with_cell.(@fall, %{return: Decimal.new(figure), return_reason: nil}, %{}, high)
      assert {figure, List.first(Floki.attribute(cell, "data-step"))} == {figure, step}
      assert text(cell) == percent(figure)
    end
  end

  # Acceptance criteria:
  # - While the read runs the tile holds a busy placeholder; a read that
  #   failed, no crash benchmark, a benchmark without a fall of the depth, a
  #   view that is gone and a scope without a security each say so in one
  #   line, and draw no table.
  # - A count over no finished fall reads „—“.
  test "each empty state says what is missing" do
    index = create_security!(name: "Synthetic Flat", ticker: "SFT")
    put_quotes!(index, for(d <- -40..-1//5, do: {day(d), "#{200 + d}"}))
    base_world()

    said = fn card, view, universe ->
      drawn = draw(card, "L", view, %{universe: universe})
      assert Floki.find(drawn, "[data-role='dips-table']") == []
      assert [_body] = Floki.find(drawn, "[data-slot='body']")
      text(drawn, "[data-role='dips-empty']")
    end

    assert [_busy] =
             nil
             |> draw("L", @fall)
             |> Floki.find("[data-role='dips-skeleton'][aria-busy='true']")

    assert said.(:error, @fall, "held") == "Der Vergleich konnte nicht geladen werden."

    choose_crash_benchmark!(nil)

    assert said.(read("L", @fall), @fall, "held") ==
             "Kein Crash-Benchmark gewählt: die Fenster werden an seinen Schlusskursen erkannt."

    choose_crash_benchmark!(index)

    assert said.(read("L", @fall), @fall, "held") ==
             "Kein Rückgang ab 5\u00A0% in den Schlusskursen von Synthetic Flat."

    crash = %{@fall | depth: "crash"}

    assert said.(read("L", crash), crash, "held") ==
             "Kein Rückgang ab 10\u00A0% in den Schlusskursen von Synthetic Flat."

    put_quotes!(index, [{day(-20), "150"}])

    assert said.(read("L", @fall), @fall, "held") == "Heute ist kein anderes Wertpapier im Depot."

    assert said.(
             Dips.read(%{Dips.ask(tile("L"), @fall, Dips.pick()) | universe: "view:999999999"}),
             @fall,
             "held"
           ) ==
             "Diese Ansicht gibt es nicht mehr."

    young = create_security!(name: "Synthetic Newcomer", ticker: "SNC")
    put_quotes!(young, [{day(-2), "10"}])
    card = read("L", @fall, %{universe: "catalogue"})

    assert card |> draw("L", @fall) |> rows() |> List.last() ==
             {"Synthetic Newcomer", ["zu jung"], "—"}
  end

  # User story (Sprint 44 W1):
  # As the operator who reads a count of past falls,
  # I want the tile to say what was measured, which securities are in it and
  # that it foretells nothing,
  # so that „4 von 5“ is not read as a promise.
  #
  # Acceptance criteria:
  # - The ⓘ names the route, the measured span of both views, what a loss in
  #   „Erholt“ means beside the days until back (the operator's walk read
  #   „-5,0% / 7 Tage“ as a recovery), that only what
  #   is held today or in the catalogue today is in it, and that a count says
  #   nothing about the next fall.
  # - The foot names the price return in EUR and the securities held today, in
  #   „Erholt“ the span and the days; first it counts the securities the tile
  #   leaves out, the same at every width. At L, whose head has no room for the
  #   switches „Ab 5 % · Ab 10 %“ and „Im Depot · Katalog“, a choice other than
  #   the one it opens with stands before all of that.
  # - No average, grade or rank is drawn or named.
  test "the ⓘ and the foot say what the table is and is not" do
    falls_world!()
    card = read("L", @fall)
    drawn = draw(card, "L", @fall)
    info = text(drawn, "[data-role='section-info']")

    for part <- [
          "GET /api/v1/crashes/comparison",
          "in EUR",
          "drei Monate",
          "Ein Minus heißt: Am Ende steht es unter diesem Tief, auch wenn",
          "nur, was heute im Depot oder im Katalog ist",
          "sagt nichts über den nächsten"
        ],
        do: assert(info =~ part)

    foot = fn size, card, view, pick ->
      for part <- card |> draw(size, view, pick) |> Floki.find("[data-role='dips-foot'] > span"),
          do: {part |> Floki.attribute("class") |> List.first(), text(part)}
    end

    assert foot.("L", card, @fall, %{}) == [
             {"dips-foot__part", "Kursrendite in EUR"},
             {"dips-foot__part", "heute gehaltene Wertpapiere"},
             {"dips-foot__part", "kein Urteil"}
           ]

    parts = fn size, view, pick ->
      for {_class, part} <- foot.(size, card, view, pick), do: part
    end

    crash = &%{&1 | depth: "crash"}

    for {size, view, universe, first} <- [
          {"L", @fall, "catalogue", ["heutiger Katalog", "Kursrendite in EUR", "kein Urteil"]},
          {"L", crash.(@fall), "held", ["Ab 10\u00A0%", "Kursrendite in EUR"]},
          {"L", crash.(@recovery), "catalogue",
           ["Ab 10\u00A0%", "heutiger Katalog", "Anstieg in 3 Monaten"]},
          {"XL", crash.(@fall), "catalogue", ["Kursrendite in EUR", "heutiger Katalog"]}
        ] do
      drawn = parts.(size, view, %{universe: universe})

      assert {size, view, universe, Enum.take(drawn, length(first))} ==
               {size, view, universe, first}
    end

    assert foot.("L", read("L", @recovery), @recovery, %{}) == [
             {"dips-foot__part", "Anstieg in 3 Monaten"},
             {"dips-foot__part", "darunter Tage bis zurück"}
           ]

    rows = card.rows ++ card.rows
    left_out = foot.("L", %{card | rows: rows, securities: 15}, @fall, %{})

    assert Enum.take(left_out, 2) == [
             {"dips-foot__part", "9 weitere · in voller Größe"},
             {"dips-foot__part", "Kursrendite in EUR"}
           ]

    refute text(drawn) =~ ~r/Durchschnitt|Note|Rang|Punkt/
  end

  # User story (ADR-0062, third amendment of 2027-01-01; board
  # ux-design-2027-01-01-sprint46/03):
  # As the operator on a phone,
  # I want three falls at a time under one head, and a page to turn to the
  # older ones,
  # so that each figure stands under the fall it belongs to.
  #
  # Acceptance criteria:
  # - Six falls are two pages: „Neuere“, which the tile opens with, and
  #   „Ältere“. Every row's cells stand on the page their head stands on, and
  #   the name and the count on both.
  # - Three falls are one page and have nothing to turn: an L, an XL from 10 %;
  #   the full size scrolls instead.
  # - The pages turn on the page alone: no press is sent, so the falls drawn
  #   and the figures are those of the read. (That they turn by the buttons and
  #   by a swipe is test/browser/dashboard_dips_test.exs.)
  test "six falls are two pages of three under one head" do
    falls_world!()
    drawn = "XL" |> read(@fall) |> draw("XL", @fall)
    buttons = Floki.find(drawn, "[data-role='dips-pager'] button")

    assert Enum.map(buttons, &text/1) == ["Neuere", "Ältere"]
    assert Floki.attribute(buttons, "aria-pressed") == ["true", "false"]
    assert attribute(drawn, "[data-role='dips-pager']", "aria-label") == "Rückgänge"
    assert attribute(drawn, "[data-role='dips-pages']", "data-page") == "1"

    for press <- Floki.attribute(buttons, "phx-click"), do: refute(press =~ ~s("push"))

    for row <- Floki.find(drawn, "[data-role='dips-table'] tr") do
      assert Floki.attribute(row, "[data-page-of]", "data-page-of") == ~w(1 1 1 2 2 2)
    end

    for {size, view} <- [{"L", @fall}, {"XL", %{@fall | depth: "crash"}}] do
      assert size |> read(view) |> draw(size, view) |> Floki.find("[data-role='dips-pager']") ==
               []
    end
  end

  # User story (Sprint 44 W2):
  # As the operator with more falls and more securities than a tile holds,
  # I want the full size to put all of them in one table,
  # so that I can look past the newest falls and under the first rows.
  #
  # Acceptance criteria:
  # - Every security of the scope and up to twenty falls, each cell the
  #   figure GET /api/v1/crashes/comparison answers for twenty windows; the
  #   count runs over all of them and its head says over how many.
  # - The table stands in a region a keyboard reaches, which says what it holds
  #   and that it scrolls sideways; a tile's table stands in none.
  # - The foot leaves nothing out.
  test "the full size holds every fall and every security in a table that scrolls sideways" do
    falls_world!()
    for n <- 1..9, do: create_security!(name: "Synthetic Extra #{n}", ticker: "SX#{n}")

    for {view, count} <- [{@fall, "fell_less"}, {@recovery, "back_first"}] do
      pick = %{Dips.pick() | universe: "catalogue"}
      full = Widget.full_item(tile("L"))
      card = full |> Dips.ask(view, pick) |> Dips.read()

      drawn =
        document(render_component(&Dips.widget/1, item: full, card: card, view: view, pick: pick))

      read =
        api_data(
          "/api/v1/crashes/comparison?min_depth=dip&windows=20&limit=50&universe=catalogue&order=" <>
            count
        )

      assert length(read["windows"]) == 7
      assert length(read["rows"]) == 13

      assert drawn |> rows() |> tl() ==
               for(
                 row <- read["rows"],
                 do:
                   {row["security"]["name"], figures(row, read["windows"], view.mode),
                    counted(row[count])}
               )

      assert text(drawn, "th.dips-table__count") =~ "neueste 7"

      assert [region] = Floki.find(drawn, "[data-role='dips-scroll']")
      assert Floki.attribute(region, "role") == ["region"]
      assert Floki.attribute(region, "tabindex") == ["0"]

      assert Floki.attribute(region, "aria-label") == [
               "Vergleich der Rückgänge, scrollbar"
             ]

      assert [_table] = Floki.find(region, "table")
      refute text(drawn, "[data-role='dips-foot']") =~ "weitere"
    end

    assert Floki.find(draw(read("XL", @fall), "XL", @fall), "[data-role='dips-scroll']") == []
  end

  # Acceptance criteria:
  # - Two securities whose names read the same carry what tells them apart, at
  #   every size, as every table of the app does; no other row does.
  test "same-named securities are told apart" do
    %{wild: wild} = falls_world!()
    twin = create_security!(name: "Synthetic Wild", ticker: "SWT")
    pick = %{universe: "catalogue"}

    for size <- ~w(L XL) do
      drawn = size |> read(@fall, pick) |> draw(size, @fall, pick)
      tags = texts(drawn, "[data-role='dips-row'] .twin-id")
      assert Enum.sort(tags) == Enum.sort(["Nr. #{wild.id}", "Nr. #{twin.id}"])
    end
  end

  # Acceptance criteria:
  # - „Im Depot“ is the widget's view, else every depot; „Katalog“ the whole
  #   catalogue whatever the view. Anything else reads „Im Depot“.
  # - An order by a fall the answer no longer shows, or that the tile does not
  #   draw, falls back to the view's own count, and the answer says which order
  #   it has.
  test "the read follows the view, the switch and the head, and never fails on a stale order" do
    %{keys: keys} = falls_world!()
    view = view!("Synthetic Empty View", [])

    universe = fn scope, picked ->
      Dips.ask(%{tile("L") | scope: scope}, @fall, %{Dips.pick() | universe: picked}).universe
    end

    assert universe.(nil, "held") == "held"
    assert universe.(view.id, "held") == "view:#{view.id}"
    assert universe.(view.id, "catalogue") == "catalogue"
    assert universe.(nil, "elsewhere") == "held"

    order = fn view, sort -> read("L", view, %{sort: sort}).order end
    assert order.(@fall, {keys.sixth, :figure}) == "return:" <> keys.sixth
    assert order.(@recovery, {keys.sixth, :figure}) == "rise:" <> keys.sixth
    assert order.(@recovery, {keys.sixth, :days}) == "days_back:" <> keys.sixth
    assert order.(@fall, {keys.sixth, :days}) == "return:" <> keys.sixth
    assert order.(@fall, {keys.first, :figure}) == "fell_less"
    assert order.(@fall, {keys.fourth, :figure}) == "fell_less"
    assert read("XL", @fall, %{sort: {keys.fourth, :figure}}).order == "return:" <> keys.fourth
    assert order.(@recovery, {"d:0:2001-01-01", :figure}) == "back_first"
    assert order.(%{@fall | depth: "crash"}, {keys.last, :figure}) == "fell_less"
    assert order.(@recovery, :name) == "name"
  end
end
