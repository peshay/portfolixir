defmodule Portfolixir.Tax.ConsistencyTest do
  # The engine is pure (AR-2): the statement, the year's law, the other
  # statements and the orders are arguments. No table here needs a database.
  use ExUnit.Case, async: true

  import Portfolixir.Assertions, only: [digits: 1]

  alias Portfolixir.Tax.Consistency
  alias Portfolixir.Tax.Parameters
  alias Portfolixir.Tax.StatementSnapshot

  # ADR-0031's worked example: e = 12,000.00 - 1,000.00 = 11,000.00, q = 200.00.
  # Without church tax the withheld tax is (11,000.00 - 4 x 200.00) / 4 =
  # 2,550.00 and the Soli 5.5 % of it, 140.25.
  @statement %{
    taxable_income: "12000.00",
    allowance_granted: "1000.00",
    allowance_used: "1000.00",
    withholding_tax_credited: "200.00",
    church_tax_rate: "0",
    capital_gains_tax_withheld: "2550.00",
    solidarity_surcharge_withheld: "140.25",
    church_tax_withheld: "0"
  }

  # At 9 % church tax the same base gives 10,200.00 / 4.09 = 2,493.8875.., to the
  # cent 2,493.89, a Soli of 137.16 and a church tax of 224.45.
  @with_church_tax %{
    church_tax_rate: "0.09",
    capital_gains_tax_withheld: "2493.89",
    solidarity_surcharge_withheld: "137.16",
    church_tax_withheld: "224.45"
  }

  # 6,000.00 of income with 400.00 of the allowance used: withheld is 1,400.00.
  @lower_figures %{
    taxable_income: "6000.00",
    allowance_used: "400.00",
    withholding_tax_credited: "0",
    capital_gains_tax_withheld: "1400.00",
    solidarity_surcharge_withheld: "77.00"
  }

  # The statement of 31 December 2025, with other `figures`.
  defp statement(figures \\ %{}, as_of \\ ~D[2025-12-31]) do
    amounts = @statement |> Map.merge(figures) |> Map.new(fn {k, v} -> {k, Decimal.new(v)} end)

    struct!(
      %StatementSnapshot{
        institution: "Example Bank",
        holder: "Owner",
        tax_year: 2025,
        as_of: as_of
      },
      amounts
    )
  end

  defp order(amount), do: %{amount_granted: Decimal.new(amount)}

  defp law(soli \\ "0.055", single \\ "1000.00") do
    %Parameters{
      jurisdiction: "DE",
      tax_year: 2025,
      capital_gains_tax_rate: Decimal.new("0.25"),
      solidarity_surcharge_rate: Decimal.new(soli),
      saver_allowance_single: Decimal.new(single),
      saver_allowance_joint: Decimal.new("2000.00")
    }
  end

  # The law of 2025, no other statement, no order, a single assessment.
  defp evaluate(statement, context \\ %{}) do
    Consistency.evaluate(
      statement,
      Map.merge(
        %{
          parameters: law(),
          earlier_snapshots: [],
          allowance_order: nil,
          holder_orders: [],
          assessment_type: "single"
        },
        context
      )
    )
  end

  # A finding as its code, its field, the recorded, the expected figure, the gap.
  defp read(findings) do
    for finding <- findings,
        do:
          {finding.code, finding.field, digits(finding.recorded), digits(finding.expected),
           digits(finding.gap)}
  end

  # User story (2026-07-25, ADR-0031, story 19.4):
  # As a local portfolio maintainer,
  # I want a transposed digit or a stale statement to surface when I record it,
  # so that a wrong number does not sit in the app looking correct.
  #
  # Acceptance criteria:
  # - The withheld KESt, Soli and KiSt are reconstructed via (e - 4q)/(4 + k),
  #   x 5.5 % and x k; a disagreement outside max(1.00, 0.05 % of the expected
  #   figure) is reported, one finding a tax.
  #   The floor decides below an expected 2,000.00, the share above it.
  # - The band is there because withholding is rounded to cents on every
  #   settlement: a year of them drifts, a transposed digit does not fit in.
  # - The expected figure is rounded to cents before it is compared.
  # - A bank without a configured order gives no finding: orders are optional,
  #   and an advisory on every statement would be ignored.
  test "the withheld taxes are held against the formula, within the band" do
    large = %{taxable_income: "103000.00", solidarity_surcharge_withheld: "1392.05"}

    rows = [
      {"as printed, and no order is no divergence", %{}, []},
      {"church tax in the divisor", @with_church_tax, []},
      {"a transposed digit in the withheld tax", %{capital_gains_tax_withheld: "5250.00"},
       [
         {:c3, :capital_gains_tax_withheld, "5250", "2550", "2700"},
         {:c4, :solidarity_surcharge_withheld, "140.25", "288.75", "148.5"}
       ]},
      {"1.00 beside a small tax", %{@lower_figures | capital_gains_tax_withheld: "1401.00"}, []},
      {"1.01 beside it", %{@lower_figures | capital_gains_tax_withheld: "1401.01"},
       [{:c3, :capital_gains_tax_withheld, "1401.01", "1400", "1.01"}]},
      # 5,600.00 / 4.09 is 1,369.1931.., to the cent 1,369.19.
      {"1.00 beside a small tax rounded to the cent",
       Map.merge(@lower_figures, %{
         church_tax_rate: "0.09",
         capital_gains_tax_withheld: "1368.19",
         solidarity_surcharge_withheld: "75.25",
         church_tax_withheld: "123.14"
       }), []},
      {"0.05 % of a large tax beside it", Map.put(large, :capital_gains_tax_withheld, "25312.65"),
       []},
      {"a cent more", Map.put(large, :capital_gains_tax_withheld, "25312.66"),
       [{:c3, :capital_gains_tax_withheld, "25312.66", "25300", "12.66"}]},
      {"a Soli and a church tax that do not fit",
       %{
         @with_church_tax
         | solidarity_surcharge_withheld: "500.00",
           church_tax_withheld: "500.00"
       },
       [
         {:c4, :solidarity_surcharge_withheld, "500", "137.16", "362.84"},
         {:c5, :church_tax_withheld, "500", "224.45", "275.55"}
       ]},
      {"more foreign tax credited than the income bears",
       %{
         taxable_income: "1100.00",
         capital_gains_tax_withheld: "0",
         solidarity_surcharge_withheld: "0"
       }, []}
    ]

    assert for({row, figures, _findings} <- rows, do: {row, read(evaluate(statement(figures)))}) ==
             for({row, _figures, findings} <- rows, do: {row, findings})
  end

  # C6 catches "recorded the wrong year's statement": the figures count from the
  # start of the year, so a later statement never reports less.
  test "a statement is held against the highest earlier one, not against a later one" do
    june = statement(%{}, ~D[2025-06-30])
    march = statement(@lower_figures, ~D[2025-03-31])

    rows = [
      {"lower figures than an earlier statement", statement(@lower_figures), [june],
       [
         {:c6, :capital_gains_tax_withheld, "1400", "2550", "1150"},
         {:c6, :allowance_used, "400", "1000", "600"}
       ]},
      {"the highest of two earlier ones counts", statement(@lower_figures), [march, june, march],
       [
         {:c6, :capital_gains_tax_withheld, "1400", "2550", "1150"},
         {:c6, :allowance_used, "400", "1000", "600"}
       ]},
      {"the same figures as an earlier statement", statement(), [june], []},
      {"lower figures than a later statement", march, [june], []}
    ]

    assert for(
             {row, statement, others, _findings} <- rows,
             do: {row, read(evaluate(statement, %{earlier_snapshots: others}))}
           ) == for({row, _statement, _others, findings} <- rows, do: {row, findings})
  end

  # C7: the instruction never landed at the bank, or the configuration is stale.
  test "the granted allowance is held against the bank's configured order" do
    assert for(
             granted <- ["801.00", "1000.00"],
             do: {granted, read(evaluate(statement(), %{allowance_order: order(granted)}))}
           ) == [
             {"801.00", [{:c7, :allowance_granted, "1000", "801", "199"}]},
             {"1000.00", []}
           ]
  end

  # C8: orders above the year's allowance are the taxpayer's to correct with the
  # banks; the app states it.
  test "the configured orders are held against the allowance of the assessment" do
    rows = [
      {"single", ["600.00", "400.00"], []},
      {"single", ["800.00", "400.00"], [{:c8, :allowance_granted, "1200", "1000", "200"}]},
      {"joint", ["800.00", "400.00"], []},
      {"joint", ["1800.00", "400.00"], [{:c8, :allowance_granted, "2200", "2000", "200"}]}
    ]

    assert for(
             {assessment, orders, _findings} <- rows,
             context = %{assessment_type: assessment, holder_orders: Enum.map(orders, &order/1)},
             do: {assessment, orders, read(evaluate(statement(), context))}
           ) == rows
  end

  # AR-2: the engine takes the year's law as an argument and hardcodes nothing.
  test "the Soli and the allowance are the year's own, and nothing is guessed without them" do
    # 4 % of the 2,550.00 withheld.
    statement = statement(%{solidarity_surcharge_withheld: "102.00"})
    orders = [order("1200.00")]

    rows = [
      {"the law of 2025", law(),
       [
         {:c4, :solidarity_surcharge_withheld, "102", "140.25", "38.25"},
         {:c8, :allowance_granted, "1200", "1000", "200"}
       ]},
      {"a Soli of 4 % and an allowance of 1,200.00", law("0.04", "1200.00"), []},
      {"no law stored for the year", nil, []}
    ]

    assert for(
             {row, law, _findings} <- rows,
             do: {row, read(evaluate(statement, %{parameters: law, holder_orders: orders}))}
           ) == for({row, _law, findings} <- rows, do: {row, findings})
  end

  # No advisory blocks a save, and none proposes a corrected value.
  test "a finding is an advisory that says which two figures disagree and by how much" do
    assert [finding] = evaluate(statement(), %{allowance_order: order("801.00")})

    assert Map.from_struct(finding) == %{
             code: :c7,
             severity: :advisory,
             field: :allowance_granted,
             recorded: Decimal.new("1000.00"),
             expected: Decimal.new("801.00"),
             gap: Decimal.new("199.00")
           }
  end
end
