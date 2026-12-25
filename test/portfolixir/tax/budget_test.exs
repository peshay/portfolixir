defmodule Portfolixir.Tax.BudgetTest do
  use Portfolixir.DataCase, async: true

  import Portfolixir.Assertions, only: [digits: 1]
  import Portfolixir.TaxFixtures, only: [allowance_order!: 4]

  alias Portfolixir.Actor
  alias Portfolixir.Tax
  alias Portfolixir.Tax.Budget

  # User story (2026-07-25, ADR-0031 §5, stories 19.4/19.5):
  # As a local portfolio maintainer,
  # I want the tax-free trim budget stated with its as-of date and its coverage,
  # so that I size a trim on a number whose age and completeness I can see.
  #
  # Acceptance criteria:
  # - allowance_remaining = granted - used; trim budget = equity loss pot +
  #   general loss pot + allowance_remaining: section 20(6) EStG restricts
  #   only losses from shares, so the general pot offsets a gain from shares
  #   too (ADR-0031, amendment of 2026-12-24).
  # - The general pot counts in full, whatever the other two parts are.
  # - The figure is marked stale once a later day exists in which investment
  #   income can have landed.
  # - The roll-up states which institutions it covers and marks itself
  #   incomplete when a configured allowance order has no snapshot.
  # - Findings are computed at read time and never block a write.

  # A statement is one row per bank, taxpayer and day, an order one per bank,
  # taxpayer and year, whoever's test writes it: the banks here are this file's
  # own, so that no other test waits for its rows (#1047).
  defp record(institution, overrides) do
    attrs =
      Map.merge(
        %{
          institution: institution,
          holder: "Owner",
          tax_year: 2025,
          as_of: ~D[2025-12-31],
          taxable_income: Decimal.new("0"),
          allowance_granted: Decimal.new("0"),
          allowance_used: Decimal.new("0"),
          loss_pot_equities: Decimal.new("0")
        },
        overrides
      )

    {:ok, snapshot} = Tax.create_snapshot(Actor.owner_ui(), attrs, today: ~D[2026-01-15])
    snapshot
  end

  test "the trim budget is both loss pots plus the remaining allowance" do
    # row, {granted, used, equity pot, general pot}, {remaining, budget}
    rows = [
      {"the decision's example", {"1000.00", "0", "0", "300.00"}, {"1000", "1300"}},
      {"an equity pot alone", {"1000.00", "400.00", "2500.00", "0"}, {"600", "3100"}},
      {"all three parts", {"1000.00", "400.00", "2500.00", "120.50"}, {"600", "3220.5"}},
      {"no allowance left", {"1000.00", "1000.00", "0", "300.00"}, {"0", "300"}},
      {"nothing recorded", {"0", "0", "0", "0"}, {"0", "0"}}
    ]

    found =
      for {{row, {granted, used, equities, other}, _figures}, index} <- Enum.with_index(rows) do
        statement =
          record("Budget Bank", %{
            as_of: Date.add(~D[2025-12-01], index),
            allowance_granted: granted,
            allowance_used: used,
            loss_pot_equities: equities,
            loss_pot_other: other
          })

        {row,
         {digits(Budget.allowance_remaining(statement)),
          digits(Budget.tax_free_trim_budget(statement))}}
      end

    assert found == for({row, _parts, figures} <- rows, do: {row, figures})
  end

  # The allowance is consumed chronologically by dividends and interest, so it
  # decays with no action by the maintainer.
  test "the figure is stale as soon as a later day exists" do
    snapshot = record("Budget Bank", %{})

    refute Budget.stale?(snapshot, ~D[2025-12-31])
    assert Budget.stale?(snapshot, ~D[2026-01-01])
  end

  test "the roll-up sums the latest statement per institution and names its coverage" do
    record("Budget North", %{
      as_of: ~D[2025-06-30],
      allowance_granted: Decimal.new("500.00"),
      loss_pot_equities: Decimal.new("100.00"),
      loss_pot_other: Decimal.new("40.00")
    })

    record("Budget North", %{
      as_of: ~D[2025-12-31],
      allowance_granted: Decimal.new("500.00"),
      allowance_used: Decimal.new("200.00"),
      loss_pot_equities: Decimal.new("1000.00"),
      loss_pot_other: Decimal.new("30.00")
    })

    record("Budget South", %{
      as_of: ~D[2025-11-30],
      allowance_granted: Decimal.new("500.00"),
      allowance_used: Decimal.new("500.00"),
      loss_pot_equities: Decimal.new("250.00"),
      loss_pot_other: Decimal.new("20.00")
    })

    summary = Tax.holder_summary("Owner", 2025)

    assert summary.institutions == ["Budget North", "Budget South"]
    # Only the latest per institution: Budget North's June row does not double-count.
    assert Decimal.equal?(summary.loss_pot_equities, Decimal.new("1250.00"))
    assert Decimal.equal?(summary.loss_pot_other, Decimal.new("50.00"))
    assert Decimal.equal?(summary.allowance_remaining, Decimal.new("300.00"))
    assert Decimal.equal?(summary.tax_free_trim_budget, Decimal.new("1600.00"))
    assert Decimal.equal?(summary.allowance_ceiling, Decimal.new("1000.00"))

    # As current as its OLDEST component, not its newest.
    assert summary.as_of == ~D[2025-11-30]
    assert summary.complete?
    assert summary.missing_institutions == []
  end

  test "a configured order without a snapshot marks the roll-up incomplete" do
    record("Budget North", %{loss_pot_equities: Decimal.new("1000.00")})

    allowance_order!("Owner", "Budget South", 2025, "500.00")

    summary = Tax.holder_summary("Owner", 2025)

    refute summary.complete?
    assert summary.missing_institutions == ["Budget South"]
  end

  test "an empty year rolls up to zero rather than to nothing" do
    summary = Tax.holder_summary("Owner", 2025)

    assert summary.institutions == []
    assert summary.as_of == nil
    assert Decimal.equal?(summary.tax_free_trim_budget, Decimal.new("0"))
    assert summary.complete?
  end

  # User story:
  # As the operator who is assessed alone in one year and jointly in another,
  # I want my allowance measured by the ceiling that was mine then,
  # so that no joint allowance is called too high and no single one passes.
  #
  # Acceptance criteria (ADR-0031 §4 C8, §5):
  # - The profile in force on a statement's date says whether the single or the
  #   joint ceiling holds its orders; without a profile it is the single one.
  # - The roll-up's ceiling is the one on the newest statement's date.
  # - The ceilings are those of the statement's year.
  test "the ceiling is the one of the assessment on the statement's date and of its year" do
    # Orders of 1,200.00 and 600.00 beside a statement of 30 November and one of
    # 31 December: the ceiling rolled up, and what each statement is told.
    rows = [
      {"no profile", "Owner", 2025, nil, "1000", [c8: "1000"], [c8: "1000"]},
      {"jointly since the year before", "Guest", 2025, ~D[2024-01-20], "2000", [], []},
      {"jointly since December", "Family", 2025, ~D[2025-12-01], "2000", [c8: "1000"], []},
      {"jointly after both statements", "Friend", 2025, ~D[2026-01-01], "1000", [c8: "1000"],
       [c8: "1000"]},
      {"jointly in a year of lower ceilings", "Neighbour", 2022, ~D[2021-01-20], "1602",
       [c8: "1602"], [c8: "1602"]}
    ]

    found =
      for {row, holder, year, jointly_from, _ceiling, _november, _december} <- rows do
        if jointly_from do
          profile = %{holder: holder, valid_from: jointly_from, assessment_type: "joint"}
          {:ok, _profile} = Tax.create_profile(Actor.owner_ui(), profile)
        end

        [november, december] =
          for {bank, as_of, granted} <- [
                {"Budget North", Date.new!(year, 11, 30), "1200.00"},
                {"Budget South", Date.new!(year, 12, 31), "600.00"}
              ] do
            allowance_order!(holder, bank, year, granted)
            figures = %{holder: holder, tax_year: year, as_of: as_of, allowance_granted: granted}
            record(bank, figures)
          end

        {row, digits(Tax.holder_summary(holder, year).allowance_ceiling), told(november),
         told(december)}
      end

    assert found ==
             for(
               {row, _holder, _year, _from, ceiling, november, december} <- rows,
               do: {row, ceiling, november, december}
             )
  end

  # Each finding with the figure it expects.
  defp told(statement),
    do: for(finding <- Tax.findings_for(statement), do: {finding.code, digits(finding.expected)})

  # User story:
  # As the operator reading what does not add up on a statement,
  # I want it checked against everything stored for its taxpayer and year,
  # so that a contradiction with my other records shows on it.
  #
  # Acceptance criteria:
  # - The year's stored law, the institution's earlier statement, the allowance
  #   orders of the year and the profile in force on the statement's date all
  #   reach the check: each gives a finding with the figure it expects.
  # - The institution's order counts as its own under another spelling; one of
  #   another bank, taxpayer or year does not.
  # - An earlier statement is one of the same bank, taxpayer and year: another
  #   one is not held against it, however much it withheld.
  test "a statement is checked against the law, the earlier statement, the orders and the profile" do
    # Assessed jointly, so the orders may total 2,000.00.
    {:ok, _profile} =
      Tax.create_profile(Actor.owner_ui(), %{
        holder: "Owner",
        valid_from: ~D[2024-01-19],
        church_tax_liable: true,
        church_tax_rate: "0.09",
        assessment_type: "joint"
      })

    # The bank's own order comes last, after another bank's, taxpayer's and year's.
    allowance_order!("Owner", "Budget Savings", 2025, "1400.00")
    allowance_order!("Guest", "Budget Bank", 2025, "700.00")
    allowance_order!("Owner", "Budget Bank", 2026, "900.00")
    allowance_order!("Owner", "budget bank", 2025, "801.00")

    june = %{as_of: ~D[2025-06-30], capital_gains_tax_withheld: "2600.00"}
    record("Budget Bank", june)

    # The year before, another bank and another taxpayer: none is an earlier
    # statement of this one.
    record("Budget Bank", %{
      tax_year: 2024,
      as_of: ~D[2024-12-31],
      capital_gains_tax_withheld: "3000.00"
    })

    record("Budget Savings", %{june | capital_gains_tax_withheld: "3100.00"})

    guest = %{holder: "Guest", capital_gains_tax_withheld: "3200.00"}
    record("Budget Bank", Map.merge(june, guest))

    # (11,000.00 - 4 x 200.00) / 4.09 is 2,493.89: the recorded tax is right, and
    # 5.5 % and 9 % of it are not the 55.00 and the 500.00 beside it.
    statement =
      record("Budget Bank", %{
        taxable_income: "12000.00",
        allowance_granted: "1000.00",
        allowance_used: "1000.00",
        withholding_tax_credited: "200.00",
        capital_gains_tax_withheld: "2493.89",
        solidarity_surcharge_withheld: "55.00",
        church_tax_withheld: "500.00"
      })

    assert for(
             finding <- Tax.findings_for(statement),
             do: {finding.code, digits(finding.recorded), digits(finding.expected)}
           ) == [
             {:c4, "55", "137.16"},
             {:c5, "500", "224.45"},
             {:c6, "2493.89", "2600"},
             {:c7, "1000", "801"},
             {:c8, "2201", "2000"}
           ]
  end
end
