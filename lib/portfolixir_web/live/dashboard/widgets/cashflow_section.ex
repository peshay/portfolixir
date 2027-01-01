defmodule PortfolixirWeb.Dashboard.Widgets.CashflowSection do
  @moduledoc """
  What the sections of „Cashflow“ share (ADR-0062's second amendment of
  2027-01-01, points 1 to 3; board `ux-design-2027-01-01-sprint45/02`;
  #1611): the frame with the skeleton, the failure and the words of an empty
  section, its foot, the warning that names what no rate converts, and the
  button that shows a list's every row.

  A section shows every year over every portfolio, takes no period and no
  view, and its foot says so. **It offers no remedy of its own for a missing
  exchange rate**: a widget is one read, so the warning names what is left
  out and leads to „Konten & Depots“, where the section „Wechselkurse“
  fetches the historical series (`rates_path/0`).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget

  # The rows a list shows before „Alle … anzeigen“.
  @rows 10

  @doc "The address of the section that fetches exchange rates, on „Konten & Depots“."
  @spec rates_path() :: String.t()
  def rates_path, do: "/portfolios#exchange-rates"

  @doc "The id of a section's frame: its kind and its item's suffix."
  @spec dom_id(map()) :: String.t()
  def dom_id(item), do: "dashboard-" <> role(item) <> item.uid

  attr(:item, :map, required: true)
  attr(:title, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or the read's answer")
  attr(:excluded, :string, default: nil, doc: "what no rate converts, in words; nil without one")

  attr(:rates?, :boolean,
    default: true,
    doc:
      "whether an exchange rate brings in what is left out; without one the warning has no link"
  )

  attr(:empty, :string, default: nil, doc: "why no year has a figure; nil where one has")

  attr(:reading, :boolean,
    default: false,
    doc: "the card answers the choice before, kept in place while the new one is read"
  )

  slot(:info, required: true)
  slot(:controls)
  slot(:foot, doc: "a note of the section's own, over the warning")
  slot(:inner_block, required: true, doc: "the section's content, drawn once the answer is here")

  @doc "The frame of one of the sections."
  def frame(assigns) do
    assigns = assign(assigns, role: role(assigns.item), read?: is_map(assigns.card))

    ~H"""
    <Widget.frame id={dom_id(@item)} item={@item} title={@title} class="widget--single-form widget--cashflow" aria-busy={@reading && "true"}>
      <:info :for={line <- @info}><%= render_slot(line) %></:info>
      <:warning
        :if={@excluded}
        role={@role <> "-excluded"}
        href={if @rates?, do: rates_path()}
        link={gettext("Fetch exchange rates →")}
      ><%= @excluded %></:warning>
      <:foot :if={@foot != [] and @read?}><%= render_slot(@foot) %></:foot>
      <:controls><%= render_slot(@controls) %></:controls>
      <:shared>
        <p :if={@reading} class="recomputing-cue" role="status" data-role={@role <> "-reading"}>
          <span class="spinner"></span><%= gettext("figures of the previous comparison · loading") %>
        </p>
        <div :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role={@role <> "-skeleton"}></div>
        <p :if={@card == :error} class="hint" data-role={@role <> "-failed"}>
          <%= gettext("Couldn't load the bookings.") %>
        </p>
      </:shared>
      <:scope>
        <%= if @read?, do: gettext("All years · all portfolios · %{currency}", currency: @card.base_currency) %>
      </:scope>
      <p :if={@read? && @empty && @excluded} class="hint" data-role={@role <> "-empty"}><%= @empty %></p>
      <%!-- Bookings are missing only where none was left out for its rate. --%>
      <Missing.note
        :if={@read? && @empty && is_nil(@excluded)}
        role={@role <> "-empty"}
        ways={[Missing.booking()]}
      ><%= @empty %></Missing.note>
      <%= if @read? && is_nil(@empty), do: render_slot(@inner_block) %>
    </Widget.frame>
    """
  end

  @doc "The rows a list draws: the first ten, or every one."
  @spec cut([term()], boolean()) :: [term()]
  def cut(rows, true), do: rows
  def cut(rows, false), do: Enum.take(rows, @rows)

  attr(:item, :string, required: true, doc: "the widget's key in the page's state")
  attr(:total, :integer, required: true)
  attr(:all?, :boolean, required: true)

  @doc "„Alle … anzeigen“ under a list cut at ten rows; nothing under a shorter one."
  def show_all(assigns) do
    assigns = assign(assigns, :rows, @rows)

    ~H"""
    <button
      :if={@total > @rows}
      type="button"
      class="link-button contribution-show-all"
      data-role="cashflow-show-all"
      phx-click="cashflow_all"
      phx-value-item={@item}
      aria-expanded={to_string(@all?)}
    ><%= if @all?, do: gettext("Show fewer"), else: ngettext("Show all %{count}", "Show all %{count}", @total) %></button>
    """
  end

  defp role(%{kind: kind}), do: String.replace(kind, "_", "-")
end
