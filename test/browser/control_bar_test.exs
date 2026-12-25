defmodule PortfolixirWeb.Browser.ControlBarTest do
  # The shared bar of labelled controls (`PortfolixirWeb.ControlBar.bar/1`;
  # issue 1435, Sprint 29 L1; DESIGN.md "Labelled controls start on one
  # edge"), in a real browser. LiveViewTest renders the server's markup and
  # applies no CSS, so this test boots the endpoint on a free loopback port
  # and drives Chromium through `control_bar.js` with Playwright, as
  # `PortfolixirWeb.Browser.ClosingActLayoutTest` does.
  #
  # Excluded from the test job (test/test_helper.exs): it needs Node, the
  # Playwright test/browser/package-lock.json pins and its Chromium, which
  # CI's `browser` job installs. Run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds. Synthetic data
  # only, no external network: the browser talks to 127.0.0.1.
  use PortfolixirWeb.ConnCase, async: false

  import Portfolixir.WorldFixtures,
    only: [base_world: 1, buy!: 3, create_security!: 1, deposit!: 3, put_quotes!: 2]

  import PortfolixirWeb.BrowserWalk, only: [locales: 0]

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Actor
  alias Portfolixir.Catalog.Security
  alias Portfolixir.Classifications
  alias Portfolixir.Classifications.Classification
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Repo

  @moduletag :browser
  @moduletag timeout: 180_000

  @script Path.expand("control_bar.js", __DIR__)

  setup do
    server =
      PortfolixirWeb.TestListener.start!(
        {Bandit,
         plug: PortfolixirWeb.Endpoint,
         scheme: :http,
         ip: {127, 0, 0, 1},
         port: 0,
         startup_log: false}
      )

    {:ok, {_ip, port}} = ThousandIsland.listener_info(server)
    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}"}
  end

  defp run!(case_name, base_url, ids) do
    argument = Jason.encode!(Map.merge(ids, %{base_url: base_url, case: case_name}))
    {output, status} = System.cmd("node", [@script, argument], stderr_to_stdout: true)

    assert status == 0, "the browser run failed:\n" <> output

    result =
      output
      |> String.split("\n", trim: true)
      |> List.last()
      |> Jason.decode!()

    {result, output}
  end

  # Issue 1435 (Sprint 29 L1; board
  # `ux-design-2026-11-12-sprint29/06-control-bar`, inventory §1 row 1).
  #
  # User story:
  # As the operator choosing the stack's level, classification and sort,
  # I want the stacked chart's bar to look exactly as it did once it is
  # built from the shared bar of labelled controls,
  # so that the component every other bar moves to is the one I already
  # know, and nothing on this screen moves.
  #
  # Acceptance criteria:
  # - In English and in German, each in Inter and in DejaVu Sans (the
  #   fallback font, PR 2's closing act), at 1200 px and at 900 px (no
  #   sidebar) the bar is one line, each control 8 px after its label.
  # - At 1024 px (the sidebar leaves the bar under its fold of 780 px) the
  #   bar is the label column (A): every label at the bar's left edge, every
  #   control 10 px after the widest label (±1 px).
  # - At 390 and 320 px every label stands above its control, both at the
  #   bar's left edge (B), 4 px between the two and 10 px down to the next
  #   label (±1 px): its floor of 380 px since PR 2's closing act
  #   (board 06 ⑮), where the label column needs 357 px in DejaVu Sans.
  # - Every control, a select with short options too, is as wide as its
  #   content, never as wide as its column.
  # - No control leaves the bar, and the page never scrolls sideways.
  #
  # And (#669, DESIGN.md → Components → segmented control; UX-DR6, UX-DR18):
  # As the operator choosing an option by keyboard or by finger,
  # I want the one I am on and the one that holds to be seen, and none to
  # move or to be missed,
  # so that I pick a period without aiming twice.
  #
  # Acceptance criteria:
  # - A focused option of the period draws the 2 px accent ring 2 px off; the
  #   chosen one, and only it, is filled in the accent colour; no choice
  #   changes the width of an option.
  # - Under a finger, on a phone (390 px) and on a tablet (1024 px), every
  #   segmented option the page draws is at least 44 px high.
  test "the stacked chart's bar keeps its line, its label column and its labels above",
       %{base_url: base_url} do
    world = base_world(name: "Bar Stack", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-01-02])
    owner = Actor.owner_ui()
    {:ok, tree} = Classifications.create_classification(owner, %{name: "Strategy"})

    {:ok, category} =
      Classifications.create_category(owner, %{classification_id: tree.id, name: "Growth"})

    security = create_security!(name: "Synthetic Growth Fund")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2025-01-02])
    put_quotes!(security, [{~D[2025-01-02], "100"}])
    {:ok, _} = Classifications.assign_security(owner, security.id, tree.id, category.id)

    {result, output} =
      run!("stack_bar_layout", base_url, %{
        path: "/portfolio?level=category&tree=#{tree.id}",
        locales: locales()
      })

    assert result == %{"ok" => true}, output
  end

  # --- S30 W1 begin ---
  # I43 (Sprint 30 W1; board `ux-design-2026-11-15-sprint30/01-axis-start`
  # ④ and ⑤, answer C; plan D-6).
  #
  # User story:
  # As the operator reading Wealth's Total in „Wert“ on a wide window and
  # on a phone,
  # I want the axis switch to join the bar on the bar's own edge, and the
  # axis-break mark at the chart's foot at every width,
  # so that the new control moves nothing else and the mark is never cut
  # off or hidden under a value.
  #
  # Acceptance criteria:
  # - At „Gesamt“ in „Wert“ the bar holds „Level“ and „Axis“; in English
  #   and in German, in Inter and in DejaVu Sans, it is one line at 1200 and
  #   900 px, the label column at 1024 px and labels above at 390 and
  #   320 px (the stack's fold 780 and floor 380 hold); no control leaves
  #   the bar, and the page never scrolls sideways.
  # - The mark is 15 × 13 CSS px at every width, centred on the bottom grid
  #   line: from the plot's left edge while the values stand in the gutter
  #   (1200 px), in the gutter with its right edge on the plot's while they
  #   stand inside the plot (390 px, ⑤).
  test "the axis switch keeps the bar's fold and floor; the mark sits at the plot's foot",
       %{base_url: base_url} do
    world = base_world(name: "Bar Axis", cash_name: "Giro", depot_name: "Depot")
    deposit!(world, "10000", ~D[2025-01-02])
    security = create_security!(name: "Synthetic Growth Fund")
    buy!(world, security, quantity: "10", price: "100", date: ~D[2025-01-02])
    today = Portfolixir.Clock.today()

    put_quotes!(security, [
      {~D[2025-01-02], "100"},
      {Date.add(today, -200), "140"},
      {Date.add(today, -100), "120"},
      {today, "160"}
    ])

    {result, output} =
      run!("stack_axis_layout", base_url, %{path: "/portfolio?level=total", locales: locales()})

    assert result == %{"ok" => true}, output
  end

  # --- S30 W1 end ---

  # --- L2 begin ---
  # Issue 1435 (Sprint 29 L2; board `ux-design-2026-11-12-sprint29/06-control-bar`
  # ① to ④ and its inventory §1, rows 2, 3, 5, 7 to 10): the bars that
  # broke "labelled controls start on one edge" on the review seed, and the
  # two it did not render, moved onto the shared bar. Each walks the review
  # seed (priv/demo/finding_surfaces_seed.exs), as the inventory measured
  # it, in German and in English at 390 and 1200 px.
  #
  # User story:
  # As the operator filtering a list or choosing a comparison, on a phone
  # or a wide window,
  # I want every bar of labelled controls to start its controls on one
  # edge, with each family of chips named,
  # so that I read a bar down one edge instead of hunting for where each
  # control starts and which chips belong together.
  #
  # Acceptance criteria (each bar, each locale, 390 and 1200 px):
  # - Once the bar has more than one row, the first control of every row
  #   and of every labelled group start on one edge (±1 px).
  # - Every labelled control sits after its label on the label's line, or
  #   under it on the label's edge (labels above).
  # - Wertpapiere, Transaktionen, Prognosen and the drift filter name every
  #   chip family with a visible label.
  # - The journal's chips and its form are one bar; the sale's comparison
  #   with „Fester Zins“ puts its labels above at 390 px (board 06 ①, ②).
  # - Wertpapiere's and Transaktionen's rows show at 1200 px (the phone's
  #   filter sheet takes their place at 390 px); every other bar shows at
  #   both widths, Prognosen' on the predictions the seed records and the
  #   drift filter on the seed's plan with the table opened.
  # - The page never scrolls sideways.
  #
  # Sprint 30 T3 (board ux-design-2026-11-15-sprint30/04-tops-flops, A and
  # A1): the Overview's card „Tops und Flops“; the case measures the card,
  # at 1200 px one ranking at a time behind the switch „Kursrendite ·
  # Beitrag“, its halves side by side, at most seven rows each (four
  # since Sprint 31's closing act, DS1; as many as fit whole since Sprint
  # 38 C3, measured by test/browser/dashboard_lists.js), at 390 px the
  # compact form, every row inside it, in both fonts. Since Sprint 31 D5 the card's window is the dashboard's period
  # (ADR-0062 §5), whose control the case measures in its place.
  for bar <-
        ~w(journal sale_comparison securities_chips transaction_chips prediction_filters drift_filter movers) do
    test "the #{bar} bar starts its labelled controls on one edge", %{base_url: base_url} do
      seed!()

      {result, output} =
        run!("migrated_bar", base_url, %{bar: unquote(bar), locales: locales()})

      assert result == %{"ok" => true}, output
    end
  end

  defp seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      ExUnit.CaptureIO.capture_io(fn -> Code.eval_file("priv/demo/finding_surfaces_seed.exs") end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end

  # --- L2 end ---

  # --- L3 begin ---
  # Issue 1435 (2), Sprint 29 L3: the walk as a gate. The migrated bars'
  # cases above name each bar; this one names none. It opens every page the
  # router serves on the review seed (every live route, an address for each
  # one that takes a parameter, every area tab and comparison a page links
  # in place), opens each closed disclosure that holds a bar, and measures
  # every bar it finds there: each `.control-bar`, and each older bar of
  # controls (`.filter-chips`, `.toolbar`, ...) that carries a visible
  # label. A bar the component does not draw, or one added tomorrow, is
  # measured without a change here; a route with a parameter this test
  # cannot address fails it until it is given one.
  #
  # A labelled bar is measured across every width from 1440 down to 320
  # px in steps of 8 (and at 390), so a bar that breaks only in a band of
  # widths, at a tablet's 768 px say, is caught; at 390 and 1200 px the
  # plan asked for, and everywhere between.
  #
  # User story:
  # As the owner who trusts CI's browser job instead of reading each
  # screen,
  # I want one walk to measure every bar of labelled controls on every page,
  # at every width, without being told where the bars are,
  # so that a bar that breaks "labelled controls start on one edge", an old
  # one or a new one, fails the build instead of reaching my screen.
  #
  # Acceptance criteria:
  # - Every live route of the router is opened (in German and in English),
  #   with an address for each one that takes a parameter, and every area
  #   tab or comparison a page links in place.
  # - Every `.control-bar` on those pages is found and measured, and so is
  #   every other bar of controls with a visible label, a label set in CSS
  #   included; the eight bars on the component today are among them.
  # - At every width from 1440 to 320 px (steps of 8, and 390), once a bar
  #   has more than one row, the first control of every row and of every
  #   labelled group start on one edge (±1 px); every labelled control sits
  #   after its label on its line or under it on its edge; a bar on the
  #   component names every chip family; no control leaves the bar or the
  #   screen.
  # - At 390 px no bar starts at the window's edge (#790): a row of controls
  #   keeps the page's gutter.
  # - A `.control-bar` the walk never sees at any width fails it: a gate
  #   that measured nothing checks nothing.
  # - PR 2's closing act: the sweep also measures at 1680 and 1920 px, on
  #   both sides of every width the stylesheets' media queries switch at,
  #   and on both sides of where a bar on the component crosses its fold or
  #   its floor; any element a control names by aria-labelledby is a label,
  #   a screen reader's label is none; and a labelled control (a select, a
  #   segmented control, a field, a chip family) outside every bar found
  #   fails, unless STRAY_EXCEPTIONS names it with its reason (a form's
  #   fields, one labelled control on its own line), an entry that excuses
  #   nothing failing as stale.
  # - Every checkbox a page draws as it opens stands beside its words on one
  #   line, 14 px on a side and in the app's colour (#635); the forms behind a
  #   button are control_states_test's.
  @tag timeout: 1_200_000
  test "every bar of labelled controls on every page starts its controls on one edge",
       %{base_url: base_url, sandbox_owner: owner} do
    # The walk holds the shared connection for minutes, longer than the
    # sandbox's two-minute ownership timeout: a fresh owner with room for
    # the whole walk replaces the case's, as the privacy walk's does.
    Portfolixir.DataCase.stop_sandbox(owner)
    long_owner = Sandbox.start_owner!(Repo, shared: true, ownership_timeout: 1_200_000)
    on_exit(fn -> Portfolixir.DataCase.stop_sandbox(long_owner) end)

    seed!()
    addresses = shell_addresses()

    {result, output} =
      run!("every_bar", base_url, %{
        addresses: addresses,
        prose_addresses: prose_addresses(),
        locales: locales()
      })

    assert result["ok"] == true, output
    assert result["visited"] >= length(addresses) * 2, output

    found = MapSet.new(result["bars"])

    # crash-bar: the Crashes section on Wealth › Risk (Sprint 29 C6), on
    # the component since Lane L's integration, on the review seed's
    # manual window (step 23).
    # The Overview's card „Tops und Flops“ held a bar of its own (Sprint 30
    # T3) until Sprint 31 D5 (ADR-0062 §5): the dashboard's period above
    # the widgets drives it now, and the card has no control.
    for bar <- ~w(stack-bar journal-chips hindsight-compare securities-filter-chips
                  transaction-chips prediction-filters drift-filter crash-bar) do
      assert bar in found, "the walk did not find the bar #{bar}:\n" <> output
    end

    # --- L5 begin ---
    # Issue 1435 (4), Sprint 29 L5 (DESIGN.md I1; inventory §3; board 06
    # ⑤ to ⑩): open prose, read in the same page visits, at 1200 and at
    # 390 px, in German and in English.
    #
    # User story:
    # As the operator reading a screen,
    # I want every free paragraph on it to be one sentence of at most 25
    # words, the method behind the section's ⓘ,
    # so that a screen shows its figures and their basis, and a paragraph
    # of method grown back onto a page fails the build.
    #
    # Acceptance criteria:
    # - No visible free paragraph (a block's inline text, across every
    #   inline element in it, or two blocks set as one) outside an ⓘ, a
    #   data note, a table or a list runs past one sentence or 25 words.
    # - Past it, a paragraph stays only under a registered exception with
    #   its reason (an empty state, an alert, a list of names, a figure's
    #   label), and an exception that excuses nothing fails as stale.
    prose = result["prose"]
    assert prose["checked"] > 0, output
    assert prose["errors"] == [], Enum.join(prose["errors"], "\n")
    # --- L5 end ---
  end

  # The gate's own attack (Sprint 29 plan, the attack lens of Lane L): pages
  # the walk draws itself and measures the way it measures the app's.
  #
  # Acceptance criteria:
  # - A bar whose groups wrap only between 764 and 772 px (one line at 390
  #   and at 1200 px) is caught, and only in that band.
  # - A bar whose labels are set in CSS (`::before`), with controls that
  #   sit neither beside nor under them, is caught for that, its labels
  #   read as labels.
  # - A bar that holds the rule at every width is not.
  # - PR 2's closing act (the attack lens's inputs, each seen slipping
  #   first): a labelled chip bar under a class no list holds is caught as
  #   controls outside every bar; labels named only by aria-labelledby are
  #   read as labels; a family named only by a screen reader's label is
  #   caught as unnamed; a fold set a few pixels too low is caught at its
  #   crossing, and a break in a band narrower than a step (761 to 767,
  #   321 to 327 px) or past 1440 px at the stylesheet's breakpoints; the
  #   strays' exceptions need a reason and go stale.
  # - A label in a cell of its own beside a control's cell is read as its
  #   label though nothing links them; a second control under an exception for
  #   a single one is caught.
  # - PR 2's closing act after CI (test/browser/fonts.js): a fold measured
  #   in Inter alone, whose line holds in Inter and wraps in DejaVu Sans, is
  #   caught in DejaVu Sans and only in its band; a break the same in both
  #   fonts is reported once; the fonts' own check finds Inter and DejaVu
  #   Sans and finds a family no machine has missing.
  test "the walk catches a bar that wraps only at 768 px and a label set in CSS",
       %{base_url: base_url} do
    {result, output} = run!("attack", base_url, %{})

    fixtures = result["fixtures"]
    assert fixtures["sound"]["widths"] == [], output

    assert fixtures["wraps_at_768"]["widths"] != [], output
    assert Enum.all?(fixtures["wraps_at_768"]["widths"], &(&1 in 764..772)), output

    # Caught for what it is: a control away from its label, the label read
    # from CSS, never "a family without a label".
    assert fixtures["css_label"]["widths"] != [], output
    [error] = fixtures["css_label"]["errors"]
    assert error =~ "sits neither after nor under its label „Konto“", output
    refute error =~ "without a visible label", output

    # --- PR 2 closing act begin (the attack lens of Lane L, pr2-l-attack) ---
    # A labelled chip bar under a class no list holds is caught as labelled
    # controls outside every bar, its labels plain elements named by
    # aria-labelledby (a span or a label); in a bar the walk knows, labels
    # named only by aria-labelledby are read as labels.
    for name <- ~w(unlisted_class unlisted_class_label label_cells) do
      assert [_ | _] = errors = fixtures[name]["errors"], "#{name} went uncaught:\n" <> output
      assert Enum.all?(errors, &(&1 =~ "outside every bar of labelled controls")), output
      assert Enum.any?(errors, &(&1 =~ "„Konto“")), output
    end

    # A label linked to nothing is read by its place, and a paragraph is none.
    assert Enum.map(fixtures["label_cells"]["errors"], &(&1 =~ ~r/„(Konto|Typ)“/)) == [true, true],
           output

    assert [unnamed] = fixtures["unnamed_labels"]["errors"], output
    assert unnamed =~ "sits neither after nor under its label „Konto“", output

    # A family named only by a screen reader's label has no visible label.
    for name <- ~w(sr_only_family sr_only_label) do
      assert [sr_only] = fixtures[name]["errors"], "#{name} went uncaught:\n" <> output
      assert sr_only =~ "a chip family without a visible label, from „Giro“", output
    end

    # A fold set a few pixels too low is caught where the bar crosses it
    # (the line wraps while the bar is 761 to 766 px wide, 777 to 782 px
    # windows), and only there.
    assert fixtures["fold_crossing"]["widths"] != [], output
    assert Enum.all?(fixtures["fold_crossing"]["widths"], &(&1 in 777..782)), output

    # A break in a band narrower than the sweep's step, or past 1440 px, is
    # caught at the stylesheet's own breakpoints, and only in its band.
    for {name, band} <- [band_761_767: 761..767, band_321_327: 321..327, wide_1441: 1441..1920] do
      widths = fixtures[Atom.to_string(name)]["widths"]
      assert widths != [], "#{name} went uncaught:\n" <> output
      assert Enum.all?(widths, &(&1 in band)), output
    end

    # The controls outside every bar take an exception only with a reason,
    # and one that excuses nothing fails as stale; the one that matches
    # excuses its bar, and one for a single control excuses no second.
    strays = result["strays"]

    assert [second] = Enum.filter(strays, &(&1 =~ "outside every bar of labelled controls")),
           output

    assert second =~ "„Vergleich“, the second one under the exception .single", output
    assert Enum.any?(strays, &(&1 =~ "the exception .no-reason gives no reason")), output
    assert Enum.any?(strays, &(&1 =~ "the exception .nowhere excuses no control")), output

    # --- PR 2 closing act end ---

    # --- PR 2 closing act, the fallback font begin ---
    # A fold measured in Inter alone is caught in the fallback font
    # (fonts.js): the line holds in Inter at every width and wraps in
    # DejaVu Sans while the bar is 681 to 706 px wide (697 to 722 px
    # windows), as CI's runner, without Inter, drew the Crashes bar; and a
    # break that is the same in every font is reported once.
    fallback = fixtures["fallback_font"]
    assert fallback["fonts"] == ["DejaVu Sans"], output
    assert fallback["widths"] != [], output
    assert Enum.all?(fallback["widths"], &(&1 in 697..722)), output
    assert [only] = fallback["errors"], output
    assert only =~ "breaks the rule in DejaVu Sans at", output

    assert fixtures["css_label"]["fonts"] == ["Inter and DejaVu Sans"], output

    # The walk's own check finds both fonts (Inter the fixture page loaded
    # from the app's /fonts/, Sprint 30 F1), and finds a family no machine
    # has missing, so a runner without DejaVu Sans fails the walk instead
    # of measuring Inter twice.
    assert result["fonts"] == %{"missing" => ["Synthetic Missing Sans"], "own" => "Inter"}, output
    # --- PR 2 closing act, the fallback font end ---
  end

  # --- L5 begin ---
  # The open prose check's own attack (Sprint 29 plan, the attack lens of
  # Lane L): paragraphs the walk draws itself and reads as it reads the
  # app's, with an exception list of its own.
  #
  # Acceptance criteria:
  # - A paragraph of two sentences split into two spans, or into two
  #   blocks set with no spacing between them, is caught.
  # - Two paragraphs with a paragraph's spacing, each one sentence, are not;
  #   nor is one sentence with its German and English abbreviations, nor
  #   two sentences behind an ⓘ or in a data note.
  # - A sentence of 26 words is caught.
  # - An empty state of two sentences is excused; of three, caught.
  # - An exception without a reason is caught, and so is one that excuses
  #   nothing.
  # - PR 2's closing act: two sentences in cousin blocks set as one are
  #   caught; a sentence ending in a year or a count ends there; an ordinal
  #   before a month or „Quartal“ does not.
  test "the open prose check catches a split paragraph and an exception without a reason",
       %{base_url: base_url} do
    {result, output} = run!("prose_attack", base_url, %{})
    fixtures = result["fixtures"]

    for caught <-
          ~w(split_spans split_blocks long_sentence empty_state_long) ++
            ~w(nested_split year_end count_end en_year_end) do
      assert length(fixtures[caught]) == 1, "#{caught} went uncaught:\n" <> output
    end

    assert fixtures["split_spans"] |> hd() =~ "2 sentence(s)", output
    assert fixtures["split_blocks"] |> hd() =~ "+ 1 sibling(s)", output
    # PR 2 closing act: cousins set as one are one paragraph; a sentence
    # ending in a year or a count ends there.
    assert fixtures["nested_split"] |> hd() =~ "+ 1 sibling(s)", output

    for name <- ~w(year_end count_end en_year_end) do
      assert fixtures[name] |> hd() =~ "2 sentence(s)", output
    end

    for sound <- ~w(spaced abbreviations behind_info empty_state ordinals) do
      assert fixtures[sound] == [], "#{sound} was caught:\n" <> output
    end

    registry = result["registry"]
    assert Enum.any?(registry, &(&1 =~ "the exception .no-reason gives no reason")), output
    assert Enum.any?(registry, &(&1 =~ "the exception .nowhere excuses no paragraph")), output
  end

  # --- L5 end ---

  # Every live route of the router, as the addresses the walk opens; the
  # walk follows each page's area tabs and comparisons from there.
  defp shell_addresses do
    routes =
      PortfolixirWeb.Router.__routes__()
      |> Enum.filter(&(&1.plug == Phoenix.LiveView.Plug))
      |> Enum.map(& &1.path)
      |> Enum.uniq()

    assert "/" in routes and "/journal" in routes

    Enum.flat_map(routes, fn path ->
      cond do
        not String.contains?(path, ":") ->
          [path | extra_addresses(path)]

        (list = address(path)) != [] ->
          list

        true ->
          flunk("""
          The shell route #{path} takes a parameter the control bar walk has no address for.
          Give it one in address/1 of #{__ENV__.file}, so its bars are measured too.
          """)
      end
    end)
  end

  # Wealth's stacked chart, whose bar shows once the value series stands
  # at a stacked level.
  defp extra_addresses("/portfolio"), do: ["/portfolio?level=category"]
  defp extra_addresses(_path), do: []

  # The seed's most sold security (its Trades tab holds the sale's
  # comparison) and its first classification.
  defp address("/securities/:id") do
    Repo.all(
      from(t in Transaction,
        where: not is_nil(t.security_id) and t.type == "sell",
        group_by: t.security_id,
        order_by: [desc: count(t.id), asc: t.security_id],
        limit: 1,
        select: t.security_id
      )
    )
    |> Enum.map(&"/securities/#{&1}")
  end

  defp address("/classifications/:id") do
    Repo.all(from(c in Classification, order_by: c.id, limit: 1, select: c.id))
    |> Enum.map(&"/classifications/#{&1}")
  end

  # Sprint 31 D3: the seed stores no dashboard; the template's copy gives
  # `/dashboards/:id` one.
  defp address("/dashboards/:id") do
    {:ok, board} =
      Portfolixir.Dashboards.copy_template(Portfolixir.Actor.owner_ui(), "overview", %{})

    ["/dashboards/#{board.id}"]
  end

  defp address(_path), do: []

  # --- L5 begin ---
  # The pages the walk opens for their prose alone, no bar swept and no tab
  # followed: the seed's first bond with its terms entered, whose overview
  # holds the bond strip and its basis line (board 06 ⑩); and the seed's
  # coin bound to a halving chain (step 24), its chart opened with cycles
  # on and the range „Zyklus“, as the Übersicht's card opens it, whose
  # basis line stands under the chart (board 07 ⑩).
  defp prose_addresses do
    bond =
      Repo.all(
        from(s in Security,
          where: not is_nil(s.coupon_rate),
          order_by: s.id,
          limit: 1,
          select: s.id
        )
      )

    coin =
      Repo.all(
        from(s in Security,
          where: not is_nil(s.halving_chain),
          order_by: s.id,
          limit: 1,
          select: s.id
        )
      )

    assert [_] = bond, "the review seed holds no bond with its terms entered"
    assert [_] = coin, "the review seed holds no coin bound to a halving chain"

    Enum.map(bond, &"/securities/#{&1}") ++
      Enum.map(coin, &"/securities/#{&1}?tab=chart&cycles=1")
  end

  # --- L5 end ---
  # --- L3 end ---
end
