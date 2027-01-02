defmodule PortfolixirWeb.Dashboard.Widgets.Income do
  @moduledoc """
  The section widget „Erträge“ `income` (ADR-0062's second amendment of
  2027-01-01, point 1; board `ux-design-2027-01-01-sprint45/02` A; #1611):
  the dividends and interest of every portfolio by year, a year opening its
  months (`PortfolixirWeb.Components.YearsTable`), and an entry per security,
  the one that paid most first (ADR-0062's third amendment: one list where a
  list of the five largest stood beside one per position). Its figures are
  `Portfolixir.Portfolios.Income.report/1`'s, the read `GET /api/v1/income`
  answers, gross where a name does not say net.

  The read's position is a security and the currency it paid in (#1274). An
  entry adds a security's up in the base currency, so the figures add up down
  the column; what it paid in another currency, and each of several currencies,
  stands in the opened entry with the net in that currency. A year whose
  payments no rate converts has a dash for its sum, never 0,00, which would
  read as a year without income (#1293).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios.Income
  alias PortfolixirWeb.Components.YearsTable
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.CashflowSection
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.SecurityNames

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
      securities: by_security(positions)
    }
  end

  # A security once, whatever currencies it paid in, the one with the largest
  # gross first; interest that names none is an entry of its own.
  defp by_security(positions) do
    positions
    |> Enum.group_by(& &1.security_id)
    |> Enum.map(fn {security_id, [first | _] = paid} ->
      %{
        key: security_id || "interest",
        security_name: first.security_name,
        twin_id: first.twin_id,
        gross: sum(paid, & &1.gross),
        tax: sum(paid, & &1.tax),
        net: sum(paid, & &1.net),
        payment_count: paid |> Enum.map(& &1.payment_count) |> Enum.sum(),
        last_payment: paid |> Enum.map(& &1.last_payment) |> Enum.max(Date),
        paid: Enum.sort_by(paid, & &1.gross, {:desc, Decimal})
      }
    end)
    |> Enum.sort_by(& &1.gross, {:desc, Decimal})
  end

  defp sum(rows, amount),
    do: Enum.reduce(rows, Decimal.new(0), &Decimal.add(&2, amount.(&1)))

  # Each currency no rate converts, with the securities it was paid for: „CHF
  # (Velden Water AG)“. Interest that names no security is named „Zinsen“
  # (#1293), so an exclusion of interest alone still says what it is.
  defp excluded_currencies(currencies) do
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
    assigns = assign(assigns, :list, CashflowSection.dom_id(assigns.item) <> "-positions")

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
        brief
      />
      <section :if={@card.securities != []} class="cashflow-lists" aria-labelledby={@list}>
        <h3 id={@list}><%= gettext("Per position") %></h3>
        <.security_list
          id={@list <> "-list"}
          rows={CashflowSection.cut(@card.securities, @all?)}
          currency={@card.base_currency}
        />
        <CashflowSection.show_all
          item={Widget.full_key(@item)}
          total={length(@card.securities)}
          all?={@all?}
        />
      </section>
    </CashflowSection.frame>
    """
  end

  attr(:id, :string, required: true)
  attr(:rows, :list, required: true)
  attr(:currency, :string, required: true)

  defp security_list(assigns) do
    ~H"""
    <Figures.entries
      id={@id}
      label={gettext("Per position")}
      name_label={gettext("Security")}
      entries={@rows}
      entry_id={& &1.key}
      name={&(&1.security_name || gettext("Interest"))}
    >
      <:tag :let={row}><SecurityNames.twin_id tag={row.twin_id} /></:tag>
      <:column :let={row} label={gettext("Gross") <> " " <> @currency} lead><Figures.whole_amount value={row.gross} /></:column>
      <:column :let={row} label={gettext("Withheld tax") <> " " <> @currency}><.tax row={row}><Figures.whole_amount value={row.tax} /></.tax></:column>
      <:column :let={row} label={gettext("Net") <> " " <> @currency}><Figures.whole_amount value={row.net} /></:column>
      <:column :let={row} label={gettext("Payments")}><%= Format.count(row.payment_count) %></:column>
      <:column :let={row} label={gettext("Last payment")}><%= Format.date(row.last_payment) %></:column>
      <:detail :let={row} given={&abroad?(&1, @currency)}>
        <.paid :for={paid <- row.paid} row={paid} base={@currency} alone?={match?([_], row.paid)} />
      </:detail>
    </Figures.entries>
    """
  end

  # Whether a security paid in a currency that is not the base: then its entry
  # has that currency's own net.
  defp abroad?(row, currency), do: Enum.any?(row.paid, &(&1.currency != currency))

  attr(:row, :map, required: true)
  attr(:base, :string, required: true)
  attr(:alone?, :boolean, required: true, doc: "whether it is the security's one currency")

  # What a security paid in one currency. Where it is the only one, the entry
  # says the rest already, and the net in that currency is all there is to add.
  defp paid(assigns) do
    ~H"""
    <h4 :if={!@alone?} class="income-paid__head"><%= gettext("Paid in %{currency}", currency: @row.currency) %></h4>
    <Figures.facts data-role="income-paid">
      <:fact :if={@row.currency != @base} label={gettext("Net") <> " " <> @row.currency}><%= Format.money(@row.native_net) %></:fact>
      <:fact :if={!@alone?} label={gettext("Gross") <> " " <> @base}><%= Format.money(@row.gross) %></:fact>
      <:fact :if={!@alone?} label={gettext("Withheld tax") <> " " <> @base}><.tax row={@row}><%= Format.money(@row.tax) %></.tax></:fact>
      <:fact :if={!@alone?} label={gettext("Net") <> " " <> @base}><%= Format.money(@row.net) %></:fact>
      <:fact :if={!@alone?} label={gettext("Payments")}><%= Format.count(@row.payment_count) %></:fact>
      <:fact :if={!@alone?} label={gettext("Last payment")}><%= Format.date(@row.last_payment) %></:fact>
    </Figures.facts>
    """
  end

  attr(:row, :map, required: true)
  slot(:inner_block, required: true)

  # The tax withheld, a dash where there was none.
  defp tax(assigns) do
    ~H"""
    <%= if Format.displayed_sign(@row.tax, 2) == :zero do %><span class="matrix-zero">–</span><% else %><%= render_slot(@inner_block) %><% end %>
    """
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
