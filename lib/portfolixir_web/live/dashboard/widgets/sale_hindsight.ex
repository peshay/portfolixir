defmodule PortfolixirWeb.Dashboard.Widgets.SaleHindsight do
  @moduledoc """
  The section widget „Nach dem Verkauf“ `sale_hindsight` (ADR-0062's second
  amendment of 2027-01-01, points 1 and 6; board
  `ux-design-2027-01-01-sprint45/02` ⑤; #1611): how each sold security moved
  after its sale, an entry per sale booking of every portfolio with four spans.
  It draws the parts of `PortfolixirWeb.SaleHindsightSection`, which a
  security's Trades tab draws for that security: one read, `GET
  /api/v1/sales/hindsight`, one table and one chooser.

  **What the spans are compared with is chosen in the widget and kept by the
  dashboard for the page's life**, by the item, never stored and not in the
  address: two widgets of the kind can stand beside each other with two
  comparisons. Without a choice the read takes the first flagged benchmark, as
  the tab does.

  No verdict, no ranking and no sum of what the sales missed.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection
  alias PortfolixirWeb.SaleHindsightSection

  @doc """
  The section's read for a choice (`SaleHindsightSection.choice/1`), in the
  dashboard's background task. Every figure it answers is in EUR, whatever the
  base currency.
  """
  @spec read(map()) :: map()
  def read(choice), do: choice |> SaleHindsightSection.read() |> Map.put(:base_currency, "EUR")

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)

  attr(:mode, :atom,
    default: nil,
    doc: "the comparison the operator pressed, nil where the read decided"
  )

  attr(:reading, :boolean,
    default: false,
    doc: "the card is the answer to the choice before, kept while the new one is read"
  )

  attr(:all?, :boolean, default: false, doc: "whether every sale is shown")

  @doc "The widget „Nach dem Verkauf“."
  def widget(assigns) do
    assigns = assign(assigns, :chosen, assigns.mode || chosen(assigns.card))

    ~H"""
    <CashflowSection.frame
      item={@item}
      title={Widgets.title("sale_hindsight")}
      card={@card}
      empty={empty(@card)}
      reading={@reading}
    >
      <:info :for={line <- SaleHindsightSection.info_lines(@chosen)}><%= line %></:info>
      <:controls>
        <SaleHindsightSection.compare_bar
          :if={is_map(@card) and @card.rows != []}
          id={CashflowSection.dom_id(@item)}
          mode={@chosen}
          comparison={@card.comparison}
          groups={@card.groups}
          choose={{:widget, Widget.full_key(@item)}}
        />
      </:controls>
      <SaleHindsightSection.sales
        id={CashflowSection.dom_id(@item) <> "-sales"}
        rows={CashflowSection.cut(@card.rows, @all?)}
        comparison={@card.comparison}
      />
      <CashflowSection.show_all
        item={Widget.full_key(@item)}
        total={length(@card.rows)}
        all?={@all?}
      />
      <SaleHindsightSection.legend report={@card.report} comparison={@card.comparison} />
    </CashflowSection.frame>
    """
  end

  defp chosen(%{comparison: %{mode: mode}}), do: mode
  defp chosen(_card), do: nil

  defp empty(%{rows: []}), do: gettext("No sale booked yet.")
  defp empty(_card), do: nil
end
