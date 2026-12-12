# Seeds the review instance for a closing-act walkthrough: the synthetic
# priv/demo dataset plus deliberately finding-triggering rows — an
# unclassified security, a held position with a stale quote, a priceless
# position, a foreign-currency cash account with no FX rate, a snapshot, a tax
# statement, research-log entries, security events, buckets and a view, policy
# rules in every state, a cross-currency buy, position targets in one
# category and an archived version of their plan, and the lifecycle
# merges: merged and renamed accounts, a merged depot, a merged security,
# and a refused merge of each kind a seed can reach
# (the two legacy import-hash states need a database from before the
# import-hash check and are left to the tests), and the Sprint 17 surfaces
# (15): closed trades held over a year and lost entirely, sells with no
# matched buy wholly and in part, a sale no stored rate converts, merge
# chains ending in a later merge and in a deletion, and manual quotes in
# seven stretches, without a ticker and on a single day; and the Sprint 19
# PR α surfaces (16): a CHF account whose deposit counted zero until its
# currency's first rate, a cross-currency buy with fees and taxes in EUR, a
# USD-based portfolio whose holdings the EUR category result names with their
# native cost, one of them held in a EUR portfolio as well, and bonds priced
# on two scales in both directions, one of them without an asset class; and
# the Sprint 21 security surfaces (17, amendment D-12): a policy rule the
# agent renamed, a tax statement the agent recorded, a security merge ready
# to try whose two sides both closed trades, a USD dividend no stored rate
# converts to EUR, a split of a security held in two portfolios, and twin
# account names that differ only in letter case (α8); and
# the Sprint 21 money surfaces (18 and 19, plan D-14): a bond whose coupon
# was imported with it, a dollar security imported from a EUR account and
# sold by hand, and one whose lot has no leg in its sale's currency; and a
# held security whose booked price is a tenth of its quote of that day
# (20, Sprint 21 γ2); and a day of negative cash and a crash benchmark (25,
# Sprint 30 W2); and a benchmark first quoted inside the default period
# (26, Sprint 40 V1). The
# Gesamtpreis row error (#1076) is a file the
# walkthrough drops by hand: priv/demo/pp_csv_gesamtpreis_demo.csv; so are
# the coupon file's second drop and its re-export, and the delivery with a
# negative tax (#1188, the Sprint 21 plan's D-14 and round trip 4):
# priv/demo/pp_json_delivery_negative_tax_demo.json, which previews with one
# named row error while the rest books (its security "Quillmere Optics AG", a
# name of its own beside the seed's USD "Arbolia Inc."). The seed imports neither, so a
# second run adds nothing for them.
# Synthetic all the way down; no real data (AGENTS.md → Privacy And
# Disclosure).
#
# The #706 walkthrough conditions with a script (Sprint 12, D-4): it lives here
# rather than beside one review's mockups so every later walkthrough exercises
# it and it does not rot the way the Sprint 5 retrospective found the other two
# seeds rotting. `review-rubric.md` names it.
#
#   DATABASE_NAME=portfolixir_review PORT=4003 mix ecto.create
#   DATABASE_NAME=portfolixir_review PORT=4003 mix ecto.migrate
#   DATABASE_NAME=portfolixir_review PORT=4003 PORTFOLIXIR_BACKGROUND_FETCH=off mix run priv/demo/finding_surfaces_seed.exs
#
# The dev configuration reads `DATABASE_NAME`, `DATABASE_HOST`, `DATABASE_PORT`
# and `PORT`; a PostgreSQL other than 127.0.0.1:5432 takes `DATABASE_HOST` and
# `DATABASE_PORT` on every command above.
#
# **No outbound calls** (#963): `mix run` boots the application, whose dev
# configuration starts logo discovery and the quote and FX sync, and every
# security the seed imports or creates would queue a logo lookup and a quote
# backfill. `PORTFOLIXIR_BACKGROUND_FETCH=off` leaves all three off from boot,
# so the seeded instance does not depend on any provider and no demo name
# leaves the machine. A run without it stops before seeding anything.
#
# **Idempotent**: every step asks whether its row is already there and skips
# it, so a re-run on a seeded database adds nothing and raises nothing. Rerun
# it after a migration rather than dropping the database.
alias Portfolixir.{
  Actor,
  Buckets,
  Catalog,
  Classifications,
  Fx,
  Imports,
  Knowledge,
  Ledger,
  Portfolios,
  Tax
}

alias Portfolixir.Portfolios.Snapshots
alias Portfolixir.Ledger.Splits

# No outbound calls (#963): see the header.
background_fetch = [
  Application.get_env(:portfolixir, :enable_logo_discovery, false),
  :portfolixir
  |> Application.get_env(Portfolixir.Catalog.QuoteSync, [])
  |> Keyword.get(:enabled?, false),
  :portfolixir
  |> Application.get_env(Portfolixir.Fx.RateSync, [])
  |> Keyword.get(:enabled?, false)
]

if Enum.any?(background_fetch) do
  raise "the review seed makes no outbound calls: run it with " <>
          "PORTFOLIXIR_BACKGROUND_FETCH=off (priv/demo/README.md)"
end

owner = Actor.owner_ui()
today = Date.utc_today()

find_security = fn name ->
  Enum.find(Catalog.list_securities(), &(&1.name == name))
end

# A security plus its opening booking, created only when the security is not
# already there — the booking would otherwise double on every re-run.
seed_position = fn name, attrs, booking ->
  case find_security.(name) do
    nil ->
      {:ok, security} = Catalog.create_security(owner, Map.put(attrs, :name, name))
      {:ok, _} = Ledger.create_transaction(owner, booking.(security))
      {:new, security}

    security ->
      {:existing, security}
  end
end

portfolio =
  case Enum.find(Portfolios.list_portfolios(), &(&1.name == "Demo Depot")) do
    nil ->
      {:ok, p} =
        Portfolios.create_portfolio(owner, %{name: "Demo Depot", base_currency_code: "EUR"})

      p

    p ->
      p
  end

# The import is the only step that cannot ask about a single row: it either ran
# or it did not, and the portfolio's own ledger says which.
if Ledger.list_transactions(portfolio_id: portfolio.id) == [] do
  body = File.read!("priv/demo/portfolio_performance_demo.json")

  {:ok, preview} =
    Imports.parse_portfolio_performance(body, filename: "portfolio_performance_demo.json")

  {:ok, result} = Imports.apply(preview, %{portfolio_id: portfolio.id})

  IO.puts(
    "import: #{result.created_securities} securities, #{result.created_transactions} transactions"
  )

  # Offline quote history for every imported security, with the import and
  # only then (#1126): quotes_seed.exs writes a history for every security
  # the catalog holds when it runs, so on a re-run it also reached the
  # securities the later steps create — each with quotes of its own, or
  # deliberately none — and, its random stream shifted by them, rewrote the
  # imported ones. A re-run leaves the quotes as the first run left them.
  Code.eval_file("priv/demo/quotes_seed.exs")
else
  IO.puts("import: already present, skipped (and the quote history with it)")
end

# Strategies tree + target weights; idempotent in its own right (the tree is
# dropped and rebuilt).
Code.eval_file("priv/demo/strategies_seed.exs")

# The demo seed's plan is complete: 85 % across the categories plus a 15 %
# cash target. The review instance needs the other state — a plan above 100 %
# — because the walkthrough conditions name it as one of the three alarms
# that must fire (pr-review-checklist.md → G). A plan under 100 % is a
# choice, not an alarm (ADR-0040 §3, #969): it renders a muted remainder row
# and no warning. Raising the cash target to 20 % puts the plan at 105 % and
# renders the sum warning, without touching `strategies_seed.exs`, which the
# minimal demo instance uses as it is. (The screenshots under docs/screenshots/
# come from this review instance; priv/demo/README.md says how.)
:ok =
  Portfolixir.Portfolios.Targets.set_cash_target(
    owner,
    portfolio.id,
    Decimal.new("0.20")
  )

depot = Enum.find(Portfolios.list_securities_accounts(), &(&1.name == "Demo Depot"))
cash = Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "Demo Cash"))
unless depot && cash, do: raise("demo depot/cash not found")

# 1. A held position whose quote feed went stale five weeks ago.
{timber_state, timber} =
  seed_position.(
    "Nordic Timber Holdings AB",
    %{
      ticker_symbol: "NTHB",
      isin: "SE0000000012",
      currency_code: "EUR",
      asset_class: "equity"
    },
    fn security ->
      %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        security_id: security.id,
        type: "buy",
        date: Date.add(today, -200),
        quantity: "30",
        price: "42.10",
        currency_code: "EUR"
      }
    end
  )

# The closes are an upsert keyed by date, so writing them is safe to repeat.
# Releasing the newer ones is what makes the *surface* idempotent: the quote
# seed above prices every security up to today, this one included, which would
# silently un-stale the one row the stale finding exists to show. Both go
# through the authored, journaled quote paths (E25 S6, T-9), and the demo is
# offline, so every row here is manual and the release clears it.
:rand.seed(:exsss, {7, 7, 7})

stale_rows =
  for back <- 60..5//-1 do
    %{
      date: Date.add(today, -back * 7),
      close: Float.to_string(Float.round(38.0 + :rand.uniform() * 8, 2))
    }
  end

{:ok, _} = Catalog.upsert_quotes(owner, timber.id, stale_rows)

stale_cutoff = Date.add(today, -5 * 7)

{:ok, %{released: dropped}} =
  Catalog.release_manual_quotes(owner, timber.id, Date.add(stale_cutoff, 1), Date.add(today, 1))

if dropped != [] do
  IO.puts("stale surface: released #{length(dropped)} quote(s) newer than #{stale_cutoff}")
end

# 2. A position delivered in with no quote at all (fires "no price" and "no
#    logo"). The write stores it as a bond: #1127 reads the bond word in its
#    name. So the held security with no asset class is "Ostsee Logistik
#    4,10% 2028/2033" (16d), which fires "unclassified".
{_bond_state, bond} =
  seed_position.(
    "Placeholder Anleihe 2031 3,25%",
    %{currency_code: "EUR"},
    fn security ->
      %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        security_id: security.id,
        type: "inbound_delivery",
        date: Date.add(today, -40),
        quantity: "5",
        currency_code: "EUR"
      }
    end
  )

# On a re-run the quote seed above has priced it too (anchored at 100, since
# the delivery carries no price), which would silently end the "no price"
# surface that Wealth and the Overview's "Alles" card name (M6, #1081).
# Released here, as step 1 releases the stale security's newer closes.
{:ok, _} =
  Catalog.release_manual_quotes(owner, bond.id, Date.add(today, -1000), Date.add(today, 1))

# 3. A watch-list security (not held, unclassified).
unless find_security.("Helios Solar Systems SE") do
  {:ok, _watch} =
    Catalog.create_security(owner, %{
      name: "Helios Solar Systems SE",
      ticker_symbol: "HLSO",
      isin: "DE000HLSO0001",
      currency_code: "EUR"
    })
end

# 4. A USD cash account with a balance and no FX rate (fires "cash with no FX").
usd =
  case Enum.find(Portfolios.list_cash_accounts(), &(&1.name == "USD Settlement")) do
    nil ->
      {:ok, account} =
        Portfolios.create_cash_account(owner, %{
          portfolio_id: portfolio.id,
          name: "USD Settlement",
          currency_code: "USD"
        })

      account

    account ->
      account
  end

# A balance is a booked adjustment, not an upsert, so it is written only when
# the account has none — a second one would stack a duplicate on every re-run.
usd_booked? =
  Ledger.list_transactions(portfolio_id: portfolio.id)
  |> Enum.any?(&(&1.cash_account_id == usd.id))

unless usd_booked? do
  {:ok, _} = Ledger.set_cash_balance(owner, usd, %{date: Date.add(today, -3), amount: "1850.00"})
end

apple = Enum.find(Catalog.list_securities(), &String.contains?(&1.name, "Apple"))

# 5. Recent bookings so the history has entries this year. Both carry a note
#    that names them as the seed's, which is also how the re-run finds them.
seed_marker = "review seed"

recent_bookings =
  Ledger.list_transactions(portfolio_id: portfolio.id)
  |> Enum.filter(&(&1.notes == seed_marker))

if recent_bookings == [] do
  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash.id,
      type: "deposit",
      date: Date.add(today, -12),
      gross_amount: "1500.00",
      currency_code: "EUR",
      notes: seed_marker
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: apple.id,
      type: "dividend",
      date: Date.add(today, -9),
      quantity: "50",
      gross_amount: "12.50",
      currency_code: "EUR",
      notes: seed_marker
    })
end

# 6. Buckets and a view.
bucket = fn name ->
  case Enum.find(Buckets.list_buckets(), &(&1.name == name)) do
    nil ->
      {:ok, b} = Buckets.create_bucket(owner, %{name: name})
      b

    b ->
      b
  end
end

household = bucket.("Household")
crypto_b = bucket.("Crypto")
:ok = Buckets.set_depot_default_buckets(owner, depot, [household.id])
:ok = Buckets.set_cash_account_buckets(owner, cash, [household.id])
btc = Enum.find(Catalog.list_securities(), &(&1.name == "Bitcoin"))
:ok = Buckets.set_position_override(owner, depot, btc, [crypto_b.id])

view =
  case Enum.find(Buckets.list_views(), &(&1.name == "Ohne Krypto")) do
    nil ->
      {:ok, v} = Buckets.create_view(owner, %{name: "Ohne Krypto", include_all: true})
      v

    v ->
      v
  end

:ok = Buckets.set_view_buckets(owner, view, [], [crypto_b.id])

# 7. A depot snapshot 90 days back.
unless Enum.find(Snapshots.list_snapshots(), &(&1.name == "Vor Umschichtung")) do
  {:ok, _snap} =
    Snapshots.create_snapshot(owner, %{name: "Vor Umschichtung", as_of: Date.add(today, -90)})
end

# 8. A tax profile and a recorded statement for the prior tax year.
if Tax.list_profiles("Owner") == [] do
  {:ok, _} =
    Tax.create_profile(owner, %{
      holder: "Owner",
      valid_from: ~D[2024-01-01],
      church_tax_liable: false
    })
end

if Tax.list_snapshots() == [] do
  {:ok, _} =
    Tax.create_snapshot(
      owner,
      %{
        institution: "Example Bank",
        holder: "Owner",
        tax_year: today.year - 1,
        as_of: Date.new!(today.year - 1, 12, 31),
        taxable_income: Decimal.new("4200.00"),
        allowance_granted: Decimal.new("1000.00"),
        allowance_used: Decimal.new("640.00"),
        loss_pot_equities: Decimal.new("2500.00"),
        loss_pot_other: Decimal.new("300.00"),
        loss_carryforward_prior_years: Decimal.new("0"),
        withholding_tax_pot: Decimal.new("45.00"),
        withholding_tax_credited: Decimal.new("12.00"),
        capital_gains_tax_withheld: Decimal.new("800.00"),
        solidarity_surcharge_withheld: Decimal.new("44.00"),
        church_tax_withheld: Decimal.new("0")
      },
      today: today
    )
end

# 9. Research log on Apple: thesis, evidence, a risk and the retraction that
#    supersedes it (a retraction must name the entry it withdraws). The log is
#    append-only, so a re-run must not add a second round of entries.
if Knowledge.list_notes(apple.id) == [] do
  notes = [
    {"thesis",
     "Services mix keeps margins above 40% through the cycle; hold while capex stays flat.",
     Date.add(today, -120), "primary", nil},
    {"evidence", "Q2 filing: services revenue +14% y/y, hardware flat.", Date.add(today, -60),
     "primary", nil},
    {"risk", "Regulatory case on the app store fee could compress services margin.",
     Date.add(today, -30), "secondary_multi", :risk},
    {"retraction",
     "The margin-compression forecast is withdrawn: the ruling did not touch fee levels.",
     Date.add(today, -4), "primary", :supersedes_risk}
  ]

  Enum.reduce(notes, nil, fn {kind, body, as_of, q, tag}, risk_id ->
    attrs = %{
      security_id: apple.id,
      author: "agent",
      kind: kind,
      body: body,
      source_quality: q,
      as_of: as_of
    }

    attrs = if tag == :supersedes_risk, do: Map.put(attrs, :supersedes_id, risk_id), else: attrs
    {:ok, note} = Knowledge.append_note(owner, attrs)
    if tag == :risk, do: note.id, else: risk_id
  end)
end

# 10. Security events (ADR-0048): a calendar the walkthrough can read. Apple is
#     held, the solar name is not — which is the decision the default scope
#     exists for, so both carry dates. All four timing qualifiers appear, plus
#     one past event nobody has confirmed and one nobody has re-read in months,
#     because those are the two reads an empty calendar cannot show.
watch = find_security.("Helios Solar Systems SE")

if Knowledge.Events.list_for_security(apple.id) == [] do
  [
    %{
      security_id: apple.id,
      kind: "earnings",
      date: Date.add(today, 9),
      timing: "exact",
      confirmed: true,
      source_url: "https://example.invalid/ir/calendar",
      source_quality: "primary",
      checked_at: Date.add(today, -2),
      note: "Q4 report, confirmed on the IR page"
    },
    %{
      security_id: apple.id,
      kind: "ex_dividend",
      date: Date.add(today, 23),
      timing: "estimated",
      source_quality: "secondary_multi",
      checked_at: Date.add(today, -20),
      note: "Estimated from the last four quarters"
    },
    %{
      security_id: apple.id,
      kind: "shareholder_meeting",
      date: Date.add(today, -11),
      timing: "exact",
      source_quality: "primary",
      checked_at: Date.add(today, -40),
      note: "Did it happen? Nobody has ticked this off"
    }
  ]
  |> Enum.each(fn attrs -> {:ok, _} = Knowledge.Events.create_event(owner, attrs) end)
end

if watch && Knowledge.Events.list_for_security(watch.id) == [] do
  [
    %{
      security_id: watch.id,
      kind: "lockup_expiry",
      date: Date.add(today, 5),
      date_end: Date.add(today, 12),
      timing: "window",
      source_quality: "awareness",
      checked_at: Date.add(today, -5),
      note: "Prospectus gives a week, not a day"
    },
    %{
      security_id: watch.id,
      kind: "index_review",
      date: Date.add(today, 45),
      timing: "month",
      source_quality: "unverified",
      checked_at: Date.add(today, -140),
      note: "Quarterly review; nobody has re-read this since the last one"
    }
  ]
  |> Enum.each(fn attrs -> {:ok, _} = Knowledge.Events.create_event(owner, attrs) end)
end

# 11. Policy rules (ADR-0049, Sprint 15 Lane A4): one in every state the
#     Risk tab's "Own rules" section has to render — breached with a version
#     history, met, a band on a drift, undetermined for want of a target,
#     undetermined because a metric refused, and a retired rule. Created only
#     when a rule of that name is not there yet; versions are append-style
#     (ADR-0049 §4), so a re-run must not add a second history.
alias Portfolixir.Portfolios.{PolicyRules, Risk}

rule_named = fn name, view_id ->
  Enum.find(
    PolicyRules.list_rules(portfolio.id, view: view_id, include_retired: true),
    &(&1.name == name)
  )
end

seed_rule = fn name, view_id, version, since ->
  case rule_named.(name, view_id) do
    nil ->
      {:ok, rule} =
        PolicyRules.create_rule(
          owner,
          %{
            portfolio_id: portfolio.id,
            view_id: view_id,
            name: name,
            version: Map.put(version, :valid_from, since)
          },
          today: since
        )

      rule

    rule ->
      rule
  end
end

top =
  portfolio.id
  |> Risk.for_portfolio(metrics: false)
  |> Map.fetch!(:top_holdings)
  |> List.first()

strategies = Enum.find(Classifications.list_classifications(), &(&1.name == "Strategies"))

growth =
  strategies && Enum.find(Classifications.list_categories(strategies.id), &(&1.name == "Growth"))

# Breached, with a history: 8 % a month ago, tightened to 5 % today.
cap = %{
  subject_type: "security",
  security_id: top.security_id,
  measure: "weight",
  kind: "cap",
  severity: "hard"
}

single =
  seed_rule.(
    "Einzeltitel höchstens 5 %",
    nil,
    Map.put(cap, :threshold, "8"),
    Date.add(today, -30)
  )

if length(PolicyRules.get_rule(single.id).versions) == 1 do
  {:ok, _} = PolicyRules.add_version(owner, single, Map.put(cap, :threshold, "5"))
end

seed_rule.(
  "Barreserve mindestens 1 %",
  nil,
  %{subject_type: "cash", measure: "weight", kind: "floor", threshold: "1", severity: "warn"},
  Date.add(today, -30)
)

seed_rule.(
  "Schwankung 90 Tage unter 30 %",
  nil,
  %{
    subject_type: "basis",
    measure: "volatility",
    window: "90d",
    kind: "cap",
    threshold: "30",
    severity: "warn"
  },
  Date.add(today, -30)
)

if growth do
  seed_rule.(
    "Wachstum im Band",
    nil,
    %{
      subject_type: "category",
      classification_id: strategies.id,
      category_id: growth.id,
      measure: "drift",
      kind: "band",
      lower: "-50",
      upper: "50",
      severity: "warn"
    },
    Date.add(today, -30)
  )

  # Undetermined: Helios is on the watch list, not in the plan — no target.
  seed_rule.(
    "Helios nahe am Ziel",
    nil,
    %{
      subject_type: "security",
      security_id: watch.id,
      classification_id: strategies.id,
      measure: "drift",
      kind: "band",
      lower: "-2",
      upper: "2",
      severity: "warn"
    },
    Date.add(today, -30)
  )
end

# Retired: a cap that was the standard for three months, retired as of
# yesterday and readable behind the disclosure. It cannot be retired "sixty
# days ago": a period already measured is never shortened after the fact, and
# the database refuses the backdated end (ADR-0049 §4).
old_cap =
  seed_rule.("Alter Deckel 12 %", nil, Map.put(cap, :threshold, "12"), Date.add(today, -90))

if PolicyRules.get_rule(old_cap.id).status != :retired do
  {:ok, _} = PolicyRules.retire_rule(owner, old_cap, %{})
end

# Undetermined because a metric refused: a position bought three days ago in
# its own bucket, and a view over only that bucket, whose walk is three days
# long — volatility needs 20 return observations. Switch to the view
# "Nur Neuzugang" to read it.
{_kestrel_state, kestrel} =
  seed_position.(
    "Kestrel Industrial Group NV",
    %{ticker_symbol: "KIGN", isin: "NL0000000019", currency_code: "EUR", asset_class: "equity"},
    fn security ->
      %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        security_id: security.id,
        type: "buy",
        date: Date.add(today, -3),
        quantity: "10",
        price: "24.00",
        currency_code: "EUR"
      }
    end
  )

{:ok, _} =
  Catalog.upsert_quotes(
    owner,
    kestrel.id,
    for(back <- 3..0//-1, do: %{date: Date.add(today, -back), close: "24.#{back}0"})
  )

neu = bucket.("Neuzugang")
:ok = Buckets.set_position_override(owner, depot, kestrel, [neu.id])

young_view =
  case Enum.find(Buckets.list_views(), &(&1.name == "Nur Neuzugang")) do
    nil ->
      {:ok, v} = Buckets.create_view(owner, %{name: "Nur Neuzugang", include_all: false})
      v

    v ->
      v
  end

:ok = Buckets.set_view_buckets(owner, young_view, [neu.id], [])

seed_rule.(
  "Neuzugang: Schwankung unter 20 %",
  young_view.id,
  %{
    subject_type: "basis",
    measure: "volatility",
    window: "30d",
    kind: "cap",
    threshold: "20",
    severity: "warn"
  },
  today
)

# 12. A cross-currency buy (#395, Sprint 15 Lane D2): a CHF security bought
# through the EUR depot, its settlement meeting the guard (960.00 EUR for
# 912.00 CHF at 1 EUR = 0.95 CHF, plus 4.90 EUR fees). CHF rather than USD on
# purpose: the USD Settlement account above must keep firing "cash with no
# FX", so this seed never stores a USD rate. The CHF rate on the booking date
# is also what the booking form suggests when the walkthrough books another
# CHF trade on that date — open the drawer, pick the depot and this security.
alpine_date = Date.add(today, -10)

{:ok, _} =
  Fx.upsert_many([
    %{
      base_currency: "EUR",
      quote_currency: "CHF",
      date: alpine_date,
      rate: "0.95",
      source: "manual"
    }
  ])

{_alpine_state, alpine} =
  seed_position.(
    "Alpine Test Werke AG",
    %{ticker_symbol: "ATW", isin: "CH0000000017", currency_code: "CHF", asset_class: "equity"},
    fn security ->
      %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        security_id: security.id,
        type: "buy",
        date: alpine_date,
        quantity: "20",
        price: "45.60",
        currency_code: "CHF",
        security_amount: "912.00",
        settlement_amount: "960.00",
        fees: "4.90",
        gross_amount: "964.90"
      }
    end
  )

{:ok, _} =
  Catalog.upsert_quotes(owner, alpine.id, [
    %{date: alpine_date, close: "45.60"},
    %{date: today, close: "46.10"}
  ])

# 13. Position targets in one category (#481, Sprint 15 Lane D1): the three
# Platforms securities carry their own targets, summing to the category's
# 30 %, so the Classifications SOLL editor shows the category as the read-only
# "Σ positions" with its position rows open. An upsert, safe to repeat.
strategies = Enum.find(Classifications.list_classifications(), &(&1.name == "Strategies"))
platforms = Enum.find(Classifications.list_categories(strategies.id), &(&1.name == "Platforms"))

platform_targets =
  for {fragment, weight} <- [{"apple", "0.12"}, {"microsoft", "0.10"}, {"nvidia", "0.08"}],
      security =
        Enum.find(
          Catalog.list_securities(),
          &String.contains?(String.downcase(&1.name), fragment)
        ),
      security do
    %{category_id: platforms.id, security_id: security.id, target_weight: weight}
  end

{:ok, _} =
  Portfolixir.Portfolios.Targets.set_targets(
    owner,
    portfolio.id,
    strategies.id,
    platform_targets
  )

# 13a. An archived plan version (#1185, Sprint 21 β2; plan D-14): the
#      Strategies plan's "Earlier mix", with its first Platforms position
#      (Apple, 12 % today) at 15 %, kept as an archived version beside the
#      active plan. It is duplicated from the active plan, edited, activated,
#      and the active plan activated again, so the active plan keeps its id
#      and its weights. The SOLL editor lists it among the versions, and an
#      agent's plan_id read refuses it as the writes do. Skipped when the
#      scope holds one already.
strategies_plans =
  Portfolixir.Portfolios.Targets.list_plans(portfolio.id,
    classification_id: strategies.id,
    view: nil
  )

if platform_targets != [] and not Enum.any?(strategies_plans, &(&1.status == "archived")) do
  steering = Enum.find(strategies_plans, &(&1.status == "active"))

  {:ok, earlier} =
    Portfolixir.Portfolios.Targets.duplicate_plan(owner, steering, %{name: "Earlier mix"})

  {:ok, _} =
    Portfolixir.Portfolios.Targets.set_targets(
      owner,
      portfolio.id,
      strategies.id,
      [%{hd(platform_targets) | target_weight: "0.15"}],
      plan: earlier.id
    )

  {:ok, _} = Portfolixir.Portfolios.Targets.activate_plan(owner, earlier)
  {:ok, _} = Portfolixir.Portfolios.Targets.activate_plan(owner, steering.id)
end

# 14. Lifecycle merges (ADR-0050, Sprint 16 Lane L; plan D-10): what the
#     closing act's UAT persona runs #328's five-step plan on. Done merges:
#     a cash account merged into another (the survivor shows "merged from" and
#     the source's name as a former name), a renamed account (a plain former
#     name), a depot merged into another, and a duplicate security merged
#     with its ISIN adopted and its duplicates removed (the survivor names its
#     former ISIN and the merge). Left un-merged and ready to try, one refusal
#     of each kind a seed can reach: another currency, research notes on the
#     source, a policy rule reading the source, and a split one side lacks
#     (14e–14h); a position whose buckets differ between two depots, a
#     name-only security whose name would stop resolving, two split ratios on
#     one day, and a set balance a buy booked without its amount makes
#     unstorable (14i–14l); and, in step 1 of "Merge into…" on Kestrel, a
#     benchmark, a retired and a raw-quote look-alike, each disabled with its
#     reason (14m). Not seeded, because they need a database from before the
#     import-hash check: a set balance or a split that still carries an
#     import hash (legacy_hashed_anchor, legacy_hashed_split; the tests pin
#     both). Every scenario is created only when its survivor is not there
#     yet, so a re-run adds nothing; a merge is never replayed. Synthetic
#     names and ISINs only.
alias Portfolixir.Lifecycle

cash_named = fn name -> Enum.find(Portfolios.list_cash_accounts(), &(&1.name == name)) end
depot_named = fn name -> Enum.find(Portfolios.list_securities_accounts(), &(&1.name == name)) end

new_cash = fn name ->
  {:ok, account} =
    Portfolios.create_cash_account(owner, %{
      portfolio_id: portfolio.id,
      name: name,
      currency_code: "EUR"
    })

  account
end

cash_booking = fn account, type, amount, date, extra ->
  {:ok, tx} =
    Ledger.create_transaction(
      owner,
      Map.merge(
        %{
          portfolio_id: portfolio.id,
          cash_account_id: account.id,
          type: type,
          date: date,
          gross_amount: amount,
          currency_code: "EUR"
        },
        extra
      )
    )

  tx
end

buy = fn {depot_account, cash_account}, security, quantity, price, date ->
  {:ok, tx} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot_account.id,
      cash_account_id: cash_account.id,
      security_id: security.id,
      type: "buy",
      date: date,
      quantity: quantity,
      price: price,
      currency_code: security.currency_code
    })

  tx
end

new_security = fn name, isin, currency ->
  {:ok, security} =
    Catalog.create_security(owner, %{
      name: name,
      isin: isin,
      currency_code: currency,
      asset_class: "etf"
    })

  security
end

# The pair a security scenario seeds, looked up by ISIN (the two share a
# name on purpose: that is the duplicate the merge repairs).
security_by_isin = fn isin -> Enum.find(Catalog.list_securities(), &(&1.isin == isin)) end

# 14a. A cash account merged into another, with a transfer between the two
#      and one equal interest booking removed as a duplicate.
if cash_named.("Tagesgeld") == nil do
  old = new_cash.("Tagesgeld (alt)")
  survivor = new_cash.("Tagesgeld")
  cash_booking.(old, "deposit", "1000.00", ~D[2025-01-02], %{})
  cash_booking.(survivor, "deposit", "500.00", ~D[2025-01-03], %{})

  cash_booking.(old, "cash_transfer", "200.00", ~D[2025-02-01], %{
    counter_cash_account_id: survivor.id
  })

  cash_booking.(old, "interest", "12.40", ~D[2025-03-31], %{})
  cash_booking.(survivor, "interest", "12.40", ~D[2025-03-31], %{})

  {:ok, preview} = Lifecycle.preview_cash_merge(old.id, survivor.id)

  {:ok, _record, :applied} =
    Lifecycle.merge_cash_account(owner, old.id, survivor.id, %{
      plan_digest: preview.plan_digest,
      collapse_key_equal: true
    })

  IO.puts("merges: Tagesgeld (alt) merged into Tagesgeld")
end

# 14b. A renamed account: "Haushalt" stays its former name.
if cash_named.("Haushaltskonto") == nil do
  household = new_cash.("Haushalt")
  cash_booking.(household, "deposit", "250.00", ~D[2025-04-01], %{})
  {:ok, _} = Portfolios.update_cash_account(owner, household, %{name: "Haushaltskonto"})
end

# 14c. A depot merged into another: two depots at one broker, each with its
#      own cash account, one security held in both.
if depot_named.("Depot 1") == nil do
  cash_1 = new_cash.("Broker Verrechnung 1")
  cash_2 = new_cash.("Broker Verrechnung 2")
  cash_booking.(cash_1, "deposit", "3000.00", ~D[2025-01-02], %{})
  cash_booking.(cash_2, "deposit", "2000.00", ~D[2025-01-02], %{})

  {:ok, depot_1} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash_1.id,
      name: "Depot 1"
    })

  {:ok, depot_2} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash_2.id,
      name: "Depot 2"
    })

  # Its own synthetic name: a second "Kestrel Industrial Group NV" would make
  # the name lookup of block 12 pick either on a re-run (review finding M-2).
  cobalt = new_security.("Cobalt Ridge Logistics SE", "XS0000000041", "EUR")
  buy.({depot_1, cash_1}, cobalt, "20", "40.00", ~D[2025-02-10])
  buy.({depot_2, cash_2}, cobalt, "10", "42.50", ~D[2025-03-12])

  {:ok, preview} = Lifecycle.preview_depot_merge(depot_2.id, depot_1.id)

  {:ok, _record, :applied} =
    Lifecycle.merge_depot(owner, depot_2.id, depot_1.id, %{plan_digest: preview.plan_digest})

  IO.puts("merges: Depot 2 merged into Depot 1")
end

demo = {depot, cash}

# 14d. A duplicate security merged: imported under its old ISIN, then a
#      second copy under the new one; the merge adopts the new ISIN and
#      removes the duplicated bookings (ADR-0029 §3's wrong-order repair).
if security_by_isin.("XS0000000025") == nil and security_by_isin.("XS0000000017") == nil do
  meridian = new_security.("Meridian Global Equity ETF", "XS0000000017", "EUR")
  copy = new_security.("Meridian Global Equity ETF", "XS0000000025", "EUR")
  buy.(demo, meridian, "40", "62.00", ~D[2024-03-02])
  buy.(demo, meridian, "20", "65.50", ~D[2024-09-02])
  buy.(demo, copy, "40", "62.00", ~D[2024-03-02])
  buy.(demo, copy, "20", "65.50", ~D[2024-09-02])
  buy.(demo, copy, "5", "71.00", ~D[2025-07-01])

  {:ok, preview} = Lifecycle.preview_security_merge(copy.id, meridian.id)

  {:ok, _record, :applied} =
    Lifecycle.merge_security(owner, copy.id, meridian.id, %{
      plan_digest: preview.plan_digest,
      collapse_key_equal: true,
      identity_choice: :adopt_source_isin,
      isin_changed_on: ~D[2025-06-15]
    })

  IO.puts("merges: the duplicate Meridian Global Equity ETF merged, its ISIN adopted")
end

# 14e. Ready to try, refused: another currency. The USD line is disabled as
#      a target of the EUR one in step 1, with its reason.
if security_by_isin.("XS0000000058") == nil do
  kestrel_usd = new_security.("Kestrel Industrial Group NV (USD)", "XS0000000058", "USD")
  {:ok, _} = Catalog.upsert_quotes(owner, kestrel_usd.id, [%{date: today, close: "46.10"}])
end

# 14f. Ready to try, refused: research notes on the source. Merging the
#      noted Orchid Bay into its twin is refused (notes never move or
#      vanish, ADR-0044); the preview offers the merge the other way.
if security_by_isin.("XS0000000066") == nil do
  noted = new_security.("Orchid Bay Pharmaceuticals plc", "XS0000000066", "EUR")
  twin = new_security.("Orchid Bay Pharmaceuticals plc", "XS0000000074", "EUR")
  buy.(demo, noted, "12", "30.00", ~D[2025-02-03])
  buy.(demo, twin, "12", "30.00", ~D[2025-02-03])

  {:ok, _} =
    Knowledge.append_note(owner, %{
      security_id: noted.id,
      author: "operator",
      kind: "evidence",
      body: "A synthetic finding for the merge refusal walkthrough.",
      source_quality: "primary",
      as_of: ~D[2026-01-15]
    })
end

# 14g. Ready to try, refused: a policy rule reads the source. Merging the
#      ruled Pinecrest into its twin is refused, naming the rule; the other
#      way passes.
if security_by_isin.("XS0000000082") == nil do
  ruled = new_security.("Pinecrest Utilities SA", "XS0000000082", "EUR")
  twin = new_security.("Pinecrest Utilities SA", "XS0000000090", "EUR")
  buy.(demo, ruled, "8", "25.00", ~D[2025-02-04])
  buy.(demo, twin, "3", "26.00", ~D[2025-05-04])

  {:ok, _} =
    PolicyRules.create_rule(owner, %{
      portfolio_id: portfolio.id,
      name: "Pinecrest Obergrenze",
      version: %{
        subject_type: "security",
        security_id: ruled.id,
        measure: "weight",
        kind: "cap",
        threshold: "12",
        severity: "hard"
      }
    })
end

# 14h. Ready to try, refused: a split one side lacks. The split copy of
#      Quarry Lane carries a 2:1 split its twin never booked, while the twin
#      holds a booking from before it (ADR-0028 §2): both directions refuse,
#      naming the split and the side lacking it.
if security_by_isin.("XS0000000108") == nil do
  split_copy = new_security.("Quarry Lane Materials AG", "XS0000000108", "EUR")
  twin = new_security.("Quarry Lane Materials AG", "XS0000000116", "EUR")
  buy.(demo, split_copy, "6", "57.30", ~D[2025-01-20])
  buy.(demo, twin, "4", "56.10", ~D[2025-02-11])

  {:ok, _} =
    Splits.book_split(owner, %{
      security_id: split_copy.id,
      date: ~D[2025-06-02],
      ratio_numerator: 2,
      ratio_denominator: 1
    })
end

# 14i. Ready to try, refused in step 2: a position whose buckets differ. Both
#      depots default to no bucket, but Helios in Depot Süd carries an
#      override; merging Süd into Nord would move Nord's history between views
#      (board 02, "Abgelehnt · Depot").
if depot_named.("Depot Nord") == nil do
  cash_nord = new_cash.("Broker Nord Verrechnung")
  cash_sued = new_cash.("Broker Süd Verrechnung")
  cash_booking.(cash_nord, "deposit", "2000.00", ~D[2025-01-02], %{})
  cash_booking.(cash_sued, "deposit", "2000.00", ~D[2025-01-02], %{})

  {:ok, nord} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash_nord.id,
      name: "Depot Nord"
    })

  {:ok, sued} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash_sued.id,
      name: "Depot Süd"
    })

  helios = new_security.("Helios Solar Systems SE", "XS0000000124", "EUR")
  buy.({nord, cash_nord}, helios, "15", "18.00", ~D[2025-02-12])
  buy.({sued, cash_sued}, helios, "5", "19.20", ~D[2025-03-14])
  :ok = Buckets.set_position_override(owner, sued, helios, [bucket.("Spekulativ").id])
end

# 14j. Ready to try, refused in step 2: a name that would stop resolving. Two
#      securities without an ISIN, one named "… Class B": merging it into the
#      other leaves nothing under its name, so an import naming it would
#      create it again (identity_unresolvable, ADR-0050 §9).
if find_security.("Alder Creek Timber Fund Class B") == nil do
  {:ok, alder} =
    Catalog.create_security(owner, %{
      name: "Alder Creek Timber Fund",
      currency_code: "EUR",
      asset_class: "fund"
    })

  {:ok, alder_b} =
    Catalog.create_security(owner, %{
      name: "Alder Creek Timber Fund Class B",
      currency_code: "EUR",
      asset_class: "fund"
    })

  buy.(demo, alder, "30", "11.20", ~D[2025-03-03])
  buy.(demo, alder_b, "10", "11.40", ~D[2025-04-03])
end

# 14k. Ready to try, refused in step 2: two split ratios on one day. Both
#      copies of Juniper Rail split on 2025-06-02, one 2:1 and one 3:1; the
#      remedy is to delete the split with the wrong ratio.
if security_by_isin.("XS0000000132") == nil do
  juniper = new_security.("Juniper Rail AG", "XS0000000132", "EUR")
  juniper_copy = new_security.("Juniper Rail AG", "XS0000000140", "EUR")
  buy.(demo, juniper, "9", "33.00", ~D[2025-01-21])
  buy.(demo, juniper_copy, "3", "33.40", ~D[2025-02-21])

  for {security, numerator} <- [{juniper, 2}, {juniper_copy, 3}] do
    {:ok, _} =
      Splits.book_split(owner, %{
        security_id: security.id,
        date: ~D[2025-06-02],
        ratio_numerator: numerator,
        ratio_denominator: 1
      })
  end
end

# 14l. Ready to try, refused in step 2: a set balance the amount column cannot
#      hold. A savings-plan buy on the old account was booked without its
#      amount (0.333333333333 shares at 3.333333), and the new account carries
#      a set balance after it: merging the old into the new is refused, naming
#      the set balance and the buy (board 14 ②).
if cash_named.("Sparplan Konto") == nil do
  plan_old = new_cash.("Sparplan Konto (alt)")
  plan_new = new_cash.("Sparplan Konto")
  cash_booking.(plan_old, "deposit", "100.00", ~D[2025-01-02], %{})

  {:ok, plan_depot} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: plan_old.id,
      name: "Sparplan Depot"
    })

  {:ok, fraction_fund} =
    Catalog.create_security(owner, %{
      name: "Birchwood Global Savings Fund",
      isin: "XS0000000157",
      currency_code: "EUR",
      asset_class: "fund"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: plan_depot.id,
      cash_account_id: plan_old.id,
      security_id: fraction_fund.id,
      type: "buy",
      date: ~D[2025-01-10],
      quantity: "0.333333333333",
      price: "3.333333",
      currency_code: "EUR"
    })

  {:ok, _} = Ledger.set_cash_balance(owner, plan_new, %{date: ~D[2025-02-01], amount: "100.00"})
end

# 14m. Step 1 of "Merge into…" on Kestrel Industrial Group NV: three
#      look-alikes, each disabled as a target with its reason — a benchmark,
#      a retired security, and one whose synced quotes are treated as raw
#      while Kestrel has quotes.
for {name, flags} <- [
      {"Kestrel Industrial Group NV Index", %{is_benchmark: true}},
      {"Kestrel Industrial Group NV (alt)", %{is_retired: true}},
      {"Kestrel Industrial Group NV (roh)", %{treat_quotes_as_raw: true}}
    ],
    find_security.(name) == nil do
  {:ok, _} =
    Catalog.create_security(
      owner,
      Map.merge(%{name: name, currency_code: "EUR", asset_class: "equity"}, flags)
    )
end

# 15. The Sprint 17 surfaces (closing act γ, D10: every alarm the batch adds
#     fires on this instance). Each scenario is created only when its first
#     security or account is not there yet, so a re-run adds nothing.
alias Portfolixir.Lifecycle.Delete

trade = fn security, type, quantity, price, date ->
  {:ok, tx} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: security.id,
      type: type,
      date: date,
      quantity: quantity,
      price: price,
      currency_code: "EUR"
    })

  tx
end

delivery = fn security, quantity, date ->
  {:ok, tx} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      security_id: security.id,
      type: "inbound_delivery",
      date: date,
      quantity: quantity,
      currency_code: "EUR"
    })

  tx
end

equity = fn name, ticker ->
  {:ok, security} =
    Catalog.create_security(owner, %{
      name: name,
      ticker_symbol: ticker,
      currency_code: "EUR",
      asset_class: "equity"
    })

  security
end

# 15a. Trades: one held 780 days with a gain (a p. a. figure), one held 600
#      days and sold for nothing (a total loss: no rate, the dash with its
#      reason, "gesamt" on the card).
if find_security.("Wrenfield Gardens AG") == nil do
  wrenfield = equity.("Wrenfield Gardens AG", "WRG")
  trade.(wrenfield, "buy", "20", "50.00", Date.add(today, -900))
  trade.(wrenfield, "sell", "20", "71.00", Date.add(today, -120))

  tamarisk = equity.("Tamarisk Mining Ltd", "TMS")
  trade.(tamarisk, "buy", "10", "40.00", Date.add(today, -700))
  trade.(tamarisk, "sell", "10", "0", Date.add(today, -100))
end

# 15b. Sells with no matched buy: shares from an inbound delivery sold whole,
#      and a sale larger than the shares bought, its remainder delivered in
#      (the matched part is a trade row, the rest is named).
if find_security.("Saltmarsh Logistics SE") == nil do
  saltmarsh = equity.("Saltmarsh Logistics SE", "SLS")
  delivery.(saltmarsh, "15", Date.add(today, -300))
  trade.(saltmarsh, "sell", "15", "22.00", Date.add(today, -60))

  brightwater = equity.("Brightwater Utilities plc", "BWU")
  trade.(brightwater, "buy", "10", "30.00", Date.add(today, -500))
  delivery.(brightwater, "3", Date.add(today, -450))
  trade.(brightwater, "sell", "13", "33.00", Date.add(today, -40))
end

# 15c. A sale no stored rate converts: a USD round-trip in a USD depot (the
#      seed never stores a USD rate, step 4), left out of the trades and named
#      on the card and in the facet.
if depot_named.("US Depot") == nil do
  {:ok, us_cash} =
    Portfolios.create_cash_account(owner, %{
      portfolio_id: portfolio.id,
      name: "US Broker",
      currency_code: "USD"
    })

  {:ok, us_depot} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: us_cash.id,
      name: "US Depot"
    })

  {:ok, harborline} =
    Catalog.create_security(owner, %{
      name: "Harborline Freight Inc",
      ticker_symbol: "HBLF",
      currency_code: "USD",
      asset_class: "equity"
    })

  for {type, price, back} <- [{"buy", "30.00", 400}, {"sell", "36.00", 30}] do
    {:ok, _} =
      Ledger.create_transaction(owner, %{
        portfolio_id: portfolio.id,
        securities_account_id: us_depot.id,
        cash_account_id: us_cash.id,
        security_id: harborline.id,
        type: type,
        date: Date.add(today, -back),
        quantity: "10",
        price: price,
        currency_code: "USD"
      })
  end
end

# 15d. Merge chains for the merge list: a cash account merged into one that
#      a later merge took away ("now in …"), and a depot merged into one
#      deleted since ("a depot deleted since"), the second run by the agent.
if cash_named.("Festgeld (alt)") == nil and cash_named.("Festgeld Plus") == nil do
  fixed_old = new_cash.("Festgeld (alt)")
  fixed = new_cash.("Festgeld")
  fixed_plus = new_cash.("Festgeld Plus")
  cash_booking.(fixed_old, "deposit", "400.00", ~D[2025-05-02], %{})
  cash_booking.(fixed, "deposit", "600.00", ~D[2025-05-05], %{})

  for {source, target, actor} <- [
        {fixed_old, fixed, owner},
        {fixed, fixed_plus, Actor.api_token_rw("review seed")}
      ] do
    {:ok, preview} = Lifecycle.preview_cash_merge(source.id, target.id)

    {:ok, _record, :applied} =
      Lifecycle.merge_cash_account(actor, source.id, target.id, %{
        plan_digest: preview.plan_digest,
        collapse_key_equal: false
      })
  end

  {:ok, spare_old} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: fixed_plus.id,
      name: "Depot Reserve (alt)"
    })

  {:ok, spare} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: fixed_plus.id,
      name: "Depot Reserve"
    })

  {:ok, preview} = Lifecycle.preview_depot_merge(spare_old.id, spare.id)

  {:ok, _record, :applied} =
    Lifecycle.merge_depot(owner, spare_old.id, spare.id, %{plan_digest: preview.plan_digest})

  {:ok, _deleted} = Delete.remove(owner, Portfolios.get_securities_account(spare.id))
  IO.puts("merges: Festgeld chain and a depot merged into one deleted since")
end

# 15e. Manual quotes for the release dialog: seven stretches of manual closes
#      between provider closes on a security the sync can fetch (a ticker;
#      the chips name the cut), a provider-linked one without a ticker (the
#      dialog warns the days stay empty), and a single manual close (one
#      chip, a singular result). Provider closes come through the quote sync
#      itself, from an offline adapter defined here (no network; ADR-0017
#      leaves the unjournaled writer to the sync alone). The quote
#      seed above prices every security with manual closes on every run, so
#      — like the stale surface in step 1 — each run releases what it wrote
#      and writes the three patterns again (journaled, as a release is).
defmodule ReviewSeed.OfflineQuotes do
  @moduledoc false
  # The review seed's provider: a close of 18.40 on each of the last 140
  # days, returned without a network call, stored by the sync's own writer.
  @behaviour Portfolixir.Catalog.QuoteSync.Provider

  @impl true
  def id, do: :review_seed

  @impl true
  def fetch(_security, _opts) do
    today = Date.utc_today()

    {:ok,
     for(back <- 140..1//-1, do: %{date: Date.add(today, -back), close: Decimal.new("18.40")})}
  end
end

quoted = fn name, attrs ->
  case find_security.(name) do
    nil ->
      {:ok, security} =
        Catalog.create_security(
          owner,
          Map.merge(
            %{
              name: name,
              currency_code: "EUR",
              asset_class: "equity",
              provider: "portfolio_performance"
            },
            attrs
          )
        )

      security

    security ->
      security
  end
end

sable = quoted.("Sable Point Energy ASA", %{ticker_symbol: "SPE"})
linden = quoted.("Linden Bay Bond 2029", %{asset_class: "bond"})
corvid = quoted.("Corvid Analytics AG", %{ticker_symbol: "CVA"})

for security <- [sable, linden, corvid] do
  {:ok, _} =
    Catalog.release_manual_quotes(owner, security.id, Date.add(today, -500), Date.add(today, 1))
end

%{status: :ok} =
  Portfolixir.Catalog.QuoteSync.sync_security(sable,
    adapter_for: %{"portfolio_performance" => ReviewSeed.OfflineQuotes}
  )

{:ok, _} =
  Catalog.upsert_quotes(
    owner,
    sable.id,
    for k <- 0..6, offset <- if(k == 6, do: [0], else: [0, 1]) do
      %{date: Date.add(today, -130 + 18 * k + offset), close: "19.10"}
    end
  )

{:ok, _} =
  Catalog.upsert_quotes(owner, linden.id, [
    %{date: Date.add(today, -20), close: "98.75"},
    %{date: Date.add(today, -19), close: "98.80"}
  ])

{:ok, _} =
  Catalog.upsert_quotes(owner, corvid.id, [%{date: Date.add(today, -9), close: "64.20"}])

# 16. The Sprint 19 PR α surfaces (Sprint 15 plan D-10: the stories extend
#     this seed with what they change). Each scenario is created only when its
#     account, security or portfolio is not there yet; the quotes, which the
#     quote seed above rewrites on every run, are put back on every run. Every
#     booking or first rate that moves the Demo Depot's return lies more than
#     90 days back, so the 90-day volatility rule of step 11 keeps its state. M6 (#1081) needs
#     nothing new: the USD cash with no rate (step 4) and the delivered
#     position with no price (step 2) are what the Overview's note under the
#     "Alles" card names.

# 16a. M3 (#1055): "Tagesgeld CHF" receives 2,000.00 CHF four weeks before
#      CHF's first stored rate, counts zero until that rate, and then brings
#      its whole balance into "Currency effect on cash". Wealth's contribution
#      table names it for any period covering both days (the default, one
#      year): "zählte an einigen Tagen … null" and "Mit dem ersten
#      Wechselkurs am …". The first rate is stored here, sixteen weeks back,
#      before step 12's; a database seeded long ago that already holds an
#      older CHF rate keeps it, and the deposit moves before that one.
if cash_named.("Tagesgeld CHF") == nil do
  planned_first_rate = Date.add(today, -112)

  first_rate =
    case Fx.series("CHF", ~D[1900-01-01]) do
      [%{date: earliest} | _] -> Enum.min([earliest, planned_first_rate], Date)
      [] -> planned_first_rate
    end

  if first_rate == planned_first_rate do
    {:ok, _} =
      Fx.upsert_many([
        %{
          base_currency: "EUR",
          quote_currency: "CHF",
          date: first_rate,
          rate: "0.94",
          source: "manual"
        }
      ])
  end

  {:ok, franc_cash} =
    Portfolios.create_cash_account(owner, %{
      portfolio_id: portfolio.id,
      name: "Tagesgeld CHF",
      currency_code: "CHF"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: franc_cash.id,
      type: "deposit",
      date: Date.add(first_rate, -28),
      gross_amount: "2000.00",
      currency_code: "CHF"
    })
end

# 16b. M4 (#1051): a USD-priced security bought through the EUR Demo Cash,
#      recorded as WorldFixtures.cross_trade! records one: 40 at 25.00 USD
#      (1,000.00 USD) settled at 920.00 EUR, fees 7.50 and taxes 2.50 EUR,
#      930.00 EUR paid. The seed never stores a USD rate (step 4), so this is
#      ADR-0051 §5's no-rate row: the contribution table carries the 10.00
#      EUR of fees and taxes as the position's costs, and names the position
#      as counting zero. (Step 12's CHF buy is the converted path, fees only.)
if find_security.("Larkspur Robotics Inc") == nil do
  {:ok, larkspur} =
    Catalog.create_security(owner, %{
      name: "Larkspur Robotics Inc",
      ticker_symbol: "LKRB",
      currency_code: "USD",
      asset_class: "equity"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: larkspur.id,
      type: "buy",
      date: Date.add(today, -150),
      quantity: "40",
      price: "25.00",
      fees: "7.50",
      taxes: "2.50",
      currency_code: "USD",
      security_amount: "1000.00",
      settlement_amount: "920.00",
      settlement_fx_rate: "0.92",
      gross_amount: "930.00"
    })
end

larkspur = find_security.("Larkspur Robotics Inc")

# 16c. M5 (#1048): a second portfolio whose base currency is USD, holding
#      Harborline Freight Inc (step 15c's, sold out of the EUR portfolio) and
#      Larkspur (16b's, so held in a EUR and a USD portfolio). Both are filed
#      in the Strategies tree, so the classification screen's EUR result
#      leaves both out and names them: Harborline with its native cost
#      ("Einstand 1.500,00 USD"), Larkspur, excluded whole, with the reason
#      its EUR slice gives. Not in Platforms: step 13's position targets
#      would grow an untargeted row.
usd_portfolio =
  case Enum.find(Portfolios.list_portfolios(), &(&1.name == "Dollar Depot")) do
    nil ->
      {:ok, created} =
        Portfolios.create_portfolio(owner, %{name: "Dollar Depot", base_currency_code: "USD"})

      {:ok, dollar_cash} =
        Portfolios.create_cash_account(owner, %{
          portfolio_id: created.id,
          name: "Dollar Cash",
          currency_code: "USD"
        })

      {:ok, dollar_depot} =
        Portfolios.create_securities_account(owner, %{
          portfolio_id: created.id,
          cash_account_id: dollar_cash.id,
          name: "Dollar Depot"
        })

      {:ok, _} =
        Ledger.create_transaction(owner, %{
          portfolio_id: created.id,
          cash_account_id: dollar_cash.id,
          type: "deposit",
          date: Date.add(today, -200),
          gross_amount: "3000.00",
          currency_code: "USD"
        })

      harborline = find_security.("Harborline Freight Inc")

      for {security, quantity, price, back} <- [
            {harborline, "50", "30.00", 180},
            {larkspur, "20", "25.00", 170}
          ] do
        {:ok, _} =
          Ledger.create_transaction(owner, %{
            portfolio_id: created.id,
            securities_account_id: dollar_depot.id,
            cash_account_id: dollar_cash.id,
            security_id: security.id,
            type: "buy",
            date: Date.add(today, -back),
            quantity: quantity,
            price: price,
            currency_code: "USD"
          })
      end

      created

    existing ->
      existing
  end

core = Enum.find(Classifications.list_categories(strategies.id), &(&1.name == "Global Core"))
quality = Enum.find(Classifications.list_categories(strategies.id), &(&1.name == "Quality"))
harborline = find_security.("Harborline Freight Inc")

{:ok, _} = Classifications.assign_security(owner, harborline.id, strategies.id, core.id)
{:ok, _} = Classifications.assign_security(owner, larkspur.id, strategies.id, quality.id)

# Today's closes, after the quote seed: the USD holdings are priced in USD
# (no rate converts them), so neither is valued by its last trade.
for {security, close} <- [{harborline, "33.00"}, {larkspur, "27.50"}] do
  {:ok, _} = Catalog.upsert_quotes(owner, security.id, [%{date: today, close: close}])
end

# 16d. M7 (#1068): three bonds priced on two scales, all held in the Demo
#      Depot more than a year back, so Wealth names them and the Overview's
#      data-quality line counts them ("3 Anleihen auf zwei Skalen bepreist").
#      Forward: quotes near 100 beside a booked price per unit near 1 — the
#      failure the note describes, a Portfolio Performance export that
#      booked the nominal as the quantity at a price per unit: 50.00 EUR of
#      nominal bought at 98.5 % is 50 pieces at 0.985, 49.25 EUR paid. The
#      cash is right; the value counts a hundred times too high (50 × 97.25),
#      and the bond page shows a 5,000.00 EUR nominal, which is what the
#      note's "check the quantity against the nominal on the statement"
#      finds. The nominals are small on purpose: the two forward bonds add
#      about 10,000 EUR to every total, which leaves the demo's figures
#      readable. Reverse: quotes near 1 (at most 5) beside a booked price
#      near 100. Unclassed: no asset class, stored or inferred, but a coupon
#      and a maturity date, on two scales forward the same way, which
#      carries the "ohne Anlageklasse" badge. A deposit of 1,100.00 EUR ten
#      days earlier covers the three buys (1,083.80 EUR).
bonds = [
  %{
    name: "Kestrel Anleihe 2030 2,75%",
    terms: %{asset_class: "bond", coupon_rate: "2.75", maturity_date: ~D[2030-05-15]},
    quantity: "50",
    price: "0.985",
    closes: ["97.10", "97.25"]
  },
  %{
    name: "Birkenhain Wasser Anleihe 2029 1,50%",
    terms: %{asset_class: "bond", coupon_rate: "1.50", maturity_date: ~D[2029-09-30]},
    quantity: "10",
    price: "98.50",
    closes: ["0.9820", "0.9850"]
  },
  %{
    name: "Ostsee Logistik 4,10% 2028/2033",
    terms: %{coupon_rate: "4.10", maturity_date: ~D[2033-03-31]},
    quantity: "50",
    price: "0.991",
    closes: ["98.80", "99.10"]
  }
]

if find_security.("Kestrel Anleihe 2030 2,75%") == nil do
  bond_date = Date.add(today, -400)

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash.id,
      type: "deposit",
      date: Date.add(bond_date, -10),
      gross_amount: "1100.00",
      currency_code: "EUR"
    })

  for %{name: name, terms: terms, quantity: quantity, price: price} <- bonds do
    {:ok, security} =
      Catalog.create_security(
        owner,
        Map.merge(%{name: name, currency_code: "EUR", coupon_frequency: "annual"}, terms)
      )

    {:ok, _} =
      Ledger.create_transaction(owner, %{
        portfolio_id: portfolio.id,
        securities_account_id: depot.id,
        cash_account_id: cash.id,
        security_id: security.id,
        type: "buy",
        date: bond_date,
        quantity: quantity,
        price: price,
        currency_code: "EUR"
      })
  end
end

# The quote seed priced every bond near its booked price on this run, which
# ends both findings: its closes are released and the two scales written
# back, one close on the buy day and one yesterday.
for %{name: name, closes: [opening, latest]} <- bonds do
  security = find_security.(name)

  bought =
    security.id
    |> Ledger.list_transactions_for_security()
    |> Enum.filter(&(&1.type == "buy"))
    |> Enum.map(& &1.date)
    |> Enum.min(Date)

  {:ok, _} =
    Catalog.release_manual_quotes(owner, security.id, Date.add(today, -1000), Date.add(today, 1))

  {:ok, _} =
    Catalog.upsert_quotes(owner, security.id, [
      %{date: bought, close: opening},
      %{date: Date.add(today, -1), close: latest}
    ])
end

IO.puts("Sprint 19 surfaces: Tagesgeld CHF, Larkspur, #{usd_portfolio.name}, three bonds")

# 17. The Sprint 21 security surfaces (amendment D-12: each S story that
#     draws on a page adds its shape here). Each scenario is created only
#     when its row is not there yet, so a re-run adds nothing. The agent is
#     an API token, as Actor.author/1 reads it. Every booking that moves the
#     Demo Depot's return lies more than 90 days back (step 16's note), and
#     the one close written beside today's repeats the earlier one.
agent = Actor.api_token_rw("review seed")

# 17a. H14: a rule the operator created and the agent renamed. Its version
#      stays the operator's; its name carries the Agent mark on Wealth ->
#      Risk and in the rule dialog (name_author agent).
if rule_named.("Barreserve höchstens 30 %", nil) == nil do
  unnamed =
    seed_rule.(
      "Barobergrenze",
      nil,
      %{subject_type: "cash", measure: "weight", kind: "cap", threshold: "30", severity: "warn"},
      Date.add(today, -30)
    )

  {:ok, _} = PolicyRules.rename_rule(agent, unnamed, %{name: "Barreserve höchstens 30 %"})
end

# 17b. K12: a statement the agent recorded, for a second institution in the
#      same tax year: the Tax page reads "recorded · Agent", and the trim
#      budget's basis line marks the institution (agent_institutions).
unless Enum.any?(Tax.list_snapshots(), &(&1.institution == "Beispiel Direktbank")) do
  {:ok, _} =
    Tax.create_snapshot(
      agent,
      %{
        institution: "Beispiel Direktbank",
        holder: "Owner",
        tax_year: today.year - 1,
        as_of: Date.new!(today.year - 1, 12, 31),
        taxable_income: Decimal.new("380.00"),
        allowance_granted: Decimal.new("0"),
        allowance_used: Decimal.new("0"),
        loss_pot_equities: Decimal.new("0"),
        loss_pot_other: Decimal.new("0"),
        loss_carryforward_prior_years: Decimal.new("0"),
        withholding_tax_pot: Decimal.new("0"),
        withholding_tax_credited: Decimal.new("0"),
        capital_gains_tax_withheld: Decimal.new("95.00"),
        solidarity_surcharge_withheld: Decimal.new("5.22"),
        church_tax_withheld: Decimal.new("0")
      },
      today: today
    )
end

# 17c. K11: ready to try, a merge whose two sides both closed trades. Each
#      copy of Thornbury Water Fund bought 10 and sold 5; pooled into one
#      queue, the target's May sale closes the source's older January lot
#      (5 x 105 - 5 x 100 = +25 instead of 5 x 105 - 5 x 110 = -25), so the
#      preview's fifo_realized states 2025 for both sides and a change of
#      +50, in the realized result and the open lots' cost alike.
if security_by_isin.("XS0000000165") == nil do
  source = new_security.("Thornbury Water Fund", "XS0000000165", "EUR")
  target = new_security.("Thornbury Water Fund", "XS0000000173", "EUR")
  trade.(source, "buy", "10", "100.00", ~D[2025-01-06])
  trade.(target, "buy", "10", "110.00", ~D[2025-02-03])
  trade.(source, "sell", "5", "120.00", ~D[2025-04-07])
  trade.(target, "sell", "5", "105.00", ~D[2025-05-05])
end

# 17d. K07: an income booking with no rate path to the base currency. A USD
#      dividend on Harborline (step 15c) into the US Broker account of the
#      EUR Demo Depot; the seed stores no USD rate (step 4), so the income
#      report leaves it out of every total and names it under excluded.
harborline_paid? =
  harborline.id
  |> Ledger.list_transactions_for_security()
  |> Enum.any?(&(&1.type == "dividend"))

unless harborline_paid? do
  us_depot = depot_named.("US Depot")

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: us_depot.id,
      cash_account_id: us_depot.cash_account_id,
      security_id: harborline.id,
      type: "dividend",
      date: Date.add(today, -200),
      quantity: "10",
      gross_amount: "4.00",
      currency_code: "USD"
    })
end

# 17e. K09: a split held across two portfolios. Wexmoor Instruments AG is
#      bought in the Demo Depot and in a second EUR portfolio, "Family
#      Depot", then split 2:1: the split flow books one row in each, and
#      both holdings double (20 and 12 shares), as does every open lot of
#      the security's one FIFO queue.
if find_security.("Wexmoor Instruments AG") == nil do
  wexmoor = equity.("Wexmoor Instruments AG", "WXI")
  trade.(wexmoor, "buy", "10", "40.00", Date.add(today, -400))

  {:ok, family} =
    Portfolios.create_portfolio(owner, %{name: "Family Depot", base_currency_code: "EUR"})

  {:ok, family_cash} =
    Portfolios.create_cash_account(owner, %{
      portfolio_id: family.id,
      name: "Family Cash",
      currency_code: "EUR"
    })

  {:ok, family_depot} =
    Portfolios.create_securities_account(owner, %{
      portfolio_id: family.id,
      cash_account_id: family_cash.id,
      name: "Family Depot"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: family.id,
      cash_account_id: family_cash.id,
      type: "deposit",
      date: Date.add(today, -390),
      gross_amount: "500.00",
      currency_code: "EUR"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: family.id,
      securities_account_id: family_depot.id,
      cash_account_id: family_cash.id,
      security_id: wexmoor.id,
      type: "buy",
      date: Date.add(today, -380),
      quantity: "6",
      price: "41.00",
      currency_code: "EUR"
    })

  {:ok, [_, _]} =
    Splits.book_split(owner, %{
      security_id: wexmoor.id,
      date: Date.add(today, -200),
      ratio_numerator: 2,
      ratio_denominator: 1
    })

  {:ok, _} =
    Catalog.upsert_quotes(owner, wexmoor.id, [
      %{date: Date.add(today, -199), close: "20.40"},
      %{date: today, close: "20.40"}
    ])
end

# 17f. α8 (#1195, plan D-14): twin names. "Rücklage" and "Rücklage Giro"
#      arrive by a Portfolio Performance import into the Demo Depot (a
#      deposit, a transfer between them and an interest payment); then
#      "RÜCKLAGE", a cash account whose name differs from "Rücklage" only in
#      letter case, is created by hand, empty. Names compare exactly (#973),
#      so the two are two accounts. The walkthrough drops the same three rows
#      with "Rücklage" written "RÜCKLAGE": no booking was imported under that
#      name while "Rücklage Giro" has, so the row is withheld; the dry run
#      books its rows on the empty twin, where they count new, so it stays
#      withheld once the dry run answers. Dropped unchanged, the file asks
#      nothing.
if cash_named.("RÜCKLAGE") == nil do
  twin_rows = [
    %{
      "type" => "DEPOSIT",
      "account" => "Rücklage Giro",
      "date" => Date.to_iso8601(Date.add(today, -150)),
      "currency" => "EUR",
      "amount" => Jason.Fragment.new("800.00")
    },
    %{
      "type" => "CASH_TRANSFER",
      "account" => "Rücklage Giro",
      "otherAccount" => "Rücklage",
      "date" => Date.to_iso8601(Date.add(today, -145)),
      "currency" => "EUR",
      "amount" => Jason.Fragment.new("600.00")
    },
    %{
      "type" => "INTEREST",
      "account" => "Rücklage",
      "date" => Date.to_iso8601(Date.add(today, -120)),
      "currency" => "EUR",
      "amount" => Jason.Fragment.new("1.20")
    }
  ]

  unless cash_named.("Rücklage") do
    {:ok, twin_preview} =
      Imports.parse_portfolio_performance(
        Jason.encode!(%{"version" => 1, "transactions" => twin_rows}),
        filename: "twin_names.json"
      )

    {:ok, _} = Imports.apply(twin_preview, %{portfolio_id: portfolio.id})
  end

  {:ok, _} =
    Portfolios.create_cash_account(owner, %{
      portfolio_id: portfolio.id,
      name: "RÜCKLAGE",
      currency_code: "EUR"
    })
end

IO.puts("Sprint 21 surfaces: an agent-named rule and statement, Thornbury, Wexmoor, twin names")

# 18. Sprint 21 PR 1, the money surfaces (plan D-14: each story that needs a
#     shape for the round trips adds it here).
#
# α4 (#928): a bond with a coupon, round trip 2. ADR-0051's I12 history is
# imported into a portfolio of its own, "Anleihen", from
# priv/demo/pp_json_bond_coupon_demo.json: the coupon keeps its bond. Over
# 01.01.2026 – 30.06.2026 Wealth's contribution table reads the bond 525,00
# EUR (Erträge 400,00) and Zinsen 1,10 EUR, the result 526,10 EUR, in a
# view of the portfolio alone (the README says how). The Imports page books
# into the default portfolio (ADR-0024), so the second-drop check is made
# there: the file's first drop books into Demo Depot, a second books
# nothing, and neither does priv/demo/pp_json_bond_coupon_reexport_demo.json,
# the coupon at 09:31 instead of 09:30. Like the demo import, it either ran
# or it did not, and the portfolio's own ledger says which.
anleihen =
  case Enum.find(Portfolios.list_portfolios(), &(&1.name == "Anleihen")) do
    nil ->
      {:ok, p} =
        Portfolios.create_portfolio(owner, %{name: "Anleihen", base_currency_code: "EUR"})

      p

    p ->
      p
  end

if Ledger.list_transactions(portfolio_id: anleihen.id) == [] do
  body = File.read!("priv/demo/pp_json_bond_coupon_demo.json")

  {:ok, preview} =
    Imports.parse_portfolio_performance(body, filename: "pp_json_bond_coupon_demo.json")

  {:ok, _result} = Imports.apply(preview, %{portfolio_id: anleihen.id})

  coupon_bond = find_security.("Larkspur Rail AG 4,00 % Anleihe 2031")

  {:ok, _} =
    Catalog.upsert_quotes(owner, coupon_bond.id, [
      %{date: ~D[2025-12-31], close: "99.00"},
      %{date: ~D[2026-06-30], close: "100.25"}
    ])
end

IO.puts("Sprint 21 money surfaces: Anleihen, a bond with a coupon")

# 19. Sprint 21 α3 (#1198, D-14; the ADR-0015 amendment of 2026-10-09): a
#     dollar security imported from a EUR account and sold by hand, round
#     trip 1 of the plan's D-1, in a portfolio of its own. The seed never
#     stores a USD rate (step 4), so the dollar is a Canadian one: a
#     Portfolio Performance file buys 10 "Kestrel Bay Resources Inc." (CAD)
#     for 806.00 EUR (fee 5.00, tax 1.00) with 1 EUR = 1.25 CAD stored, so
#     the import stores its legs (800.00 EUR, 1,000.00 CAD, 0.800000), and a
#     hand-booked sale of the 10 at 120 CAD settles 960.00 EUR, fee 3.00 EUR:
#     the closed trade reads 188.75 CAD = 151.00 EUR = 957.00 - 806.00.
#     Beside it, the board 09 shape (pick N8): "Arbolia Inc." (USD) bought
#     by the same file with no USD rate stored, so no legs, and sold by hand
#     in USD: its closed trade is not convertible, named on its Trades tab,
#     on the Trades facet and on the Overview card. The file is imported
#     only into an empty portfolio and each sale booked only once, so a
#     re-run adds nothing.
round_trip_bought = Date.add(today, -200)
round_trip_sold = Date.add(today, -120)

{:ok, _} =
  Fx.upsert_many(
    for date <- [round_trip_bought, round_trip_sold] do
      %{base_currency: "EUR", quote_currency: "CAD", date: date, rate: "1.25", source: "manual"}
    end
  )

round_trip =
  case Enum.find(Portfolios.list_portfolios(), &(&1.name == "Round Trip Depot")) do
    nil ->
      {:ok, p} =
        Portfolios.create_portfolio(owner, %{name: "Round Trip Depot", base_currency_code: "EUR"})

      p

    p ->
      p
  end

if Ledger.list_transactions(portfolio_id: round_trip.id) == [] do
  purchase = fn name, isin, ticker, currency ->
    %{
      "type" => "PURCHASE",
      "account" => "Round Trip Cash",
      "portfolio" => "Round Trip Depot",
      "date" => Date.to_iso8601(round_trip_bought),
      "time" => "10:00",
      "currency" => "EUR",
      "amount" => 806.0,
      "shares" => 10.0,
      "security" => %{"name" => name, "isin" => isin, "ticker" => ticker, "currency" => currency},
      "units" => [%{"type" => "FEE", "amount" => 5.0}, %{"type" => "TAX", "amount" => 1.0}]
    }
  end

  body =
    Jason.encode!(%{
      "version" => 1,
      "transactions" => [
        %{
          "type" => "DEPOSIT",
          "account" => "Round Trip Cash",
          "date" => Date.to_iso8601(round_trip_bought),
          "currency" => "EUR",
          "amount" => 2000.0
        },
        purchase.("Kestrel Bay Resources Inc.", "CA00KESTREL3", "KBR", "CAD"),
        purchase.("Arbolia Inc.", "US0ARBOLIA15", "ARBL", "USD")
      ]
    })

  {:ok, preview} = Imports.parse_portfolio_performance(body, filename: "round_trip.json")
  {:ok, _result} = Imports.apply(preview, %{portfolio_id: round_trip.id})
end

for name <- ["Kestrel Bay Resources Inc.", "Arbolia Inc."],
    %{} = security <- [find_security.(name)],
    [buy] <- [Ledger.list_transactions(portfolio_id: round_trip.id, security_id: security.id)] do
  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: round_trip.id,
      securities_account_id: buy.securities_account_id,
      cash_account_id: buy.cash_account_id,
      security_id: security.id,
      type: "sell",
      date: round_trip_sold,
      quantity: "10",
      price: "120",
      fees: "3.00",
      currency_code: security.currency_code,
      security_amount: "1200",
      settlement_amount: "960.00",
      settlement_fx_rate: "0.8",
      gross_amount: "957.00"
    })
end

IO.puts("Sprint 21 α3: Kestrel Bay (188.75 CAD = 151.00 EUR), Arbolia (not convertible)")

# 20. Sprint 21 γ2 (#1112, board 02, pick N7 A; plan D-14): a held
#     security whose booking contradicts its quote of that day, so a
#     security's Overview carries the implausible-quote note beside the
#     two-scales bonds of step 16d (whose reverse bond carries the reverse
#     note). "Tamarisk Systems Inc." (EUR) is quoted right, around 41.20,
#     and booked wrong: 10 bought at 4.12 in the Demo Depot 150 days back, a
#     price typed a place off, a tenth of the day's close. The quotes are
#     right so that no stored close moves the Demo Depot's value history: a
#     wrong close there lowered the depot's 1J return for good (measured on
#     the test database, 9.31 % without this step, 3.91 % with a close ten
#     times the booking, 9.30 % with this shape), since the spike day counts
#     as a small gain and the day after as a fall. A deposit of 41.20 EUR
#     the same day pays for it. Created only when the security is not there
#     yet, quotes with it, so a re-run adds nothing.
if find_security.("Tamarisk Systems Inc.") == nil do
  bought_on = Date.add(today, -150)

  {:ok, tamarisk} =
    Catalog.create_security(owner, %{
      name: "Tamarisk Systems Inc.",
      ticker_symbol: "TMSK",
      currency_code: "EUR",
      asset_class: "equity"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      cash_account_id: cash.id,
      type: "deposit",
      date: bought_on,
      gross_amount: "41.20",
      currency_code: "EUR"
    })

  {:ok, _} =
    Ledger.create_transaction(owner, %{
      portfolio_id: portfolio.id,
      securities_account_id: depot.id,
      cash_account_id: cash.id,
      security_id: tamarisk.id,
      type: "buy",
      date: bought_on,
      quantity: "10",
      price: "4.12",
      currency_code: "EUR"
    })

  {:ok, _} =
    Catalog.upsert_quotes(owner, tamarisk.id, [
      %{date: bought_on, close: "41.20"},
      %{date: Date.add(bought_on, 1), close: "41.30"},
      %{date: Date.add(today, -1), close: "41.80"}
    ])
end

IO.puts("Sprint 21 γ2: Tamarisk Systems Inc. (a booking a tenth of its quote)")

# 21. Sprint 26 V3 (I18 modes 1 and 2, FR-50; board
#     ux-design-2026-11-06-sprint26-i18): "After the sale" on Cash flow →
#     Trades reads each sale against the closes around it, and the seed
#     stored none, so every span read "no start close". Three sales of step
#     15 (Wrenfield Gardens AG, Brightwater Utilities plc, Saltmarsh
#     Logistics SE) and the flagged benchmark "Kestrel Industrial Group NV
#     Index" (step 14m) get a weekday close from a few days before the
#     sale up to today: SYNTHETIC closes on a straight synthetic path, no
#     real price. The sold securities are no longer held, so no value
#     history moves. Each series is written only while the security has no
#     close at all, and anchored on the sale booking's own date, so a
#     re-run on a later day writes nothing. The other sales keep the read's
#     own reasons (no start close, no exchange rate).
synthetic_closes = fn security, from, start_close, daily_drift ->
  if Portfolixir.Catalog.Quotes.latest(security.id) == nil do
    rows =
      for day <- Date.range(Date.add(from, -5), today),
          Date.day_of_week(day) <= 5 do
        days = Decimal.new(Date.diff(day, from))
        factor = Decimal.add(1, Decimal.mult(days, Decimal.new(daily_drift)))
        close = start_close |> Decimal.new() |> Decimal.mult(factor) |> Decimal.round(2)
        %{date: day, close: close}
      end

    {:ok, _} = Catalog.upsert_quotes(owner, security.id, rows)
  end
end

sale_day = fn security ->
  security.id
  |> Ledger.list_transactions_for_security()
  |> Enum.filter(&(&1.type == "sell"))
  |> Enum.map(& &1.date)
  |> Enum.min(Date, fn -> nil end)
end

hindsight_sales =
  for {name, start_close, drift} <- [
        {"Wrenfield Gardens AG", "70.60", "0.0006"},
        {"Brightwater Utilities plc", "32.80", "0.0009"},
        {"Saltmarsh Logistics SE", "22.10", "-0.0012"}
      ],
      security = find_security.(name),
      security != nil,
      day = sale_day.(security),
      day != nil do
    synthetic_closes.(security, day, start_close, drift)
    day
  end

case {find_security.("Kestrel Industrial Group NV Index"), hindsight_sales} do
  {%{} = index, [_ | _] = days} ->
    synthetic_closes.(index, Enum.min(days, Date), "100.00", "0.0003")

  _missing ->
    :ok
end

IO.puts("Sprint 26 V3: synthetic closes around three sales and the benchmark index")

# 22. Predictions (issue 1435, Sprint 29 L2; board
#     ux-design-2026-11-12-sprint29/06-control-bar, inventory §1 row 9):
#     Vermögen → Prognosen shows its author and model chips only once a
#     prediction is recorded, and the seed recorded none, so the walks never
#     reached that bar. Two open predictions on the held timber position,
#     SYNTHETIC: one the operator's, one an agent's with a model, so both
#     chip families render. Written only while no prediction exists, so a
#     re-run adds nothing.
if Portfolixir.Predictions.list_predictions() == [] do
  for {actor, attrs} <- [
        {owner, %{"probability" => "0.60", "resolves_on" => Date.add(today, 60)}},
        {Actor.api_token_rw("review-agent"),
         %{
           "probability" => "0.55",
           "direction" => "underperform",
           "model" => "model-synthetic-1",
           "resolves_on" => Date.add(today, 90)
         }}
      ] do
    attrs =
      %{"security_id" => timber.id, "direction" => "outperform", "benchmark" => "rate:0"}
      |> Map.merge(attrs)
      |> Map.update!("resolves_on", &Date.to_iso8601/1)

    {:ok, _prediction} = Portfolixir.Predictions.create_prediction(actor, attrs)
  end

  IO.puts("Sprint 29 L2: two open predictions, one an agent's with a model")
end

# 23. A crash window (issue 1435, Sprint 29 L3 with C6; board
#     ux-design-2026-11-12-sprint29/06-control-bar): Wealth › Risk's
#     Crashes section shows its bar of labelled controls (Fenster, Liste,
#     Wertpapiere) only once a window exists, and the seed chose no crash
#     benchmark and drew no window, so the walk never reached that bar. One
#     manual window, SYNTHETIC: named „Synthetic dip“, from 40 days ago to
#     its low 20 days ago. Written only while no manual window exists, so a
#     re-run adds nothing.
if Portfolixir.Crashes.list_windows().manual == [] do
  {:ok, _window} =
    Portfolixir.Crashes.create_manual_window(owner, %{
      "name" => "Synthetic dip",
      "start" => Date.to_iso8601(Date.add(today, -40)),
      "trough" => Date.to_iso8601(Date.add(today, -20))
    })

  IO.puts("Sprint 29 L3: one manual crash window")
end

# 24. A coin with halving cycles (FR-58, Sprint 29 Lane H; ADR-0059 §4,
#     ADR-0060; board ux-design-2026-11-12-sprint29/07): the cycle chart,
#     its bands and the Übersicht's card „‹Name›-Zyklus“ show only for a
#     security bound to a halving chain with at least two confirmed
#     halvings, and the seed bound none, so L5's walk of the open prose
#     never reached them. One coin, SYNTHETIC: „Ferncoin“, bound to
#     Litecoin, a chain without a source, so its halvings are entered by
#     hand as events (no network); four confirmed and the next one as an
#     estimated window, and a few closes per window on a synthetic path,
#     the last a month ago, so its bands run past today. Written only
#     while no security of that name exists, so a re-run adds nothing.
if find_security.("Ferncoin") == nil do
  {:ok, coin} =
    Catalog.create_security(owner, %{
      name: "Ferncoin",
      currency_code: "USD",
      asset_class: "crypto"
    })

  {:ok, coin} = Catalog.update_security(owner, coin, %{halving_chain: "litecoin"})
  interval = Portfolixir.Chains.Registry.halving_interval(:litecoin)
  # The last close a month before today; every date counts back from it.
  last_close = Date.add(today, -30)
  on = fn days_before_last -> Date.add(last_close, -days_before_last) end

  for {k, days_before_last, confirmed} <- [
        {1, 2668, true},
        {2, 1938, true},
        {3, 1207, true},
        {4, 477, true},
        {5, -249, false}
      ] do
    timing =
      if confirmed,
        do: %{"timing" => "exact", "source_quality" => "secondary_multi"},
        else: %{
          "timing" => "window",
          "date_end" => Date.to_iso8601(Date.add(on.(days_before_last), 25)),
          "source_quality" => "unverified"
        }

    {:ok, _event} =
      Knowledge.Events.create_event(
        owner,
        Map.merge(timing, %{
          "security_id" => coin.id,
          "kind" => "halving",
          "chain_height" => k * interval,
          "date" => Date.to_iso8601(on.(days_before_last)),
          "confirmed" => confirmed
        })
      )
  end

  closes =
    for {days_before_last, close} <- [
          {2668, "40"},
          {2618, "50"},
          {2526, "80"},
          {2069, "10"},
          {1938, "9"},
          {1522, "200"},
          {1338, "30"},
          {1207, "50"},
          {1004, "500"},
          {731, "100"},
          {477, "470"},
          {213, "1500"},
          {0, "1000"}
        ],
        do: %{date: on.(days_before_last), close: Decimal.new(close)}

  {:ok, _} = Catalog.upsert_quotes(owner, coin.id, closes)
  IO.puts("Sprint 29 Lane H: Ferncoin, bound to Litecoin, four halvings by hand")
end

# 25. Sprint 30 W2 (#1366, plan D-7; board
#     ux-design-2026-11-15-sprint30/02-wealth-polish ③ and ⑤ to ⑦): the
#     board drew a day of negative cash and the detected crash windows by
#     hand, because the seed had neither, so the tick below zero on the
#     stacked chart and the Crashes section's detected windows were never
#     met on the review instance. Both now, SYNTHETIC:
#
#     a. Demo Cash overdrawn for two days 45 days back: a withdrawal of the
#        day's cash in the Everything view plus 11.865,00 EUR (the depth the
#        UAT persona saw on #1436), paid back two days later, so the cash
#        band dips to −11.865 on two days, less than one axis step. Both
#        bookings carry the note below, which is how a re-run finds them.
#     b. "Vanguard FTSE All-World UCITS ETF USD Acc" as the crash benchmark:
#        its seeded weekly closes (quotes_seed.exs, a fixed random seed
#        drawn in the byte order of the names, whatever the database's
#        collation) fall more than 10 % once in the last year, so the rule
#        detects a window beside the manual one of step 23. Chosen only
#        while none is.
overdraft_marker = "review seed: overdraft"
demo_portfolio = Enum.find(Portfolios.list_portfolios(), &(&1.name == "Demo Depot"))

overdrawn? =
  demo_portfolio.id
  |> then(&Ledger.list_transactions(portfolio_id: &1))
  |> Enum.any?(&(&1.notes == overdraft_marker))

unless overdrawn? do
  day = Date.add(today, -45)

  {:ok, bands} =
    Portfolixir.Portfolios.Performance.Bands.for_view(nil, period: "1y", level: :category)

  index =
    bands.dates
    |> Enum.with_index()
    |> Enum.filter(fn {date, _i} -> Date.compare(date, day) != :gt end)
    |> List.last()
    |> elem(1)

  held =
    bands.bands
    |> Enum.find(%{values: []}, &(&1.key == "cash"))
    |> Map.fetch!(:values)
    |> Enum.at(index, Decimal.new(0))

  amount = held |> Decimal.max(0) |> Decimal.add(Decimal.new("11865.00")) |> Decimal.round(2)

  for {type, date} <- [{"removal", day}, {"deposit", Date.add(day, 2)}] do
    {:ok, _} =
      Ledger.create_transaction(owner, %{
        portfolio_id: demo_portfolio.id,
        cash_account_id: cash.id,
        type: type,
        date: date,
        gross_amount: Decimal.to_string(amount),
        currency_code: "EUR",
        notes: overdraft_marker
      })
  end

  IO.puts("Sprint 30 W2: Demo Cash overdrawn on #{day} and the day after")
end

if Portfolixir.Settings.crash_benchmark_security_id() == nil do
  case find_security.("Vanguard FTSE All-World UCITS ETF USD Acc") do
    nil ->
      :ok

    world ->
      {:ok, _} = Portfolixir.Settings.set_crash_benchmark(owner, world.id)
      IO.puts("Sprint 30 W2: #{world.name} chosen as the crash benchmark")
  end
end

# 26. Sprint 40 V1 and V2 (ADR-0046's amendment of 2026-12-12; board
#     ux-design-2026-12-12-sprint40/01): a benchmark whose stored quotes
#     begin inside the default period (1 year) of a portfolio that moved
#     before them, so „Wertentwicklung“ on „Vermögen“ and on „Bestände“
#     draws a late benchmark: its table's first reached row says „ab
#     <Datum>“, its tooltip „seit <Datum>“ and the section's ⓘ names the
#     first close. SYNTHETIC: „Nordlicht Welt ETF“, flagged a benchmark,
#     weekly closes from 120 days back on a path of its own. Written only
#     while no security of that name exists, so a re-run adds nothing.
if find_security.("Nordlicht Welt ETF") == nil do
  {:ok, nordlicht} =
    Catalog.create_security(owner, %{
      name: "Nordlicht Welt ETF",
      currency_code: "EUR",
      asset_class: "equity",
      is_benchmark: true
    })

  closes =
    for {days_back, close} <- [
          {120, "50.00"},
          {113, "50.80"},
          {106, "51.40"},
          {99, "50.60"},
          {92, "51.90"},
          {85, "52.70"},
          {78, "52.10"},
          {71, "53.40"},
          {64, "54.20"},
          {57, "53.60"},
          {50, "54.90"},
          {43, "55.80"},
          {36, "55.10"},
          {29, "56.30"},
          {22, "57.20"},
          {15, "56.70"},
          {8, "57.90"},
          {1, "58.40"}
        ],
        do: %{date: Date.add(today, -days_back), close: Decimal.new(close)}

  {:ok, _} = Catalog.upsert_quotes(owner, nordlicht.id, closes)
  IO.puts("Sprint 40 V1: Nordlicht Welt ETF, a benchmark first quoted 120 days back")
end

# 27. Sprint 40 S3 (#1528, R-024; board 02): a dollar security held in two
#     depots of one portfolio, for the security page's two tabs. Depot Nord
#     bought 10 in dollars at 100.00, so its cost is known; Depot Süd bought
#     10 through its euro account at 80.00 EUR with no dollar amount, and
#     the seed stores no USD rate (step 12), so no cost in dollars can be
#     derived for it. At today's close of 110.00 USD both tabs read the
#     value of both depots (2.200,00 USD) and the result of Depot Nord
#     alone (+100,00, +10,0 %), and name Depot Süd beside it. Each deposit
#     and its buy fall on one day, so no day's cash moves. Created only
#     while the security is not there, so a second run adds nothing.
if find_security.("Northwind Example Inc.") == nil do
  {:ok, northwind} =
    Catalog.create_security(owner, %{
      name: "Northwind Example Inc.",
      ticker_symbol: "NWX",
      currency_code: "USD",
      asset_class: "equity"
    })

  {:ok, two_depots} =
    Portfolios.create_portfolio(owner, %{name: "Nord-Süd Depot", base_currency_code: "EUR"})

  bought = Date.add(today, -60)

  for {depot_name, cash_name, currency, amount, price} <- [
        {"Depot Nord", "Nord Dollar Cash", "USD", "1000.00", "100.00"},
        {"Depot Süd", "Süd Euro Cash", "EUR", "800.00", "80.00"}
      ] do
    {:ok, account} =
      Portfolios.create_cash_account(owner, %{
        portfolio_id: two_depots.id,
        name: cash_name,
        currency_code: currency
      })

    {:ok, depot} =
      Portfolios.create_securities_account(owner, %{
        portfolio_id: two_depots.id,
        cash_account_id: account.id,
        name: depot_name
      })

    {:ok, _} =
      Ledger.create_transaction(owner, %{
        portfolio_id: two_depots.id,
        cash_account_id: account.id,
        type: "deposit",
        date: bought,
        gross_amount: amount,
        currency_code: currency
      })

    # Booked in the account's currency, with no security amount and no
    # rate: in Depot Süd the dollar cost stays unknown.
    {:ok, _} =
      Ledger.create_transaction(owner, %{
        portfolio_id: two_depots.id,
        securities_account_id: depot.id,
        cash_account_id: account.id,
        security_id: northwind.id,
        type: "buy",
        date: bought,
        quantity: "10",
        price: price,
        currency_code: currency
      })
  end

  {:ok, _} = Catalog.upsert_quotes(owner, northwind.id, [%{date: today, close: "110.00"}])

  IO.puts("Sprint 40 S3: Northwind Example Inc. held in Depot Nord and Depot Süd")
end

IO.puts("review seed done (timber position: #{timber_state})")
