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
    * `key_figures/1`: a figure under its label, two to four abreast.
    * `entries/1`: a list whose entries have several figures: a table, or on a
      phone a name and one figure that opens the others. What its columns have
      no room for is the entry's detail, mostly `facts/1`.
    * `target_bar/1` with `target_scale/1`: a value against its target or limit.

  Each asks the width of the place it stands in, never the window's, so it
  reads the same in a narrow tile of a wide dashboard as on a phone.
  """
  use Phoenix.Component
  use Gettext, backend: PortfolixirWeb.Gettext

  alias Phoenix.LiveView.JS
  alias PortfolixirWeb.AppShell
  alias PortfolixirWeb.Format
  alias PortfolixirWeb.PrivacyMode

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

  attr(:label, :string, required: true, doc: "what the figures are of, for a screen reader")
  attr(:rest, :global)

  slot :figure, required: true, doc: "the figure as it is drawn" do
    attr(:label, :string, required: true)
    attr(:line, :any, doc: "a line under it: what it is against, since when")
    attr(:tone, :atom, doc: "`Format.displayed_sign/2`'s answer, which colours it")
    attr(:role, :string, doc: "the `data-role` of the figure with its label and line")

    attr(:mark, :string,
      doc: "the class that colours the swatch before its label: the bars of a chart beside it"
    )
  end

  @doc """
  Key figures: each under its label, in two, three or four equal columns by
  the width of the place and the number of figures, never one alone in a
  line; in a small tile they are rows, the label left and the figure right. A
  figure is never cut: a column grows with its figure, the label wraps. Up to
  six; more of them are a list (`entries/1`).
  """
  def key_figures(assigns) do
    {narrow, wide} = columns(length(assigns.figure))
    assigns = assign(assigns, narrow: narrow, wide: wide)

    ~H"""
    <div class="figure-grid" {@rest}>
      <dl class="figure-grid__cells" aria-label={@label} data-narrow={@narrow} data-wide={@wide}>
        <div :for={figure <- @figure} class="figure-grid__cell" data-role={figure[:role]}>
          <dt><span :if={figure[:mark]} class={["chart-key", figure.mark]} aria-hidden="true"></span><%= figure.label %></dt>
          <dd class={tone_class(figure[:tone])} data-figure><%= render_slot(figure) %></dd>
          <dd :if={figure[:line]} class="figure-grid__line"><%= figure.line %></dd>
        </div>
      </dl>
    </div>
    """
  end

  # How many columns a phone's tile and a wide one draw. Up to six, no line
  # holds one figure alone.
  defp columns(4), do: {2, 4}
  defp columns(count) when count <= 6, do: {min(count, 3), min(count, 3)}
  defp columns(_more), do: {2, 4}

  attr(:id, :string, required: true)
  attr(:label, :string, required: true, doc: "what is listed, for a screen reader")
  attr(:name_label, :string, required: true, doc: "the head over the names: „Position“")
  attr(:entries, :list, required: true)
  attr(:entry_id, :any, required: true, doc: "an entry to an id that stays its own over a sort")
  attr(:name, :any, required: true, doc: "an entry to its name, a text")
  attr(:href, :any, default: nil, doc: "an entry to the address its name leads to, or nil")

  attr(:open_label, :string,
    default: nil,
    doc: "the words of that link in an opened entry: „Wertpapier öffnen“"
  )

  attr(:lines, :list,
    default: [],
    doc:
      "figures of no entry, under `lines_label` and before the sum: each has the leading one only"
  )

  attr(:lines_label, :string, default: nil)
  attr(:sum, :any, default: nil, doc: "a last entry that adds the others up, drawn as the foot")

  attr(:table_from, :integer,
    default: 600,
    doc:
      "the tile's width from which it is a table: more for the columns 600 px do not hold, 0 for " <>
        "a table at every width, which few and short figures allow"
  )

  attr(:press, :any,
    default: nil,
    doc:
      "with `table_from` 0: an entry to the attributes of the button its name is, or nil for a text"
  )

  attr(:strong, :any, default: nil, doc: "an entry to whether it adds up others of the list")
  attr(:entry_attrs, :any, default: nil, doc: "an entry to the attributes of its row, a map")

  attr(:rest, :global)

  slot(:mark, doc: "what stands before an entry's name: a swatch")
  slot(:tag, doc: "what tells a name from its twins, after it and never cut")

  slot :column, required: true, doc: "an entry's figure as it is drawn" do
    attr(:label, :string, required: true, doc: "the column's head with its unit: „Wert EUR“")
    attr(:lead, :boolean, doc: "the one figure a phone shows: the one the list is sorted by")
    attr(:tone, :any, doc: "an entry to `Format.displayed_sign/2`'s answer, which colours it")
    attr(:wide, :boolean, doc: "drawn from 564 px only: what a narrow place does without")
    attr(:role, :string, doc: "its cells' `data-role`")
  end

  slot :note, doc: "words under an entry, open or not: a warning, a claim, where it lies" do
    attr(:given, :any, doc: "an entry to whether it has this note")
  end

  slot :detail,
    doc: "what stands in an opened entry alone, at every width: `facts/1`, a small table" do
    attr(:given, :any, doc: "an entry to whether it has this detail")
  end

  @doc """
  A list whose entries have several figures (the amendment's point 3; board
  03): from a place of 564 px (a tile of 600) a table with the units in its
  head; under it each entry is its name and the `lead` figure, and a press on
  it opens the others in place, each named at the left with its figure at the
  right edge, an amount of `whole_amount/1` to the cent.

  One table in both forms, so no figure stands twice, and a screen reader
  reads each with its column's name. Which entries are open is the page's: a
  button's `aria-expanded`, which LiveView keeps when it draws the list anew,
  as long as `entry_id` names the same entry. Nothing is sent or stored.

  A list with more figures than a table of 564 px holds has a `detail`: then an
  entry opens in the table too, by its name, and its link stands at the
  detail's end; one the detail is not `given` for has nothing to open there.
  What an operator must not miss is no detail but a `note`.

  A figure of no entry (`lines`) has its `note` as an entry has; in the table
  the note stands in the columns the line has no figure for.

  A name too long for its line ends in an ellipsis, whole in its tooltip and
  in the opened entry; a figure never does.

  With a `table_from` of 0 it is the table at every width: the legend of a bar,
  a stack or a ring, whose two or three short figures a phone holds beside the
  name (board 01). Its names may be buttons (`press`), which a finger finds in
  the whole line; a column marked `wide` joins from 564 px.
  """
  def entries(assigns) do
    lead = Enum.find(assigns.column, hd(assigns.column), & &1[:lead])

    assigns =
      assign(assigns,
        lead: lead,
        columns: Enum.map(assigns.column, &{&1, &1 == lead}),
        folds: assigns.table_from > 0
      )

    ~H"""
    <div
      id={@id}
      class={["entries", !@folds && "entries--table"]}
      data-role="entries"
      style={"#{column_counts(@column)}; --entries-table-from: #{@table_from}"}
      {@rest}
    >
      <%!-- The head of a phone's list. Each cell of an entry says its own
           column's name to a screen reader, so this one is for the eye. --%>
      <div :if={@folds} class="entries__head" data-role="entries-head" aria-hidden="true">
        <span><%= @name_label %></span><span><%= @lead.label %></span>
      </div>
      <%!-- The roles are the elements' own. They are written out because the
           styles lay the table's parts out as grids, and a browser may take
           their meaning from that. --%>
      <table role="table" aria-label={@label}>
        <thead role="rowgroup">
          <tr role="row">
            <th role="columnheader" scope="col"><%= @name_label %></th>
            <th :for={column <- @column} role="columnheader" scope="col" class="num" data-wide={column[:wide]}><%= column.label %></th>
          </tr>
        </thead>
        <tbody role="rowgroup">
          <.entry
            :for={entry <- @entries}
            id={"#{@id}-#{@entry_id.(entry)}"}
            entry={entry}
            name={@name.(entry)}
            href={@href && @href.(entry)}
            open_label={@open_label}
            mark={@mark}
            tag={@tag}
            columns={@columns}
            note={@note}
            detail={@detail}
            folds={@folds}
            press={@press && @press.(entry)}
            strong={@strong && @strong.(entry)}
            attrs={(@entry_attrs && @entry_attrs.(entry)) || %{}}
          />
        </tbody>
        <tbody :if={@lines != []} role="rowgroup" class="entries__lines">
          <tr role="row" class="entries__group">
            <th role="rowheader" scope="rowgroup" colspan={length(@columns) + 1}><%= @lines_label %></th>
          </tr>
          <.entry
            :for={line <- @lines}
            id={"#{@id}-#{@entry_id.(line)}"}
            entry={line}
            name={@name.(line)}
            columns={@columns}
            note={@note}
            lead_only
            attrs={(@entry_attrs && @entry_attrs.(line)) || %{}}
          />
        </tbody>
        <tfoot :if={@sum} role="rowgroup">
          <.entry
            id={"#{@id}-#{@entry_id.(@sum)}"}
            entry={@sum}
            name={@name.(@sum)}
            columns={@columns}
            folds={@folds}
            attrs={(@entry_attrs && @entry_attrs.(@sum)) || %{}}
          />
        </tfoot>
      </table>
    </div>
    """
  end

  # How many figures an entry has, for the styles' grid: with the columns a
  # narrow place does without, and where there are any, without them.
  defp column_counts(columns) do
    case Enum.count(columns, & &1[:wide]) do
      0 ->
        "--entries-columns: #{length(columns)}"

      wide ->
        "--entries-columns: #{length(columns)}; --entries-narrow-columns: #{length(columns) - wide}"
    end
  end

  # What a table's columns take at its 13 px in DejaVu Sans, the wider of the
  # page's two fonts, in px: a name of 8 em with a tile's inset, the gap before
  # a column, a glyph, how much wider a sum's are, and the privacy mode's bar
  # (`.pf-mask`, 4.4 em).
  @name_and_inset 142
  @gap 16
  @digit 8.3
  @separator 4.2
  @sign 11
  @capital 9.6
  @letter 8
  @strong 1.11
  @hidden 58

  @doc """
  The width of the tile from which a list whose columns take `widths` is a
  table (`table_from` of `entries/1`): 600, or what they need beside a name.
  """
  @spec table_from([number()]) :: pos_integer()
  def table_from(widths) do
    widths |> Enum.reduce(@name_and_inset, &(&1 + &2 + @gap)) |> ceil() |> max(600)
  end

  @doc """
  What `value` takes in a list's table with `places` decimals, `nil` for those
  it has: with its minus, with a plus where `signed: true`, in a sum's weight
  where `strong: true`; 0 for a missing one. In the privacy mode an amount is as wide
  as the bar that hides it, whatever it is, so the list's width tells none; a
  ratio is shown there and keeps its own with `plain: true`.
  """
  @spec figure_width(Decimal.t() | nil, non_neg_integer() | nil, keyword()) :: number()
  def figure_width(value, places, opts \\ [])

  def figure_width(%Decimal{} = value, places, opts) do
    if PrivacyMode.on?() and not Keyword.get(opts, :plain, false),
      do: @hidden,
      else: shown_width(value, places, opts)
  end

  def figure_width(nil, _places, _opts), do: 0

  defp shown_width(value, places, opts) do
    rounded = if places, do: Decimal.round(value, places), else: Decimal.normalize(value)

    [whole | decimals] =
      rounded |> Decimal.abs() |> Decimal.to_string(:normal) |> String.split(".")

    thousands = div(String.length(whole) - 1, 3)
    digits = String.length(whole) + String.length(Enum.join(decimals))

    width =
      digits * @digit + (thousands + length(decimals)) * @separator +
        if(opts[:signed] || Decimal.negative?(rounded), do: @sign, else: 0)

    if opts[:strong], do: width * @strong, else: width
  end

  @doc "What the longest word of `text`, a head or a code, takes in a list's table."
  @spec words_width(String.t() | nil) :: number()
  def words_width(nil), do: 0

  def words_width(text) do
    text
    |> String.split()
    |> Enum.map(fn word -> word |> String.graphemes() |> Enum.reduce(0, &(glyph(&1) + &2)) end)
    |> Enum.max(fn -> 0 end)
  end

  defp glyph(glyph) do
    cond do
      glyph =~ ~r/^\d$/ -> @digit
      glyph =~ ~r/^\p{Lu}$/u -> @capital
      true -> @letter
    end
  end

  attr(:id, :string, required: true)
  attr(:entry, :any, required: true)
  attr(:name, :string, required: true)
  attr(:href, :any, default: nil)
  attr(:open_label, :any, default: nil)
  attr(:mark, :list, default: [], doc: "the list's slot, as the next four")
  attr(:tag, :list, default: [])
  attr(:columns, :list, required: true, doc: "`{column, whether it leads}` in order")
  attr(:note, :list, default: [])
  attr(:detail, :list, default: [])
  attr(:lead_only, :boolean, default: false, doc: "whether it has no figure but the leading one")

  attr(:folds, :boolean,
    default: true,
    doc: "whether a narrow place has its other figures closed"
  )

  attr(:press, :any, default: nil, doc: "the attributes of the button its name is")
  attr(:strong, :boolean, default: false)
  attr(:attrs, :map, default: %{})

  defp entry(assigns) do
    [notes, detail] =
      for slots <- [assigns.note, assigns.detail],
          do: Enum.filter(slots, &(is_nil(&1[:given]) or &1.given.(assigns.entry)))

    opens =
      not assigns.lead_only and
        ((assigns.folds and length(assigns.columns) > 1) or detail != [])

    # The columns after the leading one, which a figure of no entry leaves to
    # the words about it.
    after_lead = assigns.columns |> Enum.drop_while(fn {_column, lead} -> !lead end) |> length()
    beside = if assigns.lead_only and notes != [] and after_lead > 1, do: after_lead - 1

    assigns = assign(assigns, opens: opens, notes: notes, detail: detail, beside: beside)

    ~H"""
    <tr id={@id} role="row" class={@strong && "is-strong"} data-detailed={@detail != []} {Map.merge(%{"data-role" => "entry"}, @attrs)}>
      <th role="rowheader" scope="row" title={@name}>
        <%!-- The name stands twice and is drawn once: as the button that
             opens the entry, and as the table's text or link. --%>
        <button
          :if={@opens}
          type="button"
          id={@id <> "-open"}
          class="entries__toggle"
          aria-expanded="false"
          phx-click={JS.toggle_attribute({"aria-expanded", "true", "false"})}
        >
          <span class="entries__name">{render_slot(@mark, @entry)}<span data-name-slot><%= @name %></span>{render_slot(@tag, @entry)}<AppShell.icon name={:chevron_right} size={12} class="entries__chevron" /></span>
        </button>
        <.link :if={@href} navigate={@href} class={["entries__name", @opens && "entries__plain"]}>{render_slot(@mark, @entry)}<span data-name-slot><%= @name %></span>{render_slot(@tag, @entry)}</.link>
        <button :if={@press} type="button" class="entries__name entries__press" {@press}>{render_slot(@mark, @entry)}<span data-name-slot><%= @name %></span>{render_slot(@tag, @entry)}<AppShell.icon name={:chevron_right} size={12} class="entries__chevron" /></button>
        <span :if={!@href && !@press} class={["entries__name", @opens && "entries__plain"]}>{render_slot(@mark, @entry)}<span data-name-slot><%= @name %></span>{render_slot(@tag, @entry)}</span>
      </th>
      <%= for {column, lead} <- @columns do %>
        <td :if={@lead_only and not lead and !@beside} role="cell" class="num" data-none>—</td>
        <td
          :if={lead or not @lead_only}
          role="cell"
          class={["num", column[:tone] && tone_class(column.tone.(@entry))]}
          data-label={column.label}
          data-role={column[:role]}
          data-wide={column[:wide]}
          data-lead={lead}
        ><%= render_slot(column, @entry) %></td>
      <% end %>
      <td
        :if={@notes != []}
        role="cell"
        class={["entries__note", @beside && "entries__note--beside"]}
        colspan={@beside}
        style={@beside && "--entries-beside: #{@beside}"}
      ><div :for={note <- @notes}><%= render_slot(note, @entry) %></div></td>
      <td :if={@detail != []} role="cell" class="entries__detail"><%= render_slot(@detail, @entry) %></td>
      <td :if={@href && @opens} role="cell" class="entries__link">
        <.link navigate={@href} class="link-button"><%= @open_label || gettext("Open") %></.link>
      </td>
    </tr>
    """
  end

  attr(:rest, :global)

  slot :fact, required: true, doc: "the figure as it is drawn" do
    attr(:label, :string, required: true, doc: "its name with its unit: „Gebühren EUR“")
    attr(:tone, :any, doc: "`Format.displayed_sign/2`'s answer, which colours it")
  end

  @doc """
  Figures by name, one under the other, the name left and the figure right:
  an opened entry's detail, drawn as the columns a phone lists there. Amounts
  are to the cent (`Format.money/1`).
  """
  def facts(assigns) do
    ~H"""
    <dl class="figure-facts" {@rest}>
      <div :for={fact <- @fact}>
        <dt><%= fact.label %></dt>
        <dd class={tone_class(fact[:tone])} data-label={fact.label}><%= render_slot(fact) %></dd>
      </div>
    </dl>
    """
  end

  attr(:id, :string, required: true)
  attr(:label, :string, required: true, doc: "what is listed, for a screen reader")
  attr(:name_label, :string, required: true, doc: "the head over the names: „Regel“")
  attr(:rows, :list, required: true)
  attr(:row_id, :any, required: true, doc: "a row to an id that stays its own over a sort")

  attr(:tag_label, :string,
    default: nil,
    doc: "the head of the last column: „Stand“, „Wert EUR“; without it there is none"
  )

  attr(:row_attrs, :any, default: nil, doc: "a row to its element's further attributes")
  attr(:rest, :global)

  slot(:name, required: true, doc: "a row's name as it is drawn: text, a link, a button")
  slot(:note, doc: "what stands under the name; an empty one takes no room")

  slot :figure, required: true, doc: "a figure as it is drawn" do
    attr(:label, :string, required: true, doc: "the column's head with its unit: „Anteil %“")
    attr(:quiet, :boolean, doc: "whether it stands back: the line the value is measured against")

    attr(:under, :boolean,
      doc:
        "whether it stands below the others, and its head below theirs, where there is no room " <>
          "for its column; of two that come first, the second stands under the one beside the name"
    )
  end

  slot(:bar, required: true, doc: "`target_bar/1`")
  slot(:tag, doc: "the last column: the row's state or its amount")

  @doc """
  A list of values, each against a line of its own (board 03 ⑥): its target, its
  limit, its threshold. A row is its name, the figures in columns and the bar;
  from a place of 564 px the bar stands beside the figures, below it under
  them, and the last column under the figures. Nothing opens: a name and the
  note under it wrap.
  """
  def measured(assigns) do
    under = Enum.count(assigns.figure, & &1[:under])
    figures = length(assigns.figure)
    columns = "--measured-figures: #{figures}; --measured-beside: #{figures - under}"
    assigns = assign(assigns, style: columns, pair: under == 2)

    ~H"""
    <div id={@id} class="measured" data-role="measured" data-tagged={@tag_label != nil} data-pair={@pair} style={@style} {@rest}>
      <%!-- The roles are written out for the reason `entries/1` has. --%>
      <table role="table" aria-label={@label}>
        <thead role="rowgroup">
          <tr role="row">
            <th role="columnheader" scope="col"><%= @name_label %></th>
            <th :for={figure <- @figure} role="columnheader" scope="col" class={["num", figure[:under] && "measured__under"]}><%= figure.label %></th>
            <th :if={@tag_label} role="columnheader" scope="col" class="num measured__tag"><%= @tag_label %></th>
          </tr>
        </thead>
        <tbody role="rowgroup">
          <tr :for={row <- @rows} id={"#{@id}-#{@row_id.(row)}"} role="row" {(@row_attrs && @row_attrs.(row)) || %{}}>
            <th role="rowheader" scope="row">
              <span data-name-slot><%= render_slot(@name, row) %></span>
              <span :if={@note != []} class="measured__note"><%= render_slot(@note, row) %></span>
            </th>
            <td :for={figure <- @figure} role="cell" class={["num", figure[:quiet] && "measured__quiet", figure[:under] && "measured__under"]} data-label={figure.label}><%= render_slot(figure, row) %></td>
            <td aria-hidden="true" class="measured__bar"><%= render_slot(@bar, row) %></td>
            <td :if={@tag_label} role="cell" class="num measured__tag"><%= render_slot(@tag, row) %></td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  attr(:value, :any, required: true, doc: "a `Decimal`, or nil for no bar")

  attr(:target, :any,
    default: nil,
    doc: "the target or the limit, the two ends of a band as a list, or nil for no stroke"
  )

  attr(:scale, :any,
    required: true,
    doc: "the track's length in the value's unit, one for the whole list: `target_scale/1`"
  )

  attr(:difference, :boolean,
    default: false,
    doc: "whether the part between the two is drawn lighter: how far off a target is"
  )

  attr(:rest, :global)

  @doc """
  A value against its target or its limit (board 03 ⑥, board 01's drift): a bar
  for the value, a stroke for the target, on the scale the whole list shares.
  It is decoration: the figures stand beside it, and a screen reader does not
  meet it. It is for shares, which the privacy mode leaves on the page.
  """
  def target_bar(assigns) do
    {bar, off, strokes} = parts(assigns)
    assigns = assign(assigns, bar: bar, off: off, strokes: strokes)

    ~H"""
    <span class="target-bar" aria-hidden="true" data-role="target-bar" {@rest}><i :if={@bar} class="target-bar__value" style={"width: #{number(@bar)}%"}></i><i :if={@off} class="target-bar__difference" style={"left: #{number(@bar)}%; width: #{number(@off)}%"}></i><i :for={stroke <- @strokes} class="target-bar__target" style={"left: #{number(stroke)}%"}></i></span>
    """
  end

  @doc """
  The scale of a list's bars: its largest value or target and a twentieth of
  it, so a stroke at the largest still stands beside the bar; 1 where nothing
  is above zero.
  """
  @spec target_scale([Decimal.t() | nil]) :: Decimal.t()
  def target_scale(values) do
    largest =
      for %Decimal{} = value <- values,
          reduce: Decimal.new(0),
          do: (most -> Decimal.max(most, value))

    if Decimal.positive?(largest),
      do: Decimal.mult(largest, Decimal.new("1.05")),
      else: Decimal.new(1)
  end

  # Where the bar ends, how long the lighter part after it is, nil where it is
  # not drawn, and where the strokes stand, each in percent of the track.
  defp parts(%{scale: scale} = assigns) do
    strokes = for %Decimal{} = target <- List.wrap(assigns.target), do: share(target, scale)

    case {share(assigns.value, scale), strokes} do
      {%Decimal{} = value, [target]} when assigns.difference ->
        {Decimal.min(value, target), value |> Decimal.sub(target) |> Decimal.abs(), strokes}

      {value, strokes} ->
        {value, nil, strokes}
    end
  end

  # A coordinate on the track in percent, inside it whatever the value.
  defp share(%Decimal{} = value, scale) do
    value
    |> Decimal.div(scale)
    |> Decimal.mult(100)
    |> Decimal.max(0)
    |> Decimal.min(100)
    |> Decimal.round(2)
  end

  defp share(_missing, _scale), do: nil

  defp number(share), do: Decimal.to_string(Decimal.normalize(share), :normal)

  defp tone_class(:positive), do: "is-positive"
  defp tone_class(:negative), do: "is-negative"
  defp tone_class(_none), do: nil
end
