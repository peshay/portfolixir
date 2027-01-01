defmodule Portfolixir.Invariants.WidgetFootLinksTest do
  # A widget stands for itself (idea I67; ADR-0062's amendment of 2026-12-13,
  # the addition of 2026-12-15, point 7, and of 2026-12-17, point 3): its foot
  # leads to no other screen's view of what it draws, and a link that stays
  # leads to what a widget, which is one read, cannot do, a form or a worklist,
  # and is named for it. Each such link is registered here with its reason; a
  # row's link to its security, named by the security, is none.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, every_kind_stacked: 0]
  import Portfolixir.RegistryAssertions, only: [assert_registry: 3]
  import Portfolixir.TaxFixtures, only: [statement!: 4]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 0,
      base_world: 1,
      book_cash!: 5,
      buy!: 3,
      cash!: 3,
      create_security!: 0,
      create_security!: 1,
      deposit!: 4,
      policy_rule!: 3,
      put_quotes!: 2,
      sell!: 3,
      unique: 1
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Crashes
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios.Snapshots
  alias Portfolixir.SourceAliases
  alias PortfolixirWeb.TemplateTree

  # What the data notes and the sections of „Cashflow“ leave out for want of a rate.
  @section "live/dashboard/widgets/cashflow_section.ex"
  @rates "the section „Exchange rates“ of „Accounts & depots“ (/portfolios#exchange-rates), whose " <>
           "buttons fetch today's rates and the historical ones: the write that brings what is named into " <>
           "the figures"

  # What a widget with nothing to show says it lacks (Sprint 46 V7).
  @missing "live/dashboard/missing.ex"
  @record "with nothing booked that the widget reads, the Transactions page (/transactions), whose " <>
            "head holds the button „Transaktion erfassen“: the form that books the first"
  @benchmark "with no crash benchmark chosen, Risk's section „Crashes“ (/risk#risk-crashes), which " <>
               "holds the form that chooses it"

  # {the widget's kind, the link's words} => {the file that draws it, why the
  # widget may lead there}. A link that leads to more than one place has a
  # reason for each, as a list; test/browser/widget_links_arrive_test.exs
  # reads this map and follows each link to each of them.
  @registered %{
    {"allocation_drift", "Edit targets →"} =>
      {"live/dashboard/widgets/allocation_drift.ex",
       [
         "the plan editor „Soll-Plan“ on the classification's page, for the tree and the view " <>
           "the widget measures (/classifications/:id?view=…&form=plan): the form that changes " <>
           "the targets the drift is measured against, and makes the first plan",
         "on a built-in tree, which has no editor, the note in the editor's place that names " <>
           "the API and the agent as the doors that write its plan (S42 closing act, lens 2 F5)"
       ]},
    {"trading_activity", "Edit transactions →"} =>
      {"live/dashboard/widgets/trading_activity.ex",
       "the Transactions page (/transactions): the list with the forms that correct and delete a " <>
         "booking the widget counts"},
    {"off_target", "Edit targets →"} =>
      {@missing,
       "with no target set, where „Allokation und Drift“ leads to set one, by the same function: " <>
         "the plan editor, or on a built-in tree the note in its place"},
    {"asset_class_limits", "Edit rules →"} =>
      {@missing,
       "Risk's rule editor: a cap counts for one request to the API, and the form that keeps a " <>
         "line of the operator's own is the rule's"},
    {"bitcoin_cycle", "Edit securities →"} =>
      {@missing,
       "with no security that shows the cycle view, the securities list, whose form of a security " <>
         "holds the halving chain the view comes with"},
    {"crash_chart", "Choose crash benchmark →"} => {@missing, @benchmark},
    {"dips", "Choose crash benchmark →"} => {@missing, @benchmark},
    {"snapshot_comparison", "New snapshot →"} =>
      {@missing,
       "with no snapshot yet, the page with its form „Neuer Snapshot“ open " <>
         "(/snapshots?form=new), the form that stores the first"},
    {"sale_review", "Record transaction →"} => {@missing, @record},
    {"income", "Record transaction →"} => {@missing, @record},
    {"external_flows", "Record transaction →"} => {@missing, @record},
    {"costs", "Record transaction →"} => {@missing, @record},
    {"realized_gains", "Record transaction →"} => {@missing, @record},
    {"sale_hindsight", "Record transaction →"} => {@missing, @record},
    {"own_rules", "Edit rules →"} =>
      {"live/dashboard/widgets/own_rules.ex",
       "Risk's rule editor: a form that adds, changes and deletes the own rules the widget measures"},
    {"snapshot_list", "New snapshot →"} =>
      {"live/dashboard/widgets/snapshot_list.ex",
       "the Snapshots page with its form „Neuer Snapshot“ open (/snapshots?form=new): the " <>
         "form that stores a new snapshot"},
    {"snapshots", "Compare →"} =>
      {"live/dashboard/widgets/snapshots.ex",
       "Snapshots' comparison with the latest snapshot picked, a form that picks another to " <>
         "compare"},
    {"snapshots", "New snapshot →"} =>
      {"live/dashboard/widgets/snapshots.ex",
       "with no snapshot yet, the page with its form „Neuer Snapshot“ open " <>
         "(/snapshots?form=new), the form that stores the first"},
    {"data_quality", "Check securities →"} =>
      {"live/dashboard_live.ex",
       "the securities list filtered to the held ones: a worklist where each finding is fixed"},
    {"data_notes", "Fetch exchange rates →"} => {"live/dashboard/widgets/data_notes.ex", @rates},
    {"tax_budget", "Record a new statement →"} =>
      {"live/dashboard/widgets/tax_budget.ex",
       "the Tax page with its statement form open for the widget's taxpayer and year " <>
         "(/tax?form=statement): the form that records the statement the stale budget lacks"},
    {"tax_budget", "Record a statement →"} =>
      {"live/dashboard/widgets/tax_budget.ex",
       "with no statement for the year, the Tax page with its statement form open for the " <>
         "widget's taxpayer and year (/tax?form=statement): the form that records it"},
    {"tax_statements", "Record a statement →"} =>
      {"live/dashboard/widgets/tax_statements.ex",
       "the Tax page with its statement form open for the widget's taxpayer and year " <>
         "(/tax?form=statement): the form that records a statement"},
    {"tax_statements", "Record an allowance order →"} =>
      {"live/dashboard/widgets/tax_statements.ex",
       "the Tax page with its allowance-order form open for the widget's taxpayer and year " <>
         "(/tax?form=order): the form that stores an allowance order"},
    {"tax_statements", "Edit statements →"} =>
      {"live/dashboard/widgets/tax_statements.ex",
       "the Tax page for the widget's taxpayer and year, where a statement is corrected and " <>
         "deleted from its row's menu and the stored allowance orders stand: forms a widget, " <>
         "one read, cannot hold"},
    {"crash_section", "Edit windows →"} =>
      {"live/risk/crash_section.ex",
       "Risk, whose section „Crashes“ holds the forms that name, add, change and delete a " <>
         "crash window and choose the benchmark"},
    {"income", "Fetch exchange rates →"} => {@section, @rates},
    {"external_flows", "Fetch exchange rates →"} => {@section, @rates},
    {"costs", "Fetch exchange rates →"} => {@section, @rates},
    {"realized_gains", "Fetch exchange rates →"} => {@section, @rates},
    {"summary_line", "All key figures → Holdings"} =>
      {"live/dashboard/widgets/summary_line.ex",
       "open: Holdings' key figures, which the widget „Kennzahlen“ draws too. The line " <>
         "stood with its link on a page before the rule; the link's place on a dashboard is " <>
         "the owner's to decide"}
  }

  # The texts with an arrow in a widget's source that name no link.
  @rates_place "where the missing rates are fetched, in words: the page and its section"
  @no_link %{
    {@missing, "Import bookings →"} =>
      "in the preview alone, which draws no widget while nothing is booked: the import, where a " <>
        "first ledger comes from",
    {"live/dashboard_live.ex",
     "%{count} sale with no stored rate on its close date is left out of the trades: %{securities} Historical rates are fetched under Accounts & depots → “Exchange rates”."} =>
      @rates_place,
    {"live/dashboard_live.ex",
     "%{count} sale with no stored rate on its close date is left out of the trades: %{securities}. Historical rates are fetched under Accounts & depots → “Exchange rates”."} =>
      @rates_place,
    {"live/dashboard_live.ex",
     "Historical rates are fetched under Accounts & depots → “Exchange rates”."} => @rates_place,
    {"live/dashboard/widgets/realized_gains.ex", "Bought → sold"} =>
      "a column's heading: from the day of purchase to the day of the sale",
    {"live/dashboard/widgets/snapshot_comparison.ex",
     "Buy-and-hold of the holdings frozen on %{date}: %{then} → %{today} %{currency}"} =>
      "a value then and the value today",
    {"live/risk/crash_section.ex", "Price return high → low, EUR"} =>
      "a column's heading: from the high to the low",
    {"live/risk/crash_section.ex",
     "Rule: high → low in the crash benchmark's close, a dip from 5%, a crash from 10% · crash benchmark"} =>
      "the detection rule in words: from the high to the low"
  }

  @web "lib/portfolixir_web/"

  # User story:
  # As the owner who wants a widget to stand for itself,
  # I want each link a widget draws held to the register above,
  # so that no kind leads to another screen's view of what it draws, and the
  # links that stay lead to a form or a worklist, named for what is done there.
  #
  # Acceptance criteria:
  # - Every kind in every size it takes is drawn, over one purchase and over a
  #   world that gives each registered link its reason. A link in the foot, and
  #   any link of a tile whose words or label hold an arrow, is registered for
  #   its kind, whatever component draws it.
  # - Each registered link is drawn, and once in a tile: two with the same words
  #   would be one entry for two places.
  test "each link a widget draws is registered, and drawn", %{conn: conn} do
    world = base_world()
    security = create_security!()
    put_quotes!(security, [{Date.add(Clock.today(), -60), "100"}, {Clock.today(), "104"}])
    buy!(world, security, date: Date.add(Clock.today(), -60))
    after_one_purchase = pages(conn, "One purchase")

    find_fault!(world, security)
    links = links(after_one_purchase ++ pages(conn, "Findings"))

    assert_registry(
      for({_tile, link} <- links, do: link),
      Map.new(@registered, fn {link, {_file, reasons}} -> {link, reasons(reasons)} end),
      "links of a widget to another screen"
    )

    assert twice(links) == []
  end

  # User story:
  # As the maintainer adding a link that a widget draws in one state only,
  # I want it found in the source as well,
  # so that it is registered though neither of the two worlds above draws it.
  #
  # Acceptance criteria:
  # - Every translated text with an arrow, in any form of gettext the extraction
  #   knows, that stands in the dashboard's page, a widget's module or a part of
  #   another screen a widget draws, is a registered link's or listed as none.
  # - Every link handed to a frame's foot is named by such a text in each branch
  #   of its label, so that a name that shows in one state only is registered too.
  test "each text with an arrow in a widget's source is a registered link's, or no link's" do
    sources = sources()
    assert "live/risk/crash_section.ex" in sources

    links = for {{_kind, words}, {file, why}} <- @registered, do: {{file, words}, reasons(why)}

    assert_registry(
      for({file, _words} = text <- texts("priv/gettext/default.pot"), file in sources, do: text),
      links |> Map.new() |> Map.merge(@no_link),
      "texts with an arrow in a widget's source"
    )

    unnamed =
      for file <- sources, tag <- unnamed(LibSource.read!(@web <> file)), do: "#{file}: #{tag}"

    assert unnamed == [], "a foot's link without an arrow:\n" <> Enum.join(unnamed, "\n")
  end

  test "a drawn link is read with its kind, and one drawn twice in a tile is named" do
    [tile] =
      links =
      links([
        document("""
        <section data-widget-kind="movers">
          <a href="/securities/1">Synthetic AG</a>
          <a href="/securities">Full table → <b>Securities</b></a>
          <a href="/risk" aria-label="Details in Risk →">Details</a>
          <footer class="widget__foot"><a href="/risk">Risk</a><a href="/risk">Risk</a></footer>
        </section>
        """)
      ])
      |> Enum.group_by(&elem(&1, 0))
      |> Map.values()

    assert tile |> Enum.map(&elem(&1, 1)) |> Enum.sort() == [
             {"movers", "Details in Risk → Details"},
             {"movers", "Full table → Securities"},
             {"movers", "Risk"},
             {"movers", "Risk"}
           ]

    assert links |> List.flatten() |> twice() == [{"movers", "Risk"}]
  end

  test "a text with an arrow is read in each form of gettext, at every place it stands" do
    texts =
      texts_of(
        Expo.PO.parse_string!("""
        #: lib/portfolixir_web/live/a.ex:1
        #: lib/portfolixir_web/live/b.ex:2 lib/portfolixir_web/live/b.ex:9
        msgctxt "crash"
        msgid "All %{count} positions "
        "in Accounts →"
        msgstr ""

        #: lib/portfolixir_web/live/c.ex:3
        msgid "One trade → Cash flow"
        msgid_plural "%{count} trades"
        msgstr[0] ""
        msgstr[1] ""

        #: lib/portfolixir_web/live/d.ex:4
        msgid "Name"
        msgstr ""
        """)
      )

    assert texts == [
             {"live/a.ex", "All %{count} positions in Accounts →"},
             {"live/b.ex", "All %{count} positions in Accounts →"},
             {"live/c.ex", "One trade → Cash flow"}
           ]
  end

  # {what a template passes its frame's foot, the template, the links of it that
  # no arrow names}
  @templates [
    {"a frame's link named with an arrow, on lines of its own",
     ~S'''
     <Widget.frame action_href="/tax" action_label={
         gettext("Edit statements →")
       }></Widget.frame>
     ''', []},
    {"a frame's link without words, before one with them",
     ~S'''
     <Widget.frame action_href="/tax"></Widget.frame>
     <Widget.frame action_href="/tax" action_label={gettext("Edit statements →")}></Widget.frame>
     ''', ["Widget.frame"]},
    {"a frame's link without an arrow, its attributes a map",
     ~S'''
     <Widget.frame id="x" {%{action_href: "/risk", action_label: gettext("Risk")}} />
     <Widget.frame {%{action_href: "/tax", action_label: gettext("Tax →"), title: gettext("Tax")}} />
     ''', ["Widget.frame"]},
    {"a frame's label with an arrow in one branch alone, and one with it in both",
     ~S'''
     <Widget.frame
       action_href="/tax"
       action_label={if length(@holders) > 9, do: gettext("Taxes"), else: gettext("Edit →")}
     ></Widget.frame>
     <Widget.frame
       title={gettext("Taxes")}
       action_href="/tax"
       action_label={if @latest, do: gettext("Compare →"), else: gettext("New snapshot →")}
     />
     ''', ["Widget.frame"]},
    {"a frame's label without an arrow, over a body with one",
     ~S'''
     <Widget.frame action_href="/risk" action_label={gettext("Risk")}>
       <a href="/tax?form=statement"><%= gettext("Record a statement →") %></a>
     </Widget.frame>
     ''', ["Widget.frame"]},
    {"a frame's label with an arrow, over a body without one",
     ~S'''
     <Widget.frame action_href="/tax" action_label={gettext("Edit statements →")}>
       <p><%= gettext("No statement yet") %></p>
     </Widget.frame>
     ''', []},
    {"a label no translation holds",
     ~S'''
     <Widget.frame action_href="/risk" action_label="Risk →" />
     <Widget.frame action_href="/risk" action_label={@label} />
     ''', ["Widget.frame", "Widget.frame"]},
    {"a text with its context, and one with its count",
     ~S'''
     <Widget.frame action_href="/risk" action_label={pgettext("crash", "Windows →")} />
     <Widget.frame action_href="/risk" action_label={
       ngettext("One window →", "%{count} windows →", @count)
     } />
     ''', []},
    {"an attribute that is only read",
     ~S'''
     <a :if={@action_href} href={@action_href}><%= @action_label %></a>
     ''', []},
    {"the warning line's link, and a warning without one",
     ~S'''
     <:warning href="/portfolios" link={gettext("Accounts")}>x</:warning>
     <:warning href="/portfolios" link={gettext("Fetch exchange rates →")}>x</:warning>
     <:warning role="apart"><%= gettext("apart") %></:warning>
     ''', [":warning"]},
    {"links in the foot and the scope, and one in the body",
     ~S'''
     <:foot><span><.link navigate="/risk"><%= gettext("Risk") %></.link></span></:foot>
     <:scope :if={@ready}><a href="/snapshots"><%= gettext("To the snapshots →") %></a></:scope>
     <a href={"/securities/#{@id}"}><%= @security.name %></a>
     ''', [".link"]},
    {"a foot's link with an arrow in one branch alone, one named by its label",
     ~S'''
     <:foot>
       <a href="/risk"><%= if @open, do: gettext("Risk"), else: gettext("Windows →") %></a>
       <a href="/tax" aria-label={gettext("Edit statements →")}><i class="icon"></i></a>
     </:foot>
     ''', ["a"]}
  ]

  test "a link handed to the foot without an arrow is named" do
    misread =
      for {what, template, expected} <- @templates,
          found = unnamed(~s|def x(assigns) do\n~H"""\n#{template}"""\nend|),
          found != expected,
          do: "#{what}: #{inspect(found)}"

    assert misread == [], Enum.join(misread, "\n")
  end

  # -- what a tile draws ----------------------------------------------------------

  # A snapshot to compare with, a rule, a holding without a price, a balance
  # without a rate, a statement of last year and a crash window.
  defp find_fault!(world, security) do
    owner = Actor.owner_ui()
    today = Clock.today()

    {:ok, _snapshot} =
      Snapshots.create_snapshot(owner, %{name: unique("Synthetic"), as_of: today})

    policy_rule!(world, "Synthetic cap", %{
      subject_type: "security",
      security_id: security.id,
      measure: "weight",
      kind: "cap",
      threshold: "10",
      severity: "hard"
    })

    buy!(world, create_security!(), date: Date.add(today, -30))
    dollars = %{world | cash: cash!(world.portfolio, "Synthetic Dollars", "USD")}
    deposit!(dollars, "250", Date.add(today, -30), currency: "USD")
    abroad = create_security!(currency: "USD")
    depot = base_world(name: "Synthetic Abroad", cash_name: "Synthetic USD", cash_currency: "USD")
    buy!(depot, abroad, date: Date.add(today, -30), currency: "USD")
    sell!(depot, abroad, date: Date.add(today, -20), currency: "USD")
    book_cash!(dollars, "interest", "3", Date.add(today, -30), currency_code: "USD")
    book_cash!(dollars, "fee", "1", Date.add(today, -30), currency_code: "USD")

    # Of last year, the year the tax widgets open on, and stale on each of its
    # days: 370 days before the first days of a year lay in the year before it.
    statement!("Synthetic Holder", "Example Bank", Date.new!(today.year - 1, 1, 15), %{
      allowance_granted: "1000.00",
      allowance_used: "400.00"
    })

    {:ok, _window} =
      Crashes.create_manual_window(owner, %{
        "name" => "Synthetic Crash",
        "start" => Date.to_iso8601(Date.add(today, -50)),
        "trough" => Date.to_iso8601(Date.add(today, -40))
      })
  end

  # Every kind in every size a layout takes (`full` is none), on as few
  # dashboards as its caps allow, each once its reads have landed.
  defp pages(conn, name) do
    for {layout, n} <- Enum.with_index(every_kind_stacked(), 1),
        do: conn |> open("/dashboards/#{dashboard!("#{name} #{n}", layout).id}") |> document()
  end

  # Each link of the tiles in `docs` that leads to another screen, as
  # `{tile, {kind, words}}`: a link of the foot, and any whose words or label
  # hold an arrow.
  defp links(docs) do
    for doc <- List.wrap(docs),
        tile <- Floki.find(doc, "section[data-widget-kind]"),
        [kind] = Floki.attribute(tile, "data-widget-kind"),
        id = make_ref(),
        foot = Floki.find(tile, ".widget__foot a[href]"),
        link <- Floki.find(tile, "a[href]"),
        words = Enum.join(Floki.attribute(link, "aria-label") ++ [text(link)], " "),
        link in foot or words =~ "→",
        do: {id, {kind, words}}
  end

  defp twice(links), do: Enum.uniq(for({_tile, link} <- links -- Enum.uniq(links), do: link))

  # -- what the source holds ------------------------------------------------------

  # The dashboard's page, the widgets' modules, and the parts of another screen
  # (a module in a folder of `live/`) that one of them names.
  defp sources do
    own = [@web <> "live/dashboard_live.ex" | Path.wildcard(@web <> "live/dashboard/**/*.ex")]

    parts =
      for path <- own,
          module <- path |> LibSource.read!() |> SourceAliases.references(),
          source = module |> Module.concat() |> source(),
          source =~ ~r{\A#{@web}live/\w+/},
          do: source

    Enum.uniq(for path <- own ++ parts, do: String.replace_prefix(path, @web, ""))
  end

  defp source(module) do
    if Code.ensure_loaded?(module),
      do: module.module_info(:compile)[:source] |> to_string() |> Path.relative_to_cwd(),
      else: ""
  end

  # `{file, words}` of each translated text with an arrow, as the extraction
  # wrote it to `catalog`; `mix gettext.extract --check-up-to-date` holds that
  # it is what the source says.
  defp texts(catalog), do: catalog |> Expo.PO.parse_file!() |> texts_of()

  defp texts_of(messages) do
    for message <- messages.messages,
        words = IO.iodata_to_binary(message.msgid),
        Enum.join([words, message |> Map.get(:msgid_plural, "") |> IO.iodata_to_binary()]) =~ "→",
        {file, _line} <- List.flatten(message.references),
        uniq: true,
        do: {String.replace_prefix(file, @web, ""), words}
  end

  # The tags of `source` that hand the foot a link not named by an arrow: a
  # frame with an `action_href`, the warning line with an address, and a link in
  # one of the foot's slots.
  @passes_link ~r/(?<![\w@.:])action_href\s*[=:]/

  defp unnamed(source) do
    for {_function, tags} <- TemplateTree.templates(source),
        {_id, tag} <- Enum.sort_by(tags, &elem(&1, 0)),
        name <- names(tag, tags),
        not arrow?(name),
        do: tag.tag
  end

  # The name of the link `tag` hands the foot, as the code that writes it; none
  # for a tag that hands it no link.
  defp names(tag, tags) do
    cond do
      tag.raw =~ @passes_link -> [frame_label(tag)]
      tag.tag == ":warning" and is_map_key(tag.attrs, "href") -> [tag.attrs["link"] || ""]
      foot_link?(tag, tags) -> [Enum.join([tag.attrs["aria-label"] | inside(tag, tags)])]
      true -> []
    end
  end

  # The frame's own `action_label`, an attribute or an entry of the map its
  # attributes are passed as.
  defp frame_label(%{attrs: %{"action_label" => label}}), do: label

  defp frame_label(%{raw: raw}) do
    with [map] <- Regex.run(~r/%\{.*\}(?=\})/s, raw), {:ok, tree} <- Code.string_to_quoted(map) do
      for {:action_label, label} <- LibSource.nodes(tree), into: "", do: Macro.to_string(label)
    else
      _none -> ""
    end
  end

  defp foot_link?(tag, tags) do
    Enum.any?(~w(href navigate patch), &is_map_key(tag.attrs, &1)) and
      Enum.any?(TemplateTree.ancestors(tag, tags), &(&1.tag in ~w(:foot :scope :warning)))
  end

  defp inside(tag, tags) do
    for node <- [tag | TemplateTree.descendants(tag, tags)],
        {:text, text} <- node.children,
        do: text
  end

  # Whether each text a form of gettext translates in `code` holds an arrow, a
  # text's context and plural read with it, and there is one.
  @translated ~r/gettext\(\s*((?:"(?:[^"\\]|\\.)*"[\s,]*)+)/

  defp arrow?(code) do
    texts = Regex.scan(@translated, code, capture: :all_but_first)
    texts != [] and Enum.all?(texts, fn [text] -> text =~ "→" end)
  end

  defp reasons(reasons), do: reasons |> List.wrap() |> Enum.join("; ")
end
