defmodule PortfolixirWeb.CategoryExcludedNote do
  @moduledoc """
  The note above the classification tree that names the members the category
  result leaves out of "Cost" and "Result" (ADR-0041 §4).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  @doc """
  The note of `excluded`, the result's excluded members in its order, with
  `categories` as the page's `{category, depth}` pairs, `holdings` its map of
  held securities and `currency` the result's.

  #1048 (pick J10.2 A; board ux-design-2026-10-04/10-category-results ②):
  the members the roll-up leaves out of "Cost" and "Result" are named where
  the totals are read -- one attention data note between the basis line and
  the tree head, in a status region that is there whenever the result is,
  so the note's arrival is announced (UX-DR25). It gives each member's
  category, and the cost it was paid in its own currency (clause 2, never
  converted) or its reason in words. It has no control, because there is
  nothing to fix here (clause 3). A member is said to be in "Value" exactly
  when the valuation that column reads gives it a value, whatever its reason
  (UX-DR26): never of a member whose row prints "—". Past one member the
  names sit in a disclosure as aligned lines, as the section
  „Trades“ lists its unmatched sells. The category names come from the tree on screen.
  Nothing excluded, no note: UX-DR2 has no all-clear.
  """
  attr(:excluded, :list, required: true)
  attr(:currency, :string, required: true)
  attr(:categories, :list, required: true)
  attr(:holdings, :map, default: nil)

  def excluded_note(assigns) do
    assigns =
      assigns
      |> assign(
        :names,
        Map.new(assigns.categories, fn {category, _} -> {category.id, category.name} end)
      )
      |> assign(:count, length(assigns.excluded))
      |> assign(:paid_elsewhere, Enum.count(assigns.excluded, &paid_elsewhere?/1))
      |> assign(:valued, Enum.count(assigns.excluded, &valued?(&1, assigns.holdings)))
      |> assign(:single, single_member(assigns.excluded))

    ~H"""
    <%!-- The note names rows left out of "Cost" and "Result", so it clamps
         and never folds, its count first; the list's disclosure is its
         remedy and sits in the actions (Sprint 23, Lane I; board
         ux-design-2026-11-03-sprint23-i1 ③). --%>
    <div role="status" class="category-result-excluded-region" data-role="category-result-excluded-region"><AppShell.data_note
        :if={@excluded != []}
        severity={:attention}
        id="category-result-excluded-note"
        data-role="category-result-excluded"
        clamp
      >
        <%= if @single do %>
          <%= single_excluded_lead(@single, @currency) %>
          <bdi><%= @single.security_name %></bdi><%= excluded_tail(@single, @names, @currency) %>
          <%= excluded_value_sentence(1, @valued) %>
        <% else %>
          <%= excluded_lead(@count, @paid_elsewhere, @currency) %>
          <%= excluded_value_sentence(@count, @valued) %>
        <% end %>
        <:actions :if={!@single}>
          <details class="perf-table-disclosure" data-role="category-result-excluded-list">
            <summary class="disclosure-summary">
              <AppShell.icon name={:chevron_right} size={12} class="disclosure-chevron" />
              <%= ngettext("The position", "The %{count} positions", @count) %>
            </summary>
            <ul class="excluded-list">
              <li :for={member <- @excluded}>
                <bdi><%= member.security_name %></bdi>
                <span><%= Map.get(@names, member.category_id) %></span>
                <.excluded_line_cost
                  member={member}
                  currency={@currency}
                  lead_says_why={@paid_elsewhere == @count}
                />
              </li>
            </ul>
          </details>
        </:actions>
      </AppShell.data_note></div>
    """
  end

  defp single_member([member]), do: member
  defp single_member(_members), do: nil

  # A member out only because its cost was not paid in the result's currency
  # carries that cost; every other exclusion carries none.
  defp paid_elsewhere?(member), do: member.native_costs != []

  # In "Value" exactly when the valuation that column reads values it: the
  # screen's holdings map, keyed by security (nil until it has loaded).
  defp valued?(member, holdings),
    do: match?(%{market_value: %Decimal{}}, Map.get(holdings || %{}, member.security_id))

  defp single_excluded_lead(member, currency) do
    cond do
      Enum.any?(member.native_costs, &(&1.currency == currency)) ->
        gettext(
          "1 position is not included in “Cost” and “Result” because its cost was not paid in %{currency} alone:",
          currency: currency
        )

      paid_elsewhere?(member) ->
        gettext(
          "1 position is not included in “Cost” and “Result” because its cost was not paid in %{currency}:",
          currency: currency
        )

      true ->
        gettext("1 position is not included in “Cost” and “Result”:")
    end
  end

  # The single member's name is the caller's <bdi>; this is the rest of its
  # clause: the category it is filed under, then its cost or its reason.
  defp excluded_tail(member, names, currency) do
    category =
      case Map.get(names, member.category_id) do
        nil -> ""
        name -> " (#{name})"
      end

    "#{category}, #{cost_or_reason(member, currency)}."
  end

  # Past one member: the count, with the currency's reason when it is every
  # member's.
  defp excluded_lead(count, count, currency),
    do:
      ngettext(
        "%{count} position is not included in “Cost” and “Result” because its cost was not paid in %{currency}.",
        "%{count} positions are not included in “Cost” and “Result” because their cost was not paid in %{currency}.",
        count,
        currency: currency
      )

  defp excluded_lead(count, _paid_elsewhere, _currency),
    do:
      ngettext(
        "%{count} position is not included in “Cost” and “Result”.",
        "%{count} positions are not included in “Cost” and “Result”.",
        count
      )

  # Whether "Value" counts them: every one, some, or none of the members.
  defp excluded_value_sentence(_count, 0), do: nil

  defp excluded_value_sentence(count, count),
    do: ngettext("It is included in “Value”.", "They are included in “Value”.", count)

  defp excluded_value_sentence(_count, valued),
    do:
      ngettext(
        "%{count} of them is included in “Value”.",
        "%{count} of them are included in “Value”.",
        valued
      )

  # The native cost, one amount per currency, each in the currency it was
  # paid in -- never converted (UX-DR25 clause 2) -- in money's two
  # decimals. Otherwise the reason.
  defp cost_or_reason(%{native_costs: [_ | _] = costs}, _currency),
    do: gettext("cost %{amount}", amount: native_amounts(costs))

  defp cost_or_reason(member, currency), do: excluded_reason(member.reason, currency)

  attr(:member, :map, required: true)
  attr(:currency, :string, required: true)
  attr(:lead_says_why, :boolean, required: true)

  # A disclosure line's third cell. Under the lead that names the currency
  # for every member, the cost alone, one unbroken `num` cell; a reason in
  # words is a plain cell. Under the generic lead, whose members are out for
  # different reasons, a cost carries its reason too, as every other line
  # does (closing act, UAT): "not paid in EUR", or "not paid in EUR alone"
  # where EUR is among the costs, the one-member sentence's distinction.
  # That line is too long to stay unbroken at 390 px, where `.num`'s nowrap
  # pushed it past the note's edge (closing act's screenshots): only each
  # amount is a `num` span, and the rest of the line wraps.
  # A cost in two currencies is long without its reason too, so under the
  # currency's lead it wraps between its amounts the same way.
  defp excluded_line_cost(
         %{member: %{native_costs: [_ | _] = costs}, lead_says_why: lead_says_why} = assigns
       )
       when not lead_says_why or length(costs) > 1 do
    assigns =
      assign(
        assigns,
        :segments,
        line_cost_segments(costs, assigns.currency, not lead_says_why)
      )

    ~H"""
    <span><%= for segment <- @segments do %><%= case segment do %><% {:amount, amount} -> %><span class="num"><%= PrivacyMode.html(amount) %></span><% text -> %><%= text %><% end %><% end %></span>
    """
  end

  defp excluded_line_cost(assigns) do
    ~H"""
    <span class={paid_elsewhere?(@member) && "num"}><%= PrivacyMode.html(cost_or_reason(@member, @currency)) %></span>
    """
  end

  # A placeholder no translation can carry: the sentence is split on it, so
  # the amounts take its place as their own spans and nothing else of the
  # translation is read as markup.
  @amount_marker "\u0000"

  # The sentence's text around the amounts, with each amount as
  # `{:amount, text}` and " + " between them; the reason only when the lead
  # does not already give it.
  defp line_cost_segments(costs, currency, with_reason?) do
    sentence =
      cond do
        not with_reason? ->
          gettext("cost %{amount}", amount: @amount_marker)

        Enum.any?(costs, &(&1.currency == currency)) ->
          gettext("cost %{amount}, not paid in %{currency} alone",
            amount: @amount_marker,
            currency: currency
          )

        true ->
          gettext("cost %{amount}, not paid in %{currency}",
            amount: @amount_marker,
            currency: currency
          )
      end

    amounts = costs |> Enum.map(&{:amount, native_amount(&1)}) |> Enum.intersperse(" + ")

    sentence
    |> String.split(@amount_marker)
    |> Enum.intersperse(:amounts)
    |> Enum.flat_map(fn
      :amounts -> amounts
      "" -> []
      text -> [text]
    end)
  end

  defp native_amounts(costs), do: Enum.map_join(costs, " + ", &native_amount/1)

  defp native_amount(cost), do: "#{Format.money(cost.amount)} #{cost.currency}"

  # Every reason the roll-up names (ADR-0033's `undecomposed_reason`, and the
  # roll-up's own `no_usable_price`), in words.
  defp excluded_reason(reason, _currency) when reason in [:no_usable_price, :no_price],
    do: gettext("no usable price")

  defp excluded_reason(:missing_native_cost, _currency),
    do: gettext("no cost derivable from its bookings")

  # Relative to the portfolio's base currency (ADR-0033), which need not be
  # the result's.
  defp excluded_reason(:missing_base_cost, _currency),
    do: gettext("no cost derivable in its portfolio's base currency")

  defp excluded_reason(:missing_fx, _currency), do: gettext("no stored exchange rate")
end
