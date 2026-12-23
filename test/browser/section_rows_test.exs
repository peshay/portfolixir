defmodule PortfolixirWeb.Browser.SectionRowsTest do
  # The design critic's findings of Sprint 41's closing act on a section's
  # row form (ADR-0062's amendment of 2026-12-13, point 1; board
  # ux-design-2026-12-13-sprint41/02 A, rule 1) and on the full size
  # (board 04), in a real browser. LiveViewTest renders the server's
  # markup and applies no CSS, so this test boots the endpoint on a free
  # loopback port, seeds the review seed
  # (priv/demo/finding_surfaces_seed.exs), stores the five starters as
  # the boot stores them, and drives Chromium through `section_rows.js`
  # with Playwright. The section's own walk, that a section is one content
  # in every class, is dashboard_widths_test.exs.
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
  #
  # group: :dashboards -- the dashboard tests share the advisory lock that
  # counts the dashboards (`Portfolixir.LockTable`).
  use PortfolixirWeb.ConnCase, async: false, group: :dashboards

  import Ecto.Query

  alias Portfolixir.Actor
  alias Portfolixir.Dashboards
  alias Portfolixir.Dashboards.Templates
  alias Portfolixir.Repo
  alias PortfolixirWeb.BrowserWalk
  alias PortfolixirWeb.ReviewSeedBoard

  @moduletag :browser
  @moduletag timeout: 600_000

  @script Path.expand("section_rows.js", __DIR__)

  setup %{sandbox_owner: owner} do
    # The seed and the walk hold the shared connection for longer than the
    # sandbox's two-minute ownership timeout.
    BrowserWalk.hold_sandbox!(owner, 900_000)
    base_url = BrowserWalk.serve!()
    ReviewSeedBoard.load_seed!()
    # „Überblick“ stored first, so `/` opens it, as „Anpassen“ stores it;
    # the other four starters after it, as the boot stores them.
    {:ok, _overview} = Dashboards.copy_template(Actor.owner_ui(), "overview", %{})
    sections = section_starters!()

    %{
      base_url: base_url,
      # Each starter's address by its key: an attack walks only the
      # starter that holds its victim (the walks walk every one), so the
      # browser job keeps inside its time limit (Sprint 41 closing act).
      starter: Map.new(sections, fn {key, _dashboard} = s -> {key, section_path(s)} end),
      sections:
        Enum.map(sections, &section_path/1) ++
          performance_levels(sections) ++ [allocation_flat(sections)],
      full_levels: full_levels()
    }
  end

  # User story (Sprint 41 closing act, design critic, finding 1):
  # As the operator reading a section on a phone,
  # I want a signed figure in a row drawn in its sign's colour, as on the
  # desk,
  # so that a loss reads as a loss at a glance in the row form too.
  #
  # Acceptance criteria:
  # - On the four section starters, „Wertentwicklung“ at the levels
  #   „Kategorien“ and „Wertpapiere“ (the section and the full size) and
  #   the flat worklist of „Allokation & Ziele“: every cell of a row-form
  #   table that carries a sign class (`is-positive`, `is-negative`,
  #   `decimal-positive`, `decimal-negative`) has at 393 px the computed
  #   colour it has at 1200 px.
  # - The walk names how many cells it compared; a row drawn in the text
  #   colour at 393 px is named (the walk's own check).
  test "a signed figure keeps its colour in a section's rows", %{
    base_url: base_url,
    sections: sections,
    full_levels: full_levels,
    starter: starter
  } do
    entries = sections ++ full_levels
    result = run!(base_url, "colours", entries)
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["cells"] > 0

    attack = run!(base_url, "colours_attack", [starter["allocation_targets"]])
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "is drawn in")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, finding 2):
  # As the operator reading a section's rows on a phone,
  # I want a row's name to wrap between its words, its leading figure
  # moving to the next line where both do not fit,
  # so that „24.09.2026“ and „USD Settlement“ never read „24.09.202 / 6“
  # or „USD Settlemen / t“.
  #
  # Acceptance criteria:
  # - At 393 px, in Inter and in DejaVu Sans, on the four section
  #   starters, „Wertentwicklung“ at both levels and the flat worklist: no
  #   word of a row's name (its first cell, or the cell marked
  #   `data-name`) lies on two lines; a break after a hyphen or a slash is
  #   one between parts.
  # - The walk names how many names it read; a name squeezed to 48 px
  #   that breaks anywhere is named (the walk's own check).
  test "a row's name wraps between its words", %{
    base_url: base_url,
    sections: sections,
    starter: starter
  } do
    result = run!(base_url, "words", sections)
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["names"] > 0

    attack = run!(base_url, "words_attack", [starter["holdings"]])
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "breaks the word")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, finding 3):
  # As the operator reading „Allokation“'s rows on a phone,
  # I want no line left of a row's drift or of the strip's „Drift“, and the
  # table's head still there for its sort controls and its ⓘ,
  # so that a row shows no seam of a pinned column it does not have and the
  # phone offers what the desk offers.
  #
  # Acceptance criteria:
  # - At 393 px, on the four section starters, „Wertentwicklung“ at both
  #   levels and the flat worklist: no visible cell of a row-form table,
  #   and no cell of its strip of controls, draws a box shadow or is
  #   sticky.
  # - On the same pages every column head of a row-form table stays in the
  #   page for a screen reader (hidden from sight only, never dropped), and
  #   one that holds a control (a sort control, the drift's ⓘ) is seen with
  #   it.
  # - The walk names how many cells and heads it read, and how many of the
  #   heads hold a control; it read a table of each value of `data-rows`,
  #   „Positionen“ in eleven columns included. An inset line drawn left of
  #   every lead, a head dropped and a strip hidden from sight are named (the
  #   walk's own check).
  test "a row draws no pinned column's seam and keeps its table's head", %{
    base_url: base_url,
    sections: sections,
    starter: starter
  } do
    result = run!(base_url, "seams", sections ++ [all_columns(starter["holdings"])])
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["cells"] > 0
    assert result["measured"]["heads"] > result["measured"]["controls"]
    # The drift's ⓘ and the flat worklist's three sort controls.
    assert result["measured"]["controls"] >= 4, inspect(result)
    assert Enum.sort(result["measured"]["rows"]) == ["", "wide", "wider"]

    attack = run!(base_url, "seams_attack", [starter["allocation_targets"]])
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "draws a seam")), attack["error"]
    assert Enum.any?(attack["errors"], &(&1 =~ "is gone for a screen reader")), attack["error"]
    assert Enum.any?(attack["errors"], &(&1 =~ "holds a control nobody sees")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, finding 4):
  # As the operator reading the flat worklist of „Allokation & Ziele“ on
  # a tablet or a narrow desk,
  # I want a category's swatch beside its name and a short name on one
  # line,
  # so that „Global Core“ and „Nicht zugeordnet“ read as one label, not
  # a dot above a word or two lines in a 93 px column.
  #
  # Acceptance criteria:
  # - At 700 and 834 px, in Inter and in DejaVu Sans, where the flat
  #   worklist is a table: every category's swatch stands on its name's
  #   first line, before it; on the grid (834 px) a name of one or two
  #   words up to 16 characters lies on one line.
  # - The walk names how many cells and swatches it read; a swatch set on
  #   a line of its own and a squeezed column are named (the walk's own
  #   check).
  test "the flat worklist keeps a category's swatch and short name together", %{
    base_url: base_url,
    sections: sections
  } do
    flat = Enum.filter(sections, &match?(%{label: "/dashboards/" <> _}, &1))
    flat = Enum.filter(flat, &String.ends_with?(&1.label, "#flat"))
    assert flat != []

    result = run!(base_url, "category", flat)
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["swatches"] > 0

    attack = run!(base_url, "category_attack", flat)
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "stands off its name")), attack["error"]
    assert Enum.any?(attack["errors"], &(&1 =~ "wraps to")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, finding 5):
  # As the operator who opens a link to a widget's full size,
  # I want the focus on its „Verkleinern“ once the page is there,
  # so that a keyboard and a screen reader start at the widget and the
  # way back, as they do when „Vergrößern“ opens it.
  #
  # Acceptance criteria:
  # - Every full size „Überblick“ offers (eleven), opened from its
  #   address at 1200 and at 393 px: once the page has settled and its
  #   reads landed, the active element is the item's „Verkleinern“
  #   (`#widget-full-close-<key>`).
  # - The walk names how many it opened; a focus taken away once the
  #   page settled is named (the walk's own check).
  test "a full size opened from its address has the focus on „Verkleinern“", %{
    base_url: base_url
  } do
    result = run!(base_url, "focus", ["/"])
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["offered"] == 11, inspect(result)

    attack = run!(base_url, "focus_attack", ["/"])
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "not on „Verkleinern“")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, smaller finding a):
  # As the operator reading „Eigene Regeln“ on a phone,
  # I want the agent's mark to stay on the line of the name or the words
  # it follows,
  # so that „· Agent“ never stands alone under a rule's name.
  #
  # Acceptance criteria:
  # - At 390 and 393 px, in Inter and in DejaVu Sans, on the four section
  #   starters: every agent mark's „·“ stands on the line of the visible
  #   character before the mark.
  # - The walk names how many marks it read; a mark set on a line of its
  #   own is named (the walk's own check).
  test "the agent's mark stays on its rule's line", %{
    base_url: base_url,
    sections: sections,
    starter: starter
  } do
    result = run!(base_url, "agent_mark", sections)
    assert result["ok"] == true, result["error"] || inspect(result)
    assert result["measured"]["marks"] > 0

    attack = run!(base_url, "agent_mark_attack", [starter["risk"]])
    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "starts a line of its own")), attack["error"]
  end

  # User story (Sprint 41 closing act, design critic, smaller findings c
  # and d; Sprint 42 closing act, lens 4 F5):
  # As the operator reading „Bitcoin-Zyklus“, „Allokation“ and „Steuern“,
  # I want the cycle's security drawn as a link, the allocation's switch
  # under its title on a phone and a lone taxpayer pale,
  # so that the one way to the security reads as one, the section's
  # switch stands where every section's does (board 02, rule 4), and the
  # accent marks the one choice there is, the tax year.
  #
  # Acceptance criteria:
  # - At 1200 and 393 px, on „Überblick“ and its full size of
  #   „Bitcoin-Zyklus“, the security's link has the accent's colour and an
  #   underline, as `.link-button`.
  # - At 393 px, on the allocation starter, the switch's first part starts
  #   within 1 px of the title's left edge.
  # - At both, on the taxes' starter, the only taxpayer of both sections
  #   has not the pressed year's ground.
  # - The walk names how many it read; a link without its underline, a
  #   switch set at the right and a lone taxpayer in the accent are named
  #   (the walk's own check).
  test "the cycle's link, the allocation's switch and a lone taxpayer are drawn as what they are",
       %{base_url: base_url, sections: sections, starter: starter} do
    entries = ["/", "/?full=bitcoin_cycle" | sections]
    result = run!(base_url, "lines", entries)
    assert result["ok"] == true, result["error"] || inspect(result)

    attack =
      run!(base_url, "lines_attack", [
        "/?full=bitcoin_cycle",
        starter["allocation_targets"],
        starter["taxes"]
      ])

    assert attack["ok"] == false, inspect(attack)
    assert Enum.any?(attack["errors"], &(&1 =~ "not drawn as an inline link")), attack["error"]
    assert Enum.any?(attack["errors"], &(&1 =~ "px right of its title")), attack["error"]
    assert Enum.any?(attack["errors"], &(&1 =~ "drawn as the pressed year is")), attack["error"]
  end

  defp run!(base_url, mode, entries),
    do: BrowserWalk.run!(@script, %{base_url: base_url, mode: mode, entries: entries})

  # A starter's address; „Bestände“ with a benchmark chosen, as the
  # sections' walk reads it.
  defp section_path({"holdings", dashboard}) do
    benchmark =
      Repo.one(
        from(s in Portfolixir.Catalog.Security,
          where: s.is_benchmark,
          order_by: s.id,
          limit: 1,
          select: s.id
        )
      )

    "/dashboards/#{dashboard.id}?" <>
      URI.encode_query(%{"benchmark[]" => "security:#{benchmark}"})
  end

  defp section_path({_key, dashboard}), do: "/dashboards/#{dashboard.id}"

  # „Wertentwicklung“ at the levels „Kategorien“ and „Wertpapiere“ in the
  # value series, the section on „Bestände“.
  defp performance_levels(sections) do
    {_key, holdings} = List.keyfind(sections, "holdings", 0)
    path = "/dashboards/#{holdings.id}"
    levels(path, "#dashboard-performance-section")
  end

  # The same at the full size of „Überblick“'s „Wertentwicklung“.
  defp full_levels do
    levels(
      "/?full=performance",
      "[data-role='dashboard-grid'] > .dashboard-widget[data-full='true']"
    )
  end

  defp levels(path, tile) do
    for {level, n} <- [{"Kategorien", 2}, {"Wertpapiere", 3}] do
      %{
        path: path,
        label: path <> "#" <> level,
        clicks: [
          tile <> " [data-role='chart-series'] button:nth-child(2)",
          tile <> " [data-role='performance-level'] button:nth-child(#{n})"
        ]
      }
    end
  end

  # „Positionen“ on „Bestände“ with every column picked. The browser keeps
  # the pick, so this entry comes last.
  defp all_columns(path) do
    %{
      path: path,
      label: path <> "#columns",
      clicks:
        ["#dashboard-positions-column-toggle"] ++
          for(
            column <- ~w(isin wkn currency avg_cost latest_price market_value
                         unrealized_pnl_abs unrealized_pnl_pct),
            do: "#dashboard-positions-column-form input[value='#{column}']"
          ) ++ ["#dashboard-positions-column-picker [data-role='column-picker-close']"]
    }
  end

  # „Allokation & Ziele“ with its flat worklist.
  defp allocation_flat(sections) do
    {_key, allocation} = List.keyfind(sections, "allocation_targets", 0)
    path = "/dashboards/#{allocation.id}"

    %{
      path: path,
      label: path <> "#flat",
      clicks: ["#dashboard-allocation [data-role='allocation-mode-flat']"]
    }
  end

  # The starters after „Überblick“, each stored from its template as the
  # boot stores it, in the registry's order.
  defp section_starters! do
    for template <- Templates.starters(), template.key != "overview" do
      {:ok, dashboard} = Dashboards.copy_template(Actor.owner_ui(), template.key, %{})
      {template.key, dashboard}
    end
  end
end
