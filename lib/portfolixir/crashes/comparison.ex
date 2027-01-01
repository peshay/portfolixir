defmodule Portfolixir.Crashes.Comparison do
  @moduledoc """
  Several falls of the crash benchmark side by side (ADR-0058, amendment of
  2027-01-01, J3 to J5), derived at read and never stored: a row per security,
  a cell per window. `Portfolixir.Crashes.comparison/2` finds the windows and
  hands them here with the crash benchmark.

  ## The cells

  A cell carries what the lists of its window (`Portfolixir.Crashes.Rankings`)
  answer for the security, digit for digit, because the same functions measure
  it: the return from start to trough (`return`), and the rise from its own low
  over the recovery span with the day it was back (`rise`, `back_on`,
  `days_back`, `not_yet`). Without an answer the figure is nil and the reason
  stands beside it (`return_reason`, `rise_reason`). `reference` is the crash
  benchmark's own row by the same rule.

  ## The counts

  Over the **finished** windows in which both the security and the benchmark
  could be measured (J4):

    * `fell_less`: in how many its return was above the benchmark's; an equal
      return is not less;
    * `back_first`: in how many it was back at its close at the start on an
      earlier day than the benchmark; the same day is not earlier, and a
      security not back yet is counted in `n` alone.

  Each count comes with its `n`. A window that still runs is not counted,
  because its trough can move, and a manual window is not, because its dates
  may have been chosen after the outcome; both say so by `counted: false`.
  There is no average, no grade and no rank across windows (§8).

  ## The reads

  The closes, splits and rates of every security are read once for all windows
  (`Portfolixir.Portfolios.Performance.WindowSeries`), so the number of queries
  does not follow the windows. The closes come a handful of securities at a
  time, which bounds what the read holds in memory: a further query for each
  further handful, and no other.

  A row also names the day its security was first priced (`first_close_on`):
  a fall that began earlier has no figure because there was no price yet, and
  one that began later because its closes have a gap there.
  """

  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Clock
  alias Portfolixir.Crashes.PeakTrough
  alias Portfolixir.Crashes.Rankings
  alias Portfolixir.Ledger.HeldSecurities
  alias Portfolixir.Portfolios.Performance.WindowReturn
  alias Portfolixir.Portfolios.Performance.WindowSeries

  @default_windows 8
  @max_windows 20
  @default_order "fell_less"
  @orders ~w(fell_less back_first name)
  @window_orders %{"return" => :return, "rise" => :rise, "days_back" => :days_back}

  @typedoc "The checked request."
  @type request :: %{
          universe: String.t(),
          min_depth: PeakTrough.depth(),
          windows: pos_integer(),
          include_manual: boolean(),
          order: String.t(),
          limit: pos_integer() | :all,
          today: Date.t()
        }

  @type refusal ::
          :invalid_universe
          | :invalid_min_depth
          | :invalid_windows
          | :invalid_limit
          | :invalid_order

  @doc "The order of a request that does not say."
  @spec default_order() :: String.t()
  def default_order, do: @default_order

  @doc "How many windows a request names when it does not say."
  @spec default_windows() :: pos_integer()
  def default_windows, do: @default_windows

  @doc "The most windows a request may name."
  @spec max_windows() :: pos_integer()
  def max_windows, do: @max_windows

  @doc """
  Checks a request before anything is read: `universe` as
  `Portfolixir.Crashes.Rankings.request/2` takes it; `opts` take `:min_depth`
  (`:crash`, the default, or `:dip`), `:windows` (default #{@default_windows},
  at most #{@max_windows}), `:include_manual` (default false), `:order`
  (`"fell_less"`, the default, `"back_first"`, `"name"`, or `"return:<key>"`,
  `"rise:<key>"` or `"days_back:<key>"` for one window's figure), `:limit` (a
  positive integer, or `:all`, the default) and `:today` (default
  `Portfolixir.Clock.today/0`).
  """
  @spec request(String.t(), keyword()) :: {:ok, request()} | {:error, refusal()}
  def request(universe, opts) when is_list(opts) do
    with {:ok, universe} <- Rankings.universe(universe),
         {:ok, min_depth} <- min_depth(Keyword.get(opts, :min_depth, :crash)),
         {:ok, windows} <- windows(Keyword.get(opts, :windows, @default_windows)),
         {:ok, limit} <- limit(Keyword.get(opts, :limit, :all)),
         {:ok, order} <- order(Keyword.get(opts, :order, @default_order)) do
      {:ok,
       %{
         universe: universe,
         min_depth: min_depth,
         windows: windows,
         include_manual: Keyword.get(opts, :include_manual, false) == true,
         order: order,
         limit: limit,
         today: Keyword.get_lazy(opts, :today, &Clock.today/0)
       }}
    end
  end

  defp min_depth(depth) when depth in [:crash, :dip], do: {:ok, depth}
  defp min_depth(_depth), do: {:error, :invalid_min_depth}

  defp windows(count) when is_integer(count) and count in 1..@max_windows, do: {:ok, count}
  defp windows(_count), do: {:error, :invalid_windows}

  defp limit(:all), do: {:ok, :all}
  defp limit(limit) when is_integer(limit) and limit > 0, do: {:ok, limit}
  defp limit(_limit), do: {:error, :invalid_limit}

  defp order(order) when order in @orders, do: {:ok, order}

  defp order(order) when is_binary(order),
    do: if(window_order(order), do: {:ok, order}, else: {:error, :invalid_order})

  defp order(_order), do: {:error, :invalid_order}

  # An order by one window's figure, `<figure>:<key>`, as `{figure, key}`.
  defp window_order(order) do
    with [figure, key] when key != "" <- String.split(order, ":", parts: 2),
         {:ok, field} <- Map.fetch(@window_orders, figure) do
      {field, key}
    else
      _other -> nil
    end
  end

  @doc """
  The comparison `request` names over `listing`, what
  `Portfolixir.Crashes.list_windows/1` read: its newest windows, detected ones
  and, when asked for, manual ones. `{:error, :invalid_order}` for an order by a
  window the answer does not show, `{:error, :view_not_found}` for a view that
  does not exist.
  """
  @spec compare(map(), request()) :: {:ok, map()} | {:error, :invalid_order | :view_not_found}
  def compare(listing, request) do
    windows = newest(listing, request)

    with :ok <- shown(request.order, windows),
         {:ok, securities} <- Rankings.universe_securities(request.universe, listing.benchmark) do
      {:ok, compared(windows, securities, listing, request)}
    end
  end

  defp newest(listing, request) do
    manual = if request.include_manual, do: listing.manual, else: []

    (listing.detected ++ manual)
    |> Enum.sort_by(&{&1.start, &1.trough}, fn {start_a, trough_a}, {start_b, trough_b} ->
      case Date.compare(start_a, start_b) do
        :eq -> Date.compare(trough_a, trough_b) != :lt
        order -> order == :gt
      end
    end)
    |> Enum.take(request.windows)
  end

  defp shown(order, windows) do
    case window_order(order) do
      nil ->
        :ok

      {_field, key} ->
        if Enum.any?(windows, &(&1.key == key)), do: :ok, else: {:error, :invalid_order}
    end
  end

  defp compared(windows, securities, listing, request) do
    benchmark = listing.benchmark
    spans = Enum.map(windows, &spans(&1, request.today))
    {reference, measured} = measured(benchmark, securities, spans, request.today)
    held = MapSet.new(HeldSecurities.held_ids())

    rows =
      Enum.map(measured, fn {security, cells} -> row(security, cells, spans, reference, held) end)

    shown = rows |> ordered(request.order) |> cut(request.limit)
    first = shown |> Enum.map(& &1.security.id) |> Quotes.first_dates()

    %{
      benchmark: Rankings.benchmark_read(benchmark),
      reason: listing.reason,
      universe: request.universe,
      min_depth: request.min_depth,
      order: request.order,
      windows: Enum.map(spans, &window_read/1),
      reference: reference && %{security_id: benchmark.id, cells: reference},
      rows: Enum.map(shown, &row_read(&1, first)),
      securities: length(rows),
      basis: basis(benchmark, request)
    }
  end

  defp cut(rows, :all), do: rows
  defp cut(rows, limit), do: Enum.take(rows, limit)

  # What a window is measured over: its fall and its recovery span, as the
  # lists of the window name them.
  defp spans(window, today) do
    %{
      window: window,
      key: window.key,
      fall: Rankings.span("losers", window, today),
      rebound: Rankings.span("rebounders", window, today),
      counted: window.kind == "detected" and not Rankings.provisional?(window)
    }
  end

  # The benchmark's cells and each security with its own, over one walk of the
  # stored closes; without a window there is no cell and no row.
  defp measured(nil, _securities, [], _today), do: {nil, []}
  defp measured(%Security{}, _securities, [], _today), do: {[], []}

  defp measured(benchmark, securities, spans, today) do
    oldest = spans |> Enum.map(& &1.window.start) |> Enum.min(Date)
    from = Date.add(oldest, -WindowReturn.staleness_days())

    cells =
      WindowSeries.map(List.wrap(benchmark) ++ securities, from, today, fn security, series ->
        {security, Enum.map(spans, &cell(security, &1, series))}
      end)

    if benchmark do
      [{_benchmark, reference} | measured] = cells
      {reference, measured}
    else
      {nil, cells}
    end
  end

  defp row(%Security{} = security, cells, spans, reference, held) do
    pairs = if reference, do: Enum.zip([spans, cells, reference]), else: []
    counted = for {%{counted: true}, cell, market} <- pairs, do: {cell, market}

    %{
      security: security,
      held: MapSet.member?(held, security.id),
      cells: cells,
      fell_less: count(counted, :return, &fell_less?/2),
      back_first: count(counted, :rise, &back_first?/2)
    }
  end

  # The windows in which both sides have the figure are the count's n.
  defp count(pairs, figure, counts?) do
    measured = Enum.filter(pairs, fn {cell, market} -> cell[figure] && market[figure] end)

    %{
      count: Enum.count(measured, fn {cell, market} -> counts?.(cell, market) end),
      n: length(measured)
    }
  end

  defp fell_less?(cell, market), do: Decimal.compare(cell.return, market.return) == :gt

  defp back_first?(%{back_on: nil}, _market), do: false
  defp back_first?(_cell, %{back_on: nil}), do: true
  defp back_first?(cell, market), do: Date.compare(cell.back_on, market.back_on) == :lt

  defp cell(security, span, series) do
    %{key: span.key}
    |> Map.merge(fall(Rankings.measure(security, span.fall, series)))
    |> Map.merge(rebound(Rankings.measure(security, span.rebound, series)))
  end

  defp fall({:ok, figure}), do: %{return: figure.return, return_reason: nil}

  defp fall({:error, _security, reason}),
    do: %{return: nil, return_reason: Atom.to_string(reason)}

  defp rebound({:ok, figure}) do
    figure
    |> Map.take([:back_on, :days_back, :not_yet])
    |> Map.merge(%{rise: figure.return, rise_reason: nil})
  end

  defp rebound({:error, _security, reason}),
    do: %{
      rise: nil,
      rise_reason: Atom.to_string(reason),
      back_on: nil,
      days_back: nil,
      not_yet: nil
    }

  # -- order (J5) --------------------------------------------------------------

  defp ordered(rows, order) do
    before? = before(order)

    Enum.sort(rows, fn a, b ->
      case before?.(a, b) do
        :same -> Rankings.tie_before?(a.security, b.security)
        first? -> first?
      end
    end)
  end

  defp before("name"), do: fn _a, _b -> :same end
  defp before("fell_less"), do: &by_share(&1.fell_less, &2.fell_less)
  defp before("back_first"), do: &by_share(&1.back_first, &2.back_first)

  defp before(order) do
    {field, key} = window_order(order)
    value = &sort_value(field, Enum.find(&1.cells, fn cell -> cell.key == key end))
    &by_value(value.(&1), value.(&2))
  end

  # The higher share first, compared as the fractions they are; of equal
  # shares the larger n; a row without a count last.
  defp by_share(%{n: 0}, %{n: 0}), do: :same
  defp by_share(%{n: 0}, _b), do: false
  defp by_share(_a, %{n: 0}), do: true

  defp by_share(a, b) do
    case {a.count * b.n - b.count * a.n, a.n - b.n} do
      {0, 0} -> :same
      {0, larger} -> larger > 0
      {share, _larger} -> share > 0
    end
  end

  # The figure as `{class, value}`: a figure before one not back yet, that
  # before none at all; within the figures the highest first, for the days
  # back the fewest.
  defp sort_value(:days_back, %{days_back: days}) when is_integer(days), do: {0, -days}
  defp sort_value(:days_back, %{not_yet: true}), do: {1, 0}
  defp sort_value(:days_back, _cell), do: {2, 0}

  defp sort_value(field, cell) do
    case Map.fetch!(cell, field) do
      nil -> {2, 0}
      figure -> {0, figure}
    end
  end

  defp by_value({class, a}, {class, b}) do
    case Decimal.compare(a, b) do
      :eq -> :same
      order -> order == :gt
    end
  end

  defp by_value({class_a, _a}, {class_b, _b}), do: class_a < class_b

  # -- the reads ---------------------------------------------------------------

  defp window_read(%{window: window, rebound: rebound, counted: counted}) do
    window
    |> Rankings.window_read()
    |> Map.merge(%{
      counted: counted,
      measured_to: rebound.measured_to,
      rise_provisional: rebound.provisional,
      completes_on: rebound.completes_on
    })
  end

  defp row_read(row, first) do
    row
    |> Map.put(:first_close_on, Map.get(first, row.security.id))
    |> Map.put(:security, Rankings.security_read(row.security))
  end

  # -- the computation basis (AGENTS.md; ADR-0058 §6, J3 to J5) ----------------

  defp basis(benchmark, request) do
    Map.merge(Rankings.shared_basis(benchmark, request.universe), %{
      rule: PeakTrough.rule(),
      threshold: PeakTrough.threshold(request.min_depth),
      min_depth: Atom.to_string(request.min_depth),
      window:
        "a cell's return from its window's start to its trough, its rise from the security's " <>
          "own low between them to measured_to; both dates and measured_to stand with the window",
      windows:
        "the newest #{request.windows} by their start, newest first; detected ones" <>
          if(request.include_manual,
            do: " and the manual ones a person drew",
            else: " only, a manual one is shown on request"
          ),
      cells:
        "the figures the lists of the same window answer: return is the EUR price return from " <>
          "the window's start to its trough by WindowReturn.price_return/3, rise the return " <>
          "from the security's own low between them to measured_to, days_back and back_on when " <>
          "it was back at its close at the start; a figure that cannot be measured is null " <>
          "with its reason; a price return: distributions are not counted",
      reference: "the crash benchmark's own row, measured by the same rule and functions",
      counts:
        "over the finished windows (counted true) in which both the security and the crash " <>
          "benchmark have the figure, whose number is n: fell_less counts a return above the " <>
          "benchmark's, an equal one is not less; back_first counts a back_on on an earlier " <>
          "day than the benchmark's, the same day is not earlier and one not back yet is in n " <>
          "alone. A window that still runs is not counted, because its trough can move, nor a " <>
          "manual one, because its dates may have been chosen after the outcome. No average, " <>
          "grade or rank is formed across windows",
      order: request.order,
      order_rule:
        "fell_less and back_first by count / n, highest first, of equal shares the larger n; " <>
          "return and rise of a window highest first, days_back fewest first, then not yet " <>
          "back; a row without the figure last; then the name, case-folded, the ISIN, the " <>
          "ticker, the WKN, the currency and the creation time. An order is the caller's " <>
          "choice, not a rank",
      provisional:
        "a window not yet recovered is provisional, its trough the lowest close so far; " <>
          "rise_provisional says that the recovery span has not ended, measured_to to which " <>
          "day the rise beside it is measured"
    })
  end
end
