defmodule PortfolixirWeb.SaleHindsightSection do
  @moduledoc """
  "After the sale" (Sprint 26 V3; I18 modes 1 and 2, FR-50; board
  `ux-design-2026-11-06-sprint26-i18`, pick C, drawn since as ADR-0062's third
  amendment of 2027-01-01 has it): what each sale missed, an entry per sale
  booking: on a security's Trades tab, its own sales, and as the dashboard's
  section „Nach dem Verkauf“, every sale.

  The figures are `Portfolixir.Portfolios.Performance.SaleHindsight.report/1`'s,
  the function `GET /api/v1/sales/hindsight` answers with, so both users read
  one figure. This module holds no figure of its own: it formats the read.

  The anatomy (DESIGN.md → Amendment 2026-11-06 → "After the sale"):

    * a head: an `h3` with the ⓘ beside it (the computation basis, six
      clauses);
    * the chooser „Vergleich“ — the shipped segmented control, as query
      state (`hindsight`, `hindsight_rate`, `hindsight_benchmark`), and the
      one field the chosen kind needs: the rate and „Anwenden“, or the
      benchmark select with its labelled groups, „Benchmarks“ then „Im
      Bestand“ (ADR-0046's amendment of 2026-11-07; #1416, board
      `ux-design-2026-11-12-sprint29/02`, Q1 A; `PortfolixirWeb.BenchmarkChoices`),
      or the shipped hint when it offers none;
    * the list (`Figures.entries/1`) — a sale by its security, or on the
      security's page by its day, with the four spans as columns and the day of
      the sale; a line above it names what a span reads, and its unit stands in
      the head. A span is a figure, or a dash that says until when the span
      runs or why it has none;
    * in the opened sale what the spans are made of: the quantity, the booked
      price, the start close (EUR, its date where it is not the sale day, the
      close in its own currency where that is not EUR), and per span the
      security's return beside the comparison's, or in words what it waits for
      or misses;
    * the legend: that the figures are price returns.

  No verdict anywhere: no word on whether a sale was right, no colour on an
  entry, no ranking, no sum of what the sales missed (AGENTS.md: no advice).

  **Comparison modes** are an atom list (`modes/0`), each with its query
  value, its chooser label and its resolution. The fourth, `:reinvestment`
  („Anschlusskauf“, `hindsight=reinvestment`; Sprint 26 R3, I18 mode 3,
  ADR-0057 §6, board frame m3), reads the same report with
  `include: [:reinvestment]`, as `GET /api/v1/sales/hindsight?include=reinvestment`
  does: a span is the difference switched − kept in EUR, and the opened sale has
  what the buys took and its share of the proceeds, per span both sides and the
  costs (the fees inside the difference, the sale's taxes the read adds back,
  the buys' income it does not), and the buys with their dates, the days after
  the sale and the part of each that the proceeds paid. A sale with no match
  says why under its name. An unknown
  `hindsight` value is the default comparison.

  **The section widget „Nach dem Verkauf“** draws the same read
  (`PortfolixirWeb.Dashboard.Widgets.SaleHindsight`; #1611): `read/2` for a
  choice, `compare_bar/1`, `sales/1`, `legend/1` and `info_lines/1` are its
  parts. On the security's page the choice is the address; on a dashboard it is
  the widget's own, a map of the same parameters that `choose/2` changes, because
  two widgets of the kind can compare with different things.
  """
  use Phoenix.LiveComponent
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Portfolixir.Catalog.BenchmarkSecurity
  alias Portfolixir.Portfolios.Performance.SaleHindsight
  alias Portfolixir.Portfolios.Performance.SaleReinvestment
  alias Portfolixir.Portfolios.Performance.WindowReturn
  alias PortfolixirWeb.BenchmarkChoices
  alias PortfolixirWeb.BenchmarkScope
  alias PortfolixirWeb.ControlBar
  alias PortfolixirWeb.Dashboard.Figures
  alias PortfolixirWeb.DecimalInput
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.LiveEventGuard
  alias PortfolixirWeb.LiveParam
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.SecurityNames

  # The chooser's modes in their order; `:reinvestment` is R3's follow-on
  # purchase (I18 mode 3, ADR-0057), read with the API's
  # `include=reinvestment`.
  @modes [:none, :rate, :security, :reinvestment]
  @mode_params Map.new(@modes, &{Atom.to_string(&1), &1})
  @param_prefix "hindsight"
  @rate_param "hindsight_rate"
  @benchmark_param "hindsight_benchmark"
  # The longest rate text the field echoes back into the address.
  @max_rate_echo 40

  @doc "The comparison modes the chooser offers, in its order."
  @spec modes() :: [atom()]
  def modes, do: @modes

  @impl true
  def mount(socket), do: {:ok, socket |> LiveEventGuard.attach() |> assign(:key, nil)}

  @impl true
  def update(assigns, socket) do
    socket = assign(socket, assigns)
    key = {socket.assigns.uri, socket.assigns.security_id}

    if socket.assigns.key == key do
      {:ok, socket}
    else
      {:ok, socket |> assign(:key, key) |> load()}
    end
  end

  defp load(socket) do
    %{uri: uri, security_id: security_id} = socket.assigns
    assign(socket, uri |> query_params() |> read(security_id))
  end

  @doc """
  The sales of every portfolio, or of one security, against the comparison
  `params` names (`hindsight`, `hindsight_rate`, `hindsight_benchmark`, as an
  address carries them): the comparison as it was resolved, the benchmarks it
  can be made with, the report and an entry per sale. No text is translated here
  but the groups' names, which `compare_bar/1` writes itself.
  """
  @spec read(map(), integer() | nil) :: map()
  def read(params, security_id \\ nil) do
    groups = BenchmarkChoices.groups()
    comparison = comparison(params, groups)
    groups = BenchmarkChoices.with_chosen(groups, chosen(comparison))

    report =
      SaleHindsight.report(
        benchmark: comparison.benchmark,
        security_id: security_id,
        include: include(comparison)
      )

    rows =
      report.rows
      |> Enum.map(
        &%{row: &1, security_id: &1.security.id, isin: &1.security.isin, wkn: &1.security.wkn}
      )
      |> SecurityNames.put_twin_ids(& &1.row.security.name)

    %{comparison: comparison, groups: groups, report: report, rows: rows}
  end

  # -- a widget's own choice ---------------------------------------------------

  @choice_params %{rate: [@rate_param], security: [@benchmark_param]}

  @doc "The choice `params` makes, without the parameters its comparison does not read."
  @spec choice(map()) :: map()
  def choice(params) do
    mode = Map.get(@mode_params, params[@param_prefix])
    Map.take(params, [@param_prefix | Map.get(@choice_params, mode, [])])
  end

  @doc "The comparison a choice names; nil where it names none and the read decides."
  @spec mode(map()) :: atom() | nil
  def mode(params), do: Map.get(@mode_params, params[@param_prefix])

  @doc """
  `params` after the chooser sent `change`: a mode of `modes/0`, a typed rate
  or a benchmark's id. A rate stays in the choice while another comparison is
  looked at. Anything else is `:error`.
  """
  @spec choose(map(), map()) :: {:ok, map()} | :error
  def choose(params, %{"mode" => mode}) when is_map_key(@mode_params, mode),
    do: {:ok, Map.put(params, @param_prefix, mode)}

  def choose(params, %{"rate" => raw}) when is_binary(raw),
    do: {:ok, Map.merge(params, %{@param_prefix => "rate", @rate_param => typed_rate(raw)})}

  def choose(params, %{"benchmark" => raw}) do
    case LiveParam.id(raw) do
      nil ->
        :error

      id ->
        {:ok,
         Map.merge(params, %{
           @param_prefix => "security",
           @benchmark_param => Integer.to_string(id)
         })}
    end
  end

  def choose(_params, _change), do: :error

  # A typed rate as it is kept and shown again: a string without what is no
  # text, cut at the longest one echoed.
  defp typed_rate(raw),
    do:
      raw |> LiveParam.string() |> to_string() |> String.trim() |> String.slice(0, @max_rate_echo)

  # -- the comparison, from the address ----------------------------------------

  # The address is the comparison's one source: a chooser link, the rate
  # field and the select all patch it. No `hindsight` reads the first
  # flagged benchmark when one exists, else none (board 02 ③: the default
  # stays the flagged one).
  defp comparison(params, groups) do
    mode = Map.get(@mode_params, params[@param_prefix]) || default_mode(groups)
    resolve(mode, params, groups)
  end

  defp chosen(%{benchmark: {:security, security}}), do: [security]
  defp chosen(_comparison), do: []

  # Mode 3 reads the same rows with the reinvestment block, as
  # `GET /api/v1/sales/hindsight?include=reinvestment` does.
  defp include(%{mode: :reinvestment}), do: [:reinvestment]
  defp include(_comparison), do: []

  defp default_mode([%{key: :flagged} | _groups]), do: :security
  defp default_mode(_groups), do: :none

  defp resolve(:none, _params, _groups), do: %{base(:none) | benchmark: nil}
  defp resolve(:reinvestment, _params, _groups), do: base(:reinvestment)

  defp resolve(:rate, params, _groups) do
    case params[@rate_param] do
      raw when is_binary(raw) and raw != "" ->
        case parse_rate(raw) do
          {:ok, rate} -> %{base(:rate) | benchmark: {:rate, rate}, rate_input: raw}
          :error -> %{base(:rate) | rate_input: raw, rate_error: true}
        end

      _none ->
        base(:rate)
    end
  end

  # ADR-0058 F5 (#1416, B2): the id in the address is resolved by the
  # API's one rule — any security with a stored quote — so a held fund
  # picked is never dropped to the default; one the rule refuses falls back
  # to the first security the select offers, as before.
  defp resolve(:security, params, groups) do
    chosen =
      with id when is_integer(id) <- LiveParam.id(params[@benchmark_param]),
           {:ok, security} <- BenchmarkSecurity.resolve(id) do
        security
      else
        _none_or_refused -> nil
      end

    case chosen || BenchmarkChoices.first(groups) do
      nil -> base(:security)
      security -> %{base(:security) | benchmark: {:security, security}}
    end
  end

  defp base(mode), do: %{mode: mode, benchmark: nil, rate_input: nil, rate_error: false}

  @doc """
  A typed percentage as the fraction `benchmark=rate:<fraction>` takes: read
  by `PortfolixirWeb.DecimalInput` without its one trailing percent sign, and
  bounded as the rate field of „Wertentwicklung“ is (E25 S4; -99.9999 % to 1000 %).
  """
  @spec parse_rate(String.t()) :: {:ok, Decimal.t()} | :error
  def parse_rate(raw) do
    case raw |> without_percent_sign() |> DecimalInput.parse() do
      {:ok, percent} -> BenchmarkScope.rate_from_percent(percent)
      _blank_or_invalid -> :error
    end
  end

  # „2,5 %“ is the rate as it is written, and the field's label names the
  # unit: one trailing percent sign, with the spaces around it, is dropped
  # before the number is read (closing act, the UAT persona on V3). A sign
  # alone leaves nothing, which stays refused.
  defp without_percent_sign(raw), do: String.replace(raw, ~r/\s*%\s*\z/u, "")

  defp query_params(uri) do
    case URI.parse(uri) do
      %URI{query: query} when is_binary(query) ->
        try do
          URI.decode_query(query)
        rescue
          _malformed -> %{}
        end

      _none ->
        %{}
    end
  end

  # The same address with the comparison's parameters replaced: every
  # other parameter of the page (its tab, its filters, the locale) rides
  # along exactly as it came.
  defp path_with(uri, pairs) do
    %URI{path: path, query: query} = URI.parse(uri)

    kept =
      (query || "")
      |> String.split("&", trim: true)
      |> Enum.reject(&hindsight_pair?/1)

    added = pairs |> Enum.reject(fn {_key, value} -> value in [nil, ""] end) |> URI.encode_query()

    case Enum.reject(kept ++ [added], &(&1 == "")) do
      [] -> path || "/"
      parts -> (path || "/") <> "?" <> Enum.join(parts, "&")
    end
  end

  defp hindsight_pair?(pair) do
    key = pair |> String.split("=", parts: 2) |> hd()
    key == @param_prefix or String.starts_with?(key, @param_prefix <> "_")
  end

  # A mode keeps its own parameter and drops the others'.
  defp mode_path(uri, :none, _comparison), do: path_with(uri, [{@param_prefix, "none"}])

  defp mode_path(uri, :reinvestment, _comparison),
    do: path_with(uri, [{@param_prefix, "reinvestment"}])

  defp mode_path(uri, :rate, comparison),
    do: path_with(uri, [{@param_prefix, "rate"}, {@rate_param, comparison.rate_input}])

  defp mode_path(uri, :security, comparison),
    do:
      path_with(uri, [
        {@param_prefix, "security"},
        {@benchmark_param, benchmark_id(comparison.benchmark)}
      ])

  defp benchmark_id({:security, security}), do: Integer.to_string(security.id)
  defp benchmark_id(_other), do: nil

  # -- events --------------------------------------------------------------

  @impl true
  def handle_event("rate", %{"rate" => raw}, socket) do
    pairs = [{@param_prefix, "rate"}, {@rate_param, typed_rate(raw)}]
    {:noreply, push_patch(socket, to: path_with(socket.assigns.uri, pairs))}
  end

  def handle_event("benchmark", %{"benchmark" => raw}, socket) do
    case LiveParam.id(raw) do
      nil ->
        {:noreply, socket}

      id ->
        {:noreply,
         push_patch(socket,
           to:
             path_with(socket.assigns.uri, [
               {@param_prefix, "security"},
               {@benchmark_param, Integer.to_string(id)}
             ])
         )}
    end
  end

  def handle_event(_event, _params, socket), do: {:noreply, socket}

  # -- render -----------------------------------------------------------------

  @impl true
  def render(%{rows: []} = assigns) do
    ~H"""
    <div id={@id} hidden></div>
    """
  end

  def render(assigns) do
    assigns = assign(assigns, :switch?, assigns.comparison.mode == :reinvestment)

    ~H"""
    <section
      id={@id}
      class="hs-section hs-detail-section"
      data-role="sale-hindsight"
    >
      <div class="section-title">
        <h3 class="detail-section-title"><%= gettext("After the sale") %></h3>
        <.info switch={@switch?} />
      </div>

      <.compare_bar
        id={@id}
        mode={@comparison.mode}
        comparison={@comparison}
        groups={@groups}
        choose={{:address, @uri, @myself}}
      />
      <.sales id={@id <> "-sales"} rows={@rows} comparison={@comparison} one_security />

      <.legend report={@report} comparison={@comparison} />
    </section>
    """
  end

  attr(:id, :string, required: true, doc: "the prefix of the controls' ids")
  attr(:mode, :atom, required: true, doc: "the comparison that is pressed")
  attr(:comparison, :map, required: true, doc: "the one the rows are drawn for (`read/2`)")
  attr(:groups, :list, required: true)

  attr(:choose, :any,
    required: true,
    doc:
      "where a choice goes: `{:address, uri, target}` on a page, `{:widget, key}` to the " <>
        "dashboard's `hindsight_choose` for that widget"
  )

  @doc "The chooser „Vergleich“, the one field its comparison needs, and a refused rate."
  def compare_bar(assigns) do
    ~H"""
    <%!-- Issue 1435 (Sprint 29 L2; board
         ux-design-2026-11-12-sprint29/06-control-bar ②): a bar of
         labelled controls; the full-width comparison does not fit beside
         a label column on a phone, so below 560 px every label stands
         above its control (B), from one edge. The label column from 860
         px (Sprint 29 L3 set 840; PR 2's closing act): the English line
         with a benchmark needs 798 px in Inter and 834 px in DejaVu Sans,
         the fallback font, and the fold stands 16 px above the wider. --%>
    <ControlBar.bar class="hs-compare-bar" fold={860} floor={560} data-role="hindsight-compare">
      <:group label={gettext("Comparison")} label_id={"#{@id}-compare-label"}>
        <.mode_control id={@id} mode={@mode} comparison={@comparison} choose={@choose} />
      </:group>
      <:group
        :if={@mode == :rate}
        label={gettext("Fixed rate % p.a.")}
        for={"#{@id}-rate"}
        form={[
          {:id, "#{@id}-rate-form"},
          {:"data-role", "hindsight-rate-form"} | form_to(@choose, :"phx-submit", "rate")
        ]}
      >
        <span class="hs-compare-bar__field">
          <.choose_item choose={@choose} />
          <input
            type="text"
            inputmode="decimal"
            class="num"
            autocomplete="off"
            id={"#{@id}-rate"}
            name="rate"
            value={DecimalInput.value(@comparison.rate_input)}
            aria-invalid={@comparison.rate_error && "true"}
            aria-describedby={@comparison.rate_error && "#{@id}-rate-error"}
          />
          <button type="submit"><%= gettext("Apply") %></button>
        </span>
      </:group>
      <:group
        :if={@mode == :security and @groups != []}
        form={[
          {:id, "#{@id}-benchmark-form"},
          {:"data-role", "hindsight-benchmark-form"}
          | form_to(@choose, :"phx-change", "benchmark")
        ]}
      >
        <span class="hs-compare-bar__field">
          <.choose_item choose={@choose} />
          <label for={"#{@id}-benchmark"} class="visually-hidden"><%= gettext("Benchmark") %></label>
          <%!-- #1416 (B2; board 02 ③, Q1 A): „Benchmarks“ then „Im
               Bestand“ as optgroups of the native select. --%>
          <select id={"#{@id}-benchmark"} name="benchmark">
            <optgroup :for={group <- @groups} label={BenchmarkChoices.group_label(group.key)} data-group={group.key}>
              <option
                :for={security <- group.securities}
                value={security.id}
                selected={benchmark_id(@comparison.benchmark) == Integer.to_string(security.id)}
              >
                <%= BenchmarkChoices.label(group, security) %>
              </option>
            </optgroup>
          </select>
        </span>
      </:group>
      <:group :if={@mode == :security and @groups == []}>
        <span class="hint" data-role="benchmark-none">
          <%= gettext("No benchmark securities yet — mark one on the Securities page.") %>
        </span>
      </:group>
    </ControlBar.bar>
    <p
      :if={@comparison.rate_error}
      id={"#{@id}-rate-error"}
      class="hint"
      role="alert"
      data-role="hindsight-rate-error"
    >
      <%= gettext("Not a rate to compare with: enter a percentage from −99.9999 to 1000, such as 2.5.") %>
    </p>
    """
  end

  attr(:id, :string, required: true)
  attr(:mode, :atom, required: true)
  attr(:comparison, :map, required: true)
  attr(:choose, :any, required: true)

  # A comparison is a link of the page, which its address keeps, and a button
  # of a widget, which keeps it itself.
  defp mode_control(%{choose: {:address, uri, _target}} = assigns) do
    assigns = assign(assigns, :uri, uri)

    ~H"""
    <nav class="segmented-control" aria-labelledby={"#{@id}-compare-label"}>
      <.link
        :for={mode <- modes()}
        patch={mode_path(@uri, mode, @comparison)}
        class={["segmented-control__option", @mode == mode && "is-active"]}
        aria-current={if @mode == mode, do: "true"}
        data-mode={mode}
      >
        <%= mode_label(mode) %>
      </.link>
    </nav>
    """
  end

  defp mode_control(%{choose: {:widget, key}} = assigns) do
    assigns = assign(assigns, :key, key)

    ~H"""
    <div class="segmented-control" role="group" aria-labelledby={"#{@id}-compare-label"}>
      <button
        :for={mode <- modes()}
        type="button"
        class={["segmented-control__option", @mode == mode && "is-active"]}
        aria-pressed={to_string(@mode == mode)}
        phx-click="hindsight_choose"
        phx-value-item={@key}
        phx-value-mode={mode}
      ><%= mode_label(mode) %></button>
    </div>
    """
  end

  # A field's form: its event goes to the section on a page, to the dashboard
  # with the widget's key (`choose_item/1`) in a widget.
  defp form_to({:address, _uri, target}, binding, event),
    do: [{binding, event}, {:"phx-target", target}]

  defp form_to({:widget, _key}, binding, _event), do: [{binding, "hindsight_choose"}]

  attr(:choose, :any, required: true)

  defp choose_item(%{choose: {:widget, key}} = assigns) do
    assigns = assign(assigns, :key, key)
    ~H|<input type="hidden" name="item" value={@key} />|
  end

  defp choose_item(assigns), do: ~H""

  attr(:id, :string, required: true)
  attr(:rows, :list, required: true)
  attr(:comparison, :map, required: true)

  attr(:one_security, :boolean,
    default: false,
    doc: "the security page's list: a sale is its day, no column holds it and no link leads back"
  )

  @doc """
  The sales, each with its four spans; the opened one has what they are made of.
  """
  def sales(assigns) do
    assigns =
      assign(assigns,
        measure: measure(assigns.comparison),
        switch?: assigns.comparison.mode == :reinvestment,
        unit: unit(assigns.comparison)
      )

    ~H"""
    <p class="summary-basis" data-role="hindsight-measure"><%= @measure %></p>
    <Figures.entries
      id={@id}
      label={gettext("After the sale")}
      name_label={if @one_security, do: gettext("Sale"), else: gettext("Security")}
      entries={@rows}
      entry_id={& &1.row.sale_id}
      name={if @one_security, do: &Format.date(&1.row.date), else: & &1.row.security.name}
      href={if not @one_security, do: &"/securities/#{&1.security_id}?tab=trades"}
    >
      <:tag :let={sale} :if={not @one_security}><SecurityNames.twin_id tag={sale.twin_id} /></:tag>
      <:column
        :let={sale}
        :for={{span, head} <- span_heads()}
        label={Format.head(head, @unit)}
        lead={span == "3m"}
        tone={&tone(span(&1.row, span, @switch?))}
      ><.figure span={span(sale.row, span, @switch?)} /></:column>
      <:column :let={sale} :if={not @one_security} label={gettext("Sold on")}><%= Format.date(sale.row.date) %></:column>
      <:note :let={sale} given={&unmatched?(&1.row, @switch?)}><%= no_match_text(sale.row.reinvestment.reason) %></:note>
      <:detail :let={sale}><.detail row={sale.row} comparison={@comparison} /></:detail>
    </Figures.entries>
    """
  end

  attr(:span, :map, required: true, doc: "nil for a sale with no follow-on purchase")

  # A span's figure, or a dash that says what it waits for or misses.
  defp figure(%{span: %{status: :complete, kept: _kept}} = assigns),
    do: ~H|<Figures.whole_amount value={@span.difference} signed />|

  defp figure(%{span: %{status: :complete}} = assigns),
    do: ~H"<%= Format.signed_percent(returned(@span)) %>"

  defp figure(assigns) do
    ~H"""
    <span class="matrix-zero" title={why(@span)}>–<span :if={@span} class="visually-hidden"> <%= words(@span) %></span></span>
    """
  end

  defp tone(%{status: :complete, kept: _kept, difference: difference}),
    do: Format.displayed_sign(difference, 0)

  defp tone(%{status: :complete} = span), do: Format.displayed_percent_sign(returned(span))
  defp tone(_no_figure), do: nil

  # What a span reads in modes 1 and 2: the difference, or without a
  # comparison the security's own return.
  defp returned(%{difference: %Decimal{} = difference}), do: difference
  defp returned(%{security: %{return: own}}), do: own

  # The span of a sale by its label: the sale's own in modes 1 and 2, its
  # reinvestment block's in mode 3 (none for a sale with no match).
  defp span(%{reinvestment: block}, label, true), do: Enum.find(block.spans, &(&1.span == label))

  defp span(row, label, false),
    do: row.spans |> Enum.find(&(&1.span == label)) |> startless(row)

  # Without a start close a running span will have no figure either, so it says
  # that and no end date.
  defp startless(%{status: :pending} = span, %{start: nil, start_reason: reason}),
    do: %{span | status: :incomplete, reason: reason}

  defp startless(span, _row), do: span

  # What a span without a figure waits for or misses: short for the eye, and
  # the whole reason as the tooltip.
  defp words(%{status: :pending, end_on: end_on}),
    do: "#{gettext("running")} #{gettext("until %{date}", date: Format.date(end_on))}"

  defp words(%{side: side, reason: reason}), do: "#{reason_text(reason)}, #{side_text(side)}"
  defp words(%{reason: reason}), do: reason_text(reason)

  defp why(nil), do: nil
  defp why(%{status: :pending} = span), do: words(span)
  defp why(%{reason: reason}), do: reason_title(reason)

  attr(:row, :map, required: true)
  attr(:comparison, :map, required: true)

  # The opened sale: its own figures, then what each span is made of.
  defp detail(assigns) do
    switch? = assigns.comparison.mode == :reinvestment

    spans =
      for {label, head} <- span_heads(),
          span = span(assigns.row, label, switch?),
          do: {head, span}

    assigns =
      assign(assigns,
        block: if(switch?, do: matched(assigns.row.reinvestment)),
        switch?: switch?,
        # Without a comparison a measured span has nothing behind it.
        spans: Enum.reject(spans, fn {_head, span} -> measured_alone?(span) end),
        measured: Enum.filter(spans, fn {_head, span} -> span.status == :complete end),
        sides: sides(assigns.comparison)
      )

    ~H"""
    <Figures.facts data-role="hindsight-facts">
      <:fact label={gettext("Quantity")}><%= Format.exact(@row.quantity) %></:fact>
      <:fact label={gettext("Price") <> " " <> @row.currency_code}><%= if @row.price, do: Format.money(@row.price), else: "–" %></:fact>
      <:fact :for={{label, figure} <- if(@switch?, do: [], else: start_facts(@row))} label={label}><%= figure %></:fact>
      <:fact :if={@block} label={gettext("Invested") <> " " <> @block.currency_code}><%= Format.money(invested(@block)) %></:fact>
      <:fact :if={@block} label={Format.head(gettext("Share of the proceeds"), :percent)}><%= Format.percent(@block.share_of_proceeds_matched) %></:fact>
    </Figures.facts>
    <.spans :if={@spans != []} spans={@spans} figures={@sides} data-role="hindsight-spans" />
    <.spans :if={@block && @measured != []} spans={@measured} figures={costs()} data-role="hindsight-costs" />
    <.buys :if={@block} row={@row} block={@block} />
    """
  end

  defp matched(%{status: :matched} = block), do: block
  defp matched(_no_match), do: nil

  defp unmatched?(%{reinvestment: %{status: status}}, true), do: status != :matched
  defp unmatched?(_row, false), do: false

  defp measured_alone?(%{status: :complete, difference: nil}), do: true
  defp measured_alone?(_span), do: false

  attr(:spans, :list, required: true, doc: "`{head, span}` in order")
  attr(:figures, :list, required: true, doc: "`{label, a span to its figure}` in order")
  attr(:rest, :global)

  # What the spans are made of, a line per span and a column per figure; one
  # without a figure says why in words across the columns.
  defp spans(assigns) do
    ~H"""
    <div class="hs-spans" role="table" style={"--hs-figures: #{max(length(@figures), 1)}"} {@rest}>
      <div :if={@figures != []} class="hs-spans__row" role="row">
        <span class="hs-spans__head" role="columnheader"><%= gettext("Period") %></span>
        <span :for={{label, _figure} <- @figures} class="hs-spans__head hs-spans__head--figure" role="columnheader"><%= label %></span>
      </div>
      <div :for={{head, span} <- @spans} class="hs-spans__row" role="row" data-span={span.span}>
        <span class="hs-spans__name" role="rowheader"><%= head %></span>
        <%= if Enum.any?(@figures, fn {_label, figure} -> figure.(span) end) do %>
          <span
            :for={{{label, figure}, nth} <- Enum.with_index(@figures, 1)}
            class={["hs-spans__#{nth}", "hs-spans__figure"]}
            role="cell"
            data-label={label}
          ><%= figure.(span) || "– " <> words(span) %></span>
        <% else %>
          <span class="hs-spans__words" role="cell" title={why(span)}><%= words(span) %></span>
        <% end %>
      </div>
    </div>
    """
  end

  # The two sides a span's difference is taken of.
  defp sides(%{mode: :reinvestment}) do
    [
      {pgettext("follow-on purchase", "Kept") <> " EUR", &amount(&1, :kept)},
      {pgettext("follow-on purchase", "Switched") <> " EUR", &amount(&1, :switched)}
    ]
  end

  # Without a comparison the list has the returns already.
  defp sides(%{benchmark: nil}), do: []

  defp sides(%{benchmark: benchmark}) do
    other =
      case benchmark do
        {:rate, _rate} -> gettext("Fixed rate")
        {:security, _security} -> gettext("Benchmark")
      end

    [
      {Format.head(gettext("Security"), :percent), &return(&1, :security)},
      {Format.head(other, :percent), &return(&1, :benchmark)}
    ]
  end

  # One span's costs (§3), in EUR at the span end's rate: the fees inside the
  # difference, the sale's taxes added back, the buys' income named: each head
  # says which, so that the sides, the taxes and the difference add up by eye.
  defp costs do
    [
      {gettext("Fees, included") <> " EUR", &amount(&1, :fees_inside)},
      {gettext("Taxes, added back") <> " EUR", &amount(&1, :taxes_apart)},
      {gettext("Income, not added") <> " EUR", &amount(&1, :income_apart)}
    ]
  end

  defp return(span, side) do
    with %{^side => %{return: return}} <- span,
         do: Format.signed_percent(return),
         else: (_ -> nil)
  end

  defp amount(%{status: :complete} = span, figure),
    do: span |> Map.fetch!(figure) |> Format.money()

  defp amount(_span, _figure), do: nil

  attr(:row, :map, required: true)
  attr(:block, :map, required: true)

  # The buys the proceeds went into, each with what it took of them.
  defp buys(assigns) do
    ~H"""
    <p class="hs-buys__head"><%= gettext("Proceeds invested in") %>, <%= @block.currency_code %></p>
    <dl class="figure-facts" data-role="hindsight-buys">
      <div :for={{buy, nth} <- Enum.with_index(@block.buys)}>
        <dt><%= buy_name(buy) %> <small data-figures="words"><%= PrivacyMode.html(buy_line(buy, days_after(buy, nth, assigns), @block.currency_code)) %></small></dt>
        <dd><%= Format.money(buy.amount_taken) %></dd>
      </div>
    </dl>
    """
  end

  defp days_after(_first, 0, %{block: block}), do: block.days_to_first_buy
  defp days_after(buy, _nth, %{row: row}), do: Date.diff(buy.date, row.date)

  attr(:report, :map, required: true)
  attr(:comparison, :map, required: true)

  @doc "That the figures are price returns, and that older sales are left out."
  def legend(assigns) do
    ~H"""
    <p :if={@report.truncated} class="hint" data-role="hindsight-truncated">
      <%= ngettext(
        "The newest sale; older ones are left out.",
        "The newest %{count} sales; older ones are left out.",
        @report.limit
      ) %>
    </p>
    <p class="summary-basis hs-legend">
      <%= if @comparison.mode == :reinvestment do %><%= gettext("Per span switched − kept in EUR, both before tax") %> · <% end %><%= gettext("Price return: distributions after the sale not included") %>
    </p>
    """
  end

  attr(:switch, :boolean, default: false)

  defp info(assigns) do
    ~H"""
    <details
      class="metric-tooltip metric-tooltip--inline metric-tooltip--section"
      data-role="hindsight-info"
    >
      <summary aria-label={gettext("About this section")}>ⓘ</summary>
      <p role="tooltip"><%= for {line, index} <- Enum.with_index(move_lines()) do %><br :if={index == 1} /><br :if={index > 0} /><%= line %><% end %><%= for {line, index} <- Enum.with_index(if(@switch, do: switch_lines(), else: [])) do %><br :if={index == 0} /><br /><%= line %><% end %></p>
    </details>
    """
  end

  @doc """
  The computation basis in words, a clause each (AGENTS.md: every (a)-(c)
  metric states its basis; the payload's `computation_basis` says the same for
  the agent): of the price moves, and of the follow-on purchase where `mode`
  is that comparison.
  """
  @spec info_lines(atom()) :: [String.t()]
  def info_lines(:reinvestment), do: move_lines() ++ switch_lines()
  def info_lines(_mode), do: move_lines()

  defp move_lines do
    [
      gettext(
        "How the sold security moved after the sale: in EUR, over 1, 3 and 12 calendar months from the sale day and up to the latest close."
      ),
      gettext(
        "The start is the close of the sale day or the last one before it, at most %{days} days older; the booked sale price stands beside it and enters no figure.",
        days: WindowReturn.staleness_days()
      ),
      gettext(
        "Price return: distributions after the sale are not booked, so for a dividend payer the figure is too low."
      ),
      gettext(
        "A benchmark security is measured the same way, from the same start day to the same end day; a fixed rate compounds daily over the span's calendar days."
      ),
      gettext(
        "A span that ends after today is still running and has no figure. Where a close or an exchange rate is missing, the span stays without a figure and names the reason: never estimated."
      ),
      gettext(
        "One row per sale booking, not per FIFO lot; a sale with no matched buy counts, a delivery is not a sale."
      )
    ]
  end

  # Mode 3's three clauses (ADR-0057 §§1-3): the rule, the two sides, the
  # costs; the payload's `computation_basis.reinvestment` says the same.
  defp switch_lines do
    [
      gettext(
        "Follow-on purchase: the buys from the sale's cash account, on the sale day or up to %{days} days after it, take the proceeds in date order until they are used up; the last one counts pro rata; sales and buys on the same day share pro rata.",
        days: SaleReinvestment.window_days()
      ),
      gettext(
        "Kept: what the sold position would be worth, scaled to the part of the proceeds invested, price only. Switched: the value of the bought position; before the buy date the money counts as cash at its booked amount."
      ),
      gettext(
        "The booked fees of the sale and the buys are inside the difference. The sale's taxes are named apart and added back to the switched side, because the kept side's latent tax is just as unknown: both sides before tax. The bought position's income is named, not added."
      )
    ]
  end

  # The start close in EUR, its date where it is not the sale day, and the
  # close in its own currency where that is not EUR.
  defp start_facts(%{start: nil, start_reason: reason}),
    do: [{gettext("Start close") <> " EUR", reason_text(reason)}]

  defp start_facts(%{start: start, date: date, security: %{currency_code: currency}}) do
    name =
      if start.date == date,
        do: gettext("Start close"),
        else: gettext("Start close %{date},", date: Format.date(start.date))

    euro = [{name <> " EUR", Format.money(start.eur_value)}]

    if currency == "EUR",
      do: euro,
      else: euro ++ [{name <> " " <> currency, Format.money(start.close)}]
  end

  # What the matched buys took of the proceeds, in the cash account's
  # currency: the sum of the read's `amount_taken`.
  defp invested(block),
    do: Enum.reduce(block.buys, Decimal.new(0), &Decimal.add(&1.amount_taken, &2))

  defp no_match_text(:proceeds_taken_by_earlier_sale),
    do:
      gettext(
        "No follow-on purchases found: the buys within %{days} days were paid from an earlier sale's proceeds",
        days: SaleReinvestment.window_days()
      )

  defp no_match_text(:no_cash_account),
    do:
      gettext(
        "No follow-on purchases found: the sale has no cash account, or no proceeds booked on it"
      )

  defp no_match_text(_no_buy_within_30_days),
    do:
      gettext(
        "No follow-on purchases found: no buy from the sale's cash account within %{days} days of the sale day",
        days: SaleReinvestment.window_days()
      )

  defp buy_name(%{security: %{name: name}}), do: name
  defp buy_name(_buy), do: "–"

  # When a buy was made, and of one funded in part the whole amount.
  defp buy_line(buy, days, currency) do
    bought = "#{gettext("bought %{date}", date: Format.date(buy.date))} (#{days_text(days)})"

    if Decimal.compare(buy.share_of_buy, 1) == :lt,
      do:
        "#{bought}, " <>
          gettext("pro rata of %{amount} %{currency}",
            amount: Format.decimal(buy.cash_debit, 2),
            currency: currency
          ),
      else: bought
  end

  defp days_text(0), do: gettext("on the sale day")

  defp days_text(days),
    do: ngettext("%{count} day after the sale", "%{count} days after the sale", days)

  defp side_text(:switched), do: gettext("switched side")
  defp side_text(_kept), do: gettext("kept side")

  defp reason_text(:no_start_close), do: gettext("no start close")
  defp reason_text(:no_fx_rate), do: gettext("no exchange rate")
  defp reason_text(:no_benchmark_close), do: gettext("no benchmark close")
  defp reason_text(_no_end_close), do: gettext("no end close")

  defp reason_title(:no_start_close),
    do: gettext("No close on the sale day and none in the 7 days before")

  defp reason_title(:no_fx_rate),
    do: gettext("No stored rate to EUR for one of the two closes")

  defp reason_title(:no_benchmark_close),
    do:
      gettext(
        "The benchmark security has no close for the start or the end; the security's figure stays"
      )

  defp reason_title(_no_end_close),
    do: gettext("No close at the span's end and none in the 7 days before")

  # The spans in the read's order, each by the name its column has.
  defp span_heads do
    Enum.zip(SaleHindsight.span_labels(), [
      gettext("1M"),
      gettext("3M"),
      gettext("12M"),
      gettext("To date")
    ])
  end

  defp mode_label(:none), do: pgettext("hindsight comparison", "None")
  defp mode_label(:rate), do: gettext("Fixed rate")
  defp mode_label(:security), do: gettext("Security")
  defp mode_label(:reinvestment), do: gettext("Follow-on purchase")

  # What a span reads, and its unit: the difference of two returns is in
  # percentage points, because „−125,4 %“ read as a loss of more than everything.
  # The chooser names the security, so this does not.
  defp measure(%{mode: :reinvestment}), do: gettext("Difference switched − kept, in EUR")

  defp measure(%{benchmark: {:rate, rate}}),
    do: gettext("Difference to %{rate} p.a.", rate: rate_text(rate))

  defp measure(%{benchmark: {:security, _security}}), do: gettext("Difference to the benchmark")
  defp measure(_none), do: gettext("The security's price move")

  defp unit(%{mode: :reinvestment}), do: "EUR"
  defp unit(%{benchmark: nil}), do: :percent
  defp unit(_compared), do: :points

  # A rate is a percentage and stays in the privacy mode (P1).
  defp rate_text(rate),
    do: Format.in_percent(Format.plain_decimal(Decimal.mult(rate, 100), 2))
end
