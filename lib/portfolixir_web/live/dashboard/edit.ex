defmodule PortfolixirWeb.Dashboard.Edit do
  @moduledoc """
  The dashboard's edit mode, held in the page (ADR-0062 §2, §7; idea board
  `ux-design-2026-11-21-idea-i56` 03, its edit-mode frame; Sprint 31 D6).

  An edit is the layout being edited, on the server, beside the stored
  dashboard it will replace (its name and the lock_version the page read)
  and the layout as read. Each step builds the next layout — a move, a
  drop, a resize and an add through the context's arrangement
  (`Portfolixir.Dashboards.arrange_layout/2`; ADR-0062's amendment of
  2026-11-25, point 1: the others make room, then the gaps close) — and
  validates it with `Portfolixir.Dashboards.validate_layout/2`; a step
  that is refused is not applied, and the step answers the sentence a
  screen reader says instead. Nothing here writes: the page saves the edit
  once, on „Fertig“, as one replace
  (`Portfolixir.Dashboards.replace_dashboard/4`), so a drag is not a
  journal entry.

  Each applied step keeps the edit before it (`previous`), so „Rückgängig“
  and Ctrl+Z take back that one step (`undo/1`), and the keys of the
  widgets it moved (`moved`), which the page marks until the next step
  (Sprint 32 E2; planning board `ux-design-2026-11-25-sprint32/01` ③).

  Every item carries a **key**, a whole number that stays with it for the
  whole edit, so the handle a keyboard is on keeps its id while its widget
  moves through the reading order, and an event names an item that a
  removal did not shift. The keys are the page's, never stored.

  The steps:

    * **move** one grid step (column ±1, row ±1; the arrow keys on the
      handle) and **place** at a column and row (a drag on the wide grid):
      the widget lands there and what it covers makes room; only a place
      off the grid is refused;
    * **resize** to a grid size its kind takes (`full` is a page, never a
      choice); a size that would leave the grid at the item's column moves
      it left as far as it needs, and what it covers makes room; pressed
      where the dashboard draws no 12-column grid, it keeps every other
      widget in the reading order (laid out again in the order before the
      step where making room would change it, or where making room moved
      only the widget sized and the layout laid out again would end lower,
      with more empty cells; the S39 closing act);
    * **remove**, after which the gaps close; **add** a kind in one of its
      grid sizes at the first free place, row by row, column by
      column (`Portfolixir.Dashboards.Layout.first_free/2`, as „Alle
      Widgets“ adds one); the 41st widget and a grid with no place up to
      row 200 are refused;
    * **reorder** up or down in reading order (the compact class, ADR-0062
      §7: no placement on a grid the window does not show). The mapping
      back onto the grid is deterministic: the item **swaps places** with
      its neighbour in reading order (each takes the other's column and
      row), which keeps every other item where it is; where the two differ
      in size so that the swap would overlap or leave the grid, the whole
      layout is **laid out again in the new reading order**, each item
      after the place of the item before it, in the first row where it
      fits, at the place of that row from which the items after it end
      highest (the first of equals), which keeps the new order as the
      reading order. Then the gaps close in that order: each item rises as far as
      it stays after the one before it (the S39 closing act), so a swap
      leaves no empty band on the grid.

  An edit also holds the **name** in the bar's „Name“ field (Sprint 34 E1,
  #1567; ADR-0062's amendment of 2026-12-03, point 5), read as the screens
  show it (`Portfolixir.Dashboards.display_name/1`). „Fertig“ stores it
  with the layout in one replace; an unchanged name sends the stored one,
  so an unrenamed starter stays unrenamed. „Zurücksetzen“ restores it.

  And it holds the dashboard's **place in the menu**, from 1 to the number of
  stored dashboards (`Portfolixir.Dashboards.menu_place/1`), as the bar's
  „Platz im Menü“ shows it. „Fertig“ sends it only where another than the
  one read was chosen (`new_place/1`), so a save that leaves it alone never
  undoes a move made elsewhere; „Zurücksetzen“ restores it.

  An edit begins from the stored layout with the items of kinds the
  registry no longer holds left out (the page draws none of them) and a
  view id that went stale dropped, as the next save would drop it (§2).
  """
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.Widget

  @columns 12

  alias Portfolixir.Dashboards.Arrange

  defstruct [
    :dashboard,
    :read,
    :layout,
    :keys,
    :next_key,
    :name,
    :read_name,
    :place,
    :read_place,
    :places,
    stale: nil,
    previous: nil,
    moved: [],
    settings: %{}
  ]

  @type t :: %__MODULE__{
          dashboard: Dashboard.t(),
          read: [map()],
          layout: [map()],
          keys: [pos_integer()],
          next_key: pos_integer(),
          name: String.t(),
          read_name: String.t(),
          place: pos_integer() | nil,
          read_place: pos_integer() | nil,
          places: non_neg_integer(),
          stale: Dashboard.t() | nil,
          previous:
            %{
              layout: [map()],
              keys: [pos_integer()],
              next_key: pos_integer(),
              key: pos_integer() | nil
            }
            | nil,
          moved: [pos_integer()],
          settings: %{pos_integer() => map()}
        }

  @typedoc """
  A step's answer: the next edit with the sentence to announce and the key
  of the widget the step acted on, where its feedback stands and the focus
  goes (`nil`: none is left); or the sentence that says why the step was
  refused, with the key of the widget it was asked of (`nil` for an add,
  which has none yet); or `:error` for an item or a value the edit does
  not hold.

  A sentence is a string, or its parts in order (`t:say/0`): a part
  `{:hidden, text}` is drawn for a screen reader only (a resize's column
  and row, the S32 closing act; board 01 ③).
  """
  @type step ::
          {:ok, t(), say(), pos_integer() | nil}
          | {:refused, String.t(), pos_integer() | nil}
          | :error

  @typedoc "A step's sentence: a string, or its parts, `{:hidden, text}` for a screen reader only."
  @type say :: String.t() | [String.t() | {:hidden, String.t()}]

  @typedoc "A dashboard's place in the menu and the menu's places (`Dashboards.menu_place/1`)."
  @type menu :: {pos_integer() | nil, non_neg_integer()}

  @doc "Begins an edit of the stored `dashboard`, which stands in the menu as `menu` says."
  @spec start(Dashboard.t(), menu()) :: t()
  def start(%Dashboard{} = dashboard, {place, places}) do
    layout = read_layout(dashboard)

    keys = Enum.to_list(1..length(layout)//1)
    name = Dashboards.display_name(dashboard)

    %__MODULE__{
      dashboard: dashboard,
      name: name,
      read_name: name,
      place: place,
      read_place: place,
      places: places,
      read: layout,
      layout: layout,
      keys: keys,
      next_key: length(layout) + 1,
      settings: settings(keys, layout)
    }
  end

  # What each stored widget keeps, by its key: a size back to one that takes
  # it brings it back (`kept_again/2`).
  defp settings(keys, layout) do
    for {key, %{"settings" => %{} = settings}} <- Enum.zip(keys, layout),
        into: %{},
        do: {key, settings}
  end

  # The stored layout as an edit reads it: the kinds the registry holds,
  # normalised as the next save would store it.
  defp read_layout(%Dashboard{} = dashboard) do
    registered = Enum.filter(dashboard.layout, &match?({:ok, _}, Widgets.fetch(&1["kind"])))

    case Dashboards.validate_layout(registered, stored: dashboard.layout) do
      {:ok, normalized} -> normalized
      {:error, _refusal} -> registered
    end
  end

  @doc "The edited layout, name and place discarded: all as read, the edit still open."
  @spec reset(t()) :: t()
  def reset(%__MODULE__{} = edit) do
    %{
      edit
      | layout: edit.read,
        name: edit.read_name,
        place: edit.read_place,
        keys: Enum.to_list(1..length(edit.read)//1),
        stale: nil,
        previous: nil,
        moved: []
    }
    |> Map.put(:next_key, length(edit.read) + 1)
    |> then(&%{&1 | settings: settings(&1.keys, &1.layout)})
  end

  @doc """
  „Rückgängig“ (and Ctrl+Z): the edit as it was before the last step, that
  one step only; the widgets the undo moves back are marked. `:error` when
  no step is left to take back.
  """
  @spec undo(t()) :: {:ok, t(), String.t(), pos_integer() | nil} | :error
  def undo(
        %__MODULE__{previous: %{layout: layout, keys: keys, next_key: next_key} = previous} = edit
      ) do
    restored = %{
      edit
      | layout: layout,
        keys: keys,
        next_key: next_key,
        previous: nil,
        moved: List.delete(moved_keys(edit.layout, edit.keys, layout, keys), previous.key)
    }

    key = if previous.key in keys, do: previous.key

    {:ok, restored, gettext("Last step undone"), key}
  end

  def undo(%__MODULE__{}), do: :error

  @doc "Whether a step can be taken back."
  @spec undoable?(t()) :: boolean()
  def undoable?(%__MODULE__{previous: previous}), do: not is_nil(previous)

  @doc """
  Whether the edited layout, name or place differs from the one read: the
  name typed, trimmed as the save trims it, against the name as shown.
  """
  @spec changed?(t()) :: boolean()
  def changed?(%__MODULE__{layout: layout, read: read} = edit),
    do: layout != read or renamed?(edit) or new_place(edit) != nil

  # The S34 closing act (correctness lens, finding 4): „Überblick “ with a
  # space is the name as shown, no rename; the raw comparison stored it and
  # the starter stopped following the page's language.
  defp renamed?(%__MODULE__{name: name, read_name: read_name}),
    do: String.trim(name) != read_name

  @doc "The name typed into the bar's „Name“ field (any text; the save checks it)."
  @spec rename(t(), term()) :: t()
  def rename(%__MODULE__{} = edit, name) when is_binary(name), do: %{edit | name: name}
  def rename(%__MODULE__{} = edit, _name), do: edit

  @doc """
  The name „Fertig“ sends: the typed one, or, while it is, trimmed, the
  name as read, the stored one (`display_name/1` may show a starter's
  template title in the page's language, which is not what is stored).
  """
  @spec stored_name(t()) :: String.t()
  def stored_name(%__MODULE__{name: name, dashboard: dashboard} = edit),
    do: if(renamed?(edit), do: name, else: dashboard.name)

  @doc "The place chosen in the bar's „Platz im Menü“; `nil`, no place of the menu, changes nothing."
  @spec put_place(t(), pos_integer() | nil) :: t()
  def put_place(%__MODULE__{} = edit, nil), do: edit
  def put_place(%__MODULE__{} = edit, place), do: %{edit | place: place}

  @doc "The place „Fertig“ sends: the one chosen, or `nil` while it is the one read."
  @spec new_place(t()) :: pos_integer() | nil
  def new_place(%__MODULE__{place: place, read_place: place}), do: nil
  def new_place(%__MODULE__{place: place}), do: place

  @doc """
  The edit in the menu as it stands now: a place chosen is kept, at most the
  menu's last; an untouched one follows the stored one.
  """
  @spec in_menu(t(), menu()) :: t()
  def in_menu(%__MODULE__{} = edit, {read_place, places}) do
    place = if chosen = new_place(edit), do: min(chosen, places), else: read_place
    %{edit | place: place, read_place: read_place, places: places}
  end

  @doc """
  The save was refused as stale: `stored` is the dashboard as stored now,
  which the page shows beside the edit.
  """
  @spec stale(t(), Dashboard.t()) :: t()
  def stale(%__MODULE__{} = edit, %Dashboard{} = stored), do: %{edit | stale: stored}

  @doc """
  „Weiter bearbeiten“ after a stale save: the edit continues on the stored
  dashboard (its lock_version; its name unless one was typed; its place in
  `menu` unless one was chosen, `in_menu/2`), so the next „Fertig“ replaces
  the stored version, which the operator has seen. Its layout becomes the
  layout as read, normalised as `start/1` reads one, so „Zurücksetzen“
  goes back to the stored version and „Fertig“ compares with it (Sprint
  31 closing act, order lens O1).
  """
  @spec rebase(t(), menu()) :: t()
  def rebase(%__MODULE__{stale: %Dashboard{} = stored} = edit, menu) do
    read_name = Dashboards.display_name(stored)
    # A name typed before the stale save is kept; an untouched one follows
    # the stored version's.
    name = if renamed?(edit), do: edit.name, else: read_name

    %{
      edit
      | dashboard: stored,
        read: read_layout(stored),
        name: name,
        read_name: read_name,
        stale: nil
    }
    |> in_menu(menu)
  end

  def rebase(%__MODULE__{} = edit, _menu), do: edit

  @doc "The key of the item a page event names (a whole number or its digits), or `nil`."
  @spec key(t(), term()) :: pos_integer() | nil
  def key(%__MODULE__{keys: keys}, raw) do
    key = PortfolixirWeb.LiveParam.integer(raw, 1..max(Enum.max(keys, fn -> 1 end), 1))
    if key in keys, do: key
  end

  @doc "The key of the item at `index` in the edited layout."
  @spec key_at(t(), non_neg_integer()) :: pos_integer() | nil
  def key_at(%__MODULE__{keys: keys}, index), do: Enum.at(keys, index)

  # --- the steps -------------------------------------------------------------

  @doc "Moves the item `key` one grid step `:left`, `:right`, `:up` or `:down`."
  @spec move(t(), pos_integer(), :left | :right | :up | :down) :: step()
  def move(%__MODULE__{} = edit, key, direction) do
    with {:ok, index, item} <- fetch(edit, key) do
      {dc, dr} = step(direction)
      col = item["col"] + dc
      row = item["row"] + dr
      title = title(item)

      case arranged(edit, key, {:move, index, {col, row}}) do
        {:ok, next} ->
          {:ok, next,
           with_moved(
             gettext("%{widget} moved %{direction}, column %{col}, row %{row}",
               widget: title,
               direction: direction(direction),
               col: col,
               row: row
             ),
             next
           ), key}

        {:refused, reason} ->
          {:refused,
           gettext("%{widget} can't move %{direction}: %{reason}.",
             widget: title,
             direction: direction(direction),
             reason: reason
           ), key}
      end
    end
  end

  @doc "Places the item `key` at `col` and `row` (a drop on the wide grid)."
  @spec place(t(), pos_integer(), term(), term()) :: step()
  def place(%__MODULE__{} = edit, key, col, row) when is_integer(col) and is_integer(row) do
    with {:ok, index, item} <- fetch(edit, key) do
      title = title(item)

      case arranged(edit, key, {:move, index, {col, row}}) do
        {:ok, next} ->
          {:ok, next,
           with_moved(
             gettext("%{widget} placed at column %{col}, row %{row}",
               widget: title,
               col: col,
               row: row
             ),
             next
           ), key}

        {:refused, reason} ->
          {:refused,
           gettext("%{widget} can't go to column %{col}, row %{row}: %{reason}.",
             widget: title,
             col: col,
             row: row,
             reason: reason
           ), key}
      end
    end
  end

  def place(_edit, _key, _col, _row), do: :error

  @doc """
  Sizes the item `key` to `size`, one of its kind's grid sizes; where the
  size would leave the grid at its column, the item moves left as far as
  it needs; what it then covers makes room.

  `order` says where the switch was pressed: `:grid` (the default) on the
  12-column grid, where the others make room as the grid shows them;
  `:reading` where the dashboard draws no 12-column grid, which shows only
  the reading order, so a size changes the widget in place: where the
  others' making room would change the reading order, the layout is laid
  out again in the order before the step, as a reorder lays it out (the
  S39 closing act; ADR-0062 §7 as amended on 2026-12-08, point 3) —
  unless making room kept every other widget in its order and ends
  higher than that layout: the order before the step is then not to be
  had without holes, and the grid's answer is kept.
  """
  @spec resize(t(), pos_integer(), term(), :grid | :reading) :: step()
  def resize(%__MODULE__{} = edit, key, size, order \\ :grid) do
    with {:ok, index, item} <- fetch(edit, key),
         true <- is_binary(size) and size in grid_sizes(item["kind"]) do
      title = title(item)

      case resized(edit, key, index, size, order) do
        {:ok, next} ->
          next = kept_again(next, key)
          {:ok, _index, placed} = fetch(next, key)

          # Board 01 ③'s words are seen („Gesamtwert ist jetzt M“); the
          # column and the row are said to a screen reader only.
          {:ok, next,
           with_moved(
             [
               gettext("%{widget} is now %{size}",
                 widget: title,
                 size: Widget.size_label(size)
               ),
               {:hidden,
                " · " <>
                  gettext("column %{col}, row %{row}", col: placed["col"], row: placed["row"])}
             ],
             next
           ), key}

        {:refused, reason} ->
          {:refused,
           gettext("%{widget} can't take size %{size}: %{reason}.",
             widget: title,
             size: Widget.size_label(size),
             reason: reason
           ), key}
      end
    else
      _not_a_size -> :error
    end
  end

  # The size dropped what it does not take (`Layout.sized/2`); what the widget
  # kept as it was read and the new size takes stands again, so „Zeile“, L and
  # „Zeile“ in one edit leave a kept view as it was.
  defp kept_again(%__MODULE__{} = edit, key) do
    {:ok, index, item} = fetch(edit, key)
    takes = item["kind"] |> Widgets.settings(item["size"]) |> Map.keys()

    case edit.settings |> Map.get(key, %{}) |> Map.take(takes) do
      none when none == %{} ->
        edit

      kept ->
        item = Map.update(item, "settings", kept, &Map.merge(kept, &1))
        %{edit | layout: List.replace_at(edit.layout, index, item)}
    end
  end

  # The resize arranged by the context's rule. Off the grid (`:reading`),
  # where that rule changed the reading order, the layout laid out again in
  # the order before the step instead, unless the rule kept every other
  # widget in its order and its layout is the shorter one: then the order
  # before the step cannot be kept without holes the rule's layout does not
  # have (the S39 closing act, UAT: „Abseits des Ziels“ S → L on
  # „Überblick“ kept the order and left 30 empty cells, the XL at row 7).
  defp resized(edit, key, index, size, :reading) do
    order = reading_keys(edit)

    case arranged(edit, key, {:resize, index, size}) do
      {:ok, next} = kept ->
        cond do
          reading_keys(next) == order ->
            kept

          List.delete(reading_keys(next), key) == List.delete(order, key) ->
            shorter(kept, reflowed(edit, key, index, size, order))

          true ->
            reflowed(edit, key, index, size, order)
        end

      refused ->
        refused
    end
  end

  defp resized(edit, key, index, size, _grid), do: arranged(edit, key, {:resize, index, size})

  # The arranged layout where it ends higher than the reflowed one (fewer
  # empty cells, the widgets' cells being the same), else the reflowed one,
  # which keeps the order before the step.
  defp shorter({:ok, arranged} = kept, {:ok, reflowed} = flowed),
    do: if(foot(arranged) < foot(reflowed), do: kept, else: flowed)

  defp shorter(kept, {:refused, _reason}), do: kept

  # The last row a widget of the edit's layout covers.
  defp foot(%__MODULE__{layout: layout}) do
    layout
    |> Enum.map(fn item ->
      {:ok, {_width, height}} = Widgets.dimensions(item["size"])
      item["row"] + height - 1
    end)
    |> Enum.max(fn -> 0 end)
  end

  defp reflowed(edit, key, index, size, order) do
    sized = %{edit | layout: List.update_at(edit.layout, index, &Layout.sized(&1, size))}

    case reflow(sized, order) do
      {:ok, next} -> {:ok, stepped(edit, key, next)}
      nil -> {:refused, reason(:no_room)}
    end
  end

  @doc """
  Removes the item `key`, then the gaps close; the feedback and the focus
  go to the next item in reading order, else the one before it, else
  nowhere (`nil`).
  """
  @spec remove(t(), pos_integer()) :: step()
  def remove(%__MODULE__{} = edit, key) do
    with {:ok, index, item} <- fetch(edit, key) do
      order = reading_keys(edit)
      at = Enum.find_index(order, &(&1 == key))
      focus = Enum.at(order, at + 1) || (at > 0 && Enum.at(order, at - 1)) || nil
      keys = List.delete_at(edit.keys, index)

      {:ok, layout} = Arrange.settle(List.delete_at(edit.layout, index))

      next =
        stepped(edit, key, %{edit | layout: layout, keys: keys})

      {:ok, next, with_moved(gettext("%{widget} removed", widget: title(item)), next), focus}
    end
  end

  @doc """
  Adds the kind `kind` in `size` at the first free place, row by row, column
  by column; `:error` for a size the kind does not take on the grid.
  """
  @spec add(t(), term(), term()) :: step()
  def add(%__MODULE__{} = edit, kind, size) do
    with {:ok, registered} <- Widgets.fetch(kind),
         true <- size in grid_sizes(registered.key) do
      case Layout.first_free(edit.layout, size) do
        {:ok, %{"col" => col, "row" => row}} ->
          added(edit, registered.key, size, {col, row})

        {:error, :too_many_items} ->
          {:refused,
           gettext("%{widget} can't be added: a dashboard holds at most 40 widgets.",
             widget: Widgets.title(registered.key)
           ), nil}

        {:error, _no_room} ->
          {:refused,
           gettext("%{widget} can't be added: the grid has no free place.",
             widget: Widgets.title(registered.key)
           ), nil}
      end
    else
      _unknown -> :error
    end
  end

  @doc """
  Moves the item `key` one place `:up` or `:down` in reading order (the
  compact class's reorder; the moduledoc gives the mapping onto the grid).
  """
  @spec reorder(t(), pos_integer(), :up | :down) :: step()
  def reorder(%__MODULE__{} = edit, key, direction) when direction in [:up, :down] do
    with {:ok, _index, item} <- fetch(edit, key) do
      order = reading_keys(edit)
      at = Enum.find_index(order, &(&1 == key))
      to = if direction == :up, do: at - 1, else: at + 1
      title = title(item)

      cond do
        to < 0 ->
          {:refused, gettext("%{widget} is already first.", widget: title), key}

        to >= length(order) ->
          {:refused, gettext("%{widget} is already last.", widget: title), key}

        true ->
          other = Enum.at(order, to)
          new_order = order |> List.replace_at(at, other) |> List.replace_at(to, key)

          case swap(edit, key, other) || reflow(edit, new_order) do
            {:ok, reordered} ->
              reordered = close_gaps(reordered)
              next = stepped(edit, key, reordered)

              {:ok, next,
               gettext("%{widget} moved %{direction}, position %{position} of %{total}",
                 widget: title,
                 direction: direction(direction),
                 position: to + 1,
                 total: length(order)
               ), key}

            nil ->
              {:refused,
               gettext("%{widget} can't move %{direction}: %{reason}.",
                 widget: title,
                 direction: direction(direction),
                 reason: gettext("the grid has no free place")
               ), key}
          end
      end
    end
  end

  defp added(edit, kind, size, {col, row}) do
    item = %{"kind" => kind, "size" => size, "col" => col, "row" => row, "settings" => %{}}
    key = edit.next_key
    grown = %{edit | keys: edit.keys ++ [key], next_key: key + 1}

    case arranged(grown, key, {:add, item}, edit) do
      {:ok, next} ->
        {:ok, next,
         with_moved(
           gettext("%{widget} added at column %{col}, row %{row}, size %{size}",
             widget: Widgets.title(kind),
             col: col,
             row: row,
             size: Widget.size_label(size)
           ),
           next
         ), key}

      {:refused, _reason} ->
        :error
    end
  end

  # --- the layout in reading order --------------------------------------------

  @doc "The keys in reading order (row, then column; ADR-0062 §4)."
  @spec reading_keys(t()) :: [pos_integer()]
  def reading_keys(%__MODULE__{layout: layout, keys: keys}) do
    layout
    |> Enum.zip(keys)
    |> Enum.sort_by(fn {item, _key} -> {item["row"], item["col"]} end)
    |> Enum.map(&elem(&1, 1))
  end

  @doc "A kind's grid sizes, in the registry's order (`full` is never one)."
  @spec grid_sizes(term()) :: [String.t()]
  def grid_sizes(kind) do
    case Widgets.fetch(kind) do
      {:ok, registered} ->
        Enum.filter(registered.sizes, &match?({:ok, _}, Widgets.dimensions(&1)))

      :error ->
        []
    end
  end

  # --- helpers ----------------------------------------------------------------

  defp fetch(edit, key) do
    case Enum.find_index(edit.keys, &(&1 == key)) do
      nil -> :error
      index -> {:ok, index, Enum.at(edit.layout, index)}
    end
  end

  defp step(:left), do: {-1, 0}
  defp step(:right), do: {1, 0}
  defp step(:up), do: {0, -1}
  defp step(:down), do: {0, 1}

  defp direction(:left), do: pgettext("move direction", "left")
  defp direction(:right), do: pgettext("move direction", "right")
  defp direction(:up), do: pgettext("move direction", "up")
  defp direction(:down), do: pgettext("move direction", "down")

  defp title(item), do: Widgets.title(item["kind"]) || item["kind"]

  # The layout arranged after `action` (the context's rule: the item acted
  # on keeps its place, the others make room, the gaps close), validated;
  # the step kept as `previous` (taken from `before`, the edit before an
  # add grew its keys) and the keys of the widgets it moved marked. A
  # refusal answers the reason in words.
  defp arranged(edit, key, action, before \\ nil) do
    with {:ok, layout} <- Dashboards.arrange_layout(edit.layout, action),
         {:ok, layout} <- validate(edit, layout) do
      {:ok, stepped(before || edit, key, %{edit | layout: layout})}
    else
      {:error, refusal} -> {:refused, reason(refusal)}
    end
  end

  # `next` with the step taken from `before` kept for „Rückgängig“ and the
  # widgets it moved, all but the one acted on (`key`), marked.
  defp stepped(before, key, next) do
    %{
      next
      | previous: %{layout: before.layout, keys: before.keys, next_key: before.next_key, key: key},
        moved: List.delete(moved_keys(before.layout, before.keys, next.layout, next.keys), key)
    }
  end

  # The keys whose place differs between two layouts (an item in one only
  # is not counted).
  defp moved_keys(layout_a, keys_a, layout_b, keys_b) do
    places = Map.new(Enum.zip(keys_a, layout_a), fn {k, i} -> {k, {i["col"], i["row"]}} end)

    for {k, item} <- Enum.zip(keys_b, layout_b),
        Map.has_key?(places, k),
        Map.fetch!(places, k) != {item["col"], item["row"]},
        do: k
  end

  # The step's sentence, and how many widgets made room for it.
  defp with_moved(say, %__MODULE__{moved: []}), do: say

  defp with_moved(say, %__MODULE__{moved: moved}) do
    append_say(
      say,
      " · " <> ngettext("1 widget made room", "%{count} widgets made room", length(moved))
    )
  end

  @doc "`say` with `text` after it, a string kept a string, parts kept parts (`t:say/0`)."
  @spec append_say(say(), String.t()) :: say()
  def append_say(say, text) when is_binary(say), do: say <> text
  def append_say(parts, text) when is_list(parts), do: parts ++ [text]

  defp validate(edit, layout),
    do: Dashboards.validate_layout(layout, stored: edit.dashboard.layout)

  defp reason(:off_grid), do: gettext("it would leave the grid")
  defp reason(:no_room), do: gettext("the grid has no free place")

  defp reason(:too_many_items), do: gettext("a dashboard holds at most 40 widgets")
  defp reason(_refusal), do: gettext("the layout does not allow it")

  # The two items' places exchanged, or nil where the layout refuses it.
  defp swap(edit, key, other) do
    {:ok, a, item_a} = fetch(edit, key)
    {:ok, b, item_b} = fetch(edit, other)

    layout =
      edit.layout
      |> List.replace_at(a, %{item_a | "col" => item_b["col"], "row" => item_b["row"]})
      |> List.replace_at(b, %{item_b | "col" => item_a["col"], "row" => item_a["row"]})

    case validate(edit, layout) do
      {:ok, layout} -> {:ok, %{edit | layout: layout}}
      {:error, _refusal} -> nil
    end
  end

  # Every item laid out again in `order` (keys), each after the place of
  # the one before it, in the first row where it fits: at the free place
  # of that row from which the items after it, each at its first free
  # place, end highest; of equals, the first (the S39 closing act, UAT).
  # Taking always the first free place, as the reflow did before, set an
  # L at column 4 beside an S where column 7 was free, and left three
  # columns empty on either side of it for four rows: the items after it
  # could not take them and keep the order.
  defp reflow(edit, order) do
    by_key = Map.new(Enum.zip(edit.keys, edit.layout))

    sized =
      Enum.map(order, fn key ->
        {:ok, {width, height}} = Widgets.dimensions(Map.fetch!(by_key, key)["size"])
        {key, width, height}
      end)

    with {:ok, places} <- lay_out(sized, [], {0, 0}, []),
         placed = Map.new(places),
         layout =
           Enum.map(edit.keys, fn key ->
             {col, row} = Map.fetch!(placed, key)
             %{Map.fetch!(by_key, key) | "col" => col, "row" => row}
           end),
         {:ok, layout} <- validate(edit, layout) do
      {:ok, %{edit | layout: layout}}
    else
      _none -> nil
    end
  end

  # `sized` ({key, width, height}, in order) placed after `after_place`
  # beside `rects`: `{:ok, [{key, {col, row}}]}`, or `:error` where one
  # finds no place on the grid.
  defp lay_out([], _rects, _after_place, places), do: {:ok, places}

  defp lay_out([{key, width, height} | rest], rects, after_place, places) do
    case row_places(rects, width, height, after_place) do
      [] ->
        :error

      candidates ->
        {col, row} =
          Enum.min_by(candidates, fn {col, row} ->
            foot_after(rest, [{col, row, width, height} | rects], {row, col})
          end)

        lay_out(rest, [{col, row, width, height} | rects], {row, col}, [
          {key, {col, row}} | places
        ])
    end
  end

  # The last row covered once `sized` is laid out, each at its first free
  # place after the one before it (the look-ahead of `lay_out/4`); past
  # the grid's last row where one finds no place.
  defp foot_after(sized, rects, after_place) do
    Enum.reduce_while(sized, {rects, after_place}, fn {_key, width, height},
                                                      {rects, after_place} ->
      case first_free_after(rects, width, height, after_place) do
        {col, row} -> {:cont, {[{col, row, width, height} | rects], {row, col}}}
        nil -> {:halt, :none}
      end
    end)
    |> case do
      :none ->
        Layout.max_row() + 1

      {rects, _after_place} ->
        rects |> Enum.map(fn {_c, row, _w, h} -> row + h - 1 end) |> Enum.max(fn -> 0 end)
    end
  end

  # The free places, after `after_place`, in the first row that has one.
  defp row_places(rects, width, height, after_place) do
    case first_free_after(rects, width, height, after_place) do
      nil ->
        []

      {_col, row} ->
        for col <- 1..(@columns - width + 1),
            {row, col} > after_place,
            free?(rects, {col, row, width, height}),
            do: {col, row}
    end
  end

  defp free?(rects, rect), do: not Enum.any?(rects, &overlaps?(&1, rect))

  # The gaps closed in the reading order the layout has (the S39 closing
  # act, UAT: a swap off the grid left a full-width empty band above
  # „Wertentwicklung“): every widget, in reading order, rises row by row
  # while it overlaps none and stays after the widget before it, until none
  # rises. As the grid's closing of gaps (`Portfolixir.Dashboards.Arrange`,
  # step 3), but no widget rises past one before it, so the order the
  # narrow classes show stays; no widget moves sideways.
  defp close_gaps(edit) do
    order = reading_keys(edit)

    rects =
      Map.new(Enum.zip(edit.keys, edit.layout), fn {key, item} ->
        {:ok, {width, height}} = Widgets.dimensions(item["size"])
        {key, {item["col"], item["row"], width, height}}
      end)

    risen = rise_in_order(rects, order)

    layout =
      Enum.zip_with(edit.keys, edit.layout, fn key, item ->
        {col, row, _width, _height} = Map.fetch!(risen, key)
        %{item | "col" => col, "row" => row}
      end)

    %{edit | layout: layout}
  end

  defp rise_in_order(rects, order) do
    {risen, _before, moved?} =
      Enum.reduce(order, {rects, nil, false}, fn key, {acc, before, moved?} ->
        {col, row, width, height} = Map.fetch!(acc, key)
        others = acc |> Map.delete(key) |> Map.values()
        top = rise_after(col, row, width, height, others, before)
        {Map.put(acc, key, {col, top, width, height}), {top, col}, moved? or top != row}
      end)

    if moved?, do: rise_in_order(risen, order), else: risen
  end

  # The highest row from `row` up that `{col, _, width, height}` reaches
  # without overlapping `others` and without standing before `before`
  # (the place, `{row, col}`, of the widget before it in reading order).
  defp rise_after(col, row, width, height, others, before) do
    up = row - 1

    if up >= 1 and (is_nil(before) or {up, col} > before) and
         not Enum.any?(others, &overlaps?(&1, {col, up, width, height})),
       do: rise_after(col, up, width, height, others, before),
       else: row
  end

  # The first place, row by row and column by column, strictly after
  # `{row, col}` `after_place`, where a `width` × `height` item stays on the
  # grid and overlaps none of `rects`.
  defp first_free_after(rects, width, height, {after_row, after_col}) do
    max(after_row, 1)..Layout.max_row()//1
    |> Stream.flat_map(fn row -> Stream.map(1..(@columns - width + 1), &{&1, row}) end)
    |> Enum.find(fn {col, row} ->
      {row, col} > {after_row, after_col} and free?(rects, {col, row, width, height})
    end)
  end

  defp overlaps?({c1, r1, w1, h1}, {c2, r2, w2, h2}),
    do: c1 < c2 + w2 and c2 < c1 + w1 and r1 < r2 + h2 and r2 < r1 + h1
end
