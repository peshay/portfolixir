defmodule PortfolixirWeb.Dashboard.Widgets.Income do
  @moduledoc """
  The section widget „Erträge“ `income` (ADR-0062's second amendment of
  2027-01-01, point 1; board `ux-design-2027-01-01-sprint45/02` A; #1611):
  the dividends and interest of every portfolio by year, a year opening its
  months (`PortfolixirWeb.Components.YearsTable`), the five securities that
  paid most, and a row per position. Its figures are
  `Portfolixir.Portfolios.Income.report/1`'s, the read `GET /api/v1/income`
  answers, gross where a column does not say net.

  A position is a security and the currency it paid in (#1274). Its gross,
  tax and net stand in the base currency, so they add up down the column; a
  payment in another currency keeps its own net under the converted one. A
  year whose payments no rate converts has a dash for its sum, never 0,00,
  which would read as a year without income (#1293).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.Income
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  @contributors 5

  @doc "The section's read, in the dashboard's background task (no text is translated here)."
  @spec read() :: map()
  def read do
    report = Income.report()
    positions = SecurityNames.put_catalog_twin_ids(report.positions, & &1.security_name)

    rows =
      for year <- report.annual do
        %{
          year: year.year,
          cells: [year.dividends_total, year.interest_total, year.total],
          unconverted: year.excluded_count,
          months:
            Map.new(year.months, fn {month, paid} ->
              {month, [paid.dividends, paid.interest, paid.total]}
            end)
        }
      end

    %{
      base_currency: report.base_currency,
      excluded: report.excluded,
      rows: rows,
      contributors: contributors(positions),
      positions: positions
    }
  end

  @doc """
  The securities that paid most, by gross. They rank securities, not position
  rows: one paid in two currencies has a row per currency and is summed in
  the base currency here (#1274).
  """
  @spec contributors([map()]) :: [map()]
  def contributors(positions) do
    positions
    |> Enum.group_by(& &1.security_id)
    |> Enum.map(fn {_security_id, [first | _] = rows} ->
      %{
        security_name: first.security_name,
        twin_id: first.twin_id,
        gross: Enum.reduce(rows, Decimal.new(0), &Decimal.add(&2, &1.gross)),
        net: Enum.reduce(rows, Decimal.new(0), &Decimal.add(&2, &1.net))
      }
    end)
    |> Enum.sort_by(& &1.gross, {:desc, Decimal})
    |> Enum.take(@contributors)
  end

  @doc """
  Each currency no rate converts, with the securities it was paid for: „CHF
  (Velden Water AG)“. Interest that names no security is named „Zinsen“
  (#1293), so an exclusion of interest alone still says what it is.
  """
  @spec excluded_currencies([map()]) :: String.t()
  def excluded_currencies(currencies) do
    Enum.map_join(currencies, ", ", fn %{currency_code: code} = entry ->
      case excluded_names(entry) do
        [] -> code
        names -> "#{code} (#{Enum.join(names, ", ")})"
      end
    end)
  end

  defp excluded_names(%{securities: names, interest_count: count}) when count > 0,
    do: names ++ [gettext("Interest")]

  defp excluded_names(%{securities: names}), do: names

  attr(:item, :map, required: true)
  attr(:card, :any, required: true)
  attr(:open, :integer, default: nil, doc: "the year that is open")
  attr(:all?, :boolean, default: false, doc: "whether every position is shown")

  @doc "The widget „Erträge“."
  def widget(assigns) do
    ~H"""
    <CashflowSection.frame
      item={@item}
      title={Widgets.title("income")}
      card={@card}
      excluded={excluded(@card)}
      empty={empty(@card)}
    >
      <:info>
        <%= gettext(
          "The dividends and interest booked over every portfolio by booking date, before withheld tax unless a column says net, as GET /api/v1/income answers them. Realized results, deposits, withdrawals and costs are not in it. Each payment is converted via the EUR hub at the newest stored rate on or before its day; one without such a rate is in no figure and named here."
        ) %>
      </:info>
      <YearsTable.years
        id={CashflowSection.dom_id(@item) <> "-years"}
        item={Widget.full_key(@item)}
        label={Widgets.title("income")}
        rows={Enum.map(@card.rows, &unconverted/1)}
        series={series()}
        open={@open}
        currency={@card.base_currency}
      />
      <div :if={@card.positions != []} class="cashflow-lists">
        <div class="cashflow-lists__parts">
          <section aria-labelledby={CashflowSection.dom_id(@item) <> "-top"}>
            <h3 id={CashflowSection.dom_id(@item) <> "-top"}><%= gettext("Top contributors, gross") %></h3>
            <.contributor_list rows={@card.contributors} />
          </section>
          <section aria-labelledby={CashflowSection.dom_id(@item) <> "-positions"}>
            <h3 id={CashflowSection.dom_id(@item) <> "-positions"}><%= gettext("Per position") %></h3>
            <.position_table
              rows={CashflowSection.cut(@card.positions, @all?)}
              currency={@card.base_currency}
            />
            <CashflowSection.show_all
              item={Widget.full_key(@item)}
              total={length(@card.positions)}
              all?={@all?}
            />
          </section>
        </div>
      </div>
    </CashflowSection.frame>
    """
  end

  attr(:rows, :list, required: true)

  defp contributor_list(assigns) do
    assigns = assign(assigns, :largest, hd(assigns.rows).gross)

    ~H"""
    <ol class="contributor-list income-contributors">
      <li :for={row <- @rows} class="contributor-row" data-role="income-contributor">
        <span class="contributor-name"><%= row.security_name || gettext("Interest") %><SecurityNames.twin_id tag={row.twin_id} /></span>
        <span class="contributor-figures">
          <strong><%= Format.money(row.gross) %></strong>
          <span :if={Format.money(row.net) != Format.money(row.gross)} class="muted"><%= PrivacyMode.html(gettext("net %{net}", net: Format.money(row.net))) %></span>
        </span>
        <span class="income-share" aria-hidden="true"><span class="income-share__fill" style={"width: #{share(row.gross, @largest)}%"}></span></span>
      </li>
    </ol>
    """
  end

  attr(:rows, :list, required: true)
  attr(:currency, :string, required: true)

  defp position_table(assigns) do
    ~H"""
    <div class="data-table-wrapper">
      <%!-- `data-rows`: in a section under 440 px a position is a row, its
           net beside its name and the rest under it, each named. --%>
      <table class="data-table income-positions" data-rows>
        <thead>
          <tr>
            <th scope="col"><%= gettext("Security") %></th>
            <th scope="col" class="num"><%= gettext("Payments") %></th>
            <th scope="col"><%= gettext("Last payment") %></th>
            <th scope="col" class="num"><%= gettext("Gross") %></th>
            <th scope="col" class="num"><%= gettext("Withheld tax") %></th>
            <th scope="col" class="num"><%= gettext("Net") %></th>
          </tr>
        </thead>
        <tbody>
          <tr :for={row <- @rows} data-role="income-position">
            <th scope="row"><%= row.security_name || gettext("Interest") %><SecurityNames.twin_id tag={row.twin_id} /></th>
            <td class="num" data-label={gettext("Payments")}><%= row.payment_count %></td>
            <td data-label={gettext("Last payment")}><%= Format.date(row.last_payment) %></td>
            <td class="num" data-label={gettext("Gross")}><%= Format.money(row.gross) %></td>
            <td class="num" data-label={gettext("Withheld tax")} data-none={untaxed?(row)}><%= if untaxed?(row), do: "–", else: Format.money(row.tax) %></td>
            <td class="num" data-lead data-lead-label={gettext("Net")}><%= Format.money(row.net) %><small :if={row.currency != @currency} class="cell-note"><%= PrivacyMode.html("#{Format.money(row.native_net)} #{row.currency}") %></small></td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp untaxed?(row), do: Format.displayed_sign(row.tax, 2) == :zero

  defp share(value, largest) do
    if Decimal.compare(largest, 0) == :gt,
      do:
        value |> Decimal.div(largest) |> Decimal.mult(100) |> Decimal.max(0) |> Decimal.round(1),
      else: 0
  end

  # #1293: a year whose payments are all unconverted has no figure.
  defp unconverted(%{unconverted: count, cells: cells} = row) when count > 0 do
    if Enum.all?(cells, &(Format.displayed_sign(&1, 2) == :zero)),
      do:
        Map.put(
          row,
          :no_sum,
          ngettext(
            "%{count} payment not convertible — in no total",
            "%{count} payments not convertible — in no total",
            count
          )
        ),
      else: row
  end

  defp unconverted(row), do: row

  defp series do
    [
      %{key: "dividends", label: gettext("Dividends"), draw: :up},
      %{key: "interest", label: gettext("Interest"), draw: :up},
      %{key: "total", label: gettext("Total"), draw: nil}
    ]
  end

  defp empty(%{rows: []}), do: gettext("No dividends or interest booked yet.")
  defp empty(_card), do: nil

  defp excluded(%{excluded: %{count: count, currencies: currencies}}) when count > 0 do
    ngettext(
      "%{count} payment without an exchange rate, in no figure: %{names}",
      "%{count} payments without an exchange rate, in no figure: %{names}",
      count,
      names: excluded_currencies(currencies)
    )
  end

  defp excluded(_card), do: nil
end
