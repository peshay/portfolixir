defmodule PortfolixirWeb.Dashboard.Widgets.TaxBudget do
  @moduledoc """
  The section widget „Steuerfreier Verkaufsspielraum“ `tax_budget`
  (Sprint 42 T1; ADR-0062's amendment of 2026-12-13, point 2, and of
  2026-12-17, point 3; board `ux-design-2026-12-13-sprint41/03` A and
  board `ux-design-2026-12-17-sprint42/01` ③): the budget section of the
  tab „Steuern“, moved here from `PortfolixirWeb.TaxLive` so that one
  code path draws it on the page (`body/1`, under the page's own head)
  and on a dashboard (`widget/1`).

  Its figures are `Portfolixir.Tax.holder_summary/2` for a taxpayer and a
  tax year, the roll-up `GET /api/v1/tax/trim_budget?holder=&tax_year=`
  answers (ADR-0031 §5): the budget as a **meter** — the allowance's fill
  level, the remaining budget as its value, its as-of date and the
  institutions it covers on the basis line —, its composition beside it,
  and what is wrong with it as data notes (stale, incomplete). No
  threshold colouring: a used-up allowance is a tax year's normal end.

  **The taxpayer and the tax year are the widget's own switches** in its
  head (`PortfolixirWeb.Dashboard.Widgets.TaxScope`), not stored, opening
  where the page opens; it takes no period and no view, and its foot says
  so. **The statement form stays on the page** (ADR-0062's amendment of
  2026-12-17, point 3): on a dashboard the stale warning's „Neue
  Abrechnung erfassen →“ leads to `/tax?form=statement` for its taxpayer
  and year; on the page the warning's button opens the form in place.

  It draws one form in every width class (ADR-0062's amendment of
  2026-12-13, point 1): the meter and the composition stand side by side
  where the tile holds both at 300 px each and one under the other below,
  by the tile's width; nothing is left out and nothing scrolls sideways.
  Nothing here is tax advice: the recorded statement is the authority.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Tax
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.TaxScope
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # ADR-0031 records German broker statements; every figure is a euro amount.
  @currency "EUR"

  # -- the read -------------------------------------------------------------------

  @doc """
  The section's read for a taxpayer and a tax year on `today`: the
  roll-up, its staleness (issue #667) and the allowance's fill, with the
  taxpayers and years the switch offers. The page's read, and the
  widget's, in the dashboard's background task (no text is translated
  here).
  """
  @spec read(TaxScope.t(), Date.t()) :: map()
  def read(%{holder: holder, year: year}, %Date{} = today) do
    summary = Tax.holder_summary(holder, year)

    %{
      holder: holder,
      year: year,
      summary: summary,
      utilisation: utilisation(summary),
      # Activity-aware staleness (issue #667): warns on age over the
      # threshold OR tax-relevant bookings since the statement — never on
      # the mere passage of a day.
      staleness: Tax.staleness(summary.as_of, today),
      holders: TaxScope.holders(holder),
      years: TaxScope.years(holder, year, today)
    }
  end

  @doc false
  # The meter's fill: allowance used over allowance granted, in whole
  # percent, clamped — no threshold colouring, the fill level is the fact.
  def utilisation(%{allowance_granted: granted, allowance_used: used}) do
    if Decimal.compare(granted, 0) == :gt do
      used
      |> Decimal.div(granted)
      |> Decimal.mult(100)
      |> Decimal.round(0)
      |> Decimal.to_integer()
      |> max(0)
      |> min(100)
    else
      0
    end
  end

  # -- the section ------------------------------------------------------------------

  attr(:summary, :map, required: true)
  attr(:staleness, :map, default: nil)
  attr(:utilisation, :integer, required: true)
  attr(:year, :integer, required: true)

  attr(:prefix, :string,
    default: "",
    doc: "the ids' prefix: empty on the page, the widget's on a dashboard"
  )

  attr(:record_href, :string,
    default: nil,
    doc:
      "nil on the page, whose stale warning opens the statement form in place; on a " <>
        "dashboard the page's address with the form open for the taxpayer and year"
  )

  @doc """
  The budget meter and its composition, with the data notes on what is
  wrong with the budget (UX-DR17): stale, with its remedy inside, and
  incomplete.
  """
  def body(assigns) do
    assigns = assign(assigns, :currency, @currency)

    ~H"""
    <div class="tax-budget-grid" data-role="tax-budget-body">
      <%!-- The budget meter (DESIGN.md → components.budget-meter): the
           remaining amount as the value, the allowance fill level as a
           decorative track, the as-of and the institutions on the basis
           line. No threshold colouring — a used-up allowance is a tax
           year's normal end state, not a warning. --%>
      <article class="stat tax-budget" data-role="budget-meter">
        <span><%= gettext("Tax-free trim budget") %></span>
        <strong data-role="budget-value">
          <%= Format.money(@summary.tax_free_trim_budget) %>
          <small class="value-suffix"><%= @currency %></small>
        </strong>
        <div class="budget-meter" aria-hidden="true">
          <div class="budget-meter__fill" style={"width: #{@utilisation}%"}></div>
        </div>
        <p class="summary-basis" data-role="budget-basis">
          <%= if @summary.as_of do %>
            <%= PrivacyMode.html(gettext("Allowance %{used} of %{granted} used",
              used: Format.money(@summary.allowance_used),
              granted: Format.money(@summary.allowance_granted)
            )) %>
            · <%= gettext("as of %{date}", date: Format.date(@summary.as_of)) %>
            <span :if={@summary.institutions != []}>
              · <%= for {institution, index} <- Enum.with_index(@summary.institutions) do %><%= if index > 0 do %>, <% end %><%= institution %><.paren_agent_mark :if={institution in @summary.agent_institutions} lead={gettext("Statement by:")} /><% end %>
            </span>
          <% else %>
            <%= gettext("No statement recorded for this year.") %>
            <a :if={@record_href} class="widget-missing__way" href={@record_href} data-role="budget-record-first"><%= gettext("Record a statement →") %></a>
          <% end %>
        </p>
        <%!-- What is wrong with the budget is a data note beside the
             meter with its remedy inside (UX-DR17); one status region
             for both. Each clamps, its button in its actions below the
             cut (I1, board ux-design-2026-11-03-sprint23-i1 ③). --%>
        <div class="tax-budget__notes" role="status">
          <AppShell.data_note
            :if={@staleness && @staleness.warning}
            severity={:attention}
            id={@prefix <> "tax-budget-stale"}
            clamp
            data-role="budget-stale"
          >
            <%= staleness_message(@staleness) %>
            <:actions>
              <button :if={is_nil(@record_href)} type="button" class="link-button" phx-click="open_statement_form">
                <%= gettext("Record a new statement") %>
              </button>
              <%!-- On a dashboard the form stays on its page (ADR-0062's
                   amendment of 2026-12-17, point 3): the link opens the
                   page with the form open, for this taxpayer and year. --%>
              <a :if={@record_href} href={@record_href} data-role="budget-record"><%= gettext("Record a new statement →") %></a>
            </:actions>
          </AppShell.data_note>
          <AppShell.data_note
            :if={not @summary.complete?}
            severity={:attention}
            id={@prefix <> "tax-budget-incomplete"}
            clamp
            data-role="budget-incomplete"
          >
            <%= gettext(
              "Incomplete: no statement recorded for %{institutions}. The total covers the listed institutions only.",
              institutions: Enum.join(@summary.missing_institutions, ", ")
            ) %>
          </AppShell.data_note>
        </div>
      </article>

      <article class="stat tax-composition" data-role="budget-composition">
        <span>
          <%= gettext("Composition") %>
          <details class="metric-tooltip metric-tooltip--inline" data-role="budget-info">
            <summary aria-label={gettext("About this figure")}>ⓘ</summary>
            <p role="tooltip">
              <%= gettext(
                "The budget is both loss pots plus the remaining allowance: only losses from shares are restricted to gains from shares (section 20(6) EStG). That rule was read in commentaries, not confirmed by a tax adviser."
              ) %><br /><br /><%= gettext(
                "These pots are transcribed from the broker statement, never computed from the ledger. Not for want of FIFO — lots are matched FIFO already, on the trade list — but that yields a gross gain, and a gross gain is not a tax pot. Teilfreistellung, Vorabpauschale, chronological allowance consumption and prior-year carry-forward are absent from transaction data, and the pots are kept per institution. The statement remains the authority. This is not tax advice."
              ) %>
            </p>
          </details>
        </span>
        <dl class="tax-composition__rows">
          <div data-figure="loss_pot_equities">
            <dt><%= gettext("Loss pot, equities") %></dt>
            <dd><%= Format.money(@summary.loss_pot_equities) %></dd>
          </div>
          <div data-figure="loss_pot_other">
            <dt><%= gettext("Loss pot, other") %></dt>
            <dd><%= Format.money(@summary.loss_pot_other) %></dd>
          </div>
          <div data-figure="allowance_remaining">
            <dt><%= gettext("Remaining allowance") %></dt>
            <dd><%= Format.money(@summary.allowance_remaining) %></dd>
          </div>
          <div class="is-total" data-figure="tax_free_trim_budget">
            <dt><%= gettext("Trim budget") %></dt>
            <dd><%= Format.money(@summary.tax_free_trim_budget) %></dd>
          </div>
          <div :if={@summary.allowance_ceiling} data-figure="allowance_ceiling">
            <dt><%= gettext("Statutory ceiling %{year}", year: @year) %></dt>
            <dd><%= Format.money(@summary.allowance_ceiling) %></dd>
          </div>
        </dl>
      </article>
    </div>
    """
  end

  # The warning names its reason: activity first (the substantive
  # condition), age as the fallback.
  defp staleness_message(%{activity_warning: true, activity_since_count: count}) do
    ngettext(
      "Stale — %{count} tax-relevant booking since the statement date consumes pots or allowance.",
      "Stale — %{count} tax-relevant bookings since the statement date consume pots or allowance.",
      count,
      count: count
    )
  end

  defp staleness_message(%{age_days: age_days}) do
    gettext("Stale — the statement is %{days} days old.", days: age_days)
  end

  attr(:lead, :string, required: true, doc: "the hidden words before the mark, for a reader")

  @doc """
  The agent's mark in a comma list (K12; Q3 = A, board 03): "(Agent)"
  right after the institution it covers, joined to it by a no-break
  space, so it never starts a line alone and never reads as a mark on the
  whole line.
  """
  def paren_agent_mark(assigns) do
    ~H"""
    <span data-role="tax-author">&nbsp;(<span class="visually-hidden"><%= @lead %> </span><%= gettext("Agent") %>)</span>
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
  The widget „Steuerfreier Verkaufsspielraum“: the page's budget in its
  frame, the taxpayer and the year switched in its head.
  """
  def widget(assigns) do
    assigns =
      assign(assigns,
        id: "dashboard-tax-budget" <> assigns.item.uid,
        holders: TaxScope.options(assigns.card, assigns.kept, :holders, assigns.scope.holder),
        years: TaxScope.options(assigns.card, assigns.kept, :years, assigns.scope.year)
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("tax_budget")}
      class="widget--single-form"
    >
      <:info>
        <%= gettext(
          "The roll-up of GET /api/v1/tax/trim_budget for the taxpayer and tax year switched here: the latest recorded statement of each institution, summed. The budget is both loss pots plus the remaining allowance, stated with the statement date it rests on; it is transcribed from the statements, never computed from the ledger."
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
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="tax-budget-skeleton"></div>
        <p :if={@card == :error} class="hint" data-role="tax-budget-failed">
          <%= gettext("Couldn't load the tax budget.") %>
        </p>
      </:shared>
      <:scope>
        <%= gettext("Tax year %{year} · %{holder} · whatever the view",
          year: @scope.year,
          holder: @scope.holder
        ) %>
      </:scope>
      <.body
        :if={is_map(@card)}
        prefix={@id <> "-"}
        summary={@card.summary}
        staleness={@card.staleness}
        utilisation={@card.utilisation}
        year={@card.year}
        record_href={TaxScope.path(@card.holder, @card.year, :statement)}
      />
    </Widget.frame>
    """
  end
end
