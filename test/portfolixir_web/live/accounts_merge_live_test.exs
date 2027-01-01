defmodule PortfolixirWeb.AccountsMergeLiveTest do
  # ADR-0050 §7, §8, §10 on Accounts & depots (L5a, #328; board
  # 02-merge-preview, pick G2-B: two steps, the target first, then the
  # preview of exactly that pair). The merge the page applies is the one the
  # API applies (Portfolixir.Lifecycle); what is pinned here is what the
  # operator sees and sends. What the preview says of each refusal and each
  # special case is portfolio_accounts/merge_preview_test.exs. The file is
  # long and stays one: it walks one dialog, for a cash account and for a
  # depot, step by step. Every name, amount and quantity is synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Phoenix.LiveViewTest

  import Portfolixir.MergeWorlds,
    only: [balance: 1, cash_example!: 2, import_row!: 1, import_trade!: 5]

  import Portfolixir.StoredRows, only: [store_cash!: 2, store_depot!: 3]

  import Portfolixir.WorldFixtures,
    only: [
      base_world: 1,
      bucket!: 1,
      buy!: 3,
      cash!: 2,
      cash!: 3,
      create_security!: 1,
      deposit!: 3,
      depot!: 3,
      security_transfer!: 6,
      split!: 3,
      view!: 2
    ]

  import PortfolixirWeb.ConnCase, only: [api_data: 1]
  import PortfolixirWeb.PageHelpers, only: [document: 1, open: 2, text: 2, texts: 2]

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.CashAccount
  alias Portfolixir.Portfolios.SecuritiesAccount
  alias PortfolixirWeb.MergeFlowsCase, as: MergeFlows

  @owner Actor.owner_ui()
  @dialog "#merge-dialog"
  @confirm "#{@dialog} [data-role='merge-confirm']"

  setup do
    base_world(name: "Main", cash_name: "Savings", depot_name: "Depot 1")
  end

  describe "a cash account" do
    setup %{portfolio: portfolio, cash: target},
      do: %{source: cash!(portfolio, "Savings (old)"), target: target}

    # User story:
    # As the operator merging an obsolete cash account,
    # I want the first step to list every account with the reason it cannot
    # take the history, when it cannot,
    # so that I choose the target knowing why the others are out.
    #
    # Acceptance criteria:
    # - "Merge into…" opens step 1 of 2 titled for the source, with the
    #   source's currency, role, buckets, bookings and balance on one line.
    # - Every other cash account is listed; one of another currency,
    #   liquidity role or bucket set is disabled and names each reason.
    # - The only legal target is chosen; "Continue to preview" goes on.
    # - With no legal target the step says so and offers only Close.
    test "step 1 lists every target, and the reason for each one that cannot be chosen", ctx do
      %{portfolio: portfolio, source: source, target: target} = ctx
      usd = cash!(portfolio, "Broker USD", "USD")
      credit = cash!(portfolio, "Credit line")
      filed = cash!(portfolio, "Checking")
      {:ok, _} = Portfolios.update_cash_account(@owner, credit, %{liquidity_role: "credit_line"})
      :ok = Buckets.set_cash_account_buckets(@owner, filed, [bucket!("Short term").id])
      deposit!(%{ctx | cash: source}, "100.00", ~D[2025-01-02])

      view = open(ctx.conn, "/portfolios")
      open_merge(view, source)

      assert text(view, "#{@dialog} h2") == "Merge Savings (old) Step 1 of 2 · Target"

      assert said(view, "merge-route") ==
               "Savings (old) EUR · Free cash · no buckets · 1 booking · 100.00 EUR"

      targets =
        for row <- view |> document() |> Floki.find("#{@dialog} [data-role='merge-target']"),
            into: %{} do
          [input] = Floki.find(row, "input")
          [id] = Floki.attribute(input, "value")
          state = for name <- ~w(checked disabled), Floki.attribute(input, name) != [], do: name
          {String.to_integer(id), {state, texts(row, ".merge-target__why")}}
        end

      assert targets == %{
               target.id => {["checked"], []},
               usd.id => {["disabled"], ["different currency"]},
               credit.id => {["disabled"], ["different liquidity role"]},
               filed.id => {["disabled"], ["different buckets"]}
             }

      assert has_element?(view, @dialog, "Not selectable (3)")

      assert has_element?(
               view,
               @dialog,
               "Selectable: same currency, same liquidity role, same buckets."
             )

      click(view, "merge-continue")
      assert has_element?(view, @dialog, "Step 2 of 2 · Preview")

      # No account meets the conditions for the USD account.
      click(view, "merge-dismiss")
      refute has_element?(view, @dialog)
      open_merge(view, usd)
      assert has_element?(view, @dialog, "No account meets the conditions.")
      refute has_element?(view, "#{@dialog} [data-role='merge-continue']")
      assert has_element?(view, "#{@dialog} [data-role='merge-close']", "Close")
    end

    test "Back returns to step 1 with the target kept", ctx do
      other = cash!(ctx.portfolio, "Checking")
      view = open(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, other)

      click(view, "merge-back")
      assert has_element?(view, @dialog, "Step 1 of 2 · Target")
      assert has_element?(view, "#merge-target-#{other.id}[checked]")
      refute has_element?(view, "#merge-target-#{ctx.target.id}[checked]")
    end

    # User story (with the closing act's UAT-2 and Sprint 40 P3, #1603;
    # R-048, the parity pin):
    # As the operator about to confirm an irreversible merge,
    # I want the preview of exactly that pair: both balances as a sum whose
    # result follows my choice about the duplicates, the counts, every
    # restated balance anchor, and the equal bookings with a choice nothing
    # preselects, each figure the one the agent reads for the same pair,
    # so that I confirm what the plan digest covers and decide the
    # duplicates myself.
    #
    # Acceptance criteria (the registry row
    # `portfolio_accounts/merge_preview.ex cash_preview/1` in
    # page_figures_have_a_twin_test.exs):
    # - Period: balances as of today, every booking counted from its date.
    # - The source's and the target's balance, the balance after and the line
    #   under it equal the API's source.balance, target.balance and the two
    #   outcomes' balance (GET /api/v1/cash_accounts/:id/merge_preview); the
    #   printed difference is the two outcomes' balances apart. The result
    #   reads "keep both" until "remove as duplicates" is chosen, the line
    #   under it always the other outcome (DESIGN G2-B).
    # - The counts, each restated anchor (date, account, stated, + other
    #   account, after) and the equal bookings are listed; each option states
    #   its balance after; neither is checked, and the confirm is disabled
    #   with its reason until one is chosen.
    # - The former-name note and the deletion warning are shown.
    test "the preview is the API's for that pair, and its sum follows the duplicate choice",
         ctx do
      %{source: source, target: target} = ctx
      rows = cash_example!(source, target)
      api = source |> api_path(target) |> api_data()

      [keep, collapsed] =
        for key <- ~w(false true),
            do: money(api["outcome_by_collapse_key_equal"][key]["balance"])

      assert {keep, collapsed} == {money("1710.00"), money("1702.50")}

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)

      sum = fn ->
        text = said(view, "merge-identity")

        [_all, source, target, result, other, answer, difference] =
          Regex.run(
            ~r/^Savings \(old\) (\S+) EUR \+ \+ Savings (\S+) EUR = = Savings after (\S+) EUR (\S+) EUR if the 2 equal bookings are (kept|removed) \((\S+)\)$/,
            text
          )

        [money(source), money(target), money(result), money(other), answer, money(difference)]
      end

      balances = for side <- ~w(source target), do: money(api[side]["balance"])
      kept = balances ++ [keep, collapsed, "removed", Decimal.sub(collapsed, keep)]
      removed = balances ++ [collapsed, keep, "kept", Decimal.sub(keep, collapsed)]

      assert sum.() == kept
      refute has_element?(view, "#{@dialog} input[name='merge[collapse]'][checked]")
      assert has_element?(view, "#{@confirm}[disabled]")
      assert said(view, "merge-why") == "Choice for 2 equal bookings missing"
      assert said(view, "collapse-true") =~ "1,702.50 EUR"
      assert said(view, "collapse-false") =~ "1,710.00 EUR"

      # The source's five bookings other than the transfer move (the anchor
      # among them, restated); the transfer between the two is dropped.
      counts = "#{@dialog} [data-role='merge-counts']"

      assert Enum.zip(texts(view, "#{counts} dt"), texts(view, "#{counts} dd")) == [
               {"5", "bookings move to Savings"},
               {"1",
                "transfer between the two accounts is dropped — they cancel out in the balance; no fees or taxes"},
               {"2", "set balances are adjusted — table"},
               {"2", "bookings are equal in both accounts — choice below"}
             ]

      anchor = "#{@dialog} [data-role='restated-anchor'][data-id='#{rows.s_anchor.id}'] td"

      assert texts(view, anchor) == [
               "2025-04-30",
               "Savings (old)",
               "900.00",
               "712.40",
               "1,612.40"
             ]

      assert said(view, "merge-pairs") =~
               "2025-03-31 Interest 12.40 EUR Savings (old) and Savings"

      assert has_element?(
               view,
               @dialog,
               "“Savings (old)” becomes a former name of Savings. An import that names this account books to Savings afterwards."
             )

      assert has_element?(
               view,
               @dialog,
               "Savings (old) is deleted afterwards. This cannot be undone; the journal records every changed booking."
             )

      for {choice, figures} <- [{"remove as duplicates", removed}, {"keep both", kept}] do
        answer(view, choice)
        assert {choice, sum.()} == {choice, figures}
        refute has_element?(view, "#{@confirm}[disabled]")
      end
    end

    # User story:
    # As the operator who chose what to do with the duplicates,
    # I want the confirm to apply exactly the plan I read, with my choice,
    # so that the merge I approved is the merge that happens.
    #
    # Acceptance criteria:
    # - Confirming merges under the preview's digest and the choice: the
    #   source is gone, the target carries the balance the option stated, the
    #   merge record names the choice and the operator.
    # - The merge runs in the background (the closing act, EH-2): the
    #   confirm's own answer comes at once, with the confirm disabled so a
    #   second press cannot start a second merge.
    # - The dialog closes and the result is reported inline above the table.
    test "confirming applies the digest and the choice, and reports inline", ctx do
      %{source: source, target: target} = ctx
      cash_example!(source, target)
      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)
      answer(view, "remove as duplicates")

      html = view |> element(@confirm) |> render_click()
      assert [_button] = html |> document() |> Floki.find("#{@confirm}[disabled]")
      render_async(view)

      refute Portfolios.get_cash_account(source.id)
      assert balance(target) == Decimal.new("1702.5")

      record = Lifecycle.merge_of(:cash_account, source.id)
      assert record.target_id == target.id
      assert record.manifest["choices"] == %{"collapse_key_equal" => true}
      assert record.actor_type == :owner_ui

      refute has_element?(view, @dialog)

      assert texts(view, "#accounts-result bdi") == ["Savings (old)", "Savings"]
      assert text(view, "#accounts-result") =~ ": 3 bookings moved, 3 removed."
    end

    # User story:
    # As the operator whose accounts changed while I read the preview,
    # I want the confirm to refuse and show me the new plan, and to apply
    # what I then answer to that plan,
    # so that nothing I did not read is ever written.
    #
    # Acceptance criteria:
    # - A booking added after the preview makes the confirm answer with the
    #   fresh preview and an attention note; nothing is merged.
    # - The note says what changed; the choice made before is cleared and
    #   the confirm waits for a new one.
    # - The note sits at the head of step 2, and the body the operator
    #   scrolled down to the choice is scrolled back to it (the closing act,
    #   DC-2): the dialog's hook takes the pushed event.
    # - "keep both", chosen on its card and confirmed, leaves the balance
    #   the fresh preview stated, and the record names the choice.
    test "a changed plan clears the choice, and the fresh one is merged as answered then", ctx do
      %{source: source, target: target} = ctx
      cash_example!(source, target)
      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)
      answer(view, "remove as duplicates")

      deposit!(%{ctx | cash: target}, "50.00", ~D[2025-08-01])
      click(view, "merge-confirm")
      render_async(view)

      assert Portfolios.get_cash_account(source.id)

      assert said(view, "merge-stale") ==
               "Attention The accounts changed while the preview was open. Nothing was merged; the preview now shows the new state. " <>
                 "Changed since opening: balance of Savings 807.50 → 857.50 EUR"

      assert said(view, "merge-identity") =~ "Savings after 1,760.00 EUR"
      refute has_element?(view, "#{@dialog} input[name='merge[collapse]'][checked]")
      assert has_element?(view, "#{@confirm}[disabled]")
      assert_push_event(view, "modal:scroll-top", %{id: "merge-dialog"})

      answer(view, "keep both")
      click(view, "merge-confirm")
      render_async(view)

      refute Portfolios.get_cash_account(source.id)
      assert Decimal.equal?(balance(target), "1760")
      record = Lifecycle.merge_of(:cash_account, source.id)
      assert record.manifest["choices"] == %{"collapse_key_equal" => false}
    end

    # User story (with the closing act's UAT-7, DC-5 and DC-6, and Sprint 19
    # PR γ U3, issue 1061; board 05):
    # As the operator reading the merge in German,
    # I want both steps in German, every name quoted the German way, the
    # buckets said one way and every day as DD.MM.YYYY,
    # so that the dialog reads as one language, not a mix.
    #
    # Acceptance criteria:
    # - The title, the steps, a target's reason, the missing choice and the
    #   confirm read German.
    # - An account without buckets says "keine Buckets" in the source line
    #   and the target rows alike, never "Buckets: Keine".
    # - Two names that become former names are each quoted „…“, as the
    #   single name is.
    # - A restated set balance and an equal booking name their day as
    #   DD.MM.YYYY, in the table and in its two-line phone form; the dialog
    #   prints no ISO date.
    test "the dialog speaks German in both steps", ctx do
      %{source: source, target: target} = ctx
      rows = cash_example!(source, target)
      {:ok, source} = Portfolios.update_cash_account(@owner, source, %{name: "Savings (older)"})
      usd = cash!(ctx.portfolio, "Broker USD", "USD")

      view = open(ctx.conn, "/portfolios?locale=de")
      open_merge(view, source)

      assert text(view, "#{@dialog} h2") ==
               "Savings (older) zusammenführen Schritt 1 von 2 · Ziel"

      assert has_element?(view, @dialog, "Ziel — bekommt alle Buchungen")

      assert has_element?(
               view,
               "[data-role='merge-target'][data-id='#{usd.id}']",
               "andere Währung"
             )

      assert said(view, "merge-route") =~ "keine Buckets"

      assert has_element?(
               view,
               "[data-role='merge-target'][data-id='#{target.id}']",
               "keine Buckets"
             )

      refute has_element?(view, @dialog, "Buckets: Keine")

      choose_target(view, target)
      assert has_element?(view, @dialog, "Schritt 2 von 2 · Vorschau")
      assert said(view, "merge-why") == "Wahl für 2 gleiche Buchungen fehlt"
      assert said(view, "merge-confirm") == "In Savings zusammenführen"

      preview = text(view, @dialog)
      assert preview =~ "„Savings (older)“, „Savings (old)“ werden frühere Namen von Savings."
      refute preview =~ "“Savings"
      refute preview =~ ~r/\b\d{4}-\d{2}-\d{2}\b/

      anchor = "#{@dialog} [data-role='restated-anchor'][data-id='#{rows.s_anchor.id}'] td"
      assert hd(texts(view, anchor)) == "30.04.2025"
      assert said(view, "merge-pairs") =~ "31.03.2025"

      lines = texts(view, "#{@dialog} .merge-lines.merge-narrow .merge-lines__head")
      assert "30.04.2025 · Savings (older)" in lines
      assert Enum.any?(lines, &(&1 =~ "31.03.2025"))
    end

    # User story (S35 closing act; ADR-0050 §16 invariant 9, R-016):
    # As the operator merging two cash accounts that both recorded a deposit
    # and a buy of a depot in a view,
    # I want the preview to list the external flows removing the duplicates
    # drops, a view's boundary included, as the depot and the security
    # merge show theirs,
    # so that I see which view's return moves before I choose.
    #
    # Acceptance criteria:
    # - The flow section lists the API's "true" flow_changes in order: the
    #   collapsed deposit "removed" in the source, -100.00 EUR at the booked
    #   value; the collapsed buy "removed at the view boundary" in the view,
    #   -440.00 EUR at the booked value.
    # - German reads "entfällt an der Ansichtsgrenze", the view quoted „…“
    #   and "-440,00 EUR zum gebuchten Wert".
    test "the preview lists the external flows a collapse removes, a view's boundary included",
         ctx do
      %{source: source, target: target, depot: depot} = ctx
      core_view = filed_view!([depot])
      fund = create_security!(name: "Synthetic View ETF")

      [s_deposit, _t_deposit] =
        for cash <- [source, target],
            do: deposit!(%{ctx | cash: cash}, "100.00", ~D[2025-01-02])

      [s_buy, _t_buy] =
        for cash <- [source, target],
            do: import_trade!("buy", {depot, cash}, fund, {"5", "88.00"}, ~D[2025-07-01])

      api = MergeFlows.api_flow_changes(api_path(source, target))
      kinds = Enum.map(api, &{&1["kind"], &1["collapsed_transaction_id"]})
      assert kinds == [{"removed", s_deposit.id}, {"boundary_removed", s_buy.id}]

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)
      MergeFlows.assert_parity(view, @dialog, api)

      assert MergeFlows.cells(view, @dialog) == [
               [
                 "2025-01-02",
                 "removed",
                 "Deposit Savings (old)",
                 "—",
                 "−100.00 EUR at the booked value"
               ],
               [
                 "2025-07-01",
                 "removed at the view boundary",
                 "Buy · Synthetic View ETF View “#{core_view.name}”",
                 "—",
                 "−440.00 EUR at the booked value"
               ]
             ]

      german = german_dialog_text(ctx, source, target)
      assert german =~ "entfällt an der Ansichtsgrenze"
      assert german =~ "Ansicht „#{core_view.name}“"
      assert german =~ "−440,00 EUR zum gebuchten Wert"
    end
  end

  describe "a depot" do
    setup %{portfolio: portfolio, depot: target} do
      other_cash = cash!(portfolio, "Broker cash 2")

      %{
        source: depot!(portfolio, other_cash, "Depot 2"),
        target: target,
        other_cash: other_cash,
        meridian: create_security!(name: "Meridian Global Equity ETF"),
        kestrel: create_security!(name: "Kestrel Industrial Group NV"),
        heron: create_security!(name: "Heron Solar AG")
      }
    end

    # User story (with Sprint 23 V2, #957; board 01 ①b, the empty state):
    # As the operator merging two depots at one broker,
    # I want the preview to show each affected position's quantity,
    # moving-average cost and realized result before and after, the rounding
    # a split leaves once the positions combine, and one line where no
    # external flow moves, and the confirm to merge them,
    # so that I see what the merge restates before I confirm it.
    #
    # Acceptance criteria:
    # - Step 2 lists every position the source holds: quantity as source +
    #   target → after, cost and realized result as source · target → after,
    #   "—" where the target holds none; under 720 px as two-line rows, not
    #   a table that scrolls sideways (the closing act, UAT-11 / DC-10).
    # - A split whose combined rounding differs from the two rounded apart
    #   is listed with its date, ratio and both figures.
    # - The result is named for the moving average it is, in the column and
    #   the two-line form, and the basis line says that the FIFO realized
    #   gains do not change unless equal bookings are removed (K11).
    # - With the API's flow_changes empty, one basis line says that no
    #   external flow moves, and there is no flow section.
    # - Without equal bookings there is no choice and the confirm is enabled;
    #   the former-name note says the target keeps its own cash account.
    # - Confirming merges, reports inline and leaves the target's row alone
    #   (review finding M-6).
    test "the preview shows the positions before and after, and the confirm merges", ctx do
      %{source: source, target: target, meridian: meridian, kestrel: kestrel, heron: heron} = ctx
      on_source = %{ctx | depot: source, cash: ctx.other_cash}

      for {side, security, quantity, price, date} <- [
            {ctx, meridian, "60", "80.00", ~D[2025-01-10]},
            {on_source, meridian, "40", "90.00", ~D[2025-02-10]},
            {on_source, kestrel, "25", "41.20", ~D[2025-02-15]},
            {ctx, heron, "1", "10.00", ~D[2025-01-10]},
            {on_source, heron, "1", "10.00", ~D[2025-01-12]}
          ],
          do: buy!(side, security, quantity: quantity, price: price, date: date)

      split!(heron, ~D[2025-03-01], {1, 3})

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)

      assert has_element?(view, ".data-table-wrapper.merge-wide table.merge-positions")
      position = &text(view, "[data-role='merge-position'][data-id='#{&1.id}']")
      line = "[data-role='merge-position-line'][data-id='#{meridian.id}']"

      assert position.(meridian) =~
               ~r/^Meridian Global Equity ETF 40 \+ 60 → 100 90\.00 · 80\.00 → 84\.00/

      assert position.(kestrel) =~
               ~r/^Kestrel Industrial Group NV 25 \+ 0 → 25 41\.20 · — → 41\.20/

      phone = text(view, "#{@dialog} .merge-lines.merge-narrow #{line}")
      assert phone =~ "40 + 60 → 100"
      assert phone =~ "90.00 · 80.00 → 84.00"
      refute has_element?(view, "#{@dialog} .merge-basis", "A dash under")

      assert "Realized (moving avg.)" in texts(view, "#{@dialog} .merge-positions th")
      assert phone =~ "Realized (moving avg.): "
      refute text(view, @dialog) =~ "Realized gain/loss"

      assert has_element?(
               view,
               "#{@dialog} .merge-basis",
               "Realized gains by FIFO (the section “Trades”, a security's Trades tab) do not " <>
                 "change unless equal bookings are removed as duplicates, which takes them " <>
                 "out of the queue"
             )

      rounding = said(view, "merge-rounding")

      for part <- ["Heron Solar AG", "2025-03-01", "0.666667", "0.666666"],
          do: assert(rounding =~ part)

      assert MergeFlows.api_flow_changes(api_path(source, target)) == []
      MergeFlows.assert_empty(view, @dialog)

      german = german_dialog_text(ctx, source, target)
      assert german =~ "01.03.2025"
      refute german =~ ~r/\b\d{4}-\d{2}-\d{2}\b/

      assert german =~
               "Externe Zu- und Abflüsse: Keiner entfällt oder wandert; die Rendite liest dieselben Flüsse."

      refute has_element?(view, "#{@dialog} input[name='merge[collapse]']")
      refute has_element?(view, "#{@confirm}[disabled]")
      assert has_element?(view, @confirm, "Merge into Depot 1")

      assert has_element?(
               view,
               @dialog,
               "Depot 1 keeps its cash account; the cash account of Depot 2 stays an account of its own."
             )

      click(view, "merge-confirm")
      render_async(view)
      refute Portfolios.get_securities_account(source.id)
      assert Lifecycle.merge_of(:securities_account, source.id)

      refute has_element?(view, @dialog)

      assert texts(view, "#accounts-result bdi") == ["Depot 2", "Depot 1"]
      assert text(view, "#accounts-result") =~ ": 3 bookings moved, 0 removed."

      refute has_element?(view, "#account-kebab-#{source.id}")
      assert has_element?(view, "#account-kebab-#{target.id}")
    end

    # User story (Sprint 40 P3, #1603; R-048, the parity pin):
    # As the owner who does not read code,
    # I want the third depot's change the "remove as duplicates" option names
    # held against the merge preview the agent reads for the same pair,
    # so that the shares the dialog says a collapse moves elsewhere cannot
    # drift from the API's outcome.
    #
    # Acceptance criteria (the registry row
    # `portfolio_accounts/merge_preview.ex depot_collapse_effects/1` in
    # page_figures_have_a_twin_test.exs):
    # - Period: holdings as of today, every booking counted from its date.
    # - Depot 3 bought 10.5 Heron and sent 4.25 to each of the two depots on
    #   one day, so the two transfers are an equal pair.
    # - The option's "Also changes" names Heron in Depot 3 with the change
    #   the API's "true" outcome states: other_depots[] quantity_after −
    #   quantity_before (GET /api/v1/securities_accounts/:id/merge_preview);
    #   the "false" outcome lists no other depot.
    test "a collapse's change in a third depot is the merge preview's other_depots", ctx do
      %{source: source, target: target, heron: heron} = ctx
      third = depot!(ctx.portfolio, ctx.cash, "Depot 3")
      buy!(%{ctx | depot: third}, heron, quantity: "10.5", date: ~D[2025-01-05])

      for depot <- [source, target],
          do: security_transfer!(ctx, third, depot, heron, "4.25", ~D[2025-02-01])

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)
      extra = text(view, "#{@dialog} [data-role='collapse-true'] .merge-option__extra")
      [_all, change] = Regex.run(~r/Heron Solar AG in Depot 3 ([+−][\d.,]+) shares/u, extra)

      outcomes = api_data(api_path(source, target))["outcome_by_collapse_key_equal"]
      assert outcomes["false"]["other_depots"] == []
      assert [depot] = outcomes["true"]["other_depots"]

      assert {depot["securities_account_id"], depot["security_id"]} == {third.id, heron.id}

      [before, afterwards] =
        for key <- ~w(quantity_before quantity_after), do: Decimal.new(depot[key])

      assert Decimal.equal?(money(change), Decimal.sub(afterwards, before))
      assert change == "+4.25"
    end

    # User story:
    # As the operator whose depots hold a position in different buckets,
    # I want the preview to refuse, naming the position and both bucket
    # sets, with the remedy and a way to check again,
    # so that a merge never moves history between views behind my back.
    #
    # Acceptance criteria:
    # - Step 2 shows a problem note naming the position and the buckets on
    #   each side, and "Check again"; there is no confirm.
    # - Once the buckets agree, "Check again" shows the preview.
    test "step 2 refuses a position whose buckets differ, naming it", ctx do
      %{source: source, target: target, meridian: meridian} = ctx
      speculative = bucket!("Speculative")

      for world <- [ctx, %{ctx | depot: source, cash: ctx.other_cash}],
          do: buy!(world, meridian, date: ~D[2025-01-10])

      :ok = Buckets.set_position_override(@owner, source, meridian, [speculative.id])

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)

      refusal = said(view, "merge-refused")

      for part <- [
            "Merging is not possible",
            "Meridian Global Equity ETF",
            "Depot 2: #{speculative.name}",
            "Depot 1: no buckets"
          ],
          do: assert(refusal =~ part)

      refute has_element?(view, @confirm)

      :ok = Buckets.clear_position_override(@owner, source, meridian)
      click(view, "merge-recheck")
      refute has_element?(view, "#{@dialog} [data-role='merge-refused']")
      assert has_element?(view, @confirm)
    end

    # User story (Sprint 23 V2, #957; board ux-design-2026-11-02-sprint23/01
    # ①b):
    # As the operator choosing whether equal bookings are duplicates,
    # I want the preview to list every external flow removing them drops or
    # moves — the date, what happens to it, the booking, where, the units and
    # the amount with what it is valued at — with the method behind the
    # section's ⓘ,
    # so that I see how my time-weighted return changes before I choose,
    # exactly as the agent reads it from the API.
    #
    # Acceptance criteria:
    # - After the equal bookings' choice, a section "External flows — with
    #   “remove as duplicates”" lists one row per flow_changes entry of the
    #   API's "true" outcome for the same pair, in its order: same count,
    #   kind, date, booking, quantity and amount.
    # - A collapsed inbound delivery of 10 at 80.00 reads "removed", -10 and
    #   -800.00 EUR "at the booked price" in the source depot; a buy of 5 at
    #   88.00 whose depots are in a view and whose cash account is not reads
    #   "removed at the view boundary", -440.00 EUR "at the booked value" in
    #   that view.
    # - Under 720 px the same rows are two-line rows; the ⓘ holds the five
    #   method sentences, the basis line stays visible; German reads the
    #   board's words.
    test "step 2 lists the external flows a collapse removes, as the API does", ctx do
      %{source: source, target: target, cash: cash, meridian: meridian} = ctx
      core_view = filed_view!([source, target])

      [s_in, _t_in] =
        for depot <- [source, target] do
          import_row!(%{
            portfolio_id: ctx.portfolio.id,
            securities_account_id: depot.id,
            security_id: meridian.id,
            type: "inbound_delivery",
            date: ~D[2025-03-03],
            quantity: "10",
            price: "80.00",
            currency_code: "EUR"
          })
        end

      [s_buy, _t_buy] =
        for depot <- [source, target],
            do: import_trade!("buy", {depot, cash}, meridian, {"5", "88.00"}, ~D[2025-07-01])

      api = MergeFlows.api_flow_changes(api_path(source, target))
      kinds = Enum.map(api, &{&1["kind"], &1["collapsed_transaction_id"]})
      assert kinds == [{"removed", s_in.id}, {"boundary_removed", s_buy.id}]

      view = open(ctx.conn, "/portfolios")
      to_preview(view, source, target)
      MergeFlows.assert_parity(view, @dialog, api)

      assert MergeFlows.cells(view, @dialog) == [
               [
                 "2025-03-03",
                 "removed",
                 "Inbound delivery · Meridian Global Equity ETF Depot 2",
                 "−10",
                 "−800.00 EUR at the booked price"
               ],
               [
                 "2025-07-01",
                 "removed at the view boundary",
                 "Buy · Meridian Global Equity ETF View “#{core_view.name}”",
                 "—",
                 "−440.00 EUR at the booked value"
               ]
             ]

      MergeFlows.assert_section(view, @dialog)
      german = german_dialog_text(ctx, source, target)

      for part <- [
            "Externe Zu- und Abflüsse bei „als Duplikate entfernen“",
            "entfällt an der Ansichtsgrenze",
            "−800,00 EUR zum gebuchten Preis",
            "−440,00 EUR zum gebuchten Wert",
            "Ansicht „#{core_view.name}“",
            "Je Eintrag ein Fluss der zeitgewichteten Rendite, der beim Entfernen der Duplikate entfällt oder wandert · Beträge in der Währung des Kontos"
          ],
          do: assert(german =~ part)
    end
  end

  # User story (the closing act, #328; board 04b's F1 anatomy):
  # As the operator merging one of two accounts that share a name from
  # before the name guard,
  # I want step 1 to tell same-named accounts apart the way the import
  # preview does,
  # so that I choose the target by what distinguishes it instead of
  # guessing between two identical lines.
  #
  # Acceptance criteria:
  # - A cash account whose name another cash account carries adds, after a
  #   middle dot, its linked depots ("· at Depot 2"), on the source's line
  #   and on its target line; a depot of a shared name adds its cash
  #   account ("· with Checking").
  # - An account with a unique name reads as before.
  test "step 1 tells same-named accounts apart as the import preview does", ctx do
    %{portfolio: portfolio, cash: savings} = ctx
    checking = cash!(portfolio, "Checking")
    # Stored before the name guard (ADR-0050 §4: existing twins stay).
    [cash_1, cash_2] = for _twin <- 1..2, do: store_cash!(portfolio, "Settlement")
    [plan_1, plan_2] = for cash <- [checking, savings], do: store_depot!(portfolio, cash, "Plan")

    for {cash, name} <- [{cash_1, "Depot 3"}, {cash_2, "Depot 4"}],
        do: depot!(portfolio, cash, name)

    for {source, line, targets} <- [
          {cash_1, "Settlement · at Depot 3",
           [{cash_2, "Settlement · at Depot 4"}, {savings, "Savings"}]},
          {ctx.depot, "Depot 1",
           [{plan_1, "Plan · with Checking"}, {plan_2, "Plan · with Savings"}]}
        ] do
      view = open(ctx.conn, "/portfolios")
      open_merge(view, source)
      assert text(view, "#{@dialog} [data-role='merge-route'] b") == line

      for {account, name} <- targets do
        row = "#{@dialog} [data-role='merge-target'][data-id='#{account.id}'] b"
        assert text(view, row) == name
      end
    end
  end

  # -- helpers ----------------------------------------------------------------

  # "1,702.50" or "−7.50" or "+4.25", the English house format, as a Decimal.
  defp money(text),
    do:
      text
      |> String.replace([",", "+"], "")
      |> String.replace("−", "-")
      |> Decimal.new()
      |> Decimal.normalize()

  # What stands in the dialog's one part of `role`.
  defp said(view, role), do: text(view, "#{@dialog} [data-role='#{role}']")

  defp click(view, role),
    do: view |> element("#{@dialog} [data-role='#{role}']") |> render_click()

  defp open_merge(view, account) do
    {kebab, menu} =
      case account do
        %CashAccount{id: id} -> {"#cash-kebab-#{id}", "#cash-row-menu-#{id}"}
        %SecuritiesAccount{id: id} -> {"#account-kebab-#{id}", "#account-row-menu-#{id}"}
      end

    view |> element(kebab) |> render_click()
    view |> element("#{menu} [data-role='menu-merge']") |> render_click()
  end

  defp choose_target(view, target) do
    view
    |> element("#{@dialog} form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})

    click(view, "merge-continue")
  end

  defp to_preview(view, source, target) do
    open_merge(view, source)
    choose_target(view, target)
  end

  defp answer(view, words), do: MergeFlows.answer(view, @dialog, words)

  # The merge dialog's visible text on a German page, at step 2 of the pair.
  defp german_dialog_text(ctx, source, target) do
    view = open(ctx.conn, "/portfolios?locale=de")
    to_preview(view, source, target)
    text(view, @dialog)
  end

  defp api_path(%CashAccount{id: id}, target),
    do: "/api/v1/cash_accounts/#{id}/merge_preview?target_id=#{target.id}"

  defp api_path(%SecuritiesAccount{id: id}, target),
    do: "/api/v1/securities_accounts/#{id}/merge_preview?target_id=#{target.id}"

  # A view over the depots alone, so a trade crosses its boundary.
  defp filed_view!(depots) do
    core = bucket!("Core")
    for depot <- depots, do: :ok = Buckets.set_depot_default_buckets(@owner, depot, [core.id])
    view!("Core view", [core])
  end
end
