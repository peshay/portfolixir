defmodule PortfolixirWeb.Dashboard.Widgets.Contribution do
  @moduledoc """
  The section widget „Beitrag je Position“ `contribution` (I57; Sprint 32
  W1; ADR-0062's amendment of 2026-11-25, point 3; planning board
  `ux-design-2026-11-25-sprint32/02` ①): the contribution table
  (FR-41, ADR-0051 §12), drawn by `PortfolixirWeb.Portfolio.ContributionTable`.

  Its figures are `Portfolixir.Portfolios.Performance.Contribution.for_view/2`'s,
  the read `GET /api/v1/performance/contribution` and `GET
  /api/v1/views/:view_id/performance/contribution` answer for the same
  parameters (`Portfolixir.Dashboards.Widgets.source_params/3`, then
  `PortfolixirWeb.Api.V1.PeriodParam.resolve/1`), in the first portfolio's
  base currency.

    * **Zeile** — the whole list (`ContributionTable`): the ten largest
      positions, „Alle anzeigen“ for the rest, the remainder and the sum; a
      table where the tile holds its columns, else a position a line that opens
      (ADR-0062's third amendment of 2027-01-01, point 3);
    * **L** — the period's result as the figure (the read's
      `totals.result`, which the positions and the remainder lines
      sum to), its basis on the line, and the six largest contributions
      as rows with their signed bar, one line counting the rest (Sprint 38
      C3; board 03 of `ux-design-2026-12-08-sprint38/`; board 01, finding
      9: a list without its sum). The rows are `Widget.row/1`'s
      `widget-row--signed`, the rows of „Tops und Flops“ L;
    * **XL** — the eight largest with their start and end value as a table under
      one head (`Figures.measured/1`; Sprint 46), its columns those of the
      „Zeile“.

  Amounts are without cents (`Figures.whole_amount/1`), and the rows of L a
  list, so a screen reader says how many there are (#1358). Each size is
  one form in every width class (ADR-0062's amendments of 2026-12-08, point 3,
  and of 2026-12-13, point 1; Sprint 39 W6 and Sprint 41 N2).
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Performance.Contribution
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Portfolio.ContributionTable

  # The rows a fixed tile shows (board 09's tiles; at L six since Sprint
  # 38 C3, board 03, measured whole in Inter and in DejaVu Sans under the
  # figure and its line by test/browser/dashboard_lists.js).
  @shown %{"L" => 6, "XL" => 8}

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the scope `view_id` (`nil`: Everything) over the
  dashboard period `period`: `%{contribution, view_name}`, or `:error`
  when the read refuses. A view that vanished meanwhile reads Everything.
  """
  @spec read(integer() | nil, String.t()) :: map() | :error
  def read(view_id, period) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    view = view_id && Buckets.get_view(view_id)

    with {:ok, params} <- Widgets.source_params("contribution", period, Clock.today()),
         {:ok, term} <- PeriodParam.resolve(params),
         {:ok, contribution} <-
           Contribution.for_view(view && view.id, period: term, base_currency: base_currency) do
      %{contribution: contribution, view_name: view && view.name}
    else
      _refused -> :error
    end
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:period, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")
  attr(:show_all?, :boolean, default: false)
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Beitrag je Position“ at its size, one form in every width class."
  def widget(assigns) do
    contribution = if is_map(assigns.card), do: assigns.card.contribution
    shown = Map.get(@shown, assigns.item.size, 5)

    rows =
      if contribution,
        do: Enum.sort_by(contribution.positions, &Decimal.abs(&1.contribution), {:desc, Decimal}),
        else: []

    assigns =
      assign(assigns,
        id: "dashboard-contribution" <> assigns.item.uid,
        contribution: contribution,
        result: result(assigns.item.size, contribution),
        rows: Enum.take(rows, shown),
        hidden: max(length(rows) - shown, 0),
        largest: largest(rows)
      )

    ~H"""
    <Widget.frame
      id={@id}
      item={@item}
      title={Widgets.title("contribution")}
      scope_label={@scope_label}
      wide_slot={if @item.size == "L", do: "body"}
    >
      <:info><%= gettext("Contribution = end value − start value − flows + income − costs") %></:info>
      <:info><%= gettext("start value: the close of the day before the period") %></:info>
      <:info>
        <%= gettext("The contribution read over the widget's period, GET /api/v1/performance/contribution with the period's parameters, in the base currency.") %>
      </:info>
      <:info>
        <%= gettext(
          "positions and remainder lines add up to exactly the result in the period; deposits and removals are no result"
        ) %>
      </:info>
      <:shared>
        <%!-- Sprint 38 C3 (board 03 „Beitrag je Position“ L; board 01,
             finding 9): the period's result over the list, the sum its
             rows and the remainder lines add up to, as the figure; its
             basis on the line. --%>
        <Widget.short :if={@result} role="contribution-result">
          <:figure>
            <Widget.figure size={:m} sign={Format.displayed_sign(@result, 0)}>
              <Figures.whole_amount value={@result} signed />
              <:unit><%= @contribution.base_currency %></:unit>
            </Widget.figure>
          </:figure>
          <:line><%= gettext("Result of the period · sum of all contributions") %></:line>
        </Widget.short>
        <p :if={@card == :error} class="hint" data-role="contribution-widget-failed">
          <%= gettext("Couldn't load the contributions.") %>
        </p>
      </:shared>
      <%!-- The S32 closing act's coverage pass: a failed read is said
           once, in the widget's line above; the table, which says its own
           failure, is not drawn under it. --%>
      <%= cond do %>
        <% @card == :error -> %>
        <% @item.size == "row" -> %>
        <ContributionTable.table
          id={@id <> "-block"}
          toggle_value={@item.uid}
          contribution={@contribution}
          failed?={false}
          show_all?={@show_all?}
          period_label={Widget.period_label(@period)}
          view_name={view_name(@card)}
        />
        <% true -> %>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="contribution-skeleton"></p>
        <p :if={@contribution && @rows == []} class="hint" data-role="contribution-widget-empty">
          <%= gettext("No position contributed in this period.") %>
        </p>
        <ul :if={@item.size != "XL" and @rows != []} class="widget-signed-list" aria-label={Widgets.title("contribution")}>
          <li :for={row <- @rows}><.row row={row} largest={@largest} /></li>
        </ul>
        <.sheet
          :if={@item.size == "XL" and @rows != []}
          id={@id <> "-list"}
          rows={@rows}
          largest={@largest}
          currency={@contribution.base_currency}
        />
      <% end %>
      <%!-- The count of the rows the wide form leaves out stands on the
           footer's line, which the row's tiles share and none cuts; under
           the rows a taller neighbour's tracks cut it (the closing act's
           UAT persona, at 1200 px). The section counts its own in its
           table. --%>
      <:foot :if={@hidden > 0 and @item.size != "row"}>
        <span class="contribution-widget-more" data-role="contribution-widget-more"><%= ngettext("%{count} more in the list", "%{count} more in the list", @hidden) %></span>
      </:foot>
    </Widget.frame>
    """
  end

  attr(:row, :map, required: true)
  attr(:largest, :any, required: true)

  defp row(assigns) do
    ~H"""
    <Widget.row
      class="widget-row--signed"
      title={name(@row)}
      bar_value={@row.contribution}
      bar_largest={@largest}
      bar_places={0}
      data-role="contribution-item"
      data-security-id={@row.security_id}
    >
      <:name><bdi data-name-slot><%= name(@row) %></bdi></:name>
      <:figure><Figures.whole_amount value={@row.contribution} signed tone /></:figure>
    </Widget.row>
    """
  end

  attr(:id, :string, required: true)
  attr(:rows, :list, required: true)
  attr(:largest, :any, required: true)
  attr(:currency, :string, required: true)

  # The rows of an XL: where each position started and ended and what it
  # contributed, in columns; where they have no room beside a name the first
  # two stand under it, the end's figures at the contribution's edge.
  defp sheet(assigns) do
    ~H"""
    <Figures.measured
      id={@id}
      label={Widgets.title("contribution")}
      name_label={gettext("Position")}
      rows={@rows}
      row_id={& &1.security_id}
      row_attrs={&%{"data-role" => "contribution-item", "data-security-id" => &1.security_id}}
    >
      <:name :let={row}><bdi title={name(row)}><%= name(row) %></bdi></:name>
      <:figure :let={row} label={Format.head(pgettext("row pair", "Start"), @currency)} quiet under>
        <Figures.whole_amount value={row.start_value} />
      </:figure>
      <:figure :let={row} label={Format.head(pgettext("row pair", "End"), @currency)} quiet under>
        <Figures.whole_amount value={row.end_value} />
      </:figure>
      <:figure :let={row} label={Format.head(gettext("Contribution"), @currency)}>
        <Figures.whole_amount value={row.contribution} signed tone />
      </:figure>
      <:bar :let={row}><Widget.bar value={row.contribution} largest={@largest} places={0} /></:bar>
    </Figures.measured>
    """
  end

  defp name(row), do: row.name || row.isin || "—"

  # The figure at L: the read's `totals.result`, where its window holds a
  # walked day (a window before the history has none, and draws its empty
  # state alone).
  @doc """
  The largest amount among the listed rows' contributions, by value, which
  fills 45 % of a signed bar's track (`Widget.bar/1`); nil without a row.
  """
  @spec largest([%{contribution: Decimal.t()}]) :: Decimal.t() | nil
  def largest(rows),
    do: rows |> Enum.map(&Decimal.abs(&1.contribution)) |> Enum.max(Decimal, fn -> nil end)

  defp result("L", %{start_date: %Date{}, totals: %{result: result}}), do: result
  defp result(_size, _contribution), do: nil

  defp view_name(%{view_name: name}) when is_binary(name), do: name
  defp view_name(_card), do: gettext("Everything")
end
