defmodule Portfolixir.FiguresDocsTest do
  # What the documentation says a figure is made of: income, returns and
  # contributions, quotes, bonds, the tax-free trim budget, data quality and
  # asset classes. What a target plan's figures are made of is in
  # targets_docs_test.exs.
  use ExUnit.Case, async: true

  alias Portfolixir.Catalog.Security
  alias Portfolixir.DocsHandbook

  # The handbook is read whole: its look-up pages, wherever a sentence stands.
  @handbook "docs/product-documentation.md"
  @handbook_de "docs/de/product-documentation.md"
  @api "docs/integration/api-and-mcp.md"
  @api_de "docs/de/integration/api-and-mcp.md"
  @deployment "docs/home-deployment.md"
  @deployment_de "docs/de/home-deployment.md"

  # User story:
  # As an operator checking a figure against the broker's statement, or the agent
  # that reads it for me,
  # I want to read what an income, a return and a holding's value are made of,
  # so that a difference is found, not guessed at.
  test "the docs state what income, a return on the money and a holding's value are made of" do
    DocsHandbook.states!([
      # The money-weighted return (ADR-0034 §2).
      {@api,
       says: [
         "money-weighted return",
         "Decimal strings, or `null` when the solver settles on no rate",
         "`mwr` is the same rate over the window's own days",
         "`irr` alone is `null` when the year's rate lies above 1000"
       ]},
      # The income report: dividends and interest alike (#1309).
      {@api,
       says: [
         "retrospective income report",
         "the withheld tax stored on the transaction, a dividend's or an interest booking's",
         "converted via the EUR hub"
       ],
       gone: ["interest carries no withholding"]},
      {@handbook,
       says: ["## Income (dividends and interest)", "`portfolixir.portfolios.income`"],
       gone: ["**Watchlist**, **Dividends**, and **Returns & risk**"]},
      # Every held security's value in EUR.
      {@api,
       says: [
         "returns the **global per-security valuation** across **all** portfolios",
         "converted to the **EUR hub**, plus a `valued` flag"
       ]},
      {@api_de,
       says: [
         "liefert die **globale Bewertung je Wertpapier** über **alle** Portfolios hinweg",
         "umgerechnet in den **EUR-Hub**, plus ein `valued`-Flag"
       ]},
      # The comparison with a list from outside writes nothing (ADR-0029 §6).
      {@api,
       says: [
         "with the `matched_via` tier",
         "`missing_from_list` (held ledger positions the external list does not cover)",
         "`unmatched` with reason `currency_required`",
         "never persisted or logged",
         "canonical dot-decimal string",
         "resolve a difference by booking the missing transaction of the correct kind",
         "balance snapshots and unpriced deliveries are last resorts",
         "confirm the security before booking"
       ]},
      {@api_de, says: ["`matched_via`", "`missing_from_list`", "`currency_required`"]}
    ])
  end

  # User story (ADR-0051 §12, #928):
  # As the operator reading which positions made the period's result,
  # I want the formula, the rows and what the sum leaves out written down,
  # so that the table adds up to the figure in the badge.
  test "the docs state how the contribution of each position is computed and summed" do
    DocsHandbook.states!([
      # The contribution of each position and the sum below it (ADR-0051 §12, #928).
      {@handbook,
       says: [
         "### Contribution by position",
         "end value − start value − flows + income − costs",
         "plus the dividends and the bond coupons that name it, as credited",
         "interest that names no security (account interest, and a coupon stored without its bond",
         "standalone fees and taxes, and the currency effect on cash",
         "the sum row equals the money figure beside the TTWROR of the section **Performance**",
         "the ten largest by absolute amount",
         "counted zero",
         ~s("not held at the start"),
         ~s("no longer held at the end"),
         ~s("held at neither end"),
         "bought and sold inside the period"
       ]},
      {@handbook_de,
       says: [
         "### Beitrag je Position",
         "Endwert − Anfangswert − Zu-/Abflüsse + Erträge − Kosten",
         "Dividenden und der Anleihekupons, die die Position nennen",
         "Zinsen ohne Wertpapier (Kontozinsen und ein Kupon, der ohne seine Anleihe gebucht ist",
         "einzelne Gebühren und Steuern sowie der Währungseffekt auf Bargeld",
         "die Summenzeile ist genau der Betrag neben der TTWROR des Abschnitts **Wertentwicklung**",
         "die zehn mit dem größten Betrag",
         "null gezählt"
       ]},
      {@api,
       says: [
         "where `income` is the dividends and the interest bookings that name the position's security (a bond's coupon)",
         "`interest` (the interest bookings that name no security: account interest, and every coupon stored without its bond)"
       ]},
      {@api_de,
       says: [
         "wobei `income` die Dividenden und die Zinsbuchungen sind, die das Wertpapier der Position nennen (der Kupon einer Anleihe)",
         "`interest` (die Zinsbuchungen ohne Wertpapier: Kontozinsen und jeder Kupon, der ohne seine Anleihe gebucht ist)"
       ]},
      # What tells two positions of one name apart (#1154).
      {@handbook,
       under: "#### Contribution by position",
       says: [
         "the ISIN where both have one and they differ, else the WKN on the same terms, else the record's number"
       ],
       gone: ["the ISIN where both have one and they differ, else the record's number"]},
      {@handbook_de,
       under: "#### Beitrag je Position",
       says: [
         "die ISIN, wo beide eine haben und sie sich unterscheiden, sonst ebenso die WKN, sonst die Nummer des Datensatzes"
       ],
       gone: ["unterscheiden, sonst die Nummer des Datensatzes"]},
      # The rows of the section „Positions“ (#1124).
      {@handbook,
       says: [
         "The rows follow the dashboard's view, as every figure of these sections does (issue #1124)",
         "under **Everything** they are the holdings of every portfolio, under a view the positions that view holds"
       ]},
      {@handbook_de,
       says: [
         "Die Zeilen folgen der Ansicht des Dashboards, wie jede Zahl dieser Abschnitte (Issue #1124)",
         "unter **Alles** sind es die Bestände aller Portfolios, unter einer Ansicht die Positionen, die diese Ansicht hält"
       ]}
    ])
  end

  # User story:
  # As the operator reading what the contribution table marks,
  # I want the handbook to use the screen's own words for the three marks,
  # so that a position sold inside the period is found under the mark it carries.
  test "the handbook names the contribution table's marks as the screen does" do
    marks = ["not held at the start", "no longer held at the end", "held at neither end"]

    DocsHandbook.states!([
      {@handbook, under: "#### Contribution by position", says: Enum.map(marks, &~s("#{&1}"))},
      {@handbook_de, under: "#### Beitrag je Position", says: Enum.map(marks, &"„#{german(&1)}“")}
    ])
  end

  # User story (ADR-0015):
  # As the operator whose trades, fees or deposits cross two currencies,
  # I want the currency and the rate each of them is read at,
  # so that I can work the euro figure out by hand.
  test "the docs state the currency and the rate a trade, a cost and a flow are read at" do
    DocsHandbook.states!([
      # The currency and the rate fees and taxes are read at (ADR-0015, #1107, #1108,
      # #1198, #1199).
      {@handbook,
       says: [
         "**A trade across currencies is in one currency**",
         "at the trade's own rate",
         "never at the day's hub rate",
         "cost 1,007.50 USD, bring 1,196.25 USD and realise 188.75 USD",
         "151.00 EUR, the 957.00 EUR received less the 806.00 EUR paid",
         "in the trade's currency, a trade across currencies converting them at its own rate",
         "Each fee and tax is read in the currency of the cash account it was charged to",
         "an unconvertible cost is named by that currency",
         "A payment is read in the currency of the account it was credited to",
         "**A closed trade is in its sale's currency, whatever booked its lots**",
         "realise 188.75 USD — 151.00 EUR, the cash the two bookings moved",
         "its trade is **not convertible**",
         "apart from a sale with no rate on its close date",
         "is refused (issue #1199)"
       ]},
      {@handbook_de,
       says: [
         "**Ein Trade über Währungen hinweg steht in einer Währung**",
         "zum eigenen Kurs des Trades",
         "nie zum Hub-Kurs des Tages",
         "kosten 1.007,50 USD, bringen 1.196,25 USD und realisieren 188,75 USD",
         "151,00 EUR, die erhaltenen 957,00 EUR abzüglich der gezahlten 806,00 EUR",
         "in der Währung des Trades, bei einem Trade über Währungen hinweg zu seinem eigenen Kurs umgerechnet",
         "Jede Gebühr und jede Steuer wird in der Währung des Verrechnungskontos gelesen, dem sie belastet wurde",
         "unkonvertierbare Kosten werden nach dieser Währung benannt",
         "Eine Zahlung wird in der Währung des Kontos gelesen, dem sie gutgeschrieben wurde",
         "**Ein geschlossener Trade steht in der Währung seines Verkaufs, gleich wie seine Lots gebucht wurden**",
         "realisieren 188,75 USD — 151,00 EUR, das Geld, das die beiden Buchungen bewegt haben",
         "sein Trade steht **ohne Umrechnung**",
         "getrennt von einem Verkauf ohne Kurs an seinem Schlussdatum",
         "wird abgelehnt (Issue #1199)"
       ]},
      {@api,
       says: [
         "`computation_basis.fees_and_taxes`",
         "at its own stored `settlement_fx_rate` (fee ÷ rate, account units per one security unit)",
         "named by the cash account's currency",
         "a closed trade is in its sell's `currency_code` whatever booked its lots",
         "through its own stored legs, never a rate looked up",
         ~s(`unavailable_reason` `"missing_settlement_leg"`),
         "whose `by_reason` tells `missing_settlement_leg` from `no_rate`",
         "answers 422 on `currency_code`, naming both (issue #1199)"
       ]},
      {@api_de,
       says: [
         "`computation_basis.fees_and_taxes`",
         "zu seinem eigenen gespeicherten `settlement_fx_rate` (Gebühr ÷ Kurs, Kontoeinheiten je einer Wertpapiereinheit)",
         "nach der Währung des Verrechnungskontos benannt",
         "in der Währung ihres Verrechnungskontos gelesen",
         "steht ein geschlossener Trade im `currency_code` seines Verkaufs, gleich wie seine Lots gebucht wurden",
         "über seine eigenen gespeicherten Beine in diese Währung ein, nie über einen nachgeschlagenen Kurs",
         ~s(`unavailable_reason` `"missing_settlement_leg"`),
         "dessen `by_reason` `missing_settlement_leg` von `no_rate`",
         "antwortet 422 auf `currency_code` und nennt beide (Issue #1199)"
       ]},
      # The currency a deposit or a removal is read in (#1107).
      {@handbook, says: ["A flow is read in the currency of the cash account it was booked to"]},
      {@handbook_de,
       says: [
         "Ein Fluss wird in der Währung des Verrechnungskontos gelesen, auf das er gebucht wurde"
       ]},
      {@api,
       says: [
         "Each flow is read in its cash account's currency, never the booking's",
         "the cash the account was credited, and `computation_basis.currency` states the rule"
       ]},
      {@api_de,
       says: [
         "Jeder Fluss wird in der Währung seines Verrechnungskontos gelesen, nie in der der Buchung",
         "`computation_basis.currency` nennt die Regel (Issue #1107)"
       ]}
    ])
  end

  # User story:
  # As the operator who meets a dash or a shorter total,
  # I want to read which stored price, cost or close is missing there,
  # so that I take no gap for a zero.
  test "the docs state when a return, an average or a total has nothing to show" do
    DocsHandbook.states!([
      # A return on no cost is undefined, not 0 (#1142).
      {@api,
       says: [
         ~s(reads `unrealized_pnl_pct` `null`, never `"0"`: a return on no cost is undefined),
         "`computation_basis.unrealized_pnl_pct` states the rule",
         ~s(**`annualized_return_reason`** `no_cost_basis` when the trade's `basis` is `"0"`),
         ~s(`realized_pnl_pct` `null`, never `"0"`: its `realized_pnl_abs`),
         "`computation_basis.realized_pnl_pct` and `computation_basis.unrealized_pnl_pct` state the rules",
         ~s(a holding whose `base_cost` is `"0"` reads `price_return_pct`, `currency_return_pct` and `total_return_base_pct` `null`),
         ~s(an open lot whose `base_cost` is `"0"` reads the decomposition's three percentages `null` too),
         "`computation_basis.decomposition_pct` states the rule"
       ]},
      {@api_de,
       says: [
         ~s(liest `unrealized_pnl_pct` `null`, nie `"0"`: Eine Rendite auf keine Kosten ist unbestimmt),
         "`computation_basis.unrealized_pnl_pct` der Antwort nennt die Regel",
         ~s(**`annualized_return_reason`** `no_cost_basis`, wenn `basis` des Trades `"0"` ist),
         ~s(`realized_pnl_pct` `null`, nie `"0"`: `realized_pnl_abs`),
         "`computation_basis.realized_pnl_pct` und `computation_basis.unrealized_pnl_pct` nennen die Regeln",
         ~s(liest ein Bestand mit `base_cost` `"0"` `price_return_pct`, `currency_return_pct` und `total_return_base_pct` `null`),
         ~s(liest ein offener Lot mit `base_cost` `"0"` die drei Prozentwerte der Zerlegung ebenfalls `null`),
         "`computation_basis.decomposition_pct` nennt die Regel"
       ]},
      {@handbook,
       says: [
         "**A trade on no cost has no return** (issue #1142)",
         ~s(the reason "No return: no cost basis" as its tooltip),
         ~s(reads "— no cost basis" where the percent stood),
         "the optional **P&L %** column of the section **Positions** for shares delivered in at no cost",
         "a holding with no price keeps the plain dash"
       ]},
      {@handbook_de,
       says: [
         "**Ein Trade ohne Kosten hat keine Rendite** (Issue #1142)",
         "Grund „Keine Rendite: keine Kostenbasis“ als Tooltip",
         "„— keine Kostenbasis“, wo die Prozentzahl stand",
         "die optionale Spalte **G&V %** des Abschnitts **Positionen** für Stücke, die ohne Kosten eingeliefert wurden",
         "ein Bestand ohne Kurs behält den einfachen Strich"
       ]},
      # Returns, averages and totals over what is stored.
      {@handbook,
       says: [
         ~s(a security whose newest close is older shows "—" there),
         "sorts it last in either direction",
         "computed over the security's whole stored history",
         ~s("Not drawn: 200 closes needed, 120 closes stored."),
         "the same total on both tabs",
         ~s("1 of 2 depots, without Depot South"),
         "a security has one price for all its depots",
         "the benchmark's return over that row's slice",
         ~s("from 2026-11-28"),
         ~s("since 2026-11-28"),
         "every section reads your default view from the next reading on, and the bar above says so"
       ]},
      {@handbook_de,
       says: [
         "ein Wertpapier, dessen neuester Schlusskurs älter ist, zeigt dort „—“",
         "steht es in beiden Richtungen zuletzt",
         "über die ganze gespeicherte Historie berechnet",
         "„Nicht gezeichnet: 200 Schlusskurse nötig, 120 Schlusskurse gespeichert.“",
         "auf beiden Reitern dieselbe Summe",
         "„1 von 2 Depots, ohne Depot Süd“",
         "ein Wertpapier hat einen Preis für alle seine Depots",
         "die Rendite der Benchmark über den Abschnitt dieser Zeile",
         "„ab 28.11.2026“",
         "„seit 28.11.2026“",
         "liest jeder Abschnitt ab dem nächsten Lesen deine Standard-Ansicht, und die Leiste darüber sagt es"
       ]},
      # The history's sums, the cost line in the chart and where the table under „Performance“ starts.
      {@handbook,
       says: [
         "*1 transfer across two currencies not summed*",
         "the average cost the security's **Holdings** tab states",
         "the first row starts at the figure *Start* of the value bridge",
         "carries no settlement amount or is booked in its cash account's currency",
         "the drawer fills in 909.09 EUR, 909.09 EUR and 1,000.00 USD",
         "third currency, such as GBP, leaves **Settlement amount (GBP)** empty",
         "the drawer fills in 909.09 EUR and 1,000.00 USD at the rate 0.90909",
         "*settlement amount from its figures: 1,000.00 USD*",
         "lacks a settlement amount (issue #1700) opens the same way",
         "2,000.04 USD typed and then 5 shares gives 1,000.00 USD and 909.09 EUR",
         "a fund bought for 100.00 USD as 0.533 units at 187.54 is right",
         "A trade keeps the cash account it was paid from",
         "beside each amount it changed the stored one: *Stored: 1,818.18 EUR.*",
         "Accrued interest of a bond stands under **Fees** or as a booking of its own, never inside the amount in USD"
       ]},
      {@handbook_de,
       says: [
         "*1 Umbuchung über zwei Währungen nicht summiert*",
         "die Durchschnittskosten, die der Reiter **Bestände** des Wertpapiers nennt",
         "die erste Zeile beginnt also beim Betrag *Anfang* der Wertbrücke",
         "keinen Abrechnungsbetrag trägt oder in der Währung seines Verrechnungskontos gebucht ist",
         "trägt die Buchungsleiste 909,09 EUR, 909,09 EUR und 1.000,00 USD ein",
         "dritten Währung, etwa GBP, lässt **Abrechnungsbetrag (GBP)** leer",
         "trägt die Buchungsleiste 909,09 EUR und 1.000,00 USD zum Kurs 0,90909 ein",
         "*Abrechnungsbetrag aus den Zahlen: 1.000,00 USD*",
         "ein Abrechnungsbetrag fehlt (Issue #1700), öffnet genauso",
         "2.000,04 USD eingetippt und danach 5 Stück ergibt 1.000,00 USD und 909,09 EUR",
         "Ein Fondskauf für 100,00 USD mit 0,533 Anteilen zu 187,54 ist richtig",
         "Ein Handel behält das Verrechnungskonto, von dem er bezahlt wurde",
         "neben jedem Betrag, den sie geändert hat, den gespeicherten: *Gespeichert: 1.818,18 EUR.*",
         "Stückzinsen einer Anleihe stehen unter **Gebühren** oder als eigene Buchung, nie im Betrag in USD"
       ]},
      {@api,
       says: [
         "A `settlement_amount` exempts only a trade priced in its security's currency",
         "states `gross_amount` 909.09, `settlement_amount` 909.09 and `security_amount` 1000.00",
         "an update that changes its `quantity`, `price`, `currency_code` or `security_amount` states `gross_amount`, `settlement_amount` and `security_amount`",
         "Accrued interest of a bond stands under `fees` or as a booking of its own, never inside the `security_amount`",
         "A `settlement_fx_rate` stated beside both amounts is the one they show",
         "when its `security_amount` misses quantity × price",
         "A new `security_id` in another currency than the old security's states `security_amount` anew, on a booking of any kind that stores one",
         "**A delivery** that stores a `settlement_amount` or a `security_amount` states each amount it stores when its `quantity`, `price` or `currency_code` changes",
         "its `gross_amount` is held against quantity × price at that rate, plus fees and taxes on a buy, less them on a sale",
         "1818.18 EUR for 10 at 200.00 USD at 0.90909 agree and are not listed"
       ]},
      {@api_de,
       says: [
         "Ein `settlement_amount` nimmt nur einen Trade aus, der den Preis in der Währung seines Wertpapiers führt",
         "gibt `gross_amount` 909.09, `settlement_amount` 909.09 und `security_amount` 1000.00 an",
         "Eine Änderung von `quantity`, `price`, `currency_code` oder `security_amount` gibt `gross_amount`, `settlement_amount` und `security_amount` an",
         "Stückzinsen einer Anleihe stehen unter `fees` oder als eigene Buchung, nie im `security_amount`",
         "Ein `settlement_fx_rate` neben beiden Beträgen ist der, den sie zeigen",
         "dessen `security_amount` nicht zu Menge × Kurs passt",
         "Eine neue `security_id` in einer anderen Währung als der des alten Wertpapiers gibt `security_amount` neu an, bei einer Buchung jeder Art, die einen speichert",
         "**Eine Lieferung**, die einen `settlement_amount` oder `security_amount` speichert, gibt jeden Betrag an, den sie speichert, wenn sich `quantity`, `price` oder `currency_code` ändert",
         "Sein `gross_amount` wird daher mit Menge × Kurs zu diesem Wechselkurs verglichen, plus Gebühren und Steuern bei einem Kauf, abzüglich bei einem Verkauf",
         "1818,18 EUR für 10 zu 200,00 USD zu 0,90909 passen und stehen nicht in der Liste"
       ]}
    ])
  end

  # User story:
  # As the operator asking why a security has no price,
  # I want to read which source serves it and what stops the sync,
  # so that I set the feed, the symbol or the currency that is wrong.
  test "the docs state where quotes and logos come from and what stops the sync" do
    DocsHandbook.states!([
      # Which source serves which security, and where a logo comes from.
      {@handbook,
       says: [
         "Portfolio Performance search can provide symbols for some bonds and leveraged products",
         "Yahoo remains usable when a suitable symbol exists",
         "Ariva is not used as a quote adapter",
         "Bundesbank is relevant for German federal securities and yield data, not a general ISIN quote provider",
         "No API-key-based providers",
         "No new bond or leveraged-product quote adapter is implemented in this batch",
         "Logo discovery runs through a single background queue",
         "logo candidates on startup",
         "triggered after imports",
         "ETF logo discovery tries known issuer names before the individual fund name",
         "Government bonds use the `government_bond` asset class for ISIN country flag fallbacks"
       ]},
      # The sync stops at a manual feed and refuses another currency (#1410, #1411, #1415).
      {@handbook,
       says: [
         "|implausible_quote|currency_mismatch|asset_class_outside_set`",
         "A quote feed of *Manual* or *None* stops the sync",
         "An answer in another currency is refused",
         "(`GBp`) is refused for a security in pounds (`GBP`)",
         "Missing FX · Currency mismatch",
         "2 held securities whose provider reports another currency than their own"
       ]},
      {@handbook_de,
       says: [
         "|implausible_quote|currency_mismatch|asset_class_outside_set`",
         "Eine Kursquelle *Manuell* oder *Keine* hält die Synchronisierung an",
         "Eine Antwort in einer anderen Währung wird abgelehnt",
         "Kein Wechselkurs · Währung abweichend",
         "2 gehaltene Wertpapiere, deren Anbieter eine andere Währung meldet als ihre eigene"
       ]},
      {@api,
       says: [
         "skipped with `manual_feed`",
         "`reason` `currency_mismatch`",
         "`currency_mismatch` — issue #1415",
         "`provider_currency_at` (ISO 8601"
       ]},
      {@api_de,
       says: [
         "mit `manual_feed` übersprungen",
         "`reason` `currency_mismatch`",
         "`currency_mismatch` — Issue #1415"
       ]},
      {@deployment, says: ["**The quote sync stops at a Manual feed** (#1410"]},
      {@deployment_de,
       says: ["**Die Kurssynchronisierung hält bei einer manuellen Kursquelle an** (#1410"]}
    ])
  end

  # User story (ADR-0052):
  # As the operator holding a bond,
  # I want its nominal, both yields and the two price scales explained,
  # so that I see when a quote and a booking are on different scales.
  test "the docs state what a bond's nominal and yields are, and when its price is on two scales" do
    DocsHandbook.states!([
      # Bonds: master data, both yields and the two scales (ADR-0052).
      {@handbook,
       says: [
         "### Bonds: master data and key metrics (ADR-0052)",
         "a hundredth of its face amount",
         "the nominal held is quantity × 100",
         "current yield** = coupon ÷ price",
         "(coupon + (100 − price) ÷ remaining term in years) ÷ price",
         "in years of 365 days",
         "Accrued interest, fees and taxes are not included",
         "20 to 500 times a booked price per unit",
         "bonds **priced on two scales**",
         "**No yield from a price per unit.**"
       ]},
      {@handbook_de,
       says: [
         "### Anleihen: Stammdaten und Kennzahlen (ADR-0052)",
         "ein Hundertstel des Nominals",
         "das Nominal im Bestand ist Stück × 100",
         "laufende Rendite** = Kupon ÷ Kurs",
         "(Kupon + (100 − Kurs) ÷ Restlaufzeit in Jahren) ÷ Kurs",
         "in Jahren zu 365 Tagen",
         "Stückzinsen, Gebühren und Steuern sind nicht enthalten",
         "20- bis 500-Fache eines gebuchten Preises je Stück",
         "**auf zwei Skalen bepreist**",
         "**Keine Rendite aus einem Preis je Stück.**"
       ]},
      {@api,
       says: [
         "### Bonds: master data and the bond reading (ADR-0052)",
         "`coupon_frequency`",
         "`face_value_currency_code`",
         "**quantity × 100**",
         "Every metric carries its own `computation_basis`",
         "a latest quote 20 to 500 times a booked price per unit",
         "`null` with `price_on_unit_scale: true`",
         "each a ratio rounded half up at scale 6",
         "`coupon_rate` and `face_value` keep 6 decimal places",
         "a bond's `coupon_rate` and `face_value` (6)"
       ]},
      {@api_de,
       says: [
         "### Anleihen: Stammdaten und Anleihe-Lesung (ADR-0052)",
         "`coupon_frequency`",
         "`face_value_currency_code`",
         "**Stück × 100**",
         "Jede Kennzahl trägt ihre eigene `computation_basis`",
         "ein letzter Kurs vom 20- bis 500-Fachen eines gebuchten Preises je Stück",
         "`null` mit `price_on_unit_scale: true`",
         "jeweils eine Verhältniszahl, kaufmännisch auf sechs Nachkommastellen gerundet",
         "`coupon_rate` und `face_value` halten 6 Nachkommastellen",
         "`coupon_rate` und `face_value` einer Anleihe (6)"
       ]},
      # The two scales the other way round, and which securities are read (#1068).
      {@handbook,
       says: [
         "The **reverse case** is named too (issue #1068)",
         "a latest quote 1/500 to 1/20 of a booked price per unit",
         "**Which securities the guard reads.**",
         "shows **no** asset class (none set, none inferred) and carries bond master data: a maturity or a coupon",
         "set its class to Bond (or Government bond)",
         "The security's own Overview names it too",
         "marked *no asset class*",
         "one held bond priced on two scales",
         "is catalog-wide on purpose",
         ~s("TurboCall" or "CallOS", is not recognised)
       ]},
      {@handbook_de,
       says: [
         "Auch der **umgekehrte Fall** wird genannt (Issue #1068)",
         "ein letzter Kurs von 1/500 bis 1/20 eines gebuchten Preises je Stück",
         "**Welche Wertpapiere der Wächter liest.**",
         "wenn es **keine** Anlageklasse zeigt (keine gesetzte, keine abgeleitete) und Anleihe-Stammdaten trägt",
         "muss auf Anleihe (oder Staatsanleihe) gesetzt werden",
         "Wertpapiers nennt ihn ebenfalls",
         "*ohne Anlageklasse* markiert",
         "eine Anleihe auf zwei Skalen bepreist",
         "umfasst mit Absicht den ganzen Katalog",
         "„TurboCall“ oder „CallOS“, wird nicht erkannt"
       ]},
      {@api,
       says: [
         "`two_scales` — issue #1068",
         ~s(`direction: "forward"`),
         ~s[`direction: "reverse"` (issue #1068) — a latest quote 1/500 to 1/20],
         "has **no** asset class, stored or inferred",
         "and itself at most 5"
       ]},
      {@api_de,
       says: [
         "`two_scales` — Issue #1068",
         ~s(`direction: "forward"`),
         ~s[`direction: "reverse"` (Issue #1068) — ein letzter Kurs von 1/500 bis 1/20],
         "**keine** Anlageklasse hat, weder gespeichert noch abgeleitet",
         "und selbst höchstens 5"
       ]}
    ])
  end

  # User story (ADR-0031, amendment of 2026-12-24):
  # As the operator, or the agent, sizing a sale of shares by the trim budget,
  # I want to read what it adds up, why the general loss pot counts and how
  # sure that is,
  # so that I can check the figure against the statement and the law.
  test "the docs state what the tax-free trim budget adds up and how sure the rule is" do
    DocsHandbook.states!([
      {@handbook,
       says: [
         "**The trim budget** is the equity loss pot plus the general loss pot plus the remaining allowance",
         "it is 1,300",
         "section 20(6) EStG restricts only losses from shares",
         "has not been confirmed by a tax adviser"
       ]},
      {@handbook_de,
       says: [
         "**Der Verkaufsspielraum** ist der Verlusttopf Aktien plus der Verlusttopf Sonstige plus der verbleibende Freistellungsauftrag",
         "sind es 1.300 €",
         "§ 20 Abs. 6 EStG nur Verluste aus Aktien beschränkt",
         "nicht von einer Steuerberatung bestätigt"
       ]},
      {@api,
       says: [
         "`tax_free_trim_budget` is `loss_pot_equities` + `loss_pot_other` + `allowance_remaining`",
         "read in commentaries and not confirmed by a tax adviser"
       ]},
      {@api_de,
       says: [
         "`tax_free_trim_budget` ist `loss_pot_equities` + `loss_pot_other` + `allowance_remaining`",
         "in Kommentaren nachgelesen und nicht von einer Steuerberatung bestätigt"
       ]}
    ])
  end

  # User story:
  # As the operator, or the agent, told that a security is a problem,
  # I want each data-quality rule described with its bounds and what clears it,
  # so that I correct the booking, the quote or the class that is wrong.
  test "the docs state when a quote or an asset class is named as a problem" do
    DocsHandbook.states!([
      # A quote that does not match the bookings (#1101), held or not (#1414).
      {@handbook,
       says: [
         "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
         "#### A quote that does not match the bookings (issue #1101)",
         "or the latest within 7 days before it",
         "below half or above twice the booking's price per unit",
         "A booking at a price of 0",
         "record the split",
         "booked per piece",
         "is not counted again",
         "2 held securities whose quotes do not match their bookings",
         "a problem for negative holdings, for two scales and for quotes that do not match their bookings",
         "What clears it."
       ]},
      {@handbook_de,
       says: [
         "`?dq=stale_quote|missing_quote|missing_logo|missing_fx|two_scales|implausible_quote",
         "#### Ein Kurs, der nicht zu den Buchungen passt (Issue #1101)",
         "oder der letzte innerhalb von 7 Tagen davor",
         "unter der Hälfte oder über dem Doppelten des Preises je Stück der Buchung",
         "Eine Buchung zum Preis 0",
         "den Split erfassen",
         "je Stück gebucht",
         "wird hier nicht noch einmal gezählt",
         "2 gehaltene Wertpapiere, deren Kurse nicht zu ihren Buchungen passen",
         "Problem für negative Bestände, für zwei Skalen und für Kurse, die nicht zu ihren Buchungen passen",
         "Was ihn aufhebt."
       ]},
      {@api, says: ["`implausible_quote` — issue #1101", "the envelope adds `findings`"]},
      {@api_de, says: ["`implausible_quote` — Issue #1101", "ergänzt der Umschlag `findings`"]},
      {@handbook,
       says: [
         "compared with its own bookings, held or not (issue #1414)",
         "split-adjusted backwards after the sale",
         "A benchmark is left out, and a retired security unless it is held",
         "`?dq=implausible_quote&holding=held`"
       ]},
      {@handbook_de,
       says: [
         "mit seinen eigenen Buchungen verglichen, gehalten oder nicht (Issue #1414)",
         "nach dem Verkauf rückwirkend um einen Split bereinigt",
         "Eine Benchmark bleibt außen vor, ein stillgelegtes Wertpapier, solange es nicht gehalten ist",
         "`?dq=implausible_quote&holding=held`"
       ]},
      {@api,
       says: [
         "every security, **held or not** (issue #1414)",
         "`held` (`true` or `false`",
         "`holding_status=held`"
       ]},
      {@api_de,
       says: [
         "jedes Wertpapier, **gehalten oder nicht** (Issue #1414)",
         "`held` (`true` oder `false`",
         "`holding_status=held`"
       ]},
      # An asset class that is none of the classes (#1494).
      {@handbook,
       says: [
         "*Asset class outside the set* (issue #1494)",
         "one held security whose stored asset class is none of the classes — the allocation by asset class files it under no class"
       ]},
      {@handbook_de,
       says: [
         "*Anlageklasse außerhalb der Liste* (Issue #1494)",
         "ein gehaltenes Wertpapier, dessen gespeicherte Anlageklasse keine der Klassen ist — die Aufteilung nach Anlageklasse ordnet es keiner Klasse zu"
       ]},
      {@api,
       says: ["`asset_class_outside_set` — issue #1494", "the envelope adds `note` and `remedy`"]},
      {@api_de,
       says: [
         "`asset_class_outside_set` — Issue #1494",
         "ergänzt der Umschlag `note` und `remedy`"
       ]}
    ])
  end

  # User story:
  # As the operator wondering why a security shows the class it shows,
  # I want the handbook to list the rules in the order they decide, as the app
  # runs them,
  # so that I can predict a class, and know which one I set by hand.
  test "the handbook lists the asset-class rules in the order they decide" do
    # Each name but the last also meets the next row's rule, so the class it
    # gets shows which of the two decides.
    rules = [
      {"government_bond", "Treasury Bond UCITS ETF", nil},
      {"etf", "Bitcoin ETP", "BTC-EUR"},
      {"crypto", "Gold", "BTC"},
      {"commodity", "Xetra-Gold Faktor", nil},
      {"factor_certificate", "Muster Faktor Anleihe", nil},
      {"bond", "Muster SE Anleihe 2030", nil},
      {"equity", "Vanguard Muster SE", nil},
      {"fund", "Vanguard Muster", nil}
    ]

    for {class, name, ticker} <- rules do
      security = %Security{
        name: name,
        ticker_symbol: ticker,
        isin: "DE000MUSTER1",
        attributes: %{"logo_path" => "muster.png"}
      }

      assert Security.effective_asset_class(security) == class, name
    end

    listed =
      for {{class, _name, _ticker}, number} <- Enum.with_index(rules, 1),
          class != "factor_certificate",
          do: "#{number}. **#{class}**"

    # Rule 5 is one rule for the products that are each a class of their own.
    products =
      for class <-
            ~w(knock_out discount_certificate warrant factor_certificate reverse_convertible
               bonus_certificate express_certificate),
          do: "- **#{class}** —"

    gone = ["IE00", "**derivative**", "GmbH", ", NV,", "country-code prefix", "Länderpräfix"]

    DocsHandbook.states!([
      {@handbook,
       under: "#### Asset class inference",
       says:
         listed ++
           products ++
           [
             "5. A **structured or leverage product**",
             "6. **bond** (#1127) — the name says it is a bond: Anleihe, Schuldverschreibung or Pfandbrief",
             "9. **equity, from the logo** (#408)"
           ],
       gone: ["retroactively reclassifies all matching securities" | gone]},
      {@handbook_de,
       under: "#### Inferenz der Anlageklasse",
       says:
         listed ++
           products ++
           [
             "5. Ein **strukturiertes oder Hebelprodukt**",
             "6. **bond** (#1127) — der Name sagt, dass es eine Anleihe ist: Anleihe, Schuldverschreibung oder Pfandbrief",
             "9. **equity, aus dem Logo** (#408)"
           ],
       gone: ["klassifiziert eine verbesserte Heuristik im Code alle passenden" | gone]},
      {@handbook,
       says: [
         "and so is one with a bond word created before issue #1127, whose stored class is kept"
       ]},
      {@handbook_de,
       says: [
         "ebenso eine mit Anleihe-Wort, die vor Issue #1127 angelegt wurde und ihre gespeicherte Klasse behält"
       ]},
      # The decision record's notes say the same of its own summary.
      {"docs/decisions/0012-asset-class-inference-at-read-time.md",
       says: [
         "the note of 2026-10-08 adds the bond step (#1127)",
         "**Note 2026-10-03 (#929, the summary reconciled with the code):**",
         "`infer_asset_class_code/3` ignores it (`_isin`)",
         "returns a leaf class: `knock_out`, `discount_certificate`, `warrant`, `factor_certificate`, `reverse_convertible`, `bonus_certificate` or `express_certificate`",
         "**A logo fallback follows `fund_or_nil`** (#408",
         "`changeset/2` stores the class the name rules give whenever a write leaves the class empty",
         "**The `is_nil` filter is keyed on the stored class** (#700)",
         "**Note 2026-10-08 (#1127, the Sprint 20 plan's D-4):**",
         "government_bond → etf → crypto → commodity → derivative leaf class → bond → equity_or_nil → fund_or_nil → logo fallback (equity) → nil",
         ~s(Not "Bond", which company names use),
         "It reaches new securities only"
       ]}
    ])
  end

  # A label as the German screen shows it.
  defp german(label) do
    Gettext.with_locale(PortfolixirWeb.Gettext, "de", fn ->
      Gettext.gettext(PortfolixirWeb.Gettext, label)
    end)
  end
end
