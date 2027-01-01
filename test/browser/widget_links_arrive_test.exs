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
  # (priv/demo/finding_surfaces_seed.exs), synthetic all the way down, one
  # world the walk and its own check share. Three need a state: „Neue
  # Abrechnung erfassen →“ shows on a stale statement, which the seed's of
  # last 31 December is by a booking of today, in a year's first days too;
  # „Neuer Snapshot →“ of „Snapshots“ only while no snapshot exists, and
  # „Ziele bearbeiten →“ leads to a second place while the operator has no
  # tree of their own, so both are followed in a world that holds one purchase
  # and nothing else (the module below), and with them what a widget says it
  # lacks (Sprint 46 V7).
  #
  # Excluded from the test job (test/test_helper.exs): run it with
  #
  #     mix test test/browser --only browser
  #
  # async: false -- the sandbox is shared, so the LiveView processes the
  # browser's requests start read the world this test seeds.
  # group: :dashboards -- a create takes the count lock (LockTable row 30).
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, item: 4]
  import Portfolixir.DataCase, only: [setup_sandbox: 1]
  import Portfolixir.WorldFixtures, only: [book_cash!: 5]

  import PortfolixirWeb.BrowserWalk,
    only: [hold_sandbox!: 2, keep_derived!: 0, run!: 2, serve!: 0]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Starters
  alias Portfolixir.LibSource
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Snapshots
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 900_000

  @script Path.expand("widget_links_arrive.js", __DIR__)
  @register "test/invariants/widget_foot_links_test.exs"

  # Each link the register excuses: the German label the operator clicks,
  # the register's kind and label, the starter that holds the kind (`links!/1`
  # makes a dashboard for the one on no starter),
  # and what it arrives at: a form's first field (`form: true`), with the
  # line the form names its scope by (`beside`), or the heading or first
  # element of the editor or list its reason names.
  # `new: true` follows it where the operator has made one purchase and
  # nothing else. A link the register gives two reasons has an entry for each.
  @links [
    %{
      name: "Ziele bearbeiten →",
      label: "Edit targets →",
      starter: "overview",
      kind: "allocation_drift",
      # The plan editor „Soll-Plan“, which the page focuses (S42 L2).
      target: "#soll-editor-heading",
      focus: true
    },
    %{
      name: "Ziele bearbeiten →",
      label: "Edit targets →",
      starter: "overview",
      kind: "allocation_drift",
      # On a built-in tree the note in the editor's place, which the page
      # focuses. Its ring keeps 6 px from its words (without the note's
      # padding: 2 px beside them, 4 px above).
      target: "#builtin-plan-note",
      focus: true,
      ring: 6,
      new: true
    },
    %{
      name: "Regeln bearbeiten →",
      label: "Edit rules →",
      starter: "risk",
      kind: "own_rules",
      # Risk's section „Eigene Regeln“, where a rule is added and changed.
      target: "#policy-rules-title"
    },
    %{
      name: "Neuer Snapshot →",
      label: "New snapshot →",
      starter: "snapshots",
      kind: "snapshot_list",
      target: "#snapshot-create-name",
      form: true
    },
    %{
      name: "Vergleichen →",
      label: "Compare →",
      starter: "overview",
      kind: "snapshots",
      # The comparison with the latest snapshot picked.
      target: "[data-role='snapshot-comparison'] h2"
    },
    %{
      name: "Neuer Snapshot →",
      label: "New snapshot →",
      starter: "overview",
      kind: "snapshots",
      target: "#snapshot-create-name",
      form: true,
      new: true
    },
    %{
      name: "Wertpapiere prüfen →",
      label: "Check securities →",
      starter: "overview",
      kind: "data_quality",
      # The securities list's toolbar, the worklist's first element (its
      # table gives way to rows under 560 px).
      target: "#securities-panel > .toolbar"
    },
    %{
      name: "Wechselkurse nachladen →",
      label: "Fetch exchange rates →",
      starter: "holdings",
      kind: "data_notes",
      # The section „Wechselkurse“ of Accounts & depots, at its two fetches.
      target: "#exchange-rates h2"
    },
    %{
      name: "Neue Abrechnung erfassen →",
      label: "Record a new statement →",
      starter: "taxes",
      kind: "tax_budget",
      target: "#tax-statement-holder",
      form: true
    },
    %{
      name: "Abrechnung erfassen →",
      label: "Record a statement →",
      starter: "taxes",
      kind: "tax_statements",
      target: "#tax-statement-holder",
      form: true
    },
    %{
      name: "Freistellungsauftrag hinterlegen →",
      label: "Record an allowance order →",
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
      label: "Edit statements →",
      starter: "taxes",
      kind: "tax_statements",
      # The page's list „Erfasste Abrechnungen“, where a statement is
      # corrected and deleted.
      target: "#tax-statements h2"
    },
    %{
      name: "Fenster bearbeiten →",
      label: "Edit windows →",
      starter: "risk",
      kind: "crash_section",
      # Risk, whose section „Crashes“ holds the windows' forms and stands
      # further down: the link lands at the page's head, on its first section.
      target: "#policy-rules-title"
    },
    %{
      name: "Wechselkurse nachladen →",
      label: "Fetch exchange rates →",
      starter: "cashflow",
      kind: "income",
      # „Konten & Depots“, whose section „Wechselkurse“ fetches the rates a
      # booking had none of.
      target: "#exchange-rates"
    },
    %{
      name: "Wechselkurse nachladen →",
      label: "Fetch exchange rates →",
      starter: "cashflow",
      kind: "external_flows",
      target: "#exchange-rates"
    },
    %{
      name: "Wechselkurse nachladen →",
      label: "Fetch exchange rates →",
      starter: "cashflow",
      kind: "costs",
      target: "#exchange-rates"
    },
    %{
      name: "Wechselkurse nachladen →",
      label: "Fetch exchange rates →",
      starter: "cashflow",
      kind: "realized_gains",
      target: "#exchange-rates"
    },
    %{
      name: "Alle Kennzahlen → Bestände",
      label: "All key figures → Holdings",
      starter: "allocation_targets",
      kind: "wealth_key_figures",
      # The dashboard „Bestände“, whose first widget holds every key figure.
      target: "#dashboard-wealth-key-figures h2"
    },
    %{
      name: "Buchungen bearbeiten →",
      label: "Edit transactions →",
      # On no starter: a dashboard of its own (`links!/1`).
      starter: "trades",
      kind: "trading_activity",
      # The list where a booking is corrected and deleted.
      target: "#transaction-history-heading"
    },
    # What a widget lacks (Sprint 46 V7), each where it is entered.
    %{
      name: "Ziele bearbeiten →",
      label: "Edit targets →",
      starter: "overview",
      kind: "off_target",
      # As „Allokation und Drift“ leads there: the note of the built-in tree.
      target: "#builtin-plan-note",
      focus: true,
      ring: 6,
      new: true
    },
    %{
      name: "Regeln bearbeiten →",
      label: "Edit rules →",
      starter: "risk",
      kind: "asset_class_limits",
      target: "#policy-rules-title",
      new: true
    },
    %{
      name: "Wertpapiere bearbeiten →",
      label: "Edit securities →",
      starter: "overview",
      kind: "bitcoin_cycle",
      target: "#securities-panel > .toolbar",
      new: true
    },
    %{
      name: "Crash-Benchmark wählen →",
      label: "Choose crash benchmark →",
      starter: "missing",
      kind: "crash_chart",
      target: "#risk-crashes-title",
      new: true
    },
    %{
      name: "Crash-Benchmark wählen →",
      label: "Choose crash benchmark →",
      starter: "missing",
      kind: "dips",
      target: "#risk-crashes-title",
      new: true
    },
    %{
      name: "Neuer Snapshot →",
      label: "New snapshot →",
      starter: "snapshots",
      kind: "snapshot_comparison",
      target: "#snapshot-create-name",
      form: true,
      new: true
    },
    %{
      name: "Abrechnung erfassen →",
      label: "Record a statement →",
      starter: "taxes",
      kind: "tax_budget",
      target: "#tax-statement-holder",
      form: true,
      new: true
    }
    | for(
        kind <- ~w(sale_review income external_flows costs realized_gains sale_hindsight),
        do: %{
          name: "Transaktion erfassen →",
          label: "Record transaction →",
          starter: if(kind == "sale_review", do: "overview", else: "cashflow"),
          kind: kind,
          # The button that opens the booking form.
          target: "#open-booking",
          new: true
        }
      )
  ]

  setup_all do
    base_url = served!()
    ReviewSeedBoard.load_seed!()
    interest_today!()
    unrated_fee!()
    keep_derived!()
    links = links!(false)

    # A list long enough for the form over it to reach the window's top,
    # where only its scroll margin keeps it clear of the bar.
    for days <- 91..110 do
      attrs = %{name: "Stand vor #{days} Tagen", as_of: Date.add(Clock.today(), -days)}
      {:ok, _snapshot} = Snapshots.create_snapshot(Actor.owner_ui(), attrs)
    end

    victims = [
      link(links, "Abrechnung erfassen →"),
      link(links, "Neuer Snapshot →", "snapshot_list") |> Map.put(:attacks, ["closed"]),
      link(links, "Ziele bearbeiten →"),
      # The allowance-order form's scope line (UAT F-1), pushed above the
      # window with the label.
      link(links, "Freistellungsauftrag hinterlegen →")
      |> Map.put(:attacks, ["label under the top bar"])
    ]

    %{links: links, result: follow!(base_url, links, victims)}
  end

  defp interest_today! do
    cash = hd(Portfolios.list_cash_accounts())

    book_cash!(%{portfolio: %{id: cash.portfolio_id}, cash: cash}, "interest", "1", Clock.today(),
      currency_code: cash.currency_code
    )
  end

  # „Kosten“ shows its link for a cost no rate converts, which the seed has
  # none of: a fee on its dollar account, whose rate is not stored.
  defp unrated_fee! do
    cash = Enum.find(Portfolios.list_cash_accounts(), &(&1.currency_code == "USD"))

    book_cash!(%{portfolio: %{id: cash.portfolio_id}, cash: cash}, "fee", "1", Clock.today(),
      currency_code: "USD"
    )
  end

  @doc "The app served for one world of this file, which holds the sandbox."
  def served! do
    hold_sandbox!(setup_sandbox(%{async: false}), 900_000)
    serve!()
  end

  @doc """
  The links followed in a world, `new` in the one that holds one purchase, each
  with its dashboard's address: the starters, stored as the boot stores them
  (Application.after_start/0).
  """
  def links!(new) do
    {:ok, %{stored: stored}} = Starters.seed()
    assert "taxes" in stored and "overview" in stored

    trades = dashboard!("Trades", [item("trading_activity", "L", 1, 1)])
    missing = dashboard!("Missing", [item("crash_chart", "XL", 1, 1), item("dips", "L", 1, 7)])

    paths =
      Dashboards.list_dashboards()
      |> Map.new(&{&1.template_key, "/dashboards/#{&1.id}"})
      |> Map.put("trades", "/dashboards/#{trades.id}?period=max")
      |> Map.put("missing", "/dashboards/#{missing.id}")

    for link <- @links,
        Map.get(link, :new, false) == new,
        do: Map.put(link, :dashboard, Map.fetch!(paths, link.starter))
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
  # - The note in the editor's place draws its focus ring, clear of its
  #   words and of the warning under it.
  # - A link not found on its dashboard fails, named.
  # - The walk says how many links it followed per width and font, and its
  #   time.
  test "every registered link arrives at its form or its heading", %{
    links: links,
    result: result
  } do
    assert_arrive(result, links)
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
  # - Each attack is taken back before the next; one that is not is named.
  test "a form or heading not shown, and a link not found, is named", %{result: result} do
    read = Map.new(result["attacks"], &{{&1["attack"], &1["link"], &1["width"]}, &1["problems"]})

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
  # follows, or an entry for one the register no longer holds, fails.
  test "the walk's links are the register's" do
    assert Enum.sort(Enum.map(@links, &{&1.kind, &1.label})) == Enum.sort(registered_links())
  end

  # `{kind, label}` of each link `@registered` holds, once for each of its
  # reasons, read from the register's code (the walk runs apart from
  # test/invariants).
  defp registered_links do
    {:%{}, _meta, entries} =
      @register
      |> LibSource.read!()
      |> LibSource.parse!()
      |> LibSource.attributes()
      |> Map.get(:registered)

    Enum.flat_map(entries, fn {{kind, label}, {_file, reasons}} ->
      List.duplicate({kind, label}, reasons |> List.wrap() |> length())
    end)
  end

  @doc "Asserts that every link of a world was followed and arrived."
  def assert_arrive(result, links) do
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

  @doc "Follows a world's links and, with `victims`, attacks where those arrive."
  def follow!(base_url, links, victims \\ nil) do
    result = run!(@script, %{base_url: base_url, links: links, victims: victims})
    assert result["ok"] == true, result["error"] || inspect(result)
    result
  end
end

defmodule PortfolixirWeb.Browser.WidgetLinksArriveNewTest do
  # The links that lead elsewhere while there is nothing yet, followed in a
  # world that holds one purchase and nothing else (see the module above).
  # async: false, group: :dashboards -- as above.
  use ExUnit.Case, async: false, group: :dashboards

  import Portfolixir.WorldFixtures,
    only: [base_world: 0, buy!: 2, create_security!: 0, put_quotes!: 2]

  alias Portfolixir.Classifications
  alias PortfolixirWeb.Browser.WidgetLinksArriveTest, as: Walk

  @moduletag :browser
  @moduletag timeout: 900_000

  # User story: the first of the module above, for the operator who has only
  # just begun.
  test "a link that leads elsewhere while there is nothing yet arrives there" do
    base_url = Walk.served!()
    security = create_security!()
    put_quotes!(security, [{Date.utc_today(), "100"}])
    buy!(base_world(), security)
    Classifications.ensure_builtins()

    links = Walk.links!(true)
    base_url |> Walk.follow!(links) |> Walk.assert_arrive(links)
  end
end
