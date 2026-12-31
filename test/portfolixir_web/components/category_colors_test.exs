defmodule PortfolixirWeb.Portfolio.CategoryColorsTest do
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Portfolio.CategoryColors

  # User story (UAT, reconsolidation; I23, FR-53):
  # As the operator whose categories have no colours of their own,
  # I want each to be given one, the same on the allocation and in the
  # stacked chart,
  # so that both stay readable, and a category looks the same in both.
  #
  # Acceptance criteria:
  # - A colour the operator chose stays; the others take the palette in the
  #   rows' order, no two alike until it is through, then from its start.
  # - None is the cash' colour or the grey of what is unassigned.
  test "a category keeps its colour, and one without gets the palette's" do
    palette = CategoryColors.palette()
    [first, second, third | _] = palette

    for {name, colors, expected} <- [
          {"all chosen", ["#111111", "#111111"], ["#111111", "#111111"]},
          {"none chosen", [nil, nil], [first, second]},
          {"one chosen between two", [nil, "#111111", nil], [first, "#111111", third]},
          {"more than the palette holds", List.duplicate(nil, length(palette) + 1),
           palette ++ [first]}
        ] do
      rows = for {color, id} <- Enum.with_index(colors), do: %{category_id: id, color: color}
      drawn = CategoryColors.resolve(rows)

      assert {name, Enum.map(drawn, & &1.color)} == {name, expected}

      assert {name, CategoryColors.by_category(rows)} ==
               {name, Map.new(drawn, &{&1.category_id, &1.color})}
    end

    assert Enum.uniq(palette) == palette
    assert CategoryColors.cash() not in palette
    assert CategoryColors.unassigned() not in palette
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 2):
  # As the operator who reads an asset class in two widgets,
  # I want it in one colour in both,
  # so that I know it again without its name.
  #
  # Acceptance criteria:
  # - A class takes its colour from the asset-class tree's; without a class,
  #   or for a code the tree does not hold, it is the unclassified's grey.
  test "an asset class takes the tree's colour, one of none the unclassified's" do
    colors = %{"etf" => "#111111"}

    assert for(code <- ["etf", nil, "unheard_of"], do: CategoryColors.asset_class(colors, code)) ==
             ["#111111", CategoryColors.unassigned(), CategoryColors.unassigned()]
  end
end
