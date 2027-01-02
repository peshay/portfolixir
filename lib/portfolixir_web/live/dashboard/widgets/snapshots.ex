defmodule PortfolixirWeb.Dashboard.Widgets.Snapshots do
  @moduledoc """
  The widget „Snapshots“ `snapshots` (ADR-0062 §12; ADR-0027; planning
  board `ux-design-2026-11-21-sprint31/01` ①: „01.11.2026 · letzter von 14
  · seitdem +2,3 %“ with a sparkline; idea boards
  `ux-design-2026-11-21-idea-i56` 03 and 06; Sprint 31 D4).

  Its figures are two reads the Snapshots page and the agent make:

    * `Portfolixir.Portfolios.Snapshots.list_snapshots/1`, the list
      `GET /api/v1/snapshots` answers, newest as-of first: the latest
      snapshot's date and name, and how many there are;
    * `Portfolixir.Portfolios.SnapshotComparison.for_snapshot/2` for the
      latest snapshot in the first portfolio (the pairing the Snapshots
      page uses), the read
      `GET /api/v1/portfolios/:portfolio_id/snapshots/:id/comparison`
      answers: the scope's real TTWROR since the as-of date („seitdem“)
      and its daily chain, the sparkline.

  S, at every width (Sprint 34 C2), leads with the real TTWROR since the
  latest snapshot, its date and how many under it, the sparkline beside.
  M (Sprint 34 C4; the content table's M) leads the same way, its line the
  date and the snapshot's name, and its companions are the same
  comparison's: what the frozen holdings returned (`snapshot_return`), the
  trading costs since (`transaction_costs`) and how many securities it
  could not value and left out (`gaps.unvalued_securities`). One markup at
  every width, no compact form.
  „Vergleichen →“ opens the comparison on the Snapshots page. With no
  snapshot the widget says so in one quiet line.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.SnapshotComparison
  alias Portfolixir.Portfolios.Snapshots
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Dashboard.Widgets.Line
  alias PortfolixirWeb.Format

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read, in the page's background task: the snapshots' count,
  the latest one, and its comparison in the first portfolio (`nil` when
  there is no portfolio or the comparison refuses).
  """
  @spec read() :: map()
  def read do
    case Snapshots.list_snapshots() do
      [] ->
        %{count: 0, latest: nil, comparison: nil}

      [latest | _older] = snapshots ->
        %{count: length(snapshots), latest: latest, comparison: comparison(latest)}
    end
  end

  defp comparison(latest) do
    with %{id: portfolio_id} <- Portfolios.first_portfolio(),
         {:ok, comparison} <- SnapshotComparison.for_snapshot(latest, portfolio_id) do
      comparison
    else
      _none -> nil
    end
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/0`'s answer")

  @doc "The widget „Snapshots“ at its size."
  def widget(assigns) do
    assigns =
      assigns
      |> assign(:uid, assigns.item.uid)
      |> assign(:latest, match?(%{latest: %{}}, assigns.card) && assigns.card.latest)
      |> assign(:comparison, is_map(assigns.card) && assigns.card.comparison)

    ~H"""
    <Widget.frame
      id={"dashboard-snapshots" <> @uid}
      item={@item}
      title={Widgets.title("snapshots")}
      action_href={compare_href(@latest)}
      action_label={if @latest, do: gettext("Compare →"), else: gettext("New snapshot →")}
      action_role="snapshots-compare"
    >
      <:info>
        <%= gettext("A snapshot marks the holdings of a day; nothing is copied. “Since then” is the scope's real TTWROR from the snapshot's date to today, in the first portfolio, as the Snapshots page compares it.") %>
      </:info>
      <:shared>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="snapshots-skeleton"></p>
        <p :if={@card == :error} class="hint" data-role="snapshots-failed">
          <%= gettext("Couldn't load the snapshots.") %>
        </p>
        <p :if={match?(%{count: 0}, @card)} class="hint" data-role="snapshots-empty">
          <%= gettext("No snapshot yet.") %>
        </p>
        <%!-- Sprint 34 C2 (ADR-0062's amendment of 2026-12-03, point 1; the
             content table's S): at every width the real TTWROR since the
             latest snapshot, its date and how many there are, and the
             course in miniature; with no return since, the date leads. --%>
        <Widget.short :if={@latest} role="snapshots-figure">
          <%!-- The 34 px hero at M (Sprint 32 L2, board 07 ① 5). --%>
          <:figure>
            <Widget.figure size={if @item.size == "M", do: :m, else: :s}>
              <%= if @comparison && @comparison.real_ttwror do %>
                <span class={sign_class(@comparison.real_ttwror)} data-role="snapshots-since"><%= percent(@comparison.real_ttwror) %></span>
              <% else %>
                <span data-role="snapshots-latest"><%= Format.date(@latest.as_of) %></span>
              <% end %>
            </Widget.figure>
          </:figure>
          <:line>
            <%= if @comparison && @comparison.real_ttwror do %>
              <%= gettext("since") %> <span data-role="snapshots-latest"><%= Format.date(@latest.as_of) %></span> ·
            <% end %>
            <span :if={@item.size == "S"} data-role="snapshots-count"><%= ngettext("the only snapshot", "latest of %{count} snapshots", @card.count) %></span>
            <bdi :if={@item.size == "M"} class="widget-short__name" data-role="snapshots-name" data-name-slot><%= @latest.name %></bdi>
          </:line>
          <:companion :if={@item.size == "S" && @comparison}>
            <Line.sparkline id={"snapshots-spark" <> @uid} values={real_chain(@comparison)} role="snapshots-spark" />
          </:companion>
          <:companion :if={@item.size == "M" && @comparison}>
            <.companions comparison={@comparison} />
          </:companion>
        </Widget.short>
      </:shared>
    </Widget.frame>
    """
  end

  attr(:comparison, :map, required: true)

  # The M's companions, the comparison's own figures in equal columns: the frozen holdings'
  # return since the as-of date, the trading costs booked since, in the
  # portfolio's base currency, and how many held securities it could not
  # value and so left out of both sides.
  defp companions(assigns) do
    assigns = assign(assigns, :left_out, length(assigns.comparison.gaps.unvalued_securities))

    ~H"""
    <Figures.key_figures label={Widgets.title("snapshots")}>
      <:figure
        label={gettext("Frozen")}
        tone={Format.displayed_percent_sign(@comparison.snapshot_return)}
        role="snapshots-frozen"
      >
        <%= Format.signed_percentage(@comparison.snapshot_return) %>
      </:figure>
      <:figure label={gettext("Costs since")} role="snapshots-costs">
        <Figures.whole_amount value={@comparison.transaction_costs} /> <%= @comparison.base_currency %>
      </:figure>
      <:figure
        label={gettext("Left out")}
        line={ngettext("security", "securities", @left_out)}
        role="snapshots-left-out"
      >
        <%= @left_out %>
      </:figure>
    </Figures.key_figures>
    """
  end

  # The real side's daily chain (1 + TTWROR since the as-of date), the
  # days it has a factor for.
  defp real_chain(comparison) do
    comparison.series
    |> Enum.map(& &1.real_indexed)
    |> Enum.filter(&match?(%Decimal{}, &1))
  end

  # „Vergleichen →“ opens the latest snapshot's comparison; „Neuer Snapshot
  # →“, while there is none, the page with its form open (Sprint 42 L1).
  defp compare_href(%{id: id}), do: "/snapshots?snapshot=#{id}"
  defp compare_href(_none), do: "/snapshots?form=new"

  defp percent(%Decimal{} = value), do: Format.signed_percentage(value)
  defp percent(_none), do: "—"

  defp sign_class(value) do
    case Format.displayed_percent_sign(value) do
      :positive -> "is-positive"
      :negative -> "is-negative"
      :zero -> "is-flat"
      nil -> nil
    end
  end
end
