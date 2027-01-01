defmodule PortfolixirWeb.Transactions.HistoryFilters do
  @moduledoc """
  The transaction history's filters: the account, kind and changed-since
  chips, the "More filters" disclosure, each drawn once as the desktop row
  and once in the phone's sheet, and the bookings a filter keeps.

  Two chip families (#707 D2, Part 4) plus the conditions the "More filters"
  disclosure holds. Chips within a family compose as OR -- two accounts means
  "either of these" -- and the families compose as AND with each other and
  with the disclosure.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Input.BoundedDate
  alias PortfolixirWeb.AccountNames
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.ChangedSince
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.TransactionKindLabel

  # The overview filters (#414) run in memory over the already-loaded history:
  # the local ledger is bounded, so a client-side narrow is instant and keeps
  # the query path simple. The summary always reflects the current filter.
  def default_filters,
    do: %{
      "types" => [],
      "account_ids" => [],
      "security_id" => "",
      "from" => "",
      "to" => "",
      "query" => ""
    }

  def filter_transactions(transactions, filters) do
    transactions
    |> Enum.filter(&type_match?(&1, filters["types"]))
    |> Enum.filter(&account_match?(&1, filters["account_ids"]))
    |> Enum.filter(&security_match?(&1, filters["security_id"]))
    |> Enum.filter(&from_match?(&1, filters["from"]))
    |> Enum.filter(&to_match?(&1, filters["to"]))
    |> Enum.filter(&query_match?(&1, filters["query"]))
  end

  # The in-memory mirror of the contexts' `updated_at > cut` delta cut
  # (`updated_since:` in Ledger/Catalog): strictly after, by record change.
  # Mirrored rather than re-queried because the running balance folds over
  # the FULL history (see assign_running_balances) — narrowing the load
  # would restate opening balances as zero. Parity with the query is pinned
  # in changed_since_view_test.exs.
  def filter_changed_since(transactions, nil), do: transactions

  def filter_changed_since(transactions, %{cut: cut}),
    do: Enum.filter(transactions, &(NaiveDateTime.compare(&1.updated_at, cut) == :gt))

  defp type_match?(_tx, []), do: true
  defp type_match?(tx, types), do: tx.type in types

  # An account chip selects the rows that MOVE that account's money -- both legs
  # of a cash transfer, and nothing that has no cash leg at all (a delivery, a
  # split). Those rows are not this account's ledger, so they leave with it.
  defp account_match?(_tx, []), do: true

  defp account_match?(tx, ids) do
    to_string(tx.cash_account_id) in ids or
      to_string(Map.get(tx, :counter_cash_account_id)) in ids
  end

  def more_filters_count(filters) do
    ["security_id", "from", "to", "query"]
    |> Enum.count(&(Map.get(filters, &1) not in ["", nil]))
  end

  defp security_match?(_tx, blank) when blank in ["", nil], do: true
  defp security_match?(tx, id), do: to_string(tx.security_id) == id

  defp from_match?(_tx, blank) when blank in ["", nil], do: true

  defp from_match?(tx, str) do
    case BoundedDate.parse(str) do
      {:ok, date} -> Date.compare(tx.date, date) != :lt
      _ -> true
    end
  end

  defp to_match?(_tx, blank) when blank in ["", nil], do: true

  defp to_match?(tx, str) do
    case BoundedDate.parse(str) do
      {:ok, date} -> Date.compare(tx.date, date) != :gt
      _ -> true
    end
  end

  defp query_match?(_tx, blank) when blank in ["", nil], do: true

  defp query_match?(tx, query) do
    needle = query |> String.trim() |> String.downcase()

    haystack =
      [tx.security && tx.security.name, tx.type, tx.notes, tx.currency_code]
      |> Enum.reject(&is_nil/1)
      |> Enum.join(" ")
      |> String.downcase()

    needle == "" or String.contains?(haystack, needle)
  end

  # #816: the three chip families, rendered twice — once as the desktop row
  # and once stacked inside the phone sheet. `prefix` keeps the two copies'
  # ids apart; both drive the same `toggle_filter` event, so the filter
  # vocabulary is learned once and works in both places.
  attr(:prefix, :string, required: true)
  attr(:layout, :atom, required: true)
  attr(:filters, :map, required: true)
  attr(:cash_accounts, :list, required: true)
  attr(:portfolio_tags, :map, required: true)
  attr(:transactions, :list, required: true)
  attr(:since, :any, default: nil)

  def chip_families(assigns) do
    ~H"""
    <%!-- Issue 1435 (Sprint 29 L2; board
         ux-design-2026-11-12-sprint29/06-control-bar ④): the desktop row is
         a bar of labelled controls folded into its label column, one line
         per family, every account chip from one edge. --%>
    <ControlBar.bar
      :if={@layout == :row}
      id="transaction-chips"
      class="filter-bar"
      fold={:always}
      role="group"
      aria-label={gettext("Filter the history")}
    >
      <:group label={gettext("Account")} label_id="tx-family-account">
        <span class="filter-chips" role="group" aria-labelledby="tx-family-account">
          <.account_chips
            prefix={@prefix}
            filters={@filters}
            cash_accounts={@cash_accounts}
            portfolio_tags={@portfolio_tags}
            transactions={@transactions}
          />
        </span>
      </:group>
      <:group label={gettext("Type")} label_id="tx-family-type">
        <span class="filter-chips" role="group" aria-labelledby="tx-family-type">
          <.type_chips prefix={@prefix} filters={@filters} transactions={@transactions} />
        </span>
      </:group>
      <:group label={gettext("Changed since")} label_id="tx-family-since">
        <%!-- The desktop row keeps the id it has always had. --%>
        <ChangedSince.chips id="changed-since-chips" since={@since} label_id="tx-family-since" />
      </:group>
    </ControlBar.bar>
    <div
      :if={@layout == :sheet}
      class="filter-sheet__families"
      role="group"
      aria-label={gettext("Filter the history")}
    >
      <span class="filter-sheet__family">
        <span class="filter-chips__family"><%= gettext("Account") %></span>
        <.account_chips
          prefix={@prefix}
          filters={@filters}
          cash_accounts={@cash_accounts}
          portfolio_tags={@portfolio_tags}
          transactions={@transactions}
        />
      </span>
      <span class="filter-sheet__family">
        <span class="filter-chips__family"><%= gettext("Type") %></span>
        <.type_chips prefix={@prefix} filters={@filters} transactions={@transactions} />
      </span>
      <%!-- Only the sheet copy is prefixed, so #816 adds a surface without
            renaming one. --%>
      <ChangedSince.chips id={"#{@prefix}-changed-since-chips"} since={@since} />
    </div>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:filters, :map, required: true)
  attr(:cash_accounts, :list, required: true)
  attr(:portfolio_tags, :map, required: true)
  attr(:transactions, :list, required: true)

  # Chips are toggles, so they carry aria-pressed rather than aria-current,
  # and the pressed state shows on the border as well as the tint so it
  # survives forced colours (UX-DR7).
  defp account_chips(assigns) do
    ~H"""
    <%= for account <- filter_account_options(@cash_accounts, @transactions) do %>
      <button
        type="button"
        id={"#{@prefix}-chip-account-#{account.id}"}
        class={["filter-chip", to_string(account.id) in @filters["account_ids"] && "is-active"]}
        aria-pressed={to_string(to_string(account.id) in @filters["account_ids"])}
        phx-click="toggle_filter"
        phx-value-family="account"
        phx-value-option={account.id}
      >
        <%= account.name %>
        <AccountNames.portfolio_tag tags={@portfolio_tags} kind={:cash} id={account.id} />
      </button>
    <% end %>
    """
  end

  attr(:prefix, :string, required: true)
  attr(:filters, :map, required: true)
  attr(:transactions, :list, required: true)

  defp type_chips(assigns) do
    ~H"""
    <%= for type <- filter_type_options(@transactions) do %>
      <button
        type="button"
        id={"#{@prefix}-chip-type-#{type}"}
        class={["filter-chip", type in @filters["types"] && "is-active"]}
        aria-pressed={to_string(type in @filters["types"])}
        phx-click="toggle_filter"
        phx-value-family="type"
        phx-value-option={type}
      >
        <%= TransactionKindLabel.label(type) %>
      </button>
    <% end %>
    """
  end

  # The demoted conditions, rendered twice like the chips. The DESKTOP copy
  # keeps the ids it has always had — "the desktop chip row untouched above
  # 560 px" (#816) — and only the sheet copy is prefixed.
  attr(:id, :string, required: true)
  attr(:form_id, :string, required: true)
  attr(:filters, :map, required: true)
  attr(:transactions, :list, required: true)
  attr(:more_filters_count, :integer, required: true)

  def more_filters(assigns) do
    ~H"""
    <details id={@id} class="more-filters">
      <summary>
        <AppShell.icon name={:filter} />
        <%= gettext("More filters") %>
        <%!-- A demoted control that hides active state is a worse defect
              than the builder it replaces, so the count comes out to the
              summary. --%>
        <span :if={@more_filters_count > 0} class="badge" data-role="more-filters-count">
          <%= @more_filters_count %>
        </span>
      </summary>
      <form id={@form_id} phx-change="filter_changed" class="transaction-filters">
        <label>
          <span><%= gettext("Security") %></span>
          <select name="filters[security_id]">
            <option value=""><%= gettext("All securities") %></option>
            <%= for {id, name} <- filter_security_options(@transactions) do %>
              <option value={id} selected={@filters["security_id"] == id}><%= name %></option>
            <% end %>
          </select>
        </label>
        <label>
          <span><%= gettext("From") %></span>
          <input type="text" placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" name="filters[from]" value={@filters["from"]} />
        </label>
        <label>
          <span><%= gettext("To") %></span>
          <input type="text" placeholder="YYYY-MM-DD" pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}" maxlength="10" name="filters[to]" value={@filters["to"]} />
        </label>
        <label class="transaction-filters-search">
          <span><%= gettext("Search") %></span>
          <input
            type="text"
            name="filters[query]"
            value={@filters["query"]}
            phx-debounce="200"
            placeholder={gettext("Security, type, notes…")}
          />
        </label>
      </form>
    </details>
    """
  end

  # The count the Filter control carries: the active chips of the three
  # families and the URL-driven `since` and `dq` filters, so a demoted
  # control never hides state (#800's reason, #816's surface; `dq` since the
  # stacked PR's closing act).
  def active_chip_count(assigns) do
    filters = assigns.filters

    length(Map.get(filters, "account_ids", [])) +
      length(Map.get(filters, "types", [])) +
      if(assigns[:since], do: 1, else: 0) +
      if(assigns[:dq_filter], do: 1, else: 0)
  end

  # The distinct types / securities actually present in the history drive the
  # filter dropdowns, so the controls never offer a value that matches nothing.
  defp filter_type_options(transactions) do
    transactions |> Enum.map(& &1.type) |> Enum.uniq() |> Enum.sort()
  end

  defp filter_account_options(cash_accounts, transactions) do
    used =
      transactions
      |> Enum.flat_map(&[&1.cash_account_id, Map.get(&1, :counter_cash_account_id)])
      |> Enum.reject(&is_nil/1)
      |> MapSet.new()

    Enum.filter(cash_accounts, &MapSet.member?(used, &1.id))
  end

  defp filter_security_options(transactions) do
    transactions
    |> Enum.filter(& &1.security)
    |> Enum.map(&{to_string(&1.security_id), &1.security.name})
    |> Enum.uniq()
    |> Enum.sort_by(&elem(&1, 1))
  end
end
