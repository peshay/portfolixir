defmodule PortfolixirWeb.PortfolioAccountsLiveTest do
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      bucket!: 2,
      cash!: 2,
      cash!: 3,
      depot!: 3,
      portfolio!: 1,
      unique: 1
    ]

  import PortfolixirWeb.PageHelpers,
    only: [attribute: 3, classes: 2, document: 1, text: 2, texts: 2]

  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Portfolios

  defp world, do: base_world(cash_name: "Giro", depot_name: "Depot A")

  # User story (ADR-0024, #491; #806, board variant A):
  # As a local portfolio maintainer,
  # I want one table showing each depot paired with its linked cash account,
  # so that maintaining my account structure feels like one surface instead of
  # two disjoint lists, and can be read before it is edited.
  #
  # Acceptance criteria:
  # - A depot renders one band together with its linked cash account and the
  #   account currency; a cash account no depot links to is a band of its own.
  # - "Liquidity role" and "Buckets" are named in the head.
  # - The bucket cell says without a click what its set applies to, and "No
  #   bucket" as a word when the set is empty.
  test "one table shows each depot with its cash account, unlinked ones on their own", %{
    conn: conn
  } do
    %{portfolio: portfolio, cash: cash, depot: depot} = world()
    lone_cash = cash!(portfolio, "Tagesgeld", "USD")
    {:ok, view, _html} = live(conn, "/portfolios")

    assert view |> document() |> Floki.filter_out("details") |> texts("#accounts-table thead th") ==
             ["Name", "Currency", "Liquidity role", "Balance", "Buckets", "Actions"]

    pair = "#account-row-depot-#{depot.id}"
    assert text(view, "#{pair} .account-row--depot .cell-name") == "Depot A"
    assert text(view, "#{pair} .account-row--cash .cell-name") == "Giro"
    assert text(view, "#{pair} .account-row--cash .cell-currency") == "EUR"
    assert has_element?(view, "#{pair} .account-row--cash #liquidity-role-#{cash.id}")
    assert text(view, "#{pair} [data-role='bucket-scope']") == "Applies to depot and cash account"
    assert text(view, "#{pair} [data-role='bucket-empty']") == "No bucket"

    lone = "#account-row-cash-#{lone_cash.id}"
    assert text(view, "#{lone} .cell-name") == "Tagesgeld Cash account"
    assert text(view, "#{lone} .cell-currency") == "USD"
    assert has_element?(view, "#{lone} #liquidity-role-#{lone_cash.id}")
    assert text(view, "#{lone} [data-role='bucket-scope']") == "Applies to the cash account"

    assert texts(view, "#accounts-table tbody .cell-name") ==
             ["Depot A", "Giro", "Tagesgeld Cash account"]
  end

  # User story (UAT fix round, disciplined table):
  # As a local portfolio maintainer,
  # I want the bands sorted by depot name (case-insensitive) with lone cash
  # accounts appended,
  # so that the table order is stable and predictable.
  test "depots are sorted by name in any letter case, unlinked cash accounts follow", %{
    conn: conn
  } do
    %{portfolio: portfolio, cash: cash} = world()

    depot!(portfolio, cash, "zeta depot")
    depot!(portfolio, cash, "beta")
    cash!(portfolio, "money market")
    cash!(portfolio, "Alpha Cash")

    {:ok, view, _html} = live(conn, "/portfolios")

    assert texts(view, "#accounts-table .account-name") ==
             ["beta", "Depot A", "zeta depot", "Alpha Cash", "money market"]
  end

  # User story (ADR-0024, #491; ADR-0050 L5a):
  # As a local portfolio maintainer whose depots settle against one shared
  # cash account,
  # I want the shared account's controls rendered exactly once,
  # so that later rows read "shared — managed above" instead of duplicating
  # its role, balance, buckets and row menu.
  test "a cash account several depots share has its controls on its first row only", %{conn: conn} do
    %{portfolio: portfolio, cash: cash, depot: depot} = world()
    second = depot!(portfolio, cash, "Depot B")
    # Sets that differ, so the first band shows the cash account's own chips.
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [bucket!("Household").id])

    {:ok, view, _html} = live(conn, "/portfolios")

    for control <- ["liquidity-role", "cash-buckets", "set-balance", "cash-kebab"] do
      assert has_element?(view, "#account-row-depot-#{depot.id} ##{control}-#{cash.id}"), control
    end

    repeated = "#account-row-depot-#{second.id} .account-row--cash"
    assert text(view, repeated) == "Giro shared — managed above EUR"
    refute has_element?(view, "#{repeated} button")

    # The second depot's own row keeps its menu and its own chips.
    assert has_element?(view, "#account-kebab-#{second.id}")

    assert text(view, "#depot-buckets-#{second.id} [data-role='bucket-scope']") ==
             "Applies to the depot"

    refute has_element?(view, "#pair-buckets-#{second.id}")
  end

  # User story:
  # As a local portfolio maintainer with overdraft/reserve accounts,
  # I want a per-account liquidity-role selector on the cash-account page,
  # so that I can classify an account (free cash, credit line, reserve) without
  # the API.
  #
  # Acceptance criteria:
  # - Each listed cash account shows a liquidity-role selector defaulting to
  #   free_cash.
  # - Changing the selector stores the new role and shows it selected.
  test "sets a cash account's liquidity role", %{conn: conn} do
    %{cash: cash} = world()

    {:ok, view, _html} = live(conn, "/portfolios")

    selected = fn ->
      attribute(view, "#liquidity-role-#{cash.id} option[selected]", "value")
    end

    assert selected.() == "free_cash"

    # Drive the form the way the browser does: the account id is carried by the
    # form's hidden input, not hand-fed here. A form-less select did not
    # serialize this, so the role silently failed to persist (#433).
    for role <- ["reserve", "credit_line"] do
      view
      |> element("#liquidity-role-form-#{cash.id}")
      |> render_change(%{"liquidity_role" => role})

      assert Portfolios.get_cash_account(cash.id).liquidity_role == role
      assert selected.() == role
    end
  end

  # User story (ADR-0024, #559):
  # As a local portfolio maintainer,
  # I want each account row to show its bucket memberships as chips — the
  # exclusive scope bucket visually distinct from free tags, with the bucket
  # color when one is set,
  # so that the grouping of my wealth is visible where the accounts live.
  #
  # Acceptance criteria:
  # - The scope bucket's chip comes first and is marked as one, a tag's is not.
  # - A bucket color is applied through a CSS custom property; a bucket
  #   without one leaves the neutral accent tokens in place.
  # - The full name stays readable through the title attribute, and the
  #   control that takes the bucket off names it.
  # - A pair whose depot and cash sets differ shows them apart, never as the
  #   one group that says it covers both.
  test "a bucket's chip shows its kind, its colour and its full name", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    scope = bucket!("Wealth", "scope")

    {:ok, tag} =
      Buckets.create_bucket(Actor.owner_ui(), %{
        name: unique("PP Import 2026-07-12 Broker Depot Transfer"),
        color: "#0f766e"
      })

    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [tag.id, scope.id])
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [scope.id])

    {:ok, view, _html} = live(conn, "/portfolios")

    refute has_element?(view, "#pair-buckets-#{depot.id}")
    assert shown_chips(view, "depot", depot.id) == [scope.name, tag.name]
    assert shown_chips(view, "cash", cash.id) == [scope.name]

    scope_chip = chip("depot", depot.id, scope)
    assert classes(view, scope_chip) == ["bucket-chip", "bucket-chip--scope"]
    assert attribute(view, scope_chip, "style") == ""

    tag_chip = chip("depot", depot.id, tag)
    assert classes(view, tag_chip) == ["bucket-chip"]
    assert attribute(view, tag_chip, "style") == "--chip-color: #0f766e"

    assert attribute(view, "#{tag_chip} [data-role='bucket-remove']", "aria-label") ==
             "Remove bucket #{tag.name}"
  end

  # User story (UAT fix round, disciplined table; #806, variant A):
  # As a local portfolio maintainer whose depot and cash account carry the
  # same buckets,
  # I want the pair to show ONE chip group that says it covers both, and to
  # split it from the row menu,
  # so that identical memberships are not duplicated chip-for-chip.
  #
  # Acceptance criteria:
  # - The merged group renders exactly once, over both rows of the band, and
  #   says what it applies to as a readable line.
  # - "Tag separately" sits in the row menu, not as a fourth control in the
  #   cell; it closes the menu and gives each account its own group, which
  #   says so.
  test "equal buckets show as one group for the pair until Tag separately", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    tag = bucket!("Household")
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [tag.id])
    :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, [tag.id])

    {:ok, view, _html} = live(conn, "/portfolios")

    assert attribute(view, "#account-row-depot-#{depot.id} td.cell-buckets", "rowspan") == "2"
    assert shown_chips(view, "pair", depot.id) == [tag.name]
    assert scope_line(view, "pair", depot.id) == "Applies to depot and cash account"
    refute has_element?(view, "#depot-buckets-#{depot.id}")
    refute has_element?(view, "#cash-buckets-#{cash.id}")
    refute has_element?(view, "#pair-buckets-#{depot.id} [data-role='split-pair']")

    view |> element("#account-kebab-#{depot.id}") |> render_click()
    view |> element("#account-row-menu-#{depot.id} #split-pair-#{depot.id}") |> render_click()

    refute has_element?(view, "#account-row-menu-#{depot.id}")
    refute has_element?(view, "#pair-buckets-#{depot.id}")
    assert shown_chips(view, "depot", depot.id) == [tag.name]
    assert shown_chips(view, "cash", cash.id) == [tag.name]
    assert scope_line(view, "depot", depot.id) == "Applies to the depot"
    assert scope_line(view, "cash", cash.id) == "Applies to the cash account"
  end

  # User story (ADR-0024, #559):
  # As a local portfolio maintainer,
  # I want to add and remove buckets directly on an account row — including
  # creating a new tag inline,
  # so that grouping is a chip edit, not a trip to another page.
  #
  # Acceptance criteria:
  # - A "+" affordance opens a picker listing the not-yet-assigned buckets.
  # - Picking one assigns it through the journaled Buckets context.
  # - The "x" on a chip removes that membership.
  # - Entering a new tag name in the picker creates the bucket and assigns it.
  # - An edit in one account's group leaves the other account alone.
  test "adds, creates and removes buckets of a depot and of its cash account", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    tag = bucket!("Retirement")

    {:ok, view, _html} = live(conn, "/portfolios")

    # The fresh pair is one group; apart, each account has its own.
    view |> element("#account-kebab-#{depot.id}") |> render_click()
    view |> element("#split-pair-#{depot.id}") |> render_click()

    open_picker(view, "depot", depot.id)
    pick(view, "depot", depot.id, tag)
    assert bucket_ids(depot, cash) == {[tag.id], []}

    depot_tag = type_tag(view, "depot", depot.id, "Kids")
    assert depot_tag.dimension == "tag"
    assert bucket_ids(depot, cash) == {Enum.sort([tag.id, depot_tag.id]), []}

    remove(view, "depot", depot.id, tag)
    assert bucket_ids(depot, cash) == {[depot_tag.id], []}

    open_picker(view, "cash", cash.id)
    pick(view, "cash", cash.id, tag)
    cash_tag = type_tag(view, "cash", cash.id, "Reserve")
    assert bucket_ids(depot, cash) == {[depot_tag.id], Enum.sort([tag.id, cash_tag.id])}

    remove(view, "cash", cash.id, tag)
    assert bucket_ids(depot, cash) == {[depot_tag.id], [cash_tag.id]}
  end

  # User story (UAT fix round, disciplined table):
  # As a local portfolio maintainer,
  # I want chip edits on the merged group applied to the depot AND its cash
  # account,
  # so that the group's "depot and cash account" stays true after every write.
  test "an edit of the pair's group is written to both accounts", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    tag = bucket!("Retirement")

    {:ok, view, _html} = live(conn, "/portfolios")

    open_picker(view, "pair", depot.id)
    pick(view, "pair", depot.id, tag)
    assert bucket_ids(depot, cash) == {[tag.id], [tag.id]}

    # Still one group after the write.
    kids = type_tag(view, "pair", depot.id, "Kids")
    both = Enum.sort([tag.id, kids.id])
    assert bucket_ids(depot, cash) == {both, both}

    remove(view, "pair", depot.id, tag)
    assert bucket_ids(depot, cash) == {[kids.id], [kids.id]}
  end

  # User story (ADR-0024, #559; #1162/#1145, Sprint 21 γ5, board 05; the γ
  # closing act, UA1):
  # As the operator adding a bucket to a depot,
  # I want the picker to say what its tags apply to and, in German, "Bucket"
  # as the card and the page do,
  # so that "Neuer Tag" does not first read as "new day".
  #
  # Acceptance criteria:
  # - The pair picker's caption, its field (placeholder and accessible name)
  #   and its button read as the rows say; the German picker holds no "Tag".
  #   In English "tag" carries no second meaning and is the guide's word.
  # - A second press on the "+" closes the picker again.
  test "the pair's picker says what it tags, in each language, and closes on a second +", %{
    conn: conn
  } do
    %{depot: depot} = world()
    picker = "#bucket-picker-pair-#{depot.id}"

    for {language, conn, caption, field, button} <- [
          {"en", conn, "Tags apply to depot & cash", "New tag", "Create tag"},
          {"de", german(conn), "Buckets gelten für Depot & Verrechnungskonto", "Neuer Bucket",
           "Bucket anlegen"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_picker(view, "pair", depot.id)

      assert text(view, "#{picker} .bucket-picker__caption") == caption
      assert attribute(view, "#{picker} input[name='bucket_name']", "placeholder") == field
      assert attribute(view, "#{picker} input[name='bucket_name']", "aria-label") == field
      assert text(view, "#{picker} .bucket-picker__create button") == button

      if language == "de" do
        refute view |> element(picker) |> render() =~ ~r/\bTags?\b/
      end

      press_add(view, "pair", depot.id)
      refute has_element?(view, picker), language
    end
  end

  # User story (UAT fix round, chip overflow; #842, board
  # ux-design-2026-09-20/02-bucket-overflow-chip, pick E2 = variant A):
  # As a local portfolio maintainer with many import-created tags, on a phone
  # or with a screen reader,
  # I want at most four visible chips and a button that shows the others,
  # so that one tag-heavy account cannot blow up the row height and the
  # answer does not live in a hover-only title I cannot reach.
  #
  # Acceptance criteria:
  # - The overflow control is a real button that says what it does ("+2 more")
  #   and carries `aria-expanded="false"`; it carries no `title`.
  # - Pressing it expands the cell in place: every assigned bucket renders as
  #   a chip, the control reads "Show fewer" with `aria-expanded="true"`, and
  #   the picker does not open. Pressing it again leaves four chips.
  # - The control keeps its id across the press, so keyboard focus stays on it.
  # - The picker carries the full assigned set, so hidden chips stay
  #   removable.
  test "more than four chips collapse behind a button that shows the others in place", %{
    conn: conn
  } do
    %{depot: depot} = world()
    tags = Enum.map(["Tag F", "Tag E", "Tag D", "Tag C", "Tag B", "Tag A"], &bucket!/1)
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, Enum.map(tags, & &1.id))

    names = tags |> Enum.map(& &1.name) |> Enum.sort()
    toggle = "#bucket-overflow-depot-#{depot.id}"
    state = fn view -> {text(view, toggle), attribute(view, toggle, "aria-expanded")} end

    for {conn, more, fewer} <- [
          {conn, "+2 more", "Show fewer ▲"},
          {german(conn), "+2 anzeigen", "weniger ▲"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      assert state.(view) == {more, "false"}
      assert attribute(view, toggle, "title") == nil
      assert shown_chips(view, "depot", depot.id) == Enum.take(names, 4)

      view |> element(toggle) |> render_click()
      assert state.(view) == {fewer, "true"}
      assert shown_chips(view, "depot", depot.id) == names
      refute has_element?(view, "[data-role='bucket-picker']")

      view |> element(toggle) |> render_click()
      assert state.(view) == {more, "false"}
      assert shown_chips(view, "depot", depot.id) == Enum.take(names, 4)
    end

    {:ok, view, _html} = live(conn, "/portfolios")
    open_picker(view, "depot", depot.id)
    picker = "#bucket-picker-depot-#{depot.id}"

    assert texts(view, "#{picker} [data-role='bucket-picker-assigned'] .bucket-chip__name") ==
             names

    [hidden | _] = tags

    view
    |> element("#{picker} [data-role='bucket-remove'][phx-value-bucket='#{hidden.id}']")
    |> render_click()

    refute hidden.id in Buckets.depot_default_bucket_ids(depot.id)
  end

  # User story (ADR-0024 modification 2):
  # As a local portfolio maintainer,
  # I want a clear inline message when I try to put an account into a second
  # scope bucket,
  # so that the exclusive dimension stays understandable instead of failing
  # silently.
  test "a second scope bucket is refused with a message, on one account and on a pair", %{
    conn: conn
  } do
    %{cash: cash, depot: depot} = world()
    mine = bucket!("Mine", "scope")
    partner = bucket!("Partner", "scope")

    for {owner, id, on_depot, on_cash} <- [
          {"pair", depot.id, [mine.id], [mine.id]},
          {"depot", depot.id, [mine.id], []},
          {"cash", cash.id, [], [mine.id]}
        ] do
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, on_depot)
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), cash, on_cash)

      {:ok, view, _html} = live(conn, "/portfolios")
      open_picker(view, owner, id)
      pick(view, owner, id, partner)

      assert {owner, bucket_error(view, owner, id)} ==
               {owner,
                "Only one scope bucket per account — remove its current scope bucket first."}

      assert {owner, bucket_ids(depot, cash)} == {owner, {on_depot, on_cash}}
    end
  end

  # User story (fix round, two-tab staleness):
  # As a local portfolio maintainer with two tabs open,
  # I want picking a bucket that was deleted in the other tab to say so,
  # so that the stale picker fails with a refresh hint instead of a crash.
  test "adding a bucket deleted meanwhile shows the refresh hint", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    tag = bucket!("Retirement")

    {:ok, view, _html} = live(conn, "/portfolios")
    open_picker(view, "pair", depot.id)

    # The other tab deletes the bucket while our picker is open.
    {:ok, _} = Buckets.delete_bucket(Actor.owner_ui(), tag)
    pick(view, "pair", depot.id, tag)

    assert bucket_error(view, "pair", depot.id) ==
             "That bucket no longer exists. Refresh and try again."

    assert bucket_ids(depot, cash) == {[], []}
  end

  # User story (fix round, tag/scope dimension safety):
  # As a local portfolio maintainer,
  # I want the inline tag creation to refuse a scope bucket's name and a name
  # no bucket can have,
  # so that the exclusive scope dimension is never silently reused as a tag.
  test "a tag typed into the picker is refused with a message and creates nothing", %{conn: conn} do
    %{cash: cash, depot: depot} = world()
    scope = bucket!("Household", "scope")

    for {typed, message} <- [
          {scope.name, "That name belongs to a scope bucket — pick a different tag name."},
          {String.duplicate("x", 120), "should be at most"}
        ] do
      {:ok, view, _html} = live(conn, "/portfolios")
      open_picker(view, "pair", depot.id)

      view
      |> element("#bucket-create-form-pair-#{depot.id}")
      |> render_submit(%{"bucket_name" => typed})

      assert bucket_error(view, "pair", depot.id) =~ message
      assert bucket_ids(depot, cash) == {[], []}
      assert Enum.map(Buckets.list_buckets(), & &1.name) == [scope.name]
    end
  end

  # User story (fix round, robustness):
  # As a local portfolio maintainer,
  # I want malformed or stale chip payloads (a non-numeric id, an account that
  # vanished in another tab) to be ignored,
  # so that a hostile or out-of-date client can neither crash the page nor
  # write an assignment.
  test "malformed and stale chip payloads are ignored without a write", %{conn: conn} do
    %{depot: depot, cash: cash} = world()
    [stored, other] = Enum.map(["Retirement", "Household"], &bucket!/1)
    :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [stored.id])
    {:ok, view, _html} = live(conn, "/portfolios")

    for {event, payload} <- [
          {"open_bucket_picker", %{"owner" => "depot", "id" => "abc"}},
          {"add_bucket", %{"owner" => "depot", "id" => "#{depot.id}", "bucket" => "abc"}},
          {"remove_bucket", %{"owner" => "depot", "id" => "#{depot.id}", "bucket" => "x"}},
          {"add_bucket", %{"owner" => "depot", "id" => "999999", "bucket" => "#{other.id}"}},
          {"add_bucket", %{"owner" => "cash", "id" => "999999", "bucket" => "#{other.id}"}},
          {"add_bucket", %{"owner" => "pair", "id" => "999999", "bucket" => "#{other.id}"}},
          {"add_bucket", %{"owner" => "vault", "id" => "#{depot.id}", "bucket" => "#{other.id}"}},
          {"split_pair", %{"id" => "abc"}}
        ] do
      render_click(view, event, payload)

      assert {event, payload, bucket_ids(depot, cash)} == {event, payload, {[stored.id], []}}
      refute has_element?(view, "[data-role='bucket-picker']"), event
      refute has_element?(view, "[data-role='bucket-error']"), event
    end
  end

  # User story (ADR-0024 modification 1; #1011 c, Sprint 18 pick H4, board
  # ux-design-2026-10-02/04-tables-conformance ⑤ "after"; UX-DR19):
  # As a local portfolio maintainer,
  # I want a minimal, read-only list of every portfolio record behind a quiet
  # disclosure,
  # so that portfolios created over the API/MCP can never become invisible
  # writable resources.
  #
  # Acceptance criteria:
  # - A collapsed panel lists every portfolio record with name, base currency,
  #   creation date, where it came from, and its depot and account counts.
  # - Its summary is a `.disclosure-summary` with the app's chevron.
  # - The panel offers no create or edit controls.
  test "a closed panel lists every portfolio record, however it was created", %{conn: conn} do
    %{portfolio: mine} = base_world(name: "Mine")
    cash!(mine, "Tagesgeld")
    today = mine.inserted_at |> NaiveDateTime.to_date() |> Date.to_iso8601()

    for {actor, name, currency} <- [
          {Actor.api_token_rw("mcp"), "Ghost", "USD"},
          {Actor.import_session("pp-2026-07"), "PP Import", "EUR"},
          {Actor.system_job("portfolio_scope_seed"), "Machine Made", "EUR"}
        ] do
      {:ok, _} = Portfolios.create_portfolio(actor, %{name: name, base_currency_code: currency})
    end

    {:ok, view, _html} = live(conn, "/portfolios")

    assert attribute(view, "#portfolio-admin", "open") == nil
    assert has_element?(view, "#portfolio-admin > summary.disclosure-summary .disclosure-chevron")
    assert text(view, "#portfolio-admin > summary") == "Portfolio records (compatibility)"

    assert texts(view, "#portfolio-admin tbody tr") == [
             "Mine EUR #{today} UI 1 2",
             "Ghost USD #{today} API 0 0",
             "PP Import EUR #{today} Import 0 0",
             "Machine Made EUR #{today} Seeded 0 0"
           ]

    refute has_element?(
             view,
             "#portfolio-admin :is(form, button, input, select, textarea, a)"
           )
  end

  # User story:
  # As a German-locale maintainer,
  # I want the accounts surface fully translated,
  # so that the German UI carries the paired-table and chips wording.
  test "translates the accounts surface for the German locale", %{conn: conn} do
    %{depot: depot} = world()
    {:ok, view, _html} = live(german(conn), "/portfolios")

    assert text(view, "#add-account-button") == "Depot & Konto anlegen"
    assert text(view, "#portfolio-admin > summary") == "Portfoliodatensätze (Kompatibilität)"
    # The fresh pair's one group: its scope a line, its emptiness a word (#806).
    assert scope_line(view, "pair", depot.id) == "Gilt für Depot und Verrechnungskonto"
    assert text(view, "#pair-buckets-#{depot.id} [data-role='bucket-empty']") == "Kein Bucket"
    # The control that opens the row menu is named for its row (#870).
    assert attribute(view, "#account-kebab-#{depot.id}", "aria-label") == "Aktionen für Depot A"
  end

  # User story (#670, EXPERIENCE.md → Component Patterns → Cash accounts):
  # As a local portfolio maintainer keeping external account balances current,
  # I want each cash-account row on Accounts & depots to show its balance
  # with the as-of date and to open a small set-balance dialog with the
  # account already chosen,
  # so that setting a balance happens where the account lives instead of an
  # inline form under the Wealth chart that re-picks the account.
  #
  # Acceptance criteria:
  # - Each cash-account row shows the account's derived balance and the date
  #   of the newest booking that produced it (an em dash before any booking).
  # - A per-row action opens a native dialog with the account pre-chosen (no
  #   account select), an ISO date field and an amount field.
  # - Submitting records the balance snapshot and the row updates in place;
  #   no toast is raised.
  describe "cash balance per account row (#670)" do
    test "rows show balance with as-of date and a set-balance dialog", %{conn: conn} do
      %{cash: cash} = world()

      {:ok, _} =
        Portfolixir.Ledger.set_cash_balance(Actor.owner_ui(), cash, %{
          date: ~D[2026-08-01],
          amount: "1250.00"
        })

      {:ok, view, _html} = live(conn, "/portfolios")

      row_balance = view |> element("#cash-balance-#{cash.id}") |> render()
      assert row_balance =~ "1,250.00"
      assert row_balance =~ "EUR"
      assert row_balance =~ "2026-08-01"

      # Open the dialog: the account is pre-chosen, never re-picked.
      view
      |> element("#set-balance-#{cash.id}")
      |> render_click()

      dialog = view |> element("#balance-dialog") |> render()
      assert dialog =~ "Giro"
      refute dialog =~ "<select"
      assert dialog =~ ~s(placeholder="YYYY-MM-DD")
      assert dialog =~ ~s(pattern="[0-9]{4}-[0-9]{2}-[0-9]{2}")

      # Submit a new balance: the row updates in place, no toast.
      view
      |> form("#balance-dialog form", %{
        "balance" => %{"date" => Date.to_iso8601(Date.utc_today()), "amount" => "500"}
      })
      |> render_submit()

      refute has_element?(view, "#balance-dialog")
      refute has_element?(view, ".status-toast")
      row_balance = view |> element("#cash-balance-#{cash.id}") |> render()
      assert row_balance =~ "500.00"
    end

    # User story:
    # As the operator whose balance is refused,
    # I want the dialog to name the field as the dialog labels it, in the
    # page's language,
    # so that I know which of its two fields to correct.
    #
    # Acceptance criteria:
    # - A balance of 15 digits is refused as "Balance must have at most 14
    #   digits ...", the figure filled in, never as gross_amount.
    # - A refused date reads "Date ...", and the German page says both in
    #   German.
    test "a refused balance names the dialog's own fields", %{conn: conn} do
      %{cash: cash} = world()

      refusal = fn path, balance ->
        {:ok, view, _html} = live(conn, path)
        view |> element("#set-balance-#{cash.id}") |> render_click()
        view |> form("#balance-dialog form", %{"balance" => balance}) |> render_submit()

        text(view, "#balance-dialog [data-role='balance-error']")
      end

      too_long = %{"date" => "2026-06-01", "amount" => "123456789012345"}
      half_date = %{"date" => "2026-06", "amount" => "500"}

      assert refusal.("/portfolios", too_long) ==
               "Balance must have at most 14 digits before the decimal point"

      assert refusal.("/portfolios?locale=de", too_long) ==
               "Saldo darf höchstens 14 Stellen vor dem Komma haben"

      assert refusal.("/portfolios", half_date) =~ ~r/\ADate /
      assert refusal.("/portfolios?locale=de", half_date) =~ ~r/\ADatum /
    end
  end

  # Disciplined table (UAT fix round): no zebra, one divider per band, popover
  # picker, indented cash rows, stacked mobile cards.
  test "the accounts table CSS keeps rows calm and the picker out of flow" do
    app_css = File.read!("priv/static/app.css")

    # Zebra striping and inner borders are off for this table.
    assert app_css =~
             ~r/\.accounts-table tbody tr:nth-child\(even\) td\s*\{[^}]*background:\s*transparent/s

    # One divider between bands, nothing inside a band.
    assert app_css =~
             ~r/tbody\.account-pair \+ tbody\.account-pair tr:first-child td\s*\{[^}]*border-top/s

    # The cash row is indented with an L-connector drawn in CSS.
    assert app_css =~ ~r/\.cell-name--cash::before\s*\{[^}]*border-left/s

    # The picker is a popover, so opening it never changes the row height...
    assert app_css =~ ~r/\.accounts-table \.bucket-picker\s*\{[^}]*position:\s*absolute/s
    assert app_css =~ ~r/\.accounts-table \.bucket-picker\s*\{[^}]*min-width:\s*260px/s

    # ...except on small screens, where it reverts to static full width and
    # each band stacks into a card.
    assert app_css =~ ~r/\.accounts-table tbody\.account-pair\s*\{[^}]*display:\s*block/s

    # The dropped cash-quote-toggle wrapper left no dead CSS behind.
    refute app_css =~ ".cash-quote-toggle"
  end

  # Chip visuals: scope chips are filled, tag chips outlined, both truncate and
  # fall back to the neutral accent tokens when the bucket has no color.
  test "chip styling distinguishes scope from tag and truncates long names" do
    app_css = File.read!("priv/static/app.css")

    assert app_css =~ ~r/\.bucket-chip\s*\{[^}]*--chip-color/s
    assert app_css =~ ~r/\.bucket-chip--scope\s*\{/
    assert app_css =~ ~r/\.bucket-chip__name\s*\{[^}]*text-overflow:\s*ellipsis/s
  end

  # User story (the Sprint 16 closing act, UAT-4; board 01 ④):
  # As the operator on a phone,
  # I want an account's name and its micro-tag to wrap inside the name
  # column,
  # so that neither runs under the row's kebab.
  #
  # Acceptance criteria:
  # - In the card, where the kebab takes the name line's second grid column,
  #   the name cell wraps instead of inheriting the phone tables' nowrap.
  #   The card is `@container accounts (width < 840px)` since #1145
  #   (N15 = A); it was `max-width: 640px`.
  #   (Measured on the review seed at 390 px: the micro-tag ended at 342 px
  #   under a kebab starting at 340 px; now it ends at 190 px on its own
  #   line.)
  test "the name cell wraps beside the kebab on a phone" do
    app_css = File.read!("priv/static/app.css")

    [block] =
      Regex.run(
        ~r/@container accounts \(width < 840px\) \{\s*\.accounts-table tbody\.account-pair tr \{\s*display: grid;.*?\n\}/s,
        app_css
      )

    assert block =~
             ~r/\.accounts-table tbody\.account-pair td\.cell-name \{\s*white-space: normal;/
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want one polished dialog that creates a depot together with its cash
  # account (with optional initial bucket tags) without any portfolio decision,
  # so that account creation is one coherent flow while the compatibility
  # record is resolved internally.
  #
  # Acceptance criteria:
  # - The page renders no raw inline create forms and no portfolio selector.
  # - The dialog creates the cash account and the depot linked to it in one
  #   flow, bound to the internal default portfolio.
  # - Checked buckets and an inline new tag become the initial membership of
  #   both created records.
  test "creates a depot with its cash account and initial tags via the dialog", %{conn: conn} do
    tag = bucket!("Household")
    typed = unique("Kids")

    {:ok, view, html} = live(conn, "/portfolios")

    refute html =~ "portfolio-form"
    refute html =~ "Add to portfolio"
    refute html =~ "Create portfolio"
    refute html =~ "cash-account-form"
    refute html =~ "securities-account-form"

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='depot']")
    |> render_click()

    view
    |> form("#account-dialog-form", %{
      "account" => %{
        "depot_name" => "Depot Neu",
        "cash_account_id" => "",
        "cash_name" => "Verrechnungskonto",
        "currency_code" => "EUR",
        "bucket_ids" => [to_string(tag.id)],
        "new_tag" => typed
      }
    })
    |> render_submit()

    assert [cash] = Portfolios.list_cash_accounts()
    assert cash.name == "Verrechnungskonto"
    assert [depot] = Portfolios.list_securities_accounts()
    assert depot.name == "Depot Neu"
    assert depot.cash_account_id == cash.id

    # Internal compatibility binding, never asked for.
    default = Portfolios.get_portfolio(cash.portfolio_id)
    assert default.name == "Default"
    assert depot.portfolio_id == default.id
    assert Portfolios.count_portfolios() == 1

    # Initial buckets landed on both created records.
    assert [kids] = Enum.filter(Buckets.list_buckets(), &(&1.name == typed))
    assert Enum.sort(Buckets.depot_default_bucket_ids(depot.id)) == Enum.sort([tag.id, kids.id])
    assert Enum.sort(Buckets.cash_account_bucket_ids(cash.id)) == Enum.sort([tag.id, kids.id])
  end

  # A depot can also link an existing cash account instead of creating one.
  test "the dialog links a depot to an existing cash account", %{conn: conn} do
    %{portfolio: portfolio, cash: cash} = world()

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='depot']")
    |> render_click()

    view
    |> form("#account-dialog-form", %{
      "account" => %{
        "depot_name" => "Zweitdepot",
        "cash_account_id" => to_string(cash.id),
        "new_tag" => ""
      }
    })
    |> render_submit()

    depots = Portfolios.list_securities_accounts()
    assert Enum.any?(depots, &(&1.name == "Zweitdepot" and &1.cash_account_id == cash.id))
    assert Portfolios.count_portfolios() == 1
    assert [_only] = Portfolios.list_cash_accounts()
    assert portfolio.id == hd(depots).portfolio_id
  end

  # Two scope buckets checked in the dialog are rejected before anything is
  # created — the exclusive invariant fails loud and early.
  test "the dialog rejects two initial scope buckets without creating records", %{conn: conn} do
    scope_a = bucket!("Mine", "scope")
    scope_b = bucket!("Partner", "scope")

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='cash']")
    |> render_click()

    html =
      view
      |> form("#account-dialog-form", %{
        "account" => %{
          "cash_name" => "Cash",
          "currency_code" => "EUR",
          "bucket_ids" => [to_string(scope_a.id), to_string(scope_b.id)],
          "new_tag" => ""
        }
      })
      |> render_submit()

    assert html =~ "one scope bucket"
    assert Portfolios.list_cash_accounts() == []
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want the creation dialog to close via its X button and to step back to
  # the depot-or-cash choice,
  # so that I can abandon or correct the flow without reloading the page.
  test "the dialog closes via X and steps back to the choice", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()
    assert has_element?(view, "#account-form-dialog")

    # Into the depot form, then back to the choice step.
    view
    |> element("#account-form-dialog button[phx-value-mode='depot']")
    |> render_click()

    assert has_element?(view, "#account-dialog-form")

    view |> element("#account-dialog-form button.button-ghost") |> render_click()
    refute has_element?(view, "#account-dialog-form")
    assert has_element?(view, "#account-form-dialog button[phx-value-mode='cash']")

    # The X closes the dialog entirely.
    view |> element("#account-form-dialog header button.icon-button") |> render_click()
    refute has_element?(view, "#account-form-dialog")
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want the new-cash-account fields to disappear when I link an existing
  # account,
  # so that the form never asks for a name/currency it would ignore.
  test "linking an existing cash account hides the new-cash fields", %{conn: conn} do
    %{cash: cash} = world()

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='depot']")
    |> render_click()

    assert has_element?(view, "#account-dialog-form input[name='account[cash_name]']")

    view
    |> element("#account-dialog-form")
    |> render_change(%{"account" => %{"cash_account_id" => to_string(cash.id)}})

    refute has_element?(view, "#account-dialog-form input[name='account[cash_name]']")

    view
    |> element("#account-dialog-form")
    |> render_change(%{"account" => %{"cash_account_id" => ""}})

    assert has_element?(view, "#account-dialog-form input[name='account[cash_name]']")
  end

  # User story (ADR-0024, #491):
  # As a local portfolio maintainer,
  # I want a blank depot name rejected before anything is written,
  # so that a failed depot create never leaves a freshly created cash account
  # dangling without its depot.
  test "a blank depot name fails before creating the cash account", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='depot']")
    |> render_click()

    html =
      view
      |> form("#account-dialog-form", %{
        "account" => %{
          "depot_name" => "   ",
          "cash_account_id" => "",
          "cash_name" => "Verrechnungskonto",
          "currency_code" => "EUR",
          "new_tag" => ""
        }
      })
      |> render_submit()

    assert html =~ "field-error"
    assert html =~ "blank"
    assert Portfolios.list_cash_accounts() == []
    assert Portfolios.list_securities_accounts() == []
  end

  # User story (ADR-0050 §4, #884):
  # As a local portfolio maintainer creating a depot with a new cash account,
  # I want a depot name another depot already answers to refused before
  # anything is written,
  # so that the refusal never leaves the new cash account behind.
  #
  # Acceptance criteria:
  # - A depot name that is another depot's name, or one of its former names,
  #   answers a field error on the depot name.
  # - The new cash account is not created.
  test "a depot name another depot answers to fails before creating the cash account", %{
    conn: conn
  } do
    portfolio = Portfolios.default_portfolio(Actor.owner_ui())
    cash = cash!(portfolio, "Giro")
    depot = depot!(portfolio, cash, "Depot")

    {:ok, _} =
      Portfolios.update_securities_account(Actor.owner_ui(), depot, %{name: "Broker depot"})

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()
    view |> element("#account-form-dialog button[phx-value-mode='depot']") |> render_click()

    for taken <- ["Broker depot", "Depot"] do
      html =
        view
        |> form("#account-dialog-form", %{
          "account" => %{
            "depot_name" => taken,
            "cash_account_id" => "",
            "cash_name" => "New cash",
            "currency_code" => "EUR",
            "new_tag" => ""
          }
        })
        |> render_submit()

      assert html =~ "field-error"

      # Since #921 (pick H8.3) the refusal names the depot by its name, in
      # the rename dialog's words, never by its internal number.
      error = text(view, "#account-dialog-form .field-error")

      assert error =~ "“#{taken}”"
      assert error =~ "“Broker depot”"
      refute error =~ "##{depot.id}"
      assert Enum.map(Portfolios.list_cash_accounts(), & &1.name) == ["Giro"]
    end
  end

  # Superseded by #491 item 6: a malformed currency can no longer be entered
  # — the field is a constrained dropdown of known codes, so the UI-level
  # "EU" scenario is impossible by construction. The changeset's
  # validate_length(:currency_code, is: 3) stays as the API-side net.
  test "the dialog's currency field constrains input to known codes", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='cash']")
    |> render_click()

    assert has_element?(view, ~s(#account-form-dialog select[name="account[currency_code]"]))
    refute has_element?(view, ~s(#account-form-dialog input[name="account[currency_code]"]))
  end

  # User story (fix round, tag/scope dimension safety):
  # As a local portfolio maintainer,
  # I want the dialog's inline tag to refuse a scope bucket's name and
  # unusable names,
  # so that the creation flow fails loud before any record is written.
  test "the dialog rejects a scope-named or unusable new tag before creating", %{conn: conn} do
    scope = bucket!("Household", "scope")

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='cash']")
    |> render_click()

    html =
      view
      |> form("#account-dialog-form", %{
        "account" => %{"cash_name" => "Cash", "currency_code" => "EUR", "new_tag" => scope.name}
      })
      |> render_submit()

    assert html =~ "belongs to a scope bucket"
    assert Portfolios.list_cash_accounts() == []

    html =
      view
      |> form("#account-dialog-form", %{
        "account" => %{
          "cash_name" => "Cash",
          "currency_code" => "EUR",
          "new_tag" => String.duplicate("x", 120)
        }
      })
      |> render_submit()

    assert html =~ "The new tag could not be created."
    assert Portfolios.list_cash_accounts() == []
  end

  # A cash-only creation also honors the initial buckets (there is no depot to
  # tag, only the new cash account), and an installation with portfolios binds
  # the account to its earliest one: no further record appears.
  test "cash-only creation tags the new account and binds it to the earliest portfolio", %{
    conn: conn
  } do
    tag = bucket!("Household")
    first = portfolio!("Alpha")
    portfolio!("Beta")

    {:ok, view, _html} = live(conn, "/portfolios")

    view |> element("#add-account-button") |> render_click()

    view
    |> element("#account-form-dialog button[phx-value-mode='cash']")
    |> render_click()

    view
    |> form("#account-dialog-form", %{
      "account" => %{
        "cash_name" => "Tagesgeld",
        "currency_code" => "EUR",
        "bucket_ids" => [to_string(tag.id)],
        "new_tag" => ""
      }
    })
    |> render_submit()

    # Synchronize on the parent's success flash before asserting the writes:
    # the dialog notifies the parent asynchronously, which reloads the page.
    assert render(view) =~ "Cash account created"

    assert [cash] = Portfolios.list_cash_accounts()
    assert cash.name == "Tagesgeld"
    assert Buckets.cash_account_bucket_ids(cash.id) == [tag.id]
    assert cash.portfolio_id == first.id
    assert Portfolios.count_portfolios() == 2
  end

  # -- the bucket cell, used as the operator uses it ---------------------------

  defp group(owner, id), do: "##{owner}-buckets-#{id}"

  defp press_add(view, owner, id),
    do: view |> element("#{group(owner, id)} [data-role='bucket-add']") |> render_click()

  defp open_picker(view, owner, id) do
    press_add(view, owner, id)
    assert has_element?(view, "#bucket-picker-#{owner}-#{id}")
  end

  defp pick(view, owner, id, bucket) do
    view
    |> element(
      "#bucket-picker-#{owner}-#{id} [phx-click='add_bucket'][phx-value-bucket='#{bucket.id}']"
    )
    |> render_click()
  end

  # Types a tag nobody has into the open picker and answers its bucket.
  defp type_tag(view, owner, id, name) do
    name = unique(name)

    view
    |> element("#bucket-create-form-#{owner}-#{id}")
    |> render_submit(%{"bucket_name" => name})

    assert [bucket] = Enum.filter(Buckets.list_buckets(), &(&1.name == name))
    bucket
  end

  defp remove(view, owner, id, bucket),
    do:
      view |> element("#{chip(owner, id, bucket)} [data-role='bucket-remove']") |> render_click()

  defp chip(owner, id, bucket),
    do: "#{group(owner, id)} > .bucket-chip[title='#{bucket.name}']"

  defp shown_chips(view, owner, id),
    do: texts(view, "#{group(owner, id)} > .bucket-chip:not([hidden]) .bucket-chip__name")

  defp scope_line(view, owner, id),
    do: text(view, "#{group(owner, id)} [data-role='bucket-scope']")

  defp bucket_error(view, owner, id),
    do: text(view, "#{group(owner, id)} [data-role='bucket-error']")

  # The stored buckets of the depot and of its cash account.
  defp bucket_ids(depot, cash) do
    {Enum.sort(Buckets.depot_default_bucket_ids(depot.id)),
     Enum.sort(Buckets.cash_account_bucket_ids(cash.id))}
  end
end
