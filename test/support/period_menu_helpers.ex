defmodule PortfolixirWeb.PeriodMenuHelpers do
  @moduledoc """
  The dashboard's period picked, and an own one made or changed, as the
  operator does it (Sprint 32 T4; board 04): a chip of the quick choice where
  the bar shows one, else the menu's button, then the period in the menu.
  """
  import Phoenix.LiveViewTest

  @doc "Picks `period` on the dashboard `view`, through the bar or its menu."
  @spec pick_period(term(), String.t()) :: String.t()
  def pick_period(view, period) do
    chip = "[data-role='dashboard-period'] button[data-period='#{period}']"

    if has_element?(view, chip) do
      view |> element(chip) |> render_click()
    else
      open_period_menu(view)

      view
      |> element("[data-role='period-option'][data-period='#{period}']")
      |> render_click()
    end
  end

  @doc "Opens the menu of the bar's button, where it is not open."
  @spec open_period_menu(term()) :: :ok
  def open_period_menu(view) do
    unless has_element?(view, "#dashboard-period-menu"),
      do: view |> element("[data-role='period-menu-toggle']") |> render_click()

    :ok
  end

  @doc """
  Pins `period` on the widget `widget` (a selector of its frame) as the
  operator does (Sprint 32 T5): its ⋯ „Zeitraum festpinnen …“, then the
  period in the menu it opens.
  """
  @spec pin_widget_period(term(), String.t(), String.t()) :: String.t()
  def pin_widget_period(view, widget, period) do
    open_pin_menu(view, widget)

    view
    |> element("#dashboard-period-menu [data-role='period-option'][data-period='#{period}']")
    |> render_click()
  end

  @doc "Opens the menu for the widget `widget` (a selector of its frame) from its ⋯."
  @spec open_pin_menu(term(), String.t()) :: String.t()
  def open_pin_menu(view, widget),
    do: view |> element(widget <> " [data-role='pin-menu']") |> render_click()

  @doc """
  Opens the dialog of an own period from the open menu: `:new` for one to
  make, else the key (`saved:<id>`) of the one to change.
  """
  @spec open_period_dialog(term(), :new | String.t()) :: String.t()
  def open_period_dialog(view, :new),
    do: view |> element("[data-role='period-add']") |> render_click()

  def open_period_dialog(view, key),
    do: view |> element("[data-role='period-edit'][data-period='#{key}']") |> render_click()

  @doc """
  Saves the open dialog with `fields` (`:name`, `:from`, `:to`, `:quick`,
  `:to_mode`), the days as typed; without a `:to_mode` the period runs to
  today.
  """
  @spec save_period(term(), keyword()) :: String.t()
  def save_period(view, fields) do
    view
    |> form("#period-form", period: Map.new([to_mode: "today"] ++ fields))
    |> render_submit()
  end

  @doc "The dashboard's active period, as its bar names it."
  @spec active_period(term()) :: String.t() | nil
  def active_period(view) do
    view
    |> render()
    |> Floki.parse_document!()
    |> Floki.find("[data-role='period-menu-root']")
    |> Floki.attribute("data-active-period")
    |> List.first()
  end
end
