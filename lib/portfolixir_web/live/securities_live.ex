defmodule PortfolixirWeb.SecuritiesLive do
  use PortfolixirWeb, :live_view

  require Logger
  require PortfolixirWeb.CappedAsync

  alias Plug.Conn.Query
  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.Feeds
  alias Portfolixir.Catalog.LogoDiscovery
  alias Portfolixir.Catalog.LogoStore
  alias Portfolixir.Catalog.QuoteAdjustment
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.QuoteSync
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Catalog.SecurityCycles
  alias Portfolixir.Catalog.SecurityFields
  alias Portfolixir.Catalog.SecurityFields.Field
  alias Portfolixir.Catalog.SecurityMetrics
  alias Portfolixir.Catalog.SecurityWithMetrics
  alias Portfolixir.Chains
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Input.Text
  alias Portfolixir.Knowledge
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Knowledge.SecurityEvent
  alias Portfolixir.Knowledge.SecurityNote
  alias Portfolixir.Knowledge.ThesisState
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Lifecycle.Delete
  alias Portfolixir.News
  alias Portfolixir.News.Reads
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Bonds
  alias Portfolixir.Portfolios.Income
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Predictions
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.ChangedSince
  alias PortfolixirWeb.ClassificationName
  alias PortfolixirWeb.ColumnPicker
  alias PortfolixirWeb.Components.CycleChart
  alias PortfolixirWeb.Components.SecurityChart
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.Widgets.DataNotes
  alias PortfolixirWeb.EventTypeLabel
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LinkDomain
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.PolicyRuleReferences
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.Securities.BondStrip
  alias PortfolixirWeb.Securities.FilterPopover
  alias PortfolixirWeb.Securities.LogoOverrideDialog
  alias PortfolixirWeb.Securities.ManualQuotes
  alias PortfolixirWeb.Securities.MergeDialog
  alias PortfolixirWeb.Securities.PredictionsTab
  alias PortfolixirWeb.Securities.QuoteReleaseDialog
  alias PortfolixirWeb.Securities.RowContextMenu
  alias PortfolixirWeb.Securities.SecurityFormDialog
  alias PortfolixirWeb.Securities.SplitWizardDialog
  alias PortfolixirWeb.Securities.StoriesTab
  alias PortfolixirWeb.SecurityEventLabel
  alias PortfolixirWeb.SecurityNames
  alias PortfolixirWeb.StoredText
  alias PortfolixirWeb.TransactionManagementLive
  alias PortfolixirWeb.Transactions.BookingDeleteDialog

  @ranges ~w(1M 3M 6M YTD 1Y 3Y 5Y MAX)
  @default_range "1Y"
  # S29 H8 (ADR-0060 §11): the range „Zyklus“, offered only while cycles are
  # on; its dates come from the cycles read (`CycleChart.cycle_range/1`).
  @cycle_range "CYCLE"
  # The moving averages the chart offers, each a toggle pill.
  @ma_windows [30, 50, 200]

  @tabs ~w(overview chart transactions trades quotes holdings classifications research news predictions events)
  @default_tab "overview"
  @holding_statuses ~w(all held not_held)
  @default_holding_status "all"

  # The deepest classification level a column key may name; the key is then
  # checked against the tree's real depth. Only a bound, never a limit a tree
  # meets (E25 S4, F17).
  @max_tree_level 1_000

  # The fields the research form renders (`research_tab_panel/1`), and the
  # only ones its submit is read for (E25 S6, F15, decision T-5).
  # S29 N4: headline, event type and tone, rendered on evidence and
  # event_result only (board ux-design-2026-11-12-sprint29/03, A).
  @research_form_keys ~w(kind source_quality as_of supersedes_id body source_url
                         valid_until conviction invalidation_condition time_stop
                         headline event_type tone)

  # S28 N8: the fields the story's note form offers to change (ADR-0056 §8);
  # its body is the operator's, its date and source the story's.
  @promotion_fields ~w(kind headline event_type tone)

  # Data-quality shortcut filters (#561): conditions that are not expressible
  # as a plain column filter — stale/missing quotes are metric-derived and the
  # logo lives in JSONB attributes. URL-addressable via `?dq=` so the Overview
  # data-quality line can deep-link to the offending set (#651, UX-DR2).
  # The predicates themselves live in `Catalog.DataQuality` since #705, so this
  # list, the dashboard's counts and the API/MCP predicate are one rule.
  @dq_filters DataQuality.ids()

  # URL filter operator whitelist (#651): query params never mint atoms.
  @filter_ops %{
    "eq" => :eq,
    "neq" => :neq,
    "contains" => :contains,
    "starts_with" => :starts_with,
    "gt" => :gt,
    "lt" => :lt,
    "is_true" => :is_true,
    "is_false" => :is_false,
    "is_nil" => :is_nil
  }

  @impl true
  def mount(_params, _session, socket) do
    # Background logo discovery stores logos asynchronously; subscribe so a
    # freshly resolved logo replaces the initials/flag placeholder live.
    if connected?(socket), do: LogoStore.subscribe()

    {:ok,
     socket
     |> assign(:query, "")
     |> assign(:holding_status, @default_holding_status)
     |> assign(:filters, [])
     |> assign(:dq, nil)
     |> assign(:logo_retry_queued?, false)
     |> assign(:sort, {:name, :asc})
     |> assign(:visible_columns, SecurityFields.visible_default())
     |> assign(:classification_columns, Classifications.column_specs())
     |> assign(:open_popover, nil)
     |> assign(:filter_sheet_open?, false)
     |> assign(:dialog_open?, false)
     |> assign(:split_dialog_open?, false)
     |> assign(:deleting_split, nil)
     |> assign(:action_result, nil)
     |> assign(:sync_running?, false)
     |> assign(:watched_tasks, %{})
     |> assign(:selected_security, nil)
     |> assign(:detail_tab, @default_tab)
     |> assign(:detail_fullscreen?, false)
     |> assign(:detail_range, @default_range)
     |> assign(:detail_custom_range, nil)
     |> assign(:detail_range_error, nil)
     |> assign(:detail_percent_mode?, false)
     |> assign(:detail_log_scale?, false)
     |> assign(:detail_show_transactions?, true)
     # S28 N9: the note pins, on by default (board 01, marker A).
     |> assign(:detail_show_notes?, true)
     # #824 (design pick D1-A): SMA-50 and SMA-200 are the chart's second and
     # third series, because a moving average's meaning is its distance to the
     # price (a number, in the grid) and its crossing with the other average
     # (a picture, here). Both toggles stay, so a reader can turn them off.
     |> assign(:detail_ma, %{30 => false, 50 => true, 200 => true})
     |> assign(:detail_cost_basis?, false)
     # --- S29 H7 begin ---
     # The halving cycles (ADR-0060 §11): the read of the selected security
     # when it is bound to a chain, the toggle (off), the mode and the three
     # line switches („Top ↔ Tief“ on, ADR-0060 §6).
     |> assign(:detail_cycles, nil)
     |> assign(:detail_chain_hosts, nil)
     |> assign(:detail_cycles_on?, false)
     |> assign(:detail_cycles_mode, "timeline")
     |> assign(:detail_cycle_lines, CycleChart.default_lines())
     # --- S29 H7 end ---
     # S29 H8: the axis' own ends on the range „Zyklus“, nil on every other.
     |> assign(:detail_axis, nil)
     |> assign(:cycle_range, @cycle_range)
     |> assign(:detail_chain_read, nil)
     |> assign(:detail_quotes, [])
     # S40 S2: the averages' series, cut to the closes the chart draws.
     |> assign(:detail_ma_series, %{})
     # T-9 (Sprint 17 V2, G3-A): the selected security's manual quotes over
     # its whole history, whether the sync can refill a released day, the
     # release dialog, and its result in the Quotes tab.
     |> assign(:detail_manual, nil)
     |> assign(:detail_sync_adapter?, false)
     |> assign(:quote_release_open?, false)
     |> assign(:quotes_release_result, nil)
     |> assign(:detail_series_basis, :empty)
     |> assign(:detail_split_events, [])
     |> assign(:detail_transactions, [])
     |> assign(:detail_transaction_rows, [])
     |> assign(:detail_cost_series, [])
     |> assign(:detail_trades, %{open_lots: [], closed_trades: [], orphan_sells: []})
     |> assign(:detail_holdings, [])
     |> assign(:detail_holdings_total, nil)
     |> assign(:buckets, [])
     |> assign(:detail_latest, nil)
     |> assign(:detail_metrics, SecurityWithMetrics.empty_metrics())
     |> assign(:detail_metric_block, nil)
     |> assign(:detail_events, [])
     |> assign(:detail_predictions, [])
     |> assign(:detail_classifications, [])
     |> assign(:detail_new_category_for, nil)
     |> assign(:detail_notes, [])
     |> assign(:detail_thesis_state, ThesisState.none())
     |> assign(:detail_bond, nil)
     |> assign(:detail_implausible, nil)
     |> assign(:dq_two_scales, [])
     |> assign(:detail_note_editing?, false)
     |> assign(:research_form_kind, "evidence")
     |> assign(:research_form_errors, [])
     |> assign(:research_form_invalid, [])
     |> assign(:research_form_values, %{})
     # S28 N8: the tab „Nachrichten“ and its note form, closed.
     |> assign(:detail_stories, %{rows: [], truncated: false})
     |> assign(:detail_story_block, nil)
     |> assign(:story_promotion, nil)
     |> assign(:row_menu_id, nil)
     |> assign(:editing_security, nil)
     |> assign(:delete_blocked, nil)
     |> assign(:delete_blocked_rules, [])
     |> assign(:delete_blocked_merge?, false)
     |> assign(:delete_blocked_counts, nil)
     # ADR-0050 §9 (board 03): the security whose merge dialog is open.
     |> assign(:merge_source_id, nil)
     # A merge's result survives the one patch that opens its survivor.
     |> assign(:keep_result_once, false)
     |> assign(:detail_lineage, %{former_isins: [], merged_from: []})
     # ADR-0050 §12 (board 03): the note a link to a merged-away security
     # leaves on its survivor's detail, until the next navigation.
     |> assign(:merged_notice, nil)
     |> assign(:logo_dialog_security, nil)
     # H38 (board 01 of ux-design-2026-10-27): a manual logo is a file the
     # browser uploads, never an address the server fetches. The accept list
     # is written out for the intake gate (NFR-9 B6) and equals
     # LogoStore.upload_accept/0, so the browser and the store refuse the
     # same files (pinned in securities_logo_upload_test.exs).
     |> assign(:logo_upload_error, nil)
     |> allow_upload(:logo,
       accept: ~w(.jpeg .jpg .png .webp),
       max_entries: 1,
       max_file_size: LogoStore.upload_max_bytes()
     )
     |> assign_securities([])}
  end

  # The URL is the single source of truth for the list-filter state (#651):
  # `q`, `holding`, `filter[]` and `dq` are parsed here, so any link can open
  # the securities list pre-filtered. UI events patch the URL instead of
  # mutating assigns directly.
  @impl true
  def handle_params(params, uri, socket) do
    tab = safe_tab(params["tab"])

    socket =
      socket
      # The Trades tab's "After the sale" reads its chooser from the address
      # (Sprint 26 V3, `PortfolixirWeb.SaleHindsightSection`).
      |> assign(:page_uri, uri)
      |> assign(:query, safe_query(params["q"]))
      |> assign(
        :holding_status,
        safe_holding_status(params["holding"] || @default_holding_status)
      )
      |> assign(:filters, parse_url_filters(params["filter"]))
      |> assign(:dq, safe_dq(params["dq"]))
      |> assign(:cur, safe_currency_list(params["cur"]))
      |> assign(:class, safe_class_list(params["class"]))
      |> assign(:since, ChangedSince.parse(params))
      |> clear_action_result_on_navigation()
      |> assign(quote_release_open?: false, quotes_release_result: nil)
      |> reset_logo_retry()
      |> load_securities()

    # The selection is read through the shared id rule (E25 S4, F16): an id
    # no security can carry selects nothing, as an unknown one does.
    case LiveParam.id(params["id"]) do
      nil ->
        {:noreply,
         socket |> assign(:merged_notice, nil) |> clear_selection() |> assign(:detail_tab, tab)}

      id ->
        case Catalog.get_security(id) do
          %Security{} = security ->
            {:noreply,
             socket
             |> assign(:merged_notice, merged_notice(params, id))
             |> assign(:detail_tab, tab)
             |> open_cycles(params)
             |> select_security(security)}

          nil ->
            follow_merge(socket, id, params, tab)
        end
    end
  end

  # --- S29 H8 begin ---
  # ADR-0060 §11 (board 01's shortcut): `cycles=1` opens the chart with
  # cycles on, and arriving so — from the dashboard's card, a link or a
  # reload — on the range „Zyklus“. While cycles are already on the address
  # changes nothing, so a patch keeps the range the operator chose; without
  # the view `load_detail_data/1` turns both back.
  defp open_cycles(%{assigns: %{detail_cycles_on?: false}} = socket, %{"cycles" => "1"}) do
    socket
    |> assign(:detail_cycles_on?, true)
    |> assign(:detail_range, @cycle_range)
    |> cycle_log_scale(@cycle_range)
    |> assign(:detail_custom_range, nil)
    |> assign(:detail_range_error, nil)
  end

  defp open_cycles(socket, _params), do: socket

  # Board 07 ⑤ and ⑨ item 2 (the closing act's design lens): „Zyklus“ is
  # drawn on the logarithmic scale, as the low band is a tenth of the top's
  # price; choosing it turns the scale on, and the toggle turns it off.
  defp cycle_log_scale(socket, @cycle_range), do: assign(socket, :detail_log_scale?, true)
  defp cycle_log_scale(socket, _range), do: socket

  defp cycles_shown?(assigns),
    do: assigns.detail_cycles_on? and CycleChart.view?(assigns.detail_cycles)

  defp valid_range?(@cycle_range, assigns), do: cycles_shown?(assigns)
  defp valid_range?(range, _assigns), do: range in @ranges

  # --- S29 H8 end ---

  # ADR-0050 §12: a link naming a security a merge took away patches to the
  # survivor — followed through every later merge to the live end — carrying
  # the id it came from, so the survivor's detail says so once (board 03).
  # An id no merge names selects nothing.
  defp follow_merge(socket, id, params, tab) do
    case Lifecycle.merged_into(:security, id) do
      survivor when is_integer(survivor) ->
        query =
          params
          |> Map.drop(["id"])
          |> Map.put("merged_from", Integer.to_string(id))
          # Every other parameter rides along as `LiveParam.carried/1` reads
          # it, the list page's own `cur[]` chips included (H16).
          |> LiveParam.carried()
          |> URI.encode_query()

        {:noreply, push_patch(socket, to: "/securities/#{survivor}?" <> query, replace: true)}

      nil ->
        {:noreply,
         socket |> assign(:merged_notice, nil) |> clear_selection() |> assign(:detail_tab, tab)}
    end
  end

  # The note says only what the records say: `merged_from` names a security a
  # merge took away into the one shown, or nothing is noted.
  defp merged_notice(%{"merged_from" => raw}, id) do
    with {:ok, from} <- LiveParam.fetch_id(raw),
         ^id <- Lifecycle.merged_into(:security, from),
         %Lifecycle.MergeRecord{} = record <- Lifecycle.merge_of(:security, from) do
      %{merged_on: Portfolixir.Clock.local_date(record.inserted_at)}
    else
      _no_merge -> nil
    end
  end

  defp merged_notice(_params, _id), do: nil

  defp safe_tab(tab) when is_binary(tab) and tab in @tabs, do: tab
  defp safe_tab(_), do: @default_tab

  # #717 chip families: whitelisted so query params never mint atoms and
  # junk degrades to "no chip". Currencies are matched against the catalog's
  # own set at load time; here only the shape is enforced.
  defp safe_currency_list(nil), do: []

  defp safe_currency_list(values) do
    values
    |> List.wrap()
    |> Enum.filter(&(is_binary(&1) and Regex.match?(~r/^[A-Z]{3}$/, &1)))
    |> Enum.uniq()
  end

  defp safe_class_list(nil), do: []

  defp safe_class_list(values) do
    codes = AssetClasses.codes()

    values
    |> List.wrap()
    |> Enum.filter(&(is_binary(&1) and &1 in codes))
    |> Enum.uniq()
  end

  defp safe_dq(dq) when dq in @dq_filters, do: dq
  defp safe_dq(_), do: nil

  # The inline bulk-retry result persists until the filter context changes
  # (a navigation away from the missing-logo list), never on a timer.
  defp reset_logo_retry(%{assigns: %{dq: "missing_logo"}} = socket), do: socket
  defp reset_logo_retry(socket), do: assign(socket, :logo_retry_queued?, false)

  # An inline action result persists until the next action, an explicit
  # dismiss, or a navigation (#566) — this is the navigation case. A busy
  # state survives the patch: the action is still running and its result
  # message will replace it.
  defp clear_action_result_on_navigation(%{assigns: %{keep_result_once: true}} = socket),
    do: assign(socket, :keep_result_once, false)

  defp clear_action_result_on_navigation(socket) do
    case socket.assigns[:action_result] do
      {:busy, _message} -> socket
      nil -> socket
      _result -> assign(socket, :action_result, nil)
    end
  end

  # -- URL filter state (#651) ----------------------------------------------

  # `filter[]=key:op[:value]` — key and operator are validated against the
  # SecurityFields registry; anything unknown is dropped silently, matching
  # the context's own tolerant filter handling.
  defp parse_url_filters(nil), do: []
  defp parse_url_filters(param) when is_binary(param), do: parse_url_filter(param)

  defp parse_url_filters(params) when is_list(params),
    do: Enum.flat_map(params, &parse_url_filters/1)

  defp parse_url_filters(_), do: []

  defp parse_url_filter(param) when is_binary(param) do
    case String.split(param, ":", parts: 3) do
      [key_str, op_str] -> build_url_filter(key_str, op_str, nil)
      [key_str, op_str, value] -> build_url_filter(key_str, op_str, value)
      _ -> []
    end
  end

  defp build_url_filter(key_str, op_str, value) do
    with key when not is_nil(key) <- safe_column_atom(key_str),
         op when not is_nil(op) <- Map.get(@filter_ops, op_str) do
      value = if op in [:is_true, :is_false, :is_nil], do: op == :is_true, else: value

      if not is_nil(value) and SecurityFields.valid_filter?(key, op, value) do
        [%{key: key, op: op, value: value}]
      else
        []
      end
    else
      _ -> []
    end
  end

  defp filter_param(%{key: key, op: op}) when op in [:is_true, :is_false, :is_nil],
    do: "#{key}:#{op}"

  defp filter_param(%{key: key, op: op, value: value}), do: "#{key}:#{op}:#{value}"

  defp list_state(assigns) do
    %{
      query: assigns.query,
      holding_status: assigns.holding_status,
      filters: assigns.filters,
      dq: assigns.dq,
      cur: assigns.cur,
      class: assigns.class,
      since: assigns.since && assigns.since.raw
    }
  end

  # Builds a /securities path carrying the current (or overridden) filter
  # state, so filters survive selection, tab switches and patches (#651).
  #
  # Options:
  #   * `:id` — security id for the detail route; defaults to the current
  #     selection; pass `nil` explicitly to target the list.
  #   * `:tab` — detail tab; `:current` keeps the active one.
  #   * `:override` — map merged over the current list-filter state.
  defp securities_path(assigns, opts) do
    id = path_id(assigns, opts)
    base = if id, do: "/securities/#{id}", else: "/securities"
    state = Map.merge(list_state(assigns), Keyword.get(opts, :override, %{}))

    params =
      %{}
      |> maybe_put_param("tab", path_tab(assigns, opts, id))
      # S29 H8: „Zyklen“ rides along while it is on and a security is open.
      |> maybe_put_param("cycles", id && assigns[:detail_cycles_on?] && "1")
      |> put_list_params(state)

    if params == %{} do
      base
    else
      base <> "?" <> Query.encode(params)
    end
  end

  defp path_id(assigns, opts) do
    case Keyword.fetch(opts, :id) do
      {:ok, value} -> value
      :error -> assigns.selected_security && assigns.selected_security.id
    end
  end

  defp path_tab(assigns, opts, id) do
    case Keyword.get(opts, :tab) do
      :current -> id && assigns.detail_tab != @default_tab && assigns.detail_tab
      tab -> tab
    end
  end

  # The list-filter state's non-default values, as query parameters.
  defp put_list_params(params, state) do
    params
    |> maybe_put_param("q", String.trim(state.query) != "" && state.query)
    |> maybe_put_param(
      "holding",
      state.holding_status != @default_holding_status && state.holding_status
    )
    |> maybe_put_param("dq", state.dq)
    |> maybe_put_param("cur", state.cur != [] && state.cur)
    |> maybe_put_param("class", state.class != [] && state.class)
    |> maybe_put_param("since", state.since)
    |> maybe_put_param(
      "filter",
      state.filters != [] && Enum.map(state.filters, &filter_param/1)
    )
  end

  defp maybe_put_param(params, _key, value) when value in [nil, false], do: params
  defp maybe_put_param(params, key, value), do: Map.put(params, key, value)

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path="/securities"
      page_title={gettext("Securities")}
      page_subtitle={gettext("Search, filter and curate the investable universe.")}
      main_class="app-main--workspace"
    >
      <section class="workspace-panel" id="securities-panel">
        <div class="toolbar" role="toolbar" aria-label={gettext("Securities toolbar")}>
          <form class="search-field" phx-change="search" phx-submit="search" id="securities-search-form">
            <AppShell.icon name={:search} />
            <input
              id="securities-search"
              type="search"
              name="query"
              value={@query}
              phx-debounce="200"
              placeholder={gettext("Search by name, ISIN, WKN or ticker…")}
              autocomplete="off"
              aria-label={gettext("Search securities")}
            />
          </form>

          <%!-- #800 (C4-B): under 560 px the chip families sit behind this
               control in a bottom sheet; above it the D2 row renders and the
               control is hidden (CSS). The count is the active chips'. --%>
          <button
            type="button"
            id="filter-sheet-toggle"
            class="filter-sheet-toggle"
            phx-click="open_filter_sheet"
            aria-haspopup="dialog"
            aria-expanded={to_string(@filter_sheet_open?)}
            aria-controls={@filter_sheet_open? && "securities-filter-sheet"}
          >
            <AppShell.icon name={:filter} />
            <%= gettext("Filter") %>
            <span
              :if={active_chip_count(assigns) > 0}
              class="badge"
              data-role="filter-sheet-count"
            >
              <%= active_chip_count(assigns) %>
            </span>
          </button>

          <div class="toolbar-actions">
            <button
              type="button"
              id="open-new-dialog"
              class="icon-button"
              phx-click="open_new"
              aria-label={gettext("Add new")}
              title={gettext("Add new")}
            >
              <AppShell.icon name={:plus} />
            </button>

            <button
              type="button"
              id="sync-prices"
              class={["icon-button", @sync_running? && "is-busy"]}
              phx-click="sync_now"
              data-notify-permission
              aria-label={gettext("Sync prices")}
              title={gettext("Sync prices")}
              disabled={@sync_running?}
            >
              <AppShell.icon name={:refresh_cw} />
            </button>

            <button
              type="button"
              id="toggle-column-popover"
              class={["icon-button", @open_popover == :columns && "is-active"]}
              phx-click="toggle_popover"
              phx-value-popover="columns"
              aria-label={gettext("Columns")}
              aria-expanded={to_string(@open_popover == :columns)}
              title={gettext("Columns")}
            >
              <AppShell.icon name={:columns} />
            </button>

            <div class="popover-container">
              <ColumnPicker.picker
                :if={@open_popover == :columns}
                id="column-picker"
                form_id="securities-column-form"
                on_change="toggle_columns"
                on_close="close_popover"
                toggle_id="toggle-column-popover"
                groups={column_groups(@classification_columns)}
                selected={Enum.map(@visible_columns, &column_key_string/1)}
              />
            </div>
          </div>
        </div>

        <%!-- #717 (D2): the common filters as one-tap toggle chips; the
             builder is demoted behind "More filters" at the end of the row.
             Families compose AND; chips within the currency and class
             families compose OR (the family label marks the either/or
             groups). Every chip state rides the URL. The same families
             render in the phone sheet below (#800). --%>
        <.filter_families
          prefix="sec"
          layout={:row}
          holding_status={@holding_status}
          filters={@filters}
          dq={@dq}
          chip_currencies={@chip_currencies}
          cur={@cur}
          chip_classes={@chip_classes}
          class={@class}
          since={@since}
          open_popover={@open_popover}
        />

        <div class="popover-container">
          <%= if @open_popover == :filter and not @filter_sheet_open? do %>
            <.live_component
              module={FilterPopover}
              id="filter-popover"
              dq={@dq}
            />
          <% end %>
        </div>

        <%!-- #800 (C4-B): the chip families behind the Filter control, in a
             bottom sheet — a native dialog opened by the ModalDialog hook
             (focus moved in, Esc closes, focus returned), the families
             stacked under their names, the same chips and events as the
             row above the table. --%>
        <%= if @filter_sheet_open? do %>
          <dialog
            id="securities-filter-sheet"
            class="filter-sheet"
            phx-hook="ModalDialog"
            data-close-event="close_filter_sheet"
            aria-labelledby="filter-sheet-title"
          >
            <header class="filter-sheet__head">
              <h2 id="filter-sheet-title"><%= gettext("Filter") %></h2>
              <button
                type="button"
                class="icon-button"
                aria-label={gettext("Close")}
                phx-click="close_filter_sheet"
              >
                <AppShell.icon name={:x} />
              </button>
            </header>
            <.filter_families
              prefix="sheet"
              layout={:sheet}
              holding_status={@holding_status}
              filters={@filters}
              dq={@dq}
              chip_currencies={@chip_currencies}
              cur={@cur}
              chip_classes={@chip_classes}
              class={@class}
              since={@since}
              open_popover={@open_popover}
            />
            <div :if={@open_popover == :filter} class="filter-sheet__builder">
              <.live_component module={FilterPopover} id="filter-popover" dq={@dq} />
            </div>
            <footer class="filter-sheet__foot">
              <button type="button" id="filter-sheet-reset" class="button" phx-click="reset_filters">
                <%= gettext("Reset") %>
              </button>
              <button
                type="button"
                id="filter-sheet-done"
                class="button-primary"
                phx-click="close_filter_sheet"
              >
                <%= gettext("Done") %>
              </button>
            </footer>
          </dialog>
        <% end %>

        <p
          :if={@since}
          id="securities-since-note"
          class="summary-basis"
          role="status"
          data-role="since-note"
        >
          <%= gettext(
            "Changed since %{cut} (UTC): only securities created or changed after this instant are listed. Deletions are not shown; clear the filter for the complete list.",
            cut: ChangedSince.cut_label(@since)
          ) %>
        </p>

        <%!-- #717: only the conditions with no one-tap chip render as
             removable chips — a condition a chip expresses (unclassified,
             the dq trio) shows its state on that chip instead of twice.
             `missing_logo` has no one-tap chip, so its dq state keeps the
             removable form. The index into @filters is kept from before the
             exclusion so removal stays exact. --%>
        <%= if builder_filter_count(@filters) > 0 or removable_dq?(@dq) do %>
          <ul class="filter-chips" id="filter-chips" aria-label={gettext("Active filters")}>
            <%= if removable_dq?(@dq) do %>
              <li class="chip">
                <span><%= dq_label(@dq) %></span>
                <button
                  type="button"
                  class="chip-remove"
                  phx-click="remove_dq"
                  aria-label={gettext("Remove filter")}
                >
                  <AppShell.icon name={:x} size={12} />
                </button>
              </li>
            <% end %>
            <%= for {filter, idx} <- Enum.with_index(@filters), not chip_expressible?(filter) do %>
              <li class="chip">
                <span><%= chip_label(filter) %></span>
                <button
                  type="button"
                  class="chip-remove"
                  phx-click="remove_filter"
                  phx-value-idx={idx}
                  aria-label={gettext("Remove filter")}
                >
                  <AppShell.icon name={:x} size={12} />
                </button>
              </li>
            <% end %>
          </ul>
        <% end %>

        <.two_scales_notes findings={@dq_two_scales} />
        <%!-- S35 L2 (#1494): what the set lists, and that the operator sets
             each one's class; nothing is rewritten. --%>
        <AppShell.data_note
          :if={@dq == "asset_class_outside_set"}
          severity={:attention}
          data-role="securities-dq-asset-class"
        >
          <%= gettext(
            "Filtered: securities whose stored asset class is none of the classes, such as a group's key that a move stored before it was refused. Set each one's class yourself: under “Edit” or by a move in the “Asset class” tree. Nothing is changed automatically."
          ) %>
        </AppShell.data_note>

        <%!-- Bulk logo retry (#561): only on the missing-logo filtered list,
             with its result inline beside the trigger — the status region
             exists before the action so the announcement is not lost. --%>
        <%= if @dq == "missing_logo" do %>
          <div class="dq-bulk-action">
            <button
              type="button"
              id="retry-missing-logos"
              phx-click="retry_missing_logos"
              disabled={@logo_retry_queued?}
            >
              <%= gettext("Retry logo lookup for all") %>
            </button>
          </div>
        <% end %>

        <%!-- Inline busy/result slot (#566): action feedback lands in flow,
             beside the toolbar and list the actions belong to; the regions
             exist before any action runs. Focusable (#920): a row action on
             a security gone meanwhile brings it into view and focuses it,
             because the menu item that had the focus went with the row. --%>
        <AppShell.inline_result
          id="securities-action-result"
          result={@action_result}
          focusable
          focus_fallback="#securities-search"
        />

        <div
          id="securities-workspace"
          class={[
            "securities-workspace",
            @selected_security && "securities-workspace--split",
            !@selected_security && "securities-workspace--list-only"
          ]}
        >
          <div id="securities-list-pane" class="securities-list-pane">
            <div
              class="data-table-wrapper"
              id="securities-table"
              phx-hook="ColumnPrefs"
              data-storage-key="securities.columns"
              data-default-columns={Jason.encode!(SecurityFields.visible_default() |> Enum.map(&Atom.to_string/1))}
              data-current-columns={Jason.encode!(Enum.map(@visible_columns, &column_key_string/1))}
            >
              <table class="data-table">
                <thead>
                  <tr>
                    <th class="row-actions-head" aria-label={gettext("Row actions")}></th>
                    <%= for column <- visible_fields(@visible_columns, @classification_columns) do %>
                      <th class={numeric_column?(column) && "num"}>
                        <%= if column.sortable? do %>
                          <button
                            type="button"
                            class="sort-toggle"
                            phx-click="toggle_sort"
                            phx-value-key={column_key_string(column.key)}
                          >
                            <%= column.label %><%= sort_marker(@sort, column.key) %>
                          </button>
                        <% else %>
                          <span><%= column.label %></span>
                        <% end %>
                      </th>
                    <% end %>
                  </tr>
                </thead>
                <tbody>
                  <%= if @securities == [] do %>
                    <%!-- UX-DR13 (issue 649): a filtered zero-match keeps the
                         controls and names the filter — telling the operator
                         their list is empty when a filter is merely narrow
                         would be a factual error about their data. The
                         holding-status segmented control is a filter too. --%>
                    <tr>
                      <%= if String.trim(@query) != "" or @filters != [] or
                            @holding_status != "all" or @dq do %>
                        <td
                          colspan={length(visible_fields(@visible_columns, @classification_columns)) + 1}
                          class="empty-state"
                          data-role="no-results"
                        >
                          <%= if String.trim(@query) != "" do %>
                            <%= gettext("No matches for \"%{query}\".", query: @query) %>
                          <% else %>
                            <%= gettext("No matches for the active filters.") %>
                          <% end %>
                        </td>
                      <% else %>
                        <td
                          colspan={length(visible_fields(@visible_columns, @classification_columns)) + 1}
                          class="empty-state"
                          data-role="empty-surface"
                        >
                          <%= gettext("No securities yet — click + to add one.") %>
                        </td>
                      <% end %>
                    </tr>
                  <% end %>
                  <% visible = visible_fields(@visible_columns, @classification_columns) %>
                  <% first_key = first_visible_key(visible) %>
                  <%= for row <- @securities do %>
                    <% sec_id = security_id(row) %>
                    <% inner_security = security_from_row(row) %>
                    <% row_path = securities_path(assigns, id: sec_id) %>
                    <tr
                      id={"security-row-#{sec_id}"}
                      class={[
                        "security-row",
                        selected?(@selected_security, row) && "is-selected",
                        inner_security.is_retired && "is-retired"
                      ]}
                      phx-click={Phoenix.LiveView.JS.patch(row_path)}
                      phx-contextmenu="open_row_menu"
                      phx-value-id={sec_id}
                      role="link"
                    >
                      <td class="row-actions">
                        <AppShell.row_kebab
                          id={"row-kebab-#{sec_id}"}
                          row={SecurityNames.label(@twin_tags, inner_security)}
                          open={@row_menu_id == sec_id}
                          phx-click="open_row_menu"
                          phx-value-id={sec_id}
                        />
                      </td>
                      <%= for column <- visible do %>
                        <td class={numeric_column?(column) && "num"}>
                          <%= if column.key == first_key do %>
                            <.link patch={row_path} class="row-target row-target--with-logo" tabindex="0">
                              <.security_logo security={inner_security} variant="row" />
                              <span class="row-target__label"><%= render_cell(column, row) %></span>
                            </.link>
                          <% else %>
                            <%= render_cell(column, row) %>
                          <% end %>
                        </td>
                      <% end %>
                    </tr>
                  <% end %>
                </tbody>
              </table>
            </div>
            <%!-- #799 (UX-DR27): under 560 px the table gives way to these
                 two-line rows — a fixed composition independent of the
                 column picker: the name over its identifiers, the price and
                 the day change right-aligned, the row's states as words
                 (the stale marker, "no price", the class remedy). The kebab
                 and the row menu are the table row's. --%>
            <ul id="securities-phone-rows" class="phone-rows" aria-label={gettext("Securities")}>
              <li :if={@securities == []} class="phone-rows__empty" data-role="phone-empty">
                <%= if String.trim(@query) != "" or @filters != [] or @holding_status != "all" or @dq do %>
                  <%= gettext("No matches for the active filters.") %>
                <% else %>
                  <%= gettext("No securities yet — click + to add one.") %>
                <% end %>
              </li>
              <%= for row <- @securities do %>
                <% sec_id = security_id(row) %>
                <% inner_security = security_from_row(row) %>
                <% row_path = securities_path(assigns, id: sec_id) %>
                <li
                  id={"security-phone-#{sec_id}"}
                  class={[
                    "phone-row",
                    selected?(@selected_security, row) && "is-selected",
                    inner_security.is_retired && "is-retired"
                  ]}
                  data-role="phone-row"
                  phx-click={Phoenix.LiveView.JS.patch(row_path)}
                  phx-contextmenu="open_row_menu"
                  phx-value-id={sec_id}
                >
                  <.security_logo security={inner_security} variant="row" />
                  <span class="phone-row__body">
                    <.link patch={row_path} class="phone-row__target">
                      <span class="phone-row__name"><%= inner_security.name %></span>
                    </.link>
                    <span class="phone-row__ids">
                      <%= phone_identifiers(inner_security) %> · <%= asset_class_cell(
                        SecurityFields.get!(:asset_class),
                        row,
                        "phone-quick-assign"
                      ) %>
                      <%!-- A row state is a word, never the dimming alone
                           (#799, UX-DR27). --%>
                      <span :if={inner_security.is_retired} class="badge">
                        <%= gettext("Retired") %>
                      </span>
                    </span>
                  </span>
                  <span class="phone-row__figures">
                    <span class="phone-row__figure">
                      <%= phone_price(row) %><small
                        :if={phone_priced?(row)}
                        class="value-suffix"
                      ><%= inner_security.currency_code %></small>
                    </span>
                    <span class="phone-row__figure2"><%= phone_change(row) %></span>
                  </span>
                  <AppShell.row_kebab
                    id={"phone-kebab-#{sec_id}"}
                    row={SecurityNames.label(@twin_tags, inner_security)}
                    open={@row_menu_id == sec_id}
                    phx-click="open_row_menu"
                    phx-value-id={sec_id}
                  />
                </li>
              <% end %>
            </ul>
          </div>

          <%= if @selected_security do %>
            <div
              id="securities-detail-splitter"
              class="securities-detail-splitter"
              role="separator"
              aria-orientation="horizontal"
              aria-controls="securities-list-pane"
              aria-valuemin="220"
              aria-valuemax="720"
              aria-valuenow="360"
              tabindex="0"
              phx-hook="SecuritySplitPane"
              data-storage-key="securities.detailSplitHeight"
              data-target="securities-list-pane"
              data-min-height="220"
              data-max-height="720"
              title={gettext("Resize detail split")}
            >
              <span aria-hidden="true"></span>
            </div>
            <%= render_detail_pane(assigns) %>
          <% end %>
        </div>
      </section>

      <% open_menu_security = @row_menu_id && find_open_menu_security(@securities, @row_menu_id) %>
      <%= if open_menu_security do %>
        <RowContextMenu.menu security={open_menu_security} />
      <% end %>

      <%= if @dialog_open? do %>
        <.live_component
          module={SecurityFormDialog}
          id="security-form-dialog"
          editing={@editing_security}
        />
      <% end %>

      <%= if @split_dialog_open? and @selected_security do %>
        <.live_component
          module={SplitWizardDialog}
          id="split-wizard-dialog"
          security={@selected_security}
        />
      <% end %>

      <%!-- U1 (#912), pick H2-A A8: the split "Record split" found standing,
           deleted whole on this page, so the corrected ratio is booked in
           the same place; the focus returns to "Record split". --%>
      <BookingDeleteDialog.dialog
        :if={@deleting_split}
        deleting={@deleting_split}
        focus_fallback="#detail-record-split"
      />

      <%!-- #1340 (#1365): both dialogs open from the row menu, which is
           gone when they close, so each names the row's kebab — the
           table's or the phone card's, whichever is shown — as the #912
           dialogs do. --%>
      <%= if @delete_blocked do %>
        <RowContextMenu.delete_blocked_dialog
          security={@delete_blocked}
          focus_return={row_kebabs(@delete_blocked.id)}
          rules={@delete_blocked_rules}
          merge?={@delete_blocked_merge?}
          counts={@delete_blocked_counts}
        />
      <% end %>

      <%= if @merge_source_id do %>
        <.live_component
          module={MergeDialog}
          id="security-merge-dialog"
          source_id={@merge_source_id}
        />
      <% end %>

      <%!-- T-9 (Sprint 17 V2, pick G3-A): the release of manual quotes. --%>
      <%= if @quote_release_open? && @selected_security do %>
        <.live_component
          module={QuoteReleaseDialog}
          id="quote-release-dialog"
          security_id={@selected_security.id}
        />
      <% end %>

      <%= if @logo_dialog_security do %>
        <LogoOverrideDialog.dialog
          security={@logo_dialog_security}
          focus_return={row_kebabs(@logo_dialog_security.id)}
          upload={@uploads.logo}
          upload_error={@logo_upload_error}
        />
      <% end %>
    </AppShell.shell>
    """
  end

  # A row's two kebabs, the table's and the phone card's: the ModalDialog
  # hook gives the focus to the first of them that is shown.
  defp row_kebabs(id), do: "#row-kebab-#{id}, #phone-kebab-#{id}"

  defp find_open_menu_security(securities, menu_id) do
    securities
    |> Enum.find(&(security_id(&1) == menu_id))
    |> case do
      nil -> nil
      row -> security_from_row(row)
    end
  end

  defp render_detail_pane(assigns) do
    ~H"""
    <%!-- No modality attribute here (issue 646): the pane is not a dialog,
         and asserting modality without containment splits screen-reader
         position from keyboard focus. --%>
    <aside
      class={["detail-pane", @detail_fullscreen? && "detail-pane--fullscreen"]}
      id="security-detail-pane"
      aria-label={gettext("Selected security")}
    >
      <%!-- ADR-0050 §12 (board 03): an old link to a merged-away security
           landed here; said once, dismissible, gone with the next
           navigation. --%>
      <div
        :if={@merged_notice}
        class="inline-result"
        role="status"
      >
        <AppShell.data_note severity={:note} data-role="merged-notice">
          <%= gettext("The link led to a security that was merged into this one on %{date}.",
            date: Format.date(@merged_notice.merged_on)
          ) %>
          <button
            type="button"
            class="inline-result__dismiss"
            phx-click="dismiss_merged_notice"
            aria-label={gettext("Dismiss")}
            title={gettext("Dismiss")}
          >
            &times;
          </button>
        </AppShell.data_note>
      </div>
      <header class="detail-pane-head">
        <div class="detail-pane-head__title">
          <.security_logo security={@selected_security} variant="lg" />
          <div>
          <h2><%= @selected_security.name %></h2>
          <p class="detail-pane-sub">
            <%= [@selected_security.isin, @selected_security.ticker_symbol, @selected_security.currency_code]
              |> Enum.reject(&(&1 in [nil, ""]))
              |> Enum.join(" · ") %>
            <%= if @detail_latest do %>
              · <%= gettext("Latest") %> <%= Format.decimal(@detail_latest.close, 2) %>
              (<%= Format.date(@detail_latest.date) %>)
            <% end %>
          </p>
          <.detail_valuation_status
            status={@detail_status}
            held?={@detail_holdings != []}
          />
          </div>
        </div>
        <div class="detail-pane-head__actions">
          <%!-- #804 (review C7/A8): the master data is one intent away. The
               control reuses the row action, so the list's kebab and this
               button open the same dialog on the same step. --%>
          <button
            type="button"
            id="detail-edit"
            class="button-ghost"
            phx-click="row_action"
            phx-value-action="edit"
            phx-value-id={@selected_security.id}
            aria-label={gettext("Edit master data")}
          >
            <%= gettext("Edit") %>
          </button>
          <button
            type="button"
            id="detail-record-split"
            class="button-ghost"
            phx-click="open_split_wizard"
            title={gettext("Record a stock split for this security")}
          >
            <%= gettext("Record split") %>
          </button>
          <button
            type="button"
            id="detail-pane-fullscreen-toggle"
            class="icon-button"
            phx-click="toggle_detail_fullscreen"
            aria-label={
              if @detail_fullscreen?,
                do: gettext("Exit fullscreen"),
                else: gettext("Maximize")
            }
            title={
              if @detail_fullscreen?,
                do: gettext("Exit fullscreen"),
                else: gettext("Maximize")
            }
          >
            <AppShell.icon name={if @detail_fullscreen?, do: :minimize, else: :maximize} />
          </button>
          <.link
            id="detail-pane-close"
            patch={securities_path(assigns, id: nil)}
            class="icon-button"
            aria-label={gettext("Close detail")}
            title={gettext("Close detail")}
          >
            <AppShell.icon name={:x} />
          </.link>
        </div>
      </header>

      <%!-- E25 S7, G20; pick G12.2 = B: a name stored before the refusal
           that carries characters the operator cannot see, marked where it
           is changed; the remedy is the head's own Edit, once more. --%>
      <AppShell.invisible_text_note subject={:name} texts={[@selected_security.name]}>
        <%= gettext("Typed in anew, it is clean.") %>
        <button
          type="button"
          class="link-button"
          phx-click="row_action"
          phx-value-action="edit"
          phx-value-id={@selected_security.id}
        >
          <%= gettext("Edit master data") %>
        </button>
      </AppShell.invisible_text_note>

      <%!-- #837 (plan D-3, pick E4-A): a tab widget — it switches panels in
           one pane and changes no route — so the role stays and the pattern
           is completed: one tab stop (roving tabindex), Arrow Left/Right and
           Home/End through the DetailTabs hook, and aria-controls only on the
           selected tab, because the other panels are not in the DOM.
           #1033 (H7.2): the row is rendered resting at its start, so the
           first paint carries only the right fade; the hook then scrolls the
           selected tab into view and marks the edges it rests on. --%>
      <nav
        id="detail-pane-tabs"
        class="detail-pane-tabs"
        role="tablist"
        data-tab-level="2"
        data-scroll-start
        phx-hook="DetailTabs"
        aria-label={gettext("Security detail tabs")}
      >
        <%= for {tab, label} <- detail_tabs() do %>
          <button
            type="button"
            id={"detail-tab-#{tab}"}
            role="tab"
            phx-click="select_detail_tab"
            phx-value-tab={tab}
            tabindex={if @detail_tab == tab, do: "0", else: "-1"}
            aria-selected={to_string(@detail_tab == tab)}
            aria-controls={if @detail_tab == tab, do: "detail-tab-panel-#{tab}"}
            class={["detail-pane-tab", @detail_tab == tab && "is-active"]}
          >
            <%= label %>
          </button>
        <% end %>
      </nav>

      <%= if @detail_tab == "chart" do %>
        <section
          id="detail-tab-panel-chart"
          role="tabpanel"
          aria-labelledby="detail-tab-chart"
          class="detail-tab-panel detail-tab-panel--chart"
        >
          <div class="detail-pane-toolbar" role="toolbar" aria-label={gettext("Chart options")}>
            <div class="range-buttons" role="group" aria-label={gettext("Range")}>
              <%= for range <- ranges() do %>
                <button
                  type="button"
                  phx-click="set_detail_range"
                  phx-value-range={range}
                  class={[
                    "range-button",
                    is_nil(@detail_custom_range) and @detail_range == range && "is-active"
                  ]}
                >
                  <%= range_label(range) %>
                </button>
              <% end %>
              <%!-- S29 H8 (ADR-0060 §11; board 07 ⑤): „Zyklus“ beside 1M
                   to Max, only while cycles are on. --%>
              <button
                :if={cycles_shown?(assigns)}
                type="button"
                phx-click="set_detail_range"
                phx-value-range={@cycle_range}
                class={[
                  "range-button",
                  is_nil(@detail_custom_range) and @detail_range == @cycle_range && "is-active"
                ]}
              >
                <%= range_label(@cycle_range) %>
              </button>
              <%!-- #721 (D5): an applied custom range shows itself in the
                   range group, in the same active treatment as a preset. --%>
              <button
                :if={@detail_custom_range}
                type="button"
                class="range-button is-active"
                data-role="custom-range-chip"
                aria-pressed="true"
              >
                <%= Format.date(@detail_custom_range.from) %> – <%= Format.date(
                  @detail_custom_range.to
                ) %>
              </button>
            </div>

            <%!-- #801 (review C5, variant A): the same popover as the Wealth
                 chart — the range on its trigger, the toolbar and the chart
                 stay put. #721 (D5): a labelled pair that validates as a
                 range — the violation lands on the field that can fix it,
                 never on a silently unchanged chart. --%>
            <details
              id="detail-period-custom"
              class="period-disclosure"
              data-role="detail-period-custom"
              phx-hook="PopoverDisclosure"
            >
              <summary class="disclosure-summary">
                <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
                <%= gettext("Custom range…") %>
              </summary>
              <div class="period-disclosure__body period-popover">
                <form
                  id="detail-custom-range"
                  phx-submit="set_detail_custom_range"
                  class="period-range"
                  data-active={to_string(not is_nil(@detail_custom_range))}
                  aria-label={gettext("Custom range")}
                >
                  <div class="period-range__pair">
                    <div class="period-range__field">
                      <label for="detail-range-from"><%= gettext("From") %></label>
                      <input
                        type="text"
                        placeholder="YYYY-MM-DD"
                        pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
                        maxlength="10"
                        id="detail-range-from"
                        name="from"
                        value={@detail_custom_range && Date.to_iso8601(@detail_custom_range.from)}
                        aria-invalid={@detail_range_error == :from && "true"}
                        aria-describedby={@detail_range_error == :from && "detail-range-error"}
                      />
                    </div>
                    <span class="period-range__dash" aria-hidden="true">–</span>
                    <div class="period-range__field">
                      <label for="detail-range-to"><%= gettext("To") %></label>
                      <input
                        type="text"
                        placeholder="YYYY-MM-DD"
                        pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}"
                        maxlength="10"
                        id="detail-range-to"
                        name="to"
                        value={@detail_custom_range && Date.to_iso8601(@detail_custom_range.to)}
                        aria-invalid={@detail_range_error in [:to, :order] && "true"}
                        aria-describedby={@detail_range_error in [:to, :order] && "detail-range-error"}
                      />
                    </div>
                  </div>
                  <p
                    :if={@detail_range_error}
                    id="detail-range-error"
                    class="hint"
                    data-role="detail-range-error"
                    role="alert"
                  >
                    <%= detail_range_error_message(@detail_range_error) %>
                  </p>
                  <div class="period-popover__foot">
                    <button
                      type="button"
                      class="button-ghost"
                      phx-click="cancel_detail_period_popover"
                    >
                      <%= gettext("Cancel") %>
                    </button>
                    <button type="submit" class="button-primary"><%= gettext("Apply") %></button>
                  </div>
                </form>
              </div>
            </details>

            <div class="chart-toggles">
              <button
                type="button"
                id="toggle-log"
                phx-click="toggle_detail_log"
                class={["chart-toggle", @detail_log_scale? && "is-active"]}
                aria-pressed={to_string(@detail_log_scale?)}
                disabled={@detail_percent_mode? or PrivacyMode.on?()}
              >
                <%= gettext("Log scale") %>
              </button>
              <%!-- Board 02 (Sprint 26 P2): in the privacy mode the chart is
                   held in its percent view, pressed and locked. --%>
              <button
                type="button"
                id="toggle-percent-mode"
                phx-click="toggle_detail_percent_mode"
                class={["chart-toggle", (@detail_percent_mode? or PrivacyMode.on?()) && "is-active"]}
                aria-pressed={to_string(@detail_percent_mode? or PrivacyMode.on?())}
                disabled={PrivacyMode.on?()}
                title={if PrivacyMode.on?(), do: gettext("Always on in privacy mode")}
              >
                <%= gettext("Percent") %>
              </button>
              <button
                type="button"
                id="toggle-transactions"
                phx-click="toggle_detail_transactions"
                class={["chart-toggle", @detail_show_transactions? && "is-active"]}
                aria-pressed={to_string(@detail_show_transactions?)}
              >
                <%= gettext("Show transactions") %>
              </button>
              <%!-- S28 N9 (board 01, marker A): the research notes with a
                   headline, as pins at the top edge. --%>
              <button
                type="button"
                id="toggle-notes"
                phx-click="toggle_detail_notes"
                class={["chart-toggle", @detail_show_notes? && "is-active"]}
                aria-pressed={to_string(@detail_show_notes?)}
              >
                <%= gettext("Show notes") %>
              </button>
              <%!-- S40 S2 (#1529): an average the stored history is too
                   short for is not drawn on any range; its pill is not
                   pressed and says why, as the percent pill does in the
                   privacy mode. --%>
              <%= for window <- ma_windows() do %>
                <% not_drawn = ma_not_drawn(@detail_ma_series[window]) %>
                <button
                  type="button"
                  id={"toggle-ma-#{window}"}
                  phx-click="toggle_detail_ma"
                  phx-value-window={window}
                  class={["chart-toggle", (@detail_ma[window] and is_nil(not_drawn)) && "is-active"]}
                  aria-pressed={to_string(@detail_ma[window] and is_nil(not_drawn))}
                  disabled={not_drawn != nil}
                  title={not_drawn}
                >
                  MA<%= window %>
                </button>
              <% end %>
              <%!-- S29 H7 (ADR-0060 §11; board 07 ③, Q3 A): „Zyklen“ only
                   where the security has the cycle view. --%>
              <button
                :if={CycleChart.view?(@detail_cycles)}
                type="button"
                id="toggle-cycles"
                phx-click="toggle_detail_cycles"
                class={["chart-toggle", @detail_cycles_on? && "is-active"]}
                aria-pressed={to_string(@detail_cycles_on?)}
              >
                <%= gettext("Cycles") %>
              </button>
              <button
                type="button"
                id="toggle-cost-basis"
                phx-click="toggle_detail_cost_basis"
                class={["chart-toggle", @detail_cost_basis? && "is-active"]}
                aria-pressed={to_string(@detail_cost_basis?)}
              >
                <%= gettext("Cost basis") %>
              </button>
              <button
                type="button"
                id="detail-sync"
                phx-click="sync_now"
                data-notify-permission
                class={["chart-toggle", @sync_running? && "is-busy"]}
                disabled={@sync_running?}
              >
                <%= gettext("Sync prices") %>
              </button>
              <button
                type="button"
                id="chart-export-svg"
                class="chart-toggle"
                data-chart-export="svg"
              >
                <%= gettext("Export SVG") %>
              </button>
              <button
                type="button"
                id="chart-export-png"
                class="chart-toggle"
                data-chart-export="png"
              >
                <%= gettext("Export PNG") %>
              </button>
            </div>
          </div>

          <% cycles? = @detail_cycles_on? and CycleChart.view?(@detail_cycles) %>
          <CycleChart.bar
            :if={cycles?}
            mode={@detail_cycles_mode}
            lines={@detail_cycle_lines}
            payload={@detail_cycles}
            hosts={@detail_chain_hosts}
            read={@detail_chain_read}
          />

          <% chart_overlays =
            build_chart_overlays(
              @detail_quotes,
              @detail_cost_series,
              @detail_ma,
              @detail_ma_series,
              @detail_cost_basis?,
              @detail_split_events
            ) %>
          <%!-- S29 H7: „Ausgerichtet“ replaces the price chart while it is
               chosen (ADR-0060 §11). --%>
          <CycleChart.aligned :if={cycles? and @detail_cycles_mode == "aligned"} payload={@detail_cycles} />
          <%!-- The overlays widen the axis (the closing act's UAT, finding
               1): a cost line below or above every quote stays on the
               plot. A moving average lies within its quotes' range, so
               it widens nothing. --%>
          <SecurityChart.chart
            :if={not (cycles? and @detail_cycles_mode == "aligned")}
            quotes={@detail_quotes}
            transactions={@detail_transactions}
            overlays={chart_overlays}
            log_scale?={@detail_log_scale? and not @detail_percent_mode? and not PrivacyMode.on?()}
            percent_mode?={@detail_percent_mode? or PrivacyMode.on?()}
            show_transactions?={@detail_show_transactions?}
            notes={chart_notes(@detail_notes)}
            show_notes?={@detail_show_notes?}
            cycles={cycles? && %{payload: @detail_cycles, lines: @detail_cycle_lines}}
            overlays_extend_range?={true}
            axis_from={@detail_axis && elem(@detail_axis, 0)}
            axis_to={@detail_axis && elem(@detail_axis, 1)}
            currency_code={@selected_security.currency_code}
            price_axis?={true}
          />
          <%!-- #824: the overlays are named where they are drawn. Two of
               them are on by default now, so "which dashed line is which"
               had no answer but the toggle pills' tint — colour only, and
               gone under `forced-colors: active`. Same legend the Wealth
               chart ships, the swatch carrying each series' own stroke
               class. --%>
          <ul
            :if={chart_overlays != [] and not (cycles? and @detail_cycles_mode == "aligned")}
            class="chart-legend"
            data-role="detail-chart-legend"
          >
            <li :for={overlay <- chart_overlays} class="chart-legend__item">
              <svg
                class="chart-legend__swatch--line"
                viewBox="0 0 18 2"
                width="18"
                height="2"
                aria-hidden="true"
              >
                <line x1="0" y1="1" x2="18" y2="1" class={overlay.class} stroke-width="2" />
              </svg>
              <%= overlay.label %>
            </li>
          </ul>
          <%!-- #1435 (4), L5 (board ux-design-2026-11-12-sprint29/06 ⑦): the
               basis on the line, the rule behind its ⓘ, as the Quotes tab's
               line has it. A `div`: a <details> is not phrasing content. --%>
          <div
            :if={series_basis_label(@detail_series_basis, @detail_split_events)}
            class="detail-tab-hint"
            data-role="chart-basis"
          >
            <%= gettext("Price basis: %{basis}.",
              basis: series_basis_label(@detail_series_basis, @detail_split_events)
            ) %>
            <AppShell.section_info>
              <:line><%= gettext("Stored quotes are never modified (see the Quotes tab).") %></:line>
            </AppShell.section_info>
          </div>

          <%!-- The closing act (board 07 ④, ⑤, ⑨ item 1, ⑩): the basis under
               the chart while the bands are drawn on the time axis, the
               method behind its ⓘ. --%>
          <CycleChart.basis
            :if={cycles? and @detail_cycles_mode == "timeline"}
            payload={@detail_cycles}
            cycle_range?={@detail_range == @cycle_range and is_nil(@detail_custom_range)}
          />

          <%!-- S29 H7 (ADR-0060 §11, §12; board 07 ④, ⑤): under the chart,
               the count line with the interval table, and the disclosure of
               the bands and their parts. --%>
          <%= if cycles? do %>
            <CycleChart.intervals payload={@detail_cycles} />
            <CycleChart.bands payload={@detail_cycles} />
          <% end %>

          <%!-- #824 (ADR-0047 §9, design pick D1-A): the derived metrics
               beside the series they describe. One period control — these
               follow the chart's own range buttons — and every cell carries
               the window it was measured over and its observation count,
               which is the part of the basis that varies (§6). The shared
               part sits once in the basis line beneath. --%>
          <.metric_grid
            :if={@detail_metric_block}
            block={@detail_metric_block}
            range={@detail_range}
            custom_range={@detail_custom_range}
          />
        </section>
      <% end %>

      <%= if @detail_tab == "overview" do %>
        <.overview_tab_panel
          security={@selected_security}
          latest={@detail_latest}
          metrics={@detail_metrics}
          holdings={@detail_holdings}
          total={@detail_holdings_total}
          quotes={@detail_quotes}
          classifications={@detail_classifications}
          lineage={@detail_lineage}
          thesis_state={@detail_thesis_state}
          note_editing?={@detail_note_editing?}
          bond={@detail_bond}
          implausible={@detail_implausible}
          notes={chart_notes(@detail_notes)}
          show_notes?={@detail_show_notes?}
        />
      <% end %>

      <%= if @detail_tab == "transactions" do %>
        <.transactions_tab_panel transactions={@detail_transaction_rows} />
      <% end %>

      <%= if @detail_tab == "trades" do %>
        <.trades_tab_panel
          trades={@detail_trades}
          currency_code={@selected_security.currency_code}
        >
          <%!-- Sprint 26 V3 (board ux-design-2026-11-06-sprint26-i18):
               "After the sale", filtered to this security. --%>
          <.live_component
            module={PortfolixirWeb.SaleHindsightSection}
            id="detail-sale-hindsight"
            uri={@page_uri}
            security_id={@selected_security.id}
          />
        </.trades_tab_panel>
      <% end %>

      <%= if @detail_tab == "quotes" do %>
        <.quotes_tab_panel
          manual={@detail_manual}
          sync_adapter?={@detail_sync_adapter?}
          release_result={@quotes_release_result}
          quotes={@detail_quotes}
          currency_code={@selected_security.currency_code}
          range={@detail_range}
          series_basis={@detail_series_basis}
          split_events={@detail_split_events}
        />
      <% end %>

      <%= if @detail_tab == "holdings" do %>
        <.holdings_tab_panel
          holdings={@detail_holdings}
          total={@detail_holdings_total}
          currency_code={@selected_security.currency_code}
          buckets={@buckets}
        />
      <% end %>

      <%= if @detail_tab == "classifications" do %>
        <.classifications_tab_panel
          security={@selected_security}
          classifications={@detail_classifications}
          new_category_for={@detail_new_category_for}
        />
      <% end %>

      <%= if @detail_tab == "research" do %>
        <.research_tab_panel
          security={@selected_security}
          notes={@detail_notes}
          thesis_state={@detail_thesis_state}
          form_kind={@research_form_kind}
          form_errors={@research_form_errors}
          form_invalid={@research_form_invalid}
          form_values={@research_form_values}
        />
      <% end %>

      <%!-- S28 N8 (ADR-0056 §8, §10; board ux-design-2026-11-08-sprint28/01):
           the security's stories, after Research. --%>
      <%= if @detail_tab == "news" do %>
        <StoriesTab.panel
          rows={@detail_stories.rows}
          truncated={@detail_stories.truncated}
          block={@detail_story_block}
          promotion={@story_promotion}
        />
      <% end %>

      <%!-- Sprint 26 V1 (ADR-0055 §5; board ux-design-2026-11-06-sprint26-f1,
           part 1): the security's predictions, after Research. --%>
      <%= if @detail_tab == "predictions" do %>
        <PredictionsTab.panel
          security={@selected_security}
          entries={@detail_predictions}
          note_kinds={Map.new(@detail_notes, &{&1.id, &1.kind})}
          today={Clock.today()}
        />
      <% end %>

      <%!-- #828 (ADR-0048, design pick D2-B): the security's calendar, in the
           research timeline's shape and with ADR-0044's source-quality
           vocabulary. The Research tab keeps exactly what it had. --%>
      <%= if @detail_tab == "events" do %>
        <section
          id="detail-tab-panel-events"
          role="tabpanel"
          aria-labelledby="detail-tab-events"
          class="detail-tab-panel"
        >
          <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ① ②, reading 1):
               the tab has no heading, so its line keeps the set and ends in
               the ⓘ that holds the rule; a `div`, since a <details> is not
               phrasing content. --%>
          <div class="detail-tab-hint" data-role="events-basis">
            <%= gettext("Dated calendar facts about this security.") %>
            <AppShell.section_info>
              <:line>
                <%= gettext(
                  "An event books nothing: when a dividend is actually paid it is booked through the ledger as always and the event is marked confirmed."
                ) %>
              </:line>
            </AppShell.section_info>
          </div>
          <%= if @detail_events == [] do %>
            <p class="empty-state"><%= gettext("No dates recorded for this security.") %></p>
          <% else %>
            <ol class="research-timeline" data-role="event-timeline">
              <li :for={event <- @detail_events} class="research-entry" data-role="event-entry">
                <div class="research-entry__head">
                  <span class="badge"><%= SecurityEventLabel.kind(event.kind) %></span>
                  <time datetime={Date.to_iso8601(event.date)}>
                    <%= event_date_label(event) %>
                  </time>
                  <span class="badge badge--neutral" data-role="event-timing">
                    <%= SecurityEventLabel.timing(event.timing) %>
                  </span>
                  <span
                    class={["badge", "badge--quality-#{event.source_quality}"]}
                    data-role="event-quality"
                  >
                    <%= source_quality_label(event.source_quality) %>
                  </span>
                  <%!-- ADR-0048 §5.3: the flag answers "did it actually
                       happen?", so the badge says that. "Confirmed" beside
                       the timing qualifier read as a statement about the
                       date, which is the other field. --%>
                  <span :if={event.confirmed} class="badge" data-role="event-confirmed">
                    <%= gettext("Took place") %>
                  </span>
                </div>
                <p :if={event.note} class="research-entry__body"><%= event.note %></p>
                <AppShell.invisible_text_note texts={[event.note]}>
                  <%= gettext("It is corrected over the API or MCP.") %>
                </AppShell.invisible_text_note>
                <%!-- #1365: the meta line is there only when it says
                     something, and its two facts are joined by the " · "
                     every meta line in the app uses. --%>
                <p :if={event.source_url || event.checked_at} class="research-entry__meta">
                  <a :if={event.source_url} href={event.source_url} rel="noopener noreferrer" target="_blank">
                    <%= gettext("Source") %>
                  </a>
                  <%= if event.source_url && event.checked_at do %>
                    ·
                  <% end %>
                  <span :if={event.checked_at} data-role="event-checked">
                    <%= gettext("Last checked %{date}", date: Format.date(event.checked_at)) %>
                  </span>
                </p>
              </li>
            </ol>
          <% end %>
        </section>
      <% end %>

      <%= if @detail_tab not in ~w(overview chart transactions trades quotes holdings classifications research news predictions events) do %>
        <section
          id={"detail-tab-panel-#{@detail_tab}"}
          role="tabpanel"
          class="detail-tab-panel detail-tab-panel--placeholder"
        >
          <p class="detail-tab-empty">
            <%= gettext("This view is not implemented yet.") %>
          </p>
        </section>
      <% end %>
    </aside>
    """
  end

  # The "counted in totals?" status line (#406): rendered from the valuation's
  # own price-resolution result, so this pane and the portfolio data-quality
  # warning always tell the same story. Nothing renders for a security that
  # is not held (nothing could be counted) or valued from a current quote.
  attr(:status, :map, default: nil)
  attr(:held?, :boolean, required: true)

  defp detail_valuation_status(%{held?: false} = assigns), do: ~H""
  defp detail_valuation_status(%{status: nil} = assigns), do: ~H""

  defp detail_valuation_status(%{status: %{unvalued_reason: :no_price}} = assigns) do
    ~H"""
    <p class="detail-pane-status badge-warning" data-role="detail-valuation-status">
      <%= gettext(
        "Not counted in the portfolio totals — no price is known for this security (no quote and no own trade)."
      ) %>
    </p>
    """
  end

  defp detail_valuation_status(%{status: %{unvalued_reason: :missing_fx}} = assigns) do
    ~H"""
    <p class="detail-pane-status badge-warning" data-role="detail-valuation-status">
      <%= PrivacyMode.html(gettext(
        "Not counted in the portfolio totals — latest price %{price} %{currency} is known, but no exchange rate to %{bases} is stored. Sync exchange rates to include it.",
        price: Format.decimal(@status.latest_price, 2),
        currency: @status.price_currency,
        bases: Enum.join(@status.missing_rate_currencies, ", ")
      )) %>
    </p>
    """
  end

  defp detail_valuation_status(%{status: %{price_source: :trade}} = assigns) do
    ~H"""
    <p class="detail-pane-status" data-role="detail-valuation-status">
      <%= PrivacyMode.html(gettext(
        "No current quote — counted in the portfolio totals at the last own trade price of %{price} %{currency}%{date}.",
        price: Format.decimal(@status.latest_price, 2),
        currency: @status.price_currency,
        date: if(@status.price_date, do: " (#{Format.date(@status.price_date)})", else: "")
      )) %>
    </p>
    """
  end

  defp detail_valuation_status(assigns), do: ~H""

  attr(:security, :map, required: true)
  attr(:bond, :map, default: nil)
  attr(:implausible, :map, default: nil)

  # The Overview's W1 slot (#1112, board 02, N7 A): one case per finding, a
  # problem note above the figures it makes wrong. A bond on two scales
  # gets its direction's note (`BondStrip.two_scales_note/1`); any security
  # whose quotes contradict its bookings the implausible-quote note. The
  # guard leaves a security on two scales to that finding, so the slot holds
  # at most one note.
  defp overview_finding_note(%{bond: %{two_scales: %{direction: _}}} = assigns) do
    ~H"""
    <BondStrip.two_scales_note security={@security} bond={@bond} />
    """
  end

  defp overview_finding_note(%{implausible: %{} = _finding} = assigns) do
    ~H"""
    <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ⑤): the problem leads
         and clamps; its two links sit in its actions, never under the cut
         (pick Q1, correction 2). --%>
    <AppShell.data_note
      severity={:problem}
      id="implausible-quote-note"
      clamp
      data-role="implausible-quote-note"
    >
      <strong><%= gettext("Quote does not match the bookings:") %></strong>
      <%= ngettext("%{entry}", "%{count} bookings, the last: %{entry}", @implausible.bookings_outside,
        entry: implausible_entry(@implausible)
      ) %>
      <%!-- PR 2 closing act (#1414, D1): a sold security has no position
           whose value or cost is wrong; what its quotes make wrong is the
           comparison after its sale and its returns over its holding
           period. --%>
      <%= if @implausible[:held] == false do %>
        <%= gettext(
          "(on a booking's day, below half or above twice the price per unit). Its comparison after the sale and its returns over the holding period are therefore wrong. Check the quote source (ticker, exchange), then the booking:"
        ) %>
      <% else %>
        <%= gettext(
          "(on a booking's day, below half or above twice the price per unit). The value or the cost of this position is therefore wrong. Check the quote source (ticker, exchange), then the booking:"
        ) %>
      <% end %>
      <:actions>
        <.link patch={"/securities/#{@security.id}?tab=quotes"}><%= gettext("Quotes") %></.link>
        ·
        <.link patch={"/securities/#{@security.id}?tab=transactions"}><%= gettext("Transactions") %></.link>
      </:actions>
    </AppShell.data_note>
    """
  end

  defp overview_finding_note(assigns), do: ~H""

  # Wealth's entry for the booking (#1101), its figures as `Format.exact`
  # writes them and the ratio at two places.
  defp implausible_entry(finding) do
    gettext(
      "%{kind} %{date} at %{price} %{currency} · quote %{quote_date}: %{close} %{currency}, %{ratio} times that",
      kind: tx_type_label(finding.kind),
      date: Format.date(finding.date),
      price: Format.exact(finding.price),
      currency: finding.currency_code,
      quote_date: Format.date(finding.quote_date),
      close: Format.exact(finding.close),
      ratio: Format.plain_decimal(finding.ratio, 2)
    )
  end

  # S40 S3: the total before a security is loaded, a position of nothing,
  # which the Overview prints as dashes rather than as zeros.
  @no_total %{
    quantity: nil,
    value: nil,
    unrealized_pnl_abs: nil,
    unrealized_pnl_pct: nil,
    positions: 0,
    left_out: %{value: [], cost: [], unrealized_pnl: []}
  }

  attr(:security, :map, required: true)
  attr(:latest, :map, default: nil)
  attr(:metrics, :map, required: true)
  attr(:holdings, :list, required: true)
  # S40 S3 (#1528, R-024): `Ledger.security_holdings/2`'s total, nil before
  # a security is loaded.
  attr(:total, :map, default: nil)
  attr(:quotes, :list, required: true)
  attr(:classifications, :list, required: true)
  # ADR-0050 §9, §12 (board 03, "Danach"): the former ISINs and the merges
  # the security carries, for the basis line.
  attr(:lineage, :map, default: %{former_isins: [], merged_from: []})
  attr(:thesis_state, :map, required: true)
  attr(:note_editing?, :boolean, default: false)
  # #330 (ADR-0052, pick H3-A): a bond's reading, nil for any other security.
  attr(:bond, :map, default: nil)
  # #1112 (board 02, N7 A): the security's implausible_quote finding, or nil.
  attr(:implausible, :map, default: nil)
  # S28 N9: the note pins of the small chart and their toggle.
  attr(:notes, :list, default: [])
  attr(:show_notes?, :boolean, default: true)

  # #804 (review C7/A8, owner's pick 2026-09-14): the first tab answers "what
  # is this, how does it stand, what do I think about it" — six figures, the
  # price history, the thesis state and the personal note. The master data
  # left for the dialog behind "Edit"; nothing here renders an input until an
  # edit affordance is used (EXPERIENCE.md → progressive-disclosure).
  defp overview_tab_panel(assigns) do
    assigns =
      assigns
      |> assign(:total, assigns.total || @no_total)
      |> assign(:where, holding_places(assigns.holdings))

    ~H"""
    <section
      id="detail-tab-panel-overview"
      role="tabpanel"
      aria-labelledby="detail-tab-overview"
      class="detail-tab-panel detail-tab-panel--overview"
    >
      <%!-- #330 (W1): above the figures it concerns, inside the section
           whose data it describes (UX-DR17). #1112 (board 02, N7 A): one
           note per finding, at most one, since a security on two scales is
           left to that finding. --%>
      <.overview_finding_note security={@security} bond={@bond} implausible={@implausible} />
      <div class="overview-reading">
        <div class="overview-reading__main">
          <dl class="overview-metrics">
            <div class="overview-metric" data-role="overview-latest-price">
              <dt><%= gettext("Latest price") %></dt>
              <dd>
                <%= if @metrics[:latest_price] do %>
                  <%= Format.decimal(@metrics.latest_price, 2) %>
                  <small class="overview-metric__unit"><%= @security.currency_code %></small>
                  <%!-- A stale close says so under the price (issue 789); the
                       marker carries the date, so the sub-line is not doubled. --%>
                  <%= cond do %>
                    <% stale_quote?(@security, @metrics) -> %>
                      <small class="overview-metric__sub">
                        <AppShell.quote_stale date={@metrics.latest_price_date} />
                      </small>
                    <% @metrics[:latest_price_date] -> %>
                      <small class="overview-metric__sub">
                        (<%= Format.date(@metrics.latest_price_date) %>)
                      </small>
                    <% true -> %>
                  <% end %>
                <% else %>
                  —
                <% end %>
              </dd>
            </div>
            <%!-- Signed metrics carry gain/loss colour at every level, not only
                 totals (UX-DR7, issue 637). A change from a stale close is no
                 day change (issue 789). #1201 (board 02 ⑦): the percent form
                 of the Holdings and Trades tabs, signed_pa/1, coloured by the
                 percent as shown (shown_percent_class/1), so +0.004 % reads
                 "0.0%" in body ink, never "0.00 %" in the gain colour. --%>
            <div class="overview-metric" data-role="overview-day-change">
              <dt><%= gettext("Day change") %></dt>
              <%= if stale_close?(@metrics) do %>
                <dd>—</dd>
              <% else %>
                <dd class={shown_percent_class(@metrics[:day_change_pct])}>
                  <%= signed_pa(decimal_for_display(@metrics[:day_change_pct])) %>
                </dd>
              <% end %>
            </div>
            <%!-- The detail's one range vocabulary (H7.3): "1J" in German,
                 as the chart's button and the Quotes tab's basis line. --%>
            <div class="overview-metric" data-role="overview-1y">
              <dt><%= range_label("1Y") %></dt>
              <dd class={shown_percent_class(@metrics[:performance_1y])}>
                <%= signed_pa(decimal_for_display(@metrics[:performance_1y])) %>
                <small class="overview-metric__sub"><%= gettext("price only") %></small>
              </dd>
            </div>
            <div class="overview-metric" data-role="overview-holding">
              <dt><%= gettext("Holding") %></dt>
              <dd>
                <%= if @total.quantity do %>
                  <%= Format.decimal(@total.quantity, 4) %>
                  <small class="overview-metric__unit"><%= gettext("units") %></small>
                  <small class="overview-metric__sub"><%= @where %></small>
                <% else %>
                  —
                <% end %>
              </dd>
            </div>
            <div class="overview-metric" data-role="overview-value">
              <dt><%= gettext("Value") %></dt>
              <dd>
                <%= if @total.value do %>
                  <%= Format.decimal(@total.value, 2) %>
                  <small class="overview-metric__unit"><%= @security.currency_code %></small>
                <% else %>
                  —
                <% end %>
                <%!-- S40 S3 (board 02 A): a partial total names the depots
                     it leaves out, as the „Bestände“ tab's note does. The
                     price is one per security, so a value leaves out every
                     depot or none, and no depot line stands under it
                     (the S40 closing act). --%>
                <small
                  :if={counted_depots?(@total, @total.left_out.value)}
                  class="overview-metric__sub"
                >
                  <%= counted_depots(@total, @total.left_out.value) %>
                </small>
              </dd>
            </div>
            <div class="overview-metric" data-role="overview-unrealised">
              <dt><%= gettext("Unrealised") %></dt>
              <%!-- #1201: the amount at two places, coloured as shown; the
                   sub-line's percent is a coloured span inside the muted
                   line, the phone rows' second-line anatomy. --%>
              <%!-- S40 S3 (board 02 A): the Ledger's total, the depots with a
                   cost; the sub-line names the depots it leaves out where
                   it otherwise says what it is measured against. --%>
              <dd class={shown_class(@total.unrealized_pnl_abs, 2)}>
                <%= signed_decimal_or_dash(@total.unrealized_pnl_abs, 2) %>
                <small class="overview-metric__sub">
                  <%= if @total.unrealized_pnl_pct do %>
                    <span class={percent_figure_class(@total.unrealized_pnl_pct)}><%= signed_pa(
                      decimal_for_display(@total.unrealized_pnl_pct)
                    ) %></span> ·
                  <% end %>
                  <%= if not counted_depots?(@total, @total.left_out.unrealized_pnl) do %>
                    <%= gettext("against average cost") %>
                  <% else %>
                    <%= counted_depots(@total, @total.left_out.unrealized_pnl) %>
                  <% end %>
                </small>
              </dd>
            </div>
          </dl>

          <%!-- #330 (pick H3-A): the bond's block, directly under the six
               figures it is computed beside; nothing for any other class. --%>
          <BondStrip.strip security={@security} bond={@bond} />

          <%!-- The chart of the tab beside it, small and without its toolbar:
               the shape of the history, not a second chart surface. --%>
          <div class="overview-chart">
            <%= if @quotes == [] do %>
              <p class="detail-tab-empty"><%= gettext("No quotes stored yet.") %></p>
            <% else %>
              <SecurityChart.chart
                quotes={@quotes}
                show_transactions?={false}
                notes={@notes}
                show_notes?={@show_notes?}
                currency_code={@security.currency_code}
                aria_label={gettext("Price history")}
                price_axis?={true}
              />
              <%!-- S28 N9 (board 01, marker A): the small chart has no
                   toolbar; its one toggle is the notes'. --%>
              <div :if={@notes != []} class="chart-toggles overview-chart__toggles">
                <button
                  type="button"
                  id="toggle-notes-overview"
                  phx-click="toggle_detail_notes"
                  class={["chart-toggle", @show_notes? && "is-active"]}
                  aria-pressed={to_string(@show_notes?)}
                >
                  <%= gettext("Show notes") %>
                </button>
              </div>
            <% end %>
          </div>

          <.overview_basis_line
            security={@security}
            clauses={overview_clauses(@security, @classifications, @lineage)}
          />
        </div>

        <div class="overview-reading__side">
          <%!-- ADR-0044 §7: the thesis state is a read of the research log,
               derived, never edited here — the log's own tab records it. --%>
          <section class="overview-card" data-role="overview-thesis">
            <div class="overview-card__head">
              <h3><%= gettext("Thesis") %></h3>
              <span class={["badge", "badge--thesis-#{@thesis_state.status}"]}>
                <%= thesis_status_label(@thesis_state.status) %>
              </span>
            </div>
            <%= if @thesis_state.status == :none do %>
              <p class="detail-tab-empty"><%= gettext("No thesis recorded yet.") %></p>
            <% else %>
              <p class="overview-card__text"><%= @thesis_state.thesis %></p>
              <p class="overview-card__meta">
                <%= gettext("As of %{date}", date: Format.date(@thesis_state.as_of)) %>
              </p>
            <% end %>
            <button
              type="button"
              id="overview-thesis-open"
              class="button-ghost"
              phx-click="select_detail_tab"
              phx-value-tab="research"
            >
              <%= gettext("Research log") %>
            </button>
          </section>

          <section class="overview-card" data-role="overview-note">
            <div class="overview-card__head">
              <h3><%= gettext("Note") %></h3>
              <button
                :if={not @note_editing?}
                type="button"
                id="overview-note-edit"
                class="button-ghost"
                phx-click="edit_detail_note"
                aria-label={
                  if @security.note in [nil, ""],
                    do: gettext("Add a note"),
                    else: gettext("Edit the note")
                }
              >
                <%= if @security.note in [nil, ""],
                  do: gettext("Add"),
                  else: gettext("Edit") %>
              </button>
            </div>
            <%= if @note_editing? do %>
              <form
                id="overview-notes-form"
                phx-submit="save_detail_note"
                class="overview-notes"
                aria-label={gettext("Note")}
              >
                <label class="visually-hidden" for="overview-notes-input">
                  <%= gettext("Note") %>
                </label>
                <textarea
                  id="overview-notes-input"
                  name="security[note]"
                  rows="3"
                  placeholder={gettext("Add a personal note for this security…")}
                ><%= @security.note %></textarea>
                <div class="overview-notes__foot">
                  <button
                    type="button"
                    id="overview-note-cancel"
                    class="button-ghost"
                    phx-click="cancel_detail_note"
                  >
                    <%= gettext("Cancel") %>
                  </button>
                  <button type="submit" class="button-primary"><%= gettext("Save") %></button>
                </div>
              </form>
            <% else %>
              <%= if @security.note in [nil, ""] do %>
                <p class="detail-tab-empty"><%= gettext("No personal note yet.") %></p>
              <% else %>
                <p class="overview-card__text"><%= @security.note %></p>
              <% end %>
            <% end %>
          </section>
        </div>
      </div>
    </section>
    """
  end

  # The S40 closing act: a figure names the depots it leaves out only where
  # a price is known; with none, it is no partial total, and the
  # „Bestände“ tab's note says why. A priced security no depot of which has
  # a cost keeps its „0 of n depots“ under „Unrealisiert“ (DESIGN.md, the
  # amendment of 2026-12-12).
  defp counted_depots?(%{positions: positions, left_out: %{value: unpriced}}, left_out),
    do: left_out != [] and length(unpriced) < positions

  # S40 S3 (board 02 A): "1 of 2 depots, without Depot Süd", the Overview
  # tile's form of the „Bestände“ note.
  defp counted_depots(total, left_out) do
    ngettext(
      "%{counted} of %{count} depot, without %{names}",
      "%{counted} of %{count} depots, without %{names}",
      total.positions,
      counted: total.positions - length(left_out),
      names: left_out_names(left_out)
    )
  end

  # The depots a total leaves out, by name; more than three read as three
  # names and the rest counted (Sprint 40 plan D-4).
  defp left_out_names(rows) do
    names = Enum.map(rows, &((&1.depot && &1.depot.name) || "—"))

    case Enum.split(names, 3) do
      {shown, []} ->
        Enum.join(shown, ", ")

      {shown, rest} ->
        ngettext("%{names} and %{count} more", "%{names} and %{count} more", length(rest),
          names: Enum.join(shown, ", ")
        )
    end
  end

  defp holding_places([%{depot: %{name: name}}]), do: name

  defp holding_places(holdings) do
    count = holdings |> Enum.map(& &1.depot) |> Enum.reject(&is_nil/1) |> Enum.uniq() |> length()
    ngettext("%{count} depot", "%{count} depots", count, count: count)
  end

  attr(:security, Security, required: true)
  attr(:clauses, :list, required: true)

  # The basis line's clauses joined by " · ", written on one template line so
  # no template whitespace lands between them; a merge clause carries its
  # date as a link (Sprint 17 V1, G2-A ⑤).
  defp overview_basis_line(assigns) do
    ~H"""
    <p
      :if={@clauses != [] or @security.is_retired}
      class="summary-basis"
      data-role="overview-basis"
    >
      <%!-- One inline span for the sentence: the line is a flex row, and a
           link inside a clause would otherwise split it into flex items
           (closing act γ D5). --%>
      <span :if={@clauses != []} class="summary-basis__text"><%= for {clause, index} <- Enum.with_index(@clauses) do %><%= if index > 0, do: " · " %><.basis_clause clause={clause} /><% end %></span>
      <span :if={@security.is_retired} class="badge badge--retired">
        <%= gettext("Retired") %>
      </span>
    </p>
    """
  end

  attr(:clause, :any, required: true)

  defp basis_clause(%{clause: {:merge, _merge, _segments}} = assigns) do
    ~H"""
    <%= for segment <- elem(@clause, 2) do %><%= if segment == :date do %><.link navigate={"/portfolios?merge=#{elem(@clause, 1).merge_record_id}#merge-records"} data-role="overview-merge-link" class="merge-date-link"><%= Format.date(elem(@clause, 1).merged_on) %></.link><% else %><%= segment %><% end %><% end %>
    """
  end

  defp basis_clause(assigns) do
    ~H"""
    <%= @clause %>
    """
  end

  # The reading surface's basis line: where the quotes come from, what the
  # security is, where it is classified, and the identifier the header does
  # not carry. Every value reads as a word (#785), never as a stored constant.
  defp overview_clauses(security, classifications, lineage) do
    [
      feed_clause(security),
      latest_feed_clause(security),
      class_clause(security),
      classification_clause(classifications),
      security.wkn && security.wkn != "" && gettext("WKN %{wkn}", wkn: security.wkn),
      security.exchange_code && security.exchange_code != "" &&
        gettext("Exchange %{code}", code: security.exchange_code)
    ]
    |> Enum.filter(&is_binary/1)
    |> Kernel.++(lineage_clauses(lineage))
  end

  # ADR-0029 §3, ADR-0050 §9, §12 (board 03, "Danach"): where the numbers
  # come from also means which ISINs lead here and what was merged in. The
  # merged source is named with the ISIN it carried then, because after an
  # adopted ISIN the survivor carries it itself.
  # Placeholders no translation and no stored name can carry.
  @date_marker "\u0000date\u0000"
  @name_marker "\u0000name\u0000"

  defp lineage_clauses(%{former_isins: aliases, merged_from: merges}) do
    Enum.map(aliases, fn alias_row ->
      gettext("former ISIN %{isin} (until %{date})",
        isin: alias_row.former_isin,
        date: Format.date(alias_row.changed_on)
      )
    end) ++
      Enum.map(merges, fn merge ->
        # The translated clause is split around its date before the stored
        # name is put in, so the name never takes part in the split.
        text =
          case merge.source_isin do
            nil ->
              gettext("merged on %{date} from “%{name}”", date: @date_marker, name: @name_marker)

            isin ->
              gettext("merged on %{date} from “%{name}” (then %{isin})",
                date: @date_marker,
                name: @name_marker,
                isin: isin
              )
          end

        segments =
          text
          |> String.split(@date_marker)
          |> Enum.map(&String.replace(&1, @name_marker, merge.source_name || ""))
          |> Enum.intersperse(:date)

        {:merge, merge, segments}
      end)
  end

  defp feed_clause(%Security{feed: feed}) when feed not in [nil, ""],
    do: gettext("Quotes: %{feed}", feed: Feeds.label(feed))

  defp feed_clause(_security), do: nil

  # The feed that actually delivered the newest close, named only when it is
  # not the configured one — otherwise the line would repeat itself.
  defp latest_feed_clause(%Security{feed: feed, latest_feed: latest})
       when latest not in [nil, ""] and latest != feed,
       do: gettext("Last quote from %{feed}", feed: Feeds.label(latest))

  defp latest_feed_clause(_security), do: nil

  defp class_clause(security) do
    case Security.effective_asset_class(security) do
      nil -> nil
      code -> gettext("Asset class %{label}", label: AssetClasses.label(code))
    end
  end

  # Only a tree the operator built says something the line does not already
  # carry: the built-in asset-class and currency trees derive themselves from
  # the security's own data, which the clause beside this one already states.
  defp classification_clause(classifications) do
    classifications
    |> Enum.filter(& &1.editable)
    |> Enum.find_value(fn entry ->
      case Enum.find(entry.categories, fn {category, _depth} ->
             category.id == entry.selected_category_id
           end) do
        {category, _depth} -> "#{entry.classification.name} → #{category.name}"
        nil -> nil
      end
    end)
  end

  attr(:transactions, :list, required: true)

  defp transactions_tab_panel(assigns) do
    assigns = assign(assigns, :rows, Enum.reverse(assigns.transactions))

    ~H"""
    <section
      id="detail-tab-panel-transactions"
      role="tabpanel"
      class="detail-tab-panel detail-tab-panel--transactions"
    >
      <%= if @rows == [] do %>
        <p class="detail-tab-empty">
          <%= gettext("No transactions for this security yet.") %>
        </p>
      <% else %>
        <div class="data-table-wrap">
          <table class="data-table detail-transactions-table">
            <thead>
              <tr>
                <th><%= gettext("Date") %></th>
                <th><%= gettext("Type") %></th>
                <th class="num"><%= gettext("Quantity") %></th>
                <th class="num"><%= gettext("Price") %></th>
                <th class="num"><%= gettext("Fees") %></th>
                <th class="num"><%= gettext("Taxes") %></th>
                <th class="num"><%= gettext("Gross") %></th>
                <th><%= gettext("Depot") %></th>
                <th><%= gettext("Notes") %></th>
              </tr>
            </thead>
            <tbody>
              <%= for tx <- @rows do %>
                <tr class={"tx-row tx-row--#{tx.type}"} data-tx-id={tx.id}>
                  <td><%= Format.date(tx.date) %></td>
                  <td>
                    <span class={"badge tx-badge tx-badge--#{tx.type}"}>
                      <%= tx_type_label(tx.type) %>
                    </span>
                  </td>
                  <%= if tx.type == "split" do %>
                    <%!-- A split has no money legs: the quantity column
                          carries the ratio, the money columns stay empty
                          instead of rendering "— EUR" / 0.00 clutter (E17
                          review, finding 7). --%>
                    <td class="num" data-role="split-ratio"><%= split_ratio_label(tx) %></td>
                    <td class="num">—</td>
                    <td class="num">—</td>
                    <td class="num">—</td>
                    <td class="num">—</td>
                  <% else %>
                    <td class="num"><%= Format.decimal(tx.quantity, 4) %></td>
                    <%!-- The history's stored-digits rule (R10c, amended
                         2026-10-07): every stored digit up to four places,
                         so one booking reads the same here and there. Its
                         currency rule too (#1148, pick N11 A): a dash
                         carries no suffix. --%>
                    <td class="num" data-role="price">
                      <%= PortfolixirWeb.TransactionManagementLive.stored_figure(tx.price) %>
                      <small :if={tx.price}><%= tx.currency_code %></small>
                    </td>
                    <%!-- #1213 (board 09, N9 variant A): a cross-currency
                         row names each figure's currency — the fees and
                         taxes the cash account's, the gross its own — and a
                         same-currency row stays bare, its Preis naming the
                         one currency all its figures are in. --%>
                    <td class="num" data-role="fees">
                      <%= Format.decimal(tx.fees, 2) %><small :if={cross_currency_figure?(tx, tx.fees)}><%= tx.cash_account.currency_code %></small>
                    </td>
                    <td class="num" data-role="taxes">
                      <%= Format.decimal(tx.taxes, 2) %><small :if={cross_currency_figure?(tx, tx.taxes)}><%= tx.cash_account.currency_code %></small>
                    </td>
                    <td class="num" data-role="gross">
                      <%= Format.decimal(tx_gross(tx), 2) %><small :if={cross_currency_figure?(tx, tx_gross(tx))}><%= tx_gross_currency(tx) %></small>
                    </td>
                  <% end %>
                  <td><%= depot_name(tx) %></td>
                  <td><%= tx.notes %></td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
      <% end %>
    </section>
    """
  end

  attr(:trades, :map, required: true)
  attr(:currency_code, :string, default: nil)
  # Sprint 26 V3: "After the sale", under the closed trades.
  slot(:inner_block)

  defp trades_tab_panel(assigns) do
    assigns =
      update(assigns, :trades, fn trades ->
        %{
          trades
          | closed_trades: Enum.map(trades.closed_trades, &Map.put(&1, :third, third_case(&1)))
        }
      end)

    ~H"""
    <section
      id="detail-tab-panel-trades"
      role="tabpanel"
      class="detail-tab-panel detail-tab-panel--trades"
    >
      <%!-- #1029 (board N1): a sell of delivered-in shares is no trade, but
           it is something to say — the note below says it, so the empty
           sentence is kept for a security with no trade and no such sell. --%>
      <%= if @trades.open_lots == [] and @trades.closed_trades == [] and @trades.orphan_sells == [] do %>
        <p class="detail-tab-empty">
          <%= gettext("No matched trades yet — record some buys and sells first.") %>
        </p>
      <% end %>

      <%= if @trades.open_lots != [] do %>
        <h3 class="detail-section-title"><%= gettext("Open positions (FIFO)") %></h3>
        <%!-- ADR-0033: lots carry the same decomposition as the holdings —
             the committed copy sits behind the ⓘ tooltip. --%>
        <details class="metric-tooltip metric-tooltip--inline metric-tooltip--labelled" data-role="lot-decomposition-info">
          <summary aria-label={gettext("About price and currency return")}>ⓘ <%= gettext("Price & currency return") %></summary>
          <p role="tooltip">
            <%= gettext(
              "Price return — the change of the security's own price, converted at today's rate. Currency return — the effect of the exchange rate on the amount originally invested. Together they equal the position's total gain or loss in EUR. A dash marks a lot whose decomposition cannot be derived from the recorded data."
            ) %>
          </p>
        </details>
        <div class="data-table-wrap">
          <table class="data-table detail-trades-table">
            <thead>
              <tr>
                <th><%= gettext("Open date") %></th>
                <th class="num"><%= gettext("Quantity") %></th>
                <th class="num"><%= gettext("Avg buy") %></th>
                <th class="num"><%= gettext("Latest") %></th>
                <th class="num"><%= gettext("Unrealised P&L") %></th>
                <th class="num">%</th>
                <th class="num"><%= gettext("Price return") %></th>
                <th class="num"><%= gettext("Currency return") %></th>
                <th class="num"><%= gettext("Total (base)") %></th>
              </tr>
            </thead>
            <tbody>
              <%!-- #1060 (Sprint 19 U2, board ux-design-2026-10-04/04-trades):
                   the tab's dates go through Format.date and both "%"
                   columns through signed_pa/1, one decimal with the sign
                   glued on — the form of its p. a. column and phone rows.
                   Every signed cell takes its colour from the figure it
                   shows (shown_class/2, shown_percent_class/1). --%>
              <%= for lot <- @trades.open_lots do %>
                <tr>
                  <td><%= Format.date(lot.open_date) %></td>
                  <td class="num"><%= Format.decimal(lot.quantity, 4) %></td>
                  <%!-- The security-currency basis (ADR-0033): comparable to
                       the Latest column; a dash means no native leg is
                       derivable from the recorded booking. --%>
                  <td class="num" data-role="lot-buy-price-native">
                    <%= if lot.buy_price_native do %>
                      <%= Format.decimal(lot.buy_price_native, 2) %>
                    <% else %>
                      —
                    <% end %>
                  </td>
                  <%!-- #1369 (board ux-design-2026-11-02-sprint23/02-money
                       ①b): a lot of a security without a quote is priced
                       at its last own trade price, the holdings' rule, and
                       says so under the figure, as the Bestände row does. --%>
                  <td class="num" data-role="lot-latest-price">
                    <%= if lot.latest_price do %>
                      <%= Format.decimal(lot.latest_price, 2) %>
                      <small :if={lot.price_source == :trade and lot.price_date} class="cell-note">
                        <%= gettext("Trade price · %{date}", date: Format.date(lot.price_date)) %>
                      </small>
                    <% else %>
                      —
                    <% end %>
                  </td>
                  <td class={["num", shown_class(lot.unrealized_pnl_abs, 2)]}>
                    <%= signed_decimal_or_dash(lot.unrealized_pnl_abs, 2) %>
                  </td>
                  <%!-- #1142 (board 02): a lot on no cost (a buy at
                       0.00) has no return — the reason dash, not "0.0%". --%>
                  <.no_return_cell :if={return_absent?(lot.unrealized_pnl_abs, lot.unrealized_pnl_pct)} />
                  <td
                    :if={not return_absent?(lot.unrealized_pnl_abs, lot.unrealized_pnl_pct)}
                    class={["num", shown_percent_class(lot.unrealized_pnl_pct)]}
                  >
                    <%= signed_pa(decimal_for_display(lot.unrealized_pnl_pct)) %>
                  </td>
                  <td class={["num", shown_class(lot.price_return_abs, 2)]} data-role="price-return">
                    <%= signed_decimal_or_dash(lot.price_return_abs, 2) %>
                  </td>
                  <td class={["num", shown_class(lot.currency_return_abs, 2)]} data-role="currency-return">
                    <%= signed_decimal_or_dash(lot.currency_return_abs, 2) %>
                  </td>
                  <td
                    class={["num", shown_class(lot.total_return_base_abs, 2)]}
                    data-role="total-return-base"
                    title={undecomposed_hint(lot)}
                  >
                    <%= signed_decimal_or_dash(lot.total_return_base_abs, 2) %>
                    <small :if={lot.decomposed}><%= lot.base_currency %></small>
                  </td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
      <% end %>

      <%= if @trades.closed_trades != [] or @trades.orphan_sells != [] do %>
        <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ①): the list's
             rules sit in the ⓘ beside its heading, as on Cash flow's
             facet; its depots and gross/net clauses stay as the basis line
             under the list (②). --%>
        <div class="section-title">
          <h3 class="detail-section-title"><%= gettext("Closed trades (FIFO)") %></h3>
          <AppShell.section_info>
            <:line><%= gettext("Deliveries open no lot") %></:line>
            <:line><%= gettext("p. a. only from 365 days of holding and only where a rate solves the flows") %></:line>
          </AppShell.section_info>
        </div>

        <%!-- #1198 (board 09, pick N8 A; the ADR-0015 amendment of
             2026-10-09, point 3): a closed trade a lot of which has no
             leg in the sale's currency stays a row, its cost and result the
             reason dash; this attention note leads the section, as the
             unmatched-sells note does, one sentence per lot that lacks its
             leg, each with its remedy. It clamps (I1, board
             ux-design-2026-11-03-sprint23-i1 ③); its "Remedy: …" says where
             the remedy acts and stays in its text (Sprint 22's exception). --%>
        <AppShell.data_note
          :if={unavailable_lots(@trades.closed_trades) != []}
          severity={:attention}
          id="detail-closed-trades-unavailable"
          clamp
          data-role="trades-unavailable"
        >
          <span :for={{trade, [lot | _] = lots} <- unavailable_lots(@trades.closed_trades)}>
            <%!-- Point 3's third currency (#1198): a sale or a lot priced
                 in neither the security's nor its account's currency has no
                 rate to fetch; its remedy is the booking itself. --%>
            <%= case trade.third do %>
              <% :sale -> %>
                <%= gettext(
                  "1 trade not convertible: the sale of %{date} is priced in a currency that is neither the security's nor its account's (%{currency}); the trade's cost and result are missing, and it counts in no total. Remedy: correct the stored booking's currency or amounts.",
                  date: Format.date(trade.close_date),
                  currency: trade.currency_code
                ) %>
              <% {:lots, third_lots} -> %>
                <%= ngettext(
                  "1 trade not convertible: the buy of %{lot_dates} is priced in a currency that is neither the security's nor its account's (%{currency}); the trade's cost and result are missing, and it counts in no total. Remedy: correct the stored booking's currency or amounts.",
                  "1 trade not convertible: %{count} buys it closes, of %{lot_dates}, are priced in a currency that is neither the security's nor its account's (%{currency}); the trade's cost and result are missing, and it counts in no total. Remedy: correct the stored bookings' currency or amounts.",
                  length(third_lots),
                  lot_dates: lot_dates(third_lots),
                  currency: third_lot_currency(third_lots)
                ) %>
              <% {:other, other_lots} -> %>
                <%!-- #1310: no leg of the buy can be in the sale's currency,
                     so no rate is the remedy. --%>
                <%= ngettext(
                  "1 trade not convertible: the buy of %{lot_dates} was paid in another currency than the sale's (%{currency}), and none of its stored figures can be in %{currency}; the trade's cost and result are missing, and it counts in no total. Remedy: correct the stored bookings' currency or amounts.",
                  "1 trade not convertible: %{count} buys it closes, of %{lot_dates}, were paid in another currency than the sale's (%{currency}), and none of their stored figures can be in %{currency}; the trade's cost and result are missing, and it counts in no total. Remedy: correct the stored bookings' currency or amounts.",
                  length(other_lots),
                  lot_dates: lot_dates(other_lots),
                  currency: trade.currency_code
                ) %>
              <% {:zero, zero_lots} -> %>
                <%!-- #1311: the rate backfill does not complete a zero
                     amount, so no rate is the remedy either. --%>
                <%= ngettext(
                  "1 trade not convertible: the buy of %{lot_dates} has an amount of zero and no figure in %{currency}, the sale's currency, which the rate backfill does not complete; the trade's cost and result are missing, and it counts in no total. Remedy: enter the buy's figures in %{currency} on the booking by hand.",
                  "1 trade not convertible: %{count} buys it closes, of %{lot_dates}, have an amount of zero and no figure in %{currency}, the sale's currency, which the rate backfill does not complete; the trade's cost and result are missing, and it counts in no total. Remedy: enter the buys' figures in %{currency} on the bookings by hand.",
                  length(zero_lots),
                  lot_dates: lot_dates(zero_lots),
                  currency: trade.currency_code
                ) %>
              <% nil -> %>
            <% end %>
            <%!-- #1365's line (Sprint 23, Lane I): a trade blocked by two
                 causes no rate fixes names the lots of the second too, each
                 with its own remedy — a buy paid in another currency, then
                 a buy of zero amount, in the matcher's order. --%>
            <%= if beside_lots(trade, lots, :other_account_currency) != [] do %>
              <%= ngettext(
                "Beside it, the buy of %{lot_dates} was paid in another currency than the sale's (%{currency}), and none of its stored figures can be in %{currency}. Remedy: correct the stored booking's currency or amounts.",
                "Beside it, %{count} buys it closes, of %{lot_dates}, were paid in another currency than the sale's (%{currency}), and none of their stored figures can be in %{currency}. Remedy: correct the stored bookings' currency or amounts.",
                length(beside_lots(trade, lots, :other_account_currency)),
                lot_dates: lot_dates(beside_lots(trade, lots, :other_account_currency)),
                currency: trade.currency_code || @currency_code
              ) %>
            <% end %>
            <%= if beside_lots(trade, lots, :zero_amount) != [] do %>
              <%= ngettext(
                "Beside it, the buy of %{lot_dates} has an amount of zero and no figure in %{currency}, the sale's currency, which the rate backfill does not complete. Remedy: enter the buy's figures in %{currency} on the booking by hand.",
                "Beside it, %{count} buys it closes, of %{lot_dates}, have an amount of zero and no figure in %{currency}, the sale's currency, which the rate backfill does not complete. Remedy: enter the buys' figures in %{currency} on the bookings by hand.",
                length(beside_lots(trade, lots, :zero_amount)),
                lot_dates: lot_dates(beside_lots(trade, lots, :zero_amount)),
                currency: trade.currency_code || @currency_code
              ) %>
            <% end %>
            <%!-- #1310 (the closing act): a trade blocked by another lot
                 that also closes a lot without its leg names that lot too,
                 with the rate remedy. --%>
            <%= if trade.third != nil and legless_beside(lots) != [] do %>
              <%= ngettext(
                "Beside it, the buy of %{lot_dates} has no figure in %{currency}, the sale's currency. Remedy: a rate for %{lot_dates} — “Backfill historical rates” on Cash flow → “Trades” stores it and derives the figure from it — or the figure in %{currency} on the booking.",
                "Beside it, %{count} buys it closes, of %{lot_dates}, have no figure in %{currency}, the sale's currency. Remedy: the rates for %{lot_dates} — “Backfill historical rates” on Cash flow → “Trades” stores them and derives the figures from them — or the figures in %{currency} on the bookings.",
                length(legless_beside(lots)),
                lot_dates: lot_dates(legless_beside(lots)),
                currency: trade.currency_code || @currency_code
              ) %>
            <% end %>
            <%= if trade.third == nil do %>
            <%= if lots == [lot] do %>
              <%= ngettext(
                "%{count} trade not convertible: the buy of %{lot_date} is booked in %{lot_currency} and has no figure in %{currency}, the sale's currency; the trade's cost and result are missing, and it counts in no total. Remedy: a rate for %{lot_date} — “Backfill historical rates” on Cash flow → “Trades” stores it and derives the figure from it — or the figure in %{currency} on the booking.",
                "%{count} trades not convertible: the buy of %{lot_date} is booked in %{lot_currency} and has no figure in %{currency}, the sale's currency; the trades' cost and result are missing, and they count in no total. Remedy: a rate for %{lot_date} — “Backfill historical rates” on Cash flow → “Trades” stores it and derives the figure from it — or the figure in %{currency} on the booking.",
                1,
                lot_date: Format.date(lot.open_date),
                lot_currency: lot.currency_code,
                currency: trade.currency_code || @currency_code
              ) %>
            <% else %>
              <%!-- One sentence per trade, the count its lots that lack the
                   leg; lots of one day ask for one rate (the closing act). --%>
              <%= if one_lot_date?(lots) do %>
              <%= ngettext(
                "1 trade not convertible: %{count} buy it closes, of %{lot_dates}, has no figure in %{currency}, the sale's currency; the trade's cost and result are missing, and it counts in no total. Remedy: a rate for that date — “Backfill historical rates” on Cash flow → “Trades” stores it and derives the figures from it — or the figures in %{currency} on the bookings.",
                "1 trade not convertible: %{count} buys it closes, of %{lot_dates}, have no figure in %{currency}, the sale's currency; the trade's cost and result are missing, and it counts in no total. Remedy: a rate for that date — “Backfill historical rates” on Cash flow → “Trades” stores it and derives the figures from it — or the figures in %{currency} on the bookings.",
                length(lots),
                lot_dates: lot_dates(lots),
                currency: trade.currency_code || @currency_code
              ) %>
              <% else %>
              <%= ngettext(
                "1 trade not convertible: %{count} buy it closes, of %{lot_dates}, has no figure in %{currency}, the sale's currency; the trade's cost and result are missing, and it counts in no total. Remedy: a rate for each of those dates — “Backfill historical rates” on Cash flow → “Trades” stores them and derives the figures from them — or the figures in %{currency} on the bookings.",
                "1 trade not convertible: %{count} buys it closes, of %{lot_dates}, have no figure in %{currency}, the sale's currency; the trade's cost and result are missing, and it counts in no total. Remedy: a rate for each of those dates — “Backfill historical rates” on Cash flow → “Trades” stores them and derives the figures from them — or the figures in %{currency} on the bookings.",
                length(lots),
                lot_dates: lot_dates(lots),
                currency: trade.currency_code || @currency_code
              ) %>
              <% end %>
            <% end %>
            <% end %>
          </span>
        </AppShell.data_note>

        <%!-- #1029 (board H1 pin 3; UX-DR25): the sells the matcher could
             not pair with a buy lead the section where their quantity is
             missing — the facet's note, in the tab. The security is the
             page's own, so each sell is date · unmatched quantity, newest
             first. No remedy control (UX-DR25 clause 3): nothing on the
             page can supply the missing buy; the basis line states the
             limit (UX-DR26). It names rows left out of the trades, so it
             clamps and keeps its count first; the sells' list sits in its
             actions, below the cut (I1, as on Cash flow's facet). --%>
        <AppShell.data_note
          :if={@trades.orphan_sells != []}
          severity={:attention}
          id="detail-closed-trades-note"
          clamp
          data-role="trades-unmatched"
        >
          <%= ngettext(
            "%{count} sale has no matched buy for all or part of its quantity (shares from an inbound delivery, for example): that quantity is not included in any closed trade.",
            "%{count} sales have no matched buy for all or part of their quantity (shares from inbound deliveries, for example): that quantity is not included in any closed trade.",
            length(@trades.orphan_sells)
          ) %>
          <:actions>
          <details class="perf-table-disclosure" data-role="trades-unmatched-list">
            <summary class="disclosure-summary">
              <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
              <%= ngettext("The sale", "The %{count} sales", length(@trades.orphan_sells)) %>
            </summary>
            <ul class="excluded-list">
              <li :for={sell <- Enum.sort_by(@trades.orphan_sells, & &1.date, {:desc, Date})}>
                <span class="num"><%= Format.date(sell.date) %></span>
                <%!-- #1074: one unit is a unit (U1's count rule). --%>
                <span class="num"><%= units(sell.quantity) %></span>
              </li>
            </ul>
          </details>
          </:actions>
        </AppShell.data_note>

        <%!-- #1029 (board H1 rule ④): the wrapper carries an id so the phone
             width can give the table way to the rows below (UX-DR27). --%>
        <div
          :if={@trades.closed_trades != []}
          id="detail-closed-trades-table-wrap"
          class="data-table-wrap"
        >
          <table id="detail-closed-trades-table" class="data-table detail-trades-table">
            <thead>
              <tr>
                <th><%= gettext("Opened") %></th>
                <th><%= gettext("Closed") %></th>
                <th class="num"><%= gettext("Quantity") %></th>
                <th class="num"><%= gettext("Avg buy") %></th>
                <th class="num"><%= gettext("Avg sell") %></th>
                <th class="num"><%= gettext("Days") %></th>
                <%!-- #1029 (board H1 pin 1): directly left of the result,
                     with "Days", the threshold it is judged by, beside it.
                     No ⓘ in the header: the wrapper's own scroller would
                     clip it; the reason rides each dash instead. "p. a."
                     carries a no-break space here, in the phone row and in
                     the basis line, so it never breaks across lines (board
                     ux-review-2026-10-03/01-contribution-repairs, R6). --%>
                <th class="num"><%= gettext("p.\u00A0a.") %></th>
                <th class="num"><%= gettext("Realised P&L") %></th>
                <th class="num">%</th>
              </tr>
            </thead>
            <tbody>
              <%= for trade <- @trades.closed_trades do %>
                <tr>
                  <td><%= Format.date(trade.open_date) %></td>
                  <td><%= Format.date(trade.close_date) %></td>
                  <td class="num"><%= Format.decimal(trade.quantity, 4) %></td>
                  <.unconvertible_cell
                    :if={trade.unavailable_reason}
                    trade={trade}
                    currency_code={@currency_code}
                  />
                  <td :if={is_nil(trade.unavailable_reason)} class="num">
                    <%= Format.decimal(trade.avg_buy_price, 2) %>
                  </td>
                  <td class="num"><%= Format.decimal(trade.avg_sell_price, 2) %></td>
                  <td class="num"><%= trade.holding_period_days %></td>
                  <%!-- The annualized return of the trade-currency percent
                       beside it (Ledger.TradeReturn), signed like every
                       figure of this table; under 365 days of holding, or
                       with no rate, a muted dash whose reason is the cell's
                       title and a sentence for the screen reader. --%>
                  <%= if trade.unavailable_reason do %>
                    <%!-- #1198 (N8 A): p. a., the result and "%" are the
                         reason dash too; Ø Verkauf, Tage and Stückzahl stay. --%>
                    <.unconvertible_cell trade={trade} currency_code={@currency_code} />
                    <.unconvertible_cell trade={trade} currency_code={@currency_code} />
                    <.unconvertible_cell trade={trade} currency_code={@currency_code} />
                  <% else %>
                    <td
                      :if={trade.annualized_return}
                      class={["num", "trade-pa", shown_percent_class(trade.annualized_return)]}
                    >
                      <%= signed_pa(trade.annualized_return) %>
                    </td>
                    <td
                      :if={is_nil(trade.annualized_return)}
                      class="num trade-pa trade-pa--na"
                      title={pa_absent_title(trade.annualized_return_reason)}
                    >
                      <span aria-hidden="true">—</span><span class="visually-hidden"><%= pa_absent_sentence(
                        trade.annualized_return_reason
                      ) %></span>
                    </td>
                    <%!-- #1213 (board 09, N9 A): the trade's currency at every
                         width, as the phone row names it; two trades of one
                         security can be in two currencies. --%>
                    <td class={["num", shown_class(trade.realized_pnl_abs, 2)]}>
                      <%!-- #1321: a text space before the suffix, as #1125
                           gave Wealth's cells, so the cell reads "98.00 EUR". --%>
                      <%= signed_decimal_or_dash(trade.realized_pnl_abs, 2) %><%= if trade.realized_pnl_abs, do: " " %><small :if={trade.realized_pnl_abs} class="value-suffix"><%= trade.currency_code || @currency_code %></small>
                    </td>
                    <%!-- #1142 (board 02): a trade on no cost has no
                         return — the reason dash, not "0.0%". --%>
                    <.no_return_cell :if={is_nil(trade.realized_pnl_pct)} />
                    <td
                      :if={trade.realized_pnl_pct}
                      class={["num", shown_percent_class(trade.realized_pnl_pct)]}
                    >
                      <%= signed_pa(decimal_for_display(trade.realized_pnl_pct)) %>
                    </td>
                  <% end %>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>

        <%!-- UX-DR27 (board H1 rule ④): under 560 px the closed trades give
             way to two-line rows — the facet's trades row without the name,
             which the page already says. Opened → closed over quantity ·
             days; the result over the period return and, from 365 days, the
             p. a. figure. Avg buy and avg sell stay on the table, as cost
             and proceeds do on the facet; a shorter trade shows no dash, the
             basis line says why. --%>
        <ul
          :if={@trades.closed_trades != []}
          id="detail-closed-trades-phone-rows"
          class="phone-rows"
          aria-label={gettext("Closed trades")}
        >
          <li :for={trade <- @trades.closed_trades} class="phone-row" data-role="phone-row">
            <span class="phone-row__body">
              <span class="phone-row__name">
                <%= Format.date(trade.open_date) %> → <%= Format.date(trade.close_date) %>
              </span>
              <span class="phone-row__ids">
                <%= PrivacyMode.html(units(trade.quantity)) %> · <%= ngettext(
                  "%{count} day",
                  "%{count} days",
                  trade.holding_period_days
                ) %>
              </span>
            </span>
            <%!-- #1198 (N8 A): at 390 px the unavailable trade says so in
                 the result slot, "not convertible" under a muted dash. --%>
            <span :if={trade.unavailable_reason} class="phone-row__figures">
              <span class="phone-row__figure trade-pa--na" data-role="trade-unconvertible">
                <span aria-hidden="true">—</span>
              </span>
              <span class="phone-row__figure2"><%= gettext("not convertible") %></span>
              <span class="visually-hidden"><%= unconvertible_sentence(trade, @currency_code) %></span>
            </span>
            <span :if={is_nil(trade.unavailable_reason)} class="phone-row__figures">
              <span class={["phone-row__figure", shown_class(trade.realized_pnl_abs, 2)]}>
                <%= signed_decimal_or_dash(trade.realized_pnl_abs, 2) %> <small class="value-suffix"><%= trade.currency_code || @currency_code %></small>
              </span>
              <%!-- #1142 (board 02): at 390 px a trade on no cost says so on
                   the row, in words, where "0.0%" stood: "— no cost basis",
                   the dash aria-hidden. --%>
              <span :if={is_nil(trade.realized_pnl_pct)} class="phone-row__figure2"><span data-role="return-absent"><span aria-hidden="true">—</span> <%= gettext(
                    "no cost basis"
                  ) %></span></span>
              <span :if={trade.realized_pnl_pct} class="phone-row__figure2">
                <span class={percent_figure_class(trade.realized_pnl_pct)}><%= signed_pa(
                  trade.realized_pnl_pct
                ) %></span><%= if trade.annualized_return do %> · <span class={
                  percent_figure_class(trade.annualized_return)
                }><%= signed_pa(trade.annualized_return) %></span> <%= gettext("p.\u00A0a.") %><% end %>
              </span>
              <%!-- #1089 at every width (the PR γ closing act): the table
                   dash's reason, for the screen reader, so the phone row
                   says why it has no p. a. as the table row does; the basis
                   line says it on the screen. A trade on no cost names its
                   one reason (#1142, board 02). --%>
              <span
                :if={is_nil(trade.annualized_return)}
                class="visually-hidden"
                data-role="pa-absent"
              ><%= if trade.realized_pnl_pct,
                do: pa_absent_sentence(trade.annualized_return_reason),
                else: no_return_sentence() %></span>
            </span>
          </li>
        </ul>

        <%!-- #1029 (board H1 pin 4; UX-DR26): the list's basis in the
             pane's own basis voice — whenever the table or the note
             renders, because it is the limit the note points to. It names
             both limits of p. a., as the facet's line does (#1089, the
             Sprint 19 U2 review): the phone row of a long trade with no
             rate shows its period return alone, and this line says why. I1
             (board ux-design-2026-11-03-sprint23-i1 ②): the line keeps its
             depots and its gross/net clauses, one msgid each; the two rules
             sit in the heading's ⓘ. --%>
        <p id="detail-closed-trades-basis" class="detail-tab-hint" data-role="trades-basis">
          <%= gettext("Across every depot") %> · <%= gettext(
            "fees and taxes in the realised P&L, not in avg buy and avg sell"
          ) %> · <%= gettext("income received while a trade was open not included") %>
        </p>
      <% end %>
      <%= render_slot(@inner_block) %>
    </section>
    """
  end

  # #1029: a trade's percent with its sign and one decimal, the percent sign
  # glued on — the Overview card's form of the same figure (DESIGN.md →
  # Amendment 2026-10-01 — Trades). Since #1060 both "%" columns of the tab
  # use it too.
  defp signed_pa(%Decimal{} = fraction), do: Format.signed_percent(fraction) <> "%"

  defp signed_pa(_none), do: "—"

  # The Trades tab's sign colours, decided on the figure as displayed, as its
  # sign is (Format.displayed_sign/2; the Sprint 19 U2 review): a figure that
  # rounds to 0.00, or a percent that rounds to 0.0, is directionless —
  # unsigned and `is-flat`, as on the Trades facet — never "0.00" in the gain
  # colour. A missing figure (the dash) takes none.
  defp shown_class(value, places),
    do: value |> decimal_for_display() |> Format.displayed_sign(places) |> shown_sign_class()

  defp shown_percent_class(value),
    do: value |> decimal_for_display() |> Format.displayed_percent_sign() |> shown_sign_class()

  defp shown_sign_class(:positive), do: "is-positive"
  defp shown_sign_class(:negative), do: "is-negative"
  defp shown_sign_class(:zero), do: "is-flat"
  defp shown_sign_class(nil), do: nil

  # The phone row's percent colours (DESIGN.md → Two-line phone rows: the
  # second figure line is muted, its signed numbers carry their colour; a
  # percent that rounds to zero carries none).
  defp percent_figure_class(value) do
    case value |> decimal_for_display() |> Format.displayed_percent_sign() do
      :positive -> "decimal-positive"
      :negative -> "decimal-negative"
      :zero -> "is-flat"
      nil -> nil
    end
  end

  # #1074: a quantity at the four places it is shown at, its plural decided
  # on that displayed figure (U1's count rule, plural_count/1) — 0.99996
  # reads "1.0000 unit", as the digits say, never "1.0000 units".
  defp units(%Decimal{} = quantity) do
    shown = Decimal.round(quantity, 4)

    ngettext(
      "%{quantity} unit",
      "%{quantity} units",
      TransactionManagementLive.plural_count(shown),
      quantity: Format.decimal(shown, 4)
    )
  end

  # #1029: why a trade's p. a. cell is a dash — the facet's two reasons and
  # their words. Under 365 days of holding the figure is withheld by rule
  # (ADR-0034 §2); any other reason means no rate solves the trade's flows,
  # a total loss among them.
  # A trade on no cost (#1142) names that first: there is nothing to
  # annualize, however long it was held.
  defp pa_absent_title(:no_cost_basis),
    do: gettext("No annualized return: no cost basis")

  defp pa_absent_title(:holding_period_under_365_days),
    do: gettext("Not annualized under one year of holding")

  defp pa_absent_title(_reason),
    do: gettext("No annualized return: no rate solves this trade's flows")

  defp pa_absent_sentence(:no_cost_basis),
    do: gettext("no annualized return, no cost basis")

  defp pa_absent_sentence(:holding_period_under_365_days),
    do: gettext("not annualized, under one year of holding")

  defp pa_absent_sentence(_reason),
    do: gettext("no annualized return, no rate solves this trade's flows")

  # #1142 (board 02): a gain or loss with no percentage beside it is one on
  # no cost — the ledger leaves the percentage nil exactly where the cost it
  # divides by is zero, and leaves both nil where there is no price.
  defp return_absent?(pnl_abs, pnl_pct), do: not is_nil(pnl_abs) and is_nil(pnl_pct)

  defp no_return_sentence, do: gettext("no return, no cost basis")

  # #1198 (board 09, pick N8 A): each unavailable closed trade with the lots
  # it could not enter in its sale's currency, for the tab's note.
  defp unavailable_lots(trades) do
    for %{unavailable_reason: reason, lots_missing_leg: [_ | _] = lots} = trade <- trades,
        reason != nil,
        do: {trade, lots}
  end

  defp unconvertible_lot_currency(%{lots_missing_leg: [lot | _]}), do: lot.currency_code
  defp unconvertible_lot_currency(_trade), do: nil

  # Each open date once (two lots of one day name it once), in the lots'
  # order.
  defp lot_dates(lots),
    do: lots |> Enum.map(&Format.date(&1.open_date)) |> Enum.uniq() |> Enum.join(", ")

  # #1365's line: the lots of a trade blocked by `reason` beside the trade's
  # own reason (the matcher's first), which its sentence already names.
  defp beside_lots(%{unavailable_reason: reason}, _lots, reason), do: []
  defp beside_lots(_trade, lots, reason), do: Enum.filter(lots, &(&1.reason == reason))

  # The lots of a trade that lack only their leg, which a rate fixes.
  defp legless_beside(lots), do: Enum.filter(lots, &(&1.reason == :missing_settlement_leg))

  # Whether the lots were all opened on one day: one rate fixes them.
  defp one_lot_date?(lots), do: lots |> Enum.uniq_by(& &1.open_date) |> length() == 1

  # Why an unavailable trade has no figure, when it is a third currency
  # (#1310, read off the trade's own reason): the sale itself (`:sale`, the
  # one case whose proceeds the ledger leaves nil, its fees being in its
  # account's currency), or the lots priced in a third currency
  # (`{:lots, lots}`); `nil` for a trade whose lots lack their leg.
  defp third_case(%{unavailable_reason: :third_currency, proceeds: nil}), do: :sale

  defp third_case(%{unavailable_reason: :third_currency} = trade),
    do: {:lots, Enum.filter(trade.lots_missing_leg, &(&1.reason == :third_currency))}

  # #1310: a lot paid in a currency no leg of it bridges to the sale's.
  defp third_case(%{unavailable_reason: :other_account_currency} = trade),
    do: {:other, Enum.filter(trade.lots_missing_leg, &(&1.reason == :other_account_currency))}

  # #1311: a lot of zero amount, which the rate backfill does not complete.
  defp third_case(%{unavailable_reason: :zero_amount} = trade),
    do: {:zero, Enum.filter(trade.lots_missing_leg, &(&1.reason == :zero_amount))}

  defp third_case(_trade), do: nil

  # The currency a third-currency lot is priced in, which need not be the
  # sale's: a franc buy closed by a dollar sale names francs.
  defp third_lot_currency([lot | _lots]), do: lot.currency_code

  defp third_lot_currency(_lots), do: nil

  defp unconvertible_title(%{third: :sale} = trade, _currency_code),
    do:
      gettext(
        "Not convertible: the sale is priced in %{currency}, neither the security's nor its account's currency",
        currency: trade.currency_code
      )

  defp unconvertible_title(%{third: {:lots, lots}}, _currency_code),
    do:
      gettext(
        "Not convertible: a buy priced in %{currency}, neither the security's nor its account's currency",
        currency: third_lot_currency(lots)
      )

  defp unconvertible_title(%{third: {:other, _lots}} = trade, _currency_code),
    do:
      gettext("Not convertible: a buy paid in another currency than %{currency}, the sale's",
        currency: trade.currency_code
      )

  defp unconvertible_title(%{third: {:zero, _lots}} = trade, _currency_code),
    do:
      gettext("Not convertible: a buy of zero amount has no figure in %{currency}",
        currency: trade.currency_code
      )

  defp unconvertible_title(trade, currency_code) do
    gettext("Not convertible: a buy in %{lot_currency} has no figure in %{currency}",
      lot_currency: unconvertible_lot_currency(trade),
      currency: trade.currency_code || currency_code
    )
  end

  defp unconvertible_sentence(%{third: :sale} = trade, _currency_code),
    do:
      gettext(
        "not convertible, the sale priced in %{currency}, neither the security's nor its account's currency",
        currency: trade.currency_code
      )

  defp unconvertible_sentence(%{third: {:lots, lots}}, _currency_code),
    do:
      gettext(
        "not convertible, a buy priced in %{currency}, neither the security's nor its account's currency",
        currency: third_lot_currency(lots)
      )

  defp unconvertible_sentence(%{third: {:other, _lots}} = trade, _currency_code),
    do:
      gettext("not convertible, a buy paid in another currency than %{currency}, the sale's",
        currency: trade.currency_code
      )

  defp unconvertible_sentence(%{third: {:zero, _lots}} = trade, _currency_code),
    do:
      gettext("not convertible, a buy of zero amount with no figure in %{currency}",
        currency: trade.currency_code
      )

  defp unconvertible_sentence(trade, currency_code) do
    gettext("not convertible, a buy in %{lot_currency} with no figure in %{currency}",
      lot_currency: unconvertible_lot_currency(trade),
      currency: trade.currency_code || currency_code
    )
  end

  attr(:trade, :map, required: true)
  attr(:currency_code, :string, default: nil)

  # #1198 (N8 A): Ø Kauf, p. a., the result and "%" of a trade a lot of
  # which has no leg in the sale's currency — #1089's reason dash, muted and
  # aria-hidden, its reason the title and a visually hidden sentence.
  defp unconvertible_cell(assigns) do
    ~H"""
    <td
      class="num trade-pa--na"
      title={unconvertible_title(@trade, @currency_code)}
      data-role="trade-unconvertible"
    >
      <span aria-hidden="true">—</span><span class="visually-hidden"><%= unconvertible_sentence(
        @trade,
        @currency_code
      ) %></span>
    </td>
    """
  end

  # #1142 (board 02): the "%" cell of a figure on no cost, the muted dash
  # with #1089's reason anatomy, muted in every data table by the general
  # `.data-table td.trade-pa--na`.
  defp no_return_cell(assigns) do
    ~H"""
    <td class="num trade-pa--na" title={gettext("No return: no cost basis")}>
      <span aria-hidden="true">—</span><span class="visually-hidden"><%= no_return_sentence() %></span>
    </td>
    """
  end

  attr(:holdings, :list, required: true)
  # S40 S3 (#1528, R-024): `Ledger.security_holdings/2`'s total.
  attr(:total, :map, default: nil)
  attr(:currency_code, :string, default: nil)
  attr(:buckets, :list, default: [])

  defp holdings_tab_panel(assigns) do
    # #1316 (board 02 ①; ADR-0010) and S40 S3 (board 02 A): the total is the
    # Ledger's — the valued rows' values, and the result of the rows that
    # have a price and a cost. The rows each figure leaves out are named
    # under the table, never summed as 0,00: those with no price in one
    # note, those with a price but no cost in the security's currency in
    # the other, so no row is named twice.
    total = assigns.total || @no_total

    assigns =
      assigns
      |> assign(:total, total)
      |> assign(:unvalued, total.left_out.value)
      |> assign(:no_cost, Enum.reject(total.left_out.unrealized_pnl, &is_nil(&1.current_value)))

    ~H"""
    <section
      id="detail-tab-panel-holdings"
      role="tabpanel"
      class="detail-tab-panel detail-tab-panel--holdings"
    >
      <%= if @holdings == [] do %>
        <p class="detail-tab-empty">
          <%= gettext("No open positions for this security in any depot.") %>
        </p>
      <% else %>
        <%!-- ADR-0033: the committed decomposition explanation lives in the
             ⓘ tooltip, not inline. --%>
        <details class="metric-tooltip metric-tooltip--inline metric-tooltip--labelled" data-role="pnl-decomposition-info">
          <summary aria-label={gettext("About price and currency return")}>ⓘ <%= gettext("Price & currency return") %></summary>
          <p role="tooltip">
            <%= gettext(
              "Price return — the change of the security's own price, converted at today's rate. Currency return — the effect of the exchange rate on the amount originally invested. Together they equal the position's total gain or loss in EUR. A dash marks a position whose decomposition cannot be derived from the recorded data."
            ) %>
          </p>
        </details>
        <div class="data-table-wrap">
          <table class="data-table detail-holdings-table">
            <thead>
              <tr>
                <th><%= gettext("Depot") %></th>
                <th class="num"><%= gettext("Quantity") %></th>
                <th class="num"><%= gettext("Avg cost") %></th>
                <th class="num"><%= gettext("Current value") %></th>
                <th class="num"><%= gettext("Unrealised P&L") %></th>
                <th class="num">%</th>
                <th class="num"><%= gettext("Price return") %></th>
                <th class="num"><%= gettext("Currency return") %></th>
                <th class="num"><%= gettext("Total (base)") %></th>
              </tr>
            </thead>
            <tbody>
              <%= for h <- @holdings do %>
                <tr>
                  <td>
                    <%= h.depot && h.depot.name %>
                    <span
                      :if={Decimal.compare(h.quantity, 0) == :lt}
                      class="negative-holding-chip"
                      data-role="negative-holding"
                      title={
                        gettext(
                          "The derived holding quantity is negative — likely an unmodeled corporate action from an imported history. Repair the security's transaction history."
                        )
                      }
                    >
                      <%= gettext("negative quantity") %>
                    </span>
                  </td>
                  <td class={["num", Decimal.compare(h.quantity, 0) == :lt && "is-negative"]}>
                    <%= Format.decimal(h.quantity, 4) %>
                  </td>
                  <td class="num">
                    <%= Format.decimal(h.avg_cost, 2) %>
                    <small><%= @currency_code %></small>
                  </td>
                  <%!-- #1316 (board 02 ①): the figure says where its price
                       comes from when it is not a quote, and a row with no
                       price says so instead of a bare dash. --%>
                  <td class="num" title={holding_value_title(h, @currency_code)}>
                    <%= if h.current_value do %>
                      <%= Format.decimal(h.current_value, 2) %>
                      <small><%= @currency_code %></small>
                      <small :if={h.price_source == :trade} class="cell-note">
                        <%= gettext("at trade price") %>
                      </small>
                    <% else %>
                      —<small class="cell-note"><%= gettext("no price known") %></small>
                    <% end %>
                  </td>
                  <td class={["num", pnl_class(h.unrealized_pnl_abs)]}>
                    <%= signed_decimal_or_dash(h.unrealized_pnl_abs, 2) %>
                  </td>
                  <%!-- Board ux-design-2026-10-07/02-money-findings, found
                       while drawing 11 (#1060's alignment, carried here):
                       the Trades tab's "%" form, one decimal with the sign
                       and "%" glued on, coloured by the percent as shown,
                       not by the amount beside it. --%>
                  <%!-- #1142 (board 02, the issue's own example): a
                       position on no cost (shares delivered in at no cost)
                       has no return — the reason dash, in the dash's
                       colour, not "0.00 %" in the amount's. A position with
                       no price keeps the plain dash. --%>
                  <.no_return_cell :if={return_absent?(h.unrealized_pnl_abs, h.unrealized_pnl_pct)} />
                  <td
                    :if={not return_absent?(h.unrealized_pnl_abs, h.unrealized_pnl_pct)}
                    class={["num", shown_percent_class(h.unrealized_pnl_pct)]}
                  >
                    <%= signed_pa(decimal_for_display(h.unrealized_pnl_pct)) %>
                  </td>
                  <td class={["num", pnl_class(h.price_return_abs)]} data-role="price-return">
                    <%= signed_decimal_or_dash(h.price_return_abs, 2) %>
                  </td>
                  <td class={["num", pnl_class(h.currency_return_abs)]} data-role="currency-return">
                    <%= signed_decimal_or_dash(h.currency_return_abs, 2) %>
                  </td>
                  <td
                    class={["num", pnl_class(h.total_return_base_abs)]}
                    data-role="total-return-base"
                    title={undecomposed_hint(h)}
                  >
                    <%= signed_decimal_or_dash(h.total_return_base_abs, 2) %>
                    <small :if={h.decomposed}><%= h.base_currency %></small>
                  </td>
                </tr>
                <tr :if={h.depot} class="bucket-override-row" id={"position-buckets-#{h.depot.id}"}>
                  <td colspan="9">
                    <.position_bucket_override holding={h} buckets={@buckets} />
                  </td>
                </tr>
              <% end %>
            </tbody>
            <tfoot>
              <tr class="totals-row">
                <td colspan="3"><%= gettext("Total") %></td>
                <td class="num" data-role="holdings-total-value">
                  <%= if @total.value do %>
                    <%= Format.decimal(@total.value, 2) %>
                    <small><%= @currency_code %></small>
                  <% else %>
                    —
                  <% end %>
                </td>
                <td
                  class={["num", pnl_class(@total.unrealized_pnl_abs)]}
                  data-role="holdings-total-pnl"
                >
                  <%= signed_decimal_or_dash(@total.unrealized_pnl_abs, 2) %>
                </td>
                <%!-- S40 S3: the total's percent, the row's form: a result
                     on no cost has no return, the reason dash. --%>
                <%= if return_absent?(@total.unrealized_pnl_abs, @total.unrealized_pnl_pct) do %>
                  <td
                    class="num trade-pa--na"
                    title={gettext("No return: no cost basis")}
                    data-role="holdings-total-pct"
                  >
                    <span aria-hidden="true">—</span><span class="visually-hidden"><%= no_return_sentence() %></span>
                  </td>
                <% else %>
                  <td
                    class={["num", shown_percent_class(@total.unrealized_pnl_pct)]}
                    data-role="holdings-total-pct"
                  >
                    <%= signed_pa(decimal_for_display(@total.unrealized_pnl_pct)) %>
                  </td>
                <% end %>
                <td class="num" colspan="3"></td>
              </tr>
            </tfoot>
          </table>
        </div>
        <%!-- UX-DR25 (board 02 ① 1b): the rows the total leaves out are
             named beside it, with the reason. --%>
        <div :if={@unvalued != []} class="detail-holdings-unvalued">
          <AppShell.data_note
            severity={:attention}
            id="detail-holdings-unvalued"
            clamp
            data-role="holdings-unvalued"
          >
            <%= PrivacyMode.html(ngettext(
              "%{count} position is missing from the total — no price is known for this security (no quote and no own trade): %{rows}.",
              "%{count} positions are missing from the total — no price is known for this security (no quote and no own trade): %{rows}.",
              length(@unvalued),
              rows: unvalued_rows_label(@unvalued)
            )) %>
          </AppShell.data_note>
        </div>
        <%!-- S40 S3 (board 02 A; UX-DR25): the depots the result leaves out
             because no cost in the security's currency can be derived for
             them, named beside the figure in the form of the note above. --%>
        <div :if={@no_cost != []} class="detail-holdings-unvalued">
          <AppShell.data_note
            severity={:attention}
            id="detail-holdings-no-cost"
            clamp
            data-role="holdings-no-cost"
          >
            <%= PrivacyMode.html(ngettext(
              "%{count} position is missing from the unrealised result — no cost in %{currency} can be derived for it: %{depots}.",
              "%{count} positions are missing from the unrealised result — no cost in %{currency} can be derived for them: %{depots}.",
              length(@no_cost),
              currency: @currency_code,
              depots: left_out_names(@no_cost)
            )) %>
          </AppShell.data_note>
        </div>
      <% end %>
    </section>
    """
  end

  # Per-position bucket override (issue #446), shown via progressive disclosure
  # under each holding row. The state is one of three, made visually distinct:
  #
  #   * inherit         — the position uses the depot's default buckets;
  #   * explicit-empty  — deliberately "no buckets (excluded)", NOT inheriting;
  #   * explicit list   — its own bucket set, overriding the depot default.
  #
  # A radio group picks the mode; the checklist is only meaningful for the
  # explicit list. Saving routes through `Buckets.set_position_override/4`
  # (explicit list / explicit-empty) or `Buckets.clear_position_override/3`
  # (inherit).
  attr(:holding, :map, required: true)
  attr(:buckets, :list, required: true)

  defp position_bucket_override(assigns) do
    ~H"""
    <details class="position-buckets">
      <summary>
        <%= gettext("Buckets") %>:
        <span data-role="override-state"><%= override_state_label(@holding.override) %></span>
      </summary>
      <form phx-submit="set_position_buckets" class="position-buckets__form">
        <input type="hidden" name="depot_id" value={@holding.depot.id} />

        <fieldset class="bucket-fieldset" role="radiogroup" aria-label={gettext("Bucket assignment mode")}>
          <label class="bucket-checkbox">
            <input
              type="radio"
              name="mode"
              value="inherit"
              checked={@holding.override == :inherit}
            />
            <span>
              <%= gettext("Inherit from depot") %>
              <small data-role="inherited-buckets">(<%= bucket_names(@holding.depot_default_bucket_ids, @buckets) %>)</small>
            </span>
          </label>
          <label class="bucket-checkbox">
            <input
              type="radio"
              name="mode"
              value="empty"
              checked={@holding.override == :explicit_empty}
            />
            <span><%= gettext("No buckets (excluded)") %></span>
          </label>
          <label class="bucket-checkbox">
            <input
              type="radio"
              name="mode"
              value="explicit"
              checked={match?({:explicit, _}, @holding.override)}
            />
            <span><%= gettext("Choose specific buckets") %></span>
          </label>
        </fieldset>

        <fieldset class="bucket-fieldset">
          <legend class="visually-hidden"><%= gettext("Buckets") %></legend>
          <%= for bucket <- @buckets do %>
            <label class="bucket-checkbox" for={"position-bucket-#{@holding.depot.id}-#{bucket.id}"}>
              <input
                type="checkbox"
                id={"position-bucket-#{@holding.depot.id}-#{bucket.id}"}
                name="bucket_ids[]"
                value={bucket.id}
                checked={bucket.id in @holding.explicit_bucket_ids}
              />
              <span><%= bucket.name %></span>
            </label>
          <% end %>
          <p :if={@buckets == []} class="hint">
            <%= gettext("No buckets yet.") %> <.link navigate="/buckets"><%= gettext("Views") %></.link>
          </p>
        </fieldset>

        <button type="submit" class="button"><%= gettext("Save buckets") %></button>
      </form>
    </details>
    """
  end

  attr(:security, :map, required: true)
  attr(:classifications, :list, required: true)
  attr(:new_category_for, :integer, default: nil)

  defp classifications_tab_panel(assigns) do
    ~H"""
    <section
      id="detail-tab-panel-classifications"
      role="tabpanel"
      class="detail-tab-panel detail-tab-panel--classifications"
    >
      <h3 class="detail-section-title">
        <%= gettext("Classification per tree") %>
        <details class="metric-tooltip metric-tooltip--inline" data-role="classification-info">
          <summary aria-label={gettext("About classification per tree")}>ⓘ</summary>
          <p role="tooltip">
            <%= gettext(
              "One category per custom tree; the built-in trees fill themselves from the security's own data."
            ) %>
          </p>
        </details>
      </h3>

      <ul class="security-classifications">
        <%= for entry <- @classifications do %>
          <li class="security-classification">
            <div class="sc-head">
              <span class="sc-name"><%= ClassificationName.display(entry.classification) %></span>
              <%= unless entry.editable do %>
                <span class="badge"><%= gettext("Built-in") %></span>
              <% end %>
            </div>
            <%= if entry.editable do %>
              <form id={"sc-form-#{entry.classification.id}"} phx-change="set_security_classification" class="sc-form">
                <input type="hidden" name="classification_id" value={entry.classification.id} />
                <select name="category_id" aria-label={entry.classification.name}>
                  <option value="" selected={is_nil(entry.selected_category_id)}>
                    <%= gettext("— Unassigned —") %>
                  </option>
                  <%= for {category, depth} <- entry.categories do %>
                    <option
                      value={category.id}
                      selected={entry.selected_category_id == category.id}
                    >
                      <%= classification_indent(depth) %><%= category.name %>
                    </option>
                  <% end %>
                  <option value="__new__"><%= gettext("➕ New category…") %></option>
                </select>
              </form>
              <%= if @new_category_for == entry.classification.id do %>
                <form phx-submit="create_and_assign_category" class="sc-new-category">
                  <input type="hidden" name="classification_id" value={entry.classification.id} />
                  <input name="name" placeholder={gettext("New category name")} required />
                  <button type="submit" class="button"><%= gettext("Create & assign") %></button>
                  <button type="button" phx-click="cancel_new_category">
                    <%= gettext("Cancel") %>
                  </button>
                </form>
              <% end %>
            <% else %>
              <span class="sc-value"><%= builtin_category_name(entry) %></span>
            <% end %>
          </li>
        <% end %>
        <%= if @classifications == [] do %>
          <li class="detail-tab-empty"><%= gettext("No classifications yet.") %></li>
        <% end %>
      </ul>

      <p class="detail-tab-hint">
        <.link navigate="/classifications"><%= gettext("Manage classifications") %></.link>
      </p>
    </section>
    """
  end

  # The as-of field's default, today: an input keeps ISO (UX-DR19).
  defp research_today_value, do: Date.to_iso8601(Portfolixir.Clock.today())

  attr(:security, :map, required: true)
  attr(:notes, :list, required: true)
  attr(:thesis_state, :map, required: true)
  attr(:form_kind, :string, required: true)
  attr(:form_errors, :list, default: [])
  # What a refused submit carried, drawn back into the form (E25 S6, board 11):
  # a refusal names what to correct, never what to type again.
  attr(:form_values, :map, default: %{})
  # S29 N4: the fields a refused submit named, each marked aria-invalid.
  attr(:form_invalid, :list, default: [])

  # ADR-0044 §6: the research timeline. Newest first; kind and source quality
  # visible; a superseded entry stays in the list marked as superseded; a
  # retraction is legible as such and names what it retracts; the derived
  # thesis state reads on top. Nothing here edits or removes an entry.
  defp research_tab_panel(assigns) do
    assigns =
      assigns
      |> assign(:today, research_today_value())
      |> assign(:retraction, retraction_for(assigns.thesis_state, assigns.notes))

    ~H"""
    <section
      id="detail-tab-panel-research"
      role="tabpanel"
      aria-labelledby="detail-tab-research"
      class="detail-tab-panel detail-tab-panel--research"
    >
      <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ① ②, reading 1): the
           set stays, the rule sits in the ⓘ that ends the line. --%>
      <div class="detail-tab-hint" data-role="research-basis">
        <%= gettext("Dated, sourced entries about this security.") %>
        <AppShell.section_info>
          <:line>
            <%= gettext(
              "Entries are never edited or removed; a wrong finding is withdrawn by a retraction that supersedes it, and both stay visible."
            ) %>
          </:line>
        </AppShell.section_info>
      </div>

      <section class="research-thesis" data-role="thesis-state" aria-label={gettext("Thesis state")}>
        <div class="research-thesis__head">
          <h3><%= gettext("Thesis") %></h3>
          <span class={["badge", "badge--thesis-#{@thesis_state.status}"]}>
            <%= thesis_status_label(@thesis_state.status) %>
          </span>
        </div>
        <%= if @thesis_state.status == :none do %>
          <p class="detail-tab-empty"><%= gettext("No thesis recorded yet.") %></p>
        <% else %>
          <p class="research-thesis__text"><%= @thesis_state.thesis %></p>
          <AppShell.invisible_text_note texts={[@thesis_state.thesis, @thesis_state.invalidation_condition]}>
            <%= gettext("The log only appends: an entry that supersedes this one carries the text without them.") %>
            <button
              type="button"
              class="link-button"
              phx-click="supersede_research_entry"
              phx-value-id={@thesis_state.derived_from_entry_id}
            >
              <%= gettext("Append an entry that supersedes #%{id}", id: @thesis_state.derived_from_entry_id) %>
            </button>
          </AppShell.invisible_text_note>
          <dl class="research-thesis__facts">
            <div>
              <dt><%= gettext("Conviction") %></dt>
              <dd><%= conviction_label(@thesis_state.conviction) %></dd>
            </div>
            <div>
              <dt><%= gettext("Invalidation condition") %></dt>
              <dd><%= @thesis_state.invalidation_condition || "—" %></dd>
            </div>
            <div>
              <dt><%= gettext("Time stop") %></dt>
              <dd><%= Format.date(@thesis_state.time_stop) %></dd>
            </div>
            <div>
              <dt><%= gettext("As of") %></dt>
              <dd><%= Format.date(@thesis_state.as_of) %></dd>
            </div>
            <div>
              <dt><%= gettext("Last reviewed") %></dt>
              <dd>
                <%= Format.date(@thesis_state.last_reviewed_at) %>
                <%= if @thesis_state.last_reviewed_by do %>
                  · <%= author_label(@thesis_state.last_reviewed_by) %>
                <% end %>
              </dd>
            </div>
            <div>
              <dt><%= gettext("Derived from") %></dt>
              <dd>#<%= @thesis_state.derived_from_entry_id %></dd>
            </div>
          </dl>
          <%= if @retraction do %>
            <AppShell.data_note severity={:attention} id="thesis-retracted" clamp>
              <%!-- The stored reason isolated in <bdi> (E25 S7, G20; pick
                   G12.2 = B): a direction control it still carries reorders
                   at most the reason, never the sentence. --%>
              <%= gettext("Retracted by #%{id}:", id: @retraction.id) %> <bdi><%= @retraction.body %></bdi>
            </AppShell.data_note>
          <% end %>
        <% end %>
      </section>

      <form
        id="research-entry-form"
        class="research-entry-form"
        phx-change="research_entry_changed"
        phx-submit="append_research_entry"
        aria-label={gettext("Append an entry")}
      >
        <h3><%= gettext("Append an entry") %></h3>
        <div class="research-entry-form__grid">
          <label>
            <span><%= gettext("Kind") %></span>
            <select name="note[kind]">
              <%= for kind <- SecurityNote.kinds() do %>
                <option value={kind} selected={@form_kind == kind}><%= kind_label(kind) %></option>
              <% end %>
            </select>
          </label>
          <label>
            <span><%= gettext("Source quality") %></span>
            <select name="note[source_quality]">
              <%= for quality <- SecurityNote.source_qualities() do %>
                <option value={quality} selected={@form_values["source_quality"] == quality}>
                  <%= source_quality_label(quality) %>
                </option>
              <% end %>
            </select>
          </label>
          <label>
            <span><%= gettext("As of") %></span>
            <input type="text" placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" name="note[as_of]" value={Map.get(@form_values, "as_of", @today)} required />
          </label>
          <label>
            <span><%= gettext("Supersedes") %></span>
            <select name="note[supersedes_id]">
              <option value=""><%= gettext("— nothing —") %></option>
              <%= for note <- @notes do %>
                <option value={note.id} selected={@form_values["supersedes_id"] == to_string(note.id)}>
                  #<%= note.id %> · <%= kind_label(note.kind) %> · <%= Format.date(note.as_of) %>
                </option>
              <% end %>
            </select>
          </label>
          <%!-- S29 N4 begin (board ux-design-2026-11-12-sprint29/03 ⑧ A;
               ADR-0054 §4, ADR-0056 §8): on evidence and event_result only,
               the headline, its hint, the event type and the tone, in the
               entry's order and with the controls of „To the research log“.
               No maxlength: the browser counts UTF-16 units, the server
               code points, and a paste silently cut would be worse than the
               refusal. --%>
          <div
            :if={@form_kind in SecurityNote.marker_kinds()}
            class="research-entry-form__full research-entry-form__grid"
            data-role="research-marker-fields"
          >
            <label class="research-entry-form__full">
              <span><%= gettext("Headline") %></span>
              <input
                type="text"
                name="note[headline]"
                value={@form_values["headline"]}
                aria-describedby="research-headline-hint"
                aria-invalid={if "headline" in @form_invalid, do: "true"}
              />
            </label>
            <p class="hint research-entry-form__full" id="research-headline-hint">
              <%= gettext("At most 80 characters, one line. Only an entry with a headline is drawn as a pin on the chart.") %>
            </p>
            <label>
              <span><%= gettext("Event type") %></span>
              <select name="note[event_type]" aria-invalid={if "event_type" in @form_invalid, do: "true"}>
                <option value="" selected={@form_values["event_type"] in [nil, ""]}><%= gettext("— not stated —") %></option>
                <option :for={type <- SecurityNote.event_types()} value={type} selected={@form_values["event_type"] == type}>
                  <%= EventTypeLabel.event_type(type) %>
                </option>
              </select>
            </label>
            <label>
              <span><%= gettext("Tone") %></span>
              <select name="note[tone]" aria-invalid={if "tone" in @form_invalid, do: "true"}>
                <option value="" selected={@form_values["tone"] in [nil, ""]}><%= gettext("— not stated —") %></option>
                <option :for={tone <- [1, 0, -1]} value={tone} selected={@form_values["tone"] == to_string(tone)}>
                  <%= EventTypeLabel.tone(tone) %>
                </option>
              </select>
            </label>
          </div>
          <%!-- S29 N4 end --%>
          <label class="research-entry-form__full">
            <span><%= gettext("Entry") %></span>
            <textarea name="note[body]" rows="3" required><%= @form_values["body"] %></textarea>
          </label>
          <label class="research-entry-form__full">
            <span><%= gettext("Source link") %></span>
            <input type="url" name="note[source_url]" inputmode="url" value={@form_values["source_url"]} />
          </label>
          <label>
            <span><%= gettext("Valid until") %></span>
            <input type="text" placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" name="note[valid_until]" value={@form_values["valid_until"]} />
          </label>
          <%= if @form_kind == "thesis" do %>
            <label>
              <span><%= gettext("Conviction") %></span>
              <select name="note[conviction]">
                <option value=""><%= gettext("— not stated —") %></option>
                <%= for tier <- SecurityNote.convictions() do %>
                  <option value={tier} selected={@form_values["conviction"] == tier}>
                    <%= conviction_label(tier) %>
                  </option>
                <% end %>
              </select>
            </label>
            <label class="research-entry-form__full">
              <span><%= gettext("Invalidation condition") %></span>
              <input type="text" name="note[invalidation_condition]" value={@form_values["invalidation_condition"]} />
            </label>
            <label>
              <span><%= gettext("Time stop") %></span>
              <input type="text" placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" name="note[time_stop]" value={@form_values["time_stop"]} />
            </label>
          <% end %>
        </div>
        <%= if @form_errors != [] do %>
          <ul class="research-entry-form__errors" role="alert">
            <%= for {_field, error} <- @form_errors do %>
              <li><%= error %></li>
            <% end %>
          </ul>
        <% end %>
        <button type="submit" class="button"><%= gettext("Append entry") %></button>
      </form>

      <%= if @notes == [] do %>
        <p class="detail-tab-empty"><%= gettext("No entries yet.") %></p>
      <% else %>
        <ol class="research-timeline" aria-label={gettext("Research timeline")}>
          <%= for note <- @notes do %>
            <li
              id={"research-entry-#{note.id}"}
              data-entry-id={note.id}
              data-kind={note.kind}
              class={[
                "research-entry",
                "research-entry--#{note.kind}",
                note.superseded_by_ids != [] && "research-entry--superseded"
              ]}
            >
              <div class="research-entry__head">
                <span class={["badge", "badge--kind-#{note.kind}"]}><%= kind_label(note.kind) %></span>
                <span class={["badge", "badge--quality-#{note.source_quality}"]}>
                  <%= source_quality_label(note.source_quality) %>
                </span>
                <span class="research-entry__meta">
                  #<%= note.id %> · <%= Format.date(note.as_of) %> · <%= author_label(note.author) %>
                  <%= if note.machine_generated do %>
                    · <%= gettext("machine-generated proposal") %>
                  <% end %>
                </span>
              </div>
              <%= if note.kind == :retraction and note.supersedes_id do %>
                <p class="research-entry__marker"><%= gettext("Retracts #%{id}", id: note.supersedes_id) %></p>
              <% end %>
              <%= if note.kind != :retraction and note.supersedes_id do %>
                <p class="research-entry__marker"><%= gettext("Replaces #%{id}", id: note.supersedes_id) %></p>
              <% end %>
              <%= if note.superseded_by_ids != [] do %>
                <p class="research-entry__marker research-entry__marker--superseded">
                  <%= gettext("Superseded by #%{ids}", ids: Enum.join(note.superseded_by_ids, ", #")) %>
                </p>
              <% end %>
              <%!-- S29 N3 begin (board ux-design-2026-11-12-sprint29/03, A;
                   ADR-0056 D8): the headline behind the chart pin's glyph,
                   „event type · tone“ in words under it (the pin's tooltip,
                   the same two lines), „machine-made“ only where a news label
                   gave them, and a superseded entry saying it is not on the
                   chart. An entry without them draws neither line. --%>
              <p :if={note.headline} class="research-entry__headline">
                <SecurityChart.note_glyph tone={note.tone} />
                <span><%= note.headline %></span>
              </p>
              <%!-- Closing act, D3: the „·“ before „not on the chart“ ends the
                   part before it, joined by a no-break space, so a wrap
                   never starts a line with it (DESIGN.md S29 N3: the label
                   wraps as one line). --%>
              <p :if={entry_label?(note)} class="research-entry__label">
                <span :if={entry_label(note) != ""}><%= entry_label(note) %><%= if off_chart?(note) and is_nil(note.news_label_id), do: "\u00A0·" %></span>
                <span :if={note.news_label_id}>
                  <span
                    class="badge badge--neutral"
                    title={gettext("Event type and tone taken from a model's labelling of the story; confirmed by the write")}
                  >
                    <%= gettext("machine-made") %>
                  </span><%= if off_chart?(note), do: "\u00A0·" %>
                </span>
                <span :if={off_chart?(note)}>
                  <%= gettext("not on the chart, as it is superseded") %>
                </span>
              </p>
              <%!-- S29 N3 end --%>
              <p class="research-entry__body"><%= note.body %></p>
              <%!-- E25 S7, G20; pick G12.2 = B: an entry stored before the
                   refusal that carries characters the operator cannot see.
                   The log only appends, so the remedy is a superseding
                   entry. --%>
              <AppShell.invisible_text_note texts={[note.body, note.invalidation_condition]}>
                <%= gettext("The log only appends: an entry that supersedes this one carries the text without them.") %>
                <button
                  type="button"
                  class="link-button"
                  phx-click="supersede_research_entry"
                  phx-value-id={note.id}
                >
                  <%= gettext("Append an entry that supersedes #%{id}", id: note.id) %>
                </button>
              </AppShell.invisible_text_note>
              <dl class="research-entry__facts">
                <%= if note.source_url do %>
                  <div>
                    <dt><%= gettext("Source link") %></dt>
                    <%!-- S29 N3 (ADR-0056 E2): the link's domain opens the
                         link; the link is never printed in full. --%>
                    <dd><a href={note.source_url} rel="noopener noreferrer" target="_blank"><%= link_domain(note.source_url) %></a></dd>
                  </div>
                <% end %>
                <%= if note.valid_until do %>
                  <div>
                    <dt><%= gettext("Valid until") %></dt>
                    <dd><%= Format.date(note.valid_until) %></dd>
                  </div>
                <% end %>
                <%= if note.conviction do %>
                  <div>
                    <dt><%= gettext("Conviction") %></dt>
                    <dd><%= conviction_label(note.conviction) %></dd>
                  </div>
                <% end %>
                <%= if note.invalidation_condition do %>
                  <div>
                    <dt><%= gettext("Invalidation condition") %></dt>
                    <dd><%= note.invalidation_condition %></dd>
                  </div>
                <% end %>
                <%= if note.time_stop do %>
                  <div>
                    <dt><%= gettext("Time stop") %></dt>
                    <dd><%= Format.date(note.time_stop) %></dd>
                  </div>
                <% end %>
              </dl>
            </li>
          <% end %>
        </ol>
      <% end %>
    </section>
    """
  end

  defp retraction_for(%{status: :retracted, retracted_by_entry_id: id}, notes)
       when is_integer(id),
       do: Enum.find(notes, &(&1.id == id))

  defp retraction_for(_state, _notes), do: nil

  defp thesis_status_label(:none), do: gettext("None")
  defp thesis_status_label(:intact), do: gettext("Intact")
  defp thesis_status_label(:retracted), do: gettext("Retracted")

  defp kind_label(kind) when is_atom(kind), do: kind_label(Atom.to_string(kind))
  defp kind_label("thesis"), do: gettext("Thesis")
  defp kind_label("evidence"), do: gettext("Evidence")
  defp kind_label("invalidation_check"), do: gettext("Invalidation check")
  defp kind_label("event_result"), do: gettext("Event result")
  defp kind_label("risk"), do: gettext("Risk")
  defp kind_label("retraction"), do: gettext("Retraction")
  defp kind_label("decision"), do: gettext("Decision")
  # A kind outside the closed set cannot come from a validated write (the
  # schema's Ecto.Enum refuses it), but printing the stored value is the shape
  # the voice rule bans, so an unknown kind reads as words too (#785).
  defp kind_label(other) do
    other
    |> to_string()
    |> String.replace("_", " ")
    |> String.downcase()
    |> String.capitalize()
  end

  defp source_quality_label(quality) when is_atom(quality),
    do: source_quality_label(Atom.to_string(quality))

  defp source_quality_label("primary"), do: gettext("Primary source")
  defp source_quality_label("secondary_multi"), do: gettext("Several secondary sources")
  defp source_quality_label("awareness"), do: gettext("Awareness")
  defp source_quality_label("unverified"), do: gettext("Unverified")
  defp source_quality_label(other), do: other

  defp author_label(:operator), do: gettext("Operator")
  defp author_label(:agent), do: gettext("Agent")
  defp author_label(:local_model), do: gettext("Local model")
  defp author_label(other), do: to_string(other)

  defp conviction_label(nil), do: "—"
  defp conviction_label(tier) when is_atom(tier), do: conviction_label(Atom.to_string(tier))
  defp conviction_label("low"), do: gettext("Low")
  defp conviction_label("medium"), do: gettext("Medium")
  defp conviction_label("high"), do: gettext("High")
  defp conviction_label(other), do: other

  defp classification_indent(0), do: ""
  defp classification_indent(depth), do: String.duplicate("— ", depth)

  defp builtin_category_name(entry) do
    Enum.find_value(entry.categories, fn {category, _depth} ->
      category.id == entry.selected_category_id && category.name
    end) || gettext("— Unassigned —")
  end

  attr(:quotes, :list, required: true)
  attr(:currency_code, :string, default: nil)
  attr(:range, :string, default: nil)
  attr(:series_basis, :atom, default: :empty)
  attr(:split_events, :list, default: [])
  attr(:manual, :map, default: nil)
  attr(:sync_adapter?, :boolean, default: false)
  attr(:release_result, :any, default: nil)

  defp quotes_tab_panel(assigns) do
    assigns = assign(assigns, :rows, Enum.reverse(assigns.quotes))

    ~H"""
    <section
      id="detail-tab-panel-quotes"
      role="tabpanel"
      class="detail-tab-panel detail-tab-panel--quotes"
    >
      <%!-- T-9 (Sprint 17 V2, pick G3-A): a release's result, panel-local
           beside its trigger, from regions that exist before it runs (A5);
           then the manual quotes of the whole history and their remedy. --%>
      <AppShell.inline_result
        id="quotes-release-result"
        result={@release_result}
        dismiss_event="dismiss_release_result"
        focus_fallback="#detail-tab-quotes"
      >
        <:follow_up :if={@sync_adapter?}>
          <%!-- #1033 (H7.4): the follow-up syncs the security just
               released, not the catalog. --%>
          <button
            type="button"
            class="link-button"
            phx-click="sync_quotes_released"
            data-role="release-sync"
          >
            <%= gettext("Sync prices") %>
          </button>
        </:follow_up>
      </AppShell.inline_result>
      <ManualQuotes.note :if={@manual} manual={@manual} />
      <%= if @rows == [] do %>
        <p class="detail-tab-empty">
          <%= gettext("No price history yet for the selected range.") %>
        </p>
      <% else %>
        <p class="summary-basis" data-role="quotes-range-basis">
          <%= gettext("Range %{range} · as on the Chart tab", range: range_label(@range)) %>
        </p>
        <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ① ②; found while
             drawing 1): the line says the price basis once and ends in the
             ⓘ that says what the Stored column, or on a phone the line
             under the close, shows — one sentence per layout (G6), both in
             the panel. A `div`: a <details> is not phrasing content. --%>
        <div
          :if={series_basis_label(@series_basis, @split_events)}
          class="detail-tab-hint"
          data-role="quotes-basis"
        >
          <%= gettext("Price basis: %{basis}.", basis: series_basis_label(@series_basis, @split_events)) %>
          <AppShell.section_info>
            <:line><%= gettext("The stored column keeps the unmodified values.") %></:line>
            <:line>
              <%= gettext("Where a split adjusted a close, “stored” under it shows the unmodified value.") %>
            </:line>
          </AppShell.section_info>
        </div>
        <div class="data-table-wrap" id="quotes-table-wrapper">
          <table class="data-table detail-quotes-table">
            <thead>
              <tr>
                <th><%= gettext("Date") %></th>
                <th class="num"><%= gettext("Closing price") %></th>
                <th class="num"><%= gettext("Stored") %></th>
                <th><%= gettext("Source") %></th>
              </tr>
            </thead>
            <tbody>
              <%= for q <- @rows do %>
                <tr>
                  <td><%= Format.date(q.date) %></td>
                  <td class="num">
                    <%= Format.decimal(q.close, 2) %>
                    <small><%= @currency_code %></small>
                  </td>
                  <td class="num">
                    <%= Format.decimal(q.stored_close, 2) %>
                  </td>
                  <td><span class="badge quote-source"><%= quote_source_label(q.source) %></span></td>
                </tr>
              <% end %>
            </tbody>
          </table>
        </div>
        <%!-- #1012 (Sprint 18 U5, pick H7.1 = A, board
             ux-design-2026-10-02/07-phone-390 rule ①): under 560 px the
             table gives way to two-line rows (UX-DR27) — the date over its
             source, the close on the right, and the stored value under it
             only where a split adjusted the close; elsewhere it would be
             the same number twice. The phone lists' 560 px block swaps the
             two. --%>
        <ul id="quote-phone-rows" class="phone-rows" aria-label={gettext("Quotes")}>
          <li :for={q <- @rows} class="phone-row">
            <span class="phone-row__body">
              <span class="phone-row__name"><%= Format.date(q.date) %></span>
              <span class="phone-row__ids">
                <span class="badge quote-source"><%= quote_source_label(q.source) %></span>
              </span>
            </span>
            <span class="phone-row__figures">
              <span class="phone-row__figure">
                <%= Format.decimal(q.close, 2) %>
                <small class="value-suffix"><%= @currency_code %></small>
              </span>
              <span :if={q.adjusted?} class="phone-row__figure2">
                <%= PrivacyMode.html(gettext("stored %{value}", value: Format.decimal(q.stored_close, 2))) %>
              </span>
            </span>
          </li>
        </ul>
      <% end %>
    </section>
    """
  end

  @doc """
  Localized display label for a quote's source code — shared with the split
  wizard dialog so both quote tables render the same labels (E17 UX review,
  finding 6).
  """
  def quote_source_label("auto"), do: gettext("Auto")
  def quote_source_label("manual"), do: gettext("Manual")
  def quote_source_label("coingecko"), do: "CoinGecko"
  def quote_source_label("portfolio_performance"), do: "Portfolio Performance"
  def quote_source_label(other) when is_binary(other), do: other
  def quote_source_label(_), do: ""

  # #1149 (board 04 ③): a money figure's colour is decided on the figure as
  # displayed, at its two places (`Format.displayed_sign/2`), so an
  # unrealised result of -0,004 reads "0,00" in body ink, not the loss
  # colour.
  defp pnl_class(value),
    do: value |> decimal_for_display() |> Format.displayed_sign(2) |> gain_class()

  defp gain_class(:positive), do: "is-positive"
  defp gain_class(:negative), do: "is-negative"
  defp gain_class(_zero_or_none), do: nil

  defp signed_decimal_or_dash(value, places) do
    Format.signed_decimal(decimal_for_display(value), places)
  end

  # The trade-priced value's title: the price and its date, the detail
  # head's words (board 02 ①).
  defp holding_value_title(%{price_source: :trade, latest_price: %Decimal{} = price} = h, code) do
    gettext("No current quote: valued at the last own trade price of %{price} %{currency}%{date}",
      price: Format.decimal(price, 2),
      currency: code,
      date: if(h.price_date, do: " (#{Format.date(h.price_date)})", else: "")
    )
  end

  defp holding_value_title(_holding, _code), do: nil

  # The rows the total leaves out, by depot and quantity: "Demo Depot
  # (5 units)" — the history's unit words, the quantity's own digits.
  defp unvalued_rows_label(rows) do
    Enum.map_join(rows, ", ", fn h ->
      quantity =
        ngettext(
          "%{quantity} unit",
          "%{quantity} units",
          TransactionManagementLive.plural_count(h.quantity),
          quantity: Format.exact(h.quantity)
        )

      "#{(h.depot && h.depot.name) || "—"} (#{quantity})"
    end)
  end

  # Why a row's ADR-0033 decomposition is unavailable — terse, impersonal,
  # shown as the dash's title. Nil (no hint) for decomposed rows.
  defp undecomposed_hint(%{decomposed: true}), do: nil

  defp undecomposed_hint(%{undecomposed_reason: :missing_native_cost}),
    do:
      gettext(
        "No security-currency cost is derivable from the recorded booking (no settlement legs, no stored rate at the booking date)."
      )

  defp undecomposed_hint(%{undecomposed_reason: :missing_base_cost}),
    do: gettext("The recorded settlement leg is not in the base currency.")

  defp undecomposed_hint(%{undecomposed_reason: :missing_fx}),
    do: gettext("No stored exchange rate reaches the base currency.")

  defp undecomposed_hint(%{undecomposed_reason: :no_price}),
    do: gettext("No price is available for this security.")

  defp undecomposed_hint(_row), do: nil

  # Every kind through the shared table (#785): the detail's transaction list
  # carries dividends, deliveries and transfers too, which the old three-clause
  # copy printed as slugs.
  defp tx_type_label(kind), do: PortfolixirWeb.TransactionKindLabel.label(kind)

  defp split_ratio_label(%{split_ratio_numerator: p, split_ratio_denominator: q})
       when is_integer(p) and is_integer(q),
       do: "#{p}:#{q}"

  defp split_ratio_label(_tx), do: "—"

  # #1331 (board 02 ②; plan D-6): a dividend's or an interest booking's
  # Brutto is Income's gross — the cash credited plus the tax withheld —
  # never the cash alone, so one booking has one gross on every screen.
  defp tx_gross(%{type: type} = tx) when type in ~w(dividend interest),
    do: Income.gross_of(tx)

  defp tx_gross(%{quantity: q, price: p} = tx) do
    with %Decimal{} = quantity <- decimal_for_display(q),
         %Decimal{} = price <- decimal_for_display(p) do
      Decimal.mult(quantity, price)
    else
      _ -> Map.get(tx, :gross_amount)
    end
  end

  defp tx_gross(%{gross_amount: gross}) when not is_nil(gross), do: gross

  defp tx_gross(_), do: nil

  # A figure of a row booked in another currency than its cash account's
  # (ADR-0015, the drawer's settlement case) names its currency: the fees and
  # taxes are in the account's, the price and gross in the booking's
  # (#1213). A dash names none.
  defp cross_currency_figure?(tx, %Decimal{}), do: cross_currency_row?(tx)
  defp cross_currency_figure?(_tx, _no_figure), do: false

  defp cross_currency_row?(%{cash_account: %{currency_code: account}, currency_code: booking})
       when is_binary(account),
       do: account != booking

  defp cross_currency_row?(_tx), do: false

  # The currency of `tx_gross/1`'s figure: quantity × price is in the
  # booking's currency, a stored gross amount is cash, in the account's.
  defp tx_gross_currency(%{type: type, cash_account: %{currency_code: code}})
       when type in ~w(dividend interest),
       do: code

  defp tx_gross_currency(%{quantity: %Decimal{}, price: %Decimal{}} = tx), do: tx.currency_code
  defp tx_gross_currency(%{cash_account: %{currency_code: code}}), do: code

  defp depot_name(%{securities_account: %{name: name}}), do: name
  # Rows without a depot (e.g. splits) render an em dash like the money
  # columns instead of an empty cell (E17 UX review, finding 8).
  defp depot_name(_), do: "—"

  defp build_chart_overlays(quotes, cost_series, ma_toggles, ma_series, cost_basis?, split_events) do
    # S40 S2: the engine's decimals become floats here, at the chart's edge.
    ma_overlays =
      for {window, true} <- ma_toggles, %{points: points} <- [ma_series[window]] do
        %{
          class: "chart-ma-#{window}",
          label: "MA#{window}",
          points: Enum.map(points, &%{date: &1.date, value: Decimal.to_float(&1.value)})
        }
      end

    # One line per stretch the security was held (S35 F1): a closed
    # position has no average cost, so the line stops and starts again.
    cost_basis_overlays =
      if cost_basis? do
        for points <- cost_basis_stretches(quotes, cost_series, split_events) do
          %{class: "chart-cost-basis", label: gettext("Cost basis"), points: points}
        end
      else
        []
      end

    Enum.reject(ma_overlays ++ cost_basis_overlays, &(&1.points == []))
  end

  # S40 S2 (#1529, R-025; ADR-0047, amendment of 2026-12-12, point 2): a
  # moving average is the engine's series over the whole stored history, by
  # the rule of the grid's `sma_n`, so its last point is that figure. The
  # page cuts it to the closes the chart draws; the closes before them are
  # read by the engine only and never enter `@detail_quotes`, which the
  # price line, the percent view, the Overview's chart and the Quotes tab
  # read too.
  defp load_ma_series(security_id, quotes) do
    case SecurityMetrics.sma_series(security_id, @ma_windows) do
      {:ok, series} ->
        Map.new(series, fn {window, read} ->
          {window,
           read
           |> Map.put(:nth_close_after_range, nth_close_after_range(read.points, quotes))
           |> Map.put(:points, cut_to_drawn(read.points, quotes))}
        end)

      {:error, :not_found} ->
        %{}
    end
  end

  # The S40 closing act: the day of the n-th close when the drawn range
  # ends before it, so the history is long enough and the range is not.
  defp nth_close_after_range([%{date: nth} | _], [_ | _] = quotes) do
    if Date.after?(nth, List.last(quotes).date), do: nth
  end

  defp nth_close_after_range(_points, _quotes), do: nil

  defp cut_to_drawn(_points, []), do: []

  defp cut_to_drawn(points, [first | _] = quotes) do
    last = List.last(quotes)

    Enum.filter(points, fn %{date: date} ->
      Date.compare(date, first.date) != :lt and Date.compare(date, last.date) != :gt
    end)
  end

  defp ma_windows, do: @ma_windows

  defp ma_not_drawn(%{observations: count, required: required}) when count < required,
    do:
      ngettext(
        "Not drawn: %{required} closes needed, %{count} close stored.",
        "Not drawn: %{required} closes needed, %{count} closes stored.",
        count,
        required: required
      )

  defp ma_not_drawn(%{nth_close_after_range: %Date{} = nth, required: required}),
    do:
      gettext("Not drawn on this range: the %{required}th close is %{date}.",
        required: required,
        date: Format.date(nth)
      )

  defp ma_not_drawn(_read), do: nil

  # S35 F1 (#1515, R-009; ADR-0028 §3, its note of 2026-12-04): the line is
  # the Ledger's average-cost series (`Ledger.average_cost_series/2`), the
  # fold the Holdings tab states, over every depot and every kind, cut at
  # today. Read only while the line is switched on (it is off on load).
  defp assign_cost_series(
         %{assigns: %{detail_cost_basis?: true, selected_security: %{id: id}}} = socket
       ),
       do: assign(socket, :detail_cost_series, Ledger.average_cost_series(id))

  defp assign_cost_series(socket), do: assign(socket, :detail_cost_series, [])

  # The page keeps the display only: each point rebased onto the chart's split basis, the
  # stretches the security was held cut apart, a stretch that closed drawn to the day it closed
  # and the last one to the last quote. ADR-0033: a held cost with no derivable security-currency
  # leg makes the whole line unavailable rather than wrong. Public for its table of cases.
  @doc false
  def cost_basis_stretches(quotes, series, split_events) do
    if Enum.any?(series, &(Decimal.compare(&1.quantity, 0) == :gt and is_nil(&1.cost_basis))) do
      []
    else
      series
      |> Enum.map(&display_basis_point(&1, split_events))
      |> Enum.reduce({[], []}, &add_to_stretch/2)
      |> close_last_stretch(List.last(quotes))
      |> Enum.map(&clip_stretch(&1, List.first(quotes)))
      |> Enum.reject(&(&1 == []))
      |> Enum.map(&steps/1)
    end
  end

  # The average cost holds from one booking day to the next and changes on
  # the day itself, so the line steps there: it runs level to the new
  # booking's day and drops or rises on it, where a slope between the two
  # days would draw a cost no day had (the closing act's UAT, finding 2).
  defp steps([first | rest]) do
    rest
    |> Enum.reduce({[first], first}, fn point, {acc, previous} ->
      if point.value == previous.value,
        do: {[point | acc], point},
        else: {[point, %{date: point.date, value: previous.value} | acc], point}
    end)
    |> elem(0)
    |> Enum.reverse()
  end

  # The chart draws only the points inside its range, and the points sit on
  # booking days: a stretch held since before the range's first quote
  # starts there, at the average cost in effect that day, rather than at
  # its first booking inside the range (or, with none, not at all). A
  # stretch that ended before the range is not drawn.
  defp clip_stretch(points, nil), do: points

  defp clip_stretch(points, %{date: from}) do
    {before, inside} = Enum.split_with(points, &(Date.compare(&1.date, from) == :lt))

    case {before, inside} do
      {_before, []} -> []
      {[], inside} -> inside
      {_before, [%{date: ^from} | _] = inside} -> inside
      {before, inside} -> [%{date: from, value: List.last(before).value} | inside]
    end
  end

  # `{closed_stretches, open_stretch}`, both newest first.
  defp add_to_stretch(%{value: nil, date: date}, {closed, [%{value: value} | _] = open}),
    do: {[Enum.reverse([%{date: date, value: value} | open]) | closed], []}

  defp add_to_stretch(%{value: nil}, {closed, []}), do: {closed, []}
  defp add_to_stretch(point, {closed, open}), do: {closed, [point | open]}

  defp close_last_stretch({closed, []}, _last_quote), do: Enum.reverse(closed)

  defp close_last_stretch({closed, open}, nil),
    do: Enum.reverse([Enum.reverse(open) | closed])

  defp close_last_stretch({closed, [%{value: value} | _] = open}, last_quote),
    do: Enum.reverse([Enum.reverse([%{date: last_quote.date, value: value} | open]) | closed])

  # Each point carries the raw (as-traded) basis of its own day, but the
  # chart's price series is display basis — rebase by the cumulative ratio
  # of all strictly-later split events, exactly like a raw close (E17
  # review, finding 1b). Float conversion happens only here, at the chart
  # boundary.
  defp display_basis_point(%{date: date, avg_cost: %Decimal{} = value}, split_events) do
    %{
      date: date,
      value:
        value
        |> QuoteAdjustment.display_close(date, :raw, split_events)
        |> Decimal.to_float()
    }
  end

  defp display_basis_point(%{date: date}, _split_events), do: %{date: date, value: nil}

  # #824 (ADR-0047, design pick D1-A): the metric grid under the chart.
  #
  # ONE period control: the windowed metrics follow the chart's own range
  # buttons, snapped to the nearest stored window at or below the range —
  # the engine's windows are fixed by ADR-0047 §3 and a fourth one would be a
  # change to that record, not to this screen. Each cell says which window it
  # used, so the snap is disclosed rather than hidden.
  attr(:block, :map, required: true)
  attr(:range, :string, required: true)
  attr(:custom_range, :any, default: nil)

  defp metric_grid(assigns) do
    {day_window, month_window} = metric_windows(assigns.range, assigns.custom_range)

    assigns =
      assigns
      |> assign(:day_window, day_window)
      |> assign(:month_window, month_window)

    ~H"""
    <dl id="detail-metrics" class="overview-metrics" data-role="detail-metrics">
      <.metric_cell label={gettext("SMA 50")} metric={@block.metrics.sma_50} kind={:average} />
      <.metric_cell label={gettext("SMA 200")} metric={@block.metrics.sma_200} kind={:average} />
      <.metric_cell
        label={gettext("Volatility")}
        metric={@block.metrics.volatility[@day_window]}
        kind={:magnitude}
        window_name={metric_window_name(@day_window)}
      />
      <.metric_cell
        label={gettext("Max drawdown")}
        metric={@block.metrics.max_drawdown[@day_window]}
        kind={:ratio}
        window_name={metric_window_name(@day_window)}
      />
      <.metric_cell
        label={gettext("Momentum")}
        metric={@block.metrics.momentum[@month_window]}
        kind={:ratio}
        window_name={metric_window_name(@month_window)}
        signed
      />
      <.extremes_cell metric={@block.metrics.distance_to_extremes} />
    </dl>
    <%!-- I1 (board ux-design-2026-11-03-sprint23-i1 ① ②, reading 1): the
         line keeps the input series and its currency; the gap rule, the
         volatility's formula and "reported, not evaluated" are true for
         every security and sit in the ⓘ that ends it (the tab has no
         heading). Each cell keeps its window and observation count. --%>
    <div class="detail-tab-hint" data-role="metrics-basis">
      <%= gettext("Over this security's own split-adjusted closes in %{currency}, never converted.",
        currency: @block.currency_code
      ) %>
      <AppShell.section_info>
        <:line>
          <%= gettext(
            "A day without a stored close produces no return observation, so nothing is carried forward and differenced."
          ) %>
        </:line>
        <:line>
          <%= gettext(
            "Volatility is the population standard deviation of the window's daily returns, annualized by the square root of 252."
          ) %>
        </:line>
        <:line>
          <%= gettext("Reported, not evaluated: no signal, rating or recommendation is derived here.") %>
        </:line>
      </AppShell.section_info>
    </div>
    """
  end

  attr(:label, :string, required: true)
  attr(:metric, :map, required: true)
  attr(:kind, :atom, required: true)
  attr(:window_name, :string, default: nil)
  # A drawdown is always negative, so a sign colour there says nothing; the
  # other ratios are signed returns and carry it.
  attr(:signed, :boolean, default: false)

  defp metric_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="metric-cell">
      <dt><%= @label %></dt>
      <%!-- A signed figure carries the sign colour here too: the same
           `.overview-metric` grid one tab over already does, and two tabs of
           one pane disagreeing is what a reader notices. A drawdown is
           always negative, so colour adds nothing and is not applied. --%>
      <dd class={@signed and not @metric.insufficient_data and shown_percent_class(@metric.value)}>
        <%= if @metric.insufficient_data do %>
          <span data-role="metric-na"><%= gettext("not computable") %></span>
        <% else %>
          <%= metric_value(@metric.value, @kind) %>
          <small :if={@kind == :average and @metric[:distance_pct]} class="overview-metric__unit">
            <%= signed_ratio(@metric.distance_pct) %>
          </small>
        <% end %>
        <small class="overview-metric__sub">
          <span :if={@window_name} data-role="metric-window-name"><%= @window_name %></span>
          <span :if={@window_name}>·</span>
          <span data-role="metric-window"><%= metric_window_label(@metric.window) %></span>
          ·
          <span data-role="metric-observations">
            <%= ngettext("%{count} observation", "%{count} observations", @metric.observations,
              count: @metric.observations
            ) %>
          </span>
        </small>
      </dd>
    </div>
    """
  end

  attr(:metric, :map, required: true)

  defp extremes_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="metric-cell">
      <dt><%= gettext("52-week range") %></dt>
      <dd class={not @metric.insufficient_data and pnl_class(@metric.distance_to_high_pct)}>
        <%= if @metric.insufficient_data do %>
          <span data-role="metric-na"><%= gettext("not computable") %></span>
        <% else %>
          <%= signed_ratio(@metric.distance_to_high_pct) %>
          <small class="overview-metric__unit">
            <%= gettext("to high") %> · <%= signed_ratio(@metric.distance_to_low_pct) %> <%= gettext(
              "to low"
            ) %>
          </small>
        <% end %>
        <small class="overview-metric__sub">
          <span data-role="metric-window"><%= metric_window_label(@metric.window) %></span>
          ·
          <span data-role="metric-observations">
            <%= ngettext("%{count} observation", "%{count} observations", @metric.observations,
              count: @metric.observations
            ) %>
          </span>
        </small>
      </dd>
    </div>
    """
  end

  defp load_metric_block(security_id) do
    case SecurityMetrics.for_security(security_id) do
      {:ok, block} -> block
      {:error, :not_found} -> nil
    end
  end

  # A custom range has no stored counterpart, so it falls to the widest
  # window rather than pretending to follow it.
  defp metric_windows(_range, %{} = _custom), do: {"365d", "12m"}
  defp metric_windows("1M", _custom), do: {"30d", "3m"}
  defp metric_windows("3M", _custom), do: {"90d", "3m"}
  defp metric_windows("6M", _custom), do: {"90d", "6m"}
  defp metric_windows(_range, _custom), do: {"365d", "12m"}

  # DESIGN.md → security-metric-grid.period: the cell NAMES the window it
  # used. A date range alone is not the disclosure the snap needs — a reader
  # who picked 6M would have to subtract two ISO dates to learn the figure is
  # a 90-day one.
  defp metric_window_name("30d"), do: gettext("30 days")
  defp metric_window_name("90d"), do: gettext("90 days")
  defp metric_window_name("365d"), do: gettext("365 days")
  defp metric_window_name("3m"), do: gettext("3 months")
  defp metric_window_name("6m"), do: gettext("6 months")
  defp metric_window_name("12m"), do: gettext("12 months")
  defp metric_window_name(nil), do: nil

  defp metric_window_label(nil), do: gettext("no window measured")

  defp metric_window_label(%{start_date: from, end_date: to}),
    do: "#{Format.date(from)} – #{Format.date(to)}"

  defp metric_value(nil, _kind), do: "—"
  defp metric_value(value, :average), do: Format.decimal(value, 2)
  defp metric_value(value, :ratio), do: signed_ratio(value)
  # Volatility is a magnitude, not a direction: a leading "+" reads it as a
  # gain. The signed rendering is for the returns beside it.
  defp metric_value(value, :magnitude), do: "#{Format.percent(value)}%"

  defp signed_ratio(nil), do: "—"

  # The sign is the one the one-decimal percent shows (#1149): "0,0%", never
  # "+0,0%".
  defp signed_ratio(%Decimal{} = value), do: "#{Format.signed_percent(value)}%"

  # The date a calendar fact could fall on, said the way it is known: a single
  # day, a range, or a month — each in the page's language (Sprint 19 U3).
  defp event_date_label(%SecurityEvent{timing: :window, date: from, date_end: to}),
    do: "#{Format.date(from)} – #{Format.date(to)}"

  defp event_date_label(%SecurityEvent{timing: :month, date: date}), do: Format.month(date)

  defp event_date_label(%SecurityEvent{date: date}), do: Format.date(date)

  defp detail_tabs do
    [
      {"overview", gettext("Overview")},
      {"chart", gettext("Chart")},
      {"transactions", gettext("Transactions")},
      {"trades", gettext("Trades")},
      {"quotes", gettext("Quotes")},
      {"holdings", gettext("Holdings")},
      {"classifications", gettext("Classifications")},
      {"research", gettext("Research")},
      # S28 N8 (ADR-0056 §10; board ux-design-2026-11-08-sprint28/01): the
      # security's stories beside its research log, where a story is kept.
      {"news", gettext("News")},
      # Sprint 26 V1 (board ux-design-2026-11-06-sprint26-f1, judgment call
      # 1): a prediction points at a research entry, so the two stand
      # together; the row scrolls since #817.
      {"predictions", gettext("Predictions")},
      # #828 (design pick D2-B): the ninth tab, and the one new tab the
      # sprint's budget allowed. #817 landed first so the D6 scroll-snap and
      # edge fade keep it reachable in a ~360 px pane.
      # EXPERIENCE.md, Bilingual domain labels: a source string is English
      # and its German translation is German. "Termine" is not a term of art,
      # so the English UI would have shown one German tab among eight English
      # ones (closing-act finding). The German label is unchanged.
      {"events", gettext("Dates")}
    ]
  end

  defp tab_param(tab) when tab == @default_tab, do: nil
  defp tab_param(tab), do: tab

  defp selected?(nil, _row), do: false
  defp selected?(%Security{id: id}, row), do: id == security_id(row)

  defp visible_fields(visible, classification_specs) when is_list(visible) do
    visible
    |> Enum.map(&column_field(&1, classification_specs))
    |> Enum.reject(&is_nil/1)
  end

  defp column_field({:classification, _id, _level} = key, classification_specs),
    do: classification_field(key, classification_specs)

  defp column_field(key, _classification_specs) when is_atom(key), do: SecurityFields.get(key)

  # A classification column (#565) is a virtual field: value attached into the
  # row's metrics map by `attach_classification_columns/1`, so `:metric` is the
  # source and the shared render/sort plumbing applies. Not filterable —
  # like the quote-metric columns, filters stay registry-backed in v1.
  defp classification_field({:classification, id, level} = key, classification_specs) do
    case Enum.find(classification_specs, &(&1.classification.id == id)) do
      %{classification: classification, levels: levels} when level <= levels ->
        %Field{
          key: key,
          label: classification_column_label(classification, level, levels),
          type: :string,
          source: :metric,
          group: :classifications,
          sortable?: true,
          filterable?: false,
          operators: [],
          render_hint: :text
        }

      _ ->
        nil
    end
  end

  defp classification_column_label(classification, _level, 1),
    do: ClassificationName.display(classification)

  defp classification_column_label(classification, level, _levels) do
    gettext("%{name} (level %{level})",
      name: ClassificationName.display(classification),
      level: level
    )
  end

  # The picker's groups (#850 moved the component to `PortfolixirWeb`; the
  # securities list keeps its grouping): the registry's own groups in their
  # fixed order, then one entry per classification tree and level (#565),
  # custom and built-in alike.
  defp column_groups(classification_columns) do
    registry =
      SecurityFields.all()
      |> Enum.group_by(& &1.group)
      |> Enum.sort_by(fn {group, _} -> column_group_order(group) end)
      |> Enum.map(fn {group, fields} ->
        {column_group_label(group), Enum.map(fields, &{Atom.to_string(&1.key), &1.label})}
      end)

    classifications =
      for spec <- classification_columns, level <- 1..spec.levels do
        {"classification:#{spec.classification.id}:#{level}",
         classification_column_label(spec, level)}
      end

    registry ++ [{gettext("Classifications"), classifications}]
  end

  defp column_group_order(:stammdaten), do: 0
  defp column_group_order(:kurse), do: 1
  defp column_group_order(:online_quelle), do: 2
  defp column_group_order(:sonstiges), do: 3
  defp column_group_order(_), do: 99

  defp column_group_label(:stammdaten), do: gettext("Core data")
  defp column_group_label(:kurse), do: gettext("Prices")
  defp column_group_label(:online_quelle), do: gettext("Online source")
  defp column_group_label(:sonstiges), do: gettext("Other")
  defp column_group_label(other), do: to_string(other)

  defp classification_column_label(%{classification: classification, levels: 1}, _level),
    do: ClassificationName.display(classification)

  defp classification_column_label(%{classification: classification}, level) do
    gettext("%{name} (level %{level})",
      name: ClassificationName.display(classification),
      level: level
    )
  end

  defp column_key_string(key) when is_atom(key), do: Atom.to_string(key)

  defp column_key_string({:classification, id, level}), do: "classification:#{id}:#{level}"

  # Maps a client-supplied column key string to a registry atom or a validated
  # `{:classification, id, level}` tuple; unknown or stale keys become nil.
  # Never mints atoms.
  defp safe_column_key(key, classification_specs) when is_binary(key) do
    case safe_column_atom(key) do
      nil -> parse_classification_key(key, classification_specs)
      atom -> atom
    end
  end

  defp safe_column_key(_key, _classification_specs), do: nil

  defp parse_classification_key("classification:" <> rest, classification_specs) do
    with [id_str, level_str] <- String.split(rest, ":"),
         {:ok, id} <- LiveParam.fetch_id(id_str),
         level when is_integer(level) <- LiveParam.integer(level_str, 1..@max_tree_level),
         %Field{} = field <-
           classification_field({:classification, id, level}, classification_specs) do
      field.key
    else
      _ -> nil
    end
  end

  defp parse_classification_key(_key, _classification_specs), do: nil

  defp first_visible_key([%Field{key: key} | _]), do: key
  defp first_visible_key(_), do: :name

  defp security_id(%SecurityWithMetrics{security: security}), do: security.id
  defp security_id(%{id: id}), do: id

  defp security_from_row(%SecurityWithMetrics{security: security}), do: security
  defp security_from_row(%Security{} = security), do: security

  # The closing act, UAT-13: the listed rows with, per twin — a name another
  # listed security carries — the ISIN (else ticker, else number) its row
  # menu is named with, so two twins' kebabs never share a name.
  defp assign_securities(socket, rows) do
    socket
    |> assign(:securities, rows)
    |> assign(:twin_tags, SecurityNames.tags(Enum.map(rows, &security_from_row/1)))
  end

  # A logo is only ever served from this instance (#766): a stored path with a
  # scheme or a protocol-relative prefix is not rendered.
  defp local_logo_path(path) when is_binary(path) do
    lowered = String.downcase(path)

    if String.contains?(lowered, "://") or String.starts_with?(lowered, "//") or
         String.starts_with?(lowered, "data:") or String.starts_with?(lowered, "javascript:") do
      nil
    else
      path
    end
  end

  defp local_logo_path(_path), do: nil

  attr(:security, :any, required: true)
  attr(:variant, :string, default: "row")

  defp security_logo(assigns) do
    attributes = assigns.security.attributes || %{}

    # A path whose file the reconciliation found gone (#933) renders the
    # fallback, never a broken image.
    path =
      if attributes["logo_file_missing"] == true,
        do: nil,
        else: local_logo_path(attributes["logo_path"])

    fallback = security_logo_fallback(assigns.security)

    assigns =
      assigns
      |> assign(:path, path)
      |> assign(:fallback, fallback)

    ~H"""
    <%= if @path do %>
      <img class={"security-logo security-logo--#{@variant}"} src={@path} alt="" loading="lazy" />
    <% else %>
      <%= case @fallback do %>
        <% {:flag, flag} -> %>
          <span
            class={"security-logo security-logo--#{@variant} security-logo--flag"}
            aria-hidden="true"
          >
            <%= flag %>
          </span>
        <% {:initial, initial} -> %>
          <span
            class={"security-logo security-logo--#{@variant} security-logo--initial"}
            aria-hidden="true"
          >
            <%= initial %>
          </span>
      <% end %>
    <% end %>
    """
  end

  defp security_logo_fallback(%Security{isin: isin, name: name} = security)
       when is_binary(isin) do
    asset_class = Security.effective_asset_class(security)

    case isin_country_code(isin) do
      <<a, b>> when asset_class in ["bond", "government_bond"] -> {:flag, country_flag(a, b)}
      _ -> {:initial, initial_letter(name)}
    end
  end

  defp security_logo_fallback(%Security{name: name}), do: {:initial, initial_letter(name)}

  # #1334: a flag only for a prefix that is an ISO 3166-1 country. An ISIN's
  # first two letters can be no country at all — "XS" (international, held
  # through Euroclear or Clearstream), "EU" (the European Union) — and those
  # take the initial, never a flag that stands for no country.
  @iso_3166_alpha2 ~w(
    AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ
    BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ BR BS BT BV BW BY BZ
    CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ
    DE DJ DK DM DO DZ
    EC EE EG EH ER ES ET
    FI FJ FK FM FO FR
    GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS GT GU GW GY
    HK HM HN HR HT HU
    ID IE IL IM IN IO IQ IR IS IT
    JE JM JO JP
    KE KG KH KI KM KN KP KR KW KY KZ
    LA LB LC LI LK LR LS LT LU LV LY
    MA MC MD ME MF MG MH MK ML MM MN MO MP MQ MR MS MT MU MV MW MX MY MZ
    NA NC NE NF NG NI NL NO NP NR NU NZ
    OM
    PA PE PF PG PH PK PL PM PN PR PS PT PW PY
    QA
    RE RO RS RU RW
    SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV SX SY SZ
    TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ
    UA UG UM US UY UZ
    VA VC VE VG VI VN VU
    WF WS
    YE YT
    ZA ZM ZW
  )

  defp isin_country_code(isin) do
    code =
      isin
      |> String.trim()
      |> String.slice(0, 2)
      |> String.upcase()

    if code in @iso_3166_alpha2, do: code
  end

  defp country_flag(a, b) do
    <<0x1F1E6 + a - ?A::utf8, 0x1F1E6 + b - ?A::utf8>>
  end

  defp initial_letter(nil), do: "?"

  defp initial_letter(name) when is_binary(name) do
    name
    |> String.trim()
    |> String.first()
    |> case do
      nil -> "?"
      letter -> String.upcase(letter)
    end
  end

  defp initial_letter(_), do: "?"

  defp sort_marker({key, :asc}, key), do: " ↑"
  defp sort_marker({key, :desc}, key), do: " ↓"
  defp sort_marker(_, _), do: ""

  # The asset-class cell is the one place stored and effective have to be told
  # apart (#700). The decision, which #705's API/MCP predicates must match:
  #
  #   * the DISPLAY is the EFFECTIVE class, because that is what valuation and
  #     the classification trees already use -- showing the stored NULL instead
  #     would make this list disagree with the allocation;
  #   * the COUNT, the FILTER and the QUICK-ASSIGN affordance are keyed on the
  #     STORED class, because an inferred class is a guess rather than a stated,
  #     auditable fact. Keying them on effective is what made the surface
  #     contradict itself: the dashboard counted stored NULLs and opened a list
  #     in which every row already showed a class, and the quick-assign control
  #     -- which only rendered on a nil cell -- therefore never appeared, so
  #     #561's remediation loop could not open.
  #
  # A derived class is marked as derived rather than shown as if stated, and the
  # marking never rides on colour alone: it carries a real-text qualifier before
  # the value in document order plus a data attribute, so it survives
  # `forced-colors: active` (DESIGN.md → Value slot, binding since 2026-08-05).
  #
  # #833 (closing-act design finding): a money or percent column is numeric,
  # so its header and cells take `.num` and the generic rule aligns them.
  defp numeric_column?(%Field{render_hint: hint}),
    do: hint in [:money, :money_signed, :percent_signed]

  defp numeric_column?(_column), do: false

  defp render_cell(%Field{key: :asset_class} = field, row),
    do: asset_class_cell(field, row, "quick-assign")

  # #1365 (Sprint 26 M1): the badge, code and signed cells are HEEx, which
  # escapes every value by construction; no clause builds markup with raw/1
  # (Sobelow's XSS.Raw), and a test keeps it so.
  defp render_cell(%Field{render_hint: :badge, key: key} = field, security) do
    case SecurityFields.value(field, security) do
      nil ->
        ""

      value ->
        assigns = %{label: display_value(key, value)}

        ~H"""
        <span class="badge"><%= @label %></span>
        """
    end
  end

  defp render_cell(%Field{render_hint: :code, key: key} = field, security) do
    case SecurityFields.value(field, security) do
      nil ->
        ""

      value ->
        assigns = %{label: display_value(key, value)}

        ~H"""
        <code><%= @label %></code>
        """
    end
  end

  defp render_cell(%Field{render_hint: :checkbox} = field, security) do
    case SecurityFields.value(field, security) do
      true -> <<0xE2, 0x9C, 0x93>>
      _ -> ""
    end
  end

  # A stale close is marked where it is read (issue 789): the price keeps its
  # cell and the marker takes the line under it.
  defp render_cell(%Field{key: :latest_price} = field, %SecurityWithMetrics{} = row) do
    case SecurityFields.value(field, row) do
      nil ->
        ""

      value ->
        price = Format.decimal(decimal_for_display(value), 2)

        if stale_quote_row?(row) do
          assigns = %{price: price, date: row.metrics.latest_price_date}

          ~H"""
          <span class="quote-stale-cell"><%= @price %><AppShell.quote_stale date={@date} /></span>
          """
        else
          price
        end
    end
  end

  defp render_cell(%Field{render_hint: :money} = field, security) do
    case SecurityFields.value(field, security) do
      nil -> ""
      value -> Format.decimal(decimal_for_display(value), 2)
    end
  end

  defp render_cell(%Field{render_hint: :money_signed} = field, security) do
    case SecurityFields.value(field, security) do
      nil ->
        ""

      value ->
        if stale_change?(field, security) do
          "—"
        else
          assigns = %{
            class: decimal_class(value, 2),
            formatted: Format.signed_decimal(decimal_for_display(value), 2)
          }

          ~H"""
          <span class={@class}><%= @formatted %></span>
          """
        end
    end
  end

  # A trailing return without a figure (no year of closes, or a newest close
  # on or before the window's cutoff: ADR-0047, amendment of 2026-12-12,
  # point 1) prints the dash the Overview's 1Y tile prints, one form for
  # every missing figure of the two columns.
  defp render_cell(%Field{key: key} = field, security)
       when key in [:performance_1m, :performance_1y] do
    case decimal_for_display(SecurityFields.value(field, security)) do
      nil -> "—"
      decimal -> percent_figure(decimal)
    end
  end

  defp render_cell(%Field{render_hint: :percent_signed} = field, security) do
    case SecurityFields.value(field, security) do
      nil ->
        ""

      value ->
        case decimal_for_display(value) do
          nil -> ""
          decimal -> if stale_change?(field, security), do: "—", else: percent_figure(decimal)
        end
    end
  end

  defp render_cell(%Field{render_hint: :date} = field, security) do
    case SecurityFields.value(field, security) do
      nil -> ""
      %Date{} = d -> Format.date(d)
      other -> to_string(other)
    end
  end

  defp render_cell(field, security) do
    case SecurityFields.value(field, security) do
      nil -> ""
      value -> display_value(field.key, value)
    end
  end

  # value is a fractional decimal (0.05 → +5.0%). #1201 (board 02 ⑦, found
  # while drawing 4): the Overview tab's form, one decimal with the sign glued
  # on, coloured by the percent as shown, here and in the phone row's day
  # change.
  defp percent_figure(decimal) do
    assigns = %{class: percent_figure_class(decimal), formatted: signed_pa(decimal)}

    ~H"""
    <span class={@class}><%= @formatted %></span>
    """
  end

  # The one staleness rule (issue 789), in two readings that must not be
  # confused. The *marker* is a finding, and a retired security's stopped feed
  # is expected, so it carries none (the same exception the filter makes). The
  # *close* is either old or it is not, retired or otherwise — and a day change
  # computed from an old close is not a day change on any row, which is the
  # figure #789 set out to suppress.
  defp stale_quote_row?(%SecurityWithMetrics{security: security, metrics: metrics}),
    do: stale_quote?(security, metrics)

  defp stale_quote_row?(_row), do: false

  defp stale_quote?(%{is_retired: true}, _metrics), do: false

  defp stale_quote?(_security, metrics), do: stale_close?(metrics)

  defp stale_close?(metrics),
    do: DataQuality.stale_quote?(metrics[:latest_price_date], Portfolixir.Clock.today())

  # A change computed from a stale close is no day change (issue 789) — on a
  # retired row too, which has no marker but does have an old close.
  defp stale_change?(%Field{key: key}, %SecurityWithMetrics{metrics: metrics})
       when key in [:day_change_abs, :day_change_pct],
       do: stale_close?(metrics)

  defp stale_change?(_field, _row), do: false

  # The chip families (#717 D2), one markup rendered twice: as the row above
  # the table (prefix "sec", layout :row — the ids the tests and the docs
  # know) and inside the phone sheet (#800: prefix "sheet", layout :sheet —
  # every family stacked under its name). One source, so the two cannot
  # drift apart.
  attr(:prefix, :string, required: true)
  attr(:layout, :atom, required: true)
  attr(:holding_status, :string, required: true)
  attr(:filters, :list, required: true)
  attr(:dq, :any, required: true)
  attr(:chip_currencies, :list, required: true)
  attr(:cur, :list, required: true)
  attr(:chip_classes, :list, required: true)
  attr(:class, :list, required: true)
  attr(:since, :any, required: true)
  attr(:open_popover, :any, required: true)

  defp filter_families(assigns) do
    assigns =
      assigns
      |> assign(:since_id, family_id(assigns.prefix, "changed-since-chips"))
      |> assign(:more_id, family_id(assigns.prefix, "more-filters-toggle"))

    ~H"""
    <%= if @layout == :row do %>
      <%!-- Issue 1435 (Sprint 29 L2; board
           ux-design-2026-11-12-sprint29/06-control-bar ③): the row is a bar
           of labelled controls folded into its label column, one line per
           family, every family named as the phone's sheet names it
           („Bestand“ and „Datenqualität“ gained theirs), each family's
           chips wrapping inside the control column, „Weitere Filter“ last
           in that column. --%>
      <ControlBar.bar
        id="securities-filter-chips"
        fold={:always}
        role="group"
        aria-label={gettext("Filter the list")}
      >
        <:group label={gettext("Holding")} label_id="sec-family-holding">
          <span class="filter-chips" role="group" aria-labelledby="sec-family-holding">
            <.holding_chips prefix={@prefix} holding_status={@holding_status} />
          </span>
        </:group>
        <:group label={gettext("Data quality")} label_id="sec-family-dq">
          <span class="filter-chips" role="group" aria-labelledby="sec-family-dq">
            <.dq_chips prefix={@prefix} filters={@filters} dq={@dq} />
          </span>
        </:group>
        <:group :if={length(@chip_currencies) > 1} label={gettext("Currency")} label_id="sec-family-cur">
          <span class="filter-chips" role="group" aria-labelledby="sec-family-cur">
            <.currency_chips prefix={@prefix} chip_currencies={@chip_currencies} cur={@cur} />
          </span>
        </:group>
        <:group :if={@chip_classes != []} label={gettext("Asset class")} label_id="sec-family-class">
          <span class="filter-chips" role="group" aria-labelledby="sec-family-class">
            <.class_chips prefix={@prefix} chip_classes={@chip_classes} class={@class} />
          </span>
        </:group>
        <:group label={gettext("Changed since")} label_id="sec-family-since">
          <ChangedSince.chips id={@since_id} since={@since} label_id="sec-family-since" />
        </:group>
        <:group>
          <.more_filters_button
            more_id={@more_id}
            open_popover={@open_popover}
            filters={@filters}
            dq={@dq}
          />
        </:group>
      </ControlBar.bar>
    <% else %>
      <div class="filter-sheet__families" role="group" aria-label={gettext("Filter the list")}>
        <.family label={gettext("Holding")}>
          <.holding_chips prefix={@prefix} holding_status={@holding_status} />
        </.family>
        <.family label={gettext("Data quality")}>
          <.dq_chips prefix={@prefix} filters={@filters} dq={@dq} />
        </.family>
        <.family :if={length(@chip_currencies) > 1} label={gettext("Currency")}>
          <.currency_chips prefix={@prefix} chip_currencies={@chip_currencies} cur={@cur} />
        </.family>
        <.family :if={@chip_classes != []} label={gettext("Asset class")}>
          <.class_chips prefix={@prefix} chip_classes={@chip_classes} class={@class} />
        </.family>
        <div class="filter-sheet__family" data-role="filter-family">
          <div class="filter-chips filter-chips--wrap">
            <ChangedSince.chips id={@since_id} since={@since} />
          </div>
        </div>
        <.family label={gettext("More filters")} heading={false}>
          <.more_filters_button
            more_id={@more_id}
            open_popover={@open_popover}
            filters={@filters}
            dq={@dq}
          />
        </.family>
      </div>
    <% end %>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:holding_status, :string, required: true)

  defp holding_chips(assigns) do
    ~H"""
    <button
      type="button"
      id={"#{@prefix}-chip-held"}
      class={["filter-chip", @holding_status == "held" && "is-active"]}
      aria-pressed={to_string(@holding_status == "held")}
      phx-click="set_holding_status"
      phx-value-status={if @holding_status == "held", do: "all", else: "held"}
    >
      <%= gettext("Held") %>
    </button>
    <button
      type="button"
      id={"#{@prefix}-chip-not_held"}
      class={["filter-chip", @holding_status == "not_held" && "is-active"]}
      aria-pressed={to_string(@holding_status == "not_held")}
      phx-click="set_holding_status"
      phx-value-status={if @holding_status == "not_held", do: "all", else: "not_held"}
    >
      <%= gettext("Not held") %>
    </button>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:filters, :list, required: true)
  attr(:dq, :any, required: true)

  defp dq_chips(assigns) do
    ~H"""
    <%!-- Keyed on the STORED class (#700): the one-tap form of the
         canonical filter[]=asset_class:is_nil URL. --%>
    <button
      type="button"
      id={"#{@prefix}-chip-unclassified"}
      class={["filter-chip", unclassified_active?(@filters) && "is-active"]}
      aria-pressed={to_string(unclassified_active?(@filters))}
      phx-click="toggle_unclassified"
    >
      <%= gettext("Unclassified") %>
    </button>
    <%= for {id, label} <- dq_chip_options() do %>
      <button
        type="button"
        id={"#{@prefix}-chip-#{id}"}
        class={["filter-chip", @dq == id && "is-active"]}
        aria-pressed={to_string(@dq == id)}
        phx-click="set_dq_chip"
        phx-value-dq={id}
      >
        <%= label %>
      </button>
    <% end %>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:chip_currencies, :list, required: true)
  attr(:cur, :list, required: true)

  defp currency_chips(assigns) do
    ~H"""
    <%= for currency <- @chip_currencies do %>
      <button
        type="button"
        id={"#{@prefix}-chip-cur-#{currency}"}
        class={["filter-chip", currency in @cur && "is-active"]}
        aria-pressed={to_string(currency in @cur)}
        phx-click="toggle_chip_family"
        phx-value-family="cur"
        phx-value-option={currency}
      >
        <%= currency %>
      </button>
    <% end %>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:chip_classes, :list, required: true)
  attr(:class, :list, required: true)

  defp class_chips(assigns) do
    ~H"""
    <%= for code <- @chip_classes do %>
      <button
        type="button"
        id={"#{@prefix}-chip-class-#{code}"}
        class={["filter-chip", code in @class && "is-active"]}
        aria-pressed={to_string(code in @class)}
        phx-click="toggle_chip_family"
        phx-value-family="class"
        phx-value-option={code}
      >
        <%= AssetClasses.label(code) %>
      </button>
    <% end %>
    """
  end

  attr(:more_id, :string, required: true)
  attr(:open_popover, :any, required: true)
  attr(:filters, :list, required: true)
  attr(:dq, :any, required: true)

  # The demoted builder (D2): a quiet control, not a tenth chip; the count
  # keeps demotion from hiding active state.
  defp more_filters_button(assigns) do
    ~H"""
    <button
      type="button"
      id={@more_id}
      class={["more-filters-link", @open_popover == :filter && "is-active"]}
      phx-click="toggle_popover"
      phx-value-popover="filter"
      aria-expanded={to_string(@open_popover == :filter)}
    >
      <AppShell.icon name={:filter} />
      <%= gettext("More filters") %>
      <span
        :if={more_filters_count(@filters, @dq) > 0}
        class="badge"
        data-role="more-filters-count"
      >
        <%= more_filters_count(@filters, @dq) %>
      </span>
    </button>
    """
  end

  # One family of chips in the phone's sheet: a block headed by its name.
  attr(:label, :string, required: true)
  attr(:heading, :boolean, default: true)
  slot(:inner_block, required: true)

  defp family(assigns) do
    ~H"""
    <div class="filter-sheet__family" data-role="filter-family">
      <span :if={@heading} class="filter-sheet__label"><%= @label %></span>
      <div class="filter-chips filter-chips--wrap"><%= render_slot(@inner_block) %></div>
    </div>
    """
  end

  # The row keeps the ids it has had since #717; the sheet's copies carry
  # the prefix.
  defp family_id("sec", base), do: base
  defp family_id(prefix, base), do: "#{prefix}-#{base}"

  # The Filter control's count (#800): every active chip, family by family,
  # plus the builder's conditions.
  defp active_chip_count(assigns) do
    Enum.count(
      [
        assigns.holding_status != @default_holding_status,
        unclassified_active?(assigns.filters),
        assigns.dq != nil,
        assigns.since != nil
      ],
      & &1
    ) +
      length(assigns.cur) + length(assigns.class) + builder_filter_count(assigns.filters)
  end

  # The phone row's identifier line (#799): ticker · ISIN, the currency
  # where a security carries neither.
  defp phone_identifiers(%Security{} = security) do
    case Enum.reject([security.ticker_symbol, security.isin], &(&1 in [nil, ""])) do
      # The currency is the price's suffix on every row, so a security with
      # neither identifier says so rather than borrowing it.
      [] -> gettext("no identifier")
      parts -> Enum.join(parts, " · ")
    end
  end

  # The phone row's figures (#799): the price, and under it the day change —
  # or the stale marker instead of a change computed from a stale close
  # (issue 789), or "—" where nothing prices the row.
  defp phone_price(row) do
    case SecurityFields.value(SecurityFields.get!(:latest_price), row) do
      nil -> gettext("no price")
      value -> Format.decimal(decimal_for_display(value), 2)
    end
  end

  defp phone_priced?(row),
    do: not is_nil(SecurityFields.value(SecurityFields.get!(:latest_price), row))

  defp phone_change(row) do
    cond do
      # A stale close on a row that carries the finding: the marker replaces
      # the change it would otherwise be computed from.
      stale_quote_row?(row) ->
        assigns = %{date: row.metrics.latest_price_date}

        ~H"""
        <AppShell.quote_stale date={@date} />
        """

      # A retired row carries no marker, but its old close is still no basis
      # for a day change.
      stale_close?(row.metrics) ->
        "—"

      true ->
        case render_cell(SecurityFields.get!(:day_change_pct), row) do
          "" -> "—"
          change -> change
        end
    end
  end

  # The class cell, shared by the table and the phone row (#799): the two
  # render the same badge or remedy, under distinct form ids.
  #
  # R-148: the cell and its quick-assign form are HEEx like the other cells,
  # so every value is escaped by construction, and this page has no raw/1
  # call and no XSS.Raw skip left; securities_render_cell_test.exs holds
  # both, and what each cell reads. Each template is one line because
  # the markup has no whitespace between its elements: a line break between
  # two tags would put a text node there.
  defp asset_class_cell(field, row, form_prefix) do
    case {security_from_row(row).asset_class, SecurityFields.value(field, row)} do
      # Stated by the operator: a plain badge, and no remediation prompt.
      {stored, _effective} when is_binary(stored) ->
        assigns = %{label: AssetClasses.label(stored)}

        ~H"""
        <span class="badge" data-asset-class="stated"><%= @label %></span>
        """

      # Not stated, but derivable: show what we derived, say that we derived it,
      # and still offer the control that turns it into a stated value.
      {nil, effective} when is_binary(effective) ->
        assigns = %{label: AssetClasses.label(effective), row: row, form_prefix: form_prefix}

        ~H"""
        <span class="badge badge--derived" data-asset-class="derived"><span class="visually-hidden"><%= gettext("Derived:") %> </span><span class="badge-derived-marker" aria-hidden="true">≈</span><%= @label %></span><%= quick_assign_form(@row, @form_prefix) %>
        """

      # Neither stated nor derivable.
      {nil, nil} ->
        quick_assign_form(row, form_prefix)
    end
  end

  defp quick_assign_form(row, form_prefix) do
    sec_id = to_string(security_id(row))

    assigns = %{
      form_id: "#{form_prefix}-#{sec_id}",
      sec_id: sec_id,
      options: AssetClasses.options()
    }

    ~H"""
    <form id={@form_id} phx-change="quick_assign_asset_class" phx-value-id={@sec_id} data-swallow-click class="quick-assign-form"><select name="asset_class" class="quick-assign-select" aria-label={gettext("Assign asset class")}><option value="">—</option><option :for={{label, code} <- @options} value={code}><%= label %></option></select></form>
    """
  end

  # Decided on the figure as displayed (#1149): `places` is the precision
  # the cell prints at — two, for the money cells, its one caller — so an
  # amount that reads "0,00" is neutral.
  defp decimal_class(value, places) do
    case value |> decimal_for_display() |> Format.displayed_sign(places) do
      :positive -> "decimal-positive"
      :negative -> "decimal-negative"
      _zero_or_none -> "decimal-neutral"
    end
  end

  defp decimal_for_display(nil), do: nil
  defp decimal_for_display(%Decimal{} = value), do: value
  defp decimal_for_display(value) when is_integer(value), do: Decimal.new(value)

  defp decimal_for_display(value) when is_float(value) do
    Decimal.from_float(value)
  rescue
    _ -> nil
  end

  defp decimal_for_display(value) when is_binary(value) do
    value = String.trim(value)

    if value == "" do
      nil
    else
      Decimal.new(value)
    end
  rescue
    _ -> nil
  end

  defp decimal_for_display(_), do: nil

  defp display_value(:feed, value), do: Feeds.label(value)
  defp display_value(:latest_feed, value), do: Feeds.label(value)

  # Attributes are free-form JSON a provider or a token holder wrote (F29): a
  # scalar reads as text, anything else as an empty cell, never a crash.
  defp display_value(_key, value)
       when is_binary(value) or is_number(value) or is_boolean(value) or is_atom(value),
       do: to_string(value)

  defp display_value(_key, _value), do: ""

  attr(:findings, :list, required: true)

  # #1121 (board 02, N3.2 A): the list the Overview's two-scales count opens
  # says which way each bond is off and what to check — Wealth's two notes,
  # forward first, one per direction present (UX-DR17: consequence and
  # remedy point opposite ways), in one status region between the removable
  # chips and the list. The entries are W2's. The list is catalog-wide on
  # purpose (D-15), so the scope clause reads "wherever it is valued", not
  # Wealth's "in the totals" (J1.2). It names; nothing is converted.
  defp two_scales_notes(assigns) do
    assigns =
      assigns
      |> assign(:forward, Enum.filter(assigns.findings, &(&1.direction == :forward)))
      |> assign(:reverse, Enum.filter(assigns.findings, &(&1.direction == :reverse)))

    ~H"""
    <div
      :if={@findings != []}
      class="securities-dq-notes"
      role="status"
      data-role="securities-dq-notes"
    >
      <AppShell.data_note
        :if={@forward != []}
        severity={:problem}
        data-role="securities-dq-two-scales"
      >
        <%= ngettext(
          "One bond is priced on two scales (quotes around 100, booked price per unit around 1) and counts a hundred times too high wherever it is valued; the return does not show it. Check the quantity of its bookings against the nominal on the statement:",
          "%{count} bonds are priced on two scales (quotes around 100, booked price per unit around 1) and count a hundred times too high wherever they are valued; the return does not show it. Check the quantity of their bookings against the nominal on the statement:",
          length(@forward)
        ) %>
        <DataNotes.two_scales_entries findings={@forward} tab="transactions" />
      </AppShell.data_note>
      <AppShell.data_note
        :if={@reverse != []}
        severity={:problem}
        data-role="securities-dq-two-scales-reverse"
      >
        <%= ngettext(
          "One bond is priced on two scales (quotes around 1, booked price per unit around 100) and counts a hundred times too low wherever it is valued. Check its stored quotes — a quote around 1 is not a percent of face:",
          "%{count} bonds are priced on two scales (quotes around 1, booked price per unit around 100) and count a hundred times too low wherever they are valued. Check their stored quotes — a quote around 1 is not a percent of face:",
          length(@reverse)
        ) %>
        <DataNotes.two_scales_entries findings={@reverse} tab="quotes" />
      </AppShell.data_note>
    </div>
    """
  end

  # #1104 (board 02, N6 A): a condition on a boolean field reads "<field>:
  # ja" / "<field>: nein", one rule for every boolean field, the family
  # chips' "value in the label" (D2). The stored filter stays
  # `is_retired:is_false`.
  defp chip_label(%{key: key, op: op, value: value}) do
    field = SecurityFields.get(key)
    label = (field && field.label) || Atom.to_string(key)

    if op in [:is_true, :is_false] do
      gettext("%{field}: %{value}", field: label, value: FilterPopover.boolean_value_label(op))
    else
      "#{label} #{operator_label(op)} #{format_value(key, value)}"
    end
  end

  defp operator_label(:eq), do: "="
  defp operator_label(:neq), do: "≠"
  defp operator_label(:contains), do: "~"
  defp operator_label(:starts_with), do: "^"
  defp operator_label(:gt), do: ">"
  defp operator_label(:lt), do: "<"
  defp operator_label(:is_nil), do: gettext("is unclassified")
  defp operator_label(other), do: to_string(other)

  defp format_value(:asset_class, value), do: AssetClasses.label(value)
  defp format_value(:feed, value), do: Feeds.label(value)
  defp format_value(:latest_feed, value), do: Feeds.label(value)
  defp format_value(_key, value), do: to_string(value)

  # -- events ---------------------------------------------------------------

  @impl true
  def handle_event("search", %{"query" => query}, socket) do
    query = LiveParam.string(query) || ""

    # `replace: true` — typing must not stack one history entry per keystroke.
    {:noreply,
     push_patch(socket,
       to: securities_path(socket.assigns, tab: :current, override: %{query: query}),
       replace: true
     )}
  end

  # #800: the phone sheet's state is socket state, not URL state — the chips
  # inside it patch the URL exactly as the row's do, and the sheet stays open
  # across those patches.
  def handle_event("open_filter_sheet", _params, socket) do
    {:noreply, assign(socket, :filter_sheet_open?, true)}
  end

  def handle_event("close_filter_sheet", _params, socket) do
    # A builder opened inside the sheet closes with it, so the desktop
    # container does not pop it up behind the list.
    open_popover =
      if socket.assigns.open_popover == :filter, do: nil, else: socket.assigns.open_popover

    {:noreply,
     socket
     |> assign(:filter_sheet_open?, false)
     |> assign(:open_popover, open_popover)}
  end

  # Every family cleared at once; the search and the selection stay.
  def handle_event("reset_filters", _params, socket) do
    {:noreply,
     push_patch(socket,
       to:
         securities_path(socket.assigns,
           tab: :current,
           override: %{
             holding_status: @default_holding_status,
             filters: [],
             dq: nil,
             cur: [],
             class: [],
             since: nil
           }
         )
     )}
  end

  def handle_event("set_holding_status", %{"status" => status}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         securities_path(socket.assigns,
           tab: :current,
           override: %{holding_status: safe_holding_status(status)}
         )
     )}
  end

  def handle_event("set_changed_since", %{"preset" => preset}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         securities_path(socket.assigns,
           tab: :current,
           override: %{since: ChangedSince.toggle_value(socket.assigns.since, preset)}
         )
     )}
  end

  # #717 chip handlers. Each patches the URL — the chips are one-tap forms
  # of URL state, never socket-only state.
  def handle_event("set_dq_chip", %{"dq" => dq}, socket) do
    next = if socket.assigns.dq == dq, do: nil, else: safe_dq(dq)

    {:noreply,
     push_patch(socket,
       to: securities_path(socket.assigns, tab: :current, override: %{dq: next})
     )}
  end

  def handle_event("toggle_unclassified", _params, socket) do
    filters =
      if unclassified_active?(socket.assigns.filters) do
        Enum.reject(socket.assigns.filters, &unclassified_filter?/1)
      else
        socket.assigns.filters ++ [%{key: :asset_class, op: :is_nil, value: false}]
      end

    {:noreply,
     push_patch(socket,
       to: securities_path(socket.assigns, tab: :current, override: %{filters: filters})
     )}
  end

  def handle_event("toggle_chip_family", %{"family" => family, "option" => option}, socket)
      when family in ["cur", "class"] and is_binary(option) do
    key = String.to_existing_atom(family)
    active = Map.fetch!(socket.assigns, key)
    toggled = if option in active, do: List.delete(active, option), else: active ++ [option]

    {:noreply,
     push_patch(socket,
       to: securities_path(socket.assigns, tab: :current, override: %{key => toggled})
     )}
  end

  def handle_event("toggle_popover", %{"popover" => name}, socket) do
    case safe_atom(name) do
      nil ->
        {:noreply, socket}

      key ->
        next = if socket.assigns.open_popover == key, do: nil, else: key

        # The column picker offers classification columns (#565); refresh the
        # specs on open so trees created or deepened meanwhile are offerable.
        socket =
          if next == :columns do
            assign(socket, :classification_columns, Classifications.column_specs())
          else
            socket
          end

        {:noreply, assign(socket, :open_popover, next)}
    end
  end

  def handle_event("close_popover", _params, socket) do
    {:noreply, assign(socket, :open_popover, nil)}
  end

  # The shared picker (#850) sends raw column-key strings; validation against
  # the field registry and the current classification specs happens here
  # (#565), and no atom is minted from them.
  def handle_event("toggle_columns", params, socket) do
    columns =
      params
      |> Map.get("columns", [])
      |> List.wrap()
      |> Enum.filter(&is_binary/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq()
      |> Enum.map(&safe_column_key(&1, socket.assigns.classification_columns))
      |> Enum.reject(&is_nil/1)

    columns = if columns == [], do: SecurityFields.visible_default(), else: columns
    column_strs = Enum.map(columns, &column_key_string/1)

    {:noreply,
     socket
     |> assign(:visible_columns, columns)
     |> load_securities()
     |> push_event("column-prefs-changed", %{key: "securities.columns", columns: column_strs})}
  end

  def handle_event("open_new", _params, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, true)
     |> assign(:open_popover, nil)}
  end

  def handle_event("open_split_wizard", _params, socket) do
    {:noreply, assign(socket, :split_dialog_open?, true)}
  end

  # U1 (#912), A8: the split's delete dialog, opened from "Record split".
  def handle_event("cancel_delete", _params, socket),
    do: {:noreply, assign(socket, :deleting_split, nil)}

  def handle_event("confirm_delete", %{"id" => id_str}, socket) do
    with %{id: id} = deleting <- socket.assigns.deleting_split,
         {:ok, ^id} <- LiveParam.fetch_id(id_str) do
      socket = assign(socket, :deleting_split, nil)

      # The closing act, R5: a split that gained a row stays open, anew.
      result =
        case BookingDeleteDialog.delete(Actor.owner_ui(), deleting) do
          {:ok, message} -> {:note, message}
          {:changed, fresh} -> {:changed, fresh}
          :gone -> {:problem, gettext("That transaction no longer exists.")}
        end

      case result do
        {:changed, fresh} ->
          {:noreply, assign(socket, :deleting_split, fresh)}

        {severity, message} ->
          {:noreply, socket |> put_action_result(severity, message) |> load_detail_data()}
      end
    else
      _stale -> {:noreply, socket}
    end
  end

  # H39: refused server-side while a sync of this page is in flight, whatever
  # the button's DOM state; a catalog sync another window or the scheduled
  # tick runs is refused by `QuoteSync.sync_all/1` and named in the result.
  def handle_event("sync_now", _params, %{assigns: %{sync_running?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("sync_now", _params, socket) do
    parent = self()

    {:ok, task} =
      CappedAsync.start(fn ->
        await_watch()

        result =
          try do
            QuoteSync.sync_all()
          rescue
            exception ->
              Logger.error(
                "QuoteSync.sync_all crashed: " <>
                  Exception.format(:error, exception, __STACKTRACE__)
              )

              sync_crash_result(:crashed)
          catch
            kind, reason ->
              Logger.error("QuoteSync.sync_all exited: #{inspect({kind, reason})}")
              sync_crash_result(:exited)
          end

        send(parent, {:sync_done, result})
      end)

    # The sync button itself signals progress (spins + disabled via
    # `sync_running?`), so we no longer raise a sticky "Syncing…" toast on top.
    # The Quotes tab's release result offers this sync as its next step, so
    # running it is that result's next action.
    {:noreply,
     socket
     |> watch_task(task, {:sync_done, sync_crash_result(:exited)})
     |> assign(:sync_running?, true)
     |> assign(:action_result, nil)
     |> assign(:quotes_release_result, nil)}
  end

  # #1033 (Sprint 18 U5, board ux-design-2026-10-02/07-phone-390, H7.4): the
  # release result's "Sync prices" refills the days just released, so it
  # syncs that one security (`QuoteSync.sync_security/2`), not the catalog.
  # It is that result's next action, so the result goes; the sync's own
  # answer lands in the page-level slot. The toolbar and the Chart tab keep
  # `sync_now`, which means every security.
  def handle_event("sync_quotes_released", _params, %{assigns: %{sync_running?: true}} = socket),
    do: {:noreply, socket}

  def handle_event("sync_quotes_released", _params, socket) do
    case socket.assigns.selected_security do
      %Security{} = sec ->
        {:noreply,
         socket
         |> start_security_sync(sec)
         |> assign(:quotes_release_result, nil)}

      nil ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_detail_fullscreen", _params, socket) do
    {:noreply, update(socket, :detail_fullscreen?, &(!&1))}
  end

  def handle_event(
        "set_security_classification",
        %{"classification_id" => classification_id} = params,
        %{assigns: %{selected_security: %Security{id: id}}} = socket
      ) do
    case LiveParam.fetch_id(classification_id) do
      {:ok, cid} ->
        {:noreply, choose_security_category(socket, id, cid, params["category_id"])}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("set_security_classification", _params, socket), do: {:noreply, socket}

  def handle_event(
        "create_and_assign_category",
        %{"classification_id" => classification_id, "name" => name},
        %{assigns: %{selected_security: %Security{id: id}}} = socket
      ) do
    with {:ok, cid} <- LiveParam.fetch_id(classification_id),
         {:ok, category} <-
           Classifications.create_category(Actor.owner_ui(), %{
             "classification_id" => cid,
             "name" => name
           }),
         {:ok, _} <- Classifications.assign_security(Actor.owner_ui(), id, cid, category.id) do
      {:noreply,
       socket
       |> assign(:detail_new_category_for, nil)
       |> assign(:detail_classifications, load_security_classifications(id))}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("create_and_assign_category", _params, socket), do: {:noreply, socket}

  def handle_event("cancel_new_category", _params, socket) do
    {:noreply, assign(socket, :detail_new_category_for, nil)}
  end

  # ADR-0044 §6: the operator appends from the pane; author is the operator,
  # never guessed from the form. Nothing here edits or removes an entry.
  # Only the keys the form renders are read (E25 S6, F15, decision T-5): a
  # provenance field — the machine-generated marker, the author — and the
  # security are the system's to state, whatever a submit carries.
  def handle_event("append_research_entry", %{"note" => params}, socket) do
    case socket.assigns.selected_security do
      %Security{id: id} ->
        typed = params |> LiveParam.map() |> Map.take(@research_form_keys)

        attrs =
          typed
          |> Map.put("security_id", id)
          |> Map.put("author", "operator")
          |> drop_blank_values()

        case Knowledge.append_note(Actor.owner_ui(), attrs) do
          {:ok, _note} ->
            {:noreply,
             socket
             |> assign(:research_form_errors, [])
             |> assign(:research_form_invalid, [])
             |> assign(:research_form_values, %{})
             |> assign(:research_form_kind, "evidence")
             |> load_research_log()
             |> put_action_result(:note, gettext("Entry appended."))}

          {:error, changeset} ->
            {:noreply,
             socket
             |> assign(:research_form_errors, research_form_errors(changeset))
             |> assign(:research_form_invalid, research_form_invalid(changeset))
             |> assign(:research_form_values, text_values(typed))
             |> put_action_result(:problem, gettext("Could not append the entry."))}
        end

      _ ->
        {:noreply, socket}
    end
  end

  # The thesis-only fields show up when the kind is a thesis, the marker
  # fields on evidence and event_result (phx-change). Closing act, D1 and
  # D2 (board 03 ⑨ „Die Eingaben bleiben stehen“): what was typed is kept,
  # a field the kind does not render included, so it reads again when the
  # kind comes back; the refusal of a field the new kind does not render
  # goes, so the form names no error the operator cannot see.
  def handle_event("research_entry_changed", %{"note" => %{"kind" => kind} = params}, socket) do
    kind = if kind in SecurityNote.kinds(), do: kind, else: "evidence"
    typed = params |> LiveParam.map() |> Map.take(@research_form_keys) |> text_values()
    hidden = research_hidden_fields(kind)

    {:noreply,
     socket
     |> assign(:research_form_kind, kind)
     |> assign(:research_form_values, Map.merge(socket.assigns.research_form_values, typed))
     |> update(:research_form_errors, fn errors ->
       Enum.reject(errors, fn {field, _text} -> field in hidden end)
     end)
     |> update(:research_form_invalid, &(&1 -- hidden))}
  end

  def handle_event("research_entry_changed", _params, socket), do: {:noreply, socket}

  # --- S28 N8 begin ---
  # „Ins Research-Log“ (ADR-0056 §8, NFR-10): opening the form writes
  # nothing; its save is the one write, the function notes.append with a
  # cluster_id calls, journaled under the operator's UI actor.
  def handle_event("open_promotion", %{"story" => story}, socket) do
    with %Security{} = security <- socket.assigns.selected_security,
         {:ok, cluster_id} <- LiveParam.fetch_id(story) do
      {:noreply, open_promotion(socket, security, cluster_id)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("close_promotion", _params, socket),
    do: {:noreply, assign(socket, :story_promotion, nil)}

  def handle_event("save_promotion", %{"promotion" => params}, socket) when is_map(params) do
    with %Security{id: id} <- socket.assigns.selected_security,
         %{security_id: ^id} = promotion <- socket.assigns.story_promotion do
      params = LiveParam.map(params)
      attrs = promotion_attrs(promotion, params, id)

      case News.append_note_from_story(Actor.owner_ui(), attrs, promotion.cluster_id,
             shown: promotion.proposal
           ) do
        {:ok, note} ->
          {:noreply,
           socket
           |> assign(:story_promotion, nil)
           |> load_research_log()
           |> load_stories()
           |> put_action_result(
             :note,
             gettext("Entry #%{id} appended to the research log.", id: note.id)
           )}

        {:error, :story_changed} ->
          values = typed_promotion_values(promotion, params)
          {:noreply, reopen_promotion(socket, promotion, values)}

        {:error, refusal} ->
          values = typed_promotion_values(promotion, params)

          {:noreply,
           assign(socket, :story_promotion, %{
             promotion
             | values: values,
               errors: promotion_errors(refusal),
               story_changed: false
           })}
      end
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("save_promotion", _params, socket), do: {:noreply, socket}

  # --- S28 N8 end ---

  # E25 S7, G20: the remedy of an entry carrying invisible characters opens
  # the append form with that entry as the one it supersedes.
  def handle_event("supersede_research_entry", %{"id" => id}, socket) do
    case LiveParam.fetch_id(id) do
      {:ok, entry_id} ->
        values =
          Map.put(socket.assigns.research_form_values, "supersedes_id", to_string(entry_id))

        {:noreply, assign(socket, :research_form_values, values)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("supersede_research_entry", _params, socket), do: {:noreply, socket}

  # #804: the note card reads by default; its field exists only while the
  # operator is writing one.
  def handle_event("edit_detail_note", _params, socket),
    do: {:noreply, assign(socket, :detail_note_editing?, true)}

  def handle_event("cancel_detail_note", _params, socket),
    do: {:noreply, assign(socket, :detail_note_editing?, false)}

  def handle_event("save_detail_note", %{"security" => %{"note" => note}}, socket) do
    case socket.assigns.selected_security do
      %Security{} = security ->
        case Catalog.update_security(Actor.owner_ui(), security, %{"note" => note}) do
          {:ok, updated} ->
            {:noreply,
             socket
             |> assign(:selected_security, updated)
             |> assign(:detail_note_editing?, false)
             |> load_securities()
             |> put_action_result(:note, gettext("Notes saved."))}

          {:error, _changeset} ->
            {:noreply,
             socket
             |> put_action_result(:problem, gettext("Could not save notes."))}
        end

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("quick_assign_asset_class", %{"asset_class" => ""}, socket),
    do: {:noreply, socket}

  def handle_event(
        "quick_assign_asset_class",
        %{"id" => id_str, "asset_class" => class},
        socket
      ) do
    with {:ok, id} <- LiveParam.fetch_id(id_str),
         %Security{} = security <- Catalog.get_security(id),
         {:ok, _} <- Catalog.update_security(Actor.owner_ui(), security, %{asset_class: class}) do
      {:noreply,
       socket
       |> load_securities()
       |> put_action_result(:note, gettext("Asset class saved."))}
    else
      # The row's security is gone, before the read or under the write (H8.6).
      gone when gone in [nil, {:error, :not_found}] ->
        {:noreply, vanished(socket, LiveParam.id(id_str))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("select_detail_tab", %{"tab" => tab}, socket) do
    tab = safe_tab(tab)

    case socket.assigns.selected_security do
      %Security{} = security ->
        {:noreply,
         socket
         |> assign(:detail_tab, tab)
         |> push_patch(to: securities_path(socket.assigns, id: security.id, tab: tab_param(tab)))}

      _ ->
        {:noreply, assign(socket, :detail_tab, tab)}
    end
  end

  def handle_event("set_detail_range", %{"range" => range}, socket) do
    if valid_range?(range, socket.assigns) and socket.assigns.selected_security do
      {:noreply,
       socket
       |> assign(:detail_range, range)
       |> assign(:detail_custom_range, nil)
       |> assign(:detail_range_error, nil)
       |> cycle_log_scale(range)
       |> load_detail_data()}
    else
      {:noreply, socket}
    end
  end

  # #721 (D5): a backwards or unparsable range is refused with the violation
  # on the field that can fix it (UX-DR13) — never silently ignored. The
  # shown range keeps.
  def handle_event(
        "set_detail_custom_range",
        %{"from" => from_str, "to" => to_str},
        socket
      ) do
    with %Security{} <- socket.assigns.selected_security,
         {:ok, from, to} <- parse_detail_range(from_str, to_str) do
      {:noreply,
       socket
       |> assign(:detail_custom_range, %{from: from, to: to})
       |> assign(:detail_range_error, nil)
       |> load_detail_data()
       |> push_event("close-popover", %{id: "detail-period-custom"})}
    else
      {:error, field} -> {:noreply, assign(socket, :detail_range_error, field)}
      _no_selection -> {:noreply, socket}
    end
  end

  def handle_event("toggle_detail_percent_mode", _params, socket) do
    {:noreply, update(socket, :detail_percent_mode?, &(!&1))}
  end

  # Per-position bucket override (issue #446). "inherit" clears the override;
  # "empty" records the explicit-empty marker (deliberately no buckets); an
  # explicit set writes the chosen bucket ids.
  def handle_event("set_position_buckets", %{"depot_id" => depot_id} = params, socket) do
    security = socket.assigns.selected_security

    with %Security{} <- security,
         {:ok, depot_id} <- LiveParam.fetch_id(depot_id),
         depot when not is_nil(depot) <- Portfolios.get_securities_account(depot_id),
         {:ok, _} <- apply_position_override(depot, security, params) do
      {:noreply,
       socket
       |> put_action_result(:note, gettext("Position buckets saved"))
       |> load_detail_data()}
    else
      {:error, :bucket_ids} ->
        {:noreply,
         put_action_result(
           socket,
           :problem,
           gettext("That bucket no longer exists. Refresh and try again.")
         )}

      # ADR-0024 exclusive dimension (fix round): overrides are validated like
      # the account paths — at most one scope bucket per position.
      {:error, :exclusive_bucket_conflict} ->
        {:noreply,
         put_action_result(
           socket,
           :problem,
           gettext("A position can carry at most one scope bucket — pick one.")
         )}

      _ ->
        {:noreply,
         put_action_result(socket, :problem, gettext("Could not save position buckets"))}
    end
  end

  # #801: as on Wealth — Cancel closes through the hook, which returns focus
  # to the summary rather than dropping it to the document.
  def handle_event("cancel_detail_period_popover", _params, socket),
    do: {:noreply, push_event(socket, "close-popover", %{id: "detail-period-custom"})}

  def handle_event("clear_detail_custom_range", _params, socket) do
    if socket.assigns.selected_security do
      {:noreply,
       socket
       |> assign(:detail_custom_range, nil)
       |> assign(:detail_range_error, nil)
       |> load_detail_data()}
    else
      {:noreply, socket}
    end
  end

  def handle_event("toggle_detail_ma", %{"window" => window_str}, socket) do
    case LiveParam.integer(window_str, 30..200) do
      window when window in @ma_windows ->
        {:noreply, update(socket, :detail_ma, &Map.update!(&1, window, fn b -> !b end))}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_detail_cost_basis", _params, socket) do
    {:noreply, socket |> update(:detail_cost_basis?, &(!&1)) |> assign_cost_series()}
  end

  def handle_event("toggle_detail_log", _params, socket) do
    {:noreply, update(socket, :detail_log_scale?, &(!&1))}
  end

  def handle_event("toggle_detail_transactions", _params, socket) do
    {:noreply, update(socket, :detail_show_transactions?, &(!&1))}
  end

  # S28 N9: the note pins, one switch for the Diagramm tab and the
  # Übersicht's small chart.
  def handle_event("toggle_detail_notes", _params, socket) do
    {:noreply, update(socket, :detail_show_notes?, &(!&1))}
  end

  # --- S29 H7 begin ---
  # ADR-0060 §11: „Zyklen“, its two modes and its three line switches. A
  # mode or a line is taken only by its listed name; anything else changes
  # nothing.
  # S29 H8: the toggle is kept in the address (`cycles=1`), so a reload or a
  # link handed over opens the chart as it was left. Turned off, the range
  # „Zyklus“ goes with it and the chart returns to the default range.
  def handle_event("toggle_detail_cycles", _params, socket) do
    on? = not socket.assigns.detail_cycles_on?

    socket =
      if not on? and socket.assigns.detail_range == @cycle_range,
        do: assign(socket, :detail_range, @default_range),
        else: socket

    socket = assign(socket, :detail_cycles_on?, on?)

    {:noreply, push_patch(socket, to: securities_path(socket.assigns, tab: :current))}
  end

  def handle_event("set_detail_cycles_mode", %{"mode" => mode}, socket)
      when mode in ["timeline", "aligned"] do
    {:noreply, assign(socket, :detail_cycles_mode, mode)}
  end

  def handle_event("set_detail_cycles_mode", _params, socket), do: {:noreply, socket}

  # S29 H8 (ADR-0059 §11; board 07 Q5): „Jetzt lesen“ in the cycle bar, one
  # on-demand read of the selected security's chain, outside the page's
  # process (it asks a host). Its answer reloads the cycles, so the health
  # line shows the result; a read sooner than ten minutes shows the wait.
  def handle_event("read_chain_now", _params, socket) do
    case socket.assigns do
      %{selected_security: %Security{halving_chain: chain}, detail_chain_read: %{busy?: false}}
      when not is_nil(chain) ->
        {:noreply,
         socket
         |> update(:detail_chain_read, &%{&1 | busy?: true})
         |> CappedAsync.start_async(:chain_read, fn -> Chains.refresh(chain) end)}

      _no_read ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_detail_cycle_line", %{"line" => line}, socket) do
    if line in CycleChart.lines(),
      do:
        {:noreply, update(socket, :detail_cycle_lines, &Map.update!(&1, line, fn on -> !on end))},
      else: {:noreply, socket}
  end

  # --- S29 H7 end ---

  def handle_event("dismiss_result", _params, socket) do
    {:noreply, assign(socket, :action_result, nil)}
  end

  def handle_event("dismiss_release_result", _params, socket) do
    {:noreply, assign(socket, :quotes_release_result, nil)}
  end

  # T-9 (G3-A ②): "Release…" opens the dialog for the selected security,
  # only while it has a manual quote to release.
  def handle_event("open_quote_release", _params, socket) do
    case socket.assigns do
      %{selected_security: %Security{id: id}, detail_manual: %{count: count}} when count > 0 ->
        open_quote_release(socket, id)

      _nothing_to_release ->
        {:noreply, socket}
    end
  end

  def handle_event("dismiss_merged_notice", _params, socket) do
    {:noreply, assign(socket, :merged_notice, nil)}
  end

  def handle_event("remove_filter", %{"idx" => idx}, socket) do
    filters = socket.assigns.filters

    case LiveParam.integer(idx, 0..(length(filters) - 1)//1) do
      nil ->
        {:noreply, socket}

      idx ->
        {:noreply,
         push_patch(socket,
           to:
             securities_path(socket.assigns,
               tab: :current,
               override: %{filters: List.delete_at(filters, idx)}
             )
         )}
    end
  end

  # H39: once queued from this page, a retry is a no-op until the page leaves
  # the missing-logo list; LogoDiscovery ignores a retry while a drain is
  # pending.
  def handle_event(
        "retry_missing_logos",
        _params,
        %{assigns: %{logo_retry_queued?: true}} = socket
      ),
      do: {:noreply, socket}

  def handle_event("retry_missing_logos", _params, socket) do
    LogoDiscovery.retry_missing_security_logos()

    # Feedback rides the canonical inline-result slot (design-critic fix
    # round): data-note appearance and dismissal instead of a bare span.
    {:noreply,
     socket
     |> assign(:logo_retry_queued?, true)
     |> put_action_result(
       :note,
       gettext("Logo lookup queued for all securities without a logo.")
     )}
  end

  def handle_event("remove_dq", _params, socket) do
    {:noreply,
     push_patch(socket,
       to: securities_path(socket.assigns, tab: :current, override: %{dq: nil})
     )}
  end

  def handle_event("toggle_sort", %{"key" => key}, socket) do
    case safe_column_key(key, socket.assigns.classification_columns) do
      nil ->
        {:noreply, socket}

      column_key ->
        sort =
          case socket.assigns.sort do
            {^column_key, :asc} -> {column_key, :desc}
            {^column_key, :desc} -> {:name, :asc}
            _ -> {column_key, :asc}
          end

        {:noreply, socket |> assign(:sort, sort) |> load_securities()}
    end
  end

  def handle_event("set_columns", %{"columns" => columns}, socket) when is_list(columns) do
    visible =
      columns
      |> Enum.map(&safe_column_key(&1, socket.assigns.classification_columns))
      |> Enum.reject(&is_nil/1)

    visible = if visible == [], do: SecurityFields.visible_default(), else: visible

    {:noreply, socket |> assign(:visible_columns, visible) |> load_securities()}
  end

  def handle_event("set_columns", _params, socket), do: {:noreply, socket}

  def handle_event("open_row_menu", %{"id" => id_str}, socket) do
    with {:ok, id} <- LiveParam.fetch_id(id_str),
         row when not is_nil(row) <-
           Enum.find(socket.assigns.securities, &(security_id(&1) == id)) do
      {:noreply, assign(socket, :row_menu_id, id)}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("close_row_menu", _params, socket) do
    {:noreply, assign(socket, :row_menu_id, nil)}
  end

  def handle_event("close_delete_blocked", _params, socket) do
    {:noreply, assign(socket, :delete_blocked, nil)}
  end

  def handle_event("close_logo_dialog", _params, socket) do
    {:noreply, socket |> clear_logo_upload() |> assign(:logo_dialog_security, nil)}
  end

  def handle_event("validate_logo_upload", _params, socket) do
    {:noreply, assign(socket, :logo_upload_error, nil)}
  end

  # Only a ref of an entry the upload holds is cancelled; any other ref
  # (a stale or pushed one) is a no-op, because cancel_upload/3 raises on it.
  def handle_event("cancel_logo_upload", %{"ref" => ref}, socket) do
    ref = LiveParam.string(ref)

    if is_binary(ref) and Enum.any?(socket.assigns.uploads.logo.entries, &(&1.ref == ref)) do
      {:noreply, socket |> cancel_upload(:logo, ref) |> assign(:logo_upload_error, nil)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("save_logo_upload", _params, socket) do
    case socket.assigns.logo_dialog_security do
      %Security{} = sec -> store_logo_upload(socket, sec)
      _ -> {:noreply, socket}
    end
  end

  def handle_event("remove_logo_override", %{"id" => id_str}, socket) do
    with {:ok, id} <- LiveParam.fetch_id(id_str),
         %Security{} = sec <- Catalog.get_security(id),
         {:ok, _updated} <- Catalog.remove_logo(Actor.owner_ui(), sec, logo_opts()) do
      {:noreply,
       socket
       |> clear_logo_upload()
       |> assign(:logo_dialog_security, nil)
       |> put_action_result(:note, gettext("Logo removed"))
       |> load_securities()
       |> load_detail_data()}
    else
      _ ->
        {:noreply,
         socket
         |> put_action_result(:problem, gettext("Could not remove logo"))}
    end
  end

  def handle_event("row_action", %{"action" => action, "id" => id_str}, socket) do
    case LiveParam.fetch_id(id_str) do
      {:ok, id} ->
        case Catalog.get_security(id) do
          %Security{} = sec ->
            socket
            |> assign(:row_menu_id, nil)
            |> dispatch_row_action(action, sec)

          nil ->
            {:noreply, socket |> assign(:row_menu_id, nil) |> vanished(id)}
        end

      _invalid ->
        {:noreply, assign(socket, :row_menu_id, nil)}
    end
  end

  # An event this page does not know, or a payload it cannot read, changes
  # nothing (E25 S4, F17).
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  defp dispatch_row_action(socket, "edit", %Security{} = sec) do
    {:noreply,
     socket
     |> assign(:editing_security, sec)
     |> assign(:dialog_open?, true)
     |> assign(:delete_blocked, nil)}
  end

  defp dispatch_row_action(socket, "sync", %Security{} = sec),
    do: {:noreply, start_security_sync(socket, sec)}

  # ADR-0046 §1 (#572): the benchmark flag from the row menu.
  defp dispatch_row_action(socket, "benchmark", %Security{} = sec) do
    case Catalog.update_security(Actor.owner_ui(), sec, %{is_benchmark: !sec.is_benchmark}) do
      {:ok, _updated} ->
        flash =
          if sec.is_benchmark,
            do: unflagged_benchmark(sec),
            else: gettext("Marked %{name} as benchmark", name: StoredText.slot(:name))

        {:noreply,
         socket
         |> put_action_result(:note, StoredText.isolate(flash, name: sec.name))
         |> load_securities()}

      {:error, :not_found} ->
        {:noreply, vanished(socket, sec.id)}

      {:error, _changeset} ->
        {:noreply, put_action_result(socket, :problem, gettext("Could not change status."))}
    end
  end

  defp dispatch_row_action(socket, "retire", %Security{} = sec) do
    case Catalog.update_security(Actor.owner_ui(), sec, %{is_retired: !sec.is_retired}) do
      {:ok, _updated} ->
        flash =
          if sec.is_retired,
            do: gettext("Reactivated %{name}", name: StoredText.slot(:name)),
            else: gettext("Retired %{name}", name: StoredText.slot(:name))

        {:noreply,
         socket
         |> put_action_result(:note, StoredText.isolate(flash, name: sec.name))
         |> assign(:delete_blocked, nil)
         |> load_securities()}

      {:error, :not_found} ->
        {:noreply, vanished(socket, sec.id)}

      {:error, _changeset} ->
        {:noreply,
         socket
         |> put_action_result(:problem, gettext("Could not change status."))}
    end
  end

  defp dispatch_row_action(socket, "open", %Security{} = sec) do
    {:noreply, push_patch(socket, to: securities_path(socket.assigns, id: sec.id))}
  end

  defp dispatch_row_action(socket, "copy_isin", %Security{isin: isin})
       when is_binary(isin) and isin != "" do
    {:noreply,
     socket
     |> push_event("copy-to-clipboard", %{text: isin})
     |> put_action_result(:note, gettext("ISIN copied"))}
  end

  defp dispatch_row_action(socket, "copy_isin", _sec), do: {:noreply, socket}

  defp dispatch_row_action(socket, "copy_ticker", %Security{ticker_symbol: t})
       when is_binary(t) and t != "" do
    {:noreply,
     socket
     |> push_event("copy-to-clipboard", %{text: t})
     |> put_action_result(:note, gettext("Ticker copied"))}
  end

  defp dispatch_row_action(socket, "copy_ticker", _sec), do: {:noreply, socket}

  defp dispatch_row_action(socket, "delete", %Security{} = sec) do
    case Catalog.delete_security(Actor.owner_ui(), sec) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_action_result(
           :note,
           stored_result(gettext("Deleted %{name}", name: StoredText.slot(:name)), sec.name)
         )
         |> assign(:delete_blocked, nil)
         |> load_securities()}

      # ADR-0049 §8: the rules that read the security are named, not
      # disguised as bookings (board 06-rule-reference-409), each linked to
      # Risk in the view it applies in (#871, G6-A).
      {:error, {:policy_rules, rules}} ->
        {:noreply,
         socket
         |> assign(:delete_blocked, sec)
         |> assign(:delete_blocked_rules, PolicyRuleReferences.references(rules))
         |> assign(:delete_blocked_merge?, false)
         |> assign(:delete_blocked_counts, nil)}

      # ADR-0050 §11: gone already (another writer deleted it) — the row just
      # goes; nothing references a security that is not there. The note says
      # why, as for every row action that finds its security gone (#920).
      {:error, :not_found} ->
        {:noreply, vanished(socket, sec.id)}

      # Referenced by bookings, quotes, notes, events or rule versions
      # ({:referenced, counts}): nothing was written. Where a merge could
      # carry what blocks it, the dialog offers one (ADR-0050 §9, board 03).
      {:error, {:referenced, counts}} ->
        {:noreply,
         socket
         |> assign(:delete_blocked, sec)
         |> assign(:delete_blocked_rules, [])
         |> assign(:delete_blocked_merge?, Delete.remedy(sec, counts) == :merge)
         |> assign(:delete_blocked_counts, counts)}

      # A lost race (#954): the security changed under the delete and
      # nothing references it now. Nothing was deleted and nothing blocks
      # it, so no "Cannot delete" — a retry decides.
      {:error, :raced} ->
        {:noreply,
         socket
         |> assign(:delete_blocked, nil)
         |> put_action_result(:problem, raced_delete_message(sec.name))
         |> load_securities()}

      {:error, _reason} ->
        {:noreply,
         socket
         |> assign(:delete_blocked, sec)
         |> assign(:delete_blocked_rules, [])
         |> assign(:delete_blocked_merge?, false)
         |> assign(:delete_blocked_counts, nil)}
    end
  end

  # ADR-0050 §9 (board 03): "Merge into…" from the row menu or from "Cannot
  # delete" opens the merge's first step for that security — never a dialog
  # from a dialog (UX-DR9): "Cannot delete" closes first.
  defp dispatch_row_action(socket, "merge", %Security{} = sec) do
    {:noreply,
     socket
     |> assign(:delete_blocked, nil)
     |> assign(:merge_source_id, sec.id)}
  end

  # Re-trigger protection (#566): while a lookup is running (busy state in the
  # inline-result slot) a second trigger is a no-op; the result of the running
  # lookup re-arms the action. The lookup goes through Catalog.rediscover_logo/3
  # with the API's options, so a locked logo stays as the API leaves it
  # (#1271, ADR-0002): a locked row answers :skip without a lookup.
  defp dispatch_row_action(socket, "update_logo", %Security{} = sec) do
    if match?({:busy, _}, socket.assigns.action_result) do
      {:noreply, socket}
    else
      parent = self()
      sec_id = sec.id

      {:ok, task} =
        CappedAsync.start_child(Portfolixir.LogoSupervisor, fn ->
          await_watch()
          result = Catalog.rediscover_logo(Actor.owner_ui(), sec, logo_opts())
          send(parent, {:logo_update_done, sec_id, result})
        end)

      # #941: a lookup the heap cap kills never answers; its exit lands as a
      # failed lookup ("Logo lookup failed"), so the busy note ends and the
      # action is armed again.
      {:noreply,
       socket
       |> watch_task(task, {:logo_update_done, sec_id, {:error, :exited}})
       |> assign(:action_result, {:busy, gettext("Looking up logo…")})}
    end
  end

  defp dispatch_row_action(socket, "manage_logo", %Security{} = sec) do
    {:noreply, socket |> clear_logo_upload() |> assign(:logo_dialog_security, sec)}
  end

  defp dispatch_row_action(socket, _action, _sec), do: {:noreply, socket}

  # Sprint 26 V1 (#1365 line 2, board 02 part 3 ②): the note counts the recorded
  # predictions that keep measuring against the security; since #1416 the flag
  # gates no new one, so the note no longer says a new one cannot name it.
  defp unflagged_benchmark(%Security{id: id}) do
    case Predictions.count_measuring_against(id) do
      0 ->
        gettext("%{name} is no longer a benchmark", name: StoredText.slot(:name))

      count ->
        ngettext(
          "%{name} is no longer a benchmark. %{count} recorded prediction keeps measuring against it.",
          "%{name} is no longer a benchmark. %{count} recorded predictions keep measuring against it.",
          count,
          name: StoredText.slot(:name)
        )
    end
  end

  defp refresh_logo_dialog(socket) do
    case socket.assigns[:logo_dialog_security] do
      %Security{id: id} -> assign(socket, :logo_dialog_security, Catalog.get_security(id))
      _ -> socket
    end
  end

  # Patch a single security's logo into the current view after a PubSub
  # broadcast. Loads the fresh row only when the id is actually on screen
  # (in the list, selected, or open in the logo dialog) to avoid a needless
  # query for every drained logo of securities the user is not looking at.
  defp apply_logo_update(socket, id) do
    in_list? = Enum.any?(socket.assigns.securities, &(security_id(&1) == id))
    selected? = match?(%Security{id: ^id}, socket.assigns.selected_security)
    in_dialog? = match?(%Security{id: ^id}, socket.assigns[:logo_dialog_security])

    if in_list? or selected? or in_dialog? do
      case Catalog.get_security(id) do
        %Security{} = fresh ->
          patch_logo_into_view(socket, fresh, in_list?, selected?, in_dialog?)

        nil ->
          socket
      end
    else
      socket
    end
  end

  defp patch_logo_into_view(socket, %Security{} = fresh, in_list?, selected?, in_dialog?) do
    socket
    |> then(fn s -> if in_list?, do: replace_row_attributes(s, fresh), else: s end)
    |> then(fn s -> if selected?, do: assign(s, :selected_security, fresh), else: s end)
    |> then(fn s -> if in_dialog?, do: assign(s, :logo_dialog_security, fresh), else: s end)
  end

  # Only the logo lives in `attributes`; swap that in so the row keeps its
  # already-computed metrics instead of triggering a full re-query.
  defp replace_row_attributes(socket, %Security{id: id, attributes: attributes}) do
    securities =
      Enum.map(socket.assigns.securities, fn row ->
        if security_id(row) == id, do: put_row_attributes(row, attributes), else: row
      end)

    assign_securities(socket, securities)
  end

  defp put_row_attributes(%SecurityWithMetrics{security: security} = row, attributes) do
    %{row | security: %{security | attributes: attributes}}
  end

  defp put_row_attributes(%Security{} = security, attributes) do
    %{security | attributes: attributes}
  end

  # The uploaded bytes go to the store, which checks the type, the size and
  # the image header. A refused file stays chosen (postponed), with the
  # refusal under it, until the operator removes or replaces it.
  # The path is LiveView's own managed upload temp file, not user input.
  # sobelow_skip ["Traversal.FileModule"]
  defp store_logo_upload(socket, sec) do
    results =
      consume_uploaded_entries(socket, :logo, fn %{path: path}, entry ->
        content_type = LogoStore.upload_content_type(entry.client_type, entry.client_name)

        case LogoStore.store_manual_bytes(
               Actor.owner_ui(),
               sec,
               File.read!(path),
               content_type,
               logo_opts()
             ) do
          {:ok, _updated} -> {:ok, :stored}
          {:error, :unsupported_content_type} -> {:postpone, {:refused, :not_an_image}}
          {:error, :too_large} -> {:postpone, {:refused, :too_large}}
          {:error, _reason} -> {:postpone, {:refused, :not_stored}}
        end
      end)

    case results do
      [:stored] ->
        {:noreply,
         socket
         |> assign(:logo_upload_error, nil)
         |> assign(:logo_dialog_security, nil)
         |> put_action_result(:note, gettext("Logo updated"))
         |> load_securities()
         |> load_detail_data()}

      [{:refused, reason}] ->
        {:noreply, assign(socket, :logo_upload_error, reason)}

      _nothing_chosen ->
        {:noreply, socket}
    end
  end

  defp clear_logo_upload(socket) do
    socket.assigns.uploads.logo.entries
    |> Enum.reduce(socket, fn entry, acc -> cancel_upload(acc, :logo, entry.ref) end)
    |> assign(:logo_upload_error, nil)
  end

  # Manual logo operations reuse the same storage dir (and, in tests, the same
  # Req stub) the background discovery worker is configured with.
  defp logo_opts, do: Application.get_env(:portfolixir, :logo_discovery_opts, [])

  # URL params arrive in whatever shape the caller crafted (?q[]=foo is a
  # list); a non-binary q drops to the empty query like every other guarded
  # param instead of crashing the shared link (review finding).
  defp safe_query(q) when is_binary(q), do: q
  defp safe_query(_), do: ""

  # Both call sites guard `is_binary` themselves, so no catch-all clause:
  # Dialyzer proved one unreachable (pattern_match_cov).
  defp safe_column_atom(key) when is_binary(key) do
    field = Enum.find(SecurityFields.all(), &(Atom.to_string(&1.key) == key))
    field && field.key
  end

  defp safe_holding_status(status) when status in @holding_statuses, do: status
  defp safe_holding_status(_), do: @default_holding_status

  # The popovers the page has; any other name opens nothing (E25 S4, F17).
  defp safe_atom("filter"), do: :filter
  defp safe_atom("columns"), do: :columns
  defp safe_atom(_name), do: nil

  # -- messages from child components --------------------------------------

  @impl true
  def handle_info({:dq_selected, dq}, socket) do
    {:noreply,
     socket
     |> assign(:open_popover, nil)
     |> push_patch(to: securities_path(socket.assigns, tab: :current, override: %{dq: dq}))}
  end

  def handle_info({:filter_added, filter}, socket) do
    filters = socket.assigns.filters ++ [filter]

    {:noreply,
     socket
     |> assign(:open_popover, nil)
     |> push_patch(
       to: securities_path(socket.assigns, tab: :current, override: %{filters: filters})
     )}
  end

  def handle_info({:dialog, "split-wizard-dialog", :close}, socket) do
    {:noreply, assign(socket, :split_dialog_open?, false)}
  end

  # U1 (#912), A8: "Delete the booked split…" closes the wizard and opens the
  # split's delete dialog here — never a dialog from a dialog (UX-DR9).
  def handle_info({:dialog, "split-wizard-dialog", {:delete_split, id}}, socket) do
    socket = assign(socket, :split_dialog_open?, false)

    with %Transaction{type: "split"} = row <- Ledger.get_transaction(id),
         %{} = deleting <-
           BookingDeleteDialog.prepare(row, %{twin_tags: Map.get(socket.assigns, :twin_tags, %{})}) do
      {:noreply, assign(socket, :deleting_split, deleting)}
    else
      _gone ->
        {:noreply,
         socket
         |> put_action_result(:problem, gettext("That transaction no longer exists."))
         |> load_detail_data()}
    end
  end

  # A booked split changes holdings, chart basis and the transactions list —
  # reload the whole detail pane from the ledger (single source of truth).
  def handle_info({:dialog, "split-wizard-dialog", {:split_booked, count}}, socket) do
    {:noreply,
     socket
     |> assign(:split_dialog_open?, false)
     |> put_action_result(
       :note,
       ngettext("Split booked for one portfolio.", "Split booked for %{count} portfolios.", count)
     )
     |> load_detail_data()}
  end

  def handle_info({:dialog, "quote-release-dialog", :close}, socket) do
    {:noreply, assign(socket, :quote_release_open?, false)}
  end

  # T-9 (G3-A, A5): the dialog closes and the tab says what the write
  # answered, with the sync as the next step where one can help.
  def handle_info({:dialog, "quote-release-dialog", {:released, released}}, socket) do
    message = ManualQuotes.release_message(released, socket.assigns.detail_sync_adapter?)

    {:noreply,
     socket
     |> assign(:quote_release_open?, false)
     |> assign(:quotes_release_result, {:note, message})
     |> load_detail_data()}
  end

  def handle_info({:dialog, "security-merge-dialog", :close}, socket) do
    {:noreply, assign(socket, :merge_source_id, nil)}
  end

  # ADR-0050 §9 (board 03, "Danach"): the dialog closes, the result stands
  # inline above the table until the next action, and the survivor's row is
  # selected with its detail open.
  def handle_info({:dialog, "security-merge-dialog", {:merged, message, target_id}}, socket) do
    {:noreply,
     socket
     |> assign(:merge_source_id, nil)
     |> put_action_result(:note, message)
     |> assign(:keep_result_once, true)
     |> push_patch(to: securities_path(socket.assigns, id: target_id))}
  end

  def handle_info({:dialog, _id, :close}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)}
  end

  def handle_info({:dialog, _id, {:created, security}}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)
     |> put_action_result(
       :note,
       stored_result(gettext("Created %{name}", name: StoredText.slot(:name)), security.name)
     )
     |> load_securities()}
  end

  # S29 H8 (ADR-0059 §4): a save that unbound or rebound the security says
  # how many halving events it deleted with it.
  def handle_info({:dialog, _id, {:updated, security, deleted}}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)
     |> put_action_result(
       :note,
       stored_result(
         gettext("Updated %{name}", name: StoredText.slot(:name)) <>
           " · " <>
           ngettext(
             "%{count} halving event deleted",
             "%{count} halving events deleted",
             deleted
           ),
         security.name
       )
     )
     |> load_securities()
     |> refresh_selected(security)}
  end

  def handle_info({:dialog, _id, {:updated, security}}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)
     |> put_action_result(
       :note,
       stored_result(gettext("Updated %{name}", name: StoredText.slot(:name)), security.name)
     )
     |> load_securities()
     |> refresh_selected(security)}
  end

  # #1072 (board 08.3): the security dialog's match was deleted or merged
  # away while it was open, and "Merge online fields" or "Update existing"
  # found it gone. The page answers as for any row action that finds its
  # security gone (H8.6): the dialog closes, the list reloads, and the note
  # names the row — by the stale list's name, or by the dialog's own record
  # when the list never showed it.
  def handle_info({:dialog, _id, {:conflict_vanished, %Security{} = security}}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)
     |> vanished(security.id, security)}
  end

  def handle_info({:dialog, _id, {:open_existing, _security}}, socket) do
    {:noreply,
     socket
     |> assign(:dialog_open?, false)
     |> assign(:editing_security, nil)}
  end

  def handle_info({:logo_update_done, _sec_id, result}, socket) do
    {kind, flash} =
      case result do
        {:ok, _security} -> {:note, gettext("Logo updated")}
        :skip -> {:note, gettext("No logo source available")}
        {:error, _reason} -> {:problem, gettext("Logo lookup failed")}
      end

    {:noreply,
     socket
     |> put_action_result(kind, flash)
     |> notify_os(gettext("Logo lookup complete"), flash, "logo-lookup")
     |> refresh_logo_dialog()
     |> load_securities()
     |> load_detail_data()}
  end

  # Broadcast from LogoStore when a logo was stored/replaced/removed (manual
  # action elsewhere, or the background discovery queue). Patch only the
  # affected row/selection in place so a bulk import draining hundreds of
  # logos does not re-run the whole metrics query on every tick.
  def handle_info({:security_logo_updated, id}, socket) do
    {:noreply, apply_logo_update(socket, id)}
  end

  def handle_info(:sync_done, socket) do
    handle_info({:sync_done, {:ok, %{ok: 0, skipped: 0, error: 0}}}, socket)
  end

  # #941: a watched task's exit, a sync's or a logo lookup's. A normal one
  # comes after the task's own answer (a process's messages arrive before its
  # exit); an abnormal one, such as the heap cap's kill, sent nothing, so the
  # page answers as the task's body does for an exit.
  def handle_info(
        {:DOWN, ref, :process, _pid, reason},
        %{assigns: %{watched_tasks: tasks}} = socket
      )
      when is_map_key(tasks, ref) do
    socket = assign(socket, :watched_tasks, Map.delete(tasks, ref))

    case reason do
      :normal -> {:noreply, socket}
      _abnormal -> handle_info(Map.fetch!(tasks, ref), socket)
    end
  end

  def handle_info({:sync_done, result}, socket) do
    summary = sync_summary(result)

    {:noreply,
     socket
     |> assign(:sync_running?, false)
     |> put_action_result(:note, summary)
     |> notify_os(gettext("Price sync complete"), summary, "price-sync")
     |> load_securities()
     |> load_detail_data()}
  end

  # #330: the open detail shows the master data just saved — the bond block
  # reads the dialog's fields — so the edited security is re-read into it.
  defp refresh_selected(%{assigns: %{selected_security: %Security{id: id}}} = socket, %Security{
         id: id
       }) do
    case Catalog.get_security(id) do
      %Security{} = fresh -> select_security(socket, fresh)
      nil -> socket
    end
  end

  defp refresh_selected(socket, _security), do: socket

  defp select_security(socket, %Security{} = security) do
    socket
    |> assign(:selected_security, security)
    |> load_detail_data()
  end

  defp clear_selection(socket) do
    socket
    |> assign(:selected_security, nil)
    |> assign(:detail_fullscreen?, false)
    |> assign(:detail_cycles, nil)
    |> assign(:detail_chain_hosts, nil)
    |> assign(:detail_axis, nil)
    |> assign(:detail_quotes, [])
    |> assign(:detail_ma_series, %{})
    |> assign(:detail_manual, nil)
    |> assign(:detail_sync_adapter?, false)
    |> assign(:detail_series_basis, :empty)
    |> assign(:detail_split_events, [])
    |> assign(:detail_transactions, [])
    |> assign(:detail_transaction_rows, [])
    |> assign(:detail_cost_series, [])
    |> assign(:detail_trades, %{open_lots: [], closed_trades: [], orphan_sells: []})
    |> assign(:detail_holdings, [])
    |> assign(:detail_holdings_total, nil)
    |> assign(:detail_latest, nil)
    |> assign(:detail_metrics, SecurityWithMetrics.empty_metrics())
    |> assign(:detail_metric_block, nil)
    |> assign(:detail_events, [])
    |> assign(:detail_predictions, [])
    |> assign(:detail_stories, %{rows: [], truncated: false})
    |> assign(:detail_story_block, nil)
    |> assign(:story_promotion, nil)
    |> assign(:detail_status, nil)
    |> assign(:detail_classifications, [])
    |> assign(:detail_lineage, %{former_isins: [], merged_from: []})
    |> assign(:detail_new_category_for, nil)
    |> assign(:detail_notes, [])
    |> assign(:detail_thesis_state, ThesisState.none())
    |> assign(:detail_bond, nil)
    |> assign(:detail_note_editing?, false)
    |> assign(:research_form_errors, [])
    |> assign(:research_form_invalid, [])
    |> assign(:research_form_values, %{})
  end

  defp load_detail_data(%{assigns: %{selected_security: nil}} = socket), do: socket

  defp load_detail_data(socket) do
    %Security{id: id} = socket.assigns.selected_security

    # #804: the note editor belongs to the security it was opened on. Every
    # selection path goes through here, so resetting it here is what keeps the
    # next security's overview a reading surface (and keeps a stray Save from
    # writing the previous security's draft to it).
    socket =
      socket
      |> assign(:detail_note_editing?, false)
      # S29 H8: the cycles read first, since the range „Zyklus“ is its.
      |> load_cycles()
      |> keep_cycle_range()

    {from, to} =
      case socket.assigns[:detail_custom_range] do
        %{from: from, to: to} -> {from, to}
        _ -> detail_dates(socket.assigns, id)
      end

    # Display-basis series (ADR-0028 §2): raw rows divided by later split
    # ratios, provider mirrors untouched; each row keeps `stored_close`
    # reachable and the series basis is stated next to chart and table
    # (UX-DR10/11).
    quotes = Quotes.adjusted_range(id, from, to)

    # Security-level split events (deduplicated across the per-portfolio
    # fan-out): the cost-basis overlay and the basis hint both key off them
    # (E17 review, findings 1 and 11).
    split_events = Quotes.split_events(id)

    transaction_rows =
      id
      |> Ledger.list_transactions_for_security()

    transactions =
      Enum.map(
        transaction_rows,
        &%{
          date: &1.date,
          type: &1.type,
          price: &1.price,
          quantity: &1.quantity,
          currency_code: &1.currency_code
        }
      )

    metrics =
      case Quotes.attach_metrics([socket.assigns.selected_security]) do
        [%SecurityWithMetrics{metrics: m}] -> m
        _ -> SecurityWithMetrics.empty_metrics()
      end

    # S40 S3 (#1528, R-024): the rows and their total are one answer of the
    # Ledger, which both tabs print.
    %{rows: rows, total: holdings_total} = Ledger.security_holdings(id)
    holdings = decorate_holdings_with_buckets(rows, id)

    # The shared price-resolution status (#406): computed by the valuation's
    # own semantics, against the base currencies of the portfolios actually
    # holding the security, so this pane and those portfolios' totals cannot
    # disagree (review fix: a USD-base portfolio counts a USD position
    # without any stored rate).
    status = Valuation.security_status(id, holding_base_currencies(holdings))

    socket
    |> assign(:detail_quotes, quotes)
    |> assign(:detail_ma_series, load_ma_series(id, quotes))
    # T-9 (Sprint 17 V2, G3-A): the note counts the whole history, not the
    # chart's range; the stretches are the dialog's to read.
    |> assign(:detail_manual, Quotes.manual_summary(id, stretches: 1))
    |> assign(:detail_sync_adapter?, QuoteSync.adapter?(socket.assigns.selected_security))
    |> assign(:detail_split_events, split_events)
    |> assign(:detail_transactions, transactions)
    |> assign(:detail_transaction_rows, transaction_rows)
    |> assign(:detail_trades, Ledger.list_trades_for_security(id))
    |> assign(:detail_holdings, holdings)
    |> assign(:detail_holdings_total, holdings_total)
    |> assign(:buckets, Buckets.list_buckets())
    |> assign_cost_series()
    # Display basis (ADR-0028 §2): a stale raw close from before a split's
    # effective date is shown divided by the cumulative later ratio.
    |> assign(:detail_latest, Quotes.adjusted_latest(id))
    |> assign(:detail_series_basis, QuoteAdjustment.series_basis(quotes))
    |> assign(:detail_metrics, metrics)
    # #824 / #828: the derived metrics (ADR-0047) and the calendar (ADR-0048)
    # of the security this pane is open on.
    |> assign(:detail_metric_block, load_metric_block(id))
    |> assign(:detail_events, Events.list_for_security(id))
    |> assign(:detail_status, status)
    # #330 (ADR-0052): a bond's reading from the rows and the price this pane
    # already holds, so its yields use the price the value beside them uses.
    |> assign(
      :detail_bond,
      Bonds.reading(socket.assigns.selected_security,
        transactions: transaction_rows,
        status: status
      )
    )
    # #1112 (board 02, N7 A): the predicate's own finding, so the Overview
    # names what the list's `implausible_quote` chip and Wealth name.
    |> assign(
      :detail_implausible,
      DataQuality.implausible_quote_finding(socket.assigns.selected_security)
    )
    |> assign(:detail_classifications, load_security_classifications(id))
    |> assign(:detail_lineage, %{
      former_isins: Catalog.list_identifier_aliases(socket.assigns.selected_security),
      merged_from: Map.get(Lifecycle.merged_from(:security, [id]), id, [])
    })
    |> load_research_log()
    |> load_predictions()
    |> load_stories()
    |> assign(:detail_axis, detail_axis(socket.assigns))
  end

  # --- S29 H8 begin ---
  @impl true
  def handle_async(:chain_read, {:ok, {:error, {:too_soon, seconds}}}, socket),
    do: {:noreply, assign(socket, :detail_chain_read, %{wait: seconds, busy?: false})}

  def handle_async(:chain_read, {:ok, _answer}, socket), do: {:noreply, load_detail_data(socket)}

  def handle_async(:chain_read, {:exit, _reason}, socket),
    do: {:noreply, update(socket, :detail_chain_read, &(&1 && %{&1 | busy?: false}))}

  # ADR-0060 §11: without the view there is no „Zyklen“ and no „Zyklus“:
  # the toggle goes off and the range returns to the default.
  defp keep_cycle_range(socket) do
    if CycleChart.view?(socket.assigns.detail_cycles) do
      socket
    else
      range = socket.assigns.detail_range

      socket
      |> assign(:detail_cycles_on?, false)
      |> assign(:detail_range, if(range == @cycle_range, do: @default_range, else: range))
    end
  end

  defp detail_dates(%{detail_range: @cycle_range} = assigns, _id),
    do: CycleChart.cycle_range(assigns.detail_cycles)

  defp detail_dates(assigns, id), do: range_to_dates(assigns.detail_range, id)

  # The axis reaches past today only on the range „Zyklus“ (§11).
  defp detail_axis(%{detail_range: @cycle_range, detail_custom_range: nil} = assigns),
    do: CycleChart.cycle_range(assigns.detail_cycles)

  defp detail_axis(_assigns), do: nil

  # --- S29 H8 end ---

  # --- S29 H7 begin ---
  # ADR-0060 §11: the cycles read of a security bound to a chain, the
  # aligned windows included (the mode switches without a reload), through
  # the context the API reads; a security bound to none reads nothing.
  defp load_cycles(%{assigns: %{selected_security: %Security{halving_chain: nil}}} = socket),
    do: assign(socket, detail_cycles: nil, detail_chain_hosts: nil, detail_chain_read: nil)

  defp load_cycles(%{assigns: %{selected_security: %Security{} = security}} = socket) do
    {:ok, payload} = SecurityCycles.for_security(security.id, include: :aligned)

    assign(socket,
      detail_cycles: payload,
      detail_chain_hosts: Chains.source_hosts(security.halving_chain),
      detail_chain_read: chain_read(security.halving_chain)
    )
  end

  # S29 H8 (ADR-0059 §11, board 07 Q5): „Jetzt lesen“ for a chain the app
  # reads, with the seconds it still waits; nil for one it does not.
  defp chain_read(chain) do
    if Chains.source_hosts(chain),
      do: %{wait: Chains.refresh_wait(chain), busy?: false}
  end

  # --- S29 H7 end ---

  # Sprint 26 V1 (ADR-0055 §5): the security's predictions with their
  # resolution at read — the read `GET /api/v1/predictions?security_id=`
  # answers from. Each call is resolved from stored closes, so they are read
  # only while their tab is open.
  defp load_predictions(
         %{assigns: %{selected_security: %Security{id: id}, detail_tab: "predictions"}} = socket
       ),
       do: assign(socket, :detail_predictions, Predictions.list_with_resolution(security_id: id))

  defp load_predictions(socket), do: assign(socket, :detail_predictions, [])

  # --- S28 N8 begin ---
  # The tab „Nachrichten“ (ADR-0056 §10): the page news.list answers for the
  # security with fields=std and the API's defaults, and the dossier's news
  # block, each through the context function the API reads. Read only while
  # the tab is open; its note form stays open across a reload of the same
  # security's tab and closes on any other.
  @story_limit 20

  defp load_stories(
         %{assigns: %{selected_security: %Security{id: id}, detail_tab: "news"}} = socket
       ) do
    {:ok, page} =
      Reads.list({:security, id},
        since: nil,
        tier_min: nil,
        limit: @story_limit,
        cursor: nil,
        as_of: Reads.as_of(),
        min_materiality: 0,
        prompt_version: News.newest_prompt_version()
      )

    promotion =
      case socket.assigns[:story_promotion] do
        %{security_id: ^id} = open -> open
        _other -> nil
      end

    socket
    |> assign(:detail_stories, %{rows: page.rows, truncated: page.truncated})
    |> assign(:detail_story_block, News.dossier_block(id, DateTime.utc_now()))
    |> assign(:story_promotion, promotion)
  end

  defp load_stories(socket) do
    socket
    |> assign(:detail_stories, %{rows: [], truncated: false})
    |> assign(:detail_story_block, nil)
    |> assign(:story_promotion, nil)
  end

  # The note form of the story `cluster_id`, pre-filled with what
  # notes.append with the cluster_id would write (NFR-10: opening it writes
  # nothing).
  defp open_promotion(socket, %Security{id: id}, cluster_id) do
    with {:ok, proposal} <- News.story_proposal(cluster_id, id),
         %{} = row <- Enum.find(socket.assigns.detail_stories.rows, &(&1.id == cluster_id)) do
      values =
        proposal
        |> Map.take(~w(kind event_type))
        |> Map.put("headline", spelled(proposal["headline"]))
        |> Map.put("tone", proposal["tone"] && to_string(proposal["tone"]))

      assign(socket, :story_promotion, %{
        security_id: id,
        cluster_id: cluster_id,
        title: row.title,
        proposal: proposal,
        quality_label: source_quality_label(proposal["source_quality"]),
        values: values,
        errors: %{},
        story_changed: false
      })
    else
      _gone -> put_action_result(socket, :problem, gettext("The story is no longer there."))
    end
  end

  # --- closing act, NL1 begin ---
  # The story's date, link or quality changed after the form opened: the
  # form shows the story as it is now, keeps what the operator typed and
  # says why nothing was written.
  defp reopen_promotion(socket, promotion, values) do
    case News.story_proposal(promotion.cluster_id, promotion.security_id) do
      {:ok, proposal} ->
        assign(socket, :story_promotion, %{
          promotion
          | proposal: proposal,
            quality_label: source_quality_label(proposal["source_quality"]),
            values: values,
            errors: %{},
            story_changed: true
        })

      {:error, _gone} ->
        socket
        |> assign(:story_promotion, nil)
        |> put_action_result(:problem, gettext("The story is no longer there."))
    end
  end

  # What the form holds after a save that wrote nothing: what was typed,
  # a field the submit did not carry as it was shown.
  defp typed_promotion_values(promotion, params),
    do: Map.merge(promotion.values, Map.take(params, @promotion_fields ++ ["body"]))

  # --- closing act, NL1 end ---

  # All four fields the form offers are sent beside the cluster_id, one
  # emptied as null (ADR-0044's amendment: the writer may change any): the
  # write takes them over the proposal it showed (`shown:`), and keeps the
  # shown label's id as provenance only where they still say the label's
  # (closing act, NL1).
  defp promotion_attrs(promotion, params, security_id) do
    shown = promotion.values

    sent =
      Map.new(@promotion_fields, fn field ->
        value = if Map.has_key?(params, field), do: params[field], else: shown[field]
        {field, promotion_value(field, blank_to_nil(value))}
      end)

    sent
    |> Map.update!("headline", &unspelled(&1, promotion.proposal["headline"]))
    |> Map.put("security_id", security_id)
    |> Map.put("author", "operator")
    |> Map.put("body", params["body"] || "")
  end

  # --- closing act, ND2 begin ---
  # A proposed headline with an invisible character is shown spelled
  # (`[U+202E]`, ADR-0054 §4), never raw: an operator sees what to retype.
  # Sent back as shown, it is the story's title as stored, which the entry
  # refuses naming the headline, as it refuses it from the agent.
  defp spelled(nil), do: nil
  defp spelled(headline), do: Text.escape_invisible(headline)

  defp unspelled(sent, proposed) when is_binary(sent) and is_binary(proposed) do
    if sent != proposed and sent == spelled(proposed), do: proposed, else: sent
  end

  defp unspelled(sent, _proposed), do: sent

  # --- closing act, ND2 end ---

  defp blank_to_nil(value) when value in [nil, ""], do: nil
  defp blank_to_nil(value) when is_binary(value), do: value
  defp blank_to_nil(_other), do: nil

  defp promotion_value("tone", nil), do: nil

  # A tone outside −1..1, or not a number, goes as typed, and the write
  # refuses it naming the field.
  defp promotion_value("tone", value), do: LiveParam.integer(value, -1..1) || value

  defp promotion_value(_field, value), do: value

  # The write's refusal by field, as the form shows it: a field it renders
  # at the field, the rest (cluster_id, a story's own field) in the list.
  # A changeset's messages go through the "errors" domain as the research
  # form's do, so a German page reads them in German (closing act, ND1).
  defp promotion_errors(%Ecto.Changeset{} = changeset),
    do:
      changeset
      |> Ecto.Changeset.traverse_errors(&translate_research_error/1)
      |> promotion_errors()

  defp promotion_errors(errors) when is_map(errors) do
    {own, other} =
      errors
      |> Map.new(fn {field, messages} -> {to_string(field), List.wrap(messages)} end)
      |> Map.split(~w(headline body))

    rest =
      for {field, messages} <- other, message <- messages, do: "#{field}: #{message}"

    if rest == [], do: own, else: Map.put(own, "other", rest)
  end

  # --- S28 N8 end ---

  # --- S28 N9 begin ---
  # The chart's note pins (ADR-0056 A2, ADR-0044's amendment): the research
  # entries with a headline, from the log the pane already holds; never a
  # story or a raw item. An entry another supersedes is left out: the pin
  # has no room to say it was replaced or retracted, and the log shows it
  # marked.
  defp chart_notes(notes) do
    for note <- notes,
        is_binary(note.headline) and note.headline != "",
        note.superseded_by_ids == [],
        do: %{
          date: note.as_of,
          headline: note.headline,
          event_type: note.event_type,
          tone: note.tone
        }
  end

  # --- S28 N9 end ---

  # --- S29 N3 begin ---
  # A research entry's second line (board 03 A): „event type · tone“ as the
  # chart pin's tooltip reads it, a „machine-made“ badge where a news label
  # gave them, and „not on the chart“ for an entry the chart leaves out
  # because another supersedes it (`chart_notes/1`).
  defp entry_label(note), do: EventTypeLabel.line(note.event_type, note.tone)

  defp entry_label?(note),
    do: entry_label(note) != "" or not is_nil(note.news_label_id) or off_chart?(note)

  defp off_chart?(note),
    do: is_binary(note.headline) and note.headline != "" and note.superseded_by_ids != []

  # ADR-0056 E2: an entry's link is shown as its host (lower-cased) and opens
  # the link; a link without a host reads „link“, never the link in full.
  # S29 N4 moved it to `PortfolixirWeb.LinkDomain`, which the story's form
  # reads too.
  defp link_domain(url), do: LinkDomain.of(url)

  # --- S29 N3 end ---

  # ADR-0044 §6: the research log newest first and the thesis state derived
  # from it — one read, the projection computed over the rows just loaded.
  defp load_research_log(%{assigns: %{selected_security: %Security{id: id}}} = socket) do
    notes = Knowledge.list_notes(id)

    socket
    |> assign(:detail_notes, notes)
    |> assign(:detail_thesis_state, ThesisState.project(notes))
  end

  defp load_research_log(socket), do: socket

  defp holding_base_currencies(holdings) do
    holdings
    |> Enum.map(& &1.portfolio.base_currency_code)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  # UX-DR11 basis labels for the chart and its chart-as-table. Without any
  # booked split event nothing is (or could be) adjusted — the hint says
  # "as recorded" instead of claiming a split adjustment (E17 review,
  # finding 11).
  defp series_basis_label(:empty, _split_events), do: nil
  defp series_basis_label(_basis, []), do: gettext("as recorded")
  defp series_basis_label(:raw, _split_events), do: gettext("split-adjusted")
  defp series_basis_label(:provider_mirror, _split_events), do: gettext("provider-adjusted")

  defp series_basis_label(:mixed, _split_events),
    do: gettext("mixed (split-adjusted and provider-adjusted rows)")

  # Joins each holding row's per-position bucket override state and its depot's
  # default set, so the holdings tab can present inherit / explicit-empty /
  # explicit list distinctly (issue #446).
  defp decorate_holdings_with_buckets(holdings, security_id) do
    Enum.map(holdings, fn h ->
      case h.depot do
        %{id: depot_id} ->
          override = Buckets.position_override(depot_id, security_id)

          explicit =
            case override do
              {:explicit, ids} -> ids
              _ -> []
            end

          h
          |> Map.put(:override, override)
          |> Map.put(:explicit_bucket_ids, explicit)
          |> Map.put(:depot_default_bucket_ids, Buckets.depot_default_bucket_ids(depot_id))

        _ ->
          h
          |> Map.put(:override, :inherit)
          |> Map.put(:explicit_bucket_ids, [])
          |> Map.put(:depot_default_bucket_ids, [])
      end
    end)
  end

  # Routes the chosen override mode to the right Buckets write. The empty/list
  # split is what keeps explicit-empty distinct from inherit (ADR-0018).
  defp apply_position_override(depot, security, %{"mode" => "inherit"}) do
    case Buckets.clear_position_override(Actor.owner_ui(), depot, security) do
      :ok -> {:ok, :inherit}
      other -> other
    end
  end

  defp apply_position_override(depot, security, %{"mode" => "empty"}) do
    case Buckets.set_position_override(Actor.owner_ui(), depot, security, []) do
      :ok -> {:ok, :empty}
      other -> other
    end
  end

  defp apply_position_override(depot, security, params) do
    ids =
      params
      |> Map.get("bucket_ids", [])
      |> List.wrap()
      |> LiveParam.ids()

    case Buckets.set_position_override(Actor.owner_ui(), depot, security, ids) do
      :ok -> {:ok, :explicit}
      other -> other
    end
  end

  defp drop_blank_values(params) do
    params
    |> Enum.reject(fn {_key, value} -> value in [nil, ""] end)
    |> Map.new()
  end

  # "Field: message", the message through the "errors" Gettext domain like the
  # booking form's (E25 S6, board 11), so a German page reads "darf nicht in
  # der Zukunft liegen" rather than the changeset's English.
  # Each message keeps its field's form name, so a kind change can drop the
  # refusal of a field it no longer renders (closing act, D2).
  defp research_form_errors(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(&translate_research_error/1)
    |> Enum.flat_map(fn {field, messages} ->
      Enum.map(messages, &{Atom.to_string(field), "#{research_field_label(field)}: #{&1}"})
    end)
  end

  # The fields the form does not render for `kind`: the marker fields
  # outside evidence and event_result, the thesis fields outside thesis.
  defp research_hidden_fields(kind) do
    markers = if kind in SecurityNote.marker_kinds(), do: [], else: ~w(headline event_type tone)
    thesis = if kind == "thesis", do: [], else: ~w(conviction invalidation_condition time_stop)
    markers ++ thesis
  end

  # S29 N4: the fields a refused submit named, as the form's names, so each
  # control the form renders marks itself aria-invalid.
  defp research_form_invalid(changeset),
    do: changeset.errors |> Keyword.keys() |> Enum.uniq() |> Enum.map(&Atom.to_string/1)

  defp translate_research_error({message, opts}) do
    if count = opts[:count] do
      Gettext.dngettext(PortfolixirWeb.Gettext, "errors", message, message, count, opts)
    else
      Gettext.dgettext(PortfolixirWeb.Gettext, "errors", message, opts)
    end
  end

  # Only text goes back into the form: a value that is not a string (a
  # crafted nested map) is dropped rather than drawn.
  defp text_values(typed) do
    typed
    |> Enum.filter(fn {_key, value} -> is_binary(value) end)
    |> Map.new()
  end

  defp research_field_label(:body), do: gettext("Entry")
  defp research_field_label(:kind), do: gettext("Kind")
  defp research_field_label(:source_quality), do: gettext("Source quality")
  defp research_field_label(:source_url), do: gettext("Source link")
  defp research_field_label(:as_of), do: gettext("As of")
  defp research_field_label(:supersedes_id), do: gettext("Supersedes")
  defp research_field_label(:valid_until), do: gettext("Valid until")
  defp research_field_label(:conviction), do: gettext("Conviction")
  defp research_field_label(:invalidation_condition), do: gettext("Invalidation condition")
  defp research_field_label(:time_stop), do: gettext("Time stop")
  defp research_field_label(:headline), do: gettext("Headline")
  defp research_field_label(:event_type), do: gettext("Event type")
  defp research_field_label(:tone), do: gettext("Tone")
  defp research_field_label(field), do: Atom.to_string(field)

  # #920, pick H8.6 = A (board 08-dialogs-copy): a row action, the row's
  # asset-class select among them, that finds its security gone — deleted or
  # merged away by the API, MCP or another tab since the list loaded, or
  # under the action's own write — reloads the list, drops whatever pointed
  # at the security (a detail pane, a dialog, "Cannot delete") and says in
  # one note why the row went. The names are the ones the stale list showed,
  # twins told apart; a merge links the survivor (`Lifecycle.merged_into/2`'s
  # chain), a chain that ends at a deleted row reads as deleted.
  defp vanished(socket, id, known \\ nil) do
    note = vanished_note(socket.assigns, id, known)

    socket =
      socket
      |> drop_vanished(id)
      |> then(&if note, do: put_vanished_note(&1, note), else: &1)

    case socket.assigns.selected_security do
      %Security{id: ^id} ->
        socket
        |> assign(:keep_result_once, true)
        |> push_patch(to: securities_path(socket.assigns, id: nil))

      _other ->
        load_securities(socket)
    end
  end

  # The note answers a click whose control went with the row: the page
  # brings the result slot into view and focuses it (the closing act's H8.6
  # finding; board ux-review-2026-10-03/03-gamma-surface-repairs, G1), as
  # the history's heading takes the focus after a booking gone meanwhile
  # (H2's A6) — never <body> (WCAG 2.4.3).
  defp put_vanished_note(socket, note) do
    socket
    |> put_action_result(:note, note)
    |> push_event("focus-into-view", %{id: "securities-action-result"})
  end

  defp drop_vanished(socket, id) do
    socket
    |> assign(:delete_blocked, unless_vanished(socket.assigns.delete_blocked, id))
    |> assign(:logo_dialog_security, unless_vanished(socket.assigns.logo_dialog_security, id))
    |> then(fn socket ->
      case socket.assigns.editing_security do
        %Security{id: ^id} -> assign(socket, editing_security: nil, dialog_open?: false)
        _other -> socket
      end
    end)
    |> then(fn socket ->
      if socket.assigns.merge_source_id == id,
        do: assign(socket, :merge_source_id, nil),
        else: socket
    end)
  end

  defp unless_vanished(%{id: id}, id), do: nil
  defp unless_vanished(value, _id), do: value

  defp vanished_note(assigns, id, known) do
    stale = Enum.map(assigns.securities, &security_from_row/1)

    case Enum.find(stale, &(&1.id == id)) || known do
      nil ->
        nil

      security ->
        name = SecurityNames.label(assigns.twin_tags, security)

        case Lifecycle.merge_chain_end(:security, id) do
          {:live, survivor} ->
            StoredText.isolate(
              gettext("“%{name}” was merged into %{target} meanwhile; the list is reloaded.",
                name: StoredText.slot(:name),
                target: StoredText.slot(:target)
              ),
              name: name,
              target:
                StoredText.link(
                  securities_path(assigns, id: survivor),
                  survivor_label(assigns, stale, survivor)
                )
            )

          _deleted_or_none ->
            StoredText.isolate(
              gettext("“%{name}” was deleted meanwhile; the list is reloaded.",
                name: StoredText.slot(:name)
              ),
              name: name
            )
        end
    end
  end

  defp survivor_label(assigns, stale, survivor) do
    case Enum.find(stale, &(&1.id == survivor)) do
      nil -> survivor |> Catalog.get_security() |> then(&((&1 && &1.name) || ""))
      security -> SecurityNames.label(assigns.twin_tags, security)
    end
  end

  defp raced_delete_message(name) do
    gettext("%{name} changed while it was being deleted; nothing was deleted. Try again.",
      name: StoredText.slot(:name)
    )
    |> stored_result(name)
  end

  # #968, pick H8.8 (board 08-dialogs-copy): a result line that names a
  # stored name sets it in <bdi>, so a direction control it still carries
  # reorders at most the name, never the words after it.
  defp stored_result(translated, name), do: StoredText.isolate(translated, name: name)

  # A security merged away since the page showed it (closing act, γ CR-1)
  # opens no dialog: the page re-reads its own link, which follows the merge
  # to the survivor (ADR-0050 §12).
  defp open_quote_release(socket, id) do
    case Catalog.get_security(id) do
      %Security{} ->
        {:noreply, assign(socket, quote_release_open?: true, quotes_release_result: nil)}

      nil ->
        {:noreply, push_patch(socket, to: securities_path(socket.assigns, id: id))}
    end
  end

  defp put_action_result(socket, severity, message) do
    assign(socket, :action_result, {severity, message})
  end

  defp override_state_label(:inherit), do: gettext("inherited from depot")
  defp override_state_label(:explicit_empty), do: gettext("no buckets (excluded)")
  defp override_state_label({:explicit, _ids}), do: gettext("specific buckets")

  defp bucket_names([], _buckets), do: gettext("none")

  defp bucket_names(bucket_ids, buckets) do
    names =
      buckets
      |> Enum.filter(&(&1.id in bucket_ids))
      |> Enum.map_join(", ", & &1.name)

    if names == "", do: gettext("none"), else: names
  end

  defp load_security_classifications(security_id) do
    Classifications.list_trees()
    |> Enum.map(fn tree ->
      selected =
        Enum.find_value(tree.assignments, fn assignment ->
          assignment.security_id == security_id && assignment.category_id
        end)

      %{
        classification: tree.classification,
        editable: not tree.classification.built_in,
        categories: flat_categories(tree.categories),
        selected_category_id: selected
      }
    end)
  end

  defp flat_categories(categories) do
    grouped = Enum.group_by(categories, & &1.parent_id)
    flat_categories_level(grouped, nil, 0)
  end

  defp flat_categories_level(grouped, parent_id, depth) do
    grouped
    |> Map.get(parent_id, [])
    |> Enum.flat_map(fn category ->
      [{category, depth} | flat_categories_level(grouped, category.id, depth + 1)]
    end)
  end

  defp choose_security_category(socket, security_id, classification_id, "__new__") do
    socket
    |> assign(:detail_new_category_for, classification_id)
    |> assign(:detail_classifications, load_security_classifications(security_id))
  end

  defp choose_security_category(socket, security_id, classification_id, category_id) do
    apply_classification_change(security_id, classification_id, category_id)

    socket
    |> assign(:detail_new_category_for, nil)
    |> assign(:detail_classifications, load_security_classifications(security_id))
  end

  defp apply_classification_change(security_id, classification_id, category_id)
       when category_id in [nil, ""] do
    Classifications.unassign_security(Actor.owner_ui(), security_id, classification_id)
  end

  defp apply_classification_change(security_id, classification_id, category_id) do
    case LiveParam.fetch_id(category_id) do
      {:ok, category} ->
        Classifications.assign_security(
          Actor.owner_ui(),
          security_id,
          classification_id,
          category
        )

      _ ->
        {:error, :invalid}
    end
  end

  defp range_to_dates(range, security_id) do
    today = Clock.today()

    case range do
      "1M" -> {Date.add(today, -30), today}
      "3M" -> {Date.add(today, -90), today}
      "6M" -> {Date.add(today, -180), today}
      "YTD" -> {Date.new!(today.year, 1, 1), today}
      "1Y" -> {Date.add(today, -365), today}
      "3Y" -> {Date.add(today, -3 * 365), today}
      "5Y" -> {Date.add(today, -5 * 365), today}
      "MAX" -> {oldest_date(security_id) || today, today}
      _ -> {Date.add(today, -365), today}
    end
  end

  defp sync_crash_result(reason) do
    {:ok,
     %{
       ok: 0,
       skipped: 0,
       error: 1,
       results: [%{status: :error, reason: reason}]
     }}
  end

  # Fires a browser/OS notification for a completed background action. The
  # client only surfaces it while the tab is in the background (see
  # `Portfolixir.osNotify`), so it never duplicates the on-page feedback.
  defp notify_os(socket, title, body, tag) do
    push_event(socket, "os-notify", %{title: title, body: body, tag: tag})
  end

  # One security's sync, in the background (the row menu's "Sync prices"
  # and the release result's follow-up): the busy sync button shows the
  # progress, no toast, and `:sync_done` brings the answer.
  # H39: one sync of this page at a time, refused server-side.
  defp start_security_sync(%{assigns: %{sync_running?: true}} = socket, _sec), do: socket

  defp start_security_sync(socket, %Security{} = sec) do
    parent = self()

    {:ok, task} =
      CappedAsync.start(fn ->
        await_watch()

        result =
          try do
            QuoteSync.sync_security(sec)
          rescue
            exception ->
              Logger.error(
                "QuoteSync.sync_security crashed for ##{sec.id}: " <>
                  Exception.format(:error, exception, __STACKTRACE__)
              )

              %{status: :error, reason: :crashed}
          catch
            kind, reason ->
              Logger.error(
                "QuoteSync.sync_security exited for ##{sec.id}: #{inspect({kind, reason})}"
              )

              %{status: :error, reason: :exited}
          end

        send(parent, {:sync_done, result})
      end)

    # Progress is shown by the busy sync button (`sync_running?`); no toast.
    socket
    |> watch_task(task, {:sync_done, %{status: :error, reason: :exited}})
    |> assign(:sync_running?, true)
    |> assign(:action_result, nil)
  end

  # #941: the heap cap kills a task past it, and a killed task never reaches
  # its own `send`. Each sync task and each logo lookup is monitored, with the
  # message its body would answer for an exit, so the busy button or the busy
  # note still ends. The task's body opens with `await_watch/0`: it runs once
  # its monitor is set, so it cannot end before it. A task that ended first
  # would be reported `:noproc`, which cannot tell one that answered from one
  # that was killed, and a fast lookup's answer would be followed by its
  # failure.
  defp watch_task(socket, task, exit_message) do
    ref = Process.monitor(task)
    send(task, :watched)
    assign(socket, :watched_tasks, Map.put(socket.assigns.watched_tasks, ref, exit_message))
  end

  defp await_watch do
    receive do
      :watched -> :ok
    end
  end

  # #1012 (Sprint 18 U5, board ux-design-2026-10-02/07-phone-390, H7.1b): the
  # sync keeps a manual quote wherever the provider returns a close for the
  # same day (`protect_manual: true`) and counts it per security as
  # `skipped_manual`. The result says so, summed over every security the sync
  # touched — the collisions, not every manual quote (the Quotes tab's note
  # counts those). "Skipped" stays reserved for a security the sync did not
  # query at all.
  defp sync_summary(result) do
    case kept_manual(result) do
      0 ->
        sync_flash(result)

      kept ->
        sync_flash(result) <>
          " " <>
          ngettext(
            "One manual quote was left standing where the provider returned a close.",
            "%{count} manual quotes were left standing where the provider returned a close.",
            kept
          )
    end
  end

  defp kept_manual({:ok, %{results: results}}) when is_list(results),
    do: results |> Enum.map(&kept_manual/1) |> Enum.sum()

  defp kept_manual(%{skipped_manual: kept}) when is_integer(kept), do: kept
  defp kept_manual(_result), do: 0

  defp sync_flash({:error, :sync_in_progress}) do
    gettext(
      "A price sync of every security is already running; it was not started a second time."
    )
  end

  defp sync_flash({:ok, %{ok: ok, skipped: 0, error: 0}}) when ok > 0 do
    gettext("Prices synced.")
  end

  defp sync_flash({:ok, %{ok: ok, skipped: skipped, error: error}}) do
    gettext("Price sync finished: %{ok} synced, %{skipped} skipped, %{error} failed.",
      ok: ok,
      skipped: skipped,
      error: error
    )
  end

  defp sync_flash(%{status: :ok}), do: gettext("Prices synced.")

  defp sync_flash(%{status: :skipped, reason: reason}) do
    gettext("Price sync skipped: %{reason}", reason: sync_reason(reason))
  end

  defp sync_flash(%{status: :error, reason: reason}) do
    gettext("Price sync failed: %{reason}", reason: sync_reason(reason))
  end

  defp sync_flash(_), do: gettext("Price sync failed.")

  # #1033 (H7.4): the reasons a single security's sync can reach before it
  # fetches anything (QuoteSync's skips and its single-flight lock) read as
  # words; a provider's own error stays as it answered.
  # #1410 (Sprint 28 Q1): a feed set to Manual or None stops every sync, so
  # no provider fetches the security; the same words, no new sentence.
  defp sync_reason(reason) when reason in [:no_provider_adapter, :manual_feed],
    do: gettext("No quote provider fetches this security.")

  defp sync_reason(:missing_ticker),
    do: gettext("The quote provider needs the security's ticker.")

  defp sync_reason(:missing_currency),
    do: gettext("The security has no currency.")

  defp sync_reason(:sync_in_progress),
    do: gettext("A sync of this security is already running.")

  # Sprint 28 closing act (UAT line on #1411, QA3): a refusal for another
  # currency reads as a sentence; a stated value that is no currency code
  # is never shown, it stays in the log.
  defp sync_reason({:currency_mismatch, stated}) when is_binary(stated),
    do:
      gettext(
        "The quote provider reports prices in %{currency}, not in the security's currency; nothing was stored.",
        currency: stated
      )

  defp sync_reason({:invalid_currency, _value}),
    do: gettext("The quote provider stated no valid currency; nothing was stored.")

  defp sync_reason(reason) when is_atom(reason), do: Atom.to_string(reason)
  defp sync_reason(reason), do: inspect(reason)

  defp oldest_date(security_id) do
    case Quotes.range(security_id, ~D[1900-01-01], Clock.today()) do
      [] -> nil
      [first | _] -> first.date
    end
  end

  defp ranges, do: @ranges

  # #1033 (Sprint 18 U5, board ux-design-2026-10-02/07-phone-390, H7.3): one
  # label for the detail's range tokens, used by the Chart tab's buttons and
  # the Quotes tab's basis line that points at them, so the two agree. The
  # app's one period vocabulary in the reader's language ("1J" in German, as
  # Wealth and the Overview's KPI strip say), with "Max" cased as
  # EXPERIENCE.md → Period control has it. The URL and the event value stay
  # the code.
  defp range_label("1M"), do: gettext("1M")
  defp range_label("3M"), do: gettext("3M")
  defp range_label("6M"), do: gettext("6M")
  defp range_label("YTD"), do: gettext("YTD")
  defp range_label("1Y"), do: gettext("1Y")
  defp range_label("3Y"), do: gettext("3Y")
  defp range_label("5Y"), do: gettext("5Y")
  defp range_label("MAX"), do: gettext("Max")
  defp range_label(@cycle_range), do: pgettext("chart range", "Cycle")
  defp range_label(nil), do: gettext("default")
  defp range_label(range), do: range

  defp load_securities(socket) do
    dq = socket.assigns.dq

    opts = [
      query: socket.assigns.query,
      holding_status: socket.assigns.holding_status,
      filters: socket.assigns.filters,
      sort: catalog_sort(socket.assigns.sort),
      # #717: the currency chip family — OR within the family, in the query.
      currencies: socket.assigns.cur,
      # #731: the same `updated_at > cut` query the API's `?since=` runs —
      # one semantics, two surfaces. nil passes straight through.
      updated_since: socket.assigns.since && socket.assigns.since.cut
    ]

    # The predicate's query half — the logo condition and, for the three
    # catalog-hygiene checks, the benchmark and retired exclusions — merged
    # over the page's own options, as `DataQuality.list/2` merges it, so the
    # page lists what the Overview counts (PR #1102).
    opts = if dq, do: Keyword.merge(opts, DataQuality.list_opts(dq)), else: opts

    securities =
      opts
      |> Catalog.list_securities_with_metrics()
      # The metric-derived half runs post-enrichment; the query half is already
      # in `opts` above (#705). `safe_dq/1` has already reduced anything
      # unrecognised to nil, which `refine/3` passes straight through. One rule
      # with the dashboard's count, so a count of N links to a list of N by
      # construction rather than by agreement.
      |> DataQuality.refine(dq)
      # #717: the class chips filter on the EFFECTIVE class — the same value
      # the list displays — while the Unclassified chip stays a stored-column
      # filter (#700). In memory because the effective class is derived.
      |> refine_by_class(socket.assigns.class)

    socket
    |> assign_securities(securities)
    |> assign(:dq_two_scales, two_scales_findings(dq, securities))
    |> assign(:chip_currencies, Catalog.currencies_in_use())
    |> assign(:chip_classes, Catalog.effective_asset_classes_in_use())
    |> attach_classification_columns()
    |> apply_classification_sort()
  end

  # #1121 (board 02, N3.2 A): the findings of the bonds the list shows under
  # `?dq=two_scales`, with their direction and both figures. Read over the
  # rows below, which `DataQuality.refine/3` narrowed by the same guard, so
  # the notes name exactly the rows the count opened (#705).
  defp two_scales_findings("two_scales", rows),
    do: rows |> Enum.map(&security_from_row/1) |> Bonds.two_scales_among()

  defp two_scales_findings(_dq, _rows), do: []

  defp refine_by_class(rows, []), do: rows

  defp refine_by_class(rows, classes) do
    Enum.filter(rows, fn row ->
      Security.effective_asset_class(security_from_row(row)) in classes
    end)
  end

  # Classification columns (#565) are resolved outside the catalog query: the
  # catalog falls back to its default sort and the rows are sorted here once
  # the per-level category names are attached.
  defp catalog_sort({{:classification, _id, _level}, _dir}), do: {:name, :asc}
  defp catalog_sort(sort), do: sort

  # Attaches the per-level category name of every visible classification
  # column (plus a classification sort key) into each row's metrics map, so
  # the shared field/value plumbing renders and sorts them like metrics.
  defp attach_classification_columns(socket) do
    case classification_column_keys(socket) do
      [] ->
        socket

      keys ->
        rows = socket.assigns.securities
        securities = Enum.map(rows, &security_from_row/1)

        value_maps =
          Map.new(keys, fn {:classification, id, level} = key ->
            case Classifications.security_level_names(id, level, securities) do
              {:ok, names} -> {key, names}
              {:error, _} -> {key, %{}}
            end
          end)

        rows =
          Enum.map(rows, fn row ->
            sec_id = security_id(row)

            Enum.reduce(value_maps, row, fn {key, names}, acc ->
              put_row_metric(acc, key, Map.get(names, sec_id))
            end)
          end)

        assign_securities(socket, rows)
    end
  end

  defp classification_column_keys(socket) do
    sort_key =
      case socket.assigns.sort do
        {{:classification, _, _} = key, _dir} -> [key]
        _ -> []
      end

    socket.assigns.visible_columns
    |> Enum.filter(&match?({:classification, _, _}, &1))
    |> Kernel.++(sort_key)
    |> Enum.uniq()
  end

  defp put_row_metric(%SecurityWithMetrics{metrics: metrics} = row, key, value) do
    %{row | metrics: Map.put(metrics, key, value)}
  end

  defp put_row_metric(row, _key, _value), do: row

  defp apply_classification_sort(socket) do
    case socket.assigns.sort do
      {{:classification, _, _} = key, dir} ->
        rows =
          Enum.sort_by(
            socket.assigns.securities,
            &row_metric(&1, key),
            name_comparator(dir)
          )

        assign_securities(socket, rows)

      _ ->
        socket
    end
  end

  defp row_metric(%SecurityWithMetrics{metrics: metrics}, key), do: Map.get(metrics, key)
  defp row_metric(_row, _key), do: nil

  # Rows without a category on the sorted level stay last in both directions.
  defp name_comparator(:asc) do
    fn
      nil, nil -> true
      nil, _b -> false
      _a, nil -> true
      a, b -> a <= b
    end
  end

  defp name_comparator(:desc) do
    fn
      nil, nil -> true
      nil, _b -> false
      _a, nil -> true
      a, b -> a >= b
    end
  end

  # The shared date rule (E25 S4): an ISO date inside the ledger's range, so a
  # year far outside it is the field's error, not a chart range.
  defp parse_detail_range(from_str, to_str) do
    with {:from, {:ok, from}} <- {:from, BoundedDate.parse(from_str)},
         {:to, {:ok, to}} <- {:to, BoundedDate.parse(to_str)},
         {:order, false} <- {:order, Date.compare(from, to) == :gt} do
      {:ok, from, to}
    else
      {:from, _} -> {:error, :from}
      {:to, _} -> {:error, :to}
      {:order, _} -> {:error, :order}
    end
  end

  defp detail_range_error_message(:order),
    do: gettext("The end date is before the start date.")

  defp detail_range_error_message(_field),
    do: gettext("Not a date — use YYYY-MM-DD.")

  defp dq_label("stale_quote"),
    do: gettext("No quote in %{days} days", days: DataQuality.stale_days())

  defp dq_label("missing_quote"), do: gettext("No quote at all")
  defp dq_label("missing_logo"), do: gettext("No logo")
  defp dq_label("missing_fx"), do: gettext("Missing FX rate")
  # #1068 (D-15): the bonds the two-scales guard flags, either direction.
  defp dq_label("two_scales"), do: gettext("Priced on two scales")
  # #1101 (D-7; board 02, L2 A), #1414: the securities, held or not, whose
  # quotes contradict their bookings. A removable chip; no one-tap chip.
  defp dq_label("implausible_quote"), do: gettext("Quote does not match bookings")
  # --- S35 L2 begin ---
  # #1494 (N-06): the securities whose stored asset class is none of the
  # classes. A removable chip; no one-tap chip.
  defp dq_label("asset_class_outside_set"), do: gettext("Asset class outside the set")
  # --- S35 L2 end ---

  # -- #717 chip helpers ------------------------------------------------------

  # The chip row's data-quality chips, with the spec's short chip names
  # (missing_logo stays a builder condition — it has its own overview entry
  # and is not in the fixed chip set); since #1415 currency_mismatch too.
  defp dq_chip_options do
    [
      {"stale_quote", gettext("Stale quote")},
      {"missing_quote", gettext("No price")},
      {"missing_fx", gettext("Missing FX")},
      # #1415 (board ux-design-2026-11-08-sprint28/05 ③): beside "Missing FX".
      {"currency_mismatch", gettext("Currency mismatch")}
    ]
  end

  defp unclassified_filter?(%{key: :asset_class, op: :is_nil}), do: true
  defp unclassified_filter?(_filter), do: false

  defp unclassified_active?(filters), do: Enum.any?(filters, &unclassified_filter?/1)

  # A condition a one-tap chip expresses; everything else is the builder's,
  # and is what the "More filters" count counts.
  defp chip_expressible?(filter), do: unclassified_filter?(filter)

  defp builder_filter_count(filters), do: Enum.count(filters, &(not chip_expressible?(&1)))

  # A dq id without a one-tap chip (missing_logo) keeps the removable-chip
  # form and counts toward "More filters" — demotion never hides state.
  defp removable_dq?(dq),
    do: dq != nil and dq not in ~w(stale_quote missing_quote missing_fx currency_mismatch)

  defp more_filters_count(filters, dq),
    do: builder_filter_count(filters) + if(removable_dq?(dq), do: 1, else: 0)
end
