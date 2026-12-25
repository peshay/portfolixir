defmodule PortfolixirWeb.Dashboard.Widgets.TaxStatementsTest do
  # The list of recorded statements, drawn without a page: the words of a
  # statement's head and of its findings. Its figures are compared with the
  # route's in test/portfolixir_web/live/dashboard_tax_widgets_test.exs, the rule
  # behind a finding stands in test/portfolixir/tax/consistency_test.exs.
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest, only: [render_component: 2]
  import PortfolixirWeb.PageHelpers, only: [document: 1, text: 2, texts: 2]

  alias Portfolixir.Tax.Consistency.Finding
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.Dashboard.Widgets.TaxStatements

  # The list with one statement, `fields` over its plain ones.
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
        entries: [%{row: struct!(plain, fields), findings: findings}]
      )
    )
  end

  # User story:
  # As the operator whose agent records statements too,
  # I want a statement's head to end with who recorded it and who corrected it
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
  test "a statement's head says who recorded it and who corrected it last" do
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
        {fields, text(draw(fields), ".tax-statement__head .hint"),
         "2025-12-31 · Tax year 2025 · " <> words}
      end

    assert Enum.reject(shown, fn {_fields, head, expected} -> head == expected end) == []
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
