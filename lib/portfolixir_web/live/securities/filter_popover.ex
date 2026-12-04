defmodule PortfolixirWeb.Securities.FilterPopover do
  @moduledoc "Popover for building column filters on the securities list."
  use Phoenix.LiveComponent
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.Currencies
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Catalog.SecurityFields.Field
  alias PortfolixirWeb.LiveEventGuard
  alias PortfolixirWeb.LiveParam

  # Every operator a field of the registry offers, the list's own
  # `filter[]=` whitelist in `PortfolixirWeb.SecuritiesLive`.
  @operators [:eq, :neq, :contains, :starts_with, :gt, :lt, :is_true, :is_false, :is_nil]

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> LiveEventGuard.attach()
     |> assign(:field_key, default_field_key())
     |> assign(:operator, nil)
     |> assign(:dq, nil)
     |> assign(:value, "")}
  end

  @impl true
  def update(assigns, socket) do
    field_key = assigns[:field_key] || socket.assigns.field_key
    field = SecurityFields.get(field_key)
    operator = socket.assigns.operator || default_operator(field)

    {:ok,
     socket
     |> assign(assigns)
     |> assign(:field_key, field_key)
     |> assign(:field, field)
     |> assign(:operator, operator)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id} class="popover" role="dialog" aria-label={gettext("Add filter")}>
      <div class="popover-head">
        <h3><%= gettext("Filter") %></h3>
      </div>

      <%!-- Data quality (#705): conditions that are NOT expressible as a
            column filter — stale/missing quotes are derived from the quote
            history and the logo lives in JSONB. They sit above the builder
            rather than inside it because they are one named set each, not a
            column/operator/value triple, and because the dashboard's counts
            address exactly these sets. Predicates come from
            `Catalog.DataQuality`, so this control cannot drift from the count
            or from the API. --%>
      <form id="securities-dq-form" phx-change="dq_change" phx-target={@myself}>
        <label>
          <span><%= gettext("Data quality") %></span>
          <select name="dq">
            <option value=""><%= gettext("Any") %></option>
            <%= for id <- DataQuality.ids() do %>
              <option value={id} selected={id == @dq}><%= dq_label(id) %></option>
            <% end %>
          </select>
        </label>
      </form>

      <form id="securities-filter-form" phx-change="filter_change" phx-submit="apply_filter" phx-target={@myself}>
        <label>
          <span><%= gettext("Column") %></span>
          <select name="field">
            <%= for f <- SecurityFields.filterable() do %>
              <option value={Atom.to_string(f.key)} selected={f.key == @field_key}>
                <%= f.label %>
              </option>
            <% end %>
          </select>
        </label>

        <%= if @field do %>
          <%!-- #1104 (board 02, N6 A): a boolean field has no value
               input, so its operator select is the value: it reads "Value"
               and offers the chip's two words, "yes" / "no". --%>
          <label>
            <span data-role="filter-operator-label">
              <%= if @field.type == :boolean, do: gettext("Value"), else: gettext("Operator") %>
            </span>
            <select name="operator">
              <%= for op <- @field.operators do %>
                <option value={Atom.to_string(op)} selected={op == @operator}>
                  <%= operator_label(op) %>
                </option>
              <% end %>
            </select>
          </label>

          <%= if @operator not in [:is_true, :is_false, :is_nil] do %>
            <label>
              <span><%= gettext("Value") %></span>
              <%= if @field.type == :enum do %>
                <select name="value">
                  <option value=""></option>
                  <%= for {opt_label, opt_value} <- enum_options(@field) do %>
                    <option value={opt_value} selected={@value == opt_value}><%= opt_label %></option>
                  <% end %>
                </select>
              <% else %>
                <input type={input_type(@field.type)} name="value" value={@value} />
              <% end %>
            </label>
          <% end %>
        <% end %>

        <div class="popover-actions">
          <button type="submit" class="button-primary"><%= gettext("Apply filter") %></button>
        </div>
      </form>
    </div>
    """
  end

  @impl true
  def handle_event("dq_change", %{"dq" => dq}, socket) do
    send(self(), {:dq_selected, if(DataQuality.valid?(dq), do: dq)})
    {:noreply, socket}
  end

  def handle_event("filter_change", params, socket) do
    field_key = field_or_default(params["field"], socket.assigns.field_key)
    field = SecurityFields.get(field_key)
    operator = field_operator(params["operator"], field)

    {:noreply,
     socket
     |> assign(:field_key, field_key)
     |> assign(:field, field)
     |> assign(:operator, operator)
     |> assign(:value, LiveParam.string(params["value"]) || "")}
  end

  def handle_event("apply_filter", params, socket) do
    field_key = field_or_default(params["field"], socket.assigns.field_key)
    operator = operator_or_default(params["operator"], socket.assigns.operator)
    value = LiveParam.string(params["value"]) || socket.assigns.value

    case build_filter(field_key, operator, value) do
      {:ok, filter} ->
        send(self(), {:filter_added, filter})

        {:noreply,
         socket
         |> assign(:value, "")}

      :error ->
        {:noreply, socket}
    end
  end

  # An event this component does not know, or a payload it cannot read,
  # changes nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp build_filter(nil, _op, _value), do: :error
  defp build_filter(_key, nil, _value), do: :error

  defp build_filter(key, op, _value) when op in [:is_true, :is_false, :is_nil] do
    if SecurityFields.valid_filter?(key, op, true) do
      {:ok, %{key: key, op: op, value: op == :is_true}}
    else
      :error
    end
  end

  defp build_filter(key, op, value) when is_binary(value) and value != "" do
    if SecurityFields.valid_filter?(key, op, value) do
      {:ok, %{key: key, op: op, value: String.trim(value)}}
    else
      :error
    end
  end

  defp build_filter(_, _, _), do: :error

  # A field or an operator is read against the registry's own names, so a
  # payload can name only a filterable field and a known operator; anything
  # else keeps the current choice (E25 S4, F17). No atom is looked up from
  # the payload itself.
  defp field_or_default(value, default) when is_binary(value) do
    case Enum.find(SecurityFields.filterable(), &(Atom.to_string(&1.key) == value)) do
      %Field{key: key} -> key
      nil -> default
    end
  end

  defp field_or_default(_value, default), do: default

  defp operator_or_default(value, default) when is_binary(value) do
    Enum.find(@operators, default, &(Atom.to_string(&1) == value))
  end

  defp operator_or_default(_value, default), do: default

  # The operator a changed form names, read against the field it now names:
  # switching the column posts the previous field's operator, which a boolean
  # field does not offer (`eq` from Name), so the field's default stands in
  # and the builder shows one "Value" select, never a value input beside it
  # (#1104; the γ closing act, DA1).
  defp field_operator(value, %Field{operators: operators} = field) do
    op = operator_or_default(value, nil)
    if op in operators, do: op, else: default_operator(field)
  end

  defp field_operator(_value, field), do: default_operator(field)

  defp default_field_key do
    case SecurityFields.filterable() do
      [%Field{key: key} | _] -> key
      _ -> nil
    end
  end

  defp default_operator(nil), do: nil
  defp default_operator(%Field{operators: [op | _]}), do: op
  defp default_operator(_), do: nil

  defp input_type(:integer), do: "number"
  defp input_type(:decimal), do: "number"
  defp input_type(:date), do: "date"
  defp input_type(_), do: "text"

  defp enum_options(%Field{key: :asset_class}), do: AssetClasses.options()
  defp enum_options(%Field{key: :currency_code}), do: Currencies.options()

  defp enum_options(%Field{enum_values: values}) when is_list(values) do
    Enum.map(values, fn v -> {to_string(v), v} end)
  end

  defp enum_options(_), do: []

  # The same labels the securities page shows on the active-filter chip, so
  # picking a condition and reading it back use one vocabulary.
  @doc """
  The two words a condition on a boolean field reads as (#1104, board 02,
  N6 A): the builder's options and the securities page's removable chip, so
  picking a condition and reading it back use one vocabulary.
  """
  def boolean_value_label(:is_true), do: pgettext("boolean filter", "yes")
  def boolean_value_label(:is_false), do: pgettext("boolean filter", "no")

  defp dq_label("stale_quote"),
    do: gettext("No quote in %{days} days", days: DataQuality.stale_days())

  defp dq_label("missing_quote"), do: gettext("No quote at all")
  defp dq_label("missing_logo"), do: gettext("No logo")
  defp dq_label("missing_fx"), do: gettext("Missing FX rate")
  # #1068 (D-15): the bonds the two-scales guard flags, either direction.
  defp dq_label("two_scales"), do: gettext("Priced on two scales")
  # #1101 (D-7; board 02, L2 A), #1414: the securities, held or not, whose
  # quotes contradict their bookings. A removable chip; no one-tap chip.
  defp dq_label("implausible_quote"), do: gettext("Quote does not match bookings")
  # --- S35 L2 begin ---
  # #1494 (N-06): the securities whose stored asset class is none of the
  # classes. A removable chip; no one-tap chip.
  defp dq_label("asset_class_outside_set"), do: gettext("Asset class outside the set")
  # --- S35 L2 end ---
  # #1415 (Sprint 28 Q3; board ux-design-2026-11-08-sprint28/05): the
  # securities whose provider stated another currency, the chip's words.
  defp dq_label("currency_mismatch"), do: gettext("Currency mismatch")

  defp operator_label(:eq), do: gettext("equals")
  defp operator_label(:neq), do: gettext("not equal")
  defp operator_label(:contains), do: gettext("contains")
  defp operator_label(:starts_with), do: gettext("starts with")
  defp operator_label(:gt), do: gettext("greater than")
  defp operator_label(:lt), do: gettext("less than")
  defp operator_label(op) when op in [:is_true, :is_false], do: boolean_value_label(op)
  defp operator_label(:is_nil), do: gettext("is unclassified")
  defp operator_label(other), do: to_string(other)
end
