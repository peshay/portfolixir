defmodule PortfolixirWeb.Dashboard.Widgets.CashAccounts do
  @moduledoc """
  The section widget „Verrechnungskonten“ `cash_accounts` (I57; Sprint 32
  W1; ADR-0062's amendment of 2026-11-25, point 3; planning board
  `ux-design-2026-11-25-sprint32/02` ①): the cash accounts
  and their balances.

  Its figures are the view valuation's (ADR-0024), `Portfolixir.Portfolios.Valuation.for_view/2`,
  the read `GET /api/v1/valuation` and `GET /api/v1/views/:view_id/valuation`
  answer: `cash_balances`, each account's balance in its own currency,
  and at S `total_cash`, the cash of every valued account, reserves and
  credit lines included (the cash quote counts only the deployable share,
  `counting_cash`). Both are read in the first portfolio's base currency.
  Setting a balance stays on „Konten & Depots“, linked (ADR-0022's
  amendment of 2026-11-21, point 3).

    * **Zeile** — the table of accounts and balances, without cents, the
      currency in the head where every account has the same; an account outside
      the cash quote muted with its role;
    * **S** — the scope's cash, how many accounts it sums (the valued
      ones, an account without a rate path left out of both) and the cash
      quote;
    * one form in every width class (ADR-0062's amendment of 2026-12-13,
      point 1; Sprint 41 N4): under a tile of 440 px each account is a
      row, its name and its balance on one line.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.AccountNames
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the scope `view_id` (`nil`: Everything), in the
  page's background task: the view valuation in the first portfolio's
  base currency and the twin cash accounts' portfolio tags (#1333). A view
  that vanished meanwhile reads Everything, as the value card does.
  """
  @spec read(integer() | nil) :: %{valuation: map(), tags: map()}
  def read(view_id) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    view_id = view_id && Buckets.get_view(view_id) && view_id

    valuation =
      case Valuation.for_view(view_id, base_currency: base_currency) do
        {:error, :view_not_found} -> Valuation.for_view(nil, base_currency: base_currency)
        valuation -> valuation
      end

    %{valuation: valuation, tags: AccountNames.load_portfolio_tags()}
  end

  # -- the table ----------------------------------------------------------------

  attr(:valuation, :map, required: true, doc: "the view valuation")
  attr(:tags, :map, required: true, doc: "`AccountNames.load_portfolio_tags/0`")

  @doc """
  The table of the accounts: each
  account and its balance in its own currency, an account the cash quote
  leaves out muted and named by its role, an account without a rate path
  marked; then the pointer to where a balance is set (issue 670).
  """
  def table(assigns) do
    assigns = assign(assigns, :currency, one_currency(assigns.valuation.cash_balances))

    ~H"""
    <div class="data-table-wrapper">
      <%!-- `data-rows`: in a dashboard section under 440 px each account
           is a row (Sprint 41 N4), its name and balance on one line. --%>
      <table class="cash-table" data-rows>
        <thead>
          <tr>
            <th><%= gettext("Account") %></th>
            <th class="num"><%= if @currency, do: Format.head(gettext("Balance"), @currency), else: gettext("Balance") %></th>
          </tr>
        </thead>
        <tbody>
          <%= for cash <- @valuation.cash_balances do %>
            <tr
              class={if cash.deployable, do: nil, else: "is-muted"}
              data-role="cash-account"
              data-cash-account-id={cash.cash_account_id}
            >
              <td>
                <%= cash.name %>
                <AccountNames.portfolio_tag tags={@tags} kind={:cash} id={cash.cash_account_id} />
                <%= if not cash.deployable do %>
                  <span class="hint"><%= liquidity_role_hint(cash.liquidity_role) %></span>
                <% end %>
                <%!-- Beside the name: every balance ends at one edge. --%>
                <span
                  :if={not cash.valued}
                  class="cash-unvalued"
                  data-role="cash-unvalued"
                >
                  ⚠ <%= gettext("no exchange rate") %>
                </span>
              </td>
              <td class="num" data-lead>
                <Figures.whole_amount value={cash.balance} /><%= if is_nil(@currency), do: " " <> cash.currency %>
              </td>
            </tr>
          <% end %>
        </tbody>
      </table>
    </div>

    <%!-- Issue 670 (UX-DR3/UX-DR11): setting a balance moved into the
         account row on Accounts & depots, where the account is
         already chosen. This surface keeps the read-only table. --%>
    <p data-role="cash-edit-pointer">
      <a href="/portfolios"><%= gettext("Set balances on Accounts & depots") %></a>
    </p>
    """
  end

  # One title in both sizes (Sprint 46 P4). Beside an open menu an S is narrower
  # than the German title, which is one word, so at S it is the spelling that may
  # part at its joint: the import summary's, the catalogue's only soft hyphen.
  defp title("S"), do: pgettext("import summary", "Cash accounts")
  defp title(_row), do: Widgets.title("cash_accounts")

  # The currency of every account, which the head then names; nil where they
  # have several, and each balance has its own.
  defp one_currency(balances) do
    case balances |> Enum.map(& &1.currency) |> Enum.uniq() do
      [currency] -> currency
      _several -> nil
    end
  end

  @doc "The role an account outside the cash quote is named by."
  @spec liquidity_role_hint(String.t() | nil) :: String.t()
  def liquidity_role_hint("credit_line"), do: gettext("credit line")
  def liquidity_role_hint("reserve"), do: gettext("reserve")
  def liquidity_role_hint(_role), do: gettext("not in cash quote")

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Verrechnungskonten“ at its size, one form in every width class."
  def widget(assigns) do
    assigns = assign(assigns, :valuation, valuation(assigns.card))

    ~H"""
    <Widget.frame
      id={"dashboard-cash-accounts" <> @item.uid}
      item={@item}
      title={title(@item.size)}
      scope_label={@scope_label}
    >
      <:info>
        <%= gettext("Each cash account of the view with its balance in its own currency: the view valuation, GET /api/v1/valuation and GET /api/v1/views/:id/valuation, its cash_balances. A reserve or a credit line is muted: the cash quote leaves it out.") %>
      </:info>
      <:info :if={@item.size == "S"}>
        <%= gettext("The figure is the cash of all valued cash accounts of the view in the base currency, reserves and credit lines included: the valuation's total_cash; an account without an exchange rate is left out. The cash quote counts only the deployable share, the valuation's counting_cash.") %>
      </:info>
      <:shared>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="cash-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="cash-failed">
          <%= gettext("Couldn't load the cash accounts.") %>
        </p>
        <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1; the
             content table's S), at every width: the view's cash, and under it
             a row each for how many accounts it sums and for the cash quote.
             Both sizes have one title since Sprint 46 P4. --%>
        <Widget.short :if={@item.size == "S" && @valuation} role="cash-total">
          <:figure>
            <Widget.figure size={:secondary} fit={Format.whole_money(@valuation.total_cash)}>
              <Figures.whole_amount value={@valuation.total_cash} />
              <:unit><%= @valuation.base_currency %></:unit>
            </Widget.figure>
          </:figure>
          <:companion>
            <Figures.key_figures label={Widgets.title("cash_accounts")}>
              <:figure label={gettext("Accounts")} role="cash-count"><%= summed_count(@valuation.cash_balances) %></:figure>
              <:figure :if={@valuation.cash_quote} label={gettext("Cash quote")} role="cash-quote"><%= Format.percentage(@valuation.cash_quote) %></:figure>
            </Figures.key_figures>
          </:companion>
        </Widget.short>
      </:shared>
      <.table :if={@valuation && @item.size != "S"} valuation={@valuation} tags={@card.tags} />
    </Widget.frame>
    """
  end

  # The accounts total_cash sums: the valued ones (`Valuation`'s cash
  # summary leaves an account without a rate path out of the total).
  defp summed_count(balances), do: Enum.count(balances, & &1.valued)

  defp valuation(%{valuation: %{} = valuation}), do: valuation
  defp valuation(_card), do: nil
end
