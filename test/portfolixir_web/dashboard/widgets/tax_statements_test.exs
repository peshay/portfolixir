defmodule PortfolixirWeb.Dashboard.Widgets.TaxStatementsTest do
  # The list of recorded statements, drawn without a page: a statement's columns,
  # the words of its source and of its findings. Its figures are compared with the
  # route's in test/portfolixir_web/live/dashboard_tax_widgets_test.exs, the rule
  # behind a finding stands in test/portfolixir/tax/consistency_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, entries: 2, minus: 1, texts: 2]

  alias Portfolixir.Tax.Consistency.Finding
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.Dashboard.Widgets.TaxStatements

  # The list with one statement, or with one for each of a list: `fields` over
  # its plain ones.
  defp draw(fields, findings \\ []) do
    plain = %StatementSnapshot{
      id: 1,
      institution: "Harbour Bank",
      holder: "Owner",
      tax_year: 2025,
      as_of: ~D[2025-12-31]
    }

    document(
      render_component(&TaxStatements.list/1,
        entries:
          for(one <- List.wrap(fields), do: %{row: struct!(plain, one), findings: findings})
      )
    )
  end

  # User story:
  # As the operator whose agent records statements too,
  # I want a statement's source to end with who recorded it and who corrected it
  # last,
  # so that the agent's transcription is never read as mine.
  #
  # Acceptance criteria:
  # - What the agent recorded carries its mark, also after the operator
  #   corrected it, and is never said to be recorded manually.
  # - What the operator recorded names the agent's correction while that is the
  #   last one.
  # - The operator's own writes carry no mark, nor does a statement stored
  #   before a statement had an author.
  test "a statement's source says who recorded it and who corrected it last" do
    manual = "recorded manually"
    by_agent = "recorded · Recorded by: Agent"

    shown =
      for {fields, words} <- [
            {%{author: :operator}, manual},
            {%{author: :operator, corrected_by: :operator}, manual},
            {%{author: :operator, corrected_by: :agent},
             "recorded manually · corrected · Last corrected by: Agent"},
            {%{author: :agent}, by_agent},
            {%{author: :agent, corrected_by: :agent}, by_agent},
            {%{author: :agent, corrected_by: :operator}, by_agent},
            {%{author: :agent, source: "pdf_import"}, "from a PDF import · Recorded by: Agent"},
            {%{author: nil}, manual}
          ] do
        [{"Harbour Bank", said}] = entries(draw(fields), "#tax-statement")
        {fields, {said["As of"], said["Tax year"], said["Source"]}, {"2025-12-31", "2025", words}}
      end

    assert Enum.reject(shown, fn {_fields, said, expected} -> said == expected end) == []
  end

  # User story (Sprint 46 G5; board 03 ⑤):
  # As the operator holding a bank's statement against the list,
  # I want each figure under a name of its own,
  # so that I never count slashes to learn which of three is the loss pot.
  #
  # Acceptance criteria:
  # - The two loss pots, the withholding tax and the allowance used are columns,
  #   the loss pot for equities the one a phone shows; the other seven figures,
  #   the institution's own budget, the tax year and the source are the opened
  #   entry's. No cell holds two figures, and each keeps its cents.
  # - A loss pot is a balance: no figure has a loss's colour.
  # - Two statements of one institution are told apart by their day at every
  #   width; one alone stands by its name.
  test "each figure of a statement has a name of its own" do
    figures = %{
      taxable_income: Decimal.new("12000"),
      allowance_granted: Decimal.new("1000"),
      allowance_used: Decimal.new("801.5"),
      loss_pot_equities: Decimal.new("2500"),
      loss_pot_other: Decimal.new("300"),
      loss_carryforward_prior_years: Decimal.new("41"),
      withholding_tax_pot: Decimal.new("7"),
      withholding_tax_credited: Decimal.new("38"),
      capital_gains_tax_withheld: Decimal.new("2550"),
      solidarity_surcharge_withheld: Decimal.new("140.25")
    }

    drawn = draw(figures)

    assert texts(drawn, "thead th") == [
             "Institution",
             "Losses, equities EUR",
             "Losses, other EUR",
             "Withholding tax credited EUR",
             "Allowance used EUR",
             "As of"
           ]

    assert texts(drawn, "tbody td[data-lead]") == [minus("-2,500.00")]

    assert entries(drawn, "#tax-statement") == [
             {"Harbour Bank",
              %{
                "Losses, equities EUR" => minus("-2,500.00"),
                "Losses, other EUR" => minus("-300.00"),
                "Withholding tax credited EUR" => "38.00",
                "Allowance used EUR" => minus("-801.50"),
                "As of" => "2025-12-31",
                "Taxable investment income EUR" => "12,000.00",
                "Allowance granted EUR" => "1,000.00",
                "Loss carry-forward EUR" => minus("-41.00"),
                "Foreign withholding pot EUR" => "7.00",
                "Capital-gains tax withheld EUR" => minus("-2,550.00"),
                "Solidarity surcharge withheld EUR" => minus("-140.25"),
                "Church tax withheld EUR" => "0.00",
                "Tax-free trim budget EUR" => "2,998.50",
                "Tax year" => "2025",
                "Source" => "recorded manually"
              }}
           ]

    assert Floki.find(drawn, ".is-negative, .is-positive") == []
    assert texts(drawn, "th button") == ["Harbour Bank"]

    twice = draw([%{}, %{id: 2, as_of: ~D[2025-06-30]}, %{id: 3, institution: "Harbour Trust"}])

    assert texts(twice, "th button") == [
             "Harbour Bank 2025-12-31",
             "Harbour Bank 2025-06-30",
             "Harbour Trust"
           ]
  end

  # User story:
  # As the operator whose statement does not add up,
  # I want each finding to say which two figures disagree, by how much, and what
  # settles it,
  # so that I look at the right line of the paper or call the right bank.
  test "each finding states its two figures, the gap and the remedy" do
    findings = [
      {:c3, :capital_gains_tax_withheld, "5250", "2550",
       "Withheld capital-gains tax 5,250.00 against 2,550.00 reconstructed from the statement " <>
         "— gap 2,700.00. Re-check the figure against the statement."},
      {:c4, :solidarity_surcharge_withheld, "288.75", "140.25",
       "Solidarity surcharge 288.75 against 140.25 expected — gap 148.50. Re-check the figure " <>
         "against the statement."},
      {:c5, :church_tax_withheld, "500", "224.45",
       "Church tax 500.00 against 224.45 expected — gap 275.55. Re-check the figure, or the " <>
         "church-tax rate of the profile in force."},
      {:c6, :allowance_used, "400", "1000",
       "Allowance used 400.00 is below the 1,000.00 an earlier statement of this year already " <>
         "reported. Year-to-date figures do not fall — check whether this is the right statement."},
      {:c7, :allowance_granted, "1000", "801",
       "Allowance granted 1,000.00 against 801.00 configured for this institution. Either the " <>
         "instruction never landed at the bank, or the configured order is stale."},
      {:c8, :allowance_granted, "1200", "1000",
       "Configured allowance orders total 1,200.00 against the 1,000.00 ceiling for this year — " <>
         "200.00 above. Redistribute the orders with the banks."}
    ]

    drawn =
      draw(
        %{},
        for {code, field, recorded, expected, _words} <- findings do
          Finding.new(code, field, Decimal.new(recorded), Decimal.new(expected))
        end
      )

    assert texts(drawn, "[data-role='statement-finding'].data-note--attention .data-note__text") ==
             Enum.map(findings, &elem(&1, 4))
  end
end
