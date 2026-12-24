defmodule PortfolixirWeb.Api.V1.SecurityMergeControllerTest do
  # ADR-0050 §9, §10 and §12 over the API (L4b, #608; risk-tier: quantity
  # identity and import idempotency, ADR-0036): the security merge preview,
  # a read, and the apply, which takes the preview's digest, the answer to
  # the duplicate question and — when both securities carry an ISIN — the
  # identity choice; and §12's answer for a merged-away id, a 404 naming the
  # survivor for a security, a cash account and a depot alike. §16 invariant
  # 12 (the preview's after-figures equal the API reads right after the
  # apply) and 13 (each refusal answers its code and writes nothing) are
  # pinned here on the wire. Every name, amount, identifier and quote is
  # synthetic.
  use PortfolixirWeb.ConnCase, async: true

  import Portfolixir.DatabaseProbe, only: [journal_mark: 0]
  import Portfolixir.WorldFixtures, only: [sell!: 3]
  import PortfolixirWeb.ConnCase, only: [api_data: 1]

  alias Portfolixir.Actor
  alias Portfolixir.Catalog
  alias Portfolixir.Catalog.Quotes
  alias Portfolixir.Classifications
  alias Portfolixir.Input.BoundedDate
  alias Portfolixir.Knowledge.Events
  alias Portfolixir.Ledger
  alias Portfolixir.Lifecycle
  alias Portfolixir.Portfolios
  alias Portfolixir.Portfolios.Targets

  # Synthetic ISINs whose check digits agree (ISO 6166).
  # ISINs are unique instance-wide, and async test modules write at the same
  # time: an ISIN another module also writes makes one test's write wait on
  # the other's uncommitted row (#1018). These two are this module's own.
  @isin_source "XS00EXSRCF00"
  @isin_target "XS00EXTGTG02"

  setup %{conn: conn} do
    conn =
      conn
      |> put_req_header("accept", "application/json")
      |> put_req_header("authorization", "Bearer test-api-token")

    {:ok, portfolio} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{
        name: "Security Merge API",
        base_currency_code: "EUR"
      })

    cash = cash!(portfolio, "Broker cash")

    %{
      conn: conn,
      portfolio: portfolio,
      cash: cash,
      depot: depot!(portfolio, cash, "Depot 1"),
      target:
        security!(%{name: "Harbour Income Fund", isin: @isin_target, ticker_symbol: "HBRI"}),
      source:
        security!(%{
          name: "Harbour Income Fund (duplicate)",
          isin: @isin_source,
          wkn: "HBR001",
          ticker_symbol: "HBRD"
        })
    }
  end

  # User story:
  # As the agent repairing a duplicate security,
  # I want a preview of merging it into the security I keep that states
  # every position, quote, configuration row, event and identifier the
  # merge touches, for each answer to both questions, with a digest I send
  # back,
  # so that I can show the operator the consequence before anything is
  # written.
  #
  # Acceptance criteria:
  # - GET /api/v1/securities/:id/merge_preview?target_id= answers 200 with
  #   plan_digest, both securities, the guards, the key-equal pairs, the
  #   splits, the split events, the bucket plan per depot, the quotes (counts
  #   and the manual collisions), the configuration (category assignments and
  #   position targets, each with its action), the events, the identifiers
  #   after each identity choice with what the target adopts and every
  #   difference, and outcome_by_collapse_key_equal for "false" and "true".
  # - Every quantity, close, weight and financial decimal is a string.
  # - It writes nothing.
  test "the preview answers every part of the merge, decimals as strings, and writes nothing",
       ctx do
    world!(ctx)
    mark = journal_mark()

    preview = preview!(ctx)

    assert preview["kind"] == "security"
    assert "sha256:" <> _ = preview["plan_digest"]
    assert Enum.all?(preview["guards"], & &1["passed"])
    assert preview["choice_required"] == true
    assert preview["identity_choice_required"] == true
    assert preview["source"]["isin"] == @isin_source
    assert preview["target"]["isin"] == @isin_target
    assert [%{"quantity" => "2", "price" => "50"}] = preview["key_equal_pairs"]

    assert %{
             "source_count" => 2,
             "moved_count" => 1,
             "collision_count" => 1,
             "manual_collisions" => [
               %{
                 "date" => "2025-03-03",
                 "source_close" => "48.5",
                 "target_close" => "50",
                 "target_source" => "auto"
               }
             ]
           } = preview["quotes"]

    assert [%{"action" => "move", "classification_name" => "Region"}] =
             preview["configuration"]["category_assignments"]

    assert [%{"action" => "move", "reason" => nil, "target_weight" => "0.2"}] =
             preview["configuration"]["position_targets"]

    assert [%{"kind" => "earnings", "date" => "2026-10-30"}] = preview["events"]["moved"]

    identifiers = preview["identifiers"]
    assert identifiers["choice_required"] == true

    assert %{
             "keep_target_isin" => %{"isin" => @isin_target, "former_isins" => [@isin_source]},
             "adopt_source_isin" => %{"isin" => @isin_source, "former_isins" => [@isin_target]}
           } = identifiers["after_by_identity_choice"]

    assert identifiers["adopted"] == [%{"field" => "wkn", "value" => "HBR001"}]

    assert %{"field" => "ticker_symbol", "source" => "HBRD", "target" => "HBRI"} in identifiers[
             "differences"
           ]

    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]
    [position] = keep["positions"]
    assert position["securities_account_id"] == ctx.depot.id
    assert %{"quantity" => "5", "cost_basis" => "250"} = position["source"]
    assert %{"quantity" => "12", "cost_basis" => "600"} = position["target"]
    assert position["after"]["quantity"] == "17"
    assert hd(collapse["positions"])["after"]["quantity"] == "15"
    assert preview["positions_basis"] =~ "moving-average"

    assert preview["positions_basis"] =~
             "not derivable, as for a sale of more shares than the depot then held, or of " <>
               "shares a transfer brought in that the sending depot did not hold"

    assert preview["flow_basis"] =~ "boundary_removed"
    assert preview["reimport_note"] =~ "former ISIN"
    assert journal_mark() == mark
  end

  # User story (ADR-0048's amendment, item 8):
  # As the agent previewing a merge of two listings of one coin,
  # I want the halvings the merge would drop listed with their height and
  # reason,
  # so that I see what goes before I apply it.
  #
  # Acceptance criteria:
  # - The preview's events carry dropped, each with id, kind, date,
  #   chain_height and reason (here the target holds that height).
  test "the preview lists the halvings the merge drops", ctx do
    [dropped, _kept] =
      for security <- [ctx.source, ctx.target] do
        ctx.conn
        |> patch("/api/v1/securities/#{security.id}", %{security: %{halving_chain: "litecoin"}})
        |> json_response(200)

        ctx.conn
        |> post("/api/v1/securities/#{security.id}/events", %{
          event: %{
            kind: "halving",
            chain_height: 840_000,
            date: "2019-08-05",
            timing: "exact",
            confirmed: true,
            source_quality: "primary"
          }
        })
        |> json_response(201)
        |> get_in(["data", "id"])
      end

    events = preview!(ctx)["events"]
    assert events["moved"] == []

    assert [
             %{
               "id" => ^dropped,
               "kind" => "halving",
               "date" => "2019-08-05",
               "chain_height" => 840_000,
               "reason" => "height_held"
             }
           ] = events["dropped"]
  end

  # User story:
  # As the operator whose agent merged the duplicate I approved,
  # I want the figures and identifiers the API reads right after the merge
  # to be the ones the preview promised, and the merged-away id to name the
  # security I kept,
  # so that what I approved is what I got, and a stale link still leads
  # somewhere.
  #
  # Acceptance criteria:
  # - POST /api/v1/securities/:id/merge with target_id, plan_digest,
  #   collapse_key_equal, identity_choice and isin_changed_on answers 201
  #   with the merge record.
  # - Right after, the holdings show the preview's after-figures, and the
  #   FIFO figures it states for after (K11) are what GET
  #   /api/v1/realized_gains and the target's trades read; GET
  #   /api/v1/securities/:target carries the preview's identifiers after the
  #   choice made, its former ISINs among the identifier aliases with the
  #   operator's date; its quotes number the target's plus the moved ones.
  # - GET /api/v1/securities/:source answers 404 with errors.merged_into.
  # - A retry answers 200 with the same record and journals nothing.
  test "the apply lands on the preview's figures and identifiers; the source answers merged_into",
       ctx do
    world!(ctx)
    preview = preview!(ctx)
    outcome = preview["outcome_by_collapse_key_equal"]["true"]
    promised = preview["identifiers"]["after_by_identity_choice"]["keep_target_isin"]

    body = %{
      target_id: ctx.target.id,
      plan_digest: preview["plan_digest"],
      collapse_key_equal: true,
      identity_choice: "keep_target_isin",
      isin_changed_on: "2025-05-01"
    }

    assert %{"data" => record, "already_applied" => false} =
             ctx.conn
             |> post("/api/v1/securities/#{ctx.source.id}/merge", body)
             |> json_response(201)

    assert record["kind"] == "security"
    assert record["portfolio_id"] == nil

    assert record["manifest"]["choices"] == %{
             "collapse_key_equal" => true,
             "identity_choice" => "keep_target_isin",
             "isin_changed_on" => "2025-05-01"
           }

    holdings =
      ctx.conn
      |> get("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")
      |> json_response(200)
      |> Map.fetch!("data")

    for %{"securities_account_id" => depot_id, "after" => after_figures} <- outcome["positions"] do
      holding =
        Enum.find(
          holdings,
          &(&1["securities_account_id"] == depot_id and &1["security_id"] == ctx.target.id)
        )

      for field <- ["quantity", "cost_basis", "avg_cost"] do
        assert Decimal.equal?(Decimal.new(holding[field]), Decimal.new(after_figures[field]))
      end
    end

    # §16 invariant 12 for the FIFO restatement (security review
    # 2026-10-12, K11): the realized gains per close year and the open lots'
    # cost the preview states for after are what the reads answer.
    fifo = outcome["fifo_realized"]
    assert is_map(fifo), "the preview states no FIFO realized gains"

    realized =
      ctx.conn |> get("/api/v1/realized_gains") |> json_response(200) |> Map.fetch!("data")

    for year <- fifo["years"], year["after"] != nil do
      read = Enum.find(realized["annual"], &(&1["year"] == year["year"]))
      assert Decimal.equal?(Decimal.new(read["total"]), Decimal.new(year["after"]))
    end

    open_lots =
      ctx.conn
      |> get("/api/v1/securities/#{ctx.target.id}/trades")
      |> json_response(200)
      |> get_in(["data", "open_lots"])

    # Each open lot's cost: quantity x buy price plus its buy fees and taxes
    # prorated by what is still open, as the matcher counts a lot's cost.
    open_cost =
      Enum.reduce(open_lots, Decimal.new(0), fn lot, acc ->
        quantity = Decimal.new(lot["quantity"])
        open_share = Decimal.div(quantity, Decimal.new(lot["original_quantity"]))

        quantity
        |> Decimal.mult(Decimal.new(lot["buy_price"]))
        |> Decimal.add(Decimal.mult(Decimal.new(lot["buy_fees"]), open_share))
        |> Decimal.add(Decimal.mult(Decimal.new(lot["buy_taxes"]), open_share))
        |> Decimal.add(acc)
      end)

    assert [%{"after" => open_after}] = fifo["open_lots"]
    assert Decimal.equal?(open_cost, Decimal.new(open_after))
    # The buy fee of the target's January lot is in it: 10 x 50.00 + 4.95,
    # 2 x 50.00 and 3 x 50.00 (the equal February pair collapsed).
    assert Decimal.equal?(Decimal.new(open_after), Decimal.new("754.95"))

    kept = ctx.conn |> get("/api/v1/securities/#{ctx.target.id}") |> json_response(200)

    for field <- ["isin", "wkn", "ticker_symbol", "name", "asset_class"],
        do: assert(kept["data"][field] == promised[field], field)

    assert Enum.sort(Enum.map(kept["data"]["identifier_aliases"], & &1["former_isin"])) ==
             promised["former_isins"]

    assert [%{"changed_on" => "2025-05-01"}] = kept["data"]["identifier_aliases"]

    quotes =
      ctx.conn
      |> get("/api/v1/securities/#{ctx.target.id}/quotes")
      |> json_response(200)
      |> Map.fetch!("data")

    assert length(quotes) == 1 + preview["quotes"]["moved_count"]

    assert %{"errors" => %{"merged_into" => %{"kind" => "security", "id" => survivor}}} =
             ctx.conn |> get("/api/v1/securities/#{ctx.source.id}") |> json_response(404)

    assert survivor == ctx.target.id

    mark = journal_mark()

    assert %{"data" => again, "already_applied" => true} =
             ctx.conn
             |> post("/api/v1/securities/#{ctx.source.id}/merge", body)
             |> json_response(200)

    assert again["id"] == record["id"]
    assert journal_mark() == mark
  end

  # User story (security review of 2026-10-12, K11; #1523, R-017; ADR-0050
  # §16 invariant 12):
  # As the operator or the agent about to merge a duplicate security,
  # I want the preview to state the FIFO realized gains per close year and
  # the open lots' cost before and after, and how it counts them,
  # so that a merge that cannot be undone never moves the realized gains I
  # read without my having been shown it.
  #
  # Acceptance criteria:
  # - The March sale of the target closed its February lot (-500); over the
  #   pooled queue it closes the source's January lot (500). Either answer
  #   to the duplicates carries the same fifo_realized, every amount a
  #   decimal string.
  # - fifo_basis names the one queue per security, both paths of the
  #   realized-gains read with the field that says which, that a booking
  #   dated ahead is in no figure, and what unchanged compares.
  # - Right after the apply, GET /api/v1/realized_gains reads the preview's
  #   after-figure, in total and for the year, and the holdings the
  #   position's.
  test "the preview states the realized gains the merge restates, and the read agrees after it",
       ctx do
    buy!(ctx, ctx.source, "10", "100", ~D[2025-01-02])
    buy!(ctx, ctx.target, "10", "200", ~D[2025-02-03])
    sell!(ctx, ctx.target, quantity: "10", price: "150", date: ~D[2025-03-03])
    assert realized_gains() == {"-500", [{2025, "-500"}]}

    preview = preview!(ctx)
    %{"false" => keep, "true" => collapse} = preview["outcome_by_collapse_key_equal"]
    assert collapse["fifo_realized"] == keep["fifo_realized"]

    assert %{
             "years" => [
               %{
                 "year" => 2025,
                 "currency_code" => "EUR",
                 "source" => nil,
                 "target" => "-500",
                 "after" => "500",
                 "change" => "1000"
               }
             ],
             "open_lots" => [
               %{
                 "currency_code" => "EUR",
                 "source" => "1000",
                 "target" => "0",
                 "after" => "2000",
                 "change" => "1000"
               }
             ],
             "unmatched_sells" => %{"source" => 0, "target" => 0, "after" => 0},
             "unavailable_trades" => %{"source" => 0, "target" => 0, "after" => 0},
             "unchanged" => false
           } = keep["fifo_realized"]

    for phrase <- [
          "are FIFO over one queue per security across every depot",
          "names it in realized_base_source",
          "settlement_legs",
          "close_date_rate",
          "one dated after today is in no figure",
          "unchanged: no realized amount and no open cost moves; which lot a sale closes, " <>
            "and with it holding periods and annualized returns, may"
        ],
        do: assert(preview["fifo_basis"] =~ phrase)

    assert %{"already_applied" => false} =
             ctx.conn
             |> post("/api/v1/securities/#{ctx.source.id}/merge", %{
               target_id: ctx.target.id,
               plan_digest: preview["plan_digest"],
               identity_choice: "keep_target_isin"
             })
             |> json_response(201)

    assert realized_gains() == {"500", [{2025, "500"}]}

    assert [%{"after" => promised}] = keep["positions"]
    [holding] = api_data("/api/v1/portfolios/#{ctx.portfolio.id}/holdings")

    for field <- ["quantity", "cost_basis", "avg_cost"],
        do: assert({field, plain(holding[field])} == {field, plain(promised[field])})
  end

  # User story:
  # As the agent whose security merge was refused,
  # I want the answer to name its code and what to do,
  # so that I never retry blindly, never choose for the operator and never
  # half-merge.
  #
  # Acceptance criteria:
  # - Without identity_choice while both carry an ISIN: 422 on
  #   identity_choice naming the ISINs by their kind, both values in
  #   errors.isins (H11); an unknown choice 422; an
  #   isin_changed_on that is not a date 422; without collapse_key_equal
  #   while pairs exist 422 — each writing nothing.
  # - A source whose imported identity would no longer resolve answers 409
  #   identity_unresolvable with errors.unresolvable naming it; errors.detail
  #   names the security by its id and the name only as data (#965).
  # - A stale digest answers 409 plan_changed with the fresh preview; an
  #   unknown source 404; a missing target_id 422.
  test "each refusal answers its code and writes nothing", ctx do
    ctx = world!(ctx)
    preview = preview!(ctx)
    path = "/api/v1/securities/#{ctx.source.id}/merge"
    base = %{target_id: ctx.target.id, plan_digest: preview["plan_digest"]}
    mark = journal_mark()

    assert %{"errors" => %{"identity_choice" => [message], "isins" => isins}} =
             ctx.conn
             |> post(path, Map.put(base, :collapse_key_equal, false))
             |> json_response(422)

    # H11: the message names the ISINs by their kind; the values are data.
    assert message =~ "both securities carry an ISIN"
    refute message =~ @isin_source
    refute message =~ @isin_target
    assert isins == %{"source_isin" => @isin_source, "target_isin" => @isin_target}

    assert %{
             "errors" => %{"identity_choice" => ["must be keep_target_isin or adopt_source_isin"]}
           } =
             ctx.conn
             |> post(path, Map.merge(base, %{collapse_key_equal: false, identity_choice: "both"}))
             |> json_response(422)

    assert %{"errors" => %{"isin_changed_on" => [_]}} =
             ctx.conn
             |> post(
               path,
               Map.merge(base, %{
                 collapse_key_equal: false,
                 identity_choice: "keep_target_isin",
                 isin_changed_on: "yesterday"
               })
             )
             |> json_response(422)

    assert %{"errors" => %{"collapse_key_equal" => [_]}} =
             ctx.conn
             |> post(path, Map.put(base, :identity_choice, "adopt_source_isin"))
             |> json_response(422)

    assert %{"errors" => %{"target_id" => ["can't be blank"]}} =
             ctx.conn
             |> get("/api/v1/securities/#{ctx.source.id}/merge_preview")
             |> json_response(422)

    assert ctx.conn
           |> get("/api/v1/securities/999999999/merge_preview?target_id=#{ctx.target.id}")
           |> json_response(404)

    assert journal_mark() == mark

    {:ok, _} = Ledger.update_transaction(Actor.owner_ui(), ctx.buy, %{price: "51.00"})

    assert %{"errors" => %{"code" => "plan_changed", "preview" => fresh}} =
             ctx.conn
             |> post(
               path,
               Map.merge(base, %{collapse_key_equal: false, identity_choice: "keep_target_isin"})
             )
             |> json_response(409)

    assert fresh["kind"] == "security"

    {:ok, imported} =
      Catalog.create_security(Actor.import_session(), %{
        name: "Solo Harbour Fund",
        currency_code: "EUR"
      })

    {:ok, _} = Catalog.update_security(Actor.owner_ui(), imported, %{ticker_symbol: "SOLO"})
    mark = journal_mark()

    assert %{"errors" => errors} =
             ctx.conn
             |> get("/api/v1/securities/#{imported.id}/merge_preview?target_id=#{ctx.target.id}")
             |> json_response(409)

    assert errors["code"] == "identity_unresolvable"
    assert errors["detail"] =~ "Security ##{imported.id}'s"
    refute errors["detail"] =~ "Solo Harbour Fund"

    imported_id = imported.id

    assert Enum.any?(
             errors["unresolvable"],
             &match?(
               %{
                 "security_id" => ^imported_id,
                 "identity" => "imported",
                 "ref" => %{"name" => "Solo Harbour Fund"}
               },
               &1
             )
           )

    assert journal_mark() == mark
  end

  # User story (the closing act's mutation re-run, E25 S4, F70):
  # As the agent adopting the source's ISIN in a security merge,
  # I want a date of the ISIN change outside the range every writer stores
  # refused by name, like a malformed one,
  # so that the former ISIN never lands with a date the database would not
  # hold faithfully.
  #
  # Acceptance criteria:
  # - An isin_changed_on well-formed but past the last storable year, or
  #   before the first, answers 422 on isin_changed_on with the range, and
  #   writes nothing.
  test "an isin_changed_on outside the storable range answers 422 naming it", ctx do
    ctx = world!(ctx)
    preview = preview!(ctx)
    mark = journal_mark()

    for date <- ["3000-01-01", "1899-12-31"] do
      assert %{"errors" => %{"isin_changed_on" => [message]}} =
               ctx.conn
               |> post("/api/v1/securities/#{ctx.source.id}/merge", %{
                 target_id: ctx.target.id,
                 plan_digest: preview["plan_digest"],
                 collapse_key_equal: false,
                 identity_choice: "adopt_source_isin",
                 isin_changed_on: date
               })
               |> json_response(422)

      assert message == BoundedDate.message(), date
    end

    assert journal_mark() == mark
    assert Catalog.get_security(ctx.source.id)
  end

  # User story (closing act, CR-2):
  # As the agent merging a duplicate whose ISIN fails its check digit,
  # I want the preview and the apply to refuse by name,
  # so that I correct the ISIN first instead of confirming a merge the
  # catalog would refuse after the fact (E25 G23).
  #
  # Acceptance criteria:
  # - GET merge_preview and POST merge answer 409 invalid_source_isin, the
  #   detail naming the security by its id and the ISIN by its kind, the
  #   stored value in errors.source_isin (H11), and journal nothing.
  test "a source ISIN that fails its check digit answers 409 invalid_source_isin", ctx do
    {:ok, _} =
      Portfolixir.Repo.transaction(fn ->
        Portfolixir.Repo.query!(
          "SELECT set_config('portfolixir.journal_actor', 'owner_ui', true)"
        )

        Portfolixir.Repo.query!("UPDATE securities SET isin = 'XS0000054560' WHERE id = $1", [
          ctx.source.id
        ])
      end)

    mark = journal_mark()

    assert %{"errors" => errors} =
             ctx.conn
             |> get(
               "/api/v1/securities/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}"
             )
             |> json_response(409)

    assert errors["code"] == "invalid_source_isin"
    assert errors["detail"] =~ "security ##{ctx.source.id}'s stored ISIN fails its check digit"
    refute errors["detail"] =~ "XS0000054560"
    assert errors["source_isin"] == "XS0000054560"

    assert %{"errors" => %{"code" => "invalid_source_isin"}} =
             ctx.conn
             |> post("/api/v1/securities/#{ctx.source.id}/merge", %{
               target_id: ctx.target.id,
               plan_digest: "sha256:whatever",
               identity_choice: "keep_target_isin"
             })
             |> json_response(409)

    assert journal_mark() == mark
  end

  # User story:
  # As the agent holding an id from before a merge,
  # I want a read of a merged-away security, cash account or depot to answer
  # which row it lives on now, following later merges to the live end,
  # so that I can follow the history instead of losing it.
  #
  # Acceptance criteria:
  # - GET /api/v1/cash_accounts/:id and /securities_accounts/:id of a
  #   merged-away row answer 404 with errors.merged_into {kind, id}.
  # - A security merged into one that was merged again names the last one.
  # - An id no merge names answers the plain 404.
  test "a merged-away id answers 404 with merged_into, following the chain", ctx do
    cash_2 = cash!(ctx.portfolio, "Broker cash 2")

    {:ok, cash_preview} = Lifecycle.preview_cash_merge(cash_2.id, ctx.cash.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(Actor.owner_ui(), cash_2.id, ctx.cash.id, %{
        plan_digest: cash_preview.plan_digest
      })

    assert %{"errors" => %{"merged_into" => %{"kind" => "cash_account", "id" => cash_id}}} =
             ctx.conn |> get("/api/v1/cash_accounts/#{cash_2.id}") |> json_response(404)

    assert cash_id == ctx.cash.id

    depot_2 = depot!(ctx.portfolio, ctx.cash, "Depot 2")
    {:ok, depot_preview} = Lifecycle.preview_depot_merge(depot_2.id, ctx.depot.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_depot(Actor.owner_ui(), depot_2.id, ctx.depot.id, %{
        plan_digest: depot_preview.plan_digest
      })

    assert %{
             "errors" => %{"merged_into" => %{"kind" => "securities_account", "id" => depot_id}}
           } = ctx.conn |> get("/api/v1/securities_accounts/#{depot_2.id}") |> json_response(404)

    assert depot_id == ctx.depot.id

    # Each created when the one before is gone: two live securities of one
    # name would leave that name ambiguous, which the merge refuses (§9).
    first = security!(%{name: "Chain Fund"})
    second = security!(%{name: "Chain Fund"})
    merge_security!(first, second)
    last = security!(%{name: "Chain Fund"})
    merge_security!(second, last)

    assert %{"errors" => %{"merged_into" => %{"kind" => "security", "id" => live}}} =
             ctx.conn |> get("/api/v1/securities/#{first.id}") |> json_response(404)

    assert live == last.id

    assert %{"errors" => errors} =
             ctx.conn |> get("/api/v1/securities/999999999") |> json_response(404)

    refute Map.has_key?(errors, "merged_into")
  end

  # --- world ------------------------------------------------------------------

  # User story:
  # As the agent showing the operator what a merge does to the splits,
  # I want the preview to list the splits it collapses and the splits it
  # moves, and each split whose combined rounding differs, as strings,
  # so that the operator sees every rescaled position before choosing.
  #
  # Acceptance criteria:
  # - A same-day, same-ratio split of both in one portfolio is listed as
  #   collapsed, with both ids, the date and the ratio; the rounding it
  #   leaves (0.666667 combined, 0.666666 apart) is listed per depot, as
  #   strings.
  # - A split of the source alone, in a portfolio the target has no
  #   bookings in and before the target's first booking, is listed as
  #   moved.
  test "the preview lists collapsed and moved splits and their rounding, as strings", ctx do
    buy!(ctx, ctx.target, "1", "10.00", ~D[2025-01-10])
    buy!(ctx, ctx.source, "1", "10.00", ~D[2025-01-12])
    t_split = split!(ctx.portfolio, ctx.target, ~D[2025-03-01], {1, 3})
    s_split = split!(ctx.portfolio, ctx.source, ~D[2025-03-01], {1, 3})

    {:ok, second} =
      Portfolios.create_portfolio(Actor.owner_ui(), %{name: "Second", base_currency_code: "EUR"})

    second_cash = cash!(second, "Second cash")
    second_depot = depot!(second, second_cash, "Depot 2")

    buy!(
      %{ctx | portfolio: second, depot: second_depot, cash: second_cash},
      ctx.source,
      "3",
      "10.00",
      ~D[2025-01-03]
    )

    # Before the target's first booking, so the merged split events rebase
    # none of its history (ADR-0028 §1).
    moved = split!(second, ctx.source, ~D[2025-01-05], {2, 1})

    preview = preview!(ctx)

    assert preview["splits"]["collapsed"] == [
             %{
               "source_transaction_id" => s_split.id,
               "target_transaction_id" => t_split.id,
               "portfolio_id" => ctx.portfolio.id,
               "date" => "2025-03-01",
               "ratio" => %{"numerator" => 1, "denominator" => 3}
             }
           ]

    assert preview["splits"]["moved"] == [
             %{
               "id" => moved.id,
               "portfolio_id" => second.id,
               "date" => "2025-01-05",
               "ratio" => %{"numerator" => 2, "denominator" => 1}
             }
           ]

    assert [
             %{
               "portfolio_id" => portfolio_id,
               "securities_account_id" => depot_id,
               "date" => "2025-03-01",
               "split_transaction_id" => split_id,
               "combined" => "0.666667",
               "separate_sum" => "0.666666",
               "difference" => "0.000001"
             }
           ] = preview["outcome_by_collapse_key_equal"]["false"]["rounding_differences"]

    assert {portfolio_id, depot_id, split_id} == {ctx.portfolio.id, ctx.depot.id, t_split.id}
  end

  # The target holds 12 (bought 10 and 2); the source holds 5 (a buy of 3
  # and the same buy of 2 on the same day as the target's, the key-equal
  # pair). Each has a quote on 2025-03-03 (the source's typed by hand); the
  # source also has one on 2025-03-04, a Region assignment, a position
  # target in the active plan and an earnings date.
  defp world!(ctx) do
    # A buy fee, so the FIFO restatement's open cost carries the fee path
    # (K11).
    buy!(ctx, ctx.target, "10", "50.00", ~D[2025-01-10], fees: "4.95")
    buy!(ctx, ctx.target, "2", "50.00", ~D[2025-02-01])
    buy = buy!(ctx, ctx.source, "3", "50.00", ~D[2025-01-20])
    buy!(ctx, ctx.source, "2", "50.00", ~D[2025-02-01])

    {:ok, _} =
      Quotes.upsert_many(ctx.target.id, [%{date: ~D[2025-03-03], close: "50.00", source: "auto"}])

    {:ok, _} =
      Catalog.upsert_quotes(Actor.owner_ui(), ctx.source.id, [
        %{"date" => "2025-03-03", "close" => "48.50"}
      ])

    {:ok, _} =
      Quotes.upsert_many(ctx.source.id, [%{date: ~D[2025-03-04], close: "49.00", source: "auto"}])

    {:ok, region} = Classifications.create_classification(Actor.owner_ui(), %{name: "Region"})

    {:ok, europe} =
      Classifications.create_category(Actor.owner_ui(), %{
        classification_id: region.id,
        name: "Europe"
      })

    {:ok, _} =
      Classifications.assign_security(Actor.owner_ui(), ctx.source.id, region.id, europe.id)

    {:ok, _} =
      Targets.set_targets(Actor.owner_ui(), ctx.portfolio.id, region.id, [
        %{category_id: europe.id, security_id: ctx.source.id, target_weight: "0.2"}
      ])

    {:ok, _} =
      Events.create_event(Actor.owner_ui(), %{
        security_id: ctx.source.id,
        kind: "earnings",
        date: ~D[2026-10-30],
        timing: "exact",
        source_quality: "primary"
      })

    Map.put(ctx, :buy, buy)
  end

  defp preview!(ctx) do
    ctx.conn
    |> get("/api/v1/securities/#{ctx.source.id}/merge_preview?target_id=#{ctx.target.id}")
    |> json_response(200)
    |> Map.fetch!("data")
  end

  # The realized gains the app reads: the total and each close year's.
  defp realized_gains do
    read = api_data("/api/v1/realized_gains")
    years = for year <- read["annual"], do: {year["year"], plain(year["total"])}
    {plain(read["summary"]["realized_total"]), years}
  end

  defp plain(amount),
    do: amount |> Decimal.new() |> Decimal.normalize() |> Decimal.to_string(:normal)

  defp merge_security!(source, target) do
    {:ok, preview} = Lifecycle.preview_security_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_security(Actor.owner_ui(), source.id, target.id, %{
        plan_digest: preview.plan_digest
      })
  end

  defp cash!(portfolio, name) do
    {:ok, cash} =
      Portfolios.create_cash_account(Actor.owner_ui(), %{
        portfolio_id: portfolio.id,
        name: name,
        currency_code: "EUR"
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

  defp security!(attrs) do
    {:ok, security} =
      Catalog.create_security(
        Actor.owner_ui(),
        Map.merge(%{currency_code: "EUR", asset_class: "etf"}, attrs)
      )

    security
  end

  defp buy!(ctx, security, quantity, price, date, opts \\ []) do
    {:ok, tx} =
      Ledger.create_transaction(Actor.owner_ui(), %{
        portfolio_id: ctx.portfolio.id,
        securities_account_id: ctx.depot.id,
        cash_account_id: ctx.cash.id,
        security_id: security.id,
        type: "buy",
        date: date,
        quantity: quantity,
        price: price,
        fees: Keyword.get(opts, :fees, "0"),
        currency_code: "EUR"
      })

    tx
  end

  defp split!(portfolio, security, date, {numerator, denominator}) do
    {:ok, tx} =
      Ledger.create_transaction(
        Actor.owner_ui(),
        %{
          portfolio_id: portfolio.id,
          security_id: security.id,
          type: "split",
          date: date,
          currency_code: security.currency_code,
          split_ratio_numerator: numerator,
          split_ratio_denominator: denominator
        },
        split_flow: true
      )

    tx
  end
end
