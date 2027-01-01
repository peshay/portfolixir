defmodule PortfolixirWeb.Dashboard.KeptViewTest do
  @moduledoc false
  # „Ansicht merken“ as a function of the settings (Sprint 43 V2, generalised
  # in Sprint 44 W1). What a press stores and draws:
  # test/portfolixir_web/live/dashboard_holdings_widgets_test.exs for
  # „Performance“, dashboard_dips_test.exs for „Dips im Vergleich“.
  use ExUnit.Case, async: true

  alias PortfolixirWeb.Dashboard.KeptView

  # User story (Sprint 43 V2; Sprint 44 W1):
  # As the operator whose dashboard an agent or an older release wrote,
  # I want a widget to open with what is stored as far as its switches offer
  # it,
  # so that it always opens with a view I can see pressed.
  #
  # Acceptance criteria:
  # - Each row: the kind and size, the settings, and the view it opens with;
  #   what is missing or no longer offered reads the first value offered.
  # - A kind or a size that keeps nothing has an empty view.
  test "the kept view is what the settings say as far as the switches offer it" do
    for {kind, size, settings, view} <- [
          {"performance", "row", %{}, %{mode: "ttwror", level: "total"}},
          {"performance", "row", %{"level" => "category"}, %{mode: "ttwror", level: "category"}},
          {"performance", "row", %{"mode" => "value"}, %{mode: "value", level: "total"}},
          {"performance", "row", %{"mode" => "irr", "level" => "country"},
           %{mode: "ttwror", level: "total"}},
          {"dips", "L", %{}, %{mode: "fall", depth: "dip"}},
          {"dips", "XL", %{"mode" => "recovery"}, %{mode: "recovery", depth: "dip"}},
          {"dips", "L", %{"mode" => "value", "depth" => "crash"},
           %{mode: "fall", depth: "crash"}},
          {"performance", "L", %{"mode" => "value"}, %{}},
          {"crash_chart", "L", %{}, %{}}
        ],
        do: assert(KeptView.of(kind, size, settings) == view)
  end

  # Acceptance criteria:
  # - Keeping a view stores all of its settings and leaves the item's others.
  # - Keeping the one a kind opens with anyway removes them all.
  test "a view is kept whole beside the other settings, and the usual one not at all" do
    pinned = %{"period" => "max", "view_id" => 3}

    for {kind, size, view, stored, usual} <- [
          {"performance", "row", %{mode: "ttwror", level: "security"},
           %{"mode" => "ttwror", "level" => "security"}, %{mode: "ttwror", level: "total"}},
          {"dips", "L", %{mode: "recovery", depth: "dip"},
           %{"mode" => "recovery", "depth" => "dip"}, %{mode: "fall", depth: "dip"}}
        ] do
      kept = KeptView.keep(pinned, kind, size, view)
      assert kept == Map.merge(pinned, stored)
      assert KeptView.of(kind, size, kept) == view
      assert KeptView.keep(kept, kind, size, usual) == pinned
    end
  end
end
