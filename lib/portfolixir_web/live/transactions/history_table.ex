defmodule PortfolixirWeb.Transactions.HistoryTable do
  @moduledoc """
  The transaction history as the page lists it: the summary per kind and
  currency, the table with its pickable columns and the phone's two-line
  rows, both sectioned by month. Markup and the words on it; the page owns
  the state, and a booking's figures are
  `PortfolixirWeb.Transactions.Figures`'.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames
  alias PortfolixirWeb.TransactionKindLabel
  alias PortfolixirWeb.Transactions.Figures
  alias PortfolixirWeb.Transactions.LedgerChecks

  # #732: the pickable columns — the human half of the API's `fields=` sparse
  # fieldset (FR-37). Keys follow the serializers' field names where a field
  # exists there; `security` and `account` are the human joins over the id
  # fields — `account` over `cash_account_id` (and a transfer's
  # `counter_cash_account_id`), else `securities_account_id` (#1084).
  # The running-balance column is deliberately NOT here: it stays governed by
  # its own rule (exactly one account narrowed), because a picker that can
  # summon it outside that narrowing would fake a meaningless balance.
  # The amount rides in the defaults (#786): a dividend row shows what was
  # paid, not only its quantity. The currency is the amount's suffix, so its
  # own column stays in the picker rather than in the defaults. The account
  # rides in them too (#1084, pick J3.2 A): the amount beside it is that
  # account's view, and a cash booking names nothing else.
  @default_columns [
    "date",
    "type",
    "security",
    "account",
    "quantity",
    "price",
    "gross_amount"
  ]
  @column_keys @default_columns ++ ["currency", "fees", "taxes", "notes"]
  @numeric_columns ["quantity", "price", "gross_amount", "fees", "taxes"]

  attr(:summary, :map, required: true, doc: "what `summarise/2` gives")

  attr(:left_out_path, :string,
    required: true,
    doc: "the history filtered to the transfers no sum adds"
  )

  @doc "The counts and sums per kind of the bookings the filter selects."
  def history_summary(assigns) do
    ~H"""
    <div id="transaction-summary" class="transaction-summary" role="status">
      <span class="summary-total">
        <strong data-role="summary-total"><%= @summary.total %></strong>
        <%= gettext("transactions") %>
      </span>
      <%= for row <- @summary.by_type do %>
        <span class="summary-type" data-type={row.type}>
          <%= TransactionKindLabel.label(row.type) %>:
          <strong data-role="summary-count"><%= row.count %></strong>
          · <.currency_totals totals={row.totals} />
        </span>
      <% end %>
      <%!-- S35 L4 (#1577): the transfers across two currencies no sum
           adds, counted, and where each is corrected (listed, never
           rewritten). --%>
      <%!-- The closing act: the link keeps the changed-since cut, so
           the count and the list it opens agree. --%>
      <.link
        :if={@summary.left_out > 0}
        patch={@left_out_path}
        class="summary-left-out"
        data-role="summary-left-out"
      >
        <%= ngettext(
          "%{count} transfer across two currencies not summed",
          "%{count} transfers across two currencies not summed",
          @summary.left_out
        ) %>
      </.link>
      <%!-- #1435 (4), L5 (board ux-design-2026-11-12-sprint29/06 ⑨):
           the set and the currency on the line, how each kind is
           summed behind its ⓘ (I1). --%>
      <div class="summary-basis" data-role="summary-basis">
        <%= gettext("Counts and the cash moved per kind of the transactions this filter selects, summed per currency and not converted.") %>
        <AppShell.section_info>
          <:line>
            <%= gettext("Each kind is summed in its own direction; a sell whose fees and taxes exceed its proceeds lowers the sells' sum.") %>
          </:line>
        </AppShell.section_info>
      </div>
    </div>
    """
  end

  attr(:months, :list, required: true, doc: "what `grouped_by_month/1` gives")
  attr(:columns, :list, required: true)
  attr(:account_ids, :list, required: true, doc: "the account chips in view")
  attr(:account_names, :map, required: true)
  attr(:balance_account, :any, required: true, doc: "the one account in view, or nil")
  attr(:running_balances, :any, required: true)
  attr(:dq_filter, :any, required: true)
  attr(:row_menu_id, :any, required: true)
  attr(:twin_tags, :map, required: true)
  attr(:twin_ids, :map, required: true)

  @doc "The bookings, as the table and as the phone's rows."
  def history_rows(assigns) do
    ~H"""
    <div
      id="transaction-table-wrapper"
      class="data-table-wrapper"
      phx-hook="ColumnPrefs"
      data-storage-key="transactions.columns"
      data-restore-event="set_tx_columns"
      data-current-columns={Jason.encode!(@columns)}
    >
      <table id="transaction-list">
        <thead>
          <tr>
            <th :for={key <- @columns} {num_attrs(key)}><%= column_label(key) %></th>
            <%!-- The running balance is only meaningful for ONE
                  account, so the column appears exactly when the
                  chips narrow to one and not before — never via the
                  picker. --%>
            <th :if={@balance_account} class="num col-subject">
              <%= gettext("Balance") %>
              <small><%= @balance_account.currency_code %></small>
            </th>
            <%!-- #809: row actions behind the kebab, never as
                  standing buttons on every row (Tables pattern). --%>
            <th class="row-actions-head">
              <span class="visually-hidden"><%= gettext("Actions") %></span>
            </th>
          </tr>
        </thead>
        <tbody>
          <%= for group <- @months do %>
            <tr class="tx-group-head" data-month-group={group.id}>
              <th
                colspan={length(@columns) + if(@balance_account, do: 2, else: 1)}
                scope="colgroup"
              >
                <%!-- #1083 (pick J3 A): the count alone. The sums
                      per kind and currency are the summary's,
                      above, under their basis line. --%>
                <span class="tx-group-month"><%= group.label %></span>
                <span class="tx-group-subtotal">
                  <%= ngettext("%{count} transaction", "%{count} transactions", group.count,
                    count: group.count) %>
                </span>
              </th>
            </tr>
            <%= for transaction <- group.transactions do %>
              <tr data-transaction={transaction.id}>
                <%= for key <- @columns do %>
                  <%= case key do %>
                    <% "quantity" -> %>
                      <%= if transaction.type == "split" do %>
                        <%!-- A split carries no quantity/price of
                              its own: show the ratio where the
                              quantity would be (E17 review,
                              finding 7), in the column's `.num`
                              alignment (#913). --%>
                        <td class="num" data-role="split-ratio">
                          <%= Figures.split_ratio_label(transaction) %>
                        </td>
                      <% else %>
                        <td class="num"><%= Format.quantity(transaction.quantity) %></td>
                      <% end %>
                    <% "price" -> %>
                      <%!-- #1073: the price with the digits it was
                            stored with (R10c), as the notes drawer
                            shows it. #1148 (board 03, pick N11 A):
                            in its own currency, the booking's, as
                            the value suffix; a dash carries none. --%>
                      <%= if transaction.type == "split" or is_nil(transaction.price) do %>
                        <td class="num" data-role="price">—</td>
                      <% else %>
                        <td class="num" data-role="price"><%= Format.stored_figure(transaction.price) %><small class="value-suffix"><%= transaction.currency_code %></small></td>
                      <% end %>
                    <% "gross_amount" -> %>
                      <%!-- The booking's money as the cash account sees it,
                            the currency as the value's suffix (value-slot
                            rule, 2026-09-12). --%>
                      <%= case Figures.tx_money(transaction) do %>
                        <% nil -> %>
                          <td class="num" data-role="amount">—<.dq_figure filter={@dq_filter} transaction={transaction} /></td>
                        <% amount -> %>
                          <td class="num" data-role="amount">
                            <%= Figures.signed_money(transaction, amount, @account_ids) %><small class="value-suffix"><%= Figures.money_currency(transaction) %></small><.dq_figure filter={@dq_filter} transaction={transaction} />
                          </td>
                      <% end %>
                    <% "account" -> %>
                      <%!-- #1084 (pick J3.2 A): the account the
                            amount moved through, each stored name
                            in its own <bdi> (H8.8). A name that
                            wraps (U1 review). --%>
                      <td class="cell-name" data-role="account"><.arrow_names names={tx_accounts(transaction, @account_names)} /></td>
                    <% "security" -> %>
                      <%!-- #1155 (board 08, N14 = A): a twin's
                            identifier after its name, decided over
                            the loaded history. --%>
                      <td {cell_attrs(key)} data-role="history-security"><%= tx_cell(transaction, key) %><SecurityNames.twin_id tag={@twin_ids[transaction.security_id]} /></td>
                    <% _other -> %>
                      <td {cell_attrs(key)}><%= tx_cell(transaction, key) %></td>
                  <% end %>
                <% end %>
                <td :if={@balance_account} class="num col-subject" data-role="running-balance">
                  <%!-- Absent, never repeated: a row that does not
                        move this account carries no balance, because
                        the previous row's figure would read as
                        "nothing happened here". --%>
                  <%= running_balance(@running_balances, transaction) %>
                </td>
                <td class="row-actions">
                  <.row_kebab id={"tx-kebab-#{transaction.id}"} transaction={transaction} open?={@row_menu_id == transaction.id} twin_tags={@twin_tags} />
                </td>
              </tr>
            <% end %>
          <% end %>
        </tbody>
      </table>
    </div>
    <%!-- #799 (UX-DR27): under 560 px the history gives way to
         these two-line rows — the month heads stay; date · kind
         over the subject, the signed amount over the size the
         journal never showed. --%>
    <ul id="transaction-phone-rows" class="phone-rows" aria-label={gettext("Transactions")}>
      <%= for group <- @months do %>
        <li class="phone-rows__group" data-month-group={group.id}>
          <span class="tx-group-month"><%= group.label %></span>
          <span class="tx-group-subtotal">
            <%= ngettext("%{count} transaction", "%{count} transactions", group.count,
              count: group.count) %>
          </span>
        </li>
        <li
          :for={transaction <- group.transactions}
          class="phone-row"
          data-role="phone-row"
          data-transaction={transaction.id}
        >
          <span class="phone-row__body">
            <span class="phone-row__name">
              <%= Format.date(transaction.date) %> · <%= TransactionKindLabel.label(
                transaction.type
              ) %>
            </span>
            <%!-- The Konto cell's names where the booking has no
                  security: a transfer names both of its accounts
                  (U1 review), one span so they flow as one line. --%>
            <span :if={phone_subject(transaction, @account_names) != []} class="phone-row__ids">
              <span data-role="phone-subject"><.arrow_names names={phone_subject(transaction, @account_names)} /><SecurityNames.twin_id tag={@twin_ids[transaction.security_id]} /></span>
            </span>
          </span>
          <span class="phone-row__figures">
            <span class="phone-row__figure" data-role="phone-amount"><%= PrivacyMode.html(Figures.phone_amount(transaction, @account_ids)) %></span>
            <span :if={Figures.phone_size(transaction)} class="phone-row__figure2" data-role="phone-size">
              <%= PrivacyMode.html(Figures.phone_size(transaction)) %>
            </span>
            <span
              :if={@balance_account}
              class="phone-row__figure2"
              data-role="running-balance"
            >
              <%= gettext("Balance") %> <%= running_balance(@running_balances, transaction) %><small class="value-suffix"><%= @balance_account.currency_code %></small>
            </span>
          </span>
          <%!-- A ledger check's line (Sprint 23 V1) is the row's own
                note on its second grid line, under the body and the
                figures: as a figure it did not wrap and widened the
                figures until the first column broke the date and the
                kind mid-word (S33 closing act, 393 px). --%>
          <span
            :if={dq_figure(@dq_filter, transaction)}
            class="phone-row__note"
            data-role="dq-figure"
          ><%= PrivacyMode.html(LedgerChecks.figure_text(dq_figure(@dq_filter, transaction))) %></span>
          <.row_kebab
            id={"tx-phone-kebab-#{transaction.id}"}
            transaction={transaction}
            open?={@row_menu_id == transaction.id}
            twin_tags={@twin_tags}
          />
        </li>
      <% end %>
    </ul>
    """
  end

  # #809: the row's kebab, on the table row and on the phone row. The menu
  # itself is rendered once at the page level so its popover is never clipped
  # by the table scroller.
  attr(:id, :string, required: true)
  attr(:transaction, :map, required: true)
  attr(:open?, :boolean, required: true)
  attr(:twin_tags, :map, default: %{})

  # #870: named for its row through the shared trigger, the booking composed
  # from its kind, its subject and its date — a twin security's subject with
  # its ISIN (the closing act, UAT-13), so two twins' bookings of one day
  # never share a name.
  defp row_kebab(assigns) do
    ~H"""
    <AppShell.row_kebab
      id={@id}
      row={row_name(@transaction, @twin_tags)}
      open={@open?}
      phx-click="open_row_menu"
      phx-value-id={@transaction.id}
    />
    """
  end

  def row_name(transaction, twin_tags) do
    AppShell.row_name([
      TransactionKindLabel.label(transaction.type),
      kebab_subject(transaction, twin_tags),
      Format.date(transaction.date)
    ])
  end

  defp kebab_subject(%{security: %{name: name} = security}, twin_tags) when is_binary(name),
    do: SecurityNames.label(twin_tags, security)

  defp kebab_subject(transaction, _twin_tags),
    do: account_name(transaction.cash_account) || account_name(transaction.securities_account)

  # #1155 (board 08, N14 = A): the table rule's identifiers (ISIN, else WKN,
  # else the number) over every security of the loaded history, so a filter
  # never adds or removes a tag.
  def twin_ids(transactions) do
    transactions
    |> Enum.flat_map(fn
      %{security: %{id: id, name: name} = security} when is_binary(name) ->
        [%{security_id: id, isin: security.isin, wkn: security.wkn, name: name}]

      _other ->
        []
    end)
    |> Enum.uniq_by(& &1.security_id)
    |> SecurityNames.twin_id_map(& &1.name)
  end

  def twin_tags(transactions) do
    transactions
    |> Enum.flat_map(fn
      %{security: %{id: _, name: name} = security} when is_binary(name) -> [security]
      _other -> []
    end)
    |> SecurityNames.tags()
  end

  # Sprint 23 V1 (board 01 ①a): under a ledger check's filter, a row's
  # second line gives the figure the check compares with the amount above.
  attr(:filter, :map, default: nil)
  attr(:transaction, :map, required: true)

  defp dq_figure(assigns) do
    assigns = assign(assigns, :figure, dq_figure(assigns.filter, assigns.transaction))

    ~H"""
    <small :if={@figure} class="cell-note" data-role="dq-figure"><%= PrivacyMode.html(LedgerChecks.figure_text(@figure)) %></small>
    """
  end

  defp dq_figure(nil, _transaction), do: nil
  defp dq_figure(%{figures: figures}, %{id: id}), do: Map.get(figures, id)

  # One figure per currency, so a total always names the money it is in.
  attr(:totals, :list, required: true)

  # A kind whose every booking is left out of the sums (#1577) has none.
  defp currency_totals(%{totals: []} = assigns), do: ~H"—"

  defp currency_totals(assigns) do
    ~H"""
    <span :for={{entry, index} <- Enum.with_index(@totals)} class="currency-total">
      <%= if index > 0, do: " · " %><%= Format.money(entry.total) %>
      <small><%= entry.currency %></small>
    </span>
    """
  end

  defp running_balance(nil, _transaction), do: "—"

  defp running_balance(balances, transaction) do
    case Map.get(balances, transaction.id) do
      %Decimal{} = balance -> Format.money(balance)
      nil -> "—"
    end
  end

  # Section the (already date-desc) history into month chunks (#414
  # follow-up). chunk_by works because the list is pre-sorted, so consecutive
  # same-month rows are adjacent and order is preserved. A head carries its
  # month's count and no sum (#1083, pick J3 A): an unsigned sum across kinds
  # is neither a cash flow nor a turnover, and the summary above already
  # states the sums per kind and currency under its basis line.
  def grouped_by_month(transactions) do
    transactions
    |> Enum.chunk_by(fn tx -> {tx.date.year, tx.date.month} end)
    |> Enum.map(fn chunk ->
      first = hd(chunk)

      %{
        id: month_group_id(first.date),
        label: month_group_label(first.date),
        transactions: chunk,
        count: length(chunk)
      }
    end)
  end

  defp month_group_id(date) do
    "#{date.year}-#{date.month |> Integer.to_string() |> String.pad_leading(2, "0")}"
  end

  # Month names through gettext (fix round), so the German history reads
  # "März 2026" instead of leaking strftime's English %B — same precedent as
  # the income matrix month abbreviations (Steve UAT, reconsolidation).
  defp month_group_label(date), do: "#{month_name(date.month)} #{date.year}"

  defp month_name(1), do: gettext("January")
  defp month_name(2), do: gettext("February")
  defp month_name(3), do: gettext("March")
  defp month_name(4), do: gettext("April")
  defp month_name(5), do: gettext("May")
  defp month_name(6), do: gettext("June")
  defp month_name(7), do: gettext("July")
  defp month_name(8), do: gettext("August")
  defp month_name(9), do: gettext("September")
  defp month_name(10), do: gettext("October")
  defp month_name(11), do: gettext("November")
  defp month_name(12), do: gettext("December")

  # #1577 (S35 L4): a stored transfer across two currencies moved one amount
  # in two currencies (#1490), so it has no one currency to be summed in: its
  # kind counts it, no sum adds it, and `left_out` says how many the filter
  # holds, for the line that leads to where each is corrected.
  def summarise(transactions, left_out_ids) do
    summed? = &(not MapSet.member?(left_out_ids, &1.id))

    by_type =
      transactions
      |> Enum.group_by(& &1.type)
      |> Enum.map(fn {type, list} ->
        %{
          type: type,
          count: length(list),
          totals: list |> Enum.filter(summed?) |> totals_by_currency()
        }
      end)
      |> Enum.sort_by(& &1.type)

    %{
      total: length(transactions),
      by_type: by_type,
      left_out: Enum.count(transactions, &(not summed?.(&1)))
    }
  end

  @doc """
  The summary of the sums `Portfolixir.Ledger.History.sums/1` gives over
  every booking a filter keeps.
  """
  def summarise(sums) do
    by_type =
      sums
      |> Enum.group_by(& &1.booking.type)
      |> Enum.map(fn {type, of_type} ->
        summed = for %{left_out?: false, booking: booking} <- of_type, do: booking
        %{type: type, count: bookings(of_type), totals: totals_by_currency(summed)}
      end)
      |> Enum.sort_by(& &1.type)

    %{
      total: bookings(sums),
      by_type: by_type,
      left_out: sums |> Enum.filter(& &1.left_out?) |> bookings()
    }
  end

  defp bookings(sums), do: sums |> Enum.map(& &1.count) |> Enum.sum()

  # Booked amounts are summed **per currency** and never across them. A single
  # figure adding dollars to euros is not a smaller lie for being one number,
  # and UX-DR21 asks a surface to name what it aggregates -- which a
  # currency-less total cannot do. No conversion happens here: the summary
  # counts what was booked, and converting it would make it a different figure
  # that would then need its own rate basis.
  defp totals_by_currency(transactions) do
    transactions
    |> Enum.group_by(&Figures.money_currency/1)
    |> Enum.map(fn {currency, list} -> %{currency: currency, total: sum_amount(list)} end)
    |> Enum.sort_by(& &1.currency)
  end

  # The same figure the Betrag cell shows (#1209), in the kind's direction: a
  # kind's sum is the cash its bookings moved, and a sell whose fees exceed
  # its proceeds takes its loss off the sells' sum.
  defp sum_amount(transactions) do
    Enum.reduce(transactions, Decimal.new(0), fn tx, acc ->
      Decimal.add(acc, Figures.tx_money(tx) || Decimal.new(0))
    end)
  end

  # #850: the picker's groups, every key of `@column_keys` in exactly one
  # (the picker test pins that none is dropped).
  def column_groups do
    [
      {gettext("Booking"), ~w(date type security account)},
      {gettext("Amounts"), ~w(quantity price gross_amount fees taxes)},
      {gettext("Other"), ~w(currency notes)}
    ]
    |> Enum.map(fn {legend, keys} -> {legend, Enum.map(keys, &{&1, column_label(&1)})} end)
  end

  @doc "The columns the history opens with."
  def default_columns, do: @default_columns

  @doc """
  The requested columns in the registry's order; an empty selection is a
  broken table rather than a preference, so it falls back to the defaults
  (the securities picker's precedent).
  """
  def choose_columns(requested) do
    case Enum.filter(@column_keys, &(&1 in requested)) do
      [] -> @default_columns
      chosen -> chosen
    end
  end

  defp column_label("date"), do: gettext("Date")
  defp column_label("type"), do: gettext("Type")
  defp column_label("security"), do: gettext("Security")
  # The chips' word for the same accounts (#1084): a booking the chip
  # "Demo Cash" selects reads "Demo Cash" in this column.
  defp column_label("account"), do: gettext("Account")
  defp column_label("quantity"), do: gettext("Quantity")
  defp column_label("price"), do: gettext("Price")
  defp column_label("currency"), do: gettext("Currency")
  defp column_label("gross_amount"), do: gettext("Amount")
  defp column_label("fees"), do: gettext("Fees")
  defp column_label("taxes"), do: gettext("Taxes")
  defp column_label("notes"), do: gettext("Notes")

  # The date reads under the locale like every other figure in this table
  # (#786 localized the numbers and left this one; the phone row beside it has
  # read German since #799, so the two disagreed on one route).
  defp tx_cell(transaction, "date"), do: Format.date(transaction.date)
  defp tx_cell(transaction, "type"), do: TransactionKindLabel.label(transaction.type)
  defp tx_cell(transaction, "security"), do: transaction.security && transaction.security.name
  defp tx_cell(transaction, "currency"), do: transaction.currency_code
  defp tx_cell(transaction, "fees"), do: Format.money(transaction.fees)
  defp tx_cell(transaction, "taxes"), do: Format.money(transaction.taxes)
  defp tx_cell(transaction, "notes"), do: transaction.notes

  # The Konto column's names (#1084, pick J3.2 A): the cash account the
  # amount moved through — the account whose view the Betrag is — both of a
  # cash transfer's, sender first; both depots of a security transfer, the
  # sending one first, as the delete dialog's box names them (U1 review);
  # without a cash account the depot (a delivery); a split names none.
  # `phone_subject/2`'s order without the security, so the phone row stays
  # the table condensed (UX-DR27). A receiving account or depot the page's
  # lists do not carry is left out rather than named by id.
  defp tx_accounts(%{type: "cash_transfer"} = transaction, names) do
    [
      account_name(transaction.cash_account),
      Map.get(names.cash, transaction.counter_cash_account_id)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp tx_accounts(%{type: "security_transfer"} = transaction, names) do
    [
      account_name(transaction.securities_account),
      Map.get(names.depots, transaction.counter_securities_account_id)
    ]
    |> Enum.reject(&is_nil/1)
  end

  defp tx_accounts(transaction, _names) do
    case account_name(transaction.cash_account) ||
           account_name(transaction.securities_account) do
      nil -> []
      name -> [name]
    end
  end

  defp account_name(%{name: name}) when is_binary(name), do: name
  defp account_name(_not_loaded_or_nil), do: nil

  # Stored names joined by the app's arrow, each in its own <bdi> (H8.8) and
  # the " → " outside them: the Konto cell and the phone row's subject.
  attr(:names, :list, required: true)

  defp arrow_names(assigns) do
    ~H"""
    <%= for {name, index} <- Enum.with_index(@names) do %><%= if index > 0, do: " → " %><bdi><%= name %></bdi><% end %>
    """
  end

  defp num_attrs(key) when key in @numeric_columns, do: %{class: "num"}
  defp num_attrs(_key), do: %{}

  # A body cell's class (U1 review): the history is a reading table that
  # fits its wrapper, so the names wrap (`.cell-name`), the date and the kind
  # stay on one line, and a figure is `.num`, which never wraps.
  defp cell_attrs("date"), do: %{class: "cell-date"}
  defp cell_attrs("type"), do: %{class: "cell-kind"}
  defp cell_attrs("security"), do: %{class: "cell-name"}
  defp cell_attrs(key), do: num_attrs(key)

  # The phone row's lines (#799): the subject the booking touched, the money
  # as the cash account sees it with its currency, and the size — quantity ×
  # price, the quantity alone, a split's ratio — where the booking has one.
  # The subject is the security, else the Konto cell's names: a cash
  # transfer names both of its accounts, sender first, so a row that reads
  # as arriving in the receiver's view still says where the money came from
  # (U1 review).
  defp phone_subject(%{security: %{name: name}}, _names) when is_binary(name), do: [name]
  defp phone_subject(transaction, names), do: tx_accounts(transaction, names)
end
