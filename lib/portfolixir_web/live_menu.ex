defmodule PortfolixirWeb.LiveMenu do
  @moduledoc """
  The menu's dashboard entries for the process that renders the shell
  (ADR-0022, "The menu has three groups"; ADR-0062 §3, §9; Sprint 31
  D7): the stored dashboards in their order, or, while none is stored, the
  template „Überblick“ (`Portfolixir.Dashboards.entries/0`, a read that
  writes nothing).

  `on_mount/4` reads them once per LiveView mount, the static render's and
  the connected one's alike, and keeps them in the process, as
  `PortfolixirWeb.PrivacyMode` keeps its mode, so `PortfolixirWeb.AppShell`
  draws them without a query per render and without an attribute on every
  page. A write that changes the list (a create, „Anpassen“, a copy from
  „Alle Widgets“) navigates to the dashboard it made, which mounts anew. A
  shell rendered outside a LiveView mount (a component rendered alone)
  offers every template; it reads nothing.

  `starter/2` and `starter_path/2` find the dashboard that came from a
  template: where an address of a removed page leads
  (`PortfolixirWeb.RedirectController`), what a page of forms belongs to, and
  where a figure's line leads that names a screen and no item.
  """

  alias Portfolixir.Dashboards

  @key :portfolixir_menu_dashboards

  @doc "Reads the menu's dashboard entries for this LiveView's process."
  def on_mount(:default, _params, _session, socket) do
    put(Dashboards.entries())
    {:cont, socket}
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

  @doc """
  The stored dashboard that came from the template `key`, the first in the
  menu's order, or `nil`.
  """
  @spec starter(String.t(), [Dashboards.entry()]) :: Dashboards.Dashboard.t() | nil
  def starter(key, entries \\ entries()) do
    Enum.find_value(entries, fn
      %{type: :dashboard, dashboard: %{template_key: ^key} = dashboard} -> dashboard
      _entry -> nil
    end)
  end

  @doc """
  The address of the starter `key` with the address's `pairs`, or, where none
  is stored, of the page that offers its template, which has no use for them.
  """
  @spec starter_path(String.t(), [{String.t(), String.t()}], [Dashboards.entry()]) :: String.t()
  def starter_path(key, pairs \\ [], entries \\ entries()) do
    case {starter(key, entries), pairs} do
      {nil, _pairs} -> "/dashboards/new?template=#{key}"
      {%{id: id}, []} -> "/dashboards/#{id}"
      {%{id: id}, pairs} -> "/dashboards/#{id}?" <> URI.encode_query(pairs)
    end
  end

  @doc "The pair of a dashboard's address that names the view `view_id`, nil for Everything."
  @spec scope_pair(integer() | nil) :: {String.t(), String.t()}
  def scope_pair(view_id), do: {"scope", to_string(view_id || "total")}
end
