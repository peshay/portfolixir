defmodule Portfolixir.Input.DerivedNameBoundsTest do
  # E25 S4, G17 and G24 (#889): the name bounds count Unicode code points, the
  # unit the database counts, so a name a context derives itself is cut to
  # length in them too: a duplicated plan's default name here, a seeded
  # bucket's and view's in buckets/portfolio_seed_test.exs. An import's tag is
  # checked in the same unit in buckets_test.exs.
  use Portfolixir.DataCase, async: false

  import Portfolixir.WorldFixtures, only: [base_world: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Classifications
  alias Portfolixir.Input.Text
  alias Portfolixir.Portfolios.Targets

  # One grapheme, three code points.
  @mark "e\u0301\u0301"

  defp codepoints(text), do: text |> String.codepoints() |> length()

  test "truncate/2 cuts to a code point bound without splitting a grapheme" do
    assert Text.truncate("Growth", 120) == "Growth"
    assert Text.truncate(String.duplicate(@mark, 10), 10) == String.duplicate(@mark, 3)
    assert codepoints(Text.truncate(String.duplicate(@mark, 50), 100)) == 99
    assert Text.codepoint_length(String.duplicate(@mark, 4)) == 12
  end

  # User story:
  # As an operator whose plan has a long name written with combining marks,
  # I want to duplicate the plan without typing a new name,
  # so that the default copy name never makes the duplicate fail.
  #
  # Acceptance criteria:
  # - The default copy name fits the plan-name bound in code points, and the
  #   duplicate succeeds.
  test "a duplicated plan's default name fits the bound in code points" do
    world = base_world(name: "Derived names")
    {:ok, tree} = Classifications.create_classification(Actor.owner_ui(), %{name: "Strategy"})

    {:ok, growth} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: tree.id,
        name: "Growth"
      })

    {:ok, [target]} =
      Targets.set_targets(Actor.owner_ui(), world.portfolio.id, tree.id, [
        %{"category_id" => growth.id, "target_weight" => "0.5"}
      ])

    {:ok, _renamed} =
      Targets.rename_plan(Actor.owner_ui(), target.plan_id, String.duplicate(@mark, 40))

    assert {:ok, copy} = Targets.duplicate_plan(Actor.owner_ui(), target.plan_id)
    assert codepoints(copy.name) <= 120
    assert String.starts_with?(copy.name, String.duplicate(@mark, 30))
  end
end
