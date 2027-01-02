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
  statement date, its source, the figures, each under its own name with the
  sign the paper prints (ADR-0031 §2: storage stays magnitudes) and its cents,
  the institution's own budget and the findings as data notes.

  **The forms stay on the page** (ADR-0062's amendment of 2026-12-17,
  point 3): on a dashboard „Abrechnung erfassen →“ and
  „Freistellungsauftrag hinterlegen →“ open the page with that form open
  (`/tax?form=statement`, `/tax?form=order`) for the widget's taxpayer
  and year, and the foot's „Abrechnungen bearbeiten →“ leads to the page
  for them, where a statement is corrected and deleted from its opened
  entry's menu and the stored allowance orders stand. A finding's remedy is the
  page's control, so on a dashboard a finding is its words alone.

  A statement is an entry of `Figures.entries/1` (ADR-0062's third
  amendment of 2027-01-01; board `ux-design-2027-01-01-sprint46/03` ⑤): the
  four figures a budget rests on are columns from 600 px, under it the loss
  pot for equities stands beside the institution; the others stand in the
  opened entry, a name and a figure a line. A finding is no detail: it stands
  under its statement, open or not. A loss pot is a balance, so no figure has
  a gain's or a loss's colour. The taxpayer and the year are the widget's own
  switches, as „Steuerfreier Verkaufsspielraum“'s (`TaxScope`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Tax
  alias Portfolixir.Tax.Budget
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.TaxScope
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # A statement's figures are in the currency German tax is assessed in.
  @currency "EUR"

  # Rendered with the statement's printed sign: the loss pots and the
  # allowance-consumption figures appear as negatives on the paper even
  # though they are stored as magnitudes.
  @negative_on_paper ~w(loss_pot_equities loss_pot_other loss_carryforward_prior_years
                        allowance_used capital_gains_tax_withheld
                        solidarity_surcharge_withheld church_tax_withheld)a

  # A statement's figures that its columns leave to the opened entry, in the
  # order of the page's form.
  @detail ~w(taxable_income allowance_granted loss_carryforward_prior_years
             withholding_tax_pot capital_gains_tax_withheld
             solidarity_surcharge_withheld church_tax_withheld)a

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
  The statements as a list: each one's institution and the figures its
  budget rests on, with the paper's sign; opened, the others, its tax year,
  its source, its own budget and its note; its findings as data notes under
  it; „Keine Abrechnung …“ without one.
  """
  def list(assigns) do
    assigns = assign(assigns, currency: @currency, detail: @detail, twice: twice(assigns.entries))

    ~H"""
    <p :if={@entries == []} class="hint" data-role="statements-empty">
      <%= gettext("No statement recorded for this taxpayer and year.") %>
    </p>

    <Figures.entries
      :if={@entries != []}
      id={@prefix <> "tax-statement"}
      label={gettext("Recorded statements")}
      name_label={gettext("Institution")}
      entries={@entries}
      entry_id={& &1.row.id}
      name={& &1.row.institution}
    >
      <%!-- Two statements of one institution are told apart by their day. --%>
      <:tag :let={entry}><small :if={entry.row.institution in @twice} class="muted"><%= Format.date(entry.row.as_of) %></small></:tag>
      <:column :let={entry} label={pgettext("tax statement", "Losses, equities") <> " " <> @currency} lead><%= printed(:loss_pot_equities, entry.row.loss_pot_equities) %></:column>
      <:column :let={entry} label={pgettext("tax statement", "Losses, other") <> " " <> @currency}><%= printed(:loss_pot_other, entry.row.loss_pot_other) %></:column>
      <:column :let={entry} label={pgettext("tax statement", "Withholding tax credited") <> " " <> @currency}><%= printed(:withholding_tax_credited, entry.row.withholding_tax_credited) %></:column>
      <:column :let={entry} label={pgettext("tax statement", "Allowance used") <> " " <> @currency}><%= printed(:allowance_used, entry.row.allowance_used) %></:column>
      <:column :let={entry} label={gettext("As of")}><%= Format.date(entry.row.as_of) %></:column>
      <%!-- Each consistency finding is a data note with the check
           control inside (UX-DR17); one status region per row. It
           clamps, the control in its actions below the cut (I1,
           board ux-design-2026-11-03-sprint23-i1 ③). On a dashboard
           the control is the page's, so the note is its words. --%>
      <:note :let={entry} given={&(&1.findings != [])}>
        <div class="tax-statement__notes" role="status">
          <AppShell.data_note
            :for={{finding, index} <- Enum.with_index(entry.findings)}
            severity={:attention}
            id={@prefix <> "tax-statement-#{entry.row.id}-finding-#{index}"}
            clamp
            data-role="statement-finding"
            data-figures="words"
          >
            <%= PrivacyMode.html(finding_text(finding)) %>
            <:actions :if={@finding_action != []}>
              <%= render_slot(@finding_action, {entry.row, finding}) %>
            </:actions>
          </AppShell.data_note>
        </div>
      </:note>
      <:detail :let={entry}>
        <Figures.facts>
          <:fact :for={field <- @detail} label={field_label(field) <> " " <> @currency}><%= printed(field, Map.fetch!(entry.row, field)) %></:fact>
          <:fact label={gettext("Tax-free trim budget") <> " " <> @currency}><%= Format.money(Budget.tax_free_trim_budget(entry.row)) %></:fact>
          <:fact label={gettext("Tax year")}><%= entry.row.tax_year %></:fact>
          <:fact label={gettext("Source")}><.statement_source row={entry.row} /></:fact>
        </Figures.facts>
        <p :if={entry.row.note} class="hint" data-figures="words"><%= entry.row.note %></p>
        <div :if={@row_action != []} class="tax-statement__actions"><%= render_slot(@row_action, entry.row) %></div>
      </:detail>
    </Figures.entries>
    """
  end

  # The institutions with more than one statement in the list.
  defp twice(entries) do
    names = Enum.map(entries, & &1.row.institution)
    Enum.uniq(names -- Enum.uniq(names))
  end

  @doc "A statement's figure with the sign the paper prints."
  @spec printed(atom(), Decimal.t()) :: String.t()
  def printed(field, value) do
    if field in @negative_on_paper and Decimal.compare(value, 0) == :gt do
      Format.money(Decimal.negate(value))
    else
      Format.money(value)
    end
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
