defmodule Portfolixir.Tax.StalenessTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, book_cash!: 4, book_cash!: 5, buy!: 3, create_security!: 0]

  alias Portfolixir.Clock
  alias Portfolixir.Tax

  # User story (issue #667):
  # As the operating LLM agent (and the operator reading the tax page),
  # I want the staleness of a recorded tax statement judged by age AND by
  # tax-relevant activity booked since its as_of,
  # so that a fresh statement is not flagged as noise and a statement
  # invalidated by yesterday's dividend is flagged immediately.
  #
  # Acceptance criteria:
  # - A recent as_of with no tax-relevant bookings since: no warning.
  # - A tax-relevant booking (dividend/interest/sell/tax/tax_refund) dated
  #   after as_of triggers the activity warning; a buy does not.
  # - An as_of older than the age threshold triggers the age warning even
  #   with no activity.
  # - The assessment states its own computation basis: the counted kinds,
  #   the window, the threshold, and that bookings are not attributed to an
  #   institution or tax year.
  test "a recent statement carries no warning after a buy, and states what was counted" do
    buy!(base_world(), create_security!(), date: ~D[2026-08-12])

    assert {%{basis: basis}, assessment} =
             ~D[2026-08-10] |> Tax.staleness(~D[2026-08-14]) |> Map.split([:basis])

    assert assessment == %{
             as_of: ~D[2026-08-10],
             today: ~D[2026-08-14],
             age_days: 4,
             age_threshold_days: 90,
             age_warning: false,
             activity_kinds: ["sell", "dividend", "interest", "tax", "tax_refund"],
             activity_since_count: 0,
             activity_warning: false,
             warning: false
           }

    assert basis =~ "strictly after"
    assert basis =~ "not attributed"
  end

  test "a tax-relevant booking after as_of triggers the activity warning" do
    world = base_world()
    book_cash!(world, "dividend", "50.00", ~D[2026-08-12], security_id: create_security!().id)
    book_cash!(world, "tax_refund", "50.00", ~D[2026-08-13])
    # On as_of itself: the statement holds it.
    book_cash!(world, "interest", "50.00", ~D[2026-08-10])

    assert %{
             activity_since_count: 2,
             activity_warning: true,
             warning: true,
             age_warning: false
           } = Tax.staleness(~D[2026-08-10], ~D[2026-08-14])
  end

  # User story (#1509, R-093):
  # As the operator reading the tax page (and the agent reading the tax
  # snapshot),
  # I want the staleness assessment's activity count to stop at the day it
  # assesses, by default today,
  # so that a dividend dated ahead does not flag a statement before it is
  # paid.
  test "a booking dated after the assessed day counts only from its day" do
    as_of = Date.add(Clock.today(), -10)
    paid_on = Date.add(Clock.today(), 30)

    book_cash!(base_world(), "dividend", "50.00", paid_on, security_id: create_security!().id)

    staleness = Tax.staleness(as_of)
    assert {staleness.activity_since_count, staleness.activity_warning} == {0, false}
    assert Tax.staleness(as_of, paid_on).activity_since_count == 1
  end

  test "a statement older than 90 days warns by age alone" do
    as_of = ~D[2026-01-01]

    for {today, age, warned} <- [{~D[2026-04-01], 90, false}, {~D[2026-04-02], 91, true}] do
      staleness = Tax.staleness(as_of, today)

      assert {staleness.age_days, staleness.age_warning, staleness.warning} ==
               {age, warned, warned}
    end
  end

  test "without a statement there is nothing to assess" do
    assert Tax.staleness(nil, ~D[2026-08-14]) == nil
  end
end
