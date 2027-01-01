defmodule Portfolixir.DashboardFixtures do
  @moduledoc """
  Stored dashboards for the tests of the dashboard page (Sprint 31 D4).

  Each stores its row with the context's changeset and journal entry, but
  without the lock under which a create of the context counts the dashboards
  (`Portfolixir.LockTable` row 30): a sandboxed test holds a lock until it
  ends, and every other test that creates one would wait for it.
  """

  import Portfolixir.StoredRows, only: [under_actor!: 1]

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Journal
  alias Portfolixir.Repo

  @doc """
  One widget of a layout, as a read gives it back: its kind, its size, the
  column and row of its first cell, its settings.
  """
  def item(kind, size, col, row, settings \\ %{}),
    do: %{"kind" => kind, "size" => size, "col" => col, "row" => row, "settings" => settings}

  @doc "A layout with the `{kind, size}` of `widgets` one under the other, in the first column."
  def stacked(widgets) when is_list(widgets) do
    {layout, _row} =
      Enum.map_reduce(widgets, 1, fn {kind, size}, row ->
        {item(kind, size, 1, row), row + height(size)}
      end)

    layout
  end

  @doc """
  Every registered kind in every size it takes in the grid, in the registry's
  order, as `stacked/1` layouts: as many as a layout's caps on items and rows
  need. A kind registered later is in them.
  """
  def every_kind_stacked do
    widgets =
      for kind <- Widgets.kinds(),
          size <- kind.sizes,
          match?({:ok, _dimensions}, Widgets.dimensions(size)),
          do: {kind.key, size}

    widgets
    |> Enum.chunk_while(
      [],
      fn widget, chunk ->
        if fits?([widget | chunk]),
          do: {:cont, [widget | chunk]},
          else: {:cont, Enum.reverse(chunk), [widget]}
      end,
      &{:cont, Enum.reverse(&1), []}
    )
    |> Enum.map(&stacked/1)
  end

  defp fits?(widgets) do
    rows = widgets |> Enum.map(fn {_kind, size} -> height(size) end) |> Enum.sum()
    length(widgets) <= Layout.max_items() and rows <= Layout.max_row()
  end

  defp height(size) do
    {:ok, {_width, height}} = Widgets.dimensions(size)
    height
  end

  @doc """
  Stores a dashboard called `name` with `layout`, a list of `item/5`, last in
  the menu; `view_id`, if given, is its own view.
  """
  def dashboard!(name, layout, view_id \\ nil) when is_list(layout) do
    %Dashboard{}
    |> Dashboard.changeset(%{"name" => name, "layout" => layout})
    |> Dashboard.scope_changeset(%{"view_id" => view_id})
    |> store!()
  end

  @doc "Stores a copy of the template `key` under its title, last in the menu."
  def template_copy!(key) do
    {:ok, template} = Templates.fetch(key)

    %Dashboard{}
    |> Dashboard.changeset(%{"name" => Templates.title(key), "layout" => template.layout})
    |> Dashboard.origin_changeset(key)
    |> store!()
  end

  @doc """
  The address of the starter `key`, stored as the boot stores it: the first
  dashboard of the menu that came from the template, made where none did.
  """
  @spec starter_path!(String.t()) :: String.t()
  def starter_path!(key) do
    stored = Enum.find(Dashboards.list_dashboards(), &(&1.template_key == key))
    "/dashboards/#{(stored || template_copy!(key)).id}"
  end

  @doc """
  Stores a dashboard of the one widget `kind` as a section, with `settings`,
  and answers its address.
  """
  @spec section_path!(String.t(), map()) :: String.t()
  def section_path!(kind, settings \\ %{}),
    do: "/dashboards/#{dashboard!(kind, [item(kind, "row", 1, 1, settings)]).id}"

  defp store!(changeset) do
    last = Repo.aggregate(Dashboard, :max, :position) || 0
    position = min(last + 1, Dashboard.max_position())

    {:ok, %{dashboard: dashboard}} =
      Multi.new()
      |> Multi.insert(:dashboard, Ecto.Changeset.put_change(changeset, :position, position))
      |> Journal.record(Actor.owner_ui(),
        resource_type: "dashboard",
        operation: :create,
        source: :dashboard
      )
      |> Repo.transaction()

    Dashboards.as_read(dashboard)
  end

  @doc """
  Stores `count` dashboards without a widget, one after the other in the menu,
  past the context, whose create locks and counts for each; answers them.
  """
  def fill_menu!(count) do
    under_actor!(fn ->
      for n <- 1..count,
          do: Repo.insert!(%Dashboard{name: "Synthetic #{n}", position: n, layout: []})
    end)
  end

  @doc """
  A dashboard of both crash kinds that Sprint 44 W3 retired, as the releases
  from Sprint 32 to Sprint 43 stored it, the rebounders at both sizes on the
  view `view_id`.
  """
  def crash_kinds_until_sprint44_layout(view_id) do
    [
      item("snapshots", "S", 1, 1),
      item("due", "S", 4, 1),
      item("crashes", "L", 7, 3),
      item("rebounders", "L", 1, 3, %{"view_id" => view_id}),
      item("rebounders", "XL", 1, 7, %{"view_id" => view_id})
    ]
  end

  @doc """
  `crash_kinds_until_sprint44_layout/1` as the migration of Sprint 44 W3
  leaves it: every tile in its place, in its size and with its view.
  """
  def crash_kinds_as_dips_layout(view_id) do
    [
      item("snapshots", "S", 1, 1),
      item("due", "S", 4, 1),
      item("dips", "L", 7, 3),
      item("dips", "L", 1, 3, %{"view_id" => view_id, "mode" => "recovery"}),
      item("dips", "XL", 1, 7, %{"view_id" => view_id, "mode" => "recovery"})
    ]
  end

  # „Überblick“ as the template was from Sprint 32 E4 to Sprint 33: four
  # S in the first row, Snapshots S beside the sale review. Sprint 34 C5
  # gave the template board 04's layout of the I63 set (ADR-0062's
  # amendment of 2026-12-03, point 4), where „Gesamtwert“ and „Fällig“
  # are M; a copy stored earlier keeps this one.
  @until_sprint33 [
    {"total_value", "S", 1, 1},
    {"data_quality", "S", 4, 1},
    {"due", "S", 7, 1},
    {"off_target", "S", 10, 1},
    {"performance", "XL", 1, 3},
    {"allocation_drift", "L", 1, 7},
    {"movers", "L", 7, 7},
    {"crashes", "L", 1, 11},
    {"bitcoin_cycle", "L", 7, 11},
    {"sale_review", "L", 1, 15},
    {"snapshots", "S", 7, 15}
  ]

  @doc """
  The layout of „Überblick“ from Sprint 32 E4 to Sprint 33, each item as
  a read gives it back (its `settings` empty).
  """
  def overview_until_sprint33_layout do
    Enum.map(@until_sprint33, fn {kind, size, col, row} ->
      %{"kind" => kind, "size" => size, "col" => col, "row" => row, "settings" => %{}}
    end)
  end
end
