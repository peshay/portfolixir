defmodule PortfolixirWeb.WidgetsLive do
  @moduledoc """
  „Alle Widgets“, the catalogue as a page under „Entdecken“ (ADR-0062 §1;
  ADR-0022's amendment of 2026-11-21; Sprint 31 D7), at `/widgets`.

  * **The registry's kinds**, by topic in the registry's order, each with the
    sign of its form, its title, its sentence and its sizes as chips
    (`Portfolixir.Dashboards.widgets/0`, and nothing else).
  * **A press on one** opens the dialog of the edit mode on it
    (`PortfolixirWeb.Dashboard.AddDialog`; ADR-0062's third amendment of
    2027-01-01, point 4; Sprint 46 V6): the widget with the instance's own
    figures in each of its sizes, read as a dashboard without a view of its
    own reads: the default view, over the default period.
  * **„Hinzufügen“** there asks for the dashboard: the stored ones in the
    menu's order, read when it asks. Choosing one adds the kind, in the size
    looked at, at the first free place of that dashboard's grid
    (`Portfolixir.Dashboards.Layout.first_free/2`) through the
    journaled replace with the lock_version the dialog read
    (`Dashboards.replace_dashboard/3`, ADR-0062 §2): a dashboard changed
    since answers stale, nothing is written, and the dialog shows the
    dashboards as now stored. On a fresh instance, where none is stored,
    the dialog offers to copy „Überblick“ with the widget (one journaled
    create) and links „Neues Dashboard“.
  * **„Suchen …“** keeps the kinds whose title or sentence holds the text.
  """
  use PortfolixirWeb, :live_view

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.AddDialog
  alias PortfolixirWeb.Dashboard.PreviewLive
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.StoredText

  @impl true
  def mount(_params, _session, socket), do: {:ok, assign(socket, query: "", adding: nil)}

  @impl true
  def handle_event("search", %{"q" => query}, socket) when is_binary(query),
    do: {:noreply, assign(socket, :query, String.slice(query, 0, 100))}

  # A card's press: the dialog opened on its kind. A key that is no kind opens
  # nothing.
  def handle_event("look", %{"kind" => key}, socket) do
    case AddDialog.open(key) do
      %{kind: nil} -> {:noreply, socket}
      dialog -> {:noreply, assign(socket, :adding, %{dialog: dialog, dashboards: [], note: nil})}
    end
  end

  def handle_event(event, params, %{assigns: %{adding: %{} = adding}} = socket)
      when event in ~w(add_look add_size add_group add_back) do
    dialog = AddDialog.press(adding.dialog, event, params)
    {:noreply, assign(socket, :adding, %{adding | dialog: dialog, note: nil})}
  end

  # „Hinzufügen“: the choice of dashboard, the stored ones as they are now
  # (the lock_version the add will name).
  def handle_event("add_widget", _params, %{assigns: %{adding: %{dialog: dialog}}} = socket) do
    asking = %{
      dialog: AddDialog.ask(dialog),
      dashboards: Dashboards.list_dashboards(),
      note: nil
    }

    {:noreply, assign(socket, :adding, asking)}
  end

  def handle_event(
        "add",
        %{"id" => raw},
        %{assigns: %{adding: %{dialog: %{step: :where}} = adding}} = socket
      ) do
    case Enum.find(adding.dashboards, &(&1.id == LiveParam.id(raw))) do
      nil -> {:noreply, socket}
      dashboard -> {:noreply, assign(socket, :adding, add(adding, dashboard))}
    end
  end

  # A fresh instance: „Überblick“ copied with the widget at its first free
  # place, as one create, and opened.
  def handle_event(
        "add_to_template",
        _params,
        %{assigns: %{adding: %{dialog: %{step: :where} = dialog, dashboards: []} = adding}} =
          socket
      ) do
    template = hd(Dashboards.templates())

    with {:ok, item} <- placed(dialog, template.layout),
         {:ok, dashboard} <-
           Dashboards.create_dashboard(Actor.owner_ui(), %{
             "name" => Templates.title(template.key),
             "layout" => template.layout ++ [item]
           }) do
      {:noreply, push_navigate(socket, to: "/dashboards/#{dashboard.id}")}
    else
      {:error, reason} ->
        {:noreply, assign(socket, :adding, %{adding | note: {:refused, reason, nil}})}
    end
  end

  def handle_event("add_close", _params, socket), do: {:noreply, assign(socket, :adding, nil)}

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp add(adding, dashboard) do
    with {:ok, item} <- placed(adding.dialog, dashboard.layout),
         {:ok, stored} <-
           Dashboards.replace_dashboard(Actor.owner_ui(), dashboard.id, %{
             "name" => dashboard.name,
             "layout" => dashboard.layout ++ [item],
             "lock_version" => dashboard.lock_version
           }) do
      dialog =
        AddDialog.say(adding.dialog, [added(adding.dialog.kind, stored)],
          open: "/dashboards/#{stored.id}"
        )

      %{dialog: dialog, dashboards: [], note: nil}
    else
      {:error, :stale, _stored} ->
        reread(adding, {:stale, Dashboards.display_name(dashboard)})

      {:error, :not_found} ->
        reread(adding, {:gone, Dashboards.display_name(dashboard)})

      {:error, reason} ->
        %{adding | note: {:refused, reason, Dashboards.display_name(dashboard)}}
    end
  end

  defp added(kind, dashboard) do
    StoredText.isolate(
      gettext("%{widget} was added to %{name}.",
        widget: Widgets.title(kind),
        name: StoredText.slot(:name)
      ),
      name: Dashboards.display_name(dashboard)
    )
  end

  defp reread(adding, note), do: %{adding | dashboards: Dashboards.list_dashboards(), note: note}

  # The kind looked at, in its size, at the first free place of `layout`.
  defp placed(%{kind: kind, size: size}, layout) do
    with {:ok, place} <- Layout.first_free(layout, size) do
      {:ok, Map.merge(%{"kind" => kind, "size" => size, "settings" => %{}}, place)}
    end
  end

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :groups, groups(assigns.query))

    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path="/widgets"
      page_title={gettext("All widgets")}
      page_subtitle={gettext("Every widget a dashboard can hold, by topic")}
    >
      <div id="widgets-workspace" class="workspace-page widget-catalogue-page">
        <section
          id="widget-catalogue-bar"
          class="workspace-section workspace-section--controls widget-catalogue__bar"
        >
          <form id="widget-search" phx-change="search" phx-submit="search" role="search">
            <input
              type="search"
              name="q"
              value={@query}
              class="widget-catalogue__search"
              placeholder={gettext("Search …")}
              aria-label={gettext("Search widgets")}
              autocomplete="off"
            />
          </form>
        </section>

        <p :if={@groups == []} class="hint" data-role="widget-search-none">
          <%= gettext("No widget holds this text.") %>
        </p>

        <section
          :for={group <- @groups}
          class="workspace-section widget-group"
          data-role="widget-group"
          data-group={group.key}
          aria-labelledby={"widget-group-#{group.key}"}
        >
          <h2 id={"widget-group-#{group.key}"} class="widget-group__title"><%= group.title %></h2>
          <ul class="widget-catalogue" role="list">
            <li :for={kind <- group.kinds}>
              <button
                type="button"
                class="widget-card"
                phx-click="look"
                phx-value-kind={kind.key}
                aria-haspopup="dialog"
                data-role="widget-card"
                data-widget-kind={kind.key}
              >
                <AddDialog.named kind={kind} />
                <span class="widget-card__foot">
                  <span class="visually-hidden"><%= gettext("Sizes") %></span>
                  <span :for={size <- kind.sizes} class="widget-size" data-role="widget-size"><%= Widget.size_label(size) %></span>
                  <span class="widget-card__look"><%= gettext("see it ›") %></span>
                </span>
              </button>
            </li>
          </ul>
        </section>

        <AddDialog.dialog :if={@adding} dialog={@adding.dialog} like="#widget-catalogue-bar">
          <%= live_render(
            @socket,
            PreviewLive,
            AddDialog.preview(
              @adding.dialog,
              @default_view_id,
              Widgets.default_period(),
              assigns
            )
          ) %>
          <:where><.where adding={@adding} /></:where>
        </AddDialog.dialog>
      </div>
    </AppShell.shell>
    """
  end

  attr(:adding, :map, required: true)

  # The choice of dashboard, in the dialog's look.
  defp where(assigns) do
    ~H"""
    <div role="status"><.add_note :if={@adding.note} note={@adding.note} /></div>
    <%= if @adding.dashboards == [] do %>
      <p data-role="widget-add-none">
        <%= gettext(
          "No dashboard is stored yet. Copy the template %{template} with this widget, or start a new dashboard.",
          template: Templates.title(hd(Dashboards.templates()).key)
        ) %>
      </p>
      <div class="widget-where__choices">
        <button type="button" class="button-primary" data-role="add-to-template" phx-click="add_to_template">
          <%= gettext("Copy %{template} with this widget",
            template: Templates.title(hd(Dashboards.templates()).key)
          ) %>
        </button>
        <.link navigate="/dashboards/new" class="button-ghost"><%= gettext("New dashboard") %></.link>
      </div>
    <% else %>
      <p class="hint">
        <%= gettext("It is placed at the first free place; arrange it on the dashboard.") %>
      </p>
      <ul class="widget-where__list" role="list">
        <li :for={dashboard <- @adding.dashboards}>
          <button
            type="button"
            class="widget-where__choice"
            data-role="add-to"
            phx-click="add"
            phx-value-id={dashboard.id}
          ><bdi><%= Dashboards.display_name(dashboard) %></bdi></button>
        </li>
      </ul>
    <% end %>
    """
  end

  attr(:note, :any, required: true)

  defp add_note(%{note: {:stale, name}} = assigns) do
    assigns = assign(assigns, :name, name)

    ~H"""
    <AppShell.data_note severity={:attention} data-role="widget-add-stale"><%= StoredText.isolate(
        gettext(
          "%{name} was changed elsewhere since this list was read, so nothing was added. The list shows the dashboards as stored now; choose again.",
          name: StoredText.slot(:name)
        ),
        name: @name
      ) %></AppShell.data_note>
    """
  end

  defp add_note(%{note: {:gone, name}} = assigns) do
    assigns = assign(assigns, :name, name)

    ~H"""
    <AppShell.data_note severity={:attention} data-role="widget-add-stale"><%= StoredText.isolate(
        gettext("%{name} no longer exists, so nothing was added.", name: StoredText.slot(:name)),
        name: @name
      ) %></AppShell.data_note>
    """
  end

  defp add_note(%{note: {:refused, reason, name}} = assigns) do
    assigns = assign(assigns, :message, refusal(reason, name))

    ~H"""
    <AppShell.data_note severity={:problem} data-role="widget-add-refused"><%= @message %></AppShell.data_note>
    """
  end

  defp refusal(:too_many_items, name),
    do:
      StoredText.isolate(
        gettext("%{name} already holds %{max} widgets, the most a dashboard takes.",
          name: StoredText.slot(:name),
          max: Layout.max_items()
        ),
        name: name
      )

  defp refusal(:no_room, name),
    do:
      StoredText.isolate(
        gettext("%{name} has no free place left on its grid.", name: StoredText.slot(:name)),
        name: name
      )

  defp refusal(:too_many_dashboards, _name),
    do: gettext("Fifty dashboards are stored, the most an instance keeps.")

  defp refusal(_reason, _name), do: gettext("Couldn't add the widget.")

  # --- the catalogue ---------------------------------------------------------

  # The registry's groups, each with its kinds whose title or sentence holds
  # `query`; a group left empty is not drawn.
  defp groups(query) do
    needle = query |> String.trim() |> String.downcase()

    for group <- Widgets.groups(),
        kinds = Enum.filter(Dashboards.widgets(), &(&1.group == group and holds?(&1, needle))),
        kinds != [],
        do: %{key: group, title: Widgets.group_title(group), kinds: kinds}
  end

  defp holds?(kind, needle) do
    (Widgets.title(kind.key) <> "\n" <> Widgets.description(kind.key))
    |> String.downcase()
    |> String.contains?(needle)
  end
end
