defmodule PortfolixirWeb.Dashboard.DipsTable do
  @moduledoc """
  The table that lays several falls of the crash benchmark side by side
  (ADR-0058, amendment of 2027-01-01, J3 to J5; board
  `ux-design-2027-01-01-sprint44/01` ①): the benchmark's own row first, then
  a row per security, a column per fall, the newest first, and last a count
  of the finished falls in which the security did better than the benchmark.

  It draws one answer of `Portfolixir.Crashes.comparison/2` and computes
  nothing: a cell is the answer's figure, the rows stand in the answer's
  order, and a head that is pressed names the order the next answer shall have
  (`order/2`). „Gefallen“ (`"fall"`) draws each cell's `return` and the count
  `fell_less`, „Erholt“ (`"recovery"`) its `rise` over the days until it was
  back and the count `back_first`.

  **A cell's shade** follows its figure in six steps, so the eye finds the
  deep falls before it reads them; the figure always stands in the cell, so no
  shade speaks alone. A step is five points wide up to 20 %, the fifth ends at
  30 % and the last has no end: a fall of a third and one of a half are both
  deep, and the figure says which. The unit stands once, under the names'
  head („Rendite %“, „Anstieg %“). The shades are tokens per theme
  (`--heat-1` to `--heat-6`, app.css) and keep the figure at 4.5:1.

  **A cell without a figure** says why in a word („zu jung“, „läuft“), whole
  in its tooltip.

  **On a phone** three falls are a page under one head (Sprint 46 P8;
  ADR-0062's third amendment of 2027-01-01): a name on a line of its own, its
  three figures and its count under it. A table of more falls has a second
  page, which „Neuere · Ältere“ and a swipe turn to; the stylesheet alone
  decides where the pages apply, and the press stays in the browser.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Phoenix.LiveView.JS
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.SecurityNames

  # The shade's steps: a figure up to the first bound takes step 1, one above
  # the last step 6.
  @bounds Enum.map(~w(0.05 0.1 0.15 0.2 0.3), &Decimal.new/1)

  # The falls a phone draws at a time.
  @page 3

  @typedoc "What a head sorts by: the name, the count, or a fall's figure or days."
  @type sort :: :name | :count | {String.t(), :figure | :days}

  @doc "The order of the comparison's read that `sort` names in the view `mode`."
  @spec order(sort(), String.t()) :: String.t()
  def order(:name, _mode), do: "name"
  def order(:count, "recovery"), do: "back_first"
  def order(:count, _fall), do: "fell_less"
  def order({key, :days}, "recovery"), do: "days_back:" <> key
  def order({key, _figure}, "recovery"), do: "rise:" <> key
  def order({key, _figure}, _fall), do: "return:" <> key

  @doc """
  The sort after the head `by` (`"name"`, `"count"` or a fall's key) of the
  drawn answer `read` was pressed; `nil` for a head it does not have. A fall's
  head in „Erholt“ carries two figures: the first press sorts by the rise, the
  next by the days until back.
  """
  @spec pressed(term(), map()) :: sort() | nil
  def pressed("name", _read), do: :name
  def pressed("count", _read), do: :count

  def pressed(key, %{order: order, windows: windows}) do
    cond do
      not Enum.any?(windows, &(&1.key == key)) -> nil
      order == "rise:" <> key -> {key, :days}
      true -> {key, :figure}
    end
  end

  attr(:id, :string, required: true)
  attr(:read, :map, required: true, doc: "an answer of `Portfolixir.Crashes.comparison/2`")
  attr(:mode, :string, required: true, doc: "fall or recovery")

  attr(:falls, :any,
    required: true,
    doc: "how many of the answer's falls are drawn; `:all` in a region that scrolls sideways"
  )

  attr(:item, :string, default: nil, doc: "whose heads they are, sent with a press")
  attr(:target, :any, default: nil)

  # Every fall: the names stay while the falls scroll under them, and the heads
  # while the rows do, which a table of more than ten rows does in its region.
  # The region takes the focus, so the arrow keys scroll it, and its name says
  # that it does.
  def table(%{falls: :all} = assigns) do
    ~H"""
    <div
      class={["dips-scroll", length(@read.rows) > 10 && "is-long"]}
      data-role="dips-scroll"
      role="region"
      tabindex="0"
      aria-label={gettext("Comparison of the falls, scrollable")}
    >
      <.sheet id={@id} read={@read} mode={@mode} falls={length(@read.windows)} item={@item} target={@target} />
    </div>
    """
  end

  def table(assigns) do
    assigns = assign(assigns, :paged, min(length(assigns.read.windows), assigns.falls) > @page)

    ~H"""
    <div :if={@paged} id={@id <> "-pages"} class="dips-pages" data-role="dips-pages" data-page="1" phx-hook="PageSwipe">
      <div class="segmented-control widget-switch dips-pager" role="group" aria-label={gettext("Falls")} data-role="dips-pager">
        <button
          :for={{page, label} <- pages()}
          type="button"
          id={"#{@id}-page-#{page}"}
          class={["segmented-control__option", page == 1 && "is-active"]}
          phx-click={turn(@id, page)}
          aria-pressed={to_string(page == 1)}
        ><%= label %></button>
      </div>
      <.sheet id={@id} read={@read} mode={@mode} falls={@falls} item={@item} target={@target} />
    </div>
    <.sheet :if={not @paged} id={@id} read={@read} mode={@mode} falls={@falls} item={@item} target={@target} />
    """
  end

  defp pages, do: [{1, pgettext("dips", "Newer")}, {2, pgettext("dips", "Older")}]

  # Which page is turned to is the browser's, and stays when the table is drawn
  # anew.
  defp turn(id, page) do
    for {other, _label} <- pages(),
        reduce: JS.set_attribute({"data-page", "#{page}"}, to: "##{id}-pages") do
      js ->
        button = "##{id}-page-#{other}"
        js = JS.set_attribute(js, {"aria-pressed", to_string(other == page)}, to: button)

        if other == page,
          do: JS.add_class(js, "is-active", to: button),
          else: JS.remove_class(js, "is-active", to: button)
    end
  end

  attr(:id, :string, required: true)
  attr(:read, :map, required: true)
  attr(:mode, :string, required: true)
  attr(:falls, :integer, required: true)
  attr(:item, :string, required: true)
  attr(:target, :any, required: true)

  defp sheet(assigns) do
    windows = Enum.take(assigns.read.windows, assigns.falls)
    keys = Enum.map(windows, & &1.key)

    assigns =
      assign(assigns,
        windows: windows,
        many: length(windows) > @page,
        pages: keys |> Enum.with_index() |> Map.new(fn {key, n} -> {key, div(n, @page) + 1} end),
        by_key: Map.new(windows, &{&1.key, &1}),
        sorted: sorted(assigns.read.order),
        reference: assigns.read.reference && drawn(assigns.read.reference.cells, keys),
        rows: assigns.read.rows |> told_apart() |> Enum.map(&%{&1 | cells: drawn(&1.cells, keys)})
      )

    ~H"""
    <table id={@id} class={["dips-table", "is-" <> @mode, @many && "is-many"]} data-role="dips-table">
      <thead>
        <tr>
          <.head by="name" sorted={@sorted} item={@item} target={@target} class="dips-table__name" title={gettext("Sort by name")}>
            <%= gettext("Security") %>
            <:sub><%= figures_label(@mode) %></:sub>
          </.head>
          <.head
            :for={window <- @windows}
            by={window.key}
            sorted={@sorted}
            item={@item}
            target={@target}
            class="dips-table__fall"
            title={fall_title(window, @mode, @sorted)}
            data-key={window.key}
            data-page-of={@pages[window.key]}
          >
            <bdi data-name-slot><%= fall_name(window) %></bdi>
            <:sub><%= fall_when(window, @mode) %></:sub>
          </.head>
          <.head by="count" sorted={@sorted} item={@item} target={@target} class="dips-table__count" title={count_title(@mode, length(@read.windows))}>
            <%= count_label(@mode) %>
            <:sub><%= ngettext("newest %{count}", "newest %{count}", length(@read.windows)) %></:sub>
          </.head>
        </tr>
      </thead>
      <tbody>
        <tr :if={@reference} class="is-reference" data-role="dips-reference">
          <th scope="row" class="dips-table__name">
            <span class="dips-table__tagged">
              <bdi title={@read.benchmark.name} data-name-slot><%= @read.benchmark.name %></bdi>
              <small><%= pgettext("dips", "(benchmark)") %></small>
            </span>
          </th>
          <.cell :for={cell <- @reference} cell={cell} mode={@mode} window={@by_key[cell.key]} data-page-of={@pages[cell.key]} />
          <td class="dips-table__count" data-role="dips-count">—</td>
        </tr>
        <tr :for={row <- @rows} data-role="dips-row" data-security-id={row.security.id}>
          <th scope="row" class="dips-table__name">
            <bdi :if={is_nil(row.twin_id)} title={row.security.name} data-name-slot><%= row.security.name %></bdi>
            <span :if={row.twin_id} class="dips-table__tagged">
              <bdi title={row.security.name} data-name-slot><%= row.security.name %></bdi>
              <small><SecurityNames.twin_id tag={row.twin_id} /></small>
            </span>
          </th>
          <.cell
            :for={cell <- row.cells}
            cell={cell}
            mode={@mode}
            window={@by_key[cell.key]}
            since={row.first_close_on}
            data-page-of={@pages[cell.key]}
          />
          <td class="dips-table__count" data-role="dips-count"><%= count(row, @mode) %></td>
        </tr>
      </tbody>
    </table>
    """
  end

  defp drawn(cells, keys), do: Enum.filter(cells, &(&1.key in keys))

  # UAT-13's rule, as every table: two rows whose names read the same carry
  # what tells them apart.
  defp told_apart(rows) do
    rows
    |> Enum.map(
      &Map.merge(&1, %{
        security_id: &1.security.id,
        isin: &1.security.isin,
        wkn: Map.get(&1.security, :wkn)
      })
    )
    |> SecurityNames.put_twin_ids(& &1.security.name)
  end

  # -- a head ------------------------------------------------------------------

  attr(:by, :string, required: true)
  attr(:sorted, :any, required: true)
  attr(:item, :any, required: true)
  attr(:target, :any, required: true)
  attr(:class, :any, required: true)
  attr(:title, :string, required: true)
  attr(:rest, :global)
  slot(:inner_block, required: true)
  slot(:sub)

  # A column's head, a button that asks for the rows in its order. Every order
  # has one direction (the deepest count, the highest figure, the fewest days
  # first), which `aria-sort` names and the mark draws.
  defp head(assigns) do
    assigns = assign(assigns, :direction, direction(assigns.sorted, assigns.by))

    ~H"""
    <th scope="col" class={@class} aria-sort={@direction} data-role="dips-head" {@rest}>
      <button
        type="button"
        class="table-sort dips-sort"
        phx-click="dips_sort"
        phx-target={@target}
        phx-value-item={@item}
        phx-value-by={@by}
        title={@title}
      >
        <span class="dips-sort__label"><%= render_slot(@inner_block) %></span>
        <small :if={@sub != [] or @direction}><%= render_slot(@sub) %><span :if={@direction} class="dips-sort__mark" aria-hidden="true"><%= if @direction == "ascending", do: "↑", else: "↓" %></span></small>
      </button>
    </th>
    """
  end

  # What the cells say, with the unit they leave out, once under the names'
  # head (DESIGN.md → Figures: one set of rules, item 3).
  defp figures_label("recovery"), do: Format.head(gettext("Rise"), :percent)
  defp figures_label(_fall), do: Format.head(gettext("Return"), :percent)

  # The column the answer is sorted by and its direction.
  defp sorted("name"), do: {"name", "ascending"}
  defp sorted("days_back:" <> key), do: {key, "ascending"}
  defp sorted("return:" <> key), do: {key, "descending"}
  defp sorted("rise:" <> key), do: {key, "descending"}
  defp sorted(_share), do: {"count", "descending"}

  defp direction({by, direction}, by), do: direction
  defp direction(_sorted, _by), do: nil

  @doc "What a screen reader hears after a head was pressed: the order the rows now have."
  @spec announcement(map()) :: String.t()
  def announcement(%{order: order, windows: windows}) do
    fall = fn key ->
      case Enum.find(windows, &(&1.key == key)) do
        nil -> ""
        window -> fall_name(window)
      end
    end

    case order do
      "name" ->
        gettext("Sorted by name.")

      "fell_less" ->
        gettext("Sorted by “Fell less”, the most often first.")

      "back_first" ->
        gettext("Sorted by “Back first”, the most often first.")

      "return:" <> key ->
        gettext("Sorted by %{fall}, the highest return first.", fall: fall.(key))

      "rise:" <> key ->
        gettext("Sorted by %{fall}, the highest rise first.", fall: fall.(key))

      "days_back:" <> key ->
        gettext("Sorted by %{fall}, the fewest days until back first.", fall: fall.(key))
    end
  end

  # -- a fall's words ----------------------------------------------------------

  defp fall_name(%{name: name}) when is_binary(name), do: name
  defp fall_name(window), do: gettext("from %{month}", month: Format.month(window.start))

  # Under the name: the month of the low, or that the figures below can still
  # move, because the fall runs or its three months are not over.
  defp fall_when(%{provisional: true}, _mode), do: pgettext("dips", "running")
  defp fall_when(%{rise_provisional: true}, "recovery"), do: gettext("to date")
  defp fall_when(window, _mode), do: Format.month(window.trough)

  defp fall_title(window, mode, sorted) do
    [
      fall_words(window),
      mode == "recovery" && span_words(window),
      sort_words(window, mode, sorted)
    ]
    |> Enum.filter(& &1)
    |> Enum.join(". ")
  end

  @doc "A fall in words: its name, its depth, and the days of its high, its low and its recovery."
  @spec fall_words(map()) :: String.t()
  def fall_words(window) do
    named =
      [fall_name(window), depth_word(window.depth)] |> Enum.reject(&is_nil/1) |> Enum.join(", ")

    days =
      cond do
        window.provisional ->
          gettext("high %{high}, low so far %{low}, running",
            high: Format.date(window.start),
            low: Format.date(window.trough)
          )

        window.recovered_on ->
          gettext("high %{high}, low %{low}, back %{back}",
            high: Format.date(window.start),
            low: Format.date(window.trough),
            back: Format.date(window.recovered_on)
          )

        true ->
          gettext("high %{high}, low %{low}",
            high: Format.date(window.start),
            low: Format.date(window.trough)
          )
      end

    named <> ": " <> days
  end

  defp depth_word(:dip), do: pgettext("crash depth", "Dip")
  defp depth_word(:crash), do: pgettext("crash depth", "Crash")
  defp depth_word(_none), do: nil

  defp span_words(%{rise_provisional: true, completes_on: %Date{} = date}),
    do: gettext("measured to today, complete on %{date}", date: Format.date(date))

  defp span_words(%{rise_provisional: true}), do: gettext("measured to today")

  defp span_words(window),
    do: gettext("measured to %{date}", date: Format.date(window.measured_to))

  defp sort_words(%{key: key}, "recovery", {key, "descending"}),
    do: gettext("Sorted by the rise; press again for the days until back")

  defp sort_words(%{key: key}, "recovery", {key, _ascending}),
    do: gettext("Sorted by the days until back; press again for the rise")

  defp sort_words(_window, "recovery", _sorted), do: gettext("Sort by the rise")
  defp sort_words(_window, _fall, _sorted), do: gettext("Sort by the return, the highest first")

  # -- the count ---------------------------------------------------------------

  defp count_label("recovery"), do: gettext("Back first")
  defp count_label(_fall), do: gettext("Fell less")

  defp count_title("recovery", falls) do
    ngettext(
      "In how many finished falls, of the newest %{count}, the security was back at its old price before the benchmark. A running fall is not counted",
      "In how many finished falls, of the newest %{count}, the security was back at its old price before the benchmark. A running fall is not counted",
      falls
    )
  end

  defp count_title(_fall, falls) do
    ngettext(
      "In how many finished falls, of the newest %{count}, the security fell less than the benchmark. A running fall is not counted",
      "In how many finished falls, of the newest %{count}, the security fell less than the benchmark. A running fall is not counted",
      falls
    )
  end

  defp count(row, "recovery"), do: of(row.back_first)
  defp count(row, _fall), do: of(row.fell_less)

  defp of(%{n: 0}), do: "—"
  defp of(%{count: count, n: n}), do: gettext("%{met} of %{n}", met: count, n: n)

  # -- a cell ------------------------------------------------------------------
  # Its `data-label` has the unit its figure leaves out: a percentage, which the
  # privacy mode shows, not an amount.

  attr(:cell, :map, required: true)
  attr(:mode, :string, required: true)
  attr(:window, :map, required: true)
  attr(:since, :any, default: nil, doc: "the day of the security's first close")
  attr(:rest, :global)

  defp cell(%{mode: "recovery", cell: %{rise: %Decimal{}}} = assigns) do
    ~H"""
    <td class="dips-cell" data-role="dips-cell" data-label={figures_label(@mode)} data-step={step(@cell.rise)} {@rest}>
      <span><%= percent(@cell.rise) %></span>
      <small :if={@cell.days_back}><span aria-hidden="true"><%= ngettext("%{count} day", "%{count} days", @cell.days_back) %></span><span class="visually-hidden"><%= ngettext(
        "back after %{count} day",
        "back after %{count} days",
        @cell.days_back
      ) %></span></small>
      <small :if={is_nil(@cell.days_back)}><%= gettext("not yet") %></small>
    </td>
    """
  end

  defp cell(%{mode: "fall", cell: %{return: %Decimal{}}} = assigns) do
    ~H"""
    <td class="dips-cell" data-role="dips-cell" data-label={figures_label(@mode)} data-step={step(@cell.return)} {@rest}><%= percent(@cell.return) %></td>
    """
  end

  defp cell(assigns) do
    {word, whole} =
      assigns.mode
      |> reason(assigns.cell, assigns.window, assigns.since)
      |> missing(assigns.window, assigns.mode)

    assigns = assign(assigns, word: word, whole: whole)

    ~H"""
    <td class="dips-cell is-missing" data-role="dips-cell" title={@whole} {@rest}><span class="dips-cell__word"><%= @word %></span></td>
    """
  end

  # A figure without a start: the security's closes begin later, and it is too
  # young; or it was priced before and has no close at the high, or, for a
  # rise, which starts at its own low, none between the high and the low.
  defp reason(mode, cell, window, since) do
    reason = if mode == "recovery", do: cell.rise_reason, else: cell.return_reason

    cond do
      reason != "no_close_at_start" -> reason
      since && Date.compare(since, window.start) == :gt -> "too_young"
      cell.return_reason == "no_close_at_start" -> reason
      true -> "no_close_between"
    end
  end

  # Why a cell has no figure: a word for it and the whole reason. A rise is
  # measured to the end of its three months, a return to the fall's low.
  defp missing("no_close_between", _window, _mode),
    do: {gettext("no price"), gettext("No close between the high and the low")}

  defp missing("too_young", window, _mode) do
    date = Format.date(window.start)
    {gettext("too young"), gettext("Its closes start after the high on %{date}", date: date)}
  end

  defp missing("no_close_at_start", window, _mode) do
    date = Format.date(window.start)

    {gettext("no price"),
     gettext("No close in the seven days up to the high on %{date}", date: date)}
  end

  defp missing("no_fx_rate", _window, _mode),
    do: {gettext("no EUR price"), gettext("No exchange rate to EUR is stored for these days")}

  defp missing(_no_end, %{provisional: true}, _mode) do
    {pgettext("dips", "running"),
     gettext("The fall is running, and no close stands for its last day yet")}
  end

  defp missing(_no_end, window, "recovery") do
    date = Format.date(window.measured_to)
    {gettext("no price"), gettext("No close in the seven days up to %{date}", date: date)}
  end

  defp missing(_no_end, window, _fall) do
    date = Format.date(window.trough)

    {gettext("no price"),
     gettext("No close in the seven days up to the low on %{date}", date: date)}
  end

  @doc false
  # The shade of a figure as displayed, so that two that read the same have the
  # same one: its sign and its step, none at 0.
  def step(%Decimal{} = figure) do
    case Format.displayed_percent_sign(figure) do
      :negative -> "fall-#{depth(figure)}"
      :positive -> "rise-#{depth(figure)}"
      _zero -> nil
    end
  end

  defp depth(figure) do
    size = figure |> Decimal.round(3) |> Decimal.abs()
    Enum.count(@bounds, &(Decimal.compare(size, &1) == :gt)) + 1
  end

  defp percent(%Decimal{} = value), do: Format.signed_percent(value)
end
