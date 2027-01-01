defmodule Portfolixir.Portfolios.CompositionTest do
  # The rule of a valuation's composition, over positions as the valuation
  # builds them. That the valuation of a view answers it, over stored
  # bookings, is view_valuation_test.exs.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [digits: 1, digits: 2]

  alias Portfolixir.Portfolios.Composition

  # {class, security, value}: a position; its value nil where nothing prices it.
  defp positions(rows) do
    for {class, security_id, value} <- rows do
      %{
        asset_class: class,
        security_id: security_id,
        valued: value != nil,
        market_value: value && Decimal.new(value)
      }
    end
  end

  defp composition(rows, cash) do
    cash = Decimal.new(cash)

    total =
      for %{market_value: %Decimal{} = value} <- positions(rows),
          reduce: cash,
          do: (sum -> Decimal.add(sum, value))

    Composition.by_asset_class(positions(rows), cash, total)
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 2):
  # As the operator who asks what the wealth consists of,
  # I want each asset class's value and its share of the total, and the cash
  # as one more part,
  # so that the parts are of one whole and I need no second figure to read them.
  #
  # Acceptance criteria:
  # - The largest class comes first, of two equal ones the first by its code;
  #   positions without a class are a part of their own, after its equals.
  # - A security in two depots is one position.
  # - A part below zero keeps its sign, the cash as well as a class, and the
  #   others keep their shares of the same total.
  # - A position without a value is counted, in a class of its own or beside
  #   others, and stands in no part.
  # - Where the total is not above zero there is no share, and the values stay.
  test "the parts are the classes' values, the largest first, and the cash" do
    rows = [
      {"classes, and one security in two depots",
       [{"etf", 1, "30"}, {"equity", 2, "20"}, {"etf", 1, "10"}, {"etf", 3, "20"}], "20",
       [{"etf", "60", "0.6", 2}, {"equity", "20", "0.2", 1}], {"20", "0.2"}, 0},
      {"equal classes, one of none",
       [{nil, 1, "25"}, {"fund", 2, "25"}, {"bond", 3, "25"}, {"etf", 4, "25"}], "0",
       [
         {"bond", "25", "0.25", 1},
         {"etf", "25", "0.25", 1},
         {"fund", "25", "0.25", 1},
         {nil, "25", "0.25", 1}
       ], {"0", "0"}, 0},
      {"an account below zero", [{"etf", 1, "75"}, {"equity", 2, "50"}], "-25",
       [{"etf", "75", "0.75", 1}, {"equity", "50", "0.5", 1}], {"-25", "-0.25"}, 0},
      {"a class below zero", [{"warrant", 1, "-20"}, {"etf", 2, "70"}], "50",
       [{"etf", "70", "0.7", 1}, {"warrant", "-20", "-0.2", 1}], {"50", "0.5"}, 0},
      {"positions without a value",
       [{"etf", 1, "50"}, {"etf", 2, nil}, {"crypto", 3, nil}, {"crypto", 3, nil}], "50",
       [{"etf", "50", "0.5", 1}], {"50", "0.5"}, 2},
      {"cash alone", [], "40", [], {"40", "1"}, 0},
      {"nothing", [], "0", [], {"0", nil}, 0},
      {"a total of zero", [{"etf", 1, "30"}], "-30", [{"etf", "30", nil, 1}], {"-30", nil}, 0},
      {"a total below zero", [{"etf", 1, "30"}], "-50", [{"etf", "30", nil, 1}], {"-50", nil}, 0}
    ]

    for {name, held, cash_total, classes, cash, unvalued} <- rows do
      answer = composition(held, cash_total)

      shown =
        for part <- answer.classes,
            do: {part.asset_class, digits(part.value), digits(part.share), part.position_count}

      assert {name, shown} == {name, classes}
      assert {name, {digits(answer.cash.value), digits(answer.cash.share)}} == {name, cash}
      assert {name, answer.unvalued_position_count} == {name, unvalued}
    end
  end

  # User story (AGENTS.md, Hard Rules):
  # As the agent that quotes a share,
  # I want shares that do not end to be the parts of one whole all the same,
  # so that they add up when I add them.
  #
  # Acceptance criteria:
  # - Three thirds add up to one, to twenty places.
  test "shares that do not end add up to the whole" do
    answer = composition([{"etf", 1, "1"}, {"fund", 2, "1"}], "1")

    shares = [answer.cash.share | Enum.map(answer.classes, & &1.share)]
    assert Enum.map(shares, &digits(&1, 6)) == ~w(0.333333 0.333333 0.333333)
    assert shares |> Enum.reduce(&Decimal.add/2) |> digits(20) == "1"
  end

  # User story (ADR-0062, amendment of 2026-12-31, point 1):
  # As the operator who reads the composition on a small tile,
  # I want its largest classes and the others as one sum that says how many
  # they are,
  # so that nothing is left out unsaid and the parts still add up.
  #
  # Acceptance criteria:
  # - One class more than asked for is listed itself: a line for one class
  #   takes the room the class would.
  # - From two on the others are one part, their values and their shares
  #   summed, a class below zero with its sign.
  # - Without shares the others have none.
  test "the largest classes, and the others as one part" do
    classes =
      &composition(
        for({class, i} <- Enum.with_index(&1), do: {elem(class, 0), i, elem(class, 1)}),
        &2
      ).classes

    five = [{"etf", "40"}, {"equity", "30"}, {"fund", "20"}, {"bond", "10"}, {"warrant", "-5"}]

    rows = [
      {"fewer than asked for", Enum.take(five, 2), "30", ~w(etf equity), nil},
      {"one more than asked for", Enum.take(five, 4), "0", ~w(etf equity fund bond), nil},
      {"two more, one of them below zero", five, "5", ~w(etf equity fund), {2, "5", "0.05"}},
      {"without shares", five, "-95", ~w(etf equity fund), {2, "5", nil}}
    ]

    for {name, held, cash, listed, others} <- rows do
      {largest, rest} = Composition.largest(classes.(held, cash), 3)
      assert {name, Enum.map(largest, & &1.asset_class)} == {name, listed}

      rest = rest && {rest.class_count, digits(rest.value), rest.share && digits(rest.share)}
      assert {name, rest} == {name, others}
    end
  end

  # User story (Sprint 46 W1; board ux-design-2027-01-01-sprint46/01 ①):
  # As the operator who reads the classes one under the other,
  # I want the securities as their sum, its amount and its share,
  # so that I see what is invested and what is cash.
  #
  # Acceptance criteria:
  # - The values and the shares of the classes summed, one below zero too.
  # - Nothing held is nothing, a share of zero where there is a total, and
  #   none where no part has one.
  test "the securities are the classes' sum" do
    for {held, cash, value, share} <- [
          {[{"etf", 1, "70"}, {"warrant", 2, "-20"}], "50", "50", "0.5"},
          {[], "40", "0", "0"},
          {[{"etf", 1, "30"}], "-30", "30", nil},
          {[], "0", "0", nil}
        ] do
      sum = held |> composition(cash) |> Composition.securities()
      assert {held, digits(sum.value), digits(sum.share)} == {held, value, share}
    end
  end
end
