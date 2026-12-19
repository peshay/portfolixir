defmodule PortfolixirWeb.LiveMenu do
  @moduledoc """
  The menu's dashboard entries for the process that renders the shell
  (ADR-0022's amendment of 2026-11-21, point 1; ADR-0062 §3, §9; Sprint 31
  D7): the stored dashboards in their order, or, while none is stored, the
  templates (`Portfolixir.Dashboards.entries/0`, a read that writes
  nothing).

  `on_mount/4` reads them once per LiveView mount, the static render's and
  the connected one's alike, and keeps them in the process, as
  `PortfolixirWeb.PrivacyMode` keeps its mode, so `PortfolixirWeb.AppShell`
  draws them without a query per render and without an attribute on every
  page. A write that changes the list (a create, „Anpassen“, a copy from
  „Alle Widgets“) navigates to the dashboard it made, which mounts anew. A
  shell rendered outside a LiveView mount (a component rendered alone)
  offers the templates, as a fresh instance does; it reads nothing.

  `ledger_booked?/0` answers whether the ledger holds a booking, read at
  most once per mount and only when asked: Wealth's tab bar asks it while
  a starter dashboard is stored, because a dashboard draws only the
  first-run wizard while the ledger holds none (Sprint 42 closing act,
  lens 2 F2).
  """

  alias Portfolixir.Dashboards
  alias Portfolixir.Ledger

  @key :portfolixir_menu_dashboards
  @booked_key :portfolixir_menu_ledger_booked

  @doc "Reads the menu's dashboard entries for this LiveView's process."
  def on_mount(:default, _params, _session, socket) do
    put(Dashboards.entries())
    Process.delete(@booked_key)
    {:cont, socket}
  end

  @doc """
  Whether the ledger holds a booking, as this process read it first since
  its mount.
  """
  @spec ledger_booked?() :: boolean()
  def ledger_booked? do
    case Process.get(@booked_key) do
      nil ->
        booked = Ledger.any_transaction?()
        Process.put(@booked_key, booked)
        booked

      booked ->
        booked
    end
  end

  @doc "Keeps `entries` as the menu's dashboard entries of this process."
  @spec put([Dashboards.entry()]) :: [Dashboards.entry()]
  def put(entries) when is_list(entries) do
    Process.put(@key, entries)
    entries
  end

  @doc "The menu's dashboard entries of this process; the templates when none were read."
  @spec entries() :: [Dashboards.entry()]
  def entries do
    case Process.get(@key) do
      entries when is_list(entries) -> entries
      nil -> Enum.map(Dashboards.templates(), &%{type: :template, template: &1})
    end
  end
end
