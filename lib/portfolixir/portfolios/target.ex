defmodule Portfolixir.Portfolios.Target do
  @moduledoc """
  A portfolio's target weight for one classification category.

  Target weights are the SOLL side of the weekly SOLL/IST check: they live in
  Portfolixir (the single source of truth) rather than in an external document,
  so the actual allocation (`Portfolixir.Portfolios.Allocation`) can report drift
  without the caller carrying the targets along.

  The weight is a fraction in `[0, 1]` (e.g. `0.25` for 25%), matching how
  `Portfolixir.Portfolios.Valuation` reports actual position weights. Targets are
  not required to sum to 1: a portfolio may define only the categories it tracks.

  Since ADR-0020 a target hangs off a **plan** (`plan_id` →
  `Portfolixir.Portfolios.TargetPlan`), which fixes the `(portfolio, view,
  classification)` it belongs to. `view_id NULL` on the plan is the Gesamt plan,
  today's portfolio-wide behaviour. The denormalised `portfolio_id` and
  `classification_id` columns are kept on the target for query convenience and
  match the plan they belong to.

  Since ADR-0030 (#481) a row targets either a **category** (`security_id` NULL —
  the original behaviour) or an individual **position** (`security_id` set, the
  security sitting under that category). Two partial unique indexes keep them
  independent: a category is unique within a plan among category rows
  (`security_id` NULL), and a position is unique within a plan per
  `(category, security)`. So one category row and N position rows can coexist for
  the same category; a category's effective target rolls up from its positions
  (see `Portfolixir.Portfolios.Targets`). A third partial unique index (E25 S6,
  G13) keeps a security to one position row per plan, whatever its category.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications.Category
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Input.BoundedDecimal
  alias Portfolixir.Portfolios.Portfolio
  alias Portfolixir.Portfolios.TargetPlan

  @type t :: %__MODULE__{}

  schema "portfolio_targets" do
    field(:target_weight, :decimal)

    # Read-side annotation (#481 fix round): a position row is stale when its
    # security no longer sits under the stored `category_id` in the row's
    # classification (reassigned elsewhere or unassigned). The row keeps
    # counting where it was filed — staleness is surfaced, never auto-resolved.
    # Populated by `Portfolixir.Portfolios.Targets.list_position_targets/2` and
    # the effective-target roll-up; virtual, so it never reaches the DB or the
    # journal snapshot.
    field(:stale, :boolean, virtual: true)

    belongs_to(:plan, TargetPlan)
    belongs_to(:portfolio, Portfolio)
    belongs_to(:classification, Classification)
    belongs_to(:category, Category)
    belongs_to(:security, Security)

    timestamps()
  end

  @weight_scale 6

  @doc """
  The most decimal places a target or cash-target weight carries (E25 S4,
  G14): a fraction to a millionth, a percentage to four places.
  """
  @spec weight_scale() :: pos_integer()
  def weight_scale, do: @weight_scale

  def changeset(target, attrs) do
    target
    |> cast(attrs, [
      :plan_id,
      :portfolio_id,
      :classification_id,
      :category_id,
      :security_id,
      :target_weight
    ])
    |> validate_required([
      :plan_id,
      :portfolio_id,
      :classification_id,
      :category_id,
      :target_weight
    ])
    # An id is a positive whole number: 0 and below name no category.
    |> validate_number(:category_id, greater_than: 0, message: "is invalid")
    |> validate_number(:target_weight,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 1
    )
    # E25 S4 (G14): a weight carries at most `weight_scale/0` decimal places,
    # so the allocation's renormalisation never works at a precision the plan
    # does not hold. The database refuses a finer one as well.
    |> BoundedDecimal.validate_scale(:target_weight, weight_scale())
    |> check_constraint(:target_weight, name: :portfolio_targets_target_weight_scale_check)
    |> assoc_constraint(:plan)
    |> assoc_constraint(:portfolio)
    |> assoc_constraint(:classification)
    |> assoc_constraint(:category)
    |> assoc_constraint(:security)
    # Two partial unique indexes (ADR-0030): a category row (security_id NULL)
    # and a position row (security_id set) for the same (plan, category) never
    # collide, so each maps to its own friendly error.
    |> unique_constraint([:plan_id, :category_id],
      name: :portfolio_targets_plan_category_index
    )
    |> unique_constraint([:plan_id, :category_id, :security_id],
      name: :portfolio_targets_plan_category_security_index
    )
    # E25 S6 (G13): one position row per security in a plan, held by the
    # database, so a write that loses a race to file the security under
    # another category is refused here; `Targets` answers it as the
    # duplicate-position refusal.
    |> unique_constraint(:security_id, name: :portfolio_targets_plan_security_index)
  end

  @doc """
  Re-points a **position** row onto `security_id` and nothing else (ADR-0050
  §9: a security merge moves the source's position targets onto the target
  where they neither collide nor go stale). Plan, category and weight stay;
  the partial unique indexes are declared, so a target that gained a row in
  the plan meanwhile is a changeset error.
  """
  def reassign_changeset(%__MODULE__{security_id: from} = target, security_id)
      when is_integer(from) and is_integer(security_id) do
    target
    |> change(security_id: security_id)
    |> assoc_constraint(:security)
    |> unique_constraint([:plan_id, :category_id, :security_id],
      name: :portfolio_targets_plan_category_security_index
    )
    |> unique_constraint(:security_id, name: :portfolio_targets_plan_security_index)
  end
end
