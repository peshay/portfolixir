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
        <div :for={figure <- @figure} class="figure-grid__cell">
          <dt><%= figure.label %></dt>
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

  attr(:sum, :any, default: nil, doc: "a last entry that adds the others up, drawn as the foot")
  attr(:rest, :global)

  slot(:mark, doc: "what stands before an entry's name: a swatch")
  slot(:tag, doc: "what tells a name from its twins, after it and never cut")

  slot :column, required: true, doc: "an entry's figure as it is drawn" do
    attr(:label, :string, required: true, doc: "the column's head with its unit: „Wert EUR“")
    attr(:lead, :boolean, doc: "the one figure a phone shows: the one the list is sorted by")
    attr(:tone, :any, doc: "an entry to `Format.displayed_sign/2`'s answer, which colours it")
  end

  slot :note, doc: "words under an entry, open or not: a warning, a claim" do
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

  A name too long for its line ends in an ellipsis, whole in its tooltip and
  in the opened entry; a figure never does.
  """
  def entries(assigns) do
    lead = Enum.find(assigns.column, hd(assigns.column), & &1[:lead])
    assigns = assign(assigns, lead: lead, columns: Enum.map(assigns.column, &{&1, &1 == lead}))

    ~H"""
    <div id={@id} class="entries" data-role="entries" style={"--entries-columns: #{length(@columns)}"} {@rest}>
      <%!-- The head of a phone's list. Each cell of an entry says its own
           column's name to a screen reader, so this one is for the eye. --%>
      <div class="entries__head" data-role="entries-head" aria-hidden="true">
        <span><%= @name_label %></span><span><%= @lead.label %></span>
      </div>
      <%!-- The roles are the elements' own. They are written out because the
           styles lay the table's parts out as grids, and a browser may take
           their meaning from that. --%>
      <table role="table" aria-label={@label}>
        <thead role="rowgroup">
          <tr role="row">
            <th role="columnheader" scope="col"><%= @name_label %></th>
            <th :for={column <- @column} role="columnheader" scope="col" class="num"><%= column.label %></th>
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
          />
        </tbody>
        <tfoot :if={@sum} role="rowgroup">
          <.entry
            id={"#{@id}-#{@entry_id.(@sum)}"}
            entry={@sum}
            name={@name.(@sum)}
            href={nil}
            open_label={@open_label}
            mark={[]}
            tag={[]}
            columns={@columns}
            note={[]}
            detail={[]}
          />
        </tfoot>
      </table>
    </div>
    """
  end

  attr(:id, :string, required: true)
  attr(:entry, :any, required: true)
  attr(:name, :string, required: true)
  attr(:href, :any, required: true)
  attr(:open_label, :any, required: true)
  attr(:mark, :list, required: true, doc: "the list's slot, as the next four")
  attr(:tag, :list, required: true)
  attr(:columns, :list, required: true, doc: "`{column, whether it leads}` in order")
  attr(:note, :list, required: true)
  attr(:detail, :list, required: true)

  defp entry(assigns) do
    [notes, detail] =
      for slots <- [assigns.note, assigns.detail],
          do: Enum.filter(slots, &(is_nil(&1[:given]) or &1.given.(assigns.entry)))

    opens = length(assigns.columns) > 1 or detail != []
    assigns = assign(assigns, opens: opens, notes: notes, detail: detail)

    ~H"""
    <tr id={@id} role="row" data-role="entry" data-detailed={@detail != []}>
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
        <span :if={!@href} class={["entries__name", @opens && "entries__plain"]}>{render_slot(@mark, @entry)}<span data-name-slot><%= @name %></span>{render_slot(@tag, @entry)}</span>
      </th>
      <td
        :for={{column, lead} <- @columns}
        role="cell"
        class={["num", column[:tone] && tone_class(column.tone.(@entry))]}
        data-label={column.label}
        data-lead={lead}
      ><%= render_slot(column, @entry) %></td>
      <td :if={@notes != []} role="cell" class="entries__note"><div :for={note <- @notes}><%= render_slot(note, @entry) %></div></td>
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

  attr(:value, :any, required: true, doc: "a `Decimal`, or nil for no bar")
  attr(:target, :any, default: nil, doc: "the target or the limit, or nil for no stroke")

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
    {bar, off, stroke} = parts(assigns)
    assigns = assign(assigns, bar: bar, off: off, stroke: stroke)

    ~H"""
    <span class="target-bar" aria-hidden="true" data-role="target-bar" {@rest}><i :if={@bar} class="target-bar__value" style={"width: #{number(@bar)}%"}></i><i :if={@off} class="target-bar__difference" style={"left: #{number(@bar)}%; width: #{number(@off)}%"}></i><i :if={@stroke} class="target-bar__target" style={"left: #{number(@stroke)}%"}></i></span>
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

  # Where the bar ends, how long the lighter part after it is and where the
  # stroke stands, each in percent of the track or nil where it is not drawn.
  defp parts(%{scale: scale} = assigns) do
    case {share(assigns.value, scale), share(assigns.target, scale)} do
      {%Decimal{} = value, %Decimal{} = target} when assigns.difference ->
        {Decimal.min(value, target), value |> Decimal.sub(target) |> Decimal.abs(), target}

      {value, target} ->
        {value, nil, target}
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
