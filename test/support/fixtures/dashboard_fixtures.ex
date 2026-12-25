defmodule Portfolixir.DashboardFixtures do
  @moduledoc """
  Stored dashboards for the tests of the dashboard page (Sprint 31 D4).

  The template „Überblick“ drew „Gesamtwert“ and „Datenqualität“ at S
  (planning board 01 ①; „Datenqualität“ still is): the total with its
  period's change, and each
  data-quality finding as a short counted line. The tests that pin the
  value card's exclusion line, its change and the data-quality line's
  full sentences read them at L (Sprint 31's M, read as L since Sprint 32
  E4), the size that draws them, from `overview_at_m!/0`: the template's
  widgets with those two at L, stored
  as the first dashboard, so `/` opens it. Since Sprint 34 C5 the template
  draws „Gesamtwert“ and „Fällig“ at M; the tests that pin them at S read
  them from `overview_until_sprint33!/0`, the layout an earlier copy keeps.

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

  # Sprint 32 E4: on Apple's families. Sprint 31's M of the two is L (the
  # figure with its course; the list of findings), the rest as the
  # template reads them.
  @layout [
    {"total_value", "L", 1, 1},
    {"data_quality", "L", 7, 1},
    {"due", "S", 1, 5},
    {"off_target", "S", 4, 5},
    {"performance", "XL", 1, 7},
    {"allocation_drift", "L", 1, 11},
    {"movers", "L", 7, 11},
    {"crashes", "L", 1, 15},
    {"bitcoin_cycle", "L", 7, 15},
    {"sale_review", "L", 1, 19},
    {"snapshots", "S", 7, 19}
  ]

  @doc """
  Stores „Überblick“ with „Gesamtwert“ and „Datenqualität“ at L as the
  first dashboard, named as the template is, and returns it.
  """
  def overview_at_m! do
    layout =
      Enum.map(@layout, fn {kind, size, col, row} ->
        %{"kind" => kind, "size" => size, "col" => col, "row" => row}
      end)

    dashboard!("Overview", layout)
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
  Stores „Überblick“ as an instance up to Sprint 33 stored it, with
  „Gesamtwert“ and „Fällig“ at S, as the first dashboard, named as the
  template is, and returns it: the tests that pin those two at S open `/`
  on it.
  """
  def overview_until_sprint33!, do: dashboard!("Overview", overview_until_sprint33_layout())

  @doc """
  The layout of „Überblick“ from Sprint 32 E4 to Sprint 33, each item as
  a read gives it back (its `settings` empty).
  """
  def overview_until_sprint33_layout do
    Enum.map(@until_sprint33, fn {kind, size, col, row} ->
      %{"kind" => kind, "size" => size, "col" => col, "row" => row, "settings" => %{}}
    end)
  end

  @doc "`overview_at_m!/0` as an ExUnit `setup` callback."
  def overview_at_m(_context) do
    overview_at_m!()
    :ok
  end
end
