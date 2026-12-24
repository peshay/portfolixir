defmodule Portfolixir.Tax.Budget do
  @moduledoc """
  The two figures derived from a recorded statement, and their roll-up across
  institutions (ADR-0031 §5). Pure — no Repo, no clock (the caller injects
  `today`), no config.

      allowance_remaining  = allowance_granted − allowance_used
      tax_free_trim_budget = loss_pot_equities + loss_pot_other + allowance_remaining

  `tax_free_trim_budget` is the number this feature exists for: the volume of
  realised **equity** gain still free of Kapitalertragsteuer at that
  institution. Both loss pots count (amendment of 2026-12-24): of their losses,
  section 20(6) EStG restricts only those from shares, so the general pot
  offsets a gain from shares too. That rule was read in commentaries and not
  confirmed by a tax adviser; `computation_basis/0` and the Tax page say so.

  Two honesty rules bind the figure's presentation, and both are encoded here
  rather than left to the caller:

  - it is always stated **with its `as_of` date**, and `stale?/2` marks it once
    a later day exists in which investment income can have landed — dividends
    and interest consume the general loss pot and the allowance
    chronologically, so both decay with no action by the maintainer;
  - it is a **decision input, never an instruction**. The ADR-0023 boundary
    holds unchanged: nothing here creates, stores or transmits an order.

  The roll-up is only correct when a snapshot exists for every institution, so
  it always reports which institutions it covers and is marked incomplete when
  a configured allowance order has no matching snapshot for the year.
  """

  alias Portfolixir.Tax.Parameters
  alias Portfolixir.Tax.StatementSnapshot

  @type roll_up :: %{
          holder: String.t(),
          tax_year: integer(),
          institutions: [String.t()],
          agent_institutions: [String.t()],
          as_of: Date.t() | nil,
          loss_pot_equities: Decimal.t(),
          loss_pot_other: Decimal.t(),
          allowance_granted: Decimal.t(),
          allowance_used: Decimal.t(),
          allowance_remaining: Decimal.t(),
          tax_free_trim_budget: Decimal.t(),
          allowance_ceiling: Decimal.t() | nil,
          complete?: boolean(),
          missing_institutions: [String.t()]
        }

  @doc "Allowance granted minus allowance used, for one recorded statement."
  @spec allowance_remaining(StatementSnapshot.t()) :: Decimal.t()
  def allowance_remaining(%StatementSnapshot{} = snapshot) do
    Decimal.sub(snapshot.allowance_granted, snapshot.allowance_used)
  end

  @doc """
  Both unused loss pots plus the remaining allowance: the realised equity gain
  still free of Kapitalertragsteuer at that institution, as of the statement's
  date.
  """
  @spec tax_free_trim_budget(StatementSnapshot.t()) :: Decimal.t()
  def tax_free_trim_budget(%StatementSnapshot{} = snapshot) do
    snapshot.loss_pot_equities
    |> Decimal.add(snapshot.loss_pot_other)
    |> Decimal.add(allowance_remaining(snapshot))
  end

  @doc """
  What the roll-up's `tax_free_trim_budget` is computed from, for the payloads
  that carry it: its formula, its input, its window, what a gap does to it and
  the reading of the law it rests on (ADR-0031, amendment of 2026-12-24).
  """
  @spec computation_basis() :: %{atom() => String.t()}
  def computation_basis do
    %{
      tax_free_trim_budget:
        "loss_pot_equities + loss_pot_other + allowance_remaining: the realised equity " <>
          "gain still free of Kapitalertragsteuer",
      input_series:
        "the latest recorded statement of each institution for the holder and tax_year, " <>
          "its recorded amounts summed; nothing is derived from holdings or trades",
      window: "the tax_year, each statement as of its own date; as_of is the oldest of them",
      gaps:
        "an institution in missing_institutions has no statement and adds nothing " <>
          "(complete is then false); a booking after a statement is not taken off, " <>
          "staleness counts those after as_of",
      assumptions:
        "of the losses in the two pots, section 20(6) EStG restricts only those from " <>
          "shares, so the general pot (loss_pot_other) offsets a gain from shares too; " <>
          "read in commentaries, not confirmed by a tax adviser"
    }
  end

  @doc """
  Whether the budget derived from `snapshot` may already be out of date on
  `today` — true as soon as a later day exists, because dividends and interest
  consume the allowance chronologically without any action by the maintainer.
  """
  @spec stale?(StatementSnapshot.t(), Date.t()) :: boolean()
  def stale?(%StatementSnapshot{as_of: as_of}, %Date{} = today) do
    Date.compare(today, as_of) == :gt
  end

  @doc """
  Rolls the latest snapshot per institution up to one `(holder, tax_year)`
  view.

  `latest` carries exactly one snapshot per institution — the latest — and
  `missing_institutions` the institutions the holder has a configured
  allowance order for with no snapshot for the year. Which rows are the same
  institution is the database's decision (E25 S6, G21): the caller
  (`Portfolixir.Tax.holder_summary/2`) groups both by the folded key the
  unique indexes use, so nothing here folds a name. A missing institution
  makes the roll-up incomplete, and it says so rather than quietly summing a
  partial picture.
  """
  @spec roll_up([StatementSnapshot.t()], [String.t()], Parameters.t() | nil, String.t()) ::
          roll_up()
  def roll_up(latest, missing_institutions, parameters, assessment_type) do
    covered = Enum.map(latest, & &1.institution)
    missing = Enum.sort(missing_institutions)

    %{
      holder: holder_of(latest),
      tax_year: tax_year_of(latest),
      institutions: Enum.sort(covered),
      # K12 (T-16): the covered institutions whose counted statement the
      # agent recorded or corrected last, which the basis line marks.
      agent_institutions:
        latest
        |> Enum.filter(&StatementSnapshot.agent_written?/1)
        |> Enum.map(& &1.institution)
        |> Enum.sort(),
      as_of: oldest_as_of(latest),
      loss_pot_equities: sum_field(latest, :loss_pot_equities),
      loss_pot_other: sum_field(latest, :loss_pot_other),
      allowance_granted: sum_field(latest, :allowance_granted),
      allowance_used: sum_field(latest, :allowance_used),
      allowance_remaining: sum_by(latest, &allowance_remaining/1),
      tax_free_trim_budget: sum_by(latest, &tax_free_trim_budget/1),
      allowance_ceiling: ceiling_for(parameters, assessment_type),
      complete?: missing == [],
      missing_institutions: missing
    }
  end

  # The roll-up is only as current as its oldest component: quoting the newest
  # as-of would overstate how fresh the summed number is.
  defp oldest_as_of([]), do: nil
  defp oldest_as_of(snapshots), do: snapshots |> Enum.map(& &1.as_of) |> Enum.min(Date)

  defp holder_of([]), do: nil
  defp holder_of([snapshot | _rest]), do: snapshot.holder

  defp tax_year_of([]), do: nil
  defp tax_year_of([snapshot | _rest]), do: snapshot.tax_year

  defp sum_field(snapshots, field), do: sum_by(snapshots, &Map.fetch!(&1, field))

  defp sum_by(snapshots, fun) do
    Enum.reduce(snapshots, Decimal.new(0), fn snapshot, acc ->
      Decimal.add(acc, fun.(snapshot))
    end)
  end

  defp ceiling_for(nil, _assessment_type), do: nil
  defp ceiling_for(%Parameters{} = parameters, "joint"), do: parameters.saver_allowance_joint
  defp ceiling_for(%Parameters{} = parameters, _single), do: parameters.saver_allowance_single
end
