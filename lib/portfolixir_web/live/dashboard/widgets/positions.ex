defmodule PortfolixirWeb.Dashboard.Widgets.Positions do
  @moduledoc """
  The section widget „Positionen“ `positions` (I57; Sprint 32 W1;
  ADR-0062's amendment of 2026-11-25, point 3): the positions held, with a
  choice of columns (#814).

  The rows are the holdings projection the API answers per portfolio
  (`Portfolixir.Ledger.holdings_for_portfolio/1`, `GET
  /api/v1/portfolios/:portfolio_id/holdings`), narrowed to the scope as the
  view valuation narrows its positions (`rows/1`), the market value and its
  share the view valuation's own for the same depot and security
  (`put_base_values/3`, `GET /api/v1/valuation`). The column picker is the
  human half of the API's `fields=`; the choice is the browser's, under one
  key (`storage_key/0`), so every dashboard shows the columns picked once.

    * **Zeile** — one list in every width class (`Figures.entries/1`; the
      third amendment of 2027-01-01, points 3 and 10; board
      `ux-design-2027-01-01-sprint46/03` ①): the largest value first, a
      table where the tile holds the picked columns, on a phone the name and
      the value, the other figures a press away.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Ledger
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.ColumnPicker
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.SecurityNames

  # #814: the columns are the API's own (`Ledger.holdings_for_portfolio/1`
  # through `JSON.holding_fields/0`, the share the valuation's), so the
  # picker offers the figures an agent reads rather than a second calculation.
  @defaults ~w(market_value weight quantity unrealized_pnl_abs unrealized_pnl_pct)

  # The one place the key is written: the hook restores from the list's
  # `data-storage-key` and the handler pushes to it, and a picker that only
  # ever reads the key is a preference that silently never persists.
  @storage_key "wealth.holdings.columns"

  # In the order they are drawn. The depot is no column of the list: it stands
  # under the name, where a column of its own would take the room of two
  # figures.
  @column_keys @defaults ++ ~w(avg_cost latest_price currency depot isin wkn)

  # What says how much of a position there is, the best first.
  @leads ~w(market_value weight quantity)

  @doc "The browser key the picked columns are kept under."
  @spec storage_key() :: String.t()
  def storage_key, do: @storage_key

  @doc """
  The columns a pick names, in the order they are drawn: only known keys. A
  pick without one is no pick (`nil`), so the list never stands without a
  figure. A choice stored before Sprint 46 may name `security`, which was a
  column and is now every entry's name.
  """
  @spec choose([term()]) :: [String.t()] | nil
  def choose(columns) when is_list(columns) do
    case Enum.filter(@column_keys, &(&1 in columns)) do
      [] -> nil
      picked -> picked
    end
  end

  @doc """
  The columns `rows` are shown in: the pick (`choose/1`), or without one the
  value, the share, the quantity and the result (the amendment's point 10),
  and the depot where the rows lie in more than one.
  """
  @spec columns([String.t()] | nil, [map()]) :: [String.t()]
  def columns(picked, rows) do
    case picked && choose(picked) do
      nil ->
        if several?(rows, & &1.securities_account_id), do: @defaults ++ ["depot"], else: @defaults

      chosen ->
        chosen
    end
  end

  @doc """
  The widget's read for the scope `view_id` (`nil`: Everything), in the
  page's background task: the rows with their market value in the first
  portfolio's base currency, the largest first, and that currency. A
  view that vanished meanwhile reads Everything.
  """
  @spec read(integer() | nil) :: %{rows: [map()], base_currency: String.t()}
  def read(view_id) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    {view_id, rows} =
      case rows(view_id) do
        {:ok, rows} -> {view_id, rows}
        {:error, :view_not_found} -> {nil, elem(rows(nil), 1)}
      end

    valuation =
      case Valuation.for_view(view_id, base_currency: base_currency) do
        %{} = valuation -> valuation
        _refused -> nil
      end

    %{
      rows: rows |> put_base_values(valuation, base_currency) |> sort(),
      base_currency: base_currency
    }
  end

  @doc """
  The rows by what the list is about, their value: the largest first, those
  without one last, equal ones by name and depot.
  """
  @spec sort([map()]) :: [map()]
  def sort(rows) do
    rows
    |> Enum.sort_by(&{&1.security_name, &1.securities_account_name})
    |> Enum.sort_by(& &1.base_market_value, fn
      nil, other -> is_nil(other)
      _value, nil -> true
      value, other -> Decimal.compare(value, other) != :lt
    end)
  end

  @doc "The picker's groups (#850), every column key in exactly one."
  @spec column_groups() :: [{String.t(), [{String.t(), String.t()}]}]
  def column_groups do
    [
      {gettext("Position"), ~w(market_value weight quantity depot)},
      {gettext("Result"), ~w(unrealized_pnl_abs unrealized_pnl_pct)},
      {gettext("Price"), ~w(avg_cost latest_price currency)},
      {gettext("Identifiers"), ~w(isin wkn)}
    ]
    |> Enum.map(fn {legend, keys} -> {legend, Enum.map(keys, &{&1, column_label(&1)})} end)
  end

  # #1124 (Sprint 20 plan D-8): the rows read the scope the page reads
  # (ADR-0024) — the active view's positions across every portfolio,
  # Everything when none is picked — narrowed exactly as the view valuation
  # narrows its positions, so a holding the page's totals and notes count is
  # a row here. A view gone since the page resolved it degrades the page to
  # Everything, the way every other section's read does.
  # The rows are the API's projection, each portfolio's own, decorated with
  # the depot's name so the human column reads as a name where the payload
  # carries an id.
  @spec rows(integer() | nil) :: {:ok, [map()]} | {:error, :view_not_found}
  def rows(view_id) do
    with scope when not is_tuple(scope) <- Buckets.load_global_scope(view_id) do
      names = Map.new(Portfolios.list_securities_accounts(), &{&1.id, &1.name})

      rows =
        Portfolios.list_portfolios()
        |> Enum.flat_map(&Ledger.holdings_for_portfolio(&1.id))
        |> Enum.filter(
          &Buckets.position_in_scope?(scope, &1.securities_account_id, &1.security_id)
        )
        |> Enum.map(fn row ->
          Map.put(
            row,
            :securities_account_name,
            Map.get(names, row.securities_account_id, gettext("Unknown depot"))
          )
        end)
        # #1057 (pick J6.2 A): a name collides over the whole list — depot
        # names may read alike, the depot may be off; one security never does.
        |> SecurityNames.put_twin_ids(& &1.security_name)

      {:ok, rows}
    end
  end

  # #1332 and the D-9 finding (board 02 ①): the value is the base-currency
  # figure the page's total sums — the view valuation's own `market_value`
  # for the same (depot, security), the row and the total priced and converted
  # by one function (`Valuation`), a USD row at the latest stored rate — and
  # the share the valuation's own `weight`. Where that read was refused, a row
  # already in the base currency reads its own value (the same price, no
  # conversion); any other reads "—", never a figure in another currency under
  # a total it does not add to.
  defp put_base_values(rows, valuation, base_currency) do
    {positions, base} = valuation_positions(valuation, base_currency)

    Enum.map(rows, fn row ->
      position = Map.get(positions, {row.securities_account_id, row.security_id})

      Map.merge(row, %{
        base_market_value:
          if(position, do: position.market_value, else: own_base_value(row, base)),
        base_market_currency: base,
        base_weight: position && position.weight,
        base_unvalued_reason: position && Map.get(position, :unvalued_reason)
      })
    end)
  end

  defp valuation_positions(%{positions: positions, base_currency: base}, _base_currency) do
    {Map.new(positions, &{{&1.securities_account_id, &1.security_id}, &1}), base}
  end

  # The valuation is read in the page's base currency; without it, the rows
  # name that currency.
  defp valuation_positions(_none, base_currency), do: {%{}, base_currency}

  defp own_base_value(%{currency_code: code, market_value: value}, code), do: value
  defp own_base_value(_row, _base), do: nil

  defp column_label("market_value"), do: gettext("Value")
  defp column_label("weight"), do: gettext("Share")
  defp column_label("quantity"), do: pgettext("a position's", "Quantity")
  defp column_label("unrealized_pnl_abs"), do: gettext("Result")
  defp column_label("unrealized_pnl_pct"), do: Format.head(gettext("Result"), :percent)
  defp column_label("avg_cost"), do: gettext("Avg cost")
  defp column_label("latest_price"), do: gettext("Latest price")
  defp column_label("currency"), do: gettext("Currency")
  defp column_label("depot"), do: gettext("Depot")
  defp column_label("isin"), do: gettext("ISIN")
  defp column_label("wkn"), do: gettext("WKN")

  # A column's head with its unit. The price and the result are in the
  # security's own currency (`unit`), named here where all have one and beside
  # each figure where they differ.
  defp head("market_value", base, _unit), do: Format.head(column_label("market_value"), base)
  defp head("weight", _base, _unit), do: Format.head(column_label("weight"), :percent)

  defp head(key, _base, unit)
       when key in ~w(unrealized_pnl_abs avg_cost latest_price) and unit != nil,
       do: Format.head(column_label(key), unit)

  defp head(key, _base, _unit), do: column_label(key)

  defp one_currency(rows) do
    case rows |> Enum.map(& &1.currency_code) |> Enum.uniq() do
      [code] -> code
      _several -> nil
    end
  end

  defp several?(rows, key), do: rows |> Enum.uniq_by(key) |> length() > 1

  # #1125 (board 04, found while drawing 1) and board
  # ux-design-2026-10-07/02-money-findings: a result carries the colour of the
  # sign it is displayed with.
  defp tone(row, "unrealized_pnl_abs"), do: Format.displayed_sign(row.unrealized_pnl_abs, 0)
  defp tone(row, "unrealized_pnl_pct"), do: Format.displayed_percent_sign(row.unrealized_pnl_pct)
  defp tone(_row, _key), do: nil

  # #1366 line 7 (Sprint 32 W5): a percent in a name („4,00 %“) is bound
  # to its figure with a no-break space, so an opened entry's name, which
  # breaks anywhere, never splits it; the stored name is unchanged.
  defp bound_percent(%{security_name: name}) when is_binary(name),
    do: String.replace(name, ~r/(\d) %/u, "\\1\u00A0%")

  defp bound_percent(%{security_name: name}), do: to_string(name)

  # #1332 (board 02 ①) and the closing act (S3): a position in no total says
  # why where its value would stand: it has no price, or no exchange rate
  # reaches the base currency (the valuation's own reason).
  defp missing(%{latest_price: nil}), do: gettext("no price · not in the total")

  defp missing(%{base_unvalued_reason: :missing_fx}),
    do: gettext("no exchange rate · not in the total")

  defp missing(_row), do: nil

  attr(:row, :map, required: true)
  attr(:key, :string, required: true)
  attr(:unit, :any, required: true, doc: "the one currency the head names, or nil")

  # One figure of a position.
  defp figure(%{key: "market_value", row: %{base_market_value: nil} = row} = assigns) do
    assigns = assign(assigns, :reason, missing(row))

    ~H"""
    <.why :if={@reason} words={@reason} /><%= if !@reason, do: "—" %>
    """
  end

  defp figure(%{key: "market_value"} = assigns),
    do: ~H"<Figures.whole_amount value={@row.base_market_value} />"

  defp figure(%{key: "weight"} = assigns), do: ~H"<%= Format.percent(@row.base_weight) %>"

  # A quantity keeps the projection's own digits (#1125 leaves them); the
  # separators are the reader's.
  defp figure(%{key: "quantity"} = assigns), do: ~H"<%= Format.exact(@row.quantity) %>"

  defp figure(%{key: "unrealized_pnl_abs"} = assigns) do
    ~H"""
    <Figures.whole_amount value={@row.unrealized_pnl_abs} signed /><.currency :if={@row.unrealized_pnl_abs} row={@row} unit={@unit} />
    """
  end

  # #1142 (board 02): a position on no cost has no return, so the cell is the
  # dash with its reason in the tooltip and for the screen reader. The ledger
  # leaves the percentage nil exactly where the cost basis is zero, and both
  # nil where there is no price.
  defp figure(%{key: "unrealized_pnl_pct", row: %{unrealized_pnl_pct: nil} = row} = assigns)
       when not is_nil(row.unrealized_pnl_abs) do
    ~H"""
    <span class="trade-pa--na" title={gettext("No return: no cost basis")}><span aria-hidden="true">—</span> <span class="visually-hidden"><%= gettext("no return, no cost basis") %></span></span>
    """
  end

  defp figure(%{key: "unrealized_pnl_pct"} = assigns),
    do: ~H"<%= Format.signed_percent(@row.unrealized_pnl_pct) %>"

  # #1125 (board 04, pick N5 A; ADR-0016 §4): a price per unit is the history's
  # stored figure (R10c), so the list, the Kurse tab and the history print one
  # stored quote alike. The API and MCP serve every digit.
  defp figure(%{key: "avg_cost"} = assigns) do
    ~H"""
    <%= price(@row.avg_cost) %><.currency :if={@row.avg_cost} row={@row} unit={@unit} />
    """
  end

  # #1332 (board 02 ①): a price that is not a quote is named under it.
  defp figure(%{key: "latest_price", row: %{latest_price: nil}} = assigns),
    do: ~H"<.why words={missing(@row)} />"

  defp figure(%{key: "latest_price"} = assigns) do
    ~H"""
    <%= price(@row.latest_price) %><.currency row={@row} unit={@unit} /><small :if={@row.price_source == :trade} class="entries__line"><%= trade_note(@row) %></small>
    """
  end

  defp figure(assigns) do
    assigns = assign(assigns, :code, code(assigns.row, assigns.key) || "—")
    ~H"<%= @code %>"
  end

  defp code(row, "currency"), do: row.currency_code
  defp code(row, "isin"), do: row.isin
  defp code(row, "wkn"), do: row.wkn

  defp trade_note(row), do: gettext("Trade price · %{date}", date: Format.date(row.price_date))

  defp price(%Decimal{} = price), do: Format.stored_figure(price)
  defp price(_none), do: "—"

  attr(:words, :string, required: true, doc: "the reason, a middle dot and what follows from it")

  # Why a figure is missing: its first words in the figure's place, all of them
  # in the tooltip, for a screen reader and in an opened entry, as an amount
  # without cents says its exact one.
  defp why(assigns) do
    assigns = assign(assigns, :brief, assigns.words |> String.split(" · ") |> hd())

    ~H"""
    <span class="whole-amount entries__why" title={@words}><span class="whole-amount__brief" aria-hidden="true"><%= @brief %></span><span class="whole-amount__exact visually-hidden"><%= @words %></span></span>
    """
  end

  attr(:row, :map, required: true)
  attr(:unit, :any, required: true)

  # The currency beside a figure, where the head names none.
  defp currency(assigns) do
    ~H"""
    <%= if !@unit do %><%= " " %><small class="value-suffix entries__unit"><%= @row.currency_code %></small><% end %>
    """
  end

  # The tile that holds the columns as a table: each is as wide as its widest
  # figure or its head's longest word. test/browser/section_widgets.js holds
  # the sum against the page.
  defp table_from(rows, columns, unit) do
    for key <- columns do
      rows
      |> Enum.map(&width(&1, key, unit))
      |> Enum.max(fn -> 0 end)
      |> max(Figures.words_width(column_label(key)))
    end
    |> Figures.table_from()
  end

  # A currency beside a figure (`.entries__unit`) and the space before it.
  @unit 38

  defp width(%{base_market_value: nil} = row, "market_value", _unit),
    do: row |> missing() |> Figures.words_width()

  defp width(row, "market_value", _unit), do: Figures.figure_width(row.base_market_value, 0)

  defp width(row, "weight", _unit),
    do: row.base_weight |> percent() |> Figures.figure_width(1, plain: true)

  defp width(row, "quantity", _unit), do: Figures.figure_width(row.quantity, nil)

  defp width(row, "unrealized_pnl_abs", unit),
    do:
      Figures.figure_width(row.unrealized_pnl_abs, 0, signed: true) + if(unit, do: 0, else: @unit)

  defp width(row, "unrealized_pnl_pct", _unit),
    do: row.unrealized_pnl_pct |> percent() |> Figures.figure_width(1, signed: true, plain: true)

  defp width(row, "avg_cost", unit), do: price_width(row.avg_cost, unit)

  defp width(%{latest_price: nil} = row, "latest_price", _unit),
    do: row |> missing() |> Figures.words_width()

  defp width(row, "latest_price", unit) do
    note = if row.price_source == :trade, do: trade_note(row)
    max(price_width(row.latest_price, unit), Figures.words_width(note))
  end

  defp width(row, key, _unit), do: row |> code(key) |> Figures.words_width()

  defp percent(%Decimal{} = fraction), do: Decimal.mult(fraction, 100)
  defp percent(nil), do: nil

  # A price has up to four places (`Format.stored_figure/1`).
  defp price_width(price, unit),
    do: Figures.figure_width(price, 4) + if(unit, do: 0, else: @unit)

  # -- the list -----------------------------------------------------------------

  attr(:prefix, :string, default: "holdings", doc: "the prefix of the section's ids")
  attr(:rows, :list, required: true)
  attr(:columns, :list, required: true, doc: "`columns/2`'s answer")
  attr(:picker_open?, :boolean, required: true)

  @doc "The column picker, in the section's head."
  def picker(assigns) do
    ~H"""
    <%!-- #850: the shared grouped popover (DESIGN.md → Overlays, pick
         E3). It sits in the head, because it opens over the list. Not
         offered over an empty state — picking columns for a list that is
         not there is an offer with nothing behind it. --%>
    <div :if={@rows != []} class="popover-container">
      <ColumnPicker.toggle
        id={@prefix <> "-column-toggle"}
        open={@picker_open?}
        on_toggle="toggle_column_picker"
      />
      <ColumnPicker.picker
        :if={@picker_open?}
        id={@prefix <> "-column-picker"}
        form_id={@prefix <> "-column-form"}
        on_change="set_holdings_columns"
        on_close="close_column_picker"
        toggle_id={@prefix <> "-column-toggle"}
        groups={column_groups()}
        selected={@columns}
      />
    </div>
    """
  end

  attr(:prefix, :string, default: "holdings", doc: "the prefix of the section's ids")
  attr(:rows, :list, required: true)
  attr(:columns, :list, required: true, doc: "`columns/2`'s answer")
  attr(:base_currency, :string, required: true)

  @doc "The section's body: the basis line and the positions in the picked columns."
  def table(assigns) do
    unit = one_currency(assigns.rows)
    drawn = assigns.columns -- ["depot"]
    # The depot alone is no figure, so a pick of it shows the value with it.
    drawn = if drawn == [], do: ["market_value"], else: drawn

    assigns =
      assign(assigns,
        unit: unit,
        drawn: drawn,
        lead: Enum.find(@leads, hd(drawn), &(&1 in drawn)),
        storage_key: @storage_key
      )

    ~H"""
    <%!-- #1090 (board 08 ①): a basis line about the rows, in the
         screen's nouns. That the list is the API's own projection
         stays true and is said where it helps: the API guide and the
         column picker's grouping. --%>
    <%!-- #1332 (board 02 ①) and D-9: the rule the total uses, named,
         and the currency the market value is in. #1435 (4), L5
         (board ux-design-2026-11-12-sprint29/06 ⑤): one sentence on
         the line, what the total sums behind its ⓘ (I1). A `div`: a
         <details> is not phrasing content. --%>
    <div class="summary-basis" data-role="positions-basis">
      <%= gettext(
        "One row per depot and security, valued at the newer of the latest stored close and the last own booked price."
      ) %>
      <AppShell.section_info>
        <:line>
          <%= gettext("Market value in %{currency}, the figure the total sums.",
            currency: @base_currency
          ) %>
        </:line>
      </AppShell.section_info>
    </div>
    <%= if @rows == [] do %>
      <div id={@prefix <> "-none"} role="status">
        <Missing.note ways={[Missing.booking()]}><%= gettext("No holdings yet") %></Missing.note>
      </div>
    <% else %>
      <div
        id={@prefix <> "-positions-wrapper"}
        phx-hook="ColumnPrefs"
        data-storage-key={@storage_key}
        data-restore-event="set_holdings_columns"
      >
        <Figures.entries
          id={@prefix <> "-list"}
          label={Portfolixir.Dashboards.Widgets.title("positions")}
          name_label={gettext("Position")}
          entries={@rows}
          entry_id={&"#{&1.securities_account_id}-#{&1.security_id}"}
          name={&bound_percent/1}
          table_from={table_from(@rows, @drawn, @unit)}
        >
          <:column
            :for={key <- @drawn}
            :let={row}
            label={head(key, @base_currency, @unit)}
            lead={key == @lead}
            tone={&tone(&1, key)}
          ><.figure row={row} key={key} unit={@unit} /></:column>
          <:tag :let={row}><SecurityNames.twin_id tag={row.twin_id} /></:tag>
          <:note :let={row} :if={"depot" in @columns}><%= row.securities_account_name %></:note>
        </Figures.entries>
      </div>
    <% end %>
    """
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:columns, :any, required: true, doc: "the pick (`choose/1`), or nil before one")
  attr(:picker_open?, :boolean, default: false)
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Positionen“ with its column picker, one form in every width class."
  def widget(assigns) do
    rows = if is_map(assigns.card), do: assigns.card.rows, else: []

    assigns =
      assign(assigns,
        prefix: "dashboard-positions" <> assigns.item.uid,
        rows: rows,
        columns: columns(assigns.columns, rows)
      )

    ~H"""
    <Widget.frame
      id={@prefix}
      item={@item}
      title={Portfolixir.Dashboards.Widgets.title("positions")}
      scope_label={@scope_label}
    >
      <:info>
        <%= gettext("One row per depot and security of the view: the holdings projection, GET /api/v1/portfolios/:id/holdings, its fields the picker's columns. The value and its share are the view valuation's for the same depot and security, GET /api/v1/valuation, the value in the base currency, the share of the listed positions' value together, without cash. The result is not realized: the value at the latest price less the cost, in the security's own currency.") %>
      </:info>
      <:switch>
        <.picker prefix={@prefix} rows={@rows} columns={@columns} picker_open?={@picker_open?} />
      </:switch>
      <:shared>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="positions-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="positions-failed">
          <%= gettext("Couldn't load the positions.") %>
        </p>
      </:shared>
      <.table
        :if={is_map(@card)}
        prefix={@prefix}
        rows={@rows}
        columns={@columns}
        base_currency={@card.base_currency}
      />
    </Widget.frame>
    """
  end
end
