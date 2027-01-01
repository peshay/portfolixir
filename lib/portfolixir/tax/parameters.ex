defmodule Portfolixir.Tax.Parameters do
  @moduledoc """
  Year-scoped statutory tax parameters (ADR-0031 §3): the rates and
  Sparer-Pauschbetrag ceilings in force for one `(jurisdiction, tax_year)`.

  These are data, not constants, because the law is not constant — the
  Sparer-Pauschbetrag rose from 801/1602 € to 1000/2000 € in 2023. The
  consistency engine (story 19.4) takes the row for the statement's year as an
  argument and hardcodes nothing, so a correctly transcribed pre-2023 statement
  validates against the ceiling that actually applied to it.

  Rates are stored as fractions in `[0, 1)` — `0.25`, never `25`. The church's
  rates are a list, and a list column has no scale of its own, so the changeset
  gives each of them the scale of the other rates and bounds their number
  (#1504): one write stored a list of any length whose elements each took
  thousands of decimal places, twice more in its journal entry.

  `built_in` marks a row written by the seed migration. It is not castable from
  user input: an operator correcting a seeded year keeps the marker, so the
  rollback still recognises the row as one the seed put there.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Portfolixir.Input.Blank
  alias Portfolixir.Input.BoundedDecimal

  @type t :: %__MODULE__{}

  # The `numeric(precision, scale)` of each bounded column (ADR-0016 §2).
  @rate_column {6, 4}
  @allowance_column {20, 6}

  # Church tax is the states' law: one rate for each of the sixteen at most.
  @max_church_tax_rates 16

  @jurisdictions ~w(DE)
  @min_tax_year 1990
  @max_tax_year 2200

  schema "tax_parameters" do
    field(:jurisdiction, :string, default: "DE")
    field(:tax_year, :integer)
    field(:capital_gains_tax_rate, :decimal)
    field(:solidarity_surcharge_rate, :decimal)
    field(:saver_allowance_single, :decimal)
    field(:saver_allowance_joint, :decimal)
    field(:church_tax_rates, {:array, :decimal}, default: [])
    field(:built_in, :boolean, default: false)

    timestamps()
  end

  @doc """
  Builds a parameters changeset for an operator write. `built_in` stays out of
  the cast list on purpose — only the seed sets it.
  """
  def changeset(parameters, attrs) do
    parameters
    |> cast(attrs, [
      :jurisdiction,
      :tax_year,
      :capital_gains_tax_rate,
      :solidarity_surcharge_rate,
      :saver_allowance_single,
      :saver_allowance_joint
    ])
    |> Blank.as_null([:jurisdiction])
    # A blank is no list and no rate (H30): read as an empty value it would
    # clear the year's stored rates, or drop out of the list unseen.
    |> cast(attrs, [:church_tax_rates], empty_values: [])
    |> validate_common()
  end

  defp validate_common(changeset) do
    changeset
    |> validate_required([
      :jurisdiction,
      :tax_year,
      :capital_gains_tax_rate,
      :solidarity_surcharge_rate,
      :saver_allowance_single,
      :saver_allowance_joint,
      # A null list is a field error (H30), not a failed write: no rates is
      # the empty list.
      :church_tax_rates
    ])
    |> validate_inclusion(:jurisdiction, @jurisdictions)
    # E25 S4 (G16, G17): each amount rounded to its column and bounded by it
    # before the range checks, so the value checked is the value stored.
    |> BoundedDecimal.bound_to_column(:capital_gains_tax_rate, @rate_column)
    |> BoundedDecimal.bound_to_column(:solidarity_surcharge_rate, @rate_column)
    |> BoundedDecimal.bound_to_column(:saver_allowance_single, @allowance_column)
    |> BoundedDecimal.bound_to_column(:saver_allowance_joint, @allowance_column)
    |> validate_number(:tax_year,
      greater_than_or_equal_to: @min_tax_year,
      less_than_or_equal_to: @max_tax_year
    )
    |> validate_rate(:capital_gains_tax_rate)
    |> validate_rate(:solidarity_surcharge_rate)
    |> validate_non_negative(:saver_allowance_single)
    |> validate_non_negative(:saver_allowance_joint)
    |> bound_rate_list(:church_tax_rates)
    |> validate_rate_list(:church_tax_rates)
    |> unique_constraint([:jurisdiction, :tax_year],
      name: :tax_parameters_jurisdiction_tax_year_index
    )
    |> check_constraint(:capital_gains_tax_rate, name: :tax_parameters_rates_check)
    |> check_constraint(:saver_allowance_single, name: :tax_parameters_allowances_check)
    |> check_constraint(:tax_year, name: :tax_parameters_tax_year_check)
    |> check_constraint(:jurisdiction, name: :tax_parameters_jurisdiction_check)
  end

  defp validate_rate(changeset, field) do
    validate_change(changeset, field, fn ^field, value ->
      if rate?(value),
        do: [],
        else: [{field, "must be a fraction between 0 and 1 (0.25, not 25)"}]
    end)
  end

  # The scalar rates' `BoundedDecimal.bound_to_column/3` for a list: each rate
  # is rounded to the scale before the range is checked. Its magnitude needs no
  # check of its own, a rate lies below 1.
  defp bound_rate_list(changeset, field) do
    {_precision, scale} = @rate_column

    update_change(changeset, field, fn rates ->
      Enum.map(rates, fn
        %Decimal{} = rate -> BoundedDecimal.round_to_scale(rate, scale)
        no_rate -> no_rate
      end)
    end)
  end

  defp validate_rate_list(changeset, field) do
    validate_change(changeset, field, fn ^field, values ->
      cond do
        length(values) > @max_church_tax_rates ->
          [
            {field,
             {"must hold at most %{count} rates",
              count: @max_church_tax_rates, validation: :length, kind: :max}}
          ]

        Enum.all?(values, &rate?/1) ->
          []

        true ->
          [{field, "must all be fractions between 0 and 1 (0.09, not 9)"}]
      end
    end)
  end

  defp validate_non_negative(changeset, field) do
    validate_change(changeset, field, fn ^field, value ->
      if Decimal.compare(value, 0) == :lt, do: [{field, "must not be negative"}], else: []
    end)
  end

  defp rate?(%Decimal{} = value) do
    Decimal.compare(value, 0) != :lt and Decimal.compare(value, 1) == :lt
  end

  # A null element is no rate either (H30): a field error, not a crash.
  defp rate?(_value), do: false
end
