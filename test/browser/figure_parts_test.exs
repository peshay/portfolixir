defmodule PortfolixirWeb.Browser.FigurePartsTest do
  # The components every widget draws its figures with
  # (`PortfolixirWeb.Dashboard.Figures`; DESIGN.md, "Figures: one set of
  # rules"), as a browser draws them at the widths a tile has: their edges,
  # the list whose entries open, and what a screen reader meets. They stand on
  # a page of this test's own, because the widgets that use them each have
  # their own data and forms (`figure_edges_test.exs` walks those). Their
  # markup: test/portfolixir_web/live/dashboard_figures_test.exs.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the page's pipeline reads the shared sandbox. Synthetic
  # data only, no external network: the browser talks to 127.0.0.1.
  use ExUnit.Case, async: false

  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import PortfolixirWeb.BrowserWalk, only: [assert_answers: 2, locales: 0, run!: 2]

  alias PortfolixirWeb.Endpoint
  alias PortfolixirWeb.TestListener

  @moduletag :browser
  @moduletag timeout: 120_000

  @script Path.expand("figure_parts.js", __DIR__)

  # What a tile has inside its padding: an S and an M where the grid begins,
  # an L beside the menu, a phone, half a desk, the first width of the table,
  # the page beside the menu and a desk.
  @widths [129, 293, 305, 312, 430, 564, 647, 1100]

  defmodule PartsLive do
    @moduledoc false
    use Phoenix.LiveView

    alias PortfolixirWeb.Dashboard.Figures
    alias PortfolixirWeb.Format

    @entries [
      %{id: 1, name: "Weltaktien Breit UCITS ETF Thesaurierend", units: "2.410"}
      |> Map.merge(%{value: "1318204.49", result: "61877.31", share: "18.1", target: "20"}),
      %{id: 2, name: "Kestrel Semiconductor Inc.", units: "812", value: "143906.2"}
      |> Map.merge(%{result: "58410.07", share: "8.2", target: "6"}),
      %{id: 3, name: "Bitcoin", units: "2,15", value: "137465", result: "-21930.55"}
      |> Map.merge(%{share: "7.8", target: nil})
    ]

    @impl true
    def mount(_params, %{"widths" => widths}, socket),
      do:
        {:ok,
         assign(socket, widths: widths, pressed: nil, entries: Enum.map(@entries, &decimals/1))}

    # The page draws its list anew: other figures, in another order.
    @impl true
    def handle_event("patch", _params, socket) do
      entries =
        for entry <- socket.assigns.entries,
            do: Map.update!(entry, :value, &Decimal.add(&1, 1000))

      {:noreply, assign(socket, entries: Enum.reverse(entries))}
    end

    # A press on a legend's name.
    def handle_event("press", %{"entry" => id}, socket),
      do: {:noreply, assign(socket, pressed: id)}

    defp decimals(entry) do
      for {key, value} <- entry, into: %{} do
        {key,
         if(key in [:value, :result, :share, :target] and value,
           do: Decimal.new(value),
           else: value
         )}
      end
    end

    @impl true
    def render(assigns) do
      ~H"""
      <button id="patch" phx-click="patch">Neu</button>
      <output id="pressed"><%= @pressed %></output>
      <article :for={width <- @widths} class="dashboard-widget" data-width={width} style={"width: #{width + 36}px"}>
        <Figures.key_figures :for={count <- 1..6} label={"Kennzahlen #{count}"} data-count={count}>
          <:figure :for={n <- 1..count} label={label(n)} line={n == 2 && "seit dem 02.01.2026"}>
            <Figures.whole_amount value={Decimal.new("-142977.4")} tone />
          </:figure>
        </Figures.key_figures>
        <Figures.entries
          :if={width > 200}
          id={"list-#{width}"}
          label="Positionen"
          name_label="Position"
          entries={@entries}
          entry_id={& &1.id}
          name={& &1.name}
          href={&"#security-#{&1.id}"}
          sum={%{id: "sum", name: "Summe", units: "—", value: sum(@entries), result: nil, share: nil, target: nil}}
        >
          <:column :let={entry} label="Stück"><%= entry.units %></:column>
          <:column :let={entry} label="Wert EUR" lead><Figures.whole_amount value={entry.value} /></:column>
          <:column :let={entry} label="Ergebnis EUR" tone={&Format.displayed_sign(&1.result, 0)}><Figures.whole_amount value={entry.result} signed /></:column>
        </Figures.entries>
        <Figures.entries
          :if={width > 200}
          id={"legend-#{width}"}
          label="Legende"
          name_label="Kategorie"
          entries={[%{id: "s", name: "Wertpapiere", value: Decimal.new("123456789.12"), share: Decimal.new("81.1")} | @entries]}
          entry_id={& &1.id}
          name={& &1.name}
          table_from={0}
          press={&(&1.id != "s" && %{"phx-click" => "press", "phx-value-entry" => "#{width}-#{&1.id}"})}
          strong={&(&1.id == "s")}
        >
          <:mark :let={entry}><i :if={entry.id != "s"} class="stack-swatch"></i></:mark>
          <:column label="Verlauf, eigene Skala" wide>~</:column>
          <:column :let={entry} label="EUR" lead><Figures.whole_amount value={entry.value} /></:column>
          <:column :let={entry} label="Anteil %"><%= Format.percent(entry.share) %></:column>
          <:column label="Veränd. %">+38,8</:column>
        </Figures.entries>
        <div :if={width > 200}>
          <p :for={entry <- @entries}>
            <Figures.target_bar
              value={entry.share}
              target={entry.target}
              scale={Figures.target_scale(Enum.flat_map(@entries, &[&1.share, &1.target]))}
              difference
            />
          </p>
        </div>
      </article>
      <article :for={width <- @widths} :if={width > 200} class="dashboard-widget" data-detailed-width={width} style={"width: #{width + 36}px"}>
        <Figures.entries
          id={"detailed-#{width}"}
          label="Verkäufe"
          name_label="Wertpapier"
          entries={@entries}
          entry_id={& &1.id}
          name={& &1.name}
          href={&"#security-#{&1.id}"}
        >
          <:tag :let={entry}>{if entry.id == 1, do: " ISIN XX0000000001"}</:tag>
          <:column :let={entry} label="Gewinn EUR" lead tone={&Format.displayed_sign(&1.result, 0)}><Figures.whole_amount value={entry.result} signed /></:column>
          <:column :let={entry} label="%"><%= Format.percent(Decimal.div(entry.share, 100)) %></:column>
          <:note :let={entry} given={&(&1.id == 2)}>Zu {entry.name} fehlt ein Kauf; der Gewinn steht ohne ihn da.</:note>
          <:detail :let={entry}>
            <Figures.facts>
              <:fact label="Stück">{entry.units}</:fact>
              <:fact label="Erlös EUR">{Format.money(entry.value)}</:fact>
            </Figures.facts>
          </:detail>
        </Figures.entries>
      </article>
      <%!-- A list with figures of no entry and a larger first width of its
           table: 856 px of a tile, 820 of its place. --%>
      <article :for={width <- [312, 647, 819, 820]} class="dashboard-widget" data-lines-width={width} style={"width: #{width + 36}px"}>
        <Figures.entries
          id={"lines-#{width}"}
          label="Beitrag"
          name_label="Position"
          entries={@entries}
          entry_id={& &1.id}
          name={& &1.name}
          lines={[%{id: "interest", name: "Zinsen", value: Decimal.new("12.4")}]}
          lines_label="Keiner Position zugeordnet"
          sum={%{id: "sum", name: "Summe", units: "—", value: sum(@entries), result: nil}}
          table_from={856}
        >
          <:column :let={entry} label="Wert EUR" lead><Figures.whole_amount value={entry.value} /></:column>
          <:column :let={entry} label="Stück"><%= entry.units %></:column>
          <:note given={&(&1.id == "interest")}>Zinsbuchungen ohne Wertpapier: Kontozinsen und Kupons, die ohne ihre Anleihe gebucht sind</:note>
        </Figures.entries>
      </article>
      <%!-- Values against a line of their own: one line, a band, none read; with a
           last column for the state and without one. --%>
      <article :for={{width, state} <- for(width <- [312, 563, 564, 1100], state <- ["Zustand", nil], do: {width, state})} class="dashboard-widget" data-measured-width={width} style={"width: #{width + 36}px"}>
        <Figures.measured id={"measured-#{width}-#{state}"} label="Regeln" name_label="Regel" rows={measured()} row_id={& &1.id} tag_label={state}>
          <:name :let={row}><%= row.name %></:name>
          <:note :let={row}><%= row.note %></:note>
          <:figure :let={row} label="Wert %"><%= row.value && Format.percent(Decimal.new(row.value)) || "—" %></:figure>
          <:figure :let={row} label="Grenze %" quiet><%= row.words %></:figure>
          <:figure label="Pp" quiet under>3,4</:figure>
          <:bar :let={row}>
            <Figures.target_bar value={row.value && Decimal.new(row.value)} target={Enum.map(row.lines, &Decimal.new/1)} scale={Decimal.new("42")} />
          </:bar>
          <:tag :let={row}><span class="badge"><%= row.state %></span></:tag>
        </Figures.measured>
      </article>
      """
    end

    defp measured do
      [
        %{id: 1, name: "Technologieaktien im gesamten Bestand mit allen Konten", value: "18.1"}
        |> Map.merge(%{lines: ["20"], words: "20,0", state: "eingehalten"})
        |> Map.put(:note, "Gewicht der Kategorie Technologie, höchstens"),
        %{id: 2, name: "Schwankung", value: "5", lines: ["10", "40"], words: "10,0 … 40,0"}
        |> Map.merge(%{state: "verletzt", note: "Volatilität über ein Jahr, innerhalb"}),
        %{id: 3, name: "Gold", value: nil, lines: ["10"], words: "10,0"}
        |> Map.merge(%{state: "unbestimmt", note: "Gewicht der Kategorie Gold, mindestens"})
      ]
    end

    defp sum(entries), do: entries |> Enum.map(& &1.value) |> Enum.reduce(&Decimal.add/2)

    defp label(3), do: "Ergebnis des laufenden Jahres"
    defp label(n), do: "Wert #{n}"
  end

  defmodule Pages do
    @moduledoc false
    use Phoenix.Router
    import Phoenix.LiveView.Router

    alias PortfolixirWeb.Browser.FigurePartsTest

    pipeline :page do
      plug(:app_pipeline)
    end

    scope "/" do
      pipe_through(:page)

      live_session :parts,
        session: {__MODULE__, :session, []},
        on_mount: [PortfolixirWeb.LiveLocale] do
        live("/figure-parts", FigurePartsTest.PartsLive)
      end
    end

    def session(_conn), do: %{"widths" => FigurePartsTest.widths()}

    defp app_pipeline(conn, _opts), do: PortfolixirWeb.Router.browser(conn, [])
  end

  defmodule Host do
    @moduledoc false
    # The app, with one page more.
    @behaviour Plug

    @impl true
    def init(opts), do: opts

    @impl true
    def call(%{path_info: ["figure-parts"]} = conn, _opts) do
      conn
      |> Plug.Conn.put_private(:phoenix_endpoint, Endpoint)
      |> Plug.Conn.put_private(:phoenix_router_url, Endpoint.url())
      |> Map.replace!(:secret_key_base, Endpoint.config(:secret_key_base))
      |> Plug.Conn.fetch_query_params()
      |> Plug.Session.call(Plug.Session.init(Endpoint.session_options()))
      |> Pages.call(Pages.init([]))
    end

    def call(conn, _opts), do: Endpoint.call(conn, Endpoint.init([]))
  end

  def widths, do: @widths

  setup_all do
    setup_sandbox(%{async: false})

    server =
      TestListener.start!(
        {Bandit, plug: Host, scheme: :http, ip: {127, 0, 0, 1}, port: 0, startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)

    %{
      found:
        run!(@script, %{
          base_url: "http://localhost:#{port}",
          path: "/figure-parts",
          locale: locales()["de"]
        })
    }
  end

  # User story (Sprint 46 F4; ADR-0062's amendment of 2027-01-01, point 2;
  # board 01):
  # As the operator who reads a tile's key figures at any width,
  # I want equal columns whose labels and figures each stand at one height, or
  # rows where the tile is small,
  # so that none hangs alone in a line and none is cut.
  #
  # Acceptance criteria:
  # - From 280 px of room one to three figures stand in as many columns, four
  #   two by two and from 480 px side by side, five and six three a line.
  # - The columns are equally wide and the line starts at the place's left
  #   edge; a label that wraps moves every figure of its line.
  # - Under 280 px each is a row, its figure at the right edge.
  test "key figures stand in even columns, or in rows", %{found: found} do
    assert_answers(found, "grids")
  end

  # User story (Sprint 46 F4; the amendment's point 3; board 03):
  # As the operator with a list of several figures per entry,
  # I want a table where there is room and elsewhere a name and one figure,
  # every figure of a column at one right edge,
  # so that I compare down the column, and no figure is cut or runs on.
  #
  # Acceptance criteria:
  # - From 564 px a table whose head names each column; under it the name and
  #   the leading figure, which ends at the place's right edge.
  # - An opened entry has every other figure in a line of its own, its name at
  #   the left, all at one right edge; its amounts are to the cent.
  # - A long name ends in an ellipsis while closed and is whole once open; no
  #   figure is cut, and nothing is wider than the place.
  test "a list's figures end at one edge, closed and open", %{found: found} do
    assert_answers(found, "edges")
  end

  # User story (Sprint 46, lane P; the amendment's point 3):
  # As the operator with a list that ends in figures of no entry,
  # I want those figures at the list's edge with what is to know of them, and a
  # table only where its columns fit,
  # so that I follow the sum and no list scrolls sideways.
  #
  # Acceptance criteria:
  # - The leading figures of the entries, of the figures without one and of
  #   the sum end at one edge, the latter under a head of their own.
  # - Such a figure's note stands beside it in the table and under its name
  #   elsewhere, whole.
  # - A list that asks for a tile of 856 px is a table from a place of 820 px.
  test "figures of no entry stand at the list's edge with their note", %{found: found} do
    assert_answers(found, "lines")
  end

  # User story (Sprint 46 W; board 01 ①, ② and ③):
  # As the operator who reads a chart's legend on a phone,
  # I want it as the table a wide tile has, each name's press found by a
  # finger anywhere in its line,
  # so that I compare the parts at a glance and reach one without aiming.
  #
  # Acceptance criteria:
  # - At every width of an M and up it is a table with its head, a nine-digit
  #   amount, a share and a change beside each name; from 564 px the wide
  #   column joins. Every column ends at one edge, the last at the place's.
  # - A name too long ends in an ellipsis, and no figure is cut.
  # - Under a finger a line with a button is 44 px high, and a press on its
  #   last figure is a press on its name; one without a button does nothing.
  test "a legend is a table at every width, and its lines answer", %{found: found} do
    assert_answers(found, "legend")
  end

  # User story (Sprint 46 F4; the amendment's point 3):
  # As the operator with a finger, a mouse or the keyboard alone,
  # I want the whole line of an entry to open and close it,
  # so that I need not aim, and several entries stay open while the page
  # brings new figures.
  #
  # Acceptance criteria:
  # - Tab reaches each entry, Enter and Space open and close it; a press on
  #   the figure does the same as one on the name. A finger has 44 px.
  # - A list the server draws anew, in another order, keeps open what was
  #   open, by entry.
  # - In the table there is nothing to open and no stop for the keyboard but
  #   the names' links.
  test "an entry opens by key, mouse and finger, and stays open", %{found: found} do
    assert_answers(found, "opens")
  end

  # User story (Sprint 46, lane G; the amendment's points 3 and 4):
  # As the operator with an entry of more figures than a table holds,
  # I want them in the opened entry at every width, and a warning under its
  # entry without opening it,
  # so that no list scrolls sideways for them and I miss nothing.
  #
  # Acceptance criteria:
  # - A detail is drawn in an opened entry alone, as wide as the list, its
  #   figures at one right edge; on a phone at the edge of the columns listed
  #   over it.
  # - In the table each entry has its one button and its name once; the
  #   columns keep their edges when an entry opens, its amounts to the cent.
  # - A note stands under its entry, open or not. What tells twins apart is
  #   never cut.
  test "a detail opens at every width, and a note always stands", %{found: found} do
    assert_answers(found, "details")
  end

  # User story (Sprint 46 F4; ADR-0062, the accessibility rules):
  # As the operator who listens to the page,
  # I want each form of the list to be a table of rows with a head, each
  # figure once and with its name,
  # so that I hear what the eye sees and nothing twice.
  #
  # Acceptance criteria:
  # - Both forms are a table with a row per entry and the entry's name as the
  #   row's head; a closed entry's button says so, an opened one's too.
  # - No figure and no name is read twice, the brief amounts not at all, and
  #   the bars are not there.
  # - On a phone each figure is read with its column's name.
  test "a screen reader meets each figure once, named", %{found: found} do
    assert_answers(found, "read")
  end

  # User story (Sprint 46, the closing act; plan D-8):
  # As the operator who copies an amount into a letter or a list into a sheet,
  # I want the clipboard to hold what I see,
  # so that no figure arrives with its rounded and its exact form run together.
  #
  # Acceptance criteria:
  # - An amount pressed twice and a whole list copy each amount once, as it is
  #   drawn: whole in a closed entry and the table, to the cent in an opened
  #   one.
  test "a copied amount is the one that is drawn", %{found: found} do
    assert_answers(found, "copied")
  end

  # User story (Sprint 46 F4; board 03 ⑥):
  # As the operator with a value against its target,
  # I want the bar, the stroke and the part between them inside one track,
  # so that each entry is read on the list's one scale.
  test "a bar and its stroke stand inside the track", %{found: found} do
    assert_answers(found, "bars")
  end

  # User story (Sprint 46, lane P; board 03 ⑥):
  # As the operator with limits of my own,
  # I want what each measured and its limit at two edges and every bar on one
  # track,
  # so that I see down the list which comes near its limit.
  #
  # Acceptance criteria:
  # - Each column's figures and its head end at one right edge, and nothing is
  #   cut or leaves the place.
  # - Under 564 px the name stands left of the figures, a figure kept out of
  #   their columns under them, the note across the row and the bar below it. A
  #   list with a state has the name and the note across the row, under them the
  #   state at the left and every figure in its column. From 564 px every figure
  #   has its column and the bars stand in one of their own after them, before
  #   the state.
  # - A band has two strokes, and a row that could not be read has its line's.
  test "measured figures and their limits end at two edges over bars of one track", %{
    found: found
  } do
    assert_answers(found, "measured")
  end

  # User story (the story workflow's "a walk attacks itself"):
  # As the maintainer who trusts this walk,
  # I want each rule broken on the page to be named,
  # so that a silent walk means a page in order.
  test "each broken rule is named", %{found: found} do
    assert_answers(found, "attacks")
  end
end
