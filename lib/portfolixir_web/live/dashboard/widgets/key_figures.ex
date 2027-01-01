defmodule PortfolixirWeb.Dashboard.Widgets.KeyFigures do
  @moduledoc """
  The section widget „Kennzahlen“ `wealth_key_figures` (I57; Sprint 32 W1;
  ADR-0062's amendment of 2026-11-25, point 3; plan D-12; planning boards
  `ux-design-2026-11-25-sprint32/02` ① and `06` ①, variant A): Wealth's
  key-figure band of the tab „Bestände“, drawn as the owner picked it on
  board 06 — the total with what it consists of, the period's Ergebnis,
  TTWROR and IRR on one line, and under them the value bridge Anfang +
  Nettoflüsse + Ergebnis = heute with the multiplier. At S and M it draws
  what the wealth consists of and not the total, which „Gesamtwert“ shows
  (ADR-0062's amendment of 2026-12-31, points 1 and 2; board
  `ux-design-2026-12-31-sprint43/01` ①, variant A).

  **No new figure.** The total, the securities, the cash, the cash quote
  and the parts per asset class (`by_asset_class`) are the view
  valuation's (ADR-0024), `Portfolixir.Portfolios.Valuation.for_view/2`,
  the read `GET /api/v1/valuation` and `GET
  /api/v1/views/:view_id/valuation` answer; the rest is the performance
  read's over the widget's period,
  `Portfolixir.Portfolios.Performance.for_view/2`, which `GET
  /api/v1/performance` answers for the same parameters
  (`Portfolixir.Dashboards.Widgets.source_params/3`, then
  `PortfolixirWeb.Api.V1.PeriodParam.resolve/1`, as the route reads them).
  Both are read in the first portfolio's base currency, as Wealth reads
  them. The figure functions Wealth's band draws with live here
  (`result/1`, `money_weighted_value/1`, `short_window?/1`), so the band
  and the widget compute each figure by one function.

  **The bridge adds up, or says it does not** (`bridge/1`): its four
  figures are the read's own, each as it reads at two places; where the
  rounded start, flows and result do not sum to the rounded end, the gap
  is drawn beside it, and no figure is moved to hide it. A period that
  has ended ends its bridge „am“ its last day, not „heute“; a window the
  read walked no day of draws no bridge. Where the performance read's end
  value of a window that ends today is not the valuation's total at the
  cent, the footer says so in one line; the total is today's, so a period
  that has ended is never set against it.

  **The parts** (`composition/1`): a bar and its legend over the same
  shares, a segment and a line per asset class in the class's colour, the
  largest first, and the cash last. A part below zero has its line and no
  segment. The shares are no amounts, so the privacy mode leaves them.

    * **Zeile** — board 06's variant A, every class in its bar;
    * **S** — the parts: four classes, or the three largest and the others
      as one line that says how many they are;
    * **M** — the parts: seven classes, or the six largest and the others
      so (the tile's height holds eight lines in two columns), and the
      period's result, TTWROR and IRR as its companions (Sprint 34 C4;
      #1358: the returns in the body were cut at the tile's bottom);
    * one form in every width class (ADR-0062's amendment of 2026-12-13,
      point 1; Sprint 41 N4): on a phone the „Zeile“ draws what it draws
      at the desk, its bridge whole, „Ergebnis“ included.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Buckets
  alias Portfolixir.Catalog.AssetClasses
  alias Portfolixir.Classifications
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards.Widgets
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Composition
  alias Portfolixir.Portfolios.Performance
  alias Portfolixir.Portfolios.Performance.IRR
  alias Portfolixir.Portfolios.Valuation
  alias PortfolixirWeb.Api.V1.PeriodParam
  alias PortfolixirWeb.Dashboard.Widget
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.Portfolio.CategoryColors
  alias PortfolixirWeb.PrivacyMode

  # -- the read -----------------------------------------------------------------

  @doc """
  The widget's read for the scope `view_id` (`nil`: Everything) over the
  dashboard period `period`, in the page's background task: `%{valuation,
  performance, class_colors}`, the performance `:error` when its read
  refuses. A view that vanished meanwhile reads Everything, as the value
  card does.
  """
  @spec read(integer() | nil, String.t()) :: %{
          valuation: map(),
          performance: map() | :error,
          class_colors: %{String.t() => String.t()}
        }
  def read(view_id, period) do
    base_currency =
      case Portfolios.first_portfolio() do
        %{base_currency_code: code} -> code
        nil -> "EUR"
      end

    view_id = view_id && Buckets.get_view(view_id) && view_id
    opts = [base_currency: base_currency]

    valuation =
      case Valuation.for_view(view_id, opts) do
        {:error, :view_not_found} -> Valuation.for_view(nil, opts)
        valuation -> valuation
      end

    performance =
      with {:ok, params} <- Widgets.source_params("wealth_key_figures", period, Clock.today()),
           {:ok, term} <- PeriodParam.resolve(params),
           {:ok, result} <- Performance.for_view(view_id, [period: term] ++ opts) do
        result
      else
        _refused -> :error
      end

    %{
      valuation: valuation,
      performance: performance,
      class_colors: Classifications.asset_class_colors()
    }
  end

  # -- the figures, one function each for Wealth's band and the widget ------------

  @doc """
  The period's result, which Wealth's band calls the period's gain: the
  performance read's `result` (`GET /api/v1/performance`), the end value
  minus the start value minus the net external flows, so a deposit never
  reads as performance (it stays consistent with the TTWROR beside it).
  `Performance.summarise/2` computes it; the page only reads it (S40 P2,
  #1604).
  """
  @spec result(map()) :: Decimal.t()
  def result(performance), do: performance.result

  @doc """
  Whether the window is shorter than a year (ADR-0034 §2), by the function
  the read decides its `mwr` with: the window counts its days inclusively,
  so a full calendar year still reads as annualized IRR.
  """
  @spec short_window?(map() | nil) :: boolean()
  defdelegate short_window?(performance), to: IRR, as: :under_a_year?

  @doc "The money-weighted figure: the IRR, or the period MWR under a year."
  @spec money_weighted_value(map()) :: Decimal.t() | nil
  def money_weighted_value(performance) do
    if short_window?(performance), do: performance.mwr, else: performance.irr
  end

  @doc """
  Whether the money-weighted figure is missing because the period, under a
  year, had days without money (ADR-0034, amendment of 2026-12-24): the read's
  own `mwr_reason`, so the page never decides it a second time.
  """
  @spec days_without_money?(map() | nil) :: boolean()
  def days_without_money?(performance) do
    short_window?(performance) and
      Map.get(performance, :mwr_reason) == :days_without_money
  end

  @doc "What stands with the missing figure of `days_without_money?/1`."
  @spec days_without_money() :: String.t()
  def days_without_money, do: gettext("no figure, days without money")

  @doc """
  Why the period states no money-weighted figure, in the words that stand
  with its dash: one day alone has no rate (YTD on 1 January), and the days
  without money. Nil where there is a figure, or no word for its reason. Every
  place that draws the figure says them: „Kennzahlen“, „Gesamtwert“ and
  „Wertentwicklung“ at each size, and Wealth's band.
  """
  @spec no_rate(map() | nil) :: String.t() | nil
  def no_rate(%{start_date: %Date{} = day, end_date: day} = performance) do
    if is_nil(money_weighted_value(performance)), do: gettext("no figure, one day only")
  end

  def no_rate(performance) do
    if days_without_money?(performance), do: days_without_money()
  end

  @doc "The rule of `days_without_money?/1`, a line of the figure's ⓘ."
  @spec days_without_money_rule() :: String.t()
  def days_without_money_rule do
    gettext(
      "No MWR where the period held no money on more than one in twenty of its days: it is the yearly rate over the whole period, so the rate of the days with money would be stretched over the days without. The result and the TTWROR say what the money made."
    )
  end

  @typedoc "The value bridge's figures, each as it reads at two places, and its gap."
  @type bridge :: %{
          start: Decimal.t(),
          flows: Decimal.t(),
          result: Decimal.t(),
          end: Decimal.t(),
          gap: Decimal.t() | nil
        }

  @doc """
  The value bridge Anfang + Nettoflüsse + Ergebnis = heute from the
  performance read's own figures, each rounded to the cent as it is
  displayed: `gap` is the rounded end minus the sum of the other three,
  `nil` when they add up. No figure is adjusted to close it.
  """
  @spec bridge(map()) :: bridge()
  def bridge(performance) do
    start = cents(performance.start_value)
    flows = cents(performance.net_external_flows)
    result = cents(result(performance))
    finish = cents(performance.end_value)
    gap = Decimal.sub(finish, start |> Decimal.add(flows) |> Decimal.add(result))

    %{
      start: start,
      flows: flows,
      result: result,
      end: finish,
      gap: if(Decimal.eq?(gap, 0), do: nil, else: gap)
    }
  end

  defp cents(%Decimal{} = value), do: Decimal.round(value, 2)

  @doc """
  Whether value entered the period's total or left it for want of an exchange
  rate, by the read's own `unrated_value` (ADR-0010, amendment of 2026-12-24).
  """
  @spec unrated_value?(map() | nil) :: boolean()
  def unrated_value?(%{unrated_value: %Decimal{} = value}), do: not Decimal.equal?(value, 0)
  def unrated_value?(_performance), do: false

  @doc "What `unrated_value?/1`'s value is, a line of the ⓘ of each figure that reads it."
  @spec unrated_value_rule() :: String.t()
  def unrated_value_rule do
    gettext(
      "Value without an exchange rate came into the total with its currency's first rate, or left it for a currency without one. It is in the result but in no return: IRR, MWR, wealth multiple and savings plan read it as money put in or taken out."
    )
  end

  # -- the widget ---------------------------------------------------------------

  attr(:item, :map, required: true)
  attr(:period, :string, required: true)
  attr(:card, :any, required: true, doc: "nil while the read runs, :error, or `read/2`'s answer")
  attr(:scope_label, :string, default: nil)

  @doc "The widget „Kennzahlen“ at its size, one form in every width class."
  def widget(assigns) do
    {valuation, performance} =
      case assigns.card do
        %{valuation: %{} = valuation, performance: %{} = performance} -> {valuation, performance}
        %{valuation: %{} = valuation} -> {valuation, nil}
        _none -> {nil, nil}
      end

    assigns =
      assign(assigns,
        valuation: valuation,
        performance: performance,
        composition: valuation && parts(assigns.card, assigns.item.size),
        label: Widget.period_label(assigns.period),
        # A window the read walked no day of (start_date nil: before the
        # first booking, or nothing booked yet) has no bridge to draw.
        bridge: walked?(performance) && bridge(performance),
        bridge_start_label:
          walked?(performance) &&
            gettext("Start %{date}", date: Format.date(performance.start_date)),
        bridge_end_label: walked?(performance) && end_label(performance.end_date, Clock.today()),
        # Where the total and the bridge's end are drawn, so at „Zeile“.
        apart:
          assigns.item.size == "row" && performance && valuation &&
            apart(performance, valuation, Clock.today())
      )

    ~H"""
    <Widget.frame
      id={"dashboard-wealth-key-figures" <> @item.uid}
      item={frame_item(@item)}
      title={Widgets.title("wealth_key_figures")}
      class="widget-key-figures"
      scope_label={@scope_label}
    >
      <:info>
        <%= gettext("What the total consists of: the value of each asset class and all cash, each ÷ the total incl. cash. It is by_asset_class of the view valuation, GET /api/v1/valuation and GET /api/v1/views/:id/valuation: today's prices and rates, no period. A security counts in the class the catalog gives it.") %>
      </:info>
      <:info>
        <%= gettext("A part below zero, such as an overdrawn account, is listed with its sign and draws no segment; the bar then shows the other parts in proportion. A position without a value is counted under the parts and is in none.") %>
      </:info>
      <:info :if={@item.size == "row"}>
        <%= gettext("The total incl. cash, the securities, the cash and the cash quote: the view valuation, GET /api/v1/valuation and GET /api/v1/views/:id/valuation. The cash is every valued cash account's, reserves and credit lines included (total_cash); the cash quote is deployable cash ÷ (securities + deployable cash), a reserve or a credit line left out of it.") %>
      </:info>
      <:info :if={@item.size == "row" && overlapping?(@valuation)}>
        <%= gettext("This view's buckets share accounts. Each account is counted once, so per-bucket figures may overlap and must not be summed.") %>
      </:info>
      <:info :if={@item.size != "S"}>
        <%= gettext("Result, TTWROR and IRR: the performance read over the widget's period, GET /api/v1/performance with the period's parameters. Result: end value − start value − net external flows. TTWROR time-weighted, not annualized; IRR money-weighted and annualized, under a year the period MWR, not annualized.") %> <%= gettext("Both returns are in the base currency, exchange-rate changes included.") %>
      </:info>
      <:info :if={@item.size != "S" && days_without_money?(@performance)}><%= days_without_money_rule() %></:info>
      <:info :if={@item.size == "row"}>
        <%= gettext("The bridge: start value + net flows + result = end value of the same read, each figure rounded to the cent; where the rounded figures do not add up, the gap is shown and no figure is changed. Multiple: end value ÷ invested capital (start value + net flows).") %>
      </:info>
      <:info :if={@item.size == "row" && unrated_value?(@performance)}>
        <%= PrivacyMode.html(
          gettext("Value without an exchange rate in the period: %{amount} %{currency}. It counts as invested capital.",
            amount: Format.signed_decimal(@performance.unrated_value, 2),
            currency: @performance.base_currency
          )
        ) %> <%= unrated_value_rule() %>
      </:info>
      <:warning :if={@apart} role="key-figures-apart">
        <%= gettext("Today by the performance read %{end}, the total %{total}: %{gap} apart",
          end: Format.money(@performance.end_value),
          total: Format.money(@valuation.total_with_cash),
          gap: Format.signed_decimal(@apart, 2)
        ) %>
      </:warning>
      <:warning :if={@composition && @composition.unvalued} role="kf-unvalued">
        <%!-- At S the counts need up to three lines: the line is „Gesamtwert“'s
             brief one there, the counts in its tooltip. --%>
        <%= if @item.size == "S" do %><span title={@composition.unvalued}><span aria-hidden="true"><%= gettext("Not all in the total") %></span><span class="visually-hidden"> <%= @composition.unvalued %></span></span><% else %><%= @composition.unvalued %><% end %>
      </:warning>
      <%!-- What the shares are of (board 01 ① A): beside the view at M, left
           out first where the line is short, on a line of its own at S,
           where a count of what no part holds takes that line. --%>
      <:scope :if={@composition && @item.size == "M"}>
        <span :if={@scope_label}><%= @scope_label %></span>
        <span><%= if @scope_label, do: "· " %><%= gettext("share of the total value") %></span>
      </:scope>
      <:scope :if={@composition && @item.size == "S" && is_nil(@composition.unvalued)}>
        <span class="key-figures__scope"><span :if={@scope_label} data-name-slot><%= @scope_label %></span><span><%= gettext("share of the total value") %></span></span>
      </:scope>
      <:shared>
        <%!-- UX-DR20: a figure from the performance walk takes seconds, so
             its place says "computing"; an S reads the valuation alone. --%>
        <p :if={is_nil(@card)} class="section-skeleton" aria-busy="true" data-role="key-figures-skeleton">
          <span :if={@item.size != "S"} class="recomputing-cue"><span class="spinner"></span> <%= gettext("computing") %></span>
        </p>
        <p :if={@card == :error} class="hint" data-role="key-figures-failed">
          <%= gettext("Couldn't load the key figures.") %>
        </p>
        <%!-- ADR-0062's amendment of 2026-12-31, point 1 (Sprint 43 K2): at
             S and M the parts in place of a figure and its line. They stand
             over the figure's, the line's and the companions' tracks and
             ask only the flexible rest for their height (`app.css`), so no
             line of a neighbour moves and no part is ever cut. --%>
        <div
          :if={@composition && @item.size != "row"}
          class={["key-figures__parts", "key-figures__parts--" <> String.downcase(@item.size)]}
          data-slot="parts"
        >
          <.composition composition={@composition} />
          <div :if={@item.size == "M"} class="widget-short__companion" data-slot="companions">
            <.companions performance={@performance} label={@label} />
          </div>
        </div>
      </:shared>
      <div :if={@valuation && @item.size == "row"} class={["key-figures", "key-figures--" <> String.downcase(@item.size)]}>
        <div class="key-figures__total">
          <.total valuation={@valuation} />
          <small :if={overlapping?(@valuation)} class="hint" data-role="overlap-badge">
            <%= gettext("Overlapping buckets: accounts counted once") %>
          </small>
          <.composition composition={@composition} />
          <.split valuation={@valuation} />
        </div>
        <div class="key-figures__returns">
          <.returns performance={@performance} label={@label} />
        </div>
      </div>
      <.bridge_line
        :if={@bridge && @item.size == "row"}
        bridge={@bridge}
        currency={@performance.base_currency}
        start_date={@performance.start_date}
        end_date={@performance.end_date}
        multiple={@performance.wealth_multiple}
      />
    </Widget.frame>
    """
  end

  # Whether the view's buckets share at least one account (ADR-0024,
  # modification 2): the total counts it once, the buckets' own figures each.
  defp overlapping?(%{overlap: %{overlapping?: overlapping?}}), do: overlapping?
  defp overlapping?(_valuation), do: false

  attr(:valuation, :map, required: true)

  defp total(assigns) do
    ~H"""
    <Widget.figure label={pgettext("key figures", "Total value")} size={:m} role="kf-total">
      <%= Format.money(@valuation.total_with_cash) %>
      <:unit><%= @valuation.base_currency %></:unit>
    </Widget.figure>
    """
  end

  # The classes a size has room for: the largest, before the others are one
  # part (`Composition.largest/2`, which lists one class more itself).
  @listed %{"S" => 3, "M" => 6}

  # The composition as the size draws it: the parts in the bar's and the
  # legend's order, each its key, name, colour and the share the valuation
  # answers, and what no part holds, as the warning line names it.
  defp parts(%{valuation: %{by_asset_class: read}} = card, size) do
    {classes, others} =
      case @listed do
        %{^size => count} -> Composition.largest(read.classes, count)
        _every_class -> {read.classes, nil}
      end

    classes =
      for %{asset_class: code, share: share} <- classes do
        %{
          key: code || "none",
          name: if(code, do: AssetClasses.label(code), else: gettext("Unclassified")),
          color: CategoryColors.asset_class(card.class_colors, code),
          share: share
        }
      end

    others =
      others &&
        %{
          key: "others",
          name: ngettext("%{count} more class", "%{count} more classes", others.class_count),
          color: CategoryColors.others(),
          share: others.share
        }

    cash = %{
      key: "cash",
      name: gettext("Cash"),
      color: CategoryColors.cash(),
      share: read.cash.share
    }

    %{
      parts: classes ++ List.wrap(others) ++ [cash],
      shares?: read.cash.share != nil,
      unvalued: unvalued(read.unvalued_position_count, card.valuation.unvalued_cash_count)
    }
  end

  # The securities without a value and the cash accounts without an exchange
  # rate, which „Gesamtwert“ counts beside it; nil for none of either.
  defp unvalued(0, 0), do: nil

  defp unvalued(0, accounts) do
    ngettext(
      "%{count} cash account without a value",
      "%{count} cash accounts without a value",
      accounts
    )
  end

  defp unvalued(positions, 0) do
    ngettext(
      "%{count} position without a value",
      "%{count} positions without a value",
      positions
    )
  end

  defp unvalued(positions, accounts) do
    gettext("%{positions}, %{accounts} without a value",
      positions: ngettext("%{count} position", "%{count} positions", positions),
      accounts: ngettext("%{count} cash account", "%{count} cash accounts", accounts)
    )
  end

  attr(:composition, :map, required: true)

  # The bar and its legend, from the same shares. A segment grows by its
  # part's share, so the segments fill the bar in the parts' proportions; the
  # bar is decorative, the legend carries every part.
  defp composition(assigns) do
    ~H"""
    <span :if={@composition.shares?} class="key-figures__bar" aria-hidden="true">
      <span
        :for={part <- @composition.parts}
        :if={Decimal.gt?(part.share, 0)}
        style={"flex-grow: #{Decimal.to_string(part.share, :normal)}; background: #{part.color}"}
        data-part={part.key}
        data-role="kf-segment"
      ></span>
    </span>
    <p :if={not @composition.shares?} class="hint" data-role="kf-no-shares"><%= gettext("No shares: the total is not above zero.") %></p>
    <dl class="key-figures__legend">
      <div :for={part <- @composition.parts} class="key-figures__part" data-part={part.key} data-role="kf-part">
        <dt><span class="key-figures__swatch" style={"background: #{part.color}"} aria-hidden="true"></span><span class="key-figures__name" data-name-slot><%= part.name %></span></dt>
        <dd class="num"><%= share(part.share) %></dd>
      </div>
    </dl>
    """
  end

  # An S draws what the total consists of today and no figure of a period, so
  # it has no period to mark or to set; its stored pin waits for a larger size.
  defp frame_item(%{size: "S"} = item), do: Map.put(item, :period_state, :none)
  defp frame_item(item), do: item

  defp share(%Decimal{} = share), do: Format.percent(share) <> "%"
  defp share(_none), do: "—"

  attr(:valuation, :map, required: true)

  # The total's amounts beside its parts: the securities, the cash of every
  # valued account (total_cash), and then the cash quote, named, since it
  # counts the deployable share only.
  defp split(assigns) do
    ~H"""
    <p class="key-figures__split">
      <span data-role="kf-securities"><%= gettext("Securities") %> <b class="num"><%= Format.money(@valuation.total_value) %></b></span>
      <span data-role="kf-cash"><%= gettext("Cash") %> <b class="num"><%= Format.money(@valuation.total_cash) %></b> · <span class="key-figures__quote"><%= gettext("Cash quote") %> <%= Format.percent(@valuation.cash_quote) %>%</span></span>
    </p>
    """
  end

  attr(:performance, :map, default: nil)
  attr(:label, :string, required: true)

  defp returns(assigns) do
    ~H"""
    <%!-- Each figure coloured by its value as displayed (#1149's rule;
         Sprint 41 N4, the line „`returns/1` still colour a percent by its
         raw value“ of #1358): a TTWROR of +0,04 % reads „+0,0%“ and stays
         uncoloured. --%>
    <Widget.figure
      label={gettext("Result") <> " · " <> @label}
      size={:secondary}
      role="kf-result"
      sign={@performance && Format.displayed_sign(result(@performance), 2)}
    >
      <span data-role="kf-result-value"><%= if @performance, do: Format.signed_decimal(result(@performance), 2), else: "—" %></span>
      <:unit :if={@performance}><%= @performance.base_currency %></:unit>
      <:sub><%= gettext("after inflows and outflows") %></:sub>
    </Widget.figure>
    <Widget.figure
      label={gettext("TTWROR") <> " · " <> @label}
      size={:secondary}
      role="kf-ttwror"
      sign={@performance && Format.displayed_percent_sign(@performance.ttwror)}
    >
      <span data-role="kf-ttwror-value"><%= if @performance, do: percent(@performance.ttwror), else: "—" %></span>
      <:sub><%= gettext("time-weighted") %></:sub>
    </Widget.figure>
    <Widget.figure
      label={money_weighted_label(@performance) <> " · " <> @label}
      size={:secondary}
      role="kf-irr"
      sign={@performance && Format.displayed_percent_sign(money_weighted_value(@performance))}
    >
      <span data-role="kf-irr-value"><%= if @performance, do: percent(money_weighted_value(@performance)), else: "—" %></span>
      <:sub><%= money_weighted_sub(@performance) %></:sub>
    </Widget.figure>
    """
  end

  attr(:performance, :map, default: nil)
  attr(:label, :string, required: true)

  # The M's companions: the same three figures as `returns/1`, each a
  # label over its figure; a dash where the performance read refused.
  defp companions(assigns) do
    ~H"""
    <Widget.companions>
      <:cell label={gettext("Result") <> " · " <> @label} role="kf-result">
        <%= if @performance do %>
          <span class={sign_class(result(@performance))}><%= Format.signed_decimal(result(@performance), 2) %></span> <small class="value-suffix"><%= @performance.base_currency %></small>
        <% else %>
          —
        <% end %>
      </:cell>
      <:cell label={gettext("TTWROR") <> " · " <> @label} role="kf-ttwror">
        <span class={@performance && percent_sign_class(@performance.ttwror)}><%= if @performance, do: percent(@performance.ttwror), else: "—" %></span>
      </:cell>
      <:cell
        label={money_weighted_label(@performance) <> " · " <> @label}
        role="kf-irr"
        why={no_rate(@performance)}
      >
        <span class={@performance && percent_sign_class(money_weighted_value(@performance))}><%= if @performance, do: percent(money_weighted_value(@performance)), else: "—" %></span>
      </:cell>
    </Widget.companions>
    """
  end

  attr(:bridge, :map, required: true)
  attr(:currency, :string, required: true)
  attr(:start_date, :any, required: true)

  attr(:end_date, :any,
    default: nil,
    doc: "the read's end_date: a day before today names the end by its date"
  )

  attr(:multiple, :any, required: true)

  @doc """
  The value bridge under the figures (board 06 ① A): Anfang with its date
  + Nettoflüsse + Ergebnis = heute, the multiplier at the right; where the
  rounded figures do not add up, the gap beside them (`bridge/1`). A
  period that has ended (prev_year, a past quarter, `year:YYYY`, a saved
  period with its `to`) ends on its last day, so its end reads „am“ that
  day, never „heute“.
  """
  def bridge_line(assigns) do
    assigns = assign(assigns, :end_label, end_label(assigns.end_date, Clock.today()))

    ~H"""
    <p class="key-figures__bridge" data-role="key-figures-bridge">
      <span data-role="bridge-start"><%= gettext("Start %{date}", date: Format.date(@start_date)) %> <b class="num"><%= Format.money(@bridge.start) %></b></span>
      <span class="key-figures__op" aria-hidden="true">+</span>
      <span data-role="bridge-flows"><%= gettext("Net flows") %> <b class="num"><%= Format.signed_decimal(@bridge.flows, 2) %></b></span>
      <span class="key-figures__op" aria-hidden="true">+</span>
      <span data-role="bridge-result"><%= gettext("Result") %> <b class={["num", sign_class(@bridge.result)]}><%= Format.signed_decimal(@bridge.result, 2) %></b></span>
      <span class="key-figures__op" aria-hidden="true">=</span>
      <span data-role="bridge-end"><%= @end_label %> <b class="num"><%= Format.money(@bridge.end) %></b> <%= @currency %></span>
      <span :if={@bridge.gap} class="key-figures__gap" data-role="bridge-gap">
        <%= gettext("⚠ rounding gap %{gap}: each figure is rounded to the cent, none is changed",
          gap: Format.signed_decimal(@bridge.gap, 2)
        ) %>
      </span>
      <span :if={@multiple} class="key-figures__multiple" data-role="bridge-multiple"><%= gettext("Multiple") %> <b class="num">×<%= Format.plain_decimal(@multiple, 2) %></b></span>
    </p>
    """
  end

  defp walked?(%{start_date: %Date{}}), do: true
  defp walked?(_performance), do: false

  # The bridge's end: „heute“ for a period that ends today, else the day
  # the period ended.
  defp end_label(%Date{} = end_date, today) do
    if Date.before?(end_date, today),
      do: gettext("on %{date}", date: Format.date(end_date)),
      else: gettext("today")
  end

  defp end_label(_none, _today), do: gettext("today")

  # The performance read's end value against the valuation's total, at the
  # cent: the difference, or nil where they agree. The valuation is
  # today's, so only a walked window that ends today is set against it; a
  # period that has ended ends on another day's value, and a window with
  # nothing in it (start_date nil) has no value of its own.
  defp apart(%{start_date: %Date{}, end_date: today} = performance, valuation, today) do
    gap = Decimal.sub(cents(performance.end_value), cents(valuation.total_with_cash))
    if Decimal.eq?(gap, 0), do: nil, else: gap
  end

  defp apart(_performance, _valuation, _today), do: nil

  @doc """
  The money-weighted figure's name: „IRR“, or „MWR“ under a year, as
  `money_weighted_value/1` reads it; „IRR“ while there is no read.
  """
  @spec money_weighted_label(map() | nil) :: String.t()
  def money_weighted_label(%{} = performance) do
    if short_window?(performance), do: gettext("MWR"), else: gettext("IRR")
  end

  def money_weighted_label(_none), do: gettext("IRR")

  defp money_weighted_sub(%{} = performance) do
    cond do
      reason = no_rate(performance) -> reason
      short_window?(performance) -> gettext("money-weighted, not annualized")
      true -> gettext("money-weighted, p. a.")
    end
  end

  defp money_weighted_sub(_none), do: gettext("money-weighted, p. a.")

  defp percent(%Decimal{} = value), do: Format.signed_percent(value) <> "%"
  defp percent(_none), do: "—"

  # A percent companion's colour, by the percent as displayed at its one
  # decimal (#1149's rule, as „Gesamtwert“ colours the same figure; the S34
  # closing act: a fraction at two places left „+0,4 %“ uncoloured).
  defp percent_sign_class(value), do: value |> Format.displayed_percent_sign() |> sign_word()

  defp sign_class(value), do: value |> Format.displayed_sign(2) |> sign_word()

  defp sign_word(sign) do
    case sign do
      :positive -> "is-positive"
      :negative -> "is-negative"
      _zero -> nil
    end
  end
end
