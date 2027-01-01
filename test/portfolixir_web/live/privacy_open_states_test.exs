defmodule PortfolixirWeb.PrivacyOpenStatesTest do
  # The privacy mode in the states a page opens: a dialog, a drawer, a flow's
  # preview, which the route walk (privacy_mode_routes_test.exs) never opens.
  # Every name and amount is synthetic. async: false, since the calls that
  # draw a state are counted over the whole instance.
  use PortfolixirWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Portfolixir.MergeWorlds, only: [import_trade!: 5, stated_balance!: 3]

  import Portfolixir.PPExport,
    only: [apply!: 2, csv: 1, isin: 2, json: 1, num: 1, old_reading: 1, preview!: 1, purchase: 5]

  import Portfolixir.StoredRows, only: [overwrite!: 2]

  import Portfolixir.WorldFixtures,
    only: [
      add_depot: 2,
      assign!: 2,
      base_world: 1,
      buy!: 3,
      cash_transfer!: 5,
      category!: 2,
      create_security!: 1,
      deposit!: 3,
      policy_rule!: 3,
      put_quotes!: 2,
      sell!: 3,
      split!: 3,
      tree!: 1
    ]

  import PortfolixirWeb.ImportsPage, only: [upload: 3]
  import PortfolixirWeb.PageHelpers, only: [open: 2, settle: 1, text: 1, text: 2]
  import PortfolixirWeb.PreferenceCookieHelpers, only: [german: 1, put_preference_cookie: 3]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Dashboards
  alias Portfolixir.Knowledge
  alias Portfolixir.Ledger
  alias Portfolixir.LibSource
  alias PortfolixirWeb.BookingDrawer
  alias PortfolixirWeb.PrivacyMode
  alias PortfolixirWeb.StoredText
  alias PortfolixirWeb.TemplateTree
  alias PortfolixirWeb.Transactions.Figures

  # Reads every template of the web layer.
  @moduletag :sweep

  # An export whose fifth row states a Gesamtpreis that contradicts its Betrag.
  @demo "priv/demo/pp_csv_gesamtpreis_demo.csv"

  # What a reader meets beside a state's text: a tooltip, an accessible name,
  # a field's value and its example.
  @beside ~w(title aria-label aria-description alt value placeholder)

  defp masked(conn), do: conn |> german() |> put_preference_cookie("portfolixir_privacy", "on")

  # User story (docs/handbook/interface.md, "Privacy mode"):
  # As the operator who opens a dialog, a drawer or a preview with the privacy
  # mode on,
  # I want every figure in it hidden,
  # so that it does not print the balance or the holding that the page behind
  # it hides.
  #
  # Acceptance criteria:
  # - A row names the numbers its state shows in the mode, dates apart (a
  #   count, a ratio, a percentage, a form's own value), and the figures it
  #   shows only with the mode off. Any other number is a figure that leaks.
  #   A number that is both, a count here and a quantity there, is named with
  #   how often it is each.
  # - Each hidden figure is drawn as the bar, never as its stand-in text or as
  #   markup in an attribute; an example in a field is left out.
  # - Every dialog, drawer and preview of the web layer is drawn by a row, a
  #   preview's module with each of its parts.
  test "a dialog, a drawer or a preview hides every figure it shows", %{conn: conn} do
    rows = rows()
    sources = Path.wildcard("lib/portfolixir_web/**/*.ex")
    windows = Enum.flat_map(sources, &windows(LibSource.read!(&1)))
    calls = count_calls!(windows)

    leaks =
      Enum.flat_map(rows, fn {name, path, steps, shows, stays, hides} ->
        [plain, masked] =
          for conn <- [german(conn), masked(conn)], do: state(conn, path, steps, shows)

        read = figures(plain, masked)
        if read == {stays, hides}, do: [], else: [{name, read, expected: {stays, hides}}]
      end)

    assert leaks == []

    opened = for {_name, _path, _steps, shows, _stays, _hides} <- rows, do: shows

    undrawn =
      for {module, function, id} = window <- windows,
          calls.(module, function) == 0 or (id != nil and "##{id}" not in opened),
          do: window

    assert undrawn == [], "no row draws #{inspect(undrawn)}"
  end

  # `{name, page, the steps to the state, the element it is, the numbers that
  # stay, the figures that are hidden}`.
  defp rows do
    main = base_world(cash_name: "Girokonto", depot_name: "Depot Nord")
    %{portfolio: portfolio, cash: cash} = main
    second = add_depot(portfolio, cash_name: "Tagesgeld", depot_name: "Depot Ost")
    # A credit as an import before ADR-0053 booked it, and the file it is from.
    credit = csv(["2024-06-30;Zinsen;;;;5,75;;1,20;4,55;Girokonto;;;"])
    apply!(old_reading(preview!(credit)), portfolio)
    deposit!(main, "5000", ~D[2026-01-02])
    transfer = cash_transfer!(main, cash, second.cash, "300", ~D[2026-01-20])

    # One security kept twice, under its former ISIN and its new one.
    [fund, twin] =
      for n <- [1, 2],
          do: create_security!(name: "Nordwind AG", ticker: nil, isin: isin("DE", n))

    # The purchase stands under both; the twin's sale reaches into its second
    # lot, which the merged queue closes later.
    buy = buy!(main, fund, quantity: "12", price: "75.50", date: ~D[2026-01-14])
    buy!(main, twin, quantity: "12", price: "75.50", date: ~D[2026-01-14])
    buy!(main, twin, quantity: "7", price: "80", date: ~D[2026-01-15])
    sell!(main, twin, quantity: "16", price: "85", date: ~D[2026-02-03])
    put_quotes!(fund, [{~D[2026-02-27], "151.20"}, {~D[2026-03-03], "75.60"}])
    put_quotes!(twin, [{~D[2026-02-27], "150.80"}])

    # A deposit both accounts hold, after the balance stated on one of them.
    stated_balance!(second.cash, "820", ~D[2026-02-10])

    for account <- [main, %{main | cash: second.cash}],
        do: deposit!(account, "90", ~D[2026-02-20])

    # A purchase both depots hold, and a split that rounds each depot's third.
    pair = create_security!(name: "Westwind AG", ticker: nil)

    for depot <- [main.depot, second.depot],
        do: import_trade!("buy", {depot, second.cash}, pair, {"5", "88.00"}, ~D[2026-02-24])

    split!(pair, ~D[2026-03-02], {1, 3})

    tree = tree!("Regionen")
    assign!(fund, category!(tree, "Europa"))

    rule =
      policy_rule!(main, "Klumpen", %{
        subject_type: "basis",
        measure: "hhi",
        kind: "cap",
        threshold: "2500",
        severity: "warn"
      })

    # What refuses the merge of the twin: a rule that names it, and an ISIN whose
    # check digit fails.
    policy_rule!(main, "Obergrenze", %{
      subject_type: "security",
      security_id: twin.id,
      measure: "weight",
      kind: "cap",
      threshold: "40",
      severity: "warn"
    })

    overwrite!(twin, isin: "DE0000000000")

    owner = Actor.owner_ui()

    for %{id: id} <- [fund, twin] do
      event = %{security_id: id, kind: "earnings", date: ~D[2026-11-20], timing: "estimated"}

      {:ok, _} =
        Knowledge.Events.create_event(owner, Map.put(event, :source_quality, "awareness"))
    end

    {:ok, reserve} = Buckets.create_bucket(owner, %{name: "Reserve"})
    {:ok, view} = Buckets.create_view(owner, %{name: "Kern", include_all: true})
    {:ok, _own} = Dashboards.create_dashboard(owner, %{"name" => "Eigenes", "layout" => []})

    # The purchase above with a fee refunded, and a delivery with a tax
    # refunded: the import refuses both.
    refused =
      for {type, date, shares, amount, units} <- [
            {"PURCHASE", "2026-01-14", "12", "906.00", [{"FEE", "4.00"}, {"FEE", "-4.00"}]},
            {"INBOUND_DELIVERY", "2026-03-04", "4", "999.60", [{"TAX", "-0.40"}]}
          ] do
        units = for {type, amount} <- units, do: %{"type" => type, "amount" => num(amount)}
        security = %{"name" => fund.name, "isin" => fund.isin, "currency" => "EUR"}
        fields = %{"type" => type, "units" => units}
        purchase({"Depot Nord", "Girokonto"}, security, {shares, amount}, date, fields)
      end

    booking = &["#tx-kebab-#{&1.id}", "#tx-#{&2}-#{&1.id}"]
    menu = &["#row-kebab-#{&1.id}", "#row-menu-#{&1.id} [phx-value-action='#{&2}']"]
    security = &menu.(fund, &1)
    cash_menu = &["#cash-kebab-#{cash.id}", "#cash-row-menu-#{cash.id} [data-role='menu-#{&1}']"]

    depot_menu =
      &[
        "#account-kebab-#{main.depot.id}",
        "#account-row-menu-#{main.depot.id} [data-role='menu-#{&1}']"
      ]

    into = &{"#merge-dialog [data-role='merge-target-form']", %{merge: %{target_id: "#{&1.id}"}}}
    twin_found = {"#security-merge-dialog [data-role='merge-search']", %{merge: %{q: "Nordwind"}}}
    preview = "[data-role='merge-continue']"
    remove = {"[data-role='merge-choice-form']", %{merge: %{collapse: "true"}}}
    cash_preview = cash_menu.("merge") ++ [into.(second.cash), preview]
    depot_preview = depot_menu.("merge") ++ [into.(second.depot), preview]
    security_preview = security.("merge") ++ [twin_found, preview]

    # What another page does while a dialog is open; it answers what undoes it.
    late_deposit = fn ->
      late = deposit!(%{main | cash: second.cash}, "50", ~D[2026-03-04])
      fn -> {:ok, _} = Ledger.delete_transaction(owner, late) end
    end

    other_buckets = fn ->
      :ok = Buckets.set_position_override(owner, main.depot, pair, [reserve.id])
      fn -> :ok = Buckets.clear_position_override(owner, main.depot, pair) end
    end

    split = %{ratio_numerator: "2", ratio_denominator: "1", date: "2026-03-02"}
    view_menu = "button.row-actions__kebab[phx-value-kind='view'][phx-value-id='#{view.id}']"

    [
      {"deleting a booking", "/transactions", booking.(buy, "delete"), "#booking-delete-dialog",
       ~w(), ~w(906,00 12 75,50)},
      # A form keeps the values it changes (DESIGN.md, "Forms keep their
      # values").
      {"changing a booking", "/transactions", booking.(buy, "edit"), "#booking-drawer",
       ~w(12 75,5 0), ~w()},
      {"the lots a typed sale closes", "/transactions", [&sale(&1, fund)], "#booking-drawer",
       [{"5", 1}, "90", "0"], ["75,50", "72,50", {"5", 1}]},
      {"a booking whose notes alone change", "/transactions", booking.(transfer, "edit"),
       "#booking-drawer", ~w(), ~w(300,00)},
      {"the history's filter", "/transactions", ["#transaction-filter-sheet-toggle"],
       "#transaction-filter-sheet", ~w(7 30), ~w()},
      {"a new security", "/securities", ["#open-new-dialog"], "#security-form-dialog", ~w(),
       ~w()},
      {"changing a security", "/securities", security.("edit"), "#security-form-dialog", ~w(),
       ~w()},
      {"a security that cannot be deleted", "/securities", security.("delete"),
       "#delete-blocked-dialog", ~w(1 2), ~w()},
      {"a security's logo", "/securities", security.("manage_logo"), "#logo-override-dialog",
       ~w(256), ~w()},
      {"the list's filter", "/securities", ["#filter-sheet-toggle"], "#securities-filter-sheet",
       ~w(7 30), ~w()},
      {"a condition to add", "/securities", ["#more-filters-toggle"], "#filter-popover", ~w(7),
       ~w()},
      {"the list's columns", "/securities", ["#toggle-column-popover"], "#column-picker", ~w(1),
       ~w()},
      {"a security's merge", "/securities", security.("merge") ++ [twin_found],
       "#security-merge-dialog", ~w(1 2 3), ~w()},
      {"a security's merge, previewed", "/securities", security_preview, "#security-merge-dialog",
       ["2", "1", {"3", 1}, "2026", "4"],
       ["12", {"3", 3}] ++
         ~w(15 134,00 152,00 18,00 906,00 240,00 1.164,00 3.783,75 4.689,75 150,80 151,20)},
      {"a security's merge without the equal booking", "/securities",
       security_preview ++ [remove], "#security-merge-dialog",
       ["2", "1", {"3", 1}, "2026", "0", "4"],
       ["12", {"3", 3}] ++ ~w(15 134,00 906,00 240,00 3.783,75 4.689,75 150,80 151,20)},
      {"a security's merge, refused", "/securities",
       menu.(twin, "merge") ++ [twin_found, preview], "#security-merge-dialog", ~w(2 3 1), ~w()},
      {"a split", "/securities/#{fund.id}",
       ["#detail-record-split", {"#split-wizard-form", %{split: split}}], "#split-wizard-dialog",
       ~w(2 1 10), ~w(12 24 151,20 75,60)},
      {"releasing quotes", "/securities/#{fund.id}?tab=quotes",
       ["[data-role='release-manual-quotes']"], "#quote-release-dialog", ~w(2), ~w()},
      {"a new account", "/portfolios", ["#add-account-button"], "#account-form-dialog", ~w(),
       ~w()},
      {"an account's name", "/portfolios", cash_menu.("rename"), "#rename-dialog", ~w(), ~w()},
      # The balance field's example, which would read as the account's.
      {"an account's balance", "/portfolios", ["#set-balance-#{cash.id}"], "#balance-dialog",
       ~w(), ~w(4250,00)},
      {"an account that cannot be deleted", "/portfolios", cash_menu.("delete"),
       "#delete-blocked-dialog", ~w(8 1), ~w()},
      {"a cash account's merge", "/portfolios", cash_menu.("merge"), "#merge-dialog", ~w(1 2 8),
       ~w(3.783,75 30,00)},
      {"a cash account's merge, previewed", "/portfolios", cash_preview, "#merge-dialog",
       ~w(2 7 1), ~w(3.783,75 30,00 3.813,75 3.723,75 90,00 820,00 3.693,75 4.513,75)},
      {"a cash account's merge without the equal booking", "/portfolios",
       cash_preview ++ [remove], "#merge-dialog", ~w(2 6 1),
       ~w(3.783,75 30,00 3.723,75 3.813,75 90,00 820,00 3.693,75 4.513,75)},
      {"a cash account's merge that changed meanwhile", "/portfolios",
       cash_preview ++ [remove, &press_after(&1, "[data-role='merge-confirm']", late_deposit)],
       "#merge-dialog", ~w(2 7 1),
       ~w(30,00 80,00 3.783,75 3.863,75 3.773,75 90,00 820,00 3.693,75 4.513,75)},
      {"a depot's merge", "/portfolios", depot_menu.("merge"), "#merge-dialog", ~w(1 2 5), ~w()},
      {"a depot's merge, previewed", "/portfolios", depot_preview, "#merge-dialog",
       ["2", {"5", 1}, "1", "0", {"3", 1}],
       ["12", "75,50", "0,00", {"3", 4}] ++
         ~w(77,16 125,47 1,666667 3,333333 264,00 3,333334 0,000001) ++
         [{"5", 2}, "30,00", "470,00"]},
      {"a depot's merge, refused", "/portfolios",
       List.delete(depot_preview, preview) ++ [&press_after(&1, preview, other_buckets)],
       "#merge-dialog", ~w(2 1), ~w()},
      {"a rule", "/risk", ["[phx-click='edit_rule'][phx-value-id='#{rule.id}']"],
       "#policy-rule-dialog", ~w(2 1 2.500 2500), ~w()},
      {"deleting a tree", "/classifications/#{tree.id}",
       ["[phx-click='ask_delete_classification']"], "#delete-preview-dialog", ~w(1), ~w()},
      {"a view's buckets", "/buckets",
       [view_menu, "#view-row-menu-#{view.id} [phx-click='edit_view_buckets']"],
       "#view-bucket-modal", ~w(), ~w()},
      {"a new dashboard", "/dashboards/new", ["[data-template='overview']"],
       "#new-dashboard-dialog", ~w(), ~w()},
      {"an own period", "/", ["[data-role='period-menu-toggle']", "[data-role='period-add']"],
       "#period-dialog", ~w(), ~w()},
      {"adding a widget", "/widgets",
       ["[data-role='widget-card'][data-widget-kind='movers']", "[data-role='add-widget']"],
       "#widget-add", ~w(52), ~w()},
      {"a file to import", "/imports", [&upload(&1, "demo.csv", File.read!(@demo))],
       "#imports-workspace", ~w(4 1 5),
       ~w(1.502,50 25,00 5.000,00 4,50 845,00 850,00 2,50 5,00 842,50 3.527,00)},
      {"refused rows, one already booked", "/imports",
       [&upload(&1, "refused.json", json(refused))], "#parser-warnings-box", ~w(1 2),
       ~w(4,00 12 906,00 0,40)},
      {"a booking the file corrects", "/imports", [&upload(&1, "credit.csv", credit)],
       "#imports-workspace", ~w(1 0 2), ~w(5,75 4,55 1,20)},
      {"correcting it", "/imports",
       [&upload(&1, "credit.csv", credit), "#import-correction-open"],
       "#import-correction-dialog", ~w(1 2), ~w(1,20)}
    ]
  end

  defp sale(view, security) do
    view
    |> BookingDrawer.record()
    |> BookingDrawer.change(:type, "sell")
    |> BookingDrawer.change(:security_id, security.id)
    |> BookingDrawer.change(quantity: "5", price: "90")
  end

  # Presses a control after something else changed what the page has read, and
  # undoes that change once the page has answered.
  defp press_after(view, control, change) do
    undo = change.()
    view |> element(control) |> render_click()
    settle(view)
    undo.()
  end

  # What a state shows with the mode on and hides against the same state with
  # the mode off: the numbers that stay and the figures that are hidden, each
  # once in the order they stand, or the bars where they are not one a figure.
  # A number in both lists is `{number, times}` in each: a figure that leaks
  # in the digits of a count would change neither list otherwise.
  defp figures(plain, masked) do
    stays = numbers(masked)
    hides = numbers(plain) -- stays
    bars = length(Floki.find(Floki.parse_fragment!(masked), ".pf-mask"))
    examples = numbers(plain) -- numbers(plain, @beside -- ["placeholder"])

    if bars == length(hides -- examples),
      do: {once(stays, hides), once(hides, stays)},
      else: {:bars, bars, for: hides, in: text(masked)}
  end

  defp once(numbers, others) do
    for number <- Enum.uniq(numbers),
        do: if(number in others, do: {number, Enum.count(numbers, &(&1 == number))}, else: number)
  end

  defp state(conn, path, steps, shows) do
    view = open(conn, path)
    Enum.each(steps, &step(view, &1))
    view |> settle() |> element(shows) |> render()
  end

  # A control pressed, a form filled in, or what a helper does with the page.
  defp step(view, control) when is_binary(control), do: view |> element(control) |> render_click()
  defp step(view, {form, values}), do: view |> element(form) |> render_change(values)
  defp step(view, step), do: step.(view)

  # The numbers of a state's text and of what a reader meets beside it, but
  # for the dates and the digits of a name.
  defp numbers(html, beside \\ @beside) do
    nodes = Floki.parse_fragment!(html)

    values =
      for {tag, attributes, _children} <- Floki.find(nodes, "*"),
          {name, value} <- attributes,
          name in beside,
          name != "value" or (tag == "input" and not chosen?(attributes)),
          do: value

    [Floki.text(nodes, sep: " ") | values]
    |> Enum.join(" | ")
    |> String.replace(~r/\d{1,2}\.\d{1,2}\.\d{4}|\d{4}-\d{2}-\d{2}/, " ")
    |> then(&Regex.scan(~r/(?<![\p{L}\d])\d+(?:[.,]\d+)*/u, &1))
    |> List.flatten()
  end

  # A control whose value is a key of the page's own, never shown.
  defp chosen?(attributes),
    do: Enum.any?(~w(hidden radio checkbox), &({"type", &1} in attributes))

  # The dialogs, drawers and previews a source draws, each as `{module,
  # function, id}`, the id where the template spells it: a dialog or what a
  # role calls one, a function named a drawer or a preview, and each component
  # of a preview's module.
  defp windows(source) do
    nodes = source |> LibSource.parse!() |> LibSource.nodes()
    [module | _] = for {:defmodule, _, [{_, _, parts} | _]} <- nodes, do: Module.concat(parts)

    for {function, tags} <- TemplateTree.templates(source),
        id <- ids(tags, "#{function}" =~ ~r/drawer|preview/ or inspect(module) =~ "Preview"),
        uniq: true,
        do: {module, function, id}
  end

  defp ids(tags, preview?) do
    case for {_id, tag} <- tags, dialog?(tag), do: id(tag) do
      [] when preview? -> [nil]
      ids -> ids
    end
  end

  defp dialog?(%{tag: tag, attrs: attrs}), do: tag == "dialog" or "#{attrs["role"]}" =~ "dialog"

  defp id(%{attrs: %{"id" => "{" <> _expression}}), do: nil
  defp id(%{attrs: attrs}), do: attrs["id"]

  # Counts the calls of the windows' functions from here on, in any process;
  # answers what reads a function's count.
  defp count_calls!(windows) do
    session = :trace.session_create(__MODULE__, self(), [])
    on_exit(fn -> :trace.session_destroy(session) end)

    for {module, function, _id} <- windows do
      Code.ensure_loaded!(module)
      traced = :trace.function(session, {module, function, 1}, true, [:call_count])
      assert {module, function, traced} == {module, function, 1}
    end

    fn module, function ->
      {:call_count, count} = :trace.info(session, {module, function, 1}, :call_count)
      count
    end
  end

  # User story (fix round of the Sprint 26 closing act, privacy lens, S2):
  # As the operator who copies the import's warnings with the privacy mode on,
  # I want each figure of the file as its stand-in text,
  # so that what I paste names the row and the column but no amount.
  #
  # Acceptance criteria:
  # - The warning reads as with the mode off, each figure hidden on the page
  #   and "••••" in the clipboard, which holds no markup.
  test "a copied warning names its row and columns, not the file's figures", %{conn: conn} do
    [plain, view] = for conn <- [german(conn), masked(conn)], do: open(conn, "/imports")
    for view <- [plain, view], do: upload(view, "demo.csv", File.read!(@demo))
    box = "#parser-warnings-box pre"

    assert text(plain, box) =~ "Zeile 5: Gesamtpreis 845,00 passt nicht zu Betrag 850,00"
    assert text(view, box) =~ "Zeile 5: Gesamtpreis passt nicht zu Betrag"

    view |> element("#copy-parser-warnings") |> render_click()
    assert_push_event(view, "copy-to-clipboard", %{text: copied})
    assert copied =~ "Zeile 5: Gesamtpreis •••• passt nicht zu Betrag ••••"
    assert numbers(copied) == ["5"]
  end

  test "a number is read in every spelling, a date and a name's digits are none" do
    for {html, numbers} <- [
          {"<p>12 × 75,50 EUR</p>", ~w(12 75,50)},
          {"<table><tr><td>12</td><td>4094.00</td></tr></table>", ~w(12 4094.00)},
          {"<p>−1.234.567,89 EUR, 0,00000001 BTC</p>", ~w(1.234.567,89 0,00000001)},
          {~s(<input value="4094.00" placeholder="4250,00">), ~w(4094.00 4250,00)},
          {~s(<b title="12 Stück" aria-label="906,00 EUR"></b>), ~w(12 906,00)},
          {~s(<input type="radio" value="7"><option value="8">EUR</option>), []},
          {"<p>14.01.2026, 2026-01-14, DE000EXMPL17, SMA30</p>", []}
        ],
        do: assert({html, numbers(html)} == {html, numbers})
  end

  test "a source's dialogs, drawers and previews are found, nothing else" do
    page = ~S"""
    defmodule Sample.Page do
      def render(assigns), do: ~H|<main id="page"><dialog id="sum"></dialog><dialog id={@id}></dialog></main>|
      defp picker(assigns), do: ~H|<div id="picker" role="dialog"></div>|
      defp notes_drawer(assigns), do: ~H|<aside></aside>|
      defp render_preview(assigns), do: ~H|<table></table>|
      defp panel(assigns), do: ~H|<div id="panel" role="region"></div>|
      defp preview(assigns), do: assigns
    end
    """

    preview = ~S"""
    defmodule Sample.FlowPreview do
      def step(assigns), do: ~H|<div></div>|
      defp part(assigns), do: ~H|<div></div>|
    end
    """

    assert windows(page) == [
             {Sample.Page, :render, "sum"},
             {Sample.Page, :render, nil},
             {Sample.Page, :picker, "picker"},
             {Sample.Page, :notes_drawer, nil},
             {Sample.Page, :render_preview, nil}
           ]

    assert windows(preview) == [
             {Sample.FlowPreview, :step, nil},
             {Sample.FlowPreview, :part, nil}
           ]
  end

  test "a hidden figure is a bar of its own, not its stand-in text and not a number" do
    plain = "<p>3.527,00 EUR ohne die 2 Buchungen (-90,00)</p>"
    bar = IO.iodata_to_binary(PrivacyMode.bar())
    drawn = &"<p>#{&1} EUR ohne die 2 Buchungen (#{&2})</p>"
    stand_in = PrivacyMode.text()

    assert figures(plain, drawn.(bar, bar)) == {~w(2), ~w(3.527,00 90,00)}

    for {first, second, bars} <- [{stand_in, stand_in, 0}, {bar, stand_in, 1}, {bar, "", 1}],
        do: assert({:bars, ^bars, _of} = figures(plain, drawn.(first, second)))

    assert {~w(2 90,00), ~w(3.527,00)} == figures(plain, drawn.(bar, "-90,00"))
  end

  test "a hidden figure with the digits of a count is told from it" do
    bar = IO.iodata_to_binary(PrivacyMode.bar())
    held = &"<p>2 Buchungen: #{&1} Stück, #{&2} Stück</p>"

    assert figures(held.("2", "2"), held.(bar, bar)) == {[{"2", 1}], [{"2", 2}]}
    assert figures(held.("2", "2"), held.(bar, "2")) == {[{"2", 2}], [{"2", 1}]}
    beside = &(held.(&1, &1) <> "<p>2 Stück</p>")
    assert figures(beside.("2"), beside.(bar)) == {[{"2", 2}], [{"2", 2}]}
  end

  # User story (fix round of the Sprint 26 closing act, privacy lens, S3):
  # As the operator reading a sentence a page builds around a stored name
  # (an import correction's "On [account], the set balance absorbs …", a
  # merge preview's effects) with the privacy mode on,
  # I want each figure in it drawn as the bar,
  # so that the stand-in text „••••“ never reaches the screen as text.
  #
  # Acceptance criteria:
  # - `StoredText.isolate/2` draws a hidden figure in the translated
  #   sentence as the bar; a stored value keeps its text, isolated.
  test "a sentence around a stored name draws a hidden figure as the bar" do
    # The mode of this test's own process, which ends with it.
    PrivacyMode.put(true)

    sentence =
      "On #{StoredText.slot(:account)}, the set balance absorbs " <>
        "#{PortfolixirWeb.Format.money(Decimal.new("12.50"))} EUR."

    html =
      sentence
      |> StoredText.isolate(account: "Synthetic #{PrivacyMode.text()}")
      |> Phoenix.HTML.safe_to_string()

    assert html =~ "absorbs <span class=pf-mask"
    assert html =~ "<bdi>Synthetic #{PrivacyMode.text()}</bdi>"
    refute html =~ "absorbs #{PrivacyMode.text()}"
  end

  # User story (fix round of the Sprint 26 closing act, privacy lens,
  # minor):
  # As the operator with the privacy mode on in English,
  # I want a hidden quantity's unit word not to depend on the quantity,
  # so that "unit" against "units" does not tell that it is exactly one.
  #
  # Acceptance criteria:
  # - In the mode, one unit and twelve units both read "[bar] units"; with
  #   the mode off, "1 unit" and "12 units".
  test "a hidden quantity's unit word does not tell whether it is one" do
    Gettext.with_locale(PortfolixirWeb.Gettext, "en", fn ->
      size = fn quantity ->
        Figures.phone_size(%{quantity: Decimal.new(quantity)})
      end

      # The mode of this test's own process, which ends with it.
      PrivacyMode.put(false)
      assert size.("1") == "1 unit"
      assert size.("12") == "12 units"

      PrivacyMode.put(true)
      assert size.("1") == "#{PrivacyMode.text()} units"
      assert size.("12") == "#{PrivacyMode.text()} units"
    end)
  end
end
