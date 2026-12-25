defmodule Portfolixir.Portfolios.Performance.IRR do
  @moduledoc """
  Money-weighted return (IRR / XIRR) over the same daily series and external
  flows that `Portfolixir.Portfolios.Performance.summarise/2` already produces.

  Where TTWROR neutralises the timing of deposits and withdrawals, the IRR is
  the single annualised rate `r` that discounts every dated cashflow back to
  zero:

      NPV(r) = Σ cf_i / (1 + r) ^ (days_i / 365) = 0

  The cashflow vector is derived from a period summary: the value at the start
  of the period is the first outflow, or an inflow where it is below zero, as a
  debt is money received (#1710), each external `flow` on its date is an
  outflow (money put in) or inflow (money taken out), and the period's
  `end_value` is the final inflow. What entered or left the total that day for
  want of an exchange rate counts with the flow (`Unrated.money_in/1`;
  ADR-0034, amendment of 2026-12-24, #1690). The sign convention mirrors the
  series' `flow` (positive = money entering the portfolio), so a contribution
  is a negative cashflow from the investor's point of view and the terminal
  value is a positive one.

  ## Decimal vs. float

  Money inputs stay `Decimal` end to end. Fractional exponentiation
  (`(1 + r) ^ (days / 365)`) is impractical in pure `Decimal`, so the numeric
  root-find converts the cashflow amounts to floats **only at the solver
  boundary** and returns the solved rate as a `Decimal` rounded to six decimal
  places. This is consistent with the project rule that floats are forbidden
  for *persisted financial values*: the IRR is a derived, displayed ratio, not
  a stored money value, and nothing about the cashflows themselves is kept as a
  float.

  ## Method (ADR-0034)

  Newton's method from guess `0.1` with the analytic derivative, falling back
  to bisection on the bracket `(−0.999999, +10]` when Newton leaves the
  domain, hits a flat derivative, or exhausts its budget. The fallback needs
  a sign change of `NPV` across the bracket ends; without one there is no
  rate to invent. Day count is Act/365, tolerance `1e-7` on `|NPV|`
  (Excel-compatible), iteration cap 200. Deterministic given the same inputs
  and options.

  **Large flows** (ADR-0034 amendment of 2026-10-02, #1031): the tolerance is
  absolute, and the one float step cannot meet it once the amounts run to
  about `1e8`. So when the largest absolute cashflow exceeds one million,
  every cashflow is multiplied by `1,000,000 ÷ that amount`, in `Decimal`,
  before the float step, and kept to 18 decimal places, far below what a
  float carries next to a million. The rate is scale-free, so the root is the
  same root. Under that threshold nothing is scaled, so every figure for
  flows up to a million is the one it was, by construction. No rate is ever
  at or below `−1`: one that rounds there is returned as `−0.999999`, the
  bracket's own floor.

  ## The period rate of a short window (ADR-0034 §2)

  A window under a year shows the period MWR, `(1 + r) ^ (days / 365) − 1`,
  because a year of such days explodes: +2.5 % in one day is 820,000 % a
  year, and -30 % in a week is a hair above `−1`. So the annual solve's
  limits must not decide whether the period has a rate. Where that solve
  finds none, the same solver runs once more with the days the flows span as
  its time unit, in which the root is the move itself. That root counts only
  where it is the one rate that solves the flows; where several can, none is
  invented. Both figures come from the one unrounded root, each rounded once.
  The annual rate is `nil` above 1000 (100,000 % a year), Newton's own limit.

  **Days without money** (ADR-0034, amendment of 2026-12-24; #1647, #1670).
  The MWR is the rate compounded over every day of the window. Where the
  window held no money on some of them (a view whose first position was bought
  inside the window, a portfolio paid out before its end), the rate of the
  days with money is compounded over the days without: 1 % in three days
  reads 224.6 % for a year to date, the explosion §2 keeps off the screen. So
  the MWR is `nil`, with `:days_without_money` as its reason, where more than
  one in twenty of the window's days were without money: in every window under
  a year (`under_a_year?/1`), and in a window of any length where only the
  second solve found the rate. The irr is not touched, but for a window that
  opens below zero: with that many days without money it has neither figure,
  because their rate is the debt's (amendment of 2026-12-25, #1710).

  There is no rate in every degenerate case: fewer than two cashflows, all
  flows the same sign, one shared date, an amount outside the range the one
  float step carries (a non-zero magnitude below #{"1e-300"} or above
  #{"1e300"}, which only implausible stored data reaches), no root found by
  either method within `max_iterations`, an annual rate above 1000. The solver
  never raises; `solve/2` names the reason (E25 S4, G12).
  """

  alias Portfolixir.Portfolios.Performance.Unrated

  @type cashflow :: {Date.t(), Decimal.t()}
  @type reason ::
          :too_few_cashflows | :no_sign_change | :single_date | :amount_out_of_range | :no_root
  @typedoc "Why a period summary has no `mwr`."
  @type mwr_reason :: reason() | :days_without_money

  @zero Decimal.new("0")
  @days_per_year 365.0
  @scale 6

  @default_lower -0.999999
  @default_upper 10.0
  @default_tolerance 1.0e-7
  @default_max_iterations 200
  @newton_guess 0.1
  # Newton stays inside (−1, 1e3]: below −1 the NPV is undefined, and beyond
  # 1000 (100,000% p.a.) a "root" is a numeric artefact, not a return. An
  # annual rate restated from a shorter time unit keeps the same limit.
  @newton_max_rate 1.0e3
  # The magnitudes the solver's float step carries with room to sum and
  # discount: a non-zero amount outside them is not converted (E25 S4, G12).
  @min_amount Decimal.new("1e-300")
  @max_amount Decimal.new("1e300")
  # ADR-0034 amendment 2026-10-02: the largest flow the solver takes as it
  # is, and the places a scaled flow keeps (a million carries 7 integer
  # digits; 7 + 18 stays inside Decimal's 28-digit context).
  @scale_threshold Decimal.new("1000000")
  @scaled_places 18
  @floor_rate Decimal.new("-0.999999")
  # ADR-0034 amendment 2026-12-24: the days of a window among which one
  # without money takes no figure away.
  @days_per_idle_day 20

  @doc """
  Computes both money-weighted figures of a period summary (a `summarise/2`
  result): `irr`, the rate per year, and `mwr`, the same rate over the days
  from the summary's `start_date` to its `end_date`, not annualized (ADR-0034
  §2), with `mwr_reason`, why there is no `mwr`, `nil` where there is one.

  Builds the cashflow vector from the summary's `start_value`, daily `series`
  flows and `end_value`, then solves `NPV(r) = 0`. Each figure is a
  `Decimal.t()` or `nil`. `irr` alone is `nil` where the year's rate lies
  above 1000; `mwr` alone is `nil`, for `:days_without_money`, where the
  `value`s of the `series` say that the window held no money on more than one
  in twenty of its days, and both are where it opens below zero as well.

  Options (all injectable for deterministic tests):

    * `:max_iterations` — per-method iteration budget, Newton and the
      bisection fallback each (default #{@default_max_iterations}).
    * `:tolerance` — `|NPV|` accepted as a root (default #{@default_tolerance}).
    * `:bracket` — `{lower, upper}` fallback-bisection rate bounds
      (default `{#{@default_lower}, #{@default_upper}}`).
  """
  @spec for_summary(map(), keyword()) :: %{
          irr: Decimal.t() | nil,
          mwr: Decimal.t() | nil,
          mwr_reason: mwr_reason() | nil
        }
  def for_summary(summary, opts \\ []) when is_map(summary) do
    with {:ok, root} <- root(cashflows(summary), opts), :ok <- judged_by_money(summary) do
      root |> period(summary) |> Map.put(:irr, annual(root))
    else
      {:error, reason} -> %{irr: nil, mwr: nil, mwr_reason: reason}
    end
  end

  # A window that opens below zero and stays there for more than a few days has
  # the rate of its debt (ADR-0034, amendment of 2026-12-25).
  defp judged_by_money(%{start_value: start_value} = summary) do
    if Decimal.negative?(start_value) and idle?(summary),
      do: {:error, :days_without_money},
      else: :ok
  end

  @doc """
  Whether a window is shorter than a year (ADR-0034 §2), so that its `mwr` is
  read and not its `irr`: fewer than 365 days, the first and the last one
  counted, so a calendar year is a year.
  """
  @spec under_a_year?(map() | nil) :: boolean()
  def under_a_year?(%{start_date: %Date{} = start_date, end_date: %Date{} = end_date}),
    do: Date.diff(end_date, start_date) + 1 < 365

  def under_a_year?(_window), do: false

  # The window's own rate: the root restated for the window's days, unless it
  # would be stretched over days without money (ADR-0034, amendment of
  # 2026-12-24).
  defp period({_rate, unit} = root, summary) do
    if (unit != @days_per_year or under_a_year?(summary)) and idle?(summary) do
      %{mwr: nil, mwr_reason: :days_without_money}
    else
      days = Date.diff(summary.end_date, summary.start_date)
      mwr = root |> rate_over(days) |> finalize()
      %{mwr: mwr, mwr_reason: if(is_nil(mwr), do: :no_root)}
    end
  end

  # Without money at the end of more than one in twenty of the days before the
  # window's last: the money may leave, or be lost, on the last day itself.
  defp idle?(%{series: series, start_date: start_date, end_date: end_date}) do
    idle_days =
      Enum.count(series, fn
        %{date: ^end_date} -> false
        %{value: %Decimal{} = value} -> Decimal.compare(value, @zero) != :gt
        _without_value -> false
      end)

    idle_days * @days_per_idle_day > Date.diff(end_date, start_date)
  end

  @doc """
  Solves `NPV(r) = 0` for an explicit list of dated cashflows, per year.

  Each cashflow is `{Date.t(), Decimal.t()}`; a positive amount is an inflow to
  the investor. Returns `{:ok, rate}`, or `{:error, reason}` naming why there
  is no rate: `:too_few_cashflows`, `:no_sign_change`, `:single_date`,
  `:amount_out_of_range` or `:no_root` (an annual rate above 1000 among
  them). `for_summary/2`'s options.
  """
  @spec solve([cashflow()], keyword()) :: {:ok, Decimal.t()} | {:error, reason()}
  def solve(cashflows, opts \\ []) do
    with {:ok, root} <- root(cashflows, opts) do
      case annual(root) do
        %Decimal{} = rate -> {:ok, rate}
        nil -> {:error, :no_root}
      end
    end
  end

  # The unrounded root and the days of the time unit it was solved in. The
  # annual solve comes first, so a rate it finds is the one it always was.
  defp root(cashflows, _opts) when length(cashflows) < 2, do: {:error, :too_few_cashflows}

  defp root(cashflows, opts) do
    cond do
      not sign_change?(cashflows) ->
        {:error, :no_sign_change}

      single_dated?(cashflows) ->
        {:error, :single_date}

      true ->
        with {:ok, flows} <- numeric_flows(cashflows) do
          annual_root(flows, opts) || span_root(flows, opts) || {:error, :no_root}
        end
    end
  end

  # One shared date gives money no time to weight: NPV is constant in r, so
  # a zero constant would let Newton hand back its 10% guess as a "root"
  # (ADR-0034: no root is invented) and a non-zero constant has none.
  defp single_dated?([{date, _amount} | rest]),
    do: Enum.all?(rest, fn {other, _amount} -> other == date end)

  defp annual_root(flows, opts) do
    points = Enum.map(flows, fn {day, amount} -> {day / @days_per_year, amount} end)
    rate = solve_points(points, opts)
    if rate, do: {:ok, {rate, @days_per_year}}
  end

  defp span_root(flows, opts) do
    {{first, _}, {last, _}} = Enum.min_max_by(flows, fn {day, _amount} -> day end)
    span = last - first
    points = Enum.map(flows, fn {day, amount} -> {(day - first) / span, amount} end)
    rate = solve_points(points, opts)
    tolerance = Keyword.get(opts, :tolerance, @default_tolerance)
    if rate && only_rate?(points, rate, tolerance), do: {:ok, {rate, span}}
  end

  # A root is the only one above −1 where the money invested, grown at it and
  # moved by each flow, is never below zero before the last date: a higher
  # rate then leaves more of it at every later date and a lower one less, so
  # no other rate reaches the end value. In flows: the discounted ones up to
  # every date before the last sum to zero or less, to the tolerance the root
  # itself was accepted with: where all the money is out before the last date,
  # that sum is the solver's remainder, and its sign says nothing. The sort
  # puts a day's money in (negative) before its money out.
  defp only_rate?(points, rate, tolerance) do
    points
    |> Enum.filter(fn {time, _amount} -> time < 1.0 end)
    |> Enum.sort()
    |> Enum.scan(0.0, fn {time, amount}, sum -> sum + amount / :math.pow(1.0 + rate, time) end)
    |> Enum.all?(&(&1 <= tolerance))
  end

  # The root restated for a number of days: (1 + rate)^(days / unit) − 1.
  # nil where that leaves the float range (E25 S4, G12), never a raise.
  defp rate_over({rate, unit}, days) when days == unit, do: rate

  defp rate_over({rate, unit}, days) do
    :math.pow(1.0 + rate, days / unit) - 1.0
  rescue
    ArithmeticError -> nil
  end

  defp annual(root) do
    rate = rate_over(root, @days_per_year)
    if rate && rate <= @newton_max_rate, do: finalize(rate)
  end

  @doc """
  Derives the cashflow vector from a period summary.

  Exposed for testing the sign convention directly.
  """
  @spec cashflows(map()) :: [cashflow()]
  def cashflows(%{series: series, start_value: start_value, end_value: end_value} = summary) do
    start_date = Map.get(summary, :start_date)
    end_date = Map.get(summary, :end_date)

    initial = initial_flow(start_date, start_value)
    contributions = Enum.flat_map(series, &flow_cashflow/1)
    terminal = terminal_flow(end_date, series, end_value)

    initial ++ contributions ++ terminal
  end

  def cashflows(_summary), do: []

  # The opening value was put in; one below zero, a debt, was received (#1710).
  defp initial_flow(%Date{} = date, %Decimal{} = start_value) do
    if Decimal.equal?(start_value, @zero), do: [], else: [{date, Decimal.negate(start_value)}]
  end

  defp initial_flow(_date, _start_value), do: []

  # A day's money is entering (+) or leaving (−) the portfolio; from the
  # investor's side that is a contribution (−) or a withdrawal (+).
  defp flow_cashflow(%{date: %Date{} = date, flow: %Decimal{}} = point) do
    money = Unrated.money_in(point)
    if Decimal.equal?(money, @zero), do: [], else: [{date, Decimal.negate(money)}]
  end

  defp flow_cashflow(_point), do: []

  defp terminal_flow(%Date{} = end_date, _series, %Decimal{} = end_value) do
    [{end_date, end_value}]
  end

  defp terminal_flow(nil, [_ | _] = series, %Decimal{} = end_value) do
    [{List.last(series).date, end_value}]
  end

  defp terminal_flow(_end_date, _series, _end_value), do: []

  defp sign_change?(cashflows) do
    signs =
      cashflows
      |> Enum.map(fn {_date, amount} -> Decimal.compare(amount, @zero) end)
      |> Enum.reject(&(&1 == :eq))
      |> Enum.uniq()

    length(signs) > 1
  end

  defp solve_points(points, opts) do
    tolerance = Keyword.get(opts, :tolerance, @default_tolerance)
    max_iterations = Keyword.get(opts, :max_iterations, @default_max_iterations)

    case attempt_newton(points, tolerance, max_iterations) do
      {:ok, rate} -> rate
      :error -> solve_bracketed(points, opts, tolerance, max_iterations)
    end
  end

  # A pathological Newton trajectory can overflow or underflow `:math.pow`
  # before the domain guard catches it (century-scale spans near rate −1).
  # That is a failed attempt, not a failed solve — the bracketed fallback
  # still gets its turn.
  defp attempt_newton(points, tolerance, max_iterations) do
    newton(points, @newton_guess, tolerance, max_iterations)
  rescue
    ArithmeticError -> :error
  end

  defp solve_bracketed(points, opts, tolerance, max_iterations) do
    {lower, upper} = Keyword.get(opts, :bracket, {@default_lower, @default_upper})
    npv_lower = npv(points, lower)
    npv_upper = npv(points, upper)

    if bracketed?(npv_lower, npv_upper) do
      bisect(points, lower, upper, npv_lower, tolerance, max_iterations)
    else
      nil
    end
  rescue
    # The bracket's lower end suffers the same century-scale underflow;
    # "no IRR" is the honest answer, never a raise.
    ArithmeticError -> nil
  end

  # Newton–Raphson on the float NPV: quadratic near a root, and the only path
  # to roots the fallback bracket cannot see (same-sign ends, rates above the
  # bracket). Leaves cleanly on a flat derivative or a step outside (−1, 1e3].
  defp newton(_points, _rate, _tolerance, 0), do: :error

  defp newton(points, rate, tolerance, iterations)
       when rate > -1.0 and rate <= @newton_max_rate do
    value = npv(points, rate)

    if abs(value) <= tolerance do
      {:ok, rate}
    else
      case npv_derivative(points, rate) do
        slope when slope == 0.0 -> :error
        slope -> newton(points, rate - value / slope, tolerance, iterations - 1)
      end
    end
  end

  defp newton(_points, _rate, _tolerance, _iterations), do: :error

  defp npv_derivative(points, rate) do
    base = 1.0 + rate

    Enum.reduce(points, 0.0, fn {time, amount}, acc ->
      acc - time * amount / :math.pow(base, time + 1.0)
    end)
  end

  # Converts the dated Decimal cashflows to `{days_from_first, amount_float}`
  # once, at the solver boundary; the solver then works purely on floats.
  # An amount the float step cannot carry is refused here, before the
  # conversion would raise (E25 S4, G12). The range is read on the flows as
  # given, so the degenerate reasons are the ones they were; the scaling
  # comes after it and before the float step.
  defp numeric_flows(cashflows) do
    {first_date, _amount} = hd(cashflows)

    if Enum.all?(cashflows, fn {_date, amount} -> float_range?(amount) end) do
      {:ok,
       cashflows
       |> scaled()
       |> Enum.map(fn {date, amount} ->
         {Date.diff(date, first_date), Decimal.to_float(amount)}
       end)}
    else
      {:error, :amount_out_of_range}
    end
  end

  @doc false
  # ADR-0034 amendment 2026-10-02 (#1031): above a largest flow of one
  # million, every flow is scaled so the largest is one million, in Decimal.
  # The places kept turn a flow that scales below the float range into a
  # zero, never a raise. Such a flow is at least 1e18 times smaller than the
  # largest: only at a rate close to -1, where discounting magnifies a late
  # flow, could it have moved the root, and amounts that far apart lie beyond
  # what the ledger's columns hold. Public for its test only.
  @spec scaled([cashflow()]) :: [cashflow()]
  def scaled(cashflows) do
    largest =
      cashflows
      |> Enum.map(fn {_date, amount} -> Decimal.abs(amount) end)
      |> Enum.max(Decimal)

    if Decimal.compare(largest, @scale_threshold) == :gt do
      factor = Decimal.div(@scale_threshold, largest)

      Enum.map(cashflows, fn {date, amount} ->
        {date, amount |> Decimal.mult(factor) |> Decimal.round(@scaled_places)}
      end)
    else
      cashflows
    end
  end

  defp float_range?(%Decimal{} = amount) do
    magnitude = Decimal.abs(amount)

    Decimal.equal?(magnitude, @zero) or
      (Decimal.compare(magnitude, @min_amount) != :lt and
         Decimal.compare(magnitude, @max_amount) != :gt)
  end

  defp npv(points, rate) do
    base = 1.0 + rate

    Enum.reduce(points, 0.0, fn {time, amount}, acc ->
      acc + amount / :math.pow(base, time)
    end)
  end

  # A valid bracket must straddle the root: one end's NPV positive, the other
  # negative (a zero at an end is already the root).
  defp bracketed?(npv_lower, npv_upper) do
    npv_lower == 0.0 or npv_upper == 0.0 or npv_lower * npv_upper < 0.0
  end

  # Exhausting the iteration budget without reaching the tolerance is treated
  # as non-convergence: no IRR rather than a half-solved guess.
  defp bisect(_points, _lower, _upper, _npv_lower, _tolerance, 0), do: nil

  defp bisect(points, lower, upper, npv_lower, tolerance, iterations) do
    mid = (lower + upper) / 2.0
    npv_mid = npv(points, mid)

    cond do
      abs(npv_mid) <= tolerance ->
        mid

      npv_lower * npv_mid < 0.0 ->
        bisect(points, lower, mid, npv_lower, tolerance, iterations - 1)

      true ->
        bisect(points, mid, upper, npv_mid, tolerance, iterations - 1)
    end
  end

  # A root a hair below zero rounds to a signed zero (`-0.000000`), which
  # reads as "-0" on the wire and is not a return: a zero is a zero. A rate
  # is never at or below −1 (ADR-0034 amendment 2026-10-02): one that rounds
  # there is the bracket's floor, −0.999999.
  defp finalize(nil), do: nil

  defp finalize(rate) do
    rounded =
      rate
      |> Decimal.from_float()
      |> Decimal.round(@scale)

    cond do
      Decimal.equal?(rounded, @zero) -> Decimal.round(@zero, @scale)
      Decimal.compare(rounded, @floor_rate) == :lt -> @floor_rate
      true -> rounded
    end
  end
end
