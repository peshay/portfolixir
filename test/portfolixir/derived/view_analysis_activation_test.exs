defmodule Portfolixir.Derived.ViewAnalysisActivationTest do
  @moduledoc """
  The `:durable` activation of `performance_view_analysis` (ADR-0039 §2 and the
  2026-08-15 amendment §4, issue #711).

  The measurement recorded in ADR-0039 is what decided it: the cross-portfolio
  view walk costs the same seconds as the per-portfolio walk that was activated
  in the first pass, and it is what the Wealth page and the dashboard card open.
  It was registered from the start and left at the `:request` default, so it
  died with every restart.

  An activation is not a configuration line — it is a claim that the value can
  be stored, read back and invalidated correctly. Each of those is a test here.
  """

  use Portfolixir.DataCase, async: false

  import Ecto.Query

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 3, create_security!: 0, put_quote!: 3]

  alias Portfolixir.Derived.Memo
  alias Portfolixir.Derived.Value
  alias Portfolixir.DerivedConfig
  alias Portfolixir.MemoProbe
  alias Portfolixir.Portfolios.Performance

  @today ~D[2024-12-31]

  setup do
    Memo.reset()

    # No `lifetimes:` override: the layer is switched on and the LIFETIMES stay
    # the ones the application configures, because what is under test IS the
    # activation. Overriding them here would test the override.
    DerivedConfig.enable!()

    world = base_world()
    security = create_security!()
    buy!(world, security, date: ~D[2024-06-01], quantity: "10", price: "100")
    put_quote!(security, ~D[2024-07-01], "120")
    %{world: world, security: security}
  end

  defp analysis, do: Performance.view_analysis(nil, base_currency: "EUR", today: @today)

  # User story (#711, ADR-0039 amendment §4):
  # As a local portfolio maintainer,
  # I want the cross-portfolio walk the Wealth page and the dashboard open to
  # survive a restart,
  # so that the first visit after a restart shows a number instead of paying
  # seconds for a walk that was already computed.
  #
  # Acceptance criteria:
  # - The walk is stored in the durable tier, not only in the volatile memo.
  # - A read after the memo is wiped is served FROM the stored row, and says
  #   what the walk said.
  test "the view walk is stored durably and served from the row after a restart" do
    computed = analysis()
    assert [_ | _] = computed.daily

    stored = Repo.one!(from(v in Value, where: v.analytic_id == "performance_view_analysis"))

    # A restart empties the volatile memo and nothing else. The stored payload
    # is marked, so only a read served FROM the row can return the mark.
    Memo.reset()
    marked = stored.payload |> Value.decode() |> Map.put(:served_from_row, true)

    Repo.update_all(from(v in Value, where: v.id == ^stored.id),
      set: [payload: Value.encode(marked)]
    )

    assert analysis() == Map.put(computed, :served_from_row, true)
  end

  # I3 on the global basis: the view walk depends on every portfolio, so a
  # backdated booking in any of them must rewrite it behind its own date.
  test "a backdated booking invalidates the stored view walk", %{world: world, security: security} do
    materialized = analysis()
    assert materialized.first_date == ~D[2024-06-01]

    buy!(world, security, date: ~D[2024-03-15], quantity: "5", price: "80")

    served = analysis()
    assert served.first_date == ~D[2024-03-15]

    # And what is served is the whole walk, not a patched prefix: identical to
    # the same walk computed with the layer off.
    assert MemoProbe.figures(served) ==
             MemoProbe.figures(DerivedConfig.with_layer_off(&analysis/0))
  end
end
