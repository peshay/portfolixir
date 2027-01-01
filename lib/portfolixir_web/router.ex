defmodule PortfolixirWeb.Router do
  use PortfolixirWeb, :router

  # The static half of the browser Content-Security-Policy (#382): the text
  # Sobelow reads, and the fail-closed header a page would carry if the
  # nonce plug below were ever dropped — its inline boot scripts blocked,
  # never a foreign script admitted. PortfolixirWeb.ContentSecurityPolicy
  # replaces it per request with the same text plus the nonce and the
  # socket origin.
  #
  # Cross-Origin-Resource-Policy (E25 S7, F07): a page, a stored logo — the
  # route behind the UI login, whose files name the companies the operator
  # holds — and every other browser response is readable by this origin only,
  # so another site open in the same browser can neither embed nor probe them.
  @secure_headers %{
    "content-security-policy" => PortfolixirWeb.ContentSecurityPolicy.static_policy(),
    "cross-origin-resource-policy" => "same-origin"
  }

  # The Content-Security-Policy is set per request, with a nonce, by
  # PortfolixirWeb.ContentSecurityPolicy after put_secure_browser_headers.
  # sobelow 0.16 reads the static map alone and cannot evaluate its
  # static_policy/0 call, so it reports no CSP. content_security_policy_test.exs
  # pins the header on both pipelines' pages (#382, #1006).
  # sobelow_skip ["Config.CSP"]
  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_cookies)
    plug(PortfolixirWeb.Locale)
    plug(PortfolixirWeb.ViewScope)
    plug(PortfolixirWeb.BenchmarkScope)
    plug(PortfolixirWeb.RailScope)
    # Sprint 26 P1 (I22): the privacy mode, per browser; a `?privacy=` choice
    # is remembered and answered with a redirect without it.
    plug(PortfolixirWeb.PrivacyMode)
    plug(:put_root_layout, html: {PortfolixirWeb.LayoutView, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers, @secure_headers)
    plug(PortfolixirWeb.ContentSecurityPolicy)
    # Optional UI login (ADR-0045 §1, #764): a no-op until a password is set.
    plug(PortfolixirWeb.RequireUiAuth)
  end

  # The login and logout routes: the browser pipeline without the login gate.
  # sobelow_skip ["Config.CSP"]
  pipeline :browser_open do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_cookies)
    plug(PortfolixirWeb.Locale)
    plug(:put_root_layout, html: {PortfolixirWeb.LayoutView, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers, @secure_headers)
    plug(PortfolixirWeb.ContentSecurityPolicy)
  end

  pipeline :api do
    plug(:accepts, ["json"])
  end

  pipeline :api_auth do
    plug(:accepts, ["json"])
    plug(PortfolixirWeb.ApiAuthPlug)
    # #840: an id past the bigint range is refused here, for every route.
    plug(PortfolixirWeb.Api.V1.IdRangeGuard)
    # #1291 (ADR-0003, amended): a write refuses a JSON number in a money,
    # quantity, price, fee, tax or rate field, for every route.
    plug(PortfolixirWeb.Api.V1.DecimalStringGuard)
    # N-07: a DELETE answers 422 for a query or body key its route does not
    # declare (`metadata: %{delete_takes: [...]}`), for every route.
    plug(PortfolixirWeb.Api.V1.DeleteParamsGuard)
    # ADR-0054, amendment of 2027-01-01: basis=short on every read that states
    # how its figures are computed.
    plug(PortfolixirWeb.Api.V1.BasisParam)
  end

  scope "/", PortfolixirWeb do
    pipe_through(:browser)

    # The privacy mode rides in the LiveView's signed session, so the
    # connected mount renders masked as the first render did (Sprint 26 P1).
    live_session :browser,
      session: {PortfolixirWeb.PrivacyMode, :live_session, []},
      on_mount: [
        PortfolixirWeb.HeapCap,
        PortfolixirWeb.LiveUiAuth,
        PortfolixirWeb.LiveIdRange,
        PortfolixirWeb.LiveEventGuard,
        PortfolixirWeb.LiveLocale,
        PortfolixirWeb.PrivacyMode,
        PortfolixirWeb.LiveViewScope,
        PortfolixirWeb.LiveBenchmarkScope,
        # Sprint 31 D7: the menu's dashboards, read once per mount.
        PortfolixirWeb.LiveMenu
      ] do
      live("/", DashboardLive, :index)
      # Sprint 31 D3 (ADR-0062 §3, §12): a stored dashboard by its id;
      # `/dashboards` opens the first, as `/` does.
      live("/dashboards", DashboardLive, :index)
      # Sprint 31 D7 (planning board 01 ③): „Neues Dashboard“, before the
      # id route it would otherwise match.
      live("/dashboards/new", NewDashboardLive)
      live("/dashboards/:id", DashboardLive, :show)
      # Sprint 31 D7 (ADR-0062 §1, planning board 01 ②): „Alle Widgets“.
      live("/widgets", WidgetsLive)
      live("/securities", SecuritiesLive)
      live("/securities/:id", SecuritiesLive)
      # --- S28 N7 begin ---
      # ADR-0056 §10 (board ux-design-2026-11-08-sprint28/01, variant A): the
      # page „Nachrichten“, the operator's view of the news reads.
      live("/news", NewsLive)
      # --- S28 N7 end ---
      live("/portfolios", PortfolioAccountsLive)
      live("/transactions", TransactionManagementLive)
      live("/snapshots", SnapshotsLive)
      live("/tax", TaxLive)
      live("/risk", RiskLive)
      # Sprint 26 V2 (ADR-0055 §4; board ux-design-2026-11-06-sprint26-f1, pick A).
      live("/predictions", PredictionsLive)
      live("/imports", ImportsLive)
      live("/buckets", BucketsLive)
      live("/classifications", ClassificationsLive, :index)
      live("/classifications/new", ClassificationsLive, :new)
      live("/classifications/:id", ClassificationsLive, :show)
      # Sprint 23 V3 (U2): the audit journal's page, beside GET /api/v1/journal.
      live("/journal", JournalLive)
    end
  end

  scope "/", PortfolixirWeb do
    pipe_through(:browser)

    # The address of a page a dashboard took the place of leads on (ADR-0062's
    # second amendment of 2027-01-01, point 5).
    get("/portfolio", RedirectController, :wealth)
    get("/cashflow", RedirectController, :cashflow)
    get("/income", RedirectController, :income)

    # Stored logos, behind the UI login like the pages that show them (#764).
    get("/security_logos/:file", LogoFileController, :show)

    # Sprint 24 P2: the sidebar rail's toggle remembers its state here
    # (PortfolixirWeb.RailScope writes the cookie; the answer is a 204).
    get("/preferences/rail", PreferenceController, :rail)
  end

  scope "/", PortfolixirWeb do
    pipe_through(:browser_open)

    get("/login", SessionController, :new)
    post("/login", SessionController, :create)
    get("/logout", SessionController, :confirm_logout)
    post("/logout", SessionController, :delete)
  end

  scope "/", PortfolixirWeb do
    pipe_through(:api)

    get("/health", HealthController, :show)
  end

  scope "/api/v1", PortfolixirWeb.Api.V1 do
    pipe_through(:api_auth)

    get("/journal", JournalController, :index)

    # ADR-0050 §12: the merge records, the audit read of a destructive write
    # (the operator's list is the Merges section of Accounts & depots).
    get("/merges", MergeController, :index)

    # The contract-version read (ADR-0044 §8): what this surface offers and
    # when it last changed, pollable with ?since=.
    get("/contract", ContractController, :show)

    # --- Sprint 28 V1 begin ---
    # FR-55: the version this instance was built from, read at compile time.
    get("/version", VersionController, :show)
    # --- Sprint 28 V1 end ---

    get("/securities/search", SecuritySearchController, :index)
    get("/securities", SecurityController, :index)
    post("/securities", SecurityController, :create)
    get("/securities/:id", SecurityController, :show)
    patch("/securities/:id", SecurityController, :update)
    delete("/securities/:id", SecurityController, :delete)
    # ADR-0050 §9, §10: the merge of a security into another — a read that
    # previews it, and the apply under the preview's digest and choices.
    get("/securities/:id/merge_preview", MergeController, :security_preview)
    post("/securities/:id/merge", MergeController, :security_merge)

    # ISIN-change aliases (ADR-0029 §3): record a corporate-action ISIN change
    # and correct recorded aliases; imports keep matching via former ISINs.
    post("/securities/:security_id/isin-change", IsinChangeController, :create)

    delete(
      "/securities/:security_id/identifier_aliases/:id",
      IsinChangeController,
      :delete_alias
    )

    get("/securities/:security_id/logo", LogoController, :show)
    put("/securities/:security_id/logo", LogoController, :update)
    delete("/securities/:security_id/logo", LogoController, :delete)
    post("/securities/:security_id/logo/discover", LogoController, :discover)

    get("/securities/:security_id/quotes", QuoteController, :index)
    # Sprint 17 V2 (T-9): which stored quotes are manual, the read the
    # release stands on (the Quotes tab's "Release…" and the agent's).
    get("/securities/:security_id/quotes/manual", QuoteController, :manual)
    put("/securities/:security_id/quotes", QuoteController, :upsert)
    # E25 S6, T-9: a journaled release of manual rows back to provider data.
    post("/securities/:security_id/quotes/release", QuoteController, :release)
    post("/securities/:security_id/sync_quotes", QuoteController, :sync)

    get("/securities/:security_id/trades", TradeController, :index)

    # The per-security derived metrics (FR-39, ADR-0047 §9): level (a) of the
    # scope ladder — moving averages, volatility, drawdown, momentum and the
    # distance to the 52-week extremes over the security's own close series.
    get("/securities/:security_id/metrics", SecurityMetricsController, :show)

    # The position dossier (FR-49, Sprint 24 plan D-2): one read-only call per
    # security, each part built by the function its own read uses.
    get("/securities/:id/dossier", SecurityDossierController, :show)

    # --- S29 H6 begin ---
    # The halving cycles read (FR-58, ADR-0060 §11): the windows, tops, lows,
    # intervals and the analog band, not a forecast; include=aligned only.
    get("/securities/:security_id/cycles", SecurityCyclesController, :show)

    # The registered block chains and their source's health (ADR-0059 §8,
    # §11), and the on-demand run, once per 10 minutes per chain.
    get("/chains", ChainController, :index)
    post("/chains/:chain/refresh", ChainController, :refresh)
    # --- S29 H6 end ---

    # The security research log (ADR-0044): append, and the four reads of §7.
    # Deliberately no PATCH and no DELETE — entries never vanish (§3); a
    # retraction is appended.
    get("/securities/:security_id/notes", NoteController, :index)
    post("/securities/:security_id/notes", NoteController, :create)
    get("/notes/unreviewed", NoteController, :unreviewed)
    get("/notes/uncorroborated", NoteController, :uncorroborated)
    get("/notes/expiring", NoteController, :expiring)

    # Predictions (ADR-0055 §5): permanent calls, resolved and scored at
    # read. Deliberately no PATCH and no DELETE: a prediction is never
    # edited, withdrawn or deleted (§2). The calibration read comes before
    # the id route it would otherwise match.
    post("/predictions", PredictionController, :create)
    get("/predictions", PredictionController, :index)
    get("/predictions/calibration", PredictionController, :calibration)
    get("/predictions/:id", PredictionController, :show)

    # Security events (FR-44, ADR-0048 §5): a dated calendar fact that books
    # nothing, tracked for the WHOLE CATALOG rather than the holdings. The
    # four reads are the acceptance criteria; held_only= narrows and is never
    # the default.
    get("/securities/:security_id/events", SecurityEventController, :index)
    post("/securities/:security_id/events", SecurityEventController, :create)
    patch("/security_events/:id", SecurityEventController, :update)
    delete("/security_events/:id", SecurityEventController, :delete)
    get("/events/upcoming", SecurityEventController, :upcoming)
    get("/events/unconfirmed", SecurityEventController, :unconfirmed)
    get("/events/stale", SecurityEventController, :stale)

    get("/holdings/by_security", HoldingsBySecurityController, :index)
    get("/realized_gains", RealizedGainsController, :index)
    get("/income", IncomeController, :every_portfolio)
    get("/external_flows", ExternalFlowsController, :index)
    get("/costs", CostsController, :index)
    # I18 modes 1 and 2 (Sprint 25 plan D-3): what each sale missed, per
    # sale booking over four spans, with ADR-0046's optional benchmark=.
    get("/sales/hindsight", SaleHindsightController, :index)
    get("/holdings/negative", NegativeHoldingsController, :index)

    # Read-only reconcile of a user-supplied external position list against
    # the ledger (ADR-0029 §6, FR-35): body-only input, nothing persisted.
    post("/holdings/reconcile", HoldingsReconcileController, :create)

    get("/portfolios", PortfolioController, :index)
    post("/portfolios", PortfolioController, :create)
    patch("/portfolios/:portfolio_id", PortfolioController, :update)
    get("/portfolios/:portfolio_id/holdings", HoldingController, :index)
    get("/portfolios/:portfolio_id/valuation", ValuationController, :index)
    get("/portfolios/:portfolio_id/performance", PerformanceController, :index)
    get("/portfolios/:portfolio_id/performance/benchmark", BenchmarkController, :index)
    # FR-41 (ADR-0051 §6): which position made how much of a period's result,
    # in the performance family's two forms.
    get("/portfolios/:portfolio_id/performance/contribution", ContributionController, :index)
    # I23, FR-53 (Sprint 27 S2): the stacked value chart's bands, in the
    # performance family's three forms.
    get("/portfolios/:portfolio_id/performance/bands", BandsController, :index)
    # ADR-0063 §2 (Sprint 45 H2): what was bought and sold per month, in the
    # performance family's three forms.
    get("/portfolios/:portfolio_id/trading_activity", TradingActivityController, :index)
    get("/portfolios/:portfolio_id/income", IncomeController, :index)
    get("/portfolios/:portfolio_id/allocation", AllocationController, :index)

    get(
      "/portfolios/:portfolio_id/category-results",
      CategoryResultController,
      :index
    )

    get("/portfolios/:portfolio_id/risk", RiskController, :index)

    # Policy rules (FR-43, ADR-0049 §8, §9): the operator's caps, floors and
    # bands as versioned objects. An edit is a new version; a version that has
    # been in force is never changed or deleted.
    get("/portfolios/:portfolio_id/policy_rules", PolicyRuleController, :index)
    post("/portfolios/:portfolio_id/policy_rules", PolicyRuleController, :create)
    get("/policy_rules/:id", PolicyRuleController, :show)
    # The rename (#872, D-6): the name is a label outside the versioning.
    patch("/policy_rules/:id", PolicyRuleController, :rename)
    post("/policy_rules/:id/versions", PolicyRuleController, :add_version)
    post("/policy_rules/:id/retire", PolicyRuleController, :retire)
    delete("/policy_rules/:id", PolicyRuleController, :delete)

    # The findings read (ADR-0049 §5): the rules in force today, evaluated at
    # read over the figures the product already serves. status=breached is
    # the retrievable alarm list — a pull; nothing is pushed (B3.7).
    get("/portfolios/:portfolio_id/policy_findings", PolicyFindingController, :index)
    get("/portfolios/:portfolio_id/targets", TargetController, :index)
    put("/portfolios/:portfolio_id/targets", TargetController, :set)

    delete("/portfolios/:portfolio_id/targets/:category_id", TargetController, :delete,
      metadata: %{delete_takes: ~w(view plan_id)}
    )

    get("/portfolios/:portfolio_id/position_targets", TargetController, :index_positions)

    delete(
      "/portfolios/:portfolio_id/position_targets/:category_id/:security_id",
      TargetController,
      :delete_position,
      metadata: %{delete_takes: ~w(view plan_id)}
    )

    get("/portfolios/:portfolio_id/cash_target", TargetController, :show_cash_target)
    put("/portfolios/:portfolio_id/cash_target", TargetController, :set_cash_target)

    # Plan versions (ADR-0027): named SOLL plan versions per scope.
    get("/portfolios/:portfolio_id/plans", PlanController, :index)
    post("/plans/:id/duplicate", PlanController, :duplicate)
    post("/plans/:id/activate", PlanController, :activate)
    patch("/plans/:id", PlanController, :rename)
    delete("/plans/:id", PlanController, :delete)

    # Depot snapshots + counterfactual comparison (ADR-0027).
    get("/snapshots", SnapshotController, :index)
    post("/snapshots", SnapshotController, :create)
    delete("/snapshots/:id", SnapshotController, :delete)

    get(
      "/portfolios/:portfolio_id/snapshots/:id/comparison",
      SnapshotController,
      :comparison
    )

    # Recorded tax-statement snapshots and their configuration (ADR-0031).
    # The pots are transcribed, never derived — see TaxSnapshotController.
    get("/tax/parameters", TaxConfigurationController, :index_parameters)
    put("/tax/parameters", TaxConfigurationController, :upsert_parameters)
    get("/tax/profiles", TaxConfigurationController, :index_profiles)
    post("/tax/profiles", TaxConfigurationController, :create_profile)
    patch("/tax/profiles/:id", TaxConfigurationController, :update_profile)
    delete("/tax/profiles/:id", TaxConfigurationController, :delete_profile)
    get("/tax/allowance_orders", TaxConfigurationController, :index_allowance_orders)
    put("/tax/allowance_orders", TaxConfigurationController, :put_allowance_order)
    delete("/tax/allowance_orders/:id", TaxConfigurationController, :delete_allowance_order)
    get("/tax/statement_snapshots", TaxSnapshotController, :index)
    post("/tax/statement_snapshots", TaxSnapshotController, :create)
    get("/tax/trim_budget", TaxSnapshotController, :trim_budget)
    get("/tax/statement_snapshots/:id", TaxSnapshotController, :show)
    patch("/tax/statement_snapshots/:id", TaxSnapshotController, :update)
    delete("/tax/statement_snapshots/:id", TaxSnapshotController, :delete)

    get("/exchange_rates", ExchangeRateController, :index)
    post("/exchange_rates/sync", ExchangeRateController, :sync)

    get("/classifications", ClassificationController, :index)
    post("/classifications", ClassificationController, :create)
    patch("/classifications/:id", ClassificationController, :update)

    delete("/classifications/:id", ClassificationController, :delete,
      metadata: %{delete_takes: ~w(dry_run)}
    )

    put("/classifications/:classification_id/assignments", ClassificationController, :assign)

    put(
      "/classifications/:classification_id/assignments/bulk",
      ClassificationController,
      :assign_bulk
    )

    post(
      "/classifications/:classification_id/categories",
      ClassificationController,
      :create_category
    )

    patch(
      "/classifications/:classification_id/categories/:id",
      ClassificationController,
      :update_category
    )

    delete(
      "/classifications/:classification_id/categories/:id",
      ClassificationController,
      :delete_category,
      metadata: %{delete_takes: ~w(dry_run)}
    )

    delete(
      "/classifications/:classification_id/assignments/:security_id",
      ClassificationController,
      :unassign
    )

    get("/cash_accounts", CashAccountController, :index)
    post("/cash_accounts", CashAccountController, :create)
    get("/cash_accounts/:id", CashAccountController, :show)
    patch("/cash_accounts/:id", CashAccountController, :update)
    post("/cash_accounts/:id/balance", CashAccountController, :set_balance)
    delete("/cash_accounts/:id", CashAccountController, :delete)

    delete("/cash_accounts/:id/former_names", CashAccountController, :remove_former_name,
      metadata: %{delete_takes: ~w(name)}
    )

    # ADR-0050 §7, §10: the merge of a cash account into another — a read
    # that previews it, and the apply under the preview's digest.
    get("/cash_accounts/:id/merge_preview", MergeController, :cash_account_preview)
    post("/cash_accounts/:id/merge", MergeController, :cash_account_merge)

    get("/securities_accounts", SecuritiesAccountController, :index)
    post("/securities_accounts", SecuritiesAccountController, :create)
    get("/securities_accounts/:id", SecuritiesAccountController, :show)
    patch("/securities_accounts/:id", SecuritiesAccountController, :update)
    delete("/securities_accounts/:id", SecuritiesAccountController, :delete)

    delete(
      "/securities_accounts/:id/former_names",
      SecuritiesAccountController,
      :remove_former_name,
      metadata: %{delete_takes: ~w(name)}
    )

    # ADR-0050 §7, §10: the merge of a depot into another — a read that
    # previews it, and the apply under the preview's digest.
    get("/securities_accounts/:id/merge_preview", MergeController, :securities_account_preview)
    post("/securities_accounts/:id/merge", MergeController, :securities_account_merge)

    get("/buckets", BucketController, :index)
    post("/buckets", BucketController, :create)
    get("/buckets/:id", BucketController, :show)
    patch("/buckets/:id", BucketController, :update)
    delete("/buckets/:id", BucketController, :delete)

    get("/views", ViewController, :index)
    post("/views", ViewController, :create)
    get("/views/:id", ViewController, :show)
    patch("/views/:id", ViewController, :update)
    delete("/views/:id", ViewController, :delete, metadata: %{delete_takes: ~w(dry_run)})
    put("/views/:id/buckets", ViewController, :set_buckets)
    get("/views/:view_id/valuation", ViewValuationController, :show)
    # #1007 (D-5): the total across every portfolio, the view read with no view.
    get("/valuation", ViewValuationController, :total)
    get("/views/:view_id/performance", ViewPerformanceController, :show)
    get("/views/:view_id/performance/benchmark", ViewBenchmarkController, :show)
    get("/views/:view_id/performance/contribution", ViewContributionController, :show)
    get("/views/:view_id/performance/bands", ViewBandsController, :show)
    # #1056 (Sprint 19 plan D-7): the performance family with no view, every
    # account in EUR, beside the view-less valuation.
    get("/performance", ViewPerformanceController, :total)
    get("/performance/benchmark", ViewBenchmarkController, :total)
    get("/performance/contribution", ViewContributionController, :total)
    get("/performance/bands", ViewBandsController, :total)
    get("/views/:view_id/trading_activity", TradingActivityController, :show)
    get("/trading_activity", TradingActivityController, :total)
    # --- S30 T2 begin ---
    # ADR-0061 §9 (Sprint 30, T2): the tops and flops per calendar window, a
    # view's and everything's; closed (an unknown parameter answers 422).
    get("/views/:view_id/movers", MoversController, :show)
    get("/movers", MoversController, :total)
    # --- S30 T2 end ---
    # #901 (ADR-0051 §6): the category result's view form, beside the
    # portfolio read's view= narrowing.
    get("/views/:view_id/category-results", CategoryResultController, :show)
    # #1091 (the read half): every portfolio, in EUR, the classification
    # screen's roll-up.
    get("/category-results", CategoryResultController, :total)

    # --- Sprint 27 N8 begin ---
    # ADR-0056 §9, B1 (Sprint 27, N8): the news layer's upkeep writes — a
    # feed registered, changed or removed, and a source rated by hand.
    put("/news/feeds", NewsUpkeepController, :put_feed)
    delete("/news/feeds/:id", NewsUpkeepController, :delete_feed)
    put("/news/sources", NewsUpkeepController, :put_source)
    # --- Sprint 27 N8 end ---
    # --- Sprint 27 N7 begin ---
    # ADR-0056 §9, §11 (Sprint 27, N7): the news layer's reads — a scope's
    # stories, a story's items and the remainder, one story or item, the
    # health and the digest. Compact by §9's rule; closed (an unknown
    # parameter answers 422).
    get("/news/stories", NewsReadController, :index)
    get("/news/stories/:id", NewsReadController, :show_story)
    get("/news/items/:id", NewsReadController, :show_item)
    get("/news/health", NewsReadController, :health)
    get("/news/digest", NewsReadController, :digest)
    # --- Sprint 27 N7 end ---
    # --- S28 N7 begin ---
    # ADR-0056 §10 and the coverage rule (Sprint 28, N7): the registered
    # feeds and the rated sources the news page's Feeds and Quellen tabs
    # show, as one paged read.
    get("/news/registry", NewsReadController, :registry)
    # --- S28 N7 end ---
    # --- S28 N1 begin ---
    # ADR-0056 §7 (Sprint 28, N1): the labeller's write — one label per
    # story, model and prompt version, closed and journaled — and its read,
    # the stories without a label of a prompt version.
    put("/news/labels", NewsLabelController, :put_label)
    get("/news/unlabeled", NewsLabelController, :unlabeled)
    # --- S28 N1 end ---
    # --- S28 N2 begin ---
    # --- S28 N2 end ---
    # --- S28 N3 begin ---
    # --- S28 N3 end ---
    # --- S28 N4 begin ---
    # ADR-0056 §9 (Sprint 28, N4): news.assign, an aggregator item assigned
    # by hand or given back to the matcher, closed and journaled.
    put("/news/items/:id/assignment", NewsUpkeepController, :assign_item)
    # --- S28 N4 end ---
    # --- S28 N5 begin ---
    # --- S28 N5 end ---
    # --- S28 N6 begin ---
    # --- S28 N6 end ---

    get("/settings/default_view", SettingsController, :show_default_view)
    put("/settings/default_view", SettingsController, :set_default_view)
    # --- S29 C1 begin ---
    # ADR-0058 §1, §9 (Sprint 29, C1): the crash benchmark, the security
    # whose closes the crash rule reads; set or cleared, journaled.
    put("/settings/crash_benchmark", SettingsController, :set_crash_benchmark)
    # --- S29 C1 end ---
    # --- S29 C5 begin ---
    # ADR-0058 §9 (Sprint 29, C5): the crash windows — the detected ones
    # with their names, the manual ones and the names that lost their
    # window; a window's lists; a name or a manual window written, made
    # and deleted, journaled. A key is d:<benchmark>:<start> or m:<id>.
    get("/crashes", CrashController, :index)
    post("/crashes", CrashController, :create)
    get("/crashes/comparison", CrashController, :comparison)
    get("/crashes/:key/rankings", CrashController, :rankings)
    put("/crashes/:key", CrashController, :update)
    delete("/crashes/:key", CrashController, :delete)
    # --- S29 C5 end ---

    # --- S31 D2 begin ---
    # ADR-0062 §8 (Sprint 31, D2): the widget catalogue, and the dashboards
    # composed from it — the stored ones and the templates, a template read
    # as template:<key>; the writes journaled, a replace with lock_version,
    # a delete with dry_run.
    get("/widgets", DashboardController, :widgets)
    get("/dashboards", DashboardController, :index)
    post("/dashboards", DashboardController, :create)
    get("/dashboards/:id", DashboardController, :show)
    put("/dashboards/:id", DashboardController, :replace)
    patch("/dashboards/:id", DashboardController, :update)

    delete("/dashboards/:id", DashboardController, :delete,
      metadata: %{delete_takes: ~w(dry_run)}
    )

    # --- S31 D2 end ---

    # --- S32 T2 begin ---
    # ADR-0062's amendment of 2026-11-25, point 6 (Sprint 32, T2): the
    # operator's own periods, journaled, a replace with lock_version.
    # T3: the quick choice, before the keyed routes.
    get("/periods/quick", PeriodController, :quick)
    put("/periods/quick", PeriodController, :put_quick)
    get("/periods", PeriodController, :index)
    post("/periods", PeriodController, :create)
    put("/periods/:id", PeriodController, :replace)
    delete("/periods/:id", PeriodController, :delete)
    # --- S32 T2 end ---

    put("/securities_accounts/:id/buckets", BucketAssignmentController, :set_depot_buckets)
    put("/cash_accounts/:id/buckets", BucketAssignmentController, :set_cash_account_buckets)

    put(
      "/securities_accounts/:id/positions/:security_id/buckets",
      BucketAssignmentController,
      :set_position_override
    )

    delete(
      "/securities_accounts/:id/positions/:security_id/buckets",
      BucketAssignmentController,
      :clear_position_override
    )

    # Dedicated split booking flow (ADR-0028 §1): the generic transaction
    # endpoint rejects the `split` kind; these two routes preview and book
    # the per-portfolio fan-out, and the delete removes it whole from any of
    # its rows (Sprint 18 U1, #912).
    post("/splits/preview", SplitController, :preview)
    # #1292: the read-only check of split events missing a positioned
    # portfolio, beside #1290's rate-only trades (reads only, Sprint 22 R6).
    get("/splits/incomplete", LedgerDataQualityController, :incomplete_splits)
    post("/splits", SplitController, :create)
    delete("/splits/:transaction_id", SplitController, :delete)

    get("/transactions", TransactionController, :index)
    get("/transactions/rate_only", LedgerDataQualityController, :rate_only_trades)
    # #1371, #1698: the stored trades with an amount that misses their figures
    # (read only).
    get("/transactions/cash_mismatch", LedgerDataQualityController, :cash_mismatch_trades)
    # --- S33 L1 begin ---
    # #1490 (N-02): the stored transfers between two currencies (read only).
    get(
      "/transactions/cross_currency_transfer",
      LedgerDataQualityController,
      :cross_currency_transfers
    )

    # --- S33 L1 end ---
    # --- S33 D4 begin ---
    # #1509 (R-002): the bookings dated after today (read only).
    get("/transactions/dated_ahead", LedgerDataQualityController, :dated_ahead)
    # --- S33 D4 end ---
    post("/transactions", TransactionController, :create)
    get("/transactions/:id", TransactionController, :show)
    patch("/transactions/:id", TransactionController, :update)
    delete("/transactions/:id", TransactionController, :delete)
  end
end
