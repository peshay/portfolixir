defmodule PortfolixirWeb.Dashboard.KeptView do
  @moduledoc """
  The view a dashboard widget opens with, and „Ansicht merken“, which stores
  it (ADR-0062's amendments of 2026-12-31, point 3, and 2027-01-01, point 3;
  Sprint 43 V2, generalised in Sprint 44 W1).

  A view is what the switches of a widget show, for the settings the registry
  names for its kind and size (`Portfolixir.Dashboards.Widgets.settings/2`):
  the figure and the level of „Performance“ at „Zeile“, the table and the
  falls of „Dips im Vergleich“, the form of „Kennzahlen“ at „Zeile“. A switch alone stores nothing: `DashboardLive`
  keeps what it shows per widget, and a look at the other view changes nothing
  the dashboard opens with. Where the two differ, the widget draws „Ansicht
  merken“, and a press stores the view in the item, all of its settings or,
  where the view is the one the kind opens with anyway, none.

  A kind joins by its settings in the registry. Nothing here names one.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets

  # The settings a view is made of, by the name a layout stores them under.
  @fields %{"mode" => :mode, "level" => :level, "depth" => :depth, "form" => :form}

  @typedoc "What a widget's switches show, a value per setting its kind keeps."
  @type t :: %{optional(:mode | :level | :depth | :form) => String.t()}

  @doc """
  The view an item of `kind` at `size` with `settings` opens with: each value
  it keeps, and the first the registry offers where none is kept or what is
  kept is no longer offered. Empty for a kind that keeps none.
  """
  @spec of(String.t(), String.t(), map()) :: t()
  def of(kind, size, settings) do
    for {name, [default | _] = offered} <- Widgets.settings(kind, size), into: %{} do
      kept = settings[name]
      {Map.fetch!(@fields, name), if(kept in offered, do: kept, else: default)}
    end
  end

  @doc "`view` with the switch of the setting `name` turned to `value`, one the registry offers."
  @spec switch(t(), String.t(), String.t()) :: t()
  def switch(view, name, value), do: Map.put(view, Map.fetch!(@fields, name), value)

  @doc """
  `settings` with `view` kept: every setting of the view, or none of them
  where `view` is the one the kind opens with anyway.
  """
  @spec keep(map(), String.t(), String.t(), t()) :: map()
  def keep(settings, kind, size, view) do
    names = kind |> Widgets.settings(size) |> Map.keys()
    others = Map.drop(settings, names)

    if view == of(kind, size, %{}),
      do: others,
      else: Map.merge(others, Map.new(names, &{&1, Map.fetch!(view, Map.fetch!(@fields, &1))}))
  end

  attr(:item, :string, required: true, doc: "the widget's key, `Widget.full_key/1`")

  attr(:menu, :boolean,
    default: false,
    doc: "an entry of the ⋯ menu instead of the head's button"
  )

  @doc "„Ansicht merken“, drawn where the switches differ from the view the widget opens with."
  def button(assigns) do
    ~H"""
    <button
      type="button"
      class={if @menu, do: "widget__menu-option widget__menu-keep", else: "widget__keep"}
      phx-click="keep_view"
      phx-value-item={@item}
      phx-value-from={@menu && "menu"}
      data-role="keep-view"
    ><%= gettext("Keep view") %></button>
    """
  end

  slot(:inner_block, required: true)

  @doc "Says what was kept. It stands before the press, so a screen reader hears it."
  def status(assigns) do
    ~H"""
    <span class="visually-hidden" role="status" data-role="keep-view-status"><%= render_slot(@inner_block) %></span>
    """
  end
end
