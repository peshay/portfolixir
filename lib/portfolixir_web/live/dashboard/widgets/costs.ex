defmodule PortfolixirWeb.Dashboard.Widgets.Costs do
  @moduledoc """
  The section widget „Kosten“ `costs` (ADR-0062's second amendment of
  2027-01-01, point 1; #1611): a year's fees, its taxes less refunds and
  their sum, its months under it, and their plot
  (`PortfolixirWeb.Components.YearsTable`), from
  `Portfolixir.Portfolios.Costs.report/1`, the read `GET /api/v1/costs`
  answers. It stays at the overview level of that read: no breakdown by
  security or by booking.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.Costs
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection

  @doc "The section's read, in the dashboard's background task (no text is translated here)."
  @spec read() :: map()
  def read do
    report = Costs.report()

    rows =
      for year <- report.annual do
        %{
          year: year.year,
          cells: [year.fees_total, year.taxes_total, year.total],
          months:
            Map.new(year.months, fn {month, costs} ->
              {month, [costs.fees, costs.taxes, costs.total]}
            end)
        }
      end

    %{base_currency: report.base_currency, excluded: report.excluded, rows: rows}
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:open, :integer, default: nil, doc: "the year that is open")

  @doc "The widget „Kosten“."
  def widget(assigns) do
    ~H"""
    <CashflowSection.frame
      item={@item}
      title={Widgets.title("costs")}
      card={@card}
      excluded={excluded(@card)}
      empty={empty(@card)}
    >
      <:info>
        <%= gettext(
          "The fees and taxes inside any booking and the fee and tax bookings of their own, over every portfolio by booking date, as GET /api/v1/costs answers them. Tax refunds are taken off the taxes, so a month can read below zero. Each cost is converted via the EUR hub at the rate stored on its own day; one without that rate is in no figure and named here."
        ) %>
      </:info>
      <YearsTable.years
        id={CashflowSection.dom_id(@item) <> "-years"}
        item={Widget.full_key(@item)}
        label={Widgets.title("costs")}
        rows={@card.rows}
        series={series()}
        open={@open}
        currency={@card.base_currency}
      />
    </CashflowSection.frame>
    """
  end

  defp series do
    [
      %{key: "fees", label: gettext("Fees"), draw: :up},
      %{key: "taxes", label: gettext("Taxes"), draw: :up},
      %{key: "total", label: gettext("Total"), draw: nil}
    ]
  end

  defp empty(%{rows: [], excluded: %{count: 0}}), do: gettext("No fees or taxes booked yet.")

  defp empty(%{rows: []}),
    do: gettext("No booking has the rate of its day, so no year has a figure.")

  defp empty(_card), do: nil

  defp excluded(%{excluded: %{count: count, currencies: currencies}}) when count > 0 do
    ngettext(
      "%{count} cost without the rate of its day, in no figure: %{names}",
      "%{count} costs without the rate of their day, in no figure: %{names}",
      count,
      names: Enum.join(currencies, ", ")
    )
  end

  defp excluded(_card), do: nil
end
