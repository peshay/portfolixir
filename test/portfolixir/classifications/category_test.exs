defmodule Portfolixir.Classifications.CategoryTest do
  use ExUnit.Case, async: true

  alias Portfolixir.Classifications.Category
  alias Portfolixir.Classifications.Classification

  # What a changeset stores of the fields a row names, or the fields it refuses.
  defp stored(%{valid?: true} = changeset, fields),
    do: Map.new(fields, &{&1, Ecto.Changeset.get_field(changeset, &1)})

  defp stored(changeset, _fields), do: {:refused, Keyword.keys(changeset.errors)}

  # User story:
  # As a maintainer naming and colouring a classification category,
  # I want the name, description and colour normalised before they are stored,
  # so that stray whitespace and mixed-case hex colours don't create
  # near-duplicate or invalid-looking tree nodes.
  #
  # Acceptance criteria:
  # - Each row: what is written, and what is stored or the field refused.
  # - A description of blanks alone is none.
  test "a category's name, description and colour are normalised, a colour that is none refused" do
    for {written, expected} <- [
          {%{name: "  Equities  "}, %{name: "Equities"}},
          {%{description: "  Long-term holdings  "}, %{description: "Long-term holdings"}},
          {%{description: "   "}, %{description: nil}},
          {%{color: "  #AABBCC  "}, %{color: "#aabbcc"}},
          {%{color: "red"}, {:refused, [:color]}}
        ] do
      attrs = Map.merge(%{name: "Core", classification_id: 1}, written)
      changeset = Category.changeset(%Category{}, attrs)
      assert {written, stored(changeset, Map.keys(written))} == {written, expected}
    end
  end

  # The one write a built-in category takes has a changeset of its own.
  test "a recolouring normalises and refuses a colour the same way" do
    for {written, expected} <- [
          {"  #FF8800 ", %{color: "#ff8800"}},
          {"red", {:refused, [:color]}}
        ] do
      changeset = Category.color_changeset(%Category{color: "#123abc"}, written)
      assert {written, stored(changeset, [:color])} == {written, expected}
    end
  end

  # User story (security review 2026-10-12, H31):
  # As the operator or the agent ordering classifications and categories,
  # I want a position the int4 column cannot hold refused as a field error,
  # so that no route and no page meets a failed write.
  test "a position is refused past either end of its column, and both ends are taken" do
    classification =
      &Classification.changeset(%Classification{}, %{name: "Strategy", position: &1})

    category =
      &Category.changeset(%Category{}, %{name: "Core", classification_id: 1, position: &1})

    for {what, changeset} <- [{"a classification", classification}, {"a category", category}],
        {position, expected} <- [
          {2_147_483_647, %{position: 2_147_483_647}},
          {2_147_483_648, {:refused, [:position]}},
          {-2_147_483_648, %{position: -2_147_483_648}},
          {-2_147_483_649, {:refused, [:position]}}
        ] do
      assert {what, position, stored(changeset.(position), [:position])} ==
               {what, position, expected}
    end
  end
end
