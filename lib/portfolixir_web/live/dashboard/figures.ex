defmodule PortfolixirWeb.Dashboard.Figures do
  @moduledoc """
  The pieces every widget draws its figures with (ADR-0062's third amendment
  of 2027-01-01, points 2 and 3; board `ux-design-2027-01-01-sprint46/`), so
  the rules of figures are kept in one place: the name on the left and the
  figure on the right, the figures of a group at one edge, the unit once in
  the head, no cents in an overview, one scale per list, even grids. DESIGN.md
  holds them („Figures: one set of rules“), `test/browser/figure_edges.js`
  measures every kind in every size.

    * `whole_amount/1`: an amount without cents, the exact one in its tooltip,
      for a screen reader and in an opened entry.
  """
  use Phoenix.Component

  alias PortfolixirWeb.Format

  attr(:value, :any, required: true, doc: "the amount, a `Decimal`; anything else is an em dash")
  attr(:signed, :boolean, default: false, doc: "whether a gain carries its plus")
  attr(:tone, :boolean, default: false, doc: "whether its sign colours it")

  @doc """
  An amount in whole units (`Format.whole_money/1`) with its exact amount as
  the tooltip and for a screen reader. In the privacy mode it is the bar
  alone.
  """
  def whole_amount(assigns) do
    {brief, exact} =
      if assigns.signed,
        do: {Format.signed_whole_money(assigns.value), Format.signed_decimal(assigns.value, 2)},
        else: {Format.whole_money(assigns.value), Format.money(assigns.value)}

    # A missing amount and a hidden one say all there is to say themselves.
    assigns =
      assign(assigns,
        brief: brief,
        exact: if(Format.amount_attribute(assigns.value), do: exact),
        sign: if(assigns.tone, do: Format.displayed_sign(assigns.value, 0))
      )

    ~H"""
    <span class={["whole-amount", tone_class(@sign)]} title={@exact}><%= if @exact do %><span class="whole-amount__brief" aria-hidden="true"><%= @brief %></span><span class="whole-amount__exact visually-hidden"><%= @exact %></span><% else %><%= @brief %><% end %></span>
    """
  end

  defp tone_class(:positive), do: "is-positive"
  defp tone_class(:negative), do: "is-negative"
  defp tone_class(_none), do: nil
end
