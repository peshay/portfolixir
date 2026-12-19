defmodule PortfolixirWeb.TaxLive do
  @moduledoc """
  Recorded tax statements as a Wealth tab (ADR-0031, FR-36).

  The maintainer transcribes the Verlustverrechnungstöpfe /
  Freistellungsauftrag block of a broker statement once a year and reads the
  tax-free trim budget off it. The surface is a budget dashboard plus a check
  list (EXPERIENCE.md → Component Patterns → Tax surface, built by issue 795):

  - the budget renders as a **meter** — allowance utilisation as a fill level
    with the remaining amount, its as-of date and the institutions it covers
    on the basis line, and its composition beside it; no threshold colouring,
    because a used-up allowance is a tax year's normal end state;
  - what is wrong with the budget — a stale as-of, a missing institution — is
    a **data note** beside the meter with the remedy control inside;
  - the recorded statements are a **list**, each carrying its consistency
    findings as data notes with the check control inside, and the row's
    actions (correct, delete) in its row menu;
  - both entry forms sit behind a **disclosure**, closed by default; the
    configured allowance orders sit behind one carrying their purpose line.

  Three display rules bind the figures: the pots render with the
  **statement's printed sign** so a row is visually comparable to the paper
  while storage stays positive magnitudes (§2); the trim budget is always
  stated **with its as-of date** and marked stale once a later day exists in
  which investment income can have landed (§5); advisories are fact plus
  remedy, terse and impersonal, and domain terms sit behind ⓘ tooltips
  (UX-DR11) rather than permanently in the sightline.

  The scope — taxpayer and tax year — is URL-addressable (`?holder=…&year=…`);
  the segmented controls patch it. Nothing here is derived from holdings, and
  nothing here is tax advice — the recorded statement remains the authority.
  """

  use PortfolixirWeb, :live_view

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Tax
  alias Portfolixir.Tax.AllowanceOrder
  alias Portfolixir.Tax.StatementSnapshot
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Widgets.TaxBudget, as: TaxBudgetWidget
  alias PortfolixirWeb.Dashboard.Widgets.TaxScope
  alias PortfolixirWeb.Dashboard.Widgets.TaxStatements, as: TaxStatementsWidget
  alias PortfolixirWeb.DecimalInput
  alias PortfolixirWeb.FieldLabel
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.StoredText

  @impl true
  def mount(_params, _session, socket) do
    today = Clock.today()

    socket =
      socket
      |> assign(:current_path, "/tax")
      |> assign(:today, today)
      |> assign(form_errors: nil, posted: nil)
      |> assign(:order_errors, nil)
      |> assign(:editing_id, nil)
      |> assign(:statement_form_open?, false)
      |> assign(:order_form_open?, false)
      |> assign(:row_menu, nil)

    {:ok, socket}
  end

  # The scope is URL-addressable (issue 795): the segmented controls patch
  # `?holder=…&year=…`, and a patch to the current scope re-reads it. Where
  # it opens without one is the scope's rule (`TaxScope`), which the tab's
  # widgets open on too (Sprint 42 T1).
  #
  # The address names a form too (Sprint 42 T2; ADR-0062's amendment of
  # 2026-12-17, point 3): `form=statement` or `form=order`, read from that
  # closed list, opens the page with that form open, its first field
  # brought into the window below the sticky top bar and focused, as a
  # widget's „Abrechnung erfassen →“ and „Freistellungsauftrag hinterlegen
  # →“ ask. Opening writes nothing; any other value opens the page as it
  # is.
  #
  # A save leaves that address by a patch that replaces it in the history
  # (`form_address?`, `leave_after_save/2`): pushed, the first back
  # reopened the empty form just saved (Sprint 42 closing act, UAT F-3).
  @impl true
  def handle_params(params, _uri, socket) do
    scope = TaxScope.from_params(params, socket.assigns.today)
    form = form_param(params["form"])

    socket =
      socket
      |> assign(:holder, scope.holder)
      |> assign(:tax_year, scope.year)
      |> assign(:editing_id, nil)
      |> assign(:row_menu, nil)
      |> assign(:form_address?, form != nil)
      |> load_year()
      |> open_form(form)

    {:noreply, socket}
  end

  defp form_param("statement"), do: :statement
  defp form_param("order"), do: :order
  defp form_param(_other), do: nil

  # The form's disclosure opened, as its button opens it, and its first
  # field brought into view and focused (the layout's
  # `phx:focus-into-view`, which stops it below the top bar by the field's
  # `scroll-margin-top`).
  defp open_form(socket, :statement) do
    socket
    |> assign(statement_form_open?: true, editing_id: nil, form_errors: nil, posted: nil)
    |> load_editing()
    |> focus_into_view("tax-statement-holder")
  end

  defp open_form(socket, :order) do
    socket
    |> assign(order_form_open?: true, order_errors: nil)
    |> focus_into_view("tax-order-institution")
  end

  defp open_form(socket, nil), do: socket

  defp focus_into_view(socket, id) do
    if connected?(socket), do: push_event(socket, "focus-into-view", %{id: id}), else: socket
  end

  # After a save the page patches to the scope's address. From an address
  # that opened a form (`form=…`) the patch replaces that address in the
  # history, so back leads where the link was followed from, not to the
  # empty form again (UAT F-3); from a form opened by its button the
  # patch is pushed as before, and a save under another scope stays a
  # step back.
  defp leave_after_save(socket, to),
    do: push_patch(socket, to: to, replace: socket.assigns.form_address?)

  @impl true
  def handle_event("open_statement_form", _params, socket) do
    {:noreply,
     assign(socket, statement_form_open?: true, editing_id: nil, form_errors: nil, posted: nil)
     |> load_editing()}
  end

  def handle_event("toggle_form", %{"form" => "statement"}, socket) do
    open? = not socket.assigns.statement_form_open?

    {:noreply,
     socket
     |> assign(:statement_form_open?, open?)
     |> assign(:editing_id, if(open?, do: socket.assigns.editing_id))
     |> assign(form_errors: nil, posted: nil)
     |> load_editing()}
  end

  def handle_event("toggle_form", %{"form" => "order"}, socket) do
    {:noreply,
     assign(socket, order_form_open?: not socket.assigns.order_form_open?, order_errors: nil)}
  end

  def handle_event("record_statement", %{"statement" => params}, socket) do
    # What was typed stays on a refusal (H36; board 07 frame 3): the form
    # re-renders the posted values until the form is closed or saved.
    socket = assign(socket, :posted, LiveParam.form(params))

    case save_statement(socket, LiveParam.map(params)) do
      {:ok, snapshot} ->
        socket =
          socket
          |> assign(form_errors: nil, posted: nil, editing_id: nil, statement_form_open?: false)
          |> leave_after_save(TaxScope.path(snapshot.holder, snapshot.tax_year))

        {:noreply, socket}

      # The statement being edited was deleted in the meantime (E25 S6, F49):
      # the panel stays open and says so (review round, R5).
      {:error, :not_found} ->
        {:noreply,
         socket
         |> assign(editing_id: nil, statement_form_open?: true)
         |> assign(
           :form_errors,
           gettext(
             "This statement no longer exists: it was deleted after the form opened, so the correction was not saved. Record it again if it should stay."
           )
         )
         |> load_year()
         |> load_editing()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :form_errors, changeset_errors(changeset))}

      {:error, errors} when is_map(errors) ->
        {:noreply, assign(socket, :form_errors, errors)}
    end
  end

  def handle_event("edit_statement", %{"id" => id}, socket) do
    {:noreply,
     socket
     |> assign(editing_id: LiveParam.id(id), form_errors: nil, posted: nil)
     |> assign(statement_form_open?: true, row_menu: nil)
     |> load_editing()}
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply,
     socket
     |> assign(editing_id: nil, form_errors: nil, posted: nil, statement_form_open?: false)
     |> load_editing()}
  end

  def handle_event("delete_statement", %{"id" => id}, socket) do
    # Already deleted elsewhere (other tab, API, MCP) is not an error — the row
    # is gone either way.
    with id when is_integer(id) <- LiveParam.id(id) do
      case Tax.delete_snapshot(Actor.owner_ui(), id) do
        {:ok, _snapshot} -> :ok
        {:error, :not_found} -> :ok
      end
    end

    {:noreply, socket |> assign(editing_id: nil, row_menu: nil) |> load_year()}
  end

  def handle_event("put_allowance_order", %{"order" => params}, socket) do
    params = LiveParam.map(params)

    # #869: the amount is read by the one decimal-input rule.
    with {:ok, %{amount_granted: amount}} <- read_figures(params, [:amount_granted], nil),
         {:ok, _order} <-
           Tax.put_allowance_order(Actor.owner_ui(), %{
             holder: socket.assigns.holder,
             institution: params["institution"],
             tax_year: socket.assigns.tax_year,
             amount_granted: amount
           }) do
      # As a statement's save: the patch leaves the address that opened the
      # form (`form=order`) and re-reads the scope (Sprint 42 closing act,
      # lens 2 F4).
      {:noreply,
       socket
       |> assign(order_errors: nil, order_form_open?: false)
       |> leave_after_save(TaxScope.path(socket.assigns.holder, socket.assigns.tax_year))}
    else
      # The order being replaced was deleted in the meantime (E25 S6, F49):
      # the panel says so (review round, R5).
      {:error, :not_found} ->
        {:noreply,
         socket
         |> assign(
           :order_errors,
           gettext(
             "This allowance order no longer exists: it was deleted while the new one was recorded, so nothing was saved. Record it again."
           )
         )
         |> load_year()}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :order_errors, changeset_errors(changeset))}

      {:error, errors} when is_map(errors) ->
        {:noreply, assign(socket, :order_errors, errors)}
    end
  end

  def handle_event("delete_allowance_order", %{"id" => id}, socket) do
    with id when is_integer(id) <- LiveParam.id(id) do
      case Tax.delete_allowance_order(Actor.owner_ui(), id) do
        {:ok, _order} -> :ok
        {:error, :not_found} -> :ok
      end
    end

    {:noreply, socket |> assign(:row_menu, nil) |> load_year()}
  end

  # The row menu (Part 4 rule 11 of the 2026-09-12 review): correct and
  # delete for a statement, delete for an order; one menu open at a time.
  def handle_event("open_row_menu", %{"kind" => kind, "id" => id}, socket) do
    menu =
      case {kind, LiveParam.id(id)} do
        {"statement", id} when is_integer(id) ->
          if Enum.any?(socket.assigns.snapshots, &(&1.row.id == id)), do: {:statement, id}

        {"order", id} when is_integer(id) ->
          if Enum.any?(socket.assigns.orders, &(&1.id == id)), do: {:order, id}

        _other ->
          nil
      end

    {:noreply, assign(socket, :row_menu, menu)}
  end

  def handle_event("close_row_menu", _params, socket) do
    {:noreply, assign(socket, :row_menu, nil)}
  end

  # An event this page does not know, or a payload it cannot read, changes
  # nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp save_statement(socket, params) do
    with {:ok, attrs} <- statement_attrs(socket, params) do
      case socket.assigns.editing_id do
        nil ->
          Tax.create_snapshot(Actor.owner_ui(), attrs, today: socket.assigns.today)

        id ->
          with {:ok, snapshot} <- Tax.fetch_snapshot(id) do
            Tax.update_snapshot(Actor.owner_ui(), snapshot, attrs, today: socket.assigns.today)
          end
      end
    end
  end

  # The form carries its own taxpayer and year (defaulting to the scope), so
  # a first statement for a new taxpayer or an older year is recordable
  # without a scope control that lists it. The figures are read by the one
  # decimal-input rule (#869), so a German statement goes in as printed.
  defp statement_attrs(socket, params) do
    with {:ok, money} <- read_figures(params, StatementSnapshot.money_fields(), Decimal.new(0)) do
      {:ok,
       Map.merge(money, %{
         institution: params["institution"],
         holder: form_holder(params["holder"]) || socket.assigns.holder,
         tax_year: LiveParam.year(params["tax_year"]) || socket.assigns.tax_year,
         as_of: params["as_of"],
         note: params["note"]
       })}
    end
  end

  # `{:ok, %{field => Decimal}}` or the refused fields in the page's
  # changeset-error shape; an empty field reads as `blank`. On a statement an
  # empty field means "not on this statement", which is zero — not a cast
  # error the maintainer has to fix field by field.
  defp read_figures(params, fields, blank) do
    {read, errors} =
      Enum.reduce(fields, {%{}, %{}}, fn field, {read, errors} ->
        case DecimalInput.parse(params[Atom.to_string(field)]) do
          {:ok, value} -> {Map.put(read, field, value), errors}
          :blank -> {Map.put(read, field, blank), errors}
          {:error, reason} -> {read, Map.put(errors, field, [DecimalInput.message(reason)])}
        end
      end)

    if errors == %{}, do: {:ok, read}, else: {:error, errors}
  end

  # The budget section's read is its widget's (Sprint 42 T1): the roll-up,
  # its staleness, the meter's fill and the switch's taxpayers and years.
  defp load_year(socket) do
    %{holder: holder, tax_year: tax_year, today: today} = socket.assigns

    snapshots = Tax.list_snapshots(holder: holder, tax_year: tax_year)
    budget = TaxBudgetWidget.read(%{holder: holder, year: tax_year}, today)

    socket
    |> assign(:snapshots, Enum.map(snapshots, &%{row: &1, findings: Tax.findings_for(&1)}))
    |> assign(:budget, budget)
    |> assign(:orders, Tax.list_allowance_orders(holder: holder, tax_year: tax_year))
    |> assign(:holders, budget.holders)
    |> assign(:years, budget.years)
    |> load_editing()
  end

  defp load_editing(socket) do
    editing =
      case socket.assigns.editing_id do
        nil -> nil
        id -> Enum.find_value(socket.assigns.snapshots, &(&1.row.id == id && &1.row))
      end

    assign(socket, :editing, editing)
  end

  # The form's taxpayer field: a blank one means "the scope's holder", which
  # the caller supplies — unlike the URL scope, which falls back to the
  # default holder.
  defp form_holder(holder) when is_binary(holder) do
    case String.trim(holder) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp form_holder(_holder), do: nil

  # Each message in the page's language through the errors domain (H36;
  # board 07): the problem note reads "<label>: <message>".
  defp changeset_errors(changeset),
    do: Ecto.Changeset.traverse_errors(changeset, &FieldLabel.translate_error/1)

  # -- display ---------------------------------------------------------------

  # The remedy control inside a finding's note: the statement's own figures
  # are checked on the correction form; an order finding (c7, c8) is settled
  # on the orders form.
  defp order_finding?(%{code: code}), do: code in [:c7, :c8]

  defp invalid?(nil, _field), do: false
  # A message about the record, not a field (E25 S6 review round, R5).
  defp invalid?(message, _field) when is_binary(message), do: false
  defp invalid?(errors, field), do: Map.has_key?(errors, field)

  # A money input is described by the sign convention, and by the error
  # note while it is invalid.
  defp amount_describedby(errors, field) do
    if invalid?(errors, field), do: "tax-amount-help tax-form-error", else: "tax-amount-help"
  end

  defp error_text(message) when is_binary(message), do: message

  defp error_text(errors) do
    Enum.map_join(errors, "; ", fn {field, messages} ->
      "#{form_error_label(field)}: #{Enum.join(messages, ", ")}"
    end)
  end

  @doc false
  # The label a problem note names a refused field by: the field's own on the
  # form, never its raw key (H36; a meta-test walks every field the statement
  # form can be refused on).
  def form_error_label(:amount_granted), do: gettext("Amount granted")
  def form_error_label(:holder), do: gettext("Taxpayer")
  def form_error_label(:institution), do: gettext("Institution")
  def form_error_label(:tax_year), do: gettext("Tax year")
  def form_error_label(:as_of), do: gettext("Statement date")
  def form_error_label(:note), do: gettext("Note")
  def form_error_label(:church_tax_rate), do: gettext("Church tax rate")

  def form_error_label(field) do
    if field in StatementSnapshot.money_fields(),
      do: TaxStatementsWidget.field_label(field),
      else: to_string(field)
  end

  # A posted value while a refusal stands, else the stored or default one.
  defp posted(%{} = params, key, default), do: Map.get(params, key, default)
  defp posted(_none, _key, default), do: default

  defp value_of(nil, _field), do: nil
  # #869: a stored figure opens in the page's locale, its trailing zeros
  # dropped as every stored figure opening in a field is ("12000", "140,25").
  defp value_of(row, field),
    do: row |> Map.fetch!(field) |> Decimal.normalize() |> DecimalInput.value()

  attr(:orders, :list, required: true)

  # The closed disclosure's one-line list; an order the agent put or replaced
  # last takes the basis line's "(Agent)" after its amount (K12, board 03).
  defp orders_summary(%{orders: []} = assigns) do
    ~H"""
    <%= gettext("none configured") %>
    """
  end

  defp orders_summary(assigns) do
    ~H"""
    <%= for {order, index} <- Enum.with_index(@orders) do %><%= if index > 0 do %> · <% end %><%= order.institution %> <%= Format.money(order.amount_granted) %><TaxBudgetWidget.paren_agent_mark :if={AllowanceOrder.agent_written?(order)} lead={gettext("Allowance order by:")} /><% end %>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path={@current_path}
      page_title={gettext("Tax")}
      page_subtitle={gettext("Recorded broker tax statements")}
    >
      <div class="workspace-page">
        <AppShell.area_tabs tabs={AppShell.wealth_tabs(:tax)} />

        <section class="workspace-section" id="tax-budget">
          <header class="section-head">
            <h2><%= gettext("Tax-free trim budget") %></h2>
            <%!-- Taxpayer and year as segmented controls (UX-DR16 class 2,
                 issue 795); each option patches the URL-addressable scope. --%>
            <TaxScope.switch holder={@holder} year={@tax_year} holders={@holders} years={@years} />
          </header>

          <%!-- The section is its widget's body (Sprint 42 T1): one code path
               draws it here and on a dashboard. --%>
          <TaxBudgetWidget.body
            summary={@budget.summary}
            staleness={@budget.staleness}
            utilisation={@budget.utilisation}
            year={@tax_year}
          />
        </section>

        <section class="workspace-section" id="tax-statements">
          <header class="section-head">
            <h2><%= gettext("Recorded statements") %></h2>
            <%!-- Both forms behind a disclosure, closed by default. --%>
            <div class="section-head-controls" data-role="tax-disclosures">
              <button
                type="button"
                class="button-ghost disclosure-button"
                phx-click="toggle_form"
                phx-value-form="statement"
                aria-expanded={to_string(@statement_form_open?)}
                aria-controls="tax-statement-panel"
              >
                <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
                <%= if @editing, do: gettext("Correct statement"), else: gettext("Record a statement") %>
              </button>
              <button
                type="button"
                class="button-ghost disclosure-button"
                phx-click="toggle_form"
                phx-value-form="order"
                aria-expanded={to_string(@order_form_open?)}
                aria-controls="tax-order-panel"
              >
                <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
                <%= gettext("Record an allowance order") %>
              </button>
            </div>
          </header>

          <div id="tax-statement-panel" class="tax-panel" hidden={not @statement_form_open?}>
            <AppShell.data_note :if={@form_errors} severity={:problem} id="tax-form-error" role="alert">
              <%= error_text(@form_errors) %>
            </AppShell.data_note>

            <form id="tax-statement-form" phx-submit="record_statement" class="tax-form">
              <label>
                <%= gettext("Taxpayer") %>
                <input
                  type="text"
                  id="tax-statement-holder"
                  name="statement[holder]"
                  value={posted(@posted, "holder", (@editing && @editing.holder) || @holder)}
                  list="tax-holders"
                  required
                  aria-invalid={invalid?(@form_errors, :holder) && "true"}
                  aria-describedby={invalid?(@form_errors, :holder) && "tax-form-error"}
                />
                <datalist id="tax-holders">
                  <option :for={holder <- @holders} value={holder}></option>
                </datalist>
              </label>
              <label>
                <%= gettext("Tax year") %>
                <input
                  type="number"
                  name="statement[tax_year]"
                  value={posted(@posted, "tax_year", (@editing && @editing.tax_year) || @tax_year)}
                  min="1990"
                  max="2200"
                  required
                />
              </label>
              <label>
                <%= gettext("Institution") %>
                <input
                  type="text"
                  name="statement[institution]"
                  value={posted(@posted, "institution", @editing && @editing.institution)}
                  required
                  aria-invalid={invalid?(@form_errors, :institution) && "true"}
                  aria-describedby={invalid?(@form_errors, :institution) && "tax-form-error"}
                />
              </label>
              <label>
                <%= gettext("Statement date") %>
                <input
                  type="text"
                  placeholder="YYYY-MM-DD"
                  pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
                  maxlength="10"
                  name="statement[as_of]"
                  value={posted(@posted, "as_of", @editing && Date.to_iso8601(@editing.as_of))}
                  required
                  aria-invalid={invalid?(@form_errors, :as_of) && "true"}
                  aria-describedby={invalid?(@form_errors, :as_of) && "tax-form-error"}
                />
              </label>

              <%!-- The sign convention is field help on the amounts; the
                   term sits behind its ⓘ (UX-DR11 inventory, tax_live rows). --%>
              <fieldset class="tax-form__amounts">
                <legend>
                  <%= gettext("Figures on the statement") %>
                  <details class="metric-tooltip metric-tooltip--inline" data-role="loss-pot-info">
                    <summary aria-label={gettext("About loss pots")}>ⓘ</summary>
                    <p role="tooltip">
                      <%= gettext("A loss pot is the volume of loss available for offsetting.") %>
                    </p>
                  </details>
                </legend>
                <p id="tax-amount-help" class="hint field-help">
                  <%= gettext("Amounts without their sign; an empty field counts as zero.") %>
                </p>
                <label :for={field <- StatementSnapshot.money_fields()}>
                  <%= TaxStatementsWidget.field_label(field) %>
                  <input
                    type="text"
                    inputmode="decimal"
                    class="num"
                    name={"statement[#{field}]"}
                    value={posted(@posted, Atom.to_string(field), value_of(@editing, field))}
                    aria-invalid={invalid?(@form_errors, field) && "true"}
                    aria-describedby={amount_describedby(@form_errors, field)}
                  />
                </label>
              </fieldset>

              <label class="tax-form__wide">
                <%= gettext("Note") %>
                <input
                  type="text"
                  name="statement[note]"
                  value={posted(@posted, "note", @editing && @editing.note)}
                />
              </label>

              <div class="tax-form__actions">
                <button type="submit" class="button">
                  <%= if @editing, do: gettext("Save correction"), else: gettext("Record statement") %>
                </button>
                <button type="button" class="button button-secondary" phx-click="cancel_edit">
                  <%= gettext("Cancel") %>
                </button>
              </div>
            </form>
          </div>

          <div id="tax-order-panel" class="tax-panel" hidden={not @order_form_open?}>
            <AppShell.data_note :if={@order_errors} severity={:problem} role="alert">
              <%= error_text(@order_errors) %>
            </AppShell.data_note>

            <form id="tax-order-form" phx-submit="put_allowance_order" class="tax-order-form">
              <%!-- The order is stored under the scope's taxpayer and year,
                   which the form names in its own block: on a phone the
                   scope switch lies above the window when the form opens
                   (Sprint 42 closing act, UAT F-1). Text, not a field: the
                   institution stays the form's first field. --%>
              <p id="tax-order-scope" class="tax-order-form__scope">
                <%= StoredText.isolate(
                  gettext("For %{holder} · tax year %{year}",
                    holder: StoredText.slot(:holder),
                    year: @tax_year
                  ),
                  holder: @holder
                ) %>
              </p>
              <label>
                <%= gettext("Institution") %>
                <input type="text" id="tax-order-institution" name="order[institution]" required />
              </label>
              <label>
                <%= gettext("Amount granted") %>
                <input type="text" inputmode="decimal" class="num" name="order[amount_granted]" required />
              </label>
              <button type="submit" class="button"><%= gettext("Record order") %></button>
            </form>
          </div>

          <%!-- The list is its widget's (Sprint 42 T2): one code path draws
               it here and on a dashboard; the page adds each row's menu and
               each finding's remedy. --%>
          <TaxStatementsWidget.list entries={@snapshots}>
            <:row_action :let={row}>
              <AppShell.row_kebab
                id={"tax-row-kebab-statement-#{row.id}"}
                row={AppShell.row_name([row.institution, Format.date(row.as_of)])}
                open={@row_menu == {:statement, row.id}}
                phx-click="open_row_menu"
                phx-value-kind="statement"
                phx-value-id={row.id}
              />
            </:row_action>
            <:finding_action :let={{row, finding}}>
              <%= if order_finding?(finding) do %>
                <button type="button" class="link-button" phx-click="toggle_form" phx-value-form="order">
                  <%= gettext("Adjust the allowance orders") %>
                </button>
              <% else %>
                <button
                  type="button"
                  class="link-button"
                  phx-click="edit_statement"
                  phx-value-id={row.id}
                >
                  <%= gettext("Check against the statement") %>
                </button>
              <% end %>
            </:finding_action>
          </TaxStatementsWidget.list>

          <%!-- The configured orders behind a disclosure carrying their
               purpose line (UX-DR11 inventory, tax_live.ex:502). --%>
          <details class="tax-orders-disclosure" data-role="orders">
            <summary class="disclosure-summary">
              <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
              <%!-- One text element: the summary is a flex row, so the
                   agent's "(Agent)" must not become a flex item of its own
                   (K12, board 03). --%>
              <span data-role="orders-summary"><%= gettext("Configured allowance orders") %> · <.orders_summary orders={@orders} /></span>
            </summary>
            <p class="summary-basis">
              <%= gettext(
                "What was instructed per institution, for comparison against what the bank applied."
              ) %>
            </p>
            <ul :if={@orders != []} class="tax-orders" role="list">
              <li :for={order <- @orders} id={"tax-order-#{order.id}"}>
                <span><%= order.institution %><TaxStatementsWidget.agent_mark :if={AllowanceOrder.agent_written?(order)} lead={gettext("Allowance order by:")} /></span>
                <span class="num"><%= Format.money(order.amount_granted) %></span>
                <AppShell.row_kebab
                  id={"tax-row-kebab-order-#{order.id}"}
                  row={order.institution}
                  open={@row_menu == {:order, order.id}}
                  phx-click="open_row_menu"
                  phx-value-kind="order"
                  phx-value-id={order.id}
                />
              </li>
            </ul>
          </details>
        </section>
      </div>

      <.row_menu :if={@row_menu} menu={@row_menu} />
    </AppShell.shell>
    """
  end

  # The row menu: the shared shell, positioned on its kebab.
  attr(:menu, :any, required: true)

  defp row_menu(%{menu: {:statement, id}} = assigns) do
    assigns = assign(assigns, :id, id)

    ~H"""
    <AppShell.row_menu
      id={"tax-row-menu-statement-#{@id}"}
      trigger={"tax-row-kebab-statement-#{@id}"}
      label={gettext("Statement actions")}
    >
      <button
        type="button"
        class="row-context-menu__item"
        role="menuitem"
        phx-click="edit_statement"
        phx-value-id={@id}
      >
        <AppShell.icon name={:edit} />
        <span><%= gettext("Correct") %></span>
      </button>
      <button
        type="button"
        class="row-context-menu__item row-context-menu__item--danger"
        role="menuitem"
        phx-click="delete_statement"
        phx-value-id={@id}
        data-confirm={gettext("Delete this recorded statement?")}
      >
        <AppShell.icon name={:trash} />
        <span><%= gettext("Delete") %></span>
      </button>
    </AppShell.row_menu>
    """
  end

  defp row_menu(%{menu: {:order, id}} = assigns) do
    assigns = assign(assigns, :id, id)

    ~H"""
    <AppShell.row_menu
      id={"tax-row-menu-order-#{@id}"}
      trigger={"tax-row-kebab-order-#{@id}"}
      label={gettext("Allowance order actions")}
    >
      <button
        type="button"
        class="row-context-menu__item row-context-menu__item--danger"
        role="menuitem"
        phx-click="delete_allowance_order"
        phx-value-id={@id}
        data-confirm={gettext("Delete this allowance order?")}
      >
        <AppShell.icon name={:trash} />
        <span><%= gettext("Delete") %></span>
      </button>
    </AppShell.row_menu>
    """
  end
end
