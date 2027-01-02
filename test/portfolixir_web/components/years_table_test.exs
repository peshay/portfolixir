defmodule PortfolixirWeb.Components.YearsTableTest do
  # „Jahre, aufklappbar“ (ADR-0062's second amendment of 2027-01-01, point 2;
  # board ux-design-2027-01-01-sprint45/02; #1611): the markup the component
  # draws from the rows its caller read. What the browser makes of it is
  # measured by the walks that open every section. Synthetic data only.
  use ExUnit.Case, async: true

  import Phoenix.Component
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.PageHelpers
  alias PortfolixirWeb.PrivacyMode

  setup do
    on_exit(fn -> PrivacyMode.put(false) end)
    :ok
  end

  @flows [
    %{key: "deposits", label: "Deposits", draw: :up},
    %{key: "withdrawals", label: "Withdrawals", draw: :down},
    %{key: "net", label: "Net", draw: :mark}
  ]

  defp row(year, cells, months \\ %{}) do
    %{
      year: year,
      cells: decimals(cells),
      months: Map.new(1..12, &{&1, decimals(Map.get(months, &1, zeros(cells)))})
    }
  end

  defp zeros(cells), do: Enum.map(cells, fn _cell -> "0" end)
  defp decimals(cells), do: Enum.map(cells, &Decimal.new/1)

  defp render_years(attrs) do
    assigns =
      Map.merge(
        %{id: "y", item: "external_flows", series: @flows, open: nil, currency: "EUR"},
        attrs
      )

    ~H"""
    <YearsTable.years id={@id} item={@item} label="Deposits & withdrawals" rows={@rows} series={@series} open={@open} currency={@currency} brief={assigns[:brief] || false} />
    """
    |> rendered_to_string()
    |> Floki.parse_fragment!()
  end

  defp texts(doc, selector) do
    for node <- Floki.find(doc, selector),
        do: node |> Floki.text() |> String.split() |> Enum.join(" ")
  end

  defp cells(doc, selector), do: for(row <- Floki.find(doc, selector), do: texts(row, "td, th"))

  # An amount stands twice in its cell, whole and to the cent, and the styles
  # draw one of them: what a closed year and what an open one shows.
  defp whole(doc), do: Floki.filter_out(doc, ".whole-amount__exact")
  defp exact(doc), do: Floki.filter_out(doc, ".whole-amount__brief")

  # User story (#1611):
  # As the operator looking up what went in and out of my accounts,
  # I want one row per year and a year's twelve months under it when I open it,
  # so that I read figures down a column instead of scrolling a table of
  # twelve months sideways.
  #
  # Acceptance criteria:
  # - The newest year stands first and every year is closed until it is
  #   opened; its name is a button that says so to a screen reader.
  # - The open year's months stand under it from January on, and the button
  #   names the part it opened.
  # - The currency stands once in each head. A year's amounts are whole, their
  #   cents in the tooltip; the open year and its months have them to the cent.
  # - A month without a booking, and a part of a year that has none, shows a
  #   dash and never 0; a sum that two bookings bring to zero stays 0.
  test "a row per year opens its twelve months in place" do
    rows = [
      row(2026, ~w(9600 2000 7600)),
      row(2025, ~w(2600 2600 0), %{
        1 => ~w(1200 0 1200),
        4 => ~w(1400 2600 -1200),
        5 => ~w(500 500 0)
      }),
      row(2024, ~w(1234567.89 0 1234567.89))
    ]

    closed = render_years(%{rows: rows})

    assert cells(closed, "thead tr") == [["Year", "Deposits EUR", "Withdrawals EUR", "Net EUR"]]

    assert closed |> whole() |> cells("tbody tr") == [
             ["2026", "9,600", "2,000", "7,600"],
             ["2025", "2,600", "2,600", "0"],
             ["2024", "1,234,568", "–", "1,234,568"]
           ]

    assert Floki.attribute(closed, "tr[data-year='2024'] td > span[title]", "title") ==
             ["1,234,567.89", "1,234,567.89"]

    assert Floki.attribute(closed, "tbody button", "aria-expanded") == ~w(false false false)

    assert Floki.attribute(closed, "tbody button", "phx-value-item") |> Enum.uniq() == [
             "external_flows"
           ]

    assert Floki.attribute(closed, "tbody button", "phx-value-year") == ~w(2026 2025 2024)

    open = render_years(%{rows: rows, open: 2025})
    assert Floki.attribute(open, "tbody button", "aria-expanded") == ~w(false true false)

    [months] = Floki.attribute(open, "button[aria-expanded='true']", "aria-controls")
    dash = ["–", "–", "–"]

    assert open |> exact() |> cells("tr.is-open") == [["2025", "2,600.00", "2,600.00", "0.00"]]

    assert open |> exact() |> cells("tbody##{months} tr") == [
             ["Jan", "1,200.00", "–", "1,200.00"],
             ["Feb" | dash],
             ["Mar" | dash],
             ["Apr", "1,400.00", "2,600.00", PageHelpers.minus("-1,200.00")],
             ["May", "500.00", "500.00", "0.00"],
             ["Jun" | dash],
             ["Jul" | dash],
             ["Aug" | dash],
             ["Sep" | dash],
             ["Oct" | dash],
             ["Nov" | dash],
             ["Dec" | dash]
           ]
  end

  # User story (Sprint 46 G4):
  # As the operator with my phone,
  # I want the years as columns without cents, and of my income one figure a
  # year until I open one,
  # so that I read down a column instead of a line of figures.
  #
  # Acceptance criteria:
  # - It is one table at every width: no cell is named for a phone's rows.
  # - Asked to be brief it says so, for a phone to leave a year's parts out
  #   while none is open: the head's and the rows'.
  # - An open year with an amount from a million on, whose cents three of a
  #   phone's columns have no room for, is marked; another year's is not.
  test "a phone has the columns, and a year's sum alone where it is asked to be brief" do
    rows = [row(2026, ~w(9600 2000 7600)), row(2025, ~w(0 1000000 -1000000))]
    doc = render_years(%{rows: rows})

    assert Floki.find(doc, "[data-rows], [data-label], [data-lead]") == []
    assert Floki.find(doc, "[data-brief]") == []
    assert [_years] = Floki.find(render_years(%{rows: rows, brief: true}), "[data-brief]")
    assert texts(doc, "thead .years-table__part") == ["Deposits EUR", "Withdrawals EUR"]

    assert doc |> whole() |> texts("tr[data-year='2026'] .years-table__part") == [
             "9,600",
             "2,000"
           ]

    long = fn open -> Floki.find(render_years(%{rows: rows, open: open}), "table[data-long]") end
    assert {long.(nil), long.(2026)} == {[], []}
    assert [_table] = long.(2025)
  end

  # User story (#1611):
  # As the operator comparing years,
  # I want the same rows drawn beside the table, by year, or by month once a
  # year is open,
  # so that I see the large months without reading twelve figures.
  #
  # Acceptance criteria:
  # - Without an open year a slot per year from the first to the last, oldest
  #   first, a year without a booking an empty one; with an open year its
  #   twelve months. The heading says which.
  # - Deposits stand on the zero line, withdrawals hang under it, the net is a
  #   stroke at its height; costs stand on each other; a realized result is a
  #   gain over the line or a loss under it.
  # - The values stand at round numbers beside the plot; the plot is one
  #   picture with a name, and the table under or beside it holds the figures.
  # - Of many years at most six are named, the last one always and the others
  #   at even steps before it: a phone's plot has 240 px beside values of seven
  #   digits, and eight names ran into each other there.
  test "the plot draws the rows the table shows" do
    rows = [row(2026, ~w(300 100 200)), row(2024, ~w(200 400 -200), %{2 => ~w(200 400 -200)})]
    years = render_years(%{rows: rows})

    assert texts(years, "[data-role='years-plot-title']") == ["By year"]
    assert texts(years, ".chart-plot__slot") == ~w(2024 2025 2026)
    assert texts(years, ".chart-plot__value") == ~w(−400 −200 0 200 400)
    assert texts(years, ".years-plot__legend li") == ["Deposits", "Withdrawals", "Net"]
    [name] = Floki.attribute(years, "figure[role='img']", "aria-label")
    assert name =~ "Deposits & withdrawals"

    bars = fn doc ->
      for bar <- Floki.find(doc, "rect[data-series]"),
          [at] = Floki.attribute(bar, "data-at"),
          [series] = Floki.attribute(bar, "data-series"),
          [y] = Floki.attribute(bar, "y"),
          [height] = Floki.attribute(bar, "height"),
          do: {at, series, number(y), number(height)}
    end

    # The box is 1000 high from 400 to -400: its zero line is at 500.
    assert bars.(years) == [
             {"2024", "deposits", 250.0, 250.0},
             {"2024", "withdrawals", 500.0, 500.0},
             {"2026", "deposits", 125.0, 375.0},
             {"2026", "withdrawals", 500.0, 125.0}
           ]

    assert Floki.attribute(years, "line[data-series='net']", "y1") |> Enum.map(&number/1) ==
             [750.0, 250.0]

    named = fn first ->
      texts(
        render_years(%{rows: for(year <- 2026..first//-1, do: row(year, ~w(3 1 2)))}),
        ".chart-plot__slot"
      )
    end

    assert named.(2021) == ~w(2021 2022 2023 2024 2025 2026)
    assert named.(2012) == ~w(2014 2017 2020 2023 2026)

    months = render_years(%{rows: rows, open: 2024})
    assert texts(months, "[data-role='years-plot-title']") == ["2024 by month"]
    assert length(Floki.find(months, ".chart-plot__slot")) == 12

    assert for({at, series, _y, _height} <- bars.(months), do: {at, series}) ==
             [{"2", "deposits"}, {"2", "withdrawals"}]

    costs = [
      %{key: "fees", label: "Fees", draw: :up},
      %{key: "taxes", label: "Taxes", draw: :up},
      %{key: "total", label: "Total", draw: nil}
    ]

    stacked = render_years(%{rows: [row(2026, ~w(100 300 400))], series: costs})

    assert bars.(stacked) == [
             {"2026", "fees", 750.0, 250.0},
             {"2026", "taxes", 0.0, 750.0}
           ]

    assert texts(stacked, ".years-plot__legend li") == ["Fees", "Taxes"]

    realized = [%{key: "realized", label: "Realized", draw: :signed}]
    signed = render_years(%{rows: [row(2026, ["-50"]), row(2025, ["100"])], series: realized})

    assert Floki.attribute(signed, "rect[data-series]", "class") |> Enum.map(&(&1 =~ "is-loss")) ==
             [false, true]

    assert texts(signed, ".years-plot__legend li") == ["Gain", "Loss"]
    assert signed |> whole() |> texts(".years-table__sum") == [PageHelpers.minus("-50"), "+100"]
    assert Floki.find(signed, ".years-table__sum.is-negative") |> length() == 1
  end

  # Acceptance criteria (the chart language's rule 2, DESIGN.md's amendment of
  # 2026-12-09; a year's bar is a large area, no small mark):
  # - Each bar is a wash with an edge in its full colour at its free end: at
  #   the top of one over the zero line, at the foot of one under it, and of
  #   bars on each other each at its own end.
  # - Every edge is drawn over every bar, so the next bar's wash never lies on
  #   one, and the net over both.
  test "a bar has its edge at its free end, over every bar" do
    costs = [
      %{key: "fees", label: "Fees", draw: :up},
      %{key: "taxes", label: "Taxes", draw: :up}
    ]

    realized = [%{key: "realized", label: "Realized", draw: :signed}]

    edges = fn doc ->
      for edge <- Floki.find(doc, "line.years-plot__edge"),
          [class] = Floki.attribute(edge, "class"),
          [y] = Floki.attribute(edge, "y1"),
          do: {class |> String.split() |> List.last(), number(y)}
    end

    both = render_years(%{rows: [row(2026, ~w(200 400 -200))]})
    # The box is 1000 high from 200 to -400.
    assert edges.(both) == [{"is-one", 0.0}, {"is-two", 1000.0}]

    stacked = render_years(%{rows: [row(2026, ~w(100 300))], series: costs})
    assert edges.(stacked) == [{"is-one", 750.0}, {"is-two", 0.0}]

    signed = render_years(%{rows: [row(2026, ["-50"]), row(2025, ["100"])], series: realized})
    assert [{"is-gain", gain}, {"is-loss", loss}] = edges.(signed)
    assert gain < loss

    for doc <- [both, stacked, signed] do
      spans = fn selector, from, to ->
        Enum.zip(Floki.attribute(doc, selector, from), Floki.attribute(doc, selector, to))
      end

      bars =
        for {x, width} <- spans.("rect[data-series]", "x", "width"),
            do: {number(x), number(x) + number(width)}

      assert for(
               {x1, x2} <- spans.("line.years-plot__edge", "x1", "x2"),
               do: {number(x1), number(x2)}
             ) == bars
    end

    order =
      for {_tag, attrs, _children} <-
            Floki.find(both, "rect[data-series], line[class^='years-plot']"),
          {"class", class} <- attrs,
          do: class |> String.split() |> hd()

    assert order ==
             ~w(years-plot__bar years-plot__bar years-plot__edge years-plot__edge years-plot__mark)
  end

  # Acceptance criteria (the privacy mode):
  # - No amount stands in the table, beside the plot, in a bar's tooltip or in
  #   the picture's name; the bars keep their heights.
  # - A month without a booking still shows its dash: it hides nothing.
  test "the privacy mode hides the amounts and keeps the bars" do
    PrivacyMode.put(true)
    rows = [row(2026, ~w(4321 1234 3087), %{3 => ~w(4321 1234 3087)})]
    doc = render_years(%{rows: rows, open: 2026})

    html = Floki.raw_html(doc)
    for digits <- ~w(4321 4,321 1234 1,234 3087 3,087), do: refute(html =~ digits, digits)
    assert Enum.all?(texts(doc, ".chart-plot__value"), &(&1 == ""))
    assert length(Floki.find(doc, "rect[data-series]")) == 2
    assert doc |> cells("tbody[id] tr") |> hd() == ["Jan", "–", "–", "–"]
  end

  # User story (#1611):
  # As the operator clicking a year,
  # I want the click to open it, a second one to close it, and a crafted value
  # to change nothing,
  # so that a section only ever shows a year it has.
  test "a toggle opens a year the rows have and closes the open one" do
    rows = [row(2026, ["1"]), row(2025, ["2"])]

    assert YearsTable.toggle(nil, "2025", rows) == 2025
    assert YearsTable.toggle(2026, "2025", rows) == 2025
    assert YearsTable.toggle(2025, "2025", rows) == nil

    for crafted <- ["1999", "x", "", nil, %{"a" => "b"}, "99999999999999999999"],
        do: assert(YearsTable.toggle(2025, crafted, rows) == 2025, inspect(crafted))
  end

  defp number(text), do: text |> Float.parse() |> elem(0)
end
