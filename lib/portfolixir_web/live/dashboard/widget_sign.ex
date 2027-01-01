defmodule PortfolixirWeb.Dashboard.WidgetSign do
  @moduledoc """
  The sign of a widget's form (ADR-0062's third amendment of 2027-01-01,
  point 4; Sprint 46 V2; board `ux-design-2027-01-01-sprint46/02`): a small
  drawing beside a kind's name in the choice of widgets, one per form, the
  form named by the registry (`Portfolixir.Dashboards.Widgets`, `form`).

  Drawn in code in the theme's colours, not photographed (plan D-4): a
  picture of a widget would need two themes, two languages and a run of the
  gallery for every change. It says nothing a screen reader needs, as the
  kind's name and its sentence stand beside it.

  The parts carry a class each, coloured by `app.css` („Sprint 46, lane V“).
  """
  use Phoenix.Component

  @forms ~w(number line bars target falls heat ring table list dates)

  @doc "The forms there is a sign for."
  @spec forms() :: [String.t()]
  def forms, do: @forms

  attr(:form, :string, required: true, values: @forms)

  @doc "The sign of `form`, 56 by 40, hidden from a screen reader."
  def sign(assigns) do
    ~H"""
    <svg class="widget-sign" data-form={@form} viewBox="0 0 56 40" width="56" height="40" aria-hidden="true" focusable="false"><.drawing form={@form} /></svg>
    """
  end

  attr(:form, :string, required: true)

  defp drawing(%{form: "number"} = assigns) do
    ~H"""
    <path class="widget-sign__ink" stroke-width="7" d="M9 14h24" /><path class="widget-sign__line" stroke-width="3.5" d="M9 27h34" />
    """
  end

  defp drawing(%{form: "line"} = assigns) do
    ~H"""
    <path class="widget-sign__accent" stroke-width="2.5" d="M6 29 15 21l8 5 9-12 8 6 10-11" />
    """
  end

  defp drawing(%{form: "bars"} = assigns) do
    ~H"""
    <path class="widget-sign__accent" stroke-width="5" d="M10 20v-9M19 20v-5M28 20v-9M37 20v-5M46 20v-9" /><path class="widget-sign__muted" stroke-width="5" d="M19 21v11M46 21v5" />
    """
  end

  defp drawing(%{form: "target"} = assigns) do
    ~H"""
    <path class="widget-sign__accent" stroke-width="6" d="M8 13h22M8 27h34" /><path class="widget-sign__ink" stroke-width="2.5" d="M38 7v12M30 21v12" />
    """
  end

  defp drawing(%{form: "falls"} = assigns) do
    ~H"""
    <path class="widget-sign__loss" fill-opacity="0.25" d="M12 6h8v28h-8zM32 6h5v28h-5z" /><path class="widget-sign__accent" stroke-width="2.5" d="M6 14l7-3 6 14 6-10 8-4 4 10 5-9 8-4" />
    """
  end

  defp drawing(%{form: "heat"} = assigns) do
    ~H"""
    <rect
      :for={{x, y, class, strength} <- heat_cells()}
      class={class}
      x={x}
      y={y}
      width="9"
      height="7.5"
      rx="1.5"
      fill-opacity={strength}
    />
    """
  end

  defp drawing(%{form: "ring"} = assigns) do
    ~H"""
    <circle class="widget-sign__line" stroke-width="6" cx="28" cy="20" r="11" /><path class="widget-sign__accent" stroke-width="6" d="M28 9a11 11 0 0 1 9.5 16.5" />
    """
  end

  defp drawing(%{form: "table"} = assigns) do
    ~H"""
    <path class="widget-sign__muted" stroke-width="3" d="M8 12h22M8 20h18M8 28h24" /><path class="widget-sign__accent" stroke-width="3" d="M40 12h8M42 20h6M39 28h9" />
    """
  end

  defp drawing(%{form: "list"} = assigns) do
    ~H"""
    <path class="widget-sign__accent" stroke-width="5" d="M8 12h5M8 20h5M8 28h5" /><path class="widget-sign__muted" stroke-width="3" d="M19 12h28M19 20h20M19 28h25" />
    """
  end

  defp drawing(%{form: "dates"} = assigns) do
    ~H"""
    <path class="widget-sign__line" stroke-width="2.5" d="M14 9h28v23h-28z" /><path class="widget-sign__ink" stroke-width="5" d="M14 11h28" /><path class="widget-sign__accent" stroke-width="5" d="M31 25h5" /><path class="widget-sign__muted" stroke-width="3" d="M20 19h4M32 19h4M20 25h4" />
    """
  end

  # Twelve cells, four a row, falls and rises of different strength.
  defp heat_cells do
    for i <- 0..11 do
      {8 + rem(i, 4) * 10.5, 7 + div(i, 4) * 9,
       if(rem(i, 5) == 2, do: "widget-sign__loss", else: "widget-sign__gain"),
       Enum.at([0.2, 0.34, 0.49, 0.63, 0.77], rem(i * 7, 5))}
    end
  end
end
