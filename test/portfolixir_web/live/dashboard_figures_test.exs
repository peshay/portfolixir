defmodule PortfolixirWeb.Live.DashboardFiguresTest do
  # The components every widget draws its figures with (ADR-0062's third
  # amendment of 2027-01-01, points 2 and 3; DESIGN.md → "Figures: one set of
  # rules"; board ux-design-2027-01-01-sprint46/01 and 03). Their markup; what
  # the browser makes of it is measured by test/browser/figure_parts_test.exs.
  # Synthetic figures only.
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.PrivacyMode

  setup do
    Gettext.put_locale(PortfolixirWeb.Gettext, "de")
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  defp drawn(rendered), do: rendered |> rendered_to_string() |> Floki.parse_fragment!()
  defp text(doc), do: doc |> Floki.text() |> String.split() |> Enum.join(" ")
  defp texts(doc, selector), do: doc |> Floki.find(selector) |> Enum.map(&text/1)
  defp attribute(doc, selector, name), do: doc |> Floki.find(selector) |> Floki.attribute(name)

  # User story (Sprint 46 F3; the amendment's point 2):
  # As the operator who reads an overview,
  # I want its amounts without cents and the exact one within reach,
  # so that the overview stays quiet and no cent is lost.
  #
  # Acceptance criteria:
  # - The amount in whole units is drawn, hidden from a screen reader, which
  #   reads the exact amount; the tooltip says it too.
  # - A signed amount carries its sign in both, and with `tone` the colour of
  #   the sign it is drawn with: one that reads 0 has none, whatever its cents.
  # - A missing amount is an em dash, without a tooltip.
  # - In the privacy mode it is the bar alone: no digit in the tooltip either.
  describe "whole_amount/1" do
    defp whole(attrs) do
      assigns = Map.merge(%{value: nil, signed: false, tone: false}, Map.new(attrs))

      drawn(~H"<Figures.whole_amount value={@value} signed={@signed} tone={@tone} />")
    end

    defp parts(doc) do
      %{
        seen: text(Floki.find(doc, "[aria-hidden='true']")),
        read: text(Floki.find(doc, ".whole-amount__exact")),
        title: Floki.attribute(doc, "title"),
        class: doc |> Floki.attribute("class") |> hd() |> String.split()
      }
    end

    test "draws whole units and keeps the exact amount for a tooltip and a screen reader" do
      assert parts(whole(value: Decimal.new("1753898.12"))) == %{
               seen: "1.753.898",
               read: "1.753.898,12",
               title: ["1.753.898,12"],
               class: ["whole-amount"]
             }
    end

    test "a signed amount takes the colour of the sign it is drawn with" do
      for {value, seen, read, tone} <- [
            {"142977.46", "+142.977", "+142.977,46", ["is-positive"]},
            {"-21930.4", "−21.930", "−21.930,40", ["is-negative"]},
            {"0.42", "0", "+0,42", []}
          ] do
        figure = parts(whole(value: Decimal.new(value), signed: true, tone: true))
        assert {figure.seen, figure.read, figure.class -- ["whole-amount"]} == {seen, read, tone}
      end
    end

    test "a missing amount is an em dash, a hidden one the bar alone" do
      assert whole(value: nil) |> text() == "—"
      assert Floki.attribute(whole(value: nil), "title") == []

      PrivacyMode.put(true)
      hidden = whole(value: Decimal.new("1753898.12"), signed: true, tone: true)
      assert Floki.find(hidden, ".pf-mask") |> length() == 1
      refute Floki.raw_html(hidden) =~ ~r/\d/
    end
  end

  # User story (Sprint 46 F4; board 01, the grids under a tile's head):
  # As the operator who compares a tile's key figures,
  # I want them in an even grid, each under its name,
  # so that I find each at a glance and none hangs alone in a line.
  #
  # Acceptance criteria:
  # - Each figure stands under its label in one list of terms, an optional
  #   line under it, its colour the sign the caller names.
  # - Two stay two and three stay three; four are two by two until the tile
  #   holds four, five are three and two: no line holds one value alone.
  describe "key_figures/1" do
    test "names each figure, with a line under it where there is one" do
      assigns = %{}

      doc =
        drawn(~H"""
        <Figures.key_figures label="Kennzahlen">
          <:figure label="Ergebnis" line="seit 02.01.2026" tone={:positive} role="result">+142.977</:figure>
          <:figure label="Cashquote">{"19,2\u00A0%"}</:figure>
        </Figures.key_figures>
        """)

      assert attribute(doc, "dl", "aria-label") == ["Kennzahlen"]
      assert texts(doc, "dt") == ["Ergebnis", "Cashquote"]
      assert texts(doc, "dd[data-figure]") == ["+142.977", "19,2\u00A0%"]
      assert texts(doc, "dd:not([data-figure])") == ["seit 02.01.2026"]
      assert texts(doc, "dd.is-positive") == ["+142.977"]
      assert texts(doc, "[data-role='result'] dt") == ["Ergebnis"]
    end

    # Acceptance criteria (Sprint 46 W8; board 01 ⑧):
    # - A figure whose bars a chart beside it draws carries their colour before
    #   its label, so the two need no legend; a screen reader is spared it.
    test "a figure a chart draws has the chart's colour before its label" do
      assigns = %{}

      doc =
        drawn(~H"""
        <Figures.key_figures label="Handel">
          <:figure label="Käufe EUR" mark="is-buy">51.638</:figure>
          <:figure label="Gebühren EUR">158</:figure>
        </Figures.key_figures>
        """)

      assert texts(doc, "dt:has(.chart-key.is-buy[aria-hidden='true'])") == ["Käufe EUR"]
      assert length(Floki.find(doc, ".chart-key")) == 1
    end

    test "the columns of every count leave no value alone in a line" do
      for {count, narrow, wide} <- [
            {1, 1, 1},
            {2, 2, 2},
            {3, 3, 3},
            {4, 2, 4},
            {5, 3, 3},
            {6, 3, 3},
            {8, 2, 4}
          ] do
        assigns = %{count: count}

        doc =
          drawn(~H"""
          <Figures.key_figures label="Kennzahlen">
            <:figure :for={n <- 1..@count} label={"Wert #{n}"}>{n}</:figure>
          </Figures.key_figures>
          """)

        columns =
          for name <- ~w(data-narrow data-wide), [value] = attribute(doc, "dl", name), do: value

        assert {count, columns} == {count, ["#{narrow}", "#{wide}"]}
      end
    end
  end

  # User story (Sprint 46 F4; the amendment's point 3; board 03):
  # As the operator with a list of several figures per entry,
  # I want a table where the tile holds one, and on a phone each entry's name
  # and one figure with the others one tap away,
  # so that I can scan the list and still read every figure, named.
  #
  # Acceptance criteria:
  # - One table: a row per entry, its name the row's head, a cell per column
  #   that names the column with its unit; the column marked `lead` is the
  #   figure a phone shows, the first one where none is marked.
  # - An entry opens with a button that is named like the entry and says
  #   whether it is open; what opens is the page's, not the server's, so
  #   several stay open at once. An entry of one figure has no button.
  # - No figure stands twice in the page. The head over a phone's list is
  #   hidden from a screen reader, which reads each cell's own name.
  # - A name that links is the link in the table, and on a phone the opened
  #   entry ends in the link, with words of its own.
  # - A sum is the table's foot, drawn as an entry.
  # - What a column has no room for is the entry's detail: figures by name, or
  #   a table of its own, which the entry opens at every width. What must not
  #   be folded away, a warning or a claim, is a note under the entry.
  describe "entries/1" do
    @entries [
      %{
        id: 7,
        name: "Weltaktien Breit UCITS ETF",
        units: "2.410",
        value: "318.204",
        result: "+61.877"
      },
      %{id: 9, name: "Bitcoin", units: "2,15", value: "137.465", result: "−21.930"}
    ]

    defp entries(attrs \\ %{}) do
      assigns =
        Map.merge(
          %{entries: @entries, href: nil, sum: nil, open_label: nil},
          attrs
        )

      drawn(~H"""
      <Figures.entries
        id="positions-list"
        label="Positionen"
        name_label="Position"
        entries={@entries}
        entry_id={& &1.id}
        name={& &1.name}
        href={@href}
        open_label={@open_label}
        sum={@sum}
      >
        <:column :let={entry} label="Stück">{entry.units}</:column>
        <:column :let={entry} label="Wert EUR" lead>{entry.value}</:column>
        <:column :let={entry} label="Ergebnis EUR" tone={&if(&1.id == 9, do: :negative, else: :positive)}>{entry.result}</:column>
      </Figures.entries>
      """)
    end

    test "is one table whose cells name their columns" do
      doc = entries()

      assert attribute(doc, "table", "aria-label") == ["Positionen"]
      assert texts(doc, "thead th") == ["Position", "Stück", "Wert EUR", "Ergebnis EUR"]

      assert attribute(doc, "tbody tr:first-child td", "data-label") == [
               "Stück",
               "Wert EUR",
               "Ergebnis EUR"
             ]

      assert texts(doc, "tbody td[data-lead]") == ["318.204", "137.465"]
      assert texts(doc, "tbody td.is-negative") == ["−21.930"]
      assert attribute(doc, "tbody th", "title") == Enum.map(@entries, & &1.name)
      assert attribute(doc, "tbody tr", "id") == ["positions-list-7", "positions-list-9"]

      # A phone's head names the two things a closed entry shows.
      head = Floki.find(doc, "[data-role='entries-head']")
      assert Floki.attribute(head, "aria-hidden") == ["true"]
      assert texts(head, "span") == ["Position", "Wert EUR"]

      for figure <- ~w(2.410 318.204 +61.877) do
        assert [_once] = Regex.scan(Regex.compile!(Regex.escape(figure)), Floki.raw_html(doc))
      end
    end

    test "an entry opens with a button of its own, which the page keeps" do
      doc = entries()

      assert texts(doc, "tbody th button") == Enum.map(@entries, & &1.name)
      assert attribute(doc, "tbody th button", "type") == ["button", "button"]
      assert attribute(doc, "tbody th button", "aria-expanded") == ["false", "false"]

      assert attribute(doc, "tbody th button", "id") == [
               "positions-list-7-open",
               "positions-list-9-open"
             ]

      for click <- attribute(doc, "tbody th button", "phx-click") do
        assert Jason.decode!(click) == [
                 ["toggle_attr", %{"attr" => ["aria-expanded", "true", "false"]}]
               ]
      end
    end

    test "an entry of one figure has nothing to open, and its figure leads" do
      assigns = %{entries: @entries}

      doc =
        drawn(~H"""
        <Figures.entries id="short" label="Positionen" name_label="Position" entries={@entries} entry_id={& &1.id} name={& &1.name}>
          <:column :let={entry} label="Wert EUR">{entry.value}</:column>
        </Figures.entries>
        """)

      assert Floki.find(doc, "button") == []
      assert texts(doc, "tbody th") == Enum.map(@entries, & &1.name)
      assert texts(doc, "tbody td[data-lead]") == ["318.204", "137.465"]
    end

    test "a name that links is a link in the table and the last line of an opened entry" do
      doc = entries(%{href: &"/securities/#{&1.id}", open_label: "Wertpapier öffnen"})

      assert attribute(doc, "tbody th a", "href") == ["/securities/7", "/securities/9"]
      assert texts(doc, "tbody th a") == Enum.map(@entries, & &1.name)
      assert attribute(doc, "tbody td:last-child a", "href") == ["/securities/7", "/securities/9"]
      assert texts(doc, "tbody td:last-child a") == ["Wertpapier öffnen", "Wertpapier öffnen"]
    end

    test "a sum is the foot, drawn as an entry" do
      doc =
        entries(%{
          sum: %{id: "sum", name: "Summe", units: "", value: "455.669", result: "+39.947"}
        })

      assert texts(doc, "tfoot th button") == ["Summe"]
      assert texts(doc, "tfoot td[data-lead]") == ["455.669"]
      assert attribute(doc, "tfoot tr", "id") == ["positions-list-sum"]
      assert length(Floki.find(doc, "tbody tr")) == 2
    end

    # What a table of five columns has no room for: a detail opens under its
    # entry at every width, and a note stands under it always.
    defp detailed(attrs \\ %{}) do
      assigns =
        %{entries: @entries, href: &"/securities/#{&1.id}", detailed: [7, 9]} |> Map.merge(attrs)

      drawn(~H"""
      <Figures.entries
        id="sales"
        label="Verkäufe"
        name_label="Wertpapier"
        entries={@entries}
        entry_id={& &1.id}
        name={& &1.name}
        href={@href}
        open_label="Wertpapier öffnen"
      >
        <:tag :let={entry}>{if entry.id == 7, do: " ISIN 1"}</:tag>
        <:column :let={entry} label="Gewinn EUR">{entry.result}</:column>
        <:note :let={entry} given={&(&1.id == 9)}>Zu {entry.name} fehlt ein Kauf.</:note>
        <:detail :let={entry} given={&(&1.id in @detailed)}>
          <Figures.facts>
            <:fact label="Stück">{entry.units}</:fact>
            <:fact label="Erlös EUR" tone={:negative}>{entry.value}</:fact>
          </Figures.facts>
        </:detail>
      </Figures.entries>
      """)
    end

    test "a detail is the last part of an entry, which opens at every width" do
      doc = detailed()

      # An entry of one figure has its button for it, and is marked for the
      # styles, which open no other entry in a table.
      assert [_, _] = Floki.find(doc, "tbody tr[data-detailed]")
      assert Floki.find(entries(), "tr[data-detailed]") == []
      assert texts(doc, "tbody th button") == ["Weltaktien Breit UCITS ETF ISIN 1", "Bitcoin"]
      assert texts(doc, "[data-name-slot]") |> Enum.uniq() == Enum.map(@entries, & &1.name)

      assert [_, _] = Floki.find(doc, "tbody td.entries__detail")

      assert texts(doc, "tbody td.entries__detail dt") == [
               "Stück",
               "Erlös EUR",
               "Stück",
               "Erlös EUR"
             ]

      assert texts(doc, "tbody td.entries__detail dd") == ~w(2.410 318.204 2,15 137.465)
      assert texts(doc, "tbody td.entries__detail dd.is-negative") == ~w(318.204 137.465)

      # Its link stays the last line.
      assert texts(doc, "tbody td:last-child") == ["Wertpapier öffnen", "Wertpapier öffnen"]
    end

    test "an entry that has no detail does not open in the table" do
      doc = detailed(%{detailed: [9]})

      assert Floki.attribute(doc, "tbody tr[data-detailed]", "id") == ["sales-9"]
      assert Floki.attribute(doc, ".entries__toggle", "id") == ["sales-9-open"]
      assert texts(doc, "#sales-7 th") == ["Weltaktien Breit UCITS ETF ISIN 1"]
    end

    test "a note stands under the entries that have one" do
      doc = detailed()

      assert texts(doc, "td.entries__note") == ["Zu Bitcoin fehlt ein Kauf."]
      assert texts(doc, "#sales-9 td.entries__note") == ["Zu Bitcoin fehlt ein Kauf."]
      assert Floki.find(entries(), ".entries__note, .entries__detail") == []
    end

    # User story (Sprint 46, lane P; the amendment's point 3):
    # As the operator with a list that ends in what belongs to none of its
    # entries,
    # I want those last figures in the column they add up with, each with what
    # is to know of it,
    # so that the sum can be followed.
    #
    # Acceptance criteria:
    # - Figures of no entry stand under a head of their own, before the sum:
    #   each its name and the leading figure, and nothing to open.
    # - Its note takes the columns it has no figure for; without one each has a
    #   dash. Where there is no such column the note stands under it.
    # - A list of more columns says from which tile width it is a table.
    test "figures of no entry stand before the sum" do
      listed = fn columns ->
        assigns = %{
          entries: @entries,
          columns: columns,
          lines: [
            %{id: "interest", name: "Zinsen", note: "Kontozinsen", value: "+12"},
            %{id: "other", name: "Übriges", value: "-3"}
          ],
          sum: %{id: "sum", name: "Summe", value: "455.681", units: "3", note: "ohne Worte"}
        }

        drawn(~H"""
        <Figures.entries
          id="list"
          label="Beitrag"
          name_label="Position"
          entries={@entries}
          entry_id={& &1.id}
          name={& &1.name}
          lines={@lines}
          lines_label="Keiner Position zugeordnet"
          sum={@sum}
          table_from={856}
        >
          <:column :let={entry} label="Wert EUR" lead>{entry.value}</:column>
          <:column :let={entry} :for={label <- @columns} label={label}>{entry.units}</:column>
          <:note :let={entry} given={& &1[:note]}>{entry.note}</:note>
        </Figures.entries>
        """)
      end

      doc = listed.(["Stück"])
      assert Floki.attribute(doc, "style") == ["--entries-columns: 2; --entries-table-from: 856"]

      [_entries, lines] = Floki.find(doc, "tbody")
      assert texts(lines, "th[scope='rowgroup']") == ["Keiner Position zugeordnet"]

      assert attribute(lines, "tr[data-role='entry']", "id") == [
               "list-interest",
               "list-other"
             ]

      assert Floki.find(lines, "button") == []
      assert texts(lines, "#list-interest td") == ["+12", "Kontozinsen"]
      assert attribute(lines, ".entries__note--beside", "colspan") == ["1"]
      assert attribute(lines, ".entries__note--beside", "style") == ["--entries-beside: 1"]
      assert texts(lines, "#list-other td") == ["-3", "—"]
      assert texts(lines, "td[data-none]") == ["—"]
      assert texts(doc, "tfoot td") == ["455.681", "3"]

      alone = listed.([])
      assert texts(alone, "#list-interest td") == ["+12", "Kontozinsen"]
      assert Floki.find(alone, ".entries__note--beside") == []

      assert Floki.attribute(entries(), "style") == [
               "--entries-columns: 3; --entries-table-from: 600"
             ]
    end

    # User story (Sprint 46, lane P; the amendment's point 3):
    # As the operator whose figures have more digits than another's,
    # I want a list to be a table only in a tile that holds them,
    # so that it scrolls sideways at no width.
    #
    # Acceptance criteria:
    # - Nothing is a table under a tile of 600 px; beyond what fits there each
    #   column adds its width and the gap before it.
    # - A figure's width follows its digits, separators, decimals and sign, is
    #   more in a sum's weight; words are as wide as their longest one, which is
    #   where a line breaks.
    # - While the privacy mode is on, an amount and a quantity take what the bar
    #   over them takes, whatever they are, so the list's width names none of
    #   them; a ratio (`plain: true`) is shown and keeps its own.
    test "the tile a list needs follows what its columns take" do
      assert Figures.table_from([]) == 600
      assert Figures.table_from(List.duplicate(70, 5)) == 600
      assert Figures.table_from(List.duplicate(90, 6)) == 778
      assert Figures.table_from([90.2 | List.duplicate(90, 5)]) == 779

      width = &Figures.figure_width(Decimal.new(&1), &2)
      assert width.("999", 0) < width.("9999", 0)
      assert width.("1234.5", 0) < width.("1234.5", 2)
      assert width.("1234.50", nil) == width.("1234.5", 1)
      assert width.("-1234.5", 2) > width.("1234.5", 2)
      assert Figures.figure_width(Decimal.new(5), 0, signed: true) > width.("5", 0)
      assert Figures.figure_width(nil, 0, signed: true) == 0
      assert Figures.figure_width(Decimal.new(5), 0, strong: true) > width.("5", 0)

      ratio = Figures.figure_width(Decimal.new("1234.5"), 1, plain: true)
      assert ratio == width.("1234.5", 1)

      PrivacyMode.put(true)
      assert width.("1753898.12", 0) == width.("7", 0)
      assert width.("1753898.12", nil) == width.("7", nil)

      assert Figures.figure_width(Decimal.new(-5), 0, signed: true, strong: true) ==
               width.("7", 0)

      assert Figures.figure_width(nil, 0) == 0
      assert Figures.figure_width(Decimal.new("1234.5"), 1, plain: true) == ratio

      assert Figures.words_width("Ergebnis EUR") == Figures.words_width("Ergebnis")
      assert Figures.words_width("ohne Wechselkurs") > Figures.words_width("Ergebnis")
      assert Figures.words_width(nil) == 0
    end

    test "holds no row's head for a list without an entry" do
      doc = entries(%{entries: []})
      assert Floki.find(doc, "tbody tr") == []
    end
  end

  # User story (Sprint 46, lane P; board 03 ⑥):
  # As the operator with values that each have a line of their own, a limit, a
  # threshold or a target,
  # I want both figures in columns and the bar with its stroke beside them,
  # so that I see which value is over its line without reading a sentence.
  #
  # Acceptance criteria:
  # - It is a table named for what it lists: a head with the names', the
  #   figures' and the last column's words, a row per entry whose name is the
  #   row's head, what is to know of it under the name.
  # - Each figure's cell carries its column's words, so what reads a cell alone
  #   knows the unit that stands in the head.
  # - The bar stands in a cell a screen reader does not meet, and its column
  #   has no head.
  # - Without words for its head there is no last column.
  # - A figure that stands below the others on a phone takes no column there:
  #   the list says how many do.
  describe "measured/1" do
    @rules [
      %{id: 4, name: "Größte Position", note: "Gewicht", value: "18.1", limit: "20"},
      %{id: 8, name: "Cash mindestens", note: nil, value: "3.2", limit: "5"}
    ]

    defp measured(tag_label) do
      assigns = %{rows: @rules, tag_label: tag_label}

      drawn(~H"""
      <Figures.measured id="rules" label="Eigene Regeln" name_label="Regel" rows={@rows} row_id={& &1.id} tag_label={@tag_label}>
        <:name :let={row}>{row.name}</:name>
        <:note :let={row}>{row.note}</:note>
        <:figure :let={row} label="Gemessen %">{row.value}</:figure>
        <:figure :let={row} label="Grenze %" quiet>{row.limit}</:figure>
        <:bar :let={row}>
          <Figures.target_bar value={Decimal.new(row.value)} target={Decimal.new(row.limit)} scale={25} />
        </:bar>
        <:tag :let={row}>{if row.id == 8, do: "verletzt"}</:tag>
      </Figures.measured>
      """)
    end

    test "is a table of a value and its line, the bar beside them for the eye" do
      doc = measured("Stand")

      assert attribute(doc, "table", "aria-label") == ["Eigene Regeln"]

      assert attribute(doc, "#rules", "style") == [
               "--measured-figures: 2; --measured-beside: 2"
             ]

      assert texts(doc, "thead [role='columnheader']") ==
               ["Regel", "Gemessen %", "Grenze %", "Stand"]

      assert attribute(doc, "tbody tr", "id") == ["rules-4", "rules-8"]

      assert texts(doc, "th[role='rowheader'] [data-name-slot]") == [
               "Größte Position",
               "Cash mindestens"
             ]

      assert texts(doc, "#rules-4 td") == ["18.1", "20", "", ""]
      assert texts(doc, "td.measured__quiet") == ["20", "5"]
      assert attribute(doc, "#rules-4 td.num", "data-label") == ["Gemessen %", "Grenze %"]
      assert texts(doc, "#rules-8 td.measured__tag") == ["verletzt"]

      assert attribute(doc, "tbody td.measured__bar", "aria-hidden") == ["true", "true"]
      assert length(Floki.find(doc, "td.measured__bar .target-bar")) == 2
    end

    test "has no last column without words for its head" do
      doc = measured(nil)

      assert length(Floki.find(doc, "thead [role='columnheader']")) == 3
      assert Floki.find(doc, ".measured__tag") == []
    end

    test "keeps a figure below the others out of a phone's columns" do
      assigns = %{rows: @rules}

      doc =
        drawn(~H"""
        <Figures.measured id="falls" label="Verlierer" name_label="Wertpapier" rows={@rows} row_id={& &1.id}>
          <:name :let={row}>{row.name}</:name>
          <:figure :let={row} label="Kursrendite %">{row.value}</:figure>
          <:figure :let={row} label="ggü. Benchmark Pp" quiet under>{row.limit}</:figure>
          <:bar></:bar>
        </Figures.measured>
        """)

      assert attribute(doc, "#falls", "style") == ["--measured-figures: 2; --measured-beside: 1"]
      assert texts(doc, "thead .measured__under") == ["ggü. Benchmark Pp"]
      assert texts(doc, "tbody .measured__under.measured__quiet") == ["20", "5"]
    end
  end

  # User story (Sprint 46 W; board 01 ①, ② and ③, the tables under a bar, a
  # stack and a ring):
  # As the operator who reads the legend of a chart on a phone,
  # I want it as a table there too, every entry with its amount and its share,
  # so that I compare the parts without opening one after the other.
  #
  # Acceptance criteria:
  # - With a `table_from` of 0 the list is a table at every width: no head of its
  #   own for a phone and no button that opens an entry.
  # - A column marked `wide` is drawn only where the place has 564 px, and
  #   the columns are counted with and without it.
  # - A name can be a button of its own, with the attributes the page gives
  #   it; an entry without any is its name alone.
  # - An entry can carry attributes, can be drawn strong where it adds others
  #   up within the list, and a cell can carry its role.
  describe "entries/1 as a table at every width" do
    defp legend do
      assigns = %{
        entries: [
          %{id: "a", name: "ETF", value: "518.683", filter: 4},
          %{id: "sum", name: "Wertpapiere", value: "518.683", filter: nil},
          %{id: "cash", name: "Cash", value: "337.398", filter: nil}
        ]
      }

      drawn(~H"""
      <Figures.entries
        id="legend"
        label="Anlageklassen"
        name_label="Anlageklasse"
        entries={@entries}
        entry_id={& &1.id}
        name={& &1.name}
        table_from={0}
        press={&(&1.filter && %{"phx-click" => "filter", "phx-value-filter" => &1.filter})}
        strong={&(&1.id == "sum")}
        entry_attrs={&%{"data-band" => &1.id, "data-role" => "band"}}
      >
        <:mark :let={entry}><i data-mark={entry.id}></i></:mark>
        <:column :let={entry} label="Verlauf" wide><svg data-course={entry.id}></svg></:column>
        <:column :let={entry} label="EUR" role="value" lead>{entry.value}</:column>
      </Figures.entries>
      """)
    end

    test "has no head for a phone and nothing to open" do
      doc = legend()

      assert attribute(doc, "#legend", "class") == ["entries entries--table"]
      assert Floki.find(doc, "[data-role='entries-head']") == []
      assert Floki.find(doc, "[aria-expanded]") == []
      assert texts(doc, "thead th") == ["Anlageklasse", "Verlauf", "EUR"]
      assert texts(doc, "tbody th") == ["ETF", "Wertpapiere", "Cash"]
    end

    test "counts its columns with and without the wide one" do
      doc = legend()

      assert attribute(doc, "#legend", "style") == [
               "--entries-columns: 2; --entries-narrow-columns: 1; --entries-table-from: 0"
             ]

      assert texts(doc, "thead th[data-wide]") == ["Verlauf"]
      assert length(Floki.find(doc, "tbody td[data-wide] [data-course]")) == 3
      assert Floki.find(doc, "tbody td[data-role='value'][data-wide]") == []
    end

    test "a name is the button the page asks for, and text where it asks for none" do
      doc = legend()

      assert texts(doc, "tbody th button") == ["ETF"]
      assert attribute(doc, "tbody th button", "type") == ["button"]
      assert attribute(doc, "tbody th button", "phx-click") == ["filter"]
      assert attribute(doc, "tbody th button", "phx-value-filter") == ["4"]
      assert attribute(doc, "tbody [data-mark]", "data-mark") == ["a", "sum", "cash"]
    end

    test "an entry carries its attributes, its weight and its cells' roles" do
      doc = legend()

      assert attribute(doc, "tbody tr", "data-band") == ["a", "sum", "cash"]
      assert attribute(doc, "tbody tr", "data-role") == ["band", "band", "band"]
      assert texts(doc, "tbody tr.is-strong th") == ["Wertpapiere"]
      assert texts(doc, "tbody td[data-role='value']") == ["518.683", "518.683", "337.398"]
    end
  end

  # User story (Sprint 46 F4; board 03 ⑥; the amendment's point 2):
  # As the operator who holds a value against its target or its limit,
  # I want one bar for the value and a stroke for the target, on the scale
  # the whole list shares,
  # so that I compare the entries with each other and each with its target.
  #
  # Acceptance criteria:
  # - The bar and the stroke stand at their shares of the list's scale, and
  #   stay inside the track whatever the value.
  # - With the difference drawn, the bar runs full to the smaller of the two
  #   and lighter to the larger.
  # - Without a target there is no stroke; without a value, none but it.
  # - It is hidden from a screen reader: the figures beside it say it.
  # - The scale of a list holds its largest value or target with room for the
  #   stroke beside it, and is 1 where there is nothing to draw.
  describe "target_bar/1" do
    defp bar(attrs) do
      assigns =
        %{value: nil, target: nil, scale: Decimal.new(25), difference: false}
        |> Map.merge(Map.new(attrs, fn {key, value} -> {key, decimal(value)} end))

      doc =
        drawn(
          ~H"<Figures.target_bar value={@value} target={@target} scale={@scale} difference={@difference} />"
        )

      assert Floki.attribute(doc, "aria-hidden") == ["true"]
      assert text(doc) == ""

      for {part, name} <- [value: "value", difference: "difference", target: "target"],
          style <- attribute(doc, ".target-bar__#{name}", "style"),
          do: {part, style}
    end

    defp decimal(value) when is_binary(value), do: Decimal.new(value)
    defp decimal(value), do: value

    test "draws the value's bar and the target's stroke on the list's scale" do
      assert bar(value: "18.1", target: "20") == [value: "width: 72.4%", target: "left: 80%"]
      assert bar(value: "18.1") == [value: "width: 72.4%"]
      assert bar(target: "20") == [target: "left: 80%"]
      # A band has two ends.
      assert bar(value: "5", target: [Decimal.new("10"), Decimal.new("20")]) ==
               [value: "width: 20%", target: "left: 40%", target: "left: 80%"]

      assert bar(value: "40", target: "-3") == [value: "width: 100%", target: "left: 0%"]
    end

    test "draws the difference lighter, from the smaller to the larger" do
      assert bar(value: "10", target: "20", difference: true) ==
               [value: "width: 40%", difference: "left: 40%; width: 40%", target: "left: 80%"]

      assert bar(value: "20", target: "10", difference: true) ==
               [value: "width: 40%", difference: "left: 40%; width: 40%", target: "left: 40%"]

      assert bar(value: "20", difference: true) == [value: "width: 80%"]
    end

    test "one scale holds the list's largest value or target" do
      scale =
        Figures.target_scale([Decimal.new("18.1"), nil, Decimal.new("20"), Decimal.new("-30")])

      assert Decimal.equal?(scale, "21")
      assert Decimal.equal?(Figures.target_scale([nil]), 1)
      assert Decimal.equal?(Figures.target_scale([Decimal.new(0)]), 1)
    end
  end
end
