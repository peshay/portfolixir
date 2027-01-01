defmodule PortfolixirWeb.PortfolioAccounts.ExchangeRates do
  @moduledoc """
  The section „Exchange rates“ of Accounts & depots (#1620; ADR-0062's
  second amendment of 2027-01-01, point 4), `/portfolios#exchange-rates`:
  what is stored per currency the instance uses, and the two fetches that
  store more. A note of a widget that leaves something out for want of a
  rate leads here, since a widget is one read and holds no write.

  What is stored is `Portfolixir.Fx.Coverage.list/0`, which `GET
  /api/v1/exchange_rates` answers as `coverage`; the fetches are
  `Portfolixir.Fx.RateSync.sync/1` and `backfill/1`, which `POST
  /api/v1/exchange_rates/sync` runs for its two scopes.

  A fetch runs in the background, one at a time: both buttons are off while
  it does, and the provider is asked nothing by an event pushed past them,
  as it counts requests.
  """
  use Phoenix.LiveComponent
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Fx.Coverage
  alias Portfolixir.Fx.RateSync
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.CappedAsync
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveEventGuard

  require CappedAsync

  @impl true
  def mount(socket),
    do: {:ok, socket |> LiveEventGuard.attach() |> assign(running: nil, result: nil)}

  # The page passes its accounts: one made or merged changes the currencies.
  @impl true
  def update(assigns, socket),
    do: {:ok, socket |> assign(assigns) |> assign(:rows, Coverage.list())}

  @impl true
  def render(assigns) do
    ~H"""
    <section id={@id} class="workspace-section">
      <div class="section-head">
        <div class="section-title">
          <h2><%= gettext("Exchange rates") %></h2>
          <AppShell.section_info>
            <:line><%= gettext("Every amount in another currency is converted at a stored rate against the euro. What has no rate for its day is left out of the figures and named there.") %></:line>
            <:line><%= gettext("Today's rates arrive twice a day by themselves. They fill no past day.") %></:line>
            <:line><%= gettext("The historical rates are every day the ECB has published since 1999, fetched once. Imported buys and sells that lack their settlement get it from them. A day or a currency the ECB did not publish stays without a rate.") %></:line>
          </AppShell.section_info>
        </div>
        <div class="section-head-controls">
          <.fetch_button event="sync_rates" scope={:latest} running={@running} myself={@myself}>
            <%= gettext("Fetch today's rates") %>
          </.fetch_button>
          <.fetch_button event="backfill_rates" scope={:history} running={@running} myself={@myself}>
            <%= gettext("Fetch historical rates") %>
          </.fetch_button>
        </div>
      </div>

      <%!-- One status line that stands before the press, so a screen reader
           hears the run begin and end; a failure is an alert of its own. --%>
      <p class="hint" role="status" data-role="rates-status"><%= status(@running) %></p>
      <p
        :if={@result}
        class={if failed?(@result), do: "form-error", else: "hint"}
        role={if failed?(@result), do: "alert", else: "status"}
        data-role="rates-result"
      ><%= said(@result) %></p>

      <p :if={@rows == []} class="hint" data-role="rates-none">
        <%= gettext("Every account and booking is in euros: no rate is needed.") %>
      </p>
      <div :if={@rows != []} class="data-table-wrapper">
        <table class="data-table rates-table">
          <thead>
            <tr>
              <th scope="col"><%= gettext("Currency") %></th>
              <th scope="col"><%= gettext("Newest day") %></th>
              <th scope="col" class="num"><%= gettext("1 EUR =") %></th>
              <th scope="col"><%= gettext("Stored from") %></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={row <- @rows} data-currency={row.currency}>
              <th scope="row"><%= row.currency %></th>
              <%= if row.newest_date do %>
                <td><%= Format.date(row.newest_date) %></td>
                <%!-- A rate is no amount, so it stays in the privacy mode. --%>
                <td class="num" data-figure="ratio"><%= Format.plain_exact(row.newest_rate) %></td>
                <td>
                  <%= Format.date(row.first_date) %>
                  <.gap :if={row.gap} row={row} />
                </td>
              <% else %>
                <td colspan="3">
                  <%= gettext("no rate stored") %>
                  <.gap :if={row.gap} row={row} />
                </td>
              <% end %>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
    """
  end

  attr(:event, :string, required: true)
  attr(:scope, :atom, required: true)
  attr(:running, :atom, required: true)
  attr(:myself, :any, required: true)
  slot(:inner_block, required: true)

  defp fetch_button(assigns) do
    ~H"""
    <button
      type="button"
      class="button-secondary"
      phx-click={@event}
      phx-target={@myself}
      disabled={@running != nil}
      phx-disable-with={gettext("Fetching…")}
    >
      <%= if @running == @scope do %>
        <span class="spinner" aria-hidden="true"></span> <%= gettext("Fetching…") %>
      <% else %>
        <%= render_slot(@inner_block) %>
      <% end %>
    </button>
    """
  end

  attr(:row, :map, required: true)

  # Bookings no stored rate reaches: what the historical rates are for.
  defp gap(assigns) do
    ~H"""
    <span class="hint" data-role="rates-gap"><%= gettext("first booking %{date}",
      date: Format.date(@row.first_booking_date)
    ) %></span>
    """
  end

  defp status(nil), do: nil
  defp status(:latest), do: gettext("Fetching today's exchange rates…")
  defp status(:history), do: gettext("Fetching every day since 1999. This can take a minute.")

  defp failed?({:error, _reason}), do: true
  defp failed?(_stored), do: false

  defp said({:stored, count, at}) do
    ngettext("%{count} rate stored", "%{count} rates stored", count) <>
      " · " <> Calendar.strftime(at, "%H:%M")
  end

  # The instance starts a backfill by itself after an import (#1120), so a
  # second one is refused while the first does what was asked.
  defp said({:error, :backfill_in_progress}) do
    gettext(
      "The historical rates are already being fetched. They are here the next time the page opens."
    )
  end

  defp said({:error, :history_unsupported}),
    do: gettext("The configured provider publishes no historical rates.")

  defp said({:error, _reason}),
    do: gettext("The provider of the exchange rates did not answer. Nothing was stored.")

  @impl true
  def handle_event(_event, _params, %{assigns: %{running: scope}} = socket) when scope != nil,
    do: {:noreply, socket}

  def handle_event("sync_rates", _params, socket) do
    {:noreply,
     socket
     |> assign(running: :latest, result: nil)
     |> CappedAsync.start_async(:fetch, fn -> RateSync.sync() end)}
  end

  def handle_event("backfill_rates", _params, socket) do
    {:noreply,
     socket
     |> assign(running: :history, result: nil)
     |> CappedAsync.start_async(:fetch, fn -> RateSync.backfill() end)}
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  @impl true
  def handle_async(:fetch, {:ok, {:ok, %{upserted: count}}}, socket) do
    {:noreply,
     assign(socket,
       running: nil,
       result: {:stored, count, NaiveDateTime.local_now()},
       rows: Coverage.list()
     )}
  end

  def handle_async(:fetch, {:ok, {:error, reason}}, socket),
    do: {:noreply, assign(socket, running: nil, result: {:error, reason})}

  def handle_async(:fetch, {:exit, reason}, socket),
    do: {:noreply, assign(socket, running: nil, result: {:error, reason})}
end
