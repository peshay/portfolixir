defmodule PortfolixirWeb.Browser.WidgetLinksArriveTest do
  # Every link the widget link register excuses, followed in a real browser
  # (Sprint 42 L3; plan D-1, point 4; ADR-0062's amendment of 2026-12-17,
  # point 3; board ux-design-2026-12-17-sprint42/01 ②). The register
  # (test/invariants/widget_foot_links_test.exs) lets a widget lead to
  # another screen only where that screen holds a form or the editor or
  # list its reason names; LiveViewTest holds each link's address and that
  # the page answers it with its form open; this walk holds that the
  # operator, clicking the link on a dashboard, sees the form's first field
  # and its label in the window, clear of the fixed bars, drawn and focused,
  # or the heading of the editor or list, at 393 and 1200 px, in Inter and
  # in DejaVu Sans (widget_links_arrive.js).
  #
  # The links are followed from the starters, stored as the boot stores them
  # (`Portfolixir.Dashboards.Starters.seed/1`), on the review seed
  # (priv/demo/finding_surfaces_seed.exs), synthetic all the way down. Three
  # need a state: „Neue Abrechnung erfassen →“ shows on a stale statement,
  # which the seed's is; „Neuer Snapshot →“ of „Snapshots“ only while no
  # snapshot exists, and „Ziele bearbeiten →“ leads to a second place while
  # the operator has no tree of their own, so both are followed in a world
  # that holds one purchase and nothing else.
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds.
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import ExUnit.CaptureIO

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, create_security!: 0, put_quotes!: 2]

  alias Ecto.Adapters.SQL.Sandbox
  alias Portfolixir.Classifications
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.Repo

  @moduletag :browser
  @moduletag timeout: 900_000

  @script Path.expand("widget_links_arrive.js", __DIR__)
  @seed "priv/demo/finding_surfaces_seed.exs"
  @register "test/invariants/widget_foot_links_test.exs"

  @overview "lib/portfolixir_web/live/dashboard_live.ex"
  @widgets "lib/portfolixir_web/live/dashboard/widgets/"

  # Each link the register excuses: the German label the operator clicks,
  # the register's file and msgids, the starter and the kind that hold it,
  # and what it arrives at: a form's first field (`form: true`), with the
  # line the form names its scope by (`beside`), or the heading or first
  # element of the editor or list its reason names.
  # `new: true` follows it where the operator has made one purchase and
  # nothing else. A link the register gives two reasons has an entry for each.
  @links [
    %{
      name: "Ziele bearbeiten →",
      file: @widgets <> "allocation_drift.ex",
      msgids: ["Edit targets →"],
      starter: "overview",
      kind: "allocation_drift",
      # The plan editor „Soll-Plan“, which the page focuses (S42 L2).
      target: "#soll-editor-heading",
      focus: true
    },
    %{
      name: "Ziele bearbeiten →",
      file: @widgets <> "allocation_drift.ex",
      msgids: ["Edit targets →"],
      starter: "overview",
      kind: "allocation_drift",
      # On a built-in tree the note in the editor's place, which the page
      # focuses.
      target: "#builtin-plan-note",
      focus: true,
      new: true
    },
    %{
      name: "Regeln bearbeiten →",
      file: @widgets <> "own_rules.ex",
      msgids: ["Edit rules →"],
      starter: "risk",
      kind: "own_rules",
      # Risk's section „Eigene Regeln“, where a rule is added and changed.
      target: "#policy-rules-title"
    },
    %{
      name: "Neuer Snapshot →",
      file: @widgets <> "snapshot_list.ex",
      msgids: ["New snapshot →"],
      starter: "snapshots",
      kind: "snapshot_list",
      target: "#snapshot-create-name",
      form: true
    },
    %{
      name: "Vergleichen →",
      file: @widgets <> "snapshots.ex",
      msgids: ["Compare →"],
      starter: "overview",
      kind: "snapshots",
      # The comparison with the latest snapshot picked.
      target: "[data-role='snapshot-comparison'] h2"
    },
    %{
      name: "Neuer Snapshot →",
      file: @widgets <> "snapshots.ex",
      msgids: ["New snapshot →"],
      starter: "overview",
      kind: "snapshots",
      target: "#snapshot-create-name",
      form: true,
      new: true
    },
    %{
      name: "Wertpapiere prüfen →",
      file: @overview,
      msgids: ["Check securities →"],
      starter: "overview",
      kind: "data_quality",
      # The securities list's toolbar, the worklist's first element (its
      # table gives way to rows under 560 px).
      target: "#securities-panel > .toolbar"
    },
    %{
      name: "Wechselkurse auf Vermögen abrufen →",
      file: @widgets <> "data_notes.ex",
      msgids: ["Sync exchange rates on Wealth →"],
      place: "body",
      starter: "holdings",
      kind: "data_notes",
      # Wealth, where the remedy „Wechselkurse synchronisieren“ stands: its
      # first figure. The link landing on the remedy itself waits for the
      # pages' sprint (the Sprint 42 plan, „Left out“: the link and the two
      # exchange-rate remedies go with the pages, ADR-0062's amendment of
      # 2026-12-17, point 7).
      target: "#kpi-total"
    },
    %{
      name: "Neue Abrechnung erfassen →",
      file: @widgets <> "tax_budget.ex",
      msgids: ["Record a new statement →"],
      place: "body",
      starter: "taxes",
      kind: "tax_budget",
      target: "#tax-statement-holder",
      form: true
    },
    %{
      name: "Abrechnung erfassen →",
      file: @widgets <> "tax_statements.ex",
      msgids: ["Record a statement →"],
      place: "body",
      starter: "taxes",
      kind: "tax_statements",
      target: "#tax-statement-holder",
      form: true
    },
    %{
      name: "Freistellungsauftrag hinterlegen →",
      file: @widgets <> "tax_statements.ex",
      msgids: ["Record an allowance order →"],
      place: "body",
      starter: "taxes",
      kind: "tax_statements",
      target: "#tax-order-institution",
      form: true,
      # The line that names the taxpayer and the year the order is stored
      # under, in the window with the field (Sprint 42 closing act, UAT
      # F-1).
      beside: "#tax-order-scope"
    },
    %{
      name: "Abrechnungen bearbeiten →",
      file: @widgets <> "tax_statements.ex",
      msgids: ["Edit statements →"],
      starter: "taxes",
      kind: "tax_statements",
      # The page's list „Erfasste Abrechnungen“, where a statement is
      # corrected and deleted.
      target: "#tax-statements h2"
    }
  ]

  setup %{sandbox_owner: owner} = context do
    # The seed and the walk hold the shared connection for longer than the
    # sandbox's two-minute ownership timeout.
    Portfolixir.DataCase.stop_sandbox(owner)
    long_owner = Sandbox.start_owner!(Repo, shared: true, ownership_timeout: 900_000)
    on_exit(fn -> Portfolixir.DataCase.stop_sandbox(long_owner) end)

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

    if context[:new] do
      security = create_security!()
      put_quotes!(security, [{Date.utc_today(), "100"}])
      buy!(base_world(), security)
      Classifications.ensure_builtins()
    else
      seed!()
    end

    # The starters as the boot stores them (Application.after_start/0).
    {:ok, %{stored: stored}} = Starters.seed()
    assert "taxes" in stored and "overview" in stored

    paths =
      Map.new(Dashboards.list_dashboards(), &{&1.template_key, "/dashboards/#{&1.id}"})

    links =
      for link <- @links,
          Map.get(link, :new, false) == Map.get(context, :new, false),
          do: Map.put(link, :dashboard, Map.fetch!(paths, link.starter))

    # "localhost", the endpoint's configured host, so the LiveView socket's
    # origin check passes.
    %{base_url: "http://localhost:#{port}", links: links}
  end

  # User story (plan L3; D-1, point 4):
  # As the operator who clicks a widget's link to do what the widget
  # cannot,
  # I want to land where the link says: the form open with its first field
  # and its label in the window, clear of the bars, drawn and focused, or
  # the editor or list it names in the window,
  # so that I never scroll in search of what the link promised.
  #
  # Acceptance criteria:
  # - Every link the register excuses is followed from a dashboard that
  #   holds its widget, to each place its reasons name, at 393 and 1200 px,
  #   in Inter and in DejaVu Sans, and each arrives; a link that does not is
  #   named with what it found.
  # - A link not found on its dashboard fails, named.
  # - The walk says how many links it followed per width and font, and its
  #   time.
  test "every registered link arrives at its form or its heading", %{
    base_url: base_url,
    links: links
  } do
    assert_arrive(base_url, links)
  end

  @tag :new
  test "a link that leads elsewhere while there is nothing yet arrives there", %{
    base_url: base_url,
    links: links
  } do
    assert_arrive(base_url, links)
  end

  # User story (the story workflow's rules 5 and 13):
  # As the maintainer who trusts the walk,
  # I want a form or a heading that is not shown seen named,
  # so that a walk counting markup cannot pass for one counting what is
  # seen.
  #
  # Acceptance criteria:
  # - On the arrived page, each attack is named for what it does: the
  #   disclosure closed again (the statement panel and the snapshot
  #   form's <details>), the form removed, transparent, in its ground's
  #   colour, clipped away, pushed under the top bar and (at 393 px) under
  #   the tab bar, its label pushed under the top bar (scroll-margin-top
  #   back to the bar's height alone, the first slice's defect), the focus
  #   taken away; and a heading removed, transparent, in its ground's
  #   colour, clipped, under either bar. At 1200 px the bars' attacks
  #   only.
  # - Drawn so that nothing reaches the screen, each named as showing no
  #   ink (Sprint 42 closing act, lens 3 F2): the form or the heading
  #   under `filter: opacity(0)` or a transparent mask, under an opaque
  #   overlay the pointer passes through (the page's, and the form's over
  #   its field alone), the heading under its own opaque `::after`, the
  #   label's text under the label's own `::before`.
  # - The text read where its glyphs stand (lens 3 F3): the label's text in
  #   a span that is hidden, transparent or clear and the heading's text in
  #   a hidden span, named as not drawn or transparent; the heading at 12 %
  #   black and the form at 11 % opacity, named as showing no ink; the
  #   field scaled to 5 %, named as drawn too small.
  # - Nothing taken on trust (lens 3 F4): a labelled field put first in the
  #   form, named as the target not being its form's first field; a
  #   look-alike with the target's id first in the page, named by how many
  #   elements match; the address changed after the arrival, named against
  #   the link's address; at 393 px the link twice in its widget, named.
  # - A link stripped from its dashboard is named as not found.
  test "a form or heading not shown, and a link not found, is named", %{
    base_url: base_url,
    links: links
  } do
    victims = [
      link(links, "Abrechnung erfassen →"),
      link(links, "Neuer Snapshot →", "snapshot_list") |> Map.put(:attacks, ["closed"]),
      link(links, "Ziele bearbeiten →"),
      # The allowance-order form's scope line (UAT F-1), pushed above the
      # window with the label.
      link(links, "Freistellungsauftrag hinterlegen →")
      |> Map.put(:attacks, ["label under the top bar"])
    ]

    result = run!(base_url, "attack", victims)
    read = Map.new(result["attacks"], &{{&1["attack"], &1["link"], &1["width"]}, &1["problems"]})

    IO.puts("widget links attack: #{length(result["attacks"])} cases in #{result["ms"]} ms")

    # Each attack and the words the walk must name it by.
    expected = %{
      "closed" => "is not drawn (",
      "removed" => "is not on the page",
      "transparent" => "is transparent",
      "ground colour" => "in its ground's colour",
      "clipped" => "is clipped away (clip-path",
      "under the top bar" => "lies under the top bar",
      "under the tab bar" => "lies under the tab bar",
      "label under the top bar" => "its label „",
      "unfocused" => "does not have the focus",
      "stale" => "is not found on its dashboard",
      # Sprint 42 closing act, lens 3 F2: drawn invisibly, or covered by
      # what the hit test does not see.
      "filtered" => "shows no ink",
      "masked" => "shows no ink",
      "overlaid" => "shows no ink",
      "field overlaid" => "shows no ink",
      "heading veiled" => "shows no ink",
      "label veiled" => "shows no ink",
      # Sprint 42 closing act, lens 3 F3: the text hidden while its box
      # stays, ink too faint to read, a field too small to see.
      "label text in a hidden span" => "is not drawn (visibility: hidden",
      "label text in a faded span" => "is transparent (opacity",
      "label text in a clear span" => "is transparent (its text colour)",
      "heading text hidden" => "is not drawn (visibility: hidden",
      "heading faint" => "shows no ink",
      "form at 11 %" => "shows no ink",
      "field scaled to 5 %" => "is drawn too small",
      # Sprint 42 closing act, lens 3 F4: another field first, a look-alike
      # first, the address changed, the link twice in its widget.
      "a field before it" => "is not its form's first field",
      "look-alike first" => "elements match it",
      "address changed" => "not at the link's address",
      "twin link" => "links in its widget"
    }

    for {width, victim} <- Map.keys(read) |> Enum.map(&{elem(&1, 2), elem(&1, 1)}) |> Enum.uniq() do
      assert read[{"none", victim, width}] == [],
             "#{victim} at #{width} px did not arrive untouched: " <>
               inspect(read[{"none", victim, width}])
    end

    cases = for {{attack, _name, _width}, _problems} <- read, attack != "none", do: attack

    # Every attack not named by its words, listed at once.
    unnamed =
      for {{attack, name, width}, problems} <- read,
          attack != "none",
          words = Map.fetch!(expected, attack),
          not Enum.any?(problems, &String.contains?(&1, words)),
          do: "„#{attack}“ on „#{name}“ at #{width} px (#{words}): #{inspect(problems)}"

    assert unnamed == [], "attacks the walk did not name:\n" <> Enum.join(unnamed, "\n")

    for {{"label under the top bar", _name, _width}, problems} <- read do
      assert Enum.any?(problems, &(&1 =~ ~r/its label „.*“ (lies under the top bar|is covered)/))
    end

    # The scope line goes with the label (Sprint 42 closing act, UAT F-1).
    for {{"label under the top bar", "Freistellungsauftrag hinterlegen →", width}, problems} <-
          read do
      assert Enum.any?(
               problems,
               &(&1 =~
                   ~r/^#tax-order-scope (lies under the top bar|lies (partly )?outside the window|is covered)/)
             ),
             "the scope line at #{width} px: #{inspect(problems)}"
    end

    # Every attack ran. At 393 px: the form's twenty-two (nine, five since
    # lens 3 F2, five since F3 and three since F4), the disclosure on the
    # snapshot form, the heading's fourteen (six, four since F2, two since
    # F3 and two since F4), the stale link and the twin link (F4); at
    # 1200 px, what the width changes: the top bar over the form, its
    # label and the heading, and the stale link (what hides an element
    # hides it at any width); and the allowance-order form's label pushed
    # under the top bar at both widths (UAT F-1).
    assert cases |> Enum.uniq() |> Enum.sort() == expected |> Map.keys() |> Enum.sort()
    assert length(cases) == 22 + 1 + 14 + 1 + 1 + (2 + 1 + 1) + 2
  end

  # The walk follows every link the register excuses, to each place its
  # reasons name, and only those: a registered link or a reason no walk entry
  # follows, or an entry for one the register no longer holds, fails. A link
  # is its file, its place (the foot, or the body since Sprint 42 T2) and its
  # msgid, each counted (Sprint 42 closing act, lens 3 F4: merged, a foot and
  # a body entry with one label passed for one walk entry); and an entry's
  # kind is the widget its file defines (the overview's card `data_quality`
  # stands in the overview's own LiveView).
  test "the walk's links are the register's" do
    register = registered_links()

    walked =
      for link <- @links,
          msgid <- link.msgids,
          do: {link.file, Map.get(link, :place, "foot"), msgid}

    assert Enum.sort(walked) == Enum.sort(register)

    for link <- @links do
      module = Module.concat(PortfolixirWeb.Dashboard.Widgets, Macro.camelize(link.kind))

      if Code.ensure_loaded?(module) do
        source = module.__info__(:compile)[:source] |> to_string()

        assert String.ends_with?(source, link.file),
               "#{link.kind} is defined in #{source}, not #{link.file}"
      else
        assert link.file == @overview,
               "#{link.kind} has no widget module, and #{link.file} is not the overview"
      end
    end
  end

  # The register's reader (Sprint 42 closing act, lens 3 F4): a msgid that
  # holds „]“ is read, a file's foot and body entries with one label are two
  # links, and a link with two reasons counts twice.
  test "the register's reader keeps every key" do
    source = ~S"""
    @registered %{
      {"lib/a.ex", ["Edit [beta] →"]} => "why",
      {"lib/a.ex", "body", ["Edit [beta] →"]} => "why " <> "too",
      {"lib/b.ex", ["One →", "Two →"]} => "why",
      {"lib/c.ex", ["Edit →"]} => ["the form", "the note " <> "without one"]
    }
    """

    assert Enum.sort(registered_links(source)) ==
             Enum.sort([
               {"lib/a.ex", "foot", "Edit [beta] →"},
               {"lib/a.ex", "body", "Edit [beta] →"},
               {"lib/b.ex", "foot", "One →"},
               {"lib/b.ex", "foot", "Two →"},
               {"lib/c.ex", "foot", "Edit →"},
               {"lib/c.ex", "foot", "Edit →"}
             ])
  end

  # {file, place, msgid} for each link `@registered` holds, once for each of
  # its reasons, read from the register's code (the walk runs apart from
  # test/invariants): each key of its map, `{file, msgids}` for the foot or
  # `{file, "body", msgids}`; a key of another shape fails here.
  defp registered_links(source \\ File.read!(@register)) do
    {_ast, entries} =
      source
      |> Code.string_to_quoted!()
      |> Macro.prewalk([], fn
        {:@, _, [{:registered, _, [{:%{}, _, pairs}]}]} = node, acc ->
          {node, acc ++ pairs}

        node, acc ->
          {node, acc}
      end)

    for {key, reasons} <- entries,
        {file, place, msgids} <- [register_key(key)],
        msgid <- msgids,
        _reason <- List.wrap(reasons) do
      {file, place, msgid}
    end
  end

  defp register_key({file, msgids}) when is_binary(file) and is_list(msgids),
    do: {file, "foot", msgids}

  defp register_key({:{}, _meta, [file, place, msgids]})
       when is_binary(file) and is_binary(place) and is_list(msgids),
       do: {file, place, msgids}

  defp assert_arrive(base_url, links) do
    result = run!(base_url, "walk", links)
    followed = result["followed"]

    IO.puts(
      "widget links: followed #{inspect(followed)} of #{length(links)} each, " <>
        "in #{result["ms"]} ms; the faintest ink seen: " <> inspect(result["faintest"])
    )

    assert result["failures"] == [],
           "Links that do not arrive where the register says:\n" <>
             Enum.map_join(result["failures"], "\n", fn f ->
               "„#{f["link"]}“ (#{f["kind"]}) at #{f["width"]} px in #{f["font"]}" <>
                 " → #{f["arrived"]}: " <> Enum.join(f["problems"], "; ")
             end)

    assert map_size(followed) == 4
    assert Enum.all?(followed, fn {_key, count} -> count == length(links) end)
  end

  defp link(links, name, kind \\ nil) do
    Enum.find(links, &(&1.name == name and (kind == nil or &1.kind == kind)))
  end

  defp run!(base_url, mode, links) do
    payload =
      Enum.map(links, fn link ->
        Map.take(link, [:name, :kind, :dashboard, :target, :form, :focus, :beside, :attacks])
      end)

    {output, status} =
      System.cmd(
        "node",
        [@script, Jason.encode!(%{base_url: base_url, mode: mode, links: payload})],
        stderr_to_stdout: true
      )

    assert status == 0, "the browser run failed:\n" <> output
    result = output |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()
    assert result["ok"] == true, result["error"] || inspect(result)
    result
  end

  defp seed! do
    conflicts = Code.get_compiler_option(:ignore_module_conflict)
    Code.put_compiler_option(:ignore_module_conflict, true)

    try do
      capture_io(fn -> Code.eval_file(@seed) end)
    after
      Code.put_compiler_option(:ignore_module_conflict, conflicts)
    end
  end
end
