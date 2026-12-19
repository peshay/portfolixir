defmodule PortfolixirWeb.Dashboard.Widgets.TaxStatements do
  @moduledoc """
  The section widget „Erfasste Abrechnungen“ `tax_statements` (Sprint 42
  T2; ADR-0062's amendment of 2026-12-13, point 2, and of 2026-12-17,
  point 3; board `ux-design-2026-12-13-sprint41/03` A and board
  `ux-design-2026-12-17-sprint42/01` ③): the recorded statements of the
  tab „Steuern“, moved here from `PortfolixirWeb.TaxLive` so that one
  code path draws the list on the page (`list/1`, under the page's head,
  its forms and its row menus) and on a dashboard (`widget/1`).

  Its rows are `Portfolixir.Tax.list_snapshots/1` for a taxpayer and a
  tax year, newest statement date first, the list `GET
  /api/v1/tax/statement_snapshots?holder=&tax_year=` answers, each with
  its consistency findings (`Tax.findings_for/1`): the institution, the
  statement date, its source, the figures in five groups with the sign
  the paper prints (ADR-0031 §2: storage stays magnitudes), the
  institution's own budget and the findings as data notes.

  **The forms stay on the page** (ADR-0062's amendment of 2026-12-17,
  point 3): on a dashboard „Abrechnung erfassen →“ and
  „Freistellungsauftrag hinterlegen →“ open the page with that form open
  (`/tax?form=statement`, `/tax?form=order`) for the widget's taxpayer
  and year, and the foot's „Abrechnungen bearbeiten →“ leads to the page
  for them, where a statement is corrected and deleted from its row's
  menu and the stored allowance orders stand. A finding's remedy is the
  page's control, so on a dashboard a finding is its words alone.

  It draws one form in every width class (ADR-0062's amendment of
  2026-12-13, point 1): a statement's groups of figures stand in a grid
  of 220 px columns that lays out by the tile's own width, one column
  under it; nothing is left out and nothing scrolls sideways. The
  taxpayer and the year are the widget's own switches, as
  „Steuerfreier Verkaufsspielraum“'s (`TaxScope`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Tax
  alias Portfolixir.Tax.Budget
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.TaxScope
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # Rendered with the statement's printed sign: the loss pots and the
  # allowance-consumption figures appear as negatives on the paper even
  # though they are stored as magnitudes.
  @negative_on_paper ~w(loss_pot_equities loss_pot_other loss_carryforward_prior_years
                        allowance_used capital_gains_tax_withheld
                        solidarity_surcharge_withheld church_tax_withheld)a

  # The five groups of a statement's figures, in the page's order.
  @groups [
    [:taxable_income],
    [:allowance_granted, :allowance_used],
    [:loss_pot_equities, :loss_pot_other, :loss_carryforward_prior_years],
    [:withholding_tax_pot, :withholding_tax_credited],
    [:capital_gains_tax_withheld, :solidarity_surcharge_withheld, :church_tax_withheld]
  ]

  # -- the read -------------------------------------------------------------------

  @doc """
  The section's read for a taxpayer and a tax year on `today`: the
  statements, newest statement date first, each with its findings, and
  the taxpayers and years the switch offers. The page's list, and the
  widget's, in the dashboard's background task (no text is translated
  here).
  """
  @spec read(TaxScope.t(), Date.t()) :: map()
  def read(%{holder: holder, year: year}, %Date{} = today) do
    %{
      holder: holder,
      year: year,
      snapshots: entries(Tax.list_snapshots(holder: holder, tax_year: year)),
      holders: TaxScope.holders(holder),
      years: TaxScope.years(holder, year, today)
    }
  end

  @doc "Each statement with its consistency findings, as the list draws it."
  @spec entries([Portfolixir.Tax.StatementSnapshot.t()]) :: [map()]
  def entries(snapshots), do: Enum.map(snapshots, &%{row: &1, findings: Tax.findings_for(&1)})

  # -- the list -------------------------------------------------------------------

  attr(:entries, :list, required: true, doc: "`entries/1`: each statement with its findings")

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  slot(:row_action, doc: "the page's row menu, given the statement")
  slot(:finding_action, doc: "the page's remedy inside a finding, given {statement, finding}")

  @doc """
  The statements as a list: each one's institution, date, tax year and
  source, its figures in five groups with the paper's sign, its own
  budget, its findings as data notes and its note; „Keine Abrechnung …“
  without one.
  """
  def list(assigns) do
    assigns = assign(assigns, :groups, @groups)

    ~H"""
    <p :if={@entries == []} class="hint" data-role="statements-empty">
      <%= gettext("No statement recorded for this taxpayer and year.") %>
    </p>

    <ul :if={@entries != []} class="tax-statements" role="list">
      <li
        :for={entry <- @entries}
        class="tax-statement"
        id={@prefix <> "tax-statement-#{entry.row.id}"}
        data-role="tax-statement"
        data-statement-id={entry.row.id}
      >
        <div class="tax-statement__head">
          <h3><%= entry.row.institution %></h3>
          <span class="hint">
            <%= Format.date(entry.row.as_of) %>
            · <%= gettext("Tax year %{year}", year: entry.row.tax_year) %>
            · <.statement_source row={entry.row} />
          </span>
          <%= render_slot(@row_action, entry.row) %>
        </div>

        <dl class="tax-statement__figures">
          <div :for={fields <- @groups} data-fields={Enum.join(fields, " ")}>
            <dt><%= group_label(fields) %></dt>
            <dd><%= PrivacyMode.html(printed_group(entry.row, fields)) %></dd>
          </div>
        </dl>

        <p class="summary-basis" data-role="statement-budget">
          <%= PrivacyMode.html(gettext("Tax-free trim budget at this institution: %{value}.",
            value: Format.money(Budget.tax_free_trim_budget(entry.row))
          )) %>
        </p>

        <%!-- Each consistency finding is a data note with the check
             control inside (UX-DR17); one status region per row. It
             clamps, the control in its actions below the cut (I1,
             board ux-design-2026-11-03-sprint23-i1 ③). On a dashboard
             the control is the page's, so the note is its words. --%>
        <div :if={entry.findings != []} class="tax-statement__notes" role="status">
          <AppShell.data_note
            :for={{finding, index} <- Enum.with_index(entry.findings)}
            severity={:attention}
            id={@prefix <> "tax-statement-#{entry.row.id}-finding-#{index}"}
            clamp
            data-role="statement-finding"
          >
            <%= PrivacyMode.html(finding_text(finding)) %>
            <:actions :if={@finding_action != []}>
              <%= render_slot(@finding_action, {entry.row, finding}) %>
            </:actions>
          </AppShell.data_note>
        </div>

        <p :if={entry.row.note} class="hint"><%= entry.row.note %></p>
      </li>
    </ul>
    """
  end

  # A group's label: a figure alone is named by its field; two or three
  # of one kind by the group's words.
  defp group_label([field]), do: field_label(field)
  defp group_label([:allowance_granted | _rest]), do: gettext("Allowance granted / used")

  defp group_label([:loss_pot_equities | _rest]),
    do: gettext("Loss pots: equities / other / carry-forward")

  defp group_label([:withholding_tax_pot | _rest]),
    do: gettext("Foreign withholding: pot / credited")

  defp group_label([:capital_gains_tax_withheld | _rest]),
    do: gettext("Withheld: capital-gains tax / solidarity surcharge / church tax")

  @doc "A statement's figure with the sign the paper prints."
  @spec printed(atom(), Decimal.t()) :: String.t()
  def printed(field, value) do
    if field in @negative_on_paper and Decimal.compare(value, 0) == :gt do
      Format.money(Decimal.negate(value))
    else
      Format.money(value)
    end
  end

  # Several figures of one kind on one line, each with its printed sign.
  defp printed_group(row, fields) do
    Enum.map_join(fields, " / ", &printed(&1, Map.fetch!(row, &1)))
  end

  @doc "The label of a statement's figure, on the list and on the page's form."
  @spec field_label(atom()) :: String.t()
  def field_label(:taxable_income), do: gettext("Taxable investment income")
  def field_label(:allowance_granted), do: gettext("Allowance granted")
  def field_label(:allowance_used), do: gettext("Allowance used")
  def field_label(:loss_pot_equities), do: gettext("Loss pot, equities")
  def field_label(:loss_pot_other), do: gettext("Loss pot, other")
  def field_label(:loss_carryforward_prior_years), do: gettext("Loss carry-forward")
  def field_label(:withholding_tax_pot), do: gettext("Foreign withholding pot")
  def field_label(:withholding_tax_credited), do: gettext("Foreign withholding credited")
  def field_label(:capital_gains_tax_withheld), do: gettext("Capital-gains tax withheld")
  def field_label(:solidarity_surcharge_withheld), do: gettext("Solidarity surcharge withheld")
  def field_label(:church_tax_withheld), do: gettext("Church tax withheld")

  # Every recorded source has a label; a raw value never reaches the row
  # (Part 4 rule 7 of the 2026-09-12 review).
  defp source_label("manual"), do: gettext("recorded manually")
  defp source_label("pdf_import"), do: gettext("from a PDF import")
  defp source_label(_other), do: gettext("recorded")

  # Fact plus remedy, impersonal and terse: what disagrees, by how much, and
  # what closes it. Never a proposed "corrected" value.
  defp finding_text(%{code: :c3} = finding) do
    gettext(
      "Withheld capital-gains tax %{recorded} against %{expected} reconstructed from the statement — gap %{gap}. Re-check the figure against the statement.",
      finding_bindings(finding)
    )
  end

  defp finding_text(%{code: :c4} = finding) do
    gettext(
      "Solidarity surcharge %{recorded} against %{expected} expected — gap %{gap}. Re-check the figure against the statement.",
      finding_bindings(finding)
    )
  end

  defp finding_text(%{code: :c5} = finding) do
    gettext(
      "Church tax %{recorded} against %{expected} expected — gap %{gap}. Re-check the figure, or the church-tax rate of the profile in force.",
      finding_bindings(finding)
    )
  end

  defp finding_text(%{code: :c6} = finding) do
    gettext(
      "%{field} %{recorded} is below the %{expected} an earlier statement of this year already reported. Year-to-date figures do not fall — check whether this is the right statement.",
      Map.put(finding_bindings(finding), :field, field_label(finding.field))
    )
  end

  defp finding_text(%{code: :c7} = finding) do
    gettext(
      "Allowance granted %{recorded} against %{expected} configured for this institution. Either the instruction never landed at the bank, or the configured order is stale.",
      finding_bindings(finding)
    )
  end

  defp finding_text(%{code: :c8} = finding) do
    gettext(
      "Configured allowance orders total %{recorded} against the %{expected} ceiling for this year — %{gap} above. Redistribute the orders with the banks.",
      finding_bindings(finding)
    )
  end

  defp finding_bindings(finding) do
    %{
      recorded: Format.money(finding.recorded),
      expected: Format.money(finding.expected),
      gap: Format.money(finding.gap)
    }
  end

  attr(:row, :map, required: true)

  # The statement head's last words (K12, T-16; board 03): the source, and
  # the agent's mark where the agent recorded the statement or corrected it
  # last. A statement the agent recorded no longer reads "recorded manually":
  # the source stays the system's (F20), but a token's write is no manual
  # transcription. The operator's own writes carry no word.
  defp statement_source(%{row: %{author: :agent, source: "manual"}} = assigns) do
    ~H"""
    <%= gettext("recorded") %><.agent_mark lead={gettext("Recorded by:")} />
    """
  end

  defp statement_source(%{row: %{author: :agent}} = assigns) do
    ~H"""
    <%= source_label(@row.source) %><.agent_mark lead={gettext("Recorded by:")} />
    """
  end

  defp statement_source(%{row: %{corrected_by: :agent}} = assigns) do
    ~H"""
    <%= source_label(@row.source) %> · <%= gettext("corrected") %><.agent_mark lead={gettext("Last corrected by:")} />
    """
  end

  defp statement_source(assigns) do
    ~H"""
    <%= source_label(@row.source) %>
    """
  end

  attr(:lead, :string, required: true, doc: "the hidden words before the mark, for a reader")

  @doc """
  Rule versions' author mark (DESIGN.md, amendment 2026-09-26, pick
  G12.1-A), reused for tax rows (K12): "Agent" after a middle dot, in the
  line's muted text, a hidden lead before it, no badge and no colour.
  """
  def agent_mark(assigns) do
    ~H"""
    <span data-role="tax-author"> · <span class="visually-hidden"><%= @lead %> </span><%= gettext("Agent") %></span>
    """
  end

  # -- the widget ---------------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:key, :string, required: true, doc: "the widget's key in the page's state, for its switch")
  attr(:scope, :map, required: true, doc: "the widget's taxpayer and year, `TaxScope.t()`")
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")

  attr(:kept, :map,
    default: nil,
    doc:
      "the taxpayers and years of the answer the widget drew before, its switch's options while a switched read runs (`TaxScope.options/4`)"
  )

  @doc """
  The widget „Erfasste Abrechnungen“: the page's list in its frame, the
  taxpayer and the year switched in its head, the page's two forms and
  its corrections linked.
  """
  def widget(assigns) do
    assigns =
      assign(assigns,
        id: "dashboard-tax-statements" <> assigns.item.uid,
        holders: TaxScope.options(assigns.card, assigns.kept, :holders, assigns.scope.holder),
        years: TaxScope.options(assigns.card, assigns.kept, :years, assigns.scope.year)
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("tax_statements")}
      class="widget--single-form"
      action_href={TaxScope.path(@scope.holder, @scope.year)}
      action_label={gettext("Edit statements →")}
      action_role="tax-statements-edit"
    >
      <:info>
        <%= gettext(
          "The statements of GET /api/v1/tax/statement_snapshots for the taxpayer and tax year switched here, newest statement date first, as transcribed: each figure with the sign the statement prints, the institution's own budget and the consistency findings. A statement is recorded, corrected and deleted on the Tax page."
        ) %>
      </:info>
      <:switch>
        <TaxScope.switch
          holder={@scope.holder}
          year={@scope.year}
          holders={@holders}
          years={@years}
          item={@key}
        />
      </:switch>
      <:shared>
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="tax-statements-skeleton"></div>
        <p :if={@card == :error} class="hint" data-role="tax-statements-failed">
          <%= gettext("Couldn't load the statements.") %>
        </p>
      </:shared>
      <:scope>
        <%= gettext("Tax year %{year} · %{holder}", year: @scope.year, holder: @scope.holder) %>
      </:scope>
      <%!-- The page's two forms, opened by their address (ADR-0062's
           amendment of 2026-12-17, point 3; board 01 ③). --%>
      <p class="tax-statements__forms" data-role="tax-statements-forms">
        <a href={TaxScope.path(@scope.holder, @scope.year, :statement)} data-role="tax-record-statement"><%= gettext("Record a statement →") %></a>
        <a href={TaxScope.path(@scope.holder, @scope.year, :order)} data-role="tax-record-order"><%= gettext("Record an allowance order →") %></a>
      </p>
      <.list :if={is_map(@card)} entries={@card.snapshots} prefix={@id <> "-"} />
    </Widget.frame>
    """
  end
end
