defmodule PortfolixirWeb.AccountsMergeLiveTest do
  # ADR-0050 §7, §8, §10 on Accounts & depots (L5a, #328; board
  # 02-merge-preview, pick G2-B: two steps, the target first, then the
  # preview of exactly that pair). The merge the page applies is the one the
  # API applies (Portfolixir.Lifecycle); what is pinned here is what the
  # operator sees and sends. Every name, amount and quantity is synthetic.
  use PortfolixirWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Portfolixir.Actor
  alias Portfolixir.Buckets
  alias Portfolixir.Catalog
  alias Portfolixir.Journal
  alias Portfolixir.Ledger
  alias Portfolixir.Ledger.Splits
  alias Portfolixir.Ledger.Transaction
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Repo
  alias PortfolixirWeb.MergeFlowsCase, as: MergeFlows
  alias PortfolixirWeb.PortfolioAccounts.MergePreview

  setup do
    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Main", base_currency_code: "EUR"})

    %{portfolio: portfolio}
  end

  describe "a cash account" do
    setup ctx do
      source = cash!(ctx.portfolio, "Tagesgeld (alt)")
      target = cash!(ctx.portfolio, "Tagesgeld")
      Map.merge(ctx, %{source: source, target: target})
    end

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
      {:ok, short} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Kurzfrist"})
      usd = cash!(ctx.portfolio, "Broker USD", "USD")
      credit = cash!(ctx.portfolio, "Kreditrahmen")

      {:ok, _} =
        Portfolios.update_cash_account(Actor.owner_ui(), credit, %{liquidity_role: "credit_line"})

      giro = cash!(ctx.portfolio, "Girokonto")
      :ok = Buckets.set_cash_account_buckets(Actor.owner_ui(), giro, [short.id])
      book!(ctx, ctx.source, "deposit", "100.00", ~D[2025-01-02])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      open_merge(view, ctx.source)

      assert has_element?(view, "#merge-dialog h2", "Merge Tagesgeld (alt)")
      assert has_element?(view, "#merge-dialog", "Step 1 of 2 · Target")

      assert view |> element("#merge-dialog [data-role='merge-route']") |> render() =~
               "EUR · Free cash · no buckets · 1 booking · 100.00 EUR"

      assert has_element?(view, "#merge-target-#{ctx.target.id}:not([disabled])[checked]")

      for {account, reason} <- [
            {usd, "different currency"},
            {credit, "different liquidity role"},
            {giro, "different buckets"}
          ] do
        assert has_element?(view, "#merge-target-#{account.id}[disabled]")

        assert view |> element("[data-role='merge-target'][data-id='#{account.id}']") |> render() =~
                 reason
      end

      assert has_element?(view, "#merge-dialog", "Not selectable (3)")

      assert has_element?(
               view,
               "#merge-dialog",
               "Selectable: same currency, same liquidity role, same buckets."
             )

      view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()
      assert has_element?(view, "#merge-dialog", "Step 2 of 2 · Preview")

      # No account meets the conditions for the USD account.
      view |> element("#merge-dialog [data-role='merge-dismiss']") |> render_click()
      refute has_element?(view, "#merge-dialog")
      open_merge(view, usd)
      assert has_element?(view, "#merge-dialog", "No account meets the conditions.")
      refute has_element?(view, "#merge-dialog [data-role='merge-continue']")
      assert has_element?(view, "#merge-dialog [data-role='merge-close']")
    end

    # User story:
    # As the operator about to merge,
    # I want the preview of exactly that pair: both balances as a sum, the
    # counts, every restated balance anchor, and the equal bookings with a
    # choice nothing preselects,
    # so that I confirm what the plan digest covers and decide the
    # duplicates myself.
    #
    # Acceptance criteria:
    # - Step 2 states source + target = balance after, and the balance if the
    #   equal bookings are removed.
    # - It counts the bookings that move, the transfers dropped, the anchors
    #   restated and the equal bookings.
    # - Each restated anchor reads date, account, stated, + other account,
    #   after.
    # - The equal bookings are listed; the two options each state the
    #   balance after; neither is checked, and the confirm is disabled with
    #   its reason until one is chosen.
    # - The former-name note and the deletion warning are shown.
    test "step 2 is the preview of exactly that pair, with the duplicate choice unset", ctx do
      rows = example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      route = view |> element("#merge-dialog [data-role='merge-route']") |> render()
      assert route =~ "Tagesgeld (alt)"
      assert route =~ "→"

      identity = view |> element("#merge-dialog [data-role='merge-identity']") |> render()
      assert identity =~ "902.50"
      assert identity =~ "807.50"
      assert identity =~ "1,710.00"
      assert identity =~ "1,702.50 EUR if the 2 equal bookings are removed"

      counts = view |> element("#merge-dialog [data-role='merge-counts']") |> render()
      # The source's five bookings other than the transfer move (the anchor
      # among them, restated); the transfer between the two is dropped.
      assert counts =~ ~r/<dt>5<\/dt>\s*<dd>\s*bookings move to Tagesgeld/
      assert counts =~ ~r/<dt>1<\/dt>\s*<dd>\s*transfer between the two accounts is dropped/
      assert counts =~ ~r/<dt>2<\/dt>\s*<dd>\s*set balances are adjusted/
      assert counts =~ ~r/<dt>2<\/dt>\s*<dd>\s*bookings are equal in both accounts/

      anchor =
        view
        |> element("[data-role='restated-anchor'][data-id='#{rows.s_anchor.id}']")
        |> render()

      assert anchor =~ "2025-04-30"
      assert anchor =~ "Tagesgeld (alt)"
      assert anchor =~ "900.00"
      assert anchor =~ "712.40"
      assert anchor =~ "1,612.40"

      pairs = view |> element("#merge-dialog [data-role='merge-pairs']") |> render()
      assert pairs =~ "2025-03-31"
      assert pairs =~ "12.40"

      refute has_element?(view, "#merge-dialog input[name='merge[collapse]'][checked]")
      assert has_element?(view, "#merge-dialog [data-role='merge-confirm'][disabled]")

      assert has_element?(
               view,
               "#merge-dialog [data-role='merge-why']",
               "Choice for 2 equal bookings missing"
             )

      assert has_element?(view, "#merge-dialog [data-role='collapse-true']", "1,702.50 EUR")
      assert has_element?(view, "#merge-dialog [data-role='collapse-false']", "1,710.00 EUR")

      assert has_element?(
               view,
               "#merge-dialog",
               "“Tagesgeld (alt)” becomes a former name of Tagesgeld. An import that names this account books to Tagesgeld afterwards."
             )

      assert has_element?(
               view,
               "#merge-dialog",
               "Tagesgeld (alt) is deleted afterwards. This cannot be undone; the journal records every changed booking."
             )
    end

    # User story (closing act, UAT-2):
    # As the operator about to confirm an irreversible merge,
    # I want the headline "after" figure to follow the choice I made about
    # the duplicates,
    # so that the figure above the confirm is the one the merge applies.
    #
    # Acceptance criteria (DESIGN G2-B: the figures that depend on the choice
    # follow it, and read "keep both" until one is made):
    # - Before a choice the result reads the keep-both balance, and the line
    #   under it the balance with the duplicates removed.
    # - After "remove as duplicates" the result reads that balance, and the
    #   line under it the keep-both balance with its difference.
    # - Under 720 px the sum keeps its + and = as the labels' prefixes
    #   (board 02 at 390 px).
    test "the result of the sum follows the duplicate choice", ctx do
      example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      result = fn ->
        view |> element("#merge-dialog .merge-identity__result b") |> render()
      end

      alt = fn -> view |> element("#merge-dialog .merge-identity__alt") |> render() end

      assert result.() =~ "1,710.00"
      assert alt.() =~ "1,702.50 EUR if the 2 equal bookings are removed (-7.50)"

      signs =
        view
        |> element("#merge-dialog [data-role='merge-identity']")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.find(".merge-identity__sign")
        |> Enum.map(&String.trim(Floki.text(&1)))

      assert signs == ["+", "="]

      view
      |> element("#merge-dialog form[data-role='merge-choice-form']")
      |> render_change(%{merge: %{collapse: "true"}})

      assert result.() =~ "1,702.50"
      assert alt.() =~ "1,710.00 EUR if the 2 equal bookings are kept (+7.50)"

      view
      |> element("#merge-dialog form[data-role='merge-choice-form']")
      |> render_change(%{merge: %{collapse: "false"}})

      assert result.() =~ "1,710.00"
      assert alt.() =~ "1,702.50 EUR if the 2 equal bookings are removed (-7.50)"
    end

    # User story (Sprint 40 P3, #1603; R-048, the parity pin):
    # As the owner who does not read code,
    # I want the cash merge preview's balances and the difference it prints
    # held against the merge preview the agent reads for the same pair,
    # so that the dialog's sum and the API's outcomes cannot drift apart.
    #
    # Acceptance criteria (the registry row
    # `portfolio_accounts/merge_preview.ex cash_preview/1` in
    # page_figures_have_a_twin_test.exs):
    # - Period: balances as of today, every booking counted from its date.
    # - The source's and the target's balance, the balance after (keep both)
    #   and the alternative line's balance equal the API's source.balance,
    #   target.balance and the "false" and "true" outcomes' balance
    #   (GET /api/v1/cash_accounts/:id/merge_preview); the printed difference
    #   equals the two outcomes' balances apart, either way round.
    test "the balances and their difference are the merge preview's outcomes", ctx do
      example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      api =
        build_conn()
        |> put_req_header("accept", "application/json")
        |> put_req_header("authorization", "Bearer test-api-token")
        |> get("/api/v1/cash_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}")
        |> json_response(200)
        |> Map.fetch!("data")

      keep = Decimal.new(api["outcome_by_collapse_key_equal"]["false"]["balance"])
      collapsed = Decimal.new(api["outcome_by_collapse_key_equal"]["true"]["balance"])

      identity = fn ->
        view |> element("#merge-dialog [data-role='merge-identity']") |> render()
      end

      [[source_balance], [target_balance], [after_balance]] =
        Regex.scan(~r/<b class="num">([^<]*)<small>/, identity.(), capture: :all_but_first)

      [_all, other, difference] =
        Regex.run(~r/([\d.,]+) EUR if the 2 equal bookings are removed \(([^)]*)\)/, identity.())

      assert Decimal.equal?(money(source_balance), Decimal.new(api["source"]["balance"]))
      assert Decimal.equal?(money(target_balance), Decimal.new(api["target"]["balance"]))
      assert Decimal.equal?(money(after_balance), keep)
      assert Decimal.equal?(money(other), collapsed)
      assert Decimal.equal?(money(difference), Decimal.sub(collapsed, keep))

      view
      |> element("#merge-dialog form[data-role='merge-choice-form']")
      |> render_change(%{merge: %{collapse: "true"}})

      [_all, other, difference] =
        Regex.run(~r/([\d.,]+) EUR if the 2 equal bookings are kept \(([^)]*)\)/, identity.())

      assert Decimal.equal?(money(other), keep)
      assert Decimal.equal?(money(difference), Decimal.sub(keep, collapsed))

      # The world's own figures.
      assert Decimal.equal?(keep, Decimal.new("1710.00"))
      assert Decimal.equal?(collapsed, Decimal.new("1702.50"))
    end

    # User story:
    # As the operator who chose what to do with the duplicates,
    # I want the confirm to apply exactly the plan I read, with my choice,
    # so that the merge I approved is the merge that happens.
    #
    # Acceptance criteria:
    # - Choosing an option enables "Merge into <target>".
    # - Confirming merges under the preview's digest and the choice: the
    #   source is gone, the target carries the balance the option stated, the
    #   merge record names the choice and the operator.
    # - The dialog closes and the result is reported inline above the table.
    test "confirming applies the digest and the choice, and reports inline", ctx do
      example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      view
      |> element("#merge-dialog form[data-role='merge-choice-form']")
      |> render_change(%{merge: %{collapse: "true"}})

      refute has_element?(view, "#merge-dialog [data-role='merge-confirm'][disabled]")
      html = view |> element("#merge-dialog [data-role='merge-confirm']") |> render_click()

      # The merge runs in the background (the closing act, EH-2): the
      # confirm's own answer comes at once, with the confirm disabled so a
      # second press cannot start a second merge.
      assert html
             |> Floki.parse_document!()
             |> Floki.find("#merge-dialog [data-role='merge-confirm'][disabled]")
             |> length() == 1

      render_async(view)

      refute Portfolios.get_cash_account(ctx.source.id)
      assert Decimal.equal?(Ledger.cash_balances()[ctx.target.id], Decimal.new("1702.50"))

      record = Lifecycle.merge_of(:cash_account, ctx.source.id)
      assert record.target_id == ctx.target.id
      assert record.manifest["choices"] == %{"collapse_key_equal" => true}
      assert record.actor_type == :owner_ui

      refute has_element?(view, "#merge-dialog")

      # The names sit in <bdi> since #968 (pick H8.8); the words read as before.
      assert view
             |> element("#accounts-result")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.text() =~
               "Merged Tagesgeld (alt) into Tagesgeld: 3 bookings moved, 3 removed."
    end

    # User story:
    # As the operator whose accounts changed while I read the preview,
    # I want the confirm to refuse and show me the new plan,
    # so that nothing I did not read is ever written.
    #
    # Acceptance criteria:
    # - A booking added after the preview makes the confirm answer with the
    #   fresh preview and an attention note; nothing is merged.
    # - The note says what changed; the choice made before is cleared and
    #   the confirm waits for a new one.
    test "a changed plan re-renders the fresh preview with a notice and clears the choice", ctx do
      example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      view
      |> element("#merge-dialog form[data-role='merge-choice-form']")
      |> render_change(%{merge: %{collapse: "false"}})

      book!(ctx, ctx.target, "deposit", "50.00", ~D[2025-08-01])
      view |> element("#merge-dialog [data-role='merge-confirm']") |> render_click()
      # The merge runs in the background (the closing act, EH-2).
      render_async(view)

      assert Portfolios.get_cash_account(ctx.source.id)

      assert has_element?(
               view,
               "#merge-dialog [data-role='merge-stale']",
               "The accounts changed while the preview was open. Nothing was merged; the preview now shows the new state."
             )

      assert has_element?(
               view,
               "#merge-dialog",
               "Changed since opening: balance of Tagesgeld 807.50 → 857.50 EUR"
             )

      assert view |> element("#merge-dialog [data-role='merge-identity']") |> render() =~
               "1,760.00"

      refute has_element?(view, "#merge-dialog input[name='merge[collapse]'][checked]")
      assert has_element?(view, "#merge-dialog [data-role='merge-confirm'][disabled]")

      # The note sits at the head of step 2, and the body the operator
      # scrolled down to the choice is scrolled back to it (the closing act,
      # DC-2): the dialog's hook takes this event.
      assert_push_event(view, "modal:scroll-top", %{id: "merge-dialog"})
    end

    test "Back returns to step 1 with the target kept", ctx do
      example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      view |> element("#merge-dialog [data-role='merge-back']") |> render_click()
      assert has_element?(view, "#merge-dialog", "Step 1 of 2 · Target")
      assert has_element?(view, "#merge-target-#{ctx.target.id}[checked]")
    end

    test "speaks German in both steps", ctx do
      example!(ctx)
      usd = cash!(ctx.portfolio, "Broker USD", "USD")
      {:ok, view, _html} = live(ctx.conn, "/portfolios?locale=de")
      open_merge(view, ctx.source)

      assert has_element?(view, "#merge-dialog h2", "Tagesgeld (alt) zusammenführen")
      assert has_element?(view, "#merge-dialog", "Schritt 1 von 2 · Ziel")
      assert has_element?(view, "#merge-dialog", "Ziel — bekommt alle Buchungen")

      assert view |> element("[data-role='merge-target'][data-id='#{usd.id}']") |> render() =~
               "andere Währung"

      view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()
      assert has_element?(view, "#merge-dialog", "Schritt 2 von 2 · Vorschau")

      assert has_element?(
               view,
               "#merge-dialog [data-role='merge-why']",
               "Wahl für 2 gleiche Buchungen fehlt"
             )

      assert has_element?(
               view,
               "#merge-dialog [data-role='merge-confirm']",
               "In Tagesgeld zusammenführen"
             )
    end

    # User story (Sprint 19 PR γ U3, issue 1061; board 05, the merge
    # dialogs' "Heute / Nachher"):
    # As a German-speaking operator reading an accounts merge's preview,
    # I want the restated set balances and the equal bookings to name their
    # days as DD.MM.YYYY, as the basis line above them already does,
    # so that one dialog does not print two date forms.
    #
    # Acceptance criteria:
    # - A restated set balance reads its day "30.04.2025", in the table and
    #   in its two-line phone form.
    # - The equal bookings read "31.03.2025", in the table and the phone
    #   form.
    # - Nothing in the preview prints an ISO date.
    test "the German preview prints every date as DD.MM.YYYY", ctx do
      rows = example!(ctx)
      {:ok, view, _html} = live(ctx.conn, "/portfolios?locale=de")
      to_preview(view, ctx.source, ctx.target)

      read = &(&1 |> Floki.parse_fragment!() |> Floki.text() |> String.replace(~r/\s+/, " "))

      anchor =
        view
        |> element("[data-role='restated-anchor'][data-id='#{rows.s_anchor.id}']")
        |> render()

      assert read.(anchor) =~ "30.04.2025"

      pairs = view |> element("#merge-dialog [data-role='merge-pairs']") |> render()
      assert read.(pairs) =~ "31.03.2025"

      phone_lines =
        view
        |> render()
        |> Floki.parse_document!()
        |> Floki.find("#merge-dialog .merge-lines.merge-narrow .merge-lines__head")
        |> Enum.map(&(&1 |> Floki.text() |> String.replace(~r/\s+/, " ")))

      assert Enum.any?(phone_lines, &(&1 =~ "30.04.2025 · Tagesgeld (alt)"))
      assert Enum.any?(phone_lines, &(&1 =~ "31.03.2025"))

      refute view |> element("#merge-dialog") |> render() |> read.() =~
               ~r/\b\d{4}-\d{2}-\d{2}\b/
    end

    # User story (the closing act, UAT-7 / DC-5 and DC-6):
    # As the operator reading the merge in German,
    # I want every name quoted the German way and the buckets said one way,
    # so that the dialog reads as one language, not a mix.
    #
    # Acceptance criteria:
    # - Two names that become former names are each quoted „…“, as the
    #   single name is.
    # - An account without buckets says "keine Buckets" in the source line
    #   and the target rows alike, never "Buckets: Keine".
    test "the German flow quotes each former name and says the buckets one way", ctx do
      example!(ctx)

      {:ok, source} =
        Portfolios.update_cash_account(Actor.owner_ui(), ctx.source, %{name: "Tagesgeld (älter)"})

      {:ok, view, _html} = live(ctx.conn, "/portfolios?locale=de")
      open_merge(view, source)

      step1 = view |> element("#merge-dialog") |> render()
      assert step1 =~ "keine Buckets"
      refute step1 =~ "Buckets: Keine"

      view
      |> element("#merge-dialog form[data-role='merge-target-form']")
      |> render_change(%{merge: %{target_id: "#{ctx.target.id}"}})

      view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()

      note = view |> element("#merge-dialog") |> render()
      assert note =~ "„Tagesgeld (älter)“, „Tagesgeld (alt)“ werden frühere Namen von Tagesgeld."
      refute note =~ "“Tagesgeld"
    end

    # User story:
    # As the operator whose old account holds a savings-plan buy booked
    # without its amount,
    # I want the preview to refuse the merge, naming the set balance it
    # could not store and the buy, with the remedy,
    # so that I never confirm a merge that cannot be written (board 14 ②).
    #
    # Acceptance criteria:
    # - Step 2 refuses: the lead names the reason, one line names the
    #   target's set balance (account, date, number), one the buy (account,
    #   date, number), and the remedy says to record its amount.
    test "a set balance the amount column cannot hold is refused, naming it and the buy", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Sparplan")
      fund = security!("Synthetic Fraction Fund", "SFF")

      {:ok, buy} =
        Ledger.create_transaction(Actor.owner_ui(), %{
          portfolio_id: ctx.portfolio.id,
          type: "buy",
          date: ~D[2025-01-10],
          security_id: fund.id,
          securities_account_id: depot.id,
          cash_account_id: ctx.source.id,
          quantity: "0.333333333333",
          price: "3.333333",
          currency_code: "EUR"
        })

      anchor = anchor!(ctx.target, "100.00", ~D[2025-02-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      refusal =
        view
        |> element("#merge-dialog [data-role='merge-refused']")
        |> render()
        |> String.replace("&#39;", "'")

      assert refusal =~
               "Merging is not possible: a set balance would need more decimal places than an amount can hold, because a trade was booked without its amount."

      assert refusal =~ ~r/Set balance of <b>Tagesgeld<\/b> on 2025-02-01 · no\. #{anchor.id}/

      assert refusal =~
               ~r/Buy without an amount in <b>Tagesgeld \(alt\)<\/b> on 2025-01-10 · no\. #{buy.id}/

      assert refusal =~
               "Remedy: record that booking's amount in the Transactions tab, then check again."
    end

    # User story:
    # As the operator whose two accounts add up to more than an amount can
    # hold,
    # I want the refusal to say so and to name the set balance,
    # so that I correct the wrong balance and do not look for a trade
    # without an amount.
    #
    # Acceptance criteria:
    # - The lead says the set balance would be larger than an amount can
    #   hold, one line names the target's set balance, no line names a
    #   booking, and the remedy says to correct the balance or booking that
    #   is too large.
    # - German reads "Ein gesetzter Saldo wäre größer" and "Abhilfe: den zu
    #   großen gesetzten Saldo".
    test "a set balance larger than an amount can hold is refused as too large", ctx do
      book!(ctx, ctx.source, "deposit", "99999999999999.00", ~D[2025-01-02])
      anchor = anchor!(ctx.target, "100.00", ~D[2025-02-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      refusal =
        view
        |> element("#merge-dialog [data-role='merge-refused']")
        |> render()
        |> String.replace("&#39;", "'")

      assert refusal =~
               "Merging is not possible: a set balance would be larger than an amount can hold (at most 14 digits before the decimal point), because the two accounts' balances add up."

      assert [row] =
               refusal
               |> Floki.parse_fragment!()
               |> Floki.find("[data-role='merge-refused-row']")

      assert Floki.text(row) == "Set balance of Tagesgeld on 2025-02-01 · no. #{anchor.id}"

      assert refusal =~
               "Remedy: correct the set balance or the booking that is too large, then check again."

      german = german_dialog_text(ctx, ctx.source, ctx.target)

      assert german =~
               "Ein gesetzter Saldo wäre größer, als ein Betrag sein kann (höchstens 14 Stellen vor dem Komma), weil sich die Salden beider Konten addieren."

      assert german =~
               "Abhilfe: den zu großen gesetzten Saldo oder die zu große Buchung korrigieren, dann erneut prüfen."
    end

    # User story:
    # As the operator told which buys to complete before a merge,
    # I want the page to list the ones the refused set balance would take
    # in, and no other,
    # so that I do not complete a buy that changes nothing.
    #
    # Acceptance criteria:
    # - With a buy without its amount before the target's set balance, one
    #   after it and one on the target, only the first has a line.
    test "the refusal lists only the buys the set balance would take in", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Sparplan")
      fund = security!("Synthetic Fraction Fund", "SFF")

      [first, _after, _own] =
        for {account, date} <- [
              {ctx.source, ~D[2025-01-10]},
              {ctx.source, ~D[2025-03-10]},
              {ctx.target, ~D[2025-01-15]}
            ],
            do: buy!(ctx, depot, account, fund, "0.333333333333", "3.333333", date)

      anchor = anchor!(ctx.target, "100.00", ~D[2025-02-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      rows =
        view
        |> element("#merge-dialog [data-role='merge-refused']")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.find("[data-role='merge-refused-row']")
        |> Enum.map(&Floki.text/1)

      assert rows == [
               "Set balance of Tagesgeld on 2025-02-01 · no. #{anchor.id}",
               "Buy without an amount in Tagesgeld (alt) on 2025-01-10 · no. #{first.id}"
             ]
    end

    # User story (Sprint 19 U3 review, finding 5 — the sentences only the
    # sweep guarded):
    # As a German-speaking operator whose merge is refused,
    # I want the set balance and every booking without an amount named with
    # their days as DD.MM.YYYY,
    # so that the refusal reads its dates as the rest of the dialog does.
    #
    # Acceptance criteria:
    # - The set balance reads "01.02.2025", the buy "10.01.2025" and the
    #   sell "20.01.2025"; the dialog prints no ISO date.
    test "the German refusal names its set balance and bookings with German days", ctx do
      depot = depot!(ctx.portfolio, ctx.source, "Sparplan")
      fund = security!("Synthetic Fraction Fund", "SFF")

      for {type, date, quantity} <- [
            {"buy", ~D[2025-01-10], "0.333333333333"},
            {"sell", ~D[2025-01-20], "0.111111111111"}
          ] do
        {:ok, _} =
          Ledger.create_transaction(Actor.owner_ui(), %{
            portfolio_id: ctx.portfolio.id,
            type: type,
            date: date,
            security_id: fund.id,
            securities_account_id: depot.id,
            cash_account_id: ctx.source.id,
            quantity: quantity,
            price: "3.333333",
            currency_code: "EUR"
          })
      end

      anchor!(ctx.target, "100.00", ~D[2025-02-01])

      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "01.02.2025"
      assert text =~ "10.01.2025"
      assert text =~ "20.01.2025"
      refute text =~ ~r/\b\d{4}-\d{2}-\d{2}\b/
    end

    # User story:
    # As the operator whose old account holds a set balance that was an
    # imported deposit before an old edit re-typed it,
    # I want the refusal to say which set balance it means,
    # so that I can change that booking back (review finding M-4, board 14 ①).
    #
    # Acceptance criteria:
    # - The refusal names the set balance by account, date and number, and
    #   keeps its remedy.
    test "a set balance that still carries an import hash is named in the refusal", ctx do
      book!(ctx, ctx.target, "deposit", "100.00", ~D[2025-01-02])
      legacy = legacy_anchor!(ctx, ctx.source, "300.00", ~D[2025-06-30])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      refusal = view |> element("#merge-dialog [data-role='merge-refused']") |> render()
      assert refusal =~ "a set balance still carries an import hash"

      assert refusal =~
               ~r/Set balance of <b>Tagesgeld \(alt\)<\/b> on 2025-06-30 · no\. #{legacy.id}/

      assert refusal =~ "Remedy: change that booking&#39;s kind back"
    end

    # User story:
    # As the operator removing a transfer both accounts made to a third
    # account as a duplicate,
    # I want the option to say which account's set balance takes it in,
    # so that I see the flow it moves (review finding R-L-1, board 13's line).
    #
    # Acceptance criteria:
    # - "remove as duplicates" names the third account's balance before and
    #   after, and "a set balance of <third account> on <date> absorbs 50.00".
    test "a collapsed transfer names the third account whose set balance absorbs it", ctx do
      side = cash!(ctx.portfolio, "Nebenkonto")
      book!(ctx, ctx.source, "deposit", "400.00", ~D[2025-01-02])
      book!(ctx, ctx.target, "deposit", "500.00", ~D[2025-01-02])

      for from <- [ctx.source, ctx.target] do
        {:ok, _} =
          Ledger.create_transaction(Actor.owner_ui(), %{
            portfolio_id: ctx.portfolio.id,
            cash_account_id: from.id,
            counter_cash_account_id: side.id,
            type: "cash_transfer",
            date: ~D[2025-03-01],
            gross_amount: "50.00",
            currency_code: "EUR"
          })
      end

      anchor!(side, "100.00", ~D[2025-04-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      option = view |> element("#merge-dialog [data-role='collapse-true']") |> render()
      assert option =~ "a set balance of Nebenkonto on 2025-04-01 absorbs 50.00"
      refute option =~ "a set balance of Tagesgeld (alt)"

      # The day in German, and no ISO date in the German dialog (Sprint 19
      # U3 review, finding 5).
      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "01.04.2025"
      refute text =~ ~r/\b\d{4}-\d{2}-\d{2}\b/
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
    #   collapsed deposit "removed" in Tagesgeld (alt), -100.00 EUR at the
    #   booked value; the collapsed buy "removed at the view boundary" in
    #   View “Core view”, -440.00 EUR at the booked value.
    # - German reads "entfällt an der Ansichtsgrenze", "Ansicht „Core view“"
    #   and "-440,00 EUR zum gebuchten Wert".
    test "step 2 lists the external flows a collapse removes, a view's boundary included",
         ctx do
      depot = depot!(ctx.portfolio, ctx.target, "Depot 1")
      security = security!("Synthetic View ETF", "SVIEW")
      {:ok, core} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Core"})
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), depot, [core.id])
      {:ok, core_view} = Buckets.create_view(Actor.owner_ui(), %{name: "Core view"})

      :ok =
        Buckets.set_view_buckets(Actor.owner_ui(), core_view, [core.id], [], include_all: false)

      s_deposit = book!(ctx, ctx.source, "deposit", "100.00", ~D[2025-01-02])
      book!(ctx, ctx.target, "deposit", "100.00", ~D[2025-01-02])
      s_buy = buy!(ctx, depot, ctx.source, security, "5", "88.00", ~D[2025-07-01])
      buy!(ctx, depot, ctx.target, security, "5", "88.00", ~D[2025-07-01])

      api =
        MergeFlows.api_flow_changes(
          "/api/v1/cash_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
        )

      assert Enum.map(api, &{&1["kind"], &1["collapsed_transaction_id"]}) == [
               {"removed", s_deposit.id},
               {"boundary_removed", s_buy.id}
             ]

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      MergeFlows.assert_parity(view, "#merge-dialog", api)

      assert MergeFlows.cells(view, "#merge-dialog") == [
               [
                 "2025-01-02",
                 "removed",
                 "Deposit Tagesgeld (alt)",
                 "—",
                 "-100.00 EUR at the booked value"
               ],
               [
                 "2025-07-01",
                 "removed at the view boundary",
                 "Buy · Synthetic View ETF View “Core view”",
                 "—",
                 "-440.00 EUR at the booked value"
               ]
             ]

      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "entfällt an der Ansichtsgrenze"
      assert text =~ "Ansicht „Core view“"
      assert text =~ "-440,00 EUR zum gebuchten Wert"
    end

    # The preview's cash half, worked: deposits on both, one transfer between
    # them, two equal interest bookings, an anchor on each side and a fee.
    defp example!(ctx) do
      %{
        s_deposit: book!(ctx, ctx.source, "deposit", "1000.00", ~D[2025-01-02]),
        t_deposit: book!(ctx, ctx.target, "deposit", "500.00", ~D[2025-01-03]),
        transfer: transfer!(ctx, "200.00", ~D[2025-02-01]),
        s_interest: book!(ctx, ctx.source, "interest", "12.40", ~D[2025-03-31]),
        t_interest: book!(ctx, ctx.target, "interest", "12.40", ~D[2025-03-31]),
        s_anchor: anchor!(ctx.source, "900.00", ~D[2025-04-30]),
        t_anchor: anchor!(ctx.target, "800.00", ~D[2025-05-31]),
        s_fee: book!(ctx, ctx.source, "fee", "5.00", ~D[2025-06-15]),
        s_interest_late: book!(ctx, ctx.source, "interest", "7.50", ~D[2025-07-31]),
        t_interest_late: book!(ctx, ctx.target, "interest", "7.50", ~D[2025-07-31])
      }
    end
  end

  describe "a depot" do
    setup ctx do
      cash_t = cash!(ctx.portfolio, "Broker cash")
      cash_s = cash!(ctx.portfolio, "Broker cash 2")

      Map.merge(ctx, %{
        cash_t: cash_t,
        cash_s: cash_s,
        target: depot!(ctx.portfolio, cash_t, "Depot 1"),
        source: depot!(ctx.portfolio, cash_s, "Depot 2"),
        meridian: security!("Meridian Global Equity ETF", "MRDN"),
        kestrel: security!("Kestrel Industrial Group NV", "KSTL"),
        heron: security!("Heron Solar AG", "HRN")
      })
    end

    # User story:
    # As the operator merging two depots at one broker,
    # I want the preview to show each affected position's quantity,
    # moving-average cost and realized result before and after, and the
    # rounding a split leaves once the positions combine,
    # so that I see what the merge restates before I confirm.
    #
    # Acceptance criteria:
    # - Step 2 lists every position the source holds: quantity as source +
    #   target → after, cost and realized result as source · target → after,
    #   "—" where the target holds none.
    # - A split whose combined rounding differs from the two rounded apart
    #   is listed with its date, ratio and both figures.
    # - Without equal bookings there is no choice and the confirm is enabled;
    #   the former-name note says the target keeps its own cash account.
    test "step 2 shows the affected positions before and after and the split rounding", ctx do
      buy!(ctx, ctx.target, ctx.cash_t, ctx.meridian, "60", "80.00", ~D[2025-01-10])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.meridian, "40", "90.00", ~D[2025-02-10])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.kestrel, "25", "41.20", ~D[2025-02-15])
      buy!(ctx, ctx.target, ctx.cash_t, ctx.heron, "1", "10.00", ~D[2025-01-10])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.heron, "1", "10.00", ~D[2025-01-12])

      {:ok, [_split]} =
        Splits.book_split(Actor.owner_ui(), %{
          security_id: ctx.heron.id,
          date: ~D[2025-03-01],
          ratio_numerator: 1,
          ratio_denominator: 3
        })

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      meridian =
        view |> element("[data-role='merge-position'][data-id='#{ctx.meridian.id}']") |> render()

      assert meridian =~ "40 + 60"
      assert meridian =~ "100"
      assert meridian =~ "90.00 · 80.00"
      assert meridian =~ "84.00"

      # Under 720 px the positions are two-line rows, not a table that
      # scrolls sideways (the closing act, UAT-11 / DC-10; board 02 at
      # 390 px): the table is the wide form, the list the narrow one.
      assert has_element?(view, ".data-table-wrapper.merge-wide table.merge-positions")

      line =
        view
        |> element(
          ".merge-lines.merge-narrow [data-role='merge-position-line'][data-id='#{ctx.meridian.id}']"
        )
        |> render()

      assert line =~ "40 + 60 →"
      assert line =~ "100"
      assert line =~ "90.00 · 80.00 → 84.00"

      kestrel =
        view |> element("[data-role='merge-position'][data-id='#{ctx.kestrel.id}']") |> render()

      assert kestrel =~ "25 + 0"
      assert kestrel =~ "41.20 · —"
      refute has_element?(view, "#merge-dialog .merge-basis", "A dash under")

      rounding = view |> element("#merge-dialog [data-role='merge-rounding']") |> render()
      assert rounding =~ "Heron Solar AG"
      assert rounding =~ "2025-03-01"

      # The rounding line's day in German, and no ISO date in the German
      # dialog (Sprint 19 U3 review, finding 5).
      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "01.03.2025"
      refute text =~ ~r/\b\d{4}-\d{2}-\d{2}\b/
      assert rounding =~ "0.666667"
      assert rounding =~ "0.666666"

      refute has_element?(view, "#merge-dialog input[name='merge[collapse]']")
      refute has_element?(view, "#merge-dialog [data-role='merge-confirm'][disabled]")
      assert has_element?(view, "#merge-dialog [data-role='merge-confirm']", "Merge into Depot 1")

      assert has_element?(
               view,
               "#merge-dialog",
               "Depot 1 keeps its cash account; the cash account of Depot 2 stays an account of its own."
             )

      view |> element("#merge-dialog [data-role='merge-confirm']") |> render_click()
      # The merge runs in the background (the closing act, EH-2).
      render_async(view)
      refute Portfolios.get_securities_account(ctx.source.id)
      assert Lifecycle.merge_of(:securities_account, ctx.source.id)

      # The page handles the dialog's answer before the test ends (review
      # finding M-6): the inline result, and the source's row gone.
      render(view)
      refute has_element?(view, "#merge-dialog")

      assert view
             |> element("#accounts-result")
             |> render()
             |> Floki.parse_fragment!()
             |> Floki.text() =~
               "Merged Depot 2 into Depot 1: 3 bookings moved, 0 removed."

      refute has_element?(view, "#account-kebab-#{ctx.source.id}")
      assert has_element?(view, "#account-kebab-#{ctx.target.id}")
    end

    # User story:
    # As the operator merging the depot that sold shares into the one that
    # holds them, to repair a move nobody booked,
    # I want the sale without shares to show a dash and the preview to say why,
    # so that I do not read the proceeds as a gain.
    #
    # Acceptance criteria:
    # - Depot 1 bought 10 at 60.00, Depot 2 sold 10 at 70.00: the realized
    #   cell reads "— · 0.00" before and 100.00 after, in the table and in the
    #   narrow lines.
    # - The basis says what the dash means, in English and in German; a merge
    #   whose sales are all covered does not carry the sentence.
    test "step 2 shows a dash for a sale the depot's shares do not cover, and says why", ctx do
      buy!(ctx, ctx.target, ctx.cash_t, ctx.heron, "10", "60.00", ~D[2025-01-10])

      {:ok, _sale} =
        Ledger.create_transaction(Actor.owner_ui(), %{
          portfolio_id: ctx.portfolio.id,
          securities_account_id: ctx.source.id,
          cash_account_id: ctx.cash_s.id,
          security_id: ctx.heron.id,
          type: "sell",
          date: ~D[2025-01-15],
          quantity: "10",
          price: "70.00",
          currency_code: "EUR"
        })

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      for role <- ["merge-position", "merge-position-line"] do
        figures =
          view
          |> element("[data-role='#{role}'][data-id='#{ctx.heron.id}']")
          |> render()
          |> Floki.parse_fragment!()
          |> Floki.text(sep: " ")
          |> String.replace(~r/\s+/u, " ")

        assert figures =~ "— · 0.00 →"
        assert figures =~ "100.00"
      end

      assert has_element?(
               view,
               "#merge-dialog .merge-basis",
               "A dash under “Realized (moving avg.)”: the depot has no booking of the " <>
                 "security, or a price or cost is not derivable, as for a sale of more " <>
                 "shares than the depot then held."
             )

      assert german_dialog_text(ctx, ctx.source, ctx.target) =~
               "Ein Strich unter „Realisiert (gleit. Ø)“: Das Depot hat keine Buchung des " <>
                 "Wertpapiers, oder ein Kurs oder Einstand ist nicht ableitbar, etwa bei einem " <>
                 "Verkauf von mehr Anteilen, als das Depot zu dem Zeitpunkt hielt."
    end

    # User story (S35 closing act; ADR-0050 §7):
    # As the operator merging two depots where the source sent shares to a
    # third depot,
    # I want the preview to list that depot's position with its quantity,
    # average cost and realized result before and after,
    # so that I see every position whose cost the merge restates before I
    # confirm, as the API lists it.
    #
    # Acceptance criteria:
    # - Depot 3 bought 10 at 100.00, the target 7 at 110.00, the source 3 at
    #   130.00, and the source transferred 2 to Depot 3: step 2 lists Heron
    #   in Depot 3 at 12 → 12, average 105.00 → 102.67, in the table and in
    #   the narrow lines.
    # - The basis names such a row; German reads "in Depot 3" and the
    #   sentence in German.
    test "step 2 lists a third depot whose cost the merge restates", ctx do
      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      buy!(ctx, third, ctx.cash_t, ctx.heron, "10", "100.00", ~D[2025-01-05])
      buy!(ctx, ctx.target, ctx.cash_t, ctx.heron, "7", "110.00", ~D[2025-01-06])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.heron, "3", "130.00", ~D[2025-01-07])
      depot_transfer!(ctx, ctx.source, third, ctx.heron, "2", ~D[2025-02-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      row =
        view
        |> element("[data-role='merge-other-depot'][data-id='#{third.id}-#{ctx.heron.id}']")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.text(sep: " ")
        |> String.replace(~r/\s+/u, " ")

      assert row =~ "Heron Solar AG in Depot 3"
      assert row =~ "12 → 12"
      assert row =~ "105.00 → 102.67"

      line =
        view
        |> element(
          ".merge-lines.merge-narrow [data-role='merge-other-depot-line'][data-id='#{third.id}-#{ctx.heron.id}']"
        )
        |> render()

      assert line =~ "12 →"
      assert line =~ "105.00 → 102.67"

      assert has_element?(
               view,
               "#merge-dialog .merge-basis",
               "A row “in” another depot is a position the merge restates there"
             )

      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "Heron Solar AG in Depot 3"
      assert text =~ "105,00 → 102,67"

      assert text =~
               "Eine Zeile „in“ einem anderen Depot ist eine Position, die die Zusammenführung dort neu bewertet"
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
      third = depot!(ctx.portfolio, ctx.cash_t, "Depot 3")
      buy!(ctx, third, ctx.cash_t, ctx.heron, "10.5", "100.00", ~D[2025-01-05])
      depot_transfer!(ctx, third, ctx.source, ctx.heron, "4.25", ~D[2025-02-01])
      depot_transfer!(ctx, third, ctx.target, ctx.heron, "4.25", ~D[2025-02-01])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      extra =
        view
        |> element("#merge-dialog [data-role='collapse-true'] .merge-option__extra")
        |> render()
        |> Floki.parse_fragment!()
        |> Floki.text()
        |> String.replace(~r/\s+/u, " ")

      [_all, change] = Regex.run(~r/Heron Solar AG in Depot 3 ([+-][\d.,]+) shares/, extra)

      outcomes =
        build_conn()
        |> put_req_header("accept", "application/json")
        |> put_req_header("authorization", "Bearer test-api-token")
        |> get(
          "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
        )
        |> json_response(200)
        |> get_in(["data", "outcome_by_collapse_key_equal"])

      assert outcomes["false"]["other_depots"] == []

      assert [depot] = outcomes["true"]["other_depots"]
      assert depot["securities_account_id"] == third.id
      assert depot["security_id"] == ctx.heron.id

      twin =
        Decimal.sub(Decimal.new(depot["quantity_after"]), Decimal.new(depot["quantity_before"]))

      assert Decimal.equal?(money(change), twin)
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
    #   each side, the remedy and "Check again"; there is no confirm.
    # - Once the buckets agree, "Check again" shows the preview.
    test "step 2 refuses a position whose buckets differ, naming it", ctx do
      buy!(ctx, ctx.target, ctx.cash_t, ctx.meridian, "60", "80.00", ~D[2025-01-10])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.meridian, "40", "90.00", ~D[2025-02-10])
      {:ok, spec} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Spekulativ"})
      :ok = Buckets.set_position_override(Actor.owner_ui(), ctx.source, ctx.meridian, [spec.id])

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      refusal = view |> element("#merge-dialog [data-role='merge-refused']") |> render()
      assert refusal =~ "Merging is not possible"
      assert refusal =~ "Meridian Global Equity ETF"
      assert refusal =~ "Depot 2: Spekulativ"
      assert refusal =~ "Depot 1: no buckets"
      refute has_element?(view, "#merge-dialog [data-role='merge-confirm']")

      :ok = Buckets.clear_position_override(Actor.owner_ui(), ctx.source, ctx.meridian)
      view |> element("#merge-dialog [data-role='merge-recheck']") |> render_click()
      refute has_element?(view, "#merge-dialog [data-role='merge-refused']")
      assert has_element?(view, "#merge-dialog [data-role='merge-confirm']")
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
      {:ok, core} = Buckets.create_bucket(Actor.owner_ui(), %{name: "Core"})
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), ctx.source, [core.id])
      :ok = Buckets.set_depot_default_buckets(Actor.owner_ui(), ctx.target, [core.id])
      {:ok, core_view} = Buckets.create_view(Actor.owner_ui(), %{name: "Core view"})

      :ok =
        Buckets.set_view_buckets(Actor.owner_ui(), core_view, [core.id], [], include_all: false)

      s_in = delivery!(ctx, ctx.source, ctx.meridian, "10", "80.00", ~D[2025-03-03])
      _t_in = delivery!(ctx, ctx.target, ctx.meridian, "10", "80.00", ~D[2025-03-03])
      s_buy = buy!(ctx, ctx.source, ctx.cash_t, ctx.meridian, "5", "88.00", ~D[2025-07-01])
      _t_buy = buy!(ctx, ctx.target, ctx.cash_t, ctx.meridian, "5", "88.00", ~D[2025-07-01])

      api =
        MergeFlows.api_flow_changes(
          "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
        )

      assert Enum.map(api, &{&1["kind"], &1["collapsed_transaction_id"]}) == [
               {"removed", s_in.id},
               {"boundary_removed", s_buy.id}
             ]

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      MergeFlows.assert_parity(view, "#merge-dialog", api)

      assert MergeFlows.cells(view, "#merge-dialog") == [
               [
                 "2025-03-03",
                 "removed",
                 "Inbound delivery · Meridian Global Equity ETF Depot 2",
                 "-10",
                 "-800.00 EUR at the booked price"
               ],
               [
                 "2025-07-01",
                 "removed at the view boundary",
                 "Buy · Meridian Global Equity ETF View “Core view”",
                 "—",
                 "-440.00 EUR at the booked value"
               ]
             ]

      MergeFlows.assert_section(view, "#merge-dialog")

      text = german_dialog_text(ctx, ctx.source, ctx.target)
      assert text =~ "Externe Zu- und Abflüsse bei „als Duplikate entfernen“"
      assert text =~ "entfällt an der Ansichtsgrenze"
      assert text =~ "-800,00 EUR zum gebuchten Preis"
      assert text =~ "-440,00 EUR zum gebuchten Wert"
      assert text =~ "Ansicht „Core view“"

      assert text =~
               "Je Eintrag ein Fluss der zeitgewichteten Rendite, der beim Entfernen der Duplikate entfällt oder wandert · Beträge in der Währung des Kontos"
    end

    # User story (Sprint 23 V2, #957; board 01 ①b, the empty state):
    # As the operator merging depots whose merge moves no external flow,
    # I want one line saying so where the section would stand,
    # so that the screen states what the API states: nothing changes.
    #
    # Acceptance criteria:
    # - With flow_changes empty, the preview shows the single basis line
    #   "External flows: none is removed or moved; the return reads the same
    #   flows." and no flow section.
    test "step 2 says in one line that no external flow moves", ctx do
      buy!(ctx, ctx.target, ctx.cash_t, ctx.meridian, "60", "80.00", ~D[2025-01-10])
      buy!(ctx, ctx.source, ctx.cash_s, ctx.meridian, "40", "90.00", ~D[2025-02-10])

      assert MergeFlows.api_flow_changes(
               "/api/v1/securities_accounts/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
             ) == []

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      to_preview(view, ctx.source, ctx.target)

      MergeFlows.assert_empty(view, "#merge-dialog")

      assert german_dialog_text(ctx, ctx.source, ctx.target) =~
               "Externe Zu- und Abflüsse: Keiner entfällt oder wandert; die Rendite liest dieselben Flüsse."
    end
  end

  describe "same-named accounts" do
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
    #   account ("· with Giro").
    # - An account with a unique name reads as before.
    test "step 1 tells same-named cash accounts apart as the import preview does", ctx do
      first = legacy_cash!(ctx.portfolio, "Verrechnungskonto")
      second = legacy_cash!(ctx.portfolio, "Verrechnungskonto")
      depot!(ctx.portfolio, first, "Depot 1")
      depot!(ctx.portfolio, second, "Depot 2")
      unique = cash!(ctx.portfolio, "Tagesgeld")

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      open_merge(view, first)

      assert view |> element("#merge-dialog [data-role='merge-route'] b") |> render() =~
               "Verrechnungskonto · at Depot 1"

      assert target_name(view, second) =~ "Verrechnungskonto · at Depot 2"
      assert target_name(view, unique) =~ "<b>Tagesgeld</b>"
    end

    test "step 1 tells same-named depots apart by their cash account", ctx do
      giro = cash!(ctx.portfolio, "Giro")
      tagesgeld = cash!(ctx.portfolio, "Tagesgeld")
      source = depot!(ctx.portfolio, giro, "Altdepot")
      a = legacy_depot!(ctx.portfolio, giro, "Sparplan")
      b = legacy_depot!(ctx.portfolio, tagesgeld, "Sparplan")

      {:ok, view, _html} = live(ctx.conn, "/portfolios")
      open_merge(view, source)

      assert view |> element("#merge-dialog [data-role='merge-route'] b") |> render() =~
               "<b>Altdepot</b>"

      assert target_name(view, a) =~ "Sparplan · with Giro"
      assert target_name(view, b) =~ "Sparplan · with Tagesgeld"
    end
  end

  describe "the external flows section" do
    # Acceptance criteria (Sprint 23 V2, #957; board 01 ①b):
    # - A set balance's absorbed flow reads "absorbed by the set balance"
    #   in the cash account that absorbs it; an amount the API serves
    #   without a currency reads as the figure alone, at the booked value.
    # - A removed flow valued at the day's price reads "at the day's price".
    test "names an absorbed flow's account and a flow valued at the day's price", ctx do
      cash = cash!(ctx.portfolio, "Nebenkonto")
      depot = depot!(ctx.portfolio, cash, "Depot 2")

      absorbed = %{
        kind: :absorbed,
        date: ~D[2025-04-01],
        quantity: nil,
        collapsed_transaction_id: 41,
        change: Decimal.new("-50.00"),
        currency_code: nil,
        valued_at: nil,
        cash_account_id: cash.id
      }

      html =
        render_component(&MergePreview.flow_changes/1,
          changes: [absorbed],
          bookings: %{41 => "Fee"}
        )

      assert cells(html) == [
               [
                 "2025-04-01",
                 "absorbed by the set balance",
                 "FeeNebenkonto",
                 "—",
                 "-50.00at the booked value"
               ]
             ]

      removed = %{
        kind: :removed,
        date: ~D[2025-03-03],
        quantity: Decimal.new("-10"),
        collapsed_transaction_id: 42,
        change: Decimal.new("-812.50"),
        currency_code: "EUR",
        valued_at: :market,
        securities_account_id: depot.id
      }

      html =
        render_component(&MergePreview.flow_changes/1,
          changes: [removed],
          bookings: %{}
        )

      assert cells(html) == [
               ["2025-03-03", "removed", "—Depot 2", "-10", "-812.50 EURat the day's price"]
             ]
    end

    # Each cell's text; a cell-note follows its figure without a space.
    defp cells(html) do
      html
      |> Floki.parse_fragment!()
      |> Floki.find("tr[data-role='merge-flow']")
      |> Enum.map(fn tr ->
        tr
        |> Floki.find("td")
        |> Enum.map(&(&1 |> Floki.text() |> String.replace(~r/\s+/u, " ") |> String.trim()))
      end)
    end
  end

  # -- helpers ----------------------------------------------------------------

  # "1,702.50" or "-7.50" or "+4.25", the English house format, as a Decimal.
  defp money(text), do: text |> String.replace([",", "+"], "") |> Decimal.new()

  # The merge dialog's visible text on a German page, at step 2 of the pair.
  defp german_dialog_text(ctx, source, target) do
    {:ok, view, _html} = live(ctx.conn, "/portfolios?locale=de")
    to_preview(view, source, target)

    view
    |> element("#merge-dialog")
    |> render()
    |> Floki.parse_fragment!()
    |> Floki.text(sep: " ")
    |> String.replace(~r/\s+/, " ")
  end

  defp target_name(view, account) do
    view
    |> element("#merge-dialog [data-role='merge-target'][data-id='#{account.id}'] b")
    |> render()
  end

  # Two accounts of one name, as stored before the name guard (ADR-0050 §4:
  # existing twins are not migrated): inserted journaled, past the guard.
  defp legacy_cash!(portfolio, name) do
    legacy!(
      %Portfolixir.Portfolios.CashAccount{},
      %{portfolio_id: portfolio.id, name: name, currency_code: "EUR"},
      "cash_account"
    )
  end

  defp legacy_depot!(portfolio, cash, name) do
    legacy!(
      %Portfolixir.Portfolios.SecuritiesAccount{},
      %{portfolio_id: portfolio.id, cash_account_id: cash.id, name: name},
      "securities_account"
    )
  end

  defp legacy!(struct, attrs, resource_type) do
    {:ok, %{account: account}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:account, Ecto.Changeset.change(struct, attrs))
      |> Journal.record(Actor.owner_ui(),
        resource_type: resource_type,
        operation: :create,
        source: :account
      )
      |> Repo.transaction()

    account
  end

  defp open_merge(view, %Portfolixir.Portfolios.CashAccount{id: id}) do
    view |> element("#cash-kebab-#{id}") |> render_click()
    view |> element("#cash-row-menu-#{id} [data-role='menu-merge']") |> render_click()
  end

  defp open_merge(view, %Portfolixir.Portfolios.SecuritiesAccount{id: id}) do
    view |> element("#account-kebab-#{id}") |> render_click()
    view |> element("#account-row-menu-#{id} [data-role='menu-merge']") |> render_click()
  end

  defp to_preview(view, source, target) do
    open_merge(view, source)

    view
    |> element("#merge-dialog form[data-role='merge-target-form']")
    |> render_change(%{merge: %{target_id: "#{target.id}"}})

    view |> element("#merge-dialog [data-role='merge-continue']") |> render_click()
  end

  defp cash!(portfolio, name, currency \\ "EUR") do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: currency
      })

    cash
  end

  defp depot!(portfolio, cash, name) do
    {:ok, depot} =
      Portfolios.create_securities_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        cash_account_id: cash.id,
        name: name
      })

    depot
  end

  defp security!(name, ticker) do
    {:ok, security} =
      Catalog.create_security(Actor.owner_ui(), %{
        name: name,
        ticker_symbol: ticker,
        currency_code: "EUR",
        asset_class: "etf"
      })

    security
  end

  defp book!(ctx, account, type, amount, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: account.id,
        type: type,
        date: date,
        gross_amount: amount,
        currency_code: "EUR"
      })

    tx
  end

  defp transfer!(ctx, amount, date) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        cash_account_id: ctx.source.id,
        counter_cash_account_id: ctx.target.id,
        type: "cash_transfer",
        date: date,
        gross_amount: amount,
        currency_code: "EUR"
      })

    tx
  end

  # The state an old writer could leave: an imported deposit, hashed, whose
  # type a later edit changed to an anchor, with the import-hash kind check
  # re-added NOT VALID by the migration's own step, as on an upgraded
  # instance. (This module runs synchronously, so the constraint swap waits
  # for no other test.)
  defp legacy_anchor!(ctx, account, amount, date) do
    {:ok, deposit} =
      Ledger.create_transaction(
        Actor.import_session(),
        %{
          portfolio_id: ctx.portfolio.id,
          cash_account_id: account.id,
          type: "deposit",
          date: date,
          gross_amount: amount,
          currency_code: "EUR"
        },
        import_hash: "synthetic-legacy-anchor-live"
      )

    Repo.query!("ALTER TABLE transactions DROP CONSTRAINT transactions_import_hash_kind_check")

    Repo.transaction(fn ->
      Repo.query!("SELECT set_config('portfolixir.journal_actor', 'owner_ui', true)")

      Repo.query!("UPDATE transactions SET type = 'balance_adjustment' WHERE id = $1", [
        deposit.id
      ])
    end)

    ExUnit.CaptureLog.capture_log(fn -> kind_check_migration().add_kind_check(Repo) end)
    Repo.get!(Transaction, deposit.id)
  end

  defp kind_check_migration do
    module = Portfolixir.Repo.Migrations.CreateRetiredImportHashes

    case Code.ensure_loaded(module) do
      {:module, module} ->
        module

      {:error, _not_loaded} ->
        [{module, _bytecode}] =
          Code.require_file(
            "priv/repo/migrations/20260925130000_create_retired_import_hashes.exs"
          )

        module
    end
  end

  # A security transfer between two depots, written as the importer writes
  # one.
  defp depot_transfer!(ctx, from, to, security, quantity, date) do
    attrs = %{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: from.id,
      counter_securities_account_id: to.id,
      security_id: security.id,
      type: "security_transfer",
      date: date,
      quantity: quantity,
      currency_code: "EUR"
    }

    {:ok, %{transaction: tx}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, Transaction.import_changeset(%Transaction{}, attrs))
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()

    tx
  end

  # Written the way the Portfolio Performance importer writes a delivery.
  defp delivery!(ctx, depot, security, quantity, price, date) do
    attrs = %{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: depot.id,
      security_id: security.id,
      type: "inbound_delivery",
      date: date,
      quantity: quantity,
      price: price,
      currency_code: "EUR"
    }

    {:ok, %{transaction: tx}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, Transaction.import_changeset(%Transaction{}, attrs))
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()

    tx
  end

  defp anchor!(account, amount, date) do
    {:ok, tx} = Ledger.set_cash_balance(Actor.owner_ui(), account, %{date: date, amount: amount})
    tx
  end

  # Written the way the Portfolio Performance importer writes a trade.
  defp buy!(ctx, depot, cash, security, quantity, price, date) do
    attrs = %{
      portfolio_id: ctx.portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      type: "buy",
      date: date,
      quantity: quantity,
      price: price,
      currency_code: "EUR"
    }

    {:ok, %{transaction: tx}} =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:transaction, Transaction.import_changeset(%Transaction{}, attrs))
      |> Journal.record(Actor.import_session(),
        resource_type: "transaction",
        operation: :create,
        source: :transaction
      )
      |> Repo.transaction()

    tx
  end
end
