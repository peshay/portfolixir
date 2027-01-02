defmodule PortfolixirWeb.Dashboard.Widgets.CrashWindows do
  @moduledoc """
  The section widget „Crashes“ `crash_section` (I57; Sprint 32 W4;
  ADR-0058 §9; ADR-0062's amendment of 2026-11-25, points 3 and 7;
  planning board `ux-design-2026-11-25-sprint32/02` ②): the Risk tab's
  whole section „Crashes“ in its frame. The section is one code path on
  both: `PortfolixirWeb.Risk.CrashSection`, the tab's component, drawn here
  embedded (its `embedded` mode): the window's select, the list (Verlierer,
  Gewinner, Erholer) and the universe (Im Depot, Ganzer Katalog), the
  window line and the ranked list as `Portfolixir.Crashes.rankings/3`
  answers them (`GET /api/v1/crashes/:key/rankings`), the choice kept in
  the widget for the page's life. The crash benchmark, the windows and
  their names are set on the tab, linked.

  **One choice in sight** (ADR-0062's third amendment of 2027-01-01): the
  fall, the select over the figures, the section's own. „Liste“ (Verlierer,
  Gewinner, Erholer) and „Wertpapiere“ (Im Depot, Ganzer Katalog) stand in the
  ⋯ menu; the head of the list names both as chosen. The dashboard keeps them
  per widget (`dom_id/1`) and hands them to the section as `choice`. The
  section is drawn without the tab's `section.workspace-section`, so its
  padding, fill and hairline do not stand inside the widget.

  „Dips im Vergleich“ (`dips`) is its compact relative: the falls side by
  side, a figure per security.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Risk.CrashSection

  @keys ~w(crash_list crash_universe)

  @doc "The frame's id of the widget `item`, by which the dashboard keeps its choice."
  @spec dom_id(map()) :: String.t()
  def dom_id(item), do: "dashboard-crash-section" <> item.uid

  @doc "Whether `choice` is a list or a universe the section answers, under its `key`."
  @spec choice?(term(), term()) :: boolean()
  def choice?("crash_list", choice), do: choice in Enum.map(CrashSection.lists(), &elem(&1, 0))

  def choice?("crash_universe", choice),
    do: choice in Enum.map(CrashSection.universes(), &elem(&1, 0))

  def choice?(_key, _choice), do: false

  attr(:item, :map, required: true)
  attr(:portfolio, :any, required: true, doc: "the first portfolio, or nil without one")
  attr(:scope_label, :string, default: nil)

  attr(:choice, :map,
    default: %{},
    doc: "the list and the universe picked in the menu, `crash_list` and `crash_universe`"
  )

  @doc "The widget „Crashes“: the tab's section, embedded, its list and universe in the ⋯ menu."
  def widget(assigns) do
    choice = Map.take(assigns.choice, @keys)
    catalogue_only = is_nil(assigns.portfolio)

    assigns =
      assign(assigns,
        id: dom_id(assigns.item),
        choice: choice,
        catalogue_only: catalogue_only,
        list: Map.get(choice, "crash_list", "losers"),
        # Without a portfolio the section reads the whole catalogue (#1366).
        universe:
          if(catalogue_only, do: "catalogue", else: Map.get(choice, "crash_universe", "depot"))
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("crash_section")}
      class="widget--single-form"
      scope_label={@scope_label}
    >
      <:info :for={line <- CrashSection.info_lines()}><%= line %></:info>
      <:menu>
        <.choice item={@item} field="list" label={pgettext("crash", "List")} options={CrashSection.lists()} chosen={@list} />
        <.choice
          :if={not @catalogue_only}
          item={@item}
          field="universe"
          label={gettext("Securities")}
          options={CrashSection.universes()}
          chosen={@universe}
        />
      </:menu>
      <:shared>
        <.live_component
          module={CrashSection}
          id={@id <> "-section"}
          params={if @item.scope, do: %{"view" => Integer.to_string(@item.scope)}, else: %{}}
          view_id={@item.scope}
          catalogue_only={@catalogue_only}
          embedded={true}
          choice={@choice}
        />
      </:shared>
    </Widget.frame>
    """
  end

  attr(:item, :map, required: true)
  attr(:field, :string, required: true, doc: "list or universe")
  attr(:label, :string, required: true)
  attr(:options, :list, required: true)
  attr(:chosen, :string, required: true)

  # A choice as entries of the ⋯ menu.
  defp choice(assigns) do
    ~H"""
    <div class="widget__menu-group" role="group" aria-label={@label} data-role={"crash-" <> @field}>
      <button
        :for={{value, label} <- @options}
        type="button"
        class={["widget__menu-option", value == @chosen && "is-active"]}
        {%{("data-" <> @field) => value}}
        aria-pressed={to_string(value == @chosen)}
        phx-click="crash_section_pick"
        phx-value-widget={dom_id(@item)}
        phx-value-item={Widget.full_key(@item)}
        phx-value-key={"crash_" <> @field}
        phx-value-choice={value}
      ><%= label %></button>
    </div>
    """
  end
end
