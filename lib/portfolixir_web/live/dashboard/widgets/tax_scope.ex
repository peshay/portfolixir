defmodule PortfolixirWeb.Dashboard.Widgets.TaxScope do
  @moduledoc """
  The scope of the tab „Steuern“ — the taxpayer and the tax year — where
  the page and its two section widgets read it (Sprint 42 T1; ADR-0062's
  amendment of 2026-12-13, point 2, variant A): where it opens, which
  taxpayers and years its switch offers, and the switch itself.

  The page (`PortfolixirWeb.TaxLive`) carries the scope in its address
  (`?holder=…&year=…`) and its switch patches it; a widget keeps it in
  the dashboard's state by its item's id, not stored, and its switch sends
  an event. Both open where the page always opened: the first taxpayer
  with a recorded statement (or „Owner“ without one) and the year before
  today's, the year a bank's statement covers once it is issued.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Input.Text
  alias Portfolixir.Tax
  alias PortfolixirWeb.LiveParam

  @typedoc "A taxpayer and a tax year."
  @type t :: %{holder: String.t(), year: integer()}

  @doc """
  The scope an address names, as the page reads it: its `holder`, trimmed,
  else the default taxpayer; its `year` where it is a year, else the year
  before `today`'s. Runs in the caller's process: the default taxpayer
  without a statement is translated („Owner“).
  """
  @spec from_params(map(), Date.t()) :: t()
  def from_params(params, %Date{} = today) do
    %{
      holder: holder(params["holder"]),
      # A year no calendar or `int4` column holds reads as absent (#868).
      year: LiveParam.year(params["year"]) || today.year - 1
    }
  end

  @doc "Where a widget opens: where the page opens without an address."
  @spec default(Date.t()) :: t()
  def default(%Date{} = today), do: from_params(%{}, today)

  @doc """
  A taxpayer as typed or sent: trimmed; nil, blank, not a string or a text
  the text rule refuses for a taxpayer (`Portfolixir.Input.Text`, as the
  API's `holder` filter does) reads as the default taxpayer.
  """
  @spec holder(term()) :: String.t()
  def holder(holder) when is_binary(holder) do
    trimmed = String.trim(holder)

    if trimmed != "" and Text.check(trimmed, max: 255) == :ok,
      do: trimmed,
      else: default_holder()
  end

  def holder(_not_a_name), do: default_holder()

  @doc """
  The default taxpayer: the first with a recorded statement, by the
  database's fold, or „Owner“ without one.
  """
  @spec default_holder() :: String.t()
  def default_holder do
    case Tax.list_snapshot_holders() do
      [holder | _rest] -> holder
      [] -> gettext("Owner")
    end
  end

  @doc """
  The taxpayers the switch offers: those with a recorded statement, one
  entry per identity as the database folds it, with the one in scope in
  its identity's place (E25 S6, G22).
  """
  @spec holders(String.t()) :: [String.t()]
  def holders(holder), do: Tax.holder_choices(holder)

  @doc """
  The years the switch offers: the taxpayer's years with a recorded
  statement, the two years a statement can currently arrive for, and the
  one in scope.
  """
  @spec years(String.t(), integer(), Date.t()) :: [integer()]
  def years(holder, year, %Date{} = today) do
    recorded = Tax.list_snapshots(holder: holder) |> Enum.map(& &1.tax_year)

    ([year, today.year - 1, today.year] ++ recorded)
    |> Enum.uniq()
    |> Enum.sort()
  end

  @doc """
  A widget's switch options for `field` (`:holders` or `:years`): its
  read's; else, while a switched read runs, those of the answer it drew
  before (`kept`, which the dashboard keeps by the widget's key), with
  the one in scope among them, so the switch never shrinks under the
  pointer (Sprint 42 closing act, lens 1 F3); else, before any answer,
  the scope's own.
  """
  @spec options(map() | :error | nil, map() | nil, :holders | :years, String.t() | integer()) ::
          [String.t() | integer()]
  def options(card, _kept, field, _own) when is_map(card), do: Map.fetch!(card, field)

  def options(_card, %{} = kept, field, own) do
    offered = Map.fetch!(kept, field)

    cond do
      own in offered -> offered
      field == :years -> Enum.sort([own | offered])
      true -> offered ++ [own]
    end
  end

  def options(_card, nil, _field, own), do: [own]

  @doc """
  The page's address for a taxpayer and a year, with the form it opens
  (`:statement`, `:order`) where one is named.
  """
  @spec path(String.t(), integer(), atom() | nil) :: String.t()
  def path(holder, year, form \\ nil)

  def path(holder, year, nil), do: "/tax?" <> URI.encode_query(holder: holder, year: year)

  def path(holder, year, form) when form in [:statement, :order],
    do: "/tax?" <> URI.encode_query(form: form, holder: holder, year: year)

  # -- the switch -------------------------------------------------------------------

  attr(:holder, :string, required: true)
  attr(:year, :integer, required: true)
  attr(:holders, :list, required: true)
  attr(:years, :list, required: true)

  attr(:item, :string,
    default: nil,
    doc:
      "nil on the page, whose options patch its address; on a dashboard the widget's key " <>
        "in the page's state, its kind and its id suffix (`tax_budget-2`)"
  )

  @doc """
  The taxpayer and the tax year as two segmented controls (UX-DR16 class
  2, issue 795): on the page each option patches the address, on a
  dashboard each sends `tax_scope` with the widget's key.
  """
  def switch(%{item: nil} = assigns) do
    ~H"""
    <div class="section-head-controls tax-scope-switch" data-role="tax-scope">
      <nav class="segmented-control" data-role="tax-holders" aria-label={gettext("Taxpayer")}>
        <.link
          :for={holder <- @holders}
          patch={path(holder, @year)}
          class={["segmented-control__option", holder == @holder && "is-active"]}
          aria-current={if holder == @holder, do: "true"}
        ><%= holder %></.link>
      </nav>
      <nav class="segmented-control" data-role="tax-years" aria-label={gettext("Tax year")}>
        <.link
          :for={year <- @years}
          patch={path(@holder, year)}
          class={["segmented-control__option", year == @year && "is-active"]}
          aria-current={if year == @year, do: "true"}
        ><%= year %></.link>
      </nav>
    </div>
    """
  end

  # On a dashboard: buttons in a group each, as „Wertentwicklung“'s level
  # (Sprint 32 W1); the page's state, never stored. A lone taxpayer is no
  # choice: `segmented-control--single` draws it as a pale chip beside the
  # accent year, as board 01 ③ of Sprint 42 does (the S42 closing act,
  # lens 4 F5).
  def switch(assigns) do
    ~H"""
    <div class="tax-scope-switch" data-role="tax-scope">
      <div
        class={["segmented-control", match?([_], @holders) && "segmented-control--single"]}
        data-role="tax-holders"
        role="group"
        aria-label={gettext("Taxpayer")}
      >
        <button
          :for={holder <- @holders}
          type="button"
          class={["segmented-control__option", holder == @holder && "is-active"]}
          phx-click="tax_scope"
          phx-value-item={@item}
          phx-value-holder={holder}
          aria-pressed={to_string(holder == @holder)}
        ><%= holder %></button>
      </div>
      <div class="segmented-control" data-role="tax-years" role="group" aria-label={gettext("Tax year")}>
        <button
          :for={year <- @years}
          type="button"
          class={["segmented-control__option", year == @year && "is-active"]}
          phx-click="tax_scope"
          phx-value-item={@item}
          phx-value-year={year}
          aria-pressed={to_string(year == @year)}
        ><%= year %></button>
      </div>
    </div>
    """
  end
end
