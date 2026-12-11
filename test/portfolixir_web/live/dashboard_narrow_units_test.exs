defmodule PortfolixirWeb.DashboardNarrowUnitsTest do
  # The two narrow classes (ADR-0062's amendment of 2026-12-08, point 3,
  # and of 2026-12-10, points 5 and 7; board
  # ux-design-2026-12-10-sprint39/02, rule 5; Sprint 39 W1): under a
  # 720 px dashboard a sized tile draws its one form, and on the grid of
  # two units an S takes one unit only beside another S. The pairing is a
  # pure function of the layout's reading order (`Widget.units/1`), which
  # `Widget.items/3` writes on each item and the frame on its tile
  # (`data-units`); CSS reads it, nothing of the device is read. What the
  # browser makes of it is measured by test/browser/dashboard_widths.js.
  # Synthetic values only.
  use ExUnit.Case, async: true

  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias PortfolixirWeb.Dashboard.Widget

  # User story (board 02, rule 5):
  # As the operator who reads a dashboard on an unfolded phone,
  # I want two S that follow one another to share a row, and an S with
  # no S beside it to take the row's whole width,
  # so that the grid of two units leaves no hole beside a lone S.
  #
  # Acceptance criteria:
  # - Greedy in reading order: an S followed by an S are one unit each,
  #   the pair consumed; any other S is two units; an M, an L, an XL and
  #   a section („Zeile“, „Ganz“) are two units and end a run of S.
  # - An odd count of S leaves the last one whole; S S S pairs the first
  #   two; S M S leaves both whole; a „Zeile“ between two S leaves both
  #   whole; only S pairs them all; an empty layout has no units.
  test "two S that follow one another share a row; any other S takes both units" do
    assert Widget.units([]) == []
    assert Widget.units(~w(S)) == [2]
    assert Widget.units(~w(S S)) == [1, 1]
    assert Widget.units(~w(S S S)) == [1, 1, 2]
    assert Widget.units(~w(S S S S)) == [1, 1, 1, 1]
    assert Widget.units(~w(S S S S S)) == [1, 1, 1, 1, 2]
    assert Widget.units(~w(S M S)) == [2, 2, 2]
    assert Widget.units(~w(S row S)) == [2, 2, 2]
    assert Widget.units(~w(S full S)) == [2, 2, 2]
    assert Widget.units(~w(M S S L S XL S S S)) == [2, 1, 1, 2, 2, 2, 1, 1, 2]
    assert Widget.units(~w(M L XL row)) == [2, 2, 2, 2]
  end

  # User story (the amendment of 2026-12-10, point 5):
  # As the operator whose stored layout sets two S side by side on the
  # 12-column grid,
  # I want the narrow classes to pair them by the layout's reading order,
  # not by where they stand on the grid or what the device is,
  # so that the same layout gives the same arrangement on every phone.
  #
  # Acceptance criteria:
  # - `Widget.items/3` writes each item's `units` in reading order (row,
  #   then col), whatever the stored order of the layout.
  # - An S whose neighbour in the reading order is an M is whole, though
  #   it stands beside an S on the grid's row after it.
  test "the items carry their units, paired in reading order" do
    layout = [
      %{"kind" => "off_target", "size" => "S", "col" => 10, "row" => 1},
      %{"kind" => "total_value", "size" => "M", "col" => 1, "row" => 1},
      %{"kind" => "data_quality", "size" => "S", "col" => 7, "row" => 1},
      %{"kind" => "due", "size" => "S", "col" => 1, "row" => 3},
      %{"kind" => "performance", "size" => "M", "col" => 4, "row" => 3},
      %{"kind" => "snapshots", "size" => "S", "col" => 10, "row" => 3}
    ]

    assert layout |> Widget.items(nil, []) |> Enum.map(&{&1.kind, &1.units}) == [
             {"total_value", 2},
             {"data_quality", 1},
             {"off_target", 1},
             {"due", 2},
             {"performance", 2},
             {"snapshots", 2}
           ]
  end

  defp item(size, overrides \\ %{}) do
    Map.merge(
      %{
        kind: "performance",
        index: 0,
        size: size,
        col: 1,
        row: 1,
        w: 6,
        h: 2,
        uid: "",
        takes_view: true,
        settings: %{},
        scope: nil,
        dangling: false,
        period: "1y",
        period_state: :follows,
        period_label: "1Y",
        dashboard_period: "1y",
        dashboard_period_label: "1Y",
        pin_note: nil,
        periods: ~w(1y),
        pinnable: true
      },
      overrides
    )
  end

  # The frame as a kind draws it: a sized tile hands over its one form, a
  # section also its narrow form (`:compact`).
  defp frame(item) do
    assigns = %{item: item}

    rendered_to_string(~H"""
    <Widget.frame id="probe" item={@item} title="Wertentwicklung">
      <p data-probe="wide">Wide</p>
      <:compact :if={@item.size in ~w(row full)}><p data-probe="compact">Compact</p></:compact>
    </Widget.frame>
    """)
    |> Floki.parse_fragment!()
  end

  # User story (the amendment of 2026-12-08, point 3; of 2026-12-10,
  # point 7):
  # As the operator who stored a tile as large,
  # I want it to draw its one form at every width, while a section keeps
  # its own narrow form for now,
  # so that a size is one content on every display.
  #
  # Acceptance criteria:
  # - A sized item (S, M, L, XL) draws its wide form and no compact form;
  #   its tile says its units. Since Sprint 39 W6 no kind hands the frame
  #   a compact form for a sized tile (until then the frame dropped one it
  #   was handed), which
  #   test/invariants/no_compact_form_for_sized_kinds_test.exs holds for
  #   every registered kind in every size.
  # - A section („Zeile“, „Ganz“) draws both forms, as before, and takes
  #   both units.
  test "a sized tile draws one form; a section keeps its compact form" do
    for size <- ~w(S M L XL) do
      doc = frame(item(size, %{units: if(size == "S", do: 1, else: 2)}))

      assert Floki.find(doc, "[data-form='wide'] [data-probe='wide']") != [], size
      assert Floki.find(doc, "[data-form='compact']") == [], size
      assert Floki.find(doc, "[data-probe='compact']") == [], size

      assert Floki.attribute(doc, "#probe", "data-units") == [
               if(size == "S", do: "1", else: "2")
             ]
    end

    for size <- ~w(row full) do
      doc = frame(item(size, %{units: 2}))

      assert Floki.find(doc, "[data-form='wide'] [data-probe='wide']") != [], size
      assert Floki.find(doc, "[data-form='compact'] [data-probe='compact']") != [], size
      assert Floki.attribute(doc, "#probe", "data-units") == ["2"]
    end

    # An item drawn outside a layout (no units handed over) is whole.
    doc = frame(item("S"))
    assert Floki.attribute(doc, "#probe", "data-units") == ["2"]
  end
end
