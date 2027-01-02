defmodule PortfolixirWeb.Dashboard.Widgets.DistanceToHigh do
  @moduledoc """
  The widget „Abstand zum Hoch“ `distance_to_high` (I61; Sprint 32 S5;
  planning boards `ux-design-2026-11-25-sprint32/03` ① and `05`, the note
  „Ohne neue Zahl“): the securities of the widget's scope with their
  distance to the 52-week high and their largest drawdown, sorted by the
  distance, the farthest below its high first.

  Its figures are the per-security metrics read (ADR-0047; FR-39),
  `Portfolixir.Catalog.SecurityMetrics.for_security/2`, which `GET
  /api/v1/securities/:security_id/metrics` answers: `distance_to_extremes`
  (the 52-week high, its date, `distance_to_high_pct`) and `max_drawdown`
  over its `365d` window, each security in its own currency. The
  securities are the scope's held today — a view's
  (`Portfolixir.Ledger.HeldSecurities.in_view/1`), else every depot's
  (`held_ids/0`), the rule the crash rankings and the news digest read a
  view's holdings by. A security whose read refuses (a short series) is
  listed last, its figures „—“, never a zero.

  Level (a) of the scope ladder: it reports the distance, and says nothing
  about it — no „günstig“, no „Kaufchance“, no ordering by anything but the
  figure (`test/invariants/metrics_carry_no_verdict_test.exs` walks its read
  and its words). Its ⓘ is the read's computation basis.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.SecurityMetrics
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Ledger.HeldSecurities
  alias PortfolixirWeb.Dashboard.Missing
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

  # The rows a size shows, in every width class (ADR-0062's amendment of
  # 2026-12-08, point 2, and of 2026-12-10, point 1): L as many as stand
  # whole on its 462 × 448 tile in Inter and in DejaVu Sans, nine (Sprint
  # 39 R1; test/browser/dashboard_lists.js measures them); XL eight, as
  # it was (board 09's tiles).
  @shown %{"L" => 9, "XL" => 8}

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the scope `view_id` (`nil`: every depot): one row
  per security held today, `%{security_id, name, currency, high, high_date,
  distance, drawdown}`, the figures the metrics read answers (`nil` where
  it refuses), sorted by `distance` ascending, `nil` last, then by name.
  """
  @spec read(integer() | nil) :: %{state: :ok, rows: [map()]} | %{state: :no_view}
  def read(view_id) do
    case held(view_id) do
      {:ok, ids} ->
        rows =
          ids
          |> Enum.flat_map(&row/1)
          |> Enum.sort(&before?/2)

        %{state: :ok, rows: rows}

      {:error, :view_not_found} ->
        %{state: :no_view}
    end
  end

  # The farthest below its high first; a refused distance last; then by name.
  defp before?(%{distance: nil} = a, %{distance: nil} = b), do: a.name <= b.name
  defp before?(%{distance: nil}, _b), do: false
  defp before?(_a, %{distance: nil}), do: true

  defp before?(a, b) do
    case Decimal.compare(a.distance, b.distance) do
      :lt -> true
      :gt -> false
      :eq -> a.name <= b.name
    end
  end

  defp held(nil), do: {:ok, HeldSecurities.held_ids()}
  defp held(view_id), do: HeldSecurities.in_view(view_id)

  defp row(id) do
    case SecurityMetrics.for_security(id) do
      {:ok, payload} ->
        extremes = payload.metrics.distance_to_extremes
        drawdown = Map.fetch!(payload.metrics.max_drawdown, "365d")

        [
          %{
            security_id: id,
            name: payload.security_name,
            currency: payload.currency_code,
            high: extremes.high && extremes.high.close,
            high_date: extremes.high && extremes.high.date,
            distance: extremes.distance_to_high_pct,
            drawdown: drawdown.value
          }
        ]

      {:error, :not_found} ->
        []
    end
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/1`'s answer")
  attr(:scope_label, :string, default: nil)

  @doc """
  The widget „Abstand zum Hoch“ (Sprint 39 R1; ADR-0062's amendment of
  2026-12-08, point 2, and of 2026-12-10, points 1, 3 and 4; board 03 of
  `ux-design-2026-12-08-sprint38/` and board 02 of
  `ux-design-2026-12-10-sprint39/`): a table of the securities, its count
  the size's (`@shown`) in every width class. Each name on one line, cut
  with an ellipsis and whole in its tooltip. Each distance has a
  signed bar from zero (the chart language's rule 6), its zero at the
  track's start (a distance is never above zero). The head carries the
  unit, „Abstand %“. Under a tile 440 px wide (`@container tile`, the body's
  own width) a row off the grid is two lines: the name with the distance
  beside it, the bar under them, and the 52-week high and the largest
  drawdown on the second line, each with its label. On the grid such an L
  keeps its columns and leaves the 52-week high to the full size, which the
  footer's line then says (Sprint 46). That line counts the rest and, where
  every listed high is in one currency, names it once; otherwise each high
  carries its own.
  """
  def widget(assigns) do
    ready = match?(%{state: :ok}, assigns.card)
    shown = Map.get(@shown, assigns.item.size, 9)
    rows = if ready, do: assigns.card.rows, else: []
    listed = Enum.take(rows, shown)

    assigns =
      assign(assigns,
        ready: ready,
        rows: listed,
        hidden: max(length(rows) - shown, 0),
        largest: largest(listed),
        currency: one_currency(listed)
      )

    ~H"""
    <Widget.frame
      id={"dashboard-distance" <> @item.uid}
      item={@item}
      title={Widgets.title("distance_to_high")}
      scope_label={@scope_label}
      wide_slot="body"
    >
      <:info>
        <%= gettext("Distance: the latest close against the highest close of the last 365 days, latest ÷ high − 1. Largest drawdown: the deepest fall from a running peak within the same 365 days. Each from the security's own stored closes, split-adjusted, in its own currency; a day without a close is skipped, never filled. The per-security metrics read, GET /api/v1/securities/:id/metrics.") %>
      </:info>
      <:info>
        <%= gettext("The securities the view holds today; a figure that needs more closes than are stored reads —. Sorted by the distance; it states where a price stands, nothing more.") %>
      </:info>
      <:shared>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="distance-skeleton"></p>
        <p :if={@card == :error or match?(%{state: :no_view}, @card)} class="hint" data-role="distance-failed">
          <%= gettext("Couldn't load the distances.") %>
        </p>
        <Missing.note :if={@ready and @rows == []} role="distance-empty" ways={[Missing.booking()]}>
          <%= gettext("No security held in this view.") %>
        </Missing.note>
      </:shared>
      <%!-- A phone's list has no head of columns; each cell of a row says its
           own name to a screen reader, so this one is for the eye. --%>
      <div :if={@rows != []} class="widget-distance-head" aria-hidden="true">
        <span><%= gettext("Security") %></span><span><%= Format.head(gettext("Distance"), :percent) %></span>
      </div>
      <table :if={@rows != []} class="data-table widget-distance-table" data-role="distance-table">
        <thead>
          <tr>
            <th scope="col" class="widget-distance-table__name"><span class="widget-distance-table__label-one-line"><%= gettext("Security") %></span></th>
            <th scope="col" class="num widget-distance-table__value" colspan="2"><%= Format.head(gettext("Distance"), :percent) %></th>
            <th scope="col" class="num widget-distance-table__high"><%= gettext("52W high") %></th>
            <th scope="col" class="num widget-distance-table__drawdown"><%= Format.head(gettext("Largest drawdown"), :percent) %></th>
          </tr>
        </thead>
        <tbody>
          <tr :for={row <- @rows} data-role="distance-row" data-security-id={row.security_id}>
            <th scope="row" class="widget-distance-table__name">
              <%!-- The name's box is the one that cuts it: its text runs on
                   under the ellipsis, never an element past the tile. --%>
              <bdi class="widget-distance-table__label-one-line" title={row.name} data-name-slot><%= row.name %></bdi>
            </th>
            <td class={["num widget-distance-table__value", sign_class(row.distance)]}>
              <span class="widget-distance-table__label"><%= Format.head(gettext("Distance"), :percent) %></span>
              <span data-role="distance-value" data-label={Format.head(gettext("Distance"), :percent)}><%= percent(row.distance) %></span>
            </td>
            <td class="widget-distance-table__bar">
              <Widget.bar value={row.distance} largest={@largest} places={3} zero={:start} />
            </td>
            <td class="num widget-distance-table__high">
              <span class="widget-distance-table__label"><%= gettext("52W high") %></span>
              <span data-role="distance-high"><%= PrivacyMode.html(money(row.high, row.currency, @currency)) %></span>
            </td>
            <td class="num widget-distance-table__drawdown">
              <span class="widget-distance-table__label"><%= Format.head(gettext("max. drawdown"), :percent) %></span>
              <span class={sign_class(row.drawdown)} data-role="distance-drawdown" data-label={Format.head(gettext("max. drawdown"), :percent)}><%= percent(row.drawdown) %></span>
            </td>
          </tr>
        </tbody>
      </table>
      <%!-- The rest and the one currency stand on the footer's line, which
           the row's tiles share and none cuts (as „Beitrag je Position“ L
           counts its rest, the Sprint 38 closing act). --%>
      <:foot :if={@hidden > 0 or @currency}>
        <span data-role="distance-foot"><span :if={@hidden > 0} data-role="distance-more"><%= ngettext("%{count} more in the list", "%{count} more in the list", @hidden) %></span><span :if={@currency} class="distance-foot__currency"><%= if @hidden > 0, do: " · " %><span data-role="distance-currency"><%= gettext("prices in %{currency}", currency: @currency) %></span></span></span>
      </:foot>
      <%!-- Where an L leaves the high out (app.css), its full size has it. --%>
      <:foot :if={@rows != [] and @item.size == "L"}>
        <span class="distance-foot__high" data-role="distance-foot-high"><%= gettext("52W high at full size") %></span>
      </:foot>
    </Widget.frame>
    """
  end

  # The largest distance listed, by value, which fills 90 % of a bar's
  # track (`Widget.bar/1` from its start); nil without one.
  defp largest(rows) do
    rows
    |> Enum.flat_map(fn
      %{distance: %Decimal{} = distance} -> [Decimal.abs(distance)]
      _refused -> []
    end)
    |> Enum.max(Decimal, fn -> nil end)
  end

  # The one currency every listed high is in, which the footer's line then
  # names once; nil where they are in more than one (each high carries
  # its own) or no row has a high.
  defp one_currency(rows) do
    case rows |> Enum.filter(& &1.high) |> Enum.map(& &1.currency) |> Enum.uniq() do
      [currency] -> currency
      _none_or_more -> nil
    end
  end

  defp money(nil, _currency, _one), do: "—"
  defp money(%Decimal{} = value, one, one), do: Format.money(value)
  defp money(%Decimal{} = value, currency, _one), do: "#{Format.money(value)} #{currency}"

  @doc false
  # A ratio as a signed percent, its unit in the column's head (0.05 is +5,0).
  def percent(%Decimal{} = ratio), do: Format.signed_percent(ratio)
  def percent(_none), do: "—"

  defp sign_class(value) do
    case Format.displayed_percent_sign(value) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      :zero -> "is-flat"
      _none -> nil
    end
  end
end
