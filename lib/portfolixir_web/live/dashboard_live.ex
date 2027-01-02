defmodule PortfolixirWeb.DashboardLive do
  @moduledoc """
  The dashboard page (ADR-0062 §3, §4, §6, §12; ADR-0022's amendment of
  2026-11-21, point 4; Sprint 31 D3): `/` and `/dashboards/:id`.

  * **Which dashboard.** With no stored dashboard, `/` shows the template
    „Überblick“ read-only, with the banner „Vorlage · mitgeliefert, nur
    lesend“ and „Anpassen“, which copies it (`Dashboards.copy_template/3`,
    the first write) and opens the copy. With stored dashboards, `/` opens
    the first by position and `/dashboards/:id` the one named; an unknown
    id opens `/`. **A read never writes**: rendering a template stores
    nothing.
  * **The scope.** A dashboard with a view of its own reads it
    (ADR-0062's amendment of 2026-11-25, point 4; Sprint 32 S1), and the
    bar names it as the dashboard's, with no menu; one whose own view was
    deleted reads as one without and the bar says so. Without one the
    dashboard reads the user's default view, Everything when none is set,
    as the Overview did; `?scope=` (a view's id, or `total`) picks another
    for this address only, never stored; the views are read again at each
    address and as each read lands, so one deleted since reads the default
    and the bar says so (S40 G2 and its closing act). An item's
    `settings.view_id`
    overrides either for that widget; a view that no longer exists reads
    the dashboard's scope and the widget's footer says so (§2).
  * **The widgets.** Each item of the layout is drawn by its kind in the
    frame of `PortfolixirWeb.Dashboard.Widget`, in reading order, placed
    on the 12-column grid in the wide class and in one column or a grid
    of two units below it, a sized tile in its one form and a section
    („Zeile“) in its narrow form (CSS's choice, by the window's size, §6;
    ADR-0062's amendments of 2026-12-08, point 3, and 2026-12-10). The
    Overview's cards are the kinds `total_value`, `data_quality`, `due`,
    `off_target`, `movers`, `bitcoin_cycle` and `sale_review`, each drawing
    exactly the read the card drew (§12). Sprint 31 D4 adds four
    sections — `performance`, `allocation_drift`, `snapshots` and
    the crashes (`dips` since Sprint 44), each drawn by its module under
    `PortfolixirWeb.Dashboard.Widgets` from its source's read for the
    widget's scope and its period (below) — gives „Gesamtwert“ and
    „Datenqualität“ their M size, and draws every widget, one with nothing
    to say with its quiet line.
  * **The period** (ADR-0062 §5; idea board 05, A; Sprint 31 D5). One
    period above every dashboard, in the top bar: 1T, 1W, 1M, 3M, 6M, YTD,
    1J, 3J, 5J, Max, 1J the default; the address takes every key of the
    period vocabulary (`Portfolixir.Periods`, the registry's
    `Widgets.periods/0`, Sprint 32 T1). The
    address carries it as `?period=` when it is not 1J, so a link opens a
    dashboard on its period; a value that is no period, or one not yet
    begun, opens 1J. A pick is
    remembered per browser (the `PeriodMemory` hook under the key
    `dashboard.period`), so a dashboard opened without one in its address
    reopens it; a switch to another dashboard on the same page keeps it
    and writes it into the new address. Each
    widget follows it, or the period its ⋯ menu pinned (`settings.period`,
    stored through the journaled replace with the lock_version read; a
    stale one shows the stored dashboard), and its frame says which
    (`PortfolixirWeb.Dashboard.Widget.with_period/3`).
  * **The first run.** With no transaction, the page is the onboarding
    wizard, led by the workflow path until the depot pair exists; with one
    the path stays a first-run card on the template alone.
  """
  use PortfolixirWeb, :live_view

  alias Plug.Conn.Query
  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.DataQuality
  alias Portfolixir.Catalog.SecurityCycles
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Layout
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger
  alias Portfolixir.Periods
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Allocation
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.Movers
  alias Portfolixir.Portfolios.PricingContext
  alias Portfolixir.Portfolios.RealizedGains
  alias Portfolixir.Portfolios.Targets
  alias Portfolixir.Portfolios.Valuation
  alias Portfolixir.Settings
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.ClassificationName
  alias PortfolixirWeb.Components.ChartPlot
  alias PortfolixirWeb.Components.CycleChart
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.AddDialog
  alias PortfolixirWeb.Dashboard.DipsTable
  alias PortfolixirWeb.Dashboard.Edit
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.KeptView
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.MoversCard
  alias PortfolixirWeb.Dashboard.PeriodMenu
  alias PortfolixirWeb.Dashboard.PreviewLive
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Allocation, as: AllocationWidget
  alias PortfolixirWeb.Dashboard.Widgets.AllocationDrift, as: AllocationDriftWidget
  alias PortfolixirWeb.Dashboard.Widgets.CashAccounts, as: CashAccountsWidget
  alias PortfolixirWeb.Dashboard.Widgets.Contribution, as: ContributionWidget
  alias PortfolixirWeb.Dashboard.Widgets.Costs, as: CostsWidget
  alias PortfolixirWeb.Dashboard.Widgets.CrashChart, as: CrashChartWidget
  alias PortfolixirWeb.Dashboard.Widgets.CrashWindows, as: CrashWindowsWidget
  alias PortfolixirWeb.Dashboard.Widgets.Cycle, as: CycleWidget
  alias PortfolixirWeb.Dashboard.Widgets.DataNotes, as: DataNotesWidget
  alias PortfolixirWeb.Dashboard.Widgets.Dips, as: DipsWidget
  alias PortfolixirWeb.Dashboard.Widgets.DistanceToHigh, as: DistanceToHighWidget
  alias PortfolixirWeb.Dashboard.Widgets.ExternalFlows, as: ExternalFlowsWidget
  alias PortfolixirWeb.Dashboard.Widgets.Income, as: IncomeWidget
  alias PortfolixirWeb.Dashboard.Widgets.KeyFigures, as: KeyFiguresWidget
  alias PortfolixirWeb.Dashboard.Widgets.Line
  alias PortfolixirWeb.Dashboard.Widgets.MonthlyReturns, as: MonthlyReturnsWidget
  alias PortfolixirWeb.Dashboard.Widgets.OwnRules, as: OwnRulesWidget
  alias PortfolixirWeb.Dashboard.Widgets.Performance, as: PerformanceWidget
  alias PortfolixirWeb.Dashboard.Widgets.PerformanceSection
  # --- S42 P1 begin ---
  alias PortfolixirWeb.Dashboard.Widgets.PredictionCalibration, as: PredictionCalibrationWidget
  alias PortfolixirWeb.Dashboard.Widgets.PredictionList, as: PredictionListWidget
  alias PortfolixirWeb.Dashboard.Widgets.PredictionRead
  # --- S42 P1 end ---
  alias PortfolixirWeb.Dashboard.Widgets.Positions, as: PositionsWidget
  alias PortfolixirWeb.Dashboard.Widgets.RealizedGains, as: RealizedGainsWidget
  alias PortfolixirWeb.Dashboard.Widgets.RiskLens, as: RiskLensWidget
  alias PortfolixirWeb.Dashboard.Widgets.SaleHindsight, as: SaleHindsightWidget
  alias PortfolixirWeb.Dashboard.Widgets.SnapshotComparison, as: SnapshotComparisonWidget
  alias PortfolixirWeb.Dashboard.Widgets.SnapshotList, as: SnapshotListWidget
  alias PortfolixirWeb.Dashboard.Widgets.Snapshots, as: SnapshotsWidget
  alias PortfolixirWeb.Dashboard.Widgets.TaxBudget, as: TaxBudgetWidget
  alias PortfolixirWeb.Dashboard.Widgets.TaxScope
  alias PortfolixirWeb.Dashboard.Widgets.TaxStatements, as: TaxStatementsWidget
  alias PortfolixirWeb.Dashboard.Widgets.TradingActivity, as: TradingActivityWidget
  alias PortfolixirWeb.DateInput
  alias PortfolixirWeb.DeletePreviewDialog
  alias PortfolixirWeb.ExcludedSales
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveMenu
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.LoadMore
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SaleHindsightSection
  alias PortfolixirWeb.SecurityEventLabel
  alias PortfolixirWeb.SecurityNames
  alias PortfolixirWeb.StoredText
  alias PortfolixirWeb.Transactions.LedgerChecks
  alias PortfolixirWeb.ValuationNotes

  require CappedAsync

  # A category counts as off target by the one rule both drift widgets
  # apply, `AllocationDriftWidget.off_target/1`: ±5 pp or more of the
  # steering basis, every level of the tree (ADR-0022 dashboard; drift per
  # ADR-0023: actual − target; Sprint 31 closing act, money lens MO4).
  @max_alerts 5
  # #984 (pick G1-A): the Overview's closed-trades card lists the newest five.
  @closed_trades_shown 5

  # The kinds whose figures come from the view-scoped value and drift read.
  @scoped_kinds ~w(total_value off_target)
  # Those of the overview's read: the same and the data's findings.
  @overview_kinds ["data_quality" | @scoped_kinds]

  # A page's background reads at work at once (Sprint 31 closing act,
  # security lens SE1): the rest wait in the order asked (`read/4`).
  @max_reads 4

  @impl true
  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign_counts()
      |> assign(
        board: nil,
        items: [],
        scope_id: nil,
        own_view: :none,
        scope_gone: false,
        scope_empty: false,
        load_key: nil,
        cards: %{},
        attention: %{},
        movers: %{},
        reads: MapSet.new(),
        asked: %{},
        data_quality: nil,
        stale_ttwror: nil,
        period: Widgets.default_period(),
        period_addressed: false,
        # Sprint 32 T4 (board 04): the own periods and the quick choice,
        # both stored on the server, read once per mount and again after
        # a write from this page; the menu and its dialog.
        saved_periods: Periods.list_saved(),
        quick: Periods.quick_choice(),
        period_menu: false,
        period_pin: nil,
        period_dialog: nil,
        period_say: nil,
        pin_error: nil,
        closed_trades: nil,
        customize_error: nil,
        edit: nil,
        edit_say: nil,
        edit_note: nil,
        edit_name_error: nil,
        delete_preview: nil,
        adding: nil,
        # Sprint 41 F2: the item the address names at its full size
        # (`?full=`), and the one the page draws so (nil: the grid).
        full: nil,
        full_shown: nil,
        # The „Zeile“ the first address named, `{kind, row}`, until the page
        # has scrolled to it (`arrive_at/1`).
        arrival: nil
      )
      |> assign_widget_reads()
      # #828 (design pick D3-A): the due dates, read synchronously — the
      # calendar is a small table and the card must not depend on the
      # async overview read that carries the drift alerts.
      |> assign(:upcoming_events, upcoming_events())
      # S29 H8 (ADR-0060 §11): a card „‹Name›-Zyklus“ per security with the
      # cycle view, read synchronously like the calendar — a bound security
      # is rare, and its read is the one the chart and the API answer from.
      |> assign(:cycle_views, SecurityCycles.views())
      # Sprint 32 L3: the first one's closes for the XL chart.
      |> then(&assign(&1, :cycle_closes, CycleWidget.closes(&1.assigns.cycle_views)))
      # #984 (pick G1-A): the closed-trades card appears only where a sell
      # is booked — a cheap fact read now, so a ledger without one never
      # paints a placeholder for a card that cannot appear.
      |> assign_has_sells()

    {:ok, socket}
  end

  # --- which dashboard, which scope (ADR-0062 §2, §3) --------------------------

  @impl true
  def handle_params(params, uri, socket) do
    case board(socket.assigns.live_action, params, socket.assigns.edit) do
      :not_found ->
        {:noreply, push_navigate(socket, to: "/")}

      board ->
        {socket, scope_id} = resolve_scope(socket, board, params)
        {period, kept?} = address_period(params, socket, board)
        shown = socket.assigns.full_shown
        arrived? = is_nil(socket.assigns.board)

        socket =
          socket
          |> assign(period: period, pin_error: nil, full: full_param(params))
          |> say_dropped_edit(board)
          |> first_arrival(Map.has_key?(params, "period"))
          |> show(board, scope_id)
          |> full_changed(shown)
          |> then(&if(arrived?, do: arrive_at(&1), else: &1))
          |> open_requested_edit(params, uri)

        # A switch from one dashboard to another on this page keeps the
        # period, and the new address names it (ADR-0062 §5).
        if kept? and period != Widgets.default_period(),
          do: {:noreply, push_patch(socket, to: with_period(uri, period), replace: true)},
          else: {:noreply, socket}
    end
  end

  # The period an address names: one of the registry's, else 1J for a
  # value that is no period. An address that names none keeps the period
  # this page already shows only on a switch to another dashboard; the
  # same dashboard's address without one — Back from `?period=3m` — opens
  # 1J, as it says (Sprint 31 closing act, correctness lens C5). A fresh
  # page opens 1J, which the browser's memory may then replace.
  defp address_period(%{"period" => period}, _socket, _board) do
    if period?(period),
      do: {period, false},
      else: {Widgets.default_period(), false}
  end

  defp address_period(_params, %{assigns: %{board: %{key: shown}, period: period}}, %{key: key})
       when shown != key,
       do: {period, true}

  defp address_period(_params, _socket, _board), do: {Widgets.default_period(), false}

  # Whether the page's first address named a period: the browser's memory
  # then asks for none (`#dashboard-period-memory`, `data-addressed`).
  defp first_arrival(%{assigns: %{board: nil}} = socket, named?),
    do: assign(socket, :period_addressed, named?)

  defp first_arrival(socket, _named?), do: socket

  # `uri`'s path and query with its period replaced by `period`, named
  # after the address's other pairs, none for the default.
  defp with_period(uri, period) do
    uri = URI.parse(uri)

    kept =
      (uri.query || "")
      |> URI.query_decoder()
      |> Enum.reject(fn {key, _value} -> key == "period" end)

    case kept ++ period_pairs(period) do
      [] -> uri.path
      pairs -> uri.path <> "?" <> URI.encode_query(pairs)
    end
  end

  # --- S41 F2 begin ---
  # The full size (ADR-0062's addition of 2026-12-15, point 6; board 04 A):
  # the address names the item by its full key (`Widget.full_key/1`), its
  # kind and id suffix, as `?full=performance-2`; a value that names no
  # item of the layout opens the dashboard as it is, one that names a
  # „Zeile“ opens it there (`arrive_at/1`).
  defp full_param(%{"full" => key}) when is_binary(key) and key != "", do: key
  defp full_param(_params), do: nil

  # #1620 (ADR-0062's second amendment of 2027-01-01, point 5): a „Zeile“ is
  # its full size already, so the page that opens with one named in its
  # address is scrolled to it, once every read has landed: a section above
  # it is higher with its answer than its skeleton was. The first widget is
  # in the window by itself.
  defp arrive_at(%{assigns: %{full: key, full_shown: nil, items: [_first | below]}} = socket)
       when is_binary(key) do
    row = Enum.find(below, &(&1.size == "row" and Widget.full_key(&1) == key))
    assign(socket, :arrival, row && {row.kind, row.row})
  end

  defp arrive_at(socket), do: socket

  defp arrived(%{assigns: %{arrival: {kind, row}, reads: reads}} = socket) do
    if MapSet.size(reads) == 0 do
      target = "#dashboard-grid > [data-widget-kind='#{kind}'][data-row='#{row}']"

      socket
      |> assign(:arrival, nil)
      |> push_event("focus-into-view", %{first: target, arrival: true})
    else
      socket
    end
  end

  defp arrived(socket), do: socket

  # `address` with `?full=` set to `key`, or dropped for nil, its other
  # pairs kept in their order (the period, the scope).
  defp with_full(address, key) do
    uri = URI.parse(address || "/")

    kept =
      (uri.query || "")
      |> URI.query_decoder()
      |> Enum.reject(fn {name, _value} -> name == "full" end)

    case kept ++ if(key, do: [{"full", key}], else: []) do
      [] -> uri.path || "/"
      pairs -> (uri.path || "/") <> "?" <> URI.encode_query(pairs)
    end
  end

  # The page address's pairs the benchmark picker sends again (Sprint 41
  # closing act, group F, finding 1): all but the benchmark's own, which
  # the form's fields set, so „Anwenden“ keeps the full size, the period,
  # the scope and the locale the operator is on.
  @benchmark_keys ~w(benchmark benchmark[] benchmark_order benchmark_rate)

  defp benchmark_kept(address) when is_binary(address) do
    (URI.parse(address).query || "")
    |> URI.query_decoder()
    |> Enum.reject(fn {name, _value} -> name in @benchmark_keys end)
  end

  defp benchmark_kept(_address), do: []

  # The full size opened or left by an address on the same dashboard: the
  # items are the full one or the grid's again, the reads it needs start
  # (each only once, `read/4`), and the focus goes to „Verkleinern“ on the
  # way in, to the item's „Vergrößern“ on the way back.
  defp full_changed(socket, before) do
    case assign_items(socket) do
      %{assigns: %{full_shown: ^before}} = socket ->
        socket

      socket ->
        socket |> start_movers() |> start_widget_reads() |> full_focus(before)
    end
  end

  defp full_focus(socket, before) do
    case {before, socket.assigns.full_shown} do
      {_before, key} when is_binary(key) ->
        push_event(socket, "dashboard-edit-focus", %{ids: ["widget-full-close-" <> key]})

      # An S tile on the 12-column grid draws no icon in its head (its
      # menu holds „Vergrößern“): the focus goes to its ⋯ there.
      {key, nil} when is_binary(key) ->
        push_event(socket, "dashboard-edit-focus", %{
          ids: ["widget-full-open-" <> key, "widget-menu-" <> key]
        })

      _none ->
        socket
    end
  end

  # The items at the full size: the one the address names, alone, where
  # the layout holds it and it is no „Zeile“ (`Widget.full_item/1`); else
  # the grid's.
  defp full_view(items, nil), do: {items, nil}

  defp full_view(items, key) do
    with %{} = item <- Enum.find(items, &(Widget.full_key(&1) == key)),
         %{} = full <- Widget.full_item(item) do
      {[full], key}
    else
      _none -> {items, nil}
    end
  end

  # --- S41 F2 end ---

  # --- S32 T4 begin ---
  # A star: the quick choice takes the period or lets it go, stored under
  # the UI's actor; the status line says which, or why not.
  # The keys are read fresh (`Periods.quick_choice/0` leaves out an own
  # period deleted elsewhere since the page read them), so the store never
  # refuses a key this page could not know was gone (S32 closing act).
  defp quick_toggle(socket, key) do
    keys = Periods.quick_choice().keys
    on? = key in keys
    next = if on?, do: List.delete(keys, key), else: keys ++ [key]
    label = Widget.period_label(key, socket.assigns.saved_periods)

    case Periods.put_quick_choice(Actor.owner_ui(), next) do
      {:ok, _keys} ->
        say =
          if on?,
            do: gettext("“%{period}” is no longer in the quick choice.", period: label),
            else: gettext("“%{period}” is in the quick choice.", period: label)

        {:noreply, socket |> assign(:quick, Periods.quick_choice()) |> assign(:period_say, say)}

      {:error, {:too_many, _message}} ->
        {:noreply,
         assign(
           socket,
           :period_say,
           gettext("The quick choice holds at most %{max} periods.", max: Periods.max_quick())
         )}

      {:error, _refusal} ->
        {:noreply, assign(socket, :period_say, gettext("Couldn't store the quick choice."))}
    end
  end

  # A pick: the address follows it, and the browser's memory keeps it.
  defp apply_period(socket, period) do
    socket
    |> assign(:period, period)
    |> push_event("period-memory", %{period: %{"period" => period}})
    |> push_patch(to: with_period(socket.assigns.page_address, period))
  end

  # A menu closed by a pick or Escape gives the focus back to the button
  # that opened it: a widget's „Zeitraum festpinnen“ where it is still
  # shown, else the bar's button.
  defp close_period_menu(%{assigns: %{period_menu: true}} = socket) do
    ids =
      case socket.assigns.period_pin do
        %{kind: kind, uid: uid} ->
          ["widget-pin-open-#{kind}#{uid}", "dashboard-period-menu-toggle"]

        nil ->
          ["dashboard-period-menu-toggle"]
      end

    socket
    |> assign(period_menu: false, period_pin: nil)
    |> push_event("dashboard-edit-focus", %{ids: ids})
  end

  defp close_period_menu(socket), do: socket

  defp period_dialog(nil, _quick) do
    %{
      id: nil,
      lock_version: nil,
      name: "",
      from: "",
      to_mode: "today",
      to: "",
      quick: false,
      errors: %{},
      alert: nil
    }
  end

  defp period_dialog(%Periods.SavedPeriod{} = own, quick) do
    %{
      id: own.id,
      lock_version: own.lock_version,
      name: own.name,
      # The S32 closing act's UAT, finding 9: the days as the page writes
      # them (`PortfolixirWeb.DateInput`); the store and the API keep ISO.
      from: DateInput.value(own.from),
      to_mode: if(own.to, do: "date", else: "today"),
      to: DateInput.value(own.to),
      quick: "saved:#{own.id}" in quick.keys,
      errors: %{},
      alert: nil
    }
  end

  defp save_period(%{id: nil}, attrs), do: Periods.create_saved(Actor.owner_ui(), attrs)

  defp save_period(%{id: id, lock_version: version}, attrs),
    do: Periods.replace_saved(Actor.owner_ui(), id, Map.put(attrs, "lock_version", version))

  # „Speichern und anwenden“: the quick choice takes it or lets it go as
  # the box says, the dialog closes and the period is applied. The quick
  # choice is read fresh, without an own period deleted elsewhere since
  # the page read it, so the store refuses no key of it (S32 closing act).
  #
  # A change to a stored period changes the span its key reads, so what
  # the page read under the key is dropped and read again — for the
  # dashboard's period and for every widget pinned to it (S32 closing act).
  defp saved_period(socket, own, quick?, pin) do
    key = "saved:#{own.id}"
    keys = Periods.quick_choice().keys

    say =
      cond do
        quick? and key not in keys ->
          quick_choice_say(Periods.put_quick_choice(Actor.owner_ui(), keys ++ [key]))

        not quick? and key in keys ->
          quick_choice_say(Periods.put_quick_choice(Actor.owner_ui(), List.delete(keys, key)))

        true ->
          nil
      end

    socket =
      socket
      |> assign(
        saved_periods: Periods.list_saved(),
        quick: Periods.quick_choice(),
        period_dialog: nil
      )
      |> assign(:period_say, say || gettext("“%{name}” is stored and applied.", name: own.name))
      |> drop_period_reads(key)

    # Made from a widget's „Zeitraum festpinnen“ (T5): it is that widget's
    # pin; else the dashboard's period.
    socket =
      case pin do
        %{index: index} -> pin(socket, Integer.to_string(index), &Map.put(&1, "period", key))
        nil -> apply_period(socket, key)
      end

    socket |> start_movers() |> start_widget_reads()
  end

  defp quick_choice_say({:ok, _keys}), do: nil

  defp quick_choice_say({:error, {:too_many, _message}}),
    do: gettext("The quick choice holds at most %{max} periods.", max: Periods.max_quick())

  defp quick_choice_say({:error, _refusal}), do: gettext("Couldn't store the quick choice.")

  # What the page read under the period key `key`, and a read of it still
  # running, forgotten: the next `start_widget_reads/1` reads it again.
  defp drop_period_reads(socket, key) do
    other_period = fn {{_scope, period}, _answer} -> period != key end

    socket
    |> update(:performance, &Map.filter(&1, other_period))
    |> update(:performance_bands, &Map.filter(&1, other_period))
    |> update(:crash_chart, &Map.delete(&1, key))
    # --- S32 W2 begin ---
    # --- S32 W2 end ---
    |> update(:superseded, &Map.filter(&1, other_period))
    # Sprint 32 W1: the section widgets' reads under the period.
    |> update(:sections, &Map.reject(&1, fn {read, _answer} -> read_under?(read, key) end))
    |> update(:asked, &Map.reject(&1, fn {_name, read} -> read_under?(read, key) end))
  end

  # --- S32 T4 end ---

  # Whether the key of a read names the period `key`: a section's with its
  # kind and scope, „Performance“'s period beside its switches, a widget's
  # with its scope, or the period alone.
  defp read_under?({_kind, _scope, switched}, key) when is_tuple(switched),
    do: elem(switched, 0) == key

  defp read_under?({_kind, _scope, period}, key), do: period == key
  defp read_under?({_scope, period}, key), do: period == key
  defp read_under?(period, key), do: period == key

  # A key of the period vocabulary that resolves today (Sprint 32 T1): a
  # quarter or a year not yet begun is no period to show.
  defp period?(period),
    do: Widgets.takes_period?("performance", period) and match?({:ok, _}, Periods.resolve(period))

  defp period_pairs(period) do
    if period == Widgets.default_period(), do: [], else: [{"period", period}]
  end

  # While an edit is open on `/`, an address change (a period or a scope
  # pick) keeps the dashboard it edits, read again by its id, though
  # another may have become the menu's first meanwhile; a deleted one
  # ends the edit (Sprint 31 closing act, order lens O3).
  defp board(:index, params, %Edit{dashboard: %{id: id}}) do
    case Dashboards.get_dashboard(id) do
      %Dashboards.Dashboard{} = dashboard -> stored(dashboard)
      nil -> board(:index, params)
    end
  end

  defp board(action, params, _edit), do: board(action, params)

  # An open edit the new address ends: where its dashboard was deleted
  # elsewhere the status line says so; else it says nothing of the last
  # step, which no longer stands.
  defp say_dropped_edit(%{assigns: %{edit: %Edit{dashboard: %{id: id}}}} = socket, board) do
    cond do
      match?(%{dashboard: %{id: ^id}}, board) ->
        socket

      Dashboards.get_dashboard(id) == nil ->
        assign(socket, :edit_say, deleted_elsewhere())

      true ->
        assign(socket, :edit_say, nil)
    end
  end

  defp say_dropped_edit(socket, _board), do: socket

  # The stored dashboards in the menu's order, else the template; an id
  # that names none is not found (as one past the bigint range is, which
  # `PortfolixirWeb.LiveIdRange` turns away before this runs).
  defp board(:show, %{"id" => raw}) do
    with id when is_integer(id) <- LiveParam.id(raw),
         %Dashboards.Dashboard{} = dashboard <- Dashboards.get_dashboard(id) do
      stored(dashboard)
    else
      _none -> :not_found
    end
  end

  defp board(_index, _params) do
    case Dashboards.list_dashboards() do
      [first | _rest] -> stored(first)
      [] -> template(hd(Dashboards.templates()))
    end
  end

  defp stored(dashboard),
    do: %{
      key: {:dashboard, dashboard.id},
      template: nil,
      dashboard: dashboard,
      layout: dashboard.layout,
      path: "/dashboards/#{dashboard.id}"
    }

  defp template(template),
    do: %{
      key: {:template, template.key},
      template: template,
      dashboard: nil,
      layout: template.layout,
      path: "/"
    }

  # The dashboard's own view (Sprint 32 S1): `{:own, id}`, `{:dangling,
  # id}` once its view was deleted, `:none` for a template or a dashboard
  # without one.
  defp own_view(%{dashboard: %Dashboards.Dashboard{} = dashboard}),
    do: Dashboards.own_view(dashboard)

  defp own_view(_board), do: :none

  # The dashboard's scope: its own view where it holds one that exists
  # (read before the address's, ADR-0062's amendment of 2026-11-25, point
  # 4); else `?scope=` for this address (a view's id or `total`), else the
  # default view the Overview always read, Everything when none is set. An
  # id that names no view reads the default; nothing is stored.
  defp scope_id({:own, id}, _params, _views), do: id
  defp scope_id(_own_view, params, views), do: scope_id(params, views)

  defp scope_id(%{"scope" => "total"}, _views), do: nil

  defp scope_id(%{"scope" => raw}, views) do
    with id when is_integer(id) <- LiveParam.id(raw),
         %{} <- Enum.find(views, &(&1.id == id)) do
      id
    else
      _none -> Settings.default_view_id()
    end
  end

  defp scope_id(_params, _views), do: Settings.default_view_id()

  # Whether the address's `?scope=` names a view's id that names no view
  # (S40 G2): the dashboard reads its default instead, and says so. A
  # dashboard's own view is read before the address and says its own.
  defp address_scope_gone?({:own, _id}, _params, _views), do: false

  defp address_scope_gone?(_own_view, %{"scope" => raw}, views) do
    case LiveParam.id(raw) do
      id when is_integer(id) -> not Enum.any?(views, &(&1.id == id))
      _not_an_id -> false
    end
  end

  defp address_scope_gone?(_own_view, _params, _views), do: false

  # S40 G2 (#1602): the views are read again before the scope is resolved,
  # so a view deleted in another session since the mount is no scope: the
  # address's falls to the default, every widget reads again under it, and
  # the bar says so. `handle_params/3` resolves it at each address,
  # `ensure_scope/1` when a read lands.
  defp resolve_scope(socket, board, params) do
    views = Buckets.list_views()
    own_view = own_view(board)
    scope_id = scope_id(own_view, params, views)

    socket =
      assign(socket,
        views: views,
        own_view: own_view,
        scope_gone: address_scope_gone?(own_view, params, views),
        scope_empty: matches_no_account?(scope_id)
      )

    {socket, scope_id}
  end

  # A view whose included buckets were deleted or sit on no account any more:
  # every figure under it is 0, which the bar explains.
  defp matches_no_account?(nil), do: false

  defp matches_no_account?(view_id) do
    case Buckets.load_global_scope(view_id) do
      {:error, :view_not_found} -> false
      scope -> not Buckets.scope_matches_any_account?(scope)
    end
  end

  # S40 closing act (#1602): a view the page reads can be deleted while the
  # page is open and no address changes — while the first reads run, or
  # before a widget control (the allocation's tree, the crash universe)
  # starts one. Each read that lands checks that the dashboard's scope and
  # every item's still exist; one that is gone resolves the scope again
  # from the page's address, as `handle_params/3` does, and shows the
  # dashboard under it from scratch, every widget read again.
  defp ensure_scope(%{assigns: %{board: %{} = board}} = socket) do
    case read_view_ids(socket) do
      [] ->
        socket

      ids ->
        existing = MapSet.new(Buckets.list_views(), & &1.id)

        if Enum.all?(ids, &MapSet.member?(existing, &1)) do
          socket
        else
          {socket, scope_id} = resolve_scope(socket, board, address_params(socket))
          socket |> assign(:load_key, nil) |> show(board, scope_id)
        end
    end
  end

  defp ensure_scope(socket), do: socket

  defp read_view_ids(%{assigns: %{scope_id: scope_id, items: items}}) do
    [scope_id | Enum.map(items, & &1.scope)]
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp address_params(%{assigns: %{page_address: address}}) when is_binary(address),
    do: URI.decode_query(URI.parse(address).query || "")

  defp address_params(_socket), do: %{}

  defp show(socket, board, scope_id) do
    key = {board.key, scope_id, board.dashboard && board.dashboard.lock_version}

    # The same dashboard on another period (D5's switch): the movers and
    # the D4 widgets read what the new period needs and they have not read.
    if socket.assigns.load_key == key do
      socket |> start_movers() |> start_widget_reads()
    else
      socket
      |> assign(
        board: board,
        scope_id: scope_id,
        load_key: key,
        edit: kept_edit(socket.assigns.edit, board),
        cards: %{},
        attention: %{},
        movers: %{},
        error: nil
      )
      |> assign_items()
      |> assign_widget_reads()
      |> assign_stale_ttwror()
      |> start_loading()
      |> start_movers()
      |> start_closed_trades()
      |> start_widget_reads()
    end
  end

  # The items the page draws: the layout being edited while the edit mode
  # is open (Sprint 31 D6), each with its edit key and its kind's grid
  # sizes, else the board's.
  defp assign_items(%{assigns: %{board: board, edit: edit} = assigns} = socket) do
    layout = if edit, do: edit.layout, else: board.layout
    items = layout |> Widget.items(assigns.scope_id, assigns.views) |> previewed(board)

    # Sprint 41 F2: never at the full size while the edit mode is open.
    {items, full_shown} =
      if edit,
        do: {Enum.map(items, &editing(&1, edit, assigns[:edit_note])), nil},
        else: full_view(items, Map.get(assigns, :full))

    assign(socket, items: items, full_shown: full_shown)
  end

  # An item in the edit mode: its key and sizes, whether the last step
  # moved it (marked until the next step), and the note of the last step
  # where it was taken on this widget.
  defp editing(item, edit, note) do
    key = Edit.key_at(edit, item.index)

    Map.merge(item, %{
      editing: true,
      edit_key: key,
      edit_sizes: Edit.grid_sizes(item.kind),
      moved: key in edit.moved,
      edit_note: if(match?(%{at: ^key}, note), do: note)
    })
  end

  # An open edit stays while the page shows its dashboard (another scope,
  # another period); another dashboard ends it unsaved.
  defp kept_edit(%Edit{dashboard: %{id: id}} = edit, %{dashboard: %{id: id}}), do: edit
  defp kept_edit(_edit, _board), do: nil

  # The scopes the items read the value and drift under, the dashboard's
  # first.
  defp scopes(items, kinds, dashboard_scope) do
    items
    |> Enum.filter(&(&1.kind in kinds))
    |> Enum.map(& &1.scope)
    |> Enum.uniq()
    |> Enum.reject(&(&1 == dashboard_scope))
  end

  # The dashboard splits on whether any transaction exists: an empty database is
  # still the onboarding wizard, but once data lands the page becomes the daily
  # attention surface (Steve UAT #337, reshaped by ADR-0022): value + change,
  # drift beyond threshold, data quality — no activity feed (the audit journal
  # keeps the forensic detail). The overview reads are expensive, so they
  # start only once the socket is connected — the first paint ships skeletons.
  defp start_loading(%{assigns: %{transactions_count: 0}} = socket), do: socket

  # A preview reads for its one widget (Sprint 46 V3).
  defp start_loading(%{assigns: %{board: %{key: {:preview, kind}}}} = socket)
       when kind not in @overview_kinds,
       do: socket

  defp start_loading(socket) do
    if connected?(socket) do
      scope_id = socket.assigns.scope_id

      socket
      |> read({:overview, scope_id}, scope_id, fn ->
        # One value card scoped to the dashboard's view — Everything when
        # none is set (ADR-0024: views, not portfolios, are the grouping the
        # dashboard aggregates over). The drift alerts steer against the same
        # view's SOLL plans (ADR-0020: plans are view-bound).
        base_currency = base_currency()

        # ADR-0035: the card's view-wide valuation and the per-portfolio drift
        # loop price the same holdings, so the market data both need is loaded
        # ONCE here and threaded into both. It is read-scoped data — it dies
        # with this task.
        context = PricingContext.for_all_portfolios(base_currency)

        {wealth_card(scope_id, base_currency, context), attention_report(scope_id, context),
         data_quality_report()}
      end)
      |> start_scoped(scopes(socket.assigns.items, @scoped_kinds, scope_id))
    else
      socket
    end
  end

  # An item whose `settings.view_id` names another view reads the value and
  # the drift in it, one read per such view (ADR-0062 §2).
  defp start_scoped(socket, scopes) do
    Enum.reduce(scopes, socket, fn scope_id, socket ->
      read(socket, {:scoped, scope_id}, scope_id, fn ->
        base_currency = base_currency()
        context = PricingContext.for_all_portfolios(base_currency)

        {wealth_card(scope_id, base_currency, context), attention_report(scope_id, context)}
      end)
    end)
  end

  # Every background read of the page (Sprint 31 closing act, security
  # lens SE1): one task per `name` at a time, a later ask waiting as the
  # latest (`CappedAsync.start_latest/4`), so a burst of period switches
  # runs only the first and the last read of each name; and at most
  # `@max_reads` of the page's reads at work, the rest waiting in the
  # order asked. The task answers `{key, answer}`; `asked` keeps the key
  # last asked under each name until its read lands. A read per scope is
  # named by its scope and its slot — `:follows` for an item that follows
  # the dashboard's period, `{:pinned, period}` for a pin — so the newest
  # period wins per scope.
  defp read(socket, name, key, fun) do
    if connected?(socket) do
      socket
      |> update(:asked, &Map.put(&1, name, key))
      |> reading(name)
      |> CappedAsync.start_latest(name, fn -> {key, fun.()} end, max_in_flight: @max_reads)
    else
      socket
    end
  end

  # Whether `key` is loaded in `field` or the read last asked under `name`.
  defp held?(socket, field, name, key),
    do:
      Map.has_key?(Map.fetch!(socket.assigns, field), key) or
        Map.get(socket.assigns.asked, name, :none) == key

  # An item's slot for the reads it names (`read/4`).
  defp read_slot(%{period_state: :pinned, period: period}), do: {:pinned, period}
  defp read_slot(_item), do: :follows

  # --- S30 T3 begin ---
  # Sprint 30 T3 (FR-59, ADR-0061 §9; board 04, A): the card „Tops und
  # Flops“ reads in the background, one read per scope and window the
  # dashboard's movers widgets take. Since Sprint 31 D5 (ADR-0062 §5) the
  # window is the widget's period — the dashboard's, or its pin —
  # translated by the registry's rule (`movers_window/1`); a window the
  # page has read for a scope is not read again, so a period switch shows
  # the busy skeleton only where a window is new.
  #
  # The read the API answers for the widget's scope: its view, Everything
  # when none is set or it vanished meanwhile (as the value card degrades).
  # The view's name travels raw; „Everything“ is localized at render time,
  # where the user's locale is set. One read per scope at a time: a chip
  # pressed while a read runs waits for it, and only the latest window
  # lands (`CappedAsync.start_latest/3`).
  defp start_movers(%{assigns: %{transactions_count: 0}} = socket), do: socket

  defp start_movers(socket) do
    socket = readable_period(socket)

    socket.assigns.items
    |> Enum.filter(&(&1.kind == "movers"))
    |> Enum.map(fn item ->
      item = Widget.with_period(item, socket.assigns.period, false, socket.assigns.saved_periods)
      {{:movers, item.scope, read_slot(item)}, {item.scope, movers_window(item)}}
    end)
    |> Enum.uniq_by(fn {_name, key} -> key end)
    |> Enum.reject(fn {name, key} -> held?(socket, :movers, name, key) end)
    |> Enum.reduce(socket, fn {name, {scope_id, window} = key}, socket ->
      read(socket, name, key, fn ->
        view = scope_id && Buckets.get_view(scope_id)

        case Movers.read(view && view.id, window, limit: MoversCard.limit()) do
          {:ok, result} ->
            %{result: result, view_name: view && view.name}

          {:error, :view_not_found} ->
            {:ok, result} = Movers.read(nil, window, limit: MoversCard.limit())
            %{result: result, view_name: nil}
        end
      end)
    end)
  end

  # The window of the movers read for an item `Widget.with_period/3` gave
  # its period (the pin, else the dashboard's), by the registry's rule.
  # A period that no longer resolves reads the default's window.
  defp movers_window(%{period: period}) do
    today = Portfolixir.Clock.today()

    {:ok, %{"window" => window}} =
      case Widgets.source_params("movers", period, today) do
        {:ok, _params} = resolved -> resolved
        {:error, _unresolved} -> Widgets.source_params("movers", Widgets.default_period(), today)
      end

    window
  end

  # The dashboard's period stops resolving while the page is open where
  # an own period is deleted elsewhere, or a quarter is not begun once the
  # year has turned; it is then read as the default period, as a dangling
  # pin is (`Widget.with_period/4`; S32 closing act).
  defp readable_period(socket) do
    if period?(socket.assigns.period),
      do: socket,
      else: assign(socket, :period, Widgets.default_period())
  end

  # --- S30 T3 end ---

  defp assign_has_sells(%{assigns: %{transactions_count: 0}} = socket),
    do: assign(socket, :has_sells, false)

  defp assign_has_sells(socket), do: assign(socket, :has_sells, Ledger.any_sell?())

  # #984 (pick G1-A): the closed trades are their own read, beside the
  # overview's — the realized report covers every depot whatever the view,
  # so it shares nothing with the view-scoped pricing pass and must not wait
  # for it. Data only: the task has no user locale, the card's words are
  # rendered at render time. #1030: the card computes only what it shows —
  # the report's newest five, its exclusions and its base currency — not
  # the whole report it used to cut down.
  defp start_closed_trades(%{assigns: %{has_sells: true}} = socket) do
    if connected?(socket) and Enum.any?(socket.assigns.items, &(&1.kind == "sale_review")) do
      read(socket, :closed_trades, :once, fn ->
        # #1155 (board 08, N14 = A): a twin's identifier on each trade the
        # card lists, decided over the card's trades.
        @closed_trades_shown
        |> RealizedGains.newest_trades()
        |> Map.update!(
          :trades,
          &SecurityNames.put_catalog_twin_ids(&1, fn t -> t.security_name end)
        )
        # #1320 (Sprint 31 D3): each left-out security with what tells it
        # from a twin of its note, so two of one name read as two.
        |> Map.update!(:excluded_securities, fn by_reason ->
          Map.new(by_reason, fn {reason, named} ->
            {reason, SecurityNames.put_catalog_twin_ids(named, & &1.security_name)}
          end)
        end)
      end)
    else
      socket
    end
  end

  defp start_closed_trades(socket), do: socket

  # --- S31 D4 begin ---
  # Sprint 31 D4 (ADR-0062 §12): the reads of „Wertentwicklung“,
  # „Allokation und Drift“ and „Snapshots“, each its source's, in the
  # background, one per scope and period (a performance read), per scope
  # (the allocation) or once (the snapshots). Each lands in its own map, so a
  # second widget of a kind on the same scope draws the same answer.
  # `start_widget_reads/1` starts only what is neither loaded nor running,
  # so a later period (D5's selector) asks it again and reads the new
  # period's alone. The L size's bands are asked of the memo first, in
  # this process (I34 step 2): a hit is drawn in the same render.
  defp assign_widget_reads(socket),
    do:
      assign(socket,
        performance: %{},
        performance_bands: %{},
        allocation_drift: %{},
        # Sprint 43 A2: the level each „Allokation und Drift“ has open, a
        # path by its id suffix, for the page's life, never stored.
        allocation_drift_open: %{},
        snapshots: nil,
        crash_depth: Map.get(socket.assigns, :crash_depth, "dip"),
        # --- S32 S5 begin ---
        distance_to_high: %{},
        crash_chart: %{},
        # Sprint 46 C2: the fall chosen on each „Dips und Crashes“, its
        # window's key by the item (`Widget.full_key/1`); never stored.
        crash_falls: %{},
        # --- S32 S5 end ---
        # --- S44 W1 begin ---
        # „Dips im Vergleich“: the answers by what was asked (`Dips.ask/3`),
        # and by the item (`Widget.full_key/1`) its securities and its order,
        # and the answer it last drew, which it keeps while the next one
        # reads. The page's state, never stored.
        dips: %{},
        dips_picks: %{},
        dips_shown: %{},
        # --- S44 W1 end ---
        # --- S32 W2 begin ---
        # The allocations by `{scope, tree}` (nil: the default tree), and each
        # „Allokation“ widget's controls by its id suffix, for the page's life.
        allocations: %{},
        allocation_ui: %{},
        # --- S32 W2 end ---
        # --- S32 W3 begin ---
        # The comparisons by the snapshot picked (nil: the newest), the list
        # read once, and the snapshot the list picked, for the page's life.
        snapshot_comparisons: %{},
        snapshot_lists: %{},
        snapshot_selected: nil,
        # --- S32 W3 end ---
        # --- S32 W4 begin ---
        # The lens and the own rules by scope; the first portfolio the
        # crash section reads, once a „Crashes“ widget asks.
        risk_lenses: %{},
        own_rules: %{},
        risk_portfolio: :unread,
        # The S32 closing act: each „Crashes“ widget's list and universe,
        # by its frame's id, for the page's life (its head's switch).
        crash_sections: %{},
        # --- S32 W4 end ---
        # --- S32 W1 begin ---
        sections: %{},
        # `PerformanceSection.superseded/1` by its scope and period.
        superseded: %{},
        # Each „Performance“ section's other switches by its id suffix, and
        # the classifications the last answer named, held while one reads.
        stack_choices: %{},
        stack_trees: [],
        # The „Beitrag je Position“ widgets whose „Alle anzeigen“ is open,
        # by their id suffix.
        contribution_open: MapSet.new(),
        # ADR-0063: what the switch of a tile shows, by the item
        # (`Widget.full_key/1`); the page's state, never stored.
        tile_switches: %{},
        # „Positionen“'s columns, restored by the browser under its stored key,
        # and its picker.
        holdings_columns: nil,
        column_picker_open?: false,
        # The view each widget that keeps one shows, as switched on this
        # page, by the item (`Widget.full_key/1`), stored by „Ansicht
        # merken“ alone (`KeptView`; Sprint 43 V2, Sprint 44 W1), and the
        # item and the view just kept, for that widget's status line.
        view_states: %{},
        view_kept: nil,
        # --- S32 W1 end ---
        # --- S42 T1 begin ---
        # The tax widgets' taxpayer and year, each widget's own switch by
        # its key (`tax_key/1`: its kind and id suffix, since S42 T2 two
        # kinds share the switch), the page's state, never stored; where
        # none is switched, where the page opens (`tax_default`, read once
        # a tax widget asks). The budgets by `%{holder, year}`.
        tax_scopes: %{},
        tax_default: nil,
        tax_budgets: %{},
        # The taxpayers and years each tax widget's switch offered with
        # the answer it drew before a switch, by its key: its options
        # while the switched read runs (lens 1 F3 of the closing act).
        tax_switches: %{},
        # --- S42 T1 end ---
        # --- S42 T2 begin ---
        # The statements by `%{holder, year}`.
        tax_statements: %{},
        # --- S42 T2 end ---
        # --- S42 P1 begin ---
        # The predictions widgets' own filters by the item (its kind and id
        # suffix, `Widget.full_key/1`), the page's state, never stored; the
        # one read of both kinds by `{author, model}`.
        prediction_filters: %{},
        predictions: %{},
        # The filters each widget last drew an answer for, by the item: the
        # answer it keeps drawing while the next one reads, so its chips,
        # and the one just pressed, stay in place.
        prediction_shown: %{},
        # --- S42 P1 end ---
        # --- S45 C begin ---
        # The sections of „Cashflow“ by their kind, each read once; and by the
        # item (`Widget.full_key/1`) the year each has open and the lists that
        # show every row: the page's state, never stored.
        cashflow: %{},
        cashflow_open: %{},
        cashflow_all: MapSet.new(),
        # „Nach dem Verkauf“: what each item compares with, by the item; the
        # answers by that choice; and the choice each last drew one for.
        hindsight: %{},
        hindsight_cards: %{},
        hindsight_shown: %{}
        # --- S45 C end ---
      )

  defp start_widget_reads(%{assigns: %{transactions_count: 0}} = socket), do: socket

  defp start_widget_reads(socket) do
    # Sprint 42 T1: where a tax widget opens, before the first render.
    socket = socket |> readable_period() |> ensure_tax_default()
    %{items: items, period: period} = socket.assigns

    socket
    |> start_bands_from_memo(items, period)
    |> then(fn socket ->
      if connected?(socket), do: start_widget_tasks(socket, items, period), else: socket
    end)
  end

  # The performance reads the items need, `{scope, period}` each: a
  # „Wertentwicklung“ item's own period (its pin, else the dashboard's,
  # Sprint 31 D5), and „Gesamtwert“'s, whose change it draws at every
  # size and whose strip it fills at M (Sprint 31 closing act, F1).
  # `large: true` keeps the XL items alone (their bands).
  defp performance_keys(items, period, opts \\ []) do
    large? = Keyword.get(opts, :large, false)

    for item <- items,
        (item.kind == "performance" and (not large? or item.size == "XL")) or
          (item.kind == "total_value" and not large?) do
      item = Widget.with_period(item, period, false)
      {{item.scope, read_slot(item)}, {item.scope, item.period}}
    end
    |> Enum.uniq_by(fn {_slot, key} -> key end)
  end

  defp start_bands_from_memo(socket, items, period) do
    items
    |> performance_keys(period, large: true)
    |> Enum.reduce(socket, fn {_slot, {scope, item_period} = key}, socket ->
      with false <- Map.has_key?(socket.assigns.performance_bands, key),
           {:ok, bands} <- PerformanceWidget.cached_bands(scope, item_period, base_currency()) do
        update(socket, :performance_bands, &Map.put(&1, key, bands))
      else
        _miss -> socket
      end
    end)
  end

  defp start_widget_tasks(socket, items, period) do
    kinds = Enum.group_by(items, & &1.kind)
    scopes = fn kind -> kinds |> Map.get(kind, []) |> Enum.map(& &1.scope) |> Enum.uniq() end

    per_scope = fn field, keys ->
      for {{scope, slot}, key} <- keys, do: {{field, scope, slot}, key}
    end

    once = fn field, keys -> for key <- keys, do: {{field, key}, key} end

    socket
    |> start_each(
      per_scope.(:performance, performance_keys(items, period)),
      :performance,
      fn {scope, period} -> PerformanceWidget.read(scope, period, base_currency()) end
    )
    |> start_each(
      per_scope.(:performance_bands, performance_keys(items, period, large: true)),
      :performance_bands,
      fn {scope, period} -> PerformanceWidget.read_bands(scope, period, base_currency()) end
    )
    |> start_each(
      once.(:allocation_drift, scopes.("allocation_drift")),
      :allocation_drift,
      &AllocationDriftWidget.read/1
    )
    |> start_snapshots(Map.has_key?(kinds, "snapshots"))
    # --- S32 S5 begin ---
    |> start_each(
      once.(:distance_to_high, scopes.("distance_to_high")),
      :distance_to_high,
      &DistanceToHighWidget.read/1
    )
    |> start_each(
      once.(:crash_chart, item_periods(items, "crash_chart", period)),
      :crash_chart,
      &CrashChartWidget.read/1
    )
    # --- S32 S5 end ---
    |> start_each(
      for(
        %{kind: "dips"} = item <- items,
        do: {{:dips, item.uid}, dips_ask(socket.assigns, item)}
      ),
      :dips,
      &DipsWidget.read/1
    )
    # --- S32 W2 begin ---
    |> start_allocation_sections(items)

    # --- S32 W2 end ---
    # --- S32 W3 begin ---
    |> start_snapshot_sections(items)
    # --- S32 W3 end ---
    # --- S32 W4 begin ---
    |> start_risk_sections(items)

    # --- S32 W4 end ---
    # --- S32 W1 begin ---
    |> start_sections(items, period)

    # --- S32 W1 end ---
    # --- S42 T1 begin ---
    |> start_tax_sections(items)

    # --- S42 T1 end ---
    # --- S42 P1 begin ---
    |> start_prediction_sections(items)

    # --- S42 P1 end ---
    # --- S45 C begin ---
    |> start_cashflow_sections(items)

    # --- S45 C end ---
  end

  # --- S45 C begin ---
  # Sprint 45 C (ADR-0062's second amendment of 2027-01-01): the sections of
  # „Cashflow“. None takes a period or a view, so two widgets of a kind draw
  # one answer.
  @cashflow_kinds ~w(income external_flows costs realized_gains)

  defp start_cashflow_sections(socket, items) do
    subjects =
      for %{kind: kind} <- items,
          kind in @cashflow_kinds,
          uniq: true,
          do: {{:cashflow, kind}, kind}

    # Named by the item, so a burst of presses runs its first and last read.
    hindsight =
      for %{kind: "sale_hindsight"} = item <- items,
          do: {{:sale_hindsight, Widget.full_key(item)}, hindsight_choice(socket.assigns, item)}

    socket
    |> start_each(subjects, :cashflow, &read_cashflow/1)
    |> start_each(hindsight, :hindsight_cards, &SaleHindsightWidget.read/1)
  end

  # What a widget „Nach dem Verkauf“ compares with, as its read takes it.
  defp hindsight_choice(assigns, item),
    do:
      (assigns[:hindsight] || %{})
      |> Map.get(Widget.full_key(item), %{})
      |> SaleHindsightSection.choice()

  # Its answer, else, while that one is read, the one it drew before: the
  # chooser and the button just pressed keep their place.
  defp hindsight_card(assigns, item) do
    case Map.fetch(assigns.hindsight_cards, hindsight_choice(assigns, item)) do
      {:ok, card} ->
        {card, false}

      :error ->
        shown = Map.get(assigns.hindsight_cards, assigns.hindsight_shown[Widget.full_key(item)])
        {shown, is_map(shown)}
    end
  end

  # After a press or a landed read, as `dips_settled/1` does it: every typed
  # rate asks for an answer of its own, so one no widget draws is dropped.
  defp hindsight_settled(socket) do
    choices =
      for %{kind: "sale_hindsight"} = item <- socket.assigns.items,
          into: %{},
          do: {Widget.full_key(item), hindsight_choice(socket.assigns, item)}

    shown =
      for {key, choice} <- choices,
          is_map_key(socket.assigns.hindsight_cards, choice),
          into: socket.assigns.hindsight_shown,
          do: {key, choice}

    socket
    |> assign(:hindsight_shown, shown)
    |> update(:hindsight_cards, &Map.take(&1, Map.values(choices) ++ Map.values(shown)))
  end

  defp read_cashflow("income"), do: IncomeWidget.read()
  defp read_cashflow("external_flows"), do: ExternalFlowsWidget.read()
  defp read_cashflow("costs"), do: CostsWidget.read()
  defp read_cashflow("realized_gains"), do: RealizedGainsWidget.read()

  # The years a cash flow widget's table has: none while its answer is read.
  defp cashflow_years(assigns, item) do
    case Map.get(assigns.cashflow, item.kind) do
      %{rows: rows} -> rows
      _reading -> []
    end
  end

  # --- S45 C end ---

  # --- S42 P1 begin ---
  # Sprint 42 P1 (ADR-0062's amendments of 2026-12-13, point 2, and
  # 2026-12-17, point 4): the sections of the page „Prognosen“. Each
  # widget reads under its own author and model, so two widgets on the
  # same filters draw one answer, of either kind: a call is resolved once
  # for both (`PredictionRead`; issue 1505). A status narrows the list's
  # answer without reading again.
  @prediction_kinds ~w(prediction_calibration prediction_list)

  defp start_prediction_sections(socket, items) do
    subjects =
      for item <- items, item.kind in @prediction_kinds, uniq: true do
        filters = prediction_filters(socket.assigns, item)
        key = {filters.author, filters.model}
        {{:predictions, key}, key}
      end

    start_each(socket, subjects, :predictions, fn {author, model} ->
      PredictionRead.read(%{author: author, model: model})
    end)
  end

  # A predictions widget's filters: as switched on this page, else none.
  defp prediction_filters(assigns, item),
    do:
      Map.get(
        assigns[:prediction_filters] || %{},
        Widget.full_key(item),
        PredictionListWidget.no_filters()
      )

  # --- S42 P1 end ---

  # --- S42 T1 begin ---
  # Sprint 42 T1 (ADR-0062's amendment of 2026-12-13, point 2, A): the
  # sections of the tab „Steuern“. Each reads its widget's taxpayer and
  # year, its own switch, else where the page opens, which is read here,
  # in the page's process, once: the default taxpayer without a statement
  # is a translated word. Each answer lands under its scope, so two
  # widgets on one scope draw the same answer.
  @tax_kinds ~w(tax_budget tax_statements)

  defp start_tax_sections(socket, items) do
    if Enum.any?(items, &(&1.kind in @tax_kinds)) do
      today = Portfolixir.Clock.today()

      budgets =
        for item <- items, item.kind == "tax_budget", uniq: true do
          scope = tax_scope(socket.assigns, item)
          {{:tax_budget, scope}, scope}
        end

      # --- S42 T2 ---
      statements =
        for item <- items, item.kind == "tax_statements", uniq: true do
          scope = tax_scope(socket.assigns, item)
          {{:tax_statements, scope}, scope}
        end

      socket
      |> start_each(budgets, :tax_budgets, &TaxBudgetWidget.read(&1, today))
      |> start_each(statements, :tax_statements, &TaxStatementsWidget.read(&1, today))
    else
      socket
    end
  end

  defp ensure_tax_default(%{assigns: %{tax_default: nil, items: items}} = socket) do
    if Enum.any?(items, &(&1.kind in @tax_kinds)),
      do: assign(socket, :tax_default, TaxScope.default(Portfolixir.Clock.today())),
      else: socket
  end

  defp ensure_tax_default(socket), do: socket

  # A tax widget's taxpayer and year: as switched on this page, else
  # where the page opens.
  defp tax_scope(assigns, item),
    do: Map.get(assigns.tax_scopes, tax_key(item), assigns.tax_default)

  # A tax widget's key in the page's state: its kind and its id suffix, so
  # „Steuerfreier Verkaufsspielraum“ and „Erfasste Abrechnungen“, whose
  # first items share the suffix "", keep their own switches (S42 T2).
  defp tax_key(item), do: item.kind <> item.uid

  # The scope a switch asks for: a taxpayer its switch offers, or a year
  # the page's address would take (`LiveParam.year/1`); nil for anything
  # else.
  defp switched_tax_scope(%{} = scope, %{"holder" => holder}) when is_binary(holder) do
    if holder in TaxScope.holders(scope.holder), do: %{scope | holder: holder}
  end

  defp switched_tax_scope(%{} = scope, %{"year" => year}) do
    case LiveParam.year(year) do
      year when is_integer(year) -> %{scope | year: year}
      nil -> nil
    end
  end

  defp switched_tax_scope(_scope, _params), do: nil

  # The switch's options of the answer a tax widget draws, kept by its key
  # before it switches; while that answer is still read, those kept before.
  defp keep_tax_switch(switches, assigns, item) do
    case tax_card(assigns, item) do
      %{holders: holders, years: years} ->
        Map.put(switches, tax_key(item), %{holders: holders, years: years})

      _reading ->
        switches
    end
  end

  defp tax_card(assigns, %{kind: "tax_budget"} = item),
    do: Map.get(assigns.tax_budgets, tax_scope(assigns, item))

  defp tax_card(assigns, %{kind: "tax_statements"} = item),
    do: Map.get(assigns.tax_statements, tax_scope(assigns, item))

  # --- S42 T1 end ---

  # --- S32 W4 begin ---
  # Sprint 32 W4 (I57; board 02 ②): the section widgets of the page
  # „Risiko“. The four lens widgets share one read per scope, the own
  # rules theirs; the crash section reads in its own component, as on the
  # page, and needs the first portfolio.
  @lens_kinds ~w(key_figures top_holdings concentration asset_class_limits)

  defp start_risk_sections(socket, items) do
    scopes = fn kinds ->
      for item <- items,
          item.kind in kinds,
          uniq: true,
          do: {{:risk_lens, item.scope}, item.scope}
    end

    rules =
      for item <- items,
          item.kind == "own_rules",
          uniq: true,
          do: {{:own_rules, item.scope}, item.scope}

    socket
    |> start_each(scopes.(@lens_kinds), :risk_lenses, &RiskLensWidget.read/1)
    |> start_each(rules, :own_rules, &OwnRulesWidget.read/1)
    |> then(fn socket ->
      if socket.assigns.risk_portfolio == :unread and
           Enum.any?(items, &(&1.kind == "crash_section")),
         do: assign(socket, :risk_portfolio, Portfolios.first_portfolio()),
         else: socket
    end)
  end

  # --- S32 W4 end ---

  # --- S32 W3 begin ---
  # Sprint 32 W3 (I57; board 02 ②): the section widgets of the page
  # „Snapshots“. The comparison reads the snapshot the list picked (nil:
  # the newest), the list once; each lands in its own map.
  defp start_snapshot_sections(socket, items) do
    kinds = MapSet.new(items, & &1.kind)
    selected = socket.assigns.snapshot_selected

    comparisons =
      if MapSet.member?(kinds, "snapshot_comparison"),
        do: [{{:snapshot_comparison, selected}, selected}],
        else: []

    lists =
      if MapSet.member?(kinds, "snapshot_list"), do: [{{:snapshot_list, :once}, :once}], else: []

    socket
    |> start_each(comparisons, :snapshot_comparisons, &SnapshotComparisonWidget.read/1)
    |> start_each(lists, :snapshot_lists, fn :once -> SnapshotListWidget.read() end)
  end

  # --- S32 W3 end ---

  # --- S32 W2 begin ---
  # Sprint 32 W2 (I57; board 02 ②): the section widgets of
  # „Allokation & Ziele“. „Allokation“ reads per scope and the tree its
  # widget picked (nil: the default tree), in a map, so a second widget on the
  # same scope draws the same answer; „Kennzahlen“ is „Bestände“'s.
  defp start_allocation_sections(socket, items) do
    allocations =
      for item <- items, item.kind == "allocation", uniq: true do
        key = {item.scope, allocation_state(socket.assigns, item).classification_id}
        {{:allocation_section, key}, key}
      end

    start_each(socket, allocations, :allocations, fn {scope, tree} ->
      AllocationWidget.read(scope, tree)
    end)
  end

  # An „Allokation“ widget's controls: its own, or the section's first.
  defp allocation_state(assigns, item),
    do: Map.get(assigns.allocation_ui, item.uid, AllocationWidget.initial_state())

  # --- S32 W2 end ---

  # --- S32 W1 begin ---
  # Sprint 32 W1 (I57; board 02 ①): the section widgets of
  # „Bestände“. Each kind's module reads its section's source for the
  # item's scope, and its period where it takes one, in the background; the
  # answers land in `sections` under `{kind, scope, period}` (`nil` for a
  # kind without a period), so a second widget of a kind on the same scope
  # and period draws the same answer.
  @section_kinds %{
    "wealth_key_figures" => KeyFiguresWidget,
    "data_notes" => DataNotesWidget,
    "contribution" => ContributionWidget,
    "positions" => PositionsWidget,
    "cash_accounts" => CashAccountsWidget,
    "monthly_returns" => MonthlyReturnsWidget,
    "trading_activity" => TradingActivityWidget
  }

  # The kinds whose head holds a `Widget.tile_switch/1`: what it offers is
  # their `choices/0`.
  @switched_kinds Map.take(@section_kinds, ~w(monthly_returns trading_activity))

  defp tile_choices(%{kind: kind}) do
    case Map.fetch(@switched_kinds, kind) do
      {:ok, module} -> module.choices()
      :error -> []
    end
  end

  defp tile_choice(assigns, item),
    do: Map.get(assigns.tile_switches, Widget.full_key(item), hd(tile_choices(item)))

  # The item drawn under `key`, its `Widget.full_key/1`, or nil.
  defp drawn_item(socket, key),
    do: Enum.find(socket.assigns.items, &(Widget.full_key(&1) == key))

  # A switch of the item drawn under `key` pressed: the setting `name` of its
  # view turned to `value` on this page, and read.
  defp switch_view(socket, key, name, value) do
    case drawn_item(socket, key) do
      %{} = item ->
        state = socket.assigns |> view_state(item) |> KeptView.switch(name, value)

        socket
        |> update(:view_states, &Map.put(&1, key, state))
        |> assign(:view_kept, nil)
        |> start_widget_reads()

      nil ->
        socket
    end
  end

  defp start_sections(socket, items, period) do
    selectors = socket.assigns[:active_benchmark_selectors] || []

    subjects =
      for item <- items, section?(item), uniq: true do
        item = Widget.with_period(item, period, false)
        key = section_key(item, socket.assigns)
        {{:section, item.kind, item.scope, {read_slot(item), elem(key, 2)}}, key}
      end

    socket
    |> hold_superseded(subjects)
    |> start_each(subjects, :sections, &read_section(&1, selectors))
  end

  # ADR-0032 §6: what „Performance“ shows until its first read over a scope
  # and a period has landed, looked up once, as the read starts.
  defp hold_superseded(socket, subjects) do
    for {_name, {"performance", scope, {period, _mode, _level, _stack}}} <- subjects,
        reduce: socket do
      socket ->
        update(socket, :superseded, fn held ->
          Map.put_new_lazy(held, {scope, period}, fn ->
            PerformanceSection.superseded({scope, period})
          end)
        end)
    end
  end

  # „Performance“ at „Zeile“ is the section; its other sizes are Lane L's.
  defp section?(%{kind: "performance", size: "row"}), do: true
  defp section?(%{kind: kind}), do: Map.has_key?(@section_kinds, kind)

  # A section's read key: its kind, scope and period; „Performance“ at
  # „Zeile“ also its series, its level and what its other switches ask.
  defp section_key(%{kind: "performance"} = item, assigns) do
    state = view_state(assigns, item)
    stack = assigns |> stack_choice(item) |> PerformanceSection.request(state)
    {item.kind, item.scope, {item.period, state.mode, state.level, stack}}
  end

  defp section_key(item, _assigns), do: {item.kind, item.scope, item.period}

  # What the switches of `item` show: as pressed on this page, else where
  # its full size starts (`Widget.full_item/1`, Sprint 41 F3), else the view
  # its item keeps.
  defp view_state(assigns, item) do
    Map.get_lazy(assigns[:view_states] || %{}, Widget.full_key(item), fn ->
      item[:section_start] || KeptView.of(item.kind, item.size, item.settings)
    end)
  end

  # What the other switches of a „Performance“ section show: the filter, the
  # classification, the order and the axis, of this page alone (ADR-0062's
  # second amendment of 2027-01-01, point 6).
  defp stack_choice(assigns, item),
    do: Map.get(assigns[:stack_choices] || %{}, item.uid) || PerformanceSection.first_choice()

  # A press of one of them. A new filter takes the button that had the focus
  # away, so the focus goes to the place in the path, never to <body>.
  defp choose_stack(socket, item, params) do
    before = stack_choice(socket.assigns, item)
    after_ = PerformanceSection.choose(before, params, drawn_section(socket.assigns, item))

    if after_ == before do
      socket
    else
      socket
      |> update(:stack_choices, &Map.put(&1, item.uid, after_))
      |> start_widget_reads()
      |> focus_place(item, before, after_)
    end
  end

  defp focus_place(socket, _item, %{trail: trail}, %{trail: trail}), do: socket

  defp focus_place(socket, item, _before, _after),
    do: push_event(socket, "focus-into-view", %{id: PerformanceSection.place_id(item.uid)})

  # The answer `item` shows, or nil.
  defp drawn_section(assigns, item) do
    item = Widget.with_period(item, assigns.period, false)
    answer = assigns.sections[section_key(item, assigns)]
    if is_map(answer), do: answer
  end

  # --- S43 V2 begin ---
  # Whether „Ansicht merken“ can store what `item` shows (ADR-0062's
  # amendments of 2026-12-31 and 2027-01-01, point 3 of each): on a stored
  # dashboard, for an item whose stored size keeps a view (a „Performance“
  # L's full size is a section whose item takes none), and where the switches
  # differ from the view it keeps.
  defp view_to_keep?(assigns, item) do
    size = stored_size(assigns.board, item.index)

    Widgets.settings(item.kind, size) != %{} and
      view_state(assigns, item) != KeptView.of(item.kind, size, item.settings)
  end

  defp stored_size(%{dashboard: %{layout: layout}}, index) do
    case Enum.at(layout, index) do
      %{"size" => size} -> size
      nil -> nil
    end
  end

  defp stored_size(_template, _index), do: nil

  # Stores the view the widget `key` shows, by the write a pin uses, and
  # draws the widget from its item from then on. The button is gone where
  # its view was stored, and where the stored dashboard is drawn instead
  # (`pinned_board/3`), so the focus goes to the switch beside it, or to the
  # ⋯ the button stood in.
  defp keep_view(socket, key, from) do
    item = drawn_item(socket, key)

    if item && view_to_keep?(socket.assigns, item) do
      view = view_state(socket.assigns, item)
      size = stored_size(socket.assigns.board, item.index)
      version = socket.assigns.board.dashboard.lock_version

      socket =
        store_settings(socket, item.index, &KeptView.keep(&1, item.kind, size, view), :view)

      if socket.assigns.board.dashboard.lock_version == version,
        do: socket,
        else: view_kept(socket, key, view, from)
    else
      socket
    end
  end

  defp view_kept(socket, key, view, from) do
    socket =
      if socket.assigns.pin_error,
        do: socket,
        else:
          socket
          |> update(:view_states, &Map.delete(&1, key))
          |> assign(:view_kept, {key, view})

    beside =
      case drawn_item(socket, key) do
        nil -> []
        _item when from == "menu" -> ["widget-menu-" <> key]
        item -> [DipsWidget.mode_id(item.uid, view_state(socket.assigns, item).mode)]
      end

    push_event(socket, "dashboard-edit-focus", %{ids: beside ++ ["app-topbar-title"]})
  end

  # --- S43 V2 end ---

  defp read_section({"performance", scope, {period, mode, level, stack}}, selectors),
    do: PerformanceSection.read({scope, period, level, mode}, selectors, stack)

  defp read_section({kind, scope, nil}, _selectors),
    do: Map.fetch!(@section_kinds, kind).read(scope)

  defp read_section({kind, scope, period}, _selectors),
    do: Map.fetch!(@section_kinds, kind).read(scope, period)

  # --- S32 W1 end ---

  # --- S32 S5 begin ---
  # The periods the items of `kind` read: each its pin, else the
  # dashboard's (`Widget.with_period/3`).
  defp item_periods(items, kind, period) do
    for item <- items, item.kind == kind, uniq: true do
      Widget.with_period(item, period, false).period
    end
  end

  # --- S32 S5 end ---

  # --- S44 W1 begin ---
  defp dips_item(socket, key) do
    with %{kind: "dips"} = item <- drawn_item(socket, key), do: item, else: (_other -> nil)
  end

  defp dips_pick(assigns, item),
    do: Map.get(assigns.dips_picks, Widget.full_key(item), DipsWidget.pick())

  defp dips_ask(assigns, item),
    do: DipsWidget.ask(item, view_state(assigns, item), dips_pick(assigns, item))

  defp dips_picked(socket, item, "universe", universe) do
    pick = %{dips_pick(socket.assigns, item) | universe: universe}

    socket
    |> update(:dips_picks, &Map.put(&1, Widget.full_key(item), pick))
    |> start_widget_reads()
  end

  defp dips_picked(socket, item, field, value),
    do: switch_view(socket, Widget.full_key(item), field, value)

  # The answer `item` draws and whether it is the one before its last press,
  # which stays while the next is read: the table and the pressed head keep
  # their place and the focus.
  defp dips_card(assigns, item) do
    case Map.fetch(assigns.dips, dips_ask(assigns, item)) do
      {:ok, card} ->
        {card, false}

      :error ->
        before = Map.get(assigns.dips, Map.get(assigns.dips_shown, Widget.full_key(item)))
        {before, before != nil}
    end
  end

  # After a press or a landed read: each item's last drawn answer is the one
  # it asks for, once that is here; an answer no item draws or asks for is
  # dropped, because every fall's head asks for one of its own.
  defp dips_settled(socket) do
    items = Enum.filter(socket.assigns.items, &(&1.kind == "dips"))
    asks = Map.new(items, &{Widget.full_key(&1), dips_ask(socket.assigns, &1)})

    shown =
      for {key, ask} <- asks,
          is_map_key(socket.assigns.dips, ask),
          into: socket.assigns.dips_shown do
        {key, ask}
      end

    socket
    |> assign(:dips_shown, shown)
    |> update(:dips, &Map.take(&1, Map.values(asks) ++ Map.values(shown)))
  end

  # --- S44 W1 end ---

  # One read per `{name, key}` whose key `field` neither holds nor has
  # last asked under its name (`read/4`).
  defp start_each(socket, subjects, field, fetch) do
    Enum.reduce(subjects, socket, fn {name, key}, socket ->
      if held?(socket, field, name, key),
        do: socket,
        else: read(socket, name, key, fn -> fetch.(key) end)
    end)
  end

  defp start_snapshots(%{assigns: %{snapshots: nil, reads: reads}} = socket, true) do
    if MapSet.member?(reads, :snapshots),
      do: socket,
      else: read(socket, :snapshots, :once, fn -> SnapshotsWidget.read() end)
  end

  defp start_snapshots(socket, _shown), do: socket

  # --- S31 D4 end ---

  # ADR-0032 §6 on the dashboard tile: while the overview computes, the last
  # known YTD figure renders immediately -- labelled with the data it contains,
  # never bare (owner requirement). Only the TTWROR half is served this way:
  # the valuation is not memoised, and a figure §6 cannot label honestly
  # recomputes instead of being guessed.
  defp assign_stale_ttwror(%{assigns: %{transactions_count: 0}} = socket) do
    assign(socket, :stale_ttwror, nil)
  end

  defp assign_stale_ttwror(socket) do
    first = Portfolios.first_portfolio()
    view_id = socket.assigns.scope_id

    with %{} = portfolio <- first,
         %{daily: [_ | _]} = previous <-
           Performance.previous_view_analysis(view_id,
             base_currency: portfolio.base_currency_code
           ),
         {:ok, %{ttwror: %Decimal{} = ttwror}} <- Performance.summarise(previous, "ytd") do
      assign(socket, :stale_ttwror, %{
        ttwror: ttwror,
        basis: previous.basis,
        as_of: previous.today
      })
    else
      _none -> assign(socket, :stale_ttwror, nil)
    end
  end

  # The card's data: the deduplicated cross-portfolio view valuation in the
  # first portfolio's base currency (the one every dashboard shows),
  # plus the YTD TTWROR as the change signal — computed over the same
  # cross-portfolio view scope as the valuation (#577), so the total and the
  # return always cover the same accounts.
  defp wealth_card(view_id, base_currency, context) do
    view = view_id && Buckets.get_view(view_id)
    # The default view can vanish between the settings read and here (fix
    # round): degrade to the Everything scope instead of crashing the async.
    view_id = view && view.id

    # The daily walk behind the card's YTD signal (#798), which also keeps
    # the memo the stale figure is read from (ADR-0032 §6).
    analysis = view_analysis(view_id, base_currency)
    valuation = everything_or_view_valuation(view_id, base_currency, context)

    %{
      # `name: nil` renders as the localized "Everything" label at render time
      # (fix round): this function runs inside `start_async`'s task process,
      # where the user's Gettext locale is NOT set — a gettext call here
      # always came out English ("EVERYTHING" after the card's CSS uppercase).
      name: view && view.name,
      # #1122: the card's own view id (nil for Everything), so the note can
      # name the session's view where a page would open on another.
      view_id: view_id,
      valuation: valuation,
      # #1320 (Sprint 31 D3): the twins among the positions the total
      # leaves out, so the note names each apart.
      unvalued_twin_ids: ValuationNotes.unvalued_twin_ids(valuation),
      # The YTD signal the card shows while no period read has landed;
      # the strip's return is the item's period's performance read (F1).
      ttwror: ttwror_of(summarise(analysis, "ytd"))
    }
  end

  # The card's base currency: the first portfolio's, the one every
  # dashboard shows. Read before the async block's pricing pass so both
  # cover the same currency.
  defp base_currency do
    first = Portfolios.first_portfolio()
    (first && first.base_currency_code) || "EUR"
  end

  defp everything_or_view_valuation(view_id, base_currency, context) do
    opts = [base_currency: base_currency, pricing_context: context]

    case Valuation.for_view(view_id, opts) do
      {:error, :view_not_found} -> Valuation.for_view(nil, opts)
      valuation -> valuation
    end
  end

  # Every background read the page starts is in `@reads` until it lands, and
  # the grid is busy while any is (the polish list #1358, Sprint 31 D3): the
  # browser walks leave a page only once nothing on it is busy
  # (test/browser/settle.js), and a read whose widget draws no skeleton —
  # data quality, absent until its finding lands — would otherwise run past
  # the walk's wait and log from a page already gone.
  #
  # A read a later ask superseded (`read/4`) still lands its answer under
  # its own key, which is a true answer for that key, and stays busy: the
  # latest ask runs now. A superseded read that failed lands nothing.
  @impl true
  def handle_async(name, result, socket) do
    {state, socket} = CappedAsync.landed(socket, name)

    socket =
      case {state, result} do
        {_state, {:ok, {key, answer}}} ->
          land(name, key, {:ok, answer}, socket)

        {:current, {:exit, reason}} ->
          land(name, socket.assigns.asked[name], {:exit, reason}, socket)

        {:superseded, {:exit, _reason}} ->
          socket
      end

    case state do
      :superseded ->
        {:noreply, ensure_scope(socket)}

      :current ->
        {:noreply,
         socket
         |> update(:reads, &MapSet.delete(&1, name))
         |> update(:asked, &Map.delete(&1, name))
         |> ensure_scope()
         |> arrived()}
    end
  end

  defp land(
         {:overview, _name},
         scope_id,
         {:ok, {wealth_card, attention, data_quality}},
         socket
       ) do
    socket
    |> update(:cards, &Map.put(&1, scope_id, wealth_card))
    |> update(:attention, &Map.put(&1, scope_id, attention))
    |> assign(data_quality: data_quality)
  end

  defp land({:scoped, _name}, scope_id, {:ok, {wealth_card, attention}}, socket) do
    socket
    |> update(:cards, &Map.put(&1, scope_id, wealth_card))
    |> update(:attention, &Map.put(&1, scope_id, attention))
  end

  defp land({read, _name}, _scope_id, {:exit, _reason}, socket) when read in [:overview, :scoped],
    do: assign(socket, :error, gettext("Couldn't load the dashboard figures."))

  # --- S30 T3 begin ---
  defp land({:movers, _scope, _slot}, key, result, socket) do
    card =
      case result do
        {:ok, card} -> card
        {:exit, _reason} -> :error
      end

    update(socket, :movers, &Map.put(&1, key, card))
  end

  # --- S30 T3 end ---

  # --- S31 D4 begin ---
  defp land(name, key, result, socket)
       when elem(name, 0) in [
              :performance,
              :performance_bands,
              :allocation_drift,
              :distance_to_high,
              :crash_chart
            ] do
    answer =
      case result do
        {:ok, {:ok, bands}} -> bands
        {:ok, answer} -> answer
        {:exit, _reason} -> :error
      end

    update(socket, elem(name, 0), &Map.put(&1, key, answer))
  end

  defp land({:dips, _uid}, key, result, socket) do
    answer = with {:exit, _reason} <- result, do: {:ok, :error}
    socket |> update(:dips, &Map.put(&1, key, elem(answer, 1))) |> dips_settled()
  end

  defp land(:snapshots, _key, {:ok, card}, socket), do: assign(socket, :snapshots, card)
  defp land(:snapshots, _key, {:exit, _reason}, socket), do: assign(socket, :snapshots, :error)

  # --- S31 D4 end ---

  defp land(:closed_trades, _key, {:ok, card}, socket), do: assign(socket, :closed_trades, card)

  defp land(:closed_trades, _key, {:exit, _reason}, socket),
    do: assign(socket, :closed_trades, :error)

  # --- S32 W2 begin ---

  defp land({:allocation_section, _key}, key, result, socket),
    do: update(socket, :allocations, &Map.put(&1, key, section_answer(result)))

  # --- S32 W2 end ---

  # --- S32 W3 begin ---
  defp land({:snapshot_comparison, _selected}, key, result, socket),
    do: update(socket, :snapshot_comparisons, &Map.put(&1, key, section_answer(result)))

  defp land({:snapshot_list, _once}, key, result, socket),
    do: update(socket, :snapshot_lists, &Map.put(&1, key, section_answer(result)))

  # --- S32 W3 end ---

  # --- S32 W4 begin ---
  defp land({:risk_lens, _scope}, key, result, socket),
    do: update(socket, :risk_lenses, &Map.put(&1, key, section_answer(result)))

  defp land({:own_rules, _scope}, key, result, socket),
    do: update(socket, :own_rules, &Map.put(&1, key, section_answer(result)))

  # --- S42 T1 ---
  defp land({:tax_budget, _scope}, key, result, socket),
    do: update(socket, :tax_budgets, &Map.put(&1, key, section_answer(result)))

  # --- S42 T2 ---
  defp land({:tax_statements, _scope}, key, result, socket),
    do: update(socket, :tax_statements, &Map.put(&1, key, section_answer(result)))

  # --- S32 W4 end ---

  # --- S42 P1 begin ---
  defp land({:predictions, _key}, key, result, socket),
    do: update(socket, :predictions, &Map.put(&1, key, section_answer(result)))

  # The next calls of a list (`prediction_more`): they join the answer they
  # were asked for, and the focus goes to the first of them. Without them the
  # list and its button stay as they are.
  defp land({:more_predictions, uid}, key, {:ok, {first, entries}}, socket) do
    case socket.assigns.predictions do
      %{^key => %{state: :ok} = answer} ->
        socket
        |> update(:predictions, &Map.put(&1, key, PredictionRead.add(answer, entries)))
        |> LoadMore.focus(PredictionListWidget.link(uid, first))

      _gone ->
        socket
    end
  end

  defp land({:more_predictions, _uid}, _key, {:exit, _reason}, socket), do: socket

  # --- S42 P1 end ---

  # --- S45 C begin ---
  defp land({:cashflow, _kind}, key, result, socket),
    do: update(socket, :cashflow, &Map.put(&1, key, section_answer(result)))

  defp land({:sale_hindsight, _item}, choice, result, socket) do
    socket
    |> update(:hindsight_cards, &Map.put(&1, choice, section_answer(result)))
    |> hindsight_settled()
  end

  # --- S45 C end ---

  # --- S32 W1 begin ---
  # FR-56: a filter whose category was deleted in another tab is dropped in
  # every section that asked for it, which reads again without it.
  defp land({:section, _kind, _scope, _slot}, key, {:ok, {:gone, left}}, socket) do
    dropped =
      for %{kind: "performance", size: "row"} = item <- socket.assigns.items,
          item = Widget.with_period(item, socket.assigns.period, false),
          section_key(item, socket.assigns) == key,
          into: %{} do
        {item.uid, socket.assigns |> stack_choice(item) |> PerformanceSection.without_gone(left)}
      end

    socket |> update(:stack_choices, &Map.merge(&1, dropped)) |> start_widget_reads()
  end

  defp land({:section, _kind, _scope, _slot}, key, result, socket) do
    answer = section_answer(result)

    socket
    |> update(:sections, &Map.put(&1, key, answer))
    |> update(:superseded, &drop_superseded(&1, key, answer))
    |> update(:stack_trees, &if(is_map(answer), do: answer[:trees] || &1, else: &1))
  end

  # Once a fresh series over the scope and the period has been shown, no
  # switch of the section may bring the superseded one back.
  defp drop_superseded(held, {"performance", scope, {period, _mode, _level, _stack}}, %{}),
    do: Map.put(held, {scope, period}, nil)

  defp drop_superseded(held, _key, _answer), do: held

  # --- S32 W1 end ---

  # --- S32 W2 begin ---
  # A section widget's answer as it lands: the read's, or :error.
  defp section_answer({:ok, answer}), do: answer
  defp section_answer({:exit, _reason}), do: :error

  # --- S32 W2 end ---

  defp reading(socket, name), do: update(socket, :reads, &MapSet.put(&1, name))

  # „Anpassen“ (ADR-0062 §3): the template copied into a stored dashboard
  # under the UI's actor — the first write — and the copy opened. Only a
  # template answers it; a stored dashboard has nothing to copy here.
  @impl true
  def handle_event("customize", _params, %{assigns: %{board: %{template: %{} = t}}} = socket) do
    case Dashboards.copy_template(Actor.owner_ui(), t.key, %{}) do
      {:ok, dashboard} ->
        {:noreply, push_navigate(socket, to: "/dashboards/#{dashboard.id}")}

      {:error, :too_many_dashboards} ->
        {:noreply,
         assign(
           socket,
           :customize_error,
           gettext("Fifty dashboards are stored, the most an instance keeps.")
         )}

      {:error, _refusal} ->
        {:noreply, assign(socket, :customize_error, gettext("Couldn't copy the template."))}
    end
  end

  # A pick in the top bar (ADR-0062 §5): the address follows it, so every
  # link built from the address keeps it, and the browser's memory keeps
  # it for a dashboard opened without one.
  def handle_event("set_period", %{"period" => period}, socket) when is_binary(period) do
    if period?(period) do
      {:noreply,
       socket
       |> close_period_menu()
       |> apply_period(period)}
    else
      {:noreply, socket}
    end
  end

  # --- S32 T4 begin ---
  # The period menu (board 04 ①, ②; Sprint 32 T4): the button opens and
  # closes it, a click elsewhere and Escape close it (Escape puts the focus
  # back on the button); a star adds a period to the quick choice or takes
  # it out, stored on the server under the UI's actor; the dialog makes,
  # changes and deletes an own period, each said in the bar's status line.
  def handle_event("period_menu", params, socket) do
    open = Map.get(params, "open") == "true"
    {:noreply, assign(socket, period_menu: open, period_pin: nil)}
  end

  # Sprint 32 T5 (board 04 ③): a widget's ⋯ „Zeitraum festpinnen“ opens
  # the same menu for that widget; only a stored dashboard's item pins.
  def handle_event(
        "pin_menu",
        %{"index" => raw},
        %{assigns: %{board: %{dashboard: %Dashboards.Dashboard{} = dashboard}}} = socket
      ) do
    index = layout_index(raw, dashboard.layout)

    case index && Enum.find(socket.assigns.items, &(&1.index == index)) do
      %{kind: kind} = item ->
        item = Widget.with_period(item, socket.assigns.period, true, socket.assigns.saved_periods)

        pin = %{
          index: index,
          kind: kind,
          uid: item.uid,
          title: Widgets.title(kind),
          period: if(item.period_state == :pinned, do: item.period)
        }

        {:noreply,
         socket
         |> assign(period_menu: true, period_pin: pin)
         |> push_event("dashboard-edit-focus", %{ids: ["dashboard-period-menu"]})}

      _none ->
        {:noreply, socket}
    end
  end

  def handle_event("pin_menu", _params, socket), do: {:noreply, socket}

  def handle_event(
        "period_menu_key",
        %{"key" => "Escape"},
        %{assigns: %{period_menu: true}} = socket
      ),
      do: {:noreply, close_period_menu(socket)}

  def handle_event("period_menu_key", _params, socket), do: {:noreply, socket}

  # Sprint 41 F2: Esc at the full size returns as „Verkleinern“ does,
  # unless it closes the period menu, its dialog or a delete's preview
  # first (each answers its own Esc).
  def handle_event(
        "full_escape",
        %{"key" => "Escape"},
        %{assigns: %{full_shown: key} = a} = socket
      )
      when is_binary(key) do
    if a.period_menu or a.period_dialog != nil or a.delete_preview != nil,
      do: {:noreply, socket},
      else: {:noreply, push_patch(socket, to: with_full(a.page_address, nil))}
  end

  def handle_event("full_escape", _params, socket), do: {:noreply, socket}

  def handle_event("quick_toggle", %{"period" => key}, socket) when is_binary(key) do
    if Periods.key?(key), do: quick_toggle(socket, key), else: {:noreply, socket}
  end

  def handle_event("period_dialog", %{"id" => raw}, socket) do
    id = LiveParam.integer(raw, 1..9_223_372_036_854_775_807)

    dialog =
      case id && Enum.find(socket.assigns.saved_periods, &(&1.id == id)) do
        %Periods.SavedPeriod{} = own -> period_dialog(own, socket.assigns.quick)
        _new -> period_dialog(nil, socket.assigns.quick)
      end

    dialog = Map.put(dialog, :pin, socket.assigns.period_pin)

    {:noreply,
     socket
     |> assign(period_menu: false, period_pin: nil)
     |> assign(:period_dialog, dialog)}
  end

  def handle_event("period_dialog_close", _params, socket) do
    {:noreply,
     socket
     |> assign(:period_dialog, nil)
     |> push_event("dashboard-edit-focus", %{ids: ["dashboard-period-menu-toggle"]})}
  end

  def handle_event(
        "period_save",
        %{"period" => params},
        %{assigns: %{period_dialog: %{} = dialog}} = socket
      )
      when is_map(params) do
    to_mode = if params["to_mode"] == "date", do: "date", else: "today"

    attrs = %{
      "name" => LiveParam.string(params["name"]) || "",
      "from" => DateInput.to_iso(LiveParam.string(params["from"])) || "",
      "to" =>
        if(to_mode == "date",
          do: DateInput.to_iso(LiveParam.string(params["to"])) || "",
          else: nil
        )
    }

    form = %{
      dialog
      | name: attrs["name"],
        from: attrs["from"],
        to_mode: to_mode,
        to: LiveParam.string(params["to"]) || "",
        quick: params["quick"] == "true"
    }

    case save_period(dialog, attrs) do
      {:ok, own} ->
        {:noreply, saved_period(socket, own, form.quick, Map.get(dialog, :pin))}

      {:error, :stale, stored} ->
        alert = gettext("This period was changed elsewhere; the dialog shows it as stored.")

        {:noreply,
         socket
         |> assign(:saved_periods, Periods.list_saved())
         |> assign(:period_dialog, %{period_dialog(stored, socket.assigns.quick) | alert: alert})}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply,
         assign(socket, :period_dialog, %{form | errors: PeriodMenu.errors(changeset), alert: nil})}

      {:error, :too_many_periods} ->
        alert = gettext("Fifty own periods are stored, the most an instance keeps.")
        {:noreply, assign(socket, :period_dialog, %{form | alert: alert})}

      {:error, _refusal} ->
        {:noreply,
         assign(socket, :period_dialog, %{form | alert: gettext("Couldn't store the period.")})}
    end
  end

  def handle_event("period_delete", %{"id" => raw}, socket) do
    with id when is_integer(id) <- LiveParam.integer(raw, 1..9_223_372_036_854_775_807),
         {:ok, own} <- Periods.delete_saved(Actor.owner_ui(), id) do
      key = "saved:#{own.id}"

      socket =
        socket
        |> assign(
          saved_periods: Periods.list_saved(),
          quick: Periods.quick_choice(),
          period_dialog: nil
        )
        |> assign(:period_say, gettext("“%{name}” was deleted.", name: own.name))
        |> push_event("dashboard-edit-focus", %{ids: ["dashboard-period-menu-toggle"]})

      socket =
        if socket.assigns.period == key,
          do: apply_period(socket, Widgets.default_period()),
          else: socket

      # A widget pinned to it now follows the dashboard's period, which
      # it may not have read (S32 closing act).
      {:noreply, socket |> start_movers() |> start_widget_reads()}
    else
      _gone ->
        {:noreply,
         socket
         |> assign(saved_periods: Periods.list_saved(), period_dialog: nil)
         |> assign(:period_say, gettext("This period no longer exists."))}
    end
  end

  # --- S32 T4 end ---

  # The browser's memory (the PeriodMemory hook) asks for the period it
  # kept, on an address that named none; the page patches to it in place.
  # An address that named a period wins, and a kept value that is no
  # period changes nothing.
  def handle_event(
        "restore_period",
        %{"period" => period},
        %{assigns: %{period_addressed: false}} = socket
      )
      when is_binary(period) do
    if period?(period) and period != socket.assigns.period,
      do:
        {:noreply,
         push_patch(socket, to: with_period(socket.assigns.page_address, period), replace: true)},
      else: {:noreply, socket}
  end

  # A pin from a widget's ⋯ menu (ADR-0062 §5): stored in the item's
  # `settings.period` through the journaled replace with the lock_version
  # the page read; `unpin_period` drops it. Only a stored dashboard takes
  # one, only for an item of its layout, and only a period its kind
  # answers (the layout's validation refuses any other).
  def handle_event("pin_period", %{"index" => index, "period" => period}, socket)
      when is_binary(period) do
    {:noreply,
     socket
     |> close_period_menu()
     |> pin(index, &Map.put(&1, "period", period))}
  end

  def handle_event("unpin_period", %{"index" => index}, socket) do
    {:noreply, pin(socket, index, &Map.delete(&1, "period"))}
  end

  # Sprint 44 C1: „Ab 5 % · Ab 10 %“ on „Dips und Crashes“ draws fewer of
  # the windows read, so nothing is read again.
  def handle_event("crash_depth", %{"depth" => depth}, socket),
    do: {:noreply, assign(socket, :crash_depth, CrashChartWidget.depth(depth))}

  # Sprint 46 C2: a fall pressed in the list is marked on its tile's chart. A
  # window the tile does not hold, or an item that is no such tile, changes
  # nothing.
  def handle_event("crash_fall", %{"item" => key, "fall" => fall}, socket) do
    with %{kind: "crash_chart"} = item <- drawn_item(socket, key),
         %{period: period} = Widget.with_period(item, socket.assigns.period, false),
         true <- CrashChartWidget.fall?(socket.assigns.crash_chart[period], fall) do
      {:noreply, update(socket, :crash_falls, &Map.put(&1, key, fall))}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S44 W1 begin ---
  # A switch of „Dips im Vergleich“, for the item it stands on: its view
  # (`mode`, `depth`) or its securities, for the page's life. One that stands
  # in the ⋯ menu closes it with the page's answer, so the focus goes back to
  # the menu's button. A value the widget does not offer changes nothing.
  def handle_event(
        "dips_pick",
        %{"item" => key, "field" => field, "to" => value} = params,
        socket
      ) do
    item = dips_item(socket, key)

    if item && DipsWidget.choice?(field, value) do
      socket = socket |> dips_picked(item, field, value) |> dips_settled()

      if params["from"] == "menu",
        do:
          {:noreply, push_event(socket, "dashboard-edit-focus", %{ids: ["widget-menu-" <> key]})},
        else: {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  # A head of its table: the rows in that column's order, read again.
  def handle_event("dips_sort", %{"item" => key, "by" => by}, socket) do
    with %{} = item <- dips_item(socket, key),
         {%{state: :ok} = card, _busy} <- dips_card(socket.assigns, item),
         sort when sort != nil <- DipsTable.pressed(by, card) do
      pick = Map.merge(dips_pick(socket.assigns, item), %{sort: sort, said: true})

      {:noreply,
       socket
       |> update(:dips_picks, &Map.put(&1, key, pick))
       |> start_widget_reads()
       |> dips_settled()}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S44 W1 end ---

  # „Liste“ and „Wertpapiere“ of a „Crashes“ widget stand in its ⋯ menu,
  # which the page draws, so the page keeps the choice per widget and hands it
  # to the embedded section; nothing is stored and the address does not
  # change. The page's answer closes the menu, so the focus goes back to its
  # button. A choice the section does not know is dropped.
  def handle_event(
        "crash_section_pick",
        %{"widget" => id, "item" => item, "key" => key, "choice" => choice},
        socket
      )
      when is_binary(id) and is_binary(item) and is_binary(choice) do
    if CrashWindowsWidget.choice?(key, choice) do
      {:noreply,
       socket
       |> update(
         :crash_sections,
         &Map.update(&1, id, %{key => choice}, fn picked -> Map.put(picked, key, choice) end)
       )
       |> push_event("dashboard-edit-focus", %{ids: ["widget-menu-" <> item]})}
    else
      {:noreply, socket}
    end
  end

  # --- S31 D6 begin ---
  # The edit mode (ADR-0062 §7; board 03; Sprint 31 D6). „Bearbeiten“ on a
  # stored dashboard opens it; a template has none („Anpassen“ copies it
  # first). Each step is `PortfolixirWeb.Dashboard.Edit`'s, validated on
  # the server and said in the polite live region `#dashboard-edit-status`;
  # a refused step is said, not applied. Nothing is written until
  # „Fertig“, which replaces the dashboard once with the lock_version the
  # edit read: one journal entry per save.
  def handle_event(
        "edit_start",
        _params,
        %{assigns: %{board: %{dashboard: %Dashboards.Dashboard{} = dashboard}, edit: nil}} =
          socket
      ) do
    {:noreply, socket |> leave_full_address() |> start_edit(dashboard, false)}
  end

  # „Widget hinzufügen“ (Sprint 46 V4; `PortfolixirWeb.Dashboard.AddDialog`):
  # the dialog in which a widget is seen before it is added. What is chosen in
  # it is the dialog's; an add is a step of the edit, said in the dialog.
  def handle_event("add_open", _params, %{assigns: %{edit: %Edit{}}} = socket),
    do: {:noreply, assign(socket, :adding, %{dialog: AddDialog.open(), last: nil})}

  # Closed, the focus goes to the widget added last, whose note then stands in
  # view; with none added the dialog gives it back to its opener.
  def handle_event("add_close", _params, %{assigns: %{adding: %{last: last}}} = socket) do
    socket = assign(socket, :adding, nil)

    {:noreply,
     if(last,
       do: push_event(socket, "dashboard-edit-focus", %{ids: focus_ids(:handle, last)}),
       else: socket
     )}
  end

  def handle_event(event, params, %{assigns: %{adding: %{} = adding}} = socket)
      when event in ~w(add_look add_size add_group add_back) do
    dialog = AddDialog.press(adding.dialog, event, params)
    {:noreply, assign(socket, :adding, %{adding | dialog: dialog})}
  end

  def handle_event(
        "add_widget",
        _params,
        %{assigns: %{edit: %Edit{} = edit, adding: %{dialog: dialog}}} = socket
      ) do
    {:noreply, added(socket, Edit.add(edit, dialog.kind, dialog.size))}
  end

  # The keyboard path: the keys the handle sends (`phx-keydown`).
  def handle_event(
        "edit_key",
        %{"item" => raw, "key" => key},
        %{assigns: %{edit: %Edit{}}} = socket
      )
      when is_binary(key) do
    focus = if key in ["Delete", "Backspace"], do: :remove, else: :handle

    edit_step(socket, raw, focus, fn edit, item ->
      case key do
        "ArrowLeft" -> Edit.move(edit, item, :left)
        "ArrowRight" -> Edit.move(edit, item, :right)
        "ArrowUp" -> Edit.move(edit, item, :up)
        "ArrowDown" -> Edit.move(edit, item, :down)
        delete when delete in ["Delete", "Backspace"] -> Edit.remove(edit, item)
        _other -> :error
      end
    end)
  end

  # The pointer path: the DashboardEdit hook's drop on the wide grid.
  def handle_event(
        "edit_place",
        %{"item" => raw, "col" => col, "row" => row},
        %{assigns: %{edit: %Edit{}}} = socket
      ) do
    places = 1..Layout.max_row()

    edit_step(socket, raw, :handle, fn edit, item ->
      Edit.place(edit, item, LiveParam.integer(col, places), LiveParam.integer(row, places))
    end)
  end

  # A size; `order: "reading"` where the dashboard draws no 12-column grid
  # (the DashboardEdit hook adds it at the click), so the size keeps the
  # reading order there (the S39 closing act).
  def handle_event(
        "edit_resize",
        %{"item" => raw, "size" => size} = params,
        %{assigns: %{edit: %Edit{}}} = socket
      ) do
    order = if params["order"] == "reading", do: :reading, else: :grid
    edit_step(socket, raw, {:resize, size}, &Edit.resize(&1, &2, size, order))
  end

  def handle_event("edit_remove", %{"item" => raw}, %{assigns: %{edit: %Edit{}}} = socket),
    do: edit_step(socket, raw, :remove, &Edit.remove/2)

  def handle_event(
        "edit_reorder",
        %{"item" => raw, "direction" => direction},
        %{assigns: %{edit: %Edit{}}} = socket
      ) do
    edit_step(socket, raw, {:reorder, direction}, fn edit, item ->
      case direction do
        "up" -> Edit.reorder(edit, item, :up)
        "down" -> Edit.reorder(edit, item, :down)
        _other -> :error
      end
    end)
  end

  # „Rückgängig“ at the widget, and Ctrl+Z (the DashboardEdit hook): the
  # last step taken back, that one only (Sprint 32 E2; board 01 ③).
  # While the dialog „Widget hinzufügen“ is open it is said there.
  def handle_event(
        "edit_undo",
        _params,
        %{assigns: %{edit: %Edit{} = edit, adding: %{}}} = socket
      ),
      do: {:noreply, added(socket, Edit.undo(edit))}

  def handle_event("edit_undo", _params, %{assigns: %{edit: %Edit{} = edit}} = socket),
    do: {:noreply, stepped(socket, Edit.undo(edit), :handle)}

  # --- S34 E1 begin ---
  # The bar's „Name“ field (#1567; ADR-0062's amendment of 2026-12-03,
  # point 5): each change keeps the typed name in the edit and clears a
  # refusal said before; Enter in the field saves as „Fertig“ does.
  def handle_event("edit_name", %{"name" => name}, %{assigns: %{edit: %Edit{} = edit}} = socket),
    do: {:noreply, assign(socket, edit: Edit.rename(edit, name), edit_name_error: nil)}

  def handle_event("edit_name_submit", params, %{assigns: %{edit: %Edit{} = edit}} = socket) do
    edit = Edit.rename(edit, params["name"])
    handle_event("edit_done", %{}, assign(socket, :edit, edit))
  end

  # --- S34 E1 end ---

  # The bar's „Platz im Menü“: the place chosen is kept in the edit, as the
  # name is, and stored by „Fertig“; one the menu does not have changes
  # nothing.
  def handle_event("edit_menu_place", params, %{assigns: %{edit: %Edit{} = edit}} = socket) do
    place = LiveParam.integer(params["place"], 1..max(edit.places, 1))
    {:noreply, assign(socket, :edit, Edit.put_place(edit, place))}
  end

  # --- S34 E2 begin ---
  # „Dashboard löschen …“ (#1567; ADR-0062's amendment of 2026-12-03,
  # point 5; board 01 A ②, ③): the app's delete dialog on the dashboard
  # as stored now, which runs the delete's dry run and nothing else; its
  # confirm deletes held to that answer and to the lock_version it read
  # (`DeletePreviewDialog`, kind `:dashboard`). Afterwards the page opens
  # the menu's first dashboard, or `/`.
  def handle_event(
        "ask_delete_dashboard",
        _params,
        %{assigns: %{edit: %Edit{dashboard: %{id: id}}}} = socket
      ) do
    with %Dashboards.Dashboard{} = dashboard <- Dashboards.get_dashboard(id),
         {:ok, dialog} <-
           DeletePreviewDialog.open(
             Actor.owner_ui(),
             :dashboard,
             dashboard,
             DeletePreviewDialog.dashboard_subject(dashboard)
           ) do
      {:noreply, assign(socket, :delete_preview, dialog)}
    else
      _gone -> {:noreply, after_delete(socket, deleted_elsewhere())}
    end
  end

  def handle_event("cancel_delete_preview", _params, socket),
    do: {:noreply, assign(socket, :delete_preview, nil)}

  # The one confirmation: the delete the open dialog shows, and only when
  # the event names that dialog's dashboard.
  def handle_event("confirm_delete_preview", %{"kind" => kind, "id" => id}, socket) do
    dialog = socket.assigns.delete_preview

    if DeletePreviewDialog.confirms?(dialog, kind, id),
      do: {:noreply, confirm_delete(socket, dialog)},
      else: {:noreply, socket}
  end

  def handle_event("recheck_delete_preview", _params, socket) do
    with %{state: :concurrent} = dialog <- socket.assigns.delete_preview,
         {:ok, fresh} <- DeletePreviewDialog.recheck(Actor.owner_ui(), dialog) do
      {:noreply, assign(socket, :delete_preview, fresh)}
    else
      nil -> {:noreply, socket}
      %{} -> {:noreply, socket}
      {:error, _reason} -> {:noreply, after_delete(socket, deleted_elsewhere())}
    end
  end

  # --- S34 E2 end ---

  def handle_event("edit_reset", _params, %{assigns: %{edit: %Edit{} = edit}} = socket) do
    {:noreply,
     socket
     |> assign(
       edit: Edit.reset(edit),
       edit_say: gettext("Unsaved changes discarded."),
       edit_note: nil,
       edit_name_error: nil
     )
     |> assign_items()
     |> start_added_reads()}
  end

  def handle_event("edit_done", _params, %{assigns: %{edit: %Edit{} = edit}} = socket) do
    if Edit.changed?(edit) do
      case save_edit(edit) do
        {:ok, dashboard} ->
          {:noreply, socket |> forget_switches() |> saved(dashboard, gettext("Dashboard saved."))}

        # S34 E1: a name the rules refuse is said at the field, which takes
        # the focus; nothing was stored and the edit stays open.
        {:error, %Ecto.Changeset{} = changeset} ->
          {:noreply, refused_save(socket, changeset)}

        # The stored version and the two ways on stand at the page's top, and
        # „Fertig“ at its foot: the focus leads there.
        {:error, :stale, stored} ->
          {:noreply,
           socket
           |> assign(edit: Edit.stale(edit, stored), edit_say: stale_sentence())
           |> push_event("dashboard-edit-focus", %{ids: ["dashboard-edit-load-stored"]})}

        {:error, :not_found} ->
          {:noreply, push_navigate(socket, to: "/")}

        # The place chosen is gone: a dashboard was deleted elsewhere since
        # the edit read the menu. The select offers what there is now.
        {:error, {:invalid_fields, %{"place" => _message}}} ->
          {:noreply,
           socket
           |> assign(
             edit: Edit.in_menu(edit, Dashboards.menu_place(edit.dashboard.id)),
             edit_say:
               gettext(
                 "The menu has fewer places now, so nothing was saved; check the place, then choose “Done” again."
               )
           )
           |> push_event("dashboard-edit-focus", %{
             ids: ["dashboard-edit-place", "dashboard-edit-done"]
           })}

        {:error, _refusal} ->
          {:noreply, assign(socket, :edit_say, gettext("Couldn't save the dashboard."))}
      end
    else
      case Dashboards.get_dashboard(edit.dashboard.id) do
        %Dashboards.Dashboard{} = dashboard ->
          {:noreply, saved(socket, dashboard, gettext("No changes to save."))}

        nil ->
          {:noreply, push_navigate(socket, to: "/")}
      end
    end
  end

  # After a stale save: „Gespeicherte Fassung laden“ ends the edit and
  # draws the dashboard as stored; „Weiter bearbeiten“ keeps the edit on
  # the stored version, so the next „Fertig“ replaces what was shown.
  def handle_event(
        "edit_load_stored",
        _params,
        %{assigns: %{edit: %Edit{stale: %Dashboards.Dashboard{} = stored}}} = socket
      ) do
    {:noreply,
     socket
     |> assign(edit: nil, edit_say: gettext("The stored version is shown."), edit_note: nil)
     |> show(stored(stored), socket.assigns.scope_id)
     |> push_event("dashboard-edit-focus", %{ids: ["dashboard-edit-start"]})}
  end

  def handle_event("edit_keep", _params, %{assigns: %{edit: %Edit{stale: %{}} = edit}} = socket) do
    {:noreply,
     socket
     |> assign(
       edit: Edit.rebase(edit, Dashboards.menu_place(edit.dashboard.id)),
       edit_say: gettext("Editing continues; “Done” replaces the stored version shown before.")
     )
     |> push_event("dashboard-edit-focus", %{ids: ["dashboard-edit-done"]})}
  end

  # --- S31 D6 end ---

  # --- S32 W2 begin ---
  # „Allokation“'s controls on a dashboard (Sprint 32 W2), each naming its
  # widget by its id suffix (`item`): the state changes by
  # the section's own functions, for the page's life; nothing is stored.
  # A pick of another tree reads its allocation.
  def handle_event("set_allocation_mode", %{"item" => uid, "mode" => mode}, socket) do
    case AllocationWidget.mode(mode) do
      {:ok, mode} -> {:noreply, put_allocation_state(socket, uid, &%{&1 | mode: mode})}
      :error -> {:noreply, socket}
    end
  end

  def handle_event("select_classification", %{"item" => uid, "classification_id" => raw}, socket) do
    case LiveParam.fetch_id(raw) do
      {:ok, id} ->
        socket =
          put_allocation_state(socket, uid, fn state ->
            %{state | classification_id: id, expanded: MapSet.new(), selected_segment: nil}
          end)

        {:noreply, start_widget_reads(socket)}

      :error ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_category_positions", %{"item" => uid, "category-id" => id}, socket) do
    with %{} = item <- allocation_item(socket, uid),
         {:ok, expanded} <-
           AllocationWidget.toggle_category(allocation_state(socket.assigns, item).expanded, id) do
      {:noreply, put_allocation_state(socket, uid, &%{&1 | expanded: expanded})}
    else
      _none -> {:noreply, socket}
    end
  end

  def handle_event("toggle_all_categories", %{"item" => uid}, socket) do
    case allocation_item(socket, uid) do
      %{} = item ->
        state = allocation_state(socket.assigns, item)

        allocation =
          case Map.get(socket.assigns.allocations, {item.scope, state.classification_id}) do
            %{allocation: allocation} -> allocation
            _none -> nil
          end

        expanded = AllocationWidget.toggle_all(allocation, state.expanded)
        {:noreply, put_allocation_state(socket, uid, &%{&1 | expanded: expanded})}

      nil ->
        {:noreply, socket}
    end
  end

  def handle_event("select_segment", %{"item" => uid} = params, socket) do
    {:noreply,
     put_allocation_state(socket, uid, fn state ->
       %{
         state
         | selected_segment: AllocationWidget.select_segment(state.selected_segment, params)
       }
     end)}
  end

  # A tap on the centre or outside the chart, or Escape, brings the total
  # back; another key changes nothing (#1366 line 1).
  def handle_event("clear_segment", %{"key" => key}, socket) when key != "Escape",
    do: {:noreply, socket}

  def handle_event("clear_segment", %{"item" => uid}, socket),
    do: {:noreply, put_allocation_state(socket, uid, &%{&1 | selected_segment: nil})}

  def handle_event("set_drift_threshold", %{"item" => uid, "pp" => pp}, socket) do
    if pp in AllocationWidget.drift_steps() do
      {:noreply,
       put_allocation_state(socket, uid, fn state ->
         %{state | min_drift_pp: if(state.min_drift_pp == pp, do: nil, else: pp)}
       end)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("sort_flat_positions", %{"item" => uid, "key" => key}, socket) do
    with %{} = item <- allocation_item(socket, uid),
         {:ok, sort} <-
           AllocationWidget.sort(allocation_state(socket.assigns, item).flat_sort, key) do
      {:noreply, put_allocation_state(socket, uid, &%{&1 | flat_sort: sort})}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S32 W2 end ---

  # --- S43 A2 begin ---
  # „Allokation und Drift“ opens a category in place and leads back a level
  # (ADR-0062's amendment of 2026-12-31, point 4), for the widget its id
  # suffix names: the page's state, never stored. The focus goes to the way
  # back, and on the way back to the category that was left, where the page
  # stood when it was pressed; one the tile has no room for leaves it to the
  # way back that is there, or to „Vergrößern“. Anything no button offers
  # changes nothing.
  def handle_event("open_drift_category", %{"item" => uid, "category-id" => raw}, socket) do
    with {:ok, allocation} <- drift_allocation(socket, uid),
         {:ok, id} <- LiveParam.fetch_id(raw),
         {:ok, path} <- AllocationDriftWidget.path(allocation, id) do
      {:noreply,
       socket
       |> update(:allocation_drift_open, &Map.put(&1, uid, path))
       |> push_event("dashboard-edit-focus", %{ids: [AllocationDriftWidget.back_id(uid)]})}
    else
      _none -> {:noreply, socket}
    end
  end

  def handle_event("leave_drift_category", %{"item" => uid}, socket) do
    open = Map.get(socket.assigns.allocation_drift_open, uid, [])

    with {:ok, allocation} <- drift_allocation(socket, uid),
         %{category_id: left} <- AllocationDriftWidget.level(allocation, open) do
      up = AllocationDriftWidget.path_up(allocation, open)

      ids = [
        AllocationDriftWidget.opener_id(uid, left),
        AllocationDriftWidget.back_id(uid),
        "widget-full-open-allocation_drift" <> uid
      ]

      {:noreply,
       socket
       |> update(:allocation_drift_open, &Map.put(&1, uid, up))
       |> push_event("dashboard-edit-focus", %{ids: ids, restore: true})}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S43 A2 end ---

  # --- S32 W3 begin ---
  # A name in „Snapshot-Liste“ picks the snapshot the dashboard's
  # „Vergleich gegen einen Snapshot“ compares (Sprint 32 W3), for the
  # page's life; nothing is stored. An id that names none reads the newest.
  def handle_event("select_snapshot", %{"id" => raw}, socket) do
    case LiveParam.id(raw) do
      id when is_integer(id) ->
        {:noreply, socket |> assign(:snapshot_selected, id) |> start_widget_reads()}

      _none ->
        {:noreply, socket}
    end
  end

  # --- S32 W3 end ---

  # The overview handles no other events; one pushed to it changes nothing
  # (E25 S4, F17).
  # --- S32 W1 begin ---
  # „Alle anzeigen“ of a „Beitrag je Position“ widget: the
  # widget named by its id suffix shows every position, or the ten largest
  # again. Nothing is stored.
  def handle_event("toggle_contribution_all", %{"item" => uid}, socket) when is_binary(uid) do
    if Enum.any?(socket.assigns.items, &(&1.kind == "contribution" and &1.uid == uid)) do
      {:noreply,
       update(socket, :contribution_open, fn open ->
         if MapSet.member?(open, uid), do: MapSet.delete(open, uid), else: MapSet.put(open, uid)
       end)}
    else
      {:noreply, socket}
    end
  end

  # A tile's switch between two ways to show its one read, for the item it
  # stands on and the page's life. A value its kind does not offer, or an item
  # that is not drawn, changes nothing.
  def handle_event("tile_switch", %{"item" => key, "to" => value}, socket) do
    item = drawn_item(socket, key)

    if item && value in tile_choices(item),
      do: {:noreply, update(socket, :tile_switches, &Map.put(&1, key, value))},
      else: {:noreply, socket}
  end

  # „Performance“ at „Zeile“: its series, for the widget named by its id
  # suffix; the page's state, read again, not stored by a switch. Its level is
  # a choice of its ⋯ menu (`widget_view`).
  def handle_event("set_chart_mode", %{"mode" => mode, "item" => uid}, socket)
      when is_binary(mode) and is_binary(uid) do
    if mode in PerformanceSection.modes(),
      do: {:noreply, switch_view(socket, "performance" <> uid, "mode", mode)},
      else: {:noreply, socket}
  end

  # Its filter, its classification, its order and its value axis: this page's
  # alone, read again.
  def handle_event("stack_view", %{"item" => uid} = params, socket) when is_binary(uid) do
    case drawn_item(socket, "performance" <> uid) do
      %{size: "row"} = item -> {:noreply, choose_stack(socket, item, params)}
      _none -> {:noreply, socket}
    end
  end

  # A widget's choice of its ⋯ menu (Sprint 46 W2): the setting `field` of the
  # view of the widget drawn under `key`, one the registry lets its kind keep at
  # its size, turned to a value offered there. This page's, until „Ansicht
  # merken“ stores it; the focus goes back to the menu's ⋯.
  def handle_event("widget_view", %{"item" => key, "field" => field, "to" => value}, socket) do
    with %{} = item <- drawn_item(socket, key),
         %{^field => offered} <- Widgets.settings(item.kind, item.size),
         true <- value in offered do
      {:noreply,
       socket
       |> switch_view(key, field, value)
       |> push_event("dashboard-edit-focus", %{ids: ["widget-menu-" <> key]})}
    else
      _none -> {:noreply, socket}
    end
  end

  # „Ansicht merken“ (Sprint 43 V2): the view the widget `key` shows, stored
  # in its item; `from` says whether its ⋯ menu or its head was pressed.
  def handle_event("keep_view", %{"item" => key} = params, socket),
    do: {:noreply, keep_view(socket, key, params["from"])}

  # --- S42 T1 begin ---
  # A tax widget's own switch (ADR-0062's amendment of 2026-12-13, point
  # 2, A): its taxpayer, one its switch offers, or its year, a year by the
  # page's rule; kept by the widget's key (`tax_key/1`) for the page's life,
  # never stored, and read again. Anything else changes nothing.
  def handle_event("tax_scope", %{"item" => key} = params, socket) when is_binary(key) do
    with %{} = item <-
           Enum.find(socket.assigns.items, &(&1.kind in @tax_kinds and tax_key(&1) == key)),
         %{} = scope <- switched_tax_scope(tax_scope(socket.assigns, item), params) do
      {:noreply,
       socket
       |> update(:tax_switches, &keep_tax_switch(&1, socket.assigns, item))
       |> update(:tax_scopes, &Map.put(&1, key, scope))
       |> start_widget_reads()}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S42 T1 end ---

  # „Positionen“'s column picker: the pick, or the browser's
  # restore under its stored key (the ColumnPrefs hook), and the popover.
  def handle_event("set_holdings_columns", %{"columns" => columns}, socket)
      when is_list(columns) do
    chosen = PositionsWidget.choose(columns)

    {:noreply,
     socket
     |> assign(:holdings_columns, chosen)
     |> push_event("column-prefs-changed", %{
       key: PositionsWidget.storage_key(),
       columns: chosen || []
     })}
  end

  def handle_event("toggle_column_picker", _params, socket),
    do: {:noreply, update(socket, :column_picker_open?, &(not &1))}

  def handle_event("close_column_picker", _params, socket),
    do: {:noreply, assign(socket, :column_picker_open?, false)}

  # --- S32 W1 end ---

  # --- S42 P1 begin ---
  # A filter of „Kalibrierung“ or „Alle Prognosen“, for the widget named by
  # its kind and id suffix: the author, the model (a click on the pressed
  # one clears it) or, in the list, the status. The page's state, read
  # again where the author or the model changed, never stored; a widget
  # the page does not hold, a field the kind has not, or a value outside
  # the closed lists changes nothing.
  def handle_event(
        "prediction_filter",
        %{"kind" => kind, "item" => uid, "field" => field, "choice" => value},
        socket
      )
      when kind in @prediction_kinds and is_binary(uid) and is_binary(value) do
    with %{} = item <-
           Enum.find(socket.assigns.items, &(&1.kind == kind and &1.uid == uid)),
         shown = prediction_filters(socket.assigns, item),
         {:ok, filters} <- put_prediction_filter(shown, kind, field, value) do
      # Other calls: the list opens again with its newest ones.
      filters = %{filters | count: LoadMore.step()}

      {:noreply,
       socket
       |> update(:prediction_shown, &keep_shown(&1, socket.assigns, item, shown))
       |> update(:prediction_filters, &Map.put(&1, Widget.full_key(item), filters))
       |> start_widget_reads()}
    else
      _none -> {:noreply, socket}
    end
  end

  # The next calls of the list `uid` names, under the filters it has.
  def handle_event("prediction_more", %{"item" => uid}, socket) when is_binary(uid) do
    with %{} = item <-
           Enum.find(socket.assigns.items, &(&1.kind == "prediction_list" and &1.uid == uid)),
         filters = prediction_filters(socket.assigns, item),
         key = {filters.author, filters.model},
         %{^key => %{state: :ok} = answer} <- socket.assigns.predictions do
      {count, more} = PredictionRead.more(answer, filters.status, filters.count)
      filters = %{filters | count: count}

      {:noreply,
       socket
       |> update(:prediction_filters, &Map.put(&1, Widget.full_key(item), filters))
       |> read({:more_predictions, item.uid}, key, more)}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S42 P1 end ---

  # --- S45 C begin ---
  # A year of a cash flow section opens its months in place; the year its
  # table does not have changes nothing (`YearsTable.toggle/3`).
  def handle_event("years_toggle", %{"item" => key, "year" => year}, socket)
      when is_binary(key) do
    case drawn_item(socket, key) do
      nil ->
        {:noreply, socket}

      item ->
        rows = cashflow_years(socket.assigns, item)
        open = YearsTable.toggle(socket.assigns.cashflow_open[key], year, rows)
        {:noreply, update(socket, :cashflow_open, &Map.put(&1, key, open))}
    end
  end

  # „Alle … anzeigen“ of a cash flow section's list, and ten rows again.
  def handle_event("cashflow_all", %{"item" => key}, socket) when is_binary(key) do
    if drawn_item(socket, key) do
      {:noreply,
       update(socket, :cashflow_all, fn all ->
         if MapSet.member?(all, key), do: MapSet.delete(all, key), else: MapSet.put(all, key)
       end)}
    else
      {:noreply, socket}
    end
  end

  # The comparison of a widget „Nach dem Verkauf“, kept for the page's life and
  # not in the address. What names no comparison changes nothing.
  def handle_event("hindsight_choose", %{"item" => key} = change, socket) when is_binary(key) do
    with %{kind: "sale_hindsight"} <- drawn_item(socket, key),
         kept = Map.get(socket.assigns.hindsight, key, %{}),
         {:ok, choice} <- SaleHindsightSection.choose(kept, change) do
      {:noreply,
       socket
       |> update(:hindsight, &Map.put(&1, key, choice))
       |> hindsight_settled()
       |> start_widget_reads()}
    else
      _none -> {:noreply, socket}
    end
  end

  # --- S45 C end ---

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # --- S42 P1 begin ---
  defp put_prediction_filter(filters, _kind, "author", value),
    do: {:ok, %{filters | author: PredictionCalibrationWidget.author(value)}}

  defp put_prediction_filter(filters, _kind, "model", value) do
    case PredictionCalibrationWidget.model(value) do
      nil when value != "" -> :error
      model when model == filters.model -> {:ok, %{filters | model: nil}}
      model -> {:ok, %{filters | model: model}}
    end
  end

  defp put_prediction_filter(filters, "prediction_list", "status", value) do
    case PredictionListWidget.status(value) do
      nil when value != "" -> :error
      status -> {:ok, %{filters | status: status}}
    end
  end

  defp put_prediction_filter(_filters, _kind, _field, _value), do: :error

  # The filters whose answer the widget draws until its next one lands:
  # those it drew, while their answer is in.
  defp keep_shown(shown, assigns, item, filters) do
    if is_map(Map.get(assigns.predictions, {filters.author, filters.model})),
      do: Map.put(shown, Widget.full_key(item), filters),
      else: shown
  end

  # The widget's answer for its filters, else, while that one reads, the
  # one it drew before (`keep_shown/4`), marked as read for other filters
  # (Sprint 42 closing act, lens 1 F1): the chips stay pressed as the
  # operator pressed them, so the widget says it is loading and dims the
  # figures until the answer they label is in.
  defp prediction_card(assigns, item, filters) do
    case Map.fetch(assigns.predictions, {filters.author, filters.model}) do
      {:ok, card} ->
        {card, false}

      :error ->
        case Map.get(assigns.prediction_shown, Widget.full_key(item)) do
          %{author: author, model: model} ->
            shown = Map.get(assigns.predictions, {author, model})
            {shown, is_map(shown)}

          nil ->
            {nil, false}
        end
    end
  end

  # --- S42 P1 end ---

  # --- S32 W2 begin ---
  # The „Allokation“ widget a control names by its id suffix, or nil.
  defp allocation_item(socket, uid) do
    Enum.find(socket.assigns.items, &(&1.kind == "allocation" and &1.uid == uid))
  end

  # What the „Allokation und Drift“ widget `uid` names has read (S43 A2).
  defp drift_allocation(socket, uid) do
    with %{scope: scope} <-
           Enum.find(socket.assigns.items, &(&1.kind == "allocation_drift" and &1.uid == uid)),
         %{state: :ok, allocation: allocation} <- Map.get(socket.assigns.allocation_drift, scope) do
      {:ok, allocation}
    else
      _none -> :error
    end
  end

  # The widget's controls changed by `fun`; a suffix that names no
  # „Allokation“ widget changes nothing.
  defp put_allocation_state(socket, uid, fun) do
    case allocation_item(socket, uid) do
      %{} = item ->
        state = fun.(allocation_state(socket.assigns, item))
        update(socket, :allocation_ui, &Map.put(&1, uid, state))

      nil ->
        socket
    end
  end

  # --- S32 W2 end ---

  # --- S31 D6 begin ---
  # The edit opened (ADR-0062 §7). The focus goes to the first widget's
  # handle, else „Fertig“ (Sprint 31 closing act, Y3: the button pressed is
  # gone from the page); the dialog „Widget hinzufügen“, opened with the edit
  # on a dashboard begun empty, takes it itself.
  defp start_edit(socket, dashboard, adding?) do
    edit = Edit.start(dashboard, Dashboards.menu_place(dashboard.id))
    socket = assign(socket, full: nil, full_shown: nil)

    socket =
      socket
      |> assign(
        edit: edit,
        edit_say: gettext("Editing: nothing is stored until “Done”."),
        edit_note: nil,
        adding: if(adding?, do: %{dialog: AddDialog.open(), last: nil})
      )
      |> assign_items()

    case {adding?, Edit.reading_keys(edit)} do
      {true, _keys} ->
        socket

      {false, [first | _rest]} ->
        push_event(socket, "dashboard-edit-focus", %{
          ids: ["dashboard-edit-handle-#{first}", "dashboard-edit-done"]
        })

      {false, []} ->
        push_event(socket, "dashboard-edit-focus", %{ids: ["dashboard-edit-done"]})
    end
  end

  # Sprint 41 F2: the edit mode opened from the full size draws every
  # widget (`start_edit/3` clears the full size), and the address drops
  # `full`, so „Fertig“ comes back to the grid rather than to a full size
  # the edit may have moved. Only the event „Bearbeiten“ patches here; an
  # address that asks for the edit drops `full` in its own one patch
  # (`open_requested_edit/3`), as a LiveView takes one patch per turn
  # (Sprint 41 closing act, group F correctness lens, finding 2).
  defp leave_full_address(%{assigns: %{full: nil}} = socket), do: socket

  defp leave_full_address(socket),
    do: push_patch(socket, to: with_full(socket.assigns.page_address, nil), replace: true)

  # „Leer beginnen“ on „Neues Dashboard“ opens the new dashboard with
  # `?edit=catalogue`: the edit mode with „Widget hinzufügen“ open (planning
  # board 01 ③; Sprint 31 closing act; the dialog since Sprint 46 V4). The
  # address then drops the request, so a reload shows the dashboard, and with
  # it a full size it names, which the edit does not draw (Sprint 41 closing
  # act, finding 2): one patch, its other pairs kept in their order.
  defp open_requested_edit(socket, %{"edit" => "catalogue"}, uri) do
    case {connected?(socket), socket.assigns} do
      {true, %{board: %{dashboard: %Dashboards.Dashboard{} = dashboard}, edit: nil}} ->
        %URI{query: query} = parsed = URI.parse(uri)

        rest =
          (query || "")
          |> URI.query_decoder()
          |> Enum.reject(fn {name, _value} -> name in ["edit", "full"] end)

        to = %{parsed | query: if(rest == [], do: nil, else: URI.encode_query(rest))}

        socket
        |> start_edit(dashboard, true)
        |> push_patch(
          to: URI.to_string(%{to | scheme: nil, host: nil, port: nil, authority: nil}),
          replace: true
        )

      _other ->
        socket
    end
  end

  defp open_requested_edit(socket, _params, _uri), do: socket

  defp edit_step(%{assigns: %{edit: edit}} = socket, raw, focus, step) do
    case Edit.key(edit, raw) do
      nil -> {:noreply, socket}
      item -> {:noreply, stepped(socket, step.(edit, item), focus)}
    end
  end

  # A step applied: the edit drawn, its sentence said at the widget it
  # acted on (Sprint 32 E2; board 01 ③: „Die Meldung erscheint unter dem
  # Widget, das du angeklickt hast“), with „Rückgängig“; the focus on the
  # control the step names, and a read started for a widget the page has
  # not read yet. The bar's status line carries no step any more; it says
  # a step only when no widget is left to say it at (the last one
  # removed). A refused step is said at its widget and changes nothing else;
  # an add is said in its dialog (`added/2`).
  #
  # The focus goes to the first of a list of ids the page has drawn and
  # shows (the DashboardEdit hook), since the narrow classes hide the
  # handle and the wide class the ↑ and ↓ (Sprint 31 closing act, Y1): the
  # control just used, on the widget it moved — ↑ or ↓ after a reorder, a
  # size after a resize —, else that widget's handle; after a removal the
  # next widget's handle or ×; „Fertig“ when no widget is left.
  defp stepped(socket, {:ok, edit, say, nil}, focus) do
    socket
    |> assign(edit: edit, edit_say: say, edit_note: nil)
    |> assign_items()
    |> push_event("dashboard-edit-focus", %{ids: focus_ids(focus, nil)})
    |> start_added_reads()
  end

  defp stepped(socket, {:ok, edit, say, key}, focus) do
    socket
    |> assign(edit: edit, edit_say: nil)
    |> note(key, say, Edit.undoable?(edit))
    |> assign_items()
    |> push_event("dashboard-edit-focus", %{ids: focus_ids(focus, key)})
    |> start_added_reads()
  end

  defp stepped(socket, {:refused, say, key}, _focus) do
    socket
    |> assign(:edit_say, nil)
    |> note(key, say, false)
    |> assign_items()
  end

  defp stepped(socket, :error, _focus), do: socket

  # A step asked in the dialog „Widget hinzufügen“ (Sprint 46 V4), an add or
  # its undo: said there, the focus left there. The note stands at the widget
  # added too, for when the dialog is closed.
  defp added(socket, {:ok, edit, say, key}) do
    %{dialog: dialog} = socket.assigns.adding
    undo = Edit.undoable?(edit)

    socket
    |> assign(edit: edit, edit_say: nil, edit_note: nil)
    |> then(&if(key, do: note(&1, key, say, undo), else: &1))
    |> assign(:adding, %{dialog: AddDialog.say(dialog, say, undo: undo), last: key})
    |> assign_items()
    |> start_added_reads()
  end

  defp added(socket, {:refused, say, _key}) do
    update(socket, :adding, &%{&1 | dialog: AddDialog.say(&1.dialog, say)})
  end

  defp added(socket, :error), do: socket

  # The note at the widget `at`. The same words said
  # again at the same place carry a no-break space more or less at their
  # end, so the live region's text changes and a screen reader announces
  # them again; the words stay the same (Sprint 31 closing act, the a11y
  # lens).
  defp note(socket, at, say, undo) do
    say =
      case socket.assigns.edit_note do
        %{at: ^at, say: ^say} -> Edit.append_say(say, "\u00A0")
        _other -> say
      end

    assign(socket, :edit_note, %{at: at, say: say, undo: undo})
  end

  defp focus_ids(_focus, nil), do: ["dashboard-edit-done"]

  defp focus_ids({:reorder, direction}, key),
    do: [
      "dashboard-edit-#{direction}-#{key}",
      "dashboard-edit-handle-#{key}",
      "dashboard-edit-done"
    ]

  defp focus_ids({:resize, size}, key),
    do: [
      "dashboard-edit-handle-#{key}",
      "dashboard-edit-size-#{key}-#{size}",
      "dashboard-edit-done"
    ]

  defp focus_ids(:remove, key),
    do: ["dashboard-edit-handle-#{key}", "dashboard-edit-remove-#{key}", "dashboard-edit-done"]

  defp focus_ids(:handle, key),
    do: ["dashboard-edit-handle-#{key}", "dashboard-edit-up-#{key}", "dashboard-edit-done"]

  defp start_added_reads(socket) do
    socket
    |> start_movers()
    |> start_widget_reads()
    |> start_added_closed_trades()
  end

  defp start_added_closed_trades(%{assigns: %{closed_trades: nil, reads: reads}} = socket) do
    if MapSet.member?(reads, :closed_trades), do: socket, else: start_closed_trades(socket)
  end

  defp start_added_closed_trades(socket), do: socket

  # The edit saved, or closed with nothing to save: the dashboard drawn as
  # stored, with its ⋯ menus, the reads it holds kept.
  # The focus goes back to „Bearbeiten“ (Y3).
  defp saved(socket, dashboard, say) do
    PortfolixirWeb.LiveMenu.put(Dashboards.entries())

    socket
    |> assign(edit: nil, edit_say: say, edit_note: nil, edit_name_error: nil)
    |> then(&pinned_board({:ok, dashboard}, &1))
    |> own_address(dashboard)
    |> push_event("dashboard-edit-focus", %{ids: ["dashboard-edit-start"]})
  end

  # What the page itself holds of a widget, a section's switches and an open
  # level, goes by the widget's place among its kind. A stored arrangement may
  # give that place to another widget, so each is drawn as it is stored.
  defp forget_switches(socket) do
    assign(socket,
      view_states: %{},
      view_kept: nil,
      stack_choices: %{},
      dips_picks: %{},
      dips_shown: %{},
      allocation_drift_open: %{}
    )
  end

  # `/` names the menu's first dashboard: where the one the page shows is no
  # longer that, the page takes the shown one's own address, its query kept,
  # so the next pick of a period does not open another.
  defp own_address(%{assigns: %{live_action: :index}} = socket, %{id: id}) do
    case Dashboards.menu_place(id) do
      {1, _places} ->
        socket

      _further_down ->
        address = %{URI.parse(socket.assigns.page_address) | path: "/dashboards/#{id}"}
        push_patch(socket, to: URI.to_string(address), replace: true)
    end
  end

  defp own_address(socket, _dashboard), do: socket

  # --- S34 E1 begin ---
  # „Fertig“'s one write: the name and the layout, with the lock_version
  # the edit read (`Dashboards.replace_dashboard/4`, journaled once), and the
  # place in the menu where another was chosen, which moves the dashboards
  # between the two in the same transaction.
  defp save_edit(%Edit{} = edit) do
    attrs = %{
      "name" => Edit.stored_name(edit),
      "layout" => edit.layout,
      "lock_version" => edit.dashboard.lock_version
    }

    Dashboards.replace_dashboard(Actor.owner_ui(), edit.dashboard.id, attrs,
      place: Edit.new_place(edit)
    )
  end

  # A refused save: the name's refusal at the field, in the page's
  # language, the focus on it; any other refusal said in the bar.
  defp refused_save(socket, %Ecto.Changeset{} = changeset) do
    case Keyword.get_values(changeset.errors, :name) do
      [] ->
        assign(socket, :edit_say, gettext("Couldn't save the dashboard."))

      # The S34 closing act (design critic): the error as a sentence
      # („Der Name darf nicht leer sein.“), and the status line kept, which
      # still says that nothing is stored until „Fertig“.
      errors ->
        socket
        |> assign(
          edit_name_error:
            gettext("The name %{error}.",
              error: Enum.map_join(errors, ", ", &PortfolixirWeb.FieldLabel.translate_error/1)
            )
        )
        |> push_event("dashboard-edit-focus", %{ids: ["dashboard-edit-name"]})
    end
  end

  # --- S34 E1 end ---

  # --- S34 E2 begin ---
  defp confirm_delete(socket, dialog) do
    case DeletePreviewDialog.confirm(Actor.owner_ui(), dialog) do
      {:changed, fresh} ->
        assign(socket, :delete_preview, fresh)

      {:error, _reason} ->
        assign(socket,
          delete_preview: nil,
          edit_say: gettext("Couldn't delete the dashboard.")
        )

      :deleted ->
        after_delete(
          socket,
          gettext("Dashboard “%{name}” deleted.", name: dialog.subject.name)
        )

      # Gone before the delete ran: deleted elsewhere.
      :gone ->
        after_delete(socket, deleted_elsewhere())
    end
  end

  # The menu's first dashboard, or `/`, which opens the template
  # „Überblick“ when none is stored (ADR-0062's amendment of 2026-12-03,
  # point 5). The S34 closing act (accessibility lens): the page stays this
  # LiveView and patches to it, so its status region says `say` and the
  # focus goes to the top bar's dashboard name, the switcher where the
  # window draws it, else the title; a navigation mounted a new page whose
  # region stood empty, the focus fallen to the body. The menu is read
  # again, as a save reads it.
  defp after_delete(socket, say) do
    to =
      case Dashboards.list_dashboards() do
        [first | _rest] -> "/dashboards/#{first.id}"
        [] -> "/"
      end

    PortfolixirWeb.LiveMenu.put(Dashboards.entries())

    socket
    |> assign(
      edit: nil,
      delete_preview: nil,
      edit_note: nil,
      edit_name_error: nil,
      adding: nil
    )
    |> push_patch(to: to)
    |> assign(:edit_say, say)
    |> push_event("dashboard-edit-focus", %{ids: ["app-topbar-switcher", "app-topbar-title"]})
  end

  defp deleted_elsewhere,
    do: gettext("The dashboard being edited was deleted elsewhere; the edit ended unsaved.")

  # --- S34 E2 end ---

  defp stale_sentence,
    do:
      gettext(
        "This dashboard was changed elsewhere since the edit began. Nothing was saved; the stored version is shown with the edit."
      )

  # --- S31 D6 end ---

  defp pin(socket, index, change), do: store_settings(socket, index, change, :period)

  # Stores the item `index` with its settings as `change` answers them, for
  # `what`: its `:period`, or the `:view` it opens with (Sprint 43 V2). The
  # edit mode hides the ⋯ menu; a pin sent meanwhile would write under
  # the edit's lock_version, so it changes nothing.
  defp store_settings(%{assigns: %{edit: %Edit{}}} = socket, _index, _change, _what), do: socket

  defp store_settings(
         %{assigns: %{board: %{dashboard: %Dashboards.Dashboard{} = dashboard}}} = socket,
         index,
         change,
         what
       ) do
    with index when is_integer(index) <- layout_index(index, dashboard.layout),
         layout = List.update_at(dashboard.layout, index, &pinned(&1, change)),
         true <- layout != dashboard.layout do
      dashboard
      |> replace_layout(layout)
      |> pinned_board(socket, what)
    else
      _nothing -> socket
    end
  end

  defp store_settings(socket, _index, _change, _what), do: socket

  defp pinned(item, change), do: Map.put(item, "settings", change.(item["settings"] || %{}))

  defp layout_index(_raw, []), do: nil
  defp layout_index(raw, layout), do: LiveParam.integer(raw, 0..(length(layout) - 1))

  defp replace_layout(dashboard, layout) do
    Dashboards.replace_dashboard(Actor.owner_ui(), dashboard.id, %{
      "name" => dashboard.name,
      "layout" => layout,
      "lock_version" => dashboard.lock_version
    })
  end

  # The stored dashboard drawn in place: its items with their pins, the
  # reads it already holds kept, a movers window or a performance period
  # it has not read started (Sprint 31 D4). A refusal changes
  # nothing on the screen but its note, which names `what` was not stored.
  defp pinned_board(result, socket, what \\ :period)

  defp pinned_board({:ok, dashboard}, socket, _what) do
    board = stored(dashboard)

    socket
    |> assign(
      board: board,
      load_key: {board.key, socket.assigns.scope_id, dashboard.lock_version},
      pin_error: nil
    )
    |> assign_items()
    |> start_movers()
    |> start_widget_reads()
  end

  # Another write passed the lock_version the page read: the stored
  # dashboard is drawn and read as on arrival, since its layout may differ
  # in more than this pin.
  defp pinned_board({:error, :stale, stored}, socket, what) do
    socket
    |> show(stored(stored), socket.assigns.scope_id)
    |> assign(:pin_error, stale_note(what))
  end

  defp pinned_board({:error, _refusal}, socket, what),
    do: assign(socket, :pin_error, refused_note(what))

  defp stale_note(:period),
    do:
      gettext(
        "This dashboard was changed elsewhere and is shown as stored; the period was not set."
      )

  defp stale_note(:view),
    do:
      gettext(
        "This dashboard was changed elsewhere and is shown as stored; the view was not kept."
      )

  defp refused_note(:period), do: gettext("Couldn't store the widget's period.")
  defp refused_note(:view), do: gettext("Couldn't store the widget's view.")

  @impl true
  def render(assigns) do
    ~H"""
    <AppShell.shell page_address={@page_address}
      current_path={if @board, do: @board.path, else: "/"}
      page_title={board_title(@board)}
      switcher={@board != nil}
      page_subtitle={gettext("Local portfolio tracking")}
    >
      <div id="dashboard-workspace" class="workspace-page">
        <%!-- Sprint 41 F2: Esc at the full size, bound before the period
             menu's own Esc (the page's first), so an Esc that closes the
             menu finds it still open and leaves the full size alone. --%>
        <span
          :if={@full_shown}
          id="dashboard-full-escape"
          hidden
          phx-window-keydown="full_escape"
          phx-key="Escape"
        ></span>
        <.dashboard_bar
          :if={@board}
          board={@board}
          scope_id={@scope_id}
          own_view={@own_view}
          scope_gone={@scope_gone}
          scope_empty={@scope_empty}
          views={@views}
          customize_error={@customize_error}
          pin_error={@pin_error}
          period={@period}
          period_addressed={@period_addressed}
          quick={@quick}
          saved_periods={@saved_periods}
          period_menu={@period_menu}
          period_pin={@period_pin}
          period_say={@period_say}
          edit={@edit}
          edit_say={if is_nil(@edit), do: @edit_say}
          edit_name_error={@edit_name_error}
        />
        <AddDialog.dialog
          :if={@adding}
          dialog={@adding.dialog}
          like="#dashboard-overview"
          focus_fallback="#dashboard-add-open"
        >
          <%= live_render(
            @socket,
            PreviewLive,
            AddDialog.preview(@adding.dialog, @scope_id, @period, assigns)
          ) %>
        </AddDialog.dialog>
        <PeriodMenu.dialog :if={@period_dialog} dialog={@period_dialog} />
        <DeletePreviewDialog.dialog
          :if={@delete_preview}
          dialog={@delete_preview}
          focus_fallback="#dashboard-delete"
        />
        <%!-- Sprint 31 D7 („Neues Dashboard“ → „Leer beginnen“): a stored
             dashboard with no widget says so and where widgets come from,
             until the edit mode opens the catalogue itself. --%>
        <p
          :if={@board && @board.dashboard && @board.layout == [] && is_nil(@edit)}
          class="hint dashboard-empty"
          data-role="dashboard-empty"
        >
          <%= StoredText.isolate(
            gettext("This dashboard is empty. Add widgets from %{catalogue}.",
              catalogue: StoredText.slot(:catalogue)
            ),
            catalogue: StoredText.link("/widgets", gettext("All widgets"))
          ) %>
        </p>
        <%= if @transactions_count == 0 do %>
          <.wizard {assigns} />
        <% else %>
          <.workflow_path :if={first_run?(assigns)} />
          <.overview {assigns} />
        <% end %>
        <.footbar :if={@board && @board.dashboard} edit={@edit} say={@edit && @edit_say} />
      </div>
    </AppShell.shell>
    """
  end

  defp board_title(nil), do: gettext("Overview")

  defp board_title(%{dashboard: %Dashboards.Dashboard{} = dashboard}),
    do: Dashboards.display_name(dashboard)

  defp board_title(%{template: template}), do: Templates.title(template.key)

  # The workflow path stays a first-run card on the template until the
  # depot pair exists (a depot is always linked to its cash account).
  defp first_run?(assigns),
    do: match?(%{template: %{}}, assigns.board) and assigns.securities_accounts_count == 0

  attr(:board, :map, required: true)
  attr(:scope_id, :any, required: true)
  attr(:own_view, :any, default: :none)
  attr(:scope_gone, :boolean, default: false)
  attr(:scope_empty, :boolean, default: false)
  attr(:views, :list, required: true)
  attr(:customize_error, :string, default: nil)
  attr(:pin_error, :string, default: nil)
  attr(:period, :string, required: true)
  attr(:period_addressed, :boolean, default: false)
  attr(:quick, :map, required: true)
  attr(:saved_periods, :list, required: true)
  attr(:period_menu, :boolean, default: false)
  attr(:period_pin, :map, default: nil)
  attr(:period_say, :string, default: nil)
  attr(:edit, :any, default: nil)
  attr(:edit_say, :string, default: nil)
  attr(:edit_name_error, :string, default: nil)

  # The bar above the widgets (planning board 01 ①): the dashboard's scope
  # („Gesamt ▾“), the period (board 05 A: 1T … Max, on a narrow window a
  # strip that scrolls sideways, ADR-0062 §6), and on a template the
  # banner „Vorlage · mitgeliefert, nur lesend“ with „Anpassen“. The
  # scope's choices are links that keep it, and the period, in the address
  # only; the session's view and the default stay as they are.
  defp dashboard_bar(assigns) do
    assigns =
      assign(assigns,
        scope_name: scope_name(assigns.scope_id, assigns.views),
        choices:
          [{"total", gettext("Everything"), is_nil(assigns.scope_id)}] ++
            Enum.map(assigns.views, &{to_string(&1.id), &1.name, &1.id == assigns.scope_id})
      )

    ~H"""
    <section
      id="dashboard-bar"
      class="workspace-section workspace-section--controls dashboard-bar"
      aria-label={gettext("Dashboard")}
    >
      <div class="dashboard-bar__row">
        <%!-- Sprint 32 S1 (board 03 ②): a dashboard's own view is its
             scope wherever it is opened from, so the bar names it and
             offers no menu; the view is changed where the dashboard is. --%>
        <p
          :if={match?({:own, _id}, @own_view)}
          class="dashboard-scope dashboard-scope--own"
          id="dashboard-scope"
          data-role="dashboard-scope-own"
        >
          <span data-role="dashboard-scope-name"><%= @scope_name %></span>
          <span class="dashboard-scope__note"><%= gettext("this dashboard's view") %></span>
        </p>
        <details
          :if={not match?({:own, _id}, @own_view)}
          class="dashboard-scope"
          id="dashboard-scope"
          data-role="dashboard-scope"
        >
          <summary aria-label={gettext("Scope: %{name}", name: @scope_name)}>
            <span data-role="dashboard-scope-name"><%= @scope_name %></span>
            <span aria-hidden="true">▾</span>
          </summary>
          <nav class="dashboard-scope__menu" aria-label={gettext("Scope")}>
            <.link
              :for={{value, name, active?} <- @choices}
              patch={scope_href(@board.path, value, @period)}
              class={["dashboard-scope__option", active? && "is-active"]}
              aria-current={if active?, do: "true"}
              data-scope={value}
            ><%= name %></.link>
          </nav>
        </details>
        <p
          :if={match?({:dangling, _id}, @own_view)}
          class="hint dashboard-scope-dangling"
          data-role="dashboard-scope-dangling"
        >
          <%= gettext("This dashboard's own view no longer exists · reads %{scope}",
            scope: @scope_name
          ) %>
        </p>
        <%!-- S40 G2 (#1602): the view the address named was deleted (in
             another session, or before a link to it was followed); the
             dashboard reads its default, and the note stands while the
             address names the view. --%>
        <p
          :if={@scope_gone}
          class="hint dashboard-scope-dangling"
          data-role="dashboard-scope-gone"
          role="status"
        >
          <%= gettext("The selected view no longer exists · reads %{scope}", scope: @scope_name) %>
        </p>
        <p
          :if={@scope_empty}
          class="hint dashboard-scope-dangling"
          data-role="dashboard-scope-empty"
          role="status"
        >
          <%= StoredText.isolate(
            gettext("%{scope} matches no account: its buckets are empty or no longer assigned.",
              scope: StoredText.slot(:scope)
            ),
            scope: @scope_name
          ) %>
          <.link navigate="/buckets"><%= gettext("Edit views") %></.link>
        </p>
        <%!-- Sprint 32 T4 (board 04 ①, ②): the quick choice as chips,
             one button with the active period that opens the menu, and
             its status line (`PortfolixirWeb.Dashboard.PeriodMenu`). --%>
        <PeriodMenu.bar
          period={@period}
          quick={@quick}
          saved={@saved_periods}
          open={@period_menu}
          pin={@period_pin}
          say={@period_say}
        />
        <%!-- The browser's memory of the last period picked (ADR-0062 §5),
             read when the address names none and written at each pick;
             nothing of it reaches the server's storage. --%>
        <div
          id="dashboard-period-memory"
          phx-hook="PeriodMemory"
          data-storage-key="dashboard.period"
          data-addressed={to_string(@period_addressed)}
          hidden
        >
        </div>
        <%!-- Sprint 31 D6 (ADR-0062 §7; board 03): „Bearbeiten“ on a stored
             dashboard; in the edit mode what it edits beside the widgets, and
             „Zurücksetzen“. „Fertig“ stands at the foot (`footbar/1`). --%>
        <div
          :if={@board.dashboard}
          class={["dashboard-edit-actions", @edit && "dashboard-edit-actions--editing"]}
        >
          <%= if @edit do %>
            <span class="dashboard-edit-actions__label"><%= pgettext("dashboard edit bar", "Editing") %></span>
            <%!-- Sprint 34 E1 (#1567; board ux-design-2026-12-03-sprint34/01
                 A ①): the name, stored with the layout by „Fertig“. --%>
            <form
              id="dashboard-edit-name-form"
              class="dashboard-edit-name"
              phx-change="edit_name"
              phx-submit="edit_name_submit"
            >
              <label for="dashboard-edit-name"><%= gettext("Name") %></label>
              <input
                type="text"
                id="dashboard-edit-name"
                name="name"
                value={@edit.name}
                autocomplete="off"
                data-role="edit-name"
                aria-invalid={@edit_name_error && "true"}
                aria-describedby={@edit_name_error && "dashboard-edit-name-error"}
              />
              <p
                :if={@edit_name_error}
                id="dashboard-edit-name-error"
                class="field-error"
                role="alert"
              ><%= @edit_name_error %></p>
            </form>
            <%!-- The dashboard's place in the menu, stored by „Fertig“ too;
                 a menu of one has no other place to offer. --%>
            <form
              :if={@edit.places > 1}
              id="dashboard-edit-place-form"
              class="dashboard-edit-place"
              phx-change="edit_menu_place"
              data-no-submit
            >
              <label for="dashboard-edit-place"><%= gettext("Place in the menu") %></label>
              <select id="dashboard-edit-place" name="place" data-role="edit-place">
                <option
                  :for={place <- 1..@edit.places//1}
                  value={place}
                  selected={place == @edit.place}
                ><%= place %></option>
              </select>
            </form>
            <button
              type="button"
              class="button-secondary"
              phx-click="edit_reset"
              data-role="edit-reset"
            >
              <%= gettext("Reset") %>
            </button>
            <%!-- Sprint 34 E2 (#1567; board 01 A ②): the bar's last
                 button, in the danger style; it opens the delete dialog. --%>
            <button
              type="button"
              id="dashboard-delete"
              class="button-danger dashboard-edit-actions__delete"
              phx-click="ask_delete_dashboard"
              data-role="edit-delete"
            >
              <%= gettext("Delete dashboard …") %>
            </button>
          <% else %>
            <button
              type="button"
              id="dashboard-edit-start"
              class="button-secondary"
              phx-click="edit_start"
              data-role="edit-start"
            >
              <%= gettext("Edit") %>
            </button>
          <% end %>
        </div>
      </div>
      <%!-- What ended the edit is said here: saved, deleted, the stored
           version shown. A step of an open one is said at its widget or at
           the foot (`footbar/1`). No whitespace inside, so `:empty` holds. --%>
      <p
        id="dashboard-edit-status"
        class="dashboard-edit-status"
        role="status"
        aria-live="polite"
      ><%= @edit_say %></p>
      <p :if={@edit} id="dashboard-edit-hint" class="visually-hidden">
        <%= gettext("The arrow keys move the widget one grid step; Delete removes it.") %>
      </p>
      <.stale_edit :if={@edit && @edit.stale} stored={@edit.stale} read_name={@edit.read_name} />
      <div :if={@board.template} class="dashboard-banner" data-role="template-banner">
        <span>
          <strong><%= gettext("Template") %></strong> · <%= gettext("shipped, read-only") %>
        </span>
        <button
          type="button"
          class="button-primary"
          phx-click="customize"
          data-role="customize"
        >
          <%= gettext("Customize") %>
        </button>
      </div>
      <div id="dashboard-customize-status" class="dashboard-status" role="status"><AppShell.data_note
          :if={@customize_error}
          severity={:problem}
        ><%= @customize_error %></AppShell.data_note><AppShell.data_note
          :if={@pin_error}
          severity={:problem}
          data-role="period-pin-status"
        ><%= @pin_error %></AppShell.data_note></div>
    </section>
    """
  end

  attr(:edit, :any, required: true)
  attr(:say, :string, default: nil)

  # The edit mode's bar at the foot of the window (ADR-0062's third amendment
  # of 2027-01-01, point 4; Sprint 46 V5; board
  # `ux-design-2027-01-01-sprint46/02`): „Widget hinzufügen“ and „Fertig“ in
  # reach wherever the page is scrolled to, at every width. It is the page's
  # last element and sticks to the window's foot, so at the page's end it
  # stands under the last widget and covers none.
  #
  # What belongs to no widget is said here, a refused save too (ADR-0062 §7).
  # The region exists before the edit does, so its first words are heard. No
  # whitespace inside, so `:empty` holds.
  defp footbar(assigns) do
    ~H"""
    <div id="dashboard-footbar" class={["dashboard-footbar", @edit && "workspace-section is-editing"]}>
      <p
        id="dashboard-edit-said"
        class="dashboard-edit-status"
        role="status"
        aria-live="polite"
      ><%= @say %></p>
      <%= if @edit do %>
        <button
          type="button"
          id="dashboard-add-open"
          class="button-primary"
          phx-click="add_open"
          aria-haspopup="dialog"
          data-role="add-open"
        >
          <AppShell.icon name={:plus} />
          <%= gettext("Add widget") %>
        </button>
        <button
          type="button"
          id="dashboard-edit-done"
          class="button-secondary"
          phx-click="edit_done"
          data-role="edit-done"
        >
          <%= gettext("Done") %>
        </button>
      <% end %>
    </div>
    """
  end

  attr(:stored, :map, required: true)
  attr(:read_name, :string, required: true, doc: "the name as the edit read it")

  # A stale save (ADR-0062 §2, §7): the dashboard as stored now, in its
  # reading order, each widget with its size and place on a small grid,
  # beside the edit, and the two ways on; nothing is lost unseen. A name
  # stored elsewhere is its first line (the S34 closing act, accessibility
  # lens: a rename the operator never saw was overwritten by „Fertig“).
  defp stale_edit(assigns) do
    stored_name = Dashboards.display_name(assigns.stored)

    assigns =
      assign(assigns,
        items:
          Enum.map(
            Widget.items(assigns.stored.layout, nil, []),
            &Map.put(&1, :title, Widgets.title(&1.kind))
          ),
        stored_name: if(stored_name != assigns.read_name, do: stored_name)
      )

    ~H"""
    <div class="dashboard-edit-stale" data-role="edit-stale">
      <AppShell.data_note severity={:problem}>
        <%= stale_sentence() %>
      </AppShell.data_note>
      <p :if={@stored_name} class="dashboard-edit-stale__name" data-role="stored-name">
        <%= gettext("Name: %{name}", name: @stored_name) %>
      </p>
      <ol class="dashboard-edit-stale__grid" aria-label={gettext("Stored version")}>
        <li
          :for={item <- @items}
          data-role="stored-item"
          style={"--widget-col: #{item.col}; --widget-row: #{item.row}; --widget-w: #{item.w}; --widget-h: #{item.h};"}
        >
          <strong><%= item.title %></strong>
          <span><%= gettext("%{size} · column %{col}, row %{row}",
            size: item.size,
            col: item.col,
            row: item.row
          ) %></span>
        </li>
      </ol>
      <div class="dashboard-edit-stale__actions">
        <button
          type="button"
          id="dashboard-edit-load-stored"
          class="button-primary"
          phx-click="edit_load_stored"
          data-role="edit-load-stored"
        >
          <%= gettext("Load the stored version") %>
        </button>
        <button type="button" class="button-secondary" phx-click="edit_keep" data-role="edit-keep">
          <%= gettext("Keep editing") %>
        </button>
      </div>
    </div>
    """
  end

  defp scope_href(path, value, period),
    do: path <> "?" <> URI.encode_query([{"scope", value}] ++ period_pairs(period))

  defp scope_name(nil, _views), do: gettext("Everything")

  defp scope_name(id, views) do
    case Enum.find(views, &(&1.id == id)) do
      %{name: name} -> name
      nil -> gettext("Everything")
    end
  end

  # Empty-database onboarding: the ordered workflow plus the count cards that
  # link to where each entity is created.
  defp wizard(assigns) do
    ~H"""
    <%!-- On every dashboard: an instance stores its starters when it starts,
         so a new operator never meets the template. --%>
    <.workflow_path :if={@securities_accounts_count == 0} />

    <.count_cards {assigns} />

    <%!-- A dashboard shows the first steps alone until the ledger holds a
         booking, and what follows needs none: without these links a statement,
         a prediction or a rule recorded before it is out of reach (#1620). --%>
    <p class="hint page-line" data-role="without-bookings">
      <%= gettext("No booking needed:") %>
      <a href="/tax"><%= gettext("Tax statements") %></a> ·
      <a href="/predictions"><%= gettext("Predictions") %></a> ·
      <a href="/risk"><%= gettext("Own rules") %></a>
    </p>

    <.cycle_cards views={@cycle_views} />
    """
  end

  defp workflow_path(assigns) do
    ~H"""
    <section id="workflow-path" class="workspace-section">
      <h2><%= gettext("Workflow path") %></h2>
      <%!-- Every booking asks for the depot and its cash account first
            (ADR-0024: no portfolio decision anywhere), so the path starts
            there. --%>
      <ol>
        <li><a href="/portfolios"><%= gettext("Create one cash account") %></a></li>
        <li><a href="/portfolios"><%= gettext("Link one depot to one cash account") %></a></li>
        <li><a href="/securities"><%= gettext("Create securities") %></a></li>
        <li>
          <a href="/transactions"><%= gettext("Record manual buy and sell transactions") %></a>
        </li>
        <li><a href="/transactions"><%= gettext("Review current holdings") %></a></li>
      </ol>
    </section>
    """
  end

  attr(:views, :list, required: true)

  # --- S29 H8 begin ---
  # ADR-0060 §11 (idea board 01, A's shortcut): one card „‹Name›-Zyklus“
  # per security with the cycle view, ordered by name, after the dated
  # facts; its link opens the chart with cycles on and the range „Zyklus“.
  # On the wizard too: a watched coin needs no transaction.
  defp cycle_cards(assigns) do
    ~H"""
    <CycleChart.card :for={payload <- @views} payload={payload} href={cycle_href(payload)} />
    """
  end

  # „Bestände“ with the widget's view and period, „Allokation & Ziele“ with
  # its view.
  defp holdings_href(item),
    do:
      LiveMenu.starter_path("holdings", [LiveMenu.scope_pair(item.scope), {"period", item.period}])

  defp allocation_href(item),
    do: LiveMenu.starter_path("allocation_targets", [LiveMenu.scope_pair(item.scope)])

  defp cycle_href(nil), do: nil
  defp cycle_href(payload), do: "/securities/#{payload.security_id}?tab=chart&cycles=1"

  # --- S29 H8 end ---

  # The populated dashboard: the layout's widgets in reading order on the
  # grid (ADR-0062 §4, §6). Load failure is a page-level condition, not an
  # action result: one data note in flow, announced from a region that
  # exists on load, no floating toast and no timer (#566, UX-DR17).
  defp overview(assigns) do
    ~H"""
    <div id="dashboard-overview" class="dashboard">
      <%!-- No whitespace inside, so `:empty` holds and the empty region
           takes no gap (Sprint 31 closing act, DS2). --%>
      <div id="dashboard-load-error" class="dashboard-status" role="status"><AppShell.data_note
          :if={@error}
          severity={:problem}
        ><%= @error %></AppShell.data_note></div>
      <div
        id="dashboard-grid"
        class="dashboard-grid"
        style={Widget.grid_rows(@items)}
        data-role="dashboard-grid"
        phx-hook="DashboardEdit"
        data-editing={to_string(not is_nil(@edit))}
        data-full={@full_shown}
        aria-busy={if MapSet.size(@reads) > 0, do: "true"}
      >
        <.widget
          :for={
            item <-
              @items
              |> periods(@period, @board, @saved_periods)
              |> full_hrefs(@page_address, @edit, @full_shown)
          }
          item={item}
          period={item.period}
          {widget_assigns(assigns)}
        />
      </div>
    </div>
    """
  end

  # Each item with its period (ADR-0062 §5): the pin where it holds one,
  # else the dashboard's; a template's items follow and cannot pin. A
  # widget receives it as `period` (nil for a kind that takes none).
  defp periods(items, period, board, saved),
    do: Enum.map(items, &Widget.with_period(&1, period, is_nil(board.template), saved))

  # Sprint 41 F2: each item's way into its full size (`full_href`), or at
  # the full size the way back (`close_href`), the page's address with
  # `?full=` set or dropped; none in the edit mode, and none for a
  # „Zeile“, which is its full size already.
  defp full_hrefs(items, _address, %Edit{}, _shown), do: items

  defp full_hrefs([item], address, nil, shown) when is_binary(shown),
    do: [Map.put(item, :close_href, with_full(address, nil))]

  defp full_hrefs(items, address, nil, _shown) do
    Enum.map(items, fn
      %{size: "row"} = item -> item
      item -> Map.put(item, :full_href, with_full(address, Widget.full_key(item)))
    end)
  end

  defp widget_assigns(assigns) do
    assigns
    |> Map.take([
      :cards,
      :attention,
      :movers,
      :data_quality,
      :stale_ttwror,
      :scope_id,
      :error,
      :views,
      :privacy_mode,
      :closed_trades,
      :has_sells,
      :upcoming_events,
      :cycle_views,
      :cycle_closes,
      :board,
      :performance,
      :performance_bands,
      :allocation_drift,
      :allocation_drift_open,
      :snapshots,
      :crash_depth,
      :distance_to_high,
      :crash_chart,
      :crash_falls,
      # Sprint 44 W1.
      :dips,
      :dips_picks,
      :dips_shown,
      # --- S32 W2 begin ---
      :allocations,
      :allocation_ui,
      # --- S32 W2 end ---
      # --- S32 W3 begin ---
      :snapshot_comparisons,
      :snapshot_lists,
      :snapshot_selected,
      # --- S32 W3 end ---
      # --- S32 W4 begin ---
      :risk_lenses,
      :own_rules,
      :risk_portfolio,
      :crash_sections,
      # --- S32 W4 end ---
      # Sprint 32 W1.
      :sections,
      :superseded,
      :stack_choices,
      :stack_trees,
      :contribution_open,
      :tile_switches,
      :holdings_columns,
      :column_picker_open?,
      :view_states,
      :view_kept,
      # --- S42 P1 begin ---
      :prediction_filters,
      :predictions,
      :prediction_shown,
      # --- S42 P1 end ---
      # Sprint 42 T1.
      :tax_scopes,
      :tax_default,
      :tax_budgets,
      :tax_switches,
      # Sprint 42 T2.
      :tax_statements,
      # Sprint 45 C.
      :cashflow,
      :cashflow_open,
      :cashflow_all,
      :hindsight,
      :hindsight_cards,
      :hindsight_shown,
      :page_address
    ])
    |> Map.put(:editing, assigns.edit != nil)
  end

  # The footer's scope (ADR-0062 §2): the view the widget reads; where its
  # item named a view that no longer exists, that it reads the dashboard's
  # scope instead. None for a kind that takes no view.
  defp scope_label(%{takes_view: false}, _views), do: nil

  defp scope_label(%{dangling: true, scope: scope_id}, views),
    do:
      gettext("Its view no longer exists · reads %{scope}",
        scope: scope_name(scope_id, views)
      )

  defp scope_label(%{scope: scope_id}, views),
    do: gettext("View %{view}", view: scope_name(scope_id, views))

  # --- the widgets ------------------------------------------------------------
  #
  # One clause per kind; each draws exactly the read its Overview card drew
  # (ADR-0062 §12), in the frame, one form per size in every width class,
  # a section's („Zeile“) too (ADR-0062's amendment of 2026-12-13, point 1;
  # Sprint 41 N5). Since Sprint 31 D4
  # a widget with nothing to say (data quality, due, closed trades, the
  # cycle) is drawn with one quiet line, so the grid keeps its shape; it
  # still makes no claim before its read has landed (UX-DR2).

  defp widget(%{item: %{kind: "total_value"}} = assigns) do
    assigns =
      assigns
      |> assign(:card, Map.get(assigns.cards, assigns.item.scope))
      |> assign(:stale, assigns.item.scope == assigns.scope_id && assigns.stale_ttwror)
      |> assign(:uid, assigns.item.uid)
      # Sprint 32 E4 (board ux-design-2026-11-25-sprint32/01 ④; each size
      # more of the same): at S the total, its change over the item's
      # period and the period's value line; at L the total, the same
      # change and the value's course over the period. Since Sprint 34 C4
      # (ADR-0062's amendment of 2026-12-03, point 1; the content table's
      # M) an M is its S and three companions, the old Overview strip's
      # cells: the period's result, its IRR and the cash quote.
      |> assign(
        :change,
        Map.get(assigns.performance, {assigns.item.scope, assigns.item.period})
      )
      # „Bestände“ with the tile's view and period, so its figures are the
      # tile's (Sprint 31 closing act, C2/MO1).
      |> assign(:holdings_href, holdings_href(assigns.item))

    ~H"""
    <Widget.frame
      id={"dashboard-wealth" <> @uid}
      item={@item}
      title={Widgets.title("total_value")}
      scope_label={scope_label(@item, @views)}
    >
      <:info>
        <%= gettext("TTWROR — time-weighted return for the selected period (not annualized). Deposits and withdrawals are neutralised so only investment performance counts.") %>
      </:info>
      <:info>
        <%= gettext("IRR — money-weighted return, annualized. Discounts the timing and size of cashflows over the period. Windows shorter than a year show the period MWR — the same figure, not annualized. Both are the return in the base currency, exchange-rate changes included.") %>
      </:info>
      <:info :if={@item.size != "S" && is_map(@change) && KeyFiguresWidget.days_without_money?(@change.result)}>
        <%= KeyFiguresWidget.days_without_money_rule() %>
      </:info>
      <:info>
        <%= gettext("Cash quote: deployable cash ÷ (securities value + deployable cash). Reserve and credit-line accounts are excluded.") %>
      </:info>
      <:foot>
        <%!-- UX-DR25 beside the figure (#1081): one status region that exists
             before the read lands (UX-DR17), so the note arriving with the
             card is announced once; empty — and taking no room — when the
             total leaves nothing out (UX-DR2: no all-clear). No whitespace
             inside it, so `:empty` holds. Since Sprint 32 L2 (board 07 ①
             3; ③) it is the footer's first line, the note drawn as a line,
             never a box above the figure. --%>
        <%!-- Sprint 38 K2 (ADR-0062's amendment of 2026-12-08, point 2):
             L says its note in brief too, as S and M do; the whole note,
             every name, is the line's tooltip and its text for a screen
             reader. --%>
        <div id={"dashboard-wealth-card-status" <> @uid} role="status" class="wealth-card-status"><.wealth_card_excluded_short
            :if={@card}
            valuation={@card.valuation}
            brief={true}
            whole={@item.size == "L"}
            card={@card}
          /></div>
      </:foot>
      <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1): at S,
           at every width, the total and its currency, the period's TTWROR
           under it and the value's course in miniature, drawn once. --%>
      <:shared :if={@item.size in ["S", "M"]}>
        <Widget.short :if={@card} role="total-short">
          <:figure>
            <%!-- At the secondary size, as „Kennzahlen“' S: the total and
                 its currency stay one line in the 3-column tile in every
                 font (the lines walk, DejaVu Sans). --%>
            <.total_figure card={@card} uid={@uid} href={@holdings_href} size={:secondary} />
          </:figure>
          <:line><.period_change change={{@change, @item.period}} /></:line>
          <:companion :if={@item.size == "S" && is_map(@change)}>
            <Line.sparkline id={"total-spark" <> @uid} values={Enum.map(@change.result.series, & &1.value)} role="total-spark" />
          </:companion>
          <:companion :if={@item.size == "M"}>
            <.total_value_companions card={@card} change={{@change, @item.period}} />
          </:companion>
        </Widget.short>
        <.wealth_value
          :if={is_nil(@card)}
          stale={@stale}
          error={@error}
        />
      </:shared>
      <%!-- Sprint 38 K2 (board 03 „Verlauf und Wert“; ADR-0062's
           amendment of 2026-12-08, point 2): at L the M's slots — the
           total, its period's TTWROR, the three companions — and in the
           body the value's course with its axis, filling it. --%>
      <Widget.short :if={@item.size == "L" && @card} role="total-short">
        <:figure>
          <.total_figure card={@card} uid={@uid} href={@holdings_href} size={:m} />
        </:figure>
        <:line><.period_change change={{@change, @item.period}} /></:line>
        <:companion>
          <.total_value_companions card={@card} change={{@change, @item.period}} />
        </:companion>
      </Widget.short>
      <.total_course :if={@item.size == "L" && @card} uid={@uid} read={@change} />
      <.wealth_value
        :if={@item.size == "L" && is_nil(@card)}
        stale={@stale}
        error={@error}
      />
    </Widget.frame>
    """
  end

  # Sprint 31 D4: always drawn (a widget leaves no gap in the grid): busy
  # while the read runs, one quiet line when nothing is found. Since Sprint
  # 34 C2 (ADR-0062's amendment of 2026-12-03, point 1) an S, at every
  # width, says how many findings there are and the most severe one's short
  # line; since C3 an M says the count and the three most severe as counted
  # lines, each linked to its list (#1358's „Hidden finding“: no finding the
  # tile names is plain text), and how many more the full size has; L keeps
  # every finding in its sentences. No finding is said twice: the counts by
  # severity stood between the two at M until Sprint 46 (the dots and, for a
  # screen reader, the words say it per finding).
  defp widget(%{item: %{kind: "data_quality"}} = assigns) do
    findings = dq_findings(assigns.data_quality)
    ranked = Enum.sort_by(findings, &dq_rank(dq_severity_of(&1)))

    assigns =
      assign(assigns,
        findings: findings,
        first: List.first(ranked),
        top: Enum.take(ranked, 3),
        more: max(length(ranked) - 3, 0)
      )

    ~H"""
    <Widget.frame
      id={"dashboard-data-quality" <> @item.uid}
      item={@item}
      title={Widgets.title("data_quality")}
      action_href="/securities?holding=held"
      action_label={gettext("Check securities →")}
    >
      <:info>
        <%= gettext("Each set is counted over the held securities, by the rule the list its link opens applies; the catalogue's count follows where it differs. The ledger's checks count bookings.") %>
      </:info>
      <%!-- Sprint 32 L2 (board 07 ③): at L the findings' severities in
           words at the head's end, the most severe first — the word the
           rows' coloured dots stand for (UX-DR7: never colour alone). --%>
      <:switch :if={@item.size == "L" && Enum.any?(@findings, &(dq_severity_of(&1) != :note))}>
        <span class="widget-severity" data-role="data-quality-severity"><%= dq_severity_words(@findings) %></span>
      </:switch>
      <:shared>
        <p :if={is_nil(@data_quality)} class="section-skeleton" aria-busy="true" data-role="data-quality-skeleton"></p>
        <p :if={@data_quality && @findings == []} class="hint" data-role="data-quality-empty">
          <%= gettext("No open points.") %>
        </p>
        <%!-- Sprint 34 C2 (the content table's S): the count, and the most
             severe finding's short line, its link the list's; no list. --%>
        <Widget.short :if={@item.size in ["S", "M"] && @first} role="data-quality-count">
          <:figure>
            <%!-- The unit right after the count, no space between (the S34
                 closing act, design critic: a space at the figure's size
                 widened the gap to about 11 px), as „Abseits des Ziels“. --%>
            <Widget.figure size={:s}><%= length(@findings) %><:unit><%= ngettext("open point", "open points", length(@findings)) %></:unit></Widget.figure>
          </:figure>
          <:line :if={@item.size == "S"}>
            <a
              href={@first.href}
              class={"widget-findings__item is-" <> Atom.to_string(dq_severity_of(@first))}
              data-role={@first.role}
            ><%= @first.short %></a>
          </:line>
          <:line :if={@item.size == "M" && @more > 0}>
            <%!-- While the dashboard is edited, and in a preview, there is no
                 full size to lead to. --%>
            <.link :if={@item[:full_href]} patch={@item.full_href} data-role="data-quality-more"><%= more_in_full(@more) %></.link>
            <span :if={!@item[:full_href]} data-role="data-quality-more"><%= more_in_full(@more) %></span>
          </:line>
        </Widget.short>
        <%!-- Sprint 34 C3: the three most severe as counted lines, each
             linked to the list it opens, its severity in a word beside the
             dot, never by colour alone (UX-DR7); a line with no room is left out whole. --%>
        <ul
          :if={@item.size == "M" && @top != []}
          class="widget-mlist widget-findings"
          data-slot="body"
          data-role="data-quality-top"
        >
          <li :for={finding <- @top}>
            <a
              href={finding.href}
              class={"widget-findings__item is-" <> Atom.to_string(dq_severity_of(finding))}
              data-role={finding.role}
            ><span><span class="muted"><%= dq_severity_word(dq_severity_of(finding)) %>:</span> <%= finding.short %></span></a>
          </li>
        </ul>
      </:shared>
      <.data_quality_line :if={@item.size == "L" && @findings != []} data_quality={@data_quality} uid={@item.uid} />
    </Widget.frame>
    """
  end

  defp widget(%{item: %{kind: "due"}} = assigns) do
    # The dates an S or an M names (its figure, and at M the three after
    # it, two where a period's end stands under it), and how many more are due
    # after them, which the footer says.
    next = List.first(assigns.upcoming_events)

    shown =
      cond do
        assigns.item.size != "M" -> 1
        next && due_known(next.event) -> 3
        true -> 4
      end

    assigns =
      assign(assigns,
        next: next,
        after_next: assigns.upcoming_events |> Enum.drop(1) |> Enum.take(shown - 1),
        more: max(length(assigns.upcoming_events) - shown, 0)
      )

    ~H"""
    <%!-- #828 (ADR-0048, design pick D3-A): what is due. THE DEFAULT SCOPE
         IS THE WHOLE CATALOG, not the holdings — a row for a security with
         no position is marked and kept, never filtered away, because a
         calendar derived from the position list is exactly how a purchase
         candidate's reporting date became invisible (§2). --%>
    <Widget.frame
      id={"dashboard-upcoming" <> @item.uid}
      item={@item}
      title={Widgets.title("due")}
    >
      <%!-- Sprint 34 C2 and C3 (the content table's S and M): the footer
           says how many more are due after the dates the tile names, or,
           with none, the short basis (Sprint 32 L2); no screen lists the
           dates, so it links nowhere. --%>
      <:scope><%= if @more > 0 do %><span data-role="upcoming-more"><%= pngettext("dashboard widget", "+%{count} more", "+%{count} more", @more) %></span><% else %><span data-role="upcoming-basis-short"><%= gettext("Next %{days} days", days: upcoming_days()) %></span><% end %></:scope>
      <%!-- I1 (#1351, board ux-design-2026-11-01-sprint22/01-i1 ① ②):
           the set and the window stay as the basis line; the rule for a
           range or a month moves into the heading's ⓘ. --%>
      <:info>
        <%= gettext(
          "A date given as a range or a month counts as due when any day it could fall on is inside the horizon."
        ) %>
      </:info>
      <:info>
        <%= gettext(
          "Dated facts about any security in the catalog — held or not — falling in the next %{days} days.",
          days: upcoming_days()
        ) %>
      </:info>
      <:shared>
        <%!-- Sprint 31 D4: drawn when nothing is due, its quiet line in
             place of the list (a widget leaves no gap in the grid). --%>
        <p :if={@upcoming_events == []} class="hint">
          <span data-role="upcoming-empty"><%= gettext("Nothing due in the next %{days} days.", days: upcoming_days()) %></span>
          <%= gettext("Dates are recorded over the API or MCP.") %>
        </p>
        <%!-- Sprint 34 C2 and C3 (ADR-0062's amendment of 2026-12-03, point
             1; the content table's S and M): at every width the next date
             and its security, a security without a position marked (§2),
             at M its kind of event too; how many more is the footer's. --%>
        <Widget.short :if={@next} role="upcoming-next">
          <:figure>
            <Widget.figure size={:secondary} fit={due_figure(@next.event)}>
              <a href={"/securities/#{@next.event.security_id}?tab=events"} data-role="upcoming-next-link"><%= due_figure(@next.event) %></a>
              <:sub :if={due_known(@next.event)}><%= due_known(@next.event) %></:sub>
            </Widget.figure>
          </:figure>
          <:line>
            <span class="widget-short__name" data-name-slot><%= @next.security_name %></span><span
              :if={not @next.held}
              data-role="upcoming-unheld"
            > · <%= gettext("no position") %></span><span
              :if={@item.size == "M"}
              data-role="upcoming-kind"
            > · <%= SecurityEventLabel.kind(@next.event.kind) %></span>
          </:line>
        </Widget.short>
        <%!-- Sprint 34 C3 (the content table's M): the next three dates
             after it, each with its security; a date with no room is left
             out whole. --%>
        <ul :if={@after_next != []} class="widget-mlist widget-due" data-slot="body">
          <li :for={row <- @after_next}><.due_line row={row} /></li>
        </ul>
      </:shared>
    </Widget.frame>
    """
  end

  defp widget(%{item: %{kind: "off_target"}} = assigns) do
    report = Map.get(assigns.attention, assigns.item.scope)

    assigns =
      assign(assigns,
        report: report,
        # Without an active plan there is no target to be off: a count of 0
        # and „nichts umzuschichten“ would say something was checked.
        planned: match?(%{basis: %{plan_names: [_ | _]}}, report)
      )

    ~H"""
    <%!-- ADR-0022: the dashboard answers "does anything need me?". Drift
         alerts (ADR-0023 sign: positive = overweight) link straight into
         the Allocation & targets tab; the audit journal keeps the forensic
         detail that the old activity feed restated. #718 (UX-DR21 — a
         surface names what it aggregates): the card is named for its
         content, categories off their target weight, not for an urgency or
         the reaction it hopes to cause. --%>
    <Widget.frame
      id={"dashboard-attention" <> @item.uid}
      item={@item}
      title={Widgets.title("off_target")}
      scope_label={scope_label(@item, @views)}
      wide_slot="body"
    >
      <:info>
        <%= gettext("Drift is the actual weight minus the target weight of the active plan, per category of the steering tree; a category without a target is not listed.") %>
      </:info>
      <%!-- Say WHY these items surface (UAT fix round): the threshold rule,
           derived from the same threshold the filter uses. Since Sprint 32
           L2 (board 07 ① 2; I1's rule) the rule's sentence stands behind
           ⓘ; the body keeps the one short line of WHAT the drift is
           computed against (#673, {components.needs-attention-card}.basis-
           line): the view, the plan and the tree. --%>
      <%!-- Sprint 34 C3: at M the view, the plan and the tree behind ⓘ
           (its line names the plan); L draws them as its basis line. --%>
      <:info :if={@item.size == "L"}>
        <%= gettext("The bar is the actual weight, the stroke the target, the lighter part between them the drift. An amount with a plus is over the target.") %>
      </:info>
      <:info :if={@item.size == "M" && @report && @report.basis}>
        <span data-role="attention-basis"><%= basis_phrase(@report.basis) %></span>
      </:info>
      <:info>
        <span class="attention-rule" data-role="attention-explainer"><%= if @report && @report.basis && @report.basis.several_portfolios,
            do:
              gettext(
                "Categories ±%{pp} or more off their target weight, at every tree level, in every portfolio.",
                pp: threshold()
              ),
            else:
              gettext(
                "Categories ±%{pp} or more off their target weight, at every tree level.",
                pp: threshold()
              ) %></span>
      </:info>
      <:shared>
        <%!-- Names come raw from the async read; gettext runs here, at
             render time, where the user's locale is set. --%>
        <p
          :if={@item.size == "L" && @report && (@report.basis || @report.alerts != [])}
          class="hint"
          data-role="attention-basis-line"
          data-slot="line"
        >
          <span :if={@report && @report.basis} data-role="attention-basis"><%= basis_phrase(@report.basis) %></span>
        </p>
        <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1; the
             content table's S): at every width the count of the categories
             off target and the threshold it is over; the plan and the tree
             behind ⓘ and the link, the list M's (C1). --%>
        <Widget.short :if={@item.size in ["S", "M"] && @planned} role="off-target-count">
          <:figure>
            <Widget.figure size={:s}><%= @report.count %><:unit><%= ngettext("category", "categories", @report.count) %></:unit></Widget.figure>
          </:figure>
          <:line><span data-role="off-target-beyond"><%= gettext("beyond ±%{pp}", pp: threshold()) %></span><span
              :if={@item.size == "M" && @report.basis}
              data-role="off-target-plan"
            > · <%= plan_phrase(@report.basis) %></span></:line>
        </Widget.short>
        <%!-- Sprint 34 C3 (the content table's M): the drift report's
             three worst, each its name and its drift in pp; a row with no
             room is left out whole. --%>
        <ul
          :if={@item.size == "M" && @report && @report.alerts != []}
          class="widget-mlist"
          data-slot="body"
          data-role="off-target-top"
        >
          <li :for={alert <- Enum.take(@report.alerts, 3)}>
            <a href={allocation_href(@item)} data-role="drift-alert" class="widget-mlist__row">
              <span class="widget-mlist__name" data-name-slot><%= alert.name %></span>
              <span class="num"><%= Format.signed_points(alert.drift_weight) %></span>
            </a>
          </li>
        </ul>
        <%!-- #723: the drift report is a sub-second figure — the block
             skeleton (UX-DR20) carries the wait without the cue, which at
             that latency only registers as flicker. --%>
        <p
          :if={is_nil(@report)}
          class="section-skeleton"
          aria-busy="true"
          data-role="attention-skeleton"
        >
        </p>
        <%!-- The body's slot, so on the grid it stands under the basis
             line, not over it (the S39 closing act). --%>
        <p
          :if={@item.size == "L" && @planned && @report.alerts == []}
          class="hint"
          data-role="all-clear"
          data-slot="body"
        >
          <%= gettext("All targets within ±%{pp} — nothing needs rebalancing.", pp: threshold()) %>
        </p>
        <Missing.note
          :if={@report && not @planned}
          role="off-target-missing"
          ways={[Missing.targets(@report.edit_href)]}
          data-slot="body"
        >
          <%= gettext("No target weights set yet.") %>
        </Missing.note>
      </:shared>
      <%!-- Each category's weight against its target, the drift between the
           two lighter, as „Allokation und Drift“ draws it (board
           ux-design-2027-01-01-sprint46/03 ⑥): what is over its target has a
           plus, in points and in money. --%>
      <Figures.measured
        :if={@item.size == "L" && @report && @report.alerts != []}
        id={"dashboard-attention" <> @item.uid <> "-list"}
        label={Widgets.title("off_target")}
        name_label={gettext("Category")}
        rows={@report.alerts}
        row_id={& &1.id}
      >
        <:name :let={alert}>
          <a href={allocation_href(@item)} data-role="drift-alert" class="measured__link" title={alert.name}><%= alert.name %></a>
        </:name>
        <:figure :let={alert} label={Format.head(gettext("Drift"), :points)}>
          <%= Format.signed_percent(alert.drift_weight) %>
        </:figure>
        <%!-- Each portfolio has its own currency: the head names it where the
             listed ones have one, and each amount its own where not. --%>
        <:figure :let={alert} label={drift_head(@report.alerts)} quiet>
          <Figures.whole_amount value={alert.drift_value} signed /><%= if not one_currency?(@report.alerts), do: " " <> alert.base_currency %>
        </:figure>
        <:bar :let={alert}>
          <Figures.target_bar
            value={alert.actual}
            target={alert.target}
            scale={drift_scale(@report.alerts)}
            difference
            title={gettext("Actual %{actual}, target %{target}",
              actual: Format.percentage(alert.actual),
              target: Format.percentage(alert.target)
            )}
          />
        </:bar>
      </Figures.measured>
      <:foot :if={@item.size == "L" && @report && @report.count > length(@report.alerts)}>
        <span data-role="off-target-more"><%= ngettext(
          "%{count} more in the list",
          "%{count} more in the list",
          @report.count - length(@report.alerts)
        ) %></span>
      </:foot>
    </Widget.frame>
    """
  end

  defp widget(%{item: %{kind: "movers"}} = assigns) do
    window = movers_window(assigns.item)

    assigns =
      assign(assigns, card: Map.get(assigns.movers, {assigns.item.scope, window}), window: window)

    ~H"""
    <%!-- Sprint 30 T3 (ADR-0061 §9; board 04, A): which names moved the
         scope the widget names. --%>
    <MoversCard.card
      item={@item}
      window={@window}
      card={@card}
      privacy_mode={@privacy_mode}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "bitcoin_cycle"}} = assigns) do
    ~H"""
    <CycleWidget.widget item={@item} views={@cycle_views} closes={@cycle_closes} href={&cycle_href/1} />
    """
  end

  defp widget(%{item: %{kind: "sale_review"}} = assigns) do
    ~H"""
    <.closed_trades_card card={if @has_sells, do: @closed_trades, else: :none} item={@item} />
    """
  end

  # --- S31 D4 begin ---
  # The four kinds Sprint 31's D4 draws (ADR-0062 §12), each in its own
  # module under `PortfolixirWeb.Dashboard.Widgets`.
  # --- S32 W1 begin ---
  # „Performance“ at „Zeile“: the whole section (Sprint 32 W1).
  defp widget(%{item: %{kind: "performance", size: "row"} = item} = assigns) do
    state = view_state(assigns, item)

    assigns =
      assign(assigns,
        state: state,
        choice: stack_choice(assigns, item),
        card: Map.get(assigns.sections, section_key(%{item | period: assigns.period}, assigns)),
        last: Map.get(assigns.superseded, {item.scope, assigns.period}),
        action: (assigns.board && assigns.board[:path]) || "/",
        kept: benchmark_kept(assigns.page_address),
        keep: not assigns.editing and view_to_keep?(assigns, item),
        said: assigns.view_kept == {Widget.full_key(item), state}
      )

    ~H"""
    <PerformanceSection.widget
      item={@item}
      period={@period}
      card={@card}
      superseded={@last}
      state={@state}
      choice={@choice}
      trees={@stack_trees}
      action={@action}
      kept={@kept}
      keep={@keep}
      said={@said}
      scope_label={scope_label(@item, @views)}
      view_name={scope_name(@item.scope, @views)}
    />
    """
  end

  # --- S32 W1 end ---

  defp widget(%{item: %{kind: "performance"} = item} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.performance, {item.scope, assigns.period}),
        bands: Map.get(assigns.performance_bands, {item.scope, assigns.period})
      )

    ~H"""
    <PerformanceWidget.widget
      item={@item}
      period={@period}
      card={@card}
      bands={@bands}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "allocation_drift"} = item} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.allocation_drift, item.scope),
        open: Map.get(assigns.allocation_drift_open, item.uid, [])
      )

    ~H"""
    <AllocationDriftWidget.widget
      item={@item}
      card={@card}
      open={@open}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "snapshots"}} = assigns) do
    ~H"""
    <SnapshotsWidget.widget item={@item} card={@snapshots} />
    """
  end

  # --- S31 D4 end ---

  # --- S32 S5 begin ---
  defp widget(%{item: %{kind: "distance_to_high"} = item} = assigns) do
    assigns = assign(assigns, :card, Map.get(assigns.distance_to_high, item.scope))

    ~H"""
    <DistanceToHighWidget.widget item={@item} card={@card} scope_label={scope_label(@item, @views)} />
    """
  end

  defp widget(%{item: %{kind: "crash_chart"}} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.crash_chart, assigns.period),
        fall: assigns.crash_falls[Widget.full_key(assigns.item)]
      )

    ~H"""
    <CrashChartWidget.widget item={@item} card={@card} depth={@crash_depth} fall={@fall} />
    """
  end

  # --- S32 S5 end ---

  defp widget(%{item: %{kind: "dips"} = item} = assigns) do
    {card, busy} = dips_card(assigns, item)
    view = view_state(assigns, item)

    assigns =
      assign(assigns,
        card: card,
        busy: busy,
        view: view,
        pick: dips_pick(assigns, item),
        keep: not assigns.editing and view_to_keep?(assigns, item),
        said: assigns.view_kept == {Widget.full_key(item), view}
      )

    ~H"""
    <DipsWidget.widget
      item={@item}
      card={@card}
      busy={@busy}
      view={@view}
      pick={@pick}
      keep={@keep}
      said={@said}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  # --- S32 W2 begin ---
  # The section widgets of „Allokation & Ziele“ (Sprint 32 W2), each drawn
  # by its module.
  defp widget(%{item: %{kind: "allocation"} = item} = assigns) do
    state = allocation_state(assigns, item)

    assigns =
      assign(assigns,
        state: state,
        card: Map.get(assigns.allocations, {item.scope, state.classification_id})
      )

    ~H"""
    <AllocationWidget.widget
      item={@item}
      card={@card}
      state={@state}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  # --- S32 W2 end ---

  # --- S32 W3 begin ---
  # The section widgets of the page „Snapshots“ (Sprint 32 W3), each
  # drawn by the module the page draws its section with.
  defp widget(%{item: %{kind: "snapshot_comparison"}} = assigns) do
    assigns =
      assign(assigns, :card, Map.get(assigns.snapshot_comparisons, assigns.snapshot_selected))

    ~H"""
    <SnapshotComparisonWidget.widget item={@item} card={@card} />
    """
  end

  defp widget(%{item: %{kind: "snapshot_list"}} = assigns) do
    card = Map.get(assigns.snapshot_lists, :once)

    assigns =
      assign(assigns,
        card: card,
        selected_id: compared_snapshot(assigns, card)
      )

    ~H"""
    <SnapshotListWidget.widget item={@item} card={@card} selected_id={@selected_id} />
    """
  end

  # --- S32 W3 end ---

  # --- S42 P1 begin ---
  # The section widgets of the page „Prognosen“ (Sprint 42 P1), each
  # drawn by the module the page draws its section with, under its own
  # filters.
  defp widget(%{item: %{kind: "prediction_calibration"} = item} = assigns) do
    filters = prediction_filters(assigns, item)
    {card, reading?} = prediction_card(assigns, item, filters)
    assigns = assign(assigns, filters: filters, card: card, reading: reading?)

    ~H"""
    <PredictionCalibrationWidget.widget item={@item} card={@card} filters={@filters} reading={@reading} />
    """
  end

  defp widget(%{item: %{kind: "prediction_list"} = item} = assigns) do
    filters = prediction_filters(assigns, item)
    {card, reading?} = prediction_card(assigns, item, filters)
    assigns = assign(assigns, filters: filters, card: card, reading: reading?)

    ~H"""
    <PredictionListWidget.widget item={@item} card={@card} filters={@filters} reading={@reading} />
    """
  end

  # --- S42 P1 end ---

  # --- S32 W4 begin ---
  # The section widgets of the page „Risiko“ (Sprint 32 W4), each
  # drawn by the module the page draws its section with.
  # --- S42 T1 begin ---
  # The section of the tab „Steuern“ (Sprint 42 T1), drawn by the module
  # the page draws its section with, under its own taxpayer and year.
  defp widget(%{item: %{kind: "tax_budget"} = item} = assigns) do
    scope = tax_scope(assigns, item)
    assigns = assign(assigns, scope: scope, card: scope && Map.get(assigns.tax_budgets, scope))

    ~H"""
    <TaxBudgetWidget.widget
      :if={@scope}
      item={@item}
      key={tax_key(@item)}
      scope={@scope}
      card={@card}
      kept={@tax_switches[tax_key(@item)]}
    />
    """
  end

  # --- S42 T2 ---
  defp widget(%{item: %{kind: "tax_statements"} = item} = assigns) do
    scope = tax_scope(assigns, item)

    assigns =
      assign(assigns, scope: scope, card: scope && Map.get(assigns.tax_statements, scope))

    ~H"""
    <TaxStatementsWidget.widget
      :if={@scope}
      item={@item}
      key={tax_key(@item)}
      scope={@scope}
      card={@card}
      kept={@tax_switches[tax_key(@item)]}
    />
    """
  end

  # --- S42 T1 end ---

  # --- S45 C begin ---
  # The sections of „Cashflow“ (Sprint 45 C), each in its own module.
  defp widget(%{item: %{kind: kind} = item} = assigns) when kind in @cashflow_kinds do
    key = Widget.full_key(item)

    assigns =
      assign(assigns,
        card: assigns.cashflow[kind],
        open: assigns.cashflow_open[key],
        all?: MapSet.member?(assigns.cashflow_all, key)
      )

    ~H"""
    <IncomeWidget.widget :if={@item.kind == "income"} item={@item} card={@card} open={@open} all?={@all?} />
    <ExternalFlowsWidget.widget :if={@item.kind == "external_flows"} item={@item} card={@card} open={@open} />
    <CostsWidget.widget :if={@item.kind == "costs"} item={@item} card={@card} open={@open} />
    <RealizedGainsWidget.widget :if={@item.kind == "realized_gains"} item={@item} card={@card} open={@open} all?={@all?} />
    """
  end

  defp widget(%{item: %{kind: "sale_hindsight"} = item} = assigns) do
    key = Widget.full_key(item)
    {card, reading?} = hindsight_card(assigns, item)

    assigns =
      assign(assigns,
        card: card,
        reading: reading?,
        mode: SaleHindsightSection.mode(Map.get(assigns.hindsight, key, %{})),
        all?: MapSet.member?(assigns.cashflow_all, key)
      )

    ~H"""
    <SaleHindsightWidget.widget item={@item} card={@card} mode={@mode} reading={@reading} all?={@all?} />
    """
  end

  # --- S45 C end ---

  defp widget(%{item: %{kind: "own_rules"} = item} = assigns) do
    assigns = assign(assigns, :card, Map.get(assigns.own_rules, item.scope))

    ~H"""
    <OwnRulesWidget.widget item={@item} card={@card} scope_label={scope_label(@item, @views)} />
    """
  end

  defp widget(%{item: %{kind: "crash_section"}} = assigns) do
    assigns =
      assign(
        assigns,
        :portfolio,
        if(assigns.risk_portfolio == :unread, do: nil, else: assigns.risk_portfolio)
      )

    ~H"""
    <CrashWindowsWidget.widget
      item={@item}
      portfolio={@portfolio}
      scope_label={scope_label(@item, @views)}
      choice={Map.get(@crash_sections, CrashWindowsWidget.dom_id(@item), %{})}
    />
    """
  end

  defp widget(%{item: %{kind: kind} = item} = assigns) when kind in @lens_kinds do
    assigns = assign(assigns, :card, Map.get(assigns.risk_lenses, item.scope))

    ~H"""
    <RiskLensWidget.key_figures_widget
      :if={@item.kind == "key_figures"}
      item={@item}
      card={@card}
      scope_label={scope_label(@item, @views)}
    />
    <RiskLensWidget.top_holdings_widget
      :if={@item.kind == "top_holdings"}
      item={@item}
      card={@card}
      scope_label={scope_label(@item, @views)}
    />
    <RiskLensWidget.concentration_widget
      :if={@item.kind == "concentration"}
      item={@item}
      card={@card}
      scope_label={scope_label(@item, @views)}
    />
    <RiskLensWidget.asset_class_limits_widget
      :if={@item.kind == "asset_class_limits"}
      item={@item}
      card={@card}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  # --- S32 W4 end ---

  # --- S32 W1 begin ---
  # The section widgets of „Bestände“ (Sprint 32 W1), each drawn by its
  # module.
  defp widget(%{item: %{kind: "wealth_key_figures"} = item} = assigns) do
    view = view_state(assigns, item)

    assigns =
      assign(assigns,
        card: Map.get(assigns.sections, {item.kind, item.scope, assigns.period}),
        form: Map.get(view, :form, "full"),
        keep: not assigns.editing and view_to_keep?(assigns, item),
        said: assigns.view_kept == {Widget.full_key(item), view}
      )

    ~H"""
    <KeyFiguresWidget.widget
      item={@item}
      period={@period}
      card={@card}
      form={@form}
      keep={@keep}
      said={@said}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "data_notes"} = item} = assigns) do
    assigns = assign(assigns, :card, Map.get(assigns.sections, {item.kind, item.scope, nil}))

    ~H"""
    <DataNotesWidget.widget item={@item} card={@card} scope_label={scope_label(@item, @views)} />
    """
  end

  defp widget(%{item: %{kind: "contribution"} = item} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.sections, {item.kind, item.scope, assigns.period}),
        show_all?: MapSet.member?(assigns.contribution_open, item.uid)
      )

    ~H"""
    <ContributionWidget.widget
      item={@item}
      period={@period}
      card={@card}
      show_all?={@show_all?}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "monthly_returns"} = item} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.sections, {item.kind, item.scope, nil}),
        unit: tile_choice(assigns, item)
      )

    ~H"""
    <MonthlyReturnsWidget.widget item={@item} card={@card} unit={@unit} scope_label={scope_label(@item, @views)} />
    """
  end

  defp widget(%{item: %{kind: "trading_activity"} = item} = assigns) do
    assigns =
      assign(assigns,
        card: Map.get(assigns.sections, {item.kind, item.scope, assigns.period}),
        shown: tile_choice(assigns, item)
      )

    ~H"""
    <TradingActivityWidget.widget item={@item} card={@card} shown={@shown} scope_label={scope_label(@item, @views)} />
    """
  end

  defp widget(%{item: %{kind: "positions"} = item} = assigns) do
    assigns = assign(assigns, :card, Map.get(assigns.sections, {item.kind, item.scope, nil}))

    ~H"""
    <PositionsWidget.widget
      item={@item}
      card={@card}
      columns={@holdings_columns}
      picker_open?={@column_picker_open?}
      scope_label={scope_label(@item, @views)}
    />
    """
  end

  defp widget(%{item: %{kind: "cash_accounts"} = item} = assigns) do
    assigns = assign(assigns, :card, Map.get(assigns.sections, {item.kind, item.scope, nil}))

    ~H"""
    <CashAccountsWidget.widget item={@item} card={@card} scope_label={scope_label(@item, @views)} />
    """
  end

  # --- S32 W1 end ---

  # --- S32 W3 begin ---
  # The snapshot marked „Im Vergleich“: the one picked, else the newest,
  # which the comparison reads until one is picked.
  defp compared_snapshot(%{snapshot_selected: id}, %{snapshots: snapshots})
       when is_integer(id) do
    if Enum.any?(snapshots, &(&1.id == id)), do: id, else: newest_id(snapshots)
  end

  defp compared_snapshot(_assigns, %{snapshots: snapshots}), do: newest_id(snapshots)
  defp compared_snapshot(_assigns, _card), do: nil

  defp newest_id([newest | _older]), do: newest.id
  defp newest_id([]), do: nil

  # --- S32 W3 end ---

  # The next date as the tile's figure: of a period its first day, whose last
  # stands under it (`due_known/1`); a smallest tile has no room for both in a line.
  defp due_figure(%{timing: :window, date: from}), do: Format.date(from)
  defp due_figure(event), do: SecurityEventLabel.date(event)

  # What stands under it: a period's last day, and of an estimate that it is one.
  defp due_known(%{timing: :window, date_end: to}),
    do: gettext("until %{date}", date: Format.date(to))

  defp due_known(%{timing: :estimated}), do: SecurityEventLabel.timing(:estimated)
  defp due_known(_event), do: nil

  attr(:row, :map, required: true)

  # One upcoming date at S: the date, then the security's name, cut with an
  # ellipsis; the kind and whether it is held name the link for a screen
  # reader and in its tooltip.
  defp due_line(assigns) do
    assigns =
      assign(
        assigns,
        :about,
        Enum.join(
          [assigns.row.security_name, SecurityEventLabel.kind(assigns.row.event.kind)] ++
            if(assigns.row.event.timing == :exact,
              do: [],
              else: [SecurityEventLabel.timing(assigns.row.event.timing)]
            ) ++
            if(assigns.row.held, do: [], else: [gettext("no position")]),
          " · "
        )
      )

    ~H"""
    <a
      href={"/securities/#{@row.event.security_id}?tab=events"}
      data-role="upcoming-event"
      class="widget-due__line"
      title={@about}
      aria-label={SecurityEventLabel.date(@row.event) <> " · " <> @about}
    >
      <span class="num"><%= SecurityEventLabel.date(@row.event) %></span>
      <span class="widget-due__name" data-name-slot><%= @row.security_name %></span>
      <span :if={@row.event.timing == :estimated} class="widget-due__unheld"><%= SecurityEventLabel.timing(:estimated) %></span>
      <span
        :if={not @row.held}
        class="widget-due__unheld"
        data-role="upcoming-unheld"
        title={gettext("no position")}
      ><span aria-hidden="true">○</span></span>
    </a>
    """
  end

  attr(:stale, :any, required: true)
  attr(:error, :any, required: true)

  # #1081 (D-3, board 01 pick J1 A): the value while its read runs. Since
  # Sprint 38 K2 every size draws the landed total in its slots
  # (`total_figure/1`), so this draws only the pending states.
  defp wealth_value(assigns) do
    ~H"""
    <%!-- Pending with a prior value (UX-DR20, owner pick P2): the last
         known value stays in place, dimmed, with a real-text staleness
         marker BEFORE the digits and the recomputing cue beneath. The
         slot carries aria-busy and sits in no live region. --%>
    <article
      :if={@stale && is_nil(@error)}
      class="stat"
      data-role="overview-stale"
    >
      <span><%= gettext("year to date") %></span>
      <strong class="value-slot-stale" aria-busy="true">
        <span class="visually-hidden"><%= gettext("Last known value —") %></span>
        <span class="stale-value"><%= Format.signed_percentage(@stale.ttwror) %></span>
      </strong>
      <small data-role="stale-ttwror" class="recomputing-cue">
        <span class="spinner"></span>
        <%= ngettext(
          "Last known: %{ttwror} year to date — one booking through %{last}, as of %{date}. Recomputing.",
          "Last known: %{ttwror} year to date — %{count} bookings through %{last}, as of %{date}. Recomputing.",
          @stale.basis.booking_count,
          ttwror: Format.signed_percentage(@stale.ttwror),
          last: Format.date(@stale.basis.last_booking_date),
          date: Format.date(@stale.as_of)
        ) %>
      </small>
    </article>
    <article
      :if={!@stale && is_nil(@error)}
      class="stat"
      aria-busy="true"
      data-role="overview-skeleton"
    >
      <strong><span class="value-skeleton" aria-hidden="true"></span></strong>
      <small class="recomputing-cue">
        <span class="spinner"></span> <%= gettext("computing") %>
      </small>
    </article>
    """
  end

  attr(:card, :map, required: true)
  attr(:uid, :string, required: true)
  attr(:href, :string, required: true)
  attr(:size, :atom, required: true, doc: "`:secondary` at S and M, `:m` at L")

  # The total as the figure (Sprint 31 closing act, DS2; board 02 ①): the
  # widget draws it itself, no card in the card — the total with its
  # currency, a link to „Bestände“ named with the card's scope. At S and M the
  # secondary 24 px (Sprint 34 C2), at L the 34 px hero (Sprint 32 L2,
  # board 07 ① 4, 5), each in the figure's slot since Sprint 38 K2.
  defp total_figure(assigns) do
    ~H"""
    <a id={"dashboard-wealth-card" <> @uid} href={@href} class="widget-total">
      <span class="visually-hidden"><%= @card.name || gettext("Everything") %></span>
      <Widget.figure
        size={@size}
        value_class="widget-total__figure"
        fit={Format.whole_money(@card.valuation.total_with_cash)}
      >
        <span data-role="total-digits"><Figures.whole_amount value={@card.valuation.total_with_cash} /></span>
        <:unit><span class="value-suffix"><%= @card.valuation.base_currency %></span></:unit>
      </Widget.figure>
    </a>
    """
  end

  attr(:uid, :string, required: true)
  attr(:read, :any, required: true, doc: "the item's period's performance read")

  # „Gesamtwert“ L's body (Sprint 38 K2; board 03 „Verlauf und Wert“): the
  # value's course over the item's period on the shared plot, its axis an
  # amount's, filling the body. The points are the performance read's
  # daily value (`GET /api/v1/performance?series=true`), so its last point
  # is the read's end value. While the read runs the body holds its place;
  # with fewer than two days it says so in one quiet line, never an empty
  # plot (the plan's D-4).
  defp total_course(assigns) do
    ~H"""
    <div class="widget-course" data-slot="body" data-role="total-course">
      <%= cond do %>
        <% is_nil(@read) -> %>
          <p class="section-skeleton" aria-busy="true"></p>
        <% @read == :error -> %>
          <p class="hint"><%= gettext("Computation failed. Reload retries.") %></p>
        <% length(@read.result.series) < 2 -> %>
          <Line.too_few_days count={length(@read.result.series)} role="total-one-day" />
        <% true -> %>
          <ChartPlot.course
            id={"dashboard-wealth-course" <> @uid}
            label={Line.label(@read.result.series, @read.result.base_currency)}
            points={Line.thin(@read.result.series)}
            unit={{:money, @read.result.base_currency}}
            role="total-course-plot"
          />
      <% end %>
    </div>
    """
  end

  attr(:card, :map, required: true)

  attr(:change, :any,
    required: true,
    doc: "`{read, period}`, the item's period's performance read"
  )

  # „Gesamtwert“ M's companions (Sprint 34 C4; the content table's M, the
  # old Overview strip's cells): the period's result, the performance
  # read's `result` (end value less start value less net flows); its
  # money-weighted return, the IRR or under a year the period's MWR, by
  # the function „Kennzahlen“ and its „Zeile“ use; both as `GET
  # /api/v1/performance` answers them for the item's period. Then the cash
  # quote, the valuation read's (`GET /api/v1/valuation`). Each cell
  # holds its place while its read runs. Three equal columns (the board of
  # Sprint 46, rule 7); the result is in the currency of the total above it.
  defp total_value_companions(%{change: {read, period}} = assigns) do
    assigns = assign(assigns, read: read, label: Widget.period_label(period))

    ~H"""
    <Figures.key_figures label={Widgets.title("total_value")}>
      <:figure label={gettext("Result · %{period}", period: @label)} role="total-result">
        <%= if is_map(@read) do %>
          <Figures.whole_amount value={period_result(@read.result)} signed tone />
        <% else %>
          <.pending_figure read={@read} />
        <% end %>
      </:figure>
      <:figure
        label={money_weighted_label(@read) <> " · " <> @label}
        role="total-irr"
        line={is_map(@read) && KeyFiguresWidget.no_rate(@read.result)}
      >
        <%= if is_map(@read) do %>
          <span class={sign_class(KeyFiguresWidget.money_weighted_value(@read.result))}><%= Format.signed_percentage(KeyFiguresWidget.money_weighted_value(@read.result)) %></span>
        <% else %>
          <.pending_figure read={@read} />
        <% end %>
      </:figure>
      <:figure label={gettext("Cash quote")} role="total-cash-quote">
        <%= Format.percentage(@card.valuation.cash_quote) %>
      </:figure>
    </Figures.key_figures>
    """
  end

  defp money_weighted_label(read) when is_map(read),
    do: KeyFiguresWidget.money_weighted_label(read.result)

  defp money_weighted_label(_read), do: KeyFiguresWidget.money_weighted_label(nil)

  attr(:read, :any, required: true)

  # A figure's slot while its read runs, a dash when it failed.
  defp pending_figure(assigns) do
    ~H"""
    <span :if={is_nil(@read)} class="value-skeleton" aria-hidden="true"></span>
    <span :if={@read == :error}>—</span>
    """
  end

  # The period's result as the performance read answers it, its `result`
  # (end value less start value less net external flows), which
  # `Performance.summarise/2` owns (S40 P2, #1604).
  defp period_result(result), do: result.result

  attr(:change, :any, required: true)

  # Sprint 31 D4 (board ①; ADR-0062 §5): the total's change at S, the
  # period's TTWROR as `GET /api/v1/performance` answers it for the
  # dashboard's period, labelled with the period; the figure's slot is
  # held while the read runs.
  defp period_change(%{change: {read, period}} = assigns) do
    assigns = assign(assigns, read: read, label: Widget.period_label(period))

    ~H"""
    <small data-role="card-period-change">
      <.change_figure read={@read} />
      <%= gettext("TTWROR · %{period}", period: @label) %>
    </small>
    """
  end

  attr(:read, :any, required: true)

  # The period's TTWROR, signed and coloured; its slot held while the read
  # runs, a dash when it failed. Public for the table of its signs
  # (test/portfolixir_web/live/dashboard_live_components_test.exs).
  @doc false
  def change_figure(assigns) do
    ~H"""
    <%= if is_map(@read) do %>
      <span class={sign_class(@read.result.ttwror)}><%= Format.signed_percentage(@read.result.ttwror) %></span>
    <% else %>
      <span :if={is_nil(@read)} class="value-skeleton" aria-hidden="true"></span>
      <span :if={@read == :error}>—</span>
    <% end %>
    """
  end

  attr(:data_quality, :map, required: true)
  attr(:uid, :string, required: true)

  # Data quality (UX-DR2, decided 2026-07-12, adopted 2026-08-05): drawn
  # only when a count is non-zero, no green all-clear badge, each count
  # linking to the securities list PRE-FILTERED to the offending set (#561,
  # unblocked by #651). role="status" sits on the region so the async
  # arrival announces once.
  defp data_quality_line(assigns) do
    ~H"""
    <%!-- Sprint 32 L2 (board ux-design-2026-11-25-sprint32/07 ① 3; ③):
         at L the findings are a list, as S draws them, each its own row
         with its severity dot — the counted sentence, the link to the list
         it opens; what it does to the total on a muted line under it —
         instead of one red paragraph of links. --%>
    <div role="status">
      <ul id={"dashboard-dq-line" <> @uid} class="widget-findings widget-findings--full" data-role="data-quality-line">
        <li
          :for={finding <- dq_findings(@data_quality)}
          class={"widget-findings__row widget-findings__item is-" <> Atom.to_string(dq_severity_of(finding))}
        >
          <span class="widget-findings__text"><span class="visually-hidden"><%= dq_severity_word(dq_severity_of(finding)) %>: </span><a href={finding.href} data-role={finding.role}><%= finding.text %></a><%!-- Issue 1417 (board ux-design-2026-11-12-sprint29/04 ② A):
               the count is the held securities'; the catalogue's stands
               after it in parentheses, as its own link, only where the two
               differ. --%><span :if={finding[:catalog]} class="dq-catalog" data-catalog-of={finding.role}> (<a href={finding.catalog.href}><%= ngettext("%{count} in the catalog", "%{count} in the catalog", finding.catalog.count) %></a>)</span></span>
          <%!-- #1121 (board 01 ③, pick N3 A): a finding in the total says
               what it does to the total above, outside its link, so the
               link still names the list it opens. Keyed by
               `data-effect-of`, so the `data-role`s stay one per
               finding. --%>
          <span :if={finding[:effect]} class="widget-findings__effect" data-effect-of={finding.role}><%= finding.effect %></span>
        </li>
      </ul>
    </div>
    """
  end

  attr(:card, :any, required: true)
  attr(:item, :map, required: true)

  # #984 (board G1, pick A; UX-DR2 amended 2026-10-01 with a fifth block):
  # "was the trade worth it", answered where the owner lands. The newest
  # five closed trades — results, not activity: ADR-0022 §7 dropped the raw
  # recent-activity feed, and a sale is listed here for what it realised,
  # never as a booking. The card covers every depot whatever the view, as
  # the realized report does, and its basis line says so. Since
  # Sprint 31 D3 the widget „Verkaufsrückblick“ (ADR-0062 §12): the same
  # read, in the widget's frame, its link to every trade in the footer.
  #
  # States: pending — the block skeleton (UX-DR20), no cue, the list is a
  # sub-second read; populated; a sale the rates cannot convert named in an
  # attention note (UX-DR25), pointing to where the rates are fetched; absent
  # with no closed trade and no exclusion, like "Due" without a date. A sell
  # with no matched buy is no trade, so it is not missing from the five; the
  # section „Trades“ names it where the totals are read.
  defp closed_trades_card(%{card: %{trades: [], excluded: %{count: 0}}} = assigns),
    do: closed_trades_card(%{assigns | card: :none})

  defp closed_trades_card(assigns) do
    assigns = assign(assigns, :ready, is_map(assigns.card))

    ~H"""
    <Widget.frame
      id={"dashboard-trades" <> @item.uid}
      item={@item}
      title={Widgets.title("sale_review")}
      scope_label={gettext("Every depot, whatever the view")}
    >
      <%!-- I1 (#1351, board 01 ① ②): the p. a. rule in the heading's ⓘ;
           the set, the currency and the depots stay as the basis line. --%>
      <:info>
        <%= gettext("p. a. only from 365 days of holding and only where a rate solves the flows") %>
      </:info>
      <%!-- Sprint 32 L2 (board 07 ① 2; I1's rule): the list's basis
           behind ⓘ, the list where the widget starts. --%>
      <:info :if={@ready && @card.trades != []}>
        <%!-- Counts what the card shows: five at most (closing act γ n3).
             #1171 (board 01 ⑤): both limits of p. a. (DESIGN.md → The
             list's basis line). --%>
        <span data-role="trades-card-basis"><%= ngettext(
          "The most recently closed · result in %{currency} · FIFO across every depot, whatever the view",
          "The %{count} most recently closed · result in %{currency} · FIFO across every depot, whatever the view",
          length(@card.trades),
          currency: @card.base_currency
        ) %></span>
      </:info>
      <%!-- Sprint 32 L2 (board 07 ① 3; ③): what the list leaves out is
           the footer's first line, drawn as a line, never a box above the
           list. --%>
      <:foot :if={@ready}>
        <.trades_excluded card={@card} uid={@item.uid} brief={@item.size == "L"} />
      </:foot>
      <:shared>
        <p
          :if={is_nil(@card)}
          class="section-skeleton"
          aria-busy="true"
          data-role="trades-card-skeleton"
        >
        </p>
        <%!-- Sprint 31 D4: drawn with no closed trade, its quiet line in
             place of the list (a widget leaves no gap in the grid). --%>
        <Missing.note :if={@card == :none} role="trades-card-empty" ways={[Missing.booking()]}>
          <%= gettext("No closed sales booked yet.") %>
        </Missing.note>
        <AppShell.data_note
          :if={@card == :error}
          severity={:problem}
          id={"trades-card-error" <> @item.uid}
          data-role="trades-card-error"
          clamp
        >
          <%= gettext("Couldn't load the closed trades.") %>
        </AppShell.data_note>
      </:shared>
      <%= if @ready do %>
      <.sale_review_list :if={@card.trades != []} trades={@card.trades} currency={@card.base_currency} />
      <% end %>
    </Widget.frame>
    """
  end

  attr(:trades, :list, required: true)
  attr(:currency, :string, required: true)

  # Each trade a link to its security's trades: the name over the day of the
  # sale and the days held, then its figures in columns whose head has the units
  # and „p. a.“ (Sprint 46 G3; DESIGN.md → Figures: one set of rules). On a
  # phone the name takes a line of its own over them.
  defp sale_review_list(assigns) do
    gain = pgettext("realized result", "Gain")

    assigns =
      assign(assigns,
        money: gain <> " " <> assigns.currency,
        percent: Format.head(gain, :percent),
        annual: Format.head(gettext("p. a."), :percent)
      )

    ~H"""
    <div class="sale-review">
      <div class="sale-review__grid">
        <div class="sale-review__head" data-role="sale-review-head" aria-hidden="true">
          <span><%= gettext("Security") %></span>
          <span class="num"><%= @money %></span>
          <span class="num"><%= @percent %></span>
          <span class="num"><%= @annual %></span>
        </div>
        <ul class="attention-list">
          <li :for={trade <- @trades}>
            <a href={"/securities/#{trade.security_id}?tab=trades"} class="attention-item" data-role="closed-trade">
              <span class="attention-name">
                <span class="sale-review__name" title={trade.security_name}><span data-name-slot><%= trade.security_name %></span><SecurityNames.twin_id tag={trade.twin_id} /></span>
                <small class="attention-item__sub" data-figures="words"><span><%= gettext("sold %{date}", date: Format.date(trade.close_date)) <> " · " <> ngettext(
                  "%{days} day",
                  "%{days} days",
                  trade.holding_period_days,
                  days: Format.count(trade.holding_period_days)
                ) %></span><%!-- #1142: a trade on no cost has no return and says so in
                     words, where „0,0 %“ read as a flat trade. --%><%= if is_nil(trade.realized_pnl_pct) do %> <span data-role="return-absent"><%= gettext("no cost basis") %></span><% end %></small>
              </span>
              <.sale_figure label={@money} sign={Format.displayed_sign(trade.realized_base, 0)}>
                <Figures.whole_amount value={trade.realized_base} signed />
              </.sale_figure>
              <.sale_figure label={@percent} sign={Format.displayed_percent_sign(trade.realized_pnl_pct)}>
                <RealizedGainsWidget.gain_percent trade={trade} />
              </.sale_figure>
              <.sale_figure label={@annual} sign={Format.displayed_percent_sign(trade.annualized_return)}>
                <RealizedGainsWidget.annual_return trade={trade} />
              </.sale_figure>
            </a>
          </li>
        </ul>
      </div>
    </div>
    """
  end

  attr(:label, :string,
    required: true,
    doc: "its column's head, which a screen reader hears here"
  )

  attr(:sign, :atom, required: true)
  slot(:inner_block, required: true)

  defp sale_figure(assigns) do
    ~H"""
    <span class={["num", flat_sign_class(@sign)]} data-label={@label}><span class="visually-hidden"><%= @label %></span> <%= render_slot(@inner_block) %></span>
    """
  end

  # The names of one reason's left-out sales, each security once, a twin
  # with what tells it apart (#1320).
  defp excluded_names(card, reason) do
    card.excluded_securities
    |> Map.fetch!(reason)
    |> Enum.map_join(", ", &SecurityNames.twin_name(&1.security_name, &1.twin_id))
  end

  attr(:card, :map, required: true)
  attr(:uid, :string, required: true)

  attr(:brief, :boolean,
    default: false,
    doc: "at L: the brief words, the full note for a screen reader, the reasons in the tooltip"
  )

  # The sales the rates cannot convert, named (UX-DR25). At L (Sprint 34,
  # G2's consequence; the content table's „ft the warning line“) the
  # footer says it in brief, as „Gesamtwert“'s S and M do
  # (`wealth_card_excluded_short/1`): the glyph and the brief words, each
  # reason's count in the tooltip, the full note kept for a screen reader,
  # and the footer's „Alle Trades →“ opens the page that names the sales
  # and offers the backfill. G2 drew the note whole: in the footer, a
  # track the row's tiles share, its eight lines raised every tile that
  # ends on its row (the fresh „Überblick“, C5). „Zeile“ keeps the note.
  defp trades_excluded(%{brief: true} = assigns) do
    assigns = assign(assigns, :summary, ExcludedSales.summary(assigns.card.excluded.by_reason))

    ~H"""
    <div
      :if={@card.excluded.count > 0}
      class="widget-warning widget-warning--line"
      data-role="trades-card-excluded-brief"
      title={gettext("Left out of the trades: %{counts}.", counts: @summary)}
    >
      <AppShell.icon name={:alert_triangle} size={12} />
      <div class="visually-hidden"><.trades_excluded card={@card} uid={@uid} /></div>
      <span aria-hidden="true"><%= ngettext(
        "%{count} sale left out of the trades",
        "%{count} sales left out of the trades",
        @card.excluded.count
      ) %></span>
    </div>
    """
  end

  defp trades_excluded(assigns) do
    ~H"""
      <AppShell.data_note
        :if={@card.excluded.count > 0}
        severity={:attention}
        id={"trades-card-excluded" <> @uid}
        data-role="trades-card-excluded"
        clamp
      >
        <%!-- #1351 closing act (pick Q1; DESIGN.md ③): with two or more
             reasons every reason's count leads, so none falls below the
             clamp. --%>
        <span
          :if={counts = ExcludedSales.counts(@card.excluded.by_reason)}
          data-role="trades-card-excluded-counts"
        ><%= gettext("Left out of the trades: %{counts}.", counts: counts) %> </span>
        <%!-- The polish list #1358 (Sprint 31 D3): the sentences no rate can
           fix (#1310, #1311) come first, so the backfill's pointer stands
           last, right after the sentences it helps with. --%>
      <%!-- #1310: a sale or a buy priced in a third currency, which no
             rate fixes, in a sentence of its own, with no backfill
             pointer. --%>
        <span
          :if={@card.excluded.by_reason.third_currency.count > 0}
          data-role="trades-card-excluded-third-currency"
        ><%= StoredText.ending_on(
          excluded_names(@card, :third_currency),
          &ngettext(
            "%{count} sale not convertible — it or a buy it closes is priced in a currency that is neither the security's nor its account's — is left out of the trades: %{securities}.",
            "%{count} sales not convertible — each or a buy it closes is priced in a currency that is neither the security's nor its account's — are left out of the trades: %{securities}.",
            @card.excluded.by_reason.third_currency.count,
            securities: &1
          ),
          &ngettext(
            "%{count} sale not convertible — it or a buy it closes is priced in a currency that is neither the security's nor its account's — is left out of the trades: %{securities}",
            "%{count} sales not convertible — each or a buy it closes is priced in a currency that is neither the security's nor its account's — are left out of the trades: %{securities}",
            @card.excluded.by_reason.third_currency.count,
            securities: &1
          )
        ) %></span>
        <%!-- #1310: a buy paid in a currency no leg bridges; no backfill pointer. --%>
        <span
          :if={@card.excluded.by_reason.other_account_currency.count > 0}
          data-role="trades-card-excluded-other-account"
        ><%= StoredText.ending_on(
          excluded_names(@card, :other_account_currency),
          &ngettext(
            "%{count} sale not convertible — a buy it closes was paid in another currency than the sale's, which no stored figure bridges — is left out of the trades: %{securities}.",
            "%{count} sales not convertible — a buy each closes was paid in another currency than its sale's, which no stored figure bridges — are left out of the trades: %{securities}.",
            @card.excluded.by_reason.other_account_currency.count,
            securities: &1
          ),
          &ngettext(
            "%{count} sale not convertible — a buy it closes was paid in another currency than the sale's, which no stored figure bridges — is left out of the trades: %{securities}",
            "%{count} sales not convertible — a buy each closes was paid in another currency than its sale's, which no stored figure bridges — are left out of the trades: %{securities}",
            @card.excluded.by_reason.other_account_currency.count,
            securities: &1
          )
        ) %></span>
        <%!-- #1311: a buy of zero amount; no backfill pointer. --%>
        <span
          :if={@card.excluded.by_reason.zero_amount.count > 0}
          data-role="trades-card-excluded-zero-amount"
        ><%= StoredText.ending_on(
          excluded_names(@card, :zero_amount),
          &ngettext(
            "%{count} sale not convertible — a buy it closes has an amount of zero, which the rate backfill does not complete — is left out of the trades: %{securities}.",
            "%{count} sales not convertible — a buy each closes has an amount of zero, which the rate backfill does not complete — are left out of the trades: %{securities}.",
            @card.excluded.by_reason.zero_amount.count,
            securities: &1
          ),
          &ngettext(
            "%{count} sale not convertible — a buy it closes has an amount of zero, which the rate backfill does not complete — is left out of the trades: %{securities}",
            "%{count} sales not convertible — a buy each closes has an amount of zero, which the rate backfill does not complete — are left out of the trades: %{securities}",
            @card.excluded.by_reason.zero_amount.count,
            securities: &1
          )
        ) %></span>
        <%!-- #1198 (board 09, pick N8 A): the second reason in a
             sentence of its own, and after it where a missing rate is
             fetched: the section „Wechselkurse“ of „Konten & Depots“
             (ADR-0062, second amendment, point 4). --%>
        <span
          :if={@card.excluded.by_reason.no_rate.count > 0}
          data-role="trades-card-excluded-no-rate"
        ><%= StoredText.ending_on(
          excluded_names(@card, :no_rate),
          &ngettext(
            "%{count} sale with no stored rate on its close date is left out of the trades: %{securities}. Historical rates are fetched under Accounts & depots → “Exchange rates”.",
            "%{count} sales with no stored rate on their close dates are left out of the trades: %{securities}. Historical rates are fetched under Accounts & depots → “Exchange rates”.",
            @card.excluded.by_reason.no_rate.count,
            securities: &1
          ),
          &ngettext(
            "%{count} sale with no stored rate on its close date is left out of the trades: %{securities} Historical rates are fetched under Accounts & depots → “Exchange rates”.",
            "%{count} sales with no stored rate on their close dates are left out of the trades: %{securities} Historical rates are fetched under Accounts & depots → “Exchange rates”.",
            @card.excluded.by_reason.no_rate.count,
            securities: &1
          )
        ) %></span>
        <span
          :if={@card.excluded.by_reason.missing_settlement_leg.count > 0}
          data-role="trades-card-excluded-missing-leg"
        ><%= StoredText.ending_on(
          excluded_names(@card, :missing_settlement_leg),
          &ngettext(
            "%{count} sale not convertible — a buy it closes has no figure in the sale's currency — is left out of the trades: %{securities}.",
            "%{count} sales not convertible — a buy each closes has no figure in its sale's currency — are left out of the trades: %{securities}.",
            @card.excluded.by_reason.missing_settlement_leg.count,
            securities: &1
          ),
          &ngettext(
            "%{count} sale not convertible — a buy it closes has no figure in the sale's currency — is left out of the trades: %{securities}",
            "%{count} sales not convertible — a buy each closes has no figure in its sale's currency — are left out of the trades: %{securities}",
            @card.excluded.by_reason.missing_settlement_leg.count,
            securities: &1
          )
        ) %><%= if @card.excluded.by_reason.no_rate.count == 0,
          do: " " <> gettext("Historical rates are fetched under Accounts & depots → “Exchange rates”.") %></span>
      </AppShell.data_note>

    """
  end

  attr(:valuation, :map, required: true)

  attr(:brief, :boolean,
    default: false,
    doc:
      "at S, M and L: the brief words, the sentence for a screen reader and the tooltip, no link"
  )

  attr(:whole, :boolean,
    default: false,
    doc: "at L: the tooltip and the screen reader's text are the whole note, with its names"
  )

  attr(:card, :map, default: nil, doc: "with `whole`: the card whose total the note is about")

  # Sprint 31 D4 (the orchestrator's follow-up 1; board ①): at S what the
  # total leaves out in one line, each group's count; the names stand in
  # „Kennzahlen“ on „Bestände“, which the total's figure opens.
  #
  # Since Sprint 38 K2 (ADR-0062's amendment of 2026-12-08, point 2) L
  # says its note in brief too, as S and M do: the note took a third of
  # the tile and pressed the course into a strip. Its whole note (#1081,
  # D-3, board 01 pick J1 A; UX-DR25 clauses 1–3) is then the line's
  # tooltip and its text for a screen reader (`whole`): every group's
  # count, the groups with their names (six names, then "+N"; the accounts
  # with their native balances, the positions with their native price).
  defp wealth_card_excluded_short(assigns) do
    counts = ValuationNotes.excluded_counts(assigns.valuation)
    sentence = gettext("Not in the total: %{counts}.", counts: Enum.join(counts, ", "))
    whole = assigns.whole && whole_note(assigns.valuation, assigns.card, counts)

    assigns =
      assign(assigns,
        counts: counts,
        sentence: sentence,
        groups: whole && whole.groups,
        title: if(whole, do: whole.text, else: sentence)
      )

    ~H"""
    <%!-- One line (Sprint 31 closing act, DS1's follow-up; board 02 ⑨):
         the sentence cut with an ellipsis where it does not fit, whole for
         a screen reader and in the tooltip, its link at the line's end. --%>
    <p
      :if={@counts != []}
      class="widget-warning widget-warning--line"
      data-role="wealth-card-excluded-short"
      title={@title}
    >
      <AppShell.icon name={:alert_triangle} size={12} />
      <span :if={not @whole} class={if @brief, do: "visually-hidden", else: "widget-warning__text"}><%= @sentence %></span>
      <%!-- At L the whole note for a screen reader, the groups' counts
           first where there are two or more (#1351 closing act, pick Q1),
           then the groups with their names. --%>
      <span :if={@whole} class="visually-hidden" data-role="wealth-card-excluded"><%= if length(@groups) > 1 do %><span data-role="wealth-card-excluded-counts"><%= @sentence %> </span><%= PrivacyMode.html(excluded_groups_sentence(Enum.join(@groups, " · "))) %><% else %><%= PrivacyMode.html(excluded_sentence(Enum.join(@groups, " · "))) %><% end %></span>
      <%!-- An S says less, not the sentence cut (ADR-0062, amendment of
           2026-12-02, point 5, at every width since the amendment of
           2026-12-03, point 1): these words in its place, the sentence kept
           for a screen reader and the tooltip, and no link of its own: the
           total's figure opens „Bestände“, and the foot leads to no other
           screen (Sprint 41 F4). An M's footer is the S's (the content
           table: S, and its companions; Sprint 34 G2), and since Sprint 38
           K2 an L's. --%>
      <span :if={@brief} aria-hidden="true" data-role="wealth-card-excluded-brief"><%= gettext("Not all in the total") %></span>
    </p>
    """
  end

  # The whole note as text, the tooltip's, with its groups: every group's
  # count first where there are two or more, then the groups with their
  # names, the sentence ending once.
  defp whole_note(valuation, card, counts) do
    groups = ValuationNotes.excluded_groups(valuation, card.unvalued_twin_ids)
    joined = Enum.join(groups, " · ")

    text =
      if length(groups) > 1,
        do:
          gettext("Not in the total: %{counts}.", counts: Enum.join(counts, ", ")) <>
            " " <> excluded_groups_sentence(joined),
        else: excluded_sentence(joined)

    %{groups: groups, text: text}
  end

  # A last name that ends in a full stop ("Harborline Freight Inc.") closes
  # the sentence itself; a second one would read "Inc.." (M6, on the shared
  # helper since #1208).
  # The groups after their counts: the sentence ends once, as
  # `excluded_sentence/1`'s does, on a name that ends in a full stop.
  defp excluded_groups_sentence(groups), do: StoredText.ending_on(groups, &(&1 <> "."), & &1)

  defp excluded_sentence(groups) do
    StoredText.ending_on(
      groups,
      &gettext("Not in the total: %{groups}.", groups: &1),
      &gettext("Not in the total: %{groups}", groups: &1)
    )
  end

  # The cross-portfolio view walk the card and the strip chain their periods
  # from (#577, ADR-0019 at the view boundary); nil when it cannot run yet.
  defp view_analysis(view_id, base_currency) do
    case Performance.view_analysis(view_id, base_currency: base_currency) do
      %{} = analysis -> analysis
      _error -> nil
    end
  end

  defp summarise(nil, _period), do: nil

  defp summarise(analysis, period) do
    case Performance.summarise(analysis, period) do
      {:ok, summary} -> summary
      _error -> nil
    end
  end

  # The YTD TTWROR as the card's "did anything change" signal; nil (hidden)
  # when the period cannot be computed yet.
  defp ttwror_of(%{ttwror: %Decimal{} = ttwror}), do: ttwror
  defp ttwror_of(_summary), do: nil

  # The head over the drifts in money: their currency, where they have one.
  defp drift_head(alerts) do
    if one_currency?(alerts),
      do: Format.head(gettext("Drift"), hd(alerts).base_currency),
      else: gettext("Drift")
  end

  defp one_currency?(alerts), do: match?([_one], Enum.uniq_by(alerts, & &1.base_currency))

  # One scale for the weights and the targets the card lists.
  defp drift_scale(alerts),
    do: alerts |> Enum.flat_map(&[&1.actual, &1.target]) |> Figures.target_scale()

  # Categories drifting beyond ±5 pp against the default steering tree's plan
  # for the default view (ADR-0020: SOLL plans are view-bound; `nil` view =
  # the Gesamt plan) — the same tree „Allokation“ opens on (first custom
  # classification, else asset class; review finding) — worst offenders first.
  # Only rows that carry a target count — an untargeted parent's "drift" is
  # not an alert. The cash row joins under the same rule when a cash target is
  # steered. The allocation read is still portfolio-bound, so portfolios are
  # iterated as the mechanism; the view is the user-facing scope.
  defp attention_report(view_id, context) do
    case Classifications.default_classification() do
      nil ->
        %{alerts: [], count: 0, basis: nil, edit_href: AllocationDriftWidget.edit_href(nil)}

      classification ->
        alerts =
          Portfolios.list_portfolios()
          |> Enum.flat_map(&alerts_for(&1, classification, view_id, context))
          |> Enum.sort_by(&Decimal.abs(&1.drift_value), {:desc, Decimal})

        # The count is of every category off target, the list the worst
        # five (Sprint 31 closing act, DS1: at S the widget says the count).
        %{
          alerts: Enum.take(alerts, @max_alerts),
          count: length(alerts),
          basis: attention_basis(classification, view_id),
          edit_href:
            AllocationDriftWidget.edit_href(%{state: :ok, tree: classification, view_id: view_id})
        }
    end
  end

  # The names the basis line states (#673): the view, the steering tree, and
  # the active plan(s) behind the drift figures. Portfolios are the iteration
  # mechanism (ADR-0024), so several portfolios may each carry an active plan
  # for the same (view, tree) — the line then says so instead of silently
  # naming one. Raw names only; localisation happens at render time.
  defp attention_basis(classification, view_id) do
    view = view_id && Buckets.get_view(view_id)

    plan_names =
      Portfolios.list_portfolios()
      |> Enum.flat_map(fn portfolio ->
        Targets.list_plans(portfolio.id,
          classification_id: classification.id,
          view: view && view.id
        )
      end)
      |> Enum.filter(&(&1.status == "active"))
      |> Enum.map(& &1.name)
      |> Enum.uniq()

    %{
      view_name: view && view.name,
      tree: %{key: classification.key, name: classification.name},
      plan_names: plan_names,
      # The card reads every portfolio, and says so where there are
      # several (MO4).
      several_portfolios: length(Portfolios.list_portfolios()) > 1
    }
  end

  defp basis_phrase(%{plan_names: []} = basis) do
    gettext("View %{view} — no active plan on %{tree}",
      view: basis_view(basis),
      tree: ClassificationName.display(basis.tree)
    )
  end

  defp basis_phrase(%{plan_names: [name]} = basis) do
    gettext("View %{view} · plan “%{plan}” on %{tree}",
      view: basis_view(basis),
      plan: name,
      tree: ClassificationName.display(basis.tree)
    )
  end

  defp basis_phrase(basis) do
    gettext("View %{view} · several active plans on %{tree}",
      view: basis_view(basis),
      tree: ClassificationName.display(basis.tree)
    )
  end

  # The plan alone, for „Abseits des Ziels“ M's line (Sprint 34 C3; the
  # content table: „außerhalb ±5 pp · Plan „Plan““); the view is the
  # footer's, the tree the ⓘ's.
  defp plan_phrase(%{plan_names: []}), do: gettext("no active plan")
  defp plan_phrase(%{plan_names: [name]}), do: gettext("plan “%{plan}”", plan: name)
  defp plan_phrase(_basis), do: gettext("several active plans")

  defp basis_view(%{view_name: nil}), do: gettext("Everything")
  defp basis_view(%{view_name: name}), do: name

  defp alerts_for(portfolio, classification, view_id, context) do
    opts = [view: view_id, pricing_context: context]

    case Allocation.for_portfolio(portfolio.id, classification.id, opts) do
      {:ok, %{has_plan: true} = allocation} ->
        allocation
        |> AllocationDriftWidget.off_target()
        |> Enum.map(fn row ->
          # ADR-0024: the portfolio is the iteration mechanism only — its name
          # is not surfaced as a grouping label.
          %{
            id: "#{portfolio.id}-#{Map.get(row, :category_id, :cash)}",
            name: if(row.name == :cash, do: gettext("Cash"), else: row.name),
            actual: row.actual_weight,
            target: AllocationDriftWidget.drift_target(row),
            drift_weight: row.drift_weight,
            drift_value: row.drift_value,
            base_currency: allocation.base_currency
          }
        end)

      _ ->
        []
    end
  end

  # The ±5 pp threshold, for the explainer copy.
  # #828 (ADR-0048 §2, §5.2): due within the horizon across the WHOLE
  # CATALOG. Each row carries whether the security is held, so the card can
  # mark a candidate rather than hide it — the default is the requirement.
  @upcoming_days 30

  defp upcoming_days, do: @upcoming_days

  # The whole 30 days, unlimited: „Fällig“'s footer counts the dates after
  # the ones it names from this same read (the S34 closing act; a limit of
  # eight made 20 dates read „+7 more“).
  defp upcoming_events do
    events = Events.upcoming(days: @upcoming_days)
    securities = Map.new(Catalog.list_securities(), &{&1.id, &1})
    held = MapSet.new(Events.held_security_ids())

    for event <- events,
        security = Map.get(securities, event.security_id),
        not is_nil(security) do
      %{
        event: event,
        security_name: security.name,
        held: MapSet.member?(held, security.id)
      }
    end
  end

  defp threshold, do: AllocationDriftWidget.threshold()

  # Gain/loss colour by sign, never the accent (UX-DR7, issue 637), decided
  # on the figure as displayed (#1149, board 04 found while drawing 3): a
  # percent at its one decimal, so "0,0%" is `is-flat`.
  defp sign_class(value), do: value |> Format.displayed_percent_sign() |> flat_sign_class()

  defp flat_sign_class(:positive), do: "is-positive"
  defp flat_sign_class(:negative), do: "is-negative"
  defp flat_sign_class(:zero), do: "is-flat"
  defp flat_sign_class(nil), do: nil

  # The data-quality line's findings, each with the pre-filtered securities
  # URL that fixes it (#561/#651). Only non-zero counts appear; when the list
  # is empty the whole section is absent — no all-clear badge (UX-DR2).
  #
  # Issue 1417 (board ux-design-2026-11-12-sprint29/04 ② A; the owner's
  # answer of 2026-11-07 to OQ-4, reversing J1.2 A of #1081): every set of
  # securities is counted over the held ones, its link opening the list
  # with the Held chip (`holding=held`), so a sold, unretired security no
  # longer keeps the line open. The catalogue count follows in parentheses
  # as its own link where it differs (`catalog/3`). A clause appears only
  # when its held count is above zero; the ledger's three checks count
  # bookings and are unchanged. The line's first finding carries its noun
  # ("4 held securities without an asset class"); a later one keeps its
  # short form after the first one's noun.
  #
  # #1068 (D-15, board 01 pin 5): the bonds priced on two scales, in either
  # direction, close the securities' part with their own noun; #1101 (D-7,
  # board 02 L2 A) the securities whose quotes contradict their bookings,
  # and #1415 those whose provider reports another currency, follow.
  #
  # Public for the table of its wordings
  # (test/portfolixir_web/live/dashboard_live_components_test.exs).
  @doc false
  def dq_findings(nil), do: []

  def dq_findings(dq) do
    # Each finding with its count, in the line's order; a count of zero adds
    # no clause (S35 L2: a keyword list, so a new finding adds a row, not a
    # branch).
    [
      quotes: dq.without_quote,
      class: dq.without_class,
      logo: dq.without_logo,
      two_scales: dq.two_scales,
      implausible_quote: dq.implausible_quote,
      currency_mismatch: dq.currency_mismatch,
      # --- S35 L2 begin ---
      asset_class_outside_set: dq.asset_class_outside_set,
      # --- S35 L2 end ---
      cash_mismatch: dq.cash_mismatch,
      rate_only: dq.rate_only,
      incomplete_split: dq.incomplete_split,
      # --- S33 L1 begin ---
      cross_currency_transfer: dq.cross_currency_transfer,
      # --- S33 L1 end ---
      # --- S33 D4 begin ---
      dated_ahead: dq.dated_ahead
      # --- S33 D4 end ---
    ]
    |> Enum.filter(fn {_finding, count} -> count > 0 end)
    |> Enum.with_index()
    |> Enum.map(fn {{finding, count}, index} ->
      finding
      |> dq_finding(count, index == 0)
      |> catalog(count, dq.catalog[finding])
      |> Map.merge(%{short: dq_short(finding, count), finding: finding})
    end)
  end

  # Sprint 31 D4 (board ①: „2 Kurse älter als 5 Tage“, „1 Wertpapier ohne
  # Kategorie“): each finding at S as one short counted line, the count the
  # full sentence's, the link the same list.
  defp dq_short(:quotes, n),
    do: ngettext("%{count} quote older than 7 days", "%{count} quotes older than 7 days", n)

  defp dq_short(:class, n),
    do:
      ngettext(
        "%{count} security without an asset class",
        "%{count} securities without an asset class",
        n
      )

  defp dq_short(:logo, n),
    do: ngettext("%{count} security without a logo", "%{count} securities without a logo", n)

  defp dq_short(:two_scales, n),
    do: ngettext("%{count} bond on two price scales", "%{count} bonds on two price scales", n)

  defp dq_short(:implausible_quote, n),
    do:
      ngettext(
        "%{count} quote series against its bookings",
        "%{count} quote series against their bookings",
        n
      )

  defp dq_short(:currency_mismatch, n),
    do: ngettext("%{count} quote currency in doubt", "%{count} quote currencies in doubt", n)

  # --- S35 L2 begin ---
  defp dq_short(:asset_class_outside_set, n),
    do:
      ngettext(
        "%{count} security with an asset class outside the set",
        "%{count} securities with an asset class outside the set",
        n
      )

  # --- S35 L2 end ---

  defp dq_short(:cash_mismatch, n),
    do:
      ngettext(
        "%{count} booking with mismatched cash",
        "%{count} bookings with mismatched cash",
        n
      )

  defp dq_short(:rate_only, n),
    do:
      ngettext(
        "%{count} booking with a rate and no cash",
        "%{count} bookings with a rate and no cash",
        n
      )

  defp dq_short(:incomplete_split, n),
    do: ngettext("%{count} incomplete split", "%{count} incomplete splits", n)

  # --- S33 L1 begin ---
  defp dq_short(:cross_currency_transfer, n),
    do:
      ngettext(
        "%{count} transfer across two currencies",
        "%{count} transfers across two currencies",
        n
      )

  # --- S33 L1 end ---

  # --- S33 D4 begin ---
  defp dq_short(:dated_ahead, n),
    do:
      ngettext(
        "%{count} booking dated ahead",
        "%{count} bookings dated ahead",
        n
      )

  # --- S33 D4 end ---

  # A short line's mark: the full line's severity for that finding alone.
  defp dq_rank(:problem), do: 0
  defp dq_rank(:attention), do: 1
  defp dq_rank(_note), do: 2

  # The findings' severities in words, the most severe first, each with
  # its count of findings: „3 Probleme · 1 Achtung“ (board 07 ③); a note,
  # the mildest, is said by its row alone.
  defp dq_severity_words(findings) do
    counts = Enum.frequencies_by(findings, &dq_severity_of/1)

    [:problem, :attention]
    |> Enum.flat_map(fn severity ->
      case Map.get(counts, severity, 0) do
        0 -> []
        n -> [dq_severity_count(severity, n)]
      end
    end)
    |> Enum.join(" · ")
  end

  defp dq_severity_count(:problem, n),
    do: pngettext("data quality", "%{count} problem", "%{count} problems", n)

  defp dq_severity_count(:attention, n),
    do: pngettext("data quality", "%{count} attention", "%{count} attention", n)

  defp more_in_full(count),
    do: ngettext("%{count} more at full size", "%{count} more at full size", count)

  defp dq_severity_word(:problem), do: pgettext("data quality", "Problem")
  defp dq_severity_word(:attention), do: pgettext("data quality", "Attention")
  defp dq_severity_word(:note), do: pgettext("data quality", "Note")

  defp dq_severity_of(%{finding: :quotes}), do: :attention
  # --- S33 D4 begin ---
  # #1509: a booking dated ahead may be value-dated and right as it stands.
  defp dq_severity_of(%{finding: :dated_ahead}), do: :attention
  # --- S33 D4 end ---
  # --- S35 L2 begin ---
  # #1494: a class outside the set misfiles the allocation by class; no
  # value or cost is wrong.
  defp dq_severity_of(%{finding: :asset_class_outside_set}), do: :attention
  # --- S35 L2 end ---
  defp dq_severity_of(%{finding: finding}) when finding in [:class, :logo], do: :note
  defp dq_severity_of(_finding), do: :problem

  # The catalogue count beside a held one, only where the two differ (board
  # 04 ②: "(im Katalog 26)"); a ledger check has none.
  defp catalog(finding, held, %{count: count} = catalog) when count != held,
    do: Map.put(finding, :catalog, catalog)

  defp catalog(finding, _held, _catalog), do: finding

  # The quote finding always opens the line when present, so it always
  # carries its noun.
  defp dq_finding(:quotes, count, _first?) do
    %{
      role: "dq-quotes",
      href: "/securities?dq=stale_quote&holding=held",
      text:
        ngettext(
          "one held security without a quote in 7 days",
          "%{count} held securities without a quote in 7 days",
          count
        )
    }
  end

  defp dq_finding(:class, count, first?) do
    %{
      role: "dq-class",
      href: "/securities?" <> Query.encode(class_filter(%{"holding" => "held"})),
      text:
        if(first?,
          do:
            ngettext(
              "one held security without an asset class",
              "%{count} held securities without an asset class",
              count
            ),
          else: ngettext("one without an asset class", "%{count} without an asset class", count)
        )
    }
  end

  defp dq_finding(:logo, count, first?) do
    %{
      role: "dq-logo",
      href: "/securities?dq=missing_logo&holding=held",
      text:
        if(first?,
          do:
            ngettext(
              "one held security without a logo",
              "%{count} held securities without a logo",
              count
            ),
          else: ngettext("one without a logo", "%{count} without a logo", count)
        )
    }
  end

  # Issue 1417: the count is the held bonds', each one in the total above,
  # so the effect has no "if held" any more.
  defp dq_finding(:two_scales, count, _first?) do
    %{
      role: "dq-two-scales",
      href: "/securities?dq=two_scales&holding=held",
      text:
        ngettext(
          "one held bond priced on two scales",
          "%{count} held bonds priced on two scales",
          count
        ),
      effect:
        ngettext(
          "— it counts a hundredfold too high or too low in the total above",
          "— each counts a hundredfold too high or too low in the total above",
          count
        )
    }
  end

  defp dq_finding(:implausible_quote, count, _first?) do
    %{
      role: "dq-implausible-quote",
      href: "/securities?dq=implausible_quote&holding=held",
      text:
        ngettext(
          "one held security whose quotes do not match its bookings",
          "%{count} held securities whose quotes do not match their bookings",
          count
        ),
      effect:
        ngettext(
          "— so its value in the total above, or its cost, is wrong",
          "— so their value in the total above, or their cost, is wrong",
          count
        )
    }
  end

  # #1415 (Sprint 28 Q3; board ux-design-2026-11-08-sprint28/05 ②, plan
  # D-6): the securities whose provider stated another currency than their
  # own, right after the implausible series, always with their noun, and
  # what a series stored in the wrong currency does to the total above —
  # since issue 1417 without "if held", the count being the held ones'.
  defp dq_finding(:currency_mismatch, count, _first?) do
    %{
      role: "dq-currency-mismatch",
      href: "/securities?dq=currency_mismatch&holding=held",
      text:
        ngettext(
          "one held security whose provider reports another currency than its own",
          "%{count} held securities whose provider reports another currency than their own",
          count
        ),
      effect:
        ngettext(
          "— its quotes may be stored in the wrong currency, so its value in the total above is wrong",
          "— their quotes may be stored in the wrong currency, so their value in the total above is wrong",
          count
        )
    }
  end

  # --- S35 L2 begin ---
  # #1494 (N-06): the securities whose stored asset class is none of the
  # classes, a group's key a move stored before it was refused; listed,
  # never rewritten (`DataQuality`'s asset_class_outside_set).
  defp dq_finding(:asset_class_outside_set, count, _first?) do
    %{
      role: "dq-asset-class-outside-set",
      href: "/securities?dq=asset_class_outside_set&holding=held",
      text:
        ngettext(
          "one held security whose stored asset class is none of the classes",
          "%{count} held securities whose stored asset class is none of the classes",
          count
        ),
      effect:
        ngettext(
          "— the allocation by asset class files it under no class",
          "— the allocation by asset class files them under no class",
          count
        )
    }
  end

  # --- S35 L2 end ---

  # Sprint 23 V1 (board ux-design-2026-11-02-sprint23/01 ①a, pick Q1 A):
  # the ledger's read-only checks, each the agent's read over the API and
  # one finding here. Its link opens the history filtered to exactly the
  # read's rows; its count is the read's row count (`LedgerChecks.count/1`).
  defp dq_finding(:cash_mismatch, count, _first?) do
    %{
      role: "dq-cash-mismatch",
      href: "/transactions?dq=cash_mismatch",
      text:
        ngettext(
          "one booking whose amount misses its quantity × price, fees and taxes",
          "%{count} bookings whose amount misses their quantity × price, fees and taxes",
          count
        ),
      effect: gettext("— so the cash balance and the cost read different amounts")
    }
  end

  defp dq_finding(:rate_only, count, _first?) do
    %{
      role: "dq-rate-only",
      href: "/transactions?dq=rate_only",
      text:
        ngettext(
          "one cross-currency buy or sell with a rate and no cash amount",
          "%{count} cross-currency buys or sells with a rate and no cash amount",
          count
        ),
      effect:
        ngettext(
          "— it books quantity × price to the account unconverted",
          "— they book quantity × price to the account unconverted",
          count
        )
    }
  end

  defp dq_finding(:incomplete_split, count, _first?) do
    %{
      role: "dq-incomplete-split",
      href: "/transactions?dq=incomplete_split",
      text:
        ngettext(
          "one split missing a portfolio that held the security",
          "%{count} splits each missing a portfolio that held the security",
          count
        ),
      effect: gettext("— there the lots are split and the holding is not")
    }
  end

  # --- S33 L1 begin ---
  # #1490 (N-02): the cash transfers stored between accounts of two
  # currencies, which a write refuses since; the operator corrects them.
  defp dq_finding(:cross_currency_transfer, count, _first?) do
    %{
      role: "dq-cross-currency-transfer",
      href: "/transactions?dq=cross_currency_transfer",
      text:
        ngettext(
          "one cash transfer between accounts of two currencies",
          "%{count} cash transfers between accounts of two currencies",
          count
        ),
      effect:
        ngettext(
          "— it moves one amount in two currencies",
          "— they move one amount in two currencies",
          count
        )
    }
  end

  # --- S33 L1 end ---

  # --- S33 D4 begin ---
  # #1509 (R-002; ADR-0004's amendment of 2026-12-03): the bookings dated
  # after today, which count from their dates; named, never refused.
  defp dq_finding(:dated_ahead, count, _first?) do
    %{
      role: "dq-dated-ahead",
      href: "/transactions?dq=dated_ahead",
      text:
        ngettext(
          "one booking dated after today",
          "%{count} bookings dated after today",
          count
        ),
      effect:
        ngettext(
          "— it counts from its date",
          "— they count from their dates",
          count
        )
    }
  end

  # --- S33 D4 end ---

  # Securities needing attention (#337 data-quality card): no recent quote
  # (none at all, or older than 7 days), no persisted asset class, no logo,
  # since #1068 a bond priced on two scales, since #1101 a security whose
  # quotes contradict its own bookings, and since #1415 a security whose
  # provider stated another currency than its own — each counted over the
  # held securities since issue 1417, with the catalogue's count under
  # `catalog` for the sets whose held count is above zero.
  defp data_quality_report do
    # The counts come from the shared predicates (#705), so each finding's
    # number is produced by the same rule as the list its link opens, with
    # `holding_status: :held` as the list's Held chip applies it. The
    # asset-class finding stays an ordinary column filter: `asset_class` is a
    # stored column, so it needs no predicate of its own -- and it is keyed on
    # the STORED value per #700, which is what makes the count addressable.
    # A retired security leaves it as it leaves the predicates' sets (PR
    # #1102), and the link carries the same `is_retired:is_false` filter, so
    # the held count never exceeds the catalogue's.
    held = [holding_status: :held]

    sets = %{
      quotes: &DataQuality.count("stale_quote", &1),
      class: &without_class/1,
      logo: &DataQuality.count("missing_logo", &1),
      two_scales: &DataQuality.count("two_scales", &1),
      implausible_quote: &DataQuality.count("implausible_quote", &1),
      currency_mismatch: &DataQuality.count("currency_mismatch", &1),
      # --- S35 L2 begin ---
      asset_class_outside_set: &DataQuality.count("asset_class_outside_set", &1)
      # --- S35 L2 end ---
    }

    counts = Map.new(sets, fn {set, count} -> {set, count.(held)} end)

    %{
      without_quote: counts.quotes,
      without_class: counts.class,
      without_logo: counts.logo,
      two_scales: counts.two_scales,
      implausible_quote: counts.implausible_quote,
      currency_mismatch: counts.currency_mismatch,
      # --- S35 L2 begin ---
      asset_class_outside_set: counts.asset_class_outside_set,
      # --- S35 L2 end ---
      # The catalogue is read only for a set the line shows.
      catalog:
        for {set, count} <- sets, counts[set] > 0, into: %{} do
          {set, %{count: count.([]), href: catalog_href(set)}}
        end,
      cash_mismatch: LedgerChecks.count("cash_mismatch"),
      rate_only: LedgerChecks.count("rate_only"),
      incomplete_split: LedgerChecks.count("incomplete_split"),
      # --- S33 L1 begin ---
      cross_currency_transfer: LedgerChecks.count("cross_currency_transfer"),
      # --- S33 L1 end ---
      # --- S33 D4 begin ---
      dated_ahead: LedgerChecks.count("dated_ahead")
      # --- S33 D4 end ---
    }
  end

  defp without_class(opts) do
    opts
    |> Keyword.put(:is_retired, false)
    |> Catalog.list_securities()
    |> Enum.count(&is_nil(&1.asset_class))
  end

  defp class_filter(extra \\ %{}),
    do: Map.merge(%{"filter" => ["asset_class:is_nil", "is_retired:is_false"]}, extra)

  # The catalogue list of each set: the held one's link without the chip.
  defp catalog_href(:quotes), do: "/securities?dq=stale_quote"
  defp catalog_href(:class), do: "/securities?" <> Query.encode(class_filter())
  defp catalog_href(:logo), do: "/securities?dq=missing_logo"
  defp catalog_href(:two_scales), do: "/securities?dq=two_scales"
  defp catalog_href(:implausible_quote), do: "/securities?dq=implausible_quote"
  defp catalog_href(:currency_mismatch), do: "/securities?dq=currency_mismatch"
  # --- S35 L2 begin ---
  defp catalog_href(:asset_class_outside_set), do: "/securities?dq=asset_class_outside_set"
  # --- S35 L2 end ---

  defp count_cards(assigns) do
    ~H"""
    <%!-- Each count card looks like a card and is the most clickable thing on
          the dashboard, so it links to where that data is created instead of
          being a dead <article>. --%>
    <section class="workspace-section grid" aria-label={gettext("Setup counts")}>
      <a href="/securities" id="dashboard-securities-count" class="stat stat--link">
        <span><%= gettext("Securities") %></span>
        <strong><%= @securities_count %></strong>
      </a>
      <a href="/portfolios" id="dashboard-cash-accounts-count" class="stat stat--link">
        <span><%= gettext("Cash accounts") %></span>
        <strong><%= @cash_accounts_count %></strong>
      </a>
      <a href="/portfolios" id="dashboard-securities-accounts-count" class="stat stat--link">
        <span><%= gettext("Depots") %></span>
        <strong><%= @securities_accounts_count %></strong>
      </a>
      <a href="/transactions" id="dashboard-transactions-count" class="stat stat--link">
        <span><%= gettext("Transactions") %></span>
        <strong><%= @transactions_count %></strong>
      </a>
    </section>
    """
  end

  # --- S46 V3 begin ---
  # One widget that is stored nowhere, drawn as a dashboard draws it
  # (ADR-0062's third amendment of 2027-01-01, point 5; Sprint 46 plan D-3):
  # the state, the reads, the presses and the drawing of this page for a
  # layout of one item, for `PortfolixirWeb.Dashboard.PreviewLive`, which runs
  # them in a process of its own and says which presses it hands on. There is
  # no second read and no second drawing of a widget.

  # The suffix of every id the previewed widget has, so that none is one of the
  # dashboard's under the dialog, which may hold the same kind.
  @preview_uid "-preview"

  @doc """
  The page's state for one unstored widget: `kind` at `size`, as adding it
  would place it (`Portfolixir.Dashboards.Layout.new_item/3`), under the
  dashboard's period, where the kind begins with none of its own, and its view
  (`scope`, a view's id or nil for Everything). Its reads start as the
  dashboard's do.
  """
  @spec assign_preview(Phoenix.LiveView.Socket.t(), %{
          kind: String.t(),
          size: String.t(),
          scope: integer() | nil,
          period: String.t()
        }) :: Phoenix.LiveView.Socket.t()
  def assign_preview(socket, %{kind: kind, size: size, scope: scope, period: period}) do
    item = Layout.new_item(kind, size, %{"col" => 1, "row" => 1})
    board = %{key: {:preview, kind}, template: nil, dashboard: nil, layout: [item], path: "/"}

    {:ok, socket} = mount(%{}, %{}, socket)

    socket =
      assign(socket,
        period: if(period?(period), do: period, else: Widgets.default_period()),
        # Where a deleted view sends the reads to (`ensure_scope/1`).
        page_address: "/?" <> URI.encode_query([LiveMenu.scope_pair(scope)])
      )

    {socket, scope_id} = resolve_scope(socket, board, address_params(socket))
    show(socket, board, scope_id)
  end

  defp previewed(items, %{key: {:preview, _kind}}),
    do: Enum.map(items, &Map.merge(&1, %{uid: @preview_uid, preview: true}))

  defp previewed(items, _board), do: items

  @doc "The one widget, in a dashboard's grid of its own."
  def preview(assigns) do
    ~H"""
    <div class="dashboard" data-role="preview-dashboard">
      <div class="dashboard-status" role="status"><AppShell.data_note
          :if={@error}
          severity={:problem}
        ><%= @error %></AppShell.data_note></div>
      <%!-- Without a booking a dashboard draws its first steps and no widget
           (`wizard/1`), and no read starts: there is nothing to look at yet
           (Sprint 46 V7). --%>
      <Missing.note
        :if={@transactions_count == 0}
        ways={[Missing.import_file(), Missing.booking()]}
      >
        <%= gettext("There is no booking yet. A dashboard draws its widgets from the first one on.") %>
      </Missing.note>
      <div
        :if={@transactions_count > 0}
        class="dashboard-grid"
        style={Widget.grid_rows(@items)}
        data-role="preview-grid"
        aria-busy={if MapSet.size(@reads) > 0, do: "true"}
      >
        <.widget
          :for={item <- Enum.map(@items, &Widget.with_period(&1, @period, false, @saved_periods))}
          item={item}
          period={item.period}
          {widget_assigns(assigns)}
        />
      </div>
    </div>
    """
  end

  # --- S46 V3 end ---

  defp assign_counts(socket) do
    assign(socket,
      securities_count: Catalog.count_securities(),
      cash_accounts_count: Portfolios.count_cash_accounts(),
      securities_accounts_count: Portfolios.count_securities_accounts(),
      transactions_count: Ledger.count_transactions(),
      error: nil
    )
  end
end
