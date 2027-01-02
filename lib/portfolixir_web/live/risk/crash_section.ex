defmodule PortfolixirWeb.Risk.CrashSection do
  @moduledoc """
  The **Crashes** section on the page Risk (Sprint 29 C6; FR-54, #1421;
  ADR-0058 §9 and its amendment's F1 to F4; board
  `ux-design-2026-11-12-sprint29/01-crash-section`, and board 02 ④ for the
  crash benchmark's inline choice; plan D-5 P1 to P9 and Q2).

  Top to bottom:

    * the comparison of the falls (Sprint 44 W2; ADR-0058's amendment of
      2027-01-01), the full size of the widget „Dips im Vergleich“
      (`Dips.section/1`) with its own switches: every fall from 5 % and every
      security at once. It loads after the page, and its choice is the
      component's, not the address's;
    * one bar of labelled controls (DESIGN.md, "Labelled controls start on
      one edge", the shared `PortfolixirWeb.ControlBar.bar/1` of issue
      1435): **Fenster**, a select of every crash and manual window
      newest first (P2) and under them the dips in a group of their own, then **Liste** (Verlierer · Gewinner · Erholer) and
      **Wertpapiere** (Im Depot · Ganzer Katalog);
    * the window line: its name, its kind, its dates, the crash benchmark's
      fall in its own currency and its recovery;
    * the list: eight entries as `Portfolixir.Crashes.rankings/3` answers
      them, each a bar against the crash benchmark's dashed line, its
      figure, the difference in points and, for the rebounders, the days to
      the pre-crash close; the basis line; the unanswered counted;
    * the windows behind a disclosure: the rule and the crash benchmark
      with „Ändern“ (board 02 ④, Q2), every window with its kind, the names
      without a window, and the forms that name, draw, edit and delete.

  **The screen answers as the API does** (plan D-1, item 7): every list is
  `Crashes.rankings/3` over `view:<id>` (the page's view, P3) or
  `catalogue`, the call `GET /api/v1/crashes/:key/rankings` makes. With no
  view chosen (Everything), „Im Depot“ asks for `held`, the securities held
  today in any depot (the closing act, #1421).

  **The choice is kept in the address** (P4): `crash` (the window's key),
  `crash_list` and `crash_universe`; without one the section opens on the
  newest window that is no dip, the losers and „Im Depot“. With `form=name`
  beside it (ADR-0062's amendment of 2026-12-17, point 3; Sprint 46 C2: „Namen
  geben“ in „Dips und Crashes“) the address opens the form that names the
  detected window `crash`; any other form, and a key of no such window, opens
  the page as it is. Saving and giving up leave that address by a patch that
  replaces it, so neither a reload nor a step back opens the form again.

  **The privacy mode changes nothing here:** the section holds percentages,
  dates and day counts only, each formatted by a `plain_*` or percent form
  (`PortfolixirWeb.PrivacyMode`).

  **No verdict** (ADR-0058 §8): the lists compare prices; nothing says what
  to buy.

  **Embedded in a dashboard** (`embedded: true`; Sprint 32 W4, the widget
  „Crashes“ `crash_section`, `PortfolixirWeb.Dashboard.Widgets.CrashWindows`):
  the same section without its heading (the widget's frame carries the
  title and this ⓘ, `info_lines/0`) and without the tab's
  `section.workspace-section` around it (the S32 closing act: its padding,
  fill and hairline stood inside the widget's surface), its ids under the
  component's id, the choice of window kept in the component instead of
  the address, the list and the universe in the frame's ⋯ menu,
  which the dashboard keeps and hands in as `choice`, and the writes left
  to the Risk tab (ADR-0022's amendment of
  2026-11-21, point 3): the windows' disclosure has no form and no button
  that writes, the benchmark's choice and „Fenster anlegen“ are links to the
  tab, and a write pushed by hand changes nothing.

  Embedded, its figures keep the widgets' rules (DESIGN.md, "Figures: one set
  of rules"; ADR-0062's third amendment of 2027-01-01): the fall is the one
  control over them, in place of the window line what it does not say itself,
  the benchmark's fall and the recovery (`Figures.key_figures/1`), and the
  list is `Figures.measured/1`, each bar against the dashed line.
  """
  use Phoenix.LiveComponent
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Actor
  alias Portfolixir.Crashes
  alias Portfolixir.Settings
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.BenchmarkChoices
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.DipsTable
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.KeptView
  alias PortfolixirWeb.Dashboard.Widgets.Dips
  alias PortfolixirWeb.FieldLabel
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveEventGuard
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.SecurityNames

  @lists ~w(losers winners rebounders)
  @universes ~w(depot catalogue)
  @param_keys ~w(crash crash_list crash_universe)
  # What no address of the section carries on: the form an address opened.
  @form_key "form"
  @hundred Decimal.new(100)
  @steps [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000, 2000, 5000]
  # --- S32 W4 begin ---
  # The events that write or open a form: the tab's alone.
  @writes ~w(crash_choose_benchmark crash_add_window crash_name_open crash_manual_edit
             crash_from_name_open crash_cancel crash_save_benchmark crash_window_save
             crash_from_name_save crash_unname crash_manual_delete)

  # --- S32 W4 end ---

  @impl true
  def mount(socket) do
    {:ok,
     socket
     |> LiveEventGuard.attach()
     |> assign(form: nil, errors: [], posted: %{}, show_unanswered: false, loaded_for: nil)
     |> assign(
       dips_view: KeptView.of("dips", "XL", %{}),
       dips_pick: Dips.pick(),
       dips_all: false,
       dips_card: nil,
       dips_busy: false,
       dips_key: nil
     )}
  end

  @impl true
  def update(assigns, socket) do
    # --- S32 W4 begin ---
    # Embedded, the choice is the component's own from its first update on.
    embedded = Map.get(assigns, :embedded, false)

    socket =
      socket
      |> assign(Map.take(assigns, [:id, :view_id]))
      |> assign(:catalogue_only, Map.get(assigns, :catalogue_only, false))
      |> assign(:embedded, embedded)
      |> then(fn socket ->
        if embedded and Map.has_key?(socket.assigns, :params),
          do: socket,
          else: assign(socket, :params, assigns.params)
      end)
      # The S32 closing act: embedded, the list and the universe are the
      # frame's, handed in by the dashboard; the window stays the
      # component's own.
      |> then(fn socket ->
        if embedded,
          do: update(socket, :params, &Map.merge(&1, Map.get(assigns, :choice, %{}))),
          else: socket
      end)

    # --- S32 W4 end ---

    key = {socket.assigns.params, socket.assigns.view_id}

    if socket.assigns.loaded_for == key do
      {:ok, socket}
    else
      {:ok, socket |> assign(:loaded_for, key) |> load() |> open_address()}
    end
  end

  # The form the address names, for a window detected now.
  defp open_address(%{assigns: %{embedded: false, params: %{@form_key => "name"}}} = socket) do
    key = socket.assigns.params["crash"]

    if Enum.any?(socket.assigns.listing.detected, &(&1.key == key)),
      do: open_form(socket, {:name, key}),
      else: socket
  end

  defp open_address(socket), do: socket

  # -- the read ---------------------------------------------------------------

  defp load(socket) do
    listing = Crashes.list_windows(min_depth: :dip)
    windows = ordered(listing)
    params = socket.assigns.params

    window = chosen_window(windows, params["crash"])
    list = if params["crash_list"] in @lists, do: params["crash_list"], else: "losers"

    # #1366 (board 02 ⑥): without a portfolio there is no depot, so the
    # section reads the whole catalogue.
    universe =
      cond do
        socket.assigns.catalogue_only -> "catalogue"
        params["crash_universe"] in @universes -> params["crash_universe"]
        true -> "depot"
      end

    socket
    |> assign(
      listing: listing,
      windows: windows,
      window: window,
      list: list,
      universe: universe
    )
    |> rank()
    |> compare()
  end

  # The comparison of the falls, read after the page and again only where its
  # question or the falls it answers over changed: another view or switch,
  # another benchmark, a name given. The answer before stays until the next.
  defp compare(%{assigns: %{embedded: true}} = socket), do: socket

  defp compare(%{assigns: assigns} = socket) do
    pick =
      if assigns.catalogue_only,
        do: %{assigns.dips_pick | universe: "catalogue"},
        else: assigns.dips_pick

    ask = Dips.ask_section(assigns.view_id, assigns.dips_view, pick, assigns.dips_all)
    key = {ask, assigns.listing.detected}

    if key == assigns.dips_key do
      socket
    else
      socket
      |> assign(dips_pick: pick, dips_key: key, dips_busy: assigns.dips_card != nil)
      |> CappedAsync.start_latest(:dips, fn -> Dips.read(ask) end)
    end
  end

  @impl true
  def handle_async(:dips, result, socket) do
    with {:current, socket} <- CappedAsync.landed(socket, :dips) do
      card = with {:ok, card} <- result, do: card, else: (_exit -> :error)
      {:noreply, assign(socket, dips_card: card, dips_busy: false)}
    else
      {:superseded, socket} -> {:noreply, socket}
    end
  end

  defp rank(%{assigns: %{window: nil}} = socket), do: assign(socket, :ranking, nil)

  defp rank(socket) do
    %{window: window, list: list, universe: universe, view_id: view_id} = socket.assigns
    api_universe = api_universe(universe, view_id)

    ranking =
      case Crashes.rankings(window.key, api_universe,
             list: list,
             include_unanswered: socket.assigns.show_unanswered
           ) do
        {:ok, payload} -> twin_ids(payload)
        {:error, _refusal} -> nil
      end

    assign(socket, :ranking, ranking)
  end

  # UAT-13's rule: a row whose name another row shows for another security
  # carries the identifier that tells it apart (its ISIN, else its number).
  defp twin_ids(%{entries: entries} = payload) do
    entries =
      entries
      |> Enum.map(&Map.merge(&1, %{security_id: &1.security.id, isin: &1.security.isin}))
      |> SecurityNames.put_twin_ids(& &1.security.name)

    %{payload | entries: entries}
  end

  # „Im Depot“ is the page's view's holdings today, or with no view chosen
  # the holdings today in any depot; the API's universe either way.
  defp api_universe("catalogue", _view_id), do: "catalogue"
  defp api_universe("depot", nil), do: "held"
  defp api_universe("depot", view_id), do: "view:#{view_id}"

  # Every window, newest first (P4): by start, a detected one before a
  # manual one of the same day, then by key.
  defp ordered(listing) do
    Enum.sort(listing.detected ++ listing.manual, fn a, b ->
      case Date.compare(a.start, b.start) do
        :gt -> true
        :lt -> false
        :eq -> {a.kind, a.key} <= {b.kind, b.key}
      end
    end)
  end

  defp chosen_window([], _key), do: nil

  # Without a choice the newest that is no dip, as before the dips were known.
  defp chosen_window([newest | _] = windows, key) do
    Enum.find(windows, &(&1.key == key)) || Enum.find(windows, newest, &(not dip?(&1)))
  end

  # A manual window has no depth: its dates are the operator's.
  defp dip?(window), do: Map.get(window, :depth) == :dip

  # -- the events -------------------------------------------------------------

  @impl true
  # --- S32 W4 begin ---
  # Embedded: no write and no form; the choice changes in the component.
  def handle_event(event, _params, %{assigns: %{embedded: true}} = socket)
      when event in @writes,
      do: {:noreply, socket}

  def handle_event("crash_window", %{"crash" => key}, %{assigns: %{embedded: true}} = socket)
      when is_binary(key),
      do: {:noreply, pick(socket, %{"crash" => key})}

  # --- S32 W4 end ---

  def handle_event("crash_window", %{"crash" => key}, socket) when is_binary(key) do
    {:noreply, push_patch(socket, to: path(socket.assigns, %{"crash" => key}))}
  end

  def handle_event("dips_pick", %{"field" => field, "to" => value}, socket) do
    socket =
      cond do
        not Dips.choice?(field, value) -> socket
        field == "universe" -> update(socket, :dips_pick, &%{&1 | universe: value})
        true -> update(socket, :dips_view, &KeptView.switch(&1, field, value))
      end

    {:noreply, compare(socket)}
  end

  def handle_event(
        "dips_sort",
        %{"by" => by},
        %{assigns: %{dips_card: %{state: :ok} = card}} = socket
      ) do
    case DipsTable.pressed(by, card) do
      nil ->
        {:noreply, socket}

      sort ->
        {:noreply, socket |> update(:dips_pick, &%{&1 | sort: sort, said: true}) |> compare()}
    end
  end

  def handle_event("dips_all", _params, socket),
    do: {:noreply, socket |> update(:dips_all, &(not &1)) |> compare()}

  def handle_event("crash_choose_benchmark", _params, socket),
    do: {:noreply, open_form(socket, :benchmark)}

  def handle_event("crash_add_window", _params, socket),
    do: {:noreply, open_form(socket, :manual_new)}

  def handle_event("crash_name_open", %{"key" => key}, socket) when is_binary(key),
    do: {:noreply, open_form(socket, {:name, key})}

  def handle_event("crash_manual_edit", %{"key" => key}, socket) when is_binary(key),
    do: {:noreply, open_form(socket, {:manual, key})}

  def handle_event("crash_from_name_open", %{"key" => key}, socket) when is_binary(key),
    do: {:noreply, open_form(socket, {:from_name, key})}

  def handle_event("crash_cancel", _params, socket),
    do: {:noreply, socket |> assign(form: nil, errors: [], posted: %{}) |> leave_address()}

  def handle_event("crash_toggle_unanswered", _params, socket) do
    {:noreply, socket |> assign(:show_unanswered, not socket.assigns.show_unanswered) |> rank()}
  end

  def handle_event("crash_save_benchmark", %{"crash_benchmark" => raw}, socket)
      when raw != "" do
    with {:ok, id} <- LiveParam.fetch_id(raw),
         {:ok, _security} <- Settings.set_crash_benchmark(Actor.owner_ui(), id) do
      {:noreply, socket |> assign(form: nil, errors: []) |> load()}
    else
      _refused ->
        {:noreply,
         assign(socket, :errors, [gettext("This security cannot be the crash benchmark.")])}
    end
  end

  # Board 02 ④ A: with none chosen the select opens on a disabled
  # „— choose —“, which a browser does not send; saving it unchanged is
  # refused in the form and writes nothing.
  def handle_event("crash_save_benchmark", _params, socket),
    do: {:noreply, assign(socket, :errors, [gettext("Choose a security first.")])}

  def handle_event("crash_window_save", %{"window" => attrs}, socket) when is_map(attrs) do
    save(socket.assigns.form, texts(attrs), socket)
  end

  def handle_event("crash_from_name_save", %{"window" => attrs}, socket) when is_map(attrs) do
    with {:from_name, key} <- socket.assigns.form do
      attrs = attrs |> texts() |> Map.take(["name", "trough"])

      case Crashes.manual_window_from_name(Actor.owner_ui(), key, attrs) do
        {:ok, window} -> {:noreply, written(socket, "m:#{window.id}")}
        {:error, refusal} -> {:noreply, refused(socket, refusal, attrs)}
      end
    else
      _no_form -> {:noreply, socket}
    end
  end

  def handle_event("crash_unname", %{"key" => key}, socket) when is_binary(key) do
    _result = Crashes.unname_window(Actor.owner_ui(), key)
    {:noreply, socket |> assign(form: nil, errors: []) |> load()}
  end

  def handle_event("crash_manual_delete", %{"key" => key}, socket) when is_binary(key) do
    _result = Crashes.delete_manual_window(Actor.owner_ui(), key)
    {:noreply, socket |> assign(form: nil, errors: []) |> load()}
  end

  # An event this section does not know, or a payload it cannot read,
  # changes nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # A form's fields as text: a value no input sends (a list, a map) is
  # dropped, so the write refuses it as missing, never crashes on it.
  defp texts(attrs) do
    for {field, value} <- attrs,
        is_binary(field) and is_binary(value),
        into: %{},
        do: {field, value}
  end

  defp open_form(socket, form), do: assign(socket, form: form, errors: [], posted: %{})

  # --- S32 W4 begin ---
  # Embedded: the window chosen in the component, read at once (the S32
  # closing act: the list and the universe arrive from the widget's frame
  # through `update/2`, so only the embedded window's event calls this).
  defp pick(%{assigns: %{embedded: true}} = socket, changes) do
    socket = update(socket, :params, &Map.merge(&1, changes))

    socket
    |> assign(:loaded_for, {socket.assigns.params, socket.assigns.view_id})
    |> load()
  end

  # An id of the section: its own on the tab, under the component's id
  # embedded, so two widgets never share one.
  defp dom(%{embedded: true, id: id}, name), do: id <> "-" <> name
  defp dom(_assigns, name), do: name

  @doc "What the section's ⓘ says: the rule, the prices, the lists, no verdict."
  @spec info_lines() :: [String.t()]
  def info_lines do
    [
      gettext(
        "A window opens once the crash benchmark closes 5% or more below its high: a dip, and from 10% a crash. It starts on the last day at the high and ends on the lowest close before the recovery, the earliest of equal lows."
      ),
      gettext(
        "Detected in the benchmark's currency, listed in EUR at each close's exchange rate; splits adjusted."
      ),
      gettext(
        "The price on a day: the last close on or before it, at most 7 days old. Without a price or an exchange rate no answer, never a zero."
      ),
      gettext(
        "Dashed: the crash benchmark over the same days; without its price or exchange rate on those days, no comparison."
      ),
      gettext(
        "Rebounders: from the own low between high and low to three calendar months after the low; days to the pre-crash close in calendar days."
      ),
      gettext("Ties by figure, then name, then ISIN. Benchmarks are in no list."),
      gettext("No verdict: the lists compare prices, they do not say what to buy.")
    ]
  end

  # --- S32 W4 end ---

  defp save({:name, key}, attrs, socket) do
    attrs = Map.take(attrs, ["name"])

    case Crashes.name_window(Actor.owner_ui(), key, attrs) do
      {:ok, _name} -> {:noreply, written(socket, nil)}
      {:error, refusal} -> {:noreply, refused(socket, refusal, attrs)}
    end
  end

  defp save(:manual_new, attrs, socket) do
    attrs = Map.take(attrs, ["name", "start", "trough"])

    case Crashes.create_manual_window(Actor.owner_ui(), attrs) do
      {:ok, window} -> {:noreply, written(socket, "m:#{window.id}")}
      {:error, refusal} -> {:noreply, refused(socket, refusal, attrs)}
    end
  end

  defp save({:manual, key}, attrs, socket) do
    attrs = Map.take(attrs, ["name", "start", "trough"])

    case Crashes.update_manual_window(Actor.owner_ui(), key, attrs) do
      {:ok, _window} -> {:noreply, written(socket, nil)}
      {:error, refusal} -> {:noreply, refused(socket, refusal, attrs)}
    end
  end

  defp save(_form, _attrs, socket), do: {:noreply, socket}

  # A write landed: the form closes and the section reads again; a new
  # window is chosen in the address.
  defp written(socket, nil),
    do: socket |> assign(form: nil, errors: [], posted: %{}) |> load() |> leave_address()

  defp written(socket, key) do
    socket
    |> assign(form: nil, errors: [], posted: %{})
    |> load()
    |> push_patch(to: path(socket.assigns, %{"crash" => key}))
  end

  # The address that opened a form is left with it.
  defp leave_address(%{assigns: %{params: %{@form_key => _form}}} = socket),
    do: push_patch(socket, to: path(socket.assigns, %{}), replace: true)

  defp leave_address(socket), do: socket

  # A window gone (deleted, or no longer detected) or a name that has a
  # window again: the section is read again before the message says so.
  defp refused(socket, refusal, attrs) when refusal in [:not_found, :name_has_window],
    do: socket |> load() |> assign(errors: refusal_messages(refusal), posted: attrs)

  defp refused(socket, refusal, attrs),
    do: assign(socket, errors: refusal_messages(refusal), posted: attrs)

  defp refusal_messages(%Ecto.Changeset{} = changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(&FieldLabel.translate_error/1)
    |> Enum.map(fn {field, messages} -> "#{field_label(field)}: #{Enum.join(messages, ", ")}" end)
  end

  defp refusal_messages(:name_has_window),
    do: [gettext("This name has a window again: it is read there.")]

  defp refusal_messages(_refusal),
    do: [gettext("This window no longer exists: the section was read again.")]

  defp field_label(:name), do: gettext("Name")
  defp field_label(:start), do: pgettext("crash", "High")
  defp field_label(:trough), do: pgettext("crash", "Low")
  defp field_label(other), do: FieldLabel.label(other)

  # The page's address with the section's choice: the page's own pairs
  # first (the view), then the window, the list and the universe.
  defp path(assigns, changes) do
    kept =
      assigns.params
      |> Enum.reject(fn {key, _value} -> key in [@form_key | @param_keys] end)
      |> Enum.sort()

    choice =
      Map.merge(
        %{
          "crash" => assigns.window && assigns.window.key,
          "crash_list" => assigns.list,
          "crash_universe" => assigns.universe
        },
        changes
      )

    pairs = kept ++ for key <- @param_keys, choice[key], do: {key, choice[key]}
    "/risk?" <> URI.encode_query(pairs)
  end

  # -- the render -------------------------------------------------------------

  @impl true
  def render(assigns) do
    assigns =
      assign(assigns,
        benchmark: assigns.listing.benchmark,
        reason: assigns.listing.reason
      )

    ~H"""
    <%!-- The S32 closing act: embedded, the section's inner part alone on
         the widget's surface; the tab keeps its section. --%>
    <section
      class={["crash-section", if(@embedded, do: "crash-section--embedded", else: "workspace-section")]}
      id={dom(assigns, "risk-crashes")}
      aria-labelledby={if not @embedded, do: "risk-crashes-title"}
    >
      <header :if={not @embedded} class="section-head">
        <div class="section-title">
          <h2 id="risk-crashes-title"><%= gettext("Crashes") %></h2>
          <AppShell.section_info>
            <:line :for={line <- info_lines()}><%= line %></:line>
          </AppShell.section_info>
        </div>
      </header>

      <AppShell.data_note :if={@reason} severity={:note} data-role="crash-no-benchmark">
        <%= reason_text(@reason) %>
        <%!-- Sprint 32 W4: embedded, the choice is the tab's, linked. --%>
        <.link :if={@embedded} navigate="/risk" class="link-button" data-role="crash-choose-benchmark">
          <%= gettext("Choose crash benchmark") %>
        </.link>
        <button
          :if={not @embedded}
          type="button"
          class="link-button"
          data-role="crash-choose-benchmark"
          phx-click="crash_choose_benchmark"
          phx-target={@myself}
        >
          <%= gettext("Choose crash benchmark") %>
        </button>
      </AppShell.data_note>

      <Dips.section
        :if={not @embedded and @listing.detected != []}
        id="risk-dips"
        card={@dips_card}
        view={@dips_view}
        pick={@dips_pick}
        all={@dips_all}
        busy={@dips_busy}
        catalogue_only={@catalogue_only}
        target={@myself}
      />

      <%= if @windows == [] do %>
        <p class="empty-state" data-role="crash-empty">
          <%= gettext("No window yet.") %>
          <.link :if={@embedded} navigate="/risk" class="link-button" data-role="crash-add-window">
            <%= gettext("Add window") %>
          </.link>
          <button
            :if={not @embedded}
            type="button"
            class="link-button"
            data-role="crash-add-window"
            phx-click="crash_add_window"
            phx-target={@myself}
          >
            <%= gettext("Add window") %>
          </button>
        </p>
      <% else %>
        <.bar
          myself={@myself}
          embedded={@embedded}
          prefix={dom(assigns, "")}
          windows={@windows}
          window={@window}
          list={@list}
          universe={@universe}
          catalogue_only={@catalogue_only}
          paths={%{
            lists: Map.new(lists(), fn {list, _label} -> {list, path(assigns, %{"crash_list" => list})} end),
            universes: Map.new(universes(), fn {universe, _label} -> {universe, path(assigns, %{"crash_universe" => universe})} end)
          }}
        />

        <.window_figures :if={@embedded} window={@window} benchmark={@benchmark} ranking={@ranking} list={@list} />
        <.window_line
          :if={not @embedded}
          window={@window}
          benchmark={@benchmark}
          ranking={@ranking}
          list={@list}
          catalogue_only={@catalogue_only}
        />
        <p :if={Map.get(@window, :provisional, false)} class="hint crash-provisional" data-role="crash-ongoing-hint">
          <%= gettext("The window is ongoing: while %{benchmark} closes lower, the low and the lists move with it.",
            benchmark: @benchmark && @benchmark.name
          ) %>
        </p>

        <.list_table
          :if={@ranking}
          ranking={@ranking}
          list={@list}
          universe={@universe}
          scope={api_universe(@universe, @view_id)}
          embedded={@embedded}
          id={dom(assigns, "crash-list")}
        />
        <p :if={is_nil(@ranking)} class="empty-state" data-role="crash-no-list">
          <%= gettext("This list cannot be read for this view.") %>
        </p>
        <.unanswered :if={@ranking} ranking={@ranking} show={@show_unanswered} myself={@myself} />
      <% end %>

      <%!-- The S32 closing act's UAT, finding 5: embedded, the windows'
           disclosure is drawn too, read-only (no form, no button that
           writes), „Fenster bearbeiten →“ leading to the tab. --%>
      <.windows
        :if={@windows != [] or @listing.unmatched_names != [] or @form != nil}
        myself={@myself}
        embedded={@embedded}
        prefix={dom(assigns, "")}
        listing={@listing}
        windows={@windows}
        benchmark={@benchmark}
        form={@form}
        errors={@errors}
        posted={@posted}
      />
    </section>
    """
  end

  defp reason_text("no_crash_benchmark"),
    do:
      gettext("No crash benchmark chosen: the rule detects no windows, manual ones still apply.")

  defp reason_text(_unavailable),
    do:
      gettext(
        "The crash benchmark is no longer available: the rule detects no windows, manual ones still apply."
      )

  @doc "The lists the section answers, with their names: Verlierer, Gewinner, Erholer."
  @spec lists() :: [{String.t(), String.t()}]
  def lists,
    do: [
      {"losers", pgettext("crash list", "Losers")},
      {"winners", pgettext("crash list", "Winners")},
      {"rebounders", pgettext("crash list", "Rebounders")}
    ]

  @doc "The universes the section reads, with their names: Im Depot, Ganzer Katalog."
  @spec universes() :: [{String.t(), String.t()}]
  def universes,
    do: [
      {"depot", pgettext("crash universe", "In depot")},
      {"catalogue", pgettext("crash universe", "Whole catalogue")}
    ]

  # The bar of labelled controls (DESIGN.md, "Labelled controls start on
  # one edge"): the window's select first (P2), then the list and the
  # universe, on the shared `PortfolixirWeb.ControlBar.bar/1` (issue 1435):
  # one line while it fits, the label column from 900 px of the bar, labels
  # above at 330 px. The fold is the Lane L walk's measure: with the
  # window's select at its old 20.5rem cap the line wrapped up to an 893 px
  # bar (German; board 06 ⑫), and the bar is 924 px at a 1200 px window.
  # On the line the window's group takes the room the line leaves, from
  # 16rem up to its own width (app.css; board 06 ⑮), so the line needs 805
  # px in DejaVu Sans, the fallback a device without Inter draws in, and
  # 770 in Inter; since Sprint 30's closing act after CI the select has no
  # fixed cap, only that room (board ux-design-2026-11-15-sprint30/05).
  # Embedded, the window is the one choice, and its options say what it is.
  defp bar(%{embedded: true} = assigns) do
    ~H"""
    <form id={@prefix <> "crash-window-form"} class="crash-pick" data-role="crash-bar" phx-change="crash_window" phx-target={@myself}>
      <select id={@prefix <> "crash-window"} name="crash" aria-label={pgettext("crash", "Window")}>
        <.window_options windows={@windows} window={@window} />
      </select>
    </form>
    """
  end

  defp bar(assigns) do
    ~H"""
    <ControlBar.bar class="crash-bar" fold={900} data-role="crash-bar">
      <:group
        label={pgettext("crash", "Window")}
        for={@prefix <> "crash-window"}
        form={[id: @prefix <> "crash-window-form", "phx-change": "crash_window", "phx-target": @myself]}
      >
        <select id={@prefix <> "crash-window"} name="crash">
          <.window_options windows={@windows} window={@window} />
        </select>
      </:group>
      <:group label={pgettext("crash", "List")} label_id={@prefix <> "crash-list-label"}>
        <div class="segmented-control" data-role="crash-list" role="group" aria-labelledby={@prefix <> "crash-list-label"}>
          <.link
            :for={{list, label} <- lists()}
            patch={@paths.lists[list]}
            class={["segmented-control__option", @list == list && "is-active"]}
            data-list={list}
            aria-current={if @list == list, do: "true"}
          >
            <%= label %>
          </.link>
        </div>
      </:group>
      <:group
        :if={not @catalogue_only}
        label={gettext("Securities")}
        label_id={@prefix <> "crash-universe-label"}
      >
        <div class="segmented-control" data-role="crash-universe" role="group" aria-labelledby={@prefix <> "crash-universe-label"}>
          <.link
            :for={{universe, label} <- universes()}
            patch={@paths.universes[universe]}
            class={["segmented-control__option", @universe == universe && "is-active"]}
            data-universe={universe}
            aria-current={if @universe == universe, do: "true"}
          >
            <%= label %>
          </.link>
        </div>
      </:group>
    </ControlBar.bar>
    """
  end

  attr(:windows, :list, required: true)
  attr(:window, :map, required: true, doc: "the one that is chosen")

  # The windows that are no dip, and under them the dips in a group.
  defp window_options(assigns) do
    {dips, others} = Enum.split_with(assigns.windows, &dip?/1)
    assigns = assign(assigns, dips: dips, others: others)

    ~H"""
    <option :for={window <- @others} value={window.key} selected={window.key == @window.key}>
      <%= option_label(window) %>
    </option>
    <optgroup :if={@dips != []} label={gettext("Dips, from 5% to under 10%")}>
      <option :for={window <- @dips} value={window.key} selected={window.key == @window.key}>
        <%= option_label(window) %>
      </option>
    </optgroup>
    """
  end

  defp option_label(window) do
    name = window.name || gettext("Unnamed")

    text =
      if Map.get(window, :provisional, false) do
        gettext("%{name} · since %{date} · ongoing", name: name, date: Format.date(window.start))
      else
        "#{name} · #{Format.date(window.start)}–#{Format.date(window.trough)}"
      end

    if window.kind == "manual",
      do: text <> " · " <> pgettext("crash kind", "manual"),
      else: text
  end

  attr(:window, :map, required: true)
  attr(:benchmark, :any, required: true)
  attr(:ranking, :any, required: true)
  attr(:list, :string, required: true)

  # Embedded, what the select does not say of the window: the benchmark's fall
  # in its own currency, when the old price was back, and for the rebounders
  # how long the rise is measured. A window drawn by hand has the last alone.
  defp window_figures(assigns) do
    assigns =
      assign(assigns,
        detected: assigns.window.kind == "detected",
        provisional: Map.get(assigns.window, :provisional, false),
        span: assigns.list == "rebounders" && assigns.ranking
      )

    ~H"""
    <Figures.key_figures :if={@detected or @span} label={gettext("About the window")} data-role="crash-window">
      <:figure
        :if={@detected and @benchmark}
        label={gettext("Crash benchmark")}
        line={gettext("%{benchmark} in %{currency}", benchmark: @benchmark.name, currency: @benchmark.currency_code)}
        tone={Format.displayed_percent_sign(@window.decline)}
        role="crash-decline"
      ><%= Format.signed_percentage(@window.decline) %></:figure>
      <:figure
        :if={@detected}
        label={gettext("Recovered")}
        line={@provisional && gettext("Low so far %{date}", date: Format.date(@window.trough))}
        role="crash-recovered"
      ><%= if @provisional, do: gettext("not yet"), else: Format.date(@window.recovered_on) %></:figure>
      <:figure :if={@span} label={gettext("Recovery measured to")} line={span_line(@span)} role="crash-span">
        <%= Format.date(@span.measured_to) %>
      </:figure>
    </Figures.key_figures>
    """
  end

  defp span_line(%{provisional: true, completes_on: %Date{} = date}),
    do: gettext("provisional, complete on %{date}", date: Format.date(date))

  defp span_line(%{provisional: true}), do: pgettext("crash", "provisional")
  defp span_line(_complete), do: gettext("low + 3 months")

  # The window line: name, kind, dates, the benchmark's fall in its own
  # currency and the recovery.
  defp window_line(assigns) do
    assigns = assign(assigns, :provisional, Map.get(assigns.window, :provisional, false))

    ~H"""
    <p class="crash-window" data-role="crash-window">
      <b :if={@window.name}><%= @window.name %></b>
      <b :if={is_nil(@window.name)}><i><%= gettext("Unnamed") %></i></b>
      <.kind_badge kind={@window.kind} />
      <.dip_badge window={@window} />
      <span>
        <%= pgettext("crash", "High") %> <b><%= Format.date(@window.start) %></b>
        →
        <%= if @provisional, do: pgettext("crash", "low so far"), else: pgettext("crash line", "low") %>
        <b><%= Format.date(@window.trough) %></b>
        <span :if={@provisional} class="badge badge-warning"><%= pgettext("crash", "provisional") %></span>
      </span>
      <span :if={@window.kind == "detected" and @benchmark}>
        <%= @benchmark.name %>
        <b class={sign_class(@window.decline)}><%= Format.signed_percentage(@window.decline) %></b>
        <%= gettext("in %{currency}", currency: @benchmark.currency_code) %>
      </span>
      <span :if={@window.kind == "detected"}>
        <%= if @provisional,
          do: pgettext("crash", "ongoing"),
          else: gettext("recovered on %{date}", date: Format.date(@window.recovered_on)) %>
      </span>
      <span :if={@list == "rebounders" and @ranking}>
        <%= gettext("Recovery measured to") %> <b><%= Format.date(@ranking.measured_to) %></b>
        <%= if @ranking.provisional do %>
          <span class="badge badge-warning"><%= pgettext("crash", "provisional") %></span>
          <%= if @ranking.completes_on do %>
            · <%= gettext("complete on %{date}", date: Format.date(@ranking.completes_on)) %>
          <% end %>
        <% else %>
          <%= gettext("(low + 3 months)") %>
        <% end %>
      </span>
      <span :if={@catalogue_only} class="hint" data-role="crash-catalogue-only">
        <%= pgettext("crash universe", "Whole catalogue") %>
      </span>
    </p>
    """
  end

  attr(:kind, :string, required: true)

  defp kind_badge(assigns) do
    ~H"""
    <span :if={@kind == "manual"} class="badge crash-badge--manual"><%= pgettext("crash kind", "manual") %></span>
    <span :if={@kind != "manual"} class="badge badge--neutral"><%= pgettext("crash kind", "detected") %></span>
    """
  end

  attr(:window, :map, required: true)

  # A dip is named one; a crash is what the section holds anyway.
  defp dip_badge(assigns) do
    ~H"""
    <span :if={dip?(@window)} class="badge badge--neutral"><%= pgettext("crash depth", "Dip") %></span>
    """
  end

  # The list: rank, name (with „im Depot“ in the catalogue), the bar
  # against the benchmark's dashed line, the figure, the points and, for
  # the rebounders, the days back. At a phone's width each row is two
  # lines (P5), by the stylesheet alone. Embedded it is the widgets' list of
  # values against a line of their own.
  defp list_table(assigns) do
    reference = assigns.ranking.reference && assigns.ranking.reference.return
    values = Enum.map(assigns.ranking.entries, & &1.return)
    scale = scale(if(reference, do: [reference | values], else: values))

    assigns =
      assign(assigns,
        reference: reference,
        scale: scale,
        rebound?: assigns.list == "rebounders",
        catalogue?: assigns.universe == "catalogue",
        benchmark_name: assigns.ranking.benchmark && assigns.ranking.benchmark.name
      )

    ~H"""
    <%= if @ranking.entries == [] do %>
      <p class="empty-state" data-role="crash-list-empty"><%= gettext("No security with an answer.") %></p>
    <% else %>
      <.measured_list :if={@embedded} {assigns} />
      <div :if={not @embedded} class="data-table-wrapper">
        <table class={["data-table crash-table", @rebound? && "is-rebound"]} data-list={@list}>
          <thead>
            <tr>
              <th class="crash-rank">#</th>
              <th class="crash-name"><%= gettext("Security") %></th>
              <th class="crash-plot">
                <%= if @rebound?,
                  do: gettext("Rise from own low, EUR"),
                  else: gettext("Price return high → low, EUR") %>
              </th>
              <th class="num crash-fig">%</th>
              <th :if={@reference} class="num crash-pp">
                <%= gettext("vs. %{benchmark}", benchmark: @benchmark_name) %>
              </th>
              <th :if={@rebound?} class="num crash-days"><%= gettext("Days to pre-crash close") %></th>
            </tr>
          </thead>
          <tbody>
            <tr
              :for={entry <- @ranking.entries}
              {row_attrs(entry)}
            >
              <td class="crash-rank"><%= entry.rank %></td>
              <td class="crash-name">
                <%= entry.security.name %><SecurityNames.twin_id tag={entry.twin_id} /><span
                  :if={@catalogue? and entry.held}
                  class="badge badge--neutral"
                  data-role="crash-held"
                ><%= pgettext("crash", "in depot") %></span>
              </td>
              <td class="crash-plot" aria-hidden="true">
                <.track entry={entry} scale={@scale} reference={@reference} />
              </td>
              <td class={["num crash-fig", sign_class(entry.return)]} data-role="crash-figure">
                <%= Format.signed_percentage(entry.return) %>
              </td>
              <td :if={@reference} class="num crash-pp">
                <%= Format.in_points(Format.plain_signed_decimal(entry.vs_benchmark_pp, 1)) %>
              </td>
              <td :if={@rebound?} class={["num crash-days", entry.not_yet && "crash-notyet"]} data-role="crash-days">
                <span class="crash-days__label"><%= gettext("Days to pre-crash close") %>:</span>
                <%= if entry.not_yet, do: gettext("not yet"), else: entry.days_back %>
              </td>
            </tr>
          </tbody>
          <tfoot aria-hidden="true">
            <tr>
              <td class="crash-rank"></td>
              <td class="crash-name"></td>
              <td class="crash-plot">
                <div class="crash-axis">
                  <span :for={tick <- ticks(@scale)} style={"left:#{position(@scale, tick)}%"}>
                    <%= tick_label(tick) %>
                  </span>
                </div>
              </td>
              <td class="crash-fig"></td>
              <td :if={@reference} class="crash-pp"></td>
              <td :if={@rebound?} class="crash-days"></td>
            </tr>
          </tfoot>
        </table>
      </div>
    <% end %>
    <p class="summary-basis crash-basis" data-role="crash-basis">
      <%= basis_text(@ranking, @list, @scope) %>
    </p>
    """
  end

  # Name, figure, difference and bar; for the rebounders when the old price was
  # back, which a phone says in words, where the column has no head.
  defp measured_list(assigns) do
    assigns =
      assign(assigns,
        title: list_title(assigns.list, assigns.universe),
        return_label:
          if(assigns.rebound?, do: gettext("Rise"), else: pgettext("crash", "Price return")),
        days_label: if(assigns.rebound?, do: gettext("Days to pre-crash close"))
      )

    ~H"""
    <Figures.measured
      id={@id}
      label={@title}
      name_label={@title}
      rows={@ranking.entries}
      row_id={& &1.security.id}
      row_attrs={&row_attrs/1}
      tag_label={@days_label}
    >
      <:name :let={entry}><bdi class="measured__name" title={entry.security.name}><%= entry.security.name %></bdi><SecurityNames.twin_id tag={entry.twin_id} /></:name>
      <:note :let={entry}><span :if={@catalogue? and entry.held} data-role="crash-held"><%= pgettext("crash", "in depot") %></span></:note>
      <:figure :let={entry} label={Format.head(@return_label, :percent)}>
        <span class={sign_class(entry.return)} data-role="crash-figure"><%= Format.signed_percent(entry.return) %></span>
      </:figure>
      <:figure :let={entry} :if={@reference} label={Format.head(gettext("vs. benchmark"), :points)} quiet under>
        <span data-role="crash-difference"><%= Format.plain_signed_decimal(entry.vs_benchmark_pp, 1) %></span>
      </:figure>
      <:bar :let={entry}><.track entry={entry} scale={@scale} reference={@reference} /></:bar>
      <:tag :let={entry}>
        <span data-role="crash-days"><%= if entry.not_yet do %><%= gettext("not yet") %><% else %><span class="measured__wide"><%= entry.days_back %></span><span class="measured__narrow"><%= ngettext(
          "back after %{count} day",
          "back after %{count} days",
          entry.days_back
        ) %></span><% end %></span>
      </:tag>
    </Figures.measured>
    """
  end

  # Which list it is, which the widget's menu chose.
  defp list_title("winners", "catalogue"), do: gettext("Winners in the whole catalogue")
  defp list_title("winners", _depot), do: gettext("Winners in depot")
  defp list_title("rebounders", "catalogue"), do: gettext("Rebounders in the whole catalogue")
  defp list_title("rebounders", _depot), do: gettext("Rebounders in depot")
  defp list_title(_losers, "catalogue"), do: gettext("Losers in the whole catalogue")
  defp list_title(_losers, _depot), do: gettext("Losers in depot")

  defp row_attrs(entry) do
    %{
      "data-rank" => entry.rank,
      "data-security-id" => entry.security.id,
      "data-return" => Decimal.to_string(entry.return)
    }
  end

  attr(:entry, :map, required: true)
  attr(:scale, :map, required: true)
  attr(:reference, :any, required: true, doc: "the benchmark's figure, or nil")

  # A row's bar from zero, on the list's one scale, with the dashed line.
  defp track(assigns) do
    ~H"""
    <div class="crash-track">
      <span class="crash-track__zero" style={"left:#{position(@scale, Decimal.new(0))}%"}></span>
      <span class={["crash-track__bar", Decimal.gt?(@entry.return, 0) && "is-up"]} style={bar_style(@scale, @entry.return)}></span>
      <span :if={@reference} class="crash-track__ref" style={"left:#{position(@scale, @reference)}%"}></span>
    </div>
    """
  end

  # The basis line, one sentence of at most 25 words in either language
  # (the open-prose rule): the crash benchmark by its role, its stored
  # name standing in the „vs.“ head and the windows' rule line, and why a
  # comparison can be missing behind the section's ⓘ (Sprint 30 closing
  # act, design critic, finding 5); its last part names the securities
  # the list reads, the API's universe (the UAT persona, finding 5).
  defp basis_text(ranking, list, scope) do
    figure =
      cond do
        list != "rebounders" ->
          gettext("Basis: EUR price return from the window's high to its low")

        ranking.provisional ->
          gettext("Basis: EUR rise from own low to the last close (%{date}), span open",
            date: Format.date(ranking.measured_to)
          )

        true ->
          gettext("Basis: EUR rise from own low to the recovery span's end")
      end

    reference =
      case {ranking.reference, ranking.benchmark} do
        {%{return: return}, %{}} when list == "rebounders" ->
          gettext("dashed: crash benchmark (%{return})", return: Format.signed_percentage(return))

        {%{return: return}, %{}} ->
          gettext("dashed: crash benchmark, same days (%{return})",
            return: Format.signed_percentage(return)
          )

        {nil, %{}} ->
          gettext("no comparison: crash benchmark unpriced")

        {nil, nil} ->
          gettext("no comparison: no crash benchmark chosen")
      end

    Enum.join([figure, reference, universe_text(scope)], " · ")
  end

  defp universe_text("catalogue"), do: gettext("only securities in the catalogue.")
  defp universe_text("held"), do: gettext("only securities held today.")
  defp universe_text("view:" <> _id), do: gettext("only securities the view holds today.")

  # The answered and the unanswered, counted per reason, never a zero.
  defp unanswered(assigns) do
    counts = assigns.ranking.unanswered
    missing = counts |> Map.values() |> Enum.sum()

    assigns =
      assign(assigns,
        shown: length(assigns.ranking.entries),
        total: assigns.ranking.answered + missing,
        missing: missing,
        parts:
          [
            {counts.no_close_at_start, &no_start_text/1},
            {counts.no_close_at_end, &no_end_text/1},
            {counts.no_fx_rate, &no_rate_text/1}
          ]
          |> Enum.reject(fn {count, _text} -> count == 0 end)
          |> Enum.map(fn {count, text} -> text.(count) end)
      )

    ~H"""
    <p class="crash-unanswered" data-role="crash-unanswered">
      <%= ngettext(
        "%{shown} of %{count} security with an answer shown",
        "%{shown} of %{count} securities with an answer shown",
        @total,
        shown: @shown
      ) %><%= if @missing > 0 do %> · <%= ngettext(
          "%{count} without an answer: %{reasons}",
          "%{count} without an answer: %{reasons}",
          @missing,
          reasons: Enum.join(@parts, ", ")
        ) %>
        <button type="button" class="link-button" phx-click="crash_toggle_unanswered" phx-target={@myself}>
          <%= if @show, do: gettext("hide"), else: gettext("show") %>
        </button>
      <% end %>
    </p>
    <ul :if={@show and Map.get(@ranking, :unanswered_entries, []) != []} class="crash-unanswered-list" data-role="crash-unanswered-list">
      <li :for={item <- @ranking.unanswered_entries}>
        <%= item.security.name %> · <%= reason_label(item.reason) %>
      </li>
    </ul>
    """
  end

  defp no_start_text(count),
    do:
      ngettext(
        "%{count} without a close at the window's start",
        "%{count} without a close at the window's start",
        count
      )

  defp no_end_text(count),
    do:
      ngettext(
        "%{count} without a close at its end",
        "%{count} without a close at its end",
        count
      )

  defp no_rate_text(count),
    do: ngettext("%{count} without an exchange rate", "%{count} without an exchange rate", count)

  defp reason_label("no_close_at_start"), do: gettext("no close at the window's start")
  defp reason_label("no_close_at_end"), do: gettext("no close at its end")
  defp reason_label(_no_fx_rate), do: gettext("no exchange rate")

  # The windows behind the disclosure: the rule and the crash benchmark
  # (board 02 ④), every window with its kind, the names without a window,
  # and the forms.
  defp windows(assigns) do
    listing = assigns.listing

    assigns =
      assign(assigns,
        crash_count: Enum.count(listing.detected, &(not dip?(&1))),
        dip_count: Enum.count(listing.detected, &dip?/1),
        manual_count: length(listing.manual),
        unmatched: listing.unmatched_names,
        open?: assigns.form != nil
      )

    ~H"""
    <details
      class="perf-table-disclosure crash-windows"
      id={@prefix <> "crash-windows"}
      phx-hook="DisclosureState"
      open={@open?}
    >
      <summary class="disclosure-summary">
        <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
        <%= summary_text(@crash_count, @dip_count, @manual_count, length(@unmatched)) %>
      </summary>
      <div class="crash-windows__body">
        <p class="crash-rule" data-role="crash-rule">
          <%= if @benchmark do %>
            <span data-figures="words">
              <%= gettext("Rule: high → low in the crash benchmark's close, a dip from 5%, a crash from 10% · crash benchmark") %>
              <b><%= @benchmark.name %></b> (<%= @benchmark.currency_code %>)
            </span>
            <button
              :if={not @embedded}
              type="button"
              class="link-button"
              data-role="crash-change-benchmark"
              phx-click="crash_choose_benchmark"
              phx-target={@myself}
            >
              <%= pgettext("crash", "Change") %>
            </button>
          <% else %>
            <span><%= gettext("No crash benchmark chosen.") %></span>
            <button
              :if={not @embedded}
              type="button"
              class="link-button"
              phx-click="crash_choose_benchmark"
              phx-target={@myself}
            >
              <%= gettext("Choose crash benchmark") %>
            </button>
          <% end %>
          <.link :if={@embedded} navigate="/risk" class="link-button" data-role="crash-windows-edit">
            <%= gettext("Edit windows →") %>
          </.link>
          <button
            :if={not @embedded}
            type="button"
            class="button-secondary crash-rule__add"
            data-role="crash-add-window"
            phx-click="crash_add_window"
            phx-target={@myself}
          >
            <AppShell.icon name={:plus} size={12} /><%= gettext("Add window") %>
          </button>
        </p>

        <.benchmark_form :if={not @embedded and @form == :benchmark} myself={@myself} benchmark={@benchmark} errors={@errors} />
        <.window_form
          :if={not @embedded and (match?({:name, _}, @form) or match?({:manual, _}, @form) or @form == :manual_new)}
          myself={@myself}
          form={@form}
          windows={@windows}
          errors={@errors}
          posted={@posted}
        />

        <div :if={@windows != []} class="data-table-wrapper" id={@prefix <> "crash-windows-table-wrapper"}>
          <%!-- `data-rows`: in a dashboard section under 440 px each window
               is a row (Sprint 41 N4; board ux-design-2026-12-13-sprint41/02
               A, rule 1): its name and its decline on one line, its high,
               low, recovery, gap and kind as pairs. The tab keeps its phone
               rows under 560 px. --%>
          <table class="data-table crash-windows-table" id={@prefix <> "crash-windows-table"} data-rows>
            <thead>
              <tr>
                <th><%= gettext("Name") %></th>
                <th><%= pgettext("crash", "High") %></th>
                <th><%= pgettext("crash", "Low") %></th>
                <th class="num"><%= gettext("Decline") %></th>
                <th><%= gettext("Recovered") %></th>
                <th class="num"><%= gettext("Gap, days") %></th>
                <th><%= gettext("Kind") %></th>
                <th :if={not @embedded}><span class="sr-only"><%= gettext("Actions") %></span></th>
              </tr>
            </thead>
            <tbody>
              <tr
                :for={window <- @windows}
                data-key={window.key}
                class={Map.get(window, :provisional, false) && "is-ongoing"}
              >
                <td class={is_nil(window.name) && "crash-unnamed"}><%= window.name || gettext("unnamed") %></td>
                <td data-label={pgettext("crash", "High")}><%= Format.date(window.start) %></td>
                <td data-label={pgettext("crash", "Low")} class="crash-badged">
                  <%= Format.date(window.trough) %>
                  <span :if={Map.get(window, :provisional, false)} class="badge badge-warning"><%= pgettext("crash", "provisional") %></span>
                </td>
                <%= if window.kind == "detected" do %>
                  <td class={["num", sign_class(window.decline)]} data-lead><%= Format.signed_percentage(window.decline) %></td>
                  <td data-label={gettext("Recovered")}>
                    <%= if window.provisional,
                      do: pgettext("crash", "ongoing"),
                      else: Format.date(window.recovered_on) %>
                  </td>
                  <td class="num" data-label={gettext("Gap, days")}><%= window.max_gap_days %></td>
                <% else %>
                  <td class="num muted" data-lead>—</td>
                  <td class="muted" data-none>—</td>
                  <td class="num muted" data-none>—</td>
                <% end %>
                <td data-label="" class="crash-badged"><.kind_badge kind={window.kind} /> <.dip_badge window={window} /></td>
                <td :if={not @embedded} class="crash-actions">
                  <.window_actions window={window} myself={@myself} />
                </td>
              </tr>
            </tbody>
          </table>
        </div>

        <%!-- #1366 (board 02 ⑤): under 560 px the windows table gives way
             to the phone lists' rows (UX-DR27): the name over its high and
             low, the kind, the longest gap and the actions under them, the
             decline over the recovery on the right. On the tab only: a
             dashboard's section draws its table as rows (Sprint 41 N4). --%>
        <ul
          :if={@windows != [] and not @embedded}
          id={@prefix <> "crash-windows-phone-rows"}
          class="phone-rows"
          aria-label={gettext("Crash windows")}
        >
          <li
            :for={window <- @windows}
            class={["phone-row", Map.get(window, :provisional, false) && "is-ongoing"]}
            data-key={window.key}
          >
            <span class="phone-row__body">
              <span class={["phone-row__name", is_nil(window.name) && "crash-unnamed"]}>
                <%= window.name || gettext("unnamed") %>
              </span>
              <span class="phone-row__ids">
                <%= pgettext("crash", "High") %> <%= Format.date(window.start) %> → <%= pgettext("crash line", "low") %>
                <%= Format.date(window.trough) %>
                <span :if={Map.get(window, :provisional, false)} class="badge badge-warning"><%= pgettext("crash", "provisional") %></span>
              </span>
              <span class="crash-window-row__actions">
                <.kind_badge kind={window.kind} />
                <.dip_badge window={window} />
                <span :if={window.kind == "detected"} class="muted">
                  <%= gettext("Gap, days") %>: <%= window.max_gap_days %>
                </span>
                <.window_actions :if={not @embedded} window={window} myself={@myself} />
              </span>
            </span>
            <span class="phone-row__figures">
              <%= if window.kind == "detected" do %>
                <span class={["phone-row__figure", sign_class(window.decline)]}>
                  <%= Format.signed_percentage(window.decline) %>
                </span>
                <span class="phone-row__figure2">
                  <%= if window.provisional,
                    do: pgettext("crash", "ongoing"),
                    else: gettext("recovered on %{date}", date: Format.date(window.recovered_on)) %>
                </span>
              <% else %>
                <span class="phone-row__figure muted">—</span>
              <% end %>
            </span>
          </li>
        </ul>

        <%!-- #1366 (board 02 ⑦): one table per reason a name has no window,
             each under its own sentence: the closes changed (the current
             crash benchmark's), or another crash benchmark is chosen (or
             none is); the actions may wrap in their cell, so each table
             keeps to its wrapper at 1200 px. --%>
        <div :if={@unmatched != []} class="crash-unmatched" id={@prefix <> "crash-unmatched"}>
          <h3><%= ngettext(
            "Name without a window (%{count})",
            "Names without a window (%{count})",
            length(@unmatched)
          ) %></h3>
          <div
            :for={{reason, names} <- unmatched_groups(@unmatched)}
            class="crash-unmatched__group"
            data-role={"crash-unmatched-" <> reason}
          >
            <p class="hint"><%= unmatched_reason(reason, length(names), @benchmark) %></p>
            <div class="data-table-wrapper">
              <table class="data-table crash-windows-table">
                <thead>
                  <tr>
                    <th><%= gettext("Name") %></th>
                    <th><%= gettext("Given for") %></th>
                    <th><%= pgettext("crash", "High") %></th>
                    <th :if={not @embedded}><span class="sr-only"><%= gettext("Actions") %></span></th>
                  </tr>
                </thead>
                <tbody>
                  <tr :for={name <- names} data-key={name.key}>
                    <td><%= name.name %></td>
                    <td><%= name.benchmark_name || gettext("a removed security") %></td>
                    <td><%= Format.date(name.start) %></td>
                    <td :if={not @embedded} class="crash-actions">
                      <button
                        type="button"
                        class="link-button"
                        data-role="crash-from-name-open"
                        phx-click="crash_from_name_open"
                        phx-value-key={name.key}
                        phx-target={@myself}
                      >
                        <%= gettext("Make a manual window …") %>
                      </button>
                      <button
                        type="button"
                        class="link-button"
                        data-role="crash-unname"
                        phx-click="crash_unname"
                        phx-value-key={name.key}
                        phx-target={@myself}
                        data-confirm={gettext("Delete the name „%{name}“?", name: name.name)}
                      >
                        <%= gettext("Delete") %>
                      </button>
                    </td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>
          <.from_name_form
            :if={not @embedded and match?({:from_name, _}, @form)}
            myself={@myself}
            name={Enum.find(@unmatched, &({:from_name, &1.key} == @form))}
            errors={@errors}
            posted={@posted}
          />
        </div>
      </div>
    </details>
    """
  end

  # A window's actions, in its table row and in its phone row: name or
  # rename and delete the name of a detected window, edit or delete a
  # manual one.
  defp window_actions(assigns) do
    ~H"""
      <%= if @window.kind == "detected" do %>
        <button
          type="button"
          class="link-button"
          data-role="crash-name-open"
          phx-click="crash_name_open"
          phx-value-key={@window.key}
          phx-target={@myself}
        >
          <%= if @window.name, do: gettext("Rename"), else: pgettext("crash action", "Name") %>
        </button>
        <button
          :if={@window.name}
          type="button"
          class="link-button"
          data-role="crash-unname"
          phx-click="crash_unname"
          phx-value-key={@window.key}
          phx-target={@myself}
          data-confirm={gettext("Delete the name „%{name}“?", name: @window.name)}
        >
          <%= gettext("Delete name") %>
        </button>
      <% else %>
        <button
          type="button"
          class="link-button"
          data-role="crash-manual-edit"
          phx-click="crash_manual_edit"
          phx-value-key={@window.key}
          phx-target={@myself}
        >
          <%= gettext("Edit") %>
        </button>
        <button
          type="button"
          class="link-button"
          data-role="crash-manual-delete"
          phx-click="crash_manual_delete"
          phx-value-key={@window.key}
          phx-target={@myself}
          data-confirm={gettext("Delete the manual window „%{name}“?", name: @window.name)}
        >
          <%= gettext("Delete") %>
        </button>
      <% end %>
    """
  end

  # The names without a window by the reason each has none (#1366, board
  # 02 ⑦): the current crash benchmark's names, whose window the closes no
  # longer start, then the names given for another benchmark.
  defp unmatched_groups(unmatched) do
    {closes, hidden} = Enum.split_with(unmatched, & &1.for_current_benchmark)
    Enum.reject([{"closes", closes}, {"hidden", hidden}], &(elem(&1, 1) == []))
  end

  defp unmatched_reason("closes", count, _benchmark),
    do:
      ngettext(
        "%{count} name: the closes have changed, no detected window starts on this day any more. A name is never attached to another window by a guess.",
        "%{count} names: the closes have changed, no detected window starts on these days any more. A name is never attached to another window by a guess.",
        count
      )

  defp unmatched_reason("hidden", count, nil),
    do:
      ngettext(
        "%{count} name: hidden because no crash benchmark is chosen; it returns once its benchmark is the crash benchmark again.",
        "%{count} names: hidden because no crash benchmark is chosen; they return once their benchmark is the crash benchmark again.",
        count
      )

  defp unmatched_reason("hidden", count, _benchmark),
    do:
      ngettext(
        "%{count} name: hidden because another crash benchmark is chosen; it returns once its benchmark is the crash benchmark again.",
        "%{count} names: hidden because another crash benchmark is chosen; they return once their benchmark is the crash benchmark again.",
        count
      )

  defp summary_text(crashes, dips, manual, unmatched) do
    parts =
      [
        crashes > 0 && ngettext("%{count} detected", "%{count} detected", crashes),
        dips > 0 && ngettext("%{count} dip", "%{count} dips", dips),
        manual > 0 && ngettext("%{count} manual", "%{count} manual", manual),
        unmatched > 0 &&
          ngettext("%{count} name without a window", "%{count} names without a window", unmatched)
      ]
      |> Enum.filter(& &1)

    Enum.join([gettext("Crash windows") | parts], " · ")
  end

  # Where a form's focus goes back to (the layout's `InlineForm`): the
  # button of its row, in the table or in the phone row; and once the row is
  # gone, the disclosure's own line.
  defp row_button(role, key), do: "[data-role='#{role}'][phx-value-key='#{key}']"
  defp focus_fallback, do: "#crash-windows > summary"

  # Board 02 ④ (Q2): the crash benchmark chosen in place, from the
  # pickers' groups („Benchmarks“, „Im Bestand“, and „Weitere“ for a chosen
  # one neither offers), written through the API's own path, journaled.
  defp benchmark_form(assigns) do
    chosen = if assigns.benchmark, do: [assigns.benchmark], else: []
    assigns = assign(assigns, groups: BenchmarkChoices.groups(chosen))

    ~H"""
    <form
      id="crash-benchmark-form"
      class="crash-benchmark-form"
      phx-submit="crash_save_benchmark"
      phx-target={@myself}
      phx-hook="InlineForm"
      data-focus-fallback={focus_fallback()}
    >
      <label for="crash-benchmark"><%= gettext("Crash benchmark") %></label>
      <select id="crash-benchmark" name="crash_benchmark">
        <option :if={is_nil(@benchmark)} value="" disabled selected><%= gettext("— choose —") %></option>
        <optgroup :for={group <- @groups} label={group.label} data-group={group.key}>
          <option
            :for={security <- group.securities}
            value={security.id}
            selected={@benchmark && @benchmark.id == security.id}
          >
            <%= BenchmarkChoices.label(group, security) %>
          </option>
        </optgroup>
      </select>
      <div class="crash-benchmark-form__actions">
        <button type="submit" class="button-primary"><%= gettext("Save") %></button>
        <button type="button" class="button-ghost" phx-click="crash_cancel" phx-target={@myself}>
          <%= gettext("Cancel") %>
        </button>
      </div>
      <ul :if={@errors != []} class="crash-form__errors" role="alert">
        <li :for={error <- @errors}><%= error %></li>
      </ul>
      <p class="hint">
        <%= gettext("Applies to this page and every agent: all read the same windows. The change is in the audit journal.") %>
      </p>
      <p :if={@benchmark} class="hint">
        <%= gettext("Names stay with the former benchmark and return when it is chosen again.") %>
      </p>
    </form>
    """
  end

  # Naming a detected window, or drawing or editing a manual one (§3, §4).
  # It opens away from the window's row, so it says which window it is for by
  # its dates (#1729); a window gone meanwhile has none.
  defp window_form(assigns) do
    {window, opened_by} =
      case assigns.form do
        {kind, key} ->
          role = if kind == :name, do: "crash-name-open", else: "crash-manual-edit"
          {Enum.find(assigns.windows, &(&1.key == key)), row_button(role, key)}

        :manual_new ->
          {nil, "[data-role='crash-add-window']"}
      end

    name_only? = match?({:name, _}, assigns.form)

    assigns =
      assign(assigns,
        name_only?: name_only?,
        opened_by: opened_by,
        name_label:
          if(name_only? and window,
            do: gettext("Name for the decline from %{date}", date: Format.date(window.start)),
            else: gettext("Name")
          ),
        title:
          if(window && not name_only?,
            do:
              gettext("Window from %{start} to %{trough}",
                start: Format.date(window.start),
                trough: Format.date(window.trough)
              )
          ),
        value: fn field, stored -> Map.get(assigns.posted, field, stored) end,
        window: window
      )

    ~H"""
    <form
      id="crash-window-edit-form"
      class="crash-edit-form"
      phx-submit="crash_window_save"
      phx-target={@myself}
      phx-hook="InlineForm"
      data-focus-return={@opened_by}
      data-focus-fallback={focus_fallback()}
      aria-labelledby={@title && "crash-window-edit-title"}
    >
      <p :if={@title} id="crash-window-edit-title" class="crash-edit-form__title"><%= @title %></p>
      <label>
        <%= @name_label %>
        <input type="text" name="window[name]" value={@value.("name", @window && @window.name)} required />
      </label>
      <%= unless @name_only? do %>
        <label>
          <%= pgettext("crash", "High") %>
          <input
            type="text"
            name="window[start]"
            placeholder="YYYY-MM-DD"
            pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
            maxlength="10"
            value={@value.("start", @window && Date.to_iso8601(@window.start))}
            required
          />
        </label>
        <label>
          <%= pgettext("crash", "Low") %>
          <input
            type="text"
            name="window[trough]"
            placeholder="YYYY-MM-DD"
            pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
            maxlength="10"
            value={@value.("trough", @window && Date.to_iso8601(@window.trough))}
            required
          />
        </label>
      <% end %>
      <div class="crash-edit-form__actions">
        <button type="submit" class="button-primary"><%= gettext("Save") %></button>
        <button type="button" class="button-ghost" phx-click="crash_cancel" phx-target={@myself}>
          <%= gettext("Cancel") %>
        </button>
      </div>
      <ul :if={@errors != []} class="crash-form__errors" role="alert">
        <li :for={error <- @errors}><%= error %></li>
      </ul>
      <p :if={not @name_only?} class="hint">
        <%= gettext("A manual window's dates are chosen by hand, and it reads „manual“ wherever it is read.") %>
      </p>
    </form>
    """
  end

  # F1: a name keeps only its high; the low is asked for, never guessed.
  defp from_name_form(%{name: nil} = assigns), do: ~H""

  defp from_name_form(assigns) do
    assigns =
      assign(assigns, value: fn field, stored -> Map.get(assigns.posted, field, stored) end)

    ~H"""
    <form
      id="crash-from-name-form"
      class="crash-edit-form"
      phx-submit="crash_from_name_save"
      phx-target={@myself}
      phx-hook="InlineForm"
      data-focus-return={row_button("crash-from-name-open", @name.key)}
      data-focus-fallback={focus_fallback()}
    >
      <label>
        <%= gettext("Name") %>
        <input type="text" name="window[name]" value={@value.("name", @name.name)} required />
      </label>
      <label>
        <%= pgettext("crash", "High") %>
        <input type="text" value={Date.to_iso8601(@name.start)} readonly />
      </label>
      <label>
        <%= pgettext("crash", "Low") %>
        <input
          type="text"
          name="window[trough]"
          placeholder="YYYY-MM-DD"
          pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
          maxlength="10"
          value={@value.("trough", nil)}
          aria-invalid={if @errors != [], do: "true"}
          required
        />
      </label>
      <div class="crash-edit-form__actions">
        <button type="submit" class="button-primary"><%= gettext("Create") %></button>
        <button type="button" class="button-ghost" phx-click="crash_cancel" phx-target={@myself}>
          <%= gettext("Cancel") %>
        </button>
      </div>
      <ul :if={@errors != []} class="crash-form__errors" role="alert">
        <li :for={error <- @errors}><%= error %></li>
      </ul>
      <p class="hint">
        <%= gettext("A name keeps only the day of its high: the low is entered here. The window is then „manual“, and the name without a window goes.") %>
      </p>
    </form>
    """
  end

  # -- the bars' scale --------------------------------------------------------

  # The axis in whole percent, rounded outward to a step that gives at most
  # four intervals, zero always inside. Display arithmetic only.
  defp scale(values) do
    percents = Enum.map(values, &Decimal.mult(&1, @hundred))
    lo = Enum.reduce(percents, Decimal.new(0), &Decimal.min/2)
    hi = Enum.reduce(percents, Decimal.new(0), &Decimal.max/2)
    span = Decimal.sub(hi, lo)

    step =
      Enum.find(@steps, List.last(@steps), fn step ->
        Decimal.compare(Decimal.mult(step, 4), span) != :lt
      end)

    lo_tick = round_to(lo, step, :floor)
    hi_tick = round_to(hi, step, :ceiling)

    hi_tick = if Decimal.eq?(lo_tick, hi_tick), do: Decimal.add(hi_tick, step), else: hi_tick
    %{lo: lo_tick, hi: hi_tick, step: step}
  end

  defp round_to(value, step, mode) do
    value |> Decimal.div(step) |> Decimal.round(0, mode) |> Decimal.mult(step)
  end

  # A fraction's place on the track, in percent of its width.
  defp position(%{lo: lo, hi: hi}, fraction) do
    fraction
    |> Decimal.mult(@hundred)
    |> Decimal.sub(lo)
    |> Decimal.div(Decimal.sub(hi, lo))
    |> Decimal.mult(@hundred)
    |> Decimal.round(2)
    |> Decimal.to_string(:normal)
  end

  defp bar_style(scale, value) do
    zero = Decimal.new(0)
    from = position(scale, Decimal.min(value, zero))
    to = position(scale, Decimal.max(value, zero))
    width = Decimal.sub(Decimal.new(to), Decimal.new(from)) |> Decimal.to_string(:normal)
    "left:#{from}%;width:#{width}%"
  end

  # The ticks as fractions, one per step from the low end to the high one.
  defp ticks(%{lo: lo, hi: hi, step: step}) do
    count = hi |> Decimal.sub(lo) |> Decimal.div(step) |> Decimal.to_integer()

    for index <- 0..count do
      lo |> Decimal.add(Decimal.mult(step, index)) |> Decimal.div(@hundred)
    end
  end

  defp tick_label(tick),
    do: Format.in_percent(Format.plain_signed_decimal(Decimal.mult(tick, @hundred), 0))

  defp sign_class(value) do
    case Format.displayed_percent_sign(value) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end
end
