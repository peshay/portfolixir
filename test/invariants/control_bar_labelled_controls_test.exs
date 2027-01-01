defmodule Portfolixir.Invariants.ControlBarLabelledControlsTest do
  use ExUnit.Case, async: true

  import PortfolixirWeb.TemplateTree, only: [ancestors: 2, classes: 1, descendants: 2]

  alias Portfolixir.LibSource
  alias PortfolixirWeb.TemplateTree

  # Issue 1435 (3), Sprint 29 L4 (DESIGN.md, amendment of 2026-11-08,
  # "Labelled controls start on one edge"; board
  # `ux-design-2026-11-12-sprint29/06-control-bar` and its inventory §1): a
  # bar of labelled controls is one component, `PortfolixirWeb.ControlBar.bar/1`.
  # The browser walk (L3) measures the bars a page renders on the review
  # seed; this check reads every template of the web layer, so a labelled
  # control on a page the seed does not reach, or in a state the walk does
  # not open, cannot be built beside the component either.
  #
  # It reads every `~H` template under lib/portfolixir_web/ as a tree of
  # tags and finds each **control family**: a select, a segmented control
  # (class `segmented-control`), a chip family (class `filter-chips` or
  # `filter-chips__group`, `ChangedSince.chips` without a bar's `label_id`,
  # or a family's name, `filter-chips__family`, whose chips a function
  # component draws; under any other class, a chip family by its chips, the
  # nearest `role="group"` around a `filter-chip` or, with none, the chip's
  # parent). A family is **labelled** when a visible label belongs to it
  # (visible: neither it nor an ancestor `visually-hidden` or `sr-only`), by
  # any of
  #
  #   1. `aria-labelledby` naming the id of a visible element;
  #   2. a visible `<label for>` naming the select's id;
  #   3. a visible `<label>` around it that carries text of its own;
  #   4. a family's name inside it, or the name standing for it;
  #   5. its place: what stands right before it, or before a wrapper that
  #      holds no other family, is text, or an element that carries visible
  #      text and holds no control (a label linked to nothing, one split
  #      across elements, or a label cell beside a control cell);
  #   6. inside the component, its group's `label`.
  #
  # A labelled family inside `<ControlBar.bar>` is the component's; one
  # outside it fails the check unless an exception below names it with its
  # reason. The families the inventory found without a visible label are
  # registered too, so one that gains a label fails here: it belongs on the
  # component then.
  #
  # The check is lexical, so its limits are named: markup built as a string
  # (`~s[<select ...>]`) is not read; a label set in CSS (`::before`) is not
  # seen (the walk sees it); a family labelled from another file's template
  # through an id is read as unlabelled.
  #
  # Runs in the test job: it reads files and needs no browser.

  @web_glob "lib/portfolixir_web/**/*.ex"

  # Elements that can stand as a label beside a control (a `div` or a `p`
  # only with a class that says so: a paragraph before a control is prose).
  @label_tags ~w(span label strong b em small i dt legend)

  # Classes that hide an element from the eye, not from a screen reader.
  @hidden_classes ~w(visually-hidden sr-only)

  # Elements that are controls themselves, never a label.
  @control_tags ~w(select input button textarea a .link)

  @no_visible_label "no visible label: an aria-label or a visually hidden label only, so not a " <>
                      "labelled control (inventory §1, \"Named in the issue, but not labelled bars\")"

  @form_field "a form's fields, each label above its field, one field under another or in a " <>
                "grid of fields: a form, not a bar of controls side by side"

  @single "one labelled select on a line of its own, with no second labelled control beside " <>
            "or under it to share an edge with: not a bar"

  @sheet "the phone's filter sheet: every family under its own name in one column, all at " <>
           "one edge by construction (labels above, B; inventory §1 rows 4 and 6)"

  # Registered exceptions: %{file, match, reason}, plus `labelled: false`
  # for a family registered because it has no visible label. `file` is
  # relative to lib/portfolixir_web/; `match` is text on the opening tag of
  # the family or of one of its ancestors in the template. An entry that
  # matches no family of its kind fails as stale; one without a reason
  # fails; one whose reason is @single excuses one family and no second.
  @exceptions [
    # The bars the inventory found without a visible label (§1, "Named in
    # the issue, but not labelled bars"): each must stay without one.
    %{
      file: "live/income_live.ex",
      match: ~s(data-role="cashflow-facets"),
      labelled: false,
      reason: @no_visible_label
    },
    # Sprint 32 W1: the series toggle moved with Wealth's section
    # „Performance“ to its section widget, which Wealth draws it with.
    %{
      file: "live/dashboard/widgets/performance_section.ex",
      match: ~s(data-role="chart-series"),
      labelled: false,
      reason: @no_visible_label
    },
    %{
      file: "live/portfolio_live.ex",
      match: ~s(data-role="period-tokens"),
      labelled: false,
      reason: @no_visible_label
    },
    # Wealth's allocation bar, moved with its section into the widget
    # „Allokation“'s module (Sprint 32 W2), which Wealth renders.
    %{
      file: "live/dashboard/widgets/allocation.ex",
      match: ~s|aria-label={gettext("Allocation view")}|,
      labelled: false,
      reason: @no_visible_label
    },
    %{
      file: "live/dashboard/widgets/allocation.ex",
      match: ~s|id={@prefix <> "allocation-classification"}|,
      labelled: false,
      reason: @no_visible_label
    },
    # Sprint 42 T1: the Tax page's taxpayer and year moved with its scope
    # into `TaxScope`, which the page and the tax widgets draw them with.
    %{
      file: "live/dashboard/widgets/tax_scope.ex",
      match: ~s(data-role="tax-holders"),
      labelled: false,
      reason: @no_visible_label
    },
    %{
      file: "live/dashboard/widgets/tax_scope.ex",
      match: ~s(data-role="tax-years"),
      labelled: false,
      reason: @no_visible_label
    },
    # Sprint 42 P1: the list's status chips moved with the page's section
    # „Alle Prognosen“ to its section widget, which the page draws it with.
    %{
      file: "live/dashboard/widgets/prediction_list.ex",
      match: ~s(data-role="prediction-status-chips"),
      labelled: false,
      reason: @no_visible_label
    },
    # The phone's filter sheets, and the named family they use.
    %{file: "live/securities_live.ex", match: ~s(class="filter-sheet__family"), reason: @sheet},
    %{
      file: "live/transactions/history_filters.ex",
      match: ~s(class="filter-sheet__families"),
      reason: @sheet
    },
    %{
      file: "components/changed_since.ex",
      match: ~s(class="filter-chips__group"),
      reason:
        "ChangedSince.chips/1 without a bar's label_id names its own family, as the phone's " <>
          "filter sheets use it; on a bar it takes the bar's label (label_id)"
    },
    # Forms: fields under one another, not bars.
    %{
      file: "live/portfolio_accounts/account_form_dialog.ex",
      match: ~s(class="form-grid"),
      reason: @form_field
    },
    %{file: "live/risk/policy_rule_dialog.ex", match: ~s(class="form-grid"), reason: @form_field},
    # Sprint 32 S4: the gallery's dialog, the name and the scope one under
    # the other.
    %{
      file: "live/new_dashboard_live.ex",
      match: ~s(id="new-dashboard-form"),
      reason: @form_field
    },
    %{
      file: "live/transaction_management_live.ex",
      match: ~s(class="form-grid"),
      reason: @form_field
    },
    %{
      file: "live/securities_live.ex",
      match: ~s(class="research-entry-form__grid"),
      reason: @form_field
    },
    %{
      file: "live/securities/stories_tab.ex",
      match: ~s(class="research-entry-form__grid"),
      reason: @form_field
    },
    %{
      file: "live/securities/security_form_dialog.ex",
      match: ~s(<select name={"security["),
      reason: @form_field
    },
    # Sprint 29 H8 (board 07 ①, ②), integrated with L4: „Halving-Kette“ in
    # the edit form, under the master data's fields.
    %{
      file: "live/securities/security_form_dialog.ex",
      match: ~s(data-role="halving-chain"),
      reason:
        @form_field <>
          " (the edit form's „Halving-Kette“: its label above the select, the warning, the " <>
          "chain's halvings, the health line and „Jetzt lesen“ under it)"
    },
    %{file: "live/securities/filter_popover.ex", match: ~s(class="popover"), reason: @form_field},
    %{
      file: "live/classifications_live.ex",
      match: ~s(class="inline-form category-form"),
      reason: @form_field
    },
    %{
      file: "live/classifications_live.ex",
      match: ~s(class="cat-edit-form"),
      reason: @form_field
    },
    %{file: "live/snapshots_live.ex", match: ~s(id="snapshot-create-form"), reason: @form_field},
    %{
      file: "live/transactions/history_filters.ex",
      match: ~s(class="transaction-filters"),
      reason:
        @form_field <>
          " (the history's „More filters“ in its disclosure: a select among two dates and a search)"
    },
    # One labelled select on its own line.
    %{
      file: "live/classifications_live.ex",
      match: ~s(id="soll-plan-picker-form"),
      reason: @single
    },
    %{file: "live/classifications_live.ex", match: ~s(id="soll-copy-form"), reason: @single},
    %{
      file: "live/classifications_live.ex",
      match: ~s(id="soll-copy-form-empty"),
      reason: @single
    },
    %{
      file: "live/portfolio_accounts_live.ex",
      match: ~s(id={"liquidity-role-form-),
      reason: @single
    },
    # Sprint 29 C6 (board 02 ④), integrated with L4: the crash benchmark
    # chosen in place, in the crash windows' disclosure.
    %{
      file: "live/risk/crash_section.ex",
      match: ~s(id="crash-benchmark-form"),
      reason:
        @single <>
          " (the crash benchmark's form in the crash windows' disclosure: the select, then " <>
          "„Speichern“ and „Abbrechen“ and its notes under it)"
    },
    # The dashboard's edit bar („Platz im Menü“, DESIGN.md "The edit bar").
    %{
      file: "live/dashboard_live.ex",
      match: ~s(id="dashboard-edit-place-form"),
      reason:
        "the dashboard's edit bar is a line of buttons with two of the dashboard's own fields " <>
          "among them, its name and its place, stored by the line's „Fertig“: actions that " <>
          "wrap, not a bar of controls, and the component, a bar as wide as its own container, " <>
          "cannot stand between buttons"
    }
  ]

  # User story (Sprint 29 L4):
  # As the owner who reviews decisions, not diffs,
  # I want no bar of labelled controls built beside the one component,
  # so that "labelled controls start on one edge" holds on every page, the
  # ones no walk reaches included, and a new bar cannot start a second
  # layout.
  #
  # Acceptance criteria:
  # - No select, segmented control or chip family with a visible label
  #   stands outside `ControlBar.bar` in lib/portfolixir_web/, unless an
  #   exception names it with its reason.
  # - The bars the inventory found without a visible label (`income_live.ex`,
  #   `portfolio_live.ex`'s performance bars and the allocation bar it
  #   draws from `dashboard/widgets/allocation.ex` (Sprint 32 W2), the Tax
  #   page's scope from `dashboard/widgets/tax_scope.ex` (Sprint 42 T1),
  #   Prognosen' status) are registered with that reason, and each still has
  #   no visible label.
  # - Every exception carries a reason and matches at least one family of
  #   its kind; one that matches none fails as stale.
  # - An exception for one labelled select on its own line excuses one.
  test "no labelled select, segmented control or chip family stands outside the control bar" do
    families = scan_web()
    assert length(families) > 30, "the scan found only #{length(families)} control families"
    assert Enum.any?(families, & &1.in_bar), "the scan found no family inside ControlBar.bar"

    assert problems(families, @exceptions) == []
  end

  # The check's own attack: each markup is one template, and beside it stand the
  # control families the reader finds there, by kind, each with the visible label
  # that belongs to it, or `nil`.
  @markups [
    {"a label for the select's id", ~S|<label for="k">Kind</label> <select id="k"></select>|,
     select: "<label for> Kind"},
    {"a label around the select", ~S|<label><span>Kind</span> <select></select></label>|,
     select: "<label> around it Kind"},
    {"a label whose text is an expression",
     ~S|<label><%= gettext("Kind") %> <select></select></label>|,
     select: ~S|<label> around it <%= gettext("Kind") %>|},
    {"a label whose text is hidden",
     ~S|<label><span class="visually-hidden">Kind</span> <select></select></label>|, select: nil},
    {"text right before the select", ~S|Sort by <select></select>|,
     select: "the text before it Sort by"},
    {"a label split across two elements", ~S|<strong>Sort</strong> <em>by</em> <select></select>|,
     select: "the element before it by"},
    {"the same before chips",
     ~S|<span>Off</span><span>by</span> <span class="filter-chips"><button>1 pp</button></span>|,
     chips: "the element before it by"},
    {"a label cell beside a form's cell",
     ~S|<div><span>Kind</span></div> <div><form><select></select><button>Go</button></form></div>|,
     select: "the element before it Kind"},
    {"a label cell beside chips in two wrappers",
     ~S|<div><b>Sort</b></div> <div><div><span class="filter-chips"></span></div></div>|,
     chips: "the element before it Sort"},
    {"a paragraph before a form", ~S|<p>Prose.</p> <form><select></select></form>|, select: nil},
    {"a button in what stands before",
     ~S|<div><span>Two</span><button>Go</button></div> <form><select></select></form>|,
     select: nil},
    {"one label before two selects",
     ~S|<span>Pair</span> <div><select></select><select></select></div>|,
     select: nil, select: nil},
    {"a family's name inside it",
     ~S|<span class="filter-chips__group"><b class="filter-chips__family">Account</b></span>|,
     chips: "family name Account"},
    {"two names in one row of chips",
     ~S|<div class="filter-chips"><span><b class="filter-chips__family">Actor</b></span>| <>
       ~S|<span><b class="filter-chips__family">Operation</b></span></div>|,
     chips: "family name Actor"},
    {"a name whose chips a component draws",
     ~S|<div><b class="filter-chips__family">Kind</b> <.chips /></div>|,
     chips: "family name Kind"},
    {"a component that names itself", ~S|<ChangedSince.chips since={@since} />|,
     chips: "its own name „Changed since“"},
    {"the same under a bar's label", ~S|<ChangedSince.chips label_id="since" />|, []},
    {"the id of a visible label",
     ~S|<b id="t">Type</b> <span class="filter-chips" aria-labelledby="t"></span>|,
     chips: "aria-labelledby Type"},
    {"the id of a hidden one",
     ~S|<b id="t" class="sr-only">Year</b> <nav class="segmented-control" aria-labelledby="t" />|,
     segmented: nil},
    {"a name for the screen reader alone",
     ~S|<nav class="segmented-control" aria-label="Taxpayer"><a>Family</a></nav>|,
     segmented: nil},
    {"a group of chips under a class of its own",
     ~S|<b id="t">Type</b> <span class="row" role="group" aria-labelledby="t">| <>
       ~S|<button :for={kind <- @kinds} class="filter-chip"><%= kind %></button></span>|,
     chips: "aria-labelledby Type"},
    {"chips in a parent without a role",
     ~S|<b>Span</b> <span class="row"><button class="filter-chip">1M</button></span>|,
     chips: "the element before it Span"},
    {"a row of chips inside a family",
     ~S|<span class="filter-chips"><i class="row"><button class="filter-chip">1M</button></i></span>|,
     chips: nil},
    {"a select in the component's group",
     ~S|<ControlBar.bar><:group label="Kind"><select></select></:group></ControlBar.bar>|,
     select: "the bar's group Kind"}
  ]

  # Acceptance criteria:
  # - A family with a visible label is found, whichever way the label belongs to
  #   it, and refused by its line, its kind and its label; one in the component
  #   is not.
  # - One whose label only a screen reader hears, or whose neighbour is prose or
  #   a control, has none and is let through.
  test "a labelled family is refused, whichever way its label belongs to it" do
    for {what, markup, expected} <- @markups do
      families = families(markup)
      assert Enum.map(families, &{&1.kind, &1.label}) == expected, what

      refused =
        for {kind, label} <- expected,
            label,
            not String.starts_with?(label, "the bar's"),
            do: "probe.ex:3: a labelled #{kind} outside ControlBar.bar (#{label})"

      assert families |> problems([]) |> Enum.map(&hd(String.split(&1, "; "))) == refused, what
    end
  end

  # What the exceptions excuse: a labelled select on one line or on two, or one
  # without a label, under exceptions for `match`, and the problems left.
  @labelled ~S|<p class="row">Kind <select></select></p>|
  @pair @labelled <> "\n" <> @labelled
  @silent ~S|<p class="row"><select aria-label="Kind"></select></p>|
  @excused %{file: "probe.ex", match: ~s(class="row"), reason: "a probe"}
  @without_label Map.put(@excused, :labelled, false)
  @exceptions_held [
    {"one with its reason", @labelled, [@excused], []},
    {"one whose reason is blank", @labelled, [%{@excused | reason: " "}], ["has no reason"]},
    {"one that matches nothing", @labelled, [@excused, %{@excused | match: "gone"}],
     ["is stale: it matches no labelled family"]},
    {"one of another file", @labelled, [%{@excused | file: "other.ex"}],
     ["is stale", "probe.ex:3: a labelled select outside"]},
    {"one for a single select, over one", @labelled, [%{@excused | reason: @single <> " (a)"}],
     []},
    {"one for a single select, over two", @pair, [%{@excused | reason: @single <> " (a)"}],
     ["probe.ex:4: a second labelled select"]},
    {"one for a form's fields, over two", @pair, [%{@excused | reason: @form_field}], []},
    {"one for a family without a label", @silent, [@without_label], []},
    {"the same over a labelled one", @labelled, [@without_label],
     [
       "probe.ex:3: the select registered as without a visible label has a visible label now",
       "probe.ex:3: a labelled select outside"
     ]},
    {"the same over none", "<p>Kind</p>", [@without_label], ["is stale: it matches no family"]}
  ]

  # Acceptance criteria:
  # - An exception without a reason fails, and so does one that matches nothing;
  #   one for a family without a visible label fails once it gains one.
  # - One for a single labelled select excuses no second.
  test "an exception excuses what it names, and no more" do
    for {what, markup, exceptions, expected} <- @exceptions_held do
      left = markup |> families() |> problems(exceptions)

      assert length(left) == length(expected) and
               Enum.all?(Enum.zip(left, expected), fn {problem, words} -> problem =~ words end),
             "#{what}: #{inspect(left)}"
    end
  end

  # The control families of `markup`, as the one template of a source file; its
  # first line is the file's third.
  defp families(markup) do
    quotes = String.duplicate(~s("), 3)

    source =
      "  def render(assigns) do\n    ~H#{quotes}\n#{markup}\n#{quotes}\n  end\n"

    scan_source("probe.ex", source)
  end

  defp problems(families, exceptions) do
    exception_problems =
      Enum.flat_map(exceptions, fn exception ->
        reason = Map.get(exception, :reason)
        unlabelled? = Map.get(exception, :labelled) == false
        matched = Enum.filter(families, &matches?(&1, exception))

        cond do
          not is_binary(reason) or String.trim(reason) == "" ->
            ["the exception #{inspect(exception.match)} in #{exception.file} has no reason"]

          unlabelled? and matched == [] ->
            [
              "the exception #{inspect(exception.match)} in #{exception.file} is stale: it matches no family"
            ]

          unlabelled? ->
            for %{labelled: true} = family <- matched do
              "#{where(family)}: the #{family.kind} registered as without a visible label " <>
                "has a visible label now (#{family.label}); move it onto ControlBar.bar"
            end

          true ->
            excused_problems(exception, Enum.filter(matched, &(&1.labelled and not &1.in_bar)))
        end
      end)

    excused = Enum.filter(exceptions, &(Map.get(&1, :labelled) != false))

    violations =
      for family <- families,
          family.labelled and not family.in_bar,
          not Enum.any?(excused, &matches?(family, &1)) do
        "#{where(family)}: a labelled #{family.kind} outside ControlBar.bar (#{family.label}); " <>
          "build it as a group of PortfolixirWeb.ControlBar.bar/1, or register an exception " <>
          "with its reason in #{__ENV__.file}"
      end

    exception_problems ++ violations
  end

  defp excused_problems(%{file: file, match: match}, []) do
    [
      "the exception #{inspect(match)} in #{file} is stale: " <>
        "it matches no labelled family outside ControlBar.bar"
    ]
  end

  defp excused_problems(%{match: match, reason: @single <> _}, [_first | [_ | _] = others]) do
    for family <- others do
      "#{where(family)}: a second labelled #{family.kind} (#{family.label}) under the exception " <>
        "#{inspect(match)}, which is for one on a line of its own: together they are a bar"
    end
  end

  defp excused_problems(_exception, _families), do: []

  defp matches?(family, %{file: file, match: match}) do
    family.file == file and Enum.any?(family.tags, &String.contains?(&1, match))
  end

  defp where(family), do: "#{family.file}:#{family.line}"

  defp scan_web do
    @web_glob
    |> Path.wildcard()
    |> Enum.flat_map(fn path ->
      scan_source(Path.relative_to(path, "lib/portfolixir_web"), LibSource.read!(path))
    end)
  end

  # Every control family of every `~H` template in `source`, each with its
  # kind, its line, whether a visible label belongs to it (and which), and
  # whether it stands inside `ControlBar.bar`.
  defp scan_source(file, source) do
    for {_function, nodes} <- TemplateTree.templates(source),
        node <- Map.values(nodes),
        kind = kind(node, nodes),
        kind != nil do
      label = label(node, nodes) || own_name(node, nodes)

      %{
        file: file,
        line: node.line,
        kind: kind,
        labelled: label != nil,
        label: label,
        in_bar: Enum.any?(ancestors(node, nodes), &(&1.tag == "ControlBar.bar")),
        tags: [node.raw | Enum.map(ancestors(node, nodes), & &1.raw)]
      }
    end
    |> Enum.sort_by(& &1.line)
  end

  defp kind(%{tag: "select"}), do: :select

  defp kind(%{tag: "ChangedSince.chips", attrs: attrs}) do
    if Map.has_key?(attrs, "label_id"), do: nil, else: :chips
  end

  defp kind(node) do
    classes = classes(node)

    cond do
      "segmented-control" in classes -> :segmented
      "filter-chips" in classes or "filter-chips__group" in classes -> :chips
      true -> nil
    end
  end

  # A family's name (`filter-chips__family`) outside any family the reader
  # found: its chips come from a function component, so the name stands for
  # the family. A family is also recognised by its chips, under any class.
  defp kind(node, nodes) do
    case kind(node) do
      nil ->
        cond do
          "filter-chips__family" in classes(node) and
              not Enum.any?(ancestors(node, nodes), &(kind(&1) != nil)) ->
            :chips

          by_chips?(node, nodes) ->
            :chips

          true ->
            nil
        end

      kind ->
        kind
    end
  end

  # A chip family under a class no rule above names, recognised by its chips
  # (`filter-chip`): the nearest `role="group"` around a chip, or, with none around it, the
  # chip's parent. Not one inside or around a family the classes name,
  # which is that family.
  defp by_chips?(node, nodes) do
    chips = Enum.filter(descendants(node, nodes), &chip?/1)

    family? =
      Enum.any?(chips, fn chip ->
        between = Enum.take_while(ancestors(chip, nodes), &(&1.id != node.id))

        if node.attrs["role"] == "group" do
          length(between) < length(ancestors(chip, nodes)) and
            not Enum.any?(between, &(&1.attrs["role"] == "group"))
        else
          between == [] and
            not Enum.any?([node | ancestors(node, nodes)], &(&1.attrs["role"] == "group"))
        end
      end)

    family? and node.id != 0 and not chip?(node) and
      not Enum.any?(ancestors(node, nodes) ++ descendants(node, nodes), &(kind(&1) != nil))
  end

  defp chip?(node), do: "filter-chip" in classes(node)

  # The visible label that belongs to a family, by the five ways above, or nil.
  defp label(node, nodes) do
    by_group(node, nodes) || by_id(node, nodes) || by_for(node, nodes) ||
      by_wrapper(node, nodes) || by_family_name(node, nodes) || by_place(node, nodes) ||
      by_component(node)
  end

  # Inside the component, a group's `label` is the family's.
  defp by_group(node, nodes) do
    case Enum.find(ancestors(node, nodes), &(&1.tag == ":group" and is_binary(&1.attrs["label"]))) do
      nil -> nil
      group -> "the bar's group " <> group.attrs["label"]
    end
  end

  defp by_id(node, nodes) do
    with value when is_binary(value) <- node.attrs["aria-labelledby"],
         %{} = target <- Enum.find(Map.values(nodes), &(&1.attrs["id"] == value)),
         false <- hidden?(target, nodes) do
      "aria-labelledby " <> text_of(target, nodes)
    else
      _ -> nil
    end
  end

  defp by_for(%{tag: "select"} = node, nodes) do
    with value when is_binary(value) <- node.attrs["id"],
         %{} = target <-
           Enum.find(Map.values(nodes), &(&1.tag == "label" and &1.attrs["for"] == value)),
         false <- hidden?(target, nodes) do
      "<label for> " <> text_of(target, nodes)
    else
      _ -> nil
    end
  end

  defp by_for(_node, _nodes), do: nil

  defp by_wrapper(node, nodes) do
    case Enum.find(ancestors(node, nodes), &(&1.tag == "label")) do
      nil ->
        nil

      wrapper ->
        text = text_of(wrapper, nodes, except: node.id)
        if not hidden?(wrapper, nodes) and text != "", do: "<label> around it " <> text
    end
  end

  defp by_family_name(node, nodes) do
    case Enum.find(descendants(node, nodes), &("filter-chips__family" in classes(&1))) do
      nil -> nil
      name -> if hidden?(name, nodes), do: nil, else: "family name " <> text_of(name, nodes)
    end
  end

  # A label beside the family, linked to nothing: what stands right before
  # it (nothing but space between) is text, or an element that carries
  # visible text and is no control (a span, a strong, ...; never a button
  # or a link). A family that stands first in its parent is read by its
  # parent's place, as long as the parent holds no other family: the wrapper
  # of a bar's control cell.
  defp by_place(node, nodes) do
    case previous_sibling(node, nodes) do
      nil ->
        wrapper = nodes[node.parent]
        if wrapper.id != 0 and only_family?(wrapper, node, nodes), do: by_place(wrapper, nodes)

      {:text, text} ->
        if String.match?(text, ~r/\p{L}|<%/u), do: "the text before it " <> text

      before ->
        text = text_of(before, nodes)

        if text != "" and label_element?(before, nodes) and not hidden?(before, nodes) and
             not control?(before, nodes),
           do: "the element before it " <> text
    end
  end

  # Whether every family inside `wrapper` stands inside `node`.
  defp only_family?(wrapper, node, nodes) do
    inside = [node.id | Enum.map(descendants(node, nodes), & &1.id)]
    Enum.all?(descendants(wrapper, nodes), &(&1.id in inside or kind(&1, nodes) == nil))
  end

  # An element that can stand as a label: one of the inline ones, a block whose
  # class says so, or a block that holds nothing but such elements (the label
  # cell of a bar).
  defp label_element?(%{tag: tag}, _nodes) when tag in @label_tags, do: true

  defp label_element?(%{tag: tag} = node, nodes) when tag in ~w(div p) do
    Enum.any?(classes(node), &String.contains?(&1, "label")) or
      Enum.all?(node.children, fn
        {:text, text} -> String.trim(text) == ""
        {:node, id} -> label_element?(nodes[id], nodes)
      end)
  end

  defp label_element?(_node, _nodes), do: false

  # A family's name standing for its family is its label.
  defp own_name(node, nodes) do
    if "filter-chips__family" in classes(node) and not hidden?(node, nodes),
      do: "family name " <> text_of(node, nodes)
  end

  # `ChangedSince.chips` without a bar's label id names its own family.
  defp by_component(%{tag: "ChangedSince.chips"}), do: "its own name „Changed since“"
  defp by_component(_node), do: nil

  defp hidden?(node, nodes) do
    Enum.any?(
      [node | ancestors(node, nodes)],
      &Enum.any?(classes(&1), fn c -> c in @hidden_classes end)
    )
  end

  # An element that is, or holds, a control or a family.
  defp control?(node, nodes) do
    Enum.any?([node | descendants(node, nodes)], &(&1.tag in @control_tags or kind(&1) != nil))
  end

  # The text a node shows: its own text and its descendants', those inside
  # a visually hidden element or inside `except` left out. An expression
  # (`<%= ... %>`) counts as text.
  defp text_of(node, nodes, opts \\ []) do
    except = Keyword.get(opts, :except)

    if Enum.any?(classes(node), &(&1 in @hidden_classes)) or node.id == except do
      ""
    else
      node.children
      |> Enum.map(fn
        {:text, text} -> text
        {:node, id} -> text_of(nodes[id], nodes, opts)
      end)
      |> Enum.join(" ")
      |> String.replace(~r/\s+/, " ")
      |> String.trim()
    end
  end

  # The element right before `node` in its parent, if only space (or an
  # EEx control line) stands between them.
  defp previous_sibling(node, nodes) do
    nodes[node.parent].children
    |> Enum.take_while(&(&1 != {:node, node.id}))
    |> Enum.reverse()
    |> Enum.drop_while(fn
      {:text, text} -> String.trim(text) == ""
      _ -> false
    end)
    |> case do
      [{:node, id} | _] -> nodes[id]
      [{:text, text} | _] -> {:text, String.trim(text)}
      [] -> nil
    end
  end
end
