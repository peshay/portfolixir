defmodule PortfolixirWeb.RiskPolicyRulesLiveTest do
  # „Eigene Regeln“ on Wealth → Risk and the rule dialog (FR-43, ADR-0049):
  # what the section shows of each rule, what the dialog writes, and who
  # wrote a version or gave a name. The API's fields stand in
  # controllers/api/v1/policy_rule_controller_test.exs, the version list's
  # look in test/browser/allocation_snapshots_starters_test.exs.
  #
  # group: :builtin_classifications -- seeds the built-in trees, whose
  # classification key is unique; the async modules that seed them never run
  # at the same time (#1047, see Portfolixir.ClassificationsTest).
  use PortfolixirWeb.ConnCase, async: true, group: :builtin_classifications

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      buy!: 3,
      category!: 2,
      create_security!: 1,
      day: 1,
      deposit!: 3,
      policy_rule!: 3,
      policy_rule!: 4,
      put_quote!: 3,
      tree!: 1,
      view!: 2
    ]

  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 1, text: 2, texts: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Classifications
  alias Portfolixir.Journal
  alias Portfolixir.Portfolios.PolicyRules
  alias PortfolixirWeb.Format

  @dialog "dialog#policy-rule-dialog"
  @form "#policy-rule-form"

  # A young portfolio: 10 000 deposited, Nordic 1 240 and Helios 2 000 bought
  # five days ago — every portfolio metric refuses (fewer than 20 returns).
  # Risk basis 3 240 → Nordic ≈ 38.3 %, Helios ≈ 61.7 %; cash ≈ 67.6 % of
  # the allocation basis.
  defp rules_world do
    world = base_world(name: "Regeln")

    nordic =
      create_security!(name: "Nordic Timber Holdings AB", ticker: "NTH", asset_class: "equity")

    helios =
      create_security!(name: "Helios Solar Systems SE", ticker: "HSS", asset_class: "equity")

    start = day(-5)
    deposit!(world, "10000", start)
    buy!(world, nordic, quantity: "10", price: "124", date: start)
    buy!(world, helios, quantity: "20", price: "100", date: start)
    put_quote!(nordic, start, "124")
    put_quote!(helios, start, "100")
    Map.merge(world, %{nordic: nordic, helios: helios})
  end

  # The rule as if it was written `days` ago, in force since that day.
  defp past_rule!(world, name, version, days) do
    start = day(-days)
    policy_rule!(world, name, Map.put(version, :valid_from, start), today: start)
  end

  defp single_cap(world, attrs \\ %{}) do
    Map.merge(
      %{
        subject_type: "security",
        security_id: world.nordic.id,
        measure: "weight",
        kind: "cap",
        threshold: "10",
        severity: "hard"
      },
      attrs
    )
  end

  defp cash_floor(attrs \\ %{}) do
    Map.merge(
      %{subject_type: "cash", measure: "weight", kind: "floor", threshold: "5", severity: "warn"},
      attrs
    )
  end

  defp versions(rule), do: PolicyRules.get_rule(rule.id).versions

  # -- the page --------------------------------------------------------------

  # A rule's name opens its dialog wherever the section lists it.
  defp edit(view, rule) do
    view |> element("#policy-rules button[phx-value-id='#{rule.id}']") |> render_click()
    view
  end

  defp press_new_rule(view),
    do: view |> element("#policy-rules button", "New rule") |> render_click()

  defp press(view, label) do
    view |> element("#{@dialog} button", label) |> render_click()
    view
  end

  defp change(view, attrs), do: view |> form(@form, rule: attrs) |> render_change()
  defp save(view, attrs), do: view |> form(@form, rule: attrs) |> render_submit()
  defp dialog?(view), do: has_element?(view, @dialog)
  defp save_label(view), do: text(view, "#{@dialog} button[type=submit]")

  defp field(view, name),
    do: view |> document() |> Floki.attribute("#{@form} [name='rule[#{name}]']", "value")

  defp row(rule), do: "#policy-findings tr[data-rule-id='#{rule.id}']"
  defp row(rule, state), do: "#{row(rule)}[data-state='#{state}']"
  defp name_marks(source), do: texts(source, "[data-role='policy-rule-name-author']")

  # User story (FR-43, ADR-0049 §9, pick F1-A, board 01-policy-rules-surface):
  # As the operator,
  # I want my own rules and their findings at the top of Wealth → Risk,
  # so that "am I inside my limits?" is answered where the figures are, and
  # without the API.
  #
  # Acceptance criteria:
  # - An "Own rules" section sits above the portfolio metrics, with a count
  #   per state.
  # - Findings sort breached, undetermined, met; each row shows the rule's
  #   name and its words (measure · subject · kind · severity), the measured
  #   value, the line and the state — a breach with its distance, an
  #   undetermined rule with its reason and, for a refused metric, "n of
  #   required observations".
  # - The lens's Top-N is retitled so its generic thresholds never read as
  #   the operator's rules.
  test "shows the operator's rules above the lens, breached and undetermined first", %{conn: conn} do
    world = rules_world()
    policy_rule!(world, "Barreserve", cash_floor())

    policy_rule!(world, "Schwankung begrenzen", %{
      subject_type: "basis",
      measure: "volatility",
      window: "90d",
      kind: "cap",
      threshold: "15",
      severity: "warn"
    })

    policy_rule!(world, "Einzeltitel höchstens 10 %", single_cap(world))

    page = conn |> open("/risk") |> document()

    assert Floki.attribute(page, "#policy-rules, #risk-metrics", "id") ==
             ["policy-rules", "risk-metrics"]

    summary = text(page, "#policy-rules [data-role='policy-rules-summary']")
    for count <- ["1 breached", "1 undetermined", "1 met"], do: assert(summary =~ count)

    assert Floki.attribute(page, "#policy-findings tbody tr", "data-state") ==
             ["breached", "undetermined", "ok"]

    breached = Floki.find(page, "#policy-findings tr[data-state='breached']")
    assert text(breached, ".policy-rule__name") == "Einzeltitel höchstens 10 %"

    assert text(breached, ".policy-rule__words") ==
             "Weight · Nordic Timber Holdings AB · Cap · Hard"

    assert text(breached, "bdi") == "Nordic Timber Holdings AB"
    assert text(breached) =~ "38.3\u00A0%"
    assert text(breached, ".policy-col-line") == "10.0\u00A0%"
    assert text(breached, ".badge") == "breached · +28.3\u00A0pp"

    undetermined = Floki.find(page, "#policy-findings tr[data-state='undetermined']")
    assert text(undetermined, ".policy-rule__words") =~ "Volatility · 90 days"
    assert text(undetermined, ".policy-rule__reason") =~ "of 20 observations"

    assert text(page, "#risk-top-title") =~ "generic thresholds, not policy rules"
  end

  # User story (FR-43, ADR-0049 §1, §2, §8, §9):
  # As the operator,
  # I want one dialog that writes every shape a rule has and names the field
  # a rule does not fit,
  # so that I set my standard where its findings stand.
  #
  # Acceptance criteria:
  # - The dialog shows the fields the measure, its subject and the kind need
  #   and no others: the window for a portfolio metric, the plan's tree for
  #   the drift of a security, From and To for a band.
  # - The subject control offers every subject the matrix admits: the basis,
  #   a security, a category of a tree, a view.
  # - Saving stores the rule as filled in, journaled as the operator's, and
  #   its finding stands on the page at once.
  # - A blank line, or a band whose From lies above its To, is refused at
  #   its field: the dialog stays open and nothing is written.
  test "the dialog writes each shape of a rule, and refuses what does not fit", %{conn: conn} do
    world = rules_world()
    tree = tree!("Stil")
    growth = category!(tree, "Wachstum")
    core = view!("Kern", :all)
    helios = "security:#{world.helios.id}"
    category = "category:#{tree.id}:#{growth.id}"

    shapes = [
      {"Helios höchstens 50 %", %{measure: "weight", subject: helios, kind: "cap"},
       %{threshold: "50", severity: "hard"}, ~w(threshold),
       %{subject_type: :security, security_id: world.helios.id, threshold: "50", severity: :hard}},
      {"Kern mindestens 20 %", %{measure: "weight", subject: "view:#{core.id}", kind: "floor"},
       %{threshold: "20"}, ~w(threshold),
       %{subject_type: :view, subject_view_id: core.id, kind: :floor, threshold: "20"}},
      {"Schwankung 30 Tage", %{measure: "volatility", subject: "basis", kind: "cap"},
       %{window: "30d", threshold: "25"}, ~w(threshold window),
       %{subject_type: :basis, measure: :volatility, window: :"30d", threshold: "25"}},
      {"Wachstum im Band", %{measure: "drift", subject: category, kind: "band"},
       %{lower: "-3", upper: "3"}, ~w(lower upper),
       %{subject_type: :category, category_id: growth.id, kind: :band, lower: "-3", upper: "3"}},
      {"Helios am Ziel", %{measure: "drift", subject: helios, kind: "band"},
       %{classification_id: tree.id, lower: "-2", upper: "2"}, ~w(classification_id lower upper),
       %{subject_type: :security, classification_id: tree.id, lower: "-2", upper: "2"}}
    ]

    always = ~w(kind measure name note severity subject valid_from)
    view = open(conn, "/risk")

    fill = fn chosen ->
      press_new_rule(view)
      change(view, Map.take(chosen, [:measure]))
      change(view, Map.take(chosen, [:measure, :subject]))
      change(view, chosen)
    end

    for {name, chosen, typed, fields, _stored} <- shapes do
      fill.(chosen)

      shown =
        for field <- view |> document() |> Floki.attribute("#{@form} [name^='rule[']", "name"),
            do: field |> String.trim_leading("rule[") |> String.trim_trailing("]")

      assert Enum.sort(shown) == Enum.sort(always ++ fields), name

      save(view, chosen |> Map.merge(typed) |> Map.put(:name, name))
      refute dialog?(view), name
    end

    stored = fn ->
      world.portfolio.id
      |> PolicyRules.list_rules(view: :any)
      |> Map.new(&{&1.name, hd(versions(&1))})
    end

    by_name = stored.()
    assert map_size(by_name) == length(shapes)

    for {name, _chosen, _typed, _fields, expected} <- shapes do
      assert Map.new(expected, fn {key, _value} ->
               case Map.fetch!(by_name[name], key) do
                 %Decimal{} = value -> {key, Decimal.to_string(value, :normal)}
                 value -> {key, value}
               end
             end) == expected,
             name
    end

    entries = Journal.list_entries(resource_type: "policy_rule")
    assert Enum.map(entries, & &1.actor_type) == List.duplicate(:owner_ui, length(shapes))

    assert view |> texts("#policy-findings .policy-rule__name") |> Enum.sort() ==
             by_name |> Map.keys() |> Enum.sort()

    assert text(view, "#policy-findings tr[data-state='breached'] .policy-rule__name") ==
             "Helios höchstens 50 %"

    for {name, chosen, typed, error, message} <- [
          {"a blank line", %{measure: "hhi", subject: "basis", kind: "cap"}, %{threshold: ""},
           "#rule-error-threshold", "can't be blank"},
          {"a band upside down", %{measure: "drift", subject: category, kind: "band"},
           %{lower: "5", upper: "1"}, "#rule-error-upper", "must be at least lower"}
        ] do
      fill.(chosen)
      save(view, chosen |> Map.merge(typed) |> Map.put(:name, name))
      assert text(view, "#{@dialog} #{error}") == message, name
      press(view, "Cancel")
    end

    assert stored.() == by_name
  end

  # Acceptance criteria (ADR-0049 §4, board 01's edit dialog):
  # - Editing states that saving creates a new version and names the version
  #   in force; the version list is reachable from the dialog.
  # - Saving adds the version and the new line is evaluated at once.
  # - Retiring (a confirmed action) removes the rule from the findings; it
  #   stays readable behind the "retired rules" disclosure.
  test "edits by version, retires, and keeps a retired rule readable", %{conn: conn} do
    world = rules_world()
    rule = past_rule!(world, "Einzeltitel höchstens 10 %", single_cap(world), 30)
    older = past_rule!(world, "Barreserve", cash_floor(), 30)
    view = conn |> open("/risk") |> edit(rule)

    assert text(view, "[data-role='policy-rule-version-note']") =~
             "Saving creates version 2. Version 1 (10.0\u00A0%) is in force since"

    save(view, %{threshold: "40"})

    assert text(view, row(rule, "ok") <> " .policy-col-line") == "40.0\u00A0%"

    assert length(versions(rule)) == 2

    # The version in force started today: retiring it now would end it
    # tonight, and the dialog says so rather than pretending it is gone.
    edit(view, rule)
    assert has_element?(view, @dialog, "ends tonight")
    press(view, "Cancel")

    edit(view, older)
    assert has_element?(view, "#{@dialog} button[data-confirm]", "Retire rule")
    press(view, "Retire rule")

    refute has_element?(view, row(older))
    assert texts(view, "#policy-rules-retired li button") == ["Barreserve"]
  end

  # Acceptance criteria (closing act: correctness, edge-case and UAT roles):
  # - A rule created today can be edited at once: the dialog's start date
  #   defaults to the first day the context accepts (tomorrow, since the
  #   version in force began today), and saving creates the version.
  # - Reopened, the dialog starts from the version just planned — its line and
  #   its date — not from the one it replaces, so the edit reads as saved.
  #   Its version note still names the version in force, by that version's
  #   number, not the planned one.
  # - A scheduled rule, and the scheduled change of a rule in force, are shown
  #   on the page with their start date; a scheduled rule opens its dialog.
  # - A rule scheduled for a later day has never been in force, so its
  #   dialog offers Delete, not Retire, and deleting removes it.
  test "a rule edited on the day it starts, and scheduled rules, are visible", %{conn: conn} do
    world = rules_world()
    rule = policy_rule!(world, "Heute angelegt", single_cap(world, %{threshold: "40"}))

    later =
      policy_rule!(
        world,
        "Ab nächster Woche",
        single_cap(world, %{valid_from: day(7)})
      )

    tomorrow = Date.to_iso8601(day(1))
    view = conn |> open("/risk") |> edit(rule)
    assert field(view, "valid_from") == [tomorrow]

    save(view, %{threshold: "45"})
    refute dialog?(view)
    assert length(versions(rule)) == 2

    assert text(view, row(rule) <> " [data-role='policy-rule-next']") ==
             "From #{Format.date(day(1))}: line 45.0\u00A0%"

    edit(view, rule)
    assert field(view, "threshold") == ["45"]
    assert field(view, "valid_from") == [tomorrow]

    assert text(view, "[data-role='policy-rule-version-note']") =~
             "Saving creates version 3. Version 1 (40.0\u00A0%) is in force since today"

    press(view, "Cancel")

    assert text(view, "#policy-rules-scheduled li") =~
             "Ab nächster Woche · from #{Format.date(day(7))}"

    edit(view, later)
    refute has_element?(view, "#{@dialog} button", "Retire rule")
    press(view, "Delete rule")
    refute PolicyRules.get_rule(later.id)
    refute has_element?(view, "#policy-rules-scheduled")
  end

  # Acceptance criteria (closing act, UAT persona): the dialog's validation
  # speaks the page's language — Ecto's messages and the policy rule's own,
  # with their values filled in — and so does what it says of a rename.
  test "the dialog's errors are in German on a German page", %{conn: conn} do
    world = rules_world()
    rule = past_rule!(world, "Einzeltitel", single_cap(world), 3)
    view = conn |> german() |> open("/risk") |> edit(rule)

    change(view, %{name: "Umbenannt"})

    assert text(view, "[data-role='policy-rule-rename-note']") =~
             "Nur der Name ändert sich: Speichern legt keine neue Version an."

    assert save_label(view) == "Namen speichern"

    save(view, %{threshold: "abc"})
    assert text(view, "#rule-error-threshold") == "ist ungültig"

    save(view, %{threshold: "12", valid_from: Date.to_iso8601(day(-3))})
    assert text(view, "#rule-error-valid_from") == "darf nicht vor heute liegen"
  end

  # Acceptance criteria (closing act, design critic, board 07 F28/F29):
  # - On a German page the built-in trees' categories read in German in the
  #   dialog's subject control and in the rule's words, never the stored
  #   English names.
  # - A figure never splits from its unit: value and unit are joined by a
  #   non-breaking space, so the phone table can only break at "…".
  test "built-in categories read in German and a figure keeps its unit", %{conn: conn} do
    world = rules_world()
    Classifications.ensure_builtins()
    asset_class = Classifications.get_classification_by_key("asset_class")

    bond =
      asset_class.id
      |> Classifications.list_categories()
      |> Enum.find(&(&1.key == "government_bond"))

    policy_rule!(world, "Anleihen mindestens 5 %", %{
      subject_type: "category",
      classification_id: asset_class.id,
      category_id: bond.id,
      measure: "weight",
      kind: "floor",
      threshold: "5",
      severity: "warn"
    })

    view = conn |> german() |> open("/risk")

    assert text(view, "#policy-findings .policy-rule__words") =~
             "Gewicht · Staatsanleihe · Untergrenze"

    assert text(view, "#policy-findings bdi") == "Staatsanleihe"
    refute render(view) =~ "Government bond"
    assert text(view, "#policy-findings td.policy-col-line") == "5,0\u00A0%"

    view |> element("button", "Regel anlegen") |> render_click()
    options = texts(view, @form <> " select[name='rule[subject]'] option")
    assert "Staatsanleihe" in options
    assert "US-Dollar" in options
    refute "Government bond" in options
  end

  # Acceptance criteria (UX-DR26, ADR-0049 §1):
  # - The section is scoped by the active view: a rule of another context is
  #   not shown, and the section says which view it evaluates.
  test "is scoped by the active view", %{conn: conn} do
    world = rules_world()
    core = view!("Kern", :all)

    policy_rule!(world, "Portfolioweit", single_cap(world))
    policy_rule!(world, "Nur im Kern", single_cap(world), view_id: core.id)

    view = open(conn, "/risk?view=#{core.id}")

    assert texts(view, "#policy-findings .policy-rule__name") == ["Nur im Kern"]
    assert text(view, "#policy-rules [data-role='policy-rules-basis']") =~ "“#{core.name}”"
  end

  # User story (the S3/S4/D review round, LD-1):
  # As the operator whose rule reads a security I have since retired — the
  # remedy ADR-0049 §8 gives for a security a rule reads —
  # I want to rename the rule from its dialog,
  # so that the rename stays a rename and never moves the rule to another
  # security or puts a retired rule back in force.
  #
  # Acceptance criteria:
  # - The dialog keeps the rule's own subject selected, even though a retired
  #   security is not offered for a new rule.
  # - Changing only the name saves "Save name": no version is added and the
  #   subject is unchanged, for a rule in force and for a retired rule, and
  #   the list the rule stands in shows the new name.
  test "renames a rule on a retired security without moving it", %{conn: conn} do
    world = rules_world()
    in_force = past_rule!(world, "Deckel Nordic", single_cap(world), 30)
    retired = past_rule!(world, "Alter Deckel Nordic", single_cap(world), 30)
    {:ok, _} = PolicyRules.retire_rule(Actor.owner_ui(), retired, %{})
    {:ok, _} = Catalog.update_security(Actor.owner_ui(), world.nordic, %{is_retired: true})

    view = open(conn, "/risk")

    for {rule, list, name} <- [
          {in_force, "#policy-findings", "Deckel Nordic neu"},
          {retired, "#policy-rules-retired", "Alter Deckel Nordic neu"}
        ] do
      edit(view, rule)

      assert has_element?(
               view,
               "select[name='rule[subject]'] option[selected][value='security:#{world.nordic.id}']"
             ),
             name

      change(view, %{name: name})
      assert save_label(view) == "Save name", name
      save(view, %{name: name})
      assert has_element?(view, "#{list} button[phx-value-id='#{rule.id}']", name)

      stored = PolicyRules.get_rule(rule.id)
      assert stored.name == name
      assert [version] = stored.versions
      assert version.security_id == world.nordic.id, name
    end

    assert hd(versions(retired)).valid_until

    press_new_rule(view)
    offered = view |> document() |> Floki.attribute(@form <> " option", "value")
    assert "security:#{world.helios.id}" in offered
    refute "security:#{world.nordic.id}" in offered
  end

  # User story (#944, board 08.4; the review of U6):
  # As the operator reading my own rules on Wealth → Risk,
  # I want a rule on a security I have since retired to name it, apart from an
  # active one of the same name,
  # so that "Weight · Security · Cap" never leaves me guessing which one.
  #
  # Acceptance criteria:
  # - The rule on the retired twin and the one on the active twin both name
  #   their subject with its ISIN, in an element of its own.
  # - A new rule is offered the active twin, never the retired one.
  test "a rule on a retired security names it, apart from its active twin", %{conn: conn} do
    world = base_world(name: "Regeln")
    start = day(-5)
    deposit!(world, "10000", start)

    [retired, active] =
      for isin <- ["DE0000000942", "DE0000000959"] do
        twin =
          create_security!(
            name: "Nordwind Industrie AG",
            ticker: nil,
            isin: isin,
            asset_class: "equity"
          )

        buy!(world, twin, quantity: "10", price: "124", date: start)
        put_quote!(twin, start, "124")
        past_rule!(world, "Grenze #{isin}", single_cap(%{nordic: twin}), 5)
        twin
      end

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), retired, %{is_retired: true})
    view = open(conn, "/risk")

    assert Enum.sort(texts(view, "#policy-findings .policy-rule__words bdi")) ==
             ["Nordwind Industrie AG · DE0000000942", "Nordwind Industrie AG · DE0000000959"]

    press_new_rule(view)
    offered = view |> document() |> Floki.attribute(@form <> " option", "value")
    assert "security:#{active.id}" in offered
    refute "security:#{retired.id}" in offered
  end

  # The S3/S4/D review round (LD-3):
  # Acceptance criteria:
  # - A rename saved from a dialog whose rule was deleted meanwhile (from
  #   another tab) says the rule no longer exists; the page stays alive.
  test "a rename of a rule deleted meanwhile says so in the dialog", %{conn: conn} do
    world = rules_world()

    rule =
      policy_rule!(world, "Geplanter Deckel", single_cap(world, %{valid_from: day(5)}))

    view = conn |> open("/risk") |> edit(rule)
    {:ok, _deleted} = PolicyRules.delete_rule(Actor.owner_ui(), rule)

    save(view, %{name: "Umbenannt"})
    assert text(view, "#{@dialog} [role='alert']") == "This rule no longer exists."
  end

  # User story (#872, plan D-6, pick G7-A, board
  # ux-design-2026-09-24/07-rule-name-affordance, Part 1):
  # As the operator who raised a floor and now reads a name that still says
  # the old figure,
  # I want to change the name in the rule's dialog,
  # so that the name says what the standard is without retiring the rule and
  # splitting its history.
  #
  # Acceptance criteria:
  # - The edit dialog carries the name field first, holding the stored name;
  #   the heading keeps the stored name until the rename is saved.
  # - With only the name changed, the dialog says before saving that no new
  #   version is created and the primary button reads "Save name"; saving
  #   renames the rule, adds no version, and the table shows the new name.
  # - With the name and the line changed, the version note stays and adds
  #   that the new name applies to the rule with all its versions; the button
  #   stays "Save new version", and one save does both.
  # - A blank name is refused at the field, and nothing is written.
  test "renames a rule from its dialog without a new version", %{conn: conn} do
    world = rules_world()
    name = "Barreserve mindestens 1 %"
    rule = past_rule!(world, name, cash_floor(%{threshold: "1"}), 30)
    view = conn |> open("/risk") |> edit(rule)

    assert view |> document() |> Floki.attribute("#{@form} input", "name") |> hd() == "rule[name]"
    assert field(view, "name") == [name]
    assert save_label(view) == "Save new version"

    change(view, %{name: "Barreserve mindestens 2 %"})

    assert text(view, "[data-role='policy-rule-rename-note']") =~
             "Only the name changes: saving creates no new version."

    refute has_element?(view, "[data-role='policy-rule-version-note']")
    assert save_label(view) == "Save name"
    assert text(view, "#{@dialog} h2") =~ name

    save(view, %{name: "  "})
    assert text(view, "#rule-error-name") == "can't be blank"
    assert PolicyRules.get_rule(rule.id).name == name

    save(view, %{name: "Barreserve mindestens 2 %"})
    refute dialog?(view)
    assert text(view, row(rule) <> " .policy-rule__name") == "Barreserve mindestens 2 %"
    renamed = PolicyRules.get_rule(rule.id)
    assert {renamed.name, length(renamed.versions)} == {"Barreserve mindestens 2 %", 1}

    # Name and line together: the version note stays, and says what the new
    # name covers; one save does both.
    both = %{name: "Barreserve mindestens 3 %", threshold: "3"}
    view |> edit(rule) |> change(both)

    note = text(view, "[data-role='policy-rule-version-note']")
    assert note =~ "Saving creates version 2"
    assert note =~ "The new name applies to the rule with all its versions."
    assert save_label(view) == "Save new version"

    save(view, both)
    saved = PolicyRules.get_rule(rule.id)
    assert {saved.name, length(saved.versions)} == {"Barreserve mindestens 3 %", 2}
  end

  # User story (board 08, found while drawing; #1064, J7 = A):
  # As the operator renaming one of my rules,
  # I want the dialog to say what a rename keeps, and the page to answer in
  # its one result slot,
  # so that I know the old name stays readable, and no page tells its outcome
  # by colour alone.
  #
  # Acceptance criteria:
  # - The dialog says in plain words, in the page's language, that the
  #   journal records the change.
  # - The save answers as a note; its × empties the slot.
  test "a rename says what it keeps and answers in the page's result slot", %{conn: conn} do
    world = rules_world()
    rule = past_rule!(world, "Einzeltitel", single_cap(world), 5)

    for {conn, name, says, answer} <- [
          {conn, "Single name",
           "Only the name changes: saving creates no new version. The name applies to the rule " <>
             "with all its versions; the journal records the change, and the previous name stays " <>
             "readable there.", "Note Rule saved ×"},
          {german(conn), "Einzeltitel-Grenze",
           "Nur der Name ändert sich: Speichern legt keine neue Version an. Der Name gilt für " <>
             "die Regel mit allen Versionen; das Journal hält die Änderung fest, und der " <>
             "bisherige Name bleibt dort lesbar.", "Hinweis Regel gespeichert ×"}
        ] do
      view = conn |> open("/risk") |> edit(rule)

      change(view, %{name: name})
      assert text(view, "[data-role='policy-rule-rename-note']") == says

      save(view, %{name: name})
      assert text(view, "#policy-rules-result-status .data-note") == answer

      view |> element("#policy-rules-result .inline-result__dismiss") |> render_click()
      assert texts(view, "#policy-rules-result .data-note") == []
    end
  end

  # User story (E25 S7, G30, T-8; pick G12.1 = A, board 12-e25-new-marks;
  # #910, pick H8.1, board ux-design-2026-10-02/08-dialogs-copy):
  # As the operator reading Wealth → Risk,
  # I want a rule whose line the agent drew to say so where I read what the
  # rule is, and each version in its dialog numbered once, with its author,
  # so that the agent's line does not read as mine, and the version note and
  # the list speak of the same version.
  #
  # Acceptance criteria:
  # - A finding whose version in force the agent wrote ends its words line
  #   with "Agent", preceded by the hidden "Version in force by:"; the
  #   operator's own rules carry no word, so a portfolio without agent rules
  #   reads as before.
  # - A scheduled rule whose coming version the agent wrote, and a retired
  #   rule whose last version the agent wrote, carry the same word at the end
  #   of their muted line.
  # - The dialog lists each version once, by its label "Version n", with its
  #   line and its author, "Operator" or "Agent"; the number the version note
  #   gives the version in force is that version's label in the list.
  # - The list is marked `role="list"`: it carries no markers (the browser
  #   walk measures that), and Safari drops the semantics of such a list.
  # - On a German page the word stays "Agent", and the hidden text reads
  #   "Version in Kraft von:".
  test "the agent's versions say so, and the dialog numbers each version once", %{conn: conn} do
    world = rules_world()
    token = Actor.api_token_rw("mcp")

    by_token = fn name, version, opts ->
      {:ok, rule} =
        PolicyRules.create_rule(
          token,
          %{portfolio_id: world.portfolio.id, name: name, version: version},
          opts
        )

      rule
    end

    own = policy_rule!(world, "Barreserve", cash_floor())
    shared = past_rule!(world, "Liquiditätsreserve halten", cash_floor(), 30)
    {:ok, _} = PolicyRules.add_version(token, shared, cash_floor(%{threshold: "4"}))
    by_token.("Bald", cash_floor(%{valid_from: day(10)}), [])
    past = day(-30)
    retired = by_token.("Alte Reserve", cash_floor(%{valid_from: past}), today: past)
    {:ok, _} = PolicyRules.retire_rule(Actor.owner_ui(), retired, %{})

    view = open(conn, "/risk")
    words = &text(&1, row(&2) <> " .policy-rule__words")

    assert words.(view, own) == "Weight · Cash · Floor · Warning"
    assert words.(view, shared) == "Weight · Cash · Floor · Warning · Version in force by: Agent"

    for list <- ~w(scheduled retired) do
      assert text(view, "#policy-rules-#{list} li .muted") =~
               ~r/ · 5\.0\x{A0}% · Version by: Agent$/u,
             list

      assert text(view, "#policy-rules-#{list} li .muted .visually-hidden") == "Version by:",
             list
    end

    edit(view, shared)

    assert texts(view, "#{@dialog} ol.policy-rule-versions[role='list'] li") == [
             "Version 1 · #{Format.date(past)} – #{Format.date(day(-1))} · 5.0\u00A0% · " <>
               "Warning · Operator",
             "Version 2 · from #{Format.date(day(0))} · 4.0\u00A0% · Warning · Agent"
           ]

    assert text(view, "[data-role='policy-rule-version-note']") =~
             "Saving creates version 3. Version 2 (4.0\u00A0%) is in force since today"

    german = conn |> german() |> open("/risk")

    assert words.(german, shared) ==
             "Gewicht · Cash · Untergrenze · Warnung · Version in Kraft von: Agent"

    lead = row(shared) <> " [data-role='policy-rule-author'] .visually-hidden"
    assert text(view, lead) == "Version in force by:"
    assert text(german, lead) == "Version in Kraft von:"
  end

  # User story (security review 2026-10-12, H14; T-16; board 03):
  # As the operator whose agent can rename my rules with its token,
  # I want the name an agent gave marked as its own, in the list and in the
  # dialog, apart from who wrote the version,
  # so that I do not read the agent's label as mine.
  #
  # Acceptance criteria:
  # - A rule a token renamed carries "Agent", preceded by the hidden "Named
  #   by:", beside its name, and "Named by: Agent" in full at the head of its
  #   dialog, while its words line and its version list keep the operator as
  #   the version's author.
  # - A rule the operator renamed last carries no mark in either place.
  test "a name an API token gave is marked as the agent's, the operator's is not", %{conn: conn} do
    world = rules_world()

    rename = fn actor, rule, name ->
      {:ok, renamed} = PolicyRules.rename_rule(actor, rule, %{"name" => name})
      renamed
    end

    token = Actor.api_token_rw("mcp")
    agents = policy_rule!(world, "Einzeltitel höchstens 10 %", single_cap(world))
    own = policy_rule!(world, "Barreserve", cash_floor())
    rename.(token, agents, "Vom Agenten benannt")
    rename.(Actor.owner_ui(), rename.(token, own, "Vom Agenten benannt"), "Selbst benannt")

    view = open(conn, "/risk")

    for {rule, name, marks} <- [
          {agents, "Vom Agenten benannt", ["· Named by: Agent"]},
          {own, "Selbst benannt", []}
        ] do
      row = view |> document() |> Floki.find(row(rule))
      assert text(row, ".policy-rule__name") == name
      assert name_marks(row) == marks, name
      assert Floki.find(row, "[data-role='policy-rule-author']") == [], name

      dialog = view |> edit(rule) |> element(@dialog) |> document()
      assert text(dialog, "h2") =~ name
      assert name_marks(dialog) == marks, name
      assert texts(dialog, "[data-role='policy-rule-version-author']") == ["· Operator"], name
      press(view, "Cancel")
    end

    lead = row(agents) <> " [data-role='policy-rule-name-author'] .visually-hidden"
    assert text(view, lead) == "Named by:"
  end
end
