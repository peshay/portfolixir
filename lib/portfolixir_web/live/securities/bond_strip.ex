defmodule PortfolixirWeb.Securities.BondStrip do
  @moduledoc """
  The bond block on a bond's Overview and its two-scales note (#330,
  ADR-0052; Sprint 18 pick H3 = A, board
  `ux-design-2026-10-02/03-bond-master-data`, `DESIGN.md` → "Amendment
  2026-10-03 — Securities detail: bond master data and key metrics").

  Both read `Portfolixir.Portfolios.Bonds.reading/2`, the reading the API's
  detail read serves, so the screen and the agent read the same figures.
  The block is a reading surface (C7-A, #804): it renders no input, and its
  one control, the remedy of the empty state, opens the security dialog
  behind "Edit". Dates stay ISO, as everywhere else in the detail pane.
  """

  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  attr(:security, :map, required: true)
  attr(:bond, :map, default: nil)

  @doc """
  The block under the Overview's six figures: what was entered in the first
  row, what follows from it in the second, one basis line underneath. With
  no master data at all, one sentence and its remedy instead (A2).
  """
  def strip(%{bond: nil} = assigns), do: ~H""

  def strip(assigns) do
    assigns = assign(assigns, :entered?, entered?(assigns.security))

    ~H"""
    <section class="bond-strip" aria-labelledby="bond-strip-head" data-role="bond-strip">
      <div class="bond-strip__head">
        <h3 id="bond-strip-head"><%= gettext("Bond") %></h3>
      </div>
      <%= if @entered? do %>
        <dl class="overview-metrics" data-role="bond-metrics">
          <.maturity_cell security={@security} />
          <.coupon_cell security={@security} />
          <.nominal_cell security={@security} bond={@bond} />
          <.term_cell security={@security} bond={@bond} />
          <.current_yield_cell security={@security} bond={@bond} />
          <.yield_to_maturity_cell bond={@bond} />
        </dl>
        <%!-- #1435 (4), L5 (board ux-design-2026-11-12-sprint29/06 ⑩): the
             basis on the line, each formula a line of its ⓘ (I1). A `div`:
             a <details> is not phrasing content. --%>
        <div class="detail-tab-hint" data-role="bond-basis">
          <%= gettext(
            "Coupon and price in percent of face, remaining term from today, without accrued interest, fees and taxes."
          ) %>
          <AppShell.section_info>
            <:line>
              <%= gettext(
                "One unit held is a hundredth of the nominal, so the price is also the price per unit."
              ) %>
            </:line>
            <:line><%= gettext("Current yield = coupon ÷ price.") %></:line>
            <:line><%= gettext("Remaining term in calendar days, a year of 365 days.") %></:line>
            <:line>
              <%= gettext(
                "Yield to maturity linearly approximated: (coupon + (100 − price) ÷ remaining term in years) ÷ price, without compounding."
              ) %>
            </:line>
            <:line><%= gettext("Reported, not evaluated.") %></:line>
          </AppShell.section_info>
        </div>
      <% else %>
        <p class="detail-tab-empty" data-role="bond-empty">
          <%= gettext(
            "Coupon, maturity and denomination are not entered; without them there is no remaining term and no yield."
          ) %>
          <button
            type="button"
            class="link-button"
            phx-click="row_action"
            phx-value-action="edit"
            phx-value-id={@security.id}
          >
            <%= gettext("Enter bond data…") %>
          </button>
        </p>
        <p :if={held?(@bond)} class="detail-tab-hint" data-role="bond-nominal-hint">
          <%= PrivacyMode.html(gettext(
            "Nominal held: %{amount} %{currency}, %{quantity} units × 100 %{currency} (one unit is a hundredth of the nominal).",
            amount: Format.decimal(@bond.nominal_held.amount, 2),
            currency: @bond.nominal_held.currency_code,
            quantity: Format.exact(@bond.quantity)
          )) %>
        </p>
      <% end %>
    </section>
    """
  end

  attr(:security, :map, required: true)

  defp maturity_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="bond-maturity">
      <dt><%= gettext("Maturity") %></dt>
      <dd>
        <%= if @security.maturity_date do %>
          <%= Format.date(@security.maturity_date) %>
          <small :if={@security.issue_date} class="overview-metric__sub">
            <%= gettext("Issued") %>
            <time datetime={Date.to_iso8601(@security.issue_date)}>
              <%= Format.date(@security.issue_date) %>
            </time>
          </small>
        <% else %>
          <span data-role="metric-not-entered"><%= gettext("not entered") %></span>
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:security, :map, required: true)

  defp coupon_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="bond-coupon">
      <dt><%= gettext("Coupon") %></dt>
      <dd>
        <%= if @security.coupon_rate do %>
          <%= Format.in_percent(Format.plain_exact(@security.coupon_rate)) %>
          <small class="overview-metric__unit"><%= gettext("p. a.") %></small>
          <small :if={payment(@security)} class="overview-metric__sub">
            <%= payment(@security) %>
          </small>
        <% else %>
          <span data-role="metric-not-entered"><%= gettext("not entered") %></span>
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:security, :map, required: true)
  attr(:bond, :map, required: true)

  # The nominal is derived, and the cell says from what: the convention as a
  # sum here, as a sentence in the basis line (the issue: stated wherever the
  # face amount is derived).
  defp nominal_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="bond-nominal">
      <dt><%= gettext("Nominal held") %></dt>
      <dd>
        <%= if held?(@bond) do %>
          <%= Format.decimal(@bond.nominal_held.amount, 2) %>
          <small class="overview-metric__unit"><%= @bond.nominal_held.currency_code %></small>
          <small class="overview-metric__sub">
            <span class="nowrap">
              <%= PrivacyMode.html(gettext("%{quantity} units × 100 %{currency}",
                quantity: Format.exact(@bond.quantity),
                currency: @bond.nominal_held.currency_code
              )) %>
            </span>
            <%= if @security.face_value do %>
              · <%= gettext("Denomination") %>
              <span class="nowrap">
                <%= Format.exact(@security.face_value) %> <%= @bond.nominal_held.currency_code %>
              </span>
            <% end %>
          </small>
        <% else %>
          —
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:security, :map, required: true)
  attr(:bond, :map, required: true)

  defp term_cell(assigns) do
    ~H"""
    <div class="overview-metric" data-role="bond-remaining-term">
      <dt><%= gettext("Remaining term") %></dt>
      <dd>
        <%= cond do %>
          <% @bond.remaining_term.matured -> %>
            <%= gettext("matured") %>
            <small class="overview-metric__sub">
              <%= gettext("since") %>
              <time datetime={Date.to_iso8601(@security.maturity_date)}>
                <%= Format.date(@security.maturity_date) %>
              </time>
            </small>
          <% @bond.remaining_term.insufficient_data -> %>
            <span data-role="metric-not-entered"><%= gettext("not entered") %></span>
          <% true -> %>
            <%= gettext("%{years} y %{months} m",
              years: @bond.remaining_term.whole_years,
              months: @bond.remaining_term.whole_months
            ) %>
            <small class="overview-metric__sub">
              <%= gettext("%{years} years from", years: Format.plain_decimal(@bond.remaining_term.years, 2)) %>
              <time datetime={Date.to_iso8601(@bond.as_of)}><%= Format.date(@bond.as_of) %></time>
            </small>
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:security, :map, required: true)
  attr(:bond, :map, required: true)

  defp current_yield_cell(assigns) do
    yield = assigns.bond.current_yield

    assigns = assign(assigns, :yield, yield)

    ~H"""
    <div class="overview-metric" data-role="bond-current-yield">
      <dt><%= gettext("Current yield") %></dt>
      <dd>
        <%= if @yield.value do %>
          <%= Format.in_percent(percent(@yield.value)) %>
          <small class="overview-metric__sub">
            <span class="nowrap"><.ratio coupon_rate={@security.coupon_rate} price={@yield.price.value} /></span><.price_source price={@yield.price} />
          </small>
        <% else %>
          <.unavailable metric={@yield} />
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:bond, :map, required: true)

  defp yield_to_maturity_cell(assigns) do
    assigns = assign(assigns, :yield, assigns.bond.yield_to_maturity)

    ~H"""
    <div class="overview-metric" data-role="bond-yield-to-maturity">
      <dt><%= gettext("Yield to maturity") %></dt>
      <dd>
        <%= if @yield.value do %>
          ≈ <%= Format.in_percent(percent(@yield.value)) %>
          <small class="overview-metric__sub"><%= gettext("linear approximation") %></small>
        <% else %>
          <.unavailable metric={@yield} />
        <% end %>
      </dd>
    </div>
    """
  end

  attr(:metric, :map, required: true)

  # A figure that cannot be computed says so in the tone of "not entered",
  # with the reason under it: matured, a missing input, no price, or a trade
  # price on the unit scale.
  defp unavailable(assigns) do
    ~H"""
    <span data-role="metric-na"><%= gettext("not computable") %></span>
    <small class="overview-metric__sub"><%= PrivacyMode.html(unavailable_reason(@metric)) %></small>
    """
  end

  defp unavailable_reason(%{matured: true}), do: gettext("matured")

  # The trade-price fallback on the unit scale (closing act on U7, finding
  # 3): the price per unit of a booking of the nominal, not percent of face.
  defp unavailable_reason(%{price_on_unit_scale: true, price: price}),
    do:
      gettext("trade price %{price} per unit, not percent of face",
        price: Format.exact(price.value)
      )

  defp unavailable_reason(%{missing: missing}) do
    cond do
      "coupon_rate" in missing -> gettext("no coupon entered")
      "maturity_date" in missing -> gettext("no maturity entered")
      true -> gettext("no price")
    end
  end

  attr(:security, :map, required: true)
  attr(:bond, :map, default: nil)

  @doc """
  The two-scales problem note (W1): at the top of the Overview panel, above
  the figures it concerns. It names both scales and the booking (a buy or a
  priced inbound delivery), says what
  follows, and links to the security's Transactions tab, where the quantity
  is checked against the statement. It converts nothing.

  The forward direction (quotes near 100, bookings near 1) links to the
  Transactions tab. The reverse direction (#1068; #1112, board
  `ux-design-2026-10-09/02-securities`, N7 A: quotes near 1, bookings near
  100) has its own sentence and links to the Quotes tab, where the stored
  quotes are checked, because both its consequence and its remedy point
  the other way (`data-role="two-scales-reverse-note"`).

  Each is a problem that leads the Overview and clamps (I1, board
  `ux-design-2026-11-03-sprint23-i1` ⑤); its link sits in the note's
  actions, below the cut.
  """
  def two_scales_note(%{bond: %{two_scales: %{direction: :forward} = finding}} = assigns) do
    assigns = assign(assigns, :finding, finding)

    ~H"""
    <AppShell.data_note severity={:problem} id="two-scales-note" clamp data-role="two-scales-note">
      <strong><%= gettext("Priced on two scales:") %></strong>
      <%= PrivacyMode.html(gettext("quotes around 100 (latest %{close} on %{date}),",
        close: Format.exact(@finding.latest_quote.close),
        date: Format.date(@finding.latest_quote.date)
      )) %>
      <%= PrivacyMode.html(ngettext(
        "booked price per unit around 1 (1 booking: %{price} on %{date}).",
        "booked price per unit around 1 (%{count} bookings, the last %{price} on %{date}).",
        @finding.unit_scale_bookings,
        price: Format.exact(@finding.last_unit_scale_booking.price),
        date: Format.date(@finding.last_unit_scale_booking.date)
      )) %>
      <%= gettext(
        "That means the nominal was booked as the quantity, and value, gain and weight are a hundred times too high; the return (TTWROR) does not show it. Check the quantity against the nominal on the statement:"
      ) %>
      <:actions>
        <.link patch={"/securities/#{@security.id}?tab=transactions"}>
          <%= gettext("Transactions") %>
        </.link>
      </:actions>
    </AppShell.data_note>
    """
  end

  def two_scales_note(%{bond: %{two_scales: %{direction: :reverse} = finding}} = assigns) do
    assigns = assign(assigns, :finding, finding)

    ~H"""
    <AppShell.data_note severity={:problem} id="two-scales-reverse-note" clamp data-role="two-scales-reverse-note">
      <strong><%= gettext("Priced on two scales:") %></strong>
      <%= PrivacyMode.html(gettext("quotes around 1 (latest %{close} on %{date}),",
        close: Format.exact(@finding.latest_quote.close),
        date: Format.date(@finding.latest_quote.date)
      )) %>
      <%= PrivacyMode.html(ngettext(
        "booked price per unit around 100 (1 booking: %{price} on %{date}).",
        "booked price per unit around 100 (%{count} bookings, the last %{price} on %{date}).",
        @finding.unit_scale_bookings,
        price: Format.exact(@finding.last_unit_scale_booking.price),
        date: Format.date(@finding.last_unit_scale_booking.date)
      )) %>
      <%= gettext(
        "That means value, gain and weight count a hundred times too low. Check the stored quotes — a quote around 1 is not a percent of face:"
      ) %>
      <:actions>
        <.link patch={"/securities/#{@security.id}?tab=quotes"}>
          <%= gettext("Quotes") %>
        </.link>
      </:actions>
    </AppShell.data_note>
    """
  end

  def two_scales_note(assigns), do: ~H""

  # A1 against A2: the block shows its grid once any master data is entered;
  # a cell whose input is missing then says "not entered" (the board's note
  # on partial data).
  defp entered?(security) do
    Enum.any?([security.coupon_rate, security.maturity_date, security.face_value], &(&1 != nil))
  end

  defp held?(%{quantity: %Decimal{} = quantity}), do: Decimal.compare(quantity, 0) == :gt
  defp held?(_bond), do: false

  defp payment(%{coupon_rate: %Decimal{} = rate} = security) do
    cond do
      Decimal.equal?(rate, 0) -> gettext("no interest payment")
      security.coupon_frequency == "annual" -> gettext("annual")
      security.coupon_frequency == "semi_annual" -> gettext("semi-annual")
      true -> nil
    end
  end

  defp payment(_security), do: nil

  defp percent(ratio), do: ratio |> Decimal.mult(100) |> Format.plain_decimal(2)

  attr(:coupon_rate, :any, required: true)
  attr(:price, :any, required: true)

  # "2,5 ÷ 97,25": the coupon over the price the valuation uses, both as
  # stored (the closing act on U7: a 4,125 % coupon read 4,13, beside a yield
  # computed from 4,125). Only the computed figures are rounded. The coupon
  # is a rate and stays in the privacy mode, marked as one for its leak
  # test (`data-figure="ratio"`); the price is hidden, drawn as the bar.
  # Written on one line, so the text reads "2,5 ÷ 97,25".
  defp ratio(%{coupon_rate: %Decimal{}, price: %Decimal{}} = assigns),
    do:
      ~H|<span data-figure="ratio"><%= Format.plain_exact(@coupon_rate) %></span> ÷ <%= Format.exact(@price) %>|

  defp ratio(assigns), do: ~H""

  attr(:price, :map, required: true)

  # Which price the yield used: the quote's date, or the trade it fell back
  # to (board A4). Written on one line, so no space falls before the comma.
  defp price_source(%{price: %{source: :trade}} = assigns),
    do: ~H|<%= gettext(", last own trade price") %>|

  defp price_source(%{price: %{date: %Date{}}} = assigns),
    do:
      ~H| (<time datetime={Date.to_iso8601(@price.date)}><%= Format.date(@price.date) %></time>)|

  defp price_source(assigns), do: ~H""
end
