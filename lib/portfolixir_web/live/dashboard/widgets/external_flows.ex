defmodule PortfolixirWeb.Dashboard.Widgets.ExternalFlows do
  @moduledoc """
  The section widget „Ein- & Auszahlungen“ `external_flows` (ADR-0062's
  second amendment of 2027-01-01, point 1; #1611): a row per year, its
  months under it, and their plot (`PortfolixirWeb.Components.YearsTable`),
  from `Portfolixir.Portfolios.ExternalFlows.report/1`, the read `GET
  /api/v1/external_flows` answers.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.ExternalFlows
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection

  @doc "The section's read, in the dashboard's background task (no text is translated here)."
  @spec read() :: map()
  def read do
    report = ExternalFlows.report()

    rows =
      for year <- report.annual do
        %{
          year: year.year,
          cells: [year.deposits_total, year.withdrawals_total, year.net_total],
          months:
            Map.new(year.months, fn {month, flows} ->
              {month, [flows.deposits, flows.withdrawals, flows.net]}
            end)
        }
      end

    %{base_currency: report.base_currency, excluded: report.excluded, rows: rows}
  end

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:open, :integer, default: nil, doc: "the year that is open")

  @doc "The widget „Ein- & Auszahlungen“."
  def widget(assigns) do
    ~H"""
    <CashflowSection.frame
      item={@item}
      title={Widgets.title("external_flows")}
      card={@card}
      excluded={excluded(@card)}
      empty={empty(@card)}
    >
      <:info>
        <%= gettext(
          "The booked deposits and removals of every portfolio by booking date, as GET /api/v1/external_flows answers them. Dividends, interest, realized results and costs are not in it, nor are securities delivered in or out and the jump a set balance makes: the performance's invested capital counts those, so the two can differ. Each booking is converted via the EUR hub at the rate stored on its own day; one without that rate is in no figure and named here."
        ) %>
      </:info>
      <YearsTable.years
        id={CashflowSection.dom_id(@item) <> "-years"}
        item={Widget.full_key(@item)}
        label={Widgets.title("external_flows")}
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
      %{key: "deposits", label: gettext("Deposits"), draw: :up},
      %{key: "withdrawals", label: gettext("Withdrawals"), draw: :down},
      %{key: "net", label: gettext("Net"), draw: :mark}
    ]
  end

  defp empty(%{rows: [], excluded: %{count: 0}}),
    do: gettext("No deposits or withdrawals booked yet.")

  defp empty(%{rows: []}),
    do: gettext("No booking has the rate of its day, so no year has a figure.")

  defp empty(_card), do: nil

  defp excluded(%{excluded: %{count: count, accounts: accounts}}) when count > 0 do
    ngettext(
      "%{count} booking without the rate of its day, in no figure: %{names}",
      "%{count} bookings without the rate of their day, in no figure: %{names}",
      count,
      names: Enum.join(accounts, ", ")
    )
  end

  defp excluded(_card), do: nil
end
