defmodule PortfolixirWeb.PortfolioAccounts.MergePreview do
  @moduledoc """
  Step 2 of the account merge (ADR-0050 §7, §8, §10; board 02-merge-preview,
  pick G2-B; the three lines board 13 adds): the preview of exactly one pair,
  rendered from `Portfolixir.Lifecycle.preview_cash_merge/2` or
  `preview_depot_merge/2` and nothing else, so what the operator reads is
  what the plan digest covers.

  A cash merge states the balances as a sum (source + target = after, and the
  balance if the equal bookings are removed), the counts, every restated
  balance anchor as "set + other account = after", the equal bookings with a
  choice nothing preselects — each option stating the balance it leads to,
  and "remove as duplicates" what it changes outside the two accounts — the
  former-name note and the deletion warning. A depot merge states each
  affected position's quantity, moving-average cost and realized result
  before and after, and the rounding a split leaves once two positions
  combine. Both list each transfer between the two that had cost something,
  since its fees and taxes leave the cost report with it (ADR-0050 §5,
  amended 2027-01-01). The figures that depend on the choice follow it; with
  no choice made they read "keep both".

  A refusal names its reason in the operator's language and its remedy,
  with "Check again" and no confirm (board 02, "Abgelehnt · Depot"); a plan
  that changed while the preview was open is the fresh preview under an
  attention note saying what changed (board 02, "Veraltet").
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Portfolios
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.TransactionKindLabel

  attr(:kind, :string, required: true)
  attr(:source, :map, required: true)
  attr(:target, :map, required: true)
  attr(:preview, :map, default: nil)
  attr(:refused, :list, default: nil)
  attr(:collapse, :any, default: nil)
  attr(:stale, :list, default: nil)
  attr(:problem, :string, default: nil)
  attr(:bucket_names, :map, required: true)
  attr(:applying, :boolean, default: false)
  attr(:myself, :any, required: true)

  def step(assigns) do
    ~H"""
    <div class="modal-body">
      <%!-- One live region each (UX-DR17: politeness per region, never per
           note): the fresh preview after a changed plan is status, a
           refusal of the confirm just pressed is an alert. --%>
      <div role="status" class="merge-region"><AppShell.data_note
          :if={@stale}
          severity={:attention}
          data-role="merge-stale"
        >
          <%= gettext(
            "The accounts changed while the preview was open. Nothing was merged; the preview now shows the new state."
          ) %>
          <span :if={@stale != []} class="merge-stale__changes">
            <%= PrivacyMode.html(gettext("Changed since opening: %{changes}", changes: Enum.join(@stale, "; "))) %>
          </span>
        </AppShell.data_note></div>
      <div role="alert" class="merge-region"><AppShell.data_note
          :if={@problem}
          severity={:problem}
          data-role="merge-problem"
        ><%= @problem %></AppShell.data_note></div>
      <div class="merge-route" data-role="merge-route">
        <b><%= @source.name %></b>
        <span class="merge-route__arrow" aria-hidden="true">→</span>
        <span class="visually-hidden"><%= gettext("into") %></span>
        <b><%= @target && @target.name %></b>
        <span :if={@kind == "cash" and @target} class="merge-route__meta">
          <%= @target.currency_code %> · <%= role_label(@target.liquidity_role) %>
        </span>
        <span :if={@kind == "depot" and @preview} class="merge-route__meta">
          <%= buckets_phrase(@preview.target.bucket_ids, @bucket_names) %>
        </span>
      </div>
      <%= cond do %>
        <% @refused -> %>
          <.refusal kind={@kind} guards={@refused} source={@source} target={@target} bucket_names={@bucket_names} myself={@myself} />
        <% @preview && @kind == "cash" -> %>
          <.cash_preview preview={@preview} collapse={@collapse} myself={@myself} />
        <% @preview -> %>
          <.depot_preview preview={@preview} collapse={@collapse} myself={@myself} />
        <% true -> %>
      <% end %>
    </div>
    <div class="modal-footer modal-footer--band">
      <button type="button" class="button-ghost" data-role="merge-back" phx-click="back" phx-target={@myself}>
        <%= gettext("Back") %>
      </button>
      <span class="modal-footer__spacer"></span>
      <%= if @preview && is_nil(@refused) do %>
        <p :if={@preview.choice_required and is_nil(@collapse)} class="merge-footer__why" data-role="merge-why">
          <%= ngettext(
            "Choice for the equal booking missing",
            "Choice for %{count} equal bookings missing",
            length(@preview.key_equal_pairs)
          ) %>
        </p>
        <button
          type="button"
          class="button-danger"
          data-role="merge-confirm"
          phx-click="confirm"
          phx-target={@myself}
          disabled={(@preview.choice_required and is_nil(@collapse)) or @applying}
        >
          <%= gettext("Merge into %{name}", name: @target.name) %>
        </button>
      <% else %>
        <button type="button" class="button-ghost" data-role="merge-close" phx-click="close" phx-target={@myself}>
          <%= gettext("Close") %>
        </button>
      <% end %>
    </div>
    """
  end

  # -- cash -----------------------------------------------------------------------

  attr(:preview, :map, required: true)
  attr(:collapse, :any, default: nil)
  attr(:myself, :any, required: true)

  defp cash_preview(assigns) do
    preview = assigns.preview
    keep = Map.fetch!(preview.outcomes, false)
    collapsed = Map.fetch!(preview.outcomes, true)
    outcome = Map.fetch!(preview.outcomes, assigns.collapse == true)

    assigns =
      assign(assigns,
        currency: preview.target.currency_code,
        keep: keep,
        collapsed: collapsed,
        outcome: outcome,
        pairs: preview.key_equal_pairs,
        security_names: security_names(preview),
        restated: Enum.filter(outcome.restated_anchors, &restated?/1),
        folded: Enum.count(outcome.deleted, &(&1.reason == :folded_anchor)),
        names: %{source: preview.source.name, target: preview.target.name}
      )

    ~H"""
    <div class="merge-identity" data-role="merge-identity">
      <div class="merge-identity__term">
        <i><%= @names.source %></i>
        <b class="num"><%= Format.money(@preview.source.balance) %><small><%= @currency %></small></b>
      </div>
      <span class="merge-identity__op" aria-hidden="true">+</span>
      <div class="merge-identity__term">
        <i><span class="merge-identity__sign" aria-hidden="true">+ </span><%= @names.target %></i>
        <b class="num"><%= Format.money(@preview.target.balance) %><small><%= @currency %></small></b>
      </div>
      <span class="merge-identity__op" aria-hidden="true">=</span>
      <%!-- DESIGN G2-B: the figures that depend on the choice follow it, and
           read "keep both" until one is made; the line under the sum names
           the other answer's figure. --%>
      <div class="merge-identity__term merge-identity__result">
        <i><span class="merge-identity__sign" aria-hidden="true">= </span><%= gettext("%{name} after", name: @names.target) %></i>
        <b class="num"><%= Format.money(@outcome.balance) %><small><%= @currency %></small></b>
      </div>
      <p :if={@pairs != [] and @collapse != true} class="merge-identity__alt">
        <%= PrivacyMode.html(ngettext(
          "%{amount} %{currency} if the equal booking is removed (%{difference})",
          "%{amount} %{currency} if the %{count} equal bookings are removed (%{difference})",
          length(@pairs),
          amount: Format.money(@collapsed.balance),
          currency: @currency,
          difference: Format.signed_decimal(Decimal.sub(@collapsed.balance, @keep.balance), 2)
        )) %>
      </p>
      <p :if={@pairs != [] and @collapse == true} class="merge-identity__alt">
        <%= PrivacyMode.html(ngettext(
          "%{amount} %{currency} if the equal booking is kept (%{difference})",
          "%{amount} %{currency} if the %{count} equal bookings are kept (%{difference})",
          length(@pairs),
          amount: Format.money(@keep.balance),
          currency: @currency,
          difference: Format.signed_decimal(Decimal.sub(@keep.balance, @collapsed.balance), 2)
        )) %>
      </p>
    </div>
    <p class="merge-basis">
      <%= gettext(
        "Balances as of %{date}, computed from the bookings. The sum holds on every day either account has a booking and is checked before anything is saved.",
        date: Format.date(Portfolixir.Clock.today())
      ) %>
    </p>
    <dl class="merge-counts" data-role="merge-counts">
      <dt><%= length(@outcome.moved_transaction_ids) %></dt>
      <dd>
        <%= ngettext("booking moves to %{name}", "bookings move to %{name}", length(@outcome.moved_transaction_ids), name: @names.target) %>
      </dd>
      <%= if @preview.internal_transfers != [] do %>
        <dt><%= length(@preview.internal_transfers) %></dt>
        <dd>
          <%= ngettext(
            "transfer between the two accounts is dropped",
            "transfers between the two accounts are dropped",
            length(@preview.internal_transfers)
          ) %>
          <small><%= if dropped_at_a_cost?(@preview),
            do: gettext("— they cancel out in the balance; fees and taxes: table"),
            else: gettext("— they cancel out in the balance; no fees or taxes") %></small>
        </dd>
      <% end %>
      <%= if @restated != [] or @folded > 0 do %>
        <dt><%= length(@restated) %></dt>
        <dd>
          <%= ngettext("set balance is adjusted", "set balances are adjusted", length(@restated)) %><%= if @folded > 0,
            do: ngettext(", %{count} is dropped", ", %{count} are dropped", @folded) %>
          <small><%= gettext("— table") %></small>
        </dd>
      <% end %>
      <%= if @pairs != [] do %>
        <dt><%= length(@pairs) %></dt>
        <dd>
          <%= ngettext("booking is equal in both accounts", "bookings are equal in both accounts", length(@pairs)) %>
          <small><%= gettext("— choice below") %></small>
        </dd>
      <% end %>
      <%= if @preview.linked_depots != [] do %>
        <dt><%= length(@preview.linked_depots) %></dt>
        <dd>
          <%= ngettext("linked depot moves to %{name}", "linked depots move to %{name}", length(@preview.linked_depots), name: @names.target) %>
          <small>— <%= Enum.map_join(@preview.linked_depots, ", ", & &1.name) %></small>
        </dd>
      <% end %>
    </dl>
    <.dropped_transfers preview={@preview} security_names={@security_names} />
    <%= if @restated != [] do %>
      <h3 class="merge-block-head">
        <%= gettext("Set balances") %>
        <small><%= gettext("adjusted so the merged history holds") %></small>
      </h3>
      <div class="data-table-wrapper merge-wide">
        <table class="data-table merge-anchors">
          <thead>
            <tr>
              <th><%= gettext("Date") %></th>
              <th><%= gettext("Account") %></th>
              <th class="num"><%= gettext("Set") %></th>
              <th class="num"><%= gettext("+ other account") %></th>
              <th class="num"><%= gettext("After") %></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={anchor <- @restated} data-role="restated-anchor" data-id={anchor.id}>
              <td><%= Format.date(anchor.date) %></td>
              <td>
                <%= Map.fetch!(@names, anchor.side) %>
                <small :if={anchor.folds != []}>
                  <%= gettext("the one of %{name} on this day is dropped", name: @names.source) %>
                </small>
              </td>
              <td class="num"><%= Format.money(anchor.stated) %></td>
              <td class="num"><%= Format.money(anchor.other_balance) %></td>
              <td class="num merge-anchors__after"><%= Format.money(anchor.after) %></td>
            </tr>
          </tbody>
        </table>
      </div>
      <%!-- Under 720 px the table becomes two-line rows with the sum
           "set + other account = after" (board 02 at 390 px). --%>
      <ul class="merge-lines merge-narrow">
        <li :for={anchor <- @restated}>
          <span class="merge-lines__head">
            <%= Format.date(anchor.date) %> · <%= Map.fetch!(@names, anchor.side) %>
          </span>
          <span class="merge-lines__figure num">
            <%= Format.money(anchor.stated) %> + <%= Format.money(anchor.other_balance) %> =
            <b><%= Format.money(anchor.after) %></b>
            <small :if={anchor.folds != []}>
              <%= gettext("the one of %{name} on this day is dropped", name: @names.source) %>
            </small>
          </span>
        </li>
      </ul>
      <p class="merge-basis">
        <%= gettext(
          "“+ other account”: the other account's balance at the end of that day, from its bookings before the merge. On a day with two set balances, the target's carries the sum."
        ) %>
      </p>
    <% end %>
    <.pair_choice
      :if={@pairs != []}
      kind="cash"
      pairs={@pairs}
      collapse={@collapse}
      names={@names}
      currency={@currency}
      keep={@keep}
      collapsed={@collapsed}
      extra={collapse_effects(@collapsed, @names.source)}
      myself={@myself}
    />
    <%!-- The external flows removing the duplicates drops or moves, a
         view's boundary included (R-016), as the depot and the security
         preview show theirs. --%>
    <.flow_changes
      changes={@collapsed.flow_changes}
      bookings={flow_bookings(@pairs, &Map.get(@security_names, &1.security_id))}
    />
    <.merge_notes kind="cash" preview={@preview} names={@names} />
    """
  end

  # A restated anchor is listed where the merge changes it: its amount, or
  # the anchors of its day it absorbs.
  defp restated?(anchor),
    do: anchor.folds != [] or not Decimal.equal?(anchor.stated, anchor.after)

  # -- depot ----------------------------------------------------------------------

  attr(:preview, :map, required: true)
  attr(:collapse, :any, default: nil)
  attr(:myself, :any, required: true)

  defp depot_preview(assigns) do
    preview = assigns.preview
    outcome = Map.fetch!(preview.outcomes, assigns.collapse == true)
    names = %{source: preview.source.name, target: preview.target.name}

    assigns =
      assign(assigns,
        outcome: outcome,
        names: names,
        pairs: preview.key_equal_pairs,
        security_names: security_names(preview),
        keep: Map.fetch!(preview.outcomes, false),
        collapsed: Map.fetch!(preview.outcomes, true)
      )

    ~H"""
    <dl class="merge-counts" data-role="merge-counts">
      <dt><%= length(@outcome.moved_transaction_ids) %></dt>
      <dd>
        <%= ngettext("booking moves to %{name}", "bookings move to %{name}", length(@outcome.moved_transaction_ids), name: @names.target) %>
      </dd>
      <%= if @preview.internal_transfers != [] do %>
        <dt><%= length(@preview.internal_transfers) %></dt>
        <dd>
          <%= ngettext(
            "security transfer between the two depots is dropped",
            "security transfers between the two depots are dropped",
            length(@preview.internal_transfers)
          ) %>
          <small><%= if dropped_at_a_cost?(@preview),
            do: gettext("— fees and taxes: table"),
            else: gettext("— no fees or taxes") %></small>
        </dd>
      <% end %>
      <dt><%= length(@pairs) %></dt>
      <dd><%= ngettext("equal booking", "equal bookings", length(@pairs)) %></dd>
    </dl>
    <.dropped_transfers preview={@preview} security_names={@security_names} />
    <%= if @outcome.positions != [] do %>
      <h3 class="merge-block-head"><%= gettext("Affected positions") %></h3>
      <div class="data-table-wrapper merge-wide">
        <table class="data-table merge-positions">
          <thead>
            <tr>
              <th><%= gettext("Security") %></th>
              <th class="num"><%= gettext("Quantity") %></th>
              <th class="num"><%= gettext("Avg. cost") %></th>
              <%!-- K11 (board 04): the depot's moving-average result, named
                   apart from the FIFO realized gains the app reads. --%>
              <th class="num"><%= gettext("Realized (moving avg.)") %></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={position <- @outcome.positions} data-role="merge-position" data-id={position.security_id}>
              <td><%= position.security_name %></td>
              <td class="num">
                <small><%= quantity(position.source) %> + <%= quantity(position.target) %> →</small>
                <b><%= quantity(position.after) %></b>
              </td>
              <td class="num">
                <small><%= money(position.source, :avg_cost) %> · <%= money(position.target, :avg_cost) %> →</small>
                <b><%= money(position.after, :avg_cost) %></b>
              </td>
              <td class="num">
                <small><%= money(position.source, :realized_result) %> · <%= money(position.target, :realized_result) %> →</small>
                <b><%= money(position.after, :realized_result) %></b>
              </td>
            </tr>
            <%!-- Another depot whose position the merge restates (ADR-0050
                 §7; the API's other_depots): before → after. --%>
            <tr
              :for={line <- @outcome.other_depots}
              data-role="merge-other-depot"
              data-id={"#{line.securities_account_id}-#{line.security_id}"}
            >
              <td><%= other_depot_label(line) %></td>
              <td class="num">
                <small><%= quantity(line.before) %> →</small>
                <b><%= quantity(line.after) %></b>
              </td>
              <td class="num">
                <small><%= money(line.before, :avg_cost) %> →</small>
                <b><%= money(line.after, :avg_cost) %></b>
              </td>
              <td class="num">
                <small><%= money(line.before, :realized_result) %> →</small>
                <b><%= money(line.after, :realized_result) %></b>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <%!-- Under 720 px each position is a two-line row, as the cash tables
           are: nothing in the sheet scrolls sideways (board 02 at 390 px;
           the closing act, UAT-11 / DC-10). --%>
      <ul class="merge-lines merge-narrow">
        <li :for={position <- @outcome.positions} data-role="merge-position-line" data-id={position.security_id}>
          <span class="merge-lines__head"><%= position.security_name %></span>
          <span class="merge-lines__figure num">
            <%= quantity(position.source) %> + <%= quantity(position.target) %> →
            <b><%= quantity(position.after) %></b>
            <small>
              <%= gettext("Avg. cost") %>: <%= money(position.source, :avg_cost) %> · <%= money(position.target, :avg_cost) %> → <%= money(position.after, :avg_cost) %>
            </small>
            <small>
              <%= gettext("Realized (moving avg.)") %>: <%= money(position.source, :realized_result) %> · <%= money(position.target, :realized_result) %> → <%= money(position.after, :realized_result) %>
            </small>
          </span>
        </li>
        <li
          :for={line <- @outcome.other_depots}
          data-role="merge-other-depot-line"
          data-id={"#{line.securities_account_id}-#{line.security_id}"}
        >
          <span class="merge-lines__head"><%= other_depot_label(line) %></span>
          <span class="merge-lines__figure num">
            <%= quantity(line.before) %> →
            <b><%= quantity(line.after) %></b>
            <small>
              <%= gettext("Avg. cost") %>: <%= money(line.before, :avg_cost) %> → <%= money(line.after, :avg_cost) %>
            </small>
            <small>
              <%= gettext("Realized (moving avg.)") %>: <%= money(line.before, :realized_result) %> → <%= money(line.after, :realized_result) %>
            </small>
          </span>
        </li>
      </ul>
      <p class="merge-basis">
        <%= gettext(
          "In each cell before above (%{source} + %{target}, or %{source} · %{target}), after below. Avg. cost and “Realized (moving avg.)”: the depot's result by moving average over both depots' buys, in the security's currency, fees and taxes not included. Quantity per security = the sum of both depots, checked on every day; the market value of both depots together stays the same. Realized gains by FIFO (the section “Trades”, a security's Trades tab) do not change unless equal bookings are removed as duplicates, which takes them out of the queue: the FIFO queue belongs to the security, not the depot.",
          source: @names.source,
          target: @names.target
        ) %>
      </p>
      <p :if={realized_missing?(@outcome)} class="merge-basis">
        <%= gettext(
          "A dash under “Realized (moving avg.)”: the depot has no booking of the security, or a price or cost is not derivable, as for a sale of more shares than the depot then held."
        ) %>
      </p>
      <p :if={@outcome.other_depots != []} class="merge-basis">
        <%= gettext(
          "A row “in” another depot is a position the merge restates there: a transfer between %{source} and that depot then carries the cost of the merged position. Before above, after below.",
          source: @names.source
        ) %>
      </p>
      <ul :if={@outcome.rounding_differences != []} class="merge-rounding merge-basis" data-role="merge-rounding">
        <li :for={line <- @outcome.rounding_differences}>
          <%= PrivacyMode.html(gettext(
            "Rounding at a split: %{security} on %{date} (%{ratio}) — combined %{combined}, rounded apart %{separate} (%{difference}). Expected, not a refusal.",
            security: line.security_name,
            date: Format.date(line.date),
            ratio: "#{line.ratio.numerator}:#{line.ratio.denominator}",
            combined: Format.exact(line.combined),
            separate: Format.exact(line.separate_sum),
            difference: signed_exact(line.difference)
          )) %>
        </li>
      </ul>
    <% end %>
    <.pair_choice
      :if={@pairs != []}
      kind="depot"
      pairs={@pairs}
      collapse={@collapse}
      names={@names}
      security_names={@security_names}
      keep={@keep}
      collapsed={@collapsed}
      extra={depot_collapse_effects(@collapsed)}
      myself={@myself}
    />
    <.flow_changes
      changes={@collapsed.flow_changes}
      bookings={flow_bookings(@pairs, &Map.get(@security_names, &1.security_id))}
    />
    <.merge_notes kind="depot" preview={@preview} names={@names} />
    """
  end

  defp other_depot_label(line),
    do:
      gettext("%{security} in %{depot}",
        security: line.security_name,
        depot: line.securities_account_name
      )

  defp quantity(nil), do: "0"
  defp quantity(figures), do: Format.exact(figures.quantity)

  # Whether a figure the step lists states no realized result.
  defp realized_missing?(outcome) do
    listed =
      Enum.flat_map(outcome.positions, &[&1.source, &1.target, &1.after]) ++
        Enum.flat_map(outcome.other_depots, &[&1.before, &1.after])

    Enum.any?(listed, &match?(%{realized_result: nil}, &1))
  end

  defp money(nil, _field), do: "—"
  defp money(figures, field), do: Format.money(Map.get(figures, field))

  defp signed_exact(%Decimal{} = value) do
    formatted = Format.exact(value)
    if Decimal.compare(value, 0) == :gt, do: "+#{formatted}", else: formatted
  end

  defp security_names(preview) do
    ids =
      (preview.key_equal_pairs ++ preview.internal_transfers)
      |> Enum.map(&Map.get(&1, :security_id))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    Map.new(ids, fn id ->
      {id, (Catalog.get_security(id) || %{name: "##{id}"}).name}
    end)
  end

  # -- the dropped transfers that had cost something (§5) ---------------------------

  attr(:preview, :map, required: true)
  attr(:security_names, :map, required: true)

  # The table lists the transfers with a fee or a tax; how many are dropped
  # in all, and that none had cost anything, is the count above it.
  defp dropped_transfers(assigns) do
    assigns =
      assign(assigns,
        transfers: Enum.filter(assigns.preview.internal_transfers, &cost?/1),
        depot?: assigns.preview.kind == :securities_account
      )

    ~H"""
    <%= if @transfers != [] do %>
      <h3 class="merge-block-head">
        <%= gettext("Dropped transfers") %>
        <small><%= gettext("with fees or taxes") %></small>
      </h3>
      <div class="data-table-wrapper merge-wide">
        <table class="data-table merge-transfers">
          <thead>
            <tr>
              <th><%= gettext("Date") %></th>
              <th :if={@depot?}><%= gettext("Security") %></th>
              <th class="num"><%= if @depot?, do: gettext("Quantity"), else: gettext("Amount") %></th>
              <th class="num"><%= gettext("Fees") %></th>
              <th class="num"><%= gettext("Taxes") %></th>
            </tr>
          </thead>
          <tbody>
            <tr :for={transfer <- @transfers} data-role="dropped-transfer" data-id={transfer.id}>
              <td><%= Format.date(transfer.date) %></td>
              <td :if={@depot?}><%= Map.get(@security_names, transfer.security_id) %></td>
              <td class="num"><%= transferred(transfer) %></td>
              <td class="num"><%= PrivacyMode.html(cost_amount(transfer, :fees)) %></td>
              <td class="num"><%= PrivacyMode.html(cost_amount(transfer, :taxes)) %></td>
            </tr>
          </tbody>
        </table>
      </div>
      <ul class="merge-lines merge-narrow">
        <li :for={transfer <- @transfers} data-role="dropped-transfer-line" data-id={transfer.id}>
          <span class="merge-lines__head">
            <%= Format.date(transfer.date) %><%= if @depot?,
              do: " · " <> (Map.get(@security_names, transfer.security_id) || "") %>
          </span>
          <span class="merge-lines__figure num">
            <%= transferred_line(transfer) %>
            <small><%= PrivacyMode.html(costs_phrase([transfer])) %></small>
          </span>
        </li>
      </ul>
      <p class="merge-basis" data-role="dropped-transfers-sum">
        <%= PrivacyMode.html(gettext(
          "Together: %{costs}. They leave the section “Costs” with the transfers; nothing is booked in their place.",
          costs: costs_phrase(@preview.internal_transfer_costs)
        )) %>
      </p>
    <% end %>
    """
  end

  defp dropped_at_a_cost?(preview), do: Enum.any?(preview.internal_transfers, &cost?/1)

  @doc "Whether a fee or a tax of `cost` is other than zero."
  @spec cost?(%{fees: Decimal.t(), taxes: Decimal.t()}) :: boolean()
  def cost?(cost), do: not (Decimal.equal?(cost.fees, 0) and Decimal.equal?(cost.taxes, 0))

  @doc """
  The fees and taxes dropped transfers had cost, in words, per currency:
  "fees 4.00 EUR, taxes 1.00 EUR · fees 2.00 USD, taxes 0.00 USD". Every
  digit booked is said: a fee of 0.004 never reads 0.00.
  """
  @spec costs_phrase([%{fees: Decimal.t(), taxes: Decimal.t(), currency_code: String.t()}]) ::
          String.t()
  def costs_phrase(costs) do
    Enum.map_join(costs, " · ", fn cost ->
      gettext("fees %{fees}, taxes %{taxes}",
        fees: cost_amount(cost, :fees),
        taxes: cost_amount(cost, :taxes)
      )
    end)
  end

  defp cost_amount(cost, field),
    do: "#{Format.native_amount(Map.fetch!(cost, field))} #{cost.currency_code}"

  defp transferred(%{quantity: quantity}), do: Format.exact(quantity)

  defp transferred(%{gross_amount: amount, currency_code: currency}),
    do: PrivacyMode.html("#{Format.money(amount)} #{currency}")

  defp transferred_line(%{quantity: quantity}),
    do: PrivacyMode.html(gettext("%{quantity} shares", quantity: Format.exact(quantity)))

  defp transferred_line(transfer), do: transferred(transfer)

  # -- the equal bookings' choice (§8) ----------------------------------------------

  attr(:kind, :string, required: true)
  attr(:pairs, :list, required: true)
  attr(:collapse, :any, required: true)
  attr(:names, :map, required: true)
  attr(:currency, :string, default: nil)
  attr(:security_names, :map, default: %{})
  attr(:keep, :map, required: true)
  attr(:collapsed, :map, required: true)
  attr(:extra, :list, default: [])
  attr(:myself, :any, required: true)

  defp pair_choice(assigns) do
    ~H"""
    <form id="merge-choice-form" data-role="merge-choice-form" phx-change="choose" phx-target={@myself}>
      <fieldset class="merge-choice" data-role="merge-pairs">
        <legend>
          <%= ngettext(
            "%{count} equal booking in both accounts",
            "%{count} equal bookings in both accounts",
            length(@pairs)
          ) %>
        </legend>
        <div class="data-table-wrapper merge-wide">
          <table class="data-table">
            <thead>
              <tr>
                <th><%= gettext("Date") %></th>
                <th><%= gettext("Kind") %></th>
                <th :if={@kind == "depot"}><%= gettext("Security") %></th>
                <th class="num"><%= gettext("Amount") %></th>
                <th><%= gettext("Stands in") %></th>
              </tr>
            </thead>
            <tbody>
              <tr :for={pair <- @pairs}>
                <td><%= Format.date(pair.date) %></td>
                <td><%= TransactionKindLabel.label(pair.type) %></td>
                <td :if={@kind == "depot"}><%= Map.get(@security_names, pair.security_id) %></td>
                <td class="num"><%= PrivacyMode.html(pair_amount(pair, @currency)) %></td>
                <td><%= gettext("%{source} and %{target}", source: @names.source, target: @names.target) %></td>
              </tr>
            </tbody>
          </table>
        </div>
        <ul class="merge-lines merge-narrow">
          <li :for={pair <- @pairs}>
            <span class="merge-lines__head">
              <%= Format.date(pair.date) %> · <%= TransactionKindLabel.label(pair.type) %>
              <%= if @kind == "depot", do: " · " <> (Map.get(@security_names, pair.security_id) || "") %>
            </span>
            <span class="merge-lines__figure num">
              <%= PrivacyMode.html(pair_amount(pair, @currency)) %>
              <small><%= gettext("in %{source} and %{target}", source: @names.source, target: @names.target) %></small>
            </span>
          </li>
        </ul>
        <label class={["merge-option", @collapse == true && "is-on"]} data-role="collapse-true">
          <input type="radio" name="merge[collapse]" value="true" checked={@collapse == true} />
          <span>
            <%= gettext("remove as duplicates") %>
            <small>
              <%= ngettext(
                "The booking from %{source} is deleted.",
                "The %{count} bookings from %{source} are deleted.",
                length(@pairs),
                source: @names.source
              ) %>
              <%= if @kind == "cash" do %>
                <%= gettext("Balance after") %> <b><%= Format.money(@collapsed.balance) %> <%= @currency %></b>.
              <% end %>
            </small>
            <small :if={@extra != []} class="merge-option__extra">
              <%= PrivacyMode.html(gettext("Also changes: %{changes}", changes: Enum.join(@extra, " · "))) %>
            </small>
          </span>
        </label>
        <label class={["merge-option", @collapse == false && "is-on"]} data-role="collapse-false">
          <input type="radio" name="merge[collapse]" value="false" checked={@collapse == false} />
          <span>
            <%= gettext("keep both") %>
            <small>
              <%= gettext("Every booking stands in %{target} afterwards.", target: @names.target) %>
              <%= if @kind == "cash" do %>
                <%= gettext("Balance after") %> <b><%= Format.money(@keep.balance) %> <%= @currency %></b>.
              <% end %>
            </small>
          </span>
        </label>
        <p class="merge-basis"><%= gettext("Equal means: same day, same kind, same amounts.") %></p>
      </fieldset>
    </form>
    """
  end

  defp pair_amount(%{gross_amount: %Decimal{} = amount}, currency) when is_binary(currency),
    do: "#{Format.money(amount)} #{currency}"

  defp pair_amount(%{gross_amount: %Decimal{} = amount}, _currency), do: Format.money(amount)

  defp pair_amount(%{quantity: %Decimal{} = quantity}, _currency),
    do: gettext("%{quantity} shares", quantity: Format.exact(quantity))

  defp pair_amount(_pair, _currency), do: "—"

  # What removing the duplicates changes outside the two accounts (§16
  # invariant 9, board 13): a third account's balance, a position's
  # quantity, a flow one of the source's set balances absorbs.
  defp collapse_effects(outcome, source_name) do
    accounts =
      Enum.map(outcome.other_accounts, fn account ->
        "#{account.name} #{Format.money(account.balance_before)} → #{Format.money(account.balance_after)}"
      end)

    positions =
      Enum.map(outcome.positions, fn position ->
        security = Catalog.get_security(position.security_id)
        depot = Portfolios.get_securities_account(position.securities_account_id)

        gettext("%{security} in %{depot} %{change} shares",
          security: security && security.name,
          depot: depot && depot.name,
          change: signed_exact(position.quantity_change)
        )
      end)

    # The source's own set balances, and a third account's for a collapsed
    # transfer with it.
    names = Map.new(outcome.other_accounts, &{&1.id, &1.name})

    accounts ++
      positions ++ absorbed_lines(outcome.flow_changes, &Map.get(names, &1, source_name))
  end

  defp depot_collapse_effects(outcome) do
    names = Map.new(outcome.cash_accounts, &{&1.id, &1.name})

    accounts =
      Enum.map(outcome.cash_accounts, fn account ->
        "#{account.name} #{Format.money(account.balance_before)} → #{Format.money(account.balance_after)}"
      end)

    # A third depot a collapsed transfer names (board 13's position line):
    # the other depots whose quantity the collapse moves; a cost the merge
    # restates either way is in the positions table.
    depots =
      outcome.other_depots
      |> Enum.reject(&Decimal.equal?(&1.quantity_before, &1.quantity_after))
      |> Enum.map(fn position ->
        gettext("%{security} in %{depot} %{change} shares",
          security: position.security_name,
          depot: position.securities_account_name,
          change: signed_exact(Decimal.sub(position.quantity_after, position.quantity_before))
        )
      end)

    accounts ++ depots ++ absorbed_lines(outcome.flow_changes, &Map.get(names, &1, "##{&1}"))
  end

  @doc """
  One phrase per flow a collapse moves into a set balance (§16 invariant 9):
  "a set balance of <account> on <date> absorbs <amount>", the account named
  by `name_of`.
  """
  @spec absorbed_lines([map()], (term() -> String.t())) :: [String.t()]
  def absorbed_lines(flow_changes, name_of) do
    for %{kind: :absorbed} = change <- flow_changes do
      gettext("a set balance of %{name} on %{date} absorbs %{amount}",
        name: name_of.(change.cash_account_id),
        date: Format.date(change.date),
        amount: Format.money(change.change)
      )
    end
  end

  # -- the external flows a collapse removes or moves (#957) ------------------------

  @doc """
  The external flows removing the equal bookings as duplicates drops or
  moves (ADR-0050 §16 invariant 9, issue 957; board
  `ux-design-2026-11-02-sprint23/01` ①b), read from the "remove as
  duplicates" outcome's `flow_changes` — the list the API serves, never
  computed again. The cash, the depot and the security preview show it the
  same way.

  With entries, a section "External flows — with “remove as duplicates”":
  one row per entry (Date · Effect · Booking · where · Shares · Flow, the
  flow cell naming what its amount is valued at), the two-line rows under
  720 px, the method sentences behind the section's ⓘ and the short basis
  under the table. Without, the single basis line saying no flow moves.

  `bookings` names each collapsed booking by its id ("Buy · Meridian …",
  `flow_bookings/2`).
  """
  attr(:changes, :list, required: true)
  attr(:bookings, :map, required: true)

  def flow_changes(%{changes: []} = assigns) do
    ~H"""
    <p class="merge-basis" data-role="merge-flows-none"><%= gettext(
        "External flows: none is removed or moved; the return reads the same flows."
      ) %></p>
    """
  end

  def flow_changes(assigns) do
    assigns = assign(assigns, :rows, flow_rows(assigns.changes, assigns.bookings))

    ~H"""
    <section class="merge-flows" data-role="merge-flows">
      <div class="section-title">
        <h3 class="merge-block-head">
          <%= gettext("External flows") %>
          <small><%= gettext("with “remove as duplicates”") %></small>
        </h3>
        <AppShell.section_info>
          <:line><%= gettext(
              "Removed: a collapsed inbound or outbound delivery, an external flow of its portfolio on its date. Quantity: the change in the units of that flow; the amount at the booked price, without a price at the day's price."
            ) %></:line>
          <:line><%= gettext(
              "View boundary: a transfer, buy or sell with exactly one leg in the view, a flow across its boundary and none of the portfolio's; one entry per view."
            ) %></:line>
          <:line><%= gettext(
              "Set balance: the cash of a removed booking that its account's next set balance absorbs as its residual."
            ) %></:line>
          <:line><%= gettext(
              "Each listed day's flow changes by these entries alone; the return from that day on also reads the removed units no longer held. The preview therefore lists the flows, not a recomputed return."
            ) %></:line>
          <:line><%= gettext("View membership is read as it stands; the merge does not change it.") %></:line>
        </AppShell.section_info>
      </div>
      <div class="data-table-wrapper merge-wide">
        <table class="data-table merge-flows-table">
          <thead>
            <tr>
              <th><%= gettext("Date") %></th>
              <th><%= gettext("Effect") %></th>
              <th><%= gettext("Booking") %> · <%= gettext("where") %></th>
              <th class="num"><%= gettext("Shares") %></th>
              <th class="num"><%= gettext("Flow") %></th>
            </tr>
          </thead>
          <tbody>
            <tr
              :for={row <- @rows}
              data-role="merge-flow"
              data-kind={row.kind}
              data-date={Date.to_iso8601(row.day)}
              data-transaction-id={row.transaction_id}
            >
              <td><%= row.date %></td>
              <td><%= row.effect %></td>
              <td><%= row.booking %><small class="cell-note"><%= row.where %></small></td>
              <td class="num"><%= row.quantity %></td>
              <td class="num"><%= PrivacyMode.html(row.amount) %><small class="cell-note"><%= row.valued_at %></small></td>
            </tr>
          </tbody>
        </table>
      </div>
      <%!-- Under 720 px each flow is a two-line row, as the preview's other
           tables are (DC-10): the date and the effect over the amount, and
           the booking, where, the units and the valuation under it. --%>
      <ul class="merge-lines merge-narrow">
        <li
          :for={row <- @rows}
          data-role="merge-flow-line"
          data-kind={row.kind}
          data-date={Date.to_iso8601(row.day)}
          data-transaction-id={row.transaction_id}
        >
          <span class="merge-lines__head"><%= row.date %> · <%= row.effect %></span>
          <span class="merge-lines__figure num">
            <%= PrivacyMode.html(row.amount) %>
            <small><%= PrivacyMode.html(Enum.join(row.line_parts, " · ")) %></small>
          </span>
        </li>
      </ul>
      <p class="merge-basis">
        <%= gettext(
          "One entry per flow of the time-weighted return that removing the duplicates drops or moves · amounts in the account's currency"
        ) %>
      </p>
    </section>
    """
  end

  @doc """
  Each collapsed booking of `pairs` by its id, as the flow section names
  it: its kind and its security (`security_name` of the pair), "Buy ·
  Meridian Global Equity ETF".
  """
  @spec flow_bookings([map()], (map() -> String.t() | nil)) :: %{term() => String.t()}
  def flow_bookings(pairs, security_name) do
    Map.new(pairs, fn pair ->
      label =
        [TransactionKindLabel.label(pair.type), security_name.(pair)]
        |> Enum.reject(&(&1 in [nil, ""]))
        |> Enum.join(" · ")

      {pair.source_transaction_id, label}
    end)
  end

  defp flow_rows(changes, bookings) do
    names = flow_place_names(changes)

    Enum.map(changes, fn change ->
      quantity = Format.exact(change.quantity)
      where = flow_where(change, names)
      booking = Map.get(bookings, change.collapsed_transaction_id, "—")
      valued_at = valued_at_label(change)

      shares =
        if change.quantity, do: [gettext("%{quantity} shares", quantity: quantity)], else: []

      %{
        kind: Atom.to_string(change.kind),
        day: change.date,
        transaction_id: change.collapsed_transaction_id,
        date: Format.date(change.date),
        effect: flow_effect(change.kind),
        booking: booking,
        where: where,
        quantity: quantity,
        amount: flow_amount(change),
        valued_at: valued_at,
        line_parts: [booking, where] ++ shares ++ [valued_at]
      }
    end)
  end

  # The names a flow's place reads, loaded once and only for a section with
  # entries: the depots, the cash accounts and the views.
  defp flow_place_names(changes) do
    %{
      depots:
        if(Enum.any?(changes, &(&1.kind == :removed)),
          do: Map.new(Portfolios.list_securities_accounts(), &{&1.id, &1.name}),
          else: %{}
        ),
      cash:
        if(Enum.any?(changes, &(&1.kind == :absorbed or cash_removal?(&1))),
          do: Map.new(Portfolios.list_cash_accounts(), &{&1.id, &1.name}),
          else: %{}
        ),
      views:
        if(Enum.any?(changes, &(&1.kind == :boundary_removed)),
          do: Map.new(Buckets.list_views(), &{&1.id, &1.name}),
          else: %{}
        )
    }
  end

  # A collapsed deposit or removal of the cash merge: its cash account.
  defp flow_where(%{kind: :removed, securities_account_id: nil, cash_account_id: id}, names),
    do: Map.get(names.cash, id, "##{id}")

  defp flow_where(%{kind: :removed, securities_account_id: id}, names),
    do: Map.get(names.depots, id, "##{id}")

  defp flow_where(%{kind: :boundary_removed, view_id: id}, names),
    do: gettext("View “%{name}”", name: Map.get(names.views, id, "##{id}"))

  defp flow_where(%{kind: :absorbed, cash_account_id: id}, names),
    do: Map.get(names.cash, id, "##{id}")

  defp cash_removal?(change),
    do: change.kind == :removed and Map.get(change, :securities_account_id) == nil

  defp flow_effect(:removed), do: gettext("removed")
  defp flow_effect(:boundary_removed), do: gettext("removed at the view boundary")
  defp flow_effect(:absorbed), do: gettext("absorbed by the set balance")

  defp flow_amount(%{change: %Decimal{} = change, currency_code: currency})
       when is_binary(currency),
       do: "#{Format.money(change)} #{currency}"

  defp flow_amount(%{change: change}), do: Format.money(change)

  # An absorbed flow is a booking's cash leg: its booked value (the API
  # leaves valued_at null for it).
  defp valued_at_label(%{valued_at: :booked_price}), do: gettext("at the booked price")
  defp valued_at_label(%{valued_at: :market}), do: gettext("at the day's price")
  defp valued_at_label(_change), do: gettext("at the booked value")

  # -- the notes ------------------------------------------------------------------

  attr(:kind, :string, required: true)
  attr(:preview, :map, required: true)
  attr(:names, :map, required: true)

  defp merge_notes(assigns) do
    assigns =
      assign(assigns,
        appended: assigns.preview.former_names.appended,
        not_kept: assigns.preview.former_names.not_kept
      )

    ~H"""
    <AppShell.data_note severity={:note}>
      <%= former_names_sentence(@appended, @names.target) %>
      <%= for entry <- @not_kept do %>
        <%= gettext("“%{name}” is not kept: an import that names it already books to another account.",
          name: entry.name
        ) %>
      <% end %>
      <%= if @kind == "depot" do %>
        <%= gettext(
          "%{target} keeps its cash account; the cash account of %{source} stays an account of its own.",
          target: @names.target,
          source: @names.source
        ) %>
      <% end %>
    </AppShell.data_note>
    <AppShell.data_note severity={:attention}>
      <%= gettext(
        "%{source} is deleted afterwards. This cannot be undone; the journal records every changed booking.",
        source: @names.source
      ) %>
    </AppShell.data_note>
    """
  end

  defp former_names_sentence([], _target), do: nil

  defp former_names_sentence([name], target) do
    gettext(
      "“%{name}” becomes a former name of %{target}. An import that names this account books to %{target} afterwards.",
      name: name,
      target: target
    )
  end

  defp former_names_sentence(names, target) do
    gettext(
      "%{names} become former names of %{target}. An import that names them books to %{target} afterwards.",
      names: Enum.map_join(names, ", ", &gettext("“%{name}”", name: &1)),
      target: target
    )
  end

  # -- the refusal ------------------------------------------------------------------

  attr(:kind, :string, required: true)
  attr(:guards, :list, required: true)
  attr(:source, :map, required: true)
  attr(:target, :map, default: nil)
  attr(:bucket_names, :map, required: true)
  attr(:myself, :any, required: true)

  defp refusal(assigns) do
    failed = Enum.find(assigns.guards, &(not &1.passed))
    assigns = assign(assigns, failed: failed, rows: refused_rows(failed, assigns))

    ~H"""
    <AppShell.data_note severity={:problem} data-role="merge-refused">
      <p class="merge-refusal__lead">
        <%= gettext("Merging is not possible: %{reason}", reason: refusal_reason(@failed, @kind)) %>
      </p>
      <p :for={position <- Map.get(@failed, :positions, [])} class="merge-refusal__position">
        <b><%= position.security_name %></b>
        — <%= @source.name %>: <%= bucket_names(position.source_buckets, @bucket_names) %>
        · <%= @target && @target.name %>: <%= bucket_names(position.target_buckets, @bucket_names) %>
      </p>
      <p :for={row <- @rows} class="merge-refusal__position" data-role="merge-refused-row"><%= row.before %><b><%= row.account %></b><%= row.after %></p>
      <p class="merge-refusal__remedy"><%= refusal_remedy(@failed) %></p>
      <button type="button" class="button" data-role="merge-recheck" phx-click="recheck" phx-target={@myself}>
        <%= gettext("Check again") %>
      </button>
    </AppShell.data_note>
    """
  end

  # The account's name goes bold between the translated words around it.
  @bold_slot "\u0001"

  # Board 14 ① and ②: the set balances a refusal means, and the bookings
  # whose fraction makes one unstorable, each by account, date and number.
  defp refused_rows(failed, assigns) do
    anchors =
      for anchor <- Map.get(failed, :anchors, []) do
        refused_row(
          gettext("Set balance of %{account} on %{date} · no. %{id}",
            account: @bold_slot,
            date: Format.date(anchor.date),
            id: anchor.id
          ),
          account_name(anchor.cash_account_id, assigns)
        )
      end

    bookings =
      for booking <- Map.get(failed, :bookings, []) do
        refused_row(booking_template(booking), account_name(booking.cash_account_id, assigns))
      end

    anchors ++ bookings
  end

  defp booking_template(%{type: "sell"} = booking),
    do:
      gettext("Sell without an amount in %{account} on %{date} · no. %{id}",
        account: @bold_slot,
        date: Format.date(booking.date),
        id: booking.id
      )

  defp booking_template(booking),
    do:
      gettext("Buy without an amount in %{account} on %{date} · no. %{id}",
        account: @bold_slot,
        date: Format.date(booking.date),
        id: booking.id
      )

  defp refused_row(text, account) do
    case String.split(text, @bold_slot, parts: 2) do
      [before, rest] -> %{before: before, account: account, after: rest}
      [whole] -> %{before: whole, account: "", after: ""}
    end
  end

  defp account_name(id, %{source: %{id: id, name: name}}), do: name
  defp account_name(id, %{target: %{id: id, name: name}}), do: name
  defp account_name(id, _assigns), do: "##{id}"

  @doc """
  The buckets of an account or depot as the merge flow says them, in one
  phrase everywhere (the closing act, DC-6): "no buckets" on its own, or
  "Buckets: A, B".
  """
  @spec buckets_phrase([integer()], map()) :: String.t()
  def buckets_phrase([], _names), do: gettext("no buckets")

  def buckets_phrase(ids, names),
    do: gettext("Buckets: %{names}", names: bucket_names(ids, names))

  defp bucket_names([], _names), do: gettext("no buckets")

  defp bucket_names(ids, names),
    do: ids |> Enum.map(&Map.get(names, &1, "##{&1}")) |> Enum.sort() |> Enum.join(", ")

  defp refusal_reason(%{code: :position_buckets_mismatch, positions: positions}, _kind) do
    ngettext(
      "for %{count} position the buckets differ, so the views would change retroactively.",
      "for %{count} positions the buckets differ, so the views would change retroactively.",
      length(positions)
    )
  end

  defp refusal_reason(%{code: :same_account}, "cash"),
    do: gettext("an account cannot be merged into itself.")

  defp refusal_reason(%{code: :same_account}, "depot"),
    do: gettext("a depot cannot be merged into itself.")

  defp refusal_reason(%{code: :not_live}, _kind), do: gettext("the target no longer exists.")

  defp refusal_reason(%{code: :portfolio_mismatch}, _kind),
    do: gettext("the two belong to different portfolio records.")

  defp refusal_reason(%{code: :currency_mismatch}, _kind),
    do: gettext("the accounts hold different currencies, and a merge never converts an amount.")

  defp refusal_reason(%{code: :liquidity_role_mismatch}, _kind),
    do: gettext("the accounts have different liquidity roles.")

  defp refusal_reason(%{code: :buckets_mismatch}, _kind),
    do: gettext("the two sit in different buckets, so the views would change retroactively.")

  # A set balance no booking makes unstorable is one whose sum is too large.
  defp refusal_reason(%{code: :unstorable_anchor, bookings: []}, _kind),
    do:
      gettext(
        "a set balance would be larger than an amount can hold (at most 14 digits before the decimal point), because the two accounts' balances add up."
      )

  defp refusal_reason(%{code: :unstorable_anchor}, _kind),
    do:
      gettext(
        "a set balance would need more decimal places than an amount can hold, because a trade was booked without its amount."
      )

  defp refusal_reason(%{code: :legacy_hashed_anchor}, _kind),
    do:
      gettext(
        "a set balance still carries an import hash from before the import-hash check and cannot be adjusted."
      )

  defp refusal_reason(_guard, _kind), do: gettext("a check of the merge did not hold.")

  defp refusal_remedy(%{code: :position_buckets_mismatch}),
    do: gettext("Remedy: give the position the same buckets in both depots, then check again.")

  defp refusal_remedy(%{code: :legacy_hashed_anchor}),
    do:
      gettext(
        "Remedy: change that booking's kind back to the one it was imported as, or delete it, then check again."
      )

  defp refusal_remedy(%{code: :unstorable_anchor, bookings: []}),
    do:
      gettext(
        "Remedy: correct the set balance or the booking that is too large, then check again."
      )

  defp refusal_remedy(%{code: :unstorable_anchor}),
    do: gettext("Remedy: record that booking's amount in the Transactions tab, then check again.")

  defp refusal_remedy(%{code: :not_live}),
    do: gettext("Remedy: go back and choose another target.")

  defp refusal_remedy(_guard),
    do: gettext("Remedy: align the two, or go back and choose another target, then check again.")

  # -- shared ---------------------------------------------------------------------

  @doc "The liquidity role's label, as the accounts table names it."
  @spec role_label(String.t()) :: String.t()
  def role_label("free_cash"), do: gettext("Free cash")
  def role_label("credit_line"), do: gettext("Credit line")
  def role_label("reserve"), do: gettext("Reserve")
  def role_label(other), do: other

  @doc """
  What changed between the preview the operator read and the fresh one a
  changed plan answered with (board 02, "Veraltet"): each account's balance
  (a cash account) and booking count that moved, as short phrases. Empty when
  the difference is in a row's fields the lines do not name.
  """
  @spec changes(String.t(), map(), map()) :: [String.t()]
  def changes(kind, before, fresh) do
    for side <- [:source, :target],
        change <- side_changes(kind, Map.fetch!(before, side), Map.fetch!(fresh, side)),
        do: change
  end

  defp side_changes("cash", before, fresh) do
    balance =
      if Decimal.equal?(before.balance, fresh.balance),
        do: [],
        else: [
          gettext("balance of %{name} %{before} → %{after} %{currency}",
            name: fresh.name,
            before: Format.money(before.balance),
            after: Format.money(fresh.balance),
            currency: fresh.currency_code
          )
        ]

    balance ++ count_change(before, fresh, balance != [])
  end

  defp side_changes("depot", before, fresh), do: count_change(before, fresh, false)

  defp count_change(_before, _fresh, true), do: []

  defp count_change(%{transaction_count: same}, %{transaction_count: same}, _said), do: []

  defp count_change(before, fresh, _said) do
    [
      gettext("bookings of %{name} %{before} → %{after}",
        name: fresh.name,
        before: before.transaction_count,
        after: fresh.transaction_count
      )
    ]
  end
end
