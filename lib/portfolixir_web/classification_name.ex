defmodule PortfolixirWeb.ClassificationName do
  @moduledoc """
  Display names for classification trees (issue #729).

  The built-in trees are seeded with stable English names (`asset_class` →
  "Asset class", `currency` → "Currency"). They are app-generated system
  data, not user-entered names, so the display localizes **at render time,
  keyed on the stored `key`** — the seed stays idempotent, and the stored
  name remains the stable identifier the API and MCP keep serving (same fix
  shape as #701). A user's own tree renders its stored name in every locale.
  """
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Catalog.Currencies

  def display(%{key: "asset_class"}), do: gettext("Asset class")
  def display(%{key: "currency"}), do: gettext("Currency")
  def display(%{name: name}), do: name

  @doc """
  Where a target plan on a built-in tree is written (#1532, R-028): such a
  tree has no plan editor on any screen (pick J10 A), while the API and the
  MCP companion write a plan on it (ADR-0008). One sentence, so Wealth's
  and a dashboard's no-plan hint and the tree's own page say the same.
  """
  def builtin_plan_note,
    do:
      gettext(
        "A target plan on a built-in tree is written over the API or by the agent (portfolixir.targets.set)."
      )

  @doc """
  A category's display name, by the same rule: a built-in tree's category is
  system data keyed on its code, so it reads through the catalog's labels —
  `AssetClasses.label/1`, `Currencies.name/1` — while a user's category keeps
  its stored name (closing act, board 07 F28).
  """
  def category(%{key: "asset_class"}, %{key: code}) when is_binary(code),
    do: AssetClasses.label(code)

  def category(%{key: "currency"}, %{key: code}) when is_binary(code), do: Currencies.name(code)
  def category(_classification, %{name: name}), do: name
end
