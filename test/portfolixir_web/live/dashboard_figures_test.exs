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
          <:figure label="Ergebnis" line="seit 02.01.2026" tone={:positive}>+142.977</:figure>
          <:figure label="Cashquote">{"19,2\u00A0%"}</:figure>
        </Figures.key_figures>
        """)

      assert attribute(doc, "dl", "aria-label") == ["Kennzahlen"]
      assert texts(doc, "dt") == ["Ergebnis", "Cashquote"]
      assert texts(doc, "dd[data-figure]") == ["+142.977", "19,2\u00A0%"]
      assert texts(doc, "dd:not([data-figure])") == ["seit 02.01.2026"]
      assert texts(doc, "dd.is-positive") == ["+142.977"]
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

    test "holds no row's head for a list without an entry" do
      doc = entries(%{entries: []})
      assert Floki.find(doc, "tbody tr") == []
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
