defmodule PortfolixirWeb.Transactions.HistoryFilters do
  @moduledoc """
  The transaction history's filters: the account, kind and changed-since
  chips, the "More filters" disclosure, each drawn once as the desktop row
  and once in the phone's sheet, and the ledger's query a filter asks for.

  Two chip families (#707 D2, Part 4) plus the conditions the "More filters"
  disclosure holds. Chips within a family compose as OR -- two accounts means
  "either of these" -- and the families compose as AND with each other and
  with the disclosure.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Ledger.Transaction
  alias PortfolixirWeb.AccountNames
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.ChangedSince
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.TransactionKindLabel

  def default_filters,
    do: %{
      "types" => [],
      "account_ids" => [],
      "security_id" => "",
      "from" => "",
      "to" => "",
      "query" => ""
    }

  @doc """
  The page's filter as `Portfolixir.Ledger.History` reads it (#1517): the
  chips and the disclosure's fields, the changed-since cut and a ledger
  check's rows, in one query. A day that is none filters nothing. A kind, an
  account or a security that is none keeps nothing, as a chip whose bookings
  are gone does.
  """
  def selection(filters, since, dq_filter) do
    %{
      types: chosen(filters["types"], &if(&1 in Transaction.kinds(), do: &1)),
      cash_account_ids: chosen(filters["account_ids"], &LiveParam.id/1),
      security_ids: filters["security_id"] |> blank_or_one() |> chosen(&LiveParam.id/1),
      from: day(filters["from"]),
      to: day(filters["to"]),
      updated_since: since && since.cut,
      ids: dq_filter && dq_filter.ids,
      text: filters["query"]
    }
  end

  defp chosen([], _read), do: nil
  defp chosen(values, read), do: for(value <- values, known = read.(value), do: known)

  defp blank_or_one(""), do: []
  defp blank_or_one(value), do: [value]

  defp day(value) do
    case BoundedDate.parse(value) do
      {:ok, date} -> date
      {:error, _reason} -> nil
    end
  end

  def more_filters_count(filters) do
    ["security_id", "from", "to", "query"]
    |> Enum.count(&(Map.get(filters, &1) not in ["", nil]))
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
  attr(:choices, :map, required: true, doc: "what `Portfolixir.Ledger.History.choices/0` gives")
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
            choices={@choices}
          />
        </span>
      </:group>
      <:group label={gettext("Type")} label_id="tx-family-type">
        <span class="filter-chips" role="group" aria-labelledby="tx-family-type">
          <.type_chips prefix={@prefix} filters={@filters} choices={@choices} />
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
          choices={@choices}
        />
      </span>
      <span class="filter-sheet__family">
        <span class="filter-chips__family"><%= gettext("Type") %></span>
        <.type_chips prefix={@prefix} filters={@filters} choices={@choices} />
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
  attr(:choices, :map, required: true)

  # Chips are toggles, so they carry aria-pressed rather than aria-current,
  # and the pressed state shows on the border as well as the tint so it
  # survives forced colours (UX-DR7).
  defp account_chips(assigns) do
    ~H"""
    <%= for account <- booked_accounts(@cash_accounts, @choices) do %>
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
  attr(:choices, :map, required: true)

  defp type_chips(assigns) do
    ~H"""
    <%= for type <- @choices.types do %>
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
  attr(:choices, :map, required: true)
  attr(:more_filters_count, :integer, required: true)

  def more_filters(assigns) do
    ~H"""
    <%!-- Each answer patches the page, and a patch removes `open`: the
         shell's hook keeps the fold, and with it the focus in its field. --%>
    <details id={@id} class="more-filters" phx-hook="DisclosureState">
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
            <%= for {id, name} <- security_options(@choices) do %>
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

  # The chips and the select offer what the whole ledger holds, whatever part
  # of it is loaded, so no control offers a value that matches nothing.
  defp booked_accounts(cash_accounts, %{cash_account_ids: booked}),
    do: Enum.filter(cash_accounts, &MapSet.member?(booked, &1.id))

  defp security_options(%{securities: securities}) do
    securities
    |> Enum.map(&{to_string(&1.id), &1.name})
    |> Enum.sort_by(&elem(&1, 1))
  end
end
