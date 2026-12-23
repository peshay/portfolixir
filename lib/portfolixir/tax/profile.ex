defmodule Portfolixir.Tax.Profile do
  @moduledoc """
  The taxpayer situation in force from a date (ADR-0031 §3): church-tax
  liability and rate, and whether the single or joint Sparer-Pauschbetrag
  ceiling applies.

  Effective-dated per `(holder, valid_from)` rather than mutable, because state,
  marital status and church membership change **on a date** and must not rewrite
  the past. `Portfolixir.Tax.profile_in_force/2` resolves the row with the
  greatest `valid_from <= on_date` — never an exact match — and story 19.3
  freezes the resolved church-tax rate onto the snapshot row, so a later profile
  edit changes future prefills and never a recorded transcription.

  Church-tax liability defaults to **not liable**, and a not-liable profile
  carries rate `0`. Both a DB CHECK and `validate_church_tax/1` enforce that: a
  stray non-zero rate on a not-liable profile would silently inflate every
  consistency finding for that holder.

  A liable profile carries a rate above `0`, since `0` means not liable
  (ADR-0031 §2, §4): frozen onto a statement, it refuses the church tax the
  statement prints. `validate_church_tax/1` alone enforces that, so a row
  stored before the rule may still hold `0`; its next correction names the
  rate or turns the liability off.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Portfolixir.Input.Blank
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Input.Text
  alias Portfolixir.Tax.Identity

  @type t :: %__MODULE__{}

  @assessment_types ~w(single joint)
  @jurisdictions ~w(DE)

  schema "tax_profiles" do
    field(:holder, :string)
    field(:valid_from, :date)
    field(:jurisdiction, :string, default: "DE")
    field(:church_tax_liable, :boolean, default: false)
    field(:church_tax_rate, :decimal, default: Decimal.new(0))
    field(:assessment_type, :string, default: "single")
    field(:note, :string)

    timestamps()
  end

  @doc """
  Builds a profile changeset. `holder` is normalised on write (§5a) and matched
  case-insensitively, so one taxpayer typed two ways stays one taxpayer.
  """
  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [
      :holder,
      :valid_from,
      :jurisdiction,
      :church_tax_liable,
      :church_tax_rate,
      :assessment_type,
      :note
    ])
    |> Blank.as_null([:jurisdiction, :church_tax_liable, :church_tax_rate, :assessment_type])
    |> update_change(:holder, &Identity.normalize/1)
    # E25 S4 (G16, G17): rounded to its numeric(6,4) column and bounded by it
    # before the church-tax checks, so the rate checked is the rate stored.
    |> BoundedDecimal.bound_to_column(:church_tax_rate, {6, 4})
    # A null or a blank jurisdiction or liability is a field error, not a
    # failed write or the default over the stored value: left out, each takes
    # its default on a new profile and is kept on a correction.
    |> validate_required([
      :holder,
      :valid_from,
      :jurisdiction,
      :church_tax_liable,
      :assessment_type
    ])
    |> BoundedDate.validate([:valid_from])
    |> Text.validate(:holder, max: 255)
    |> Text.validate(:note, multiline: true, max: Text.free_text_max())
    |> check_constraint(:note, name: :tax_profiles_note_length_check)
    |> validate_length(:holder, min: 1)
    |> validate_inclusion(:jurisdiction, @jurisdictions)
    |> validate_inclusion(:assessment_type, @assessment_types)
    |> validate_church_tax()
    |> unique_constraint(:holder, name: :tax_profiles_holder_valid_from_index)
    |> check_constraint(:church_tax_rate, name: :tax_profiles_church_tax_rate_check)
    |> check_constraint(:church_tax_rate, name: :tax_profiles_church_tax_liability_check)
    |> check_constraint(:assessment_type, name: :tax_profiles_assessment_type_check)
  end

  # A field the cast refused holds the stored or the default value here, so it
  # is judged neither itself nor beside the other one: its own error says it.
  defp validate_church_tax(changeset) do
    liable? = get_field(changeset, :church_tax_liable)
    rate = get_field(changeset, :church_tax_rate)

    cond do
      changeset.errors[:church_tax_rate] ->
        changeset

      is_nil(rate) ->
        add_error(changeset, :church_tax_rate, "is required")

      not rate?(rate) ->
        add_error(changeset, :church_tax_rate, "must be a fraction between 0 and 1 (0.09, not 9)")

      changeset.errors[:church_tax_liable] ->
        changeset

      not liable? and Decimal.compare(rate, 0) != :eq ->
        add_error(changeset, :church_tax_rate, "must be 0 when not liable for church tax")

      liable? and Decimal.compare(rate, 0) == :eq ->
        add_error(
          changeset,
          :church_tax_rate,
          "must be greater than 0 when liable for church tax"
        )

      true ->
        changeset
    end
  end

  defp rate?(%Decimal{} = value) do
    Decimal.compare(value, 0) != :lt and Decimal.compare(value, 1) == :lt
  end
end
