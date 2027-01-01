defmodule PortfolixirWeb.Dashboard.Missing do
  @moduledoc """
  What a widget says while the instance has nothing for it: what is missing,
  and the way to where it is entered (ADR-0062's third amendment of
  2027-01-01, point 5; Sprint 46 V7; board `ux-design-2027-01-01-sprint46/02`
  ③). The preview and the dashboard draw the same widget, so both say it.

  For what the operator can enter on a screen. A list that is empty because
  nothing fell into the period, and what only the API takes in, say so in the
  widget's own words.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  @typedoc "A way to where something is entered: its words and its path."
  @type way :: {String.t(), String.t()}

  attr(:role, :string, default: nil, doc: "the `data-role` of the sentence")
  attr(:ways, :list, default: [], doc: "`t:way/0`, in order")
  attr(:rest, :global, doc: "such as the grid's `data-slot`")
  slot(:inner_block, required: true, doc: "what is missing")
  slot(:more, doc: "what else it takes")

  @doc "The well in the widget's body."
  def note(assigns) do
    ~H"""
    <p class="empty-state widget-missing" data-role="widget-missing" {@rest}>
      <span data-role={@role}><%= render_slot(@inner_block) %></span>
      <%= render_slot(@more) %>
      <a :for={{words, path} <- @ways} class="widget-missing__way" href={path}><%= words %></a>
    </p>
    """
  end

  @doc """
  To the bookings, whose button opens the form for a purchase, a sale, a
  dividend or a fee.
  """
  @spec booking() :: way()
  def booking, do: {gettext("Record transaction →"), "/transactions"}

  @doc "To the import of another program's bookings."
  @spec import_file() :: way()
  def import_file, do: {gettext("Import bookings →"), "/imports"}

  @doc "To the choice of the benchmark whose falls are the crash windows."
  @spec crash_benchmark() :: way()
  def crash_benchmark, do: {gettext("Choose crash benchmark →"), "/risk#risk-crashes"}

  @doc """
  To the own rules of the view `view_id`, nil for Everything; `:here` on the
  page that holds them.
  """
  @spec own_rules(pos_integer() | nil | :here) :: way()
  def own_rules(:here), do: {gettext("Edit rules →"), "#policy-rules"}

  def own_rules(view_id),
    do: {gettext("Edit rules →"), "/risk?" <> URI.encode_query([{"view", view_id || "total"}])}

  @doc "To the form of a new snapshot."
  @spec snapshot() :: way()
  def snapshot, do: {gettext("New snapshot →"), "/snapshots?form=new"}

  @doc "To the plan editor at `path` (`AllocationDrift.edit_href/1`)."
  @spec targets(String.t()) :: way()
  def targets(path), do: {gettext("Edit targets →"), path}

  @doc "To the securities, each with its form."
  @spec securities() :: way()
  def securities, do: {gettext("Edit securities →"), "/securities"}
end
