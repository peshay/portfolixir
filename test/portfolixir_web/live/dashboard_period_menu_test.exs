defmodule PortfolixirWeb.DashboardPeriodMenuTest do
  # The period's control above a dashboard (ADR-0062's amendment of
  # 2026-11-25, point 6; board ux-design-2026-11-25-sprint32/04 ① and ②):
  # the quick choice as chips and one button that opens the menu of every
  # period, ★ to add or remove a quick choice, and the dialog of an own
  # period. What a widget draws for a period is dashboard_period_test.exs
  # and, for an own one, dashboard_saved_period_test.exs; how a typed day is
  # read test/portfolixir_web/date_input_test.exs. The browser half (the
  # keyboard's focus, the sheet at a phone's width) is
  # test/browser/dashboard_period_menu_test.exs. Every name is synthetic.
  #
  # group: :periods -- a period's create takes the count lock of
  # `Portfolixir.LockTable` row 31, a dashboard's that of row 30: every module
  # that creates a period joins the group and takes the period's lock first.
  # So `board!/0` comes after a test's first period, and a test whose first
  # period is made in the dialog opens the shipped template and stores none.
  use PortfolixirWeb.ConnCase, async: true, group: :periods

  import Phoenix.LiveViewTest
  import Portfolixir.DashboardFixtures, only: [dashboard!: 2, stacked: 1]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [attribute: 3, document: 1, open: 2, text: 2, texts: 2]

  import PortfolixirWeb.PeriodMenuHelpers,
    only: [
      active_period: 1,
      open_period_dialog: 2,
      open_period_menu: 1,
      pick_period: 2,
      save_period: 2
    ]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Clock
  alias Portfolixir.Periods
  alias PortfolixirWeb.Format

  @menu "#dashboard-period-menu"
  @toggle "[data-role='period-menu-toggle']"
  @say "[data-role='period-say']"

  # The dashboard `/` opens: one small widget under the bar.
  defp board!, do: dashboard!("Overview", stacked([{"total_value", "S"}]))

  defp own!(name, from, to \\ nil) do
    {:ok, own} =
      Periods.create_saved(Actor.owner_ui(), %{"name" => name, "from" => from, "to" => to})

    own
  end

  defp chips(view), do: texts(view, "[data-role='dashboard-period'] button")
  defp label(view), do: text(view, "[data-role='period-menu-label']")

  defp star(view, key),
    do: view |> element("[data-role='period-star'][data-period='#{key}']") |> render_click()

  defp periods_of(nodes), do: Floki.attribute(nodes, "data-period")

  # User story:
  # As the operator,
  # I want only my quick choice in the bar and every other period one
  # click away in one menu,
  # so that the bar stays calm and nothing I might want is missing.
  #
  # Acceptance criteria:
  # - With nothing stored, the bar shows 1W, lfd. Monat, YTD, 1J, Max, with
  #   1J pressed, and the button „Zeitraum ▾“, closed (aria-expanded false).
  # - The button opens the menu: four groups, each named by its heading —
  #   „Rollierend · bis heute“ (1T to Max), „Kalender“ (lfd. Monat,
  #   Vormonat, lfd. Quartal, Vorquartal, Q1 to Q4 of this year, YTD,
  #   Vorjahr), „Eigene · gespeichert“, „Jahr“ (this year and the five
  #   before); a quarter not yet begun is drawn and cannot be chosen.
  # - Each option's ★ is pressed exactly for the quick choice, and the
  #   menu's footnote says what it means, why a quarter is dashed and why
  #   this quarter stands twice.
  # - A pick in the menu moves the address (`?period=3m`; 1J, the default,
  #   is not named in it), tells the browser's memory, closes the menu and
  #   names the period on the button; Escape closes it without a pick.
  test "the bar holds the quick choice and one button; the menu has four groups", %{conn: conn} do
    board!()
    view = conn |> german() |> open("/")

    assert chips(view) == ["1W", "lfd. Monat", "YTD", "1J", "Max"]
    assert text(view, "[data-role='dashboard-period'] [aria-pressed='true']") == "1J"
    assert label(view) == "Zeitraum"
    assert active_period(view) == "1y"

    assert has_element?(
             view,
             "#dashboard-period-memory[phx-hook='PeriodMemory'][data-storage-key='dashboard.period'][data-addressed='false']"
           )

    assert has_element?(
             view,
             "#{@toggle}[aria-expanded='false'][aria-controls='dashboard-period-menu']"
           )

    refute has_element?(view, @menu)

    open_period_menu(view)
    assert has_element?(view, "#{@toggle}[aria-expanded='true']")
    page = document(view)

    groups =
      for group <- Floki.find(page, "#{@menu} [role='group']") do
        [labelled_by] = Floki.attribute(group, "aria-labelledby")

        {text(page, "#" <> labelled_by),
         group |> Floki.find("[data-role='period-option']") |> periods_of()}
      end

    today = Clock.today()

    assert groups == [
             {"Rollierend · bis heute", Periods.rolling()},
             {"Kalender", Periods.calendar()},
             {"Eigene · gespeichert", []},
             {"Jahr", Enum.map(today.year..(today.year - 5)//-1, &"year:#{&1}")}
           ]

    assert page |> Floki.find("[data-role='period-option'][disabled]") |> periods_of() ==
             Enum.reject(Periods.calendar(), &match?({:ok, _}, Periods.resolve(&1)))

    assert page |> Floki.find("[data-role='period-star'][aria-pressed='true']") |> periods_of() ==
             ~w(1w 1y max mtd ytd)

    note = text(page, "#{@menu} [data-role='period-menu-note']")
    quarter = "Q#{div(today.month - 1, 3) + 1} #{rem(today.year, 100)}"
    assert note =~ "★ = in der Leiste als Schnellwahl"
    assert note =~ "ein Klick auf den Stern nimmt einen Zeitraum hinein oder heraus"
    assert note =~ "gestrichelt und ist nicht wählbar"
    assert note =~ "„lfd. Quartal“ und „#{quarter}“ sind heute dasselbe Quartal"

    pick_period(view, "3m")
    assert_patch(view, "/?period=3m")
    assert_push_event(view, "period-memory", %{period: %{"period" => "3m"}})
    refute has_element?(view, @menu)
    assert label(view) == "3M"

    open_period_menu(view)
    view |> element(@menu) |> render_keydown(%{"key" => "Escape"})
    refute has_element?(view, @menu)
    assert_push_event(view, "dashboard-edit-focus", %{ids: ["dashboard-period-menu-toggle"]})
    assert label(view) == "3M"

    pick_period(view, "1y")
    assert_patch(view, "/")
    assert_push_event(view, "period-memory", %{period: %{"period" => "1y"}})
    assert label(view) == "Zeitraum"
  end

  # User story:
  # As the operator,
  # I want a star beside each period that puts it into the bar or takes it
  # out, stored on the server,
  # so that my bar is the same on every device.
  #
  # Acceptance criteria:
  # - ☆ on Vorquartal adds it at the end of the quick choice, stored; the
  #   chip appears in the bar. ★ on 1W takes it out.
  # - A seventh is refused with a sentence in the menu, nothing stored.
  test "a star adds a period to the quick choice and takes it out", %{conn: conn} do
    board!()
    view = conn |> german() |> open("/")
    open_period_menu(view)

    star(view, "prev_quarter")
    assert Periods.quick_choice().keys == ~w(1w mtd ytd 1y max prev_quarter)
    assert chips(view) == ["1W", "lfd. Monat", "YTD", "1J", "Max", "Vorquartal"]

    assert has_element?(
             view,
             "[data-role='period-star'][data-period='prev_quarter'][aria-pressed='true'][aria-label='Schnellwahl: Vorquartal']"
           )

    star(view, "1w")
    assert Periods.quick_choice().keys == ~w(mtd ytd 1y max prev_quarter)

    star(view, "6m")
    assert length(Periods.quick_choice().keys) == 6

    star(view, "3y")
    assert Periods.quick_choice().keys == ~w(mtd ytd 1y max prev_quarter 6m)
    assert has_element?(view, @say, "höchstens 6")
  end

  # User story:
  # As the operator,
  # I want to make a period of my own in the menu, open-ended or fixed, with
  # its days typed as my screen writes them, and see it applied at once with
  # its dates beside its name,
  # so that „Seit Umschichtung“ never leaves me guessing what it spans.
  #
  # Acceptance criteria:
  # - „Eigenen Zeitraum anlegen …“ opens the dialog (a native dialog); its
  #   fields ask for „TT.MM.JJJJ“.
  # - An empty name and a day that does not exist („31.02.2026“) are refused
  #   in the dialog, each at its field; nothing is stored.
  # - „Speichern und anwenden“ stores it, closes the dialog and applies it
  #   (`?period=saved:<id>`): the button names it and its dates stand beside
  #   it, from its first day to today; checked, it joins the quick choice.
  #   GET /api/v1/periods answers the day as an ISO date.
  # - Its ⋯ in the menu opens the same dialog filled in, its days written in
  #   German; a change is stored with the lock_version read.
  # - „Löschen“ deletes it, the menu says so, and the dashboard is back on 1J.
  test "an own period is made, applied, changed and deleted from the menu", %{conn: conn} do
    view = conn |> german() |> open("/")
    open_period_menu(view)
    open_period_dialog(view, :new)

    assert has_element?(view, "dialog#period-dialog[phx-hook='ModalDialog']")

    field = fn name, attribute ->
      attribute(view, "#period-form [name='period[#{name}]']", attribute)
    end

    assert field.("from", "placeholder") == "TT.MM.JJJJ"

    save_period(view, name: "", from: "31.02.2026")

    assert view
           |> document()
           |> Floki.find("#period-dialog [data-role='period-field-error']")
           |> Floki.attribute("data-field") ==
             ~w(name from)

    assert Periods.list_saved() == []

    save_period(view, name: "Seit Umschichtung", from: "01.03.2025", quick: "true")
    assert [%{from: ~D[2025-03-01], to: nil} = own] = Periods.list_saved()
    assert [%{"from" => "2025-03-01", "to" => nil}] = api_data("/api/v1/periods")
    key = "saved:#{own.id}"

    assert_patch(view, "/?" <> URI.encode_query(%{"period" => key}))
    refute has_element?(view, "#period-dialog")
    assert label(view) == "Seit Umschichtung"

    assert text(view, "[data-role='period-dates']") ==
             "01.03.2025 – " <> in_german(Clock.today())

    assert key in Periods.quick_choice().keys
    assert "Seit Umschichtung" in chips(view)

    open_period_menu(view)

    assert text(view, "[data-role='period-own'] [data-role='period-option']") ==
             "Seit Umschichtung"

    open_period_dialog(view, key)
    assert field.("from", "value") == "01.03.2025"

    save_period(view,
      name: "Seit Umschichtung",
      from: "2025-04-01",
      to_mode: "date",
      to: "31.12.2025",
      quick: "true"
    )

    assert %{from: ~D[2025-04-01], to: ~D[2025-12-31], lock_version: 2} =
             Periods.get_saved(own.id)

    assert text(view, "[data-role='period-dates']") == "01.04.2025 – 31.12.2025"

    open_period_menu(view)
    open_period_dialog(view, key)
    assert field.("to", "value") == "31.12.2025"
    view |> element("#period-dialog [data-role='period-delete']") |> render_click()

    assert Periods.list_saved() == []
    assert has_element?(view, @say, "Seit Umschichtung")
    refute "Seit Umschichtung" in chips(view)
    assert active_period(view) == "1y"
  end

  defp in_german(date),
    do: Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn -> Format.date(date) end)

  # User story:
  # As the operator saving an own period in the dialog while my agent
  # changes, deletes or adds periods,
  # I want each refusal said in the dialog, the dialog kept open and
  # nothing stored over the other's change,
  # so that no change is lost unseen and I know why nothing happened.
  #
  # Acceptance criteria:
  # - A period the agent changed since the dialog read it: „Dieser
  #   Zeitraum wurde anderswo geändert …“, the dialog shows it as stored
  #   (the agent's name), and the store is the agent's.
  # - A period the agent deleted since: „Der Zeitraum konnte nicht
  #   gespeichert werden.“, nothing stored again; „Löschen“ then says that
  #   it is gone and closes the dialog.
  # - With fifty stored, a new one: „Es sind fünfzig eigene Zeiträume
  #   gespeichert …“, nothing stored.
  test "the dialog says a stale, a deleted and a 51st period, storing nothing", %{conn: conn} do
    own = own!("Sommer", "2025-06-01")
    board!()
    view = conn |> german() |> open("/")
    open_period_menu(view)
    open_period_dialog(view, "saved:#{own.id}")
    agent = Actor.api_token_rw("mcp")

    refused = fn name ->
      save_period(view, name: name, from: "2025-06-15")
      text(view, "#period-dialog [role='alert']")
    end

    {:ok, _} =
      Periods.replace_saved(agent, own.id, %{
        "name" => "Sommer (Agent)",
        "from" => "2025-07-01",
        "to" => nil,
        "lock_version" => 1
      })

    assert refused.("Sommer (ich)") =~ "Dieser Zeitraum wurde anderswo geändert"
    assert has_element?(view, "#period-form input[name='period[name]'][value='Sommer (Agent)']")
    assert %{name: "Sommer (Agent)", lock_version: 2} = Periods.get_saved(own.id)

    {:ok, _} = Periods.delete_saved(agent, own.id)
    assert refused.("Sommer (ich)") == "Der Zeitraum konnte nicht gespeichert werden."
    assert Periods.list_saved() == []

    view |> element("#period-dialog [data-role='period-delete']") |> render_click()
    assert text(view, @say) == "Diesen Zeitraum gibt es nicht mehr."
    refute has_element?(view, "#period-dialog")

    open_period_menu(view)
    open_period_dialog(view, :new)
    for n <- 1..50, do: own!("Synthetic #{n}", "2025-01-01")
    assert refused.("Einundfünfzig") =~ "Es sind fünfzig eigene Zeiträume gespeichert"
    assert length(Periods.list_saved()) == 50

    view
    |> element("#period-dialog button.button-ghost[phx-click='period_dialog_close']")
    |> render_click()

    refute has_element?(view, "#period-dialog")
  end

  # User story:
  # As the operator whose quick choice is full, or who stars an own period
  # my agent deleted while the menu was open,
  # I want the menu to say why the quick choice did not take it,
  # so that a star never seems to work when nothing was stored.
  #
  # Acceptance criteria:
  # - With six in the quick choice, a period saved with „in der
  #   Schnellwahl zeigen“ is stored and applied, and the menu says the
  #   quick choice holds at most 6; the quick choice is unchanged.
  # - ☆ on an own period deleted since the menu was drawn: „Die
  #   Schnellwahl konnte nicht gespeichert werden.“, the quick choice
  #   unchanged.
  test "a full quick choice and a deleted period's star are said, nothing stored", %{conn: conn} do
    six = ~w(1d 1w 1m 3m 6m 1y)
    {:ok, _} = Periods.put_quick_choice(Actor.owner_ui(), six)
    view = conn |> german() |> open("/")
    open_period_menu(view)
    open_period_dialog(view, :new)
    save_period(view, name: "Seit Umschichtung", from: "2025-03-01", quick: "true")

    [own] = Periods.list_saved()
    assert active_period(view) == "saved:#{own.id}"
    assert has_element?(view, @say, "höchstens 6")
    assert Periods.quick_choice().keys == six

    {:ok, _} = Periods.put_quick_choice(Actor.owner_ui(), ~w(1w 1y))
    open_period_menu(view)
    {:ok, _} = Periods.delete_saved(Actor.api_token_rw("mcp"), own.id)
    star(view, "saved:#{own.id}")

    assert has_element?(view, @say, "Die Schnellwahl konnte nicht gespeichert werden.")
    assert Periods.quick_choice().keys == ~w(1w 1y)
  end

  # User story:
  # As the operator whose agent deleted a period of my quick choice,
  # I want the menu to say once that it left the bar,
  # so that a chip does not vanish without a word.
  #
  # Acceptance criteria:
  # - The bar leaves the deleted period out; the open menu says, in one
  #   sentence, that an own period of the quick choice was deleted.
  # - The next star stores the choice without it, and the sentence is gone.
  test "a deleted period of the quick choice drops out, said once in the menu", %{conn: conn} do
    summer = own!("Sommer 2026", "2026-06-01", "2026-08-31")
    board!()
    {:ok, _} = Periods.put_quick_choice(Actor.owner_ui(), ["1w", "saved:#{summer.id}", "1y"])
    {:ok, _} = Periods.delete_saved(Actor.api_token_rw("mcp"), summer.id)

    view = conn |> german() |> open("/")
    assert chips(view) == ["1W", "1J"]
    open_period_menu(view)
    assert text(view, "[data-role='period-quick-dropped']") =~ "gelöscht"

    star(view, "max")
    assert Periods.quick_choice() == %{keys: ~w(1w 1y max), default: false, dropped: []}
    refute has_element?(view, "[data-role='period-quick-dropped']")
  end
end
