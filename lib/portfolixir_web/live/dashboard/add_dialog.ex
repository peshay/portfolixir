defmodule PortfolixirWeb.Dashboard.AddDialog do
  @moduledoc """
  „Widget hinzufügen“, the dialog in which a widget is chosen and seen before
  it is added (ADR-0062's third amendment of 2027-01-01, points 4 and 5;
  Sprint 46 V4; board `ux-design-2027-01-01-sprint46/02`).

    * **The choice**: every registered kind with the sign of its form, its
      title and its sentence (`Portfolixir.Dashboards.Widgets`), narrowed to
      one group by the chips above it. It is one group of radio buttons, so
      the whole list is one stop of the Tab key and the arrow keys walk it.
    * **The look**: the chosen kind drawn by
      `PortfolixirWeb.Dashboard.PreviewLive` with the instance's own figures, in
      the size it opens in, and a switch for its other sizes. Beside the
      switch stands how much of the dashboard's width the size takes, and the
      period the widget begins with where that is not the dashboard's.
    * From 900 px of window the two stand side by side; under it they are two
      steps, and ‹ leads back to the choice.

  This module holds what is chosen and draws it. What „Hinzufügen“ does is the
  page's (`add_widget`): the edit mode places the widget in the open edit,
  „Alle Widgets“ first asks for the dashboard in the look's place (`ask/1`, the
  slot `where`). The page answers with `say/3`.

  The client half is the `WidgetAdd` hook (`PortfolixirWeb.LayoutView`): it
  gives the preview the width of the dashboard under it, walks the list by the
  arrow keys and keeps the focus where the step went.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Dashboard.Edit
  alias PortfolixirWeb.Dashboard.PreviewLive
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.WidgetSign

  # `kind` and `size` are the widget looked at, `group` the chip pressed (nil:
  # all), `step` which of the two a narrow window shows, or that the page asks
  # where the widget goes, `said` what the page answered to the last press: its
  # words, whether it can be undone, and the page it can be opened on.
  defstruct kind: nil, size: nil, group: nil, step: :choose, said: nil

  @type t :: %__MODULE__{
          kind: String.t() | nil,
          size: String.t() | nil,
          group: String.t() | nil,
          step: :choose | :look | :where,
          said: %{say: words(), undo: boolean(), open: String.t() | nil} | nil
        }

  @typedoc "A sentence: a string, or its parts where a stored name is isolated in it."
  @type words :: String.t() | [String.t() | Phoenix.HTML.safe()]

  @doc "The dialog opened: at the whole choice, or looking at the kind `key`."
  @spec open(term()) :: t()
  def open(key \\ nil), do: look(%__MODULE__{}, key)

  @doc """
  One of the dialog's own presses: `add_look` chooses a kind, in the size it
  opens in; `add_size` another of its sizes; `add_group` narrows the choice;
  `add_back` leads back one step. A key that names nothing changes nothing.
  """
  @spec press(t(), String.t(), map()) :: t()
  def press(%__MODULE__{} = dialog, "add_look", %{"kind" => key}), do: look(dialog, key)

  def press(%__MODULE__{} = dialog, "add_size", %{"size" => size}) do
    if size in Edit.grid_sizes(dialog.kind), do: %{dialog | size: size, said: nil}, else: dialog
  end

  def press(%__MODULE__{} = dialog, "add_group", %{"group" => group}),
    do: %{dialog | group: if(group in Widgets.groups(), do: group)}

  def press(%__MODULE__{step: :where} = dialog, "add_back", _params),
    do: %{dialog | step: :look}

  def press(%__MODULE__{} = dialog, "add_back", _params), do: %{dialog | step: :choose}
  def press(%__MODULE__{} = dialog, _event, _params), do: dialog

  defp look(dialog, key) do
    case Widgets.fetch(key) do
      {:ok, kind} ->
        %{dialog | kind: kind.key, size: kind.default_size, step: :look, said: nil}

      :error ->
        dialog
    end
  end

  @doc "The dialog at the question where the widget goes, the slot `where`."
  @spec ask(t()) :: t()
  def ask(%__MODULE__{} = dialog), do: %{dialog | step: :where, said: nil}

  @doc """
  What the page did, said in the dialog beside the widget: `say`, with
  „Rückgängig“ after it where `undo:` is true and a link to the page `open:`
  names. The same words said again carry a no-break space more or less, so a
  screen reader announces them again.
  """
  @spec say(t(), words(), undo: boolean(), open: String.t()) :: t()
  def say(dialog, say, opts \\ [])

  def say(%__MODULE__{said: %{say: say}} = dialog, say, opts),
    do: said(dialog, if(is_binary(say), do: say <> "\u00A0", else: say ++ ["\u00A0"]), opts)

  def say(%__MODULE__{} = dialog, say, opts), do: said(dialog, say, opts)

  defp said(dialog, say, opts) do
    said = %{say: say, undo: Keyword.get(opts, :undo, false), open: opts[:open]}
    %{dialog | step: :look, said: said}
  end

  @doc """
  The options `live_render/3` draws the look with: the kind in its size, read
  under `scope` (a view's id, nil for Everything) and `period`, and what the
  page's `assigns` know of its browser. The page renders it into the dialog's
  inner block, which is drawn while a kind is looked at.
  """
  @spec preview(t(), integer() | nil, String.t(), map()) :: keyword()
  def preview(%__MODULE__{kind: kind, size: size}, scope, period, assigns) do
    [
      id: PreviewLive.dom_id(kind, size),
      session:
        PreviewLive.session(%{kind: kind, size: size, scope: scope, period: period}, assigns)
    ]
  end

  attr(:dialog, __MODULE__, required: true)

  attr(:like, :string,
    required: true,
    doc: "the selector of the element whose width a dashboard has on this page"
  )

  attr(:focus_fallback, :string,
    default: nil,
    doc: "where the focus goes on closing when the opener is gone"
  )

  slot(:inner_block, required: true, doc: "the look, `preview/4`'s")
  slot(:where, doc: "where the widget goes, for a page that has to ask (`ask/1`)")

  @doc "The dialog, a native one on the `ModalDialog` hook."
  def dialog(assigns) do
    groups = Enum.filter(Widgets.groups(), fn group -> kinds(group) != [] end)
    kinds = kinds(assigns.dialog.group)

    assigns =
      assign(assigns,
        groups: groups,
        kinds: kinds,
        # The one stop of the Tab key: the chosen kind, or the first.
        stop:
          if(Enum.any?(kinds, &(&1.key == assigns.dialog.kind)),
            do: assigns.dialog.kind,
            else: hd(kinds).key
          )
      )

    ~H"""
    <dialog
      id="widget-add"
      class="modal widget-add"
      phx-hook="ModalDialog"
      data-close-event="add_close"
      data-focus-fallback={@focus_fallback}
      data-step={@dialog.step}
      aria-labelledby="widget-add-title"
    >
      <div
        id="widget-add-panes"
        class="widget-add__panes"
        phx-hook="WidgetAdd"
        data-step={@dialog.step}
        data-kind={@dialog.kind}
        data-size={@dialog.size}
        data-like={@like}
      >
        <section class="widget-add__choice" aria-labelledby="widget-add-title">
          <div class="widget-add__head">
            <h2 id="widget-add-title"><%= gettext("Add widget") %></h2>
            <div class="widget-add__groups" role="group" aria-label={gettext("Show one topic")}>
              <button
                :for={group <- [nil | @groups]}
                type="button"
                class={["filter-chip", @dialog.group == group && "is-active"]}
                phx-click="add_group"
                phx-value-group={group || "all"}
                aria-pressed={to_string(@dialog.group == group)}
                data-role="add-group"
                data-group={group || "all"}
              ><%= if group, do: Widgets.group_title(group), else: gettext("All") %></button>
            </div>
          </div>
          <div
            class="widget-add__list"
            role="radiogroup"
            aria-labelledby="widget-add-title"
            data-role="add-list"
          >
            <.kind
              :for={kind <- @kinds}
              kind={kind}
              chosen={kind.key == @dialog.kind}
              stop={kind.key == @stop}
            />
          </div>
        </section>
        <.look dialog={@dialog} where={@where}><%= render_slot(@inner_block) %></.look>
      </div>
      <button
        type="button"
        class="icon-button widget-add__close"
        phx-click="add_close"
        aria-label={gettext("Close")}
        data-role="add-close"
      >
        <AppShell.icon name={:x} />
      </button>
    </dialog>
    """
  end

  defp kinds(nil), do: Widgets.kinds()
  defp kinds(group), do: Enum.filter(Widgets.kinds(), &(&1.group == group))

  attr(:kind, :map, required: true)
  attr(:chosen, :boolean, required: true)
  attr(:stop, :boolean, required: true)

  defp kind(assigns) do
    ~H"""
    <button
      type="button"
      id={"widget-add-kind-#{@kind.key}"}
      class="widget-add__kind"
      role="radio"
      aria-checked={to_string(@chosen)}
      tabindex={if @stop, do: "0", else: "-1"}
      autofocus={@stop}
      phx-click="add_look"
      phx-value-kind={@kind.key}
      data-role="add-kind"
      data-kind={@kind.key}
    ><.named kind={@kind} /></button>
    """
  end

  attr(:kind, :map, required: true)

  @doc "A kind as the choice shows it: the sign of its form, its title, its sentence."
  def named(assigns) do
    ~H"""
    <span class="widget-add__sign"><WidgetSign.sign form={@kind.form} /></span>
    <span class="widget-add__words">
      <span class="widget-add__name"><%= Widgets.title(@kind.key) %></span>
      <span class="widget-add__sentence"><%= Widgets.description(@kind.key) %></span>
    </span>
    """
  end

  attr(:dialog, __MODULE__, required: true)
  attr(:where, :list, default: [])
  slot(:inner_block, required: true)

  # Nothing chosen yet: a wide window chooses the list's first kind itself (the
  # `WidgetAdd` hook), a narrow one shows the choice alone.
  defp look(%{dialog: %{kind: nil}} = assigns) do
    ~H"""
    <section class="widget-add__look">
      <p class="hint" data-role="add-nothing">
        <%= gettext("The chosen widget is shown here with the instance's own figures.") %>
      </p>
    </section>
    """
  end

  defp look(assigns) do
    ~H"""
    <section class="widget-add__look" aria-labelledby="widget-add-look-title">
      <div class="widget-add__head">
        <div class="widget-add__title">
          <button
            type="button"
            class="icon-button widget-add__back"
            phx-click="add_back"
            aria-label={back_label(@dialog.step)}
            data-role="add-back"
          >
            <span aria-hidden="true">‹</span>
          </button>
          <h3 id="widget-add-look-title" tabindex="-1"><%= look_title(@dialog) %></h3>
        </div>
        <%= if @dialog.step != :where do %>
          <p class="widget-add__sentence"><%= Widgets.description(@dialog.kind) %></p>
          <.size kind={@dialog.kind} size={@dialog.size} />
        <% end %>
      </div>
      <div :if={@dialog.step == :where} class="widget-add__scroll" data-role="add-where">
        <%= render_slot(@where) %>
      </div>
      <div :if={@dialog.step != :where} class="widget-add__scroll">
        <p id="widget-add-links" class="visually-hidden">
          <%= gettext("Links in the preview open in a new tab.") %>
        </p>
        <div
          id="widget-add-stage"
          class="widget-add__stage"
          role="group"
          aria-label={gettext("Preview")}
          aria-describedby="widget-add-links"
          data-role="preview-stage"
        >
          <div class="widget-add__canvas">
            <%= render_slot(@inner_block) %>
          </div>
        </div>
      </div>
      <div class="widget-add__foot">
        <button
          :if={@dialog.step != :where}
          type="button"
          class="button-primary"
          phx-click="add_widget"
          data-role="add-widget"
        >
          <%= gettext("Add") %>
        </button>
        <p class="widget-add__said">
          <%!-- No whitespace inside, so `:empty` holds and the note stands. --%>
          <span id="widget-add-status" role="status" aria-live="polite" data-role="add-said"><%= @dialog.said && @dialog.said.say %></span>
          <button
            :if={@dialog.said && @dialog.said.undo}
            type="button"
            class="link-button"
            phx-click="edit_undo"
            data-role="add-undo"
          ><%= gettext("Undo") %></button>
          <.link :if={@dialog.said && @dialog.said.open} navigate={@dialog.said.open}><%= gettext("Open it") %></.link>
          <span :if={@dialog.step != :where} class="widget-add__place"><%= gettext("It goes to the first free place.") %></span>
        </p>
      </div>
    </section>
    """
  end

  defp look_title(%{step: :where, kind: kind}),
    do: gettext("Add %{widget}", widget: Widgets.title(kind))

  defp look_title(%{kind: kind}), do: Widgets.title(kind)

  defp back_label(:where), do: gettext("Back to the widget")
  defp back_label(_step), do: gettext("Back to the choice")

  attr(:kind, :string, required: true)
  attr(:size, :string, required: true)

  # The sizes, and how much of the dashboard's width the chosen one takes: a
  # strip of its twelve columns and the words beside it. A narrow dashboard has
  # one column and gives every size its full width; the words say so there
  # (`data-columns`, set by the hook from the dashboard under the dialog).
  defp size(assigns) do
    assigns =
      assign(assigns,
        sizes: Edit.grid_sizes(assigns.kind),
        period: Widgets.begins_with(assigns.kind, assigns.size)["period"],
        columns: assigns.size |> Widgets.dimensions() |> elem(1) |> elem(0)
      )

    ~H"""
    <div class="widget-add__size">
      <div :if={length(@sizes) > 1} class="segmented-control" role="group" aria-label={gettext("Size")}>
        <button
          :for={size <- @sizes}
          type="button"
          class={["segmented-control__option", size == @size && "is-active"]}
          phx-click="add_size"
          phx-value-size={size}
          aria-pressed={to_string(size == @size)}
          data-role="add-size"
          data-size={size}
        ><%= Widget.size_label(size) %></button>
      </div>
      <%!-- One size is no choice, so it has no switch, as in the edit mode. --%>
      <span :if={length(@sizes) == 1} class="widget-size" data-role="add-size-only"><%= Widget.size_label(@size) %></span>
      <div class="widget-add__share">
        <span class="widget-add__columns" aria-hidden="true" data-role="add-columns"><i
            :for={column <- 1..12}
            class={column <= @columns && "is-taken"}
          ></i></span>
        <span class="widget-add__width widget-add__width--grid"><%= width(@size, @columns) %></span>
        <span class="widget-add__width widget-add__width--column"><%= narrow_width(@size, @columns) %></span>
      </div>
      <%!-- A period of its own (the registry's `begins_with`): the pin the
           widget's head draws, in words, since it is not the dashboard's. --%>
      <span :if={@period} class="widget-add__period" data-role="add-period"><AppShell.icon name={:pin} size={12} /><%= gettext("own period: %{period}", period: Widget.period_label(@period)) %></span>
    </div>
    """
  end

  defp width("row", _columns), do: gettext("the full width, as tall as it needs")
  defp width(_size, 3), do: gettext("a quarter of the width")
  defp width(_size, 6), do: gettext("half the width")
  defp width(_size, _columns), do: gettext("the full width")

  # Under the width of a dashboard with columns: what the size takes where there
  # are some, in words short enough for a phone.
  defp narrow_width("row", _columns), do: gettext("as tall as it needs")
  defp narrow_width(_size, 3), do: gettext("when wide: a quarter")
  defp narrow_width(_size, 6), do: gettext("when wide: half")
  defp narrow_width(size, columns), do: width(size, columns)
end
