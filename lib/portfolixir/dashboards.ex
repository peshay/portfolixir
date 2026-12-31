defmodule Portfolixir.Dashboards do
  @moduledoc """
  Dashboards composed from widgets (ADR-0062, FR-60).

  * **The registry** (`Portfolixir.Dashboards.Widgets`): every widget kind,
    in code, with its sizes, the read it draws, its period rule and its
    scope (§1).
  * **The templates** (`Portfolixir.Dashboards.Templates`): curated
    layouts in code, never stored and never edited; copied into a stored
    dashboard by `copy_template/3` (§3).
  * **The stored dashboards** (`Portfolixir.Dashboards.Dashboard`): a name,
    a position, a validated layout (`Portfolixir.Dashboards.Layout`) and a
    `lock_version`, at most `max_dashboards/0` of them (§2).

  A dashboard holds no figure: it is arrangement, not data, no part of the
  ledger and no input of any money read. Reads never write: a fresh
  instance stores nothing, and `entries/0` then offers the templates.
  """

  use Gettext, backend: PortfolixirWeb.Gettext

  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Portfolixir.Actor
  alias Portfolixir.Dashboards.Arrange
  alias Portfolixir.Dashboards.Dashboard
  alias Portfolixir.Dashboards.Grid
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.DryRun
  alias Portfolixir.Journal
  alias Portfolixir.Repo

  @max_dashboards 50
  @max_id 9_223_372_036_854_775_807
  @resource_type "dashboard"
  # The transaction advisory lock a create takes before it counts, and a
  # save with a place in the menu before it numbers it (`Portfolixir.LockTable`
  # row 30).
  @count_lock "dashboards|count"

  @typedoc """
  A refused write: the changeset (the name, the layout naming its first bad
  item in the error's metadata, the lock_version or the position), a key
  the write does not take or one it needs, an unknown id, or the 51st
  dashboard.
  """
  @type refusal ::
          Ecto.Changeset.t()
          | {:unknown_fields, %{String.t() => [String.t()]}}
          | {:missing_fields, %{String.t() => [String.t()]}}
          | {:invalid_fields, %{String.t() => [String.t()]}}
          | :not_found
          | :too_many_dashboards

  @typedoc """
  A menu entry: a stored dashboard, or a template offered while none is
  stored.
  """
  @type entry ::
          %{type: :dashboard, dashboard: Dashboard.t()}
          | %{type: :template, template: Templates.t()}

  # --- the registry and the templates ---------------------------------------

  @doc "Every registered widget kind (`Portfolixir.Dashboards.Widgets.kinds/0`)."
  @spec widgets() :: [Widgets.kind()]
  def widgets, do: Widgets.kinds()

  @doc "The widget kind under `key`, matched as a string, or `:error`."
  @spec fetch_widget(term()) :: {:ok, Widgets.kind()} | :error
  def fetch_widget(key), do: Widgets.fetch(key)

  @doc "The templates this release offers: each whose kinds are all built."
  @spec templates() :: [Templates.t()]
  def templates, do: Templates.offered(Templates.templates())

  @doc "The template under `key`, matched as a string, or `:error`."
  @spec fetch_template(term()) :: {:ok, Templates.t()} | :error
  def fetch_template(key), do: Templates.fetch(key)

  @doc """
  Validates a layout without storing it (`Portfolixir.Dashboards.Layout.validate/2`):
  `{:ok, normalized}` or `{:error, refusal}` naming the first bad item.
  Option `stored:` is the layout the dashboard stores, whose view ids that
  went stale are dropped rather than refused, as a replace drops them (the
  edit mode validates each step of an edit against it, Sprint 31 D6).
  """
  @spec validate_layout(term(), keyword()) ::
          {:ok, [Layout.item()]} | {:error, Layout.refusal()}
  def validate_layout(layout, opts \\ []), do: Layout.validate(layout, opts)

  @doc """
  The layout arranged after one action (`Portfolixir.Dashboards.Arrange.arrange/3`;
  ADR-0062's amendment of 2026-11-25, point 1): the item acted on keeps
  the place it was given, what it covers makes room, then every gap
  closes. `{:ok, layout}` or `{:error, reason}`; reads and writes nothing.
  """
  @spec arrange_layout([Layout.item()], Arrange.action()) ::
          {:ok, [Layout.item()]} | {:error, Arrange.reason()}
  def arrange_layout(layout, action), do: Arrange.arrange(layout, action)

  @doc "The most dashboards an instance stores (ADR-0062 §2)."
  @spec max_dashboards() :: pos_integer()
  def max_dashboards, do: @max_dashboards

  @doc "The longest dashboard name, in characters."
  @spec name_max() :: pos_integer()
  def name_max, do: Dashboard.name_max()

  # --- reads ----------------------------------------------------------------

  @doc """
  The stored dashboards in the menu's order: by position, then id, each
  layout as today's grid reads it (`as_read/1`).
  """
  @spec list_dashboards() :: [Dashboard.t()]
  def list_dashboards,
    do:
      Repo.all(from(d in Dashboard, order_by: [asc: d.position, asc: d.id]))
      |> Enum.map(&as_read/1)

  @doc """
  The place of the dashboard `id` in the menu's order, from 1 (`nil` where it
  is no longer stored), and how many places the menu has: one per stored
  dashboard.
  """
  @spec menu_place(pos_integer()) :: {pos_integer() | nil, non_neg_integer()}
  def menu_place(id) do
    ids = Repo.all(from(d in Dashboard, order_by: [asc: d.position, asc: d.id], select: d.id))
    at = Enum.find_index(ids, &(&1 == id))
    {at && at + 1, length(ids)}
  end

  @doc """
  A stored dashboard as every read answers it (Sprint 32 E4): its layout
  read on today's grid (`Portfolixir.Dashboards.Grid.read/2`), so a layout
  Sprint 31 stored in the old sizes reads in Apple's families, arranged.
  Writes nothing; `grid` stays the one stored, and the next save of the
  layout stores it on today's grid.
  """
  @spec as_read(Dashboard.t()) :: Dashboard.t()
  def as_read(%Dashboard{grid: grid, layout: layout} = dashboard),
    do: %{dashboard | layout: Grid.read(grid, layout)}

  @doc """
  The menu's dashboard entries, each marked: the stored dashboards in
  their order, or, while none is stored, the template the page opens at
  `/` (`menu_templates/0`; ADR-0062 §3: the first entry is „Überblick“,
  read-only; the themes are offered in the gallery, not the menu, Sprint
  32 S4). Writes nothing.
  """
  @spec entries() :: [entry()]
  def entries do
    case list_dashboards() do
      [] -> Enum.map(menu_templates(), &%{type: :template, template: &1})
      stored -> Enum.map(stored, &%{type: :dashboard, dashboard: &1})
    end
  end

  # --- S32 W2 begin ---
  @doc """
  The templates the menu offers while no dashboard is stored: the first
  starter offered, „Überblick“, the one the page opens at `/`. The other
  starters (Sprint 32 W: „Allokation & Ziele“, …) have no address of
  their own until the boot stores them (`Portfolixir.Dashboards.Starters`),
  so the menu does not offer them; the gallery does.
  """
  @spec menu_templates() :: [Templates.t()]
  def menu_templates, do: Templates.starters() |> Templates.offered() |> Enum.take(1)

  # --- S32 W2 end ---

  @doc """
  The name a screen shows for `dashboard` (the S32 closing act; the
  orchestrator's decision, flippable by the owner): while it is unrenamed
  — its `template_key` set and its stored name that template's
  untranslated source title, as the boot stores a starter („Overview“) —
  the template's title in the current locale („Überblick“); else its
  stored name. The stored name and the API, which is locale-free, never
  change by it.
  """
  @spec display_name(Dashboard.t()) :: String.t() | nil
  def display_name(%{name: name, template_key: key}) when is_binary(key) do
    case Templates.fetch(key) do
      {:ok, %{title: ^name}} -> Templates.title(key)
      _renamed -> name
    end
  end

  def display_name(%{name: name}), do: name

  @doc """
  The name the gallery's dialog suggests for a new dashboard called `name`
  (ADR-0062's amendment of 2026-11-25, point 5; board 03 ②): `name` when
  no stored dashboard holds it (trimmed, compared as stored) and none is
  shown under it (`display_name/1`, in the current locale), else
  `"name (n)"` with the first free `n` from 2, the name cut so the whole
  stays within `name_max/0`. Reads the names; writes nothing.
  """
  @spec suggested_name(String.t()) :: String.t()
  def suggested_name(name) when is_binary(name) do
    name = String.trim(name)

    taken =
      from(d in Dashboard, select: struct(d, [:name, :template_key]))
      |> Repo.all()
      |> Enum.flat_map(&[&1.name, display_name(&1)])
      |> MapSet.new()

    if MapSet.member?(taken, name) do
      Enum.find_value(Stream.iterate(2, &(&1 + 1)), fn n ->
        suffix = " (#{n})"
        candidate = String.slice(name, 0, Dashboard.name_max() - String.length(suffix)) <> suffix
        if not MapSet.member?(taken, candidate), do: candidate
      end)
    else
      name
    end
  end

  @doc """
  The stored dashboard `id` as every read answers it (`as_read/1`), or
  `nil` (also for an id no row can carry).
  """
  @spec get_dashboard(term()) :: Dashboard.t() | nil
  def get_dashboard(id) do
    case stored(id) do
      %Dashboard{} = dashboard -> as_read(dashboard)
      nil -> nil
    end
  end

  @doc """
  The dashboard's own scope (ADR-0062's amendment of 2026-11-25, point 4):
  `{:own, view_id}` while its view exists, `{:dangling, view_id}` once that
  view was deleted (read as the default and said, dropped by the next
  save), `:none` without one. Reads the views table once when a view is
  stored; writes nothing.
  """
  @spec own_view(Dashboard.t()) :: {:own, pos_integer()} | {:dangling, pos_integer()} | :none
  def own_view(%Dashboard{view_id: nil}), do: :none

  def own_view(%Dashboard{view_id: id}) do
    if Dashboard.view_exists?(id), do: {:own, id}, else: {:dangling, id}
  end

  # The row as stored, its layout unread: the before-image a write
  # journals.
  defp stored(id) when is_integer(id) and id >= 1 and id <= @max_id, do: Repo.get(Dashboard, id)
  defp stored(_id), do: nil

  # --- writes ---------------------------------------------------------------
  #
  # Every stored write is one journal entry under its actor (ADR-0017),
  # resource type "dashboard"; the table's guard refuses one that is not.

  @doc """
  Creates a dashboard on behalf of `actor` from `attrs`, which take only
  `name`, `layout` and `view_id` (string or atom keys; the layout defaults
  to the empty one, the view to none). `view_id` is the dashboard's own
  scope (ADR-0062's amendment of 2026-11-25, point 4): a view that exists,
  or `nil`. It is placed at the end of the menu (one past the highest
  position) with lock_version 1, journaled as a create.

  `{:error, :too_many_dashboards}` when `max_dashboards/0` are stored: the
  count is read under a transaction advisory lock every create takes, so
  two creates cannot both pass it. Nothing is written on a refusal.
  """
  @spec create_dashboard(Actor.t(), map()) :: {:ok, Dashboard.t()} | {:error, refusal()}
  def create_dashboard(%Actor{} = actor, attrs) when is_map(attrs) do
    with :ok <- closed(attrs, ~w(name layout view_id), "a dashboard's create") do
      create(actor, string_attrs(attrs), nil)
    end
  end

  defp create(actor, attrs, template_key, position \\ :last) do
    changeset =
      %Dashboard{}
      |> Dashboard.changeset(Map.take(attrs, ~w(name layout)))
      |> Dashboard.scope_changeset(attrs)
      |> Dashboard.origin_changeset(template_key)

    if changeset.valid?,
      do: insert(actor, changeset, position),
      else: {:error, Map.put(changeset, :action, :insert)}
  end

  @doc """
  Copies the template `key` into a stored dashboard on behalf of `actor`
  („Anpassen“, „Anlegen“ in the gallery; ADR-0062 §3): its layout, under
  `attrs`' `name`, or the template's title in the current locale when none
  is given, and `attrs`' `view_id`, the dashboard's own scope, when given.
  `attrs` take only `name` and `view_id`; `opts`' `position`, which only
  the boot gives (Sprint 32 W5), places the copy there instead of last. The copy records the template's
  key (`template_key`). Journaled as a create, under the same limit; an
  unknown key is `{:error, :not_found}`. The template stays as shipped.
  """
  @spec copy_template(Actor.t(), term(), map(), keyword()) ::
          {:ok, Dashboard.t()} | {:error, refusal()}
  def copy_template(%Actor{} = actor, key, attrs, opts \\ []) when is_map(attrs) do
    with {:ok, template} <- template_or_not_found(key),
         :ok <- closed(attrs, ~w(name view_id), "a template's copy") do
      attrs = string_attrs(attrs)

      attrs
      |> Map.put_new("name", Templates.title(template.key))
      |> Map.put("layout", template.layout)
      |> then(&create(actor, &1, template.key, Keyword.get(opts, :position, :last)))
    end
  end

  @doc """
  Replaces the name and the layout of the dashboard `id` on behalf of
  `actor`. `attrs` take exactly `name`, `layout` and `lock_version`, the
  lock_version the caller read (ADR-0062 §2): under the row's lock, a
  stored lock_version that differs answers `{:error, :stale, stored}`, the
  dashboard as stored, and nothing is written. Otherwise the replace raises
  lock_version by one and is journaled as an update with its before-image;
  one that changes nothing writes and journals nothing.

  **The arrangement on request** (ADR-0062's amendment of 2026-11-25,
  point 2): with `arrange` `"push"` and `arranged_index`, the index of the
  item the caller changed in the layout it sends, the layout is arranged
  before it is validated — that item keeps the place it was given, what
  it covers makes room, the gaps close (`Portfolixir.Dashboards.Arrange`,
  the edit mode's rule). Its items are checked first as they would be
  without it (only an overlap is let through), so a bad item is refused
  as before; a layout with no place up to row 200 for what must move is
  refused with reason `:no_room` at the arranged item. Without the two
  keys an overlap is refused, as ever; one without the other, an
  `arrange` other than `"push"` or an index that names no item answers
  `{:error, {:invalid_fields, errors}}`.

  **The place in the menu**, `opts`' `place`, which the edit mode's save
  gives: a whole number from 1 to the number of stored dashboards, or `nil`
  for the one it has. Another place than the stored one puts the dashboard
  there in the menu's order (`list_dashboards/0`) and numbers the menu from 1,
  so no two dashboards share a position, in the replace's transaction: every
  other dashboard whose position changes is an update of its own, journaled,
  its lock_version raised by one. A place outside the menu answers
  `{:error, {:invalid_fields, errors}}` and writes nothing.
  """
  @spec replace_dashboard(Actor.t(), term(), map(), place: pos_integer() | nil) ::
          {:ok, Dashboard.t()} | {:error, :stale, Dashboard.t()} | {:error, refusal()}
  def replace_dashboard(%Actor{} = actor, id, attrs, opts \\ []) when is_map(attrs) do
    fields = ~w(name layout lock_version)

    with :ok <- closed(attrs, fields ++ ~w(arrange arranged_index), "a dashboard's replace"),
         attrs = string_attrs(attrs),
         :ok <- required(attrs, fields, "a dashboard's replace"),
         {:ok, read_version} <- lock_version(attrs),
         {:ok, prior} <- fetch(id),
         {:ok, attrs} <- arranged(attrs, prior) do
      case Keyword.get(opts, :place) do
        nil -> replace(actor, prior, attrs, read_version)
        place -> replace_at(actor, prior, attrs, read_version, place)
      end
    end
  end

  # `position`: the one the menu's new order gives the dashboard, or `nil`
  # for the stored one.
  defp replace(actor, prior, attrs, read_version, position \\ nil) do
    Multi.new()
    |> Multi.run(:current, fn _repo, changes ->
      current = Journal.locked_row(changes)

      if current.lock_version == read_version,
        do: {:ok, current},
        else: {:error, current}
    end)
    |> Multi.update(:dashboard, fn %{current: current} ->
      current
      |> Dashboard.changeset(Map.take(attrs, ~w(name layout)))
      # A deleted view the dashboard held is dropped by its save, as an
      # item's is (ADR-0062 §2; the amendment of 2026-11-25, point 4).
      |> Dashboard.drop_dangling_view()
      |> at_position(current, position || current.position)
    end)
    |> journal(actor, :update, prior)
    |> Repo.transaction()
    |> case do
      {:error, :current, %Dashboard{} = stored, _changes} -> {:error, :stale, as_read(stored)}
      result -> written(result)
    end
  end

  # The replace and the menu's new numbers, all or none. The count lock keeps
  # a dashboard from joining the menu meanwhile, the rows' locks, taken in id
  # order, keep each from moving or leaving it (`Portfolixir.LockTable` row 30).
  defp replace_at(actor, %{id: id} = prior, attrs, read_version, place) do
    Repo.transaction(fn ->
      lock_count!()
      menu = Repo.all(from(d in Dashboard, order_by: d.id, lock: "FOR NO KEY UPDATE"))

      with {:ok, positions} <- positions(menu, id, read_version, place),
           {:ok, dashboard} <- replace(actor, prior, attrs, read_version, positions[id]) do
        for other <- menu, other.id != id, positions[other.id] != other.position do
          {:ok, _moved} = reposition_dashboard(actor, other.id, positions[other.id])
        end

        dashboard
      else
        {:error, :stale, stored} -> Repo.rollback({:stale, stored})
        {:error, refusal} -> Repo.rollback(refusal)
      end
    end)
    |> case do
      {:error, {:stale, %Dashboard{} = stored}} -> {:error, :stale, stored}
      result -> result
    end
  end

  # Each dashboard's position with `id` at `place`: 1, 2, 3 … in the menu's
  # new order, or every stored one where that is the place it has. A stale
  # read is told as such before a place its older menu offered.
  defp positions(menu, id, read_version, place) do
    ordered = Enum.sort_by(menu, &{&1.position, &1.id})
    count = length(ordered)

    case Enum.find_index(ordered, &(&1.id == id)) do
      nil ->
        {:error, :not_found}

      at ->
        current = Enum.at(ordered, at)

        cond do
          current.lock_version != read_version ->
            {:error, :stale, as_read(current)}

          not (is_integer(place) and place in 1..count) ->
            invalid("place", "must be a whole number from 1 to #{count}, a place in the menu")

          place == at + 1 ->
            {:ok, Map.new(ordered, &{&1.id, &1.position})}

          true ->
            {:ok,
             ordered
             |> List.delete_at(at)
             |> List.insert_at(place - 1, current)
             |> Enum.with_index(1)
             |> Map.new(fn {dashboard, position} -> {dashboard.id, position} end)}
        end
    end
  end

  @doc """
  Renames the dashboard `id` on behalf of `actor` under the name's rules,
  journaled as an update; lock_version rises by one.
  """
  @spec rename_dashboard(Actor.t(), term(), term()) :: {:ok, Dashboard.t()} | {:error, refusal()}
  def rename_dashboard(%Actor{} = actor, id, name) do
    update(actor, id, &Dashboard.changeset(&1, %{"name" => name}))
  end

  @doc """
  Moves the dashboard `id` to `position` in the menu (a whole number from
  1 to `Portfolixir.Dashboards.Dashboard.max_position/0`) on behalf of
  `actor`, journaled as an update. Only this row changes: the menu reads
  by position, then id.
  """
  @spec reposition_dashboard(Actor.t(), term(), term()) ::
          {:ok, Dashboard.t()} | {:error, refusal()}
  def reposition_dashboard(%Actor{} = actor, id, position) do
    update(actor, id, &Dashboard.position_changeset(&1, position))
  end

  @doc """
  Renames, moves and/or rescopes the dashboard `id` in one write on behalf
  of `actor` (`PATCH /api/v1/dashboards/:id`, ADR-0062 §8). `attrs` take
  `name`, `position` and `view_id`, at least one of them, under the rules of
  `rename_dashboard/3`, `reposition_dashboard/3` and the dashboard's own
  view (`Portfolixir.Dashboards.Dashboard.scope_changeset/2`: a view that
  exists, or `nil` to clear it), and optionally `lock_version`, the one the
  caller read: sent, and under the row's lock another than the stored one,
  the write answers `{:error, :stale, stored}` and writes nothing, so a
  rename racing a save is never lost unseen; not sent, it applies to the
  row as stored. One journaled update; lock_version rises by one; one that
  changes nothing writes and journals nothing.
  """
  @spec update_dashboard(Actor.t(), term(), map()) ::
          {:ok, Dashboard.t()} | {:error, :stale, Dashboard.t()} | {:error, refusal()}
  def update_dashboard(%Actor{} = actor, id, attrs) when is_map(attrs) do
    with :ok <- closed(attrs, ~w(name position view_id lock_version), "a dashboard's update"),
         attrs = string_attrs(attrs),
         :ok <- one_of(attrs, ~w(name position view_id), "a dashboard's update"),
         {:ok, read_version} <- optional_lock_version(attrs),
         {:ok, prior} <- fetch(id) do
      Multi.new()
      |> Multi.run(:current, fn _repo, changes ->
        current = Journal.locked_row(changes)

        if read_version in [nil, current.lock_version],
          do: {:ok, current},
          else: {:error, current}
      end)
      |> Multi.update(:dashboard, fn %{current: current} -> patch_changeset(current, attrs) end)
      |> journal(actor, :update, prior)
      |> Repo.transaction()
      |> case do
        {:error, :current, %Dashboard{} = stored, _changes} -> {:error, :stale, as_read(stored)}
        result -> written(result)
      end
    end
  end

  # `arrange: "push"` with `arranged_index`: the layout arranged around
  # that item before the changeset validates it; neither key: as sent.
  defp arranged(attrs, prior) do
    case {Map.fetch(attrs, "arrange"), Map.fetch(attrs, "arranged_index")} do
      {:error, :error} ->
        {:ok, attrs}

      {{:ok, "push"}, {:ok, index}} ->
        with {:ok, layout} <- arranged_layout(attrs["layout"], index, prior) do
          {:ok, attrs |> Map.drop(~w(arrange arranged_index)) |> Map.put("layout", layout)}
        end

      {{:ok, "push"}, :error} ->
        invalid("arranged_index", "is required with arrange: the index of the item changed")

      {:error, {:ok, _index}} ->
        invalid("arrange", ~s(is required with arranged_index: "push"))

      {{:ok, _other}, _index} ->
        invalid("arrange", ~s(must be "push"))
    end
  end

  defp arranged_layout(layout, index, prior) do
    count = if is_list(layout), do: length(layout), else: 0

    with :ok <- arranged_index(index, count),
         {:ok, items} <- checked_items(layout, prior),
         :ok <- not_retired(layout, index, prior),
         # A retired kind's item is dropped by the check (see Layout):
         # the arranged item's index in what is left.
         at = index - retired_before(layout, index, prior),
         {:ok, %{"col" => col, "row" => row}} <- fetch_item(items, at),
         {:ok, arranged} <- arrange_or_refuse(items, at, col, row, prior) do
      {:ok, arranged}
    end
  end

  defp arranged_index(index, count) when is_integer(index) and index >= 0 and index < count,
    do: :ok

  defp arranged_index(_index, count) do
    invalid(
      "arranged_index",
      "must name an item of the layout sent: a whole number from 0 to #{max(count - 1, 0)}"
    )
  end

  defp checked_items(layout, prior) do
    case Layout.validate(layout, stored: prior.layout, overlaps: :allow) do
      {:ok, items} -> {:ok, items}
      {:error, refusal} -> {:error, layout_refusal(prior, refusal)}
    end
  end

  defp retired_before(layout, index, prior) do
    retired = retired_kinds(prior)

    layout
    |> Enum.take(index)
    |> Enum.count(&retired?(&1, retired))
  end

  # The item `arranged_index` names is itself of a retired kind: the check
  # drops it, so there is nothing to arrange around (not its neighbour).
  defp not_retired(layout, index, prior) do
    if retired?(Enum.at(layout, index), retired_kinds(prior)),
      do: invalid("arranged_index", "names an item of a retired kind, which is dropped"),
      else: :ok
  end

  defp retired_kinds(prior), do: MapSet.new(prior.layout, & &1["kind"])

  defp retired?(item, retired) do
    kind = is_map(item) && (Map.get(item, "kind") || Map.get(item, :kind))
    Widgets.fetch(kind) == :error and MapSet.member?(retired, kind)
  end

  defp fetch_item(items, at) do
    case Enum.at(items, at) do
      %{} = item -> {:ok, item}
      nil -> invalid("arranged_index", "names an item of a retired kind, which is dropped")
    end
  end

  defp arrange_or_refuse(items, at, col, row, prior) do
    case Arrange.arrange(items, {:move, at, {col, row}}) do
      {:ok, arranged} ->
        {:ok, arranged}

      {:error, reason} ->
        {:error,
         layout_refusal(prior, %{
           index: at,
           field: "row",
           reason: reason,
           message: Layout.message(reason)
         })}
    end
  end

  # A layout refusal as the replace's changeset answers one.
  defp layout_refusal(prior, refusal) do
    prior
    |> Ecto.Changeset.change()
    |> Ecto.Changeset.add_error(
      :layout,
      refusal.message,
      Map.to_list(Map.delete(refusal, :message))
    )
    |> Map.put(:action, :update)
  end

  defp invalid(field, message), do: {:error, {:invalid_fields, %{field => [message]}}}

  # The name's changeset and the position's, merged: each raises
  # lock_version to the same one past the stored, so either or both raise
  # it once.
  defp patch_changeset(current, attrs) do
    named =
      current
      |> Dashboard.changeset(Map.take(attrs, ["name"]))
      |> Dashboard.scope_changeset(attrs)

    case Map.fetch(attrs, "position") do
      {:ok, position} -> at_position(named, current, position)
      :error -> named
    end
  end

  defp at_position(changeset, current, position),
    do: Ecto.Changeset.merge(changeset, Dashboard.position_changeset(current, position))

  @doc """
  Deletes the dashboard `id` on behalf of `actor`, journaled as a delete
  with its before-image. It deletes nothing else: no figure, view or
  other dashboard depends on it.
  """
  @spec delete_dashboard(Actor.t(), term()) :: {:ok, Dashboard.t()} | {:error, :not_found}
  def delete_dashboard(%Actor{} = actor, id) do
    with {:ok, prior} <- fetch(id) do
      # The row as the journal's lock step re-read it, so the answer is the
      # row deleted, the entry's before-image, not the earlier read.
      Multi.new()
      |> Multi.delete(:dashboard, &Journal.locked_row/1)
      |> journal(actor, :delete, prior)
      |> Repo.transaction()
      |> written()
    end
  end

  # --- S34 E2 begin ---
  @doc """
  `delete_dashboard/2` held to what the screen's delete dialog showed
  (Sprint 34 E2, #1567; ADR-0062's amendment of 2026-12-03, point 5):
  `held_to:`, the answer of `dry_run_delete_dashboard/2`
  (`Portfolixir.DryRun.held_to/3`: it commits only when it removes exactly
  those ids), and `lock_version:`, the one the dialog read, checked under
  the row's lock as `replace_dashboard/3` checks it. A dashboard written
  since (a rename, a save) answers `{:error, :stale, stored}`, the
  dashboard as stored, and nothing is deleted; a delete that removes other
  rows answers `{:error, {:changed, removed}}`.
  """
  @spec delete_dashboard(Actor.t(), term(), keyword()) ::
          {:ok, DryRun.removed()}
          | {:error, :stale, Dashboard.t()}
          | {:error, {:changed, DryRun.removed()} | :not_found | :concurrent_change}
  def delete_dashboard(%Actor{} = actor, id, held_to: expected, lock_version: read_version)
      when is_map(expected) and is_integer(read_version) do
    [dashboards: Dashboard]
    |> DryRun.held_to(expected, fn -> delete_read(actor, id, read_version) end)
    |> case do
      {:error, {:stale, %Dashboard{} = stored}} -> {:error, :stale, stored}
      answer -> answer
    end
  end

  # The delete, under the row's lock, of the version the caller read.
  defp delete_read(actor, id, read_version) do
    with {:ok, prior} <- fetch(id) do
      Multi.new()
      |> Multi.run(:current, fn _repo, changes ->
        current = Journal.locked_row(changes)

        if current.lock_version == read_version,
          do: {:ok, current},
          else: {:error, current}
      end)
      |> Multi.delete(:dashboard, fn %{current: current} -> current end)
      |> journal(actor, :delete, prior)
      |> Repo.transaction()
      |> case do
        {:error, :current, %Dashboard{} = stored, _changes} -> {:error, {:stale, as_read(stored)}}
        result -> written(result)
      end
    end
  end

  # --- S34 E2 end ---

  @doc """
  The dry run of `delete_dashboard/2` (`Portfolixir.DryRun`): the real
  delete in a transaction that always rolls back, answering per kind of
  row the count and the ids it removes — the one dashboard, and nothing
  else. Writes nothing.
  """
  @spec dry_run_delete_dashboard(Actor.t(), term()) ::
          {:ok, DryRun.removed()} | {:error, :not_found | :concurrent_change}
  def dry_run_delete_dashboard(%Actor{} = actor, id) do
    with {:ok, _prior} <- fetch(id) do
      DryRun.run([dashboards: Dashboard], fn -> delete_dashboard(actor, id) end)
    end
  end

  # `position`: `:last`, one past the highest, or a whole number the boot
  # gives a starter (`Portfolixir.Dashboards.Starters`, Sprint 32 W5), which
  # the menu then reads after the dashboards of a lower position and of the
  # same position with a lower id.
  defp insert(actor, changeset, position) do
    Repo.transaction(fn ->
      lock_count!()

      if Repo.aggregate(Dashboard, :count) >= @max_dashboards,
        do: Repo.rollback(:too_many_dashboards)

      # One past the highest, capped where a reposition stops: two may then
      # share the last position, and the menu reads them by id.
      position =
        if is_integer(position),
          do: position,
          else:
            min(
              (Repo.one(from(d in Dashboard, select: max(d.position))) || 0) + 1,
              Dashboard.max_position()
            )

      Multi.new()
      |> Multi.insert(:dashboard, Ecto.Changeset.put_change(changeset, :position, position))
      |> journal(actor, :create, nil)
      |> Repo.transaction()
      |> written()
      |> case do
        {:ok, dashboard} -> dashboard
        {:error, refusal} -> Repo.rollback(refusal)
      end
    end)
  end

  defp lock_count!,
    do: Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", [@count_lock])

  defp update(actor, id, build) do
    with {:ok, prior} <- fetch(id) do
      Multi.new()
      |> Multi.update(:dashboard, &build.(Journal.locked_row(&1)))
      |> journal(actor, :update, prior)
      |> Repo.transaction()
      |> written()
    end
  end

  defp journal(multi, actor, operation, prior) do
    Journal.record(multi, actor,
      resource_type: @resource_type,
      operation: operation,
      source: :dashboard,
      before: prior
    )
  end

  defp written({:ok, %{dashboard: dashboard}}), do: {:ok, as_read(dashboard)}
  defp written({:error, :dashboard, %Ecto.Changeset{} = invalid, _changes}), do: {:error, invalid}
  defp written({:error, {:journal_lock, _step}, :not_found, _changes}), do: {:error, :not_found}

  defp fetch(id) do
    case stored(id) do
      %Dashboard{} = dashboard -> {:ok, dashboard}
      nil -> {:error, :not_found}
    end
  end

  defp template_or_not_found(key) do
    case Templates.fetch(key) do
      {:ok, template} -> {:ok, template}
      :error -> {:error, :not_found}
    end
  end

  # The keys a write takes, read as strings (an atom key from code as its
  # name); a key it does not take is refused by name, never made an atom.
  defp closed(attrs, fields, write) do
    attrs
    |> Map.keys()
    |> Enum.map(&key_name/1)
    |> Enum.reject(&(&1 in fields))
    |> case do
      [] ->
        :ok

      unknown ->
        message = "is unknown: #{write} takes only #{Enum.join(fields, ", ")}"
        {:error, {:unknown_fields, Map.new(unknown, &{&1, [message]})}}
    end
  end

  defp required(attrs, fields, write) do
    case Enum.reject(fields, &Map.has_key?(attrs, &1)) do
      [] ->
        :ok

      missing ->
        message = "is required: #{write} takes #{Enum.join(fields, ", ")}"
        {:error, {:missing_fields, Map.new(missing, &{&1, [message]})}}
    end
  end

  defp one_of(attrs, fields, write) do
    if Enum.any?(fields, &Map.has_key?(attrs, &1)) do
      :ok
    else
      message = "is required: #{write} takes at least one of #{Enum.join(fields, ", ")}"
      {:error, {:missing_fields, Map.new(fields, &{&1, [message]})}}
    end
  end

  defp optional_lock_version(attrs) when is_map_key(attrs, "lock_version"),
    do: lock_version(attrs)

  defp optional_lock_version(_attrs), do: {:ok, nil}

  defp lock_version(%{"lock_version" => version})
       when is_integer(version) and version >= 1 and version <= @max_id,
       do: {:ok, version}

  defp lock_version(_attrs) do
    {:error,
     %Dashboard{}
     |> Ecto.Changeset.change()
     |> Ecto.Changeset.add_error(
       :lock_version,
       dgettext_noop("errors", "must be the whole number the dashboard was read with"),
       validation: :lock_version
     )
     |> Map.put(:action, :update)}
  end

  defp string_attrs(attrs), do: Map.new(attrs, fn {key, value} -> {key_name(key), value} end)

  defp key_name(key) when is_binary(key), do: key
  defp key_name(key) when is_atom(key), do: Atom.to_string(key)
  defp key_name(key), do: inspect(key)
end
